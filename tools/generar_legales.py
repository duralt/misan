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

# Logo y favicon tomados de portada/index.html (versión estática, sin animación).
FAVICON = "data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA2NCA2NCI+PHJlY3QgeD0iMCIgeT0iMCIgd2lkdGg9IjY0IiBoZWlnaHQ9IjY0IiByeD0iMTUiIGZpbGw9IiNBODM0MUYiLz48cmVjdCB4PSIyNy41IiB5PSI4LjUiIHdpZHRoPSI5IiBoZWlnaHQ9IjkiIHJ4PSIyIiBmaWxsPSIjRjdGMkVFIi8+PHJlY3QgeD0iNDAuOTQiIHk9IjE0LjA2IiB3aWR0aD0iOSIgaGVpZ2h0PSI5IiByeD0iMiIgZmlsbD0iI0Y3RjJFRSIvPjxyZWN0IHg9IjQ3LjQiIHk9IjI4LjQiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iNDEuODQiIHk9IjQxLjg0IiB3aWR0aD0iNy4yIiBoZWlnaHQ9IjcuMiIgcng9IjEuNiIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjRjdGMkVFIiBzdHJva2Utd2lkdGg9IjEuOCIvPjxyZWN0IHg9IjI4LjQiIHk9IjQ3LjQiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iMTQuOTYiIHk9IjQxLjg0IiB3aWR0aD0iNy4yIiBoZWlnaHQ9IjcuMiIgcng9IjEuNiIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjRjdGMkVFIiBzdHJva2Utd2lkdGg9IjEuOCIvPjxyZWN0IHg9IjkuNCIgeT0iMjguNCIgd2lkdGg9IjcuMiIgaGVpZ2h0PSI3LjIiIHJ4PSIxLjYiIGZpbGw9Im5vbmUiIHN0cm9rZT0iI0Y3RjJFRSIgc3Ryb2tlLXdpZHRoPSIxLjgiLz48cmVjdCB4PSIxNC45NiIgeT0iMTQuOTYiIHdpZHRoPSI3LjIiIGhlaWdodD0iNy4yIiByeD0iMS42IiBmaWxsPSJub25lIiBzdHJva2U9IiNGN0YyRUUiIHN0cm9rZS13aWR0aD0iMS44Ii8+PHJlY3QgeD0iNDYuNSIgeT0iMjcuNSIgd2lkdGg9IjkiIGhlaWdodD0iOSIgcng9IjIiIGZpbGw9IiNGMkIzM0QiLz48L3N2Zz4="
LOGO = '<svg width="34" height="34" viewBox="0 0 64 64" role="img" aria-label="MiSan" style="display: block; flex: none"><rect x="0" y="0" width="64" height="64" rx="15" fill="#A8341F"></rect><rect x="27.5" y="8.5" width="9" height="9" rx="2" fill="#F7F2EE"></rect><rect x="40.94" y="14.06" width="9" height="9" rx="2" fill="#F7F2EE"></rect><rect x="47.4" y="28.4" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="41.84" y="41.84" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="28.4" y="47.4" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="14.96" y="41.84" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="9.4" y="28.4" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="14.96" y="14.96" width="7.2" height="7.2" rx="1.6" fill="none" stroke="#F7F2EE" stroke-width="1.8"></rect><rect x="46.5" y="27.5" width="9" height="9" rx="2" fill="#F2B33D"></rect></svg><svg width="70" height="32" viewBox="0 0.0 70.0 32.1" role="img" aria-label="MiSan" style="display: block; flex: none; overflow: visible"><g fill="#F7F2EE"><path transform="translate(0.00 25.43) scale(0.01300 -0.01300)" d="M981 336 835 325 1157 1246Q1189 1339 1228.5 1369.5Q1268 1400 1337 1400H1625Q1672 1400 1694.0 1378.0Q1716 1356 1716 1317Q1716 1287 1703.5 1265.5Q1691 1244 1661 1228L1625 1213Q1594 1199 1582.5 1179.5Q1571 1160 1574 1118L1630 268Q1633 231 1643.5 214.0Q1654 197 1676 187L1715 172Q1739 161 1752.5 140.5Q1766 120 1766 87Q1766 49 1744.0 24.5Q1722 0 1675 0H1231Q1184 0 1161.5 22.0Q1139 44 1139 83Q1139 113 1152.5 135.0Q1166 157 1195 172L1235 187Q1259 199 1269.5 215.0Q1280 231 1277 268L1207 1213L1325 1215L953 190Q923 105 893.5 79.5Q864 54 820 54Q790 54 765.0 62.5Q740 71 718.0 102.0Q696 133 672 198L306 1188L415 1203L348 275Q346 242 356.0 222.0Q366 202 401 181L439 162Q458 151 469.0 132.5Q480 114 480 86Q480 46 458.0 23.0Q436 0 388 0H120Q73 0 50.5 22.0Q28 44 28 83Q28 116 43.5 137.0Q59 158 91 175L124 187Q145 196 157.0 214.0Q169 232 172 270L235 1130Q237 1162 228.5 1179.5Q220 1197 190 1212L149 1228Q117 1246 104.5 1266.0Q92 1286 92 1317Q92 1400 184 1400H476Q539 1400 578.5 1370.0Q618 1340 648 1252Z"></path><path transform="translate(22.76 25.43) scale(0.01300 -0.01300)" d="M442 831V234Q442 191 448.5 174.0Q455 157 470 148L488 140Q507 126 517.5 109.5Q528 93 528 68Q528 36 509.0 18.0Q490 0 456 0H113Q79 0 60.0 18.0Q41 36 41 68Q41 93 51.0 109.5Q61 126 81 140L100 148Q114 157 121.0 174.0Q128 191 128 234V592Q128 628 120.0 642.5Q112 657 94 666L70 671Q48 684 38.5 698.0Q29 712 29 733Q29 758 44.0 776.0Q59 794 96 809L259 873Q304 891 329.0 897.5Q354 904 376 904Q408 904 425.0 884.0Q442 864 442 831ZM278 1001Q192 1001 141.5 1048.5Q91 1096 91 1176Q91 1256 141.5 1303.5Q192 1351 278 1351Q365 1351 415.0 1303.5Q465 1256 465 1176Q465 1096 415.0 1048.5Q365 1001 278 1001Z"></path><path transform="translate(29.29 25.43) scale(0.01300 -0.01300)" d="M598 -23Q527 -23 477.0 -10.5Q427 2 393.0 14.0Q359 26 336 26Q317 26 303.5 18.0Q290 10 278.5 0.5Q267 -9 253.0 -17.0Q239 -25 220 -25Q185 -25 166.0 -3.5Q147 18 137 64L82 329Q76 363 91.0 389.0Q106 415 141 425Q177 434 200.5 422.0Q224 410 249 366Q290 291 338.0 243.0Q386 195 445.0 172.0Q504 149 574 149Q658 149 709.0 191.5Q760 234 760 304Q760 351 738.5 389.5Q717 428 649.5 465.5Q582 503 446 548Q299 596 213.5 659.5Q128 723 91.0 807.5Q54 892 54 998Q54 1120 110.0 1215.5Q166 1311 269.0 1366.0Q372 1421 511 1421Q591 1422 644.5 1406.0Q698 1390 735.5 1374.0Q773 1358 801 1358Q827 1358 839.0 1374.5Q851 1391 865.5 1407.5Q880 1424 911 1424Q946 1424 965.5 1399.5Q985 1375 1005 1308L1086 1037Q1099 994 1088.0 966.0Q1077 938 1037 925Q998 913 970.5 927.5Q943 942 924 981Q882 1073 823.0 1132.0Q764 1191 695.5 1219.0Q627 1247 555 1247Q476 1247 428.5 1201.5Q381 1156 381 1086Q381 1040 403.5 1001.5Q426 963 497.0 922.5Q568 882 714 828Q855 776 936.5 713.5Q1018 651 1052.5 572.0Q1087 493 1087 391Q1087 274 1027.5 180.5Q968 87 859.0 32.0Q750 -23 598 -23Z"></path><path transform="translate(43.54 25.43) scale(0.01300 -0.01300)" d="M566 145V172L538 176V684Q538 733 515.0 760.0Q492 787 450 787Q416 787 394.5 771.0Q373 755 373 728V682Q373 612 332.0 575.0Q291 538 213 538Q140 538 106.0 570.5Q72 603 72 660Q72 723 121.0 779.5Q170 836 267.5 871.5Q365 907 509 907Q686 907 769.0 837.0Q852 767 852 644V225Q852 209 859.5 196.0Q867 183 887 183Q898 183 905.0 187.0Q912 191 919 197Q923 201 929.0 204.0Q935 207 943 207Q961 207 970.5 191.0Q980 175 980 153Q980 111 955.0 71.5Q930 32 883.0 6.0Q836 -20 771 -20Q682 -20 624.0 26.5Q566 73 566 145ZM39 204Q39 335 145.5 409.0Q252 483 437 483Q481 483 521.5 477.0Q562 471 589 459L559 360Q536 372 514.5 377.5Q493 383 466 383Q415 383 384.5 351.5Q354 320 354 267Q354 214 382.5 186.0Q411 158 459 158Q495 158 525.0 174.0Q555 190 572 213L594 118Q553 53 473.5 16.5Q394 -20 300 -20Q178 -20 108.5 42.5Q39 105 39 204Z"></path><path transform="translate(55.68 25.43) scale(0.01300 -0.01300)" d="M441 831V234Q441 187 446.5 168.5Q452 150 467 140L487 130Q519 106 519 68Q519 0 454 0H112Q79 0 59.5 18.0Q40 36 40 68Q40 93 50.5 109.5Q61 126 80 140L99 148Q114 157 120.5 173.5Q127 190 127 234V592Q127 628 119.0 642.5Q111 657 94 666L69 671Q47 684 37.5 698.0Q28 712 28 733Q28 758 43.0 776.0Q58 794 96 809L258 873Q303 891 328.0 897.5Q353 904 375 904Q408 904 424.5 884.0Q441 864 441 831ZM412 584 353 656 392 697Q501 813 591.0 860.0Q681 907 763 907Q878 907 942.5 832.0Q1007 757 1007 624V234Q1007 190 1013.5 173.5Q1020 157 1035 148L1054 140Q1073 126 1083.5 109.5Q1094 93 1094 68Q1094 36 1074.5 18.0Q1055 0 1022 0H680Q615 0 615 68Q615 106 647 130L667 140Q682 150 687.5 168.5Q693 187 693 234V544Q693 608 664.5 642.0Q636 676 584 676Q547 676 511.0 661.0Q475 646 442 613Z"></path></g></svg>'

