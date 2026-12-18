"""Piezas comunes de los robots: cuentas de prueba, navegador, y cómo tocar y leer una app Flutter web.

Reglas (ver ../supabase/nube/README.md): solo cuentas prueba-<corrida>-<letra>@misan.test creadas aquí,
nada de llaves, JWT ni teléfonos en la salida, y limpieza siempre en un `finally`.
"""
import json
import os
import re
import secrets
import string
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "supabase", "nube"))
import pruebas_nube as pn  # noqa: E402  (se importa, no se modifica)

http, msg, limpio, lista = pn.http, pn.msg, pn.limpio, pn.lista
ok, fallo, salto, chk, Corte = pn.ok, pn.fallo, pn.salto, pn.chk, pn.Corte
URL, ANON, SERVICIO, CORRIDA, DOMINIO = pn.URL, pn.ANON, pn.SERVICIO, pn.CORRIDA, pn.DOMINIO
APP_URL = os.environ.get("APP_URL", "https://duralt.github.io/misan/beta/")
if not APP_URL.endswith("/"):
    APP_URL += "/"
REF = URL.split("//")[-1].split(".")[0] if URL else ""
NAVEGADOR = os.environ.get("NAVEGADOR", "chromium").strip().lower() or "chromium"
SALIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "salida", NAVEGADOR)
os.makedirs(SALIDA, exist_ok=True)
ZONA = "America/Santo_Domingo"   # la zona de República Dominicana (UTC-4, sin horario de verano): TODO contexto del navegador la usa
DISPOSITIVO = {}      # lo llena lanzar(): perfil de iPhone en WebKit, vacío en Chromium
TACTIL = [False]


def hoy_rd():
    """«Hoy» en República Dominicana (UTC-4 todo el año), no el de la máquina que corre los robots (UTC)."""
    import datetime as _d
    return _d.datetime.now(_d.timezone(_d.timedelta(hours=-4))).date()


def lanzar(pw):
    """Lanza el navegador de NAVEGADOR. Con webkit (motor de Safari, NO un iPhone real) usa el perfil de iPhone."""
    if NAVEGADOR == "webkit":
        nombres = sorted((n for n in pw.devices if re.fullmatch(r"iPhone \d+( Pro| Plus| Pro Max)?", n)),
                         key=lambda n: (int(re.search(r"\d+", n).group()), n))
        nombre = "iPhone 15" if "iPhone 15" in pw.devices else (nombres[-1] if nombres else None)
        if nombre:
            DISPOSITIVO.update(pw.devices[nombre])
            DISPOSITIVO.pop("default_browser_type", None)
            TACTIL[0] = bool(DISPOSITIVO.get("has_touch"))
            print(f"perfil de dispositivo: {nombre}", flush=True)
        return pw.webkit.launch()
    return pw.chromium.launch(args=["--no-sandbox"])


# ---------------------------------------------------------------- cuentas
class Robot(pn.Persona):
    """Una cuenta de prueba con su navegador aparte."""

    def __init__(self, letra, nombre):
        super().__init__(letra, nombre)
        self.sesion = None      # la respuesta de token?grant_type=password (nunca se imprime)
        self.contexto = None
        self.pagina = None
        self.errores = []
        self.n = 0


def crear_cuenta(p):
    st, r = http("POST", "/auth/v1/admin/users", {
        "email": p.correo, "password": p.clave, "email_confirm": True,
        "phone": p.telefono.lstrip("+"), "phone_confirm": True,
        "user_metadata": {"nombre": p.nombre, "apellido": "Robot"},
    }, llave=SERVICIO)
    if st >= 300 or not isinstance(r, dict) or "id" not in r:
        raise RuntimeError(f"no se pudo crear la cuenta {p.letra}: {st} {msg(r)}")
    p.id = r["id"]
    st, r = http("POST", "/auth/v1/token?grant_type=password", {"email": p.correo, "password": p.clave}, llave=ANON)
    if st >= 300 or not isinstance(r, dict) or "access_token" not in r:
        raise RuntimeError(f"no entró la cuenta {p.letra}: {st} {msg(r)}")
    p.sesion = r
    p.jwt = r["access_token"]
    st, r = http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": p.id, "p_telefono": p.telefono}, llave=SERVICIO)
    if st >= 300:
        salto(f"validar_telefono de {p.letra}", f"{st} {limpio(msg(r))}")


