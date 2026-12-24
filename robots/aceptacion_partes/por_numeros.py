"""R26: el san por números."""
import os
import re
import time

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido, pant
from aceptacion_partes.asistente import (
    iniciar_nuevo, marcar_sorteo_con_fecha, pregunta_actual, responder, sigue_en_orden, sortear_y_seguir, toco,)
from aceptacion_partes.ayudas_de_pagos import MESES_LARGOS, armar_textos, mis_avisos
from aceptacion_partes.ayudas_de_capturas import volcar_png


# ------------------------------------------------------------------ R26: san por números 0.42.0 (duración, fecha preferida, «Tu fecha de cobro»)
CAPTURAS_0420 = os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "capturas-0420")
R26_FOTOS = []   # las capturas que de verdad salieron
R26_TAG = ["R26"]   # con qué nombre salen los DIAG de las ayudas _r26_* (R27 las reutiliza y pone el suyo mientras corre)
R26_OBLIGADAS = ("1-duracion", "2-duracion-cambiada", "3-fecha-me-da-igual", "4-fecha-pedida", "5-tu-fecha-de-cobro", "6-pedir-el-cambio")


def _r26_diag(p, etiqueta):
    print(f"DIAG {R26_TAG[0]} {etiqueta} — se lee: {pant(p, 900)}", flush=True)
    botones = re.sub(r"\s+", " ", u.botones(p))   # un nombre con salto de línea partía la línea DIAG
    print(f"DIAG {R26_TAG[0]} {etiqueta} — botones: {botones}", flush=True)


