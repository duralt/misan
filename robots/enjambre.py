#!/usr/bin/env python3
"""Enjambre de robots (primera entrega): rondas `dueno` y `travieso` sobre crear san y agregar/editar personas.

Un robot que organiza hace lo que haría Alexis y, en cada botón de acción, repite la acción con una travesura
(doble toque, Enter y botón, atrás, recargar, sin red, texto raro). Un hallazgo NO se arregla aquí: se reporta.
Solo cuentas inventadas prueba-<corrida>-x@misan.test, creadas y borradas aquí.
"""
import os
import re
import sys
import time

import util as u
from util import ok, fallo, Corte, http, lista, tocar, escribir, esperar, hay
from util import abrir_app

IGNORO = ("404 (Failed to load resource)", "Failed to load resource con 404",
          "sin red: Failed to load resource / Failed to fetch / ERR_ (solo mientras la red está cortada a propósito)",
          "400 al escribir un nombre demasiado largo (regla del servidor)")
RONDA = os.environ.get("RONDA", "todas")
ACC = {"n": 0, "bien": 0, "novis": 0}
HALL = {}          # línea sin ×N -> veces
ORDEN = []
GRAV = {"alta": 0, "media": 0, "baja": 0}
CAPT = [0]


def hallazgo(grav, ronda, pantalla, accion, esperaba, paso, captura):
    clave = f"{grav} | {ronda} | {pantalla} | {accion} | esperaba: {esperaba} | pasó: {u.limpio(paso)[:160]}"
    if clave in HALL:
        HALL[clave][0] += 1
        return
    HALL[clave] = [1, captura]
    ORDEN.append(clave)
    GRAV[grav] += 1


def captura(p, nombre):
    CAPT[0] += 1
    f = f"enjambre-{CAPT[0]:03d}-{re.sub(r'[^a-z0-9]+', '-', nombre.lower()).strip('-')[:36]}.png"
    try:
        p.screenshot(path=os.path.join(u.SALIDA, f))
    except Exception:
        pass
    return f"{u.NAVEGADOR}/{f}"


def donde(p):
    """Qué pantalla es: lista de etiquetas según lo que la semántica deja leer."""
    t = u.leidos(p)
    junto = " | ".join(t)
    e = set()
    if len(t) < 3:
        e.add("blanco")
    if re.search(r"Hola, ", junto):
        e.add("inicio")
    if "Enviarme el código" in junto:
        e.add("entrar")
    if "Armar el san" in junto:
        e.add("armar")
    if re.search(r"Paso \d de 3", junto):
        e.add("asistente")
    if "Empezar el san" in junto and "Armar el san" not in junto:
        e.add("san")
    if "¿Cómo vas a llenar tu san?" in junto:
        e.add("llenar")
    if "Invita con el enlace" in junto:
        e.add("invita-enlace")
    if "Invita a quienes tienen la app" in junto:
        e.add("invita-app")
    if re.search(r"Agregar y poner otra", junto):
        e.add("hoja-agregar")
    if re.search(r"Quitar del san", junto):
        e.add("hoja-persona")
    m = re.search(r".{0,50}(No se pudo cargar|Parece que algo falló).{0,60}", junto)
    if m:
        e.add("error")
        e.add("txt:" + m.group(0))
    return e, junto


def malos(robot):
    """Errores del navegador que cuentan (se ignoran los 404 y los de red cortada a propósito)."""
    sal = []
    for x in robot.errores:
        if "404" in x or re.search(r"Failed to fetch|ERR_INTERNET|ERR_NETWORK|Failed to load resource", x):
            continue
        sal.append(x)
    robot.errores = []
    return sal


