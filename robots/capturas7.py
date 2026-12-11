#!/usr/bin/env python3
"""Capturas para la crítica de diseño de lo nuevo de la 0.33.0 (webkit, iPhone 390x844, datos inventados).
Se corre con el flujo de la galería: si existe `robots/MODO_CAPTURAS7`, `galeria.py` llama a `correr()` (sin la siembra grande)."""
import os
import re
import sys
from datetime import timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import galeria as g  # noqa: E402
import util as u  # noqa: E402
import aceptacion as A  # noqa: E402
from util import tocar, esperar, hay  # noqa: E402


def tramos(p, nombre, desc, como, tope=5):
    """Una captura por tramo de la pantalla (baja hasta que ya no se mueve)."""
    prev = None
    for k in range(tope):
        g.estable(p, 4)
        img = p.screenshot()
        if prev is not None and img == prev:
            break
        g.foto(p, f"{nombre}-{k + 1}" if tope > 1 else nombre, f"{desc} (tramo {k + 1})", como, abajo=False)
        prev = img
        g.rodar(p, 600)
        p.wait_for_timeout(800)
    g.rodar(p, -6000)
    p.wait_for_timeout(500)


def texto(desc, t):
    g.INDICE.append(f"TEXTO — {desc} — «{t}»")


# ---------------------------------------------------------------- 1 y 2: paso a paso por números
def paso_a_paso_numeros():
    R = g.cuenta("c7a", "Rosa", "Siete", creadas=g.CREADAS)
    p = g.abrir(R)
    A.iniciar_nuevo(p)
    visto = set()
    orden_hecho = False
    for _ in range(40):
        t = A.pregunta_actual(p)
        if t is None:
            p.wait_for_timeout(1500)
            t = A.pregunta_actual(p)
            if t is None:
                raise RuntimeError("no se reconoce la pregunta: " + A.leido(p))
        sin_tope = hay(p, r"^Sin tope")
        clave = (t, sin_tope)
        slug = re.sub(r"[^a-z]+", "-", re.sub(r"[¿?áéíóú]", lambda m: {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u"}.get(m.group(0), ""), t.lower())).strip("-")[:28]
        if t.startswith("Así queda"):
            tramos(p, "nuevo-asi-queda-numeros", "«Así queda tu san» (por números, fechas a mano)", "paso a paso por números → … → resumen")
            break
        if clave not in visto:
            visto.add(clave)
            g.foto(p, f"nuevo-{slug}" + ("-a-mano" if sin_tope else ""), f"Paso a paso: «{t}»" + (" (con fechas a mano: «Sin tope»)" if sin_tope else ""), "Nuevo san → Crear un san → … (por números)", abajo=False)
        if t.startswith("¿Cómo se decide") and not orden_hecho:
            orden_hecho = True
            tocar(p, r"^Que lo sortee la app", espera=8)
            p.wait_for_timeout(1500)
            t2 = A.pregunta_actual(p) or "?"
            g.foto(p, "nuevo-tras-sorteo", f"Tras elegir «Que lo sortee la app» sale: «{t2}»", "orden → Que lo sortee la app", abajo=False)
            tocar(p, r"^Volver$", espera=6)
            p.wait_for_timeout(1500)
            g.foto(p, "nuevo-orden-sorteo-elegido", "Orden con «Que lo sortee la app» ya elegida", "orden → sorteo → Volver", abajo=False)
            tocar(p, r"^Yo pongo las fechas", espera=8)
            p.wait_for_timeout(1500)
            t3 = A.pregunta_actual(p) or "?"
            g.foto(p, "nuevo-tras-a-mano", f"Tras elegir «Yo pongo las fechas» sale: «{t3}»", "orden → Yo pongo las fechas", abajo=False)
            if g.opt(p, r"^Pongo un máximo", 4):
                p.wait_for_timeout(1200)
                g.foto(p, "nuevo-maximo-con-tope", "Con fechas a mano, «Pongo un máximo»: aparece el contador", "orden → a mano → Pongo un máximo", abajo=False)
            tocar(p, r"^Volver$", espera=6)
            p.wait_for_timeout(1500)
            g.foto(p, "nuevo-orden-a-mano-elegido", "Orden con «Yo pongo las fechas» ya elegida", "orden → a mano → Volver", abajo=False)
            tocar(p, r"^Yo pongo las fechas", espera=8)
            p.wait_for_timeout(1500)
            continue
        A.responder(p, t, "San C7", True, a_mano=True)
        p.wait_for_timeout(1500)


# ---------------------------------------------------------------- 3 a 10: el camino de Excel
def excel(G):
    R = g.cuenta("c7e", "Rosa", "Excel", creadas=g.CREADAS)
    Pe = g.cuenta("c7p", "Pedro", "Rosario", creadas=g.CREADAS)
    vistos = set()

    def revision(p):
        tramos(p, "excel-revisa", "«Revisa lo que leímos» con la lista inventada de 5 personas", "Nuevo san → Traerlo de Excel → Elegir mi archivo")

    def resumen(p):
        tramos(p, "excel-asi-queda", "«Así queda tu san» con el aviso de personas con más de un turno", "Excel → Sí, soy esta fila → preguntas → resumen")

    def pregunta(p, t):
        if t not in vistos:
            vistos.add(t)
            g.foto(p, "excel-pregunta", f"Excel: pregunta «{t}»", "Excel → Seguir → preguntas que faltan", abajo=False)

    p = A.flujo_excel(R, {"revision": revision, "resumen": resumen, "pregunta": pregunta})
    p.wait_for_timeout(2500)
    # 7: Invitaciones
    tramos(p, "invitaciones", "«Invitaciones» del san de Excel (4 filas)", "Excel → … → Crear san")
    for i in range(4):
        g.capturado(p)
        try:
            tocar(p, r"^Enviar invitación", espera=6, indice=i)
        except AssertionError:
            break
        p.wait_for_timeout(1500)
        items = g.capturado(p)
        _, t = A.texto_de_wa(items)
        if not t:
            t = next((x["v"] for x in items if x["k"] == "copy"), "(no abrió ni copió nada)")
        texto(f"Mensaje de WhatsApp de la fila {i + 1} de «Invitaciones»", t.replace("\n", " ⏎ "))
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    sid, san = sanes[0]["id"], sanes[0]
    ms = A.miembros_de(sid)
    cods = A.codigos_de(sid)
    pedro = next(m for m in ms if m["nombre"].startswith("Pedro"))
    luis = next(m for m in ms if m["nombre"].startswith("Luis"))
    # 5: Armar de ese san
    def armar_san():
        q = A.ir_a_armar(R, san["nombre"])
        tramos(q, "armar-lista", "Armar del san de Excel: la lista completa", "san → Personas y fechas")
        for nom, ini, etq in (("Pedro", r"Pedro R\.", "2 turnos"), ("Luis", r"Luis G\.", "1 turno")):
            hallada = False
            for _k in range(10):
                if g.opt(q, ini, 2):
                    hallada = True
                    break
                g.rodar(q, 450)
                q.wait_for_timeout(500)
            if not hallada:
                g.falta(f"hoja de {nom}", "no se encontró su fila en Armar")
                continue
            q.wait_for_timeout(1500)
            g.foto(q, f"armar-fecha-{nom.lower()}", f"Armar: la fecha de {nom} abierta, con su tarjeta", f"Armar → tocar la fecha de {nom}", abajo=False)
            g.opt(q, rf"^{nom} [A-Z][a-z]+$", 6)
            q.wait_for_timeout(2000)
            if hay(q, r"^Guardar$|Quitar del san"):
                tramos(q, f"armar-hoja-{nom.lower()}", f"Armar: hoja de {nom} ({etq})", f"Armar → fecha de {nom} → su tarjeta")
            else:
                g.foto(q, f"armar-toque-{nom.lower()}", f"Armar tras tocar la tarjeta de {nom}: no salió la hoja", f"Armar → fecha de {nom} → su tarjeta", abajo=False)
            g.opt(q, r"^Entendido$", 2)
            g.opt(q, r"^Volver$", 4)
            q.wait_for_timeout(1500)
            g.rodar(q, -6000)
    g.T("5 Armar del san de Excel", armar_san)
    # 8: la invitación de Pedro y la tarjeta de su san
    def invitacion():
        pi = A.entrar_con_enlace(Pe, cods[pedro["id"]])
        tramos(pi, "invitacion-dos-turnos", "La invitación que ve la persona de 2 turnos (antes de aceptar)", "enlace personal #/u/<código>")
        tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8)
        pi.wait_for_timeout(1500)
        g.opt(pi, r"^Sí, entrar$", 3)
        pi.wait_for_timeout(4000)
        ps = g.a_san(Pe, san["nombre"])
        tramos(ps, "san-dos-turnos-formando", "Tarjeta del san de la persona de 2 turnos tras aceptar (san aún formándose)", "Sanes → el san")
        tocar(ps, r"^Cobros$", espera=6)
        ps.wait_for_timeout(2000)
        tramos(ps, "san-dos-turnos-cobros", "Cobros de la persona de 2 turnos (san formándose)", "san → Cobros")
    g.T("8 invitación y tarjeta de la persona de 2 turnos", invitacion)
    # el resto acepta (RPC) y se activa el san para poder pagar
    for k_, m_ in enumerate(x for x in ms if x["id"] in cods and x["id"] != pedro["id"]):
        cx = g.cuenta(f"c7x{k_}", m_["nombre"].split()[0], "Extra", creadas=g.CREADAS)
        cx.rpc("aceptar_invitacion", p_codigo=cods[m_["id"]])
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    R.rpc("elegir_forma_de_cobro", p_san=sid, p_forma="transferencia")
    st, x = R.rpc("activar_san", p_san=sid)
    g.nota(f"capturas7: activar_san HTTP {st}")
    d1 = g.sdb(f"fechas?san_id=eq.{sid}&select=id,n,fecha&order=n")[0]
    dd = __import__("datetime").date.fromisoformat(str(d1["fecha"])[:10])

    def pagos():
        comp = A.comprobante(R)
        pp = g.abrir(Pe)
        tocar(pp, r"^Pagos$", espera=8)
        pp.wait_for_timeout(2500)
        tramos(pp, "pagos-dos-turnos", "Pagos de la persona de 2 turnos (cuotas por pagar)", "Pagos")
        tocar(pp, re.escape(san["nombre"]) + rf".*Cuota del \S+ {dd.day} {A.MESES[dd.month - 1]}", espera=10)
        esperar(pp, r"Pagar mi cuota", espera=15)
        pp.wait_for_timeout(1500)
        tramos(pp, "pagar-primera-cuota", "«Pagar mi cuota» de la primera fecha (persona de 2 turnos)", "Pagos → primera cuota")
        with pp.expect_file_chooser(timeout=15000) as fc:
            tocar(pp, r"Adjuntar comprobante", espera=8)
        fc.value.set_files(comp)
        pp.wait_for_timeout(2500)
        tocar(pp, r"^Ya pagué$", espera=8)
        pp.wait_for_timeout(4500)
        g.foto(pp, "tras-ya-pague", "Tras «Ya pagué»", "Pagar mi cuota → Ya pagué", abajo=False)
        pd = g.abrir(R)
        tocar(pd, r"^Avisos", espera=10)
        pd.wait_for_timeout(3000)
        tramos(pd, "avisos-pendiente", "Avisos de quien organiza con el pago pendiente de la persona de 2 turnos", "Inicio → Avisos")
    g.T("9 pagos y avisos", pagos)

    def menu():
        ps = g.a_san(Pe, san["nombre"])
        tramos(ps, "san-dos-turnos-activo", "Tarjeta del san de la persona de 2 turnos (san activo)", "Sanes → el san")
        tocar(ps, r"^Más opciones$", espera=8)
        ps.wait_for_timeout(1500)
        g.foto(ps, "menu-dos-turnos", "Menú del san de la persona de 2 turnos", "san → Más opciones", abajo=False)
        tocar(ps, r"^Pedir salir del san", espera=6)
        ps.wait_for_timeout(1800)
        g.foto(ps, "pedir-salir", "«Pedir salir del san»", "Más opciones → Pedir salir del san", abajo=False)
        g.opt(ps, r"^Cancelar$", 4)
        ps.wait_for_timeout(1200)
        if not hay(ps, r"Cambiar de turno"):
            g.opt(ps, r"^Más opciones$", 4)
            ps.wait_for_timeout(1200)
        tocar(ps, r"^Cambiar de turno", espera=6)
        ps.wait_for_timeout(2000)
        g.foto(ps, "cambiar-de-turno", "«Cambiar de turno»: «¿Cuál turno quieres cambiar?»", "Más opciones → Cambiar de turno", abajo=False)
    g.T("10 menú de la persona de 2 turnos", menu)


# ---------------------------------------------------------------- 6: sorteo y alguien pasa del tope
def sorteo_tope():
    R = g.cuenta("c7s", "Rosa", "Sorteo", creadas=g.CREADAS)
    s = g.crear_san(R, "San C7 sorteo", modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=2, orden="sorteo_app", entran_solos=False,
                    medios=False, mis_numeros=1, primer_pago=(g.hoy() + timedelta(days=21)).isoformat(), cuota=1000)
    R.rpc("invitar", p_san=s, p_nombre="Marisol Prueba", p_telefono="8095550111", p_numeros=1)
    q = A.ir_a_armar(R, "San C7 sorteo")
    tramos(q, "armar-sorteo", "Armar de un san por números con sorteo", "san → Personas y fechas")
    tocar(q, r"Marisol", espera=8)
    q.wait_for_timeout(2000)
    g.foto(q, "armar-sorteo-hoja", "Hoja de una persona en un san con sorteo (1 número)", "Armar → tocar a Marisol", abajo=False)
    for _ in range(2):
        g.opt(q, r"^Agregar un número$", 3)
        q.wait_for_timeout(800)
    tramos(q, "armar-sorteo-tope", "Hoja con sorteo cuando llega al tope: «tiene que ser con fechas a mano»", "Armar → Marisol → Agregar un número")


def correr(G=None):
    for nombre, fn in (("1-2 paso a paso por números", paso_a_paso_numeros), ("3-5, 7-10 camino de Excel", lambda: excel(G)), ("6 sorteo y tope", sorteo_tope)):
        g.T(nombre, fn)
