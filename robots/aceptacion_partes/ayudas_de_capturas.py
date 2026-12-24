"""Ayudas compartidas: fechas, entrar con enlace y capturas en PNG."""
import re

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import pant
from aceptacion_partes.asistente import veo
from aceptacion_partes.ayudas_de_pagos import MESES, MESES_LARGOS


# ------------------------------------------------------------------ R13: persona con DOS turnos acepta y paga
def fecha_en(texto, iso):
    d, m = int(iso[8:10]), int(iso[5:7])
    return re.search(rf"\b{d} de {MESES_LARGOS[m - 1]}\b|\b{d} {MESES[m - 1]}", texto, re.I) is not None


def entrar_con_enlace(cuenta, cod, doble=False):
    pi = g.contexto(cuenta)
    cuenta.pagina = pi
    u.abrir_app(cuenta, "#/u/" + cod)
    veo(pi, r"te invitó|te invita a su san|[Ii]nvitación", "la invitada debe ver la tarjeta del san", espera=20)
    pi.wait_for_timeout(2500)
    return pi


def volcar_png(nombre, pagina):
    """Imprime la captura (390×844, sin escala) en base64 en el registro, en trozos, para reconstruirla fuera."""
    import base64
    import time as _t
    b = base64.b64encode(pagina.screenshot(scale="css")).decode()

    def emitir(linea):
        for _ in range(200):
            try:
                print(linea, flush=True)
                return
            except BlockingIOError:
                _t.sleep(0.2)
    for k in range(0, len(b), 3000):
        emitir(f"IMG|{nombre}|{k // 3000}|{b[k:k + 3000]}")
        _t.sleep(0.03)
    emitir(f"IMG|{nombre}|FIN|{len(b)}")


def captura_t37(p, pantalla, tema="claro"):
    """Captura para la revisión visual de las pantallas del teléfono de la 0.37.0: `t37-<pantalla>-<claro|oscuro>`, a 360×800 y
    sin escala (con `volcar_png`, al registro). Cambia el tamaño de la página (y, en «oscuro», la apariencia del navegador) y
    LO DEVUELVE todo a como estaba. Una captura que falla NUNCA hace fallar el recorrido: avisa en el registro y sigue."""
    nombre = f"t37-{pantalla}-{tema}"
    tam = claro_antes = None
    try:
        tam = p.viewport_size
        claro_antes = not p.evaluate("() => window.matchMedia('(prefers-color-scheme: dark)').matches")
    except Exception:
        pass
    try:
        p.set_viewport_size({"width": 360, "height": 800})
        if tema == "oscuro":
            p.emulate_media(color_scheme="dark")
        p.wait_for_timeout(1500)
        g.estable(p, 4)
        volcar_png(nombre, p)
        print(f"DIAG captura {nombre}", flush=True)
    except Exception as ex:
        print(f"DIAG captura {nombre} NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)
    finally:
        try:
            if tema == "oscuro":
                p.emulate_media(color_scheme="light" if claro_antes in (None, True) else "dark")
            p.set_viewport_size(tam or {"width": 390, "height": 844})
            p.wait_for_timeout(800)
        except Exception as ex:
            print(f"DIAG captura {nombre}: no se pudo devolver el tamaño o el tema ({u.limpio(ex)[:80]})", flush=True)


def captura_pagos_te_enviaron(cuenta):
    """Pagos de quien cobra con un pago por revisar («Te enviaron» + «Revisar»), en una página aparte que se cierra al final.
    Nunca falla el recorrido. Devuelve la página nueva de `cuenta` (la de antes se cierra al abrirla), en Inicio."""
    try:
        pq = g.abrir(cuenta)
        tocar(pq, r"^Pagos$", espera=8)
        pq.wait_for_timeout(2500)
        if hay(pq, r"Revisar el pago de"):
            captura_t37(pq, "pagos-te-enviaron", "claro")
        else:
            print("DIAG captura t37-pagos-te-enviaron-claro NO salió: Pagos no muestra «Revisar el pago de …»: " + pant(pq, 240), flush=True)
    except Exception as ex:
        print(f"DIAG captura t37-pagos-te-enviaron-claro NO salió (el recorrido sigue): {u.limpio(ex)[:90]}", flush=True)
    return g.abrir(cuenta)   # página limpia en Inicio, como la deja el recorrido