def _r26_foto(p, nombre):
    """Guarda robots/capturas-0420/<nombre>.png y la vuelca al registro (el flujo no sube esa carpeta). No hace fallar el recorrido."""
    try:
        os.makedirs(CAPTURAS_0420, exist_ok=True)
        g.estable(p, 4)
        p.screenshot(path=os.path.join(CAPTURAS_0420, nombre + ".png"))
        R26_FOTOS.append(nombre)
        volcar_png(nombre if nombre.startswith(("r27-", "r28-")) else "r26-" + nombre, p)
        print(f"DIAG {R26_TAG[0]} captura {nombre}.png", flush=True)
    except Exception as ex:
        print(f"DIAG {R26_TAG[0]} captura {nombre} NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)


def _r26_texto(p):
    return re.sub(r"\s+", " ", " | ".join(u.leidos(p)))


def _r26_ver(p, patron, paso, espera=15):
    """Como veo(), pero sobre toda la pantalla junta (un rótulo puede venir partido en varios nodos)."""
    rx = re.compile(patron)
    fin = time.time() + espera
    while True:
        t = _r26_texto(p)
        if rx.search(t):
            return t
        if time.time() > fin:
            _r26_diag(p, "NO SALIÓ " + patron)
            raise Falla(paso, leido(p, 500), f"se esperaba «{patron}»")
        p.wait_for_timeout(400)


def _r26_nota(p, patron, que, espera=8):
    """Un rótulo del que el robot no está seguro: si no sale, queda anotado con lo que se lee y el recorrido SIGUE."""
    rx = re.compile(patron)
    fin = time.time() + espera
    while True:
        if rx.search(_r26_texto(p)):
            return True
        if time.time() > fin:
            print(f"DIAG {R26_TAG[0]} AVISO {que}: no salió «{patron}» (no hace fallar)", flush=True)
            _r26_diag(p, que)
            return False
        p.wait_for_timeout(400)


def _r26_bajar_hasta(p, patron, pasos=6):
    """Baja con la rueda hasta que se lea `patron` (la lista no construye lo que queda muy abajo)."""
    for _ in range(pasos):
        if re.search(patron, _r26_texto(p)):
            return
        g.rodar(p, 400)
        p.wait_for_timeout(600)


def _r26_sale(nombre, texto):
    """¿Sale esta persona en `texto`? Con el nombre completo o el corto del servidor («Marta R.»)."""
    partes = nombre.split()
    corto = rf"{re.escape(partes[0])} {re.escape(partes[-1][0])}\." if len(partes) > 1 else re.escape(nombre)
    return re.search(rf"{re.escape(nombre)}|{corto}", texto) is not None


def _r26_icono(p, nombre, paso):
    """Botón que solo tiene icono («Una fecha menos», «Uno más»): su nombre es el de la ayuda emergente."""
    try:
        tocar(p, rf"^{nombre}", espera=8)
        return
    except AssertionError:
        pass
    try:
        u.pulsar(p.locator(f'flt-semantics[title="{nombre}"], flt-semantics[aria-label*="{nombre}"]').first)
    except Exception:
        _r26_diag(p, "sin botón " + nombre)
        raise Falla(paso, leido(p, 500), f"no hay botón «{nombre}»")


def _r26_dia(iso):
    return f"{int(str(iso)[8:10])} de {MESES_LARGOS[int(str(iso)[5:7]) - 1]}"


def _r26_miembros(s):
    return g.sdb(f"miembros?san_id=eq.{s}&select=id,nombre,estado,numeros,persona_id,fecha_pref")


def _r26_crear(D, nombre, fotos=True, en_resumen=None):
    """El paso a paso de «Nuevo san»: 8 números, 4 fechas (2 por fecha), sorteo, con fecha preferida, cada quien entra."""
    p = g.abrir(D)
    iniciar_nuevo(p)
    visto = set()
    for _ in range(30):
        t = pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            t = pregunta_actual(p)
        if t is None:
            _r26_diag(p, "pregunta no reconocida")
            raise Falla("Nuevo san: no se reconoce la pregunta", leido(p, 500))
        print(f"DIAG {R26_TAG[0]} pregunta «{t}»", flush=True)
        if t.startswith("Así queda"):
            break
        visto.add(t)
        if t.startswith("¿Cuántas fechas"):
            _r26_ver(p, r"La app te propone una\. Cámbiala si quieres\.", "duración: debe salir la ayuda «La app te propone una…»")
            _r26_ver(p, r"(?:^|\| )8[ |]*fechas(?: \||$)", "duración: con 8 números la app debe proponer 8 fechas")
            _r26_ver(p, r"Con 8 números puede durar 2, 4 o 8 fechas", "duración: debe salir la nota de las duraciones que reparten parejo")
            _r26_diag(p, "duración al entrar")
            if fotos:
                _r26_foto(p, "1-duracion")
            _r26_icono(p, "Una fecha menos", "duración: debe poder tocarse «Una fecha menos»")
            _r26_ver(p, r"(?:^|\| )4[ |]*fechas(?: \||$)", "duración: tras «Una fecha menos» deben quedar 4 fechas")
            _r26_ver(p, r"Cobran en cada fecha[\s|]*2 números", "duración: con 4 fechas deben cobrar 2 números en cada una")
            _r26_diag(p, "duración cambiada")
            if fotos:
                _r26_foto(p, "2-duracion-cambiada")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿Cómo se decide"):
            rotulo = r"Dejar que cada quien diga cuándo prefiere cobrar"
            _r26_ver(p, rotulo, "orden: debe estar el interruptor «Dejar que cada quien diga cuándo prefiere cobrar»")
            _r26_ver(p, r"No es seguro: si varios piden la misma fecha, se sortea entre ellos\.", "orden: debe salir la aclaración del interruptor")
            _r26_diag(p, "orden antes del interruptor")
            marcar_sorteo_con_fecha(p)   # como una persona: primero marca el sorteo y luego enciende el interruptor
            _r26_diag(p, "orden tras el interruptor")
            if sigue_en_orden(p) and hay(p, r"^Seguir$"):
                tocar(p, r"^Seguir$", espera=8)
            else:
                sortear_y_seguir(p)
        elif t.startswith("¿Cuántos números puede"):
            tocar(p, r"^Hasta 2 números", espera=8)
        elif t.startswith("¿Quién reparte"):
            tocar(p, r"^Cada quien elige al entrar", espera=8)
        else:
            responder(p, t, nombre, True)
        p.wait_for_timeout(1500)
    exige(pregunta_actual(p) == "Así queda tu san", "Nuevo san: no se llegó a «Así queda tu san»", p)
    exige("¿Cuántas fechas" in (x[:len("¿Cuántas fechas")] for x in visto), "Nuevo san por números: no se preguntó «¿Cuántas fechas dura el san?»", p)
    resumen = re.sub(r"\s+", " ", armar_textos(p))
    print(f"DIAG {R26_TAG[0]} resumen: {resumen[:900]}", flush=True)
    exige(re.search(r"Fecha preferida[\s|]*Cada quien la dice", resumen) is not None,
          "resumen: «Fecha preferida» debe decir «Cada quien la dice»", p, "el interruptor no quedó encendido")
    if en_resumen:   # R27: hace algo en el resumen antes de crear (y deja la pantalla otra vez en el resumen)
        en_resumen(p)
    tocar(p, r"^Crear san$", espera=8)
    return p


def _r26_cobra_cuadra(p, etiqueta):
    """La fila «Cobras RD$T una vez · C × RD$Q» debe repetir la cantidad C elegida arriba («C · Pagas RD$P cada …»;
    Q es lo que cobra un número): T = C × Q, y T es P por las fechas del san. Baja (o sube) solo si algo no está a la vista."""
    cant = r"(medio número|½ número|(?<![\d½])(?:\d+½?|½) números?)"
    rx_paga = cant + r" · Pagas RD\$([\d,]+)"
    rx_cobra = r"Cobras RD\$([\d,]+) una vez[\s|]*" + cant + r" × RD\$([\d,]+)"
    rx_fila = r"Cobras RD\$([\d,]+) una vez[\s|]*([^|]*?) × RD\$([\d,]+)"   # lo que diga, para contarlo en el fallo
    t = _r26_texto(p)
    paga = re.search(rx_paga, t)
    if not re.search(rx_fila, t):
        _r26_bajar_hasta(p, r"Cobras RD\$[\d,]+ una vez")
        t = _r26_texto(p)
    cobra = re.search(rx_cobra, t)
    fila = cobra or re.search(rx_fila, t)
    paga = paga or re.search(rx_paga, t)
    if not paga:   # al bajar se quedó arriba el contador
        g.rodar(p, -1500)
        p.wait_for_timeout(600)
        paga = re.search(rx_paga, _r26_texto(p))
    num = lambda x: int(x.replace(",", ""))
    C1, P = (paga[1], num(paga[2])) if paga else (None, None)
    T, C2, Q = (num(fila[1]), fila[2], num(fila[3])) if fila else (None, None, None)
    print(f"DIAG {R26_TAG[0]} cobra: C1={C1} P={P} T={T} C2={C2} Q={Q}", flush=True)
    exige(paga is not None and fila is not None,
          f"{etiqueta}: la invitación debe decir «N números · Pagas RD$…» y «Cobras RD$… una vez» con «N números × RD$…»", p)
    dice = C1.split()[0]
    n = 0.5 if dice in ("medio", "½") else float(dice.replace("½", ".5"))
    bien = cobra is not None and C2 == C1 and T == n * Q and T >= P and T % P == 0
    esperado = f"«Cobras RD$… una vez» y «{C1} × RD$…», con el total igual a la cantidad por lo que cobra un número"
    if C2 and C2.isdigit():   # el formato viejo «fechas × pago»: se sabe cuánto debía decir
        total = P * int(C2)
        esperado = f"«Cobras RD${total:,} una vez» y «{C1} × RD${int(total / n):,}»"
    exige(bien, f"{etiqueta}: con «{C1} · Pagas RD${P:,}» la invitación debe decir {esperado}; "
                f"dice «Cobras RD${T:,} una vez» y «{C2} × RD${Q:,}»", p)


def _r26_entrar(I, clave, s, cuantos, pedir=None, fechas=None, etiqueta="", capturar=False, solo_queda=False):
    """Una persona entra por el enlace general, toma `cuantos` números y en el paso 2 pide la fecha `pedir` (nulo: «Me da igual»)."""
    pi = g.contexto(I)
    I.pagina = pi
    u.abrir_app(I, "#/u/" + clave.replace("-", "").upper())
    _r26_ver(pi, r"te invita a su san|te invitó", f"{etiqueta}: el enlace general debe abrir la tarjeta del san", espera=20)
    pi.wait_for_timeout(1500)
    toco(pi, r"^Aceptar invitación$", f"{etiqueta}: tocar «Aceptar invitación»")
    pi.wait_for_timeout(1500)
    g.rodar(pi, 1500)   # «¿Cuántos números quieres llevar?» sale al final de la tarjeta
    pi.wait_for_timeout(800)
    _r26_bajar_hasta(pi, r"¿Cuántos números quieres llevar\?")
    _r26_nota(pi, r"¿Cuántos números quieres llevar\?", etiqueta + " cantidad")
    _r26_diag(pi, etiqueta + " cantidad")
    if cuantos == 2:
        _r26_icono(pi, "Uno más", f"{etiqueta}: subir a 2 números")
        pi.wait_for_timeout(600)
    if solo_queda:   # queda 1 y el tope es 2: «+» ofrece tomar lo que queda (la captura 4b es opcional)
        try:
            _r26_icono(pi, "Uno más", f"{etiqueta}: pedir más de lo que queda")
            if _r26_nota(pi, r"Solo queda[n]? 1[^|]{0,20}¿l[oa]s? tomas\?", etiqueta + " solo queda"):
                _r26_diag(pi, etiqueta + " solo queda")
                _r26_foto(pi, "4b-solo-quedan")
            g.opt(pi, r"^Sí, l[oa]s? tomo$", 3)   # con o sin captura, el diálogo no puede quedar tapando «Seguir»
            pi.wait_for_timeout(1000)
        except Falla as f:
            print(f"DIAG {R26_TAG[0]} AVISO 4b no salió: {f.paso}", flush=True)
    _r26_nota(pi, rf"(?<![\d½]){cuantos} números? · Pagas RD\$", etiqueta + " cantidad elegida")   # la cantidad la comprueba la base
    _r26_cobra_cuadra(pi, etiqueta)
    toco(pi, r"^Seguir$", f"{etiqueta}: con fecha preferida el botón debe decir «Seguir»")
    _r26_ver(pi, r"¿Cuándo prefieres cobrar\?", f"{etiqueta}: debe salir el paso «¿Cuándo prefieres cobrar?» (el interruptor está encendido)")
    for patron in (r"Paso 2 de 2", r"Me da igual", r"La rifa decide mi fecha\.", r"O dinos cuál prefieres", r"se hará lo posible",
                   rf"Llevas {cuantos} números?[ |]*· cobras RD\$"):
        _r26_nota(pi, patron, etiqueta + " paso 2", espera=4)
    pi.wait_for_timeout(1200)   # el botón queda apagado un momento
    _r26_diag(pi, etiqueta + " paso 2")
    if capturar:
        exige(", contigo" not in _r26_texto(pi), f"{etiqueta}: al entrar al paso 2 debe estar marcado «Me da igual» (ninguna fecha elegida)", pi)
        _r26_foto(pi, "3-fecha-me-da-igual")
    if pedir is not None:
        dia = _r26_dia(fechas[pedir - 1]["fecha"])
        antes = int(fechas[pedir - 1].get("pedidas") or 0)
        _r26_bajar_hasta(pi, rf"\b{dia}\b")
        if antes == 1:
            _r26_nota(pi, rf"\b{dia}\W+La pidió 1", etiqueta + " la fecha ya pedida")
        toco(pi, rf"^{dia}\b", f"{etiqueta}: elegir el {dia}")
        cuenta = "La pidió 1" if antes == 0 else f"La pidieron {antes + 1}"
        pi.wait_for_timeout(800)
        _r26_nota(pi, rf"\b{dia}\W+{cuenta}, contigo", etiqueta + " fecha elegida")   # lo guardado se comprueba en la base
        _r26_diag(pi, etiqueta + " fecha elegida")
        if capturar:
            _r26_foto(pi, "4-fecha-pedida")
    toco(pi, r"^Aceptar invitación$", f"{etiqueta}: tocar «Aceptar invitación» en el paso 2")
    fin = time.time() + 20
    while True:
        mias = [m for m in _r26_miembros(s) if m.get("persona_id") == I.id]
        if mias and mias[0].get("fecha_pref") == pedir or time.time() > fin:
            break
        pi.wait_for_timeout(1000)
    pi.wait_for_timeout(1500)
    _r26_diag(pi, etiqueta + " tras aceptar")
    visto = "; ".join(f"{m['nombre']}:{m['estado']}/{m['numeros']}n/pref {m.get('fecha_pref')}" for m in mias) or "sin fila"
    exige(len(mias) == 1 and mias[0]["estado"] == "activo" and float(mias[0]["numeros"]) == cuantos,
          f"{etiqueta}: debe quedar UNA vez, activo, con {cuantos} números", pi, visto)
    exige(mias[0].get("fecha_pref") == pedir, f"{etiqueta}: miembros.fecha_pref debe quedar en {pedir}", pi, visto)
    u.cerrar_contexto(I)


def r26():
    nombre = "San R26"
    D = g.cuenta("r26d", "Carmen", "Díaz", creadas=g.CREADAS)
    gente = [g.cuenta("r26a", "Marta", "Reyes", creadas=g.CREADAS), g.cuenta("r26b", "Julio", "Santana", creadas=g.CREADAS),
             g.cuenta("r26c", "Rosa", "Peña", creadas=g.CREADAS), g.cuenta("r26e", "Luis", "Mota", creadas=g.CREADAS)]

    # ---- 1. quien organiza crea el san con el paso a paso
    p = _r26_crear(D, nombre)
    # Con «Cada quien elige al entrar» la app va directo a la pantalla del san («¿Cómo vas a llenar tu san?» solo sale si reparte quien organiza)
    filas = []
    for _ in range(30):
        filas = g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=id") or []
        if filas:
            break
        p.wait_for_timeout(1000)
    _r26_nota(p, r"Para empezar faltan 7 números", "pantalla del san tras «Crear san»", espera=20)
    _r26_diag(p, "san recién creado")
    filas = g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=*") or []
    exige(len(filas) == 1, "debe quedar UN san en la base", p, f"{len(filas)} sanes")
    san = filas[0]
    s = san["id"]
    esperado = {"modalidad": "por_numeros", "cupo": 8, "numeros_por_fecha": 2, "cuota": 2500, "orden": "sorteo_app", "pide_fecha": True, "entran_solos": True}
    mal = [f"{k}: debe ser {v}, base {san.get(k)}" for k, v in esperado.items() if str(san.get(k)) != str(v)]
    exige(not mal, "la base no coincide con lo respondido", p, "; ".join(mal))
    u.cerrar_contexto(D)
    clave = g.clave_de(s)
    st, x = u.http("POST", "/rest/v1/rpc/fechas_para_pedir", {"p_clave": clave}, llave=u.ANON)
    fechas = x.get("fechas") if st < 300 and isinstance(x, dict) else None
    exige(fechas and len(fechas) == 4 and x.get("pide_fecha") is True, "fechas_para_pedir debe dar 4 fechas y pide_fecha", None, f"HTTP {st}: {str(x)[:200]}")

    # ---- 2. entran cuatro por el enlace general: 1 (quien organiza) + 2 + 2 + 2 + 1 = 8. Dos piden la 2.ª fecha, donde solo cabe uno.
    _r26_entrar(gente[0], clave, s, 2, pedir=2, fechas=fechas, etiqueta="persona 1", capturar=True)
    st, x = u.http("POST", "/rest/v1/rpc/fechas_para_pedir", {"p_clave": clave}, llave=u.ANON)
    exige(st < 300 and isinstance(x, dict) and int(x["fechas"][1]["pedidas"]) == 1, "la 2.ª fecha debe constar pedida por 1", None, f"HTTP {st}: {str(x)[:200]}")
    _r26_entrar(gente[1], clave, s, 2, pedir=2, fechas=x["fechas"], etiqueta="persona 2")
    _r26_entrar(gente[2], clave, s, 2, etiqueta="persona 3")
    _r26_entrar(gente[3], clave, s, 1, etiqueta="persona 4", solo_queda=True)

    # ---- 3. quien organiza hace el sorteo
    q = g.a_san(D, nombre)
    _r26_diag(q, "san antes de sortear")
    toco(q, r"^Sortear$", "quien organiza debe poder tocar «Sortear»", espera=15)
    hecho = []
    for _ in range(30):
        hecho = g.sdb(f"sorteos?san_id=eq.{s}&select=id") or []
        if hecho:
            break
        q.wait_for_timeout(1000)
    _r26_nota(q, r"Así quedó", "tras «Sortear»")
    _r26_diag(q, "tras «Sortear»")
    exige(len(hecho) == 1, "tocar «Sortear» debe hacer el sorteo en el servidor", q, f"{len(hecho)} sorteos")
    u.cerrar_contexto(D)

    ms = [m for m in _r26_miembros(s) if m["estado"] in ("activo", "invitado")]
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(id,n,fecha,san_id)&fechas.san_id=eq.{s}") or []
    nom = {m["id"]: m["nombre"] for m in ms}
    reparto = "; ".join(f"{nom.get(c['miembro_id'], '?')}:{c['numeros']}n→{c['fechas']['n']} ({c['fechas']['fecha']})" for c in cob)
    print(f"DIAG R26 sorteo: {reparto}", flush=True)
    for n in (1, 2, 3, 4):
        suma = sum(float(c["numeros"]) for c in cob if c["fechas"]["n"] == n)
        exige(suma == 2, f"tras el sorteo la fecha {n} debe sumar 2 números", None, f"suma {suma}; {reparto}")
    mio = {}
    for m in ms:
        suyos = [c for c in cob if c["miembro_id"] == m["id"]]
        exige(len(suyos) == 1 and float(suyos[0]["numeros"]) == float(m["numeros"]),
              f"{m['nombre']} debe tener todos sus números en UNA sola fecha", None, reparto)
        mio[m["id"]] = suyos[0]
    fila = {I.id: next((m for m in ms if m.get("persona_id") == I.id), None) for I in gente}
    exige(all(fila.values()), "las cuatro personas deben seguir en el san", None, reparto)
    pidieron = [I for I in gente if fila[I.id].get("fecha_pref") == 2]
    salieron = [I for I in pidieron if mio[fila[I.id]["id"]]["fechas"]["n"] == 2]
    exige(len(pidieron) == 2 and len(salieron) == 1, "de las dos personas que pidieron la 2.ª fecha, sale exactamente una", None,
          f"pidieron {len(pidieron)}, salieron {len(salieron)}; {reparto}")

    # ---- 4. «Tu fecha de cobro»: quien pidió y no salió (si su fecha aún no llega; si no, otra de las que llevan 2)
    hoy = g.hoy().isoformat()
    de_dos = [I for I in pidieron if I not in salieron] + salieron + [gente[2]]
    V = next((I for I in de_dos if str(mio[fila[I.id]["id"]]["fechas"]["fecha"])[:10] > hoy), None)
    exige(V is not None, "preparación del robot: alguien con 2 números debe cobrar después de hoy", None, reparto)
    yo = fila[V.id]
    mi = mio[yo["id"]]
    mi_dia = _r26_dia(mi["fechas"]["fecha"])
    cambian = [m for m in ms if m["id"] != yo["id"] and float(m["numeros"]) == float(yo["numeros"])
               and str(mio[m["id"]]["fechas"]["fecha"])[:10] > hoy and mio[m["id"]]["fecha_id"] != mi["fecha_id"]]
    no_cambian = [m for m in ms if m["id"] != yo["id"] and m not in cambian]
    exige(cambian, "preparación del robot: debe haber con quién cambiar", None, reparto)
    avisos = [a for a in mis_avisos(V) if a.get("tipo") == "tu_fecha"]
    print(f"DIAG R26 aviso tu_fecha de {yo['nombre']}: {[a.get('texto') for a in avisos]}"[:600], flush=True)
    exige(len(avisos) == 1, "tras el sorteo debe quedar UN aviso «tu_fecha» para la persona", None, f"{len(avisos)} avisos")

    pv = g.contexto(V)
    V.pagina = pv
    u.abrir_app(V, "#/mi-fecha/" + s)
    if not _r26_nota(pv, r"Ya se hizo la rifa", "«Tu fecha de cobro» por la ruta directa", espera=25):
        pv.evaluate("(h) => { location.hash = h; }", "#/mi-fecha/" + s)   # si el arranque se quedó en Inicio, se va por la ruta
        pv.wait_for_timeout(3000)
    _r26_ver(pv, rf"Te toca el {mi_dia}(?!\d)", f"«Tu fecha de cobro» debe mostrar la fecha del servidor (el {mi_dia})", espera=25)
    pv.wait_for_timeout(1500)
    _r26_diag(pv, "Tu fecha de cobro")
    _r26_foto(pv, "5-tu-fecha-de-cobro")
    arriba = _r26_texto(pv)
    todo = re.sub(r"\s+", " ", armar_textos(pv))
    print(f"DIAG R26 Tu fecha de cobro, pantalla entera: {todo[:900]}", flush=True)
    rotulos = [r"Ya se hizo la rifa", r"Ese día cobras RD\$20,000 por tus 2 números\.", r"¿Prefieres otra fecha\?",
               r"Puedes cambiar con quienes llevan 2 números, igual que tú\.", rf"Me quedo con el {mi_dia}"]
    if V in pidieron:
        pedido = _r26_dia(next(c["fechas"]["fecha"] for c in cob if c["fechas"]["n"] == 2))
        rotulos += [rf"Pediste el {pedido}", r"saliste: la pidieron 2 personas" if V in salieron else r"se sorteó y no saliste"]
    for patron in rotulos:
        if not re.search(patron, todo):
            print(f"DIAG R26 AVISO «Tu fecha de cobro»: no salió «{patron}» (no hace fallar)", flush=True)
    # Estas comprobaciones se juntan y hacen fallar al final, después de intentar la captura 6
    malas = [f"debe ofrecer cambiar con {m['nombre']} (lleva 2 números)" for m in cambian if not _r26_sale(m["nombre"], todo)]
    malas += [f"NO debe ofrecer cambiar con {m['nombre']} ({m['numeros']} números)" for m in no_cambian if _r26_sale(m["nombre"], todo)]
    filas_cambio = len(re.findall(r"Cobra el \d", arriba))
    if filas_cambio and filas_cambio != len(cambian):
        malas.append(f"debe haber {len(cambian)} personas en la lista para cambiar (hay {filas_cambio})")
    se_leia = leido(pv, 500)

    toco(pv, r"^Pedir cambio$", "debe poder tocarse «Pedir cambio»")
    _r26_nota(pv, r"¿Pedirle el cambio a [^|?]+\?", "pedir el cambio", espera=15)
    _r26_ver(pv, r"Pedir el cambio", "tras «Pedir cambio» debe abrirse la hoja con «Pedir el cambio»")
    pv.wait_for_timeout(1000)
    _r26_diag(pv, "pedir el cambio")
    hoja = re.search(r"¿Pedirle el cambio a ([^|?]+)\?", _r26_texto(pv))
    titulo = hoja.group(1).strip() if hoja else ""
    for patron in (r"Tú cobrarías el", r"cobraría el", r"Los dos llevan 2 números y cobran RD\$20,000",
                   r"lo aprueba quien organiza", r"Ahora no"):
        _r26_nota(pv, patron, "hoja del cambio", espera=3)
    _r26_foto(pv, "6-pedir-el-cambio")
    toco(pv, r"^Pedir el cambio$", "tocar «Pedir el cambio»")
    cambios = []
    for _ in range(20):
        cambios = g.sdb(f"cambios_turno?san_id=eq.{s}&select=*") or []
        if cambios:
            break
        pv.wait_for_timeout(1000)
    pv.wait_for_timeout(1500)
    _r26_diag(pv, "tras pedir el cambio")
    visto = "; ".join(f"{nom.get(c['de_miembro_id'])}→{nom.get(c['con_miembro_id'])} {c['estado']}" for c in cambios) or "ninguno"
    otra = next((m for m in cambian if cambios and m["id"] == cambios[0]["con_miembro_id"]), None)
    exige(len(cambios) == 1 and cambios[0]["de_miembro_id"] == yo["id"] and otra is not None and cambios[0]["estado"] == "pedido",
          "el pedido de cambio debe quedar registrado (de quien lo pide a alguien con sus mismos números, estado «pedido»)", pv, visto)
    exige(not titulo or _r26_sale(otra["nombre"], titulo), "el cambio debe quedar pedido a la persona que dice la hoja", pv, f"hoja: {titulo}; {visto}")
    if malas:
        raise Falla("; ".join(malas), se_leia, reparto)
    faltan = [f for f in R26_OBLIGADAS if f not in R26_FOTOS]
    exige(not faltan, "deben salir las seis capturas", None, "faltan: " + ", ".join(faltan))
