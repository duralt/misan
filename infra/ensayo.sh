#!/usr/bin/env bash
# Ensayo completo del stack de MiSan en una máquina con Docker (por ejemplo un runner de
# GitHub Actions ubuntu-24.04), SIN dominio público y SIN llamar a instalar.sh.
#
#   ensayo.sh levantar     arranca el stack («ensayo»), un atrapacorreos y corre salud.sh
#   ensayo.sh comprobar    (después de aplicar las migraciones) Caddy/CORS, correo con código,
#                          frecuencia de correos, almacén, Postgres/pg_cron, panel, marca de prueba, llaves por modo,
#                          borrar_entorno, tarea nocturna y la app web (Caddy, caché, cabeceras, alias, desplegar_app.sh)
#   ensayo.sh copia        probar_restauracion.sh: copia cifrada real + restauración real
#   ensayo.sh apagar       baja todo y borra volúmenes y carpetas
#
# Cada comprobación imprime «ENSAYO bien: …» o «ENSAYO MAL: …» (y ::notice:: / ::error::
# si GITHUB_ACTIONS=true). Cada fase sigue hasta el final y sale con 1 si algo falló.
# Nunca imprime secretos: las llaves viajan a curl por la entrada estándar y todo registro
# de contenedor pasa por un filtro que tapa los valores secretos del .env. No usa «set -x».
#
# Variables (todas opcionales):
#   MISAN_RAIZ          por defecto ${RUNNER_TEMP:-/tmp}/misan
#   MISAN_COPIAS        por defecto ${RUNNER_TEMP:-/tmp}/misan-copias
#   MAILPIT_IMAGEN      por defecto axllent/mailpit:v1.34.1

set +x
set -uo pipefail   # sin -e a propósito: cada fase llega hasta el final y lista todo lo que falla

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export MISAN_RAIZ="${MISAN_RAIZ:-${RUNNER_TEMP:-/tmp}/misan}"
export MISAN_COPIAS="${MISAN_COPIAS:-${RUNNER_TEMP:-/tmp}/misan-copias}"
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO=ensayo
API_HOST_ENSAYO=ensayo.localhost
MAILPIT_IMAGEN="${MAILPIT_IMAGEN:-axllent/mailpit:v1.34.1}"
MAILPIT_NOMBRE=misan-ensayo-mailpit
MAILPIT_API="http://127.0.0.1:8025"
# La app se sirve desde el propio servidor: su origen es el único que la API acepta (CORS).
APP_HOST_ENSAYO=app.ensayo.localhost
APP_ALIAS_ENSAYO=www.ensayo.localhost
ORIGEN_BUENO="https://${APP_HOST_ENSAYO}"
ORIGEN_ANTIGUO="https://duralt.github.io"   # el de la maqueta: en este entorno debe quedar RECHAZADO
ORIGEN_MALO="https://otro.example"

MALOS=0
bien() {
  echo "ENSAYO bien: $*"
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::notice::ENSAYO bien: $*"; fi
}
mal() {
  MALOS=$((MALOS + 1))
  local m="$*"
  if [[ -n "${ENVF:-}" && -f "${ENVF:-}" ]]; then m=$(printf '%s' "$m" | tapar); fi
  echo "ENSAYO MAL: $m"
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::error::ENSAYO MAL: $m"; fi
}

# --- Filtro: tapa con *** los valores secretos del .env (por clave) en lo que pase por la entrada ---
tapar() {
  [[ -f "${ENVF:-}" ]] || { cat; return; }
  python3 -I -c '
import re, sys
vals = []
for l in open(sys.argv[1]):
    m = re.match(r"([A-Z0-9_]+)=\x27(.*)\x27$", l.rstrip("\n"))
    if m and re.search(r"(PASSWORD|PASS|SECRET|KEY|JWT|TOKEN)", m.group(1)) and len(m.group(2)) >= 6:
        vals.append(m.group(2))
vals.sort(key=len, reverse=True)
for l in sys.stdin:
    for v in vals:
        l = l.replace(v, "***")
    sys.stdout.write(l)
' "$ENVF"
}

volcar_logs() { # servicio... -> últimas 40 líneas, filtradas
  local s
  for s in "$@"; do
    echo "  --- últimas 40 líneas de registro: $s ---"
    compose logs --no-color --tail 40 "$s" 2>&1 | tapar | sed 's/^/  | /'
  done
}

# Cabeceras con la llave por la entrada estándar de curl (no quedan en la lista de procesos)
cab_llave() { printf 'header = "apikey: %s"\nheader = "Authorization: Bearer %s"\n' "$1" "$1"; }

cargar_entorno() {
  carpeta_entorno "$ENTORNO"
  ENVF="$DIR/.env"
  ANON=$(leer_env "$ENVF" ANON_KEY)
  SERVICIO=$(leer_env "$ENVF" SERVICE_ROLE_KEY)
  PUERTO=$(leer_env "$ENVF" PUERTO_KONG)
  BASE="http://127.0.0.1:${PUERTO}"
}

requiere() { # comando...
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || { mal "falta el comando «$c» en esta máquina"; return 1; }
  done
}

psql_ensayo() { compose exec -T db psql -U supabase_admin -h localhost -d postgres -At "$@" 2>&1; }

