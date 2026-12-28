#!/usr/bin/env python3
"""Genera las páginas legales de la portada a partir de lib/real/textos_legales.dart.

Uso:  python3 -I tools/generar_legales.py              escribe portada/privacidad/ y portada/terminos/
      python3 -I tools/generar_legales.py --comprobar  sale con 1 si los HTML no coinciden con lo generado

Orden: primero este programa y después  python3 -I portada/traducir.py , que llena los bloques
<!--idiomas:…--> (canonical, íconos, selector) y genera /en/ y /fr/. Aquí esos bloques se respetan al
escribir y no cuentan al comprobar (los revisa traducir.py --comprobar). portada/comprobar.py corre las dos.

Solo biblioteca estándar. El Markdown se escapa por completo: solo salen títulos, párrafos,
negritas, listas y enlaces http(s) (con rel="noopener").
"""
import html
import os
import re
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FUENTE = os.path.join(RAIZ, "lib", "real", "textos_legales.dart")

PAGINAS = [
    {"const": "textoAvisoDePrivacidad", "dir": "privacidad", "corto": "Aviso de privacidad",
     "etiqueta": "Privacidad", "otra": "terminos",
     "desc": "Qué datos guarda MiSan, para qué los usa, quién los ve y cómo borrar tu cuenta."},
    {"const": "textoTerminosDeUso", "dir": "terminos", "corto": "Términos de uso",
     "etiqueta": "Términos", "otra": "privacidad",
     "desc": "Las reglas de uso de MiSan: qué es, qué no hace y qué se espera de quien participa en un san."},
]

# Símbolo y favicon: los mismos de portada/index.html.
FAVICON = "data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA2NCA2NCI+PHJlY3QgeD0iMCIgeT0iMCIgd2lkdGg9IjY0IiBoZWlnaHQ9IjY0IiByeD0iMTUiIGZpbGw9IiNBODM0MUYiLz48cmVjdCB4PSIyNy41IiB5PSI4LjUiIHdpZHRoPSI5IiBoZWlnaHQ9IjkiIHJ4PSIyIiBmaWxsPSIjRjdGMkVFIi8+PHJlY3QgeD0iNDAuOTQiIHk9IjE0LjA2IiB3aWR0aD0iOSIgaGVpZ2h0PSI5IiByeD0iMiIgZmlsbD0iI0Y3RjJFRSIvPjxyZWN0IHg9IjQ3LjQiIHk9IjI4LjQiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iNDEuODQiIHk9IjQxLjg0IiB3aWR0aD0iNy4yIiBoZWlnaHQ9IjcuMiIgcng9IjEuNiIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjRjdGMkVFIiBzdHJva2Utd2lkdGg9IjEuOCIvPjxyZWN0IHg9IjI4LjQiIHk9IjQ3LjQiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iMTQuOTYiIHk9IjQxLjg0IiB3aWR0aD0iNy4yIiBoZWlnaHQ9IjcuMiIgcng9IjEuNiIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjRjdGMkVFIiBzdHJva2Utd2lkdGg9IjEuOCIvPjxyZWN0IHg9IjkuNCIgeT0iMjguNCIgd2lkdGg9IjcuMiIgaGVpZ2h0PSI3LjIiIHJ4PSIxLjYiIGZpbGw9Im5vbmUiIHN0cm9rZT0iI0Y3RjJFRSIgc3Ryb2tlLXdpZHRoPSIxLjgiLz48cmVjdCB4PSIxNC45NiIgeT0iMTQuOTYiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iNDYuNSIgeT0iMjcuNSIgd2lkdGg9IjkiIGhlaWdodD0iOSIgcng9IjIiIGZpbGw9IiNGMkIzM0QiLz48L3N2Zz4="
LOGO = '<svg class="marca" viewBox="0 0 64 64" aria-hidden="true"><path fill="#FFFCFA" d="M15 0h34a15 15 0 0 1 15 15v34a15 15 0 0 1-15 15H15A15 15 0 0 1 0 49V15A15 15 0 0 1 15 0z"/><g fill="#A8341F"><rect x="27.5" y="8.5" width="9" height="9" rx="2"/><rect x="40.94" y="14.06" width="9" height="9" rx="2"/></g><rect x="46.5" y="27.5" width="9" height="9" rx="2" fill="#F2B33D"/><g fill="none" stroke="#A8341F" stroke-width="1.8"><rect x="41.84" y="41.84" width="7.2" height="7.2" rx="1.6"/><rect x="28.4" y="47.4" width="7.2" height="7.2" rx="1.6"/><rect x="14.96" y="41.84" width="7.2" height="7.2" rx="1.6"/><rect x="9.4" y="28.4" width="7.2" height="7.2" rx="1.6"/><rect x="14.96" y="14.96" width="7.2" height="7.2" rx="1.6"/></g></svg><span>MiSan</span>'

