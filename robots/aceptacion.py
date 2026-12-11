#!/usr/bin/env python3
"""Suite FIJA de aceptación de MiSan (ver /home/claude/RECORRIDOS_ACEPTACION.md).

Cada recorrido (R1, R2, ...) termina en un ESTADO FINAL que se comprueba en pantalla Y en la base. Imprime UNA línea:
    ACEPTACION R1 PASA
    ACEPTACION R1 FALLA — paso «…» — se lee «…» — base: …
y al final `ACEPTACION RESUMEN: n pasan, m fallan`.

Se ejecuta con el flujo de la galería: si existe el archivo `robots/MODO_ACEPTACION`, `galeria.py` corre esta suite en vez de
la galería (sin la siembra grande) y publica las capturas del estado final + INDICE.md.  También sirve en local:
    APP_URL=https://…/ NAVEGADOR=webkit python3 robots/aceptacion.py
La dirección base sale de la variable de entorno APP_URL (por defecto la beta). Cada recorrido usa sus propias cuentas robot
(hay tope de 10 sanes nuevos al día por cuenta). Reutiliza las funciones de galeria.py.
"""
import json
import os
import re
import sys
import urllib.parse
import zipfile
from datetime import timedelta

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
           r"¿Cuántas personas son\?|¿Cuántos números tiene el san\?|En cada fecha, ¿cuántos números cobran\?|"
           r"¿Cuántos números puede llevar una persona\?|¿Quién reparte los números\?|¿Cómo se decide quién cobra primero\?|"
           r"¿Cuándo se rifa\?|¿A quién se le paga la cuota\?|¿Cobras comisión por organizar\?|Así queda tu san")


def crear_por_pasos(R, rama, nombre, nombre_foto):
    """Recorre Nuevo san → … → «Crear san»; devuelve (página, vio_creando)."""
    por_numeros = rama == "numeros"
    p = g.abrir(R)
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    esperar(p, r"¿Qué quieres hacer\?", espera=12)
    tocar(p, r"Crear un san")
    p.wait_for_timeout(2000)
    ultima = ""
    for _ in range(24):
        t = next((x for x in u.leidos(p) for m in [re.search(TITULOS, x)] if m), None)
        if t is None:
            p.wait_for_timeout(1500)
            t = next((x for x in u.leidos(p) for m in [re.search(TITULOS, x)] if m), None)
            exige(t is not None, f"{rama}: no se reconoce la pregunta", p)
        m = re.search(TITULOS, t).group(0)
        ultima = m
        if m.startswith("Así queda"):
            break
        if m.startswith("¿Cómo se llama"):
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
        elif m.startswith("En cada fecha"):
            tocar(p, r"^Varios en la misma fecha", espera=8); p.wait_for_timeout(1200)
            tocar(p, r"^4 por fecha", espera=8)
        elif m.startswith("¿Cuántos números puede"):
            tocar(p, r"^Pongo otro máximo", espera=8); p.wait_for_timeout(800)
            tocar(p, r"^Seguir$|^Guardar y volver$", espera=8)
        elif m.startswith("¿Quién reparte"):
            tocar(p, r"^Yo los asigno", espera=8)
        elif m.startswith("¿Cómo se decide"):
            tocar(p, r"^Que lo sortee la app", espera=8)
        elif m.startswith("¿A quién se le paga"):
            tocar(p, r"^A mí, y yo entrego", espera=8)
        elif m.startswith("¿Cobras comisión"):
            tocar(p, r"^No\b", espera=8)
        elif m.startswith("¿Cuándo se rifa"):
            raise Falla("se preguntó «¿Cuándo se rifa?» (ya no debe)", leido(p))
        p.wait_for_timeout(1500)
    exige(ultima.startswith("Así queda"), f"{rama}: no se llegó a «Así queda tu san»", p)
    g.foto(p, f"{nombre_foto}-resumen", f"{rama}: «Así queda tu san»", "paso a paso", abajo=False)
    # «Crear san»: se debe ver «Creando tu san…»
    tocar(p, r"^Crear san$", espera=8)
    visto = False
    for _ in range(14):
        if hay(p, r"Creando tu san"):
            visto = True
            break
        p.wait_for_timeout(150)
    return p, visto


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
    exige(re.search(r"¿Cómo vas a llenar tu san\?|Agregar personas|Invitar|Armar el san", final) is not None,
          f"{rama}: la pantalla final debe permitir llenar el san", p, base)
    exige(visto, f"{rama}: durante la creación se debe ver «Creando tu san…»", p, base)