# =====================================================================
fase_levantar() {
  requiere docker curl jq python3 || return
  docker info >/dev/null 2>&1 || { mal "no hay daemon de Docker disponible"; return; }

  if ! command -v age-keygen >/dev/null 2>&1; then
    sudo apt-get install -y -q age >/dev/null 2>&1 || { mal "no se pudo instalar age (hace falta para la llave del servidor)"; return; }
  fi
  export SMTP_HOST=mailpit SMTP_PORT=1025 SMTP_SENDER="misan@ensayo.invalid"
  # Límites bajos SOLO para el ensayo (los de verdad son 150/150/1500 por IP cada 5 min)
  export RATE_LIMIT_VERIFY=5 RATE_LIMIT_OTP=5
  # La app web servida por Caddy en su propio nombre (*.localhost: la prueba apunta con --resolve)
  export APP_HOST="$APP_HOST_ENSAYO" APP_ALIAS="$APP_ALIAS_ENSAYO"
  # 1) Solo preparar archivos y .env (sin Docker) para poder validar el Caddyfile con valores reales
  if ! MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" --de-prueba >/dev/null 2>&1; then
    mal "crear_entorno.sh (preparación en seco) falló"; return
  fi
  cargar_entorno

  # 2) caddy validate con API_HOST y CORS_ORIGINS_RE reales
  local imagen salida
  imagen=$(awk '$1 == "image:" && $2 ~ /^caddy:/ {print $2; exit}' "$DIR/compose.yml")
  if salida=$(docker run --rm -e "API_HOST=$(leer_env "$ENVF" API_HOST)" -e "CORS_ORIGINS_RE=$(leer_env "$ENVF" CORS_ORIGINS_RE)" \
        -v "$DIR/caddy:/etc/caddy:ro" "$imagen" caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1); then
    bien "Caddyfile válido con $imagen (caddy validate)"
  else
    mal "caddy validate rechazó el Caddyfile: $(printf '%s' "$salida" | tail -n 8 | tr '\n' ' ')"
  fi

  # 3) Levantar de verdad
  if ! command -v crontab >/dev/null 2>&1; then
    sudo apt-get install -y -q cron >/dev/null 2>&1 || mal "no hay crontab y no se pudo instalar cron"
  fi
  if bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" --de-prueba; then
    bien "crear_entorno.sh levantó el stack (todos los servicios sanos según Docker)"
  else
    mal "crear_entorno.sh falló al levantar el stack"
    volcar_logs db auth rest storage kong meta studio caddy
    return
  fi

  # 4) Atrapacorreos en la red del stack
  local red
  red="$(leer_env "$ENVF" COMPOSE_PROJECT_NAME)_default"
  docker rm -f "$MAILPIT_NOMBRE" >/dev/null 2>&1
  if docker run -d --name "$MAILPIT_NOMBRE" --network "$red" --network-alias mailpit \
       -p 127.0.0.1:8025:8025 "$MAILPIT_IMAGEN" >/dev/null 2>&1; then
    local ok=0
    for _ in $(seq 1 30); do
      if curl -sf "$MAILPIT_API/api/v1/info" >/dev/null 2>&1; then ok=1; break; fi
      sleep 1
    done
    if (( ok == 1 )); then bien "atrapacorreos $MAILPIT_IMAGEN en marcha (red $red, alias mailpit)"
    else mal "mailpit no respondió en 30 s"; docker logs --tail 40 "$MAILPIT_NOMBRE" 2>&1 | sed 's/^/  | /'; fi
  else
    mal "no se pudo arrancar $MAILPIT_IMAGEN en la red $red"
  fi

  # 5) salud.sh
  local sal rc
  sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$ENTORNO" 2>&1); rc=$?
  printf '%s\n' "$sal" | sed 's/^/  salud: /'
  if (( rc == 0 )); then
    bien "salud.sh ensayo en verde"
  else
    mal "salud.sh ensayo salió con $rc"
    local servicios
    servicios=$(printf '%s\n' "$sal" | awk '/^FALLA  contenedor/ {print $3}' | sort -u | tr '\n' ' ')
    # shellcheck disable=SC2086
    volcar_logs ${servicios:-kong auth rest storage}
  fi
}

# =====================================================================
# Sirve para pedir un código: devuelve 0 si GoTrue contestó 200. Deja el cuerpo en $CUERPO_OTP.
pedir_otp() { # correo
  local codigo
  printf '{"email":"%s","create_user":true}' "$1" > "$TMP/otp.json"
  codigo=$(cab_llave "$ANON" | curl --config - -sS -o "$TMP/otp.out" -w '%{http_code}' --max-time 20 \
    -H 'Content-Type: application/json' --data-binary @"$TMP/otp.json" "$BASE/auth/v1/otp" 2>/dev/null || true)
  CUERPO_OTP=$(head -c 300 "$TMP/otp.out" 2>/dev/null || true)
  CODIGO_OTP="${codigo:-000}"
  [[ "$CODIGO_OTP" == "200" ]]
}

cabecera_de() { # NOMBRE archivo-de-cabeceras -> valor (sin CR)
  tr -d '\r' < "$2" | awk -F': ' -v n="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" 'tolower($1) == n && !ya {print substr($0, length($1) + 3); ya = 1}'
}

