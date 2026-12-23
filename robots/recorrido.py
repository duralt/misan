#!/usr/bin/env python3
"""Robots dentro de la app: un Chromium de verdad abre la versión de prueba y la recorre como personas distintas.

E1 invitar por enlace · E2 empezar y pagar · E3 travesuras. Ver ../supabase/nube/README.md para las reglas.
"""
import os
import re
import sys
from datetime import date, timedelta

import util as u
from util import ok, fallo, salto, chk, Corte, http, lista, msg, paso, tocar, escribir, esperar, hay, abrir_app


def clave_de(ana, san):
    st, r = http("GET", f"/rest/v1/sanes?id=eq.{san}&select=clave", llave=u.SERVICIO)
    return lista(r)[0]["clave"] if st < 300 and lista(r) else None


def san_de(ana):
    st, r = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{ana.id}&select=id,clave&order=creado_en.desc&limit=1", llave=u.SERVICIO)
    if st >= 300:
        st, r = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{ana.id}&select=id,clave&limit=1", llave=u.SERVICIO)
    return lista(r)[0] if lista(r) else None


# ---------------------------------------------------------------- E1
def e1(nav, ana, beto, caro, est):
    nombre_san = f"San Robot {u.CORRIDA[:4]}"
    est["nombre"] = nombre_san

    # 1. Ana entra con sesión y ve Inicio
    pa = u.abrir_contexto(nav, ana)

    def p1():
        abrir_app(ana)
        try:
            esperar(pa, r"Hola, Ana")
        except AssertionError:
            print("      red: " + u.limpio(" ; ".join(ana.red[-6:])), flush=True)
            raise
    paso(ana, "1. ve Inicio («Hola, Ana»)", p1)

    # 2. Ana crea un san de cuota igual (RD$1,000, 3 personas)
    def p2a():
        tocar(pa, r"^Nuevo san$")
        tocar(pa, r"Crear un san")
        esperar(pa, r"Nuevo san")
    paso(ana, "2a. abre «Nuevo san» con el «+»", p2a)

    def p2b():
        escribir(pa, r"Nombre del san", nombre_san)
        escribir(pa, r"Cuota en RD", "1000")
        for i in range(7):
            tocar(pa, r"^Menos$")
            pa.wait_for_timeout(250)
        pa.wait_for_timeout(1500)
    paso(ana, "2b. llena nombre, cuota 1000 y 3 personas", p2b)

    def p2c():
        pa.wait_for_timeout(1200)
        for _ in range(4):   # «Seguir» hasta que salga «Crear san» (el asistente tiene 3 pasos)
            if pa.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
                break
            try:
                tocar(pa, r"^Seguir$", espera=6)
            except AssertionError:
                pass
            pa.wait_for_timeout(1200)
            u.foto(ana, "asistente")
        tocar(pa, r"^Crear san$")
        esperar(pa, r"Armar el san|Invita a tu gente|" + re.escape(nombre_san), espera=25)
    paso(ana, "2c. crea el san y llega a Armar", p2c)

    san = san_de(ana)
    if not san:
        fallo("Ana: el san no quedó en la base", "no se encontró con la llave de servicio")
        raise Corte("sin san")
    est["san"] = san["id"]
    st, r = http("GET", f"/rest/v1/sanes?id=eq.{san['id']}&select=cuota,cupo,nombre", llave=u.SERVICIO)
    f = lista(r)[0] if lista(r) else {}
    chk("Ana: el san quedó con cuota 1000, 3 lugares y su nombre",
        f.get("cuota") == 1000 and f.get("cupo") == 3 and f.get("nombre") == nombre_san, f"{st} {f}")
    clave_db = (san.get("clave") or "").replace("-", "").upper()

    # Abrir «Invitar» (en la pantalla del san) y leer el código del san: la hoja enseña el CÓDIGO (el enlace
    # completo solo se copia con «Compartir enlace»); el enlace se arma con APP_URL + '#/u/' + código.
    def p2d():
        esperar(pa, r"Armar el san")
        tocar(pa, r"^Volver$")
        pa.wait_for_timeout(1500)
        if not hay(pa, r"^Invitar$"):
            # Volver llevó a Inicio: se abre el san desde su tarjeta
            try:
                tocar(pa, re.escape(nombre_san), espera=8)
            except AssertionError:
                abrir_app(ana, "#/san/" + est["san"])
        tocar(pa, r"^Invitar$", espera=20)
        esperar(pa, r"Invitar a ")
        esperar(pa, r"Compartir enlace")
    try:
        paso(ana, "2d. abre «Invitar» en la pantalla del san", p2d)
        visto = [t for t in u.leidos(pa) if clave_db in re.sub(r"[^A-Z0-9]", "", t.upper()) and len(t) < 60]
        if not visto:
            salto("Ana: leer el código del san en la hoja «Invitar»",
                  "la hoja muestra el código (SelectableText) pero la semántica no lo expone: un lector de pantalla no lo lee "
                  "(posible HALLAZGO de accesibilidad, baja); se leyó con la llave de servicio")
        est["clave"] = clave_db
    except Corte:
        salto("Ana: leer el código en pantalla", "no se llegó a «Invitar»; se lee la clave con la llave de servicio (HALLAZGO si debía poderse)")
        est["clave"] = clave_db
    if not est.get("clave"):
        raise Corte("sin clave")
    enlace = "#/u/" + est["clave"]

    # 3. Beto, con sesión, abre el enlace en frío
    pb = u.abrir_contexto(nav, beto)

    def p3a():
        abrir_app(beto, enlace)
        esperar(pb, r"Ana.* te invitó a formar parte de un san")
        if hay(pb, r"Hola, Beto"):
            raise AssertionError("vio Inicio en vez de la invitación")
    paso(beto, "3a. el enlace en frío enseña la invitación (no Inicio)", p3a)

    def p3b():
        tocar(pb, r"^Aceptar invitación$")
        esperar(pb, r"¿Estás de acuerdo\?")
        tocar(pb, r"^Sí, entrar$")
        esperar(pb, r"Ya estás en|" + re.escape(nombre_san), espera=25)
    paso(beto, "3b. acepta, confirma y queda dentro", p3b)
    r = filas_de(f"miembros?san_id=eq.{est['san']}&persona_id=eq.{beto.id}&select=estado")
    chk("Beto: queda activo en el san (según la base)", bool(r) and r[0].get("estado") == "activo", str(r))

    # 4. Caro sin sesión: ve la invitación y «Aceptar invitación» la lleva a Entrar
    pc = u.abrir_contexto(nav, caro, con_sesion=False)

    def p4a():
        abrir_app(caro, enlace)
        esperar(pc, r"Ana.* te invitó a formar parte de un san")
        tocar(pc, r"^Aceptar invitación$")
        esperar(pc, r"Entrar|correo|Correo", espera=20)
        if hay(pc, r"¿Estás de acuerdo\?"):
            raise AssertionError("sin sesión llegó a la confirmación")
    paso(caro, "4a. sin sesión ve la invitación y «Aceptar» la lleva a Entrar", p4a, corta=False)
    # Luego se inyecta su sesión y se abre otra vez el enlace
    pc = u.abrir_contexto(nav, caro)

    def p4b():
        abrir_app(caro, enlace)
        esperar(pc, r"Ana.* te invitó a formar parte de un san")
        tocar(pc, r"^Aceptar invitación$")
        esperar(pc, r"¿Estás de acuerdo\?")
        tocar(pc, r"^Sí, entrar$")
        esperar(pc, r"Ya estás en|" + re.escape(nombre_san), espera=25)
    paso(caro, "4b. con su sesión abre el enlace y acepta", p4b)

    # 5. Ana vuelve a Inicio: la campana
    def p5a():
        abrir_app(ana)
        esperar(pa, r"Hola, Ana")
        esperar(pa, r"^Avisos, 2 sin leer$", espera=20)
    paso(ana, "5a. la campana dice «Avisos, 2 sin leer»", p5a, corta=False)

    def p5b():
        tocar(pa, r"^Avisos")
        esperar(pa, r"Beto.*se unió a")
        esperar(pa, r"Caro.*se unió a")
    paso(ana, "5b. ve «Beto … se unió» y «Caro … se unió»", p5b, corta=False)

    def p5c():
        tocar(pa, r"^Volver$|Volver")
        esperar(pa, r"Hola, Ana")
        esperar(pa, r"^Avisos$", espera=15)
        if hay(pa, r"sin leer"):
            raise AssertionError("la campana sigue con avisos sin leer")
    paso(ana, "5c. al volver, la campana dice «Avisos»", p5c, corta=False)

    # 6. Comprobación con la llave de servicio
    st, r = http("GET", f"/rest/v1/miembros?san_id=eq.{est['san']}&estado=eq.activo&select=id", llave=u.SERVICIO)
    chk("El san tiene 3 miembros activos (según la base)", st < 300 and len(lista(r)) == 3, f"{st} {len(lista(r))} miembros")


