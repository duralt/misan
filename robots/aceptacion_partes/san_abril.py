"""R17 y R17b."""
import os
import re

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import ARCHIVO, Falla, leido, pant
from aceptacion_partes.asistente import (
    codigos_de, falta_bloque_para_empezar, ir_a_armar, miembros_de, pregunta_actual, responder, toco,
    toco_nuevo_san, veo,)
from aceptacion_partes.ayudas_de_pagos import armar_textos, texto_de_wa
from aceptacion_partes.excel import espera_resumen, exige_enlace_por_persona
from aceptacion_partes.ayudas_de_capturas import entrar_con_enlace, volcar_png


# ------------------------------------------------------------------ R17: Excel «San Abril» (descubrimiento)
def r17():
    _r17x("lista_abril_estructura.xlsx", "r17", "r17", con_telefono=False)


def r17b():
    _r17x("lista_abril_con_numero.xlsx", "r17b", "r17b", con_telefono=True)


def _corta_cap(d):
    """«Miércoles 28 abr 2027»: la fecha con el día de la semana en mayúscula inicial (cabeceras de Armar)."""
    t = u.corta(d)
    return t[0].upper() + t[1:]


def _razon_de_no_crear(p, fechas=None):
    """Lo que la app dice en pantalla cuando «Crear san» no tiene efecto (la razón junto al botón o el error del servidor)."""
    lineas = [u.limpio(x)[:220] for x in u.leidos(p)]
    razon = [x for x in lineas if re.match(r"\s*Fila \d+", x) or re.search(
        r"no es una fecha de este san|ya pas[óo]|Falta |Revisa |Corrige |Se perdi[óo]|Así nadie ahorra|[Ee]rror|No se pudo|no se pudo|ERROR", x)]
    texto = " | ".join(razon[:4]) or "(no se lee ninguna razón junto al botón)"
    return texto + (f" · Fechas de esta corrida: {', '.join(f.isoformat() for f in fechas)}" if fechas else "")


def _enmascara(*a):
    return [re.sub(r"\+?1?[ -]?\(?\d{3}\)?[ -]?\d{3}[ -]?\d{4}", "[celular]", str(x)) for x in a]


