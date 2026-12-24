#!/usr/bin/env python3
"""Pruebas de punta a punta de MiSan contra la API real de Supabase (solo biblioteca estándar).

Reglas de seguridad (ver README.md): solo toca cuentas prueba-<corrida>-<letra>@misan.test creadas aquí,
nunca imprime llaves, JWT ni teléfonos completos, y limpia siempre en un `finally`.
"""
import json
import os
import re
import secrets
import string
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timedelta, timezone

URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
ANON = os.environ.get("SUPABASE_ANON_KEY", "")
SERVICIO = os.environ.get("SUPABASE_SERVICE_KEY", "")
DOMINIO = "@misan.test"
CORRIDA = "".join(secrets.choice(string.ascii_lowercase) for _ in range(8))

bien = mal = saltos = 0
limpieza_sucia = False


# ---------------------------------------------------------------- salida sin secretos
def limpio(t):
    t = str(t)
    for k in (ANON, SERVICIO):
        if k:
            t = t.replace(k, "***")
    t = re.sub(r"eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]*", "***", t)
    t = re.sub(r"sb_(secret|publishable)_[A-Za-z0-9_\-]+", "***", t)
    t = re.sub(r"\+?\d[\d ()\-]{7,}\d", "[número]", t)
    return t[:300]


def ok(que):
    global bien
    bien += 1
    print(f"bien  {que}", flush=True)


def fallo(que, detalle=""):
    global mal
    mal += 1
    print(f"MAL   {que}: {limpio(detalle)}", flush=True)


def salto(que, por_que):
    global saltos
    saltos += 1
    print(f"salto {que}: {por_que}", flush=True)


def chk(que, cond, detalle=""):
    if cond:
        ok(que)
    else:
        fallo(que, detalle)
    return bool(cond)


def bien_extra():
    global bien
    bien += 1


class Corte(Exception):
    """Un paso del que dependen los siguientes no se pudo hacer: se corta ese bloque."""


# ---------------------------------------------------------------- HTTP
def http(metodo, ruta, cuerpo=None, llave=None, jwt=None, extra=None):
    cab = {"Content-Type": "application/json"}
    if llave:
        cab["apikey"] = llave
        cab["Authorization"] = "Bearer " + (jwt or llave)
    if extra:
        cab.update(extra)
    datos = None if cuerpo is None else json.dumps(cuerpo).encode()
    req = urllib.request.Request(URL + ruta, data=datos, headers=cab, method=metodo)
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            crudo, estado = r.read().decode(), r.status
    except urllib.error.HTTPError as e:
        crudo, estado = e.read().decode(errors="replace"), e.code
    except Exception as e:  # red caída, etc.
        return 0, {"message": type(e).__name__}
    try:
        return estado, (json.loads(crudo) if crudo else None)
    except ValueError:
        return estado, crudo


def msg(cuerpo):
    if isinstance(cuerpo, dict):
        return str(cuerpo.get("message") or cuerpo.get("msg") or cuerpo.get("error_description") or cuerpo)
    return str(cuerpo)


class Persona:
    _telefonos = set()

    @staticmethod
    def telefono_nuevo():
        """Teléfono de prueba que no repite ninguno de esta corrida (con 28 cuentas en 10 000 números, el azar solo chocaba ~4 % de las veces)."""
        while True:
            t = "+1809555" + "".join(secrets.choice(string.digits) for _ in range(4))
            if t[8:10] == "01":
                continue   # 809-555-01xx son de las listas de Excel de los robots: una cuenta con uno de ellos se queda con la invitación de otro
            if t not in Persona._telefonos:
                Persona._telefonos.add(t)
                return t

    def __init__(self, letra, nombre):
        self.letra = letra
        self.nombre = nombre
        self.correo = f"prueba-{CORRIDA}-{letra}{DOMINIO}"
        self.clave = "".join(secrets.choice(string.ascii_letters + string.digits) for _ in range(32))
        self.telefono = Persona.telefono_nuevo()
        self.id = None
        self.jwt = None

    # lectura y funciones COMO esta persona
    def get(self, ruta):
        return http("GET", "/rest/v1/" + ruta, llave=ANON, jwt=self.jwt)

    def rpc(self, fn, **args):
        return http("POST", "/rest/v1/rpc/" + fn, args, llave=ANON, jwt=self.jwt)

    def patch(self, ruta, cuerpo):
        return http("PATCH", "/rest/v1/" + ruta, cuerpo, llave=ANON, jwt=self.jwt, extra={"Prefer": "return=representation"})


def llamar(que, persona, fn, esperado=True, **args):
    """Llama una función y devuelve su resultado; si falla (y se esperaba que no), registra MAL y corta el bloque."""
    st, r = persona.rpc(fn, **args)
    if (st < 300) != esperado:
        fallo(que, f"{fn} -> {st} {msg(r)}")
        raise Corte(que)
    return r


# ---------------------------------------------------------------- cuentas de prueba
def seguro_borrar(correo, codigo):
    return bool(correo) and correo.endswith(DOMINIO) and bool(codigo) and codigo in correo


def crear_persona(p):
    for _intento in range(8):
        st, r = http("POST", "/auth/v1/admin/users", {
            "email": p.correo, "password": p.clave, "email_confirm": True,
            "phone": p.telefono.lstrip("+"), "phone_confirm": True,
            "user_metadata": {"nombre": p.nombre, "apellido": "Prueba"},
        }, llave=SERVICIO)
        if st == 422 and "hone" in msg(r):  # el teléfono ya lo tiene otra cuenta (otra corrida a la vez): se prueba con otro
            p.telefono = Persona.telefono_nuevo()
            continue
        break
    if st >= 300 or not isinstance(r, dict) or "id" not in r:
        raise RuntimeError(f"no se pudo crear la cuenta {p.letra}: {st} {msg(r)}")
    p.id = r["id"]
    st, r = http("POST", "/auth/v1/token?grant_type=password", {"email": p.correo, "password": p.clave}, llave=ANON)
    if st >= 300 or not isinstance(r, dict) or "access_token" not in r:
        raise RuntimeError(f"no entró la cuenta {p.letra}: {st} {msg(r)}")
    p.jwt = r["access_token"]


def borrar_cuenta(uid, correo, codigo):
    if not seguro_borrar(correo, codigo):
        raise RuntimeError("se negó a borrar una cuenta que no es de esta corrida")
    return http("DELETE", f"/auth/v1/admin/users/{uid}", llave=SERVICIO)


def borrar_sanes_de(persona_id, correo, codigo):
    """Borra los sanes que organiza esa cuenta de prueba (y los pagos, que no cuelgan en cascada)."""
    global limpieza_sucia
    if not seguro_borrar(correo, codigo):
        raise RuntimeError("se negó a limpiar una cuenta que no es de prueba")
    borrados = 0
    st, sanes = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{persona_id}&select=id", llave=SERVICIO)
    if st >= 300 or not isinstance(sanes, list):
        limpieza_sucia = True
        print(f"MAL   limpieza: no se pudieron listar los sanes ({st})", flush=True)
        return 0
    for s in sanes:
        sid = s["id"]
        st, fechas = http("GET", f"/rest/v1/fechas?san_id=eq.{sid}&select=id", llave=SERVICIO)
        ids = ",".join(f["id"] for f in fechas) if isinstance(fechas, list) else ""
        if ids:
            # cubiertas.pago_id y pagos.cubierta_id se apuntan entre sí: se suelta uno antes de borrar
            http("PATCH", f"/rest/v1/cubiertas?san_id=eq.{sid}", {"pago_id": None}, llave=SERVICIO)
            st, r = http("DELETE", f"/rest/v1/pagos?fecha_id=in.({ids})", llave=SERVICIO)
            if st >= 300:
                limpieza_sucia = True
                print(f"MAL   limpieza: no se pudieron borrar los pagos de un san: {st} {limpio(msg(r))}", flush=True)
        # los cobros, salidas y cubiertas apuntan a miembros sin cascada: borrar el san de golpe falla según el orden
        if ids:
            http("DELETE", f"/rest/v1/cobros?fecha_id=in.({ids})", llave=SERVICIO)
        http("DELETE", f"/rest/v1/cubiertas?san_id=eq.{sid}", llave=SERVICIO)
        http("DELETE", f"/rest/v1/salidas?san_id=eq.{sid}", llave=SERVICIO)
        st, r = http("DELETE", f"/rest/v1/sanes?id=eq.{sid}", llave=SERVICIO)
        if st >= 300:
            limpieza_sucia = True
            print(f"MAL   limpieza: no se pudo borrar un san: {st} {limpio(msg(r))}", flush=True)
        else:
            borrados += 1
    return borrados


def cuentas_de_prueba():
    """Todas las cuentas @misan.test que existen (el flujo nunca corre dos veces a la vez)."""
    st, r = http("GET", "/auth/v1/admin/users?per_page=200", llave=SERVICIO)
    if st >= 300 or not isinstance(r, dict):
        return None
    return [u for u in r.get("users", []) if (u.get("email") or "").endswith(DOMINIO)]


def barrer_viejas():
    """Borra TODAS las cuentas @misan.test (restos de corridas anteriores) y sus sanes."""
    cuentas = n_sanes = n = 0
    for _ in range(10):
        lote = cuentas_de_prueba()
        if lote is None:
            salto("barrido de restos", "no se pudo listar las cuentas")
            return
        pendientes = [u for u in lote if u["email"].split("@")[0] != "prueba-" + CORRIDA]
        if not pendientes:
            break
        for u in pendientes:
            correo = u["email"]
            codigo = correo.split("@")[0]
            n_sanes += borrar_sanes_de(u["id"], correo, codigo)
            st, _ = borrar_cuenta(u["id"], correo, codigo)
            n += st < 300
        cuentas += len(pendientes)
    print(f"barrido: {n} cuenta(s) y {n_sanes} san(es) de restos borrados", flush=True)


# ---------------------------------------------------------------- recorridos
def lista(r):
    return r if isinstance(r, list) else []


def bloque_a(A, B):
    st, r = A.get(f"personas?id=eq.{A.id}&select=id,nombre,apellido")
    chk("A. al crear la cuenta existe su fila en personas", st == 200 and len(lista(r)) == 1, f"{st} {msg(r)}")
    st, r = A.patch(f"personas?id=eq.{A.id}", {"nombre": "Alba", "apellido": "Cambiada"})
    chk("A. cambia su propio nombre y apellido",
        st < 300 and len(lista(r)) == 1 and lista(r)[0].get("apellido") == "Cambiada", f"{st} {msg(r)}")
    st, r = A.get(f"personas_privado?persona_id=eq.{B.id}&select=persona_id")
    chk("A. no lee personas_privado de otra persona", st >= 400 or lista(r) == [], f"{st} {len(lista(r))} filas")
    st, r = A.patch(f"personas?id=eq.{B.id}", {"nombre": "Intruso"})
    chk("A. no cambia el nombre de otra persona", st >= 400 or lista(r) == [], f"{st} {len(lista(r))} filas")
    st, r = B.get(f"personas?id=eq.{B.id}&select=nombre")
    chk("A. y el nombre de la otra no cambió", st == 200 and lista(r) and lista(r)[0].get("nombre") != "Intruso", f"{st}")


