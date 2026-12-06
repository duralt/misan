#!/usr/bin/env python3
"""Robots dentro de la app: un Chromium de verdad abre la versión de prueba y la recorre como personas distintas.

E1 invitar por enlace · E2 empezar y pagar · E3 travesuras. Ver ../supabase/nube/README.md para las reglas.
"""
import re
import sys

import util as u
from util import ok, fallo, salto, chk, Corte, http, lista, msg, paso, tocar, escribir, esperar, hay, abrir_app


def clave_de(ana, san):
    st, r = http("GET", f"/rest/v1/sanes?id=eq.{san}&select=clave", llave=u.SERVICIO)
    return lista(r)[0]["clave"] if st < 300 and lista(r) else None


def san_de(ana):
    st, r = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{ana.id}&select=id,clave&order=creado_en.desc&limit=1", llave=u.SERVICIO)
    if st >= 300:
        st, r = http("GET", f"/rest/v1/sanes?organizadora_id=eq.{ana.id}&select=id,clave&limit=1", llave=u.SERVICIO)
    return lista(r)[0] if lista(r) else None


# ---------------------------------------------------------------- E1
def e1(nav, ana, beto, caro):
    est = {}
    nombre_san = f"San Robot {u.CORRIDA[:4]}"

    # 1. Ana entra con sesión y ve Inicio
    pa = u.abrir_contexto(nav, ana)

    def p1():
        abrir_app(ana)
        try:
            esperar(pa, r"Hola, Ana")
        except AssertionError:
            print("      red: " + u.limpio(" ; ".join(ana.red[-6:])), flush=True)
            raise
    paso(ana, "1. ve Inicio («Hola, Ana»)", p1)

    # 2. Ana crea un san de cuota igual (RD$1,000, 3 personas)
    def p2a():
        tocar(pa, r"^Nuevo san$")
        tocar(pa, r"Crear un san")
        esperar(pa, r"Nuevo san")
    paso(ana, "2a. abre «Nuevo san» con el «+»", p2a)

    def p2b():
        print("      [form] " + u.botones(pa), flush=True)
        escribir(pa, r"Nombre del san", nombre_san)
        print("      [nombre] " + u.botones(pa), flush=True)
        escribir(pa, r"Cuota en RD", "1000")
        print("      [cuota] " + u.botones(pa), flush=True)
        for i in range(7):
            tocar(pa, r"^Menos$")
            pa.wait_for_timeout(250)
        print("      [menos] " + u.botones(pa), flush=True)
        pa.wait_for_timeout(1500)
    paso(ana, "2b. llena nombre, cuota 1000 y 3 personas", p2b)

    def p2c():
        pa.wait_for_timeout(1200)
        for _ in range(4):   # «Seguir» hasta que salga «Crear san» (el asistente tiene 3 pasos)
            if pa.get_by_role("button", name=re.compile(r"^Crear san$")).count() > 0:
                break
            try:
                tocar(pa, r"^Seguir$", espera=6)
            except AssertionError:
                pass
            pa.wait_for_timeout(1200)
            print("      [asistente] " + u.botones(pa), flush=True)
            u.foto(ana, "asistente")
        tocar(pa, r"^Crear san$")
        esperar(pa, r"Armar el san|Invita a tu gente|" + re.escape(nombre_san), espera=25)
    paso(ana, "2c. crea el san y llega a Armar", p2c)

    san = san_de(ana)
    if not san:
        fallo("Ana: el san no quedó en la base", "no se encontró con la llave de servicio")
        raise Corte("sin san")
    est["san"] = san["id"]
    st, r = http("GET", f"/rest/v1/sanes?id=eq.{san['id']}&select=cuota,cupo,nombre", llave=u.SERVICIO)
    f = lista(r)[0] if lista(r) else {}
    chk("Ana: el san quedó con cuota 1000, 3 lugares y su nombre",
        f.get("cuota") == 1000 and f.get("cupo") == 3 and f.get("nombre") == nombre_san, f"{st} {f}")
    clave_db = (san.get("clave") or "").replace("-", "").upper()

    # Abrir «Invitar» (en la pantalla del san) y leer el código del san: la hoja enseña el CÓDIGO (el enlace
    # completo solo se copia con «Compartir enlace»); el enlace se arma con APP_URL + '#/u/' + código.
    def p2d():
        esperar(pa, r"Armar el san")
        tocar(pa, r"^Volver$")
        pa.wait_for_timeout(1500)
        if not hay(pa, r"^Invitar$"):
            # Volver llevó a Inicio: se abre el san desde su tarjeta
            try:
                tocar(pa, re.escape(nombre_san), espera=8)
            except AssertionError:
                abrir_app(ana, "#/san/" + est["san"])
        tocar(pa, r"^Invitar$", espera=20)
        esperar(pa, r"Invitar a ")
        esperar(pa, r"Compartir enlace")
    try:
        paso(ana, "2d. abre «Invitar» en la pantalla del san", p2d)
        visto = [t for t in u.leidos(pa) if clave_db in re.sub(r"[^A-Z0-9]", "", t.upper()) and len(t) < 60]
        chk("Ana: la hoja «Invitar» enseña el código de su san", bool(visto), "no se lee el código en la hoja")
        est["clave"] = clave_db
    except Corte:
        salto("Ana: leer el código en pantalla", "no se llegó a «Invitar»; se lee la clave con la llave de servicio (HALLAZGO si debía poderse)")
        est["clave"] = clave_db
    if not est.get("clave"):
        raise Corte("sin clave")
    enlace = "#/u/" + est["clave"]

    # 3. Beto, con sesión, abre el enlace en frío
    pb = u.abrir_contexto(nav, beto)

    def p3a():
        abrir_app(beto, enlace)
        esperar(pb, r"Ana.* te invitó a formar parte de un san")
        if hay(pb, r"Hola, Beto"):
            raise AssertionError("vio Inicio en vez de la invitación")
    paso(beto, "3a. el enlace en frío enseña la invitación (no Inicio)", p3a)

    def p3b():
        tocar(pb, r"^Aceptar invitación$")
        esperar(pb, r"¿Estás de acuerdo\?")
        tocar(pb, r"^Sí, entrar$")
        esperar(pb, r"Ya estás en|" + re.escape(nombre_san), espera=25)
    paso(beto, "3b. acepta, confirma y queda dentro", p3b)
    st, r = http("GET", f"/rest/v1/miembros?san_id=eq.{est['san']}&persona_id=eq.{beto.id}&select=estado", llave=u.SERVICIO)
    chk("Beto: queda activo en el san (según la base)", lista(r) and lista(r)[0].get("estado") == "activo", f"{st} {msg(r)}")

    # 4. Caro sin sesión: ve la invitación y «Aceptar invitación» la lleva a Entrar
    pc = u.abrir_contexto(nav, caro, con_sesion=False)

    def p4a():
        abrir_app(caro, enlace)
        esperar(pc, r"Ana.* te invitó a formar parte de un san")
        tocar(pc, r"^Aceptar invitación$")
        esperar(pc, r"Entrar|correo|Correo", espera=20)
        if hay(pc, r"¿Estás de acuerdo\?"):
            raise AssertionError("sin sesión llegó a la confirmación")
    paso(caro, "4a. sin sesión ve la invitación y «Aceptar» la lleva a Entrar", p4a, corta=False)
    # Luego se inyecta su sesión y se abre otra vez el enlace
    pc = u.abrir_contexto(nav, caro)

    def p4b():
        abrir_app(caro, enlace)
        esperar(pc, r"Ana.* te invitó a formar parte de un san")
        tocar(pc, r"^Aceptar invitación$")
        esperar(pc, r"¿Estás de acuerdo\?")
        tocar(pc, r"^Sí, entrar$")
        esperar(pc, r"Ya estás en|" + re.escape(nombre_san), espera=25)
    paso(caro, "4b. con su sesión abre el enlace y acepta", p4b)

    # 5. Ana vuelve a Inicio: la campana
    def p5a():
        abrir_app(ana)
        esperar(pa, r"Hola, Ana")
        esperar(pa, r"^Avisos, 2 sin leer$", espera=20)
    paso(ana, "5a. la campana dice «Avisos, 2 sin leer»", p5a, corta=False)

    def p5b():
        tocar(pa, r"^Avisos")
        esperar(pa, r"Beto.*se unió a")
        esperar(pa, r"Caro.*se unió a")
    paso(ana, "5b. ve «Beto … se unió» y «Caro … se unió»", p5b, corta=False)

    def p5c():
        tocar(pa, r"^Volver$|Volver")
        esperar(pa, r"Hola, Ana")
        esperar(pa, r"^Avisos$", espera=15)
        if hay(pa, r"sin leer"):
            raise AssertionError("la campana sigue con avisos sin leer")
    paso(ana, "5c. al volver, la campana dice «Avisos»", p5c, corta=False)

    # 6. Comprobación con la llave de servicio
    st, r = http("GET", f"/rest/v1/miembros?san_id=eq.{est['san']}&estado=eq.activo&select=id", llave=u.SERVICIO)
    chk("El san tiene 3 miembros activos (según la base)", st < 300 and len(lista(r)) == 3, f"{st} {len(lista(r))} miembros")
    return est


