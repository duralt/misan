#!/usr/bin/env bash
# Comprueba que un entorno está sano. Sale con 0 si todo está bien y con 1 si algo falla.
#
#   salud.sh <entorno>
#
# Revisa: contenedores arriba y sanos (incluye «avisos», el servicio de WhatsApp, si el entorno lo lleva), auth (/auth/v1/health), rest (/rest/v1/),
# storage (/storage/v1/status), la puerta de Kong en 24 h (peticiones frenadas y pico por visitante: solo cuentas), HTTPS público, disco, memoria y copias (AVISO si no hay llave
# pública de age; FALLA si hay llave de más de 26 h y la copia más nueva tiene más de 26 h).
# No imprime secretos: las llaves se leen del .env y viajan a curl por la entrada estándar.
# Informa (sin contar como aviso) «firma android: lista|no creada» y «apk: <version>+<compilacion>|sin publicar».
# SALUD_SIN_PUBLICO=1 salta la prueba por HTTPS público (por ejemplo, antes de tener el certificado).

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"
# shellcheck source=lib/frente.sh
source "$AQUI/lib/frente.sh"

ENTORNO="${1:-}"
carpeta_entorno "$ENTORNO"
ENVF="$DIR/.env"

FALLAS=0
AVISOS=0
ok() { printf 'OK     %s\n' "$*"; }
aviso() { printf 'AVISO  %s\n' "$*"; AVISOS=$((AVISOS + 1)); }
falla() { printf 'FALLA  %s\n' "$*"; FALLAS=$((FALLAS + 1)); }
# esperar CODIGO_ESPERADO CODIGO_REAL «qué se probó»
esperar() { if [[ "$2" == "$1" ]]; then ok "$3 -> $2"; else falla "$3 -> $2 (se esperaba $1)"; fi; }

# 1) Contenedores
SERVICIOS_ENTORNO="db auth rest storage kong meta studio plantillas"
PERFILES_S=$(leer_env "$ENVF" COMPOSE_PROFILES || true)
AVISOS_S=0
if [[ ",${PERFILES_S}," == *",avisos,"* ]]; then AVISOS_S=1; SERVICIOS_ENTORNO+=" avisos"; fi
for servicio in $SERVICIOS_ENTORNO; do
  cid=$(compose ps -q "$servicio" 2>/dev/null || true)
  if [[ -z "$cid" ]]; then
    falla "contenedor $servicio: no existe"
    continue
  fi
  estado=$(docker inspect -f '{{.State.Status}}' "$cid")
  salud=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}sin-prueba{{end}}' "$cid")
  if [[ "$estado" == "running" && ( "$salud" == "healthy" || "$salud" == "sin-prueba" ) ]]; then
    ok "contenedor $servicio ($estado, $salud)"
  else
    falla "contenedor $servicio ($estado, $salud)"
  fi
done

# 1b) El frente de la máquina (el Caddy único): corre y tiene los sitios de ESTE entorno.
# No mira a los demás entornos: que otro no exista no hace fallar a este.
if [[ -f "$FRENTE/compose.yml" ]] && frente_corriendo; then
  ok "frente: el Caddy de la máquina está en marcha"
  if [[ -f "$FRENTE/sitios/${ENTORNO}.caddy" ]]; then ok "frente: tiene los sitios de $ENTORNO"
  else falla "frente: no hay sitios para $ENTORNO (corre crear_entorno.sh otra vez)"; fi
else
  falla "frente: el Caddy de la máquina NO está en marcha (corre crear_entorno.sh de este entorno para arrancarlo)"
fi

