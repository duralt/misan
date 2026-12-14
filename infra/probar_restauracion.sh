#!/usr/bin/env bash
# Prueba de restauración NO destructiva, válida para cualquier entorno (también el real).
#
#   probar_restauracion.sh <entorno>
#
# 1) usa la llave age del servidor (o, si el entorno no la tiene, crea una temporal en una carpeta 700);
# 2) hace una copia con copia.sh en una carpeta TEMPORAL de copias (no toca las 7 de verdad
#    y no sube nada fuera del servidor);
# 3) la restaura con restaurar.sh en la base de prueba aparte (restauracion_prueba) y compara
#    tablas y filas con el manifiesto;
# 4) borra todo lo temporal.
# Sale con 1 si algo no coincide. No imprime secretos.

set -uo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

carpeta_entorno "${1:-}"
for cmd in age age-keygen zstd; do command -v "$cmd" >/dev/null || fallar "falta «$cmd» (corre instalar.sh)"; done

TMP=$(mktemp -d)
chmod 700 "$TMP"
trap 'rm -rf "$TMP"' EXIT

FALLAS=0
ok() { printf 'OK     %s\n' "$*"; }
falla() { printf 'FALLA  %s\n' "$*"; FALLAS=$((FALLAS + 1)); }

# Con llave del servidor: la copia se cifra para TODOS los destinatarios reales (age_publica.txt)
# y se abre con la llave del servidor, igual que la copia nocturna. Sin ella (entornos viejos):
# llave temporal en una carpeta 700 que se borra al final.
ARGS_COPIA=()
if [[ -f "$DIR/age_servidor.key" ]]; then
  LLAVE_PRUEBA="$DIR/age_servidor.key"
  ok "se usa la llave age del servidor (la misma de la copia nocturna)"
else
  age-keygen -o "$TMP/llave.txt" >/dev/null 2>&1 || fallar "no se pudo crear la llave temporal"
  LLAVE_PRUEBA="$TMP/llave.txt"
  ARGS_COPIA=(--para "$(age-keygen -y "$TMP/llave.txt")")
fi

export MISAN_COPIAS="$TMP/copias"
export COPIA_SIN_RCLONE=1
sal=$(bash "$AQUI/copia.sh" "$1" "${ARGS_COPIA[@]}" 2>&1); rc=$?
printf '%s\n' "$sal" | sed 's/^/  copia: /'
if (( rc != 0 )); then
  falla "copia.sh salió con $rc"
  echo "RESULTADO: la prueba de restauración NO pasó"
  exit 1
fi
ok "copia cifrada hecha en una carpeta temporal"

DIR_COPIA=$(find "$TMP/copias/$1" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | tail -n 1)
[[ -n "$DIR_COPIA" ]] || { falla "no apareció la carpeta de la copia"; echo "RESULTADO: la prueba de restauración NO pasó"; exit 1; }
if grep -q PGDMP "$DIR_COPIA/base.dump.age" 2>/dev/null; then falla "la copia contiene un volcado SIN cifrar"; else ok "la copia no contiene el volcado en claro"; fi

sal=$(bash "$AQUI/restaurar.sh" "$1" "$DIR_COPIA" --llave "$LLAVE_PRUEBA" 2>&1); rc=$?
printf '%s\n' "$sal" | sed 's/^/  restaurar: /'
if (( rc == 0 )) && grep -q 'restauración verificada' <<< "$sal"; then
  ok "restaurar.sh verificó la restauración (tablas y filas)"
else
  falla "restaurar.sh no verificó la restauración (salida $rc)"
fi
lin=$(grep -E -m1 'tablas: [0-9]+ restauradas' <<< "$sal" || true)
if [[ "$lin" =~ tablas:\ ([0-9]+)\ restauradas,\ ([0-9]+)\ en\ el\ manifiesto ]] \
   && [[ "${BASH_REMATCH[1]}" == "${BASH_REMATCH[2]}" && "${BASH_REMATCH[1]}" -gt 0 ]]; then
  ok "tablas restauradas = tablas del manifiesto (${BASH_REMATCH[1]})"
else
  falla "las tablas restauradas no coinciden con el manifiesto (o no se encontró la línea)"
fi

echo
if (( FALLAS > 0 )); then
  echo "RESULTADO: la prueba de restauración NO pasó ($FALLAS falla(s))"
  exit 1
fi
echo "RESULTADO: la prueba de restauración pasó"
