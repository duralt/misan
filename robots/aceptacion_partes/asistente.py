"""El paso a paso de «Nuevo san» (R1, R2) y las ayudas para crear, comprobar y armar un san."""
import re

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import Falla, exige, leido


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
