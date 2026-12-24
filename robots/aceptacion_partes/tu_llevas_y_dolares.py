"""R27 («tú llevas») y R28 (san en dólares)."""
import re
import time
from datetime import timedelta

import galeria as g
import util as u
from aceptacion_partes.comunes import Falla, exige, leido
from aceptacion_partes.asistente import iniciar_nuevo, pregunta_actual, responder, toco
from aceptacion_partes.ayudas_de_pagos import armar_textos, mis_avisos
from aceptacion_partes.por_numeros import (
    R26_FOTOS, R26_TAG, _r26_bajar_hasta, _r26_crear, _r26_diag, _r26_entrar, _r26_foto, _r26_icono, _r26_miembros,
    _r26_nota, _r26_texto, _r26_ver,)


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
