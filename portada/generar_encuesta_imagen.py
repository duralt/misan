#!/usr/bin/env python3
"""Genera las imágenes para compartir el enlace (WhatsApp, Facebook…): 1200×630, JPEG ligero.

  python3 portada/generar_encuesta_imagen.py             compartir/encuesta.<huella>.jpg, la de la encuesta
  python3 portada/generar_encuesta_imagen.py --portada   compartir/misan.<huella>.jpg, la de la portada
  python3 portada/generar_encuesta_imagen.py --iconos    favicon.ico, icono-192.png, icono-512.png y apple-touch-icon.png, a partir del
                                                         SVG que la portada lleva en línea como favicon (necesita Pillow)

Las dos primeras borran la versión anterior y ponen el nombre nuevo en los <meta> de su página; después, traducir.py. Usa Playwright
(chromium) y las fuentes de portada/fuentes/. NO es parte del sitio: el workflow de publicar lo quita del paquete (ver LEEME.md).
"""
import base64, hashlib, io, pathlib, re, sys, tempfile
from playwright.sync_api import sync_playwright

RAIZ = pathlib.Path(__file__).resolve().parent


def iconos():
    from PIL import Image
    m = re.search(r'<link rel="icon" type="image/svg\+xml" href="data:image/svg\+xml;base64,([^"]+)"', (RAIZ / "index.html").read_text(encoding="utf-8"))
    svg = base64.b64decode(m.group(1)).decode("utf-8")
    entero = svg.replace(' rx="15"', "", 1)  # apple-touch-icon: iOS redondea solo; va a sangre, sin transparencia
    assert entero != svg
    with sync_playwright() as pw:
        b = pw.chromium.launch()

        def dibuja(s, lado, transparente=True):
            pg = b.new_page(viewport={"width": lado, "height": lado}, device_scale_factor=1)
            pg.set_content('<body style="margin:0"><img style="display:block" width="%d" height="%d" src="data:image/svg+xml;base64,%s">'
                           % (lado, lado, base64.b64encode(s.encode()).decode()))
            pg.wait_for_function("document.images[0].complete")
            im = Image.open(io.BytesIO(pg.screenshot(omit_background=transparente)))
            pg.close()
            return im.convert("RGBA" if transparente else "RGB")
        for lado in (192, 512):
            dibuja(svg, lado).save(RAIZ / ("icono-%d.png" % lado))
        dibuja(entero, 180, False).save(RAIZ / "apple-touch-icon.png")
        t = [dibuja(svg, n) for n in (48, 32, 16)]
        t[0].save(RAIZ / "favicon.ico", sizes=[(48, 48), (32, 32), (16, 16)], append_images=t[1:])
        b.close()


if "--iconos" in sys.argv[1:]:
    iconos()
    sys.exit(0)


FUE = RAIZ / "fuentes"
TIT, TXT = sorted(FUE.glob("sofia-titulos.*.woff2"))[0], sorted(FUE.glob("sofia-texto.*.woff2"))[0]
BASE = """<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:Tit;src:url(@TIT@);font-weight:800 900}
@font-face{font-family:Txt;src:url(@TXT@);font-weight:400 800}
*{box-sizing:border-box;margin:0}
body{width:1200px;height:630px;background:#A8341F;color:#FFFCFA;font-family:Txt,sans-serif;padding:56px 64px;position:relative;overflow:hidden}
.m{display:flex;align-items:center;gap:14px;font:900 54px/1 Tit}.m svg{width:58px;height:58px}
.u{position:absolute;font:700 32px/1 Txt}
@CSS@</style><div class="m">@SVG@MiSan</div>""".replace("@TIT@", TIT.as_uri()).replace("@TXT@", TXT.as_uri()).replace(
    "@SVG@", re.search(r'<svg class="marca".*?</svg>', (RAIZ / "index.html").read_text(encoding="utf-8"), re.S).group(0))

