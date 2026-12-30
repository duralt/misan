"""R31: «¿Quién le paga a quién?» (0.46.0)."""
import os
import re

import galeria as g
import util as u
from util import hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, pant
from aceptacion_partes.asistente import miembros_de, toco
from aceptacion_partes.ayudas_de_capturas import fecha_en, volcar_png
from aceptacion_partes.ayudas_de_pagos import comprobante
from aceptacion_partes.por_numeros import R26_TAG, _r26_diag, _r26_icono, _r26_texto, _r26_ver


# ------------------------------------------------------------------ R31: el reparto de cada fecha, para quien organiza
CAPTURAS_0460 = os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "capturas-0460")
R31_FILA = r"¿Quién le paga a quién\?"
R31_ESTADOS = r"(Pagó|Por confirmar|No llegó|Falta)"
# San por números: 12 números, 4 por fecha (3 fechas), cuota RD$1,000. (nombre, apellido, números, fecha en que cobra)
# En la fecha 1 cobran Berta (le llegan RD$6,000) y Carlos (RD$2,000); pagan Dora 3,000, Olga 2,000, Elena 2,000 y Fabio 1,000.
# Con la regla de antes alguien partía su pago en dos; con la nueva hay un reparto exacto de un pago por persona.
R31_GENTE = [("Olga", "Prado", 2, 3), ("Berta", "Lima", 3, 1), ("Carlos", "Ramos", 1, 1), ("Dora", "Santos", 3, 2),
             ("Elena", "Mota", 2, 3), ("Fabio", "Nova", 1, 2)]


def _r31_corto(nombre_completo):
    partes = nombre_completo.split()
    return f"{partes[0]} {partes[-1][0]}."


