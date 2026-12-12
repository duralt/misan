#!/usr/bin/env bash
# Lo que corre la tarea diaria (crontab): copia.sh con registro acotado.
#   copia_nocturna.sh <entorno>
# El registro es <entorno>/copia.log; cuando pasa de 1 MB se guarda como copia.log.1
# (solo una generación), así que nunca ocupa más de unos 2 MB. No imprime secretos.

set -uo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

carpeta_entorno "${1:-}"
LOG="$DIR/copia.log"

if [[ -f "$LOG" ]] && (( $(stat -c %s "$LOG") > 1048576 )); then
  mv -f "$LOG" "$LOG.1"
fi

{
  echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) inicio de la copia de $1"
  bash "$AQUI/copia.sh" "$1"
  rc=$?
  echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) fin (código $rc)"
  exit "$rc"
} >> "$LOG" 2>&1
