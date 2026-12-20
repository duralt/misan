#!/usr/bin/env python3
"""Genera la imagen para compartir la encuesta (WhatsApp, Facebook…): 1200×630, JPEG ligero.

Escribe portada/compartir/encuesta.<8 cifras del sha256>.jpg, borra las versiones anteriores y
pone ese nombre en los <meta> de portada/encuesta/index.html. Usa Playwright (chromium) y las
fuentes de portada/fuentes/. NO es parte del sitio: el workflow de publicar debe quitarlo del paquete
(ver LEEME.md, «Encuesta»).  Uso: python3 portada/generar_encuesta_imagen.py
"""
import hashlib, pathlib, re, tempfile
from playwright.sync_api import sync_playwright

RAIZ = pathlib.Path(__file__).resolve().parent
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
