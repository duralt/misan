"""R3: el camino de Excel."""
import os
import re

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido
from aceptacion_partes.asistente import (
    codigos_de, ir_a_armar, miembros_de, pregunta_actual, responder, toco, toco_nuevo_san, veo,)
from aceptacion_partes.ayudas_de_pagos import MESES, MESES_LARGOS, texto_de_wa
from aceptacion_partes.ayudas_de_capturas import volcar_png


# ------------------------------------------------------------------ R3: Excel (pendiente de la 0.33.0)
def espera_resumen(p, etq, segundos=10):
    """«Revisa lo que leímos»: el resumen («27 personas · 100 números · …») aparece al escribir el valor del número y empuja el
    contenido hacia abajo. Antes de tocar nada más se espera a que esté a la vista (y la pantalla ya quieta)."""
    try:
        u.esperar(p, r"\d+ personas · \d+ números", espera=segundos)
    except AssertionError:
        print(f"DIAG {etq} no salió el resumen «n personas · n números» en {segundos} s; se sigue", flush=True)
    p.wait_for_timeout(400)


def exige_enlace_por_persona(p, etq):
    """Antes de «Seguir»: «Cada quien con su enlace» debe ser la opción marcada de «¿Cómo van a entrar?» (si no, el san se
    crea sin enlaces). Se lee por accesibilidad (radio + is_checked). Si está mal, se corrige tocándola y se vuelve a comprobar."""
    rx = re.compile(r"^Cada quien con su enlace")
    radio = p.get_by_role("radio", name=rx)
    try:
        radio.first.wait_for(state="attached", timeout=4000)
    except Exception:
        print(f"DIAG {etq} no se pudo comprobar «Cada quien con su enlace»: la pantalla no expone ese radio", flush=True)
        return
    marcado = radio.first.is_checked()
    if not marcado:
        print(f"DIAG {etq} la opción de entrada no era «Cada quien con su enlace»; se corrige", flush=True)
        g.opt(p, r"^Cada quien con su enlace", 6)
        p.wait_for_timeout(800)
        marcado = radio.first.is_checked()
    if not marcado:
        raise Falla(f"{etq}: antes de «Seguir», «Cada quien con su enlace» debe quedar marcada en «¿Cómo van a entrar?»", leido(p), "el san se crearía sin enlaces")


def soltar_celulares_de_la_lista():
    """Si una cuenta de robot de otra corrida quedó con un celular validado de la lista de Excel (809-555-01xx), la invitación
    se ligaría a ella y nadie más podría responderla: se le quita la validación. Solo cuentas inventadas (@misan.test)."""
    for f in g.sdb("personas_privado?telefono=like.%2B180955501*&telefono_validado_en=not.is.null&select=persona_id") or []:
        st, us = u.http("GET", f"/auth/v1/admin/users/{f['persona_id']}", llave=u.SERVICIO)
        if st < 300 and str((us or {}).get("email") or "").endswith("misan.test"):
            st, _ = u.http("PATCH", f"/rest/v1/personas_privado?persona_id=eq.{f['persona_id']}", {"telefono_validado_en": None}, llave=u.SERVICIO)
            print(f"DIAG celular de la lista suelto de un resto de otra corrida: HTTP {st}", flush=True)


