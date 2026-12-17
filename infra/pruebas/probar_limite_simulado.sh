#!/usr/bin/env bash
# Prueba local de lib/probar_limite.py contra un «Kong de mentira» (sin Docker). Este simulador copia el
# CONTRATO del complemento (contador por minuto natural y por valor de X-Misan-Ip; 403 de /api/mcp hasta el límite
# y 429 después), pero NO es Kong: lo que sí prueba es la lógica de la prueba (que detecte un límite que
# funciona, uno que no existe, uno que se comparte entre visitantes y uno de otro valor).
#   bash infra/pruebas/probar_limite_simulado.sh
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROBAR="$AQUI/../lib/probar_limite.py"
TMP=$(mktemp -d)
trap 'kill "${PID:-0}" 2>/dev/null; rm -rf "$TMP"' EXIT
mal=0

cat > "$TMP/falso_kong.py" <<'PY'
import http.server, sys, time
modo, limite, puerto = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
cuentas = {}
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True
    def do_GET(self):
        minuto = int(time.time() // 60)
        clave = "todos" if modo == "compartido" else self.headers.get("X-Misan-Ip", "-")
        k = (minuto, clave)
        cuentas[k] = cuentas.get(k, 0) + 1
        usado = cuentas[k] - 1                      # lo que había antes de esta petición
        frenar = modo != "sin_limite" and usado >= (limite if modo != "temprano" else limite - 5)
        cod, cuerpo = (429, b'{"message":"API rate limit exceeded"}') if frenar else (403, b'{"message":"Access is forbidden."}')
        if modo == "ruta_mala":
            cod, cuerpo = 502, b"{}"
        self.send_response(cod); self.send_header("Content-Length", str(len(cuerpo))); self.end_headers(); self.wfile.write(cuerpo)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", puerto), H).serve_forever()
PY

probar() { # modo límite puerto «texto-esperado» «qué»
  python3 -I "$TMP/falso_kong.py" "$1" "$2" "$3" & PID=$!
  sleep 1
  local sal
  sal=$(python3 -I "$PROBAR" "$3" "$2" --sin-espera)
  kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null
  echo "$sal" | sed 's/^/    /'
  if grep -qF -- "$4" <<< "$sal"; then echo "PRUEBA bien: $5"; else echo "PRUEBA MAL: $5 (no apareció: $4)"; mal=1; fi
}

probar normal 120 18211 "ok|límite por visitante: pasaron 120 peticiones seguidas" "límite que funciona: pasan 120 y desde la 121 todo es 429"
probar normal 120 18212 "ok|límite por visitante: otra dirección, justo después, siguió pasando" "otra dirección sigue pasando"
probar sin_limite 120 18213 "falla|límite: tras 135 peticiones del mismo visitante NO hubo ningún 429" "sin límite: la prueba FALLA"
probar compartido 120 18214 "falla|límite: el primer 429 llegó en la petición n.º 21," "cupo compartido entre visitantes (hasta con el calentamiento de 100): la prueba FALLA"
probar compartido 1000 18217 "falla|límite: otra dirección distinta también fue frenada" "cupo compartido entre visitantes (la otra dirección también frenada): la prueba FALLA"
probar temprano 120 18215 "falla|límite: el primer 429 llegó en la petición n.º 116" "límite que corta antes de lo configurado: FALLA"
probar ruta_mala 120 18216 "falla|límite: /api/mcp respondió 502" "ruta que no responde 403/429: FALLA"
# Nadie escucha: sin respuesta (código 0)
sal=$(python3 -I "$PROBAR" 18299 50 --sin-espera)
if grep -qF "falla|límite: /api/mcp respondió 0" <<< "$sal"; then echo "PRUEBA bien: Kong sin responder: FALLA claro"; else echo "PRUEBA MAL: Kong sin responder: $sal"; mal=1; fi
exit "$mal"
