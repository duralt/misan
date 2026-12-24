"""Ayudas compartidas de pagos: meses, avisos, textos de WhatsApp, comprobante y el san de pagos."""
import urllib.parse
import urllib.request
from datetime import timedelta

import galeria as g
import util as u


# ------------------------------------------------------------------ ayudas para R5 a R8
MESES_LARGOS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]


def mis_avisos(r):
    st, x = r.rpc("mis_avisos", p_limite=200)
    return u.lista(x) if st < 300 else []


def armar_textos(q):
    t = " | ".join(u.leidos(q))
    for _ in range(5):
        g.rodar(q, 450)
        q.wait_for_timeout(500)
        t += " | " + " | ".join(u.leidos(q))
    g.rodar(q, -5000)
    return t


def texto_de_wa(items, k="open"):
    """(url, texto del mensaje) del primer window.open capturado."""
    url = next((i["v"] for i in items if i["k"] == k), "")
    texto = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
    return url, texto


def comprobante(r, ruido=True):
    import recorrido as RC
    pg = g.contexto(r)
    pg.goto(u.APP_URL, wait_until="load", timeout=60000)
    ruta, _ = RC.imagen(pg, "jpg", 600, 800, ruido)   # con ruido: cada comprobante es distinto (la app avisa si uno ya se usó)
    return ruta


def san_de_pagos(pref, nombre, extra=0):
    """San semanal armado y activo: organiza D (cobra la 1.ª fecha, ya pasada), P y Q (y `extra` más) pagan."""
    D = g.cuenta(pref + "d", "Dora", "Pagos", creadas=g.CREADAS)
    P = g.cuenta(pref + "p", "Pablo", "Paga", creadas=g.CREADAS)
    Q = g.cuenta(pref + "q", "Quela", "Debe", creadas=g.CREADAS)
    otros = [P, Q]
    for i in range(extra):
        otros.append(g.cuenta(pref + f"x{i}", "Rita", f"Extra{i}", creadas=g.CREADAS))
    for k, r in enumerate([D] + otros):
        g.cuenta_de_cobro(r, "Banco Popular", f"78012345{k:02d}")
    n = 1 + len(otros)
    s = g.crear_san(D, nombre, cuota=1000, cupo=n)
    f0 = g.hoy() - timedelta(days=14)
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
    for i, r in enumerate(otros, start=2):
        gente.append({"nombre": f"{r.nombre} {r.apellido}", "telefono": r.telefono, "numeros": 1, "cobros": [{"n": i, "numeros": 1, "pedido": True}]})
    g.armar(D, s, g.fechas_semanales(f0, n), gente)
    for r in otros:
        g.aceptar(s, r)
    st, x = D.rpc("activar_san", p_san=s)
    if st >= 300:
        D.rpc("sortear_reparto", p_san=s)
        D.rpc("activar_san", p_san=s)
    for r in [D] + otros:
        r.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    fch = g.sdb(f"fechas?san_id=eq.{s}&select=id,n,fecha&order=n")
    mid = {r.letra: g.miembro_de(s, r) for r in [D] + otros}
    return {"D": D, "P": P, "Q": Q, "otros": otros, "s": s, "nombre": nombre, "fch": fch, "mid": mid}