def revisar(p, robot, ronda, pantalla, accion, esperada, texto_esperaba, espera=3.5):
    """Mira la pantalla después de una acción. `esperada`: etiquetas aceptables. Devuelve las etiquetas."""
    p.wait_for_timeout(int(espera * 1000))
    e, junto = donde(p)
    ACC["n"] += 1
    mal = False
    if esperada == "*":
        esperada = [x for x in e if x not in ("blanco", "entrar", "inicio", "error")] or ["otra"]
        e.add("otra")
    sinred = "sinred" in accion or "red cortada" in accion
    if sinred and "No hay conexión" in junto:
        e.discard("error")   # lo esperado: misma pantalla y el texto «No hay conexión»
    if sinred and "error" in e:
        # una sola línea para todas las acciones sin red mientras la app siga mostrando la franja
        hallazgo("media", ronda, "varias pantallas", "cualquier acción sin red (agrupado)",
                 "misma pantalla + texto «No hay conexión», sin franja de reporte",
                 "sale la franja «Parece que algo falló. ¿Quieres reportarlo?»", captura(p, "franja-sinred"))
        e.discard("error")
    if "recargar" in accion and "inicio" in e and not (e & set(esperada)):
        hallazgo("baja", ronda, "varias pantallas", "recargar la página a mitad de cualquier acción (agrupado)",
                 "seguir en la misma pantalla", "vuelve a Inicio (lo arregla la 0.22.10)", captura(p, "recarga-inicio"))
        ACC["bien"] += 1
        return e
    if not (e & set(esperada)):
        grav = "alta" if e & {"inicio", "entrar", "blanco"} else "media"
        if "recargar" in accion and "inicio" in e:
            grav = "baja"   # recargar la página siempre vuelve a Inicio: es como está hecha la app, se anota aparte
        hallazgo(grav, ronda, pantalla, accion, texto_esperaba, f"quedó en {sorted(e) or ['otra pantalla']}: {junto[:90]}",
                 captura(p, "hallazgo-" + accion))
        mal = True
    if "error" in e:
        cerrar_franja(p)
        txt = next((x[4:] for x in e if x.startswith("txt:")), "")
        hallazgo("media", ronda, pantalla, accion, texto_esperaba, "sale un error visible: " + txt, captura(p, "error-" + accion))
        mal = True
    if re.search(r"\bnull\b|Instance of|\{[^}]*\}|/rest/v1/", junto):
        hallazgo("media", ronda, pantalla, accion, "sin texto técnico", "texto crudo: " + junto[:80], captura(p, "crudo-" + accion))
        mal = True
    for x in malos(robot):
        hallazgo("media", ronda, pantalla, accion, "sin errores del navegador", x[:140], captura(p, "consola-" + accion))
        mal = True
    if not mal:
        ACC["bien"] += 1
    return e


def sdb(ruta):
    st, r = http("GET", "/rest/v1/" + ruta, llave=u.SERVICIO)
    return lista(r) if st < 300 else []


def nuevo_robot(letra, nombre, creadas):
    r = u.Robot(letra, nombre)
    u.crear_cuenta(r)
    creadas.append(r)
    return r


# ---------------------------------------------------------------- travesuras
TRAVESURAS = ("ninguna", "doble", "enter", "atras", "recargar", "sinred")


def cerrar_franja(p):
    """Cierra la franja «Parece que algo falló» que haya quedado de antes (con «No»): no es un hallazgo nuevo."""
    try:
        if "Parece que algo falló" in " | ".join(u.leidos(p)):
            tocar(p, r"^No$", espera=3)
            p.wait_for_timeout(500)
    except Exception:
        pass


def accionar(p, robot, travesura, patron, previo=None):
    """Toca el botón `patron` con la travesura. `previo`: función que se llama antes (p. ej. teclear)."""
    cerrar_franja(p)
    if travesura == "doble":
        tocar(p, patron, doble=True)
    elif travesura == "enter":
        p.keyboard.press("Enter")
        try:
            tocar(p, patron, espera=3)
        except AssertionError:
            pass   # el Enter ya hizo la acción y el botón desapareció
    elif travesura == "atras":
        tocar(p, patron)
        try:
            p.go_back(timeout=5000)
        except Exception:
            pass
    elif travesura == "recargar":
        tocar(p, patron)
        try:
            p.reload(wait_until="commit", timeout=8000)
        except Exception:
            pass
        try:
            u.listo(p, 40)
        except AssertionError:
            pass
    elif travesura == "sinred":
        robot.contexto.set_offline(True)
        tocar(p, patron)
        p.wait_for_timeout(2500)
        robot.contexto.set_offline(False)
    else:
        tocar(p, patron)