def sdb(ruta):
    """Lectura con la llave de servicio (solo de los sanes y cuentas de esta corrida)."""
    st, r = http("GET", "/rest/v1/" + ruta, llave=u.SERVICIO)
    return lista(r) if st < 300 else []


def entrar(nav, robot, esperado=None):
    """Contexto nuevo con la sesión de esa persona y la app abierta en Inicio."""
    p = u.abrir_contexto(nav, robot)
    abrir_app(robot)
    esperar(p, rf"Hola, {esperado or robot.nombre}")
    return p


def filas_de(ruta, cuantas=1, espera=10):
    """Lee de la base hasta que haya al menos `cuantas` filas (el servidor tarda un instante tras el último toque)."""
    import time
    fin = time.time() + espera
    while True:
        f = sdb(ruta)
        if len(f) >= cuantas or time.time() > fin:
            return f
        time.sleep(1)


def avisos_de(robot):
    """Los tipos de aviso que esa persona tiene (con su propia sesión, como lo haría la app)."""
    st, r = robot.rpc("mis_avisos", p_limite=100)
    return [x.get("tipo", "") for x in lista(r)] if st < 300 else []


# ---------------------------------------------------------------- E2
def e2(nav, ana, beto, caro, est):
    san, nombre = est["san"], est["nombre"]
    por_persona = {r.id: r for r in (ana, beto, caro)}
    pa = entrar(nav, ana)

    # 7. Ana sortea y empieza el san
    def p7a():
        tocar(pa, re.escape(nombre))
        tocar(pa, r"^Sortear$", espera=25)
        esperar(pa, r"Así quedó", espera=25)
    paso(ana, "7a. sortea («Sortear»)", p7a)
    tocar(pa, r"^Entendido$")
    pa.wait_for_timeout(1000)
    filas = sdb(f"cobros?fecha_id=in.({','.join(f['id'] for f in sdb(f'fechas?san_id=eq.{san}&select=id'))})&select=miembro_id")
    chk("El sorteo dejó 3 cobros (según la base)", len(filas) == 3, str(len(filas)))

    def p7b():
        tocar(pa, r"^Empezar el san$", espera=20)
        esperar(pa, r"¿Empezar el san\?")
        tocar(pa, r"^Empezar$")
        pa.wait_for_timeout(3000)
    paso(ana, "7b. empieza el san («Empezar el san» y confirma)", p7b)
    f = (sdb(f"sanes?id=eq.{san}&select=estado") or [{}])[0]
    chk("El san quedó empezado (según la base)", f.get("estado") == "activo", f"estado={f.get('estado')}")

    # 8. Quien debe pagar la primera fecha paga su cuota
    fechas = sdb(f"fechas?san_id=eq.{san}&select=id,n,fecha&order=n")
    f1 = fechas[0]["id"]
    miembros = {m["id"]: m for m in sdb(f"miembros?san_id=eq.{san}&select=id,persona_id,estado")}
    cobra = sdb(f"cobros?fecha_id=eq.{f1}&select=miembro_id")
    if len(cobra) != 1:
        fallo("La primera fecha tiene quien cobre", str(len(cobra)))
        raise Corte("sin cobrador")
    cobrador = por_persona[miembros[cobra[0]["miembro_id"]]["persona_id"]]
    pagan = [r for r in (ana, beto, caro) if r is not cobrador]
    est.update(f1=f1, cobrador=cobrador, pagan=pagan, miembros=miembros)
    print(f"      la primera fecha la cobra {cobrador.nombre}; pagan {pagan[0].nombre} y {pagan[1].nombre}", flush=True)
    pagador = pagan[0]
    pp = u.abrir_contexto(nav, pagador)

    def p8():
        abrir_app(pagador)
        esperar(pp, rf"Hola, {pagador.nombre}")
        tocar(pp, r"^Pagos$")
        pp.wait_for_timeout(1200)
        tocar(pp, re.escape(nombre), espera=20)
        esperar(pp, r"Pagar mi cuota", espera=20)
        tocar(pp, r"^Ya pagué$", espera=20)
        esperar(pp, r"¿Enviar sin comprobante\?")
        tocar(pp, r"^Enviar así$")
        pp.wait_for_timeout(2500)
    paso(pagador, "8. entra a Pagos y paga su cuota (sin comprobante)", p8)
    pagos = sdb(f"pagos?fecha_id=eq.{f1}&select=id,estado,de_miembro_id,para_miembro_id")
    suyos = [x for x in pagos if miembros[x["de_miembro_id"]]["persona_id"] == pagador.id]
    chk(f"{pagador.nombre}: su pago quedó «enviado» (según la base)", len(suyos) == 1 and suyos[0]["estado"] == "enviado", str(suyos))

    # 9. Quien recibe confirma; quien pagó lo ve confirmado; avisos
    pc = u.abrir_contexto(nav, cobrador)

    def p9a():
        abrir_app(cobrador)
        esperar(pc, rf"Hola, {cobrador.nombre}")
        tocar(pc, r"pagos? por confirmar", espera=20)
        esperar(pc, r"Confirmar pagos", espera=20)
        tocar(pc, r"^Me llegó$", espera=20)
        pc.wait_for_timeout(2500)
    paso(cobrador, "9a. confirma el pago («Me llegó»)", p9a)
    pagos = sdb(f"pagos?fecha_id=eq.{f1}&select=id,estado,de_miembro_id")
    suyos = [x for x in pagos if miembros[x["de_miembro_id"]]["persona_id"] == pagador.id]
    chk(f"{pagador.nombre}: su pago quedó «confirmado» (según la base)", len(suyos) == 1 and suyos[0]["estado"] == "confirmado", str(suyos))

    def p9b():
        # La cuota ya confirmada sale de «por pagar»: se ve en la campana (aviso de pago revisado)
        abrir_app(pagador)
        esperar(pp, rf"Hola, {pagador.nombre}")
        tocar(pp, r"^Avisos")
        esperar(pp, r"[Cc]onfirm|revis|Me llegó|llegó", espera=20)
    paso(pagador, "9b. ve en Avisos que su pago se confirmó", p9b, corta=False)
    tp, tc = avisos_de(pagador), avisos_de(cobrador)
    print(f"      tipos de aviso de {cobrador.nombre}: {sorted(set(tc))}; de {pagador.nombre}: {sorted(set(tp))}", flush=True)
    chk(f"{cobrador.nombre} recibió el aviso de pago enviado", any("pago" in t and "env" in t for t in tc) or any("pago" in t for t in tc), str(sorted(set(tc))))
    chk(f"{pagador.nombre} recibió el aviso de pago revisado", any("pago" in t for t in tp), str(sorted(set(tp))))

    def p9c():
        tocar(pc, r"^Volver$")
        abrir_app(cobrador)
        esperar(pc, rf"Hola, {cobrador.nombre}")
        tocar(pc, r"^Avisos")
        esperar(pc, r"[Pp]ag", espera=20)
    paso(cobrador, "9c. ve el aviso del pago en la campana", p9c, corta=False)


