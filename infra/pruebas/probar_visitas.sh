#!/usr/bin/env bash
# Prueba local de visitas.py con un registro INVENTADO (direcciones de documentación, dominios .example) y una base de
# mentira: robots, utm, referentes, dos días (hora de Santo Domingo), rutas en/fr, poda y envío. Sin Docker ni red.
#   bash infra/pruebas/probar_visitas.sh
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
V="$AQUI/../visitas.py"
TMP=$(mktemp -d)
PID=""
trap '[[ -z "$PID" ]] || kill "$PID" 2>/dev/null; rm -rf "$TMP"' EXIT
mal=0
chequear() { if [[ "$2" == "$3" ]]; then echo "PRUEBA bien: $1 ($3)"; else echo "PRUEBA MAL: $1 (esperado $2, salió $3)"; mal=1; fi; }
export MISAN_RAIZ="$TMP/raiz"
PUERTO=19490
mkdir -p "$MISAN_RAIZ/pruebas" "$MISAN_RAIZ/registros/pruebas"
printf "API_HOST='api.ejemplo.test'\nAPP_HOST='app.ejemplo.test'\nPORTADA_HOST='ejemplo.test'\nPORTADA_ALIAS='www.ejemplo.test'\nPUERTO_KONG='%s'\nSERVICE_ROLE_KEY='llave-inventada'\n" "$PUERTO" > "$MISAN_RAIZ/pruebas/.env"
REG="$MISAN_RAIZ/registros/pruebas"
python3 -I - "$REG" <<'PY'
import json, sys, datetime as d
sd = d.timezone(d.timedelta(hours=-4))
hoy = d.datetime.now(sd).date()
def ts(dias, h, m=0):
    return d.datetime.combine(hoy - d.timedelta(days=dias), d.time(h, m), sd).timestamp()
NAV = "Mozilla/5.0 (inventado) Firefox/1"
def l(ruta, dias=1, hora=12, sitio="portada", status=200, utm="", ref="", agente=NAV, ip="198.51.100.1", minuto=0):
    return json.dumps({"ts": ts(dias, hora, minuto), "status": status, "sitio": sitio, "ruta": ruta, "utm": utm, "ref": ref,
                       "agente": [agente] if agente else None, "ip": ip})
ayer = [l("/"), l("/index.html"), l("/", ip="198.51.100.2"),
        l("/en/", utm="Volante", ref="https://buscador.example"),
        l("/fr/terminos/", ref="https://www.redsocial.example"),
        l("/", ref="https://www.ejemplo.test"), l("/", ref="https://app.ejemplo.test"),
        l("/", sitio="app"), l("/", sitio="app", ref="https://ejemplo.test"),
        l("/pagina.html", hora=23, minuto=59), l("/" + "a" * 300 + "/")]
fuera = [l("/", agente="Googlebot/2.1"), l("/", agente="Mozilla/5.0 HeadlessChrome/1"), l("/", agente="curl/8.0"),
         l("/", agente="misan-ci"), l("/", agente="WhatsApp/2.23"), l("/", agente="facebookexternalhit/1.1"), l("/", agente=""),
         l("/", status=404), l("/", status=304), l("/estilo.css"), l("/otra", sitio="app"), l("/", dias=2), "no es json"]
cubot = [l("/cubot.html", agente="Mozilla/5.0 (Linux; CUBOT X1) Mobile")]
hoy_ = [l("/", dias=0, hora=0, minuto=1)]
open(sys.argv[1] + "/accesos-viejo-de-ayer.log", "w").write("\n".join(ayer[:5]) + "\n")
open(sys.argv[1] + "/accesos.log", "w").write("\n".join(ayer[5:] + fuera + cubot + hoy_) + "\n")
open(sys.argv[1] + "/accesos-2000.log", "w").write(ayer[0] + "\n")
PY
touch -d '8 days ago' "$REG/accesos-2000.log"
filas=$(python3 -I "$V" pruebas --seco)
q() { jq -r "$1" <<< "$filas"; }
chequear "poda: se borra lo que tiene más de 6 días" no "$([[ -e "$REG/accesos-2000.log" ]] && echo si || echo no)"
chequear "solo ayer" 1 "$(q '[.[].dia] | unique | length')"
chequear "cargas contadas (sin robots, pruebas, 404, 304, css ni rutas de la app)" 12 "$(q '[.[].visitas] | add')"
chequear "portada «/» directo: 5 visitas (con /index.html y referentes propios), 2 personas" "5|2" "$(q '.[] | select(.sitio=="portada" and .ruta=="/" and .origen=="directo") | "\(.visitas)|\(.personas)"')"
chequear "app «/»: 2 visitas, 1 persona, español, directo" "2|1|es|directo" "$(q '.[] | select(.sitio=="app") | "\(.visitas)|\(.personas)|\(.idioma)|\(.origen)"')"
chequear "en/: idioma en y utm_source por encima del referente" "en|volante" "$(q '.[] | select(.ruta=="/en/") | "\(.idioma)|\(.origen)"')"
chequear "fr/: idioma fr y dominio sin www" "fr|redsocial.example" "$(q '.[] | select(.ruta=="/fr/terminos/") | "\(.idioma)|\(.origen)"')"
chequear "rutas de máximo 120 letras" 120 "$(q '[.[].ruta | length] | max')"
chequear "un teléfono CUBOT no es un robot" 1 "$(q '[.[] | select(.ruta=="/cubot.html")] | length')"
chequear "en las filas no hay IP ni agente" 0 "$(grep -cE '198\.51|Mozilla' <<< "$filas")"
chequear "las filas llevan exactamente los campos de anotar_visitas" "dia,idioma,origen,personas,ruta,sitio,visitas" "$(q '.[0] | keys | join(",")')"
chequear "--hoy añade el día de hoy" 2 "$(python3 -I "$V" pruebas --seco --hoy | jq '[.[].dia] | unique | length')"

# Base de mentira: guarda lo recibido; con el archivo «sin_rpc» contesta como PostgREST cuando la función no existe.
cat > "$TMP/base.py" <<PY
import http.server, json, os
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        cuerpo = self.rfile.read(int(self.headers["Content-Length"]))
        if os.path.exists("$TMP/sin_rpc"):
            c, b = 404, json.dumps({"code": "PGRST202"}).encode()
        else:
            open("$TMP/recibido", "w").write("%s %s %s\n%s" % (self.path, self.headers["apikey"], self.headers["Authorization"], cuerpo.decode()))
            c, b = 200, b"1"
        self.send_response(c); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", $PUERTO), H).serve_forever()
PY
python3 -I "$TMP/base.py" & PID=$!
sleep 1
sal=$(python3 -I "$V" pruebas); rc=$?
chequear "envío: sale con 0" 0 "$rc"
chequear "envío: a la RPC con la llave de servicio" "/rest/v1/rpc/anotar_visitas llave-inventada Bearer llave-inventada" "$(head -n1 "$TMP/recibido")"
chequear "envío: cuerpo p_filas con las mismas filas" "$(jq -S . <<< "$filas")" "$(tail -n +2 "$TMP/recibido" | jq -S .p_filas)"
chequear "envío: ni la llave ni IP en lo que imprime" 0 "$(grep -cE 'llave-inventada|198\.51' <<< "$sal")"
touch "$TMP/sin_rpc"
sal=$(python3 -I "$V" pruebas); rc=$?
chequear "sin la función en la base: termina bien avisando" "0|1" "$rc|$(grep -c '^AVISO' <<< "$sal")"
exit "$mal"
