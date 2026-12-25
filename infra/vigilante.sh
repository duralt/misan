#!/usr/bin/env bash
# Vigilante dentro del servidor: comprobaciones baratas cada 5 minutos y aviso por correo.
#
#   vigilante.sh correr <entorno>         una pasada (lo que corre el crontab)
#   vigilante.sh poner-correo <entorno>   lee la dirección de alerta de la ENTRADA ESTÁNDAR y la guarda (600)
#   vigilante.sh estado <entorno>         destinatario sí/no, último resultado y desde cuándo
#   vigilante.sh probar <entorno>         manda un correo de prueba
#
# No repite salud.sh: solo app y API por Caddy, contenedores esenciales, «select 1», disco, memoria y la última copia.
# Avisa al pasar de bien a mal tras 2 fallos seguidos, recuerda cada 6 h mientras siga mal y manda un «ya volvió».
# Nunca imprime la dirección de alerta, llaves ni claves. El correo usa el SMTP del .env del entorno.
# Si el servidor entero se cae, este vigilante no puede avisar (para eso queda la comprobación desde GitHub).
#
# Ganchos para pruebas: MISAN_RAIZ, MISAN_COPIAS, VIGILANTE_MEMINFO, VIGILANTE_AHORA (segundos),
# VIGILANTE_SIN_VERIFICAR=1 (acepta el certificado interno de Caddy en el ensayo).

set -uo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

USO="uso: vigilante.sh correr|poner-correo|estado|probar <entorno>"
ORDEN="${1:-}"
ENTORNO="${2:-}"
[[ "$ORDEN" =~ ^(correr|poner-correo|estado|probar)$ ]] || fallar "$USO"
carpeta_entorno "$ENTORNO"
ENVF="$DIR/.env"
DEST="$DIR/alerta_correo.txt"
ESTADO="$DIR/vigilante_estado"
AHORA="${VIGILANTE_AHORA:-$(date +%s)}"
RECORDAR=$((6 * 3600 - 120))   # 6 h con margen: el crontab no cae en el segundo exacto

leer_estado() { leer_env "$ESTADO" "$1" 2>/dev/null || true; }
fecha_utc() { date -u -d "@$1" '+%Y-%m-%d %H:%M UTC'; }
enviar() { # asunto texto -> 0 si el servidor de correo lo aceptó (si no, imprime «CAUSA: …» sin datos)
  timeout 40 python3 -I "$AQUI/lib/vigilante_correo.py" "$ENVF" "$DEST" "$1" "$2"
}

