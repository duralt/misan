"""G1 y G2: galerías de capturas para revisión de diseño (no son de aceptación)."""
import os
import re

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido, pant
from aceptacion_partes.asistente import (
    marcar_sorteo_con_fecha, pregunta_actual, responder, sigue_en_orden, sortear_y_seguir, toco, toco_nuevo_san,
    veo,)
from aceptacion_partes.excel import espera_resumen
from aceptacion_partes.ayudas_de_capturas import volcar_png
from aceptacion_partes.whatsapp import ir_avisos, ir_perfil
from aceptacion_partes.escritorio import tocar_en_riel
from aceptacion_partes.migrar import _r25_san
from aceptacion_partes.por_numeros import CAPTURAS_0420, _r26_bajar_hasta, _r26_dia, _r26_icono, _r26_miembros


# ------------------------------------------------------------------ G1: galería de capturas para la revisión de diseño (NO es de aceptación)
def g1():
    """Solo toma capturas (390×844; las de escritorio a 1280×800) para una revisión de diseño. Corre solo si `ACEPTACION_SOLO` lo nombra (`^G1$`).
    Cuentas, sanes y datos inventados. Una pantalla que no se alcanza NO falla el recorrido: imprime «G1 SIN CAPTURA <nombre>: <razón>» y sigue."""
    capt = []
    E = {}

    def cap(nombre, pagina):
        pagina.wait_for_timeout(700)
        try:
            g.estable(pagina, 4)
        except Exception:
            pass
        volcar_png(nombre, pagina)
        capt.append(nombre)
        print(f"DIAG captura {nombre}", flush=True)

    def sin(nombre, razon):
        print(f"G1 SIN CAPTURA {nombre}: {u.limpio(razon)[:140]}", flush=True)

    def etapa(nombres, fn):
        try:
            fn()
        except Exception as ex:
            razon = getattr(ex, "paso", None) or f"{type(ex).__name__} {u.limpio(ex)[:100]}"
            for n in nombres:
                if n not in capt:
                    sin(n, razon)

    nombre_san = "San Migrado G1"
    R = g.cuenta("g1", "Ana", "Migrada", creadas=g.CREADAS)
    ruta = u.excel_migrar(os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "lista_abril_estructura.xlsx"))

    # ---- 1. «Entrar» y «Revisa tu correo» (el envío del código se intercepta: no sale ningún correo)
    def entrar():
        p0 = g.contexto(R, sesion=False)
        origen = u.APP_URL.split("//")[0] + "//" + u.APP_URL.split("//")[1].split("/")[0]

        def otp(ruta_):
            if ruta_.request.method == "OPTIONS":
                ruta_.continue_()
                return
            ruta_.fulfill(status=200, headers={"access-control-allow-origin": origen, "vary": "Origin", "content-type": "application/json"}, body="{}")
        p0.route(re.compile(r"/auth/v1/otp"), otp)
        p0.goto(u.APP_URL, wait_until="load", timeout=60000)
        u.listo(p0)
        veo(p0, r"Enviarme el código", "G1: no salió la pantalla de entrar", espera=30)
        p0.wait_for_timeout(1000)
        cap("g1-01-entrar", p0)
        u.escribir(p0, r"^Correo", f"prueba-{u.CORRIDA}-g1z{u.DOMINIO}")
        tocar(p0, r"^Enviarme el código$")
        veo(p0, r"Revisa tu correo", "G1: tras pedir el código no salió «Revisa tu correo»", espera=25)
        cap("g1-02-codigo", p0)
    etapa(["g1-01-entrar", "g1-02-codigo"], entrar)

    # ---- 2 y 3. Inicio sin sanes; «Nuevo san» → «¿Qué quieres hacer?» → «¿Dónde lo llevas hoy?»
    def nuevo():
        p = g.abrir(R)
        E["p"] = p
        cap("g1-03-inicio-sin-sanes", p)
        toco_nuevo_san(p)
        cap("g1-04-que-quieres-hacer", p)
        toco(p, r"Pasar un san que ya empezó", "G1: tocar «Pasar un san que ya empezó»", espera=10)
        veo(p, r"¿Dónde lo llevas hoy\?", "G1: debe salir «¿Dónde lo llevas hoy?»", espera=12)
        cap("g1-05-donde-lo-llevas", p)
    etapa(["g1-03-inicio-sin-sanes", "g1-04-que-quieres-hacer", "g1-05-donde-lo-llevas"], nuevo)

    # ---- 3b (0.41.1). Con otra cuenta sin sanes (así no se toca la página de R, que sigue en «¿Dónde lo llevas hoy?»):
    # «Unirme con un código» vacía, «Nuevo san» en su segunda pregunta (con «Atrás» y «Lo que llevas») y «¿Ya tienes tu lista en Excel?»
    # («¿Dónde lo llevas hoy?» ya sale en g1-05).
    X = g.cuenta("g1x", "Berta", "Vacia", creadas=g.CREADAS)

    def unirme():
        p = g.abrir(X)
        toco(p, r"^Unirme con un código", "G1: Inicio debe tener «Unirme con un código»", espera=10)
        veo(p, r"Escribe el código de 8 letras y números", "G1: debe salir «Unirme con un código» con «Escribe el código de 8 letras y números…»", espera=12)
        cap("g1-18-unirme-codigo", p)
    etapa(["g1-18-unirme-codigo"], unirme)

    def segunda_pregunta():
        p = g.abrir(X)
        toco_nuevo_san(p)
        toco(p, r"^Crear un san", "G1: tocar «Crear un san»", espera=10)
        veo(p, r"¿Cómo se llama tu san\?", "G1: debe salir «¿Cómo se llama tu san?»", espera=12)
        g.escribir_libre(p, r"Nombre del san", "San de la familia")
        toco(p, r"^Seguir$", "G1: «Seguir» tras el nombre", espera=8)
        veo(p, r"^Lo que llevas", "G1: la segunda pregunta debe traer «Lo que llevas»", espera=12)
        cap("g1-19-nuevo-segunda-pregunta", p)
    etapa(["g1-19-nuevo-segunda-pregunta"], segunda_pregunta)

    def lista_en_excel():
        p = g.abrir(X)
        toco_nuevo_san(p)
        toco(p, r"^Traerlo de Excel", "G1: tocar «Traerlo de Excel»", espera=10)
        veo(p, r"¿Ya tienes tu lista en Excel\?", "G1: debe salir «¿Ya tienes tu lista en Excel?»", espera=12)
        cap("g1-20-ya-tienes-lista-excel", p)
    etapa(["g1-20-ya-tienes-lista-excel"], lista_en_excel)

    # ---- 4. pasar el san como en R25
    def crear():
        p = E.get("p")
        if p is None or not hay(p, r"¿Dónde lo llevas hoy\?"):
            p = g.abrir(R)
            toco_nuevo_san(p)
            toco(p, r"Pasar un san que ya empezó", "G1: tocar «Pasar un san que ya empezó»", espera=10)
            veo(p, r"¿Dónde lo llevas hoy\?", "G1: debe salir «¿Dónde lo llevas hoy?»", espera=12)
        toco(p, r"^En Excel", "G1: tocar «En Excel»", espera=8)
        for _ in range(10):
            if hay(p, r"Elegir (mi )?archivo") or hay(p, r"Sí, la subo ahora"):
                break
            p.wait_for_timeout(1000)
        if hay(p, r"Sí, la subo ahora"):
            toco(p, r"Sí, la subo ahora", "G1: «Sí, la subo ahora»")
        veo(p, r"Pasar tu san a MiSan", "G1: debe abrir «Pasar tu san a MiSan»", espera=12)
        cap("g1-21-pasar-subir-sin-lista", p)   # 0.41.1: «Sube la lista de tu san que ya empezó.», sin lista cargada
        with p.expect_file_chooser(timeout=15000) as fc:
            toco(p, r"^Elegir (mi )?archivo$", "G1: tocar «Elegir mi archivo»")
        fc.value.set_files(ruta)
        p.wait_for_timeout(4000)
        veo(p, r"Revisa lo que leímos", "G1: tras subir la lista debe salir «Revisa lo que leímos»", espera=25)
        p.wait_for_timeout(1500)
        if hay(p, r"¿Cuánto vale cada número\?"):
            g.escribir_libre(p, r"Valor del número", "1000")
        espera_resumen(p, "G1")
        for _ in range(8):
            if hay(p, r"¿Tú estás en la lista\?"):
                break
            g.rodar(p, 450)
            p.wait_for_timeout(500)
        g.opt(p, r"^Sí, soy esta fila", 6)
        p.wait_for_timeout(1200)
        if not g.opt(p, r"^Las llevo yo", 8):
            raise Falla("G1: en «¿Cómo van a entrar?» no está «Las llevo yo»", leido(p), "")
        p.wait_for_timeout(800)
        toco(p, r"^Seguir$", "G1: tocar «Seguir» tras la revisión")
        p.wait_for_timeout(3000)
        creado = False
        for vuelta in range(40):
            if _r25_san(R):
                break
            t = pregunta_actual(p)
            if t is None:
                p.wait_for_timeout(1500)
                continue
            if t.startswith("Así queda"):
                if creado:
                    p.wait_for_timeout(2500)
                    continue
                toco(p, r"^Crear san$", "G1: tocar «Crear san»", espera=8)
                creado = True
                p.wait_for_timeout(5000)
                continue
            if t.startswith("¿Cómo se llama"):
                g.escribir_libre(p, r"Nombre del san", nombre_san)
                toco(p, r"^Seguir$", "G1: «Seguir» tras el nombre", espera=8)
            elif t.startswith("¿De cuánto es"):
                g.escribir_libre(p, r"Cuota en RD|Cada número paga", "1000")
                toco(p, r"^Seguir$", "G1: «Seguir» tras la cuota", espera=8)
            elif t.startswith("¿A quién se le paga"):
                toco(p, r"^A mí, y yo entrego", "G1: «A mí, y yo entrego»", espera=8)
            elif t.startswith("¿Cobras comisión"):
                toco(p, r"^Sí(\s|$)", "G1: «Sí» a la comisión", espera=8)
                p.wait_for_timeout(1000)
                veo(p, r"Porcentaje de cada entrega", "G1: debe salir «Porcentaje de cada entrega»", espera=8)
                toco(p, r"^Seguir$", "G1: «Seguir» tras la comisión", espera=8)
            elif t.startswith("¿Cuándo se rifa") or t.startswith("¿Cómo se decide"):
                raise Falla(f"G1: un san que se migra no debe preguntar «{t}»", leido(p), "")
            else:
                responder(p, t, nombre_san, True, a_mano=True)
            p.wait_for_timeout(1500)
        san = _r25_san(R)
        exige(san is not None, "G1: la app no creó el san", p, "0 sanes de la cuenta")
        E["sid"] = san["id"]
    etapa([], crear)   # si falla, lo que depende del san lo avisa cada etapa de abajo

    def empezar():
        sid = E["sid"]

        def faltan():
            return [m for m in (g.sdb(f"miembros?san_id=eq.{sid}&select=id,rol,sin_app") or []) if m.get("rol") != "organizadora" and not m.get("sin_app")]
        if faltan():
            q0 = g.a_san(R, nombre_san)
            toco(q0, r"^Miembros$", "G1: pestaña «Miembros»", espera=8)
            q0.wait_for_timeout(1500)
            for _ in range(10):
                if not hay(q0, r"^La llevo yo$"):
                    g.rodar(q0, 450)
                    q0.wait_for_timeout(400)
                    if not hay(q0, r"^La llevo yo$"):
                        break
                tocar(q0, r"^La llevo yo$", espera=5)
                q0.wait_for_timeout(2500)
                if not faltan():
                    break
        q = g.a_san(R, nombre_san)
        E["q"] = q
        toco(q, r"^Pasar a MiSan", "G1: tocar «Pasar a MiSan»", espera=12)
        veo(q, r"¿Hasta dónde va tu san\?", "G1: debe salir «¿Hasta dónde va tu san?»", espera=15)
        q.wait_for_timeout(1500)
        toco(q, r"Dora", "G1: tocar la fecha 3", espera=8)
        q.wait_for_timeout(1500)
        cap("g1-06-hasta-donde-va", q)
        toco(q, r"^Seguir$", "G1: tocar «Seguir»", espera=8)
        veo(q, r"¿Alguien quedó debiendo\?", "G1: debe salir «¿Alguien quedó debiendo?»", espera=12)
        toco(q, r"^Sí, hay quien debe", "G1: tocar «Sí, hay quien debe»", espera=8)
        q.wait_for_timeout(1500)
        veo(q, r"Al día", "G1: debe salir la lista con «Al día»", espera=8)
        toco(q, r"^Agregar una cuota a ", "G1: sumar 1 cuota a una persona", espera=8, indice=0)
        q.wait_for_timeout(1000)
        cap("g1-07-alguien-debiendo", q)
        toco(q, r"^Pasar mi san$", "G1: tocar «Pasar mi san»", espera=8)
        veo(q, r"¿Pasamos tu san así\?", "G1: debe salir la hoja «¿Pasamos tu san así?»", espera=10)
        cap("g1-07b-pasamos-asi", q)
        toco(q, r"^Sí, pasar mi san$", "G1: tocar «Sí, pasar mi san»", espera=8)
        for _ in range(24):
            s2 = (g.sdb(f"sanes?id=eq.{sid}&select=migracion") or [{}])[0]
            if s2.get("migracion") == "hecha":
                break
            q.wait_for_timeout(1500)
        exige(s2.get("migracion") == "hecha", "G1: tras «Sí, pasar mi san» el san no quedó pasado", q, str(s2))
        veo(q, r"Listo: tu san ya está en MiSan", "G1: debe salir «Listo: tu san ya está en MiSan»", espera=15)
        cap("g1-07c-listo", q)
        toco(q, r"^Ver el san$", "G1: tocar «Ver el san»", espera=8)
        q.wait_for_timeout(2500)
    def empezar_si_hay_san():
        exige("sid" in E, "G1: no se pudo crear el san migrado", None, "")
        empezar()
    etapa(["g1-06-hasta-donde-va", "g1-07-alguien-debiendo", "g1-07b-pasamos-asi", "g1-07c-listo"], empezar_si_hay_san)
    migrado = (g.sdb(f"sanes?id=eq.{E['sid']}&select=migracion") or [{}])[0].get("migracion") == "hecha" if "sid" in E else False

    def este_mes():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        q = g.a_san(R, nombre_san)
        toco(q, r"^Ahora$", "G1: pestaña «Ahora»", espera=8)
        q.wait_for_timeout(2500)
        for _ in range(10):
            if hay(q, r"Atrasadas"):
                break
            g.rodar(q, 450)
            q.wait_for_timeout(400)
        cap("g1-08-este-mes", q)
    etapa(["g1-08-este-mes"], este_mes)

    def pagos():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        pg = g.abrir(R)
        toco(pg, r"^Pagos$", "G1: pestaña «Pagos»", espera=10)
        pg.wait_for_timeout(2500)
        for _ in range(14):
            if hay(pg, r"Pagado antes de MiSan"):
                break
            if hay(pg, r"Ver las \d+"):
                tocar(pg, r"Ver las \d+", espera=5)   # 0.41.0: las de antes de MiSan van en una fila que se abre
                pg.wait_for_timeout(1000)
                continue
            g.rodar(pg, 450)
            pg.wait_for_timeout(400)
        exige(hay(pg, r"Pagado antes de MiSan"), "G1: «Pagado antes de MiSan» no salió en «Pagos»", pg, "")
        cap("g1-09-pagos-antes", pg)
    etapa(["g1-09-pagos-antes"], pagos)

    def inicio():
        exige(migrado, "G1: el san no quedó migrado", None, "")
        p = g.abrir(R)
        cap("g1-10-inicio-con-san", p)
    etapa(["g1-10-inicio-con-san"], inicio)

    # ---- 5. Perfil (arriba, medio, abajo), «Tu celular» y avisos por WhatsApp
    def perfil():
        p = g.abrir(R)
        ir_perfil(p, "G1")
        cap("g1-11-perfil-arriba", p)
        antes = u.leidos(p)
        g.rodar(p, 500)
        p.wait_for_timeout(700)
        if u.leidos(p) == antes:
            sin("g1-12-perfil-medio", "el Perfil cabe entero sin scroll")
            sin("g1-13-perfil-abajo", "el Perfil cabe entero sin scroll")
            return
        cap("g1-12-perfil-medio", p)
        g.rodar(p, 4000)
        p.wait_for_timeout(700)
        cap("g1-13-perfil-abajo", p)
    etapa(["g1-11-perfil-arriba", "g1-12-perfil-medio", "g1-13-perfil-abajo"], perfil)

    def celular():
        p = g.abrir(R)
        ir_perfil(p, "G1")
        toco(p, r"^Celular", "G1: fila «Celular» de Perfil", espera=10)
        veo(p, r"Tu celular", "G1: debe abrirse «Tu celular»", espera=15)
        cap("g1-14-tu-celular", p)
    etapa(["g1-14-tu-celular"], celular)

    def avisos():
        p = g.abrir(R)
        ir_avisos(p, "G1")
        cap("g1-15-avisos-whatsapp", p)
    etapa(["g1-15-avisos-whatsapp"], avisos)

    # ---- 6. escritorio 1280×800: Inicio y el san migrado (al final se vuelve a 390×844)
    pd = None

    def escritorio():
        nonlocal pd
        pd = g.abrir(R)
        pd.set_viewport_size({"width": 1280, "height": 800})
        pd.wait_for_timeout(2500)
        cap("g1-16-escritorio-inicio-con-san", pd)
        exige(migrado, "G1: el san no quedó migrado", None, "")
        tocar_en_riel(pd, "Sanes", "G1: «Sanes» en el riel")
        pd.wait_for_timeout(1500)
        tocar(pd, re.escape(nombre_san), espera=10)
        esperar(pd, r"Ahora|Cobros|Más opciones", espera=25)
        pd.wait_for_timeout(2500)
        cap("g1-17-escritorio-san-migrado", pd)
    try:
        etapa(["g1-16-escritorio-inicio-con-san", "g1-17-escritorio-san-migrado"], escritorio)
    finally:
        if pd is not None:
            try:
                pd.set_viewport_size({"width": 390, "height": 844})
                pd.wait_for_timeout(800)
            except Exception:
                pass
    print(f"G1 capturas tomadas: {len(capt)} de 23", flush=True)