# Lo propio de estas páginas. Las fuentes y lo común vienen de portada/recursos/comun.<huella>.css: traducir.py pone el enlace.
CSS = """
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;background:var(--papel);color:var(--tinta);font-family:var(--txt);font-size:1.0625rem;font-weight:450;line-height:1.6;overflow-wrap:break-word}
a{color:inherit;text-underline-offset:4px}
:focus-visible{outline:3px solid currentColor;outline-offset:3px}
.caja{width:100%;max-width:680px;margin:0 auto;padding:0 20px}
.portada{padding:8px 0 30px}
.vuelve{position:relative;z-index:1;display:inline-flex;align-items:center;gap:10px;min-height:44px;font-weight:600}
.vuelve::before{content:"";width:8px;height:8px;border:solid currentColor;border-width:0 0 2px 2px;transform:rotate(45deg)}
h1{margin:6px 0 10px;font:900 3.1875rem/.92 var(--tit);letter-spacing:-.012em;text-wrap:balance}
.version{margin:0;font-weight:600}
main{padding:38px 0 60px}
.texto{max-width:68ch}
.texto p{margin:0 0 1.15em}
.texto a{font-weight:700}
.texto strong{font-weight:700}
.texto p>strong:first-child{font-weight:800;font-size:1.06em}
.texto ul{margin:-.4em 0 1.3em;padding-left:1.2em;list-style:square}
.texto li{margin:0 0 .45em;padding-left:.2em}
.texto li::marker{color:var(--naranja)}
.texto h2{font:900 1.875rem/1 var(--tit);margin:1.5em 0 .6em}
.pie-sitio{padding:32px 0 40px}
@media (max-width:19.9em){h1{font-size:2.375rem}.cab-sitio{flex-wrap:wrap}}
@media (min-width:68.75em){.caja{max-width:760px}h1{font-size:5rem}.portada{padding:16px 0 44px}main{padding:60px 0 90px}}
"""


def leer_cadenas():
    with open(FUENTE, encoding="utf-8") as f:
        src = f.read()
    textos = {}
    for m in re.finditer(r"const String (\w+) = r'''(.*?)''';", src, flags=re.S):
        textos[m.group(1)] = m.group(2)
    v = re.search(r"const String versionDeTerminos = '([^']+)';", src)
    return textos, (v.group(1) if v else "")


