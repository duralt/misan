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
exige("Ver la historia animada" not in h, "no debe estar: Ver la historia animada (la película arranca sola)")
exige("Detener la animación" in h, "falta: Detener la animación")
exige("Mira cómo funciona" in texto, "falta: Mira cómo funciona")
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
