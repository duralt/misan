#!/usr/bin/env bash
# Prueba local (sin Docker ni red) de la parte de Android del servidor:
#   - firma_android.sh: crea, es idempotente (misma huella, creada=no), el almacén abre con su contraseña
#     (openssl; y keytool si hay Java), permisos 700/600, y NO toca una firma a medias;
#   - publicar_apk.sh: rechaza lo que no es APK, una versión mal escrita y una compilación menor; publica un APK falso
#     mínimo, escribe ultima.json exacto y conserva solo las 2 más recientes; con novedades (5.º argumento) escribe la
#     página index.html (texto escapado, sin scripts) y el ultima.json ampliado, y con novedades inválidas no publica nada;
#   - Caddy REAL (si hay binario: CADDY_BIN=/ruta/caddy o «caddy» en el PATH): cabeceras de /android/ (la página), /android/ultima.json y del .apk,
#     404 para lo que no existe, y que sirve igual haya o no portada publicada.
# Sale con 1 si algo falla. No imprime secretos.
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INFRA="$AQUI/.."
TMP=$(mktemp -d)
PIDS=""
# shellcheck disable=SC2154  # «p» es la variable del bucle dentro del trap
trap 'for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"' EXIT
mal=0
chequear() { # «qué» esperado real
  if [[ "$2" == "$3" ]]; then echo "PRUEBA bien: $1"; else echo "PRUEBA MAL: $1 (esperado «$2», salió «$3»)"; mal=1; fi
}
chequear_rc() { # «qué» código-esperado-0|1 comando...
  local que="$1" esp="$2" rc; shift 2
  "$@" >"$TMP/sal" 2>&1; rc=$?
  if { [[ "$esp" == 0 && $rc -eq 0 ]] || [[ "$esp" == 1 && $rc -ne 0 ]]; }; then echo "PRUEBA bien: $que"; else echo "PRUEBA MAL: $que (código $rc: $(head -c 200 "$TMP/sal"))"; mal=1; fi
}

export MISAN_RAIZ="$TMP/raiz"
mkdir -p "$MISAN_RAIZ"
FIRMA="$INFRA/firma_android.sh"
PUB="$INFRA/publicar_apk.sh"

# ---------- Firma ----------
chequear "firma: --estado antes de crear" "FIRMA no creada" "$(bash "$FIRMA" --estado 2>/dev/null)"
chequear_rc "firma: --rutas falla si aún no existe" 1 bash "$FIRMA" --rutas
sal1=$(bash "$FIRMA" --asegurar 2>/dev/null)
if [[ "$sal1" =~ ^FIRMA\ lista\ sha256=([0-9a-f]{64})\ creada=si$ ]]; then H1="${BASH_REMATCH[1]}"; echo "PRUEBA bien: firma: --asegurar crea (huella de 64 hex en minúsculas)"
else H1=""; echo "PRUEBA MAL: firma: --asegurar dio «$sal1»"; mal=1; fi
chequear "firma: la segunda vez dice creada=no con la MISMA huella" "FIRMA lista sha256=$H1 creada=no" "$(bash "$FIRMA" --asegurar 2>/dev/null)"
chequear "firma: --estado" "FIRMA lista sha256=$H1" "$(bash "$FIRMA" --estado 2>/dev/null)"
rutas=$(bash "$FIRMA" --rutas 2>/dev/null)
ALMACEN=$(sed -n 's/^ALMACEN=//p' <<< "$rutas"); CLAVE=$(sed -n 's/^CLAVE=//p' <<< "$rutas")
[[ -f "$ALMACEN" && -f "$CLAVE" && "$(wc -l <<< "$rutas")" -eq 2 ]] && echo "PRUEBA bien: firma: --rutas imprime las dos rutas y existen" || { echo "PRUEBA MAL: firma: --rutas «$rutas»"; mal=1; }
chequear "firma: permisos de la carpeta de la firma (700)" "700" "$(stat -c %a "$MISAN_RAIZ/firma" "$(dirname "$ALMACEN")" | sort -u | tr '\n' ' ' | sed 's/ $//')"
chequear "firma: permisos del almacén y la contraseña (600)" "600" "$(stat -c %a "$ALMACEN" "$CLAVE" | sort -u)"
(( $(wc -c < "$CLAVE") >= 32 )) && [[ "$(cat "$CLAVE")" =~ ^[A-Za-z0-9]+$ ]] && echo "PRUEBA bien: firma: la contraseña es alfanumérica de 32+ caracteres" || { echo "PRUEBA MAL: firma: contraseña corta o con símbolos"; mal=1; }
chequear_rc "firma: el almacén abre con openssl y su contraseña (PKCS12 AES-256)" 0 openssl pkcs12 -info -noout -passin "file:$CLAVE" -in "$ALMACEN"
grep -q 'AES-256-CBC' "$TMP/sal" && echo "PRUEBA bien: firma: el almacén usa PBES2/AES-256 (sin -legacy)" || { echo "PRUEBA MAL: firma: el almacén no usa AES-256"; mal=1; }
if command -v keytool >/dev/null 2>&1; then
  sal=$(keytool -list -v -storetype PKCS12 -keystore "$ALMACEN" -storepass:file "$CLAVE" 2>/dev/null)
  huella_k=$(grep -m1 'SHA256:' <<< "$sal" | sed 's/.*SHA256: *//; s/://g' | tr 'A-F' 'a-f')
  if grep -q 'Alias name: misan' <<< "$sal" && grep -q 'Owner: CN=MiSan' <<< "$sal" && [[ "$huella_k" == "$H1" ]]; then
    echo "PRUEBA bien: firma: keytool abre el almacén (alias misan, CN=MiSan) y la huella coincide"
  else echo "PRUEBA MAL: firma: keytool no abre el almacén o la huella no coincide"; mal=1; fi
