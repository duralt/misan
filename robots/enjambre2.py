"""Enjambre, segunda tanda: `dueno` completa, `miembros` y `explorador`. Se usa desde enjambre.py (comparte sus contadores)."""
import os
import re
import time
import urllib.request
import uuid
from datetime import date, timedelta

import util as u
from util import tocar, esperar, hay, escribir

M = None   # el módulo enjambre.py (su `ACC`, `hallazgo`, `revisar`, `accionar`…)
TRAVS = ("ninguna", "doble", "enter", "atras", "recargar", "sinred")
CORTAS = ("ninguna", "doble", "sinred")


def instalar(mod):
    global M
    M = mod


def opt(p, patron, espera=4, **kw):
    """Toca si existe; si no, devuelve False (la entrada «no es visible»)."""
    try:
        tocar(p, patron, espera=espera, **kw)
        return True
    except AssertionError:
        return False


def novisible(que):
    M.ACC["novis"] += 1
    print(f"      no visible: {que}", flush=True)


def intento(ronda, pantalla, accion, fn, robot=None):
    try:
        return fn()
    except Exception as ex:
        M.ACC["n"] += 1
        cap = "-"
        try:
            cap = M.captura((robot.pagina if robot else None) or M.u.Robot.pagina, "fallo-" + accion)
        except Exception:
            pass
        M.hallazgo("media", ronda, pantalla, accion, "poder terminar la acción", f"{type(ex).__name__}: {str(ex)[:140]}", cap)
        return None


def cuenta(creadas, letra, nombre):
    return M.nuevo_robot(letra, nombre, creadas)


def san_api(owner, nombre, **extra):
    p = {"nombre": nombre, "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": 3,
         "primer_pago": (u.hoy_rd() - timedelta(days=14)).isoformat(), "mis_numeros": 1, "entran_solos": True,
         "ganancia_pct": 5}
    p.update(extra)
    if "dias" not in extra:
        p["dias"] = u.dia_de(p["primer_pago"])
    st, r = owner.rpc("crear_san", p=p)
    if st >= 300 and "primer_pago" in p and "fecha" in u.msg(r).lower():
        p["primer_pago"] = u.pn.fecha_en(7)
        p["dias"] = u.dia_de(p["primer_pago"])
        st, r = owner.rpc("crear_san", p=p)
    if st >= 300:
        raise AssertionError(f"crear_san: {st} {u.msg(r)[:100]}")
    return r


def nombre_de(san):
    f = M.sdb(f"sanes?id=eq.{san}&select=nombre")
    return f[0]["nombre"] if f else None


def a_san(nav, robot, san):
    p = u.abrir_contexto(nav, robot)
    u.abrir_app(robot)
    esperar(p, rf"Hola, {robot.nombre}")
    tocar(p, re.escape(nombre_de(san) or ""), espera=20)
    esperar(p, r"Empezar el san|Armar el san|Más opciones|¿Cómo vas a cobrar\?", espera=20)
    if hay(p, r"¿Cómo vas a cobrar\?"):   # 0.27.0: pantalla obligatoria en un san empezado
        tocar(p, r"^En efectivo", espera=6)
        p.wait_for_timeout(2500)
        esperar(p, r"Empezar el san|Más opciones|Cobros", espera=20)
    p.wait_for_timeout(1000)
    return p


def a_armar(nav, robot, san):
    p = a_san(nav, robot, san)
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        if opt(p, patron, 5):
            break
    esperar(p, r"Armar el san", espera=25)
    p.wait_for_timeout(1000)
    return p


def barrido(robot, ronda, pantalla, etiqueta, preparar, patron, esperada, travs, verificar=None, espera=4):
    """Para cada travesura: deja la pantalla lista (`preparar(i)` devuelve la página), acciona y revisa."""
    for i, t in enumerate(travs):
        accion = f"{etiqueta} ({t})"

        def uno():
            p = preparar(i)
            M.accionar(p, robot, t, patron)
            M.revisar(p, robot, ronda, pantalla, accion, esperada, "la misma pantalla de destino, sin error", espera=espera)
            if verificar:
                verificar(i, t, accion)
        intento(ronda, pantalla, accion, uno, robot)


def hoja_menu(p):
    tocar(p, r"^Más opciones$", espera=10)
    p.wait_for_timeout(700)
    t = u.leidos(p)
    return [x for x in t if re.search(r"Cambiar|Borrar|Reportar|Cuadre|Estado de cuenta|Salir|Pedir salir|plantilla|Excel|próximo", x)]