# ---------------------------------------------------------------- E3
def e3(nav, ana, beto, caro, est):
    san, nombre = est["san"], est["nombre"]
    cupo_tres = lambda n: {"nombre": n, "modalidad": "igual", "frecuencia": "semanal", "dias": u.dia_de(u.pn.fecha_en(30)), "cuota": 500,
                           "cupo": 3, "primer_pago": u.pn.fecha_en(30), "mis_numeros": 1, "entran_solos": True}
    st, secreto = ana.rpc("crear_san", p=cupo_tres(f"Secreto Robot {u.CORRIDA[:4]}"))
    if st >= 300:
        fallo("E3: Ana crea un segundo san", f"{st} {msg(secreto)}")
        raise Corte("sin segundo san")
    nombre2 = f"Secreto Robot {u.CORRIDA[:4]}"
    clave2 = (sdb(f"sanes?id=eq.{secreto}&select=clave") or [{}])[0].get("clave", "").replace("-", "").upper()

    # 10. Beto abre a mano rutas que no le tocan
    pb = entrar(nav, beto)

    def p10():
        for ruta in (f"#/san/{secreto}", "#/cuadre", "#/armar"):
            pb.goto(u.APP_URL + ruta, wait_until="load", timeout=60000)
            u.listo(pb)
            pb.wait_for_timeout(2000)
            if hay(pb, re.escape(nombre2)):
                raise AssertionError(f"con {ruta.split('/')[1]} ve el nombre de un san ajeno")
        # y empujando la ruta dentro de la app, como el botón «atrás» o un enlace
        for ruta in (f"/san/{secreto}", "/cuadre", "/armar"):
            pb.evaluate("r => { history.pushState(null, '', '#' + r); dispatchEvent(new PopStateEvent('popstate')); }", ruta)
            pb.wait_for_timeout(2000)
            if hay(pb, re.escape(nombre2)):
                raise AssertionError(f"empujando {ruta.split('/')[1]} ve el nombre de un san ajeno")
        if not u.leidos(pb):
            raise AssertionError("la app quedó en blanco")
    paso(beto, "10. rutas de otra persona (#/san/<ajeno>, #/cuadre, #/armar): no ve datos ajenos y no se rompe", p10, corta=False)
    st, r = beto.get(f"sanes?id=eq.{secreto}&select=id")
    chk("Beto no lee el san de Ana ni por la API", st < 300 and lista(r) == [], f"{st}")

    # 11. Doble clic rápido
    # 11a. «Aceptar invitación» con doble clic (Beto) en el san secreto
    pb = u.abrir_contexto(nav, beto)

    def p11a():
        abrir_app(beto, "#/u/" + clave2)
        esperar(pb, r"te invitó a formar parte de un san")
        tocar(pb, r"^Aceptar invitación$", doble=True)
        pb.wait_for_timeout(3000)
    paso(beto, "11a. doble clic en «Aceptar invitación»", p11a, corta=False)
    filas = sdb(f"miembros?san_id=eq.{secreto}&persona_id=eq.{beto.id}&select=id,estado")
    chk("Beto: una sola fila de miembro tras el doble clic (según la base)", len(filas) <= 1, f"{len(filas)} filas")
    chk("Beto: el doble clic en «Aceptar invitación» NO lo mete al san sin pasar por «¿Estás de acuerdo?»",
        not (len(filas) == 1 and filas[0].get("estado") == "activo"),
        "quedó dentro del san con un doble clic: el segundo clic cae en «Sí, entrar» y se salta la confirmación")
    # 11b. «Sí, entrar» con doble clic (Caro)
    pcaro = u.abrir_contexto(nav, caro)

    def p11b():
        abrir_app(caro, "#/u/" + clave2)
        esperar(pcaro, r"te invitó a formar parte de un san")
        tocar(pcaro, r"^Aceptar invitación$")
        esperar(pcaro, r"¿Estás de acuerdo\?")
        tocar(pcaro, r"^Sí, entrar$", doble=True)
        pcaro.wait_for_timeout(3000)
    paso(caro, "11b. doble clic en «Sí, entrar»", p11b, corta=False)
    filas = filas_de(f"miembros?san_id=eq.{secreto}&persona_id=eq.{caro.id}&select=id,estado")
    chk("Caro: una sola fila de miembro tras el doble clic (según la base)", len(filas) == 1, f"{len(filas)} filas")
    # 11c. «Ya pagué» (y «Enviar así») con doble clic: el segundo pagador de la primera fecha del san empezado
    if est.get("pagan"):
        pagador = est["pagan"][1]
        f1 = est["f1"]
        pp = u.abrir_contexto(nav, pagador)

        def p11c():
            abrir_app(pagador)
            esperar(pp, rf"Hola, {pagador.nombre}")
            tocar(pp, r"^Pagos$")
            pp.wait_for_timeout(1200)
            tocar(pp, re.escape(nombre), espera=20)
            esperar(pp, r"Pagar mi cuota", espera=20)
            tocar(pp, r"^Ya pagué$", espera=20, doble=True)
            for _ in range(3):
                try:
                    tocar(pp, r"^Enviar así$", espera=4)
                except AssertionError:
                    break
                pp.wait_for_timeout(1500)
            pp.wait_for_timeout(2500)
        paso(pagador, "11c. doble clic en «Ya pagué»", p11c, corta=False)
        pagos = [x for x in sdb(f"pagos?fecha_id=eq.{f1}&select=id,estado,de_miembro_id")
                 if est["miembros"][x["de_miembro_id"]]["persona_id"] == pagador.id]
        chk(f"{pagador.nombre}: un solo pago tras el doble clic (según la base)", len(pagos) == 1, f"{len(pagos)} pagos")
        # 11d. «Me llegó» con doble clic
        cobrador = est["cobrador"]
        pc = u.abrir_contexto(nav, cobrador)

        def p11d():
            abrir_app(cobrador)
            esperar(pc, rf"Hola, {cobrador.nombre}")
            tocar(pc, r"pagos? por confirmar", espera=20)
            esperar(pc, r"Confirmar pagos", espera=20)
            tocar(pc, r"^Me llegó$", espera=20, doble=True)
            pc.wait_for_timeout(3000)
        paso(cobrador, "11d. doble clic en «Me llegó»", p11d, corta=False)
        avisos = [t for t in avisos_de(pagador) if "pago" in t]
        pagos = [x for x in sdb(f"pagos?fecha_id=eq.{f1}&select=id,estado,de_miembro_id")
                 if est["miembros"][x["de_miembro_id"]]["persona_id"] == pagador.id]
        chk(f"{pagador.nombre}: su pago confirmado una sola vez (según la base)", len(pagos) == 1 and pagos[0]["estado"] == "confirmado", str(pagos))
        chk(f"{pagador.nombre}: un solo aviso de pago revisado tras el doble clic", len([t for t in avisos if "revis" in t or "confirm" in t]) <= 1, str(avisos))

    # 12. Recargar a mitad de cada pantalla principal
    pa = u.abrir_contexto(nav, ana)
    abrir_app(ana)
    esperar(pa, r"Hola, Ana")
    for pestana in ("Inicio", "Sanes", "Pagos", "Perfil"):
        def p12(pestana=pestana):
            if pestana != "Inicio":
                tocar(pa, rf"^{pestana}$")
                pa.wait_for_timeout(1500)
            pa.reload(wait_until="load")
            u.listo(pa)
            pa.wait_for_timeout(2500)
            esperar(pa, r"Hola, Ana|Inicio|Sanes|Pagos|Perfil", espera=20)
            if len(u.leidos(pa)) < 4:
                raise AssertionError("tras recargar queda casi en blanco")
        paso(ana, f"12. recarga en «{pestana}» y la app vuelve a un estado sano", p12, corta=False)

    def p12b():
        tocar(pa, re.escape(nombre), espera=15)
        pa.wait_for_timeout(1500)
        pa.reload(wait_until="load")
        u.listo(pa)
        pa.wait_for_timeout(2500)
        esperar(pa, r"Hola, Ana|Inicio", espera=20)
    paso(ana, "12. recarga en la pantalla de un san y la app vuelve a un estado sano", p12b, corta=False)

    # 13. Enlaces que no sirven
    pn_ = u.abrir_contexto(nav, caro, con_sesion=False)

    def p13a():
        abrir_app(caro, "#/u/ZZZZ9999")
        esperar(pn_, r"ya no está abierta|No encontr|no existe|no es válid|Reintentar|Esta invitación", espera=20)
    paso(caro, "13a. enlace con un código que no existe: mensaje claro", p13a, corta=False)
    print("      se lee: " + u.volcado(pn_, 200), flush=True)
    clave1 = (sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "").replace("-", "").upper()
    pn_ = u.abrir_contexto(nav, caro, con_sesion=False)

    def p13b():
        abrir_app(caro, "#/u/" + clave1)
        esperar(pn_, r"ya está completo|ya empezó|ya no está abierta|por invitación|no quedan lugares|Volver", espera=20)
    paso(caro, "13b. enlace de un san ya empezado: mensaje claro", p13b, corta=False)
    print("      se lee: " + u.volcado(pn_, 200), flush=True)

    # 14. Nombre con emojis y 80 letras: desde la 0.21.1 el campo corta en 60
    base = "🎉 San de la familia Robot 🏠 con un nombre larguísimo para ver si algo se desborda ñandú 💸💸💸 fin " * 2
    largo = base[:80]
    pa = u.abrir_contexto(nav, ana)

    def p14():
        abrir_app(ana)
        esperar(pa, r"Hola, Ana")
        tocar(pa, r"^Nuevo san$")
        tocar(pa, r"Crear un san")
        pa.wait_for_timeout(1500)
        # se teclean las 80 letras; el campo se queda con 60
        tocar_campo = pa.get_by_role("textbox", name=re.compile(r"Nombre del san"))
        tocar_campo.first.click(force=True)
        pa.wait_for_timeout(400)
        pa.keyboard.insert_text(largo)
        pa.wait_for_timeout(1500)
        pa.evaluate("() => document.activeElement && document.activeElement.blur()")
        pa.wait_for_timeout(800)
        escribir(pa, r"Cuota en RD", "1000")
        for _ in range(8):
            tocar(pa, r"^Menos$")
            pa.wait_for_timeout(200)
        pa.wait_for_timeout(1000)
        for _ in range(4):
            if pa.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
                break
            try:
                tocar(pa, r"^Seguir$", espera=6)
            except AssertionError:
                pass
            pa.wait_for_timeout(1200)
        tocar(pa, r"^Crear san$")
        esperar(pa, r"Armar el san", espera=25)
        pa.wait_for_timeout(1500)
        u.foto(ana, "nombre-largo-armar")
        tocar(pa, r"^Volver$")
        pa.wait_for_timeout(2500)
        u.foto(ana, "nombre-largo-inicio")
    paso(ana, "14. escribe 80 letras con emojis y el san se crea", p14, corta=False)
    filas = [f.get("nombre", "") for f in sdb(f"sanes?organizadora_id=eq.{ana.id}&select=nombre")]
    cortado = [n for n in filas if n.startswith("🎉 San de la familia")]
    chk("El nombre quedó cortado en 60 (o hasta 54 si los emojis cuentan doble) (según la base)", bool(cortado) and 54 <= len(cortado[0]) <= 60 and largo.startswith(cortado[0]),
        f"largos en la base: {[len(n) for n in cortado]}")