def limpiar(creadas):
    """Borra los sanes y las cuentas de ESTA corrida (nunca otras) y comprueba que ya no existen."""
    sucio = False
    for p in creadas:
        try:
            pn.borrar_sanes_de(p.id, p.correo, CORRIDA)
        except Exception as e:
            sucio = True
            print(f"MAL   limpieza de sanes: {limpio(e)}", flush=True)
    for p in creadas:
        try:
            st, r = pn.borrar_cuenta(p.id, p.correo, CORRIDA)
            if st >= 300:
                sucio = True
                print(f"MAL   limpieza: no se pudo borrar la cuenta {p.letra}: {st} {limpio(msg(r))}", flush=True)
        except Exception as e:
            sucio = True
            print(f"MAL   limpieza: {limpio(e)}", flush=True)
    quedan = 0
    for p in creadas:
        st, _ = http("GET", f"/auth/v1/admin/users/{p.id}", llave=SERVICIO)
        quedan += st < 300
    if quedan:
        sucio = True
        print(f"MAL   quedan {quedan} cuenta(s) de esta corrida", flush=True)
    else:
        ok("limpieza: no queda ninguna cuenta de esta corrida")
    print(f"limpieza: {'con restos' if sucio else 'completa'}", flush=True)
    return sucio


# ---------------------------------------------------------------- navegador
# FORMATO QUE FUNCIONA (averiguado leyendo el código publicado): supabase_flutter 2.18 en web guarda la sesión
# DIRECTO en window.localStorage['sb-<ref>-auth-token'] (sin el prefijo «flutter.» de shared_preferences)
# y el valor es el JSON de la sesión tal cual (la respuesta de token?grant_type=password), una sola vez codificado.
def script_sesion(sesion, variante=None):
    """Inyecta la sesión antes de que arranque la app (solo si no hay ya una: una recarga no pisa la renovada)."""
    clave = f"sb-{REF}-auth-token"
    return ("(()=>{try{const k=%s,v=%s;if(!localStorage.getItem(k))localStorage.setItem(k,v);}catch(e){}})();"
            % (json.dumps(clave), json.dumps(json.dumps(sesion))))


def abrir_contexto(navegador, robot, con_sesion=True, variante=None):
    if robot.contexto:
        try:
            robot.contexto.close()
        except Exception:
            pass
    if DISPOSITIVO:
        ctx = navegador.new_context(**DISPOSITIVO, locale="es-DO", timezone_id=ZONA)
    else:
        ctx = navegador.new_context(viewport={"width": 390, "height": 844}, device_scale_factor=1, locale="es-DO", timezone_id=ZONA,
                                    is_mobile=False)
    ctx.set_default_timeout(15000)
    if con_sesion and robot.sesion:
        ctx.add_init_script(script_sesion(robot.sesion, variante))
    pagina = ctx.new_page()
    robot.errores = []
    pagina.on("console", lambda m: robot.errores.append(f"console: {m.text}") if m.type == "error" else None)
    pagina.on("pageerror", lambda e: robot.errores.append(f"pageerror: {e}"))
    robot.red = []
    robot.consola = []
    pagina.on("response", lambda r: robot.red.append(f"{r.request.method} {r.url.split('?')[0].split('//')[-1][-60:]}"
                                                    f"{'?' + r.url.split('?')[1][:30] if '?' in r.url and 'auth' in r.url else ''} {r.status}"))
    pagina.on("console", lambda m: robot.consola.append(f"{m.type}: {m.text}"))
    robot.contexto, robot.pagina = ctx, pagina
    return pagina


def cerrar_contexto(robot):
    try:
        if robot.contexto:
            robot.contexto.close()
    except Exception:
        pass
    robot.contexto = robot.pagina = None


def foto(robot, paso):
    robot.n += 1
    ruta = os.path.join(SALIDA, f"{robot.nombre.lower()}-{robot.n:02d}-{re.sub(r'[^a-z0-9]+', '-', paso.lower()).strip('-')[:40]}.png")
    try:
        robot.pagina.screenshot(path=ruta)
    except Exception as e:
        print(f"      (sin captura: {limpio(e)})", flush=True)


def leidos(pagina):
    """Los textos que la app deja leer (semántica de Flutter), uno por nodo, sin repetir seguidos."""
    try:
        v = pagina.evaluate("""() => {
          const fuera = [];
          // Los títulos de grupo son encabezados de verdad (<h2 id="flt-semantic-node-N">), no <flt-semantics>: se leen también.
          const esNodo = (n) => n.tagName.toLowerCase() === 'flt-semantics' || (n.id || '').startsWith('flt-semantic-node-');
          for (const e of document.querySelectorAll('flt-semantics, [id^="flt-semantic-node-"]')) {
            let t = e.getAttribute('aria-label') || '';
            if (!t) for (const n of e.childNodes) {
              if (n.nodeType === 3) t += n.textContent;
              else if (n.nodeType === 1 && !esNodo(n)) t += n.textContent;
            }
            t = t.trim();
            if (t) fuera.push(t);
          }
          return fuera;
        }""")
    except Exception:
        return []
    sal = []
    for t in v:
        if not sal or sal[-1] != t:
            sal.append(t)
    return sal


