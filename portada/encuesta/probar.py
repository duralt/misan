#!/usr/bin/env python3
"""Pruebas de la encuesta (portada/encuesta/index.html) con Playwright + chromium.
La API se simula con page.route; no sale nada a internet. Datos inventados.
Uso: python3 portada/encuesta/probar.py [--capturas]   (con --capturas deja PNG de 390 px en /tmp/entrega/encuesta/real/)
NO es parte del sitio: el workflow de publicar debe quitarlo del paquete (ver LEEME.md)."""
import functools, http.server, json, pathlib, re, sys, threading
from playwright.sync_api import sync_playwright

RAIZ = pathlib.Path(__file__).resolve().parent.parent  # portada/
# fetch() no sale de file://, así que la página se sirve desde un servidor local (127.0.0.1) que solo entrega portada/.
class _Calla(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass
_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(_Calla, directory=str(RAIZ)))
threading.Thread(target=_srv.serve_forever, daemon=True).start()
PAG = "http://127.0.0.1:%d/encuesta/index.html" % _srv.server_address[1]
CAP = "--capturas" in sys.argv
OUT = pathlib.Path("/tmp/entrega/encuesta/real")
if CAP:
    OUT.mkdir(parents=True, exist_ok=True)
fallos, hechos = [], []
CODIGO = re.compile(r"^[a-z0-9_+-]{1,20}$")
CLAVES = {"p%d" % i for i in range(1, 13)}


def exige(ok, msg):
    if not ok:
        fallos.append(msg)
        raise AssertionError(msg)


class Api:
    def __init__(self, guardar_falla=0):
        self.guardar, self.otp, self.verify, self.correo = [], [], [], []
        self.falla = guardar_falla  # cuántos guardar seguidos fallan por red
        self.cabeceras = []  # (ruta, x-misan-app) de cada petición a la API

    def instala(self, page):
        def h(route):
            u, req = route.request.url, route.request
            body = json.loads(req.post_data or "{}")
            self.cabeceras.append((u.split("/encuesta/api")[-1], req.headers.get("x-misan-app")))
            if u.endswith("/rpc/encuesta_guardar"):
                if self.falla > 0:
                    self.falla -= 1
                    return route.abort("failed")
                self.guardar.append(body)
                return route.fulfill(status=200, content_type="application/json", body='{"ok":true}')
            if u.endswith("/auth/v1/otp"):
                self.otp.append(body)
                return route.fulfill(status=200, body="")
            if u.endswith("/auth/v1/verify"):
                self.verify.append(body)
                if body.get("token") == "123456":
                    return route.fulfill(status=200, content_type="application/json", body='{"access_token":"tok.de.prueba","token_type":"bearer"}')
                return route.fulfill(status=403, content_type="application/json", body='{"code":403,"error_code":"otp_expired","msg":"Token has expired or is invalid"}')
            if u.endswith("/rpc/encuesta_dejar_correo"):
                self.correo.append((req.headers.get("authorization"), body))
                return route.fulfill(status=200, content_type="application/json", body='{"ok":true}')
            route.abort()
        page.route("**/encuesta/api/**", h)


def sin_desborde(page, donde):
    d = page.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    exige(d[0] == d[1], "desborde horizontal en %s: scrollWidth %s ≠ ancho %s" % (donde, d[0], d[1]))


def titulo(page):
    return page.locator("main h1").inner_text()


def un_h1(page, donde):
    exige(page.locator("main h1").count() == 1, "debe haber un solo h1 en " + donde)


def foto(page, nombre):
    if CAP and page.viewport_size["width"] == 390:
        page.wait_for_timeout(350)
        page.screenshot(path=str(OUT / (nombre + ".png")), full_page=False)


def espera_h1(page, fragmento):
    page.locator("main h1", has_text=fragmento).wait_for(timeout=5000)
    page.wait_for_timeout(350)  # pasa el candado de transición (300 ms)


def toca(page, texto):
    page.locator(".op", has=page.locator("span", has_text=re.compile("^" + re.escape(texto) + "$"))).click()


def responde(page, donde, texto, sig):
    sin_desborde(page, donde)
    un_h1(page, donde)
    toca(page, texto)
    espera_h1(page, sig)


RUTA = [  # (pregunta, texto de la respuesta, código esperado)
    ("p1", "Las dos", "ambos"), ("p2", "De 6 a 10", "6-10"), ("p3", "Cada quincena", "quincenal"),
    ("p4", "De RD$3,000 a RD$5,999", "3000-5999"), ("p5", "En pesos", "pesos"), ("p6", "De 7 a 12 meses", "7-12m"),
    ("p7", "Dos", "2"),
]
TIT = {"p1": "¿Organizas sanes", "p2": "¿Cuántas personas", "p3": "¿Cada cuánto", "p4": "¿De cuánto", "p5": "¿En qué moneda",
       "p6": "¿Cuánto dura", "p7": "¿Cuántos sanes", "p8": "¿Cómo llevan", "p9": "¿Qué te da más", "p10": "¿La persona que organiza",
       "p11": "¿Pagarías RD$", "p12": "¿Qué teléfono", "f1": "¿Te gustaría organizar"}


def hasta_p8(page, nombre_foto=True):
    page.locator("button", has_text="Empezar").click()
    espera_h1(page, TIT["p1"])
    for i, (k, t, _) in enumerate(RUTA):
        if nombre_foto and k in ("p1", "p2"):
            foto(page, "02-" + k)
        sig = ["p2", "p3", "p4", "p5", "p6", "p7", "p8"][i]
        responde(page, k, t, TIT[sig])