# ---------------------------------------------------------------- E4: comprobantes de verdad
DIAS = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]     # date.weekday(): lunes = 0
MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]


def corta(d):
    return f"{DIAS[d.weekday()]} {d.day} {MESES[d.month - 1]}"


def imagen(pagina, tipo, ancho, alto, ruido):
    """Genera una imagen en el propio navegador (canvas) y la guarda en un archivo temporal; devuelve la ruta y el peso."""
    import base64
    import tempfile
    mime = "image/jpeg" if tipo == "jpg" else "image/png"
    b64 = pagina.evaluate("""([w, h, ruido, mime]) => {
      const c = document.createElement('canvas'); c.width = w; c.height = h;
      const x = c.getContext('2d');
      x.fillStyle = '#e8f1ea'; x.fillRect(0, 0, w, h);
      x.fillStyle = '#1b5e3a'; x.font = Math.round(w / 12) + 'px sans-serif'; x.fillText('Transferencia RD$1,000', w / 12, h / 3);
      if (ruido) { const d = x.getImageData(0, 0, w, h); for (let i = 0; i < d.data.length; i += 4) { d.data[i] = Math.random() * 255; d.data[i + 1] = Math.random() * 255; d.data[i + 2] = Math.random() * 255; } x.putImageData(d, 0, 0); }
      return c.toDataURL(mime, 0.9).split(',')[1];
    }""", [ancho, alto, ruido, mime])
    datos = base64.b64decode(b64)
    ruta = os.path.join(tempfile.mkdtemp(), f"comprobante.{tipo}")
    open(ruta, "wb").write(datos)
    return ruta, len(datos)


