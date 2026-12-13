#!/usr/bin/env bash
# Crea (o actualiza) un entorno de MiSan en /opt/misan/<entorno>/ y lo levanta.
#
#   crear_entorno.sh <entorno> <API_HOST> [--de-prueba] [--smtp-stdin]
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
#
# Ajustes opcionales (variables de entorno; si no vienen se usan los valores por defecto
# la primera vez y, en corridas siguientes, solo se cambian los que vengan puestos):
#   SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_SENDER SMTP_SENDER_NAME  AGE_PUBLICA
#   SITE_URL ADDITIONAL_REDIRECT_URLS CORS_ORIGINS (lista separada por comas)
#   RATE_LIMIT_VERIFY RATE_LIMIT_OTP RATE_LIMIT_TOKEN_REFRESH (por IP cada 5 min; 150/150/1500)
#   DISABLE_SIGNUP (true/false)  PUERTO_PG  PUERTO_KONG
#   APP_HOST  nombre donde se sirve la app web desde este servidor (p. ej. misan.do; en pruebas
#             app.<ip-con-guiones>.sslip.io). Con él: HTTPS propio en Caddy, y SITE_URL, redirecciones
#             de GoTrue y CORS quedan apuntando a https://APP_HOST. Sin él todo sigue como antes.
#   APP_ALIAS nombres extra (coma) que redirigen con 308 a APP_HOST (p. ej. www.misan.do)
#   (si APP_HOST/APP_ALIAS no vienen, una corrida posterior NO los quita; APP_ALIAS= vacío sí quita los alias)
# Con --smtp-stdin, las variables SMTP_* se leen de la entrada estándar como líneas
# CLAVE=valor (así la contraseña no queda en la lista de procesos ni en el historial).
#
# Ganchos para pruebas en seco (no para producción):
#   MISAN_RAIZ=/ruta   cambia /opt/misan      MISAN_SIN_DOCKER=1   no toca Docker ni el crontab

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
API_HOST_ARG="${2:-}"
SMTP_STDIN=0
DE_PRUEBA=0
[[ -n "$ENTORNO" && -n "$API_HOST_ARG" ]] || fallar "uso: crear_entorno.sh <entorno> <API_HOST> [--de-prueba] [--smtp-stdin]"
shift 2
while [[ $# -gt 0 ]]; do
  case "$1" in
    --smtp-stdin) SMTP_STDIN=1 ;;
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

# --- Ajustes SMTP por la entrada estándar (lista blanca de claves) ---
if [[ "$SMTP_STDIN" == "1" ]]; then
  while IFS= read -r linea || [[ -n "$linea" ]]; do
    [[ "$linea" =~ ^(SMTP_HOST|SMTP_PORT|SMTP_USER|SMTP_PASS|SMTP_SENDER|SMTP_SENDER_NAME)=(.*)$ ]] || continue
    export "${BASH_REMATCH[1]}=${BASH_REMATCH[2]}"
  done
fi

DIR="${RAIZ_MISAN}/${ENTORNO}"
ENVF="$DIR/.env"
install -d -m 750 "$RAIZ_MISAN" "$DIR" 2>/dev/null || mkdir -p "$DIR"

# --- Copia los archivos del stack (compose, Caddy, Kong, SQL de arranque, plantillas) ---
# Se pisan en cada corrida: así un cambio del repo llega al servidor. El .env NO se toca aquí.
APP_CADDY_ANTES=$(cat "$DIR/caddy/sitios/app.caddy" 2>/dev/null || true)
cp -a "$AQUI/stack/." "$DIR/"
chmod 755 "$DIR/kong/kong-entrypoint.sh"
# La app web: «versiones/» guarda lo publicado y «actual» (enlace) apunta a la versión en uso.
mkdir -p "$DIR/app/versiones"
chmod 755 "$DIR/app" "$DIR/app/versiones"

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
poner_env_si_falta "$ENVF" PUERTO_PG "${PUERTO_PG:-5432}"
poner_env_si_falta "$ENVF" PUERTO_KONG "${PUERTO_KONG:-8000}"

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
poner_env_si_falta "$ENVF" MAILER_OTP_EXP "3600"                    # otp_expiry; la app deja de aceptar a los 10 min
poner_env_si_falta "$ENVF" SMTP_MAX_FREQUENCY "30s"                 # la app deja reenviar a los 45 s
poner_env_si_falta "$ENVF" RATE_LIMIT_VERIFY "150"                  # verificar código: cada 5 min por IP (una oficina entera detrás de una IP)
poner_env_si_falta "$ENVF" RATE_LIMIT_OTP "150"                     # pedir código: cada 5 min por IP
poner_env_si_falta "$ENVF" RATE_LIMIT_TOKEN_REFRESH "1500"          # refrescar sesión: cada 5 min por IP
poner_env_si_falta "$ENVF" RATE_LIMIT_EMAIL_SENT "120"              # correos por hora (26 personas entrando juntas)
poner_env_si_falta "$ENVF" ASUNTO_CODIGO "Tu código de MiSan: {{ .Token }}"
poner_env_si_falta "$ENVF" PGRST_DB_SCHEMAS "public,graphql_public" # [api] schemas
poner_env_si_falta "$ENVF" PGRST_DB_EXTRA_SEARCH_PATH "public,extensions"
poner_env_si_falta "$ENVF" PGRST_DB_MAX_ROWS "1000"                 # [api] max_rows
poner_env_si_falta "$ENVF" CORS_ORIGINS "https://duralt.github.io"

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
APP_HOST_FINAL=$(leer_env "$ENVF" APP_HOST || true)
APP_ALIAS_FINAL=$(leer_env "$ENVF" APP_ALIAS || true)
if [[ -n "$APP_ALIAS_FINAL" && -z "$APP_HOST_FINAL" ]]; then fallar "APP_ALIAS necesita APP_HOST"; fi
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

# Sitio de Caddy de la app (se vuelve a escribir en cada corrida; sin APP_HOST queda el vacío del repo)
if [[ -n "$APP_HOST_FINAL" ]]; then
  {
    sed "s|__APP_HOST__|${APP_HOST_FINAL}|g" "$AQUI/stack/caddy/app.caddy.plantilla"
    if [[ -n "$APP_ALIAS_FINAL" ]]; then
      printf '\n# Otros nombres: redirigen a la dirección principal conservando la ruta.\n'
      printf '%s {\n\tredir https://%s{uri} 308\n}\n' "${APP_ALIAS_FINAL//,/, }" "$APP_HOST_FINAL"
    fi
  } > "$DIR/caddy/sitios/app.caddy"
fi

for k in RATE_LIMIT_VERIFY RATE_LIMIT_OTP RATE_LIMIT_TOKEN_REFRESH RATE_LIMIT_EMAIL_SENT SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_SENDER SMTP_SENDER_NAME SITE_URL ADDITIONAL_REDIRECT_URLS CORS_ORIGINS DISABLE_SIGNUP PUERTO_PG PUERTO_KONG; do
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

[[ "$(leer_env "$ENVF" DISABLE_SIGNUP)" =~ ^(true|false)$ ]] || fallar "DISABLE_SIGNUP debe ser true o false"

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
chmod 644 "$DIR/age_publica.txt"
dec "  destinatarios de las copias: $(grep -c . "$DIR/age_publica.txt") (llave del servidor + las de AGE_PUBLICA)"

# Scripts en un sitio fijo para la tarea diaria (así no depende de dónde se descargó el repo)
SCRIPTS_FIJOS="$RAIZ_MISAN/infra"
if [[ "$AQUI" != "$SCRIPTS_FIJOS" ]]; then
  install -d -m 750 "$SCRIPTS_FIJOS" "$SCRIPTS_FIJOS/lib"
  cp -a "$AQUI"/*.sh "$SCRIPTS_FIJOS/"
  cp -a "$AQUI/lib/comun.sh" "$SCRIPTS_FIJOS/lib/"
fi

# Copia diaria 07:30 UTC en el crontab del usuario que corre esto (sin root, idempotente)
if [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  if command -v crontab >/dev/null 2>&1; then
    marca_cron="# misan-copia:${ENTORNO}"
    extra_env=""
    [[ -n "${MISAN_RAIZ:-}" ]] && extra_env+="MISAN_RAIZ=${MISAN_RAIZ} "
    [[ -n "${MISAN_COPIAS:-}" ]] && extra_env+="MISAN_COPIAS=${MISAN_COPIAS} "
    linea_cron="30 7 * * * ${extra_env}/bin/bash ${SCRIPTS_FIJOS}/copia_nocturna.sh ${ENTORNO} ${marca_cron}"
    otras=$(crontab -l 2>/dev/null | grep -vF "$marca_cron" || true)
    { [[ -n "$otras" ]] && printf '%s\n' "$otras"; printf '%s\n' "$linea_cron"; } | crontab -
    dec "  copia diaria instalada en el crontab de $(id -un): 07:30 UTC, registro en $DIR/copia.log"
  else
    dec "  AVISO: no hay «crontab» (paquete cron): la copia diaria NO quedó instalada (instalar.sh lo instala)"
  fi
fi

# Dueño de los archivos: la persona de despliegue (si esto corre como root)
if [[ "$(id -u)" == "0" && "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  usuario="${USUARIO_DESPLIEGUE:-misan}"
  if id "$usuario" >/dev/null 2>&1; then chown -R "$usuario:$usuario" "$DIR"; fi
fi

if [[ "${MISAN_SIN_DOCKER:-0}" == "1" ]]; then
  dec "Entorno «$ENTORNO» preparado en $DIR (sin Docker: modo prueba en seco)."
  exit 0
fi

# --- Docker ---
carpeta_entorno "$ENTORNO"
compose config -q || fallar "el compose no pasa la validación (revisa $ENVF sin mostrar su contenido)"

# Los puertos 80 y 443 son del primer entorno que los toma (un solo Caddy por servidor).
if [[ -z "$(compose ps -q caddy 2>/dev/null || true)" ]]; then
  escuchando=$(ss -ltnH 2>/dev/null | awk '{print $4}' || true)   # a una variable: «| grep -q» daría SIGPIPE
  if grep -Eq '(^|:)(80|443)$' <<< "$escuchando"; then
    fallar "los puertos 80 o 443 ya los usa otra cosa (¿otro entorno?). Un servidor con dos entornos necesita un Caddy compartido (ver LEEME.md)."
  fi
fi

dec "Levantando «$ENTORNO» (la primera vez descarga las imágenes; puede tardar varios minutos)..."
compose up -d --wait --wait-timeout 600

# Si cambió el sitio de la app, Caddy lo recarga sin cortar nada (la carpeta ./caddy está montada entera).
if [[ "$(cat "$DIR/caddy/sitios/app.caddy" 2>/dev/null || true)" != "$APP_CADDY_ANTES" ]]; then
  if compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
    dec "  Caddy recargó el sitio de la app"
  else
    dec "  AVISO: Caddy no pudo recargar el sitio de la app (mira: docker compose logs caddy); reinícialo con «compose restart caddy»"
  fi
fi

# Registro de las imágenes que quedaron corriendo (identificadores, no secretos)
{
  echo "# Imágenes en marcha de $ENTORNO ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
  for cid in $(compose ps -q); do
    docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}} {{.Config.Image}} {{.Image}}' "$cid"
  done
} > "$DIR/imagenes.txt"

dec ""
dec "Entorno «$ENTORNO» listo."
dec "  API:      https://$(leer_env "$ENVF" API_HOST)   (el certificado HTTPS se pide la primera vez que alguien entra; puede tardar un minuto)"
if [[ -n "$APP_HOST_FINAL" ]]; then
  dec "  App web:  https://${APP_HOST_FINAL}   (publica una versión con: bash $AQUI/desplegar_app.sh $ENTORNO <archivo.tar.gz>)"
fi
dec "  Panel:    por túnel SSH a 127.0.0.1:$(leer_env "$ENVF" PUERTO_KONG); usuario $(leer_env "$ENVF" DASHBOARD_USERNAME), contraseña en $ENVF (clave DASHBOARD_PASSWORD, no se imprime)"
dec "  Postgres: 127.0.0.1:$(leer_env "$ENVF" PUERTO_PG) (solo por túnel SSH)"
dec "  Siguiente: bash $AQUI/salud.sh $ENTORNO"
