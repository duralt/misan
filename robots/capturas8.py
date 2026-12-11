#!/usr/bin/env python3
"""10 capturas de la 0.33.1 para la crítica (webkit, iPhone, datos inventados). Marca: `robots/MODO_CAPTURAS8`."""
import os
import re
import sys
from datetime import timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import galeria as g  # noqa: E402
import util as u  # noqa: E402
import aceptacion as A  # noqa: E402
from util import tocar, hay  # noqa: E402


def pasos_numeros():
    R = g.cuenta("c8a", "Rosa", "Ocho", creadas=g.CREADAS)
    p = g.abrir(R)
    A.iniciar_nuevo(p)
    for _ in range(30):
        t = A.pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            continue
        if t.startswith("¿Cómo se decide"):
            g.foto(p, "orden-sin-elegir", "Paso a paso por números: «¿Cómo se decide quién cobra primero?» sin elegir", "Nuevo san → … → orden", abajo=False)
            tocar(p, r"^Yo pongo las fechas", espera=8)
            p.wait_for_timeout(1800)
            g.foto(p, "maximo-a-mano", "Máximo por persona con «Yo pongo las fechas» («Sin tope» / «Pongo un máximo»)", "orden → Yo pongo las fechas", abajo=False)
            return
        A.responder(p, t, "San C8", True, a_mano=True)
        p.wait_for_timeout(1500)
    raise RuntimeError("no se llegó a la pregunta del orden")


def excel():
    R = g.cuenta("c8e", "Rosa", "Excel", creadas=g.CREADAS)
    Pe = g.cuenta("c8p", "Pedro", "Rosario", creadas=g.CREADAS)

    def revision(p):
        g.foto(p, "revisa-lo-que-leimos", "«Revisa lo que leímos» con la lista inventada", "Excel → Elegir mi archivo", abajo=False)

    def resumen(p):
        for _ in range(8):
            if hay(p, r"llev(a|an) 2 números|cobra(n)? en 2 fechas"):
                break
            g.rodar(p, 400)
            p.wait_for_timeout(600)
        g.foto(p, "asi-queda-aviso", "«Así queda tu san» con el aviso de quienes llevan 2 números", "Excel → Sí, soy esta fila → … → resumen", abajo=False)

    p = A.flujo_excel(R, {"revision": revision, "resumen": resumen})
    p.wait_for_timeout(2500)
    sid = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=id,nombre&order=creado.desc")[0]
    nombre = sid["nombre"]
    sid = sid["id"]
    # 05 Armar con la tarjeta (se toma antes que Invitaciones para no gastar la página; Invitaciones queda en p)
    # 06 Invitaciones
    g.foto(p, "invitaciones-4-filas", "«Invitaciones» del san de Excel (4 filas, los dos botones)", "Excel → … → Crear san", abajo=False)
    ms = A.miembros_de(sid)
    cods = A.codigos_de(sid)
    pedro = next(m for m in ms if m["nombre"].startswith("Pedro"))
    q = A.ir_a_armar(R, nombre)
    for _ in range(10):
        if g.opt(q, r"Pedro R\.", 2):
            break
        g.rodar(q, 450)
        q.wait_for_timeout(500)
    q.wait_for_timeout(1500)
    g.foto(q, "armar-tarjeta-2-numeros", "Armar: fecha desplegada con la tarjeta «1 de sus 2 números»", "Armar → fecha de Pedro", abajo=False)
    # 07 invitación y 08 tarjeta del san
    pi = A.entrar_con_enlace(Pe, cods[pedro["id"]])
    g.foto(pi, "invitacion-2-turnos", "La invitación que ve la persona de 2 turnos antes de aceptar", "enlace personal", abajo=False)
    tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(4000)
    ps = g.a_san(Pe, nombre)
    tocar(ps, r"^Cobros$", espera=6)
    ps.wait_for_timeout(2000)
    g.foto(ps, "san-2-turnos", "San de la persona de 2 turnos ya aceptada: la ronda con «Tú» y «Tus turnos»", "Sanes → el san → Cobros", abajo=False)
    # 09 pedir salir (san activo)
    for k_, m_ in enumerate(x for x in ms if x["id"] in cods and x["id"] != pedro["id"]):
        cx = g.cuenta(f"c8x{k_}", m_["nombre"].split()[0], "Extra", creadas=g.CREADAS)
        cx.rpc("aceptar_invitacion", p_codigo=cods[m_["id"]])
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    R.rpc("elegir_forma_de_cobro", p_san=sid, p_forma="transferencia")
    R.rpc("activar_san", p_san=sid)
    ps = g.a_san(Pe, nombre)
    tocar(ps, r"^Más opciones$", espera=8)
    ps.wait_for_timeout(1500)
    tocar(ps, r"^Pedir salir del san", espera=6)
    ps.wait_for_timeout(1800)
    g.foto(ps, "pedir-salir", "Confirmación de «Pedir salir del san» de la persona de 2 turnos", "Más opciones → Pedir salir del san", abajo=False)


def sorteo_tope():
    R = g.cuenta("c8s", "Rosa", "Sorteo", creadas=g.CREADAS)
    s = g.crear_san(R, "San C8 sorteo", modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=2, orden="sorteo_app", entran_solos=False,
                    medios=False, mis_numeros=1, primer_pago=(g.hoy() + timedelta(days=21)).isoformat(), cuota=1000)
    R.rpc("invitar", p_san=s, p_nombre="Marisol Prueba", p_telefono="8095550111", p_numeros=1)
    q = A.ir_a_armar(R, "San C8 sorteo")
    tocar(q, r"Marisol", espera=8)
    q.wait_for_timeout(2000)
    for _ in range(2):
        g.opt(q, r"^Agregar un número$", 3)
        q.wait_for_timeout(800)
    g.foto(q, "hoja-tope-sorteo", "Hoja de una persona en un san con sorteo al llegar al tope (aviso, sin interruptor)", "Armar → tocar a Marisol → Agregar un número", abajo=False)


def correr(G=None):
    for nombre, fn in (("pasos", pasos_numeros), ("excel", excel), ("sorteo", sorteo_tope)):
        g.T(nombre, fn)
