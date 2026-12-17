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
PUERTO_CADDY=18480; PUERTO_KONG_FALSO=19480

# El sitio de verdad, generado con las mismas funciones que usa crear_entorno.sh
export MISAN_RAIZ="$TMP/raiz"
mkdir -p "$MISAN_RAIZ/frente"
cp "$INFRA"/frente/*.plantilla "$MISAN_RAIZ/frente/"
# shellcheck source=../lib/comun.sh
source "$INFRA/lib/comun.sh"
# shellcheck source=../lib/frente.sh
source "$INFRA/lib/frente.sh"
printf "API_HOST='localhost'\nPUERTO_KONG='%s'\nPUERTO_AVISOS='19481'\nCORS_ORIGINS_RE='https://app\\\\.ejemplo\\\\.test'\n" "$PUERTO_KONG_FALSO" > "$TMP/env"
frente_generar_sitio pruebas "$TMP/env" > "$TMP/sitio.caddy"
# Para probar sin certificados: el mismo sitio, pero escuchando en HTTP local
sed "s|^localhost {|http://127.0.0.1:${PUERTO_CADDY} {|" "$TMP/sitio.caddy" > "$TMP/sitio_http.caddy"
printf '{\n\tadmin off\n\tauto_https off\n}\nimport %s\n' "$TMP/sitio_http.caddy" > "$TMP/Caddyfile"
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
        try:
            self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
        except Exception:
            pass
    do_GET = do_POST = do_PUT = _r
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
exit "$mal"
