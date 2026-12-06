"""Mira (sin cambiar nada) si se puede crear el proyecto del piloto con el token que hay.
No imprime nombres, correos ni llaves: solo conteos, plan y región."""
import json
import os
import sys
import urllib.error
import urllib.request

TOKEN = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
REF = os.environ["SUPABASE_PROJECT_ID"]
if not TOKEN:
    sys.exit("Falta el secreto SUPABASE_ACCESS_TOKEN")


def pedir(ruta):
    r = urllib.request.Request("https://api.supabase.com" + ruta, headers={"Authorization": f"Bearer {TOKEN}", "User-Agent": "misan-ci"})
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        return e.code, None


st, proyectos = pedir("/v1/projects")
print(f"PILOTO: leer proyectos = {st}")
org = None
if st == 200 and isinstance(proyectos, list):
    for p in proyectos:
        if p.get("id") == REF or p.get("ref") == REF:
            org = p.get("organization_id")
            print(f"PILOTO: región del proyecto de pruebas = {p.get('region')}")
    mios = [p for p in proyectos if p.get("organization_id") == org]
    activos = [p for p in mios if str(p.get("status", "")).upper() not in ("INACTIVE", "REMOVED", "PAUSED")]
    print(f"PILOTO: proyectos en la organización = {len(mios)} (activos {len(activos)})")
    ya = [p for p in mios if p.get("name") == "MiSan Piloto"]
    print(f"PILOTO: ya existe «MiSan Piloto» = {'sí' if ya else 'no'}")
st, orgs = pedir("/v1/organizations")
print(f"PILOTO: leer organizaciones = {st}" + (f" ({len(orgs)})" if isinstance(orgs, list) else ""))
if org:
    st, o = pedir(f"/v1/organizations/{org}")
    print(f"PILOTO: leer organización = {st}; plan = {(o or {}).get('plan', '?')}")
st, _ = pedir(f"/v1/projects/{REF}/config/auth")
print(f"PILOTO: leer configuración de acceso = {st}")
