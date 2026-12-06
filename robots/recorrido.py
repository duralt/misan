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

    # 1. Ana entra con sesión y ve Inicio (se prueban las formas de guardar la sesión hasta dar con la buena)
    pa = None

    def p1():
        nonlocal pa
        for v in range(len(u.VARIANTES)):
            pa = u.abrir_contexto(nav, ana, variante=v)
            abrir_app(ana)
            try:
                esperar(pa, r"Hola, Ana", espera=12)
                u.VARIANTE_OK[0] = v
                print(f"      la sesión se inyecta con la forma {v} {u.VARIANTES[v]}", flush=True)
                return
            except AssertionError:
                print(f"      forma {v}: no entró. localStorage: " + u.claves_guardadas(pa), flush=True)
        for linea in ana.red[-30:]:
            print("      red: " + u.limpio(linea).replace("[número]", "#"), flush=True)
        try:
            trozos = pa.evaluate("""async () => {
              const n = performance.getEntriesByType('resource').map(r => r.name).find(x => /main\\.[0-9a-f]+\\.dart\\.js/.test(x));
              const t = await (await fetch(n)).text();
              const sal = [];
              const i0 = t.indexOf('$.aiX().getItem(p.b)!=null');
              for (let o = -900; o < 1500; o += 300) sal.push('IK+' + o + ': ' + t.slice(i0 + o, i0 + o + 300).replace(/\\s+/g, ' '));
              let j = -1, k = 0;
              while ((j = t.indexOf('recoverSession', j + 1)) >= 0 && k < 4) { sal.push('rec @' + j + ': ' + t.slice(Math.max(0, j - 200), j + 300).replace(/\\s+/g, ' ')); k++; }
              return sal;
            }""")
            for tr in trozos:
                print("      js: " + tr[:420], flush=True)
        except Exception as e:
            print("      js: no se pudo leer " + u.limpio(e), flush=True)
        print("      consola: " + u.limpio(" ; ".join(ana.consola[-12:])), flush=True)
        print("      pantalla: " + u.volcado(pa, 500), flush=True)
        raise AssertionError("ninguna forma de guardar la sesión sirvió")
    paso(ana, "1. ve Inicio («Hola, Ana»)", p1)

    # 2. Ana crea un san de cuota igual (RD$1,000, 3 personas)
    def p2a():
        tocar(pa, r"^Nuevo san$")
        tocar(pa, r"Crear un san")
        esperar(pa, r"Nuevo san")
    paso(ana, "2a. abre «Nuevo san» con el «+»", p2a)

    def p2b():
        escribir(pa, r"Nombre del san", nombre_san)
        escribir(pa, r"Cuota en RD", "1000")
        for _ in range(7):
            tocar(pa, r"^Menos$")
            pa.wait_for_timeout(150)
        esperar(pa, r"3 participantes|Cada turno recibe")
    paso(ana, "2b. llena nombre, cuota 1000 y 3 personas", p2b)

    def p2c():
        tocar(pa, r"^Seguir$")
        esperar(pa, r"Cuándo se paga")
        u.foto(ana, "paso2-cuando")
        tocar(pa, r"^Seguir$")
        esperar(pa, r"Orden y entrada")
        u.foto(ana, "paso3-orden")
        tocar(pa, r"^Crear san$")
        esperar(pa, r"Armar el san|Invita a tu gente|" + re.escape(nombre_san), espera=25)
    paso(ana, "2c. crea el san y llega a Armar", p2c)

    san = san_de(ana)
    if not san:
        fallo("Ana: el san no quedó en la base", "no se encontró con la llave de servicio")
        raise Corte("sin san")
    est["san"] = san["id"]
    clave_db = (san.get("clave") or "").replace("-", "").upper()

    # Abrir «Invitar» y leer el enlace de la pantalla
    def p2d():
        # En Armar: «Listo»; en la pantalla del san: «Invitar».
        for intento in range(4):
            if hay(pa, r"misan\.do/u/"):
                return
            for patron in (r"^Invitar$", r"^Invitar a ", r"^Listo$"):
                try:
                    tocar(pa, patron, espera=4)
                    pa.wait_for_timeout(1800)
                    break
                except AssertionError:
                    continue
        esperar(pa, r"misan\.do/u/", espera=10)
    try:
        paso(ana, "2d. abre «Invitar» y ve el enlace", p2d)
        linea = next(t for t in u.leidos(pa) if "misan.do/u/" in t)
        m = re.search(r"misan\.do/u/([A-Za-z0-9\-]+)", linea)
        en_pantalla = m.group(1).replace("-", "").upper() if m else ""
        chk("Ana: el enlace de la pantalla es el de su san", en_pantalla == clave_db, f"pantalla={en_pantalla[:3]}… base={clave_db[:3]}…")
        est["clave"] = en_pantalla or clave_db
    except Corte:
        salto("Ana: leer el enlace en pantalla", "no se llegó a «Invitar»; se lee la clave con la llave de servicio (HALLAZGO si debía poderse)")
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
