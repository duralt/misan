#!/usr/bin/env bash
# Instala (o pone al día) el servidor y un entorno de MiSan. Se puede repetir sin dañar nada.
#   servidor_instalar.sh <entorno> [<api_host>]
# Antes hay que correr servidor_conectar.sh (con el usuario inicial la primera vez).
# Variables:
#   INFRA_DIR     carpeta infra/ que se sube (por defecto ./infra)
#   DE_PRUEBA=1   marca el entorno como de pruebas (solo cuenta al crearlo)
#   SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_SENDER   correo de los códigos (opcionales)
#   AGE_PUBLICA   llave PÚBLICA de las copias (opcional)
#   SOLO_ENTORNO=1  salta instalar.sh (para poner al día solo los ajustes del entorno)
set -euo pipefail
ENTORNO="${1:?entorno}"; API_HOST="${2:-}"
INFRA_DIR="${INFRA_DIR:-infra}"
USUARIO_DESPLIEGUE=misan
[[ "$ENTORNO" =~ ^[a-z0-9-]+$ ]] || { echo "::error::Entorno no válido"; exit 1; }
[ -f "$INFRA_DIR/instalar.sh" ] || { echo "::error::No encuentro $INFRA_DIR/instalar.sh"; exit 1; }
if [ -n "$API_HOST" ] && ! [[ "$API_HOST" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]]; then echo "::error::api_host no válido"; exit 1; fi
if [ -n "${AGE_PUBLICA:-}" ] && ! [[ "$AGE_PUBLICA" =~ ^age1[a-z0-9]+$ ]]; then echo "::error::AGE_PUBLICA no parece una llave pública de age"; exit 1; fi

# Sube infra/ y, dentro, el código del servicio de avisos (servicios/avisos/ → ~/infra/avisos/), que es donde
# crear_entorno.sh lo busca. Sin ese código el entorno queda como estaba (el servicio no se enciende).
subir_infra() {
  local tmp raiz
  tmp="$(mktemp -d)"; raiz="$(dirname "$INFRA_DIR")"
  cp -a "$INFRA_DIR" "$tmp/infra"
  if [ -f "$raiz/servicios/avisos/avisos.py" ] && [ -f "$raiz/servicios/avisos/Dockerfile" ]; then
    rm -rf "$tmp/infra/avisos"; mkdir "$tmp/infra/avisos"
    cp "$raiz/servicios/avisos/avisos.py" "$raiz/servicios/avisos/Dockerfile" "$tmp/infra/avisos/"
    [ ! -f "$raiz/servicios/avisos/.dockerignore" ] || cp "$raiz/servicios/avisos/.dockerignore" "$tmp/infra/avisos/"
  fi
  tar -C "$tmp" -czf - infra | ssh servidor \
    'set -e; rm -rf ~/infra.nuevo; mkdir ~/infra.nuevo; tar -xzf - -C ~/infra.nuevo; rm -rf ~/infra; mv ~/infra.nuevo/* ~/infra; rmdir ~/infra.nuevo'
  rm -rf "$tmp"
}

if [ "${SOLO_ENTORNO:-0}" != 1 ]; then
  echo "::group::Preparar la máquina (instalar.sh)"
  subir_infra
  # instalar.sh corre SUELTO de la conexión: al encender el cortafuegos la sesión SSH puede caerse
  # (pasó en el servidor real el 13 dic). Se lanza en segundo plano, deja su registro y su código de
  # salida en /var/log, y aquí se espera preguntando con conexiones nuevas.
  ssh servidor 'sudo -n rm -f /var/log/misan-instalar.cod; sudo -n nohup bash -c "env DEBIAN_FRONTEND=noninteractive bash $HOME/infra/instalar.sh > /var/log/misan-instalar.log 2>&1; echo \$? > /var/log/misan-instalar.cod" > /dev/null 2>&1 < /dev/null &'
  # Se pregunta siempre con el mismo usuario que ya entró (probar con otro dejaría intentos
  # fallidos en el registro y fail2ban podría vetar esta máquina al instalarse).
  preguntar() { ssh -o ConnectTimeout=10 servidor "$1" 2>/dev/null < /dev/null || true; }
  cod=""
  for _ in $(seq 1 120); do
    sleep 10
    cod="$(preguntar 'sudo -n cat /var/log/misan-instalar.cod 2>/dev/null' | tr -cd '0-9')"
    [ -n "$cod" ] && break
  done
  preguntar 'sudo -n cat /var/log/misan-instalar.log'
  cod="${cod:-999}"
  echo "::endgroup::"
  if [ "$cod" = 3 ]; then echo "::error::SERVIDOR: la máquina quedó preparada pero SSH sigue aceptando contraseña (no había llave autorizada)"; exit 1; fi
  if [ "$cod" = 999 ]; then echo "::error::SERVIDOR: instalar.sh no terminó en 20 minutos o no se pudo preguntar por él"; exit 1; fi
  if [ "$cod" != 0 ]; then echo "::error::SERVIDOR: instalar.sh falló (código $cod)"; exit 1; fi
  echo "::notice::SERVIDOR máquina preparada (cortafuegos, fail2ban, Docker, SSH solo con llave)"
