#!/usr/bin/env bash
# Prueba local del sitio de la API del frente (frente/api.plantilla) con un Caddy REAL y un «Kong de mentira» que
# devuelve la cabecera X-Misan-Ip y el tamaño del cuerpo que recibió. Comprueba:
#   - Caddy REEMPLAZA la X-Misan-Ip que mande el cliente (no se puede falsificar);
#   - tamaño máximo del cuerpo: /rest/v1 y /auth/v1 256KB (256000 B), /storage/v1 512KB (512000 B) -> 413 al pasarse.
# Hace falta el binario de Caddy 2.11.x: CADDY_BIN=/ruta/caddy bash infra/pruebas/probar_frente_caddy.sh
# (o «caddy» en el PATH). Sin él, avisa y sale con 0. Sin Docker ni red.
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INFRA="$AQUI/.."
CADDY="${CADDY_BIN:-$(command -v caddy || true)}"
if [[ -z "$CADDY" || ! -x "$CADDY" ]]; then echo "OMITIDA: no hay binario de Caddy (CADDY_BIN=/ruta/caddy)"; exit 0; fi
TMP=$(mktemp -d)
PIDS=""
# shellcheck disable=SC2154  # «p» es la variable del bucle dentro del trap
trap 'for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"' EXIT
mal=0
PUERTO_CADDY=18480; PUERTO_KONG_FALSO=19480; PUERTO_APP=18482; PUERTO_PORTADA=18483; PUERTO_ESTRICTO=18484
ANON_FALSA='anon-de-mentira.sin-valor.inventada'

