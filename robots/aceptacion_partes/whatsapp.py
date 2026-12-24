"""R20: el WhatsApp entrante y sus ayudas."""
import re
import time
import uuid
from datetime import timedelta

import galeria as g
import util as u
from util import hay
from aceptacion_partes.comunes import Falla, exige
from aceptacion_partes.asistente import toco, veo
from aceptacion_partes.back_office import config_poner, entorno_admin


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