fi

# De aquí en adelante se trabaja como el usuario de despliegue.
sed -i "s/^  User .*/  User $USUARIO_DESPLIEGUE/" ~/.ssh/config
if ! ssh servidor true 2>/dev/null; then echo "::error::SERVIDOR: no se pudo entrar como $USUARIO_DESPLIEGUE después de instalar"; exit 1; fi
subir_infra

if [ -z "$API_HOST" ]; then
  API_HOST="$(ssh servidor "grep -m1 '^API_HOST=' /opt/misan/$ENTORNO/.env 2>/dev/null | cut -d= -f2- | tr -d \"'\\\"\"" || true)"
fi
if [ -z "$API_HOST" ]; then
  maquina="$(awk '$1 == "HostName" {print $2; exit}' ~/.ssh/config)"
  if [[ "$maquina" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then API_HOST="${maquina//./-}.sslip.io"; else API_HOST="$maquina"; fi
fi
[[ "$API_HOST" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || { echo "::error::No pude deducir el nombre de la API"; exit 1; }

BANDERAS=""
[ "${DE_PRUEBA:-0}" = 1 ] && BANDERAS="--de-prueba"
# La app servida desde el propio servidor (opcional; sin estos datos el entorno queda como estaba).
#   APP_HOST_PEDIDO  nombre de la app (misan.do). «auto» = app.<nombre de la API>, para probar sin dominio.
#   APP_ALIAS_PEDIDO nombres que redirigen a la app (www.misan.do), separados por coma.
#   CORS_EXTRA       otros orígenes que pueden usar la API además de la app (https://…[,https://…]).
nombre_ok() { [[ "$1" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]]; }
APP_HOST_PEDIDO="${APP_HOST_PEDIDO:-}"; APP_ALIAS_PEDIDO="${APP_ALIAS_PEDIDO:-}"; CORS_EXTRA="${CORS_EXTRA:-}"
[ "$APP_HOST_PEDIDO" = "auto" ] && APP_HOST_PEDIDO="app.$API_HOST"
APP_PREFIJO=""
if [ -n "$APP_HOST_PEDIDO" ]; then
  nombre_ok "$APP_HOST_PEDIDO" || { echo "::error::app_host no válido"; exit 1; }
  APP_PREFIJO="APP_HOST='$APP_HOST_PEDIDO' "
fi
if [ -n "$APP_ALIAS_PEDIDO" ]; then
  for a in ${APP_ALIAS_PEDIDO//,/ }; do nombre_ok "$a" || { echo "::error::app_alias no válido"; exit 1; }; done
  APP_PREFIJO="${APP_PREFIJO}APP_ALIAS='$APP_ALIAS_PEDIDO' "
fi
# La portada (misan.do): mientras no se publique una, el servidor manda a la app.
PORTADA_HOST_PEDIDO="${PORTADA_HOST_PEDIDO:-}"; PORTADA_ALIAS_PEDIDO="${PORTADA_ALIAS_PEDIDO:-}"
if [ -n "$PORTADA_HOST_PEDIDO" ]; then
  nombre_ok "$PORTADA_HOST_PEDIDO" || { echo "::error::portada_host no válido"; exit 1; }
  APP_PREFIJO="${APP_PREFIJO}PORTADA_HOST='$PORTADA_HOST_PEDIDO' "
fi
if [ -n "$PORTADA_ALIAS_PEDIDO" ]; then
  for a in ${PORTADA_ALIAS_PEDIDO//,/ }; do nombre_ok "$a" || { echo "::error::portada_alias no válido"; exit 1; }; done
  APP_PREFIJO="${APP_PREFIJO}PORTADA_ALIAS='$PORTADA_ALIAS_PEDIDO' "
fi
if [ -n "$CORS_EXTRA" ]; then
  [[ "$CORS_EXTRA" =~ ^https://[a-z0-9.-]+(,https://[a-z0-9.-]+)*$ ]] || { echo "::error::cors_extra no válido (https://nombre[,https://nombre])"; exit 1; }
  APP_PREFIJO="${APP_PREFIJO}CORS_ORIGINS='$CORS_EXTRA' "
fi
REMOTO="${APP_PREFIJO}AGE_PUBLICA='${AGE_PUBLICA:-}' bash ~/infra/crear_entorno.sh $ENTORNO $API_HOST $BANDERAS"
echo "::group::Crear o poner al día el entorno «$ENTORNO»"
# Lo que viaja por la entrada estándar (nunca por argumentos): el correo y, si se pide, las llaves de WhatsApp.
#   WA_PEDIDO: igual (nada) · llaves (solo guardar las que vengan) · real · simulado
ENTRADA=""; BANDERAS_STDIN=""
if [ -n "${SMTP_HOST:-}" ]; then
  ENTRADA="$(printf 'SMTP_HOST=%s\nSMTP_PORT=%s\nSMTP_USER=%s\nSMTP_PASS=%s\nSMTP_SENDER=%s' \
    "$SMTP_HOST" "${SMTP_PORT:-587}" "${SMTP_USER:-}" "${SMTP_PASS:-}" "${SMTP_SENDER:-}")"
  BANDERAS_STDIN="--smtp-stdin"
  correo="con correo real"
else
  correo="SIN correo todavía (faltan los secretos SMTP_*)"
fi
WA_PEDIDO="${WA_PEDIDO:-igual}"; whatsapp=""
if [ "$WA_PEDIDO" != igual ]; then
  [[ "$WA_PEDIDO" =~ ^(llaves|real|simulado)$ ]] || { echo "::error::whatsapp debe ser igual, llaves, real o simulado"; exit 1; }
  if [ "$WA_PEDIDO" = real ] && [ "$ENTORNO" != piloto ]; then echo "::error::WhatsApp en modo real solo se permite en el entorno piloto"; exit 1; fi
  # Formas esperadas (si una llave no encaja se avisa cuál, sin mostrar su valor).
  forma() { local nombre="$1" valor="$2" patron="$3"; [ -z "$valor" ] || [[ "$valor" =~ $patron ]] || { echo "::error::El secreto $nombre no tiene la forma esperada (revisa que se pegó completo y sin espacios)"; exit 1; }; }
  forma WA_TOKEN "${WA_TOKEN:-}" '^[A-Za-z0-9_-]{20,1000}$'
  forma WA_APP_SECRET "${WA_APP_SECRET:-}" '^[A-Za-z0-9]{16,128}$'
  forma WA_VERIFY_TOKEN "${WA_VERIFY_TOKEN:-}" '^[A-Za-z0-9_-]{16,128}$'
  forma WA_PHONE_ID "${WA_PHONE_ID:-}" '^[0-9]{5,25}$'
  forma WA_WABA_ID "${WA_WABA_ID:-}" '^[0-9]{5,25}$'
  lineas=""; puestas=""
  for k in WA_TOKEN WA_APP_SECRET WA_VERIFY_TOKEN WA_PHONE_ID WA_WABA_ID; do
    if [ -n "${!k:-}" ]; then lineas="${lineas}${k}=${!k}"$'\n'; puestas="$puestas $k"; fi
  done
  if [ "$WA_PEDIDO" = llaves ] && [ -z "$lineas" ]; then echo "::error::No hay ninguna llave de WhatsApp en los secretos del repositorio (WA_VERIFY_TOKEN, WA_APP_SECRET, WA_TOKEN, WA_PHONE_ID, WA_WABA_ID)"; exit 1; fi
  [ "$WA_PEDIDO" = llaves ] || lineas="${lineas}WA_MODO=${WA_PEDIDO}"$'\n'
  NL=$'\n'
  ENTRADA="${ENTRADA:+$ENTRADA$NL}${lineas%"$NL"}"
  BANDERAS_STDIN="$BANDERAS_STDIN --wa-stdin"
  whatsapp=" · WhatsApp: $WA_PEDIDO (llaves recibidas:${puestas:- ninguna})"
fi
if [ -n "$BANDERAS_STDIN" ]; then
  printf '%s\n' "$ENTRADA" | ssh servidor "$REMOTO $BANDERAS_STDIN"
else
  ssh servidor "$REMOTO" < /dev/null
fi
echo "::endgroup::"

ok=0
for intento in 1 2 3 4; do
  if ssh servidor "SALUD_SIN_PUBLICO=${SALUD_SIN_PUBLICO:-0} bash ~/infra/salud.sh $ENTORNO"; then ok=1; break; fi
  echo "salud: intento $intento sin pasar; espero 30 s (el certificado puede tardar)"
  sleep 30
done
if [ "$ok" = 1 ]; then
  echo "::notice::SERVIDOR entorno «$ENTORNO» sano en https://$API_HOST · $correo$whatsapp"
  app_host="$(ssh servidor "grep -m1 '^APP_HOST=' /opt/misan/$ENTORNO/.env 2>/dev/null | cut -d= -f2- | tr -d \"'\\\"\"" || true)"
  [ -z "$app_host" ] || echo "::notice::SERVIDOR la app de «$ENTORNO» se sirve en https://$app_host (se publica con «Servidor · publicar app»)"
else
  echo "::error::SERVIDOR: el entorno «$ENTORNO» no pasó la comprobación de salud"
  exit 1
fi

# Prueba real del correo (solo en el entorno de pruebas): se pide un código para el propio buzón que
# envía. Si el servidor de correo rechaza la cuenta o la contraseña, GoTrue responde con error al momento.
if [ -n "${SMTP_HOST:-}" ] && [ "${DE_PRUEBA:-0}" = 1 ] && [ -n "${SMTP_SENDER:-}" ]; then
  LLP="${RUNNER_TEMP:-/tmp}/llaves_correo"
  bash "$(dirname "$0")/servidor_llaves.sh" "$ENTORNO" app "$LLP" > /dev/null
  cuerpo="$(python3 -c 'import json,sys; print(json.dumps({"email": sys.argv[1], "create_user": True}))' "$SMTP_SENDER")"
  # Un nombre recién creado puede tardar en verse desde GitHub: si no hay conexión (000) se reintenta unos minutos.
  cod=000; fallo_red=""
  for intento in 1 2 3 4 5 6 7 8; do
    cod="$(curl -sS -o "$LLP/otp.json" -w '%{http_code}' --max-time 60 -X POST "$(cat "$LLP/url")/auth/v1/otp" \
      -H "apikey: $(cat "$LLP/anon")" -H 'Content-Type: application/json' -d "$cuerpo" 2> "$LLP/curl.err")" || true
    [ -n "$cod" ] || cod=000
    [ "$cod" != 000 ] && break
    fallo_red="$(head -n 1 "$LLP/curl.err" | cut -c1-140)"
    echo "correo: todavía no hay conexión desde aquí ($fallo_red); intento $intento, espero 30 s"
    sleep 30
  done
  if [ "$cod" = 200 ]; then
    echo "::notice::SERVIDOR correo real: el servidor de correo aceptó el envío de un código de prueba (al propio buzón de MiSan)"
  else
    motivo="$(python3 -c 'import json,sys
try:
    d=json.load(open(sys.argv[1])); print((d.get("error_code") or "")+" "+(d.get("msg") or d.get("message") or ""))
except Exception: print("sin detalle")' "$LLP/otp.json" | cut -c1-160)"
    rm -rf "$LLP"
    [ "$cod" != 000 ] || motivo="sin conexión desde GitHub: $fallo_red"
    echo "::error::SERVIDOR correo real: NO se pudo enviar el código de prueba (HTTP $cod · $motivo)"
    exit 1
  fi
  rm -rf "$LLP"
fi