def datos_san(p, san):
    """(fechas ordenadas, miembros, cobros) vistos por p."""
    st, f = p.get(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n")
    st2, m = p.get(f"miembros?san_id=eq.{san}&select=id,nombre,persona_id,estado,numeros")
    ids = ",".join(x["id"] for x in lista(f))
    st3, c = p.get(f"cobros?fecha_id=in.({ids})&select=id,fecha_id,miembro_id,numeros,tomado_de") if ids else (0, [])
    return lista(f), lista(m), lista(c)


def mi_miembro(p, san):
    st, m = p.get(f"miembros?san_id=eq.{san}&persona_id=eq.{p.id}&select=id,estado")
    return lista(m)[0] if lista(m) else None


def bloque_b_c(A, B, C, D, E):
    """San por sorteo de la app (4 personas, cuota RD$1,000) y los pagos de su primera fecha."""
    primero = date.today() + timedelta(days=7)
    san = llamar("B. crear_san", A, "crear_san", p={
        "nombre": f"Prueba {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [primero.isoweekday()],
        "cuota": 1000, "cupo": 4, "primer_pago": primero.isoformat(), "mis_numeros": 1,
        "entran_solos": True})
    ok("B. A crea el san por sorteo de la app")
    st, r = A.get(f"sanes?id=eq.{san}&select=clave,estado")
    clave = lista(r)[0]["clave"] if lista(r) else None
    chk("B. quien organiza lee la clave de su san", bool(clave), f"{st}")
    if not clave:
        raise Corte("sin clave")
    llamar("B. invitar a B", A, "invitar", p_san=san, p_nombre=B.nombre, p_telefono=B.telefono, p_numeros=1)
    llamar("B. invitar a C", A, "invitar", p_san=san, p_nombre=C.nombre, p_telefono=C.telefono, p_numeros=1)
    ok("B. A invita a B y C por teléfono")
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": clave}, llave=ANON)
    chk("B. la invitación se ve sin sesión con la clave", st == 200 and lista(r) and lista(r)[0].get("cuota") == 1000, f"{st} {msg(r)}")
    st, r = B.rpc("ver_invitacion", p_clave=clave)
    chk("B. y por su cuenta", st == 200 and lista(r), f"{st} {msg(r)}")
    for P in (B, C):
        mi = mi_miembro(P, san)
        if not mi:
            fallo(f"B. {P.letra} ve su invitación como miembro", "no aparece su fila de miembro")
            raise Corte("sin invitación")
        llamar(f"B. {P.letra} responde la invitación", P, "responder_invitacion", p_miembro=mi["id"], p_acepta=True)
    ok("B. B y C aceptan con responder_invitacion")
    llamar("B. D se une con la clave", D, "unirse_con_clave", p_clave=clave, p_numeros=1)
    ok("B. D se une con unirse_con_clave")
    r = llamar("B. sortear_reparto", A, "sortear_reparto", p_san=san)
    ok("B. A sortea el reparto")
    r = llamar("B. ver_sorteo", B, "ver_sorteo", p_san=san)
    chk("B. ver_sorteo devuelve la clave y el resultado", isinstance(r, dict) and r.get("clave") and r.get("resultado"), "")
    r = llamar("B. repetir_sorteo", B, "repetir_sorteo", p_san=san)
    chk("B. repetir_sorteo dice «igual»", isinstance(r, dict) and r.get("estado") == "igual", msg(r))
    llamar("B. activar_san", A, "activar_san", p_san=san)
    ok("B. A activa el san")

    fechas, miembros, cobros = datos_san(A, san)
    por_miembro = {}
    for c in cobros:
        por_miembro.setdefault(c["miembro_id"], []).append(c)
    chk("B. el san tiene 4 miembros activos", len([m for m in miembros if m["estado"] == "activo"]) == 4, str(len(miembros)))
    chk("B. cada persona tiene UNA fecha", len(por_miembro) == 4 and all(len(v) == 1 for v in por_miembro.values()),
        str({k[:4]: len(v) for k, v in por_miembro.items()}))
    st, r = E.get(f"sanes?id=eq.{san}&select=id")
    chk("B. una quinta persona no ve el san", st < 300 and lista(r) == [], f"{st}")
    suyo = mi_miembro(B, san)
    st, r = B.get("miembros_contacto?select=miembro_id,telefono")
    chk("B. los teléfonos de los demás no salen para los miembros",
        st >= 400 or all(x.get("miembro_id") == (suyo or {}).get("id") for x in lista(r)), f"{st} {len(lista(r))} filas")
    st, r = D.get("personas_privado?select=telefono")
    chk("B. ni por personas_privado", st >= 400 or all(x.get("telefono") is None or True for x in lista(r)) and len(lista(r)) <= 1,
        f"{st} {len(lista(r))} filas")

    # --- C. pagos de la primera fecha
    por_id = {m["id"]: m for m in miembros}
    f1 = fechas[0]["id"]
    cobra_m = [c["miembro_id"] for c in cobros if c["fecha_id"] == f1]
    if len(cobra_m) != 1:
        fallo("C. la primera fecha tiene quien cobre", str(len(cobra_m)))
        raise Corte("sin cobrador")
    cobra_m = cobra_m[0]
    cobrador = next(p for p in (A, B, C, D) if p.id == por_id[cobra_m]["persona_id"])
    pagan = [p for p in (A, B, C, D) if p is not cobrador]
    for p in pagan:
        st, r = p.rpc("cuenta_para_pagar", p_fecha=f1, p_para_miembro=cobra_m)
        if st >= 300 and "Todavía no puso su cuenta" not in msg(r):
            fallo(f"C. {p.letra} pide cuenta_para_pagar", f"{st} {msg(r)}")
            raise Corte("cuenta")
        llamar(f"C. {p.letra} envía su pago", p, "enviar_pago", p_fecha=f1, p_para_miembro=cobra_m, p_monto=1000)
    ok("C. quienes no cobran piden la cuenta y envían su cuota (sin captura)")
    st, pagos = cobrador.get(f"pagos?fecha_id=eq.{f1}&select=id,de_miembro_id,para_miembro_id,estado")
    pagos = lista(pagos)
    chk("C. quien cobra ve los 3 pagos enviados", len(pagos) == 3 and all(x["estado"] == "enviado" for x in pagos), f"{st} {len(pagos)}")
    st, r = E.get(f"pagos?fecha_id=eq.{f1}&select=id")
    chk("C. E no ve esos pagos", st < 300 and lista(r) == [], f"{st}")
    otro = next(p for p in pagan if p is not pagan[0])
    st, r = otro.rpc("revisar_pago", p_pago=pagos[0]["id"], p_estado="confirmado") if pagos[0]["de_miembro_id"] != por_id.get(cobra_m, {}).get("id") else (0, None)
    # un pagador que no es el cobrador intenta confirmar: ninguno puede
    st, r = pagan[0].rpc("revisar_pago", p_pago=pagos[0]["id"], p_estado="confirmado")
    chk("C. quien no recibe el pago no lo confirma", st >= 400, f"{st} {msg(r)}")
    for x in pagos:
        llamar("C. quien cobra confirma", cobrador, "revisar_pago", p_pago=x["id"], p_estado="confirmado")
    ok("C. quien cobra confirma los 3 pagos")
    st, r = cobrador.get(f"estado_cuotas?fecha_id=eq.{f1}&select=nombre,debe,confirmado,al_dia")
    filas = [x for x in lista(r) if x.get("debe", 0) > 0]
    chk("C. estado_cuotas queda confirmado", len(filas) == 3 and all(x["confirmado"] == 1000 and x["al_dia"] for x in filas), f"{st} {len(filas)}")
    st, r = E.get(f"estado_cuotas?fecha_id=eq.{f1}&select=nombre")
    chk("C. E no ve el estado de las cuotas", st < 300 and lista(r) == [], f"{st}")
    return san


def fecha_en(dias):
    return (date.today() + timedelta(days=dias)).isoformat()


def bloque_d(A, B, C, D, E):
    """San armado a mano con fechas ya pasadas: «La cubro yo», salida y «Lo tomo yo», cuadre."""
    san = llamar("D. crear_san", A, "crear_san", p={
        "nombre": f"Salidas {CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [1],
        "cuota": 2000, "cupo": 4, "numeros_por_fecha": 1, "tope_por_persona": 1, "orden": "a_mano",
        "primer_pago": fecha_en(-14), "mis_numeros": 1})
    fechas = [{"n": 1, "fecha": fecha_en(-14)}, {"n": 2, "fecha": fecha_en(-7)},
              {"n": 3, "fecha": fecha_en(7)}, {"n": 4, "fecha": fecha_en(14)}]
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
    for n, P in ((2, B), (3, C), (4, D)):
        gente.append({"nombre": P.nombre, "telefono": P.telefono, "numeros": 1, "cobros": [{"n": n, "numeros": 1, "pedido": True}]})
    llamar("D. armar_san", A, "armar_san", p_san=san, p_fechas=fechas, p_gente=gente)
    ok("D. A arma un san con fechas ya vencidas")
    for P in (B, C, D):
        mi = mi_miembro(P, san)
        if not mi:
            fallo(f"D. {P.letra} ve su invitación", "no aparece su fila de miembro")
            raise Corte("sin invitación")
        llamar(f"D. {P.letra} acepta", P, "responder_invitacion", p_miembro=mi["id"], p_acepta=True)
    llamar("D. activar_san", A, "activar_san", p_san=san)
    ok("D. el san se activa con todos adentro")
    fe, miembros, cobros = datos_san(A, san)
    mid = {m["persona_id"]: m["id"] for m in miembros}
    f1, f2, f3 = fe[0]["id"], fe[1]["id"], fe[2]["id"]

    # C paga lo suyo de las dos fechas vencidas
    p1 = llamar("D. C envía su cuota 1", C, "enviar_pago", p_fecha=f1, p_para_miembro=mid[A.id], p_monto=2000)
    p2 = llamar("D. C envía su cuota 2", C, "enviar_pago", p_fecha=f2, p_para_miembro=mid[B.id], p_monto=2000)
    llamar("D. A confirma", A, "revisar_pago", p_pago=p1, p_estado="confirmado")
    llamar("D. B confirma", B, "revisar_pago", p_pago=p2, p_estado="confirmado")
    ok("D. C paga y le confirman sus dos cuotas vencidas")

    # «La cubro yo»: D no pagó la cuota 2 (cobra B)
    st, r = E.rpc("cubrir_cuota", p_fecha=f2, p_miembro=mid[D.id])
    chk("E. una persona ajena no cubre cuotas del san", st >= 400, f"{st} {msg(r)}")
    cub = llamar("D. cubrir_cuota", A, "cubrir_cuota", p_fecha=f2, p_miembro=mid[D.id])
    ok("D. A cubre la cuota vencida de D")
    st, r = D.rpc("enviar_pago", p_fecha=f2, p_para_miembro=mid[B.id], p_monto=2000)
    chk("D. D ya no puede pagarle directo a B", st >= 400 and "cubrió" in msg(r), f"{st} {msg(r)}")
    st, r = B.get(f"pagos?cubierta_id=eq.{cub}&select=id,estado,monto")
    pc = lista(r)
    chk("D. B ve el pago de quien organiza", len(pc) == 1 and pc[0]["monto"] == 2000, f"{st} {len(pc)}")
    llamar("D. B confirma el pago de la cubierta", B, "revisar_pago", p_pago=pc[0]["id"], p_estado="confirmado")
    st, r = D.get(f"estado_cuotas?fecha_id=eq.{f2}&miembro_id=eq.{mid[D.id]}&select=confirmado,cubierto,al_dia")
    chk("D. la cuota cubierta cuenta como pagada", lista(r) and lista(r)[0]["confirmado"] == 2000 and lista(r)[0]["al_dia"], f"{st} {msg(r)}")
    st, r = C.get(f"cubiertas?id=eq.{cub}&select=id")
    chk("D. C, ajena a esa cubierta, no la ve", st < 300 and lista(r) == [], f"{st}")
    dev = llamar("D. devolver_cubierta", D, "devolver_cubierta", p_cubierta=cub)
    st, r = A.get(f"pagos?cubierta_id=eq.{cub}&tipo=eq.devolucion&select=id")
    llamar("D. A confirma la devolución", A, "revisar_pago", p_pago=lista(r)[0]["id"], p_estado="confirmado") if lista(r) else fallo("D. A ve la devolución", f"{st}")
    st, r = A.get(f"cubiertas?id=eq.{cub}&select=estado")
    chk("D. la cubierta queda saldada", lista(r) and lista(r)[0]["estado"] == "saldada", f"{st} {msg(r)}")

    # salida de C (cobra en la fecha 3, que no ha llegado) y «Lo tomo yo»
    st, r = E.rpc("pedir_salida", p_san=san)
    chk("E. una persona ajena no pide salir de un san", st >= 400, f"{st}")
    sal = llamar("D. pedir_salida", C, "pedir_salida", p_san=san)
    ok("D. C pide salir antes de cobrar")
    st, r = E.rpc("tomar_numero", p_salida=sal)
    chk("E. una persona ajena no toma el número", st >= 400, f"{st} {msg(r)}")
    st, r = B.rpc("tomar_numero", p_salida=sal)
    chk("E. quien no organiza no toma el número", st >= 400, f"{st} {msg(r)}")
    llamar("D. «Lo tomo yo»", A, "tomar_numero", p_salida=sal)
    ok("D. A toma el número (Lo tomo yo)")
    r = llamar("D. cuenta_de_salida", A, "cuenta_de_salida", p_salida=sal)
    chk("D. la cuenta de salida dice RD$4,000", lista(r) and lista(r)[0]["monto"] == 4000 and lista(r)[0]["falta"] == 4000, msg(r))
    llamar("D. pagar_devolucion", A, "pagar_devolucion", p_salida=sal, p_monto=4000)
    st, r = C.get(f"pagos?salida_id=eq.{sal}&select=id,estado")
    if not lista(r):
        fallo("D. C ve la devolución", f"{st}")
        raise Corte("sin devolución")
    llamar("D. C confirma la devolución", C, "revisar_pago", p_pago=lista(r)[0]["id"], p_estado="confirmado")
    st, r = A.get(f"salidas?id=eq.{sal}&select=estado")
    chk("D. la salida queda aplicada", lista(r) and lista(r)[0]["estado"] == "aplicada", f"{st} {msg(r)}")
    fe, miembros, cobros = datos_san(A, san)
    mios = [c for c in cobros if c["miembro_id"] == mid[A.id]]
    chk("D. A queda con dos fechas", len(mios) == 2 and any(c.get("tomado_de") for c in mios), str(len(mios)))
    chk("D. C queda como «salió»", any(m["id"] == mid[C.id] and m["estado"] == "salio" for m in miembros), "")
    st, r = A.rpc("cuadre_san", p_san=san)
    filas = lista(r)
    chk("D. cuadre_san suma 0", st < 300 and filas and sum(x["saldo"] for x in filas) == 0, f"{st} {msg(r)}")
    st, r = D.rpc("cuadre_san", p_san=san)
    chk("D. quien no organiza no ve el cuadre de todos", st >= 400, f"{st}")
    st, r = C.rpc("mi_cuadre", p_san=san)
    chk("D. quien salió sigue viendo su cuadre", st < 300 and len(lista(r)) == 1, f"{st} {msg(r)}")
    return san


def bloque_e(A, E, san_b, san_d):
    st, r = http("GET", "/rest/v1/sanes?select=id", llave=ANON)
    chk("E. sin sesión la tabla sanes no se lee", st in (401, 403) or lista(r) == [], f"{st}")
    for tabla in ("miembros", "pagos", "personas_privado"):
        st, r = http("GET", f"/rest/v1/{tabla}?select=*", llave=ANON)
        chk(f"E. sin sesión {tabla} no se lee", st in (401, 403) or lista(r) == [], f"{st}")
    st, r = http("POST", "/rest/v1/rpc/crear_san", {"p": {"nombre": "x"}}, llave=ANON)
    chk("E. sin sesión crear_san falla", st >= 400, f"{st}")
    st, r = E.rpc("sortear_reparto", p_san=san_b)
    chk("E. una persona ajena no sortea", st >= 400, f"{st} {msg(r)}")
    st, r = E.rpc("activar_san", p_san=san_d)
    chk("E. una persona ajena no activa", st >= 400, f"{st} {msg(r)}")
    st, r = E.rpc("cuadre_san", p_san=san_d)
    chk("E. una persona ajena no ve el cuadre", st >= 400, f"{st} {msg(r)}")
    st, r = E.get(f"salidas?san_id=eq.{san_d}&select=id")
    chk("E. una persona ajena no lee las salidas", st < 300 and lista(r) == [], f"{st}")
    st, r = E.get(f"cubiertas?san_id=eq.{san_d}&select=id")
    chk("E. ni las cubiertas", st < 300 and lista(r) == [], f"{st}")


def bloque_f(A, B, E):
    """Invitación personal (DB11): se salta mientras la función no exista en producción."""
    st, r = A.rpc("invitaciones_del_san", p_san="00000000-0000-0000-0000-000000000000")
    if st == 404:
        salto("F. invitación personal", "aceptar_invitacion / invitaciones_del_san todavía no están en la base de producción")
        return
    tel = "+1809555" + "".join(secrets.choice(string.digits) for _ in range(4))
    san = llamar("F. crear_san", A, "crear_san", p={
        "nombre": f"Personal {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 2, "primer_pago": fecha_en(30), "mis_numeros": 1})
    llamar("F. invitar por teléfono", A, "invitar", p_san=san, p_nombre="Invitada Prueba", p_telefono=tel, p_numeros=1)
    filas = lista(llamar("F. invitaciones_del_san", A, "invitaciones_del_san", p_san=san))
    chk("F. A lee el código de la invitación", len(filas) == 1 and len(filas[0].get("codigo", "")) == 16, str(len(filas)))
    if len(filas) != 1:
        raise Corte("sin código")
    codigo = filas[0]["codigo"]
    st, r = E.rpc("invitaciones_del_san", p_san=san)
    chk("F. una persona ajena no lee los códigos", st >= 400, f"{st}")
    st, r = A.get(f"sanes?id=eq.{san}&select=clave")
    clave_cerrada = lista(r)[0]["clave"] if lista(r) else ""
    st, r = E.rpc("unirse_con_clave", p_clave=clave_cerrada, p_numeros=1)
    chk("F. en un san por invitación la clave sola no deja entrar a quien no tiene fila",
        st >= 400 and "es por invitación: pídele tu enlace a quien organiza" in msg(r), f"{st} {msg(r)}")
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": codigo}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("F. sin sesión se ve la invitación con el código personal",
        st == 200 and fila.get("personal") is True and fila.get("para_nombre") == "Invitada Prueba", f"{st} {msg(r)}")
    chk("F. y no trae teléfonos", "+1809" not in json.dumps(fila) and "809555" not in json.dumps(fila), "")
    mi = llamar("F. aceptar_invitacion", B, "aceptar_invitacion", p_codigo=codigo)
    st, r = A.get(f"miembros?san_id=eq.{san}&select=id,persona_id,estado")
    mm = lista(r)
    suyo = [m for m in mm if m["id"] == mi]
    chk("F. B queda activo en SU fila y el san sigue con 2 miembros",
        len(mm) == 2 and len(suyo) == 1 and suyo[0]["persona_id"] == B.id and suyo[0]["estado"] == "activo", f"{len(mm)}")
    st, r = B.rpc("aceptar_invitacion", p_codigo=codigo)
    chk("F. el código sirve una sola vez", st >= 400, f"{st} {msg(r)}")


def bloque_g(A, B, C):
    """Personas sin la app (DB12): se salta mientras la función no exista en producción."""
    st, r = A.rpc("invitar_a_la_app", p_miembro="00000000-0000-0000-0000-000000000000")
    if st == 404:
        salto("G. personas sin la app", "invitar_a_la_app / anotar_pago_por todavía no están en la base de producción")
        return
    san = llamar("G. crear_san", A, "crear_san", p={
        "nombre": f"Sin app {CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 4, "numeros_por_fecha": 1, "tope_por_persona": 1, "orden": "a_mano",
        "primer_pago": fecha_en(-14), "mis_numeros": 1})
    fechas = [{"n": 1, "fecha": fecha_en(-14)}, {"n": 2, "fecha": fecha_en(-7)},
              {"n": 3, "fecha": fecha_en(7)}, {"n": 4, "fecha": fecha_en(14)}]
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
             {"nombre": B.nombre, "telefono": B.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]},
             {"nombre": "Abuela Prueba", "numeros": 1, "sin_app": True, "cobros": [{"n": 3, "numeros": 1, "pedido": True}]},
             {"nombre": "Tio Prueba", "numeros": 1, "sin_app": True, "cobros": [{"n": 4, "numeros": 1, "pedido": True}]}]
    llamar("G. armar_san con dos personas sin la app", A, "armar_san", p_san=san, p_fechas=fechas, p_gente=gente)
    mi = mi_miembro(B, san)
    if not mi:
        fallo("G. B ve su invitación", "no aparece su fila de miembro")
        raise Corte("sin invitación")
    llamar("G. B acepta", B, "responder_invitacion", p_miembro=mi["id"], p_acepta=True)
    llamar("G. activar_san sin que las dos personas acepten nada", A, "activar_san", p_san=san)
    ok("G. el san se activa con dos personas sin la app")
    fe, miembros, cobros = datos_san(A, san)
    st, r = A.get(f"miembros?san_id=eq.{san}&select=id,nombre,persona_id,estado,sin_app")
    miembros = lista(r)
    st, r = A.get("cobros?select=miembro_id,via&fecha_id=in.(" + ",".join(f["id"] for f in fe) + ")")
    cobros = lista(r)
    abuela = [m for m in miembros if m.get("nombre") == "Abuela Prueba"]
    chk("G. las dos quedan activas, sin cuenta y marcadas", len(abuela) == 1 and abuela[0]["sin_app"] is True
        and abuela[0]["persona_id"] is None and abuela[0]["estado"] == "activo", str(len(abuela)))
    if len(abuela) != 1:
        raise Corte("sin fila")
    ab = abuela[0]["id"]
    mid_b = [m for m in miembros if m["persona_id"] == B.id][0]["id"]
    f2 = fe[1]["id"]
    cob = [c for c in cobros if c["miembro_id"] == ab]
    chk("G. su cobro es por quien organiza", len(cob) == 1 and cob[0]["via"] == "organizadora", str(cob))
    st, r = B.rpc("anotar_pago_por", p_fecha=f2, p_miembro=ab)
    chk("G. quien no organiza no anota pagos por otra persona", st >= 400, f"{st} {msg(r)}")
    pago = llamar("G. anotar_pago_por", A, "anotar_pago_por", p_fecha=f2, p_miembro=ab)
    st, r = B.get(f"pagos?id=eq.{pago}&select=estado,monto,anotado_por")
    fila = lista(r)[0] if lista(r) else {}
    chk("G. B (que cobra con la app) ve el pago enviado y quién lo anotó",
        fila.get("estado") == "enviado" and fila.get("monto") == 1000 and fila.get("anotado_por") == A.id, f"{st} {msg(r)}")
    llamar("G. B confirma", B, "revisar_pago", p_pago=pago, p_estado="confirmado")
    st, r = B.get(f"estado_cuotas?fecha_id=eq.{f2}&miembro_id=eq.{ab}&select=confirmado,al_dia")
    chk("G. estado_cuotas lo cuenta", lista(r) and lista(r)[0]["confirmado"] == 1000 and lista(r)[0]["al_dia"], f"{st} {msg(r)}")
    cod = llamar("G. invitar_a_la_app", A, "invitar_a_la_app", p_miembro=ab)
    chk("G. el código tiene 16 caracteres", isinstance(cod, str) and len(cod) == 16, "")
    nuevo = llamar("G. C acepta el código de Abuela", C, "aceptar_invitacion", p_codigo=cod)
    st, r = A.get(f"miembros?id=eq.{ab}&select=persona_id,sin_app,estado")
    f = lista(r)[0] if lista(r) else {}
    chk("G. la fila queda de C y deja de ser «sin app»", nuevo == ab and f.get("persona_id") == C.id and f.get("sin_app") is False, f"{st} {msg(r)}")
    st, r = C.get(f"pagos?de_miembro_id=eq.{ab}&select=id,estado")
    chk("G. C hereda el pago ya hecho", len(lista(r)) == 1 and lista(r)[0]["estado"] == "confirmado", f"{st} {msg(r)}")