# Fuentes propias, las mismas de portada/index.html (portada/fuentes/): nada externo.
CSS = """
@font-face{font-family:Fraunces;src:url(/fuentes/fraunces.2da1b1e4.woff2) format('woff2');font-weight:500 800;font-style:normal;font-display:swap}
@font-face{font-family:'IBM Plex Sans';src:url(/fuentes/plex-400.29d86e38.woff2) format('woff2');font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:'IBM Plex Sans';src:url(/fuentes/plex-500.9bcfbaaa.woff2) format('woff2');font-weight:500;font-style:normal;font-display:swap}
@font-face{font-family:'IBM Plex Sans';src:url(/fuentes/plex-600.2f7ccbcb.woff2) format('woff2');font-weight:600;font-style:normal;font-display:swap}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;background:#F7F2EE;color:#241612;font-family:'IBM Plex Sans',system-ui,-apple-system,'Segoe UI',sans-serif;font-size:1.0625rem;line-height:1.65}
a{color:#8E2A1B;text-underline-offset:3px}
a:hover{color:#241612}
:focus-visible{outline:3px solid #241612;outline-offset:3px}
.oscuro{background:#241612;color:#F7F2EE}
.oscuro a{color:#F7F2EE}
.oscuro :focus-visible{outline-color:#F2B33D}
.caja{max-width:640px;margin:0 auto;padding:0 20px}
.cab{display:flex;justify-content:space-between;align-items:center;gap:12px;padding-top:14px}
.logo{display:inline-flex;align-items:center;gap:10px;min-height:44px;text-decoration:none}
.entrar{min-height:44px;display:inline-flex;align-items:center;padding:0 18px;border-radius:999px;border:1.5px solid rgba(247,242,238,.6);font-size:.9375rem;font-weight:600;text-decoration:none}
.portada{padding:28px 0 36px}
.vuelve{display:inline-flex;align-items:center;min-height:44px;font-size:.9375rem;font-weight:600}
h1{margin:6px 0 10px;font-family:Fraunces,Georgia,serif;font-variation-settings:'opsz' 144,'SOFT' 50;font-size:clamp(1.875rem,8vw,2.75rem);line-height:1.05;font-weight:800;letter-spacing:-.025em;text-wrap:balance}
.version{margin:0;font-size:.9375rem;color:#E9DCD5}
main{padding:36px 0 56px}
.texto{max-width:68ch}
.texto p{margin:0 0 1.15em}
.texto strong{font-weight:600}
.texto p>strong:first-child{font-family:Fraunces,Georgia,serif;font-variation-settings:'opsz' 144,'SOFT' 50;font-weight:700;font-size:1.08em;letter-spacing:-.01em}
.texto ul{margin:-.4em 0 1.3em;padding-left:1.3em}
.texto li{margin:0 0 .45em;padding-left:.2em}
.texto li::marker{color:#A8341F}
.texto h2{font-family:Fraunces,Georgia,serif;font-size:1.5rem;line-height:1.2;margin:1.6em 0 .6em}
.pie{padding:28px 0 32px;font-size:.875rem;color:#E9DCD5}
.pie p{margin:0 0 8px;line-height:1.5}
.pie .marca{font-family:Fraunces,Georgia,serif;font-size:1.125rem;font-weight:700;color:#F7F2EE}
.pie nav{display:flex;flex-wrap:wrap;gap:4px 20px}
.pie nav a{min-height:44px;display:inline-flex;align-items:center}
.pie nav a[aria-current=page]{text-decoration:none;border-bottom:2px solid #F2B33D;border-radius:0}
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
<meta name="theme-color" content="#241612">
<meta property="og:type" content="website">
<meta property="og:title" content="%(corto)s · MiSan">
<meta property="og:description" content="%(desc)s">
<link rel="icon" type="image/svg+xml" href="%(favicon)s">
<style>%(css)s</style>
<!--idiomas:cabeza--><!--/idiomas-->
</head>
<body>
<a class="salta" href="#contenido">Saltar al contenido</a>
<div class="oscuro">
<div class="caja">
<header class="cab">
<a class="logo" href="/" aria-label="MiSan, inicio">%(logo)s</a>
<a class="entrar" href="https://app.misan.do/">Entrar</a>
<!--idiomas:arriba--><!--/idiomas-->
</header>
<div class="portada">
<a class="vuelve" href="/">← Volver a MiSan</a>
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
<footer class="oscuro pie">
<div class="caja">
<p class="marca">MiSan. ¡Chin a chin, todos llegan!</p>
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