def volcado(pagina, tope=700):
    return limpio(" | ".join(leidos(pagina))[:tope * 2])[:tope]


def hay(pagina, patron):
    rx = re.compile(patron)
    return any(rx.search(t) for t in leidos(pagina))


def esperar(pagina, patron, espera=15):
    """Espera a que salga un texto; devuelve la línea que coincidió."""
    rx = re.compile(patron)
    fin = time.time() + espera
    while True:
        for t in leidos(pagina):
            if rx.search(t):
                return t
        if time.time() > fin:
            raise AssertionError(f"no salió «{patron}». Se lee: {volcado(pagina)}")
        pagina.wait_for_timeout(400)


def esperar_sin(pagina, patron, espera=15):
    rx = re.compile(patron)
    fin = time.time() + espera
    while any(rx.search(t) for t in leidos(pagina)):
        if time.time() > fin:
            raise AssertionError(f"sigue saliendo «{patron}»")
        pagina.wait_for_timeout(400)


def _candidatos(pagina, rx):
    return [pagina.get_by_role("button", name=rx), pagina.get_by_role("link", name=rx),
            pagina.get_by_role("menuitem", name=rx), pagina.get_by_role("tab", name=rx),
            pagina.get_by_role("radio", name=rx), pagina.get_by_role("checkbox", name=rx),
            pagina.get_by_text(rx)]


def _a_la_vista(pagina, el):
    """Si el nodo queda debajo de la pantalla (lista larga), baja con la rueda hasta verlo."""
    for _ in range(8):
        try:
            caja = el.bounding_box()
        except Exception:
            return
        vp = pagina.viewport_size or {"width": 390, "height": 844}
        if not caja or caja["y"] + caja["height"] <= vp["height"] - 14:
            return
        try:
            pagina.mouse.move(vp["width"] / 2, vp["height"] / 2)
            pagina.mouse.wheel(0, 380)
        except Exception:
            pagina.evaluate("window.scrollBy(0, 380)")
        pagina.wait_for_timeout(350)


def caja_quieta(loc, maximo=3.0, tolerancia=1.0, pausa_ms=150):
    """Espera a que la caja del nodo esté QUIETA: dos lecturas de bounding_box() separadas `pausa_ms` ms que coincidan
    dentro de `tolerancia` px. Si no coinciden repite hasta `maximo` segundos y devuelve la última caja (o None si no hay).
    Se usa justo antes de pulsar por coordenadas: si el contenido se está moviendo (un resumen que aparece y empuja
    todo hacia abajo), el toque caería en otro sitio."""
    fin = time.time() + maximo
    antes = None
    while True:
        try:
            ahora = loc.bounding_box()
        except Exception:
            ahora = None
        if antes and ahora and all(abs(antes[k] - ahora[k]) <= tolerancia for k in ("x", "y", "width", "height")):
            return ahora
        if time.time() >= fin:
            return ahora or antes
        antes = ahora
        loc.page.wait_for_timeout(pausa_ms)


def pulsar(el, doble=False):
    """El único lugar donde se toca un nodo: con pantalla táctil (perfil de iPhone) es tap, si no, clic."""
    for fuerza in (False, True):
        try:
            caja_quieta(el)   # no se pulsa mientras la pantalla se mueve
            if TACTIL[0] and doble:
                # dos toques seguidos en el mismo punto (sin volver a buscar el nodo: su nombre cambia con el primero)
                caja = caja_quieta(el)
                x, y = caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2
                el.page.touchscreen.tap(x, y)
                el.page.wait_for_timeout(150)   # a 0 ms WebKit lo toma como gesto de doble toque y no como clics
                el.page.touchscreen.tap(x, y)
            elif TACTIL[0]:
                el.tap(timeout=2500, force=fuerza)
            elif doble:
                el.dblclick(timeout=2500, force=fuerza)
            else:
                el.click(timeout=2500, force=fuerza)
            return
        except Exception:
            if fuerza:
                raise