# 1c) Avisos de WhatsApp (solo si el entorno lleva el servicio). Que la base todavía no tenga el rol o las
# funciones wa_* es AVISO, no falla: pasa entre «Servidor · instalar» y subir la base.
if [[ "$AVISOS_S" == "1" ]]; then
  PUERTO_AV=$(leer_env "$ENVF" PUERTO_AVISOS || true)
  resp_av=$(curl -sS --max-time 10 "http://127.0.0.1:${PUERTO_AV:-8090}/wa/salud" 2>/dev/null || true)
  # solo «modo» y «base» (sin secretos); el JSON se lee con python3 por la entrada estándar
  linea_av=$(printf '%s' "$resp_av" | python3 -I -c 'import json,sys
try:
    d = json.load(sys.stdin)
    print(d.get("modo", "?"), {True: "si", False: "no"}.get(d.get("base"), "sin-ciclo"))
except Exception:
    print("? ?")' 2>/dev/null || echo "? ?")
  modo_av="${linea_av%% *}"; base_av="${linea_av##* }"
  if [[ "$modo_av" == "simulado" || "$modo_av" == "real" ]]; then
    ok "avisos /wa/salud responde (modo $modo_av)"
    case "$base_av" in
      si) ok "avisos: llega a la base con el rol avisos_worker" ;;
      no) aviso "avisos: NO llega a la base (¿ya se subió la migración y se puso la contraseña del rol? Corre «Servidor · instalar» después de subir la base)" ;;
      *) aviso "avisos: todavía no hizo su primer ciclo contra la base" ;;
    esac
    if [[ "$modo_av" == "real" && "$(leer_env "$ENVF" WA_PHONE_ID || true)" == "" ]]; then falla "avisos: modo real sin WA_PHONE_ID"; fi
    if [[ -f "$DIR/ES_DE_PRUEBA" && "$modo_av" == "real" ]]; then falla "avisos: un entorno de prueba NO debe estar en modo real"; fi
    if [[ "$modo_av" == "real" ]]; then
      # Estado de las plantillas guardado en la base (solo dos números): comprueba desde fuera que la consulta a Meta funcionó. Nunca falla.
      pl=$(compose exec -T db psql -U postgres -h localhost -d postgres -Atc "select count(*) || ' ' || count(*) filter (where valor = 'approved') from public.avisos_config where left(clave, 13) = 'wa_plantilla_'" 2>/dev/null || true)
      pl="${pl//$'\r'/}"
      if [[ "$pl" =~ ^([0-9]+)\ ([0-9]+)$ ]]; then
        pl_n="${BASH_REMATCH[1]}"; pl_ap="${BASH_REMATCH[2]}"
        ok "avisos: plantillas con estado: $pl_n de 15 (aprobadas: $pl_ap)"
        if [[ "$pl_n" == "0" && -n "$(leer_env "$ENVF" WA_WABA_ID || true)" ]]; then
          aviso "avisos: ninguna plantilla tiene estado todavía (la consulta a Meta corre al arrancar y cada 15 min)"
        fi
      else
        aviso "avisos: no se pudo consultar el estado de las plantillas en la base"
      fi
    fi
  else
    falla "avisos: /wa/salud no responde como se esperaba (puerto ${PUERTO_AV:-8090})"
  fi
else
  aviso "avisos: este entorno no lleva el servicio de WhatsApp (no llegó su código a infra; ver LEEME)"
fi

# 2) Servicios por Kong en 127.0.0.1
ANON=$(leer_env "$ENVF" ANON_KEY)
SERVICIO=$(leer_env "$ENVF" SERVICE_ROLE_KEY)
PUERTO=$(leer_env "$ENVF" PUERTO_KONG)
HOST=$(leer_env "$ENVF" API_HOST)

codigo() { # CABECERA LLAVE URL -> código HTTP
  local r
  r=$(curl_con_llave "$1" "$2" -sS -o /dev/null -w '%{http_code}' --max-time 10 "$3" 2>/dev/null || true)
  printf '%s' "${r:-000}"
}

codigo_simple() { # URL -> código HTTP sin llave
  local r
  r=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 "$1" 2>/dev/null || true)
  printf '%s' "${r:-000}"
}

c=$(codigo apikey "$ANON" "http://127.0.0.1:${PUERTO}/auth/v1/health")
esperar 200 "$c" "auth /auth/v1/health"

c=$(codigo apikey "$SERVICIO" "http://127.0.0.1:${PUERTO}/rest/v1/")
esperar 200 "$c" "rest /rest/v1/"

# storage no pide llave en Kong
c=$(codigo_simple "http://127.0.0.1:${PUERTO}/storage/v1/status")
esperar 200 "$c" "storage /storage/v1/status"