# El sitio de verdad, generado con las mismas funciones que usa crear_entorno.sh
export MISAN_RAIZ="$TMP/raiz"
mkdir -p "$MISAN_RAIZ/frente"
cp "$INFRA"/frente/*.plantilla "$MISAN_RAIZ/frente/"
# shellcheck source=../lib/comun.sh
source "$INFRA/lib/comun.sh"
# shellcheck source=../lib/frente.sh
source "$INFRA/lib/frente.sh"
printf "API_HOST='localhost'\nPUERTO_KONG='%s'\nPUERTO_AVISOS='19481'\nCORS_ORIGINS_RE='https://app\\\\.ejemplo\\\\.test'\nAPP_HOST='app.ejemplo.test'\nPORTADA_HOST='portada.ejemplo.test'\nANON_KEY='%s'\n" "$PUERTO_KONG_FALSO" "$ANON_FALSA" > "$TMP/env"
cp "$INFRA"/frente/auth_estricta.plantilla "$MISAN_RAIZ/frente/"
: > "$TMP/ES_DE_PRUEBA"   # este primer sitio es de un entorno de prueba: pasa toda la API de entrada
frente_generar_sitio pruebas "$TMP/env" > "$TMP/sitio.caddy"
# El mismo entorno SIN la marca (real): solo las rutas de entrada que usa la app
mkdir -p "$TMP/real"
printf "API_HOST='localhost'\nPUERTO_KONG='%s'\nPUERTO_AVISOS='19481'\nCORS_ORIGINS_RE='https://app\\\\.ejemplo\\\\.test'\n" "$PUERTO_KONG_FALSO" > "$TMP/real/env"
frente_generar_sitio real "$TMP/real/env" | sed -e "s|^localhost {|http://127.0.0.1:${PUERTO_ESTRICTO} {|" -e "s|/srv/web/real|$TMP/raiz/web/real|g" > "$TMP/sitio_estricto.caddy"
# Para probar sin certificados: el mismo sitio, pero escuchando en HTTP local
# (y la app, en otro puerto, con su carpeta de archivos dentro de TMP en vez de /srv/web)
sed -e "s|^localhost {|http://127.0.0.1:${PUERTO_CADDY} {|" -e "s|^app\.ejemplo\.test {|http://127.0.0.1:${PUERTO_APP} {|" -e "s|^portada\.ejemplo\.test {|http://127.0.0.1:${PUERTO_PORTADA} {|" \
  -e "s|/srv/web/pruebas|$TMP/raiz/web/pruebas|g" -e "s|/var/log/misan|$TMP/registros|g" "$TMP/sitio.caddy" > "$TMP/sitio_http.caddy"
printf '{\n\tadmin off\n\tauto_https off\n}\nimport %s\nimport %s\n' "$TMP/sitio_http.caddy" "$TMP/sitio_estricto.caddy" > "$TMP/Caddyfile"
if ! "$CADDY" validate --config "$TMP/Caddyfile" --adapter caddyfile >/dev/null 2>&1; then echo "PRUEBA MAL: Caddy no valida el sitio generado"; "$CADDY" validate --config "$TMP/Caddyfile" --adapter caddyfile 2>&1 | tail -5; exit 1; fi
echo "PRUEBA bien: Caddy valida el sitio generado ($("$CADDY" version | cut -d' ' -f1))"

cat > "$TMP/arriba.py" <<PY
import http.server
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True
    def _r(self):
        n = int(self.headers.get("Content-Length") or 0)
        try:
            cuerpo = self.rfile.read(n)
        except Exception:
            cuerpo = b""
        b = ("ip=%s bytes=%d" % (self.headers.get("X-Misan-Ip"), len(cuerpo))).encode()
        if self.headers.get("X-Eco") is not None:
            b = ("%s %s" % (self.command, self.path)).encode()
        if self.path.startswith(("/rest/v1/rpc/", "/auth/v1/otp", "/auth/v1/verify", "/rest/v1/personas", "/auth/v1/token")) and self.headers.get("X-Eco") is None:
            b = ("%s %s|apikey=%s|auth=%s|ip=%s|cookie=%s|bytes=%d" % (self.command, self.path, self.headers.get("apikey"), self.headers.get("Authorization"), self.headers.get("X-Misan-Ip"), self.headers.get("Cookie"), len(cuerpo))).encode()
        try:
            self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
        except Exception:
            pass
    do_GET = do_POST = do_PUT = do_DELETE = _r
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", ${PUERTO_KONG_FALSO}), H).serve_forever()
PY
python3 -I "$TMP/arriba.py" 2>/dev/null & PIDS="$PIDS $!"
"$CADDY" run --config "$TMP/Caddyfile" --adapter caddyfile >"$TMP/caddy.log" 2>&1 & PIDS="$PIDS $!"
for _ in $(seq 1 30); do curl -s -o /dev/null "http://127.0.0.1:${PUERTO_CADDY}/auth/v1/health" && break; sleep 0.3; done

pedir() { curl -s -o "$TMP/out" -w '%{http_code}' "$@"; }
chequear() { # «qué» esperado real
  if [[ "$2" == "$3" ]]; then echo "PRUEBA bien: $1 ($3)"; else echo "PRUEBA MAL: $1 (esperado $2, salió $3)"; mal=1; fi
}

# 1) X-Misan-Ip falsa del cliente: debe llegar la real (aquí 127.0.0.1), nunca la falsa
pedir -H 'X-Misan-Ip: 203.0.113.99' "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x" >/dev/null
chequear "Caddy reemplaza la X-Misan-Ip que manda el cliente" "ip=127.0.0.1 bytes=0" "$(cat "$TMP/out")"

# 2) tamaños (KB de Caddy = 1000 bytes)
for tam in 255000 256001 307200 511000 512001; do head -c "$tam" /dev/zero > "$TMP/c$tam"; done
for ruta in rest auth; do
  chequear "/$ruta/v1: 255000 B pasa" 200 "$(pedir -X POST --data-binary @"$TMP/c255000" "http://127.0.0.1:${PUERTO_CADDY}/$ruta/v1/x")"
  chequear "/$ruta/v1: 256001 B recibe 413" 413 "$(pedir -X POST --data-binary @"$TMP/c256001" "http://127.0.0.1:${PUERTO_CADDY}/$ruta/v1/x")"
done
chequear "/storage/v1: un comprobante de 300 KB (307200 B, el tope del almacén) pasa" 200 "$(pedir -X POST --data-binary @"$TMP/c307200" "http://127.0.0.1:${PUERTO_CADDY}/storage/v1/object/capturas/x.jpg")"
chequear "/storage/v1: 511000 B pasa" 200 "$(pedir -X POST --data-binary @"$TMP/c511000" "http://127.0.0.1:${PUERTO_CADDY}/storage/v1/x")"
chequear "/storage/v1: 512001 B recibe 413" 413 "$(pedir -X POST --data-binary @"$TMP/c512001" "http://127.0.0.1:${PUERTO_CADDY}/storage/v1/x")"
chequear "sin cuerpo (GET) pasa" 200 "$(pedir "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x")"
chequear "cuerpo sin Content-Length (chunked) de 256001 B a /rest/v1 recibe 413" 413 "$(pedir -X POST -H 'Transfer-Encoding: chunked' --data-binary @"$TMP/c256001" "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x")"
chequear "preflight (OPTIONS) sigue contestándolo Caddy" 204 "$(pedir -X OPTIONS -H 'Origin: https://app.ejemplo.test' -H 'Access-Control-Request-Method: POST' "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x")"
chequear "lo que no es de la API da 404" 404 "$(pedir "http://127.0.0.1:${PUERTO_CADDY}/panel")"

# 3) Android App Links en el anfitrión de la app: /.well-known/assetlinks.json (assetlinks.sh + frente/app.plantilla)
APPU="http://127.0.0.1:${PUERTO_APP}"
mkdir -p "$MISAN_RAIZ/pruebas" "$MISAN_RAIZ/web/pruebas/app/actual"
cp "$TMP/env" "$MISAN_RAIZ/pruebas/.env"; : > "$MISAN_RAIZ/pruebas/compose.yml"
echo '<!doctype html><title>app</title>' > "$MISAN_RAIZ/web/pruebas/app/actual/index.html"
bash "$INFRA/assetlinks.sh" pruebas >"$TMP/al.txt" 2>&1; rc=$?
chequear "assetlinks.sh sin firma sale con 0" 0 "$rc"
chequear "assetlinks.sh sin firma lo dice en una línea" 1 "$(wc -l < "$TMP/al.txt")"
chequear "assetlinks sin firma: 404" 404 "$(pedir "$APPU/.well-known/assetlinks.json")"
chequear "la app sigue sirviendo su index (200)" 200 "$(pedir "$APPU/")"
bash "$INFRA/firma_android.sh" --asegurar >/dev/null 2>&1
HF=$(bash "$INFRA/firma_android.sh" --estado | sed 's/.*sha256=//')
bash "$INFRA/assetlinks.sh" pruebas >"$TMP/al.txt" 2>&1; rc=$?
chequear "assetlinks.sh con firma sale con 0" 0 "$rc"
c=$(curl -s -o "$TMP/al.json" -D "$TMP/al.h" -w '%{http_code}' "$APPU/.well-known/assetlinks.json")
chequear "assetlinks con firma: 200 sin redirección" 200 "$c"
chequear "assetlinks: Content-Type application/json" "application/json" "$(grep -i '^content-type:' "$TMP/al.h" | tr -d '\r' | awk '{print tolower($2)}' | sed 's/;.*//')"
chequear "assetlinks: Cache-Control max-age=300" "max-age=300" "$(grep -i '^cache-control:' "$TMP/al.h" | tr -d '\r' | awk '{print $2}')"
chequear "assetlinks: JSON válido con el paquete com.misanrd.misan" "com.misanrd.misan" "$(jq -r '.[0].target.package_name' "$TMP/al.json" 2>/dev/null)"
chequear "assetlinks: relación y espacio de nombres" "delegate_permission/common.handle_all_urls android_app" "$(jq -r '.[0].relation[0] + " " + .[0].target.namespace' "$TMP/al.json" 2>/dev/null)"
huella=$(jq -r '.[0].target.sha256_cert_fingerprints[0]' "$TMP/al.json" 2>/dev/null)
[[ "$huella" =~ ^([0-9A-F]{2}:){31}[0-9A-F]{2}$ ]] && echo "PRUEBA bien: assetlinks: huella con forma AA:BB:… (32 pares)" || { echo "PRUEBA MAL: assetlinks: huella «${huella:0:20}»"; mal=1; }
chequear "assetlinks: la huella es la del certificado de la firma" "$HF" "$(tr -d ':' <<< "$huella" | tr 'A-F' 'a-f')"
chequear "assetlinks: ni la contraseña ni la llave salieron por pantalla" 0 "$(cat "$TMP/al.txt" "$TMP/al.json" | grep -c "$(cat "$MISAN_RAIZ/firma/android/misan.clave")")"
chequear "la app sigue sirviendo su index tras publicar assetlinks (200)" 200 "$(pedir "$APPU/")"
# 4) Portada: proxy de la encuesta (frente/portada.plantilla), mismo origen, solo 4 rutas y solo POST
PU="http://127.0.0.1:${PUERTO_PORTADA}"
mkdir -p "$MISAN_RAIZ/web/pruebas/portada/actual/encuesta" "$MISAN_RAIZ/web/pruebas/android"
echo '<!doctype html><title>portada</title>' > "$MISAN_RAIZ/web/pruebas/portada/actual/index.html"
echo '<!doctype html><title>encuesta-estatica</title>' > "$MISAN_RAIZ/web/pruebas/portada/actual/encuesta/index.html"
echo '{"version":"0.0.0"}' > "$MISAN_RAIZ/web/pruebas/android/ultima.json"
head -c 8000 /dev/zero > "$TMP/e8000"; head -c 8001 /dev/zero > "$TMP/e8001"
chequear "portada: la llave falsa está en el sitio generado (así llega la anon)" 1 "$(grep -c "$ANON_FALSA" "$TMP/sitio.caddy" | awk '{print ($1>0)}')"
chequear "portada: el marcador de la anon no quedó sin sustituir" 0 "$(grep -c '__ANON__' "$TMP/sitio.caddy")"
for par in "rest/v1/rpc/encuesta_guardar:/rest/v1/rpc/encuesta_guardar" "rest/v1/rpc/encuesta_dejar_correo:/rest/v1/rpc/encuesta_dejar_correo" "auth/v1/otp:/auth/v1/otp" "auth/v1/verify:/auth/v1/verify"; do
  ext="${par%%:*}"; dest="${par#*:}"
  # sin Authorization del cliente (y con apikey, cookie, X-Misan-Ip falsos): Caddy pone los suyos
  c=$(pedir -X POST -H 'apikey: la-del-cliente' -H 'Cookie: sesion=1' -H 'X-Misan-Ip: 203.0.113.99' --data-binary 'x' "$PU/encuesta/api/$ext")
  chequear "portada POST /encuesta/api/$ext sin Authorization llega a $dest con la anon como apikey y Bearer, IP real, sin cookie" \
    "POST $dest|apikey=$ANON_FALSA|auth=Bearer $ANON_FALSA|ip=127.0.0.1|cookie=None|bytes=1" "$(cat "$TMP/out")"
  chequear "portada POST /encuesta/api/$ext: 200" 200 "$c"
  # con Authorization de la persona: se respeta; la apikey sigue siendo la anon
  c=$(pedir -X POST -H 'Authorization: Bearer token-de-la-persona' -H 'apikey: la-del-cliente' --data-binary 'xy' "$PU/encuesta/api/$ext")
  chequear "portada POST /encuesta/api/$ext con Authorization del cliente: se respeta y apikey es la anon" \
    "POST $dest|apikey=$ANON_FALSA|auth=Bearer token-de-la-persona|ip=127.0.0.1|cookie=None|bytes=2" "$(cat "$TMP/out")"
  chequear "portada GET /encuesta/api/$ext da 404" 404 "$(pedir "$PU/encuesta/api/$ext")"
  chequear "portada PUT /encuesta/api/$ext da 404" 404 "$(pedir -X PUT --data-binary x "$PU/encuesta/api/$ext")"
  chequear "portada OPTIONS /encuesta/api/$ext da 404 (sin CORS)" 404 "$(pedir -X OPTIONS -H 'Origin: https://app.ejemplo.test' -H 'Access-Control-Request-Method: POST' "$PU/encuesta/api/$ext")"
  chequear "portada POST /encuesta/api/$ext: 8000 B pasa" 200 "$(pedir -X POST --data-binary @"$TMP/e8000" "$PU/encuesta/api/$ext")"
  chequear "portada POST /encuesta/api/$ext: 8001 B recibe 413" 413 "$(pedir -X POST --data-binary @"$TMP/e8001" "$PU/encuesta/api/$ext")"