def p8_a_final(page):
    sin_desborde(page, "p8")
    un_h1(page, "p8")
    seg = page.locator("button", has_text="Seguir")
    exige(seg.is_disabled(), "«Seguir» debe estar apagado sin respuestas")
    toca(page, "En Excel"); toca(page, "Por WhatsApp")
    foto(page, "03-multiple")
    seg.click(); espera_h1(page, TIT["p9"])
    toca(page, "Recordar las fechas"); toca(page, "Que las cuentas cuadren")
    toca(page, "Nada, va bien")
    pres = page.locator(".op[aria-pressed=true]").all_inner_texts()
    exige(pres == ["Nada, va bien"], "«Nada» debe desmarcar las demás: %s" % pres)
    toca(page, "Cobrarle a quien se atrasa")
    exige(page.locator(".op[aria-pressed=true]").all_inner_texts() == ["Cobrarle a quien se atrasa"], "marcar otra debe desmarcar «Nada»")
    toca(page, "Recordar las fechas")
    foto(page, "04-multiple-p9")
    page.locator("button", has_text="Seguir").click(); espera_h1(page, TIT["p10"])
    responde(page, "p10", "A veces", TIT["p11"])


def p11_a_final(page):
    t = titulo(page)
    m = re.search(r"RD\$(\d+) al mes", t)
    exige(m and int(m.group(1)) in (125, 150, 199), "precio fuera de 125/150/199 en p11: " + t)
    foto(page, "05-precio")
    toca(page, "Tal vez"); espera_h1(page, TIT["p12"])
    sin_desborde(page, "p12")
    toca(page, "Android"); espera_h1(page, "Listo.")
    return int(m.group(1))