# 2b) Qué respondió el servicio de entrada (GoTrue) en las últimas 24 h: SOLO cuentas, sin datos personales
# (la salida de este script es pública). Nunca falla: como mucho, un AVISO. Lector: lib/leer_entrada.py.
entrada_24h() {
  local salida tipo texto
  salida=$( ( export -f compose; export DIR
      timeout 60 bash -c 'compose "$@"' _ logs --since 24h --no-color --no-log-prefix auth 2>/dev/null || true ) \
    | python3 -I "$AQUI/lib/leer_entrada.py" 2>/dev/null || true)
  if [[ -z "$salida" ]]; then aviso "entrada (24 h): no se pudo leer el registro del servicio"; return 0; fi
  while IFS='|' read -r tipo texto; do
    case "$tipo" in
      ok) ok "$texto" ;;
      aviso) aviso "$texto" ;;
    esac
  done <<< "$salida"
}
entrada_24h

# 2c) La puerta (Kong) en las últimas 24 h: SOLO cuentas (la salida de este script es pública y no lleva ninguna
# dirección). Peticiones frenadas por ritmo (429) y el pico de un mismo visitante en un minuto frente al límite.
# No cuenta lo de la prueba de instalación (direcciones de documentación 198.51.100.0/24). Nunca falla: como mucho
# un AVISO. Lector: lib/leer_puerta.py (formato de registro «misan», stack/compose.yml).
puerta_24h() {
  local salida tipo texto limite
  limite=$(leer_env "$ENVF" LIMITE_IP_MINUTO || true)
  [[ "$limite" =~ ^[0-9]+$ ]] || limite=3000
  salida=$( ( export -f compose; export DIR
      timeout 60 bash -c 'compose "$@"' _ logs --since 24h --no-color --no-log-prefix kong 2>/dev/null || true ) \
    | python3 -I "$AQUI/lib/leer_puerta.py" registro "$limite" 2>/dev/null || true)
  if [[ -z "$salida" ]]; then aviso "puerta (24 h): no se pudo leer el registro de Kong"; return 0; fi
  while IFS='|' read -r tipo texto; do
    case "$tipo" in
      ok) ok "$texto" ;;
      aviso) aviso "$texto" ;;
    esac
  done <<< "$salida"
}
puerta_24h

# 3) Postgres
if compose exec -T db pg_isready -U postgres -h localhost >/dev/null 2>&1; then
  ok "postgres acepta conexiones"
else
  falla "postgres no acepta conexiones"
fi

# 4) HTTPS público (Caddy + certificado) y que el panel NO salga por ahí
if [[ "${SALUD_SIN_PUBLICO:-0}" == "1" ]]; then
  aviso "prueba pública saltada (SALUD_SIN_PUBLICO=1)"
else
  c=$(codigo apikey "$ANON" "https://${HOST}/auth/v1/health")
  esperar 200 "$c" "HTTPS público https://${HOST}/auth/v1/health"
  c=$(codigo_simple "https://${HOST}/")
  esperar 404 "$c" "el panel no sale por internet (https://${HOST}/)"
fi

# 4a) El webhook de WhatsApp por el nombre público: sin token correcto el servicio contesta 403 (prueba que la ruta llega
# a «avisos», sin tocar nada); /wa/salud NO debe salir por internet.
if [[ "$AVISOS_S" == "1" && "${SALUD_SIN_PUBLICO:-0}" != "1" ]]; then
  c=$(codigo_simple "https://${HOST}/wa/webhook?hub.mode=subscribe&hub.verify_token=comprobacion-de-salud&hub.challenge=1")
  esperar 403 "$c" "webhook de WhatsApp llega al servicio (https://${HOST}/wa/webhook sin token válido)"
  c=$(codigo_simple "https://${HOST}/wa/salud")
  esperar 404 "$c" "/wa/salud no sale por internet (https://${HOST}/wa/salud)"
fi

