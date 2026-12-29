#!/usr/bin/env bash
# Lo ÚNICO que puede ejecutar la llave SSH de recogida (command= forzado; lo pone copias_recoger.sh).
#   servir_copias.sh <entorno> <carpeta-de-copias> <carpeta-del-entorno>     (argumentos fijos en authorized_keys)
# La orden del cliente llega en SSH_ORIGINAL_COMMAND y solo valen:
#   lista            una línea «<nombre> <bytes> <sha256>» por archivo de cada copia terminada, y «FIN <n>»
#   dame <nombre>    vuelca ese archivo por la salida estándar
# <nombre> = <AAAAMMDD-HHMMSSZ>_<archivo>, sin rutas. El pedido nunca se evalúa ni se repite en los mensajes.
# Los sha256 de los datos son los que anotó copia.sh al hacer la copia (SHA256SUMS): así se nota si algo se dañó.
# Autocontenido a propósito (sin «source»).
set -uo pipefail
export LC_ALL=C
umask 077

ENTORNO="${1:-}"
COPIAS="${2:-}"
DIR="${3:-}"
[[ "$ENTORNO" =~ ^[a-z][a-z0-9-]{1,20}$ && "$COPIAS" == /* && "$DIR" == /* ]] || { echo "rechazado" >&2; exit 1; }

SELLO_RE='[0-9]{8}-[0-9]{6}Z'
ARCHIVOS_RE='base\.dump\.age|almacen\.tar\.zst\.age|manifiesto\.txt|SHA256SUMS'
ORDEN="${SSH_ORIGINAL_COMMAND:-}"

marcar() { # fecha de la última recogida, para salud.sh
  local tmp
  tmp=$(mktemp "$DIR/.recogida.XXXXXX" 2>/dev/null) || return 0
  date -u +%Y-%m-%dT%H:%M:%SZ > "$tmp" && mv -f "$tmp" "$DIR/recogida_fuera.txt"
}

# Los archivos ofrecidos: solo de carpetas terminadas (las «.parcial-*» no casan), sin enlaces.
listar() {
  local d sello f suma lineas n=0
  for d in "$COPIAS"/*/; do
    d="${d%/}"; sello="${d##*/}"
    [[ "$sello" =~ ^${SELLO_RE}$ && ! -L "$d" && -f "$d/SHA256SUMS" && ! -L "$d/SHA256SUMS" ]] || continue
    lineas=""
    for f in base.dump.age almacen.tar.zst.age manifiesto.txt SHA256SUMS; do
      [[ -f "$d/$f" && ! -L "$d/$f" ]] || { lineas=""; break; }
      if [[ "$f" == SHA256SUMS ]]; then suma=$(sha256sum < "$d/$f" | cut -c1-64)
      else suma=$(awk -v f="$f" '$2 == f {print $1; exit}' "$d/SHA256SUMS"); fi
      [[ "$suma" =~ ^[0-9a-f]{64}$ ]] || { lineas=""; break; }
      lineas+="${sello}_${f} $(stat -c %s "$d/$f") ${suma}"$'\n'
    done
    [[ -n "$lineas" ]] || continue
    printf '%s' "$lineas"
    n=$((n + 4))
  done
  printf 'FIN %d\n' "$n"
}

if [[ "$ORDEN" == "lista" ]]; then
  listar || exit 1
  marcar
elif [[ "$ORDEN" =~ ^dame\ (${SELLO_RE})_(${ARCHIVOS_RE})$ ]]; then
  sello="${BASH_REMATCH[1]}"
  archivo="${BASH_REMATCH[2]}"
  # además del patrón, el nombre tiene que estar en la lista
  lista=$(listar)
  grep -q "^${sello}_${archivo//./\\.} " <<< "$lista" || { echo "rechazado: no está en la lista" >&2; exit 1; }
  cat -- "$COPIAS/$sello/$archivo" || exit 1
  marcar
else
  echo "rechazado: solo «lista» y «dame <nombre>»" >&2
  exit 1
fi