done
chequear "portada: cuerpo chunked de 8001 B recibe 413" 413 "$(pedir -X POST -H 'Transfer-Encoding: chunked' --data-binary @"$TMP/e8001" "$PU/encuesta/api/auth/v1/otp")"
# Caddy normaliza la ruta (%72 -> r, // -> /, %2f -> /) ANTES de casar: lo que entra por una forma «rara» de una ruta permitida sale
# siempre con la ruta limpia exacta hacia Kong (nunca otra cosa).
for ruta in /encuesta/api/%72est/v1/rpc/encuesta_guardar /encuesta/api//rest/v1/rpc/encuesta_guardar /encuesta/api/rest%2fv1/rpc/encuesta_guardar; do
  chequear "portada POST $ruta sale hacia Kong con la ruta limpia" "POST /rest/v1/rpc/encuesta_guardar|apikey=$ANON_FALSA|auth=Bearer $ANON_FALSA|ip=127.0.0.1|cookie=None|bytes=1" \
    "$(pedir -X POST --path-as-is --data-binary x "$PU$ruta" >/dev/null; cat "$TMP/out")"
done
# cabeceras de la respuesta
curl -s -o /dev/null -D "$TMP/p.h" -X POST -H 'Origin: https://app.ejemplo.test' --data-binary x "$PU/encuesta/api/auth/v1/otp"
chequear "portada: respuesta con Cache-Control no-store" "no-store" "$(grep -i '^cache-control:' "$TMP/p.h" | tr -d '\r' | awk '{print $2}')"
chequear "portada: respuesta sin cabeceras CORS" 0 "$(grep -ci '^access-control-' "$TMP/p.h")"
chequear "portada: respuesta con la CSP frame-ancestors 'none'" "frame-ancestors 'none'" "$(grep -i '^content-security-policy:' "$TMP/p.h" | tr -d '\r' | cut -d' ' -f2-)"
# lo que NO debe llegar a Kong ni al file_server
for ruta in /encuesta/api/rest/v1/personas /encuesta/api/rest/v1/rpc/otra_funcion /encuesta/api/auth/v1/token /encuesta/api/auth/v1/admin/users \
  /encuesta/api/auth/v1/verify/ /encuesta/api/auth/v1/otpx /encuesta/api/rest/v1/rpc/encuesta_guardar/x /encuesta/api/ /encuesta/api \
  /encuesta/api/index.html /encuesta/api/storage/v1/object/x /encuesta/api/../rest/v1/personas /encuesta/Api/auth/v1/otp /encuesta/API/auth/v1/otp \
  /encuesta/api/auth/v1/otp%2f /encuesta/api/auth/v1/otp%2fx; do
  chequear "portada POST $ruta da 404" 404 "$(pedir -X POST --path-as-is --data-binary x "$PU$ruta")"
  chequear "portada GET $ruta da 404" 404 "$(pedir --path-as-is "$PU$ruta")"
