"""R25: migrar un san que ya iba andando (Excel)."""
import os
import re
from datetime import date

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido
from aceptacion_partes.asistente import miembros_de, pregunta_actual, responder, toco, toco_nuevo_san, veo
from aceptacion_partes.excel import espera_resumen
from aceptacion_partes.ayudas_de_capturas import volcar_png
from aceptacion_partes.san_abril import _razon_de_no_crear


# ------------------------------------------------------------------ R25: «Pasar un san que ya empezó» (0.40.0; antes «Migrar un san»)
def _r25_texto(p):
    return re.sub(r"\s+", " ", " | ".join(u.leidos(p)))


def _r25_todo_el_texto(p, pasos=14):
    """Baja la pantalla entera y junta todo lo que se lee (la lista puede pasar del borde)."""
    vistos, orden = set(), []
    for _ in range(pasos):
        for x in u.leidos(p):
            if x not in vistos:
                vistos.add(x)
                orden.append(x)
        g.rodar(p, 450)
        p.wait_for_timeout(400)
    g.rodar(p, -9000)
    p.wait_for_timeout(400)
    return re.sub(r"\s+", " ", " | ".join(orden))


def _r25_san(R):
    s = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    return s[0] if s else None


def r25():
    """Un san que ya va por la mitad se pasa a MiSan: por Excel (fechas vivas, las 3 primeras ya pasaron) y con comisión, todas «Las llevo yo»,
    «Pasar a MiSan» → «¿Hasta dónde va tu san?» (la fecha 3) → «¿Alguien quedó debiendo?» (una persona, 1 cuota) → «¿Pasamos tu san así?» →
    «Sí, pasar mi san» → «Listo: tu san ya está en MiSan» → «Ver el san» (0.41.0).
    Comprueba en pantalla («Ya cobró», «Van 3 de 6», «Debe 1 cuota», la hoja de confirmación, la pantalla final, la tira de fechas, «Atrasadas» con
    «De antes de MiSan», «Pagado antes de MiSan») y en la base (entregas, pagos de antes, el atraso, la comisión, la fecha 4 normal). Todo con nombres inventados; la cuenta y el san se borran al final como en los demás recorridos."""
    R = g.cuenta("r25", "Ana", "Migrada", creadas=g.CREADAS)
    nombre_san = "San Migrado R25"
    ruta = u.excel_migrar(os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "lista_abril_estructura.xlsx"))
    FE = u.LISTA_MIGRAR["fechas"]
    hoy = u.hoy_rd()
    exige(len({d.day for d in FE}) > 2, "R25 preparación: las 6 fechas no deben parecer un calendario quincenal", None, str([d.isoformat() for d in FE]))

    # ---- paso 1: Inicio sin sanes (tres filas) → «Empezar un san nuevo» → «¿Qué quieres hacer?» con «Pasar un san que ya empezó»
    p = g.abrir(R)
    inicio = _r25_texto(p)
    for fila in ("Empezar un san nuevo", "Pasar un san que ya empezó", "Unirme con un código"):
        exige(fila in inicio, f"R25 paso 1: Inicio, sin sanes, debe ofrecer la fila «{fila}»", p)
    exige(not hay(p, r"^Nuevo san$"), "R25 paso 1: Inicio, sin sanes, ya no debe tener el botón «Nuevo san» (hay tres filas)", p)
    exige(not re.search(r"Nada por ahora|Todavía no estás en ningún san", inicio), "R25 paso 1: Inicio, sin sanes, ya no debe decir «Nada por ahora» ni «Todavía no estás en ningún san»", p)
    toco_nuevo_san(p)
    junto = _r25_texto(p)
    exige("Pasar un san que ya empezó" in junto, "R25 paso 1: «¿Qué quieres hacer?» debe tener la opción «Pasar un san que ya empezó»", p)
    if hoy < date(2027, 2, 1):   # la etiqueta «NUEVO» solo sale hasta el 1 feb 2027
        exige("NUEVO" in junto, "R25 paso 1: «Pasar un san que ya empezó» debe llevar la etiqueta «NUEVO» (hasta el 1 feb 2027)", p)
    else:
        exige("NUEVO" not in junto, "R25 paso 1: desde el 1 feb 2027 «Pasar un san que ya empezó» ya no lleva la etiqueta «NUEVO»", p)
    exige("Libreta, Excel o WhatsApp" in junto, "R25 paso 1: «Pasar un san que ya empezó» debe decir «Libreta, Excel o WhatsApp»", p)
    exige("Migrar" not in junto, "R25 paso 1: ninguna opción debe decir «Migrar» (ahora es «Pasar»)", p)
    toco(p, r"Pasar un san que ya empezó", "R25 paso 1: tocar «Pasar un san que ya empezó»", espera=10)

    # ---- paso 2: «¿Dónde lo llevas hoy?» → «En Excel»
    veo(p, r"¿Dónde lo llevas hoy\?", "R25 paso 2: debe salir «¿Dónde lo llevas hoy?»", espera=12)
    junto = _r25_texto(p)
    exige("En Excel" in junto and "Subes o pegas tu lista" in junto, "R25 paso 2: debe estar «En Excel» con «Subes o pegas tu lista»", p)
    exige("En libreta o WhatsApp" in junto and "Te pregunto paso a paso" in junto, "R25 paso 2: debe estar «En libreta o WhatsApp» con «Te pregunto paso a paso»", p)
    exige("Tu san sigue por donde va." in junto, "R25 paso 2: «¿Dónde lo llevas hoy?» debe decir «Tu san sigue por donde va.» (0.41.1)", p)
    toco(p, r"^En Excel", "R25 paso 2: tocar «En Excel»", espera=8)

    # ---- paso 3: subir la lista (la pantalla de subir puede salir directo o tras «¿Ya tienes tu lista en Excel?»)
    for _ in range(10):
        if hay(p, r"Elegir (mi )?archivo") or hay(p, r"Sí, la subo ahora"):
            break
        p.wait_for_timeout(1000)
    if hay(p, r"Sí, la subo ahora"):
        toco(p, r"Sí, la subo ahora", "R25 paso 3: «Sí, la subo ahora»")
    veo(p, r"Pasar tu san a MiSan", "R25 paso 3: al pasar un san que ya empezó, el importador debe titularse «Pasar tu san a MiSan» (no «Traer desde Excel»)", espera=12)
    # 0.41.1: sin lista cargada el título y «Después te pregunto lo que falte.» son dos textos aparte (antes era una sola frase)
    subir = _r25_texto(p)
    exige("Sube la lista de tu san que ya empezó." in subir and "Después te pregunto lo que falte." in subir,
          "R25 paso 3: debe decir «Sube la lista de tu san que ya empezó.» y «Después te pregunto lo que falte.»", p)
    exige("Una fila por persona, con estas columnas" in subir,
          "R25 paso 3: antes de cargar la lista debe verse «Una fila por persona, con estas columnas» (0.41.1)", p)
    exige("No le mandamos ningún mensaje a nadie por lo de antes." in subir,
          "R25 paso 3: antes de cargar la lista debe decir «No le mandamos ningún mensaje a nadie por lo de antes.» (0.41.1)", p)
    exige(not hay(p, r"Traer desde Excel"), "R25 paso 3: no debe decir «Traer desde Excel»", p)
    with p.expect_file_chooser(timeout=15000) as fc:
        toco(p, r"^Elegir (mi )?archivo$", "R25 paso 3: tocar «Elegir mi archivo»")
    fc.value.set_files(ruta)
    p.wait_for_timeout(4000)
    veo(p, r"Revisa lo que leímos", "R25 paso 3: tras subir la lista debe salir «Revisa lo que leímos»", espera=25)
    p.wait_for_timeout(1500)
    if hay(p, r"¿Cuánto vale cada número\?"):   # la lista no trae montos: se pregunta
        g.escribir_libre(p, r"Valor del número", "1000")
    espera_resumen(p, "R25")
    for _ in range(8):
        if hay(p, r"¿Tú estás en la lista\?"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    rev = _r25_todo_el_texto(p, 8)
    print("DIAG R25 3 «Revisa lo que leímos»: " + rev[:900], flush=True)
    exige(re.search(r"6 personas · 6 números", rev) is not None, "R25 paso 3: la revisión debe decir «6 personas · 6 números»", p, rev[:200])
    g.opt(p, r"^Sí, soy esta fila", 6)
    p.wait_for_timeout(1200)
    # «¿Cómo van a entrar?»: todas «Las llevo yo» (sin la app: quien organiza anota por ellas)
    if not g.opt(p, r"^Las llevo yo", 8):
        raise Falla("R25 paso 3: en «¿Cómo van a entrar?» debe estar la opción «Las llevo yo»", leido(p), "")
    p.wait_for_timeout(800)
    try:
        marcada = p.get_by_role("radio", name=re.compile(r"^Las llevo yo")).first.is_checked()
    except Exception:
        marcada = True
        print("DIAG R25 3 no se pudo comprobar el radio «Las llevo yo» (la pantalla no lo expone)", flush=True)
    exige(marcada, "R25 paso 3: «Las llevo yo» debe quedar marcada antes de «Seguir»", p)
    toco(p, r"^Seguir$", "R25 paso 3: tocar «Seguir» tras la revisión")
    p.wait_for_timeout(3000)
    if hay(p, r"Revisa lo que leímos"):
        raise Falla("R25 paso 3: tras «Seguir» la revisión sigue ahí (¿rechaza las fechas pasadas?). La app dice: " + _razon_de_no_crear(p, FE), leido(p), "el importador no dejó seguir")

    # ---- paso 4: las preguntas que faltan (nombre, a quién se paga, comisión) y «Crear san»
    creado = False
    for vuelta in range(40):
        if _r25_san(R):
            break
        t = pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            continue
        print(f"DIAG R25 4 pregunta «{t}»", flush=True)
        if t.startswith("Así queda"):
            if creado:   # «Crear san» ya se tocó: se espera a que el servidor lo cree
                if vuelta > 30:
                    raise Falla("R25 paso 4: tras «Crear san» el resumen sigue ahí y no se creó el san. La app dice: " + _razon_de_no_crear(p, FE), leido(p), "«Crear san» sin efecto")
                p.wait_for_timeout(2500)
                continue
            resumen = _r25_todo_el_texto(p, 8)
            print("DIAG R25 4 «Así queda tu san»: " + resumen[:1200], flush=True)
            exige(re.search(r"Comisi[óo]n", resumen) is not None, "R25 paso 4: «Así queda tu san» debe mostrar la comisión", p, resumen[:200])
            toco(p, r"^Crear san$", "R25 paso 4: tocar «Crear san»", espera=8)
            creado = True
            p.wait_for_timeout(5000)
            continue
        if t.startswith("¿Cómo se llama"):
            g.escribir_libre(p, r"Nombre del san", nombre_san)
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras el nombre", espera=8)
        elif t.startswith("¿De cuánto es"):
            g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras la cuota", espera=8)
        elif t.startswith("¿A quién se le paga"):
            toco(p, r"^A mí, y yo entrego", "R25 paso 4: «A mí, y yo entrego»", espera=8)
        elif t.startswith("¿Cobras comisión"):
            # \b no sirve tras «í» en el navegador (en JavaScript «í» no es letra de palabra)
            toco(p, r"^Sí(\s|$)", "R25 paso 4: «Sí» a la comisión", espera=8)
            p.wait_for_timeout(1000)
            veo(p, r"Porcentaje de cada entrega", "R25 paso 4: al decir «Sí» debe salir «Porcentaje de cada entrega»", espera=8)
            toco(p, r"^Seguir$", "R25 paso 4: «Seguir» tras la comisión", espera=8)
        elif t.startswith("¿Cuándo se rifa"):
            raise Falla("R25 paso 4: un san que se pasa no debe preguntar «¿Cuándo se rifa?»", leido(p), "")
        elif t.startswith("¿Cómo se decide"):
            raise Falla("R25 paso 4: un san que se pasa no debe preguntar «¿Cómo se decide quién cobra primero?» (queda a mano)", leido(p), "")
        else:
            responder(p, t, nombre_san, True, a_mano=True)
        p.wait_for_timeout(1500)
    san = _r25_san(R)
    exige(san is not None, "R25 paso 4: la app no creó el san", p, "0 sanes de la cuenta")
    sid = san["id"]
    fechas_b = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n") or [], key=lambda x: x["n"])
    ms = miembros_de(sid)
    base0 = (f"estado={san.get('estado')} migracion={san.get('migracion')} orden={san.get('orden')} frecuencia={san.get('frecuencia')} "
             f"ganancia_pct={san.get('ganancia_pct')} fechas={[str(x['fecha'])[:10] for x in fechas_b]} miembros={len(ms)}")
    print("DIAG R25 4 BASE tras crear: " + base0, flush=True)
    exige(san.get("migracion") == "pendiente", "R25 paso 4: el san creado por «Pasar un san que ya empezó» debe quedar «por pasar» (migracion = pendiente)", p, base0)
    exige(san.get("estado") == "formando", "R25 paso 4: el san debe quedar «formando» hasta pasarlo", p, base0)
    exige(san.get("orden") == "a_mano", "R25 paso 4: el orden debe quedar «a mano»", p, base0)
    exige(int(san.get("ganancia_pct") or 0) > 0, "R25 paso 4: la comisión debe quedar guardada", p, base0)
    exige([str(x["fecha"])[:10] for x in fechas_b] == [d.isoformat() for d in FE],
          "R25 paso 4: las 6 fechas del san deben ser las de la lista (3 ya pasadas)", p, base0 + f" · esperadas {[d.isoformat() for d in FE]}")
    exige(len(ms) == 6, "R25 paso 4: el san debe tener 6 personas", p, base0)
    exige(sum(1 for d in FE if d <= hoy) == 3, "R25 preparación: deben haber pasado exactamente 3 fechas", None, str([d.isoformat() for d in FE]))

    # ---- paso 5: todas «La llevo yo» (la lista ya las dejó así; si alguien quedó con invitación, se pasa a «La llevo yo» una por una)
    def sin_app_faltan():
        return [m for m in (g.sdb(f"miembros?san_id=eq.{sid}&select=id,nombre,rol,estado,sin_app") or [])
                if m.get("rol") != "organizadora" and not m.get("sin_app")]
    faltan = sin_app_faltan()
    print(f"DIAG R25 5 personas que aún no son «La llevo yo»: {len(faltan)}", flush=True)
    if faltan:
        q = g.a_san(R, nombre_san)
        toco(q, r"^Miembros$", "R25 paso 5: pestaña «Miembros»", espera=8)
        q.wait_for_timeout(1500)
        for _ in range(10):
            if not hay(q, r"^La llevo yo$"):
                g.rodar(q, 450)
                q.wait_for_timeout(400)
                if not hay(q, r"^La llevo yo$"):
                    break
            tocar(q, r"^La llevo yo$", espera=5)
            q.wait_for_timeout(2500)
            if not sin_app_faltan():
                break
    exige(not sin_app_faltan(), "R25 paso 5: las 5 personas deben quedar con «La llevo yo»", p,
          "faltan: " + ", ".join(m["nombre"].split()[0] for m in sin_app_faltan()))

    # ---- paso 6: «Pasar a MiSan» (antes «Empezar el san») abre «¿Hasta dónde va tu san?»
    q = g.a_san(R, nombre_san)
    pantalla_san = _r25_texto(q)
    exige(not hay(q, r"^Empezar el san"), "R25 paso 6: un san por pasar ya no debe decir «Empezar el san» (dice «Pasar a MiSan»)", q)
    print("DIAG R25 6 bloque «Falta un paso para pasar tu san»: " + ("sale" if "Falta un paso para pasar tu san" in pantalla_san else "NO sale"), flush=True)
    toco(q, r"^Pasar a MiSan", "R25 paso 6: tocar «Pasar a MiSan» en la pantalla del san", espera=12)
    veo(q, r"¿Hasta dónde va tu san\?", "R25 paso 6: «Pasar a MiSan» de un san por pasar debe abrir «¿Hasta dónde va tu san?» (y no el aviso de empezar normal)", espera=15)
    q.wait_for_timeout(1500)
    junto = _r25_texto(q)
    exige("Pasar tu san a MiSan" in junto, "R25 paso 6: los pasos deben titularse «Pasar tu san a MiSan»", q)
    exige("Toca la última entrega que ya se hizo." in junto, "R25 paso 6: debe decir «Toca la última entrega que ya se hizo.»", q)
    exige(not re.search(r"Ya cobró", junto), "R25 paso 6: antes de elegir, ninguna fecha debe decir «Ya cobró»", q)
    # 0.41.0: sin fecha elegida, las filas dicen «Cobra» (no «Le toca») y «Seguir» avisa por qué está apagado
    exige(not re.search(r"Le toca", junto), "R25 paso 6: antes de elegir, ninguna fecha debe decir «Le toca» (dice «Cobra»)", q)
    exige(any(re.search(r"(?<![A-Za-zÁ-ú])Cobra(?![A-Za-zÁ-ú])", x) for x in u.leidos(q)), "R25 paso 6: antes de elegir, las fechas deben decir «Cobra»", q)
    exige("Elige una fecha para seguir." in junto, "R25 paso 6: sin fecha elegida debe decir «Elige una fecha para seguir.»", q)
    for nom in ("Berta", "Carlos", "Dora", "Esteban"):
        exige(nom in junto, f"R25 paso 6: la lista de fechas debe enseñar quién cobra en cada una (falta {nom})", q)
    # elegir la fecha 3 (cobra Dora)
    toco(q, r"Dora", "R25 paso 6: tocar la fecha 3 (la de Dora)", espera=8)
    q.wait_for_timeout(1500)
    nodos = u.leidos(q)
    ya = [x for x in nodos if re.search(r"Ya cobró", x)]
    print("DIAG R25 6 tras elegir la fecha 3: " + _r25_texto(q)[:900], flush=True)
    exige(len(ya) == 3, "R25 paso 6: al elegir la fecha 3 deben decir «Ya cobró» exactamente las fechas 1, 2 y 3", q, f"{len(ya)} filas con «Ya cobró»")
    fila_con_nombre = [x for x in nodos if re.search(r"Berta|Carlos|Dora", x)]
    if any(re.search(r"Ya cobró|Le toca", x) for x in fila_con_nombre):   # la fila se lee entera: cada una de las 3 debe decir «Ya cobró»
        for nom in ("Berta", "Carlos", "Dora"):
            exige(any(nom in x and "Ya cobró" in x for x in nodos), f"R25 paso 6: la fecha de {nom} debe decir «Ya cobró»", q)
        exige(any("Esteban" in x and "Le toca · aquí empieza MiSan" in x for x in nodos), "R25 paso 6: la fecha 4 (Esteban) debe decir «Le toca · aquí empieza MiSan»", q)
    exige(any("Le toca · aquí empieza MiSan" in x for x in nodos), "R25 paso 6: la fecha 4 debe decir «Le toca · aquí empieza MiSan»", q)
    sig = FE[3]
    exige(re.search(r"Van 3 de 6\.", _r25_texto(q)) is not None, "R25 paso 6: debe decir «Van 3 de 6.»", q)
    exige("Elige una fecha para seguir." not in _r25_texto(q), "R25 paso 6: con la fecha elegida ya no debe decir «Elige una fecha para seguir.»", q)
    exige(re.search(r"Lo de antes queda como pagado\. Desde el .{3,20}, MiSan lleva las cuentas y avisa\.", _r25_texto(q)) is not None,
          "R25 paso 6: debe decir «Lo de antes queda como pagado. Desde el {fecha 4}, MiSan lleva las cuentas y avisa.»", q,
          f"la fecha 4 es {sig.isoformat()}")
    try:
        volcar_png("r25-hasta-donde-va", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Seguir$", "R25 paso 6: tocar «Seguir»", espera=8)

    # ---- paso 7: «¿Alguien quedó debiendo?» → «Sí, hay quien debe» → una persona +1
    veo(q, r"¿Alguien quedó debiendo\?", "R25 paso 7: debe salir «¿Alguien quedó debiendo?»", espera=12)
    junto = _r25_texto(q)
    exige("Marca quién debe cuotas de antes. Los demás quedan al día." in junto, "R25 paso 7: debe decir «Marca quién debe cuotas de antes. Los demás quedan al día.»", q)
    exige("No, todos están al día" in junto and "Sí, hay quien debe" in junto, "R25 paso 7: deben estar «No, todos están al día» y «Sí, hay quien debe»", q)
    toco(q, r"^Sí, hay quien debe", "R25 paso 7: tocar «Sí, hay quien debe»", espera=8)
    q.wait_for_timeout(1500)
    veo(q, r"Al día", "R25 paso 7: con «Sí, hay quien debe» debe salir la lista de gente con «Al día»", espera=8)
    exige("Esas cuotas quedan como atrasadas en la app." in _r25_texto(q), "R25 paso 7: debe decir «Esas cuotas quedan como atrasadas en la app.»", q)
    exige("No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas." in _r25_texto(q),
          "R25 paso 7: debe decir «No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas.»", q)
    exige("Se anotan en las fechas más recientes de antes." in _r25_texto(q), "R25 paso 7: debe decir «Se anotan en las fechas más recientes de antes.»", q)
    exige(hay(q, r"^Tú(\s|$)"), "R25 paso 7: quien organiza debe salir como «Tú» en la lista de gente", q)
    toco(q, r"^Agregar una cuota a ", "R25 paso 7: sumar 1 cuota a una persona (botón «Agregar una cuota a …»)", espera=8, indice=0)
    q.wait_for_timeout(1000)
    exige(hay(q, r"Debe 1 cuota"), "R25 paso 7: tras sumar uno debe leerse «Debe 1 cuota»", q)
    exige(not hay(q, r"Debe [2-9] cuotas"), "R25 paso 7: nadie más debe leerse con 2 o más cuotas", q)
    try:
        volcar_png("r25-alguien-quedo-debiendo", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)

    # ---- paso 8: «Pasar mi san» → la hoja «¿Pasamos tu san así?» (nada se guarda todavía) → «Sí, pasar mi san»
    exige(not hay(q, r"^Migrar san$"), "R25 paso 8: el botón ya no debe llamarse «Migrar san» (dice «Pasar mi san»)", q)
    toco(q, r"^Pasar mi san$", "R25 paso 8: tocar «Pasar mi san»", espera=8)
    veo(q, r"¿Pasamos tu san así\?", "R25 paso 8: antes de pasar debe salir la hoja «¿Pasamos tu san así?»", espera=12)
    q.wait_for_timeout(1000)
    hoja = _r25_texto(q)
    print("DIAG R25 8 hoja de confirmación: " + hoja[:700], flush=True)
    exige(re.search(r"Ya cobraron 3 de 6: [^|]*Berta[^|]*Carlos[^|]*Dora", hoja) is not None,
          "R25 paso 8: la hoja debe decir «Ya cobraron 3 de 6:» con quienes ya cobraron (Berta, Carlos y Dora)", q, hoja[:200])
    exige("Debe de antes:" in hoja and re.search(r"Debe de antes: [^|]*, 1 cuota", hoja) is not None,
          "R25 paso 8: la hoja debe nombrar a quien debe: «Debe de antes: …, 1 cuota»", q, hoja[:200])
    exige(re.search(r"Desde el [^|]{3,20} MiSan lleva las cuentas\. A nadie le llega aviso por lo de antes\.", hoja) is not None,
          "R25 paso 8: la hoja debe decir «Desde el {fecha 4} MiSan lleva las cuentas. A nadie le llega aviso por lo de antes.»", q, hoja[:200])
    exige("Esto no se puede deshacer." in hoja, "R25 paso 8: la hoja debe avisar «Esto no se puede deshacer.»", q)
    exige(hay(q, r"^Sí, pasar mi san$") and hay(q, r"^Revisar$"), "R25 paso 8: la hoja debe tener «Sí, pasar mi san» y «Revisar»", q)
    s_antes = (g.sdb(f"sanes?id=eq.{sid}&select=migracion") or [{}])[0].get("migracion")
    exige(s_antes == "pendiente", "R25 paso 8: con la hoja abierta todavía no se debe haber pasado nada (migracion = pendiente)", q, f"migracion = {s_antes}")
    try:
        volcar_png("r25-hoja-pasamos-tu-san-asi", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Sí, pasar mi san$", "R25 paso 8: tocar «Sí, pasar mi san»", espera=8)
    for _ in range(24):
        s2 = (g.sdb(f"sanes?id=eq.{sid}&select=estado,migracion,migrado_hasta") or [{}])[0]
        if s2.get("migracion") == "hecha":
            break
        q.wait_for_timeout(1500)
    s2 = (g.sdb(f"sanes?id=eq.{sid}&select=estado,migracion,migrado_hasta") or [{}])[0]
    exige(s2.get("migracion") == "hecha", "R25 paso 8: tras «Sí, pasar mi san» el san debe quedar pasado (migracion = hecha)", q, str(s2))
    exige(s2.get("estado") == "activo" and s2.get("migrado_hasta") == 3, "R25 paso 8: el san debe quedar activo y pasado hasta la fecha 3", q, str(s2))
    q.wait_for_timeout(2500)
    # la pantalla final «Listo: tu san ya está en MiSan» (antes, un aviso de 4 s)
    veo(q, r"Listo: tu san ya está en MiSan", "R25 paso 8: al terminar debe salir la pantalla «Listo: tu san ya está en MiSan»", espera=15)
    final = _r25_texto(q)
    print("DIAG R25 8 pantalla final: " + final[:600], flush=True)
    exige("Ya cobraron 3 de 6" in final, "R25 paso 8: la pantalla final debe decir «Ya cobraron 3 de 6»", q, final[:200])
    exige(re.search(r"\S debes? 1 cuota", final) is not None, "R25 paso 8: la pantalla final debe decir quién debe («… debe 1 cuota»)", q, final[:200])
    exige(re.search(r"Próxima: [^|,]+, cobra Esteban", final) is not None, "R25 paso 8: la pantalla final debe decir «Próxima: {fecha 4}, cobra Esteban …»", q, final[:200])
    exige(hay(q, r"^Ver el san$"), "R25 paso 8: la pantalla final debe tener el botón «Ver el san»", q)
    try:
        volcar_png("r25-listo-tu-san-ya-esta-en-misan", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    toco(q, r"^Ver el san$", "R25 paso 8: tocar «Ver el san»", espera=8)
    q.wait_for_timeout(2500)
    exige(not hay(q, r"Listo: tu san ya está en MiSan"), "R25 paso 8: «Ver el san» debe cerrar la pantalla final", q)
    cab_san = _r25_texto(q)   # la cabecera del san (teléfono): píldoras y tira de fechas con su leyenda
    print("DIAG R25 8 el san tras «Ver el san»: " + cab_san[:700], flush=True)
    # la tira de fechas del teléfono marca las 3 entregadas (y la que tiene deuda) y su leyenda dice «Ya cobró»
    for _ in range(12):
        if re.search(r"Ronda: 3 fechas ya cobradas", cab_san):
            break
        q.wait_for_timeout(1000)
        cab_san = _r25_texto(q)
    exige(re.search(r"Ronda: 3 fechas ya cobradas \(1 con deuda\), próxima fecha 4 el ", cab_san) is not None,
          "R25 paso 8: la tira de fechas debe marcar 3 fechas ya cobradas (1 con deuda) y la próxima, la 4", q, cab_san[:300])
    nodos_cab = u.leidos(q)
    for palabra in ("Ya cobró", "Debe", "Próxima"):
        exige(any(x == palabra for x in nodos_cab), f"R25 paso 8: la leyenda de la tira debe decir «{palabra}»", q, cab_san[:300])
    print("DIAG R25 8 píldoras del san: " + ("«la cuota»" if "la cuota" in cab_san else ("«el número»" if "el número" in cab_san else "(no se lee)")) +
          (", «6 turnos»" if "6 turnos" in cab_san else ""), flush=True)

    # ---- paso 9: la base (entregas, pagos de antes, el atraso, la comisión, la fecha 4 normal)
    fechas_b = sorted(g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,entregada&order=n") or [], key=lambda x: x["n"])
    ent = ",".join(f"{x['n']}:{'sí' if x.get('entregada') else 'no'}" for x in fechas_b)
    exige(ent == "1:sí,2:sí,3:sí,4:no,5:no,6:no", "R25 base: las fechas 1 a 3 deben quedar entregadas y las demás no", q, "entregadas " + ent)
    ec = g.sdb(f"estado_cuotas?san_id=eq.{sid}&select=n,fecha_id,miembro_id,nombre,debe,confirmado,enviado,al_dia,ganancia&order=n") or []
    pagos = g.sdb(f"pagos?select=id,tipo,monto,estado,antes_de_misan,de_miembro_id,para_miembro_id,fecha_id,fechas!inner(n,san_id)&fechas.san_id=eq.{sid}") or []
    n_de = lambda pg: pg["fechas"]["n"]
    antes = [x for x in pagos if x.get("antes_de_misan")]
    resumen_b = (f"{len(ec)} filas de estado_cuotas; {len(pagos)} pagos, {len(antes)} de antes "
                 f"({sum(1 for x in antes if x['tipo'] == 'cuota')} cuotas, {sum(1 for x in antes if x['tipo'] == 'ganancia')} comisiones)")
    print("DIAG R25 9 BASE: " + resumen_b, flush=True)
    exige(len(ec) >= 18, "R25 base: estado_cuotas debe traer a las 6 personas en las 3 fechas de antes (18 filas o más)", q, resumen_b)
    exige(antes and all(x["estado"] == "confirmado" and n_de(x) <= 3 for x in antes),
          "R25 base: todo pago «antes de MiSan» debe estar confirmado y ser de las fechas 1 a 3", q, resumen_b)
    exige(not any(n_de(x) >= 4 for x in pagos), "R25 base: la fecha 4 en adelante no debe tener ningún pago escrito por la migración", q, resumen_b)
    # el atraso: exactamente una cuota de antes sin pagar, de una sola persona, y es su cuota más reciente
    debidas = [e for e in ec if e["n"] <= 3 and float(e["debe"] or 0) > 0 and not e["al_dia"]]
    exige(len(debidas) == 1, "R25 base: debe quedar exactamente UNA cuota de antes sin pagar (la de quien se marcó con 1)", q,
          resumen_b + " · debidas: " + str([(e["nombre"].split()[0], e["n"]) for e in debidas]))
    deudora = debidas[0]
    suyas = [e["n"] for e in ec if e["miembro_id"] == deudora["miembro_id"] and e["n"] <= 3 and float(e["debe"] or 0) > 0]
    exige(deudora["n"] == max(suyas), "R25 base: la cuota que queda debida debe ser la más reciente de antes de esa persona", q,
          f"debe la fecha {deudora['n']} y sus cuotas de antes son {suyas}")
    exige(float(deudora["confirmado"] or 0) == 0 and float(deudora["enviado"] or 0) == 0, "R25 base: esa cuota debida debe quedar sin nada pagado ni enviado", q, str(deudora)[:200])
    # las demás cuotas de antes: pagadas «antes de MiSan», exactas
    for e in ec:
        if e["n"] <= 3 and float(e["debe"] or 0) > 0 and e is not deudora:
            suma = sum(float(x["monto"]) for x in antes if x["tipo"] == "cuota" and x["fecha_id"] == e["fecha_id"] and x["de_miembro_id"] == e["miembro_id"])
            exige(e["al_dia"] and abs(suma - float(e["debe"])) < 0.5,
                  f"R25 base: la cuota de {e['nombre'].split()[0]} de la fecha {e['n']} debe quedar pagada «antes de MiSan» por lo que debía", q,
                  f"debía {e['debe']}, pagado antes {suma}, al día {e['al_dia']}")
    # la comisión: nadie la debe de antes
    con_comision = [e for e in ec if e["n"] <= 3 and float(e["ganancia"] or 0) > 0]
    # Con «A mí, y yo entrego» quien organiza descuenta la comisión al entregar: no es un pago aparte (ganancia = 0).
    # Solo con «Directo a quien cobra» cada quien que cobra le manda la comisión, y ahí la migración la escribe.
    via = ((g.sdb(f"sanes?id=eq.{sid}&select=pago_via") or [{}])[0].get("pago_via") or "")
    print(f"DIAG R25 9 comisión: pago_via={via}, fechas de antes con comisión aparte={len(con_comision)}", flush=True)
    if via == "directo":
        exige(len(con_comision) >= 1, "R25 base: con cobro directo debe haber comisión en las fechas de antes", q, resumen_b)
    for e in con_comision:
        suma = sum(float(x["monto"]) for x in pagos if x["tipo"] == "ganancia" and x["estado"] == "confirmado"
                   and x["fecha_id"] == e["fecha_id"] and x["de_miembro_id"] == e["miembro_id"])
        exige(abs(suma - float(e["ganancia"])) < 0.5 and any(x["tipo"] == "ganancia" and x["fecha_id"] == e["fecha_id"] and x["antes_de_misan"] for x in pagos),
              f"R25 base: nadie debe comisión de antes (la de {e['nombre'].split()[0]}, fecha {e['n']}, debe quedar pagada «antes de MiSan»)", q,
              f"comisión {e['ganancia']}, pagada {suma}")
    # la fecha 4: normal (nadie tiene nada pagado, quien paga debe, ningún pago de antes)
    f4 = [e for e in ec if e["n"] == 4]
    pagan4 = [e for e in f4 if float(e["debe"] or 0) > 0]
    print(f"DIAG R25 9 fecha 4: {len(f4)} filas, {len(pagan4)} deben cuota", flush=True)
    exige(len(pagan4) >= 1 and all(not e["al_dia"] and float(e["confirmado"] or 0) == 0 and float(e["enviado"] or 0) == 0 for e in pagan4),
          "R25 base: la fecha 4 debe quedar normal (quien paga debe su cuota, sin nada pagado)", q, str([(e["nombre"].split()[0], e["debe"], e["al_dia"]) for e in pagan4])[:300])

    # ---- paso 10: lo que se ve en la app (el atraso «De antes de MiSan» y «Pagado antes de MiSan»)
    # Si quien debe es quien organiza (la cuenta del robot, «Ana Migrada»), la app la llama «Tú».
    quien = "Tú" if deudora["nombre"].startswith("Ana Migrada") else deudora["nombre"].split()[0]
    exige(re.search(rf"Debe de antes: {quien}[^|;]*, 1 cuota", hoja) is not None,
          f"R25 paso 8: la hoja «¿Pasamos tu san así?» debe decir que {quien} debe 1 cuota («Debe de antes: {quien}, 1 cuota»)", q, hoja[:200])
    dicho = "Tú debes 1 cuota" if quien == "Tú" else f"{quien}[^|]{{0,20}}? debe 1 cuota"
    exige(re.search(dicho, final) is not None,
          f"R25 paso 8: la pantalla final debe decir quién debe («{'Tú debes' if quien == 'Tú' else quien + ' debe'} 1 cuota»)", q, final[:200])
    q = g.a_san(R, nombre_san)
    toco(q, r"^Ahora$", "R25 paso 10: pestaña «Ahora» (antes «Este mes»)", espera=8)
    q.wait_for_timeout(2500)
    este = _r25_todo_el_texto(q, 10)
    print("DIAG R25 10 «Ahora»: " + este[:900], flush=True)
    exige(re.search(r"Cuotas del [^|]{3,20}", este) is not None, "R25 paso 10: «Ahora» debe mostrar las cuotas de la fecha 4 («Cuotas del …»)", q)
    exige(re.search(r"Cuotas del [^|]*\| Cobra Esteban", este) is not None or re.search(r"Cuotas del [^|]*Cobra Esteban", este) is not None,
          "R25 paso 10: bajo «Cuotas del …» debe decir quién cobra: «Cobra Esteban …» (ya no «· para Esteban»)", q, este[:200])
    exige(not re.search(r"Cuotas del [^|]*· para ", este), "R25 paso 10: el título «Cuotas del …» ya no lleva «· para …»", q, este[:200])
    exige("Atrasadas" in este and re.search(rf"{quien}[^|]{{0,40}}?\s+Falta\s+(?:RD\$[\d,]+\s+)?Cuota del .{{3,40}}?de antes de MiSan · la anotaste al pasar el san", este) is not None,
          f"R25 paso 10: «Atrasadas» debe mostrar a {quien} con su cuota «de antes de MiSan · la anotaste al pasar el san»", q, este[:200])
    exige(not re.search(r"atrasada \d+ días?", este), "R25 paso 10: la deuda de antes no debe contar días de atraso", q, este[:200])
    exige(len(re.findall(r"Falta", este)) >= 1, "R25 paso 10: la cuota atrasada debe leerse «Falta»", q)
    try:
        volcar_png("r25-ahora-con-atraso", q)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
    org_m = next((m for m in ms if m.get("rol") == "organizadora"), None)
    suyos = [x for x in antes if x["tipo"] == "cuota" and org_m and x["de_miembro_id"] == org_m["id"]]
    exige(len(suyos) >= 1, "R25 base: quien organiza debe tener cuotas suyas pagadas «antes de MiSan» (paga en las fechas 1 a 3)", q, resumen_b)
    pg = g.abrir(R)
    toco(pg, r"^Pagos$", "R25 paso 10: pestaña «Pagos»", espera=10)
    pg.wait_for_timeout(2500)
    pagos_txt = _r25_todo_el_texto(pg, 14)
    print("DIAG R25 10 «Pagos»: " + pagos_txt[:900], flush=True)
    if quien == "Tú":   # quien debe es quien organiza: en «Para ahora» su cuota de antes dice «De antes de MiSan» (ya no «Atrasada N días»)
        exige(re.search(r"De antes de MiSan", pagos_txt) is not None, "R25 paso 10: en «Pagos» la cuota que debe quien organiza debe decir «De antes de MiSan»", pg, resumen_b)
        exige(not re.search(r"Atrasada\b", pagos_txt), "R25 paso 10: en «Pagos» la deuda de antes no debe decir «Atrasada»", pg, resumen_b)
    if len(suyos) >= 2:   # 0.41.0: lo pagado antes de MiSan sale en UNA fila por san, «N cuotas de antes de MiSan · del 12 nov al 10 dic» con «Ver las N»
        exige(re.search(rf"{len(suyos)} cuotas de antes de MiSan", pagos_txt) is not None,
              f"R25 paso 10: en «Pagos» → «Ya pagados» las {len(suyos)} cuotas de antes deben ir en una sola fila «{len(suyos)} cuotas de antes de MiSan»", pg, resumen_b)
        exige(re.search(r"del \d+ \w+ al \d+ \w+", pagos_txt) is not None, "R25 paso 10: la fila de lo de antes debe decir «del {fecha} al {fecha}»", pg, resumen_b)
        toco(pg, rf"Ver las {len(suyos)}", f"R25 paso 10: tocar «Ver las {len(suyos)}»", espera=10)
        pg.wait_for_timeout(1500)
        pagos_txt = pagos_txt + " | " + _r25_todo_el_texto(pg, 14)
        exige(hay(pg, r"^Ocultar las ") or "Ocultar las" in pagos_txt, "R25 paso 10: al abrir el grupo debe salir «Ocultar las N»", pg, resumen_b)
    exige("Pagado antes de MiSan" in pagos_txt, "R25 paso 10: en «Pagos» → «Ya pagados» las cuotas de antes deben leerse «Pagado antes de MiSan»", pg, resumen_b)
    exige(not re.search(r"Pagado antes de MiSan[^|]{0,80}Falta confirmar|por confirmar[^|]{0,40}Pagado antes", pagos_txt, re.I),
          "R25 paso 10: lo de antes no debe pedir confirmar", pg)
    try:
        volcar_png("r25-pagos-pagado-antes", pg)
    except Exception as ex:
        print(f"DIAG R25 captura no salió: {u.limpio(ex)[:80]}", flush=True)
