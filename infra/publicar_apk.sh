#!/usr/bin/env bash
# Publica la APK de Android del piloto en el dominio de la portada: https://<PORTADA_HOST>/android/
# (la app lee «ultima.json» para avisar de versiones nuevas; el Caddy del frente lo sirve, haya o no portada publicada).
#
#   publicar_apk.sh <entorno> <archivo.apk> <version> <compilacion> [<novedades.json> [<traducciones.json>]]
#   publicar_apk.sh <entorno> --estado
#   publicar_apk.sh <entorno> --pagina <novedades.json> [<traducciones.json>]   (rehace solo las páginas de la versión publicada)
#
# Páginas: /android/ (español), /android/en/ y /android/fr/ (textos fijos en lib/android_textos.json). Las novedades llegan
# en español; <traducciones.json> = {"en":{"<línea en español>":"…"},"fr":{…}} (los catálogos assets/idiomas/{en,fr}.json
# juntos). Sin ese archivo, o sin esa línea en él, la línea sale en español. ultima.json no cambia.
#
# Valida: entorno con PORTADA_HOST, que el archivo exista, sea un ZIP con AndroidManifest.xml y pese entre 1 byte y
# 150 MB; «version» = N.N.N; «compilacion» = entero positivo que NO sea menor que la ya publicada.
# Copia de forma atómica a <raíz>/web/<entorno>/android/MiSan-<version>-<compilacion>.apk (644) y conserva las 2 APK
# más recientes (borra las demás). Un nombre ya publicado con contenido distinto se rechaza (el navegador lo guarda
# un año: sube la compilación).
# Novedades (5.º argumento, opcional): {"version":"0.39.1","fecha":"2026-12-19","nuevo":["…"],"arreglado":["…"]}.
# Se valida con jq ANTES de tocar nada: exactamente esas 4 claves, «version» igual a la que se publica, «fecha»
# AAAA-MM-DD real, «nuevo» y «arreglado» listas de 0 a 6 textos de 1 a 120 caracteres (sin saltos de línea) y al menos
# 1 en total. Si algo no cuadra, falla y no publica nada.
#   - Con novedades: además escribe android/index.html (atómico, 644; la página «MiSan para Android», con todo el texto
#     escapado, CSS propio y sin JavaScript; plantilla en lib/android_pagina.html) y ultima.json =
#     {"version","compilacion","url","apk","peso_mb","fecha","notas","novedades":{"nuevo":[…],"arreglado":[…]}}
#     con url = notas = https://<PORTADA_HOST>/android/ (la página; las APK viejas abren «url» al tocar «Descargar»)
#     y apk = el .apk directo.
#   - Sin novedades: ultima.json = {"version","compilacion","url","apk","peso_mb"} con url = apk = el .apk, y no se toca
#     el index.html que haya.
# Con novedades también deja las 2 letras de la marca (infra/fuentes/*.woff2, las mismas de la portada) en android/fuentes/ (la página las usa; font-src 'self').
# Orden: primero el .apk, luego las fuentes, luego index.html y al final ultima.json (el aviso que apunta a lo demás).
# Salida: «APK publicado: <url del .apk> (<peso> MB)». --estado: «APK publicado: <version>+<compilacion> <url>» o «APK sin publicar».
# Gancho para pruebas en seco: MISAN_RAIZ=/ruta cambia /opt/misan.

set -euo pipefail
umask 022

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