def flujo_excel(R, ganchos=None):
    """Nuevo san → Traerlo de Excel (lista_estructura_real, «Sí, soy esta fila») → … → «Invitaciones». Devuelve la página."""
    # Fechas VIVAS: la plantilla trae fechas fijas y la app propone las fechas desde «hoy»; se genera la lista de esta corrida.
    ruta = u.excel_estructura_real(os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "lista_estructura_real.xlsx"))
    soltar_celulares_de_la_lista()
    p = g.abrir(R)
    toco_nuevo_san(p)
    toco(p, r"Traerlo de Excel", "Traerlo de Excel", espera=12)
    veo(p, r"¿Ya tienes tu lista en Excel", "debe preguntar si ya tiene la lista", espera=12)
    toco(p, r"Sí, la subo ahora", "Sí, la subo ahora")
    veo(p, r"Traer desde Excel", "debe abrir «Traer desde Excel»")
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "Elegir mi archivo")
    fc.value.set_files(ruta)
    p.wait_for_timeout(3500)
    veo(p, r"Revisa lo que leímos", "tras subir debe salir «Revisa lo que leímos»", espera=15)
    if ganchos and ganchos.get("revision"):
        ganchos["revision"](p)
    for _ in range(6):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    espera_resumen(p, "R3")
    g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1200)
    exige_enlace_por_persona(p, "R3")
    toco(p, r"^Seguir$", "Seguir tras la revisión")
    p.wait_for_timeout(2500)
    for _ in range(30):
        if hay(p, r"Manda a cada persona su enlace"):
            break
        t = pregunta_actual(p)
        if t is None:
            if g.opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 3):
                p.wait_for_timeout(5000)
                continue
            p.wait_for_timeout(1500)
            if g.opt(p, r"^Acomodar a los que faltan", 2):
                p.wait_for_timeout(2500)
            continue
        if t.startswith("Así queda"):
            if ganchos and ganchos.get("resumen"):
                ganchos["resumen"](p)
                ganchos["resumen"] = None
            try:
                tocar(p, r"^Crear san$", espera=8)
            except AssertionError:
                if not hay(p, r"Manda a cada persona su enlace"):
                    raise
            p.wait_for_timeout(5000)
            for _e in range(14):   # hasta ~12 s más: el servidor puede tardar en crear el san
                if hay(p, r"Manda a cada persona su enlace") or not (pregunta_actual(p) or "").startswith("Así queda"):
                    break
                p.wait_for_timeout(900)
            if not hay(p, r"Manda a cada persona su enlace") and (pregunta_actual(p) or "").startswith("Así queda"):
                # «Crear san» no tuvo efecto: la app dice junto al botón por qué (p. ej. «Fila 1 · …: el 17 dic 2026 no es una fecha de este san»).
                lineas = [x for x in u.leidos(p)]
                razon = [x for x in lineas if re.match(r"\s*Fila \d+", x) or re.search(r"no es una fecha de este san|Falta |Revisa |Corrige |Se perdió|Así nadie ahorra", x)]
                raise Falla("Excel: tras tocar «Crear san» el resumen «Así queda tu san» sigue ahí y no se creó el san. La app dice: "
                            + (" | ".join(u.limpio(x)[:200] for x in razon[:3]) or "(no se lee ninguna razón junto al botón)")
                            + f" · Fechas de esta corrida: {', '.join(f.isoformat() for f in u.LISTA_REAL.get('fechas', []))}",
                            leido(p), "«Crear san» sin efecto")
            continue
        if ganchos and ganchos.get("pregunta"):
            ganchos["pregunta"](p, t)
        responder(p, t, "San R3", False)
        p.wait_for_timeout(1500)
    return p


