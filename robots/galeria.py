"""Galería: un robot recorre la versión de prueba publicada con cuentas INVENTADAS y fotografía cada pantalla.

No busca fallos. Deja cada pantalla en un estado representativo y toma una captura (iPhone 390x844, escala 2).
Salida: robots/salida/galeria/NN-nombre.png + INDICE.md (una línea por captura; «FALTA — …» si no se pudo llegar).
Para añadir una pantalla: agrega una entrada con `T("nombre", descripción, cómo se llega, función)` en `pasos()`.
Solo cuentas prueba-<corrida>-<letra>@misan.test creadas aquí, con limpieza en `finally`.
"""
import datetime
import json
import os
import re
import sys
import time
import urllib.parse
import zipfile
import urllib.request
import uuid
from datetime import date, timedelta

import util as u
from util import tocar, esperar, hay

SAL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "salida", "galeria")
os.makedirs(SAL, exist_ok=True)
for f in os.listdir(SAL):
    if f.endswith(".png") or f == "INDICE.md":
        os.remove(os.path.join(SAL, f))

NN = [0]
INDICE = []
EVID = []   # notas de evidencia (qué devolvió la base / qué se leyó), van al final del INDICE

def nota(t):
    t = re.sub(r"\+?1?\s?\(?\d{3}\)?[\s-]?\d{3}-?\d{4}", "<celular>", t)   # nunca se publican celulares
    EVID.append(t)
    print("      NOTA " + t[:150], flush=True)
FALTAN = [0]
VERSION = ["?"]
GLOBAL = {"nav": None}


# ---------------------------------------------------------------- cuentas con nombres creíbles
def cuenta(letra, nombre, apellido, celular=True, con_nombre=True, creadas=None):
    r = u.Robot(letra, nombre)
    meta = {"nombre": nombre, "apellido": apellido} if con_nombre else {}
    cuerpo = {"email": r.correo, "password": r.clave, "email_confirm": True, "user_metadata": meta}
    for _intento in range(8):
        if celular:
            cuerpo.update({"phone": r.telefono.lstrip("+"), "phone_confirm": True})
        st, x = u.http("POST", "/auth/v1/admin/users", cuerpo, llave=u.SERVICIO)
        if celular and st == 422 and "hone" in u.msg(x):  # el teléfono inventado ya lo tiene otra cuenta (resto de otra corrida): otro número
            r.telefono = u.pn.Persona.telefono_nuevo()
            continue
        break
    if st >= 300 or not isinstance(x, dict) or "id" not in x:
        raise RuntimeError(f"no se pudo crear la cuenta {letra}: {st} {u.msg(x)}")
    r.id = x["id"]
    if creadas is not None:
        creadas.append(r)
    st, x = u.http("POST", "/auth/v1/token?grant_type=password", {"email": r.correo, "password": r.clave}, llave=u.ANON)
    if st >= 300 or "access_token" not in x:
        raise RuntimeError(f"no entró la cuenta {letra}")
    r.sesion, r.jwt = x, x["access_token"]
    if celular:
        u.http("POST", "/rest/v1/rpc/validar_telefono", {"p_persona": r.id, "p_telefono": r.telefono}, llave=u.SERVICIO)
    # el nombre que se ve (la cuenta se crea con el nombre en los metadatos; se asegura en personas)
    u.http("PATCH", f"/rest/v1/personas?id=eq.{r.id}", {"nombre": nombre if con_nombre else "", "apellido": apellido if con_nombre else ""},
           llave=u.SERVICIO)
    r.apellido = apellido
    return r


def cuenta_de_cobro(r, banco, numero):
    u.http("POST", "/rest/v1/cuentas_cobro",
           {"persona_id": r.id, "banco": banco, "tipo": "ahorro", "numero": numero, "titular": f"{r.nombre} {r.apellido}", "documento": "00112345678"},
           llave=u.SERVICIO)


def sdb(ruta):
    st, r = u.http("GET", "/rest/v1/" + ruta, llave=u.SERVICIO)
    return u.lista(r) if st < 300 else []


def hoy():
    return u.hoy_rd()


def crear_san(dueno, nombre, **extra):
    p = {"nombre": nombre, "modalidad": "igual", "frecuencia": "semanal", "dias": [1], "cuota": 1000, "cupo": 4,
         "primer_pago": (hoy() - timedelta(days=14)).isoformat(), "mis_numeros": 1, "entran_solos": True, "ganancia_pct": 0}
    p.update(extra)
    if "dias" not in extra or p["frecuencia"] == "semanal" and (date.fromisoformat(p["primer_pago"]).isoweekday() not in p["dias"]):
        p["dias"] = u.dia_de(p["primer_pago"])   # el primer pago siempre cae en su día
    st, r = dueno.rpc("crear_san", p=p)
    if st >= 300:
        raise RuntimeError(f"crear_san {nombre}: {st} {u.msg(r)[:100]}")
    return r


def clave_de(san):
    return (sdb(f"sanes?id=eq.{san}&select=clave") or [{}])[0].get("clave", "")


def miembro_de(san, r):
    f = sdb(f"miembros?san_id=eq.{san}&persona_id=eq.{r.id}&select=id")
    return f[0]["id"] if f else None


def armar(dueno, san, fechas, gente):
    st, x = dueno.rpc("armar_san", p_san=san, p_fechas=fechas, p_gente=gente)
    if st >= 300:
        raise RuntimeError(f"armar_san: {st} {u.msg(x)[:100]}")


def aceptar(san, r):
    m = miembro_de(san, r)
    if m:
        r.rpc("responder_invitacion", p_miembro=m, p_acepta=True)


def fechas_semanales(inicio, n):
    return [{"n": i + 1, "fecha": (inicio + timedelta(days=7 * i)).isoformat()} for i in range(n)]


def pagar(pagador, fecha, para, ruta_comprobante=None):
    st, filas = pagador.rpc("mis_pagos_de_fecha", p_fecha=fecha)
    fila = next((x for x in u.lista(filas) if x.get("para_miembro_id") == para), None)
    if not fila:
        return None
    args = dict(p_fecha=fecha, p_para_miembro=para, p_monto=fila["monto"])
    if ruta_comprobante:
        datos = open(ruta_comprobante, "rb").read()
        path = f"{pagador.id}/{uuid.uuid4()}.jpg"
        req = urllib.request.Request(f"{u.URL}/storage/v1/object/capturas/{path}", data=datos, method="POST",
                                     headers={"apikey": u.ANON, "Authorization": "Bearer " + pagador.jwt, "Content-Type": "image/jpeg"})
        try:
            urllib.request.urlopen(req, timeout=40).read()
            args["p_captura_path"] = path
        except Exception as ex:
            print(f"      (comprobante no subido: {u.limpio(ex)[:60]})", flush=True)
    st, r = pagador.rpc("enviar_pago", **args)
    if st >= 300:
        nota(f"enviar_pago de {pagador.nombre} rechazado (HTTP {st}, {'con' if ruta_comprobante else 'sin'} comprobante): «{u.msg(r)[:110]}»")
    return r if st < 300 else None


def confirmar(receptor, pago):
    if pago:
        receptor.rpc("revisar_pago", p_pago=pago, p_estado="confirmado")


# ---------------------------------------------------------------- navegador y capturas
def contexto(r, oscuro=False, sesion=True, gancho=True):
    nav = GLOBAL["nav"]
    if r.contexto:
        try:
            r.contexto.close()
        except Exception:
            pass
    d = dict(u.DISPOSITIVO) if u.DISPOSITIVO else {"is_mobile": True, "has_touch": True}
    d.update(viewport={"width": 390, "height": 844}, screen={"width": 390, "height": 844}, device_scale_factor=2)
    ctx = nav.new_context(**d, locale="es-DO", color_scheme="dark" if oscuro else "light", timezone_id=u.ZONA)
    ctx.set_default_timeout(15000)
    if sesion and r.sesion:
        ctx.add_init_script(u.script_sesion(r.sesion))
    ctx.add_init_script(GANCHO if gancho else ESPIA)
    p = ctx.new_page()
    r.errores, r.red, r.consola = [], [], []
    r.contexto, r.pagina = ctx, p
    return p


def abrir(r, ruta="", oscuro=False, esperar_hola=True):
    p = contexto(r, oscuro)
    u.abrir_app(r, ruta)
    if esperar_hola and not ruta:
        for _ in range(3):   # la primera vez puede salir «Términos de uso» con «Acepto y sigo»
            if opt(p, r"^Acepto y sigo$", 3):
                p.wait_for_timeout(1500)
            if hay(p, r"Hola, "):
                break
        esperar(p, r"Hola, ", espera=25)
        p.wait_for_timeout(1200)
    return p


GANCHO = """(() => { window.__cap = [];
  window.open = function (u) { window.__cap.push({k: 'open', v: String(u)}); return null; };
  try { if (navigator.clipboard) navigator.clipboard.writeText = function (t) { window.__cap.push({k: 'copy', v: String(t)}); return Promise.resolve(); }; } catch (e) {}
  const co = URL.createObjectURL;
  URL.createObjectURL = function (b) { const u = co.call(URL, b); window.__blobs = window.__blobs || {}; window.__blobs[u] = b; return u; };
  const oc = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (this.download || String(this.href || '').startsWith('blob:')) {
      const n = this.download || 'archivo', h = this.href;
      window.__cap.push({k: 'download', v: n});
      const bl = (window.__blobs || {})[h];
      (bl ? bl.arrayBuffer() : fetch(h).then(r => r.arrayBuffer())).then(b => { let s = ''; const u8 = new Uint8Array(b); for (let i = 0; i < u8.length; i++) s += String.fromCharCode(u8[i]); window.__dl = window.__dl || {}; window.__dl[n] = btoa(s); });
      return;
    }
    return oc.apply(this, arguments);
  };
  const ec = document.execCommand ? document.execCommand.bind(document) : null;
  document.execCommand = function (c) { if (c === 'copy') { const s = document.activeElement; window.__cap.push({k: 'copy', v: '(execCommand) ' + String(window.getSelection ? window.getSelection() : '') + ((s && s.value) || '')}); } return ec ? ec.apply(document, arguments) : true; };
})();"""


ESPIA = """(() => { window.__esp = {clicks: [], blobs: [], errores: []};
  const co = URL.createObjectURL; URL.createObjectURL = function (b) { window.__esp.blobs.push({size: b && b.size, type: b && b.type}); return co.apply(URL, arguments); };
  const oc = HTMLAnchorElement.prototype.click; HTMLAnchorElement.prototype.click = function () { window.__esp.clicks.push({download: this.download, href: String(this.href).slice(0, 30)}); return oc.apply(this, arguments); };
  window.addEventListener('error', e => window.__esp.errores.push(String(e.message).slice(0, 200)));
  window.addEventListener('unhandledrejection', e => window.__esp.errores.push('rechazo: ' + String(e.reason).slice(0, 200)));
})();"""


def capturado(p):
    try:
        return p.evaluate("(() => { const a = window.__cap || []; window.__cap = []; return a; })()")
    except Exception:
        return []


def leer_capturas(p, etiqueta):
    """Anota lo que la app abrió (window.open) o copió (portapapeles): el texto EXACTO y si lleva motivo y enlace."""
    items = capturado(p)
    if not items:
        nota(f"{etiqueta}: no abrió ni copió nada")
        return
    for it in items:
        v = it.get("v", "")
        if it.get("k") == "download":
            continue
        if it.get("k") == "open":
            s = urllib.parse.urlsplit(v)
            texto = urllib.parse.parse_qs(s.query).get("text", [""])[0]
            numero = bool(re.sub(r"\D", "", s.path))
            destino = f"{s.netloc}/" + ("<número>" if numero else "")
            if not texto.strip():
                nota(f"HALLAZGO ALTO — {etiqueta}: abre {destino} SIN texto ({'con' if numero else 'sin'} celular en la URL); URL: {s.scheme}://{destino}{('?' + s.query) if s.query else ''}")
            else:
                url_en = re.search(r"https?://\S+", texto)
                motivo = len(texto.replace(url_en.group(0), "").strip()) > 15 if url_en else len(texto) > 15
                nota(f"{etiqueta}: abre {destino} ({'con' if numero else 'SIN'} celular en la URL); " + ("lleva motivo y enlace" if (motivo and url_en) else "FALTA " + ("el enlace" if not url_en else "el motivo")) + "; texto exacto: «" + texto.replace("\n", " ⏎ ") + "»")
        else:
            url_en = re.search(r"https?://\S+", v)
            motivo = len(v.replace(url_en.group(0), "").strip()) > 15 if url_en else len(v) > 15
            nota(f"{etiqueta}: copia al portapapeles; " + ("lleva motivo y enlace" if (motivo and url_en) else "FALTA " + ("el enlace" if not url_en else "el motivo")) + "; texto exacto: «" + v.replace("\n", " ⏎ ") + "»")


def rodar(p, dy):
    """Desplaza la pantalla (el WebKit de iPhone no admite Mouse.wheel: se manda el evento de rueda a la página)."""
    try:
        if not u.DISPOSITIVO:
            p.mouse.move(195, 440)
        p.mouse.wheel(0, dy)
    except Exception:
        p.evaluate("""(dy) => { const e = document.elementFromPoint(195, 440) || document.body;
          e.dispatchEvent(new WheelEvent('wheel', {deltaY: dy, clientX: 195, clientY: 440, bubbles: true, cancelable: true})); }""", dy)


def estable(p, tope=8.0):
    fin = time.time() + tope
    previa = None
    while time.time() < fin:
        b = p.screenshot()
        if previa is not None and b == previa:
            return True
        previa = b
        p.wait_for_timeout(500)
    return False


def foto(p, nombre, desc, como, abajo=True):
    quieta = estable(p)
    NN[0] += 1
    f = f"{NN[0]:02d}-{nombre}.png"
    p.screenshot(path=os.path.join(SAL, f))
    nota = "" if quieta else " (con animación: no se quedó quieta)"
    INDICE.append(f"{f} — {desc}{nota} — {como}")
    if abajo:
        try:
            antes = p.screenshot()
            rodar(p, 3500)
            p.wait_for_timeout(900)
            estable(p, 3)
            despues = p.screenshot()
            if despues != antes:
                NN[0] += 1
                f2 = f"{NN[0]:02d}-{nombre}-abajo.png"
                p.screenshot(path=os.path.join(SAL, f2))
                INDICE.append(f"{f2} — {desc}, parte de abajo — {como}")
            rodar(p, -7000)
            p.wait_for_timeout(500)
        except Exception:
            pass


def falta(pantalla, motivo):
    FALTAN[0] += 1
    INDICE.append(f"FALTA — {pantalla} — {motivo}")
    print(f"      FALTA {pantalla}: {motivo}", flush=True)


SOLO = r""   # solo estas pantallas (vacío = todas)
CREADAS = []


def T(nombre, fn):
    """Ejecuta una pantalla; si no se pudo, la anota como FALTA (nunca inventa otra captura en su lugar)."""
    if SOLO and not re.match(SOLO, nombre):
        return
    if u.NAVEGADOR == "chromium" and not re.match(r"(descargas|G\d|R\d)", nombre):
        return   # chromium solo corre las pantallas de las descargas y las G
    try:
        fn()
    except Exception as ex:
        falta(nombre, f"{type(ex).__name__}: {u.limpio(ex)[:150]}")


def opt(p, patron, espera=4, **kw):
    try:
        tocar(p, patron, espera=espera, **kw)
        return True
    except AssertionError:
        return False


def abrir_nuevo_san(p, espera=12):
    """Abre «Nuevo san» y termina en «¿Qué quieres hacer?», venga de donde venga (0.41.0).
    - Si «Nuevo san» ya está a la vista (el riel de la computadora, o Inicio con algo por hacer) lo toca: o abre «¿Qué quieres
      hacer?» directo o sale la hoja con tres filas («Empezar un san nuevo», «Pasar un san que ya empezó», «Unirme con un código»);
      en ese caso se toca «Empezar un san nuevo».
    - Una cuenta SIN sanes y sin nada que hacer (0.41.0): Inicio ya no trae «Nuevo san»; trae las tres filas. Se toca
      «Empezar un san nuevo».
    - Si no hay ni lo uno ni lo otro (el teléfono de una cuenta CON sanes), pasa a la pestaña «Sanes» (baja hasta verlo)
      y toca «Nuevo san»: desde ahí abre «¿Qué quieres hacer?» directo.
    Lanza AssertionError (como tocar/esperar) si algo no sale."""
    tocado = False
    if hay(p, r"^Nuevo san$"):
        try:
            tocar(p, r"^Nuevo san$", espera=3)
            tocado = True
        except AssertionError:   # Inicio acababa de cargar los sanes y lo quitó: se sigue por «Sanes»
            pass
    ya_en_fila = False   # se tocó la fila de Inicio: no hay hoja después (y la fila puede seguir un instante en pantalla)
    if not tocado and hay(p, r"^Empezar un san nuevo"):
        try:
            tocar(p, r"^Empezar un san nuevo", espera=3)
            tocado = True
            ya_en_fila = True
        except AssertionError:
            pass
    if not tocado:
        tocar(p, r"^Sanes$", espera=8)
        p.wait_for_timeout(1200)
        for _ in range(14):
            if hay(p, r"^Nuevo san$"):
                break
            rodar(p, 450)
            p.wait_for_timeout(500)
        tocar(p, r"^Nuevo san$", espera=8)
    fin = time.time() + espera
    toco_hoja = ya_en_fila
    while True:
        textos = u.leidos(p)
        if any(re.search(r"¿Qué quieres hacer\?", x) for x in textos):
            return
        if not toco_hoja and any(re.match(r"Empezar un san nuevo", x) for x in textos):
            try:
                tocar(p, r"Empezar un san nuevo", espera=5)   # la hoja de tres filas
                toco_hoja = True
            except AssertionError:   # se cerró mientras se leía: se vuelve a mirar
                pass
        if time.time() > fin:
            raise AssertionError(f"no salió «¿Qué quieres hacer?» tras «Nuevo san». Se lee: {u.volcado(p)}")
        p.wait_for_timeout(400)


def cuota_en_pagos(p, san, d, espera=12):
    """Toca en Pagos la cuota de la fecha `d` de `san`. 0.41.0: «Para ahora» sigue leyéndose «San. Cuota del jue 24 dic…»; las filas de
    «Más adelante» y «Ya pagados» llevan la fecha de título («Jueves 24 dic») y el san debajo. Sirve cualquiera de las dos formas.
    Lanza AssertionError (como tocar) si no sale."""
    mes = u.MESES3[d.month - 1]
    nombre = re.escape(san)
    tocar(p, rf"{nombre}.*Cuota del \S+ {d.day} {mes}|\S+ {d.day} {mes}[\s\S]*{nombre}", espera=espera)


