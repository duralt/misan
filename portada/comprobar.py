#!/usr/bin/env python3
"""Comprueba portada/index.html. Sale con error si algo falla."""
import os, re, subprocess, sys

RUTA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html")
h = open(RUTA, encoding="utf-8").read()
fallos = []
# Parte visible: sin los <script> (la plantilla repite el contenido) y sin etiquetas.
vis = re.sub(r"<script\b.*?</script>", "", h, flags=re.S)
texto = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", vis))


def exige(ok, msg):
    if not ok:
        fallos.append(msg)


exige(len(re.findall(r"<h1[\s>]", vis)) == 1, "debe haber exactamente un <h1>")
exige(not re.search(r"\[[A-ZÁÉÍÓÚÑ0-9 ·]{4,}\]", h), "quedan corchetes con texto en mayúsculas")
exige("{{" not in h, "queda un hueco {{")
exige("<script src=" not in h, "hay un <script src=")
exige("http://" not in h, "hay un http://")
for t in ("¡Chin a chin, todos llegan!", "¿Te vuelves", "Pasa tu san desde Excel."):
    exige(t in texto, "falta: " + t)
exige("https://app.misan.do/" in h, "falta: https://app.misan.do/")
for t in ("por WhatsApp.</h3>", 'id="gente"', 'id="capsulas"', 'id="contacto"', "Pruébalo aquí mismo", 'id="pruebalo"', "#pruebalo"):
    exige(t not in h, "no debe estar: " + t)
exige("Otro monto" in h, "falta: Otro monto")
exige("Detener la animación" not in h, "no debe estar: Detener la animación (la película va en «Cómo funciona», con «Pausar»)")
exige("Pausar" in h and "prefers-reduced-motion" in h, "la película debe tener «Pausar» y respetar «reducir movimiento»")
exige("Mira cómo funciona" in texto, "falta: Mira cómo funciona")
# La oferta es el h1, fija desde el primer segundo, y la calculadora va arriba (decisión del 18 dic).
m1 = re.search(r"<h1[^>]*>(.*?)</h1>", vis, re.S)
exige(m1 and "cada quien ve cuánto pone, cuándo cobra y quién ya pagó" in m1.group(1), "el h1 debe ser la oferta: «Tu san claro: cada quien ve…»")
exige(vis.find('id="calcula"') < vis.find('id="metas"'), "la calculadora (#calcula) va en la apertura, antes de las metas")
exige(vis.find('id="peli"') > vis.find('id="como-funciona"') > 0, "la película va dentro de «Cómo funciona»")
exige("ganancia" not in texto.lower(), "la palabra es «comisión», nunca «ganancia»")
exige("https://app.misan.do/#/nuevo" in h, "falta: el botón que abre «Nuevo san» con los datos de la calculadora")
exige("https://misan.do/android/" in h, "falta: el enlace «MiSan para Android (piloto)»")
exige("fonts.googleapis.com" not in h, "las fuentes van en portada/fuentes/, no en Google Fonts")
ids = re.findall(r'\sid="([^"]+)"', vis)
repetidos = sorted(set(i for i in ids if ids.count(i) > 1))
exige(not repetidos, "ids repetidos en la página: " + ", ".join(repetidos))
for ancla in set(re.findall(r'href="#([\w-]+)"', vis)):
    exige(('id="%s"' % ancla) in vis, "enlace interno roto: #" + ancla)
exige(len(h.encode("utf-8")) < 600 * 1024, "pesa 600 KB o más")

# Vídeos de «Cómo funciona»: lo que la página nombra existe, lleva su huella en el nombre y en la carpeta no sobra nada.
VID = os.path.join(os.path.dirname(RUTA), "videos")
refs = set(re.findall(r"videos/([a-z0-9.-]+\.(?:mp4|jpg))", h))
disco = set(os.listdir(VID)) if os.path.isdir(VID) else set()
exige(any(r.endswith(".mp4") for r in refs), "falta: algún vídeo en «Cómo funciona»")
for r in sorted(refs - disco):
    fallos.append("la página nombra videos/%s y ese archivo no existe" % r)
for r in sorted(disco - refs):
    fallos.append("sobra en portada/videos: %s (la página no lo usa)" % r)
for r in sorted(refs & disco):
    exige(re.search(r"\.[0-9a-f]{8}\.(mp4|jpg)$", r), "sin huella de 8 cifras en el nombre: " + r)
    if r.endswith(".mp4"):
        exige(os.path.getsize(os.path.join(VID, r)) < 40 * 1024 * 1024, "vídeo de 40 MB o más: " + r)
exige('preload="none"' in vis, 'el reproductor debe llevar preload="none" (nada se descarga hasta tocar)')
exige("VIDEO_URL" not in h, "no debe estar: VIDEO_URL")
exige("Míralo en vídeo" in texto, "falta: Míralo en vídeo")

