#!/usr/bin/env bash
# Prueba local (sin Docker ni red) de la parte de Android del servidor:
#   - firma_android.sh: crea, es idempotente (misma huella, creada=no), el almacén abre con su contraseña
#     (openssl; y keytool si hay Java), permisos 700/600, y NO toca una firma a medias;
#   - publicar_apk.sh: rechaza lo que no es APK, una versión mal escrita y una compilación menor; publica un APK falso
#     mínimo, escribe ultima.json exacto y conserva solo las 2 más recientes;
#   - Caddy REAL (si hay binario: CADDY_BIN=/ruta/caddy o «caddy» en el PATH): cabeceras de /android/ultima.json y del .apk,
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
chequear "apk: ultima.json exacto" "{\"version\":\"1.0.0\",\"compilacion\":5,\"url\":\"https://$HOST/android/MiSan-1.0.0-5.apk\",\"peso_mb\":0}" "$(cat "$ANDROID/ultima.json")"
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

# ---------- Caddy real ----------
CADDY="${CADDY_BIN:-$(command -v caddy || true)}"
if [[ -z "$CADDY" || ! -x "$CADDY" ]]; then echo "OMITIDA: no hay binario de Caddy (CADDY_BIN=/ruta/caddy): no se probaron las cabeceras de /android/"; exit "$mal"; fi
PUERTO_P=18490; PUERTO_A=18491; PUERTO_K=19490
mkdir -p "$MISAN_RAIZ/frente"; cp "$INFRA"/frente/*.plantilla "$MISAN_RAIZ/frente/"
# shellcheck source=../lib/comun.sh
source "$INFRA/lib/comun.sh"
# shellcheck source=../lib/frente.sh
source "$INFRA/lib/frente.sh"
printf "API_HOST='api.ejemplo.test'\nPUERTO_KONG='%s'\nPUERTO_AVISOS='19491'\nCORS_ORIGINS_RE='https://app\\\\.ejemplo\\\\.test'\nPORTADA_HOST='%s'\n" "$PUERTO_K" "$HOST" > "$TMP/env"
frente_generar_sitio "$E" "$TMP/env" > "$TMP/sitio.caddy"
# mismas reglas, pero escuchando en HTTP local y leyendo de la carpeta de pruebas en vez de /srv/web
sed -e "s|^api.ejemplo.test {|http://127.0.0.1:${PUERTO_A} {|" -e "s|^${HOST} {|http://127.0.0.1:${PUERTO_P} {|" -e "s|/srv/web|$MISAN_RAIZ/web|g" "$TMP/sitio.caddy" > "$TMP/sitio_http.caddy"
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
curl -s -o "$TMP/g.apk" -D "$TMP/g.h" "$B/android/MiSan-1.0.2-7.apk"
chequear "caddy: el .apk 200" 200 "$(head -n1 "$TMP/g.h" | awk '{print $2}')"
chequear "caddy: .apk Content-Type" "application/vnd.android.package-archive" "$(cab Content-Type "$TMP/g.h")"
chequear "caddy: .apk Content-Disposition attachment" "attachment" "$(cab Content-Disposition "$TMP/g.h")"
chequear "caddy: .apk Cache-Control un año e immutable" "public, max-age=31536000, immutable" "$(cab Cache-Control "$TMP/g.h")"
cmp -s "$TMP/g.apk" "$ANDROID/MiSan-1.0.2-7.apk" && echo "PRUEBA bien: caddy: el .apk baja completo e idéntico" || { echo "PRUEBA MAL: caddy: el .apk bajado difiere"; mal=1; }
chequear "caddy: HEAD del .apk 200" 200 "$(codigo -I "$B/android/MiSan-1.0.2-7.apk")"
chequear "caddy: Range del .apk 206" 206 "$(codigo -H 'Range: bytes=0-9' "$B/android/MiSan-1.0.2-7.apk")"
chequear "caddy: nombre que no existe 404" 404 "$(codigo "$B/android/MiSan-9.9.9-9.apk")"
chequear "caddy: /android/ (sin listado) 404" 404 "$(codigo "$B/android/")"
chequear "caddy: /android (sin barra) 404, no la portada ni un 302" 404 "$(codigo "$B/android")"
chequear "caddy: archivo oculto del candado 404" 404 "$(codigo "$B/android/.candado")"
chequear "caddy: ultima.json con otra extensión 404" 404 "$(codigo "$B/android/ultima.json.bak")"
echo hola > "$ANDROID/otro.txt"
chequear "caddy: un archivo suelto que no es del contrato 404" 404 "$(codigo "$B/android/otro.txt")"
# subir un nivel: Caddy normaliza la ruta (cae en la portada, no en /android) y nunca entrega un archivo de otra carpeta
[[ "$(codigo --path-as-is "$B/android/../android/../firma/android/misan.p12")" != 200 ]] && echo "PRUEBA bien: caddy: «..» no saca archivos de la carpeta" || { echo "PRUEBA MAL: caddy: «..» sirvió un archivo"; mal=1; }
# Con portada publicada: la portada sirve y /android sigue igual
mkdir -p "$MISAN_RAIZ/web/$E/portada/v1"; echo '<html>PORTADA</html>' > "$MISAN_RAIZ/web/$E/portada/v1/index.html"; ln -s v1 "$MISAN_RAIZ/web/$E/portada/actual"
chequear "caddy: con portada publicada, / responde 200" 200 "$(codigo "$B/")"
chequear "caddy: con portada, /android/ultima.json sigue 200" 200 "$(codigo "$B/android/ultima.json")"
chequear "caddy: con portada, un nombre inexistente de /android sigue 404 (no cae en la portada)" 404 "$(codigo "$B/android/nada.apk")"
exit "$mal"
