"""R22: la app en escritorio."""
import os
import re
import time
from datetime import timedelta

import galeria as g
import util as u
from util import hay
from aceptacion_partes.comunes import ARCHIVO, Falla, exige, leido
from aceptacion_partes.asistente import toco, veo
from aceptacion_partes.ayudas_de_capturas import volcar_png


# ------------------------------------------------------------------ R22: marco de escritorio (riel a la izquierda desde 1024 px)
CAPTURAS_ESCRITORIO = os.path.join(os.path.dirname(os.path.abspath(ARCHIVO)), "capturas-escritorio")
DESTINOS_NAV = ("Inicio", "Sanes", "Pagos", "Perfil")


def _cajas_destino(p, palabra):
    """Cajas (centro x, centro y, ancho) de lo que se llama «palabra…» por rol; el rótulo exacto del riel no se conoce: basta que EMPIECE con la palabra."""
    rx = re.compile(rf"^{palabra}\b")
    sal = []
    for rol in ("tab", "button", "link", "menuitem", "radio"):
        try:
            loc = p.get_by_role(rol, name=rx)
            for i in range(min(loc.count(), 5)):
                c = loc.nth(i).bounding_box()
                if c and c["width"] > 0 and c["height"] > 0:
                    sal.append((c["x"] + c["width"] / 2, c["y"] + c["height"] / 2, c["width"], loc.nth(i)))
        except Exception:
            pass
    return sal


def forma_de_navegacion(p):
    """«riel» si Inicio/Sanes/Pagos/Perfil (al menos 3) están en columna (mismo x, distinta y); «barra» si están en fila (misma y, distinto x); si no, «ninguna»."""
    import itertools
    grupos = [_cajas_destino(p, w) for w in DESTINOS_NAV]
    grupos = [g_[:3] for g_ in grupos if g_]
    if len(grupos) < 3:
        return "ninguna"
    for combo_g in itertools.combinations(grupos, 3):
        for combo in itertools.product(*combo_g):
            xs, ys = [c[0] for c in combo], [c[1] for c in combo]
            if max(xs) - min(xs) < 8 and max(ys) - min(ys) > 40:
                return "riel"
            if max(ys) - min(ys) < 8 and max(xs) - min(xs) > 60:
                return "barra"
    return "ninguna"


def esperar_navegacion(p, forma, paso, espera=30):
    fin = time.time() + espera
    while True:
        if forma_de_navegacion(p) == forma:
            return
        if time.time() > fin:
            raise Falla(paso, leido(p), f"navegación vista: {forma_de_navegacion(p)}")
        p.wait_for_timeout(500)


def tocar_en_riel(p, palabra, paso):
    """Toca el destino «palabra» del riel (el que queda en la franja izquierda de la ventana)."""
    for _ in range(20):
        cand = [c for c in _cajas_destino(p, palabra) if c[0] < 280]
        if cand:
            u.pulsar(cand[0][3])
            return
        p.wait_for_timeout(500)
    raise Falla(paso, leido(p), "")