else echo "OMITIDA: no hay keytool (sin Java en esta máquina)"; fi
chequear "firma: ni la contraseña ni la llave salieron por pantalla" "0" "$(printf '%s\n%s\n' "$sal1" "$rutas" | grep -c "$(cat "$CLAVE")")"
# Una firma a medias NO se toca ni se regenera
cp -p "$CLAVE" "$TMP/clave.bk"; rm -f "$CLAVE"
chequear_rc "firma: sin contraseña, --asegurar falla (no regenera)" 1 bash "$FIRMA" --asegurar
[[ ! -e "$CLAVE" ]] && echo "PRUEBA bien: firma: no se recreó la contraseña" || { echo "PRUEBA MAL: firma: apareció una contraseña nueva"; mal=1; }
cp -p "$TMP/clave.bk" "$CLAVE"
cp -p "$ALMACEN" "$TMP/almacen.bk"; rm -f "$ALMACEN"
chequear_rc "firma: sin almacén, --asegurar falla (no regenera)" 1 bash "$FIRMA" --asegurar
cp -p "$TMP/almacen.bk" "$ALMACEN"
chequear "firma: tras restaurar los archivos sigue la misma huella" "FIRMA lista sha256=$H1 creada=no" "$(bash "$FIRMA" --asegurar 2>/dev/null)"
chequear_rc "firma: opción desconocida falla" 1 bash "$FIRMA" --otra

# ---------- Publicar APK ----------
E=pruebas; HOST=portada.ejemplo.test
mkdir -p "$MISAN_RAIZ/$E" "$MISAN_RAIZ/solo"
printf "API_HOST='api.ejemplo.test'\nPORTADA_HOST='%s'\n" "$HOST" > "$MISAN_RAIZ/$E/.env"; : > "$MISAN_RAIZ/$E/compose.yml"
printf "API_HOST='api.ejemplo.test'\n" > "$MISAN_RAIZ/solo/.env"; : > "$MISAN_RAIZ/solo/compose.yml"
mkdir -p "$TMP/z"; echo '<manifest/>' > "$TMP/z/AndroidManifest.xml"; echo uno > "$TMP/z/classes.dex"
( cd "$TMP/z" && python3 -I -c 'import zipfile; z = zipfile.ZipFile("../a.apk", "w"); z.write("AndroidManifest.xml"); z.write("classes.dex"); z.close()' )
echo dos > "$TMP/z/classes.dex"
( cd "$TMP/z" && python3 -I -c 'import zipfile; z = zipfile.ZipFile("../b.apk", "w"); z.write("AndroidManifest.xml"); z.write("classes.dex"); z.close()' )
echo 'esto no es un zip' > "$TMP/falso.apk"
( cd "$TMP/z" && python3 -I -c 'import zipfile; z = zipfile.ZipFile("../sinmanifest.apk", "w"); z.write("classes.dex"); z.close()' )
ANDROID="$MISAN_RAIZ/web/$E/android"
chequear "apk: --estado sin publicar" "APK sin publicar" "$(bash "$PUB" "$E" --estado 2>/dev/null)"
chequear_rc "apk: rechaza un archivo que no es APK (texto)" 1 bash "$PUB" "$E" "$TMP/falso.apk" 1.0.0 1
chequear_rc "apk: rechaza un ZIP sin AndroidManifest.xml" 1 bash "$PUB" "$E" "$TMP/sinmanifest.apk" 1.0.0 1
chequear_rc "apk: rechaza un archivo que no existe" 1 bash "$PUB" "$E" "$TMP/no_existe.apk" 1.0.0 1
chequear_rc "apk: rechaza una versión mal escrita (1.0)" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0 1
chequear_rc "apk: rechaza una versión mal escrita (1.0.x)" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.x 1
chequear_rc "apk: rechaza compilación 0" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.0 0
chequear_rc "apk: rechaza compilación no numérica" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.0 uno
chequear_rc "apk: rechaza un entorno con nombre inválido" 1 bash "$PUB" "Mal_Nombre" "$TMP/a.apk" 1.0.0 1
chequear_rc "apk: rechaza un entorno sin portada" 1 bash "$PUB" solo "$TMP/a.apk" 1.0.0 1
[[ ! -e "$ANDROID/ultima.json" ]] && echo "PRUEBA bien: apk: los rechazos no publicaron nada" || { echo "PRUEBA MAL: apk: se publicó algo pese a los rechazos"; mal=1; }
sal=$(bash "$PUB" "$E" "$TMP/a.apk" 1.0.0 5 2>/dev/null)
chequear "apk: publica y dice la URL" "APK publicado: https://$HOST/android/MiSan-1.0.0-5.apk (0 MB)" "$sal"
chequear "apk: sin novedades, ultima.json exacto (con «apk» = url)" "{\"version\":\"1.0.0\",\"compilacion\":5,\"url\":\"https://$HOST/android/MiSan-1.0.0-5.apk\",\"apk\":\"https://$HOST/android/MiSan-1.0.0-5.apk\",\"peso_mb\":0}" "$(cat "$ANDROID/ultima.json")"
chequear "apk: permisos 644 del APK y de ultima.json" "644" "$(stat -c %a "$ANDROID/MiSan-1.0.0-5.apk" "$ANDROID/ultima.json" | sort -u)"
cmp -s "$TMP/a.apk" "$ANDROID/MiSan-1.0.0-5.apk" && echo "PRUEBA bien: apk: el archivo publicado es idéntico" || { echo "PRUEBA MAL: apk: el archivo publicado difiere"; mal=1; }
chequear "apk: --estado" "APK publicado: 1.0.0+5 https://$HOST/android/MiSan-1.0.0-5.apk" "$(bash "$PUB" "$E" --estado 2>/dev/null)"
chequear_rc "apk: rechaza una compilación menor que la publicada" 1 bash "$PUB" "$E" "$TMP/b.apk" 1.0.1 4
chequear_rc "apk: rechaza el mismo nombre con otro contenido" 1 bash "$PUB" "$E" "$TMP/b.apk" 1.0.0 5
chequear_rc "apk: repetir lo mismo (idéntico) vale" 0 bash "$PUB" "$E" "$TMP/a.apk" 1.0.0 5
chequear_rc "apk: publica la 6" 0 bash "$PUB" "$E" "$TMP/b.apk" 1.0.1 6
chequear_rc "apk: publica la 7" 0 bash "$PUB" "$E" "$TMP/a.apk" 1.0.2 7
chequear "apk: solo quedan las 2 más recientes (y ultima.json, sin restos)" "MiSan-1.0.1-6.apk MiSan-1.0.2-7.apk ultima.json" "$(find "$ANDROID" -maxdepth 1 -type f ! -name '.candado' -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//')"
chequear "apk: ultima.json apunta a la más nueva" "1.0.2+7" "$(jq -r '"\(.version)+\(.compilacion)"' "$ANDROID/ultima.json")"
head -c 160000000 /dev/zero > "$TMP/grande.apk"
chequear_rc "apk: rechaza más de 150 MB" 1 bash "$PUB" "$E" "$TMP/grande.apk" 1.0.3 8
rm -f "$TMP/grande.apk"