fase_comprobar() {
  requiere docker curl jq python3 || return
  cargar_entorno
  TMP=$(mktemp -d); chmod 700 "$TMP"
  trap 'rm -rf "$TMP"' RETURN
  local caddy_curl=(curl -ksS --max-time 15 --resolve "${API_HOST_ENSAYO}:443:127.0.0.1")
  local u="https://${API_HOST_ENSAYO}"
  local c

  # ---- a) Caddy: certificado interno, CORS y rutas ----
  c=000
  for _ in $(seq 1 30); do
    c=$("${caddy_curl[@]}" -o /dev/null -w '%{http_code}' "$u/" 2>/dev/null || true)
    [[ "$c" != "000" && -n "$c" ]] && break
    sleep 1
  done
  if [[ "$c" == "000" || -z "$c" ]]; then
    mal "Caddy no contesta por HTTPS en ${API_HOST_ENSAYO} (¿no se emitió el certificado interno?)"
    volcar_logs caddy
  else
    "${caddy_curl[@]}" -X OPTIONS -o /dev/null -D "$TMP/pre_bueno.txt" -H "Origin: $ORIGEN_BUENO" \
      -H 'Access-Control-Request-Method: GET' -H 'Access-Control-Request-Headers: apikey,authorization' "$u/rest/v1/" 2>/dev/null
    local estado acao
    estado=$(head -n1 "$TMP/pre_bueno.txt" | tr -d '\r' | awk '{print $2}')
    acao=$(cabecera_de Access-Control-Allow-Origin "$TMP/pre_bueno.txt")
    if [[ "$estado" == "204" && "$acao" == "$ORIGEN_BUENO" ]]; then
      bien "Caddy: preflight desde $ORIGEN_BUENO -> 204 con Access-Control-Allow-Origin igual al origen"
    else
      mal "Caddy: preflight desde $ORIGEN_BUENO dio estado «${estado:-?}» y Allow-Origin «${acao:-ninguno}» (se esperaba 204 y el mismo origen)"
      volcar_logs caddy
    fi

    "${caddy_curl[@]}" -X OPTIONS -o /dev/null -D "$TMP/pre_malo.txt" -H "Origin: $ORIGEN_MALO" \
      -H 'Access-Control-Request-Method: GET' "$u/rest/v1/" 2>/dev/null
    acao=$(cabecera_de Access-Control-Allow-Origin "$TMP/pre_malo.txt")
    if [[ -z "$acao" ]]; then bien "Caddy: un origen ajeno ($ORIGEN_MALO) NO recibe Access-Control-Allow-Origin"
    else mal "Caddy: el origen ajeno $ORIGEN_MALO recibió Access-Control-Allow-Origin: $acao"; fi

    c=$("${caddy_curl[@]}" -o /dev/null -w '%{http_code}' "$u/" 2>/dev/null || true)
    if [[ "$c" == "404" ]]; then bien "Caddy: GET / -> 404 (el panel no sale por internet)"
    else mal "Caddy: GET / dio $c (se esperaba 404)"; fi

    c=$("${caddy_curl[@]}" -o /dev/null -w '%{http_code}' "$u/rest/v1/" 2>/dev/null || true)
    if [[ "$c" == "401" ]]; then bien "Caddy: GET /rest/v1/ sin apikey llega a Kong (401)"
    else mal "Caddy: GET /rest/v1/ sin apikey dio $c (se esperaba 401 de Kong; 404 sería que Caddy no lo reenvía)"; fi

    # CORS en respuestas REALES (incluidos errores): exactamente una Allow-Origin igual al origen
    # y Expose-Headers presente; con un origen ajeno, ninguna.
    local ruta_cors
    for ruta_cors in \
      "auth|/auth/v1/health|si" \
      "rest (datos)|/rest/v1/personas?select=id&limit=1|si" \
      "storage|/storage/v1/status|no" \
      "rest sin apikey (401)|/rest/v1/personas|no" \
      "rest tabla inexistente (404)|/rest/v1/tabla_que_no_existe_ensayo|si"; do
      local et="${ruta_cors%%|*}" resto="${ruta_cors#*|}"
      local pa="${resto%%|*}" con="${resto##*|}" origen cod nao nae vao
      for origen in "$ORIGEN_BUENO" "$ORIGEN_MALO"; do
        if [[ "$con" == "si" ]]; then
          cab_llave "$ANON" | "${caddy_curl[@]}" --config - -o /dev/null -D "$TMP/cors.txt" -H "Origin: $origen" "$u$pa" 2>/dev/null
        else
          "${caddy_curl[@]}" -o /dev/null -D "$TMP/cors.txt" -H "Origin: $origen" "$u$pa" 2>/dev/null
        fi
        cod=$(head -n1 "$TMP/cors.txt" | tr -d '\r' | awk '{print $2}')
        nao=$(tr -d '\r' < "$TMP/cors.txt" | grep -ci '^access-control-allow-origin:' || true)
        nae=$(tr -d '\r' < "$TMP/cors.txt" | grep -ci '^access-control-expose-headers:' || true)
        vao=$(cabecera_de Access-Control-Allow-Origin "$TMP/cors.txt")
        if [[ "$origen" == "$ORIGEN_BUENO" ]]; then
          if [[ "$nao" == "1" && "$vao" == "$ORIGEN_BUENO" && "$nae" -ge 1 ]]; then
            bien "CORS $et (HTTP ${cod:-?}): una Allow-Origin igual al origen y Expose-Headers presente"
          else
            mal "CORS $et (HTTP ${cod:-?}) desde $ORIGEN_BUENO: $nao cabecera(s) Allow-Origin (valor «${vao:-ninguno}»), $nae Expose-Headers (se esperaba 1 igual al origen y al menos 1)"
          fi
        else
          if [[ "$nao" == "0" ]]; then bien "CORS $et (HTTP ${cod:-?}): origen ajeno sin Allow-Origin"
          else mal "CORS $et (HTTP ${cod:-?}) desde $ORIGEN_MALO: trae $nao Allow-Origin («${vao:-}»); debería traer ninguna"; fi
        fi
      done
    done
  fi

  # ---- a2) La app web (APP_HOST) servida por Caddy ----
  local app_curl=(curl -ksS --max-time 15 --resolve "${APP_HOST_ENSAYO}:443:127.0.0.1" --resolve "${APP_ALIAS_ENSAYO}:443:127.0.0.1")
  local ua="https://${APP_HOST_ENSAYO}" cuerpo cc
  # El .env del entorno quedó apuntando a la app
  if [[ "$(leer_env "$ENVF" SITE_URL)" == "${ua}/" && "$(leer_env "$ENVF" ADDITIONAL_REDIRECT_URLS)" == "${ua}/**" && "$(leer_env "$ENVF" CORS_ORIGINS)" == "$ua" ]]; then
    bien "app: SITE_URL, redirecciones de GoTrue y CORS apuntan solo a $ua"
  else
    mal "app: SITE_URL / ADDITIONAL_REDIRECT_URLS / CORS_ORIGINS no quedaron en $ua"
  fi
  # La API acepta el origen de la app y RECHAZA el de la maqueta en este entorno
  "${caddy_curl[@]}" -X OPTIONS -o /dev/null -D "$TMP/pre_ant.txt" -H "Origin: $ORIGEN_ANTIGUO" \
    -H 'Access-Control-Request-Method: GET' "$u/rest/v1/" 2>/dev/null
  acao=$(cabecera_de Access-Control-Allow-Origin "$TMP/pre_ant.txt")
  if [[ -z "$acao" ]]; then bien "app: la API rechaza el origen de la maqueta ($ORIGEN_ANTIGUO) en este entorno"
  else mal "app: la API aceptó $ORIGEN_ANTIGUO (Allow-Origin: $acao); en este entorno solo debe aceptar $ua"; fi

  # Sin versión publicada: 503 «se está preparando», sin caché
  cuerpo=$("${app_curl[@]}" -D "$TMP/app0.txt" "$ua/" 2>/dev/null || true)
  cc=$(head -n1 "$TMP/app0.txt" | tr -d '\r' | awk '{print $2}')
  if [[ "$cc" == "503" && "$cuerpo" == *"se está preparando"* && "$(cabecera_de Cache-Control "$TMP/app0.txt")" == "no-store" ]]; then
    bien "app: sin versión publicada responde 503 «MiSan se está preparando» (no-store)"
  else
    mal "app: sin versión publicada se esperaba 503 con «se está preparando» y no-store (estado «${cc:-?}»)"
  fi

  # Paquete de ejemplo (una app mínima con la forma de la de verdad)
  local pk="$TMP/paq"
  armar_app() { # sha marca archivo.tgz
    rm -rf "$pk"; mkdir -p "$pk/assets"
    # relleno: Caddy no comprime respuestas de menos de 512 bytes
    printf '<html>%s %s</html>\n' "$2" "$(head -c 1500 /dev/zero | tr '\0' 'a')" > "$pk/index.html"
    echo 'bootstrap' > "$pk/flutter_bootstrap.js"
    echo 'sw' > "$pk/flutter_service_worker.js"
    echo '{}' > "$pk/manifest.json"
    echo '{}' > "$pk/version.$1.json"
    echo 'dart' > "$pk/main.$1.dart.js"
    echo 'texto' > "$pk/assets/x.txt"
    printf '{"version":"1.0.0+1","sha":"%s"}\n' "$1" > "$pk/ahora.json"
    tar -czf "$3" -C "$pk" .
  }
  armar_app abc1234 MARCA-UNO "$TMP/uno.tgz"
  armar_app def5678 MARCA-DOS "$TMP/dos.tgz"
  if sal=$(bash "$AQUI/desplegar_app.sh" "$ENTORNO" "$TMP/uno.tgz" 2>&1); then
    bien "app: desplegar_app.sh publicó la versión 1"
  else
    mal "app: desplegar_app.sh falló con un paquete bueno: $(printf '%s' "$sal" | tail -n 3 | tr '\n' ' ')"
  fi
  cuerpo=$("${app_curl[@]}" -D "$TMP/app1.txt" "$ua/" 2>/dev/null || true)
  cc=$(head -n1 "$TMP/app1.txt" | tr -d '\r' | awk '{print $2}')
  if [[ "$cc" == "200" && "$cuerpo" == *MARCA-UNO* ]]; then bien "app: https://$APP_HOST_ENSAYO/ sirve el index.html publicado"
  else mal "app: GET / dio «${cc:-?}» o no trae el index publicado"; fi

  # Cache-Control por clase de archivo
  local par ruta_a esperado obtenido
  for par in "/|no-cache" "/index.html|no-cache" "/flutter_bootstrap.js|no-cache" "/flutter_service_worker.js|no-cache" \
             "/ahora.json|no-cache" "/manifest.json|no-cache" "/version.abc1234.json|no-cache" \
             "/main.abc1234.dart.js|public, max-age=31536000, immutable" "/assets/x.txt|public, max-age=3600"; do
    ruta_a="${par%%|*}"; esperado="${par#*|}"
    "${app_curl[@]}" -o /dev/null -D "$TMP/app_c.txt" "$ua$ruta_a" 2>/dev/null
    obtenido=$(cabecera_de Cache-Control "$TMP/app_c.txt")
    if [[ "$obtenido" == "$esperado" ]]; then bien "app: Cache-Control de $ruta_a = $esperado"
    else mal "app: Cache-Control de $ruta_a es «${obtenido:-ninguno}» (se esperaba «$esperado»)"; fi
  done

  # Cabeceras de seguridad
  "${app_curl[@]}" -o /dev/null -D "$TMP/app_s.txt" "$ua/" 2>/dev/null
  local fallos_s=""
  [[ "$(cabecera_de X-Content-Type-Options "$TMP/app_s.txt")" == "nosniff" ]] || fallos_s+=" X-Content-Type-Options"
  [[ "$(cabecera_de Referrer-Policy "$TMP/app_s.txt")" == "strict-origin-when-cross-origin" ]] || fallos_s+=" Referrer-Policy"
  [[ "$(cabecera_de Strict-Transport-Security "$TMP/app_s.txt")" == "max-age=31536000" ]] || fallos_s+=" Strict-Transport-Security"
  [[ "$(cabecera_de Content-Security-Policy "$TMP/app_s.txt")" == "frame-ancestors 'none'" ]] || fallos_s+=" Content-Security-Policy"
  if [[ -z "$fallos_s" ]]; then bien "app: cabeceras de seguridad (nosniff, Referrer-Policy, HSTS, frame-ancestors) correctas"
  else mal "app: cabeceras de seguridad que no coinciden:$fallos_s"; fi

  # Compresión
  "${app_curl[@]}" -o /dev/null -D "$TMP/app_z.txt" -H 'Accept-Encoding: gzip' "$ua/index.html" 2>/dev/null
  obtenido=$(cabecera_de Content-Encoding "$TMP/app_z.txt")
  if [[ "$obtenido" == "gzip" || "$obtenido" == "zstd" ]]; then bien "app: respuestas comprimidas ($obtenido)"
  else mal "app: el index.html no salió comprimido (Content-Encoding «${obtenido:-ninguno}»)"; fi

  # Alias: 308 al nombre principal conservando ruta y parámetros
  "${app_curl[@]}" -o /dev/null -D "$TMP/app_a.txt" "https://${APP_ALIAS_ENSAYO}/u/abc?x=1" 2>/dev/null
  cc=$(head -n1 "$TMP/app_a.txt" | tr -d '\r' | awk '{print $2}')
  obtenido=$(cabecera_de Location "$TMP/app_a.txt")
  if [[ "$cc" == "308" && "$obtenido" == "${ua}/u/abc?x=1" ]]; then bien "app: el alias redirige con 308 a $ua conservando ruta y parámetros"
  else mal "app: el alias dio «${cc:-?}» con Location «${obtenido:-ninguna}» (se esperaba 308 a ${ua}/u/abc?x=1)"; fi

  # Versión 2, volver, volver otra vez
  version_en_linea() { "${app_curl[@]}" "$ua/ahora.json" 2>/dev/null | jq -r '.sha' 2>/dev/null || true; }
  bash "$AQUI/desplegar_app.sh" "$ENTORNO" "$TMP/dos.tgz" >/dev/null 2>&1 || mal "app: no se pudo publicar la versión 2"
  if [[ "$(version_en_linea)" == "def5678" ]]; then bien "app: la versión 2 quedó en línea (ahora.json trae def5678)"
  else mal "app: tras publicar la versión 2, ahora.json no trae def5678"; fi
  bash "$AQUI/desplegar_app.sh" "$ENTORNO" --volver >/dev/null 2>&1 || mal "app: --volver falló"
  if [[ "$(version_en_linea)" == "abc1234" ]]; then bien "app: --volver regresó a la versión 1 (abc1234)"
  else mal "app: tras --volver, ahora.json no trae abc1234"; fi

  # Paquetes con rutas peligrosas: se rechazan y la versión en línea no cambia
  python3 -I - "$TMP" <<'PY'
import io, sys, tarfile
d = sys.argv[1]
def agregar(t, nombre, datos=b"x"):
    i = tarfile.TarInfo(nombre); i.size = len(datos); t.addfile(i, io.BytesIO(datos))
def base(t):
    agregar(t, "index.html"); agregar(t, "flutter_bootstrap.js"); agregar(t, "ahora.json", b'{"version":"9","sha":"zzzz9999"}')
for nombre, extra in (("malo_punto.tgz", "../fuera.txt"), ("malo_abs.tgz", "/tmp/fuera_abs.txt")):
    with tarfile.open(d + "/" + nombre, "w:gz") as t:
        base(t); agregar(t, extra)
with tarfile.open(d + "/malo_enlace.tgz", "w:gz") as t:
    base(t)
    i = tarfile.TarInfo("enlace"); i.type = tarfile.SYMTYPE; i.linkname = "/etc/passwd"; t.addfile(i)
PY
  for par in malo_punto malo_abs malo_enlace; do
    if bash "$AQUI/desplegar_app.sh" "$ENTORNO" "$TMP/$par.tgz" >/dev/null 2>&1; then
      mal "app: desplegar_app.sh ACEPTÓ un paquete peligroso ($par)"
    elif [[ "$(version_en_linea)" == "abc1234" ]]; then
      bien "app: desplegar_app.sh rechazó el paquete peligroso $par y la versión en línea no cambió"
    else
      mal "app: tras rechazar $par la versión en línea cambió"
    fi
  done
  [[ ! -e "$RAIZ_MISAN/$ENTORNO/fuera.txt" && ! -e /tmp/fuera_abs.txt ]] || mal "app: se escribió un archivo fuera de la carpeta de la app"

  sal=$(bash "$AQUI/llaves_para_ci.sh" "$ENTORNO" --app 2>&1)
  if grep -qxF "MISAN_APP_URL=${ua}" <<< "$sal"; then bien "llaves_para_ci --app incluye MISAN_APP_URL=$ua"
  else mal "llaves_para_ci --app no trae MISAN_APP_URL=$ua"; fi

  # ---- b) Correo con código ----
  local correo="" email_ok=0
  if ! curl -sf "$MAILPIT_API/api/v1/info" >/dev/null 2>&1; then
    mal "mailpit no está disponible en $MAILPIT_API (¿corriste «levantar»?)"
  else
    local dominio
    for dominio in ensayo.invalid example.com; do
      correo="ensayo-${RANDOM}@${dominio}"
      if pedir_otp "$correo"; then email_ok=1; break; fi
      echo "  (GoTrue contestó $CODIGO_OTP a $dominio: $CUERPO_OTP)"
    done
    if (( email_ok == 0 )); then
      mal "POST /auth/v1/otp falló con .invalid y con example.com (último código $CODIGO_OTP: $CUERPO_OTP)"
      volcar_logs auth
    else
      local id="" asunto texto html codigo6=""
      for _ in $(seq 1 30); do
        id=$(curl -sf "$MAILPIT_API/api/v1/messages?limit=50" 2>/dev/null \
          | jq -r --arg e "$correo" '[.messages[]? | select(any(.To[]?; .Address == $e))][0].ID // empty' 2>/dev/null || true)
        [[ -n "$id" ]] && break
        sleep 1
      done
      if [[ -z "$id" ]]; then
        mal "no llegó ningún correo para $correo a mailpit en 30 s (GoTrue contestó 200)"
        volcar_logs auth
      else
        curl -sf "$MAILPIT_API/api/v1/message/$id" > "$TMP/msg.json" 2>/dev/null
        asunto=$(jq -r '.Subject // ""' "$TMP/msg.json")
        texto=$(jq -r '.Text // ""' "$TMP/msg.json")
        html=$(jq -r '.HTML // ""' "$TMP/msg.json")
        if [[ "$asunto" =~ ^Tu\ código\ de\ MiSan:\ ([0-9]{6})$ ]]; then
          codigo6="${BASH_REMATCH[1]}"
          bien "correo: asunto de NUESTRA plantilla con código de 6 dígitos"
        else
          mal "correo: el asunto no es el nuestro («$asunto»); GoTrue usó su asunto propio (¿GOTRUE_MAILER_SUBJECTS_* no aplicado o sin .Token?)"
        fi
        if [[ "$texto$html" == *"Tu código para entrar a MiSan"* ]]; then
          bien "correo: el cuerpo es de NUESTRA plantilla (la leyó de http://caddy:8081)"
          if [[ -z "$codigo6" ]]; then codigo6=$(grep -oE -m1 '[0-9]{6}' <<< "$texto" || true); fi
        else
          mal "correo: el cuerpo NO es de nuestra plantilla; GoTrue usó la suya (no pudo leer http://caddy:8081/*.html o no usó la plantilla)"
          volcar_logs auth caddy
        fi
        if [[ -n "$codigo6" && "$texto$html$asunto" == *"$codigo6"* ]]; then
          printf '{"type":"email","email":"%s","token":"%s"}' "$correo" "$codigo6" > "$TMP/verify.json"
          c=$(cab_llave "$ANON" | curl --config - -sS -o "$TMP/verify.out" -w '%{http_code}' --max-time 20 \
            -H 'Content-Type: application/json' --data-binary @"$TMP/verify.json" "$BASE/auth/v1/verify" 2>/dev/null || true)
          if [[ "$c" == "200" ]] && jq -e '.access_token | length > 20' "$TMP/verify.out" >/dev/null 2>&1; then
            bien "verify: el código del correo devuelve una sesión (access_token presente)"
          else
            mal "verify: POST /auth/v1/verify (type email) dio $c y no devolvió access_token: $(head -c 200 "$TMP/verify.out" | jq -r '.msg // .error_description // .message // "sin mensaje"' 2>/dev/null)"
            volcar_logs auth
          fi
        else
          mal "no se pudo sacar un código de 6 dígitos del correo; no se prueba verify"
        fi
      fi
    fi
  fi

  # ---- c) Variables de frecuencia / límite de correos de GoTrue ----
  local avisos
  avisos=$(compose logs --no-color auth 2>&1 | tapar | grep -iE 'SMTP_MAX_FREQUENCY|RATE_LIMIT_EMAIL_SENT' | grep -iE 'unknown|unrecogni|ignor|not set|invalid|deprecat|unused|unsupported' || true)
  if [[ -n "$avisos" ]]; then
    mal "registros de auth: avisos sobre SMTP_MAX_FREQUENCY/RATE_LIMIT_EMAIL_SENT: $(awk 'NR <= 3 {print substr($0, 1, 240)}' <<< "$avisos" | tr '\n' ' ')"
  else
    bien "registros de auth: sin avisos de variable desconocida para SMTP_MAX_FREQUENCY ni RATE_LIMIT_EMAIL_SENT (el límite por hora no se prueba en el ensayo, solo que no haya avisos)"
  fi
  # Prueba de comportamiento de los 30 s (con 60 s, el valor por defecto de GoTrue, la tercera petición daría 429)
  local dom="example.com" b1 b2 b3
  [[ -n "$correo" && "$correo" == *@ensayo.invalid ]] && dom="ensayo.invalid"
  local correo_b="ensayo-b-${RANDOM}@${dom}"
  pedir_otp "$correo_b"; b1=$CODIGO_OTP
  pedir_otp "$correo_b"; b2=$CODIGO_OTP
  if [[ "$b1" != "200" ]]; then
    mal "frecuencia: la primera petición de código dio $b1 (se esperaba 200)"
  elif [[ "$b2" != "429" ]]; then
    mal "frecuencia: la segunda petición inmediata dio $b2 (se esperaba 429: no hay límite de frecuencia)"
  else
    sleep 33
    pedir_otp "$correo_b"; b3=$CODIGO_OTP
    if [[ "$b3" == "200" ]]; then
      bien "frecuencia: 429 a los 0 s y 200 a los 33 s (SMTP_MAX_FREQUENCY=30s se respeta)"
    else
      mal "frecuencia: a los 33 s la petición dio $b3 (se esperaba 200; ¿SMTP_MAX_FREQUENCY de 30 s ignorada y rige el valor por defecto?)"
    fi
  fi

  # ---- d) Almacén: subir, firmar, bajar, comparar, borrar ----
  local ruta="ensayo/prueba-${RANDOM}.jpg" firmada
  head -c 1024 /dev/urandom > "$TMP/sube.bin"
  c=$(cab_llave "$SERVICIO" | curl --config - -sS -o "$TMP/sube.out" -w '%{http_code}' --max-time 30 -X POST \
    -H 'Content-Type: image/jpeg' --data-binary @"$TMP/sube.bin" "$BASE/storage/v1/object/fotos/$ruta" 2>/dev/null || true)
  if [[ "$c" != "200" ]]; then
    mal "almacén: subir 1 KB a fotos/ dio $c: $(head -c 250 "$TMP/sube.out" | tapar) (si es de permisos, mira el volumen storage-data)"
    volcar_logs storage
  else
    c=$(cab_llave "$SERVICIO" | curl --config - -sS -o "$TMP/firma.out" -w '%{http_code}' --max-time 20 -X POST \
      -H 'Content-Type: application/json' -d '{"expiresIn":60}' "$BASE/storage/v1/object/sign/fotos/$ruta" 2>/dev/null || true)
    firmada=$(jq -r '.signedURL // empty' "$TMP/firma.out" 2>/dev/null || true)
    if [[ "$c" != "200" || -z "$firmada" ]]; then
      mal "almacén: pedir la URL firmada dio $c y no trajo signedURL"
      volcar_logs storage
    else
      c=$(curl -sS -o "$TMP/baja.bin" -w '%{http_code}' --max-time 30 "$BASE/storage/v1${firmada}" 2>/dev/null || true)
      if [[ "$c" == "200" ]] && cmp -s "$TMP/sube.bin" "$TMP/baja.bin"; then
        bien "almacén: subir, URL firmada, bajar y comparar 1 KB en el bucket fotos"
      else
        mal "almacén: la descarga por URL firmada dio $c o el contenido no coincide"
        volcar_logs storage
      fi
    fi
    c=$(cab_llave "$SERVICIO" | curl --config - -sS -o /dev/null -w '%{http_code}' --max-time 20 -X DELETE "$BASE/storage/v1/object/fotos/$ruta" 2>/dev/null || true)
    if [[ "$c" == "200" ]]; then bien "almacén: el archivo de prueba se borró"
    else mal "almacén: borrar el archivo de prueba dio $c"; fi
  fi

  # ---- e) Postgres: usuario, ajustes, pg_cron ----
  local r
  r=$(psql_ensayo -c "select 1")
  if [[ "$r" == "1" ]]; then bien "Postgres: supabase_admin entra con la contraseña del contenedor (lo que usan copia.sh y restaurar.sh)"
  else mal "Postgres: supabase_admin no entra: $(awk 'NR <= 2 {print substr($0, 1, 200)}' <<< "$r")"; fi
  r=$(psql_ensayo -c "show shared_buffers")
  if [[ "$r" == "512MB" ]]; then bien "Postgres: shared_buffers=512MB (el -c de la línea de comandos se aplicó)"
  else mal "Postgres: shared_buffers es «$r», no 512MB (¿se ignoraron los -c del compose?)"; fi
  r=$(psql_ensayo -c "show shared_preload_libraries")
  if [[ "$r" == *pg_cron* ]]; then bien "Postgres: pg_cron está en shared_preload_libraries"
  else mal "Postgres: pg_cron NO está precargado (shared_preload_libraries=«$(printf '%s' "$r" | cut -c1-200)»)"; fi
  r=$(psql_ensayo -c "select count(*) from cron.job where jobname = 'limpiar-borradores'")
  if [[ "$r" == "1" ]]; then bien "pg_cron: cron.job tiene limpiar-borradores"
  else mal "pg_cron: cron.job no tiene limpiar-borradores (resultado «$(awk 'NR <= 1 {print substr($0, 1, 200)}' <<< "$r")»; ¿se aplicaron las migraciones?)"; fi

  # ---- f) Panel (Studio) detrás de Kong, solo con usuario y contraseña ----
  local usuario clave
  usuario=$(leer_env "$ENVF" DASHBOARD_USERNAME)
  clave=$(leer_env "$ENVF" DASHBOARD_PASSWORD)
  c=401
  for _ in $(seq 1 20); do
    c=$(printf 'user = "%s:%s"\n' "$usuario" "$clave" | curl --config - -sS -L -o /dev/null -w '%{http_code}' --max-time 15 "$BASE/" 2>/dev/null || true)
    [[ "$c" == "200" ]] && break
    sleep 2
  done
  if [[ "$c" == "200" ]]; then bien "panel: Studio responde 200 por Kong con usuario y contraseña"
  else mal "panel: Studio dio $c con usuario y contraseña"; volcar_logs studio kong; fi
  c=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 15 "$BASE/" 2>/dev/null || true)
  if [[ "$c" == "401" ]]; then bien "panel: sin contraseña da 401"
  else mal "panel: sin contraseña dio $c (se esperaba 401)"; fi

  # ---- g) Marca de prueba, llaves por modo, borrado y tarea nocturna ----
  local sal rc
  if [[ -f "$DIR/ES_DE_PRUEBA" ]]; then bien "marca ES_DE_PRUEBA presente en «$ENTORNO»"; else mal "falta la marca ES_DE_PRUEBA en «$ENTORNO» (levantar debía crearla)"; fi
  if [[ -f "$DIR/age_servidor.key" && "$(stat -c %a "$DIR/age_servidor.key")" == "600" ]]; then bien "llave age del servidor creada con permisos 600"
  else mal "falta age_servidor.key o no tiene permisos 600"; fi
  if [[ "$(grep -c . "$DIR/age_publica.txt" 2>/dev/null || true)" == "1" ]]; then bien "age_publica.txt tiene solo la llave del servidor (entorno sin AGE_PUBLICA)"
  else mal "age_publica.txt debería tener 1 destinatario en un entorno sin AGE_PUBLICA"; fi
  # Si el entorno sirve la app (APP_HOST), --app y --pruebas añaden al final MISAN_APP_URL, que es pública.
  local con_app=""
  if [[ -n "$(leer_env "$DIR/.env" APP_HOST || true)" ]]; then con_app="MISAN_APP_URL "; fi
  sal=$(bash "$AQUI/llaves_para_ci.sh" "$ENTORNO" --pruebas 2>&1); rc=$?
  if (( rc == 0 )) && [[ "$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')" == "SUPABASE_URL SUPABASE_ANON_KEY SUPABASE_SERVICE_KEY SUPABASE_DB_URL ${con_app}" ]]; then
    bien "llaves_para_ci --pruebas da las 4 claves en un entorno de prueba${con_app:+ (y la dirección de la app)}"
  else
    mal "llaves_para_ci --pruebas en un entorno de prueba: salida $rc y claves «$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')»"
  fi
  sal=$(bash "$AQUI/llaves_para_ci.sh" "$ENTORNO" --app 2>&1); rc=$?
  if (( rc == 0 )) && [[ "$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')" == "SUPABASE_URL SUPABASE_ANON_KEY ${con_app}" ]]; then
    bien "llaves_para_ci --app (por defecto) da solo URL y llave anon${con_app:+ (y la dirección de la app)}: ni llave service ni Postgres"
  else
    mal "llaves_para_ci --app dio claves «$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')»"
  fi
  sal=$(bash "$AQUI/llaves_para_ci.sh" "$ENTORNO" --base 2>&1); rc=$?
  if (( rc == 0 )) && [[ "$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')" == "SUPABASE_DB_URL " ]]; then
    bien "llaves_para_ci --base da solo la URL de Postgres"
  else
    mal "llaves_para_ci --base dio claves «$(printf '%s\n' "$sal" | cut -d= -f1 | tr '\n' ' ')»"
  fi

  # Un entorno SIN marca (en seco, sin Docker): --pruebas y borrar_entorno deben negarse
  local real="ensayo-real"
  if MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$real" real.ensayo.localhost >/dev/null 2>&1 \
     && MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$real" real.ensayo.localhost --de-prueba >/dev/null 2>&1; then
    if [[ ! -f "$RAIZ_MISAN/$real/ES_DE_PRUEBA" ]]; then bien "un entorno real no se vuelve de prueba al repetir crear_entorno con --de-prueba"
    else mal "crear_entorno --de-prueba puso la marca en un entorno que ya existía"; fi
    sal=$(bash "$AQUI/llaves_para_ci.sh" "$real" --pruebas 2>&1); rc=$?
    if (( rc != 0 )) && [[ "$sal" != *SUPABASE_SERVICE_KEY* ]]; then
      bien "llaves_para_ci --pruebas se niega en un entorno sin marca (y no imprime la llave service)"
    else
      mal "llaves_para_ci --pruebas NO se negó en un entorno sin marca (salida $rc)"
    fi
    sal=$(bash "$AQUI/llaves_para_ci.sh" "$real" --base 2>&1); rc=$?
    if (( rc == 0 )) && [[ "$sal" == SUPABASE_DB_URL=* ]]; then bien "llaves_para_ci --base sí vale en un entorno sin marca"
    else mal "llaves_para_ci --base falló en un entorno sin marca (salida $rc)"; fi
    sal=$(MISAN_SIN_DOCKER=1 bash "$AQUI/borrar_entorno.sh" "$real" --si-borra-todo 2>&1); rc=$?
    if (( rc != 0 )) && [[ -d "$RAIZ_MISAN/$real" ]]; then bien "borrar_entorno.sh se niega en un entorno sin marca y no borra nada"
    else mal "borrar_entorno.sh NO se negó en un entorno sin marca (salida $rc)"; fi
    [[ "$RAIZ_MISAN/$real" == */misan/ensayo-real ]] && rm -rf -- "${RAIZ_MISAN:?}/$real"
  else
    mal "no se pudo crear el entorno sin marca en seco"
  fi


  # ---- h) Límites de GoTrue por persona (cabecera X-Misan-Ip) ----
  avisos=$(compose logs --no-color auth 2>&1 | tapar | grep -iE 'RATE_LIMIT_(HEADER|VERIFY|OTP|TOKEN_REFRESH)' | grep -iE 'unknown|unrecogni|ignor|not set|invalid|deprecat|unused|unsupported' || true)
  if [[ -n "$avisos" ]]; then
    mal "registros de auth: avisos sobre variables RATE_LIMIT_*: $(awk 'NR <= 3 {print substr($0, 1, 240)}' <<< "$avisos" | tr '\n' ' ')"
  else
    bien "registros de auth: sin avisos de variable desconocida para GOTRUE_RATE_LIMIT_HEADER/VERIFY/OTP/TOKEN_REFRESH"
  fi
  if [[ "$(leer_env "$ENVF" RATE_LIMIT_TOKEN_REFRESH)" == "1500" ]]; then bien "RATE_LIMIT_TOKEN_REFRESH=1500 (por defecto)"
  else mal "RATE_LIMIT_TOKEN_REFRESH no es 1500"; fi
  # GoTrue v2.199.0 (internal/api/apilimiter/apilimiter.go) crea cada limitador con tollbooth:
  # ritmo = límite/300 por segundo y RÁFAGA FIJA de 30. Con el límite del ensayo (5) las primeras
  # ~30 peticiones seguidas pasan siempre; por eso se mandan 40 y se mira dónde sale el primer 429.
  # Se usa POST /auth/v1/verify con un código falso: da 403, no manda correos ni crea cuentas.
  printf '{"type":"email","email":"limite-%s@example.com","token":"000000"}' "$RANDOM" > "$TMP/lim.json"
  local N_LIM=40
  # primera_429 CODIGOS... -> número de la primera petición con 429 (0 si ninguna)
  primera_429() { awk -v n=0 '{for (i = 1; i <= NF; i++) if ($i == "429" && !n) n = i} END {print n + 0}' <<< "$1"; }
  peticiones() { # valor-de-X-Misan-Ip(con {k} = número de petición) URL-base [opciones de curl] -> códigos
    local ipfmt="$1" base="$2" k out="" ip
    shift 2
    for k in $(seq 1 "$N_LIM"); do
      ip="${ipfmt//\{k\}/$k}"
      out+="$(curl -sS "$@" -o /dev/null -w '%{http_code}' --max-time 15 -H 'Content-Type: application/json' -H "X-Misan-Ip: ${ip}" --data-binary @"$TMP/lim.json" "$base/auth/v1/verify" 2>/dev/null || true) "
    done
    printf '%s' "$out"
  }
  local ra rb pa pb pc rc_
  # (a) por Caddy, cada petición con una cabecera falsa DISTINTA: si Caddy no la reemplazara, cada
  #     una tendría su propio cubo y nunca habría 429; reemplazada, todas caen en la IP real.
  rc_=$(peticiones "10.9.9.{k}" "$u" -k --resolve "${API_HOST_ENSAYO}:443:127.0.0.1")
  pa=$(primera_429 "$rc_")
  if (( pa > 0 )); then
    bien "Caddy reemplaza X-Misan-Ip: $N_LIM peticiones con cabeceras falsas distintas llegaron al 429 en la n.º $pa (ráfaga de GoTrue: 30)"
  else
    mal "Caddy NO reemplaza X-Misan-Ip: $N_LIM peticiones con cabeceras falsas distintas no dieron ningún 429 (códigos: ${rc_})"
  fi
  # (b) directo a Kong con dos IP: la .7 llega al 429 y la .8, justo después, no empieza en 429
  ra=$(peticiones "198.51.100.7" "$BASE")
  pb=$(primera_429 "$ra")
  rb=$(peticiones "198.51.100.8" "$BASE")
  pc=$(primera_429 "$rb")
  if (( pb > 0 )) && (( pc != 1 )); then
    bien "límite por persona: la IP .7 llegó al 429 en la n.º $pb y la .8, justo después, empezó libre (primer 429 en la n.º $pc; 0 = ninguno)"
  else
    mal "límite por persona: .7 primer 429 en la n.º $pb y .8 en la n.º $pc (se esperaba 429 en .7 y que .8 no empezara en 429; códigos .7: ${ra}) (¿GOTRUE_RATE_LIMIT_HEADER no se aplicó?)"
    volcar_logs auth
  fi
  # Entorno limpio: los cubos viven en la memoria de auth; reiniciarlo los vacía
  compose restart auth >/dev/null 2>&1
  for _ in $(seq 1 30); do
    [[ "$(cab_llave "$ANON" | curl --config - -sS -o /dev/null -w '%{http_code}' --max-time 5 "$BASE/auth/v1/health" 2>/dev/null || true)" == "200" ]] && break
    sleep 1
  done

  local cron_actual
  cron_actual=$(crontab -l 2>/dev/null || true)
  if command -v crontab >/dev/null 2>&1 && grep -qF "# misan-copia:${ENTORNO}" <<< "$cron_actual"; then
    bien "tarea nocturna de copia instalada en el crontab (07:30 UTC)"
  else
    mal "la tarea nocturna de copia NO quedó en el crontab"
  fi
  if [[ -x "$RAIZ_MISAN/infra/copia_nocturna.sh" ]]; then bien "scripts fijos para la tarea nocturna en $RAIZ_MISAN/infra"
  else mal "no están los scripts fijos en $RAIZ_MISAN/infra"; fi
}

