"""Robots de MiSan contra el servidor real (se llaman al final de pruebas_nube.py, mismo proceso).

Cuatro robots (solo biblioteca estándar):
  1. carreras   - hilos con barrera que hacen lo mismo a la vez; después se revisa el estado con la llave de servicio (solo lectura)
  2. abuso      - todo lo que no debe poder hacerse tiene que fallar limpio (4xx con mensaje), jamás un 5xx
  3. ciclo      - un san «igual» y uno «por números» (con una persona sin la app) de principio a fin, con el cuadre en cero
  4. carga      - 3 robots a la vez con lecturas mezcladas; se imprimen la mediana y el p95 (informativo)

Reglas: solo cuentas @misan.test de la corrida (A organiza, B y C son miembros, D se une a los sanes de las carreras,
E es la persona de afuera); nunca se imprimen llaves, JWT ni teléfonos completos; los sanes los crea siempre A y los
borra la limpieza de pruebas_nube.py. Se apaga con la variable ROBOTS=0.
"""
import base64
import json
import re
import secrets
import statistics
import string
import threading
import time
import traceback
import urllib.error
import urllib.request
import uuid
from datetime import date, timedelta

REPS = 5
CERO = "00000000-0000-0000-0000-000000000000"
pn = None  # módulo pruebas_nube (se le pasan los contadores y las ayudas)
_cerrojo = threading.Lock()
llamadas = 0
cincos = []  # respuestas 5xx o caídas de red vistas por los robots
capturas_subidas = []  # rutas de storage que hay que borrar al final
CTX = {}  # lo que se arma una vez y se reutiliza


class Prep(Exception):
    """No se pudo armar el escenario de la prueba (no es un hallazgo: se anota como salto)."""


# ---------------------------------------------------------------- ayudas
def L(r):
    return r if isinstance(r, list) else []


def mj(r):
    return pn.msg(r)


def exito(x):
    return x is not None and 200 <= x[0] < 300


def limpio_4xx(st, r):
    """Un rechazo bien hecho: 4xx y sin filtraciones de la base (restricciones, trazas)."""
    if not (400 <= st < 500):
        return False
    t = json.dumps(r, ensure_ascii=False).lower() if not isinstance(r, str) else r.lower()
    return not any(k in t for k in ("violates", "duplicate key", "null value in column", "traceback", "stack"))


def vacio(r):
    return r is None or r == [] or r == {} or r == ""


def instalar(modulo):
    """Cuenta las llamadas y apunta los 5xx de todo lo que hagan los robots."""
    global pn
    pn = modulo
    original = modulo.http

    def contado(metodo, ruta, cuerpo=None, llave=None, jwt=None, extra=None):
        global llamadas
        st, r = original(metodo, ruta, cuerpo, llave, jwt, extra)
        with _cerrojo:
            llamadas += 1
            if st == 0 or st >= 500:
                cincos.append(f"{st} {metodo} {ruta.split('?')[0][:70]}")
        return st, r

    modulo.http = contado


def sv(ruta):
    """Lectura con la llave de servicio (solo para comprobar el estado). None si falla."""
    st, r = pn.http("GET", "/rest/v1/" + ruta, llave=pn.SERVICIO)
    return r if st < 300 and isinstance(r, list) else None


def tel_azar():
    while True:  # nunca uno que sea de una cuenta de prueba (si no, «Relevo» sería de verdad esa persona)
        t = "+1809555" + "".join(secrets.choice(string.digits) for _ in range(4))
        if t not in CTX.get("tels", ()):
            return t


def dia(n):
    return (date.today() + timedelta(days=n)).isoformat()


def carrera(*tareas):
    """Lanza las tareas a la vez (barrera) y devuelve [(estado, cuerpo)] en el mismo orden."""
    barrera = threading.Barrier(len(tareas))
    salida = [None] * len(tareas)

    def corre(i, t):
        try:
            barrera.wait(30)
        except threading.BrokenBarrierError:
            pass
        try:
            salida[i] = t()
        except Exception as e:  # noqa: BLE001
            salida[i] = (0, {"message": type(e).__name__})

    hilos = [threading.Thread(target=corre, args=(i, t)) for i, t in enumerate(tareas)]
    for h in hilos:
        h.start()
    for h in hilos:
        h.join(120)
    return [s if s is not None else (0, {"message": "sin respuesta"}) for s in salida]


class Serie:
    """Varias repeticiones de la misma prueba: un solo «bien/mal» al final, con el detalle de la primera que falló."""

    def __init__(self, nombre, reps=REPS):
        self.nombre, self.reps, self.hechas, self.malas, self.preps = nombre, reps, 0, [], []

    def correr(self, f):
        for i in range(self.reps):
            try:
                f(i)
            except Prep as e:
                self.preps.append(f"rep {i}: {e}")
            except Exception as e:  # noqa: BLE001
                self.hechas += 1
                self.malas.append(f"rep {i}: {type(e).__name__} {e}")

    def anotar(self, cond, detalle):
        self.hechas += 1
        if not cond:
            self.malas.append(detalle)

    def cerrar(self):
        if self.hechas == 0:
            pn.salto(f"carreras. {self.nombre}", "no se pudo armar: " + "; ".join(self.preps[:2]))
            return
        extra = f" ({len(self.preps)} sin armar)" if self.preps else ""
        pn.chk(f"carreras. {self.nombre}: {self.hechas - len(self.malas)}/{self.hechas} repeticiones{extra}",
               not self.malas, "; ".join(self.malas[:2]))


def sin_5xx(res):
    return all(x[0] != 0 and x[0] < 500 for x in res)


# ---------------------------------------------------------------- escenarios
def crear(A, cupo, nombre, entran=True, primer=None, mis=1):
    primer = primer or (date.today() + timedelta(days=7))
    st, r = A.rpc("crear_san", p={
        "nombre": f"{nombre} {pn.CORRIDA}"[:60], "modalidad": "igual", "frecuencia": "semanal", "dias": [primer.isoweekday()],
        "cuota": 1000, "cupo": cupo, "primer_pago": primer.isoformat(), "mis_numeros": mis, "entran_solos": entran})
    if st >= 300 or not isinstance(r, str):
        raise Prep(f"crear_san {st} {mj(r)}")
    return r


def clave_de(san):
    f = sv(f"sanes?id=eq.{san}&select=clave")
    if not f:
        raise Prep("no se leyó la clave")
    return f[0]["clave"]


def entrar(P, clave):
    st, r = P.rpc("unirse_con_clave", p_clave=clave, p_numeros=1)
    if st >= 300:
        raise Prep(f"{P.letra} no pudo entrar con la clave: {st} {mj(r)}")


def paso(persona, fn, que, **args):
    st, r = persona.rpc(fn, **args)
    if st >= 300:
        raise Prep(f"{que}: {fn} -> {st} {mj(r)}")
    return r


def ocupados(san):
    f = sv(f"miembros?san_id=eq.{san}&select=numeros,estado")
    if f is None:
        return None
    return sum(float(x["numeros"]) for x in f if x["estado"] in ("activo", "invitado"))


