#!/usr/bin/env python3
"""Genera la imagen para compartir la encuesta (WhatsApp, Facebook…): 1200×630, JPEG ligero.

Escribe portada/compartir/encuesta.<8 cifras del sha256>.jpg, borra las versiones anteriores y
pone ese nombre en los <meta> de portada/encuesta/index.html. Usa Playwright (chromium) y las
fuentes de portada/fuentes/. NO es parte del sitio: el workflow de publicar debe quitarlo del paquete
(ver LEEME.md, «Encuesta»).  Uso: python3 portada/generar_encuesta_imagen.py
Con --iconos dibuja, en cambio, favicon.ico, icono-192.png, icono-512.png y apple-touch-icon.png a partir del SVG
que la portada lleva en línea como favicon (necesita Pillow), y termina.
Con --pelicula dibuja el cuadro final de la película (recursos/pelicula-cel y pelicula-pc.<huella>.webp), lo que se ve sin
JavaScript, y termina: hay que correrlo si cambia la película y después traducir.py, que corrige las referencias.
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


def pelicula():
    """El cuadro final, tal como queda con «reducir movimiento». Se dibuja al doble para pantallas finas."""
    import functools, http.server, threading
    from PIL import Image

    class Calla(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a):
            pass
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Calla, directory=str(RAIZ)))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    with sync_playwright() as pw:
        b = pw.chromium.launch()
        for nombre, ancho, caja in (("cel", 430, ".e-escena"), ("pc", 1280, ".e-ancha")):
            pg = b.new_page(viewport={"width": ancho, "height": 900}, device_scale_factor=2, reduced_motion="reduce")
            pg.goto("http://127.0.0.1:%d/" % srv.server_address[1])
            pg.add_style_tag(content=".peli-boton{visibility:hidden}")
            pg.evaluate("document.fonts.ready")
            pg.wait_for_timeout(400)
            im = Image.open(io.BytesIO(pg.locator(caja).screenshot())).convert("RGB")
            mide = (780, 920) if nombre == "cel" else (2400, 920)
            assert im.width == mide[0] and 0 <= im.height - mide[1] <= 2, im.size  # la caja puede caer a medio píxel
            im = im.crop((0, 0) + mide)
            sal = io.BytesIO()
            im.save(sal, "WEBP", quality=88, method=6)
            for v in (RAIZ / "recursos").glob("pelicula-%s.*.webp" % nombre):
                v.unlink()
            f = "pelicula-%s.%s.webp" % (nombre, hashlib.sha256(sal.getvalue()).hexdigest()[:8])
            (RAIZ / "recursos" / f).write_bytes(sal.getvalue())
            print(f, len(sal.getvalue()) // 1024, "KB")
        b.close()


if "--pelicula" in sys.argv[1:]:
    pelicula()
    sys.exit(0)

FUE = RAIZ / "fuentes"
puestos = "".join('<i class="p%s"></i>%s' % (" on" if i < 9 else (" act" if i == 9 else ""), '<b class="r%s"></b>' % (" on" if i < 9 else "") if i < 11 else "") for i in range(12))
HTML = """<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:Fraunces;src:url(@F@/fraunces.2da1b1e4.woff2);font-weight:500 800}
@font-face{font-family:Plex;src:url(@F@/plex-500.9bcfbaaa.woff2);font-weight:500}
@font-face{font-family:Plex;src:url(@F@/plex-600.2f7ccbcb.woff2);font-weight:600}
*{box-sizing:border-box;margin:0}
body{width:1200px;height:630px;background:#241612;color:#F6F1EE;font-family:Plex,sans-serif;padding:64px 72px;position:relative;overflow:hidden}
.m{font:600 40px Fraunces;letter-spacing:-.01em}
h1{font:600 112px/1.04 Fraunces;letter-spacing:-.02em;margin-top:44px}
.s{font:500 36px Plex;color:#E9C9BC;margin-top:26px}
.ronda{position:absolute;left:72px;right:72px;bottom:78px;display:flex;align-items:center}
.ronda i{flex:none;width:26px;height:26px;border-radius:50%;border:4px solid #6E564C}
.ronda i.on{background:#D9553C;border-color:#D9553C}
.ronda i.act{width:40px;height:40px;background:#FFFBF8;border-color:#D9553C;box-shadow:0 0 0 7px rgba(217,85,60,.28)}
.ronda b{flex:1;height:4px;background:#6E564C}.ronda b.on{background:#D9553C}
.u{position:absolute;right:72px;top:70px;font:600 30px Plex;color:#E9C9BC}
</style><div class="m">MiSan</div><div class="u">misan.do/encuesta</div>
<h1>¿Cómo es tu san?</h1><div class="s">12 preguntas · 2 minutos</div>
<div class="ronda">@P@</div>""".replace("@F@", FUE.as_uri()).replace("@P@", puestos)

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
nombre = "encuesta.%s.jpg" % hashlib.sha256(datos).hexdigest()[:8]
comp = RAIZ / "compartir"
for v in comp.glob("encuesta.*.jpg"):
    v.unlink()
(comp / nombre).write_bytes(datos)
pag = RAIZ / "encuesta" / "index.html"
h = pag.read_text(encoding="utf-8")
h = re.sub(r"compartir/encuesta\.[0-9a-f]{8}\.jpg", "compartir/" + nombre, h)
pag.write_text(h, encoding="utf-8")
print(nombre, len(datos) // 1024, "KB")