def main():
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno (URL o llaves)")
        print("RESULTADO: 0 bien, 1 mal, 0 saltos")
        return 1
    from playwright.sync_api import sync_playwright
    ana, beto, caro = u.Robot("a", "Ana"), u.Robot("b", "Beto"), u.Robot("c", "Caro")
    creadas = []
    sucio = False
    print(f"corrida {u.CORRIDA}", flush=True)
    try:
        for p in (ana, beto, caro):
            u.crear_cuenta(p)
            creadas.append(p)
        ok(f"se crearon {len(creadas)} cuentas de prueba y entraron")
        with sync_playwright() as pw:
            nav = pw.chromium.launch(args=["--no-sandbox"])
            try:
                est = {}
                try:
                    est = e1(nav, ana, beto, caro)
                except Corte:
                    print("      (se corta E1)", flush=True)
                except Exception as e:
                    fallo("E1", f"{type(e).__name__} {e}")
            finally:
                for p in creadas:
                    u.cerrar_contexto(p)
                nav.close()
    except Exception as e:
        fallo("preparación", f"{type(e).__name__} {e}")
    finally:
        sucio = u.limpiar(creadas)
    mal = u.pn.mal + (1 if sucio else 0)
    print(f"RESULTADO: {u.pn.bien} bien, {mal} mal, {u.pn.saltos} saltos", flush=True)
    return 1 if mal else 0


if __name__ == "__main__":
    sys.exit(main())
