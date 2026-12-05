"""Escribe en un archivo la clave pública (anon) del proyecto de Supabase de MiSan.

Es la clave que lleva la app conectada: es pública por diseño (los permisos los pone la base),
pero se lee aquí para no escribirla a mano en el repositorio. Uso: llave_publica.py <archivo>
"""
import json
import os
import sys
import urllib.error
import urllib.request

REF = os.environ["SUPABASE_PROJECT_ID"]
TOKEN = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
if not TOKEN:
    sys.exit("Falta el secreto SUPABASE_ACCESS_TOKEN")
r = urllib.request.Request(
    f"https://api.supabase.com/v1/projects/{REF}/api-keys",
    headers={"Authorization": f"Bearer {TOKEN}", "User-Agent": "misan-ci"},
)
try:
    with urllib.request.urlopen(r, timeout=30) as resp:
        claves = json.loads(resp.read().decode())
except urllib.error.HTTPError as e:
    sys.exit(f"No pude leer las claves del proyecto ({e.code})")
anon = next((c.get("api_key") for c in claves if c.get("name") == "anon" and c.get("api_key")), None) or next(
    (c.get("api_key") for c in claves if c.get("type") == "publishable" and c.get("api_key")), None
)
if not anon:
    sys.exit("El proyecto no tiene clave pública")
print(f"::add-mask::{anon}")
with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write(anon)
print("Clave pública leída.")