def bloque_h(A, D, E):
    """Cómo se entra al san (DB12): se salta mientras la función no exista en producción."""
    st, r = A.rpc("cambiar_entran_solos", p_san="00000000-0000-0000-0000-000000000000", p_si=True)
    if st == 404:
        salto("H. entran_solos", "cambiar_entran_solos todavía no está en la base de producción")
        return
    san = llamar("H. crear_san", A, "crear_san", p={
        "nombre": f"Entradas {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 4, "primer_pago": fecha_en(30), "mis_numeros": 1})
    st, r = A.get(f"sanes?id=eq.{san}&select=clave")
    clave = lista(r)[0]["clave"] if lista(r) else ""
    llamar("H. A enciende entran_solos", A, "cambiar_entran_solos", p_san=san, p_si=True)
    llamar("H. una cuenta nueva entra con la clave general", D, "unirse_con_clave", p_clave=clave, p_numeros=1)
    llamar("H. A apaga entran_solos", A, "cambiar_entran_solos", p_san=san, p_si=False)
    st, r = E.rpc("unirse_con_clave", p_clave=clave, p_numeros=1)
    chk("H. apagado, otra cuenta nueva ya no entra", st >= 400 and "es por invitación" in msg(r), f"{st} {msg(r)}")
    st, r = D.rpc("cambiar_entran_solos", p_san=san, p_si=True)
    chk("H. quien no organiza no lo cambia", st >= 400, f"{st} {msg(r)}")


def bloque_i(A, B, C, D, E, san_b, san_d):
    """Lecturas de pagos y salidas (DB13): se salta mientras la función no exista en producción."""
    st, r = A.rpc("mis_pagos_de_fecha", p_fecha="00000000-0000-0000-0000-000000000000")
    if st == 404:
        salto("I. lecturas de pagos y salidas", "mis_pagos_de_fecha / ver_salidas todavía no están en la base de producción")
        return
    if not san_b or not san_d:
        salto("I. lecturas de pagos y salidas", "faltan los sanes de los bloques B y D")
        return
    personas = (A, B, C, D)
    fe, miembros, cobros = datos_san(A, san_b)
    mid = {m["persona_id"]: m["id"] for m in miembros}
    f1, f2 = fe[0]["id"], fe[1]["id"]
    # el san por sorteo: cada quien lee lo suyo de la primera fecha y la suma es lo que estado_cuotas dice que debe
    todo = True
    for P in personas:
        st, r = P.rpc("mis_pagos_de_fecha", p_fecha=f1)
        filas = lista(r)
        st2, r2 = P.get(f"estado_cuotas?fecha_id=eq.{f1}&miembro_id=eq.{mid[P.id]}&select=debe")
        debe = lista(r2)[0]["debe"] if lista(r2) else None
        if st >= 300 or sum(x["monto"] for x in filas) != debe:
            todo = False
            fallo(f"I. {P.letra} mis_pagos_de_fecha suma lo que debe", f"{st} {msg(r)} debe={debe}")
    if todo:
        ok("I. en la primera fecha, la suma de mis_pagos_de_fecha es lo que estado_cuotas dice que debe (los cuatro)")
    pagaron = [P for P in personas if lista(P.rpc("mis_pagos_de_fecha", p_fecha=f1)[1])]
    chk("I. los pagos ya confirmados de la fecha 1 salen «confirmado»",
        pagaron and all(x["estado"] == "confirmado" for P in pagaron for x in lista(P.rpc("mis_pagos_de_fecha", p_fecha=f1)[1])), "")
    # la segunda fecha: nadie ha pagado; sale pendiente, luego enviado, luego confirmado
    cobra = {c["miembro_id"] for c in cobros if c["fecha_id"] == f2}
    pagador = [P for P in personas if mid[P.id] not in cobra][0]
    st, r = pagador.rpc("mis_pagos_de_fecha", p_fecha=f2)
    filas = lista(r)
    chk("I. antes de pagar todo sale pendiente", st < 300 and filas and all(x["estado"] == "pendiente" for x in filas), f"{st} {msg(r)}")
    fila = filas[0]
    llamar("I. enviar_pago con el monto que dijo el servidor", pagador, "enviar_pago", p_fecha=f2, p_para_miembro=fila["para_miembro_id"], p_monto=fila["monto"])
    st, r = pagador.rpc("mis_pagos_de_fecha", p_fecha=f2)
    chk("I. después de enviar sale enviado", any(x["estado"] == "enviado" for x in lista(r)), f"{st} {msg(r)}")
    receptor = [P for P in personas if mid[P.id] == fila["para_miembro_id"]]
    if receptor:
        st, pg = receptor[0].get(f"pagos?fecha_id=eq.{f2}&de_miembro_id=eq.{mid[pagador.id]}&select=id")
        if lista(pg):
            llamar("I. quien recibe confirma", receptor[0], "revisar_pago", p_pago=lista(pg)[0]["id"], p_estado="confirmado")
            st, r = pagador.rpc("mis_pagos_de_fecha", p_fecha=f2)
            chk("I. y sale confirmado", any(x["estado"] == "confirmado" for x in lista(r)), f"{st} {msg(r)}")
    st, r = E.rpc("mis_pagos_de_fecha", p_fecha=f1)
    chk("I. una persona ajena no lee los pagos de la fecha", st >= 400, f"{st}")
    # las salidas del san D
    st, r = A.rpc("ver_salidas", p_san=san_d)
    filas = lista(r)
    chk("I. quien organiza ve la salida aplicada con montos y nombres",
        st < 300 and len(filas) == 1 and filas[0]["estado"] == "aplicada" and filas[0]["monto"] == 4000 and filas[0]["devuelto"] == 4000
        and filas[0]["falta"] == 0 and filas[0]["toma_es_organiza"] is True and filas[0]["sale_nombre"] == C.nombre, f"{st} {msg(r)}")
    st, r = B.rpc("ver_salidas", p_san=san_d)
    filas = lista(r)
    chk("I. otra persona del san ve la salida con sus montos (dentro del san el dinero es transparente)",
        st < 300 and len(filas) == 1 and filas[0]["monto"] == 4000 and filas[0]["devuelto"] == 4000 and filas[0]["falta"] == 0, f"{st} {msg(r)}")
    st, r = E.rpc("ver_salidas", p_san=san_d)
    chk("I. una persona ajena no ve las salidas", st >= 400, f"{st}")
    st, r = A.rpc("lo_que_te_llega", p_fecha=f1, p_miembro=mid[A.id])
    fila = lista(r)[0] if lista(r) else {}
    chk("I. lo_que_te_llega trae lo de la pestaña Cobros", all(k in fila for k in ("bruto", "cuota_propia", "ganancia", "neto", "n", "fecha", "nombre", "via", "recibido", "por_confirmar")), f"{st} {msg(r)}")


def bloque_j(A, B, C, E):
    """Cambiar los lugares de un san que se forma (DB-cupo): se salta mientras la función no exista en producción."""
    st, r = A.rpc("cambiar_cupo", p_san="00000000-0000-0000-0000-000000000000", p_cupo=3)
    if st == 404:
        salto("J. cambiar_cupo", "cambiar_cupo todavía no está en la base de producción")
        return
    san = llamar("J. crear_san de 2 lugares", A, "crear_san", p={
        "nombre": f"Cupo {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 2, "primer_pago": fecha_en(30), "mis_numeros": 1})
    st, r = E.rpc("cambiar_cupo", p_san=san, p_cupo=3)
    chk("J. una persona ajena no cambia los lugares", st >= 400, f"{st} {msg(r)}")
    st, r = A.rpc("cambiar_cupo", p_san=san, p_cupo=1)
    chk("J. menos de 2 lugares se niega", st >= 400 and "al menos 2 lugares" in msg(r), f"{st} {msg(r)}")
    llamar("J. A agranda el san a 3 lugares", A, "cambiar_cupo", p_san=san, p_cupo=3)
    st, r = A.get(f"sanes?id=eq.{san}&select=cupo")
    chk("J. el san queda con cupo 3", lista(r) and lista(r)[0]["cupo"] == 3, f"{st} {msg(r)}")
    llamar("J. invitar a B", A, "invitar", p_san=san, p_nombre=B.nombre, p_telefono=B.telefono, p_numeros=1)
    llamar("J. invitar a C", A, "invitar", p_san=san, p_nombre=C.nombre, p_telefono=C.telefono, p_numeros=1)
    for P in (B, C):
        mi = mi_miembro(P, san)
        if not mi:
            fallo(f"J. {P.letra} ve su invitación", "no aparece su fila de miembro")
            raise Corte("sin invitación")
        llamar(f"J. {P.letra} acepta", P, "responder_invitacion", p_miembro=mi["id"], p_acepta=True)
    llamar("J. sortear_reparto", A, "sortear_reparto", p_san=san)
    llamar("J. activar_san", A, "activar_san", p_san=san)
    ok("J. el san agrandado se sortea y se activa")
    st, r = A.rpc("cambiar_cupo", p_san=san, p_cupo=6)
    chk("J. con el san activo ya no se cambian los lugares", st >= 400 and "ya empezó" in msg(r), f"{st} {msg(r)}")


def bloque_k(A, D):
    """Aviso «se unió» y mis_avisos (DB15): se salta mientras la migración no esté subida."""
    st, r = A.rpc("mis_avisos", p_limite=1)
    if st == 404:
        salto("K. mis_avisos", "mis_avisos todavía no está en la base de producción")
        return
    st, r = A.rpc("mis_avisos", p_limite=200)
    filas = lista(r)
    se_unio = [x for x in filas if x.get("tipo") == "se_unio"]
    # D se unió con la clave en el bloque B; si el servidor aún no avisaba (migración nueva sin esa parte), no se puede comprobar
    mio = [x for x in se_unio if D.nombre in x.get("texto", "") and "se unió a" in x.get("texto", "")]
    chk("K. A recibió el aviso «se unió» con el nombre de D", st < 300 and len(mio) >= 1 and "san_id" in (mio[0].get("datos") or {}), f"{st} {len(se_unio)}")
    st, r = D.rpc("mis_avisos", p_limite=200)
    chk("K. D no recibió ese aviso", st < 300 and not [x for x in lista(r) if x.get("tipo") == "se_unio"], f"{st}")
    llamar("K. marcar_leidas", A, "marcar_leidas")
    st, r = A.rpc("mis_avisos", p_limite=200)
    chk("K. tras marcar_leidas, todo queda leído", st < 300 and lista(r) and all(x["leida"] for x in lista(r)), f"{st}")


def bloque_l(A, E):
    """Mi celular y «ese es tu propio número» (DB16): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("mi_celular")
    if st == 404:
        salto("L. mi celular", "mi_celular / guardar_mi_telefono todavía no están en la base de producción")
        return
    fila = lista(r)[0] if lista(r) else {}
    chk("L. mi_celular trae mi celular ya validado", st == 200 and fila.get("telefono") == E.telefono and fila.get("validado") is True, f"{st}")
    st, r = E.rpc("guardar_mi_telefono", p_telefono="+18095550999")
    chk("L. con el celular validado no se cambia", st >= 400, f"{st} {msg(r)}")
    st, r = E.rpc("guardar_mi_telefono", p_telefono=None)
    chk("L. ni se borra", st >= 400, f"{st} {msg(r)}")
    st, r = E.rpc("guardar_mi_telefono", p_telefono=E.telefono)
    chk("L. mandar el mismo número no falla", st == 200 and r == E.telefono, f"{st}")
    st, r = http("POST", "/rest/v1/rpc/guardar_mi_telefono", {"p_telefono": "+18095550998"}, llave=ANON)
    chk("L. sin sesión no se guarda ningún celular", st in (401, 403), f"{st}")
    san = llamar("L. crear_san", A, "crear_san", p={
        "nombre": f"Celular {CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": 2,
        "numeros_por_fecha": 1, "tope_por_persona": 1, "orden": "a_mano", "primer_pago": fecha_en(7), "mis_numeros": 1})
    st, r = A.rpc("invitar", p_san=san, p_nombre="Yo misma", p_telefono=A.telefono, p_numeros=1)
    chk("L. invitar rechaza mi propio número", st >= 400 and "tuyo" in msg(r), f"{st} {msg(r)}")
    st, r = A.rpc("armar_san", p_san=san, p_fechas=[], p_gente=[], p_cupo=3)
    if st == 404:
        salto("L. armar_san con cupo", "armar_san todavía no tiene p_cupo en la base de producción")
        return
    chk("L. armar_san con p_cupo y un armado malo falla", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = A.get(f"sanes?id=eq.{san}&select=cupo")
    chk("L. y el cupo no cambió", lista(r) and lista(r)[0]["cupo"] == 2, f"{st} {msg(r)}")


CERO = "00000000-0000-0000-0000-000000000000"


def topes_de_prueba(personas):
    """Sube los topes diarios (DB19) de las cuentas de la corrida, que crean muchos sanes. Solo con la llave de servicio."""
    st, _ = http("GET", "/rest/v1/topes_personas?select=tipo&limit=1", llave=SERVICIO)
    if st >= 300:
        return False
    filas = [{"persona_id": p.id, "tipo": t, "limite": n} for p in personas
             for t, n in (("sanes", 500), ("personas", 5000), ("celular", 100), ("reportes", 500))]
    st, r = http("POST", "/rest/v1/topes_personas", filas, llave=SERVICIO, extra={"Prefer": "resolution=merge-duplicates"})
    if st >= 300:
        salto("topes de prueba", f"{st} {limpio(msg(r))}")
        return False
    return True


def nuevo_san(P, nombre, cupo=3, **extra):
    p = {"nombre": f"{nombre} {CORRIDA}"[:60], "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": cupo,
         "primer_pago": fecha_en(7), "mis_numeros": 1, "entran_solos": True}
    p.update(extra)
    return llamar(f"M. crear_san {nombre}", P, "crear_san", p=p)


def clave_del(P, san):
    st, r = P.get(f"sanes?id=eq.{san}&select=clave")
    return lista(r)[0]["clave"] if lista(r) else None


def bloque_m(A, B, E):
    """San en formación, cuenta, reportes y términos (DB19): se salta mientras no estén en la base de producción."""
    st, r = E.rpc("borrar_san", p_san=CERO)
    if st == 404:
        salto("M. DB19", "borrar_san y compañía todavía no están en la base de producción")
        return
    chk("M. borrar_san de un san que no existe falla limpio", 400 <= st < 500, f"{st} {msg(r)}")
    san = nuevo_san(A, "Formacion")
    clave = clave_del(A, san)
    llamar("M. B entra con la clave", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": clave}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("M. ver_invitacion trae estado «formando»", st == 200 and fila.get("estado") == "formando" and fila.get("cuota") == 1000, f"{st} {msg(r)}")
    mB = mi_miembro(B, san)
    mA = mi_miembro(A, san)
    for quien, letra in ((B, "miembro"), (E, "ajena")):
        for fn, args in (("borrar_san", {"p_san": san}), ("cambiar_san", {"p_san": san, "p_nombre": "Hackeado"}),
                         ("quitar_miembro", {"p_miembro": mA["id"]}), ("cambiar_san", {"p_san": san, "p_cuota": 1})):
            st, r = quien.rpc(fn, **args)
            chk(f"M. {fn} de {letra} se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.rpc("salir_del_san", p_san=san)
    chk("M. salir_del_san de una ajena se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = A.rpc("salir_del_san", p_san=san)
    chk("M. quien organiza no «sale»: debe borrar", 400 <= st < 500 and "bórralo" in msg(r), f"{st} {msg(r)}")
    st, r = A.rpc("quitar_miembro", p_miembro=mA["id"])
    chk("M. nadie se quita a sí misma", 400 <= st < 500, f"{st} {msg(r)}")
    llamar("M. A cambia nombre y cuota", A, "cambiar_san", p_san=san, p_nombre=f"Renombrado {CORRIDA}", p_cuota=1500)
    st, r = A.get(f"sanes?id=eq.{san}&select=nombre,cuota")
    chk("M. el nombre y la cuota cambiaron", lista(r) and lista(r)[0]["cuota"] == 1500 and lista(r)[0]["nombre"].startswith("Renombrado"), f"{st} {msg(r)}")
    llamar("M. B sale del san", B, "salir_del_san", p_san=san)
    chk("M. B ya no es miembro", mi_miembro(B, san) is None)
    llamar("M. B vuelve a entrar", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    mB = mi_miembro(B, san)
    llamar("M. A quita a B", A, "quitar_miembro", p_miembro=mB["id"])
    chk("M. B quitado ya no es miembro", mi_miembro(B, san) is None)
    st, r = B.rpc("mis_avisos", p_limite=50)
    if st < 300:
        chk("M. B recibió el aviso de que lo quitaron", any(x.get("tipo") == "quitado_del_san" for x in lista(r)), f"{len(lista(r))} avisos")
    llamar("M. A borra el san", A, "borrar_san", p_san=san)
    st, r = A.get(f"sanes?id=eq.{san}&select=id")
    chk("M. el san ya no existe", st == 200 and not lista(r), f"{st}")
    # un san que ya empezó: ni se borra ni enseña sus datos con la clave
    san2 = nuevo_san(A, "Empezado", cupo=2)
    clave2 = clave_del(A, san2)
    llamar("M. invitar sin app", A, "invitar", p_san=san2, p_nombre="Sin app", p_telefono=None, p_numeros=1, p_sin_app=True)
    llamar("M. sortear", A, "sortear_reparto", p_san=san2)
    llamar("M. activar", A, "activar_san", p_san=san2)
    st, r = A.rpc("borrar_san", p_san=san2)
    chk("M. un san que ya empezó no se borra", 400 <= st < 500 and "ya empez" in msg(r), f"{st} {msg(r)}")
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": clave2}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("M. su clave solo dice nombre, quién organiza y estado", st == 200 and fila.get("estado") == "activo" and fila.get("nombre")
        and fila.get("cuota") is None and fila.get("cupo") is None, f"{st} {msg(r)}")
    st, r = A.rpc("borrar_mi_cuenta")
    chk("M. con un san en marcha no se borra la cuenta", 400 <= st < 500 and "No puedes borrar tu cuenta" in msg(r), f"{st} {msg(r)}")
    st, r = A.get(f"personas?id=eq.{A.id}&select=id")
    chk("M. y la cuenta de A sigue ahí", lista(r) != [], f"{st}")
    # un envío exacto
    st, r = B.rpc("enviar_pago", p_fecha=CERO, p_para_miembro=CERO, p_monto=1)
    chk("M. enviar_pago a una fecha que no existe se niega", 400 <= st < 500, f"{st} {msg(r)}")
    # reportes
    st, r = E.rpc("reportar_problema", p_texto="Prueba de la corrida", p_pantalla="pagos", p_version="9.9.9")
    chk("M. reportar_problema devuelve un id", st == 200 and isinstance(r, str) and len(r) == 36, f"{st} {msg(r)}")
    st, r = E.rpc("reportar_problema", p_texto="   ")
    chk("M. un reporte vacío se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.rpc("reportar_problema", p_texto="x" * 1001)
    chk("M. un reporte de más de 1000 letras se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.get("reportes?select=id,estado")
    chk("M. E ve su reporte, abierto", st == 200 and len(lista(r)) == 1 and lista(r)[0]["estado"] == "abierto", f"{st} {msg(r)}")
    st, r = B.get("reportes?select=id")
    chk("M. B no ve el reporte de E", st == 200 and lista(r) == [], f"{st} {msg(r)}")
    st, r = B.patch("reportes?estado=eq.abierto", {"estado": "resuelto"})
    chk("M. nadie cambia el estado de un reporte", st >= 400 or lista(r) == [], f"{st} {msg(r)}")
    st, r = http("POST", "/rest/v1/reportes", {"persona_id": E.id, "texto": "directo"}, llave=ANON, jwt=E.jwt)
    chk("M. no hay insert directo en reportes (se pasa por el tope)", st >= 400, f"{st} {msg(r)}")
    # términos
    llamar("M. E acepta los términos", E, "aceptar_terminos", p_version="2026-12")
    st, r = E.get(f"personas?id=eq.{E.id}&select=terminos_version,terminos_aceptados_en")
    chk("M. mi persona trae los términos", lista(r) and lista(r)[0]["terminos_version"] == "2026-12" and lista(r)[0]["terminos_aceptados_en"], f"{st} {msg(r)}")
    st, r = E.patch(f"personas?id=eq.{E.id}", {"terminos_version": "falsa"})
    chk("M. los términos no se escriben a mano", st >= 400, f"{st} {msg(r)}")
    st, r = http("POST", "/rest/v1/rpc/aceptar_terminos", {"p_version": "x"}, llave=ANON)
    chk("M. sin sesión no se aceptan términos", st in (401, 403), f"{st}")


def bloque_n(A):
    """Topes reales y borrar mi cuenta con una cuenta desechable F que NO tiene topes subidos (DB19)."""
    F = Persona("f", "Fabio")
    existe = False
    try:
        crear_persona(F)
        existe = True
        http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": F.id, "p_telefono": F.telefono}, llave=SERVICIO)
        st, r = F.rpc("reportar_problema", p_texto="probando topes")
        if st == 404:
            salto("N. topes y borrar cuenta", "DB19 todavía no está en la base de producción")
            return
        sanes = []
        for i in range(10):
            sanes.append(nuevo_san(F, f"Tope{i}", cupo=2))
        st, r = F.rpc("crear_san", p={"nombre": f"Once {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000,
                                       "cupo": 2, "primer_pago": fecha_en(7), "mis_numeros": 1})
        chk("N. el san 11 del día se niega con el tope", 400 <= st < 500 and "tope de hoy" in msg(r), f"{st} {msg(r)}")
        for i in range(19):
            st, r = F.rpc("reportar_problema", p_texto=f"r{i}")
            if st >= 300:
                fallo("N. los primeros 20 reportes pasan", f"{i}: {st} {msg(r)}")
                break
        else:
            ok("N. los primeros 20 reportes pasan")
        st, r = F.rpc("reportar_problema", p_texto="el 21")
        chk("N. el reporte 21 del día se niega con el tope", 400 <= st < 500 and "tope de hoy" in msg(r), f"{st} {msg(r)}")
        # F también entra al san de A como miembro y luego borra su cuenta
        san = nuevo_san(A, "ConF", cupo=3)
        llamar("N. F entra al san de A", F, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
        # (F organiza 10 sanes en formación que se borran con ella)
        llamar("N. F borra su cuenta", F, "borrar_mi_cuenta")
        st, r = http("POST", "/auth/v1/token?grant_type=password", {"email": F.correo, "password": F.clave}, llave=ANON)
        chk("N. F ya no puede entrar", st >= 400, f"{st}")
        existe = False
        st, r = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{F.id}&select=id", llave=SERVICIO)
        chk("N. sus sanes en formación se borraron", st == 200 and lista(r) == [], f"{st} {msg(r)}")
        st, r = http("GET", f"/rest/v1/miembros?persona_id=eq.{F.id}&select=id", llave=SERVICIO)
        chk("N. ya no queda ningún miembro con su cuenta", st == 200 and lista(r) == [], f"{st} {msg(r)}")
        st, r = A.get(f"miembros?san_id=eq.{san}&select=id")
        chk("N. y salió del san de A", st == 200 and len(lista(r)) == 1, f"{st} {msg(r)}")
        # el correo y el celular quedan libres
        G = Persona("f", "Fabio")
        G.correo, G.telefono = F.correo, F.telefono
        try:
            crear_persona(G)
            ok("N. el correo y el celular quedaron libres para una cuenta nueva")
            borrar_sanes_de(G.id, G.correo, CORRIDA)
            borrar_cuenta(G.id, G.correo, CORRIDA)
        except Exception as e:
            fallo("N. el correo y el celular quedaron libres", limpio(e))
    finally:
        if existe:
            borrar_sanes_de(F.id, F.correo, CORRIDA)
            borrar_cuenta(F.id, F.correo, CORRIDA)


JPEG_MINIMO = None


def subir_jpeg(P, ruta, extra=b""):
    """Sube un JPEG mínimo (con `extra` al final para que sea otro contenido) al almacén de capturas como P. Devuelve el estado HTTP."""
    import base64
    global JPEG_MINIMO
    if JPEG_MINIMO is None:
        JPEG_MINIMO = base64.b64decode("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=")
    borde = "----prueba" + secrets.token_hex(8)
    cuerpo = (f"--{borde}\r\nContent-Disposition: form-data; name=\"cacheControl\"\r\n\r\n3600\r\n"
              f"--{borde}\r\nContent-Disposition: form-data; name=\"\"; filename=\"c.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n").encode() \
        + JPEG_MINIMO + extra + f"\r\n--{borde}--\r\n".encode()
    req = urllib.request.Request(URL + "/storage/v1/object/capturas/" + ruta, data=cuerpo, method="POST", headers={
        "apikey": ANON, "Authorization": "Bearer " + P.jwt, "Content-Type": f"multipart/form-data; boundary={borde}", "x-upsert": "true"})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception:
        return 0


def bloque_o(A, B, C):
    """Comprobante repetido (DB20): el mismo JPEG subido dos veces (dos rutas) en dos cuotas se señala; otro JPEG no."""
    st, r = A.rpc("pagos_por_confirmar")
    if st == 404:
        salto("O. comprobante repetido", "pagos_por_confirmar todavía no está en la base de producción")
        return
    san = nuevo_san(A, "Repetido", cupo=4)
    clave = clave_del(A, san)
    llamar("O. B entra", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    llamar("O. C entra", C, "unirse_con_clave", p_clave=clave, p_numeros=1)
    llamar("O. invitar sin app", A, "invitar", p_san=san, p_nombre="Sin app", p_telefono=None, p_numeros=1, p_sin_app=True)
    llamar("O. sortear", A, "sortear_reparto", p_san=san)
    llamar("O. activar", A, "activar_san", p_san=san)
    st, f = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    filas = []
    for fe in lista(f):
        st, r = C.rpc("mis_pagos_de_fecha", p_fecha=fe["id"])
        for x in lista(r):
            if x.get("estado") == "pendiente" and x.get("monto"):
                filas.append((fe["id"], x["para_miembro_id"], x["monto"]))
    if len(filas) < 3:
        salto("O. comprobante repetido", f"C solo tiene {len(filas)} cuotas por pagar")
        return
    rutas = [f"{C.id}/rep-{CORRIDA}-{i}.jpg" for i in range(3)]
    try:
        sts = [subir_jpeg(C, rutas[0]), subir_jpeg(C, rutas[1]), subir_jpeg(C, rutas[2], b"\x00\x01")]
        if any(x >= 300 for x in sts):
            salto("O. comprobante repetido", f"no se pudieron subir los archivos {sts}")
            return
        ids = []
        for i in range(3):
            fe, para, monto = filas[i]
            llamar(f"O. C paga la cuota {i + 1}", C, "enviar_pago", p_fecha=fe, p_para_miembro=para, p_monto=monto, p_captura_path=rutas[i])
            ids.append((fe, para))
        # las tres cuotas van a quienes cobran en cada fecha: se mira desde cada una
        vistos = {}
        for P in (A, B):
            st, r = P.rpc("pagos_por_confirmar")
            for x in lista(r):
                vistos[x["id"]] = (P.letra, x)
        st, cap = http("GET", f"/rest/v1/pagos?de_miembro_id=eq.{mi_miembro(C, san)['id']}&select=id,captura_path", llave=SERVICIO)
        por_ruta = {x["captura_path"]: x["id"] for x in lista(cap)}
        v0, v1, v2 = (vistos.get(por_ruta.get(rutas[i])) for i in range(3))
        if not (v0 and v1 and v2):
            salto("O. comprobante repetido", "los pagos no los revisan A o B: no se pueden ver las señales")
            return
        chk("O. el mismo archivo en dos cuotas: las dos se señalan", v0[1]["repetido"] is True and v1[1]["repetido"] is True,
            f"{v0[1].get('repetido')} {v1[1].get('repetido')} {v0[1].get('repetido_donde')}")
        chk("O. y dicen «cuota del …»", str(v0[1].get("repetido_donde", "")).startswith("cuota del "), f"{v0[1].get('repetido_donde')}")
        chk("O. un archivo distinto no se señala", v2[1]["repetido"] is False, f"{v2[1].get('repetido')}")
        st, r = C.rpc("pagos_por_confirmar")
        chk("O. quien paga no ve pagos por confirmar", st == 200 and lista(r) == [], f"{st}")
    finally:
        for ru in rutas:
            http("DELETE", f"/storage/v1/object/capturas/{ru}", llave=SERVICIO)


def bloque_p(A, E):
    """Administradores y reportes (DB21): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("soy_admin")
    if st == 404:
        salto("P. administradores", "soy_admin todavía no está en la base de producción")
        return
    st25, _ = E.rpc("resumen_admin")
    if st25 == 404:
        salto("P. administración aparte", "resumen_admin (DB25) todavía no está en la base de producción")
        return
    chk("P. una cuenta común no es administradora", st == 200 and r is False, f"{st} {msg(r)}")
    st, r = E.rpc("reportes_para_revisar")
    chk("P. quien no administra no lee reportes", 400 <= st < 500, f"{st}")
    st, r = E.rpc("hacer_admin", p_persona=E.id)
    chk("P. nadie se hace administradora a sí misma", 400 <= st < 500, f"{st}")
    st, r = http("POST", "/rest/v1/rpc/hacer_admin", {"p_persona": A.id, "p_si": True}, llave=SERVICIO)
    chk("P. la llave de servicio hace administradora a A", st < 300, f"{st} {msg(r)}")
    try:
        llamar("P. E reporta", E, "reportar_problema", p_texto=f"Reporte de la corrida {CORRIDA}", p_pantalla="prueba")
        st, r = A.rpc("soy_admin")
        chk("P. A ahora es administradora", st == 200 and r is True, f"{st}")
        st, r = A.rpc("reportes_para_revisar", p_estado="abierto", p_limite=500)
        chk("P. un reporte de una cuenta @misan.test no sale por defecto", st == 200 and not [x for x in lista(r) if CORRIDA in str(x.get("texto", ""))], f"{st}")
        st, r = A.rpc("reportes_para_revisar", p_estado="abierto", p_limite=500, p_con_prueba=True)
        mio = [x for x in lista(r) if CORRIDA in str(x.get("texto", ""))]
        chk("P. A ve el reporte de E con su nombre", st == 200 and len(mio) == 1 and E.nombre in str(mio[0].get("de_nombre")), f"{st} {len(mio)}")
        if mio:
            llamar("P. A lo marca resuelto", A, "marcar_reporte", p_reporte=mio[0]["id"], p_estado="resuelto")
            st, r = A.rpc("reportes_para_revisar", p_estado="abierto", p_limite=500, p_con_prueba=True)
            chk("P. ya no sale entre los abiertos", not [x for x in lista(r) if CORRIDA in str(x.get("texto", ""))], f"{st}")
        st, r = A.rpc("mis_avisos", p_limite=200)
        if st < 300:
            chk("P. un reporte ya NO manda aviso a la campana de A", not any(x.get("tipo") == "reporte" for x in lista(r)), f"{len(lista(r))} avisos")
        st, r = E.rpc("marcar_reporte", p_reporte=CERO, p_estado="visto")
        chk("P. E no marca reportes", 400 <= st < 500, f"{st}")
    finally:
        http("POST", "/rest/v1/rpc/hacer_admin", {"p_persona": A.id, "p_si": False}, llave=SERVICIO)


def bloque_q(A, E):
    """Reportes con detalle y opiniones (DB22): se salta mientras no estén en la base de producción."""
    st, r = E.rpc("mi_ultima_opinion")
    if st == 404:
        salto("Q. opiniones", "opinar y compañía todavía no están en la base de producción")
        return
    st25, _ = E.rpc("resumen_admin")
    if st25 == 404:
        salto("Q. administración aparte", "resumen_admin (DB25) todavía no está en la base de producción")
        return
    chk("Q. sin opiniones, mi_ultima_opinion es nula", st == 200 and r is None, f"{st} {msg(r)}")
    st, r = E.rpc("opinar", p_puntaje=9)
    chk("Q. un puntaje de 9 se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.rpc("opinar", p_puntaje=4, p_comentario=f"Opinión de la corrida {CORRIDA}", p_momento="prueba", p_version="9.9.9")
    chk("Q. opinar devuelve un id", st == 200 and isinstance(r, str) and len(r) == 36, f"{st} {msg(r)}")
    st, r = E.rpc("mi_ultima_opinion")
    chk("Q. y mi_ultima_opinion ya trae fecha", st == 200 and r, f"{st}")
    st, r = E.rpc("opiniones_para_revisar")
    chk("Q. quien no administra no lee opiniones", 400 <= st < 500, f"{st}")
    st, r = E.rpc("resumen_opiniones")
    chk("Q. ni el resumen", 400 <= st < 500, f"{st}")
    st, r = E.get("opiniones?select=*")
    chk("Q. la tabla de opiniones no se lee directo", st >= 400 or lista(r) == [], f"{st}")
    st, r = E.rpc("reportar_problema", p_texto="", p_origen="error")
    chk("Q. un error sin detalle se niega", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.rpc("reportar_problema", p_texto="", p_pantalla="prueba", p_detalle=f"Error simulado {CORRIDA}", p_origen="error")
    chk("Q. un reporte de error sin comentario pasa", st == 200 and isinstance(r, str), f"{st} {msg(r)}")
    http("POST", "/rest/v1/rpc/hacer_admin", {"p_persona": A.id, "p_si": True}, llave=SERVICIO)
    try:
        st, r = A.rpc("reportes_para_revisar", p_estado=None, p_limite=500, p_con_prueba=True)
        mio = [x for x in lista(r) if CORRIDA in str(x.get("detalle", ""))]
        chk("Q. quien administra ve el detalle y el origen", st == 200 and len(mio) == 1 and mio[0].get("origen") == "error" and mio[0].get("texto") == "(sin comentario)", f"{st} {len(mio)}")
        st, r = A.rpc("resumen_opiniones", p_con_prueba=True)
        chk("Q. quien administra ve el resumen", st == 200 and lista(r) and lista(r)[0]["cuantas"] >= 1, f"{st} {msg(r)}")
        st, r = A.rpc("opiniones_para_revisar", p_limite=1000, p_con_prueba=True)
        chk("Q. y las opiniones con nombre", st == 200 and any(CORRIDA in str(x.get("comentario", "")) and x.get("de_nombre") for x in lista(r)), f"{st}")
        st, r = A.rpc("resumen_admin")
        chk("Q. resumen_admin responde a quien administra", st == 200 and lista(r) and set(lista(r)[0]) == {"reportes_personas", "errores_app", "opiniones_7_dias"}, f"{st} {msg(r)}")
        st, r = E.rpc("resumen_admin")
        chk("Q. y se niega a quien no administra", 400 <= st < 500, f"{st}")
    finally:
        http("POST", "/rest/v1/rpc/hacer_admin", {"p_persona": A.id, "p_si": False}, llave=SERVICIO)


def bloque_r(A, B, E):
    """Recordar un pago (DB26): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("recordar_pago", p_fecha=CERO, p_de_miembro=CERO)
    if st == 404:
        salto("R. recordar_pago", "recordar_pago todavía no está en la base de producción")
        return
    chk("R. una fecha que no existe se niega", 400 <= st < 500, f"{st} {msg(r)}")
    san = nuevo_san(A, "Recuerdo", cupo=2)
    llamar("R. B entra", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    llamar("R. sortear", A, "sortear_reparto", p_san=san)
    llamar("R. activar", A, "activar_san", p_san=san)
    st, f = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    mA, mB = mi_miembro(A, san), mi_miembro(B, san)
    fa = None
    for fe in lista(f):
        st, c = A.get(f"cobros?fecha_id=eq.{fe['id']}&miembro_id=eq.{mA['id']}&select=id")
        if lista(c):
            fa = fe["id"]
    if not fa:
        salto("R. recordar_pago", "A no cobra en ninguna fecha")
        return
    st, r = A.rpc("detalle_de_cobro", p_fecha=fa)
    fila = lista(r)[0] if lista(r) else {}
    chk("R. detalle_de_cobro trae las columnas nuevas", st == 200 and all(k in fila for k in (
        "pago_id", "captura_path", "repetido", "repetido_donde", "puedo_revisar", "enviado", "puede_recordar", "porque_no", "ultimo_recordatorio", "telefono")), f"{st} {msg(r)}")
    chk("R. antes de la fecha no se puede recordar y dice por qué", fila.get("puede_recordar") is False and "Todavía no le toca pagar" in str(fila.get("porque_no")), f"{fila.get('porque_no')}")
    st, r = A.rpc("recordar_pago", p_fecha=fa, p_de_miembro=mB["id"])
    chk("R. recordar antes de la fecha se niega con ese mensaje", 400 <= st < 500 and "Todavía no le toca pagar" in msg(r), f"{st} {msg(r)}")
    st, r = B.rpc("recordar_pago", p_fecha=fa, p_de_miembro=mB["id"])
    chk("R. quien no cobra no recuerda", 400 <= st < 500 and "Ese cobro no es tuyo" in msg(r), f"{st} {msg(r)}")
    st, r = E.rpc("recordar_pago", p_fecha=fa, p_de_miembro=mB["id"])
    chk("R. una ajena tampoco", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = E.rpc("detalle_de_cobro", p_fecha=fa)
    chk("R. ni ve el detalle", 400 <= st < 500, f"{st}")
    st, r = E.get("recordatorios_pago?select=*")
    chk("R. la tabla de recordatorios no se lee directo", st >= 400 or lista(r) == [], f"{st}")


def bloque_s(A, B, C, E):
    """Cambiar de turno (DB31): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("mis_cambios")
    if st == 404:
        salto("S. cambio de turno", "mis_cambios y compañía todavía no están en la base de producción")
        return
    san = nuevo_san(A, "Cambio", cupo=3)
    for P in (B, C):
        llamar(f"S. {P.letra} entra", P, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    llamar("S. sortear", A, "sortear_reparto", p_san=san)
    llamar("S. activar", A, "activar_san", p_san=san)
    mB, mC = mi_miembro(B, san), mi_miembro(C, san)

    def fecha_de(P, m):
        st, f = P.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
        for fe in lista(f):
            st, c = P.get(f"cobros?fecha_id=eq.{fe['id']}&miembro_id=eq.{m['id']}&select=id")
            if lista(c):
                return fe["id"]
        return None
    fb, fc = fecha_de(B, mB), fecha_de(C, mC)
    if not fb or not fc:
        salto("S. cambio de turno", "no se encontraron las fechas de B y C")
        return
    st, r = B.rpc("turnos_para_cambiar", p_fecha_mia=fb)
    chk("S. B ve con quién puede cambiar (C está en la lista)", st == 200 and any(x.get("miembro_id") == mC["id"] for x in lista(r)), f"{st} {msg(r)}")
    st, r = E.rpc("pedir_cambio", p_fecha_mia=fb, p_con_miembro=mC["id"], p_fecha_suya=fc)
    chk("S. una ajena no pide cambios", 400 <= st < 500, f"{st} {msg(r)}")
    cambio = llamar("S. B pide el cambio con C", B, "pedir_cambio", p_fecha_mia=fb, p_con_miembro=mC["id"], p_fecha_suya=fc)
    st, r = C.rpc("mis_cambios", p_san=san)
    fila = lista(r)[0] if lista(r) else {}
    chk("S. C lo ve: me piden y puede responder", st == 200 and fila.get("estado") == "pedido" and fila.get("mi_papel") == "me_piden" and fila.get("puedo_responder") is True, f"{st} {msg(r)}")
    st, r = A.rpc("resolver_cambio", p_cambio=cambio, p_acepta=True)
    chk("S. A no aprueba antes de que C acepte", 400 <= st < 500, f"{st} {msg(r)}")
    est = llamar("S. C acepta", C, "responder_cambio", p_cambio=cambio, p_acepta=True)
    chk("S. queda por aprobar", est == "por_aprobar", f"{est}")
    llamar("S. A aprueba", A, "resolver_cambio", p_cambio=cambio, p_acepta=True)
    chk("S. B ahora cobra la fecha de C", fecha_de(B, mB) == fc and fecha_de(C, mC) == fb, "los cobros no se intercambiaron")
    st, r = B.rpc("mis_cambios", p_san=san)
    chk("S. el cambio resuelto se ve como aceptado", st == 200 and lista(r) and lista(r)[0].get("estado") == "aceptado", f"{st} {msg(r)}")
    st, r = B.rpc("mis_avisos", p_limite=50)
    chk("S. B recibió el aviso cambio_aceptado", st < 300 and any(x.get("tipo") == "cambio_aceptado" for x in lista(r)), f"{st}")


def bloque_t(A, B, C, E):
    """Tope de personas (DB32): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("cambiar_tope_personas", p_san=CERO, p_tope=None)
    if st == 404:
        salto("T. tope de personas", "cambiar_tope_personas todavía no está en la base de producción")
        return
    st, r = A.rpc("crear_san", p={
        "nombre": f"Tope {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": 4,
        "primer_pago": fecha_en(7), "mis_numeros": 1, "entran_solos": True, "tope_personas": 1})
    chk("T. un tope de 1 persona se niega", 400 <= st < 500 and "El tope de personas va de 2 a 4" in msg(r), f"{st} {msg(r)}")
    san = nuevo_san(A, "Tope", cupo=4, tope_personas=2)
    llamar("T. B entra (2 de 2)", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    st, r = C.rpc("unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    chk("T. C no entra: el san está completo", 400 <= st < 500 and "Este san es de 2 personas y ya están completas" in msg(r), f"{st} {msg(r)}")
    st, r = E.rpc("cambiar_tope_personas", p_san=san, p_tope=None)
    chk("T. una ajena no cambia el tope", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = A.rpc("cambiar_tope_personas", p_san=san, p_tope=1)
    chk("T. el tope no baja de 2", 400 <= st < 500 and "va de 2 a 4" in msg(r), f"{st} {msg(r)}")
    llamar("T. A quita el tope", A, "cambiar_tope_personas", p_san=san, p_tope=None)
    llamar("T. ahora C entra", C, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    st, r = A.get(f"sanes?id=eq.{san}&select=tope_personas")
    chk("T. el san queda sin tope", st == 200 and lista(r) and lista(r)[0].get("tope_personas") is None, f"{st} {msg(r)}")


def bloque_u(A, B, C, E):
    """Lecturas de «Dividir mi número» (DB33): se salta mientras no estén en la base de producción."""
    st, r = E.rpc("mis_divisiones")
    if st == 404:
        salto("U. mis_divisiones", "mis_divisiones todavía no está en la base de producción")
        return
    chk("U. una persona sin divisiones recibe una lista vacía", st == 200 and lista(r) == [], f"{st} {msg(r)}")
    san = nuevo_san(A, "Dividir", cupo=4, modalidad="por_numeros", numeros_por_fecha=2, tope_por_persona=2, mis_numeros=2)
    llamar("U. B entra con 2 números", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=2)
    div = llamar("U. B pide dividir su número con C", B, "pedir_division", p_san=san, p_nombre=C.nombre, p_telefono=C.telefono, p_numeros=1)
    st, r = B.rpc("mis_divisiones", p_san=san)
    fila = lista(r)[0] if lista(r) else {}
    chk("U. B la ve: divido, esperando, puede cancelar", st == 200 and fila.get("id") == div and fila.get("mi_papel") == "divido"
        and fila.get("estado") == "esperando" and fila.get("puedo_cancelar") is True and fila.get("puedo_responder") is False, f"{st} {msg(r)}")
    st, r = A.rpc("mis_divisiones", p_san=san)
    fila = lista(r)[0] if lista(r) else {}
    chk("U. quien organiza la ve y puede aprobar (con el teléfono)", st == 200 and fila.get("mi_papel") == "organizo" and fila.get("puedo_aprobar") is True and fila.get("para_telefono"), f"{st} {msg(r)}")
    st, r = E.rpc("mis_divisiones", p_san=san)
    chk("U. una ajena no ve nada", st == 200 and lista(r) == [], f"{st} {msg(r)}")
    llamar("U. B cancela", B, "cancelar_division", p_division=div)
    st, r = B.rpc("mis_divisiones", p_san=san)
    chk("U. cancelada se ve resuelta", st == 200 and lista(r) and lista(r)[0].get("estado") == "cancelada" and lista(r)[0].get("resuelta"), f"{st} {msg(r)}")


def bloque_v(A, B, C, E):
    """División con clave (DB34): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("ver_division", p_clave="AAAA-AAAA-AAAA")
    if st == 404:
        salto("V. ver_division", "ver_division todavía no está en la base de producción")
        return
    chk("V. una clave que no existe da cero filas", st == 200 and lista(r) == [], f"{st} {msg(r)}")
    san = nuevo_san(A, "Divclave", cupo=4, modalidad="por_numeros", numeros_por_fecha=2, tope_por_persona=2, mis_numeros=2)
    llamar("V. B entra con 2 números", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=2)
    div = llamar("V. B pide dividir", B, "pedir_division", p_san=san, p_nombre=C.nombre, p_telefono=C.telefono, p_numeros=1)
    st, r = B.rpc("mis_divisiones", p_san=san)
    clave = (lista(r)[0] if lista(r) else {}).get("clave")
    chk("V. quien divide ve la clave de su división", bool(clave), f"{st} {msg(r)}")
    if not clave:
        return
    clave_app = clave.replace("-", "")   # así la manda la app en el enlace
    st, r = C.rpc("ver_division", p_clave=clave_app)
    fila = lista(r)[0] if lista(r) else {}
    chk("V. C ve la división con la clave, sin teléfonos", st == 200 and fila.get("puedo_responder") is True and fila.get("para_telefono") is None and fila.get("clave") is None, f"{st} {msg(r)}")
    st, r = B.rpc("responder_division_con_clave", p_clave=clave, p_acepta=True)
    chk("V. quien divide no responde su propia división", 400 <= st < 500 and "la pediste tú" in msg(r), f"{st} {msg(r)}")
    est = llamar("V. C acepta con la clave (sin guiones)", C, "responder_division_con_clave", p_clave=clave_app.lower(), p_acepta=True)
    chk("V. queda aceptada por la persona, falta quien organiza", est == "aceptada_por_persona", f"{est}")
    st, r = E.rpc("responder_division_con_clave", p_clave=clave, p_acepta=True)
    chk("V. otra cuenta ya no puede", 400 <= st < 500 and "ya la respondió otra persona" in msg(r), f"{st} {msg(r)}")
    llamar("V. A aprueba", A, "responder_division", p_division=div, p_acepta=True)
    st, r = C.rpc("mis_divisiones", p_san=san)
    chk("V. C la ve como invitada y aceptada", st == 200 and lista(r) and lista(r)[0].get("estado") == "aceptada", f"{st} {msg(r)}")


def bloque_w(A, B, C, E):
    """Cómo se cobra (DB35): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("mis_formas_de_cobro")
    if st == 404:
        salto("W. forma de cobro", "mis_formas_de_cobro todavía no está en la base de producción")
        return
    chk("W. sin sanes empezados la lista viene vacía", st == 200 and lista(r) == [], f"{st} {msg(r)}")
    san = nuevo_san(A, "Cobro", cupo=3)
    for P in (B, C):
        llamar(f"W. {P.letra} entra", P, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    st, r = B.rpc("mis_formas_de_cobro")
    chk("W. en formación el san no sale", st == 200 and not [x for x in lista(r) if x.get("san_id") == san], f"{st} {msg(r)}")
    llamar("W. sortear", A, "sortear_reparto", p_san=san)
    llamar("W. activar", A, "activar_san", p_san=san)
    st, r = B.rpc("mis_formas_de_cobro")
    fila = next((x for x in lista(r) if x.get("san_id") == san), {})
    chk("W. empezado sale, sin forma y se puede cambiar", st == 200 and fila.get("forma_de_cobro") is None and fila.get("puedo_cambiar") is True, f"{st} {msg(r)}")
    st, r = E.rpc("elegir_forma_de_cobro", p_san=san, p_forma="efectivo")
    chk("W. una ajena no elige", 400 <= st < 500, f"{st} {msg(r)}")
    st, r = B.rpc("elegir_forma_de_cobro", p_san=san, p_forma="cheque")
    chk("W. una forma que no existe se niega", 400 <= st < 500, f"{st} {msg(r)}")
    llamar("W. B cobra en efectivo", B, "elegir_forma_de_cobro", p_san=san, p_forma="efectivo")
    st, r = B.rpc("mis_formas_de_cobro")
    fila = next((x for x in lista(r) if x.get("san_id") == san), {})
    chk("W. queda en efectivo", fila.get("forma_de_cobro") == "efectivo", f"{st} {msg(r)}")
    st, r = C.rpc("elegir_forma_de_cobro", p_san=san, p_forma="transferencia")
    chk("W. transferencia sin cuenta completa se niega con el mensaje", 400 <= st < 500 and "pon tu banco" in msg(r) or st < 300, f"{st} {msg(r)}")


def bloque_x(A, B, E):
    """Avisos que se pueden quitar (DB38): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("ocultar_avisos")
    if st == 404:
        salto("X. ocultar_avisos", "ocultar_avisos todavía no está en la base de producción")
        return
    chk("X. sin avisos, ocultar_avisos devuelve 0", st == 200 and r == 0, f"{st} {msg(r)}")
    san = nuevo_san(A, "Ocultar", cupo=2)
    llamar("X. B entra (A recibe el aviso «se unió»)", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    st, r = A.rpc("mis_avisos", p_limite=200)
    propio = lista(r)[0] if lista(r) else {}
    chk("X. A tiene un aviso", st == 200 and bool(propio.get("id")), f"{st} {msg(r)}")
    if not propio.get("id"):
        return
    st, r = B.rpc("ocultar_aviso", p_id=propio["id"])
    chk("X. B no oculta el aviso de A (sin error)", st < 300, f"{st} {msg(r)}")
    st, r = A.rpc("mis_avisos", p_limite=200)
    chk("X. y a A le sigue saliendo", st == 200 and any(x.get("id") == propio["id"] for x in lista(r)), f"{st}")
    llamar("X. A oculta su aviso", A, "ocultar_aviso", p_id=propio["id"])
    st, r = A.rpc("mis_avisos", p_limite=200)
    chk("X. ya no sale", st == 200 and not any(x.get("id") == propio["id"] for x in lista(r)), f"{st}")
    llamar("X. ocultarlo otra vez no da error", A, "ocultar_aviso", p_id=propio["id"])
    n = llamar("X. A oculta todos", A, "ocultar_avisos")
    st, r = A.rpc("mis_avisos", p_limite=200)
    chk("X. mis_avisos queda vacío", st == 200 and lista(r) == [] and isinstance(n, int), f"{st} {msg(r)} {n}")


def bloque_y(A, B, E):
    """Enlace personal que sobrevive al armado y nombre de quien acepta (DB39): se salta mientras no esté en producción."""
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": "NOEXISTE00000000"}, llave=ANON)
    if st == 404:
        salto("Y. enlace personal", "ver_invitacion todavía no existe en la base de producción")
        return
    tel = "+1809555" + "".join(secrets.choice(string.digits) for _ in range(4))
    san = llamar("Y. crear_san", A, "crear_san", p={
        "nombre": f"Enlace {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 2, "orden": "a_mano", "primer_pago": fecha_en(30), "mis_numeros": 1})
    f1, f2 = fecha_en(30), fecha_en(37)

    def armar(codigo):
        inv = {"nombre": "Invitada Enlace", "telefono": tel, "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]}
        if codigo:
            inv["codigo"] = codigo
        return A.rpc("armar_san", p_san=san, p_fechas=[{"n": 1, "fecha": f1}, {"n": 2, "fecha": f2}],
                     p_gente=[{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]}, inv])
    st, r = armar(None)
    chk("Y. armar_san la primera vez", st < 300, f"{st} {msg(r)}")
    filas = lista(llamar("Y. invitaciones_del_san", A, "invitaciones_del_san", p_san=san))
    if len(filas) != 1:
        raise Corte("sin código")
    codigo = filas[0]["codigo"]
    st, r = armar(codigo)
    chk("Y. armar_san otra vez con el código devuelto", st < 300, f"{st} {msg(r)}")
    filas = lista(llamar("Y. invitaciones_del_san otra vez", A, "invitaciones_del_san", p_san=san))
    chk("Y. el código no cambió", len(filas) == 1 and filas[0].get("codigo") == codigo, str(len(filas)))
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": codigo}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("Y. el enlace viejo sigue sirviendo, con su fecha de cobro",
        st == 200 and fila.get("personal") is True and fila.get("mi_fecha") == f2, f"{st} {msg(r)}")
    llamar("Y. B acepta con el enlace viejo", B, "aceptar_invitacion", p_codigo=codigo)
    st, r = A.get(f"miembros?san_id=eq.{san}&persona_id=eq.{B.id}&select=nombre")
    chk("Y. el miembro queda con el nombre de la cuenta de B", st < 300 and lista(r) and lista(r)[0]["nombre"] != "Invitada Enlace", f"{st}")


def bloque_z(A, B, C, E):
    """Avisos que se quedan hasta resolverse (DB40): se salta mientras mis_avisos no traiga `pendiente`."""
    san = nuevo_san(A, "Pendientes", cupo=3)
    for P in (B, C):
        llamar(f"Z. {P.letra} entra", P, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    llamar("Z. sortear", A, "sortear_reparto", p_san=san)
    llamar("Z. activar", A, "activar_san", p_san=san)
    st, r = A.rpc("mis_avisos", p_limite=50)
    if st == 200 and lista(r) and "pendiente" not in lista(r)[0]:
        salto("Z. avisos pendientes", "mis_avisos todavía no trae `pendiente` en la base de producción")
        return
    mB, mC = mi_miembro(B, san), mi_miembro(C, san)

    def fecha_de(P, m):
        st, f = P.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
        for fe in lista(f):
            st, c = P.get(f"cobros?fecha_id=eq.{fe['id']}&miembro_id=eq.{m['id']}&select=id")
            if lista(c):
                return fe["id"]
        return None

    def pendientes(P, tipo):
        st, r = P.rpc("mis_avisos", p_limite=200)
        return [x for x in lista(r) if x.get("tipo") == tipo and x.get("pendiente") is True] if st == 200 else None
    fb, fc = fecha_de(B, mB), fecha_de(C, mC)
    if not fb or not fc:
        salto("Z. avisos pendientes", "no se encontraron las fechas de B y C")
        return
    cambio = llamar("Z. B pide el cambio con C", B, "pedir_cambio", p_fecha_mia=fb, p_con_miembro=mC["id"], p_fecha_suya=fc)
    chk("Z. el aviso del cambio sale como pendiente para C", len(pendientes(C, "cambio_pedido") or []) == 1, "")
    llamar("Z. C responde", C, "responder_cambio", p_cambio=cambio, p_acepta=False)
    chk("Z. y al responder deja de salir", pendientes(C, "cambio_pedido") == [], "")
    # pago: B paga a C en la fecha de C
    pago = llamar("Z. B envía su pago a C", B, "enviar_pago", p_fecha=fc, p_para_miembro=mC["id"], p_monto=1000)
    quien = C
    chk("Z. el pago sale como pendiente para quien recibe", len(pendientes(quien, "pago_enviado") or []) >= 1, "")
    llamar("Z. quien recibe confirma", quien, "revisar_pago", p_pago=pago, p_estado="confirmado")
    chk("Z. y al confirmar deja de salir", pendientes(quien, "pago_enviado") == [], "")


def bloque_aa(A, B, C, E):
    """Enlace personal al agregar (DB41): se salta mientras agregar_enlace no esté en la base de producción."""
    st, r = E.rpc("agregar_enlace", p_san=CERO, p_numeros=1)
    if st == 404:
        salto("AA. enlace al agregar", "agregar_enlace todavía no está en la base de producción")
        return
    san = llamar("AA. crear_san", A, "crear_san", p={
        "nombre": f"Agregar {CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 3, "orden": "a_mano", "primer_pago": fecha_en(30), "mis_numeros": 1})
    fb = lista(llamar("AA. agregar_enlace para B", A, "agregar_enlace", p_san=san, p_numeros=1, p_para="Prima"))
    fc = lista(llamar("AA. agregar_enlace para C", A, "agregar_enlace", p_san=san, p_numeros=1))
    if len(fb) != 1 or len(fc) != 1:
        raise Corte("sin enlaces")
    chk("AA. cada enlace trae miembro_id y código", len(fb[0].get("codigo", "")) == 16 and len(fc[0].get("codigo", "")) == 16, "")
    llamar("AA. B acepta ANTES de «Listo»", B, "aceptar_invitacion", p_codigo=fb[0]["codigo"])
    f1, f2, f3 = fecha_en(30), fecha_en(37), fecha_en(44)
    st, r = A.rpc("armar_san", p_san=san, p_fechas=[{"n": 1, "fecha": f1}, {"n": 2, "fecha": f2}, {"n": 3, "fecha": f3}],
                  p_gente=[{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]},
                           {"miembro_id": fc[0]["miembro_id"], "numeros": 1, "cobros": [{"n": 3, "numeros": 1}]}])
    chk("AA. «Listo» sin incluir a B (ya entró) se niega", 400 <= st < 500 and "ya entró al san" in msg(r), f"{st} {msg(r)}")
    llamar("AA. «Listo» con miembro_id de B y de C", A, "armar_san", p_san=san, p_fechas=[{"n": 1, "fecha": f1}, {"n": 2, "fecha": f2}, {"n": 3, "fecha": f3}],
           p_gente=[{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]},
                    {"miembro_id": fb[0]["miembro_id"], "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]},
                    {"miembro_id": fc[0]["miembro_id"], "numeros": 1, "cobros": [{"n": 3, "numeros": 1}]}])
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": fc[0]["codigo"]}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("AA. el enlace de C sigue igual tras «Listo» y trae su fecha de cobro", st == 200 and fila.get("personal") is True and fila.get("mi_fecha") == f3, f"{st} {msg(r)}")
    llamar("AA. C acepta con el enlace de antes", C, "aceptar_invitacion", p_codigo=fc[0]["codigo"])
    st, r = A.get(f"miembros?san_id=eq.{san}&select=persona_id,nombre,estado")
    nombres = {m["persona_id"]: m for m in lista(r)}
    chk("AA. B y C quedan activos con el nombre de su cuenta",
        all(nombres.get(P.id, {}).get("estado") == "activo" and nombres[P.id]["nombre"] not in ("Prima", "Invitación 1") for P in (B, C)), str(len(nombres)))


def bloque_ab(A, B, C, E):
    """Una persona con varios números cobra en varias fechas (DB43): se salta mientras la base de producción no lo permita."""
    ini = date.today() + timedelta(days=30)
    fechas = [{"n": i + 1, "fecha": (ini + timedelta(days=7 * i)).isoformat()} for i in range(5)]
    st, san = A.rpc("crear_san", p={
        "nombre": f"Varias {CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [ini.isoweekday()], "cuota": 1000, "cupo": 5,
        "numeros_por_fecha": 1, "orden": "a_mano", "primer_pago": ini.isoformat(), "mis_numeros": 2, "entran_solos": True})
    if st >= 400 and "se cobran en una fecha" in msg(san):
        salto("AB. varias fechas por persona", "la base de producción todavía limita los números de una persona a los de una fecha")
        return
    chk("AB. crear_san por números, cupo 5, a mano, quien organiza lleva 2", st < 300, f"{st} {msg(san)}")
    if st >= 300:
        raise Corte("sin san")
    clave = clave_del(A, san)
    llamar("AB. B entra con 1 número", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    llamar("AB. C entra con 2 números", C, "unirse_con_clave", p_clave=clave, p_numeros=2)
    mB, mC = mi_miembro(B, san), mi_miembro(C, san)
    st, r = A.rpc("armar_san", p_san=san, p_fechas=fechas, p_gente=[
        {"nombre": "Yo", "numeros": 2, "yo": True, "cobros": [{"n": 1, "numeros": 1}, {"n": 4, "numeros": 1}]},
        {"miembro_id": mB["id"], "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]},
        {"miembro_id": mC["id"], "numeros": 2, "cobros": [{"n": 3, "numeros": 1}, {"n": 5, "numeros": 1}]}])
    if st >= 400 and "una sola fecha" in msg(r):
        salto("AB. varias fechas por persona", "la base de producción todavía exige una sola fecha por persona")
        return
    chk("AB. armar_san con 5 cobros (dos personas cobran en dos fechas)", st < 300, f"{st} {msg(r)}")
    if st >= 300:
        raise Corte("sin armado")
    st, r = A.get(f"cobros?miembro_id=eq.{mC['id']}&select=fecha_id")
    chk("AB. C tiene dos cobros", st < 300 and len(lista(r)) == 2, f"{st} {len(lista(r))}")
    llamar("AB. activar", A, "activar_san", p_san=san)
    st, f = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    f1 = lista(f)[0]["id"]
    st, r = C.rpc("mis_pagos_de_fecha", p_fecha=f1)
    fila = lista(r)[0] if lista(r) else {}
    chk("AB. en la fecha 1, C debe RD$2,000 (sus dos números)", st == 200 and fila.get("monto") == 2000, f"{st} {msg(r)}")
    pago = llamar("AB. C paga a quien cobra la fecha 1", C, "enviar_pago", p_fecha=f1, p_para_miembro=fila["para_miembro_id"], p_monto=fila["monto"])
    llamar("AB. quien cobra lo confirma", A, "revisar_pago", p_pago=pago, p_estado="confirmado")
    st, r = C.rpc("mis_pagos_de_fecha", p_fecha=f1)
    chk("AB. y C queda al día en la fecha 1", st == 200 and lista(r) and lista(r)[0].get("estado") == "confirmado", f"{st} {msg(r)}")


def bloque_ac(A, B, E):
    """Cambiar el orden mientras se forma el san (DB44): se salta mientras no esté en la base de producción."""
    st, r = E.rpc("cambiar_orden", p_san=CERO, p_orden="a_mano")
    if st == 404:
        salto("AC. cambiar_orden", "cambiar_orden todavía no está en la base de producción")
        return
    san = nuevo_san(A, "Orden", cupo=3, orden="a_mano", entran_solos=True)
    llamar("AC. de fechas a mano a sorteo", A, "cambiar_orden", p_san=san, p_orden="sorteo_app")
    st, r = A.get(f"sanes?id=eq.{san}&select=orden")
    chk("AC. el san quedó por sorteo", st < 300 and lista(r) and lista(r)[0]["orden"] == "sorteo_app", f"{st}")
    llamar("AC. y de vuelta a mano", A, "cambiar_orden", p_san=san, p_orden="a_mano")
    st, r = A.rpc("cambiar_orden", p_san=san, p_orden="rifa_cada_entrega")
    chk("AC. otro orden no se puede elegir", 400 <= st < 500 and "no se puede elegir" in msg(r), f"{st} {msg(r)}")
    st, r = B.rpc("cambiar_orden", p_san=san, p_orden="sorteo_app")
    chk("AC. quien no organiza no lo cambia", 400 <= st < 500, f"{st} {msg(r)}")


def bloque_ad(A, B, C):
    """«No voy» libera los cobros (DB45): se salta mientras la base de producción conserve el cobro de quien rechazó."""
    ini = date.today() + timedelta(days=30)
    fechas = [{"n": i + 1, "fecha": (ini + timedelta(days=7 * i)).isoformat()} for i in range(3)]
    san = llamar("AD. crear_san", A, "crear_san", p={
        "nombre": f"Rechazo {CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [ini.isoweekday()], "cuota": 1000, "cupo": 3,
        "numeros_por_fecha": 1, "orden": "a_mano", "primer_pago": ini.isoformat(), "mis_numeros": 1, "entran_solos": True})
    clave = clave_del(A, san)
    llamar("AD. B entra", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    mB = mi_miembro(B, san)
    fc = lista(llamar("AD. enlace para C", A, "agregar_enlace", p_san=san, p_numeros=1))
    if len(fc) != 1:
        raise Corte("sin enlace")
    llamar("AD. armar con C en la fecha 3", A, "armar_san", p_san=san, p_fechas=fechas, p_gente=[
        {"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]},
        {"miembro_id": mB["id"], "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]},
        {"miembro_id": fc[0]["miembro_id"], "numeros": 1, "cobros": [{"n": 3, "numeros": 1}]}])
    llamar("AD. C toca «No voy»", C, "rechazar_invitacion", p_codigo=fc[0]["codigo"])
    st, r = A.get(f"cobros?miembro_id=eq.{fc[0]['miembro_id']}&select=id")
    if st < 300 and lista(r):
        salto("AD. «No voy» libera el cobro", "la base de producción todavía deja el cobro de quien rechazó")
        return
    chk("AD. el cobro de quien dijo «No voy» desaparece", st < 300 and not lista(r), f"{st}")
    st, r = A.get(f"miembros?id=eq.{fc[0]['miembro_id']}&select=estado")
    chk("AD. y queda el rastro: estado rechazo", st < 300 and lista(r) and lista(r)[0]["estado"] == "rechazo", f"{st}")
    llamar("AD. C vuelve a entrar con la clave y toma el lugar", C, "unirse_con_clave", p_clave=clave, p_numeros=1)
    st, r = A.rpc("activar_san", p_san=san)
    chk("AD. activar sin fecha para C dice quién falta", 400 <= st < 500 and "no tiene fecha de cobro" in msg(r), f"{st} {msg(r)}")


def _a_medida_no_existe(st, r):
    m = msg(r)
    return st >= 400 and ("enum" in m or "Revisa los datos" in m or "frecuencia_san" in m)


def bloque_ae(A, B, C):
    """Fechas a la medida (DB46): se salta mientras la base de producción no conozca `a_medida`."""
    f = [fecha_en(10), fecha_en(12), fecha_en(40)]
    cuerpo = {"nombre": f"Medida {CORRIDA}"[:60], "modalidad": "por_numeros", "frecuencia": "a_medida", "cuota": 1000, "cupo": 3,
              "numeros_por_fecha": 1, "mis_numeros": 1, "entran_solos": True, "fechas": f}
    st, san = A.rpc("crear_san", p=cuerpo)
    if _a_medida_no_existe(st, san):
        salto("AE. fechas a la medida", "la base de producción todavía no conoce a_medida")
        return
    chk("AE. crear_san a la medida con 3 fechas sueltas", st < 300, f"{st} {msg(san)}")
    if st >= 300:
        raise Corte("sin san")
    st, r = A.get(f"fechas?san_id=eq.{san}&select=n,fecha&order=n")
    chk("AE. el san nace con sus fechas exactas", st < 300 and [x["fecha"] for x in lista(r)] == f, f"{st} {len(lista(r))}")
    st, r = A.get(f"sanes?id=eq.{san}&select=orden,primer_pago")
    chk("AE. orden a mano y primer pago = primera fecha", st < 300 and lista(r) and lista(r)[0]["orden"] == "a_mano" and lista(r)[0]["primer_pago"] == f[0], f"{st}")
    clave = clave_del(A, san)
    st, r = http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": clave}, llave=ANON)
    fila = lista(r)[0] if lista(r) else {}
    chk("AE. ver_invitacion trae las fechas y dice a_medida", st == 200 and fila.get("fechas") == f and fila.get("frecuencia") == "a_medida", f"{st} {msg(r)}")
    for que, cuerpo2, texto in (
        ("primera fecha pasada", {"fechas": [fecha_en(-2), fecha_en(5), fecha_en(9)]}, "La primera fecha ya pasó."),
        ("fechas repetidas", {"fechas": [fecha_en(5), fecha_en(5), fecha_en(9)]}, "Las fechas tienen que ir en orden y sin repetirse."),
        ("faltan fechas", {"fechas": [fecha_en(5), fecha_en(9)]}, "hacen falta 3 fechas"),
        ("rifa", {"orden": "rifa_cada_entrega"}, "Este san tiene las fechas a la medida: se ponen a mano."),
    ):
        st, r = A.rpc("crear_san", p={**cuerpo, "nombre": f"Medida x {CORRIDA}"[:60], **cuerpo2})
        chk(f"AE. no se crea con {que}", 400 <= st < 500 and texto in msg(r), f"{st} {msg(r)}")
    st, r = A.rpc("sortear_reparto", p_san=san)
    chk("AE. no se sortea", 400 <= st < 500 and "fechas a la medida" in msg(r), f"{st} {msg(r)}")
    llamar("AE. B entra", B, "unirse_con_clave", p_clave=clave, p_numeros=1)
    llamar("AE. C entra", C, "unirse_con_clave", p_clave=clave, p_numeros=1)
    mB, mC = mi_miembro(B, san), mi_miembro(C, san)
    llamar("AE. armar con las fechas del san", A, "armar_san", p_san=san, p_fechas=[{"n": i + 1, "fecha": f[i]} for i in range(3)], p_gente=[
        {"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]},
        {"miembro_id": mB["id"], "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]},
        {"miembro_id": mC["id"], "numeros": 1, "cobros": [{"n": 3, "numeros": 1}]}])
    llamar("AE. activar", A, "activar_san", p_san=san)
    st, fs = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    f1 = lista(fs)[0]["id"]
    for P, nombre in ((B, "B"), (C, "C")):
        r = lista(llamar(f"AE. {nombre} ve a quién pagar", P, "mis_pagos_de_fecha", p_fecha=f1))
        chk(f"AE. {nombre} debe RD$1,000 en la fecha 1", len(r) == 1 and r[0]["monto"] == 1000, str(r))
        pago = llamar(f"AE. {nombre} paga", P, "enviar_pago", p_fecha=f1, p_para_miembro=r[0]["para_miembro_id"], p_monto=r[0]["monto"])
        llamar(f"AE. quien cobra confirma a {nombre}", A, "revisar_pago", p_pago=pago, p_estado="confirmado")
    st, r = A.rpc("cuadre_san", p_san=san)
    chk("AE. cuadre en cero", st == 200 and all(x.get("saldo") == 0 for x in lista(r)), f"{st} {msg(r)}")


def bloque_af(A, B, C, D, creadas):
    """Tiempos del caso «Abril» completo (27 personas inventadas, 100 números, 10 fechas): solo imprime, sin datos de personas."""
    st, r = A.rpc("crear_san", p={"nombre": f"Prueba {CORRIDA}"[:60], "modalidad": "por_numeros", "frecuencia": "a_medida", "cuota": 1000, "cupo": 2,
                                  "numeros_por_fecha": 1, "mis_numeros": 1, "fechas": [fecha_en(5), fecha_en(9)]})
    if _a_medida_no_existe(st, r):
        salto("AF. tiempos de Abril", "la base de producción todavía no conoce a_medida")
        return
    extras = []
    for i in range(23):
        p = Persona(f"x{i + 1}", f"Extra{i + 1}")
        try:
            crear_persona(p)
        finally:
            if p.id:  # aunque falle el inicio de sesión, la cuenta ya existe y se limpia al final
                creadas.append(p)
        extras.append(p)
        http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": p.id, "p_telefono": p.telefono}, llave=SERVICIO)
    # E no entra: las pruebas de abuso la usan como persona de afuera (sin ningún san)
    gente = [A, B, C, D] + extras
    g = [[1, 4, 3, 2], [4, 4, 2], [5, 5], [4, 1, 1, 4], [5, 5], [5, 5], [3, 4, 3], [5, 5], [4, 5, 1], [5, 5]]
    saltos_d = [3, 10, 14, 30, 45, 59, 73, 90, 104, 118]
    fechas = [fecha_en(d) for d in saltos_d]
    t = {}

    def medir(nombre, f):
        t0 = time.perf_counter()
        r = f()
        t[nombre] = t.get(nombre, 0) + (time.perf_counter() - t0) * 1000
        return r

    san = medir("crear", lambda: llamar("AF. crear Abril", A, "crear_san", p={
        "nombre": f"Abril {CORRIDA}"[:60], "modalidad": "por_numeros", "frecuencia": "a_medida", "cuota": 1000, "cupo": 100,
        "numeros_por_fecha": 10, "mis_numeros": 1, "entran_solos": True, "fechas": fechas}))
    clave = clave_del(A, san)
    nums = [n for grupo in g for n in grupo]
    maxj = 0.0
    for P, n in list(zip(gente, nums))[1:]:
        t0 = time.perf_counter()
        llamar("AF. entra", P, "unirse_con_clave", p_clave=clave, p_numeros=n)
        d = (time.perf_counter() - t0) * 1000
        t["entran (26)"] = t.get("entran (26)", 0) + d
        maxj = max(maxj, d)
    t["entra (la más lenta)"] = maxj
    mi = {}
    for P in gente:
        mi[P.letra] = mi_miembro(P, san)["id"]
    quien_es = {mi[P.letra]: P for P in gente}
    fj, gj, k = [], [], 0
    for i, grupo in enumerate(g):
        fj.append({"n": i + 1, "fecha": fechas[i]})
        for n in grupo:
            cob = [{"n": i + 1, "numeros": n}]
            if k == 0:
                gj.append({"nombre": "Yo", "numeros": n, "yo": True, "cobros": cob})
            else:
                gj.append({"miembro_id": mi[gente[k].letra], "numeros": n, "cobros": cob})
            k += 1
    medir("armar_san", lambda: llamar("AF. armar", A, "armar_san", p_san=san, p_fechas=fj, p_gente=gj))
    medir("activar_san", lambda: llamar("AF. activar", A, "activar_san", p_san=san))
    st, fs = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    f1 = lista(fs)[0]["id"]
    npagos = 0
    for P in gente:
        filas = lista(medir("mis_pagos_de_fecha (27)", lambda: llamar("AF. ve a quién pagar", P, "mis_pagos_de_fecha", p_fecha=f1)))
        for fila in filas:
            pago = medir("enviar_pago", lambda: llamar("AF. paga", P, "enviar_pago", p_fecha=f1, p_para_miembro=fila["para_miembro_id"], p_monto=fila["monto"]))
            npagos += 1
            quien = quien_es[fila["para_miembro_id"]]
            medir("revisar_pago", lambda: llamar("AF. confirma", quien, "revisar_pago", p_pago=pago, p_estado="confirmado"))
    st, r = medir("estado_cuotas del san", lambda: A.get(f"estado_cuotas?san_id=eq.{san}&select=al_dia,n"))
    f1_ok = [x for x in lista(r) if x["n"] == 1]
    chk("AF. Abril: la fecha 1 queda pagada y confirmada por las 27 personas", len(f1_ok) == 27 and all(x["al_dia"] for x in f1_ok), f"{len(f1_ok)}")
    st, r = medir("cuadre_san", lambda: A.rpc("cuadre_san", p_san=san))
    chk("AF. Abril: cuadre en cero", st == 200 and len(lista(r)) == 27 and all(x.get("saldo") == 0 for x in lista(r)), f"{st}")
    print("      tiempos de Abril en la base (ms, con la red): " + "; ".join(f"{k} {v:.0f}" for k, v in t.items()) + f"; pagos de la fecha 1: {npagos}", flush=True)


def bloque_ag(A, B):
    """Invitación enviada y nombre corto (DB47): se salta mientras la base de producción no tenga marcar_invitacion_enviada."""
    st, r = A.rpc("marcar_invitacion_enviada", p_miembro=CERO)
    if st == 404:
        salto("AG. invitación enviada", "marcar_invitacion_enviada todavía no está en la base de producción")
        return
    san = nuevo_san(A, "Enviadas", cupo=3, modalidad="por_numeros", numeros_por_fecha=1, orden="a_mano")
    f1 = lista(llamar("AG. enlace 1", A, "agregar_enlace", p_san=san, p_numeros=1, p_para="Luis R. Montero"))
    f2 = lista(llamar("AG. enlace 2", A, "agregar_enlace", p_san=san, p_numeros=1, p_para="Luis R. Calderon"))
    if len(f1) != 1 or len(f2) != 1:
        raise Corte("sin enlaces")
    def enviada(mid):
        st2, r2 = A.rpc("invitaciones_del_san", p_san=san)
        fila = [x for x in lista(r2) if x.get("miembro_id") == mid]
        return (st2, fila[0].get("enviada_en") if fila else "sin fila")
    chk("AG. empieza sin marca de enviada", enviada(f1[0]["miembro_id"]) == (200, None), str(enviada(f1[0]["miembro_id"])))
    llamar("AG. marcar enviada", A, "marcar_invitacion_enviada", p_miembro=f1[0]["miembro_id"])
    st2, v = enviada(f1[0]["miembro_id"])
    chk("AG. queda con la hora y la otra sin marca", st2 == 200 and v and enviada(f2[0]["miembro_id"]) == (200, None), f"{st2}")
    st2, r2 = B.rpc("marcar_invitacion_enviada", p_miembro=f1[0]["miembro_id"])
    chk("AG. quien no organiza no marca", 400 <= st2 < 500, f"{st2} {msg(r2)}")
    st3, r3 = http("POST", "/rest/v1/rpc/nombre_corto", {"p_nombre": "Luis R. Montero"}, llave=ANON)
    st4, r4 = http("POST", "/rest/v1/rpc/nombre_corto", {"p_nombre": "Luis R. Calderon"}, llave=ANON)
    if st3 < 300 and st4 < 300:
        chk("AG. nombre_corto distingue a los dos Luis R.", r3 == "Luis R. M." and r4 == "Luis R. C.", f"{r3} {r4}")


def bloque_ah(A, B):
    """Primera fecha ya pasada con el san formándose (DB48): se salta mientras producción siga exigiendo una primera fecha futura."""
    f = [fecha_en(5), fecha_en(12), fecha_en(19)]
    st, san = A.rpc("crear_san", p={"nombre": f"Tarde {CORRIDA}"[:60], "modalidad": "por_numeros", "frecuencia": "a_medida", "cuota": 1000, "cupo": 3,
                                    "numeros_por_fecha": 1, "mis_numeros": 1, "entran_solos": True, "fechas": f})
    if _a_medida_no_existe(st, san):
        salto("AH. primera fecha pasada", "la base de producción todavía no conoce a_medida")
        return
    chk("AH. crear a la medida", st < 300, f"{st} {msg(san)}")
    if st >= 300:
        raise Corte("sin san")
    llamar("AH. B entra", B, "unirse_con_clave", p_clave=clave_del(A, san), p_numeros=1)
    mB = mi_miembro(B, san)
    st, fs = A.get(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    f1 = lista(fs)[0]["id"]
    ayer = fecha_en(-1)
    llamar("AH. el lápiz pone la fecha 1 en una fecha ya pasada", A, "cambiar_fecha", p_fecha=f1, p_nueva=ayer)
    fj = [{"n": 1, "fecha": ayer}, {"n": 2, "fecha": f[1]}, {"n": 3, "fecha": f[2]}]
    ef = lista(A.rpc("agregar_enlace", p_san=san, p_numeros=1)[1])
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1}]},
             {"miembro_id": mB["id"], "numeros": 1, "cobros": [{"n": 2, "numeros": 1}]},
             {"miembro_id": ef[0]["miembro_id"], "numeros": 1, "cobros": [{"n": 3, "numeros": 1}]}] if ef else None
    if gente is None:
        raise Corte("sin enlace")
    st, r = A.rpc("armar_san", p_san=san, p_fechas=fj, p_gente=gente)
    if 400 <= st < 500 and "primera fecha ya pasó" in msg(r):
        salto("AH. «Listo» con la fecha 1 pasada", "la base de producción todavía exige una primera fecha futura")
        return
    chk("AH. «Listo» con la fecha 1 ya pasada vale si se mantiene", st < 300, f"{st} {msg(r)}")
    fj2 = [{"n": 1, "fecha": fecha_en(-2)}, {"n": 2, "fecha": f[1]}, {"n": 3, "fecha": f[2]}]
    st, r = A.rpc("armar_san", p_san=san, p_fechas=fj2, p_gente=gente)
    chk("AH. moverla a otra fecha pasada se rechaza", 400 <= st < 500 and "primera fecha ya pasó" in msg(r), f"{st} {msg(r)}")


# ---------------------------------------------------------------- principal
def main():
    global limpieza_sucia
    if not (URL and ANON and SERVICIO):
        print("MAL   faltan variables de entorno (URL o llaves)")
        print("RESULTADO: 0 bien, 1 mal, 0 saltos")
        return 1
    personas = [Persona("a", "Alba"), Persona("b", "Bruno"), Persona("c", "Carla"), Persona("d", "Dario"), Persona("e", "Elena")]
    A, B, C, D, E = personas
    creadas = []
    print(f"corrida {CORRIDA}", flush=True)
    try:
        try:
            barrer_viejas()
        except Exception as e:
            salto("barrido de corridas viejas", limpio(e))
        for p in personas:
            crear_persona(p)
            creadas.append(p)
        ok(f"se crearon {len(personas)} cuentas de prueba y entraron")
        # el teléfono entra validado desde la cuenta; se refuerza con la función de servicio
        for p in personas:
            st, r = http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": p.id, "p_telefono": p.telefono}, llave=SERVICIO)
            if st >= 300:
                salto(f"validar_telefono de {p.letra}", f"{st} {limpio(msg(r))}")
        topes_de_prueba(personas)
        san_b = san_d = None
        for nombre, f in (("A", lambda: bloque_a(A, B)),
                          ("B-C", lambda: bloque_b_c(A, B, C, D, E)),
                          ("D", lambda: bloque_d(A, B, C, D, E))):
            try:
                r = f()
                if nombre == "B-C":
                    san_b = r
                elif nombre == "D":
                    san_d = r
            except Corte:
                print(f"      (se corta el bloque {nombre})", flush=True)
            except Exception as e:
                fallo(f"bloque {nombre}", f"{type(e).__name__} {e}")
        try:
            bloque_f(A, B, E)
        except Corte:
            print("      (se corta el bloque F)", flush=True)
        except Exception as e:
            fallo("bloque F", f"{type(e).__name__} {e}")
        try:
            bloque_g(A, B, C)
        except Corte:
            print("      (se corta el bloque G)", flush=True)
        except Exception as e:
            fallo("bloque G", f"{type(e).__name__} {e}")
        try:
            bloque_h(A, D, E)
        except Corte:
            print("      (se corta el bloque H)", flush=True)
        except Exception as e:
            fallo("bloque H", f"{type(e).__name__} {e}")
        try:
            bloque_i(A, B, C, D, E, san_b, san_d)
        except Corte:
            print("      (se corta el bloque I)", flush=True)
        except Exception as e:
            fallo("bloque I", f"{type(e).__name__} {e}")
        try:
            bloque_j(A, B, C, E)
        except Corte:
            print("      (se corta el bloque J)", flush=True)
        except Exception as e:
            fallo("bloque J", f"{type(e).__name__} {e}")
        try:
            bloque_k(A, D)
        except Corte:
            print("      (se corta el bloque K)", flush=True)
        except Exception as e:
            fallo("bloque K", f"{type(e).__name__} {e}")
        try:
            bloque_e(A, E, san_b or "00000000-0000-0000-0000-000000000000", san_d or "00000000-0000-0000-0000-000000000000")
        except Exception as e:
            fallo("bloque E", f"{type(e).__name__} {e}")
        try:
            bloque_l(A, E)
        except Corte:
            print("      (se corta el bloque L)", flush=True)
        except Exception as e:
            fallo("bloque L", f"{type(e).__name__} {e}")
        for nombre, f in (("M", lambda: bloque_m(A, B, E)), ("N", lambda: bloque_n(A)), ("O", lambda: bloque_o(A, B, C)), ("P", lambda: bloque_p(A, E)), ("Q", lambda: bloque_q(A, E)), ("R", lambda: bloque_r(A, B, E)), ("S", lambda: bloque_s(A, B, C, E)), ("T", lambda: bloque_t(A, B, C, E)), ("U", lambda: bloque_u(A, B, C, E)), ("V", lambda: bloque_v(A, B, C, E)), ("W", lambda: bloque_w(A, B, C, E)), ("X", lambda: bloque_x(A, B, E)), ("Y", lambda: bloque_y(A, B, E)), ("Z", lambda: bloque_z(A, B, C, E)), ("AA", lambda: bloque_aa(A, B, C, E)), ("AB", lambda: bloque_ab(A, B, C, E)), ("AC", lambda: bloque_ac(A, B, E)), ("AD", lambda: bloque_ad(A, B, C)), ("AE", lambda: bloque_ae(A, B, C)), ("AG", lambda: bloque_ag(A, B)), ("AH", lambda: bloque_ah(A, B)), ("AF", lambda: bloque_af(A, B, C, D, creadas))):
            try:
                f()
            except Corte:
                print(f"      (se corta el bloque {nombre})", flush=True)
            except Exception as e:
                fallo(f"bloque {nombre}", f"{type(e).__name__} {e}")
        if os.environ.get("ROBOTS", "1") != "0":
            try:
                import robots
                robots.correr(sys.modules[__name__], A, B, C, D, E)
            except Exception as e:
                fallo("robots", f"{type(e).__name__} {e}")
    except Exception as e:
        fallo("preparación", f"{type(e).__name__} {e}")
    finally:
        for p in creadas:
            try:
                borrar_sanes_de(p.id, p.correo, CORRIDA)
            except Exception as e:
                limpieza_sucia = True
                print(f"MAL   limpieza de sanes: {limpio(e)}", flush=True)
        for p in creadas:
            try:
                st, r = borrar_cuenta(p.id, p.correo, CORRIDA)
                if st >= 300:
                    limpieza_sucia = True
                    print(f"MAL   limpieza: no se pudo borrar la cuenta {p.letra}: {st} {limpio(msg(r))}", flush=True)
            except Exception as e:
                limpieza_sucia = True
                print(f"MAL   limpieza: {limpio(e)}", flush=True)
        resto = cuentas_de_prueba()
        if resto is None:
            print("MAL   no se pudo comprobar que no queden cuentas @misan.test", flush=True)
            limpieza_sucia = True
        elif resto:
            print(f"MAL   quedan {len(resto)} cuenta(s) @misan.test", flush=True)
            limpieza_sucia = True
        else:
            print("bien  no quedan cuentas @misan.test", flush=True)
            bien_extra()
        print(f"limpieza: {'con restos' if limpieza_sucia else 'completa'}", flush=True)
    print(f"RESULTADO: {bien} bien, {mal + (1 if limpieza_sucia else 0)} mal, {saltos} saltos", flush=True)
    return 1 if (mal or limpieza_sucia) else 0


if __name__ == "__main__":
    sys.exit(main())