# =====================================================================
fase_copia() {
  requiere docker python3 || return
  cargar_entorno
  local pkg
  for pkg in age zstd; do
    if ! command -v "$pkg" >/dev/null 2>&1; then
      sudo apt-get install -y -q "$pkg" >/dev/null 2>&1 || { mal "no se pudo instalar $pkg con apt"; return; }
    fi
  done
  local sal rc dir
  # 1) Entorno recién creado SIN AGE_PUBLICA: la copia nocturna y la restauración con la llave del servidor
  bash "$AQUI/copia_nocturna.sh" "$ENTORNO"; rc=$?
  if (( rc == 0 )); then bien "copia nocturna (copia_nocturna.sh) funciona sin AGE_PUBLICA, con la llave del servidor"
  else mal "copia_nocturna.sh salió con $rc"; tail -n 15 "$DIR/copia.log" 2>/dev/null | tapar | sed 's/^/  | /'; return; fi
  dir=$(find "$MISAN_COPIAS/$ENTORNO" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | tail -n 1)
  sal=$(bash "$AQUI/restaurar.sh" "$ENTORNO" "$dir" 2>&1); rc=$?
  if (( rc == 0 )) && [[ "$sal" == *"restauración verificada"* ]]; then bien "restaurar.sh sin --llave usa la llave del servidor y verifica la copia"
  else mal "restaurar.sh sin --llave no verificó (salida $rc)"; printf '%s\n' "$sal" | tapar | sed 's/^/  | /'; fi

  # 2) Con AGE_PUBLICA añadida: la copia se abre con CUALQUIERA de las dos llaves
  local tmpk pubk h1 h2 n
  tmpk=$(mktemp -d); chmod 700 "$tmpk"
  age-keygen -o "$tmpk/otra.txt" >/dev/null 2>&1
  pubk=$(age-keygen -y "$tmpk/otra.txt")
  AGE_PUBLICA="$pubk" MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" >/dev/null 2>&1
  AGE_PUBLICA="$pubk" MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" >/dev/null 2>&1
  n=$(grep -c . "$DIR/age_publica.txt" || true)
  if [[ "$n" == "2" ]]; then bien "AGE_PUBLICA se añade sin duplicar (2 destinatarios tras añadirla dos veces)"
  else mal "age_publica.txt tiene $n destinatario(s); se esperaban 2"; fi
  sleep 1
  bash "$AQUI/copia_nocturna.sh" "$ENTORNO" || mal "la copia nocturna con dos destinatarios falló"
  dir=$(find "$MISAN_COPIAS/$ENTORNO" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | tail -n 1)
  h1=$(age -d -i "$DIR/age_servidor.key" "$dir/base.dump.age" 2>/dev/null | head -c 5 || true)
  h2=$(age -d -i "$tmpk/otra.txt" "$dir/base.dump.age" 2>/dev/null | head -c 5 || true)
  if [[ "$h1" == "PGDMP" && "$h2" == "PGDMP" ]]; then bien "la copia se descifra con la llave del servidor Y con la llave añadida por AGE_PUBLICA"
  else mal "la copia no se abre con ambas llaves (servidor: «${h1:0:5}», añadida: «${h2:0:5}»)"; fi
  rm -rf "$tmpk"

  # 3) La prueba completa de restauración
  sal=$(bash "$AQUI/probar_restauracion.sh" "$ENTORNO" 2>&1); rc=$?
  printf '%s\n' "$sal" | tapar | sed 's/^/  prueba: /'
  if (( rc == 0 )); then
    bien "probar_restauracion.sh: copia cifrada y restauración verificadas (tablas y filas coinciden)"
  else
    mal "probar_restauracion.sh no pasó (salida $rc)"
    volcar_logs db storage
  fi
}

