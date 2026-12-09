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
         "primer_pago": (date.today() - timedelta(days=14)).isoformat(), "mis_numeros": 1, "entran_solos": True,
         "ganancia_pct": 5}
    p.update(extra)
    st, r = owner.rpc("crear_san", p=p)
    if st >= 300 and "primer_pago" in p and "fecha" in u.msg(r).lower():
        p["primer_pago"] = u.pn.fecha_en(7)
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
    esperar(p, r"Empezar el san|Armar el san|Más opciones", espera=20)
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
        M.revisar(p, P, ronda, "Armar → San", "Listo (doble)", ["san"], "guarda y abre el san", espera=5)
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
        fechas = [{"n": i + 1, "fecha": (date.today() - timedelta(days=14 - 7 * i)).isoformat()} for i in range(3)]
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
                                 headers={"apikey": u.ANON, "Authorization": "Bearer " + Q.jwt, "Content-Type": "image/jpeg"})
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
        tocar(p, rf"Cuota del \w+ {d.day} {RC.MESES[d.month - 1]}", espera=25)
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
            tocar(p, rf"Cuota del \w+ {d.day} {RC.MESES[d.month - 1]}", espera=25)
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
    clave2 = (M.sdb(f"sanes?id=eq.{san2}&select=clave") or [{}])[0].get("clave", "").replace("-", "").upper()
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
                if primera in ("Inicio", "Volver"):
                    esp = [x for x in M.donde(q)[0] if x not in ("blanco", "entrar", "error")] or ["otra"]
                    M.donde(q)[0].add("otra")
                M.revisar(q, E, ronda, nombre, f"tocar «{primera[:30]}»", esp, "la pantalla de ese botón, sin error", espera=2)
            intento(ronda, nombre, f"tocar «{primera[:30]}»", una, E)
