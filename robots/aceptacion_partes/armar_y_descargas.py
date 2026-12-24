"""R4 (armar) y R9 (descargas)."""
import os
import re
import urllib.parse
import urllib.request
import zipfile
from datetime import timedelta

import galeria as g
import util as u
from util import tocar, esperar, hay
from aceptacion_partes.comunes import Falla, exige, leido
from aceptacion_partes.asistente import abrir_nuevo_san, codigos_de, hoja_agregar, ir_a_armar, miembros_de, ver_inv


def r4(doble=False, sfx="", recargar=False):
    D = g.cuenta("r4d" + sfx, "Carmen", "Cuatro", creadas=g.CREADAS)
    I = g.cuenta("r4i" + sfx, "Yaritza", "Invitada", creadas=g.CREADAS)
    s = g.crear_san(D, "San R4", cuota=1500, cupo=4, orden="sorteo_app", entran_solos=False, primer_pago=(g.hoy() + timedelta(days=21)).isoformat())
    q = ir_a_armar(D, "San R4")
    # persona 1 (la que va a aceptar): «Agregar» y «Enviarle la invitación por WhatsApp» en ESE toque
    hoja_agregar(q)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Yaritza")
    g.capturado(q)
    tocar(q, r"^Agregar$", espera=8, doble=doble)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    nuevos = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
    cods = codigos_de(s)
    exige(len(nuevos) == 1 and nuevos[0]["id"] in cods, "«Agregar»: debe quedar UNA persona invitada con código", q, f"{len(nuevos)} miembros no organizadora, {len(cods)} códigos")
    m1, cod1 = nuevos[0], cods[nuevos[0]["id"]]
    g.capturado(q)
    tocar(q, r"^Enviarle la invitación por WhatsApp$", espera=8)
    q.wait_for_timeout(1500)
    items = g.capturado(q)
    url = next((i["v"] for i in items if i["k"] == "open"), "")
    texto = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query).get("text", [""])[0] if url else ""
    exige("wa.me" in url, "«Enviarle la invitación por WhatsApp» debe abrir wa.me en ese toque", q, f"código de la persona {cod1[:4]}…")
    exige(cod1 in texto and "Yaritza" in texto, "el mensaje debe llevar el código y el nombre de ESA persona", q, f"texto: {texto[:120]}")
    g.foto(q, "r4-hoja-agregada", "R4: «Listo: agregamos a Yaritza.» con los botones de enviar y copiar", "Armar → Agregar persona → Agregar", abajo=False)
    # persona 2: queda sin aceptar
    tocar(q, r"^Agregar otra persona$", espera=8) if q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).count() == 0 else None
    q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Nicolás Segundo")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    cods = codigos_de(s)
    m2 = next((m for m in miembros_de(s) if m["nombre"] == "Nicolás Segundo"), None)
    exige(m2 is not None and m2["id"] in cods, "la segunda persona debe quedar invitada con código", q, f"{len(cods)} códigos")
    cod2 = cods[m2["id"]]
    # persona 3: para completar el cupo (sin cupo lleno «Listo» no se puede tocar)
    tocar(q, r"^Agregar otra persona$", espera=8)
    q.get_by_role("textbox", name=re.compile(r"Para quién es|A quién se lo mandas")).first.wait_for(timeout=8000)
    g.escribir_libre(q, r"Para quién es|A quién se lo mandas", "Tercera Persona")
    tocar(q, r"^Agregar$", espera=8)
    esperar(q, r"Listo: agregamos a", espera=15)
    q.wait_for_timeout(800)
    tocar(q, r"^Cerrar$", espera=8)
    q.wait_for_timeout(1200)
    if recargar:   # R10: recargar a mitad de R4 (con tres personas ya agregadas)
        q.reload(wait_until="load")
        q.wait_for_timeout(7000)
        g.opt(q, r"^Acepto y sigo$", 3)
        pend = []
        if not hay(q, r"Armar el san"):
            pend.append(Falla("R4: al recargar en Armar debe volver a Armar", leido(q), ""))
        ms_ = [m for m in miembros_de(s) if m["rol"] != "organizadora"]
        cods_ = codigos_de(s)
        if len(ms_) != 3 or len(cods_) != 3:
            raise Falla("R4: recargar no debe duplicar ni perder a nadie en la base", leido(q), f"{len(ms_)} personas invitadas y {len(cods_)} códigos (deben ser 3 y 3)")
        v1 = ver_inv(cod1)
        exige(bool(v1 and v1[0].get("personal")), "R4: tras recargar, el enlace ya enviado debe seguir sirviendo", q, "ver_invitacion no devuelve la invitación personal")
        if pend:
            raise pend[0]
    # la invitada abre el enlace y ve lo suyo
    pi = g.contexto(I)
    I.pagina = pi
    u.abrir_app(I, "#/u/" + cod1)
    esperar(pi, r"te invitó|te invita a su san|[Ii]nvitación", espera=20)
    pi.wait_for_timeout(2500)
    tarjeta = " | ".join(u.leidos(pi))
    for rotulo, rx in (("lo que paga", r"Pagas RD\$[\d,]+"), ("lo que cobra", r"Cobras RD\$[\d,]+( una vez| el |,? cada vez)|Cobras \d+ veces"), ("su fecha o su frase", r"Tu fecha de cobro:|Tu fecha sale|Tu fecha la pone|Primera cuota:|[Ss]orteo|Cobras RD\$[\d,]+ el ")):
        exige(re.search(rx, tarjeta) is not None, f"la tarjeta de la invitada debe mostrar {rotulo}", pi, "")
    exige("Ya no quedan lugares" not in tarjeta, "la tarjeta no debe decir «Ya no quedan lugares»", pi, "")
    g.foto(pi, "r4-tarjeta-invitada", "R4: lo que ve la invitada en su enlace personal", "enlace personal", abajo=True)
    tocar(pi, r"^Aceptar$|^Aceptar invitación$", espera=8, doble=doble)
    pi.wait_for_timeout(1500)
    g.opt(pi, r"^Sí, soy yo$", 2)   # 0.33.2: solo sale si el primer nombre de la cuenta no coincide con el de la fila
    if doble:
        try:
            tocar(pi, r"^Sí, entrar$", espera=3, doble=True)
        except AssertionError:
            pass
    else:
        g.opt(pi, r"^Sí, entrar$", 3)
    pi.wait_for_timeout(3500)
    mm = next((m for m in miembros_de(s) if m["id"] == m1["id"]), None)
    exige(mm is not None and mm["estado"] == "activo" and mm.get("persona_id") == I.id, "al aceptar, la invitada queda activa y ligada a su cuenta", pi,
          f"estado {mm['estado'] if mm else '-'}, persona ligada {'sí' if mm and mm.get('persona_id') else 'no'}")
    ligadas = [m for m in miembros_de(s) if m.get("persona_id") == I.id]
    exige(len(ligadas) == 1, "la invitada debe quedar UNA sola vez en el san", pi, f"{len(ligadas)} filas ligadas a su cuenta")
    # quien organiza vuelve a Armar: «Aceptó» con su nombre
    q = ir_a_armar(D, "San R4")
    q.wait_for_timeout(500)
    textos = " | ".join(u.leidos(q))
    for _ in range(5):
        g.rodar(q, 450)
        q.wait_for_timeout(500)
        textos += " | " + " | ".join(u.leidos(q))
    exige("Aceptó" in textos and "Yaritza" in textos, "en Armar debe salir «Aceptó» con su nombre", q, "")
    g.foto(q, "r4-armar-acepto", "R4: Armar con «Aceptó»", "Armar al volver", abajo=False)
    g.rodar(q, -5000)
    # «Listo» guarda → «Invitaciones» con los que faltan
    exige(g.opt(q, r"^Listo(: enviar las invitaciones)?$|^Guardar y seguir después", 10), "debe poder tocarse «Listo»", q, "")
    q.wait_for_timeout(5000)
    pant = u.leidos(q)
    texto_p = " | ".join(pant)
    filas = sum(1 for x in pant if re.search(r"^Enviar invitación", x))
    exige("Manda a cada persona su enlace" in texto_p and filas >= 1, "tras «Listo» debe salir «Invitaciones» con los que faltan", q, f"filas «Enviar invitación»: {filas}")
    g.foto(q, "r4-invitaciones", "R4: «Invitaciones» tras «Listo»", "Armar → Listo", abajo=False)
    cods_f = codigos_de(s)
    v2 = ver_inv(cod2)
    exige(cods_f.get(m2["id"]) == cod2 and v2 and v2[0].get("personal"), "el enlace ya enviado a la segunda persona debe seguir sirviendo", q,
          f"código {'igual' if cods_f.get(m2['id']) == cod2 else 'CAMBIÓ'}; ver_invitacion personal: {bool(v2 and v2[0].get('personal'))}")


