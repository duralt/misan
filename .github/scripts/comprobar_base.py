"""Comprueba, desde fuera, que alguien sin cuenta no puede leer ni escribir en la base de MiSan.

Usa la clave pública (anon) del proyecto, que es la misma que lleva la app. No cambia nada.
"""
import json
import os
import sys
import urllib.error
import urllib.request

REF = os.environ["SUPABASE_PROJECT_ID"]
TOKEN = os.environ["SUPABASE_ACCESS_TOKEN"]
BASE = f"https://{REF}.supabase.co/rest/v1"


def pedir(url, cabeceras, cuerpo=None):
    datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
    r = urllib.request.Request(url, data=datos, headers=cabeceras, method="POST" if datos else "GET")
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, resp.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


estado, texto = pedir(
    f"https://api.supabase.com/v1/projects/{REF}/api-keys",
    {"Authorization": f"Bearer {TOKEN}", "User-Agent": "misan-ci"},
)
if estado != 200:
    sys.exit(f"No pude leer las claves del proyecto ({estado})")
claves = json.loads(texto)
anon = next((c.get("api_key") for c in claves if c.get("name") == "anon" and c.get("api_key")), None) or next(
    (c.get("api_key") for c in claves if c.get("type") == "publishable" and c.get("api_key")), None
)
if not anon:
    sys.exit("El proyecto no tiene clave pública")
print(f"::add-mask::{anon}")
cab = {"apikey": anon, "Authorization": f"Bearer {anon}", "Content-Type": "application/json", "User-Agent": "misan-ci"}

fallos = []
for tabla in ("sanes", "personas", "personas_privado", "cuentas_cobro", "miembros", "miembros_contacto", "pagos", "mensajes"):
    estado, texto = pedir(f"{BASE}/{tabla}?select=*&limit=1", cab)
    bien = estado in (401, 403, 404)
    print(f"{'bien' if bien else 'MAL '}  leer {tabla}: {estado}")
    if not bien:
        fallos.append(f"un desconocido puede leer {tabla} ({estado}: {texto[:120]})")

estado, texto = pedir(f"{BASE}/rpc/crear_san", cab, {"p": {"nombre": "x"}})
bien = estado in (401, 403, 404)
print(f"{'bien' if bien else 'MAL '}  crear_san sin cuenta: {estado}")
if not bien:
    fallos.append(f"un desconocido puede llamar crear_san ({estado})")

estado, texto = pedir(f"{BASE}/rpc/ver_invitacion", cab, {"p_clave": "ZZZZ-ZZZZ"})
bien = estado == 200 and json.loads(texto) == []
print(f"{'bien' if bien else 'MAL '}  ver_invitacion con una clave que no existe: {estado} {texto[:80]}")
if not bien:
    fallos.append(f"ver_invitacion no responde como se espera ({estado}: {texto[:120]})")

if fallos:
    for f in fallos:
        print(f"::error::{f}")
    sys.exit(1)
print("Todo bien: sin cuenta no se ve ni se cambia nada.")
