"""R21: el back office (panel de administración) y sus ayudas."""
import base64
import hmac
import json
import os
import re
import struct
import time
import urllib.parse
import urllib.request

import galeria as g
import util as u
from aceptacion_partes.comunes import Falla, exige


# ------------------------------------------------------------------ R21: back office (página /admin/ con segundo paso TOTP)
ADMIN_URL = (os.environ.get("ADMIN_URL") or (u.URL + "/admin/")).rstrip("/") + "/"
TITULOS_ADMIN = ["Resumen", "Personas y sanes", "Avisos", "Reportes", "Errores de la app", "Visitas", "Bitácora y versiones", "¿Quién entra?"]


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
    """El código (6 u 8 cifras) que llegaría al correo de una cuenta robot, pedido a GoTrue con la llave de servicio (sin leer correos)."""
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
        if len(cod) < 8:   # con 8 cifras el panel entra solo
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
    """Back office: dueño (A) entra con correo, código y TOTP, ve las ocho secciones (y «Más» aparte en el teléfono), da acceso «vista» a B y lo quita; B ve menos; la API rechaza lo que debe."""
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
        with _ui(pa, "paso 2: las ocho secciones"):
            # Las ocho secciones llevan data-sec; «Más» (.menu-mas) es aparte: en la computadora (≥1024 px, como esta ventana) va oculto
            # y las secciones de «Más» (Bitácora, Quién entra) quedan en la barra; solo en el teléfono se ve «Más».
            pa.wait_for_selector("#menu button[data-sec]", state="visible", timeout=15000)
            titulos = [t.strip() for t in pa.locator("#menu button[data-sec]").all_inner_texts()]
            mas_a = pa.locator("#menu .menu-mas")
            mas_a_existe, mas_a_visible = mas_a.count(), mas_a.count() > 0 and mas_a.first.is_visible()
        exige(titulos == TITULOS_ADMIN, "paso 2: el dueño debe ver las ocho secciones", None, f"{len(titulos)} secciones: {' | '.join(titulos)[:140]}")
        exige(mas_a_existe == 1 and not mas_a_visible, "paso 2: «Más» debe existir pero ir oculto en una ventana de computadora", None, f"botones «Más»: {mas_a_existe}, visible: {mas_a_visible}")
        ok_paso(2, "entró con correo, código y TOTP; ocho secciones")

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
        exige("¿Quién entra?" not in titulos_b and titulos_b == TITULOS_ADMIN[:-1] and pb.locator("#menu button[data-sec=accesos]").count() == 0, "paso 5: B (solo vista) no debe ver «Quién entra» y sí las otras cinco", None, f"{len(titulos_b)} secciones: {' | '.join(titulos_b)[:140]}")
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
        ok_paso(5, "B ve siete secciones y Reportes sin controles")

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
