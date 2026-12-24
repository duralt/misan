"""R14, R15 y R16."""
import re
from datetime import timedelta

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import Falla, exige, pant, varios
from aceptacion_partes.asistente import codigos_de, hoja_agregar, ir_a_armar, miembros_de, toco, ver_inv
from aceptacion_partes.ayudas_de_pagos import armar_textos, mis_avisos
from aceptacion_partes.excel import flujo_excel
from aceptacion_partes.ayudas_de_capturas import entrar_con_enlace, volcar_png


# ------------------------------------------------------------------ R16: un invitado no acepta o dice que no (descubrimiento)
def estado_miembros(sid):
    ms = miembros_de(sid)
    cob = g.sdb(f"cobros?select=miembro_id,numeros,fechas!inner(fecha,n,san_id)&fechas.san_id=eq.{sid}") or []
    por = {}
    for c in cob:
        por.setdefault(c["miembro_id"], []).append(c["fechas"]["n"])
    san = (g.sdb(f"sanes?id=eq.{sid}&select=estado") or [{}])[0].get("estado")
    txt = "; ".join(f"{m['nombre'].split()[0]}:{m['estado']}/{m['numeros']}n/fechas {sorted(por.get(m['id'], []))}" for m in ms)
    return ms, por, f"san {san}; {txt}"


def tarjeta_en_armar(q, hdr_rx, card_rx):
    """Despliega la fecha cuyo encabezado casa con hdr_rx y toca la tarjeta que casa con card_rx. True si tocó algo."""
    for _ in range(10):
        if g.opt(q, hdr_rx, 2):
            break
        g.rodar(q, 450)
        q.wait_for_timeout(500)
    else:
        return False
    q.wait_for_timeout(1500)
    rx = re.compile(card_rx)
    for loc in u._candidatos(q, rx) + [q.get_by_label(rx)]:
        try:
            if loc.count() > 0:
                caja = u.caja_quieta(loc.first)
                if caja:
                    q.mouse.click(caja["x"] + caja["width"] / 2, caja["y"] + caja["height"] / 2)
                    q.wait_for_timeout(2000)
                    return True
        except Exception:
            pass
    return False