done
chequear "portada: POST con query ?x=1 a una ruta válida pasa y conserva la ruta" "POST /auth/v1/otp?x=1|apikey=$ANON_FALSA|auth=Bearer $ANON_FALSA|ip=127.0.0.1|cookie=None|bytes=1" "$(pedir -X POST --data-binary x "$PU/encuesta/api/auth/v1/otp?x=1" >/dev/null; cat "$TMP/out")"
# lo demás de la portada sigue igual
chequear "portada: /encuesta/ sirve el estático" "<!doctype html><title>encuesta-estatica</title>" "$(pedir "$PU/encuesta/" >/dev/null; cat "$TMP/out")"
chequear "portada: /encuesta/ responde 200" 200 "$(pedir "$PU/encuesta/")"
chequear "portada: / sirve la portada" "<!doctype html><title>portada</title>" "$(pedir "$PU/" >/dev/null; cat "$TMP/out")"
# Páginas en otros idiomas: un index.html por carpeta; sin barra redirige; el HTML no se guarda sin revalidar.
PT="$MISAN_RAIZ/web/pruebas/portada/actual"
for d in en fr en/encuesta fr/encuesta en/terminos fr/terminos en/privacidad fr/privacidad terminos privacidad; do
  mkdir -p "$PT/$d"; echo "<!doctype html><title>$d</title>" > "$PT/$d/index.html"