def a_san(r, nombre, oscuro=False):
    p = abrir(r, oscuro=oscuro)
    tocar(p, r"^Sanes$")
    p.wait_for_timeout(1500)
    for _ in range(8):
        if opt(p, re.escape(nombre), 3):
            break
        rodar(p, 450)
        p.wait_for_timeout(600)
    else:
        tocar(p, re.escape(nombre), espera=10)
    esperar(p, r"Cobros|Empezar el san|Pasar a MiSan|Armar el san|Más opciones|¿Cómo vas a cobrar\?", espera=25)
    if hay(p, r"¿Cómo vas a cobrar\?"):   # 0.27.0: obligatoria la primera vez; se resuelve con «En efectivo»
        tocar(p, r"^En efectivo", espera=6)
        p.wait_for_timeout(2500)
        esperar(p, r"Cobros|Más opciones", espera=20)
    p.wait_for_timeout(1500)
    return p


def escribir_libre(p, etiqueta, texto):
    c = p.get_by_role("textbox", name=re.compile(etiqueta))
    c.first.click(force=True)
    p.wait_for_timeout(400)
    p.keyboard.press("Control+A")
    p.keyboard.insert_text(texto)
    p.wait_for_timeout(500)


# ---------------------------------------------------------------- la siembra
def sembrar(creadas, nav):
    G = {}
    C = cuenta("c", "Carmen Luisa", "Peña", creadas=creadas)
    J = cuenta("j", "Josué", "Batista", creadas=creadas)
    Ti = cuenta("t", "Doña Tita", "Reyes", creadas=creadas)
    W = cuenta("w", "Wilkin", "de la Cruz", creadas=creadas)
    Y = cuenta("y", "Yaritza", "Mejía", creadas=creadas)
    A = cuenta("a", "Altagracia", "Núñez", creadas=creadas)
    G.update(C=C, J=J, T=Ti, W=W, Y=Y, A=A)
    bancos = {"c": ("Banco Popular", "7801234567"), "j": ("Banreservas", "9601234567"), "t": ("Banco BHD", "1201234567"),
              "w": ("Banco Popular", "7809876543"), "y": ("Asociación Cibao", "4001234567")}
    for r in (C, J, Ti, W, Y):
        cuenta_de_cobro(r, *bancos[r.letra])
    # un comprobante de verdad (se dibuja en una página)
    import recorrido as RC
    pg = contexto(C)
    pg.goto(u.APP_URL, wait_until="load", timeout=60000)
    ruta_comp, _ = RC.imagen(pg, "jpg", 600, 800, False)
    G["comprobante"] = ruta_comp

    # --- S1: «San de la oficina», empezado, armado a mano (Carmen organiza), con comisión
    n1 = "San de la oficina"
    s1 = crear_san(C, n1, cuota=2500, cupo=6, ganancia_pct=5)
    f0 = hoy() - timedelta(days=14)
    fe = fechas_semanales(f0, 6)
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
    for i, r in enumerate((J, Ti, W, Y), start=2):
        gente.append({"nombre": f"{r.nombre} {r.apellido}", "telefono": r.telefono, "numeros": 1, "cobros": [{"n": i, "numeros": 1, "pedido": True}]})
    gente.append({"nombre": "Rafael Santana", "numeros": 1, "sin_app": True, "cobros": [{"n": 6, "numeros": 1, "pedido": True}]})
    armar(C, s1, fe, gente)
    for r in (J, Ti, W, Y):
        aceptar(s1, r)
    st, x = C.rpc("activar_san", p_san=s1)
    if st >= 300:
        C.rpc("sortear_reparto", p_san=s1)
        st, x = C.rpc("activar_san", p_san=s1)
    print(f"      S1 activar: {st} {u.msg(x)[:60] if st >= 300 else ''}", flush=True)
    G.update(s1=s1, n1=n1)
    fch = sdb(f"fechas?san_id=eq.{s1}&select=id,n,fecha&order=n")
    mid = {r.letra: miembro_de(s1, r) for r in (C, J, Ti, W, Y)}
    G["mid1"], G["fch1"] = mid, fch
    # formas de cobro (0.27.0): Tita cobra en efectivo; las demás por transferencia. Si el servidor aún no las pide, no pasa nada.
    for r in (C, J, W, Y):
        r.rpc("elegir_forma_de_cobro", p_san=s1, p_forma="transferencia")
    Ti.rpc("elegir_forma_de_cobro", p_san=s1, p_forma="efectivo")
    if len(fch) >= 4:
        f1, f2, f3 = fch[0]["id"], fch[1]["id"], fch[2]["id"]
        # fecha 1 (cobra Carmen): Josué con comprobante y Tita sin él esperan confirmación; Wilkin ya confirmado; Yaritza falta
        pj = pagar(J, f1, mid["c"], ruta_comp)
        G["pj"] = pj
        pt = pagar(Ti, f1, mid["c"], ruta_comp)
        pw = pagar(W, f1, mid["c"], ruta_comp)
        confirmar(C, pw)
        # fecha 2 (cobra Josué): Carmen y Tita confirmados; Wilkin con comprobante esperando; Yaritza falta
        pc = pagar(C, f2, mid["j"], ruta_comp)
        confirmar(J, pc)
        pt2 = pagar(Ti, f2, mid["j"], ruta_comp)
        confirmar(J, pt2)
        pw2 = pagar(W, f2, mid["j"], ruta_comp)
        # fecha 3 (cobra Tita, hoy): Carmen todavía debe (le toca pagar)
        # cambio de turno: Yaritza (fecha 5) y Wilkin (fecha 4), aceptado por Wilkin, falta que apruebe Carmen
        f4, f5 = fch[3]["id"], fch[4]["id"]
        st, cid = Y.rpc("pedir_cambio", p_fecha_mia=f5, p_con_miembro=mid["w"], p_fecha_suya=f4)
        if st < 300:
            ca = sdb(f"cambios_turno?san_id=eq.{s1}&select=id&order=creado.desc&limit=1")
            if ca:
                W.rpc("responder_cambio", p_cambio=ca[0]["id"], p_acepta=True)
        else:
            print(f"      cambio de turno: {st} {u.msg(cid)[:60]}", flush=True)
        # división: Wilkin pide llevar medio número con Altagracia
        for cuanto in (1, 0.5):
            st, did = W.rpc("pedir_division", p_san=s1, p_nombre="Altagracia Núñez", p_telefono=A.telefono, p_numeros=cuanto)
            nota(f"pedir_division en «San de la oficina» (igual para todos, 1 número por persona), Wilkin, p_numeros={cuanto}: HTTP {st}" + (f" — «{u.msg(did)[:120]}»" if st >= 300 else " — aceptada"))
            if st < 300:
                break
        print(f"      división: {st} {u.msg(did)[:70] if st >= 300 else ''}", flush=True)
        # recordatorio de Josué a Yaritza
        J.rpc("recordar_pago", p_fecha=f2, p_de_miembro=mid["y"])
        # un recordatorio de Carmen a Yaritza
        C.rpc("recordar_pago", p_fecha=f1, p_de_miembro=mid["y"])

    # --- S2: «Las muchachas del barrio»: organiza Josué; Carmen, Tita y Wilkin son miembros
    n2 = "Las muchachas del barrio"
    s2 = crear_san(J, n2, cuota=1000, cupo=4, primer_pago=(hoy() - timedelta(days=7)).isoformat())
    cl2 = clave_de(s2)
    for r in (C, Ti, W):
        r.rpc("unirse_con_clave", p_clave=cl2, p_numeros=1)
    J.rpc("sortear_reparto", p_san=s2)
    st, x = J.rpc("activar_san", p_san=s2)
    print(f"      S2 activar: {st}", flush=True)
    G.update(s2=s2, n2=n2)
    for r in (J, C, Ti):
        r.rpc("elegir_forma_de_cobro", p_san=s2, p_forma="transferencia")
    # (Wilkin no elige forma: así ve «¿Cómo vas a cobrar…?» si la versión publicada ya la pide)

    # --- S3: «San de Navidad» en formación, armado con 6 personas (unas con app, otras sin)
    for n3, clave_g in (("San de Navidad", "3"), ("San de Reyes", "8")):
        s3 = crear_san(C, n3, cuota=1500, cupo=6, primer_pago=(hoy() + timedelta(days=30)).isoformat())
        g3 = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]}]
        for i, r in enumerate((J, Ti, W), start=2):
            g3.append({"nombre": f"{r.nombre} {r.apellido}", "telefono": r.telefono, "numeros": 1, "cobros": [{"n": i, "numeros": 1, "pedido": True}]})
        g3.append({"nombre": "Rosa Elena Díaz", "numeros": 1, "sin_app": True, "cobros": [{"n": 5, "numeros": 1, "pedido": True}]})
        g3.append({"nombre": "Pedro Pablo Cruz", "numeros": 1, "sin_app": True, "cobros": [{"n": 6, "numeros": 1, "pedido": True}]})
        try:
            armar(C, s3, fechas_semanales(hoy() + timedelta(days=30), 6), g3)
        except Exception as ex:
            print(f"      S3 sin armar: {u.limpio(ex)[:80]}", flush=True)
        G.update(**{f"s{clave_g}": s3, f"n{clave_g}": n3})

    # --- S4: san por números con tope de personas (3 de 3) y números libres
    n4 = "Tanda por números"
    try:
        s4 = crear_san(C, n4, modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=3, orden="a_mano",
                       tope_personas=3, medios=False, mis_numeros=2, primer_pago=(hoy() + timedelta(days=14)).isoformat(), cuota=1000)
        cl4 = clave_de(s4)
        J.rpc("unirse_con_clave", p_clave=cl4, p_numeros=2)
        Ti.rpc("unirse_con_clave", p_clave=cl4, p_numeros=1)
        G.update(s4=s4, n4=n4, cl4=cl4)
        st, did = J.rpc("pedir_division", p_san=s4, p_nombre="Altagracia Núñez", p_telefono=A.telefono, p_numeros=1)
        nota(f"pedir_division en «Tanda por números» (por números, tope 3), Josué (no organiza, lleva 2), p_numeros=1: HTTP {st}" + (f" — «{u.msg(did)[:120]}»" if st >= 300 else " — aceptada"))
        # (con el tope de personas lleno la división no cabe: queda como evidencia)
    except Exception as ex:
        print(f"      S4 sin crear: {u.limpio(ex)[:80]}", flush=True)

    # --- S7: san por números SIN tope de personas, para la división (Josué lleva 2 y reparte 1)
    n7 = "Tanda de fin de año"
    try:
        s7 = crear_san(C, n7, modalidad="por_numeros", cupo=6, numeros_por_fecha=2, tope_por_persona=3, orden="a_mano",
                       medios=False, mis_numeros=2, primer_pago=(hoy() + timedelta(days=14)).isoformat(), cuota=1000)
        cl7 = clave_de(s7)
        J.rpc("unirse_con_clave", p_clave=cl7, p_numeros=2)
        G.update(s7=s7, n7=n7)
        st, did = J.rpc("pedir_division", p_san=s7, p_nombre="Altagracia Núñez", p_telefono=A.telefono, p_numeros=1)
        nota(f"pedir_division en «{n7}» (por números, sin tope de personas), Josué (no organiza, lleva 2), p_numeros=1: HTTP {st}" + (f" — «{u.msg(did)[:120]}»" if st >= 300 else " — aceptada"))
        if st < 300:
            dv = sdb(f"divisiones?san_id=eq.{s7}&select=clave,estado,numeros&limit=1")
            G["div4"] = dv[0] if dv else None
    except Exception as ex:
        print(f"      S7 sin crear: {u.limpio(ex)[:80]}", flush=True)

    # --- S5: san abierto por enlace (para la invitación)
    n5 = "San de los compadres"
    s5 = crear_san(C, n5, cuota=2000, cupo=8, primer_pago=(hoy() + timedelta(days=21)).isoformat())
    G.update(s5=s5, n5=n5, cl5=clave_de(s5))
    n6 = "San de los vecinos"
    s6 = crear_san(C, n6, cuota=1500, cupo=8, primer_pago=(hoy() + timedelta(days=21)).isoformat())
    G.update(s6=s6, n6=n6, cl6=clave_de(s6))

    # --- cuentas para «Tus datos» y «Antes de seguir, tu celular»
    G["K"] = cuenta("k", "Marisol", "Ferreira", creadas=creadas)
    G["Z"] = cuenta("z", "", "", celular=False, con_nombre=False, creadas=creadas)
    try:
        G["N"] = cuenta("n", "Nelson", "Ureña", celular=False, creadas=creadas)
    except Exception as ex:
        print(f"      cuenta sin celular: {u.limpio(ex)[:60]}", flush=True)
    return G


# ---------------------------------------------------------------- las pantallas
def descargas(G):
    """Descargas de verdad (sin ganchos): ¿pide descarga?, nombre, bytes, ¿zip con xl/workbook.xml?, aviso «Descargamos…», pageerror y pantalla viva después."""
    C, K, n1 = G["C"], G["K"], G["n1"]
    ev = {"errores": []}
    resumen = []

    def enganchar(p):
        p.on("pageerror", lambda e: ev["errores"].append(str(e)[:200]))

    def bajar(p, etiqueta, accion, guardar=None):
        ev["errores"].clear()
        d = None
        try:
            with p.expect_download(timeout=9000) as info:
                accion()
            d = info.value
        except Exception as ex:
            motivo = u.limpio(ex)[:90]
        else:
            motivo = ""
        fila = {"etiqueta": etiqueta}
        if d is not None:
            ruta = f"/tmp/desc-{u.NAVEGADOR}-{len(resumen)}.bin"
            d.save_as(ruta)
            fila["nombre"] = d.suggested_filename
            fila["bytes"] = os.path.getsize(ruta)
            fila["zip"] = zipfile.is_zipfile(ruta)
            if fila["zip"]:
                with zipfile.ZipFile(ruta) as z:
                    fila["workbook"] = "xl/workbook.xml" in z.namelist()
            if guardar:
                import shutil
                shutil.copy(ruta, guardar)
        else:
            fila["sin_descarga"] = motivo
        p.wait_for_timeout(1500)
        fila["aviso"] = bool(hay(p, r"[Dd]escargamos"))
        fila["pageerror"] = list(ev["errores"])[:2]
        resumen.append(fila)
        nota(f"[Descarga {u.NAVEGADOR}] {etiqueta}: " + (
            f"descarga «{fila['nombre']}», {fila['bytes']} bytes, " + ("zip" if fila["zip"] else "NO es zip") + (", con xl/workbook.xml" if fila.get("workbook") else ", SIN xl/workbook.xml")
            if d is not None else f"NO pidió descarga ({fila['sin_descarga']})") +
            f"; aviso «Descargamos…»: {'sí' if fila['aviso'] else 'no'}; pageerror: {' || '.join(fila['pageerror']) or 'ninguno'}")
        return fila

    def viva(p, etiqueta, patron_toque, patron_nuevo):
        """Tras la descarga, tocar otra cosa y ver que responde."""
        try:
            antes = " | ".join(u.leidos(p))[:200]
            ok = opt(p, patron_toque, 5)
            p.wait_for_timeout(1500)
            ahora = " | ".join(u.leidos(p))[:200]
            sigue = ok and (hay(p, patron_nuevo) or ahora != antes)
        except Exception as ex:
            sigue = False
        nota(f"[Descarga {u.NAVEGADOR}] {etiqueta}: la pantalla {'sigue respondiendo' if sigue else 'NO respondió'} al tocar otra cosa después de descargar")
        return sigue

    def hasta_excel():
        p = contexto(K, gancho=False)
        K.pagina = p
        enganchar(p)
        u.abrir_app(K)
        esperar(p, r"Hola, ", espera=25)
        p.wait_for_timeout(1200)
        abrir_nuevo_san(p)
        p.wait_for_timeout(2500)
        tocar(p, r"Traerlo de Excel", espera=12)
        p.wait_for_timeout(1500)
        esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
        return p

    # b. /importar → «Descargar la plantilla»
    try:
        p = hasta_excel()
        tocar(p, r"Sí, la subo ahora", espera=8)
        esperar(p, r"Traer desde Excel", espera=15)
        opt(p, r"^Subir archivo", 6)
        p.wait_for_timeout(1000)
        f = bajar(p, "b. /importar → «Descargar la plantilla»", lambda: tocar(p, r"Descargar la plantilla$", espera=8), guardar=f"/tmp/plantilla-real-{u.NAVEGADOR}.xlsx")
        foto(p, "descarga-importar", "/importar tras «Descargar la plantilla»", "Nuevo san → Traerlo de Excel → Sí, la subo ahora → Subir archivo", abajo=False)
        viva(p, "b", r"Pegar desde Excel|^Pegar", r"Pegar|Elegir")
    except Exception as ex:
        nota(f"[Descarga {u.NAVEGADOR}] el tramo b se cortó: {u.limpio(ex)[:200]}")
    # a. «Todavía no: descargar el modelo»
    try:
        p = hasta_excel()
        bajar(p, "a. «Todavía no: descargar el modelo»", lambda: tocar(p, r"Todavía no: descargar (el modelo|la plantilla)", espera=8))
        foto(p, "descarga-modelo", "Paso a paso tras «Todavía no: descargar el modelo»", "Nuevo san → Traerlo de Excel", abajo=False)
        viva(p, "a", r"Sí, la subo ahora", r"Traer desde Excel")
    except Exception as ex:
        nota(f"[Descarga {u.NAVEGADOR}] el tramo a se cortó: {u.limpio(ex)[:200]}")
    # c y d. en un san con pagos
    try:
        q = contexto(C, gancho=False)
        C.pagina = q
        enganchar(q)
        u.abrir_app(C)
        opt(q, r"^Acepto y sigo$", 6)
        esperar(q, r"Hola, ", espera=25)
        tocar(q, r"^Sanes$")
        q.wait_for_timeout(1500)
        for _ in range(3):
            rodar(q, -3000)
        hallado = False
        for _ in range(14):
            if opt(q, re.escape(n1), 3):
                hallado = True
                break
            rodar(q, 350)
            q.wait_for_timeout(600)
        nota(f"[Descarga {u.NAVEGADOR}] lista de Sanes: «{n1}» " + ("encontrado al rodar la lista" if hallado else "NO encontrado; se lee: " + " | ".join(x[:30] for x in u.leidos(q))[:200]))
        esperar(q, r"Cobros|Más opciones|¿Cómo vas a cobrar\?", espera=25)
        if hay(q, r"¿Cómo vas a cobrar\?"):
            esperar(q, r"En San R9[^,]*,", espera=6)   # 0.38.1: el san va en el texto de abajo
            tocar(q, r"^En efectivo", espera=6)
            q.wait_for_timeout(2500)
            esperar(q, r"Cobros|Más opciones", espera=20)
        q.wait_for_timeout(1500)
        tocar(q, r"^Más opciones$", espera=8)
        q.wait_for_timeout(1200)
        foto(q, "descarga-menu-san", "Menú ⋮ del san con «Descargar Excel del san (cuadre)»", "san → Más opciones", abajo=False)
        bajar(q, "c. ⋮ → «Descargar Excel del san (cuadre)»", lambda: tocar(q, r"Descargar Excel (completo )?del san|Descargar Excel completo", espera=8))
        foto(q, "descarga-excel-del-san", "Tras «Descargar Excel del san (cuadre)»", "san → Más opciones", abajo=False)
        viva(q, "c", r"^Pagos$|^Miembros$|^Ahora$", r"Miembros|Ahora|Pagos")
        # d. Cuadre del san
        if not hay(q, r"Cuadre del san") :
            opt(q, r"^Más opciones$", 6)
            q.wait_for_timeout(1000)
        tocar(q, r"^Cuadre del san$|^Mi cuadre$", espera=8)
        q.wait_for_timeout(2500)
        esperar(q, r"Descargar (el|este) cuadre", espera=15)
        foto(q, "descarga-cuadre", "Cuadre del san con «Descargar el cuadre»", "san → Más opciones → Cuadre del san", abajo=False)
        bajar(q, "d. Cuadre del san → «Descargar el cuadre»", lambda: tocar(q, r"^Descargar (el|este) cuadre", espera=8))
        viva(q, "d", r"^Volver$|^Atrás$", r"Cobros|Más opciones")
    except Exception as ex:
        nota(f"[Descarga {u.NAVEGADOR}] el tramo c/d se cortó: {u.limpio(ex)[:240]}")