# ---------------------------------------------------------------- crear san
def escribir_libre(p, etiqueta, texto):
    """Escribe sin exigir que el campo se quede con todo (los campos cortan en 60)."""
    c = p.get_by_role("textbox", name=re.compile(etiqueta))
    c.first.click(force=True)
    p.wait_for_timeout(400)
    p.keyboard.press("Control+A")
    p.keyboard.insert_text(texto)
    p.wait_for_timeout(500)


def crear_san_ui(nav, robot, nombre, travesura, ronda="dueno/travieso", llenar="agrego"):
    p = u.abrir_contexto(nav, robot)
    abrir_app(robot)
    esperar(p, rf"Hola, {robot.nombre}")
    tocar(p, r"^Nuevo san$")
    tocar(p, r"Crear un san")
    p.wait_for_timeout(1500)
    escribir_libre(p, r"Nombre del san", nombre)
    escribir(p, r"Cuota en RD", "1000")
    for _ in range(8):
        tocar(p, r"^Menos$")
        p.wait_for_timeout(150)
    p.wait_for_timeout(800)
    accion = f"crear san ({travesura})"
    vacio = not nombre.strip()
    for _ in range(4):
        if p.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
            break
        try:
            tocar(p, r"^Seguir$", espera=5)
        except AssertionError:
            pass
        p.wait_for_timeout(1000)
    if vacio:
        revisar(p, robot, ronda, "Nuevo san (paso 1)", accion + " nombre solo espacios", ["asistente"],
                "no avanza ni crea el san")
        return p
    if travesura == "enter" and p.get_by_role("button", name=re.compile(r"^Crear san$")).count() == 0:
        pass   # el Enter ya creó el san
    else:
        accionar(p, robot, travesura, r"^Crear san$")
    if travesura == "sinred":
        p.wait_for_timeout(1500)
        revisar(p, robot, ronda, "Nuevo san (paso 3)", accion + " (red cortada)", ["asistente", "armar"], "error claro y seguir en el asistente")
        if "armar" not in donde(p)[0]:
            try:
                tocar(p, r"^Crear san$", espera=5)
            except AssertionError:
                pass
    if travesura not in ("atras", "recargar"):
        p.wait_for_timeout(2500)
        if "llenar" in donde(p)[0] and llenar:   # desde la 0.25.0 sale «¿Cómo vas a llenar tu san?»
            tocar(p, r"^Las agrego yo" if llenar == "agrego" else r"^Con un enlace", espera=8)
            p.wait_for_timeout(1500)
    if llenar is None:
        revisar(p, robot, ronda, "Nuevo san → ¿Cómo vas a llenar?", accion, ["llenar"] if travesura not in ("atras", "recargar") else ["llenar", "armar", "san", "asistente"],
                "llega a «¿Cómo vas a llenar tu san?»", espera=3)
        return p
    e = revisar(p, robot, ronda, "Nuevo san → Armar", accion, ["armar", "san", "asistente", "llenar"] if travesura in ("atras", "recargar") else ["armar"],
                "llega a «Armar el san»", espera=5)
    return p


def contar_sanes(robot, nombre):
    from urllib.parse import quote
    return len(sdb(f"sanes?organizadora_id=eq.{robot.id}&select=id&nombre=eq.{quote(nombre)}"))


