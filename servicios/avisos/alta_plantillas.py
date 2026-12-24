#!/usr/bin/env python3
"""Alta de las plantillas de WhatsApp de MiSan en la cuenta de Meta (WABA), desde plantillas.json.

  python3 servicios/avisos/alta_plantillas.py            # = --ver: lee y compara, no crea nada
  python3 servicios/avisos/alta_plantillas.py --crear    # crea SOLO las que faltan (mismo name + language)

Variables de entorno: WA_TOKEN, WA_WABA_ID, WA_API_VERSION (por defecto v25.0).
Nunca borra ni edita plantillas existentes. Imprime solo nombre, idioma y estado (APPROVED/PENDING/REJECTED/falta) y, si Meta
rechaza una petición, el código y el mensaje de error de Meta. Nunca el token ni cabeceras.
Sale con 1 si algo falla. Solo biblioteca estándar. Espera máx. 20 s por petición.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

ARCHIVO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "plantillas.json")
ESPERA = 20
RE_VERSION = re.compile(r"^v[0-9]{1,3}\.[0-9]{1,2}$")
RE_WABA = re.compile(r"^[0-9]{5,25}$")
RE_PARAM = re.compile(r"\{\{([a-z_]+)\}\}")


class Fallo(Exception):
    pass


def _sin_token(texto, token):
    return str(texto).replace(token, "***") if token else str(texto)


def _error_de_meta(e, token):
    """Texto «código N: mensaje» a partir de un HTTPError de Meta (sin token)."""
    try:
        d = json.loads(e.read(65536))
        err = d.get("error", {}) if isinstance(d, dict) else {}
        detalle = err.get("message") or "sin mensaje"
        if err.get("error_user_msg"):
            detalle += " (%s)" % err["error_user_msg"]
        return "HTTP %s, código %s: %s" % (e.code, err.get("code", "?"), _sin_token(detalle, token))
    except Exception:  # noqa: BLE001
        return "HTTP %s" % e.code


class Graph:
    def __init__(self, base, token):
        self.base, self.token = base.rstrip("/"), token
        self.host = urllib.parse.urlsplit(self.base).netloc

    def _pedir(self, url, cuerpo=None):
        if urllib.parse.urlsplit(url).netloc != self.host:
            raise Fallo("Meta mandó un enlace hacia otro servidor; no se sigue")
        datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
        req = urllib.request.Request(url, data=datos, method="POST" if cuerpo is not None else "GET")
        req.add_header("Authorization", "Bearer " + self.token)
        if datos is not None:
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=ESPERA) as r:
                return json.loads(r.read(1048576))
        except urllib.error.HTTPError as e:
            raise Fallo(_error_de_meta(e, self.token)) from None
        except (OSError, ValueError) as e:
            raise Fallo("error de red o respuesta ilegible (%s)" % type(e).__name__) from None

    def listar(self, version, waba):
        url = "%s/%s/%s/message_templates?%s" % (self.base, version, waba,
                                                  urllib.parse.urlencode({"fields": "name,language,status,category", "limit": 100}, safe=","))
        vistas, todas = set(), []
        while url:
            if url in vistas:
                raise Fallo("la paginación de Meta da vueltas")
            vistas.add(url)
            d = self._pedir(url)
            todas.extend(x for x in d.get("data", []) if isinstance(x, dict))
            url = (d.get("paging") or {}).get("next")
        return todas

    def crear(self, version, waba, cuerpo):
        return self._pedir("%s/%s/%s/message_templates" % (self.base, version, waba), cuerpo)


def cargar(archivo):
    with open(archivo, encoding="utf-8") as f:
        return json.load(f)["plantillas"]


def peticion_de(p):
    nombres = RE_PARAM.findall(p["cuerpo"])
    return {"name": p["name"], "language": p["language"], "category": p["category"], "parameter_format": p["parameter_format"],
            "components": [{"type": "BODY", "text": p["cuerpo"],
                           "example": {"body_text_named_params": [{"param_name": n, "example": p["ejemplos"][n]} for n in nombres]}}]}


def principal(argv, env, out, err):
    args = set(argv)
    if not args <= {"--ver", "--crear"} or {"--ver", "--crear"} <= args:
        print("uso: alta_plantillas.py [--ver | --crear]", file=err)
        return 1
    crear = "--crear" in args
    token = (env.get("WA_TOKEN") or "").strip()
    waba = (env.get("WA_WABA_ID") or "").strip()
    version = (env.get("WA_API_VERSION") or "v25.0").strip()
    base = (env.get("WA_API_BASE") or "https://graph.facebook.com").strip()      # solo para pruebas
    if not token:
        print("Falta WA_TOKEN (el token del usuario del sistema de Meta).", file=err)
        return 1
    if not RE_WABA.match(waba):
        print("Falta WA_WABA_ID o no es un número (el id de la cuenta de WhatsApp Business).", file=err)
        return 1
    if not RE_VERSION.match(version):
        print("WA_API_VERSION no tiene el formato vNN.N", file=err)
        return 1
    u = urllib.parse.urlsplit(base)
    if not (u.scheme == "https" or (u.scheme == "http" and u.hostname in ("127.0.0.1", "localhost"))):
        print("WA_API_BASE no es válida", file=err)
        return 1
    try:
        definidas = cargar(ARCHIVO)
    except (OSError, ValueError, KeyError):
        print("No se pudo leer plantillas.json", file=err)
        return 1

    g = Graph(base, token)
    try:
        existentes = g.listar(version, waba)
    except Fallo as e:
        print("ERROR al leer las plantillas: %s" % e, file=out)
        return 1
    estado = {(x.get("name"), x.get("language")): str(x.get("status") or "?") for x in existentes}
    fallos = 0
    for p in definidas:
        clave = (p["name"], p["language"])
        if clave in estado:
            print("%-20s %-2s %s" % (*clave, estado[clave]), file=out)
            continue
        if not crear:
            print("%-20s %-2s falta" % clave, file=out)
            continue
        try:
            r = g.crear(version, waba, peticion_de(p))
            print("%-20s %-2s creada (%s)" % (*clave, r.get("status", "?") if isinstance(r, dict) else "?"), file=out)
        except Fallo as e:
            fallos += 1
            print("%-20s %-2s ERROR %s" % (*clave, e), file=out)
    return 1 if fallos else 0


if __name__ == "__main__":
    sys.exit(principal(sys.argv[1:], os.environ, sys.stdout, sys.stderr))