# Fuentes propias: lo que la página nombra existe, lleva huella y en la carpeta no sobra nada (más las licencias).
FUE = os.path.join(os.path.dirname(RUTA), "fuentes")
frefs = set(re.findall(r"fuentes/([a-z0-9.-]+\.woff2)", h))
fdisco = set(os.listdir(FUE)) if os.path.isdir(FUE) else set()
exige(frefs, "faltan las fuentes en portada/fuentes/")
for r in sorted(frefs - fdisco):
    fallos.append("la página nombra fuentes/%s y ese archivo no existe" % r)
for r in sorted(fdisco - frefs - {"LICENCIA-Fraunces.txt", "LICENCIA-IBM-Plex.txt"}):
    fallos.append("sobra en portada/fuentes: %s (la página no lo usa)" % r)
for r in sorted(frefs):
    exige(re.search(r"\.[0-9a-f]{8}\.woff2$", r), "sin huella de 8 cifras en el nombre: fuentes/" + r)
exige({"LICENCIA-Fraunces.txt", "LICENCIA-IBM-Plex.txt"} <= fdisco, "faltan las licencias de las fuentes en portada/fuentes/")

# Vista previa al compartir el enlace (WhatsApp, Facebook…): imagen con huella, que existe, ligera y de 1200×630.
COMP = os.path.join(os.path.dirname(RUTA), "compartir")
ims = re.findall(r'<meta property="og:image" content="https://misan\.do/compartir/([a-z0-9.-]+\.jpg)">', h)
exige(len(ims) == 1, "debe haber exactamente un og:image en https://misan.do/compartir/")
for im in ims:
    exige(re.search(r"\.[0-9a-f]{8}\.jpg$", im), "sin huella de 8 cifras en el nombre: compartir/" + im)
    ruta_im = os.path.join(COMP, im)
    if not os.path.isfile(ruta_im):
        fallos.append("la página nombra compartir/%s y ese archivo no existe" % im)
        continue
    datos = open(ruta_im, "rb").read()
    exige(len(datos) < 300 * 1024, "la imagen de compartir pesa 300 KB o más (WhatsApp la descarta)")
    # Tamaño del JPEG: se lee del primer marcador SOF.
    i, tam = 2, None
    while i + 9 < len(datos) and datos[i] == 0xFF:
        m, largo = datos[i + 1], int.from_bytes(datos[i + 2:i + 4], "big")
        if 0xC0 <= m <= 0xCF and m not in (0xC4, 0xC8, 0xCC):
            tam = (int.from_bytes(datos[i + 7:i + 9], "big"), int.from_bytes(datos[i + 5:i + 7], "big"))
            break
        i += 2 + largo
    exige(tam == (1200, 630), "la imagen de compartir debe medir 1200×630 (mide %s)" % (tam,))
    exige(('<meta name="twitter:image" content="https://misan.do/compartir/%s">' % im) in h, "twitter:image debe ser la misma imagen")
for sobra in sorted(set(os.listdir(COMP)) - set(ims)) if os.path.isdir(COMP) else []:
    fallos.append("sobra en portada/compartir: %s (la página no lo usa)" % sobra)
for t in ('<meta property="og:image:width" content="1200">', '<meta property="og:image:height" content="630">',
          '<meta name="twitter:card" content="summary_large_image">'):
    exige(t in h, "falta: " + t)
og_t = re.search(r'<meta property="og:title" content="([^"]+)">', h)
og_d = re.search(r'<meta property="og:description" content="([^"]+)">', h)
exige(og_t and len(og_t.group(1)) <= 60, "og:title: falta o pasa de 60 letras (se corta al compartir)")
exige(og_d and len(og_d.group(1)) <= 90, "og:description: falta o pasa de 90 letras (se corta al compartir)")

# Páginas legales (privacidad y términos): existen, están al día con el .dart y no tienen relleno.
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for nombre in ("privacidad", "terminos"):
    ruta = os.path.join(os.path.dirname(RUTA), nombre, "index.html")
    if not os.path.isfile(ruta):
        fallos.append("falta portada/%s/index.html" % nombre)
        continue
    pagina = open(ruta, encoding="utf-8").read()
    sin_css = re.sub(r"<style>.*?</style>", "", pagina, flags=re.S)
    exige(not re.search(r"\[[^\]\n]*\]", sin_css), "%s: quedan corchetes de relleno" % nombre)
    exige("{{" not in pagina, "%s: queda un hueco {{" % nombre)
    exige("<script" not in pagina, "%s: no debe llevar JavaScript" % nombre)
    exige('href="/terminos/"' in h and 'href="/privacidad/"' in h, "la portada debe enlazar a /terminos/ y /privacidad/")
gen = os.path.join(RAIZ, "tools", "generar_legales.py")
if os.path.isfile(gen):
    r = subprocess.run([sys.executable, "-I", gen, "--comprobar"], capture_output=True, text=True)
    exige(r.returncode == 0, "generar_legales.py --comprobar falla: " + (r.stdout + r.stderr).strip())
else:
    fallos.append("falta tools/generar_legales.py")

if fallos:
    print("FALLA:")
    for f in fallos:
        print(" -", f)
    sys.exit(1)
print("Todo bien: %d KB" % (len(h.encode("utf-8")) // 1024))