done
for d in en fr en/encuesta fr/encuesta en/terminos fr/terminos en/privacidad fr/privacidad terminos privacidad encuesta ""; do
  r="/${d:+$d/}"
  c=$(curl -s -o "$TMP/out" -D "$TMP/p.h" -w '%{http_code}' "$PU$r")
  esperado="${d:-portada}"; [[ "$d" != encuesta ]] || esperado="encuesta-estatica"
  chequear "portada: $r sirve su index.html con no-cache" "200|<!doctype html><title>$esperado</title>|no-cache" "$c|$(cat "$TMP/out")|$(grep -i '^cache-control:' "$TMP/p.h" | tr -d '\r' | awk '{print $2}')"
  [[ -n "$d" ]] || continue
  chequear "portada: /$d sin barra redirige a /$d/" "308|$PU/$d/" "$(curl -s -o /dev/null -w '%{http_code}|%{redirect_url}' "$PU/$d")"
done
chequear "portada: POST /en/encuesta/api/auth/v1/otp no llega a Kong (la encuesta usa /encuesta/api/)" 0 "$(pedir -X POST --data-binary x "$PU/en/encuesta/api/auth/v1/otp" >/dev/null; grep -c 'apikey=' "$TMP/out")"
chequear "portada: /ahora-no-existe da 404" 404 "$(pedir "$PU/no-existe.txt")"
chequear "portada: /android/ultima.json sigue (200)" 200 "$(pedir "$PU/android/ultima.json")"
chequear "portada: /android/otra-cosa sigue en 404" 404 "$(pedir "$PU/android/otra-cosa")"
chequear "portada: /android sin barra sigue en 404" 404 "$(pedir "$PU/android")"
chequear "portada: la API del frente no cambió (/rest/v1/x en el anfitrión de la API)" "ip=127.0.0.1 bytes=0" "$(pedir "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x" >/dev/null; cat "$TMP/out")"
chequear "portada: la anon no salió en el registro de Caddy" 0 "$(grep -c "$ANON_FALSA" "$TMP/caddy.log")"

