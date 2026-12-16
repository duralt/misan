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
        self.page.locator("#menu button", has_text=titulo).first.click()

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
    expect(p.locator("#menu button")).to_have_count(6)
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
    expect(pan.locator(".etiqueta", has_text="Bien")).to_be_visible()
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
    expect(p.locator("#panel .etiqueta", has_text="Plus").first).to_be_visible()
    c.limpio(); c.cerrar()


@prueba
def plus_con_confirmacion(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Personas y sanes")
    p.get_by_role("tab", name="Sanes").click()
    p.locator(".fila", has_text="San de los vecinos").click()
    p.get_by_role("button", name="Quitar Plus").click()
    expect(p.locator("#dlg")).to_be_visible()
    p.click("#dlg-no")
    assert not api.llamadas_a("admin_san_plus"), "cancelar no debe cambiar nada"
    p.get_by_role("button", name="Quitar Plus").click()
    p.click("#dlg-si")
    expect(p.locator("#aviso")).to_contain_text("Plus quitado")
    assert api.llamadas_a("admin_san_plus") == [{"p_id": "s1", "p_activo": False}]
    p.fill("#plus-hasta", "2027-06-30")
    p.get_by_role("button", name="Cambiar fecha de Plus").click()
    p.click("#dlg-si")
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
    expect(p.locator(".reporte textarea").nth(1)).to_have_value("Revisar con la organizadora.")
    art = p.locator(".reporte").first
    art.locator("select").select_option("resuelto")
    art.locator("textarea").fill("Se arregló en la 1.8.3")
    art.get_by_role("button", name="Guardar").click()
    expect(p.locator("#aviso")).to_contain_text("Reporte actualizado")
    assert api.llamadas_a("admin_reporte_marcar") == [{"p_id": 41, "p_estado": "resuelto", "p_nota": "Se arregló en la 1.8.3"}]
    c.limpio(); c.cerrar()


@prueba
def bitacora_y_versiones(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Bitácora y versiones")
    expect(p.locator("#panel")).to_contain_text("Cambió el Plus de un san")
    p.locator("summary", has_text="Ver detalle").click()
    expect(p.locator("#panel pre")).to_contain_text("2027-03-01")
    p.get_by_role("tab", name="Versiones").click()
    expect(p.locator("#panel")).to_contain_text("back_office")
    expect(p.locator("#panel")).to_contain_text("5566778")
    c.limpio(); c.cerrar()


@prueba
def accesos_alta_a_medida_y_quitar(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Quién entra")
    expect(p.locator("#panel")).to_contain_text("Ana Soporte Ejemplo")
    p.fill("#panel input[type=email]", "nueva@ejemplo.test")
    p.locator("#panel select[aria-label=Rol]").select_option("a_medida")
    p.locator("#nivel-reportes").select_option("2")
    p.locator("#nivel-resumen").select_option("1")
    p.get_by_role("button", name="Dar acceso", exact=True).click()
    p.click("#dlg-si")
    expect(p.locator("#aviso")).to_contain_text("Acceso dado")
    llam = api.llamadas_a("admin_acceso_poner")[0]
    assert llam["p_rol"] == "a_medida" and llam["p_permisos"] == {"resumen": 1, "personas": 0, "avisos": 0, "reportes": 2, "bitacora": 0, "accesos": 0}, llam
    p.get_by_role("button", name="Quitar acceso").nth(1).click()
    p.click("#dlg-no")
    assert not api.llamadas_a("admin_acceso_quitar")
    p.get_by_role("button", name="Quitar acceso").nth(1).click()
    p.click("#dlg-si")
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
    c.seccion("Quién entra")
    p.get_by_role("button", name="Quitar acceso").first.click(); p.click("#dlg-si")
    expect(p.locator("#aviso")).to_contain_text("al menos un dueño")
    p.fill("#panel input[type=email]", "x@ejemplo.test")
    p.get_by_role("button", name="Dar acceso", exact=True).click(); p.click("#dlg-si")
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
    nombres = [t.strip() for t in p.locator("#menu button").all_text_contents()]
    assert "Quién entra" not in nombres and len(nombres) == 5, nombres
    c.seccion("Personas y sanes"); p.get_by_role("tab", name="Sanes").click()
    p.locator(".fila", has_text="San de los vecinos").click()
    expect(p.locator("#panel")).to_contain_text("Fechas de entrega")
    for t in ("Quitar Plus", "Activar Plus", "Cambiar fecha de Plus"):
        expect(p.get_by_role("button", name=t)).to_have_count(0)
    c.seccion("Reportes")
    expect(p.locator("#panel")).to_contain_text("No me deja subir")
    expect(p.locator("#panel")).to_contain_text("Nota interna: Revisar con la organizadora.")
    expect(p.get_by_role("button", name="Guardar")).to_have_count(0)
    expect(p.locator(".reporte textarea")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def soporte_no_ve_avisos_ni_bitacora(nav, base):
    api = sim.Api(rol="soporte"); c = Ctx(nav, base, api); p = c.entrar()
    nombres = [t.strip() for t in p.locator("#menu button").all_text_contents()]
    assert nombres == ["Resumen", "Personas y sanes", "Reportes"], nombres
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
    assert p.evaluate("window.__pwn") is None, "se ejecutó código del reporte"
    assert p.locator(".reporte img, .reporte script, .reporte b").count() == 0, "se creó HTML a partir de un dato"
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
def etiqueta_real_en_entorno_piloto(nav, base_real):
    c = Ctx(nav, base_real, sim.Api()); p = c.ir()
    expect(p.locator("#entorno")).to_have_text("REAL")
    c.limpio(); c.cerrar()


@prueba
def sin_politica_violada_en_todo_el_recorrido(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar()
    for t in ("Resumen", "Personas y sanes", "Avisos", "Reportes", "Bitácora y versiones", "Quién entra"):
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
    c.seccion("Quién entra")
    expect(p.locator("#panel")).to_contain_text("Ana Soporte Ejemplo")
    expect(p.get_by_role("button", name="Quitar acceso")).to_have_count(0)
    expect(p.get_by_role("button", name="Dar acceso")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def no_dueno_con_accesos_en_dos_tampoco_ve_controles(nav, base):
    perm = dict(resumen=1, personas=1, avisos=1, reportes=1, bitacora=1, accesos=2)
    api = sim.Api(rol="administrador", permisos=perm); c = Ctx(nav, base, api); p = c.entrar()
    c.seccion("Quién entra")
    expect(p.get_by_role("button", name="Quitar acceso")).to_have_count(0)
    expect(p.get_by_role("button", name="Dar acceso")).to_have_count(0)
    c.limpio(); c.cerrar()


@prueba
def editor_a_medida_no_ofrece_control_en_accesos(nav, base):
    c = Ctx(nav, base, sim.Api()); p = c.entrar()
    c.seccion("Quién entra")
    p.locator("#panel select[aria-label=Rol]").select_option("a_medida")
    assert p.locator("#nivel-accesos option").all_text_contents() == ["Sin acceso", "Solo vista"]
    assert p.locator("#nivel-reportes option").count() == 3
    c.limpio(); c.cerrar()


def wa_datos(**cambios):
    d = sim.datos_base()["admin_avisos"]
    wa = d["ajustes"]["whatsapp"]
    for k, v in cambios.items():
        wa[k] = v
    return {"admin_avisos": d}


@prueba
def whatsapp_etiquetas_de_estado(nav, base):
    for cambios, texto in (({"numero_publico": None}, "Falta el número de MiSan"), ({"pausado": True}, "En pausa"), ({}, "Encendido")):
        c = Ctx(nav, base, sim.Api(datos=wa_datos(**cambios))); p = c.entrar()
        c.seccion("Avisos")
        expect(p.locator("#panel .etiqueta", has_text=texto).first).to_be_visible()
        if texto == "Encendido":
            expect(p.locator("#panel")).to_contain_text("41 enviados · 3 en cola · 2 omitidos · 1 fallido")
            expect(p.locator("#panel")).to_contain_text("12 personas tienen WhatsApp conectado")
        c.limpio(); c.cerrar()
    c = Ctx(nav, base, sim.Api(datos=wa_datos(vinculados=1))); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator("#panel")).to_contain_text("1 persona tiene WhatsApp conectado")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_plantillas_con_cada_estado(nav, base):
    pl = [{"nombre": "recordatorio_pago", "estado": "approved"}, {"nombre": "te_toca_cobrar", "estado": "pending"},
          {"nombre": "pago_confirmado", "estado": "paused"}, {"nombre": "pago_avisado", "estado": "disabled"},
          {"nombre": "pago_avisado_org", "estado": "approved"}]
    c = Ctx(nav, base, sim.Api(datos=wa_datos(plantillas=pl))); p = c.entrar(); c.seccion("Avisos")
    for nombre, estado in (("Recordatorio de pago", "Aprobada"), ("Te toca cobrar", "En revisión"), ("Pago confirmado", "Pausada por Meta"), ("Pago avisado", "Desactivada"),
                           ("Pago avisado (a quien organiza)", "Aprobada")):
        expect(p.locator("#panel .fila", has_text=nombre).locator(".etiqueta", has_text=estado)).to_be_visible()
    c.limpio(); c.cerrar()
    pl = [{"nombre": "recordatorio_pago", "estado": "rejected"}, {"nombre": "te_toca_cobrar", "estado": None},
          {"nombre": "pago_confirmado", "estado": "in_appeal"}, {"nombre": "pago_avisado", "estado": "approved"}]
    c = Ctx(nav, base, sim.Api(datos=wa_datos(plantillas=pl))); p = c.entrar(); c.seccion("Avisos")
    expect(p.locator("#panel .fila", has_text="Recordatorio de pago").locator(".etiqueta", has_text="Rechazada")).to_be_visible()
    expect(p.locator("#panel .fila", has_text="Te toca cobrar").locator(".etiqueta", has_text="Sin registrar en Meta")).to_be_visible()
    expect(p.locator("#panel .fila", has_text="Pago confirmado").locator(".etiqueta", has_text="in_appeal")).to_be_visible()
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
    expect(p.locator("#panel")).to_contain_text("Lo que lleve más de 18 horas en cola ya no se envía.")
    p.get_by_role("button", name="No", exact=True).click()
    assert not api.llamadas_a("admin_avisos_guardar"), "«No» no debe llamar nada"
    p.get_by_role("button", name="Pausar los envíos").click()
    p.get_by_role("button", name="Sí, pausar").click()
    expect(p.locator("#panel .etiqueta", has_text="En pausa").first).to_be_visible()
    assert api.llamadas_a("admin_avisos_guardar") == [{"p_clave": "wa_pausado", "p_valor": "si"}]
    p.get_by_role("button", name="Reanudar los envíos").click()
    expect(p.locator("#panel .etiqueta", has_text="Encendido").first).to_be_visible()
    assert api.llamadas_a("admin_avisos_guardar")[-1] == {"p_clave": "wa_pausado", "p_valor": "no"}
    c.limpio(); c.cerrar()


def _boton_limites(p):
    return p.get_by_role("button", name="Guardar cambios")


@prueba
def whatsapp_limites_un_solo_boton_deshabilitado_al_inicio(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    expect(p.get_by_role("button", name="Guardar", exact=True)).to_have_count(0)
    expect(_boton_limites(p)).to_have_count(1)
    expect(_boton_limites(p)).to_be_disabled()
    expect(p.locator("#panel")).to_contain_text("Entre 1 y 2000.")
    expect(p.locator("#panel")).to_contain_text("Quien cobra recibe un aviso por cada pago: en un san de 27 personas, hasta 26 en un día.")
    expect(p.get_by_label("Tope por persona al día")).to_have_attribute("max", "100")
    assert _boton_limites(p).bounding_box()["height"] >= 44
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_habilita_y_deshabilita_al_devolver_el_valor(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    for etiqueta, nuevo, original in (("Tope de mensajes al día", "301", "300"), ("Tope por persona al día", "4", "3"),
                                      ("Número de WhatsApp de MiSan", "18095550999", "18095550123"), ("Gratis para todos hasta", "2027-03-15", "2027-01-31")):
        p.get_by_label(etiqueta).fill(nuevo)
        expect(_boton_limites(p)).to_be_enabled()
        p.get_by_label(etiqueta).fill(original)
        expect(_boton_limites(p)).to_be_disabled()
    assert not api.llamadas_a("admin_avisos_guardar_varios")
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_dos_cambios_una_sola_peticion(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    antes = len(api.llamadas_a("admin_avisos"))
    p.get_by_label("Tope de mensajes al día").fill("500")
    p.get_by_label("Gratis para todos hasta").fill("2027-03-15")
    _boton_limites(p).click()
    expect(p.locator("#panel .nota")).to_have_text("Límites guardados.")
    assert api.llamadas_a("admin_avisos_guardar_varios") == [{"p_cambios": {"wa_tope_diario": "500", "wa_gratis_hasta": "2027-03-15"}}], api.llamadas_a("admin_avisos_guardar_varios")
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
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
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
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    campo = p.get_by_label("Gratis para todos hasta")
    campo.fill("")
    _boton_limites(p).click()
    expect(p.locator(".wa-campo", has=campo).locator(".error")).to_have_text("Elige una fecha.")
    expect(campo).to_have_attribute("aria-invalid", "true")
    assert not api.llamadas_a("admin_avisos_guardar_varios"), "fecha vacía no debe hacer petición"
    c.limpio(); c.cerrar()


@prueba
def whatsapp_limites_foco_en_el_primer_campo_con_error(nav, base):
    api = sim.Api(); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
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
    api = sim.Api(errores={"admin_avisos_guardar_varios": "dato_invalido"}); c = Ctx(nav, base, api); p = c.entrar(); c.seccion("Avisos")
    p.get_by_label("Tope por persona al día").fill("99")
    p.get_by_label("Tope de mensajes al día").fill("450")
    _boton_limites(p).click()
    expect(p.locator("#panel .error").first).to_be_visible()
    expect(p.locator("#panel")).to_contain_text("Ese valor no sirve.")
    expect(p.get_by_label("Tope por persona al día")).to_have_value("99")
    expect(p.get_by_label("Tope de mensajes al día")).to_have_value("450")
    expect(_boton_limites(p)).to_be_enabled()
    expect(_boton_limites(p)).to_have_text("Guardar cambios")
    assert len(api.llamadas_a("admin_avisos_guardar_varios")) == 1
    c.limpio(); c.cerrar()


# ---------- Capturas ----------
def capturas(nav, base, carpeta):
    carpeta = Path(carpeta); carpeta.mkdir(parents=True, exist_ok=True)
    for ancho, alto, tag in ((390, 844, "390"), (1280, 800, "1280")):
        c = Ctx(nav, base, sim.Api(factores="ninguno"), ancho, alto); p = c.ir()
        expect(p.locator("#v-correo")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-01-entrada.png"))
        c.pide_codigo(); p.fill("#in-codigo", CODIGO); p.click("#f-codigo button[type=submit]")
        expect(p.locator("#v-mfa-alta")).to_be_visible(); p.wait_for_timeout(300)
        p.screenshot(path=str(carpeta / f"{tag}-02-segundo-paso.png"), full_page=True)
        p.fill("#in-mfa-alta", CODIGO); p.click("#f-mfa-alta button[type=submit]")
        expect(p.locator("#v-app")).to_be_visible()
        nombres = [("Resumen", "03-resumen"), ("Personas y sanes", "04-personas-y-sanes"), ("Avisos", "05-avisos"),
                   ("Reportes", "06-reportes"), ("Bitácora y versiones", "07-bitacora-y-versiones"), ("Quién entra", "08-accesos")]
        for t, f in nombres:
            c.seccion(t); p.wait_for_timeout(350)
            p.screenshot(path=str(carpeta / f"{tag}-{f}.png"), full_page=True)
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
