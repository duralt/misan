#!/usr/bin/env bash
# Imprime SOLO lo que un flujo necesita para probar contra un entorno, como CLAVE=valor
# por la salida estándar. Pensado para leerse por SSH desde un flujo que enmascara cada valor:
#
#   ssh <usuario>@<servidor> 'bash infra/llaves_para_ci.sh piloto'
#
#   SUPABASE_URL              https://<API_HOST>
#   SUPABASE_ANON_KEY         llave anon (la que lleva la app)
#   SUPABASE_SERVICE_KEY      llave service_role (SOLO para pruebas y robots; nunca en la app)
#   SUPABASE_DB_URL           postgresql://postgres:...@127.0.0.1:<puerto>/postgres (solo se alcanza por túnel SSH)
#
# Este es el ÚNICO script que imprime secretos. Se niega a hacerlo si la salida es una
# terminal (para que nadie los deje en pantalla por descuido); --en-terminal lo fuerza.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
FORZAR="${2:-}"
carpeta_entorno "$ENTORNO"
ENVF="$DIR/.env"

if [[ -t 1 && "$FORZAR" != "--en-terminal" ]]; then
  fallar "la salida es una terminal y este script imprime secretos; léelo desde un flujo (sin terminal) o usa --en-terminal bajo tu responsabilidad"
fi

printf 'SUPABASE_URL=%s\n' "$(leer_env "$ENVF" SUPABASE_PUBLIC_URL)"
printf 'SUPABASE_ANON_KEY=%s\n' "$(leer_env "$ENVF" ANON_KEY)"
printf 'SUPABASE_SERVICE_KEY=%s\n' "$(leer_env "$ENVF" SERVICE_ROLE_KEY)"
printf 'SUPABASE_DB_URL=postgresql://postgres:%s@127.0.0.1:%s/postgres\n' \
  "$(leer_env "$ENVF" POSTGRES_PASSWORD)" "$(leer_env "$ENVF" PUERTO_PG)"