def objeto_en_almacen(path):
    """(tipo, peso) del objeto en el almacén, leído con la llave de servicio; None si no existe."""
    import urllib.request
    import urllib.error
    req = urllib.request.Request(f"{u.URL}/storage/v1/object/capturas/{path}",
                                 headers={"apikey": u.SERVICIO, "Authorization": "Bearer " + u.SERVICIO, **u.CABECERA_APP})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return r.headers.get("Content-Type", ""), len(r.read())
    except urllib.error.HTTPError:
        return None


def e4(nav, ana, beto, caro, est):
    """San armado a mano con dos fechas vencidas (cobra Ana y luego Beto) para probar comprobantes de verdad."""
    nombre = f"Comprobantes {u.CORRIDA[:4]}"
    f_a, f_b = u.hoy_rd() - timedelta(days=14), u.hoy_rd() - timedelta(days=7)
    f_c = u.hoy_rd() + timedelta(days=7)
    st, san = ana.rpc("crear_san", p={"nombre": nombre, "modalidad": "por_numeros", "frecuencia": "semanal", "dias": u.dia_de(f_a.isoformat()),
                                       "cuota": 1000, "cupo": 3, "numeros_por_fecha": 1, "tope_por_persona": 1,
                                       "orden": "a_mano", "primer_pago": f_a.isoformat(), "mis_numeros": 1})
    if st >= 300:
        fallo("E4: Ana crea el san de comprobantes", f"{st} {msg(san)}")
        raise Corte("sin san")
    fechas = [{"n": 1, "fecha": f_a.isoformat()}, {"n": 2, "fecha": f_b.isoformat()}, {"n": 3, "fecha": f_c.isoformat()}]
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
             {"nombre": beto.nombre, "telefono": beto.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]},
             {"nombre": caro.nombre, "telefono": caro.telefono, "numeros": 1, "cobros": [{"n": 3, "numeros": 1, "pedido": True}]}]
    for fn, args in (("armar_san", dict(p_san=san, p_fechas=fechas, p_gente=gente)),):
        st, r = ana.rpc(fn, **args)
        if st >= 300:
            fallo(f"E4: {fn}", f"{st} {msg(r)}")
            raise Corte(fn)
    for P in (beto, caro):
        mm = sdb(f"miembros?san_id=eq.{san}&persona_id=eq.{P.id}&select=id")
        if not mm:
            fallo(f"E4: {P.nombre} ve su invitación", "no hay fila")
            raise Corte("sin invitación")
        st, r = P.rpc("responder_invitacion", p_miembro=mm[0]["id"], p_acepta=True)
        if st >= 300:
            fallo(f"E4: {P.nombre} acepta", f"{st} {msg(r)}")
            raise Corte("acepta")
    st, r = ana.rpc("activar_san", p_san=san)
    if st >= 300:
        fallo("E4: activar_san", f"{st} {msg(r)}")
        raise Corte("activar")
    ok("E4: san de dos fechas vencidas armado y activo (por la API, solo para preparar)")
    fe = sdb(f"fechas?san_id=eq.{san}&select=id,n&order=n")
    f1, f2 = fe[0]["id"], fe[1]["id"]
    mid = {m["persona_id"]: m["id"] for m in sdb(f"miembros?san_id=eq.{san}&select=id,persona_id")}
    rev = {v: k for k, v in mid.items()}

    def pago_de(pagador, fecha):
        r = [x for x in sdb(f"pagos?fecha_id=eq.{fecha}&select=id,estado,captura_path,de_miembro_id")
             if x["de_miembro_id"] == mid[pagador.id]]
        return r[0] if r else None

    def pagar(pagador, fecha_dia, adjunto=None, esperar_pregunta=False):
        """Entra, abre la cuota de esa fecha y paga. Devuelve la página."""
        p = u.abrir_contexto(nav, pagador)
        abrir_app(pagador)
        esperar(p, rf"Hola, {pagador.nombre}")
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(1200)
        tocar(p, rf"Cuota del \S+ {fecha_dia.day} {MESES[fecha_dia.month - 1]}", espera=25)
        esperar(p, r"Pagar mi cuota", espera=20)
        if adjunto:
            ruta, peso = imagen(p, *adjunto)
            print(f"      {pagador.nombre}: se adjunta un {adjunto[0].upper()} de {peso // 1024} KB", flush=True)
            with p.expect_file_chooser(timeout=15000) as fc:
                tocar(p, r"^Adjuntar comprobante$", espera=20)
            fc.value.set_files(ruta)
            esperar(p, r"Comprobante listo", espera=40)
            for b in (r"^Cambiar$", r"^Quitar$"):
                if not p.get_by_role("button", name=re.compile(b)).count():
                    raise AssertionError(f"no sale el botón {b}")
            u.foto(pagador, "comprobante-listo")
        tocar(p, r"^Ya pagué$", espera=20)
        p.wait_for_timeout(1500)
        pregunta = hay(p, r"¿Enviar sin comprobante\?")
        if adjunto and pregunta:
            raise AssertionError("con comprobante, «Ya pagué» preguntó «¿Enviar sin comprobante?»")
        if not adjunto:
            if not pregunta:
                raise AssertionError("sin comprobante no salió «¿Enviar sin comprobante?»")
            tocar(p, r"^Enviar así$")
        p.wait_for_timeout(4000)
        return p

    def con_comprobante(pagador, fecha_dia, fecha_id, adj, que):
        paso(pagador, f"15{que}. adjunta un {adj[0].upper()} y paga sin que pregunte", lambda: pagar(pagador, fecha_dia, adj))
        x = pago_de(pagador, fecha_id)
        chk(f"{pagador.nombre}: el pago quedó enviado con captura_path (según la base)",
            bool(x) and x["estado"] == "enviado" and bool(x.get("captura_path")), str(x and x["estado"]))
        if x and x.get("captura_path"):
            o = objeto_en_almacen(x["captura_path"])
            chk(f"{pagador.nombre}: el comprobante está en el almacén como JPEG y pesa 300 KB o menos",
                bool(o) and "jpeg" in o[0] and o[1] <= 307200, f"{o and o[0]} {o and o[1]}")
            if o:
                print(f"      comprobante de {pagador.nombre}: {o[0]}, {o[1] // 1024} KB", flush=True)

    con_comprobante(beto, f_a, f1, ("jpg", 600, 800, False), "a")                 # a) JPEG pequeño
    con_comprobante(caro, f_a, f1, ("png", 2000, 3000, True), "b")                 # b) PNG grande con ruido
    # c) sin comprobante: pregunta y «Enviar así»
    paso(ana, "15c. «Ya pagué» sin comprobante: pregunta y «Enviar así» envía", lambda: pagar(ana, f_b, None))
    x = pago_de(ana, f2)
    chk("Ana: el pago sin comprobante quedó enviado y sin captura (según la base)", bool(x) and x["estado"] == "enviado" and not x.get("captura_path"), str(x))
    paso(caro, "15c2. Caro paga la segunda fecha sin comprobante", lambda: pagar(caro, f_b, None))

    # d) quien recibe abre «Confirmar pagos» → «Ver comprobante»
    pc = u.abrir_contexto(nav, ana)

    def p15d():
        abrir_app(ana)
        esperar(pc, r"Hola, Ana")
        tocar(pc, r"pagos? por confirmar", espera=20)
        esperar(pc, r"Confirmar pagos", espera=20)
        antes = len(pc.context.pages)
        tocar(pc, r"^Ver comprobante$", espera=20)
        esperar(pc, r"Cuadro de diálogo|Comprobante de (Beto|Caro)", espera=20)   # el título de la hoja no sale en la semántica
        pc.wait_for_timeout(4000)
        u.foto(ana, "ver-comprobante")
        if len(pc.context.pages) != antes:
            raise AssertionError("«Ver comprobante» abrió una pestaña nueva")
        if hay(pc, r"No pudimos abrir el comprobante"):
            raise AssertionError("sale «No pudimos abrir el comprobante.»")
    paso(ana, "15d. «Ver comprobante» abre la hoja dentro de la app y la imagen carga", p15d, corta=False)
    try:
        tocar(pc, r"^Cerrar$", espera=5)
    except AssertionError:
        pc.keyboard.press("Escape")
    pc.wait_for_timeout(1000)
    # confirma los dos pagos de la primera fecha
    def p15d2():
        for _ in range(2):
            tocar(pc, r"^Me llegó$", espera=20)
            pc.wait_for_timeout(2500)
    paso(ana, "15d2. confirma los dos pagos de la primera fecha («Me llegó»)", p15d2, corta=False)
    for P, fid in ((beto, f1), (caro, f1)):
        x = pago_de(P, fid)
        chk(f"{P.nombre}: su pago de la primera fecha quedó confirmado (según la base)", bool(x) and x["estado"] == "confirmado", str(x and x["estado"]))

    # e) «No llegó»: Beto cobra la segunda fecha; Ana y Caro le pagaron
    pb = u.abrir_contexto(nav, beto)

    def p15e():
        abrir_app(beto)
        esperar(pb, r"Hola, Beto")
        tocar(pb, r"pagos? por confirmar", espera=20)
        esperar(pb, r"Confirmar pagos", espera=20)
        tocar(pb, r"^No llegó$", espera=20)
        esperar(pb, r"¿No te llegó el pago", espera=15)
        u.foto(beto, "no-llego-pregunta")
        tocar(pb, r"^No llegó$", indice=pb.get_by_role("button", name=re.compile(r"^No llegó$")).count() - 1)   # el del cuadro
        pb.wait_for_timeout(3000)
        u.foto(beto, "no-llego-hecho")
    paso(beto, "15e. «No llegó» pide confirmación y la confirma", p15e, corta=False)
    ya = [pago_de(P, f2) for P in (ana, caro)]
    estados = sorted(x["estado"] for x in ya if x)
    chk("Solo un pago de la segunda fecha pasó a no llegado; el otro sigue enviado (según la base)",
        len(estados) == 2 and estados.count("enviado") == 1 and any(e in ("no_llego", "no llegó") for e in estados), str(estados))