# 4b) La app web (solo si el entorno la sirve: APP_HOST)
APP_HOST_S=$(leer_env "$DIR/.env" APP_HOST || true)
if [[ -n "$APP_HOST_S" ]]; then
  if [[ ! -f "${RAIZ_MISAN}/web/${ENTORNO}/app/actual/index.html" ]]; then
    aviso "app web: todavía no hay ninguna versión publicada (desplegar_app.sh); https://${APP_HOST_S} responde 503 «se está preparando»"
  elif [[ "${SALUD_SIN_PUBLICO:-0}" == "1" ]]; then
    aviso "app web: prueba pública saltada (SALUD_SIN_PUBLICO=1)"
  else
    cuerpo_app=$(curl -sS --max-time 10 -w '\n%{http_code}' "https://${APP_HOST_S}/ahora.json" 2>/dev/null || true)
    c="${cuerpo_app##*$'\n'}"
    if [[ "$c" == "200" && "$cuerpo_app" == *'"version"'* ]]; then
      ok "app web https://${APP_HOST_S}/ahora.json -> 200 con versión"
    else
      falla "app web https://${APP_HOST_S}/ahora.json -> ${c:-000} (se esperaba 200 con «version»)"
    fi
  fi
fi

# 4c) La portada (solo si el entorno la tiene: PORTADA_HOST)
PORTADA_S=$(leer_env "$DIR/.env" PORTADA_HOST || true)
if [[ -n "$PORTADA_S" ]]; then
  if [[ ! -f "${RAIZ_MISAN}/web/${ENTORNO}/portada/actual/index.html" ]]; then
    aviso "portada: todavía no hay versión publicada (desplegar_portada.sh); https://${PORTADA_S} redirige (302) a la app"
  elif [[ "${SALUD_SIN_PUBLICO:-0}" == "1" ]]; then
    aviso "portada: prueba pública saltada (SALUD_SIN_PUBLICO=1)"
  else
    cuerpo_p=$(curl -sS --max-time 10 -w '\n%{http_code}' "https://${PORTADA_S}/ahora.json" 2>/dev/null || true)
    c="${cuerpo_p##*$'\n'}"
    if [[ "$c" == "200" && "$cuerpo_p" == *'"version"'* ]]; then ok "portada https://${PORTADA_S}/ahora.json -> 200 con versión"
    else falla "portada https://${PORTADA_S}/ahora.json -> ${c:-000} (se esperaba 200 con «version»)"; fi
  fi
fi

# 4d) Android: la firma (una sola para todos los entornos) y el APK publicado en este entorno. Solo informa
# (líneas «INFO»; no cuentan como aviso ni como falla) y no imprime nada secreto (la huella no sale aquí).
if [[ -f "$AQUI/firma_android.sh" ]]; then
  if estado_firma=$(bash "$AQUI/firma_android.sh" --estado 2>/dev/null); then
    case "$estado_firma" in
      "FIRMA lista"*) echo "INFO   firma android: lista" ;;
      *) echo "INFO   firma android: no creada" ;;
    esac
  else
    aviso "firma android: estado inconsistente o no abre (corre firma_android.sh --estado; no se toca nada solo)"
  fi
fi
info_apk=$(apk_publicado "$ENTORNO")
if [[ -n "$info_apk" ]]; then read -r v_apk c_apk _ <<< "$info_apk"; echo "INFO   apk: ${v_apk}+${c_apk}"
else echo "INFO   apk: sin publicar"; fi

# 5) Disco (la carpeta del entorno y la de Docker) y memoria
uso_disco() { df --output=pcent "$1" 2>/dev/null | tail -1 | tr -dc '0-9'; }
for ruta in "$DIR" /var/lib/docker; do
  [[ -e "$ruta" ]] || continue
  u=$(uso_disco "$ruta")
  [[ -n "$u" ]] || continue
  if (( u >= 90 )); then falla "disco $ruta al ${u}%"
  elif (( u >= 80 )); then aviso "disco $ruta al ${u}%"
  else ok "disco $ruta al ${u}%"; fi
done

libre_mb=$(awk '/^MemAvailable:/ {printf "%d", $2/1024}' /proc/meminfo)
if (( libre_mb < 300 )); then falla "memoria disponible ${libre_mb} MB"
elif (( libre_mb < 700 )); then aviso "memoria disponible ${libre_mb} MB"
else ok "memoria disponible ${libre_mb} MB"; fi