def ronda_crear(nav, robot):
    print("-- crear san", flush=True)
    for i, t in enumerate(TRAVESURAS):
        nombre = f"Enjambre {u.CORRIDA[:3]}{i}"
        try:
            crear_san_ui(nav, robot, nombre, t)
        except Exception as ex:
            ACC["n"] += 1
            hallazgo("media", "dueno/travieso", "Nuevo san", f"crear san ({t})", "poder terminar", f"{type(ex).__name__}: {str(ex)[:120]}",
                     captura(robot.pagina, "crear-" + t) if robot.pagina else "-")
        n = contar_sanes(robot, nombre)
        ACC["n"] += 1
        if n > 1:
            hallazgo("alta", "dueno/travieso", "Nuevo san", f"crear san ({t})", "un solo san", f"{n} sanes con el mismo nombre (base)", "-")
        elif n == 1 or t == "atras":
            ACC["bien"] += 1
        else:
            hallazgo("media", "dueno/travieso", "Nuevo san", f"crear san ({t})", "el san se crea", "no quedó ningún san (base)", "-")
    for etiqueta, nombre in (("70 letras", "Z" * 70), ("emoji", "🎉🏠💸 San Emoji 🎉"), ("solo espacios", "     ")):
        try:
            crear_san_ui(nav, robot, nombre, "ninguna" if etiqueta != "solo espacios" else "ninguna")
        except Exception as ex:
            ACC["n"] += 1
            hallazgo("media", "dueno/travieso", "Nuevo san", f"crear san (texto: {etiqueta})", "poder terminar", f"{type(ex).__name__}: {str(ex)[:120]}", "-")
    sp = sdb(f"sanes?organizadora_id=eq.{robot.id}&select=nombre")
    ACC["n"] += 1
    if any(not s["nombre"].strip() for s in sp):
        hallazgo("alta", "dueno/travieso", "Nuevo san", "crear san (texto: solo espacios)", "no se crea", "se creó un san con nombre vacío (base)", "-")
    else:
        ACC["bien"] += 1


# ---------------------------------------------------------------- agregar / editar personas en Armar
def ir_a_armar(nav, robot, nombre_san):
    p = u.abrir_contexto(nav, robot)
    abrir_app(robot)
    esperar(p, rf"Hola, {robot.nombre}")
    tocar(p, re.escape(nombre_san), espera=20)
    p.wait_for_timeout(1500)
    for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
        try:
            tocar(p, patron, espera=6)
            break
        except AssertionError:
            continue
    esperar(p, r"Armar el san", espera=25)
    p.wait_for_timeout(1200)
    return p


def quedan(p):
    t = " | ".join(u.leidos(p))
    m = re.search(r"Quedan (\d+) de (\d+)", t)
    if m:
        return int(m.group(1))
    return 0 if "Cuadra" in t else None


def abrir_hoja_agregar(p):
    tocar(p, r"^Agregar persona$", espera=15)
    esperar(p, r"Agregar y poner otra", espera=15)
    p.wait_for_timeout(600)


def agregar_ui(nav, robot, p, nombre, travesura, ronda="dueno/travieso"):
    """Agrega una persona (sin teléfono) con la travesura. Devuelve la página."""
    antes = quedan(p)
    abrir_hoja_agregar(p)
    esp = ["armar"] + (["san"] if travesura == "atras" else [])
    if nombre.strip() == "":
        escribir_libre(p, r"^Nombre$", nombre)
        accion = f"agregar persona ({travesura}) con nombre solo espacios"
        accionar(p, robot, "ninguna", r"^Agregar$") if False else None
        # el botón debe estar apagado: tocarlo no hace nada
        try:
            tocar(p, r"^Agregar$", espera=3)
        except AssertionError:
            pass
        e = revisar(p, robot, ronda, "Armar → Agregar persona", accion, ["armar", "hoja-agregar"], "no se agrega a nadie")
        despues = quedan(p) if "armar" in e else antes
        ACC["n"] += 1
        if antes is not None and despues is not None and despues != antes:
            hallazgo("alta", ronda, "Armar → Agregar persona", accion, "no se agrega a nadie", f"quedan {antes} → {despues}", "-")
        else:
            ACC["bien"] += 1
        return p
    escribir_libre(p, r"^Nombre$", nombre)
    accion = f"agregar persona ({travesura})"
    accionar(p, robot, travesura, r"^Agregar$")
    e = revisar(p, robot, ronda, "Armar → Agregar persona", accion, esp, "la hoja se cierra y sigue en «Armar el san»", espera=4)
    if "armar" in e:
        despues = quedan(p)
        ACC["n"] += 1
        if antes is not None and despues is not None:
            if antes - despues > 1:
                hallazgo("alta", ronda, "Armar → Agregar persona", accion, "una sola persona", f"quedan {antes} → {despues}: se agregaron {antes - despues}", captura(p, "dup-" + travesura))
            elif antes == despues and travesura != "recargar":
                hallazgo("media", ronda, "Armar → Agregar persona", accion, "la persona se agrega", f"quedan {antes} → {despues}", captura(p, "no-agrego-" + travesura))
            else:
                ACC["bien"] += 1
        else:
            ACC["bien"] += 1
    return p