def valida_cuerpos(api, donde):
    exige(api.guardar, "no se mandó nada a encuesta_guardar (%s)" % donde)
    ids = {b["p_id"] for b in api.guardar}
    exige(len(ids) == 1 and re.match(r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$", ids.copy().pop()), "p_id no es UUID v4 estable (%s): %s" % (donde, ids))
    precios = {b["p_precio"] for b in api.guardar}
    exige(len(precios) == 1 and precios <= {125, 150, 199}, "p_precio cambió o no es 125/150/199 (%s): %s" % (donde, precios))
    for b in api.guardar:
        exige(set(b) == {"p_id", "p_respuestas", "p_precio", "p_nota", "p_terminada", "p_origen"}, "claves del cuerpo: %s" % sorted(b))
        exige(isinstance(b["p_terminada"], bool), "p_terminada debe ser booleano")
        exige(b["p_origen"] is None or re.match(r"^[A-Za-z0-9_-]{1,40}$", b["p_origen"]), "p_origen inválido")
        exige(b["p_nota"] is None or len(b["p_nota"]) <= 500, "p_nota pasa de 500")
        for k, v in b["p_respuestas"].items():
            exige(k in CLAVES, "clave de respuesta fuera de p1..p12: " + k)
            for c in (v if isinstance(v, list) else [v]):
                exige(isinstance(c, str) and CODIGO.match(c), "código inválido en %s: %r" % (k, c))


def nuevo(pw, ancho, alto, **kw):
    b = pw.chromium.launch()
    ctx = b.new_context(viewport={"width": ancho, "height": alto}, device_scale_factor=2 if ancho == 390 else 1, **dict({"locale": "es-DO"}, **kw))
    pg = ctx.new_page()
    ir = pg.goto

    def abre(url):  # al abrir también corre el candado de transición (300 ms): un toque antes de eso se ignora
        ir(url)
        pg.wait_for_timeout(350)
    pg.goto = abre
    errores = []
    pg.on("pageerror", lambda e: errores.append(str(e)))
    pg.on("request", lambda r: errores.append("petición externa: " + r.url) if r.url.startswith("http") and not r.url.startswith("http://127.0.0.1") else None)
    return b, pg, errores


def prueba(nombre):
    def deco(f):
        f._n = nombre
        hechos.append(f)
        return f
    return deco


@prueba("recorrido completo con correo y código")
def t_completo(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG + "?o=amigos_1"); espera_h1(pg, "¿Cómo es tu san?"); sin_desborde(pg, "inicio"); un_h1(pg, "inicio"); foto(pg, "01-inicio")
    hasta_p8(pg); p8_a_final(pg); precio = p11_a_final(pg)
    sin_desborde(pg, "final"); un_h1(pg, "final")
    pg.fill("#nota", "x" * 600)
    exige(pg.input_value("#nota") == "x" * 500, "la nota debe cortar en 500")
    pg.fill("#nota", "Que avise por WhatsApp.")
    exige(not pg.is_checked("#permiso"), "la casilla debe venir desmarcada")
    foto(pg, "06-final")
    pg.locator("#enviar").click()
    exige("Escribe tu correo" in pg.locator("#err").inner_text(), "sin correo debe avisar")
    pg.fill("#correo", "prueba@ejemplo.com"); pg.locator(".chk").click(); exige(pg.is_checked("#permiso"), "la casilla debe marcarse al tocar su texto")
    pg.locator("#enviar").click(); espera_h1(pg, "Escribe el código de tu correo")
    exige(api.otp == [{"email": "prueba@ejemplo.com", "create_user": True, "data": {"idioma": "es"}}], "cuerpo del otp: %s" % api.otp)
    sin_desborde(pg, "código"); un_h1(pg, "código")
    exige(pg.locator("#otro").is_disabled(), "«Mandar otro código» debe esperar 60 s")
    exige("prueba@ejemplo.com" in pg.locator("#aviso").inner_text() and "una hora" in pg.locator("#aviso").inner_text(), "aviso del código")
    exige(pg.locator(".cd").first.get_attribute("autocomplete") == "one-time-code" and pg.locator(".cd").first.get_attribute("inputmode") == "numeric", "atributos del código")
    exige(pg.locator(".cd").count() == 8 and pg.locator("#confirmar").is_disabled(), "8 casillas y «Confirmar» apagado")
    pg.locator(".cd").first.click(); pg.keyboard.type("111111")  # código equivocado
    exige(pg.locator("#confirmar").is_enabled() and not api.verify, "con 6 escritas se confirma a mano, no solo")
    pg.locator("#confirmar").click()
    pg.locator("#err", has_text="Ese código no es. Revisa el último correo que te llegó.").wait_for()
    exige(pg.locator(".cd").first.input_value() == "", "tras el error se limpian las casillas")
    foto(pg, "07-codigo-error")
    pg.evaluate("""()=>{const d=new DataTransfer();d.setData('text','123 456');
      document.querySelectorAll('.cd')[0].dispatchEvent(new ClipboardEvent('paste',{clipboardData:d,bubbles:true,cancelable:true}))}""")
    espera_h1(pg, "Gracias por tu tiempo")  # pegado con espacios: entra solo
    exige(api.verify[-1] == {"type": "email", "email": "prueba@ejemplo.com", "token": "123456"}, "cuerpo de verify")
    exige(api.correo == [("Bearer tok.de.prueba", {"p_id": api.guardar[0]["p_id"], "p_permiso": True})], "dejar_correo: %s" % api.correo)
    exige("prueba@ejemplo.com" in pg.locator("main").inner_text(), "gracias debe nombrar el correo si dio permiso")
    sin_desborde(pg, "gracias"); un_h1(pg, "gracias"); foto(pg, "08-gracias")
    ult = api.guardar[-1]
    exige(ult["p_terminada"] is True and ult["p_nota"] == "Que avise por WhatsApp." and ult["p_origen"] == "amigos_1" and ult["p_precio"] == precio, "último guardado: %s" % ult)
    esperado = {"p1": "ambos", "p2": "6-10", "p3": "quincenal", "p4": "3000-5999", "p5": "pesos", "p6": "7-12m", "p7": "2",
                "p8": ["excel", "whatsapp"], "p9": ["atrasos", "fechas"], "p10": "a_veces", "p11": "tal_vez", "p12": "android"}
    exige(ult["p_respuestas"] == esperado, "respuestas finales: %s" % ult["p_respuestas"])
    exige(all(b["p_terminada"] is False for b in api.guardar[:-1]), "solo el último debe ir terminado")
    exige(len(api.guardar) >= 13, "debe guardar tras cada respuesta (%d envíos)" % len(api.guardar))
    valida_cuerpos(api, "completo")
    exige({r for r, _ in api.cabeceras} == {"/rest/v1/rpc/encuesta_guardar", "/auth/v1/otp", "/auth/v1/verify", "/rest/v1/rpc/encuesta_dejar_correo"}, "deben salir las cuatro rutas: %s" % api.cabeceras)
    exige(all(v == "encuesta" for _, v in api.cabeceras), "falta x-misan-app: encuesta: %s" % api.cabeceras)
    exige(pg.evaluate("localStorage.getItem('misan_encuesta_v1')") is None, "al terminar se limpia el progreso")
    exige("eyJ" not in json.dumps(pg.evaluate("Object.assign({}, localStorage)")) and "tok.de.prueba" not in json.dumps(pg.evaluate("Object.assign({}, localStorage)")), "no se guarda el token")
    pg.reload(); espera_h1(pg, "Gracias por tu tiempo")
    exige(pg.locator("text=Responder otra vez").count() == 0, "no se ofrece responder otra vez")
    exige(not errs, "errores: %s" % errs)
    b.close()


@prueba("recorrido «Enviar sin correo», ronda y frases")
def t_sin_correo(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); espera_h1(pg, "¿Cómo es tu san?")
    pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    exige(pg.locator("#frase").inner_text() == "Vas bien · 1 de 12", "frase p1")
    exige(pg.locator("#ronda .pt.act").count() == 1 and pg.locator("#ronda .pt.on").count() == 0, "ronda p1")
    toca(pg, "Participo"); espera_h1(pg, TIT["p2"])
    exige(pg.locator("#ronda .pt.on").count() == 1, "ronda p2")
    pg.locator("button.atras").click(); espera_h1(pg, TIT["p1"])
    exige(pg.locator(".op[aria-pressed=true]").inner_text() == "Participo", "Atrás conserva la respuesta")
    toca(pg, "Participo"); espera_h1(pg, TIT["p2"])
    frases = {}
    for k, t in [("p2", "Hasta 5"), ("p3", "Cada semana"), ("p4", "RD$10,000 o más"), ("p5", "En dólares"), ("p6", "Más de un año"), ("p7", "Tres o más")]:
        frases[k] = pg.locator("#frase").inner_text()
        toca(pg, t); espera_h1(pg, TIT["p" + str(int(k[1:]) + 1)])
    exige(frases["p2"] == "Vas bien · 2 de 12" and frases["p7"] == "Ya casi · 7 de 12", "frases: %s" % frases)
    toca(pg, "En una libreta"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p9"])
    exige(pg.locator("#frase").inner_text() == "Ya casi · 9 de 12", "frase p9")
    toca(pg, "Nada, va bien"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p10"])
    toca(pg, "No sé"); espera_h1(pg, TIT["p11"])
    exige(pg.locator("#frase").inner_text() == "Faltan 2", "frase p11")
    toca(pg, "No"); espera_h1(pg, TIT["p12"])
    exige(pg.locator("#frase").inner_text() == "Falta 1", "frase p12")
    toca(pg, "iPhone"); espera_h1(pg, "Listo.")
    exige(pg.locator("#titular").inner_text() == "¡Llegaste!" and pg.locator("#anillo .pu").count() == 12 and pg.locator("#hero").is_visible(), "final: franja con la ronda completa")
    pg.locator("#sincorreo").click(); espera_h1(pg, "Gracias por tu tiempo")
    exige(not api.otp and not api.correo, "sin correo no debe pedir código")
    exige(api.guardar[-1]["p_terminada"] is True and api.guardar[-1]["p_nota"] is None, "cierre sin correo")
    exige("Te escribiremos" not in pg.locator("main").inner_text(), "sin correo no se promete escribir")
    valida_cuerpos(api, "sin correo")
    pg.locator("#comp").click()  # sin navigator.share en chromium de escritorio: copia o muestra el enlace
    pg.locator("#msg", has_text=re.compile("misan.do/encuesta|copiado")).wait_for(timeout=3000)
    exige(pg.locator("a.btn").get_attribute("href") == "https://misan.do/", "enlace «Conocer MiSan»")
    exige(not errs, "errores: %s" % errs)
    b.close()


@prueba("«nunca» → filtro: No termina; Sí/Tal vez sigue con las preguntas adaptadas; Atrás")
def t_nunca(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"])
    sin_desborde(pg, "filtro"); un_h1(pg, "filtro"); foto(pg, "09-filtro")
    exige(pg.locator("#frase").inner_text() == "Vas bien · 1 de 12", "el filtro es parte del puesto 1")
    pg.wait_for_timeout(300)
    exige(api.guardar and api.guardar[-1]["p_respuestas"] == {"p1": "nunca"}, "p1 provisional = nunca: %s" % api.guardar[-1:])
    pg.locator("button.atras").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"])
    toca(pg, "Sí"); espera_h1(pg, "¿Con cuántas personas harías tu san?")
    sin_desborde(pg, "p2 de quien nunca"); un_h1(pg, "p2 de quien nunca")
    pg.locator("button.atras").click(); espera_h1(pg, TIT["f1"])
    toca(pg, "Tal vez"); espera_h1(pg, "¿Con cuántas personas harías tu san?")
    toca(pg, "De 6 a 10"); espera_h1(pg, "¿Cada cuánto te gustaría pagar?")
    toca(pg, "Cada quincena"); espera_h1(pg, "¿De cuánto podría ser tu cuota?")
    toca(pg, "Menos de RD$1,000"); espera_h1(pg, "¿En qué moneda lo harías?")
    exige(pg.locator("button.op", has_text="En cualquiera de las dos").count() == 1, "opción adaptada de moneda")
    toca(pg, "En pesos"); espera_h1(pg, "¿Qué te preocuparía más de un san?")
    exige(pg.locator("#frase").inner_text() == "Ya casi · 9 de 12" and pg.locator("#ronda .pt.on").count() == 8, "p9 de quien nunca: puestos saltados llenos")
    toca(pg, "No conocer bien a la gente"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p11"])
    pg.locator("button.atras").click(); espera_h1(pg, "¿Qué te preocuparía más de un san?")
    pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p11"])
    toca(pg, "Sí"); espera_h1(pg, TIT["p12"]); toca(pg, "Otro"); espera_h1(pg, "Listo.")
    pg.locator("#sincorreo").click(); espera_h1(pg, "Gracias por tu tiempo")
    ult = api.guardar[-1]
    exige(ult["p_respuestas"] == {"p1": "nunca_tal_vez", "p2": "6-10", "p3": "quincenal", "p4": "-1000", "p5": "pesos", "p9": ["confianza"], "p11": "si", "p12": "otro"} and ult["p_terminada"], "sí/tal vez: %s" % ult)
    valida_cuerpos(api, "nunca→sí")
    b.close()
    # Camino «No»
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"]); toca(pg, "No"); espera_h1(pg, "Gracias por tu tiempo")
    ult = api.guardar[-1]
    exige(ult["p_terminada"] is True and ult["p_respuestas"] == {"p1": "nunca_no"} and ult["p_nota"] is None, "nunca→No: %s" % ult)
    t = pg.locator("main").inner_text()
    exige("Con eso nos basta. Si algún día te animas a hacer un san, MiSan te lleva las cuentas." in t, "despedida del No")
    exige(pg.locator("#nota").count() == 0 and pg.locator("#correo").count() == 0 and not api.otp, "sin nota ni correo")
    exige(pg.locator("#ronda").is_hidden() and pg.locator("#anillo .pu").count() == 12, "despedida: franja con la ronda completa")
    sin_desborde(pg, "adiós"); un_h1(pg, "adiós"); foto(pg, "10-adios")
    valida_cuerpos(api, "nunca→No")
    pg.reload(); espera_h1(pg, "Gracias por tu tiempo")
    exige("Con eso nos basta" in pg.locator("main").inner_text(), "al volver ve la despedida del No")
    b.close()


@prueba("reanudar tras recargar a mitad")
def t_reanuda(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Organizo"); espera_h1(pg, TIT["p2"]); toca(pg, "Más de 20"); espera_h1(pg, TIT["p3"]); toca(pg, "Cada mes"); espera_h1(pg, TIT["p4"])
    id1 = pg.evaluate("JSON.parse(localStorage.getItem('misan_encuesta_v1')).id")
    pg.reload(); espera_h1(pg, TIT["p4"])
    exige(pg.evaluate("JSON.parse(localStorage.getItem('misan_encuesta_v1')).id") == id1, "el id debe seguir igual")
    exige(pg.locator("#ronda .pt.on").count() == 3, "la ronda sigue donde iba")
    pg.wait_for_timeout(300)
    pg.locator("button.atras").click(); espera_h1(pg, TIT["p3"])
    exige(pg.locator(".op[aria-pressed=true]").inner_text() == "Cada mes", "respuestas recordadas")
    # la primera pregunta de precio se queda igual tras recargar
    toca(pg, "Cada mes"); espera_h1(pg, TIT["p4"])
    for t, s in [("RD$10,000 o más", "p5"), ("En pesos", "p6"), ("Menos de 3 meses", "p7"), ("Uno", "p8")]:
        toca(pg, t); espera_h1(pg, TIT[s])
    toca(pg, "De memoria"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p9"])
    toca(pg, "Nada, va bien"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p10"])
    toca(pg, "Sí"); espera_h1(pg, TIT["p11"])
    precio1 = titulo(pg)
    pg.reload(); espera_h1(pg, TIT["p11"])
    exige(titulo(pg) == precio1, "el precio no cambia al recargar")
    pg.wait_for_timeout(300)
    valida_cuerpos(api, "reanudar")
    b.close()


@prueba("error de red al guardar y reintento")
def t_red(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(guardar_falla=3); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Participo"); espera_h1(pg, TIT["p2"])  # la pantalla no se bloquea aunque falle
    toca(pg, "Hasta 5"); espera_h1(pg, TIT["p3"])
    toca(pg, "Cada semana"); espera_h1(pg, TIT["p4"])
    pg.wait_for_timeout(200)
    toca(pg, "Menos de RD$1,000"); espera_h1(pg, TIT["p5"])  # este guardado ya llega con todo lo anterior
    pg.wait_for_timeout(300)
    exige(api.guardar and api.guardar[-1]["p_respuestas"] == {"p1": "participo", "p2": "1-5", "p3": "semanal", "p4": "-1000"}, "el reintento debe llevar todo: %s" % api.guardar[-1:])
    # error al enviar al final
    for t, s in [("En pesos", "p6"), ("De 3 a 6 meses", "p7"), ("Uno", "p8")]:
        toca(pg, t); espera_h1(pg, TIT[s])
    toca(pg, "Con una app"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p9"])
    toca(pg, "Nada, va bien"); pg.locator("button", has_text="Seguir").click(); espera_h1(pg, TIT["p10"])
    toca(pg, "No"); espera_h1(pg, TIT["p11"]); toca(pg, "No"); espera_h1(pg, TIT["p12"]); toca(pg, "iPhone"); espera_h1(pg, "Listo.")
    api.falla = 1
    pg.locator("#sincorreo").click()
    pg.locator("#err", has_text="No hay conexión").wait_for()
    exige(titulo(pg).startswith("Listo."), "al fallar se queda en el final")
    exige(not pg.locator("#sincorreo").is_disabled(), "debe poder reintentar")
    pg.locator("#sincorreo").click(); espera_h1(pg, "Gracias por tu tiempo")
    exige(api.guardar[-1]["p_terminada"] is True and len(api.guardar[-1]["p_respuestas"]) == 12, "tras reintentar llegan las 12")
    valida_cuerpos(api, "red")
    b.close()


@prueba("«nunca → No» sin red: avisa y reintenta")
def t_red_no(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(guardar_falla=2); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"])
    toca(pg, "No")
    pg.locator("#err", has_text="No hay conexión").wait_for()
    pg.locator("button", has_text="Intentar otra vez").click(); espera_h1(pg, "Gracias por tu tiempo")
    exige(api.guardar[-1]["p_terminada"] and api.guardar[-1]["p_respuestas"] == {"p1": "nunca_no"}, "reintento del No")
    b.close()


@prueba("errores del servidor (ENCUESTA_LLENA)")
def t_llena(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    pg.route("**/encuesta/api/**", lambda r: r.fulfill(status=400, content_type="application/json", body='{"message":"ENCUESTA_LLENA"}'))
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"]); toca(pg, "No")
    pg.locator("#err", has_text="ya recibió todas las respuestas").wait_for()
    b.close()


@prueba("candado de transición, marcas al volver y limpieza al cambiar de grupo")
def t_candado(pw, w, h):
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
    # toque doble en una opción de una sola respuesta: avanza una vez y manda un solo POST
    pg.locator(".op", has_text="Organizo").dblclick(); espera_h1(pg, TIT["p2"])
    pg.wait_for_timeout(400)
    exige(sum(1 for x in api.guardar if x["p_respuestas"] == {"p1": "organizo"}) == 1, "doble toque mandó POST repetido: %s" % [x["p_respuestas"] for x in api.guardar])
    exige(pg.locator(".op[aria-pressed=true]").count() == 0, "p2 debe quedar sin marcar tras el doble toque")
    for t, s in [("Hasta 5", "p3"), ("Cada semana", "p4"), ("RD$10,000 o más", "p5"), ("En pesos", "p6"), ("Menos de 3 meses", "p7"), ("Uno", "p8")]:
        toca(pg, t); espera_h1(pg, TIT[s])
    # doble clic rápido en «Seguir» de p8: avanza UNA pregunta y p9 queda sin marcar
    toca(pg, "En Excel")
    pg.locator("button", has_text="Seguir").dblclick(); espera_h1(pg, TIT["p9"])
    pg.wait_for_timeout(400)
    exige(titulo(pg).startswith(TIT["p9"]), "debe quedar en p9: " + titulo(pg))
    exige(pg.locator(".op[aria-pressed=true]").count() == 0 and "p9" not in api.guardar[-1]["p_respuestas"], "p9 debe quedar sin nada marcado")
    # «Atrás» doble: retrocede solo una
    pg.locator("button.atras").dblclick(); espera_h1(pg, TIT["p8"]); pg.wait_for_timeout(400)
    exige(titulo(pg).startswith(TIT["p8"]), "doble «Atrás» retrocedió de más: " + titulo(pg))
    # cambiar de grupo en p1 limpia p2–p12
    for _ in range(7):
        pg.locator("button.atras").click(); pg.wait_for_timeout(400)
    espera_h1(pg, TIT["p1"])
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"])
    exige(pg.locator(".op[aria-pressed=true]").count() == 0, "el filtro empieza sin marcar")
    pg.wait_for_timeout(300)
    exige(api.guardar[-1]["p_respuestas"] == {"p1": "nunca"}, "al pasar a «nunca» se limpian p2–p12: %s" % api.guardar[-1]["p_respuestas"])
    toca(pg, "Tal vez"); espera_h1(pg, "¿Con cuántas personas harías tu san?")
    pg.locator("button.atras").click(); espera_h1(pg, TIT["f1"])
    exige(pg.locator(".op[aria-pressed=true]").all_inner_texts() == ["Tal vez"], "al volver al filtro se ve marcada su respuesta")
    pg.locator("button.atras").click(); espera_h1(pg, TIT["p1"])
    exige(pg.locator(".op[aria-pressed=true]").all_inner_texts() == ["Nunca he estado en uno"], "al volver a p1 se ve marcado «Nunca»")
    toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"]); toca(pg, "Sí"); espera_h1(pg, "¿Con cuántas personas harías tu san?")
    toca(pg, "De 6 a 10"); espera_h1(pg, "¿Cada cuánto te gustaría pagar?")
    for _ in range(3):
        pg.locator("button.atras").click(); pg.wait_for_timeout(400)
    espera_h1(pg, TIT["p1"])
    toca(pg, "Participo"); espera_h1(pg, TIT["p2"]); pg.wait_for_timeout(300)
    exige(api.guardar[-1]["p_respuestas"] == {"p1": "participo"}, "al salir de «nunca» se limpian sus respuestas: %s" % api.guardar[-1]["p_respuestas"])
    exige(pg.locator("#err").evaluate("e=>getComputedStyle(e).display") != "none", "#err no debe ir con display:none")
    # el enlace «Privacidad» (solo en inicio y final) mide al menos 48 px
    for _ in range(2):
        pg.locator("button.atras").click(); pg.wait_for_timeout(400)
    espera_h1(pg, "¿Cómo es tu san?")
    caja = pg.locator(".pie a").bounding_box()
    exige(caja["height"] >= 48 and caja["width"] >= 48, "«Privacidad» mide %s" % caja)
    # el contenedor de errores existe siempre (no display:none)
    valida_cuerpos(api, "candado")
    b.close()


@prueba("inicio: sin scroll, consentimiento visible, reduced-motion y anillo")
def t_inicio(pw, w, h):
    if w != 390:
        return
    for (ww, hh) in ((390, 700), (360, 640), (390, 844)):
        b, pg, errs = nuevo(pw, ww, hh)
        api = Api(); api.instala(pg)
        pg.goto(PAG); espera_h1(pg, "¿Cómo es tu san?")
        d = pg.evaluate("[document.documentElement.scrollHeight, innerHeight, document.documentElement.scrollWidth, document.documentElement.clientWidth]")
        exige(d[0] <= d[1], "el inicio tiene scroll vertical en %dx%d: %s" % (ww, hh, d))
        exige(d[2] == d[3], "desborde horizontal en el inicio %dx%d" % (ww, hh))
        for sel, nombre in (("[data-empezar]", "«Empezar»"), (".pie span", "la línea de consentimiento"), (".pie a", "«Privacidad»"), (".premio h2", "el premio")):
            bx = pg.locator(sel).bounding_box()
            exige(bx["y"] >= 0 and bx["y"] + bx["height"] <= hh, "%s no cabe sin desplazarse en %dx%d: %s" % (nombre, ww, hh, bx))
        exige(pg.locator("[data-empezar]").bounding_box()["height"] >= 48 and pg.locator(".pie a").bounding_box()["height"] >= 48, "objetivos táctiles de 48 px")
        t = pg.locator("main").inner_text()
        exige("Queremos saber cómo se hacen los sanes de verdad." in t and "Tu premio" not in t and "gratis" not in t and "Al empezar aceptas que guardemos tus respuestas, sin tu nombre. Tu correo es opcional, al final." in t, "textos del inicio")
        exige(pg.locator("#anillo .pu").count() == 12 and pg.locator("#anillo").get_attribute("aria-hidden") == "true", "anillo de 12 puestos, aria-hidden")
        if CAP and (ww, hh) in ((390, 700), (360, 640)):
            pg.wait_for_timeout(1500)
            pg.screenshot(path=str(OUT / ("01-inicio-%dx%d.png" % (ww, hh))))
        b.close()
    b, pg, errs = nuevo(pw, 390, 700, reduced_motion="reduce")
    pg.goto(PAG); espera_h1(pg, "¿Cómo es tu san?")
    st = pg.evaluate("(()=>{const e=document.querySelectorAll('#anillo .pu');return [e.length,...[0,5,11].map(i=>{const c=getComputedStyle(e[i]);return c.animationName+'|'+c.fill})]})()")
    exige(st[0] == 12 and all(x.startswith("none|rgb") and "rgba(0, 0, 0, 0)" not in x for x in st[1:]), "con reduced-motion la ronda debe salir dibujada y sin animación: %s" % st)
    b.close()
    b, pg, errs = nuevo(pw, 390, 700)
    pg.goto(PAG); espera_h1(pg, "¿Cómo es tu san?"); pg.wait_for_timeout(1600)
    fill = pg.evaluate("getComputedStyle(document.querySelectorAll('#anillo .pu')[11]).fill")
    exige("rgba(0, 0, 0, 0)" not in fill, "la ronda debe quedar encendida al terminar: " + fill)
    b.close()


@prueba("modo prueba (?o=prueba) y comportamiento normal")
def t_prueba(pw, w, h):
    if w != 390:
        return
    def nunca_no(pg):
        pg.locator("button", has_text="Empezar").click(); espera_h1(pg, TIT["p1"])
        toca(pg, "Nunca he estado en uno"); espera_h1(pg, TIT["f1"]); toca(pg, "No"); espera_h1(pg, "Gracias por tu tiempo")
    # 1) modo prueba: cinta, «Probar otra vez», id nuevo, p_origen = prueba
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG + "?o=prueba"); espera_h1(pg, "¿Cómo es tu san?")
    exige(pg.locator("#cinta").is_visible() and "Modo prueba · estas respuestas no cuentan" in pg.locator("#cinta").inner_text(), "cinta del modo prueba")
    sin_desborde(pg, "inicio con cinta")
    nunca_no(pg)
    exige(pg.locator("#otravez").inner_text() == "Probar otra vez", "botón «Probar otra vez» en la despedida")
    foto(pg, "11-prueba-adios")
    pg.locator("#otravez").click(); espera_h1(pg, "¿Cómo es tu san?")
    exige(pg.evaluate("localStorage.getItem('misan_encuesta_hecha_v1')") is None, "se borra la marca de terminado")
    nunca_no(pg)
    ids = {x["p_id"] for x in api.guardar}
    exige(len(ids) == 2, "cada intento debe llevar un id nuevo: %s" % ids)
    exige(all(x["p_origen"] == "prueba" for x in api.guardar), "p_origen debe ser prueba")
    # terminó en modo prueba y vuelve a abrir el enlace: empieza limpio
    pg.goto(PAG + "?o=prueba"); espera_h1(pg, "¿Cómo es tu san?")
    exige(pg.locator("[data-empezar]").is_visible(), "con ?o=prueba tras terminar empieza desde el inicio")
    b.close()
    # 2) terminó de verdad (sin modo prueba) y abre ?o=prueba: empieza limpio con id nuevo
    b, pg, errs = nuevo(pw, w, h)
    api = Api(); api.instala(pg)
    pg.goto(PAG); espera_h1(pg, "¿Cómo es tu san?")
    exige(pg.locator("#cinta").is_hidden(), "sin ?o=prueba no hay cinta")
    nunca_no(pg)
    exige(pg.locator("#otravez").count() == 0, "sin modo prueba no hay «Probar otra vez»")
    pg.reload(); espera_h1(pg, "Gracias por tu tiempo")
    exige(pg.locator("#otravez").count() == 0, "quien terminó ve la despedida y no repite")
    id1 = api.guardar[-1]["p_id"]
    pg.goto(PAG + "?o=prueba"); espera_h1(pg, "¿Cómo es tu san?")
    exige(pg.locator("[data-empezar]").is_visible() and pg.locator("#cinta").is_visible(), "?o=prueba tras terminar: inicio limpio con cinta")
    nunca_no(pg)
    exige(api.guardar[-1]["p_id"] != id1 and api.guardar[-1]["p_origen"] == "prueba", "id nuevo y origen prueba")
    b.close()


def camino(pw, idioma, w, h):
    """Contesta la encuesta por posición (primera, última, varias…), sin mirar los textos, y devuelve lo que se mandó."""
    b, pg, errs = nuevo(pw, w, h, locale={"es": "es-DO", "en": "en-US", "fr": "fr-FR"}[idioma])
    api = Api(); api.instala(pg)
    pg.goto(PAG.replace("/encuesta/", ("" if idioma == "es" else "/" + idioma) + "/encuesta/") + "?o=idiomas")
    dichos = []

    def lee():
        dichos.extend(pg.evaluate("""()=>{const c=document.querySelector('.col').cloneNode(true);c.querySelectorAll('.idi').forEach(e=>e.remove());
          const o=[],w=document.createTreeWalker(c,5);let n;while(n=w.nextNode()){if(n.nodeType===3)o.push(n.nodeValue);
          else for(const a of ['aria-label','placeholder','aria-valuetext'])if(n.hasAttribute(a))o.push(n.getAttribute(a))}return o}"""))
        sin_desborde(pg, idioma)
    lee()
    exige(pg.locator(".idi a").nth(1).get_attribute("href") == "/en/encuesta/?o=idiomas", "el origen sigue al cambiar de idioma")
    pg.locator("[data-empezar]").click(); pg.wait_for_timeout(400)
    for paso in range(12):
        lee()
        ops = pg.locator(".op")
        if pg.locator("[data-seguir]").count():
            ops.nth(0).click(); ops.nth(2).click(); pg.locator("[data-seguir]").click()
        else:
            ops.nth((paso * 2 + 1) % ops.count()).click()
        pg.wait_for_timeout(650)
    lee()
    pg.fill("#nota", "Nota."); pg.locator("#enviar").click(); lee()
    pg.fill("#correo", "prueba@gmial.com"); lee()
    pg.fill("#correo", "prueba@ejemplo.com"); pg.locator("#enviar").click(); pg.locator("#aviso").wait_for(); lee()
    pg.locator(".cd").first.click(); pg.keyboard.type("11111111"); pg.locator("#err:not(:empty)").wait_for(); lee()
    pg.locator(".cd").first.click(); pg.keyboard.type("123456"); pg.locator("#confirmar").click(); pg.locator("#comp").wait_for(); lee()
    exige(not errs, "errores en %s: %s" % (idioma, errs))
    b.close()
    # Quien nunca ha estado en un san: el filtro y sus preguntas adaptadas (y «No» termina).
    b, pg, errs = nuevo(pw, w, h, locale={"es": "es-DO", "en": "en-US", "fr": "fr-FR"}[idioma])
    api2 = Api(); api2.instala(pg)
    pg.goto(PAG.replace("/encuesta/", ("" if idioma == "es" else "/" + idioma) + "/encuesta/"))
    pg.locator("[data-empezar]").click(); pg.wait_for_timeout(400)
    pg.locator(".op").nth(3).click(); pg.wait_for_timeout(650); lee()
    pg.locator(".op").nth(1).click(); pg.wait_for_timeout(650)
    for _ in range(4):
        lee(); pg.locator(".op").nth(2).click(); pg.wait_for_timeout(650)
    lee()
    for _ in range(5):
        pg.locator("button.atras").click(); pg.wait_for_timeout(400)
    pg.locator(".op").nth(2).click(); pg.locator("#comp").wait_for(); lee()
    exige(not errs, "errores en %s: %s" % (idioma, errs))
    b.close()
    for x in api.guardar + api2.guardar:
        x.pop("p_id"), x.pop("p_precio")  # al azar en cada visita
    valida = {k for x in api.guardar + api2.guardar for k in x["p_respuestas"]}
    exige(valida <= CLAVES, "claves: %s" % valida)
    return api, api2, dichos


@prueba("inglés y francés: mismas respuestas guardadas, idioma en el código y nada en español")
def t_idiomas(pw, w, h):
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(RAIZ))
    import traducir
    base = None
    for i in ("es", "en", "fr"):
        api, api2, dichos = camino(pw, i, w, h)
        exige(api.otp == [{"email": "prueba@ejemplo.com", "create_user": True, "data": {"idioma": i}}], "otp en %s: %s" % (i, api.otp))
        cuerpos = (api.guardar, api2.guardar, api.verify, [c[1]["p_permiso"] for c in api.correo])
        exige(len(api.guardar) >= 13 and len(api.guardar[-1]["p_respuestas"]) == 12, "%s: faltan envíos" % i)
        exige(api2.guardar[-1]["p_respuestas"] == {"p1": "nunca_no"} or api2.guardar[-1]["p_respuestas"]["p1"] == "nunca_no", "%s: nunca→No" % i)
        if base is None:
            base = cuerpos
            continue
        exige(cuerpos == base, "lo que se guarda en %s no es igual que en español" % i)
        malos = [(traducir.queda_espanol(t, i), t.strip()) for t in dichos if traducir.queda_espanol(t, i)]
        exige(not malos, "español suelto en %s: %s" % (i, malos[:4]))


def main():
    with sync_playwright() as pw:
        for (w, h) in ((390, 844), (1280, 800)):
            for f in hechos:
                try:
                    f(pw, w, h)
                    print("OK    %dx%d  %s" % (w, h, f._n))
                except Exception as e:
                    print("FALLA %dx%d  %s → %s" % (w, h, f._n, str(e).splitlines()[0][:300]))
                    fallos.append(f._n)
    print("\n%s" % ("TODO EN VERDE: %d pruebas × 2 tamaños" % len(hechos) if not fallos else "FALLAN: %d" % len(fallos)))
    sys.exit(1 if fallos else 0)


main()
