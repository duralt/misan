#!/usr/bin/env bash
# Crea (o actualiza) un entorno de MiSan en /opt/misan/<entorno>/ y lo levanta.
#
#   crear_entorno.sh <entorno> <API_HOST> [--de-prueba] [--smtp-stdin] [--wa-stdin]
#
# - Genera los secretos AQUÍ, en el servidor, solo si faltan. Si el .env ya existe
#   no regenera ninguno (ni JWT, ni llaves, ni contraseñas).
# - NUNCA imprime un secreto.
# - Se puede correr dos veces: la segunda solo aplica los cambios de ajustes.
# - --de-prueba: SOLO al crear el entorno por primera vez (si el .env no existía) escribe la
#   marca <entorno>/ES_DE_PRUEBA. Sin la bandera no hay marca (entorno real). Un entorno real
#   nunca se vuelve de prueba corriendo esto otra vez con la bandera.
# - Crea la llave age DEL SERVIDOR (age_servidor.key) y la mete como destinatario de las copias;
#   AGE_PUBLICA=age1… (varias separadas por espacios) se valida y se AÑADE a age_publica.txt.
# - Deja instalada (sin root) la copia diaria 07:30 UTC en el crontab del usuario que lo corre.
# - En el entorno «piloto» (o con VIGILANTE=1) instala además vigilante.sh cada 5 minutos.
#
# - Avisos de WhatsApp (servicio «avisos»): si trae el código del servicio (servicios/avisos/ del repo, o una
#   carpeta avisos/ junto a este script), lo copia a <entorno>/avisos, lo construye y lo enciende (perfil «avisos»).
#   Sin ese código el entorno queda como estaba y avisa. El servicio nace en WA_MODO=simulado (no habla con Meta).
#   Genera AVISOS_DB_PASSWORD y WA_VERIFY_TOKEN si faltan, y pone la contraseña al rol avisos_worker cuando ese
#   rol ya existe (lo crea la migración de la base; si aún no, avisa y basta con volver a correr esto después de subirla).
#
# Ajustes opcionales (variables de entorno; si no vienen se usan los valores por defecto
# la primera vez y, en corridas siguientes, solo se cambian los que vengan puestos):
#   SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_SENDER SMTP_SENDER_NAME  AGE_PUBLICA
#   SITE_URL ADDITIONAL_REDIRECT_URLS CORS_ORIGINS (lista separada por comas)
#   RATE_LIMIT_VERIFY RATE_LIMIT_OTP RATE_LIMIT_TOKEN_REFRESH (por IP cada 5 min; 30/15/1500; en «pruebas» 150/150/1500)
#   LIMITE_CODIGO_HORA (45) LIMITE_SUBIDAS_5MIN (60) RATE_LIMIT_EMAIL_SENT (300 por hora) MAILER_OTP_EXP (600 s) OTP_LONGITUD (6)
#   LIMITE_IP_MINUTO  peticiones por minuto que Kong deja pasar a CADA visitante en toda la API (plugin rate-limiting,
#             cuenta por X-Misan-Ip). Por defecto 3000 (varias personas de una misma oficina salen por una sola dirección) y, en el entorno «pruebas», 12000 (los robots de aceptación llegan
#             todos desde una sola dirección). Mínimo 60. Cambiarlo: LIMITE_IP_MINUTO=2000 bash crear_entorno.sh <entorno> <API_HOST>
#   DISABLE_SIGNUP (true/false)  PUERTO_PG  PUERTO_KONG  PUERTO_AVISOS
#   WA_MODO (simulado|real)  WA_PHONE_ID  WA_WABA_ID  WA_API_VERSION   (no son secretos; WA_WABA_ID es opcional: con él el
#             servicio le pregunta a Meta el estado de las plantillas)
#   WA_TOKEN WA_APP_SECRET WA_VERIFY_TOKEN   (secretos de Meta: SOLO por --wa-stdin, como CLAVE=valor; nunca por
#             argumentos ni por el entorno del comando). WA_MODO=real exige token, phone id, secreto y token de
#             verificación, y se rechaza en un entorno marcado ES_DE_PRUEBA (QA corre siempre en simulado).
#   APP_HOST  nombre donde se sirve la app web desde este servidor (p. ej. misan.do; en pruebas
#             app.<ip-con-guiones>.sslip.io). Con él: HTTPS propio en Caddy, y SITE_URL, redirecciones
#             de GoTrue y CORS quedan apuntando a https://APP_HOST. Sin él todo sigue como antes.
#   APP_ALIAS nombres extra (coma) que redirigen con 308 a APP_HOST (p. ej. www.misan.do)
#   PORTADA_HOST  nombre de la portada (sitio estático de la raíz del dominio, p. ej. misan.do);
#   PORTADA_ALIAS nombres extra (coma) que redirigen con 308 a PORTADA_HOST (p. ej. www.misan.do).
#             Mientras no haya portada publicada, PORTADA_HOST redirige (302) a la app.
#
# Varios entornos en la misma máquina: hay UN solo Caddy (el «frente», en <raíz>/frente) en 80/443;
# cada entorno aporta sus sitios y usa sus propios puertos locales (PUERTO_KONG, PUERTO_PG: si no
# se piden, se toma el primero libre a partir de 8000 y 5432 que no use otro entorno).
# Volver a correrlo con el mismo <entorno> y <API_HOST> NO cambia secretos ni ajustes: copia el stack
# y el frente del repo, regenera sitios/<entorno>.caddy (con /admin), recrea los servicios cuya
# configuración cambió (p. ej. auth) y recarga el frente sin corte. Es la forma de «volver a generar el frente».
#   (si APP_HOST/APP_ALIAS no vienen, una corrida posterior NO los quita; APP_ALIAS= vacío sí quita los alias)
# Con --smtp-stdin, las variables SMTP_* se leen de la entrada estándar como líneas
# CLAVE=valor (así la contraseña no queda en la lista de procesos ni en el historial).
# Con --wa-stdin igual para WA_MODO, WA_PHONE_ID, WA_WABA_ID, WA_API_VERSION, WA_TOKEN, WA_APP_SECRET y WA_VERIFY_TOKEN
# (se pueden dar los dos flags a la vez; las líneas van todas por la misma entrada).
#
# Al final corre comprobar_puerta.sh (que la clave del límite sea la dirección real del visitante y que el límite
# funcione, con 127.0.0.1 y direcciones de documentación; ver ese archivo). Si falla, esto sale con error aunque el
# entorno quede en marcha. MISAN_SIN_PRUEBA_PUERTA=1 lo omite; PUERTA_SIN_PUBLICO=1 omite solo la parte por HTTPS.
#
# Ganchos para pruebas en seco (no para producción):
#   MISAN_RAIZ=/ruta   cambia /opt/misan      MISAN_SIN_DOCKER=1   no toca Docker ni el crontab

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"
# shellcheck source=lib/frente.sh
source "$AQUI/lib/frente.sh"