def main():
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno (URL o llaves)")
        print("RESULTADO: 0 bien, 1 mal, 0 saltos")
        return 1
    from playwright.sync_api import sync_playwright
    ana, beto, caro = u.Robot("a", "Ana"), u.Robot("b", "Beto"), u.Robot("c", "Caro")
    creadas = []
    sucio = False
    print(f"corrida {u.CORRIDA}", flush=True)
    try:
        for p in (ana, beto, caro):
            u.crear_cuenta(p)
            creadas.append(p)
        ok(f"se crearon {len(creadas)} cuentas de prueba y entraron")
        with sync_playwright() as pw:
            nav = u.lanzar(pw)
            try:
                est = {}
                for nombre_etapa, f in (("E1", e1), ("E2", e2), ("E3", e3), ("E4", e4)):
                    try:
                        if nombre_etapa == "E1":
                            f(nav, ana, beto, caro, est)
                        elif est.get("san") or nombre_etapa == "E4":
                            f(nav, ana, beto, caro, est)
                        else:
                            salto(nombre_etapa, "no hay san de E1")
                    except Corte:
                        print(f"      (se corta {nombre_etapa})", flush=True)
                    except Exception as e:
                        fallo(nombre_etapa, f"{type(e).__name__} {e}")
            finally:
                for p in creadas:
                    u.cerrar_contexto(p)
                nav.close()
    except Exception as e:
        fallo("preparación", f"{type(e).__name__} {e}")
    finally:
        sucio = u.limpiar(creadas)
    mal = u.pn.mal + (1 if sucio else 0)
    print(f"RESULTADO: {u.pn.bien} bien, {mal} mal, {u.pn.saltos} saltos", flush=True)
    return 1 if mal else 0


if __name__ == "__main__":
    sys.exit(main())
