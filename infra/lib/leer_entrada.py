"""Lector del registro de GoTrue (contenedor «auth») para salud.sh. Solo CUENTAS, ningún dato personal.

Lee el registro por la entrada estándar (una línea JSON por evento) y escribe líneas «ok|texto» o «aviso|texto».
Es DEFENSIVO: ignora lo que no sea JSON y no supone ningún campo. Nunca imprime correos, IP, números,
identificadores ni tokens: los textos de error se sanean antes de contarse.
"""
import json
import re
import sys
from collections import Counter

CAMINOS = ("/otp", "/verify", "/token", "/factors")
CLASES = ("2xx", "429", "4xx", "5xx")

RE_CORREO = re.compile(r"\S+@\S+")
RE_UUID = re.compile(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
RE_IPV4 = re.compile(r"\d{1,3}(?:\.\d{1,3}){3}")
RE_IPV6 = re.compile(r"(?:[0-9a-fA-F]{0,4}:){1,7}:[0-9a-fA-F]{0,4}(?::[0-9a-fA-F]{1,4}){0,6}|(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}")
RE_LARGO = re.compile(r"[A-Za-z0-9]{21,}")
RE_TEL = re.compile(r"\+?\d[\d\s().-]{6,}\d")   # algo con forma de teléfono
RE_CIFRA = re.compile(r"\d{4,}")              # códigos y números largos; los de 1 a 3 cifras (535, 429) se dejan: dicen qué pasó


def sanear(texto):
    t = str(texto)
    t = RE_CORREO.sub("<correo>", t)
    t = RE_UUID.sub("<…>", t)
    t = RE_IPV4.sub("<ip>", t)
    t = RE_IPV6.sub("<ip>", t)
    t = RE_LARGO.sub("<…>", t)
    t = RE_TEL.sub("<número>", t)
    t = RE_CIFRA.sub("#", t)
    return " ".join(t.split())[:70].strip()


def camino(path):
    p = str(path).split("?", 1)[0]
    if p.startswith("/auth/v1"):
        p = p[len("/auth/v1"):]
    for c in CAMINOS:
        if p == c or p.startswith(c + "/"):
            return c
    return "otros"


def clase(status):
    try:
        s = int(status)
    except (TypeError, ValueError):
        return None
    if 200 <= s < 300:
        return "2xx"
    if s == 429:
        return "429"
    if 400 <= s < 500:
        return "4xx"
    if 500 <= s < 600:
        return "5xx"
    return None


def leer(flujo):
    cuentas = {c: Counter() for c in CAMINOS + ("otros",)}
    errores = Counter()
    leidas = 0
    reconocidas = 0
    for linea in flujo:
        leidas += 1
        linea = linea.strip()
        if not linea.startswith("{"):
            continue
        try:
            d = json.loads(linea)
        except ValueError:
            continue
        if not isinstance(d, dict):
            continue
        if "path" in d and "status" in d:
            k = clase(d["status"])
            if k is not None:
                cuentas[camino(d["path"])][k] += 1
                reconocidas += 1
        nivel = str(d.get("level", "")).lower()
        if nivel in ("error", "fatal") or "error" in d:
            e = d.get("error")
            texto = e if isinstance(e, str) and e.strip() else d.get("msg")
            if isinstance(texto, str) and texto.strip():
                errores[sanear(texto)] += 1
                reconocidas += 1
    return cuentas, errores, leidas, reconocidas


def informe(cuentas, errores, leidas, reconocidas):
    if reconocidas == 0:
        return [("ok", "entrada (24 h): sin líneas reconocibles en el registro (%d líneas leídas)" % leidas)]

    def g(c, k):
        return cuentas[c][k]

    def grupo(c):
        return " ".join("%s=%d" % (k, g(c, k)) for k in CLASES)

    out = [("ok", "entrada (24 h): pedir código %s · verificar código %s · sesión 5xx=%d"
            % (grupo("/otp"), grupo("/verify"), g("/token", "5xx")))]
    n5 = g("/otp", "5xx") + g("/verify", "5xx")
    if n5:
        out.append(("aviso", "entrada: %d respuestas 5xx al pedir o verificar el código en 24 h" % n5))
    for texto, n in sorted(errores.items(), key=lambda x: (-x[1], x[0]))[:6]:
        out.append(("ok", "entrada · error ×%d: %s" % (n, texto)))
    return out


def main():
    try:
        res = leer(sys.stdin)
    except Exception:
        res = ({c: Counter() for c in CAMINOS + ("otros",)}, Counter(), 0, 0)
    for tipo, texto in informe(*res):
        print("%s|%s" % (tipo, texto))


if __name__ == "__main__":
    main()