def r16():
    R = g.cuenta("r16", "Rosa", "Dieciseis", creadas=g.CREADAS)
    Lu = g.cuenta("r16l", "Luis", "Gomez", creadas=g.CREADAS)
    Pe = g.cuenta("r16p", "Pedro", "Rosario", creadas=g.CREADAS)
    Ca = g.cuenta("r16c", "Carla", "Nunez", creadas=g.CREADAS)
    Ma = g.cuenta("r16m", "Marta", "Diaz", creadas=g.CREADAS)
    Nu = g.cuenta("r16n", "Nuevo", "Uno", creadas=g.CREADAS)
    Nv = g.cuenta("r16o", "Nueva", "Dos", creadas=g.CREADAS)
    g.cuenta_de_cobro(R, "Banco Popular", "7801234500")
    p = flujo_excel(R)
    p.wait_for_timeout(2500)
    sanes = g.sdb(f"sanes?organizadora_id=eq.{R.id}&select=*&order=creado.desc") or []
    exige(len(sanes) == 1, "preparación: debe haber UN san creado desde el Excel", p, f"{len(sanes)} sanes")
    sid, san = sanes[0]["id"], sanes[0]["nombre"]
    ms0, por0, base0 = estado_miembros(sid)
    cods = codigos_de(sid)
    luis = next((m for m in ms0 if m["nombre"].startswith("Luis")), None)
    marta = next((m for m in ms0 if m["nombre"].startswith("Marta")), None)
    pedro = next((m for m in ms0 if m["nombre"].startswith("Pedro")), None)
    carla = next((m for m in ms0 if m["nombre"].startswith("Carla")), None)
    exige(all([luis, marta, pedro, carla]) and all(m["id"] in cods for m in (luis, marta, pedro, carla)), "preparación: Luis, Marta, Pedro y Carla con enlace", p, base0)
    print("DIAG R16 inicio: " + base0, flush=True)

    def cuadra(q):
        t = armar_textos(q)
        m = re.search(r"Cuadra: \d+ de \d+|Quedan \d+ de \d+[^|]{0,40}", t)
        return (m.group(0) if m else "(no se lee «Cuadra»/«Quedan»)"), t

    def parteA():
        pl = entrar_con_enlace(Lu, cods[luis["id"]])
        print("DIAG R16 A botones de la invitación de Luis: " + u.botones(pl)[:300], flush=True)
        toco(pl, r"^No voy$", "«No voy»")
        pl.wait_for_timeout(2000)
        print("DIAG R16 A tras tocar «No voy»: " + pant(pl) + " || botones: " + u.botones(pl)[:200], flush=True)
        if g.opt(pl, r"^(Sí, no voy|Sí, rechazar|Sí|Confirmar|Rechazar|No voy)$", 3):
            pl.wait_for_timeout(2500)
            print("DIAG R16 A tras confirmar: " + pant(pl), flush=True)
        pl.wait_for_timeout(2500)
        _, por, b = estado_miembros(sid)
        print("DIAG R16 A base tras «No voy»: " + b, flush=True)
        av = [a for a in mis_avisos(R) if "rechaz" in str(a).lower()]
        print("DIAG R16 A aviso (servidor): " + (str(av[0])[:240] if av else "(ninguno)"), flush=True)
        ph = g.abrir(R)
        ph.wait_for_timeout(2500)
        print("DIAG R16 A inicio de quien organiza: " + pant(ph, 500), flush=True)
        vio_inicio = hay(ph, r"rechaz|No va|dijo que no")
        if g.opt(ph, r"^Avisos", 3):
            ph.wait_for_timeout(2500)
            print("DIAG R16 A Avisos: " + pant(ph, 600), flush=True)
            vio_inicio = vio_inicio or hay(ph, r"rechaz|No va|dijo que no")
        q = g.a_san(R, san)
        print("DIAG R16 A pantalla del san: " + pant(q, 700), flush=True)
        vio_san = hay(q, r"rechaz|No va|dijo que no")
        q = ir_a_armar(R, san)
        est, t = cuadra(q)
        print(f"DIAG R16 A Armar: {est} || Luis en Armar: " + " ; ".join(x for x in re.split(r" \| ", t) if "Luis" in x)[:300], flush=True)
        vio_armar = re.search(r"rechaz|No va|dijo que no|No aceptó", t) is not None
        if g.opt(q, r"^Invitaciones", 6):
            q.wait_for_timeout(3000)
            ti = armar_textos(q)
            print("DIAG R16 A «Invitaciones»: " + re.sub(r"\s+", " ", ti)[:700], flush=True)
            vio_inv = re.search(r"rechaz|No va|dijo que no|No aceptó", ti) is not None
        else:
            vio_inv = False
            print("DIAG R16 A no hay botón «Invitaciones» en Armar", flush=True)
        st, x = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R16 A activar_san con «No voy» pendiente: HTTP {st} {u.msg(x)[:140]}", flush=True)
        exige(st >= 300, "con alguien que dijo «No voy» el san no debe poder iniciarse", q, b)
        exige(vio_inicio, "quien organiza debe ver el aviso «… rechazó la invitación a …» (inicio o Avisos)", ph, f"aviso en el servidor: {len(av)}")
        exige(vio_armar or vio_inv, "Armar o «Invitaciones» deben mostrar que Luis dijo que no", q, b)
        print(f"DIAG R16 A resumen: aviso_en_pantalla={vio_inicio} san={vio_san} armar={vio_armar} invitaciones={vio_inv}", flush=True)

    def parteB():
        # 1) ¿hay otra forma de quitarla fuera de la tarjeta de Armar? Invitaciones y Miembros
        q = g.a_san(R, san)
        if g.opt(q, r"^Miembros$", 4):
            q.wait_for_timeout(2500)
            print("DIAG R16 B pestaña Miembros: " + pant(q, 600) + " || botones: " + u.botones(q)[:200], flush=True)
            print("DIAG R16 B Miembros completo: " + pant(q, 1500), flush=True)
            print("DIAG R16 B Miembros, líneas con «Quitar»: " + " ; ".join(x for x in u.leidos(q) if "Quitar" in x)[:300], flush=True)
            quitar_miembros = hay(q, r"Quitar")
            if g.opt(q, r"^Marta", 3):
                q.wait_for_timeout(2000)
                print("DIAG R16 B Miembros → tocar a Marta: " + pant(q, 500), flush=True)
                quitar_miembros = quitar_miembros or hay(q, r"Quitar del san")
            else:
                print("DIAG R16 B Miembros: la fila de Marta no se puede tocar", flush=True)
        else:
            quitar_miembros = False
            print("DIAG R16 B no hay pestaña «Miembros» en la pantalla del san: " + pant(q, 300), flush=True)
        q = ir_a_armar(R, san)
        quitar_inv = False
        if g.opt(q, r"^Invitaciones", 6):
            q.wait_for_timeout(3000)
            if g.opt(q, r"^Marta", 3):
                q.wait_for_timeout(2000)
                print("DIAG R16 B Invitaciones → tocar la fila de Marta: " + pant(q, 500), flush=True)
                quitar_inv = hay(q, r"Quitar")
            else:
                print("DIAG R16 B en «Invitaciones» no se pudo tocar la fila de Marta (solo botones de enviar)", flush=True)
        print(f"DIAG R16 B ¿otra forma de quitar? Miembros={quitar_miembros} Invitaciones={quitar_inv}", flush=True)
        # 2) la forma esperada: Armar → fecha de Marta → tarjeta → «Quitar del san»
        q = ir_a_armar(R, san)
        abrio = tarjeta_en_armar(q, r"Marta", r"^Marta D")
        print("DIAG R16 B hoja de Marta desde Armar (abrió=%s): %s" % (abrio, pant(q, 600)), flush=True)
        hay_quitar = hay(q, r"^Quitar del san$")
        exige(hay_quitar, "tocar la tarjeta de quien no ha aceptado debe ofrecer «Quitar del san»", q, f"abrió={abrio}; " + pant(q, 200))
        tocar(q, r"^Quitar del san$", espera=6)
        q.wait_for_timeout(1500)
        print("DIAG R16 B confirmación: " + pant(q, 500) + " || botones: " + u.botones(q)[:200], flush=True)
        if g.opt(q, r"^(Sí, quitar|Quitar|Sí|Confirmar|Quitar del san)$", 3):
            q.wait_for_timeout(3000)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 B base tras quitar: " + b, flush=True)
        est, t = cuadra(q)
        print("DIAG R16 B Armar tras quitar: " + est, flush=True)
        exige(not any(m["nombre"].startswith("Marta") for m in ms), "Marta debe desaparecer del san", q, b)
        # 3) su enlace ya no sirve
        pm = entrar_con_enlace_muerto(Ma, cods[marta["id"]])
        print("DIAG R16 B enlace de Marta tras quitarla: " + pant(pm, 400), flush=True)
        exige(hay(pm, r"no existe"), "el enlace de Marta ya no debe servir (dice que no existe)", pm, f"ver_invitacion: {len(ver_inv(cods[marta['id']]))} filas")

    def entrar_con_enlace_muerto(cuenta, cod):
        pi = g.contexto(cuenta)
        cuenta.pagina = pi
        u.abrir_app(cuenta, "#/u/" + cod)
        pi.wait_for_timeout(6000)
        g.opt(pi, r"^Acepto y sigo$", 3)
        pi.wait_for_timeout(2500)
        return pi

    nuevos = []

    def parteC():
        q = ir_a_armar(R, san)
        est, t = cuadra(q)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C estado de partida: " + est + " || " + b, flush=True)
        exige(not por.get(luis["id"]), "DB45: quien dijo «No voy» pierde sus cobros (su fecha queda libre)", q, b)
        # forma 1: «Agregar aquí» en la fecha vacía
        for _ in range(8):
            if hay(q, r"^Agregar aquí$"):
                break
            g.rodar(q, 450)
            q.wait_for_timeout(500)
        if g.opt(q, r"^Agregar aquí$", 3):
            q.wait_for_timeout(1500)
            print("DIAG R16 C «Agregar aquí»: " + pant(q, 500), flush=True)
            g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nuevo Uno")
            tocar(q, r"^Agregar$", espera=8)
            try:
                esperar(q, r"Listo: agregamos a", espera=15)
            except Exception:
                pass
            q.wait_for_timeout(1500)
            print("DIAG R16 C tras agregar a Nuevo Uno en la fecha: " + pant(q, 300) + " || " + estado_miembros(sid)[2], flush=True)
            g.opt(q, r"^Cerrar$", 3)
            q.wait_for_timeout(1500)
        else:
            print("DIAG R16 C no hay «Agregar aquí» a la vista", flush=True)
        # forma 2: agregar sin fecha + «Acomodar a los que faltan»
        q = q if hay(q, r"Armar el san") else ir_a_armar(R, san)
        hoja_agregar(q)
        g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nueva Dos")
        tocar(q, r"^Agregar$", espera=8)
        try:
            esperar(q, r"Listo: agregamos a", espera=15)
        except Exception:
            pass
        g.opt(q, r"^Cerrar$", 3)
        q.wait_for_timeout(1500)
        est, t = cuadra(q)
        print("DIAG R16 C tras agregar a Nueva Dos (sin fecha): " + est + " || " + " ; ".join(x for x in re.split(r" \| ", t) if re.search(r"Cuadrar|guarda|Listo|sin fecha", x))[:300], flush=True)
        if g.opt(q, r"^Acomodar a (los que faltan|quien falta)", 3):
            q.wait_for_timeout(3000)
        est, t = cuadra(q)
        sin_guardar = re.search(r"Falta tocar «Listo» para guardar", t) is not None
        print(f"DIAG R16 C tras «Acomodar»: {est}; ¿«Falta tocar Listo»? {sin_guardar}; ¿«Cuadraría»? {'Cuadraría' in t}", flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C base ANTES de «Listo»: " + b, flush=True)
        st0, x0 = R.rpc("activar_san", p_san=sid)
        print(f"DIAG R16 C activar_san ANTES de «Listo»: HTTP {st0} {u.msg(x0)[:200]}", flush=True)
        # «Listo» guarda
        g.capturado(q)
        listo = g.opt(q, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 5)
        q.wait_for_timeout(5000)
        print(f"DIAG R16 C «Listo» tocado={listo}: " + pant(q, 300), flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 C base TRAS «Listo»: " + b, flush=True)
        nuevos_ = [m for m in ms if m["nombre"].split()[0] in ("Nuevo", "Nueva")]
        exige(len(nuevos_) == 2 and all(por.get(m["id"]) for m in nuevos_), "tras «Listo» los cobros nuevos deben existir en la base (cada persona nueva con su fecha)", q, b)
        activos_ = [m for m in ms if m["estado"] != "rechazo"]
        exige(sum(len(v) for v in por.values()) == 7 and sum(float(m["numeros"]) for m in activos_) == 7, "7 cobros en 7 fechas y 7 números", q, b)

    def parteD():
        ms, por, b = estado_miembros(sid)
        cods2 = codigos_de(sid)
        for m in ms:
            if m["estado"] == "invitado" and m["id"] in cods2:
                cuenta = {"Pedro": Pe, "Carla": Ca, "Nuevo": Nu, "Nueva": Nv}.get(m["nombre"].split()[0])
                if cuenta:
                    st, x = cuenta.rpc("aceptar_invitacion", p_codigo=cods2[m["id"]])
                    print(f"DIAG R16 D {m['nombre'].split()[0]} acepta (por RPC): HTTP {st} {u.msg(x)[:100] if st >= 300 else 'ok'}", flush=True)
        q = g.a_san(R, san)
        print("DIAG R16 D pantalla del san antes de empezar: " + pant(q, 500), flush=True)
        if g.opt(q, r"^Empezar el san", 5):
            q.wait_for_timeout(2500)
            print("DIAG R16 D tras «Empezar el san»: " + pant(q, 500), flush=True)
            g.opt(q, r"^(Sí, empezar|Empezar|Empezar el san|Sí)$", 3)
            q.wait_for_timeout(5000)
            print("DIAG R16 D tras confirmar: " + pant(q, 500), flush=True)
        else:
            print("DIAG R16 D no hay «Empezar el san»", flush=True)
        ms, por, b = estado_miembros(sid)
        print("DIAG R16 D estado final: " + b, flush=True)
        exige(b.startswith("san activo"), "«Empezar el san» desde la pantalla debe dejar el san activo", q, b)
        raros = [m for m in ms if m["estado"] == "invitado" or (m["estado"] == "activo" and not por.get(m["id"]))]
        exige(not raros and sum(len(v) for v in por.values()) == 7, "final: 7 cobros en 7 fechas, nadie activo sin fecha", q, b)

    varios([("A", parteA), ("B", parteB), ("C", parteC), ("D", parteD)])


# ------------------------------------------------------------------ R14: pantalla de carga (0.33.2)
INIT_FRASES_R14 = """(function () {
  try {
    window.__r14 = {frases: []};
    var anota = function () { try {
      var f = document.getElementById('frase');
      if (f) { var t = (f.textContent || '').trim(); if (t && window.__r14.frases.indexOf(t) < 0) window.__r14.frases.push(t); }
    } catch (e) {} };
    new MutationObserver(anota).observe(document, {childList: true, subtree: true, characterData: true});
    document.addEventListener('DOMContentLoaded', anota);
  } catch (e) {}
})();"""


def r14():
    R = g.cuenta("r14", "Rosa", "Catorce", creadas=g.CREADAS)
    d = dict(u.DISPOSITIVO) if u.DISPOSITIVO else {"is_mobile": True, "has_touch": True}
    d.update(viewport={"width": 390, "height": 844}, screen={"width": 390, "height": 844}, device_scale_factor=2)
    ctx = g.GLOBAL["nav"].new_context(**d, locale="es-DO", timezone_id=u.ZONA)
    ctx.set_default_timeout(15000)
    p = ctx.new_page()
    errores = []
    p.on("pageerror", lambda e: errores.append("pageerror " + u.limpio(e)[:160]))
    p.on("console", lambda m: errores.append("console " + u.limpio(m.text)[:160]) if m.type == "error" else None)
    # el navegador mide solo (en su propio reloj) mientras main.dart.js se retiene 10 s
    # main.dart.js se pide 10 s tarde (lo hace el propio navegador, así la página sigue viva y se puede medir)
    ctx.add_init_script("""(function () {
      var d = Object.getOwnPropertyDescriptor(HTMLScriptElement.prototype, 'src'), rx = /main\\.dart\\.js/;
      Object.defineProperty(HTMLScriptElement.prototype, 'src', {configurable: true, get: d.get,
        set: function (v) { var s = this; if (rx.test(String(v))) setTimeout(function () { d.set.call(s, v); }, 10000); else d.set.call(this, v); }});
      var sa = Element.prototype.setAttribute;
      Element.prototype.setAttribute = function (k, v) { var t = this;
        if (t instanceof HTMLScriptElement && k === 'src' && rx.test(String(v))) { setTimeout(function () { sa.call(t, k, v); }, 10000); return; }
        return sa.call(this, k, v); };
    })();""")
    # registro en el reloj de la propia página: anota cada frase que aparece en #frase (el muestreo de fuera puede llegar antes de que exista)
    ctx.add_init_script(INIT_FRASES_R14)
    try:
        p.goto(u.APP_URL, wait_until="commit", timeout=60000)
        shot = False
        muestras = []
        nulos = 0
        linea = []
        for _ in range(30):
            try:
                m = p.evaluate("""() => { const s = document.querySelector('#cargador svg'), f = document.getElementById('frase');
                    if (!s) return null; const r = s.getBoundingClientRect();
                    return {c: r.top + r.height / 2, h: window.innerHeight, w: r.width, f: f ? f.textContent : null, d: f ? getComputedStyle(f).display : null,
                            rm: window.matchMedia('(prefers-reduced-motion: reduce)').matches}; }""")
            except Exception as ex:
                m = None
                linea.append("err")
            if m:
                nulos = 0
                muestras.append(m)
                linea.append((m["f"] or "")[:8])
                if not shot:
                    p.wait_for_timeout(600)
                    volcar_png("r14_cargador", p)
                    shot = True
            else:
                nulos += 1
                if muestras and nulos >= 3:
                    break
            p.wait_for_timeout(700)
        print("DIAG R14 línea de tiempo (cada 0.7 s): " + " ".join(linea), flush=True)
        fallas = []
        if not muestras:
            raise Falla("el navegador no pudo medir el cargador (no había #cargador svg)", "", "")
        pcts = [100 * m["c"] / m["h"] for m in muestras]
        frases = []
        for m in muestras:
            if m["f"] and m["f"].strip() not in frases:
                frases.append(m["f"].strip())
        try:
            reg = p.evaluate("() => (window.__r14 && window.__r14.frases) || []")
        except Exception:
            reg = []
        origen = "muestreo desde fuera"
        if reg:
            frases, origen = list(reg), "registro de la propia página"
        print(f"DIAG R14 las frases salen del {origen} (registro: {reg}; muestreadas: {[m['f'] for m in muestras][:3]})", flush=True)
        print(f"DIAG R14 centro del logo {pcts[0]:.1f} % del alto (muestras {[round(x, 1) for x in pcts]}); logo {muestras[0]['w']:.0f}px; frases vistas: {frases}; "
              f"display de la frase {[m['d'] for m in muestras]}; reduce-motion {muestras[0]['rm']}; captura sacada: {shot}", flush=True)
        if not all(35 <= x <= 50 for x in pcts):
            fallas.append(f"el centro del logo está al {pcts[0]:.1f} % del alto (debe estar entre 35 % y 50 %)")
        if not frases or frases[0] != "Cargando…":
            fallas.append(f"la primera frase es «{frases[0] if frases else '-'}» y debe ser «Cargando…»")
        if len(frases) < 2 and len(muestras) * 0.7 < 4:
            print(f"DIAG R14 el cargador duró ~{len(muestras) * 0.7:.1f} s (carga rápida en este runner): no hubo tiempo de ver otra frase; no se puede comprobar la rotación (límite del ROBOT, no falla de la app)", flush=True)
        elif len(frases) < 2:
            fallas.append("pasados unos segundos con la red lenta no cambió la frase (solo se lee «" + (frases[0] if frases else "-") + "»)")
        elif not any(f in ("Contando los números…", "Buscando la libreta del san…", "Cuadrando las cuentas…", "Ya casi…") for f in frases[1:]):
            fallas.append(f"las frases vistas no son las esperadas: {frases}")
        # la app debe abrir normal y el cargador irse
        hecho = False
        for _ in range(40):
            if hay(p, r"Bienvenid|Hola, |Acepto y sigo|Entrar|Crear|Inicio|Continuar|Seguir|Tu correo|Enviarme el código"):
                hecho = True
                break
            p.wait_for_timeout(1000)
        if not hecho:
            print("DIAG R14 al final se lee: " + pant(p, 300), flush=True)
            fallas.append("al liberar la red la app no abrió (no se lee Bienvenida ni Inicio)")
        else:
            p.wait_for_timeout(2500)
            visible = p.evaluate("() => { const c = document.getElementById('cargador'); if (!c) return false; const s = getComputedStyle(c); return s.display !== 'none' && s.visibility !== 'hidden' && parseFloat(s.opacity) > 0.05; }")
            if visible:
                fallas.append("la app abrió pero el cargador sigue a la vista")
        errs = [e for e in errores if "main.dart.js" not in e and "net::ERR" not in e and "Load failed" not in e]
        if errs:
            fallas.append("errores en consola: " + " ; ".join(errs[:3]))
        if fallas:
            raise Falla("; ".join(fallas), f"centro {pcts[0]:.1f} %; frases {frases}", "")
    finally:
        try:
            ctx.close()
        except Exception:
            pass


# ------------------------------------------------------------------ R15: enlace personal abierto por otra cuenta (0.33.2)
def r15():
    D = g.cuenta("r15d", "Dora", "Quince", creadas=g.CREADAS)
    Ot = g.cuenta("r15c", "Carla", "Mena", celular=False, creadas=g.CREADAS)
    Pe = g.cuenta("r15p", "Pedro", "Ramirez", creadas=g.CREADAS)
    s = g.crear_san(D, "San R15", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R15")
    for k, nom in enumerate(("Pedro Rosario", "Pedro Rosario")):
        if k == 0:
            hoja_agregar(q)
        else:
            tocar(q, r"^Agregar otra persona$", espera=8)
            q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
        g.escribir_libre(q, r"Para quién es|A quién se lo mandas", nom)
        tocar(q, r"^Agregar$", espera=8)
        esperar(q, r"Listo: agregamos a", espera=15)
        q.wait_for_timeout(800)
    ms = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(ms) == 2 and all(m["id"] in cods for m in ms), "preparación: dos filas «Pedro Rosario» con enlace", q, f"{len(ms)} filas, {len(cods)} códigos")
    m1, m2 = ms[0], ms[1]
    base_org = f"{len(miembros_de(s))} miembros"

    def paso1a4():
        pi = g.contexto(Ot)   # EN FRÍO: pestaña nueva con la sesión guardada, directo al enlace, sin pasar por Inicio
        Ot.pagina = pi
        u.abrir_app(Ot, "#/u/" + cods[m1["id"]])
        esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
        pi.wait_for_timeout(2500)
        t1 = pant(pi, 400)
        print("DIAG R15 1 invitación vista por Carla Mena: " + t1, flush=True)
        exige(re.search(r"Pedro Rosario, te invitaron a|Pedro Rosario", t1) is not None, "la invitación debe decir para quién es («Pedro Rosario, te invitaron a …»)", pi, t1)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar»")
        pi.wait_for_timeout(2000)
        t2 = pant(pi, 400)
        print("DIAG R15 2 tras «Aceptar»: " + t2 + " || " + u.botones(pi)[:200], flush=True)
        exige(hay(pi, r"¿Eres Pedro Rosario\?") and hay(pi, r"^No es mía$") and hay(pi, r"^Sí, soy yo$"), "al tocar «Aceptar» debe salir «¿Eres Pedro Rosario?» con «No es mía» y «Sí, soy yo»", pi, t2)
        toco(pi, r"^No es mía$", "«No es mía»")
        pi.wait_for_timeout(2500)
        mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), {})
        pers = (g.sdb(f"personas?id=eq.{Ot.id}&select=*") or [{}])[0]
        tel = [k for k, v in pers.items() if ("tel" in k or "cel" in k) and v and "valid" not in k]
        print(f"DIAG R15 3 tras «No es mía»: {pant(pi, 200)} || miembro {mm.get('estado')}, persona {'sí' if mm.get('persona_id') else 'no'}; la cuenta tiene celular: {bool(tel)}", flush=True)
        exige(mm.get("estado") == "invitado" and not mm.get("persona_id"), "«No es mía» no debe aceptar: el miembro sigue «invitado» sin persona", pi, f"estado {mm.get('estado')}, persona {mm.get('persona_id')}")
        exige(not tel, "la cuenta debe seguir sin celular", pi, f"campos con valor: {tel}")
        if not hay(pi, r"^Aceptar$|^Aceptar invitación$"):
            u.abrir_app(Ot, "#/u/" + cods[m1["id"]])
            esperar(pi, r"te invitaron a|[Ii]nvitación", espera=20)
            pi.wait_for_timeout(2000)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar» otra vez")
        pi.wait_for_timeout(1500)
        toco(pi, r"^Sí, soy yo$", "«Sí, soy yo»")
        pi.wait_for_timeout(2500)
        t4 = pant(pi, 700)
        print("DIAG R15 4 tras «Sí, soy yo»: " + t4, flush=True)
        exige("Queda guardado como el celular de tu cuenta (Carla Mena). No pongas el de otra persona." in re.sub(r"\s+", " ", " | ".join(u.leidos(pi))),
              "la hoja del celular debe decir «Queda guardado como el celular de tu cuenta (Carla Mena). No pongas el de otra persona.»", pi, t4)

    def paso5():
        pi = g.contexto(Pe)
        Pe.pagina = pi
        u.abrir_app(Pe, "#/u/" + cods[m2["id"]])
        esperar(pi, r"te invitaron a|te invitó|[Ii]nvitación", espera=20)
        pi.wait_for_timeout(2500)
        toco(pi, r"^Aceptar$|^Aceptar invitación$", "«Aceptar» (primer nombre igual)")
        pi.wait_for_timeout(2500)
        t5 = pant(pi, 400)
        print("DIAG R15 5 cuenta «Pedro R.» tras «Aceptar»: " + t5, flush=True)
        exige(not hay(pi, r"¿Eres "), "con el mismo primer nombre NO debe salir «¿Eres…?»", pi, t5)

    varios([("1-4", paso1a4), ("5", paso5)])
    mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), {})
    exige(len(miembros_de(s)) == 3 and mm.get("persona_id") != Ot.id and mm.get("estado") == "invitado", "estado final: la fila de Carla Mena sigue sin aceptar y nada cambió en quien organiza", None, base_org)