def _r31_foto(p, nombre):
    """Guarda robots/capturas-0460/<nombre>.png y la vuelca al registro (como R26). No hace fallar el recorrido."""
    try:
        os.makedirs(CAPTURAS_0460, exist_ok=True)
        g.estable(p, 4)
        p.screenshot(path=os.path.join(CAPTURAS_0460, nombre + ".png"))
        volcar_png(nombre, p)
        print(f"DIAG R31 captura {nombre}.png", flush=True)
    except Exception as ex:
        print(f"DIAG R31 captura {nombre} NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)


def _r31_alto(p, alto):
    """Alto de la página: muy alta para que la lista construya todas sus filas sin desplazarse."""
    p.set_viewport_size({"width": 390, "height": alto})
    p.wait_for_timeout(1200)


def _r31_ahora(cuenta, nombre_san, quien):
    """Abre el san en la pestaña «Ahora» y espera a que carguen las cuotas de la fecha."""
    p = g.a_san(cuenta, nombre_san)
    toco(p, r"^Ahora$", f"{quien}: pestaña «Ahora» del san")
    _r31_alto(p, 1800)
    _r26_ver(p, r"Cuotas del ", f"{quien}: «Ahora» debe mostrar «Cuotas del …»", espera=20)
    p.wait_for_timeout(1500)
    print(f"DIAG R31 «Ahora» de {quien}: {pant(p, 700)}", flush=True)
    return p


def _r31_abrir(D, nombre_san, momento):
    """Quien organiza: san → «Ahora» → «¿Quién le paga a quién?» (contexto nuevo: se vuelve a leer del servidor)."""
    p = _r31_ahora(D, nombre_san, f"quien organiza ({momento})")
    toco(p, R31_FILA, f"{momento}: en «Ahora» debe estar la fila «¿Quién le paga a quién?»")
    _r26_ver(p, r"Fecha 1 de 3", f"{momento}: la pantalla debe abrir en la próxima fecha («Fecha 1 de 3»)", espera=25)
    _r26_ver(p, r"Cuadra\W+RD\$|No cuadra|nadie le paga|El reparto llega en un momento",
             f"{momento}: la pantalla debe terminar de cargar el reparto", espera=25)
    p.wait_for_timeout(1500)
    _r26_diag(p, "reparto " + momento)
    return p


def _r31_mirar_fecha(p, filas, estados, momento, faltas):
    """Compara la pantalla con las filas del servidor de esa fecha. `estados` = {quien paga: estado}; los demás, «Falta»."""
    t = _r26_texto(p)
    print(f"DIAG R31 pantalla {momento}: {t[:1200]}", flush=True)
    if not re.search(R31_FILA, t):
        faltas.append(f"{momento}: falta el título «¿Quién le paga a quién?»")
    cobradores = {}
    for f in filas:
        cobradores.setdefault(f["cobra_nombre"], []).append(f)
    dice_cobran = "cobra 1 persona" if len(cobradores) == 1 else f"cobran {len(cobradores)} personas"
    if dice_cobran not in t:
        faltas.append(f"{momento}: el encabezado debe decir «{dice_cobran}»")
    for cobra, suyas in cobradores.items():
        k = float(suyas[0]["cobra_numeros"])
        titulo = f"{cobra} · " + ("1 número" if k == 1 else f"{k:g} números")
        if t.count(titulo) != 1:
            faltas.append(f"{momento}: debe haber un solo bloque «{titulo}» (salen {t.count(titulo)})")
        pagaron = sum(1 for f in suyas if estados.get(f["de_nombre"]) == "Pagó")
        quienes = "Le paga 1 persona" if len(suyas) == 1 else f"Le pagan {len(suyas)} personas"
        como = ("ninguna ha pagado" if pagaron == 0 else "todas pagaron" if pagaron == len(suyas) > 1
                else "1 ya pagó" if pagaron == 1 else f"{pagaron} ya pagaron")
        if f"{quienes} · {como}" not in t:
            faltas.append(f"{momento}: en el bloque de {cobra} debe decir «{quienes} · {como}»")
    for f in filas:
        nom, monto = f["de_nombre"], f"RD\\${int(f['monto']):,}"
        # el orden en que se leen el monto y el estado dentro de una fila no se da por sabido: valen los dos
        rx = rf"{re.escape(nom)}\W+(?:{R31_ESTADOS}\W+{monto}|{monto}\W+{R31_ESTADOS})(?![\d,])"
        vistos = [a or b for a, b in re.findall(rx, t)]
        quiero = estados.get(nom, "Falta")
        if vistos != [quiero]:
            faltas.append(f"{momento}: {nom} debe salir UNA vez con «{quiero}» y RD${int(f['monto']):,} (se lee: {vistos})")
    total = sum(int(f["monto"]) for f in filas)
    if not re.search(rf"(?<!No )Cuadra\W+RD\${total:,} en {len(filas)} pagos", t):
        faltas.append(f"{momento}: el pie debe decir «Cuadra · RD${total:,} en {len(filas)} pagos»")


def _r31(faltas):
    nombre_san = "San R31"
    cuentas = {}
    for i, (nom, ape, _, _) in enumerate(R31_GENTE):
        cuentas[nom] = g.cuenta(f"r31{chr(ord('a') + i)}", nom, ape, creadas=g.CREADAS)
        g.cuenta_de_cobro(cuentas[nom], "Banco Popular", f"78031000{i:02d}")
    D = cuentas["Olga"]
    s = g.crear_san(D, nombre_san, modalidad="por_numeros", cupo=12, numeros_por_fecha=4, tope_por_persona=3, orden="a_mano",
                    medios=False, mis_numeros=2, cuota=1000, pago_via="directo", primer_pago=g.hoy().isoformat())
    gente = []
    for nom, ape, numeros, n in R31_GENTE:
        fila = {"nombre": "Yo", "yo": True} if nom == "Olga" else {"nombre": f"{nom} {ape}", "telefono": cuentas[nom].telefono}
        fila.update(numeros=numeros, cobros=[{"n": n, "numeros": numeros, "pedido": True}])
        gente.append(fila)
    g.armar(D, s, g.fechas_semanales(g.hoy(), 3), gente)
    for nom, c in cuentas.items():
        if nom != "Olga":
            g.aceptar(s, c)
    st, x = D.rpc("activar_san", p_san=s)
    exige(st < 300, "preparación: «activar_san» debe dejar el san andando", None, f"HTTP {st} «{u.msg(x)[:120]}»")
    for c in cuentas.values():
        c.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    ms = miembros_de(s)
    exige(len(ms) == 6 and all(m["estado"] == "activo" for m in ms), "preparación: seis miembros activos", None,
          str([(m["nombre"], m["estado"]) for m in ms]))
    mid = {nom: g.miembro_de(s, c) for nom, c in cuentas.items()}
    fechas = sorted(g.sdb(f"fechas?san_id=eq.{s}&select=*") or [], key=lambda f: f["n"])
    exige(len(fechas) == 3, "preparación: el san debe tener 3 fechas", None, f"{len(fechas)} fechas")
    print("DIAG R31 fechas: " + "; ".join(f"{f['n']}: {f['fecha']} (reparto {f.get('reparto')})" for f in fechas), flush=True)

    # ---- a. por servidor, las tres fechas
    repartos = []
    for f in fechas:
        st, x = D.rpc("reparto_del_san", p_san=s, p_fecha=f["id"])
        filas = u.lista(x)
        exige(st < 300 and filas, f"quien organiza debe recibir «reparto_del_san» de la fecha {f['n']}", None, f"HTTP {st} «{u.msg(x)[:150]}»")
        repartos.append(filas)
        print(f"DIAG R31 reparto fecha {f['n']}: " + "; ".join(
            f"{r['de_nombre']}→{r['cobra_nombre']} {r['monto']} ({r['via']}, {r['estado']}, neto {r['cobra_neto']})" for r in filas), flush=True)
        pagan = [r["de_miembro_id"] for r in filas]
        if len(pagan) != len(set(pagan)):
            faltas.append(f"fecha {f['n']}: cada quien que paga debe salir UNA sola vez en el reparto")
        for cobra in {r["cobra_id"] for r in filas}:
            suyas = [r for r in filas if r["cobra_id"] == cobra]
            suma = sum(int(r["monto"]) for r in suyas)
            if suma != int(suyas[0]["cobra_neto"]):
                faltas.append(f"fecha {f['n']}: a {suyas[0]['cobra_nombre']} le deben llegar {suyas[0]['cobra_neto']} y sus pagos suman {suma}")
        for nom, c in cuentas.items():
            suyas = [r for r in filas if r["de_miembro_id"] == mid[nom]]
            st, x = c.rpc("mis_pagos_de_fecha", p_fecha=f["id"])
            mios = u.lista(x)
            dice = [(m.get("para_miembro_id"), int(m.get("monto"))) for m in mios]
            if st >= 300 or dice != [(r["cobra_id"], int(r["monto"])) for r in suyas]:
                faltas.append(f"fecha {f['n']}: «mis_pagos_de_fecha» de {nom} no coincide con su fila del reparto "
                              f"(HTTP {st}; le dice {[(m.get('para_nombre'), m.get('monto')) for m in mios]}; "
                              f"reparto {[(r['cobra_nombre'], r['monto']) for r in suyas]})")
    netos = sorted((r["cobra_nombre"], int(r["cobra_neto"])) for r in {r["cobra_id"]: r for r in repartos[0]}.values())
    esperado = [(_r31_corto("Berta Lima"), 6000), (_r31_corto("Carlos Ramos"), 2000)]
    exige(netos == esperado and len(repartos[0]) == 4, "fecha 1: deben cobrar Berta (6,000) y Carlos (2,000) con cuatro pagos", None,
          f"netos {netos}; {len(repartos[0])} filas")
    st, x = cuentas["Elena"].rpc("reparto_del_san", p_san=s, p_fecha=fechas[0]["id"])
    print(f"DIAG R31 «reparto_del_san» de quien solo participa: HTTP {st} «{u.msg(x)[:120]}»", flush=True)
    if st < 300 or "Solo quien organiza" not in u.msg(x):
        faltas.append(f"a quien solo participa «reparto_del_san» debe darle «Solo quien organiza puede ver el reparto» (HTTP {st})")

    # ---- c. por pantalla, quien solo participa no tiene la fila
    pe = _r31_ahora(cuentas["Elena"], nombre_san, "quien solo participa")
    if hay(pe, R31_FILA):
        faltas.append("quien solo participa NO debe ver «¿Quién le paga a quién?» en «Ahora»")
    u.cerrar_contexto(cuentas["Elena"])

    # ---- b y d. por pantalla, quien organiza
    pagador = _r31_corto("Dora Santos")
    suya = next((r for r in repartos[0] if r["de_nombre"] == pagador), None)
    exige(suya is not None and suya["cobra_nombre"] == _r31_corto("Berta Lima"), "fecha 1: Dora debe pagarle a Berta", None,
          str([(r["de_nombre"], r["cobra_nombre"]) for r in repartos[0]]))
    p = _r31_abrir(D, nombre_san, "sin pagos")
    _r31_mirar_fecha(p, repartos[0], {}, "sin pagos", faltas)
    _r31_alto(p, 844)
    _r31_foto(p, "0460-quien-le-paga-a-quien")
    _r31_alto(p, 1800)
    _r31_foto(p, "0460-quien-le-paga-a-quien-completa")
    # pasar a la fecha siguiente y volver
    antes = _r26_texto(p)
    exige(fecha_en(antes, fechas[0]["fecha"]), "el encabezado debe llevar el día de la fecha 1", p)
    _r26_icono(p, "Fecha siguiente", "debe poder tocarse «Fecha siguiente»")
    _r26_ver(p, r"Fecha 2 de 3", "tras «Fecha siguiente» el encabezado debe decir «Fecha 2 de 3»", espera=25)
    _r26_ver(p, r"Cuadra\W+RD\$[\d,]+ en \d+ pagos", "la fecha 2 debe cargar su reparto", espera=25)
    p.wait_for_timeout(1500)
    if not fecha_en(_r26_texto(p), str(fechas[1]["fecha"])):
        faltas.append("fecha 2: el encabezado no lleva el día de la fecha 2")
    _r31_mirar_fecha(p, repartos[1], {}, "fecha 2", faltas)
    _r26_icono(p, "Fecha anterior", "debe poder tocarse «Fecha anterior»")
    _r26_ver(p, r"Fecha 1 de 3", "tras «Fecha anterior» debe volver a «Fecha 1 de 3»", espera=20)

    # un pago: «Por confirmar» y, tras confirmar quien cobra, «Pagó»
    # quien cobra tiene cuenta de banco: el servidor pide el comprobante de la transferencia
    comp = comprobante(cuentas["Dora"], False)   # sin ruido: se sube directo y el almacén solo admite 300 KB
    pago = g.pagar(cuentas["Dora"], fechas[0]["id"], mid["Berta"], comp)
    u.cerrar_contexto(cuentas["Dora"])
    exige(pago, "Dora debe poder enviar su pago (enviar_pago)", None, "el servidor no lo aceptó")
    p = _r31_abrir(D, nombre_san, "pago enviado")
    _r31_mirar_fecha(p, repartos[0], {pagador: "Por confirmar"}, "pago enviado", faltas)
    g.confirmar(cuentas["Berta"], pago)
    est = (g.sdb(f"pagos?id=eq.{pago}&select=estado") or [{}])[0].get("estado")
    exige(est == "confirmado", "Berta debe poder confirmar el pago (revisar_pago)", None, f"estado {est}")
    p = _r31_abrir(D, nombre_san, "pago confirmado")
    _r31_mirar_fecha(p, repartos[0], {pagador: "Pagó"}, "pago confirmado", faltas)
    _r31_alto(p, 844)
    u.cerrar_contexto(D)


def r31():
    faltas = []
    antes = R26_TAG[0]
    R26_TAG[0] = "R31"   # los DIAG de las ayudas _r26_* salen con el nombre de este recorrido
    try:
        _r31(faltas)
    except Falla as f:
        if not faltas:
            raise
        raise Falla("; ".join(faltas + [f.paso])[:1100], f.se_lee, f.base)
    finally:
        R26_TAG[0] = antes
    if faltas:
        raise Falla("; ".join(faltas)[:1100], "", "")