# Imprime la página de novedades (HTML) en un idioma a partir de la plantilla y de android_textos.json (a su lado). Todo
# texto que viene de las novedades o de sus traducciones pasa por @html de jq (& < > " \'); lo demás (versión, fecha, peso,
# nombres de host, textos fijos) es nuestro o ya está validado con listas de caracteres cerradas.
# Uso: generar_pagina_android <plantilla> <novedades.json> <version> <AAAA-MM-DD> <peso_mb> <url_apk> <app_host|vacío> [es|en|fr] [<traducciones.json>]
generar_pagina_android() {
  local plantilla="$1" json="$2" version="$3" fecha="$4" peso="$5" apk="$6" app="$7" idioma="${8:-es}" trad="${9:-}"
  local textos anio="${fecha%%-*}" mes dia meses linea fecha_texto k v
  textos="$(dirname "$plantilla")/android_textos.json"
  local -A T=()
  while IFS=$'\t' read -r k v; do T["$k"]="$v"; done < <(jq -r --arg l "$idioma" '.[$l] | to_entries[] | .key + "\t" + .value' "$textos")
  mes=$((10#${fecha:5:2} - 1)); dia=$((10#${fecha:8:2}))
  case "$idioma" in
    en) meses=(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec); fecha_texto="${meses[$mes]} ${dia}, ${anio}" ;;
    fr) meses=(janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.); fecha_texto="${dia} ${meses[$mes]} ${anio}" ;;
    *) meses=(ene feb mar abr may jun jul ago sep oct nov dic); fecha_texto="${dia} ${meses[$mes]} ${anio}" ;;
  esac
  local base="${apk%/android/*}/android/" entrar="" entrar_pie="" compartir="" alternas="" selector="" ruta nombre l actual
  local propia="$base"; [[ "$idioma" == es ]] || propia="${base}${idioma}/"
  alternas="<link rel=\"canonical\" href=\"${propia}\">"
  for l in es en fr; do
    ruta="/android/"; nombre="Español"
    case "$l" in en) ruta="/android/en/"; nombre="English" ;; fr) ruta="/android/fr/"; nombre="Français" ;; esac
    alternas+=$'\n'"<link rel=\"alternate\" hreflang=\"$l\" href=\"${base%/android/}${ruta}\">"
    actual=""; [[ "$l" != "$idioma" ]] || actual=' aria-current="page"'
    selector+="${selector:+$'\n'}<a href=\"$ruta\" lang=\"$l\" hreflang=\"$l\"$actual>$nombre</a>"
  done
  alternas+=$'\n'"<link rel=\"alternate\" hreflang=\"x-default\" href=\"${base}\">"
  if [[ "$app" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]]; then
    entrar="<a class=\"entrar\" href=\"https://${app}/\">${T[ENTRAR]}</a>"
    entrar_pie="<a href=\"https://${app}/\">${T[ENTRAR]}</a>"
    # La vista previa de WhatsApp y de otras apps: el ícono de la app (lo sirve la app, no esta página).
    compartir="<meta property=\"og:image\" content=\"https://${app}/icons/Icon-512.png\">
<meta property=\"og:image:type\" content=\"image/png\">
<meta property=\"og:image:width\" content=\"512\">
<meta property=\"og:image:height\" content=\"512\">
<meta property=\"og:image:alt\" content=\"${T[ICONO]}\">"
  fi
  while IFS= read -r linea || [[ -n "$linea" ]]; do
    case "$linea" in
      __SECCIONES__)
        # Sin traducción (o con una vacía, con saltos o que no es texto) la línea sale en español.
        jq -r --arg l "$idioma" --arg n "${T[NUEVO]}" --arg a "${T[ARREGLADO]}" --slurpfile t <(if [[ -n "$trad" ]]; then cat -- "$trad"; else echo '{}'; fi) '
          def traducida: . as $es | ($t[0][$l][$es]? // null) as $x
            | if ($x | type) == "string" and ($x | test("\\S")) and ($x | test("[[:cntrl:]]") | not) then $x else $es end;
          def seccion($titulo; $clase; $lista): if ($lista | length) == 0 then empty else
            "<h2>" + $titulo + "</h2>", "<ul class=\"lista " + $clase + "\">", ($lista[] | "<li><span>" + (traducida | @html) + "</span></li>"), "</ul>" end;
          seccion($n; "nuevo"; .nuevo), seccion($a; "arreglado"; .arreglado)' "$json" ;;
      __ENTRAR__) [[ -z "$entrar" ]] || printf '%s\n' "$entrar" ;;
      __COMPARTIR__) [[ -z "$compartir" ]] || printf '%s\n' "$compartir" ;;
      __ENTRAR_PIE__) [[ -z "$entrar_pie" ]] || printf '%s\n' "$entrar_pie" ;;
      __ALTERNAS__) printf '%s\n' "$alternas" ;;
      __SELECTOR__) printf '%s\n' "$selector" ;;
      *)
        # (el reemplazo va entre comillas: en bash 5.2 un «&» suelto repetiría el marcador)
        while [[ "$linea" =~ __T_([A-Z0-9_]+)__ ]]; do
          k="${BASH_REMATCH[1]}"; v="${T[$k]}"; linea="${linea//"__T_${k}__"/"$v"}"
        done
        linea="${linea//__VERSION__/$version}"; linea="${linea//__FECHA__/$fecha_texto}"; linea="${linea//__PESO__/$peso}"
        linea="${linea//__ANIO__/$anio}"; linea="${linea//__APK__/$apk}"
        printf '%s\n' "$linea" ;;
    esac
  done < "$plantilla"
}

