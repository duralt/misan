"""Pruebas de la página del back office. Uso: python3 admin/pruebas/probar.py [--capturas CARPETA]
Playwright (chromium) + API simulada. Sin dependencias fuera de playwright."""
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from playwright.sync_api import sync_playwright, expect  # noqa: E402

import api_simulada as sim  # noqa: E402
from servidor import levantar  # noqa: E402

CODIGO = "123456"
PWN = '<script>window.__pwn=1</script><img src=x onerror="window.__pwn=2"> y <b>negrita</b>'


class Ctx:
    def __init__(self, navegador, base, api, ancho=390, alto=844):
        self.api = api
        self.contexto = navegador.new_context(viewport={"width": ancho, "height": alto}, locale="es-DO", timezone_id="America/Santo_Domingo")
        self.page = self.contexto.new_page()
        self.consola = []
        self.errores = []
        self.page.on("console", lambda m: self.consola.append((m.type, m.text)))
        self.page.on("pageerror", lambda e: self.errores.append(str(e)))
        self.page.add_init_script("document.addEventListener('securitypolicyviolation',e=>console.error('CSP-VIOLACION '+e.violatedDirective+' '+e.blockedURI));")
        api.conectar(self.page)
        self.base = base

    def ir(self):
        self.page.goto(self.base + "/index.html")
        return self.page

    def pide_codigo(self):
        p = self.page
        p.fill("#in-correo", sim.CORREO)
        p.click("#f-correo button[type=submit]")
        expect(p.locator("#v-codigo")).to_be_visible()

    def entrar(self):
        """Correo, código del correo y segundo paso (ya enrolado). Termina con la app a la vista."""
        p = self.ir()
        self.pide_codigo()
        p.fill("#in-codigo", CODIGO)
        p.click("#f-codigo button[type=submit]")
        expect(p.locator("#v-mfa-codigo")).to_be_visible()
        p.fill("#in-mfa-codigo", CODIGO)
        p.click("#f-mfa-codigo button[type=submit]")
        expect(p.locator("#v-app")).to_be_visible()
        return p

    def seccion(self, titulo):
        b = self.page.locator("#menu button", has_text=titulo).first
        if not b.is_visible():
            self.page.locator("#menu .menu-mas").click()
        b.click()

    def limpio(self):
        malos = [c for c in self.consola if (c[0] == "error" and "Failed to load resource: the server responded with a status of 4" not in c[1])
                 or "Content Security Policy" in c[1] or "CSP-VIOLACION" in c[1]]  # los 4xx son errores simulados a propósito
        assert not malos, f"consola con errores/violaciones de CSP: {malos}"
        assert not self.errores, f"errores de página: {self.errores}"

    def cerrar(self):
        self.contexto.close()


TESTS = []


def prueba(f):
    TESTS.append(f)
    return f


@prueba
def entrada_con_codigo_y_error_de_codigo(nav, base):
    c = Ctx(nav, base, sim.Api())
    p = c.ir()
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#entorno")).to_have_text("QA")
    c.pide_codigo()
    expect(p.locator("#codigo-correo")).to_have_text(sim.CORREO)
    p.fill("#in-codigo", "000000")
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#codigo-error")).to_contain_text("no es correcto")
    p.fill("#in-codigo", CODIGO)
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def segundo_paso_enrolado_primera_vez(nav, base):
    api = sim.Api(factores="ninguno")
    c = Ctx(nav, base, api)
    p = c.ir()
    c.pide_codigo()
    p.fill("#in-codigo", CODIGO)
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-alta")).to_be_visible()
    assert p.get_attribute("#qr", "src").startswith("data:image/svg+xml"), "el QR debe ser imagen data:"
    expect(p.locator("#clave")).to_contain_text("JBSW")
    p.fill("#in-mfa-alta", "999999")
    p.click("#f-mfa-alta button[type=submit]")
    expect(p.locator("#mfa-alta-error")).to_be_visible()
    p.fill("#in-mfa-alta", CODIGO)
    p.click("#f-mfa-alta button[type=submit]")
    expect(p.locator("#v-app")).to_be_visible()
    assert ("POST", "/factors") in api.auth, "debió enrolar un factor"
    c.limpio(); c.cerrar()


@prueba
def entrada_con_segundo_paso_ya_enrolado(nav, base):
    api = sim.Api()
    c = Ctx(nav, base, api)
    p = c.entrar()
    assert ("POST", "/factors") not in api.auth, "no debe enrolar otro factor"
    expect(p.locator("#quien")).to_contain_text("Dueño")
    expect(p.locator("#menu button[data-sec]")).to_have_count(8)
    c.limpio(); c.cerrar()


@prueba
def cuenta_sin_acceso(nav, base):
    api = sim.Api(es=False)
    c = Ctx(nav, base, api)
    p = c.ir()
    c.pide_codigo()
    p.fill("#in-codigo", CODIGO)
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#correo-aviso")).to_have_text("Esta cuenta no tiene acceso.")
    assert api.cerro, "debe cerrar la sesión"
    assert not api.llamadas_a("admin_resumen"), "no debe pedir datos"
    c.limpio(); c.cerrar()