# =====================================================================
fase_apagar() {
  docker rm -f "$MAILPIT_NOMBRE" >/dev/null 2>&1
  local sal rc
  sal=$(bash "$AQUI/borrar_entorno.sh" "$ENTORNO" --si-borra-todo 2>&1); rc=$?
  printf '%s\n' "$sal" | sed 's/^/  borrar: /'
  if (( rc == 0 )); then bien "borrar_entorno.sh borró el entorno de ensayo"
  else mal "borrar_entorno.sh salió con $rc"; fi
  [[ "$RAIZ_MISAN/ensayo-real" == */misan/ensayo-real ]] && rm -rf -- "${RAIZ_MISAN:?}/ensayo-real"
  rmdir "$RAIZ_MISAN/infra/lib" "$RAIZ_MISAN/infra" 2>/dev/null
  [[ "$RAIZ_MISAN" == */misan ]] && rm -rf -- "${RAIZ_MISAN:?}/infra"
  rmdir "$RAIZ_MISAN" "$MISAN_COPIAS" 2>/dev/null
}

case "${1:-}" in
  levantar)  fase_levantar ;;
  comprobar) fase_comprobar ;;
  copia)     fase_copia ;;
  apagar)    fase_apagar ;;
  *) echo "uso: ensayo.sh levantar | comprobar | copia | apagar" >&2; exit 2 ;;
esac

echo "ENSAYO resumen (${1}): ${MALOS} falla(s)"
(( MALOS == 0 ))
