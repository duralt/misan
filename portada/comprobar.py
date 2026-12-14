#!/usr/bin/env python3
"""Comprueba portada/index.html. Sale con error si algo falla."""
import os, re, sys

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
for t in ("por WhatsApp.</h3>", 'id="gente"', 'id="capsulas"', 'id="contacto"'):
    exige(t not in h, "no debe estar: " + t)
exige(len(h.encode("utf-8")) < 600 * 1024, "pesa 600 KB o más")

if fallos:
    print("FALLA:")
    for f in fallos:
        print(" -", f)
    sys.exit(1)
print("Todo bien: %d KB" % (len(h.encode("utf-8")) // 1024))
