#!/usr/bin/env python3
"""Visitas sin cookies ni terceros: resume el registro de accesos del frente y lo manda a la base.

    visitas.py <entorno> [--hoy] [--seco]

Lee <raíz>/registros/<entorno>/accesos*.log (lo escribe el Caddy del frente con solo estos campos: ts, status, sitio,
ruta, utm, ref, agente, ip), resume AYER (con --hoy, además lo que va de HOY) por día de Santo Domingo, sitio, ruta,
idioma y origen, y lo manda a public.anotar_visitas(p_filas) por Kong en 127.0.0.1 con la llave de servicio del .env.
Reenviar un día reemplaza lo que había (lo hace la función). La IP solo se usa en memoria para contar «personas»
(sha256 de ip + agente + día + una sal que no se guarda); ni ella ni el agente salen de aquí.

--seco: no manda nada, imprime las filas en JSON. Solo biblioteca estándar. No imprime secretos.
Borra además los registros con más de 6 días (así nada pasa de 7).
"""
import glob
import hashlib
import ipaddress
import json
import os
import re
import secrets
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit

SANTO_DOMINGO = timezone(timedelta(hours=-4))  # sin horario de verano
DIAS_DE_REGISTRO = 6
MAX_RUTA = 120
MAX_ORIGEN = 100
MAX_FILAS = 5000

# Robots conocidos, herramientas y las pruebas propias (misan-*). «(?<!cu)bot»: hay teléfonos «Cubot».
ROBOTS = re.compile(
    r"(?<!cu)bot|crawl|spider|slurp|^whatsapp/|facebookexternalhit|facebookcatalog|meta-external|bingpreview|preview"
    r"|headless|lighthouse|pagespeed|pingdom|uptime|monitor|scan|zgrab|censys|expanse|playwright|puppeteer|selenium"
    r"|phantomjs|google-inspectiontool|curl|wget|python|go-http-client|java/|okhttp|node-fetch|axios|undici|libwww"
    r"|httpclient|postman|misan", re.IGNORECASE)


def leer_env(archivo):
    """El .env del entorno sin ejecutarlo: CLAVE='valor'."""
    env = {}
    with open(archivo, encoding="utf-8") as f:
        for linea in f:
            m = re.match(r"([A-Z0-9_]+)=(.*)$", linea.rstrip("\n"))
            if m:
                env[m.group(1)] = m.group(2).strip("'")
    return env


def sin_www(host):
    return host[4:] if host.startswith("www.") else host


def hosts_propios(env):
    nombres = set()
    for clave in ("API_HOST", "APP_HOST", "APP_ALIAS", "PORTADA_HOST", "PORTADA_ALIAS"):
        for n in env.get(clave, "").split(","):
            if n.strip():
                nombres.add(sin_www(n.strip().lower()))
    return nombres


def es_ip(texto):
    try:
        ipaddress.ip_address(texto)
        return True
    except ValueError:
        return False


def origen_de(utm, ref, propios):
    """utm_source si viene; si no, el dominio de quien refiere sin «www.»; propio o vacío: «directo»."""
    if isinstance(utm, str) and "@" not in utm and "%40" not in utm and not es_ip(utm):
        limpio = re.sub(r"[^a-z0-9._ -]", "", utm.lower()).strip()[:MAX_ORIGEN]
        if limpio:
            return limpio
    if isinstance(ref, str) and ref:
        try:
            host = (urlsplit(ref).hostname or "").lower().rstrip(".")
        except ValueError:
            host = ""
        host = sin_www(host)
        if host and not es_ip(host) and host not in propios and re.fullmatch(r"[\w.-]+", host):
            return host[:MAX_ORIGEN]
    return "directo"


def pagina(entrada, propios):
    """(día, sitio, ruta, idioma, origen, ip, agente) si la línea es una carga de página de una persona; si no, None."""
    sitio, ruta, agente, ts = entrada.get("sitio"), entrada.get("ruta"), entrada.get("agente"), entrada.get("ts")
    if entrada.get("status") != 200 or sitio not in ("portada", "app"):
        return None
    if not isinstance(ruta, str) or not ruta.startswith("/") or not isinstance(ts, (int, float)):
        return None
    if isinstance(agente, list):
        agente = agente[0] if agente else ""
    if not isinstance(agente, str) or not agente.strip() or ROBOTS.search(agente):
        return None
    ruta = ruta.split("?", 1)[0].split("#", 1)[0]
    if sitio == "app":
        if ruta != "/":  # la app es una sola página: «/» una vez por carga
            return None
        idioma = "es"
    else:
        if ruta.endswith("/index.html"):
            ruta = ruta[: -len("index.html")]
        if not (ruta.endswith("/") or ruta.endswith(".html")):
            return None
        m = re.match(r"/(en|fr)(/|$)", ruta)
        idioma = m.group(1) if m else "es"
    ref = entrada.get("ref")
    ref = ref[0] if isinstance(ref, list) and ref else ref
    dia = datetime.fromtimestamp(ts, SANTO_DOMINGO).date().isoformat()
    origen = origen_de(entrada.get("utm"), ref, propios)
    return dia, sitio, ruta[:MAX_RUTA], idioma, origen, str(entrada.get("ip") or ""), agente


