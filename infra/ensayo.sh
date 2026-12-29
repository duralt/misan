#!/usr/bin/env bash
# Ensayo completo del stack de MiSan en una máquina con Docker (por ejemplo un runner de
# GitHub Actions ubuntu-24.04), SIN dominio público y SIN llamar a instalar.sh.
#
#   ensayo.sh levantar     arranca el stack («ensayo»), un atrapacorreos y corre salud.sh
#   ensayo.sh comprobar    (después de aplicar las migraciones) Caddy/CORS, correo con código,
#                          frecuencia de correos, almacén, Postgres/pg_cron, panel, marca de prueba, llaves por modo,
#                          borrar_entorno, tarea nocturna y la app web (Caddy, caché, cabeceras, alias, desplegar_app.sh)
#   ensayo.sh copia        probar_restauracion.sh: copia cifrada real + restauración real
#   ensayo.sh dos          (después de «copia», antes de «apagar») levanta un SEGUNDO entorno, real, a la vez
#                          que el de prueba y comprueba el frente único (Caddy): cada nombre llega a su stack,
#                          datos separados, CORS de cada uno, portada, y que borrar el de prueba no corta al real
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
# shellcheck source=lib/frente.sh
source "$AQUI/lib/frente.sh"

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

volcar_frente() { # últimas 40 líneas del Caddy único de la máquina
  echo "  --- últimas 40 líneas de registro: frente (Caddy) ---"
  docker compose --project-directory "$FRENTE" -f "$FRENTE/compose.yml" logs --no-color --tail 40 caddy 2>&1 | sed 's/^/  | /'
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
  # La puerta: crear_entorno.sh corre comprobar_puerta.sh. En el ensayo no hay dominio ni certificado: se salta solo la parte por
  # HTTPS público; el límite por visitante de Kong (127.0.0.1) sí se prueba con el Kong real.
  export PUERTA_SIN_PUBLICO=1
  # En el ensayo TODO llega desde una sola dirección (los robots de carga y las pruebas de la nube hablan directo con
  # Kong, sin Caddy): con el límite de verdad (3000 por minuto por visitante) se frenarían entre ellos. Se sube solo
  # aquí; la prueba del límite sigue corriendo con el Kong real (manda límite+15 y exige los 429).
  export LIMITE_IP_MINUTO=30000
  # La app web servida por Caddy en su propio nombre (*.localhost: la prueba apunta con --resolve)
  export APP_HOST="$APP_HOST_ENSAYO" APP_ALIAS="$APP_ALIAS_ENSAYO"
  # 1) Solo preparar archivos y .env (sin Docker) para poder validar el Caddyfile con valores reales
  if ! MISAN_SIN_DOCKER=1 bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" --de-prueba >/dev/null 2>&1; then
    mal "crear_entorno.sh (preparación en seco) falló"; return
  fi
  cargar_entorno

  # 2) caddy validate del frente (Caddyfile + los sitios de este entorno, con sus valores reales)
  local imagen salida
  imagen=$(awk '$1 == "image:" && $2 ~ /^caddy:/ {print $2; exit}' "$DIR/compose.yml")
  if salida=$(docker run --rm -v "$FRENTE/Caddyfile:/etc/caddy/Caddyfile:ro" -v "$FRENTE/sitios:/etc/caddy/sitios:ro" "$imagen" caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1); then
    bien "Caddyfile válido con $imagen (caddy validate)"
  else
    mal "caddy validate rechazó el Caddyfile: $(printf '%s' "$salida" | tail -n 8 | tr '\n' ' ')"
  fi

  # El vigilante en el entorno de ensayo (por defecto solo va en «piloto»); el certificado aquí es el interno de Caddy.
  export VIGILANTE=1 VIGILANTE_SIN_VERIFICAR=1

  # 3) Levantar de verdad
  if ! command -v crontab >/dev/null 2>&1; then
    sudo apt-get install -y -q cron >/dev/null 2>&1 || mal "no hay crontab y no se pudo instalar cron"
  fi
  if bash "$AQUI/crear_entorno.sh" "$ENTORNO" "$API_HOST_ENSAYO" --de-prueba; then
    bien "crear_entorno.sh levantó el stack (todos los servicios sanos según Docker)"
  else
    mal "crear_entorno.sh falló al levantar el stack"
    echo "  --- quién escucha en 80/443 y contenedores de la máquina ---"
    sudo -n ss -ltnp 2>/dev/null | grep -E ':(80|443) ' | sed 's/^/  | /'
    docker ps -a --format '{{.Names}} {{.Image}} {{.Status}}' 2>/dev/null | sed 's/^/  | /'
    volcar_logs db auth rest storage kong meta studio plantillas; volcar_frente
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
pedir_otp() { # correo [data en JSON: el metadato de una cuenta nueva]
  local codigo
  printf '{"email":"%s","create_user":true%s}' "$1" "${2:+,\"data\":$2}" > "$TMP/otp.json"
  codigo=$(cab_llave "$ANON" | curl --config - -sS -o "$TMP/otp.out" -w '%{http_code}' --max-time 20 \
    -H 'Content-Type: application/json' --data-binary @"$TMP/otp.json" "$BASE/auth/v1/otp" 2>/dev/null || true)
  CUERPO_OTP=$(head -c 300 "$TMP/otp.out" 2>/dev/null || true)
  CODIGO_OTP="${codigo:-000}"
  [[ "$CODIGO_OTP" == "200" ]]
}

# Espera el correo número N (1 = el primero) para esa dirección y lo deja en $TMP/msg.json.
esperar_correo() { # correo N
  local ids
  for _ in $(seq 1 30); do
    ids=$(curl -sf "$MAILPIT_API/api/v1/messages?limit=200" 2>/dev/null \
      | jq -r --arg e "$1" '[.messages[]? | select(any(.To[]?; .Address == $e)) | .ID] | reverse | .[]' 2>/dev/null || true)
    if [[ "$(grep -c . <<< "$ids")" -ge "$2" ]]; then
      curl -sf "$MAILPIT_API/api/v1/message/$(sed -n "${2}p" <<< "$ids")" > "$TMP/msg.json" 2>/dev/null
      return
    fi
    sleep 1
  done
  return 1
}

# Comprueba asunto y cuerpo del correo de $TMP/msg.json en un idioma. Deja el código en $CODIGO_CORREO.
revisar_correo() { # es|en|fr etiqueta
  local asunto html texto pre titulo frase otras o vence
  CODIGO_CORREO=""
  asunto=$(jq -r '.Subject // ""' "$TMP/msg.json")
  html=$(jq -r '.HTML // ""' "$TMP/msg.json")
  texto=$(jq -r '.Text // ""' "$TMP/msg.json")
  case "$1" in
    en) vence="expires in 10 minutes"; pre="Your MiSan code: "; titulo="Your code to sign in to MiSan"; frase="Each time you ask to sign in"
        otras=("Tu código" "Votre code" "Escríbelo") ;;
    fr) vence="expire dans 10 minutes"; pre=$'Votre code MiSan\u00a0: '; titulo="Votre code pour vous connecter à MiSan"; frase="À chaque demande de connexion"
        otras=("Tu código" "Your code" "Escríbelo") ;;
    *)  vence="Vence en 10 minutos"; pre="Tu código de MiSan: "; titulo="Tu código para entrar a MiSan"; frase="Cada vez que pides entrar"
        otras=("Your code" "Votre code") ;;
  esac
  if [[ "${asunto:0:${#pre}}" == "$pre" && "${asunto:${#pre}}" =~ ^[0-9]{6}$ ]]; then
    CODIGO_CORREO="${asunto:${#pre}}"
    bien "correo $2: asunto en «$1» con código de 6 dígitos"
  else
    mal "correo $2: el asunto no es el de «$1» («$asunto»)"
  fi
  local fallos=""
  [[ "$html" == *"<html lang=\"$1\">"* ]] || fallos+=" html-lang"
  [[ "$html" == *"<title>$titulo</title>"* ]] || fallos+=" title"
  [[ "$html" == *"$frase"* ]] || fallos+=" cuerpo"
  [[ "$html" == *"$vence"* ]] || fallos+=" vencimiento"
  [[ -n "$CODIGO_CORREO" && "$html" == *">$CODIGO_CORREO</td>"* ]] || fallos+=" código"
  for o in "${otras[@]}"; do [[ "$html$texto" != *"$o"* ]] || fallos+=" mezcla:«$o»"; done
  [[ "$html" != *"{{"* ]] || fallos+=" plantilla-sin-pintar"
  if [[ -z "$fallos" ]]; then bien "correo $2: cuerpo completo en «$1»"
  else mal "correo $2: el cuerpo en «$1» falla en:$fallos"; fi
}

verificar_codigo() { # correo etiqueta
  local c
  printf '{"type":"email","email":"%s","token":"%s"}' "$1" "$CODIGO_CORREO" > "$TMP/verify.json"
  c=$(cab_llave "$ANON" | curl --config - -sS -o "$TMP/verify.out" -w '%{http_code}' --max-time 20 \
    -H 'Content-Type: application/json' --data-binary @"$TMP/verify.json" "$BASE/auth/v1/verify" 2>/dev/null || true)
  if [[ "$c" == "200" ]]; then bien "verify $2: el código vale"; else mal "verify $2: dio $c"; fi
}

# Cuenta nueva sin metadato, con «en», «fr» y con basura (correo de confirmación); luego, ya confirmadas, otra vez sin
# mandar nada (correo de entrada, magic_link): cada una en el idioma que quedó guardado en la cuenta.
probar_idiomas_correo() { # dominio
  local caso nombre datos idioma dir casos=(
    'sin metadato||es' 'data.idioma=en|{"idioma":"en"}|en' 'data.idioma=fr|{"idioma":"fr"}|fr'
    'data.idioma basura|{"idioma":"zz-nada"}|es' 'data.idioma que no es texto|{"idioma":{"a":[1]}}|es')
  local n=0 dirs=()
  for caso in "${casos[@]}"; do
    n=$((n + 1))
    IFS='|' read -r nombre datos idioma <<< "$caso"
    dir="idioma-$n-${RANDOM}@$1"; dirs+=("$dir")
    if ! pedir_otp "$dir" "$datos"; then mal "correo ($nombre): pedir el código dio $CODIGO_OTP: $CUERPO_OTP"; continue; fi
    if ! esperar_correo "$dir" 1; then mal "correo ($nombre): no llegó"; volcar_logs auth; continue; fi
    revisar_correo "$idioma" "de alta ($nombre)"
    verificar_codigo "$dir" "de alta ($nombre)"
  done
  sleep 33   # SMTP_MAX_FREQUENCY=30s por persona
  n=0
  for caso in "${casos[@]}"; do
    IFS='|' read -r nombre datos idioma <<< "$caso"
    dir="${dirs[$n]}"; n=$((n + 1))
    if ! pedir_otp "$dir"; then mal "correo de entrada ($nombre): pedir el código dio $CODIGO_OTP: $CUERPO_OTP"; continue; fi
    if ! esperar_correo "$dir" 2; then mal "correo de entrada ($nombre): no llegó el segundo"; volcar_logs auth; continue; fi
    revisar_correo "$idioma" "de entrada ($nombre)"
  done
}