# La encuesta: el título, el sello de los 12 puestos y la dirección.
puestos = "".join('<i class="%s"></i>' % ("on" if i < 9 else ("tu" if i == 9 else "")) for i in range(12))
ENCUESTA = BASE.replace("@CSS@", """h1{font:900 184px/.86 Tit;letter-spacing:-.012em;margin-top:30px}
.s{font:600 40px/1 Txt;margin-top:26px}.u{right:64px;top:70px}
.r{position:absolute;left:64px;right:64px;bottom:0;display:grid;grid-template-columns:repeat(12,1fr);gap:8px}
.r i{height:52px;border:4px solid #FFFCFA;border-bottom:0}.r .on{background:#FFFCFA}.r .tu{background:#F2B33D;border-color:#F2B33D}""") + """
<div class="u">misan.do/encuesta</div><h1>¿Cómo es<br>tu san?</h1><div class="s">12 preguntas · 2 minutos</div><div class="r">@P@</div>""".replace("@P@", puestos)
# La portada: la oferta y el almanaque, con el mismo ejemplo de la página (el turno 7, RD$9,000).
turnos = "".join('<i class="%s"><b>%d</b>%s</i>' % ("an" if n < 7 else ("tu" if n == 7 else ""), n, f)
                 for n, f in enumerate("15 ene,30 ene,15 feb,28 feb,15 mar,30 mar,15 abr,30 abr,15 may,30 may".split(","), 1))
PORTADA = BASE.replace("@CSS@", """h1{font:900 92px/.89 Tit;letter-spacing:-.012em;margin-top:36px;width:560px}
.u{left:64px;bottom:52px;background:#241612;padding:18px 26px;font:800 36px/1 Tit}
.h{position:absolute;right:64px;top:56px;width:480px;height:518px;background:#FFFCFA;color:#241612;border-top:44px solid #241612;padding:32px 26px 0}
.g{display:grid;grid-template-columns:auto 1fr;gap:20px;align-items:center}.d{font:900 280px/.74 Tit;color:#A8341F;padding:10px 0 4px}
.l{font:600 23px/1.25 Txt;color:#6E5148}.f{font:900 46px/.92 Tit;margin-top:6px}.n{font:800 27px/1.1 Txt;margin-top:14px}
.t{display:grid;grid-template-columns:repeat(5,1fr);margin-top:26px;border-top:3px solid #241612}
.t i{font:600 18px/1 Txt;text-align:center;padding:9px 0 8px;border-right:1px solid #EAD9CF;border-bottom:1px solid #EAD9CF}.t i:nth-child(5n){border-right:0}
.t b{display:block;font:800 31px/1 Tit;margin-bottom:3px}.t .an{color:#6E5148}.an b{text-decoration:line-through}.t .tu{background:#A8341F;color:#FFFCFA}""") + """
<h1>Tu san claro: cada quien ve cuánto pone, cuándo cobra y quién ya pagó.</h1><div class="u">Arma tu san gratis en misan.do</div>
<div class="h"><div class="g"><div class="d">15</div><div><div class="l">Turno 7 de 10.<br>Cobras el</div><div class="f">15 de abril</div><div class="n">Te llegan RD$9,000</div></div></div><div class="t">@T@</div></div>""".replace("@T@", turnos)
cual, HTML, pag = ("misan", PORTADA, RAIZ / "index.html") if "--portada" in sys.argv[1:] else ("encuesta", ENCUESTA, RAIZ / "encuesta" / "index.html")

with tempfile.TemporaryDirectory() as t:
    arch = pathlib.Path(t) / "i.html"
    arch.write_text(HTML, encoding="utf-8")
    with sync_playwright() as pw:
        b = pw.chromium.launch()
        pg = b.new_page(viewport={"width": 1200, "height": 630}, device_scale_factor=1)
        pg.goto(arch.as_uri())
        pg.evaluate("document.fonts.ready")
        pg.wait_for_timeout(400)
        datos = pg.screenshot(type="jpeg", quality=86)
        b.close()
assert len(datos) < 300 * 1024, "la imagen pesa 300 KB o más"
nombre = "%s.%s.jpg" % (cual, hashlib.sha256(datos).hexdigest()[:8])
comp = RAIZ / "compartir"
for v in comp.glob(cual + ".*.jpg"):
    v.unlink()
(comp / nombre).write_bytes(datos)
h = pag.read_text(encoding="utf-8")
h = re.sub(r"compartir/%s\.[0-9a-f]{8}\.jpg" % cual, "compartir/" + nombre, h)
pag.write_text(h, encoding="utf-8")
print(nombre, len(datos) // 1024, "KB. Ahora corre: python3 -I portada/traducir.py")