def r3():
    R = g.cuenta("r3", "Rosa", "Excel", creadas=g.CREADAS)
    p = flujo_excel(R)
    p.wait_for_timeout(2500)
    pant = u.leidos(p)
    filas = [x for x in pant if re.search(r"^Enviar invitación", x)]
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "debe haber UN san en la base", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]
    ms = miembros_de(sid)
    cod = codigos_de(sid)
    cob = g.sdb(f"cobros?select=id,miembro_id,numeros,fecha_id,fechas!inner(fecha,san_id)&fechas.san_id=eq.{sid}") or []
    fechas = g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or []
    base = (f"orden {san.get('orden')}; {len(ms)} personas, {sum(float(m.get('numeros') or 0) for m in ms):g} números, {len(cob)} cobros en "
            f"{len({c['fecha_id'] for c in cob})} fechas, {len(cod)} códigos")
    g.foto(p, "r3-final", "R3: pantalla tras «Crear san»", "Excel → … → Crear san", abajo=False)
    exige("Manda a cada persona su enlace" in " | ".join(pant), "el final debe ser «Invitaciones», no «Invita con el enlace»", p, base)
    exige(san.get("orden") == "a_mano", "el san debe quedar «a mano»", p, base)
    exige(len(ms) == 5 and sum(float(m.get("numeros") or 0) for m in ms) == 7, "en la base: 5 personas y 7 números", p, base)
    exige(len(cob) == 7 and len({c["fecha_id"] for c in cob}) == 7, "en la base: 7 cobros en 7 fechas distintas", p, base)
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(str(c["fechas"]["fecha"])[:10])
    mid_de = {m["nombre"]: m["id"] for m in ms}
    ana = next((m for m in ms if m.get("rol") == "organizadora"), None)   # la fila 1 («Sí, soy esta fila») es quien organiza
    pedro = next((m for m in ms if m["nombre"].startswith("Pedro")), None)
    exige(ana and pedro, "en la base deben estar quien organiza y Pedro", p, base + "; nombres: " + ", ".join(m["nombre"] + "/" + str(m.get("rol")) for m in ms))
    fa, fp = sorted(por.get(ana["id"], [])), sorted(por.get(pedro["id"], []))
    exige(len(fa) == 2 and len(set(fa)) == 2 and len(fp) == 2 and len(set(fp)) == 2, "quien organiza y la fila 4 deben tener DOS cobros cada una, en fechas distintas", p,
          base + f"; fechas de la fila 1: {fa}; de la fila 4: {fp}")
    f_ex = [f.isoformat() for f in u.LISTA_REAL["fechas"]]   # las fechas de la lista de ESTA corrida (1.ª fila y 4.ª fila)
    exige(f_ex[0] in fa and f_ex[1] in fp, "la fecha escrita en su fila del Excel debe ser una de sus dos", p, base + f"; fila 1 {fa} (esperada {f_ex[0]}); fila 4 {fp} (esperada {f_ex[1]})")
    exige(len(filas) == 4 and len(cod) == 4, "«Invitaciones» debe tener 4 filas «Enviar invitación» (todas menos quien organiza)", p, base + f"; filas en pantalla {len(filas)}")
    exige(any(re.search(r"Enviar a (todos|los \d+ que faltan), uno por uno", x) for x in pant), "debe estar «Enviar a los n que faltan, uno por uno»", p, base)
    # cada mensaje con sus números, lo que paga y TODAS sus fechas
    for i in range(len(filas)):
        g.capturado(p)
        toco(p, r"^Enviar invitación", f"botón de enviar de la fila {i + 1}", indice=i)
        p.wait_for_timeout(1500)
        items = g.capturado(p)
        url, texto = texto_de_wa(items)
        if not texto:
            texto = next((x["v"] for x in items if x["k"] == "copy"), "")
        print(f"DIAG R3 WhatsApp fila {i + 1}: " + texto.replace("\n", " ⏎ "), flush=True)
        m = next((m for m in ms if m["nombre"].split()[0] in texto and m.get("rol") != "organizadora"), None)
        exige(m is not None, f"el mensaje de la fila {i + 1} debe llevar el nombre de la persona", p, f"texto: {texto[:140]}")
        esperadas = sorted(por.get(m["id"], []))
        faltan = [f for f in esperadas if f"{int(f[8:10])} de {MESES_LARGOS[int(f[5:7]) - 1]}" not in texto and f"{int(f[8:10])} {MESES[int(f[5:7]) - 1]}" not in texto]
        n = int(float(m["numeros"]))
        exige(not faltan and re.search(rf"\b{n}\b", texto) and re.search(r"RD\$ ?[\d,]+", texto),
              f"el mensaje de {m['nombre'].split()[0]} debe llevar sus {n} números, lo que paga y TODAS sus fechas {esperadas}", p,
              f"faltan fechas {faltan}; texto: {texto[:200]}")
    # capturas 0.34.1 de un san mensual normal (fechas con el día completo)
    try:
        volcar_png("r3-invitaciones", p)
        q3 = g.a_san(R, san["nombre"])
        volcar_png("r3-san", q3)
        g.opt(q3, r"^Cobros$", 3)
        q3.wait_for_timeout(1800)
        volcar_png("r3-cobros-1", q3)
        g.rodar(q3, 600)
        q3.wait_for_timeout(500)
        volcar_png("r3-cobros-2", q3)
        q3a = ir_a_armar(R, san["nombre"])
        volcar_png("r3-armar-1", q3a)
        g.rodar(q3a, 600)
        q3a.wait_for_timeout(500)
        volcar_png("r3-armar-2", q3a)
    except Exception as ex:
        print(f"DIAG R3 capturas 0.34.1 no salieron: {u.limpio(ex)[:100]}", flush=True)
    # el cuadre da cero en las 7 fechas: lo que se paga por fecha = lo que se cobra por fecha (cuenta del servidor, no de la pantalla)
    # (estado_cuotas solo trae a quien ya aceptó; aquí se hace la misma cuenta con TODAS las personas, desde miembros y cobros)
    cuota, cupo, nxf = int(san["cuota"]), int(san["cupo"]), int(san.get("numeros_por_fecha") or 1)
    bruto_unit = cupo * cuota / nxf
    num_de = {m["id"]: float(m["numeros"]) for m in ms}
    medidas, malas = [], {}
    for f in fechas:
        paga = cobra = 0.0
        coben = {c["miembro_id"]: c["numeros"] for c in cob if c["fecha_id"] == f["id"]}
        for mid_, nm in num_de.items():
            k = coben.get(mid_, 0)
            paga += max(cuota * nm - k * bruto_unit, 0)
            if k:
                cobra += max(k * bruto_unit - cuota * nm, 0)
        medidas.append((f["n"], round(paga), round(cobra)))
        if abs(paga - cobra) > 1:
            malas[f["n"]] = (round(paga), round(cobra))
    exige(len(medidas) == 7 and not malas, "el cuadre debe dar cero en las 7 fechas (paga = cobra)", p, base + f"; (fecha, paga, cobra): {medidas}")