def tocar(pagina, patron, espera=15, indice=0, doble=False):
    rx = re.compile(patron)
    fin = time.time() + espera
    while True:
        for loc in _candidatos(pagina, rx):
            try:
                if loc.count() > indice:
                    el = loc.nth(indice)
                    _a_la_vista(pagina, el)
                    pulsar(el, doble)
                    return
            except Exception:
                pass
        if time.time() > fin:
            raise AssertionError(f"no se pudo tocar «{patron}». Se lee: {volcado(pagina)}")
        pagina.wait_for_timeout(400)


def escribir(pagina, etiqueta, texto, espera=15):
    """Toca el campo y escribe; comprueba en el campo de verdad (el que Flutter pone al enfocar) y reintenta."""
    rx = re.compile(etiqueta)
    fin = time.time() + espera
    while True:
        for loc in (pagina.get_by_role("textbox", name=rx), pagina.get_by_label(rx)):
            try:
                if loc.count() > 0:
                    loc.first.click(timeout=2500, force=True)
                    pagina.wait_for_timeout(400)
                    pagina.keyboard.press("Control+A")
                    pagina.keyboard.type(texto, delay=15)
                    pagina.wait_for_timeout(300)
                    valor = pagina.evaluate("() => { const e = document.activeElement; return e && 'value' in e ? e.value : null; }")
                    if valor == texto:
                        return
            except Exception:
                pass
        if time.time() > fin:
            raise AssertionError(f"no se pudo escribir en «{etiqueta}». Se lee: {volcado(pagina)}")
        try:   # pantalla corta (iPhone): el campo puede estar bajo el borde y la lista aún no lo construye
            if not any(l.count() for l in (pagina.get_by_role("textbox", name=rx), pagina.get_by_label(rx))):
                pagina.mouse.wheel(0, 250)
        except Exception:
            pass
        pagina.wait_for_timeout(500)


def listo(pagina, espera=45):
    """Espera a que la app deje de cargar y a que su semántica esté encendida."""
    fin = time.time() + espera
    forzado = False
    while True:
        n = pagina.locator("flt-semantics").count()
        if n > 3:
            return
        if n == 0 and not forzado and time.time() > fin - espera + 10:
            try:
                pagina.locator("flt-semantics-placeholder").first.click(force=True, timeout=2000)
            except Exception:
                pass
            forzado = True
        if time.time() > fin:
            try:
                info = pagina.evaluate("() => (location.href.split('#')[1] || '') + ' | semántica=' + document.querySelectorAll('flt-semantics').length"
                                       " + ' | glass=' + document.querySelectorAll('flt-glass-pane').length + ' | texto=' + document.body.innerText.slice(0, 80)")
            except Exception as ex:
                info = "página no disponible: " + type(ex).__name__
            raise AssertionError("la app no mostró nada que se pueda leer (" + limpio(info) + ")")
        pagina.wait_for_timeout(500)


def abrir_app(robot, ruta=""):
    pagina = robot.pagina
    pagina.goto(APP_URL + ruta, wait_until="load", timeout=60000)
    listo(pagina)
    pagina.wait_for_timeout(1500)
    # la primera vez que una cuenta entra sale el aviso de términos: se acepta («Acepto y sigo»)
    try:
        tocar(pagina, r"^Acepto y sigo$", espera=4)
        pagina.wait_for_timeout(1500)
    except AssertionError:
        pass


def errores_de(robot, donde):
    """Los errores de consola o de página que salieron (cada uno cuenta como MAL, una sola vez)."""
    vistos = set()
    for e in robot.errores:
        c = limpio(e)[:200]
        if c not in vistos:
            vistos.add(c)
            fallo(f"{robot.nombre}: error del navegador {donde}", c)
    robot.errores = []


def paso(robot, que, fn, corta=True):
    """Corre un paso: si falla deja captura y MAL (con lo que se lee), y corta el bloque si `corta`."""
    try:
        r = fn()
        ok(f"{robot.nombre}: {que}")
        foto(robot, que)
        errores_de(robot, que)
        return r
    except Exception as e:
        foto(robot, "mal-" + que)
        fallo(f"{robot.nombre}: {que}", f"{type(e).__name__} {e}")
        errores_de(robot, que)
        if corta:
            raise Corte(que)
        return None


def claves_guardadas(pagina):
    """Nombres de las claves de localStorage y la forma (no el valor) de las de sesión; para averiguar el formato."""
    try:
        v = pagina.evaluate("""() => Object.keys(localStorage).map(k => {
          const x = localStorage.getItem(k) || '';
          return k + ' [' + x.length + ' ' + x.slice(0, 3).replace(/[A-Za-z0-9]/g, 'a') + ']';
        })""")
    except Exception as e:
        return f"(no se pudo leer: {e})"
    return limpio("; ".join(v))