ENTORNO="${1:-}"
API_HOST_ARG="${2:-}"
SMTP_STDIN=0
WA_STDIN=0
DE_PRUEBA=0
[[ -n "$ENTORNO" && -n "$API_HOST_ARG" ]] || fallar "uso: crear_entorno.sh <entorno> <API_HOST> [--de-prueba] [--smtp-stdin] [--wa-stdin]"
shift 2
while [[ $# -gt 0 ]]; do
  case "$1" in
    --smtp-stdin) SMTP_STDIN=1 ;;
    --wa-stdin) WA_STDIN=1 ;;
    --de-prueba) DE_PRUEBA=1 ;;
    *) fallar "opción desconocida: $1" ;;
  esac
  shift
done
validar_entorno "$ENTORNO"
[[ "$API_HOST_ARG" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ && "$API_HOST_ARG" == *.* ]] \
  || fallar "API_HOST no es un nombre de dominio válido (minúsculas): «$API_HOST_ARG»"
[[ ! "$API_HOST_ARG" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || fallar "API_HOST no puede ser una IP; usa un nombre como 1-2-3-4.sslip.io (con los números de la IP)"

for cmd in openssl python3; do command -v "$cmd" >/dev/null || fallar "falta «$cmd» (corre instalar.sh)"; done
if [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  command -v docker >/dev/null || fallar "falta Docker (corre instalar.sh)"
  docker compose version >/dev/null 2>&1 || fallar "falta el plugin «docker compose» (corre instalar.sh)"
fi

# --- Ajustes SMTP y de WhatsApp por la entrada estándar (lista blanca de claves, según las banderas) ---
if [[ "$SMTP_STDIN" == "1" || "$WA_STDIN" == "1" ]]; then
  while IFS= read -r linea || [[ -n "$linea" ]]; do
    if [[ "$SMTP_STDIN" == "1" && "$linea" =~ ^(SMTP_HOST|SMTP_PORT|SMTP_USER|SMTP_PASS|SMTP_SENDER|SMTP_SENDER_NAME)=(.*)$ ]]; then
      export "${BASH_REMATCH[1]}=${BASH_REMATCH[2]}"
    elif [[ "$WA_STDIN" == "1" && "$linea" =~ ^(WA_MODO|WA_PHONE_ID|WA_WABA_ID|WA_API_VERSION|WA_TOKEN|WA_APP_SECRET|WA_VERIFY_TOKEN)=(.*)$ ]]; then
      export "${BASH_REMATCH[1]}=${BASH_REMATCH[2]}"
    fi
  done
fi

DIR="${RAIZ_MISAN}/${ENTORNO}"
ENVF="$DIR/.env"
install -d -m 750 "$RAIZ_MISAN" "$DIR" 2>/dev/null || mkdir -p "$DIR"

# --- Copia los archivos del stack (compose, Caddy, Kong, SQL de arranque, plantillas) ---
# Se pisan en cada corrida: así un cambio del repo llega al servidor. El .env NO se toca aquí.
cp -a "$AQUI/stack/." "$DIR/"
chmod 755 "$DIR/kong/kong-entrypoint.sh"
# Código del servicio de avisos (WhatsApp). En el repo vive en servicios/avisos/; en el servidor, si el flujo lo sube
# junto a infra/, en avisos/. Sin él, el entorno queda como estaba (el perfil «avisos» no se enciende).
FUENTE_AVISOS=""
for _c in "$AQUI/../servicios/avisos" "$AQUI/avisos"; do
  if [[ -f "$_c/avisos.py" && -f "$_c/Dockerfile" ]]; then FUENTE_AVISOS=$(cd "$_c" && pwd); break; fi
done
if [[ -n "$FUENTE_AVISOS" ]]; then
  rm -rf "$DIR/avisos"
  install -d -m 755 "$DIR/avisos"
  cp "$FUENTE_AVISOS/avisos.py" "$FUENTE_AVISOS/Dockerfile" "$DIR/avisos/"
  [[ ! -f "$FUENTE_AVISOS/.dockerignore" ]] || cp "$FUENTE_AVISOS/.dockerignore" "$DIR/avisos/"
fi
# El frente (Caddy único de la máquina): sus archivos se pisan en cada corrida; «sitios/» no.
install -d -m 755 "$FRENTE" "$FRENTE/sitios" "$FRENTE_WEB" "$FRENTE_WEB/$ENTORNO"
cp -a "$AQUI/frente/." "$FRENTE/"
# Registro de accesos del frente (visitas.py). Lleva direcciones IP: solo lo abre la persona de despliegue.
install -d -m 750 "$RAIZ_MISAN/registros" "$RAIZ_MISAN/registros/$ENTORNO"
# Diseño viejo: la app vivía en <entorno>/app; ahora en web/<entorno>/app (es lo que ve el frente).
if [[ -d "$DIR/app" && ! -L "$DIR/app" && ! -e "$FRENTE_WEB/$ENTORNO/app" ]]; then
  mv "$DIR/app" "$FRENTE_WEB/$ENTORNO/app"
  dec "  la app publicada se movió a web/$ENTORNO/app (sus versiones siguen igual)"
fi
mkdir -p "$FRENTE_WEB/$ENTORNO/app/versiones" "$FRENTE_WEB/$ENTORNO/portada/versiones" "$FRENTE_WEB/$ENTORNO/admin/versiones" "$FRENTE_WEB/$ENTORNO/android"
chmod 755 "$FRENTE_WEB/$ENTORNO" "$FRENTE_WEB/$ENTORNO/app" "$FRENTE_WEB/$ENTORNO/app/versiones" "$FRENTE_WEB/$ENTORNO/portada" "$FRENTE_WEB/$ENTORNO/portada/versiones" \
  "$FRENTE_WEB/$ENTORNO/admin" "$FRENTE_WEB/$ENTORNO/admin/versiones" "$FRENTE_WEB/$ENTORNO/android"

# --- .env: se crea vacío con permisos 600 y se llena SOLO lo que falte ---
ENV_ERA_NUEVO=0
if [[ ! -f "$ENVF" ]]; then
  ENV_ERA_NUEVO=1
  (umask 077; : > "$ENVF")
else
  chmod 600 "$ENVF"
fi

gen_hex() { openssl rand -hex "$1"; }

# Firma una llave de API (JWT HS256) con el JWT_SECRET del .env; caduca en 10 años.
# El secreto entra por la entrada estándar de Python, no por argumentos.
firmar_llave() {
  leer_env "$ENVF" JWT_SECRET | python3 -I -c '
import sys, hmac, hashlib, base64, json, time
secreto = sys.stdin.read().encode()
rol = sys.argv[1]
def b64(x): return base64.urlsafe_b64encode(x).rstrip(b"=").decode()
cab = b64(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
ahora = int(time.time())
carga = b64(json.dumps({"role": rol, "iss": "supabase", "iat": ahora, "exp": ahora + 10 * 365 * 24 * 3600}, separators=(",", ":")).encode())
firma = b64(hmac.new(secreto, (cab + "." + carga).encode(), hashlib.sha256).digest())
sys.stdout.write(cab + "." + carga + "." + firma)
' "$1"
}

# 1) Identidad del entorno y direcciones
poner_env_si_falta "$ENVF" ENTORNO "$ENTORNO"
poner_env_si_falta "$ENVF" COMPOSE_PROJECT_NAME "misan-${ENTORNO}"
poner_env_si_falta "$ENVF" API_HOST "$API_HOST_ARG"
poner_env_si_falta "$ENVF" SUPABASE_PUBLIC_URL "https://${API_HOST_ARG}"
poner_env_si_falta "$ENVF" API_EXTERNAL_URL "https://${API_HOST_ARG}/auth/v1"
puerto_libre() { # CLAVE base: el primer puerto desde «base» que ningún OTRO entorno use
  local clave="$1" p="$2" usados="" f
  for f in "$RAIZ_MISAN"/*/.env; do
    [[ -f "$f" && "$f" != "$ENVF" ]] || continue
    usados+=" $(leer_env "$f" "$clave" || true)"
  done
  while [[ " $usados " == *" $p "* ]]; do p=$((p + 1)); done
  printf '%s' "$p"
}
poner_env_si_falta "$ENVF" PUERTO_PG "${PUERTO_PG:-$(puerto_libre PUERTO_PG 5432)}"
poner_env_si_falta "$ENVF" PUERTO_KONG "${PUERTO_KONG:-$(puerto_libre PUERTO_KONG 8000)}"
poner_env_si_falta "$ENVF" PUERTO_AVISOS "${PUERTO_AVISOS:-$(puerto_libre PUERTO_AVISOS 8090)}"

# 2) Secretos (solo los que faltan; nada se imprime)
poner_env_si_falta "$ENVF" POSTGRES_PASSWORD "$(gen_hex 24)"
poner_env_si_falta "$ENVF" JWT_SECRET "$(gen_hex 32)"              # 64 caracteres
poner_env_si_falta "$ENVF" ANON_KEY "$(firmar_llave anon)"
poner_env_si_falta "$ENVF" SERVICE_ROLE_KEY "$(firmar_llave service_role)"
poner_env_si_falta "$ENVF" DASHBOARD_USERNAME "admin"
poner_env_si_falta "$ENVF" DASHBOARD_PASSWORD "$(gen_hex 16)"
poner_env_si_falta "$ENVF" PG_META_CRYPTO_KEY "$(gen_hex 24)"      # 48 caracteres (mínimo 32)
poner_env_si_falta "$ENVF" S3_PROTOCOL_ACCESS_KEY_ID "$(gen_hex 16)"
poner_env_si_falta "$ENVF" S3_PROTOCOL_ACCESS_KEY_SECRET "$(gen_hex 32)"
poner_env_si_falta "$ENVF" AVISOS_DB_PASSWORD "$(gen_hex 24)"        # contraseña del rol avisos_worker (solo wa_*)
poner_env_si_falta "$ENVF" WA_VERIFY_TOKEN "$(gen_hex 16)"           # el que se escribe en el panel de Meta al registrar el webhook

# 3) Ajustes equivalentes a supabase/config.toml ([api] y [auth])
poner_env_si_falta "$ENVF" SITE_URL "https://duralt.github.io/misan/"
poner_env_si_falta "$ENVF" ADDITIONAL_REDIRECT_URLS "https://duralt.github.io/misan/**"
poner_env_si_falta "$ENVF" JWT_EXPIRY "3600"                        # jwt_expiry = 3600
poner_env_si_falta "$ENVF" DISABLE_SIGNUP "false"                   # enable_signup = true
poner_env_si_falta "$ENVF" ENABLE_EMAIL_SIGNUP "true"               # hace falta para el código por correo
poner_env_si_falta "$ENVF" ENABLE_EMAIL_AUTOCONFIRM "false"         # la persona demuestra su correo con el código
poner_env_si_falta "$ENVF" ENABLE_ANONYMOUS_USERS "false"
poner_env_si_falta "$ENVF" ENABLE_PHONE_SIGNUP "false"              # [auth.sms] apagado
poner_env_si_falta "$ENVF" ENABLE_PHONE_AUTOCONFIRM "false"
poner_env_si_falta "$ENVF" MAILER_OTP_EXP "600"                     # el código vence a los 10 min (lo mismo que acepta la app)
poner_env_si_falta "$ENVF" OTP_LONGITUD "6"                         # cifras del código (ver LEEME antes de cambiarlo)
poner_env_si_falta "$ENVF" SMTP_MAX_FREQUENCY "30s"                 # la app deja reenviar a los 45 s
# Límites de entrada por visitante (Kong, ver kong.yml). «pruebas» va holgado: sus robots llegan todos desde una dirección.
if [[ "$ENTORNO" == "pruebas" ]]; then _verif=150; _otp=150; _otp_h=1000; _subidas=600; _correos=120
else _verif=30; _otp=15; _otp_h=45; _subidas=60; _correos=300; fi
# Una sola vez en un entorno que ya existía: los valores que venían por defecto pasan a los nuevos (uno puesto a mano se queda).
if [[ "$ENV_ERA_NUEVO" == "0" && -z "$(leer_env "$ENVF" AJUSTES_ENTRADA || true)" ]]; then
  for _par in "MAILER_OTP_EXP 3600 600" "RATE_LIMIT_VERIFY 150 $_verif" "RATE_LIMIT_OTP 150 $_otp" "RATE_LIMIT_EMAIL_SENT 120 $_correos"; do
    read -r _k _viejo _nuevo <<< "$_par"
    if [[ "$(leer_env "$ENVF" "$_k" || true)" == "$_viejo" && "$_viejo" != "$_nuevo" ]]; then
      poner_env "$ENVF" "$_k" "$_nuevo"
      dec "  ajuste cambiado: $_k"
    fi
  done
fi
poner_env_si_falta "$ENVF" AJUSTES_ENTRADA "1"
poner_env_si_falta "$ENVF" RATE_LIMIT_VERIFY "$_verif"              # verificar código: cada 5 min por IP
poner_env_si_falta "$ENVF" RATE_LIMIT_OTP "$_otp"                   # pedir código: cada 5 min por IP
poner_env_si_falta "$ENVF" LIMITE_CODIGO_HORA "$_otp_h"             # pedir código: por hora por IP
poner_env_si_falta "$ENVF" LIMITE_SUBIDAS_5MIN "$_subidas"          # subidas al almacén: cada 5 min por IP
poner_env_si_falta "$ENVF" RATE_LIMIT_TOKEN_REFRESH "1500"          # refrescar sesión: cada 5 min por IP
poner_env_si_falta "$ENVF" RATE_LIMIT_EMAIL_SENT "$_correos"        # correos por hora entre todos (una sola IP no llega a la sexta parte)
poner_env_si_falta "$ENVF" LIMITE_IP_MINUTO "$([[ "$ENTORNO" == "pruebas" ]] && echo 12000 || echo 3000)"  # Kong: peticiones por minuto por visitante en toda la API (los robots de «pruebas» llegan todos desde una dirección)
# Asunto del correo del código en el idioma de la cuenta (es, en, fr; sin metadato o con otra cosa: español). Es una plantilla de Go,
# como el cuerpo (stack/plantillas/). Va entre comillas simples aquí y en el .env: compose lo entrega tal cual, con sus «$» y comillas.
# En francés, antes de «:» va un espacio de no separación (U+00A0).
ASUNTO_CODIGO_NUEVO='{{ $i := "" }}{{ with .Data }}{{ $i = printf "%v" .idioma }}{{ end }}{{ if eq $i "en" }}Your MiSan code{{ else if eq $i "fr" }}Votre code MiSan {{ else }}Tu código de MiSan{{ end }}: {{ .Token }}'
poner_env_si_falta "$ENVF" ASUNTO_CODIGO "$ASUNTO_CODIGO_NUEVO"
poner_env_si_falta "$ENVF" PGRST_DB_SCHEMAS "public,graphql_public" # [api] schemas
poner_env_si_falta "$ENVF" PGRST_DB_EXTRA_SEARCH_PATH "public,extensions"
poner_env_si_falta "$ENVF" PGRST_DB_MAX_ROWS "1000"                 # [api] max_rows
poner_env_si_falta "$ENVF" CORS_ORIGINS "https://duralt.github.io"
# Avisos de WhatsApp: nace SIMULADO (no habla con Meta). Pasar a «real» es una decisión explícita (ver LEEME).
poner_env_si_falta "$ENVF" WA_MODO "simulado"
poner_env_si_falta "$ENVF" WA_PHONE_ID ""
poner_env_si_falta "$ENVF" WA_WABA_ID ""
poner_env_si_falta "$ENVF" WA_API_VERSION "v25.0"
poner_env_si_falta "$ENVF" WA_TOKEN ""
poner_env_si_falta "$ENVF" WA_APP_SECRET ""

# 4) SMTP: pueden venir vacías al principio
poner_env_si_falta "$ENVF" SMTP_HOST ""
poner_env_si_falta "$ENVF" SMTP_PORT "587"
poner_env_si_falta "$ENVF" SMTP_USER ""
poner_env_si_falta "$ENVF" SMTP_PASS ""
poner_env_si_falta "$ENVF" SMTP_SENDER ""
poner_env_si_falta "$ENVF" SMTP_SENDER_NAME "MiSan"

# 5) Cambios pedidos ahora (solo los que vengan puestos; no tocan ningún secreto)
cambio() { # CLAVE valor-nuevo
  local actual
  actual=$(leer_env "$ENVF" "$1" || true)
  if [[ "$actual" != "$2" ]]; then
    poner_env "$ENVF" "$1" "$2"
    dec "  ajuste cambiado: $1"
  fi
}
# El asunto de antes (solo español) pasa al de tres idiomas; cualquier otro valor lo puso alguien a mano y se respeta.
if [[ "$(leer_env "$ENVF" ASUNTO_CODIGO)" == 'Tu código de MiSan: {{ .Token }}' ]]; then
  cambio ASUNTO_CODIGO "$ASUNTO_CODIGO_NUEVO"
fi
[[ "$(leer_env "$ENVF" API_HOST)" == "$API_HOST_ARG" ]] || {
  cambio API_HOST "$API_HOST_ARG"
  cambio SUPABASE_PUBLIC_URL "https://${API_HOST_ARG}"
  cambio API_EXTERNAL_URL "https://${API_HOST_ARG}/auth/v1"
  dec "  aviso: cambió el nombre del servidor; las sesiones abiertas dejan de valer (se vuelve a entrar con código)"
}

# --- App web servida desde este servidor (APP_HOST / APP_ALIAS) ---
nombre_valido() { [[ "$1" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ && "$1" == *.* && ! "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; }
if [[ -n "${APP_HOST:-}" ]]; then
  nombre_valido "$APP_HOST" || fallar "APP_HOST no es un nombre de dominio válido (minúsculas, no una IP): «$APP_HOST»"
  [[ "$APP_HOST" != "$(leer_env "$ENVF" API_HOST)" ]] || fallar "APP_HOST no puede ser igual a API_HOST"
  app_actual=$(leer_env "$ENVF" APP_HOST || true)
  if [[ "$app_actual" != "$APP_HOST" ]]; then
    cambio APP_HOST "$APP_HOST"
    cambio SITE_URL "https://${APP_HOST}/"
    cambio ADDITIONAL_REDIRECT_URLS "https://${APP_HOST}/**"
    cambio CORS_ORIGINS "https://${APP_HOST}"
    dec "  la app se servirá en https://${APP_HOST} (SITE_URL, redirecciones y CORS ajustados)"
  fi
fi
if [[ -n "${APP_ALIAS+x}" ]]; then
  alias_limpios=""
  IFS=',' read -r -a _alias <<< "$APP_ALIAS"
  for _a in "${_alias[@]}"; do
    _a="${_a// /}"
    [[ -z "$_a" ]] && continue
    nombre_valido "$_a" || fallar "APP_ALIAS tiene un nombre no válido: «$_a»"
    alias_limpios="${alias_limpios:+$alias_limpios,}$_a"
  done
  cambio APP_ALIAS "$alias_limpios"
fi
if [[ -n "${PORTADA_HOST:-}" ]]; then
  nombre_valido "$PORTADA_HOST" || fallar "PORTADA_HOST no es un nombre de dominio válido (minúsculas, no una IP): «$PORTADA_HOST»"
  cambio PORTADA_HOST "$PORTADA_HOST"
fi
if [[ -n "${PORTADA_ALIAS+x}" ]]; then
  alias_limpios=""
  IFS=',' read -r -a _alias <<< "$PORTADA_ALIAS"
  for _a in "${_alias[@]}"; do
    _a="${_a// /}"
    [[ -z "$_a" ]] && continue
    nombre_valido "$_a" || fallar "PORTADA_ALIAS tiene un nombre no válido: «$_a»"
    alias_limpios="${alias_limpios:+$alias_limpios,}$_a"
  done
  cambio PORTADA_ALIAS "$alias_limpios"
fi
APP_HOST_FINAL=$(leer_env "$ENVF" APP_HOST || true)
APP_ALIAS_FINAL=$(leer_env "$ENVF" APP_ALIAS || true)
PORTADA_HOST_FINAL=$(leer_env "$ENVF" PORTADA_HOST || true)
PORTADA_ALIAS_FINAL=$(leer_env "$ENVF" PORTADA_ALIAS || true)
if [[ -n "$APP_ALIAS_FINAL" && -z "$APP_HOST_FINAL" ]]; then fallar "APP_ALIAS necesita APP_HOST"; fi
if [[ -n "$PORTADA_ALIAS_FINAL" && -z "$PORTADA_HOST_FINAL" ]]; then fallar "PORTADA_ALIAS necesita PORTADA_HOST"; fi
# Ningún nombre puede repetirse (dentro del entorno ni con otro entorno: Caddy no admitiría dos sitios iguales)
nombres_propios=" $API_HOST_ARG ${APP_HOST_FINAL} ${APP_ALIAS_FINAL//,/ } ${PORTADA_HOST_FINAL} ${PORTADA_ALIAS_FINAL//,/ } "
repetidos=$(tr ' ' '\n' <<< "$nombres_propios" | sed '/^$/d' | sort | uniq -d || true)
[[ -z "$repetidos" ]] || fallar "hay nombres repetidos dentro del entorno: $(tr '\n' ' ' <<< "$repetidos")"
for _f in "$RAIZ_MISAN"/*/.env; do
  [[ -f "$_f" && "$_f" != "$ENVF" ]] || continue
  for _k in API_HOST APP_HOST PORTADA_HOST APP_ALIAS PORTADA_ALIAS; do
    _v=$(leer_env "$_f" "$_k" || true)
    for _n in ${_v//,/ }; do
      [[ "$nombres_propios" != *" $_n "* ]] || fallar "el nombre «$_n» ya lo usa otro entorno ($(basename "$(dirname "$_f")"))"
    done
  done
done
# Orígenes extra pedidos de forma explícita: se SUMAN al de la app (no lo reemplazan).
if [[ -n "$APP_HOST_FINAL" && -n "${CORS_ORIGINS:-}" ]]; then
  extra="https://${APP_HOST_FINAL}"
  IFS=',' read -r -a _otros <<< "$CORS_ORIGINS"
  for _o in "${_otros[@]}"; do
    _o="${_o// /}"
    [[ -z "$_o" || ",$extra," == *",$_o,"* ]] || extra+=",$_o"
  done
  CORS_ORIGINS="$extra"
fi

# QA y pruebas corren siempre en simulado: se rechaza ANTES de escribir nada en el .env.
if [[ "${WA_MODO:-}" == "real" ]] && { [[ -f "$DIR/ES_DE_PRUEBA" ]] || [[ "$DE_PRUEBA" == "1" && "$ENV_ERA_NUEVO" == "1" ]]; }; then
  fallar "WA_MODO=real no se permite en un entorno de prueba (ES_DE_PRUEBA): ahí los avisos van siempre en simulado"
fi

# El límite pedido se valida ANTES de escribirlo en el .env (que un valor malo no quede guardado).
if [[ -n "${LIMITE_IP_MINUTO:-}" ]]; then
  [[ "$LIMITE_IP_MINUTO" =~ ^[0-9]{2,7}$ ]] && (( 10#$LIMITE_IP_MINUTO >= 60 )) || fallar "LIMITE_IP_MINUTO debe ser un número entero de 60 en adelante (peticiones por minuto por visitante)"
fi
for k in MAILER_OTP_EXP OTP_LONGITUD LIMITE_CODIGO_HORA LIMITE_SUBIDAS_5MIN LIMITE_IP_MINUTO RATE_LIMIT_VERIFY RATE_LIMIT_OTP RATE_LIMIT_TOKEN_REFRESH RATE_LIMIT_EMAIL_SENT SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_SENDER SMTP_SENDER_NAME SITE_URL ADDITIONAL_REDIRECT_URLS CORS_ORIGINS DISABLE_SIGNUP PUERTO_PG PUERTO_KONG PUERTO_AVISOS WA_MODO WA_PHONE_ID WA_WABA_ID WA_API_VERSION WA_TOKEN WA_APP_SECRET WA_VERIFY_TOKEN; do
  if [[ -n "${!k:-}" ]]; then cambio "$k" "${!k}"; fi
done

# CORS_ORIGINS (coma) -> expresión regular para Caddy; solo se aceptan orígenes simples.
origenes=$(leer_env "$ENVF" CORS_ORIGINS)
re=""
IFS=',' read -r -a lista <<< "$origenes"
for o in "${lista[@]}"; do
  o="${o// /}"
  [[ -z "$o" ]] && continue
  [[ "$o" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || fallar "CORS_ORIGINS tiene un origen no válido: «$o» (formato https://sitio.ejemplo, sin barra final)"
  o="${o//./\\.}"
  re="${re:+$re|}$o"
done
[[ -n "$re" ]] || fallar "CORS_ORIGINS quedó vacío"
cambio CORS_ORIGINS_RE "$re"

for _k in RATE_LIMIT_VERIFY RATE_LIMIT_OTP LIMITE_CODIGO_HORA LIMITE_SUBIDAS_5MIN RATE_LIMIT_EMAIL_SENT MAILER_OTP_EXP; do
  [[ "$(leer_env "$ENVF" "$_k")" =~ ^[1-9][0-9]{0,6}$ ]] || fallar "$_k debe ser un número entero mayor que 0"
done
[[ "$(leer_env "$ENVF" OTP_LONGITUD)" =~ ^([6-9]|10)$ ]] || fallar "OTP_LONGITUD debe estar entre 6 y 10"
cambio KONG_CONFIG_SUMA "$(cat "$DIR/kong/kong.yml" "$DIR/kong/kong-entrypoint.sh" | sha256sum | cut -c1-16)"
[[ "$(leer_env "$ENVF" DISABLE_SIGNUP)" =~ ^(true|false)$ ]] || fallar "DISABLE_SIGNUP debe ser true o false"
_lim=$(leer_env "$ENVF" LIMITE_IP_MINUTO)
[[ "$_lim" =~ ^[0-9]{2,7}$ ]] && (( 10#$_lim >= 60 )) || fallar "LIMITE_IP_MINUTO debe ser un número entero de 60 en adelante (peticiones por minuto por visitante)"

# --- Avisos de WhatsApp: comprobaciones (nunca imprimen un valor) ---
WA_MODO_FINAL=$(leer_env "$ENVF" WA_MODO)
[[ "$WA_MODO_FINAL" =~ ^(simulado|real)$ ]] || fallar "WA_MODO debe ser simulado o real"
[[ "$(leer_env "$ENVF" WA_API_VERSION)" =~ ^v[0-9]{1,3}\.[0-9]{1,2}$ ]] || fallar "WA_API_VERSION debe verse como v25.0"
[[ -z "$(leer_env "$ENVF" WA_PHONE_ID)" || "$(leer_env "$ENVF" WA_PHONE_ID)" =~ ^[0-9]{5,25}$ ]] || fallar "WA_PHONE_ID debe ser solo números"
[[ -z "$(leer_env "$ENVF" WA_WABA_ID)" || "$(leer_env "$ENVF" WA_WABA_ID)" =~ ^[0-9]{5,25}$ ]] || fallar "WA_WABA_ID debe ser solo números"
[[ "$(leer_env "$ENVF" PUERTO_AVISOS)" =~ ^[0-9]{2,5}$ ]] || fallar "PUERTO_AVISOS no es un puerto"
if [[ "$WA_MODO_FINAL" == "real" ]]; then
  for _k in WA_TOKEN WA_PHONE_ID WA_APP_SECRET WA_VERIFY_TOKEN; do
    [[ -n "$(leer_env "$ENVF" "$_k" || true)" ]] || fallar "WA_MODO=real exige $_k (llega por --wa-stdin; falta)"
  done
  # QA y pruebas corren siempre en simulado: la marca puede haberse creado en esta misma corrida (más abajo) o antes.
  if [[ "$DE_PRUEBA" == "1" && "$ENV_ERA_NUEVO" == "1" || -f "$DIR/ES_DE_PRUEBA" ]]; then
    fallar "WA_MODO=real no se permite en un entorno de prueba (ES_DE_PRUEBA): ahí los avisos van siempre en simulado"
  fi
fi

# Marca de entorno de prueba: solo al crear; un entorno que ya existía no cambia de naturaleza
if [[ "$DE_PRUEBA" == "1" ]]; then
  if [[ "$ENV_ERA_NUEVO" == "1" ]]; then
    date -u +%Y-%m-%dT%H:%M:%SZ > "$DIR/ES_DE_PRUEBA"
    dec "  marca ES_DE_PRUEBA creada (entorno de prueba)"
  else
    dec "  aviso: el entorno ya existía; --de-prueba no cambia su naturaleza (marca: $([[ -f "$DIR/ES_DE_PRUEBA" ]] && echo sí || echo no))"
  fi
fi

# Llaves de age para las copias.
# - La llave DEL SERVIDOR (age_servidor.key, 600) se crea una vez y su pública entra como destinatario:
#   así las copias locales se cifran sin depender de ninguna llave de una persona.
# - AGE_PUBLICA (llaves públicas de afuera, separadas por espacios) se AÑADE sin duplicar.
# - age_publica.txt lleva una llave pública por línea (todas son destinatarias de cada copia).
command -v age-keygen >/dev/null || fallar "falta «age» (corre instalar.sh o apt install age)"
if [[ ! -f "$DIR/age_servidor.key" ]]; then
  (umask 077; age-keygen -o "$DIR/age_servidor.key" >/dev/null 2>&1) || fallar "no se pudo crear la llave age del servidor"
  chmod 600 "$DIR/age_servidor.key"
  dec "  llave age del servidor creada (age_servidor.key, permisos 600)"
fi
agregar_destinatario() { # llave pública; no duplica
  touch "$DIR/age_publica.txt"
  grep -qxF "$1" "$DIR/age_publica.txt" || printf '%s\n' "$1" >> "$DIR/age_publica.txt"
}
agregar_destinatario "$(age-keygen -y "$DIR/age_servidor.key")"
if [[ -n "${AGE_PUBLICA:-}" ]]; then
  read -r -a _llaves_age <<< "$AGE_PUBLICA"
  for _l in "${_llaves_age[@]}"; do
    [[ "$_l" =~ ^age1[a-z0-9]{50,}$ ]] || fallar "AGE_PUBLICA tiene un valor que no es una llave pública de age (debe empezar por age1)"
  done
  for _l in "${_llaves_age[@]}"; do agregar_destinatario "$_l"; done
fi
# Llaves públicas guardadas en el propio repositorio (una por línea; las privadas las guarda el dueño fuera del servidor).
# Son públicas: sirven solo para cifrar. Así una copia que salga del servidor puede abrirse aunque el servidor se pierda.
_aqui="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$_aqui/age_publicas.txt" ]]; then
  while IFS= read -r _l; do
    _l="${_l%%#*}"; _l="${_l//[[:space:]]/}"
    [[ -z "$_l" ]] && continue
    [[ "$_l" =~ ^age1[a-z0-9]{50,}$ ]] || fallar "age_publicas.txt tiene una línea que no es una llave pública de age"
    agregar_destinatario "$_l"
  done < "$_aqui/age_publicas.txt"
fi
chmod 644 "$DIR/age_publica.txt"
dec "  destinatarios de las copias: $(grep -c . "$DIR/age_publica.txt") (llave del servidor + las de AGE_PUBLICA)"

# Scripts en un sitio fijo para la tarea diaria (así no depende de dónde se descargó el repo)
SCRIPTS_FIJOS="$RAIZ_MISAN/infra"
if [[ "$AQUI" != "$SCRIPTS_FIJOS" ]]; then
  install -d -m 750 "$SCRIPTS_FIJOS" "$SCRIPTS_FIJOS/lib"
  cp -a "$AQUI"/*.sh "$AQUI/visitas.py" "$SCRIPTS_FIJOS/"
  cp -a "$AQUI/lib/comun.sh" "$AQUI/lib/frente.sh" "$AQUI/lib/vigilante_correo.py" "$AQUI/lib/servir_copias.sh" "$SCRIPTS_FIJOS/lib/"
fi

# Copia diaria 07:30 UTC en el crontab del usuario que corre esto (sin root, idempotente)
if [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  if command -v crontab >/dev/null 2>&1; then
    marca_cron="# misan-copia:${ENTORNO}"
    extra_env=""
    [[ -n "${MISAN_RAIZ:-}" ]] && extra_env+="MISAN_RAIZ=${MISAN_RAIZ} "
    [[ -n "${MISAN_COPIAS:-}" ]] && extra_env+="MISAN_COPIAS=${MISAN_COPIAS} "
    linea_cron="30 7 * * * ${extra_env}/bin/bash ${SCRIPTS_FIJOS}/copia_nocturna.sh ${ENTORNO} ${marca_cron}"
    # La marca va al final de la línea y se compara entera: «pruebas» no debe tocar la de «pruebas-2».
    otras=$(crontab -l 2>/dev/null | grep -vE "${marca_cron}\$" || true)
    { [[ -n "$otras" ]] && printf '%s\n' "$otras"; printf '%s\n' "$linea_cron"; } | crontab -
    dec "  copia diaria instalada en el crontab de $(id -un): 07:30 UTC, registro en $DIR/copia.log"
    # Visitas: resumen de ayer a las 04:17 UTC (00:17 en Santo Domingo).
    marca_visitas="# misan-visitas:${ENTORNO}"
    linea_visitas="17 4 * * * ${extra_env}python3 -I ${SCRIPTS_FIJOS}/visitas.py ${ENTORNO} >> ${DIR}/visitas.log 2>&1 ${marca_visitas}"
    otras=$(crontab -l 2>/dev/null | grep -vE "${marca_visitas}\$" || true)
    { [[ -n "$otras" ]] && printf '%s\n' "$otras"; printf '%s\n' "$linea_visitas"; } | crontab -
    dec "  resumen de visitas instalado en el crontab: 04:17 UTC, registro en $DIR/visitas.log"
    # Vigilante cada 5 min: el entorno piloto; en otro, solo si se pide con VIGILANTE=1.
    if [[ "$ENTORNO" == "piloto" || "${VIGILANTE:-0}" == "1" ]]; then
      marca_vigilante="# misan-vigilante:${ENTORNO}"
      env_vigilante="$extra_env"
      [[ "${VIGILANTE_SIN_VERIFICAR:-0}" != "1" ]] || env_vigilante+="VIGILANTE_SIN_VERIFICAR=1 "   # solo ensayo
      linea_vigilante="*/5 * * * * ${env_vigilante}/bin/bash ${SCRIPTS_FIJOS}/vigilante.sh correr ${ENTORNO} >> ${DIR}/vigilante.log 2>&1 ${marca_vigilante}"
      otras=$(crontab -l 2>/dev/null | grep -vE "${marca_vigilante}\$" || true)
      { [[ -n "$otras" ]] && printf '%s\n' "$otras"; printf '%s\n' "$linea_vigilante"; } | crontab -
      touch "$DIR/vigilante_instalado"
      VIGILANTE_INSTALADO=1
      dec "  vigilante instalado en el crontab: cada 5 min (alertas: bash $AQUI/vigilante.sh poner-correo ${ENTORNO})"
    fi
  else
    dec "  AVISO: no hay «crontab» (paquete cron): la copia diaria NO quedó instalada (instalar.sh lo instala)"
  fi
fi

# Enlaces de Android (App Links): /.well-known/assetlinks.json con la huella pública de la firma (sin firma: no se sirve, sin fallar)
bash "$AQUI/assetlinks.sh" "$ENTORNO" || true

# Dueño de los archivos: la persona de despliegue (si esto corre como root)
if [[ "$(id -u)" == "0" && "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  usuario="${USUARIO_DESPLIEGUE:-misan}"
  if id "$usuario" >/dev/null 2>&1; then
    chown -R "$usuario:$usuario" "$DIR" "$FRENTE" "$FRENTE_WEB/$ENTORNO" "$RAIZ_MISAN/registros/$ENTORNO"
    chown "$usuario:$usuario" "$RAIZ_MISAN/registros"
  fi
fi

# Sitios de este entorno para el frente (API, app y portada). No llevan secretos.
escribir_sitio() {
  local sitio="$FRENTE/sitios/${ENTORNO}.caddy"
  rm -f "$sitio.anterior" "$sitio.nuevo"
  frente_generar_sitio "$ENTORNO" "$ENVF" > "$sitio.nuevo"
  if [[ -f "$sitio" ]]; then
    if cmp -s "$sitio" "$sitio.nuevo"; then rm -f "$sitio.nuevo"; return 1; fi   # sin cambios
    mv "$sitio" "$sitio.anterior"
  fi
  mv "$sitio.nuevo" "$sitio"
  chmod 644 "$sitio"
  return 0
}
rm -rf "$DIR/caddy"   # restos del diseño viejo (un Caddy por entorno)

if [[ "${MISAN_SIN_DOCKER:-0}" == "1" ]]; then
  escribir_sitio || true
  rm -f "$FRENTE/sitios/${ENTORNO}.caddy.anterior"
  dec "Entorno «$ENTORNO» preparado en $DIR (sin Docker: modo prueba en seco)."
  exit 0
fi

# --- Docker ---
carpeta_entorno "$ENTORNO"
# Servicio de avisos: el perfil se enciende solo si hay código del servicio (ya copiado ahora o en una corrida anterior).
if [[ -f "$DIR/avisos/avisos.py" && -f "$DIR/avisos/Dockerfile" ]]; then
  cambio COMPOSE_PROFILES avisos
  PERFIL_AVISOS=1
else
  PERFIL_AVISOS=0
  dec "  AVISO: este entorno NO lleva el servicio de avisos (no llegó el código: servicios/avisos/ ni avisos/ junto a infra/); todo lo demás sigue igual"
fi
compose config -q || fallar "el compose no pasa la validación (revisa $ENVF sin mostrar su contenido)"
# Se construye ANTES de tocar nada en marcha: si el código del servicio no se construye, el entorno queda como estaba.
if [[ "$PERFIL_AVISOS" == "1" ]]; then
  dec "Construyendo el servicio de avisos..."
  compose build avisos >/dev/null || fallar "no se pudo construir el servicio de avisos (el entorno sigue como estaba; mira: docker compose build avisos)"
fi

dec "Levantando «$ENTORNO» (la primera vez descarga las imágenes; puede tardar varios minutos)..."
compose up -d --wait --wait-timeout 600

# Contraseña del rol avisos_worker (la guarda el .env; la migración de la base crea el rol SIN contraseña).
# Entra por la entrada estándar de psql: no queda en la lista de procesos. Si el rol aún no existe, no pasa nada:
# al volver a correr esto después de subir la base queda puesta.
if [[ "$PERFIL_AVISOS" == "1" ]]; then
  _usuario_pg="${PG_USUARIO_COPIA:-supabase_admin}"
  _hay=$(printf '%s\n' "select count(*) from pg_roles where rolname = 'avisos_worker';" \
    | compose exec -T db psql -U "$_usuario_pg" -h localhost -d postgres -At -q -v ON_ERROR_STOP=1 2>/dev/null || true)
  if [[ "${_hay//[[:space:]]/}" == "1" ]]; then
    if printf "alter role avisos_worker with login password '%s';\n" "$(leer_env "$ENVF" AVISOS_DB_PASSWORD)" \
      | compose exec -T db psql -U "$_usuario_pg" -h localhost -d postgres -At -q -v ON_ERROR_STOP=1 >/dev/null 2>&1; then
      dec "  avisos: contraseña del rol avisos_worker puesta"
    else
      dec "  AVISO: no se pudo poner la contraseña del rol avisos_worker"
    fi
  else
    dec "  avisos: el rol avisos_worker todavía no existe (lo crea la migración de la base); después de subirla, vuelve a correr «Servidor · instalar» para ponerle su contraseña"
  fi
fi

# El frente: escribe los sitios de este entorno, valida TODO y recarga sin corte (si algo falla, deja todo como estaba).
if escribir_sitio; then
  frente_aplicar "$ENTORNO" || fallar "el frente no aceptó los sitios de «$ENTORNO»"
elif ! frente_corriendo; then
  # sin cambios en el sitio, pero el frente no corre (p. ej. máquina nueva con el entorno ya creado)
  cp -p "$FRENTE/sitios/${ENTORNO}.caddy" "$FRENTE/sitios/${ENTORNO}.caddy.anterior"
  frente_aplicar "$ENTORNO" || fallar "el frente no arrancó"
else
  frente_al_dia || fallar "no se pudo actualizar el contenedor del frente"
  dec "  frente: los sitios de «$ENTORNO» no cambiaron"
fi

# Primera pasada del vigilante ya con todo en marcha: así salud.sh no espera 5 min por ella.
if [[ "${VIGILANTE_INSTALADO:-0}" == "1" ]]; then
  bash "$SCRIPTS_FIJOS/vigilante.sh" correr "$ENTORNO" >> "$DIR/vigilante.log" 2>&1 || dec "  AVISO: la primera pasada del vigilante no terminó"
  if [[ "$(id -u)" == "0" ]] && id "${USUARIO_DESPLIEGUE:-misan}" >/dev/null 2>&1; then
    chown -f "${USUARIO_DESPLIEGUE:-misan}:" "$DIR"/vigilante_estado "$DIR"/vigilante.log "$DIR"/.vigilante.candado || true
  fi
fi

# Registro de las imágenes que quedaron corriendo (identificadores, no secretos)
{
  echo "# Imágenes en marcha de $ENTORNO ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
  for cid in $(compose ps -q); do
    docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}} {{.Config.Image}} {{.Image}}' "$cid"
  done
} > "$DIR/imagenes.txt"

# La puerta: que la clave del límite sea la dirección real del visitante y que el límite funcione. Corre con el
# entorno ya en marcha y el frente aplicado; si falla, se dice claro al final (el entorno queda en marcha).
PUERTA_RC=0
if [[ "${MISAN_SIN_PRUEBA_PUERTA:-0}" == "1" ]]; then
  dec "  AVISO: prueba de la puerta omitida (MISAN_SIN_PRUEBA_PUERTA=1): el límite por visitante NO se comprobó"
else
  dec ""
  bash "$AQUI/comprobar_puerta.sh" "$ENTORNO" >&2 || PUERTA_RC=$?
fi

dec ""
dec "Entorno «$ENTORNO» listo."
dec "  API:      https://$(leer_env "$ENVF" API_HOST)   (el certificado HTTPS se pide la primera vez que alguien entra; puede tardar un minuto)"
if [[ -n "$APP_HOST_FINAL" ]]; then
  dec "  App web:  https://${APP_HOST_FINAL}   (publica una versión con: bash $AQUI/desplegar_app.sh $ENTORNO <archivo.tar.gz>)"
fi
if [[ -n "$PORTADA_HOST_FINAL" ]]; then
  dec "  Portada:  https://${PORTADA_HOST_FINAL}   (publica con: bash $AQUI/desplegar_portada.sh $ENTORNO <archivo.tar.gz>; mientras tanto redirige a la app)"
  dec "  Android:  https://${PORTADA_HOST_FINAL}/android/ultima.json   (publica con: bash $AQUI/publicar_apk.sh $ENTORNO <archivo.apk> <version> <compilacion>; funciona haya o no portada)"
fi
dec "  Panel:    por túnel SSH a 127.0.0.1:$(leer_env "$ENVF" PUERTO_KONG); usuario $(leer_env "$ENVF" DASHBOARD_USERNAME), contraseña en $ENVF (clave DASHBOARD_PASSWORD, no se imprime)"
dec "  Postgres: 127.0.0.1:$(leer_env "$ENVF" PUERTO_PG) (solo por túnel SSH)"
if [[ "$PERFIL_AVISOS" == "1" ]]; then
  dec "  Avisos:   modo $WA_MODO_FINAL; webhook de Meta en https://$(leer_env "$ENVF" API_HOST)/wa/webhook (token de verificación en $ENVF, clave WA_VERIFY_TOKEN, no se imprime)"
fi
dec "  Siguiente: bash $AQUI/salud.sh $ENTORNO"
if (( PUERTA_RC != 0 )); then
  dec ""
  fallar "la prueba de la puerta FALLÓ (arriba dice cuál): el entorno está en marcha pero el límite por visitante o la clave del visitante NO están comprobados. Revisa y corre «bash $AQUI/comprobar_puerta.sh $ENTORNO»"
fi
