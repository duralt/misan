#!/usr/bin/env python3
"""Revisa que la página cumpla la política de contenido. Sin dependencias. Sale con 1 si encuentra algo."""
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
ARCHIVOS = ["index.html", "admin.css", "admin.js"]
fallos = []


def mal(archivo, linea, motivo):
    fallos.append(f"{archivo}:{linea}: {motivo}")


REGLAS_HTML = [
    (r"\sstyle\s*=", "atributo style"),
    (r"<script(?![^>]*\ssrc=)", "script en línea (sin src)"),
    (r"<style", "etiqueta <style>"),
    (r"\son[a-z]+\s*=", "manejador on…="),
    (r"javascript:", "URL javascript:"),
]
REGLAS_JS = [
    (r"setAttribute\(\s*['\"]style['\"]", "setAttribute('style')"),
    (r"\.innerHTML|\.outerHTML|insertAdjacentHTML|document\.write", "HTML armado con datos"),
    (r"\beval\s*\(|new\s+Function\s*\(", "eval / Function"),
    (r"cssText", "cssText"),
    (r"setAttribute\(\s*['\"]on", "setAttribute('on…')"),
]
REGLAS_TODAS = [
    (r"http://", "http://"),
    (r"https://", "dominio externo (https://)"),
    (r"(?<![:\w])//[a-z0-9-]+\.[a-z]{2,}", "dominio externo (//…)"),
    (r"eyJ[A-Za-z0-9_-]{15,}", "parece un JWT / llave"),
    (r"sb_(publishable|secret)_", "parece llave de Supabase"),
    (r"service_role", "menciona llave de servicio"),
    (r"['\"][A-Za-z0-9_+/=-]{40,}['\"]", "cadena larga que parece llave"),
]
REGLAS_CSS = [(r"@import", "@import"), (r"url\(\s*(?!['\"]?(?:fuentes/|data:))", "url() fuera de fuentes/")]

for nombre in ARCHIVOS:
    ruta = RAIZ / nombre
    if not ruta.exists():
        mal(nombre, 0, "no existe")
        continue
    reglas = list(REGLAS_TODAS)
    if nombre.endswith(".html"):
        reglas += REGLAS_HTML
    if nombre.endswith(".js"):
        reglas += REGLAS_JS
    if nombre.endswith(".css"):
        reglas += REGLAS_CSS
    for n, linea in enumerate(ruta.read_text(encoding="utf-8").splitlines(), 1):
        for patron, motivo in reglas:
            if re.search(patron, linea, re.I if nombre.endswith(".html") else 0):
                mal(nombre, n, motivo)

for extra in ("config.ejemplo.json",):
    t = (RAIZ / extra).read_text(encoding="utf-8")
    if re.search(r"eyJ|sb_|service_role", t):
        mal(extra, 1, "parece contener una llave real")
if (RAIZ / "config.json").exists() and "git" in " ".join(sys.argv):
    mal("config.json", 0, "no debe ir en el repositorio")

for f in (RAIZ / "fuentes").glob("*"):
    if f.suffix not in (".ttf", ".txt"):
        mal(f.name, 0, "archivo inesperado en fuentes/")

if fallos:
    print("FALLA:")
    print("\n".join("  " + f for f in fallos))
    sys.exit(1)
print("Bien: sin estilos ni scripts en línea, sin manejadores, sin dominios externos y sin llaves.")