# ------------------------------------------------------------------ R9: descargas
def es_xlsx(ruta):
    if not zipfile.is_zipfile(ruta):
        return False
    with zipfile.ZipFile(ruta) as z:
        return "xl/workbook.xml" in z.namelist()


def bajar(p, nombre, accion, paso):
    try:
        with p.expect_download(timeout=10000) as info:
            accion()
        d = info.value
    except Exception as ex:
        raise Falla(f"{paso}: debe pedir la descarga", leido(p), u.limpio(ex)[:100])
    ruta = f"/tmp/acept-{nombre}.bin"
    d.save_as(ruta)
    tam = os.path.getsize(ruta)
    exige(es_xlsx(ruta) and tam > 1000, f"{paso}: debe bajar un .xlsx válido", p, f"«{d.suggested_filename}» {tam} bytes, xlsx: {es_xlsx(ruta)}")
    p.wait_for_timeout(1500)
    exige(hay(p, r"[Dd]escargamos"), f"{paso}: debe salir el aviso de dónde quedó (Listo: descargamos…)", p, f"«{d.suggested_filename}» {tam} bytes")
    return d.suggested_filename


def r9():
    R = g.cuenta("r9", "Rosa", "Nueve", creadas=g.CREADAS)
    M = g.cuenta("r9m", "Josué", "Nueve", creadas=g.CREADAS)
    f0 = g.hoy() - timedelta(days=7)
    sid = g.crear_san(R, "San R9", cuota=1000, cupo=2, primer_pago=f0.isoformat())
    gente = [{"nombre": "Yo", "numeros": 1, "yo": True, "cobros": [{"n": 1, "numeros": 1, "pedido": True}]},
             {"nombre": f"{M.nombre} {M.apellido}", "telefono": M.telefono, "numeros": 1, "cobros": [{"n": 2, "numeros": 1, "pedido": True}]}]
    g.armar(R, sid, g.fechas_semanales(f0, 2), gente)
    g.aceptar(sid, M)
    st, x = R.rpc("activar_san", p_san=sid)
    if st >= 300:
        R.rpc("sortear_reparto", p_san=sid)
        R.rpc("activar_san", p_san=sid)
    p = g.contexto(R, gancho=False)
    R.pagina = p
    u.abrir_app(R)
    g.opt(p, r"^Acepto y sigo$", 6)
    esperar(p, r"Hola, ", espera=25)
    p.wait_for_timeout(1200)
    # plantilla desde Excel
    abrir_nuevo_san(p)
    tocar(p, r"Traerlo de Excel", espera=12)
    esperar(p, r"¿Ya tienes tu lista en Excel", espera=12)
    bajar(p, "modelo", lambda: tocar(p, r"Todavía no: descargar (el modelo|la plantilla)", espera=8), "«Todavía no: descargar la plantilla»")
    tocar(p, r"Sí, la subo ahora", espera=8)
    esperar(p, r"Traer desde Excel", espera=15)
    bajar(p, "plantilla", lambda: tocar(p, r"Descargar la plantilla$", espera=8), "«Descargar la plantilla»")
    g.foto(p, "r9-plantilla", "R9: tras «Descargar la plantilla»", "Nuevo san → Traerlo de Excel → Sí, la subo ahora", abajo=False)
    # Excel completo del san y cuadre
    q = g.contexto(R, gancho=False)
    R.pagina = q
    u.abrir_app(R)
    esperar(q, r"Hola, ", espera=25)
    tocar(q, r"^Sanes$")
    q.wait_for_timeout(1500)
    for _ in range(6):
        if g.opt(q, "San R9", 3):
            break
        g.rodar(q, 350)
        q.wait_for_timeout(600)
    esperar(q, r"Cobros|Más opciones|¿Cómo vas a cobrar\?", espera=25)
    if hay(q, r"¿Cómo vas a cobrar\?"):
        esperar(q, r"En San R9[^,]*,", espera=6)   # 0.38.1: el san va en el texto de abajo, no en el título
        tocar(q, r"^En efectivo", espera=6)
        q.wait_for_timeout(2500)
        esperar(q, r"Cobros|Más opciones", espera=20)
    q.wait_for_timeout(1500)
    tocar(q, r"^Más opciones$", espera=8)
    q.wait_for_timeout(1200)
    bajar(q, "excel-san", lambda: tocar(q, r"Descargar Excel (completo )?del san|Descargar Excel completo", espera=8), "«Descargar Excel completo del san»")
    tocar(q, r"^Más opciones$", espera=8)
    q.wait_for_timeout(1000)
    exige(hay(q, r"Cuadre del san|Mi cuadre"), "el menú del san debe tener «Cuadre del san»", q, "")
    tocar(q, r"^Cuadre del san$|^Mi cuadre$", espera=8)
    esperar(q, r"Descargar (el|este) cuadre", espera=15)
    bajar(q, "cuadre", lambda: tocar(q, r"^Descargar (el|este) cuadre", espera=8), "Cuadre → «Descargar este cuadre»")
    g.foto(q, "r9-cuadre", "R9: Cuadre del san tras descargar", "san → Más opciones → Cuadre del san", abajo=False)