# ---- Novedades (5.º argumento): la página y el ultima.json ampliado ----
instantanea() { ( cd "$ANDROID" && find . -type f ! -name '.candado' -exec sha256sum {} + | sort ) ; }
nov() { printf '%s' "$2" > "$TMP/$1.json"; }
nov ok '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["Adjunta el comprobante <script>alert(1)</script> & \"toma\" fotos \u0027ya\u0027","Segundo"],"arreglado":["Los botones de WhatsApp abren el chat."]}'
PRE=$(instantanea)
nov mal_json '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["a"],'
nov otra_version '{"version":"1.0.9","fecha":"2026-12-19","nuevo":["a"],"arreglado":[]}'
nov fecha_mala '{"version":"1.0.3","fecha":"19-12-2026","nuevo":["a"],"arreglado":[]}'
nov fecha_falsa '{"version":"1.0.3","fecha":"2026-02-30","nuevo":["a"],"arreglado":[]}'
nov vacio '{"version":"1.0.3","fecha":"2026-12-19","nuevo":[],"arreglado":[]}'
nov siete '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["1","2","3","4","5","6","7"],"arreglado":[]}'
nov largo "{\"version\":\"1.0.3\",\"fecha\":\"2026-12-19\",\"nuevo\":[\"$(printf 'x%.0s' $(seq 1 121))\"],\"arreglado\":[]}"
nov texto_vacio '{"version":"1.0.3","fecha":"2026-12-19","nuevo":[""],"arreglado":[]}'
nov solo_espacios '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["   "],"arreglado":[]}'
nov salto '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["a\nb"],"arreglado":[]}'
nov no_texto '{"version":"1.0.3","fecha":"2026-12-19","nuevo":[1],"arreglado":[]}'
nov clave_extra '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["a"],"arreglado":[],"otra":1}'
nov sin_clave '{"version":"1.0.3","fecha":"2026-12-19","nuevo":["a"]}'
nov no_objeto '["a"]'
for caso in mal_json otra_version fecha_mala fecha_falsa vacio siete largo texto_vacio solo_espacios salto no_texto clave_extra sin_clave no_objeto; do
  chequear_rc "novedades inválidas ($caso): no publica" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.3 8 "$TMP/$caso.json"