# ---------------------------------------------------------------- poner-correo
if [[ "$ORDEN" == "poner-correo" ]]; then
  correo=""
  IFS= read -r correo || true
  correo="${correo//$'\r'/}"
  correo="${correo#"${correo%%[![:space:]]*}"}"; correo="${correo%"${correo##*[![:space:]]}"}"
  patron='^[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$'
  [[ ${#correo} -le 254 && "$correo" =~ $patron ]] || fallar "por la entrada estándar no llegó una dirección de correo válida (no se guardó nada)"
  tmp=$(umask 077; mktemp "$DEST.XXXXXX") || fallar "no se pudo escribir en la carpeta del entorno"
  printf '%s\n' "$correo" > "$tmp"
  chmod 600 "$tmp"
  if [[ "$(id -u)" == "0" ]]; then chown --reference="$DIR" "$tmp"; fi
  mv "$tmp" "$DEST" || fallar "no se pudo guardar el destinatario"
  echo "Destinatario de las alertas de «$ENTORNO» guardado."
  exit 0
fi

# ---------------------------------------------------------------- estado
if [[ "$ORDEN" == "estado" ]]; then
  if [[ -s "$DEST" ]]; then echo "destinatario: sí"; else echo "destinatario: no"; fi
  cron_actual=$(crontab -l 2>/dev/null || true)
  if grep -qE "# misan-vigilante:${ENTORNO}\$" <<< "$cron_actual"; then echo "tarea cada 5 min: instalada"
  else echo "tarea cada 5 min: no instalada"; fi
  ultima=$(leer_estado ULTIMA)
  if [[ -z "$ultima" ]]; then echo "último resultado: todavía no ha corrido"; exit 0; fi
  resultado=$(leer_estado RESULTADO); detalle=$(leer_estado DETALLE)
  echo "último resultado: $resultado${detalle:+ (falla: $detalle)}"
  echo "desde: $(fecha_utc "$(leer_estado DESDE)")"
  echo "última corrida: hace $(( (AHORA - ultima) / 60 )) min"
  exit 0
fi

# ---------------------------------------------------------------- probar
if [[ "$ORDEN" == "probar" ]]; then
  [[ -s "$DEST" ]] || fallar "no hay destinatario (usa: vigilante.sh poner-correo $ENTORNO)"
  enviar "MiSan ($ENTORNO): correo de prueba" "Prueba del vigilante del servidor. Si lees esto, las alertas llegan." \
    || fallar "no se pudo enviar el correo de prueba"
  echo "Correo de prueba enviado."
  exit 0
fi

# ---------------------------------------------------------------- correr
exec 9> "$DIR/.vigilante.candado"
flock -w 25 9 || exit 0

LOG="$DIR/vigilante.log"
if [[ -f "$LOG" ]] && (( $(stat -c %s "$LOG") > 1048576 )); then mv -f "$LOG" "$LOG.1"; fi

FALLOS=()

# 1) App y API por su nombre público, pasando por Caddy en esta máquina (sin depender del DNS)
CURL=(curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5)
[[ "${VIGILANTE_SIN_VERIFICAR:-0}" != "1" ]] || CURL+=(-k)
APP_HOST_V=$(leer_env "$ENVF" APP_HOST || true)
if [[ -n "$APP_HOST_V" && -f "$RAIZ_MISAN/web/$ENTORNO/app/actual/index.html" ]]; then
  c=$("${CURL[@]}" --resolve "${APP_HOST_V}:443:127.0.0.1" "https://${APP_HOST_V}/ahora.json" 2>/dev/null || true)
  [[ "$c" == "200" ]] || FALLOS+=("la app")
fi
API_HOST_V=$(leer_env "$ENVF" API_HOST || true)
ANON=$(leer_env "$ENVF" ANON_KEY || true)
c=$(printf 'header = "apikey: %s"\n' "$ANON" \
  | "${CURL[@]}" --config - --resolve "${API_HOST_V}:443:127.0.0.1" "https://${API_HOST_V}/auth/v1/health" 2>/dev/null || true)
[[ "$c" == "200" ]] || FALLOS+=("la API")

# 2) Contenedores esenciales (una sola llamada a Docker) y 3) una consulta trivial
PROYECTO=$(leer_env "$ENVF" COMPOSE_PROJECT_NAME || true)
if lista=$(timeout 4 docker ps -a --filter "label=com.docker.compose.project=${PROYECTO}" \
    --format '{{.Label "com.docker.compose.service"}}|{{.State}}|{{.ID}}|{{.Status}}' 2>/dev/null); then
  cid_db=""
  for s in db auth rest storage kong plantillas; do
    estado=""; cid=""; texto=""
    IFS='|' read -r _ estado cid texto <<< "$(grep -m1 "^${s}|" <<< "$lista" || true)"
    if [[ "$estado" != "running" || "$texto" == *"(unhealthy)"* || "$texto" == *"(health: starting)"* ]]; then
      FALLOS+=("el contenedor $s")
    elif [[ "$s" == "db" ]]; then cid_db="$cid"; fi
  done
  if [[ -n "$cid_db" ]]; then
    uno=$(timeout 4 docker exec "$cid_db" psql -U postgres -h localhost -d postgres -Atc 'select 1' 2>/dev/null || true)
    [[ "${uno//[[:space:]]/}" == "1" ]] || FALLOS+=("la base de datos")
  fi
else
  FALLOS+=("Docker")
fi

# 4) Disco y memoria
peor=0
for ruta in "$DIR" /var/lib/docker; do
  [[ -e "$ruta" ]] || continue
  u=$(df --output=pcent "$ruta" 2>/dev/null | tail -1 | tr -dc '0-9')
  if [[ -n "$u" ]] && (( u > peor )); then peor=$u; fi
done
(( peor < 90 )) || FALLOS+=("el disco (${peor} %)")
libre_mb=$(awk '/^MemAvailable:/ {printf "%d", $2/1024}' "${VIGILANTE_MEMINFO:-/proc/meminfo}" 2>/dev/null || true)
if [[ -n "$libre_mb" ]] && (( libre_mb < 300 )); then FALLOS+=("la memoria (quedan ${libre_mb} MB)"); fi

# 5) Copia nocturna: la más nueva con 30 h como mucho (sin ninguna, se cuenta desde que hay llave)
if [[ -s "$DIR/age_publica.txt" ]]; then
  ultima_copia=$(find "${RAIZ_COPIAS}/${ENTORNO}" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended \
    -regex '.*/[0-9]{8}-[0-9]{6}Z' 2>/dev/null | sort | tail -n 1)
  if [[ -n "$ultima_copia" ]]; then
    n=$(basename "$ultima_copia")
    ep=$(date -u -d "${n:0:4}-${n:4:2}-${n:6:2} ${n:9:2}:${n:11:2}:${n:13:2}" +%s 2>/dev/null || echo 0)
  else
    ep=$(stat -c %Y "$DIR/age_publica.txt")
  fi
  (( AHORA - ep <= 30 * 3600 )) || FALLOS+=("la copia nocturna (más de 30 h)")
fi

# ---------------------------------------------------------------- estado y avisos
ANTES=$(leer_estado RESULTADO)
DESDE=$(leer_estado DESDE)
SEGUIDOS=$(leer_estado SEGUIDOS); [[ "$SEGUIDOS" =~ ^[0-9]+$ ]] || SEGUIDOS=0
AVISADO=$(leer_estado AVISADO); [[ "$AVISADO" == "1" ]] || AVISADO=0
AVISO_EN=$(leer_estado AVISO_EN); [[ "$AVISO_EN" =~ ^[0-9]+$ ]] || AVISO_EN=0

if (( ${#FALLOS[@]} > 0 )); then
  RESULTADO=mal
  DETALLE=$(printf '%s, ' "${FALLOS[@]}"); DETALLE="${DETALLE%, }"
  SEGUIDOS=$((SEGUIDOS + 1))
else
  RESULTADO=bien
  DETALLE=""
  SEGUIDOS=0
fi
if [[ "$RESULTADO" != "$ANTES" || ! "$DESDE" =~ ^[0-9]+$ ]]; then
  DESDE=$AHORA
  echo "$(fecha_utc "$AHORA") $RESULTADO${DETALLE:+: $DETALLE}"
fi

# Sin destinatario no se marca nada como avisado: al ponerlo, si sigue mal, sale el aviso.
if [[ -s "$DEST" ]]; then
  if [[ "$RESULTADO" == "mal" ]]; then
    asunto=""
    if (( AVISADO == 0 && SEGUIDOS >= 2 )); then asunto="MiSan ($ENTORNO): algo falla"
    elif (( AVISADO == 1 && AHORA - AVISO_EN >= RECORDAR )); then asunto="MiSan ($ENTORNO): sigue fallando"; fi
    if [[ -n "$asunto" ]]; then
      if enviar "$asunto: $DETALLE" "Falla: $DETALLE.
Desde: $(fecha_utc "$DESDE").
Se recordará cada 6 h mientras siga así."; then
        AVISADO=1; AVISO_EN=$AHORA
        echo "$(fecha_utc "$AHORA") aviso enviado"
      fi
    fi
  elif (( AVISADO == 1 )); then
    if enviar "MiSan ($ENTORNO): ya volvió" "Todas las comprobaciones pasan otra vez desde $(fecha_utc "$DESDE")."; then
      AVISADO=0; AVISO_EN=0
      echo "$(fecha_utc "$AHORA") aviso de recuperación enviado"
    fi
  fi
fi

tmp="$ESTADO.nuevo"
printf 'ULTIMA=%s\nRESULTADO=%s\nDETALLE=%s\nDESDE=%s\nSEGUIDOS=%s\nAVISADO=%s\nAVISO_EN=%s\n' \
  "$AHORA" "$RESULTADO" "$DETALLE" "$DESDE" "$SEGUIDOS" "$AVISADO" "$AVISO_EN" > "$tmp" && mv "$tmp" "$ESTADO"
exit 0