def _r17x(archivo, etq, letra, con_telefono=False, completo=True, nombre_org="Elena Marin", directo=False):
    """Crea el «San Abril» desde Excel por el camino normal y comprueba lo que la app debe lograr (0.34.0, fechas a la medida).
    Devuelve (R, p, sid, faltas)."""
    import builtins

    def print(*a, **k):   # ningún celular llega al registro (ni inventado)
        builtins.print(*_enmascara(*a), **k)
    R = g.cuenta(letra, nombre_org.split()[0], nombre_org.split()[1], creadas=g.CREADAS)
    # Fechas VIVAS: las plantillas de abril empiezan el 17 dic 2026 y el servidor rechaza una primera fecha que ya pasó; se mueven todas
    # las fechas los mismos días para que la primera sea HOY en RD (las separaciones se conservan).
    ruta = u.excel_abril(os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), archivo))
    FA = u.LISTA_ABRIL["fechas"]
    mes_ = lambda d: u.MESES3[d.month - 1]
    n_foto = [0]
    faltas = []
    textos_todos = []

    def foto17(p, slug):
        n_foto[0] += 1
        nombre = f"{etq}-{n_foto[0]:02d}-{slug}"
        try:
            volcar_png(nombre, p)
            print(f"DIAG {etq} captura {nombre}", flush=True)
        except Exception as ex:
            print(f"DIAG {etq} captura {nombre} NO salió: {u.limpio(ex)[:80]}", flush=True)

    def todo_el_texto(p, pasos=16):
        vistos, orden = set(), []
        for _ in range(pasos):
            for x in u.leidos(p):
                if x not in vistos:
                    vistos.add(x)
                    orden.append(x)
            g.rodar(p, 450)
            p.wait_for_timeout(450)
        g.rodar(p, -9000)
        p.wait_for_timeout(500)
        textos_todos.extend(orden)
        return orden

    def norm(t):
        return re.sub(r"\s+", " ", t)

    p = g.abrir(R)
    toco_nuevo_san(p)
    toco(p, r"Traerlo de Excel", "Traerlo de Excel", espera=12)
    veo(p, r"¿Ya tienes tu lista en Excel", "debe preguntar si ya tiene la lista", espera=12)
    toco(p, r"Sí, la subo ahora", "Sí, la subo ahora")
    veo(p, r"Traer desde Excel", "debe abrir «Traer desde Excel»")
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "Elegir mi archivo")
    fc.value.set_files(ruta)
    p.wait_for_timeout(5000)
    for _ in range(10):
        if hay(p, r"Revisa lo que leímos"):
            break
        p.wait_for_timeout(1500)
    else:
        raise Falla("tras subir el archivo no sale «Revisa lo que leímos»", leido(p), "")
    p.wait_for_timeout(1500)
    foto17(p, "revisa-lo-que-leimos")
    txt = todo_el_texto(p)
    rev = norm(" | ".join(txt))
    print(f"DIAG {etq} 1 «Revisa lo que leímos» (inicio): " + rev[:1800], flush=True)
    filas = [norm(x) for x in txt if re.search(r"números? · paga|número · paga|cobra el", x)]
    print(f"DIAG {etq} 1 filas ({len(filas)}): " + " ## ".join(x.replace(" · paga ", "/").replace(" cada fecha", "") for x in filas)[:3800], flush=True)
    if not re.search(r"\b27 personas · 100 números", rev): faltas.append("la revisión no dice «27 personas · 100 números»")
    if "y otra fecha que pone" in rev: faltas.append("la revisión todavía dice «y otra fecha que pone MiSan»")
    if not re.search(r"10 fechas", rev) or not re.search(r"calendario|parej|a la medida|mismas fechas", rev): faltas.append("la revisión no avisa de las 10 fechas que no siguen un calendario parejo")
    if not re.search(r"Ver todas", rev): faltas.append("la revisión no tiene «Ver todas»")
    if not any(re.search(rf"Elena Marin.*cobra el (\w+ )?{FA[2].day} {mes_(FA[2])} {FA[2].year}", x) for x in filas): faltas.append(f"Elena Marin debe decir «cobra el {FA[2].day} {mes_(FA[2])} {FA[2].year}»")
    if con_telefono and re.search(r"27 personas les falta el teléfono", rev): faltas.append("con la columna «Numero» sigue diciendo «A 27 personas les falta el teléfono»")
    if con_telefono:
        mt = re.search(r"A (\d+) personas? les falta el teléfono|(\d+) con teléfono|falta el teléfono", rev)
        print(f"DIAG {etq} 1 aviso de teléfonos: " + (mt.group(0) if mt else "(no hay aviso de teléfonos)"), flush=True)
    if not con_telefono and not re.search(r"les falta el teléfono", rev): print(f"DIAG {etq} 1 (sin columna de celular y no avisa de teléfonos)", flush=True)
    # ver todas las fechas
    if g.opt(p, r"Ver todas", 3):
        p.wait_for_timeout(1500)
        lista = norm(" | ".join(u.leidos(p)))
        print(f"DIAG {etq} 1 «Ver todas»: " + lista[:900], flush=True)
        foto17(p, "ver-todas-las-fechas")
        textos_todos.append(lista)
        g.opt(p, r"^Cerrar$|^Listo$|^Volver$", 2)
        p.wait_for_timeout(800)
    # valor del número (en el archivo sin valores guardados se pregunta)
    if hay(p, r"¿Cuánto vale cada número\?"):
        print(f"DIAG {etq} 1 la revisión pregunta «¿Cuánto vale cada número?» (anotado, no es falla)", flush=True)
        try:
            g.escribir_libre(p, r"Valor del número", "1000")
        except Exception as ex:
            print(f"DIAG {etq} 1 no se pudo escribir el valor: {u.limpio(ex)[:60]}", flush=True)
    espera_resumen(p, etq)   # el resumen empuja el contenido: nada se toca hasta verlo
    for _ in range(14):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(450)
    elegido = g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1500)
    fila_ok = False
    for _ in range(12):
        if hay(p, r"^Tu fila"):
            break
        g.rodar(p, -350)
        p.wait_for_timeout(300)
    if elegido and g.opt(p, r"^Tu fila", 4):
        p.wait_for_timeout(1500)
        fila_ok = g.opt(p, nombre_org, 4)
        p.wait_for_timeout(1200)
    print(f"DIAG {etq} 3 fila de {nombre_org} elegida: {fila_ok}", flush=True)
    if not fila_ok: faltas.append(f"no se pudo elegir la fila «{nombre_org}»")
    foto17(p, "fila-elegida")
    exige_enlace_por_persona(p, etq)
    toco(p, r"^Seguir$", "Seguir tras la revisión")
    p.wait_for_timeout(3000)
    intentos_crear = 0
    for vuelta in range(40):
        if hay(p, r"Manda a cada persona su enlace"):
            break
        t = pregunta_actual(p)
        if t is None:
            if g.opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 3):
                p.wait_for_timeout(5000)
                continue
            if vuelta in (4, 12):
                print(f"DIAG {etq} pantalla sin pregunta reconocida: " + pant(p, 500), flush=True)
            p.wait_for_timeout(1500)
            if vuelta > 20:
                break
            continue
        print(f"DIAG {etq} pregunta «{t}» — se lee: " + pant(p, 600), flush=True)
        if t.startswith("Así queda"):
            intentos_crear += 1
            if intentos_crear > 1:   # la lectura sigue vieja mientras se crea: solo se espera
                if intentos_crear > 16:   # ~40 s con el resumen todavía a la vista: «Crear san» no tuvo efecto, y la app dice por qué
                    print(f"DIAG {etq} 3 «Crear san» tocado y no avanza: " + pant(p, 600), flush=True)
                    raise Falla(f"{etq}: tras tocar «Crear san» el resumen «Así queda tu san» sigue ahí y no se creó el san. La app dice: " + _razon_de_no_crear(p, FA),
                                pant(p, 300), "«Crear san» sin efecto")
                p.wait_for_timeout(2500)
                continue
            foto17(p, "asi-queda-tu-san")
            resumen = norm(" | ".join(todo_el_texto(p, 8)))
            print(f"DIAG {etq} 3 «Así queda tu san»: " + resumen[:1500], flush=True)
            if not re.search(r"Se paga\s*\|?\s*En 10 fechas a la medida", resumen): faltas.append("«Así queda tu san» debe decir «Se paga: En 10 fechas a la medida»")
            if "Las fechas las trae tu lista." not in resumen: faltas.append("«Así queda tu san» debe decir «Las fechas las trae tu lista.»")
            if re.search(r"Fila \d+ ·", resumen): faltas.append("«Así queda tu san» todavía avisa de una fecha que no es del san")
            if g.opt(p, r"^Se paga", 3):
                p.wait_for_timeout(1500)
                lf = norm(" | ".join(u.leidos(p)))
                print(f"DIAG {etq} 3 al tocar «Se paga»: " + lf[:800], flush=True)
                foto17(p, "se-paga-lista-de-fechas")
                textos_todos.append(lf)
                if not re.search(rf"(?<!\d){FA[0].day} {mes_(FA[0])}", lf) or not re.search(rf"(?<!\d){FA[9].day} {mes_(FA[9])}", lf): faltas.append(f"al tocar «Se paga» la lista de fechas debe traer {FA[0].day} {mes_(FA[0])} … {FA[9].day} {mes_(FA[9])}")
                g.opt(p, r"^Cerrar$|^Guardar y volver$|^Volver$|^Listo$", 2)
                p.wait_for_timeout(1000)
            try:
                tocar(p, r"^Crear san$", espera=8)
            except AssertionError:
                if not hay(p, r"Manda a cada persona su enlace"):
                    raise
            p.wait_for_timeout(6000)
            continue
        if t.startswith("¿De cuánto es"):
            g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿Cuántas personas") or t.startswith("¿Cuántos números tiene"):
            g.escribir_libre(p, r"^Personas|^Números", "100")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿Cuántas fechas"):
            faltas.append("sigue preguntando «¿Cuántas fechas dura el san?» (con la lista debe deducirlo)")
            tocar(p, r"^Seguir$", espera=8)
        elif t.startswith("¿A quién se le paga") and directo:
            tocar(p, r"^Directo a quien cobra", espera=8)
        else:
            responder(p, t, "San Abril", True, a_mano=True)
        p.wait_for_timeout(1800)
    p.wait_for_timeout(2500)
    fin = pant(p, 900)
    foto17(p, "invitaciones")
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    if not sanes:
        print(f"DIAG {etq} 5 NO se creó ningún san. Pantalla: " + fin, flush=True)
        raise Falla("la app no creó el san", fin[:300], "0 sanes en la base")
    san = sanes[0]
    sid = san["id"]
    ms = miembros_de(sid)
    fechas = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fecha_id,fechas!inner(fecha,san_id)&fechas.san_id=eq.{sid}") or []
    suma = {}
    for c in cob:
        suma[c["fecha_id"]] = suma.get(c["fecha_id"], 0) + float(c["numeros"])
    cods = codigos_de(sid)
    lista_f = [str(x["fecha"])[:10] for x in fechas]
    por_fecha = [f"{str(x['fecha'])[5:10]}={suma.get(x['id'], 0):g}" for x in fechas]
    print(f"DIAG {etq} 5 BASE: orden={san.get('orden')} modalidad={san.get('modalidad')} cuota={san.get('cuota')} cupo={san.get('cupo')} numeros_por_fecha={san.get('numeros_por_fecha')} "
          f"frecuencia={san.get('frecuencia')} tope={san.get('tope_por_persona')} estado={san.get('estado')}; fechas {lista_f}; miembros {len(ms)}; cobros {len(cob)}; por fecha {por_fecha}; códigos {len(cods)}", flush=True)
    print(f"DIAG {etq} 5 columnas del san sobre cobro: " + ", ".join(f"{k}={v}" for k, v in san.items() if re.search(r"cobro|directo|recibe|entrega", k)), flush=True)
    if san.get("orden") != "a_mano": faltas.append(f"orden {san.get('orden')} (esperado a_mano)")
    if san.get("frecuencia") != "a_medida": faltas.append(f"frecuencia {san.get('frecuencia')} (esperado a_medida)")
    if int(san.get("cuota") or 0) != 1000: faltas.append(f"cuota {san.get('cuota')} (esperado 1000)")
    if int(san.get("cupo") or 0) != 100: faltas.append(f"cupo {san.get('cupo')} (esperado 100)")
    if int(san.get("numeros_por_fecha") or 0) != 10: faltas.append(f"numeros_por_fecha {san.get('numeros_por_fecha')} (esperado 10)")
    if lista_f != [f.isoformat() for f in FA]: faltas.append(f"fechas {lista_f} (esperado {[f.isoformat() for f in FA]})")
    if len(ms) != 27: faltas.append(f"{len(ms)} miembros (esperado 27)")
    if len(cob) != 27: faltas.append(f"{len(cob)} cobros (esperado 27)")
    if len(suma) != 10 or any(abs(v - 10) > 1e-9 for v in suma.values()): faltas.append(f"números por fecha {por_fecha} (esperado 10 en cada una)")
    if len(cods) != 26: faltas.append(f"{len(cods)} enlaces de invitación (esperado 26)")
    if not completo:
        return R, p, sid, faltas, san
    # «Invitaciones»: 26 filas
    inv = todo_el_texto(p, 20)
    invn = norm(" | ".join(inv))
    n_filas = len(re.findall(r"\d+ números? · RD\$[\d,]+ por fecha \(10 fechas\)", invn))
    print(f"DIAG {etq} 5 «Invitaciones»: {n_filas} filas con «N números · RD$X por fecha (10 fechas)»", flush=True)
    if n_filas != 26: faltas.append(f"«Invitaciones» tiene {n_filas} filas con «N números · RD$X por fecha (10 fechas)» (esperado 26)")
    if not re.search(r"Ignacio Bravo 5 números · RD\$5,000 por fecha \(10 fechas\)", invn): faltas.append("la fila de Ignacio Bravo debe decir «5 números · RD$5,000 por fecha (10 fechas)»")
    # 0.34.1: buscador, cuenta y estados de «Invitaciones»
    top = norm(" | ".join(u.leidos(p)))
    if not re.search(r"Enviadas 0 de 26 · aceptaron 0", invn): faltas.append("«Invitaciones» debe decir «Enviadas 0 de 26 · aceptaron 0»")
    if len(re.findall(r"Por enviar", invn)) < 26: faltas.append(f"«Invitaciones»: 26 filas deben decir «Por enviar» (salen {len(re.findall('Por enviar', invn))})")
    if not re.search(r"Enviar a los 26 que faltan, uno por uno", invn): faltas.append("el botón de arriba debe decir «Enviar a los 26 que faltan, uno por uno»")
    print(f"DIAG {etq} 5 «Invitaciones» arriba: " + top[:500], flush=True)
    foto17(p, "invitaciones-arriba")
    textos_todos.append(invn)
    # mensaje de WhatsApp (o copiar) de Ignacio, que es la 6.ª invitada
    g.capturado(p)
    boton = r"^Enviar invitación" if con_telefono else r"^Copiar su mensaje"
    try:
        g.escribir_libre(p, r"Buscar por nombre", "ignacio")
        p.wait_for_timeout(1500)
        print(f"DIAG {etq} 5 buscador «ignacio»: " + norm(" | ".join(u.leidos(p)))[:300], flush=True)
        tocar(p, boton, espera=6, indice=0)
        p.wait_for_timeout(1500)
        its = g.capturado(p)
        _, texto = texto_de_wa(its)
        texto = texto or next((x["v"] for x in its if x["k"] == "copy"), "")
    except AssertionError:
        texto = ""
    texto = norm(texto)
    print(f"DIAG {etq} 5 mensaje de la 6.ª fila: " + texto[:600], flush=True)
    textos_todos.append(texto)
    if not re.search(rf"pagas RD\$5,000 en cada una de las 10 fechas \(la primera, el {FA[0].day} de {u.MESES_ES[FA[0].month - 1]}\)", texto): faltas.append(f"el mensaje de Ignacio debe decir «…pagas RD$5,000 en cada una de las 10 fechas (la primera, el {FA[0].day} de {u.MESES_ES[FA[0].month - 1]})»")
    if not re.search(r"Cobras RD\$50,000 el " + re.escape(u.larga_sin_anio(FA[1])), texto): faltas.append(f"el mensaje de Ignacio debe decir «Cobras RD$50,000 el {u.larga_sin_anio(FA[1])}»")
    # tras enviar: la fila pasa a «Enviada · falta que acepte», la cuenta sube y la base lo guarda
    p.wait_for_timeout(1500)
    inv2 = norm(" | ".join(todo_el_texto(p, 20)))
    st_ign = re.search(r"Ignacio Bravo.*?(Por enviar|Enviada · falta que acepte|Aceptó|Sin aceptar)", inv2)
    print(f"DIAG {etq} 5 tras enviar a Ignacio: fila «{st_ign.group(1) if st_ign else '?'}»; cuenta: " + (re.search(r"Enviadas \d+ de \d+[^|]{0,20}", inv2).group(0) if re.search(r"Enviadas \d+ de \d+", inv2) else "(no se lee)"), flush=True)
    if not st_ign or st_ign.group(1) != "Enviada · falta que acepte": faltas.append(f"tras «Enviar invitación» la fila de Ignacio debe decir «Enviada · falta que acepte» (dice «{st_ign.group(1) if st_ign else '?'}»)")
    if not re.search(r"Enviadas 1 de 26", inv2): faltas.append("tras enviar una, la cuenta debe decir «Enviadas 1 de 26»")
    mi0 = next((m for m in ms if m["nombre"].startswith("Ignacio")), None)
    ev = (g.sdb(f"miembros_invitacion?miembro_id=eq.{mi0['id']}&select=enviada_en") or [{}])[0].get("enviada_en") if mi0 else None
    print(f"DIAG {etq} 5 miembros_invitacion.enviada_en de Ignacio: {'con fecha' if ev else ev}", flush=True)
    if not ev: faltas.append("miembros_invitacion.enviada_en de Ignacio debe dejar de ser nulo tras «Enviar invitación»")
    foto17(p, "invitaciones-con-una-enviada")
    # filas con celular / sin celular
    n_env = sum(1 for x in inv if re.match(r"Enviar invitación", x))
    n_cop = sum(1 for x in inv if re.match(r"Copiar su mensaje", x))
    print(f"DIAG {etq} 5 botones distintos a la vista: «Enviar invitación»={n_env}, «Copiar su mensaje»={n_cop} (cuentan solo los textos distintos)", flush=True)
    # cabecera del san
    q = g.a_san(R, "San Abril")
    cab = norm(" | ".join(u.leidos(q)))
    print(f"DIAG {etq} 5 pantalla del san: " + cab[:700], flush=True)
    foto17(q, "pantalla-del-san")
    textos_todos.append(cab)
    if not re.search(r"RD\$1,000 el número · (?:[^|·]+ · )?10 fechas", cab): faltas.append("la cabecera del san debe decir «RD$1,000 el número · 10 fechas» (0.41.0 ya no dice «a la medida»)")
    faltas.extend(falta_bloque_para_empezar(cab, sid))   # «Para empezar faltan N» y «Aceptaron X de Y», con las cifras de la base
    for _ in range(14):
        g.rodar(q, 450)
        q.wait_for_timeout(300)
        textos_todos.append(norm(" | ".join(u.leidos(q))))
    g.rodar(q, -9000)
    if not (re.search(r"Luis R\. M\.", " | ".join(textos_todos)) and re.search(r"Luis R\. C\.", " | ".join(textos_todos))): faltas.append("en el san, los dos «Luis R.» deben verse como «Luis R. M.» y «Luis R. C.»")
    # Cobros: cabeceras de fecha (capturas)
    if g.opt(q, r"^Cobros$", 3):
        q.wait_for_timeout(1500)
        for k in range(3):
            foto17(q, f"cobros-{k + 1}")
            textos_todos.append(norm(" | ".join(u.leidos(q))))
            g.rodar(q, 600)
            q.wait_for_timeout(400)
    # Armar: las 10 cabeceras
    qa = ir_a_armar(R, "San Abril")
    ta = ""
    for k in range(5):
        foto17(qa, f"armar-{k + 1}")
        ta += " | " + " | ".join(u.leidos(qa))
        g.rodar(qa, 600)
        qa.wait_for_timeout(400)
    ta = norm(ta)
    textos_todos.append(ta)
    print(f"DIAG {etq} 5 Armar (cabeceras): " + " ## ".join(re.findall(r"(?:Lunes|Martes|Miércoles|Jueves|Viernes|Sábado|Domingo|lunes|martes|miércoles|jueves|viernes|sábado|domingo) \d{1,2} \w{3} \d{4}", ta))[:700], flush=True)
    if not (re.search(r"Luis R\. M\.", ta) and re.search(r"Luis R\. C\.", ta)): faltas.append("en Armar, los dos «Luis R.» deben verse distintos («Luis R. M.» y «Luis R. C.»)")
    if not re.search(re.escape(_corta_cap(FA[9])), ta) and not re.search(re.escape(u.corta(FA[9])), ta): faltas.append(f"Armar debe tener la cabecera «{_corta_cap(FA[9])}»")
    # Invitaciones: tras volver a entrar sigue «Enviada»; el buscador con «luis»
    q2 = g.a_san(R, "San Abril")
    if g.opt(q2, r"^Ver quiénes faltan$|^Invitaciones", 5):
        q2.wait_for_timeout(2500)
        inv3 = norm(" | ".join(todo_el_texto(q2, 20)))
        st3 = re.search(r"Ignacio Bravo.*?(Por enviar|Enviada · falta que acepte|Aceptó|Sin aceptar)", inv3)
        print(f"DIAG {etq} 5 al volver a entrar: Ignacio «{st3.group(1) if st3 else '?'}»", flush=True)
        if not st3 or st3.group(1) != "Enviada · falta que acepte": faltas.append("al recargar, la fila de Ignacio debe seguir «Enviada · falta que acepte»")
        try:
            g.escribir_libre(q2, r"Buscar por nombre", "luis")
            q2.wait_for_timeout(1500)
            bus = norm(" | ".join(u.leidos(q2)))
            print(f"DIAG {etq} 5 buscador «luis»: " + bus[:500], flush=True)
            foto17(q2, "buscador-luis")
            textos_todos.append(bus)
            if not (re.search(r"Luis R\. M", bus) and re.search(r"Luis R\. C", bus)) or re.search(r"Marta|Ignacio|Pablo|Diego", bus): faltas.append("el buscador con «luis» debe dejar solo a los dos Luis (dice: " + bus[:200] + ")")
        except Exception as ex:
            faltas.append(f"no se pudo usar el buscador: {u.limpio(ex)[:80]}")
    else:
        faltas.append("no se pudo volver a «Invitaciones»")
    # la invitación de Ignacio (5 números, cobra la fecha 2)
    Ig = g.cuenta(letra + "i", "Ignacio", "Bravo", creadas=g.CREADAS)
    mi = next((m for m in ms if m["nombre"].startswith("Ignacio")), None)
    if mi and mi["id"] in cods:
        pi = entrar_con_enlace(Ig, cods[mi["id"]])
        t_i = norm(armar_textos(pi))
        print(f"DIAG {etq} 5 invitación de Ignacio: " + t_i[:800], flush=True)
        textos_todos.append(t_i)
        foto17(pi, "invitacion-5-numeros")
        if not re.search(r"Pagas RD\$5,000 en 9 de las 10 fechas \(5 números × RD\$1,000\): RD\$45,000 en total\.", t_i): faltas.append("la invitación de Ignacio debe decir «Pagas RD$5,000 en 9 de las 10 fechas (5 números × RD$1,000): RD$45,000 en total.»")
        if not re.search(r"Cobras RD\$50,000 el " + re.escape(u.corta(FA[1])) + r"\. Ese día no pagas: te llegan RD\$45,000\.", t_i): faltas.append(f"la invitación de Ignacio debe decir «Cobras RD$50,000 el {u.corta(FA[1])}. Ese día no pagas: te llegan RD$45,000.»")
        if not re.search(r"Tu primera cuota: " + re.escape(u.corta(FA[0])) + r"\.", t_i): faltas.append(f"la invitación de Ignacio debe decir «Tu primera cuota: {u.corta(FA[0])}.»")
        if "Ver las 10 fechas" not in t_i: faltas.append("la invitación de Ignacio debe tener «Ver las 10 fechas»")
        if g.opt(pi, r"Ver las 10 fechas", 4):
            pi.wait_for_timeout(1500)
            vl = norm(" | ".join(u.leidos(pi)))
            print(f"DIAG {etq} 5 «Ver las 10 fechas»: " + vl[:600], flush=True)
            foto17(pi, "ver-las-10-fechas")
            textos_todos.append(vl)
            if not re.search(r"2\. " + re.escape(u.corta(FA[1])) + r" · tú cobras RD\$50,000", vl): faltas.append(f"«Ver las 10 fechas»: la fila de Ignacio debe decir «2. {u.corta(FA[1])} · tú cobras RD$50,000» (dice: " + vl[:260] + ")")
            if not re.search(r"Las fechas las puso Elena M\.", vl): faltas.append("«Ver las 10 fechas» del invitado debe decir «Las fechas las puso Elena M.»")
            if "usa el lápiz" in vl: faltas.append("«Ver las 10 fechas» del invitado no debe decir lo del lápiz")
    # nada crudo en ningún texto
    junto = norm(" | ".join(textos_todos))
    abre = re.findall(r"(?<![\wáéíóú])(?:lun|mar|mié|jue|vie|sáb|dom)\.? \d{1,2} (?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b", junto, re.I)
    print(f"DIAG {etq} 5 fechas con el día abreviado en todo lo leído: {len(abre)} {abre[:4]}; con el día completo: {len(re.findall(r'(?:lunes|martes|miércoles|jueves|viernes|sábado|domingo) \d{1,2} \w{3} \d{4}', junto, re.I))}", flush=True)
    if abre: faltas.append(f"fechas con el día abreviado en pantalla: {abre[:4]}")
    for crudo in (r"\bmensual\b", r"a_medida", r"\bnull\b"):
        m = re.search(crudo, junto, re.I)
        if m:
            faltas.append(f"se lee «{m.group(0)}» en pantalla: …{junto[max(0, m.start() - 50):m.end() + 40]}…")
    if faltas:
        raise Falla("; ".join(faltas)[:1100], fin[:200], "")
    return R, p, sid, faltas, san
