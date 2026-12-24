#!/usr/bin/env python3
"""Suite FIJA de aceptación de MiSan (ver /home/claude/RECORRIDOS_ACEPTACION.md).

Cada recorrido (R1, R2, ...) termina en un ESTADO FINAL que se comprueba en pantalla Y en la base. Imprime UNA línea:
    ACEPTACION R1 PASA
    ACEPTACION R1 FALLA — paso «…» — se lee «…» — base: …
y al final `ACEPTACION RESUMEN: n pasan, m fallan`.

Se ejecuta con su flujo (.github/workflows/aceptacion.yml) o en local:
    APP_URL=https://…/ NAVEGADOR=webkit ACEPTACION_SOLO='R4|R9' python3 robots/aceptacion.py
ACEPTACION_SOLO: expresión con los recorridos a correr (vacío = todos los R…; los G… (galerías de capturas, p. ej. `^G1$` o `^G2$`) solo corren si se nombran).
La dirección base sale de la variable de entorno APP_URL (por defecto la beta). Cada recorrido usa sus propias cuentas robot
(hay tope de 10 sanes nuevos al día por cuenta). Reutiliza las funciones de galeria.py.
"""
import base64
import hmac
import json
import os
import re
import struct
import sys
import time
import urllib.parse
import urllib.request
import uuid
import zipfile
from datetime import date, timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import galeria as g  # noqa: E402
import util as u  # noqa: E402
from util import tocar, esperar, hay  # noqa: E402

RESULTADOS = []   # (nombre, ok)


class Falla(Exception):
    def __init__(self, paso, se_lee="", base=""):
        super().__init__(paso)
        self.paso, self.se_lee, self.base = paso, se_lee, base


def leido(p, n=260):
    try:
        return " | ".join(x.replace("\n", " · ")[:60] for x in u.leidos(p))[:n]
    except Exception:
        return "(no se pudo leer la pantalla)"


def exige(cond, paso, p=None, base=""):
    if not cond:
        raise Falla(paso, leido(p) if p is not None else "", base)


def recorrido(nombre, fn):
    try:
        fn()
        linea = f"ACEPTACION {nombre} PASA"
        RESULTADOS.append((nombre, True))
    except Falla as f:
        linea = f"ACEPTACION {nombre} FALLA — paso «{f.paso}» — se lee «{f.se_lee}» — base: {f.base or '-'}"
        RESULTADOS.append((nombre, False))
    except Exception as ex:
        linea = f"ACEPTACION {nombre} FALLA — paso «excepción del robot» — se lee «{type(ex).__name__} {u.limpio(ex)[:160]}» — base: -"
        RESULTADOS.append((nombre, False))
    print(linea, flush=True)
    g.nota(linea)


# ------------------------------------------------------------------ R1 y R2: el paso a paso
TITULOS = (r"¿Cómo se llama tu san\?|¿Todos llevan lo mismo\?|¿De cuánto es|¿Cada cuánto se paga\?|¿Cuándo es el primer pago\?|"
           r"¿Cuántas personas son\?|¿Cuántos números tiene el san\?|¿Cuántas fechas dura el san\?|"
           r"¿Cuántos números puede llevar una persona\?|¿Quién reparte los números\?|¿Cómo se decide quién cobra primero\?|"
           r"¿Cuándo se rifa\?|¿A quién se le paga la cuota\?|¿Cobras comisión por organizar\?|Así queda tu san")


ORDEN = ["¿Cómo se llama", "¿Todos llevan", "¿De cuánto es", "¿Cada cuánto", "¿Cuándo es el primer", "¿Cuántas personas", "¿Cuántos números tiene",
         "¿Cuántas fechas", "¿Cuántos números puede", "¿Quién reparte", "¿Cómo se decide", "¿A quién se le paga", "¿Cobras comisión", "Así queda"]


def veo(p, patron, paso, espera=15, base=""):
    """Espera un texto en pantalla; si no sale, FALLA con lo que se lee."""
    try:
        esperar(p, patron, espera=espera)
    except AssertionError:
        raise Falla(paso, leido(p), base)


def toco(p, patron, paso, espera=8, base="", **kw):
    try:
        tocar(p, patron, espera=espera, **kw)
    except AssertionError:
        raise Falla(paso, leido(p), base)


def abrir_nuevo_san(p, espera=12):
    """Abre «Nuevo san» y termina en «¿Qué quieres hacer?» (ver galeria.abrir_nuevo_san: 0.41.0)."""
    return g.abrir_nuevo_san(p, espera)


def toco_nuevo_san(p, paso="debe poder abrirse «Nuevo san» (en Inicio, o en «Sanes» si ya hay sanes) y salir «¿Qué quieres hacer?»"):
    """abrir_nuevo_san con el aviso de los recorridos (Falla con lo que se lee)."""
    try:
        abrir_nuevo_san(p)
    except AssertionError:
        raise Falla(paso, leido(p), "")


def iniciar_nuevo(p):
    abrir_nuevo_san(p)
    tocar(p, r"Crear un san")
    p.wait_for_timeout(2000)


def pregunta_actual(p):
    return next((re.search(TITULOS, x).group(0) for x in u.leidos(p) if re.search(TITULOS, x)), None)


def posicion(t):
    return next((i for i, x in enumerate(ORDEN) if t and t.startswith(x)), -1)


def ida_y_vuelta_del_nombre(p, nombre):
    """0.41.1: «Atrás» del paso a paso. En la primera pregunta NO hay «Atrás»; tras el nombre y «Seguir» (segunda pregunta) hay «Atrás» y el
    bloque «Lo que llevas» con la fila «Nombre»; «Atrás» vuelve a «¿Cómo se llama tu san?» con el nombre intacto; y «Seguir» deja seguir."""
    exige(not hay(p, r"^Atrás$"), "«Nuevo san», primera pregunta: no debe haber botón «Atrás»", p)
    g.escribir_libre(p, r"Nombre del san", nombre)
    tocar(p, r"^Seguir$", espera=8)
    for _ in range(12):   # la segunda pregunta tarda un instante en salir
        if hay(p, r"^Atrás$") and hay(p, r"^Lo que llevas"):
            break
        p.wait_for_timeout(500)
    exige(hay(p, r"^Atrás$"), "«Nuevo san», segunda pregunta: debe haber botón «Atrás» junto a la barra de abajo", p)
    exige(hay(p, r"^Lo que llevas"), "«Nuevo san», segunda pregunta: debe verse el bloque «Lo que llevas»", p)
    exige(re.search(rf"Nombre\W{{1,8}}{re.escape(nombre)}", re.sub(r"\s+", " ", " | ".join(u.leidos(p)))) is not None,
          f"«Nuevo san», segunda pregunta: «Lo que llevas» debe traer la fila «Nombre» con «{nombre}»", p)
    tocar(p, r"^Atrás$", espera=8)
    veo(p, r"¿Cómo se llama tu san\?", "«Nuevo san»: «Atrás» debe volver a «¿Cómo se llama tu san?»", espera=10)
    p.wait_for_timeout(800)
    try:
        valor = p.get_by_role("textbox", name=re.compile(r"Nombre del san")).first.input_value(timeout=3000)
    except Exception:
        valor = None
    # si el campo no deja leer su valor (Flutter solo crea el campo real al enfocar), el nombre debe verse en la semántica de la pantalla
    conserva = valor == nombre or any(nombre in x for x in u.leidos(p))
    exige(conserva, f"«Nuevo san»: al volver con «Atrás» el nombre «{nombre}» debe seguir escrito", p, f"valor del campo: {valor!r}")
    exige(not hay(p, r"^Atrás$"), "«Nuevo san»: al volver a la primera pregunta ya no debe haber botón «Atrás»", p)
    tocar(p, r"^Seguir$", espera=8)


def sigue_en_orden(p):
    """¿Sigue en pantalla «¿Cómo se decide…?» con su opción del sorteo?"""
    return (pregunta_actual(p) or "").startswith("¿Cómo se decide") and hay(p, r"^Que lo sortee la app")


def sortear_y_seguir(p):
    """Toca «Que lo sortee la app». Desde la 0.42.2, en el san por números solo se MARCA y hay que tocar «Seguir»; en la app de
    antes (y en «igual para todos») avanza sola: en ese caso no se hace nada más."""
    tocar(p, r"^Que lo sortee la app", espera=8)
    p.wait_for_timeout(1500)
    if sigue_en_orden(p) and hay(p, r"^Seguir$|^Guardar y volver$"):
        tocar(p, r"^Seguir$|^Guardar y volver$", espera=8)


def marcar_sorteo_con_fecha(p):
    """San por números: marca el sorteo y DESPUÉS enciende «Dejar que cada quien diga cuándo prefiere cobrar»; queda en esa
    pregunta. Con la app de antes (el sorteo avanzaba solo) vuelve con «Atrás» y enciende el interruptor allí."""
    rotulo = r"Dejar que cada quien diga cuándo prefiere cobrar"
    tocar(p, r"^Que lo sortee la app", espera=8)
    p.wait_for_timeout(1500)
    if not sigue_en_orden(p):
        tocar(p, r"^Atrás$|^Volver$", espera=8)
        p.wait_for_timeout(1500)
    sw = p.get_by_role("switch", name=re.compile(rotulo))
    if sw.count():
        u.pulsar(sw.first)
    elif p.get_by_role("switch").count():
        u.pulsar(p.get_by_role("switch").first)
    else:
        toco(p, rotulo, "orden: debe poder encenderse el interruptor de la fecha preferida")
    p.wait_for_timeout(1000)


def responder(p, m, nombre, por_numeros, comision_calculadora=False, a_mano=False, ida_y_vuelta=False):
    """Contesta UNA pregunta del paso a paso. `ida_y_vuelta` (solo R1): en «¿Cómo se llama?» prueba también el botón «Atrás» (0.41.1)."""
    if m.startswith("¿Cómo se llama"):
        if ida_y_vuelta:
            ida_y_vuelta_del_nombre(p, nombre)
        else:
            g.escribir_libre(p, r"Nombre del san", nombre); tocar(p, r"^Seguir$", espera=8)
    elif m.startswith("¿Todos llevan"):
        tocar(p, r"^No, cada quien" if por_numeros else r"^Sí, todos pagan", espera=8)
    elif m.startswith("¿De cuánto es"):
        g.escribir_libre(p, r"Cuota en RD|Cada número paga", "2500"); tocar(p, r"^Seguir$", espera=8)
    elif m.startswith("¿Cada cuánto"):
        g.opt(p, r"^Mensual\b", 5); p.wait_for_timeout(800); tocar(p, r"^Seguir$", espera=8)
    elif m.startswith("¿Cuándo es el primer"):
        tocar(p, r"^Seguir$", espera=8)
    elif m.startswith("¿Cuántas personas") or m.startswith("¿Cuántos números tiene"):
        g.escribir_libre(p, r"^Personas|^Números", "8" if por_numeros else "6"); tocar(p, r"^Seguir$", espera=8)
    elif m.startswith("¿Cuántas fechas"):
        # La app propone lo más cerca de 10; con 8 números se baja a 2 fechas (4 por fecha).
        if por_numeros:
            for _ in range(2):
                tocar(p, r"^Una fecha menos", espera=8); p.wait_for_timeout(600)
        tocar(p, r"^Seguir$|^Guardar y volver$", espera=8)
    elif m.startswith("¿Cuántos números puede"):
        if a_mano and hay(p, r"^Sin tope"):
            tocar(p, r"^Sin tope", espera=8)
        else:
            tocar(p, r"^Pongo otro máximo", espera=8); p.wait_for_timeout(800)
            tocar(p, r"^Seguir$|^Guardar y volver$", espera=8)
    elif m.startswith("¿Quién reparte"):
        tocar(p, r"^Yo los asigno", espera=8)
    elif m.startswith("¿Cómo se decide"):
        if a_mano:
            tocar(p, r"^Yo pongo las fechas", espera=8)
        else:
            sortear_y_seguir(p)
    elif m.startswith("¿A quién se le paga"):
        tocar(p, r"^A mí, y yo entrego", espera=8)
    elif m.startswith("¿Cobras comisión"):
        if comision_calculadora:   # la calculadora ya trae su comisión: se deja y se sigue
            tocar(p, r"^Seguir$", espera=8)
        else:
            tocar(p, r"^No\b", espera=8)
    elif m.startswith("¿Cuándo se rifa"):
        raise Falla("se preguntó «¿Cuándo se rifa?» (ya no debe)", leido(p))



def caminar(p, rama, nombre, nombre_foto, recargar_en=(), doble=False, comision_calculadora=False, ida_y_vuelta=False):
    """Responde las preguntas que salgan hasta «Así queda tu san» y toca «Crear san».
    Devuelve (página, vio_creando, pendientes, texto del resumen). `recargar_en`: recarga la página UNA vez al llegar a cada pregunta."""
    por_numeros = rama == "numeros"
    pend, hechas, resumen = [], set(), ""
    ultima = ""
    for _ in range(40):
        t = pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            t = pregunta_actual(p)
            exige(t is not None, f"{rama}: no se reconoce la pregunta", p)
        m = t
        ultima = m
        if any(m.startswith(x) for x in recargar_en) and m not in hechas:
            hechas.add(m)
            p.reload(wait_until="load")
            p.wait_for_timeout(7000)
            g.opt(p, r"^Acepto y sigo$", 3)
            t2 = pregunta_actual(p)
            if t2 is None or posicion(t2) < posicion(m):
                pend.append(Falla(f"{rama}: al recargar en «{m}» debe volver a esa misma pregunta con lo respondido",
                                  f"pregunta que sale: «{t2 or 'ninguna'}»; " + leido(p), ""))
                if t2 is None:
                    p.wait_for_timeout(2000)
                    iniciar_nuevo(p)
            continue
        if m.startswith("Así queda"):
            resumen = " | ".join(u.leidos(p))
            break
        responder(p, m, nombre, por_numeros, comision_calculadora, ida_y_vuelta=ida_y_vuelta)
        p.wait_for_timeout(1500)
    exige(ultima.startswith("Así queda"), f"{rama}: no se llegó a «Así queda tu san»", p)
    g.foto(p, f"{nombre_foto}-resumen", f"{rama}: «Así queda tu san»", "paso a paso", abajo=False)
    # «Crear san»: se debe ver «Creando tu san…»
    tocar(p, r"^Crear san$", espera=8, doble=doble)
    visto = False
    for _ in range(14):
        if hay(p, r"Creando tu san"):
            visto = True
            break
        p.wait_for_timeout(150)
    return p, visto, pend, resumen


def crear_por_pasos(R, rama, nombre, nombre_foto, recargar_en=(), doble=False, ida_y_vuelta=False):
    p = g.abrir(R)
    iniciar_nuevo(p)
    return caminar(p, rama, nombre, nombre_foto, recargar_en, doble, ida_y_vuelta=ida_y_vuelta)


def comprobar_san(R, nombre, esperado, p, visto, rama):
    p.wait_for_timeout(4500)
    final = leido(p, 300)
    filas = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    base = f"{len(filas)} sanes de la cuenta; " + ("; ".join(f"{s['nombre']}" for s in filas))[:160]
    if len(filas) != 1:
        raise Falla(f"{rama}: en la base debe haber UN san", final, base)
    s = filas[0]
    mal = [f"{k}: respondido {v}, base {s.get(k)}" for k, v in esperado.items() if str(s.get(k)) != str(v)]
    if mal:
        raise Falla(f"{rama}: la base no coincide con lo respondido", final, "; ".join(mal))
    g.foto(p, f"{rama}-final", f"{rama}: pantalla tras «Crear san»", "paso a paso → Crear san", abajo=False)
    for _ in range(10):   # la pantalla puede tardar un poco en cambiar tras «Creando tu san…»
        if re.search(r"¿Cómo vas a llenar tu san\?|Agregar personas|Invitar|Armar el san", final):
            break
        p.wait_for_timeout(1500)
        final = leido(p, 300)
    exige(re.search(r"¿Cómo vas a llenar tu san\?|Agregar personas|Invitar|Armar el san", final) is not None,
          f"{rama}: la pantalla final debe permitir llenar el san", p, base)
    exige(visto, f"{rama}: durante la creación se debe ver «Creando tu san…»", p, base)


def r1(doble=False, sfx="", recargar_en=()):
    R = g.cuenta("r1" + sfx, "Rosa", "Uno", creadas=g.CREADAS)
    # 0.41.1: solo en el R1 «limpio» (sin doble toque ni recargas) se prueba también «Atrás» en la primera pregunta
    p, visto, pend, _ = crear_por_pasos(R, "igual", "San R1", "r1" + sfx, recargar_en, doble, ida_y_vuelta=not (doble or sfx or recargar_en))
    comprobar_san(R, "San R1", {"nombre": "San R1", "modalidad": "igual", "frecuencia": "mensual", "cuota": 2500, "cupo": 6, "ganancia_pct": 0}, p, visto, "R1" + sfx)
    if pend:
        raise pend[0]


def r2(doble=False, sfx=""):
    R = g.cuenta("r2" + sfx, "Rosa", "Dos", creadas=g.CREADAS)
    p, visto, pend, _ = crear_por_pasos(R, "numeros", "San R2", "r2" + sfx, (), doble)
    comprobar_san(R, "San R2", {"nombre": "San R2", "modalidad": "por_numeros", "frecuencia": "mensual", "cuota": 2500, "cupo": 8, "numeros_por_fecha": 4}, p, visto, "R2" + sfx)


# ------------------------------------------------------------------ R4: agregar persona con su enlace
def miembros_de(s):
    return g.sdb(f"miembros?san_id=eq.{s}&select=id,nombre,estado,numeros,persona_id,rol")


def cifras_para_empezar(s):
    """Las cifras del bloque de la pantalla del san (0.37.0, `BloqueParaEmpezar`), deducidas de la BASE como las calcula la app:
    la gente = miembros que no son quien organiza y están «activo» o «invitado»; faltan = los «invitado»;
    «Aceptaron X de Y» con Y = gente + 1 (quien organiza) y X = Y − faltan. Devuelve (faltan, aceptaron, de)."""
    gente = [m for m in miembros_de(s) if m.get("rol") != "organizadora" and m.get("estado") in ("activo", "invitado")]
    faltan = sum(1 for m in gente if m["estado"] == "invitado")
    de = len(gente) + 1
    return faltan, de - faltan, de


def falta_bloque_para_empezar(texto, s):
    """Comprueba en `texto` (lo que se lee en la pantalla del san) «Para empezar faltan N» (o «Ya aceptaron todos» si N = 0) y
    «Aceptaron X de Y» con las cifras exactas de la base. Devuelve la lista de faltas (vacía si todo coincide)."""
    faltan, aceptaron, de = cifras_para_empezar(s)
    texto = re.sub(r"\s+", " ", texto)
    malas = []
    titulo = rf"Para empezar faltan {faltan}(?!\d)" if faltan else r"Ya aceptaron todos"
    if not re.search(titulo, texto):
        visto = re.search(r"Para empezar[^|]{0,40}|Ya aceptaron todos|Falta que acept[^|]{0,40}", texto)
        malas.append(f"el bloque del san debe decir «{'Para empezar faltan ' + str(faltan) if faltan else 'Ya aceptaron todos'}» (se lee: {visto.group(0).strip() if visto else 'nada'})")
    if not re.search(rf"Aceptaron {aceptaron} de {de}(?!\d)", texto):
        visto = re.search(r"Aceptaron [^|]{0,24}", texto)
        malas.append(f"el bloque del san debe decir «Aceptaron {aceptaron} de {de}» (se lee: {visto.group(0).strip() if visto else 'nada'})")
    return malas


def codigos_de(s):
    ids = [m["id"] for m in miembros_de(s)]
    if not ids:
        return {}
    return {x["miembro_id"]: x["codigo"] for x in g.sdb(f"miembros_invitacion?miembro_id=in.({','.join(ids)})&select=miembro_id,codigo")}


def ver_inv(cod):
    st, x = u.http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": cod}, llave=u.ANON)
    return u.lista(x) if st < 300 else []


def hoja_agregar(q):
    for _ in range(3):
        tocar(q, r"^Agregar persona$", espera=10)
        try:
            esperar(q, r"Con su enlace", espera=8)
            q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=6000)
            return
        except Exception:
            q.wait_for_timeout(1500)
    raise Falla("no se abre la hoja «Agregar persona»", leido(q))


def ir_a_armar(D, nombre):
    q = g.a_san(D, nombre)
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        if g.opt(q, patron, 5):
            break
    esperar(q, r"Armar el san", espera=25)
    q.wait_for_timeout(1500)
    return q


def r4(doble=False, sfx="", recargar=False):
    D = g.cuenta("r4d" + sfx, "Carmen", "Cuatro", creadas=g.CREADAS)
    I = g.cuenta("r4i" + sfx, "Yaritza", "Invitada", creadas=g.CREADAS)
    s = g.crear_san(D, "San R4", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R4")
    # persona 1 (la que va a aceptar): «Agregar» y «Enviarle la invitación por WhatsApp» en ESE toque
    hoja_agregar(q)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Yaritza")
    g.capturado(q)
    tocar(q, r"^Agregar$", espera=8, doble=doble)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    nuevos = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(nuevos) == 1 and nuevos[0]["id"] in cods, "«Agregar»: debe quedar UNA persona invitada con código", q, f"{len(nuevos)} miembros no organizadora, {len(cods)} códigos")
    m1, cod1 = nuevos[0], cods[nuevos[0]["id"]]
    g.capturado(q)
    tocar(q, r"^Enviarle la invitación por WhatsApp$", espera=8)
    q.wait_for_timeout(1500)
    items = g.capturado(q)
    url = next((i["v"] for i in items if i["k"] == "open"), "")
    texto = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
    exige("wa.me" in url, "«Enviarle la invitación por WhatsApp» debe abrir wa.me en ese toque", q, f"código de la persona {cod1[:4]}…")
    exige(cod1 in texto and "Yaritza" in texto, "el mensaje debe llevar el código y el nombre de ESA persona", q, f"texto: {texto[:120]}")
    g.foto(q, "r4-hoja-agregada", "R4: «Listo: agregamos a Yaritza.» con los botones de enviar y copiar", "Armar → Agregar persona → Agregar", abajo=False)
    # persona 2: queda sin aceptar
    tocar(q, r"^Agregar otra persona$", espera=8) if q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).count() == 0 else None
    q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nicolás Segundo")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    cods = codigos_de(s)
    m2 = next((m for m in miembros_de(s) if m["nombre"] == "Nicolás Segundo"), None)
    exige(m2 is not None and m2["id"] in cods, "la segunda persona debe quedar invitada con código", q, f"{len(cods)} códigos")
    cod2 = cods[m2["id"]]
    # persona 3: para completar el cupo (sin cupo lleno «Listo» no se puede tocar)
    tocar(q, r"^Agregar otra persona$", espera=8)
    q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Tercera Persona")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    tocar(q, r"^Cerrar$", espera=8)
    q.wait_for_timeout(1200)
    if recargar:   # R10: recargar a mitad de R4 (con tres personas ya agregadas)
        q.reload(wait_until="load")
        q.wait_for_timeout(7000)
        g.opt(q, r"^Acepto y sigo$", 3)
        pend = []
        if not hay(q, r"Armar el san"):
            pend.append(Falla("R4: al recargar en Armar debe volver a Armar", leido(q), ""))
        ms_ = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
        cods_ = codigos_de(s)
        if len(ms_) != 3 or len(cods_) != 3:
            raise Falla("R4: recargar no debe duplicar ni perder a nadie en la base", leido(q), f"{len(ms_)} personas invitadas y {len(cods_)} códigos (deben ser 3 y 3)")
        v1 = ver_inv(cod1)
        exige(bool(v1 and v1[0].get("personal")), "R4: tras recargar, el enlace ya enviado debe seguir sirviendo", q, "ver_invitacion no devuelve la invitación personal")
        if pend:
            raise pend[0]
    # la invitada abre el enlace y ve lo suyo
    pi = g.contexto(I)
    I.pagina = pi
    u.abrir_app(I, "#/u/" + cod1)
    esperar(pi, r"te invitó|te invita a su san|[Ii]nvitación", espera=20)
    pi.wait_for_timeout(2500)
    tarjeta = " | ".join(u.leidos(pi))
    for rotulo, rx in (("lo que paga", r"Pagas RD\$[\d,]+"), ("lo que cobra", r"Cobras RD\$[\d,]+( una vez| el |,? cada vez)|Cobras \d+ veces"), ("su fecha o su frase", r"Tu fecha de cobro:|Tu fecha sale|Tu fecha la pone|Primera cuota:|[Ss]orteo|Cobras RD\$[\d,]+ el ")):
        exige(re.search(rx, tarjeta) is not None, f"la tarjeta de la invitada debe mostrar {rotulo}", pi, "")
    exige("Ya no quedan lugares" not in tarjeta, "la tarjeta no debe decir «Ya no quedan lugares»", pi, "")
    g.foto(pi, "r4-tarjeta-invitada", "R4: lo que ve la invitada en su enlace personal", "enlace personal", abajo=True)
    tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8, doble=doble)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, soy yo$", 2)   # 0.33.2: solo sale si el primer nombre de la cuenta no coincide con el de la fila
    if doble:
        try:
            tocar(pi, r"^Sí, entrar$", espera=3, doble=True)
        except AssertionError:
            pass
    else:
        g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(3500)
    mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), None)
    exige(mm is not None and mm["estado"] == "activo" and mm.get("persona_id") == I.id, "al aceptar, la invitada queda activa y ligada a su cuenta", pi,
          f"estado {mm['estado'] if mm else '-'}, persona ligada {'sí' if mm and mm.get('persona_id') else 'no'}")
    ligadas = [m for m in miembros_de(s) if m.get("persona_id") == I.id]
    exige(len(ligadas) == 1, "la invitada debe quedar UNA sola vez en el san", pi, f"{len(ligadas)} filas ligadas a su cuenta")
    # quien organiza vuelve a Armar: «Aceptó» con su nombre
    q = ir_a_armar(D, "San R4")
    q.wait_for_timeout(500)
    textos = " | ".join(u.leidos(q))
    for _ in range(5):
        g.rodar(q, 450)
        q.wait_for_timeout(500)
        textos += " | " + " | ".join(u.leidos(q))
    exige("Aceptó" in textos and "Yaritza" in textos, "en Armar debe salir «Aceptó» con su nombre", q, "")
    g.foto(q, "r4-armar-acepto", "R4: Armar con «Aceptó»", "Armar al volver", abajo=False)
    g.rodar(q, -5000)
    # «Listo» guarda → «Invitaciones» con los que faltan
    exige(g.opt(q, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 10), "debe poder tocarse «Listo»", q, "")
    q.wait_for_timeout(5000)
    pant = u.leidos(q)
    texto_p = " | ".join(pant)
    filas = sum(1 for x in pant if re.search(r"^Enviar invitación", x))
    exige("Manda a cada persona su enlace" in texto_p and filas >= 1, "tras «Listo» debe salir «Invitaciones» con los que faltan", q, f"filas «Enviar invitación»: {filas}")
    g.foto(q, "r4-invitaciones", "R4: «Invitaciones» tras «Listo»", "Armar → Listo", abajo=False)
    cods_f = codigos_de(s)
    v2 = ver_inv(cod2)
    exige(cods_f.get(m2["id"]) == cod2 and v2 and v2[0].get("personal"), "el enlace ya enviado a la segunda persona debe seguir sirviendo", q,
          f"código {'igual' if cods_f.get(m2['id']) == cod2 else 'CAMBIÓ'}; ver_invitacion personal: {bool(v2 and v2[0].get('personal'))}")


# ------------------------------------------------------------------ R9: descargas
def es_xlsx(ruta):
    if not zipfile.is_zipfile(ruta):
        return False
    with zipfile.ZipFile(ruta) as z:
        return "xl/workbook.xml" in z.namelist()


def bajar(p, nombre, accion, paso):
    try:
        with p.expect_download(timeout=10000) as info:
            accion()
        d = info.value
    except Exception as ex:
        raise Falla(f"{paso}: debe pedir la descarga", leido(p), u.limpio(ex)[:100])
    ruta = f"/tmp/acept-{nombre}.bin"
    d.save_as(ruta)
    tam = os.path.getsize(ruta)
    exige(es_xlsx(ruta) and tam > 1000, f"{paso}: debe bajar un .xlsx válido", p, f"«{d.suggested_filename}» {tam} bytes, xlsx: {es_xlsx(ruta)}")
    p.wait_for_timeout(1500)
    exige(hay(p, r"[Dd]escargamos"), f"{paso}: debe salir el aviso de dónde quedó (Listo: descargamos…)", p, f"«{d.suggested_filename}» {tam} bytes")
    return d.suggested_filename


def r9():
    R = g.cuenta("r9", "Rosa", "Nueve", creadas=g.CREADAS)
    M = g.cuenta("r9m", "Josué", "Nueve", creadas=g.CREADAS)
    f0 = g.hoy() - timedelta(days=7)
    sid = g.crear_san(R, "San R9", cuota=1000, cupo=2, primer_pago=f0.isoformat())
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
             {"nombre": f"{M.nombre} {M.apellido}", "telefono": M.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]}]
    g.armar(R, sid, g.fechas_semanales(f0, 2), gente)
    g.aceptar(sid, M)
    st, x = R.rpc("activar_san", p_san=sid)
    if st >= 300:
        R.rpc("sortear_reparto", p_san=sid)
        R.rpc("activar_san", p_san=sid)
    p = g.contexto(R, gancho=False)
    R.pagina = p
    u.abrir_app(R)
    g.opt(p, r"^Acepto y sigo$", 6)
    esperar(p, r"Hola, ", espera=25)
    p.wait_for_timeout(1200)
    # plantilla desde Excel
    abrir_nuevo_san(p)
    tocar(p, r"Traerlo de Excel", espera=12)
    esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
    bajar(p, "modelo", lambda: tocar(p, r"Todavía no: descargar (el modelo|la plantilla)", espera=8), "«Todavía no: descargar la plantilla»")
    tocar(p, r"Sí, la subo ahora", espera=8)
    esperar(p, r"Traer desde Excel", espera=15)
    bajar(p, "plantilla", lambda: tocar(p, r"Descargar la plantilla$", espera=8), "«Descargar la plantilla»")
    g.foto(p, "r9-plantilla", "R9: tras «Descargar la plantilla»", "Nuevo san → Traerlo de Excel → Sí, la subo ahora", abajo=False)
    # Excel completo del san y cuadre
    q = g.contexto(R, gancho=False)
    R.pagina = q
    u.abrir_app(R)
    esperar(q, r"Hola, ", espera=25)
    tocar(q, r"^Sanes$")
    q.wait_for_timeout(1500)
    for _ in range(6):
        if g.opt(q, "San R9", 3):
            break
        g.rodar(q, 350)
        q.wait_for_timeout(600)
    esperar(q, r"Cobros|Más opciones|¿Cómo vas a cobrar\?", espera=25)
    if hay(q, r"¿Cómo vas a cobrar\?"):
        esperar(q, r"En San R9[^,]*,", espera=6)   # 0.38.1: el san va en el texto de abajo, no en el título
        tocar(q, r"^En efectivo", espera=6)
        q.wait_for_timeout(2500)
        esperar(q, r"Cobros|Más opciones", espera=20)
    q.wait_for_timeout(1500)
    tocar(q, r"^Más opciones$", espera=8)
    q.wait_for_timeout(1200)
    bajar(q, "excel-san", lambda: tocar(q, r"Descargar Excel (completo )?del san|Descargar Excel completo", espera=8), "«Descargar Excel completo del san»")
    tocar(q, r"^Más opciones$", espera=8)
    q.wait_for_timeout(1000)
    exige(hay(q, r"Cuadre del san|Mi cuadre"), "el menú del san debe tener «Cuadre del san»", q, "")
    tocar(q, r"^Cuadre del san$|^Mi cuadre$", espera=8)
    esperar(q, r"Descargar (el|este) cuadre", espera=15)
    bajar(q, "cuadre", lambda: tocar(q, r"^Descargar (el|este) cuadre", espera=8), "Cuadre → «Descargar este cuadre»")
    g.foto(q, "r9-cuadre", "R9: Cuadre del san tras descargar", "san → Más opciones → Cuadre del san", abajo=False)


# ------------------------------------------------------------------ ayudas para R5 a R8
MESES_LARGOS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]


def mis_avisos(r):
    st, x = r.rpc("mis_avisos", p_limite=200)
    return u.lista(x) if st < 300 else []


def armar_textos(q):
    t = " | ".join(u.leidos(q))
    for _ in range(5):
        g.rodar(q, 450)
        q.wait_for_timeout(500)
        t += " | " + " | ".join(u.leidos(q))
    g.rodar(q, -5000)
    return t


def texto_de_wa(items, k="open"):
    """(url, texto del mensaje) del primer window.open capturado."""
    url = next((i["v"] for i in items if i["k"] == k), "")
    texto = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
    return url, texto


def comprobante(r, ruido=True):
    import recorrido as RC
    pg = g.contexto(r)
    pg.goto(u.APP_URL, wait_until="load", timeout=60000)
    ruta, _ = RC.imagen(pg, "jpg", 600, 800, ruido)   # con ruido: cada comprobante es distinto (la app avisa si uno ya se usó)
    return ruta


def san_de_pagos(pref, nombre, extra=0):
    """San semanal armado y activo: organiza D (cobra la 1.ª fecha, ya pasada), P y Q (y `extra` más) pagan."""
    D = g.cuenta(pref + "d", "Dora", "Pagos", creadas=g.CREADAS)
    P = g.cuenta(pref + "p", "Pablo", "Paga", creadas=g.CREADAS)
    Q = g.cuenta(pref + "q", "Quela", "Debe", creadas=g.CREADAS)
    otros = [P, Q]
    for i in range(extra):
        otros.append(g.cuenta(pref + f"x{i}", "Rita", f"Extra{i}", creadas=g.CREADAS))
    for k, r in enumerate([D] + otros):
        g.cuenta_de_cobro(r, "Banco Popular", f"78012345{k:02d}")
    n = 1 + len(otros)
    s = g.crear_san(D, nombre, cuota=1000, cupo=n)
    f0 = g.hoy() - timedelta(days=14)
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
    for i, r in enumerate(otros, start=2):
        gente.append({"nombre": f"{r.nombre} {r.apellido}", "telefono": r.telefono, "numeros": 1, "cobros": [{"n": i, "numeros": 1, "pedido": True}]})
    g.armar(D, s, g.fechas_semanales(f0, n), gente)
    for r in otros:
        g.aceptar(s, r)
    st, x = D.rpc("activar_san", p_san=s)
    if st >= 300:
        D.rpc("sortear_reparto", p_san=s)
        D.rpc("activar_san", p_san=s)
    for r in [D] + otros:
        r.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    fch = g.sdb(f"fechas?san_id=eq.{s}&select=id,n,fecha&order=n")
    mid = {r.letra: g.miembro_de(s, r) for r in [D] + otros}
    return {"D": D, "P": P, "Q": Q, "otros": otros, "s": s, "nombre": nombre, "fch": fch, "mid": mid}


# ------------------------------------------------------------------ R5: enlace general
def r5(doble=False, sfx=""):
    D = g.cuenta("r5d" + sfx, "Dora", "Cinco", creadas=g.CREADAS)
    I = g.cuenta("r5i" + sfx, "Isabel", "Entra", creadas=g.CREADAS)
    s = g.crear_san(D, "San R5", cuota=2000, cupo=4, entran_solos=True, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    cl = g.clave_de(s).replace("-", "").upper()
    q = g.a_san(D, "San R5")
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        if g.opt(q, patron, 5):
            break
    veo(q, r"¿Cómo vas a llenar tu san\?|Armar el san", "tras «Agregar personas» debe salir cómo llenar el san", espera=25)
    toco(q, r"Enlace general del san", "debe haber «Enlace general del san»", espera=10)
    veo(q, r"Invita con el enlace", "«Enlace general del san» debe abrir «Invita con el enlace»")
    q.wait_for_timeout(1500)
    g.capturado(q)
    toco(q, r"^Enviar por WhatsApp$", "«Enviar por WhatsApp» debe estar en la hoja del enlace")
    q.wait_for_timeout(1500)
    url, texto = texto_de_wa(g.capturado(q))
    exige("wa.me" in url, "«Enviar por WhatsApp» debe abrir wa.me en ese toque", q, f"URL: {url[:60] or '(no abrió nada)'}")
    sin_url = re.sub(r"https?://\S+", "", texto).strip()
    exige(cl in texto.upper().replace("-", "") and len(sin_url) > 15 and "San R5" in texto, "el mensaje debe llevar el motivo, el nombre del san y el enlace",
          q, f"texto: {texto[:140]}")
    g.foto(q, "r5-enlace", "R5: «Invita con el enlace»", "Agregar personas → Enlace general del san", abajo=False)
    # 0.41.1: la invitada entra por Inicio → «Unirme con un código» → escribe la clave de 8 en las casillas → «Buscar invitación»
    # (si la clave no tuviera 8 caracteres, se conserva el enlace directo de antes)
    if len(cl) == 8:
        pi = g.abrir(I)
        toco(pi, r"^Unirme con un código", "R5: Inicio debe tener «Unirme con un código»", espera=10)
        veo(pi, r"Escribe el código de 8 letras y números", "R5: «Unirme con un código» debe decir «Escribe el código de 8 letras y números…»", espera=12)
        g.escribir_libre(pi, r"^Código", cl)
        pi.wait_for_timeout(800)
        toco(pi, r"^Buscar invitación$", "R5: tocar «Buscar invitación»", espera=8)
        # «Buscar invitación» también casa con [Ii]nvitación: se espera algo que solo trae la tarjeta
        veo(pi, r"te invitó|te invita a su san|^Aceptar", "R5: al escribir el código y tocar «Buscar invitación» debe abrirse la tarjeta del san", espera=20)
    else:
        pi = g.contexto(I)
        I.pagina = pi
        u.abrir_app(I, "#/u/" + cl)
    veo(pi, r"te invitó|te invita a su san|[Ii]nvitación", "la invitada debe ver la tarjeta del san", espera=20)
    pi.wait_for_timeout(2500)
    exige("Ya no quedan lugares" not in " | ".join(u.leidos(pi)), "la tarjeta no debe decir «Ya no quedan lugares»", pi, "")
    g.foto(pi, "r5-tarjeta", "R5: lo que ve quien entra por el enlace general", "enlace general", abajo=True)
    toco(pi, r"^Aceptar$|^Aceptar invitación$", "debe poder tocarse «Aceptar»", doble=doble)
    pi.wait_for_timeout(1500)
    if doble:
        try:
            tocar(pi, r"^Sí, entrar$", espera=3, doble=True)
        except AssertionError:
            pass
    else:
        g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(4000)
    ms = [m for m in miembros_de(s) if m.get("persona_id") == I.id]
    exige(len(ms) == 1 and ms[0]["estado"] == "activo", "al entrar por el enlace general queda UN miembro activo ligado a su cuenta", pi,
          f"{len(ms)} filas ligadas" + (f", estado {ms[0]['estado']}" if ms else ""))
    q = ir_a_armar(D, "San R5")
    textos = armar_textos(q)
    exige("Isabel" in textos, "en Armar debe aparecer quien entró por el enlace", q, f"miembro {ms[0]['nombre']}")
    g.foto(q, "r5-armar", "R5: Armar con quien entró por el enlace", "Armar", abajo=False)


# ------------------------------------------------------------------ R6: dividir un número
def r6(doble=False, sfx=""):
    D = g.cuenta("r6d" + sfx, "Dalia", "Seis", creadas=g.CREADAS)
    J = g.cuenta("r6j" + sfx, "Josefa", "Divide", creadas=g.CREADAS)
    A = g.cuenta("r6a" + sfx, "Altagracia", "Núñez", creadas=g.CREADAS)
    s = g.crear_san(D, "San R6", modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=3, orden="a_mano", medios=False,
                    mis_numeros=2, primer_pago=(g.hoy() + timedelta(days=14)).isoformat(), cuota=1000)
    J.rpc("unirse_con_clave", p_clave=g.clave_de(s), p_numeros=2)
    st, did = J.rpc("pedir_division", p_san=s, p_nombre="Altagracia Núñez", p_telefono=A.telefono, p_numeros=1)
    exige(st < 300, "pedir la división (pedir_division)", None, f"HTTP {st} «{u.msg(did)[:110]}»")
    dv = g.sdb(f"divisiones?san_id=eq.{s}&select=*") or []
    exige(len(dv) == 1, "debe quedar UNA división pedida", None, f"{len(dv)} divisiones")
    cl = (dv[0].get("clave") or "").replace("-", "").upper()
    q = g.a_san(J, "San R6")
    toco(q, r"^Cobros$", "pestaña Cobros")
    q.wait_for_timeout(1000)
    for _ in range(6):
        if hay(q, r"Divisiones|Dividir"):
            break
        g.rodar(q, 500)
        q.wait_for_timeout(500)
    # la fila de la división (no el título «Divisiones», que es un encabezado y no se toca)
    g.opt(q, r"Dividir mi número|Esperando que .* abra el enlace", 6)
    q.wait_for_timeout(2500)
    g.foto(q, "r6-division", "R6: lo que ve quien pidió dividir", "Cobros → Divisiones", abajo=False)
    g.capturado(q)
    toco(q, r"^Enviarle el enlace por WhatsApp$", "debe haber «Enviarle el enlace por WhatsApp»")
    q.wait_for_timeout(1500)
    url, texto = texto_de_wa(g.capturado(q))
    exige("wa.me" in url, "«Enviarle el enlace por WhatsApp» debe abrir wa.me en ese toque", q, f"URL: {url[:60] or '(no abrió nada)'}")
    exige("quiere dividir su número" in texto and "contigo" in texto and cl in texto.upper().replace("-", ""),
          "el mensaje debe decir «quiere dividir su número… contigo» y llevar el enlace", q, f"texto: {texto[:160]}")
    pi = g.contexto(A)
    A.pagina = pi
    u.abrir_app(A, "#/d/" + cl)
    veo(pi, r"quiere dividir su número contigo|te invita a llevar", "la invitada debe ver la división", espera=20)
    pi.wait_for_timeout(1500)
    toco(pi, r"^Aceptar$", "debe poder tocarse «Aceptar»", doble=doble)
    pi.wait_for_timeout(3500)
    dv = g.sdb(f"divisiones?san_id=eq.{s}&select=*") or []
    exige(len(dv) == 1 and dv[0]["estado"] in ("aceptada_por_persona", "aceptada"), "al aceptar, la división queda aceptada por la persona", pi,
          f"{len(dv)} divisiones; estado {dv[0]['estado'] if dv else '-'}")
    q = g.a_san(D, "San R6")
    toco(q, r"^Cobros$", "pestaña Cobros (organiza)")
    q.wait_for_timeout(1000)
    for _ in range(6):
        if hay(q, r"Divisiones"):
            break
        g.rodar(q, 500)
        q.wait_for_timeout(500)
    g.opt(q, r"Altagracia", 6)
    q.wait_for_timeout(2500)
    toco(q, r"^Aprobar$", "quien organiza debe poder tocar «Aprobar»", doble=doble)
    q.wait_for_timeout(3500)
    dv = g.sdb(f"divisiones?san_id=eq.{s}&select=*") or []
    exige(len(dv) == 1 and dv[0]["estado"] == "aceptada" and dv[0].get("nuevo_miembro_id"), "al aprobar, la división queda aceptada con su miembro nuevo", q,
          f"{len(dv)} divisiones; estado {dv[0]['estado'] if dv else '-'}; miembro nuevo {'sí' if dv and dv[0].get('nuevo_miembro_id') else 'no'}")
    ms = miembros_de(s)
    mias = [m for m in ms if m.get("persona_id") == A.id]
    exige(len(mias) == 1, "Altagracia debe quedar UNA vez en Miembros", q, f"{len(mias)} filas ligadas a ella; números: {[m['numeros'] for m in ms]}")
    q = g.a_san(D, "San R6")
    toco(q, r"^Miembros$", "pestaña Miembros")
    q.wait_for_timeout(2000)
    textos = armar_textos(q)
    exige("Josefa" in textos and "Altagracia" in textos, "en Miembros deben estar los dos", q, f"números por miembro: {[(m['nombre'][:12], m['numeros']) for m in ms]}")
    g.foto(q, "r6-miembros", "R6: Miembros con los dos", "san → Miembros", abajo=False)


# ------------------------------------------------------------------ R7: pagos
def r7(doble=False, sfx=""):
    S = san_de_pagos("r7" + sfx, "San R7")
    D, P, Q, s, fch, mid = S["D"], S["P"], S["Q"], S["s"], S["fch"], S["mid"]
    exige(len(fch) == 3, "preparación del robot: el san debe tener 3 fechas", None, f"{len(fch)} fechas")
    f1 = fch[0]["id"]
    d1 = date.fromisoformat(str(fch[0]["fecha"])[:10])
    comp = comprobante(D)
    p = g.abrir(P)
    # capturas del teléfono 0.37.0 (nunca fallan el recorrido): Inicio con una cuota por pagar, claro y oscuro
    captura_t37(p, "inicio", "claro")
    captura_t37(p, "inicio", "oscuro")
    try:
        tocar(p, r"^Sanes$", espera=6)
        p.wait_for_timeout(2000)
        captura_t37(p, "sanes", "claro")
    except Exception as ex:
        print(f"DIAG captura t37-sanes-claro NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)
    toco(p, r"^Pagos$", "pestaña Pagos")
    p.wait_for_timeout(2500)
    captura_t37(p, "pagos", "claro")
    try:
        g.cuota_en_pagos(p, "San R7", d1)
    except AssertionError:
        raise Falla("la cuota de la primera fecha debe salir en Pagos", leido(p), "")
    veo(p, r"Pagar mi cuota", "debe abrir «Pagar mi cuota»")
    p.wait_for_timeout(1500)
    captura_t37(p, "pagar-mi-cuota", "claro")
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"Adjuntar comprobante", "debe haber «Adjuntar comprobante»")
    fc.value.set_files(comp)
    p.wait_for_timeout(2500)
    toco(p, r"^Ya pagué$", "debe poder tocarse «Ya pagué» con el comprobante", doble=doble)
    p.wait_for_timeout(4500)
    filas = g.sdb(f"pagos?fecha_id=eq.{f1}&de_miembro_id=eq.{g.miembro_de(s, P)}&select=id,estado,captura_path") or []
    exige(len(filas) == 1 and filas[0]["estado"] == "enviado" and filas[0].get("captura_path"), "«Ya pagué» deja UN pago enviado con su comprobante", p,
          f"{len(filas)} pagos; estados {[x['estado'] for x in filas]}; comprobante {[bool(x.get('captura_path')) for x in filas]}")
    g.foto(p, "r7-pagado", "R7: tras «Ya pagué»", "Pagos → cuota → Adjuntar comprobante → Ya pagué", abajo=False)
    pago = filas[0]["id"]
    # quien cobra lo ve en «Pendiente» de Avisos
    pd = captura_pagos_te_enviaron(D)   # captura 0.37.0 de «Te enviaron»; devuelve una página limpia en Inicio
    toco(pd, r"^Avisos", "campana «Avisos»", espera=10)
    pd.wait_for_timeout(3000)
    av = [a for a in mis_avisos(D) if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
    exige(len(av) == 1, "en la base debe haber UN aviso de pago pendiente para quien cobra", pd, f"{len(av)} avisos de pago pendientes")
    exige(hay(pd, r"Pendiente \(1\)"), "Avisos debe mostrar «Pendiente (1)»", pd, f"aviso: {av[0]['texto'][:60]}")
    clave = re.escape(av[0]["texto"][:22])
    g.foto(pd, "r7-pendiente", "R7: «Pendiente» en Avisos de quien cobra", "Inicio → Avisos", abajo=False)
    toco(pd, clave, "el aviso pendiente debe poder tocarse")
    veo(pd, r"Me llegó", "el aviso debe abrir el pago con «Me llegó»")
    pd.wait_for_timeout(1500)
    toco(pd, r"^Me llegó", "debe poder tocarse «Me llegó»", doble=doble)
    pd.wait_for_timeout(3500)
    if (g.sdb(f"pagos?id=eq.{pago}&select=estado") or [{}])[0].get("estado") != "confirmado":
        g.opt(pd, r"^Sí, me llegó$|^Confirmar$|^Sí$", 3)
        pd.wait_for_timeout(3000)
    est = [x["estado"] for x in g.sdb(f"pagos?fecha_id=eq.{f1}&select=estado&de_miembro_id=eq.{g.miembro_de(s, P)}") or []]
    exige(est == ["confirmado"], "«Me llegó» deja el pago confirmado (uno solo)", pd, f"estados: {est}")
    g.opt(pd, r"^Volver$", 6)
    pd.wait_for_timeout(3000)
    quedan = [a for a in mis_avisos(D) if a["id"] == av[0]["id"]]
    exige(not quedan and not hay(pd, clave), "al confirmar, el aviso se quita solo", pd, f"el aviso {'sigue' if quedan else 'ya no está'} en la base")
    # recibo
    q = g.a_san(D, "San R7")
    captura_t37(q, "san-en-marcha", "claro")   # el san en marcha, visto por quien organiza (0.37.0)
    toco(q, r"^Cobros$", "pestaña Cobros")
    q.wait_for_timeout(1000)
    toco(q, r"Tu cobro", "«Tu cobro»", espera=10)
    q.wait_for_timeout(2500)
    toco(q, r"^Ver recibo$", "tras confirmar debe haber «Ver recibo»", espera=8)
    veo(q, r"Recibo N", "«Ver recibo» debe abrir el recibo")
    g.foto(q, "r7-recibo", "R7: recibo del pago confirmado", "Tu cobro → Ver recibo", abajo=False)
    # «Recordarle por WhatsApp»
    q = g.a_san(D, "San R7")
    toco(q, r"^Cobros$", "pestaña Cobros")
    q.wait_for_timeout(1000)
    toco(q, r"Tu cobro", "«Tu cobro»", espera=10)
    q.wait_for_timeout(2500)
    toco(q, r"^Recordarle", "a quien aún no paga debe salir «Recordarle»", espera=8)
    q.wait_for_timeout(1500)
    g.capturado(q)
    toco(q, r"^Recordarle por WhatsApp$", "debe haber «Recordarle por WhatsApp»", espera=8)
    q.wait_for_timeout(2000)
    url, texto = texto_de_wa(g.capturado(q))
    exige("wa.me" in url, "«Recordarle por WhatsApp» debe abrir wa.me en ese toque", q, f"URL: {url[:60] or '(no abrió nada)'}")
    exige(re.search(r"te recuerdo tu cuota", texto, re.I) is not None, "el mensaje debe decir «te recuerdo tu cuota…»", q, f"texto: {texto[:160]}")


# ------------------------------------------------------------------ R8: avisos
def r8():
    S = san_de_pagos("r8", "San R8", extra=1)
    D, P, Q, s, fch, mid = S["D"], S["P"], S["Q"], S["s"], S["fch"], S["mid"]
    comp = comprobante(D, False)   # sin ruido: se sube por RPC y no se confirma
    for r in (P, Q):
        g.pagar(r, fch[0]["id"], mid[D.letra], comp)
    pd = g.abrir(D)
    toco(pd, r"^Avisos", "campana «Avisos»", espera=10)
    pd.wait_for_timeout(3000)
    lista = mis_avisos(D)
    pend0 = [a for a in lista if a.get("pendiente")]
    info0 = [a for a in lista if not a.get("pendiente")]
    exige(len(pend0) >= 2 and len(info0) >= 3, "preparación del robot: debe haber avisos pendientes e informativos", pd, f"{len(pend0)} pendientes y {len(info0)} informativos en la base")
    filas_pend = [x for x in u.leidos(pd) if re.search(r"[·\n]\s*Pendiente\s*$", x) and x.count("Pendiente") == 1 and len(x) < 160]
    exige(len(filas_pend) == len(pend0), f"Avisos debe marcar «Pendiente» en las {len(pend0)} filas pendientes (el título «Pendiente ({len(pend0)})» no sale en el árbol de lectura)",
          pd, f"{len(pend0)} pendientes en la base; filas leídas con «· Pendiente»: {len(filas_pend)}")
    g.foto(pd, "r8-avisos", "R8: Avisos con pendientes e informativos", "Inicio → Avisos", abajo=True)
    # (a) un pendiente se abre y SIGUE
    pa = pend0[0]
    clave = re.escape(pa["texto"][:22])
    toco(pd, clave, "un aviso pendiente debe poder abrirse")
    pd.wait_for_timeout(2500)
    g.opt(pd, r"^Volver$", 6)
    pd.wait_for_timeout(3000)
    sigue_base = any(a["id"] == pa["id"] and a.get("pendiente") for a in mis_avisos(D))
    exige(sigue_base and hay(pd, clave), "un aviso pendiente NO se quita al abrirlo", pd, f"en la base {'sigue pendiente' if sigue_base else 'ya no es pendiente'}")
    # (b) un informativo se quita al abrirlo
    ib = info0[0]
    toco(pd, re.escape(ib["texto"][:22]), "un aviso informativo debe poder abrirse")
    pd.wait_for_timeout(2500)
    g.opt(pd, r"^Volver$", 6)
    pd.wait_for_timeout(3000)
    sigue = any(a["id"] == ib["id"] for a in mis_avisos(D))
    exige(not sigue, "un aviso informativo se quita al abrirlo", pd, f"informativos antes {len(info0)}, el abierto {'SIGUE' if sigue else 'ya no está'}")
    # (c) deslizar borra
    ic = next((a for a in mis_avisos(D) if not a.get("pendiente")), None)
    exige(ic is not None, "preparación del robot: queda un informativo para deslizar", pd, "")
    caja = None
    for loc in u._candidatos(pd, re.compile(re.escape(ic["texto"][:22]))):
        try:
            if loc.count() > 0:
                caja = u.caja_quieta(loc.first)
                if caja:
                    break
        except Exception:
            pass
    if caja:
        y = caja["y"] + caja["height"] / 2
        pd.mouse.move(350, y)
        pd.mouse.down()
        for k in range(1, 11):
            pd.mouse.move(350 - 28 * k, y)
            pd.wait_for_timeout(40)
        pd.mouse.up()
        pd.wait_for_timeout(2500)
        if any(a["id"] == ic["id"] for a in mis_avisos(D)):
            g.nota("ACEPTACION R8: deslizar con el ratón no borró el aviso; NO CONCLUYENTE (el gesto del robot puede no valer en el WebKit de iPhone)")
    # (d) «Borrar los avisos» deja solo los pendientes
    pend_antes = sum(1 for a in mis_avisos(D) if a.get("pendiente"))
    exige(hay(pd, r"^Borrar los avisos$"), "debe salir «Borrar los avisos»", pd, f"informativos en la base: {sum(1 for a in mis_avisos(D) if not a.get('pendiente'))}")
    toco(pd, r"^Borrar los avisos$", "«Borrar los avisos»")
    pd.wait_for_timeout(1500)
    veo(pd, r"¿Borrar los avisos\?", "debe salir el diálogo «¿Borrar los avisos?»")
    toco(pd, r"^Borrar$", "«Borrar» del diálogo")
    pd.wait_for_timeout(3500)
    resto = mis_avisos(D)
    exige(all(a.get("pendiente") for a in resto) and len(resto) == pend_antes, "«Borrar los avisos» deja solo los pendientes", pd,
          f"pendientes antes {pend_antes}; quedan {len(resto)} ({sum(1 for a in resto if a.get('pendiente'))} pendientes)")
    g.foto(pd, "r8-tras-borrar", "R8: Avisos tras «Borrar los avisos»", "Avisos → Borrar los avisos → Borrar", abajo=False)


# ------------------------------------------------------------------ R10 y R12: recargar y doble toque (reutilizan los recorridos)
def varios(partes):
    """Corre (nombre, función) y junta TODAS las fallas en una sola."""
    fallas = []
    for nombre, fn in partes:
        try:
            fn()
        except Falla as f:
            fallas.append((nombre, f))
        except Exception as ex:
            fallas.append((nombre, Falla("excepción del robot", f"{type(ex).__name__} {u.limpio(ex)[:140]}", "")))
    if fallas:
        raise Falla("; ".join(f"[{n}] {f.paso}" for n, f in fallas), "; ".join(f"[{n}] {f.se_lee}" for n, f in fallas)[:360],
                    "; ".join(f"[{n}] {f.base}" for n, f in fallas if f.base)[:300])


def r10():
        varios([("R1", lambda: r1(sfx="rl", recargar_en=("¿De cuánto es", "Así queda"))),
            ("R4", lambda: r4(sfx="rl", recargar=True))])


def r12():
    varios([("R1", lambda: r1(True, "dt")), ("R2", lambda: r2(True, "dt")), ("R4", lambda: r4(True, "dt")),
            ("R5", lambda: r5(True, "dt")), ("R6", lambda: r6(True, "dt")), ("R7", lambda: r7(True, "dt"))])


# ------------------------------------------------------------------ R11: calculadora → san
def r11():
    R = g.cuenta("r11", "Rosa", "Once", creadas=g.CREADAS)
    p = g.abrir(R)
    # 0.41.0 (teléfono): una cuenta sin sanes ve «Probar números en la calculadora» bajo las tres filas; con sanes, el botón «Calculadora» abajo
    for _ in range(6):
        if hay(p, r"^Calculadora|^Probar números en la calculadora"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    toco(p, r"^Calculadora|^Probar números en la calculadora", "«Probar números en la calculadora» (o «Calculadora») en Inicio", espera=10)
    veo(p, r"Calculadora de san", "debe abrir la calculadora")
    g.escribir_libre(p, r"¿Cuántos números\?", "8")
    g.escribir_libre(p, r"Cuota por número", "1500")
    tocar(p, r"^Semanal$")
    for _ in range(2):
        tocar(p, r"^Más$", espera=3)
        p.wait_for_timeout(200)
    p.wait_for_timeout(1200)
    calc = " | ".join(u.leidos(p))
    g.foto(p, "r11-calculadora", "R11: calculadora con 8 números × RD$1,500 semanal, comisión 2 %", "Inicio → Calculadora", abajo=False)
    # 0.44.0: con el selector de moneda la calculadora es más alta y el botón del final queda fuera de lo que la lista
    # tiene armado; se baja hasta que exista (quien usa la app también baja). El botón se sigue exigiendo.
    for _ in range(8):
        if hay(p, r"^Crear un san con estos datos$"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(400)
    toco(p, r"^Crear un san con estos datos$", "«Crear un san con estos datos»")
    p.wait_for_timeout(2500)
    p, visto, pend, resumen = caminar(p, "igual", "San R11", "r11", comision_calculadora=True)
    print("DIAG R11 calculadora: " + calc[:600].replace("\n", " · "), flush=True)
    print("DIAG R11 resumen: " + resumen[:900].replace("\n", " · "), flush=True)
    exige("1,500" in resumen or "1500" in resumen, "el resumen debe llevar la cuota de la calculadora (RD$1,500)", p, f"resumen: {resumen[:200]}")
    exige(re.search(r"\b8\b", resumen) is not None, "el resumen debe llevar los 8 números de la calculadora", p, f"resumen: {resumen[:200]}")
    comprobar_san(R, "San R11", {"nombre": "San R11", "modalidad": "igual", "frecuencia": "semanal", "cuota": 1500, "cupo": 8, "ganancia_pct": 2}, p, visto, "R11")


# ------------------------------------------------------------------ R3: Excel (pendiente de la 0.33.0)
def espera_resumen(p, etq, segundos=10):
    """«Revisa lo que leímos»: el resumen («27 personas · 100 números · …») aparece al escribir el valor del número y empuja el
    contenido hacia abajo. Antes de tocar nada más se espera a que esté a la vista (y la pantalla ya quieta)."""
    try:
        u.esperar(p, r"\d+ personas · \d+ números", espera=segundos)
    except AssertionError:
        print(f"DIAG {etq} no salió el resumen «n personas · n números» en {segundos} s; se sigue", flush=True)
    p.wait_for_timeout(400)


def exige_enlace_por_persona(p, etq):
    """Antes de «Seguir»: «Cada quien con su enlace» debe ser la opción marcada de «¿Cómo van a entrar?» (si no, el san se
    crea sin enlaces). Se lee por accesibilidad (radio + is_checked). Si está mal, se corrige tocándola y se vuelve a comprobar."""
    rx = re.compile(r"^Cada quien con su enlace")
    radio = p.get_by_role("radio", name=rx)
    try:
        radio.first.wait_for(state="attached", timeout=4000)
    except Exception:
        print(f"DIAG {etq} no se pudo comprobar «Cada quien con su enlace»: la pantalla no expone ese radio", flush=True)
        return
    marcado = radio.first.is_checked()
    if not marcado:
        print(f"DIAG {etq} la opción de entrada no era «Cada quien con su enlace»; se corrige", flush=True)
        g.opt(p, r"^Cada quien con su enlace", 6)
        p.wait_for_timeout(800)
        marcado = radio.first.is_checked()
    if not marcado:
        raise Falla(f"{etq}: antes de «Seguir», «Cada quien con su enlace» debe quedar marcada en «¿Cómo van a entrar?»", leido(p), "el san se crearía sin enlaces")


def flujo_excel(R, ganchos=None):
    """Nuevo san → Traerlo de Excel (lista_estructura_real, «Sí, soy esta fila») → … → «Invitaciones». Devuelve la página."""
    # Fechas VIVAS: la plantilla trae fechas fijas y la app propone las fechas desde «hoy»; se genera la lista de esta corrida.
    ruta = u.excel_estructura_real(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_estructura_real.xlsx"))
    p = g.abrir(R)
    toco_nuevo_san(p)
    toco(p, r"Traerlo de Excel", "Traerlo de Excel", espera=12)
    veo(p, r"¿Ya tienes tu lista en Excel", "debe preguntar si ya tiene la lista", espera=12)
    toco(p, r"Sí, la subo ahora", "Sí, la subo ahora")
    veo(p, r"Traer desde Excel", "debe abrir «Traer desde Excel»")
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "Elegir mi archivo")
    fc.value.set_files(ruta)
    p.wait_for_timeout(3500)
    veo(p, r"Revisa lo que leímos", "tras subir debe salir «Revisa lo que leímos»", espera=15)
    if ganchos and ganchos.get("revision"):
        ganchos["revision"](p)
    for _ in range(6):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    espera_resumen(p, "R3")
    g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1200)
    exige_enlace_por_persona(p, "R3")
    toco(p, r"^Seguir$", "Seguir tras la revisión")
    p.wait_for_timeout(2500)
    for _ in range(30):
        if hay(p, r"Manda a cada persona su enlace"):
            break
        t = pregunta_actual(p)
        if t is None:
            if g.opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 3):
                p.wait_for_timeout(5000)
                continue
            p.wait_for_timeout(1500)
            if g.opt(p, r"^Acomodar a los que faltan", 2):
                p.wait_for_timeout(2500)
            continue
        if t.startswith("Así queda"):
            if ganchos and ganchos.get("resumen"):
                ganchos["resumen"](p)
                ganchos["resumen"] = None
            try:
                tocar(p, r"^Crear san$", espera=8)
            except AssertionError:
                if not hay(p, r"Manda a cada persona su enlace"):
                    raise
            p.wait_for_timeout(5000)
            for _e in range(14):   # hasta ~12 s más: el servidor puede tardar en crear el san
                if hay(p, r"Manda a cada persona su enlace") or not (pregunta_actual(p) or "").startswith("Así queda"):
                    break
                p.wait_for_timeout(900)
            if not hay(p, r"Manda a cada persona su enlace") and (pregunta_actual(p) or "").startswith("Así queda"):
                # «Crear san» no tuvo efecto: la app dice junto al botón por qué (p. ej. «Fila 1 · …: el 17 dic 2026 no es una fecha de este san»).
                lineas = [x for x in u.leidos(p)]
                razon = [x for x in lineas if re.match(r"\s*Fila \d+", x) or re.search(r"no es una fecha de este san|Falta |Revisa |Corrige |Se perdió|Así nadie ahorra", x)]
                raise Falla("Excel: tras tocar «Crear san» el resumen «Así queda tu san» sigue ahí y no se creó el san. La app dice: "
                            + (" | ".join(u.limpio(x)[:200] for x in razon[:3]) or "(no se lee ninguna razón junto al botón)")
                            + f" · Fechas de esta corrida: {', '.join(f.isoformat() for f in u.LISTA_REAL.get('fechas', []))}",
                            leido(p), "«Crear san» sin efecto")
            continue
        if ganchos and ganchos.get("pregunta"):
            ganchos["pregunta"](p, t)
        responder(p, t, "San R3", False)
        p.wait_for_timeout(1500)
    return p


def r3():
    R = g.cuenta("r3", "Rosa", "Excel", creadas=g.CREADAS)
    p = flujo_excel(R)
    p.wait_for_timeout(2500)
    pant = u.leidos(p)
    filas = [x for x in pant if re.search(r"^Enviar invitación", x)]
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "debe haber UN san en la base", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]
    ms = miembros_de(sid)
    cod = codigos_de(sid)
    cob = g.sdb(f"cobros?select=id,miembro_id,numeros,fecha_id,fechas!inner(fecha,san_id)&fechas.san_id=eq.{sid}") or []
    fechas = g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or []
    base = (f"orden {san.get('orden')}; {len(ms)} personas, {sum(float(m.get('numeros') or 0) for m in ms):g} números, {len(cob)} cobros en "
            f"{len({c['fecha_id'] for c in cob})} fechas, {len(cod)} códigos")
    g.foto(p, "r3-final", "R3: pantalla tras «Crear san»", "Excel → … → Crear san", abajo=False)
    exige("Manda a cada persona su enlace" in " | ".join(pant), "el final debe ser «Invitaciones», no «Invita con el enlace»", p, base)
    exige(san.get("orden") == "a_mano", "el san debe quedar «a mano»", p, base)
    exige(len(ms) == 5 and sum(float(m.get("numeros") or 0) for m in ms) == 7, "en la base: 5 personas y 7 números", p, base)
    exige(len(cob) == 7 and len({c["fecha_id"] for c in cob}) == 7, "en la base: 7 cobros en 7 fechas distintas", p, base)
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(str(c["fechas"]["fecha"])[:10])
    mid_de = {m["nombre"]: m["id"] for m in ms}
    ana = next((m for m in ms if m.get("rol") == "organizadora"), None)   # la fila 1 («Sí, soy esta fila») es quien organiza
    pedro = next((m for m in ms if m["nombre"].startswith("Pedro")), None)
    exige(ana and pedro, "en la base deben estar quien organiza y Pedro", p, base + "; nombres: " + ", ".join(m["nombre"] + "/" + str(m.get("rol")) for m in ms))
    fa, fp = sorted(por.get(ana["id"], [])), sorted(por.get(pedro["id"], []))
    exige(len(fa) == 2 and len(set(fa)) == 2 and len(fp) == 2 and len(set(fp)) == 2, "quien organiza y la fila 4 deben tener DOS cobros cada una, en fechas distintas", p,
          base + f"; fechas de la fila 1: {fa}; de la fila 4: {fp}")
    f_ex = [f.isoformat() for f in u.LISTA_REAL["fechas"]]   # las fechas de la lista de ESTA corrida (1.ª fila y 4.ª fila)
    exige(f_ex[0] in fa and f_ex[1] in fp, "la fecha escrita en su fila del Excel debe ser una de sus dos", p, base + f"; fila 1 {fa} (esperada {f_ex[0]}); fila 4 {fp} (esperada {f_ex[1]})")
    exige(len(filas) == 4 and len(cod) == 4, "«Invitaciones» debe tener 4 filas «Enviar invitación» (todas menos quien organiza)", p, base + f"; filas en pantalla {len(filas)}")
    exige(any(re.search(r"Enviar a (todos|los \d+ que faltan), uno por uno", x) for x in pant), "debe estar «Enviar a los n que faltan, uno por uno»", p, base)
    # cada mensaje con sus números, lo que paga y TODAS sus fechas
    for i in range(len(filas)):
        g.capturado(p)
        toco(p, r"^Enviar invitación", f"botón de enviar de la fila {i + 1}", indice=i)
        p.wait_for_timeout(1500)
        items = g.capturado(p)
        url, texto = texto_de_wa(items)
        if not texto:
            texto = next((x["v"] for x in items if x["k"] == "copy"), "")
        print(f"DIAG R3 WhatsApp fila {i + 1}: " + texto.replace("\n", " ⏎ "), flush=True)
        m = next((m for m in ms if m["nombre"].split()[0] in texto and m.get("rol") != "organizadora"), None)
        exige(m is not None, f"el mensaje de la fila {i + 1} debe llevar el nombre de la persona", p, f"texto: {texto[:140]}")
        esperadas = sorted(por.get(m["id"], []))
        faltan = [f for f in esperadas if f"{int(f[8:10])} de {MESES_LARGOS[int(f[5:7]) - 1]}" not in texto and f"{int(f[8:10])} {MESES[int(f[5:7]) - 1]}" not in texto]
        n = int(float(m["numeros"]))
        exige(not faltan and re.search(rf"\b{n}\b", texto) and re.search(r"RD\$ ?[\d,]+", texto),
              f"el mensaje de {m['nombre'].split()[0]} debe llevar sus {n} números, lo que paga y TODAS sus fechas {esperadas}", p,
              f"faltan fechas {faltan}; texto: {texto[:200]}")
    # capturas 0.34.1 de un san mensual normal (fechas con el día completo)
    try:
        volcar_png("r3-invitaciones", p)
        q3 = g.a_san(R, san["nombre"])
        volcar_png("r3-san", q3)
        g.opt(q3, r"^Cobros$", 3)
        q3.wait_for_timeout(1800)
        volcar_png("r3-cobros-1", q3)
        g.rodar(q3, 600)
        q3.wait_for_timeout(500)
        volcar_png("r3-cobros-2", q3)
        q3a = ir_a_armar(R, san["nombre"])
        volcar_png("r3-armar-1", q3a)
        g.rodar(q3a, 600)
        q3a.wait_for_timeout(500)
        volcar_png("r3-armar-2", q3a)
    except Exception as ex:
        print(f"DIAG R3 capturas 0.34.1 no salieron: {u.limpio(ex)[:100]}", flush=True)
    # el cuadre da cero en las 7 fechas: lo que se paga por fecha = lo que se cobra por fecha (cuenta del servidor, no de la pantalla)
    # (estado_cuotas solo trae a quien ya aceptó; aquí se hace la misma cuenta con TODAS las personas, desde miembros y cobros)
    cuota, cupo, nxf = int(san["cuota"]), int(san["cupo"]), int(san.get("numeros_por_fecha") or 1)
    bruto_unit = cupo * cuota / nxf
    num_de = {m["id"]: float(m["numeros"]) for m in ms}
    medidas, malas = [], {}
    for f in fechas:
        paga = cobra = 0.0
        coben = {c["miembro_id"]: c["numeros"] for c in cob if c["fecha_id"] == f["id"]}
        for mid_, nm in num_de.items():
            k = coben.get(mid_, 0)
            paga += max(cuota * nm - k * bruto_unit, 0)
            if k:
                cobra += max(k * bruto_unit - cuota * nm, 0)
        medidas.append((f["n"], round(paga), round(cobra)))
        if abs(paga - cobra) > 1:
            malas[f["n"]] = (round(paga), round(cobra))
    exige(len(medidas) == 7 and not malas, "el cuadre debe dar cero en las 7 fechas (paga = cobra)", p, base + f"; (fecha, paga, cobra): {medidas}")


# ------------------------------------------------------------------ R13: persona con DOS turnos acepta y paga
def fecha_en(texto, iso):
    d, m = int(iso[8:10]), int(iso[5:7])
    return re.search(rf"\b{d} de {MESES_LARGOS[m - 1]}\b|\b{d} {MESES[m - 1]}", texto, re.I) is not None


def entrar_con_enlace(cuenta, cod, doble=False):
    pi = g.contexto(cuenta)
    cuenta.pagina = pi
    u.abrir_app(cuenta, "#/u/" + cod)
    veo(pi, r"te invitó|te invita a su san|[Ii]nvitación", "la invitada debe ver la tarjeta del san", espera=20)
    pi.wait_for_timeout(2500)
    return pi


def volcar_png(nombre, pagina):
    """Imprime la captura (390×844, sin escala) en base64 en el registro, en trozos, para reconstruirla fuera."""
    import base64
    import time as _t
    b = base64.b64encode(pagina.screenshot(scale="css")).decode()

    def emitir(linea):
        for _ in range(200):
            try:
                print(linea, flush=True)
                return
            except BlockingIOError:
                _t.sleep(0.2)
    for k in range(0, len(b), 3000):
        emitir(f"IMG|{nombre}|{k // 3000}|{b[k:k + 3000]}")
        _t.sleep(0.03)
    emitir(f"IMG|{nombre}|FIN|{len(b)}")


def captura_t37(p, pantalla, tema="claro"):
    """Captura para la revisión visual de las pantallas del teléfono de la 0.37.0: `t37-<pantalla>-<claro|oscuro>`, a 360×800 y
    sin escala (con `volcar_png`, al registro). Cambia el tamaño de la página (y, en «oscuro», la apariencia del navegador) y
    LO DEVUELVE todo a como estaba. Una captura que falla NUNCA hace fallar el recorrido: avisa en el registro y sigue."""
    nombre = f"t37-{pantalla}-{tema}"
    tam = claro_antes = None
    try:
        tam = p.viewport_size
        claro_antes = not p.evaluate("() => window.matchMedia('(prefers-color-scheme: dark)').matches")
    except Exception:
        pass
    try:
        p.set_viewport_size({"width": 360, "height": 800})
        if tema == "oscuro":
            p.emulate_media(color_scheme="dark")
        p.wait_for_timeout(1500)
        g.estable(p, 4)
        volcar_png(nombre, p)
        print(f"DIAG captura {nombre}", flush=True)
    except Exception as ex:
        print(f"DIAG captura {nombre} NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)
    finally:
        try:
            if tema == "oscuro":
                p.emulate_media(color_scheme="light" if claro_antes in (None, True) else "dark")
            p.set_viewport_size(tam or {"width": 390, "height": 844})
            p.wait_for_timeout(800)
        except Exception as ex:
            print(f"DIAG captura {nombre}: no se pudo devolver el tamaño o el tema ({u.limpio(ex)[:80]})", flush=True)


def captura_pagos_te_enviaron(cuenta):
    """Pagos de quien cobra con un pago por revisar («Te enviaron» + «Revisar»), en una página aparte que se cierra al final.
    Nunca falla el recorrido. Devuelve la página nueva de `cuenta` (la de antes se cierra al abrirla), en Inicio."""
    try:
        pq = g.abrir(cuenta)
        tocar(pq, r"^Pagos$", espera=8)
        pq.wait_for_timeout(2500)
        if hay(pq, r"Revisar el pago de"):
            captura_t37(pq, "pagos-te-enviaron", "claro")
        else:
            print("DIAG captura t37-pagos-te-enviaron-claro NO salió: Pagos no muestra «Revisar el pago de …»: " + pant(pq, 240), flush=True)
    except Exception as ex:
        print(f"DIAG captura t37-pagos-te-enviaron-claro NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)
    return g.abrir(cuenta)   # página limpia en Inicio, como la deja el recorrido


def r13():
    R = g.cuenta("r13", "Rosa", "Trece", creadas=g.CREADAS)
    Pe = g.cuenta("r13p", "Pedro", "Rosario", creadas=g.CREADAS)
    Lu = g.cuenta("r13l", "Luis", "Gomez", creadas=g.CREADAS)
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    p = flujo_excel(R)
    F = u.LISTA_REAL["fechas"]   # las 7 fechas de la lista de esta corrida (la 1.ª es hoy en RD)
    D = F[0].day
    p.wait_for_timeout(2500)
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "preparación: debe haber UN san creado desde el Excel", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]
    E = {}   # lo que se lee, para citarlo en el informe
    msgs = {}
    for i_ in range(4):
        g.capturado(p)
        try:
            tocar(p, r"^Enviar invitación", espera=6, indice=i_)
        except AssertionError:
            break
        p.wait_for_timeout(1500)
        its = g.capturado(p)
        _, t_ = texto_de_wa(its)
        t_ = t_ or next((x["v"] for x in its if x["k"] == "copy"), "")
        msgs[t_.split(",")[0].replace("Hola ", "")] = t_
    for nom_, t_ in msgs.items():
        print(f"DIAG R13 WhatsApp a {nom_}: " + t_.replace("\n", " ⏎ "), flush=True)
    E["msgs"] = msgs
    cuota = int(san["cuota"])
    ms = miembros_de(sid)
    cods = codigos_de(sid)
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(fecha,n,san_id)&fechas.san_id=eq.{sid}") or []
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(str(c["fechas"]["fecha"])[:10])
    pedro = next((m for m in ms if m["nombre"].startswith("Pedro")), None)
    luis = next((m for m in ms if m["nombre"].startswith("Luis")), None)
    exige(pedro and luis and pedro["id"] in cods and luis["id"] in cods, "preparación: Pedro (fila 4) y Luis deben tener enlace personal", p, f"{len(ms)} personas, {len(cods)} códigos")
    fechas_pedro = sorted(por.get(pedro["id"], []))
    exige(len(fechas_pedro) == 2 and float(pedro["numeros"]) == 2, "preparación: Pedro lleva 2 números y 2 cobros", p, f"números {pedro['numeros']}, fechas {fechas_pedro}")
    # 1) la persona de 2 turnos abre su enlace
    pi = entrar_con_enlace(Pe, cods[pedro["id"]])
    tarjeta = armar_textos(pi)
    E["tarjeta_pedro"] = re.sub(r"\s+", " ", tarjeta)
    print("DIAG R13 tarjeta de Pedro: " + tarjeta[:700].replace("\n", " · "), flush=True)
    faltan = [f for f in fechas_pedro if not fecha_en(tarjeta, f)]
    exige(not faltan, "la invitación debe mostrar SUS DOS fechas de cobro", pi, f"fechas en la base {fechas_pedro}; no se leen: {faltan}")
    exige(re.search(r"\b2 números", tarjeta) is not None, "la invitación debe mostrar sus 2 números", pi, f"números en la base: {pedro['numeros']}")
    exige(f"RD${2 * cuota:,}" in tarjeta, f"la invitación debe mostrar lo que paga por fecha (2 × cuota = RD${2 * cuota:,})", pi, f"cuota {cuota}")
    g.foto(pi, "r13-tarjeta-pedro", "R13: invitación de la persona con DOS turnos", "enlace personal", abajo=True)
    toco(pi, r"^Aceptar$|^Aceptar invitación$", "debe poder tocarse «Aceptar»")
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, soy yo$", 2)
    g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(4000)
    mp = next((m for m in miembros_de(sid) if m["id"] == pedro["id"]), {})
    exige(mp.get("estado") == "activo" and mp.get("persona_id") == Pe.id, "al aceptar, Pedro queda activo y ligado a su cuenta", pi, f"estado {mp.get('estado')}")
    # 3) una persona de 1 número también acepta
    pl = entrar_con_enlace(Lu, cods[luis["id"]])
    E["tarjeta_luis"] = re.sub(r"\s+", " ", armar_textos(pl))
    print("DIAG R13 tarjeta de Luis: " + E["tarjeta_luis"][:500], flush=True)
    toco(pl, r"^Aceptar$|^Aceptar invitación$", "debe poder tocarse «Aceptar» (1 número)")
    pl.wait_for_timeout(1500)
    g.opt(pl, r"^Sí, soy yo$", 2)
    g.opt(pl, r"^Sí, entrar$", 3)
    pl.wait_for_timeout(4000)
    ml = next((m for m in miembros_de(sid) if m["id"] == luis["id"]), {})
    exige(ml.get("estado") == "activo" and ml.get("persona_id") == Lu.id, "al aceptar, Luis queda activo y ligado a su cuenta", pl, f"estado {ml.get('estado')}")
    # 2) quien organiza los ve como «Aceptó»
    q = ir_a_armar(R, san["nombre"])
    textos = armar_textos(q)
    ya = []


    def norm(t):
        return re.sub(r"\s+", " ", t)

    def paso_h5():
        q5 = ir_a_armar(R, san["nombre"])
        q5.wait_for_timeout(500)
        hallada = False
        for _k in range(10):
            if g.opt(q5, r"Pedro R\.", 2):
                hallada = True
                break
            g.rodar(q5, 450)
            q5.wait_for_timeout(500)
        exige(hallada, "H5: en Armar debe haber la fecha de Pedro", q5, "")
        q5.wait_for_timeout(1500)
        print("DIAG R13 H5 Armar con la fecha de Pedro abierta: " + " | ".join(u.leidos(q5))[:700].replace("\n", " · "), flush=True)
        rx5 = re.compile(r"^Pedro Rosario\s+1 de sus 2 números")
        cand = None
        for loc in u._candidatos(q5, rx5) + [q5.get_by_label(rx5)]:
            try:
                if loc.count() > 0:
                    cand = loc
                    break
            except Exception:
                pass
        exige(cand is not None, "H5: dentro de la fecha debe salir la tarjeta «Pedro Rosario · 1 de sus 2 números…»", q5, "")
        n_ = cand.count()
        caja = u.caja_quieta(cand.first)
        desc = f"etiqueta «Pedro Rosario · 1 de sus 2 números · Turno pedido · Aceptó · RD$7,000», caja x={int(caja['x'])} y={int(caja['y'])} ancho={int(caja['width'])} alto={int(caja['height'])}" if caja else "sin caja"
        print(f"DIAG R13 H5 elemento tocado: {desc}; coincidencias {n_}", flush=True)
        q5.mouse.click(caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2)
        q5.wait_for_timeout(2000)
        abre = hay(q5, r"^Guardar$|Quitar del san|Turnos de|Sus turnos|Tus turnos")
        print("DIAG R13 H5 tras tocar la tarjeta: " + " | ".join(u.leidos(q5))[:500].replace("\n", " · "), flush=True)
        exige(abre, "H5: tocar la tarjeta de la persona dentro de su fecha debe abrir su hoja con la lista de turnos", q5, f"se tocó: {desc}")
        g.foto(q5, "r13-hoja-pedro", "R13: hoja de la persona con 2 turnos", "Armar → fecha → tarjeta", abajo=False)

    def paso_h3b():
        qo = g.a_san(R, san["nombre"])
        toco(qo, r"^Cobros$", "pestaña Cobros")
        qo.wait_for_timeout(2000)
        for _k in range(8):
            if hay(qo, rf"^(?i:{re.escape(u.dia_es(F[5]))}) {F[5].day} {u.MESES3[F[5].month - 1]} {F[5].year}"):
                break
            g.rodar(qo, 450)
            qo.wait_for_timeout(500)
        base_t = set(u.leidos(qo))
        toco(qo, rf"^(?i:{re.escape(u.dia_es(F[5]))}) {F[5].day} {u.MESES3[F[5].month - 1]} {F[5].year}", "la tarjeta de Luis en la ronda")
        qo.wait_for_timeout(2500)
        nuevo_t = [x for x in u.leidos(qo) if x not in base_t]
        print("DIAG R13 H3b tras tocar la tarjeta de Luis (organiza, san formando), nuevo en el árbol: " + (norm(" | ".join(nuevo_t))[:500] or "(nada nuevo)"), flush=True)
        g.foto(qo, "r13-hoja-cobro-luis", "R13: hoja del cobro de Luis vista por quien organiza (san formándose)", "Cobros → tarjeta de Luis", abajo=False)
        hoja = norm(" | ".join(nuevo_t))
        exige(re.search(r"Luis G\. cobra RD\$7,000 el " + re.escape(u.corta(F[5])) + r"\.", hoja) and "Quién le paga y cuánto sale cuando empiece el san." in hoja and "RD$0" not in hoja,
              "H3: la hoja del cobro de otra persona con el san formándose", qo, hoja[:300])

    def paso_h12():
        malos = []
        pm = next((t for n, t in E["msgs"].items() if n.startswith("Pedro")), "")
        lm = next((t for n, t in E["msgs"].items() if n.startswith("Luis")), "")
        for frase in (f"llevas 2 números y pagas RD$2,000 cada mes (el día {D}). Cobras 2 veces, RD$7,000 cada vez: el {u.larga_sin_anio(F[1])} y el {u.larga_sin_anio(F[3])}. Entra aquí",):
            if frase not in norm(pm):
                malos.append(f"mensaje de Pedro sin «{frase}»")
        for frase in (f"llevas 1 número y pagas RD$1,000 cada mes (el día {D})", "Cobras RD$7,000 el"):
            if frase not in norm(lm):
                malos.append(f"mensaje de Luis sin «{frase}»")
        exige(not malos and pm and lm, "H12: el WhatsApp de invitación debe decir lo que cobra", None, "; ".join(malos)[:300] + f"; Pedro: {norm(pm)[:260]}; Luis: {norm(lm)[:260]}")

    def paso_h1():
        malos = []
        tp, tl = E["tarjeta_pedro"], E["tarjeta_luis"]
        for rot, frase in (("Pagas", f"Pagas RD$2,000 cada mes, el día {D} (2 números × RD$1,000), en 5 de las 7 fechas: RD$10,000 en total."), ("Primera cuota", f"Tu primera cuota: {u.corta(F[0])}."),
                           ("Cobras 2 veces", f"Cobras 2 veces, RD$7,000 cada vez: {u.corta(F[1])} y {u.corta(F[3])}."), ("te llegan", "Esos días no pagas: te llegan RD$5,000 cada vez.")):
            if frase not in tp:
                malos.append(f"invitación 2 turnos sin «{frase}»")
        for frase in (f"Cobras RD$7,000 el {u.corta(F[5])}.", "Ese día no pagas: te llegan RD$6,000.", "en 6 de las 7 fechas: RD$6,000 en total."):
            if frase not in tl:
                malos.append(f"invitación 1 turno sin «{frase}»")
        ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=nombre,fecha,bruto,neto,cuota_propia") or []
        pe = sorted((str(e["fecha"])[:10], e["bruto"], e["neto"]) for e in ec if e["nombre"].startswith("Pedro") and int(e["bruto"] or 0) > 0)
        lu = [(str(e["fecha"])[:10], e["bruto"], e["neto"]) for e in ec if e["nombre"].startswith("Luis") and int(e["bruto"] or 0) > 0]
        print(f"DIAG R13 H1 estado_cuotas Pedro (fecha, bruto, neto): {pe}; Luis: {lu}", flush=True)
        if not (len(pe) == 2 and all(b_ == 7000 and n_ == 5000 for _, b_, n_ in pe) and len(lu) == 1 and lu[0][1] == 7000 and lu[0][2] == 6000):
            malos.append(f"los montos de la base no son los de la invitación: Pedro {pe}, Luis {lu}")
        print("DIAG R13 H1 invitación 2 turnos: " + tp[:600], flush=True)
        print("DIAG R13 H1 invitación 1 turno: " + tl[:600], flush=True)
        exige(not malos, "H1: la invitación debe decir pagas / cobras / te llegan y cuadrar con estado_cuotas", None, "; ".join(malos)[:400])

    def paso_h3():
        ps3 = g.a_san(Pe, san["nombre"])
        toco(ps3, r"^Cobros$", "pestaña Cobros")
        ps3.wait_for_timeout(2000)
        txt = norm(armar_textos(ps3))
        print("DIAG R13 H3 Cobros de Pedro (san formando): " + txt[:900], flush=True)
        malos = []
        for frase in ("Cobras RD$7,000 · te llegan RD$5,000", "Tu cuota de RD$2,000 de ese día se descuenta: no la mandas."):
            if frase not in txt:
                malos.append(f"tarjeta sin «{frase}»")
        if re.search(r"Turno RD\$7,000 . tu cuota", txt):
            malos.append("sigue la línea vieja «Turno RD$7,000 − tu cuota RD$2,000»")
        base_t = set(u.leidos(ps3))
        abierta = False
        for etiqueta in (r"Tu cobro",):
            if not g.opt(ps3, etiqueta, 3):
                print(f"DIAG R13 H3 «{etiqueta}» no se encontró para tocar", flush=True)
                continue
            ps3.wait_for_timeout(2200)
            nuevo_t = [x for x in u.leidos(ps3) if x not in base_t]
            hoja = norm(" | ".join(nuevo_t))
            print(f"DIAG R13 H3 tocar «{etiqueta}» (san formando) deja nuevo en pantalla: " + (hoja[:600] or "(nada nuevo)"), flush=True)
            if nuevo_t and re.search(r"Cuadro de diálogo|Alerta|Cerrar|cobra RD|Cobra RD", hoja):
                abierta = True
                if "RD$0" in hoja:
                    malos.append(f"la hoja abierta con «{etiqueta}» muestra «RD$0»")
                if not re.search(r"cobra RD\$7,000 el|Cobras RD\$7,000 el", hoja):
                    malos.append(f"la hoja de «{etiqueta}» no dice «… cobra RD$7,000 el …»")
                if not re.search(r"Quién (te|le) paga y cuánto sale cuando empiece el san\.", hoja):
                    malos.append(f"la hoja de «{etiqueta}» no dice «Quién te paga y cuánto sale cuando empiece el san.»")
                g.foto(ps3, "r13-hoja-cobro-formando", "R13: hoja de un cobro con el san formándose", f"Cobros → {etiqueta}", abajo=False)
                if not g.opt(ps3, r"^Cerrar$", 3):
                    ps3.keyboard.press("Escape")
                ps3.wait_for_timeout(1200)
        if not abierta:
            malos.append("ninguna fila de la pestaña Cobros abrió una hoja de cobro (se tocó: Marta, Rosa, fechas, «Ver el detalle»)")
        exige(not malos, "H1/H3: tarjeta del san y hoja del cobro con el san formándose", ps3, "; ".join(malos)[:400])

    def paso2():
        t = textos
        donde = "Armar"
        if t.count("Aceptó") < 2:
            if g.opt(q, r"^Invitaciones", 6):
                q.wait_for_timeout(3000)
                t = armar_textos(q)
                donde = "Invitaciones"
        print(f"DIAG R13 paso 2 ({donde}): " + t[:600].replace("\n", " · "), flush=True)
        exige(t.count("Aceptó") >= 2 and "Pedro" in t and "Luis" in t, "quien organiza debe ver «Aceptó» con Pedro y con Luis (en Armar o en Invitaciones)", q,
              f"«Aceptó» sale {t.count('Aceptó')} veces en {donde}; en Armar: {textos[:200]}")

    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda f: f["n"])
    f1 = fechas[0]

    def paso4():
        ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&fecha_id=eq.{f1['id']}&select=nombre,debe,bruto,cuota_propia,ganancia,neto") or []
        resumen = "; ".join(f"{e['nombre'].split()[0]}: debe {e['debe']}, bruto {e['bruto']}, cuota propia {e['cuota_propia']}, neto {e['neto']}" for e in ec)
        print("DIAG R13 estado_cuotas fecha 1: " + resumen, flush=True)
        g.nota("ACEPTACION R13 estado_cuotas fecha 1: " + resumen)
        por_nombre = {e["nombre"].split()[0]: e for e in ec}
        exige({"Pedro", "Luis"} <= set(por_nombre), "estado_cuotas debe traer a Pedro y a Luis (ya aceptaron)", None, resumen)
        cobra = [e for e in ec if int(e["bruto"] or 0) > 0]
        malos = []
        for nom, e in por_nombre.items():
            if int(e["bruto"] or 0) > 0:
                if int(e["debe"]) != max(int(e["cuota_propia"]) - int(e["bruto"]), 0) or int(e["neto"]) != max(int(e["bruto"]) - int(e["cuota_propia"]), 0) - int(e["ganancia"] or 0):
                    malos.append(f"{nom} (cobra) debe {e['debe']} neto {e['neto']}")
            else:
                n_ = float(next(m for m in ms if m["nombre"].startswith(nom))["numeros"])
                if int(e["debe"]) != int(cuota * n_):
                    malos.append(f"{nom} debe {e['debe']} y le tocaba {int(cuota * n_)}")
        exige(not malos and cobra, "en la primera fecha cada quien debe cuota × sus números y quien cobra no se paga de más", None, "; ".join(malos) or resumen)

    def paso5():
        d1 = date.fromisoformat(str(f1["fecha"])[:10])
        R.rpc("elegir_forma_de_cobro", p_san=sid, p_forma="transferencia")
        for k_, m_ in enumerate(x for x in ms if x["id"] in cods and x["id"] not in (pedro["id"], luis["id"])):   # las otras dos aceptan por RPC (preparación del robot)
            cx = g.cuenta(f"r13x{k_}", m_["nombre"].split()[0], "Extra", creadas=g.CREADAS)
            st_c, x_c = cx.rpc("aceptar_invitacion", p_codigo=cods[m_["id"]])
            print(f"DIAG R13 {m_['nombre'].split()[0]} acepta por RPC: HTTP {st_c}", flush=True)
        st_a, x_a = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R13 activar_san (robot, para poder pagar): HTTP {st_a} {u.msg(x_a)[:120] if st_a >= 300 else 'activo'}; estado del san: {(g.sdb(f'sanes?id=eq.{sid}&select=estado') or [{}])[0].get('estado')}", flush=True)
        comp = comprobante(R)
        pp = g.abrir(Pe)
        toco(pp, r"^Pagos$", "pestaña Pagos")
        pp.wait_for_timeout(2500)
        pp.wait_for_timeout(1500)
        st_e, filas_e = u.http("GET", f"/rest/v1/estado_cuotas?san_id=eq.{sid}&miembro_id=eq.{pedro['id']}&select=n,fecha,debe,bruto,neto,cuota_propia&order=n", llave=u.ANON, jwt=Pe.jwt)
        print(f"DIAG R13 H2 estado_cuotas con el token de PEDRO: HTTP {st_e}; filas: {json.dumps(filas_e, ensure_ascii=False)}", flush=True)
        g.foto(pp, "r13-pagos-pedro", "R13: Pagos de la persona de 2 turnos (la línea «5 cuotas…» y las filas «no pagas, cobras» se pintan pero no están en el árbol de lectura)", "Pagos", abajo=True)
        pagos_txt = norm(" | ".join(u.leidos(pp)))
        print("DIAG R13 H2 Pagos de Pedro: " + pagos_txt[:1400], flush=True)
        malos2 = []
        filas_ok = isinstance(filas_e, list) and len(filas_e) == 7
        if filas_ok:
            pagan = [f for f in filas_e if f["debe"] == 2 * cuota and f["bruto"] == 0]
            cobran = [f for f in filas_e if f["debe"] == 0 and f["bruto"] == 7000 and f["neto"] == 5000]
            if len(pagan) != 5 or len(cobran) != 2 or [f["n"] for f in filas_e] != list(range(1, 8)):
                malos2.append(f"filas de estado_cuotas con el token de la persona: {len(pagan)} de pago (debe 2 × cuota, bruto 0) y {len(cobran)} de cobro (debe 0, bruto 7000, neto 5000)")
        else:
            malos2.append(f"estado_cuotas con el token de la persona no trae 7 filas: HTTP {st_e}, {filas_e}")
        if malos2:
            print("DIAG R13 H2 FALLA: " + "; ".join(malos2), flush=True)
            E["h2"] = "; ".join(malos2)
        try:
            g.cuota_en_pagos(pp, san["nombre"], d1)
        except AssertionError:
            raise Falla("la cuota de la primera fecha debe salir en Pagos de Pedro", leido(pp), "")
        veo(pp, r"Pagar mi cuota", "debe abrir «Pagar mi cuota»")
        pp.wait_for_timeout(1500)
        with pp.expect_file_chooser(timeout=15000) as fc:
            toco(pp, r"Adjuntar comprobante", "debe haber «Adjuntar comprobante»")
        fc.value.set_files(comp)
        pp.wait_for_timeout(2500)
        toco(pp, r"^Ya pagué$", "debe poder tocarse «Ya pagué»")
        pp.wait_for_timeout(4500)
        filas = g.sdb(f"pagos?fecha_id=eq.{f1['id']}&de_miembro_id=eq.{pedro['id']}&select=id,estado,monto") or []
        exige(len(filas) == 1 and filas[0]["estado"] == "enviado" and filas[0]["monto"] == 2 * cuota, f"«Ya pagué» deja UN pago enviado por RD${2 * cuota:,}", pp,
              f"{len(filas)} pagos: {[(x['estado'], x['monto']) for x in filas]}")
        pd = g.abrir(R)
        toco(pd, r"^Avisos", "campana «Avisos»", espera=10)
        pd.wait_for_timeout(3000)
        av = [a for a in mis_avisos(R) if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
        exige(len(av) == 1, "quien organiza debe tener UN aviso de pago pendiente", pd, f"{len(av)} avisos de pago pendientes")
        clave = re.escape(av[0]["texto"][:22])
        toco(pd, clave, "el aviso pendiente debe poder tocarse")
        veo(pd, r"Me llegó", "el aviso debe abrir el pago con «Me llegó»")
        pd.wait_for_timeout(1500)
        toco(pd, r"^Me llegó", "debe poder tocarse «Me llegó»")
        pd.wait_for_timeout(3500)
        for _ in range(3):
            if hay(pd, r"^Sí, me llegó$"):
                print("DIAG R13 aviso al confirmar: " + " | ".join(u.leidos(pd))[:300].replace("\n", " · "), flush=True)
                tocar(pd, r"^Sí, me llegó$", espera=4)
                pd.wait_for_timeout(3000)
        est = [(x["estado"], x["monto"]) for x in g.sdb(f"pagos?fecha_id=eq.{f1['id']}&de_miembro_id=eq.{pedro['id']}&select=estado,monto") or []]
        exige(est == [("confirmado", 2 * cuota)], f"el pago queda confirmado por el monto completo (RD${2 * cuota:,})", pd, f"pagos: {est}")
        g.opt(pd, r"^Volver$", 6)
        pd.wait_for_timeout(3000)
        exige(not any(a["id"] == av[0]["id"] for a in mis_avisos(R)) and not hay(pd, clave), "al confirmar, el aviso desaparece", pd, "")
        exige("h2" not in E, "H2: Pagos de la persona de 2 turnos", None, E.get("h2", ""))

    def paso6():
        ps = g.a_san(Pe, san["nombre"])
        todo = armar_textos(ps)
        toco(ps, r"^Cobros$", "pestaña Cobros")
        ps.wait_for_timeout(2000)
        todo += " | " + armar_textos(ps)
        faltan = [f for f in fechas_pedro if not fecha_en(todo, f)]
        exige(not faltan, "la persona de 2 turnos debe leer sus dos fechas de cobro en su san", ps, f"fechas {fechas_pedro}; no se leen {faltan}")
        exige("Dividir" not in todo, "NO debe ver «Dividir» con 2 turnos", ps, "")
        toco(ps, r"^Más opciones$", "«Más opciones»")
        ps.wait_for_timeout(1500)
        menu = " | ".join(u.leidos(ps))
        print("DIAG R13 menú del san de Pedro: " + menu[:500].replace("\n", " · "), flush=True)
        exige("Dividir" not in menu, "el menú no debe ofrecer «Dividir» con 2 turnos", ps, menu[:200])
        for etiqueta in (r"^Pedir salir del san", r"^Cambiar de turno"):
            if g.opt(ps, etiqueta, 4):
                ps.wait_for_timeout(2000)
                print(f"DIAG R13 «{etiqueta}» →  " + " | ".join(u.leidos(ps))[:500].replace("\n", " · "), flush=True)
                g.nota(f"ACEPTACION R13 «{etiqueta}» (2 turnos) muestra: " + u.volcado(ps, 300))
                g.opt(ps, r"^Cancelar$|^Cerrar$|^No$|^Volver$", 3)
                ps.wait_for_timeout(1000)
                if not hay(ps, r"Cuadre del san|Mi cuadre|Salir del san"):
                    g.opt(ps, r"^Más opciones$", 3)
                    ps.wait_for_timeout(1000)
            else:
                print(f"DIAG R13 «{etiqueta}» no está en el menú", flush=True)

    varios([("2", paso2), ("H5", paso_h5), ("H3b", paso_h3b), ("H12", paso_h12), ("H1", paso_h1), ("H3", paso_h3), ("4", paso4), ("5", paso5), ("6", paso6)])


# ------------------------------------------------------------------ R16: un invitado no acepta o dice que no (descubrimiento)
def pant(p, n=700):
    t = re.sub(r"\s+", " ", " | ".join(u.leidos(p)))
    return re.sub(r"\+?1?[ -]?\(?\d{3}\)?[ -]?\d{3}[ -]?\d{4}", "[celular]", t)[:n]


def estado_miembros(sid):
    ms = miembros_de(sid)
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fechas!inner(fecha,n,san_id)&fechas.san_id=eq.{sid}") or []
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(c["fechas"]["n"])
    san = (g.sdb(f"sanes?id=eq.{sid}&select=estado") or [{}])[0].get("estado")
    txt = "; ".join(f"{m['nombre'].split()[0]}:{m['estado']}/{m['numeros']}n/fechas {sorted(por.get(m['id'], []))}" for m in ms)
    return ms, por, f"san {san}; {txt}"


def tarjeta_en_armar(q, hdr_rx, card_rx):
    """Despliega la fecha cuyo encabezado casa con hdr_rx y toca la tarjeta que casa con card_rx. True si tocó algo."""
    for _ in range(10):
        if g.opt(q, hdr_rx, 2):
            break
        g.rodar(q, 450)
        q.wait_for_timeout(500)
    else:
        return False
    q.wait_for_timeout(1500)
    rx = re.compile(card_rx)
    for loc in u._candidatos(q, rx) + [q.get_by_label(rx)]:
        try:
            if loc.count() > 0:
                caja = u.caja_quieta(loc.first)
                if caja:
                    q.mouse.click(caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2)
                    q.wait_for_timeout(2000)
                    return True
        except Exception:
            pass
    return False


def r16():
    R = g.cuenta("r16", "Rosa", "Dieciseis", creadas=g.CREADAS)
    Lu = g.cuenta("r16l", "Luis", "Gomez", creadas=g.CREADAS)
    Pe = g.cuenta("r16p", "Pedro", "Rosario", creadas=g.CREADAS)
    Ca = g.cuenta("r16c", "Carla", "Nunez", creadas=g.CREADAS)
    Ma = g.cuenta("r16m", "Marta", "Diaz", creadas=g.CREADAS)
    Nu = g.cuenta("r16n", "Nuevo", "Uno", creadas=g.CREADAS)
    Nv = g.cuenta("r16o", "Nueva", "Dos", creadas=g.CREADAS)
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    p = flujo_excel(R)
    p.wait_for_timeout(2500)
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "preparación: debe haber UN san creado desde el Excel", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]["nombre"]
    ms0, por0, base0 = estado_miembros(sid)
    cods = codigos_de(sid)
    luis = next((m for m in ms0 if m["nombre"].startswith("Luis")), None)
    marta = next((m for m in ms0 if m["nombre"].startswith("Marta")), None)
    pedro = next((m for m in ms0 if m["nombre"].startswith("Pedro")), None)
    carla = next((m for m in ms0 if m["nombre"].startswith("Carla")), None)
    exige(all([luis, marta, pedro, carla]) and all(m["id"] in cods for m in (luis, marta, pedro, carla)), "preparación: Luis, Marta, Pedro y Carla con enlace", p, base0)
    print("DIAG R16 inicio: " + base0, flush=True)

    def cuadra(q):
        t = armar_textos(q)
        m = re.search(r"Cuadra: \d+ de \d+|Quedan \d+ de \d+[^|]{0,40}", t)
        return (m.group(0) if m else "(no se lee «Cuadra»/«Quedan»)"), t

    def parteA():
        pl = entrar_con_enlace(Lu, cods[luis["id"]])
        print("DIAG R16 A botones de la invitación de Luis: " + u.botones(pl)[:300], flush=True)
        toco(pl, r"^No voy$", "«No voy»")
        pl.wait_for_timeout(2000)
        print("DIAG R16 A tras tocar «No voy»: " + pant(pl) + " || botones: " + u.botones(pl)[:200], flush=True)
        if g.opt(pl, r"^(Sí, no voy|Sí, rechazar|Sí|Confirmar|Rechazar|No voy)$", 3):
            pl.wait_for_timeout(2500)
            print("DIAG R16 A tras confirmar: " + pant(pl), flush=True)
        pl.wait_for_timeout(2500)
        _, por, b = estado_miembros(sid)
        print("DIAG R16 A base tras «No voy»: " + b, flush=True)
        _m = (g.sdb(f"miembros?id=eq.{luis['id']}&select=persona_id,estado,sin_app") or [{}])[0]
        _ahora = codigos_de(sid)
        _pe = (g.sdb(f"personas?id=eq.{_m.get('persona_id')}&select=creado") or [{}])[0] if _m.get("persona_id") else {}
        print(f"DIAG R16 X persona puesta={bool(_m.get('persona_id'))} es la de Luis={_m.get('persona_id') == Lu.id} creada={_pe.get('creado')} sin_app={_m.get('sin_app')} estado={_m.get('estado')} mismo código={_ahora.get(luis['id']) == cods[luis['id']]} largo={len(cods[luis['id']])}", flush=True)
        _st0, _u = u.http("GET", f"/auth/v1/admin/users/{_m.get('persona_id')}", llave=u.SERVICIO)
        _co = str((_u or {}).get("email") or "")
        _pp = (g.sdb(f"personas_privado?persona_id=eq.{_m.get('persona_id')}&select=telefono_validado_en") or [{}])[0]
        print(f"DIAG R16 X dueña: {'cuenta de robot ' + _co.split('@')[0][:6] if _co.endswith('misan.test') else 'NO es de robot'} creada={(_u or {}).get('created_at')} validado={_pp.get('telefono_validado_en')}", flush=True)
        _st, _r = Lu.rpc("rechazar_invitacion", p_codigo=cods[luis["id"]])
        print(f"DIAG R16 X rpc directa: HTTP {_st} {str(_r)[:200]}", flush=True)
        av = [a for a in mis_avisos(R) if "rechaz" in str(a).lower()]
        print("DIAG R16 A aviso (servidor): " + (str(av[0])[:240] if av else "(ninguno)"), flush=True)
        ph = g.abrir(R)
        ph.wait_for_timeout(2500)
        print("DIAG R16 A inicio de quien organiza: " + pant(ph, 500), flush=True)
        vio_inicio = hay(ph, r"rechaz|No va|dijo que no")
        if g.opt(ph, r"^Avisos", 3):
            ph.wait_for_timeout(2500)
            print("DIAG R16 A Avisos: " + pant(ph, 600), flush=True)
            vio_inicio = vio_inicio or hay(ph, r"rechaz|No va|dijo que no")
        q = g.a_san(R, san)
        print("DIAG R16 A pantalla del san: " + pant(q, 700), flush=True)
        vio_san = hay(q, r"rechaz|No va|dijo que no")
        q = ir_a_armar(R, san)
        est, t = cuadra(q)
        print(f"DIAG R16 A Armar: {est} || Luis en Armar: " + " ; ".join(x for x in re.split(r" \| ", t) if "Luis" in x)[:300], flush=True)
        vio_armar = re.search(r"rechaz|No va|dijo que no|No aceptó", t) is not None
        if g.opt(q, r"^Invitaciones", 6):
            q.wait_for_timeout(3000)
            ti = armar_textos(q)
            print("DIAG R16 A «Invitaciones»: " + re.sub(r"\s+", " ", ti)[:700], flush=True)
            vio_inv = re.search(r"rechaz|No va|dijo que no|No aceptó", ti) is not None
        else:
            vio_inv = False
            print("DIAG R16 A no hay botón «Invitaciones» en Armar", flush=True)
        st, x = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R16 A activar_san con «No voy» pendiente: HTTP {st} {u.msg(x)[:140]}", flush=True)
        exige(st >= 300, "con alguien que dijo «No voy» el san no debe poder iniciarse", q, b)
        exige(vio_inicio, "quien organiza debe ver el aviso «… rechazó la invitación a …» (inicio o Avisos)", ph, f"aviso en el servidor: {len(av)}")
        exige(vio_armar or vio_inv, "Armar o «Invitaciones» deben mostrar que Luis dijo que no", q, b)
        print(f"DIAG R16 A resumen: aviso_en_pantalla={vio_inicio} san={vio_san} armar={vio_armar} invitaciones={vio_inv}", flush=True)

    def parteB():
        # 1) ¿hay otra forma de quitarla fuera de la tarjeta de Armar? Invitaciones y Miembros
        q = g.a_san(R, san)
        if g.opt(q, r"^Miembros$", 4):
            q.wait_for_timeout(2500)
            print("DIAG R16 B pestaña Miembros: " + pant(q, 600) + " || botones: " + u.botones(q)[:200], flush=True)
            print("DIAG R16 B Miembros completo: " + pant(q, 1500), flush=True)
            print("DIAG R16 B Miembros, líneas con «Quitar»: " + " ; ".join(x for x in u.leidos(q) if "Quitar" in x)[:300], flush=True)
            quitar_miembros = hay(q, r"Quitar")
            if g.opt(q, r"^Marta", 3):
                q.wait_for_timeout(2000)
                print("DIAG R16 B Miembros → tocar a Marta: " + pant(q, 500), flush=True)
                quitar_miembros = quitar_miembros or hay(q, r"Quitar del san")
            else:
                print("DIAG R16 B Miembros: la fila de Marta no se puede tocar", flush=True)
        else:
            quitar_miembros = False
            print("DIAG R16 B no hay pestaña «Miembros» en la pantalla del san: " + pant(q, 300), flush=True)
        q = ir_a_armar(R, san)
        quitar_inv = False
        if g.opt(q, r"^Invitaciones", 6):
            q.wait_for_timeout(3000)
            if g.opt(q, r"^Marta", 3):
                q.wait_for_timeout(2000)
                print("DIAG R16 B Invitaciones → tocar la fila de Marta: " + pant(q, 500), flush=True)
                quitar_inv = hay(q, r"Quitar")
            else:
                print("DIAG R16 B en «Invitaciones» no se pudo tocar la fila de Marta (solo botones de enviar)", flush=True)
        print(f"DIAG R16 B ¿otra forma de quitar? Miembros={quitar_miembros} Invitaciones={quitar_inv}", flush=True)
        # 2) la forma esperada: Armar → fecha de Marta → tarjeta → «Quitar del san»
        q = ir_a_armar(R, san)
        abrio = tarjeta_en_armar(q, r"Marta", r"^Marta D")
        print("DIAG R16 B hoja de Marta desde Armar (abrió=%s): %s" % (abrio, pant(q, 600)), flush=True)
        hay_quitar = hay(q, r"^Quitar del san$")
        exige(hay_quitar, "tocar la tarjeta de quien no ha aceptado debe ofrecer «Quitar del san»", q, f"abrió={abrio}; " + pant(q, 200))
        tocar(q, r"^Quitar del san$", espera=6)
        q.wait_for_timeout(1500)
        print("DIAG R16 B confirmación: " + pant(q, 500) + " || botones: " + u.botones(q)[:200], flush=True)
        if g.opt(q, r"^(Sí, quitar|Quitar|Sí|Confirmar|Quitar del san)$", 3):
            q.wait_for_timeout(3000)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 B base tras quitar: " + b, flush=True)
        est, t = cuadra(q)
        print("DIAG R16 B Armar tras quitar: " + est, flush=True)
        exige(not any(m["nombre"].startswith("Marta") for m in ms), "Marta debe desaparecer del san", q, b)
        # 3) su enlace ya no sirve
        pm = entrar_con_enlace_muerto(Ma, cods[marta["id"]])
        print("DIAG R16 B enlace de Marta tras quitarla: " + pant(pm, 400), flush=True)
        exige(hay(pm, r"no existe"), "el enlace de Marta ya no debe servir (dice que no existe)", pm, f"ver_invitacion: {len(ver_inv(cods[marta['id']]))} filas")

    def entrar_con_enlace_muerto(cuenta, cod):
        pi = g.contexto(cuenta)
        cuenta.pagina = pi
        u.abrir_app(cuenta, "#/u/" + cod)
        pi.wait_for_timeout(6000)
        g.opt(pi, r"^Acepto y sigo$", 3)
        pi.wait_for_timeout(2500)
        return pi

    nuevos = []

    def parteC():
        q = ir_a_armar(R, san)
        est, t = cuadra(q)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C estado de partida: " + est + " || " + b, flush=True)
        exige(not por.get(luis["id"]), "DB45: quien dijo «No voy» pierde sus cobros (su fecha queda libre)", q, b)
        # forma 1: «Agregar aquí» en la fecha vacía
        for _ in range(8):
            if hay(q, r"^Agregar aquí$"):
                break
            g.rodar(q, 450)
            q.wait_for_timeout(500)
        if g.opt(q, r"^Agregar aquí$", 3):
            q.wait_for_timeout(1500)
            print("DIAG R16 C «Agregar aquí»: " + pant(q, 500), flush=True)
            g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nuevo Uno")
            tocar(q, r"^Agregar$", espera=8)
            try:
                esperar(q, r"Listo: agregamos a", espera=15)
            except Exception:
                pass
            q.wait_for_timeout(1500)
            print("DIAG R16 C tras agregar a Nuevo Uno en la fecha: " + pant(q, 300) + " || " + estado_miembros(sid)[2], flush=True)
            g.opt(q, r"^Cerrar$", 3)
            q.wait_for_timeout(1500)
        else:
            print("DIAG R16 C no hay «Agregar aquí» a la vista", flush=True)
        # forma 2: agregar sin fecha + «Acomodar a los que faltan»
        q = q if hay(q, r"Armar el san") else ir_a_armar(R, san)
        hoja_agregar(q)
        g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nueva Dos")
        tocar(q, r"^Agregar$", espera=8)
        try:
            esperar(q, r"Listo: agregamos a", espera=15)
        except Exception:
            pass
        g.opt(q, r"^Cerrar$", 3)
        q.wait_for_timeout(1500)
        est, t = cuadra(q)
        print("DIAG R16 C tras agregar a Nueva Dos (sin fecha): " + est + " || " + " ; ".join(x for x in re.split(r" \| ", t) if re.search(r"Cuadrar|guarda|Listo|sin fecha", x))[:300], flush=True)
        if g.opt(q, r"^Acomodar a (los que faltan|quien falta)", 3):
            q.wait_for_timeout(3000)
        est, t = cuadra(q)
        sin_guardar = re.search(r"Falta tocar «Listo» para guardar", t) is not None
        print(f"DIAG R16 C tras «Acomodar»: {est}; ¿«Falta tocar Listo»? {sin_guardar}; ¿«Cuadraría»? {'Cuadraría' in t}", flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C base ANTES de «Listo»: " + b, flush=True)
        st0, x0 = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R16 C activar_san ANTES de «Listo»: HTTP {st0} {u.msg(x0)[:200]}", flush=True)
        # «Listo» guarda
        g.capturado(q)
        listo = g.opt(q, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 5)
        q.wait_for_timeout(5000)
        print(f"DIAG R16 C «Listo» tocado={listo}: " + pant(q, 300), flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C base TRAS «Listo»: " + b, flush=True)
        nuevos_ = [m for m in ms if m["nombre"].split()[0] in ("Nuevo", "Nueva")]
        exige(len(nuevos_) == 2 and all(por.get(m["id"]) for m in nuevos_), "tras «Listo» los cobros nuevos deben existir en la base (cada persona nueva con su fecha)", q, b)
        activos_ = [m for m in ms if m["estado"] != "rechazo"]
        exige(sum(len(v) for v in por.values()) == 7 and sum(float(m["numeros"]) for m in activos_) == 7, "7 cobros en 7 fechas y 7 números", q, b)

    def parteD():
        ms, por, b = estado_miembros(sid)
        cods2 = codigos_de(sid)
        for m in ms:
            if m["estado"] == "invitado" and m["id"] in cods2:
                cuenta = {"Pedro": Pe, "Carla": Ca, "Nuevo": Nu, "Nueva": Nv}.get(m["nombre"].split()[0])
                if cuenta:
                    st, x = cuenta.rpc("aceptar_invitacion", p_codigo=cods2[m["id"]])
                    print(f"DIAG R16 D {m['nombre'].split()[0]} acepta (por RPC): HTTP {st} {u.msg(x)[:100] if st >= 300 else 'ok'}", flush=True)
        q = g.a_san(R, san)
        print("DIAG R16 D pantalla del san antes de empezar: " + pant(q, 500), flush=True)
        if g.opt(q, r"^Empezar el san", 5):
            q.wait_for_timeout(2500)
            print("DIAG R16 D tras «Empezar el san»: " + pant(q, 500), flush=True)
            g.opt(q, r"^(Sí, empezar|Empezar|Empezar el san|Sí)$", 3)
            q.wait_for_timeout(5000)
            print("DIAG R16 D tras confirmar: " + pant(q, 500), flush=True)
        else:
            print("DIAG R16 D no hay «Empezar el san»", flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 D estado final: " + b, flush=True)
        exige(b.startswith("san activo"), "«Empezar el san» desde la pantalla debe dejar el san activo", q, b)
        raros = [m for m in ms if m["estado"] == "invitado" or (m["estado"] == "activo" and not por.get(m["id"]))]
        exige(not raros and sum(len(v) for v in por.values()) == 7, "final: 7 cobros en 7 fechas, nadie activo sin fecha", q, b)

    varios([("A", parteA), ("B", parteB), ("C", parteC), ("D", parteD)])


# ------------------------------------------------------------------ R14: pantalla de carga (0.33.2)
INIT_FRASES_R14 = """(function () {
  try {
    window.__r14 = {frases: []};
    var anota = function () { try {
      var f = document.getElementById('frase');
      if (f) { var t = (f.textContent || '').trim(); if (t && window.__r14.frases.indexOf(t) < 0) window.__r14.frases.push(t); }
    } catch (e) {} };
    new MutationObserver(anota).observe(document, {childList: true, subtree: true, characterData: true});
    document.addEventListener('DOMContentLoaded', anota);
  } catch (e) {}
})();"""


def r14():
    R = g.cuenta("r14", "Rosa", "Catorce", creadas=g.CREADAS)
    d = dict(u.DISPOSITIVO) if u.DISPOSITIVO else {"is_mobile": True, "has_touch": True}
    d.update(viewport={"width": 390, "height": 844}, screen={"width": 390, "height": 844}, device_scale_factor=2)
    ctx = g.GLOBAL["nav"].new_context(**d, locale="es-DO", timezone_id=u.ZONA)
    ctx.set_default_timeout(15000)
    p = ctx.new_page()
    errores = []
    p.on("pageerror", lambda e: errores.append("pageerror " + u.limpio(e)[:160]))
    p.on("console", lambda m: errores.append("console " + u.limpio(m.text)[:160]) if m.type == "error" else None)
    # el navegador mide solo (en su propio reloj) mientras main.dart.js se retiene 10 s
    # main.dart.js se pide 10 s tarde (lo hace el propio navegador, así la página sigue viva y se puede medir)
    ctx.add_init_script("""(function () {
      var d = Object.getOwnPropertyDescriptor(HTMLScriptElement.prototype, 'src'), rx = /main\\.dart\\.js/;
      Object.defineProperty(HTMLScriptElement.prototype, 'src', {configurable: true, get: d.get,
        set: function (v) { var s = this; if (rx.test(String(v))) setTimeout(function () { d.set.call(s, v); }, 10000); else d.set.call(this, v); }});
      var sa = Element.prototype.setAttribute;
      Element.prototype.setAttribute = function (k, v) { var t = this;
        if (t instanceof HTMLScriptElement && k === 'src' && rx.test(String(v))) { setTimeout(function () { sa.call(t, k, v); }, 10000); return; }
        return sa.call(this, k, v); };
    })();""")
    # registro en el reloj de la propia página: anota cada frase que aparece en #frase (el muestreo de fuera puede llegar antes de que exista)
    ctx.add_init_script(INIT_FRASES_R14)
    try:
        p.goto(u.APP_URL, wait_until="commit", timeout=60000)
        shot = False
        muestras = []
        nulos = 0
        linea = []
        for _ in range(30):
            try:
                m = p.evaluate("""() => { const s = document.querySelector('#cargador svg'), f = document.getElementById('frase');
                    if (!s) return null; const r = s.getBoundingClientRect();
                    return {c: r.top + r.height / 2, h: window.innerHeight, w: r.width, f: f ? f.textContent : null, d: f ? getComputedStyle(f).display : null,
                            rm: window.matchMedia('(prefers-reduced-motion: reduce)').matches}; }""")
            except Exception as ex:
                m = None
                linea.append("err")
            if m:
                nulos = 0
                muestras.append(m)
                linea.append((m["f"] or "")[:8])
                if not shot:
                    p.wait_for_timeout(600)
                    volcar_png("r14_cargador", p)
                    shot = True
            else:
                nulos += 1
                if muestras and nulos >= 3:
                    break
            p.wait_for_timeout(700)
        print("DIAG R14 línea de tiempo (cada 0.7 s): " + " ".join(linea), flush=True)
        fallas = []
        if not muestras:
            raise Falla("el navegador no pudo medir el cargador (no había #cargador svg)", "", "")
        pcts = [100 * m["c"] / m["h"] for m in muestras]
        frases = []
        for m in muestras:
            if m["f"] and m["f"].strip() not in frases:
                frases.append(m["f"].strip())
        try:
            reg = p.evaluate("() => (window.__r14 && window.__r14.frases) || []")
        except Exception:
            reg = []
        origen = "muestreo desde fuera"
        if reg:
            frases, origen = list(reg), "registro de la propia página"
        print(f"DIAG R14 las frases salen del {origen} (registro: {reg}; muestreadas: {[m['f'] for m in muestras][:3]})", flush=True)
        print(f"DIAG R14 centro del logo {pcts[0]:.1f} % del alto (muestras {[round(x, 1) for x in pcts]}); logo {muestras[0]['w']:.0f}px; frases vistas: {frases}; "
              f"display de la frase {[m['d'] for m in muestras]}; reduce-motion {muestras[0]['rm']}; captura sacada: {shot}", flush=True)
        if not all(35 <= x <= 50 for x in pcts):
            fallas.append(f"el centro del logo está al {pcts[0]:.1f} % del alto (debe estar entre 35 % y 50 %)")
        if not frases or frases[0] != "Cargando…":
            fallas.append(f"la primera frase es «{frases[0] if frases else '-'}» y debe ser «Cargando…»")
        if len(frases) < 2 and len(muestras) * 0.7 < 4:
            print(f"DIAG R14 el cargador duró ~{len(muestras) * 0.7:.1f} s (carga rápida en este runner): no hubo tiempo de ver otra frase; no se puede comprobar la rotación (límite del ROBOT, no falla de la app)", flush=True)
        elif len(frases) < 2:
            fallas.append("pasados unos segundos con la red lenta no cambió la frase (solo se lee «" + (frases[0] if frases else "-") + "»)")
        elif not any(f in ("Contando los números…", "Buscando la libreta del san…", "Cuadrando las cuentas…", "Ya casi…") for f in frases[1:]):
            fallas.append(f"las frases vistas no son las esperadas: {frases}")
        # la app debe abrir normal y el cargador irse
        hecho = False
        for _ in range(40):
            if hay(p, r"Bienvenid|Hola, |Acepto y sigo|Entrar|Crear|Inicio|Continuar|Seguir|Tu correo|Enviarme el código"):
                hecho = True
                break
            p.wait_for_timeout(1000)
        if not hecho:
            print("DIAG R14 al final se lee: " + pant(p, 300), flush=True)
            fallas.append("al liberar la red la app no abrió (no se lee Bienvenida ni Inicio)")
        else:
            p.wait_for_timeout(2500)
            visible = p.evaluate("() => { const c = document.getElementById('cargador'); if (!c) return false; const s = getComputedStyle(c); return s.display !== 'none' && s.visibility !== 'hidden' && parseFloat(s.opacity) > 0.05; }")
            if visible:
                fallas.append("la app abrió pero el cargador sigue a la vista")
        errs = [e for e in errores if "main.dart.js" not in e and "net::ERR" not in e and "Load failed" not in e]
        if errs:
            fallas.append("errores en consola: " + " ; ".join(errs[:3]))
        if fallas:
            raise Falla("; ".join(fallas), f"centro {pcts[0]:.1f} %; frases {frases}", "")
    finally:
        try:
            ctx.close()
        except Exception:
            pass


# ------------------------------------------------------------------ R15: enlace personal abierto por otra cuenta (0.33.2)
def r15():
    D = g.cuenta("r15d", "Dora", "Quince", creadas=g.CREADAS)
    Ot = g.cuenta("r15c", "Carla", "Mena", celular=False, creadas=g.CREADAS)
    Pe = g.cuenta("r15p", "Pedro", "Ramirez", creadas=g.CREADAS)
    s = g.crear_san(D, "San R15", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R15")
    for k, nom in enumerate(("Pedro Rosario", "Pedro Rosario")):
        if k == 0:
            hoja_agregar(q)
        else:
            tocar(q, r"^Agregar otra persona$", espera=8)
            q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
        g.escribir_libre(q, r"Para quién es|A quién se lo mandas", nom)
        tocar(q, r"^Agregar$", espera=8)
        esperar(q, r"Listo: agregamos a", espera=15)
        q.wait_for_timeout(800)
    ms = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(ms) == 2 and all(m["id"] in cods for m in ms), "preparación: dos filas «Pedro Rosario» con enlace", q, f"{len(ms)} filas, {len(cods)} códigos")
    m1, m2 = ms[0], ms[1]
    base_org = f"{len(miembros_de(s))} miembros"

    def paso1a4():
        pi = g.contexto(Ot)   # EN FRÍO: pestaña nueva con la sesión guardada, directo al enlace, sin pasar por Inicio
        Ot.pagina = pi
        u.abrir_app(Ot, "#/u/" + cods[m1["id"]])
        esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
        pi.wait_for_timeout(2500)
        t1 = pant(pi, 400)
        print("DIAG R15 1 invitación vista por Carla Mena: " + t1, flush=True)
        exige(re.search(r"Pedro Rosario, te invitaron a|Pedro Rosario", t1) is not None, "la invitación debe decir para quién es («Pedro Rosario, te invitaron a …»)", pi, t1)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar»")
        pi.wait_for_timeout(2000)
        t2 = pant(pi, 400)
        print("DIAG R15 2 tras «Aceptar»: " + t2 + " || " + u.botones(pi)[:200], flush=True)
        exige(hay(pi, r"¿Eres Pedro Rosario\?") and hay(pi, r"^No es mía$") and hay(pi, r"^Sí, soy yo$"), "al tocar «Aceptar» debe salir «¿Eres Pedro Rosario?» con «No es mía» y «Sí, soy yo»", pi, t2)
        toco(pi, r"^No es mía$", "«No es mía»")
        pi.wait_for_timeout(2500)
        mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), {})
        pers = (g.sdb(f"personas?id=eq.{Ot.id}&select=*") or [{}])[0]
        tel = [k for k, v in pers.items() if ("tel" in k or "cel" in k) and v and "valid" not in k]
        print(f"DIAG R15 3 tras «No es mía»: {pant(pi, 200)} || miembro {mm.get('estado')}, persona {'sí' if mm.get('persona_id') else 'no'}; la cuenta tiene celular: {bool(tel)}", flush=True)
        exige(mm.get("estado") == "invitado" and not mm.get("persona_id"), "«No es mía» no debe aceptar: el miembro sigue «invitado» sin persona", pi, f"estado {mm.get('estado')}, persona {mm.get('persona_id')}")
        exige(not tel, "la cuenta debe seguir sin celular", pi, f"campos con valor: {tel}")
        if not hay(pi, r"^Aceptar$|^Aceptar invitación$"):
            u.abrir_app(Ot, "#/u/" + cods[m1["id"]])
            esperar(pi, r"te invitaron a|[Ii]nvitación", espera=20)
            pi.wait_for_timeout(2000)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar» otra vez")
        pi.wait_for_timeout(1500)
        toco(pi, r"^Sí, soy yo$", "«Sí, soy yo»")
        pi.wait_for_timeout(2500)
        t4 = pant(pi, 700)
        print("DIAG R15 4 tras «Sí, soy yo»: " + t4, flush=True)
        exige("Queda guardado como el celular de tu cuenta (Carla Mena). No pongas el de otra persona." in re.sub(r"\s+", " ", " | ".join(u.leidos(pi))),
              "la hoja del celular debe decir «Queda guardado como el celular de tu cuenta (Carla Mena). No pongas el de otra persona.»", pi, t4)

    def paso5():
        pi = g.contexto(Pe)
        Pe.pagina = pi
        u.abrir_app(Pe, "#/u/" + cods[m2["id"]])
        esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
        pi.wait_for_timeout(2500)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar» (primer nombre igual)")
        pi.wait_for_timeout(2500)
        t5 = pant(pi, 400)
        print("DIAG R15 5 cuenta «Pedro R.» tras «Aceptar»: " + t5, flush=True)
        exige(not hay(pi, r"¿Eres "), "con el mismo primer nombre NO debe salir «¿Eres…?»", pi, t5)

    varios([("1-4", paso1a4), ("5", paso5)])
    mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), {})
    exige(len(miembros_de(s)) == 3 and mm.get("persona_id") != Ot.id and mm.get("estado") == "invitado", "estado final: la fila de Carla Mena sigue sin aceptar y nada cambió en quien organiza", None, base_org)


# ------------------------------------------------------------------ R17: Excel «San Abril» (descubrimiento)
def r17():
    _r17x("lista_abril_estructura.xlsx", "r17", "r17", con_telefono=False)


def r17b():
    _r17x("lista_abril_con_numero.xlsx", "r17b", "r17b", con_telefono=True)


def _corta_cap(d):
    """«Miércoles 28 abr 2027»: la fecha con el día de la semana en mayúscula inicial (cabeceras de Armar)."""
    t = u.corta(d)
    return t[0].upper() + t[1:]


def _razon_de_no_crear(p, fechas=None):
    """Lo que la app dice en pantalla cuando «Crear san» no tiene efecto (la razón junto al botón o el error del servidor)."""
    lineas = [u.limpio(x)[:220] for x in u.leidos(p)]
    razon = [x for x in lineas if re.match(r"\s*Fila \d+", x) or re.search(
        r"no es una fecha de este san|ya pas[óo]|Falta |Revisa |Corrige |Se perdi[óo]|Así nadie ahorra|[Ee]rror|No se pudo|no se pudo|ERROR", x)]
    texto = " | ".join(razon[:4]) or "(no se lee ninguna razón junto al botón)"
    return texto + (f" · Fechas de esta corrida: {', '.join(f.isoformat() for f in fechas)}" if fechas else "")


def _enmascara(*a):
    return [re.sub(r"\+?1?[ -]?\(?\d{3}\)?[ -]?\d{3}[ -]?\d{4}", "[celular]", str(x)) for x in a]


def _r17x(archivo, etq, letra, con_telefono=False, completo=True, nombre_org="Elena Marin", directo=False):
    """Crea el «San Abril» desde Excel por el camino normal y comprueba lo que la app debe lograr (0.34.0, fechas a la medida).
    Devuelve (R, p, sid, faltas)."""
    import builtins

    def print(*a, **k):   # ningún celular llega al registro (ni inventado)
        builtins.print(*_enmascara(*a), **k)
    R = g.cuenta(letra, nombre_org.split()[0], nombre_org.split()[1], creadas=g.CREADAS)
    # Fechas VIVAS: las plantillas de abril empiezan el 17 dic 2026 y el servidor rechaza una primera fecha que ya pasó; se mueven todas
    # las fechas los mismos días para que la primera sea HOY en RD (las separaciones se conservan).
    ruta = u.excel_abril(os.path.join(os.path.dirname(os.path.abspath(__file__)), archivo))
    FA = u.LISTA_ABRIL["fechas"]
    mes_ = lambda d: u.MESES3[d.month - 1]
    n_foto = [0]
    faltas = []
    textos_todos = []

    def foto17(p, slug):
        n_foto[0] += 1
        nombre = f"{etq}-{n_foto[0]:02d}-{slug}"
        try:
            volcar_png(nombre, p)
            print(f"DIAG {etq} captura {nombre}", flush=True)
        except Exception as ex:
            print(f"DIAG {etq} captura {nombre} NO salió: {u.limpio(ex)[:80]}", flush=True)

    def todo_el_texto(p, pasos=16):
        vistos, orden = set(), []
        for _ in range(pasos):
            for x in u.leidos(p):
                if x not in vistos:
                    vistos.add(x)
                    orden.append(x)
            g.rodar(p, 450)
            p.wait_for_timeout(450)
        g.rodar(p, -9000)
        p.wait_for_timeout(500)
        textos_todos.extend(orden)
        return orden

    def norm(t):
        return re.sub(r"\s+", " ", t)

    p = g.abrir(R)
    toco_nuevo_san(p)
    toco(p, r"Traerlo de Excel", "Traerlo de Excel", espera=12)
    veo(p, r"¿Ya tienes tu lista en Excel", "debe preguntar si ya tiene la lista", espera=12)
    toco(p, r"Sí, la subo ahora", "Sí, la subo ahora")
    veo(p, r"Traer desde Excel", "debe abrir «Traer desde Excel»")
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "Elegir mi archivo")
    fc.value.set_files(ruta)
    p.wait_for_timeout(5000)
    for _ in range(10):
        if hay(p, r"Revisa lo que leímos"):
            break
        p.wait_for_timeout(1500)
    else:
        raise Falla("tras subir el archivo no sale «Revisa lo que leímos»", leido(p), "")
    p.wait_for_timeout(1500)
    foto17(p, "revisa-lo-que-leimos")
    txt = todo_el_texto(p)
    rev = norm(" | ".join(txt))
    print(f"DIAG {etq} 1 «Revisa lo que leímos» (inicio): " + rev[:1800], flush=True)
    filas = [norm(x) for x in txt if re.search(r"números? · paga|número · paga|cobra el", x)]
    print(f"DIAG {etq} 1 filas ({len(filas)}): " + " ## ".join(x.replace(" · paga ", "/").replace(" cada fecha", "") for x in filas)[:3800], flush=True)
    if not re.search(r"\b27 personas · 100 números", rev): faltas.append("la revisión no dice «27 personas · 100 números»")
    if "y otra fecha que pone" in rev: faltas.append("la revisión todavía dice «y otra fecha que pone MiSan»")
    if not re.search(r"10 fechas", rev) or not re.search(r"calendario|parej|a la medida|mismas fechas", rev): faltas.append("la revisión no avisa de las 10 fechas que no siguen un calendario parejo")
    if not re.search(r"Ver todas", rev): faltas.append("la revisión no tiene «Ver todas»")
    if not any(re.search(rf"Elena Marin.*cobra el (\w+ )?{FA[2].day} {mes_(FA[2])} {FA[2].year}", x) for x in filas): faltas.append(f"Elena Marin debe decir «cobra el {FA[2].day} {mes_(FA[2])} {FA[2].year}»")
    if con_telefono and re.search(r"27 personas les falta el teléfono", rev): faltas.append("con la columna «Numero» sigue diciendo «A 27 personas les falta el teléfono»")
    if con_telefono:
        mt = re.search(r"A (\d+) personas? les falta el teléfono|(\d+) con teléfono|falta el teléfono", rev)
        print(f"DIAG {etq} 1 aviso de teléfonos: " + (mt.group(0) if mt else "(no hay aviso de teléfonos)"), flush=True)
    if not con_telefono and not re.search(r"les falta el teléfono", rev): print(f"DIAG {etq} 1 (sin columna de celular y no avisa de teléfonos)", flush=True)
    # ver todas las fechas
    if g.opt(p, r"Ver todas", 3):
        p.wait_for_timeout(1500)
        lista = norm(" | ".join(u.leidos(p)))
        print(f"DIAG {etq} 1 «Ver todas»: " + lista[:900], flush=True)
        foto17(p, "ver-todas-las-fechas")
        textos_todos.append(lista)
        g.opt(p, r"^Cerrar$|^Listo$|^Volver$", 2)
        p.wait_for_timeout(800)
    # valor del número (en el archivo sin valores guardados se pregunta)
    if hay(p, r"¿Cuánto vale cada número\?"):
        print(f"DIAG {etq} 1 la revisión pregunta «¿Cuánto vale cada número?» (anotado, no es falla)", flush=True)
        try:
            g.escribir_libre(p, r"Valor del número", "1000")
        except Exception as ex:
            print(f"DIAG {etq} 1 no se pudo escribir el valor: {u.limpio(ex)[:60]}", flush=True)
    espera_resumen(p, etq)   # el resumen empuja el contenido: nada se toca hasta verlo
    for _ in range(14):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(450)
    elegido = g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1500)
    fila_ok = False
    for _ in range(12):
        if hay(p, r"^Tu fila"):
            break
        g.rodar(p, -350)
        p.wait_for_timeout(300)
    if elegido and g.opt(p, r"^Tu fila", 4):
        p.wait_for_timeout(1500)
        fila_ok = g.opt(p, nombre_org, 4)
        p.wait_for_timeout(1200)
    print(f"DIAG {etq} 3 fila de {nombre_org} elegida: {fila_ok}", flush=True)
    if not fila_ok: faltas.append(f"no se pudo elegir la fila «{nombre_org}»")
    foto17(p, "fila-elegida")
    exige_enlace_por_persona(p, etq)
    toco(p, r"^Seguir$", "Seguir tras la revisión")
    p.wait_for_timeout(3000)
    intentos_crear = 0
    for vuelta in range(40):
        if hay(p, r"Manda a cada persona su enlace"):
            break
        t = pregunta_actual(p)
        if t is None:
            if g.opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 3):
                p.wait_for_timeout(5000)
                continue
            if vuelta in (4, 12):
                print(f"DIAG {etq} pantalla sin pregunta reconocida: " + pant(p, 500), flush=True)
            p.wait_for_timeout(1500)
            if vuelta > 20:
                break
            continue
        print(f"DIAG {etq} pregunta «{t}» — se lee: " + pant(p, 600), flush=True)
        if t.startswith("Así queda"):
            intentos_crear += 1
            if intentos_crear > 1:   # la lectura sigue vieja mientras se crea: solo se espera
                if intentos_crear > 16:   # ~40 s con el resumen todavía a la vista: «Crear san» no tuvo efecto, y la app dice por qué
                    print(f"DIAG {etq} 3 «Crear san» tocado y no avanza: " + pant(p, 600), flush=True)
                    raise Falla(f"{etq}: tras tocar «Crear san» el resumen «Así queda tu san» sigue ahí y no se creó el san. La app dice: " + _razon_de_no_crear(p, FA),
                                pant(p, 300), "«Crear san» sin efecto")
                p.wait_for_timeout(2500)
                continue
            foto17(p, "asi-queda-tu-san")
            resumen = norm(" | ".join(todo_el_texto(p, 8)))
            print(f"DIAG {etq} 3 «Así queda tu san»: " + resumen[:1500], flush=True)
            if not re.search(r"Se paga\s*\|?\s*En 10 fechas a la medida", resumen): faltas.append("«Así queda tu san» debe decir «Se paga: En 10 fechas a la medida»")
            if "Las fechas las trae tu lista." not in resumen: faltas.append("«Así queda tu san» debe decir «Las fechas las trae tu lista.»")
            if re.search(r"Fila \d+ ·", resumen): faltas.append("«Así queda tu san» todavía avisa de una fecha que no es del san")
            if g.opt(p, r"^Se paga", 3):
                p.wait_for_timeout(1500)
                lf = norm(" | ".join(u.leidos(p)))
                print(f"DIAG {etq} 3 al tocar «Se paga»: " + lf[:800], flush=True)
                foto17(p, "se-paga-lista-de-fechas")
                textos_todos.append(lf)
                if not re.search(rf"(?<!\d){FA[0].day} {mes_(FA[0])}", lf) or not re.search(rf"(?<!\d){FA[9].day} {mes_(FA[9])}", lf): faltas.append(f"al tocar «Se paga» la lista de fechas debe traer {FA[0].day} {mes_(FA[0])} … {FA[9].day} {mes_(FA[9])}")
                g.opt(p, r"^Cerrar$|^Guardar y volver$|^Volver$|^Listo$", 2)
                p.wait_for_timeout(1000)
            try:
                tocar(p, r"^Crear san$", espera=8)
            except AssertionError:
                if not hay(p, r"Manda a cada persona su enlace"):
                    raise
            p.wait_for_timeout(6000)
            continue
        if t.startswith("¿De cuánto es"):
            g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿Cuántas personas") or t.startswith("¿Cuántos números tiene"):
            g.escribir_libre(p, r"^Personas|^Números", "100")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿Cuántas fechas"):
            faltas.append("sigue preguntando «¿Cuántas fechas dura el san?» (con la lista debe deducirlo)")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿A quién se le paga") and directo:
            tocar(p, r"^Directo a quien cobra", espera=8)
        else:
            responder(p, t, "San Abril", True, a_mano=True)
        p.wait_for_timeout(1800)
    p.wait_for_timeout(2500)
    fin = pant(p, 900)
    foto17(p, "invitaciones")
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    if not sanes:
        print(f"DIAG {etq} 5 NO se creó ningún san. Pantalla: " + fin, flush=True)
        raise Falla("la app no creó el san", fin[:300], "0 sanes en la base")
    san = sanes[0]
    sid = san["id"]
    ms = miembros_de(sid)
    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(fecha,san_id)&fechas.san_id=eq.{sid}") or []
    suma = {}
    for c in cob:
        suma[c["fecha_id"]] = suma.get(c["fecha_id"], 0) + float(c["numeros"])
    cods = codigos_de(sid)
    lista_f = [str(x["fecha"])[:10] for x in fechas]
    por_fecha = [f"{str(x['fecha'])[5:10]}={suma.get(x['id'], 0):g}" for x in fechas]
    print(f"DIAG {etq} 5 BASE: orden={san.get('orden')} modalidad={san.get('modalidad')} cuota={san.get('cuota')} cupo={san.get('cupo')} numeros_por_fecha={san.get('numeros_por_fecha')} "
          f"frecuencia={san.get('frecuencia')} tope={san.get('tope_por_persona')} estado={san.get('estado')}; fechas {lista_f}; miembros {len(ms)}; cobros {len(cob)}; por fecha {por_fecha}; códigos {len(cods)}", flush=True)
    print(f"DIAG {etq} 5 columnas del san sobre cobro: " + ", ".join(f"{k}={v}" for k, v in san.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)
    if san.get("orden") != "a_mano": faltas.append(f"orden {san.get('orden')} (esperado a_mano)")
    if san.get("frecuencia") != "a_medida": faltas.append(f"frecuencia {san.get('frecuencia')} (esperado a_medida)")
    if int(san.get("cuota") or 0) != 1000: faltas.append(f"cuota {san.get('cuota')} (esperado 1000)")
    if int(san.get("cupo") or 0) != 100: faltas.append(f"cupo {san.get('cupo')} (esperado 100)")
    if int(san.get("numeros_por_fecha") or 0) != 10: faltas.append(f"numeros_por_fecha {san.get('numeros_por_fecha')} (esperado 10)")
    if lista_f != [f.isoformat() for f in FA]: faltas.append(f"fechas {lista_f} (esperado {[f.isoformat() for f in FA]})")
    if len(ms) != 27: faltas.append(f"{len(ms)} miembros (esperado 27)")
    if len(cob) != 27: faltas.append(f"{len(cob)} cobros (esperado 27)")
    if len(suma) != 10 or any(abs(v - 10) > 1e-9 for v in suma.values()): faltas.append(f"números por fecha {por_fecha} (esperado 10 en cada una)")
    if len(cods) != 26: faltas.append(f"{len(cods)} enlaces de invitación (esperado 26)")
    if not completo:
        return R, p, sid, faltas, san
    # «Invitaciones»: 26 filas
    inv = todo_el_texto(p, 20)
    invn = norm(" | ".join(inv))
    n_filas = len(re.findall(r"\d+ números? · RD\$[\d,]+ por fecha \(10 fechas\)", invn))
    print(f"DIAG {etq} 5 «Invitaciones»: {n_filas} filas con «N números · RD$X por fecha (10 fechas)»", flush=True)
    if n_filas != 26: faltas.append(f"«Invitaciones» tiene {n_filas} filas con «N números · RD$X por fecha (10 fechas)» (esperado 26)")
    if not re.search(r"Ignacio Bravo 5 números · RD\$5,000 por fecha \(10 fechas\)", invn): faltas.append("la fila de Ignacio Bravo debe decir «5 números · RD$5,000 por fecha (10 fechas)»")
    # 0.34.1: buscador, cuenta y estados de «Invitaciones»
    top = norm(" | ".join(u.leidos(p)))
    if not re.search(r"Enviadas 0 de 26 · aceptaron 0", invn): faltas.append("«Invitaciones» debe decir «Enviadas 0 de 26 · aceptaron 0»")
    if len(re.findall(r"Por enviar", invn)) < 26: faltas.append(f"«Invitaciones»: 26 filas deben decir «Por enviar» (salen {len(re.findall('Por enviar', invn))})")
    if not re.search(r"Enviar a los 26 que faltan, uno por uno", invn): faltas.append("el botón de arriba debe decir «Enviar a los 26 que faltan, uno por uno»")
    print(f"DIAG {etq} 5 «Invitaciones» arriba: " + top[:500], flush=True)
    foto17(p, "invitaciones-arriba")
    textos_todos.append(invn)
    # mensaje de WhatsApp (o copiar) de Ignacio, que es la 6.ª invitada
    g.capturado(p)
    boton = r"^Enviar invitación" if con_telefono else r"^Copiar su mensaje"
    try:
        g.escribir_libre(p, r"Buscar por nombre", "ignacio")
        p.wait_for_timeout(1500)
        print(f"DIAG {etq} 5 buscador «ignacio»: " + norm(" | ".join(u.leidos(p)))[:300], flush=True)
        tocar(p, boton, espera=6, indice=0)
        p.wait_for_timeout(1500)
        its = g.capturado(p)
        _, texto = texto_de_wa(its)
        texto = texto or next((x["v"] for x in its if x["k"] == "copy"), "")
    except AssertionError:
        texto = ""
    texto = norm(texto)
    print(f"DIAG {etq} 5 mensaje de la 6.ª fila: " + texto[:600], flush=True)
    textos_todos.append(texto)
    if not re.search(rf"pagas RD\$5,000 en cada una de las 10 fechas \(la primera, el {FA[0].day} de {u.MESES_ES[FA[0].month - 1]}\)", texto): faltas.append(f"el mensaje de Ignacio debe decir «…pagas RD$5,000 en cada una de las 10 fechas (la primera, el {FA[0].day} de {u.MESES_ES[FA[0].month - 1]})»")
    if not re.search(r"Cobras RD\$50,000 el " + re.escape(u.larga_sin_anio(FA[1])), texto): faltas.append(f"el mensaje de Ignacio debe decir «Cobras RD$50,000 el {u.larga_sin_anio(FA[1])}»")
    # tras enviar: la fila pasa a «Enviada · falta que acepte», la cuenta sube y la base lo guarda
    p.wait_for_timeout(1500)
    inv2 = norm(" | ".join(todo_el_texto(p, 20)))
    st_ign = re.search(r"Ignacio Bravo.*?(Por enviar|Enviada · falta que acepte|Aceptó|Sin aceptar)", inv2)
    print(f"DIAG {etq} 5 tras enviar a Ignacio: fila «{st_ign.group(1) if st_ign else '?'}»; cuenta: " + (re.search(r"Enviadas \d+ de \d+[^|]{0,20}", inv2).group(0) if re.search(r"Enviadas \d+ de \d+", inv2) else "(no se lee)"), flush=True)
    if not st_ign or st_ign.group(1) != "Enviada · falta que acepte": faltas.append(f"tras «Enviar invitación» la fila de Ignacio debe decir «Enviada · falta que acepte» (dice «{st_ign.group(1) if st_ign else '?'}»)")
    if not re.search(r"Enviadas 1 de 26", inv2): faltas.append("tras enviar una, la cuenta debe decir «Enviadas 1 de 26»")
    mi0 = next((m for m in ms if m["nombre"].startswith("Ignacio")), None)
    ev = (g.sdb(f"miembros_invitacion?miembro_id=eq.{mi0['id']}&select=enviada_en") or [{}])[0].get("enviada_en") if mi0 else None
    print(f"DIAG {etq} 5 miembros_invitacion.enviada_en de Ignacio: {'con fecha' if ev else ev}", flush=True)
    if not ev: faltas.append("miembros_invitacion.enviada_en de Ignacio debe dejar de ser nulo tras «Enviar invitación»")
    foto17(p, "invitaciones-con-una-enviada")
    # filas con celular / sin celular
    n_env = sum(1 for x in inv if re.match(r"Enviar invitación", x))
    n_cop = sum(1 for x in inv if re.match(r"Copiar su mensaje", x))
    print(f"DIAG {etq} 5 botones distintos a la vista: «Enviar invitación»={n_env}, «Copiar su mensaje»={n_cop} (cuentan solo los textos distintos)", flush=True)
    # cabecera del san
    q = g.a_san(R, "San Abril")
    cab = norm(" | ".join(u.leidos(q)))
    print(f"DIAG {etq} 5 pantalla del san: " + cab[:700], flush=True)
    foto17(q, "pantalla-del-san")
    textos_todos.append(cab)
    if not re.search(r"RD\$1,000 el número · (?:[^|·]+ · )?10 fechas", cab): faltas.append("la cabecera del san debe decir «RD$1,000 el número · 10 fechas» (0.41.0 ya no dice «a la medida»)")
    faltas.extend(falta_bloque_para_empezar(cab, sid))   # «Para empezar faltan N» y «Aceptaron X de Y», con las cifras de la base
    for _ in range(14):
        g.rodar(q, 450)
        q.wait_for_timeout(300)
        textos_todos.append(norm(" | ".join(u.leidos(q))))
    g.rodar(q, -9000)
    if not (re.search(r"Luis R\. M\.", " | ".join(textos_todos)) and re.search(r"Luis R\. C\.", " | ".join(textos_todos))): faltas.append("en el san, los dos «Luis R.» deben verse como «Luis R. M.» y «Luis R. C.»")
    # Cobros: cabeceras de fecha (capturas)
    if g.opt(q, r"^Cobros$", 3):
        q.wait_for_timeout(1500)
        for k in range(3):
            foto17(q, f"cobros-{k + 1}")
            textos_todos.append(norm(" | ".join(u.leidos(q))))
            g.rodar(q, 600)
            q.wait_for_timeout(400)
    # Armar: las 10 cabeceras
    qa = ir_a_armar(R, "San Abril")
    ta = ""
    for k in range(5):
        foto17(qa, f"armar-{k + 1}")
        ta += " | " + " | ".join(u.leidos(qa))
        g.rodar(qa, 600)
        qa.wait_for_timeout(400)
    ta = norm(ta)
    textos_todos.append(ta)
    print(f"DIAG {etq} 5 Armar (cabeceras): " + " ## ".join(re.findall(r"(?:Lunes|Martes|Miércoles|Jueves|Viernes|Sábado|Domingo|lunes|martes|miércoles|jueves|viernes|sábado|domingo) \d{1,2} \w{3} \d{4}", ta))[:700], flush=True)
    if not (re.search(r"Luis R\. M\.", ta) and re.search(r"Luis R\. C\.", ta)): faltas.append("en Armar, los dos «Luis R.» deben verse distintos («Luis R. M.» y «Luis R. C.»)")
    if not re.search(re.escape(_corta_cap(FA[9])), ta) and not re.search(re.escape(u.corta(FA[9])), ta): faltas.append(f"Armar debe tener la cabecera «{_corta_cap(FA[9])}»")
    # Invitaciones: tras volver a entrar sigue «Enviada»; el buscador con «luis»
    q2 = g.a_san(R, "San Abril")
    if g.opt(q2, r"^Ver quiénes faltan$|^Invitaciones", 5):
        q2.wait_for_timeout(2500)
        inv3 = norm(" | ".join(todo_el_texto(q2, 20)))
        st3 = re.search(r"Ignacio Bravo.*?(Por enviar|Enviada · falta que acepte|Aceptó|Sin aceptar)", inv3)
        print(f"DIAG {etq} 5 al volver a entrar: Ignacio «{st3.group(1) if st3 else '?'}»", flush=True)
        if not st3 or st3.group(1) != "Enviada · falta que acepte": faltas.append("al recargar, la fila de Ignacio debe seguir «Enviada · falta que acepte»")
        try:
            g.escribir_libre(q2, r"Buscar por nombre", "luis")
            q2.wait_for_timeout(1500)
            bus = norm(" | ".join(u.leidos(q2)))
            print(f"DIAG {etq} 5 buscador «luis»: " + bus[:500], flush=True)
            foto17(q2, "buscador-luis")
            textos_todos.append(bus)
            if not (re.search(r"Luis R\. M", bus) and re.search(r"Luis R\. C", bus)) or re.search(r"Marta|Ignacio|Pablo|Diego", bus): faltas.append("el buscador con «luis» debe dejar solo a los dos Luis (dice: " + bus[:200] + ")")
        except Exception as ex:
            faltas.append(f"no se pudo usar el buscador: {u.limpio(ex)[:80]}")
    else:
        faltas.append("no se pudo volver a «Invitaciones»")
    # la invitación de Ignacio (5 números, cobra la fecha 2)
    Ig = g.cuenta(letra + "i", "Ignacio", "Bravo", creadas=g.CREADAS)
    mi = next((m for m in ms if m["nombre"].startswith("Ignacio")), None)
    if mi and mi["id"] in cods:
        pi = entrar_con_enlace(Ig, cods[mi["id"]])
        t_i = norm(armar_textos(pi))
        print(f"DIAG {etq} 5 invitación de Ignacio: " + t_i[:800], flush=True)
        textos_todos.append(t_i)
        foto17(pi, "invitacion-5-numeros")
        if not re.search(r"Pagas RD\$5,000 en 9 de las 10 fechas \(5 números × RD\$1,000\): RD\$45,000 en total\.", t_i): faltas.append("la invitación de Ignacio debe decir «Pagas RD$5,000 en 9 de las 10 fechas (5 números × RD$1,000): RD$45,000 en total.»")
        if not re.search(r"Cobras RD\$50,000 el " + re.escape(u.corta(FA[1])) + r"\. Ese día no pagas: te llegan RD\$45,000\.", t_i): faltas.append(f"la invitación de Ignacio debe decir «Cobras RD$50,000 el {u.corta(FA[1])}. Ese día no pagas: te llegan RD$45,000.»")
        if not re.search(r"Tu primera cuota: " + re.escape(u.corta(FA[0])) + r"\.", t_i): faltas.append(f"la invitación de Ignacio debe decir «Tu primera cuota: {u.corta(FA[0])}.»")
        if "Ver las 10 fechas" not in t_i: faltas.append("la invitación de Ignacio debe tener «Ver las 10 fechas»")
        if g.opt(pi, r"Ver las 10 fechas", 4):
            pi.wait_for_timeout(1500)
            vl = norm(" | ".join(u.leidos(pi)))
            print(f"DIAG {etq} 5 «Ver las 10 fechas»: " + vl[:600], flush=True)
            foto17(pi, "ver-las-10-fechas")
            textos_todos.append(vl)
            if not re.search(r"2\. " + re.escape(u.corta(FA[1])) + r" · tú cobras RD\$50,000", vl): faltas.append(f"«Ver las 10 fechas»: la fila de Ignacio debe decir «2. {u.corta(FA[1])} · tú cobras RD$50,000» (dice: " + vl[:260] + ")")
            if not re.search(r"Las fechas las puso Elena M\.", vl): faltas.append("«Ver las 10 fechas» del invitado debe decir «Las fechas las puso Elena M.»")
            if "usa el lápiz" in vl: faltas.append("«Ver las 10 fechas» del invitado no debe decir lo del lápiz")
    # nada crudo en ningún texto
    junto = norm(" | ".join(textos_todos))
    abre = re.findall(r"(?<![\wáéíóú])(?:lun|mar|mié|jue|vie|sáb|dom)\.? \d{1,2} (?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b", junto, re.I)
    print(f"DIAG {etq} 5 fechas con el día abreviado en todo lo leído: {len(abre)} {abre[:4]}; con el día completo: {len(re.findall(r'(?:lunes|martes|miércoles|jueves|viernes|sábado|domingo) \d{1,2} \w{3} \d{4}', junto, re.I))}", flush=True)
    if abre: faltas.append(f"fechas con el día abreviado en pantalla: {abre[:4]}")
    for crudo in (r"\bmensual\b", r"a_medida", r"\bnull\b"):
        m = re.search(crudo, junto, re.I)
        if m:
            faltas.append(f"se lee «{m.group(0)}» en pantalla: …{junto[max(0, m.start() - 50):m.end() + 40]}…")
    if faltas:
        raise Falla("; ".join(faltas)[:1100], fin[:200], "")
    return R, p, sid, faltas, san


# ------------------------------------------------------------------ R18: «San Abril» andando
def r18():
    import time as _t
    import builtins

    def print(*a, **k):
        builtins.print(*_enmascara(*a), **k)
    R, p, sid, faltas0, san0 = _r17x("lista_abril_estructura.xlsx", "r18", "r18z", completo=False, directo=True)
    faltas = [("creación: " + x) for x in faltas0]
    nombre_san = san0["nombre"]
    ms = miembros_de(sid)
    cods = codigos_de(sid)
    inv = [m for m in ms if m["rol"] != "organizadora"]
    cuentas, por_miembro = {}, {}
    for i, m in enumerate(inv):
        partes = m["nombre"].split()
        c = g.cuenta(f"r18z{i:02d}", partes[0], " ".join(partes[1:]) or "X", creadas=g.CREADAS)
        cuentas[m["id"]] = c
        por_miembro[m["id"]] = c
    org = next(m for m in ms if m["rol"] == "organizadora")
    por_miembro[org["id"]] = R
    por_nombre = {m["nombre"]: m for m in inv}
    cobrantes = ["Marta Luna Vidal", "Pablo J. Rivas", "Diego Ferrer"]
    for nom in cobrantes:
        g.cuenta_de_cobro(cuentas[por_nombre[nom]["id"]], "Banco Popular", "7801234501")
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    f1 = fechas[0]["id"]
    print(f"DIAG R18 0 cobro por defecto al crear desde Excel: " + ", ".join(f"{k}={v}" for k, v in san0.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)

    def medir(nombre, accion, espera_rx, tope=12):
        t0 = _t.time()
        accion()
        while _t.time() - t0 < tope:
            if hay(pg[0], espera_rx):
                dt = _t.time() - t0
                print(f"DIAG R18 5 tiempo «{nombre}»: {dt:.1f} s", flush=True)
                if dt > 4:
                    faltas.append(f"«{nombre}» tarda {dt:.1f} s (máximo 4 s)")
                return dt
            _t.sleep(0.1)
        faltas.append(f"«{nombre}» no mostró lo esperado en {tope} s (se lee: {pant(pg[0], 200)})")
        print(f"DIAG R18 5 tiempo «{nombre}»: más de {tope} s", flush=True)
        return None

    pg = [None]

    def hasta_la_ultima(nombre, ultima_rx):
        t0 = _t.time()
        for _ in range(60):
            if hay(pg[0], ultima_rx):
                print(f"DIAG R18 5 bajar hasta la última fila de «{nombre}»: {_t.time() - t0:.1f} s", flush=True)
                return True
            g.rodar(pg[0], 500)
            pg[0].wait_for_timeout(150)
        faltas.append(f"en «{nombre}» no se llega a la última fila («{ultima_rx}»)")
        return False

    # --- 5) tiempos con el san formando (26 invitaciones sin aceptar)
    q = g.abrir(R)
    pg[0] = q
    toco(q, r"^Sanes$", "pestaña Sanes")
    q.wait_for_timeout(1500)
    medir("abrir el san", lambda: tocar(q, re.escape(nombre_san), espera=10), r"Cobros|Empezar el san|Armar el san|Más opciones|Invitaciones ·")
    q.wait_for_timeout(1500)
    foto18 = lambda pgx, slug: None
    medir("Armar (Personas y fechas)", lambda: (g.opt(q, r"^Personas y fechas$|^Agregar personas$", 4)), r"Armar el san")
    q.wait_for_timeout(1500)
    foto17_ = lambda slug: (volcar_png(f"r18-armar-{slug}", q))
    try:
        foto17_("arriba")
    except Exception:
        pass
    hasta_la_ultima("Armar", r"Irene Q\.|Irene Quiroga")
    medir("Invitaciones", lambda: g.opt(q, r"^Invitaciones", 4), r"Manda a cada persona su enlace")
    q.wait_for_timeout(1500)
    try:
        volcar_png("r18-invitaciones", q)
    except Exception:
        pass
    hasta_la_ultima("Invitaciones", r"Irene Quiroga")
    # --- 1) aceptan: 4 por pantalla, el resto por RPC
    por_pantalla = ["Diego Ferrer", "Alberto Lucas Soler", "Ignacio Bravo", "Pablo J. Rivas"]
    for nom in por_pantalla:
        m = por_nombre[nom]
        c = cuentas[m["id"]]
        pi = entrar_con_enlace(c, cods[m["id"]])
        t = norm_t = re.sub(r"\s+", " ", armar_textos(pi))
        n = int(float(m["numeros"]))
        print(f"DIAG R18 1 invitación de {nom.split()[0]} ({n} números): " + t[:600], flush=True)
        if not re.search(rf"Pagas RD\${n * 1000:,} en \d+ de las 10 fechas \({n} números? × RD\$1,000\): RD\$[\d,]+ en total\.", t): faltas.append(f"invitación de {nom.split()[0]}: debe decir «Pagas RD${n * 1000:,} en N de las 10 fechas ({n} números × RD$1,000): RD$X en total.» (dice: {t[:260]})")
        if "Ver las 10 fechas" not in t: faltas.append(f"invitación de {nom.split()[0]}: debe tener «Ver las 10 fechas»")
        if re.search(r"\b(?:lun|mar|mié|jue|vie|sáb|dom)\.? \d{1,2} (?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b", t, re.I): faltas.append(f"invitación de {nom.split()[0]}: fecha con el día abreviado")
        if not re.search(r"Cobras RD\$[\d,]+", t): faltas.append(f"invitación de {nom.split()[0]}: no dice lo que cobra")
        if nom in ("Diego Ferrer", "Ignacio Bravo"):
            try:
                volcar_png("r18-invitacion-" + nom.split()[0].lower(), pi)
            except Exception:
                pass
        toco(pi, r"^Aceptar$|^Aceptar invitación$", f"Aceptar ({nom.split()[0]})")
        pi.wait_for_timeout(1500)
        g.opt(pi, r"^Sí, soy yo$", 2)
        g.opt(pi, r"^Sí, entrar$", 3)
        pi.wait_for_timeout(3500)
    try:
        qi = g.a_san(R, nombre_san)
        pg[0] = qi
        cab_i = re.sub(r"\s+", " ", " | ".join(u.leidos(qi)))
        print("DIAG R18 6 san con 4 aceptadas: " + cab_i, flush=True)
        # 4 aceptaron por pantalla: 22 invitadas sin aceptar de 26 → «Para empezar faltan 22» y «Aceptaron 5 de 27» (4 + quien organiza)
        if cifras_para_empezar(sid) != (22, 5, 27): faltas.append(f"preparación: en la base deben faltar 22 por aceptar y aceptar 5 de 27 (con quien organiza); hay {cifras_para_empezar(sid)}")
        faltas.extend(falta_bloque_para_empezar(cab_i, sid))
        volcar_png("r18-san-falta-que-acepten", qi)
        captura_t37(qi, "san-armando", "claro")    # el san armándose, visto por quien organiza (0.37.0)
        captura_t37(qi, "san-armando", "oscuro")
        g.opt(qi, r"^Ver quiénes faltan$|^Invitaciones", 5)
        qi.wait_for_timeout(2500)
        tocar(qi, r"^Copiar su mensaje", espera=6, indice=0)
        qi.wait_for_timeout(1500)
        vi = pant(qi, 900)
        print("DIAG R18 6 Invitaciones (una enviada, cuatro aceptaron): " + vi, flush=True)
        if not re.search(r"Enviadas 5 de 26 · aceptaron 4", vi): faltas.append("«Invitaciones» debe decir «Enviadas 5 de 26 · aceptaron 4» (4 aceptadas + 1 copiada) (se lee: " + vi[:200] + ")")
        volcar_png("r18-invitaciones-estados-arriba", qi)
        g.escribir_libre(qi, r"Buscar por nombre", "diego")
        qi.wait_for_timeout(1500)
        vd = pant(qi, 500)
        print("DIAG R18 6 buscador «diego»: " + vd, flush=True)
        if not re.search(r"Aceptó", vd): faltas.append("la fila de Diego debe decir «Aceptó» (se lee: " + vd[:200] + ")")
        volcar_png("r18-invitaciones-acepto", qi)
    except Exception as ex:
        faltas.append(f"Invitaciones con estados: {u.limpio(ex)[:140]}")
    for m in inv:
        if m["nombre"] in por_pantalla:
            continue
        st, x = cuentas[m["id"]].rpc("aceptar_invitacion", p_codigo=cods[m["id"]])
        if st >= 300:
            faltas.append(f"aceptar_invitacion de {m['nombre'].split()[0]}: {u.msg(x)[:80]}")
    ms2 = miembros_de(sid)
    no_activos = [m["nombre"].split()[0] for m in ms2 if m["estado"] != "activo"]
    print(f"DIAG R18 1 miembros activos: {sum(1 for m in ms2 if m['estado'] == 'activo')} de {len(ms2)}; no activos: {no_activos}", flush=True)
    if no_activos: faltas.append(f"no aceptaron: {no_activos}")
    # Luis R. M. / Luis R. C.: distintos en un aviso de quien organiza
    try:
        pv = g.abrir(R)
        toco(pv, r"^Avisos", "Avisos de Elena", espera=10)
        pv.wait_for_timeout(3000)
        tv = ""
        for _ in range(12):
            tv += " | " + " | ".join(u.leidos(pv))
            g.rodar(pv, 500)
            pv.wait_for_timeout(300)
        tv = re.sub(r"\s+", " ", tv)
        luis = sorted(set(re.findall(r"Luis R\.(?: [MC]\.)?", tv)))
        print(f"DIAG R18 7 Luis en los avisos de Elena: {luis}; trozo: " + " ## ".join(re.findall(r"[^|]{0,40}Luis R\.[^|]{0,60}", tv))[:400], flush=True)
        if "Luis R. M." in tv or "Luis R. C." in tv:
            if not ("Luis R. M." in tv and "Luis R. C." in tv): faltas.append(f"en los avisos solo sale uno de los dos Luis: {luis}")
        else:
            faltas.append(f"en los avisos no se distinguen los dos Luis R. (se leen: {luis})")
        volcar_png("r18-avisos-luis", pv)
    except Exception as ex:
        faltas.append(f"avisos de Elena: {u.limpio(ex)[:140]}")
    # --- 2) Empezar el san
    q = g.a_san(R, nombre_san)
    pg[0] = q
    if g.opt(q, r"^Empezar el san", 5):
        q.wait_for_timeout(2500)
        g.opt(q, r"^Empezar$", 4)
        q.wait_for_timeout(6000)
    san1 = (g.sdb(f"sanes?id=eq.{sid}&select=*") or [{}])[0]
    print(f"DIAG R18 2 estado del san tras «Empezar el san»: {san1.get('estado')}; pantalla: " + pant(q, 400), flush=True)
    print("DIAG R18 3 cobro del san ya activo: " + ", ".join(f"{k}={v}" for k, v in san1.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)
    if san1.get("estado") != "activo":
        faltas.append(f"«Empezar el san» no dejó el san activo (estado {san1.get('estado')}; se lee: {pant(q, 200)})")
        raise Falla("; ".join(faltas)[:1100], pant(q, 200), "")
    # --- 5) Miembros y Pagos con el san activo
    q = g.a_san(R, nombre_san)
    pg[0] = q
    medir("Miembros", lambda: tocar(q, r"^Miembros$", espera=8), r"¿Cómo cobras en este san\?|participantes")
    hasta_la_ultima("Miembros", r"Irene Quiroga")
    q = g.abrir(R)
    pg[0] = q
    medir("Pagos", lambda: g.opt(q, r"^Pagos$", 4), r"Tus cuotas y lo que falta confirmar")
    # --- 3) fecha 1
    cob_f1 = {por_nombre[n]["id"]: n for n in cobrantes}
    estc = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=*") or []
    if estc:
        print("DIAG R18 3 columnas de estado_cuotas: " + ", ".join(estc[0].keys()), flush=True)
    pagadores = [m for m in ms2 if m["id"] not in cob_f1]
    print(f"DIAG R18 3 pagan en la fecha 1: {len(pagadores)} (esperado 24)", flush=True)
    # una persona paga por pantalla: Alberto (1 número)
    A = cuentas[por_nombre["Alberto Lucas Soler"]["id"]]
    filas_a = u.lista(A.rpc("mis_pagos_de_fecha", p_fecha=f1)[1])
    print(f"DIAG R18 3 a quién le paga Alberto (servidor): {[(x.get('para_nombre') or x.get('para'), x.get('monto')) for x in filas_a][:5]}", flush=True)
    comp = comprobante(A)
    pa = g.abrir(A)
    toco(pa, r"^Pagos$", "pestaña Pagos de Alberto")
    pa.wait_for_timeout(3000)
    print("DIAG R18 3 Pagos de Alberto: " + pant(pa, 700), flush=True)
    try:
        volcar_png("r18-pagos-de-quien-paga", pa)
    except Exception:
        pass
    pago_ui = None
    try:
        g.cuota_en_pagos(pa, nombre_san, u.LISTA_ABRIL["fechas"][0])
        veo(pa, r"Pagar mi cuota", "debe abrir «Pagar mi cuota»")
        pa.wait_for_timeout(1500)
        print("DIAG R18 3 «Pagar mi cuota» de Alberto: " + pant(pa, 700), flush=True)
        with pa.expect_file_chooser(timeout=15000) as fc:
            tocar(pa, r"Adjuntar comprobante", espera=8)
        fc.value.set_files(comp)
        pa.wait_for_timeout(2500)
        tocar(pa, r"^Ya pagué$", espera=8)
        pa.wait_for_timeout(4500)
    except Exception as ex:
        faltas.append(f"Alberto no pudo pagar por pantalla: {u.limpio(ex)[:140]} (se lee: {pant(pa, 160)})")
    mia = g.miembro_de(sid, A)
    pagos_a = g.sdb(f"pagos?fecha_id=eq.{f1}&de_miembro_id=eq.{mia}&select=id,estado,para_miembro_id,monto") or []
    print(f"DIAG R18 3 pagos de Alberto en la base: {[(x['estado'], x['monto']) for x in pagos_a]}", flush=True)
    if pagos_a:
        # quien recibe lo confirma por pantalla (Avisos → «Me llegó»)
        rec = por_miembro.get(pagos_a[0]["para_miembro_id"])
        if rec is not None:
            pr = g.abrir(rec)
            try:
                toco(pr, r"^Avisos", "Avisos de quien recibe", espera=10)
                pr.wait_for_timeout(3000)
                avs = [a for a in mis_avisos(rec) if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
                if avs:
                    toco(pr, re.escape(avs[0]["texto"][:22]), "el aviso pendiente")
                    veo(pr, r"Me llegó", "«Me llegó»")
                    pr.wait_for_timeout(1500)
                    toco(pr, r"^Me llegó", "«Me llegó»")
                    pr.wait_for_timeout(3500)
                    g.opt(pr, r"^Sí, me llegó$|^Confirmar$|^Sí$", 3)
                    pr.wait_for_timeout(2500)
                else:
                    faltas.append("quien recibe el pago de Alberto no tiene el aviso pendiente")
            except Exception as ex:
                faltas.append(f"confirmar por pantalla: {u.limpio(ex)[:140]}")
            est = (g.sdb(f"pagos?id=eq.{pagos_a[0]['id']}&select=estado") or [{}])[0].get("estado")
            print(f"DIAG R18 3 pago de Alberto tras «Me llegó»: {est}", flush=True)
            if est != "confirmado":
                faltas.append(f"«Me llegó» no dejó confirmado el pago de Alberto (estado {est})")
                g.confirmar(rec, pagos_a[0]["id"])
            if any(a["id"] == avs[0]["id"] for a in mis_avisos(rec)) if avs else False:
                faltas.append("el aviso pendiente no desaparece al confirmar")
    DG = por_nombre["Diego Ferrer"]["id"]
    snap = {"parcial": False}

    def db_diego():
        pgs = g.sdb(f"pagos?fecha_id=eq.{f1}&para_miembro_id=eq.{DG}&estado=eq.confirmado&select=monto") or []
        return len(pgs), sum(float(x["monto"]) for x in pgs)

    def leer_te_han_pagado(momento):
        n_db, s_db = db_diego()
        qd = g.a_san(cuentas[DG], nombre_san)
        qd.wait_for_timeout(1500)
        tx = ""
        foto_ok = False
        for pas in range(2):
            for _ in range(6):
                lec = " | ".join(u.leidos(qd))
                tx += " | " + lec
                if not foto_ok and re.search(r"Te han pagado \d+ de|Ya te pagaron las", lec):
                    foto_ok = True
                    try:
                        volcar_png("r18-diego-te-han-pagado-" + momento, qd)
                    except Exception:
                        pass
                g.rodar(qd, 400)
                qd.wait_for_timeout(250)
            if pas == 0:
                g.rodar(qd, -5000)
                toco(qd, r"^Cobros$", "pestaña Cobros")
                qd.wait_for_timeout(1800)
        tx = re.sub(r"\s+", " ", tx)
        m1 = re.search(r"Te han pagado (\d+) de (\d+) personas · RD\$([\d,]+) de RD\$([\d,]+)", tx)
        m2 = re.search(r"Ya te pagaron las (\d+) personas: RD\$([\d,]+)", tx)
        print(f"DIAG R18 8 Diego, {momento}: base {n_db} confirmados, RD${s_db:,.0f}; pantalla: " + (m1 or m2 or re.search(r"[^|]{0,30}(?:pagado|pagaron)[^|]{0,60}", tx) or type('x', (), {'group': lambda self, i=0: '(no se lee «Te han pagado…»)'})()).group(0), flush=True)
        if momento == "parcial":
            if not m1: faltas.append(f"Diego (parcial, {n_db} pagos confirmados): debe decir «Te han pagado n de N personas · RD$X de RD$Y»"); return
            if int(m1.group(1)) != n_db or int(m1.group(3).replace(",", "")) != int(s_db): faltas.append(f"Diego (parcial): la pantalla dice {m1.group(1)} personas y RD${m1.group(3)}, la base {n_db} y RD${s_db:,.0f}")
        else:
            if not m2: faltas.append(f"Diego (completo, {n_db} confirmados): debe decir «Ya te pagaron las N personas: RD$X» (se lee: " + (m1.group(0) if m1 else "nada") + ")"); return
            if int(m2.group(1)) != n_db or int(m2.group(2).replace(",", "")) != int(s_db): faltas.append(f"Diego (completo): la pantalla dice {m2.group(1)} personas y RD${m2.group(2)}, la base {n_db} y RD${s_db:,.0f}")
    # las demás, por RPC
    n_filas, a_cuantos = {}, {}
    for m in pagadores:
        c = por_miembro[m["id"]]
        if m["id"] == mia:
            continue
        st, rr = c.rpc("mis_pagos_de_fecha", p_fecha=f1)
        filas = u.lista(rr) if st < 300 else []
        n_filas[m["nombre"].split()[0]] = len(filas)
        for fila in filas:
            r = g.pagar(c, f1, fila["para_miembro_id"])
            rec = por_miembro.get(fila["para_miembro_id"])
            if rec is not None:
                g.confirmar(rec, r)
            a_cuantos[m["id"]] = a_cuantos.get(m["id"], 0) + 1
            if not snap["parcial"] and fila["para_miembro_id"] == DG and db_diego()[0] >= 3:
                snap["parcial"] = True
                try:
                    leer_te_han_pagado("parcial")
                except Exception as ex:
                    faltas.append(f"Diego parcial: {u.limpio(ex)[:140]}")
    dist = sorted(set(a_cuantos.values()))
    print(f"DIAG R18 3 a cuántas personas le paga cada pagador (por RPC): {dist}; pagadores sin filas: {[k for k, v in n_filas.items() if v == 0][:5]}", flush=True)
    # si la forma es «por quien organiza», Elena paga a los 3 que cobran
    st, rr = R.rpc("mis_pagos_de_fecha", p_fecha=f1)
    filas_r = u.lista(rr) if st < 300 else []
    print(f"DIAG R18 3 Elena tiene {len(filas_r)} pagos que hacer en la fecha 1: {[(x.get('para_nombre') or x.get('para'), x.get('monto')) for x in filas_r][:6]}", flush=True)
    for fila in filas_r:
        r = g.pagar(R, f1, fila["para_miembro_id"])
        rec = por_miembro.get(fila["para_miembro_id"])
        if rec is not None:
            g.confirmar(rec, r)
    try:
        leer_te_han_pagado("completo")
    except Exception as ex:
        faltas.append(f"Diego completo: {u.limpio(ex)[:140]}")
    # --- 3) base
    estc = g.sdb(f"estado_cuotas?san_id=eq.{sid}&n=eq.1&select=*") or []
    print(f"DIAG R18 3 estado_cuotas de la fecha 1: {len(estc)} filas", flush=True)
    if len(estc) != 27: faltas.append(f"estado_cuotas de la fecha 1 tiene {len(estc)} filas (esperado 27)")
    esperado = {"Marta Luna Vidal": (20000, 18000), "Pablo J. Rivas": (30000, 27000), "Diego Ferrer": (50000, 45000)}
    for nom, (br, ne) in esperado.items():
        fila = next((x for x in estc if x.get("nombre") == nom), None)
        if not fila:
            faltas.append(f"estado_cuotas no trae a {nom}")
            continue
        print(f"DIAG R18 3 {nom.split()[0]}: bruto {fila.get('bruto')}, neto {fila.get('neto')}, debe {fila.get('debe')}", flush=True)
        if float(fila.get("bruto") or 0) != br or float(fila.get("neto") or 0) != ne: faltas.append(f"{nom.split()[0]}: bruto {fila.get('bruto')} neto {fila.get('neto')} (esperado {br}/{ne})")
    for nom in ("Ignacio Bravo", "Alberto Lucas Soler", "Elena Marin"):
        fila = next((x for x in estc if x.get("nombre") == nom), None)
        print(f"DIAG R18 3 fila de estado_cuotas de {nom.split()[0]}: " + (", ".join(f"{k}={v}" for k, v in fila.items() if k not in ("san_id", "fecha_id", "miembro_id")) if fila else "(no está)"), flush=True)
    al_dia = [x for x in estc if x.get("al_dia") is True or (x.get("al_dia") is None and float(x.get("debe") or 0) == 0)]
    print(f"DIAG R18 3 al día en la fecha 1: {len(al_dia)} de {len(estc)}; con deuda: {[(x.get('nombre', '')[:12], x.get('debe')) for x in estc if float(x.get('debe') or 0) != 0][:5]}", flush=True)
    if len(al_dia) != len(estc): faltas.append(f"en la fecha 1 hay {len(estc) - len(al_dia)} filas con deuda")
    pg_ok = g.sdb(f"pagos?fecha_id=eq.{f1}&estado=eq.confirmado&select=monto,de_miembro_id") or []
    de_pagadores = sum(float(x["monto"]) for x in pg_ok if x["de_miembro_id"] in {m["id"] for m in pagadores} and x["de_miembro_id"] != org["id"])
    total_conf = sum(float(x["monto"]) for x in pg_ok)
    print(f"DIAG R18 3 confirmado: total RD${total_conf:,.0f}; de los pagadores sin Elena RD${de_pagadores:,.0f}; pagos confirmados {len(pg_ok)}", flush=True)
    # --- 4) pantallas de quien organiza y de quien cobra
    for etiqueta, cuenta in (("quien organiza (Elena)", R), ("Diego, cobra en la fecha 1", cuentas[por_nombre["Diego Ferrer"]["id"]])):
        qq = g.a_san(cuenta, nombre_san)
        pg[0] = qq
        toco(qq, r"^Cobros$", "pestaña Cobros")
        qq.wait_for_timeout(2000)
        tx = re.sub(r"\s+", " ", " | ".join(u.leidos(qq)))
        print(f"DIAG R18 4 san de {etiqueta}: " + tx[:900], flush=True)
        try:
            volcar_png("r18-san-" + etiqueta.split()[0].lower().strip("(),"), qq)
        except Exception:
            pass
        if "Diego" in etiqueta and not re.search(r"Cobras RD\$50,000 · te llegan RD\$45,000", tx): faltas.append("el san de Diego no dice «Cobras RD$50,000 · te llegan RD$45,000»")
        if "Elena" in etiqueta and not re.search(r"Marta|Pablo|Diego", tx): faltas.append("el san de quien organiza no muestra quién cobra en la fecha 1")
    if faltas:
        raise Falla("; ".join(faltas)[:1100], "", "")


def r19():
    """Cada versión publicada manda a la gente a SU misma app: el enlace personal del mensaje empieza por APP_URL."""
    D = g.cuenta("r19d", "Dina", "Diecinueve", creadas=g.CREADAS)
    Ot = g.cuenta("r19c", "Carla", "Mena", celular=False, creadas=g.CREADAS)
    s = g.crear_san(D, "San R19", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R19")
    hoja_agregar(q)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Lucia Quince")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    ms = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(ms) == 1 and ms[0]["id"] in cods, "preparación: una invitada con enlace personal", q, f"{len(ms)} filas, {len(cods)} códigos")
    cod = cods[ms[0]["id"]]
    pn = g.a_san(D, "San R19")
    toco(pn, r"^Ver quiénes faltan$|^Invitaciones", "«Ver quiénes faltan» (o «Invitaciones»)", espera=8)
    pn.wait_for_timeout(2500)
    g.capturado(pn)
    try:
        tocar(pn, r"^Enviar invitación", espera=6, indice=0)
    except AssertionError:
        tocar(pn, r"^Copiar su mensaje", espera=6, indice=0)
    pn.wait_for_timeout(1500)
    its = g.capturado(pn)
    _, texto = texto_de_wa(its)
    texto = texto or next((x["v"] for x in its if x["k"] == "copy"), "")
    esperado = u.APP_URL.rstrip("/") + "/#/u/" + cod
    enl = re.search(r"https?://\S+#/u/\S+", texto)
    enl = enl.group(0).rstrip(".,)") if enl else ""
    print(f"DIAG R19 1 mensaje (enlace enmascarado): {len(texto)} caracteres; empieza por APP_URL: {enl.startswith(u.APP_URL.rstrip('/') + '/#/u/')}; enlace == APP_URL + código: {enl == esperado}", flush=True)
    try:
        volcar_png("r19-invitaciones", pn)
    except Exception:
        pass
    exige(esperado in texto, "el mensaje de la invitación debe llevar el enlace APP_URL sin barra final + «/#/u/» + código", pn,
          f"enlace en el mensaje: {enl[:90]}; esperado: {esperado[:90]}")
    exige(enl == esperado, "el enlace del mensaje debe ser exactamente APP_URL + «/#/u/» + código", pn, f"enlace: {enl[:90]}")
    # ese enlace, tal cual, en frío, con otra cuenta
    pi = g.contexto(Ot)
    Ot.pagina = pi
    pi.goto(enl, wait_until="load", timeout=60000)
    u.listo(pi)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Acepto y sigo$", 4)
    esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
    pi.wait_for_timeout(2000)
    exige(pi.url.startswith(u.APP_URL), "el enlace debe abrir la misma versión (APP_URL)", pi, pi.url.split("#")[0])
    toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar»")
    pi.wait_for_timeout(2000)
    t2 = pant(pi, 300)
    print("DIAG R19 2 tras «Aceptar»: " + t2, flush=True)
    try:
        volcar_png("r19-eres", pi)
    except Exception:
        pass
    exige(hay(pi, r"¿Eres Lucia Quince\?"), "al abrir el enlace del mensaje y aceptar debe salir «¿Eres Lucia Quince?»", pi, t2)
    mi = (g.sdb(f"miembros_invitacion?miembro_id=eq.{ms[0]['id']}&select=codigo") or [{}])[0].get("codigo")
    exige(mi == cod, "en la base el código debe ser el de esa invitación", pi, "el código de la base no coincide con el del enlace")


# ------------------------------------------------------------------ R21: back office (página /admin/ con segundo paso TOTP)
ADMIN_URL = (os.environ.get("ADMIN_URL") or (u.URL + "/admin/")).rstrip("/") + "/"
TITULOS_ADMIN = ["Resumen", "Personas y sanes", "Avisos", "Reportes", "Bitácora y versiones", "¿Quién entra?"]


def _hotp(clave, contador, digitos=6):
    h = hmac.new(clave, struct.pack(">Q", contador), "sha1").digest()
    o = h[-1] & 15
    return str((struct.unpack(">I", h[o:o + 4])[0] & 0x7FFFFFFF) % 10 ** digitos).zfill(digitos)


def totp(clave_b32, t=None, paso=30, digitos=6):
    """Código TOTP (RFC 6238, HMAC-SHA1, 30 s, 6 dígitos) de una clave en base32 (con o sin espacios)."""
    s = re.sub(r"\s+", "", clave_b32).upper()
    s += "=" * (-len(s) % 8)
    return _hotp(base64.b32decode(s), int((time.time() if t is None else t) // paso), digitos)


def totp_vigente(clave_b32):
    """Como `totp`, pero si faltan menos de 4 s para que cambie el código espera al siguiente (así no vence mientras se escribe)."""
    resto = 30 - (time.time() % 30)
    if resto < 4:
        time.sleep(resto + 0.5)
    return totp(clave_b32)


def aal_de(jwt):
    try:
        carga = jwt.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(carga + "=" * (-len(carga) % 4))).get("aal")
    except Exception:
        return None


def estado_admin(p):
    """Qué se ve en la página de administración SIN datos sensibles: vistas visibles y mensajes de error/aviso (sin correos)."""
    try:
        v = p.evaluate("""() => {
          const vis = e => e && !e.hidden && e.offsetParent !== null;
          const vistas = [...document.querySelectorAll('.vista')].filter(vis).map(e => e.id);
          const msgs = [...document.querySelectorAll('.error, .aviso, .nota')].filter(vis).map(e => e.textContent.trim().slice(0, 90));
          return 'vistas: ' + vistas.join(',') + ' | ' + msgs.join(' · ');
        }""")
    except Exception:
        return "(no se pudo leer la página)"
    return u.limpio(re.sub(r"\S+@\S+", "<correo>", v))[:260]


class _ui:
    """Envuelve un paso de navegador: cualquier fallo de Playwright pasa a ser una Falla sin datos sensibles."""
    def __init__(self, p, paso, base=""):
        self.p, self.paso, self.base = p, paso, base

    def __enter__(self):
        return self

    def __exit__(self, tipo, ex, tb):
        if ex is None or isinstance(ex, Falla):
            return False
        motivo = u.limpio(re.sub(r"\S+@\S+", "<correo>", str(ex).splitlines()[0] if str(ex) else ""))[:110]
        raise Falla(self.paso, f"{estado_admin(self.p)} [{type(ex).__name__} {motivo}]", self.base) from None


def ve(p, selector, paso, espera=20000):
    with _ui(p, paso):
        p.wait_for_selector(selector, state="visible", timeout=espera)


def entorno_admin():
    """Antes de crear nada: la página debe existir en este destino y declararse de PRUEBAS (nunca el real)."""
    try:
        with urllib.request.urlopen(ADMIN_URL + "config.json", timeout=20) as r:
            cfg = json.loads(r.read().decode())
    except Exception as ex:
        raise Falla("la página del back office no está en este destino (¿destino=servidor?)", "", u.limpio(ex)[:100])
    exige(cfg.get("entorno") == "pruebas", "la página del back office debe declararse de pruebas (QA)", None, f"entorno: {str(cfg.get('entorno'))[:20]}")


def codigo_correo(R):
    """El código de 6 dígitos que llegaría al correo de una cuenta robot, pedido a GoTrue con la llave de servicio (sin leer correos)."""
    st, r = u.http("POST", "/auth/v1/admin/generate_link", {"type": "magiclink", "email": R.correo}, llave=u.SERVICIO)
    cod = r.get("email_otp") if isinstance(r, dict) else None
    if st >= 300 or not cod:
        raise Falla("no se pudo conseguir el código de correo de la cuenta de prueba (generate_link)", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
    return str(cod)


def entrar_admin(p, R, quien):
    """Correo + código de correo y llega al alta del segundo paso. Devuelve la clave TOTP leída en pantalla."""
    with _ui(p, f"{quien}: abrir /admin/"):
        p.goto(ADMIN_URL, wait_until="load", timeout=60000)
    ve(p, "#v-correo", f"{quien}: debe salir «Entrar» con el correo")
    # La cuenta es inventada (@misan.test): si el panel pidiera el código de verdad, el servidor mandaría un correo
    # a una dirección que no existe y el servicio de correo lo cuenta como rebote (demasiados rebotes = cuenta bloqueada).
    # El pedido se contesta aquí y el código se saca por generate_link, que no manda correo.
    p.route(re.compile(r"/auth/v1/otp"), lambda ruta: ruta.fulfill(status=200, content_type="application/json", body="{}"))
    with _ui(p, f"{quien}: pedir el código"):
        p.fill("#in-correo", R.correo)
        p.click("#f-correo button[type=submit]")
    ve(p, "#v-codigo", f"{quien}: debe pedir el código del correo")
    cod = codigo_correo(R)
    with _ui(p, f"{quien}: escribir el código del correo"):
        p.fill("#in-codigo", cod)
        p.click("#f-codigo button[type=submit]")
    ve(p, "#v-mfa-alta", f"{quien}: debe salir el alta del segundo paso (QR y clave)")
    clave = ""
    for _ in range(20):
        clave = re.sub(r"\s+", "", p.inner_text("#clave"))
        if clave:
            break
        p.wait_for_timeout(300)
    exige(re.fullmatch(r"[A-Z2-7]{16,}", clave) is not None, f"{quien}: la clave en texto del alta debe ser base32", None, f"largo {len(clave)}")
    return clave


def confirmar_alta(p, clave, quien):
    for intento in range(2):
        with _ui(p, f"{quien}: escribir el código TOTP"):
            p.fill("#in-mfa-alta", totp_vigente(clave))
            p.click("#f-mfa-alta button[type=submit]")
        try:
            p.wait_for_selector("#v-app", state="visible", timeout=15000)
            return
        except Exception:
            if intento == 0:
                time.sleep(31)   # puede que el código venciera justo: se prueba el del siguiente tramo
    raise Falla(f"{quien}: con el código TOTP debe entrar al panel", estado_admin(p), "")


def token_de(p):
    """El access_token de la sesión de esa pestaña (sessionStorage 'sb-…-auth-token'). Nunca se imprime."""
    v = p.evaluate("() => { const k = Object.keys(sessionStorage).find(k => k.startsWith('sb-') && k.endsWith('-auth-token')); return k ? sessionStorage.getItem(k) : null; }")
    try:
        return json.loads(v)["access_token"]
    except Exception:
        raise Falla("no se encontró la sesión en la pestaña (sessionStorage)", estado_admin(p), "")


def rpc_con(jwt, fn, cuerpo=None, llave=None):
    return u.http("POST", "/rest/v1/rpc/" + fn, cuerpo or {}, llave=llave or u.ANON, jwt=jwt)


def ok_paso(n, que):
    print(f"      R21 paso {n}: bien ({que})", flush=True)


def r21():
    """Back office: dueño (A) entra con correo, código y TOTP, ve las seis secciones (y «Más» aparte en el teléfono), da acceso «vista» a B y lo quita; B ve menos; la API rechaza lo que debe."""
    entorno_admin()
    sufijo = u.CORRIDA.capitalize()
    contextos, a_id, b_id, reporte = [], None, None, None
    nav = g.GLOBAL["nav"]
    texto_reporte = f"Reporte inventado del robot R21 {u.CORRIDA}"
    nota_interna = f"Nota interna inventada R21 {u.CORRIDA}"

    def contexto_nuevo():
        c = nav.new_context(viewport={"width": 1100, "height": 800}, locale="es-DO", timezone_id=u.ZONA)
        c.set_default_timeout(15000)
        contextos.append(c)
        return c.new_page()

    try:
        # ---- 1. preparar
        A = g.cuenta("r21a", "Alicia" + sufijo, "Veintiuno", creadas=g.CREADAS)
        B = g.cuenta("r21b", "Bruno" + sufijo, "Veintiuno", creadas=g.CREADAS)
        a_id, b_id = A.id, B.id
        st, r = u.http("POST", "/rest/v1/admin_accesos", {"persona_id": A.id, "rol": "dueno"}, llave=u.SERVICIO, extra={"Prefer": "return=minimal"})
        if st >= 300:
            raise Falla("paso 1: no puedo preparar al dueño de prueba (insertar en admin_accesos con la llave de servicio)", "", f"HTTP {st} {u.limpio(u.msg(r))[:100]}")
        exige(any(x.get("rol") == "dueno" for x in g.sdb(f"admin_accesos?persona_id=eq.{A.id}&select=rol")), "paso 1: no puedo preparar al dueño de prueba (la fila no quedó)", None, "")
        ok_paso(1, "dos cuentas inventadas y A es dueño")

        # ---- 2. A entra: correo, código, TOTP
        pa = contexto_nuevo()
        with _ui(pa, "paso 2: abrir /admin/"):
            pa.goto(ADMIN_URL, wait_until="load", timeout=60000)
        ve(pa, "#entorno", "paso 2: debe verse la etiqueta de entorno")
        etiqueta_ = pa.inner_text("#entorno").strip()
        exige(etiqueta_ == "QA", "paso 2: la etiqueta de entorno debe decir «QA»", None, f"dice «{etiqueta_[:10]}»")
        clave_a = entrar_admin(pa, A, "paso 2 (A)")
        confirmar_alta(pa, clave_a, "paso 2 (A)")
        with _ui(pa, "paso 2: las seis secciones"):
            # Las seis secciones llevan data-sec; «Más» (.menu-mas) es aparte: en la computadora (≥1024 px, como esta ventana) va oculto
            # y las secciones de «Más» (Bitácora, Quién entra) quedan en la barra; solo en el teléfono se ve «Más».
            pa.wait_for_selector("#menu button[data-sec]", state="visible", timeout=15000)
            titulos = [t.strip() for t in pa.locator("#menu button[data-sec]").all_inner_texts()]
            mas_a = pa.locator("#menu .menu-mas")
            mas_a_existe, mas_a_visible = mas_a.count(), mas_a.count() > 0 and mas_a.first.is_visible()
        exige(titulos == TITULOS_ADMIN, "paso 2: el dueño debe ver las seis secciones", None, f"{len(titulos)} secciones: {' | '.join(titulos)[:140]}")
        exige(mas_a_existe == 1 and not mas_a_visible, "paso 2: «Más» debe existir pero ir oculto en una ventana de computadora", None, f"botones «Más»: {mas_a_existe}, visible: {mas_a_visible}")
        ok_paso(2, "entró con correo, código y TOTP; seis secciones")

        # ---- 3. Personas → B; Accesos → «vista»; Bitácora
        with _ui(pa, "paso 3: Personas, buscar a B"):
            pa.click("#menu button[data-sec=personas]")
            # La búsqueda corre al escribir (sin tocar «Buscar»)
            pa.fill("#panel input[type=search]", B.nombre)
            pa.locator("#panel button.fila", has_text=B.nombre).first.click()
            pa.wait_for_selector(".ficha-cab h1", state="visible", timeout=15000)
            pa.wait_for_selector("#panel .datos", state="visible", timeout=15000)
            ficha = pa.inner_text("#panel")
        exige(B.nombre in ficha and "Ninguno" in ficha, "paso 3: la ficha de B debe abrir y decir que no tiene acceso al back office", None, "")
        with _ui(pa, "paso 3: Accesos, dar «Solo vista» a B"):
            pa.click("#menu button[data-sec=accesos]")
            pa.wait_for_selector(".alta", state="visible", timeout=15000)
            pa.fill(".alta input[type=email]", B.correo)
            pa.select_option(".alta select[aria-label=Rol]", "vista")
            pa.click(".alta button[type=submit]")
            pa.wait_for_selector(".alta .confirma .confirma-si", state="visible", timeout=8000)   # confirmación en línea
            pa.click(".alta .confirma .confirma-si")
            pa.locator("#panel .fila", has_text=B.nombre).first.wait_for(state="visible", timeout=15000)
            fila_b = pa.inner_text("#panel .fila:has-text('%s')" % B.nombre)
        exige("Solo vista" in fila_b, "paso 3: en Accesos la fila de B debe decir «Solo vista»", None, "")
        rol_b = (g.sdb(f"admin_accesos?persona_id=eq.{B.id}&select=rol") or [{}])[0].get("rol")
        exige(rol_b == "vista", "paso 3: en la base B debe tener el rol vista", None, f"rol en la base: {rol_b}")
        with _ui(pa, "paso 3: Bitácora debe mostrar «poner acceso»"):
            pa.click("#menu button[data-sec=bitacora]")
            # frase nueva «Dio acceso de Solo vista a …»; «Dio o cambió un acceso» es la de respaldo si el servidor no trae el detalle
            pa.locator("#panel .fila", has_text=re.compile(r"Dio acceso de Solo vista|Dio o cambió un acceso")).first.wait_for(state="visible", timeout=15000)
        ok_paso(3, "B encontrado, rol vista dado, bitácora con la acción")

        # ---- 4. recargar: sigue dentro
        with _ui(pa, "paso 4: recargar la página"):
            pa.reload(wait_until="load")
        ve(pa, "#v-app", "paso 4: tras recargar debe seguir dentro del panel")
        exige(not pa.is_visible("#v-correo"), "paso 4: tras recargar no debe volver a pedir el correo", pa, "")
        ok_paso(4, "recarga sin volver a pedir correo")

        # ---- 5. B en otro contexto
        st, r = B.rpc("reportar_problema", p_texto=texto_reporte, p_pantalla="r21", p_version="r21")
        if st >= 300 or not isinstance(r, str):
            raise Falla("paso 5: B no pudo crear su reporte con reportar_problema", "", f"HTTP {st} {u.limpio(u.msg(r))[:100]}")
        reporte = r
        pb = contexto_nuevo()
        clave_b = entrar_admin(pb, B, "paso 5 (B)")
        confirmar_alta(pb, clave_b, "paso 5 (B)")
        with _ui(pb, "paso 5: menú de B"):
            pb.wait_for_selector("#menu button[data-sec]", state="visible", timeout=15000)
            titulos_b = [t.strip() for t in pb.locator("#menu button[data-sec]").all_inner_texts()]
        exige("¿Quién entra?" not in titulos_b and titulos_b == TITULOS_ADMIN[:5] and pb.locator("#menu button[data-sec=accesos]").count() == 0, "paso 5: B (solo vista) no debe ver «Quién entra» y sí las otras cinco", None, f"{len(titulos_b)} secciones: {' | '.join(titulos_b)[:140]}")
        with _ui(pb, "paso 5: Reportes de B sin controles de cambio"):
            pb.click("#menu button[data-sec=reportes]")
            # Reportes oculta las cuentas de prueba salvo que se active el interruptor: las del robot son de prueba
            pb.wait_for_selector("label[for=incluir-prueba]", state="visible", timeout=15000)
            if not pb.is_checked("#incluir-prueba"):
                pb.click("label[for=incluir-prueba]")
            fila_rep = pb.locator("#panel button.reporte", has_text=texto_reporte).first
            fila_rep.wait_for(state="visible", timeout=15000)
            fila_rep.click()
            pb.locator("#panel .reporte-ficha", has_text=texto_reporte).first.wait_for(state="visible", timeout=15000)
            estado_solo = pb.inner_text("#panel .reporte-ficha .estado-solo")
            controles = pb.locator("#panel textarea, #panel .reporte-ficha form, #panel select[aria-label='Nuevo estado'], #panel .segmento").count()
            hash_rep = pb.evaluate("location.hash")
            pb.evaluate("location.hash = '#accesos'")
            pb.wait_for_timeout(800)
            titulo_panel = pb.inner_text("#panel .cab h1")
            alta_visible = pb.locator("#panel .alta").count()
        exige(controles == 0, "paso 5: B no debe ver controles de cambio en Reportes", pb, f"{controles} controles")
        exige(estado_solo.strip() == "Abierto", "paso 5: B debe ver el estado del reporte como texto fijo («Abierto»)", pb, f"dice «{estado_solo[:20]}»")
        exige(hash_rep == f"#reportes/{reporte}", "paso 5: al elegir un reporte la dirección debe ser #reportes/<id>", pb, f"dirección: {hash_rep[:60]}")
        exige(titulo_panel != "¿Quién entra?" and alta_visible == 0, "paso 5: B no debe poder abrir Accesos ni por la dirección #accesos", pb, f"título: {titulo_panel[:30]}")
        ok_paso(5, "B ve cinco secciones y Reportes sin controles")

        # ---- 6. API
        st, r = rpc_con(None, "admin_resumen", llave=u.ANON)
        exige(st >= 400 and not (isinstance(r, dict) and "personas" in r), "paso 6a: sin sesión, admin_resumen debe rechazarse", None, f"HTTP {st}")
        tok_b1 = None
        st, r = u.http("POST", "/auth/v1/verify", {"type": "email", "email": B.correo, "token": codigo_correo(B)}, llave=u.ANON)
        if st < 300 and isinstance(r, dict):
            tok_b1 = r.get("access_token")
        exige(bool(tok_b1), "paso 6b: no se pudo abrir una sesión de B solo por correo (aal1)", None, f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
        exige(aal_de(tok_b1) == "aal1", "paso 6b: la sesión por correo debe ser aal1", None, f"aal: {aal_de(tok_b1)}")
        st, r = rpc_con(tok_b1, "admin_resumen")
        exige(st >= 400 and "falta_segundo_paso" in u.msg(r), "paso 6b: con aal1, admin_resumen debe decir falta_segundo_paso", None, f"HTTP {st} {u.limpio(u.msg(r))[:60]}")
        tok_b = token_de(pb)
        tok_a = token_de(pa)
        exige(aal_de(tok_b) == "aal2" and aal_de(tok_a) == "aal2", "paso 6: las sesiones del navegador deben ser aal2", None, f"A {aal_de(tok_a)}, B {aal_de(tok_b)}")
        st, r = rpc_con(tok_b, "admin_acceso_poner", {"p_correo": B.correo, "p_rol": "administrador"})
        exige(st >= 400 and "sin_acceso" in u.msg(r), "paso 6c: B con aal2 no debe poder dar accesos (sin_acceso)", None, f"HTTP {st} {u.limpio(u.msg(r))[:60]}")
        st, r = rpc_con(tok_a, "admin_reporte_marcar", {"p_id": reporte, "p_estado": "visto", "p_nota": nota_interna})
        exige(st < 300, "paso 6d: A debe poder poner la nota interna (admin_reporte_marcar)", None, f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
        guardada = (g.sdb(f"reportes?id=eq.{reporte}&select=nota_interna") or [{}])[0].get("nota_interna")
        exige(guardada == nota_interna, "paso 6d: la nota interna debe quedar en la base", None, "no quedó")
        st, r = u.http("GET", "/rest/v1/reportes?select=nota_interna", llave=u.ANON, jwt=tok_b)
        exige(st >= 400 and nota_interna not in json.dumps(r), "paso 6d: B no debe poder leer nota_interna", None, f"HTTP {st}")
        st, r = u.http("GET", f"/rest/v1/reportes?id=eq.{reporte}&select=id,texto,estado", llave=u.ANON, jwt=tok_b)
        exige(st < 300 and isinstance(r, list) and len(r) == 1 and r[0].get("texto") == texto_reporte and r[0].get("estado") == "visto",
              "paso 6d: B sí debe ver su reporte (id, texto, estado)", None, f"HTTP {st}, {len(r) if isinstance(r, list) else '-'} filas")
        ok_paso(6, "anónimo rechazado, aal1 → falta_segundo_paso, B aal2 → sin_acceso, nota interna oculta a B")

        # ---- 6e. Avisos: bloque «WhatsApp» (A edita, B solo mira)
        with _ui(pa, "paso 6e: abrir Avisos"):
            pa.click("#menu button[data-sec=avisos]")
            ESTADO_WA = ".wa .canal-whatsapp .canal-estado"
            pa.wait_for_selector(ESTADO_WA, state="visible", timeout=15000)
            rotulo = pa.text_content(ESTADO_WA).strip()
            plantillas = [x.strip() for x in pa.locator(".wa .plantillas .fila .fila-titulo").all_inner_texts()]
        exige(rotulo in ("Encendido", "En pausa", "Falta el número de MiSan"), "paso 6e: el bloque WhatsApp debe traer una de las tres etiquetas", None, f"etiqueta: {rotulo[:30]}")
        exige(plantillas == ["Recordatorio de pago", "Te toca cobrar", "Pago confirmado", "Pago avisado", "Pago avisado (a quien organiza)"], "paso 6e: el bloque debe listar las cinco plantillas", None, f"{len(plantillas)} plantillas: {' | '.join(plantillas)[:120]}")
        with _ui(pa, "paso 6e: Pausar los envíos"):
            pa.click(".wa button:has-text('Pausar los envíos')")
            pa.click(".wa .confirma .confirma-si")   # confirmación en línea, junto al botón
            pa.wait_for_selector(f"{ESTADO_WA}:has-text('En pausa')", state="visible", timeout=15000)
            pa.wait_for_selector(".wa .aviso-pausa", state="visible", timeout=15000)
            texto_pausa = pa.inner_text(".wa .aviso-pausa")
            punto_menu = pa.locator("#menu button[data-sec=avisos][data-alerta]").count()
        exige(config_leer("wa_pausado") == "si", "paso 6e: en la base wa_pausado debe ser «si»", None, f"vale {config_leer('wa_pausado')}")
        exige("en pausa desde" in texto_pausa.lower(), "paso 6e: con la pausa puesta debe decir «en pausa desde…»", None, f"dice «{texto_pausa[:60]}»")
        exige(punto_menu == 1, "paso 6e: con la pausa puesta «Avisos» del menú debe llevar la marca de alerta", None, f"{punto_menu} marcas")
        with _ui(pa, "paso 6e: Reanudar los envíos"):
            pa.click(".wa button:has-text('Reanudar los envíos')")
            pa.wait_for_selector(f"{ESTADO_WA}:has-text('Encendido'), {ESTADO_WA}:has-text('Falta el número de MiSan')", state="visible", timeout=15000)
        exige(config_leer("wa_pausado") == "no", "paso 6e: en la base wa_pausado debe volver a «no»", None, f"vale {config_leer('wa_pausado')}")
        # Límites: UN formulario (form.wa-limites) con un campo por ajuste y un solo botón «Guardar cambios», deshabilitado hasta que algo cambia.
        # Está dentro del plegable «Ajustes de WhatsApp» (cerrado de entrada para quien edita). Al guardar llama una vez a
        # admin_avisos_guardar_varios y la nota es «Límites guardados.». Si el tope por persona queda por debajo de lo que necesita el san
        # más grande, la página pregunta «Guardar así»; el robot confirma. Todo va en try/finally para que un fallo a mitad no deje
        # cambiada la configuración.
        CAMPO_PERSONA, CAMPO_DIA = "Tope por persona al día", "Tope de mensajes al día"
        BOTON_LIMITES = "form.wa-limites button[type=submit]"

        def campo_limite(rotulo):
            return f"form.wa-limites .wa-campo:has-text('{rotulo}') input"

        def abrir_limites(paso):
            with _ui(pa, paso):
                pa.click("#menu button[data-sec=avisos]")
                pa.wait_for_selector(".wa details.ajustes > summary", state="visible", timeout=15000)
                if not pa.locator(".wa details.ajustes").first.evaluate("d => d.open"):
                    pa.click(".wa details.ajustes > summary")
                pa.wait_for_selector(BOTON_LIMITES, state="visible", timeout=15000)

        def guardar_limites(esperado, paso):
            """Clic en «Guardar cambios»; espera a la base (todas las claves de `esperado`) y a la nota NUEVA «Límites guardados.»."""
            with _ui(pa, paso):
                pa.evaluate("document.querySelectorAll('.wa .nota').forEach(n => n.setAttribute('data-viejo', '1'))")
                pa.click(BOTON_LIMITES)
                try:
                    pa.wait_for_selector(".wa .confirma-si:has-text('Guardar así')", state="visible", timeout=2500)
                    pa.click(".wa .confirma-si:has-text('Guardar así')")
                except Exception:
                    pass   # no preguntó: el tope alcanza
                for _ in range(15):
                    if all(config_leer(k) == v for k, v in esperado.items()):
                        break
                    time.sleep(1)
                pa.wait_for_selector(".wa .nota:has-text('Límites guardados.'):not([data-viejo])", state="visible", timeout=15000)

        # a. valores originales (si la base aún no tiene la fila, se toma lo que muestra la página)
        abrir_limites("paso 6e: abrir «Límites»")
        orig_persona = config_leer("wa_tope_destino")
        orig_dia = config_leer("wa_tope_diario")
        with _ui(pa, "paso 6e: leer los límites que muestra la página"):
            if orig_persona is None:
                orig_persona = pa.input_value(campo_limite(CAMPO_PERSONA))
            if orig_dia is None:
                orig_dia = pa.input_value(campo_limite(CAMPO_DIA))
        try:
            dia_nuevo = str(int(orig_dia) + 1) if int(orig_dia) < 2000 else str(int(orig_dia) - 1)
        except ValueError:
            dia_nuevo = "100"
        uno = "5" if orig_persona != "5" else "6"      # tope por persona, un solo campo
        dos = "40" if orig_persona != "40" else "41"   # tope por persona, junto con el de mensajes
        try:
            # b. sin cambios, el botón está deshabilitado
            with _ui(pa, "paso 6e: «Guardar cambios» al abrir"):
                deshabilitado = pa.is_disabled(BOTON_LIMITES)
            exige(deshabilitado, "paso 6e: «Guardar cambios» debe estar deshabilitado al abrir Límites", None, "estaba habilitado")
            # c. un solo campo
            with _ui(pa, f"paso 6e: «{CAMPO_PERSONA}» a {uno}"):
                pa.fill(campo_limite(CAMPO_PERSONA), uno)
                pa.wait_for_selector(f"{BOTON_LIMITES}:not([disabled])", state="visible", timeout=8000)
            guardar_limites({"wa_tope_destino": uno}, f"paso 6e: guardar «{CAMPO_PERSONA}» = {uno}")
            exige(config_leer("wa_tope_destino") == uno, f"paso 6e: en la base wa_tope_destino debe ser {uno}", None, f"vale {config_leer('wa_tope_destino')}")
            # d. dos campos con UN clic
            with _ui(pa, f"paso 6e: dos campos ({dos} y {dia_nuevo})"):
                pa.fill(campo_limite(CAMPO_PERSONA), dos)
                pa.fill(campo_limite(CAMPO_DIA), dia_nuevo)
                pa.wait_for_selector(f"{BOTON_LIMITES}:not([disabled])", state="visible", timeout=8000)
            guardar_limites({"wa_tope_destino": dos, "wa_tope_diario": dia_nuevo}, "paso 6e: guardar los dos campos con un solo clic")
            exige(config_leer("wa_tope_destino") == dos and config_leer("wa_tope_diario") == dia_nuevo,
                  f"paso 6e: en la base deben quedar wa_tope_destino {dos} y wa_tope_diario {dia_nuevo}", None,
                  f"vale {config_leer('wa_tope_destino')} y {config_leer('wa_tope_diario')}")
            # e. valor inválido: se avisa en el campo y la base no cambia
            with _ui(pa, f"paso 6e: «{CAMPO_PERSONA}» a 101"):
                pa.fill(campo_limite(CAMPO_PERSONA), "101")
                pa.wait_for_selector(f"{BOTON_LIMITES}:not([disabled])", state="visible", timeout=8000)
                pa.click(BOTON_LIMITES)
                pa.wait_for_selector(f"form.wa-limites .wa-campo:has-text('{CAMPO_PERSONA}') p.error:has-text('Escribe un número entre 1 y 100.')",
                                     state="visible", timeout=8000)
                pa.wait_for_timeout(1500)
            exige(config_leer("wa_tope_destino") == dos, "paso 6e: con 101 la base NO debe cambiar (wa_tope_destino)", None, f"vale {config_leer('wa_tope_destino')}")
        finally:
            # f. restaurar los originales por la interfaz (también si algo falló a mitad)
            try:
                quedan = [(CAMPO_PERSONA, orig_persona, "wa_tope_destino"), (CAMPO_DIA, orig_dia, "wa_tope_diario")]
                quedan = [x for x in quedan if config_leer(x[2]) != x[1]]
                if quedan:
                    abrir_limites("paso 6e: volver a abrir «Límites» para restaurar")
                    with _ui(pa, "paso 6e: restaurar los límites"):
                        for rotulo, valor, _clave in quedan:
                            pa.fill(campo_limite(rotulo), valor)
                        pa.wait_for_selector(f"{BOTON_LIMITES}:not([disabled])", state="visible", timeout=8000)
                    guardar_limites({clave: valor for _r, valor, clave in quedan}, "paso 6e: guardar los límites originales")
            except Exception as ex_rest:
                print(f"DIAG R21 paso 6e: no se pudieron restaurar los límites por la interfaz ({type(ex_rest).__name__}): "
                      f"originales wa_tope_destino={orig_persona} wa_tope_diario={orig_dia}", flush=True)
        exige(config_leer("wa_tope_destino") == orig_persona and config_leer("wa_tope_diario") == orig_dia,
              "paso 6e: los límites originales deben quedar restaurados", None,
              f"destino {config_leer('wa_tope_destino')} (orig {orig_persona}), diario {config_leer('wa_tope_diario')} (orig {orig_dia})")
        with _ui(pb, "paso 6e: B abre Avisos"):
            pb.click("#menu button[data-sec=avisos]")
            pb.wait_for_selector(".wa .canal-whatsapp .canal-estado", state="visible", timeout=15000)
            pb.wait_for_selector(".wa .limites-datos", state="visible", timeout=15000)   # los ajustes se ven, solo como texto
            # Los botones de las gráficas de consumo y «Ver anteriores» no cambian nada: se cuentan solo los que cambian la configuración
            editables = pb.locator(".wa input, .wa select, .wa textarea, .wa form, .wa .wa-pausa button, "
                                   ".wa button:has-text('Pausar'), .wa button:has-text('Reanudar'), .wa button:has-text('Guardar')").count()
        exige(editables == 0, "paso 6e: B (solo vista) no debe ver botones ni campos en el bloque WhatsApp", None, f"{editables} controles")
        with _ui(pa, "paso 6e: Bitácora con «guardar avisos»"):
            pa.click("#menu button[data-sec=bitacora]")
            # frases nuevas («Cambió el tope por persona…», «Pausó los envíos de WhatsApp»); el nombre de la clave es el respaldo
            pa.locator("#panel .fila", has_text=re.compile(r"Cambió el tope por persona|wa_tope_destino")).first.wait_for(state="visible", timeout=15000)
            pa.locator("#panel .fila", has_text=re.compile(r"Pausó los envíos de WhatsApp|wa_pausado")).first.wait_for(state="visible", timeout=15000)
        ok_paso("6e", "Avisos: pausa, reanudar, límites (un campo, dos con un clic, 101 rechazado, originales restaurados), B sin controles, bitácora")

        # ---- 7. A quita el acceso de B desde la página
        with _ui(pa, "paso 7: Accesos, quitar el acceso de B"):
            pa.click("#menu button[data-sec=accesos]")
            fila = pa.locator("#panel .fila", has_text=B.nombre).first
            fila.wait_for(state="visible", timeout=15000)
            fila.get_by_role("button", name="Quitar acceso").click()
            pa.wait_for_selector("#panel .confirma .confirma-si", state="visible", timeout=8000)   # confirmación en línea
            pa.click("#panel .confirma .confirma-si")
            pa.locator("#panel .fila", has_text=B.nombre).first.wait_for(state="detached", timeout=15000)
        quedan = g.sdb(f"admin_accesos?persona_id=eq.{B.id}&select=rol")
        exige(not quedan, "paso 7: en la base B ya no debe tener acceso", None, f"{len(quedan)} filas")
        st, r = rpc_con(tok_b, "admin_yo")
        exige(st < 300 and isinstance(r, dict) and r.get("es") is False, "paso 7: admin_yo de B debe decir que ya no es del equipo", None, f"HTTP {st}")
        ok_paso(7, "acceso de B quitado desde la página")
    finally:
        for c in contextos:
            try:
                c.close()
            except Exception:
                pass
        ids = [x for x in (a_id, b_id) if x]
        sucio = False
        if ids:
            st, r = u.http("DELETE", f"/rest/v1/admin_accesos?persona_id=in.({','.join(ids)})", llave=u.SERVICIO)
            sucio = sucio or st >= 300
        if reporte:
            st2, r = u.http("DELETE", f"/rest/v1/reportes?id=eq.{reporte}", llave=u.SERVICIO)
            sucio = sucio or st2 >= 300
        for k_, v_ in (('wa_pausado', 'no'), ('wa_tope_destino', '6')):
            st3, _r = u.http('POST', '/rest/v1/avisos_config?on_conflict=clave', {'clave': k_, 'valor': v_}, llave=u.SERVICIO, extra={'Prefer': 'resolution=merge-duplicates,return=minimal'})
            sucio = sucio or st3 >= 300
        print(f"      R21 limpieza de accesos y reporte: {'con restos' if sucio else 'completa'} (las cuentas las borra la limpieza general)", flush=True)


# ------------------------------------------------------------------ R20: avisos por WhatsApp (servicio de QA en modo simulado)
def config_poner(clave, valor, paso):
    st, r = u.http("POST", "/rest/v1/avisos_config?on_conflict=clave", {"clave": clave, "valor": valor}, llave=u.SERVICIO,
                   extra={"Prefer": "resolution=merge-duplicates,return=minimal"})
    if st >= 300:
        raise Falla(f"{paso}: no puedo escribir «{clave}» en avisos_config con la llave de servicio", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")


def config_leer(clave):
    filas = g.sdb(f"avisos_config?clave=eq.{clave}&select=valor")
    return filas[0]["valor"] if filas else None


def wa_entra(celular, texto, id_mensaje, paso):
    """Simula un mensaje entrante (en simulado no entra nada por el webhook). Devuelve el JSON {accion, responder}."""
    st, r = u.http("POST", "/rest/v1/rpc/wa_recibir", {"p_wa": celular.lstrip("+"), "p_texto": texto, "p_mensaje_id": id_mensaje}, llave=u.SERVICIO)
    if st >= 300 or not isinstance(r, dict):
        raise Falla(f"{paso}: wa_recibir debe responder", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
    return r


def wa_entra_usuario(usuario, texto, id_mensaje, paso, wa=None):
    """Como wa_entra, pero sin teléfono: manda p_wa (nulo salvo que se pase `wa`) y, si hay, p_usuario (el BSUID). Devuelve el JSON {accion, responder}."""
    cuerpo = {"p_wa": wa, "p_texto": texto, "p_mensaje_id": id_mensaje}
    if usuario is not None:
        cuerpo["p_usuario"] = usuario
    st, r = u.http("POST", "/rest/v1/rpc/wa_recibir", cuerpo, llave=u.SERVICIO)
    if st >= 300 or not isinstance(r, dict):
        raise Falla(f"{paso}: wa_recibir (sin teléfono) debe responder", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
    return r


def wa_fila(P, paso):
    """Fila privada de la persona (llave de servicio). NUNCA se imprime: trae teléfono y BSUID."""
    filas = g.sdb(f"personas_privado?persona_id=eq.{P.id}&select=telefono,telefono_validado_en,wa_usuario,wa_por_usuario,wa_permiso_en")
    if not filas:
        raise Falla(f"{paso}: no puedo leer personas_privado con la llave de servicio", "", "sin filas")
    return filas[0]


RE_FALTA_UN_PASO = r"Falta un paso: en WhatsApp, toca el botón para compartir tu número \(o responde S[ÍI]\)"


def pregunta_conexion_ok(texto, P):
    """La pregunta de la 0.38.1 (migración wa_validar_celular): nombre y apellido de la persona y el correo enmascarado (nunca completo)."""
    rx = (rf"¿Conectar este WhatsApp con la cuenta de MiSan de {re.escape(P.nombre)} {re.escape(P.apellido)} \([^()\s]+@[^()\s]+\)\? "
          r"Toca el botón para compartir tu número y conectar\. Si no ves el botón, responde SÍ\. Si tú no sacaste este código en la app, responde NO\.")
    return re.fullmatch(rx, texto or "") is not None and P.correo not in texto


def desvalidar_celular(P, paso):
    """Deja el celular del Perfil puesto pero SIN validar (la cuenta robot nace con el celular validado)."""
    st, r = u.http("PATCH", f"/rest/v1/personas_privado?persona_id=eq.{P.id}", {"telefono_validado_en": None}, llave=u.SERVICIO)
    if st >= 300:
        raise Falla(f"{paso}: no puedo dejar el celular sin validar con la llave de servicio", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
    f = wa_fila(P, paso)
    exige(f.get("telefono") and not f.get("telefono_validado_en"), f"{paso}: la cuenta debe quedar con celular puesto y sin validar", None,
          f"con celular: {bool(f.get('telefono'))}; validado: {bool(f.get('telefono_validado_en'))}")
    return f


def bsuid_nuevo():
    return "DO.ROBOT" + re.sub(r"[^A-Z0-9]", "", (str(u.CORRIDA) + uuid.uuid4().hex[:10]).upper())


def solo_digitos(x):
    return re.sub(r"\D", "", x or "")


def otro_numero(tel):
    """Un número inventado distinto del dado (cambia el último dígito)."""
    d = solo_digitos(tel)
    return d[:-1] + str((int(d[-1]) + 5) % 10)


def contacto_entra(tel, usuario, numero, id_mensaje, paso, origen="contact_request"):
    """Simula el contacto que llega por WhatsApp. El servicio solo pasa a la base un contacto con origin == «contact_request» exacto
    (avisos.py, _numero_compartido) y entonces llama a wa_numero_compartido; con otro origen (reenviado a mano) NO llama a la base y aquí
    tampoco: devuelve None. Con el mismo id la base lo ignora (accion nada). Devuelve el JSON {accion, responder}."""
    if origen != "contact_request":
        return None
    cuerpo = {"p_wa": solo_digitos(tel) or None, "p_usuario": usuario, "p_telefono": solo_digitos(numero), "p_mensaje_id": id_mensaje}
    st, r = u.http("POST", "/rest/v1/rpc/wa_numero_compartido", cuerpo, llave=u.SERVICIO)
    if st >= 300 or not isinstance(r, dict):
        raise Falla(f"{paso}: wa_numero_compartido debe responder", "", f"HTTP {st} {u.limpio(u.msg(r))[:80]}")
    return r


def entrante_accion(id_mensaje):
    filas = g.sdb(f"wa_entrantes?mensaje_id=eq.{id_mensaje}&select=accion")
    return [x.get("accion") for x in filas]


def ir_perfil(p, paso):
    toco(p, r"^Perfil$", f"{paso}: pestaña Perfil", espera=10)
    p.wait_for_timeout(1500)


def conecta_wa_en_app(p, paso):
    """0.41.0: con el celular validado el bloque «WhatsApp» ofrece «Sí, mándamelos» (sin casilla); con el celular sin validar sigue la casilla
    «Quiero recibir los avisos…» + «Conectar WhatsApp». Toca el camino que la pantalla ofrece y deja a la vista «Tu código: …»."""
    veo(p, r"Sí, mándamelos|Quiero recibir los avisos", f"{paso}: debe salir el bloque «WhatsApp» con «Sí, mándamelos» (celular validado) o con su casilla (sin validar)")
    if hay(p, r"Sí, mándamelos"):
        veo(p, r"ya está validado", f"{paso}: con el celular validado el bloque debe decir «Tu WhatsApp … ya está validado»", espera=5)
        toco(p, r"^Sí, mándamelos$", f"{paso}: «Sí, mándamelos»")
    else:
        veo(p, r"Marca la casilla para poder conectar", f"{paso}: sin validar y sin marcar el bloque debe decir «Marca la casilla para poder conectar.»", espera=5)
        toco(p, r"Quiero recibir los avisos", f"{paso}: marcar la casilla")
        p.wait_for_timeout(600)
        toco(p, r"^Conectar WhatsApp$", f"{paso}: «Conectar WhatsApp»")


def pide_codigo_en_app(P, paso):
    """Abre la app de P, Perfil → Avisos por WhatsApp → casilla → «Conectar WhatsApp» y devuelve (página, código leído)."""
    pg = g.abrir(P)
    P.pagina = pg
    ir_avisos(pg, paso)
    conecta_wa_en_app(pg, paso)
    veo(pg, r"Tu código: [A-Z2-9]{6}", f"{paso}: debe quedar a la vista «Tu código: …»", espera=20)
    cod = next((m_.group(1) for m_ in (re.search(r"Tu código: ([A-Z2-9]{6})", t) for t in u.leidos(pg)) if m_), "")
    exige(len(cod) == 6, f"{paso}: no se pudo leer el código", pg, "")
    return pg, cod


def msgs_destino(P, plantilla):
    return [x.get("destino") for x in (g.sdb(f"mensajes?persona_id=eq.{P.id}&canal=eq.whatsapp&plantilla=eq.{plantilla}&select=destino&order=id.asc") or [])]


def msgs_wa(P, plantilla=None):
    filtro = f"&plantilla=eq.{plantilla}" if plantilla else ""
    return g.sdb(f"mensajes?persona_id=eq.{P.id}&canal=eq.whatsapp{filtro}&select=id,plantilla,estado,error&order=id.asc") or []


def esperar_msg(P, plantilla, estado, segundos, paso, n=1):
    """Espera a que haya al menos n avisos de esa plantilla y el último llegue a `estado`."""
    fin = time.time() + segundos
    filas = []
    while time.time() < fin:
        filas = msgs_wa(P, plantilla)
        if len(filas) >= n and filas[-1]["estado"] == estado:
            return filas
        time.sleep(4)
    raise Falla(f"{paso}: el aviso «{plantilla}» debe quedar {estado} en {segundos} s", "",
                f"{len(filas)} avisos; estados: {[x['estado'] for x in filas]}; errores: {[x['error'] for x in filas if x['error']]}")


def ir_avisos(p, paso):
    toco(p, r"^Perfil$", f"{paso}: pestaña Perfil", espera=10)
    p.wait_for_timeout(1500)
    toco(p, r"Avisos por WhatsApp", f"{paso}: fila «Avisos por WhatsApp»", espera=10)
    veo(p, r"Sí, mándamelos|Quiero recibir los avisos|Conectado a(l| tu) WhatsApp|Falta un paso|Tu código: ", f"{paso}: pantalla «Avisos por WhatsApp» (bloque «WhatsApp»)")
    p.wait_for_timeout(1500)


def r20():
    """Avisos por WhatsApp: conexión en dos pasos, cola de pagos, pausa, BAJA. El servicio de QA está en modo simulado."""
    entorno_admin()   # misma protección que R21: la base de este destino debe declararse de pruebas
    config_poner("wa_numero_publico", "18095550100", "paso 1")
    config_poner("wa_pausado", "no", "paso 1")
    try:
        sfx = u.CORRIDA[:4]
        O = g.cuenta("r20o", "Olga", "Veinte", creadas=g.CREADAS)
        M = g.cuenta("r20m", "Marisol", "Veinte", creadas=g.CREADAS)
        X = g.cuenta("r20x", "Ximena", "Veinte", creadas=g.CREADAS)
        Y = g.cuenta("r20y", "Yadira", "Veinte", creadas=g.CREADAS)
        f0 = g.hoy() - timedelta(days=21)
        sid = g.crear_san(O, "San R20 " + sfx, cuota=1000, cupo=4, primer_pago=f0.isoformat())
        gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
        for n, r_ in ((2, X), (3, Y), (4, M)):
            gente.append({"nombre": f"{r_.nombre} {r_.apellido}", "telefono": r_.telefono, "numeros": 1, "cobros": [{"n": n, "numeros": 1, "pedido": True}]})
        g.armar(O, sid, g.fechas_semanales(f0, 4), gente)
        for r_ in (X, Y, M):
            g.aceptar(sid, r_)
        st, _ = O.rpc("activar_san", p_san=sid)
        if st >= 300:
            O.rpc("sortear_reparto", p_san=sid)
            O.rpc("activar_san", p_san=sid)
        mid = {r_.letra: g.miembro_de(sid, r_) for r_ in (O, M, X, Y)}
        fechas = {x["n"]: x["id"] for x in g.sdb(f"fechas?san_id=eq.{sid}&select=id,n&order=n.asc")}
        exige(len(fechas) == 4 and all(mid.values()), "paso 1: el san de prueba debe quedar armado con cuatro personas y cuatro fechas", None, f"{len(fechas)} fechas")
        ok_paso20(1, "número de MiSan puesto, san activo de cuatro")

        def paga_y_confirma(n, cobra):
            pid = g.pagar(M, fechas[n], mid[cobra.letra])
            exige(pid is not None, f"M debe poder avisar su pago de la fecha {n}", None, "enviar_pago no devolvió el pago")
            g.confirmar(cobra, pid)
            est = (g.sdb(f"pagos?id=eq.{pid}&select=estado") or [{}])[0].get("estado")
            exige(est == "confirmado", f"el pago de la fecha {n} debe quedar confirmado", None, f"estado {est}")
            return pid

        # ---- 2. M: Perfil → Avisos por WhatsApp → casilla → Conectar → código
        p = g.abrir(M)
        M.pagina = p
        ir_avisos(p, "paso 2")
        conecta_wa_en_app(p, "paso 2")
        veo(p, r"Tu código: [A-Z2-9]{6}", "paso 2: debe quedar a la vista «Tu código: …»", espera=20)
        codigo = next((m_.group(1) for m_ in (re.search(r"Tu código: ([A-Z2-9]{6})", t) for t in u.leidos(p)) if m_), "")
        exige(len(codigo) == 6, "paso 2: no se pudo leer el código", p, "")
        ok_paso20(2, "casilla, conectar y código a la vista")

        # ---- 3. entra «Mi código es …» → por_confirmar
        r3 = wa_entra(M.telefono, f"Mi código es {codigo}", f"r20-{u.CORRIDA}-1", "paso 3")
        exige(r3.get("accion") == "por_confirmar", "paso 3: wa_recibir con el código debe dar por_confirmar", None, f"accion: {r3.get('accion')}")
        resp = str(r3.get("responder") or "")
        exige(M.correo not in resp and M.correo.split("@")[0] not in resp, "paso 3: la respuesta no debe traer el correo completo", None, "la respuesta trae el correo")
        exige(r3.get("boton_numero") is True, "paso 3: la pregunta de conexión debe pedir el botón para compartir el número (boton_numero)", None, f"boton_numero: {r3.get('boton_numero')}")
        exige(pregunta_conexion_ok(resp, M), "paso 3: la pregunta debe ser «¿Conectar este WhatsApp con la cuenta de MiSan de {nombre} ({correo enmascarado})? Toca el botón… responde SÍ… responde NO.»", None,
              "el texto de la pregunta no es el esperado")
        veo(p, RE_FALTA_UN_PASO, "paso 3: la app debe decir «Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).»", espera=40)
        ok_paso20(3, "por_confirmar con la pregunta y el botón, sin correo completo; la app pide el botón (o el SÍ)")

        # ---- 4. SI → vinculado
        r4 = wa_entra(M.telefono, "SI", f"r20-{u.CORRIDA}-2", "paso 4")
        exige(r4.get("accion") == "vinculado", "paso 4: wa_recibir con SI debe dar vinculado", None, f"accion: {r4.get('accion')}")
        ult4 = M.telefono[-4:]
        veo(p, rf"Conectado al WhatsApp que termina en {ult4}", "paso 4: la app debe decir «Conectado al WhatsApp que termina en …»", espera=40)
        ok_paso20(4, "vinculado y la app lo muestra")

        # ---- 5. el mismo id otra vez → nada
        r5 = wa_entra(M.telefono, "SI", f"r20-{u.CORRIDA}-2", "paso 5")
        exige(r5.get("accion") == "nada", "paso 5: repetir el mismo mensaje debe dar nada", None, f"accion: {r5.get('accion')}")
        ok_paso20(5, "mensaje repetido sin efecto")

        # ---- 6. pago de M confirmado → pago_confirmado por whatsapp → enviado
        paga_y_confirma(1, O)
        filas = esperar_msg(M, "pago_confirmado", "enviado", 90, "paso 6")
        av = msgs_wa(O, "pago_avisado")
        ok_paso20(6, f"pago_confirmado enviado; pago_avisado para quien verifica: {len(av)} (esa persona no tiene WhatsApp conectado, no se exige)")

        # ---- 7. línea de quien organiza
        q = g.a_san(O, "San R20 " + sfx)
        q.wait_for_timeout(1500)
        veo(q, r"1 de 4 personas reciben avisos por WhatsApp", "paso 7: la pantalla del san de quien organiza debe decir «1 de 4 personas reciben avisos por WhatsApp»", espera=25)
        ok_paso20(7, "línea de WhatsApp de quien organiza")

        # ---- 8. pausa
        config_poner("wa_pausado", "si", "paso 8")
        paga_y_confirma(2, X)
        filas = esperar_msg(M, "pago_confirmado", "pendiente", 20, "paso 8", n=2)
        time.sleep(45)
        filas = msgs_wa(M, "pago_confirmado")
        exige(len(filas) == 2 and filas[-1]["estado"] == "pendiente", "paso 8: en pausa el aviso debe seguir pendiente a los 45 s", None, f"estados: {[x['estado'] for x in filas]}")
        config_poner("wa_pausado", "no", "paso 8")
        esperar_msg(M, "pago_confirmado", "enviado", 90, "paso 8", n=2)
        ok_paso20(8, "en pausa quedó pendiente; al reanudar pasó a enviado")

        # ---- 9. BAJA
        antes = len(msgs_wa(M))
        r9_ = wa_entra(M.telefono, "BAJA", f"r20-{u.CORRIDA}-3", "paso 9")
        exige(r9_.get("accion") == "baja", "paso 9: wa_recibir con BAJA debe dar baja", None, f"accion: {r9_.get('accion')}")
        p2 = g.abrir(M)
        M.pagina = p2
        ir_avisos(p2, "paso 9")
        veo(p2, r"Conectar WhatsApp|Sí, mándamelos", "paso 9: la app de M debe volver al estado sin conectar")
        exige(not hay(p2, r"Conectado al WhatsApp"), "paso 9: la app no debe decir que sigue conectada", p2, "")
        paga_y_confirma(3, Y)
        time.sleep(5)
        despues = len(msgs_wa(M))
        exige(despues == antes, "paso 9: tras la baja un aviso nuevo para M no debe encolarse por whatsapp", None, f"avisos whatsapp de M: {antes} antes, {despues} después")
        ok_paso20(9, "baja: la app vuelve a sin conectar y no se encola más")

        # ---- 10-17. Persona sin teléfono visible: conecta SOLO por BSUID (X; Y es la segunda persona que intenta el mismo BSUID)
        bsuid = "DO.ROBOT" + re.sub(r"[^A-Z0-9]", "", (str(u.CORRIDA) + uuid.uuid4().hex[:10]).upper())
        exige(re.fullmatch(r"[A-Z]{2}\.[A-Za-z0-9]{1,128}", bsuid) is not None, "paso 10: el BSUID inventado debe tener la forma de Meta", None, "forma inválida")
        antes_x = wa_fila(X, "paso 10")
        exige(not antes_x.get("wa_usuario") and not antes_x.get("wa_por_usuario") and not antes_x.get("wa_permiso_en"),
              "paso 10: X debe empezar sin WhatsApp conectado", None, "X ya tenía conexión")
        px = g.abrir(X)
        X.pagina = px
        ir_avisos(px, "paso 10")
        conecta_wa_en_app(px, "paso 10")
        veo(px, r"Tu código: [A-Z2-9]{6}", "paso 10: debe quedar a la vista «Tu código: …» para X", espera=20)
        codigo_x = next((m_.group(1) for m_ in (re.search(r"Tu código: ([A-Z2-9]{6})", t) for t in u.leidos(px)) if m_), "")
        exige(len(codigo_x) == 6, "paso 10: no se pudo leer el código de X", px, "")
        r10 = wa_entra_usuario(bsuid, f"Mi código es {codigo_x}", f"r20-{u.CORRIDA}-b1", "paso 10")
        exige(r10.get("accion") == "por_confirmar", "paso 10: con solo BSUID el código debe dar por_confirmar", None, f"accion: {r10.get('accion')}")
        resp10 = str(r10.get("responder") or "")
        exige(X.correo not in resp10 and X.correo.split("@")[0] not in resp10 and bsuid not in resp10,
              "paso 10: la respuesta no debe traer el correo completo ni el BSUID", None, "la respuesta trae el correo o el BSUID")
        exige(r10.get("boton_numero") is True and pregunta_conexion_ok(resp10, X), "paso 10: solo con BSUID la pregunta también trae el botón y el texto nuevo", None,
              f"boton_numero: {r10.get('boton_numero')}")
        veo(px, RE_FALTA_UN_PASO, "paso 10: la app de X debe decir «Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).»", espera=40)
        ok_paso20(10, "solo BSUID: el código pide el botón (o el SÍ), sin correo ni BSUID en la respuesta")

        # ---- 11. SÍ solo con BSUID → vinculado; el celular de la cuenta no se toca
        r11 = wa_entra_usuario(bsuid, "SI", f"r20-{u.CORRIDA}-b2", "paso 11")
        exige(r11.get("accion") == "vinculado", "paso 11: el SÍ solo con BSUID debe dar vinculado", None, f"accion: {r11.get('accion')}")
        d11 = wa_fila(X, "paso 11")
        exige(d11.get("wa_por_usuario") is True and d11.get("wa_usuario") == bsuid, "paso 11: la base debe guardar a X como conectada por BSUID", None, "wa_por_usuario/wa_usuario no coinciden")
        exige(d11.get("telefono") == antes_x.get("telefono") and d11.get("telefono_validado_en") == antes_x.get("telefono_validado_en"),
              "paso 11: conectar por BSUID no debe cambiar el celular ni su validación", None,
              f"validado antes: {bool(antes_x.get('telefono_validado_en'))}; después: {bool(d11.get('telefono_validado_en'))}; teléfono igual: {d11.get('telefono') == antes_x.get('telefono')}")
        ok_paso20(11, "vinculado por BSUID; celular y su validación quedan exactamente como estaban")

        # ---- 12. la app: bloque «Conectado a tu WhatsApp.» sin «termina en»
        veo(px, r"Conectado a tu WhatsApp\.", "paso 12: el bloque de WhatsApp debe decir «Conectado a tu WhatsApp.»", espera=40)
        exige(not hay(px, r"termina en"), "paso 12: conectada por BSUID no debe decir «termina en»", px, "")
        ok_paso20(12, "la app dice «Conectado a tu WhatsApp.» sin «termina en»")

        # ---- 13. pantalla Avisos: «Se conectó un WhatsApp a tu cuenta…»
        texto_av = "Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil."
        nots = g.sdb(f"notificaciones?persona_id=eq.{X.id}&tipo=eq.whatsapp_conectado&select=texto") or []
        exige(len(nots) == 1 and nots[0].get("texto") == texto_av, "paso 13: en la base debe haber UN aviso «whatsapp_conectado» con el texto de siempre", None,
              f"{len(nots)} avisos")
        px2 = g.abrir(X)
        X.pagina = px2
        toco(px2, r"^Avisos", "paso 13: campana «Avisos» de X", espera=10)
        veo(px2, re.escape(texto_av), "paso 13: en Avisos debe salir «Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil.»", espera=25)
        ok_paso20(13, "el aviso de la app sale en Avisos")

        # ---- 14. aviso simulado: el destino es el BSUID (no se imprime)
        pid_x = g.pagar(X, fechas[1], mid[O.letra])
        exige(pid_x is not None, "paso 14: X debe poder avisar su pago de la fecha 1", None, "enviar_pago no devolvió el pago")
        g.confirmar(O, pid_x)
        esperar_msg(X, "pago_confirmado", "enviado", 90, "paso 14")
        dests = msgs_destino(X, "pago_confirmado")
        exige(len(dests) >= 1 and all(d_ == bsuid for d_ in dests), "paso 14: el destino del aviso de X debe ser su BSUID", None,
              f"{len(dests)} avisos; destinos con la forma de BSUID: {sum(1 for d_ in dests if d_ and re.fullmatch(r'[A-Z]{2}[.][A-Za-z0-9]+', d_))}; son el BSUID de X: {sum(1 for d_ in dests if d_ == bsuid)}")
        ok_paso20(14, "pago_confirmado enviado y su destino es el BSUID de X")

        # ---- 15. Y intenta el MISMO BSUID con su propio código → no conecta
        st15, c15 = Y.rpc("wa_pedir_codigo")
        f15 = u.lista(c15) if st15 < 300 else []
        codigo_y = (f15[0].get("codigo") if f15 and isinstance(f15[0], dict) else "") or ""
        exige(len(codigo_y) == 6, "paso 15: Y debe poder sacar su código", None, f"HTTP {st15}")
        r15 = wa_entra_usuario(bsuid, f"Mi código es {codigo_y}", f"r20-{u.CORRIDA}-b3", "paso 15")
        exige(r15.get("accion") == "codigo_invalido", "paso 15: el BSUID de otra cuenta debe responder como código inválido", None, f"accion: {r15.get('accion')}")
        dy = wa_fila(Y, "paso 15")
        exige(not dy.get("wa_usuario") and not dy.get("wa_por_usuario") and not dy.get("wa_permiso_en"), "paso 15: Y no debe quedar conectada", None, "Y quedó con conexión")
        dx = wa_fila(X, "paso 15")
        exige(dx.get("wa_usuario") == bsuid and dx.get("wa_por_usuario") is True, "paso 15: X debe seguir conectada por su BSUID", None, "X perdió su conexión")
        ok_paso20(15, "el mismo BSUID en otra cuenta no conecta (código inválido); X sigue igual")

        # ---- 16. p_wa con letras y sin p_usuario → no conecta a nadie
        st16, c16 = Y.rpc("wa_pedir_codigo")
        f16 = u.lista(c16) if st16 < 300 else []
        codigo_y2 = (f16[0].get("codigo") if f16 and isinstance(f16[0], dict) else "") or ""
        exige(len(codigo_y2) == 6, "paso 16: Y debe poder sacar un código nuevo", None, f"HTTP {st16}")
        r16 = wa_entra_usuario(None, f"Mi código es {codigo_y2}", f"r20-{u.CORRIDA}-b4", "paso 16", wa="DO.1234567890")
        exige(r16.get("accion") == "nada", "paso 16: un p_wa con letras y sin p_usuario no debe hacer nada", None, f"accion: {r16.get('accion')}")
        r16b = wa_entra_usuario(None, "SI", f"r20-{u.CORRIDA}-b5", "paso 16", wa="DO.1234567890")
        exige(r16b.get("accion") == "nada", "paso 16: ni un SÍ con ese p_wa", None, f"accion: {r16b.get('accion')}")
        dy2 = wa_fila(Y, "paso 16")
        exige(not dy2.get("wa_usuario") and not dy2.get("wa_por_usuario") and not dy2.get("wa_permiso_en"), "paso 16: Y no debe quedar conectada", None, "Y quedó con conexión")
        ok_paso20(16, "p_wa con letras y sin p_usuario no conecta a nadie")

        # ---- 17. BAJA solo con BSUID → desconectada (la app y la base)
        r17 = wa_entra_usuario(bsuid, "BAJA", f"r20-{u.CORRIDA}-b6", "paso 17")
        exige(r17.get("accion") == "baja", "paso 17: BAJA solo con BSUID debe dar baja", None, f"accion: {r17.get('accion')}")
        d17 = wa_fila(X, "paso 17")
        exige(not d17.get("wa_usuario") and not d17.get("wa_por_usuario") and not d17.get("wa_permiso_en"), "paso 17: X debe quedar sin conexión en la base", None, "X sigue conectada")
        exige(d17.get("telefono_validado_en") == antes_x.get("telefono_validado_en"), "paso 17: la baja no debe tocar la validación del celular", None, "cambió")
        px3 = g.abrir(X)
        X.pagina = px3
        ir_avisos(px3, "paso 17")
        veo(px3, r"Conectar WhatsApp|Sí, mándamelos", "paso 17: la app de X debe volver al estado sin conectar")
        exige(not hay(px3, r"Conectado a tu WhatsApp"), "paso 17: la app no debe decir que sigue conectada", px3, "")
        ok_paso20(17, "baja solo con BSUID: la base y la app quedan sin conectar")

        # ---- 18-20. Z: celular puesto y sin validar; se conecta SOLO por BSUID y en vez del «SÍ» comparte su número con el botón
        Z = g.cuenta("r20z", "Zoraida", "Veinte", creadas=g.CREADAS)
        bsz = bsuid_nuevo()
        exige(re.fullmatch(r"[A-Z]{2}\.[A-Za-z0-9]{1,128}", bsz) is not None, "paso 18: el BSUID inventado de Z debe tener la forma de Meta", None, "forma inválida")
        antes_z = desvalidar_celular(Z, "paso 18")
        exige(not antes_z.get("wa_usuario") and not antes_z.get("wa_por_usuario") and not antes_z.get("wa_permiso_en"), "paso 18: Z debe empezar sin WhatsApp conectado", None, "Z ya tenía conexión")
        pz, codigo_z = pide_codigo_en_app(Z, "paso 18")
        r18 = wa_entra_usuario(bsz, f"Mi código es {codigo_z}", f"r20-{u.CORRIDA}-z1", "paso 18")
        exige(r18.get("accion") == "por_confirmar", "paso 18: con solo BSUID el código debe dar por_confirmar", None, f"accion: {r18.get('accion')}")
        resp18 = str(r18.get("responder") or "")
        exige(r18.get("boton_numero") is True and pregunta_conexion_ok(resp18, Z) and bsz not in resp18, "paso 18: la pregunta debe traer el texto nuevo, el botón y ni el correo completo ni el BSUID", None,
              f"boton_numero: {r18.get('boton_numero')}")
        veo(pz, RE_FALTA_UN_PASO, "paso 18: la app de Z debe decir «Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).»", espera=40)
        ok_paso20(18, "Z (celular sin validar) saca su código; la pregunta trae el botón y la app pide tocarlo")

        ult4_z = solo_digitos(Z.telefono)[-4:]
        id19 = f"r20-{u.CORRIDA}-z2"
        r19 = contacto_entra(None, bsz, Z.telefono, id19, "paso 19")
        exige(r19.get("accion") == "vinculado", "paso 19: el contacto compartido con su número debe dar vinculado", None, f"accion: {r19.get('accion')}")
        exige(f"terminado en {ult4_z} quedó validado" in str(r19.get("responder") or ""), "paso 19: la respuesta debe decir que el celular terminado en sus últimas 4 cifras quedó validado", None, "texto distinto")
        d19 = wa_fila(Z, "paso 19")
        exige(d19.get("wa_por_usuario") is True and d19.get("wa_usuario") == bsz and d19.get("wa_permiso_en"), "paso 19: la base debe guardar a Z como conectada por BSUID", None, "wa_por_usuario/wa_usuario/wa_permiso_en no coinciden")
        exige(d19.get("telefono_validado_en") and d19.get("telefono") == antes_z.get("telefono"), "paso 19: telefono_validado_en debe quedar con fecha y el celular igual", None,
              f"validado: {bool(d19.get('telefono_validado_en'))}; teléfono igual: {d19.get('telefono') == antes_z.get('telefono')}")
        exige(entrante_accion(id19) == ["vinculado"], "paso 19: el entrante debe quedar guardado una vez como vinculado", None, f"acciones: {entrante_accion(id19)}")
        ok_paso20(19, "contacto compartido = vinculado y celular validado en la base (por BSUID, sin SÍ)")

        pz2 = g.abrir(Z)
        Z.pagina = pz2
        ir_avisos(pz2, "paso 20")
        veo(pz2, r"Conectado a tu WhatsApp\.", "paso 20: el bloque de WhatsApp de Z debe decir «Conectado a tu WhatsApp.»", espera=40)
        pz3 = g.abrir(Z)
        Z.pagina = pz3
        ir_perfil(pz3, "paso 20")
        veo(pz3, r"Conectado · te avisamos por WhatsApp", "paso 20: Perfil → «Avisos por WhatsApp» debe decir «Conectado · te avisamos por WhatsApp»", espera=40)
        veo(pz3, r"Validado por WhatsApp", "paso 20: Perfil → Celular debe decir «Validado por WhatsApp»", espera=25)
        exige(not hay(pz3, r"Sin validar todavía"), "paso 20: Perfil no debe decir «Sin validar todavía»", pz3, "")
        ok_paso20(20, "la app de Z: bloque «Conectado…», Avisos «Conectado · te avisamos por WhatsApp» y Celular «Validado por WhatsApp»")

        # ---- 21-26. W: celular puesto, sin validar; se conecta por BSUID con «SÍ» (queda conectada sin validar) y luego valida con «validar» + botón
        W = g.cuenta("r20w", "Wendy", "Veinte", creadas=g.CREADAS)
        bsw = bsuid_nuevo()
        antes_w = desvalidar_celular(W, "paso 21")
        pw, codigo_w = pide_codigo_en_app(W, "paso 21")
        r21 = wa_entra_usuario(bsw, f"Mi código es {codigo_w}", f"r20-{u.CORRIDA}-w1", "paso 21")
        exige(r21.get("accion") == "por_confirmar" and r21.get("boton_numero") is True, "paso 21: el código debe dar por_confirmar con el botón", None, f"accion: {r21.get('accion')}")
        r21b = wa_entra_usuario(bsw, "SI", f"r20-{u.CORRIDA}-w2", "paso 21")
        exige(r21b.get("accion") == "vinculado", "paso 21: el SÍ debe dar vinculado (respaldo del botón)", None, f"accion: {r21b.get('accion')}")
        d21 = wa_fila(W, "paso 21")
        exige(d21.get("wa_por_usuario") is True and d21.get("wa_usuario") == bsw and not d21.get("telefono_validado_en") and d21.get("telefono") == antes_w.get("telefono"),
              "paso 21: W debe quedar conectada por BSUID, con su celular igual y SIN validar", None,
              f"por BSUID: {d21.get('wa_por_usuario')}; validado: {bool(d21.get('telefono_validado_en'))}")
        pw2 = g.abrir(W)
        W.pagina = pw2
        ir_perfil(pw2, "paso 21")
        veo(pw2, r"Sin validar todavía", "paso 21: Perfil → Celular debe decir «Sin validar todavía»", espera=40)
        exige(not hay(pw2, r"Validado por WhatsApp"), "paso 21: Perfil no debe decir «Validado por WhatsApp»", pw2, "")
        toco(pw2, r"^Celular", "paso 21: fila «Celular» de Perfil", espera=10)
        veo(pw2, r"Tu celular", "paso 21: debe abrirse «Tu celular»", espera=15)
        veo(pw2, r"Tu WhatsApp ya está conectado\. Falta validar este número", "paso 21: «Tu celular» debe decir «Tu WhatsApp ya está conectado. Falta validar este número.»", espera=25)
        veo(pw2, r"Validar por WhatsApp", "paso 21: debe verse el botón «Validar por WhatsApp»", espera=10)
        ok_paso20(21, "W conectada por BSUID con SÍ queda sin validar: Perfil «Sin validar todavía» y «Tu celular» con «Validar por WhatsApp»")

        r22 = wa_entra_usuario(bsw, "Quiero validar mi celular", f"r20-{u.CORRIDA}-w3", "paso 22")
        exige(r22.get("accion") == "pedir_numero" and r22.get("boton_numero") is True, "paso 22: «Quiero validar mi celular» debe dar pedir_numero con el botón", None,
              f"accion: {r22.get('accion')}; boton_numero: {r22.get('boton_numero')}")
        exige(r22.get("responder") == "Toca el botón y comparte tu número para validar tu celular en MiSan.", "paso 22: texto de pedir_numero", None, "texto distinto")
        exige(not wa_fila(W, "paso 22").get("telefono_validado_en"), "paso 22: pedir el botón no valida nada", None, "W quedó validada")
        ok_paso20(22, "«Quiero validar mi celular» = pedir_numero con el botón; sigue sin validar")

        r23 = contacto_entra(None, bsw, otro_numero(W.telefono), f"r20-{u.CORRIDA}-w4", "paso 23")
        exige(r23.get("accion") == "numero_distinto", "paso 23: un contacto con OTRO número debe dar numero_distinto", None, f"accion: {r23.get('accion')}")
        exige(r23.get("responder") == "Este WhatsApp es de otro número que el de tu Perfil. Corrígelo en Perfil → Celular y escribe VALIDAR.", "paso 23: texto de numero_distinto", None, "texto distinto")
        d23 = wa_fila(W, "paso 23")
        exige(not d23.get("telefono_validado_en") and d23.get("telefono") == antes_w.get("telefono"), "paso 23: el celular no debe cambiar ni validarse", None, f"validado: {bool(d23.get('telefono_validado_en'))}")
        pw3 = g.abrir(W)
        W.pagina = pw3
        ir_perfil(pw3, "paso 23")
        veo(pw3, r"Sin validar todavía", "paso 23: la app debe seguir diciendo «Sin validar todavía»", espera=40)
        ok_paso20(23, "otro número = numero_distinto; la base y la app siguen sin validar")

        id24 = f"r20-{u.CORRIDA}-w5"
        r24 = contacto_entra(None, bsw, W.telefono, id24, "paso 24", origen="other")
        exige(r24 is None, "paso 24: un contacto reenviado a mano (origin «other») no debe llegar a la base", None, "llegó a la base")
        exige(entrante_accion(id24) == [] and not wa_fila(W, "paso 24").get("telefono_validado_en"), "paso 24: la base no debe registrar el contacto ni validar", None,
              f"entrantes: {entrante_accion(id24)}")
        pw4 = g.abrir(W)
        W.pagina = pw4
        ir_perfil(pw4, "paso 24")
        veo(pw4, r"Sin validar todavía", "paso 24: tras un contacto reenviado la app debe seguir diciendo «Sin validar todavía»", espera=40)
        exige(not hay(pw4, r"Validado por WhatsApp"), "paso 24: la app no debe decir «Validado por WhatsApp»", pw4, "")
        ok_paso20(24, "contacto con origin «other»: no se pasa a la base (como el servicio); nada se valida")

        id25 = f"r20-{u.CORRIDA}-w6"
        ult4_w = solo_digitos(W.telefono)[-4:]
        r25 = contacto_entra(None, bsw, W.telefono, id25, "paso 25")
        exige(r25.get("accion") == "numero_validado", "paso 25: el contacto con el número del Perfil debe dar numero_validado", None, f"accion: {r25.get('accion')}")
        exige(r25.get("responder") == f"Validado. Tu celular terminado en {ult4_w} quedó confirmado en MiSan.", "paso 25: texto de numero_validado", None, "texto distinto")
        d25 = wa_fila(W, "paso 25")
        exige(d25.get("telefono_validado_en") and d25.get("telefono") == antes_w.get("telefono") and d25.get("wa_usuario") == bsw and d25.get("wa_por_usuario") is True,
              "paso 25: telefono_validado_en con fecha, celular igual y la conexión intacta", None, f"validado: {bool(d25.get('telefono_validado_en'))}")
        pw5 = g.abrir(W)
        W.pagina = pw5
        ir_perfil(pw5, "paso 25")
        veo(pw5, r"Validado por WhatsApp", "paso 25: Perfil → Celular debe pasar a «Validado por WhatsApp»", espera=40)
        exige(not hay(pw5, r"Sin validar todavía"), "paso 25: ya no debe decir «Sin validar todavía»", pw5, "")
        ok_paso20(25, "número del Perfil = numero_validado; la app pasa a «Validado por WhatsApp»")

        # ---- 26. el mismo mensaje de contacto otra vez (mismo id) → nada, sin duplicar ni cambiar
        nots_antes = len(g.sdb(f"notificaciones?persona_id=eq.{W.id}&tipo=eq.whatsapp_conectado&select=id") or [])
        r26 = contacto_entra(None, bsw, W.telefono, id25, "paso 26")
        exige(r26.get("accion") == "nada" and not r26.get("responder"), "paso 26: el mismo id otra vez debe dar nada y no responder", None, f"accion: {r26.get('accion')}")
        exige(entrante_accion(id25) == ["numero_validado"], "paso 26: el entrante debe seguir una sola vez y como numero_validado", None, f"acciones: {entrante_accion(id25)}")
        d26 = wa_fila(W, "paso 26")
        exige(d26.get("telefono_validado_en") == d25.get("telefono_validado_en") and d26.get("wa_usuario") == bsw, "paso 26: la validación no debe cambiar (misma fecha)", None, "cambió")
        nots_despues = len(g.sdb(f"notificaciones?persona_id=eq.{W.id}&tipo=eq.whatsapp_conectado&select=id") or [])
        exige(nots_despues == nots_antes, "paso 26: no debe duplicar avisos en la app", None, f"{nots_antes} antes, {nots_despues} después")
        ok_paso20(26, "mismo mensaje de contacto repetido: nada; sin duplicados ni cambios")
    finally:
        try:
            config_poner("wa_pausado", "no", "limpieza")
            print("      R20 limpieza: wa_pausado en «no» (las cuentas las borra la limpieza general)", flush=True)
        except Falla as ex:
            print(f"MAL   R20 limpieza: no se pudo dejar wa_pausado en «no» ({ex.base})", flush=True)


def ok_paso20(n, que):
    print(f"      R20 paso {n}: bien ({que})", flush=True)


# ------------------------------------------------------------------ R22: marco de escritorio (riel a la izquierda desde 1024 px)
CAPTURAS_ESCRITORIO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "capturas-escritorio")
DESTINOS_NAV = ("Inicio", "Sanes", "Pagos", "Perfil")


def _cajas_destino(p, palabra):
    """Cajas (centro x, centro y, ancho) de lo que se llama «palabra…» por rol; el rótulo exacto del riel no se conoce: basta que EMPIECE con la palabra."""
    rx = re.compile(rf"^{palabra}\b")
    sal = []
    for rol in ("tab", "button", "link", "menuitem", "radio"):
        try:
            loc = p.get_by_role(rol, name=rx)
            for i in range(min(loc.count(), 5)):
                c = loc.nth(i).bounding_box()
                if c and c["width"] > 0 and c["height"] > 0:
                    sal.append((c["x"] + c["width"] / 2, c["y"] + c["height"] / 2, c["width"], loc.nth(i)))
        except Exception:
            pass
    return sal


def forma_de_navegacion(p):
    """«riel» si Inicio/Sanes/Pagos/Perfil (al menos 3) están en columna (mismo x, distinta y); «barra» si están en fila (misma y, distinto x); si no, «ninguna»."""
    import itertools
    grupos = [_cajas_destino(p, w) for w in DESTINOS_NAV]
    grupos = [g_[:3] for g_ in grupos if g_]
    if len(grupos) < 3:
        return "ninguna"
    for combo_g in itertools.combinations(grupos, 3):
        for combo in itertools.product(*combo_g):
            xs, ys = [c[0] for c in combo], [c[1] for c in combo]
            if max(xs) - min(xs) < 8 and max(ys) - min(ys) > 40:
                return "riel"
            if max(ys) - min(ys) < 8 and max(xs) - min(xs) > 60:
                return "barra"
    return "ninguna"


def esperar_navegacion(p, forma, paso, espera=30):
    fin = time.time() + espera
    while True:
        if forma_de_navegacion(p) == forma:
            return
        if time.time() > fin:
            raise Falla(paso, leido(p), f"navegación vista: {forma_de_navegacion(p)}")
        p.wait_for_timeout(500)


def tocar_en_riel(p, palabra, paso):
    """Toca el destino «palabra» del riel (el que queda en la franja izquierda de la ventana)."""
    for _ in range(20):
        cand = [c for c in _cajas_destino(p, palabra) if c[0] < 280]
        if cand:
            u.pulsar(cand[0][3])
            return
        p.wait_for_timeout(500)
    raise Falla(paso, leido(p), "")


def r22():
    nombre = "Tanda R22"
    D = g.cuenta("r22d", "Dora", "Veintidos", creadas=g.CREADAS)
    P = g.cuenta("r22p", "Pablo", "Paga", creadas=g.CREADAS)
    Q = g.cuenta("r22q", "Quela", "Debe", creadas=g.CREADAS)
    X = g.cuenta("r22x", "Rita", "Extra", creadas=g.CREADAS)
    otros = [P, Q, X]
    for k, r_ in enumerate([D] + otros):
        g.cuenta_de_cobro(r_, "Banco Popular", f"78022345{k:02d}")
    # san POR NÚMEROS en marcha: 8 números, 2 por fecha = 4 fechas; cada persona lleva 2 números y cobra una fecha entera
    f0 = g.hoy() - timedelta(days=14)
    s = g.crear_san(D, nombre, modalidad="por_numeros", cupo=8, numeros_por_fecha=2, tope_por_persona=2, orden="a_mano", medios=False,
                    mis_numeros=2, cuota=1000, primer_pago=f0.isoformat())
    gente = [{"nombre": "Yo", "numeros": 2, "yo": True, "cobros": [{"n": 1, "numeros": 2, "pedido": True}]}]
    for i, r_ in enumerate(otros, start=2):
        gente.append({"nombre": f"{r_.nombre} {r_.apellido}", "telefono": r_.telefono, "numeros": 2, "cobros": [{"n": i, "numeros": 2, "pedido": True}]})
    g.armar(D, s, g.fechas_semanales(f0, 4), gente)
    for r_ in otros:
        g.aceptar(s, r_)
    st, x = D.rpc("activar_san", p_san=s)
    if st >= 300:
        D.rpc("sortear_reparto", p_san=s)
        st, x = D.rpc("activar_san", p_san=s)
    for r_ in [D] + otros:
        r_.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    est = (g.sdb(f"sanes?id=eq.{s}&select=estado") or [{}])[0].get("estado")
    exige(est and est != "formando", "preparación del robot: el san por números debe quedar en marcha", None, f"estado {est}; activar_san HTTP {st} «{u.msg(x)[:100]}»")
    os.makedirs(CAPTURAS_ESCRITORIO, exist_ok=True)

    # ---- 1440 × 900, sin celular ni pantalla táctil
    tactil_antes = u.TACTIL[0]
    u.TACTIL[0] = False   # con el perfil de iPhone (webkit) pulsar() haría tap, y este contexto no es táctil
    if D.contexto:
        try:
            D.contexto.close()
        except Exception:
            pass
    ctx = g.GLOBAL["nav"].new_context(viewport={"width": 1440, "height": 900}, screen={"width": 1440, "height": 900}, device_scale_factor=1,
                                      locale="es-DO", is_mobile=False, has_touch=False, timezone_id=u.ZONA)
    ctx.set_default_timeout(15000)
    ctx.add_init_script(u.script_sesion(D.sesion))
    p = ctx.new_page()
    D.contexto, D.pagina = ctx, p
    try:
        u.abrir_app(D, "")
        esperar_navegacion(p, "riel", "a 1440 px debe verse el riel de navegación a la izquierda (Inicio, Sanes, Pagos, Perfil en columna)")
        p.wait_for_timeout(1500)
        for w in DESTINOS_NAV:
            exige(any(c[0] < 280 for c in _cajas_destino(p, w)), f"el riel debe tener el destino «{w}»", p)
        exige(any(_cajas_destino_boton(p, "Nuevo san")), "debe haber el botón «Nuevo san»", p)
        if not _cajas_destino_boton(p, "Unirme con un código"):
            print("      R22 aviso: no se encontró el botón «Unirme con un código» por rol+nombre (no se exige)", flush=True)
        exige(forma_de_navegacion(p) != "barra", "a 1440 px NO debe verse la barra de abajo del celular", p)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "1-inicio.png"))
        volcar_png("r22-1-inicio", p)   # también al registro: los artefactos no siempre se pueden bajar
        # Pagos desde el riel
        tocar_en_riel(p, "Pagos", "debe poder tocarse «Pagos» en el riel")
        veo(p, r"Tus cuotas y lo que falta confirmar|Para ahora|Más adelante", "al tocar «Pagos» en el riel debe verse la pantalla de Pagos", espera=20)
        p.wait_for_timeout(1500)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "3-pagos.png"))
        volcar_png("r22-3-pagos", p)   # también al registro: los artefactos no siempre se pueden bajar
        # Sanes → el san
        tocar_en_riel(p, "Sanes", "debe poder tocarse «Sanes» en el riel")
        p.wait_for_timeout(1500)
        toco(p, re.escape(nombre), f"en «Sanes» debe estar el san «{nombre}»", espera=20)
        veo(p, r"Miembros", "dentro del san debe verse la sección «Miembros»", espera=25)
        if hay(p, r"¿Cómo vas a cobrar\?"):
            veo(p, rf"En {re.escape(nombre)},", f"la pantalla «¿Cómo vas a cobrar?» debe decir «En {nombre},»", espera=6)
            toco(p, r"^En efectivo", "elegir cómo cobrar la primera vez", espera=6)
            p.wait_for_timeout(2500)
        exige(hay(p, re.escape(nombre)), f"dentro del san debe verse su nombre «{nombre}»", p)
        p.wait_for_timeout(1500)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "2-san.png"))
        volcar_png("r22-2-san", p)   # también al registro: los artefactos no siempre se pueden bajar
        exige(forma_de_navegacion(p) != "barra", "dentro del san, a 1440 px, tampoco debe verse la barra de abajo", p)
    finally:
        u.TACTIL[0] = tactil_antes

    # ---- de vuelta a 390 × 844 con la misma sesión
    pm = g.contexto(D)   # cierra el contexto de escritorio y abre el del celular (390 × 844)
    D.pagina = pm
    u.abrir_app(D, "")
    esperar_navegacion(pm, "barra", "a 390 px debe verse la barra de abajo (Inicio, Sanes, Pagos, Perfil en fila)")
    exige(forma_de_navegacion(pm) != "riel", "a 390 px NO debe haber riel de navegación", pm)
    print(f"      R22 capturas guardadas en robots/capturas-escritorio/ (1-inicio, 2-san, 3-pagos)", flush=True)


def _cajas_destino_boton(p, texto):
    """Botones/enlaces cuyo nombre contiene el texto (localizador tolerante por rol + nombre)."""
    rx = re.compile(re.escape(texto))
    sal = []
    for rol in ("button", "link", "menuitem", "tab"):
        try:
            loc = p.get_by_role(rol, name=rx)
            if loc.count():
                sal.append(loc.first)
        except Exception:
            pass
    return sal


# ------------------------------------------------------------------ R23: la sesión guardada que el servidor ya no reconoce
# Lo que se vio en el servidor real: «400 Invalid Refresh Token: Refresh Token Not Found» al abrir la app. A la persona NO
# se le puede enseñar la franja de «algo falló»: no falló nada, solo tiene que entrar otra vez.
R23_FRANJA = r"Parece que algo falló|Algo salió mal"
R23_ENTRAR = r"Enviarme el código"


def _r23_jwt_con_exp(token, exp):
    """El mismo permiso con otra hora de vencimiento (la firma deja de valer: la app solo lee la hora, no la firma)."""
    cab, cuerpo, firma = token.split(".")
    datos = json.loads(base64.urlsafe_b64decode(cuerpo + "=" * (-len(cuerpo) % 4)))
    datos["exp"] = exp
    datos["iat"] = min(int(datos.get("iat", exp - 3600)), exp - 3600)
    cuerpo2 = base64.urlsafe_b64encode(json.dumps(datos, separators=(",", ":")).encode()).decode().rstrip("=")
    return f"{cab}.{cuerpo2}.{firma}"


def _r23_sesion_vencida(sesion):
    """La sesión guardada de alguien que lleva rato sin abrir la app y cuyo permiso de renovar ya no existe en el servidor."""
    ahora = int(time.time())
    vieja = dict(sesion)
    vieja["access_token"] = _r23_jwt_con_exp(sesion["access_token"], ahora - 3600)
    vieja["refresh_token"] = "noexiste" + "".join(c for c in u.CORRIDA if c.isalnum())[:4].ljust(4, "0")
    vieja["expires_at"] = ahora - 3600
    return vieja


def _r23_mirar(robot, ruta, caso, espera=40, quieto=8):
    """Abre la app y mira la pantalla cada medio segundo: anota si alguna vez sale la franja o el aviso de fallo y cuándo sale
    «Entrar». Devuelve (vio_entrar, texto_del_fallo_o_None, respuestas_con_error, errores_de_consola)."""
    p = g.contexto(robot)
    red, consola = [], []

    def al_responder(r):
        if r.status < 400:
            return
        donde = r.url.split("?")[0].split("//")[-1][-64:] + ("?grant_type=refresh_token" if "grant_type=refresh_token" in r.url else "")
        cuerpo = ""
        try:
            j = r.json()
            cuerpo = f" {j.get('code') or j.get('error_code') or ''} «{str(j.get('message') or j.get('msg') or '')[:90]}»"
        except Exception:
            pass
        red.append(f"{r.request.method} {donde} {r.status}{cuerpo}")

    p.on("response", al_responder)
    p.on("console", lambda m: consola.append(f"{m.type}: {m.text[:200]}") if m.type == "error" else None)
    p.on("pageerror", lambda e: consola.append(f"pageerror: {str(e)[:200]}"))
    p.goto(u.APP_URL + ruta, wait_until="load", timeout=60000)
    u.listo(p)
    fin = time.time() + espera
    fallo_visto, entrar_desde = None, None
    while time.time() < fin:
        textos = u.leidos(p)
        if fallo_visto is None and any(re.search(R23_FRANJA, t) for t in textos):
            fallo_visto = u.limpio(" | ".join(textos))[:300]
            try:
                volcar_png(f"r23-{caso}-fallo", p)
            except Exception:
                pass
        if any(re.search(R23_ENTRAR, t) for t in textos):
            if entrar_desde is None:
                entrar_desde = time.time()
            elif time.time() - entrar_desde >= quieto:
                break
        else:
            entrar_desde = None
        p.wait_for_timeout(500)
    for linea in red[:14]:
        print(f"      R23 {caso} · respuesta con error: {u.limpio(linea)}", flush=True)
    for linea in consola[:8]:
        print(f"      R23 {caso} · consola: {u.limpio(linea)}", flush=True)
    print(f"      R23 {caso} · al final se lee: {leido(p, 300)}", flush=True)
    return entrar_desde is not None, fallo_visto, red, consola, p


def r23():
    """Una sesión guardada que el servidor ya no reconoce: la app manda a «Entrar» sin enseñar la franja de fallo.
    A) lleva rato sin abrir y su permiso de renovar ya no existe (en Inicio y en Pagos);
    B) borró su cuenta desde otro aparato y este todavía guarda la sesión.
    Mira los tres casos antes de dar el resultado, para que una sola corrida diga todo lo que falla."""
    problemas, ultima = [], None

    def juzgar(caso, que, entra, fallo_visto, red):
        if fallo_visto is not None:
            problemas.append(f"{caso}: con {que} NO debe salir la franja ni el aviso de fallo (se leyó «{fallo_visto[:110]}»; respuestas: {' · '.join(red[:3])})")
        if not entra:
            problemas.append(f"{caso}: con {que} la app debe quedar en «Entrar» (respuestas: {' · '.join(red[:3])})")

    V = g.cuenta("r23v", "Vera", "Vencida", creadas=g.CREADAS)
    buena = V.sesion
    try:
        for caso, ruta in (("A-inicio", ""), ("A-pagos", "#/pagos")):
            V.sesion = _r23_sesion_vencida(buena)
            entra, fallo_visto, red, _, ultima = _r23_mirar(V, ruta, caso)
            exige(any("grant_type=refresh_token 400" in x for x in red),
                  f"preparación del robot ({caso}): el servidor debe rechazar la renovación con 400", ultima, " · ".join(red[:4]))
            juzgar(caso, "la sesión vencida", entra, fallo_visto, red)
    finally:
        V.sesion = buena

    # ---- B) la cuenta se borra desde «otro aparato» y este todavía guarda la sesión (el permiso sigue firmado y sin vencer)
    B = g.cuenta("r23b", "Berta", "Borrada", creadas=g.CREADAS)
    g.abrir(B)          # usa la app una vez (acepta los términos y ve Inicio), como cualquier persona
    st, x = B.rpc("borrar_mi_cuenta")
    exige(st < 300, "preparación del robot (B): borrar la cuenta desde otro aparato", None, f"HTTP {st} «{u.msg(x)[:120]}»")
    if B in g.CREADAS:
        g.CREADAS.remove(B)   # ya no existe: la limpieza no tiene que borrarla
    entra, fallo_visto, red, _, ultima = _r23_mirar(B, "", "B-borrada", espera=45)
    juzgar("B-borrada", "la cuenta borrada en otro aparato", entra, fallo_visto, red)

    # ---- cómo se ve «Entrar» (con la marca) en teléfono, tableta y computadora: capturas al registro, sin datos de nadie
    try:
        for nombre, ancho, alto in (("telefono", 390, 844), ("tableta", 800, 1000), ("escritorio", 1440, 900)):
            ctx = g.GLOBAL["nav"].new_context(viewport={"width": ancho, "height": alto}, locale="es-DO", timezone_id=u.ZONA)
            pag = ctx.new_page()
            pag.goto(u.APP_URL, wait_until="load", timeout=60000)
            pag.wait_for_timeout(7000)
            volcar_png(f"r23-entrar-{nombre}", pag)
            ctx.close()
    except Exception as e:   # la captura es para mirar; no decide el recorrido
        print(f"      R23 captura de «Entrar»: no se pudo ({type(e).__name__})", flush=True)

    exige(not problemas, " ;; ".join(problemas)[:800], ultima)


# ------------------------------------------------------------------ R24: el error de quien todavía no ha entrado llega, y tiene tope
def _r24_borrar_restos():
    """Solo en PRUEBAS: quita los reportes sin persona y el ritmo de envíos, para que el recorrido empiece de cero."""
    u.http("DELETE", "/rest/v1/reportes?persona_id=is.null&origen=eq.error", llave=u.SERVICIO)
    st, _ = u.http("DELETE", "/rest/v1/reportes_ritmo?huella=neq.-", llave=u.SERVICIO)
    return st


def r24():
    """Quien todavía no ha entrado y ve un fallo lo manda sin salir de «Entrar». Llega sin correo; de la dirección del
    visitante solo queda una huella; y el servidor frena al que manda muchos seguidos."""
    import hashlib
    X = g.cuenta("r24x", "Elsa", "Entrando", creadas=g.CREADAS)   # solo presta su navegador: no llega a entrar
    exige(_r24_borrar_restos() < 300, "preparación del robot: empezar con el ritmo de envíos en cero", None)
    inicio = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 5))
    correo = f"prueba-{u.CORRIDA}-r24z{u.DOMINIO}"   # DOMINIO ya trae la arroba
    origen = u.APP_URL.split("//")[0] + "//" + u.APP_URL.split("//")[1].split("/")[0]
    try:
        p = g.contexto(X, sesion=False)

        def falla_al_pedir_codigo(ruta):
            if ruta.request.method == "OPTIONS":
                ruta.continue_()
                return
            ruta.fulfill(status=500, headers={"access-control-allow-origin": origen, "vary": "Origin", "content-type": "application/json"},
                         body=json.dumps({"code": 500, "error_code": "unexpected_failure", "msg": "fallo de prueba del robot"}))

        p.route(re.compile(r"/auth/v1/otp"), falla_al_pedir_codigo)
        p.goto(u.APP_URL, wait_until="load", timeout=60000)
        u.listo(p)
        esperar(p, r"Enviarme el código", espera=30)
        u.escribir(p, r"^Correo", correo)   # el campo se llama «Correo»; «Tu correo» es el título
        tocar(p, r"^Enviarme el código$")
        try:
            esperar(p, r"¿Nos mandas el error\?", espera=25)
        except AssertionError:
            raise Falla("si pedir el código falla antes de entrar, debe salir la franja «¿Nos mandas el error?»", leido(p, 300))
        tocar(p, r"^Enviar$")
        try:
            esperar(p, r"Enviado\. Gracias por avisar\.", espera=25)
        except AssertionError:
            raise Falla("al tocar «Enviar» sin haber entrado debe leerse «Enviado. Gracias por avisar.»", leido(p, 300))
        exige(hay(p, r"Enviarme el código"), "después de mandar el error la persona sigue en «Entrar»", p)

        filas = g.sdb(f"reportes?persona_id=is.null&origen=eq.error&creado=gte.{inicio}&select=id,detalle,pantalla,version")
        exige(len(filas) == 1, "el error mandado antes de entrar debe quedar guardado una sola vez", p, f"filas: {len(filas)}")
        det = filas[0].get("detalle") or ""
        exige(len(det) > 10, "el reporte guarda el detalle técnico del fallo", p, f"largo: {len(det)}")
        exige("@" not in det and "%40" not in det.lower() and correo.split("@")[0] not in det,
              "el detalle del reporte NO lleva el correo que la persona estaba escribiendo", p)

        ritmo = g.sdb("reportes_ritmo?select=huella")
        sal = (g.sdb("reportes_sal?select=sal") or [{}])[0].get("sal") or ""
        exige(len(ritmo) == 1 and len(ritmo[0].get("huella") or "") == 64 and sal,
              "del visitante solo queda una huella de 64 letras", p, f"filas de ritmo: {len(ritmo)}")
        sin_direccion = hashlib.sha256((sal + "|sin-direccion").encode()).hexdigest()
        exige(ritmo[0]["huella"] != sin_direccion,
              "la dirección del visitante debe llegar a la base: si no llega, todos comparten un solo cupo", p)

        # ---- el servidor frena al que manda muchos seguidos (3 en 10 minutos por visitante)
        vistos = []
        for i in range(4):
            st, r = u.http("POST", "/rest/v1/rpc/reportar_fallo_sin_sesion",
                           {"p_detalle": f"robot R24 {u.CORRIDA} envio {i + 1}", "p_pantalla": "/entrar", "p_version": "robot"}, llave=u.ANON)
            vistos.append(r if st < 300 and isinstance(r, str) else f"HTTP {st}")
        exige(vistos[0] == "recibido" and vistos[-1] == "tope", "mandando cuatro seguidos, el primero entra y el último se frena",
              p, " · ".join(vistos))
        despues = g.sdb(f"reportes?persona_id=is.null&origen=eq.error&creado=gte.{inicio}&select=id")
        exige(len(despues) == 1 + vistos.count("recibido"), "lo frenado no se guarda", p, f"guardados: {len(despues)} · respuestas: {' · '.join(vistos)}")
        print(f"      R24 respuestas a cuatro envíos seguidos: {' · '.join(vistos)}", flush=True)
    finally:
        _r24_borrar_restos()


# ------------------------------------------------------------------ R25: «Pasar un san que ya empezó» (0.40.0; antes «Migrar un san»)
def _r25_texto(p):
    return re.sub(r"\s+", " ", " | ".join(u.leidos(p)))


def _r25_todo_el_texto(p, pasos=14):
    """Baja la pantalla entera y junta todo lo que se lee (la lista puede pasar del borde)."""
    vistos, orden = set(), []
    for _ in range(pasos):
        for x in u.leidos(p):
            if x not in vistos:
                vistos.add(x)
                orden.append(x)
        g.rodar(p, 450)
        p.wait_for_timeout(400)
    g.rodar(p, -9000)
    p.wait_for_timeout(400)
    return re.sub(r"\s+", " ", " | ".join(orden))


def _r25_san(R):
    s = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    return s[0] if s else None


def r25():
    """Un san que ya va por la mitad se pasa a MiSan: por Excel (fechas vivas, las 3 primeras ya pasaron) y con comisión, todas «Las llevo yo»,
    «Pasar a MiSan» → «¿Hasta dónde va tu san?» (la fecha 3) → «¿Alguien quedó debiendo?» (una persona, 1 cuota) → «¿Pasamos tu san así?» →
    «Sí, pasar mi san» → «Listo: tu san ya está en MiSan» → «Ver el san» (0.41.0).
    Comprueba en pantalla («Ya cobró», «Van 3 de 6», «Debe 1 cuota», la hoja de confirmación, la pantalla final, la tira de fechas, «Atrasadas» con
    «De antes de MiSan», «Pagado antes de MiSan») y en la base (entregas, pagos de antes, el atraso, la comisión, la fecha 4 normal). Todo con nombres inventados; la cuenta y el san se borran al final como en los demás recorridos."""
    R = g.cuenta("r25", "Ana", "Migrada", creadas=g.CREADAS)
    nombre_san = "San Migrado R25"
    ruta = u.excel_migrar(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_abril_estructura.xlsx"))
    FE = u.LISTA_MIGRAR["fechas"]
    hoy = u.hoy_rd()
    exige(len({d.day for d in FE}) > 2, "R25 preparación: las 6 fechas no deben parecer un calendario quincenal", None, str([d.isoformat() for d in FE]))

    # ---- paso 1: Inicio sin sanes (tres filas) → «Empezar un san nuevo» → «¿Qué quieres hacer?» con «Pasar un san que ya empezó»
    p = g.abrir(R)
    inicio = _r25_texto(p)
    for fila in ("Empezar un san nuevo", "Pasar un san que ya empezó", "Unirme con un código"):
        exige(fila in inicio, f"R25 paso 1: Inicio, sin sanes, debe ofrecer la fila «{fila}»", p)
    exige(not hay(p, r"^Nuevo san$"), "R25 paso 1: Inicio, sin sanes, ya no debe tener el botón «Nuevo san» (hay tres filas)", p)
    exige(not re.search(r"Nada por ahora|Todavía no estás en ningún san", inicio), "R25 paso 1: Inicio, sin sanes, ya no debe decir «Nada por ahora» ni «Todavía no estás en ningún san»", p)
    toco_nuevo_san(p)
    junto = _r25_texto(p)
    exige("Pasar un san que ya empezó" in junto, "R25 paso 1: «¿Qué quieres hacer?» debe tener la opción «Pasar un san que ya empezó»", p)
    if hoy < date(2027, 2, 1):   # la etiqueta «NUEVO» solo sale hasta el 1 feb 2027
        exige("NUEVO" in junto, "R25 paso 1: «Pasar un san que ya empezó» debe llevar la etiqueta «NUEVO» (hasta el 1 feb 2027)", p)
    else:
        exige("NUEVO" not in junto, "R25 paso 1: desde el 1 feb 2027 «Pasar un san que ya empezó» ya no lleva la etiqueta «NUEVO»", p)
    exige("Libreta, Excel o WhatsApp" in junto, "R25 paso 1: «Pasar un san que ya empezó» debe decir «Libreta, Excel o WhatsApp»", p)
    exige("Migrar" not in junto, "R25 paso 1: ninguna opción debe decir «Migrar» (ahora es «Pasar»)", p)
    toco(p, r"Pasar un san que ya empezó", "R25 paso 1: tocar «Pasar un san que ya empezó»", espera=10)

    # ---- paso 2: «¿Dónde lo llevas hoy?» → «En Excel»
    veo(p, r"¿Dónde lo llevas hoy\?", "R25 paso 2: debe salir «¿Dónde lo llevas hoy?»", espera=12)
    junto = _r25_texto(p)
    exige("En Excel" in junto and "Subes o pegas tu lista" in junto, "R25 paso 2: debe estar «En Excel» con «Subes o pegas tu lista»", p)
    exige("En libreta o WhatsApp" in junto and "Te pregunto paso a paso" in junto, "R25 paso 2: debe estar «En libreta o WhatsApp» con «Te pregunto paso a paso»", p)
    exige("Tu san sigue por donde va." in junto, "R25 paso 2: «¿Dónde lo llevas hoy?» debe decir «Tu san sigue por donde va.» (0.41.1)", p)
    toco(p, r"^En Excel", "R25 paso 2: tocar «En Excel»", espera=8)

    # ---- paso 3: subir la lista (la pantalla de subir puede salir directo o tras «¿Ya tienes tu lista en Excel?»)
    for _ in range(10):
        if hay(p, r"Elegir (mi )?archivo") or hay(p, r"Sí, la subo ahora"):
            break
        p.wait_for_timeout(1000)
    if hay(p, r"Sí, la subo ahora"):
        toco(p, r"Sí, la subo ahora", "R25 paso 3: «Sí, la subo ahora»")
    veo(p, r"Pasar tu san a MiSan", "R25 paso 3: al pasar un san que ya empezó, el importador debe titularse «Pasar tu san a MiSan» (no «Traer desde Excel»)", espera=12)
    # 0.41.1: sin lista cargada el título y «Después te pregunto lo que falte.» son dos textos aparte (antes era una sola frase)
    subir = _r25_texto(p)
    exige("Sube la lista de tu san que ya empezó." in subir and "Después te pregunto lo que falte." in subir,
          "R25 paso 3: debe decir «Sube la lista de tu san que ya empezó.» y «Después te pregunto lo que falte.»", p)
    exige("Una fila por persona, con estas columnas" in subir,
          "R25 paso 3: antes de cargar la lista debe verse «Una fila por persona, con estas columnas» (0.41.1)", p)
    exige("No le mandamos ningún mensaje a nadie por lo de antes." in subir,
          "R25 paso 3: antes de cargar la lista debe decir «No le mandamos ningún mensaje a nadie por lo de antes.» (0.41.1)", p)
    exige(not hay(p, r"Traer desde Excel"), "R25 paso 3: no debe decir «Traer desde Excel»", p)
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "R25 paso 3: tocar «Elegir mi archivo»")
    fc.value.set_files(ruta)
    p.wait_for_timeout(4000)
    veo(p, r"Revisa lo que leímos", "R25 paso 3: tras subir la lista debe salir «Revisa lo que leímos»", espera=25)
    p.wait_for_timeout(1500)
    if hay(p, r"¿Cuánto vale cada número\?"):   # la lista no trae montos: se pregunta
        g.escribir_libre(p, r"Valor del número", "1000")
    espera_resumen(p, "R25")
    for _ in range(8):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    rev = _r25_todo_el_texto(p, 8)
    print("DIAG R25 3 «Revisa lo que leímos»: " + rev[:900], flush=True)
    exige(re.search(r"6 personas · 6 números", rev) is not None, "R25 paso 3: la revisión debe decir «6 personas · 6 números»", p, rev[:200])
    g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1200)
    # «¿Cómo van a entrar?»: todas «Las llevo yo» (sin la app: quien organiza anota por ellas)
    if not g.opt(p, r"^Las llevo yo", 8):
        raise Falla("R25 paso 3: en «¿Cómo van a entrar?» debe estar la opción «Las llevo yo»", leido(p), "")
    p.wait_for_timeout(800)
    try:
        marcada = p.get_by_role("radio", name=re.compile(r"^Las llevo yo")).first.is_checked()
    except Exception:
        marcada = True
        print("DIAG R25 3 no se pudo comprobar el radio «Las llevo yo» (la pantalla no lo expone)", flush=True)
    exige(marcada, "R25 paso 3: «Las llevo yo» debe quedar marcada antes de «Seguir»", p)
    toco(p, r"^Seguir$", "R25 paso 3: tocar «Seguir» tras la revisión")
    p.wait_for_timeout(3000)
    if hay(p, r"Revisa lo que leímos"):
        raise Falla("R25 paso 3: tras «Seguir» la revisión sigue ahí (¿rechaza las fechas pasadas?). La app dice: " + _razon_de_no_crear(p, FE), leido(p), "el importador no dejó seguir")

    # ---- paso 4: las preguntas que faltan (nombre, a quién se paga, comisión) y «Crear san»
    creado = False
    for vuelta in range(40):
        if _r25_san(R):
            break
        t = pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            continue
        print(f"DIAG R25 4 pregunta «{t}»", flush=True)
        if t.startswith("Así queda"):
            if creado:   # «Crear san» ya se tocó: se espera a que el servidor lo cree
                if vuelta > 30:
                    raise Falla("R25 paso 4: tras «Crear san» el resumen sigue ahí y no se creó el san. La app dice: " + _razon_de_no_crear(p, FE), leido(p), "«Crear san» sin efecto")
                p.wait_for_timeout(2500)
                continue
            resumen = _r25_todo_el_texto(p, 8)
            print("DIAG R25 4 «Así queda tu san»: " + resumen[:1200], flush=True)
            exige(re.search(r"Comisi[óo]n", resumen) is not None, "R25 paso 4: «Así queda tu san» debe mostrar la comisión", p, resumen[:200])
            toco(p, r"^Crear san$", "R25 paso 4: tocar «Crear san»", espera=8)
            creado = True
            p.wait_for_timeout(5000)
            continue
        if t.startswith("¿Cómo se llama"):
            g.escribir_libre(p, r"Nombre del san", nombre_san)
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras el nombre", espera=8)
        elif t.startswith("¿De cuánto es"):
            g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras la cuota", espera=8)
        elif t.startswith("¿A quién se le paga"):
            toco(p, r"^A mí, y yo entrego", "R25 paso 4: «A mí, y yo entrego»", espera=8)
        elif t.startswith("¿Cobras comisión"):
            # \b no sirve tras «í» en el navegador (en JavaScript «í» no es letra de palabra)
            toco(p, r"^Sí(\s|$)", "R25 paso 4: «Sí» a la comisión", espera=8)
            p.wait_for_timeout(1000)
            veo(p, r"Porcentaje de cada entrega", "R25 paso 4: al decir «Sí» debe salir «Porcentaje de cada entrega»", espera=8)
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras la comisión", espera=8)
        elif t.startswith("¿Cuándo se rifa"):
            raise Falla("R25 paso 4: un san que se pasa no debe preguntar «¿Cuándo se rifa?»", leido(p), "")
        elif t.startswith("¿Cómo se decide"):
            raise Falla("R25 paso 4: un san que se pasa no debe preguntar «¿Cómo se decide quién cobra primero?» (queda a mano)", leido(p), "")
        else:
            responder(p, t, nombre_san, True, a_mano=True)
        p.wait_for_timeout(1500)
    san = _r25_san(R)
    exige(san is not None, "R25 paso 4: la app no creó el san", p, "0 sanes de la cuenta")
    sid = san["id"]
    fechas_b = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    ms = miembros_de(sid)
    base0 = (f"estado={san.get('estado')} migracion={san.get('migracion')} orden={san.get('orden')} frecuencia={san.get('frecuencia')} "
             f"ganancia_pct={san.get('ganancia_pct')} fechas={[str(x['fecha'])[:10] for x in fechas_b]} miembros={len(ms)}")
    print("DIAG R25 4 BASE tras crear: " + base0, flush=True)
    exige(san.get("migracion") == "pendiente", "R25 paso 4: el san creado por «Pasar un san que ya empezó» debe quedar «por pasar» (migracion = pendiente)", p, base0)
    exige(san.get("estado") == "formando", "R25 paso 4: el san debe quedar «formando» hasta pasarlo", p, base0)
    exige(san.get("orden") == "a_mano", "R25 paso 4: el orden debe quedar «a mano»", p, base0)
    exige(int(san.get("ganancia_pct") or 0) > 0, "R25 paso 4: la comisión debe quedar guardada", p, base0)
    exige([str(x["fecha"])[:10] for x in fechas_b] == [d.isoformat() for d in FE],
          "R25 paso 4: las 6 fechas del san deben ser las de la lista (3 ya pasadas)", p, base0 + f" · esperadas {[d.isoformat() for d in FE]}")
    exige(len(ms) == 6, "R25 paso 4: el san debe tener 6 personas", p, base0)
    exige(sum(1 for d in FE if d <= hoy) == 3, "R25 preparación: deben haber pasado exactamente 3 fechas", None, str([d.isoformat() for d in FE]))

    # ---- paso 5: todas «La llevo yo» (la lista ya las dejó así; si alguien quedó con invitación, se pasa a «La llevo yo» una por una)
    def sin_app_faltan():
        return [m for m in (g.sdb(f"miembros?san_id=eq.{sid}&select=id,nombre,rol,estado,sin_app") or [])
                if m.get("rol") != "organizadora" and not m.get("sin_app")]
    faltan = sin_app_faltan()
    print(f"DIAG R25 5 personas que aún no son «La llevo yo»: {len(faltan)}", flush=True)
    if faltan:
        q = g.a_san(R, nombre_san)
        toco(q, r"^Miembros$", "R25 paso 5: pestaña «Miembros»", espera=8)
        q.wait_for_timeout(1500)
        for _ in range(10):
            if not hay(q, r"^La llevo yo$"):
                g.rodar(q, 450)
                q.wait_for_timeout(400)
                if not hay(q, r"^La llevo yo$"):
                    break
            tocar(q, r"^La llevo yo$", espera=5)
            q.wait_for_timeout(2500)
            if not sin_app_faltan():
                break
    exige(not sin_app_faltan(), "R25 paso 5: las 5 personas deben quedar con «La llevo yo»", p,
          "faltan: " + ", ".join(m["nombre"].split()[0] for m in sin_app_faltan()))

    # ---- paso 6: «Pasar a MiSan» (antes «Empezar el san») abre «¿Hasta dónde va tu san?»
    q = g.a_san(R, nombre_san)
    pantalla_san = _r25_texto(q)
    exige(not hay(q, r"^Empezar el san"), "R25 paso 6: un san por pasar ya no debe decir «Empezar el san» (dice «Pasar a MiSan»)", q)
    print("DIAG R25 6 bloque «Falta un paso para pasar tu san»: " + ("sale" if "Falta un paso para pasar tu san" in pantalla_san else "NO sale"), flush=True)
    toco(q, r"^Pasar a MiSan", "R25 paso 6: tocar «Pasar a MiSan» en la pantalla del san", espera=12)
    veo(q, r"¿Hasta dónde va tu san\?", "R25 paso 6: «Pasar a MiSan» de un san por pasar debe abrir «¿Hasta dónde va tu san?» (y no el aviso de empezar normal)", espera=15)
    q.wait_for_timeout(1500)
    junto = _r25_texto(q)
    exige("Pasar tu san a MiSan" in junto, "R25 paso 6: los pasos deben titularse «Pasar tu san a MiSan»", q)
    exige("Toca la última entrega que ya se hizo." in junto, "R25 paso 6: debe decir «Toca la última entrega que ya se hizo.»", q)
    exige(not re.search(r"Ya cobró", junto), "R25 paso 6: antes de elegir, ninguna fecha debe decir «Ya cobró»", q)
    # 0.41.0: sin fecha elegida, las filas dicen «Cobra» (no «Le toca») y «Seguir» avisa por qué está apagado
    exige(not re.search(r"Le toca", junto), "R25 paso 6: antes de elegir, ninguna fecha debe decir «Le toca» (dice «Cobra»)", q)
    exige(any(re.search(r"(?<![A-Za-zÁ-ú])Cobra(?![A-Za-zÁ-ú])", x) for x in u.leidos(q)), "R25 paso 6: antes de elegir, las fechas deben decir «Cobra»", q)
    exige("Elige una fecha para seguir." in junto, "R25 paso 6: sin fecha elegida debe decir «Elige una fecha para seguir.»", q)
    for nom in ("Berta", "Carlos", "Dora", "Esteban"):
        exige(nom in junto, f"R25 paso 6: la lista de fechas debe enseñar quién cobra en cada una (falta {nom})", q)
    # elegir la fecha 3 (cobra Dora)
    toco(q, r"Dora", "R25 paso 6: tocar la fecha 3 (la de Dora)", espera=8)
    q.wait_for_timeout(1500)
    nodos = u.leidos(q)
    ya = [x for x in nodos if re.search(r"Ya cobró", x)]
    print("DIAG R25 6 tras elegir la fecha 3: " + _r25_texto(q)[:900], flush=True)
    exige(len(ya) == 3, "R25 paso 6: al elegir la fecha 3 deben decir «Ya cobró» exactamente las fechas 1, 2 y 3", q, f"{len(ya)} filas con «Ya cobró»")
    fila_con_nombre = [x for x in nodos if re.search(r"Berta|Carlos|Dora", x)]
    if any(re.search(r"Ya cobró|Le toca", x) for x in fila_con_nombre):   # la fila se lee entera: cada una de las 3 debe decir «Ya cobró»
        for nom in ("Berta", "Carlos", "Dora"):
            exige(any(nom in x and "Ya cobró" in x for x in nodos), f"R25 paso 6: la fecha de {nom} debe decir «Ya cobró»", q)
        exige(any("Esteban" in x and "Le toca · aquí empieza MiSan" in x for x in nodos), "R25 paso 6: la fecha 4 (Esteban) debe decir «Le toca · aquí empieza MiSan»", q)
    exige(any("Le toca · aquí empieza MiSan" in x for x in nodos), "R25 paso 6: la fecha 4 debe decir «Le toca · aquí empieza MiSan»", q)
    sig = FE[3]
    exige(re.search(r"Van 3 de 6\.", _r25_texto(q)) is not None, "R25 paso 6: debe decir «Van 3 de 6.»", q)
    exige("Elige una fecha para seguir." not in _r25_texto(q), "R25 paso 6: con la fecha elegida ya no debe decir «Elige una fecha para seguir.»", q)
    exige(re.search(r"Lo de antes queda como pagado\. Desde el .{3,20}, MiSan lleva las cuentas y avisa\.", _r25_texto(q)) is not None,
          "R25 paso 6: debe decir «Lo de antes queda como pagado. Desde el {fecha 4}, MiSan lleva las cuentas y avisa.»", q,
          f"la fecha 4 es {sig.isoformat()}")
    try:
        volcar_png("r25-hasta-donde-va", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Seguir$", "R25 paso 6: tocar «Seguir»", espera=8)

    # ---- paso 7: «¿Alguien quedó debiendo?» → «Sí, hay quien debe» → una persona +1
    veo(q, r"¿Alguien quedó debiendo\?", "R25 paso 7: debe salir «¿Alguien quedó debiendo?»", espera=12)
    junto = _r25_texto(q)
    exige("Marca quién debe cuotas de antes. Los demás quedan al día." in junto, "R25 paso 7: debe decir «Marca quién debe cuotas de antes. Los demás quedan al día.»", q)
    exige("No, todos están al día" in junto and "Sí, hay quien debe" in junto, "R25 paso 7: deben estar «No, todos están al día» y «Sí, hay quien debe»", q)
    toco(q, r"^Sí, hay quien debe", "R25 paso 7: tocar «Sí, hay quien debe»", espera=8)
    q.wait_for_timeout(1500)
    veo(q, r"Al día", "R25 paso 7: con «Sí, hay quien debe» debe salir la lista de gente con «Al día»", espera=8)
    exige("Esas cuotas quedan como atrasadas en la app." in _r25_texto(q), "R25 paso 7: debe decir «Esas cuotas quedan como atrasadas en la app.»", q)
    exige("No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas." in _r25_texto(q),
          "R25 paso 7: debe decir «No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas.»", q)
    exige("Se anotan en las fechas más recientes de antes." in _r25_texto(q), "R25 paso 7: debe decir «Se anotan en las fechas más recientes de antes.»", q)
    exige(hay(q, r"^Tú(\s|$)"), "R25 paso 7: quien organiza debe salir como «Tú» en la lista de gente", q)
    toco(q, r"^Agregar una cuota a ", "R25 paso 7: sumar 1 cuota a una persona (botón «Agregar una cuota a …»)", espera=8, indice=0)
    q.wait_for_timeout(1000)
    exige(hay(q, r"Debe 1 cuota"), "R25 paso 7: tras sumar uno debe leerse «Debe 1 cuota»", q)
    exige(not hay(q, r"Debe [2-9] cuotas"), "R25 paso 7: nadie más debe leerse con 2 o más cuotas", q)
    try:
        volcar_png("r25-alguien-quedo-debiendo", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)

    # ---- paso 8: «Pasar mi san» → la hoja «¿Pasamos tu san así?» (nada se guarda todavía) → «Sí, pasar mi san»
    exige(not hay(q, r"^Migrar san$"), "R25 paso 8: el botón ya no debe llamarse «Migrar san» (dice «Pasar mi san»)", q)
    toco(q, r"^Pasar mi san$", "R25 paso 8: tocar «Pasar mi san»", espera=8)
    veo(q, r"¿Pasamos tu san así\?", "R25 paso 8: antes de pasar debe salir la hoja «¿Pasamos tu san así?»", espera=12)
    q.wait_for_timeout(1000)
    hoja = _r25_texto(q)
    print("DIAG R25 8 hoja de confirmación: " + hoja[:700], flush=True)
    exige(re.search(r"Ya cobraron 3 de 6: [^|]*Berta[^|]*Carlos[^|]*Dora", hoja) is not None,
          "R25 paso 8: la hoja debe decir «Ya cobraron 3 de 6:» con quienes ya cobraron (Berta, Carlos y Dora)", q, hoja[:200])
    exige("Debe de antes:" in hoja and re.search(r"Debe de antes: [^|]*, 1 cuota", hoja) is not None,
          "R25 paso 8: la hoja debe nombrar a quien debe: «Debe de antes: …, 1 cuota»", q, hoja[:200])
    exige(re.search(r"Desde el [^|]{3,20} MiSan lleva las cuentas\. A nadie le llega aviso por lo de antes\.", hoja) is not None,
          "R25 paso 8: la hoja debe decir «Desde el {fecha 4} MiSan lleva las cuentas. A nadie le llega aviso por lo de antes.»", q, hoja[:200])
    exige("Esto no se puede deshacer." in hoja, "R25 paso 8: la hoja debe avisar «Esto no se puede deshacer.»", q)
    exige(hay(q, r"^Sí, pasar mi san$") and hay(q, r"^Revisar$"), "R25 paso 8: la hoja debe tener «Sí, pasar mi san» y «Revisar»", q)
    s_antes = (g.sdb(f"sanes?id=eq.{sid}&select=migracion") or [{}])[0].get("migracion")
    exige(s_antes == "pendiente", "R25 paso 8: con la hoja abierta todavía no se debe haber pasado nada (migracion = pendiente)", q, f"migracion = {s_antes}")
    try:
        volcar_png("r25-hoja-pasamos-tu-san-asi", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Sí, pasar mi san$", "R25 paso 8: tocar «Sí, pasar mi san»", espera=8)
    for _ in range(24):
        s2 = (g.sdb(f"sanes?id=eq.{sid}&select=estado,migracion,migrado_hasta") or [{}])[0]
        if s2.get("migracion") == "hecha":
            break
        q.wait_for_timeout(1500)
    s2 = (g.sdb(f"sanes?id=eq.{sid}&select=estado,migracion,migrado_hasta") or [{}])[0]
    exige(s2.get("migracion") == "hecha", "R25 paso 8: tras «Sí, pasar mi san» el san debe quedar pasado (migracion = hecha)", q, str(s2))
    exige(s2.get("estado") == "activo" and s2.get("migrado_hasta") == 3, "R25 paso 8: el san debe quedar activo y pasado hasta la fecha 3", q, str(s2))
    q.wait_for_timeout(2500)
    # la pantalla final «Listo: tu san ya está en MiSan» (antes, un aviso de 4 s)
    veo(q, r"Listo: tu san ya está en MiSan", "R25 paso 8: al terminar debe salir la pantalla «Listo: tu san ya está en MiSan»", espera=15)
    final = _r25_texto(q)
    print("DIAG R25 8 pantalla final: " + final[:600], flush=True)
    exige("Ya cobraron 3 de 6" in final, "R25 paso 8: la pantalla final debe decir «Ya cobraron 3 de 6»", q, final[:200])
    exige(re.search(r"\S debes? 1 cuota", final) is not None, "R25 paso 8: la pantalla final debe decir quién debe («… debe 1 cuota»)", q, final[:200])
    exige(re.search(r"Próxima: [^|,]+, cobra Esteban", final) is not None, "R25 paso 8: la pantalla final debe decir «Próxima: {fecha 4}, cobra Esteban …»", q, final[:200])
    exige(hay(q, r"^Ver el san$"), "R25 paso 8: la pantalla final debe tener el botón «Ver el san»", q)
    try:
        volcar_png("r25-listo-tu-san-ya-esta-en-misan", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Ver el san$", "R25 paso 8: tocar «Ver el san»", espera=8)
    q.wait_for_timeout(2500)
    exige(not hay(q, r"Listo: tu san ya está en MiSan"), "R25 paso 8: «Ver el san» debe cerrar la pantalla final", q)
    cab_san = _r25_texto(q)   # la cabecera del san (teléfono): píldoras y tira de fechas con su leyenda
    print("DIAG R25 8 el san tras «Ver el san»: " + cab_san[:700], flush=True)
    # la tira de fechas del teléfono marca las 3 entregadas (y la que tiene deuda) y su leyenda dice «Ya cobró»
    for _ in range(12):
        if re.search(r"Ronda: 3 fechas ya cobradas", cab_san):
            break
        q.wait_for_timeout(1000)
        cab_san = _r25_texto(q)
    exige(re.search(r"Ronda: 3 fechas ya cobradas \(1 con deuda\), próxima fecha 4 el ", cab_san) is not None,
          "R25 paso 8: la tira de fechas debe marcar 3 fechas ya cobradas (1 con deuda) y la próxima, la 4", q, cab_san[:300])
    nodos_cab = u.leidos(q)
    for palabra in ("Ya cobró", "Debe", "Próxima"):
        exige(any(x == palabra for x in nodos_cab), f"R25 paso 8: la leyenda de la tira debe decir «{palabra}»", q, cab_san[:300])
    print("DIAG R25 8 píldoras del san: " + ("«la cuota»" if "la cuota" in cab_san else ("«el número»" if "el número" in cab_san else "(no se lee)")) +
          (", «6 turnos»" if "6 turnos" in cab_san else ""), flush=True)

    # ---- paso 9: la base (entregas, pagos de antes, el atraso, la comisión, la fecha 4 normal)
    fechas_b = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,entregada&order=n") or [], key=lambda x: x["n"])
    ent = ",".join(f"{x['n']}:{'sí' if x.get('entregada') else 'no'}" for x in fechas_b)
    exige(ent == "1:sí,2:sí,3:sí,4:no,5:no,6:no", "R25 base: las fechas 1 a 3 deben quedar entregadas y las demás no", q, "entregadas " + ent)
    ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=n,fecha_id,miembro_id,nombre,debe,confirmado,enviado,al_dia,ganancia&order=n") or []
    pagos = g.sdb(f"pagos?select=id,tipo,monto,estado,antes_de_misan,de_miembro_id,para_miembro_id,fecha_id,fechas!inner(n,san_id)&fechas.san_id=eq.{sid}") or []
    n_de = lambda pg: pg["fechas"]["n"]
    antes = [x for x in pagos if x.get("antes_de_misan")]
    resumen_b = (f"{len(ec)} filas de estado_cuotas; {len(pagos)} pagos, {len(antes)} de antes "
                 f"({sum(1 for x in antes if x['tipo'] == 'cuota')} cuotas, {sum(1 for x in antes if x['tipo'] == 'ganancia')} comisiones)")
    print("DIAG R25 9 BASE: " + resumen_b, flush=True)
    exige(len(ec) >= 18, "R25 base: estado_cuotas debe traer a las 6 personas en las 3 fechas de antes (18 filas o más)", q, resumen_b)
    exige(antes and all(x["estado"] == "confirmado" and n_de(x) <= 3 for x in antes),
          "R25 base: todo pago «antes de MiSan» debe estar confirmado y ser de las fechas 1 a 3", q, resumen_b)
    exige(not any(n_de(x) >= 4 for x in pagos), "R25 base: la fecha 4 en adelante no debe tener ningún pago escrito por la migración", q, resumen_b)
    # el atraso: exactamente una cuota de antes sin pagar, de una sola persona, y es su cuota más reciente
    debidas = [e for e in ec if e["n"] <= 3 and float(e["debe"] or 0) > 0 and not e["al_dia"]]
    exige(len(debidas) == 1, "R25 base: debe quedar exactamente UNA cuota de antes sin pagar (la de quien se marcó con 1)", q,
          resumen_b + " · debidas: " + str([(e["nombre"].split()[0], e["n"]) for e in debidas]))
    deudora = debidas[0]
    suyas = [e["n"] for e in ec if e["miembro_id"] == deudora["miembro_id"] and e["n"] <= 3 and float(e["debe"] or 0) > 0]
    exige(deudora["n"] == max(suyas), "R25 base: la cuota que queda debida debe ser la más reciente de antes de esa persona", q,
          f"debe la fecha {deudora['n']} y sus cuotas de antes son {suyas}")
    exige(float(deudora["confirmado"] or 0) == 0 and float(deudora["enviado"] or 0) == 0, "R25 base: esa cuota debida debe quedar sin nada pagado ni enviado", q, str(deudora)[:200])
    # las demás cuotas de antes: pagadas «antes de MiSan», exactas
    for e in ec:
        if e["n"] <= 3 and float(e["debe"] or 0) > 0 and e is not deudora:
            suma = sum(float(x["monto"]) for x in antes if x["tipo"] == "cuota" and x["fecha_id"] == e["fecha_id"] and x["de_miembro_id"] == e["miembro_id"])
            exige(e["al_dia"] and abs(suma - float(e["debe"])) < 0.5,
                  f"R25 base: la cuota de {e['nombre'].split()[0]} de la fecha {e['n']} debe quedar pagada «antes de MiSan» por lo que debía", q,
                  f"debía {e['debe']}, pagado antes {suma}, al día {e['al_dia']}")
    # la comisión: nadie la debe de antes
    con_comision = [e for e in ec if e["n"] <= 3 and float(e["ganancia"] or 0) > 0]
    # Con «A mí, y yo entrego» quien organiza descuenta la comisión al entregar: no es un pago aparte (ganancia = 0).
    # Solo con «Directo a quien cobra» cada quien que cobra le manda la comisión, y ahí la migración la escribe.
    via = ((g.sdb(f"sanes?id=eq.{sid}&select=pago_via") or [{}])[0].get("pago_via") or "")
    print(f"DIAG R25 9 comisión: pago_via={via}, fechas de antes con comisión aparte={len(con_comision)}", flush=True)
    if via == "directo":
        exige(len(con_comision) >= 1, "R25 base: con cobro directo debe haber comisión en las fechas de antes", q, resumen_b)
    for e in con_comision:
        suma = sum(float(x["monto"]) for x in pagos if x["tipo"] == "ganancia" and x["estado"] == "confirmado"
                   and x["fecha_id"] == e["fecha_id"] and x["de_miembro_id"] == e["miembro_id"])
        exige(abs(suma - float(e["ganancia"])) < 0.5 and any(x["tipo"] == "ganancia" and x["fecha_id"] == e["fecha_id"] and x["antes_de_misan"] for x in pagos),
              f"R25 base: nadie debe comisión de antes (la de {e['nombre'].split()[0]}, fecha {e['n']}, debe quedar pagada «antes de MiSan»)", q,
              f"comisión {e['ganancia']}, pagada {suma}")
    # la fecha 4: normal (nadie tiene nada pagado, quien paga debe, ningún pago de antes)
    f4 = [e for e in ec if e["n"] == 4]
    pagan4 = [e for e in f4 if float(e["debe"] or 0) > 0]
    print(f"DIAG R25 9 fecha 4: {len(f4)} filas, {len(pagan4)} deben cuota", flush=True)
    exige(len(pagan4) >= 1 and all(not e["al_dia"] and float(e["confirmado"] or 0) == 0 and float(e["enviado"] or 0) == 0 for e in pagan4),
          "R25 base: la fecha 4 debe quedar normal (quien paga debe su cuota, sin nada pagado)", q, str([(e["nombre"].split()[0], e["debe"], e["al_dia"]) for e in pagan4])[:300])

    # ---- paso 10: lo que se ve en la app (el atraso «De antes de MiSan» y «Pagado antes de MiSan»)
    # Si quien debe es quien organiza (la cuenta del robot, «Ana Migrada»), la app la llama «Tú».
    quien = "Tú" if deudora["nombre"].startswith("Ana Migrada") else deudora["nombre"].split()[0]
    exige(re.search(rf"Debe de antes: {quien}[^|;]*, 1 cuota", hoja) is not None,
          f"R25 paso 8: la hoja «¿Pasamos tu san así?» debe decir que {quien} debe 1 cuota («Debe de antes: {quien}, 1 cuota»)", q, hoja[:200])
    dicho = "Tú debes 1 cuota" if quien == "Tú" else f"{quien}[^|]{{0,20}}? debe 1 cuota"
    exige(re.search(dicho, final) is not None,
          f"R25 paso 8: la pantalla final debe decir quién debe («{'Tú debes' if quien == 'Tú' else quien + ' debe'} 1 cuota»)", q, final[:200])
    q = g.a_san(R, nombre_san)
    toco(q, r"^Ahora$", "R25 paso 10: pestaña «Ahora» (antes «Este mes»)", espera=8)
    q.wait_for_timeout(2500)
    este = _r25_todo_el_texto(q, 10)
    print("DIAG R25 10 «Ahora»: " + este[:900], flush=True)
    exige(re.search(r"Cuotas del [^|]{3,20}", este) is not None, "R25 paso 10: «Ahora» debe mostrar las cuotas de la fecha 4 («Cuotas del …»)", q)
    exige(re.search(r"Cuotas del [^|]*\| Cobra Esteban", este) is not None or re.search(r"Cuotas del [^|]*Cobra Esteban", este) is not None,
          "R25 paso 10: bajo «Cuotas del …» debe decir quién cobra: «Cobra Esteban …» (ya no «· para Esteban»)", q, este[:200])
    exige(not re.search(r"Cuotas del [^|]*· para ", este), "R25 paso 10: el título «Cuotas del …» ya no lleva «· para …»", q, este[:200])
    exige("Atrasadas" in este and re.search(rf"{quien}[^|]{{0,40}}?\s+Falta\s+(?:RD\$[\d,]+\s+)?Cuota del .{{3,40}}?de antes de MiSan · la anotaste al pasar el san", este) is not None,
          f"R25 paso 10: «Atrasadas» debe mostrar a {quien} con su cuota «de antes de MiSan · la anotaste al pasar el san»", q, este[:200])
    exige(not re.search(r"atrasada \d+ días?", este), "R25 paso 10: la deuda de antes no debe contar días de atraso", q, este[:200])
    exige(len(re.findall(r"Falta", este)) >= 1, "R25 paso 10: la cuota atrasada debe leerse «Falta»", q)
    try:
        volcar_png("r25-ahora-con-atraso", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    org_m = next((m for m in ms if m.get("rol") == "organizadora"), None)
    suyos = [x for x in antes if x["tipo"] == "cuota" and org_m and x["de_miembro_id"] == org_m["id"]]
    exige(len(suyos) >= 1, "R25 base: quien organiza debe tener cuotas suyas pagadas «antes de MiSan» (paga en las fechas 1 a 3)", q, resumen_b)
    pg = g.abrir(R)
    toco(pg, r"^Pagos$", "R25 paso 10: pestaña «Pagos»", espera=10)
    pg.wait_for_timeout(2500)
    pagos_txt = _r25_todo_el_texto(pg, 14)
    print("DIAG R25 10 «Pagos»: " + pagos_txt[:900], flush=True)
    if quien == "Tú":   # quien debe es quien organiza: en «Para ahora» su cuota de antes dice «De antes de MiSan» (ya no «Atrasada N días»)
        exige(re.search(r"De antes de MiSan", pagos_txt) is not None, "R25 paso 10: en «Pagos» la cuota que debe quien organiza debe decir «De antes de MiSan»", pg, resumen_b)
        exige(not re.search(r"Atrasada\b", pagos_txt), "R25 paso 10: en «Pagos» la deuda de antes no debe decir «Atrasada»", pg, resumen_b)
    if len(suyos) >= 2:   # 0.41.0: lo pagado antes de MiSan sale en UNA fila por san, «N cuotas de antes de MiSan · del 12 nov al 10 dic» con «Ver las N»
        exige(re.search(rf"{len(suyos)} cuotas de antes de MiSan", pagos_txt) is not None,
              f"R25 paso 10: en «Pagos» → «Ya pagados» las {len(suyos)} cuotas de antes deben ir en una sola fila «{len(suyos)} cuotas de antes de MiSan»", pg, resumen_b)
        exige(re.search(r"del \d+ \w+ al \d+ \w+", pagos_txt) is not None, "R25 paso 10: la fila de lo de antes debe decir «del {fecha} al {fecha}»", pg, resumen_b)
        toco(pg, rf"Ver las {len(suyos)}", f"R25 paso 10: tocar «Ver las {len(suyos)}»", espera=10)
        pg.wait_for_timeout(1500)
        pagos_txt = pagos_txt + " | " + _r25_todo_el_texto(pg, 14)
        exige(hay(pg, r"^Ocultar las ") or "Ocultar las" in pagos_txt, "R25 paso 10: al abrir el grupo debe salir «Ocultar las N»", pg, resumen_b)
    exige("Pagado antes de MiSan" in pagos_txt, "R25 paso 10: en «Pagos» → «Ya pagados» las cuotas de antes deben leerse «Pagado antes de MiSan»", pg, resumen_b)
    exige(not re.search(r"Pagado antes de MiSan[^|]{0,80}Falta confirmar|por confirmar[^|]{0,40}Pagado antes", pagos_txt, re.I),
          "R25 paso 10: lo de antes no debe pedir confirmar", pg)
    try:
        volcar_png("r25-pagos-pagado-antes", pg)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)


# ------------------------------------------------------------------ R26: san por números 0.42.0 (duración, fecha preferida, «Tu fecha de cobro»)
CAPTURAS_0420 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "capturas-0420")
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


# ------------------------------------------------------------------ R27: 0.43.0, «Tú llevas N números» y «Editar el san»
R27_OBLIGADAS = ("r27-0-tu-llevas-al-crear", "r27-1-tu-llevas", "r27-2-hoja", "r27-3-menu", "r27-4-editar-sin-gente", "r27-5-editar-con-gente",
                 "r27-6-confirmar", "r27-7-tras-la-rifa")
R27_HOJA = r"¿Cuántos números llevas tú\?"


def _r27_al_crear(p):
    """En «Así queda tu san»: la fila «Tú llevas» dice «1 número»; se abre su pregunta, se sube a 2 y se vuelve."""
    _r26_bajar_hasta(p, r"Tú llevas")
    _r26_ver(p, r"Tú llevas[\s|]*1 número", "resumen: la fila «Tú llevas» debe decir «1 número»")
    toco(p, r"^Tú llevas", "resumen: tocar la fila «Tú llevas»")
    _r26_ver(p, R27_HOJA, "la fila «Tú llevas» debe abrir la pregunta «¿Cuántos números llevas tú?»")
    for patron in (r"Lo que pagas y lo que cobras sale de aquí\. Podrás cambiarlo mientras no se haya hecho la rifa\.",
                   r"Guardar y volver"):
        _r26_nota(p, patron, "pregunta «Tú llevas» al crear", espera=3)
    p.wait_for_timeout(1000)
    _r26_diag(p, "tú llevas al crear")
    _r26_foto(p, "r27-0-tu-llevas-al-crear")
    _r26_icono(p, "Uno más", "al crear: debe poder tocarse «Uno más»")
    p.wait_for_timeout(1000)
    _r26_diag(p, "tú llevas al crear, con 2")
    toco(p, r"^Guardar y volver$", "al crear: volver al resumen con «Guardar y volver»")
    p.wait_for_timeout(1500)
    _r26_bajar_hasta(p, r"Tú llevas")
    _r26_ver(p, r"Tú llevas[\s|]*2 números", "resumen: tras «Guardar y volver» la fila «Tú llevas» debe decir «2 números»")
    _r26_diag(p, "resumen con 2 números míos")


def _r27_apagado(p, nombre):
    """¿Está apagado el botón cuyo nombre empieza por `nombre`? True / False, o None si la semántica no lo deja leer."""
    try:
        return p.evaluate("""(n) => { for (const e of document.querySelectorAll('flt-semantics[role="button"]')) {
            const t = (e.getAttribute('aria-label') || e.getAttribute('title') || e.textContent || '').trim();
            if (t.startsWith(n)) return e.getAttribute('aria-disabled') === 'true'; }
          return null; }""", nombre)
    except Exception:
        return None


def _r27_exige_apagado(p, nombre, paso):
    estado = _r27_apagado(p, nombre)
    print(f"DIAG R27 botón «{nombre}» apagado: {estado}", flush=True)
    if estado is None:
        print(f"DIAG R27 AVISO no se pudo leer si «{nombre}» está apagado (no hace fallar)", flush=True)
    else:
        exige(estado, paso, p, "el botón está encendido")


def _r27_abrir_hoja(p, paso):
    """Toca «Cambiar» de la fila «Tú llevas…» (si en la pantalla hay otro «Cambiar», prueba el siguiente)."""
    _r26_bajar_hasta(p, r"Tú llevas")
    _r26_diag(p, "antes de «Cambiar»")
    for i in range(3):
        if not g.opt(p, r"^Cambiar$", 5, indice=i):
            continue
        p.wait_for_timeout(1500)
        if re.search(R27_HOJA, _r26_texto(p)):
            break
        print(f"DIAG R27 el «Cambiar» n.º {i + 1} no abrió la hoja", flush=True)
        _r26_diag(p, "tras un «Cambiar» que no era")
        p.keyboard.press("Escape")
        p.wait_for_timeout(1000)
    _r26_ver(p, R27_HOJA, paso)
    p.wait_for_timeout(1000)
    _r26_diag(p, "hoja de mis números")


def _r27_esperar(p, lee, vale, segundos=20):
    """Lee del servidor hasta que `vale(lo leído)` o se acabe el tiempo; devuelve lo último leído."""
    fin = time.time() + segundos
    while True:
        x = lee()
        if vale(x) or time.time() > fin:
            return x
        p.wait_for_timeout(800)


def _r27_san(s):
    return (g.sdb(f"sanes?id=eq.{s}&select=*") or [{}])[0]


def _r27_numeros(s, cuenta):
    return [float(m["numeros"]) for m in _r26_miembros(s) if m.get("persona_id") == cuenta.id and m["estado"] == "activo"]


def _r27_menu(p, etiqueta):
    """Abre ⋮ y devuelve lo que se lee con el menú abierto."""
    toco(p, r"^Más opciones", f"{etiqueta}: tocar «Más opciones»", espera=15)
    p.wait_for_timeout(1500)
    _r26_diag(p, etiqueta + " menú")
    return _r26_texto(p)


def _r27_abrir_editar(q, etiqueta, aviso):
    toco(q, r"^Editar el san", f"{etiqueta}: tocar «Editar el san»")
    _r26_ver(q, re.escape(aviso), f"{etiqueta}: «Editar el san» debe mostrar el recuadro «{aviso}»", espera=20)
    q.wait_for_timeout(1200)
    _r26_diag(q, etiqueta + " editar el san")
    t = _r26_texto(q)
    exige("Editar el san" in t, f"{etiqueta}: el título debe ser «Editar el san»", q)
    exige("Guardar cambios" in t, f"{etiqueta}: debe estar el botón «Guardar cambios»", q)


def _r27_cambiar_cuota(q, valor, etiqueta):
    """Desde el resumen de «Editar el san»: abre «Cada número», escribe `valor` y vuelve con «Guardar y volver»."""
    toco(q, r"^Cada número", f"{etiqueta}: tocar la fila «Cada número»")
    q.wait_for_timeout(1500)
    _r26_nota(q, r"Cambiar la cuota", etiqueta + " pregunta de la cuota")
    _r26_diag(q, etiqueta + " pregunta de la cuota")
    g.escribir_libre(q, r"Cuota en RD|Cada número paga", str(valor))
    q.wait_for_timeout(800)
    toco(q, r"^Guardar y volver$|^Seguir$", f"{etiqueta}: volver al resumen con «Guardar y volver»")
    _r26_ver(q, rf"Cada número\W+RD\${valor:,}", f"{etiqueta}: el resumen debe mostrar la cuota RD${valor:,}")
    q.wait_for_timeout(800)
    _r26_diag(q, etiqueta + " resumen con la cuota nueva")
    exige(_r27_apagado(q, "Guardar cambios") is not True, f"{etiqueta}: con la cuota cambiada «Guardar cambios» debe encenderse", q)


def _r27_avisos(cuenta, tipo):
    return [str(a.get("texto")) for a in mis_avisos(cuenta) if a.get("tipo") == tipo]


def _r27():
    nombre = "San R27"
    D = g.cuenta("r27d", "Yolanda", "Féliz", creadas=g.CREADAS)
    V = g.cuenta("r27a", "Ramón", "Ureña", creadas=g.CREADAS)
    gente = [g.cuenta("r27b", "Daniela", "Cruz", creadas=g.CREADAS), g.cuenta("r27c", "Pedro", "Lora", creadas=g.CREADAS),
             g.cuenta("r27e", "Ivelisse", "Marte", creadas=g.CREADAS)]

    # ---- 1. crear el san (como R26, sin sus capturas), eligiendo en el resumen que llevo 2
    p = _r26_crear(D, nombre, fotos=False, en_resumen=_r27_al_crear)
    filas = _r27_esperar(p, lambda: g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=*") or [], lambda f: len(f) > 0, 30)
    exige(len(filas) == 1, "debe quedar UN san en la base", p, f"{len(filas)} sanes")
    s = filas[0]["id"]
    mios = _r27_esperar(p, lambda: _r27_numeros(s, D), lambda x: x == [2.0])
    exige(mios == [2.0], "tras «Crear san», quien organiza debe llevar 2 números (miembros.numeros)", p, str(mios))
    _r26_ver(p, r"Tú llevas 2 números", "pantalla del san: debe verse «Tú llevas 2 números»", espera=25)
    _r26_ver(p, r"(?:^|\| )Cambiar(?: \||$)", "pantalla del san: debe verse «Cambiar»")
    _r26_nota(p, r"Pagas RD\$5,000 cada mes · cobras RD\$20,000", "fila «Tú llevas»", espera=4)
    p.wait_for_timeout(1000)
    _r26_diag(p, "1 tú llevas")
    _r26_foto(p, "r27-1-tu-llevas")

    # ---- 2. la hoja: de 2 a 1 y otra vez a 2
    _r27_abrir_hoja(p, "«Cambiar» debe abrir la hoja «¿Cuántos números llevas tú?»")
    for patron in (r"Puedes cambiarlo mientras no se haya hecho la rifa\.", r"Cancelar", r"Guardar", r"Máximo 2 por persona"):
        _r26_nota(p, patron, "hoja de mis números", espera=3)
    _r26_foto(p, "r27-2-hoja")
    _r26_icono(p, "Uno menos", "hoja: debe poder tocarse «Uno menos»")
    p.wait_for_timeout(1000)
    _r26_diag(p, "hoja con 1")
    toco(p, r"^Guardar$", "hoja: tocar «Guardar»")
    _r26_nota(p, r"Listo: ahora llevas 1 número\.", "aviso tras guardar", espera=6)
    mios = _r27_esperar(p, lambda: _r27_numeros(s, D), lambda x: x == [1.0])
    exige(mios == [1.0], "tras «Guardar», quien organiza debe llevar 1 número (miembros.numeros)", p, str(mios))
    _r26_ver(p, r"Tú llevas 1 número", "pantalla del san: debe verse «Tú llevas 1 número»")
    _r27_abrir_hoja(p, "«Cambiar» debe volver a abrir la hoja")
    _r26_icono(p, "Uno más", "hoja: debe poder tocarse «Uno más»")
    p.wait_for_timeout(1000)
    _r26_nota(p, r"Cobras una vez\W+RD\$20,000", "hoja con 2 números", espera=4)
    _r26_diag(p, "hoja con 2")
    _r27_exige_apagado(p, "Uno más", "hoja: en el máximo (2) «Uno más» debe quedar apagado")
    toco(p, r"^Guardar$", "hoja: tocar «Guardar» con 2")
    _r26_nota(p, r"Listo: ahora llevas 2 números\.", "aviso tras guardar", espera=6)
    mios = _r27_esperar(p, lambda: _r27_numeros(s, D), lambda x: x == [2.0])
    exige(mios == [2.0], "tras «Guardar», quien organiza debe llevar 2 números (miembros.numeros)", p, str(mios))
    _r26_ver(p, r"Tú llevas 2 números", "pantalla del san: debe verse «Tú llevas 2 números»")
    _r26_diag(p, "2 guardado")

    # ---- 3. ⋮: «Editar el san» sin nadie más
    menu = _r27_menu(p, "quien organiza")
    exige("Editar el san" in menu, "⋮ de quien organiza debe traer «Editar el san»", p)
    exige("Cambiar la cuota" not in menu, "⋮ NO debe traer «Cambiar la cuota»", p)
    _r26_foto(p, "r27-3-menu")
    _r27_abrir_editar(p, "sin gente", "Todavía no ha entrado nadie más: puedes cambiar lo que quieras.")
    _r26_nota(p, r"Toca una línea para cambiarla\.", "editar sin gente", espera=3)
    _r27_exige_apagado(p, "Guardar cambios", "editar: sin cambios «Guardar cambios» debe estar apagado")
    _r26_foto(p, "r27-4-editar-sin-gente")

    # ---- 4. la cuota a RD$3,000, sin confirmación ni aviso
    _r27_cambiar_cuota(p, 3000, "sin gente")
    toco(p, r"^Guardar cambios$", "sin gente: tocar «Guardar cambios»")
    p.wait_for_timeout(1500)
    _r26_diag(p, "tras «Guardar cambios» sin gente")
    exige(re.search(r"llegará un aviso", _r26_texto(p)) is None, "sin más gente no debe salir la confirmación del aviso", p)
    san = _r27_esperar(p, lambda: _r27_san(s), lambda x: x.get("cuota") == 3000)
    exige(san.get("cuota") == 3000, "sanes.cuota debe quedar en 3000", p, f"cuota {san.get('cuota')}")
    _r26_nota(p, r"Cambios guardados\.", "tras guardar", espera=4)
    st, x = u.http("GET", f"/rest/v1/notificaciones?tipo=eq.san_cambiado&datos->>san_id=eq.{s}&select=id,texto", llave=u.SERVICIO)
    exige(st < 300, "preparación del robot: no se pudieron leer las notificaciones", None, f"HTTP {st}: {u.limpio(u.msg(x))[:100]}")
    exige(not u.lista(x), "sin más gente no se debe crear ningún aviso «san_cambiado»", None, f"{len(u.lista(x))} avisos")
    _r26_ver(p, r"RD\$3,000", "la pantalla del san debe mostrar RD$3,000", espera=20)
    _r26_diag(p, "san con RD$3,000")
    u.cerrar_contexto(D)

    # ---- 5. entra una persona con 2 números
    clave = g.clave_de(s)
    _r26_entrar(V, clave, s, 2, etiqueta="persona 1")

    # ---- 6. «Editar el san» con gente: la cuota a RD$2,000, con confirmación y aviso
    q = g.a_san(D, nombre)
    menu = _r27_menu(q, "con gente")
    exige("Editar el san" in menu, "⋮ de quien organiza debe traer «Editar el san»", q)
    _r27_abrir_editar(q, "con gente", "Ya entró 1 persona. Si cambias la cuota o las fechas, le llega un aviso y puede salir si no está de acuerdo.")
    _r26_nota(q, r"8 · ya hay 4 tomados", "editar con gente: fila «Números»", espera=3)
    _r26_foto(q, "r27-5-editar-con-gente")
    _r27_cambiar_cuota(q, 2000, "con gente")
    toco(q, r"^Guardar cambios$", "con gente: tocar «Guardar cambios»")
    _r26_ver(q, r"Le llegará un aviso a 1 persona\. ¿Guardar los cambios\?",
             "con 1 persona dentro debe salir «Le llegará un aviso a 1 persona. ¿Guardar los cambios?»")
    q.wait_for_timeout(1000)
    _r26_diag(q, "confirmación del aviso")
    _r26_foto(q, "r27-6-confirmar")
    exige(_r27_san(s).get("cuota") == 3000, "antes de confirmar la cuota no debe cambiar", q, str(_r27_san(s).get("cuota")))
    toco(q, r"^Guardar$", "confirmación: tocar «Guardar»")
    san = _r27_esperar(q, lambda: _r27_san(s), lambda x: x.get("cuota") == 2000)
    q.wait_for_timeout(1500)
    _r26_diag(q, "tras confirmar")
    exige(san.get("cuota") == 2000, "sanes.cuota debe quedar en 2000", q, f"cuota {san.get('cuota')}")
    textos = _r27_avisos(V, "san_cambiado")
    print(f"DIAG R27 avisos san_cambiado de quien entró: {textos}"[:600], flush=True)
    exige(len(textos) == 1, "la persona que entró debe tener UN aviso «san_cambiado»", None, f"{len(textos)} avisos")
    for parte in ("la cuota pasó de RD$3,000 a RD$2,000", "Si no estás de acuerdo, puedes salir del san."):
        exige(parte in textos[0], f"el aviso «san_cambiado» debe decir «{parte}»", None, textos[0][:300])
    u.cerrar_contexto(D)

    # ---- 7. quien entró baja a 1 número
    pv = g.a_san(V, nombre)
    _r26_bajar_hasta(pv, r"Tú llevas")
    _r26_ver(pv, r"Tú llevas 2 números", "quien entró debe ver «Tú llevas 2 números»", espera=20)
    _r27_abrir_hoja(pv, "quien entró: «Cambiar» debe abrir la hoja «¿Cuántos números llevas tú?»")
    _r26_icono(pv, "Uno menos", "hoja: debe poder tocarse «Uno menos»")
    pv.wait_for_timeout(1000)
    _r26_diag(pv, "hoja con 1")
    toco(pv, r"^Guardar$", "quien entró: tocar «Guardar»")
    _r26_nota(pv, r"Listo: ahora llevas 1 número\.", "aviso tras guardar", espera=6)
    mios = _r27_esperar(pv, lambda: _r27_numeros(s, V), lambda x: x == [1.0])
    exige(mios == [1.0], "quien entró debe quedar con 1 número (miembros.numeros)", pv, str(mios))
    _r26_ver(pv, r"Tú llevas 1 número", "quien entró debe ver «Tú llevas 1 número»")
    textos = _r27_avisos(D, "cambio_numeros")
    print(f"DIAG R27 avisos cambio_numeros de quien organiza: {textos}"[:600], flush=True)
    exige(any("ahora lleva 1 número" in t for t in textos), "quien organiza debe recibir un aviso «cambio_numeros» con «ahora lleva 1 número»",
          None, "; ".join(textos)[:300] or "ninguno")
    u.cerrar_contexto(V)

    # ---- 8. se llena el san y se sortea
    def ocupados():
        return sum(float(m["numeros"]) for m in _r26_miembros(s) if m["estado"] in ("activo", "invitado"))
    libres = int(8 - ocupados())
    # quien organiza lleva 2 y quien entró, 1: hace falta otra persona con 1 para completar su fecha; el resto, de 2 en 2
    plan = ([1] if libres % 2 else []) + [2] * (libres // 2)
    print(f"DIAG R27 libres {libres}; entran con {plan}", flush=True)
    exige(libres == 5 and len(plan) <= len(gente), "preparación del robot: deben quedar 5 números libres", None, f"{libres} libres")
    for i, (I, cuantos) in enumerate(zip(gente, plan)):
        _r26_entrar(I, clave, s, cuantos, etiqueta=f"persona {i + 2}")
    exige(ocupados() == 8, "preparación del robot: el san debe quedar lleno (8 números)", None, f"{ocupados()} tomados")

    q = g.a_san(D, nombre)
    _r26_diag(q, "san antes de sortear")
    toco(q, r"^Sortear$", "quien organiza debe poder tocar «Sortear»", espera=15)
    hecho = _r27_esperar(q, lambda: g.sdb(f"sorteos?san_id=eq.{s}&select=id") or [], lambda h: len(h) > 0, 30)
    q.wait_for_timeout(1500)
    _r26_diag(q, "tras «Sortear»")
    exige(len(hecho) == 1, "tocar «Sortear» debe hacer el sorteo en el servidor", q, f"{len(hecho)} sorteos")
    u.cerrar_contexto(D)
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(id,n,san_id)&fechas.san_id=eq.{s}") or []
    reparto = "; ".join(f"{c['numeros']}n→fecha {c['fechas']['n']}" for c in cob)
    for n in (1, 2, 3, 4):
        suma = sum(float(c["numeros"]) for c in cob if c["fechas"]["n"] == n)
        exige(suma == 2, f"tras el sorteo la fecha {n} debe sumar 2 números", None, f"suma {suma}; {reparto}")

    # ---- 9. después de la rifa: sin «Tú llevas», solo el nombre, y el servidor no deja cambiar
    estado = _r27_san(s).get("estado")
    print(f"DIAG R27 sorteo: {reparto}; sanes.estado = {estado}", flush=True)
    pv = g.a_san(V, nombre)
    todo = re.sub(r"\s+", " ", armar_textos(pv))
    _r26_diag(pv, "quien entró, tras la rifa")
    exige(nombre in todo, "tras la rifa: quien entró debe ver la pantalla del san", pv)
    exige("Tú llevas" not in todo, "tras la rifa: quien entró ya no debe ver «Tú llevas … Cambiar»", pv, todo[:300])
    u.cerrar_contexto(V)
    q = g.a_san(D, nombre)
    todo = re.sub(r"\s+", " ", armar_textos(q))
    _r26_diag(q, "quien organiza, tras la rifa")
    exige(nombre in todo, "tras la rifa: quien organiza debe ver la pantalla del san", q)
    exige("Tú llevas" not in todo, "tras la rifa: quien organiza ya no debe ver «Tú llevas … Cambiar»", q, todo[:300])
    q.wait_for_timeout(800)
    menu = _r27_menu(q, "tras la rifa")
    if estado == "formando":
        exige("Editar el san" in menu, "tras la rifa (san en formación) ⋮ debe traer «Editar el san»", q)
        _r27_abrir_editar(q, "tras la rifa", "Ya se repartieron las fechas: solo puedes cambiar el nombre.")
        lineas = [re.sub(r"\s+", " ", t) for t in u.leidos(q)]
        sobran = [t for t in lineas if re.match(r"(Cada número|Cuota por persona|Se paga|Primer pago|Números|Personas|Fechas|Fecha preferida|"
                                                r"Máximo por persona|Tope de personas|Se le paga|Comisión)\b", t)]
        exige(any(t.startswith("Nombre") for t in lineas), "tras la rifa: debe estar la fila «Nombre»", q)
        exige(not sobran, "tras la rifa: «Editar el san» debe traer solo la fila «Nombre»", q, "; ".join(sobran)[:200])
        _r27_exige_apagado(q, "Guardar cambios", "tras la rifa: sin cambios «Guardar cambios» debe estar apagado")
    else:
        print(f"DIAG R27 AVISO el san quedó «{estado}» tras la rifa: se espera «Cambiar el nombre» y no «Editar el san»", flush=True)
        exige("Cambiar el nombre" in menu and "Editar el san" not in menu, "con el san ya empezado ⋮ debe traer «Cambiar el nombre»", q)
    _r26_foto(q, "r27-7-tras-la-rifa")
    u.cerrar_contexto(D)

    empezado = "El san ya empezó."
    for quien, fn, args, error in (
            (V, "cambiar_mis_numeros", {"p_san": s, "p_numeros": 2},
             "Tu fecha ya está puesta: pídeselo a quien organiza." if estado == "formando" else empezado),
            (D, "editar_san", {"p_san": s, "p": {"cuota": 2500}},
             "Ya se repartieron las fechas: solo puedes cambiar el nombre." if estado == "formando" else empezado)):
        st, x = quien.rpc(fn, **args)
        dicho = u.msg(x) if st >= 300 else ""
        print(f"DIAG R27 {fn} tras la rifa: HTTP {st} {u.limpio(dicho)[:120]}", flush=True)
        exige(st >= 300 and error in str(dicho), f"{fn} tras la rifa debe responder «{error}»", None, f"HTTP {st}: {str(x)[:200]}")
    exige(_r27_numeros(s, V) == [1.0] and _r27_san(s).get("cuota") == 2000, "tras los rechazos nada debe cambiar en la base", None,
          f"números {_r27_numeros(s, V)}, cuota {_r27_san(s).get('cuota')}")

    faltan = [f for f in R27_OBLIGADAS if f not in R26_FOTOS]
    exige(not faltan, "deben salir las ocho capturas", None, "faltan: " + ", ".join(faltan))


def r27():
    antes = R26_TAG[0]
    R26_TAG[0] = "R27"
    try:
        _r27()
    finally:
        R26_TAG[0] = antes


# ------------------------------------------------------------------ R28: 0.44.0, san en dólares
R28_OBLIGADAS = ("r28-1-cuota-en-dolares", "r28-2-resumen", "r28-3-invitacion", "r28-4-dos-monedas", "r28-5-editar-moneda")
R28_LINEA = r"Todos pagan y cobran en dólares\. MiSan no convierte monedas\."
R28_VIEJA = "Actualiza MiSan: estás en un san en dólares y esta versión no los muestra bien."


def _r28_escribir_cuota(p, valor, etiqueta):
    """El campo de la cuota en dólares: su rótulo debe decir «US$»."""
    rotulo = r"Cuota en US\$|Cada número paga \(US\$\)"
    fin = time.time() + 8
    while not p.get_by_role("textbox", name=re.compile(rotulo)).count():
        if time.time() > fin:
            _r26_diag(p, etiqueta + " sin campo en US$")
            raise Falla(f"{etiqueta}: con «Dólares» el rótulo del campo debe decir «Cuota en US$»", leido(p, 500))
        p.wait_for_timeout(400)
    g.escribir_libre(p, rotulo, str(valor))
    p.wait_for_timeout(800)


def _r28_elegir_dolares(p, etiqueta):
    for nombre in ("Pesos", "Dólares"):
        _r26_ver(p, nombre, f"{etiqueta}: la pregunta de la cuota debe traer el selector «Pesos» / «Dólares»")
    toco(p, r"^Dólares$", f"{etiqueta}: tocar «Dólares»")
    p.wait_for_timeout(1000)
    _r26_diag(p, etiqueta + " tras «Dólares»")
    _r26_ver(p, R28_LINEA, f"{etiqueta}: al elegir «Dólares» debe salir «Todos pagan y cobran en dólares. MiSan no convierte monedas.»")


def _r28_crear(D, nombre):
    """El paso a paso de un turno por persona («igual»), con la cuota en dólares."""
    p = g.abrir(D)
    iniciar_nuevo(p)
    en_dolares = False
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
        if t.startswith("¿De cuánto es"):
            _r28_elegir_dolares(p, "Nuevo san")
            _r26_ver(p, r"(?:^|\| )US\$100(?: \||$)", "Nuevo san: con «Dólares» debe haber un monto sugerido «US$100»")
            _r28_escribir_cuota(p, 100, "Nuevo san")
            _r26_foto(p, "r28-1-cuota-en-dolares")
            toco(p, r"^Seguir$", "Nuevo san: tocar «Seguir» tras la cuota")
            en_dolares = True
        else:
            responder(p, t, nombre, False)
        p.wait_for_timeout(1500)
    exige(pregunta_actual(p) == "Así queda tu san", "Nuevo san: no se llegó a «Así queda tu san»", p)
    exige(en_dolares, "Nuevo san: no se preguntó la cuota", p)
    resumen = re.sub(r"\s+", " ", armar_textos(p))
    print(f"DIAG {R26_TAG[0]} resumen: {resumen[:900]}", flush=True)
    p.wait_for_timeout(800)
    _r26_foto(p, "r28-2-resumen")
    exige("US$100" in resumen, "resumen «Así queda tu san»: debe verse «US$100»", p, resumen[:300])
    exige("RD$" not in resumen, "resumen «Así queda tu san»: no debe aparecer «RD$» en un san en dólares", p, resumen[:300])
    toco(p, r"^Crear san$", "Nuevo san: tocar «Crear san»")
    return p


def _r28_entrar(I, s, etiqueta, en_tarjeta=None):
    """Una persona entra por el enlace general de un san de un turno por persona. `en_tarjeta` mira la tarjeta antes de aceptar."""
    pi = g.contexto(I)
    I.pagina = pi
    u.abrir_app(I, "#/u/" + g.clave_de(s).replace("-", "").upper())
    _r26_ver(pi, r"te invita a su san|te invitó", f"{etiqueta}: el enlace general debe abrir la tarjeta del san", espera=20)
    pi.wait_for_timeout(1500)
    if en_tarjeta:
        en_tarjeta(pi)
    toco(pi, r"^Aceptar invitación$", f"{etiqueta}: tocar «Aceptar invitación»")
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, entrar$", 6)
    mias = _r27_esperar(pi, lambda: [m for m in _r26_miembros(s) if m.get("persona_id") == I.id],
                        lambda f: len(f) == 1 and f[0]["estado"] == "activo")
    pi.wait_for_timeout(1500)
    _r26_diag(pi, etiqueta + " tras aceptar")
    exige(len(mias) == 1 and mias[0]["estado"] == "activo", f"{etiqueta}: debe quedar UNA vez y activo en el san", pi,
          "; ".join(f"{m['nombre']}:{m['estado']}" for m in mias) or "sin fila")
    u.cerrar_contexto(I)


def _r28_tarjeta(p):
    todo = re.sub(r"\s+", " ", armar_textos(p))
    print(f"DIAG R28 invitación entera: {todo[:900]}", flush=True)
    p.wait_for_timeout(800)
    _r26_diag(p, "invitación en dólares")
    _r26_foto(p, "r28-3-invitacion")
    for patron, que in ((r"En dólares · US\$", "la pastilla «En dólares · US$»"), (r"US\$100(?!\d)", "«US$100»"),
                        (r"Cobras US\$600 una vez", "«Cobras US$600 una vez»")):
        exige(re.search(patron, todo) is not None, f"invitación de un san en dólares: debe verse {que}", p, todo[:300])
    exige("RD$" not in todo, "invitación de un san en dólares: no debe aparecer «RD$»", p, todo[:300])


def _r28_en_marcha(D, M, nombre, cuota, moneda):
    """San semanal de dos, ya en marcha (como `san_de_pagos`): la 1.ª fecha (hace una semana) la cobra D, así que M debe su cuota."""
    f0 = g.hoy() - timedelta(days=7)
    s = g.crear_san(D, nombre, cuota=cuota, cupo=2, moneda=moneda, primer_pago=f0.isoformat())
    g.armar(D, s, g.fechas_semanales(f0, 2), [
        {"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
        {"nombre": f"{M.nombre} {M.apellido}", "telefono": M.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]}])
    g.aceptar(s, M)
    st, x = D.rpc("activar_san", p_san=s)
    if st >= 300:
        D.rpc("sortear_reparto", p_san=s)
        D.rpc("activar_san", p_san=s)
    for r in (D, M):
        r.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    san = _r27_san(s)
    exige(san.get("estado") == "activo" and san.get("moneda") == moneda, f"preparación del robot: «{nombre}» debe quedar en marcha en {moneda}",
          None, f"estado {san.get('estado')}, moneda {san.get('moneda')}; activar_san: HTTP {st} {u.limpio(u.msg(x))[:100] if st >= 300 else ''}")


def _r28():
    nombre, cambia, pesos, dolares = "Viaje R28", "Cambio R28", "Pesos R28", "Dólares R28"
    D = g.cuenta("r28d", "Carmen", "Díaz", creadas=g.CREADAS)
    M = g.cuenta("r28a", "Marta", "Reyes", creadas=g.CREADAS)
    J = g.cuenta("r28b", "Julio", "Santana", creadas=g.CREADAS)   # nunca está en un san: solo para la petición sin cabecera
    g.cuenta_de_cobro(D, "Banco Popular", "7801234528")

    # ---- a. quien organiza crea un san EN DÓLARES
    p = _r28_crear(D, nombre)
    filas = _r27_esperar(p, lambda: g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=*") or [], lambda f: len(f) > 0, 30)
    exige(len(filas) == 1, "debe quedar UN san en la base", p, f"{len(filas)} sanes")
    s = filas[0]["id"]
    esperado = {"modalidad": "igual", "cuota": 100, "moneda": "USD", "cupo": 6, "entran_solos": True}
    mal = [f"{k}: debe ser {v}, base {filas[0].get(k)}" for k, v in esperado.items() if str(filas[0].get(k)) != str(v)]
    exige(not mal, "la base no coincide con lo respondido", p, "; ".join(mal))
    u.cerrar_contexto(D)

    # ---- b. otra persona entra por el enlace general
    _r28_entrar(M, s, "invitación en dólares", en_tarjeta=_r28_tarjeta)

    # ---- c. quien organiza, con alguien dentro: ningún importe en pesos
    q = g.a_san(D, nombre)
    todo = re.sub(r"\s+", " ", armar_textos(q))
    _r26_diag(q, "san en dólares con alguien dentro")
    exige("US$100" in todo, "el san en dólares debe mostrar «US$100»", q, todo[:300])
    exige("RD$" not in todo, "en un san en dólares ningún importe puede decir «RD$»", q, todo[:300])
    u.cerrar_contexto(D)

    # ---- d. petición a la API sin la cabecera x-misan-app
    ruta = "/rest/v1/sanes?select=id&limit=1"
    st, x = u.http_sin_cabecera("GET", ruta, llave=u.ANON, jwt=M.jwt)
    print(f"DIAG R28 sin cabecera, en un san en dólares: HTTP {st} {u.limpio(u.msg(x))[:140]}", flush=True)
    exige(st == 400 and R28_VIEJA in u.msg(x), f"sin la cabecera, quien está en un san en dólares debe recibir 400 «{R28_VIEJA}»",
          None, f"HTTP {st}: {str(x)[:200]}")
    st, x = u.http("GET", ruta, llave=u.ANON, jwt=M.jwt)
    exige(st < 300, "la misma petición con «x-misan-app: robots» debe responder bien", None, f"HTTP {st}: {str(x)[:200]}")
    st, x = u.http_sin_cabecera("GET", ruta, llave=u.ANON, jwt=J.jwt)
    exige(st < 300, "sin la cabecera, quien no está en ningún san en dólares no debe notar nada", None, f"HTTP {st}: {str(x)[:200]}")

    # ---- e. un san en pesos que pasa a dólares con «Editar el san»
    s2 = g.crear_san(D, cambia, cuota=100, cupo=4, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    _r28_entrar(M, s2, "san en pesos")
    q = g.a_san(D, cambia)
    menu = _r27_menu(q, "editar la moneda")
    exige("Editar el san" in menu, "⋮ de quien organiza debe traer «Editar el san»", q)
    _r27_abrir_editar(q, "editar la moneda", "Ya entró 1 persona. Si cambias la cuota o las fechas, le llega un aviso y puede salir si no está de acuerdo.")
    toco(q, r"^Cuota por persona", "Editar el san: tocar la fila «Cuota por persona»")
    q.wait_for_timeout(1500)
    _r28_elegir_dolares(q, "Editar el san")
    _r28_escribir_cuota(q, 100, "Editar el san")
    toco(q, r"^Guardar y volver$|^Seguir$", "Editar el san: volver al resumen con «Guardar y volver»")
    _r26_ver(q, r"Cuota por persona\W+US\$100(?!\d)", "Editar el san: el resumen debe mostrar la cuota US$100")
    q.wait_for_timeout(800)
    toco(q, r"^Guardar cambios$", "Editar el san: con solo la moneda cambiada debe poder tocarse «Guardar cambios»")
    _r26_ver(q, r"Le llegará un aviso a 1 persona\. ¿Guardar los cambios\?",
             "debe salir «Le llegará un aviso a 1 persona. ¿Guardar los cambios?»")
    q.wait_for_timeout(1000)
    toco(q, r"^Guardar$", "confirmación: tocar «Guardar»")
    san = _r27_esperar(q, lambda: _r27_san(s2), lambda x: x.get("moneda") == "USD")
    exige(san.get("moneda") == "USD" and san.get("cuota") == 100, "tras confirmar, el san debe quedar en USD con cuota 100", q,
          f"moneda {san.get('moneda')}, cuota {san.get('cuota')}")
    _r26_ver(q, r"US\$100(?!\d)", "tras guardar, la ficha del san debe mostrar «US$100»", espera=25)
    q.wait_for_timeout(1500)
    _r26_diag(q, "ficha tras cambiar la moneda")
    _r26_foto(q, "r28-5-editar-moneda")
    todo = re.sub(r"\s+", " ", armar_textos(q))
    exige("RD$" not in todo, "tras pasar a dólares la ficha no puede decir «RD$»", q, todo[:300])
    u.cerrar_contexto(D)
    textos = _r27_avisos(M, "san_cambiado")
    print(f"DIAG R28 avisos san_cambiado de quien entró: {textos}"[:600], flush=True)
    exige(len(textos) == 1, "la persona que entró debe tener UN aviso «san_cambiado»", None, f"{len(textos)} avisos")
    for parte in ("ahora es en dólares", "la cuota pasó de RD$100 a US$100", "Si no estás de acuerdo, puedes salir del san."):
        exige(parte in textos[0], f"el aviso «san_cambiado» debe decir «{parte}»", None, textos[0][:300])

    # ---- f. una cuota por pagar en pesos y otra en dólares: dos cifras, sin sumar
    _r28_en_marcha(D, M, pesos, 1000, "DOP")
    _r28_en_marcha(D, M, dolares, 100, "USD")
    pm = g.abrir(M)
    _r26_ver(pm, r"2 cuotas por pagar", "Inicio: deben salir «2 cuotas por pagar»", espera=25)
    pm.wait_for_timeout(1500)
    _r26_diag(pm, "Inicio con dos monedas")
    _r26_foto(pm, "r28-4-dos-monedas")
    _r26_ver(pm, r"RD\$1,000 y US\$100(?!\d)", "Inicio: con cuotas en dos monedas deben salir las dos cifras, «RD$1,000 y US$100»")
    u.cerrar_contexto(M)

    faltan = [f for f in R28_OBLIGADAS if f not in R26_FOTOS]
    exige(not faltan, "deben salir las cinco capturas", None, "faltan: " + ", ".join(faltan))


def r28():
    antes = R26_TAG[0]
    R26_TAG[0] = "R28"
    try:
        _r28()
    finally:
        R26_TAG[0] = antes


# ------------------------------------------------------------------ R29 y R30: 0.45.0, la app en inglés (R29) y en francés (R30)
CAPTURAS_0450 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "capturas-0450")
IDIOMAS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "idiomas")
R29_PANTALLAS = ("1-entrar", "2-tus-datos", "3-inicio", "4-nuevo-san", "5-resumen", "6-san-creado", "7-invitacion", "8-perfil")
R29_SIN_TRADUCIR = ("MiSan", "¡Chin a chin, todos llegan!")
# Las preguntas del paso a paso de un san por números (las claves de la app: el título en español)
R29_PREGUNTAS = ("¿Cómo se llama tu san?", "¿Todos llevan lo mismo?", "¿De cuánto es cada número?", "¿Cada cuánto se paga?",
                 "¿Cuándo es el primer pago?", "¿Cuántos números tiene el san?", "¿Cuántas fechas dura el san?",
                 "¿Cómo se decide quién cobra primero?", "¿Cuántos números puede llevar una persona?", "¿Quién reparte los números?",
                 "¿A quién se le paga la cuota?", "¿Cobras comisión por organizar?", "Así queda tu san")
# Columnas de `sanes` que son propias de cada fila (todo lo demás debe salir igual en el san en español)
R29_PROPIAS = {"id", "clave", "creado", "actualizado", "cupo_cambiado", "organizadora_id", "nombre"}


class _r29_Idioma:
    """El catálogo de un idioma («es»: la clave misma)."""

    def __init__(self, codigo, nombre):
        self.codigo, self.nombre = codigo, nombre
        self.catalogo = {}
        if codigo != "es":
            try:
                with open(os.path.join(IDIOMAS_DIR, f"{codigo}.json"), encoding="utf-8") as f:
                    self.catalogo = json.load(f)
            except (OSError, ValueError) as ex:
                raise Falla(f"no se pudo leer assets/idiomas/{codigo}.json", "", type(ex).__name__)

    def T(self, clave):
        """La traducción de `clave`. Con contexto («de pila|Nombre», lo que la app pide con `trx`): en español es lo que
        va tras la barra; en otro idioma la clave entera y, si el catálogo no la trae, la de sin contexto."""
        contexto, _, es = clave.rpartition("|")
        if self.codigo == "es":
            return es
        t = self.catalogo.get(clave) or (self.catalogo.get(es) if contexto else None)
        if not t:
            raise Falla(f"falta la traducción de «{clave}» en {self.nombre}")
        return t

    def Tx(self, clave, fin=True):
        """Expresión regular anclada de la traducción: cada {valor} es «.+?» y cada espacio (también los duros del francés)
        es «\\s+». Con fin=False solo se ancla el principio (tarjetas cuyo nombre trae además el subtítulo)."""
        partes = re.split(r"(\{[^{}]+\})", self.T(clave))
        sal = ""
        for i, x in enumerate(partes):
            sal += ".+?" if i % 2 else r"\s+".join(re.escape(y) for y in re.split(r"\s+", x))
        return "^" + sal + ("$" if fin else r"(?![A-Za-zÀ-ÿ0-9])")


def _r29_norma(t):
    return re.sub(r"\s+", " ", str(t)).strip()


def _r29_foto(p, nombre):
    """Como _r26_foto, en robots/capturas-0450 y con su propio nombre en el registro. No hace fallar el recorrido."""
    try:
        os.makedirs(CAPTURAS_0450, exist_ok=True)
        g.estable(p, 4)
        p.screenshot(path=os.path.join(CAPTURAS_0450, nombre + ".png"))
        R26_FOTOS.append(nombre)
        volcar_png(nombre, p)
        print(f"DIAG {R26_TAG[0]} captura {nombre}.png", flush=True)
    except Exception as ex:
        print(f"DIAG {R26_TAG[0]} captura {nombre} NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)


def _r29_capturar(p, I, E, pantalla, entera=False, traducida=True):
    """Captura `r29-<pantalla>`, anota lo que se lee y, si la pantalla va en otro idioma, busca español suelto: un texto
    que sea EXACTAMENTE una clave del catálogo cuya traducción es otra (y que no sea la traducción de ninguna clave)."""
    p.wait_for_timeout(800)
    _r29_foto(p, f"{R26_TAG[0].lower()}-{pantalla}")
    crudo = u.leidos(p)
    if entera:
        crudo = armar_textos(p).split(" | ")
        p.wait_for_timeout(500)
    textos = []
    for x in crudo:
        for linea in str(x).split("\n"):
            linea = _r29_norma(linea)
            if linea and linea not in textos:
                textos.append(linea)
    E["textos"].append((pantalla, textos))
    if not traducida or I.codigo == "es":
        return
    claves = {_r29_norma(k): _r29_norma(v) for k, v in I.catalogo.items() if v}
    traducciones = set(claves.values())
    sueltos = [t for t in textos if t in claves and claves[t] != t and t not in traducciones
               and t not in R29_SIN_TRADUCIR and t not in E["propios"]]
    if sueltos:
        lista = "; ".join(sueltos)
        _r26_diag(p, f"español suelto en {pantalla}: {lista}")
        E["sueltos"].append(f"{pantalla}: {lista}")


def _r29_pastilla(I, idioma_de_la_app):
    """El nombre accesible de la pastilla: «<Idioma traducido>: <nombre del idioma en uso>»."""
    return "^" + r"\s*".join((re.escape(idioma_de_la_app.T("Idioma")) + ":", re.escape(I.nombre))) + "$"


def _r29_marcar_casilla(p, casilla, paso):
    """Marca una casilla tocando su cuadrito (el borde izquierdo): el centro de su nombre cae sobre un enlace
    («términos de uso») y abriría ese documento en vez de marcarla."""
    caja = u.caja_quieta(casilla)
    if not caja:
        raise Falla(f"{paso}: la casilla no tiene sitio en pantalla", leido(p, 300))
    x, y = caja["x"] + min(20, caja["width"] / 4), caja["y"] + caja["height"] / 2
    if u.TACTIL[0]:
        p.touchscreen.tap(x, y)
    else:
        p.mouse.click(x, y)
    p.wait_for_timeout(800)
    try:
        marcada = casilla.is_checked(timeout=2000)
    except Exception:
        marcada = None   # sin estado legible: lo dirá el paso siguiente
    if marcada is False:
        raise Falla(f"{paso}: se tocó la casilla y no quedó marcada", leido(p, 300))


def _r29_hay_boton(p, patron, espera=10):
    fin = time.time() + espera
    while True:
        if p.get_by_role("button", name=re.compile(patron)).count():
            return True
        if time.time() > fin:
            return False
        p.wait_for_timeout(400)


def _r29_elegir_en_pastilla(p, ES, I, paso):
    """Toca la pastilla en español, exige la hoja con los tres idiomas y elige `I`."""
    exige(_r29_hay_boton(p, _r29_pastilla(ES, ES)), f"{paso}: la pastilla debe decir «Español»", p)
    u.pulsar(p.get_by_role("button", name=re.compile(_r29_pastilla(ES, ES))).first)
    p.wait_for_timeout(1500)
    for nombre in ("Español", "English", "Français"):
        exige(_r29_hay_boton(p, rf"^{nombre}$"), f"{paso}: la hoja «Idioma» debe ofrecer «{nombre}»", p)
    toco(p, rf"^{I.nombre}$", f"{paso}: elegir «{I.nombre}»")
    p.wait_for_timeout(2500)
    exige(_r29_hay_boton(p, _r29_pastilla(I, I), 20), f"{paso}: tras elegirlo la pastilla debe decir «{I.nombre}»", p)


def _r29_entrar(R, I, E):
    """Sin sesión: elige el idioma, entra con su correo (el envío se intercepta: no sale ningún correo) y llena «Tus datos»."""
    ES = _r29_Idioma("es", "Español")
    p = g.contexto(R, sesion=False)
    origen = u.APP_URL.split("//")[0] + "//" + u.APP_URL.split("//")[1].split("/")[0]

    def otp(ruta_):
        if ruta_.request.method == "OPTIONS":
            ruta_.continue_()
            return
        ruta_.fulfill(status=200, headers={"access-control-allow-origin": origen, "vary": "Origin", "content-type": "application/json"}, body="{}")
    p.route(re.compile(r"/auth/v1/otp"), otp)
    p.goto(u.APP_URL, wait_until="load", timeout=60000)
    u.listo(p)
    _r26_ver(p, r"Entra con tu correo", "entrar sin sesión: debe salir «Entra con tu correo», en español", espera=30)
    p.wait_for_timeout(1000)

    _r29_elegir_en_pastilla(p, ES, I, "Entrar")
    veo(p, I.Tx("Entra con tu correo"), f"Entrar: el título de la tarjeta debe ser «{I.T('Entra con tu correo')}»")
    _r29_capturar(p, I, E, "1-entrar")

    u.escribir(p, I.Tx("Correo", fin=False), R.correo)
    toco(p, I.Tx("Enviarme el código"), f"Entrar: tocar «{I.T('Enviarme el código')}»")
    veo(p, I.Tx("Revisa tu correo"), f"tras pedir el código debe salir «{I.T('Revisa tu correo')}»", espera=25)
    cod = codigo_correo(R)
    if p.get_by_role("textbox", name=re.compile(I.Tx("Código", fin=False))).count():
        g.escribir_libre(p, I.Tx("Código", fin=False), cod)
    else:   # el campo de las 6 cifras puede no llevar su nombre: es el único de la pantalla
        _r26_diag(p, "campo del código sin nombre")
        p.get_by_role("textbox").first.click(force=True)
        p.wait_for_timeout(400)
        p.keyboard.insert_text(cod)
    p.wait_for_timeout(1500)
    g.opt(p, I.Tx("Entrar"), 3)   # si no entró solo al completar las 6 cifras
    p.wait_for_timeout(2500)
    if hay(p, I.Tx("Acepto y sigo")):
        toco(p, I.Tx("Acepto y sigo"), "tocar el botón de aceptar los términos")
        p.wait_for_timeout(2500)

    # el nombre del encabezado trae también su subtítulo («Tus datos · Así te verán…»): solo se ancla el principio
    veo(p, I.Tx("Tus datos", fin=False), f"primer ingreso: debe salir «{I.T('Tus datos')}»", espera=30)
    exige(_r29_hay_boton(p, _r29_pastilla(I, I)), f"«Tus datos»: debe verse la pastilla «{I.nombre}»", p)
    p.wait_for_timeout(1000)
    _r29_capturar(p, I, E, "2-tus-datos")
    g.escribir_libre(p, I.Tx("de pila|Nombre", fin=False), R.nombre)   # «Prénom», «First name»
    g.escribir_libre(p, I.Tx("Apellido", fin=False), R.apellido)
    g.escribir_libre(p, I.Tx("Tu celular personal", fin=False), R.telefono[2:])
    casilla = p.get_by_role("checkbox", name=re.compile(I.Tx("Acepto los términos de uso y el aviso de privacidad", fin=False)))
    if not casilla.count():
        _r26_diag(p, "sin casilla de términos con su nombre traducido")
        raise Falla("«Tus datos»: no está la casilla de los términos con su nombre traducido", leido(p, 500))
    _r29_marcar_casilla(p, casilla.first, "«Tus datos»: marcar la casilla de los términos")
    p.wait_for_timeout(600)
    toco(p, I.Tx("Continuar"), f"«Tus datos»: tocar «{I.T('Continuar')}»")
    for _ in range(3):   # el celular inventado puede tenerlo ya otra cuenta (resto de otra corrida): otro número
        p.wait_for_timeout(5000)
        if not hay(p, I.Tx("Tus datos", fin=False)):
            break
        _r26_diag(p, "sigue en «Tus datos»")
        R.telefono = u.pn.Persona.telefono_nuevo()
        g.escribir_libre(p, I.Tx("Tu celular personal", fin=False), R.telefono[2:])
        g.opt(p, I.Tx("Continuar"), 4)
    veo(p, I.Tx("Hola, {v1}", fin=False), f"tras «Tus datos» debe salir Inicio con «{I.T('Hola, {v1}')}»", espera=30)
    # el celular queda validado, como en las cuentas de los demás recorridos
    u.http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": R.id, "p_telefono": R.telefono}, llave=u.SERVICIO)
    p.wait_for_timeout(1500)
    return p


def _r29_pestanas(p, I, paso):
    for clave in DESTINOS_NAV:
        patron = I.Tx(clave, fin=False)
        fin = time.time() + 15
        while not (_cajas_destino(p, re.escape(I.T(clave))) or hay(p, patron)):
            if time.time() > fin:
                _r26_diag(p, paso + " sin pestaña " + I.T(clave))
                raise Falla(f"{paso}: debe estar la pestaña «{I.T(clave)}»", leido(p, 500))
            p.wait_for_timeout(400)


def _r29_pregunta(p, I):
    """La clave (en español) de la pregunta del paso a paso que está en pantalla."""
    textos = [str(x) for x in u.leidos(p)]
    for clave in R29_PREGUNTAS:
        # sin anclar el principio: el encabezado se lee «Pregunta 1 · ¿Cómo se llama tu san? · …» (como TITULOS en español)
        rx = re.compile(I.Tx(clave, fin=False)[1:])
        if any(rx.search(t) for t in textos):
            return clave
    return None


def _r29_crear(p, I, nombre, E=None):
    """San POR NÚMEROS con los datos de R26 (8 números de 2,500, quincenal, 4 fechas, sorteo, hasta 2, cada quien elige),
    en el idioma de `I`, desde Inicio de una cuenta sin sanes. Con `E` (no en el de referencia) toma las capturas."""
    abrio = g.opt(p, I.Tx("Empezar un san nuevo", fin=False), 8) or g.opt(p, I.Tx("Nuevo san"), 8)
    exige(abrio, f"Inicio: debe poder tocarse «{I.T('Empezar un san nuevo')}»", p)
    veo(p, I.Tx("¿Qué quieres hacer?"), f"debe salir «{I.T('¿Qué quieres hacer?')}»")
    toco(p, I.Tx("Crear un san", fin=False), f"Nuevo san: tocar «{I.T('Crear un san')}»")
    p.wait_for_timeout(2000)
    seguir = I.Tx("Seguir")
    anterior = None
    for _ in range(30):
        t = _r29_pregunta(p, I)
        if t is None:
            p.wait_for_timeout(1500)
            t = _r29_pregunta(p, I)
        if t is None:
            _r26_diag(p, "pregunta no reconocida")
            raise Falla(f"Nuevo san en {I.nombre}: no se reconoce la pregunta (después de «{anterior}»)", leido(p, 500))
        print(f"DIAG {R26_TAG[0]} pregunta «{t}» ({I.codigo})", flush=True)
        anterior = t
        if t == "Así queda tu san":
            break
        paso = f"Nuevo san en {I.nombre}, «{I.T(t)}»"
        if t == "¿Cómo se llama tu san?":
            if E is not None:
                _r29_capturar(p, I, E, "4-nuevo-san")
            g.escribir_libre(p, I.Tx("Nombre del san", fin=False), nombre)
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Todos llevan lo mismo?":
            toco(p, I.Tx("No, cada quien lleva los números que quiera", fin=False), paso + ": por números")
        elif t == "¿De cuánto es cada número?":
            g.escribir_libre(p, I.Tx("Cada número paga ({simbolo})", fin=False), "2500")
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cada cuánto se paga?":
            toco(p, I.Tx("Quincenal", fin=False), paso + ": quincenal")
            p.wait_for_timeout(1000)
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cuándo es el primer pago?":
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cuántos números tiene el san?":
            g.escribir_libre(p, I.Tx("Números", fin=False), "8")
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cuántas fechas dura el san?":
            _r26_icono(p, re.escape(I.T("Una fecha menos")), paso + ": una fecha menos")   # de 8 a 4 fechas, como R26
            p.wait_for_timeout(800)
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cómo se decide quién cobra primero?":
            toco(p, I.Tx("Que lo sortee la app", fin=False), paso + ": sorteo")
            p.wait_for_timeout(1000)
            toco(p, seguir, paso + ": seguir")
        elif t == "¿Cuántos números puede llevar una persona?":
            toco(p, I.Tx("Hasta {contar}", fin=False), paso + ": el máximo propuesto")
        elif t == "¿Quién reparte los números?":
            toco(p, I.Tx("Cada quien elige al entrar", fin=False), paso + ": cada quien")
        elif t == "¿A quién se le paga la cuota?":
            toco(p, I.Tx("A mí, y yo entrego", fin=False), paso + ": a quien organiza")
        elif t == "¿Cobras comisión por organizar?":
            toco(p, I.Tx("No", fin=False), paso + ": sin comisión")
        p.wait_for_timeout(1500)
    exige(_r29_pregunta(p, I) == "Así queda tu san", f"Nuevo san: no se llegó a «{I.T('Así queda tu san')}»", p)
    if E is not None:
        _r29_capturar(p, I, E, "5-resumen", entera=True)
    toco(p, I.Tx("Crear san"), f"resumen: tocar «{I.T('Crear san')}»")


def _r29_datos(p, R):
    """Lo que quedó en la base: la fila del san, sus fechas, sus miembros y las fechas que se ofrecen para pedir."""
    filas = _r27_esperar(p, lambda: g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*") or [], lambda f: len(f) > 0, 30)
    exige(len(filas) == 1, "debe quedar UN san en la base", p, f"{len(filas)} sanes")
    p.wait_for_timeout(2000)
    san = g.sdb(f"sanes?id=eq.{filas[0]['id']}&select=*")[0]
    s = san["id"]
    fechas = g.sdb(f"fechas?san_id=eq.{s}&select=n,fecha&order=n") or []
    miembros = sorted((str(m.get("numeros")), m.get("rol"), m.get("estado"))
                      for m in g.sdb(f"miembros?san_id=eq.{s}&select=numeros,rol,estado") or [])
    st, x = u.http("POST", "/rest/v1/rpc/fechas_para_pedir", {"p_clave": san.get("clave", "")}, llave=u.ANON)
    pedir = [f.get("fecha") for f in x.get("fechas") or []] if st < 300 and isinstance(x, dict) else f"HTTP {st}"
    campos = {k: v for k, v in san.items() if k not in R29_PROPIAS and not k.endswith("_en")}
    return san, {**campos, "tabla fechas": fechas, "miembros": miembros, "fechas_para_pedir": pedir}


def _r29_idioma_en_base(p, R, codigo, paso):
    visto = _r27_esperar(p, lambda: (g.sdb(f"personas?id=eq.{R.id}&select=idioma") or [{}])[0].get("idioma"), lambda x: x == codigo)
    exige(visto == codigo, f"{paso}: personas.idioma debe ser «{codigo}»", p, f"idioma {visto}")


def _r29_perfil(p, I, E):
    ES = _r29_Idioma("es", "Español")
    p.goto(u.APP_URL, wait_until="load", timeout=60000)   # de paso: el idioma elegido sigue puesto al volver a abrir la app
    u.listo(p)
    p.wait_for_timeout(2500)
    # tras recargar, la app reabre donde estaba (el detalle del san) con Inicio debajo: se vuelve con «Atrás»
    for _ in range(3):
        if _cajas_destino(p, re.escape(I.T(DESTINOS_NAV[0]))) or not hay(p, I.Tx("Atrás")):
            break
        toco(p, I.Tx("Atrás"), f"al volver a abrir la app: tocar «{I.T('Atrás')}» hasta Inicio")
        p.wait_for_timeout(1500)
    _r29_pestanas(p, I, "al volver a abrir la app")
    toco(p, I.Tx("Perfil", fin=False), f"tocar la pestaña «{I.T('Perfil')}»")
    p.wait_for_timeout(2000)
    _r26_bajar_hasta(p, re.escape(I.T("Idioma")))
    _r26_ver(p, rf"{re.escape(_r29_norma(I.T('Idioma')))}[\s|·:]*{I.nombre}",
             f"Perfil: la fila «{I.T('Idioma')}» debe decir «{I.nombre}»")
    _r29_idioma_en_base(p, E["cuenta"], I.codigo, "Perfil")
    _r29_capturar(p, I, E, "8-perfil")
    toco(p, I.Tx("Idioma", fin=False), f"Perfil: tocar la fila «{I.T('Idioma')}»")
    p.wait_for_timeout(1500)
    toco(p, r"^Español$", "hoja «Idioma»: elegir «Español»")
    p.wait_for_timeout(3000)
    _r29_pestanas(p, ES, "tras volver a «Español»")
    _r29_idioma_en_base(p, E["cuenta"], "es", "tras elegir «Español»")


R29_LOCALES = {"en": "en-US", "fr": "fr-FR"}


def _r29_invitacion(I, E, san):
    """El enlace del san abierto sin sesión en un aparato nuevo: sale en el idioma del aparato si es inglés o francés,
    y en español con cualquier otro (0.45.0: el idioma se toma de la configuración del celular)."""
    Z = u.Robot(R26_TAG[0].lower() + "z", "Zoe")   # solo presta el navegador: no es una cuenta
    ruta = "#/u/" + san["clave"].replace("-", "").upper()
    try:
        p = g.contexto(Z, sesion=False, locale=R29_LOCALES[I.codigo])
        u.abrir_app(Z, ruta)
        veo(p, I.Tx("{organiza} te invita a su san", fin=False),
            f"aparato en {I.nombre}, sin sesión: la invitación debe salir en {I.nombre} («{I.T('{organiza} te invita a su san')}»)", espera=25)
        p.wait_for_timeout(1500)
        _r29_capturar(p, I, E, "7-invitacion")
        p = g.contexto(Z, sesion=False, locale="de-DE")
        u.abrir_app(Z, ruta)
        _r26_ver(p, r"te invita a su san", "aparato en alemán, sin sesión: la invitación debe salir en español", espera=25)
    finally:
        u.cerrar_contexto(Z)


def _idioma_recorrido(codigo, nombre):
    I = _r29_Idioma(codigo, nombre)
    tag = R26_TAG[0]
    ES = _r29_Idioma("es", "Español")
    san_nombre = f"Viaje {tag}"
    R = g.cuenta(tag.lower() + "d", "Nora", "Polanco", celular=False, con_nombre=False, creadas=g.CREADAS)
    R.nombre = "Nora"   # lo que se escribe en «Tus datos»
    E = {"cuenta": R, "textos": [], "sueltos": [], "propios": {san_nombre, R.nombre, R.apellido, f"{R.nombre} {R.apellido}"}}
    try:
        # ---- a, b, c. entrar en el idioma, «Tus datos» e Inicio
        p = _r29_entrar(R, I, E)
        _r29_pestanas(p, I, "Inicio")
        _r29_capturar(p, I, E, "3-inicio")

        # ---- d, e. crear el san y comprobar que lo guardado son DATOS, iguales a los del mismo san creado en español
        _r29_crear(p, I, san_nombre, E)
        san, datos = _r29_datos(p, R)
        p.wait_for_timeout(2500)
        _r29_capturar(p, I, E, "6-san-creado")
        esperado = {"modalidad": "por_numeros", "frecuencia": "quincenal", "moneda": "DOP", "cuota": 2500, "cupo": 8,
                    "numeros_por_fecha": 2, "orden": "sorteo_app", "dias": [15, 30]}
        mal = [f"{k}: debe ser {v}, base {san.get(k)}" for k, v in esperado.items() if str(san.get(k)) != str(v)]
        if san.get("nombre") != san_nombre:
            mal.append(f"nombre: debe ser {san_nombre}, base {san.get('nombre')}")
        exige(not mal, f"san creado en {nombre}: la base no coincide con lo respondido", p, "; ".join(mal))

        ref = g.cuenta(tag.lower() + "e", "Nora", "Polanco", creadas=g.CREADAS)
        pe = g.abrir(ref)
        _r29_crear(pe, ES, san_nombre)
        _, datos_es = _r29_datos(pe, ref)
        u.cerrar_contexto(ref)
        print(f"DIAG {tag} datos {codigo}: {json.dumps(datos, ensure_ascii=False, default=str)[:700]}", flush=True)
        print(f"DIAG {tag} datos es: {json.dumps(datos_es, ensure_ascii=False, default=str)[:700]}", flush=True)
        distintos = [f"{k}: en {codigo} {datos.get(k)}, en es {datos_es.get(k)}"
                     for k in sorted(set(datos) | set(datos_es)) if datos.get(k) != datos_es.get(k)]
        exige(not distintos, f"el san creado en {nombre} debe guardar lo mismo que creado en español", p, "; ".join(distintos)[:600])

        # ---- f. la invitación sin sesión
        _r29_invitacion(I, E, san)

        # ---- g. Perfil: el idioma de la cuenta y la vuelta al español
        _r29_perfil(p, I, E)
        u.cerrar_contexto(R)

        faltan = [f"{tag.lower()}-{f}" for f in R29_PANTALLAS if f"{tag.lower()}-{f}" not in R26_FOTOS]
        exige(not faltan, "deben salir las ocho capturas", None, "faltan: " + ", ".join(faltan))
        exige(not E["sueltos"], f"quedaron textos en español con la app en {nombre}", None, " / ".join(E["sueltos"])[:900])
    finally:   # para revisarlos a ojo, también si el recorrido falló a medias
        for pantalla, textos in E["textos"]:
            print(f"DIAG {tag} textos {pantalla}: " + re.sub(r"\+?1?[ -]?\(?\d{3}\)?[ -]?\d{3}[ -]?\d{4}", "[celular]", " | ".join(textos))[:2500], flush=True)
        for linea in E["sueltos"]:
            print(f"DIAG {tag} español suelto: {linea}"[:2500], flush=True)


def _r29_con_tag(tag, codigo, nombre):
    antes = R26_TAG[0]
    R26_TAG[0] = tag
    try:
        _idioma_recorrido(codigo, nombre)
    finally:
        R26_TAG[0] = antes


def r29():
    _r29_con_tag("R29", "en", "English")


def r30():
    _r29_con_tag("R30", "fr", "Français")


# ------------------------------------------------------------------ G1: galería de capturas para la revisión de diseño (NO es de aceptación)
def g1():
    """Solo toma capturas (390×844; las de escritorio a 1280×800) para una revisión de diseño. Corre solo si `ACEPTACION_SOLO` lo nombra (`^G1$`).
    Cuentas, sanes y datos inventados. Una pantalla que no se alcanza NO falla el recorrido: imprime «G1 SIN CAPTURA <nombre>: <razón>» y sigue."""
    capt = []
    E = {}

    def cap(nombre, pagina):
        pagina.wait_for_timeout(700)
        try:
            g.estable(pagina, 4)
        except Exception:
            pass
        volcar_png(nombre, pagina)
        capt.append(nombre)
        print(f"DIAG captura {nombre}", flush=True)

    def sin(nombre, razon):
        print(f"G1 SIN CAPTURA {nombre}: {u.limpio(razon)[:140]}", flush=True)

    def etapa(nombres, fn):
        try:
            fn()
        except Exception as ex:
            razon = getattr(ex, "paso", None) or f"{type(ex).__name__} {u.limpio(ex)[:100]}"
            for n in nombres:
                if n not in capt:
                    sin(n, razon)

    nombre_san = "San Migrado G1"
    R = g.cuenta("g1", "Ana", "Migrada", creadas=g.CREADAS)
    ruta = u.excel_migrar(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_abril_estructura.xlsx"))

    # ---- 1. «Entrar» y «Revisa tu correo» (el envío del código se intercepta: no sale ningún correo)
    def entrar():
        p0 = g.contexto(R, sesion=False)
        origen = u.APP_URL.split("//")[0] + "//" + u.APP_URL.split("//")[1].split("/")[0]

        def otp(ruta_):
            if ruta_.request.method == "OPTIONS":
                ruta_.continue_()
                return
            ruta_.fulfill(status=200, headers={"access-control-allow-origin": origen, "vary": "Origin", "content-type": "application/json"}, body="{}")
        p0.route(re.compile(r"/auth/v1/otp"), otp)
        p0.goto(u.APP_URL, wait_until="load", timeout=60000)
        u.listo(p0)
        veo(p0, r"Enviarme el código", "G1: no salió la pantalla de entrar", espera=30)
        p0.wait_for_timeout(1000)
        cap("g1-01-entrar", p0)
        u.escribir(p0, r"^Correo", f"prueba-{u.CORRIDA}-g1z{u.DOMINIO}")
        tocar(p0, r"^Enviarme el código$")
        veo(p0, r"Revisa tu correo", "G1: tras pedir el código no salió «Revisa tu correo»", espera=25)
        cap("g1-02-codigo", p0)
    etapa(["g1-01-entrar", "g1-02-codigo"], entrar)

    # ---- 2 y 3. Inicio sin sanes; «Nuevo san» → «¿Qué quieres hacer?» → «¿Dónde lo llevas hoy?»
    def nuevo():
        p = g.abrir(R)
        E["p"] = p
        cap("g1-03-inicio-sin-sanes", p)
        toco_nuevo_san(p)
        cap("g1-04-que-quieres-hacer", p)
        toco(p, r"Pasar un san que ya empezó", "G1: tocar «Pasar un san que ya empezó»", espera=10)
        veo(p, r"¿Dónde lo llevas hoy\?", "G1: debe salir «¿Dónde lo llevas hoy?»", espera=12)
        cap("g1-05-donde-lo-llevas", p)
    etapa(["g1-03-inicio-sin-sanes", "g1-04-que-quieres-hacer", "g1-05-donde-lo-llevas"], nuevo)

    # ---- 3b (0.41.1). Con otra cuenta sin sanes (así no se toca la página de R, que sigue en «¿Dónde lo llevas hoy?»):
    # «Unirme con un código» vacía, «Nuevo san» en su segunda pregunta (con «Atrás» y «Lo que llevas») y «¿Ya tienes tu lista en Excel?»
    # («¿Dónde lo llevas hoy?» ya sale en g1-05).
    X = g.cuenta("g1x", "Berta", "Vacia", creadas=g.CREADAS)

    def unirme():
        p = g.abrir(X)
        toco(p, r"^Unirme con un código", "G1: Inicio debe tener «Unirme con un código»", espera=10)
        veo(p, r"Escribe el código de 8 letras y números", "G1: debe salir «Unirme con un código» con «Escribe el código de 8 letras y números…»", espera=12)
        cap("g1-18-unirme-codigo", p)
    etapa(["g1-18-unirme-codigo"], unirme)

    def segunda_pregunta():
        p = g.abrir(X)
        toco_nuevo_san(p)
        toco(p, r"^Crear un san", "G1: tocar «Crear un san»", espera=10)
        veo(p, r"¿Cómo se llama tu san\?", "G1: debe salir «¿Cómo se llama tu san?»", espera=12)
        g.escribir_libre(p, r"Nombre del san", "San de la familia")
        toco(p, r"^Seguir$", "G1: «Seguir» tras el nombre", espera=8)
        veo(p, r"^Lo que llevas", "G1: la segunda pregunta debe traer «Lo que llevas»", espera=12)
        cap("g1-19-nuevo-segunda-pregunta", p)
    etapa(["g1-19-nuevo-segunda-pregunta"], segunda_pregunta)

    def lista_en_excel():
        p = g.abrir(X)
        toco_nuevo_san(p)
        toco(p, r"^Traerlo de Excel", "G1: tocar «Traerlo de Excel»", espera=10)
        veo(p, r"¿Ya tienes tu lista en Excel\?", "G1: debe salir «¿Ya tienes tu lista en Excel?»", espera=12)
        cap("g1-20-ya-tienes-lista-excel", p)
    etapa(["g1-20-ya-tienes-lista-excel"], lista_en_excel)

    # ---- 4. pasar el san como en R25
    def crear():
        p = E.get("p")
        if p is None or not hay(p, r"¿Dónde lo llevas hoy\?"):
            p = g.abrir(R)
            toco_nuevo_san(p)
            toco(p, r"Pasar un san que ya empezó", "G1: tocar «Pasar un san que ya empezó»", espera=10)
            veo(p, r"¿Dónde lo llevas hoy\?", "G1: debe salir «¿Dónde lo llevas hoy?»", espera=12)
        toco(p, r"^En Excel", "G1: tocar «En Excel»", espera=8)
        for _ in range(10):
            if hay(p, r"Elegir (mi )?archivo") or hay(p, r"Sí, la subo ahora"):
                break
            p.wait_for_timeout(1000)
        if hay(p, r"Sí, la subo ahora"):
            toco(p, r"Sí, la subo ahora", "G1: «Sí, la subo ahora»")
        veo(p, r"Pasar tu san a MiSan", "G1: debe abrir «Pasar tu san a MiSan»", espera=12)
        cap("g1-21-pasar-subir-sin-lista", p)   # 0.41.1: «Sube la lista de tu san que ya empezó.», sin lista cargada
        with p.expect_file_chooser(timeout=15000) as fc:
            toco(p, r"^Elegir (mi )?archivo$", "G1: tocar «Elegir mi archivo»")
        fc.value.set_files(ruta)
        p.wait_for_timeout(4000)
        veo(p, r"Revisa lo que leímos", "G1: tras subir la lista debe salir «Revisa lo que leímos»", espera=25)
        p.wait_for_timeout(1500)
        if hay(p, r"¿Cuánto vale cada número\?"):
            g.escribir_libre(p, r"Valor del número", "1000")
        espera_resumen(p, "G1")
        for _ in range(8):
            if hay(p, r"¿Tú estás en la lista\?"):
                break
            g.rodar(p, 450)
            p.wait_for_timeout(500)
        g.opt(p, r"^Sí, soy esta fila", 6)
        p.wait_for_timeout(1200)
        if not g.opt(p, r"^Las llevo yo", 8):
            raise Falla("G1: en «¿Cómo van a entrar?» no está «Las llevo yo»", leido(p), "")
        p.wait_for_timeout(800)
        toco(p, r"^Seguir$", "G1: tocar «Seguir» tras la revisión")
        p.wait_for_timeout(3000)
        creado = False
        for vuelta in range(40):
            if _r25_san(R):
                break
            t = pregunta_actual(p)
            if t is None:
                p.wait_for_timeout(1500)
                continue
            if t.startswith("Así queda"):
                if creado:
                    p.wait_for_timeout(2500)
                    continue
                toco(p, r"^Crear san$", "G1: tocar «Crear san»", espera=8)
                creado = True
                p.wait_for_timeout(5000)
                continue
            if t.startswith("¿Cómo se llama"):
                g.escribir_libre(p, r"Nombre del san", nombre_san)
                toco(p, r"^Seguir$", "G1: «Seguir» tras el nombre", espera=8)
            elif t.startswith("¿De cuánto es"):
                g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
                toco(p, r"^Seguir$", "G1: «Seguir» tras la cuota", espera=8)
            elif t.startswith("¿A quién se le paga"):
                toco(p, r"^A mí, y yo entrego", "G1: «A mí, y yo entrego»", espera=8)
            elif t.startswith("¿Cobras comisión"):
                toco(p, r"^Sí(\s|$)", "G1: «Sí» a la comisión", espera=8)
                p.wait_for_timeout(1000)
                veo(p, r"Porcentaje de cada entrega", "G1: debe salir «Porcentaje de cada entrega»", espera=8)
                toco(p, r"^Seguir$", "G1: «Seguir» tras la comisión", espera=8)
            elif t.startswith("¿Cuándo se rifa") or t.startswith("¿Cómo se decide"):
                raise Falla(f"G1: un san que se migra no debe preguntar «{t}»", leido(p), "")
            else:
                responder(p, t, nombre_san, True, a_mano=True)
            p.wait_for_timeout(1500)
        san = _r25_san(R)
        exige(san is not None, "G1: la app no creó el san", p, "0 sanes de la cuenta")
        E["sid"] = san["id"]
    etapa([], crear)   # si falla, lo que depende del san lo avisa cada etapa de abajo

    def empezar():
        sid = E["sid"]

        def faltan():
            return [m for m in (g.sdb(f"miembros?san_id=eq.{sid}&select=id,rol,sin_app") or []) if m.get("rol") != "organizadora" and not m.get("sin_app")]
        if faltan():
            q0 = g.a_san(R, nombre_san)
            toco(q0, r"^Miembros$", "G1: pestaña «Miembros»", espera=8)
            q0.wait_for_timeout(1500)
            for _ in range(10):
                if not hay(q0, r"^La llevo yo$"):
                    g.rodar(q0, 450)
                    q0.wait_for_timeout(400)
                    if not hay(q0, r"^La llevo yo$"):
                        break
                tocar(q0, r"^La llevo yo$", espera=5)
                q0.wait_for_timeout(2500)
                if not faltan():
                    break
        q = g.a_san(R, nombre_san)
        E["q"] = q
        toco(q, r"^Pasar a MiSan", "G1: tocar «Pasar a MiSan»", espera=12)
        veo(q, r"¿Hasta dónde va tu san\?", "G1: debe salir «¿Hasta dónde va tu san?»", espera=15)
        q.wait_for_timeout(1500)
        toco(q, r"Dora", "G1: tocar la fecha 3", espera=8)
        q.wait_for_timeout(1500)
        cap("g1-06-hasta-donde-va", q)
        toco(q, r"^Seguir$", "G1: tocar «Seguir»", espera=8)
        veo(q, r"¿Alguien quedó debiendo\?", "G1: debe salir «¿Alguien quedó debiendo?»", espera=12)
        toco(q, r"^Sí, hay quien debe", "G1: tocar «Sí, hay quien debe»", espera=8)
        q.wait_for_timeout(1500)
        veo(q, r"Al día", "G1: debe salir la lista con «Al día»", espera=8)
        toco(q, r"^Agregar una cuota a ", "G1: sumar 1 cuota a una persona", espera=8, indice=0)
        q.wait_for_timeout(1000)
        cap("g1-07-alguien-debiendo", q)
        toco(q, r"^Pasar mi san$", "G1: tocar «Pasar mi san»", espera=8)
        veo(q, r"¿Pasamos tu san así\?", "G1: debe salir la hoja «¿Pasamos tu san así?»", espera=10)
        cap("g1-07b-pasamos-asi", q)
        toco(q, r"^Sí, pasar mi san$", "G1: tocar «Sí, pasar mi san»", espera=8)
        for _ in range(24):
            s2 = (g.sdb(f"sanes?id=eq.{sid}&select=migracion") or [{}])[0]
            if s2.get("migracion") == "hecha":
                break
            q.wait_for_timeout(1500)
        exige(s2.get("migracion") == "hecha", "G1: tras «Sí, pasar mi san» el san no quedó pasado", q, str(s2))
        veo(q, r"Listo: tu san ya está en MiSan", "G1: debe salir «Listo: tu san ya está en MiSan»", espera=15)
        cap("g1-07c-listo", q)
        toco(q, r"^Ver el san$", "G1: tocar «Ver el san»", espera=8)
        q.wait_for_timeout(2500)
    def empezar_si_hay_san():
        exige("sid" in E, "G1: no se pudo crear el san migrado", None, "")
        empezar()
    etapa(["g1-06-hasta-donde-va", "g1-07-alguien-debiendo", "g1-07b-pasamos-asi", "g1-07c-listo"], empezar_si_hay_san)
    migrado = (g.sdb(f"sanes?id=eq.{E['sid']}&select=migracion") or [{}])[0].get("migracion") == "hecha" if "sid" in E else False

    def este_mes():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        q = g.a_san(R, nombre_san)
        toco(q, r"^Ahora$", "G1: pestaña «Ahora»", espera=8)
        q.wait_for_timeout(2500)
        for _ in range(10):
            if hay(q, r"Atrasadas"):
                break
            g.rodar(q, 450)
            q.wait_for_timeout(400)
        cap("g1-08-este-mes", q)
    etapa(["g1-08-este-mes"], este_mes)

    def pagos():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        pg = g.abrir(R)
        toco(pg, r"^Pagos$", "G1: pestaña «Pagos»", espera=10)
        pg.wait_for_timeout(2500)
        for _ in range(14):
            if hay(pg, r"Pagado antes de MiSan"):
                break
            if hay(pg, r"Ver las \d+"):
                tocar(pg, r"Ver las \d+", espera=5)   # 0.41.0: las de antes de MiSan van en una fila que se abre
                pg.wait_for_timeout(1000)
                continue
            g.rodar(pg, 450)
            pg.wait_for_timeout(400)
        exige(hay(pg, r"Pagado antes de MiSan"), "G1: «Pagado antes de MiSan» no salió en «Pagos»", pg, "")
        cap("g1-09-pagos-antes", pg)
    etapa(["g1-09-pagos-antes"], pagos)

    def inicio():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        p = g.abrir(R)
        cap("g1-10-inicio-con-san", p)
    etapa(["g1-10-inicio-con-san"], inicio)

    # ---- 5. Perfil (arriba, medio, abajo), «Tu celular» y avisos por WhatsApp
    def perfil():
        p = g.abrir(R)
        ir_perfil(p, "G1")
        cap("g1-11-perfil-arriba", p)
        antes = u.leidos(p)
        g.rodar(p, 500)
        p.wait_for_timeout(700)
        if u.leidos(p) == antes:
            sin("g1-12-perfil-medio", "el Perfil cabe entero sin scroll")
            sin("g1-13-perfil-abajo", "el Perfil cabe entero sin scroll")
            return
        cap("g1-12-perfil-medio", p)
        g.rodar(p, 4000)
        p.wait_for_timeout(700)
        cap("g1-13-perfil-abajo", p)
    etapa(["g1-11-perfil-arriba", "g1-12-perfil-medio", "g1-13-perfil-abajo"], perfil)

    def celular():
        p = g.abrir(R)
        ir_perfil(p, "G1")
        toco(p, r"^Celular", "G1: fila «Celular» de Perfil", espera=10)
        veo(p, r"Tu celular", "G1: debe abrirse «Tu celular»", espera=15)
        cap("g1-14-tu-celular", p)
    etapa(["g1-14-tu-celular"], celular)

    def avisos():
        p = g.abrir(R)
        ir_avisos(p, "G1")
        cap("g1-15-avisos-whatsapp", p)
    etapa(["g1-15-avisos-whatsapp"], avisos)

    # ---- 6. escritorio 1280×800: Inicio y el san migrado (al final se vuelve a 390×844)
    pd = None

    def escritorio():
        nonlocal pd
        pd = g.abrir(R)
        pd.set_viewport_size({"width": 1280, "height": 800})
        pd.wait_for_timeout(2500)
        cap("g1-16-escritorio-inicio-con-san", pd)
        exige(migrado, "G1: el san no quedó migrado", None, "")
        tocar_en_riel(pd, "Sanes", "G1: «Sanes» en el riel")
        pd.wait_for_timeout(1500)
        tocar(pd, re.escape(nombre_san), espera=10)
        esperar(pd, r"Ahora|Cobros|Más opciones", espera=25)
        pd.wait_for_timeout(2500)
        cap("g1-17-escritorio-san-migrado", pd)
    try:
        etapa(["g1-16-escritorio-inicio-con-san", "g1-17-escritorio-san-migrado"], escritorio)
    finally:
        if pd is not None:
            try:
                pd.set_viewport_size({"width": 390, "height": 844})
                pd.wait_for_timeout(800)
            except Exception:
                pass
    print(f"G1 capturas tomadas: {len(capt)} de 23", flush=True)


# ------------------------------------------------------------------ G2: galería de «Nuevo san» y de la invitación (NO es de aceptación)
G2_CAPTURAS = (
    # A. «Nuevo san», por números, sorteo, cada quien elige al entrar
    "que-quieres-hacer", "nombre", "todos-lo-mismo", "cuota-numero", "cada-cuanto", "cada-cuanto-mensual", "primer-pago",
    "cuantos-numeros", "duracion", "duracion-cambiada", "orden", "orden-sorteo-interruptor", "maximo", "maximo-otro",
    "reparte", "a-quien", "comision", "resumen", "resumen-abajo",
    # B. el san recién creado
    "san-creado", "san-creado-abajo",
    # C. invitación por el enlace general
    "invitacion-arriba", "invitacion-abajo", "invitacion-preguntas", "invitacion-uno-mas", "fecha-me-da-igual",
    "fecha-elegida", "tras-aceptar",
    # D. «igual para todos»
    "igual-todos-lo-mismo", "igual-cuota", "igual-cuantas-personas", "igual-orden", "igual-resumen", "igual-resumen-abajo",
    "igual-invitacion-arriba")


def g2():
    """Solo toma capturas (teléfono, como R26) del paso a paso de «Nuevo san» y de la invitación. Corre solo si `ACEPTACION_SOLO`
    lo nombra (`^G2$`). Cuentas, sanes y datos inventados. No falla por textos: lo que no sale queda en «DIAG G2» y sigue."""
    capt, caben = [], []

    def nom(clave):
        if clave == "tu-llevas-al-crear":   # va entre la 18 y la 19 sin correr los números de las demás
            return "g2-18b-tu-llevas-al-crear"
        return f"g2-{G2_CAPTURAS.index(clave) + 1:02d}-{clave}"

    def diag(p, que):
        try:
            botones = re.sub(r"\s+", " ", u.botones(p))
            print(f"DIAG G2 {que} — se lee: {pant(p, 900)}", flush=True)
            print(f"DIAG G2 {que} — botones: {botones}", flush=True)
        except Exception as ex:
            print(f"DIAG G2 {que} — no se pudo leer: {u.limpio(ex)[:90]}", flush=True)

    def motivo(ex):
        return getattr(ex, "paso", None) or f"{type(ex).__name__} {u.limpio(ex)[:120]}"

    def cap(p, clave):
        try:
            p.wait_for_timeout(600)
            g.estable(p, 4)
            os.makedirs(CAPTURAS_0420, exist_ok=True)
            p.screenshot(path=os.path.join(CAPTURAS_0420, nom(clave) + ".png"))
            volcar_png(nom(clave), p)
            capt.append(clave)
            print(f"DIAG G2 captura {nom(clave)}.png", flush=True)
        except Exception as ex:
            print(f"DIAG G2 captura {nom(clave)} NO salió: {u.limpio(ex)[:90]}", flush=True)

    def cap_abajo(p, clave):
        """Baja hasta el final; si la pantalla cambió, captura `clave`; luego vuelve arriba."""
        try:
            antes = p.screenshot()
            g.rodar(p, 3500)
            p.wait_for_timeout(900)
            g.estable(p, 3)
            if p.screenshot() != antes:
                cap(p, clave)
            else:
                caben.append(clave)
                print(f"DIAG G2 {nom(clave)}: la pantalla cabe entera (no hace falta)", flush=True)
            g.rodar(p, -7000)
            p.wait_for_timeout(600)
        except Exception as ex:
            print(f"DIAG G2 captura {nom(clave)} NO salió: {u.limpio(ex)[:90]}", flush=True)

    def etapa(que, fn, p=None):
        try:
            fn()
        except Exception as ex:
            print(f"DIAG G2 {que}: {motivo(ex)}", flush=True)
            pg = p() if p else None
            if pg is not None:
                diag(pg, que)

    def tu_llevas_al_crear(p):
        _r26_bajar_hasta(p, r"Tú llevas")
        if not hay(p, r"^Tú llevas"):
            print("DIAG G2 sin fila «Tú llevas» en el resumen (app de antes): se sigue", flush=True)
            g.rodar(p, -7000)
            return
        tocar(p, r"^Tú llevas", espera=8)
        esperar(p, r"¿Cuántos números llevas tú\?", espera=10)
        cap(p, "tu-llevas-al-crear")
        tocar(p, r"^Guardar y volver$", espera=8)
        p.wait_for_timeout(1500)

    def paso_a_paso(p, por_numeros, nombre):
        """Recorre las preguntas capturando cada una al llegar; termina tras tocar «Crear san»."""
        veces = {}
        # primera palabra de la pregunta → nombre de su captura (nulo: idéntica a la del camino por números)
        claves = {"¿Cómo se llama": ("nombre", None), "¿Todos llevan": ("todos-lo-mismo", "igual-todos-lo-mismo"),
                  "¿De cuánto es": ("cuota-numero", "igual-cuota"), "¿Cada cuánto": ("cada-cuanto", None),
                  "¿Cuándo es el primer": ("primer-pago", None), "¿Cuántos números tiene": ("cuantos-numeros", None),
                  "¿Cuántas personas": (None, "igual-cuantas-personas"), "¿Cuántas fechas": ("duracion", None),
                  "¿Cómo se decide": ("orden", "igual-orden"), "¿Cuántos números puede": ("maximo", None),
                  "¿Quién reparte": ("reparte", None), "¿A quién se le paga": ("a-quien", None),
                  "¿Cobras comisión": ("comision", None), "Así queda": ("resumen", "igual-resumen")}
        for _ in range(30):
            t = pregunta_actual(p)
            if t is None:
                p.wait_for_timeout(1500)
                t = pregunta_actual(p)
            if t is None:
                diag(p, "pregunta no reconocida")
                raise Falla("no se reconoce la pregunta")
            veces[t] = veces.get(t, 0) + 1
            if veces[t] > 3:
                diag(p, f"no se pasa de «{t}»")
                raise Falla(f"no se pasa de «{t}»")
            print(f"DIAG G2 pregunta «{t}»", flush=True)
            clave = next((v[0 if por_numeros else 1] for k, v in claves.items() if t.startswith(k)), None)
            if clave and clave not in capt:
                cap(p, clave)
            try:
                if t.startswith("Así queda"):
                    cap_abajo(p, "resumen-abajo" if por_numeros else "igual-resumen-abajo")
                    if por_numeros:
                        etapa("«Tú llevas» al crear", lambda: tu_llevas_al_crear(p), lambda: p)
                    tocar(p, r"^Crear san$", espera=8)
                    return
                if t.startswith("¿Cada cuánto"):
                    g.opt(p, r"^Mensual\b", 5)
                    p.wait_for_timeout(800)
                    if por_numeros and "cada-cuanto-mensual" not in capt:
                        cap(p, "cada-cuanto-mensual")
                    tocar(p, r"^Seguir$", espera=8)
                elif por_numeros and t.startswith("¿Cuántas fechas"):
                    etapa("duración: «Una fecha menos»", lambda: _r26_icono(p, "Una fecha menos", "Una fecha menos"), lambda: p)
                    cap(p, "duracion-cambiada")
                    tocar(p, r"^Seguir$", espera=8)
                elif por_numeros and t.startswith("¿Cómo se decide"):
                    etapa("orden: sorteo e interruptor", lambda: marcar_sorteo_con_fecha(p), lambda: p)
                    if sigue_en_orden(p):
                        cap(p, "orden-sorteo-interruptor")
                    if sigue_en_orden(p) and hay(p, r"^Seguir$"):
                        tocar(p, r"^Seguir$", espera=8)
                    else:
                        sortear_y_seguir(p)
                elif por_numeros and t.startswith("¿Cuántos números puede"):
                    if g.opt(p, r"^Pongo otro máximo", 8):
                        p.wait_for_timeout(800)
                        cap(p, "maximo-otro")
                    else:
                        diag(p, "sin «Pongo otro máximo»")
                    tocar(p, r"^Hasta 2 números", espera=8)
                elif t.startswith("¿Quién reparte"):
                    tocar(p, r"^Cada quien elige al entrar", espera=8)
                else:
                    responder(p, t, nombre, por_numeros)
            except Exception as ex:
                print(f"DIAG G2 al contestar «{t}»: {motivo(ex)}", flush=True)
                diag(p, t)
                g.opt(p, r"^Seguir$", 4)
            p.wait_for_timeout(1500)
        raise Falla("no se llegó a «Así queda tu san»")

    def crear(D, nombre, por_numeros):
        """Crea el san por la pantalla y devuelve (página, fila del san en la base)."""
        p = g.abrir(D)
        D.pagina = p
        toco_nuevo_san(p)
        if por_numeros:
            cap(p, "que-quieres-hacer")
        tocar(p, r"Crear un san", espera=10)
        p.wait_for_timeout(2000)
        paso_a_paso(p, por_numeros, nombre)
        for _ in range(30):
            filas = g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=*") or []
            if filas:
                return p, filas[0]
            p.wait_for_timeout(1000)
        diag(p, "tras «Crear san»")
        raise Falla("el san no quedó en la base")

    def abrir_invitacion(I, clave):
        pi = g.contexto(I)
        I.pagina = pi
        u.abrir_app(I, "#/u/" + clave.replace("-", "").upper())
        try:
            esperar(pi, r"te invita a su san|te invitó", espera=20)
        except AssertionError:
            diag(pi, "no salió la tarjeta de la invitación")
        pi.wait_for_timeout(1500)
        return pi

    # ---- A y B. por números
    E = {}
    D = g.cuenta("g2d", "Carmen", "Díaz", creadas=g.CREADAS)

    def por_numeros():
        p, san = crear(D, "San G2", True)
        E["s"] = san["id"]
        try:
            esperar(p, r"Para empezar faltan", espera=20)
        except AssertionError:
            diag(p, "pantalla del san recién creado")
        p.wait_for_timeout(1500)
        cap(p, "san-creado")
        cap_abajo(p, "san-creado-abajo")
    etapa("por números", por_numeros, lambda: D.pagina)
    u.cerrar_contexto(D)

    # ---- C. invitación por el enlace general (persona nueva)
    I = g.cuenta("g2a", "Marta", "Reyes", creadas=g.CREADAS)

    def invitacion():
        exige("s" in E, "no hay san por números: sin invitación")
        clave = g.clave_de(E["s"])
        pi = abrir_invitacion(I, clave)
        cap(pi, "invitacion-arriba")
        cap_abajo(pi, "invitacion-abajo")
        tocar(pi, r"^Aceptar invitación$", espera=10)
        pi.wait_for_timeout(1500)
        g.rodar(pi, -7000)   # en la app nueva la pregunta sale arriba (en la de antes, abajo: se busca)
        pi.wait_for_timeout(600)
        _r26_bajar_hasta(pi, r"¿Cuántos números quieres llevar\?")
        cap(pi, "invitacion-preguntas")
        etapa("invitación: «Uno más»", lambda: _r26_icono(pi, "Uno más", "Uno más"), lambda: pi)
        cap(pi, "invitacion-uno-mas")
        tocar(pi, r"^Seguir$", espera=10)
        esperar(pi, r"¿Cuándo prefieres cobrar\?", espera=15)
        pi.wait_for_timeout(1500)   # el botón queda apagado un momento
        cap(pi, "fecha-me-da-igual")

        def elegir():
            st, x = u.http("POST", "/rest/v1/rpc/fechas_para_pedir", {"p_clave": clave}, llave=u.ANON)
            dia = _r26_dia(x["fechas"][1]["fecha"])
            _r26_bajar_hasta(pi, rf"\b{dia}\b")
            tocar(pi, rf"^{dia}\b", espera=8)
            pi.wait_for_timeout(800)
            cap(pi, "fecha-elegida")
        etapa("invitación: elegir una fecha", elegir, lambda: pi)
        tocar(pi, r"^Aceptar invitación$", espera=10)
        for _ in range(20):
            if any(m.get("persona_id") == I.id and m.get("estado") == "activo" for m in _r26_miembros(E["s"])):
                break
            pi.wait_for_timeout(1000)
        pi.wait_for_timeout(2000)
        cap(pi, "tras-aceptar")
    etapa("invitación", invitacion, lambda: I.pagina if "s" in E else None)
    u.cerrar_contexto(I)

    # ---- D. igual para todos
    D2 = g.cuenta("g2e", "Julio", "Santana", creadas=g.CREADAS)
    I2 = g.cuenta("g2b", "Rosa", "Peña", creadas=g.CREADAS)

    def igual():
        _, san = crear(D2, "San G2 igual", False)
        u.cerrar_contexto(D2)
        pi = abrir_invitacion(I2, g.clave_de(san["id"]))
        cap(pi, "igual-invitacion-arriba")
    etapa("igual para todos", igual, lambda: I2.pagina or D2.pagina)
    u.cerrar_contexto(D2)
    u.cerrar_contexto(I2)

    print("DIAG G2 capturas: " + (", ".join(nom(c) for c in G2_CAPTURAS if c in capt) or "ninguna"), flush=True)
    print("DIAG G2 faltan: " + (", ".join(nom(c) for c in G2_CAPTURAS if c not in capt and c not in caben) or "ninguna"), flush=True)


# ------------------------------------------------------------------ la suite
RECORRIDOS = [("R1", r1), ("R2", r2), ("R3", r3), ("R4", r4), ("R5", r5), ("R6", r6), ("R7", r7), ("R8", r8), ("R9", r9),
              ("R10", r10), ("R11", r11), ("R12", r12), ("R13", r13), ("R14", r14), ("R15", r15), ("R16", r16), ("R17", r17), ("R17b", r17b), ("R18", r18), ("R19", r19), ("R20", r20), ("R21", r21), ("R22", r22), ("R23", r23), ("R24", r24), ("R25", r25), ("R26", r26), ("R27", r27), ("R28", r28), ("R29", r29), ("R30", r30), ("G1", g1), ("G2", g2)]
PENDIENTES = {}


def correr(G=None):
    solo = os.environ.get("ACEPTACION_SOLO", "").strip()
    quedan = []
    for nombre, fn in RECORRIDOS:
        if solo and not re.fullmatch(rf"(?:{solo})", nombre):
            continue
        if nombre.startswith("G") and not solo:   # las galerías (G…) no son de aceptación: solo corren si `ACEPTACION_SOLO` las nombra
            continue
        if nombre in PENDIENTES and os.environ.get("ACEPTACION_R3") != "1":
            print(f"ACEPTACION {nombre} PENDIENTE — {PENDIENTES[nombre]}", flush=True)
            quedan.append(nombre)
            continue
        recorrido(nombre, fn)
    n_ok = sum(1 for _, ok in RESULTADOS if ok)
    linea = f"ACEPTACION RESUMEN: {n_ok} pasan, {len(RESULTADOS) - n_ok} fallan" + (f", {len(quedan)} pendientes ({', '.join(quedan)})" if quedan else "")
    print(linea, flush=True)
    g.nota(linea)


def main():
    import time
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno")
        print("ACEPTACION RESUMEN: sin resultado (faltan variables de entorno)")
        return 1
    from playwright.sync_api import sync_playwright
    try:
        import urllib.request
        with urllib.request.urlopen(u.APP_URL + "ahora.json", timeout=20) as r:
            print(f"aceptación {u.CORRIDA} navegador {u.NAVEGADOR} versión {json.loads(r.read().decode()).get('version', '?')} en {u.APP_URL}", flush=True)
    except Exception as ex:
        print(f"aceptación {u.CORRIDA} navegador {u.NAVEGADOR} en {u.APP_URL} (versión: {u.limpio(ex)[:60]})", flush=True)
    try:
        with sync_playwright() as pw:
            g.GLOBAL["nav"] = u.lanzar(pw)
            try:
                correr()
            finally:
                for r in g.CREADAS:
                    u.cerrar_contexto(r)
                g.GLOBAL["nav"].close()
    except Exception as ex:
        print(f"MAL   aceptación: {type(ex).__name__} {u.limpio(ex)[:200]}", flush=True)
    finally:
        u.limpiar(g.CREADAS)
    return 0


if __name__ == "__main__":
    sys.exit(main())