done
chequear_rc "novedades: un archivo que no existe no publica" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.3 8 "$TMP/no_hay.json"
chequear_rc "novedades: 6.º argumento sobra" 1 bash "$PUB" "$E" "$TMP/a.apk" 1.0.3 8 "$TMP/ok.json" otro
chequear "novedades: nada cambió en la carpeta tras todos los rechazos (ni APK, ni index.html, ni ultima.json)" "$PRE" "$(instantanea)"
[[ ! -e "$ANDROID/index.html" ]] && echo "PRUEBA bien: novedades: sin novedades válidas no hay index.html" || { echo "PRUEBA MAL: novedades: apareció index.html"; mal=1; }
sal=$(bash "$PUB" "$E" "$TMP/a.apk" 1.0.3 8 "$TMP/ok.json" 2>&1)
chequear "novedades: publica y dice la URL del APK" "APK publicado: https://$HOST/android/MiSan-1.0.3-8.apk (0 MB)" "$sal"
chequear "novedades: permisos 644 de index.html, APK y ultima.json" "644" "$(stat -c %a "$ANDROID/index.html" "$ANDROID/MiSan-1.0.3-8.apk" "$ANDROID/ultima.json" | sort -u)"
chequear "novedades: ultima.json tiene exactamente los campos esperados" "apk,compilacion,fecha,notas,novedades,peso_mb,url,version" "$(jq -r 'keys | join(",")' "$ANDROID/ultima.json")"
chequear "novedades: ultima.json: version, compilacion, fecha, peso_mb" "1.0.3|8|2026-12-19|0" "$(jq -r '[.version, .compilacion, .fecha, .peso_mb] | map(tostring) | join("|")' "$ANDROID/ultima.json")"
chequear "novedades: ultima.json: url y notas son la página; apk es el .apk" "https://$HOST/android/|https://$HOST/android/|https://$HOST/android/MiSan-1.0.3-8.apk" "$(jq -r '[.url, .notas, .apk] | join("|")' "$ANDROID/ultima.json")"
chequear "novedades: ultima.json: las listas son las del archivo" "$(jq -c '{nuevo, arreglado}' "$TMP/ok.json")" "$(jq -c '.novedades' "$ANDROID/ultima.json")"
chequear "novedades: --estado sigue igual (versión+compilación y url)" "APK publicado: 1.0.3+8 https://$HOST/android/" "$(bash "$PUB" "$E" --estado 2>/dev/null)"
PAG="$ANDROID/index.html"
grep -q '<html lang="es">' "$PAG" && grep -q 'name="viewport"' "$PAG" && grep -q '<title>MiSan para Android · 1.0.3</title>' "$PAG" && echo "PRUEBA bien: página: lang=es, viewport y título con la versión" || { echo "PRUEBA MAL: página: falta lang, viewport o título"; mal=1; }
grep -q '<h1>MiSan para Android</h1>' "$PAG" && grep -q 'Versión 1.0.3 · 19 dic 2026 · 0 MB' "$PAG" && echo "PRUEBA bien: página: encabezado y línea de versión, fecha en español y peso" || { echo "PRUEBA MAL: página: encabezado o línea de versión"; mal=1; }
grep -q '<h2>Lo nuevo</h2>' "$PAG" && grep -q '<h2>Arreglado</h2>' "$PAG" && echo "PRUEBA bien: página: salen «Lo nuevo» y «Arreglado»" || { echo "PRUEBA MAL: página: faltan secciones"; mal=1; }
grep -q "href=\"https://$HOST/android/MiSan-1.0.3-8.apk\"[^>]*>Descargar MiSan 1.0.3</a>" "$PAG" && echo "PRUEBA bien: página: el botón apunta al .apk" || { echo "PRUEBA MAL: página: botón de descarga"; mal=1; }
grep -q 'Se instala encima de la que tienes. No pierdes nada.' "$PAG" && grep -q '<details open>' "$PAG" && grep -q 'Primera vez: cómo instalar' "$PAG" && grep -q 'Si Android lo pide, permite instalar desde el navegador.' "$PAG" && echo "PRUEBA bien: página: nota y bloque plegable de instalación" || { echo "PRUEBA MAL: página: nota o instrucciones"; mal=1; }
grep -q '© 2026 MiSan · misan.do' "$PAG" && echo "PRUEBA bien: página: pie con el año" || { echo "PRUEBA MAL: página: pie"; mal=1; }
chequear "página: el texto de las novedades sale ESCAPADO (& < > \" ')" "1" "$(grep -c '<li><span>Adjunta el comprobante &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;toma&quot; fotos &apos;ya&apos;</span></li>' "$PAG")"
chequear "página: ninguna etiqueta <script> (ni la inyectada ni código propio)" "0" "$(grep -ci '<script' "$PAG")"
chequear "página: sin recursos de otros dominios (solo enlaces https del propio host)" "0" "$(grep -oE '(src|href)="https?://[^"]*"' "$PAG" | grep -vc "^\(src\|href\)=\"https://${HOST}/")"
chequear "página: sin @import y con url() solo de /android/fuentes/*.woff2 (2 letras, nada de otro sitio)" "2|0" "$(grep -c '^@font-face.*url(' "$PAG")|$(grep -oE 'url\([^)]*\)|@import' "$PAG" | grep -vcE '^url\(/android/fuentes/(sofia-titulos\.446123da|sofia-texto\.25a1bb6f)\.woff2\)$')"
chequear "página: «Primera vez: cómo instalar» sale ABIERTO (<details open>)" "1" "$(grep -c '^<details open>$' "$PAG")"
chequear "página: paso 4 «Instalar de todas formas» (app no segura, firmada con la misma llave)" "1" "$(grep -c 'Si Android avisa que la app no es segura, toca «Instalar de todas formas». Es MiSan: va firmada siempre con la misma llave.' "$PAG")"
chequear "página: el botón Descargar va ANTES de las novedades (visible sin desplazar)" "1" "$(awk '/class="boton"/{b=NR} /<h2>Lo nuevo<\/h2>/{n=NR} END{print (b>0 && n>b) ? 1 : 0}' "$PAG")"
chequear "página: letra de la marca (la de la portada primero)" "2" "$(grep -oE -- "--tit:'Sofia Titulos',|--txt:'Sofia Sans'," "$PAG" | wc -l)"
chequear "página: logo de la portada (cuadro claro, 2 asientos naranja, 1 ámbar, 5 contornos)" "1|1|1|5" "$(sed -n '/class="marca"/,/<\/a>/p' "$PAG" | grep -c 'fill="#FFFCFA"')|$(sed -n '/class="marca"/,/<\/a>/p' "$PAG" | grep -c '<g fill="#A8341F">')|$(sed -n '/class="marca"/,/<\/a>/p' "$PAG" | grep -o 'fill="#F2B33D"' | wc -l)|$(sed -n '/class="marca"/,/<\/a>/p' "$PAG" | grep -o 'width="7.2"' | wc -l)"
chequear "página: theme-color naranja" "1" "$(grep -c '<meta name="theme-color" content="#A8341F">' "$PAG")"
chequear "página: el pie queda alineado con la columna (.pie con padding lateral de 20px y footer sin él)" "1|1" "$(grep -c '^\.pie{[^}]*padding:0 20px' "$PAG")|$(grep -c '^footer{[^}]*padding:28px 0 34px' "$PAG")"
chequear "apk: las 2 fuentes quedan junto a la página, 644, idénticas a las de infra/fuentes" "2|644|ok" "$(ls "$ANDROID/fuentes" | wc -l)|$(stat -c %a "$ANDROID"/fuentes/*.woff2 | sort -u)|$(for f in "$INFRA"/fuentes/*.woff2; do cmp -s "$f" "$ANDROID/fuentes/$(basename "$f")" || echo mal; done | sort -u | grep . || echo ok)"
chequear "fuentes: son woff2 de verdad (firma wOF2) y pesan menos de 30 KB cada una" "ok" "$(for f in "$INFRA"/fuentes/*.woff2; do [[ "$(head -c4 "$f")" == wOF2 ]] && (( $(stat -c %s "$f") < 30000 )) || echo mal; done | sort -u | grep . || echo ok)"
# La vista previa al compartir el enlace (WhatsApp): título y descripción siempre; el ícono de la app solo si se
# conoce su dominio (APP_HOST), porque lo sirve la app y no esta página.
chequear "página: título de la vista previa con la versión" "1" "$(grep -c '<meta property="og:title" content="MiSan para Android · 1.0.3">' "$PAG")"
chequear "página: favicon propio en data: (la CSP no deja cargar imágenes de fuera)" "1" "$(grep -c '<link rel="icon" type="image/svg+xml" href="data:image/svg+xml;base64,' "$PAG")"
chequear "página: sin dominio de la app, sin og:image" "0" "$(grep -c 'og:image' "$PAG")"
CON_APP="$(source <(sed -n '/^generar_pagina_android() {/,/^}/p' "$PUB"); generar_pagina_android "$INFRA/lib/android_pagina.html" "$TMP/ok.json" 1.0.3 2026-12-19 0 "https://$HOST/android/MiSan-1.0.3-8.apk" app.ejemplo.test)"
chequear "página: con dominio de la app, og:image es el ícono de la app" "1" "$(grep -c '<meta property="og:image" content="https://app.ejemplo.test/icons/Icon-512.png">' <<<"$CON_APP")"
# Una lista vacía no sale
nov solo_arreglado '{"version":"1.0.3","fecha":"2026-01-05","nuevo":[],"arreglado":["Solo esto."]}'
chequear_rc "novedades: publicar de nuevo lo mismo (APK idéntico) con otras notas vale" 0 bash "$PUB" "$E" "$TMP/a.apk" 1.0.3 8 "$TMP/solo_arreglado.json"
if ! grep -q '<h2>Lo nuevo</h2>' "$PAG" && grep -q '<h2>Arreglado</h2>' "$PAG" && grep -q 'Versión 1.0.3 · 5 ene 2026' "$PAG" && [[ "$(jq -c '.novedades' "$ANDROID/ultima.json")" == '{"nuevo":[],"arreglado":["Solo esto."]}' ]]; then echo "PRUEBA bien: página: la sección vacía no sale (y la fecha 5 ene 2026)"; else echo "PRUEBA MAL: página: una sección vacía salió o la fecha no es la esperada"; mal=1; fi
# Sin novedades NO toca el index.html que haya
H_ANTES=$(sha256sum "$PAG")
chequear_rc "sin novedades: publica la 9 (con index.html ya existente)" 0 bash "$PUB" "$E" "$TMP/b.apk" 1.0.4 9
chequear "sin novedades: no toca index.html" "$H_ANTES" "$(sha256sum "$PAG")"
chequear "sin novedades: ultima.json con «apk» = url y sin lo demás" "{\"version\":\"1.0.4\",\"compilacion\":9,\"url\":\"https://$HOST/android/MiSan-1.0.4-9.apk\",\"apk\":\"https://$HOST/android/MiSan-1.0.4-9.apk\",\"peso_mb\":0}" "$(cat "$ANDROID/ultima.json")"
chequear "novedades: siguen solo las 2 APK más recientes (+ index.html y ultima.json)" "MiSan-1.0.3-8.apk MiSan-1.0.4-9.apk index.html ultima.json" "$(find "$ANDROID" -maxdepth 1 -type f ! -name '.candado' -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//')"