# 5) 404 propio, tipos de los archivos sueltos, HSTS y registro de accesos
HSTS="max-age=31536000; includeSubDomains"
cab() { grep -i "^$1:" "$TMP/h" | tr -d '\r' | sed 's/^[^:]*: *//'; }
ver() { curl -s -o "$TMP/out" -D "$TMP/h" -w '%{http_code}' "$@"; }
chequear "404 sin 404.html publicada: vacío como antes" "404|0" "$(ver "$PU/no-existe")|$(wc -c < "$TMP/out" | tr -d ' ')"
chequear "404 sin 404.html: conserva HSTS" "$HSTS" "$(cab Strict-Transport-Security)"
echo '<!doctype html><title>no-encontrada</title>' > "$PT/404.html"
for r in /no-existe /no/existe/ /falta.3fa9c2b1.css /android /android/otra-cosa /android/MiSan-9.9.9-9.apk /encuesta/api/x /robots.txt /site.webmanifest /favicon.ico; do
  c=$(ver "$PU$r")
  chequear "404 propio en $r (estado, página, no-cache, html, HSTS)" \
    "404|<!doctype html><title>no-encontrada</title>|no-cache|text/html; charset=utf-8|$HSTS" \
    "$c|$(cat "$TMP/out")|$(cab Cache-Control)|$(cab Content-Type)|$(cab Strict-Transport-Security)"
done
chequear "404 propio también para un POST fuera del proxy" 404 "$(pedir -X POST --data-binary x "$PU/encuesta/api/rest/v1/personas")"
chequear "portada: 413 sigue siendo 413 (no la página 404)" 413 "$(pedir -X POST --data-binary @"$TMP/e8001" "$PU/encuesta/api/auth/v1/otp")"
for par in "robots.txt|text/plain; charset=utf-8" "sitemap.xml|application/xml; charset=utf-8" "site.webmanifest|application/manifest+json" \
           "favicon.ico|image/x-icon" "apple-touch-icon.png|image/png"; do
  r="${par%%|*}"; echo x > "$PT/$r"
  chequear "portada: /$r con su tipo" "200|${par#*|}" "$(ver "$PU/$r")|$(cab Content-Type)"
done
chequear "HSTS en la portada" "$HSTS" "$(ver "$PU/" >/dev/null; cab Strict-Transport-Security)"
chequear "HSTS en la app" "$HSTS" "$(ver "$APPU/" >/dev/null; cab Strict-Transport-Security)"
chequear "HSTS en la API" "$HSTS" "$(ver "http://127.0.0.1:${PUERTO_CADDY}/rest/v1/x" >/dev/null; cab Strict-Transport-Security)"

