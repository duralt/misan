#!/usr/bin/env python3
"""Mundo de prueba de MiSan: sanes que se QUEDAN, con robots como compañeros de las 2 cuentas del dueño.

Uso: mundo.py <sembrar|avanzar|borrar>   (variables SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_KEY)

Reglas (ver README.md):
- Las 2 cuentas del dueño se reconocen SOLO por la huella SHA-256 de su correo. Nunca se imprimen ni se escriben
  correos, llaves, tokens ni teléfonos. Jamás se borran ni se les cambia nada de la cuenta; solo se actúa COMO ellas
  (sesión por enlace mágico, sin mandar correo) en lo que el guion lista, con las funciones públicas de la app.
- Los robots viven en robot-*@mundo.misan.test (no terminan en @misan.test: el barrido de las otras pruebas no los toca).
- La llave de servicio solo sirve para cuentas, lecturas de comprobación y `borrar`.
"""
import base64
import hashlib
import json
import re
import secrets
import string
import struct
import sys
import urllib.error
import urllib.parse
import urllib.request
import zlib
from datetime import date, timedelta

import pruebas_nube as pn

http, msg, lista = pn.http, pn.msg, pn.lista

HUELLA_ALEXIS = "99d240fe6560d6ee97db2a12c5b160958283bece7e6f62e457294e3e9ba149e8"
HUELLA_ALEX = "318920a9d626823219b42c6b51035a92ad3c77bec00393b6ad663d30f4d409d8"
PREFIJO = "Robots · "
N1 = PREFIJO + "organizas tú"
N2 = PREFIJO + "organiza Ana"
N3 = PREFIJO + "por empezar"
DOMINIO_ROBOTS = "@mundo.misan.test"
ROBOTS = {  # clave -> (correo, nombre, apellido, teléfono de relleno)
    "ana": ("robot-ana" + DOMINIO_ROBOTS, "Ana", "Robot", "+18095559101"),
    "beto": ("robot-beto" + DOMINIO_ROBOTS, "Beto", "Robot", "+18095559102"),
    "caro": ("robot-caro" + DOMINIO_ROBOTS, "Caro", "Robot", "+18095559103"),
    "dani": ("robot-dani" + DOMINIO_ROBOTS, "Dani", "Robot", "+18095559104"),
}
CERO = "00000000-0000-0000-0000-000000000000"

bien = mal = saltos = 0
lista_saltos = []


# ---------------------------------------------------------------- salida sin secretos
def limpio(t):
    t = pn.limpio(t)
    t = re.sub(r"[\w.+\-]+@[\w\-]+(\.[\w\-]+)+", "[correo]", t)
    t = re.sub(r"\b[0-9a-f]{64}\b", "[huella]", t)
    return t


def ok(que):
    global bien
    bien += 1
    print(f"bien  mundo. {que}", flush=True)


def fallo(que, detalle=""):
    global mal
    mal += 1
    print(f"MAL   mundo. {que}: {limpio(detalle)}", flush=True)


def salto(que, por_que):
    global saltos
    saltos += 1
    lista_saltos.append(que)
    print(f"salto mundo. {que}: {limpio(por_que)}", flush=True)


def info(t):
    print(f"      {limpio(t)}", flush=True)


class Corte(Exception):
    """Un paso del que dependen los siguientes no se pudo hacer: se corta ese san."""


# ---------------------------------------------------------------- personas
class Quien:
    """Una cuenta con la que se actúa: robot o una de las 2 del dueño. `nombre` es la etiqueta que se imprime."""

    def __init__(self, etiqueta, nombre):
        self.etiqueta = etiqueta
        self.nombre = nombre  # como la ve la app
        self.id = None
        self.jwt = None
        self.telefono = None
        self.del_dueno = False

    def get(self, ruta):
        return http("GET", "/rest/v1/" + ruta, llave=pn.ANON, jwt=self.jwt)

    def rpc(self, fn, **args):
        return http("POST", "/rest/v1/rpc/" + fn, args, llave=pn.ANON, jwt=self.jwt)


def hacer(que, quien, fn, **args):
    """Llama una función como `quien`. Si falla, registra y corta ese san (Corte)."""
    st, r = quien.rpc(fn, **args)
    if st >= 300:
        raise Corte(f"{que}: {fn} -> {st} {limpio(msg(r))}")
    return r


def intentar(quien, fn, **args):
    st, r = quien.rpc(fn, **args)
    return st < 300, r


def sv(ruta):
    st, r = http("GET", "/rest/v1/" + ruta, llave=pn.SERVICIO)
    return r if st < 300 and isinstance(r, list) else None


def todos_los_usuarios():
    usuarios = []
    for pagina in range(1, 30):
        st, r = http("GET", f"/auth/v1/admin/users?page={pagina}&per_page=200", llave=pn.SERVICIO)
        if st >= 300 or not isinstance(r, dict):
            return None
        lote = r.get("users", [])
        usuarios += lote
        if len(lote) < 200:
            break
    return usuarios


def huella(correo):
    return hashlib.sha256((correo or "").strip().lower().encode()).hexdigest()


def clave_nueva():
    return "".join(secrets.choice(string.ascii_letters + string.digits) for _ in range(32))


def entrar_con_clave(correo, clave):
    st, r = http("POST", "/auth/v1/token?grant_type=password", {"email": correo, "password": clave}, llave=pn.ANON)
    if st >= 300 or not isinstance(r, dict) or "access_token" not in r:
        return None
    return r["access_token"]