def resumir(lineas, dias, propios):
    sales = {d: secrets.token_bytes(32) for d in dias}  # solo en memoria: sin ella la huella no se puede rehacer
    grupos = {}
    for linea in lineas:
        try:
            entrada = json.loads(linea.strip("\0 \r\n"))
        except ValueError:
            continue
        p = pagina(entrada, propios) if isinstance(entrada, dict) else None
        if p is None or p[0] not in sales:
            continue
        dia, sitio, ruta, idioma, origen, ip, agente = p
        huella = hashlib.sha256(sales[dia] + "\0".join((ip, agente, dia)).encode("utf-8", "replace")).digest()
        g = grupos.setdefault((dia, sitio, ruta, idioma, origen), [0, set()])
        g[0] += 1
        g[1].add(huella)
    filas = [{"dia": k[0], "sitio": k[1], "ruta": k[2], "idioma": k[3], "origen": k[4],
              "visitas": v[0], "personas": len(v[1])} for k, v in sorted(grupos.items())]
    if len(filas) > MAX_FILAS:  # alguien inventando rutas u orígenes: se guardan las más vistas
        filas = sorted(filas, key=lambda f: -f["visitas"])[:MAX_FILAS]
    return filas


def leer_registros(carpeta):
    for archivo in sorted(glob.glob(os.path.join(carpeta, "accesos*.log"))):
        try:
            with open(archivo, encoding="utf-8", errors="replace") as f:
                yield from f
        except FileNotFoundError:
            continue  # Caddy lo rotó mientras tanto
        except OSError as e:
            sys.exit("ERROR: no se pudo leer un registro de accesos (%s)" % e.strerror)


def podar(carpeta, ahora):
    """Nada de más de 7 días: se borran los archivos cuya última escritura tiene más de 6."""
    for archivo in glob.glob(os.path.join(carpeta, "accesos*.log*")):
        try:
            if ahora - os.stat(archivo).st_mtime > DIAS_DE_REGISTRO * 86400:
                os.remove(archivo)
        except OSError:
            pass


def mandar(env, filas):
    """0 bien (o la función aún no existe) · 1 falló."""
    llave = env.get("SERVICE_ROLE_KEY", "")
    pedido = urllib.request.Request(
        "http://127.0.0.1:%d/rest/v1/rpc/anotar_visitas" % int(env.get("PUERTO_KONG", "8000")),
        data=json.dumps({"p_filas": filas}).encode("utf-8"), method="POST",
        headers={"apikey": llave, "Authorization": "Bearer " + llave, "Content-Type": "application/json"})
    directo = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with directo.open(pedido, timeout=60):
            pass
    except urllib.error.HTTPError as e:
        try:
            codigo = json.loads(e.read().decode("utf-8", "replace")).get("code", "")
        except (ValueError, AttributeError):
            codigo = ""
        if e.code == 404 and codigo == "PGRST202":
            print("AVISO: la base todavía no tiene anotar_visitas (falta subir la migración); no se anotó nada")
            return 0
        print("ERROR: la base respondió %d %s al anotar las visitas" % (e.code, re.sub(r"[^A-Za-z0-9]", "", str(codigo))))
        return 1
    except OSError:
        print("ERROR: no se pudo hablar con la base para anotar las visitas")
        return 1
    print("visitas anotadas: %d fila(s)" % len(filas))
    return 0


def main(args):
    opciones = [a for a in args if a.startswith("--")]
    resto = [a for a in args if not a.startswith("--")]
    if len(resto) != 1 or not re.fullmatch(r"[a-z][a-z0-9-]{1,20}", resto[0]) or set(opciones) - {"--hoy", "--seco"}:
        print("uso: visitas.py <entorno> [--hoy] [--seco]", file=sys.stderr)
        return 2
    raiz = os.environ.get("MISAN_RAIZ") or "/opt/misan"
    try:
        env = leer_env(os.path.join(raiz, resto[0], ".env"))
    except OSError:
        print("ERROR: no existe el entorno «%s»" % resto[0], file=sys.stderr)
        return 1
    carpeta = os.path.join(raiz, "registros", resto[0])
    podar(carpeta, time.time())
    hoy = datetime.now(SANTO_DOMINGO).date()
    dias = [(hoy - timedelta(days=1)).isoformat()] + ([hoy.isoformat()] if "--hoy" in opciones else [])
    filas = resumir(leer_registros(carpeta), dias, hosts_propios(env))
    if "--seco" in opciones:
        print(json.dumps(filas, ensure_ascii=False))
        return 0
    print("%s · %s: %d carga(s) de página en %d fila(s)" % (
        datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%MZ"), ", ".join(dias), sum(f["visitas"] for f in filas), len(filas)))
    if not filas:
        return 0
    return mandar(env, filas)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