REG="$TMP/registros/pruebas/accesos.log"
: > "$TMP/antes"; [[ ! -f "$REG" ]] || cp "$REG" "$TMP/antes"
curl -s -o /dev/null -A 'Navegador inventado' -H 'Referer: https://buscador.example/algo?q=secreto' -H 'Cookie: c=1' "$PU/en/?utm_source=volante&correo=nadie%40ejemplo.test"
curl -s -o /dev/null -A 'Navegador inventado' "$PU/estilo.css"
curl -s -o /dev/null -A 'Navegador inventado' "$APPU/"
sleep 1
tail -n +"$(($(wc -l < "$TMP/antes") + 1))" "$REG" > "$TMP/nuevas"
chequear "registro: solo las 2 cargas de página (ni el css)" 2 "$(wc -l < "$TMP/nuevas" | tr -d ' ')"
chequear "registro: portada con ruta sin parámetros, utm, referente sin ruta y agente" \
  'portada|/en/|volante|https://buscador.example|Navegador inventado|127.0.0.1|200' \
  "$(head -n1 "$TMP/nuevas" | jq -r '[.sitio, .ruta, .utm, (.ref|if type=="array" then .[0] else . end), (.agente|if type=="array" then .[0] else . end), .ip, .status] | map(tostring) | join("|")')"
chequear "registro: la app se anota como app" 'app|/' "$(tail -n1 "$TMP/nuevas" | jq -r '.sitio + "|" + .ruta')"
chequear "registro: sin parámetros, cookies ni cabeceras" 0 "$(grep -cE 'secreto|correo|nadie|Cookie|"request"|resp_headers' "$TMP/nuevas")"
chequear "registro: ninguna carga de página salió por el registro normal de Caddy" 0 "$(grep -c 'Navegador inventado' "$TMP/caddy.log")"

# 5) Entorno real (sin ES_DE_PRUEBA): de /auth/v1 solo lo que usa la app
EU="http://127.0.0.1:${PUERTO_ESTRICTO}"
eco() { curl -s -o "$TMP/out" -w '%{http_code}' -H 'X-Eco: 1' --path-as-is "$@"; }
UUID=11111111-2222-3333-4444-555555555555
for par in "POST /auth/v1/otp" "POST /auth/v1/verify" "POST /auth/v1/token?grant_type=refresh_token" "POST /auth/v1/logout?scope=local" \
  "GET /auth/v1/user" "GET /auth/v1/health" "POST /auth/v1/factors" "DELETE /auth/v1/factors/$UUID" \
  "POST /auth/v1/factors/$UUID/challenge" "POST /auth/v1/factors/$UUID/verify" "POST /rest/v1/rpc/x" "POST /storage/v1/object/fotos/x"; do
  read -r m r <<< "$par"
  chequear "real: $par pasa" "200 $par" "$(eco -X "$m" "$EU$r") $(cat "$TMP/out")"
done
for par in "POST /auth/v1/signup" "POST /auth/v1/token?grant_type=password" "POST /auth/v1/token" \
  "POST /auth/v1/token?grant_type=refresh_token&grant_type=password" "POST /auth/v1/token?grant_type=password&grant_type=refresh_token" \
  "POST /auth/v1/recover" "PUT /auth/v1/user" "POST /auth/v1/magiclink" "POST /auth/v1/resend" "GET /auth/v1/admin/users" \
  "POST /auth/v1/SIGNUP" "POST /Auth/v1/signup" "POST //auth/v1/signup" "POST /auth/v1/%73ignup" "POST /rest/v1/..%2f..%2fauth/v1/signup"; do
  read -r m r <<< "$par"
  chequear "real: $par queda fuera" 404 "$(eco -X "$m" "$EU$r")"
done
chequear "real: refresco con cuerpo de formulario queda fuera" 404 "$(eco -X POST -H 'Content-Type: application/x-www-form-urlencoded' --data 'grant_type=password' "$EU/auth/v1/token?grant_type=refresh_token")"
chequear "real: una ruta rara sale hacia Kong ya limpia" "200 POST /auth/v1/otp" "$(eco -X POST "$EU/auth/v1/signup/..%2fotp") $(cat "$TMP/out")"
for par in "POST /auth/v1/signup" "POST /auth/v1/token?grant_type=password" "POST /auth/v1/recover" "PUT /auth/v1/user"; do
  read -r m r <<< "$par"
  chequear "pruebas: $par sigue pasando" 200 "$(eco -X "$m" "http://127.0.0.1:${PUERTO_CADDY}$r")"
done

exit "$mal"
