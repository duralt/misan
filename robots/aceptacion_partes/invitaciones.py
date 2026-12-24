"""R13: la invitación."""
import json
import re
from datetime import date

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import Falla, exige, leido, varios
from aceptacion_partes.asistente import codigos_de, ir_a_armar, miembros_de, toco, veo
from aceptacion_partes.ayudas_de_pagos import armar_textos, comprobante, mis_avisos, texto_de_wa
from aceptacion_partes.excel import flujo_excel
from aceptacion_partes.ayudas_de_capturas import entrar_con_enlace, fecha_en


def r13():
    R = g.cuenta("r13", "Rosa", "Trece", creadas=g.CREADAS)
    Pe = g.cuenta("r13p", "Pedro", "Rosario", creadas=g.CREADAS)
    Lu = g.cuenta("r13l", "Luis", "Gomez", creadas=g.CREADAS)
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    p = flujo_excel(R)
    F = u.LISTA_REAL["fechas"]   # las 7 fechas de la lista de esta corrida (la 1.ª es hoy en RD)
    D = F[0].day
    p.wait_for_timeout(2500)
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "preparación: debe haber UN san creado desde el Excel", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]
    E = {}   # lo que se lee, para citarlo en el informe
    msgs = {}
    for i_ in range(4):
        g.capturado(p)
        try:
            tocar(p, r"^Enviar invitación", espera=6, indice=i_)
        except AssertionError:
            break
        p.wait_for_timeout(1500)
        its = g.capturado(p)
        _, t_ = texto_de_wa(its)
        t_ = t_ or next((x["v"] for x in its if x["k"] == "copy"), "")
        msgs[t_.split(",")[0].replace("Hola ", "")] = t_
    for nom_, t_ in msgs.items():
        print(f"DIAG R13 WhatsApp a {nom_}: " + t_.replace("\n", " ⏎ "), flush=True)
    E["msgs"] = msgs
    cuota = int(san["cuota"])
    ms = miembros_de(sid)
    cods = codigos_de(sid)
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(fecha,n,san_id)&fechas.san_id=eq.{sid}") or []
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(str(c["fechas"]["fecha"])[:10])
    pedro = next((m for m in ms if m["nombre"].startswith("Pedro")), None)
    luis = next((m for m in ms if m["nombre"].startswith("Luis")), None)
    exige(pedro and luis and pedro["id"] in cods and luis["id"] in cods, "preparación: Pedro (fila 4) y Luis deben tener enlace personal", p, f"{len(ms)} personas, {len(cods)} códigos")
    fechas_pedro = sorted(por.get(pedro["id"], []))
    exige(len(fechas_pedro) == 2 and float(pedro["numeros"]) == 2, "preparación: Pedro lleva 2 números y 2 cobros", p, f"números {pedro['numeros']}, fechas {fechas_pedro}")
    # 1) la persona de 2 turnos abre su enlace
    pi = entrar_con_enlace(Pe, cods[pedro["id"]])
    tarjeta = armar_textos(pi)
    E["tarjeta_pedro"] = re.sub(r"\s+", " ", tarjeta)
    print("DIAG R13 tarjeta de Pedro: " + tarjeta[:700].replace("\n", " · "), flush=True)
    faltan = [f for f in fechas_pedro if not fecha_en(tarjeta, f)]
    exige(not faltan, "la invitación debe mostrar SUS DOS fechas de cobro", pi, f"fechas en la base {fechas_pedro}; no se leen: {faltan}")
    exige(re.search(r"\b2 números", tarjeta) is not None, "la invitación debe mostrar sus 2 números", pi, f"números en la base: {pedro['numeros']}")
    exige(f"RD${2 * cuota:,}" in tarjeta, f"la invitación debe mostrar lo que paga por fecha (2 × cuota = RD${2 * cuota:,})", pi, f"cuota {cuota}")
    g.foto(pi, "r13-tarjeta-pedro", "R13: invitación de la persona con DOS turnos", "enlace personal", abajo=True)
    toco(pi, r"^Aceptar$|^Aceptar invitación$", "debe poder tocarse «Aceptar»")
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, soy yo$", 2)
    g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(4000)
    mp = next((m for m in miembros_de(sid) if m["id"] == pedro["id"]), {})
    exige(mp.get("estado") == "activo" and mp.get("persona_id") == Pe.id, "al aceptar, Pedro queda activo y ligado a su cuenta", pi, f"estado {mp.get('estado')}")
    # 3) una persona de 1 número también acepta
    pl = entrar_con_enlace(Lu, cods[luis["id"]])
    E["tarjeta_luis"] = re.sub(r"\s+", " ", armar_textos(pl))
    print("DIAG R13 tarjeta de Luis: " + E["tarjeta_luis"][:500], flush=True)
    toco(pl, r"^Aceptar$|^Aceptar invitación$", "debe poder tocarse «Aceptar» (1 número)")
    pl.wait_for_timeout(1500)
    g.opt(pl, r"^Sí, soy yo$", 2)
    g.opt(pl, r"^Sí, entrar$", 3)
    pl.wait_for_timeout(4000)
    ml = next((m for m in miembros_de(sid) if m["id"] == luis["id"]), {})
    exige(ml.get("estado") == "activo" and ml.get("persona_id") == Lu.id, "al aceptar, Luis queda activo y ligado a su cuenta", pl, f"estado {ml.get('estado')}")
    # 2) quien organiza los ve como «Aceptó»
    q = ir_a_armar(R, san["nombre"])
    textos = armar_textos(q)
    ya = []


    def norm(t):
        return re.sub(r"\s+", " ", t)

    def paso_h5():
        q5 = ir_a_armar(R, san["nombre"])
        q5.wait_for_timeout(500)
        hallada = False
        for _k in range(10):
            if g.opt(q5, r"Pedro R\.", 2):
                hallada = True
                break
            g.rodar(q5, 450)
            q5.wait_for_timeout(500)
        exige(hallada, "H5: en Armar debe haber la fecha de Pedro", q5, "")
        q5.wait_for_timeout(1500)
        print("DIAG R13 H5 Armar con la fecha de Pedro abierta: " + " | ".join(u.leidos(q5))[:700].replace("\n", " · "), flush=True)
        rx5 = re.compile(r"^Pedro Rosario\s+1 de sus 2 números")
        cand = None
        for loc in u._candidatos(q5, rx5) + [q5.get_by_label(rx5)]:
            try:
                if loc.count() > 0:
                    cand = loc
                    break
            except Exception:
                pass
        exige(cand is not None, "H5: dentro de la fecha debe salir la tarjeta «Pedro Rosario · 1 de sus 2 números…»", q5, "")
        n_ = cand.count()
        caja = u.caja_quieta(cand.first)
        desc = f"etiqueta «Pedro Rosario · 1 de sus 2 números · Turno pedido · Aceptó · RD$7,000», caja x={int(caja['x'])} y={int(caja['y'])} ancho={int(caja['width'])} alto={int(caja['height'])}" if caja else "sin caja"
        print(f"DIAG R13 H5 elemento tocado: {desc}; coincidencias {n_}", flush=True)
        q5.mouse.click(caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2)
        q5.wait_for_timeout(2000)
        abre = hay(q5, r"^Guardar$|Quitar del san|Turnos de|Sus turnos|Tus turnos")
        print("DIAG R13 H5 tras tocar la tarjeta: " + " | ".join(u.leidos(q5))[:500].replace("\n", " · "), flush=True)
        exige(abre, "H5: tocar la tarjeta de la persona dentro de su fecha debe abrir su hoja con la lista de turnos", q5, f"se tocó: {desc}")
        g.foto(q5, "r13-hoja-pedro", "R13: hoja de la persona con 2 turnos", "Armar → fecha → tarjeta", abajo=False)

    def paso_h3b():
        qo = g.a_san(R, san["nombre"])
        toco(qo, r"^Cobros$", "pestaña Cobros")
        qo.wait_for_timeout(2000)
        for _k in range(8):
            if hay(qo, rf"^(?i:{re.escape(u.dia_es(F[5]))}) {F[5].day} {u.MESES3[F[5].month - 1]} {F[5].year}"):
                break
            g.rodar(qo, 450)
            qo.wait_for_timeout(500)
        base_t = set(u.leidos(qo))
        toco(qo, rf"^(?i:{re.escape(u.dia_es(F[5]))}) {F[5].day} {u.MESES3[F[5].month - 1]} {F[5].year}", "la tarjeta de Luis en la ronda")
        qo.wait_for_timeout(2500)
        nuevo_t = [x for x in u.leidos(qo) if x not in base_t]
        print("DIAG R13 H3b tras tocar la tarjeta de Luis (organiza, san formando), nuevo en el árbol: " + (norm(" | ".join(nuevo_t))[:500] or "(nada nuevo)"), flush=True)
        g.foto(qo, "r13-hoja-cobro-luis", "R13: hoja del cobro de Luis vista por quien organiza (san formándose)", "Cobros → tarjeta de Luis", abajo=False)
        hoja = norm(" | ".join(nuevo_t))
        exige(re.search(r"Luis G\. cobra RD\$7,000 el " + re.escape(u.corta(F[5])) + r"\.", hoja) and "Quién le paga y cuánto sale cuando empiece el san." in hoja and "RD$0" not in hoja,
              "H3: la hoja del cobro de otra persona con el san formándose", qo, hoja[:300])

    def paso_h12():
        malos = []
        pm = next((t for n, t in E["msgs"].items() if n.startswith("Pedro")), "")
        lm = next((t for n, t in E["msgs"].items() if n.startswith("Luis")), "")
        for frase in (f"llevas 2 números y pagas RD$2,000 cada mes (el día {D}). Cobras 2 veces, RD$7,000 cada vez: el {u.larga_sin_anio(F[1])} y el {u.larga_sin_anio(F[3])}. Entra aquí",):
            if frase not in norm(pm):
                malos.append(f"mensaje de Pedro sin «{frase}»")
        for frase in (f"llevas 1 número y pagas RD$1,000 cada mes (el día {D})", "Cobras RD$7,000 el"):
            if frase not in norm(lm):
                malos.append(f"mensaje de Luis sin «{frase}»")
        exige(not malos and pm and lm, "H12: el WhatsApp de invitación debe decir lo que cobra", None, "; ".join(malos)[:300] + f"; Pedro: {norm(pm)[:260]}; Luis: {norm(lm)[:260]}")

    def paso_h1():
        malos = []
        tp, tl = E["tarjeta_pedro"], E["tarjeta_luis"]
        for rot, frase in (("Pagas", f"Pagas RD$2,000 cada mes, el día {D} (2 números × RD$1,000), en 5 de las 7 fechas: RD$10,000 en total."), ("Primera cuota", f"Tu primera cuota: {u.corta(F[0])}."),
                           ("Cobras 2 veces", f"Cobras 2 veces, RD$7,000 cada vez: {u.corta(F[1])} y {u.corta(F[3])}."), ("te llegan", "Esos días no pagas: te llegan RD$5,000 cada vez.")):
            if frase not in tp:
                malos.append(f"invitación 2 turnos sin «{frase}»")
        for frase in (f"Cobras RD$7,000 el {u.corta(F[5])}.", "Ese día no pagas: te llegan RD$6,000.", "en 6 de las 7 fechas: RD$6,000 en total."):
            if frase not in tl:
                malos.append(f"invitación 1 turno sin «{frase}»")
        ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=nombre,fecha,bruto,neto,cuota_propia") or []
        pe = sorted((str(e["fecha"])[:10], e["bruto"], e["neto"]) for e in ec if e["nombre"].startswith("Pedro") and int(e["bruto"] or 0) > 0)
        lu = [(str(e["fecha"])[:10], e["bruto"], e["neto"]) for e in ec if e["nombre"].startswith("Luis") and int(e["bruto"] or 0) > 0]
        print(f"DIAG R13 H1 estado_cuotas Pedro (fecha, bruto, neto): {pe}; Luis: {lu}", flush=True)
        if not (len(pe) == 2 and all(b_ == 7000 and n_ == 5000 for _, b_, n_ in pe) and len(lu) == 1 and lu[0][1] == 7000 and lu[0][2] == 6000):
            malos.append(f"los montos de la base no son los de la invitación: Pedro {pe}, Luis {lu}")
        print("DIAG R13 H1 invitación 2 turnos: " + tp[:600], flush=True)
        print("DIAG R13 H1 invitación 1 turno: " + tl[:600], flush=True)
        exige(not malos, "H1: la invitación debe decir pagas / cobras / te llegan y cuadrar con estado_cuotas", None, "; ".join(malos)[:400])

    def paso_h3():
        ps3 = g.a_san(Pe, san["nombre"])
        toco(ps3, r"^Cobros$", "pestaña Cobros")
        ps3.wait_for_timeout(2000)
        txt = norm(armar_textos(ps3))
        print("DIAG R13 H3 Cobros de Pedro (san formando): " + txt[:900], flush=True)
        malos = []
        for frase in ("Cobras RD$7,000 · te llegan RD$5,000", "Tu cuota de RD$2,000 de ese día se descuenta: no la mandas."):
            if frase not in txt:
                malos.append(f"tarjeta sin «{frase}»")
        if re.search(r"Turno RD\$7,000 . tu cuota", txt):
            malos.append("sigue la línea vieja «Turno RD$7,000 − tu cuota RD$2,000»")
        base_t = set(u.leidos(ps3))
        abierta = False
        for etiqueta in (r"Tu cobro",):
            if not g.opt(ps3, etiqueta, 3):
                print(f"DIAG R13 H3 «{etiqueta}» no se encontró para tocar", flush=True)
                continue
            ps3.wait_for_timeout(2200)
            nuevo_t = [x for x in u.leidos(ps3) if x not in base_t]
            hoja = norm(" | ".join(nuevo_t))
            print(f"DIAG R13 H3 tocar «{etiqueta}» (san formando) deja nuevo en pantalla: " + (hoja[:600] or "(nada nuevo)"), flush=True)
            if nuevo_t and re.search(r"Cuadro de diálogo|Alerta|Cerrar|cobra RD|Cobra RD", hoja):
                abierta = True
                if "RD$0" in hoja:
                    malos.append(f"la hoja abierta con «{etiqueta}» muestra «RD$0»")
                if not re.search(r"cobra RD\$7,000 el|Cobras RD\$7,000 el", hoja):
                    malos.append(f"la hoja de «{etiqueta}» no dice «… cobra RD$7,000 el …»")
                if not re.search(r"Quién (te|le) paga y cuánto sale cuando empiece el san\.", hoja):
                    malos.append(f"la hoja de «{etiqueta}» no dice «Quién te paga y cuánto sale cuando empiece el san.»")
                g.foto(ps3, "r13-hoja-cobro-formando", "R13: hoja de un cobro con el san formándose", f"Cobros → {etiqueta}", abajo=False)
                if not g.opt(ps3, r"^Cerrar$", 3):
                    ps3.keyboard.press("Escape")
                ps3.wait_for_timeout(1200)
        if not abierta:
            malos.append("ninguna fila de la pestaña Cobros abrió una hoja de cobro (se tocó: Marta, Rosa, fechas, «Ver el detalle»)")
        exige(not malos, "H1/H3: tarjeta del san y hoja del cobro con el san formándose", ps3, "; ".join(malos)[:400])

    def paso2():
        t = textos
        donde = "Armar"
        if t.count("Aceptó") < 2:
            if g.opt(q, r"^Invitaciones", 6):
                q.wait_for_timeout(3000)
                t = armar_textos(q)
                donde = "Invitaciones"
        print(f"DIAG R13 paso 2 ({donde}): " + t[:600].replace("\n", " · "), flush=True)
        exige(t.count("Aceptó") >= 2 and "Pedro" in t and "Luis" in t, "quien organiza debe ver «Aceptó» con Pedro y con Luis (en Armar o en Invitaciones)", q,
              f"«Aceptó» sale {t.count('Aceptó')} veces en {donde}; en Armar: {textos[:200]}")

    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda f: f["n"])
    f1 = fechas[0]

    def paso4():
        ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&fecha_id=eq.{f1['id']}&select=nombre,debe,bruto,cuota_propia,ganancia,neto") or []
        resumen = "; ".join(f"{e['nombre'].split()[0]}: debe {e['debe']}, bruto {e['bruto']}, cuota propia {e['cuota_propia']}, neto {e['neto']}" for e in ec)
        print("DIAG R13 estado_cuotas fecha 1: " + resumen, flush=True)
        g.nota("ACEPTACION R13 estado_cuotas fecha 1: " + resumen)
        por_nombre = {e["nombre"].split()[0]: e for e in ec}
        exige({"Pedro", "Luis"} <= set(por_nombre), "estado_cuotas debe traer a Pedro y a Luis (ya aceptaron)", None, resumen)
        cobra = [e for e in ec if int(e["bruto"] or 0) > 0]
        malos = []
        for nom, e in por_nombre.items():
            if int(e["bruto"] or 0) > 0:
                if int(e["debe"]) != max(int(e["cuota_propia"]) - int(e["bruto"]), 0) or int(e["neto"]) != max(int(e["bruto"]) - int(e["cuota_propia"]), 0) - int(e["ganancia"] or 0):
                    malos.append(f"{nom} (cobra) debe {e['debe']} neto {e['neto']}")
            else:
                n_ = float(next(m for m in ms if m["nombre"].startswith(nom))["numeros"])
                if int(e["debe"]) != int(cuota * n_):
                    malos.append(f"{nom} debe {e['debe']} y le tocaba {int(cuota * n_)}")
        exige(not malos and cobra, "en la primera fecha cada quien debe cuota × sus números y quien cobra no se paga de más", None, "; ".join(malos) or resumen)

    def paso5():
        d1 = date.fromisoformat(str(f1["fecha"])[:10])
        R.rpc("elegir_forma_de_cobro", p_san=sid, p_forma="transferencia")
        for k_, m_ in enumerate(x for x in ms if x["id"] in cods and x["id"] not in (pedro["id"], luis["id"])):   # las otras dos aceptan por RPC (preparación del robot)
            cx = g.cuenta(f"r13x{k_}", m_["nombre"].split()[0], "Extra", creadas=g.CREADAS)
            st_c, x_c = cx.rpc("aceptar_invitacion", p_codigo=cods[m_["id"]])
            print(f"DIAG R13 {m_['nombre'].split()[0]} acepta por RPC: HTTP {st_c}", flush=True)
        st_a, x_a = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R13 activar_san (robot, para poder pagar): HTTP {st_a} {u.msg(x_a)[:120] if st_a >= 300 else 'activo'}; estado del san: {(g.sdb(f'sanes?id=eq.{sid}&select=estado') or [{}])[0].get('estado')}", flush=True)
        comp = comprobante(R)
        pp = g.abrir(Pe)
        toco(pp, r"^Pagos$", "pestaña Pagos")
        pp.wait_for_timeout(2500)
        pp.wait_for_timeout(1500)
        st_e, filas_e = u.http("GET", f"/rest/v1/estado_cuotas?san_id=eq.{sid}&miembro_id=eq.{pedro['id']}&select=n,fecha,debe,bruto,neto,cuota_propia&order=n", llave=u.ANON, jwt=Pe.jwt)
        print(f"DIAG R13 H2 estado_cuotas con el token de PEDRO: HTTP {st_e}; filas: {json.dumps(filas_e, ensure_ascii=False)}", flush=True)
        g.foto(pp, "r13-pagos-pedro", "R13: Pagos de la persona de 2 turnos (la línea «5 cuotas…» y las filas «no pagas, cobras» se pintan pero no están en el árbol de lectura)", "Pagos", abajo=True)
        pagos_txt = norm(" | ".join(u.leidos(pp)))
        print("DIAG R13 H2 Pagos de Pedro: " + pagos_txt[:1400], flush=True)
        malos2 = []
        filas_ok = isinstance(filas_e, list) and len(filas_e) == 7
        if filas_ok:
            pagan = [f for f in filas_e if f["debe"] == 2 * cuota and f["bruto"] == 0]
            cobran = [f for f in filas_e if f["debe"] == 0 and f["bruto"] == 7000 and f["neto"] == 5000]
            if len(pagan) != 5 or len(cobran) != 2 or [f["n"] for f in filas_e] != list(range(1, 8)):
                malos2.append(f"filas de estado_cuotas con el token de la persona: {len(pagan)} de pago (debe 2 × cuota, bruto 0) y {len(cobran)} de cobro (debe 0, bruto 7000, neto 5000)")
        else:
            malos2.append(f"estado_cuotas con el token de la persona no trae 7 filas: HTTP {st_e}, {filas_e}")
        if malos2:
            print("DIAG R13 H2 FALLA: " + "; ".join(malos2), flush=True)
            E["h2"] = "; ".join(malos2)
        try:
            g.cuota_en_pagos(pp, san["nombre"], d1)
        except AssertionError:
            raise Falla("la cuota de la primera fecha debe salir en Pagos de Pedro", leido(pp), "")
        veo(pp, r"Pagar mi cuota", "debe abrir «Pagar mi cuota»")
        pp.wait_for_timeout(1500)
        with pp.expect_file_chooser(timeout=15000) as fc:
            toco(pp, r"Adjuntar comprobante", "debe haber «Adjuntar comprobante»")
        fc.value.set_files(comp)
        pp.wait_for_timeout(2500)
        toco(pp, r"^Ya pagué$", "debe poder tocarse «Ya pagué»")
        pp.wait_for_timeout(4500)
        filas = g.sdb(f"pagos?fecha_id=eq.{f1['id']}&de_miembro_id=eq.{pedro['id']}&select=id,estado,monto") or []
        exige(len(filas) == 1 and filas[0]["estado"] == "enviado" and filas[0]["monto"] == 2 * cuota, f"«Ya pagué» deja UN pago enviado por RD${2 * cuota:,}", pp,
              f"{len(filas)} pagos: {[(x['estado'], x['monto']) for x in filas]}")
        pd = g.abrir(R)
        toco(pd, r"^Avisos", "campana «Avisos»", espera=10)
        pd.wait_for_timeout(3000)
        av = [a for a in mis_avisos(R) if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
        exige(len(av) == 1, "quien organiza debe tener UN aviso de pago pendiente", pd, f"{len(av)} avisos de pago pendientes")
        clave = re.escape(av[0]["texto"][:22])
        toco(pd, clave, "el aviso pendiente debe poder tocarse")
        veo(pd, r"Me llegó", "el aviso debe abrir el pago con «Me llegó»")
        pd.wait_for_timeout(1500)
        toco(pd, r"^Me llegó", "debe poder tocarse «Me llegó»")
        pd.wait_for_timeout(3500)
        for _ in range(3):
            if hay(pd, r"^Sí, me llegó$"):
                print("DIAG R13 aviso al confirmar: " + " | ".join(u.leidos(pd))[:300].replace("\n", " · "), flush=True)
                tocar(pd, r"^Sí, me llegó$", espera=4)
                pd.wait_for_timeout(3000)
        est = [(x["estado"], x["monto"]) for x in g.sdb(f"pagos?fecha_id=eq.{f1['id']}&de_miembro_id=eq.{pedro['id']}&select=estado,monto") or []]
        exige(est == [("confirmado", 2 * cuota)], f"el pago queda confirmado por el monto completo (RD${2 * cuota:,})", pd, f"pagos: {est}")
        g.opt(pd, r"^Volver$", 6)
        pd.wait_for_timeout(3000)
        exige(not any(a["id"] == av[0]["id"] for a in mis_avisos(R)) and not hay(pd, clave), "al confirmar, el aviso desaparece", pd, "")
        exige("h2" not in E, "H2: Pagos de la persona de 2 turnos", None, E.get("h2", ""))

    def paso6():
        ps = g.a_san(Pe, san["nombre"])
        todo = armar_textos(ps)
        toco(ps, r"^Cobros$", "pestaña Cobros")
        ps.wait_for_timeout(2000)
        todo += " | " + armar_textos(ps)
        faltan = [f for f in fechas_pedro if not fecha_en(todo, f)]
        exige(not faltan, "la persona de 2 turnos debe leer sus dos fechas de cobro en su san", ps, f"fechas {fechas_pedro}; no se leen {faltan}")
        exige("Dividir" not in todo, "NO debe ver «Dividir» con 2 turnos", ps, "")
        toco(ps, r"^Más opciones$", "«Más opciones»")
        ps.wait_for_timeout(1500)
        menu = " | ".join(u.leidos(ps))
        print("DIAG R13 menú del san de Pedro: " + menu[:500].replace("\n", " · "), flush=True)
        exige("Dividir" not in menu, "el menú no debe ofrecer «Dividir» con 2 turnos", ps, menu[:200])
        for etiqueta in (r"^Pedir salir del san", r"^Cambiar de turno"):
            if g.opt(ps, etiqueta, 4):
                ps.wait_for_timeout(2000)
                print(f"DIAG R13 «{etiqueta}» →  " + " | ".join(u.leidos(ps))[:500].replace("\n", " · "), flush=True)
                g.nota(f"ACEPTACION R13 «{etiqueta}» (2 turnos) muestra: " + u.volcado(ps, 300))
                g.opt(ps, r"^Cancelar$|^Cerrar$|^No$|^Volver$", 3)
                ps.wait_for_timeout(1000)
                if not hay(ps, r"Cuadre del san|Mi cuadre|Salir del san"):
                    g.opt(ps, r"^Más opciones$", 3)
                    ps.wait_for_timeout(1000)
            else:
                print(f"DIAG R13 «{etiqueta}» no está en el menú", flush=True)

    varios([("2", paso2), ("H5", paso_h5), ("H3b", paso_h3b), ("H12", paso_h12), ("H1", paso_h1), ("H3", paso_h3), ("4", paso4), ("5", paso5), ("6", paso6)])
