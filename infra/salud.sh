#!/usr/bin/env bash
# Comprueba que un entorno está sano. Sale con 0 si todo está bien y con 1 si algo falla.
#
#   salud.sh <entorno>
#
# Revisa: contenedores arriba y sanos, auth (/auth/v1/health), rest (/rest/v1/),
# storage (/storage/v1/status), HTTPS público, disco y memoria.
# No imprime secretos: las llaves se leen del .env y viajan a curl por la entrada estándar.
# SALUD_SIN_PUBLICO=1 salta la prueba por HTTPS público (por ejemplo, antes de tener el certificado).

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

carpeta_entorno "${1:-}"
ENVF="$DIR/.env"

FALLAS=0
ok() { printf 'OK     %s\n' "$*"; }
aviso() { printf 'AVISO  %s\n' "$*"; }
falla() { printf 'FALLA  %s\n' "$*"; FALLAS=$((FALLAS + 1)); }
# esperar CODIGO_ESPERADO CODIGO_REAL «qué se probó»
esperar() { if [[ "$2" == "$1" ]]; then ok "$3 -> $2"; else falla "$3 -> $2 (se esperaba $1)"; fi; }

# 1) Contenedores
for servicio in db auth rest storage kong meta studio caddy; do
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

echo
if (( FALLAS > 0 )); then
  echo "RESULTADO: $FALLAS comprobación(es) fallaron"
  exit 1
fi
echo "RESULTADO: todo bien"