# Un entorno que ya existe: el asunto viejo exacto pasa al nuevo; uno puesto a mano se queda. En seco, en una raíz aparte.
probar_asunto_viejo() {
  local raiz="$TMP/asunto" envf nuevo
  envf="$raiz/seco/.env"
  seco() { MISAN_RAIZ="$raiz" MISAN_SIN_DOCKER=1 APP_HOST= APP_ALIAS= bash "$AQUI/crear_entorno.sh" seco seco.localhost --de-prueba >/dev/null 2>&1; }
  seco || { mal "asunto: crear_entorno.sh en seco falló"; return; }
  nuevo=$(leer_env "$envf" ASUNTO_CODIGO)
  poner_env "$envf" ASUNTO_CODIGO 'Tu código de MiSan: {{ .Token }}'
  seco
  if [[ "$(leer_env "$envf" ASUNTO_CODIGO)" == "$nuevo" && "$nuevo" == *'"fr"'* ]]; then bien "asunto: un entorno con el valor viejo exacto pasa al de tres idiomas"
  else mal "asunto: el valor viejo no se actualizó"; fi
  poner_env "$envf" ASUNTO_CODIGO 'Mi asunto: {{ .Token }}'
  seco
  if [[ "$(leer_env "$envf" ASUNTO_CODIGO)" == 'Mi asunto: {{ .Token }}' ]]; then bien "asunto: un valor puesto a mano se respeta"
  else mal "asunto: se pisó un valor puesto a mano"; fi
  if [[ "$(compose exec -T auth printenv GOTRUE_MAILER_SUBJECTS_MAGIC_LINK 2>/dev/null)" == "$(leer_env "$ENVF" ASUNTO_CODIGO)" \
     && "$(compose exec -T auth printenv GOTRUE_MAILER_SUBJECTS_CONFIRMATION 2>/dev/null)" == "$(leer_env "$ENVF" ASUNTO_CODIGO)" ]]; then
    bien "asunto: llega entero al contenedor de auth (mismas comillas y «\$»)"
  else mal "asunto: el contenedor de auth no tiene el valor del .env"; fi
}

# Un entorno ya instalado: los valores que venían por defecto pasan a los nuevos una vez; uno puesto a mano se queda.
probar_ajustes_viejos() {
  local raiz="$TMP/ajustes" envf k
  envf="$raiz/seco/.env"
  seco() { MISAN_RAIZ="$raiz" MISAN_SIN_DOCKER=1 APP_HOST='' APP_ALIAS='' bash "$AQUI/crear_entorno.sh" seco seco.localhost --de-prueba >/dev/null 2>&1; }
  valores() { local r=""; for k in MAILER_OTP_EXP RATE_LIMIT_VERIFY RATE_LIMIT_OTP RATE_LIMIT_EMAIL_SENT; do r+="$(leer_env "$envf" "$k") "; done; printf '%s' "${r% }"; }
  seco || { mal "ajustes: crear_entorno.sh en seco falló"; return; }
  sed -i '/^AJUSTES_ENTRADA=/d; /^LIMITE_CODIGO_HORA=/d; /^LIMITE_SUBIDAS_5MIN=/d; /^OTP_LONGITUD=/d' "$envf"
  poner_env "$envf" MAILER_OTP_EXP 3600; poner_env "$envf" RATE_LIMIT_VERIFY 150; poner_env "$envf" RATE_LIMIT_OTP 77; poner_env "$envf" RATE_LIMIT_EMAIL_SENT 120
  seco
  if [[ "$(valores)" == "600 30 77 300" && "$(leer_env "$envf" LIMITE_CODIGO_HORA) $(leer_env "$envf" LIMITE_SUBIDAS_5MIN)" == "45 60" ]]; then
    bien "entorno ya instalado: los valores viejos pasan a los nuevos y el puesto a mano se respeta"
  else mal "entorno ya instalado: quedó «$(valores)» (se esperaba 600 30 77 300)"; fi
  poner_env "$envf" RATE_LIMIT_VERIFY 150
  seco
  [[ "$(leer_env "$envf" RATE_LIMIT_VERIFY)" == "150" ]] && bien "entorno ya instalado: el cambio de valores se hace una sola vez" \
    || mal "entorno ya instalado: la segunda corrida volvió a cambiar un valor"
}

# Límites de entrada en un entorno REAL (el segundo del ensayo), por HTTPS y por Kong de verdad. Usa rcurl de fase_dos.
probar_entrada_real() { # anon-real dir-real api-real portada anon-prueba
  local anon="$1" dir="$2" api="https://$3" enc="https://$4/encuesta/api" anon_p="$5" c k par m r codigos
  dc2() { docker compose --project-directory "$dir" --env-file "$dir/.env" -f "$dir/compose.yml" "$@"; }
  llamar() { # anon MÉTODO url [opciones] -> código
    local a="$1" met="$2" url="$3"; shift 3
    cab_llave "$a" | "${rcurl[@]}" --config - -o "$TMP/lim.out" -D "$TMP/lim.cab" -w '%{http_code}' -X "$met" -H 'Content-Type: application/json' "$@" "$url" 2>/dev/null || true
  }
  dc2 restart kong >/dev/null 2>&1
  # sano para Docker y no solo respondiendo: la prueba siguiente es salud.sh
  for _ in $(seq 1 60); do
    [[ "$(docker inspect -f '{{.State.Health.Status}}' "$(dc2 ps -q kong)" 2>/dev/null)" == "healthy" ]] && break
    sleep 2
  done

  for par in "POST /auth/v1/signup" "POST /auth/v1/token?grant_type=password" "POST /auth/v1/recover" "PUT /auth/v1/user"; do
    read -r m r <<< "$par"
    c=$(llamar "$anon" "$m" "$api$r" -d '{}')
    if [[ "$c" == "404" ]]; then bien "real: $par no pasa (404)"; else mal "real: $par dio $c (se esperaba 404)"; fi
    c=$(llamar "$anon_p" "$m" "https://${API_HOST_ENSAYO}$r" -d '{}')
    if [[ "$c" != "404" && "$c" != "429" && "$c" != "000" && -n "$c" ]]; then bien "pruebas: $par sigue llegando a la entrada ($c)"; else mal "pruebas: $par dio $c"; fi
  done
  c=$(llamar "$anon" POST "$api/auth/v1/token?grant_type=refresh_token" -d '{"refresh_token":"inventado"}')
  [[ "$c" == "400" ]] && bien "real: refrescar la sesión llega a la entrada (400 con un token inventado)" || mal "real: refrescar la sesión dio $c"
  c=$(llamar "$anon" GET "$api/auth/v1/user")
  [[ "$c" != "404" && "$c" != "000" ]] && bien "real: GET /auth/v1/user llega a la entrada ($c)" || mal "real: GET /auth/v1/user dio $c"

  codigos=""
  for k in $(seq 1 31); do codigos+="$(llamar "$anon" POST "$api/auth/v1/verify" -d '{"type":"email","email":"nadie@example.com","token":"000000"}') "; done
  if [[ "$(tr ' ' '\n' <<< "$codigos" | grep -n '^429$' | head -n1)" == "31:429" ]]; then bien "verificar código: 30 intentos pasan y el 31 recibe 429"
  else mal "verificar código: códigos ${codigos}"; fi
  if [[ "$(llamar "$anon" POST "$api/auth/v1/verify" -H "Origin: https://app.dos.localhost" -d '{}')" == "429" \
        && "$(cabecera_de Access-Control-Allow-Origin "$TMP/lim.cab")" == "https://app.dos.localhost" ]]; then bien "el 429 lleva CORS (la app puede mostrar el aviso)"
  else mal "el 429 no lleva CORS"; fi

  # Pedir código ({} no manda ningún correo): 15 cada 5 min, contando juntas la API y la encuesta
  codigos=""
  for k in $(seq 1 14); do codigos+="$(llamar "$anon" POST "$api/auth/v1/otp" -d '{}') "; done
  codigos+="$(llamar "$anon" POST "$enc/auth/v1/otp" -d '{}') "
  codigos+="$(llamar "$anon" POST "$enc/auth/v1/otp" -d '{}') "
  codigos+="$(llamar "$anon" POST "$api/auth/v1/otp" -d '{}') "
  if [[ "$(tr ' ' '\n' <<< "$codigos" | grep -n '^429$' | head -n1)" == "16:429" && "$codigos" == *"429 429 " ]]; then bien "pedir código: 15 pasan (API y encuesta juntas) y la 16 recibe 429"
  else mal "pedir código: códigos ${codigos}"; fi

  codigos=""
  for k in $(seq 1 61); do codigos+="$(llamar "$anon" POST "$api/storage/v1/object/fotos/limite-$k" -d '{}') "; done
  if [[ "$(tr ' ' '\n' <<< "$codigos" | grep -n '^429$' | head -n1)" == "61:429" ]]; then bien "almacén: 60 subidas pasan y la 61 recibe 429"
  else mal "almacén: códigos ${codigos}"; fi
  c=$(llamar "$anon" GET "$api/storage/v1/status")
  [[ "$c" == "200" ]] && bien "almacén: leer no gasta el cupo de subidas" || mal "almacén: leer tras el tope dio $c"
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
    volcar_frente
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
      volcar_frente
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
  [[ "$(cabecera_de Strict-Transport-Security "$TMP/app_s.txt")" == "max-age=31536000; includeSubDomains" ]] || fallos_s+=" Strict-Transport-Security"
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

  "${app_curl[@]}" -o /dev/null -A 'Mozilla/5.0 (ensayo) Firefox/1' "$ua/" 2>/dev/null
  sleep 1
  sal=$(python3 -I "$AQUI/visitas.py" "$ENTORNO" --hoy 2>&1); rc=$?
  if (( rc == 0 )) && grep -qE '^(visitas anotadas: [1-9]|AVISO: la base todavía no tiene)' <<< "$sal"; then bien "visitas.py contra la base: $(tail -n 1 <<< "$sal")"
  else mal "visitas.py contra la base: salida $rc: $(tail -n 2 <<< "$sal" | tr '\n' ' ')"; fi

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
          mal "correo: el cuerpo NO es de nuestra plantilla; GoTrue usó la suya (no pudo leer http://plantillas:8081/*.html o no usó la plantilla)"
          volcar_logs auth plantillas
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

  # ---- b2) El correo sale en el idioma de la cuenta (plantillas y asunto con ramas, GoTrue de verdad) ----
  if (( email_ok == 1 )); then probar_idiomas_correo "${correo##*@}"; fi
  probar_asunto_viejo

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
  # La del servidor más las guardadas en el repositorio (age_publicas.txt, una por línea).
  local esperadas=1
  [[ -f "$(dirname "${BASH_SOURCE[0]}")/age_publicas.txt" ]] && esperadas=$(( 1 + $(grep -cE '^age1' "$(dirname "${BASH_SOURCE[0]}")/age_publicas.txt" || true) ))
  if [[ "$(grep -c . "$DIR/age_publica.txt" 2>/dev/null || true)" == "$esperadas" ]]; then bien "age_publica.txt tiene la llave del servidor y las del repositorio ($esperadas en total, sin AGE_PUBLICA)"
  else mal "age_publica.txt debería tener $esperadas destinatario(s) en un entorno sin AGE_PUBLICA"; fi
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
    [[ "$RAIZ_MISAN/$real" == */misan/ensayo-real ]] && rm -rf -- "${RAIZ_MISAN:?}/$real" "${FRENTE:?}/sitios/$real.caddy" "${FRENTE_WEB:?}/$real"
  else
    mal "no se pudo crear el entorno sin marca en seco"
  fi


  # ---- Código por correo: vence en 10 min, 6 cifras y cupo global de correos ----
  local var val
  for par in GOTRUE_MAILER_OTP_EXP=600 GOTRUE_MAILER_OTP_LENGTH=6 GOTRUE_RATE_LIMIT_VERIFY=30 GOTRUE_RATE_LIMIT_OTP=15 GOTRUE_RATE_LIMIT_EMAIL_SENT=300; do
    var="${par%%=*}"; val=$(compose exec -T auth printenv "$var" 2>/dev/null | tr -d '\r')
    if [[ "$val" == "${par#*=}" ]]; then bien "auth: $par"; else mal "auth: $var es «$val» (se esperaba ${par#*=})"; fi
  done
  probar_ajustes_viejos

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
  if (( pb == 31 )) && (( pc == 31 )); then
    bien "límite por persona: la IP .7 llegó al 429 en la n.º $pb y la .8, justo después, empezó libre (primer 429 en la n.º $pc; 0 = ninguno)"
  else
    mal "límite por persona: .7 primer 429 en la n.º $pb y .8 en la n.º $pc (se esperaba el primer 429 en la n.º 31 para cada una; códigos .7: ${ra}) (¿GOTRUE_RATE_LIMIT_HEADER no se aplicó?)"
    volcar_logs auth
  fi
  # Entorno limpio: los contadores viven en la memoria de auth y de Kong; reiniciarlos los vacía
  compose restart auth kong >/dev/null 2>&1
  for _ in $(seq 1 60); do
    [[ "$(cab_llave "$ANON" | curl --config - -sS -o /dev/null -w '%{http_code}' --max-time 5 "$BASE/auth/v1/health" 2>/dev/null || true)" == "200" ]] && break
    sleep 1
  done

  local cron_actual
  cron_actual=$(crontab -l 2>/dev/null || true)
  if command -v crontab >/dev/null 2>&1 && grep -qE "# misan-copia:${ENTORNO}\$" <<< "$cron_actual"; then
    bien "tarea nocturna de copia instalada en el crontab (07:30 UTC)"
  else
    mal "la tarea nocturna de copia NO quedó en el crontab"
  fi
  if grep -qE "^17 4 \* \* \* .*visitas\.py ${ENTORNO} .*# misan-visitas:${ENTORNO}\$" <<< "$cron_actual" && [[ -f "$RAIZ_MISAN/infra/visitas.py" ]]; then
    bien "tarea diaria de visitas instalada en el crontab (04:17 UTC) con su script fijo"
  else
    mal "la tarea diaria de visitas NO quedó instalada"
  fi
  if sal=$(env -u MISAN_RAIZ bash "$AQUI/pruebas/probar_visitas.sh" 2>&1); then bien "visitas.py con un registro inventado (probar_visitas.sh)"
  else mal "probar_visitas.sh falló: $(grep 'PRUEBA MAL' <<< "$sal" | head -n 3 | cut -c1-200 | tr '\n' ' ')"; fi
  if [[ -x "$RAIZ_MISAN/infra/copia_nocturna.sh" ]]; then bien "scripts fijos para la tarea nocturna en $RAIZ_MISAN/infra"
  else mal "no están los scripts fijos en $RAIZ_MISAN/infra"; fi
  probar_vigilante_real
}