def botones(pagina):
    """Los nombres de los botones, campos y casillas que la semántica enseña ahora (para saber qué hay en pantalla)."""
    try:
        v = pagina.evaluate("""() => Array.from(document.querySelectorAll('flt-semantics[role], flt-semantics input, flt-semantics textarea'))
          .map(e => (e.getAttribute('role') || e.tagName.toLowerCase()) + ':' + ((e.getAttribute('aria-label') || e.textContent || '').trim().slice(0, 40)))""")
    except Exception:
        return "(no se pudo leer)"
    return limpio(" | ".join(v))


def dia_de(fecha):
    """Día de la semana (1 = lunes) de una fecha ISO: el primer pago de un san semanal debe caer en su día."""
    import datetime as _d
    return [_d.date.fromisoformat(str(fecha)[:10]).isoweekday()]


# ---------------------------------------------------------------- Excel con fechas vivas (R3, R13, R16)
_DIAS_ES = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
MESES3 = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
_MESES_ES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
LISTA_REAL = {}   # lo llena excel_estructura_real(): las 7 fechas del san mensual de la plantilla, de esta corrida


def sumar_meses(d, k):
    """La misma fecha k meses después (el día siempre es ≤ 28, así que existe en todos los meses)."""
    import datetime as _d
    m = d.month - 1 + k
    return _d.date(d.year + m // 12, m % 12 + 1, d.day)


def fechas_mensuales_de_la_lista(hoy=None, n=7):
    """Las n fechas del san mensual de la lista: la primera es hoy en RD; si hoy es día 29, 30 o 31 (no existe en todos los
    meses), el día 1 del mes siguiente. Así la app, que propone las fechas desde «hoy», arma el mismo calendario."""
    import datetime as _d
    hoy = hoy or hoy_rd()
    d0 = hoy if hoy.day <= 28 else (_d.date(hoy.year + (hoy.month == 12), hoy.month % 12 + 1, 1))
    return [sumar_meses(d0, k) for k in range(n)]


def dia_es(d):
    return _DIAS_ES[d.weekday()]


def corta(d):
    """«jueves 17 dic 2026»: como la app escribe una fecha con su día de la semana."""
    return f"{dia_es(d)} {d.day} {MESES3[d.month - 1]} {d.year}"


def larga_sin_anio(d):
    """«domingo 17 de enero»: como la app escribe una fecha dentro de un mensaje."""
    return f"{dia_es(d)} {d.day} de {_MESES_ES[d.month - 1]}"


def excel_estructura_real(plantilla, hoy=None):
    """Genera, en una carpeta temporal, la lista de la plantilla cambiando SOLO sus dos fechas (fila 1 = 1.ª fecha del san,
    fila 4 = 2.ª, con los mismos dos formatos de escritura de la plantilla). Devuelve la ruta; las fechas quedan en LISTA_REAL."""
    import tempfile
    import zipfile
    fs = fechas_mensuales_de_la_lista(hoy)
    nuevo = {"17 dic 2026": f"{fs[0].day} {MESES3[fs[0].month - 1]} {fs[0].year}",
             "17ene2027": f"{fs[1].day}{MESES3[fs[1].month - 1]}{fs[1].year}"}
    ruta = os.path.join(tempfile.mkdtemp(prefix="lista_viva_"), "lista_estructura_real.xlsx")
    with zipfile.ZipFile(plantilla) as zi, zipfile.ZipFile(ruta, "w", zipfile.ZIP_DEFLATED) as zo:
        for it in zi.infolist():
            datos = zi.read(it.filename)
            if it.filename == "xl/sharedStrings.xml":
                t = datos.decode("utf-8")
                for viejo, nv in nuevo.items():
                    if f"<t>{viejo}</t>" not in t:
                        raise RuntimeError(f"la plantilla de la lista ya no trae la fecha «{viejo}»")
                    t = t.replace(f"<t>{viejo}</t>", f"<t>{nv}</t>")
                datos = t.encode("utf-8")
            zo.writestr(it, datos)
    LISTA_REAL.clear()
    LISTA_REAL.update(fechas=fs, ruta=ruta, escritas=nuevo)
    print(f"DIAG lista del Excel con fechas de hoy ({(hoy or hoy_rd()).isoformat()} en RD): " + ", ".join(f.isoformat() for f in fs), flush=True)
    return ruta