# ---- --pagina: rehacer solo la página de la versión ya publicada ----
nov pag_ok '{"version":"1.0.4","fecha":"2026-12-20","nuevo":["Texto nuevo de la página."],"arreglado":[]}'
nov pag_otra '{"version":"1.0.9","fecha":"2026-12-20","nuevo":["a"],"arreglado":[]}'
nov pag_mala '{"version":"1.0.4","fecha":"2026-12-20","nuevo":[],"arreglado":[]}'
IDX0=$(sha256sum "$PAG")
chequear_rc "pagina: rechaza novedades de otra versión" 1 bash "$PUB" "$E" --pagina "$TMP/pag_otra.json"
chequear_rc "pagina: rechaza novedades inválidas" 1 bash "$PUB" "$E" --pagina "$TMP/pag_mala.json"
chequear_rc "pagina: rechaza un archivo que no existe" 1 bash "$PUB" "$E" --pagina "$TMP/no_hay.json"
chequear_rc "pagina: rechaza sin el archivo de novedades" 1 bash "$PUB" "$E" --pagina
chequear_rc "pagina: rechaza argumentos de más" 1 bash "$PUB" "$E" --pagina "$TMP/pag_ok.json" otro
chequear "pagina: los rechazos no tocaron nada" "$IDX0" "$(sha256sum "$PAG")"
rm -rf "$ANDROID/fuentes"; UL0=$(sha256sum "$ANDROID/ultima.json"); APK0=$(sha256sum "$ANDROID/MiSan-1.0.4-9.apk")
sal=$(bash "$PUB" "$E" --pagina "$TMP/pag_ok.json" 2>&1)
chequear "pagina: rehace la página y lo dice" "Página /android/ rehecha para 1.0.4+9 (0 MB); el .apk y ultima.json quedan como estaban" "$sal"
chequear "pagina: ultima.json y el .apk quedan idénticos" "$UL0|$APK0" "$(sha256sum "$ANDROID/ultima.json")|$(sha256sum "$ANDROID/MiSan-1.0.4-9.apk")"
chequear "pagina: la página es de la versión publicada, con el texto nuevo, la fecha nueva y el botón al .apk de siempre" "1|1|1|1" "$(grep -c '<title>MiSan para Android · 1.0.4</title>' "$PAG")|$(grep -c '<li><span>Texto nuevo de la página.</span></li>' "$PAG")|$(grep -c 'Versión 1.0.4 · 20 dic 2026 · 0 MB' "$PAG")|$(grep -c "href=\"https://$HOST/android/MiSan-1.0.4-9.apk\"[^>]*>Descargar MiSan 1.0.4</a>" "$PAG")"
chequear "pagina: devuelve las fuentes a su sitio (2, 644)" "2|644" "$(ls "$ANDROID/fuentes" | wc -l)|$(stat -c %a "$ANDROID"/fuentes/*.woff2 "$PAG" | sort -u)"
chequear "pagina: no quedan restos (.html.*, .fuentes.*) ni más APK" "MiSan-1.0.3-8.apk MiSan-1.0.4-9.apk index.html ultima.json" "$(find "$ANDROID" -maxdepth 1 -type f ! -name '.candado' -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//')"
chequear "pagina: ni carpetas temporales" "en fr fuentes" "$(find "$ANDROID" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | tr '\n' ' ' | sed 's/ $//')"
mkdir -p "$MISAN_RAIZ/$E-vacio"; printf "API_HOST='api.ejemplo.test'\nPORTADA_HOST='v.ejemplo.test'\n" > "$MISAN_RAIZ/$E-vacio/.env"; : > "$MISAN_RAIZ/$E-vacio/compose.yml"
chequear_rc "pagina: sin APK publicado falla" 1 bash "$PUB" "$E-vacio" --pagina "$TMP/pag_ok.json"
[[ ! -e "$MISAN_RAIZ/web/$E-vacio/android/index.html" && ! -e "$MISAN_RAIZ/web/$E-vacio/android/fuentes" ]] && echo "PRUEBA bien: pagina: sin APK publicado no se tocó nada" || { echo "PRUEBA MAL: pagina: sin APK publicado dejó archivos"; mal=1; }