def r22():
    nombre = "Tanda R22"
    D = g.cuenta("r22d", "Dora", "Veintidos", creadas=g.CREADAS)
    P = g.cuenta("r22p", "Pablo", "Paga", creadas=g.CREADAS)
    Q = g.cuenta("r22q", "Quela", "Debe", creadas=g.CREADAS)
    X = g.cuenta("r22x", "Rita", "Extra", creadas=g.CREADAS)
    otros = [P, Q, X]
    for k, r_ in enumerate([D] + otros):
        g.cuenta_de_cobro(r_, "Banco Popular", f"78022345{k:02d}")
    # san POR NÚMEROS en marcha: 8 números, 2 por fecha = 4 fechas; cada persona lleva 2 números y cobra una fecha entera
    f0 = g.hoy() - timedelta(days=14)
    s = g.crear_san(D, nombre, modalidad="por_numeros", cupo=8, numeros_por_fecha=2, tope_por_persona=2, orden="a_mano", medios=False,
                    mis_numeros=2, cuota=1000, primer_pago=f0.isoformat())
    gente = [{"nombre": "Yo", "numeros": 2, "yo": True, "cobros": [{"n": 1, "numeros": 2, "pedido": True}]}]
    for i, r_ in enumerate(otros, start=2):
        gente.append({"nombre": f"{r_.nombre} {r_.apellido}", "telefono": r_.telefono, "numeros": 2, "cobros": [{"n": i, "numeros": 2, "pedido": True}]})
    g.armar(D, s, g.fechas_semanales(f0, 4), gente)
    for r_ in otros:
        g.aceptar(s, r_)
    st, x = D.rpc("activar_san", p_san=s)
    if st >= 300:
        D.rpc("sortear_reparto", p_san=s)
        st, x = D.rpc("activar_san", p_san=s)
    for r_ in [D] + otros:
        r_.rpc("elegir_forma_de_cobro", p_san=s, p_forma="transferencia")
    est = (g.sdb(f"sanes?id=eq.{s}&select=estado") or [{}])[0].get("estado")
    exige(est and est != "formando", "preparación del robot: el san por números debe quedar en marcha", None, f"estado {est}; activar_san HTTP {st} «{u.msg(x)[:100]}»")
    os.makedirs(CAPTURAS_ESCRITORIO, exist_ok=True)

    # ---- 1440 × 900, sin celular ni pantalla táctil
    tactil_antes = u.TACTIL[0]
    u.TACTIL[0] = False   # con el perfil de iPhone (webkit) pulsar() haría tap, y este contexto no es táctil
    if D.contexto:
        try:
            D.contexto.close()
        except Exception:
            pass
    ctx = g.GLOBAL["nav"].new_context(viewport={"width": 1440, "height": 900}, screen={"width": 1440, "height": 900}, device_scale_factor=1,
                                      locale="es-DO", is_mobile=False, has_touch=False, timezone_id=u.ZONA)
    ctx.set_default_timeout(15000)
    ctx.add_init_script(u.script_sesion(D.sesion))
    p = ctx.new_page()
    D.contexto, D.pagina = ctx, p
    try:
        u.abrir_app(D, "")
        esperar_navegacion(p, "riel", "a 1440 px debe verse el riel de navegación a la izquierda (Inicio, Sanes, Pagos, Perfil en columna)")
        p.wait_for_timeout(1500)
        for w in DESTINOS_NAV:
            exige(any(c[0] < 280 for c in _cajas_destino(p, w)), f"el riel debe tener el destino «{w}»", p)
        exige(any(_cajas_destino_boton(p, "Nuevo san")), "debe haber el botón «Nuevo san»", p)
        if not _cajas_destino_boton(p, "Unirme con un código"):
            print("      R22 aviso: no se encontró el botón «Unirme con un código» por rol+nombre (no se exige)", flush=True)
        exige(forma_de_navegacion(p) != "barra", "a 1440 px NO debe verse la barra de abajo del celular", p)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "1-inicio.png"))
        volcar_png("r22-1-inicio", p)   # también al registro: los artefactos no siempre se pueden bajar
        # Pagos desde el riel
        tocar_en_riel(p, "Pagos", "debe poder tocarse «Pagos» en el riel")
        veo(p, r"Tus cuotas y lo que falta confirmar|Para ahora|Más adelante", "al tocar «Pagos» en el riel debe verse la pantalla de Pagos", espera=20)
        p.wait_for_timeout(1500)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "3-pagos.png"))
        volcar_png("r22-3-pagos", p)   # también al registro: los artefactos no siempre se pueden bajar
        # Sanes → el san
        tocar_en_riel(p, "Sanes", "debe poder tocarse «Sanes» en el riel")
        p.wait_for_timeout(1500)
        toco(p, re.escape(nombre), f"en «Sanes» debe estar el san «{nombre}»", espera=20)
        veo(p, r"Miembros", "dentro del san debe verse la sección «Miembros»", espera=25)
        if hay(p, r"¿Cómo vas a cobrar\?"):
            veo(p, rf"En {re.escape(nombre)},", f"la pantalla «¿Cómo vas a cobrar?» debe decir «En {nombre},»", espera=6)
            toco(p, r"^En efectivo", "elegir cómo cobrar la primera vez", espera=6)
            p.wait_for_timeout(2500)
        exige(hay(p, re.escape(nombre)), f"dentro del san debe verse su nombre «{nombre}»", p)
        p.wait_for_timeout(1500)
        p.screenshot(path=os.path.join(CAPTURAS_ESCRITORIO, "2-san.png"))
        volcar_png("r22-2-san", p)   # también al registro: los artefactos no siempre se pueden bajar
        exige(forma_de_navegacion(p) != "barra", "dentro del san, a 1440 px, tampoco debe verse la barra de abajo", p)
    finally:
        u.TACTIL[0] = tactil_antes

    # ---- de vuelta a 390 × 844 con la misma sesión
    pm = g.contexto(D)   # cierra el contexto de escritorio y abre el del celular (390 × 844)
    D.pagina = pm
    u.abrir_app(D, "")
    esperar_navegacion(pm, "barra", "a 390 px debe verse la barra de abajo (Inicio, Sanes, Pagos, Perfil en fila)")
    exige(forma_de_navegacion(pm) != "riel", "a 390 px NO debe haber riel de navegación", pm)
    print(f"      R22 capturas guardadas en robots/capturas-escritorio/ (1-inicio, 2-san, 3-pagos)", flush=True)


def _cajas_destino_boton(p, texto):
    """Botones/enlaces cuyo nombre contiene el texto (localizador tolerante por rol + nombre)."""
    rx = re.compile(re.escape(texto))
    sal = []
    for rol in ("button", "link", "menuitem", "tab"):
        try:
            loc = p.get_by_role(rol, name=rx)
            if loc.count():
                sal.append(loc.first)
        except Exception:
            pass
    return sal