def r1():
    R = g.cuenta("r1", "Rosa", "Uno", creadas=g.CREADAS)
    p, visto = crear_por_pasos(R, "igual", "San R1", "r1")
    comprobar_san(R, "San R1", {"nombre": "San R1", "modalidad": "igual", "frecuencia": "mensual", "cuota": 2500, "cupo": 6, "ganancia": 0}, p, visto, "R1")


def r2():
    R = g.cuenta("r2", "Rosa", "Dos", creadas=g.CREADAS)
    p, visto = crear_por_pasos(R, "numeros", "San R2", "r2")
    comprobar_san(R, "San R2", {"nombre": "San R2", "modalidad": "por_numeros", "frecuencia": "mensual", "cuota": 2500, "cupo": 8, "numeros_por_fecha": 4}, p, visto, "R2")


# ------------------------------------------------------------------ R4: agregar persona con su enlace
def miembros_de(s):
    return g.sdb(f"miembros?san_id=eq.{s}&select=id,nombre,estado,numeros,persona_id,rol")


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


def r4():
    D = g.cuenta("r4d", "Carmen", "Cuatro", creadas=g.CREADAS)
    I = g.cuenta("r4i", "Yaritza", "Invitada", creadas=g.CREADAS)
    s = g.crear_san(D, "San R4", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = g.a_san(D, "San R4")
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        if g.opt(q, patron, 5):
            break
    esperar(q, r"Armar el san", espera=25)
    q.wait_for_timeout(1500)
    # persona 1 (la que va a aceptar): «Agregar» y «Enviarle la invitación por WhatsApp» en ESE toque
    hoja_agregar(q)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Yaritza")
    g.capturado(q)
    tocar(q, r"^Agregar$", espera=8)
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
    # la invitada abre el enlace y ve lo suyo
    pi = g.contexto(I)
    I.pagina = pi
    u.abrir_app(I, "#/u/" + cod1)
    esperar(pi, r"te invitó|te invita a su san|[Ii]nvitación", espera=20)
    pi.wait_for_timeout(2500)
    tarjeta = " | ".join(u.leidos(pi))
    for rotulo, rx in (("lo que paga", r"Pagas RD\$[\d,]+"), ("lo que cobra", r"Cobras RD\$[\d,]+ una vez"), ("su fecha o su frase", r"Tu fecha de cobro:|Tu fecha sale por sorteo|Tu fecha la pone")):
        exige(re.search(rx, tarjeta) is not None, f"la tarjeta de la invitada debe mostrar {rotulo}", pi, "")
    exige("Ya no quedan lugares" not in tarjeta, "la tarjeta no debe decir «Ya no quedan lugares»", pi, "")
    g.foto(pi, "r4-tarjeta-invitada", "R4: lo que ve la invitada en su enlace personal", "enlace personal", abajo=True)
    tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(3500)
    mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), None)
    exige(mm is not None and mm["estado"] == "activo" and mm.get("persona_id") == I.id, "al aceptar, la invitada queda activa y ligada a su cuenta", pi,
          f"estado {mm['estado'] if mm else '-'}, persona ligada {'sí' if mm and mm.get('persona_id') else 'no'}")
    # quien organiza vuelve a Armar: «Aceptó» con su nombre
    q = g.a_san(D, "San R4")
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        if g.opt(q, patron, 5):
            break
    esperar(q, r"Armar el san", espera=25)
    q.wait_for_timeout(2000)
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
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    esperar(p, r"¿Qué quieres hacer\?", espera=12)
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
    esperar(q, r"Cobros|Más opciones|¿Cómo vas a cobrar en", espera=25)
    if hay(q, r"¿Cómo vas a cobrar en"):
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


RECORRIDOS = [("R1", r1), ("R2", r2), ("R4", r4), ("R9", r9)]


def correr(G=None):
    """Llamado por galeria.py en modo aceptación (ya hay navegador lanzado)."""
    for nombre, fn in RECORRIDOS:
        recorrido(nombre, fn)
    n_ok = sum(1 for _, ok in RESULTADOS if ok)
    linea = f"ACEPTACION RESUMEN: {n_ok} pasan, {len(RESULTADOS) - n_ok} fallan"
    print(linea, flush=True)
    g.nota(linea)


if __name__ == "__main__":
    open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "MODO_ACEPTACION"), "a").close()
    try:
        sys.exit(g.main())
    finally:
        pass
