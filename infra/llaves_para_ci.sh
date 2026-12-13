#!/usr/bin/env bash
# Imprime SOLO lo que un flujo necesita, como CLAVE=valor por la salida estándar.
# Pensado para leerse por SSH desde un flujo que enmascara cada valor:
#
#   ssh <usuario>@<servidor> 'bash infra/llaves_para_ci.sh piloto --app'
#
#   llaves_para_ci.sh <entorno> [--app | --base | --pruebas] [--en-terminal]
#
#   --app      (por defecto) SUPABASE_URL y SUPABASE_ANON_KEY: lo que lleva la app; si el entorno
#              sirve la app (APP_HOST), también MISAN_APP_URL=https://APP_HOST (no es secreto).
#   --base     solo SUPABASE_DB_URL (postgresql://postgres:…@127.0.0.1:<puerto>/postgres,
#              se alcanza por túnel SSH): para migraciones; vale en un entorno real.
#   --pruebas  URL, llave anon, llave service y URL de Postgres (y MISAN_APP_URL si existe).
#              SE NIEGA si el entorno no tiene la marca ES_DE_PRUEBA: la llave service
#              no sale NUNCA de un entorno real.
#
# Este es el ÚNICO script que imprime secretos. Se niega a hacerlo si la salida es una
# terminal; --en-terminal lo fuerza bajo tu responsabilidad.
# Salida: 0 bien · 1 negado o error.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
shift || true
MODO="--app"
FORZAR=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --app|--base|--pruebas) MODO="$1" ;;
    --en-terminal) FORZAR=1 ;;
    *) fallar "opción desconocida: $1 (usa --app, --base o --pruebas)" ;;
  esac
  shift
done
carpeta_entorno "$ENTORNO"
ENVF="$DIR/.env"

if [[ "$MODO" == "--pruebas" && ! -f "$DIR/ES_DE_PRUEBA" ]]; then
  fallar "«$ENTORNO» NO es un entorno de prueba (no existe la marca ES_DE_PRUEBA): la llave service no sale de un entorno real. Para migraciones usa --base; para la app, --app."
fi

if [[ -t 1 && "$FORZAR" != "1" ]]; then
  fallar "la salida es una terminal y este script imprime secretos; léelo desde un flujo (sin terminal) o usa --en-terminal bajo tu responsabilidad"
fi

imprimir_url() { printf 'SUPABASE_URL=%s\n' "$(leer_env "$ENVF" SUPABASE_PUBLIC_URL)"; }
imprimir_anon() { printf 'SUPABASE_ANON_KEY=%s\n' "$(leer_env "$ENVF" ANON_KEY)"; }
imprimir_app_url() {
  local host
  host=$(leer_env "$ENVF" APP_HOST || true)
  if [[ -n "$host" ]]; then printf 'MISAN_APP_URL=https://%s\n' "$host"; fi
  return 0
}
imprimir_service() { printf 'SUPABASE_SERVICE_KEY=%s\n' "$(leer_env "$ENVF" SERVICE_ROLE_KEY)"; }
imprimir_db() {
  printf 'SUPABASE_DB_URL=postgresql://postgres:%s@127.0.0.1:%s/postgres\n' \
    "$(leer_env "$ENVF" POSTGRES_PASSWORD)" "$(leer_env "$ENVF" PUERTO_PG)"
}

case "$MODO" in
  --app) imprimir_url; imprimir_anon; imprimir_app_url ;;
  --base) imprimir_db ;;
  --pruebas) imprimir_url; imprimir_anon; imprimir_service; imprimir_db; imprimir_app_url ;;
esac