# ---------- Inglés y francés ----------
nov idi '{"version":"1.0.4","fecha":"2026-12-19","nuevo":["Línea traducida.","Línea sin traducir."],"arreglado":["Otra & <b>."]}'
printf '%s' '{"en":{"Línea traducida.":"Translated line <i> & \"co\".","Otra & <b>.":""},"fr":{"Línea traducida.":"Ligne traduite\u00a0: oui.","Otra & <b>.":"Autre chose."}}' > "$TMP/trad.json"
chequear_rc "idiomas: publica con novedades y traducciones" 0 bash "$PUB" "$E" "$TMP/b.apk" 1.0.4 9 "$TMP/idi.json" "$TMP/trad.json"
PES="$ANDROID/index.html"; PEN="$ANDROID/en/index.html"; PFR="$ANDROID/fr/index.html"
chequear "idiomas: las tres páginas existen, 644, en carpetas 755" "644 644 644|755 755" "$(stat -c %a "$PES" "$PEN" "$PFR" | tr '\n' ' ' | sed 's/ $//')|$(stat -c %a "$ANDROID/en" "$ANDROID/fr" | tr '\n' ' ' | sed 's/ $//')"
for par in "es:$PES" "en:$PEN" "fr:$PFR"; do
  l="${par%%:*}"; f="${par#*:}"
  chequear "idiomas ($l): lang de la página" "1" "$(grep -c "^<html lang=\"$l\">\$" "$f")"
  chequear "idiomas ($l): selector con los 3 enlaces y el actual marcado" "3|1" "$(grep -cE '^<a href="/android/(en/|fr/)?" lang="(es|en|fr)" hreflang="(es|en|fr)"' "$f")|$(grep -c "lang=\"$l\" hreflang=\"$l\" aria-current=\"page\">" "$f")"
  chequear "idiomas ($l): hreflang es, en, fr y x-default en la cabecera" "4" "$(grep -cE "^<link rel=\"alternate\" hreflang=\"(es|en|fr|x-default)\" href=\"https://$HOST/android/(en/|fr/)?\">\$" "$f")"
  chequear "idiomas ($l): sin scripts ni marcadores sin sustituir ni recursos ajenos" "0|0|0" "$(grep -ci '<script' "$f")|$(grep -c '__[A-Z0-9_]*__' "$f")|$(grep -oE '(src|href)="https?://[^"]*"' "$f" | grep -vc "^\(src\|href\)=\"https://${HOST}/")"
  p="/"; [[ "$l" == es ]] || p="/$l/"
  chequear "idiomas ($l): marca, términos y privacidad van a $p" "1|1|1" "$(grep -c "class=\"marca\" href=\"$p\"" "$f")|$(grep -c "href=\"${p}terminos/\"" "$f")|$(grep -c "href=\"${p}privacidad/\"" "$f")"
done
chequear "idiomas: título y fecha de cada una" "1 1|1 1|1 1" "$(grep -c '<h1>MiSan para Android</h1>' "$PES") $(grep -c 'Versión 1.0.4 · 19 dic 2026 · 0 MB' "$PES")|$(grep -c '<h1>MiSan for Android</h1>' "$PEN") $(grep -c 'Version 1.0.4 · Dec 19, 2026 · 0 MB' "$PEN")|$(grep -c '<h1>MiSan pour Android</h1>' "$PFR") $(grep -c 'Version 1.0.4 · 19 déc. 2026 · 0 Mo' "$PFR")"
chequear "idiomas: en inglés, la traducida sale escapada y las que no, en español" "1|1|1" "$(grep -c '<li><span>Translated line &lt;i&gt; &amp; &quot;co&quot;.</span></li>' "$PEN")|$(grep -c '<li><span>Línea sin traducir.</span></li>' "$PEN")|$(grep -c '<li><span>Otra &amp; &lt;b&gt;.</span></li>' "$PEN")"
chequear "idiomas: en francés salen las traducidas" "1|1|1" "$(grep -c "<li><span>Ligne traduite$(printf '\xc2\xa0'): oui.</span></li>" "$PFR")|$(grep -c '<li><span>Autre chose.</span></li>' "$PFR")|$(grep -c '<h2>Corrections</h2>' "$PFR")"
chequear "idiomas: la española no lleva traducciones" "1|0" "$(grep -c '<li><span>Línea traducida.</span></li>' "$PES")|$(grep -c 'Translated\|traduite' "$PES")"
chequear "idiomas: ultima.json sigue en español" "Línea traducida." "$(jq -r '.novedades.nuevo[0]' "$ANDROID/ultima.json")"
ANTES=$(instantanea)
printf 'no es json' > "$TMP/trad_mala.json"; printf '{"en":["a"]}' > "$TMP/trad_lista.json"
for t in trad_mala trad_lista no_hay_trad; do
  chequear_rc "idiomas: traducciones inválidas ($t): no publica" 1 bash "$PUB" "$E" "$TMP/b.apk" 1.0.4 9 "$TMP/idi.json" "$TMP/$t.json"
  chequear_rc "idiomas: traducciones inválidas ($t): --pagina falla" 1 bash "$PUB" "$E" --pagina "$TMP/idi.json" "$TMP/$t.json"