def volver_a_armar(nav, robot, p, nombre_san):
    e, _ = donde(p)
    if "armar" in e and not (e & {"hoja-agregar", "hoja-persona"}):
        return p
    return ir_a_armar(nav, robot, nombre_san)


def ronda_personas(nav, robot):
    print("-- agregar y editar personas", flush=True)
    st, san = robot.rpc("crear_san", p={"nombre": f"Personas {u.CORRIDA[:4]}", "modalidad": "igual", "frecuencia": "semanal",
                                         "dias": u.dia_de(u.pn.fecha_en(30)), "cuota": 1000, "cupo": 20, "primer_pago": u.pn.fecha_en(30),
                                         "mis_numeros": 1, "entran_solos": True})
    if st >= 300:
        fallo("enjambre: crear el san de personas", f"{st} {u.msg(san)}")
        raise Corte("sin san")
    nombre_san = f"Personas {u.CORRIDA[:4]}"
    p = ir_a_armar(nav, robot, nombre_san)
    # primero la que encontró Alexis: «agregar una persona» con cada travesura
    casos = [(t, f"Pedro {t.capitalize()} Robot") for t in TRAVESURAS]
    casos += [("ninguna", "Nombre " + "larguísimo " * 8), ("ninguna", "Emoji 🎉🏠 Robot"), ("ninguna", "   ")]
    for t, nombre in casos:
        try:
            p = volver_a_armar(nav, robot, p, nombre_san)
            p = agregar_ui(nav, robot, p, nombre, t)
        except Exception as ex:
            ACC["n"] += 1
            hallazgo("media", "dueno/travieso", "Armar → Agregar persona", f"agregar persona ({t})", "poder terminar",
                     f"{type(ex).__name__}: {str(ex)[:120]}", captura(robot.pagina, "agregar-" + t) if robot.pagina else "-")
            try:
                p = ir_a_armar(nav, robot, nombre_san)
            except Exception:
                pass
        robot.pagina = p
    # editar y quitar: se abre la hoja de una persona y se usa «Guardar» y «Quitar del san» con travesuras
    for t in ("ninguna", "doble", "atras", "recargar", "sinred"):
        for boton, etiqueta in ((r"^Guardar$", "guardar persona"), (r"^Quitar del san$", "quitar persona")):
            try:
                p = volver_a_armar(nav, robot, p, nombre_san)
                robot.pagina = p
                antes = quedan(p)
                fila = p.get_by_text(re.compile(r"Pedro \w+ Robot")).first
                if fila.count() == 0:
                    ACC["novis"] += 1
                    continue
                fila.click(force=True)
                esperar(p, r"Quitar del san", espera=10)
                accion = f"{etiqueta} ({t})"
                accionar(p, robot, t, boton)
                e = revisar(p, robot, "dueno/travieso", "Armar → hoja de la persona", accion,
                            ["armar", "san"] if t == "atras" else ["armar"], "la hoja se cierra y sigue en «Armar el san»", espera=4)
                if "armar" in e and "quitar" in etiqueta:
                    despues = quedan(p)
                    ACC["n"] += 1
                    if antes is not None and despues is not None and despues - antes > 1:
                        hallazgo("alta", "dueno/travieso", "Armar → hoja de la persona", accion, "se quita una persona",
                                 f"quedan {antes} → {despues}", "-")
                    else:
                        ACC["bien"] += 1
            except Exception as ex:
                ACC["n"] += 1
                hallazgo("media", "dueno/travieso", "Armar → hoja de la persona", f"{etiqueta} ({t})", "poder terminar",
                         f"{type(ex).__name__}: {str(ex)[:120]}", captura(robot.pagina, "editar-" + t) if robot.pagina else "-")
                try:
                    p = ir_a_armar(nav, robot, nombre_san)
                except Exception:
                    pass