# ================================================================= dueno
def ronda_dueno(nav, creadas):
    ronda = "dueno"
    P = cuenta(creadas, "p", "Paula")
    Q = cuenta(creadas, "q", "Quique")
    R = cuenta(creadas, "r", "Rita")
    nombre1 = f"Dueno {u.CORRIDA[:4]}"
    san = san_api(P, nombre1)
    print(f"-- dueno: san de formación creado ({nombre1})", flush=True)

    # --- Armar: con celular, «La llevo yo», cambios en la hoja de la persona
    def agregar(p, nombre, tel=None, sin_app=False, t="ninguna", nombre2=None):
        antes = M.quedan(p)
        M.abrir_hoja_agregar(p)
        if sin_app:
            tocar(p, r"La llevo yo", espera=6)
            p.wait_for_timeout(500)
            if not hay(p, r"Opcional: con su celular"):
                p.get_by_text(re.compile(r"La llevo yo")).first.click(force=True)
                p.wait_for_timeout(500)
        M.escribir_libre(p, r"^Nombre$", nombre)
        if tel:
            M.escribir_libre(p, r"Teléfono", tel)
        if nombre2:
            tocar(p, r"Va a medias con otra persona", espera=6)
            p.wait_for_timeout(500)
            M.escribir_libre(p, r"Nombre de la otra persona", nombre2)
        etiqueta = "agregar persona " + ("sin la app" if sin_app else "con celular" if tel else "a medias" if nombre2 else "")
        M.accionar(p, R_(p), t, r"^Agregar$")
        e = M.revisar(p, R_(p), ronda, "Armar → Agregar persona", f"{etiqueta} ({t})", ["armar"], "la hoja se cierra y sigue en Armar")
        despues = M.quedan(p) if "armar" in e else None
        M.ACC["n"] += 1
        if antes is not None and despues is not None and antes - despues > (2 if nombre2 else 1):
            M.hallazgo("alta", ronda, "Armar → Agregar persona", f"{etiqueta} ({t})", "una sola persona", f"quedan {antes} → {despues}", M.captura(p, "dup"))
        else:
            M.ACC["bien"] += 1

    def R_(p):
        return PAULA_R[0]
    PAULA_R = [P]

    def fase_armar():
        p = a_armar(nav, P, san)
        P.pagina = p
        tel_q = Q.telefono[2:]   # +1809555dddd -> 809555dddd
        intento(ronda, "Armar", "agregar persona con celular (doble)", lambda: agregar(p, "Quique Robot", tel=tel_q, t="doble"), P)
        p = u.abrir_contexto(nav, P) if "armar" not in M.donde(p)[0] else p
        if "armar" not in M.donde(p)[0]:
            p = a_armar(nav, P, san)
        P.pagina = p
        intento(ronda, "Armar", "agregar persona sin la app (ninguna)", lambda: agregar(p, "Rita Robot", sin_app=True), P)
        # «Listo» sin red (debe quedarse y avisar) y luego con doble toque
        if "armar" not in M.donde(p)[0]:
            p = a_armar(nav, P, san)
        P.pagina = p
        M.accionar(p, P, "sinred", r"^Listo$")
        M.revisar(p, P, ronda, "Armar", "Listo (sinred)", ["armar"], "se queda en Armar y dice «No hay conexión»")
        M.accionar(p, P, "doble", r"^Listo$")
        p.wait_for_timeout(2500)
        if "invita-app" in M.donde(p)[0]:   # desde la 0.25.0 puede salir «Invita a quienes tienen la app»
            opt(p, r"^Listo$", 4)
        M.revisar(p, P, ronda, "Armar → San", "Listo (doble)", ["san"], "guarda y abre el san", espera=4)
    intento(ronda, "Armar", "fase de armar", fase_armar, P)
    # medio número en un san aparte (si el servidor lo admite)
    try:
        sanm = san_api(P, f"Medios {u.CORRIDA[:4]}", modalidad="por_numeros", cupo=4, numeros_por_fecha=2, tope_por_persona=2,
                       medios=True, orden="a_mano", ganancia_pct=0)
        p = a_armar(nav, P, sanm)
        P.pagina = p
        M.abrir_hoja_agregar(p)
        hay_medias = "Va a medias" in " | ".join(u.leidos(p))
        p.keyboard.press("Escape")
        p.wait_for_timeout(800)
        if not hay_medias:
            novisible("«Va a medias con otra persona» (el san de prueba no ofrece medio número)")
        else:
            intento(ronda, "Armar", "agregar persona a medias (doble)",
                    lambda: agregar(p, "Medio Uno", nombre2="Medio Dos", t="doble"), P)
    except Exception as ex:
        novisible(f"medio número (no se pudo preparar el san: {str(ex)[:60]})")
    novisible("cambiar el cupo (no hay botón propio: se cambia al agregar con el cupo lleno)")

    # hoja de la persona: quitar a Rita y volver a agregarla no hace falta; ya la cubre «personas» (primera entrega)
    # --- si «Listo» no dejó a la gente guardada, se arma por la API para poder seguir (y queda anotado arriba)
    if len(M.sdb(f"miembros?san_id=eq.{san}&select=id")) < 3:
        print("      (Listo no guardó a todos: se arma por la API para seguir con el resto)", flush=True)
        fechas = [{"n": i + 1, "fecha": (u.hoy_rd() - timedelta(days=14 - 7 * i)).isoformat()} for i in range(3)]
        gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
                 {"nombre": "Quique Robot", "telefono": Q.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]},
                 {"nombre": "Rita Robot", "numeros": 1, "sin_app": True, "cobros": [{"n": 3, "numeros": 1, "pedido": True}]}]
        st, r = P.rpc("armar_san", p_san=san, p_fechas=fechas, p_gente=gente)
        print(f"      armar_san por la API: {st}", flush=True)
    mq = M.sdb(f"miembros?san_id=eq.{san}&persona_id=eq.{Q.id}&select=id")
    if mq:
        Q.rpc("responder_invitacion", p_miembro=mq[0]["id"], p_acepta=True)
    gente = M.sdb(f"miembros?san_id=eq.{san}&select=id,nombre,persona_id,estado,sin_app")
    print(f"      gente del san: {[(g['nombre'][:6], g['estado'], g.get('sin_app')) for g in gente]}", flush=True)

    # --- menú ⋮ (en formación)
    def menu():
        p = a_san(nav, P, san)
        P.pagina = p
        ent = hoja_menu(p)
        print(f"      menú ⋮: {ent}", flush=True)
        for q in ("Cambiar el nombre", "Cambiar la cuota", "Reportar un problema", "Borrar este san"):
            if not any(q in x for x in ent):
                novisible(f"menú ⋮ «{q}»")
        M.ACC["n"] += 1
        M.ACC["bien"] += 1
    intento(ronda, "San", "abrir el menú ⋮", menu, P)

    def prep_nombre(i):
        p = a_san(nav, P, san)
        P.pagina = p
        hoja_menu(p)
        tocar(p, r"^Cambiar el nombre$")
        esperar(p, r"Guardar", espera=10)
        M.escribir_libre(p, r"Nombre del san", f"Nombre{i} {u.CORRIDA[:3]}")
        return p
    barrido(P, ronda, "San → Cambiar el nombre", "guardar el nombre", prep_nombre, r"^Guardar$", ["san"], ("ninguna", "doble", "enter", "sinred"))

    def prep_cuota(i):
        p = a_san(nav, P, san)
        P.pagina = p
        hoja_menu(p)
        tocar(p, r"^Cambiar la cuota$")
        esperar(p, r"Guardar la cuota", espera=10)
        M.escribir_libre(p, r"Cuota nueva", str(1000 + 50 * (i + 1)))
        return p
    barrido(P, ronda, "San → Cambiar la cuota", "guardar la cuota", prep_cuota, r"^Guardar la cuota$", ["san"], ("ninguna", "doble", "sinred"))
    # dejar la cuota en 1000 para que los pagos de más abajo cuadren
    P.rpc("cambiar_san", p_san=san, p_cuota=1000)

    def reportar():
        p = a_san(nav, P, san)
        P.pagina = p
        hoja_menu(p)
        tocar(p, r"^Reportar un problema$")
        p.wait_for_timeout(1500)
        e, j = M.donde(p)
        M.revisar(p, P, ronda, "San → Reportar", "abrir «Reportar un problema» (sin enviar)", "*",
                  "se abre el formulario de reporte")
        print(f"      reportar: {j[:120]}", flush=True)
    intento(ronda, "San", "abrir Reportar un problema", reportar, P)

    # --- sortear y empezar (las fechas ya vencidas dejan pagar enseguida)
    def prep_san(i):
        p = a_san(nav, P, san)
        P.pagina = p
        return p
    barrido(P, ronda, "San → Sortear", "Sortear", prep_san, r"^Sortear$", "*", CORTAS, espera=5)

    def prep_empezar(i):
        p = prep_san(i)
        tocar(p, r"^Empezar el san$", espera=20)
        esperar(p, r"¿Empezar el san\?", espera=15)
        return p
    for t in ("sinred", "doble"):
        intento(ronda, "San → Empezar", f"Empezar el san ({t})", lambda t=t: (
            M.accionar(pe := prep_empezar(0), P, t, r"^Empezar$"),
            M.revisar(pe, P, ronda, "San → Empezar", f"Empezar el san ({t})", ["san"], "el san queda empezado", espera=5)), P)
    est = (M.sdb(f"sanes?id=eq.{san}&select=estado") or [{}])[0].get("estado")
    M.ACC["n"] += 1
    if est == "activo":
        M.ACC["bien"] += 1
    else:
        M.hallazgo("media", ronda, "San → Empezar", "Empezar el san", "el san queda activo", f"estado en la base: {est}", "-")
        raise u.Corte("san sin empezar")

    # --- pagos
    fe = M.sdb(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n")
    ids = ",".join(f["id"] for f in fe)
    cob = {c["fecha_id"]: c["miembro_id"] for c in M.sdb(f"cobros?fecha_id=in.({ids})&select=fecha_id,miembro_id")}
    gente = M.sdb(f"miembros?san_id=eq.{san}&select=id,nombre,persona_id,sin_app")
    mid = {g["persona_id"]: g["id"] for g in gente if g["persona_id"]}
    rita_m = next((g["id"] for g in gente if g.get("sin_app")), None)
    fp = next((f for f in fe if cob.get(f["id"]) == mid.get(P.id)), None)
    fr = next((f for f in fe if cob.get(f["id"]) == rita_m), None)
    if not fp:
        novisible("la organizadora no cobra en ninguna fecha (sorteo): se omiten los pagos")
        return
    # Quique paga a Paula con un comprobante de verdad (subido con su sesión)
    import recorrido as RC
    pp = u.abrir_contexto(nav, P)
    P.pagina = pp
    u.abrir_app(P)
    ruta, _ = RC.imagen(pp, "jpg", 600, 800, False)
    datos = open(ruta, "rb").read()
    path = f"{Q.id}/{uuid.uuid4()}.jpg"
    req = urllib.request.Request(f"{u.URL}/storage/v1/object/capturas/{path}", data=datos, method="POST",
                                 headers={"apikey": u.ANON, "Authorization": "Bearer " + Q.jwt, "Content-Type": "image/jpeg", **u.CABECERA_APP})
    try:
        urllib.request.urlopen(req, timeout=40).read()
    except Exception as ex:
        path = None
        novisible(f"subir comprobante de Quique ({u.limpio(ex)[:60]})")
    st, r = Q.rpc("mis_pagos_de_fecha", p_fecha=fp["id"])
    fila = next((x for x in u.lista(r) if x.get("para_miembro_id") == mid[P.id]), None)
    if fila:
        args = dict(p_fecha=fp["id"], p_para_miembro=mid[P.id], p_monto=fila["monto"])
        if path:
            args["p_captura_path"] = path
        Q.rpc("enviar_pago", **args)
    if rita_m:
        P.rpc("anotar_pago_por", p_fecha=fp["id"], p_miembro=rita_m)
    pagos = M.sdb(f"pagos?fecha_id=eq.{fp['id']}&select=id,estado,captura_path")
    print(f"      pagos a la organizadora: {[(x['estado'], bool(x['captura_path'])) for x in pagos]}", flush=True)

    def confirmar_pantalla():
        p = u.abrir_contexto(nav, P)
        P.pagina = p
        u.abrir_app(P)
        esperar(p, r"Hola, Paula")
        tocar(p, r"pagos? por confirmar", espera=25)
        esperar(p, r"Confirmar pagos", espera=15)
        return p
    def ver_comp():
        p = confirmar_pantalla()
        if not opt(p, r"^Ver comprobante$", 6, doble=True):
            return novisible("«Ver comprobante» (no hay pago con comprobante)")
        p.wait_for_timeout(3500)
        M.revisar(p, P, ronda, "Confirmar pagos", "Ver comprobante (doble)", "*",
                  "una sola hoja del comprobante", espera=1) if False else None
        t = " | ".join(u.leidos(p))
        M.ACC["n"] += 1
        if "No pudimos abrir el comprobante" in t:
            M.hallazgo("media", ronda, "Confirmar pagos", "Ver comprobante (doble)", "la imagen carga", "«No pudimos abrir el comprobante.»", M.captura(p, "comp"))
        else:
            M.ACC["bien"] += 1
    intento(ronda, "Confirmar pagos", "Ver comprobante", ver_comp, P)
    def no_llego():
        p = confirmar_pantalla()
        for t in ("sinred", "ninguna"):
            tocar(p, r"^No llegó$", espera=15)
            esperar(p, r"¿No te llegó el pago", espera=10)
            M.accionar(p, P, t, r"^No llegó$", None) if False else None
            # el botón del cuadro es el último «No llegó»
            n = p.get_by_role("button", name=re.compile(r"^No llegó$")).count()
            M.accionar(p, P, t, r"^No llegó$") if n <= 1 else (
                (P.contexto.set_offline(True) if t == "sinred" else None),
                tocar(p, r"^No llegó$", indice=n - 1),
                p.wait_for_timeout(2500 if t == "sinred" else 500),
                (P.contexto.set_offline(False) if t == "sinred" else None))
            M.revisar(p, P, ronda, "Confirmar pagos", f"No llegó ({t})", "*", "avisa a quien pagó y sigue", espera=3)
            if t == "sinred":
                try:
                    tocar(p, r"^Cancelar$", espera=2)
                except AssertionError:
                    pass
    intento(ronda, "Confirmar pagos", "No llegó", no_llego, P)
    # «Me llegó» con doble toque (Quique) y «No llegó» con confirmación (Rita), en la pantalla de confirmar
    def me_llego():
        p = confirmar_pantalla()
        M.accionar(p, P, "doble", r"^Me llegó$")
        M.revisar(p, P, ronda, "Confirmar pagos", "Me llegó (doble)", "*", "confirma una vez", espera=3)
        pg = M.sdb(f"pagos?fecha_id=eq.{fp['id']}&select=id,estado")
        M.ACC["n"] += 1
        if sorted(x["estado"] for x in pg).count("confirmado") > 1:
            M.hallazgo("media", ronda, "Confirmar pagos", "Me llegó (doble)", "un solo pago confirmado por los dos toques",
                       f"estados: {[x['estado'] for x in pg]} (el segundo toque cae en el pago de la persona siguiente)", "-")
        else:
            M.ACC["bien"] += 1
    intento(ronda, "Confirmar pagos", "Me llegó (doble)", me_llego, P)



    # «Anotar entregada»: Paula paga la cuota de la fecha que cobra Rita (la lleva ella)
    def anotar():
        if not fr:
            return novisible("«Anotar entregada» (Rita no cobra en ninguna fecha)")
        p = u.abrir_contexto(nav, P)
        P.pagina = p
        u.abrir_app(P)
        esperar(p, r"Hola, Paula")
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(1200)
        d = date.fromisoformat(fr["fecha"][:10])
        tocar(p, rf"Cuota del \S+ {d.day} {RC.MESES[d.month - 1]}", espera=25)
        esperar(p, r"Pagar mi cuota", espera=20)
        if not opt(p, r"^Anotar entregada$", 8, doble=True):
            return novisible("«Anotar entregada»")
        p.wait_for_timeout(3500)
        M.ACC["n"] += 1
        pg = [x for x in M.sdb(f"pagos?fecha_id=eq.{fr['id']}&select=id,estado,de_miembro_id") if x["de_miembro_id"] == mid[P.id]]
        if len(pg) > 1:
            M.hallazgo("alta", ronda, "Pagar mi cuota", "Anotar entregada (doble)", "un solo pago", f"{len(pg)} pagos (base)", "-")
        else:
            M.ACC["bien"] += 1
    intento(ronda, "Pagar mi cuota", "Anotar entregada", anotar, P)

    # hoja «Tu cobro del…» y bloque «La comisión»
    def tu_cobro():
        p = a_san(nav, P, san)
        P.pagina = p
        opt(p, r"^Cobros$", 4)
        p.wait_for_timeout(1000)
        if not opt(p, r"Tu cobro", 8):
            return novisible("fila «Tu cobro» en la pestaña Cobros")
        p.wait_for_timeout(2000)
        t = " | ".join(u.leidos(p))
        print(f"      hoja de mi cobro: {t[:200]}", flush=True)
        M.ACC["n"] += 1
        if "Lo que te llega" in t or "Tu cobro del" in t:
            M.ACC["bien"] += 1
        else:
            M.hallazgo("media", ronda, "Cobros → hoja", "abrir «Tu cobro del…»", "sale la hoja «Tu cobro del…»", f"se lee: {t[:90]}", M.captura(p, "tu-cobro"))
        if "La comisión" not in t:
            novisible("bloque «La comisión» en «Tu cobro» (la organizadora cobra directo)")
        if opt(p, r"^Recordarle$", 3, doble=True):
            p.wait_for_timeout(2500)
            M.revisar(p, P, ronda, "Cobros → hoja", "Recordarle (doble)", "*", "recuerda una vez", espera=1)
        else:
            novisible("«Recordarle» (todos pagaron o no hay a quién)")
    intento(ronda, "Cobros → hoja", "Tu cobro del…", tu_cobro, P)

    def comision_ajena():
        p = a_san(nav, P, san)
        P.pagina = p
        opt(p, r"^Cobros$", 4)
        p.wait_for_timeout(1000)
        filas = [x for x in u.leidos(p) if re.search(r"Quique", x)]
        if not filas or not opt(p, r"Quique", 6):
            return novisible("fila del cobro de otra persona")
        p.wait_for_timeout(2000)
        t = " | ".join(u.leidos(p))
        M.ACC["n"] += 1
        if "La comisión" in t:
            M.ACC["bien"] += 1
        else:
            novisible("bloque «La comisión» al abrir el cobro de otra persona")
    intento(ronda, "Cobros → hoja", "La comisión del cobro de otra persona", comision_ajena, P)

    # avisos y a dónde llevan
    def avisos():
        def abrir_avisos():
            p = u.abrir_contexto(nav, P)
            P.pagina = p
            u.abrir_app(P)
            esperar(p, r"Hola, Paula")
            tocar(p, r"^Avisos")
            p.wait_for_timeout(2500)
            return p
        p = abrir_avisos()
        filas = [x for x in u.leidos(p) if re.search(r"pago|se unió|invit|te envió|aceptó|comisión", x, re.I)][:4]
        print(f"      avisos: {len(filas)} filas tocables", flush=True)
        for fila in filas:
            p = abrir_avisos()
            if not opt(p, re.escape(fila[:40]), 4):
                continue
            p.wait_for_timeout(2500)
            e, j = M.donde(p)
            print(f"      aviso «{fila[:40]}» lleva a {sorted(e)}: {j[:70]}", flush=True)
            M.revisar(p, P, ronda, "Avisos", f"tocar el aviso «{fila[:30]}»", "*", "abre su pantalla", espera=1)
    intento(ronda, "Avisos", "recorrer los avisos", avisos, P)

    # borrar un san en formación
    san3 = san_api(P, f"Borrar {u.CORRIDA[:4]}")

    def prep_borrar(i):
        p = a_san(nav, P, san3)
        P.pagina = p
        hoja_menu(p)
        tocar(p, r"^Borrar este san$")
        esperar(p, r"¿Borrar el san", espera=10)
        return p
    barrido(P, ronda, "San → Borrar", "Borrar el san", prep_borrar, r"^Borrar el san$", ["inicio", "san"], ("sinred", "doble"), espera=4)
    M.ACC["n"] += 1
    if M.sdb(f"sanes?id=eq.{san3}&select=id"):
        M.hallazgo("media", ronda, "San → Borrar", "Borrar el san", "el san se borra", "sigue en la base", "-")
    else:
        M.ACC["bien"] += 1


# ================================================================= miembros
def ronda_miembros(nav, creadas):
    ronda = "miembros"
    Ma = cuenta(creadas, "m", "Marta")
    N = cuenta(creadas, "n", "Nando")
    O = cuenta(creadas, "o", "Olga")
    V = cuenta(creadas, "v", "Vera")
    nombre = f"Miembros {u.CORRIDA[:4]}"
    san = san_api(Ma, nombre, cupo=3)
    clave = (M.sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "").replace("-", "").upper()
    # tres personas entran a la vez por el enlace a un san con lugar para solo dos más
    ps = {}
    for r in (N, O, V):
        ps[r] = u.abrir_contexto(nav, r)
        r.pagina = ps[r]
    for r in (N, O, V):
        intento(ronda, "Invitación", f"{r.nombre} abre el enlace", lambda r=r: (
            u.abrir_app(r, "#/u/" + clave), esperar(ps[r], r"te invitó a formar parte de un san")), r)
    for r in (N, O, V):
        intento(ronda, "Invitación", f"{r.nombre} Aceptar invitación", lambda r=r: tocar(ps[r], r"^Aceptar invitación$"), r)
    for r in (N, O, V):
        intento(ronda, "Invitación", f"{r.nombre} «Sí, entrar» (a la vez)", lambda r=r: tocar(ps[r], r"^Sí, entrar$"), r)
    time.sleep(6)
    act = M.sdb(f"miembros?san_id=eq.{san}&estado=eq.activo&select=id,persona_id")
    M.ACC["n"] += 1
    if len(act) > 3:
        M.hallazgo("alta", ronda, "Invitación", "tres personas entran a la vez a un san con 2 lugares", "no pasar del cupo (3)", f"{len(act)} miembros activos (base)", "-")
    else:
        M.ACC["bien"] += 1
    for r in (N, O, V):
        e, j = M.donde(ps[r])
        M.ACC["n"] += 1
        print(f"      {r.nombre} termina en {sorted(e)}: {j[:80]}", flush=True)
        if e & {"blanco", "entrar", "error"}:
            M.hallazgo("media", ronda, "Invitación", f"{r.nombre} entra a la vez con otras dos", "entra o dice que está completo", f"quedó en {sorted(e)}", M.captura(ps[r], "carrera"))
        else:
            M.ACC["bien"] += 1
    dentro = [r for r in (N, O, V) if any(a["persona_id"] == r.id for a in act)]
    if len(dentro) < 2:
        raise u.Corte("no entraron dos")
    # activar por la API (sorteo + activar) y pagar
    st1, r1 = Ma.rpc("sortear_reparto", p_san=san)
    st2, r2 = Ma.rpc("activar_san", p_san=san)
    print(f"      sortear {st1} {u.msg(r1)[:60] if st1 >= 300 else ''} · activar {st2} {u.msg(r2)[:60] if st2 >= 300 else ''}", flush=True)
    import recorrido as RC
    fe = M.sdb(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n")
    ids = ",".join(f["id"] for f in fe)
    cob = {c["fecha_id"]: c["miembro_id"] for c in M.sdb(f"cobros?fecha_id=in.({ids})&select=fecha_id,miembro_id")}
    mid = {m["persona_id"]: m["id"] for m in M.sdb(f"miembros?san_id=eq.{san}&select=id,persona_id") if m["persona_id"]}
    for r, adj in ((dentro[0], ("jpg", 600, 800, False)), (dentro[1], None)):
        f = next((x for x in fe if cob.get(x["id"]) != mid[r.id]), None)
        if not f:
            continue
        d = date.fromisoformat(f["fecha"][:10])

        def pagar(r=r, adj=adj, f=f, d=d):
            p = u.abrir_contexto(nav, r)
            r.pagina = p
            u.abrir_app(r)
            esperar(p, rf"Hola, {r.nombre}")
            tocar(p, r"^Pagos$")
            p.wait_for_timeout(3000)
            tocar(p, rf"Cuota del \S+ {d.day} {RC.MESES[d.month - 1]}", espera=25)
            esperar(p, r"Pagar mi cuota", espera=20)
            if adj:
                ruta, _ = RC.imagen(p, *adj)
                with p.expect_file_chooser(timeout=15000) as fc:
                    tocar(p, r"^Adjuntar comprobante$", espera=20)
                fc.value.set_files(ruta)
                esperar(p, r"Comprobante listo", espera=40)
            M.accionar(p, r, "doble", r"^Ya pagué$")
            p.wait_for_timeout(1500)
            if not adj and hay(p, r"¿Enviar sin comprobante\?"):
                M.accionar(p, r, "doble", r"^Enviar así$")
            M.revisar(p, r, ronda, "Pagar mi cuota", f"Ya pagué {'con' if adj else 'sin'} comprobante (doble)", "*", "un solo pago enviado", espera=4)
            pg = [x for x in M.sdb(f"pagos?fecha_id=eq.{f['id']}&select=id,de_miembro_id") if x["de_miembro_id"] == mid[r.id]]
            M.ACC["n"] += 1
            if len(pg) != 1:
                M.hallazgo("alta", ronda, "Pagar mi cuota", "Ya pagué (doble)", "un solo pago", f"{len(pg)} pagos (base)", "-")
            else:
                M.ACC["bien"] += 1
        intento(ronda, "Pagar mi cuota", f"{r.nombre} paga", pagar, r)

    # quien cobra manda la comisión («Ya se la envié»)
    for r in dentro:
        f = next((x for x in fe if cob.get(x["id"]) == mid[r.id]), None)
        if not f:
            continue

        def comision(r=r, f=f):
            p = u.abrir_contexto(nav, r)
            r.pagina = p
            u.abrir_app(r)
            esperar(p, rf"Hola, {r.nombre}")
            if not opt(p, r"^Pagos$", 8):
                return novisible("pestaña Pagos")
            p.wait_for_timeout(1500)
            if not opt(p, r"Comisión pendiente de enviar", 8):
                p2 = " | ".join(u.leidos(p))
                return novisible(f"fila «Comisión pendiente» de {r.nombre} (se lee: {p2[:70]})")
            p.wait_for_timeout(1500)
            esperar(p, r"Ya se la envié", espera=10) if False else None
            M.accionar(p, r, "doble", r"^Ya se la envié$")
            M.revisar(p, r, ronda, "Comisión", "enviar la comisión (doble)", "*", "una sola comisión enviada", espera=4)
            pg = [x for x in M.sdb(f"pagos?fecha_id=eq.{f['id']}&tipo=eq.ganancia&select=id")]
            M.ACC["n"] += 1
            if len(pg) > 1:
                M.hallazgo("alta", ronda, "Comisión", "enviar la comisión (doble)", "una sola comisión", f"{len(pg)} (base)", "-")
            else:
                M.ACC["bien"] += 1
        intento(ronda, "Comisión", f"{r.nombre} envía la comisión", comision, r)

    # salir de un san en formación
    san2 = san_api(Ma, f"Salir {u.CORRIDA[:4]}", cupo=3)
    clave2 = (M.sdb(f"sanes?id=eq.{san2}&select=clave") or [{}])[0].get("clave", "")
    st, r = O.rpc("unirse_con_clave", p_clave=clave2, p_numeros=1)
    print(f"      Olga se une al san de salir: {st} {u.msg(r)[:60] if st >= 300 else ''}", flush=True)

    def prep_salir(i):
        p = a_san(nav, O, san2)
        O.pagina = p
        hoja_menu(p)
        tocar(p, r"^Salir de este san$")
        esperar(p, r"¿Salir del san", espera=10)
        return p
    barrido(O, ronda, "San → Salir", "Salir del san", prep_salir, r"^Salir del san$", ["inicio", "san"], ("sinred", "doble"), espera=4)
    est = [(x["estado"]) for x in M.sdb(f"miembros?san_id=eq.{san2}&persona_id=eq.{O.id}&select=estado")]
    print(f"      CONF Salir del san (doble): Olga en la base = {est or 'ya no está'}", flush=True)


# ================================================================= explorador
PELIGRO = re.compile(r"Borrar|Quitar|Salir|Cerrar sesión|Eliminar|Empezar|Sortear|Pagar|Ya pagué|Me llegó|No llegó|Enviar|Confirmar|"
                     r"Aceptar|^Sí|Crear|Reportar|Guardar|Agregar|^Listo|Compartir|Copiar|Cancelar|Recordar|Anotar|Acepto|Adjuntar|Quitar", re.I)


def ronda_explorador(nav, creadas):
    ronda = "explorador"
    E = cuenta(creadas, "e", "Eva")
    san = san_api(E, f"Explora {u.CORRIDA[:4]}")
    rutas = [("Inicio", None), ("Sanes", r"^Sanes$"), ("Pagos", r"^Pagos$"), ("Perfil", r"^Perfil$"), ("San", "san")]
    tocados = set()
    for nombre, tab in rutas:
        def listar():
            p = u.abrir_contexto(nav, E)
            E.pagina = p
            u.abrir_app(E)
            esperar(p, r"Hola, Eva")
            if tab == "san":
                tocar(p, re.escape(nombre_de(san)), espera=15)
                esperar(p, r"Empezar el san|Armar el san", espera=15)
            elif tab:
                tocar(p, tab)
            p.wait_for_timeout(1500)
            return p
        p = intento(ronda, nombre, "abrir la pantalla", listar, E)
        if p is None:
            continue
        nombres = []
        for x in p.evaluate("""() => Array.from(document.querySelectorAll('flt-semantics[role="button"], flt-semantics[role="tab"], flt-semantics[role="link"]'))
                              .map(e => (e.getAttribute('aria-label') || e.textContent || '').trim()).filter(t => t && t.length < 60)"""):
            if x not in nombres and not PELIGRO.search(x):
                nombres.append(x)
        print(f"      {nombre}: {len(nombres)} cosas tocables", flush=True)
        for n in nombres[:10]:
            if (nombre, n) in tocados:
                continue
            tocados.add((nombre, n))
            primera = n.split("\n")[0].strip()

            def una(n=n, primera=primera):
                q = listar()
                if not opt(q, re.escape(primera), 4):
                    return novisible(f"«{primera}» en {nombre}")
                esp = "*"
                M.revisar(q, E, ronda, nombre, f"tocar «{primera[:30]}»", esp, "la pantalla de ese botón, sin error", espera=2)
            intento(ronda, nombre, f"tocar «{primera[:30]}»", una, E)


# ================================================================= tercera tanda
def arbol(p, tope=45):
    """Lo que la semántica deja ver de verdad: rol y etiqueta de cada nodo (para destrabar localizadores)."""
    try:
        v = p.evaluate("""() => Array.from(document.querySelectorAll('flt-semantics')).map(e => {
            const t = (e.getAttribute('aria-label') || e.textContent || '').trim().replace(/\\s+/g, ' ').slice(0, 60);
            return (e.getAttribute('role') || '-') + ':' + t; }).filter(x => x.length > 3)""")
    except Exception as ex:
        return [f"(sin árbol: {u.limpio(ex)})"]
    return v[:tope]


def conexion(p):
    t = " | ".join(u.leidos(p))
    return ("No hay conexión" in t), ("Parece que algo falló" in t)


def de_fecha(san):
    fe = M.sdb(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n")
    ids = ",".join(f["id"] for f in fe)
    cob = {c["fecha_id"]: c["miembro_id"] for c in M.sdb(f"cobros?fecha_id=in.({ids})&select=fecha_id,miembro_id")}
    mid = {m["persona_id"]: m["id"] for m in M.sdb(f"miembros?san_id=eq.{san}&select=id,persona_id") if m["persona_id"]}
    return fe, cob, mid


def pagos_de(fecha, extra=""):
    return M.sdb(f"pagos?fecha_id=eq.{fecha}{extra}&select=id,estado,de_miembro_id,para_miembro_id,tipo,captura_path")


def fila_cuota(p, d):
    import recorrido as RC
    rx = re.compile(rf"Cuota del \S+ {d.day} {RC.MESES[d.month - 1]}")
    for _ in range(40):
        if any(rx.search(x) for x in u.leidos(p)):
            break
        p.wait_for_timeout(500)
    else:
        print(f"      árbol de Pagos (no sale la fila): {arbol(p)}", flush=True)
        raise AssertionError(f"no sale la fila de la cuota del {d.day} {RC.MESES[d.month - 1]}. Se lee: {u.volcado(p, 300)}")
    tocar(p, rx.pattern, espera=10)


def ronda_dinero(nav, creadas):
    ronda = "dinero"
    import recorrido as RC
    P = cuenta(creadas, "d", "Dina")
    Q = cuenta(creadas, "f", "Fito")
    S = cuenta(creadas, "g", "Gabi")
    T = cuenta(creadas, "h", "Hugo")
    nombre = f"Dinero {u.CORRIDA[:4]}"
    san = san_api(P, nombre, cupo=4, primer_pago=(u.hoy_rd() - timedelta(days=21)).isoformat(), ganancia_pct=5)
    clave = (M.sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "")
    for r in (Q, S, T):
        st, x = r.rpc("unirse_con_clave", p_clave=clave, p_numeros=1)
        if st >= 300:
            print(f"      {r.nombre} no pudo unirse: {st} {u.msg(x)[:60]}", flush=True)
    P.rpc("sortear_reparto", p_san=san)
    st, x = P.rpc("activar_san", p_san=san)
    print(f"      activar: {st} {u.msg(x)[:60] if st >= 300 else ''}", flush=True)
    fe, cob, mid = de_fecha(san)
    if len(fe) < 4 or len(mid) < 4:
        novisible(f"san de dinero armado a medias ({len(fe)} fechas, {len(mid)} miembros)")
        raise u.Corte("san de dinero incompleto")
    por_m = {v: k for k, v in cob.items()}
    fp, fq = por_m.get(mid[P.id]), por_m.get(mid[Q.id])
    fd = {f["id"]: f for f in fe}
    print(f"      fechas: {[(f['fecha'][:10], 'P' if cob.get(f['id']) == mid[P.id] else 'Q' if cob.get(f['id']) == mid[Q.id] else 'otro') for f in fe]}", flush=True)
    dia = lambda fid: date.fromisoformat(fd[fid]["fecha"][:10])

    def pagar_ui(r, fid, adj, trav):
        p = u.abrir_contexto(nav, r)
        r.pagina = p
        u.abrir_app(r)
        esperar(p, rf"Hola, {r.nombre}")
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(3000)
        fila_cuota(p, dia(fid))
        esperar(p, r"Pagar mi cuota", espera=20)
        if adj:
            ruta, _ = RC.imagen(p, *adj)
            with p.expect_file_chooser(timeout=15000) as fc:
                tocar(p, r"^Adjuntar comprobante$", espera=20)
            fc.value.set_files(ruta)
            esperar(p, r"Comprobante listo", espera=40)
        con_aviso = not adj and trav == "sinred"   # sin comprobante, el envío de verdad es «Enviar así»
        M.accionar(p, r, "ninguna" if con_aviso else trav, r"^Ya pagué$")
        p.wait_for_timeout(1500)
        if not adj and hay(p, r"¿Enviar sin comprobante\?"):
            M.accionar(p, r, trav if trav in ("doble", "sinred") else "ninguna", r"^Enviar así$")
        etq = f"Ya pagué {'con' if adj else 'sin'} comprobante ({trav})"
        M.revisar(p, r, ronda, "Pagar mi cuota", etq, "*", "un solo pago enviado", espera=3)
        if trav == "sinred":
            nc, fr = conexion(p)
            print(f"      CONF {r.nombre} Ya pagué sin red: «No hay conexión»={nc}, franja={fr}", flush=True)
        mios = [x for x in pagos_de(fid) if x["de_miembro_id"] == mid[r.id] and x["tipo"] == "cuota"]
        M.ACC["n"] += 1
        esperado = 0 if trav == "sinred" else 1
        if len(mios) > 1:
            M.hallazgo("alta", ronda, "Pagar mi cuota", etq, "un solo pago", f"{len(mios)} pagos en la base", "-")
        elif trav in ("ninguna", "doble", "sinred") and len(mios) != esperado:
            M.hallazgo("media", ronda, "Pagar mi cuota", etq, f"{esperado} pago(s) en la base", f"{len(mios)}", "-")
        else:
            M.ACC["bien"] += 1
        return p

    def confirmar_pantalla(r):
        p = u.abrir_contexto(nav, r)
        r.pagina = p
        u.abrir_app(r)
        esperar(p, rf"Hola, {r.nombre}")
        try:
            tocar(p, r"pagos? por confirmar", espera=25)
        except AssertionError:
            print(f"      árbol de Inicio (no sale «por confirmar»): {arbol(p)}", flush=True)
            raise
        esperar(p, r"Confirmar pagos", espera=15)
        p.wait_for_timeout(1500)
        return p

    # --- «Ya pagué» con travesuras: Hugo paga a quien cobra en cada fecha que no es suya
    otras = [f["id"] for f in fe if cob.get(f["id"]) != mid[T.id]]
    orden = [fp] + [x for x in otras if x != fp]
    for fid, trav in zip(orden, ("doble", "atras", "recargar")):
        intento(ronda, "Pagar mi cuota", f"Hugo Ya pagué sin comprobante ({trav})", lambda fid=fid, trav=trav: pagar_ui(T, fid, None, trav), T)
    # Gabi: sin red (no debe quedar ningún pago) y luego con comprobante y doble toque en la fecha de Dina
    f_s = next((x for x in fe if cob.get(x["id"]) != mid[S.id] and x["id"] != fp), None)
    if f_s:
        intento(ronda, "Pagar mi cuota", "Gabi Ya pagué sin red", lambda: pagar_ui(S, f_s["id"], None, "sinred"), S)
    intento(ronda, "Pagar mi cuota", "Gabi Ya pagué con comprobante (doble)", lambda: pagar_ui(S, fp, ("jpg", 600, 800, False), "doble"), S)
    # Fito paga a Dina por la API (para tener un tercer pago)
    if not [x for x in pagos_de(fp) if x["de_miembro_id"] == mid[Q.id]]:
        st, fila = Q.rpc("mis_pagos_de_fecha", p_fecha=fp)
        fila = next((x for x in u.lista(fila) if x.get("para_miembro_id") == mid[P.id]), None)
        if fila:
            Q.rpc("enviar_pago", p_fecha=fp, p_para_miembro=mid[P.id], p_monto=fila["monto"])
    pend = [x for x in pagos_de(fp) if x["estado"] == "enviado"]
    print(f"      pagos a Dina pendientes: {len(pend)} de {len(pagos_de(fp))}", flush=True)

    # --- Dina: Ver comprobante, «No llegó» (sin red, luego de verdad) y «Me llegó» doble
    def ver_comp():
        p = confirmar_pantalla(P)
        if not opt(p, r"^Ver comprobante$", 6, doble=True):
            return novisible("«Ver comprobante» (ningún pago trae comprobante)")
        p.wait_for_timeout(3500)
        M.ACC["n"] += 1
        if "No pudimos abrir el comprobante" in " | ".join(u.leidos(p)):
            M.hallazgo("media", ronda, "Confirmar pagos", "Ver comprobante (doble)", "la imagen carga", "«No pudimos abrir el comprobante.»", M.captura(p, "comp"))
        else:
            M.ACC["bien"] += 1
    intento(ronda, "Confirmar pagos", "Ver comprobante (doble)", ver_comp, P)

    def no_llego():
        for t in ("sinred", "doble"):
            antes = [x["estado"] for x in pagos_de(fp)]
            p = confirmar_pantalla(P)
            tocar(p, r"^No llegó$", espera=15)
            esperar(p, r"¿No te llegó el pago", espera=10)
            n = p.get_by_role("button", name=re.compile(r"^No llegó$")).count()
            if t == "sinred":
                P.contexto.set_offline(True)
                tocar(p, r"^No llegó$", indice=max(n - 1, 0))
                p.wait_for_timeout(2500)
                nc, fr = conexion(p)
                P.contexto.set_offline(False)
                print(f"      CONF Dina «No llegó» sin red: «No hay conexión»={nc}, franja={fr}", flush=True)
                M.revisar(p, P, ronda, "Confirmar pagos", "No llegó (sinred)", "*", "avisa que no hay conexión", espera=1)
            else:
                M.accionar(p, P, "doble", r"^No llegó$") if n <= 1 else (tocar(p, r"^No llegó$", indice=n - 1, doble=True))
                M.revisar(p, P, ronda, "Confirmar pagos", "No llegó (doble)", "*", "un solo pago queda «no llegó»", espera=3)
            despues = [x["estado"] for x in pagos_de(fp)]
            print(f"      No llegó ({t}): estados {antes} → {despues}", flush=True)
            if t == "doble":
                cambiados = sum(1 for a, b in zip(sorted(antes), sorted(despues)) if a != b)
                M.ACC["n"] += 1
                if sorted(antes).count("enviado") - despues.count("enviado") > 1:
                    M.hallazgo("alta", ronda, "Confirmar pagos", "No llegó (doble)", "un solo pago rechazado", f"estados {antes} → {despues}", "-")
                else:
                    M.ACC["bien"] += 1
    intento(ronda, "Confirmar pagos", "No llegó", no_llego, P)

    def me_llego(k):
        n0 = len([x for x in pagos_de(fp) if x["estado"] == "enviado"])
        if n0 == 0:
            return novisible("«Me llegó»: no queda ningún pago por confirmar")
        p = confirmar_pantalla(P)
        M.accionar(p, P, "doble", r"^Me llegó$")
        M.revisar(p, P, ronda, "Confirmar pagos", "Me llegó (doble)", "*", "confirma uno solo", espera=3)
        pg = pagos_de(fp)
        n1 = len([x for x in pg if x["estado"] == "enviado"])
        print(f"      CONF Me llegó (doble) con {n0} pendiente(s): confirmó {n0 - n1} (estados {[x['estado'] for x in pg]})", flush=True)
        M.ACC["n"] += 1
        if n0 - n1 > 1:
            M.hallazgo("media", ronda, "Confirmar pagos", "Me llegó (doble)", "un solo pago confirmado por los dos toques",
                       f"con {n0} pendientes se confirmaron {n0 - n1}: el segundo toque cae en el pago que sube a su lugar", "-")
        else:
            M.ACC["bien"] += 1
    intento(ronda, "Confirmar pagos", "Me llegó (doble)", lambda: me_llego(1), P)

    # --- Fito cobra directo con comisión: le pagan, confirma y manda la comisión
    if fq:
        for r in (S, T, P):
            st, fila = r.rpc("mis_pagos_de_fecha", p_fecha=fq)
            fila = next((x for x in u.lista(fila) if x.get("para_miembro_id") == mid[Q.id]), None)
            if fila:
                r.rpc("enviar_pago", p_fecha=fq, p_para_miembro=mid[Q.id], p_monto=fila["monto"])
        pg = pagos_de(fq, "&tipo=eq.cuota")
        for x in pg[:2]:
            Q.rpc("revisar_pago", p_pago=x["id"], p_estado="confirmado")
        print(f"      pagos a Fito: {[x['estado'] for x in pagos_de(fq)]}", flush=True)

        def no_llego_q():
            p = confirmar_pantalla(Q)
            tocar(p, r"^No llegó$", espera=15)
            esperar(p, r"¿No te llegó el pago", espera=10)
            n = p.get_by_role("button", name=re.compile(r"^No llegó$")).count()
            tocar(p, r"^No llegó$", indice=max(n - 1, 0))
            M.revisar(p, Q, ronda, "Confirmar pagos", "No llegó (quien cobra directo)", "*", "queda «no llegó»", espera=3)
            print(f"      No llegó (Fito): estados {[x['estado'] for x in pagos_de(fq)]}", flush=True)
        intento(ronda, "Confirmar pagos", "No llegó (quien cobra directo)", no_llego_q, Q)

        def comision(via_hoja):
            def f():
                p = a_san(nav, Q, san) if via_hoja else u.abrir_contexto(nav, Q)
                Q.pagina = p
                if via_hoja:
                    opt(p, r"^Cobros$", 4)
                    p.wait_for_timeout(1000)
                    if not opt(p, r"Tu cobro", 8):
                        print(f"      árbol de Cobros: {arbol(p)}", flush=True)
                        return novisible("fila «Tu cobro» de Fito")
                else:
                    u.abrir_app(Q)
                    esperar(p, rf"Hola, {Q.nombre}")
                    tocar(p, r"^Pagos$")
                    p.wait_for_timeout(2000)
                    if not opt(p, r"Comisión pendiente de enviar", 8):
                        print(f"      árbol de Pagos de Fito: {arbol(p)}", flush=True)
                        return novisible("fila «Comisión pendiente de enviar»")
                p.wait_for_timeout(2000)
                t = " | ".join(u.leidos(p))
                if "La comisión" not in t and via_hoja:
                    print(f"      árbol de la hoja de Fito: {arbol(p)}", flush=True)
                    return novisible("bloque «La comisión» en la hoja (con comisión y cobro directo)")
                antes = len(pagos_de(fq, "&tipo=eq.ganancia"))
                M.cerrar_franja(p)
                tocar(p, r"^Ya se la envié$", doble=True)
                for ms in (200, 600, 1500):
                    p.wait_for_timeout(ms)
                    e_, j_ = M.donde(p)
                    print(f"      PANTALLA tras el doble toque (+{ms} ms): {sorted(e_)} · botón «Ya se la envié»={hay(p, 'Ya se la envié')} · {u.volcado(p, 160)}", flush=True)
                M.revisar(p, Q, ronda, "Comisión", f"enviar la comisión (doble, {'hoja' if via_hoja else 'Pagos'})", "*", "una sola comisión", espera=3)
                g = pagos_de(fq, "&tipo=eq.ganancia")
                print(f"      CONF comisión doble ({'hoja' if via_hoja else 'Pagos'}): pagos ganancia {antes} → {len(g)} {[x['estado'] for x in g]}", flush=True)
                M.ACC["n"] += 1
                if not g:   # ¿no se registró el doble toque, o el botón no funciona? un toque normal lo dice
                    try:
                        M.accionar(p, Q, "ninguna", r"^Ya se la envié$")
                        p.wait_for_timeout(3000)
                        g2 = pagos_de(fq, "&tipo=eq.ganancia")
                        print(f"      CONF comisión con UN toque tras el doble sin efecto: pagos ganancia {len(g2)} {[x['estado'] for x in g2]} · botón sigue={hay(p, r'Ya se la envié')}", flush=True)
                    except Exception as ex:
                        print(f"      CONF comisión con un toque: {u.limpio(ex)[:100]}", flush=True)
                    g = pagos_de(fq, "&tipo=eq.ganancia")
                if len(g) > 1:
                    M.hallazgo("alta", ronda, "Comisión", "enviar la comisión (doble)", "un solo pago tipo ganancia", f"{len(g)} en la base", "-")
                elif len(g) == 0:
                    M.hallazgo("media", ronda, "Comisión", "enviar la comisión (doble)", "un pago tipo ganancia", "ninguno en la base", "-")
                else:
                    M.ACC["bien"] += 1
            return f
        intento(ronda, "Cobros → hoja", "La comisión: «Ya se la envié» (doble)", comision(True), Q)
        if not pagos_de(fq, "&tipo=eq.ganancia"):
            intento(ronda, "Pagos", "La comisión desde Pagos (doble)", comision(False), Q)
    else:
        novisible("Fito no cobra en ninguna fecha")


def ronda_webkit(nav, creadas):
    """Evidencia (no suposición) de los dos fallos de WebKit: el campo «Cuota en RD» y «Agregar persona» con doble toque."""
    ronda = "webkit"
    W = cuenta(creadas, "w", "Wanda")
    # 1) el campo de la cuota, igual que lo hace el robot de crear san: primero el nombre y luego la cuota
    p = u.abrir_contexto(nav, W)
    W.pagina = p
    u.abrir_app(W)
    esperar(p, r"Hola, Wanda")
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    for espera in (1500, 2500):
        p.wait_for_timeout(espera)
        M.escribir_libre(p, r"Nombre del san", "Prueba cuota")
        n_ant = len(u.leidos(p))
        try:
            escribir(p, r"Cuota en RD", "1000", espera=8)
            print(f"      CONF campo cuota tras escribir el nombre (espera {espera} ms): escribe bien", flush=True)
            break
        except AssertionError as ex:
            info = p.evaluate("() => { const e = document.activeElement; return e ? [e.tagName, 'value' in e ? e.value : null, (e.getAttribute('aria-label') || '').slice(0, 30)] : null; }")
            print(f"      CONF campo cuota tras escribir el nombre (espera {espera} ms): NO escribe · elemento activo {info} · nodos leídos {n_ant} → {len(u.leidos(p))} · {u.limpio(ex)[:90]}", flush=True)
            print(f"      árbol tras el fallo: {arbol(p, 12)}", flush=True)
    M.ACC["n"] += 1
    M.ACC["bien"] += 1

    # 2) Agregar persona: una vez, doble toque y doble toque «humano» (150 ms entre toques)
    san = san_api(W, f"Webkit {u.CORRIDA[:4]}", cupo=20, primer_pago=u.pn.fecha_en(30))
    for t, nombre in (("ninguna", "Una Vez"), ("cruda", "Cruda Toque"), ("doble", "Doble Toque"), ("lento", "Lento Toque"), ("lento600", "Largo Toque")):
        try:
            p = a_armar(nav, W, san)
            W.pagina = p
            antes = M.quedan(p)
            M.abrir_hoja_agregar(p)
            M.escribir_libre(p, r"^Nombre$", nombre)
            if t in ("cruda", "lento", "lento600"):
                el = p.get_by_role("button", name=re.compile(r"^Agregar$")).first
                el.scroll_into_view_if_needed()
                caja = u.caja_quieta(el)
                x, y = caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2
                for _ in range(1 if t == "cruda" else 2):
                    p.touchscreen.tap(x, y) if u.TACTIL[0] else p.mouse.click(x, y)
                    p.wait_for_timeout(600 if t == "lento600" else 150)
            else:
                M.accionar(p, W, t, r"^Agregar$")
            p.wait_for_timeout(3500)
            hoja = hay(p, r"Agregar y poner otra")
            if hoja:
                opt(p, r"^Cerrar$", 3)
                p.wait_for_timeout(1500)
            e, j = M.donde(p)
            veces = sum(1 for x in u.leidos(p) if nombre in x)
            print(f"      CONF agregar persona ({t}): hoja reabierta tras el toque={hoja} · tras cerrarla: pantalla={sorted(e)} · "
                  f"«{nombre}» aparece ×{veces} en la lista · quedan {antes} → {M.quedan(p)}", flush=True)
            M.ACC["n"] += 1
            M.ACC["bien"] += 1
        except Exception as ex:
            print(f"      CONF agregar persona ({t}): falló {type(ex).__name__} {u.limpio(ex)[:140]}", flush=True)
    # 3) armar hasta «Listo»
    san3 = san_api(W, f"Listo {u.CORRIDA[:4]}", cupo=3, primer_pago=(u.hoy_rd() - timedelta(days=14)).isoformat())
    try:
        armar_hasta_listo(nav, W, san3)
    except Exception as ex:
        print(f"      CONF Armar hasta «Listo» falló: {type(ex).__name__} {u.limpio(ex)[:200]}", flush=True)


def armar_hasta_listo(nav, W, san):
    p = a_armar(nav, W, san)
    W.pagina = p
    for nombre, tel, sin in (("Quique Robot", W.telefono[2:] if getattr(W, "telefono", None) else None, False), ("Rita Robot", None, True)):
        M.abrir_hoja_agregar(p)
        if sin:
            tocar(p, r"La llevo yo", espera=6)
            p.wait_for_timeout(500)
        M.escribir_libre(p, r"^Nombre$", nombre)
        if tel:
            try:
                escribir(p, r"Teléfono", tel, espera=6)
                print("      CONF Armar: el teléfono se escribió bien (con bajada de pantalla)", flush=True)
            except AssertionError as ex:
                print(f"      CONF Armar: el teléfono NO se pudo escribir: {u.limpio(ex)[:100]}", flush=True)
        vals = p.evaluate("() => Array.from(document.querySelectorAll('input,textarea')).map(e => (e.getAttribute('aria-label') || '').slice(0, 14) + '=' + (e.type === 'tel' || /fono/i.test(e.getAttribute('aria-label') || '') ? '(tel,' + e.value.length + ' dígitos)' : e.value.slice(0, 14)))")
        print(f"      CONF Armar {nombre}: campos antes de «Agregar»: {vals}", flush=True)
        tocar(p, r"^Agregar$")
        p.wait_for_timeout(2500)
        print(f"      CONF Armar {nombre}: tras «Agregar» se lee: {u.volcado(p, 420)}", flush=True)
        if hay(p, r"Agregar y poner otra") or hay(p, r"¿Qué turno pidió"):
            tocar(p, r"^Agregar$")
            p.wait_for_timeout(2500)
            print(f"      CONF Armar {nombre}: SEGUNDO toque en «Agregar» → hoja abierta={hay(p, '¿Qué turno pidió')} · quedan={M.quedan(p)}", flush=True)
    t = " | ".join(u.leidos(p))
    print(f"      CONF Armar ({u.NAVEGADOR}): quedan={M.quedan(p)} · botón «Listo» presente={p.get_by_role('button', name=re.compile(r'^Listo$')).count()} · {u.volcado(p, 260)}", flush=True)
    print(f"      CONF Armar botones: {u.botones(p)[:300]}", flush=True)
    ok = opt(p, r"^Listo$", 5)
    p.wait_for_timeout(3000)
    e_, j_ = M.donde(p)
    print(f"      CONF Armar «Listo» tocado={ok} → {sorted(e_)} · {j_[:80]} · miembros en la base={len(M.sdb(f'miembros?san_id=eq.{san}&select=id'))}", flush=True)


def ronda_recordar(nav, creadas):
    ronda = "recordar"
    P = cuenta(creadas, "k", "Karla")
    Q = cuenta(creadas, "l", "Lola")
    S = cuenta(creadas, "i", "Irma")
    for gracia, etq in ((0, "sin días de gracia"), (5, "con 5 días de gracia")):
        nombre = f"Recuerda{gracia} {u.CORRIDA[:4]}"
        pp = (u.hoy_rd() - timedelta(days=14 if gracia == 0 else 2)).isoformat()
        try:
            san = san_api(P, nombre, cupo=3, primer_pago=pp, gracia_dias=gracia, ganancia_pct=0)
        except Exception as ex:
            novisible(f"san {etq} ({str(ex)[:70]})")
            continue
        clave = (M.sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "")
        for r in (Q, S):
            r.rpc("unirse_con_clave", p_clave=clave, p_numeros=1)
        P.rpc("sortear_reparto", p_san=san)
        st, x = P.rpc("activar_san", p_san=san)
        fe, cob, mid = de_fecha(san)
        por_m = {v: k for k, v in cob.items()}
        # la fecha más antigua que cobra Lola (cobra directo): ahí se recuerda a quien no ha pagado
        fq = por_m.get(mid.get(Q.id))
        print(f"      recordar {etq}: activar {st} · fecha de Lola {fq and fq[:4]}", flush=True)
        if not fq:
            novisible(f"Lola no cobra en el san {etq}")
            continue

        def uno(travs=("doble",)):
            p = a_san(nav, Q, san)
            Q.pagina = p
            opt(p, r"^Cobros$", 4)
            p.wait_for_timeout(1000)
            if not opt(p, r"Tu cobro", 8):
                print(f"      árbol de Cobros: {arbol(p)}", flush=True)
                return novisible(f"fila «Tu cobro» ({etq})")
            p.wait_for_timeout(2000)
            t = " | ".join(u.leidos(p))
            n_btn = p.get_by_role("button", name=re.compile(r"^Recordarle$")).count()
            print(f"      CONF «Recordarle» {etq}: botones={n_btn} · {u.volcado(p, 330)}", flush=True)
            if n_btn == 0:
                return novisible(f"«Recordarle» {etq} (no hay botón: ver el texto de arriba)")
            antes = len(M.sdb(f"recordatorios_pago?fecha_id=eq.{fq}&select=id"))
            M.accionar(p, Q, "doble", r"^Recordarle$")
            M.revisar(p, Q, ronda, "Cobros → hoja", f"Recordarle (doble, {etq})", "*", "un solo recordatorio", espera=3)
            rec = M.sdb(f"recordatorios_pago?fecha_id=eq.{fq}&select=id,de_miembro_id")
            por = {}
            for x in rec:
                por[x["de_miembro_id"]] = por.get(x["de_miembro_id"], 0) + 1
            print(f"      CONF Recordarle (doble) {etq}: recordatorios {antes} → {len(rec)} por persona {list(por.values())}", flush=True)
            M.ACC["n"] += 1
            if any(v > 1 for v in por.values()):
                M.hallazgo("alta", ronda, "Cobros → hoja", f"Recordarle (doble, {etq})", "un solo recordatorio por persona", f"{por}", "-")
            elif len(rec) == antes:
                M.hallazgo("media", ronda, "Cobros → hoja", f"Recordarle (doble, {etq})", "queda un recordatorio", "ninguno en la base", "-")
            else:
                M.ACC["bien"] += 1
        intento(ronda, "Cobros → hoja", f"Recordarle {etq}", uno, Q)


def ronda_recarga(nav, creadas):
    """0.22.12: recargar en Armar, recargar en el paso 2 del asistente, quitar persona sin red y salir de Armar."""
    ronda = "recarga"
    C = cuenta(creadas, "j", "Julia")
    san = san_api(C, f"Recarga {u.CORRIDA[:4]}", cupo=20, primer_pago=u.pn.fecha_en(30))
    p = a_armar(nav, C, san)
    C.pagina = p
    p.reload()
    p.wait_for_timeout(6000)
    e, j = M.donde(p)
    print(f"      CONF (1) recargar en Armar: queda en {sorted(e)} · «Armar el san»={hay(p, 'Armar el san')} · {j[:80]}", flush=True)
    # (2) paso 2 del asistente con lo escrito
    p = u.abrir_contexto(nav, C)
    C.pagina = p
    u.abrir_app(C)
    esperar(p, r"Hola, Julia")
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    p.wait_for_timeout(1500)
    M.escribir_libre(p, r"Nombre del san", f"Paso2 {u.CORRIDA[:3]}")
    escribir(p, r"Cuota en RD", "1234")
    for _ in range(4):
        if hay(p, r"Paso 2 de 3"):
            break
        opt(p, r"^Seguir$", 5)
        p.wait_for_timeout(1200)
    print(f"      CONF (2) antes de recargar: {'Paso 2 de 3' if hay(p, 'Paso 2 de 3') else 'no se llegó al paso 2'}", flush=True)
    p.reload()
    p.wait_for_timeout(6000)
    e, j = M.donde(p)
    paso = re.search(r"Paso \d de 3", " | ".join(u.leidos(p)))
    print(f"      CONF (2) recargar en el paso 2: queda en {sorted(e)} · {paso.group(0) if paso else 'sin «Paso N de 3»'} · {j[:80]}", flush=True)
    # (3) quitar persona sin red y salir de Armar
    p = a_armar(nav, C, san)
    C.pagina = p
    M.abrir_hoja_agregar(p)
    M.escribir_libre(p, r"^Nombre$", "Quitar Sin Red")
    tocar(p, r"^Agregar$")
    p.wait_for_timeout(2500)
    p.get_by_text(re.compile(r"Quitar Sin Red")).first.click(force=True)
    esperar(p, r"Quitar del san", espera=10)
    C.contexto.set_offline(True)
    tocar(p, r"^Quitar del san$")
    p.wait_for_timeout(2500)
    nc, fr = conexion(p)
    C.contexto.set_offline(False)
    print(f"      CONF (3) quitar sin red: «No hay conexión»={nc} · franja={fr} · sigue en la lista={hay(p, 'Quitar Sin Red')}", flush=True)
    if not opt(p, r"^Volver$", 5):
        p.go_back()
    p.wait_for_timeout(2500)
    e, j = M.donde(p)
    t = " | ".join(u.leidos(p))
    aviso = bool(re.search(r"no se guard|sin guardar|¿Salir|Salir sin|Descartar|Seguir armando", t, re.I))
    print(f"      CONF (3) salir de Armar tras quitar sin red: pantalla {sorted(e)} · ¿avisa que no se guardó?={aviso} · {j[:120]}", flush=True)
    if aviso:
        opt(p, r"Seguir armando|Quedarme|Cancelar", 3)


def ronda_confirmaciones(nav, creadas):
    ronda = "confirmaciones"
    C = cuenta(creadas, "c", "Cleo")
    from urllib.parse import quote
    # (a1) crear san sin red
    p = u.abrir_contexto(nav, C)
    C.pagina = p
    u.abrir_app(C)
    esperar(p, r"Hola, Cleo")
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    p.wait_for_timeout(1500)
    M.escribir_libre(p, r"Nombre del san", f"SinRed {u.CORRIDA[:4]}")
    escribir_ok = True
    try:
        escribir(p, r"Cuota en RD", "1000")
    except AssertionError as ex:
        escribir_ok = False
        print(f"      CONF no se pudo escribir la cuota ({u.limpio(ex)[:80]})", flush=True)
    for _ in range(8):
        tocar(p, r"^Menos$")
        p.wait_for_timeout(150)
    for _ in range(4):
        if p.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
            break
        opt(p, r"^Seguir$", 5)
        p.wait_for_timeout(1000)
    if p.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
        C.contexto.set_offline(True)
        tocar(p, r"^Crear san$")
        p.wait_for_timeout(2500)
        nc, fr = conexion(p)
        C.contexto.set_offline(False)
        n = len(M.sdb(f"sanes?organizadora_id=eq.{C.id}&select=id"))
        print(f"      CONF (a) crear san sin red: «No hay conexión»={nc}, franja={fr}, sanes en la base={n}", flush=True)
    else:
        print(f"      CONF (a) crear san sin red: no se llegó al botón «Crear san» ({sorted(M.donde(p)[0])})", flush=True)
    # (a2, b, c) agregar, quitar sin red y recargar, en un san de armar
    san = san_api(C, f"Conf {u.CORRIDA[:4]}", cupo=20, primer_pago=u.pn.fecha_en(30))
    p = a_armar(nav, C, san)
    C.pagina = p
    M.abrir_hoja_agregar(p)
    M.escribir_libre(p, r"^Nombre$", "Sin Red Uno")
    C.contexto.set_offline(True)
    tocar(p, r"^Agregar$")
    p.wait_for_timeout(2500)
    nc, fr = conexion(p)
    C.contexto.set_offline(False)
    n = len(M.sdb(f"miembros?san_id=eq.{san}&nombre=eq.{quote('Sin Red Uno')}&select=id"))
    print(f"      CONF (a) agregar persona sin red: «No hay conexión»={nc}, franja={fr}, en la base ×{n}", flush=True)
    # ahora sí (con red) se agrega otra para poder quitarla
    p = a_armar(nav, C, san)
    C.pagina = p
    M.abrir_hoja_agregar(p)
    M.escribir_libre(p, r"^Nombre$", "Sin Red Uno")
    tocar(p, r"^Agregar$")
    p.wait_for_timeout(3000)
    p = a_armar(nav, C, san)
    C.pagina = p
    if not hay(p, r"Sin Red Uno"):
        print("      CONF (b) quitar persona sin red: no hay persona que quitar", flush=True)
    else:
        antes = M.quedan(p)
        p.get_by_text(re.compile(r"Sin Red Uno")).first.click(force=True)
        esperar(p, r"Quitar del san", espera=10)
        C.contexto.set_offline(True)
        tocar(p, r"^Quitar del san$")
        p.wait_for_timeout(2500)
        nc, fr = conexion(p)
        C.contexto.set_offline(False)
        en_lista = hay(p, r"Sin Red Uno")
        n = len(M.sdb(f"miembros?san_id=eq.{san}&nombre=eq.{quote('Sin Red Uno')}&select=id"))
        print(f"      CONF (b) quitar persona sin red: «No hay conexión»={nc}, franja={fr}, sigue en la pantalla={en_lista}, "
              f"sigue en la base={n == 1}, quedan antes={antes}", flush=True)
    # (c) recargar a mitad
    for donde_, prep in (("hoja Agregar persona abierta", lambda p: M.abrir_hoja_agregar(p)), ("pantalla Armar", lambda p: None)):
        p = a_armar(nav, C, san)
        C.pagina = p
        prep(p)
        p.reload()
        p.wait_for_timeout(5000)
        try:
            u.abrir_app(C) if False else None
        except Exception:
            pass
        e, j = M.donde(p)
        print(f"      CONF (c) recargar con {donde_}: queda en {sorted(e)} · {j[:70]}", flush=True)
    M.ACC["n"] += 1
    M.ACC["bien"] += 1


# ================================================================= ROBOTS 5: ronda `nuevo` (0.25.0)
def san_listo(owner, otros, nombre, dias_primero, cupo=None, **extra):
    """Un san por la API, con `otros` dentro, sorteado y activo. Devuelve (san, fechas, cobros, miembros)."""
    cupo = cupo or len(otros) + 1
    extra.setdefault("ganancia_pct", 0)
    san = san_api(owner, nombre, cupo=cupo, primer_pago=(u.hoy_rd() + timedelta(days=dias_primero)).isoformat(), **extra)
    clave = (M.sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "")
    for r in otros:
        st, x = r.rpc("unirse_con_clave", p_clave=clave, p_numeros=1)
        if st >= 300:
            print(f"      {r.nombre} no pudo unirse: {st} {u.msg(x)[:60]}", flush=True)
    owner.rpc("sortear_reparto", p_san=san)
    st, x = owner.rpc("activar_san", p_san=san)
    if st >= 300:
        print(f"      activar_san: {st} {u.msg(x)[:60]}", flush=True)
    return (san,) + de_fecha(san)


def leer_portapapeles(p):
    try:
        return p.evaluate("() => navigator.clipboard.readText()")
    except Exception as ex:
        return "(no se pudo leer: " + u.limpio(ex)[:60] + ")"


def valores_de_campos(p):
    try:
        return p.evaluate("() => Array.from(document.querySelectorAll('input,textarea')).map(e => (e.getAttribute('aria-label') || '').slice(0, 24) + '=' + e.value)")
    except Exception:
        return []


def clave_de(san):
    return (M.sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "")


def ronda_nuevo(nav, creadas):
    ronda = "nuevo"
    import recorrido as RC
    O = cuenta(creadas, "o", "Omar")
    A = cuenta(creadas, "a", "Ana")
    B = cuenta(creadas, "b", "Beto")
    C = cuenta(creadas, "c", "Cami")

    def permisos(r):
        try:
            r.contexto.grant_permissions(["clipboard-read", "clipboard-write"])
        except Exception:
            pass

    # ------------------------------------------------ 1. llenar con enlace
    def llenar_con(trav, boton, esperada, etiqueta):
        nombre = f"Llenar{trav[:2]}{boton[:2]} {u.CORRIDA[:3]}"

        def f():
            p = M.crear_san_ui(nav, O, nombre, "ninguna", ronda, llenar=None)
            O.pagina = p
            permisos(O)
            M.accionar(p, O, trav, boton)
            M.revisar(p, O, ronda, "¿Cómo vas a llenar tu san?", f"«{etiqueta}» ({trav})", esperada, "abre lo que dice", espera=3)
            return p
        return intento(ronda, "¿Cómo vas a llenar tu san?", f"«{etiqueta}» ({trav})", f, O)

    llenar_con("atras", r"^Las agrego yo", "*", "Las agrego yo")
    llenar_con("recargar", r"^Con un enlace", "*", "Con un enlace")
    llenar_con("doble", r"^Las agrego yo", ["armar"], "Las agrego yo")
    p = llenar_con("doble", r"^Con un enlace", ["invita-enlace"], "Con un enlace")
    san_e = None
    ultimo = M.sdb(f"sanes?organizadora_id=eq.{O.id}&select=id,nombre,entran_solos&order=creado.desc&limit=1")
    if ultimo:
        san_e = ultimo[0]["id"]
        M.ACC["n"] += 1
        if ultimo[0].get("entran_solos"):
            M.ACC["bien"] += 1
        else:
            M.hallazgo("media", ronda, "Invita con el enlace", "«Con un enlace»", "queda encendida la entrada por enlace", "entran_solos=false en la base", "-")
    if san_e and p is not None and "invita-enlace" in M.donde(p)[0]:
        clave = clave_de(san_e)
        cn = clave.replace("-", "").upper()
        ctx = O.contexto
        abiertas = []
        try:
            ctx.route(re.compile(r"https://wa\.me/.*"), lambda r: r.fulfill(status=200, content_type="text/html", body="ok"))
            ctx.on("page", lambda pg: abiertas.append(pg))
        except Exception as ex:
            print(f"      (no se pudo vigilar las ventanas: {u.limpio(ex)[:60]})", flush=True)

        def whatsapp():
            M.accionar(p, O, "doble", r"^Enviar por WhatsApp$")
            p.wait_for_timeout(3000)
            urls = [pg.url for pg in abiertas]
            print(f"      CONF «Enviar por WhatsApp» (doble) abrió {len(urls)} ventana(s): {[x[:110] for x in urls]}", flush=True)
            M.ACC["n"] += 1
            wa = [x for x in urls if "wa.me" in x]
            from urllib.parse import unquote
            if not wa:
                M.hallazgo("media", ronda, "Invita con el enlace", "Enviar por WhatsApp (doble)", "se abre una URL de wa.me", f"ventanas: {urls[:2]}", "-")
            elif not wa[0].startswith("https://wa.me/?text=") or cn not in unquote(wa[0]):
                M.hallazgo("media", ronda, "Invita con el enlace", "Enviar por WhatsApp", "URL «https://wa.me/?text=» con el enlace del san", f"{unquote(wa[0])[:120]}", "-")
            elif len(wa) > 1:
                M.hallazgo("media", ronda, "Invita con el enlace", "Enviar por WhatsApp (doble)", "una sola ventana", f"{len(wa)} ventanas", "-")
            else:
                M.ACC["bien"] += 1
            for pg in abiertas:
                try:
                    pg.close()
                except Exception:
                    pass
        intento(ronda, "Invita con el enlace", "Enviar por WhatsApp (doble)", whatsapp, O)

        def copiar():
            M.accionar(p, O, "doble", r"^Copiar el enlace$")
            p.wait_for_timeout(1000)
            t = leer_portapapeles(p)
            M.ACC["n"] += 1
            if cn in t.replace("-", "").upper():
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Invita con el enlace", "Copiar el enlace (doble)", "el portapapeles trae el enlace", f"trae: {t[:80]}", "-")
        intento(ronda, "Invita con el enlace", "Copiar el enlace (doble)", copiar, O)

        # un segundo robot entra con el enlace (con doble toque en «Sí, entrar»)
        def entra():
            pa = u.abrir_contexto(nav, A)
            A.pagina = pa
            u.abrir_app(A, "#/u/" + cn)
            esperar(pa, r"te invitó a formar parte de un san", espera=20)
            tocar(pa, r"^Aceptar invitación$")
            M.accionar(pa, A, "doble", r"^Sí, entrar$")
            pa.wait_for_timeout(5000)
            e, j = M.donde(pa)
            mm = M.sdb(f"miembros?san_id=eq.{san_e}&persona_id=eq.{A.id}&select=estado")
            M.ACC["n"] += 1
            print(f"      CONF Ana entra por el enlace: base={[x['estado'] for x in mm]} · pantalla={sorted(e)} · {j[:70]}", flush=True)
            if len(mm) == 1 and mm[0]["estado"] == "activo" and not (e & {"blanco", "entrar", "error"}):
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Invitación", "entrar con el enlace (doble en «Sí, entrar»)", "queda en el san, una sola vez",
                           f"base={mm} pantalla={sorted(e)}", M.captura(pa, "enlace"))
        intento(ronda, "Invitación", "entrar con el enlace", entra, A)

        def aviso_org():
            st, r = O.rpc("mis_avisos")
            ls = u.lista(r) if st < 300 else []
            txt = [str(x.get("texto") or x.get("mensaje") or x)[:80] for x in ls]
            hay_a = [t for t in txt if "Ana" in t]
            pa = u.abrir_contexto(nav, O)
            O.pagina = pa
            u.abrir_app(O)
            esperar(pa, r"Hola, Omar")
            campana = [x for x in u.leidos(pa) if x.startswith("Avisos")]
            print(f"      CONF aviso al organizador: {hay_a[:2]} · campana={campana[:1]}", flush=True)
            M.ACC["n"] += 1
            if hay_a:
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Avisos", "alguien entra por el enlace", "le llega un aviso a quien organiza", f"avisos: {txt[:3]}", "-")
        intento(ronda, "Avisos", "aviso de que alguien entró", aviso_org, O)

    # ------------------------------------------------ 2. calculadora
    def calc_desde(origen, trav):
        def f():
            p = u.abrir_contexto(nav, C)
            C.pagina = p
            u.abrir_app(C)
            esperar(p, r"Hola, Cami")
            if origen == "Nuevo san":
                tocar(p, r"^Nuevo san$")
                tocar(p, r"Crear un san")
                p.wait_for_timeout(1500)
                tocar(p, r"Abre la calculadora", espera=10)
            else:
                tocar(p, r"^Calculadora", espera=10)
            esperar(p, r"Calculadora de san", espera=12)
            tocar(p, r"^Semanal$")
            p.wait_for_timeout(800)
            t = " | ".join(u.leidos(p))
            M.ACC["n"] += 1
            if "RD$10,000" in t and "RD$9,000" in t and "En cada fecha se recoge" in t and "Quien cobra recibe" in t:
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Calculadora", f"10 × RD$1,000 semanal 0 % (desde {origen})", "«se recoge» RD$10,000 y «cobra recibe» RD$9,000", u.volcado(p, 200), M.captura(p, "calc"))
            if trav == "ninguna":
                return
            M.accionar(p, C, trav, r"^Crear un san con estos datos$")
            M.revisar(p, C, ronda, "Calculadora → Nuevo san", f"Crear un san con estos datos ({trav}, desde {origen})", "*", "abre «Nuevo san» con 10 y 1,000", espera=3)
            vals = []
            try:
                for et in ("Cuota en RD", "Nombre del san"):
                    c = p.get_by_role("textbox", name=re.compile(et))
                    if c.count():
                        c.first.click(force=True)
                        p.wait_for_timeout(400)
                        vals.append(et + "=" + str(p.evaluate("() => document.activeElement && document.activeElement.value")))
            except Exception as ex:
                vals.append("(sin leer: " + u.limpio(ex)[:50] + ")")
            vals.append("texto=" + " / ".join(x for x in u.leidos(p) if re.search(r"\b10\b", x))[:60])
            e, j = M.donde(p)
            print(f"      CONF calculadora → Nuevo san ({trav}, desde {origen}): {sorted(e)} · campos {vals[:4]}", flush=True)
            M.ACC["n"] += 1
            sin = [re.sub(r"[^\d]", "", v.split("=", 1)[-1]) for v in vals[:1]] + (["10"] if len(vals) > 1 and vals[-1] != "texto=" else [])
            if trav == "doble" and "asistente" in e:
                p.go_back()
                p.wait_for_timeout(1500)
                if "asistente" in M.donde(p)[0]:
                    M.hallazgo("media", ronda, "Calculadora → Nuevo san", "Crear un san con estos datos (doble)", "una sola pantalla «Nuevo san»", "atrás sigue en «Nuevo san»", M.captura(p, "calc-doble"))
                    return
            if "asistente" in e and not ("10" in sin and "1000" in sin):
                M.hallazgo("media", ronda, "Calculadora → Nuevo san", f"Crear un san con estos datos ({trav})", "Nuevo san trae 10 y 1,000", f"campos {vals[:4]}", M.captura(p, "calc-campos"))
            else:
                M.ACC["bien"] += 1
        return f
    intento(ronda, "Calculadora", "desde Inicio", calc_desde("Inicio", "ninguna"), C)
    intento(ronda, "Calculadora", "desde Nuevo san", calc_desde("Nuevo san", "ninguna"), C)
    for t in ("doble", "atras", "recargar"):
        intento(ronda, "Calculadora", f"Crear un san con estos datos ({t})", calc_desde("Inicio", t), C)

    # ------------------------------------------------ 3. recibo
    nombre_r = f"Recibo {u.CORRIDA[:4]}"
    san_r, fe_r, cob_r, mid_r = san_listo(O, [A, B], nombre_r, -14)
    robot_de = {mid_r.get(r.id): r for r in (O, A, B)}
    fr = next((f for f in fe_r if cob_r.get(f["id"]) != mid_r.get(A.id)), None)
    if fr and len(mid_r) == 3:
        cobra = robot_de[cob_r[fr["id"]]]
        st, fila = A.rpc("mis_pagos_de_fecha", p_fecha=fr["id"])
        fila = next((x for x in u.lista(fila) if x.get("para_miembro_id") == cob_r[fr["id"]]), None)
        if fila:
            st, pid = A.rpc("enviar_pago", p_fecha=fr["id"], p_para_miembro=cob_r[fr["id"]], p_monto=fila["monto"])
            for x in pagos_de(fr["id"]):
                if x["de_miembro_id"] == mid_r[A.id]:
                    cobra.rpc("revisar_pago", p_pago=x["id"], p_estado="confirmado")

        def recibo_cobrador():
            p = a_san(nav, cobra, san_r)
            cobra.pagina = p
            permisos(cobra)
            opt(p, r"^Cobros$", 4)
            p.wait_for_timeout(1200)
            if not opt(p, r"Tu cobro", 8):
                return novisible("fila «Tu cobro» de quien cobra")
            p.wait_for_timeout(2000)
            if not opt(p, r"^Ver recibo$", 8):
                print(f"      árbol de la hoja del cobro: {arbol(p)}", flush=True)
                return M.hallazgo("media", ronda, "Tu cobro", "Ver recibo (quien cobra)", "sale «Ver recibo» junto al pago confirmado", u.volcado(p, 160), M.captura(p, "recibo"))
            p.wait_for_timeout(1500)
            t = " | ".join(u.leidos(p))
            M.ACC["n"] += 1
            falta = [x for x in (r"Recibo N\.º [0-9A-F]+", re.escape(nombre_r), "Ana", r"RD\$1,000") if not re.search(x, t)]
            print(f"      CONF hoja del recibo (quien cobra): {t[:230]}", flush=True)
            if falta:
                M.hallazgo("media", ronda, "Ver recibo", "abrir la hoja del recibo", "trae N.º, san, quién pagó a quién y monto", f"falta {falta}: {t[:100]}", M.captura(p, "recibo"))
            else:
                M.ACC["bien"] += 1
            M.accionar(p, cobra, "doble", r"^Copiar$")
            p.wait_for_timeout(1000)
            cp = leer_portapapeles(p)
            M.ACC["n"] += 1
            print(f"      CONF Copiar recibo: {cp[:160]!r}", flush=True)
            num = re.search(r"Recibo N\.º ([0-9A-F]+)", t)
            if cp.startswith("(no se pudo"):
                novisible("leer el portapapeles de «Copiar» recibo (el navegador no deja leerlo)")
            elif num and num.group(1) in cp and nombre_r in cp and "1,000" in cp:
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Ver recibo", "Copiar (doble)", "copia el texto del recibo", f"copió: {cp[:90]}", "-")
        intento(ronda, "Ver recibo", "Ver recibo y Copiar (quien cobra)", recibo_cobrador, cobra)

        # quien pagó lo ve en «Pagar mi cuota» cuando todavía le queda otra parte de esa fecha: un san por números con dos cobradores por fecha
        try:
            san_p, fe_p, cob_p, mid_p = san_listo(O, [A, B, C], f"ReciboP {u.CORRIDA[:3]}", -14, cupo=4, modalidad="por_numeros",
                                                 numeros_por_fecha=2, tope_por_persona=2, ganancia_pct=0)
        except Exception as ex:
            san_p = None
            novisible(f"recibo de quien pagó (no se pudo armar el san por números: {str(ex)[:70]})")
        if san_p:
            cobs = M.sdb(f"cobros?fecha_id=in.({','.join(f['id'] for f in fe_p)})&select=fecha_id,miembro_id")
            robot_p = {v: k for k, v in {r: mid_p.get(r.id) for r in (O, A, B, C)}.items()}
            elegido = None
            for f in fe_p:
                cs = {x["miembro_id"] for x in cobs if x["fecha_id"] == f["id"]}
                if len(cs) == 2 and mid_p.get(A.id) not in cs:
                    elegido = (f, sorted(cs))
                    break
            print(f"      recibo de quien pagó: fechas {len(fe_p)} · cobradores por fecha {[len({x['miembro_id'] for x in cobs if x['fecha_id'] == f['id']}) for f in fe_p]}", flush=True)
            if elegido:
                f, cs = elegido
                st, filas = A.rpc("mis_pagos_de_fecha", p_fecha=f["id"])
                filas = u.lista(filas)
                if filas:
                    x0 = filas[0]
                    A.rpc("enviar_pago", p_fecha=f["id"], p_para_miembro=x0["para_miembro_id"], p_monto=x0["monto"])
                    rc = robot_p.get(x0["para_miembro_id"])
                    for x in pagos_de(f["id"]):
                        if x["de_miembro_id"] == mid_p[A.id] and rc:
                            rc.rpc("revisar_pago", p_pago=x["id"], p_estado="confirmado")

                    def recibo_pagador():
                        p = u.abrir_contexto(nav, A)
                        A.pagina = p
                        permisos(A)
                        u.abrir_app(A)
                        esperar(p, r"Hola, Ana")
                        tocar(p, r"^Pagos$")
                        p.wait_for_timeout(2500)
                        fila_cuota(p, date.fromisoformat(f["fecha"][:10]))
                        esperar(p, r"Pagar mi cuota", espera=20)
                        if not opt(p, r"^Ver recibo$", 8):
                            print(f"      árbol de Pagar mi cuota: {arbol(p)}", flush=True)
                            return M.hallazgo("media", ronda, "Pagar mi cuota", "Ver recibo (quien pagó)", "sale «Ver recibo» tras confirmar el pago", u.volcado(p, 160), M.captura(p, "recibo-pagador"))
                        p.wait_for_timeout(1500)
                        t = " | ".join(u.leidos(p))
                        print(f"      CONF hoja del recibo (quien pagó): {t[:230]}", flush=True)
                        M.ACC["n"] += 1
                        falta = [x for x in (r"Recibo N\.º [0-9A-F]+", "ReciboP", "Ana", r"RD\$") if not re.search(x, t)]
                        if falta:
                            M.hallazgo("media", ronda, "Ver recibo", "hoja del recibo (quien pagó)", "trae N.º, san, quién pagó a quién y monto", f"falta {falta}: {t[:100]}", M.captura(p, "recibo-pagador"))
                        else:
                            M.ACC["bien"] += 1
                        for tr in ("doble",):
                            M.accionar(p, A, tr, r"^Copiar$")
                            p.wait_for_timeout(800)
                            print(f"      CONF Copiar recibo (quien pagó): {leer_portapapeles(p)[:120]!r}", flush=True)
                    intento(ronda, "Ver recibo", "Ver recibo (quien pagó)", recibo_pagador, A)
                else:
                    novisible("recibo de quien pagó: Ana no tiene pagos que hacer en esa fecha")
            else:
                novisible("recibo de quien pagó: ninguna fecha con dos cobradores")
    else:
        novisible("recibo: no se armó el san (menos de 3 miembros)")

    # ------------------------------------------------ 4. cambio de turno
    nombre_c = f"Cambio {u.CORRIDA[:4]}"
    san_c, fe_c, cob_c, mid_c = san_listo(O, [A, B], nombre_c, 7)
    if len(mid_c) == 3 and len(fe_c) == 3:
        mA, mB, mO = mid_c[A.id], mid_c[B.id], mid_c[O.id]
        dueno_de = lambda: {cob_c_.get("fecha_id"): cob_c_.get("miembro_id") for cob_c_ in M.sdb(f"cobros?fecha_id=in.({','.join(f['id'] for f in fe_c)})&select=fecha_id,miembro_id")}
        ini = dueno_de()
        fa = next(k for k, v in ini.items() if v == mA)
        fb = next(k for k, v in ini.items() if v == mB)
        cambios = lambda: M.sdb(f"cambios_turno?san_id=eq.{san_c}&select=id,estado")
        print(f"      cambio de turno: Ana cobra {fa[:4]} y Beto {fb[:4]}", flush=True)

        def pide():
            p = a_san(nav, A, san_c)
            A.pagina = p
            hoja_menu(p)
            tocar(p, r"^Cambiar de turno$")
            esperar(p, r"Cambiar tu turno", espera=10)
            tocar(p, r"Beto[^|]* · ", espera=10)
            esperar(p, r"Pedir el cambio", espera=8)
            M.accionar(p, A, "doble", r"^Pedir el cambio$")
            M.revisar(p, A, ronda, "Cambiar tu turno", "Pedir el cambio (doble)", "*", "un solo pedido", espera=3)
            cs = cambios()
            M.ACC["n"] += 1
            print(f"      CONF pedir el cambio (doble): {[x['estado'] for x in cs]}", flush=True)
            if len(cs) == 1 and cs[0]["estado"] == "pedido":
                M.ACC["bien"] += 1
            else:
                M.hallazgo("alta" if len(cs) > 1 else "media", ronda, "Cambiar tu turno", "Pedir el cambio (doble)", "un solo cambio «pedido»", f"{[x['estado'] for x in cs]}", "-")
        intento(ronda, "Cambiar tu turno", "A pide el cambio", pide, A)

        def tarjeta(r, texto_boton, dialogo, esperado, accion, travesura="doble"):
            previos = {}
            for x in cambios():
                previos[x["estado"]] = previos.get(x["estado"], 0) + 1
            p = a_san(nav, r, san_c)
            r.pagina = p
            try:
                esperar(p, texto_boton, espera=15)
            except AssertionError:
                print(f"      árbol del san ({r.nombre}, sin el botón {texto_boton}): {arbol(p)}", flush=True)
                raise
            print(f"      CONF tarjeta «Cambios de turno» de {r.nombre}: {[x[:90] for x in u.leidos(p) if 'cambiar' in x.lower() or 'turno' in x.lower()][:3]}", flush=True)
            tocar(p, texto_boton, espera=8)
            if dialogo:
                esperar(p, dialogo, espera=8)
                M.accionar(p, r, travesura, texto_boton)
            M.revisar(p, r, ronda, "Cambios de turno", accion, "*", "un solo cambio", espera=3)
            cs = cambios()
            M.ACC["n"] += 1
            print(f"      CONF {accion}: {[x['estado'] for x in cs]}", flush=True)
            despues = [x["estado"] for x in cs]
            if len(despues) == sum(previos.values()) and despues.count(esperado) == previos.get(esperado, 0) + 1:
                M.ACC["bien"] += 1
            else:
                M.hallazgo("alta" if len(cs) > 1 else "media", ronda, "Cambios de turno", accion, f"un cambio en «{esperado}»", f"{[x['estado'] for x in cs]}", "-")
        intento(ronda, "Cambios de turno", "B acepta (doble)", lambda: tarjeta(B, r"^Aceptar$", r"Si aceptas, pasas a cobrar", "por_aprobar", "B acepta (doble)"), B)
        intento(ronda, "Cambios de turno", "O aprueba (doble)", lambda: tarjeta(O, r"^Aprobar$", r"cobrará el", "aceptado", "O aprueba (doble)"), O)
        fin = dueno_de()
        M.ACC["n"] += 1
        print(f"      CONF cobros tras aprobar: Ana {'cobra la de Beto' if fin.get(fb) == mA else '?'} · Beto {'cobra la de Ana' if fin.get(fa) == mB else '?'}", flush=True)
        if fin.get(fa) == mB and fin.get(fb) == mA:
            M.ACC["bien"] += 1
        else:
            M.hallazgo("alta", ronda, "Cambios de turno", "aprobar el cambio", "los dos cobros intercambiados en la base", f"antes {[ini[fa][:4], ini[fb][:4]]} después {[fin.get(fa, '')[:4], fin.get(fb, '')[:4]]}", "-")
        for r in (A, B):
            st, av = r.rpc("mis_avisos")
            ls = [x for x in (u.lista(av) if st < 300 else []) if "cambio" in str(x.get("tipo", "")).lower() or "turno" in str(x).lower()]
            M.ACC["n"] += 1
            print(f"      CONF avisos de {r.nombre}: {[(x.get('tipo'), str(x.get('texto') or x.get('mensaje'))[:70]) for x in ls][:3]}", flush=True)
            if any("aprob" in str(x.get("tipo", "")) or "aprob" in str(x).lower() for x in ls):
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Avisos", f"aviso del cambio aprobado a {r.nombre}", "le llega el aviso con su fecha nueva", f"{len(ls)} avisos de cambio sin «aprobado»", "-")

        # B dice que no / A retira (nuevos pedidos por la API; los botones son los de la pantalla)
        def pedir_api():
            ahora = dueno_de()
            f1 = next(k for k, v in ahora.items() if v == mA)
            f2 = next(k for k, v in ahora.items() if v == mB)
            return A.rpc("pedir_cambio", p_fecha_mia=f1, p_con_miembro=mB, p_fecha_suya=f2)
        st, x = pedir_api()
        print(f"      segundo pedido de Ana: {st} {u.msg(x)[:50] if st >= 300 else ''}", flush=True)
        intento(ronda, "Cambios de turno", "B no acepta", lambda: tarjeta(B, r"^No aceptar$", None, "rechazado", "B no acepta (doble)"), B) if st < 300 else novisible("segundo pedido de cambio")
        st, x = pedir_api()
        if st < 300:
            def retira():
                p = a_san(nav, A, san_c)
                A.pagina = p
                esperar(p, r"^Retirar el pedido$", espera=15)
                M.accionar(p, A, "doble", r"^Retirar el pedido$")
                M.revisar(p, A, ronda, "Cambios de turno", "A retira (doble)", "*", "queda retirado", espera=3)
                cs = cambios()
                print(f"      CONF A retira (doble): {[x['estado'] for x in cs]}", flush=True)
                M.ACC["n"] += 1
                if sorted(x["estado"] for x in cs).count("cancelado") == 1:
                    M.ACC["bien"] += 1
                else:
                    M.hallazgo("media", ronda, "Cambios de turno", "A retira (doble)", "un cambio «cancelado»", f"{[x['estado'] for x in cs]}", "-")
            intento(ronda, "Cambios de turno", "A retira (doble)", retira, A)
        else:
            novisible("tercer pedido de cambio")
    else:
        novisible(f"san del cambio de turno incompleto ({len(mid_c)} miembros, {len(fe_c)} fechas)")

    # ------------------------------------------------ 5. tope de personas
    nombre_t = f"Tope {u.CORRIDA[:4]}"
    D = cuenta(creadas, "d", "Dani")
    try:
        san_t = san_api(O, nombre_t, modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=3, orden="a_mano",
                        tope_personas=3, medios=False, ganancia_pct=0, mis_numeros=2, primer_pago=u.pn.fecha_en(14))
    except Exception as ex:
        san_t = None
        novisible(f"san con tope de personas (no se pudo crear: {str(ex)[:80]})")
    if san_t:
        clave_t = clave_de(san_t)
        for r in (A, B):
            st, x = r.rpc("unirse_con_clave", p_clave=clave_t, p_numeros=1)
            print(f"      {r.nombre} se une al san con tope: {st} {u.msg(x)[:60] if st >= 300 else ''}", flush=True)

        def cabecera():
            p = a_san(nav, O, san_t)
            O.pagina = p
            t = " | ".join(u.leidos(p))
            m = re.search(r"\d+ de 3 personas · [^|]*", t)
            M.ACC["n"] += 1
            print(f"      CONF cabecera del san con tope: {m.group(0) if m else u.volcado(p, 160)}", flush=True)
            if m and "3 de 3 personas" in m.group(0) and "6 números" in m.group(0):
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "San", "cabecera con tope de personas", "«3 de 3 personas · 6 números»", m.group(0) if m else u.volcado(p, 160), M.captura(p, "tope"))
        intento(ronda, "San", "cabecera con tope", cabecera, O)

        def cuarto():
            p = u.abrir_contexto(nav, D)
            D.pagina = p
            u.abrir_app(D, "#/u/" + clave_t.replace("-", "").upper())
            p.wait_for_timeout(2500)
            antes = " | ".join(u.leidos(p))
            vistos = []
            if re.search(r"te invitó a formar parte", antes):
                tocar(p, r"^Aceptar invitación$")
                p.wait_for_timeout(1200)
                vistos += [x for x in u.leidos(p) if re.search(r"complet|personas", x)]
                M.accionar(p, D, "doble", r"^Sí, entrar$")
                for _ in range(10):
                    p.wait_for_timeout(500)
                    vistos += [x for x in u.leidos(p) if re.search(r"complet|Este san es", x)]
            t = " | ".join(u.leidos(p)) + " | " + " | ".join(vistos)
            print(f"      CONF cuarto: pantalla {sorted(M.donde(p)[0])} · se lee {u.volcado(p, 600)}", flush=True)
            print(f"      CONF cuarto botones: {u.botones(p)[:400]}", flush=True)
            st_s, x_s = D.rpc("unirse_con_clave", p_clave=clave_t, p_numeros=1)
            print(f"      CONF cuarto, lo que responde el servidor: {st_s} {u.msg(x_s)[:90]}", flush=True)
            mm = M.sdb(f"miembros?san_id=eq.{san_t}&persona_id=eq.{D.id}&select=estado")
            M.ACC["n"] += 1
            print(f"      CONF cuarto por enlace: base={[x['estado'] for x in mm]} · se lee: {t[:200]}", flush=True)
            if "ya están completas" in t and not any(x["estado"] == "activo" for x in mm):
                M.ACC["bien"] += 1
            elif not any(x["estado"] == "activo" for x in mm) and "ya están completas" in u.msg(x_s):
                M.hallazgo("media", ronda, "Invitación", "el cuarto entra por enlace a un san de 3 personas (rechazo)",
                           "se lee en pantalla «Este san es de 3 personas y ya están completas»",
                           "no entra (bien), pero el mensaje no aparece en lo que la pantalla deja leer; el servidor sí lo dice", M.captura(p, "tope-4"))
            else:
                M.hallazgo("alta" if any(x["estado"] == "activo" for x in mm) else "media", ronda, "Invitación", "el cuarto entra por enlace a un san de 3 personas",
                           "«Este san es de 3 personas y ya están completas»", f"base={[x['estado'] for x in mm]} · {t[:90]}", M.captura(p, "tope-4"))
        intento(ronda, "Invitación", "cuarto por enlace", cuarto, D)

        def armar_libres():
            p = a_armar(nav, O, san_t)
            O.pagina = p
            t = " | ".join(u.leidos(p))
            m = re.search(r"Quedan? [^|]*números? libres?[^|]*", t)
            M.ACC["n"] += 1
            print(f"      CONF Armar con tope lleno: {m.group(0)[:120] if m else u.volcado(p, 200)}", flush=True)
            if m:
                M.ACC["bien"] += 1
            else:
                M.hallazgo("media", ronda, "Armar", "san con tope lleno y números sin repartir", "aviso de números libres", u.volcado(p, 160), M.captura(p, "tope-armar"))
        intento(ronda, "Armar", "aviso de números libres", armar_libres, O)