@prueba
def resumen(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    pan = p.locator("#panel")
    expect(pan).to_contain_text("Resumen")
    expect(pan).to_contain_text("128")
    expect(pan).to_contain_text("Sanes por estado")
    expect(pan).to_contain_text("a1b2c3d")
    expect(pan.locator(".salud")).to_contain_text("Servidor bien")
    c.limpio(); c.cerrar()


@prueba
def personas_y_sanes_con_fichas(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Personas y sanes")
    expect(p.locator("#panel")).to_contain_text("Carmen Peña Ejemplo")
    expect(p.locator("#panel")).to_contain_text("c•••@ejemplo.test")
    p.fill("input[type=search]", "carmen"); p.click(".buscar button")
    expect(p.locator("#panel")).to_contain_text("Mostrando 2 de 2")
    assert api.llamadas_a("admin_personas")[-1]["p_buscar"] == "carmen"
    p.locator(".fila", has_text="Carmen").click()
    expect(p.locator("#panel")).to_contain_text("carmen.pena@ejemplo.test")
    expect(p.locator("#panel")).to_contain_text("Ver esta ficha queda anotado")
    p.locator(".fila", has_text="San de los vecinos").click()
    expect(p.locator("#panel")).to_contain_text("Fechas de entrega")
    expect(p.locator("#panel")).to_contain_text("2 por revisar")
    p.get_by_role("button", name="Volver a Carmen").click()
    expect(p.locator("#panel")).to_contain_text("En MiSan desde")
    p.get_by_role("button", name="Volver a la lista").click()
    p.get_by_role("tab", name="Sanes").click()
    expect(p.locator("#panel")).to_contain_text("San del colmado")
    expect(p.locator("#panel .fila", has_text="San de los vecinos")).to_contain_text("En marcha · Plus")
    c.limpio(); c.cerrar()


@prueba
def todas_las_peticiones_mandan_la_cabecera_del_panel(nav, base):
    api = sim.Api(factores="ninguno"); c = Ctx(nav, base, api); p = c.ir()
    c.pide_codigo()
    p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-alta")).to_be_visible()
    p.fill("#in-mfa-alta", CODIGO); p.click("#f-mfa-alta button[type=submit]")
    expect(p.locator("#v-app")).to_be_visible()
    c.seccion("Personas y sanes"); p.get_by_role("tab", name="Sanes").click()
    expect(p.locator("#panel")).to_contain_text("San del colmado")
    p.click("#salir")
    expect(p.locator("#v-correo")).to_be_visible()
    rutas = {r for r, _ in api.cabeceras}
    for r in ("/auth/v1/otp", "/auth/v1/verify", "/auth/v1/factors", "/auth/v1/logout", "/rest/v1/rpc/admin_yo", "/rest/v1/rpc/admin_sanes"):
        assert r in rutas, (r, rutas)
    sin = [(r, v) for r, v in api.cabeceras if v != "panel"]
    assert not sin, sin
    c.limpio(); c.cerrar()


@prueba
def sanes_cada_cuota_con_su_moneda(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Personas y sanes")
    p.get_by_role("tab", name="Sanes").click()
    for nombre, texto in (("San de los vecinos", "RD$1,500"), ("San del colmado", "RD$500"),  # DOP y sin moneda
                          ("San de los primos", "US$2,000"), ("San de la oficina", "US$100")):
        expect(p.locator("#panel .fila", has_text=nombre)).to_contain_text(texto)
    p.locator("#panel .fila", has_text="San de los primos").click()
    expect(p.locator("#panel")).to_contain_text("US$2,000")
    expect(p.locator("#panel")).not_to_contain_text("RD$")
    p.get_by_role("button", name="Volver a la lista").click()
    p.locator("#panel .fila", has_text="San de los vecinos").click()
    expect(p.locator("#panel")).to_contain_text("RD$1,500")
    expect(p.locator("#panel")).not_to_contain_text("US$")
    c.limpio(); c.cerrar()


@prueba
def sanes_ordenar_por_cuota_no_mezcla_monedas(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1280, 900); p = c.entrar()
    c.seccion("Personas y sanes")
    p.get_by_role("tab", name="Sanes").click()
    titulos = p.locator("#panel .t-sanes .lista .fila-titulo")
    boton = p.get_by_role("button", name="Ordenar por cuota")
    boton.click()
    expect(titulos).to_have_text(["San del colmado", "San de los vecinos", "San de la oficina", "San de los primos"])
    boton.click()
    expect(titulos).to_have_text(["San de los vecinos", "San del colmado", "San de los primos", "San de la oficina"])
    c.limpio(); c.cerrar()


@prueba
def plus_con_confirmacion(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Personas y sanes")
    p.get_by_role("tab", name="Sanes").click()
    p.locator(".fila", has_text="San de los vecinos").click()
    expect(p.get_by_role("button", name="Quitar Plus")).to_be_hidden()  # el último recurso va cerrado
    p.locator("summary", has_text="último recurso").click()
    p.get_by_role("button", name="Quitar Plus").click()
    expect(p.locator(".confirma")).to_be_visible()
    p.click(".confirma-no")
    assert not api.llamadas_a("admin_san_plus"), "cancelar no debe cambiar nada"
    p.get_by_role("button", name="Quitar Plus").click()
    p.click(".confirma-si")
    expect(p.locator("#aviso")).to_contain_text("Plus quitado")
    assert api.llamadas_a("admin_san_plus") == [{"p_id": "s1", "p_activo": False}]
    p.locator("summary", has_text="último recurso").click()
    p.fill("#plus-hasta", "2027-06-30")
    p.get_by_role("button", name="Cambiar fecha de Plus").click()
    p.click(".confirma-si")
    expect(p.locator("#aviso")).to_contain_text("Plus activo")
    assert api.llamadas_a("admin_san_plus")[-1] == {"p_id": "s1", "p_activo": True, "p_hasta": "2027-06-30"}
    c.limpio(); c.cerrar()


@prueba
def avisos(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Avisos")
    expect(p.locator("#panel")).to_contain_text("Dispositivo no registrado")
    expect(p.locator("#panel .etiqueta", has_text="Con fallos")).to_be_visible()
    expect(p.locator("#panel")).to_contain_text("WhatsApp")
    c.limpio(); c.cerrar()


@prueba
def reportes_cambiar_estado_y_nota(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Reportes")
    expect(p.locator("#panel")).to_contain_text("No me deja subir el comprobante")
    expect(p.locator("#panel .reporte", has_text="Falta mi número")).to_have_count(0)  # de prueba: oculto por omisión
    p.locator(".interruptor").click()
    p.locator("#panel .reporte", has_text="Falta mi número").click()
    expect(p.locator("#panel textarea")).to_have_value("Revisar con la organizadora.")
    p.locator("#panel .reporte", has_text="No me deja subir").click()
    p.locator("#panel select[aria-label='Nuevo estado']").select_option("resuelto")
    expect(p.locator("#aviso")).to_contain_text("Marcado como resuelto")
    assert api.llamadas_a("admin_reporte_marcar") == [{"p_id": 41, "p_estado": "resuelto", "p_nota": None}]
    p.locator("#aviso").get_by_role("button", name="Deshacer").click()
    expect(p.locator("#aviso")).to_contain_text("Volvió a como estaba")
    assert api.llamadas_a("admin_reporte_marcar")[-1] == {"p_id": 41, "p_estado": "abierto", "p_nota": None}
    p.locator("#panel .reporte", has_text="No me deja subir").click()
    p.locator("#panel textarea").fill("Se arregló en la 1.8.3")
    p.get_by_role("button", name="Guardar nota").click()
    expect(p.locator("#aviso")).to_contain_text("Nota guardada")
    assert api.llamadas_a("admin_reporte_marcar")[-1] == {"p_id": 41, "p_estado": "abierto", "p_nota": "Se arregló en la 1.8.3"}
    p.locator("#panel .reporte", has_text="No me deja subir").click()
    p.locator("#panel textarea").fill("")
    p.get_by_role("button", name="Guardar nota").click()
    expect(p.locator("#aviso")).to_contain_text("Nota borrada")
    assert api.llamadas_a("admin_reporte_marcar")[-1]["p_nota"] == "", "borrar la nota manda texto vacío, no nulo"
    c.limpio(); c.cerrar()


@prueba
def bitacora_y_versiones(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Bitácora y versiones")
    expect(p.locator("#panel")).to_contain_text("Activó Plus hasta el 1 mar 2027 en «San de los vecinos»")
    expect(p.locator("#panel")).to_contain_text("Pausó los envíos de WhatsApp")
    expect(p.locator("#panel")).to_contain_text("Vio la ficha de Carmen Peña Ejemplo")
    expect(p.locator("summary", has_text="Ver detalle")).to_have_count(1)  # solo lo desconocido
    p.locator("summary", has_text="Ver detalle").click()
    expect(p.locator("#panel pre")).to_contain_text('"a": 1')
    p.get_by_role("tab", name="Versiones").click()
    expect(p.locator("#panel")).to_contain_text("Back office")
    expect(p.locator("#panel")).to_contain_text("Cambio del 14 dic")
    expect(p.locator("#panel")).to_contain_text("código 5566778")
    assert p.evaluate("location.hash") == "#bitacora/versiones"
    c.limpio(); c.cerrar()


@prueba
def accesos_alta_a_medida_y_quitar(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("¿Quién entra?")
    expect(p.locator("#panel")).to_contain_text("Ana Soporte Ejemplo")
    expect(p.locator("#panel")).to_contain_text("Dueño Ejemplo · Tú")
    expect(p.get_by_role("button", name="Quitar acceso")).to_have_count(1)  # sin botón en la fila propia
    expect(p.locator("#panel")).to_contain_text("Control en todo")
    expect(p.locator("#panel")).to_contain_text("Control: Reportes · Solo ver: Resumen, Personas")
    p.fill("#panel input[type=email]", "nueva@ejemplo.test")
    p.locator("#panel select[aria-label=Rol]").select_option("dueno")
    expect(p.locator("#panel .alerta-campo")).to_contain_text("Un dueño puede dar y quitar accesos")
    p.locator("#panel select[aria-label=Rol]").select_option("a_medida")
    p.locator("#nivel-reportes").select_option("2")
    p.locator("#nivel-resumen").select_option("1")
    p.get_by_role("button", name="Dar acceso", exact=True).click()
    p.click(".confirma-si")
    expect(p.locator("#aviso")).to_contain_text("Acceso dado")
    llam = api.llamadas_a("admin_acceso_poner")[0]
    assert llam["p_rol"] == "a_medida" and llam["p_permisos"] == {"resumen": 1, "personas": 0, "avisos": 0, "reportes": 2, "bitacora": 0, "accesos": 0}, llam
    p.get_by_role("button", name="Quitar acceso").click()
    p.click(".confirma-no")
    assert not api.llamadas_a("admin_acceso_quitar")
    p.get_by_role("button", name="Quitar acceso").click()
    p.click(".confirma-si")
    expect(p.locator("#aviso")).to_contain_text("Acceso quitado")
    assert api.llamadas_a("admin_acceso_quitar") == [{"p_persona": "22222222-2222-4222-8222-222222222222"}]
    c.limpio(); c.cerrar()


@prueba
def errores_del_contrato_con_mensaje_claro(nav, base):
    api = sim.Api(errores={"admin_avisos": "sin_acceso", "admin_versiones": "no_encontrado"})
    c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Avisos")
    expect(p.locator("#panel .error")).to_contain_text("No tienes permiso")
    c.seccion("Bitácora y versiones"); p.get_by_role("tab", name="Versiones").click()
    expect(p.locator("#panel .error")).to_contain_text("ya no existe")
    api.errores = {"admin_acceso_quitar": "ultimo_dueno", "admin_acceso_poner": "rol_invalido"}
    c.seccion("¿Quién entra?")
    p.get_by_role("button", name="Quitar acceso").first.click(); p.click(".confirma-si")
    expect(p.locator("#aviso")).to_contain_text("al menos un dueño")
    p.fill("#panel input[type=email]", "x@ejemplo.test")
    p.get_by_role("button", name="Dar acceso", exact=True).click(); p.click(".confirma-si")
    expect(p.locator("#panel .error")).to_contain_text("rol no es válido")
    c.limpio(); c.cerrar()


@prueba
def falta_segundo_paso_devuelve_al_codigo(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    api.errores = {"admin_avisos": "falta_segundo_paso"}
    c.seccion("Avisos")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def nivel_uno_sin_botones_de_cambio(nav, base):
    api = sim.Api(rol="vista"); c = Ctx(nav, base, api); p = c.entrar()
    nombres = [t.strip() for t in p.locator("#menu button[data-sec]").all_text_contents()]
    assert "¿Quién entra?" not in nombres and len(nombres) == 7, nombres
    c.seccion("Personas y sanes"); p.get_by_role("tab", name="Sanes").click()
    p.locator(".fila", has_text="San de los vecinos").click()
    expect(p.locator("#panel")).to_contain_text("Fechas de entrega")
    for t in ("Quitar Plus", "Activar Plus", "Cambiar fecha de Plus"):
        expect(p.get_by_role("button", name=t)).to_have_count(0)
    c.seccion("Reportes")
    expect(p.locator("#panel")).to_contain_text("No me deja subir")
    p.locator(".interruptor").click()
    p.locator("#panel .reporte", has_text="Falta mi número").click()
    expect(p.locator("#panel .reporte-ficha")).to_contain_text("Revisar con la organizadora.")
    expect(p.get_by_role("button", name="Guardar")).to_have_count(0)
    expect(p.locator("#panel textarea, #panel form, #panel select[aria-label='Nuevo estado']")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def soporte_no_ve_avisos_ni_bitacora(nav, base):
    api = sim.Api(rol="soporte"); c = Ctx(nav, base, api); p = c.entrar()
    nombres = [t.strip() for t in p.locator("#menu button[data-sec]").all_text_contents()]
    assert nombres == ["Resumen", "Personas y sanes", "Reportes", "Errores de la app", "Visitas"], nombres
    c.limpio(); c.cerrar()


@prueba
def texto_con_script_en_reporte_no_se_ejecuta(nav, base):
    datos = sim.datos_base()["admin_reportes"]
    datos["filas"][0]["texto"] = PWN
    datos["filas"][0]["nota_interna"] = PWN
    datos["filas"][0]["persona"]["nombre"] = PWN
    api = sim.Api(datos={"admin_reportes": datos}); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Reportes")
    expect(p.locator(".reporte-texto").first).to_contain_text("<script>window.__pwn=1</script>")
    p.locator("#panel .reporte").first.click()
    assert p.evaluate("window.__pwn") is None, "se ejecutó código del reporte"
    expect(p.locator(".reporte-ficha .reporte-texto")).to_contain_text("<script>window.__pwn=1</script>")
    assert p.locator(".reporte img, .reporte script, .reporte b, .reporte-ficha img, .reporte-ficha script, .reporte-ficha b").count() == 0, "se creó HTML a partir de un dato"
    c.limpio(); c.cerrar()


@prueba
def cierre_por_inactividad_a_los_30_minutos(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api)
    c.page.clock.install()
    p = c.entrar()
    p.clock.run_for(29 * 60 * 1000)
    expect(p.locator("#v-app")).to_be_visible()
    p.clock.run_for(2 * 60 * 1000)
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#correo-aviso")).to_contain_text("30 minutos")
    assert api.cerro
    c.limpio(); c.cerrar()


@prueba
def etiqueta_real_oculta_antes_de_entrar_y_visible_dentro(nav, base_real):
    c = Ctx(nav, base_real, sim.Api()); p = c.ir()
    expect(p.locator("#v-correo")).to_be_visible()

    def sin_rastro(donde):
        e = p.locator("#entorno")
        expect(e).to_be_hidden()
        d = p.evaluate("""() => { const e = document.getElementById('entorno');
            return { texto: e.textContent, html: e.outerHTML, titulo: document.title, cuerpo: document.body.innerText,
                     attrs: Array.from(document.querySelectorAll('[title],[aria-label]')).map(x => (x.title || '') + (x.getAttribute('aria-label') || '')).join('|') }; }""")
        assert d["texto"].strip() == "", (donde, d["texto"])
        assert "real" not in d["html"].lower(), (donde, d["html"])
        assert "real" not in (d["titulo"] + d["attrs"]).lower(), (donde, d)
        assert "REAL" not in d["cuerpo"], (donde, "texto visible")

    sin_rastro("pantalla de acceso")
    c.pide_codigo()
    sin_rastro("paso del código")
    p.fill("#in-codigo", CODIGO)
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    sin_rastro("segundo paso")
    p.fill("#in-mfa-codigo", CODIGO)
    p.click("#f-mfa-codigo button[type=submit]")
    expect(p.locator("#v-app")).to_be_visible()
    expect(p.locator("#entorno")).to_be_visible()
    expect(p.locator("#entorno")).to_have_text("REAL")
    p.click("#salir")
    expect(p.locator("#v-correo")).to_be_visible()
    sin_rastro("tras salir")
    c.limpio(); c.cerrar()


@prueba
def etiqueta_qa_visible_antes_y_despues_de_entrar(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.ir()
    expect(p.locator("#entorno")).to_have_text("QA")
    c.pide_codigo()
    expect(p.locator("#entorno")).to_have_text("QA")
    p.fill("#in-codigo", CODIGO)
    p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    expect(p.locator("#entorno")).to_have_text("QA")
    p.fill("#in-mfa-codigo", CODIGO)
    p.click("#f-mfa-codigo button[type=submit]")
    expect(p.locator("#v-app")).to_be_visible()
    expect(p.locator("#entorno")).to_have_text("QA")
    p.click("#salir")
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#entorno")).to_have_text("QA")
    c.limpio(); c.cerrar()


@prueba
def sin_politica_violada_en_todo_el_recorrido(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    for t in ("Resumen", "Personas y sanes", "Avisos", "Reportes", "Bitácora y versiones", "¿Quién entra?"):
        c.seccion(t); p.wait_for_timeout(150)
    c.limpio()
    assert not any("Content Security Policy" in m for _, m in c.consola)
    c.cerrar()


@prueba
def sesion_en_sessionstorage_y_no_en_localstorage(nav, base):
    c = Ctx(nav, base, sim.Api())
    c.ir()
    c.page.evaluate("localStorage.setItem('sb-viejo-auth-token','resto')")
    p = c.entrar()
    assert p.evaluate("Object.keys(sessionStorage).filter(k=>k.startsWith('sb-')).length") >= 1, "la sesión debe estar en sessionStorage"
    assert p.evaluate("Object.keys(localStorage).filter(k=>k.startsWith('sb-')).length") == 0, "no debe quedar nada sb- en localStorage"
    assert p.evaluate("sessionStorage.getItem('misan_admin_actividad')") is not None
    p.reload()
    expect(p.locator("#v-app")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def marca_de_actividad_vencida_cierra_la_sesion(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    # que termine de cargar lo que pide al entrar (resumen y contador de reportes) antes de contar
    expect(p.locator("#panel .vistazo")).to_be_visible()
    expect(p.locator("#menu button[data-sec=reportes]")).to_have_attribute("data-cuenta", "2")
    antes = len(api.llamadas)
    p.evaluate("sessionStorage.setItem('misan_admin_actividad', String(Date.now() - 31*60*1000))")
    p.reload()
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#correo-aviso")).to_contain_text("30 minutos")
    assert not [f for f, _ in api.llamadas[antes:]], "no debe pedir nada al servidor ni mostrar el panel"
    assert p.evaluate("Object.keys(sessionStorage).filter(k=>k.startsWith('sb-')||k=='misan_admin_actividad').length") == 0
    c.limpio(); c.cerrar()


@prueba
def marca_faltante_o_vencida_al_volver_a_la_pestana(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    p.evaluate("sessionStorage.setItem('misan_admin_actividad', String(Date.now() - 31*60*1000))")
    p.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
    expect(p.locator("#v-correo")).to_be_visible()
    expect(p.locator("#correo-aviso")).to_contain_text("30 minutos")
    c.limpio(); c.cerrar()


@prueba
def cerrar_sesion_con_servidor_caido_borra_los_tokens(nav, base):
    api = sim.Api(logout_cae=True); c = Ctx(nav, base, api); p = c.entrar()
    p.click("#salir")
    expect(p.locator("#v-correo")).to_be_visible()
    assert p.evaluate("Object.keys(sessionStorage).filter(k=>k.startsWith('sb-')||k=='misan_admin_actividad').length") == 0
    assert p.evaluate("Object.keys(localStorage).filter(k=>k.startsWith('sb-')).length") == 0
    c.cerrar()


@prueba
def cuenta_sin_acceso_con_servidor_caido_borra_los_tokens(nav, base):
    api = sim.Api(es=False, logout_cae=True); c = Ctx(nav, base, api); p = c.ir()
    c.pide_codigo(); p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
    expect(p.locator("#correo-aviso")).to_have_text("Esta cuenta no tiene acceso.")
    assert p.evaluate("Object.keys(sessionStorage).filter(k=>k.startsWith('sb-')).length") == 0
    c.cerrar()


@prueba
def no_dueno_con_accesos_en_uno_no_ve_controles(nav, base):
    perm = dict(resumen=1, personas=1, avisos=1, reportes=1, bitacora=1, accesos=1)
    api = sim.Api(rol="a_medida", permisos=perm); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("¿Quién entra?")
    expect(p.locator("#panel")).to_contain_text("Ana Soporte Ejemplo")
    expect(p.get_by_role("button", name="Quitar acceso")).to_have_count(0)
    expect(p.get_by_role("button", name="Dar acceso")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def no_dueno_con_accesos_en_dos_tampoco_ve_controles(nav, base):
    perm = dict(resumen=1, personas=1, avisos=1, reportes=1, bitacora=1, accesos=2)
    api = sim.Api(rol="administrador", permisos=perm); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("¿Quién entra?")
    expect(p.get_by_role("button", name="Quitar acceso")).to_have_count(0)
    expect(p.get_by_role("button", name="Dar acceso")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def editor_a_medida_no_ofrece_control_en_accesos(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("¿Quién entra?")
    p.locator("#panel select[aria-label=Rol]").select_option("a_medida")
    assert p.locator("#nivel-accesos option").all_text_contents() == ["Sin acceso", "Solo vista"]
    assert p.locator("#nivel-reportes option").count() == 3
    c.limpio(); c.cerrar()


def abrir_ajustes(p):
    d = p.locator("details.ajustes")
    if d.get_attribute("open") is None:
        d.locator("summary").click()


def metricas(p, sel):
    return p.evaluate("s => [...document.querySelectorAll(s + ' .metrica')].map(m => [m.querySelector('.metrica-cifra').textContent, m.querySelector('.metrica-rotulo').textContent])", sel)


def wa_datos(**cambios):
    d = sim.datos_base()["admin_avisos"]
    wa = d["ajustes"]["whatsapp"]
    for k, v in cambios.items():
        wa[k] = v
    return {"admin_avisos": d}


@prueba
def whatsapp_etiquetas_de_estado(nav, base):
    for cambios, texto, con_etiqueta in (({"numero_publico": None}, "Falta el número de MiSan", True), ({"pausado": True}, "En pausa", True), ({}, "Encendido", False)):
        c = Ctx(nav, base, sim.Api(datos=wa_datos(**cambios))); p = c.entrar()
        c.seccion("Avisos")
        estado = p.locator(".canal-whatsapp .canal-estado")
        expect(estado).to_contain_text(texto)
        expect(estado.locator(".etiqueta")).to_have_count(1 if con_etiqueta else 0)  # color solo cuando hay algo que hacer
        if texto == "Encendido":
            assert metricas(p, ".canal-whatsapp") == [["41", "enviados"], ["3", "en cola"], ["2", "omitidos"], ["1", "fallido"]], metricas(p, ".canal-whatsapp")
            expect(p.locator(".canal-whatsapp")).to_contain_text("Últimas 24 horas · 12 personas conectadas")
            expect(p.locator(".canal-whatsapp")).to_contain_text("Omitidos: 1 esperó más de 18 horas en cola · 1 pasó del tope por persona")
        c.limpio(); c.cerrar()
    c = Ctx(nav, base, sim.Api(datos=wa_datos(vinculados=1))); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator(".canal-whatsapp")).to_contain_text("Últimas 24 horas · 1 persona conectada")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_plantillas_con_cada_estado(nav, base):
    def fila(p, nombre):
        return p.locator("#panel .plantillas .fila").filter(has=p.get_by_text(nombre, exact=True))
    pl = [{"nombre": "recordatorio_pago", "estado": "approved"}, {"nombre": "te_toca_cobrar", "estado": "pending"},
          {"nombre": "pago_confirmado", "estado": "paused"}, {"nombre": "pago_avisado", "estado": "disabled"},
          {"nombre": "pago_avisado_org", "estado": "approved"}]
    c = Ctx(nav, base, sim.Api(datos=wa_datos(plantillas=pl))); p = c.entrar(); c.seccion("Avisos")
    for nombre, estado, color in (("Recordatorio de pago", "Aprobada", False), ("Te toca cobrar", "En revisión", False), ("Pago confirmado", "Pausada por Meta", True),
                                  ("Pago avisado", "Desactivada", True), ("Pago avisado (a quien organiza)", "Aprobada", False)):
        expect(fila(p, nombre)).to_contain_text(estado)
        expect(fila(p, nombre).locator(".etiqueta")).to_have_count(1 if color else 0)
    expect(fila(p, "Pago confirmado")).to_contain_text("Meta la pausó")
    c.limpio(); c.cerrar()
    pl = [{"nombre": "recordatorio_pago", "estado": "rejected"}, {"nombre": "te_toca_cobrar", "estado": None},
          {"nombre": "pago_confirmado", "estado": "in_appeal"}, {"nombre": "pago_avisado", "estado": "approved"}]
    c = Ctx(nav, base, sim.Api(datos=wa_datos(plantillas=pl))); p = c.entrar(); c.seccion("Avisos")
    expect(fila(p, "Recordatorio de pago").locator(".etiqueta", has_text="Rechazada")).to_be_visible()
    expect(fila(p, "Recordatorio de pago")).to_contain_text("corrígela allí")
    expect(fila(p, "Te toca cobrar").locator(".etiqueta", has_text="Sin registrar en Meta")).to_be_visible()
    expect(fila(p, "Pago confirmado")).to_contain_text("in_appeal")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_nivel_uno_sin_controles(nav, base):
    perm = dict(resumen=1, personas=1, avisos=1, reportes=1, bitacora=1, accesos=0)
    c = Ctx(nav, base, sim.Api(rol="vista", permisos=perm)); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator("#panel")).to_contain_text("Encendido")
    expect(p.locator("#panel")).to_contain_text("300")
    expect(p.locator("#panel input")).to_have_count(0)
    expect(p.get_by_role("button", name="Guardar")).to_have_count(0)
    expect(p.get_by_role("button", name="Pausar los envíos")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def whatsapp_pausar_con_confirmacion_y_reanudar(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    p.get_by_role("button", name="Pausar los envíos").click()
    expect(p.locator("#panel .confirma")).to_contain_text("Lo que lleve más de 18 horas en cola ya no se envía.")
    p.get_by_role("button", name="Seguir enviando", exact=True).click()
    assert not api.llamadas_a("admin_avisos_guardar"), "«Seguir enviando» no debe llamar nada"
    p.get_by_role("button", name="Pausar los envíos").click()
    p.get_by_role("button", name="Sí, pausar WhatsApp").click()
    expect(p.locator("#panel .canal-estado .etiqueta", has_text="En pausa")).to_be_visible()
    expect(p.locator("#panel")).to_contain_text("WhatsApp en pausa: no sale nada hasta que lo reanudes.")
    expect(p.locator("#panel .aviso-pausa")).to_contain_text("por Dueño Ejemplo")
    expect(p.locator("#menu button[data-sec=avisos]")).to_have_attribute("data-alerta", "1")
    assert api.llamadas_a("admin_avisos_guardar") == [{"p_clave": "wa_pausado", "p_valor": "si"}]
    p.get_by_role("button", name="Reanudar los envíos").click()
    expect(p.locator("#panel .canal-whatsapp .canal-estado")).to_contain_text("Encendido")
    expect(p.locator("#menu button[data-sec=avisos]")).not_to_have_attribute("data-alerta", "1")
    assert api.llamadas_a("admin_avisos_guardar")[-1] == {"p_clave": "wa_pausado", "p_valor": "no"}
    c.limpio(); c.cerrar()


def _boton_limites(p):
    return p.get_by_role("button", name="Guardar cambios")


@prueba
def whatsapp_limites_un_solo_boton_deshabilitado_al_inicio(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    abrir_ajustes(p)
    expect(p.get_by_role("button", name="Guardar", exact=True)).to_have_count(0)
    expect(_boton_limites(p)).to_have_count(1)
    expect(_boton_limites(p)).to_be_disabled()
    expect(p.locator("#panel")).to_contain_text("Entre 1 y 2000.")
    expect(p.locator("#panel")).to_contain_text("Entre 1 y 100.")
    expect(p.locator("#panel")).to_contain_text("«San de los vecinos» tiene 10 personas: quien cobra recibe hasta 9 avisos en un día, así que el tope debe ser 9 o más.")
    expect(p.locator("#panel .alerta-campo", has_text="no alcanza")).to_contain_text("El tope (3) no alcanza para «San de los vecinos».")
    expect(p.get_by_label("Tope por persona al día")).to_have_attribute("max", "100")
    assert _boton_limites(p).bounding_box()["height"] >= 44
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_habilita_y_deshabilita_al_devolver_el_valor(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    abrir_ajustes(p)
    for etiqueta, nuevo, original in (("Tope de mensajes al día", "301", "300"), ("Tope por persona al día", "4", "3"),
                                      ("Número de WhatsApp de MiSan", "18095550999", "18095550123")):
        p.get_by_label(etiqueta).fill(nuevo)
        expect(_boton_limites(p)).to_be_enabled()
        p.get_by_label(etiqueta).fill(original)
        expect(_boton_limites(p)).to_be_disabled()
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_dos_cambios_una_sola_peticion(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    abrir_ajustes(p)
    antes = len(api.llamadas_a("admin_avisos"))
    p.get_by_label("Tope de mensajes al día").fill("500")
    p.get_by_label("Tope por persona al día").fill("9")
    _boton_limites(p).click()
    expect(p.locator("#panel .nota")).to_have_text("Límites guardados.")
    assert api.llamadas_a("admin_avisos_guardar_varios") == [{"p_cambios": {"wa_tope_diario": "500", "wa_tope_destino": "9"}}], api.llamadas_a("admin_avisos_guardar_varios")
    assert not api.llamadas_a("admin_avisos_guardar"), "Límites ya no usa admin_avisos_guardar"
    assert len(api.llamadas_a("admin_avisos")) == antes + 1, "debe recargar la sección"
    expect(p.get_by_label("Tope de mensajes al día")).to_have_value("500")
    expect(_boton_limites(p)).to_be_disabled()
    # quitar el número: se manda como texto vacío
    p.get_by_label("Número de WhatsApp de MiSan").fill("")
    _boton_limites(p).click()
    for _ in range(50):
        if len(api.llamadas_a("admin_avisos_guardar_varios")) > 1:
            break
        p.wait_for_timeout(100)
    assert api.llamadas_a("admin_avisos_guardar_varios")[-1] == {"p_cambios": {"wa_numero_publico": ""}}
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_fuera_de_rango_no_llama_y_marca_el_campo(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    casos = (("Tope de mensajes al día", "2001", "Escribe un número entre 1 y 2000."), ("Tope de mensajes al día", "0", "Escribe un número entre 1 y 2000."),
             ("Tope por persona al día", "101", "Escribe un número entre 1 y 100."),
             ("Número de WhatsApp de MiSan", "0123456789", "Solo números, con el código del país. Ejemplo: 18095550100."),
             ("Número de WhatsApp de MiSan", "1809555", "Solo números, con el código del país. Ejemplo: 18095550100."))
    original = {"Tope de mensajes al día": "300", "Tope por persona al día": "3", "Número de WhatsApp de MiSan": "18095550123"}
    for etiqueta, malo, mensaje in casos:
        campo = p.get_by_label(etiqueta)
        campo.fill(malo)
        _boton_limites(p).click()
        grupo = p.locator(".wa-campo", has=campo)
        expect(grupo.locator(".error")).to_have_text(mensaje)
        expect(campo).to_have_attribute("aria-invalid", "true")
        expect(campo).to_be_focused()
        assert "-error" in campo.get_attribute("aria-describedby")
        campo.fill(original[etiqueta])
    assert not api.llamadas_a("admin_avisos_guardar_varios"), "con datos malos no debe haber petición"
    # el foco va al primer campo con error
    p.get_by_label("Tope por persona al día").fill("500"); p.get_by_label("Número de WhatsApp de MiSan").fill("12")
    _boton_limites(p).click()
    expect(p.get_by_label("Tope por persona al día")).to_be_focused()
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_fecha_vacia_no_llama_y_pide_fecha(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    campo = p.get_by_label("Gratis para todos hasta")
    campo.fill("")
    p.get_by_role("button", name="Guardar periodo gratis").click()
    expect(p.locator(".wa-campo", has=campo).locator(".error")).to_have_text("Elige una fecha.")
    expect(campo).to_have_attribute("aria-invalid", "true")
    assert not api.llamadas_a("admin_avisos_guardar_varios"), "fecha vacía no debe hacer petición"
    c.limpio(); c.cerrar()


@prueba
def whatsapp_periodo_gratis_confirma_y_rechaza_fechas_pasadas(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    campo = p.get_by_label("Gratis para todos hasta")
    expect(p.locator("#gratis-letras")).to_contain_text("faltan")
    campo.fill("2020-01-01")
    p.get_by_role("button", name="Guardar periodo gratis").click()
    expect(p.locator("#gratis-error")).to_contain_text("fecha de hoy en adelante")
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    campo.fill("2027-03-15")
    p.get_by_role("button", name="Guardar periodo gratis").click()
    expect(p.locator(".confirma")).to_contain_text("1 san sin Plus deja de recibir avisos por WhatsApp")
    p.click(".confirma-no")
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    p.get_by_role("button", name="Guardar periodo gratis").click()
    p.click(".confirma-si")
    expect(p.locator("#panel .nota")).to_have_text("Periodo gratis guardado.")
    assert api.llamadas_a("admin_avisos_guardar_varios") == [{"p_cambios": {"wa_gratis_hasta": "2027-03-15"}}]
    c.limpio(); c.cerrar()


@prueba
def whatsapp_tope_por_persona_bajo_pide_confirmar(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    p.get_by_label("Tope por persona al día").fill("5")
    expect(p.locator(".alerta-campo", has_text="no alcanza")).to_contain_text("El tope (5) no alcanza")
    _boton_limites(p).click()
    expect(p.locator(".confirma")).to_contain_text("quien cobra recibe como máximo 5 de 9")
    p.click(".confirma-no")
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    _boton_limites(p).click(); p.click(".confirma-si")
    expect(p.locator("#panel .nota")).to_have_text("Límites guardados.")
    assert api.llamadas_a("admin_avisos_guardar_varios") == [{"p_cambios": {"wa_tope_destino": "5"}}]
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_foco_en_el_primer_campo_con_error(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    p.get_by_label("Tope por persona al día").fill("500")
    p.get_by_label("Tope de mensajes al día").fill("450")  # deja el foco en el primer campo, que es válido
    _boton_limites(p).click()
    expect(p.get_by_label("Tope por persona al día")).to_be_focused()
    p.get_by_label("Tope de mensajes al día").fill("9999"); p.get_by_label("Tope por persona al día").fill("500")
    _boton_limites(p).click()
    expect(p.get_by_label("Tope de mensajes al día")).to_be_focused()
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_fallo_del_servidor_conserva_lo_escrito(nav, base):
    api = sim.Api(errores={"admin_avisos_guardar_varios": "dato_invalido"}); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos"); abrir_ajustes(p)
    p.get_by_label("Tope por persona al día").fill("50")
    p.get_by_label("Tope de mensajes al día").fill("450")
    _boton_limites(p).click()
    expect(p.locator("#panel .error").first).to_be_visible()
    expect(p.locator("#panel")).to_contain_text("Ese valor no sirve.")
    expect(p.get_by_label("Tope por persona al día")).to_have_value("50")
    expect(p.get_by_label("Tope de mensajes al día")).to_have_value("450")
    expect(_boton_limites(p)).to_be_enabled()
    expect(_boton_limites(p)).to_have_text("Guardar cambios")
    assert len(api.llamadas_a("admin_avisos_guardar_varios")) == 1
    c.limpio(); c.cerrar()

# ---------- Lo nuevo: Resumen ----------
def resumen_con(**cambios):
    d = sim.datos_base()["admin_resumen"]
    for k, v in cambios.items():
        d[k] = v
    return {"admin_resumen": d}


@prueba
def resumen_fichas_de_atencion_llevan_a_su_seccion(nav, base):
    c = Ctx(nav, base, sim.Api(), 1280, 800); p = c.entrar()
    fichas = p.locator("#panel .atencion")
    expect(fichas).to_have_count(2)
    expect(fichas.nth(0)).to_contain_text("reportes abiertos")
    expect(fichas.nth(0)).to_contain_text("Esperan que los revises. El más viejo lleva 6 días.")
    expect(fichas.nth(1)).to_contain_text("En las últimas 24 horas.")
    expect(fichas.nth(0)).to_have_class(con_clase("atencion-oscura"))
    expect(p.locator("#panel .atencion-oscura")).to_have_count(1)
    fichas.nth(0).click()
    expect(p.locator("#panel h1")).to_have_text("Reportes")
    expect(p.locator("#menu button[data-sec=reportes]")).to_have_attribute("aria-current", "page")
    c.seccion("Resumen")
    p.locator("#panel .atencion", has_text="avisos fallidos").click()
    expect(p.locator("#panel h1")).to_have_text("Avisos")
    assert p.evaluate("location.hash") == "#avisos/fallos"
    p.go_back()
    expect(p.locator("#panel h1")).to_have_text("Resumen")
    c.limpio(); c.cerrar()


def con_clase(nombre):
    import re
    return re.compile(r"(^|\s)" + nombre + r"(\s|$)")


@prueba
def resumen_la_oscura_es_la_primera_con_cifra_y_el_cero_es_tranquilo(nav, base):
    d = resumen_con(reportes={"abiertos": 0}, avisos={"pendientes": 6, "enviados_24h": 52, "fallidos_24h": 2})
    c = Ctx(nav, base, sim.Api(datos=d), 1280, 800); p = c.entrar()
    fichas = p.locator("#panel .atencion")
    expect(fichas.nth(0)).to_have_class(con_clase("atencion-cero"))
    expect(fichas.nth(0).locator(".atencion-cifra")).to_have_text("0")
    expect(fichas.nth(0)).to_have_class(con_clase("atencion-cero"))
    expect(fichas.nth(1)).to_have_class(con_clase("atencion-oscura"))
    expect(p.locator("#panel .atencion-oscura")).to_have_count(1)
    c.limpio(); c.cerrar()


@prueba
def resumen_sin_nada_pendiente_lo_dice_en_una_linea(nav, base):
    d = resumen_con(reportes={"abiertos": 0}, pagos={"confirmados_7d": 1, "confirmados_30d": 2, "esperando_revision": 0},
                    avisos={"pendientes": 0, "enviados_24h": 5, "fallidos_24h": 0})
    c = Ctx(nav, base, sim.Api(datos=d), 1280, 800); p = c.entrar()
    expect(p.locator("#panel")).to_contain_text("Nada pide tu atención ahora.")
    expect(p.locator("#panel .atencion")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def resumen_de_un_vistazo_y_sanes_por_estado(nav, base):
    c = Ctx(nav, base, sim.Api(), 1280, 800); p = c.entrar()
    expect(p.locator("#panel .vistazo .cifra")).to_have_count(5)
    cifras = p.evaluate("[...document.querySelectorAll('#panel .vistazo .cifra')].map(x => x.innerText.replace(/\\s+/g, ' ').trim())")
    assert cifras == ["128 Personas 9 nuevas en 7 días", "22 Sanes 14 en marcha", "41 Pagos confirmados en 7 días · 163 en 30",
                      "4 Pagos por revisar Esperan que quien cobra los confirme.", "52 Avisos enviados en 24 h · 6 en cola"], cifras
    expect(p.locator("#panel .vistazo .mini-barras")).to_have_count(1)
    expect(p.locator("#panel .barra-sanes span")).to_have_count(3)
    expect(p.locator("#panel .estados-sanes")).to_contain_text("En marcha")
    c.limpio(); c.cerrar()


# ---------- Lo nuevo: Reportes ----------
@prueba
def reportes_conteos_en_las_pildoras_y_en_el_menu(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1280, 800); p = c.entrar()
    expect(p.locator("#menu button[data-sec=reportes]")).to_have_attribute("data-cuenta", "2")
    assert [x.strip() for x in p.locator("#menu button[data-sec]").all_inner_texts()] == ["Resumen", "Personas y sanes", "Avisos", "Reportes", "Errores de la app", "Visitas", "Bitácora y versiones", "¿Quién entra?"]
    c.seccion("Reportes")
    filtros = p.locator("#panel .filtros button")
    expect(filtros).to_have_count(5)
    expect(filtros.nth(0)).to_have_text("Abiertos2")
    expect(filtros.nth(1)).to_have_text("Vistos2")
    expect(filtros.nth(2)).to_have_text("Resueltos1")
    expect(filtros.nth(3)).to_have_text("Descartados1")
    expect(filtros.nth(4)).to_have_text("Todos")
    expect(filtros.nth(0)).to_have_attribute("aria-pressed", "true")
    cuentas = [a for a in api.llamadas_a("admin_reportes") if a.get("p_limite") == 1]
    assert {a["p_estado"] for a in cuentas} == {"abierto", "visto", "resuelto", "descartado"}, cuentas
    assert all(a["p_sin_prueba"] is True for a in cuentas), "las cuentas de prueba no cuentan"
    filtros.nth(4).click()
    expect(p.locator("#panel .reporte")).to_have_count(5)  # el mismo error repetido va en un solo renglón
    assert api.llamadas_a("admin_reportes")[-1]["p_estado"] is None
    expect(p.locator("#panel .reporte-estado").first).to_be_visible()
    filtros.nth(1).click()
    expect(p.locator("#panel .reporte")).to_have_count(1)
    expect(p.locator("#panel .reporte")).to_contain_text("Pasó 2 veces · 2 personas · desde 8 dic")
    expect(p.locator("#panel .reporte-estado")).to_have_count(0)  # el estado en cada fila solo sale en «Todos»
    p.locator(".interruptor").click()
    expect(filtros.nth(0)).to_have_text("Abiertos3")
    assert api.llamadas_a("admin_reportes")[-1]["p_sin_prueba"] is False
    c.limpio(); c.cerrar()


@prueba
def reportes_elegir_uno_y_control_de_estado(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1280, 800); p = c.entrar()
    c.seccion("Reportes")
    ficha = p.locator("#panel .reporte-ficha")
    expect(ficha).to_contain_text("Carmen Peña Ejemplo")
    expect(p.locator("#panel .reporte").first).to_have_attribute("aria-pressed", "true")
    p.locator(".interruptor").click()
    p.locator("#panel .reporte", has_text="Falta mi número").click()
    expect(ficha).to_contain_text("Luis Mota Prueba")
    expect(ficha.locator(".reporte-texto")).to_have_text("Falta mi número en el san.")
    expect(ficha).to_contain_text("Pantalla: San · Versión 1.8.1")
    assert p.evaluate("location.hash") == "#reportes/40"
    sel = p.locator("#panel select[aria-label='Nuevo estado']")
    expect(sel).to_have_value("abierto")
    ficha.locator(".segmento button", has_text="Visto").click()
    expect(p.locator("#aviso")).to_contain_text("Marcado como visto")
    assert api.llamadas_a("admin_reporte_marcar") == [{"p_id": 40, "p_estado": "visto", "p_nota": None}]
    expect(p.locator("#panel .reporte-ficha .reporte-nombre")).to_have_text("Carmen Peña Ejemplo")
    sel = p.locator("#panel select[aria-label='Nuevo estado']")
    sel.focus(); p.keyboard.press("ArrowDown")
    expect(p.locator("#aviso")).to_contain_text("Marcado como visto")
    assert api.llamadas_a("admin_reporte_marcar")[-1] == {"p_id": 41, "p_estado": "visto", "p_nota": None}
    c.limpio(); c.cerrar()


@prueba
def reportes_repetidos_se_juntan_y_se_marcan_todos(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1280, 800); p = c.entrar()
    c.seccion("Reportes")
    p.locator("#panel .filtros button", has_text="Vistos").click()
    fila = p.locator("#panel .reporte")
    expect(fila).to_have_count(1)
    expect(p.locator("#panel .reporte-ficha")).to_contain_text("Pasó 2 veces")
    p.locator("#panel .reporte-ficha .segmento button", has_text="Resuelto").click()
    expect(p.locator("#aviso")).to_contain_text("2 reportes marcados como resuelto")
    assert api.llamadas_a("admin_reportes_marcar_varios") == [{"p_ids": [36, 35], "p_estado": "resuelto"}]
    p.locator("#aviso").get_by_role("button", name="Deshacer").click()
    assert api.llamadas_a("admin_reportes_marcar_varios")[-1] == {"p_ids": [36, 35], "p_estado": "visto"}
    c.limpio(); c.cerrar()


@prueba
def reportes_vinculo_directo_y_atras_del_navegador(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = c.entrar()
    p.goto(base + "/index.html#reportes/39")
    expect(p.locator("#panel .reporte-ficha")).to_contain_text("No me llegó el código al correo.")
    p.goto(base + "/index.html#personas/persona/p1")
    expect(p.locator("#panel .ficha-cab h1")).to_have_text("Carmen Peña Ejemplo")
    expect(p.locator("#panel")).to_contain_text("WhatsApp vinculado")
    expect(p.locator("#panel")).to_contain_text("Reportes de esta persona")
    expect(p.locator("#panel")).to_contain_text("Avisos que le fallaron")
    p.locator(".fila", has_text="San de los vecinos").click()
    expect(p.locator("#panel .ficha-cab h1")).to_have_text("San de los vecinos")
    expect(p.locator("#panel .ronda .puesto")).to_have_count(2)
    expect(p.get_by_role("button", name="Volver a Carmen Peña Ejemplo")).to_be_visible()
    p.go_back()
    expect(p.locator("#panel .ficha-cab h1")).to_have_text("Carmen Peña Ejemplo")
    c.limpio(); c.cerrar()


@prueba
def reportes_ver_su_ficha(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1280, 800); p = c.entrar()
    c.seccion("Reportes")
    p.get_by_role("button", name="Ver su ficha").click()
    expect(p.locator(".ficha-cab h1")).to_have_text("Carmen Peña Ejemplo")
    assert api.llamadas_a("admin_persona")[-1] == {"p_id": "p1"}
    p.get_by_role("button", name="Volver a Reportes").click()
    expect(p.locator("#panel .reporte-ficha")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def reportes_en_telefono_la_ficha_va_debajo_de_su_fila(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Reportes")
    expect(p.locator("#panel .reporte-ficha")).to_have_count(0)  # en el teléfono no se abre nada solo
    p.locator(".interruptor").click()
    p.locator("#panel .reporte", has_text="Falta mi número").click()
    orden = p.evaluate("""() => { const f = document.querySelector('#panel .reporte-ficha');
        const prev = f.previousElementSibling; return prev ? prev.textContent : ''; }""")
    assert "Falta mi número" in orden, orden
    c.limpio(); c.cerrar()


# ---------- Lo nuevo: teléfono y desbordes ----------
@prueba
def menu_de_telefono_a_la_vista(nav, base):
    c = Ctx(nav, base, sim.Api(), 390, 844); p = c.entrar()
    for b in p.locator("#menu > button").all():
        expect(b).to_be_visible()
    expect(p.locator("#menu > button")).to_have_count(5)  # cuatro secciones y «Más»
    expect(p.locator("#salir")).to_be_visible()
    expect(p.locator("#entorno")).to_be_visible()
    caja = p.locator("#menu").bounding_box()
    assert caja["y"] + caja["height"] >= 840, caja  # fija abajo, al alcance del pulgar
    expect(p.get_by_role("button", name="Bitácora y versiones")).to_be_hidden()
    p.locator("#menu .menu-mas").click()
    expect(p.get_by_role("button", name="Bitácora y versiones")).to_be_visible()
    expect(p.get_by_role("button", name="¿Quién entra?")).to_be_visible()
    p.get_by_role("button", name="Bitácora y versiones").click()
    expect(p.locator("#panel h1")).to_have_text("Bitácora y versiones")
    expect(p.locator("#menu .menu-mas")).to_have_attribute("aria-current", "page")
    expect(p.get_by_role("button", name="¿Quién entra?")).to_be_hidden()
    c.limpio(); c.cerrar()


DESBORDE = """() => {
  const ancho = document.documentElement.clientWidth; const malos = [];
  if (document.documentElement.scrollWidth > ancho) { malos.push('página ' + document.documentElement.scrollWidth); }
  document.querySelectorAll('#panel *, .barra *').forEach(e => {
    if (e.closest('#menu') || !e.getClientRects().length) { return; }
    const r = e.getBoundingClientRect();
    if (r.right > ancho + 0.5) { malos.push((e.className || e.tagName) + ' ' + Math.round(r.right)); }
    const cs = getComputedStyle(e);
    const aposta = cs.textOverflow === 'ellipsis' || cs.webkitLineClamp !== 'none' || r.width <= 1;  // recorte con «…» o texto solo para lectores
    if (e.scrollWidth > e.clientWidth + 1 && cs.overflowX === 'hidden' && !aposta) { malos.push('cortado ' + (e.className || e.tagName)); }
  });
  document.querySelectorAll('#panel .btn, #panel .filtros button, #panel .segmento button').forEach(b => {
    if (b.getClientRects().length && b.getBoundingClientRect().height > 52) { malos.push('botón en dos líneas: ' + b.textContent); }
  });
  return malos.slice(0, 8);
}"""


@prueba
def sin_desbordes_a_360_390_1024_y_1440(nav, base):
    for ancho, alto in ((360, 740), (390, 844), (1024, 768), (1440, 900)):
        c = Ctx(nav, base, sim.Api(), ancho, alto); p = c.entrar()
        for t in ("Resumen", "Personas y sanes", "Avisos", "Reportes", "Bitácora y versiones", "¿Quién entra?"):
            c.seccion(t); p.wait_for_timeout(250)
            malos = p.evaluate(DESBORDE)
            assert not malos, f"{ancho}px, {t}: {malos}"
        c.seccion("Personas y sanes"); p.get_by_role("tab", name="Sanes").click()
        p.locator(".fila", has_text="San de los vecinos").click()
        expect(p.locator(".ficha-cab h1")).to_be_visible()
        malos = p.evaluate(DESBORDE)
        assert not malos, f"{ancho}px, ficha de san: {malos}"
        c.limpio(); c.cerrar()


# ---------- Consumo de WhatsApp ----------
def consumo_datos(**cambios):
    d = sim.datos_base()
    d["admin_wa_consumo"].update(cambios)
    return d


@prueba
def consumo_tarjeta_con_datos(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar(); c.seccion("Avisos")
    t = p.locator("#panel .consumo")
    expect(t).to_be_visible()
    expect(t).to_contain_text("Consumo de WhatsApp"); expect(t).to_contain_text("diciembre 2026")
    cifras = p.evaluate("() => [...document.querySelectorAll('.consumo-cifra')].map(x => [x.querySelector('.consumo-cifra-valor').textContent, x.querySelector('.consumo-cifra-rotulo').textContent])")
    assert cifras == [["42", "Recibidos"], ["118", "Enviados"], ["US$1.36", "Costo"]], cifras
    expect(t).to_contain_text("Dentro de la conversación"); expect(t).to_contain_text("gratis")
    expect(t).to_contain_text("Avisos fuera de la conversación")
    filas = p.evaluate("() => [...document.querySelectorAll('.consumo-fila')].map(x => x.querySelector('.consumo-fila-valor').textContent)")
    assert filas == ["61gratis", "57US$1.36"], filas
    expect(t).to_contain_text("Enviados por día"); expect(t).to_contain_text("1 dic"); expect(t).to_contain_text("Más alto: 11 el 16 dic"); expect(t).to_contain_text("pasa del límite de Meta (250"); expect(t).to_contain_text("18 dic")
    assert "118 en total" in p.locator(".consumo-barras").get_attribute("aria-label")
    expect(t).to_contain_text("250 personas"); expect(t).to_contain_text("Buena")
    expect(t).to_contain_text("Datos de Meta · actualizado hace 12 min")
    c.limpio(); c.cerrar()


@prueba
def consumo_sin_datos_de_meta(nav, base):
    vacio = dict(recibidos=0, enviados=0, gratis=0, con_costo=0, costo=0, moneda=None, por_dia=[], limite=None, calidad=None, actualizado=None)
    c = Ctx(nav, base, sim.Api(datos=consumo_datos(**vacio))); p = c.entrar(); c.seccion("Avisos")
    t = p.locator("#panel .consumo")
    expect(t).to_contain_text("Todavía no hay datos de Meta.")
    expect(t).to_contain_text("Sin datos"); expect(t).to_contain_text("0.00")
    assert p.locator(".consumo-dia").count() == 0
    c.limpio(); c.cerrar()


@prueba
def consumo_monedas_limites_y_calidad(nav, base):
    for cambios, texto in (({"moneda": "EUR", "costo": 1234.5}, "1,234.50EUR"), ({"moneda": None, "costo": 2}, "2.00")):
        c = Ctx(nav, base, sim.Api(datos=consumo_datos(**cambios))); p = c.entrar(); c.seccion("Avisos")
        assert p.locator(".consumo-cifra-valor").nth(2).text_content() == texto, p.locator(".consumo-cifra-valor").nth(2).text_content()
        c.limpio(); c.cerrar()
    for lim, cal, tl, tc in (("TIER_2K", "YELLOW", "2,000 personas", "Regular"), ("TIER_UNLIMITED", "RED", "Sin límite", "Baja"), ("RARO", "RARO", "—", "Sin datos")):
        c = Ctx(nav, base, sim.Api(datos=consumo_datos(limite=lim, calidad=cal))); p = c.entrar(); c.seccion("Avisos")
        expect(p.locator(".consumo-estado")).to_contain_text(tl); expect(p.locator(".consumo-estado")).to_contain_text(tc)
        c.limpio(); c.cerrar()


@prueba
def consumo_si_falla_no_rompe_avisos(nav, base):
    c = Ctx(nav, base, sim.Api(errores={"admin_wa_consumo": "sin_acceso"})); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator("#panel .consumo-sin")).to_contain_text("No se pudo ver el consumo ahora")
    expect(p.locator("#panel")).to_contain_text("Dispositivo no registrado")
    expect(p.locator("#panel .canal-whatsapp")).to_be_visible()
    c.cerrar()


@prueba
def consumo_a_390_sin_desborde(nav, base):
    c = Ctx(nav, base, sim.Api(), 390, 844); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator("#panel .consumo")).to_be_visible()
    assert not p.evaluate(DESBORDE), p.evaluate(DESBORDE)
    assert p.evaluate("document.documentElement.scrollWidth <= window.innerWidth")
    c.limpio(); c.cerrar()


# ---------- Reportes: sin sesión, origen y detalle técnico ----------
@prueba
def reportes_sin_sesion_no_revienta_ni_ofrece_ficha(nav, base):
    c = Ctx(nav, base, sim.Api(), 1440, 900); p = c.entrar(); c.seccion("Reportes")
    fila = p.locator("#panel .reporte", has_text="Sin sesión")
    expect(fila).to_contain_text("antes de entrar")
    # lo que mandó la app sola se lee por lo que falló, no por el relleno «(antes de entrar)»
    expect(fila.locator(".reporte-texto")).to_contain_text("TypeError: no se pudo leer")
    expect(fila.locator(".reporte-texto")).not_to_contain_text("(antes de entrar)")
    fila.click()
    ficha = p.locator("#panel .reporte-ficha")
    expect(ficha.locator("p.reporte-texto")).to_contain_text("TypeError: no se pudo leer")
    expect(ficha.locator(".reporte-nombre")).to_have_text("Sin sesión")
    expect(ficha).to_contain_text("antes de entrar")
    expect(ficha.locator(".avatar svg")).to_have_count(1)
    expect(p.get_by_role("button", name="Ver su ficha")).to_have_count(0)
    p.locator("#panel .filtros button", has_text="Todos").click()
    expect(p.locator("#panel .reporte")).to_have_count(5)
    p.locator("#panel .reporte", has_text="Sin sesión").click()
    expect(p.locator("#panel .reporte-ficha .reporte-nombre")).to_have_text("Sin sesión")
    c.limpio(); c.cerrar()


@prueba
def reportes_sin_sesion_para_quien_solo_mira(nav, base):
    c = Ctx(nav, base, sim.Api(rol="vista"), 390, 844); p = c.entrar(); c.seccion("Reportes")
    p.locator("#panel .reporte", has_text="Sin sesión").click()
    expect(p.locator("#panel .reporte-ficha .reporte-nombre")).to_have_text("Sin sesión")
    expect(p.get_by_role("button", name="Ver su ficha")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def reportes_origen_en_tabla_y_ficha(nav, base):
    c = Ctx(nav, base, sim.Api(), 1440, 900); p = c.entrar(); c.seccion("Reportes")
    expect(p.locator("#panel .reporte", has_text="Sin sesión").locator(".origen")).to_have_text("Error de la app")
    expect(p.locator("#panel .reporte", has_text="No me deja subir").locator(".origen")).to_have_count(0)
    p.locator("#panel .reporte", has_text="Sin sesión").click()
    expect(p.locator("#panel .reporte-ficha .origen")).to_have_text("Error de la app")
    c.limpio(); c.cerrar()


@prueba
def reportes_detalle_tecnico_como_texto_y_sin_desborde(nav, base):
    for ancho, alto in ((1440, 900), (360, 740)):
        c = Ctx(nav, base, sim.Api(), ancho, alto); p = c.entrar(); c.seccion("Reportes")
        p.locator("#panel .reporte", has_text="Sin sesión").click()
        det = p.locator("#panel .reporte-ficha .reporte-detalle")
        expect(det.locator("summary")).to_contain_text("Detalle técnico")
        det.locator("summary").click() if det.get_attribute("open") is None else None
        pre = det.locator("pre")
        expect(pre).to_be_visible()
        texto = pre.text_content()
        assert "en pedirCodigo (entrada.js:41)\n    en enviar" in texto, texto
        assert "<b>sin negrita</b>" in texto
        assert p.locator(".reporte-ficha b").count() == 0, "el detalle no debe volverse HTML"
        assert pre.evaluate("e => getComputedStyle(e).whiteSpace") in ("pre", "pre-wrap")
        malos = p.evaluate(DESBORDE)
        assert not malos, f"{ancho}px: {malos}"
        c.limpio(); c.cerrar()


@prueba
def reportes_sin_campos_nuevos_se_ven_como_antes(nav, base):
    c = Ctx(nav, base, sim.Api(), 1440, 900); p = c.entrar(); c.seccion("Reportes")
    expect(p.locator("#panel .reporte-ficha .reporte-nombre")).to_have_text("Carmen Peña Ejemplo")
    expect(p.locator("#panel .reporte-ficha .origen")).to_have_count(0)
    expect(p.locator("#panel .reporte-ficha .reporte-detalle")).to_have_count(0)
    expect(p.locator("#panel .reporte", has_text="No me deja subir").locator(".origen")).to_have_count(0)
    expect(p.locator("#panel .cab-sub")).to_have_text("Lo que la gente escribe desde «Reportar un problema» y los errores que manda la app.")
    c.limpio(); c.cerrar()


# ---------- Reportes · Opiniones ----------
def _opiniones(c):
    p = c.page
    c.seccion("Reportes")
    p.get_by_role("tab", name="Opiniones").click()
    return p


def _sin_desborde(p, ancho):
    malos = p.evaluate("""(w) => [...document.querySelectorAll('#panel *')].filter(e => { const r = e.getBoundingClientRect();
        return r.width > 0 && (r.right > w + 1 || r.left < -1); }).map(e => e.className || e.tagName).slice(0, 6)""", ancho)
    assert not malos, f"{ancho}px: {malos}"
    assert p.evaluate("document.documentElement.scrollWidth") <= ancho, "hay desplazamiento horizontal"


@prueba
def opiniones_selector_cabecera_barras_y_lista(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = c.entrar()
    c.seccion("Reportes")
    tabs = p.locator("#panel .selector-reportes [role=tab]")
    assert [t.strip() for t in tabs.all_inner_texts()] == ["Reportes", "Opiniones", "Encuesta"]
    expect(tabs.nth(0)).to_have_attribute("aria-selected", "true")
    expect(p.locator("#panel .filtros button")).to_have_count(5)
    tabs.nth(1).click()
    expect(tabs.nth(1)).to_have_attribute("aria-selected", "true")
    expect(p.locator("#panel .cab-sub")).to_have_text("La nota y el comentario que la gente deja cuando la app le pregunta qué tal le va.")
    tabs.nth(0).click()
    expect(p.locator("#panel .cab-sub")).to_have_text("Lo que la gente escribe desde «Reportar un problema» y los errores que manda la app.")
    tabs.nth(1).click()
    expect(p.locator("#panel .opiniones-resumen")).to_contain_text("4.2 de 5")
    assert api.llamadas_a("admin_opiniones")[0] == {"p_limite": 50, "p_desde": 0, "p_con_prueba": False}, api.llamadas_a("admin_opiniones")
    expect(p.locator("#panel .nota-cuenta")).to_contain_text("10 opiniones · 5 en los últimos 7 días")
    barras = p.locator("#panel .barra-fila")
    expect(barras).to_have_count(5)
    assert [b.split()[0] for b in barras.all_inner_texts()] == ["5", "4", "3", "2", "1"]
    expect(barras.nth(0).locator(".barra-cant")).to_have_text("5")
    assert float(p.evaluate("getComputedStyle(document.querySelector('.barra-relleno')).width.replace('px','')")) > 0
    filas = p.locator("#panel .opinion")
    expect(filas).to_have_count(10)
    expect(filas.nth(0).locator(".marcas")).to_have_attribute("aria-label", "5 de 5")
    expect(filas.nth(0).locator(".estrella.llena")).to_have_count(5)
    expect(filas.nth(1).locator(".estrella.llena")).to_have_count(4)
    expect(filas.nth(0)).to_contain_text("Carmen Peña Ejemplo")
    expect(filas.nth(0)).to_contain_text("hace 2 h")
    expect(filas.nth(0)).to_contain_text("Tras pagar · versión 0.38.1")
    expect(filas.nth(1)).to_contain_text("Sin comentario")
    expect(filas.nth(2)).to_contain_text("Sin nombre")
    expect(p.locator("#panel .opinion-prueba")).to_have_count(0)
    expect(p.locator("#panel .opinion", has_text="Cuenta QA")).to_have_count(0)
    # el texto del servidor va como texto
    expect(filas.nth(3).locator(".opinion-texto")).to_have_text(sim.PWN_OP)
    assert p.evaluate("window.__pwn") is None
    expect(p.locator("#panel .opinion b")).to_have_count(0)
    _sin_desborde(p, 390)
    c.limpio(); c.cerrar()


@prueba
def opiniones_interruptor_de_prueba(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = c.entrar(); _opiniones(c)
    inter = p.get_by_role("switch", name="Incluir cuentas de prueba")
    expect(inter).not_to_be_checked()
    inter.check(force=True)
    expect(p.locator("#panel .opinion")).to_have_count(12)
    assert api.llamadas_a("admin_opiniones")[-1] == {"p_limite": 50, "p_desde": 0, "p_con_prueba": True}
    expect(p.locator("#panel .opinion-prueba")).to_have_count(2)
    expect(p.locator("#panel .opinion-prueba").first).to_have_text("Prueba")
    expect(p.locator("#panel .nota-cuenta")).to_contain_text("12 opiniones")
    expect(p.get_by_role("switch", name="Incluir cuentas de prueba")).to_be_checked()
    p.get_by_role("switch", name="Incluir cuentas de prueba").uncheck(force=True)
    expect(p.locator("#panel .opinion")).to_have_count(10)
    assert api.llamadas_a("admin_opiniones")[-1]["p_con_prueba"] is False
    c.limpio(); c.cerrar()


@prueba
def opiniones_ver_mas_pagina_de_50(nav, base):
    filas = []
    for i in range(60):
        filas.append({"id": f"x{i}", "creado": sim._hace(3600 * (i + 1)), "puntaje": (i % 5) + 1, "comentario": f"Opinión inventada {i}", "momento": None, "version": "0.38.1",
                      "persona": {"id": f"q{i}", "nombre": f"Persona Ejemplo {i}"}, "de_prueba": False})
    api = sim.Api(datos={"admin_opiniones": {"filas": filas}}); c = Ctx(nav, base, api, 390, 844); p = c.entrar(); _opiniones(c)
    expect(p.locator("#panel .opinion")).to_have_count(50)
    expect(p.locator("#panel .pie-lista")).to_contain_text("50 de 60 opiniones")
    p.get_by_role("button", name="Ver más").click()
    expect(p.locator("#panel .opinion")).to_have_count(60)
    assert api.llamadas_a("admin_opiniones")[-1] == {"p_limite": 50, "p_desde": 50, "p_con_prueba": False}
    expect(p.get_by_role("button", name="Ver más")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def opiniones_vacio_y_error(nav, base):
    api = sim.Api(datos={"admin_opiniones": {"filas": []}}); c = Ctx(nav, base, api, 390, 844); p = c.entrar(); _opiniones(c)
    expect(p.locator("#panel .opiniones-lista")).to_contain_text("Todavía no hay opiniones.")
    expect(p.locator("#panel .opiniones-resumen")).to_have_count(0)
    expect(p.get_by_role("switch", name="Incluir cuentas de prueba")).to_be_visible()
    c.limpio(); c.cerrar()
    api = sim.Api(errores={"admin_opiniones": "falla_inventada"}); c = Ctx(nav, base, api, 390, 844); p = c.entrar(); _opiniones(c)
    expect(p.locator("#panel .opiniones-lista .error")).to_be_visible()
    expect(p.locator("#panel .opinion")).to_have_count(0)
    c.cerrar()


@prueba
def opiniones_en_escritorio_y_reportes_sigue_igual(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 1440, 900); p = c.entrar(); _opiniones(c)
    expect(p.locator("#panel .opinion")).to_have_count(10)
    _sin_desborde(p, 1440)
    p.get_by_role("tab", name="Reportes").click()
    expect(p.locator("#panel .filtros button")).to_have_count(5)
    expect(p.locator("#panel .reporte-ficha")).to_contain_text("Carmen Peña Ejemplo")
    p.get_by_role("button", name="Ver su ficha").click()
    expect(p.locator(".ficha-cab h1")).to_have_text("Carmen Peña Ejemplo")
    expect(p.locator("#panel .selector-reportes")).to_be_hidden()
    p.get_by_role("button", name="Volver a Reportes").click()
    expect(p.locator("#panel .selector-reportes")).to_be_visible()
    expect(p.locator("#panel .reporte-ficha")).to_be_visible()
    c.limpio(); c.cerrar()

@prueba
def resumen_servidor_sin_revisar_y_pausa_con_reanudar(nav, base):
    d = resumen_con(salud={"estado": "bien", "cuando": sim._hace(3 * 86400), "vencida": True})
    d.update(wa_datos(pausado=True, pausado_desde=sim._hace(3600), pausado_por="Dueño Ejemplo"))
    api = sim.Api(datos=d); c = Ctx(nav, base, api, 1280, 800); p = c.entrar()
    expect(p.locator("#panel .salud")).to_contain_text("Sin revisar desde hace 3 días")
    expect(p.locator("#panel .salud")).not_to_contain_text("Servidor bien")
    expect(p.locator("#panel .atencion", has_text="WhatsApp en pausa")).to_contain_text("por Dueño Ejemplo")
    expect(p.locator("#panel .atencion", has_text="Servidor sin revisar")).to_be_visible()
    expect(p.locator("#menu button[data-sec=avisos]")).to_have_attribute("data-alerta", "1")
    p.get_by_role("button", name="Reanudar", exact=True).click()
    assert api.llamadas_a("admin_avisos_guardar") == [{"p_clave": "wa_pausado", "p_valor": "no"}]
    c.limpio(); c.cerrar()


@prueba
def entrada_ofrece_reenviar_el_codigo(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
    expect(p.locator("#codigo-reenviar")).to_be_visible()
    expect(p.locator("#codigo-reenviar")).to_contain_text("otro código")
    p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-codigo")).to_contain_text("¿Perdiste el teléfono")
    c.limpio(); c.cerrar()


@prueba
def personas_busca_por_telefono_y_dice_que_se_puede(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Personas y sanes")
    expect(p.locator("input[type=search]")).to_have_attribute("placeholder", "Nombre, correo completo o teléfono")
    p.fill("input[type=search]", "8095550100")
    p.wait_for_timeout(700)
    expect(p.locator("#panel")).to_contain_text("Carmen")
    assert api.llamadas_a("admin_personas")[-1]["p_buscar"] == "8095550100"
    c.limpio(); c.cerrar()


@prueba
def codigo_se_pinta_en_casillas_y_solo_cifras(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
    inp = p.locator("#in-codigo")
    assert inp.get_attribute("maxlength") is None and inp.get_attribute("inputmode") == "numeric"
    assert inp.get_attribute("autocomplete") == "one-time-code"
    cas = p.locator("#v-codigo .codigo-casillas")
    assert cas.get_attribute("aria-hidden") == "true"
    assert cas.evaluate("e=>getComputedStyle(e).pointerEvents") == "none"
    expect(cas.locator("i")).to_have_count(8)
    expect(cas.locator("i.vacia")).to_have_count(8)
    boton = p.locator("#f-codigo button[type=submit]")
    expect(boton).to_be_disabled()
    expect(cas.locator("i.toca")).to_have_count(1)
    assert inp.evaluate("e=>getComputedStyle(e).color") == "rgba(0, 0, 0, 0)"
    inp.focus()
    p.keyboard.type("12a3")
    assert inp.input_value() == "123"
    expect(cas.locator("i.vacia")).to_have_count(5)
    assert cas.locator("i").nth(0).inner_text() == "1"
    toca = cas.locator("i.toca"); expect(toca).to_have_count(1)
    assert toca.evaluate("e=>e.previousElementSibling.textContent") == "3"
    grande = toca.evaluate("e=>parseFloat(getComputedStyle(e,'::before').width)")
    normal = cas.locator("i.vacia:not(.toca)").first.evaluate("e=>parseFloat(getComputedStyle(e,'::before').width)")
    assert grande > normal, (grande, normal)
    assert inp.evaluate("e=>getComputedStyle(e).boxShadow") != "none"  # foco visible
    p.keyboard.type("456")
    assert inp.input_value() == "123456"
    expect(boton).to_be_enabled()  # con 6 ya se puede entrar, pero no se envía solo
    assert not api.llamadas_a("verify") and p.locator("#v-codigo").is_visible()
    p.keyboard.type("7")
    expect(boton).to_be_disabled()
    api.codigo_ok = "-"  # que no entre: así se ve el campo tras el envío solo
    p.keyboard.type("890")
    assert inp.input_value() == "12345678"
    expect(cas.locator("i.vacia")).to_have_count(0)
    expect(p.locator("#codigo-error")).to_contain_text("no es correcto")
    assert p.evaluate("document.documentElement.scrollWidth") <= 390
    c.limpio(); c.cerrar()


@prueba
def codigo_boton_pegar_lee_el_portapapeles(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
    c.contexto.grant_permissions(["clipboard-read", "clipboard-write"], origin=base)
    boton = p.locator("#v-codigo .codigo-pegar")
    expect(boton).to_have_text("Pegar el código")
    p.evaluate("navigator.clipboard.writeText('hola')")
    boton.click()
    expect(p.locator("#codigo-error")).to_have_text("No hay un código copiado.")
    assert p.locator("#in-codigo").input_value() == ""
    p.evaluate("navigator.clipboard.writeText('654 321')")
    boton.click()  # pega y envía solo
    expect(p.locator("#codigo-error")).to_contain_text("no es correcto")
    assert p.locator("#in-codigo").input_value() == "654321"
    expect(p.locator("#v-codigo .codigo-casillas i.vacia")).to_have_count(2)
    c.limpio(); c.cerrar()


@prueba
def codigo_pegado_con_espacios_entra_solo_con_6_u_8(nav, base):
    for codigo, pegado in (("123456", "123 456"), ("12345678", "1234 5678")):
        api = sim.Api(codigo_ok=codigo); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
        c.contexto.grant_permissions(["clipboard-read", "clipboard-write"], origin=base)
        p.evaluate("t => navigator.clipboard.writeText(t)", pegado)
        p.locator("#in-codigo").focus()
        p.keyboard.press("Control+V")
        expect(p.locator("#v-mfa-codigo")).to_be_visible()
        c.limpio(); c.cerrar()


@prueba
def codigo_de_8_escrito_entra_solo(nav, base):
    api = sim.Api(codigo_ok="12345678"); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
    p.locator("#in-codigo").focus()
    p.keyboard.type("12345678")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def codigo_del_segundo_paso_tambien_tiene_casillas(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.ir(); c.pide_codigo()
    p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
    expect(p.locator("#v-mfa-codigo")).to_be_visible()
    expect(p.locator("#v-mfa-codigo .codigo-casillas i")).to_have_count(6)
    p.fill("#in-mfa-codigo", CODIGO)
    expect(p.locator("#v-mfa-codigo .codigo-casillas i.vacia")).to_have_count(0)
    expect(p.locator("#v-mfa-codigo .codigo-pegar")).to_have_count(1)
    p.click("#f-mfa-codigo button[type=submit]")
    expect(p.locator("#v-app")).to_be_visible()
    c.limpio(); c.cerrar()


# ---------- Capturas ----------
# ---------- Encuesta (Reportes › Encuesta) y «Copiar para Claude» ----------
def a_encuesta(c):
    p = c.entrar()
    c.seccion("Reportes")
    p.get_by_role("tab", name="Encuesta").click()
    return p


def sin_nbsp(t):
    return " ".join((t or "").replace("\u00a0", " ").split())


def dar_portapapeles(c, base):
    c.contexto.grant_permissions(["clipboard-read", "clipboard-write"], origin=base)


@prueba
def encuesta_pinta_resumen_precio_cruce_notas_y_correos(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = a_encuesta(c)
    expect(p.locator(".enc-resumen")).to_be_visible()
    cifras = sin_nbsp(p.locator(".enc-cifras").inner_text())
    for esperado in ("40", "Respuestas", "30", "Terminadas", "75 % de las respuestas", "Con correo", "Con permiso para escribirles", "Últimos 7 días", "14"):
        assert esperado in cifras, (esperado, cifras)
    expect(p.locator(".enc-tenue")).to_have_text("Se quitaron 3 repetidas por correo · 2 de prueba sin contar")
    llamada = api.llamadas_a("admin_encuesta")[-1]
    assert llamada == {"p_con_notas": True, "p_solo_confirmadas": False, "p_grupo": "todos", "p_con_prueba": False}, llamada
    # ¿Cuánto pagarían?
    precio = p.locator(".enc-precio")
    expect(precio.locator("h2")).to_have_text("¿Cuánto pagarían?")
    filas = precio.locator(".enc-precio-fila")
    expect(filas).to_have_count(3)
    t125, t150, t199 = (sin_nbsp(filas.nth(i).inner_text()) for i in range(3))
    assert "RD$125" in t125 and "n = 14" in t125 and "Sí 36 %" in t125 and "Tal vez 29 %" in t125 and "No 36 %" in t125, t125
    assert "RD$150" in t150 and "n = 14" in t150 and "Sí 43 %" in t150 and "Tal vez 29 %" in t150 and "No 29 %" in t150, t150
    assert "RD$199" in t199 and "n = 8" in t199 and "Pocas respuestas todavía" in t199 and "Sí 25 %" in t199, t199
    expect(precio.locator(".enc-pocas")).to_have_count(1)
    assert sin_nbsp(precio.locator(".enc-frase").inner_text()) == "Con RD$150 dijo que sí el 43 %."
    anchos = filas.nth(1).locator(".enc-tramo").evaluate_all("els => els.map(e => Math.round(e.getBoundingClientRect().width / e.parentElement.getBoundingClientRect().width * 100))")
    assert abs(anchos[0] - 43) <= 3 and abs(anchos[1] - 29) <= 3, anchos
    # p2, p3 y el cruce
    expect(p.locator(".enc-bloque", has_text="¿De cuántas personas son los sanes?")).to_contain_text("De 6 a 10")
    b2 = sin_nbsp(p.locator(".enc-bloque", has_text="¿De cuántas personas son los sanes?").inner_text())
    assert "14 · 50 %" in b2 and "Hasta 5" in b2 and "Más de 20" in b2, b2
    b3 = sin_nbsp(p.locator(".enc-bloque", has_text="¿Cada cuánto se paga?").inner_text())
    assert "Quincenal" in b3 and "16 · 57 %" in b3, b3
    filas_cruce = p.locator(".enc-cruce tbody tr")
    expect(filas_cruce).to_have_count(5)
    expect(filas_cruce.nth(1).locator("th")).to_have_text("De 6 a 10")
    assert filas_cruce.nth(1).locator("td").all_inner_texts() == ["2", "9", "3", "0"]
    expect(p.locator(".enc-cruce thead th")).to_have_text(["Personas", "Semanal", "Quincenal", "Mensual", "Otra"])
    expect(p.locator(".enc-celda-mayor")).to_have_count(1)
    expect(p.locator(".enc-celda-mayor")).to_have_text("9")
    # el resto de preguntas, con los títulos y etiquetas exactos
    for titulo in ("¿Organiza o participa?", "¿De cuánto es la cuota?", "¿En qué moneda?", "¿Cuánto dura el san?", "¿Cuántos sanes al año?",
                   "¿Cómo llevan las cuentas?", "¿Qué les da dolor de cabeza?", "¿Se cobra comisión?", "¿Qué teléfono usan?", "¿De dónde llegaron?", "Respuestas por día"):
        expect(p.locator(".enc-bloque h2", has_text=titulo).first).to_be_visible()
    b1 = sin_nbsp(p.locator(".enc-bloque", has_text="¿Organiza o participa?").inner_text())
    for e in ("Organiza", "Participa", "Las dos", "Nunca, pero le gustaría", "Nunca, tal vez", "Nunca y no le interesa", "Nunca (sin terminar)", "raro_codigo"):
        assert e in b1, (e, b1)
    b4 = sin_nbsp(p.locator(".enc-bloque", has_text="¿De cuánto es la cuota?").inner_text())
    for e in ("Menos de RD$1,000", "RD$1,000 a 2,999", "RD$3,000 a 5,999", "RD$6,000 a 9,999", "RD$10,000 o más"):
        assert e in b4, (e, b4)
    b8 = sin_nbsp(p.locator(".enc-bloque", has_text="¿Cómo llevan las cuentas?").inner_text())
    assert "(podían marcar varias)" in b8 and "De memoria" in b8 and "Una app" in b8 and "Otra forma" in b8, b8
    assert "12 · 40 %" in b8, b8   # sin «_contestaron» se saca sobre las terminadas (30): 12/30
    b_orig = sin_nbsp(p.locator(".enc-bloque", has_text="¿De dónde llegaron?").inner_text())
    assert "whatsapp" in b_orig and "(sin origen)" in b_orig and "22 · 55 %" in b_orig, b_orig
    expect(p.locator(".enc-dia")).to_have_count(13)
    # lo que escribieron: más nuevas primero, como texto
    notas = p.locator(".enc-nota")
    expect(notas).to_have_count(3)
    expect(notas.nth(0).locator(".enc-nota-texto")).to_have_text(sim.PWN_OP)
    expect(notas.nth(1)).to_contain_text("Uso un cuaderno")
    expect(notas.nth(2)).to_contain_text("Me gustaría que avisara")
    assert p.evaluate("window.__pwn") is None
    assert p.locator(".enc-nota b, .enc-nota img, .enc-nota script").count() == 0
    # correos (el dueño tiene Personas en 2)
    expect(p.locator(".enc-correo")).to_have_count(3)
    expect(p.locator(".enc-correo").nth(0)).to_contain_text("ana.ejemplo@ejemplo.test")
    expect(p.locator(".enc-correo").nth(0)).to_contain_text("Pidió que le escriban")
    expect(p.locator(".enc-correo").nth(1)).to_contain_text("Sin permiso para escribirle")
    expect(p.get_by_text("Solo puedes escribirle a quien dio permiso.")).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def encuesta_los_filtros_mandan_los_parametros_y_recargan(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = a_encuesta(c)
    expect(p.locator(".enc-resumen")).to_be_visible()
    n0 = len(api.llamadas_a("admin_encuesta"))
    p.locator(".enc-segmento button", has_text="Solo con correo confirmado").click()
    expect(p.locator(".enc-resumen")).to_be_visible()
    assert api.llamadas_a("admin_encuesta")[-1] == {"p_con_notas": True, "p_solo_confirmadas": True, "p_grupo": "todos", "p_con_prueba": False}
    p.locator(".enc-segmento button", has_text="Con san").click()
    expect(p.locator(".enc-segmento button[aria-pressed=true]")).to_have_text(["Solo con correo confirmado", "Con san"])
    assert api.llamadas_a("admin_encuesta")[-1] == {"p_con_notas": True, "p_solo_confirmadas": True, "p_grupo": "con_san", "p_con_prueba": False}
    p.locator(".enc-segmento button", has_text="Sin san todavía").click()
    expect(p.locator(".enc-resumen")).to_be_visible()
    assert api.llamadas_a("admin_encuesta")[-1]["p_grupo"] == "sin_san"
    p.locator(".enc-segmento button", has_text="Todas").click()
    expect(p.locator(".enc-resumen")).to_be_visible()
    assert api.llamadas_a("admin_encuesta")[-1] == {"p_con_notas": True, "p_solo_confirmadas": False, "p_grupo": "sin_san", "p_con_prueba": False}
    p.locator(".interruptor").click()
    expect(p.locator(".interruptor-texto")).to_have_text("Incluir pruebas")
    expect(p.locator(".enc-resumen")).to_be_visible()
    assert api.llamadas_a("admin_encuesta")[-1] == {"p_con_notas": True, "p_solo_confirmadas": False, "p_grupo": "sin_san", "p_con_prueba": True}
    expect(p.locator(".enc-tenue")).to_have_text("Se quitaron 3 repetidas por correo")   # con pruebas incluidas ya no dice «de prueba sin contar»
    assert len(api.llamadas_a("admin_encuesta")) >= n0 + 5
    c.limpio(); c.cerrar()


@prueba
def encuesta_vacia_y_con_error(nav, base):
    api = sim.Api(datos={"admin_encuesta": {"total": 0}}); c = Ctx(nav, base, api, 390, 844); dar_portapapeles(c, base); p = a_encuesta(c)
    expect(p.locator(".enc-vacio")).to_contain_text("Todavía no hay respuestas. Comparte misan.do/encuesta.")
    expect(p.locator(".enc-segmento")).to_have_count(2)
    p.get_by_role("button", name="Copiar el enlace").click()
    expect(p.locator("#aviso")).to_contain_text("Enlace copiado")
    assert p.evaluate("navigator.clipboard.readText()") == "misan.do/encuesta"
    assert not p.evaluate(DESBORDE)
    c.limpio(); c.cerrar()
    api = sim.Api(errores={"admin_encuesta": "algo_raro"}); c = Ctx(nav, base, api, 390, 844); p = a_encuesta(c)
    expect(p.locator(".enc-cuerpo .error")).to_contain_text("No se pudo completar")
    api.errores.clear()
    p.get_by_role("button", name="Reintentar").click()
    expect(p.locator(".enc-resumen")).to_be_visible()
    expect(p.locator(".enc-cuerpo .error")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def encuesta_copiar_correos_copia_solo_los_de_permiso(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); dar_portapapeles(c, base); p = a_encuesta(c)
    p.get_by_role("button", name="Copiar los correos con permiso").click()
    expect(p.locator("#aviso")).to_contain_text("Copiado")
    copiado = p.evaluate("navigator.clipboard.readText()")
    assert copiado == "ana.ejemplo@ejemplo.test, rosa.inventada@ejemplo.test", copiado
    assert "luis.muestra" not in copiado
    # si el navegador no deja copiar, el texto sale en un cuadro para seleccionarlo
    p.evaluate("() => { navigator.clipboard.writeText = () => Promise.reject(new Error('no')); }")
    p.get_by_role("button", name="Copiar los correos con permiso").click()
    caja = p.locator(".enc-copia-lugar .copia-texto")
    expect(caja).to_be_visible()
    assert caja.input_value() == "ana.ejemplo@ejemplo.test, rosa.inventada@ejemplo.test"
    c.limpio(); c.cerrar()


@prueba
def encuesta_sin_acceso_a_personas_solo_muestra_conteos(nav, base):
    permisos = dict(resumen=1, personas=0, avisos=0, reportes=1, bitacora=0, accesos=0)
    api = sim.Api(permisos=permisos); c = Ctx(nav, base, api, 390, 844); p = a_encuesta(c)
    expect(p.locator(".enc-resumen")).to_be_visible()
    expect(p.locator(".enc-correos-cuenta")).to_have_text("12 correos · 8 con permiso para escribirles")
    expect(p.locator(".enc-correo")).to_have_count(0)
    expect(p.get_by_role("button", name="Copiar los correos con permiso")).to_have_count(0)
    assert "ejemplo.test" not in p.locator("#panel").inner_text()
    c.limpio(); c.cerrar()


@prueba
def encuesta_tolera_claves_ausentes(nav, base):
    api = sim.Api(datos={"admin_encuesta": {"total": 5, "terminadas": 2}}); c = Ctx(nav, base, api, 390, 844); p = a_encuesta(c)
    expect(p.locator(".enc-resumen")).to_be_visible()
    expect(p.locator(".enc-precio-fila")).to_have_count(3)
    expect(p.locator(".enc-pocas")).to_have_count(3)
    expect(p.locator(".enc-frase")).to_have_count(0)
    expect(p.locator(".enc-tenue")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def encuesta_a_390_sin_desborde(nav, base):
    for ancho, alto in ((360, 740), (390, 844), (1440, 900)):
        c = Ctx(nav, base, sim.Api(), ancho, alto); p = a_encuesta(c)
        expect(p.locator(".enc-resumen")).to_be_visible(); p.wait_for_timeout(250)
        malos = p.evaluate(DESBORDE)
        assert not malos, f"{ancho}px: {malos}"
        c.limpio(); c.cerrar()


@prueba
def copiar_para_claude_copia_el_texto_sin_datos_de_la_persona(nav, base):
    api = sim.Api()
    for f in api.datos["admin_reportes"]["filas"]:
        if f["id"] == 41:
            f["persona"] = {"id": "p1", "nombre": "Carmen Peña Ejemplo", "correo": "carmen.pena@ejemplo.test", "telefono": "809-555-0100"}
            f["nota_interna"] = None
    c = Ctx(nav, base, api, 390, 844); dar_portapapeles(c, base); p = c.entrar(); c.seccion("Reportes")
    p.locator("#panel .reporte", has_text="No me deja subir").click()
    boton = p.get_by_role("button", name="Copiar para Claude")
    expect(boton).to_be_visible()
    boton.click()
    expect(p.locator("#aviso")).to_have_text("Copiado. Pégalo en tu conversación con Claude.")
    t = p.evaluate("navigator.clipboard.readText()")
    lineas = t.split("\n")
    assert lineas[0] == "Reporte de MiSan para revisar", t
    assert lineas[1] == "Tipo: Lo escribió una persona", t
    assert lineas[2].startswith("Fecha: 13 dic 2026"), lineas[2]
    assert "4:15 p. m." in lineas[2], lineas[2]
    assert lineas[3:] == ["Momento: con sesión", "Pantalla: pagos", "Versión: 1.8.2", "Estado: Abierto",
                          "Mensaje: No me deja subir el comprobante.", "Se queda cargando.", "Detalle técnico:", "ninguno", "Nota interna: ninguna", "",
                          "Por favor: dime la causa más probable, si parece ya resuelto y qué habría que cambiar."], lineas
    for prohibido in ("Carmen", "Peña", "carmen.pena", "@ejemplo.test", "809-555"):
        assert prohibido not in t, (prohibido, t)
    assert not p.evaluate(DESBORDE)
    c.limpio(); c.cerrar()


@prueba
def copiar_para_claude_en_error_sin_sesion_con_detalle_y_sin_permiso_de_copiar(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api, 390, 844); p = c.entrar(); c.seccion("Reportes")
    p.locator("#panel .reporte", has_text="Sin sesión").click()
    p.evaluate("Object.defineProperty(navigator, 'clipboard', { value: undefined, configurable: true })")
    p.get_by_role("button", name="Copiar para Claude").click()
    caja = p.locator("#panel .reporte-ficha .copia-texto")
    expect(caja).to_be_visible()
    t = caja.input_value()
    assert "Tipo: Error que mandó la app" in t and "Momento: antes de entrar" in t and "Pantalla: entrada" in t, t
    assert "Detalle técnico:\nTypeError: no se pudo leer «codigo» de un valor vacío\n    en pedirCodigo (entrada.js:41)" in t, t
    assert "Nota interna: ninguna" in t and t.endswith("qué habría que cambiar."), t
    assert not p.evaluate(DESBORDE)
    c.limpio(); c.cerrar()


@prueba
def copiar_para_claude_tambien_para_quien_solo_mira(nav, base):
    api = sim.Api(rol="vista"); c = Ctx(nav, base, api, 1280, 800); dar_portapapeles(c, base); p = c.entrar(); c.seccion("Reportes")
    expect(p.get_by_role("button", name="Copiar para Claude")).to_be_visible()
    c.limpio(); c.cerrar()


# ---------- Errores de la app y Visitas ----------
NOTA_VISITAS = "Conteo propio, sin cookies; «personas» es aproximado."


@prueba
def errores_de_la_app_tabla_resumen_y_pila(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Errores de la app")
    expect(p.locator("#panel .resumen-periodo")).to_have_text("3 errores distintos · 17 veces en total")
    assert api.llamadas_a("admin_errores_app") == [{"p_dias": 7}]
    filas = p.locator(".t-errores .fila")
    expect(filas).to_have_count(3)
    for t in ("StateError", "0.45.2", "android", "/san", "14", "Cuentas afectadas: 3", "Primera vez", "Última vez"):
        expect(filas.first).to_contain_text(t)
    expect(p.locator(".pila").first).to_be_hidden()
    filas.first.click()
    expect(filas.first).to_have_attribute("aria-expanded", "true")
    expect(p.locator(".pila pre").first).to_contain_text("pantalla_san.dart:212")
    filas.first.click()
    expect(p.locator(".pila").first).to_be_hidden()
    for n in (1, 30):
        p.locator(".periodo button[data-dias='%d']" % n).click()
        expect(p.locator(".periodo button[aria-pressed=true]")).to_have_attribute("data-dias", str(n))
        expect(filas).to_have_count(3)
        assert api.llamadas_a("admin_errores_app")[-1] == {"p_dias": n}
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_pintan_el_texto_del_servidor_como_texto(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Errores de la app")
    fila = p.locator(".t-errores .fila").nth(2)
    expect(fila.locator(".error-mensaje")).to_have_text(sim.PWN_OP)
    fila.click()
    expect(p.locator(".pila pre").nth(2)).to_have_text(sim.PWN_OP)
    c.seccion("Visitas")
    expect(p.locator(".t-rutas")).to_contain_text(sim.PWN_OP)
    assert p.evaluate("window.__pwn") is None
    assert p.locator("#panel img, #panel script, #panel b").count() == 0
    c.limpio(); c.cerrar()


@prueba
def visitas_totales_grafica_tabla_rutas_y_origenes(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Visitas")
    d = sim.visitas_base()
    for sitio in ("portada", "app"):
        total = sum(x["visitas"] for x in d["por_dia"] if x["sitio"] == sitio)
        expect(p.locator(".cifra[data-sitio=%s] .cifra-valor" % sitio)).to_have_text(f"{total:,}")
    expect(p.locator("#panel .nota-fija")).to_have_text(NOTA_VISITAS)
    assert api.llamadas_a("admin_visitas") == [{"p_dias": 30}]
    expect(p.locator(".visitas-dia")).to_have_count(30)   # el día sin visitas también sale
    assert p.locator(".visitas-barras").get_attribute("aria-label").startswith("Visitas por día: ")
    expect(p.locator(".visitas-tabla table")).to_be_hidden()
    p.locator(".visitas-tabla summary").click()
    expect(p.locator(".visitas-tabla tbody tr")).to_have_count(30)
    expect(p.locator(".t-rutas .fila").first).to_contain_text("610")
    expect(p.locator(".t-origenes")).to_contain_text("Directo o sin dato")
    for n in (7, 90):
        p.locator(".periodo button[data-dias='%d']" % n).click()
        expect(p.locator(".visitas-dia")).to_have_count(n)
        assert api.llamadas_a("admin_visitas")[-1] == {"p_dias": n}
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_vacios(nav, base):
    api = sim.Api(datos={"admin_errores_app": {"total": 0, "filas": []}, "admin_visitas": {"por_dia": [], "rutas": [], "origenes": []}})
    c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Errores de la app")
    expect(p.locator("#panel .vacio-grande")).to_have_text("Sin errores en este periodo.")
    c.seccion("Visitas")
    expect(p.locator("#panel .vacio-grande")).to_have_text("Sin visitas en este periodo.")
    expect(p.locator("#panel .nota-fija")).to_have_text(NOTA_VISITAS)
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_sin_la_funcion_en_el_servidor(nav, base):
    api = sim.Api(faltan=("admin_errores_app", "admin_visitas")); c = Ctx(nav, base, api); p = c.entrar()
    for t in ("Errores de la app", "Visitas"):
        c.seccion(t)
        expect(p.locator("#panel .vacio-grande")).to_have_text("Todavía no disponible en este servidor.")
        expect(p.locator("#panel .error")).to_have_count(0)
    c.seccion("Resumen")
    expect(p.locator("#panel")).to_contain_text("Sanes por estado")
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_con_error_del_servidor(nav, base):
    api = sim.Api(errores={"admin_errores_app": "algo_raro", "admin_visitas": "sin_acceso"}); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Errores de la app")
    expect(p.locator("#panel .error")).to_contain_text("No se pudo completar")
    c.seccion("Visitas")
    expect(p.locator("#panel .error")).to_contain_text("No tienes permiso")
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_siguen_los_permisos_de_reportes_y_resumen(nav, base):
    permisos = dict(resumen=0, personas=1, avisos=0, reportes=1, bitacora=0, accesos=0)
    c = Ctx(nav, base, sim.Api(rol="a_medida", permisos=permisos)); p = c.entrar()
    nombres = [t.strip() for t in p.locator("#menu button[data-sec]").all_text_contents()]
    assert nombres == ["Personas y sanes", "Reportes", "Errores de la app"], nombres
    c.limpio(); c.cerrar()


@prueba
def errores_y_visitas_sin_desborde(nav, base):
    for ancho, alto in ((360, 740), (390, 844), (1024, 768), (1280, 800)):
        c = Ctx(nav, base, sim.Api(), ancho, alto); p = c.entrar()
        c.seccion("Errores de la app")
        p.locator(".t-errores .fila").nth(1).click()
        malos = p.evaluate(DESBORDE)
        assert not malos, f"errores {ancho}px: {malos}"
        c.seccion("Visitas")
        expect(p.locator(".visitas-barras")).to_be_visible()
        p.locator(".visitas-tabla summary").click()
        malos = p.evaluate(DESBORDE)
        assert not malos, f"visitas {ancho}px: {malos}"
        c.limpio(); c.cerrar()


def capturas(nav, base, carpeta):
    carpeta = Path(carpeta); carpeta.mkdir(parents=True, exist_ok=True)
    for ancho, alto, tag in ((390, 844, "390"), (1280, 800, "1280"), (1440, 900, "1440")):
        c = Ctx(nav, base, sim.Api(factores="ninguno"), ancho, alto); p = c.ir()
        expect(p.locator("#v-correo")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-01-entrada.png"))
        c.pide_codigo(); p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
        expect(p.locator("#v-mfa-alta")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-02-segundo-paso.png"), full_page=True)
        p.fill("#in-mfa-alta", CODIGO); p.click("#f-mfa-alta button[type=submit]")
        expect(p.locator("#v-app")).to_be_visible()
        nombres = [("Resumen", "03-resumen"), ("Personas y sanes", "04-personas-y-sanes"), ("Avisos", "05-avisos"),
                   ("Reportes", "06-reportes"), ("Bitácora y versiones", "07-bitacora-y-versiones"), ("¿Quién entra?", "08-accesos")]
        for t, f in nombres:
            c.seccion(t); p.wait_for_timeout(350)
            p.screenshot(path=str(carpeta / f"{tag}-{f}.png"), full_page=True)
        c.seccion("Errores de la app"); p.locator(".t-errores .fila").first.click(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-15-errores.png"), full_page=True)
        c.seccion("Visitas"); expect(p.locator(".visitas-barras")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-16-visitas.png"), full_page=True)
        c.seccion("Personas y sanes"); p.locator(".fila", has_text="Carmen").click()
        expect(p.locator(".ficha-cab h1")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-09-ficha-persona.png"), full_page=True)
        p.locator(".fila", has_text="San de los vecinos").click()
        expect(p.locator(".ficha-cab h1")).to_have_text("San de los vecinos"); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-10-ficha-san.png"), full_page=True)
        c.seccion("Personas y sanes"); p.get_by_role("tab", name="Sanes").click(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-11-sanes.png"), full_page=True)
        c.seccion("Avisos"); p.get_by_role("button", name="Pausar los envíos").click(); p.wait_for_timeout(200)
        p.screenshot(path=str(carpeta / f"{tag}-12-avisos-confirmar-pausa.png"), full_page=True)
        p.click(".confirma-no")
        c.seccion("¿Quién entra?"); p.get_by_role("button", name="Quitar acceso").click(); p.wait_for_timeout(200)
        p.screenshot(path=str(carpeta / f"{tag}-13-confirmar-quitar.png"), full_page=True)
        p.click(".confirma-no")
        c.seccion("Reportes"); p.locator("#panel .reporte", has_text="Sin sesión").click()
        p.locator("#panel .reporte-detalle summary").click(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-14-reporte-sin-sesion.png"), full_page=True)
        c.cerrar()


def main():
    cap = sys.argv[sys.argv.index("--capturas") + 1] if "--capturas" in sys.argv else None
    srv, base = levantar("pruebas")
    srv2, base_real = levantar("piloto")
    ok = fallos = 0
    with sync_playwright() as pw:
        nav = pw.chromium.launch()
        if cap:
            capturas(nav, base, cap)
            print("Capturas en", cap)
        else:
            for t in TESTS:
                destino = base_real if "real" in t.__name__ else base
                try:
                    t(nav, destino); ok += 1; print("  ok    ", t.__name__)
                except Exception:
                    fallos += 1; print("  FALLA ", t.__name__); traceback.print_exc(limit=3)
        nav.close()
    if not cap:
        print(f"\n{ok} de {ok + fallos} pruebas pasaron")
        sys.exit(1 if fallos else 0)


if __name__ == "__main__":
    main()