def inline(txt):
    s = html.escape(txt, quote=True)
    s = re.sub(r"\[([^\]]+)\]\((https?://[^\s)]+)\)",
               lambda m: '<a href="%s" rel="noopener">%s</a>' % (m.group(2), m.group(1)), s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    return s


def a_html(md):
    """Devuelve (titulo, cuerpo_html)."""
    titulo, partes, lista = "", [], []

    def cerrar():
        if lista:
            partes.append("<ul>\n" + "\n".join("<li>%s</li>" % inline(x) for x in lista) + "\n</ul>")
            lista.clear()

    for linea in md.splitlines():
        t = linea.strip()
        if not t:
            cerrar()
        elif t.startswith("- "):
            lista.append(t[2:].strip())
        else:
            cerrar()
            m = re.match(r"(#{1,3}) (.+)", t)
            if m and not titulo and len(m.group(1)) == 1:
                titulo = m.group(2)
            elif m:
                partes.append("<h2>%s</h2>" % inline(m.group(2)))
            else:
                partes.append("<p>%s</p>" % inline(t))
    cerrar()
    return titulo, "\n".join(partes)


def separa_titulo(titulo):
    """'Aviso de X (versión del piloto, 13 de diciembre de 2026)' -> (nombre, detalle)."""
    m = re.match(r"^(.*?)\s*\((.*)\)\s*$", titulo)
    if not m:
        return titulo, ""
    det = m.group(2)
    return m.group(1), det[:1].upper() + det[1:]


def pagina(p, textos, version):
    titulo, cuerpo = a_html(textos[p["const"]])
    nombre, detalle = separa_titulo(titulo)
    otra = [q for q in PAGINAS if q["dir"] == p["otra"]][0]
    esc = html.escape
    ver = ""
    if detalle:
        ver = '<p class="version">%s</p>' % esc(detalle)
    enlaces = []
    for q in sorted(PAGINAS, key=lambda x: x["dir"] != "terminos"):
        cur = ' aria-current="page"' if q is p else ""
        enlaces.append('<a href="/%s/"%s>%s</a>' % (q["dir"], cur, q["etiqueta"]))
    enlaces.append('<a href="https://app.misan.do/">Entrar</a>')
    return """<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%(corto)s · MiSan</title>
<meta name="description" content="%(desc)s">
<meta name="theme-color" content="#A8341F">
<meta property="og:type" content="website">
<meta property="og:title" content="%(corto)s · MiSan">
<meta property="og:description" content="%(desc)s">
<link rel="icon" type="image/svg+xml" href="%(favicon)s">
<style>%(css)s</style>
<!--idiomas:cabeza--><!--/idiomas-->
</head>
<body>
<a class="salta" href="#contenido">Saltar al contenido</a>
<div class="naranja">
<header class="cab-sitio caja">
<a class="logo" href="/" aria-label="MiSan, inicio">%(logo)s</a>
<nav aria-label="Principal"><a class="entrar" href="https://app.misan.do/">Entrar</a></nav>
<!--idiomas:arriba--><!--/idiomas-->
</header>
<div class="caja">
<div class="portada">
<a class="vuelve" href="/">Volver a MiSan</a>
<h1>%(nombre)s</h1>
%(ver)s
</div>
</div>
</div>
<main id="contenido" tabindex="-1">
<div class="caja">
<article class="texto">
%(cuerpo)s
</article>
</div>
</main>
<footer class="pie-sitio">
<div class="caja">
<p class="pm">MiSan. ¡Chin a chin, todos llegan!</p>
<p>Hecho en República Dominicana · Versión de piloto</p>
<p>MiSan no es un banco, una cooperativa ni una financiera: lleva las anotaciones de tu san y nunca guarda, presta ni garantiza dinero.</p>
<p>© 2026 MiSan</p>
<nav aria-label="Enlaces del pie">
%(enlaces)s
</nav>
<!--idiomas:pie--><!--/idiomas-->
</div>
</footer>
</body>
</html>
""" % {"corto": esc(p["corto"]), "desc": esc(p["desc"], quote=True), "favicon": FAVICON, "css": CSS,
       "logo": LOGO, "nombre": inline(nombre), "ver": ver, "cuerpo": cuerpo, "enlaces": "\n".join(enlaces)}


RE_BLOQUE = re.compile(r"(<!--idiomas:(\w+)-->)(.*?)(<!--/idiomas-->)", re.S)


def sin_bloques(h):
    return RE_BLOQUE.sub(r"\1\4", h)


def con_bloques(nuevo, viejo):
    """Lo generado, con los bloques de idioma que ya tenía el archivo."""
    hay = {m.group(2): m.group(3) for m in RE_BLOQUE.finditer(viejo)}
    return RE_BLOQUE.sub(lambda m: m.group(1) + hay.get(m.group(2), "") + m.group(4), nuevo)


def main():
    comprobar = "--comprobar" in sys.argv[1:]
    textos, version = leer_cadenas()
    mal = []
    for p in PAGINAS:
        if p["const"] not in textos:
            print("No encuentro %s en %s" % (p["const"], FUENTE))
            return 1
        ruta = os.path.join(RAIZ, "portada", p["dir"], "index.html")
        nuevo = pagina(p, textos, version)
        try:
            with open(ruta, encoding="utf-8", newline="") as f:
                actual = f.read()
        except OSError:
            actual = ""
        if comprobar:
            if sin_bloques(actual) != nuevo:
                mal.append(os.path.relpath(ruta, RAIZ))
        else:
            os.makedirs(os.path.dirname(ruta), exist_ok=True)
            with open(ruta, "w", encoding="utf-8", newline="\n") as f:
                f.write(con_bloques(nuevo, actual))
            print("Escrito", os.path.relpath(ruta, RAIZ))
    if mal:
        print("Desincronizado (corre: python3 -I tools/generar_legales.py): " + ", ".join(mal))
        return 1
    if not comprobar:
        print("Ahora corre: python3 -I portada/traducir.py")
    if comprobar:
        print("Páginas legales al día")
    return 0


if __name__ == "__main__":
    sys.exit(main())