swap_usado_mb=$(awk '/^SwapTotal:/ {t=$2} /^SwapFree:/ {f=$2} END {printf "%d", (t-f)/1024}' /proc/meminfo)
if (( swap_usado_mb > 1024 )); then aviso "swap en uso: ${swap_usado_mb} MB (el servidor anda justo de memoria)"; fi

# 6) Programación diaria (pg_cron): solo informa, no falla
cron_n=$(compose exec -T db psql -U postgres -h localhost -d postgres -Atc "select count(*) from cron.job where jobname = 'limpiar-borradores'" 2>/dev/null || true)
case "${cron_n//[[:space:]]/}" in
  1) ok "pg_cron: limpiar-borradores programado" ;;
  0) aviso "pg_cron: limpiar-borradores NO está programado (¿ya se subieron las migraciones?)" ;;
  *) aviso "pg_cron: no se pudo consultar (¿extensión no disponible?)" ;;
esac

# 7) Copias nocturnas
LLAVES_AGE="$DIR/age_publica.txt"
if [[ ! -s "$LLAVES_AGE" ]]; then
  aviso "copias sin configurar (no hay llave pública de age en $LLAVES_AGE)"
else
  ahora=$(date +%s)
  limite=$((26 * 3600))
  edad_llave=$((ahora - $(stat -c %Y "$LLAVES_AGE")))
  ultima=$(find "${RAIZ_COPIAS}/${ENTORNO}" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' 2>/dev/null | sort | tail -n 1 || true)
  edad_copia=-1
  if [[ -n "$ultima" ]]; then
    n=$(basename "$ultima")
    ep=$(date -u -d "${n:0:4}-${n:4:2}-${n:6:2} ${n:9:2}:${n:11:2}:${n:13:2}" +%s 2>/dev/null || echo 0)
    edad_copia=$((ahora - ep))
  fi
  if (( edad_llave > limite )) && { (( edad_copia < 0 )) || (( edad_copia > limite )); }; then
    if (( edad_copia < 0 )); then falla "copias: hay llave desde hace más de 26 h y no existe ninguna copia local"
    else falla "copias: la copia más nueva tiene $((edad_copia / 3600)) h (más de 26 h)"; fi
  elif (( edad_copia < 0 )); then
    aviso "copias: todavía no hay ninguna copia (la llave es reciente)"
  else
    ok "copias: la más nueva tiene $((edad_copia / 3600)) h"
  fi
  cron_actual=$(crontab -l 2>/dev/null || true)   # a una variable: «| grep -q» daría SIGPIPE bajo pipefail
  if command -v crontab >/dev/null 2>&1 && ! grep -qE "# misan-copia:${ENTORNO}\$" <<< "$cron_actual"; then
    aviso "copias: no hay tarea diaria en el crontab de $(id -un) (corre crear_entorno.sh)"
  fi
fi

# 7b) Copias FUERA del servidor (marca que deja copia.sh al subir bien). Sin destino: solo AVISO. Con destino y la
# última subida de más de 36 h: FALLA. Nunca imprime el destino (la salida es pública).
destino_fuera="${COPIA_RCLONE_DESTINO:-}"
if [[ -z "$destino_fuera" && -f "$DIR/rclone_destino.txt" ]]; then
  destino_fuera=$(head -n1 "$DIR/rclone_destino.txt" | tr -d '[:space:]')
fi
if [[ -z "$destino_fuera" ]]; then
  aviso "copias: solo en este servidor (falta el destino de fuera)"
else
  marca=$(head -n1 "$DIR/subida_fuera.txt" 2>/dev/null || true)
  ep=""
  [[ -z "$marca" ]] || ep=$(date -u -d "$marca" +%s 2>/dev/null || true)
  if [[ -n "$ep" ]]; then
    horas=$(( ($(date +%s) - ep) / 3600 ))
    if (( $(date +%s) - ep > 36 * 3600 )); then falla "copias fuera del servidor: la última hace $horas h (más de 36 h)"
    else ok "copias fuera del servidor: la última hace $horas h"; fi
  elif [[ -f "$DIR/rclone_destino.txt" ]] && (( $(date +%s) - $(stat -c %Y "$DIR/rclone_destino.txt") <= 36 * 3600 )); then
    aviso "copias fuera del servidor: hay destino (reciente) y todavía ninguna subida"
  else
    falla "copias fuera del servidor: hay destino y ninguna subida ha terminado bien"
  fi
fi

# 7c) Segunda copia en casa (la viene a buscar el servidor de casa; marcas de copias_recoger.sh y lib/servir_copias.sh).
# Sin llave autorizada: AVISO. Con llave y más de 50 h sin recogida: FALLA (un día apagado se tolera; dos, no).
fecha_marca() { local m; m=$(head -n1 "$1" 2>/dev/null || true); [[ -z "$m" ]] || date -u -d "$m" +%s 2>/dev/null || true; }
if [[ ! -s "$DIR/recogida_permitida.txt" ]]; then
  aviso "copias en casa: nunca se configuró (copias_recoger.sh permitir)"
else
  ep_r=$(fecha_marca "$DIR/recogida_fuera.txt")
  if [[ -n "$ep_r" ]]; then
    seg=$(( $(date +%s) - ep_r ))
    if (( seg > 50 * 3600 )); then falla "copias en casa: última recogida hace $((seg / 3600)) h (más de 50 h)"
    else ok "copias en casa: última recogida hace $((seg / 3600)) h"; fi
  else
    ep_r=$(fecha_marca "$DIR/recogida_permitida.txt")
    if (( $(date +%s) - ${ep_r:-0} > 50 * 3600 )); then falla "copias en casa: ninguna recogida en más de 50 h desde que se autorizó la llave"
    else aviso "copias en casa: llave recién autorizada, todavía ninguna recogida"; fi
  fi
fi

# 8) Vigilante (vigilante.sh cada 5 min). Solo donde se instaló (y siempre en «piloto»). Nunca imprime el destinatario.
cron_v=$(crontab -l 2>/dev/null || true)
if [[ "$ENTORNO" == "piloto" || -f "$DIR/vigilante_instalado" ]]; then
  ultima_v=$(leer_env "$DIR/vigilante_estado" ULTIMA 2>/dev/null || true)
  if ! grep -qE "# misan-vigilante:${ENTORNO}\$" <<< "$cron_v"; then
    falla "vigilante: no está su tarea cada 5 min en el crontab de $(id -un) (corre crear_entorno.sh)"
  elif [[ ! "$ultima_v" =~ ^[0-9]+$ ]]; then
    if (( $(date +%s) - $(stat -c %Y "$DIR/vigilante_instalado" 2>/dev/null || echo 0) <= 20 * 60 )); then aviso "vigilante: recién instalado, todavía no ha corrido"
    else falla "vigilante: instalado pero nunca ha corrido (mira $DIR/vigilante.log)"; fi
  else
    min_v=$(( ($(date +%s) - ultima_v) / 60 ))
    if (( min_v > 20 )); then falla "vigilante: lleva $min_v min sin correr (mira $DIR/vigilante.log)"
    elif [[ ! -s "$DIR/alerta_correo.txt" ]]; then aviso "vigilante: corre cada 5 min (último hace $min_v min) pero no hay destinatario de alertas (vigilante.sh poner-correo $ENTORNO)"
    else ok "vigilante: corre cada 5 min, último hace $min_v min"; fi
  fi
fi

# Anotar el resultado en la base (tolerante y en silencio; no cambia la salida ni el código de salida).
if (( FALLAS > 0 )); then ESTADO_S=falla; elif (( AVISOS > 0 )); then ESTADO_S=aviso; else ESTADO_S=bien; fi
anotar_salud "$ESTADO_S" "$(printf '{"entorno":"%s","fallas":%d,"avisos":%d}' "$ENTORNO" "$FALLAS" "$AVISOS")" || true

echo
if (( FALLAS > 0 )); then
  echo "RESULTADO: $FALLAS comprobación(es) fallaron"
  exit 1
fi
echo "RESULTADO: todo bien"
