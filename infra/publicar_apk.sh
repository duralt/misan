#!/usr/bin/env bash
# Publica la APK de Android del piloto en el dominio de la portada: https://<PORTADA_HOST>/android/
# (la app lee «ultima.json» para avisar de versiones nuevas; el Caddy del frente lo sirve, haya o no portada publicada).
#
#   publicar_apk.sh <entorno> <archivo.apk> <version> <compilacion>
#   publicar_apk.sh <entorno> --estado
#
# Valida: entorno con PORTADA_HOST, que el archivo exista, sea un ZIP con AndroidManifest.xml y pese entre 1 byte y
# 150 MB; «version» = N.N.N; «compilacion» = entero positivo que NO sea menor que la ya publicada.
# Copia de forma atómica a <raíz>/web/<entorno>/android/MiSan-<version>-<compilacion>.apk (644), escribe ultima.json
# (atómico) con exactamente {"version","compilacion","url","peso_mb"} y conserva las 2 APK más recientes (borra las demás).
# Un nombre ya publicado con contenido distinto se rechaza (el navegador lo guarda un año: sube la compilación).
# Salida: «APK publicado: <url> (<peso> MB)». --estado: «APK publicado: <version>+<compilacion> <url>» o «APK sin publicar».
# Gancho para pruebas en seco: MISAN_RAIZ=/ruta cambia /opt/misan.

set -euo pipefail
umask 022

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

USO="uso: publicar_apk.sh <entorno> <archivo.apk> <version> <compilacion> | publicar_apk.sh <entorno> --estado"
ENTORNO="${1:-}"
[[ -n "$ENTORNO" ]] || fallar "$USO"
carpeta_entorno "$ENTORNO"
ANDROID="${RAIZ_MISAN}/web/${ENTORNO}/android"

if [[ "${2:-}" == "--estado" ]]; then
  [[ $# -eq 2 ]] || fallar "$USO"
  info=$(apk_publicado "$ENTORNO")
  if [[ -n "$info" ]]; then
    read -r v c u <<< "$info"
    echo "APK publicado: ${v}+${c} ${u}"
  else
    echo "APK sin publicar"
  fi
  exit 0
fi

[[ $# -eq 4 ]] || fallar "$USO"
ARCHIVO="$2"; VERSION="$3"; COMPILACION="$4"

HOST=$(leer_env "$DIR/.env" PORTADA_HOST || true)
[[ -n "$HOST" ]] || fallar "este entorno no tiene PORTADA_HOST (el APK se publica en el dominio de la portada): corre crear_entorno.sh con PORTADA_HOST=<nombre>"
[[ "$HOST" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || fallar "PORTADA_HOST del entorno no es un nombre válido"

[[ "$VERSION" =~ ^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$ ]] || fallar "la versión debe ser N.N.N (por ejemplo 1.0.3): «${VERSION:0:30}»"
[[ "$COMPILACION" =~ ^[1-9][0-9]{0,8}$ ]] || fallar "la compilación debe ser un entero positivo (por ejemplo 42): «${COMPILACION:0:30}»"

[[ -f "$ARCHIVO" && -r "$ARCHIVO" ]] || fallar "no encuentro el archivo APK: «${ARCHIVO}»"
PESO=$(stat -c %s "$ARCHIVO")
(( PESO >= 1 )) || fallar "el archivo APK está vacío"
(( PESO <= 150 * 1024 * 1024 )) || fallar "el archivo APK pesa más de 150 MB ($((PESO / 1048576)) MB)"
python3 -I -c '
import sys, zipfile
try:
    ok = zipfile.is_zipfile(sys.argv[1]) and "AndroidManifest.xml" in zipfile.ZipFile(sys.argv[1]).namelist()
except Exception:
    ok = False
sys.exit(0 if ok else 1)
' "$ARCHIVO" || fallar "el archivo no es un APK (no es un ZIP con AndroidManifest.xml)"
PESO_MB=$(( (PESO + 524288) / 1048576 ))

install -d -m 755 "${RAIZ_MISAN}/web" "${RAIZ_MISAN}/web/${ENTORNO}" "$ANDROID"
exec 9> "$ANDROID/.candado"
flock -w 30 9 || fallar "ya hay otra publicación de APK en marcha"

info=$(apk_publicado "$ENTORNO")
if [[ -n "$info" ]]; then
  read -r _v ya_c _u <<< "$info"
  (( COMPILACION >= ya_c )) || fallar "la compilación $COMPILACION es menor que la ya publicada ($ya_c); no se publica nada"
fi

NOMBRE="MiSan-${VERSION}-${COMPILACION}.apk"
URL="https://${HOST}/android/${NOMBRE}"
if [[ -e "$ANDROID/$NOMBRE" ]] && ! cmp -s "$ARCHIVO" "$ANDROID/$NOMBRE"; then
  fallar "ya hay un $NOMBRE publicado con contenido distinto (los navegadores lo guardan un año): sube la compilación"
fi

TMP_APK=$(mktemp "$ANDROID/.subiendo.XXXXXX")
TMP_JSON=$(mktemp "$ANDROID/.json.XXXXXX")
limpiar() { rm -f -- "$TMP_APK" "$TMP_JSON"; }
trap limpiar EXIT

cp -- "$ARCHIVO" "$TMP_APK"
chmod 644 "$TMP_APK"
printf '{"version":"%s","compilacion":%d,"url":"%s","peso_mb":%d}\n' "$VERSION" "$COMPILACION" "$URL" "$PESO_MB" > "$TMP_JSON"
chmod 644 "$TMP_JSON"
mv -f -- "$TMP_APK" "$ANDROID/$NOMBRE"       # primero el APK…
mv -f -- "$TMP_JSON" "$ANDROID/ultima.json"  # …y recién después el aviso que lo apunta
trap - EXIT

# Quedan las 2 más recientes (la compilación más alta primero; la recién publicada siempre se queda).
mapfile -t DEMAS < <(
  for f in "$ANDROID"/MiSan-*.apk; do
    [[ -f "$f" ]] || continue
    b=$(basename "$f")
    [[ "$b" =~ ^MiSan-([0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)\.apk$ ]] || continue
    [[ "$b" == "$NOMBRE" ]] && continue
    printf '%s\t%s\n' "${BASH_REMATCH[2]}" "$b"
  done | sort -t$'\t' -k1,1nr -k2,2Vr | cut -f2
)
for ((i = 1; i < ${#DEMAS[@]}; i++)); do
  rm -f -- "$ANDROID/${DEMAS[$i]}"
done

# La firma ya existe (el APK está firmado con ella): que los enlaces de Android declaren su huella (sin fallar si algo sale mal).
bash "$AQUI/assetlinks.sh" "$ENTORNO" >/dev/null 2>&1 || true

echo "APK publicado: ${URL} (${PESO_MB} MB)"
