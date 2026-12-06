"""Lee las llaves del proyecto de Supabase para las pruebas en la nube y las deja en archivos.

Uso: llaves_nube.py <carpeta>. Escribe <carpeta>/anon y, si el token lo permite, <carpeta>/servicio.
Nunca imprime las llaves (las enmascara en el registro). La de servicio solo se usa aquí, en GitHub:
jamás va en la app.
"""
import json
import os
import sys
import urllib.error
import urllib.request

REF = os.environ["SUPABASE_PROJECT_ID"]
TOKEN = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
DIR = sys.argv[1]
if not TOKEN:
    sys.exit("Falta el secreto SUPABASE_ACCESS_TOKEN")


def pedir(url):
    r = urllib.request.Request(url, headers={"Authorization": f"Bearer {TOKEN}", "User-Agent": "misan-ci"})
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        return e.code, None


estado, claves = pedir(f"https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true")
if estado != 200 or not isinstance(claves, list):
    estado, claves = pedir(f"https://api.supabase.com/v1/projects/{REF}/api-keys")
if estado != 200 or not isinstance(claves, list):
    sys.exit(f"No pude leer las claves del proyecto ({estado})")


def buscar(nombre, tipo):
    for c in claves:
        if c.get("name") == nombre and c.get("api_key"):
            return c["api_key"]
    for c in claves:
        if c.get("type") == tipo and c.get("api_key"):
            return c["api_key"]
    return None


anon = buscar("anon", "publishable")
servicio = os.environ.get("SUPABASE_SERVICE_ROLE_KEY") or buscar("service_role", "secret")
os.makedirs(DIR, exist_ok=True)
for nombre, valor in (("anon", anon), ("servicio", servicio)):
    # Una llave tapada («····») o demasiado corta no sirve: se trata como ausente.
    util = bool(valor) and len(valor) > 40 and "·" not in valor and "*" not in valor
    if util:
        print(f"::add-mask::{valor}")
        with open(os.path.join(DIR, nombre), "w", encoding="utf-8") as f:
            f.write(valor)
    print(f"llave {nombre}: {'leída' if util else 'NO disponible'}")
if not anon:
    sys.exit("El proyecto no tiene clave pública")