done
chequear "idiomas: los rechazos no tocaron nada" "$ANTES" "$(instantanea)"
chequear_rc "idiomas: --pagina sin traducciones" 0 bash "$PUB" "$E" --pagina "$TMP/idi.json"
chequear "idiomas: sin archivo, la página inglesa trae la línea en español y sus textos en inglés" "1|1" "$(grep -c '<li><span>Línea traducida.</span></li>' "$PEN")|$(grep -c '<h2>What’s new</h2>' "$PEN")"
chequear_rc "idiomas: --pagina con traducciones" 0 bash "$PUB" "$E" --pagina "$TMP/idi.json" "$TMP/trad.json"
chequear "idiomas: --pagina las vuelve a traducir" "1" "$(grep -c 'Translated line' "$PEN")"

# ---------- Caddy real ----------
CADDY="${CADDY_BIN:-$(command -v caddy || true)}"
if [[ -z "$CADDY" || ! -x "$CADDY" ]]; then echo "OMITIDA: no hay binario de Caddy (CADDY_BIN=/ruta/caddy): no se probaron las cabeceras de /android/"; exit "$mal"; fi
PUERTO_P=18490; PUERTO_A=18491; PUERTO_K=19490
mkdir -p "$MISAN_RAIZ/frente"; cp "$INFRA"/frente/*.plantilla "$MISAN_RAIZ/frente/"
# shellcheck source=../lib/comun.sh
source "$INFRA/lib/comun.sh"
# shellcheck source=../lib/frente.sh
source "$INFRA/lib/frente.sh"
printf "API_HOST='api.ejemplo.test'\nPUERTO_KONG='%s'\nPUERTO_AVISOS='19491'\nCORS_ORIGINS_RE='https://app\\\\.ejemplo\\\\.test'\nPORTADA_HOST='%s'\nANON_KEY='anon-de-mentira'\n" "$PUERTO_K" "$HOST" > "$TMP/env"
frente_generar_sitio "$E" "$TMP/env" > "$TMP/sitio.caddy"
# mismas reglas, pero escuchando en HTTP local y leyendo de la carpeta de pruebas en vez de /srv/web
sed -e "s|^api.ejemplo.test {|http://127.0.0.1:${PUERTO_A} {|" -e "s|^${HOST} {|http://127.0.0.1:${PUERTO_P} {|" -e "s|/srv/web|$MISAN_RAIZ/web|g" -e "s|/var/log/misan|$TMP/registros|g" "$TMP/sitio.caddy" > "$TMP/sitio_http.caddy"
printf '{\n\tadmin off\n\tauto_https off\n}\nimport %s\n' "$TMP/sitio_http.caddy" > "$TMP/Caddyfile"
if ! "$CADDY" validate --config "$TMP/Caddyfile" --adapter caddyfile >/dev/null 2>&1; then echo "PRUEBA MAL: Caddy no valida el sitio con /android/"; "$CADDY" validate --config "$TMP/Caddyfile" --adapter caddyfile 2>&1 | tail -5; exit 1; fi
echo "PRUEBA bien: Caddy valida el sitio generado con /android/ ($("$CADDY" version | cut -d' ' -f1))"
"$CADDY" run --config "$TMP/Caddyfile" --adapter caddyfile >"$TMP/caddy.log" 2>&1 & PIDS="$PIDS $!"
for _ in $(seq 1 30); do curl -s -o /dev/null "http://127.0.0.1:${PUERTO_P}/" && break; sleep 0.3; done
B="http://127.0.0.1:${PUERTO_P}"
cab() { tr -d '\r' < "$2" | awk -F': ' -v n="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" 'tolower($1) == n && !ya {print substr($0, length($1) + 3); ya = 1}'; }
codigo() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

# Sin portada publicada: /android sirve igual y lo demás sigue como antes (503 «se prepara», sin app)
chequear "caddy: sin portada publicada, / responde 503 (portada sin versión)" 503 "$(codigo "$B/")"
curl -s -o "$TMP/u.json" -D "$TMP/u.h" "$B/android/ultima.json"
chequear "caddy: /android/ultima.json 200 aun sin portada" 200 "$(head -n1 "$TMP/u.h" | awk '{print $2}')"
chequear "caddy: ultima.json Cache-Control no-store" "no-store" "$(cab Cache-Control "$TMP/u.h")"
chequear "caddy: ultima.json Content-Type application/json" "application/json" "$(cab Content-Type "$TMP/u.h" | sed 's/;.*//')"
chequear "caddy: ultima.json es el mismo archivo" "$(cat "$ANDROID/ultima.json")" "$(cat "$TMP/u.json")"
curl -s -o "$TMP/g.apk" -D "$TMP/g.h" "$B/android/MiSan-1.0.4-9.apk"
chequear "caddy: el .apk 200" 200 "$(head -n1 "$TMP/g.h" | awk '{print $2}')"
chequear "caddy: .apk Content-Type" "application/vnd.android.package-archive" "$(cab Content-Type "$TMP/g.h")"
chequear "caddy: .apk Content-Disposition attachment" "attachment" "$(cab Content-Disposition "$TMP/g.h")"
chequear "caddy: .apk Cache-Control un año e immutable" "public, max-age=31536000, immutable" "$(cab Cache-Control "$TMP/g.h")"
cmp -s "$TMP/g.apk" "$ANDROID/MiSan-1.0.4-9.apk" && echo "PRUEBA bien: caddy: el .apk baja completo e idéntico" || { echo "PRUEBA MAL: caddy: el .apk bajado difiere"; mal=1; }
chequear "caddy: HEAD del .apk 200" 200 "$(codigo -I "$B/android/MiSan-1.0.4-9.apk")"
chequear "caddy: Range del .apk 206" 206 "$(codigo -H 'Range: bytes=0-9' "$B/android/MiSan-1.0.4-9.apk")"
chequear "caddy: nombre que no existe 404" 404 "$(codigo "$B/android/MiSan-9.9.9-9.apk")"
chequear "caddy: /android/ con la página de novedades 200" 200 "$(codigo "$B/android/")"
curl -s -o "$TMP/i.html" -D "$TMP/i.h" "$B/android/"
chequear "caddy: /android/ Content-Type text/html" "text/html" "$(cab Content-Type "$TMP/i.h" | sed 's/;.*//')"
chequear "caddy: /android/ Cache-Control no-cache" "no-cache" "$(cab Cache-Control "$TMP/i.h")"
chequear "caddy: /android/ es el index.html publicado" "$(cat "$ANDROID/index.html")" "$(cat "$TMP/i.html")"
chequear "caddy: /android/ trae la CSP sin scripts" "1" "$(cab Content-Security-Policy "$TMP/i.h" | grep -c "default-src 'none'")"
chequear "caddy: la CSP de /android/ trae font-src 'self' (y lo demás igual)" "default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" "$(cab Content-Security-Policy "$TMP/i.h")"
for fu in sofia-titulos.446123da sofia-texto.25a1bb6f; do
  curl -s -o "$TMP/f.woff2" -D "$TMP/f.h" "$B/android/fuentes/$fu.woff2"
  chequear "caddy: fuentes/$fu.woff2 200, font/woff2, caché de un año e idéntica" "200|font/woff2|public, max-age=31536000, immutable|ok" "$(head -n1 "$TMP/f.h" | awk '{print $2}')|$(cab Content-Type "$TMP/f.h")|$(cab Cache-Control "$TMP/f.h")|$(cmp -s "$TMP/f.woff2" "$INFRA/fuentes/$fu.woff2" && echo ok || echo mal)"