def san_activo(A, B, C, D, nombre):
    """San «igual» de 4 personas ya sorteado y activo. Devuelve lo necesario y la lista de (pagador, fecha, cobrador…)."""
    san = crear(A, 4, nombre)
    clave = clave_de(san)
    for P in (B, C, D):
        entrar(P, clave)
    paso(A, "sortear_reparto", "sortear", p_san=san)
    paso(A, "activar_san", "activar", p_san=san)
    personas = (A, B, C, D)
    fe = sv(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    mi = sv(f"miembros?san_id=eq.{san}&select=id,persona_id")
    if not fe or not mi:
        raise Prep("no se leyeron fechas o miembros")
    co = sv("cobros?fecha_id=in.(" + ",".join(x["id"] for x in fe) + ")&select=fecha_id,miembro_id")
    mid = {x["persona_id"]: x["id"] for x in mi if x["persona_id"]}
    cobra = {c["fecha_id"]: c["miembro_id"] for c in L(co)}
    quien = {v: k for k, v in mid.items()}
    por_id = {p.id: p for p in personas}
    combos = []
    for f in fe:
        cm = cobra.get(f["id"])
        X = por_id.get(quien.get(cm))
        if not X:
            raise Prep("una fecha sin cobrador")
        for P in personas:
            if P is not X:
                combos.append({"P": P, "f": f["id"], "cm": cm, "X": X, "pm": mid[P.id], "san": san})
    return {"san": san, "fechas": [f["id"] for f in fe], "mid": mid, "cobra": cobra, "combos": combos}


def pool_combos(A, B, C, D):
    if "pool" not in CTX:
        CTX["pool"] = []
        CTX["sanes_activos"] = []
        for i in range(2):
            try:
                s = san_activo(A, B, C, D, f"Robot activo {i + 1}")
                CTX["sanes_activos"].append(s)
                CTX["pool"] += s["combos"]
            except Prep as e:
                CTX.setdefault("prep_pool", []).append(str(e))
    return CTX["pool"]


def tomar_combo(A, B, C, D, pagador=None, no_pagador=None, no_cobra=None):
    pool = pool_combos(A, B, C, D)
    for c in pool:
        if pagador is not None and c["P"] is not pagador:
            continue
        if no_pagador is not None and c["P"] is no_pagador:
            continue
        if no_cobra is not None and c["X"] is no_cobra:
            continue
        pool.remove(c)
        return c
    raise Prep("no quedan cuotas libres en los sanes de prueba: " + "; ".join(CTX.get("prep_pool", [])[:1]))


def san_sin_app(A):
    """A organiza y 5 personas sin la app (cupo 6). La fecha 1 ya venció (cobra A); las demás son futuras."""
    if "sin_app" in CTX:
        if CTX["sin_app"] is None:
            raise Prep("el san con personas sin la app no se pudo armar")
        return CTX["sin_app"]
    CTX["sin_app"] = None
    san = None
    st, r = A.rpc("crear_san", p={
        "nombre": f"Sin app robot {pn.CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 7, "numeros_por_fecha": 1, "tope_por_persona": 1, "orden": "a_mano",
        "primer_pago": dia(-14), "mis_numeros": 1})
    if st >= 300:
        raise Prep(f"crear_san {st} {mj(r)}")
    san = r
    dias = [-14, 7, 14, 21, 28, 35, 42]
    fechas = [{"n": i + 1, "fecha": dia(d)} for i, d in enumerate(dias)]
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
    for i in range(6):
        gente.append({"nombre": f"Sin app {i + 1}", "numeros": 1, "sin_app": True, "cobros": [{"n": i + 2, "numeros": 1, "pedido": True}]})
    paso(A, "armar_san", "armar", p_san=san, p_fechas=fechas, p_gente=gente)
    paso(A, "activar_san", "activar", p_san=san)
    fe = sv(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    mi = sv(f"miembros?san_id=eq.{san}&sin_app=eq.true&select=id,nombre&order=nombre")
    if not fe or not mi or len(mi) != 6:
        raise Prep("no se leyeron las fechas o las personas sin la app")
    CTX["sin_app"] = {"san": san, "f1": fe[0]["id"], "fechas": [f["id"] for f in fe], "sin": [x["id"] for x in mi]}
    return CTX["sin_app"]


# ================================================================ 1. CARRERAS
def r_ultimo_lugar(A, B, C):
    c = Serie("último lugar: B y C entran a la vez con la clave (cupo 2)")

    def una(i):
        san = crear(A, 2, f"R1-{i}")
        clave = clave_de(san)
        res = carrera(lambda: B.rpc("unirse_con_clave", p_clave=clave, p_numeros=1),
                      lambda: C.rpc("unirse_con_clave", p_clave=clave, p_numeros=1))
        oc = ocupados(san)
        c.anotar(sum(exito(x) for x in res) == 1 and oc is not None and oc <= 2 and sin_5xx(res)
                 and all(limpio_4xx(*x) for x in res if not exito(x)),
                 f"rep {i}: estados {[x[0] for x in res]}, ocupados {oc} de 2")
    c.correr(una)
    c.cerrar()


def r_codigo_personal(A, B, C):
    c = Serie("mismo código personal: B y C lo aceptan a la vez")

    def una(i):
        san = crear(A, 3, f"R2-{i}", entran=False)
        paso(A, "invitar", "invitar", p_san=san, p_nombre="Invitada Robot", p_telefono=tel_azar(), p_numeros=1)
        st, r = A.rpc("invitaciones_del_san", p_san=san)
        if st == 404:
            raise Prep("aceptar_invitacion no está en la base")
        filas = L(r)
        if st >= 300 or len(filas) != 1:
            raise Prep(f"invitaciones_del_san {st}")
        codigo = filas[0]["codigo"]
        res = carrera(lambda: B.rpc("aceptar_invitacion", p_codigo=codigo), lambda: C.rpc("aceptar_invitacion", p_codigo=codigo))
        mm = sv(f"miembros?san_id=eq.{san}&select=id,persona_id,estado")
        dueños = [m for m in L(mm) if m["persona_id"] in (B.id, C.id)]
        c.anotar(sum(exito(x) for x in res) == 1 and len(L(mm)) == 2 and len(dueños) == 1 and sin_5xx(res)
                 and all(limpio_4xx(*x) for x in res if not exito(x)),
                 f"rep {i}: estados {[x[0] for x in res]}, filas {len(L(mm))}, dueños {len(dueños)}")
    c.correr(una)
    c.cerrar()


def r_pago_doble(A, B, C, D):
    c = Serie("enviar_pago de la misma cuota dos veces a la vez")

    def una(i):
        k = tomar_combo(A, B, C, D)
        res = carrera(lambda: k["P"].rpc("enviar_pago", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000),
                      lambda: k["P"].rpc("enviar_pago", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000))
        pg = L(sv(f"pagos?fecha_id=eq.{k['f']}&de_miembro_id=eq.{k['pm']}&select=id,monto,estado,tipo"))
        total = sum(p["monto"] for p in pg if p["estado"] in ("enviado", "confirmado"))
        c.anotar(len(pg) == 1 and total <= 1000 and any(exito(x) for x in res) and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, pagos {len(pg)}, suma {total}")
    c.correr(una)
    c.cerrar()


def aviso_revisado(persona_id, pago):
    f = L(sv(f"notificaciones?persona_id=eq.{persona_id}&tipo=eq.pago_revisado&select=datos"))
    return sum(1 for x in f if isinstance(x.get("datos"), dict) and x["datos"].get("pago_id") == pago)


def r_revisar_doble(A, B, C, D):
    c = Serie("revisar_pago: confirmar dos veces a la vez")

    def una(i):
        k = tomar_combo(A, B, C, D)
        pago = paso(k["P"], "enviar_pago", "enviar", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000)
        res = carrera(lambda: k["X"].rpc("revisar_pago", p_pago=pago, p_estado="confirmado"),
                      lambda: k["X"].rpc("revisar_pago", p_pago=pago, p_estado="confirmado"))
        pg = L(sv(f"pagos?id=eq.{pago}&select=estado,monto"))
        ec = L(sv(f"estado_cuotas?fecha_id=eq.{k['f']}&miembro_id=eq.{k['pm']}&select=confirmado,debe"))
        avisos = aviso_revisado(k["P"].id, pago)
        c.anotar(sum(exito(x) for x in res) == 1 and pg and pg[0]["estado"] == "confirmado"
                 and ec and ec[0]["confirmado"] == 1000 and avisos == 1 and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, pago {pg}, confirmado {ec}, avisos {avisos}")
    c.correr(una)
    c.cerrar()


def r_confirmar_y_rechazar(A, B, C, D):
    c = Serie("revisar_pago: confirmar y rechazar a la vez")

    def una(i):
        k = tomar_combo(A, B, C, D)
        pago = paso(k["P"], "enviar_pago", "enviar", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000)
        res = carrera(lambda: k["X"].rpc("revisar_pago", p_pago=pago, p_estado="confirmado"),
                      lambda: k["X"].rpc("revisar_pago", p_pago=pago, p_estado="rechazado"))
        pg = L(sv(f"pagos?fecha_id=eq.{k['f']}&de_miembro_id=eq.{k['pm']}&select=id,estado,monto"))
        ec = L(sv(f"estado_cuotas?fecha_id=eq.{k['f']}&miembro_id=eq.{k['pm']}&select=confirmado,debe"))
        final = pg[0]["estado"] if len(pg) == 1 else None
        coherente = bool(ec) and ((final == "confirmado" and ec[0]["confirmado"] == 1000) or (final == "rechazado" and ec[0]["confirmado"] == 0))
        c.anotar(final in ("confirmado", "rechazado") and coherente and any(exito(x) for x in res) and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, final {final}, estado_cuotas {ec}")
    c.correr(una)
    c.cerrar()


def r_sortear_doble(A, B, C):
    c = Serie("sortear_reparto dos veces a la vez")

    def una(i):
        san = crear(A, 3, f"R5-{i}")
        clave = clave_de(san)
        entrar(B, clave)
        entrar(C, clave)
        res = carrera(lambda: A.rpc("sortear_reparto", p_san=san), lambda: A.rpc("sortear_reparto", p_san=san))
        fe = L(sv(f"fechas?san_id=eq.{san}&select=id,n&order=n"))
        co = L(sv("cobros?fecha_id=in.(" + ",".join(f["id"] for f in fe) + ")&select=fecha_id,miembro_id,numeros")) if fe else []
        por_f, por_m = {}, {}
        for x in co:
            por_f[x["fecha_id"]] = por_f.get(x["fecha_id"], 0) + 1
            por_m[x["miembro_id"]] = por_m.get(x["miembro_id"], 0) + 1
        sorteos = L(sv(f"sorteos?san_id=eq.{san}&select=id"))
        c.anotar(any(exito(x) for x in res) and len(fe) == 3 and len(por_f) == 3 and all(v == 1 for v in por_f.values())
                 and len(por_m) == 3 and all(v == 1 for v in por_m.values()) and sin_5xx(res) and len(sorteos) <= 1,
                 f"rep {i}: estados {[x[0] for x in res]}, fechas {len(fe)}, cobros por fecha {sorted(por_f.values())}, sorteos {len(sorteos)}")
    c.correr(una)
    c.cerrar()


def r_activar_y_entrar(A, B, C, D):
    c = Serie("activar_san a la vez que alguien más entra con la clave")

    def una(i):
        san = crear(A, 3, f"R6-{i}")
        clave = clave_de(san)
        entrar(B, clave)
        entrar(C, clave)
        paso(A, "sortear_reparto", "sortear", p_san=san)
        res = carrera(lambda: A.rpc("activar_san", p_san=san), lambda: D.rpc("unirse_con_clave", p_clave=clave, p_numeros=1))
        mm = L(sv(f"miembros?san_id=eq.{san}&select=id,persona_id,estado,numeros,sin_app"))
        fe = L(sv(f"fechas?san_id=eq.{san}&select=id"))
        co = L(sv("cobros?fecha_id=in.(" + ",".join(f["id"] for f in fe) + ")&select=miembro_id")) if fe else []
        con_cobro = {x["miembro_id"] for x in co}
        activos = [m for m in mm if m["estado"] == "activo"]
        sin_cobros = [m for m in activos if m["id"] not in con_cobro]
        oc = sum(float(m["numeros"]) for m in mm if m["estado"] in ("activo", "invitado"))
        c.anotar(not sin_cobros and oc <= 3 and sin_5xx(res) and sum(exito(x) for x in res[:1]) <= 1,
                 f"rep {i}: estados {[x[0] for x in res]}, activos sin cobros {len(sin_cobros)}, ocupados {oc} de 3")
    c.correr(una)
    c.cerrar()


def r_cupo_y_entrar(A, B, C):
    c = Serie("cambiar_cupo hacia abajo a la vez que alguien entra")

    def una(i):
        san = crear(A, 4, f"R7-{i}")
        clave = clave_de(san)
        entrar(B, clave)
        st, r = A.rpc("cambiar_cupo", p_san=san, p_cupo=4)
        if st == 404:
            raise Prep("cambiar_cupo no está en la base")
        res = carrera(lambda: A.rpc("cambiar_cupo", p_san=san, p_cupo=2), lambda: C.rpc("unirse_con_clave", p_clave=clave, p_numeros=1))
        oc = ocupados(san)
        cu = L(sv(f"sanes?id=eq.{san}&select=cupo"))
        cupo = cu[0]["cupo"] if cu else None
        c.anotar(oc is not None and cupo is not None and oc <= cupo and cupo >= 2 and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, ocupados {oc}, cupo {cupo}")
    c.correr(una)
    c.cerrar()


def r_anotar_doble(A):
    c = Serie("anotar_pago_por dos veces a la vez")
    s = san_sin_app(A)

    def una(i):
        m = s["sin"][i]
        res = carrera(lambda: A.rpc("anotar_pago_por", p_fecha=s["f1"], p_miembro=m), lambda: A.rpc("anotar_pago_por", p_fecha=s["f1"], p_miembro=m))
        pg = L(sv(f"pagos?fecha_id=eq.{s['f1']}&de_miembro_id=eq.{m}&select=id,monto,estado"))
        c.anotar(len(pg) == 1 and pg[0]["monto"] == 1000 and sum(exito(x) for x in res) == 1 and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, pagos {len(pg)}")
    c.correr(una)
    c.cerrar()


def r_tomar_doble(A):
    c = Serie("tomar_numero: dos tomas a la vez sobre la misma salida")
    s = san_sin_app(A)
    CTX.setdefault("salidas", [])

    def una(i):
        m = s["sin"][i]
        sal = paso(A, "pedir_salida", "pedir_salida", p_san=s["san"], p_miembro=m)
        CTX["salidas"].append(sal)
        tel = tel_azar()
        res = carrera(lambda: A.rpc("tomar_numero", p_salida=sal),
                      lambda: A.rpc("tomar_numero", p_salida=sal, p_nombre=f"Relevo {i}", p_telefono=tel))
        fila = L(sv(f"salidas?id=eq.{sal}&select=estado,toma_miembro_id"))
        nuevos = L(sv(f"miembros?san_id=eq.{s['san']}&nombre=eq.Relevo%20{i}&select=id"))
        c.anotar(sum(exito(x) for x in res) == 1 and fila and fila[0]["toma_miembro_id"] and fila[0]["estado"] != "buscando"
                 and len(nuevos) <= 1 and sin_5xx(res),
                 f"rep {i}: estados {[x[0] for x in res]}, salida {fila}, relevos {len(nuevos)}")
    c.correr(una)
    c.cerrar()


def robot_carreras(A, B, C, D):
    t0 = time.time()
    print("--- robot de carreras", flush=True)
    pool_combos(A, B, C, D)
    for f in (lambda: r_ultimo_lugar(A, B, C), lambda: r_codigo_personal(A, B, C), lambda: r_pago_doble(A, B, C, D),
              lambda: r_revisar_doble(A, B, C, D), lambda: r_confirmar_y_rechazar(A, B, C, D), lambda: r_sortear_doble(A, B, C),
              lambda: r_activar_y_entrar(A, B, C, D), lambda: r_cupo_y_entrar(A, B, C), lambda: r_anotar_doble(A), lambda: r_tomar_doble(A)):
        try:
            f()
        except Prep as e:
            pn.salto("carreras", f"no se pudo armar: {e}")
        except Exception as e:  # noqa: BLE001
            pn.fallo("carreras", f"{type(e).__name__} {e}")
    print(f"--- carreras: {time.time() - t0:.0f} s", flush=True)


# ================================================================ 2. ABUSO
def foto(sanes_fechas):
    """Estado de los sanes que el abuso no debe mover (sanes, miembros, pagos), con la llave de servicio."""
    out = []
    for san, fechas in sanes_fechas:
        out.append(json.dumps([sv(f"sanes?id=eq.{san}&select=*"), sv(f"miembros?san_id=eq.{san}&select=*&order=id"),
                               sv(f"pagos?fecha_id=in.({','.join(fechas)})&select=*&order=id") if fechas else []], sort_keys=True))
    return out


def debe_fallar(que, persona, fn, lectura=False, **args):
    """Una llamada que NO debe funcionar: 4xx limpio (o, si es una lectura, sin datos)."""
    st, r = persona.rpc(fn, **args)
    det = f"{fn} -> {st} {pn.limpio(mj(r))}"
    if lectura and 200 <= st < 300:
        return vacio(r), det
    return limpio_4xx(st, r), det


def lote(nombre, casos):
    """casos: [(descripción, (ok, detalle))]; un solo chk con los que fallaron."""
    malos = []
    for d, res in casos:
        bien, det = res if isinstance(res, tuple) else (res, "")
        if not bien:
            malos.append(f"{d}: {det}")
    pn.chk(f"abuso. {nombre} ({len(casos)} casos)", not malos, "; ".join(malos[:3]))


def tabla_ajena(persona_id, filas):
    """Filas que NO son de esa persona."""
    return [x for x in filas if not (isinstance(x, dict) and x.get("persona_id") == persona_id)]


def politica_capturas(B, C, E, k, ruta):
    """capturas_ver con el listado de storage: la ve quien la subió y quien recibe el pago, nadie más."""
    # la lectura del contenido falla hasta con la llave de servicio (NoSuchKey): no es la política. Se prueba la política
    # (capturas_ver) con el listado, que pasa por las mismas reglas de storage.objects.
    def ver(persona):
        st3, r3 = pn.http("POST", "/storage/v1/object/list/capturas", {"prefix": str(B.id), "limit": 10}, llave=pn.ANON, jwt=persona.jwt)
        return [x for x in L(r3) if x.get("name") == ruta.split("/")[1]] if st3 < 300 else None
    quien_recibe = k["X"] if k else None
    vistas = {"B (quien la subió)": ver(B), "E (de afuera)": ver(E), "C (miembro ajeno al pago)": ver(C)}
    if quien_recibe:
        vistas["quien recibe el pago"] = ver(quien_recibe)
    esperado = {"B (quien la subió)": 1, "E (de afuera)": 0, "C (miembro ajeno al pago)": 0, "quien recibe el pago": 1}
    if quien_recibe is C:
        esperado["C (miembro ajeno al pago)"] = 1
    pn.chk("abuso. la política de capturas: la ve quien la subió y quien recibe el pago, nadie más",
           all(v is not None and len(v) == esperado[n] for n, v in vistas.items()),
           str({n: (None if v is None else len(v)) for n, v in vistas.items()}))


def robot_abuso(A, B, C, D, E):  # noqa: C901
    t0 = time.time()
    print("--- robot de abuso", flush=True)
    try:
        pool_combos(A, B, C, D)
        X = CTX["sanes_activos"][0] if CTX.get("sanes_activos") else None
    except Prep:
        X = None
    try:
        S = san_sin_app(A)
    except Prep as e:
        S = None
        pn.salto("abuso. san con personas sin la app", str(e))
    if X is None:
        pn.salto("abuso", "no hay un san activo de prueba")
        return
    san, f, f2 = X["san"], X["fechas"][0], X["fechas"][1]
    cm = X["cobra"][f]
    mB = X["mid"][B.id]
    mA = X["mid"][A.id]
    # una cuota enviada por B con captura propia (para probar quién la ve)
    ruta = f"{B.id}/robot-{pn.CORRIDA}.jpg"
    png = base64.b64decode("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=")
    subida = None
    try:
        # igual que la app (supabase-js): multipart con cacheControl y el archivo
        borde = "----robot" + secrets.token_hex(8)
        cuerpo = (f"--{borde}\r\nContent-Disposition: form-data; name=\"cacheControl\"\r\n\r\n3600\r\n"
                  f"--{borde}\r\nContent-Disposition: form-data; name=\"\"; filename=\"c.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n").encode() \
            + png + f"\r\n--{borde}--\r\n".encode()
        req = urllib.request.Request(pn.URL + "/storage/v1/object/capturas/" + ruta, data=cuerpo, method="POST",
                                     headers={"apikey": pn.ANON, "Authorization": "Bearer " + B.jwt, "Content-Type": "multipart/form-data; boundary=" + borde})
        with urllib.request.urlopen(req, timeout=40) as r:
            subida = r.status
            CTX["subida_cuerpo"] = pn.limpio(r.read().decode(errors="replace"))[:100]
    except urllib.error.HTTPError as e:
        subida = e.code
        CTX["subida_error"] = pn.limpio(e.read().decode(errors="replace"))[:120]
    except Exception:  # noqa: BLE001
        subida = 0
    global llamadas
    with _cerrojo:
        llamadas += 1
    pago = None
    if subida and subida < 300:
        capturas_subidas.append(ruta)
    k = None
    try:
        k = tomar_combo(A, B, C, D, pagador=B)
        pago = paso(B, "enviar_pago", "enviar con captura", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000,
                    **({"p_captura_path": ruta} if subida and subida < 300 else {}))
    except Prep as e:
        pn.salto("abuso. pago con captura", str(e))
    fecha_p = k["f"] if k else f
    cm_p = k["cm"] if k else cm
    tel = tel_azar()
    sin = S["sin"][0] if S else CERO
    sal = (CTX.get("salidas") or [CERO])[-1]
    f_sin = S["f1"] if S else CERO
    san_sin = S["san"] if S else CERO
    try:
        fs = L(sv(f"salidas?id=eq.{sal}&select=estado,toma_miembro_id"))
        tm = L(sv(f"miembros?id=eq.{fs[0]['toma_miembro_id']}&select=persona_id,estado")) if fs and fs[0]["toma_miembro_id"] else []
        ct = L(sv(f"miembros_contacto?miembro_id=eq.{fs[0]['toma_miembro_id']}&select=telefono")) if tm else []
        print(f"      (diagnóstico de la salida: estado {fs[0]['estado'] if fs else None}, quien toma tiene cuenta {bool(tm and tm[0]['persona_id'])}, "
              f"es E {bool(tm and tm[0]['persona_id'] == E.id)}, su teléfono es el de E {bool(ct and ct[0]['telefono'] == E.telefono)})", flush=True)
    except Exception as e:  # noqa: BLE001
        print(f"      (sin diagnóstico: {type(e).__name__})", flush=True)
    antes = foto([(san, X["fechas"])] + ([(san_sin, S["fechas"])] if S else []))

    # --- la persona de afuera (E) contra el san de A: todo falla
    escritura = [
        ("revisar_pago confirma", "revisar_pago", dict(p_pago=pago or CERO, p_estado="confirmado")),
        ("revisar_pago rechaza", "revisar_pago", dict(p_pago=pago or CERO, p_estado="rechazado")),
        ("anotar_pago_por", "anotar_pago_por", dict(p_fecha=f_sin, p_miembro=sin)),
        ("cambiar_cupo", "cambiar_cupo", dict(p_san=san, p_cupo=9)),
        ("invitar", "invitar", dict(p_san=san, p_nombre="Intruso", p_telefono=tel, p_numeros=1)),
        ("retirar_invitacion", "retirar_invitacion", dict(p_san=san, p_miembro=mB)),
        ("responder_invitacion", "responder_invitacion", dict(p_miembro=mB, p_acepta=True)),
        ("rechazar_invitacion", "rechazar_invitacion", dict(p_codigo="ZZZZZZZZZZZZZZZZ")),
        ("sortear_reparto", "sortear_reparto", dict(p_san=san)),
        ("activar_san", "activar_san", dict(p_san=san)),
        ("llevar_sin_app", "llevar_sin_app", dict(p_miembro=sin, p_si=False)),
        ("invitar_a_la_app", "invitar_a_la_app", dict(p_miembro=sin)),
        ("cuadre_san", "cuadre_san", dict(p_san=san)),
        ("mi_cuadre", "mi_cuadre", dict(p_san=san)),
        ("cuenta_para_pagar", "cuenta_para_pagar", dict(p_fecha=f, p_para_miembro=cm)),
        ("cuenta_para_devolver", "cuenta_para_devolver", dict(p_salida=sal)),
        ("invitaciones_del_san", "invitaciones_del_san", dict(p_san=san)),
        ("cambiar_entran_solos", "cambiar_entran_solos", dict(p_san=san, p_si=True)),
        ("pedir_salida", "pedir_salida", dict(p_san=san)),
        ("pedir_salida por otra persona", "pedir_salida", dict(p_san=san, p_miembro=mB)),
        ("tomar_numero", "tomar_numero", dict(p_salida=sal)),
        ("cubrir_cuota", "cubrir_cuota", dict(p_fecha=f, p_miembro=mB)),
        ("enviar_pago", "enviar_pago", dict(p_fecha=f, p_para_miembro=cm, p_monto=1000)),
        ("cuenta_de_salida", "cuenta_de_salida", dict(p_salida=sal)),
        ("pagar_devolucion", "pagar_devolucion", dict(p_salida=sal, p_monto=1000)),
        ("responder_salida", "responder_salida", dict(p_salida=sal, p_acepta=True)),
        ("cancelar_salida", "cancelar_salida", dict(p_salida=sal)),
        ("registrar_traspaso", "registrar_traspaso", dict(p_fecha=f, p_para_miembro=cm, p_monto=100)),
        ("cambiar_ganancia", "cambiar_ganancia", dict(p_san=san, p_pct=5)),
        ("asignar_numeros", "asignar_numeros", dict(p_miembro=mB, p_numeros=2)),
        ("cambiar_fecha", "cambiar_fecha", dict(p_fecha=f2, p_nueva=dia(300))),
        ("poner_telefono", "poner_telefono", dict(p_miembro=mB, p_telefono=tel)),
    ]
    lote("E (de afuera) no puede usar ninguna función de escritura de un san ajeno",
         [(n, debe_fallar(n, E, fn, **a)) for n, fn, a in escritura])
    lecturas = [
        ("ver_salidas", "ver_salidas", dict(p_san=san)),
        ("ver_sorteo", "ver_sorteo", dict(p_san=san)),
        ("mis_pagos_de_fecha", "mis_pagos_de_fecha", dict(p_fecha=f)),
        ("lo_que_te_llega", "lo_que_te_llega", dict(p_fecha=f, p_miembro=cm)),
        ("mi_miembro", "mi_miembro", dict(p_san=san)),
    ]
    lote("E no lee nada de un san ajeno con las funciones de lectura",
         [(n, debe_fallar(n, E, fn, lectura=True, **a)) for n, fn, a in lecturas])

    # --- B (miembro, no organiza) contra lo que solo hace quien organiza
    solo_org = [
        ("cambiar_cupo", "cambiar_cupo", dict(p_san=san, p_cupo=9)),
        ("invitar", "invitar", dict(p_san=san, p_nombre="Intruso", p_telefono=tel, p_numeros=1)),
        ("retirar_invitacion", "retirar_invitacion", dict(p_san=san, p_miembro=X["mid"][C.id])),
        ("sortear_reparto", "sortear_reparto", dict(p_san=san)),
        ("activar_san", "activar_san", dict(p_san=san)),
        ("llevar_sin_app", "llevar_sin_app", dict(p_miembro=sin, p_si=False)),
        ("invitar_a_la_app", "invitar_a_la_app", dict(p_miembro=sin)),
        ("anotar_pago_por", "anotar_pago_por", dict(p_fecha=f_sin, p_miembro=sin)),
        ("cambiar_entran_solos", "cambiar_entran_solos", dict(p_san=san, p_si=True)),
        ("cuadre_san", "cuadre_san", dict(p_san=san)),
        ("invitaciones_del_san", "invitaciones_del_san", dict(p_san=san)),
        ("tomar_numero", "tomar_numero", dict(p_salida=sal)),
        ("cubrir_cuota", "cubrir_cuota", dict(p_fecha=f, p_miembro=X["mid"][C.id])),
        ("cambiar_ganancia", "cambiar_ganancia", dict(p_san=san, p_pct=5)),
        ("asignar_numeros", "asignar_numeros", dict(p_miembro=X["mid"][C.id], p_numeros=2)),
        ("cambiar_fecha", "cambiar_fecha", dict(p_fecha=f2, p_nueva=dia(300))),
        ("registrar_traspaso", "registrar_traspaso", dict(p_fecha=f, p_para_miembro=cm, p_monto=100)),
        ("pagar_devolucion", "pagar_devolucion", dict(p_salida=sal, p_monto=1000)),
        ("revisar el pago que él mismo envió", "revisar_pago", dict(p_pago=pago or CERO, p_estado="confirmado")),
        ("pedir salida por otra persona", "pedir_salida", dict(p_san=san, p_miembro=X["mid"][C.id])),
    ]
    lote("B (miembro, no organiza) no puede lo que solo hace quien organiza",
         [(n, debe_fallar(n, B, fn, **a)) for n, fn, a in solo_org])

    # --- sin sesión (anon): ni las funciones ni ver_invitacion con datos privados
    casos = []
    for fn, a in (("enviar_pago", dict(p_fecha=f, p_para_miembro=cm, p_monto=1000)), ("revisar_pago", dict(p_pago=CERO, p_estado="confirmado")),
                  ("mis_avisos", dict()), ("cuadre_san", dict(p_san=san))):
        st, r = pn.http("POST", "/rest/v1/rpc/" + fn, a, llave=pn.ANON)
        casos.append((f"anon {fn}", (400 <= st < 500, f"{st}")))
    lote("sin sesión las funciones no corren", casos)
    clave = (L(sv(f"sanes?id=eq.{san}&select=clave")) or [{}])[0].get("clave")
    st, r = pn.http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": clave}, llave=pn.ANON)
    t = json.dumps(r, ensure_ascii=False)
    ids = [p.id for p in (A, B, C, D, E)]
    pn.chk("abuso. ver_invitacion sin sesión no trae teléfonos, correos ni ids de personas",
           st < 500 and "@" not in t and not re.search(r"\+?\d[\d ()\-]{9,}", t.replace("-", "")) and not any(i in t for i in ids)
           and not re.search(r"telefono|correo|email|persona_id", t, re.I), f"{st} {pn.limpio(t)[:80]}")

    # --- lecturas REST con el token de E y sin sesión
    tablas = ("sanes", "miembros", "miembros_contacto", "miembros_invitacion", "pagos", "cobros", "fechas", "notificaciones",
              "personas_privado", "cuentas_cobro", "salidas", "cubiertas")
    casos = []
    for t_ in tablas:
        st, r = E.get(f"{t_}?select=*&limit=20")
        casos.append((f"E {t_}", (st >= 400 or not tabla_ajena(E.id, L(r)) and st < 500, f"{st} {len(tabla_ajena(E.id, L(r)))} filas ajenas")))
    lote("E no lee filas ajenas de ninguna tabla por REST", casos)
    casos = []
    for t_ in tablas:
        st, r = pn.http("GET", f"/rest/v1/{t_}?select=*&limit=5", llave=pn.ANON)
        casos.append((f"anon {t_}", (st in (401, 403) or (st == 200 and L(r) == []), f"{st} {len(L(r))} filas")))
    lote("sin sesión ninguna tabla se lee por REST", casos)

    # --- escrituras REST con el token de B (miembro): todas rechazadas y nada cambia
    def rest(metodo, ruta, cuerpo=None):
        return pn.http(metodo, "/rest/v1/" + ruta, cuerpo, llave=pn.ANON, jwt=B.jwt, extra={"Prefer": "return=representation"})

    escr = [
        ("insertar un san", "POST", "sanes", {"nombre": "x", "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1, "cupo": 2,
                                            "primer_pago": dia(1), "clave": "ROBOTCLAVE1", "organizadora_id": B.id}),
        ("cambiar el cupo del san", "PATCH", f"sanes?id=eq.{san}", {"cupo": 99}),
        ("confirmar un pago a mano", "PATCH", f"pagos?id=eq.{pago or CERO}", {"estado": "confirmado"}),
        ("borrar un pago", "DELETE", f"pagos?id=eq.{pago or CERO}", None),
        ("borrar a la organizadora", "DELETE", f"miembros?id=eq.{mA}", None),
        ("subirse los números", "PATCH", f"miembros?id=eq.{mB}", {"numeros": 99}),
        ("cambiarse de fecha de cobro", "PATCH", f"cobros?fecha_id=eq.{f}", {"miembro_id": mB}),
        ("mover una fecha", "PATCH", f"fechas?id=eq.{f}", {"fecha": dia(400)}),
        ("insertar un pago inventado", "POST", "pagos", {"fecha_id": f, "de_miembro_id": mB, "para_miembro_id": cm, "tipo": "cuota", "monto": 1, "estado": "confirmado"}),
        ("crearle un aviso a la organizadora", "POST", "notificaciones", {"persona_id": A.id, "tipo": "x", "texto": "x"}),
        ("marcar leídos los avisos de la organizadora", "PATCH", f"notificaciones?persona_id=eq.{A.id}", {"leida": True}),
        ("cambiar el teléfono de la organizadora", "PATCH", f"personas_privado?persona_id=eq.{A.id}", {"telefono": "+18095550000"}),
    ]
    casos = []
    for d, mt, rt_, cu in escr:
        st, r = rest(mt, rt_, cu)
        casos.append((d, (st >= 400 and st < 500 or (st < 300 and vacio(r)), f"{st} {pn.limpio(mj(r))[:60]}")))
    lote("B no escribe directo en las tablas por REST", casos)
    despues = foto([(san, X["fechas"])] + ([(san_sin, S["fechas"])] if S else []))
    # ni E ni B movieron nada (la foto del pago enviado por B se tomó con él ya enviado)
    pn.chk("abuso. tras todos los ataques el estado del san no cambió (sanes, miembros, pagos)", antes == despues,
           "cambió: " + ", ".join(str(i) for i, (a, b) in enumerate(zip(antes, despues)) if a != b))

    # --- avisos: B no ve los de A y su marcar_leidas no toca los de A
    sin_leer = L(sv(f"notificaciones?persona_id=eq.{A.id}&leida=eq.false&select=id"))
    st, ra = A.rpc("mis_avisos", p_limite=200)
    st2, rb = B.rpc("mis_avisos", p_limite=200)
    ids_a = {x["id"] for x in L(ra)}
    pn.chk("abuso. B no ve los avisos de A en mis_avisos", st < 300 and st2 < 300 and not (ids_a & {x["id"] for x in L(rb)}), f"{st} {st2}")
    if sin_leer:
        B.rpc("marcar_leidas")
        despues_a = L(sv(f"notificaciones?persona_id=eq.{A.id}&leida=eq.false&select=id"))
        pn.chk("abuso. marcar_leidas de B no toca los avisos de A", len(despues_a) == len(sin_leer), f"{len(sin_leer)} -> {len(despues_a)}")
    else:
        pn.salto("abuso. marcar_leidas de B no toca los de A", "A no tenía avisos sin leer")

    # --- capturas: E no las lee ni las firma (solo vale si el dueño sí puede leerla: si no, la prueba no dice nada)
    if subida and subida < 300:
        st, r = pn.http("GET", "/storage/v1/object/info/authenticated/capturas/" + ruta, llave=pn.ANON, jwt=B.jwt)
        politica_capturas(B, C, E, k, ruta)
        if st >= 300:
            sondeo = []
            for etiqueta, mt, rt, cu, quien in (
                    ("lista con servicio", "POST", "/storage/v1/object/list/capturas", {"prefix": str(B.id), "limit": 10}, None),
                    ("sign B", "POST", "/storage/v1/object/sign/capturas/" + ruta, {"expiresIn": 60}, B.jwt),
                    ("info B", "GET", "/storage/v1/object/info/authenticated/capturas/" + ruta, None, B.jwt),
                    ("GET B sin /authenticated", "GET", "/storage/v1/object/capturas/" + ruta, None, B.jwt)):
                st2, r2 = pn.http(mt, rt, cu, llave=pn.ANON if quien else pn.SERVICIO, jwt=quien)
                sondeo.append(f"{etiqueta}: {st2} {pn.limpio(json.dumps(r2, ensure_ascii=False))[:90]}" + (f" tamaño {[x.get('metadata', {}).get('size') for x in L(r2)]}" if etiqueta.startswith("lista") else ""))
            print("      (sondeo de storage) " + " | ".join(sondeo), flush=True)
            pn.salto("abuso. leer el contenido de la captura", f"el almacén no devuelve ni al dueño ni a la llave de servicio ({st} {pn.limpio(mj(r))})")
        else:
            casos = []
            rutas = (("GET", "/storage/v1/object/info/authenticated/capturas/" + ruta, None), ("POST", "/storage/v1/object/sign/capturas/" + ruta, {"expiresIn": 60}),
                     ("GET", "/storage/v1/object/public/capturas/" + ruta, None))
            for mt, rt, cu in rutas:
                st, r = pn.http(mt, rt, cu, llave=pn.ANON, jwt=E.jwt)
                casos.append((f"E {mt} {rt.split('/')[4]}", (400 <= st < 500, f"{st}")))
            lote("E no lee ni firma la captura del pago de B", casos)
            st, r = E.rpc("enviar_pago", p_fecha=fecha_p, p_para_miembro=cm_p, p_monto=1000, p_captura_path=ruta)
            pn.chk("abuso. E no usa la captura de B en un pago", 400 <= st < 500, f"{st} {pn.limpio(mj(r))}")
    else:
        pn.salto("abuso. capturas", f"no se pudo subir la captura de prueba (estado {subida}: {CTX.get('subida_error', '')})")

    # --- valores raros en los parámetros
    valores_raros(A, B, E, X, S, pago)
    if S:
        relevo_ajeno(A, B, E, S)
    print(f"--- abuso: {time.time() - t0:.0f} s", flush=True)


def relevo_ajeno(A, B, E, S):
    """Una salida que espera a una persona nueva (todavía sin cuenta): nadie más puede responder por ella."""
    m = S["sin"][5]
    try:
        paso(A, "anotar_pago_por", "anotar f1 de la persona de la salida", p_fecha=S["f1"], p_miembro=m)
        sal = paso(A, "pedir_salida", "pedir salida", p_san=S["san"], p_miembro=m)
        paso(A, "tomar_numero", "proponer un relevo", p_salida=sal, p_nombre="Relevo ajeno", p_telefono=tel_azar())
    except Prep as e:
        pn.salto("abuso. responder_salida de un relevo ajeno", str(e))
        return
    est = (L(sv(f"salidas?id=eq.{sal}&select=estado")) or [{}])[0].get("estado")
    try:
        toma = L(sv(f"salidas?id=eq.{sal}&select=toma_miembro_id"))[0]["toma_miembro_id"]
        ct = L(sv(f"miembros_contacto?miembro_id=eq.{toma}&select=telefono"))
        st_, mt = E.rpc("mi_telefono")
        print(f"      (diagnóstico del relevo: contacto {len(ct)} fila(s), teléfono nulo {bool(ct) and ct[0]['telefono'] is None}, "
              f"mi_telefono de E {st_} nulo {mt is None}, iguales {bool(ct) and ct[0]['telefono'] == mt}, largo {len(ct[0]['telefono']) if ct and ct[0]['telefono'] else 0})", flush=True)
    except Exception as e:  # noqa: BLE001
        print(f"      (sin diagnóstico del relevo: {type(e).__name__})", flush=True)
    casos = [(P.letra, debe_fallar("responder_salida", P, "responder_salida", p_salida=sal, p_acepta=True)) for P in (B, E)]
    casos.append(("E rechaza", debe_fallar("responder_salida", E, "responder_salida", p_salida=sal, p_acepta=False)))
    lote(f"nadie más responde por un relevo que espera su respuesta (salida «{est}»)", casos)
    tm = L(sv(f"miembros?san_id=eq.{S['san']}&nombre=eq.Relevo%20ajeno&select=persona_id,estado"))
    pn.chk("abuso. el relevo sigue sin dueño y la salida esperando", len(tm) == 1 and tm[0]["persona_id"] is None, str(tm))


RAROS_NUM = [-1, 0, 1.5, 10 ** 12, "NaN", "abc"]
TEXTOS_OK = ["😀😀 San", "<script>alert(1)</script>", "O'Brien \"x\" \\", "'; drop table sanes;--"]


def hay_5xx_en(res):
    return [x for x in res if x[0] == 0 or x[0] >= 500]


def valores_raros(A, B, E, X, S, pago):
    san, f = X["san"], X["fechas"][0]
    cm, mB = X["cobra"][f], X["mid"][B.id]
    base = {"nombre": f"Raro {pn.CORRIDA}", "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": 4,
            "primer_pago": dia(30), "mis_numeros": 1}

    # crear_san: nombres
    casos = []
    for nom in TEXTOS_OK:
        st, r = A.rpc("crear_san", p=dict(base, nombre=nom))
        if 200 <= st < 300:
            g = L(sv(f"sanes?id=eq.{r}&select=nombre"))
            casos.append((f"nombre {nom[:12]!r}", (bool(g) and g[0]["nombre"] == nom.strip(), "se guardó distinto")))
        else:
            casos.append((f"nombre {nom[:12]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for nom in ("", "   ", None, "x" * 10000):
        st, r = A.rpc("crear_san", p=dict(base, nombre=nom))
        casos.append((f"nombre inválido {str(nom)[:6]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("crear_san: textos raros en el nombre (se guardan idénticos o se rechazan)", casos)
    # crear_san: números y demás campos
    casos = []
    variantes = ([("cuota", v) for v in RAROS_NUM + [None]] + [("cupo", v) for v in RAROS_NUM + [None, 1, 1001]]
                 + [("mis_numeros", v) for v in (-1, 0, 0.3, 10 ** 12, "NaN")] + [("dias", v) for v in ([], [0], [8], "x", None)]
                 + [("primer_pago", v) for v in ("2026-02-30", "hoy", None)] + [("modalidad", "zzz"), ("frecuencia", "zzz")])
    for campo, v in variantes:
        st, r = A.rpc("crear_san", p=dict(base, **{campo: v}))
        casos.append((f"{campo}={str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for v in (None, [], "x", 5):
        st, r = A.rpc("crear_san", p=v)
        casos.append((f"p={v!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("crear_san: números, fechas y formas raras se rechazan sin 5xx", casos)

    # un san de A en formación para armar / invitar / cupo / entrar
    try:
        libre = crear(A, 100, "Raro libre")
        a_mano = A.rpc("crear_san", p=dict(base, nombre=f"Raro mano {pn.CORRIDA}", modalidad="por_numeros", numeros_por_fecha=1,
                                          tope_por_persona=1, orden="a_mano", primer_pago=dia(7)))[1]
    except Prep as e:
        pn.salto("abuso. valores raros", f"no se pudo armar el san de pruebas: {e}")
        return
    fechas = [{"n": i + 1, "fecha": dia(7 * (i + 1))} for i in range(4)]
    gente_ok = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}] + [
        {"nombre": f"P{i}", "numeros": 1, "sin_app": True, "cobros": [{"n": i + 1, "numeros": 1, "pedido": True}]} for i in range(1, 4)]
    casos = []
    for d, ff, gg in (("fechas null", None, gente_ok), ("fechas texto", "x", gente_ok), ("fechas vacías", [], gente_ok),
                      ("fecha mala", [{"n": 1, "fecha": "x"}] + fechas[1:], gente_ok), ("n texto", [{"n": "a", "fecha": dia(1)}] + fechas[1:], gente_ok),
                      ("gente null", fechas, None), ("gente texto", fechas, "x")):
        st, r = A.rpc("armar_san", p_san=a_mano, p_fechas=ff, p_gente=gg)
        casos.append((d, (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for d, cambio in (("nombre de 10 mil letras", {"nombre": "x" * 10000}), ("números -1", {"numeros": -1}), ("números 0", {"numeros": 0}),
                      ("números 1e12", {"numeros": 10 ** 12}), ("números NaN", {"numeros": "NaN"}), ("números texto", {"numeros": "abc"}),
                      ("números null", {"numeros": None}), ("cobro en fecha 1e12", {"cobros": [{"n": 10 ** 12, "numeros": 1, "pedido": True}]}),
                      ("cobro con NaN", {"cobros": [{"n": 2, "numeros": "NaN", "pedido": True}]})):
        gg = [gente_ok[0], dict(gente_ok[1], **cambio)] + gente_ok[2:]
        st, r = A.rpc("armar_san", p_san=a_mano, p_fechas=fechas, p_gente=gg)
        casos.append((d, (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("armar_san: fechas y gente raras se rechazan sin 5xx", casos)
    g = L(sv(f"fechas?san_id=eq.{a_mano}&select=id"))
    pn.chk("abuso. armar_san con datos raros no dejó nada guardado", g == [], f"{len(g)} fechas")

    # invitar
    casos = []
    for nom in TEXTOS_OK:
        st, r = A.rpc("invitar", p_san=libre, p_nombre=nom, p_telefono=tel_azar(), p_numeros=1)
        if 200 <= st < 300:
            g = L(sv(f"miembros?id=eq.{r}&select=nombre"))
            casos.append((f"nombre {nom[:12]!r}", (bool(g) and g[0]["nombre"] == nom.strip(), "se guardó distinto")))
        else:
            casos.append((f"nombre {nom[:12]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for nom in ("", None, "x" * 10000):
        st, r = A.rpc("invitar", p_san=libre, p_nombre=nom, p_telefono=tel_azar(), p_numeros=1)
        casos.append((f"nombre inválido {str(nom)[:6]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for t in ("abc", "123", "+", "+" + "1" * 40, "'; drop table x;--", "<script>", "😀", "9" * 10000, None):
        st, r = A.rpc("invitar", p_san=libre, p_nombre="Prueba", p_telefono=t, p_numeros=1)
        if t is None:
            # DB41: el teléfono es opcional; sin él se crea la invitación (y se retira para no dejar basura)
            creada = 200 <= st < 300 and isinstance(r, str)
            casos.append(("teléfono None: se acepta", (creada, f"{st} {pn.limpio(mj(r))}")))
            if creada:
                st2, r2 = A.rpc("retirar_invitacion", p_san=libre, p_miembro=r)
                casos.append(("teléfono None: la invitación se retira", (st2 < 300 and L(sv(f"miembros?id=eq.{r}&select=id")) == [], f"{st2}")))
            continue
        casos.append((f"teléfono {str(t)[:8]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for v in RAROS_NUM:
        st, r = A.rpc("invitar", p_san=libre, p_nombre="Prueba", p_telefono=tel_azar(), p_numeros=v)
        casos.append((f"números {str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    st, r = A.rpc("invitar", p_san=libre, p_nombre="Prueba", p_telefono=tel_azar(), p_numeros=None)
    casos.append(("números null (sin 5xx)", (st < 500 and st != 0, f"{st}")))
    lote("invitar: nombre, teléfono y números raros", casos)

    # unirse_con_clave (E, de afuera, en un san que sí deja entrar solos)
    clave = (L(sv(f"sanes?id=eq.{libre}&select=clave")) or [{}])[0].get("clave")
    casos = []
    for cl in ("", "x" * 10000, "😀", "<script>", "'; drop table x;--", None, "ZZZZZZ"):
        st, r = E.rpc("unirse_con_clave", p_clave=cl, p_numeros=1)
        casos.append((f"clave {str(cl)[:8]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for v in RAROS_NUM:
        st, r = E.rpc("unirse_con_clave", p_clave=clave, p_numeros=v)
        casos.append((f"números {str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("unirse_con_clave: claves y números raros no dejan entrar a nadie", casos)
    dentro = L(sv(f"miembros?san_id=eq.{libre}&persona_id=eq.{E.id}&select=id"))
    pn.chk("abuso. con valores raros E no quedó dentro del san", dentro == [], f"{len(dentro)} filas")

    # cambiar_cupo
    casos = []
    for v in RAROS_NUM + ["Infinity", "-Infinity", None, 1001, 1]:
        st, r = A.rpc("cambiar_cupo", p_san=libre, p_cupo=v)
        casos.append((f"cupo {str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("cambiar_cupo: cupos raros se rechazan", casos)
    cu = L(sv(f"sanes?id=eq.{libre}&select=cupo"))
    pn.chk("abuso. el cupo del san no cambió con los valores raros", cu and cu[0]["cupo"] == 100, str(cu))

    # enviar_pago: montos, capturas e ids raros (con una cuota que sigue sin pagar)
    casos = []
    k = None
    for c_ in CTX.get("pool", []):
        if c_["P"] is B:
            k = c_
            break
    if k:
        for v in RAROS_NUM + [None, 2 ** 31, 10 ** 30, 999999]:
            st, r = B.rpc("enviar_pago", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=v)
            casos.append((f"monto {str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
        for cap in ("x" * 10000, "../../etc/passwd", f"{A.id}/robot.png", "😀", "<script>", "'; drop table x;--"):
            st, r = B.rpc("enviar_pago", p_fecha=k["f"], p_para_miembro=k["cm"], p_monto=1000, p_captura_path=cap)
            casos.append((f"captura {cap[:8]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
        for fe, pm in (("abc", k["cm"]), (CERO, k["cm"]), (None, k["cm"]), (k["f"], "abc"), (k["f"], CERO), (k["f"], None), (k["cm"], k["f"])):
            st, r = B.rpc("enviar_pago", p_fecha=fe, p_para_miembro=pm, p_monto=1000)
            casos.append((f"ids {str(fe)[:6]}/{str(pm)[:6]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
        lote("enviar_pago: montos, capturas e ids raros se rechazan", casos)
        pg = L(sv(f"pagos?fecha_id=eq.{k['f']}&de_miembro_id=eq.{k['pm']}&select=id"))
        pn.chk("abuso. enviar_pago con valores raros no dejó ningún pago", pg == [], f"{len(pg)} pagos")
    else:
        pn.salto("abuso. enviar_pago con valores raros", "no quedó una cuota libre de B")

    # cubrir_cuota (ids raros y una fecha que todavía no llega)
    casos = []
    for fe, mi in (("abc", mB), (CERO, mB), (None, mB), (f, "abc"), (f, CERO), (f, None), (mB, f), (f, mB)):
        st, r = A.rpc("cubrir_cuota", p_fecha=fe, p_miembro=mi)
        casos.append((f"ids {str(fe)[:6]}/{str(mi)[:6]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("cubrir_cuota: ids raros y fecha futura se rechazan", casos)

    # pagar_devolucion con una salida de verdad (la que quedó «por devolver» en las carreras)
    sal = (CTX.get("salidas") or [None])[-1]
    casos = []
    for v in RAROS_NUM + [None, 999999999]:
        st, r = A.rpc("pagar_devolucion", p_salida=sal or CERO, p_monto=v)
        casos.append((f"monto {str(v)[:8]}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    for cap in ("x" * 10000, f"{B.id}/robot.png", "😀"):
        st, r = A.rpc("pagar_devolucion", p_salida=sal or CERO, p_monto=1000, p_captura_path=cap)
        casos.append((f"captura {cap[:8]!r}", (limpio_4xx(st, r), f"{st} {pn.limpio(mj(r))}")))
    lote("pagar_devolucion: montos y capturas raros se rechazan" + ("" if sal else " (con una salida inexistente)"), casos)



# ================================================================ 2b. ABUSO DE LA FASE «GENTE DE VERDAD» (DB19)
def robot_abuso_db19(A, B, E):
    """Una ajena (E) y un miembro que no organiza (B) contra las funciones nuevas, y valores raros contra todas."""
    print("--- robot de abuso (DB19)", flush=True)
    st, _ = E.rpc("borrar_san", p_san=CERO)
    if st == 404:
        pn.salto("abuso DB19", "las funciones de DB19 todavía no están en la base de producción")
        return
    try:
        san = crear(A, 3, "AbusoDB19")
        entrar(B, clave_de(san))
    except Prep as e:
        pn.salto("abuso DB19", str(e))
        return
    mA = L(sv(f"miembros?san_id=eq.{san}&persona_id=eq.{A.id}&select=id"))[0]["id"]
    mB = L(sv(f"miembros?san_id=eq.{san}&persona_id=eq.{B.id}&select=id"))[0]["id"]
    casos = []
    for quien in (B, E):
        for fn, a in (("borrar_san", dict(p_san=san)), ("cambiar_san", dict(p_san=san, p_nombre="x", p_cuota=5)),
                      ("quitar_miembro", dict(p_miembro=mA)), ("quitar_miembro", dict(p_miembro=mB if quien is E else mA))):
            casos.append((f"{quien.letra} {fn}", debe_fallar("", quien, fn, **a)))
    casos.append(("E salir_del_san", debe_fallar("", E, "salir_del_san", p_san=san)))
    casos.append(("A salir_del_san (organiza)", debe_fallar("", A, "salir_del_san", p_san=san)))
    casos.append(("A quitarse a sí misma", debe_fallar("", A, "quitar_miembro", p_miembro=mA)))
    lote("DB19: una ajena y un miembro no organizan, no borran ni quitan", casos)
    n = L(sv(f"miembros?san_id=eq.{san}&select=id"))
    sn = L(sv(f"sanes?id=eq.{san}&select=nombre,cuota"))
    pn.chk("abuso. DB19: tras todo eso el san sigue entero", len(n) == 2 and sn and sn[0]["cuota"] == 1000 and sn[0]["nombre"].startswith("AbusoDB19"), f"{len(n)} miembros {sn}")
    casos = []
    for fn, a in (("borrar_san", "p_san"), ("salir_del_san", "p_san"), ("quitar_miembro", "p_miembro")):
        for v in ("abc", CERO, None, "", "x" * 5000, 0, -1, [], {}):
            casos.append((f"{fn} {str(v)[:8]!r}", debe_fallar("", A, fn, **{a: v})))
    for v in [x for x in RAROS_NUM if x != 1] + [None]:
        casos.append((f"cambiar_san cuota {str(v)[:8]}", debe_fallar("", A, "cambiar_san", p_san=san, p_cuota=v if v is not None else -5)))
    for v in ("", "   ", "x" * 5000, "\u0000", "😀" * 200):
        casos.append((f"cambiar_san nombre {v[:6]!r}", debe_fallar("", A, "cambiar_san", p_san=san, p_nombre=v)))
    lote("DB19: ids y valores raros en borrar/salir/quitar/cambiar se rechazan", casos)
    sn = L(sv(f"sanes?id=eq.{san}&select=nombre,cuota"))
    pn.chk("abuso. DB19: y el nombre y la cuota no se movieron", sn and sn[0]["cuota"] == 1000 and sn[0]["nombre"].startswith("AbusoDB19"), f"{sn}")
    casos = []
    for t in (None, "", "   ", "x" * 1001, "x" * 100000, "\u0000"):
        casos.append((f"reportar_problema texto {str(t)[:6]!r}", debe_fallar("", E, "reportar_problema", p_texto=t)))
    for pa, ve in (("x" * 81, None), (None, "x" * 21)):
        casos.append((f"reportar_problema pantalla/versión largas", debe_fallar("", E, "reportar_problema", p_texto="ok", p_pantalla=pa, p_version=ve)))
    for v in (None, "", "   ", "x" * 21, "x" * 5000):
        casos.append((f"aceptar_terminos {str(v)[:6]!r}", debe_fallar("", E, "aceptar_terminos", p_version=v)))
    lote("DB19: reportes y términos con valores raros se rechazan", casos)
    # sin sesión: ninguna de las funciones nuevas
    sin = []
    for fn, a in (("borrar_san", dict(p_san=san)), ("salir_del_san", dict(p_san=san)), ("quitar_miembro", dict(p_miembro=mB)),
                  ("cambiar_san", dict(p_san=san, p_nombre="x")), ("reportar_problema", dict(p_texto="x")), ("aceptar_terminos", dict(p_version="1")),
                  ("borrar_mi_cuenta", {})):
        st, r = pn.http("POST", "/rest/v1/rpc/" + fn, a, llave=pn.ANON)
        sin.append((f"anon {fn}", (st in (401, 403), f"{st}")))
    lote("DB19: sin sesión las funciones nuevas no responden", sin)
    st, r = pn.http("POST", "/rest/v1/rpc/usar_tope", {"p_tipo": "sanes"}, llave=pn.ANON, jwt=E.jwt)
    pn.chk("abuso. DB19: la función interna de topes no se llama desde fuera", st in (401, 403, 404), f"{st}")
    st, r = pn.http("GET", "/rest/v1/topes_diarios?select=*", llave=pn.ANON, jwt=E.jwt)
    pn.chk("abuso. DB19: los contadores de topes no se leen", st in (401, 403, 404) or vacio(r), f"{st}")
    st, r = pn.http("POST", "/rest/v1/topes_personas", {"persona_id": E.id, "tipo": "sanes", "limite": 99999}, llave=pn.ANON, jwt=E.jwt)
    pn.chk("abuso. DB19: nadie se sube el tope a sí misma", st >= 400, f"{st}")
    # y B no puede borrar la cuenta de otra: la función no recibe a quién
    st, r = B.rpc("borrar_mi_cuenta", p_persona=A.id)
    pn.chk("abuso. DB19: borrar_mi_cuenta no acepta decir a quién", 400 <= st < 500, f"{st}")
    st, r = pn.http("GET", f"/rest/v1/personas?id=eq.{A.id}&select=id", llave=pn.SERVICIO)
    pn.chk("abuso. DB19: la cuenta de A sigue ahí", L(r) != [], f"{st}")


# ================================================================ 3. CICLO COMPLETO
def avisos_de(P, san):
    st, r = P.rpc("mis_avisos", p_limite=200)
    out = {}
    for x in L(r):
        d = x.get("datos")
        if isinstance(d, dict) and d.get("san_id") == san:
            out[x["tipo"]] = out.get(x["tipo"], 0) + 1
    return out


def aviso_de_pago(P, pago):
    """Los avisos pago_enviado de ese pago que mis_avisos le devuelve a P (DB40)."""
    st, r = P.rpc("mis_avisos", p_limite=200)
    return [x for x in L(r) if x.get("tipo") == "pago_enviado" and isinstance(x.get("datos"), dict) and x["datos"].get("pago_id") == pago] if st < 300 else None


def revisar_con_avisos(nombre, X, P, pago, estado="confirmado"):
    """Antes de confirmar, quien recibe ve el aviso como pendiente; después ya no sale y quien pagó ve «pago revisado» sin pendiente."""
    antes = aviso_de_pago(X, pago)
    pn.chk(f"{nombre}. antes de confirmar, quien recibe ve «pago enviado» con pendiente = true",
           antes is not None and len(antes) == 1 and antes[0].get("pendiente") is True, str(antes))
    paso(X, "revisar_pago", "confirmar", p_pago=pago, p_estado=estado)
    despues = aviso_de_pago(X, pago)
    pn.chk(f"{nombre}. después de confirmar, ese «pago enviado» ya no sale", despues == [], str(despues))
    st, r = P.rpc("mis_avisos", p_limite=200)
    rev = [x for x in L(r) if x.get("tipo") == "pago_revisado" and isinstance(x.get("datos"), dict) and x["datos"].get("pago_id") == pago]
    pn.chk(f"{nombre}. quien pagó ve su «pago revisado» con pendiente = false", len(rev) >= 1 and all(x.get("pendiente") is False for x in rev), str(rev))


def cierre_ciclo(nombre, A, san, fechas, miembros, cuota, n_personas):
    """Lo que tiene que cumplirse al final de cualquier ciclo."""
    pend = L(sv(f"pagos?fecha_id=in.({','.join(fechas)})&estado=in.(pendiente,enviado,rechazado,no_llego)&select=id,estado"))
    pn.chk(f"ciclo {nombre}. no queda ningún pago pendiente, enviado ni rechazado", pend == [], f"{len(pend)} pagos")
    st, cu = A.rpc("cuadre_san", p_san=san)
    filas = L(cu)
    pn.chk(f"ciclo {nombre}. cuadre_san en cero para todos",
           st < 300 and len(filas) == n_personas and all(x["saldo"] == 0 for x in filas),
           f"{st} " + str([(x["nombre"][:6], x["saldo"]) for x in filas]))
    pn.chk(f"ciclo {nombre}. lo pagado es igual a lo cobrado", sum(x["pagado"] for x in filas) == sum(x["cobrado"] for x in filas),
           f"{sum(x['pagado'] for x in filas)} vs {sum(x['cobrado'] for x in filas)}")
    co = L(sv(f"cobros?fecha_id=in.({','.join(fechas)})&select=fecha_id,miembro_id"))
    por_m = {}
    for x in co:
        por_m[x["miembro_id"]] = por_m.get(x["miembro_id"], 0) + 1
    cobra_en = {x["fecha_id"]: x["miembro_id"] for x in co}
    recibido = {}
    for p in L(sv(f"pagos?fecha_id=in.({','.join(fechas)})&estado=eq.confirmado&tipo=in.(cuota,traspaso)&select=para_miembro_id,monto,tipo,fecha_id")):
        if cobra_en.get(p["fecha_id"]) == p["para_miembro_id"]:
            recibido[p["para_miembro_id"]] = recibido.get(p["para_miembro_id"], 0) + p["monto"]
    pn.chk(f"ciclo {nombre}. cada persona cobra su turno una sola vez", len(por_m) == n_personas and all(v == 1 for v in por_m.values()), str(sorted(por_m.values())))
    esperado = cuota * (n_personas - 1)
    pn.chk(f"ciclo {nombre}. a cada cobrador le llegó exactamente RD${esperado}",
           all(recibido.get(m, 0) == esperado for m in miembros), str([recibido.get(m, 0) for m in miembros]))


def ciclo_igual(A, B, C):
    nombre = "igual"
    primer = date.today() - timedelta(days=21)
    san = crear(A, 3, "Ciclo igual", primer=primer)
    clave = clave_de(san)
    entrar(B, clave)
    paso(A, "invitar", "invitar a C", p_san=san, p_nombre=C.nombre, p_telefono=tel_azar(), p_numeros=1)
    st, r = A.rpc("invitaciones_del_san", p_san=san)
    if st == 404:
        raise Prep("invitaciones_del_san no está en la base")
    filas = L(r)
    if len(filas) != 1:
        raise Prep(f"invitaciones_del_san devolvió {len(filas)} filas")
    paso(C, "aceptar_invitacion", "C acepta su código", p_codigo=filas[0]["codigo"])
    pn.ok("ciclo igual. B entra con la clave del san y C con su código personal")
    paso(A, "sortear_reparto", "sortear", p_san=san)
    paso(A, "activar_san", "activar", p_san=san)
    fe = L(sv(f"fechas?san_id=eq.{san}&select=id,n&order=n"))
    mi = L(sv(f"miembros?san_id=eq.{san}&select=id,persona_id"))
    mid = {x["persona_id"]: x["id"] for x in mi}
    co = {c["fecha_id"]: c["miembro_id"] for c in L(sv("cobros?fecha_id=in.(" + ",".join(f["id"] for f in fe) + ")&select=fecha_id,miembro_id"))}
    quien = {v: k for k, v in mid.items()}
    gente = {A.id: A, B.id: B, C.id: C}
    if len(fe) != 3 or len(mid) != 3 or len(co) != 3:
        raise Prep(f"armado raro: {len(fe)} fechas, {len(mid)} miembros, {len(co)} cobros")
    # la fecha de «La cubro yo»: cobra alguien que no es A y debe una persona que no es A
    f_cubre = next((f["id"] for f in fe if gente[quien[co[f["id"]]]] is not A), None)
    cobrador_c = gente[quien[co[f_cubre]]]
    deudor = next(P for P in (B, C) if P is not cobrador_c)
    f_rechazo = next(f["id"] for f in fe if f["id"] != f_cubre)
    rechazo_hecho = False
    avisos_vistos = False
    for f in fe:
        fid = f["id"]
        X = gente[quien[co[fid]]]
        cm = co[fid]
        for P in (A, B, C):
            if P is X or (fid == f_cubre and P is deudor):
                continue
            st, r = P.rpc("mis_pagos_de_fecha", p_fecha=fid)
            filas = L(r)
            if st >= 300 or len(filas) != 1 or filas[0]["para_miembro_id"] != cm or filas[0]["monto"] != 1000 or filas[0]["estado"] != "pendiente":
                pn.fallo(f"ciclo igual. {P.letra} ve en mis_pagos_de_fecha una sola cuota pendiente de RD$1000 a quien cobra", f"{st} {pn.limpio(str(filas))}")
                raise Prep("mis_pagos_de_fecha no cuadra")
            pago = paso(P, "enviar_pago", f"{P.letra} envía", p_fecha=fid, p_para_miembro=cm, p_monto=filas[0]["monto"])
            if fid == f_rechazo and not rechazo_hecho:
                rechazo_hecho = True
                paso(X, "revisar_pago", "rechazar", p_pago=pago, p_estado="rechazado")
                st, r = P.rpc("mis_pagos_de_fecha", p_fecha=fid)
                pn.chk("ciclo igual. tras el rechazo mis_pagos_de_fecha dice «rechazado»", L(r) and L(r)[0]["estado"] == "rechazado", f"{st} {pn.limpio(str(r))}")
                pago = paso(P, "enviar_pago", "reenviar", p_fecha=fid, p_para_miembro=cm, p_monto=filas[0]["monto"])
            if not avisos_vistos:
                avisos_vistos = True
                revisar_con_avisos("ciclo igual", X, P, pago)
            else:
                paso(X, "revisar_pago", "confirmar", p_pago=pago, p_estado="confirmado")
            st, r = P.rpc("mis_pagos_de_fecha", p_fecha=fid)
            if not (L(r) and L(r)[0]["estado"] == "confirmado"):
                pn.fallo("ciclo igual. tras confirmar mis_pagos_de_fecha dice «confirmado»", f"{st} {pn.limpio(str(r))}")
    pn.ok("ciclo igual. todas las cuotas se envían, una se rechaza y se reenvía, y quien cobra las confirma")
    cub = paso(A, "cubrir_cuota", "cubrir", p_fecha=f_cubre, p_miembro=mid[deudor.id])
    pc = L(sv(f"pagos?cubierta_id=eq.{cub}&select=id,estado,monto"))
    if len(pc) != 1:
        raise Prep(f"la cuota cubierta dejó {len(pc)} pagos")
    paso(cobrador_c, "revisar_pago", "confirmar la cubierta", p_pago=pc[0]["id"], p_estado="confirmado")
    paso(deudor, "devolver_cubierta", "devolver", p_cubierta=cub)
    dv = L(sv(f"pagos?cubierta_id=eq.{cub}&tipo=eq.devolucion&select=id"))
    if len(dv) != 1:
        raise Prep(f"la devolución dejó {len(dv)} pagos")
    paso(A, "revisar_pago", "confirmar la devolución", p_pago=dv[0]["id"], p_estado="confirmado")
    pn.ok("ciclo igual. A cubre una cuota, quien cobra la confirma y quien debía le devuelve a A")
    invariante_detalle(nombre, A, san, [f["id"] for f in fe])
    cierre_ciclo(nombre, A, san, [f["id"] for f in fe], list(mid.values()), 1000, 3)
    # avisos esperados
    a = avisos_de(A, san)
    b = avisos_de(B, san)
    c = avisos_de(C, san)
    pn.chk("ciclo igual. A recibió «se unió» y ya no queda ningún «pago enviado» pendiente de nadie", a.get("se_unio", 0) >= 1 and a.get("pago_enviado", 0) + b.get("pago_enviado", 0) + c.get("pago_enviado", 0) == 0, f"A {a} B {b} C {c}")
    pn.chk("ciclo igual. quien paga recibe «pago revisado»", all(x.get("pago_revisado", 0) >= 1 for x in (b, c)), f"B {b} C {c}")


def invariante_detalle(nombre, A, san, fechas):
    """DB23: para cada cobro, lo que suma detalle_de_cobro cuadra con lo_que_te_llega (total, confirmado y por confirmar)."""
    cob = L(sv("cobros?fecha_id=in.(" + ",".join(fechas) + ")&select=fecha_id,miembro_id"))
    revisados, malos = 0, []
    for c in cob:
        st, r = A.rpc("detalle_de_cobro", p_fecha=c["fecha_id"], p_cobra=c["miembro_id"])
        if st == 404:
            pn.salto(f"ciclo {nombre}. detalle_de_cobro", "todavía no está en la base de producción")
            return
        st2, lq = A.rpc("lo_que_te_llega", p_fecha=c["fecha_id"], p_miembro=c["miembro_id"])
        if st >= 300 or st2 >= 300 or not L(lq):
            malos.append(f"{st}/{st2}")
            continue
        l, filas = L(lq)[0], L(r)
        revisados += 1
        total = sum(x["monto"] for x in filas)
        conf = sum(x["monto"] for x in filas if x["estado"] == "confirmado")
        porc = sum(x["monto"] for x in filas if x["estado"] == "por_confirmar")
        if total != max(l["bruto"] - l["cuota_propia"], 0):
            malos.append(f"total {total} vs {l['bruto'] - l['cuota_propia']}")
        if l.get("recibido") is not None and conf != l["recibido"]:
            malos.append(f"confirmado {conf} vs recibido {l['recibido']}")
        if l.get("por_confirmar") is not None and porc != l["por_confirmar"]:
            malos.append(f"por confirmar {porc} vs {l['por_confirmar']}")
    pn.chk(f"ciclo {nombre}. detalle_de_cobro cuadra con lo_que_te_llega en {revisados} cobros", revisados > 0 and not malos, "; ".join(malos[:3]))


def ciclo_numeros(A, B):
    nombre = "por números"
    st, san = A.rpc("crear_san", p={
        "nombre": f"Ciclo números {pn.CORRIDA}", "modalidad": "por_numeros", "frecuencia": "semanal", "dias": [1],
        "cuota": 1000, "cupo": 3, "numeros_por_fecha": 1, "tope_por_persona": 1, "orden": "a_mano",
        "primer_pago": dia(-21), "mis_numeros": 1})
    if st >= 300:
        raise Prep(f"crear_san {st} {mj(san)}")
    fechas = [{"n": 1, "fecha": dia(-21)}, {"n": 2, "fecha": dia(-14)}, {"n": 3, "fecha": dia(-7)}]
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
             {"nombre": B.nombre, "telefono": B.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]},
             {"nombre": "Abuela Robot", "numeros": 1, "sin_app": True, "cobros": [{"n": 3, "numeros": 1, "pedido": True}]}]
    paso(A, "armar_san", "armar", p_san=san, p_fechas=fechas, p_gente=gente)
    st, r = B.get(f"miembros?san_id=eq.{san}&persona_id=eq.{B.id}&select=id")
    if not L(r):
        raise Prep("B no ve su invitación")
    paso(B, "responder_invitacion", "B acepta", p_miembro=L(r)[0]["id"], p_acepta=True)
    paso(A, "activar_san", "activar", p_san=san)
    pn.ok("ciclo por números. se arma y se activa con una persona sin la app")
    fe = L(sv(f"fechas?san_id=eq.{san}&select=id,n&order=n"))
    mi = L(sv(f"miembros?san_id=eq.{san}&select=id,persona_id,sin_app"))
    mA = next(m["id"] for m in mi if m["persona_id"] == A.id)
    mB = next(m["id"] for m in mi if m["persona_id"] == B.id)
    mS = next(m["id"] for m in mi if m["sin_app"])
    f1, f2, f3 = (x["id"] for x in fe)

    def cuota_de(P, fid, para):
        st, r = P.rpc("mis_pagos_de_fecha", p_fecha=fid)
        filas = L(r)
        if st >= 300 or len(filas) != 1 or filas[0]["para_miembro_id"] != para or filas[0]["monto"] != 1000 or filas[0]["estado"] != "pendiente":
            pn.fallo(f"ciclo por números. {P.letra} ve una sola cuota pendiente de RD$1000 con mis_pagos_de_fecha", f"{st} {pn.limpio(str(filas))}")
            raise Prep("mis_pagos_de_fecha no cuadra")
        return filas[0]["monto"]

    # fecha 1 cobra A: B envía, A confirma; A anota la de la persona sin la app
    p = paso(B, "enviar_pago", "B envía f1", p_fecha=f1, p_para_miembro=mA, p_monto=cuota_de(B, f1, mA))
    revisar_con_avisos("ciclo por números", A, B, p)
    paso(A, "anotar_pago_por", "anotar f1", p_fecha=f1, p_miembro=mS)
    # fecha 2 cobra B: A envía, B rechaza, A reenvía, B confirma; A anota la de la persona sin la app y B la confirma
    p = paso(A, "enviar_pago", "A envía f2", p_fecha=f2, p_para_miembro=mB, p_monto=cuota_de(A, f2, mB))
    paso(B, "revisar_pago", "B rechaza", p_pago=p, p_estado="rechazado")
    st, r = A.rpc("mis_pagos_de_fecha", p_fecha=f2)
    pn.chk("ciclo por números. tras el rechazo mis_pagos_de_fecha dice «rechazado»", L(r) and L(r)[0]["estado"] == "rechazado", f"{st} {pn.limpio(str(r))}")
    p = paso(A, "enviar_pago", "A reenvía f2", p_fecha=f2, p_para_miembro=mB, p_monto=1000)
    paso(B, "revisar_pago", "B confirma f2", p_pago=p, p_estado="confirmado")
    p = paso(A, "anotar_pago_por", "anotar f2", p_fecha=f2, p_miembro=mS)
    paso(B, "revisar_pago", "B confirma lo anotado", p_pago=p, p_estado="confirmado")
    # fecha 3 cobra la persona sin la app (por quien organiza): B le paga a A
    p = paso(B, "enviar_pago", "B envía f3", p_fecha=f3, p_para_miembro=mA, p_monto=cuota_de(B, f3, mA))
    paso(A, "revisar_pago", "A confirma f3", p_pago=p, p_estado="confirmado")
    pn.ok("ciclo por números. las cuotas de las tres fechas se pagan y se confirman (una rechazada y reenviada)")
    # A le pasa a la persona sin la app lo que juntó para ella
    st, cu = A.rpc("cuadre_san", p_san=san)
    saldo_a = next((x["saldo"] for x in L(cu) if x["miembro_id"] == mA), None)
    if not saldo_a or saldo_a <= 0:
        pn.fallo("ciclo por números. antes del traspaso A tiene un saldo a favor", f"{st} saldo {saldo_a}")
        raise Prep("sin saldo para pasar")
    tr = paso(A, "registrar_traspaso", "traspaso", p_fecha=f3, p_para_miembro=mS, p_monto=saldo_a)
    paso(A, "revisar_pago", "confirmar el traspaso", p_pago=tr, p_estado="confirmado")
    pn.ok("ciclo por números. A registra y confirma el traspaso a la persona sin la app")
    invariante_detalle(nombre, A, san, [f1, f2, f3])
    cierre_ciclo(nombre, A, san, [f1, f2, f3], [mA, mB, mS], 1000, 3)
    a, b = avisos_de(A, san), avisos_de(B, san)
    pn.chk("ciclo por números. ya no queda ningún «pago enviado» pendiente", a.get("pago_enviado", 0) == 0 and b.get("pago_enviado", 0) == 0, f"A {a} B {b}")
    pn.chk("ciclo por números. B recibió «pago revisado»", b.get("pago_revisado", 0) >= 1, str(b))


def ciclo_llevados(A):
    """DB18: quien organiza lleva a las otras 4 personas (sin la app); su cuota en las fechas que ellas cobran es «propio»."""
    primer = date.today() - timedelta(days=35)
    san = crear(A, 5, "Ciclo llevados", primer=primer)
    for i in range(4):
        paso(A, "invitar", "invitar sin la app", p_san=san, p_nombre=f"Llevada {i + 1}", p_telefono=None, p_numeros=1, p_sin_app=True)
    paso(A, "sortear_reparto", "sortear", p_san=san)
    paso(A, "activar_san", "activar", p_san=san)
    fe = L(sv(f"fechas?san_id=eq.{san}&select=id,n&order=n"))
    mi = L(sv(f"miembros?san_id=eq.{san}&select=id,persona_id,sin_app"))
    mA = next(m["id"] for m in mi if m["persona_id"] == A.id)
    co = {c["fecha_id"]: c["miembro_id"] for c in L(sv("cobros?fecha_id=in.(" + ",".join(f["id"] for f in fe) + ")&select=fecha_id,miembro_id"))}
    if len(fe) != 5 or len(mi) != 5 or len(co) != 5:
        raise Prep(f"armado raro: {len(fe)} fechas, {len(mi)} miembros, {len(co)} cobros")
    st, r = A.rpc("mis_pagos_de_fecha", p_fecha=next(f["id"] for f in fe if co[f["id"]] != mA))
    if st < 300 and not L(r):
        raise Prep("DB18 todavía no está en la base de producción (mis_pagos_de_fecha no trae la cuota propia)")
    n_propios = 0
    for f in fe:
        fid, cm = f["id"], co[f["id"]]
        for m in mi:
            if m["sin_app"] and m["id"] != cm:
                paso(A, "anotar_pago_por", "anotar", p_fecha=fid, p_miembro=m["id"])
        if cm == mA:
            continue
        st, r = A.rpc("mis_pagos_de_fecha", p_fecha=fid)
        filas = L(r)
        if st >= 300 or len(filas) != 1 or filas[0].get("propio") is not True or filas[0]["para_miembro_id"] != cm or filas[0]["monto"] != 1000:
            pn.fallo("ciclo llevados. en la fecha que cobra una persona que lleva A, mis_pagos_de_fecha trae su cuota como propio", f"{st} {pn.limpio(str(filas))}")
            raise Prep("sin cuota propia")
        pago = paso(A, "enviar_pago", "cuota propia", p_fecha=fid, p_para_miembro=cm, p_monto=1000)
        g = L(sv(f"pagos?id=eq.{pago}&select=estado,revisado_por"))
        pn.chk("ciclo llevados. la cuota propia queda confirmada de una vez", bool(g) and g[0]["estado"] == "confirmado" and g[0]["revisado_por"] == A.id, str(g))
        tr = paso(A, "registrar_traspaso", "traspaso", p_fecha=fid, p_para_miembro=cm, p_monto=3000)
        paso(A, "revisar_pago", "confirmar el traspaso", p_pago=tr, p_estado="confirmado")
        n_propios += 1
    pn.ok(f"ciclo llevados. las {n_propios} cuotas propias y los traspasos se registran")
    cierre_ciclo("llevados", A, san, [f["id"] for f in fe], [m["id"] for m in mi], 1000, 5)
    pen = L(sv(f"estado_cuotas?san_id=eq.{san}&miembro_id=eq.{mA}&select=debe,al_dia"))
    pn.chk("ciclo llevados. ninguna cuota de A queda por pagar", bool(pen) and all(x["al_dia"] for x in pen if x["debe"] > 0), str(pen))


def robot_ciclo(A, B, C):
    t0 = time.time()
    print("--- robot del ciclo completo", flush=True)
    for nombre, f in (("igual", lambda: ciclo_igual(A, B, C)), ("por números", lambda: ciclo_numeros(A, B)), ("llevados", lambda: ciclo_llevados(A))):
        try:
            f()
        except Prep as e:
            pn.salto(f"ciclo {nombre}", f"se cortó: {e}")
        except Exception as e:  # noqa: BLE001
            pn.fallo(f"ciclo {nombre}", f"{type(e).__name__} {e}")
    print(f"--- ciclo: {time.time() - t0:.0f} s", flush=True)


# ================================================================ 4. CARGA LIGERA
def robot_carga(A, B, C):
    t0 = time.time()
    print("--- robot de carga ligera", flush=True)
    X = (CTX.get("sanes_activos") or [None])[0]
    if not X:
        pn.salto("carga", "no hay un san activo de prueba")
        return
    san, f = X["san"], X["fechas"][0]
    lat, malos, otros = [], [], []
    cerrojo = threading.Lock()

    def uno(P, i):
        k = i % 4
        t = time.monotonic()
        if k == 0:
            st, r = P.rpc("mis_avisos", p_limite=20)
        elif k == 1:
            st, r = P.get("sanes?select=id,nombre,estado,cupo,cuota&order=nombre&limit=20")
        elif k == 2:
            st, r = P.rpc("mis_pagos_de_fecha", p_fecha=f)
        else:
            st, r = (P.rpc("cuadre_san", p_san=san) if P is A else P.rpc("mi_cuadre", p_san=san))
        ms = (time.monotonic() - t) * 1000
        with cerrojo:
            lat.append(ms)
            if st == 0 or st >= 500:
                malos.append(f"{st} lectura {k}")
            elif st >= 300:
                otros.append(f"{st} lectura {k}")

    def corre(P):
        for i in range(100):
            uno(P, i)

    barrera = threading.Barrier(3)

    def con_barrera(P):
        try:
            barrera.wait(30)
        except threading.BrokenBarrierError:
            pass
        corre(P)

    hilos = [threading.Thread(target=con_barrera, args=(P,)) for P in (A, B, C)]
    for h in hilos:
        h.start()
    for h in hilos:
        h.join(300)
    lat.sort()
    if lat:
        mediana = statistics.median(lat)
        p95 = lat[max(0, int(len(lat) * 0.95) - 1)]
        print(f"      carga: {len(lat)} lecturas en {time.time() - t0:.0f} s, mediana {mediana:.0f} ms, p95 {p95:.0f} ms, máximo {lat[-1]:.0f} ms", flush=True)
        CTX["latencias"] = (mediana, p95)
    pn.chk(f"carga. 3 personas a la vez, {len(lat)} lecturas: ninguna 5xx ni caída de red", len(lat) == 300 and not malos, "; ".join(malos[:3]))
    if otros:
        pn.salto("carga. respuestas que no fueron 2xx", f"{len(otros)} (primera: {otros[0]})")


# ================================================================ entrada
def limpiar_capturas():
    for ruta in capturas_subidas:
        st, r = pn.http("DELETE", "/storage/v1/object/capturas", {"prefixes": [ruta]}, llave=pn.SERVICIO)
        if st >= 300 and st != 404:
            print(f"MAL   limpieza: no se pudo borrar una captura de prueba ({st} {pn.limpio(mj(r))})", flush=True)
            pn.limpieza_sucia = True


def correr(modulo, A, B, C, D, E):
    instalar(modulo)
    CTX["tels"] = {p.telefono for p in (A, B, C, D, E)}
    t0 = time.time()
    print("=== robots", flush=True)
    try:
        for nombre, f in (("carreras", lambda: robot_carreras(A, B, C, D)), ("abuso", lambda: robot_abuso(A, B, C, D, E)),
                          ("abuso DB19", lambda: robot_abuso_db19(A, B, E)),
                          ("ciclo", lambda: robot_ciclo(A, B, C)), ("carga", lambda: robot_carga(A, B, C))):
            try:
                f()
            except Exception as e:  # noqa: BLE001
                pn.fallo(f"robot de {nombre}", f"{type(e).__name__} {e} (línea {traceback.extract_tb(e.__traceback__)[-1].lineno})")
        pn.chk("robots. ninguna respuesta 5xx ni caída de red en todo el recorrido", not cincos, "; ".join(cincos[:4]))
    finally:
        try:
            limpiar_capturas()
        except Exception as e:  # noqa: BLE001
            pn.limpieza_sucia = True
            print(f"MAL   limpieza de capturas: {pn.limpio(e)}", flush=True)
    lat = CTX.get("latencias")
    print(f"=== robots: {llamadas} llamadas en {time.time() - t0:.0f} s" + (f"; carga: mediana {lat[0]:.0f} ms, p95 {lat[1]:.0f} ms" if lat else ""), flush=True)