# =====================================================================
# Vigilante contra el stack real del ensayo: tarea instalada, «bien», y «mal» al parar un servicio (sin destinatario).
# Las transiciones y los correos (SMTP de mentira) van en pruebas/probar_vigilante.sh.
probar_vigilante_real() {
  local sal cron_actual estado="$DIR/vigilante_estado"
  cron_actual=$(crontab -l 2>/dev/null || true)
  if grep -qE "^\*/5 \* \* \* \* .*vigilante\.sh correr ${ENTORNO} .*# misan-vigilante:${ENTORNO}\$" <<< "$cron_actual" \
     && [[ -f "$RAIZ_MISAN/infra/vigilante.sh" && -f "$RAIZ_MISAN/infra/lib/vigilante_correo.py" ]]; then
    bien "vigilante instalado en el crontab cada 5 min con sus scripts fijos"
  else mal "el vigilante NO quedó instalado"; fi
  vigilar() { VIGILANTE_SIN_VERIFICAR=1 bash "$RAIZ_MISAN/infra/vigilante.sh" correr "$ENTORNO" >/dev/null 2>&1; }
  # «comprobar» reinició auth y Docker lo da por «starting» hasta su siguiente comprobación
  esperar_sano() { # servicio
    for _ in $(seq 1 60); do
      [[ "$(docker inspect -f '{{.State.Health.Status}}' "$(compose ps -q "$1")" 2>/dev/null)" == "healthy" ]] && return 0
      sleep 2
    done
  }
  esperar_sano auth
  esperar_sano kong
  local t0=$SECONDS
  vigilar || mal "vigilante.sh correr salió con error sin destinatario"
  local tardo=$((SECONDS - t0))
  if [[ "$(leer_env "$estado" RESULTADO)" == "bien" ]] && (( tardo < 20 )); then bien "vigilante: stack sano = bien, en ${tardo} s y sin destinatario no falla"
  else mal "vigilante con el stack sano: $(leer_env "$estado" RESULTADO) ($(leer_env "$estado" DETALLE)) en ${tardo} s"; fi
  compose stop storage >/dev/null 2>&1
  vigilar; vigilar
  if [[ "$(leer_env "$estado" RESULTADO)" == "mal" && "$(leer_env "$estado" DETALLE)" == *"el contenedor storage"* ]]; then
    bien "vigilante: con storage parado dice «$(leer_env "$estado" DETALLE)»"
  else mal "vigilante no detectó storage parado: $(leer_env "$estado" DETALLE)"; fi
  compose start storage >/dev/null 2>&1
  esperar_sano storage
  vigilar
  if [[ "$(leer_env "$estado" RESULTADO)" == "bien" ]]; then bien "vigilante: con storage de vuelta = bien"
  else mal "vigilante tras recuperar storage: $(leer_env "$estado" DETALLE)"; fi
  sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$ENTORNO" 2>&1)
  if grep -qE '^AVISO  vigilante: corre cada 5 min .*no hay destinatario' <<< "$sal"; then bien "salud.sh avisa que el vigilante no tiene destinatario"
  else mal "salud.sh no dijo lo esperado del vigilante: $(grep vigilante <<< "$sal" | head -n 2 | tr '\n' ' ')"; fi
  echo 'alerta-ensayo@example.com' | bash "$AQUI/vigilante.sh" poner-correo "$ENTORNO" >/dev/null 2>&1
  sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$ENTORNO" 2>&1)
  if grep -qE '^OK     vigilante: corre cada 5 min, último hace [0-9]+ min$' <<< "$sal" && [[ "$sal" != *alerta-ensayo* ]]; then bien "salud.sh: vigilante OK, sin mostrar el destinatario"
  else mal "salud.sh con destinatario: $(grep vigilante <<< "$sal" | head -n 2 | tr '\n' ' ')"; fi
  rm -f -- "${DIR:?}/alerta_correo.txt"
  if sal=$(env -u MISAN_RAIZ -u MISAN_COPIAS -u VIGILANTE -u VIGILANTE_SIN_VERIFICAR bash "$AQUI/pruebas/probar_vigilante.sh" 2>&1); then
    bien "vigilante: avisos y recuperación con SMTP de mentira (probar_vigilante.sh, $(grep -c 'PRUEBA bien' <<< "$sal") comprobaciones)"
  else mal "probar_vigilante.sh falló: $(grep 'PRUEBA MAL' <<< "$sal" | head -n 3 | cut -c1-200 | tr '\n' ' ')"; fi
}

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
  local del_repo=0
  [[ -f "$AQUI/age_publicas.txt" ]] && del_repo=$(grep -cE '^age1' "$AQUI/age_publicas.txt" || true)
  if [[ "$n" == "$(( 2 + del_repo ))" ]]; then bien "AGE_PUBLICA se añade sin duplicar ($n destinatarios tras añadirla dos veces)"
  else mal "age_publica.txt tiene $n destinatario(s); se esperaban $(( 2 + del_repo ))"; fi
  sleep 1
  bash "$AQUI/copia_nocturna.sh" "$ENTORNO" || mal "la copia nocturna con dos destinatarios falló"
  dir=$(find "$MISAN_COPIAS/$ENTORNO" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | tail -n 1)
  h1=$(age -d -i "$DIR/age_servidor.key" "$dir/base.dump.age" 2>/dev/null | head -c 5 || true)
  h2=$(age -d -i "$tmpk/otra.txt" "$dir/base.dump.age" 2>/dev/null | head -c 5 || true)
  if [[ "$h1" == "PGDMP" && "$h2" == "PGDMP" ]]; then bien "la copia se descifra con la llave del servidor Y con la llave añadida por AGE_PUBLICA"
  else mal "la copia no se abre con ambas llaves (servidor: «${h1:0:5}», añadida: «${h2:0:5}»)"; fi
  rm -rf "$tmpk"

  # 2b) Copias fuera del servidor: la marca y lo que dice salud.sh (con un rclone de mentira)
  # «comprobar» acaba reiniciando auth: Docker lo da por «starting» hasta su siguiente comprobación
  for _ in $(seq 1 60); do
    [[ "$(docker inspect -f '{{.State.Health.Status}}' "$(compose ps -q auth)" 2>/dev/null)" == "healthy" ]] && break
    sleep 2
  done
  salud_copias() { sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$ENTORNO" 2>&1); rc=$?; }
  salud_copias
  if (( rc == 0 )) && grep -q '^AVISO  copias: solo en este servidor (falta el destino de fuera)$' <<< "$sal"; then bien "salud: sin destino de fuera avisa y no falla"
  else mal "salud sin destino de fuera: salida $rc; $(grep -E '^FALLA|copias' <<< "$sal" | head -n 5 | tr '\n' ' ')"; fi
  local falso; falso=$(mktemp -d)
  printf '#!/bin/sh\nexit 1\n' > "$falso/rclone"; chmod +x "$falso/rclone"
  sleep 1
  PATH="$falso:$PATH" COPIA_RCLONE_DESTINO=mentira:copias bash "$AQUI/copia.sh" "$ENTORNO" >/dev/null 2>&1; rc=$?
  if (( rc == 2 )) && [[ ! -e "$DIR/subida_fuera.txt" ]]; then bien "copia.sh: si la subida falla no deja marca (salida 2)"
  else mal "copia.sh con subida fallida: salida $rc o dejó marca"; fi
  printf '#!/bin/sh\nexit 0\n' > "$falso/rclone"
  sleep 1
  PATH="$falso:$PATH" COPIA_RCLONE_DESTINO=mentira:copias bash "$AQUI/copia.sh" "$ENTORNO" >/dev/null 2>&1; rc=$?
  if (( rc == 0 )) && date -d "$(cat "$DIR/subida_fuera.txt" 2>/dev/null)" >/dev/null 2>&1 && [[ -s "$DIR/subida_fuera.txt" ]]; then bien "copia.sh: al subir bien deja la marca con fecha"
  else mal "copia.sh con subida buena no dejó la marca (salida $rc)"; fi
  echo 'mentira:copias' > "$DIR/rclone_destino.txt"
  salud_copias
  if (( rc == 0 )) && grep -q '^OK     copias fuera del servidor: la última hace 0 h$' <<< "$sal"; then bien "salud: con destino y subida reciente, OK"
  else mal "salud con subida reciente: salida $rc o sin el OK"; fi
  date -u -d '37 hours ago' +%Y-%m-%dT%H:%M:%SZ > "$DIR/subida_fuera.txt"
  salud_copias
  if (( rc == 1 )) && grep -q '^FALLA  copias fuera del servidor: la última hace 37 h' <<< "$sal"; then bien "salud: última subida de hace 37 h -> falla"
  else mal "salud con subida vieja: salida $rc o sin la FALLA"; fi
  rm -rf "$falso" "$DIR/rclone_destino.txt" "$DIR/subida_fuera.txt"

  # 2c) copias_fuera.sh sobre el stack de verdad (llaves inventadas; el remoto de S3 se cambia por una carpeta)
  local cf; cf=$(mktemp -d)
  sal=$(printf '%s\n%s\ncubo-inventado us-east-1\n' "AKIA""INVENTADA0000001" "Inventada/Secreta+DeMentira""0000000000000" \
    | RCLONE_CONFIG="$cf/rclone.conf" bash "$AQUI/copias_fuera.sh" poner "$ENTORNO" 2>&1); rc=$?
  if (( rc == 0 )) && command -v rclone >/dev/null; then bien "copias_fuera.sh poner (con rclone instalado por apt si faltaba)"
  else mal "copias_fuera.sh poner: salida $rc: $(tail -n 3 <<< "$sal" | tr '\n' ' ')"; fi
  printf '[misan-s3]\ntype = alias\nremote = %s\n' "$cf/fuera" > "$cf/rclone.conf"
  # sin copias locales: «probar» hace una completa
  sal=$(MISAN_COPIAS="$cf/copias" RCLONE_CONFIG="$cf/rclone.conf" bash "$AQUI/copias_fuera.sh" probar "$ENTORNO" 2>&1); rc=$?
  if (( rc == 0 )) && [[ "$sal" == *"se hace una completa"* && "$sal" == *"COPIA FUERA comprobada"* ]]; then bien "copias_fuera.sh probar sin copia local: hace una completa y la comprueba fuera"
  else mal "copias_fuera.sh probar: salida $rc: $(tail -n 4 <<< "$sal" | tapar | tr '\n' ' ')"; fi
  salud_copias
  if grep -q '^OK     copias fuera del servidor: la última hace 0 h$' <<< "$sal"; then bien "salud: tras copias_fuera.sh probar, OK copias fuera del servidor"
  else mal "salud tras probar: $(grep -E 'copias' <<< "$sal" | tr '\n' ' ')"; fi
  sal=$(RCLONE_CONFIG="$cf/rclone.conf" bash "$AQUI/copias_fuera.sh" estado "$ENTORNO" 2>&1)
  if grep -qx 'copias fuera: 1' <<< "$sal"; then bien "copias_fuera.sh estado cuenta la copia de fuera"
  else mal "copias_fuera.sh estado: $(tr '\n' ' ' <<< "$sal")"; fi
  RCLONE_CONFIG="$cf/rclone.conf" bash "$AQUI/copias_fuera.sh" quitar "$ENTORNO" >/dev/null 2>&1
  if [[ ! -e "$DIR/rclone_destino.txt" ]] && ! grep -q misan-s3 "$cf/rclone.conf"; then bien "copias_fuera.sh quitar deja el entorno sin destino"
  else mal "copias_fuera.sh quitar dejó restos"; fi
  rm -rf "$cf"

  # 2d) La prueba completa con datos inventados (remoto local y S3 de mentira); cada línea cuenta
  local linea
  sal=$(bash "$AQUI/pruebas/probar_copias_fuera.sh" 2>&1); rc=$?
  while IFS= read -r linea; do
    case "$linea" in
      "PRUEBA bien: "*) bien "copias fuera: ${linea#PRUEBA bien: }" ;;
      "PRUEBA MAL: "*) mal "copias fuera: ${linea#PRUEBA MAL: }" ;;
    esac
  done <<< "$sal"
  if (( rc != 0 )) || ! grep -q '^RESULTADO copias fuera: todo bien$' <<< "$sal"; then
    mal "probar_copias_fuera.sh salió con $rc"; tail -n 8 <<< "$sal" | sed 's/^/  | /'
  fi

  # 2e) Recogida desde casa: con las copias de verdad de este stack (authorized_keys de mentira, en un HOME aparte)
  local casa forzado nombre suma
  casa=$(mktemp -d)
  ssh-keygen -q -t ed25519 -N '' -f "$casa/llave"
  sal=$(HOME="$casa" bash "$AQUI/copias_recoger.sh" permitir "$ENTORNO" < "$casa/llave.pub" 2>&1); rc=$?
  forzado=$(sed -n 's/^restrict,command="\([^"]*\)".*/\1/p' "$casa/.ssh/authorized_keys" 2>/dev/null)
  if (( rc == 0 )) && [[ -n "$forzado" ]]; then bien "copias_recoger.sh permitir sobre el stack de verdad"
  else mal "copias_recoger.sh permitir: salida $rc: $(tail -n 3 <<< "$sal" | tr '\n' ' ')"; fi
  SSH_ORIGINAL_COMMAND=lista /bin/sh -c "$forzado" > "$casa/lista" 2>&1
  read -r nombre _ suma <<< "$(grep '_base\.dump\.age ' "$casa/lista" | tail -n 1)"
  if [[ -n "$nombre" && "$(SSH_ORIGINAL_COMMAND="dame $nombre" /bin/sh -c "$forzado" | sha256sum | cut -c1-64)" == "$suma" ]]; then
    bien "lista y dame entregan la copia real con su sha256"
  else mal "lista/dame sobre la copia real no coinciden"; fi
  salud_copias
  if grep -q '^OK     copias en casa: última recogida hace 0 h$' <<< "$sal"; then bien "salud: tras la recogida, OK copias en casa"
  else mal "salud tras la recogida: $(grep -E 'en casa' <<< "$sal" | tr '\n' ' ')"; fi
  HOME="$casa" bash "$AQUI/copias_recoger.sh" quitar "$ENTORNO" >/dev/null 2>&1
  rm -rf "${casa:?}"

  # 2f) La prueba de la recogida con datos inventados (con un sshd local si lo hay); cada línea cuenta
  sal=$(bash "$AQUI/pruebas/probar_recoger.sh" 2>&1); rc=$?
  while IFS= read -r linea; do
    case "$linea" in
      "PRUEBA bien: "*) bien "recogida en casa: ${linea#PRUEBA bien: }" ;;
      "PRUEBA MAL: "*) mal "recogida en casa: ${linea#PRUEBA MAL: }" ;;
    esac
  done <<< "$sal"
  if (( rc != 0 )) || ! grep -q '^RESULTADO recogida en casa: todo bien$' <<< "$sal"; then
    mal "probar_recoger.sh salió con $rc"; tail -n 15 <<< "$sal" | sed 's/^/  | /'
  fi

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
# Dos entornos a la vez en la misma máquina, detrás del mismo frente (un solo Caddy en 80/443).
# «ensayo» es el de prueba (ya levantado); «ensayo-dos» es REAL (sin marca) y se crea aquí.
# Al final se borra el de prueba MIENTRAS se le piden páginas seguidas al real.
# shellcheck disable=SC2015  # «prueba && bien || mal»: bien nunca falla
fase_dos() {
  requiere docker curl jq python3 || return
  cargar_entorno
  local E2=ensayo-dos API2=api.dos.localhost APP2=app.dos.localhost POR2=portada.dos.localhost ALI2=www.dos.localhost
  local ANON1="$ANON" DIR2="$RAIZ_MISAN/ensayo-dos" ENVF2 ANON2 sal rc c acao obtenido cuerpo
  TMP=$(mktemp -d); chmod 700 "$TMP"
  trap 'rm -rf "$TMP"' RETURN
  local rcurl=(curl -ksS --max-time 15 --resolve "${API_HOST_ENSAYO}:443:127.0.0.1" --resolve "${API2}:443:127.0.0.1"
    --resolve "${APP2}:443:127.0.0.1" --resolve "${POR2}:443:127.0.0.1" --resolve "${ALI2}:443:127.0.0.1")

  # 0) Como en un servidor ya instalado: un frente sin el volumen de registros lo gana al volver a correr crear_entorno.sh
  montajes_frente() { docker inspect -f '{{range .Mounts}}{{.Destination}} {{end}}' "$(docker compose --project-directory "$FRENTE" -f "$FRENTE/compose.yml" ps -q caddy)" 2>/dev/null; }
  sed -i '/:\/var\/log\/misan/d' "$FRENTE/compose.yml"
  docker compose --project-directory "$FRENTE" -f "$FRENTE/compose.yml" up -d --wait >/dev/null 2>&1
  [[ "$(montajes_frente)" != *"/var/log/misan"* ]] || mal "no se pudo dejar el frente como el de antes"

  # 1) Levantar el segundo entorno (real: sin --de-prueba) con app y portada
  if APP_HOST="$APP2" PORTADA_HOST="$POR2" PORTADA_ALIAS="$ALI2" bash "$AQUI/crear_entorno.sh" "$E2" "$API2"; then
    bien "crear_entorno.sh levantó un segundo entorno (real) con el primero ya en marcha"
  else
    mal "crear_entorno.sh no pudo levantar el segundo entorno a la vez que el primero"
    volcar_frente
    return
  fi
  [[ "$(montajes_frente)" == *"/var/log/misan"* ]] && bien "frente ya instalado: se recreó con el volumen del registro de accesos" \
    || mal "frente ya instalado: no ganó el volumen del registro de accesos"
  ENVF2="$DIR2/.env"
  ANON2=$(leer_env "$ENVF2" ANON_KEY)
  [[ -f "$DIR2/ES_DE_PRUEBA" ]] && mal "el segundo entorno tiene la marca ES_DE_PRUEBA y no debería"
  if [[ "$ANON1" != "$ANON2" && "$(leer_env "$ENVF" JWT_SECRET)" != "$(leer_env "$ENVF2" JWT_SECRET)" ]]; then
    bien "los dos entornos tienen llaves y secretos distintos"
  else
    mal "los dos entornos comparten llave anon o JWT_SECRET"
  fi
  if [[ "$(leer_env "$ENVF" PUERTO_KONG)" != "$(leer_env "$ENVF2" PUERTO_KONG)" && "$(leer_env "$ENVF" PUERTO_PG)" != "$(leer_env "$ENVF2" PUERTO_PG)" ]]; then
    bien "cada entorno tiene sus propios puertos locales (Kong $(leer_env "$ENVF" PUERTO_KONG) y $(leer_env "$ENVF2" PUERTO_KONG))"
  else
    mal "los dos entornos comparten puerto local de Kong o de Postgres"
  fi
  # Esperar a que el frente sirva el nombre nuevo
  for _ in $(seq 1 30); do
    c=$(cab_llave "$ANON2" | "${rcurl[@]}" --config - -o /dev/null -w '%{http_code}' "https://${API2}/auth/v1/health" 2>/dev/null || true)
    [[ "$c" == "200" ]] && break
    sleep 1
  done

  # 2) Cada nombre llega a SU stack: la llave de uno no vale en el otro
  codigo_con() { # llave host -> código de /auth/v1/health
    cab_llave "$1" | "${rcurl[@]}" --config - -o /dev/null -w '%{http_code}' "https://$2/auth/v1/health" 2>/dev/null || true
  }
  c=$(codigo_con "$ANON2" "$API2");            [[ "$c" == "200" ]] && bien "frente: $API2 con su llave -> 200" || mal "frente: $API2 con su llave -> $c"
  c=$(codigo_con "$ANON1" "$API_HOST_ENSAYO"); [[ "$c" == "200" ]] && bien "frente: $API_HOST_ENSAYO con su llave -> 200" || mal "frente: $API_HOST_ENSAYO con su llave -> $c"
  c=$(codigo_con "$ANON1" "$API2");            [[ "$c" == "401" ]] && bien "frente: $API2 rechaza la llave del otro entorno (401: llega a SU stack)" || mal "frente: $API2 con la llave del otro dio $c (se esperaba 401)"
  c=$(codigo_con "$ANON2" "$API_HOST_ENSAYO"); [[ "$c" == "401" ]] && bien "frente: $API_HOST_ENSAYO rechaza la llave del otro entorno (401)" || mal "frente: $API_HOST_ENSAYO con la llave del otro dio $c (se esperaba 401)"

  # 3) Datos separados: una fila escrita en uno no aparece en el otro
  psql_en() { # entorno args... (como supabase_admin)
    local d="$RAIZ_MISAN/$1"; shift
    docker compose --project-directory "$d" --env-file "$d/.env" -f "$d/compose.yml" exec -T db psql -U supabase_admin -h localhost -d postgres -At "$@" 2>&1
  }
  psql_en "$E2" -c "create table public.aislamiento_dos(v text); insert into public.aislamiento_dos values ('solo-dos');" >/dev/null
  psql_en "$ENTORNO" -c "create table public.aislamiento_uno(v text); insert into public.aislamiento_uno values ('solo-uno');" >/dev/null
  obtenido=$(psql_en "$ENTORNO" -c "select coalesce(to_regclass('public.aislamiento_dos')::text, 'no-existe')")
  [[ "$obtenido" == "no-existe" ]] && bien "datos: la tabla escrita en el segundo entorno NO existe en el primero" || mal "datos: la tabla del segundo entorno apareció en el primero («${obtenido:0:80}»)"
  obtenido=$(psql_en "$E2" -c "select coalesce(to_regclass('public.aislamiento_uno')::text, 'no-existe')")
  [[ "$obtenido" == "no-existe" ]] && bien "datos: la tabla escrita en el primer entorno NO existe en el segundo" || mal "datos: la tabla del primer entorno apareció en el segundo («${obtenido:0:80}»)"
  obtenido=$(psql_en "$E2" -c "select v from public.aislamiento_dos")
  [[ "$obtenido" == "solo-dos" ]] && bien "datos: el segundo entorno conserva su propia fila" || mal "datos: el segundo entorno no devolvió su fila"

  # 4) CORS: cada API acepta solo el origen de SU app
  acao_de() { # api origen -> Allow-Origin del preflight
    "${rcurl[@]}" -X OPTIONS -o /dev/null -D "$TMP/pre.txt" -H "Origin: $2" -H 'Access-Control-Request-Method: GET' "https://$1/rest/v1/" 2>/dev/null
    cabecera_de Access-Control-Allow-Origin "$TMP/pre.txt"
  }
  acao=$(acao_de "$API2" "https://$APP2");               [[ "$acao" == "https://$APP2" ]] && bien "CORS: $API2 acepta https://$APP2" || mal "CORS: $API2 con el origen de su app dio «${acao:-ninguno}»"
  acao=$(acao_de "$API2" "$ORIGEN_BUENO");               [[ -z "$acao" ]] && bien "CORS: $API2 rechaza la app del otro entorno" || mal "CORS: $API2 aceptó $ORIGEN_BUENO («$acao»)"
  acao=$(acao_de "$API_HOST_ENSAYO" "https://$APP2");    [[ -z "$acao" ]] && bien "CORS: $API_HOST_ENSAYO rechaza la app del segundo entorno" || mal "CORS: $API_HOST_ENSAYO aceptó https://$APP2 («$acao»)"
  acao=$(acao_de "$API_HOST_ENSAYO" "$ORIGEN_BUENO");    [[ "$acao" == "$ORIGEN_BUENO" ]] && bien "CORS: $API_HOST_ENSAYO sigue aceptando su app" || mal "CORS: $API_HOST_ENSAYO con su app dio «${acao:-ninguno}»"

  # 5) Paquetes de ejemplo para la app y la portada del segundo entorno
  local pk="$TMP/paq"
  armar_portada() { # sha marca archivo.tgz
    rm -rf "$pk"; mkdir -p "$pk"
    printf '<html>%s</html>\n' "$2" > "$pk/index.html"
    printf '{"version":"1.0.0","sha":"%s"}\n' "$1" > "$pk/ahora.json"
    echo 'css' > "$pk/estilo.css"
    echo 'css' > "$pk/portada.3fa9c2b1.css"
    tar -czf "$3" -C "$pk" .
  }
  armar_portada p1111111 PORTADA-UNO "$TMP/por1.tgz"
  armar_portada p2222222 PORTADA-DOS "$TMP/por2.tgz"
  rm -rf "$pk"; mkdir -p "$pk"
  echo '<html>app</html>' > "$pk/index.html"; echo b > "$pk/flutter_bootstrap.js"; echo '{"version":"1.0.0+1","sha":"v1111111"}' > "$pk/ahora.json"
  tar -czf "$TMP/uno_app.tgz" -C "$pk" .

  # app sin versión: 503; un paquete de portada (sin flutter_bootstrap.js) NO vale como app
  cuerpo=$("${rcurl[@]}" -o /dev/null -w '%{http_code}' "https://${APP2}/" 2>/dev/null || true)
  [[ "$cuerpo" == "503" ]] && bien "app del segundo entorno sin versión: 503 «se está preparando»" || mal "app del segundo entorno sin versión dio $cuerpo (se esperaba 503)"
  if bash "$AQUI/desplegar_app.sh" "$E2" "$TMP/por1.tgz" >/dev/null 2>&1; then mal "desplegar_app.sh aceptó un paquete sin flutter_bootstrap.js"
  else bien "desplegar_app.sh exige flutter_bootstrap.js (un paquete de portada no vale como app)"; fi

  # 5b) Android: la firma fija y el APK en /android/ del dominio de la portada (aún SIN portada publicada)
  local fa="$AQUI/firma_android.sh" pa="$AQUI/publicar_apk.sh" H1 H2 apk_url
  sal=$(bash "$fa" --asegurar 2>&1)
  if [[ "$sal" =~ ^FIRMA\ lista\ sha256=([0-9a-f]{64})\ creada=(si|no)$ ]]; then H1="${BASH_REMATCH[1]}"; bien "firma android: --asegurar dejó la firma lista ($sal)"
  else H1=""; mal "firma android: --asegurar dio «${sal:0:120}»"; fi
  sal=$(bash "$fa" --asegurar 2>&1); H2="${sal#*sha256=}"; H2="${H2%% *}"
  [[ "$sal" == *"creada=no" && "$H2" == "$H1" ]] && bien "firma android: la segunda vez dice creada=no con la misma huella" || mal "firma android: la segunda corrida dio «${sal:0:120}»"
  local FR="$RAIZ_MISAN/firma/android"
  if [[ "$(stat -c %a "$RAIZ_MISAN/firma" "$FR" | sort -u)" == "700" && "$(stat -c %a "$FR/misan.p12" "$FR/misan.clave" | sort -u)" == "600" ]]; then bien "firma android: permisos 700 (carpetas) y 600 (almacén y contraseña)"
  else mal "firma android: permisos distintos de 700/600"; fi
  if openssl pkcs12 -info -noout -passin "file:$FR/misan.clave" -in "$FR/misan.p12" >/dev/null 2>&1; then bien "firma android: el almacén abre con su contraseña (openssl)"
  else mal "firma android: el almacén NO abre con su contraseña"; fi
  if command -v keytool >/dev/null 2>&1; then
    if keytool -list -storetype PKCS12 -keystore "$FR/misan.p12" -storepass:file "$FR/misan.clave" 2>/dev/null | grep -q '^misan,'; then bien "firma android: keytool lista el alias misan"
    else mal "firma android: keytool no abre el almacén"; fi
  fi
  # App Links: /.well-known/assetlinks.json en el anfitrión de la app, con la huella pública de ESTA firma
  bash "$AQUI/assetlinks.sh" "$E2" >/dev/null 2>&1 && bien "assetlinks.sh corrió sin error" || mal "assetlinks.sh falló"
  c=$("${rcurl[@]}" -o "$TMP/al.json" -D "$TMP/al.txt" -w '%{http_code}' "https://${APP2}/.well-known/assetlinks.json" 2>/dev/null || true)
  hal=$(jq -r '.[0].target.sha256_cert_fingerprints[0] // empty' "$TMP/al.json" 2>/dev/null || true)
  if [[ "$c" == "200" && "$(cabecera_de Content-Type "$TMP/al.txt" | sed 's/;.*//')" == "application/json" && "$(cabecera_de Cache-Control "$TMP/al.txt")" == "max-age=300" \
        && "$(jq -r '.[0].target.package_name' "$TMP/al.json" 2>/dev/null)" == "com.misanrd.misan" && "$hal" =~ ^([0-9A-F]{2}:){31}[0-9A-F]{2}$ ]]; then
    bien "assetlinks: 200, application/json, max-age=300, paquete com.misanrd.misan y huella con forma AA:BB:…"
  else mal "assetlinks: dio «${c:-?}» / Content-Type «$(cabecera_de Content-Type "$TMP/al.txt")» / Cache-Control «$(cabecera_de Cache-Control "$TMP/al.txt")» / huella «${hal:0:12}»"; fi
  [[ "$(tr -d ':' <<< "$hal" | tr 'A-F' 'a-f')" == "$H1" ]] && bien "assetlinks: la huella es la de la firma ($H1)" || mal "assetlinks: la huella no coincide con la de la firma"
  cuerpo=$("${rcurl[@]}" -o /dev/null -w '%{http_code}' "https://${APP2}/" 2>/dev/null || true)
  [[ "$cuerpo" == "503" ]] && bien "assetlinks: el resto de la app sigue igual (sin versión: 503)" || mal "assetlinks: la app sin versión dio $cuerpo (se esperaba 503)"
  [[ ! -e "$FRENTE_WEB/$E2/android/ultima.json" ]] && bien "android: sin APK publicado todavía" || mal "android: ya hay un ultima.json antes de publicar"
  [[ "$(bash "$pa" "$E2" --estado 2>&1)" == "APK sin publicar" ]] && bien "android: publicar_apk.sh --estado dice «APK sin publicar»" || mal "android: --estado inicial inesperado"
  mkdir -p "$TMP/apk"; echo '<manifest/>' > "$TMP/apk/AndroidManifest.xml"; echo uno > "$TMP/apk/classes.dex"
  ( cd "$TMP/apk" && python3 -I -c 'import zipfile; z = zipfile.ZipFile("../falso.apk", "w"); z.write("AndroidManifest.xml"); z.write("classes.dex"); z.close()' )
  echo 'no es apk' > "$TMP/noapk.apk"
  bash "$pa" "$E2" "$TMP/noapk.apk" 1.0.0 1 >/dev/null 2>&1 && mal "publicar_apk.sh aceptó un archivo que no es APK" || bien "publicar_apk.sh rechaza un archivo que no es APK"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0 1 >/dev/null 2>&1 && mal "publicar_apk.sh aceptó la versión 1.0" || bien "publicar_apk.sh rechaza una versión mal escrita"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.0 5 >/dev/null 2>&1 && bien "publicar_apk.sh publicó un APK falso mínimo (1.0.0+5)" || mal "publicar_apk.sh no pudo publicar el APK falso"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.1 4 >/dev/null 2>&1 && mal "publicar_apk.sh aceptó una compilación menor" || bien "publicar_apk.sh rechaza una compilación menor que la publicada"
  apk_url="https://${POR2}/android/MiSan-1.0.0-5.apk"
  comprobar_android() { # etiqueta (para los mensajes)
    "${rcurl[@]}" -o "$TMP/u.json" -D "$TMP/u.txt" "https://${POR2}/android/ultima.json" 2>/dev/null
    c=$(head -n1 "$TMP/u.txt" | tr -d '\r' | awk '{print $2}')
    if [[ "$c" == "200" && "$(cabecera_de Cache-Control "$TMP/u.txt")" == "no-store" && "$(cabecera_de Content-Type "$TMP/u.txt" | sed 's/;.*//')" == "application/json" \
          && "$(jq -r '.url' "$TMP/u.json" 2>/dev/null)" == "$apk_url" ]]; then bien "android ($1): /android/ultima.json 200, no-store, application/json y apunta al APK"
    else mal "android ($1): ultima.json dio «${c:-?}» / Cache-Control «$(cabecera_de Cache-Control "$TMP/u.txt")» / Content-Type «$(cabecera_de Content-Type "$TMP/u.txt")»"; fi
    "${rcurl[@]}" -o "$TMP/g.apk" -D "$TMP/g.txt" "$apk_url" 2>/dev/null
    c=$(head -n1 "$TMP/g.txt" | tr -d '\r' | awk '{print $2}')
    if [[ "$c" == "200" && "$(cabecera_de Content-Type "$TMP/g.txt")" == "application/vnd.android.package-archive" && "$(cabecera_de Content-Disposition "$TMP/g.txt")" == "attachment" \
          && "$(cabecera_de Cache-Control "$TMP/g.txt")" == "public, max-age=31536000, immutable" ]] && cmp -s "$TMP/g.apk" "$TMP/falso.apk"; then
      bien "android ($1): el .apk baja idéntico con Content-Type de APK, attachment y un año immutable"
    else mal "android ($1): el .apk dio «${c:-?}» / Content-Type «$(cabecera_de Content-Type "$TMP/g.txt")» / Content-Disposition «$(cabecera_de Content-Disposition "$TMP/g.txt")» / Cache-Control «$(cabecera_de Cache-Control "$TMP/g.txt")»"; fi
    for ruta in /android/MiSan-9.9.9-9.apk /android/ /android /android/.candado; do
      c=$("${rcurl[@]}" -o /dev/null -w '%{http_code}' "https://${POR2}${ruta}" 2>/dev/null || true)
      [[ "$c" == "404" ]] && bien "android ($1): $ruta da 404" || mal "android ($1): $ruta dio $c (se esperaba 404)"
    done
  }
  comprobar_android "sin portada publicada"
  c=$(bash "$pa" "$E2" --estado 2>&1); [[ "$c" == "APK publicado: 1.0.0+5 $apk_url" ]] && bien "android: --estado dice «$c»" || mal "android: --estado dio «$c»"

  # 6) Portada
  "${rcurl[@]}" -o /dev/null -D "$TMP/p0.txt" "https://${POR2}/u/abc?x=1" 2>/dev/null
  c=$(head -n1 "$TMP/p0.txt" | tr -d '\r' | awk '{print $2}'); obtenido=$(cabecera_de Location "$TMP/p0.txt")
  if [[ "$c" == "302" && "$obtenido" == "https://${APP2}/u/abc?x=1" ]]; then bien "portada sin versión: 302 (no 308) a la app conservando ruta y parámetros"
  else mal "portada sin versión: «${c:-?}» con Location «${obtenido:-ninguna}» (se esperaba 302 a https://${APP2}/u/abc?x=1)"; fi
  if sal=$(bash "$AQUI/desplegar_portada.sh" "$E2" "$TMP/por1.tgz" 2>&1); then bien "desplegar_portada.sh publicó la portada (solo index.html y ahora.json obligatorios)"
  else mal "desplegar_portada.sh falló: $(printf '%s' "$sal" | tail -n 3 | tr '\n' ' ')"; fi
  cuerpo=$("${rcurl[@]}" -D "$TMP/p1.txt" "https://${POR2}/" 2>/dev/null || true)
  c=$(head -n1 "$TMP/p1.txt" | tr -d '\r' | awk '{print $2}')
  [[ "$c" == "200" && "$cuerpo" == *PORTADA-UNO* ]] && bien "portada con versión: 200 con su index.html" || mal "portada con versión: «${c:-?}» o sin su index.html"
  local par ruta esperado
  for par in "/|no-cache" "/index.html|no-cache" "/ahora.json|no-cache" "/estilo.css|public, max-age=3600" "/portada.3fa9c2b1.css|public, max-age=31536000, immutable"; do
    ruta="${par%%|*}"; esperado="${par#*|}"
    "${rcurl[@]}" -o /dev/null -D "$TMP/pc.txt" "https://${POR2}$ruta" 2>/dev/null
    obtenido=$(cabecera_de Cache-Control "$TMP/pc.txt")
    [[ "$obtenido" == "$esperado" ]] && bien "portada: Cache-Control de $ruta = $esperado" || mal "portada: Cache-Control de $ruta es «${obtenido:-ninguno}» (se esperaba «$esperado»)"
  done
  "${rcurl[@]}" -o /dev/null -D "$TMP/ps.txt" -H "Origin: https://${APP2}" "https://${POR2}/" 2>/dev/null
  if [[ "$(cabecera_de X-Content-Type-Options "$TMP/ps.txt")" == "nosniff" && "$(cabecera_de Strict-Transport-Security "$TMP/ps.txt")" == "max-age=31536000; includeSubDomains" \
        && "$(cabecera_de Content-Security-Policy "$TMP/ps.txt")" == "frame-ancestors 'none'" && -z "$(cabecera_de Access-Control-Allow-Origin "$TMP/ps.txt")" ]]; then
    bien "portada: cabeceras de seguridad y sin CORS (no habla con la API)"
  else
    mal "portada: cabeceras de seguridad incorrectas o trae Access-Control-Allow-Origin"
  fi
  "${rcurl[@]}" -o /dev/null -D "$TMP/pa.txt" "https://${ALI2}/p/q?r=2" 2>/dev/null
  c=$(head -n1 "$TMP/pa.txt" | tr -d '\r' | awk '{print $2}'); obtenido=$(cabecera_de Location "$TMP/pa.txt")
  [[ "$c" == "308" && "$obtenido" == "https://${POR2}/p/q?r=2" ]] && bien "portada: el alias redirige con 308 al principal conservando ruta y parámetros" \
    || mal "portada: el alias dio «${c:-?}» con Location «${obtenido:-ninguna}» (se esperaba 308 a https://${POR2}/p/q?r=2)"
  ver_portada() { "${rcurl[@]}" "https://${POR2}/ahora.json" 2>/dev/null | jq -r '.sha' 2>/dev/null || true; }
  bash "$AQUI/desplegar_portada.sh" "$E2" "$TMP/por2.tgz" >/dev/null 2>&1 || mal "no se pudo publicar la portada 2"
  [[ "$(ver_portada)" == "p2222222" ]] && bien "portada: la versión 2 quedó en línea" || mal "portada: tras publicar la 2, ahora.json no trae p2222222"
  bash "$AQUI/desplegar_portada.sh" "$E2" --volver >/dev/null 2>&1 || mal "portada: --volver falló"
  [[ "$(ver_portada)" == "p1111111" ]] && bien "portada: --volver regresó a la versión 1" || mal "portada: tras --volver, ahora.json no trae p1111111"
  comprobar_android "con portada publicada"

  # 6b) 404 propio, tipos de los archivos sueltos y visitas
  local HSTS="max-age=31536000; includeSubDomains"
  pedir_p() { c=$("${rcurl[@]}" -o "$TMP/r.out" -D "$TMP/r.txt" -w '%{http_code}' "$@" 2>/dev/null || true); }
  pedir_p "https://${POR2}/no-existe"
  [[ "$c" == "404" && ! -s "$TMP/r.out" && "$(cabecera_de Strict-Transport-Security "$TMP/r.txt")" == "$HSTS" ]] && bien "portada sin 404.html: 404 vacío como antes" \
    || mal "portada sin 404.html: «$c» o con cuerpo o sin HSTS"
  armar_portada p3333333 PORTADA-TRES "$TMP/por3.tgz"
  echo 'PAGINA-NO-ENCONTRADA' > "$pk/404.html"
  local f4
  for f4 in robots.txt sitemap.xml site.webmanifest favicon.ico apple-touch-icon.png; do echo x > "$pk/$f4"; done
  tar -czf "$TMP/por3.tgz" -C "$pk" .
  bash "$AQUI/desplegar_portada.sh" "$E2" "$TMP/por3.tgz" >/dev/null 2>&1 || mal "no se pudo publicar la portada con 404.html"
  for ruta in /no-existe /no/existe/ /falta.3fa9c2b1.css /android /android/MiSan-9.9.9-9.apk /encuesta/api/x; do
    pedir_p "https://${POR2}${ruta}"
    if [[ "$c" == "404" && "$(cat "$TMP/r.out")" == "PAGINA-NO-ENCONTRADA" && "$(cabecera_de Cache-Control "$TMP/r.txt")" == "no-cache" \
          && "$(cabecera_de Content-Type "$TMP/r.txt")" == "text/html; charset=utf-8" && "$(cabecera_de Strict-Transport-Security "$TMP/r.txt")" == "$HSTS" ]]; then
      bien "portada: $ruta -> 404 con la 404.html, no-cache y HSTS"
    else mal "portada: $ruta -> «$c» / «$(cabecera_de Cache-Control "$TMP/r.txt")» / «$(cabecera_de Content-Type "$TMP/r.txt")»"; fi
  done
  head -c 8001 /dev/zero > "$TMP/grande"
  pedir_p -X POST --data-binary @"$TMP/grande" "https://${POR2}/encuesta/api/auth/v1/otp"
  [[ "$c" == "413" ]] && bien "portada: un cuerpo pasado de tamaño sigue dando 413" || mal "portada: cuerpo de 8001 B dio $c (se esperaba 413)"
  for par in "robots.txt|text/plain; charset=utf-8" "sitemap.xml|application/xml; charset=utf-8" "site.webmanifest|application/manifest+json" \
             "favicon.ico|image/x-icon" "apple-touch-icon.png|image/png"; do
    pedir_p "https://${POR2}/${par%%|*}"
    [[ "$c" == "200" && "$(cabecera_de Content-Type "$TMP/r.txt")" == "${par#*|}" ]] && bien "portada: /${par%%|*} -> ${par#*|}" \
      || mal "portada: /${par%%|*} -> «$c» «$(cabecera_de Content-Type "$TMP/r.txt")»"
  done
  pedir_p "https://${API2}/"
  [[ "$(cabecera_de Strict-Transport-Security "$TMP/r.txt")" == "$HSTS" ]] && bien "api: HSTS con includeSubDomains" || mal "api: sin HSTS con includeSubDomains"

  bash "$AQUI/desplegar_app.sh" "$E2" "$TMP/uno_app.tgz" >/dev/null 2>&1 || mal "visitas: no se pudo publicar la app"
  local NAV='Mozilla/5.0 (ensayo) Firefox/1' REG2="$RAIZ_MISAN/registros/ensayo-dos/accesos.log"
  "${rcurl[@]}" -o /dev/null -A "$NAV" -H 'Referer: https://buscador.example/x?q=secreto' "https://${POR2}/?utm_source=volante&correo=secreto" 2>/dev/null
  "${rcurl[@]}" -o /dev/null -A "$NAV" "https://${POR2}/estilo.css" 2>/dev/null
  "${rcurl[@]}" -o /dev/null -A "$NAV" "https://${APP2}/" 2>/dev/null
  sleep 2
  if [[ -r "$REG2" && "$(grep -c '(ensayo)' "$REG2")" == "2" && "$(grep -cE 'secreto|estilo|"request"|resp_headers' "$REG2")" == "0" ]]; then
    bien "registro de accesos: legible, solo las cargas de página y sin parámetros ni cabeceras"
  else mal "registro de accesos inesperado: $(tail -n 3 "$REG2" 2>&1 | cut -c1-300 | tr '\n' ' ')"; fi
  sal=$(python3 -I "$AQUI/visitas.py" "$E2" --hoy --seco 2>&1)
  obtenido=$(jq -r '[.[] | select(.visitas == 1 and .personas == 1) | "\(.sitio) \(.ruta) \(.idioma) \(.origen)"] | sort | join(",")' <<< "$sal" 2>/dev/null)
  [[ "$obtenido" == "app / es directo,portada / es volante" ]] && bien "visitas.py lee el registro real de Caddy: $obtenido" \
    || mal "visitas.py sobre el registro real dio «${obtenido:-nada}»"
  sal=$(python3 -I "$AQUI/visitas.py" "$E2" --hoy 2>&1); rc=$?
  if (( rc == 0 )) && grep -q '^AVISO: la base todavía no tiene anotar_visitas' <<< "$sal"; then bien "visitas.py sin la función en la base: avisa y termina bien"
  else mal "visitas.py sin la función en la base: salida $rc: $(tail -n 2 <<< "$sal" | tr '\n' ' ')"; fi

  # 7) salud por entorno (con el otro presente) y el frente
  probar_entrada_real "$ANON2" "$DIR2" "$API2" "$POR2" "$ANON1"
  sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$E2" 2>&1); rc=$?
  if grep -q '^INFO   firma android: lista$' <<< "$sal" && grep -q '^INFO   apk: 1.0.0+5$' <<< "$sal"; then bien "salud.sh informa «firma android: lista» y «apk: 1.0.0+5»"
  else mal "salud.sh no informó la firma y el APK como se esperaba"; fi
  if (( rc == 0 )) && grep -q 'frente: el Caddy de la máquina está en marcha' <<< "$sal"; then bien "salud.sh del segundo entorno pasa y comprueba el frente"
  else mal "salud.sh del segundo entorno salió con $rc: $(grep -E '^FALLA' <<< "$sal" | head -n 3 | tr '\n' ' ')"; fi

  # 7b) Android con novedades: la página /android/ (HTML escapado, sin scripts), ultima.json ampliado y los rechazos
  local nj="$TMP/novedades.json" pag="$TMP/pagina.html" pag_url="https://${POR2}/android/" ult_antes
  printf '%s' '{"version":"1.0.1","fecha":"2026-12-19","nuevo":["Adjunta el comprobante <script>alert(1)</script> & \"toma\" fotos","Segundo texto"],"arreglado":["Los botones de WhatsApp abren el chat."]}' > "$nj"
  ult_antes=$(sha256sum "$FRENTE_WEB/$E2/android/ultima.json")
  printf '%s' '{"version":"1.0.1","fecha":"2026-12-19","nuevo":["a"],' > "$TMP/nov_mal.json"
  printf '%s' '{"version":"9.9.9","fecha":"2026-12-19","nuevo":["a"],"arreglado":[]}' > "$TMP/nov_ver.json"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.1 6 "$TMP/nov_mal.json" >/dev/null 2>&1 && mal "publicar_apk.sh aceptó un JSON de novedades inválido" || bien "publicar_apk.sh rechaza un JSON de novedades inválido"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.1 6 "$TMP/nov_ver.json" >/dev/null 2>&1 && mal "publicar_apk.sh aceptó novedades de otra versión" || bien "publicar_apk.sh rechaza novedades de otra versión"
  if [[ "$(sha256sum "$FRENTE_WEB/$E2/android/ultima.json")" == "$ult_antes" && ! -e "$FRENTE_WEB/$E2/android/index.html" && ! -e "$FRENTE_WEB/$E2/android/MiSan-1.0.1-6.apk" ]]; then bien "android: los rechazos de novedades no publicaron nada"
  else mal "android: un rechazo de novedades dejó algo publicado"; fi
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.1 6 "$nj" >/dev/null 2>&1 && bien "publicar_apk.sh publicó 1.0.1+6 con novedades" || mal "publicar_apk.sh no pudo publicar con novedades"
  "${rcurl[@]}" -o "$pag" -D "$TMP/pg.txt" "$pag_url" 2>/dev/null
  c=$(head -n1 "$TMP/pg.txt" | tr -d '\r' | awk '{print $2}')
  if [[ "$c" == "200" && "$(cabecera_de Content-Type "$TMP/pg.txt" | sed 's/;.*//')" == "text/html" && "$(cabecera_de Cache-Control "$TMP/pg.txt")" == "no-cache" \
        && "$(grep -ci "^content-security-policy:.*default-src 'none'" "$TMP/pg.txt")" == "1" && "$(cabecera_de X-Content-Type-Options "$TMP/pg.txt")" == "nosniff" ]]; then
    bien "android: /android/ da 200, text/html, no-cache, CSP sin scripts y nosniff"
  else mal "android: /android/ dio «${c:-?}» / Content-Type «$(cabecera_de Content-Type "$TMP/pg.txt")» / Cache-Control «$(cabecera_de Cache-Control "$TMP/pg.txt")» / CSP «$(grep -i '^content-security-policy:' "$TMP/pg.txt" | tr -d '\r' | tr '\n' '|')»"; fi
  if grep -q '<title>MiSan para Android · 1.0.1</title>' "$pag" && grep -q 'Versión 1.0.1 · 19 dic 2026' "$pag" && grep -q '<h2>Lo nuevo</h2>' "$pag" && grep -q '<h2>Arreglado</h2>' "$pag" \
     && grep -q "href=\"https://${POR2}/android/MiSan-1.0.1-6.apk\"" "$pag" && grep -q 'Se instala encima de la que tienes' "$pag" && grep -q 'Primera vez: cómo instalar' "$pag"; then
    bien "android: la página trae título, versión y fecha en español, las dos secciones, el botón al .apk y las instrucciones"
  else mal "android: a la página le falta algo (título, versión, secciones, botón o instrucciones)"; fi
  if grep -q 'Adjunta el comprobante &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;toma&quot; fotos' "$pag" && ! grep -qi '<script' "$pag"; then bien "android: el texto con <script> salió escapado y la página no tiene scripts"
  else mal "android: el texto de las novedades no salió escapado o hay un <script> en la página"; fi
  if [[ "$(grep -ci "^content-security-policy:.*img-src data:; font-src 'self'; base-uri 'none'" "$TMP/pg.txt")" == "1" ]] && grep -q '^<details open>$' "$pag" \
     && grep -q 'toca «Instalar de todas formas»' "$pag"; then
    bien "android: la CSP de /android/ trae font-src 'self' y la página trae «Primera vez» abierto con el paso de «Instalar de todas formas»"
  else mal "android: falta font-src 'self' en la CSP, o «Primera vez» no sale abierto, o falta el paso de «Instalar de todas formas»"; fi
  local fu fok=1
  for fu in sofia-titulos.446123da sofia-texto.25a1bb6f; do
    "${rcurl[@]}" -o "$TMP/f.woff2" -D "$TMP/f.txt" "https://${POR2}/android/fuentes/$fu.woff2" 2>/dev/null
    [[ "$(head -n1 "$TMP/f.txt" | tr -d '\r' | awk '{print $2}')" == "200" && "$(cabecera_de Content-Type "$TMP/f.txt")" == "font/woff2" \
       && "$(cabecera_de Cache-Control "$TMP/f.txt")" == "public, max-age=31536000, immutable" && "$(head -c4 "$TMP/f.woff2")" == "wOF2" ]] || { fok=0; mal "android: fuentes/$fu.woff2 no sale 200, font/woff2, un año immutable y con firma wOF2"; }
  done
  [[ "$fok" == 1 ]] && bien "android: las 2 letras de la marca salen de /android/fuentes/ (200, font/woff2, un año immutable, woff2 de verdad)"
  c=$("${rcurl[@]}" -o /dev/null -w '%{http_code}' "https://${POR2}/android/fuentes/otra-v1.woff2" 2>/dev/null); [[ "$c" == "404" ]] && bien "android: una fuente que no es del contrato da 404" || mal "android: /android/fuentes/otra-v1.woff2 dio $c (se esperaba 404)"
  "${rcurl[@]}" -o "$TMP/u2.json" "https://${POR2}/android/ultima.json" 2>/dev/null
  if [[ "$(jq -r '[.version, .compilacion, .url, .notas, .apk, .fecha, (.peso_mb | type)] | map(tostring) | join("|")' "$TMP/u2.json" 2>/dev/null)" == "1.0.1|6|${pag_url}|${pag_url}|https://${POR2}/android/MiSan-1.0.1-6.apk|2026-12-19|number" \
        && "$(jq -c '.novedades' "$TMP/u2.json" 2>/dev/null)" == "$(jq -c '{nuevo, arreglado}' "$nj")" ]]; then
    bien "android: ultima.json trae version, compilacion, url y notas = la página, apk = el .apk, fecha, peso_mb y novedades"
  else mal "android: ultima.json con novedades inesperado: $(head -c 300 "$TMP/u2.json")"; fi
  "${rcurl[@]}" -o "$TMP/g2.apk" "$(jq -r '.apk' "$TMP/u2.json")" 2>/dev/null
  cmp -s "$TMP/g2.apk" "$TMP/falso.apk" && bien "android: el enlace «apk» de ultima.json baja el APK idéntico" || mal "android: el enlace «apk» no bajó el APK"
  c=$(bash "$pa" "$E2" --estado 2>&1); [[ "$c" == "APK publicado: 1.0.1+6 ${pag_url}" ]] && bien "android: --estado con novedades dice «$c»" || mal "android: --estado con novedades dio «$c»"
  bash "$pa" "$E2" "$TMP/falso.apk" 1.0.2 7 >/dev/null 2>&1 && bien "publicar_apk.sh publicó 1.0.2+7 sin novedades" || mal "publicar_apk.sh no pudo publicar sin novedades"
  "${rcurl[@]}" -o "$TMP/u3.json" "https://${POR2}/android/ultima.json" 2>/dev/null
  [[ "$(jq -r '[.version, .url, .apk] | join("|")' "$TMP/u3.json" 2>/dev/null)" == "1.0.2|https://${POR2}/android/MiSan-1.0.2-7.apk|https://${POR2}/android/MiSan-1.0.2-7.apk" && "$(jq -r 'has("novedades")' "$TMP/u3.json")" == "false" ]] \
    && bien "android: sin novedades, ultima.json lleva «apk» = url y nada más" || mal "android: sin novedades, ultima.json inesperado: $(head -c 300 "$TMP/u3.json")"
  "${rcurl[@]}" -o "$TMP/pag2.html" "$pag_url" 2>/dev/null; cmp -s "$pag" "$TMP/pag2.html" && bien "android: publicar sin novedades no tocó la página" || mal "android: publicar sin novedades cambió la página"

  # 7c) --pagina: rehacer solo la página de la versión publicada (1.0.2+7), sin tocar el .apk ni ultima.json
  printf '%s' '{"version":"1.0.2","fecha":"2026-12-21","nuevo":["Página rehecha sin APK nueva."],"arreglado":[]}' > "$TMP/nov_pag.json"
  printf '%s' '{"version":"1.0.1","fecha":"2026-12-21","nuevo":["a"],"arreglado":[]}' > "$TMP/nov_pag_vieja.json"
  ult_antes=$(sha256sum "$FRENTE_WEB/$E2/android/ultima.json"); local apk_antes; apk_antes=$(sha256sum "$FRENTE_WEB/$E2/android/MiSan-1.0.2-7.apk")
  bash "$pa" "$E2" --pagina "$TMP/nov_pag_vieja.json" >/dev/null 2>&1 && mal "publicar_apk.sh --pagina aceptó novedades de otra versión" || bien "publicar_apk.sh --pagina rechaza novedades de otra versión"
  bash "$pa" "$E2" --pagina "$TMP/nov_pag.json" >/dev/null 2>&1 && bien "publicar_apk.sh --pagina rehízo la página de 1.0.2+7" || mal "publicar_apk.sh --pagina falló"
  "${rcurl[@]}" -o "$TMP/pag3.html" -D "$TMP/pg3.txt" "$pag_url" 2>/dev/null
  if grep -q '<title>MiSan para Android · 1.0.2</title>' "$TMP/pag3.html" && grep -q 'Página rehecha sin APK nueva.' "$TMP/pag3.html" && grep -q 'Versión 1.0.2 · 21 dic 2026' "$TMP/pag3.html" \
     && grep -q "href=\"https://${POR2}/android/MiSan-1.0.2-7.apk\"" "$TMP/pag3.html" && grep -q '^<details open>$' "$TMP/pag3.html" && [[ "$(grep -ci "^content-security-policy:.*font-src 'self'" "$TMP/pg3.txt")" == "1" ]]; then
    bien "android: --pagina dejó la página nueva servida (versión, texto, botón al .apk, instalación abierta y CSP con font-src)"
  else mal "android: la página tras --pagina no es la esperada"; fi
  [[ "$(sha256sum "$FRENTE_WEB/$E2/android/ultima.json")" == "$ult_antes" && "$(sha256sum "$FRENTE_WEB/$E2/android/MiSan-1.0.2-7.apk")" == "$apk_antes" ]] \
    && bien "android: --pagina no tocó el .apk ni ultima.json" || mal "android: --pagina cambió el .apk o ultima.json"
  "${rcurl[@]}" -o /dev/null -w '%{http_code}' "https://${POR2}/android/fuentes/sofia-texto.25a1bb6f.woff2" 2>/dev/null | grep -q '^200$' && bien "android: tras --pagina las letras siguen en su sitio" || mal "android: tras --pagina falta una letra"

  # 8) Borrar el de prueba MIENTRAS se piden páginas seguidas al real: ninguna debe fallar
  : > "$TMP/golpes.txt"
  (
    while [[ ! -f "$TMP/parar" ]]; do
      cab_llave "$ANON2" | "${rcurl[@]}" --config - -o /dev/null -w '%{http_code}\n' "https://${API2}/auth/v1/health" >> "$TMP/golpes.txt" 2>/dev/null || echo "000" >> "$TMP/golpes.txt"
      sleep 0.1
    done
  ) &
  local bg=$!
  sleep 3
  sal=$(bash "$AQUI/borrar_entorno.sh" "$ENTORNO" --si-borra-todo 2>&1); rc=$?
  printf '%s\n' "$sal" | sed 's/^/  borrar: /'
  sleep 3
  : > "$TMP/parar"
  wait "$bg"
  (( rc == 0 )) && bien "borrar_entorno.sh borró el entorno de prueba con el real en marcha" || mal "borrar_entorno.sh del entorno de prueba salió con $rc"
  local total malos
  total=$(grep -c . "$TMP/golpes.txt" || true)
  malos=$(grep -vc '^200$' "$TMP/golpes.txt" || true)
  if (( total >= 20 && malos == 0 )); then bien "el real no se cortó: $total peticiones seguidas mientras se borraba el de prueba, ninguna falló"
  else mal "el real se vio afectado al borrar el de prueba: $malos de $total peticiones no dieron 200 (códigos: $(sort "$TMP/golpes.txt" | uniq -c | tr '\n' ' '))"; fi
  c=$(codigo_con "$ANON1" "$API_HOST_ENSAYO")
  [[ "$c" != "200" ]] && bien "el frente ya no sirve los nombres del entorno borrado ($c)" || mal "el nombre del entorno borrado sigue contestando 200"
  if [[ ! -f "$FRENTE/sitios/ensayo.caddy" && -f "$FRENTE/sitios/$E2.caddy" ]]; then bien "frente: se quitaron los sitios del borrado y quedan los del real"
  else mal "frente: los sitios no quedaron como se esperaba tras el borrado"; fi
  if [[ -z "$(docker ps -q --filter "label=com.docker.compose.project=misan-ensayo")" && -n "$(docker ps -q --filter "label=com.docker.compose.project=misan-$E2")" ]]; then
    bien "contenedores: los del entorno de prueba desaparecieron y los del real siguen"
  else
    mal "contenedores: tras borrar el de prueba no quedó lo esperado"
  fi
  local cron_actual; cron_actual=$(crontab -l 2>/dev/null || true)
  if grep -qE "# misan-copia:$E2\$" <<< "$cron_actual" && ! grep -qE "# misan-copia:ensayo\$" <<< "$cron_actual"; then bien "tarea nocturna: queda la del real y se fue la del de prueba"
  else mal "tarea nocturna: el crontab no quedó con solo la del real"; fi
  sal=$(SALUD_SIN_PUBLICO=1 bash "$AQUI/salud.sh" "$E2" 2>&1); rc=$?
  (( rc == 0 )) && bien "salud.sh del real sigue en verde sin el otro entorno" || mal "salud.sh del real falló al no existir el otro (salida $rc: $(grep -E '^FALLA' <<< "$sal" | head -n 2 | tr '\n' ' '))"
  sal=$(bash "$AQUI/borrar_entorno.sh" "$E2" --si-borra-todo 2>&1); rc=$?
  (( rc != 0 )) && [[ -d "$DIR2" ]] && bien "borrar_entorno.sh se niega a borrar el real (sin marca)" || mal "borrar_entorno.sh NO se negó en el entorno real"
  sal=$(bash "$AQUI/llaves_para_ci.sh" "$E2" --pruebas 2>&1); rc=$?
  (( rc != 0 )) && [[ "$sal" != *SUPABASE_SERVICE_KEY* ]] && bien "llaves_para_ci --pruebas se niega en el real" || mal "llaves_para_ci --pruebas no se negó en el real"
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
  # El segundo entorno (real) de la fase «dos» no se puede borrar con borrar_entorno.sh: se baja a mano
  if [[ -d "$RAIZ_MISAN/ensayo-dos" && "$RAIZ_MISAN/ensayo-dos" == */misan/ensayo-dos ]]; then
    docker compose --project-directory "$RAIZ_MISAN/ensayo-dos" --env-file "$RAIZ_MISAN/ensayo-dos/.env" -f "$RAIZ_MISAN/ensayo-dos/compose.yml" down -v --remove-orphans >/dev/null 2>&1 \
      || mal "no se pudo bajar el segundo entorno del ensayo"
    local cron_actual
    cron_actual=$(crontab -l 2>/dev/null || true)
    { grep -vE "# misan-(copia|visitas):ensayo-dos\$" <<< "$cron_actual" || true; } | crontab - 2>/dev/null
    rm -rf -- "${RAIZ_MISAN:?}/ensayo-dos" "${FRENTE_WEB:?}/ensayo-dos" "${FRENTE:?}/sitios/ensayo-dos.caddy"
    echo "  apagar: segundo entorno del ensayo borrado"
  fi
  if [[ -f "$FRENTE/compose.yml" ]]; then
    docker compose --project-directory "$FRENTE" -f "$FRENTE/compose.yml" down -v --remove-orphans >/dev/null 2>&1 || mal "no se pudo bajar el frente"
    [[ "$FRENTE" == */misan/frente ]] && rm -rf -- "${FRENTE:?}"
    [[ "$FRENTE_WEB" == */misan/web ]] && rm -rf -- "${FRENTE_WEB:?}"
  fi
  [[ "$RAIZ_MISAN" == */misan ]] && rm -rf -- "${RAIZ_MISAN:?}/registros"
  [[ "$RAIZ_MISAN" == */misan ]] && rm -rf -- "${RAIZ_MISAN:?}/firma"   # la firma de ENSAYO (en el servidor real vive en /opt/misan/firma y nadie la borra)
  rmdir "$RAIZ_MISAN/infra/lib" "$RAIZ_MISAN/infra" 2>/dev/null
  [[ "$RAIZ_MISAN" == */misan ]] && rm -rf -- "${RAIZ_MISAN:?}/infra"
  rmdir "$RAIZ_MISAN" "$MISAN_COPIAS" 2>/dev/null
}

case "${1:-}" in
  levantar)  fase_levantar ;;
  comprobar) fase_comprobar ;;
  copia)     fase_copia ;;
  dos)       fase_dos ;;
  apagar)    fase_apagar ;;
  *) echo "uso: ensayo.sh levantar | comprobar | copia | dos | apagar" >&2; exit 2 ;;
esac

echo "ENSAYO resumen (${1}): ${MALOS} falla(s)"
(( MALOS == 0 ))
