#!/usr/bin/env python3
"""Limpia los archivos del almacén de cuentas que ya no existen (DB19: borrar_mi_cuenta no toca el almacén).

Con la llave de servicio lista las carpetas de primer nivel de «capturas» y «fotos» (cada una es el id de una persona)
y borra POR LA API del almacén los archivos de las carpetas cuyo id ya no está en auth.users.
Nunca toca carpetas de cuentas que existen. `--solo-ver` solo cuenta lo que borraría.
Variables: SUPABASE_URL, SUPABASE_SERVICE_KEY. Solo biblioteca estándar."""
import json
import os
import re
import sys
import urllib.error
import urllib.request

URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SERVICIO = os.environ.get("SUPABASE_SERVICE_KEY", "")
BUCKETS = ("capturas", "fotos")
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


def http(metodo, ruta, cuerpo=None):
    cab = {"apikey": SERVICIO, "Authorization": "Bearer " + SERVICIO, "Content-Type": "application/json"}
    datos = None if cuerpo is None else json.dumps(cuerpo).encode()
    req = urllib.request.Request(URL + ruta, data=datos, headers=cab, method=metodo)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            crudo, st = r.read().decode(), r.status
    except urllib.error.HTTPError as e:
        crudo, st = e.read().decode(errors="replace"), e.code
    try:
        return st, (json.loads(crudo) if crudo else None)
    except ValueError:
        return st, crudo


def cuentas_existentes():
    ids, pag = set(), 1
    while True:
        st, r = http("GET", f"/auth/v1/admin/users?page={pag}&per_page=200")
        if st >= 300 or not isinstance(r, dict):
            raise SystemExit(f"LIMPIEZA: no se pudo listar las cuentas ({st})")
        lote = r.get("users", [])
        if not lote:  # se sigue hasta una página vacía: no se confía en el tamaño de página del servidor
            return ids
        ids |= {u["id"] for u in lote}
        pag += 1


def cuenta_no_existe(persona_id):
    """Segunda comprobación antes de contar o borrar una carpeta: la cuenta, pedida por su id, da 404."""
    st, _ = http("GET", f"/auth/v1/admin/users/{persona_id}")
    return st == 404


def listar(bucket, prefijo):
    """Entradas de un prefijo (todas las páginas)."""
    salida, desde = [], 0
    while True:
        st, r = http("POST", f"/storage/v1/object/list/{bucket}", {"prefix": prefijo, "limit": 1000, "offset": desde})
        if st >= 300 or not isinstance(r, list):
            raise SystemExit(f"LIMPIEZA: no se pudo listar {bucket} ({st})")
        salida += r
        if len(r) < 1000:
            return salida
        desde += 1000


def archivos_de(bucket, carpeta):
    """Rutas de todos los archivos bajo una carpeta (entra en subcarpetas)."""
    rutas = []
    for e in listar(bucket, carpeta):
        ruta = f"{carpeta}/{e['name']}"
        if e.get("id") is None:  # subcarpeta
            rutas += archivos_de(bucket, ruta)
        else:
            rutas.append(ruta)
    return rutas


def main():
    if not (URL and SERVICIO):
        print("LIMPIEZA: faltan variables de entorno")
        return 1
    solo_ver = "--solo-ver" in sys.argv
    vivas = cuentas_existentes()
    if not vivas:
        print("LIMPIEZA: no hay cuentas (algo anda mal); no se toca nada")
        return 1
    carpetas = archivos_n = 0
    for bucket in BUCKETS:
        for e in listar(bucket, ""):
            nombre = e["name"]
            if e.get("id") is not None or not UUID.match(nombre) or nombre in vivas:
                continue  # archivo suelto, nombre raro o cuenta que existe: no se toca
            if not cuenta_no_existe(nombre):
                continue  # la cuenta sí existe (o no se pudo saber): no se toca
            rutas = archivos_de(bucket, nombre)
            carpetas += 1
            archivos_n += len(rutas)
            if rutas and not solo_ver:
                for i in range(0, len(rutas), 100):
                    st, r = http("DELETE", f"/storage/v1/object/{bucket}", {"prefixes": rutas[i:i + 100]})
                    if st >= 300:
                        print(f"LIMPIEZA: falló un borrado en {bucket} ({st})")
                        return 1
    print(f"LIMPIEZA: {carpetas} carpetas, {archivos_n} archivos" + (" (solo ver)" if solo_ver else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
