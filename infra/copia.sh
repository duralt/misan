#!/usr/bin/env bash
# Copia de seguridad CIFRADA de un entorno: base de datos + archivos del almacén.
#
#   copia.sh <entorno> [--para age1...]...
#   copia.sh <entorno> --solo-subir     no hace copia: sube la local más nueva (lo usa copias_fuera.sh probar)
#
# Cifra con «age» usando solo llaves PÚBLICAS. La llave privada NO vive en el servidor:
# sin ella, las copias no se pueden abrir. Las llaves públicas se toman de, en orden:
#   1) las opciones --para (se puede repetir),  2) la variable AGE_PUBLICA (separadas por espacios),
#   3) el archivo <entorno>/age_publica.txt (una por línea; es público, puede vivir en el servidor).
#      crear_entorno.sh lo llena con la llave DEL SERVIDOR (age_servidor.key) más las de AGE_PUBLICA,
#      así que la copia nocturna (sin opciones) se cifra para todas a la vez.
# Si no hay ninguna, NO se hace copia (nunca se guarda nada sin cifrar).
#
# Resultado: /var/copias/misan/<entorno>/AAAAMMDD-HHMMSSZ/
#   base.dump.age          pg_dump en formato a medida (-Fc, ya comprimido), cifrado
#   almacen.tar.zst.age    archivos del almacén (tar + zstd), cifrado
#   manifiesto.txt         fecha, imágenes, tablas y filas, tamaños (sin datos de personas ni secretos)
#   SHA256SUMS             sumas de comprobación de los tres
# Se conservan las 7 copias locales más nuevas.
#
# Copia fuera del servidor (opcional): si hay destino de rclone, se sube la carpeta.
# El destino viene de COPIA_RCLONE_DESTINO o del archivo <entorno>/rclone_destino.txt
# (una línea, por ejemplo «mi-remoto:copias»). La configuración de rclone (sus llaves)
# vive en ~/.config/rclone/rclone.conf de quien corre este script, nunca en el repo.
#
# Cuando la subida termina bien queda la fecha en <entorno>/subida_fuera.txt (salud.sh la mira).
#
# La subida solo escribe y lista (rclone «copy» nunca borra): basta una llave sin permiso de borrado.
#
# COPIA_SIN_RCLONE=1 desactiva la subida (lo usa probar_restauracion.sh).
#
# Salida: 0 todo bien · 1 falló la copia local · 2 la local quedó bien pero falló la subida.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
shift || true
carpeta_entorno "$ENTORNO"

SOLO_SUBIR=0
DESTINATARIOS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --para) [[ -n "${2:-}" ]] || fallar "--para necesita una llave pública"; DESTINATARIOS+=("$2"); shift 2 ;;
    --solo-subir) SOLO_SUBIR=1; shift ;;
    *) fallar "opción desconocida: $1" ;;
  esac