def main():
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno (URL o llaves)")
        print("RESULTADO: 0 acciones, 0 bien, 1 hallazgos (1/0/0), 0 no visibles")
        return 1
    from playwright.sync_api import sync_playwright
    creadas = []
    t0 = time.time()
    print(f"corrida {u.CORRIDA} navegador {u.NAVEGADOR} ronda {RONDA}", flush=True)
    print("ignoro: " + "; ".join(IGNORO), flush=True)
    try:
        import urllib.request
        with urllib.request.urlopen(u.APP_URL + "ahora.json", timeout=20) as r:
            print("versión publicada (ahora.json): " + u.limpio(r.read().decode()[:160]), flush=True)
    except Exception as ex:
        print("versión publicada: no se pudo leer ahora.json " + u.limpio(ex), flush=True)
    sucio = False
    try:
        a = nuevo_robot("x", "Dora", creadas)
        b = nuevo_robot("y", "Dario", creadas)
        ok("cuentas de prueba creadas")
        with sync_playwright() as pw:
            nav = u.lanzar(pw)
            try:
                import enjambre2 as E2
                E2.instalar(sys.modules[__name__])
                rondas = [("crear", lambda: ronda_crear(nav, a), a), ("personas", lambda: ronda_personas(nav, b), b),
                          ("dueno", lambda: E2.ronda_dueno(nav, creadas), None),
                          ("miembros", lambda: E2.ronda_miembros(nav, creadas), None),
                          ("explorador", lambda: E2.ronda_explorador(nav, creadas), None),
                          ("dinero", lambda: E2.ronda_dinero(nav, creadas), None),
                          ("webkit", lambda: E2.ronda_webkit(nav, creadas), None),
                          ("confirmaciones", lambda: E2.ronda_confirmaciones(nav, creadas), None),
                          ("recordar", lambda: E2.ronda_recordar(nav, creadas), None),
                          ("recarga", lambda: E2.ronda_recarga(nav, creadas), None),
                          ("nuevo", lambda: E2.ronda_nuevo(nav, creadas), None)]
                for nombre, f, r in rondas:
                    if nombre in ("dinero", "webkit", "confirmaciones", "recordar", "recarga", "nuevo") and RONDA != nombre:
                        continue
                    if RONDA not in ("todas", nombre) and not (RONDA == "travieso" and nombre in ("crear", "personas")):
                        continue
                    print(f"== ronda {nombre}", flush=True)
                    try:
                        f()
                    except Corte:
                        print(f"      (se corta {nombre})", flush=True)
                    except Exception as ex:
                        fallo(f"ronda {nombre}", f"{type(ex).__name__} {ex}")
                    finally:
                        for x in creadas:
                            u.cerrar_contexto(x)
            finally:
                nav.close()
    except Exception as ex:
        fallo("preparación", f"{type(ex).__name__} {ex}")
    finally:
        sucio = u.limpiar(creadas)
    for k in ORDEN:
        n, cap = HALL[k]
        print(f"HALLAZGO {k} | captura: {cap}" + (f" ×{n}" if n > 1 else ""), flush=True)
    print(f"tardó {int(time.time() - t0)} s", flush=True)
    print(f"RESULTADO: {ACC['n']} acciones, {ACC['bien']} bien, {sum(GRAV.values())} hallazgos "
          f"({GRAV['alta']}/{GRAV['media']}/{GRAV['baja']}), {ACC['novis']} no visibles", flush=True)
    return 1 if (GRAV["alta"] or sucio) else 0


if __name__ == "__main__":
    sys.exit(main())