# Valida las novedades (ver arriba) para esa versión y deja la fecha en FECHA. Uso: validar_novedades <novedades.json> <version>
validar_novedades() {
  local json="$1" version="$2"
  [[ -n "$json" && -f "$json" && -r "$json" ]] || fallar "no encuentro el archivo de novedades: «${json:0:80}»"
  command -v jq >/dev/null 2>&1 || fallar "falta jq para validar las novedades"
  jq -e --arg v "$version" '
    def texto: type == "string" and length >= 1 and length <= 120 and test("\\S") and (test("[[:cntrl:]]") | not);
    def lista: type == "array" and length <= 6 and all(.[]; texto);
    type == "object" and (keys | sort) == ["arreglado", "fecha", "nuevo", "version"]
    and .version == $v
    and (.fecha | type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$"))
    and (.nuevo | lista) and (.arreglado | lista)
    and ((.nuevo | length) + (.arreglado | length)) >= 1
  ' "$json" >/dev/null 2>&1 \
    || fallar "las novedades no son válidas: se espera {\"version\":\"$version\",\"fecha\":\"AAAA-MM-DD\",\"nuevo\":[0 a 6 textos de 1 a 120 caracteres],\"arreglado\":[…]} con al menos 1 texto en total; no se publica nada"
  FECHA=$(jq -r '.fecha' "$json")
  [[ "$(date -u -d "$FECHA" +%F 2>/dev/null)" == "$FECHA" ]] || fallar "la fecha de las novedades no existe: «${FECHA:0:20}»; no se publica nada"
  [[ -f "$AQUI/lib/android_pagina.html" && -f "$AQUI/lib/android_textos.json" ]] || fallar "falta la plantilla lib/android_pagina.html o lib/android_textos.json"
  for f in sofia-titulos.446123da sofia-texto.25a1bb6f; do [[ -f "$AQUI/fuentes/$f.woff2" ]] || fallar "falta la letra fuentes/$f.woff2"; done
}

# Traducciones de las novedades (opcional): {"en":{"<línea en español>":"…"},"fr":{…}}. Uso: validar_traducciones <archivo>
validar_traducciones() {
  [[ -n "$1" && -f "$1" && -r "$1" ]] || fallar "no encuentro el archivo de traducciones: «${1:0:80}»; no se publica nada"
  jq -s -e 'length == 1 and (.[0] | type == "object" and ([.en, .fr] | all(. == null or type == "object")))' "$1" >/dev/null 2>&1 \
    || fallar "las traducciones no son válidas: se espera {\"en\":{\"español\":\"inglés\"},\"fr\":{…}}; no se publica nada"
}

# Escribe las tres páginas en una carpeta temporal (index.html, en/index.html, fr/index.html).
# Uso: armar_paginas <carpeta> <novedades> <traducciones|vacío> <version> <fecha> <peso_mb> <url_apk>
armar_paginas() {
  local d="$1" json="$2" trad="$3" app l sub
  app=$(leer_env "$DIR/.env" APP_HOST || true)
  for l in es en fr; do
    sub="$d"; [[ "$l" == es ]] || sub="$d/$l"
    mkdir -p "$sub"
    generar_pagina_android "$AQUI/lib/android_pagina.html" "$json" "$4" "$5" "$6" "$7" "$app" "$l" "$trad" > "$sub/index.html"
    chmod 644 "$sub/index.html"
  done
}
# Las pone en su sitio, cada una de golpe; la española al final.
poner_paginas() { # <carpeta temporal>
  local l
  for l in en fr; do
    mkdir -p "$ANDROID/$l"; chmod 755 "$ANDROID/$l"
    mv -f -- "$1/$l/index.html" "$ANDROID/$l/index.html"
  done
  mv -f -- "$1/index.html" "$ANDROID/index.html"
}

USO="uso: publicar_apk.sh <entorno> <archivo.apk> <version> <compilacion> [<novedades.json> [<traducciones.json>]] | publicar_apk.sh <entorno> --estado | publicar_apk.sh <entorno> --pagina <novedades.json> [<traducciones.json>]"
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

# --pagina: rehace SOLO la página /android/ (index.html y las letras) con la plantilla de ahora, para la versión ya publicada.
# Lee versión, compilación, peso y .apk de la ultima.json publicada; las novedades deben ser de ESA versión. No toca el .apk
# ni ultima.json. Sin APK publicado falla sin tocar nada.
if [[ "${2:-}" == "--pagina" ]]; then
  [[ $# -eq 3 || $# -eq 4 ]] || fallar "$USO"
  NOVEDADES="$3"; TRADUCCIONES="${4:-}"
  HOST=$(leer_env "$DIR/.env" PORTADA_HOST || true)
  [[ "$HOST" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || fallar "este entorno no tiene un PORTADA_HOST válido (el APK se publica en el dominio de la portada)"
  command -v jq >/dev/null 2>&1 || fallar "falta jq"
  ULT="$ANDROID/ultima.json"
  [[ -f "$ULT" ]] || fallar "no hay APK publicado en este entorno; no se toca nada"
  IFS=$'\t' read -r VERSION COMPILACION URL PESO_MB < <(jq -r '[(.version|tostring), (.compilacion|tostring), (.apk|tostring), (.peso_mb|tostring)] | @tsv' "$ULT" 2>/dev/null) \
    || fallar "no entiendo la ultima.json publicada; no se toca nada"
  [[ "$VERSION" =~ ^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$ && "$COMPILACION" =~ ^[1-9][0-9]{0,8}$ && "$PESO_MB" =~ ^[0-9]{1,4}$ ]] \
    || fallar "la ultima.json publicada trae versión, compilación o peso mal escritos; no se toca nada"
  [[ "$URL" == "https://${HOST}/android/MiSan-${VERSION}-${COMPILACION}.apk" ]] || fallar "la ultima.json publicada no apunta al .apk de su versión; no se toca nada"
  [[ -f "$ANDROID/MiSan-${VERSION}-${COMPILACION}.apk" ]] || fallar "falta MiSan-${VERSION}-${COMPILACION}.apk en la carpeta; no se toca nada"
  FECHA=""
  validar_novedades "$NOVEDADES" "$VERSION"
  [[ $# -eq 3 ]] || validar_traducciones "$TRADUCCIONES"
  exec 9> "$ANDROID/.candado"
  flock -w 30 9 || fallar "ya hay otra publicación de APK en marcha"
  TMP_HTML=$(mktemp -d "$ANDROID/.html.XXXXXX")
  TMP_FUENTES=$(mktemp -d "$ANDROID/.fuentes.XXXXXX")
  trap 'rm -rf -- "$TMP_HTML" "$TMP_FUENTES"' EXIT
  armar_paginas "$TMP_HTML" "$NOVEDADES" "$TRADUCCIONES" "$VERSION" "$FECHA" "$PESO_MB" "$URL"
  cp -- "$AQUI"/fuentes/*.woff2 "$TMP_FUENTES/"; chmod 755 "$TMP_FUENTES"; chmod 644 "$TMP_FUENTES"/*.woff2
  mkdir -p "$ANDROID/fuentes"; chmod 755 "$ANDROID/fuentes"
  for f in "$TMP_FUENTES"/*.woff2; do mv -f -- "$f" "$ANDROID/fuentes/$(basename "$f")"; done   # primero las letras…
  poner_paginas "$TMP_HTML"                                                                     # …y luego las páginas
  trap - EXIT; rm -rf -- "$TMP_HTML" "$TMP_FUENTES"
  echo "Página /android/ rehecha para ${VERSION}+${COMPILACION} (${PESO_MB} MB); el .apk y ultima.json quedan como estaban"
  exit 0
fi

[[ $# -ge 4 && $# -le 6 ]] || fallar "$USO"
ARCHIVO="$2"; VERSION="$3"; COMPILACION="$4"; NOVEDADES="${5:-}"; TRADUCCIONES="${6:-}"

HOST=$(leer_env "$DIR/.env" PORTADA_HOST || true)
[[ -n "$HOST" ]] || fallar "este entorno no tiene PORTADA_HOST (el APK se publica en el dominio de la portada): corre crear_entorno.sh con PORTADA_HOST=<nombre>"
[[ "$HOST" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || fallar "PORTADA_HOST del entorno no es un nombre válido"

[[ "$VERSION" =~ ^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$ ]] || fallar "la versión debe ser N.N.N (por ejemplo 1.0.3): «${VERSION:0:30}»"
[[ "$COMPILACION" =~ ^[1-9][0-9]{0,8}$ ]] || fallar "la compilación debe ser un entero positivo (por ejemplo 42): «${COMPILACION:0:30}»"

FECHA=""
if [[ $# -ge 5 ]]; then
  validar_novedades "$NOVEDADES" "$VERSION"
fi
[[ $# -lt 6 ]] || validar_traducciones "$TRADUCCIONES"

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
PAGINA="https://${HOST}/android/"
if [[ -e "$ANDROID/$NOMBRE" ]] && ! cmp -s "$ARCHIVO" "$ANDROID/$NOMBRE"; then
  fallar "ya hay un $NOMBRE publicado con contenido distinto (los navegadores lo guardan un año): sube la compilación"
fi

TMP_APK=$(mktemp "$ANDROID/.subiendo.XXXXXX")
TMP_JSON=$(mktemp "$ANDROID/.json.XXXXXX")
TMP_HTML=""
TMP_FUENTES=""
limpiar() { rm -f -- "$TMP_APK" "$TMP_JSON"; [[ -z "$TMP_HTML" ]] || rm -rf -- "$TMP_HTML"; [[ -z "$TMP_FUENTES" ]] || rm -rf -- "$TMP_FUENTES"; }
trap limpiar EXIT

cp -- "$ARCHIVO" "$TMP_APK"
chmod 644 "$TMP_APK"
if [[ -n "$NOVEDADES" ]]; then
  TMP_HTML=$(mktemp -d "$ANDROID/.html.XXXXXX")
  armar_paginas "$TMP_HTML" "$NOVEDADES" "$TRADUCCIONES" "$VERSION" "$FECHA" "$PESO_MB" "$URL"
  # La letra de la marca (woff2 recortados a latín) junto a la página, antes que ella; los nombres llevan huella (caché de un año).
  TMP_FUENTES=$(mktemp -d "$ANDROID/.fuentes.XXXXXX")
  for f in "$AQUI"/fuentes/*.woff2; do cp -- "$f" "$TMP_FUENTES/$(basename "$f")"; done
  chmod 755 "$TMP_FUENTES"; chmod 644 "$TMP_FUENTES"/*.woff2
  jq -c -n --arg v "$VERSION" --argjson c "$COMPILACION" --arg u "$PAGINA" --arg a "$URL" --argjson p "$PESO_MB" \
    --arg f "$FECHA" --slurpfile n "$NOVEDADES" \
    '{version: $v, compilacion: $c, url: $u, apk: $a, peso_mb: $p, fecha: $f, notas: $u,
      novedades: {nuevo: $n[0].nuevo, arreglado: $n[0].arreglado}}' > "$TMP_JSON"
else
  printf '{"version":"%s","compilacion":%d,"url":"%s","apk":"%s","peso_mb":%d}\n' "$VERSION" "$COMPILACION" "$URL" "$URL" "$PESO_MB" > "$TMP_JSON"
fi
chmod 644 "$TMP_JSON"
mv -f -- "$TMP_APK" "$ANDROID/$NOMBRE"                                  # primero el APK…
if [[ -n "$TMP_FUENTES" ]]; then   # …las fuentes (nombres con huella: nunca cambian de contenido)…
  mkdir -p "$ANDROID/fuentes"; chmod 755 "$ANDROID/fuentes"
  for f in "$TMP_FUENTES"/*.woff2; do mv -f -- "$f" "$ANDROID/fuentes/$(basename "$f")"; done
  rm -rf -- "$TMP_FUENTES"; TMP_FUENTES=""
fi
[[ -z "$TMP_HTML" ]] || { poner_paginas "$TMP_HTML"; rm -rf -- "$TMP_HTML"; TMP_HTML=""; }   # …luego las páginas…
mv -f -- "$TMP_JSON" "$ANDROID/ultima.json"                             # …y al final el aviso que los apunta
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
