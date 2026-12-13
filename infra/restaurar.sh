#!/usr/bin/env bash
# Prueba de restauración: abre una copia y la restaura en una base de prueba APARTE
# (restauracion_prueba, dentro del mismo Postgres), cuenta tablas y filas y las compara
# con el manifiesto. No toca la base real.
#
#   restaurar.sh <entorno> <carpeta-de-la-copia> [--llave <archivo-de-llave-privada-age>] [--conservar]
#
# Sin --llave usa la llave del servidor (<entorno>/age_servidor.key). Para una llave de afuera
# (la que NO vive en el servidor) hay que ponerla temporalmente en un archivo (de preferencia en
# /dev/shm, permisos 600) y borrarla después. Este script no la imprime.
# --conservar deja la base restauracion_prueba para revisarla; sin él se borra al final.
#
# Salida: 0 si todo coincide · 1 si algo falla o hay datos de menos.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
COPIA="${2:-}"
shift 2 || true
LLAVE=""
CONSERVAR=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --llave) LLAVE="${2:-}"; shift 2 ;;
    --conservar) CONSERVAR=1; shift ;;
    *) fallar "opción desconocida: $1" ;;
  esac
done
carpeta_entorno "$ENTORNO"
[[ -d "$COPIA" ]] || fallar "uso: restaurar.sh <entorno> <carpeta-de-la-copia> --llave <archivo>"
[[ -n "$LLAVE" ]] || LLAVE="$DIR/age_servidor.key"
[[ -f "$LLAVE" ]] || fallar "no hay llave privada de age: pasa --llave <archivo> (no existe $LLAVE)"
for cmd in age zstd tar; do command -v "$cmd" >/dev/null || fallar "falta «$cmd» (corre instalar.sh)"; done

PG_USUARIO="${PG_USUARIO_COPIA:-supabase_admin}"
BASE_PRUEBA="restauracion_prueba"
TMP=$(mktemp -d)
chmod 700 "$TMP"
trap 'rm -rf "$TMP"' EXIT

FALLAS=0
ok() { printf 'OK     %s\n' "$*"; }
aviso() { printf 'AVISO  %s\n' "$*"; }
falla() { printf 'FALLA  %s\n' "$*"; FALLAS=$((FALLAS + 1)); }

# 1) La copia está completa y no se dañó en el disco
if ( cd "$COPIA" && sha256sum --quiet -c SHA256SUMS ); then
  ok "sumas de comprobación de la copia"
else
  falla "las sumas de comprobación no coinciden"
  exit 1
fi

# 1b) La llave privada abre la copia (un volcado -Fc empieza por «PGDMP»)
# (el «| head -c 5» corta a propósito la lectura; el SIGPIPE de age se ignora con «|| true» y solo se mira el texto)
cabecera=$(age -d -i "$LLAVE" "$COPIA/base.dump.age" 2>/dev/null | head -c 5 || true)
if [[ "$cabecera" == "PGDMP" ]]; then
  ok "la llave privada abre la copia"
else
  falla "la llave privada no abre la copia (¿llave equivocada?)"
  exit 1
fi

# 2) Base de prueba nueva
psql_admin() { compose exec -T db psql -U "$PG_USUARIO" -h localhost -d "${BASE:-postgres}" -At "$@"; }
BASE=postgres psql_admin -c "drop database if exists ${BASE_PRUEBA} with (force)" >/dev/null
BASE=postgres psql_admin -c "create database ${BASE_PRUEBA}" >/dev/null
ok "base de prueba $BASE_PRUEBA creada"

# 3) Restaurar el volcado (los errores se cuentan; el texto completo queda en un archivo temporal)
if age -d -i "$LLAVE" "$COPIA/base.dump.age" \
   | compose exec -T db pg_restore -U "$PG_USUARIO" -h localhost -d "$BASE_PRUEBA" --no-owner 2> "$TMP/restore.err"; then
  ok "pg_restore terminó sin errores"
else
  n=$(grep -c '^pg_restore: error' "$TMP/restore.err" || true)
  aviso "pg_restore terminó con $n error(es); suele ser normal con extensiones propias de Supabase (por ejemplo pg_cron); se revisa con los conteos"
  # (solo informativo; un SIGPIPE por el «head» no cambia ninguna decisión: va con «|| true»)
  grep '^pg_restore: error' "$TMP/restore.err" | cut -c1-200 | sort | uniq -c | sort -rn | head -n 8 || true
fi

# 4) Contar tablas y filas en la base restaurada y comparar con el manifiesto
CONSULTA_CONTEOS="select table_schema || '.' || table_name || '|' || (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name), false, true, '')))[1]::text
  from information_schema.tables
  where table_schema in ('public', 'auth', 'storage') and table_type = 'BASE TABLE' order by 1;"
BASE="$BASE_PRUEBA" psql_admin -c "$CONSULTA_CONTEOS" > "$TMP/restaurado.txt"

grep '^tabla=' "$COPIA/manifiesto.txt" | sed 's/^tabla=//' > "$TMP/manifiesto.txt"
declare -A esperado restaurado
while IFS='|' read -r t n; do esperado["$t"]="$n"; done < "$TMP/manifiesto.txt"
while IFS='|' read -r t n; do restaurado["$t"]="$n"; done < "$TMP/restaurado.txt"

total_esp=0
total_res=0
for t in "${!esperado[@]}"; do
  total_esp=$((total_esp + esperado[$t]))
  if [[ -z "${restaurado[$t]:-}" ]]; then
    falla "tabla que falta en la restauración: $t (${esperado[$t]} filas en la copia)"
    continue
  fi
  total_res=$((total_res + restaurado[$t]))
  if (( restaurado[$t] < esperado[$t] )); then
    falla "tabla $t: ${restaurado[$t]} filas restauradas, la copia tenía ${esperado[$t]}"
  elif (( restaurado[$t] > esperado[$t] )); then
    aviso "tabla $t: ${restaurado[$t]} filas, el manifiesto decía ${esperado[$t]} (actividad entre el conteo y el volcado)"
  fi
done
for t in "${!restaurado[@]}"; do
  [[ -n "${esperado[$t]:-}" ]] || aviso "tabla de más en la restauración: $t"
done
ok "tablas: ${#restaurado[@]} restauradas, ${#esperado[@]} en el manifiesto; filas: $total_res restauradas, $total_esp esperadas"

# 5) Almacén: cuántos archivos trae
esperados_arch=$(grep '^archivos_almacen=' "$COPIA/manifiesto.txt" | cut -d= -f2)
reales_arch=$(age -d -i "$LLAVE" "$COPIA/almacen.tar.zst.age" | zstd -dc | tar -tf - | grep -vc '/$' || true)
if [[ "$reales_arch" == "$esperados_arch" ]]; then
  ok "almacén: $reales_arch archivos (igual al manifiesto)"
elif (( reales_arch < esperados_arch )); then
  falla "almacén: $reales_arch archivos, el manifiesto decía $esperados_arch"
else
  aviso "almacén: $reales_arch archivos, el manifiesto decía $esperados_arch (subidas entre medias)"
fi

# 6) Limpieza
if (( CONSERVAR == 1 )); then
  aviso "la base $BASE_PRUEBA se dejó para revisarla (bórrala luego: drop database $BASE_PRUEBA)"
else
  BASE=postgres psql_admin -c "drop database if exists ${BASE_PRUEBA} with (force)" >/dev/null
  ok "base de prueba borrada"
fi

echo
if (( FALLAS > 0 )); then
  echo "RESULTADO: la restauración NO está verificada ($FALLAS falla(s))"
  exit 1
fi
echo "RESULTADO: restauración verificada"
