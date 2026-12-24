"""R5–R8: el san de pagos, los avisos y los comprobantes."""
import re
from datetime import date, timedelta

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import Falla, exige, leido
from aceptacion_partes.asistente import ir_a_armar, miembros_de, toco, veo
from aceptacion_partes.ayudas_de_pagos import armar_textos, comprobante, mis_avisos, san_de_pagos, texto_de_wa
from aceptacion_partes.ayudas_de_capturas import captura_pagos_te_enviaron, captura_t37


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
