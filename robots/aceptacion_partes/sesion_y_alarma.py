"""R23 y R24."""
import base64
import json
import re
import time

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import Falla, exige, leido
from aceptacion_partes.ayudas_de_capturas import volcar_png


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
