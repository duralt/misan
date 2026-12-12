#!/usr/bin/env bash
# Lee del servidor las llaves de un entorno y las deja en archivos, tapadas en el registro.
#   servidor_llaves.sh <entorno> <app|base|pruebas> <carpeta>
# Deja en <carpeta>: url, anon (modos app y pruebas), servicio (solo pruebas) y base (base y pruebas).
# El servidor se NIEGA a entregar la llave de servicio de un entorno que no sea de pruebas.
set -euo pipefail
ENTORNO="${1:?entorno}"; MODO="${2:?modo}"; DIR="${3:?carpeta}"
[[ "$ENTORNO" =~ ^[a-z0-9-]+$ ]] || { echo "::error::Entorno no válido"; exit 1; }
case "$MODO" in app|base|pruebas) ;; *) echo "::error::Modo no válido"; exit 1;; esac
umask 077
mkdir -p "$DIR"
if ! ssh servidor "bash ~/infra/llaves_para_ci.sh $ENTORNO --$MODO" > "$DIR/crudo" 2> "$DIR/error"; then
  echo "::error::SERVIDOR: no entregó las llaves ($MODO) de «$ENTORNO»: $(tail -n 1 "$DIR/error" | cut -c1-200)"
  rm -f "$DIR/crudo" "$DIR/error"
  exit 1
fi
while IFS='=' read -r clave valor; do
  [ -n "$valor" ] || continue
  case "$clave" in
    SUPABASE_URL) printf '%s' "$valor" > "$DIR/url" ;;
    SUPABASE_ANON_KEY) echo "::add-mask::$valor"; printf '%s' "$valor" > "$DIR/anon" ;;
    SUPABASE_SERVICE_KEY) echo "::add-mask::$valor"; printf '%s' "$valor" > "$DIR/servicio" ;;
    SUPABASE_DB_URL)
      echo "::add-mask::$valor"
      pase="${valor#postgresql://postgres:}"; pase="${pase%%@*}"
      [ -n "$pase" ] && echo "::add-mask::$pase"
      printf '%s' "$valor" > "$DIR/base" ;;
  esac
done < "$DIR/crudo"
rm -f "$DIR/crudo" "$DIR/error"
echo "llaves leídas ($MODO): $(cd "$DIR" && ls | tr '\n' ' ')"