done
# Las de antes: la página vieja, aún publicada tras instalar la infra nueva, las sigue pidiendo (están en el servidor).
echo wOF2viejo > "$ANDROID/fuentes/fraunces-600-v1.woff2"
chequear "caddy: una letra vieja que sigue en el servidor se sirve hasta que se rehaga la página" 200 "$(codigo "$B/android/fuentes/fraunces-600-v1.woff2")"
rm -f "$ANDROID/fuentes/fraunces-600-v1.woff2"
chequear "caddy: una fuente que no es del contrato 404" 404 "$(codigo "$B/android/fuentes/otra-v1.woff2")"
chequear "caddy: /android/fuentes/ (carpeta) 404" 404 "$(codigo "$B/android/fuentes/")"
chequear "caddy: fuente sin versión 404" 404 "$(codigo "$B/android/fuentes/sofia-texto.woff2")"
chequear "caddy: /fuentes/... fuera de /android/ no sirve la fuente" "1" "$([[ "$(codigo "$B/fuentes/sofia-texto.25a1bb6f.woff2")" != 200 ]] && echo 1 || echo 0)"
chequear "caddy: /android/index.html (el archivo, no la ruta) 404" 404 "$(codigo "$B/android/index.html")"
chequear "caddy: /android (sin barra) 404, no la portada ni un 302" 404 "$(codigo "$B/android")"
mv "$ANDROID/index.html" "$TMP/index.guardado"
chequear "caddy: sin index.html publicado, /android/ da 404 (sin listado de carpeta)" 404 "$(codigo "$B/android/")"
mv "$TMP/index.guardado" "$ANDROID/index.html"
chequear "caddy: archivo oculto del candado 404" 404 "$(codigo "$B/android/.candado")"
chequear "caddy: ultima.json con otra extensión 404" 404 "$(codigo "$B/android/ultima.json.bak")"
echo hola > "$ANDROID/otro.txt"
chequear "caddy: un archivo suelto que no es del contrato 404" 404 "$(codigo "$B/android/otro.txt")"
for l in en fr; do
  curl -s -o "$TMP/i.html" -D "$TMP/i.h" "$B/android/$l/"
  chequear "caddy: /android/$l/ 200, html, no-cache y el archivo publicado" "200|text/html|no-cache|ok" "$(head -n1 "$TMP/i.h" | awk '{print $2}')|$(cab Content-Type "$TMP/i.h" | sed 's/;.*//')|$(cab Cache-Control "$TMP/i.h")|$(cmp -s "$TMP/i.html" "$ANDROID/$l/index.html" && echo ok || echo mal)"
  chequear "caddy: /android/$l/ con la misma CSP que /android/, y una sola" "1|default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" "$(grep -ci '^content-security-policy:' "$TMP/i.h")|$(cab Content-Security-Policy "$TMP/i.h")"
  curl -s -o /dev/null -D "$TMP/i.h" "$B/android/$l"
  chequear "caddy: /android/$l sin barra redirige a /android/$l/" "308|/android/$l/" "$(head -n1 "$TMP/i.h" | awk '{print $2}')|$(cab Location "$TMP/i.h")"
  chequear "caddy: /android/$l/index.html 404" 404 "$(codigo "$B/android/$l/index.html")"
  chequear "caddy: /android/$l/otra 404" 404 "$(codigo "$B/android/$l/otra")"
done
chequear "caddy: /android/de/ 404" 404 "$(codigo "$B/android/de/")"
chequear "caddy: /android/de 404" 404 "$(codigo "$B/android/de")"
# subir un nivel: Caddy normaliza la ruta (cae en la portada, no en /android) y nunca entrega un archivo de otra carpeta
[[ "$(codigo --path-as-is "$B/android/../android/../firma/android/misan.p12")" != 200 ]] && echo "PRUEBA bien: caddy: «..» no saca archivos de la carpeta" || { echo "PRUEBA MAL: caddy: «..» sirvió un archivo"; mal=1; }
# Con portada publicada: la portada sirve y /android sigue igual
mkdir -p "$MISAN_RAIZ/web/$E/portada/v1"; echo '<html>PORTADA</html>' > "$MISAN_RAIZ/web/$E/portada/v1/index.html"; ln -s v1 "$MISAN_RAIZ/web/$E/portada/actual"
chequear "caddy: con portada publicada, / responde 200" 200 "$(codigo "$B/")"
chequear "caddy: con portada, /android/ultima.json sigue 200" 200 "$(codigo "$B/android/ultima.json")"
chequear "caddy: con portada, un nombre inexistente de /android sigue 404 (no cae en la portada)" 404 "$(codigo "$B/android/nada.apk")"
exit "$mal"
