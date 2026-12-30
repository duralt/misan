"""R18 y R19."""
import re
from datetime import timedelta

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import Falla, exige, pant
from aceptacion_partes.asistente import (
    cifras_para_empezar, codigos_de, falta_bloque_para_empezar, hoja_agregar, ir_a_armar, miembros_de, toco, veo,)
from aceptacion_partes.ayudas_de_pagos import armar_textos, comprobante, mis_avisos, texto_de_wa
from aceptacion_partes.ayudas_de_capturas import captura_t37, entrar_con_enlace, volcar_png
from aceptacion_partes.san_abril import _enmascara, _r17x


# ------------------------------------------------------------------ R18: «San Abril» andando
def r18():
    import time as _t
    import builtins

    def print(*a, **k):
        builtins.print(*_enmascara(*a), **k)
    R, p, sid, faltas0, san0 = _r17x("lista_abril_estructura.xlsx", "r18", "r18z", completo=False, directo=True)
    faltas = [("creación: " + x) for x in faltas0]
    nombre_san = san0["nombre"]
    ms = miembros_de(sid)
    cods = codigos_de(sid)
    inv = [m for m in ms if m["rol"] != "organizadora"]
    cuentas, por_miembro = {}, {}
    for i, m in enumerate(inv):
        partes = m["nombre"].split()
        c = g.cuenta(f"r18z{i:02d}", partes[0], " ".join(partes[1:]) or "X", creadas=g.CREADAS)
        cuentas[m["id"]] = c
        por_miembro[m["id"]] = c
    org = next(m for m in ms if m["rol"] == "organizadora")
    por_miembro[org["id"]] = R
    por_nombre = {m["nombre"]: m for m in inv}
    cobrantes = ["Marta Luna Vidal", "Pablo J. Rivas", "Diego Ferrer"]
    for nom in cobrantes:
        g.cuenta_de_cobro(cuentas[por_nombre[nom]["id"]], "Banco Popular", "7801234501")
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    f1 = fechas[0]["id"]
    print(f"DIAG R18 0 cobro por defecto al crear desde Excel: " + ", ".join(f"{k}={v}" for k, v in san0.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)

    def medir(nombre, accion, espera_rx, tope=12):
        t0 = _t.time()
        accion()
        while _t.time() - t0 < tope:
            if hay(pg[0], espera_rx):
                dt = _t.time() - t0
                print(f"DIAG R18 5 tiempo «{nombre}»: {dt:.1f} s", flush=True)
                if dt > 4:
                    faltas.append(f"«{nombre}» tarda {dt:.1f} s (máximo 4 s)")
                return dt
            _t.sleep(0.1)
        faltas.append(f"«{nombre}» no mostró lo esperado en {tope} s (se lee: {pant(pg[0], 200)})")
        print(f"DIAG R18 5 tiempo «{nombre}»: más de {tope} s", flush=True)
        return None

    pg = [None]

    def hasta_la_ultima(nombre, ultima_rx):
        t0 = _t.time()
        for _ in range(60):
            if hay(pg[0], ultima_rx):
                print(f"DIAG R18 5 bajar hasta la última fila de «{nombre}»: {_t.time() - t0:.1f} s", flush=True)
                return True
            g.rodar(pg[0], 500)
            pg[0].wait_for_timeout(150)
        faltas.append(f"en «{nombre}» no se llega a la última fila («{ultima_rx}»)")
        return False

    # --- 5) tiempos con el san formando (26 invitaciones sin aceptar)
    q = g.abrir(R)
    pg[0] = q
    toco(q, r"^Sanes$", "pestaña Sanes")
    q.wait_for_timeout(1500)
    medir("abrir el san", lambda: tocar(q, re.escape(nombre_san), espera=10), r"Cobros|Empezar el san|Armar el san|Más opciones|Invitaciones ·")
    q.wait_for_timeout(1500)
    foto18 = lambda pgx, slug: None
    medir("Armar (Personas y fechas)", lambda: (g.opt(q, r"^Personas y fechas$|^Agregar personas$", 4)), r"Armar el san")
    q.wait_for_timeout(1500)
    foto17_ = lambda slug: (volcar_png(f"r18-armar-{slug}", q))
    try:
        foto17_("arriba")
    except Exception:
        pass
    hasta_la_ultima("Armar", r"Irene Q\.|Irene Quiroga")
    medir("Invitaciones", lambda: g.opt(q, r"^Invitaciones", 4), r"Manda a cada persona su enlace")
    q.wait_for_timeout(1500)
    try:
        volcar_png("r18-invitaciones", q)
    except Exception:
        pass
    hasta_la_ultima("Invitaciones", r"Irene Quiroga")
    # --- 1) aceptan: 4 por pantalla, el resto por RPC
    por_pantalla = ["Diego Ferrer", "Alberto Lucas Soler", "Ignacio Bravo", "Pablo J. Rivas"]
    for nom in por_pantalla:
        m = por_nombre[nom]
        c = cuentas[m["id"]]
        pi = entrar_con_enlace(c, cods[m["id"]])
        t = norm_t = re.sub(r"\s+", " ", armar_textos(pi))
        n = int(float(m["numeros"]))
        print(f"DIAG R18 1 invitación de {nom.split()[0]} ({n} números): " + t[:600], flush=True)
        if not re.search(rf"Pagas RD\${n * 1000:,} en \d+ de las 10 fechas \({n} números? × RD\$1,000\): RD\$[\d,]+ en total\.", t): faltas.append(f"invitación de {nom.split()[0]}: debe decir «Pagas RD${n * 1000:,} en N de las 10 fechas ({n} números × RD$1,000): RD$X en total.» (dice: {t[:260]})")
        if "Ver las 10 fechas" not in t: faltas.append(f"invitación de {nom.split()[0]}: debe tener «Ver las 10 fechas»")
        if re.search(r"\b(?:lun|mar|mié|jue|vie|sáb|dom)\.? \d{1,2} (?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b", t, re.I): faltas.append(f"invitación de {nom.split()[0]}: fecha con el día abreviado")
        if not re.search(r"Cobras RD\$[\d,]+", t): faltas.append(f"invitación de {nom.split()[0]}: no dice lo que cobra")
        if nom in ("Diego Ferrer", "Ignacio Bravo"):
            try:
                volcar_png("r18-invitacion-" + nom.split()[0].lower(), pi)
            except Exception:
                pass
        toco(pi, r"^Aceptar$|^Aceptar invitación$", f"Aceptar ({nom.split()[0]})")
        pi.wait_for_timeout(1500)
        g.opt(pi, r"^Sí, soy yo$", 2)
        g.opt(pi, r"^Sí, entrar$", 3)
        pi.wait_for_timeout(3500)
    try:
        qi = g.a_san(R, nombre_san)
        pg[0] = qi
        cab_i = re.sub(r"\s+", " ", " | ".join(u.leidos(qi)))
        print("DIAG R18 6 san con 4 aceptadas: " + cab_i, flush=True)
        # 4 aceptaron por pantalla: 22 invitadas sin aceptar de 26 → «Para empezar faltan 22» y «Aceptaron 5 de 27» (4 + quien organiza)
        if cifras_para_empezar(sid) != (22, 5, 27): faltas.append(f"preparación: en la base deben faltar 22 por aceptar y aceptar 5 de 27 (con quien organiza); hay {cifras_para_empezar(sid)}")
        faltas.extend(falta_bloque_para_empezar(cab_i, sid))
        volcar_png("r18-san-falta-que-acepten", qi)
        captura_t37(qi, "san-armando", "claro")    # el san armándose, visto por quien organiza (0.37.0)
        captura_t37(qi, "san-armando", "oscuro")
        g.opt(qi, r"^Ver quiénes faltan$|^Invitaciones", 5)
        qi.wait_for_timeout(2500)
        tocar(qi, r"^Copiar su mensaje", espera=6, indice=0)
        qi.wait_for_timeout(1500)
        vi = pant(qi, 900)
        print("DIAG R18 6 Invitaciones (una enviada, cuatro aceptaron): " + vi, flush=True)
        if not re.search(r"Enviadas 5 de 26 · aceptaron 4", vi): faltas.append("«Invitaciones» debe decir «Enviadas 5 de 26 · aceptaron 4» (4 aceptadas + 1 copiada) (se lee: " + vi[:200] + ")")
        volcar_png("r18-invitaciones-estados-arriba", qi)
        g.escribir_libre(qi, r"Buscar por nombre", "diego")
        qi.wait_for_timeout(1500)
        vd = pant(qi, 500)
        print("DIAG R18 6 buscador «diego»: " + vd, flush=True)
        if not re.search(r"Aceptó", vd): faltas.append("la fila de Diego debe decir «Aceptó» (se lee: " + vd[:200] + ")")
        volcar_png("r18-invitaciones-acepto", qi)
    except Exception as ex:
        faltas.append(f"Invitaciones con estados: {u.limpio(ex)[:140]}")
    for m in inv:
        if m["nombre"] in por_pantalla:
            continue
        st, x = cuentas[m["id"]].rpc("aceptar_invitacion", p_codigo=cods[m["id"]])
        if st >= 300:
            faltas.append(f"aceptar_invitacion de {m['nombre'].split()[0]}: {u.msg(x)[:80]}")
    ms2 = miembros_de(sid)
    no_activos = [m["nombre"].split()[0] for m in ms2 if m["estado"] != "activo"]
    print(f"DIAG R18 1 miembros activos: {sum(1 for m in ms2 if m['estado'] == 'activo')} de {len(ms2)}; no activos: {no_activos}", flush=True)
    if no_activos: faltas.append(f"no aceptaron: {no_activos}")
    # Luis R. M. / Luis R. C.: distintos en un aviso de quien organiza
    try:
        pv = g.abrir(R)
        toco(pv, r"^Avisos", "Avisos de Elena", espera=10)
        pv.wait_for_timeout(3000)
        tv = ""
        for _ in range(12):
            tv += " | " + " | ".join(u.leidos(pv))
            g.rodar(pv, 500)
            pv.wait_for_timeout(300)
        tv = re.sub(r"\s+", " ", tv)
        luis = sorted(set(re.findall(r"Luis R\.(?: [MC]\.)?", tv)))
        print(f"DIAG R18 7 Luis en los avisos de Elena: {luis}; trozo: " + " ## ".join(re.findall(r"[^|]{0,40}Luis R\.[^|]{0,60}", tv))[:400], flush=True)
        if "Luis R. M." in tv or "Luis R. C." in tv:
            if not ("Luis R. M." in tv and "Luis R. C." in tv): faltas.append(f"en los avisos solo sale uno de los dos Luis: {luis}")
        else:
            faltas.append(f"en los avisos no se distinguen los dos Luis R. (se leen: {luis})")
        volcar_png("r18-avisos-luis", pv)
    except Exception as ex:
        faltas.append(f"avisos de Elena: {u.limpio(ex)[:140]}")
    # --- 2) Empezar el san
    q = g.a_san(R, nombre_san)
    pg[0] = q
    if g.opt(q, r"^Empezar el san", 5):
        q.wait_for_timeout(2500)
        g.opt(q, r"^Empezar$", 4)
        q.wait_for_timeout(6000)
    san1 = (g.sdb(f"sanes?id=eq.{sid}&select=*") or [{}])[0]
    print(f"DIAG R18 2 estado del san tras «Empezar el san»: {san1.get('estado')}; pantalla: " + pant(q, 400), flush=True)
    print("DIAG R18 3 cobro del san ya activo: " + ", ".join(f"{k}={v}" for k, v in san1.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)
    if san1.get("estado") != "activo":
        faltas.append(f"«Empezar el san» no dejó el san activo (estado {san1.get('estado')}; se lee: {pant(q, 200)})")
        raise Falla("; ".join(faltas)[:1100], pant(q, 200), "")
    # --- 5) Miembros y Pagos con el san activo
    q = g.a_san(R, nombre_san)
    pg[0] = q
    medir("Miembros", lambda: tocar(q, r"^Miembros$", espera=8), r"¿Cómo cobras en este san\?|participantes")
    hasta_la_ultima("Miembros", r"Irene Quiroga")
    q = g.abrir(R)
    pg[0] = q
    medir("Pagos", lambda: g.opt(q, r"^Pagos$", 4), r"Tus cuotas y lo que falta confirmar")
    # --- 3) fecha 1
    cob_f1 = {por_nombre[n]["id"]: n for n in cobrantes}
    estc = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=*") or []
    if estc:
        print("DIAG R18 3 columnas de estado_cuotas: " + ", ".join(estc[0].keys()), flush=True)
    pagadores = [m for m in ms2 if m["id"] not in cob_f1]
    print(f"DIAG R18 3 pagan en la fecha 1: {len(pagadores)} (esperado 24)", flush=True)
    # una persona paga por pantalla: Alberto (1 número)
    A = cuentas[por_nombre["Alberto Lucas Soler"]["id"]]
    filas_a = u.lista(A.rpc("mis_pagos_de_fecha", p_fecha=f1)[1])
    print(f"DIAG R18 3 a quién le paga Alberto (servidor): {[(x.get('para_nombre') or x.get('para'), x.get('monto')) for x in filas_a][:5]}", flush=True)
    comp = comprobante(A)
    pa = g.abrir(A)
    toco(pa, r"^Pagos$", "pestaña Pagos de Alberto")
    pa.wait_for_timeout(3000)
    print("DIAG R18 3 Pagos de Alberto: " + pant(pa, 700), flush=True)
    try:
        volcar_png("r18-pagos-de-quien-paga", pa)
    except Exception:
        pass
    pago_ui = None
    try:
        g.cuota_en_pagos(pa, nombre_san, u.LISTA_ABRIL["fechas"][0])
        veo(pa, r"Pagar mi cuota", "debe abrir «Pagar mi cuota»")
        pa.wait_for_timeout(1500)
        print("DIAG R18 3 «Pagar mi cuota» de Alberto: " + pant(pa, 700), flush=True)
        with pa.expect_file_chooser(timeout=15000) as fc:
            tocar(pa, r"Adjuntar comprobante", espera=8)
        fc.value.set_files(comp)
        pa.wait_for_timeout(2500)
        tocar(pa, r"^Ya pagué$", espera=8)
        pa.wait_for_timeout(4500)
    except Exception as ex:
        faltas.append(f"Alberto no pudo pagar por pantalla: {u.limpio(ex)[:140]} (se lee: {pant(pa, 160)})")
    mia = g.miembro_de(sid, A)
    pagos_a = g.sdb(f"pagos?fecha_id=eq.{f1}&de_miembro_id=eq.{mia}&select=id,estado,para_miembro_id,monto") or []
    print(f"DIAG R18 3 pagos de Alberto en la base: {[(x['estado'], x['monto']) for x in pagos_a]}", flush=True)
    if pagos_a:
        # quien recibe lo confirma por pantalla (Avisos → «Me llegó»)
        rec = por_miembro.get(pagos_a[0]["para_miembro_id"])
        if rec is not None:
            pr = g.abrir(rec)
            try:
                toco(pr, r"^Avisos", "Avisos de quien recibe", espera=10)
                pr.wait_for_timeout(3000)
                avs = [a for a in mis_avisos(rec) if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
                if avs:
                    toco(pr, re.escape(avs[0]["texto"][:22]), "el aviso pendiente")
                    veo(pr, r"Me llegó", "«Me llegó»")
                    pr.wait_for_timeout(1500)
                    toco(pr, r"^Me llegó", "«Me llegó»")
                    pr.wait_for_timeout(3500)
                    g.opt(pr, r"^Sí, me llegó$|^Confirmar$|^Sí$", 3)
                    pr.wait_for_timeout(2500)
                else:
                    faltas.append("quien recibe el pago de Alberto no tiene el aviso pendiente")
            except Exception as ex:
                faltas.append(f"confirmar por pantalla: {u.limpio(ex)[:140]}")
            est = (g.sdb(f"pagos?id=eq.{pagos_a[0]['id']}&select=estado") or [{}])[0].get("estado")
            print(f"DIAG R18 3 pago de Alberto tras «Me llegó»: {est}", flush=True)
            if est != "confirmado":
                faltas.append(f"«Me llegó» no dejó confirmado el pago de Alberto (estado {est})")
                g.confirmar(rec, pagos_a[0]["id"])
            if any(a["id"] == avs[0]["id"] for a in mis_avisos(rec)) if avs else False:
                faltas.append("el aviso pendiente no desaparece al confirmar")
    DG = por_nombre["Diego Ferrer"]["id"]
    snap = {"parcial": False}

    def db_diego():
        pgs = g.sdb(f"pagos?fecha_id=eq.{f1}&para_miembro_id=eq.{DG}&estado=eq.confirmado&select=monto") or []
        return len(pgs), sum(float(x["monto"]) for x in pgs)

    def leer_te_han_pagado(momento):
        n_db, s_db = db_diego()
        qd = g.a_san(cuentas[DG], nombre_san)
        qd.wait_for_timeout(1500)
        tx = ""
        foto_ok = False
        for pas in range(2):
            for _ in range(6):
                lec = " | ".join(u.leidos(qd))
                tx += " | " + lec
                if not foto_ok and re.search(r"Te han pagado \d+ de|Ya te pagaron las", lec):
                    foto_ok = True
                    try:
                        volcar_png("r18-diego-te-han-pagado-" + momento, qd)
                    except Exception:
                        pass
                g.rodar(qd, 400)
                qd.wait_for_timeout(250)
            if pas == 0:
                g.rodar(qd, -5000)
                toco(qd, r"^Cobros$", "pestaña Cobros")
                qd.wait_for_timeout(1800)
        tx = re.sub(r"\s+", " ", tx)
        m1 = re.search(r"Te han pagado (\d+) de (\d+) personas · RD\$([\d,]+) de RD\$([\d,]+)", tx)
        m2 = re.search(r"Ya te pagaron las (\d+) personas: RD\$([\d,]+)", tx)
        print(f"DIAG R18 8 Diego, {momento}: base {n_db} confirmados, RD${s_db:,.0f}; pantalla: " + (m1 or m2 or re.search(r"[^|]{0,30}(?:pagado|pagaron)[^|]{0,60}", tx) or type('x', (), {'group': lambda self, i=0: '(no se lee «Te han pagado…»)'})()).group(0), flush=True)
        if momento == "parcial":
            if not m1: faltas.append(f"Diego (parcial, {n_db} pagos confirmados): debe decir «Te han pagado n de N personas · RD$X de RD$Y»"); return
            if int(m1.group(1)) != n_db or int(m1.group(3).replace(",", "")) != int(s_db): faltas.append(f"Diego (parcial): la pantalla dice {m1.group(1)} personas y RD${m1.group(3)}, la base {n_db} y RD${s_db:,.0f}")
        else:
            if not m2: faltas.append(f"Diego (completo, {n_db} confirmados): debe decir «Ya te pagaron las N personas: RD$X» (se lee: " + (m1.group(0) if m1 else "nada") + ")"); return
            if int(m2.group(1)) != n_db or int(m2.group(2).replace(",", "")) != int(s_db): faltas.append(f"Diego (completo): la pantalla dice {m2.group(1)} personas y RD${m2.group(2)}, la base {n_db} y RD${s_db:,.0f}")
    # las demás, por RPC
    n_filas, a_cuantos = {}, {}
    # 0.46.0: con la regla nueva, cada pagador directo le paga a UNA sola persona (Alberto, ya leído arriba, también)
    parten = [] if len(filas_a) == 1 else [f"Alberto ({len(filas_a)})"]
    for m in pagadores:
        c = por_miembro[m["id"]]
        if m["id"] == mia:
            continue
        st, rr = c.rpc("mis_pagos_de_fecha", p_fecha=f1)
        filas = u.lista(rr) if st < 300 else []
        n_filas[m["nombre"].split()[0]] = len(filas)
        # quien organiza, cuando entrega lo que cobra «por quien organiza», sí le paga a varias: eso queda como estaba
        if len(filas) != 1 and not (m["id"] == org["id"] and any(x.get("via") != "directo" for x in filas)):
            parten.append(f"{m['nombre']} ({len(filas) if st < 300 else 'HTTP ' + str(st)})")
        for fila in filas:
            r = g.pagar(c, f1, fila["para_miembro_id"])
            rec = por_miembro.get(fila["para_miembro_id"])
            if rec is not None:
                g.confirmar(rec, r)
            a_cuantos[m["id"]] = a_cuantos.get(m["id"], 0) + 1
            if not snap["parcial"] and fila["para_miembro_id"] == DG and db_diego()[0] >= 3:
                snap["parcial"] = True
                try:
                    leer_te_han_pagado("parcial")
                except Exception as ex:
                    faltas.append(f"Diego parcial: {u.limpio(ex)[:140]}")
    dist = sorted(set(a_cuantos.values()))
    print(f"DIAG R18 3 a cuántas personas le paga cada pagador (por RPC): {dist}; pagadores sin filas: {[k for k, v in n_filas.items() if v == 0][:5]}", flush=True)
    if parten:
        faltas.append(f"en la fecha 1 cada pagador debe pagarle a UNA sola persona; no cumplen: {parten[:8]}")
    # si la forma es «por quien organiza», Elena paga a los 3 que cobran
    st, rr = R.rpc("mis_pagos_de_fecha", p_fecha=f1)
    filas_r = u.lista(rr) if st < 300 else []
    print(f"DIAG R18 3 Elena tiene {len(filas_r)} pagos que hacer en la fecha 1: {[(x.get('para_nombre') or x.get('para'), x.get('monto')) for x in filas_r][:6]}", flush=True)
    for fila in filas_r:
        r = g.pagar(R, f1, fila["para_miembro_id"])
        rec = por_miembro.get(fila["para_miembro_id"])
        if rec is not None:
            g.confirmar(rec, r)
    try:
        leer_te_han_pagado("completo")
    except Exception as ex:
        faltas.append(f"Diego completo: {u.limpio(ex)[:140]}")
    # --- 3) base
    estc = g.sdb(f"estado_cuotas?san_id=eq.{sid}&n=eq.1&select=*") or []
    print(f"DIAG R18 3 estado_cuotas de la fecha 1: {len(estc)} filas", flush=True)
    if len(estc) != 27: faltas.append(f"estado_cuotas de la fecha 1 tiene {len(estc)} filas (esperado 27)")
    esperado = {"Marta Luna Vidal": (20000, 18000), "Pablo J. Rivas": (30000, 27000), "Diego Ferrer": (50000, 45000)}
    for nom, (br, ne) in esperado.items():
        fila = next((x for x in estc if x.get("nombre") == nom), None)
        if not fila:
            faltas.append(f"estado_cuotas no trae a {nom}")
            continue
        print(f"DIAG R18 3 {nom.split()[0]}: bruto {fila.get('bruto')}, neto {fila.get('neto')}, debe {fila.get('debe')}", flush=True)
        if float(fila.get("bruto") or 0) != br or float(fila.get("neto") or 0) != ne: faltas.append(f"{nom.split()[0]}: bruto {fila.get('bruto')} neto {fila.get('neto')} (esperado {br}/{ne})")
    for nom in ("Ignacio Bravo", "Alberto Lucas Soler", "Elena Marin"):
        fila = next((x for x in estc if x.get("nombre") == nom), None)
        print(f"DIAG R18 3 fila de estado_cuotas de {nom.split()[0]}: " + (", ".join(f"{k}={v}" for k, v in fila.items() if k not in ("san_id", "fecha_id", "miembro_id")) if fila else "(no está)"), flush=True)
    al_dia = [x for x in estc if x.get("al_dia") is True or (x.get("al_dia") is None and float(x.get("debe") or 0) == 0)]
    print(f"DIAG R18 3 al día en la fecha 1: {len(al_dia)} de {len(estc)}; con deuda: {[(x.get('nombre', '')[:12], x.get('debe')) for x in estc if float(x.get('debe') or 0) != 0][:5]}", flush=True)
    if len(al_dia) != len(estc): faltas.append(f"en la fecha 1 hay {len(estc) - len(al_dia)} filas con deuda")
    pg_ok = g.sdb(f"pagos?fecha_id=eq.{f1}&estado=eq.confirmado&select=monto,de_miembro_id") or []
    de_pagadores = sum(float(x["monto"]) for x in pg_ok if x["de_miembro_id"] in {m["id"] for m in pagadores} and x["de_miembro_id"] != org["id"])
    total_conf = sum(float(x["monto"]) for x in pg_ok)
    print(f"DIAG R18 3 confirmado: total RD${total_conf:,.0f}; de los pagadores sin Elena RD${de_pagadores:,.0f}; pagos confirmados {len(pg_ok)}", flush=True)
    # --- 4) pantallas de quien organiza y de quien cobra
    for etiqueta, cuenta in (("quien organiza (Elena)", R), ("Diego, cobra en la fecha 1", cuentas[por_nombre["Diego Ferrer"]["id"]])):
        qq = g.a_san(cuenta, nombre_san)
        pg[0] = qq
        toco(qq, r"^Cobros$", "pestaña Cobros")
        qq.wait_for_timeout(2000)
        tx = re.sub(r"\s+", " ", " | ".join(u.leidos(qq)))
        print(f"DIAG R18 4 san de {etiqueta}: " + tx[:900], flush=True)
        try:
            volcar_png("r18-san-" + etiqueta.split()[0].lower().strip("(),"), qq)
        except Exception:
            pass
        if "Diego" in etiqueta and not re.search(r"Cobras RD\$50,000 · te llegan RD\$45,000", tx): faltas.append("el san de Diego no dice «Cobras RD$50,000 · te llegan RD$45,000»")
        if "Elena" in etiqueta and not re.search(r"Marta|Pablo|Diego", tx): faltas.append("el san de quien organiza no muestra quién cobra en la fecha 1")
    if faltas:
        raise Falla("; ".join(faltas)[:1100], "", "")


def r19():
    """Cada versión publicada manda a la gente a SU misma app: el enlace personal del mensaje empieza por APP_URL."""
    D = g.cuenta("r19d", "Dina", "Diecinueve", creadas=g.CREADAS)
    Ot = g.cuenta("r19c", "Carla", "Mena", celular=False, creadas=g.CREADAS)
    s = g.crear_san(D, "San R19", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R19")
    hoja_agregar(q)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Lucia Quince")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    ms = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(ms) == 1 and ms[0]["id"] in cods, "preparación: una invitada con enlace personal", q, f"{len(ms)} filas, {len(cods)} códigos")
    cod = cods[ms[0]["id"]]
    pn = g.a_san(D, "San R19")
    toco(pn, r"^Ver quiénes faltan$|^Invitaciones", "«Ver quiénes faltan» (o «Invitaciones»)", espera=8)
    pn.wait_for_timeout(2500)
    g.capturado(pn)
    try:
        tocar(pn, r"^Enviar invitación", espera=6, indice=0)
    except AssertionError:
        tocar(pn, r"^Copiar su mensaje", espera=6, indice=0)
    pn.wait_for_timeout(1500)
    its = g.capturado(pn)
    _, texto = texto_de_wa(its)
    texto = texto or next((x["v"] for x in its if x["k"] == "copy"), "")
    esperado = u.APP_URL.rstrip("/") + "/#/u/" + cod
    enl = re.search(r"https?://\S+#/u/\S+", texto)
    enl = enl.group(0).rstrip(".,)") if enl else ""
    print(f"DIAG R19 1 mensaje (enlace enmascarado): {len(texto)} caracteres; empieza por APP_URL: {enl.startswith(u.APP_URL.rstrip('/') + '/#/u/')}; enlace == APP_URL + código: {enl == esperado}", flush=True)
    try:
        volcar_png("r19-invitaciones", pn)
    except Exception:
        pass
    exige(esperado in texto, "el mensaje de la invitación debe llevar el enlace APP_URL sin barra final + «/#/u/» + código", pn,
          f"enlace en el mensaje: {enl[:90]}; esperado: {esperado[:90]}")
    exige(enl == esperado, "el enlace del mensaje debe ser exactamente APP_URL + «/#/u/» + código", pn, f"enlace: {enl[:90]}")
    # ese enlace, tal cual, en frío, con otra cuenta
    pi = g.contexto(Ot)
    Ot.pagina = pi
    pi.goto(enl, wait_until="load", timeout=60000)
    u.listo(pi)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Acepto y sigo$", 4)
    esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
    pi.wait_for_timeout(2000)
    exige(pi.url.startswith(u.APP_URL), "el enlace debe abrir la misma versión (APP_URL)", pi, pi.url.split("#")[0])
    toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar»")
    pi.wait_for_timeout(2000)
    t2 = pant(pi, 300)
    print("DIAG R19 2 tras «Aceptar»: " + t2, flush=True)
    try:
        volcar_png("r19-eres", pi)
    except Exception:
        pass
    exige(hay(pi, r"¿Eres Lucia Quince\?"), "al abrir el enlace del mensaje y aceptar debe salir «¿Eres Lucia Quince?»", pi, t2)
    mi = (g.sdb(f"miembros_invitacion?miembro_id=eq.{ms[0]['id']}&select=codigo") or [{}])[0].get("codigo")
    exige(mi == cod, "en la base el código debe ser el de esa invitación", pi, "el código de la base no coincide con el del enlace")