# ------------------------------------------------------------------ G2: galería de «Nuevo san» y de la invitación (NO es de aceptación)
G2_CAPTURAS = (
    # A. «Nuevo san», por números, sorteo, cada quien elige al entrar
    "que-quieres-hacer", "nombre", "todos-lo-mismo", "cuota-numero", "cada-cuanto", "cada-cuanto-mensual", "primer-pago",
    "cuantos-numeros", "duracion", "duracion-cambiada", "orden", "orden-sorteo-interruptor", "maximo", "maximo-otro",
    "reparte", "a-quien", "comision", "resumen", "resumen-abajo",
    # B. el san recién creado
    "san-creado", "san-creado-abajo",
    # C. invitación por el enlace general
    "invitacion-arriba", "invitacion-abajo", "invitacion-preguntas", "invitacion-uno-mas", "fecha-me-da-igual",
    "fecha-elegida", "tras-aceptar",
    # D. «igual para todos»
    "igual-todos-lo-mismo", "igual-cuota", "igual-cuantas-personas", "igual-orden", "igual-resumen", "igual-resumen-abajo",
    "igual-invitacion-arriba")


def g2():
    """Solo toma capturas (teléfono, como R26) del paso a paso de «Nuevo san» y de la invitación. Corre solo si `ACEPTACION_SOLO`
    lo nombra (`^G2$`). Cuentas, sanes y datos inventados. No falla por textos: lo que no sale queda en «DIAG G2» y sigue."""
    capt, caben = [], []

    def nom(clave):
        if clave == "tu-llevas-al-crear":   # va entre la 18 y la 19 sin correr los números de las demás
            return "g2-18b-tu-llevas-al-crear"
        return f"g2-{G2_CAPTURAS.index(clave) + 1:02d}-{clave}"

    def diag(p, que):
        try:
            botones = re.sub(r"\s+", " ", u.botones(p))
            print(f"DIAG G2 {que} — se lee: {pant(p, 900)}", flush=True)
            print(f"DIAG G2 {que} — botones: {botones}", flush=True)
        except Exception as ex:
            print(f"DIAG G2 {que} — no se pudo leer: {u.limpio(ex)[:90]}", flush=True)

    def motivo(ex):
        return getattr(ex, "paso", None) or f"{type(ex).__name__} {u.limpio(ex)[:120]}"

    def cap(p, clave):
        try:
            p.wait_for_timeout(600)
            g.estable(p, 4)
            os.makedirs(CAPTURAS_0420, exist_ok=True)
            p.screenshot(path=os.path.join(CAPTURAS_0420, nom(clave) + ".png"))
            volcar_png(nom(clave), p)
            capt.append(clave)
            print(f"DIAG G2 captura {nom(clave)}.png", flush=True)
        except Exception as ex:
            print(f"DIAG G2 captura {nom(clave)} NO salió: {u.limpio(ex)[:90]}", flush=True)

    def cap_abajo(p, clave):
        """Baja hasta el final; si la pantalla cambió, captura `clave`; luego vuelve arriba."""
        try:
            antes = p.screenshot()
            g.rodar(p, 3500)
            p.wait_for_timeout(900)
            g.estable(p, 3)
            if p.screenshot() != antes:
                cap(p, clave)
            else:
                caben.append(clave)
                print(f"DIAG G2 {nom(clave)}: la pantalla cabe entera (no hace falta)", flush=True)
            g.rodar(p, -7000)
            p.wait_for_timeout(600)
        except Exception as ex:
            print(f"DIAG G2 captura {nom(clave)} NO salió: {u.limpio(ex)[:90]}", flush=True)

    def etapa(que, fn, p=None):
        try:
            fn()
        except Exception as ex:
            print(f"DIAG G2 {que}: {motivo(ex)}", flush=True)
            pg = p() if p else None
            if pg is not None:
                diag(pg, que)

    def tu_llevas_al_crear(p):
        _r26_bajar_hasta(p, r"Tú llevas")
        if not hay(p, r"^Tú llevas"):
            print("DIAG G2 sin fila «Tú llevas» en el resumen (app de antes): se sigue", flush=True)
            g.rodar(p, -7000)
            return
        tocar(p, r"^Tú llevas", espera=8)
        esperar(p, r"¿Cuántos números llevas tú\?", espera=10)
        cap(p, "tu-llevas-al-crear")
        tocar(p, r"^Guardar y volver$", espera=8)
        p.wait_for_timeout(1500)

    def paso_a_paso(p, por_numeros, nombre):
        """Recorre las preguntas capturando cada una al llegar; termina tras tocar «Crear san»."""
        veces = {}
        # primera palabra de la pregunta → nombre de su captura (nulo: idéntica a la del camino por números)
        claves = {"¿Cómo se llama": ("nombre", None), "¿Todos llevan": ("todos-lo-mismo", "igual-todos-lo-mismo"),
                  "¿De cuánto es": ("cuota-numero", "igual-cuota"), "¿Cada cuánto": ("cada-cuanto", None),
                  "¿Cuándo es el primer": ("primer-pago", None), "¿Cuántos números tiene": ("cuantos-numeros", None),
                  "¿Cuántas personas": (None, "igual-cuantas-personas"), "¿Cuántas fechas": ("duracion", None),
                  "¿Cómo se decide": ("orden", "igual-orden"), "¿Cuántos números puede": ("maximo", None),
                  "¿Quién reparte": ("reparte", None), "¿A quién se le paga": ("a-quien", None),
                  "¿Cobras comisión": ("comision", None), "Así queda": ("resumen", "igual-resumen")}
        for _ in range(30):
            t = pregunta_actual(p)
            if t is None:
                p.wait_for_timeout(1500)
                t = pregunta_actual(p)
            if t is None:
                diag(p, "pregunta no reconocida")
                raise Falla("no se reconoce la pregunta")
            veces[t] = veces.get(t, 0) + 1
            if veces[t] > 3:
                diag(p, f"no se pasa de «{t}»")
                raise Falla(f"no se pasa de «{t}»")
            print(f"DIAG G2 pregunta «{t}»", flush=True)
            clave = next((v[0 if por_numeros else 1] for k, v in claves.items() if t.startswith(k)), None)
            if clave and clave not in capt:
                cap(p, clave)
            try:
                if t.startswith("Así queda"):
                    cap_abajo(p, "resumen-abajo" if por_numeros else "igual-resumen-abajo")
                    if por_numeros:
                        etapa("«Tú llevas» al crear", lambda: tu_llevas_al_crear(p), lambda: p)
                    tocar(p, r"^Crear san$", espera=8)
                    return
                if t.startswith("¿Cada cuánto"):
                    g.opt(p, r"^Mensual\b", 5)
                    p.wait_for_timeout(800)
                    if por_numeros and "cada-cuanto-mensual" not in capt:
                        cap(p, "cada-cuanto-mensual")
                    tocar(p, r"^Seguir$", espera=8)
                elif por_numeros and t.startswith("¿Cuántas fechas"):
                    etapa("duración: «Una fecha menos»", lambda: _r26_icono(p, "Una fecha menos", "Una fecha menos"), lambda: p)
                    cap(p, "duracion-cambiada")
                    tocar(p, r"^Seguir$", espera=8)
                elif por_numeros and t.startswith("¿Cómo se decide"):
                    etapa("orden: sorteo e interruptor", lambda: marcar_sorteo_con_fecha(p), lambda: p)
                    if sigue_en_orden(p):
                        cap(p, "orden-sorteo-interruptor")
                    if sigue_en_orden(p) and hay(p, r"^Seguir$"):
                        tocar(p, r"^Seguir$", espera=8)
                    else:
                        sortear_y_seguir(p)
                elif por_numeros and t.startswith("¿Cuántos números puede"):
                    if g.opt(p, r"^Pongo otro máximo", 8):
                        p.wait_for_timeout(800)
                        cap(p, "maximo-otro")
                    else:
                        diag(p, "sin «Pongo otro máximo»")
                    tocar(p, r"^Hasta 2 números", espera=8)
                elif t.startswith("¿Quién reparte"):
                    tocar(p, r"^Cada quien elige al entrar", espera=8)
                else:
                    responder(p, t, nombre, por_numeros)
            except Exception as ex:
                print(f"DIAG G2 al contestar «{t}»: {motivo(ex)}", flush=True)
                diag(p, t)
                g.opt(p, r"^Seguir$", 4)
            p.wait_for_timeout(1500)
        raise Falla("no se llegó a «Así queda tu san»")

    def crear(D, nombre, por_numeros):
        """Crea el san por la pantalla y devuelve (página, fila del san en la base)."""
        p = g.abrir(D)
        D.pagina = p
        toco_nuevo_san(p)
        if por_numeros:
            cap(p, "que-quieres-hacer")
        tocar(p, r"Crear un san", espera=10)
        p.wait_for_timeout(2000)
        paso_a_paso(p, por_numeros, nombre)
        for _ in range(30):
            filas = g.sdb(f"sanes?organizadora_id=eq.{D.id}&select=*") or []
            if filas:
                return p, filas[0]
            p.wait_for_timeout(1000)
        diag(p, "tras «Crear san»")
        raise Falla("el san no quedó en la base")

    def abrir_invitacion(I, clave):
        pi = g.contexto(I)
        I.pagina = pi
        u.abrir_app(I, "#/u/" + clave.replace("-", "").upper())
        try:
            esperar(pi, r"te invita a su san|te invitó", espera=20)
        except AssertionError:
            diag(pi, "no salió la tarjeta de la invitación")
        pi.wait_for_timeout(1500)
        return pi

    # ---- A y B. por números
    E = {}
    D = g.cuenta("g2d", "Carmen", "Díaz", creadas=g.CREADAS)

    def por_numeros():
        p, san = crear(D, "San G2", True)
        E["s"] = san["id"]
        try:
            esperar(p, r"Para empezar faltan", espera=20)
        except AssertionError:
            diag(p, "pantalla del san recién creado")
        p.wait_for_timeout(1500)
        cap(p, "san-creado")
        cap_abajo(p, "san-creado-abajo")
    etapa("por números", por_numeros, lambda: D.pagina)
    u.cerrar_contexto(D)

    # ---- C. invitación por el enlace general (persona nueva)
    I = g.cuenta("g2a", "Marta", "Reyes", creadas=g.CREADAS)

    def invitacion():
        exige("s" in E, "no hay san por números: sin invitación")
        clave = g.clave_de(E["s"])
        pi = abrir_invitacion(I, clave)
        cap(pi, "invitacion-arriba")
        cap_abajo(pi, "invitacion-abajo")
        tocar(pi, r"^Aceptar invitación$", espera=10)
        pi.wait_for_timeout(1500)
        g.rodar(pi, -7000)   # en la app nueva la pregunta sale arriba (en la de antes, abajo: se busca)
        pi.wait_for_timeout(600)
        _r26_bajar_hasta(pi, r"¿Cuántos números quieres llevar\?")
        cap(pi, "invitacion-preguntas")
        etapa("invitación: «Uno más»", lambda: _r26_icono(pi, "Uno más", "Uno más"), lambda: pi)
        cap(pi, "invitacion-uno-mas")
        tocar(pi, r"^Seguir$", espera=10)
        esperar(pi, r"¿Cuándo prefieres cobrar\?", espera=15)
        pi.wait_for_timeout(1500)   # el botón queda apagado un momento
        cap(pi, "fecha-me-da-igual")

        def elegir():
            st, x = u.http("POST", "/rest/v1/rpc/fechas_para_pedir", {"p_clave": clave}, llave=u.ANON)
            dia = _r26_dia(x["fechas"][1]["fecha"])
            _r26_bajar_hasta(pi, rf"\b{dia}\b")
            tocar(pi, rf"^{dia}\b", espera=8)
            pi.wait_for_timeout(800)
            cap(pi, "fecha-elegida")
        etapa("invitación: elegir una fecha", elegir, lambda: pi)
        tocar(pi, r"^Aceptar invitación$", espera=10)
        for _ in range(20):
            if any(m.get("persona_id") == I.id and m.get("estado") == "activo" for m in _r26_miembros(E["s"])):
                break
            pi.wait_for_timeout(1000)
        pi.wait_for_timeout(2000)
        cap(pi, "tras-aceptar")
    etapa("invitación", invitacion, lambda: I.pagina if "s" in E else None)
    u.cerrar_contexto(I)

    # ---- D. igual para todos
    D2 = g.cuenta("g2e", "Julio", "Santana", creadas=g.CREADAS)
    I2 = g.cuenta("g2b", "Rosa", "Peña", creadas=g.CREADAS)

    def igual():
        _, san = crear(D2, "San G2 igual", False)
        u.cerrar_contexto(D2)
        pi = abrir_invitacion(I2, g.clave_de(san["id"]))
        cap(pi, "igual-invitacion-arriba")
    etapa("igual para todos", igual, lambda: I2.pagina or D2.pagina)
    u.cerrar_contexto(D2)
    u.cerrar_contexto(I2)

    print("DIAG G2 capturas: " + (", ".join(nom(c) for c in G2_CAPTURAS if c in capt) or "ninguna"), flush=True)
    print("DIAG G2 faltan: " + (", ".join(nom(c) for c in G2_CAPTURAS if c not in capt and c not in caben) or "ninguna"), flush=True)