done
if [[ ${#DESTINATARIOS[@]} -eq 0 && -n "${AGE_PUBLICA:-}" ]]; then
  read -r -a DESTINATARIOS <<< "$AGE_PUBLICA"
fi
if [[ ${#DESTINATARIOS[@]} -eq 0 && -f "$DIR/age_publica.txt" ]]; then
  while IFS= read -r l; do
    l="${l%%#*}"; l="${l//[[:space:]]/}"
    [[ -n "$l" ]] && DESTINATARIOS+=("$l")
  done < "$DIR/age_publica.txt"
fi
[[ $SOLO_SUBIR == 1 || ${#DESTINATARIOS[@]} -gt 0 ]] || fallar "no hay llave pública de age (--para, AGE_PUBLICA o $DIR/age_publica.txt): no se hace copia sin cifrar"
(( SOLO_SUBIR == 0 )) || DESTINATARIOS=()   # subir no cifra nada
ARGS_AGE=()
for r in "${DESTINATARIOS[@]}"; do
  [[ "$r" =~ ^age1[a-z0-9]{50,}$ ]] || fallar "no parece una llave pública de age (debe empezar por age1): «${r:0:12}…»"
  ARGS_AGE+=(-r "$r")
done
for cmd in age zstd flock; do command -v "$cmd" >/dev/null || fallar "falta «$cmd» (corre instalar.sh)"; done

PG_USUARIO="${PG_USUARIO_COPIA:-supabase_admin}"   # por comprobar en el servidor
DESTINO_BASE="${RAIZ_COPIAS}/${ENTORNO}"
install -d -m 700 "$RAIZ_COPIAS" "$DESTINO_BASE" 2>/dev/null || mkdir -p "$DESTINO_BASE"

exec 9> "$DESTINO_BASE/.candado"
flock -n 9 || fallar "ya hay otra copia corriendo para $ENTORNO"

# 6) Copia fuera del servidor (opcional). Sube $FINAL; sale con 2 si hay destino y la subida falla.
subir_fuera() {
  local destino="${COPIA_RCLONE_DESTINO:-}" errores
  if [[ "${COPIA_SIN_RCLONE:-0}" == "1" ]]; then
    echo "AVISO: COPIA_SIN_RCLONE=1; no se sube nada fuera del servidor."
    return 0
  fi
  if [[ -z "$destino" && -f "$DIR/rclone_destino.txt" ]]; then
    destino=$(head -n1 "$DIR/rclone_destino.txt" | tr -d '[:space:]')
  fi
  if [[ -z "$destino" ]]; then
    echo "AVISO: sin destino de rclone; la copia solo está en este servidor."
    return 0
  fi
  command -v rclone >/dev/null || { echo "ERROR: hay destino de rclone pero rclone no está instalado." >&2; exit 2; }
  errores=$(mktemp)
  # La barra final evita que rclone pregunte si el destino es un archivo (pediría permiso de lectura en S3).
  if rclone copy "$FINAL" "${destino%/}/${ENTORNO}/${SELLO}/" --checksum >/dev/null 2>"$errores"; then
    rm -f "$errores"
    date -u +%Y-%m-%dT%H:%M:%SZ > "$DIR/subida_fuera.txt"   # marca para salud.sh
    echo "Copia subida fuera del servidor: ${destino%/}/${ENTORNO}/${SELLO}"
  else
    echo "ERROR: la copia local quedó bien pero falló la subida con rclone." >&2
    echo "CAUSA: $(causa_rclone "$errores")" >&2
    rm -f "$errores"
    exit 2
  fi
}

if (( SOLO_SUBIR == 1 )); then
  FINAL=$(find "$DESTINO_BASE" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | tail -n 1)
  [[ -n "$FINAL" ]] || fallar "no hay ninguna copia local que subir"
  SELLO=$(basename "$FINAL")
  ( cd "$FINAL" && sha256sum --quiet -c SHA256SUMS ) || fallar "la copia $SELLO está dañada en el disco: no se sube"
  subir_fuera
  exit 0
fi

libre_mb=$(df --output=avail -BM "$DESTINO_BASE" | tail -1 | tr -dc '0-9')
(( libre_mb >= 1024 )) || fallar "menos de 1 GB libre en $DESTINO_BASE (${libre_mb} MB)"

SELLO=$(date -u +%Y%m%d-%H%M%SZ)
PARCIAL="$DESTINO_BASE/.parcial-$SELLO"
FINAL="$DESTINO_BASE/$SELLO"
mkdir -m 700 "$PARCIAL"
limpiar() { rm -rf "$PARCIAL"; }
trap limpiar EXIT

psql_db() { compose exec -T db psql -U "$PG_USUARIO" -h localhost -d postgres -At "$@"; }

# 1) Tablas y filas ANTES de volcar (para que la restauración se pueda comparar)
CONSULTA_CONTEOS="select table_schema || '.' || table_name || '|' || (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name), false, true, '')))[1]::text
  from information_schema.tables
  where table_schema in ('public', 'auth', 'storage') and table_type = 'BASE TABLE' order by 1;"
psql_db -c "$CONSULTA_CONTEOS" > "$PARCIAL/conteos.txt"
[[ -s "$PARCIAL/conteos.txt" ]] || fallar "no se pudieron contar las tablas (¿usuario $PG_USUARIO sin acceso?)"
ARCHIVOS_ALMACEN=$(compose exec -T storage sh -c 'find /var/lib/storage -type f | wc -l' | tr -dc '0-9')
MIGRACIONES=$(psql_db -c "select count(*) || ' (última ' || coalesce(max(version), '-') || ')' from supabase_migrations.schema_migrations" 2>/dev/null || echo "no hay tabla de migraciones todavía")

# 2) Base de datos: pg_dump -Fc cifrado, sin pasar por un archivo sin cifrar
compose exec -T db pg_dump -U "$PG_USUARIO" -h localhost -d postgres -Fc \
  | age "${ARGS_AGE[@]}" -o "$PARCIAL/base.dump.age"

# 3) Archivos del almacén: tar + zstd cifrado
compose exec -T storage tar -C /var/lib/storage -cf - . \
  | zstd -q -T2 -3 \
  | age "${ARGS_AGE[@]}" -o "$PARCIAL/almacen.tar.zst.age"

# 4) Manifiesto (texto plano, sin secretos ni datos de personas)
{
  echo "entorno=$ENTORNO"
  echo "fecha_utc=$SELLO"
  echo "migraciones=$MIGRACIONES"
  echo "archivos_almacen=$ARCHIVOS_ALMACEN"
  echo "usuario_pg=$PG_USUARIO"
  echo "base_bytes=$(stat -c %s "$PARCIAL/base.dump.age")"
  echo "almacen_bytes=$(stat -c %s "$PARCIAL/almacen.tar.zst.age")"
  if [[ -f "$DIR/imagenes.txt" ]]; then
    echo "# imágenes"
    grep -v '^#' "$DIR/imagenes.txt" | sed 's/^/imagen=/'
  fi
  echo "# tablas|filas (antes de volcar)"
  sed 's/^/tabla=/' "$PARCIAL/conteos.txt"
} > "$PARCIAL/manifiesto.txt"
rm -f "$PARCIAL/conteos.txt"

( cd "$PARCIAL" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
chmod 600 "$PARCIAL"/*

mv "$PARCIAL" "$FINAL"
trap - EXIT
echo "Copia local lista: $FINAL ($(du -sh "$FINAL" | cut -f1))"

# 5) Rotación: quedan las 7 más nuevas
mapfile -t viejas < <(find "$DESTINO_BASE" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' | sort | head -n -7)
for v in "${viejas[@]}"; do
  rm -rf -- "$v"
  echo "Copia local antigua borrada: $(basename "$v")"
done

subir_fuera