def sesion_como(correo):
    """Sesión de una cuenta del dueño sin mandar correo ni tocar su clave: enlace mágico del administrador y verificación."""
    st, r = http("POST", "/auth/v1/admin/generate_link", {"type": "magiclink", "email": correo}, llave=pn.SERVICIO)
    if st >= 300 or not isinstance(r, dict):
        return None, f"generate_link {st} {limpio(msg(r))}"
    th = r.get("hashed_token") or (r.get("properties") or {}).get("hashed_token")
    if not th:
        return None, "generate_link sin hashed_token (llaves: " + ",".join(sorted(r.keys())) + ")"
    st, r = http("POST", "/auth/v1/verify", {"type": "magiclink", "token_hash": th}, llave=pn.ANON)
    if st >= 300 or not isinstance(r, dict) or "access_token" not in r:
        return None, f"verify {st} {limpio(msg(r))}"
    return r["access_token"], ""


def persona_de(q):
    st, r = q.get(f"personas?id=eq.{q.id}&select=nombre,apellido")
    f = lista(r)[0] if lista(r) else {}
    return (f.get("nombre") or "").strip(), (f.get("apellido") or "").strip()


def preparar_cuentas(con_robots=True):
    """Devuelve (alexis, alex, robots{clave:Quien}). Si falta una cuenta del dueño: MAL y None."""
    usuarios = todos_los_usuarios()
    if usuarios is None:
        fallo("cuentas", "no se pudo listar las cuentas")
        return None
    por_huella = {huella(u.get("email")): u for u in usuarios}
    ua, ub = por_huella.get(HUELLA_ALEXIS), por_huella.get(HUELLA_ALEX)
    if not ua or not ub:
        fallo("cuentas del dueño", f"falta {'Alexis' if not ua else ''}{' y ' if not ua and not ub else ''}{'Alex' if not ub else ''}: no se hace nada")
        return None
    alexis, alex = Quien("Alexis", None), Quien("Alex", None)
    alexis.del_dueno = alex.del_dueno = True
    for q, u in ((alexis, ua), (alex, ub)):
        q.id = u["id"]
        jwt, por_que = sesion_como(u["email"])
        if not jwt:
            fallo(f"sesión como {q.etiqueta}", por_que)
            return None
        q.jwt = jwt
        nom, ape = persona_de(q)
        q.nombre = (nom + " " + ape).strip() or q.etiqueta
        priv = sv(f"personas_privado?persona_id=eq.{q.id}&select=telefono,telefono_validado_en")
        f = priv[0] if priv else {}
        q.telefono = f.get("telefono")
        q.tel_validado = bool(f.get("telefono_validado_en"))
    ok("las 2 cuentas del dueño están y se entra como ellas")
    robots = {}
    if con_robots:
        for k, (correo, nom, ape, tel) in ROBOTS.items():
            q = Quien(k, f"{nom} {ape}")
            u = next((x for x in usuarios if (x.get("email") or "").lower() == correo), None)
            clave = clave_nueva()
            if u is None:
                st, r = http("POST", "/auth/v1/admin/users", {
                    "email": correo, "password": clave, "email_confirm": True,
                    "phone": tel.lstrip("+"), "phone_confirm": True,
                    "user_metadata": {"nombre": nom, "apellido": ape},
                }, llave=pn.SERVICIO)
                if st >= 300 or not isinstance(r, dict) or "id" not in r:
                    fallo(f"crear robot {nom}", f"{st} {limpio(msg(r))}")
                    return None
                q.id = r["id"]
            else:
                q.id = u["id"]
                st, r = http("PUT", f"/auth/v1/admin/users/{q.id}", {"password": clave}, llave=pn.SERVICIO)
                if st >= 300:
                    fallo(f"clave nueva del robot {nom}", f"{st} {limpio(msg(r))}")
                    return None
            q.jwt = entrar_con_clave(correo, clave)
            if not q.jwt:
                fallo(f"entrar como el robot {nom}", "no entró")
                return None
            q.telefono = tel
            st, r = http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": q.id, "p_telefono": tel}, llave=pn.SERVICIO)
            if st >= 300:
                salto(f"validar_telefono de {nom}", f"{st} {limpio(msg(r))}")
            robots[k] = q
        ok("los 4 robots existen, con clave nueva, y entran")
    return alexis, alex, robots


# ---------------------------------------------------------------- sembrar (se completa abajo)
def sembrar():
    cuentas = preparar_cuentas()
    if not cuentas:
        return
    alexis, alex, robots = cuentas
    for q in (alexis, alex):
        info(f"{q.etiqueta}: teléfono {'sí' if q.telefono else 'no'}, validado {'sí' if q.tel_validado else 'no'}")


def avanzar():
    pass


def borrar():
    pass


def main():
    if not (pn.URL and pn.ANON and pn.SERVICIO):
        print("MAL   mundo. faltan variables de entorno (URL o llaves)")
        print("RESULTADO: 0 bien, 1 mal, 0 saltos")
        return 1
    accion = sys.argv[1] if len(sys.argv) > 1 else ""
    if accion not in ("sembrar", "avanzar", "borrar"):
        print("MAL   mundo. uso: mundo.py <sembrar|avanzar|borrar>")
        print("RESULTADO: 0 bien, 1 mal, 0 saltos")
        return 1
    print(f"mundo: {accion}", flush=True)
    try:
        {"sembrar": sembrar, "avanzar": avanzar, "borrar": borrar}[accion]()
    except Exception as e:  # noqa: BLE001
        fallo(f"{accion}", f"{type(e).__name__} {e}")
    print(f"RESULTADO: {bien} bien, {mal} mal, {saltos} saltos", flush=True)
    return 1 if mal else 0


if __name__ == "__main__":
    sys.exit(main())
