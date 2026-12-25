"""R29 y R30: la app en inglés y en francés."""
import json
import os
import re
import time

import galeria as g
import util as u
from util import hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido
from aceptacion_partes.asistente import toco, veo
from aceptacion_partes.ayudas_de_pagos import armar_textos
from aceptacion_partes.ayudas_de_capturas import volcar_png
from aceptacion_partes.back_office import codigo_correo
from aceptacion_partes.escritorio import DESTINOS_NAV, _cajas_destino
from aceptacion_partes.por_numeros import R26_FOTOS, R26_TAG, _r26_bajar_hasta, _r26_diag, _r26_icono, _r26_ver
from aceptacion_partes.tu_llevas_y_dolares import _r27_esperar


# ------------------------------------------------------------------ R29 y R30: 0.45.0, la app en inglés (R29) y en francés (R30)
CAPTURAS_0450 = os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "capturas-0450")
IDIOMAS_DIR = os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "..", "assets", "idiomas")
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
        campo = p.get_by_role("textbox", name=re.compile(I.Tx("Código", fin=False))).first
    else:   # el campo del código puede no llevar su nombre: es el único (o el primero) de la pantalla
        _r26_diag(p, "campo del código sin nombre")
        campo = p.get_by_role("textbox").first
    campo.click(force=True)
    p.wait_for_timeout(400)
    p.keyboard.type(cod, delay=60)   # tecla a tecla: vale para un solo campo o para casillas, de 6 u 8 cifras
    p.wait_for_timeout(1500)
    g.opt(p, I.Tx("Entrar"), 3)   # si no entró solo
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
