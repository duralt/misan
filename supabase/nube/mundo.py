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
import sys
import urllib.error
import urllib.parse
import urllib.request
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


def preparar_cuentas(con_robots=True, sesiones_del_dueno=True):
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
        if not sesiones_del_dueno:
            q.nombre = q.etiqueta
            continue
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
    ok("las 2 cuentas del dueño están" + (" y se entra como ellas" if sesiones_del_dueno else ""))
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


# ---------------------------------------------------------------- ayudas de fechas
def mes_mas(d, k):
    m = d.month - 1 + k
    return date(d.year + m // 12, m % 12 + 1, 1)


def dia_en_mes(primero_de_mes, dia):
    import calendar
    return primero_de_mes.replace(day=min(dia, calendar.monthrange(primero_de_mes.year, primero_de_mes.month)[1]))


def fechas_quincenales(hoy, atras, n):
    """(fechas, dias): la primera hace `atras` días o más, con días del mes que valen en todos los meses."""
    f1 = hoy - timedelta(days=atras)
    while not (1 <= f1.day <= 13 or 16 <= f1.day <= 28):
        f1 -= timedelta(days=1)
    a = f1.day if f1.day <= 13 else f1.day - 15
    dias = [a, a + 15]
    fechas, mes = [], date(f1.year, f1.month, 1)
    while len(fechas) < n:
        for d in dias:
            f = mes.replace(day=d)
            if f >= f1 and len(fechas) < n:
                fechas.append(f)
        mes = mes_mas(mes, 1)
    return fechas, dias


def fechas_mensuales(primer, n):
    base = date(primer.year, primer.month, 1)
    return [primer] + [dia_en_mes(mes_mas(base, i), primer.day) for i in range(1, n)]


def armado_fechas(fechas):
    return [{"n": i + 1, "fecha": f.isoformat()} for i, f in enumerate(fechas)]


# ---------------------------------------------------------------- comprobante (JPEG pequeño; el almacén no admite PNG)
# Comprobante de prueba (JPEG pequeño generado una vez: el almacén de capturas solo admite image/jpeg)
COMPROBANTE_JPG = base64.b64decode(
    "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"
)


def subir_comprobante(q):
    """Sube un comprobante como `q` al almacén de capturas. Devuelve la ruta o None (y anota un salto una sola vez)."""
    ruta = f"{q.id}/mundo-{secrets.token_hex(5)}.jpg"
    req = urllib.request.Request(pn.URL + "/storage/v1/object/capturas/" + ruta, data=COMPROBANTE_JPG, method="POST",
                                 headers={"apikey": pn.ANON, "Authorization": "Bearer " + q.jwt, "Content-Type": "image/jpeg"})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return ruta if r.status < 300 else None
    except urllib.error.HTTPError as e:
        detalle = limpio(e.read().decode(errors="replace"))[:120]
    except Exception as e:  # noqa: BLE001
        detalle = type(e).__name__
    if "comprobante" not in lista_saltos:
        salto("comprobante", f"no se pudo subir la imagen ({detalle}): se paga sin comprobante")
    return None


# ---------------------------------------------------------------- lecturas de comprobación
def san_de(nombre, dueno_id):
    f = sv(f"sanes?nombre=eq.{urllib.parse.quote(nombre)}&organizadora_id=eq.{dueno_id}&select=id,estado,clave,cupo,orden")
    return f[0] if f else None


def miembros_de(san):
    return sv(f"miembros?san_id=eq.{san}&select=id,nombre,numeros,estado,persona_id,sin_app,rol&order=nombre") or []


def mi_fila(q, san):
    f = sv(f"miembros?san_id=eq.{san}&persona_id=eq.{q.id}&select=id,estado,numeros")
    return f[0] if f else None


def fechas_de(san):
    return sv(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n") or []


def salidas_de(san):
    return sv(f"salidas?san_id=eq.{san}&select=id,miembro_id,estado,toma_miembro_id") or []


def telefono_libre():
    for _ in range(20):
        t = "+1809555" + "".join(secrets.choice(string.digits) for _ in range(4))
        if t in {v[3] for v in ROBOTS.values()}:
            continue
        if sv(f"personas_privado?telefono=eq.{urllib.parse.quote(t)}&select=persona_id") == []:
            return t
    raise Corte("no hay un teléfono de relleno libre")


# ---------------------------------------------------------------- acciones comunes (siempre por las funciones de la app)
def aceptar_pendientes(san, org, quien_por_id, duenos_por_numeros):
    """Quien tiene fila de invitado la acepta. Los robots, con responder_invitacion; las cuentas del dueño, con el código
    personal (no tienen teléfono en la app, así que su fila lleva un teléfono de relleno). Devuelve cuántas aceptó."""
    filas = sv(f"miembros?san_id=eq.{san}&estado=eq.invitado&select=id,nombre,numeros,persona_id,sin_app") or []
    codigos = None
    n = 0
    for f in filas:
        if f.get("sin_app"):
            continue
        if f["persona_id"]:
            q = quien_por_id.get(f["persona_id"])
            if q is None or q.del_dueno:
                continue
            hacer(f"{q.etiqueta} acepta", q, "responder_invitacion", p_miembro=f["id"], p_acepta=True)
            n += 1
        else:
            q = duenos_por_numeros.get(float(f["numeros"]))
            if q is None or (f.get("nombre") or "").strip() != (q.nombre or "").strip():
                continue
            if codigos is None:
                r = hacer("invitaciones_del_san", org, "invitaciones_del_san", p_san=san)
                codigos = {x["miembro_id"]: x["codigo"] for x in lista(r)}
            cod = codigos.get(f["id"])
            if not cod:
                raise Corte(f"no hay código personal para la fila de {q.etiqueta}")
            hacer(f"{q.etiqueta} acepta con su código", q, "aceptar_invitacion", p_codigo=cod)
            n += 1
    return n


def sortear_y_empezar(san, org):
    """Sortea (si falta) y empieza el san. Devuelve True si quedó activo."""
    r = sv(f"sanes?id=eq.{san}&select=estado")
    if r and r[0]["estado"] == "activo":
        return True
    st, r = org.rpc("sortear_reparto", p_san=san)
    if st >= 300:
        if "ya se sorteó" not in msg(r):
            raise Corte(f"sortear_reparto -> {st} {limpio(msg(r))}")
    elif not (isinstance(r, dict) and r.get("ok")):
        raise Corte(f"sortear_reparto no encontró reparto: {limpio(msg(r))}")
    hacer("empezar", org, "activar_san", p_san=san)
    return True


def pagar_fecha(q, fecha_id):
    """Paga lo que `q` debe en esa fecha (según mis_pagos_de_fecha), con comprobante. Devuelve cuántos pagos mandó."""
    st, r = q.rpc("mis_pagos_de_fecha", p_fecha=fecha_id)
    if st >= 300:
        if st == 404:
            raise Corte("mis_pagos_de_fecha todavía no está en la base de producción")
        raise Corte(f"mis_pagos_de_fecha -> {st} {limpio(msg(r))}")
    n = 0
    for f in lista(r):
        if f.get("estado") != "pendiente" or not f.get("monto"):
            continue
        args = dict(p_fecha=fecha_id, p_para_miembro=f["para_miembro_id"], p_monto=f["monto"])
        ruta = subir_comprobante(q)
        if ruta:
            args["p_captura_path"] = ruta
        hacer(f"{q.etiqueta} paga", q, "enviar_pago", **args)
        n += 1
    return n


def confirmar_recibidos(q, san):
    """Quien recibe confirma lo que le enviaron en ese san. Devuelve cuántos."""
    m = mi_fila(q, san)
    if not m:
        return 0
    pagos = sv(f"pagos?para_miembro_id=eq.{m['id']}&estado=eq.enviado&select=id") or []
    for p in pagos:
        hacer(f"{q.etiqueta} confirma", q, "revisar_pago", p_pago=p["id"], p_estado="confirmado")
    return len(pagos)


# ---------------------------------------------------------------- sembrar
def crear(org, p):
    return hacer("crear_san", org, "crear_san", p=p)


def san_1(hoy, alexis, alex, robots, por_id):
    """«Robots · organizas tú»: organiza Alexis. Igual RD$1,000, quincenal, 5 personas, ya empezado, con pagos por confirmar y un atrasado."""
    ana, beto = robots["ana"], robots["beto"]
    s = san_de(N1, alexis.id)
    fechas, dias = fechas_quincenales(hoy, 3, 5)
    if not s:
        san = crear(alexis, {"nombre": N1, "modalidad": "igual", "frecuencia": "quincenal", "dias": dias, "cuota": 1000,
                             "cupo": 5, "primer_pago": fechas[0].isoformat(), "mis_numeros": 1, "entran_solos": True})
        gente = [
            {"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
            {"nombre": alex.nombre, "telefono": telefono_libre(), "numeros": 1},
            {"nombre": ana.nombre, "telefono": ana.telefono, "numeros": 1},
            {"nombre": beto.nombre, "telefono": beto.telefono, "numeros": 1},
            {"nombre": "Doña Tita", "numeros": 1, "sin_app": True},
        ]
        hacer("armar", alexis, "armar_san", p_san=san, p_fechas=armado_fechas(fechas), p_gente=gente)
        ok("N1. Alexis crea el san y lo arma (Alexis cobra primero; Doña Tita sin la app)")
    else:
        san = s["id"]
        info("N1. el san ya existía: se completa lo que falte")
    n = aceptar_pendientes(san, alexis, por_id, {1.0: alex})
    if n:
        ok(f"N1. aceptan la invitación {n} persona(s) (Ana y Beto por su cuenta; Alex con su código)")
    sortear_y_empezar(san, alexis)
    ok("N1. se sortea y se empieza")
    f1 = fechas_de(san)[0]["id"]
    ya = 0
    for q in (ana, alex):
        ya += pagar_fecha(q, f1)
    if ya:
        ok(f"N1. pagaron con comprobante: Ana y Alex ({ya} pago[s]); Beto no")
    return san


def san_2(hoy, alexis, alex, robots, por_id):
    """«Robots · organiza Ana»: san por números, RD$500, mensual, 6 números, tope 2, con ganancia 5 %."""
    ana, caro, dani = robots["ana"], robots["caro"], robots["dani"]
    s = san_de(N2, ana.id)
    fechas = fechas_mensuales(hoy, 3)
    if not s:
        san = crear(ana, {"nombre": N2, "modalidad": "por_numeros", "frecuencia": "mensual", "dias": [fechas[0].day],
                          "cuota": 500, "cupo": 6, "numeros_por_fecha": 2, "tope_por_persona": 2, "orden": "sorteo_app",
                          "primer_pago": fechas[0].isoformat(), "mis_numeros": 1, "ganancia_pct": 5, "entran_solos": False})
        gente = [
            {"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
            {"nombre": alexis.nombre, "telefono": telefono_libre(), "numeros": 2},
            {"nombre": alex.nombre, "telefono": telefono_libre(), "numeros": 1},
            {"nombre": caro.nombre, "telefono": caro.telefono, "numeros": 1, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
            {"nombre": dani.nombre, "telefono": dani.telefono, "numeros": 1, "cobros": [{"n": 3, "numeros": 1, "pedido": True}]},
        ]
        hacer("armar", ana, "armar_san", p_san=san, p_fechas=armado_fechas(fechas), p_gente=gente)
        ok("N2. Ana crea el san por números (tope 2, ganancia 5 %) y lo arma")
    else:
        san = s["id"]
        info("N2. el san ya existía: se completa lo que falte")
    n = aceptar_pendientes(san, ana, por_id, {2.0: alexis, 1.0: alex})
    if n:
        ok(f"N2. aceptan la invitación {n} persona(s) (Caro y Dani por su cuenta; Alexis y Alex con su código)")
    sortear_y_empezar(san, ana)
    ok("N2. se sortea y se empieza")
    f1 = fechas_de(san)[0]["id"]
    ya = 0
    for q in (caro, dani):
        ya += pagar_fecha(q, f1)
    conf = sum(confirmar_recibidos(q, san) for q in (ana, caro))
    if ya or conf:
        ok(f"N2. los robots pagaron la primera cuota ({ya} pago[s]) y Ana y Caro confirmaron {conf}")
    # Dani pide salir
    m = mi_fila(dani, san)
    if m and m["estado"] == "activo" and not [x for x in salidas_de(san) if x["miembro_id"] == m["id"]]:
        hacer("Dani pide salir", dani, "pedir_salida", p_san=san)
        ok("N2. Dani pide salir del san (queda buscando quién tome su número)")
    return san


def san_3(hoy, alexis, alex, robots, por_id):
    """«Robots · por empezar»: organiza Alex. Igual RD$2,000, mensual, 4 personas, en formación."""
    ana, beto = robots["ana"], robots["beto"]
    s = san_de(N3, alex.id)
    if not s:
        primer = hoy + timedelta(days=20)
        san = crear(alex, {"nombre": N3, "modalidad": "igual", "frecuencia": "mensual", "dias": [primer.day], "cuota": 2000,
                           "cupo": 4, "primer_pago": primer.isoformat(), "mis_numeros": 1, "entran_solos": True})
        ok("N3. Alex crea el san en formación (entran solos)")
    else:
        san = s["id"]
        info("N3. el san ya existía: se completa lo que falte")
    info_san = sv(f"sanes?id=eq.{san}&select=clave,estado")
    clave = info_san[0]["clave"] if info_san else None
    filas = miembros_de(san)
    if not any(x["persona_id"] == ana.id for x in filas):
        hacer("Ana se une con la clave", ana, "unirse_con_clave", p_clave=clave, p_numeros=1)
        ok("N3. Ana entra con la clave")
    if not any(x["persona_id"] == beto.id for x in filas):
        hacer("invitar a Beto", alex, "invitar", p_san=san, p_nombre=beto.nombre, p_telefono=beto.telefono, p_numeros=1)
        ok("N3. Alex invita a Beto con enlace personal (sin aceptar todavía)")
    return san


def sembrar():
    cuentas = preparar_cuentas()
    if not cuentas:
        return
    alexis, alex, robots = cuentas
    por_id = {q.id: q for q in [alexis, alex] + list(robots.values())}
    hoy = date.today()
    # el contador de avances de Beto vuelve a cero: su pago en «organizas tú» llega en la SEGUNDA corrida de avanzar
    poner_avances(robots["beto"], 0)
    sanes = {}
    for nombre, f in (("N1", san_1), ("N2", san_2), ("N3", san_3)):
        try:
            sanes[nombre] = f(hoy, alexis, alex, robots, por_id)
        except Corte as e:
            fallo(f"{nombre}", str(e))
        except Exception as e:  # noqa: BLE001
            fallo(f"{nombre}", f"{type(e).__name__} {e}")
    resumen(sanes, alexis, alex, robots, por_id)


# ---------------------------------------------------------------- resumen
def resumen(sanes, alexis, alex, robots, por_id):
    print("--- resumen del mundo", flush=True)
    hoy = date.today()
    for clave, nombre in (("N1", N1), ("N2", N2), ("N3", N3)):
        san = sanes.get(clave)
        if not san:
            info(f"{nombre}: no quedó armado")
            continue
        est = (sv(f"sanes?id=eq.{san}&select=estado") or [{}])[0].get("estado")
        gente = []
        for m in miembros_de(san):
            q = por_id.get(m["persona_id"])
            nom = q.etiqueta if q and q.del_dueno else (q.nombre if q else m["nombre"])
            if m.get("sin_app"):
                nom += " (sin la app)"
            gente.append(f"{nom} x{m['numeros']:g} {m['estado']}")
        info(f"{nombre}: {est}; " + "; ".join(gente))
    for q in (alexis, alex):
        por_confirmar = por_pagar = atrasados = invitaciones = 0
        for san in sanes.values():
            m = mi_fila(q, san)
            if not m:
                continue
            if m["estado"] == "invitado":
                invitaciones += 1
            por_confirmar += len(sv(f"pagos?para_miembro_id=eq.{m['id']}&estado=eq.enviado&select=id") or [])
            for f in fechas_de(san):
                fd = date.fromisoformat(f["fecha"])
                if fd > hoy:
                    continue
                st, r = q.rpc("mis_pagos_de_fecha", p_fecha=f["id"])
                for x in lista(r) if st < 300 else []:
                    if x.get("estado") == "pendiente":
                        por_pagar += 1
                        atrasados += fd < hoy - timedelta(days=1)
        for clave in ("N1", "N2", "N3"):
            san = sanes.get(clave)
            org = (sv(f"sanes?id=eq.{san}&select=organizadora_id") or [{}])[0].get("organizadora_id") if san else None
            if org != q.id:
                continue
            tarde = set()
            for f in fechas_de(san):
                if date.fromisoformat(f["fecha"]) < hoy - timedelta(days=1):
                    for e in sv(f"estado_cuotas?fecha_id=eq.{f['id']}&select=nombre,debe,confirmado,enviado") or []:
                        if e["debe"] > 0 and e["confirmado"] + e["enviado"] < e["debe"]:
                            tarde.add(e["nombre"])
            if tarde:
                info(f"{q.etiqueta}: en «{PREFIJO}{ {'N1': 'organizas tú', 'N2': 'organiza Ana', 'N3': 'por empezar'}[clave] }» tienen la cuota atrasada: " + ", ".join(sorted(tarde)))
        st, r = q.rpc("mis_avisos", p_limite=200)
        avisos = len([x for x in lista(r) if not x.get("leida")]) if st < 300 else None
        info(f"{q.etiqueta}: {por_confirmar} pago(s) por confirmar, {por_pagar} cuota(s) por pagar ({atrasados} atrasada[s]), "
             f"{invitaciones} invitación(es), avisos sin leer: {avisos if avisos is not None else 'n/d'}")


# ---------------------------------------------------------------- avanzar
def avances_de(q):
    st, r = http("GET", f"/auth/v1/admin/users/{q.id}", llave=pn.SERVICIO)
    meta = (r or {}).get("user_metadata") if st < 300 and isinstance(r, dict) else None
    return meta if isinstance(meta, dict) else {}


def poner_avances(q, n):
    meta = dict(avances_de(q))
    meta["mundo_avances"] = n
    st, r = http("PUT", f"/auth/v1/admin/users/{q.id}", {"user_metadata": meta}, llave=pn.SERVICIO)
    if st >= 300:
        salto("contador de avances", f"{st} {limpio(msg(r))}")
        return False
    return True


def sanes_del_mundo(permitidos):
    """Los sanes «Robots · » cuyo dueño es un robot del mundo o una de las 2 cuentas del dueño (doble guarda)."""
    filas = sv("sanes?nombre=like." + urllib.parse.quote(PREFIJO + "*") + "&select=id,nombre,estado,organizadora_id,cupo,orden") or []
    return [s for s in filas if s["nombre"].startswith(PREFIJO) and s["organizadora_id"] in permitidos]


def avanzar():
    usuarios = todos_los_usuarios()
    if usuarios is None:
        fallo("cuentas", "no se pudo listar las cuentas")
        return
    por_h = {huella(u.get("email")): u for u in usuarios}
    if HUELLA_ALEXIS not in por_h or HUELLA_ALEX not in por_h:
        fallo("cuentas del dueño", "falta una de las dos: no se hace nada")
        return
    cuentas = preparar_cuentas(sesiones_del_dueno=False)
    if not cuentas:
        return
    _, _, robots = cuentas
    permitidos = {por_h[HUELLA_ALEXIS]["id"], por_h[HUELLA_ALEX]["id"]} | {q.id for q in robots.values()}
    por_id = {q.id: q for q in robots.values()}
    sanes = sanes_del_mundo(permitidos)
    if not sanes:
        fallo("mundo", "no hay sanes «Robots · »: corre sembrar primero")
        return
    beto = robots["beto"]
    n = int(avances_de(beto).get("mundo_avances", 0) or 0) + 1
    poner_avances(beto, n)
    info(f"avance número {n} desde que se sembró")
    hoy = date.today()
    acciones = {k: [] for k in robots}
    for s in sorted(sanes, key=lambda x: x["nombre"]):
        san, nombre = s["id"], s["nombre"]
        try:
            filas = miembros_de(san)
            ids_robots = {m["persona_id"]: robots_por_id(robots)[m["persona_id"]] for m in filas if m["persona_id"] in {q.id for q in robots.values()}}
            # 1. aceptan invitaciones pendientes
            for m in filas:
                q = ids_robots.get(m["persona_id"])
                if q and m["estado"] == "invitado":
                    hacer(f"{q.etiqueta} acepta", q, "responder_invitacion", p_miembro=m["id"], p_acepta=True)
                    acciones[q.etiqueta].append(f"aceptó la invitación a «{nombre}»")
            # 2. san en formación organizado por un robot: si está completo, se sortea y se empieza
            org = robots_por_id(robots).get(s["organizadora_id"])
            est = (sv(f"sanes?id=eq.{san}&select=estado") or [{}])[0].get("estado")
            if org and est == "formando":
                filas = miembros_de(san)
                ocupados = sum(float(m["numeros"]) for m in filas if m["estado"] in ("activo", "invitado"))
                if ocupados >= s["cupo"] and not [m for m in filas if m["estado"] == "invitado"] and s["orden"] == "sorteo_app":
                    sortear_y_empezar(san, org)
                    acciones[org.etiqueta].append(f"sorteó y empezó «{nombre}»")
            # 3. salidas
            for sal in salidas_de(san):
                for _ in range(4):
                    x = (sv(f"salidas?id=eq.{sal['id']}&select=id,miembro_id,estado,toma_miembro_id") or [sal])[0]
                    toma = next((m for m in miembros_de(san) if m["id"] == x["toma_miembro_id"]), None)
                    if x["estado"] == "buscando" and org:
                        hacer(f"{org.etiqueta} toma el número", org, "tomar_numero", p_salida=x["id"])
                        acciones[org.etiqueta].append(f"tomó el número de quien salía en «{nombre}» (Lo tomo yo)")
                    elif x["estado"] == "esperando_persona" and toma and toma["persona_id"] in ids_robots:
                        q = ids_robots[toma["persona_id"]]
                        hacer(f"{q.etiqueta} responde la salida", q, "responder_salida", p_salida=x["id"], p_acepta=True)
                        acciones[q.etiqueta].append(f"aceptó tomar un número en «{nombre}»")
                    elif x["estado"] == "por_devolver" and toma and toma["persona_id"] in ids_robots:
                        q = ids_robots[toma["persona_id"]]
                        if not (sv(f"pagos?salida_id=eq.{x['id']}&estado=eq.enviado&select=id") or []):
                            st, r = q.rpc("cuenta_de_salida", p_salida=x["id"])
                            falta = lista(r)[0]["falta"] if st < 300 and lista(r) else 0
                            if falta > 0:
                                args = dict(p_salida=x["id"], p_monto=falta)
                                ruta = subir_comprobante(q)
                                if ruta:
                                    args["p_captura_path"] = ruta
                                hacer(f"{q.etiqueta} devuelve", q, "pagar_devolucion", **args)
                                acciones[q.etiqueta].append(f"devolvió RD${falta} de la salida en «{nombre}»")
                        break
                    else:
                        break
            # 4. pagan sus cuotas de las fechas ya cobrables
            est = (sv(f"sanes?id=eq.{san}&select=estado") or [{}])[0].get("estado")
            if est == "activo":
                for f in fechas_de(san):
                    if date.fromisoformat(f["fecha"]) > hoy:
                        continue
                    for m in miembros_de(san):
                        q = ids_robots.get(m["persona_id"])
                        if not q or m["estado"] != "activo":
                            continue
                        if q.etiqueta == "beto" and nombre == N1 and n < 2:
                            continue
                        k = pagar_fecha(q, f["id"])
                        if k:
                            acciones[q.etiqueta].append(f"pagó {k} cuota(s) con comprobante en «{nombre}»")
            # 5. confirman lo que les enviaron
            for m in miembros_de(san):
                q = ids_robots.get(m["persona_id"])
                if q:
                    k = confirmar_recibidos(q, san)
                    if k:
                        acciones[q.etiqueta].append(f"confirmó {k} pago(s) recibido(s) en «{nombre}»")
        except Corte as e:
            fallo(f"avanzar en «{nombre}»", str(e))
        except Exception as e:  # noqa: BLE001
            fallo(f"avanzar en «{nombre}»", f"{type(e).__name__} {e}")
    if n < 2:
        acciones["beto"].append("no pagó «organizas tú»: se queda atrasado (paga en el segundo avance)")
    for k, q in robots.items():
        info(f"{q.nombre}: " + ("; ".join(acciones[k]) if acciones[k] else "nada que hacer"))
    ok("los robots avanzaron")


def robots_por_id(robots):
    return {q.id: q for q in robots.values()}


# ---------------------------------------------------------------- borrar
def borrar_san(sid, nombre, organizadora_id, permitidos):
    """Doble guarda: nombre con el prefijo exacto Y dueño en la lista. Quita pagos, cobros, cubiertas, salidas y el san."""
    if not nombre.startswith(PREFIJO) or organizadora_id not in permitidos:
        raise RuntimeError("se negó a borrar un san que no es del mundo")
    st, fechas = http("GET", f"/rest/v1/fechas?san_id=eq.{sid}&select=id", llave=pn.SERVICIO)
    ids = ",".join(f["id"] for f in fechas) if isinstance(fechas, list) else ""
    if ids:
        http("PATCH", f"/rest/v1/cubiertas?san_id=eq.{sid}", {"pago_id": None}, llave=pn.SERVICIO)
        st, r = http("DELETE", f"/rest/v1/pagos?fecha_id=in.({ids})", llave=pn.SERVICIO)
        if st >= 300:
            fallo("borrar: pagos de un san", f"{st} {msg(r)}")
        http("DELETE", f"/rest/v1/cobros?fecha_id=in.({ids})", llave=pn.SERVICIO)
    http("DELETE", f"/rest/v1/cubiertas?san_id=eq.{sid}", llave=pn.SERVICIO)
    http("DELETE", f"/rest/v1/salidas?san_id=eq.{sid}", llave=pn.SERVICIO)
    st, r = http("DELETE", f"/rest/v1/sanes?id=eq.{sid}", llave=pn.SERVICIO)
    if st >= 300:
        fallo("borrar: un san", f"{st} {limpio(msg(r))}")
        return False
    return True


def borrar_comprobantes(persona_id):
    """Solo las imágenes que este guion subió (mundo-*.jpg) en la carpeta de esa cuenta."""
    st, r = http("POST", "/storage/v1/object/list/capturas", {"prefix": persona_id, "limit": 1000}, llave=pn.SERVICIO)
    if st >= 300 or not isinstance(r, list):
        return 0
    rutas = [f"{persona_id}/{o['name']}" for o in r if str(o.get("name", "")).startswith("mundo-")]
    if rutas:
        http("DELETE", "/storage/v1/object/capturas", {"prefixes": rutas}, llave=pn.SERVICIO)
    return len(rutas)


def borrar():
    usuarios = todos_los_usuarios()
    if usuarios is None:
        fallo("cuentas", "no se pudo listar las cuentas")
        return
    por_h = {huella(u.get("email")): u for u in usuarios}
    if HUELLA_ALEXIS not in por_h or HUELLA_ALEX not in por_h:
        fallo("cuentas del dueño", "falta una de las dos: no se borra nada")
        return
    dueno_ids = {por_h[HUELLA_ALEXIS]["id"], por_h[HUELLA_ALEX]["id"]}
    robots_u = {u["id"]: u for u in usuarios if (u.get("email") or "").lower() in {v[0] for v in ROBOTS.values()}}
    permitidos = dueno_ids | set(robots_u)
    sanes = sanes_del_mundo(permitidos)
    n = 0
    for s in sanes:
        n += borrar_san(s["id"], s["nombre"], s["organizadora_id"], permitidos)
    ok(f"borrar. {n} san(es) «Robots · » borrado(s)")
    imgs = sum(borrar_comprobantes(pid) for pid in permitidos)
    ok(f"borrar. {imgs} comprobante(s) borrado(s)")
    cuentas = 0
    for uid, u in robots_u.items():
        correo = (u.get("email") or "").lower()
        if correo not in {v[0] for v in ROBOTS.values()} or not correo.endswith(DOMINIO_ROBOTS) or uid in dueno_ids:
            raise RuntimeError("se negó a borrar una cuenta que no es de un robot del mundo")
        st, r = http("DELETE", f"/auth/v1/admin/users/{uid}", llave=pn.SERVICIO)
        if st >= 300:
            fallo("borrar. una cuenta robot", f"{st} {limpio(msg(r))}")
        else:
            cuentas += 1
    ok(f"borrar. {cuentas} cuenta(s) robot borrada(s); las 2 cuentas del dueño y sus otros sanes no se tocaron")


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