def pasos(G):
    C, J, Ti, W, Y, A = (G[k] for k in ("C", "J", "T", "W", "Y", "A"))
    K = G["K"]
    s1, n1, n2, n3, n4, n5 = G["s1"], G["n1"], G["n2"], G["n3"], G.get("n4"), G["n5"]
    fch = G["fch1"]

    T("descargas de verdad", lambda: descargas(G))

    # ---- entrada y registro
    def entrar():
        p = contexto(C, sesion=False)
        C.pagina = p
        p.goto(u.APP_URL, wait_until="load", timeout=60000)
        u.listo(p)
        p.wait_for_timeout(1500)
        esperar(p, r"Enviarme el código|Entrar|correo", espera=15)
        foto(p, "entrar", "Pantalla de entrada, sin sesión", "abrir la app sin cuenta")
    T("entrar", entrar)

    def terminos_datos():
        r = G["Z"]
        p = contexto(r)
        r.pagina = p
        p.goto(u.APP_URL, wait_until="load", timeout=60000)
        u.listo(p)
        p.wait_for_timeout(2000)
        esperar(p, r"Acepto y sigo|Tus datos", espera=15)
        if hay(p, r"Acepto y sigo"):
            foto(p, "terminos", "Términos «Antes de seguir» de una cuenta recién creada", "primera entrada de una cuenta nueva", abajo=False)
            tocar(p, r"^Acepto y sigo$")
            p.wait_for_timeout(2500)
        esperar(p, r"Tus datos", espera=15)
        foto(p, "tus-datos", "«Tus datos» de una cuenta nueva (nombre, celular personal obligatorio, términos), sin llenar", "cuenta nueva sin nombre ni celular")
    T("términos / tus datos", terminos_datos)

    def celular():
        r = G.get("N")
        if r is None:
            raise RuntimeError("no se pudo crear una cuenta sin celular")
        p = contexto(r)
        r.pagina = p
        u.abrir_app(r, "#/u/" + G["cl6"].replace("-", "").upper())
        p.wait_for_timeout(2500)
        esperar(p, r"te invitó a formar parte|te invita a su san", espera=15)
        tocar(p, r"^Aceptar invitación$")
        p.wait_for_timeout(1500)
        opt(p, r"^Sí, entrar$", 5)
        p.wait_for_timeout(2500)
        leido = u.volcado(p, 200)
        if not hay(p, r"celular"):
            nota("Aceptar invitación con una cuenta SIN celular: no pidió el celular; se lee: " + leido)
            raise RuntimeError("no pidió el celular: " + leido[:120])
        foto(p, "celular-al-aceptar", "Aceptar una invitación con una cuenta sin celular: pide «Tu celular personal» (0.27.0)", "enlace del san → Aceptar invitación → Sí, entrar, con una cuenta sin celular", abajo=False)
    T("celular al aceptar una invitación (0.27.0)", celular)

    # ---- principal (Carmen)
    def principal():
        p = abrir(C)
        foto(p, "inicio", "Inicio de quien organiza: «Te toca» con cuotas por pagar y pagos por confirmar, y sus sanes", "Inicio")
        for tab, nombre, desc in (("Sanes", "sanes", "Sanes: la lista de sus 5 sanes"), ("Pagos", "pagos", "Pagos: «Para ahora», «Más adelante» y lo por confirmar"),
                                  ("Perfil", "perfil", "Perfil")):
            T(nombre, lambda tab=tab, nombre=nombre, desc=desc: (tocar(p, rf"^{tab}$"), p.wait_for_timeout(2000), foto(p, nombre, desc, f"pestaña {tab}")))
        def avisos():
            tocar(p, r"^Inicio$")
            p.wait_for_timeout(1500)
            tocar(p, r"^Avisos", espera=8)
            p.wait_for_timeout(2500)
            foto(p, "avisos", "Avisos: invitaciones aceptadas, pagos, cambio de turno, división y recordatorios", "campana «Avisos» en Inicio")
        T("avisos", avisos)
    T("principal", principal)

    # ---- crear
    def calculadora():
        p = abrir(C)
        tocar(p, r"^Calculadora", espera=10)
        esperar(p, r"Calculadora de san")
        tocar(p, r"^Semanal$")
        for _ in range(5):
            tocar(p, r"^Más$", espera=3)
            p.wait_for_timeout(200)
        p.wait_for_timeout(800)
        foto(p, "calculadora", "Calculadora de san: 10 números × RD$1,000 semanal con comisión de 5 %", "Inicio → Calculadora (semanal, comisión 5 %)")
    T("calculadora", calculadora)

    def marcas(p):
        """Cuántos píxeles de color hay en la columna derecha de las opciones (se cuenta en la página): el ✓ de «elegida» es un icono en el color principal."""
        import base64
        b64 = base64.b64encode(p.screenshot()).decode()
        return p.evaluate("""async (b64) => {
          const im = new Image(); im.src = 'data:image/png;base64,' + b64; await im.decode();
          const c = document.createElement('canvas'); c.width = im.width; c.height = im.height;
          const g = c.getContext('2d'); g.drawImage(im, 0, 0);
          const k = im.width / 390; let n = 0;
          const d = g.getImageData(Math.floor(325 * k), Math.floor(120 * k), Math.floor(60 * k), Math.floor(520 * k)).data;
          const w = Math.floor(60 * k), h = Math.floor(520 * k);
          for (let y = 0; y < h; y++) { let run = 0;
            for (let x = 0; x < w; x++) { const i = (y * w + x) * 4;
              if (Math.max(d[i], d[i+1], d[i+2]) - Math.min(d[i], d[i+1], d[i+2]) > 70) { run++; if (run >= 14) n++; } else run = 0; } }
          return n; }""", b64)

    def medir_san(r, nombre, esperado):
        filas = sdb(f"sanes?organizadora_id=eq.{r.id}&nombre=eq.{urllib.parse.quote(nombre)}&select=*&order=creado.desc&limit=1") or []
        if not filas and nombre.endswith(" II"):
            filas = sdb(f"sanes?organizadora_id=eq.{r.id}&nombre=eq.{urllib.parse.quote(nombre[:-3])}&select=*&order=creado.desc&limit=1") or []
            if filas:
                nota(f"[Paso a paso] el san quedó con el nombre ORIGINAL «{nombre[:-3]}»: la edición del nombre desde el resumen no se aplicó")
                nombre = nombre[:-3]
        if not filas:
            nota(f"[Paso a paso] en la base NO hay un san «{nombre}» de esta cuenta")
            falta(f"crear san ({nombre})", "no se creó en la base")
            return None
        s = filas[0]
        vistos = {k: v for k, v in s.items() if v is not None and not re.search(r"(^id$|_id$|^creado|^actualizado|clave|codigo)", k)}
        nota(f"[Paso a paso] «{nombre}» en la base: " + json.dumps(vistos, ensure_ascii=False, default=str)[:520])
        mal = [f"{k}: esperado {v}, hay {s.get(k)}" for k, v in esperado.items() if str(s.get(k)) != str(v)]
        nota(f"[Paso a paso] «{nombre}» contra lo respondido: " + ("todo coincide (" + ", ".join(esperado) + ")" if not mal else "NO coincide: " + "; ".join(mal)))
        return s

    def paso_a_paso(r, rama, nombre, clave, esperado_extra=None):
        p = abrir(r)
        n_foto = [0]
        vistas = []
        def ver(titulo, desc, abajo=False):
            n_foto[0] += 1
            foto(p, f"pap-{clave}-{n_foto[0]:02d}", f"Paso a paso ({rama}): {desc}", "Nuevo san → Crear un san → …", abajo=abajo)
        abrir_nuevo_san(p)
        esperar(p, r"¿Qué quieres hacer\?", espera=12)
        ver("qué", "«¿Qué quieres hacer?»")
        tocar(p, r"Crear un san")
        p.wait_for_timeout(2000)
        def opcion(patron, dato=None):
            """Una pregunta de opciones: ✓ antes de tocar (debe ser ninguno), toca, avanza."""
            antes = marcas(p)
            ver("", f"«{vistas[-1]}» (antes de elegir; píxeles de ✓: {antes})")
            nota(f"[Paso a paso] ({rama}) «{vistas[-1]}»: sin elegir, píxeles de ✓ = {antes} " + ("(sin ✓: bien)" if antes < 60 else "(HAY ✓ antes de responder: mal)"))
            tocar(p, patron, espera=8)
            p.wait_for_timeout(1500)
        def seguir():
            tocar(p, r"^Seguir$|^Guardar y volver$", espera=8)
            p.wait_for_timeout(1500)
        giro = {"atras_hecho": False}
        quedan = 20
        titulo_r = r"¿Cómo se llama tu san\?|¿Todos llevan lo mismo\?|¿De cuánto es|¿Cada cuánto se paga\?|¿Cuándo es el primer pago\?|¿Cuántas personas son\?|¿Cuántos números tiene el san\?|En cada fecha, ¿cuántos números cobran\?|¿Cuántos números puede llevar una persona\?|¿Quién reparte los números\?|¿Cómo se decide quién cobra primero\?|¿Cuándo se rifa\?|¿A quién se le paga la cuota\?|¿Cobras comisión por organizar\?|Así queda tu san"
        while quedan > 0:
            quedan -= 1
            leido = u.leidos(p)
            t = next((x for x in leido for m in [re.search(titulo_r, x)] if m), None)
            if t is None:
                p.wait_for_timeout(1500)
                if not any(re.search(titulo_r, x) for x in u.leidos(p)):
                    falta(f"paso a paso ({rama})", "no se reconoce la pregunta: " + " | ".join(x[:40] for x in u.leidos(p))[:200])
                    return None
                continue
            m = re.search(titulo_r, t).group(0)
            vistas.append(m)
            if m.startswith("Así queda"):
                break
            if m.startswith("¿Cómo se llama"):
                ver("", "«¿Cómo se llama tu san?»")
                escribir_libre(p, r"Nombre del san", nombre)
                seguir()
            elif m.startswith("¿Todos llevan"):
                opcion(r"^No, cada quien" if rama == "por números" else r"^Sí, todos pagan")
            elif m.startswith("¿De cuánto es"):
                ver("", f"«{m}»")
                escribir_libre(p, r"Cuota en RD|Cada número paga", "2500")
                seguir()
            elif m.startswith("¿Cada cuánto"):
                ver("", "«¿Cada cuánto se paga?»")
                opt(p, r"^Mensual\b", 5)
                p.wait_for_timeout(800)
                seguir()
            elif m.startswith("¿Cuándo es el primer"):
                ver("", "«¿Cuándo es el primer pago?»")
                seguir()
            elif m.startswith("¿Cuántas personas") or m.startswith("¿Cuántos números tiene"):
                ver("", f"«{m}»")
                escribir_libre(p, r"^Personas|^Números", "8" if rama == "por números" else "6")
                seguir()
            elif m.startswith("En cada fecha"):
                # G3 (0.32.2): sin opción marcada; «Varios» ofrece botones calculados («N por fecha · M fechas»)
                antes_g3 = marcas(p)
                ver("", "«En cada fecha, ¿cuántos números cobran?» al entrar (sin opción marcada)")
                leido_g3 = " | ".join(x[:60] for x in u.leidos(p))[:260]
                nota(f"[Paso a paso] G3 ({rama}) al entrar: {leido_g3}")
                tocar(p, r"^Varios en la misma fecha", espera=8)
                p.wait_for_timeout(1500)
                ver("", "G3: tras «Varios en la misma fecha»: botones «N por fecha · M fechas»")
                botones = [x.split("\n")[0] for x in u.leidos(p) if re.search(r"por fecha ·", x)]
                nota(f"[Paso a paso] G3 ({rama}) botones calculados con 8 números: {botones or 'NINGUNO → MAL'}; ✓ antes de tocar «Varios»: " + ("ninguno → BIEN" if antes_g3 < 60 else "HAY ✓ → MAL") + "; los botones calculados salen sin ✓ (el ✓ que se ve es el de «Varios»)")
                tocar(p, r"^4 por fecha", espera=8)
                p.wait_for_timeout(1500)
            elif m.startswith("¿Cuántos números puede"):
                opcion(r"^Hasta \d+ número|^Los que quiera")
            elif m.startswith("¿Quién reparte"):
                opcion(r"^Yo los asigno")
            elif m.startswith("¿Cómo se decide"):
                opcion(r"^Se rifa en cada entrega")
            elif m.startswith("¿Cuándo se rifa"):
                nota(f"[Paso a paso] ({rama}) SE PREGUNTÓ «¿Cuándo se rifa?» (0.32.1 dice que ya no)")
                falta(f"paso a paso ({rama})", "se preguntó «¿Cuándo se rifa?»")
                ver("", "«¿Cuándo se rifa?» (no debería salir)")
                opt(p, r"^Al reunir el dinero", 5)
                p.wait_for_timeout(1200)
            elif m.startswith("¿A quién se le paga"):
                opcion(r"^A mí, y yo entrego")
            elif m.startswith("¿Cobras comisión"):
                ver("", "«¿Cobras comisión por organizar?»")
                # (ii) atrás: la pregunta anterior debe salir con ✓ y con «Seguir»
                if not giro["atras_hecho"]:
                    giro["atras_hecho"] = True
                    tocar(p, r"^Volver$|^Atrás$", espera=8)
                    p.wait_for_timeout(1500)
                    ant = next((x for x in u.leidos(p) if re.search(titulo_r, x)), "?")
                    c_marca = marcas(p)
                    nota(f"[Paso a paso] ({rama}) con «Atrás» desde la comisión se vuelve a «{ant[:50]}»: píxeles de ✓ = {c_marca} " + ("(sale ✓: bien)" if c_marca >= 60 else "(NO sale ✓: mal)") + "; botón «Seguir»: " + ("sí" if hay(p, r"^Seguir$") else "NO"))
                    ver("", f"al volver con «Atrás» a «{ant[:40]}» (con ✓ y «Seguir»)")
                    seguir()
                    continue
                opcion(r"^No\b")
        else:
            falta(f"paso a paso ({rama})", "no se llegó al resumen")
            return None
        p.wait_for_timeout(1500)
        nota(f"[Paso a paso] ({rama}) preguntas, en orden: " + " > ".join(x.rstrip('?¿')[:28] for x in vistas) + "; «¿Cuándo se rifa?» preguntada: " + ("SÍ" if any(x.startswith("¿Cuándo se rifa") for x in vistas) else "no") + "; «Cuándo se rifa» en el resumen: " + ("sí" if hay(p, r"Cuándo se rifa") else "no"))
        leido = " | ".join(x[:46] for x in u.leidos(p))[:520]
        nota(f"[Paso a paso] ({rama}) resumen: {leido}")
        foto(p, f"pap-{clave}-resumen", f"Paso a paso ({rama}): «Así queda tu san» (cerrado)", "… → última pregunta", abajo=True)
        opt(p, r"^Más opciones$", 6)
        p.wait_for_timeout(1200)
        rodar(p, 600)
        p.wait_for_timeout(600)
        foto(p, f"pap-{clave}-mas-opciones", f"Paso a paso ({rama}): resumen con «Más opciones» abierto", "resumen → Más opciones", abajo=True)
        rodar(p, -3000)
        opt(p, r"^Más opciones$", 6)
        p.wait_for_timeout(800)
        # editar una fila desde el resumen y volver
        nuevo = nombre + " II"
        tocar(p, r"^Nombre\b", espera=8)
        p.wait_for_timeout(1500)
        edit_ok = hay(p, r"¿Cómo se llama tu san\?|Cambiar el nombre")
        foto(p, f"pap-{clave}-editar", f"Paso a paso ({rama}): editar «Nombre» desde el resumen", "resumen → fila «Nombre»")
        escribir_libre(p, r"Nombre del san", nuevo)
        seguir()
        volvio = hay(p, r"Así queda tu san") and hay(p, re.escape(nuevo))
        nota(f"[Paso a paso] ({rama}) editar «Nombre» desde el resumen: abrió la pregunta: {'sí' if edit_ok else 'NO'}; volvió al resumen con el nombre nuevo: {'sí' if volvio else 'NO'}")
        foto(p, f"pap-{clave}-vuelve", f"Paso a paso ({rama}): de vuelta en el resumen con el nombre editado", "pregunta → Seguir", abajo=False)
        nombre = nuevo
        tocar(p, r"^Crear san$", espera=8)
        p.wait_for_timeout(4000)
        p.wait_for_timeout(2500)
        nota(f"[Paso a paso] ({rama}) tras «Crear san» se lee: " + " | ".join(x[:50] for x in u.leidos(p))[:200])
        foto(p, f"pap-{clave}-creado", f"Paso a paso ({rama}): tras «Crear san»", "resumen → Crear san")
        esperado = {"nombre": nombre, **(esperado_extra or {})}
        fila_san = medir_san(r, nombre, esperado)
        G["pap_" + clave] = fila_san
        return p

    def asistente():
        p = paso_a_paso(K, "igual para todos", "San de la familia", "igual", {"frecuencia": "mensual", "cuota": 2500, "cupo": 6, "ganancia": 0})
        if p is None:
            return
        def enlace():
            tocar(p, r"^Con un enlace", espera=8)
            esperar(p, r"Invita con el enlace", espera=12)
            p.wait_for_timeout(1500)
            foto(p, "invita-enlace", "«Invita con el enlace»: el enlace del san, «Enviar por WhatsApp» y «Copiar el mensaje»", "¿Cómo vas a llenar? → Con un enlace")
        if hay(p, r"¿Cómo vas a llenar tu san\?"):
            T("invita con el enlace", enlace)
    T("G2 paso a paso: igual para todos", asistente)
    T("G3 paso a paso: por números", lambda: paso_a_paso(W, "por números", "Tanda de los jueves", "numeros", {"modalidad": "por_numeros", "frecuencia": "mensual", "cuota": 2500, "cupo": 8, "numeros_por_fecha": 4, "ganancia": 0, "pago_via": "organizadora"}))

    def armar_s3():
        p = a_san(C, n3)
        for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
            if opt(p, patron, 5):
                break
        esperar(p, r"Armar el san", espera=25)
        p.wait_for_timeout(1500)
        foto(p, "armar-6-personas", "Armar el san con 6 personas (tres con app invitadas, dos sin app, y quien organiza)", "San de Navidad → Personas y fechas")
        def hoja():
            tocar(p, r"^Agregar persona$", espera=10)
            esperar(p, r"Agregar y poner otra|Con su enlace", espera=12)
            p.wait_for_timeout(1000)
            foto(p, "hoja-agregar-persona", "Hoja «Agregar persona» (nombre, celular, «La llevo yo»)", "Armar → Agregar persona", abajo=False)
            p.keyboard.press("Escape")
            p.wait_for_timeout(1000)
            if hay(p, r"Agregar y poner otra|Con su enlace"):
                opt(p, r"^Cerrar$", 3)
                p.wait_for_timeout(800)
        T("hoja agregar persona", hoja)
        def invita_app():
            p = a_san(C, G["n8"])
            for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
                if opt(p, patron, 5):
                    break
            esperar(p, r"Armar el san", espera=25)
            p.wait_for_timeout(1500)
            nota("Armar (San de Reyes, 6 personas) antes de «Listo», se lee: " + " | ".join(x[:50] for x in u.leidos(p))[:300])
            if not opt(p, r"^Listo|^Guardar y seguir después", 12):
                nota("«Listo» en Armar no se pudo tocar por su nombre; se toca por coordenadas (barra de abajo)")
                p.touchscreen.tap(195, 808)
            p.wait_for_timeout(3500)
            nota("Después de tocar «Listo» en Armar, se lee: " + " | ".join(x[:50] for x in u.leidos(p))[:300])
            if not hay(p, r"Manda a cada persona su enlace|Invita a quienes tienen la app"):
                foto(p, "armar-tras-listo", "Armar tras tocar «Listo»: no salió «Invita a quienes tienen la app» (queda lo que se ve)", "Armar → Listo", abajo=False)
            esperar(p, r"Manda a cada persona su enlace|Invita a quienes tienen la app", espera=8)
            foto(p, "invitaciones", "Pantalla «Invitaciones» (una fila por persona con la app: estado, «Enviar invitación», «Copiar su mensaje») al dar «Listo» en Armar", "Armar → Listo")
            capturado(p)
            for i in range(3):
                def inv(i=i):
                    tocar(p, r"^Enviar invitación$", espera=5, indice=i)
                    p.wait_for_timeout(1200)
                    leer_capturas(p, f"Pantalla «Invitaciones» → «Enviar invitación» (persona {i + 1}, con celular)")
                T(f"mensaje: invita a quienes tienen la app ({i + 1})", inv)
        T("invita a quienes tienen la app", invita_app)
    T("armar", armar_s3)

    def libres():
        if not n4:
            raise RuntimeError("el san por números con tope no se pudo crear")
        p = a_san(C, n4)
        for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
            if opt(p, patron, 5):
                break
        esperar(p, r"Armar el san", espera=25)
        p.wait_for_timeout(1500)
        for _ in range(4):
            if hay(p, r"números? libres?"):
                break
            rodar(p, 400)
            p.wait_for_timeout(600)
        if not hay(p, r"números? libres?"):
            raise RuntimeError("no sale el aviso de números libres")
        foto(p, "armar-numeros-libres", "Armar con el tope de personas lleno y el aviso «Quedan N números libres»", "Tanda por números → Personas y fechas", abajo=False)
    T("armar con números libres", libres)

    # ---- san empezado: quien organiza (Carmen)
    def cobros_org():
        p = a_san(C, n1)
        foto(p, "san-cobros-organiza", "San empezado visto por quien organiza: «Cobros» con su turno y las tarjetas «Cambios de turno» y «Divisiones»", "Sanes → San de la oficina → Cobros")
        T("ahora", lambda: (tocar(p, r"^Ahora$"), p.wait_for_timeout(2000), foto(p, "san-ahora", "Pestaña «Ahora» del san", "san → Ahora")))
        T("miembros", lambda: (tocar(p, r"^Miembros$"), p.wait_for_timeout(2000), foto(p, "san-miembros", "Pestaña «Miembros» del san", "san → Miembros")))
        def menu():
            tocar(p, r"^Cobros$")
            p.wait_for_timeout(1000)
            tocar(p, r"^Más opciones$", espera=8)
            p.wait_for_timeout(1200)
            foto(p, "san-menu", "Menú ⋮ abierto (quien organiza)", "san → Más opciones", abajo=False)
            p.keyboard.press("Escape")
            p.wait_for_timeout(800)
        T("menú del san", menu)
        def cambios():
            tocar(p, r"^Cobros$")
            rodar(p, -4000)
            p.wait_for_timeout(600)
            for _ in range(6):
                if hay(p, r"^Aprobar el cambio|^Aprobar$|Cambios de turno"):
                    break
                rodar(p, 500)
                p.wait_for_timeout(500)
            if not hay(p, r"^Aprobar el cambio|^Aprobar$"):
                raise RuntimeError("no sale «Aprobar el cambio» (cambio de turno por aprobar)")
            foto(p, "san-cambios-de-turno", "Tarjeta «Cambios de turno» con un cambio por aprobar (Aceptado por Wilkin)", "san → Cobros → Cambios de turno", abajo=False)
        T("tarjeta Cambios de turno", cambios)
    T("san empezado (organiza)", cobros_org)

    def cobro_hoja_org():
        p = a_san(C, n1)
        tocar(p, r"^Cobros$")
        p.wait_for_timeout(1000)
        tocar(p, r"Tu cobro", espera=10)
        p.wait_for_timeout(2500)
        foto(p, "hoja-tu-cobro-organiza", "Hoja «Tu cobro del…» de quien organiza: quién ha pagado, quién falta", "san → Cobros → Tu cobro")
        def recibo():
            tocar(p, r"^Ver recibo$", espera=6)
            p.wait_for_timeout(2000)
            foto(p, "hoja-recibo", "Hoja «Recibo N.º …» (san, quién pagó a quién, monto)", "Tu cobro → Ver recibo", abajo=False)
        T("hoja recibo", recibo)
    T("hoja «Tu cobro» (organiza)", cobro_hoja_org)

    # ---- pagos
    def confirmar_pagos():
        p = abrir(C)
        tocar(p, r"pagos? por confirmar", espera=20)
        esperar(p, r"Confirmar pagos", espera=15)
        p.wait_for_timeout(2500)
        foto(p, "confirmar-pagos", "«Confirmar pagos» con un comprobante por revisar", "Inicio → «pagos por confirmar»")
        def visor():
            tocar(p, r"^Ver comprobante$", espera=6)
            p.wait_for_timeout(3500)
            foto(p, "visor-comprobante", "Visor del comprobante de pago", "Confirmar pagos → Ver comprobante", abajo=False)
        T("visor del comprobante", visor)
    T("confirmar pagos", confirmar_pagos)

    def pagar_cuota():
        p = abrir(C)
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(2500)
        tocar(p, r"Cuota del", espera=12)
        esperar(p, r"Pagar mi cuota", espera=15)
        p.wait_for_timeout(2000)
        foto(p, "pagar-mi-cuota", "«Pagar mi cuota»: cuánto, a quién y la cuenta de quien cobra", "Pagos → una cuota por pagar")
    T("pagar una cuota", pagar_cuota)

    def pagar_efectivo():
        p = abrir(C)
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(2500)
        import recorrido as RC
        d2 = date.fromisoformat(str(fch[2]["fecha"])[:10])
        cuota_en_pagos(p, n1, d2)
        esperar(p, r"Pagar mi cuota", espera=15)
        p.wait_for_timeout(1500)
        if not hay(p, r"efectivo"):
            raise RuntimeError("la pantalla no menciona el cobro en efectivo (¿la versión publicada ya es la 0.27.0?)")
        foto(p, "pagar-en-efectivo", "«Pagar mi cuota» a alguien que cobra en efectivo («entrégale el dinero y avísale aquí»)", "Pagos → cuota de quien cobra en efectivo")
    T("pagar en efectivo (0.27.0)", pagar_efectivo)

    def pagar_transferencia():
        import recorrido as RC
        d1 = date.fromisoformat(str(fch[1]["fecha"])[:10])
        p = abrir(Y)
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(2500)
        cuota_en_pagos(p, n1, d1)
        esperar(p, r"Pagar mi cuota", espera=15)
        p.wait_for_timeout(1500)
        boton = hay(p, r"^Ya pagué$")
        aviso = hay(p, r"Adjunta el comprobante")
        nota("Pagar a quien cobra por TRANSFERENCIA sin comprobante: botón «Ya pagué» " + ("SALE" if boton else "NO sale") + "; texto «Adjunta el comprobante de la transferencia» " + ("SALE" if aviso else "NO sale"))
        foto(p, "pagar-transferencia", "«Pagar mi cuota» a quien cobra por transferencia, SIN comprobante: su cuenta, «Adjuntar comprobante» y el texto «Adjunta el comprobante de la transferencia» en lugar del botón «Ya pagué»", "Pagos → cuota de quien cobra por transferencia")
    T("pagar por transferencia", pagar_transferencia)

    def pagar_sin_forma():
        s2 = G["s2"]
        mw = miembro_de(s2, W)
        fecha = None
        for f in sdb(f"fechas?san_id=eq.{s2}&select=id,fecha&order=fecha"):
            st, filas = C.rpc("mis_pagos_de_fecha", p_fecha=f["id"])
            if any(x.get("para_miembro_id") == mw for x in u.lista(filas)):
                fecha = f
                break
        if not fecha:
            raise RuntimeError("Carmen no tiene ninguna cuota que pagarle a Wilkin en «Las muchachas del barrio»")
        import recorrido as RC
        d = date.fromisoformat(str(fecha["fecha"])[:10])
        p = abrir(C)
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(2500)
        cuota_en_pagos(p, G["n2"], d)
        esperar(p, r"Pagar mi cuota", espera=15)
        p.wait_for_timeout(1500)
        if not hay(p, r"todavía no ha dicho cómo va a cobrar"):
            nota("Pagar a alguien que aún no eligió cómo cobrar: no salió «todavía no ha dicho cómo va a cobrar»; se lee: " + u.volcado(p, 200))
        foto(p, "pagar-sin-forma-de-cobro", "«Pagar mi cuota» a alguien que todavía no ha dicho cómo va a cobrar", "Pagos → cuota de quien aún no eligió su forma de cobro")
    T("pagar a quien no ha elegido cómo cobrar", pagar_sin_forma)

    def ya_pagados():
        # lo que dice la base de los pagos de Carmen como quien paga (en cualquier san)
        mios = [x["id"] for x in sdb(f"miembros?persona_id=eq.{C.id}&select=id")]
        filas = []
        for mi in mios:
            filas += sdb(f"pagos?de_miembro_id=eq.{mi}&select=tipo,estado,revisado")
        cuenta_ = {}
        for x in filas:
            k = f"{x.get('tipo')}/{x.get('estado')}" + ("+revisado" if x.get("revisado") else "")
            cuenta_[k] = cuenta_.get(k, 0) + 1
        nota("Base, pagos que Carmen hizo como quien paga (tipo/estado): " + (", ".join(f"{k} x{v}" for k, v in sorted(cuenta_.items())) or "ninguno"))
        p = abrir(C)
        tocar(p, r"^Pagos$")
        p.wait_for_timeout(2500)
        foto(p, "pagos-evidencia", "Pagos de Carmen (que tiene pagos suyos confirmados en la base), parte de arriba y de abajo", "pestaña Pagos, recién abierta la app")
        visto = False
        for _ in range(6):
            rodar(p, 700)
            p.wait_for_timeout(600)
        visto = hay(p, r"Ya pagados|Ver recibo|Confirmado el")
        nota("Pagos de Carmen, hasta abajo: sección «Ya pagados» (o su «Ver recibo») " + ("SALE" if visto else "NO SALE"))
        if not visto:
            raise RuntimeError("Pagos no muestra «Ya pagados» (ver NOTA con lo que dice la base)")
        foto(p, "pagos-ya-pagados", "Pagos: sección «Ya pagados»", "pestaña Pagos, hasta abajo", abajo=False)
        def recibo():
            tocar(p, r"^Ver recibo$", espera=6)
            p.wait_for_timeout(2000)
            foto(p, "pagos-recibo", "Recibo abierto desde «Ya pagados»", "Pagos → Ya pagados → Ver recibo", abajo=False)
        T("recibo desde Ya pagados", recibo)
    T("pagos: Ya pagados", ya_pagados)

    # ---- san visto por un miembro
    def miembro():
        p = a_san(J, n1)
        foto(p, "san-cobros-miembro", "San empezado visto por un miembro (Josué): «Cobros» con su turno", "Sanes → San de la oficina → Cobros", abajo=True)
        def hoja():
            tocar(p, r"^Cobros$")
            p.wait_for_timeout(800)
            tocar(p, r"Tu cobro", espera=10)
            p.wait_for_timeout(2500)
            foto(p, "hoja-tu-cobro-comision", "Hoja «Tu cobro del…» de un miembro: bloque «La comisión» y alguien que falta con «Recordarle»", "san → Cobros → Tu cobro")
            def recordar():
                tocar(p, r"^Recordarle", espera=6)
                p.wait_for_timeout(2500)
                foto(p, "ventana-recordarle", "Lo que sale al tocar «Recordarle a <nombre>»", "Tu cobro → Recordarle a <nombre>", abajo=False)
                capturado(p)
                tocar(p, r"^Recordarle por WhatsApp$", espera=6)
                p.wait_for_timeout(1500)
                leer_capturas(p, "Recordarle por WhatsApp (a quien tiene la app y celular)")
            T("ventana Recordarle", recordar)
        T("hoja Tu cobro (miembro con comisión)", hoja)
    T("san visto por un miembro", miembro)

    def cambiar_turno():
        p = a_san(Y, n1)
        tocar(p, r"^Más opciones$", espera=8)
        p.wait_for_timeout(1000)
        tocar(p, r"^Cambiar de turno$", espera=6)
        esperar(p, r"Cambiar tu turno", espera=10)
        p.wait_for_timeout(2000)
        foto(p, "hoja-cambiar-turno", "Hoja «Cambiar tu turno»: con quién cambiar", "san → ⋮ → Cambiar de turno", abajo=False)
    T("hoja Cambiar tu turno", cambiar_turno)

    def tarjeta_divisiones():
        if not G.get("div4"):
            raise RuntimeError("no se pudo pedir la división (ver NOTA con el mensaje exacto de pedir_division)")
        p = a_san(C, G["n7"])
        tocar(p, r"^Cobros$")
        p.wait_for_timeout(1000)
        for _ in range(6):
            if hay(p, r"Divisiones"):
                break
            rodar(p, 500)
            p.wait_for_timeout(500)
        visto = hay(p, r"Divisiones")
        nota("«Tanda de fin de año» visto por quien organiza, con una división pedida (estado " + str(G["div4"].get("estado")) + "): tarjeta «Divisiones» " + ("SALE" if visto else "NO SALE"))
        if not visto:
            raise RuntimeError("no sale la tarjeta «Divisiones»")
        foto(p, "san-divisiones", "Tarjeta «Divisiones» con una división en espera (san por números, vista por quien organiza)", "Tanda de fin de año → Cobros → Divisiones", abajo=False)
    T("tarjeta Divisiones", tarjeta_divisiones)

    def division():
        if not G.get("div4"):
            raise RuntimeError("no se pudo pedir la división")
        p = a_san(J, G["n7"])
        tocar(p, r"^Cobros$")
        for _ in range(6):
            if hay(p, r"Divisiones|Dividir"):
                break
            rodar(p, 500)
            p.wait_for_timeout(500)
        opt(p, r"Dividir mi número|Esperando que .* abra el enlace", 6)
        p.wait_for_timeout(2500)
        con_enlace = hay(p, r"enlace|/d/")
        nota("Pantalla de la división vista por quien la pidió (Josué): " + ("menciona el enlace" if con_enlace else "NO menciona un enlace") + "; se lee: " + u.volcado(p, 200))
        foto(p, "division-pantalla", "Lo que ve quien pidió la división (Josué, san por números)" + (", con su enlace" if con_enlace else ", sin enlace visible"), "Tanda de fin de año → Cobros → Divisiones / Dividir mi número (abajo: «Enviarle el enlace por WhatsApp» y «Copiar el mensaje»)")
        capturado(p)
        def d1():
            tocar(p, r"^Enviarle el enlace por WhatsApp$", espera=8); p.wait_for_timeout(1500)
            leer_capturas(p, "Dividir (la división ya trae el celular de la invitada) → «Enviarle el enlace por WhatsApp»")
        T("mensaje: dividir (WhatsApp)", d1)
        def d2():
            tocar(p, r"^Copiar el mensaje$", espera=8); p.wait_for_timeout(1500)
            leer_capturas(p, "Dividir → «Copiar el mensaje»")
        T("mensaje: dividir (copiar)", d2)
    T("pantalla de la división", division)

    def invitacion_division():
        d = G.get("div4") or {}
        clave = d.get("clave") or ""
        if not clave:
            raise RuntimeError("la división no tiene clave (no se pudo pedir)")
        st, x = A.rpc("ver_division", p_clave=clave.replace("-", "").upper())
        nota(f"ver_division (la invitada, por la clave de 12 letras): HTTP {st}, filas {len(u.lista(x)) if st < 300 else 0}" + (f" — «{u.msg(x)[:100]}»" if st >= 300 else ""))
        st3, x3 = A.rpc("ver_division", p_clave=clave)
        nota(f"ver_division con la clave TAL CUAL está guardada (con guiones, {len(clave)} caracteres): HTTP {st3}, filas {len(u.lista(x3)) if st3 < 300 else 0}; la clave del enlace va sin guiones ({len(clave.replace('-', ''))} caracteres)")
        for quien, rr in (("Josué, que la pidió", J), ("Carmen, que organiza", C)):
            st2, x2 = rr.rpc("ver_division", p_clave=clave.replace("-", "").upper())
            nota(f"ver_division con la misma clave por {quien}: HTTP {st2}, filas {len(u.lista(x2)) if st2 < 300 else 0}")
        p = contexto(A)
        A.pagina = p
        u.abrir_app(A, "#/d/" + clave.replace("-", "").upper())
        p.wait_for_timeout(3000)
        esperar(p, r"te invita a llevar|quiere dividir su número contigo", espera=15)
        foto(p, "invitacion-division", "Invitación de división (`/d/…`) vista por la invitada con cuenta", "enlace de la división: #/d/<clave> tal como lo arma la app")
        def estado():
            f = sdb(f"divisiones?san_id=eq.{G['s7']}&select=estado,numeros")
            return ", ".join(f"{x.get('estado')}/{x.get('numeros')}" for x in f) or "sin filas"
        def aceptar_div():
            tocar(p, r"^Aceptar$", espera=8)
            p.wait_for_timeout(3000)
            nota("División: la invitada tocó «Aceptar»; la base dice (estado/números): " + estado() + "; en pantalla se lee: " + u.volcado(p, 160))
            foto(p, "division-aceptada-invitada", "La invitada después de aceptar la división", "invitación de división → Aceptar", abajo=False)
        T("aceptar la división (invitada)", aceptar_div)
        def aprobar_div():
            q = a_san(C, G["n7"])
            tocar(q, r"^Cobros$")
            q.wait_for_timeout(1000)
            for _ in range(6):
                if hay(q, r"Divisiones"):
                    break
                rodar(q, 500)
                q.wait_for_timeout(500)
            opt(q, r"Altagracia", 6)
            q.wait_for_timeout(2500)
            foto(q, "division-por-aprobar", "La división vista por quien organiza, lista para aprobar (si aplica)", "Tanda de fin de año → Cobros → Divisiones", abajo=False)
            tocar(q, r"^Aprobar$", espera=8)
            q.wait_for_timeout(3000)
            nota("División: el organizador tocó «Aprobar»; la base dice (estado/números): " + estado())
            foto(q, "division-aprobada", "La división después de aprobarla quien organiza", "Divisiones → Aprobar", abajo=False)
        T("aprobar la división (organiza)", aprobar_div)
        def san_dividido():
            q = a_san(J, G["n7"])
            tocar(q, r"^Miembros$", espera=8)
            q.wait_for_timeout(2000)
            foto(q, "san-con-numeros-divididos", "Miembros del san con el número de Josué dividido con Altagracia", "Tanda de fin de año → Miembros")
        T("san con los números divididos", san_dividido)
    T("invitación de división", invitacion_division)

    # ---- invitaciones
    def invitacion_san():
        p = contexto(A)
        A.pagina = p
        u.abrir_app(A, "#/u/" + G["cl5"].replace("-", "").upper())
        p.wait_for_timeout(3000)
        esperar(p, r"te invitó a formar parte|te invita a su san", espera=15)
        foto(p, "invitacion-san", "Invitación a un san (`/u/…`) vista por alguien con cuenta", "enlace del san")
    T("invitación al san", invitacion_san)

    def san_completo():
        if not G.get("cl4"):
            raise RuntimeError("no hay san con tope")
        p = contexto(A)
        A.pagina = p
        u.abrir_app(A, "#/u/" + G["cl4"].replace("-", "").upper())
        p.wait_for_timeout(2500)
        esperar(p, r"te invitó a formar parte|te invita a su san", espera=15)
        if opt(p, r"^Aceptar invitación$", 4):   # hasta la 0.27.0 había botón; desde la 0.28.0 el san completo no lo trae
            p.wait_for_timeout(1200)
            opt(p, r"^Sí, entrar$", 6)
            p.wait_for_timeout(2500)
        foto(p, "san-completo", "Invitación a un san de 3 personas que ya está completo (mensaje de que no cabe)", "enlace del san con tope", abajo=False)
    T("san completo", san_completo)

    def forma_cobro():
        p = abrir(W)
        tocar(p, r"^Sanes$")
        p.wait_for_timeout(1500)
        tocar(p, re.escape(n2), espera=15)
        esperar(p, r"¿Cómo vas a cobrar\?", espera=15)
        esperar(p, rf"En {re.escape(n2)},", espera=10)   # 0.38.1: el san va en el texto de abajo
        p.wait_for_timeout(1000)
        foto(p, "como-vas-a-cobrar", "«¿Cómo vas a cobrar?» + «En <san>, …» (obligatoria la primera vez, 0.27.0)", "abrir un san empezado sin haber elegido la forma", abajo=False)
    T("¿Cómo vas a cobrar? (0.27.0)", forma_cobro)

    # ---- mensajes con motivo: hoja «Invitar» del san
    def hoja_invitar(q):
        tocar(q, r"^Invitar$", espera=10)
        q.wait_for_timeout(2500)
        esperar(q, r"Invitar a ", espera=10)

    def mensajes_san():
        q = a_san(C, G["n5"])
        hoja_invitar(q)
        foto(q, "hoja-invitar-san", "Hoja «Invitar a <san>»: «Enviar por WhatsApp» y «Copiar el mensaje»", "san → Invitar", abajo=False)
        capturado(q)
        def m1():
            tocar(q, r"^Enviar por WhatsApp$", espera=6); q.wait_for_timeout(2000)
            leer_capturas(q, "Invitación general del san (hoja «Invitar») → «Enviar por WhatsApp»")
        T("mensaje: hoja Invitar (WhatsApp)", m1)
        def m2():
            hoja_invitar(q)
            tocar(q, r"^Copiar el mensaje$", espera=6); q.wait_for_timeout(2000)
            leer_capturas(q, "Invitación general del san (hoja «Invitar») → «Copiar el mensaje»")
        T("mensaje: hoja Invitar (copiar)", m2)
    T("mensajes de invitación general", mensajes_san)

    def mensajes_personales():
        q = a_san(C, G["n8"])
        hoja_invitar(q)
        foto(q, "hoja-invitar-personas", "Hoja «Invitar a <san>» con una fila por persona (con celular: «Invitar por WhatsApp»; sin celular: «Copiar su mensaje»)", "san armado → Invitar")
        capturado(q)
        textos = " | ".join(u.leidos(q))
        nota(f"Hoja «Invitar» de «San de Reyes»: {textos.count('Invitar por WhatsApp')} botones «Invitar por WhatsApp» y {textos.count('Copiar su mensaje')} «Copiar su mensaje» (las dos personas sin la app no aparecen como filas)")
        for i in range(3):
            def a(i=i):
                tocar(q, r"^Invitar por WhatsApp$", espera=5, indice=i); q.wait_for_timeout(1200)
                leer_capturas(q, f"Hoja «Invitar» → persona con celular {i + 1} → «Invitar por WhatsApp»")
            T(f"mensaje: invitar a persona {i + 1} (con celular)", a)
    T("mensajes de invitación personales", mensajes_personales)

    # ---- contrato de avisos (0.29.0)
    def mis_avisos(r):
        st, x = r.rpc("mis_avisos", p_limite=200)
        return u.lista(x) if st < 300 else []

    def pendientes_en_pantalla(p):
        m = re.search(r"Pendiente \((\d+)\)", " | ".join(u.leidos(p)))
        return int(m.group(1)) if m else 0

    def avisos_contrato():
        # (e) la campanita contra la base
        p = abrir(C)
        lista = mis_avisos(C)
        esperado = sum(1 for a in lista if a.get("pendiente") or not a.get("leida"))
        m = re.search(r"Avisos, (\d+) sin leer", " | ".join(u.leidos(p)))
        en_pantalla = int(m.group(1)) if m else 0
        nota(f"Campanita (Carmen): pantalla {en_pantalla}, base {esperado} (pendientes o sin leer) → " + ("BIEN" if en_pantalla == esperado else "MAL"))
        tocar(p, r"^Avisos", espera=8)
        p.wait_for_timeout(3000)
        n_base = sum(1 for a in lista if a.get("pendiente"))
        n_pant = pendientes_en_pantalla(p) or (n_base if hay(p, r"Pendiente \(\d+\)") else 0)
        nota(f"Avisos de Carmen: «Pendiente ({n_pant})» en pantalla, {n_base} pendientes en la base; " + ("hay grupo «Avisos»" if hay(p, r"^Avisos$") else "sin grupo «Avisos»"))
        foto(p, "avisos-con-pendientes", f"Avisos con el grupo «Pendiente ({n_pant})» arriba y el grupo «Avisos» debajo", "Inicio → campana «Avisos»")
        # (a) un pago pendiente: tocarlo, volver, SIGUE; confirmarlo, volver, ya NO está
        pagos = [a for a in lista if a.get("tipo") == "pago_enviado" and a.get("pendiente")]
        if not pagos:
            nota("(a) No hay avisos de pago pendientes para Carmen: no se pudo probar")
        else:
            aviso = pagos[0]
            clave = re.escape(aviso["texto"][:22])
            def fila_visible():
                return hay(p, clave)
            tocar(p, clave, espera=8)
            p.wait_for_timeout(2500)
            donde = u.volcado(p, 90)
            opt(p, r"^Volver$", 6)
            p.wait_for_timeout(3000)
            sigue_pant = fila_visible()
            sigue_base = any(a["id"] == aviso["id"] and a.get("pendiente") for a in mis_avisos(C))
            nota(f"(a) Aviso de pago pendiente: se tocó (se abrió: {donde}), se volvió: en pantalla " + ("SIGUE" if sigue_pant else "NO está") + ", en la base " + ("sigue pendiente" if sigue_base else "ya no es pendiente") + " → " + ("BIEN" if (sigue_pant and sigue_base) else "MAL"))
            pid = (aviso.get("datos") or {}).get("pago_id")
            tocar(p, clave, espera=8)
            p.wait_for_timeout(2500)
            st, x = C.rpc("revisar_pago", p_pago=pid, p_estado="confirmado")
            nota(f"(a) Se confirmó el pago con revisar_pago: HTTP {st}" + (f" «{u.msg(x)[:80]}»" if st >= 300 else ""))
            opt(p, r"^Volver$", 6)
            p.wait_for_timeout(3000)
            fuera_pant = not fila_visible()
            fuera_base = not any(a["id"] == aviso["id"] for a in mis_avisos(C))
            nota("(a) Tras confirmar y volver: en pantalla " + ("YA NO está" if fuera_pant else "SIGUE") + ", en la base " + ("ya no sale" if fuera_base else "sigue saliendo") + " → " + ("BIEN" if (fuera_pant and fuera_base) else "MAL"))
        lista = mis_avisos(C)
        info = [a for a in lista if not a.get("pendiente")]
        # (b) un aviso informativo se quita al tocarlo
        if not info:
            nota("(b) No hay avisos informativos para Carmen: no se pudo probar")
        else:
            aviso = info[0]
            antes = len(info)
            tocar(p, re.escape(aviso["texto"][:22]), espera=8)
            p.wait_for_timeout(2500)
            opt(p, r"^Volver$", 6)
            p.wait_for_timeout(3000)
            despues = [a for a in mis_avisos(C) if not a.get("pendiente")]
            quitado = not any(a["id"] == aviso["id"] for a in despues)
            nota(f"(b) Aviso informativo tocado: informativos en la base {antes} → {len(despues)}; el tocado " + ("se quitó" if quitado else "SIGUE") + " → " + ("BIEN" if quitado else "MAL"))
        # (c) deslizar a la izquierda
        info = [a for a in mis_avisos(C) if not a.get("pendiente")]
        if not info:
            nota("(c) No quedan avisos informativos para deslizar")
        else:
            aviso = info[0]
            clave = re.escape(aviso["texto"][:22])
            esperar(p, clave, espera=8)
            caja = None
            for loc in u._candidatos(p, re.compile(clave)):
                try:
                    if loc.count() > 0:
                        caja = u.caja_quieta(loc.first)
                        if caja:
                            break
                except Exception:
                    pass
            if not caja:
                nota("(c) No se encontró la fila del aviso para deslizarla (robot)")
            else:
                y = caja["y"] + caja["height"] / 2
                p.mouse.move(350, y)
                p.mouse.down()
                for k in range(1, 11):
                    p.mouse.move(350 - 28 * k, y)
                    p.wait_for_timeout(40)
                p.mouse.up()
                p.wait_for_timeout(2500)
                quitado = not any(a["id"] == aviso["id"] for a in mis_avisos(C))
                nota("(c) Deslizar a la izquierda un aviso informativo: " + ("se borró en la base → BIEN" if quitado else "NO se borró en la base (el deslizar con el ratón puede no ser un gesto válido en el WebKit de iPhone; no se concluye que sea de la app)"))
        # (d) «Borrar los avisos» deja los pendientes
        pend_antes = sum(1 for a in mis_avisos(C) if a.get("pendiente"))
        if hay(p, r"^Borrar los avisos$"):
            tocar(p, r"^Borrar los avisos$", espera=6)
            p.wait_for_timeout(1500)
            foto(p, "avisos-borrar-dialogo", "Diálogo «¿Borrar los avisos?» («Los que tienen algo pendiente se quedan»)", "Avisos → Borrar los avisos", abajo=False)
            tocar(p, r"^Borrar$", espera=6)
            p.wait_for_timeout(3000)
            resto = mis_avisos(C)
            todos_pend = all(a.get("pendiente") for a in resto)
            nota(f"(d) «Borrar los avisos»: pendientes antes {pend_antes}, después {sum(1 for a in resto if a.get('pendiente'))}; avisos que quedan {len(resto)}; todos pendientes: " + ("sí → BIEN" if (todos_pend and sum(1 for a in resto if a.get('pendiente')) == pend_antes) else "no → MAL"))
            foto(p, "avisos-tras-borrar", "Avisos después de «Borrar los avisos»: solo queda lo pendiente", "Avisos → Borrar los avisos → Borrar")
        else:
            nota("(d) No salió el botón «Borrar los avisos» (¿no hay avisos informativos?)")
    T("avisos: contrato 0.29.0", avisos_contrato)

    def avisos_sin_pendientes():
        # a Josué (no organiza) le quedan pocos pendientes; se resuelve lo que se pueda y se fotografía
        p = abrir(A)
        tocar(p, r"^Avisos", espera=8)
        p.wait_for_timeout(3000)
        con = hay(p, r"Pendiente \(\d+\)")
        nota("Avisos de Altagracia: " + ("tiene grupo «Pendiente»" if con else "sin pendientes") + "; se lee: " + u.volcado(p, 160))
        foto(p, "avisos-" + ("con" if con else "sin") + "-pendientes-invitada", "Avisos de una cuenta " + ("con" if con else "sin") + " pendientes (Altagracia)", "Inicio → campana «Avisos»")
    T("avisos (otra cuenta)", avisos_sin_pendientes)

    # ---- «Con su enlace» de punta a punta (0.31.0), con medición contra la base
    def miembros_de(s):
        return sdb(f"miembros?san_id=eq.{s}&select=id,nombre,estado,numeros,persona_id,sin_app,rol")

    def codigos_de(s):
        ids = [m["id"] for m in miembros_de(s)]
        if not ids:
            return {}
        return {x["miembro_id"]: x["codigo"] for x in sdb(f"miembros_invitacion?miembro_id=in.({','.join(ids)})&select=miembro_id,codigo")}

    def ver_inv(cod):
        st, x = u.http("POST", "/rest/v1/rpc/ver_invitacion", {"p_clave": cod}, llave=u.ANON)
        return u.lista(x) if st < 300 else []

    def armar_de(r, nombre):
        q = a_san(r, nombre)
        for patron in (r"^Agregar personas$", r"^Personas y fechas$"):
            if opt(q, patron, 5):
                break
        esperar(q, r"Armar el san", espera=25)
        q.wait_for_timeout(1500)
        return q

    def e2e_enlace(orden, nombre_san, cupo, con_turnos):
        pasos_hechos = ["crear el san"]
        try:
            s = crear_san(C, nombre_san, cuota=1500, cupo=cupo, orden=orden, entran_solos=False, primer_pago=(hoy() + timedelta(days=21)).isoformat())
            q = armar_de(C, nombre_san)
            pasos_hechos.append("abrir Armar")
            # --- G5 (0.32.2): «Agregar» deja la hoja con «Listo: agregamos a X.»; WhatsApp / copiar salen en ESE toque; 3 ciclos sin cerrar la hoja
            pasos_hechos.append("G5: abrir la hoja Agregar persona")
            q.wait_for_timeout(1500)
            for _i in range(3):
                tocar(q, r"^Agregar persona$", espera=10)
                try:
                    esperar(q, r"Con su enlace", espera=8)
                    q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=6000)
                    break
                except Exception:
                    q.wait_for_timeout(1500)
            q.wait_for_timeout(1000)
            foto(q, f"hoja-agregar-con-su-enlace-{orden}", "Hoja «Agregar persona» (0.32.2): «Con su enlace» / «La llevo yo», «¿Para quién es? (opcional)», números, turno y el botón «Agregar»", f"Armar ({nombre_san}) → Agregar persona")
            previos = set(codigos_de(s).keys())
            ciclos = [("", "El primero", "wa"), ("Doña Mercedes Rosario", "El último", "copia"), ("Nicolás Ferreira", "El último", "wa")]
            nuevos, textos_g5 = [], []
            for k, (para, turno, via) in enumerate(ciclos, 1):
                pasos_hechos.append(f"G5 ciclo {k}: agregar")
                if k > 1:
                    for _j in range(3):
                        if q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).count() > 0:
                            break   # 0.32.5: tras enviar, la hoja ya vuelve sola al formulario vacío
                        tocar(q, r"^Agregar otra persona$", espera=8)
                        q.wait_for_timeout(1500)
                        try:
                            q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=6000)
                            break
                        except Exception:
                            continue
                if para:
                    escribir_libre(q, r"Para quién es|A quién se lo mandas", para)
                if con_turnos:
                    tocar(q, rf"^{turno}$", espera=6)
                    q.wait_for_timeout(800)
                capturado(q)
                tocar(q, r"^Agregar$", espera=8)
                esperar(q, r"Listo: agregamos a", espera=15)
                q.wait_for_timeout(1200)
                frase = next((x for x in u.leidos(q) if "Listo: agregamos a" in x), "")
                nombre_k = re.sub(r"^.*Listo: agregamos a (.*?)\.?$", r"\1", frase.split("\n")[0]).strip()
                cods_k = codigos_de(s)
                nm = [m for m in miembros_de(s) if m["id"] in cods_k and m["id"] not in previos]
                previos |= {m["id"] for m in nm}
                m_k = nm[0] if nm else None
                cod_k = cods_k.get(m_k["id"]) if m_k else None
                nota(f"[{orden}] G5 ciclo {k}: tras «Agregar» la hoja dice «{frase[:80]}»; en la base nuevas filas con código: {len(nm)} (esperado 1) → " + ("BIEN" if len(nm) == 1 else "MAL") + f"; nombre «{m_k['nombre'] if m_k else '-'}»")
                if k == 1:
                    foto(q, f"hoja-agregada-{orden}", "Hoja tras «Agregar»: «Listo: agregamos a X.» con «Enviarle la invitación por WhatsApp», «Copiar el mensaje», «Agregar otra persona» y «Cerrar»", f"Armar ({nombre_san}) → Agregar persona → Agregar", abajo=False)
                if not m_k:
                    raise RuntimeError(f"el ciclo {k} no creó a la persona")
                nuevos.append(m_k)
                capturado(q)
                if via == "wa":
                    tocar(q, r"^Enviarle la invitación por WhatsApp$", espera=8)
                else:
                    tocar(q, r"^Copiar el mensaje$", espera=8)
                q.wait_for_timeout(1500)
                aviso = bool(hay(q, r"Copiamos el mensaje de"))
                items = capturado(q)
                if via == "wa":
                    url = next((i["v"] for i in items if i["k"] == "open"), "")
                    texto = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
                    abrio = "wa.me" in url
                else:
                    texto = next((i["v"] for i in items if i["k"] == "copy"), "")
                    abrio = bool(texto)
                textos_g5.append(texto)
                lleva_cod = bool(cod_k and cod_k in texto)
                lleva_nom = bool(not para or para in texto)   # sin «para quién» el saludo va sin nombre
                fechas_t = re.findall(r"Cobras el ([^.]*)\.", texto)
                bien = abrio and lleva_cod and lleva_nom and (via == "wa" or aviso)
                nota(f"[{orden}] G5 ciclo {k} ({'WhatsApp' if via == 'wa' else 'Copiar el mensaje'}) en ESE toque: " + (("abrió wa.me" if abrio else "NO abrió nada") if via == "wa" else ("copió" if abrio else "NO copió nada") + "; aviso «Copiamos el mensaje de…»: " + ("sí" if aviso else "NO"))
                     + f"; el texto lleva el código de ESA persona: {'sí' if lleva_cod else 'NO'}; su nombre: {'sí' if lleva_nom else 'NO'}; su fecha: {fechas_t[0] if fechas_t else '(sin «Cobras el»)'} → " + ("BIEN" if bien else "MAL")
                     + f"; texto exacto: «{texto.replace(chr(10), ' ⏎ ').replace(cod_k or chr(167), '<código>')}»")
            if len(set(textos_g5)) == 3:
                nota(f"[{orden}] G5: los tres mensajes de los tres ciclos son distintos entre sí → BIEN")
            else:
                nota(f"[{orden}] G5: hay mensajes repetidos entre ciclos → MAL")
            tocar(q, r"^Cerrar$", espera=8)
            q.wait_for_timeout(1500)
            ms1, m2, m3 = [nuevos[0]], nuevos[1], nuevos[2]
            cods = codigos_de(s)
            cod1, cod2, cod3 = cods.get(ms1[0]["id"]), cods.get(m2["id"]), cods.get(m3["id"])
            # filas de Armar: «Enviarle la invitación» / «Copiar el mensaje»
            pasos_hechos.append("G5: filas de Armar")
            for etiqueta, patron in (("Enviarle la invitación", r"^Enviarle la invitación$"), ("Copiar el mensaje", r"^Copiar el mensaje$")):
                capturado(q)
                if not opt(q, patron, 6):
                    for _r in range(4):
                        rodar(q, 450)
                        q.wait_for_timeout(500)
                        if opt(q, patron, 2):
                            break
                    else:
                        nota(f"[{orden}] G5 fila de Armar «{etiqueta}»: no se encontró en pantalla (con turno la fila va plegada en la fecha); se lee: " + " | ".join(x[:40] for x in u.leidos(q))[:200])
                        rodar(q, -5000)
                        continue
                q.wait_for_timeout(1500)
                its = capturado(q)
                tx = next((i["v"] for i in its if i["k"] in ("open", "copy")), "")
                tx = urllib.parse.parse_qs(urllib.parse.urlsplit(tx).query).get("text", [tx])[0] if tx.startswith("http") and "wa.me" in tx else tx
                de = [n_ for n_, c_ in (("persona 1", cod1), ("persona 2", cod2), ("persona 3", cod3)) if c_ and c_ in tx]
                nota(f"[{orden}] G5 fila de Armar «{etiqueta}» (la primera visible): " + ("sin salida" if not tx else f"salió el mensaje con el código de {', '.join(de) or 'NINGUNA persona conocida → MAL'}; aviso «Copiamos…»: " + ("sí" if hay(q, r"Copiamos el mensaje de") else "no")))
                rodar(q, -5000)
            for n_i, (m_i, c_i) in enumerate(((ms1[0], cod1), (m2, cod2), (m3, cod3)), 1):
                if not c_i:
                    raise RuntimeError(f"la persona {n_i} no quedó como invitada con código")
            foto(q, f"armar-con-enlaces-{orden}", "Armar con tres personas agregadas «Con su enlace» (Sin aceptar, «Enviarle la invitación», «Copiar el mensaje»)", f"Armar ({nombre_san}) tras agregar con enlace")
            antes = {m1["id"]: cods[m1["id"]] for m1 in (m2, m3)}   # la que acepta pierde su código al entrar: no cuenta
            # --- la primera invitada abre SU enlace y acepta ANTES de «Listo»
            pasos_hechos.append("la persona 1 abre su enlace y acepta")
            inv = Y if orden == "a_mano" else W
            pi = contexto(inv)
            inv.pagina = pi
            u.abrir_app(inv, "#/u/" + cod1)
            pi.wait_for_timeout(3000)
            esperar(pi, r"te invitó|te invita a su san|Aceptar invitación|[Ii]nvitación", espera=15)
            vista = u.volcado(pi, 700)
            tarjeta = " | ".join(u.leidos(pi))
            g6 = {"Pagas RD$…": r"Pagas RD\$[\d,]+ cada", "Cobras RD$…": r"Cobras RD\$[\d,]+( una vez| el |,? cada vez)|Cobras \d+ veces", "su fecha o su frase": r"Tu fecha de cobro:|Tu fecha sale|Tu fecha la pone|Primera cuota:|[Ss]orteo|Cobras RD\$[\d,]+ el ", "personas, contándote a ti": r"personas, contándote a ti"}
            nota(f"[{orden}] G6 tarjeta de invitación personal: " + "; ".join(f"{k_}: {'sí' if re.search(v_, tarjeta) else 'NO'}" for k_, v_ in g6.items()) + f"; «Ya no quedan lugares»: {'SÍ → MAL' if re.search('Ya no quedan lugares', tarjeta) else 'no → BIEN'}; se lee: " + tarjeta[:520])
            fecha_visible = bool(re.search(r"Cobras el|Cobra el|Tu fecha de cobro", vista))
            nota(f"[{orden}] Lo que ve la invitada al abrir SU enlace antes de «Listo»: {vista} → " + ("muestra su fecha de cobro" if fecha_visible else ("dice «Tu fecha de cobro se confirma cuando…» (sin fecha)" if "se confirma" in vista else "sin fecha de cobro")))
            foto(pi, f"enlace-personal-invitada-{orden}", "Invitación personal (`/u/<código>`) vista por quien tiene cuenta, antes de que quien organiza toque «Listo»", "enlace personal de «Con su enlace»")
            tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8)
            pi.wait_for_timeout(1500)
            opt(pi, r"^Sí, entrar$", 3)
            pi.wait_for_timeout(3500)
            mm = next((m for m in miembros_de(s) if m["id"] == ms1[0]["id"]), None)
            nota(f"[{orden}] Tras aceptar la invitada: en la base estado «{mm['estado'] if mm else '-'}», persona ligada: {'sí' if (mm and mm.get('persona_id')) else 'no'} → " + ("BIEN" if (mm and mm['estado'] == 'activo') else "MAL") + "; en pantalla se lee: " + u.volcado(pi, 120))
            # --- quien organiza vuelve a Armar: «Aceptó» con su nombre real
            pasos_hechos.append("volver a Armar: «Aceptó»")
            q = armar_de(C, nombre_san)
            textos = " | ".join(u.leidos(q))
            for _ in range(5):
                rodar(q, 450)
                q.wait_for_timeout(500)
                textos += " | " + " | ".join(u.leidos(q))
            rodar(q, -5000)
            q.wait_for_timeout(500)
            if "Aceptó" not in textos:
                # con turno, su fila está plegada dentro de la fecha: se toca para ver su marca
                for _ in range(6):
                    if opt(q, rf"{inv.nombre} \S+\.", 3):
                        break
                    rodar(q, 450)
                    q.wait_for_timeout(500)
                q.wait_for_timeout(1800)
                despliegue = " | ".join(u.leidos(q))
                nota(f"[{orden}] Se tocó la fila plegada de {inv.nombre}: " + ("ahora sale «Aceptó»" if "Aceptó" in despliegue else "tampoco sale «Aceptó»; se lee: " + despliegue[:220]))
                textos += " | " + despliegue
                foto(q, f"armar-fila-desplegada-{orden}", "Armar: la fila de quien aceptó, tocada (con turno, su estado va dentro de la fecha)", f"Armar ({nombre_san}) → tocar su fila", abajo=False)
                if not opt(q, r"^Cerrar$", 2):
                    q.keyboard.press("Escape")
                q.wait_for_timeout(1000)
            nota(f"[{orden}] Armar al volver: " + ("sale «Aceptó»" if "Aceptó" in textos else "NO sale «Aceptó»") + "; " + ("con su nombre real (" + inv.nombre + ")" if inv.nombre in textos else "SIN su nombre real, se lee: " + textos[:240]))
            foto(q, f"armar-acepto-{orden}", "Armar de quien organiza con una persona que ya aceptó («Aceptó») y las otras «Sin aceptar»", f"Armar ({nombre_san}) al volver")
            # --- «Listo»
            pasos_hechos.append("tocar «Listo»")
            if con_turnos and opt(q, r"^Acomodar a los que faltan", 6):
                q.wait_for_timeout(3000)
                nota(f"[{orden}] «Acomodar a los que faltan»: se lee: " + " | ".join(x[:50] for x in u.leidos(q))[:260])
            if not opt(q, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 10):
                raise RuntimeError("no se encontró «Listo»")
            q.wait_for_timeout(4500)
            donde = " | ".join(x[:60] for x in u.leidos(q))[:300]
            nota(f"[{orden}] Tras «Listo» se lee: {donde}")
            foto(q, f"tras-listo-{orden}", "Lo que sale al tocar «Listo» en Armar con personas agregadas «Con su enlace»", "Armar → Listo")
            despues = codigos_de(s)
            mismos = all(despues.get(k) == v for k, v in antes.items())
            ms_ = {m["id"]: m for m in miembros_de(s)}
            cob = sdb(f"cobros?miembro_id=eq.{ms1[0]['id']}&select=fecha_id")
            nota(f"[{orden}] Tras «Listo»: la que aceptó sigue " + str(ms_.get(ms1[0]['id'], {}).get('estado')) + f" con {len(cob)} turno(s) → " + ("BIEN" if (ms_.get(ms1[0]['id'], {}).get('estado') == 'activo' and (cob or not con_turnos)) else "MAL") + ("" if con_turnos else " (en sorteo los turnos salen al sortear)")
                 + "; los códigos de las dos que no habían aceptado " + ("son LOS MISMOS que antes → BIEN" if mismos else "CAMBIARON → MAL"))
            v2 = ver_inv(cod2)
            nota(f"[{orden}] ver_invitacion de la persona 2 tras «Listo»: filas {len(v2)}; fecha de cobro: " + (str(v2[0].get('mi_fecha')) if v2 else "sin fila") + " → " + ("BIEN" if (v2 and v2[0].get('mi_fecha')) else ("sin turnos a mano: la fecha sale en el sorteo (no aplica)" if not con_turnos else "MAL")))
            if orden == "a_mano":
                # --- quitar a la tercera (con enlace)
                pasos_hechos.append("quitar a la tercera")
                q = armar_de(C, nombre_san)
                for intento in range(4):
                    opt(q, r"Nicolás F", 3, indice=min(intento, 1))
                    q.wait_for_timeout(1500)
                    if hay(q, r"Quitar del san"):
                        break
                    rodar(q, 450)
                    q.wait_for_timeout(500)
                else:
                    nota("Quitar a la tercera: no se llegó a «Quitar del san»; se lee: " + " | ".join(x[:50] for x in u.leidos(q))[:300])
                q.wait_for_timeout(1500)
                tocar(q, r"^Quitar del san$", espera=8)
                q.wait_for_timeout(1500)
                foto(q, "quitar-con-enlace-confirmar", "Confirmación «¿Quitar a <nombre>?» (su enlace dejará de servir)", "Armar → persona → Quitar del san", abajo=False)
                tocar(q, r"^Quitar$", espera=8)
                q.wait_for_timeout(3500)
                v3 = ver_inv(cod3)
                personal3 = bool(v3 and v3[0].get("personal"))
                m3b = next((m for m in miembros_de(s) if m["id"] == m3["id"]), None)
                nota(f"Quitar a la tercera (con enlace): miembro en la base " + (f"«{m3b['estado']}»" if m3b else "ya no existe") + f"; su código en miembros_invitacion: {'sigue' if cod3 in codigos_de(s).values() else 'ya no está'}; ver_invitacion(su código): {'aún devuelve su invitación personal → MAL' if personal3 else 'ya no sirve → BIEN'}")
        except Exception as ex:
            nota(f"[{orden}] SE DETUVO en el paso «{pasos_hechos[-1]}»: {u.limpio(ex)[:260]}")
            raise

    T("G5 Con su enlace de punta a punta (orden a mano)", lambda: e2e_enlace("a_mano", "San del taller", 4, True))
    T("G5 Con su enlace en un san por sorteo", lambda: e2e_enlace("sorteo_app", "San de la cuadra", 4, False))

    # ---- «Desde Excel» con la plantilla que descarga la app (0.31.0)
    def xlsx_con_filas(origen, filas, destino):
        def celda(c, f, v):
            v = str(v).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            return f'<c r="{"ABCDEFG"[c]}{f + 1}" t="inlineStr"><is><t xml:space="preserve">{v}</t></is></c>'
        datos = "".join(f'<row r="{i + 1}">' + "".join(celda(c, i, v) for c, v in enumerate(fila) if str(v) != "") + "</row>" for i, fila in enumerate(filas))
        with zipfile.ZipFile(origen) as zi, zipfile.ZipFile(destino, "w", zipfile.ZIP_DEFLATED) as zo:
            for it in zi.infolist():
                cont = zi.read(it.filename)
                if it.filename == "xl/worksheets/sheet1.xml":
                    cont = re.sub(r"<sheetData>.*</sheetData>", lambda _m: f"<sheetData>{datos}</sheetData>", cont.decode("utf-8"), flags=re.S).encode("utf-8")
                zo.writestr(it.filename, cont)

    def excel_flujo(camino):
        pasos_hechos = ["abrir «Desde Excel»"]
        try:
            R = A if camino == "si" else Y
            p = abrir(R)
            abrir_nuevo_san(p)
            p.wait_for_timeout(2500)
            # 0.32.0: Nuevo san es paso a paso: «¿Qué quieres hacer?» → «Traerlo de Excel» → «Sí, la subo ahora»
            tocar(p, r"Traerlo de Excel", espera=12)
            p.wait_for_timeout(1500)
            esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
            foto(p, f"excel-ya-tienes-{camino}", "Nuevo san paso a paso: «¿Ya tienes tu lista en Excel?»", "Nuevo san → Traerlo de Excel", abajo=False)
            tocar(p, r"Sí, la subo ahora", espera=8)
            esperar(p, r"Traer desde Excel", espera=15)
            p.wait_for_timeout(1000)
            pasos_hechos.append("«Subir archivo» y plantilla")
            opt(p, r"^Subir archivo", 6)
            p.wait_for_timeout(1000)
            foto(p, f"excel-subir-{camino}", "«Traer desde Excel»: «Descargar la plantilla» y «Elegir archivo»", "Nuevo san → Desde Excel → Subir archivo", abajo=False)
            capturado(p)
            tocar(p, r"Descargar la plantilla$", espera=8)
            p.wait_for_timeout(2500)
            hubo = [i for i in capturado(p) if i.get("k") == "download"]
            nota(f"[Excel {camino}] «Descargar la plantilla»: la app " + (f"pidió descargar «{hubo[0]['v']}»" if hubo else "NO pidió ninguna descarga (ni anchor.click ni blob)") + "; avisó en pantalla: " + ("«Descargamos…»" if hay(p, r"[Dd]escargamos") else "nada"))
            b64 = p.evaluate("() => { const d = window.__dl || {}; const k = Object.keys(d)[0]; return k ? [k, d[k]] : null; }")
            if not b64:
                raise RuntimeError("la app no entregó el archivo de la plantilla (no hubo descarga)")
            import base64
            origen = f"/tmp/plantilla-{camino}.xlsx"
            open(origen, "wb").write(base64.b64decode(b64[1]))
            with zipfile.ZipFile(origen) as z:
                hoja = z.read("xl/worksheets/sheet1.xml").decode("utf-8")
            titulos = re.findall(r"<t[^>]*>([^<]*)</t>", hoja)[:4]
            nota(f"[Excel {camino}] La app descargó «{b64[0]}» ({os.path.getsize(origen)} bytes); encabezados: {', '.join(titulos)}")
            mio = "Carmen Luisa Peña" if camino == "si" else "Josefina Almonte"
            filas = [titulos[:4] if titulos else ["Nombre", "Números", "Teléfono", "Fecha de cobro (opcional)"],
                     ["Josefina Almonte", "2", "809-555-0141", "14 ene 2027"],
                     ["Hipólito Gómez", "1", "", ""],
                     ["Dulce María Cabrera", "1", "809-555-0143", ""]]
            propio = f"/tmp/mi-excel-{camino}.xlsx"
            xlsx_con_filas(origen, filas, propio)
            pasos_hechos.append("subir el archivo")
            with p.expect_file_chooser(timeout=15000) as fc:
                tocar(p, r"^Elegir (mi )?archivo$", espera=8)
            fc.value.set_files(propio)
            p.wait_for_timeout(3500)
            esperar(p, r"Revisa lo que leímos", espera=15)
            leido = " | ".join(x[:60] for x in u.leidos(p))[:400]
            nota(f"[Excel {camino}] Revisión: {leido}")
            foto(p, f"excel-revision-{camino}", "«Revisa lo que leímos»: 3 filas inventadas (una sin teléfono, una con fecha)", "Desde Excel → Elegir archivo")
            pasos_hechos.append("«¿Tú estás en la lista?»")
            for _ in range(5):
                if hay(p, r"¿Tú estás en la lista\?"):
                    break
                rodar(p, 500)
                p.wait_for_timeout(500)
            if camino == "si":
                opt(p, r"^Sí, soy esta fila", 6)
            else:
                opt(p, r"^No estoy en la lista", 6)
            p.wait_for_timeout(1200)
            foto(p, f"excel-estoy-{camino}", "«¿Tú estás en la lista?» con " + ("«Sí, soy esta fila»" if camino == "si" else "«No estoy en la lista»"), "Desde Excel → revisión → ¿Tú estás en la lista?", abajo=False)
            pasos_hechos.append("«Seguir»")
            tocar(p, r"^Seguir$", espera=8)
            p.wait_for_timeout(3000)
            # 0.32.1: tras «Seguir» siguen solo las preguntas que faltan (nombre, orden, a quién se paga, comisión) y el resumen
            vistas_x = []
            for _ in range(14):
                if hay(p, r"Armar el san"):
                    break
                if hay(p, r"¿Cómo se llama tu san\?"):
                    vistas_x.append("nombre")
                    escribir_libre(p, r"Nombre del san", "San de los jueves" if camino == "si" else "San de la fábrica")
                    tocar(p, r"^Seguir$", espera=6)
                elif hay(p, r"¿Cómo se decide quién cobra primero"):
                    vistas_x.append("orden")
                    tocar(p, r"^Yo pongo las fechas", espera=6)
                elif hay(p, r"¿A quién se le paga la cuota"):
                    vistas_x.append("a quién")
                    tocar(p, r"^A mí, y yo entrego", espera=6)
                elif hay(p, r"¿Cobras comisión"):
                    vistas_x.append("comisión")
                    tocar(p, r"^No\b", espera=6)
                elif hay(p, r"En cada fecha, ¿cuántos números cobran"):
                    vistas_x.append("cuántos cobran")
                    nota(f"[Excel {camino}] G4 se preguntó «En cada fecha, ¿cuántos números cobran?»; se lee: " + " | ".join(x[:60] for x in u.leidos(p))[:300])
                    foto(p, f"excel-g4-porfecha-{camino}", "Excel por números: «En cada fecha, ¿cuántos números cobran?»", "Desde Excel → Seguir", abajo=False)
                    opt(p, r"^Varios en la misma fecha", 4)
                    p.wait_for_timeout(1200)
                    if not opt(p, r"por fecha ·", 5):
                        nota(f"[Excel {camino}] G4 no hay botones «N por fecha · M fechas»; se lee: " + u.volcado(p, 320))
                        foto(p, f"excel-g4-sin-botones-{camino}", "Excel por números: «Varios en la misma fecha» sin botones posibles", "Desde Excel → cuántos cobran", abajo=False)
                        opt(p, r"^Uno solo", 4)
                elif hay(p, r"Así queda tu san") and hay(p, r"Así nadie ahorra") and "ahorra" not in vistas_x:
                    vistas_x.append("ahorra")
                    nota(f"[Excel {camino}] G4 resumen con «Crear san» apagado y su texto: " + next((x for x in u.leidos(p) if "Así nadie ahorra" in x), "")[:200])
                    foto(p, f"excel-g4-sin-fechas-{camino}", "Excel por números con 1 sola fecha: «Crear san» apagado y «Así nadie ahorra…»", "Desde Excel → resumen", abajo=True)
                    if not (opt(p, r"^Fechas\b", 5) or opt(p, r"^Cobran por fecha", 5)):
                        nota(f"[Excel {camino}] G4 no se pudo abrir la fila de las fechas")
                        break
                    p.wait_for_timeout(1500)
                elif hay(p, r"Así queda tu san"):
                    if "resumen" not in vistas_x:
                        foto(p, f"excel-resumen-{camino}", "Resumen «Así queda tu san» con lo traído de Excel", "Desde Excel → preguntas que faltan", abajo=True)
                    elif vistas_x.count("resumen") == 2:
                        nota(f"[Excel {camino}] el resumen sigue tras «Crear san»; se lee: " + " | ".join(x[:70] for x in u.leidos(p))[-420:])
                    vistas_x.append("resumen")
                    opt(p, r"^Crear san$", 8)
                    p.wait_for_timeout(1500)
                    continue
                elif hay(p, r"^Seguir$"):
                    vistas_x.append("otra")
                    nota(f"[Excel {camino}] pregunta no prevista: " + " | ".join(x[:40] for x in u.leidos(p))[:220])
                    tocar(p, r"^Seguir$", espera=6)
                p.wait_for_timeout(2200)
            nota(f"[Excel {camino}] preguntas que siguieron tras «Seguir»: " + (" > ".join(vistas_x) or "ninguna"))
            esperar(p, r"Armar el san", espera=20)
            p.wait_for_timeout(2000)
            s = (sdb(f"sanes?organizadora_id=eq.{R.id}&select=id,nombre,estado&order=creado.desc&limit=1") or [{}])[0]
            ms = miembros_de(s["id"]) if s.get("id") else []
            cods = codigos_de(s["id"]) if s.get("id") else {}
            nota(f"[Excel {camino}] San creado «{s.get('nombre')}»: {len(ms)} miembros en la base (" + ", ".join(sorted({m['estado'] for m in ms})) + f"), {len(cods)} con código de invitación; sin teléfono con código: " + ("sí" if any(m['nombre'] == 'Hipólito Gómez' and m['id'] in cods for m in ms) else "NO"))
            foto(p, f"excel-armar-{camino}", "Armar con la gente traída de Excel", "Desde Excel → Seguir → Armar")
            if camino == "si":
                pasos_hechos.append("«Listo» → Invitaciones")
                if not opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 10):
                    raise RuntimeError("no se encontró «Listo»")
                p.wait_for_timeout(4500)
                esperar(p, r"Manda a cada persona su enlace", espera=15)
                foto(p, "excel-invitaciones", "«Invitaciones» tras armar con la gente de Excel", "Armar → Listo")
                capturado(p)
                tocar(p, r"^Copiar su mensaje$", espera=6, indice=0)
                p.wait_for_timeout(1500)
                leer_capturas(p, "[Excel] «Invitaciones» → «Copiar su mensaje» de la primera fila")
                tocar(p, r"^Enviar invitación$", espera=6, indice=0)
                p.wait_for_timeout(1500)
                leer_capturas(p, "[Excel] «Invitaciones» → «Enviar invitación» de la primera fila")
        except Exception as ex:
            nota(f"[Excel {camino}] SE DETUVO en el paso «{pasos_hechos[-1]}»: {u.limpio(ex)[:260]}")
            raise

    T("G4 Desde Excel (camino «Sí, soy esta fila»)", lambda: excel_flujo("si"))
    T("G4 Desde Excel (camino «No estoy en la lista»)", lambda: excel_flujo("no"))

    # ---- tema oscuro
    def g1():
        fila = G.get("pap_numeros") or G.get("pap_igual")
        if not fila:
            raise RuntimeError("no hay un san creado con el paso a paso para comparar")
        nombre = fila["nombre"]
        dueno = W if G.get("pap_numeros") else K
        q = a_san(dueno, nombre)
        hoja_invitar(q)
        capturado(q)
        tocar(q, r"^Enviar por WhatsApp$", espera=8)
        q.wait_for_timeout(2000)
        its = capturado(q)
        url = next((i["v"] for i in its if i["k"] == "open"), "")
        msg = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
        pi = contexto(Ti)
        Ti.pagina = pi
        u.abrir_app(Ti, "#/u/" + fila["clave"].replace("-", "").upper())
        pi.wait_for_timeout(3000)
        esperar(pi, r"te invitó|te invita a su san", espera=15)
        tarjeta = " | ".join(u.leidos(pi))
        foto(pi, "g1-tarjeta-invitacion", f"Tarjeta de invitación del san «{nombre}» (creado con el paso a paso)", "enlace del san", abajo=True)
        rx = r"(?:lun|mar|mié|jue|vie|sáb|dom)\w*\.? \d{1,2} \w{3}"
        f_t, f_m = re.findall(rx, tarjeta), re.findall(rx, msg)
        dia_t = re.findall(r"cada (lunes|martes|miércoles|jueves|viernes|sábado|domingo)", tarjeta)
        dia_m = re.findall(r"\((?:los |el )?([^)]*)\)", msg)
        nota(f"[G1] San «{nombre}» creado con el paso a paso. Tarjeta: «{re.search(r'Se paga[^|]*', tarjeta).group(0) if re.search(r'Se paga[^|]*', tarjeta) else '(no se leyó «Se paga»)'}»; fechas en la tarjeta {f_t[:2]}; día en la tarjeta {dia_t[:1]}")
        nota(f"[G1] Mensaje de WhatsApp: «{msg.replace(chr(10), ' ⏎ ')[:300]}»; fechas en el mensaje {f_m[:2]}; entre paréntesis {dia_m[:1]}")
        nota(f"[G1] ¿misma primera fecha en tarjeta y mensaje?: " + ("sí → BIEN" if (f_t and f_m and f_t[0][-6:] == f_m[0][-6:]) or (f_t and any(f_t[0][-6:] in x for x in [msg])) else "NO o no se pudo comparar → ver las notas de arriba"))
    T("G1 tarjeta y mensaje del san creado con el paso a paso", g1)

    # ---- R3: Excel de punta a punta con muchos tipos de archivo .xlsx
    def xlsx_hecho(ruta, filas, hoja="Hoja1", compartidas=False):
        """Un .xlsx mínimo hecho a mano (como lo haría otra librería): celdas str/int/float o ('f', serie) para fecha de Excel."""
        def col(c):
            return "ABCDEFGH"[c]
        textos = []
        def celda(c, f, v):
            ref = f"{col(c)}{f + 1}"
            if v is None or v == "":
                return ""
            if isinstance(v, tuple):
                return f'<c r="{ref}" s="1"><v>{v[1]}</v></c>'
            if isinstance(v, (int, float)) and not isinstance(v, bool):
                return f'<c r="{ref}"><v>{v}</v></c>'
            t = str(v).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            if compartidas:
                textos.append(t)
                return f'<c r="{ref}" t="s"><v>{len(textos) - 1}</v></c>'
            return f'<c r="{ref}" t="inlineStr"><is><t>{t}</t></is></c>'
        filas_xml = "".join(f'<row r="{i + 1}">' + "".join(celda(c, i, v) for c, v in enumerate(fila)) + "</row>" for i, fila in enumerate(filas))
        ncol = max((len(f) for f in filas), default=1)
        sheet = f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><dimension ref="A1:{col(ncol - 1)}{len(filas)}"/><sheetData>{filas_xml}</sheetData></worksheet>'
        with zipfile.ZipFile(ruta, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' + ('<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>' if compartidas else "") + '</Types>')
            z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>')
            z.writestr("xl/workbook.xml", f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="{hoja}" sheetId="1" r:id="rId1"/></sheets></workbook>')
            rels = '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
            if compartidas:
                rels += '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>'
            z.writestr("xl/_rels/workbook.xml.rels", f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">{rels}</Relationships>')
            z.writestr("xl/styles.xml", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs></styleSheet>')
            z.writestr("xl/worksheets/sheet1.xml", sheet)
            if compartidas:
                z.writestr("xl/sharedStrings.xml", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="%d" uniqueCount="%d">' % (len(textos), len(textos)) + "".join(f"<si><t>{t}</t></si>" for t in textos) + "</sst>")

    H = ["Nombre", "Números", "Teléfono", "Fecha de cobro (opcional)"]
    GENTE = [["Josefina Almonte", 2, "809-555-0141", ""], ["Hipólito Gómez", 1, "809-555-0142", ""], ["Dulce María Cabrera", 1, "809-555-0143", ""]]
    VARIANTES = [
        ("1 sharedStrings y hoja «Hoja1» (como Numbers/Google)", dict(filas=[H] + GENTE, compartidas=True)),
        ("2 celdas de números como texto", dict(filas=[H] + [[f[0], str(f[1]), f[2], f[3]] for f in GENTE])),
        ("3 hoja con otro nombre «Lista»", dict(filas=[H] + GENTE, hoja="Lista")),
        ("4 títulos en minúsculas y sin tildes", dict(filas=[["nombre", "numeros", "telefono", "fecha de cobro"]] + GENTE)),
        ("5 columnas en otro orden (Teléfono, Nombre, Números)", dict(filas=[["Teléfono", "Nombre", "Números"]] + [[f[2], f[0], f[1]] for f in GENTE])),
        ("6 una columna extra «Notas» en medio", dict(filas=[["Nombre", "Notas", "Números", "Teléfono", "Fecha de cobro (opcional)"]] + [[f[0], "ojo", f[1], f[2], f[3]] for f in GENTE])),
        ("7 filas vacías al final", dict(filas=[H] + GENTE + [[], ["", "", "", ""], [None, None]])),
        ("8 números escritos «1.0» y 1.0 (float)", dict(filas=[H, ["Josefina Almonte", "2.0", "809-555-0141", ""], ["Hipólito Gómez", 1.0, "809-555-0142", ""], ["Dulce María Cabrera", "1.0", "809-555-0143", ""]])),
        ("9 fecha de cobro como texto «14/01/2027»", dict(filas=[H, GENTE[0][:3] + ["14/01/2027"], GENTE[1], GENTE[2]])),
        ("10 fecha de cobro como fecha de Excel (serie 46036)", dict(filas=[H, GENTE[0][:3] + [("f", 46036)], GENTE[1], GENTE[2]])),
    ]

    def preguntas_r3(p, etq, tras_crear=None):
        vistas = []
        hecho_tc = [False]
        for _ in range(16):
            if hay(p, r"Armar el san|¿Cómo vas a llenar tu san\?|Invita con el enlace"):
                break
            if hay(p, r"¿Cómo se llama tu san\?"):
                vistas.append("nombre")
                escribir_libre(p, r"Nombre del san", f"San Excel {etq}")
                opt(p, r"^Seguir$", 6)
            elif hay(p, r"¿Cómo se decide quién cobra primero"):
                vistas.append("orden"); opt(p, r"^Yo pongo las fechas", 6)
            elif hay(p, r"En cada fecha, ¿cuántos números cobran"):
                vistas.append("cuántos cobran")
                opt(p, r"^Varios en la misma fecha", 4)
                p.wait_for_timeout(1000)
                if not opt(p, r"por fecha ·", 4):
                    opt(p, r"^Uno solo", 4)
            elif hay(p, r"¿A quién se le paga la cuota"):
                vistas.append("a quién"); opt(p, r"^A mí, y yo entrego", 6)
            elif hay(p, r"¿Cobras comisión"):
                vistas.append("comisión"); opt(p, r"^No\b", 6)
            elif hay(p, r"Así queda tu san"):
                if vistas.count("resumen") == 0:
                    vistas.append("resumen")
                elif vistas.count("resumen") == 4:
                    vistas.append("atascado: " + u.volcado(p, 260))
                    break
                else:
                    vistas.append("resumen")
                if hay(p, r"Así nadie ahorra"):
                    opt(p, r"^Fechas\b|^Cobran por fecha", 5)
                else:
                    if opt(p, r"^Crear san$", 8) and tras_crear and not hecho_tc[0]:
                        hecho_tc[0] = True
                        tras_crear()
            elif hay(p, r"^Seguir$|^Guardar y volver$"):
                vistas.append("otra: " + " | ".join(x[:40] for x in u.leidos(p))[:140]); opt(p, r"^Seguir$|^Guardar y volver$", 6)
            p.wait_for_timeout(2200)
        return vistas

    def r3_un(i, desc, ruta, yo="si"):
        R = cuenta(f"x{i}", "Rosa", "Excel", creadas=CREADAS)
        etq = f"v{i}"
        try:
            p = abrir(R)
            abrir_nuevo_san(p)
            esperar(p, r"¿Qué quieres hacer\?", espera=12)
            tocar(p, r"Traerlo de Excel", espera=12)
            esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
            tocar(p, r"Sí, la subo ahora", espera=8)
            esperar(p, r"Traer desde Excel", espera=15)
            p.wait_for_timeout(1000)
            with p.expect_file_chooser(timeout=15000) as fc:
                tocar(p, r"^Elegir (mi )?archivo$", espera=8)
            fc.value.set_files(ruta)
            p.wait_for_timeout(3500)
            if not hay(p, r"Revisa lo que leímos"):
                nota(f"[R3 {etq}] {desc}: tras subir NO sale «Revisa lo que leímos»; se lee: " + u.volcado(p, 300))
                foto(p, f"r3-{etq}-error", f"R3 {desc}: tras subir el archivo", "Excel → Elegir mi archivo", abajo=False)
                return
            leido = " | ".join(x[:70] for x in u.leidos(p))
            resumen_lectura = re.search(r"\d+ personas? · [^|]*", leido)
            nota(f"[R3 {etq}] {desc}: la app leyó «{resumen_lectura.group(0)[:90] if resumen_lectura else leido[:160]}»")
            if yo == "no":
                for _ in range(6):
                    if hay(p, r"No estoy en la lista"):
                        break
                    rodar(p, 450)
                    p.wait_for_timeout(500)
                opt(p, r"^No estoy en la lista", 6)
                p.wait_for_timeout(1000)
            if not opt(p, r"^Seguir$", 8):
                nota(f"[R3 {etq}] no se encontró «Seguir»; se lee: " + leido[:200])
                return
            p.wait_for_timeout(2500)
            vistas = preguntas_r3(p, etq)
            p.wait_for_timeout(3500)
            pantalla = [x for x in u.leidos(p)]
            titulo = " | ".join(x[:50] for x in pantalla[:4])
            botones = [x[:60] for x in pantalla if re.search(r"enlace|nvi", x, re.I)]
            s = (sdb(f"sanes?organizadora_id=eq.{R.id}&select=id,nombre&order=creado.desc&limit=1") or [{}])[0]
            ms = miembros_de(s["id"]) if s.get("id") else []
            cods = codigos_de(s["id"]) if s.get("id") else {}
            nota(f"[R3 {etq}] {desc}: preguntas {' > '.join(vistas)}; tras «Crear san» llega a «{titulo}»; textos con «enlace» o «enviar»: {botones or 'ninguno'}; en la base: {len(ms)} miembros ({len(cods)} con código)")
            foto(p, f"r3-{etq}-tras-crear", f"R3 {desc}: pantalla tras «Crear san»", "Excel → … → Crear san", abajo=False)
            # «Listo» → Invitaciones
            if hay(p, r"Armar el san"):
                if opt(p, r"^Acomodar a los que faltan", 4):
                    p.wait_for_timeout(2500)
                if opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 8):
                    p.wait_for_timeout(5000)
                    pant2 = u.leidos(p)
                    filas_env = sum(1 for x in pant2 if re.search(r"^Enviar invitación", x))
                    todos = any(re.search(r"Enviar a todos", x) for x in pant2)
                    ms2 = miembros_de(s["id"]); c2 = codigos_de(s["id"])
                    nota(f"[R3 {etq}] tras «Listo»: pantalla «{' | '.join(x[:40] for x in pant2[:3])}»; filas «Enviar invitación»: {filas_env}; «Enviar a todos, uno por uno»: {'sí' if todos else 'no'}; en la base {len(ms2)} miembros ({len(c2)} con código)")
                    if i <= 3:
                        foto(p, f"r3-{etq}-invitaciones", f"R3 {desc}: tras «Listo»", "Armar → Listo", abajo=False)
                else:
                    nota(f"[R3 {etq}] en Armar no se pudo tocar «Listo»; se lee: " + " | ".join(x[:40] for x in u.leidos(p))[:200])
        except Exception as ex:
            nota(f"[R3 {etq}] {desc}: SE DETUVO: {type(ex).__name__} {u.limpio(ex)[:200]}")

    def r3_alexis(ruta=None, letra="xa", yo="si"):
        ruta = ruta or u.excel_estructura_real(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_estructura_real.xlsx"))
        R = cuenta(letra, "Rosa", "Alexis", creadas=CREADAS)
        p = abrir(R)
        abrir_nuevo_san(p)
        esperar(p, r"¿Qué quieres hacer\?", espera=12)
        tocar(p, r"Traerlo de Excel", espera=12)
        esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
        tocar(p, r"Sí, la subo ahora", espera=8)
        esperar(p, r"Traer desde Excel", espera=15)
        p.wait_for_timeout(1000)
        nota(f"[R3 Alexis] pantalla de subir: " + " | ".join(x[:60] for x in u.leidos(p))[:300])
        with p.expect_file_chooser(timeout=15000) as fc:
            tocar(p, r"^Elegir (mi )?archivo$", espera=8)
        fc.value.set_files(ruta)
        p.wait_for_timeout(4000)
        nota("[R3 Alexis] «Revisa lo que leímos» (parte de arriba): " + u.volcado(p, 900))
        foto(p, "r3a-revision", "R3 con la estructura del Excel de Alexis: «Revisa lo que leímos»", "Excel → Elegir mi archivo", abajo=True)
        for _ in range(6):
            if hay(p, r"¿Tú estás en la lista\?"):
                break
            rodar(p, 450)
            p.wait_for_timeout(500)
        nota("[R3 Alexis] zona «¿Tú estás en la lista?»: " + u.volcado(p, 600))
        nota(f"[R3 Alexis] camino «{yo}»: antes de responder, «Seguir» " + ("se ve" if hay(p, r"^Seguir$") else "NO se ve") + "; " + u.volcado(p, 300))
        if yo == "si":
            opt(p, r"^Sí, soy esta fila", 6)
        else:
            opt(p, r"^No estoy en la lista", 6)
        p.wait_for_timeout(1200)
        nota(f"[R3 Alexis] tras responder «{yo}»: " + u.volcado(p, 500))
        foto(p, "r3a-estoy", "R3 Alexis: «¿Tú estás en la lista?»", "revisión", abajo=False)
        if not opt(p, r"^Seguir$", 8):
            raise RuntimeError("no hay «Seguir» tras la revisión")
        p.wait_for_timeout(2500)
        nota("[R3 Alexis] primera pantalla tras «Seguir»: " + u.volcado(p, 300))
        vistas = preguntas_r3(p, "alexis")
        p.wait_for_timeout(4000)
        pantalla = u.leidos(p)
        nota(f"[R3 Alexis] preguntas: {' > '.join(vistas)}; pantalla tras «Crear san»: " + " | ".join(x[:70] for x in pantalla)[:700])
        foto(p, "r3a-tras-crear", "R3 Alexis: pantalla tras «Crear san»", "… → Crear san", abajo=True)
        s = (sdb(f"sanes?organizadora_id=eq.{R.id}&select=id,nombre,cupo,cuota,frecuencia,dias,modalidad&order=creado.desc&limit=1") or [{}])[0]
        ms = sdb(f"miembros?san_id=eq.{s['id']}&select=id,nombre,estado,numeros,rol,sin_app") if s.get("id") else []
        if hay(p, r"Manda a cada persona su enlace"):
            pant = u.leidos(p)
            filas_i = [x.replace("\n", " · ")[:110] for x in pant if re.search(r"números? ·|número ·", x)]
            nota(f"[R3 Alexis] LLEGA A «Invitaciones»: «Enviar a todos»: " + ", ".join(x[:40] for x in pant if "Enviar a todos" in x) + f"; filas ({len(filas_i)}): " + " || ".join(filas_i))
            for k_ in range(len(filas_i)):
                capturado(p)
                if opt(p, r"^Copiar su mensaje$", 4, indice=k_):
                    p.wait_for_timeout(1000)
                    leer_capturas(p, f"[R3 Alexis] mensaje de la fila {k_ + 1}")
        cob = sdb(f"cobros?san_id=eq.{s['id']}&select=miembro_id,fecha_id") if s.get("id") else []
        nota(f"[R3 Alexis] base: {len(ms)} miembros, números por miembro {[m.get('numeros') for m in ms]}, suma {sum(float(m.get('numeros') or 0) for m in ms)}, cobros pedidos {len(cob)}")
        nota("[R3 Alexis] base, san: " + json.dumps(s, ensure_ascii=False, default=str)[:260])
        nota("[R3 Alexis] base, miembros: " + "; ".join(f"{m['nombre']} {m['estado']} nº{m.get('numeros')} {m.get('rol')}" for m in ms))
        nota(f"[R3 Alexis] base: códigos {len(codigos_de(s['id']))}; fechas {len(sdb('fechas?san_id=eq.' + s['id'] + '&select=id') or [])}")
        # lo que tocaría quien quiere «enviar el enlace»
        capturado(p)
        if opt(p, r"Enlace general del san", 6):
            p.wait_for_timeout(2500)
            nota("[R3 Alexis] tocar «Enlace general del san» lleva a: " + " | ".join(x[:60] for x in u.leidos(p))[:420])
            foto(p, "r3a-enlace-general", "R3 Alexis: lo que sale al tocar «Enlace general del san»", "Armar → Enlace general del san", abajo=False)
            leer_capturas(p, "[R3 Alexis] «Enlace general del san»")
            opt(p, r"^Cerrar$|^Volver$", 3)
            p.wait_for_timeout(1200)
        if hay(p, r"Armar el san"):
            if opt(p, r"^Acomodar a los que faltan", 4):
                p.wait_for_timeout(2500)
            nota("[R3 Alexis] antes de «Listo»: " + " | ".join(x[:50] for x in u.leidos(p))[:300])
            if opt(p, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 8):
                p.wait_for_timeout(5000)
                pant2 = u.leidos(p)
                nota("[R3 Alexis] tras «Listo»: " + " | ".join(x[:60] for x in pant2)[:700])
                foto(p, "r3a-tras-listo", "R3 Alexis: tras «Listo»", "Armar → Listo", abajo=True)
                capturado(p)
                if opt(p, r"^Enviar invitación$", 5):
                    p.wait_for_timeout(1500)
                    leer_capturas(p, "[R3 Alexis] «Enviar invitación» (primera fila)")
                ms2 = sdb(f"miembros?san_id=eq.{s['id']}&select=id,nombre,estado,numeros")
                nota(f"[R3 Alexis] base tras «Listo»: {len(ms2)} miembros, {len(codigos_de(s['id']))} con código")
            else:
                nota("[R3 Alexis] no se pudo tocar «Listo»; se lee: " + " | ".join(x[:50] for x in u.leidos(p))[:260])
    T("R3a Excel de Alexis, «Sí, soy esta fila»", lambda: r3_alexis(None, "xa", "si"))
    T("R3a Excel de Alexis, «No estoy en la lista»", lambda: r3_alexis(None, "xb", "no"))
    T("R3a Excel con la plantilla de la app sin tocar", lambda: r3_alexis(f"/tmp/plantilla-real-{u.NAVEGADOR}.xlsx", "xp", "si"))

    def r3_variantes():
        origen = u.excel_estructura_real(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_estructura_real.xlsx"))
        def editar(destino, f):
            with zipfile.ZipFile(origen) as zi, zipfile.ZipFile(destino, "w", zipfile.ZIP_DEFLATED) as zo:
                for it in zi.infolist():
                    c = zi.read(it.filename)
                    if it.filename == "xl/worksheets/sheet1.xml":
                        c = f(c.decode("utf-8")).encode("utf-8")
                    zo.writestr(it.filename, c)
        os.makedirs("/tmp/r3", exist_ok=True)
        casos = [
            ("A el original, pero «No estoy en la lista»", lambda x: x, "no"),
            ("B sin la fecha de quien organiza (fila 2)", lambda x: x.replace('<c r="D2" t="s"><v>4</v></c>', ""), "si"),
            ("C sin la fecha de Pedro (fila 5, «17ene2027»)", lambda x: x.replace('<c r="D5" t="s"><v>11</v></c>', ""), "si"),
            ("D sin ninguna fecha", lambda x: x.replace('<c r="D2" t="s"><v>4</v></c>', "").replace('<c r="D5" t="s"><v>11</v></c>', ""), "si"),
            ("E teléfonos todos como texto", lambda x: re.sub(r'<c r="(C[3-6])" s="1"><v>(\d+)</v></c>', lambda m: f'<c r="{m.group(1)}" t="inlineStr"><is><t>{m.group(2)}</t></is></c>', x), "si"),
        ]
        for n_, (desc, f, yo) in enumerate(casos, 20):
            ruta = f"/tmp/r3/a{n_}.xlsx"
            editar(ruta, f)
            r3_un(n_, desc, ruta, yo)
    T("R3v variantes del Excel de Alexis", r3_variantes)

    def r3_trazas(ruta, letra, yo, etq):
        R = cuenta(letra, "Rosa", "Alexis", creadas=CREADAS)
        p = abrir(R)
        reg = {"on": False, "llamadas": [], "errores": [], "consola": [], "pageerror": [], "armar": [], "otras": []}
        t0 = [time.time()]
        host = urllib.parse.urlsplit(u.URL).netloc
        def respuesta(resp):
            if not reg["on"] or host not in resp.url:
                return
            sp = urllib.parse.urlsplit(resp.url)
            if "/rpc/" in sp.path:
                nombre = "rpc " + sp.path.split("/rpc/")[1]
            elif sp.path.startswith("/rest/v1/"):
                nombre = sp.path.split("/rest/v1/")[1].split("?")[0] + (" (" + resp.request.method + ")")
            else:
                nombre = sp.path[:30]
            if "/auth/" in sp.path or "storage" in sp.path:
                return
            reg["llamadas"].append(f"{nombre} {resp.status}")
            try:
                cuerpo_env = resp.request.post_data or ""
            except Exception:
                cuerpo_env = ""
            if resp.status >= 300:
                try:
                    t = resp.text()[:300]
                except Exception:
                    t = "(sin cuerpo)"
                reg["errores"].append(f"{nombre} {resp.status}: {t}")
            if nombre in ("rpc armar_san", "rpc cambiar_cupo", "rpc guardar_borrador", "rpc crear_san"):
                try:
                    j = json.loads(cuerpo_env)
                except Exception:
                    j = {}
                gente = j.get("p_gente") if isinstance(j, dict) else None
                forma = ""
                if isinstance(gente, list):
                    forma = f"p_gente={len(gente)} elementos; claves del primero {sorted(gente[0].keys()) if gente and isinstance(gente[0], dict) else '-'}; " + "; ".join(
                        "{" + ", ".join(f"{k}={v}" for k, v in g.items() if isinstance(g, dict) and not re.search(r"tel|phone|cel|nombre|name", k, re.I) and not isinstance(v, (dict, list))) + "}" for g in gente)
                otras = {k: v for k, v in (j.items() if isinstance(j, dict) else []) if k not in ("p_gente", "p_fechas") and not re.search(r"tel|phone|cel", k, re.I) and not isinstance(v, (dict, list))}
                reg["armar"].append(f"{nombre}: {forma} otros {otras}")
        p.on("response", respuesta)
        p.on("console", lambda m: reg["on"] and reg["consola"].append(f"{m.type}: {m.text[:200]}"))
        p.on("pageerror", lambda e: reg["pageerror"].append(str(e)[:300]) if reg["on"] else None)
        abrir_nuevo_san(p)
        esperar(p, r"¿Qué quieres hacer\?", espera=12)
        tocar(p, r"Traerlo de Excel", espera=12)
        esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
        tocar(p, r"Sí, la subo ahora", espera=8)
        esperar(p, r"Traer desde Excel", espera=15)
        with p.expect_file_chooser(timeout=15000) as fc:
            tocar(p, r"^Elegir (mi )?archivo$", espera=8)
        fc.value.set_files(ruta)
        p.wait_for_timeout(4000)
        for _ in range(6):
            if hay(p, r"¿Tú estás en la lista\?"):
                break
            rodar(p, 450)
            p.wait_for_timeout(500)
        opt(p, r"^Sí, soy esta fila" if yo == "si" else r"^No estoy en la lista", 6)
        p.wait_for_timeout(1000)
        opt(p, r"^Seguir$", 8)
        p.wait_for_timeout(2500)
        reg["on"] = True
        franjas = []
        def mirar():
            t_ini = time.time()
            vistos = []
            while time.time() - t_ini < 8:
                try:
                    for x in u.leidos(p):
                        x1 = x.replace("\n", " · ")[:90]
                        if x1 not in vistos:
                            vistos.append(x1)
                except Exception:
                    pass
                p.wait_for_timeout(300)
            franjas.extend(vistos)
        preguntas_r3(p, etq, tras_crear=mirar)
        p.wait_for_timeout(3000)
        reg["on"] = False
        T0 = f"[R3 trazas {etq} {yo}]"
        cad = " > ".join(reg["llamadas"])
        for i_ in range(0, len(cad), 800):
            nota(f"{T0} llamadas a Supabase (en orden) {i_ // 800 + 1}: {cad[i_:i_ + 800]}")
        nota(f"{T0} errores no-2xx: {' || '.join(reg['errores']) or 'ninguno'}")
        nota(f"{T0} forma de armar_san / cambiar_cupo / guardar_borrador / crear_san: {' || '.join(reg['armar'])[:1500] or 'NO SE LLAMÓ a ninguno'}")
        nota(f"{T0} console ({len(reg['consola'])}): {' || '.join(reg['consola'])[:900] or '-'}")
        nota(f"{T0} pageerror ({len(reg['pageerror'])}): {' || '.join(reg['pageerror'])[:600] or 'ninguno'}")
        nota(f"{T0} textos vistos en pantalla durante 8 s tras «Crear san» (cada 300 ms): " + " | ".join(franjas)[:1500])
        nota(f"{T0} pantalla final: " + " | ".join(x[:60] for x in u.leidos(p))[:400])
        foto(p, f"r3s-{etq}-final", f"R3 trazas {etq}: pantalla final tras «Crear san» ({yo})", "Excel → Crear san", abajo=False)
    ALEX = u.excel_estructura_real(os.path.join(os.path.dirname(os.path.abspath(__file__)), "lista_estructura_real.xlsx"))
    T("R3s trazas plantilla, «Sí»", lambda: r3_trazas(f"/tmp/plantilla-real-{u.NAVEGADOR}.xlsx", "sa", "si", "plantilla"))
    T("R3s trazas Alexis, «Sí»", lambda: r3_trazas(ALEX, "sb", "si", "alexis"))
    T("R3s trazas Alexis, «No»", lambda: r3_trazas(ALEX, "sc", "no", "alexis"))

    def r3():
        carpeta = "/tmp/r3"
        os.makedirs(carpeta, exist_ok=True)
        for n_, (desc, kw) in enumerate(VARIANTES, 1):
            ruta = f"{carpeta}/v{n_}.xlsx"
            xlsx_hecho(ruta, **kw)
            r3_un(n_, desc, ruta)
        orig = f"/tmp/plantilla-real-{u.NAVEGADOR}.xlsx"
        if os.path.exists(orig):
            r3_un(11, "11 la plantilla de la app sin tocar", orig)
    T("R3 Excel con muchos tipos de archivo", r3)

    def oscuro():
        p = abrir(C, oscuro=True)
        foto(p, "oscuro-inicio", "Inicio en tema oscuro", "Inicio (iPhone en oscuro)")
        p2 = a_san(C, n1, oscuro=True)
        foto(p2, "oscuro-san-cobros", "Cobros del san en tema oscuro", "San de la oficina → Cobros", abajo=False)
        tocar(p2, r"^Cobros$")
        tocar(p2, r"Tu cobro", espera=10)
        p2.wait_for_timeout(2500)
        foto(p2, "oscuro-hoja-tu-cobro", "Hoja «Tu cobro del…» en tema oscuro", "san → Cobros → Tu cobro", abajo=False)
    T("tema oscuro", oscuro)


def main():
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno")
        print("RESULTADO: 0 capturas, 0 faltan")
        return 1
    from playwright.sync_api import sync_playwright
    t0 = time.time()
    creadas = CREADAS
    ahora = None
    try:
        with urllib.request.urlopen(u.APP_URL + "ahora.json", timeout=20) as r:
            ahora = json.loads(r.read().decode())
            VERSION[0] = str(ahora.get("version", "?"))
    except Exception as ex:
        print(f"versión: no se pudo leer ahora.json ({u.limpio(ex)})", flush=True)
    print(f"galería {u.CORRIDA} navegador {u.NAVEGADOR} versión {VERSION[0]}", flush=True)
    try:
        with sync_playwright() as pw:
            GLOBAL["nav"] = u.lanzar(pw)
            try:
                if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "MODO_CAPTURAS8")):
                    sys.modules.setdefault("galeria", sys.modules[__name__])
                    import capturas8   # 10 capturas de la 0.33.1
                    capturas8.correr()
                elif os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "MODO_CAPTURAS7")):
                    sys.modules.setdefault("galeria", sys.modules[__name__])
                    import capturas7   # capturas de lo nuevo de la 0.33.0 (sin la siembra grande)
                    capturas7.correr()
                else:
                    G = sembrar(creadas, GLOBAL["nav"])
                    print(f"siembra lista en {int(time.time() - t0)} s", flush=True)
                    pasos(G)
            finally:
                for r in creadas:
                    u.cerrar_contexto(r)
                GLOBAL["nav"].close()
    except Exception as ex:
        print(f"MAL   galería: {type(ex).__name__} {u.limpio(ex)[:200]}", flush=True)
        INDICE.append(f"FALTA — todo lo que sigue — la corrida se cortó: {type(ex).__name__} {u.limpio(ex)[:120]}")
        FALTAN[0] += 1
    finally:
        u.limpiar(creadas)
    cab = f"Versión publicada: {VERSION[0]} · navegador: {u.NAVEGADOR} · fecha: {datetime.datetime.utcnow().strftime('%Y-%m-%d %H:%M')} UTC"
    with open(os.path.join(SAL, "INDICE.md"), "w", encoding="utf-8") as f:
        f.write(cab + "\n\n" + "\n".join(INDICE) + "\n")
        if EVID:
            f.write("\nEVIDENCIA (lo que devolvió la base o lo que se leyó en pantalla; no son capturas)\n\n" + "\n".join("NOTA — " + x for x in EVID) + "\n")
    print(cab, flush=True)
    print(f"tardó {int(time.time() - t0)} s", flush=True)
    print(f"RESULTADO: {sum(1 for x in INDICE if not x.startswith('FALTA'))} capturas, {FALTAN[0]} faltan", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
