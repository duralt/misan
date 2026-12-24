"""API simulada (auth + rpc) con datos INVENTADOS. Se conecta a una página de Playwright con page.route."""
import base64
import json
import random
import re
import time

ROLES = {
    "dueno": dict(resumen=2, personas=2, avisos=2, reportes=2, bitacora=2, accesos=2),
    "vista": dict(resumen=1, personas=1, avisos=1, reportes=1, bitacora=1, accesos=0),
    "soporte": dict(resumen=1, personas=1, avisos=0, reportes=2, bitacora=0, accesos=0),
}
UID = "11111111-1111-4111-8111-111111111111"
CORREO = "dueno@ejemplo.test"


def b64(d):
    return base64.urlsafe_b64encode(json.dumps(d).encode()).decode().rstrip("=")


def jwt(aal):
    exp = int(time.time()) + 3600
    return f"{b64({'alg': 'HS256', 'typ': 'JWT'})}.{b64({'sub': UID, 'aud': 'authenticated', 'role': 'authenticated', 'aal': aal, 'exp': exp, 'email': CORREO})}.firma"


def qr_falso():
    """Dibujo SVG con aspecto de QR (no es un QR real; solo para pruebas y capturas)."""
    r = random.Random(7)
    n, cel = 25, 6
    rects = []

    def ojo(x, y):
        rects.append(f'<rect x="{x*cel}" y="{y*cel}" width="{7*cel}" height="{7*cel}" fill="#000"/>')
        rects.append(f'<rect x="{(x+1)*cel}" y="{(y+1)*cel}" width="{5*cel}" height="{5*cel}" fill="#fff"/>')
        rects.append(f'<rect x="{(x+2)*cel}" y="{(y+2)*cel}" width="{3*cel}" height="{3*cel}" fill="#000"/>')

    for y in range(n):
        for x in range(n):
            if (x < 8 and y < 8) or (x > n - 9 and y < 8) or (x < 8 and y > n - 9):
                continue
            if r.random() < .5:
                rects.append(f'<rect x="{x*cel}" y="{y*cel}" width="{cel}" height="{cel}" fill="#000"/>')
    ojo(0, 0); ojo(n - 7, 0); ojo(0, n - 7)
    w = n * cel
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {w}"><rect width="{w}" height="{w}" fill="#fff"/>{"".join(rects)}</svg>'
    return svg  # el servidor real devuelve el SVG crudo; supabase-js le antepone «data:image/svg+xml;utf-8,»


PWN_OP = '<script>window.__pwn=1</script><img src=x onerror="window.__pwn=2"> y <b>negrita</b>'


def _hace(segundos):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - segundos))


def opiniones_base():
    """12 opiniones inventadas (2 de cuentas de prueba), de la más nueva a la más vieja."""
    d = 86400
    return [
        {"id": "o01", "creado": _hace(2 * 3600), "puntaje": 5, "comentario": "Muy fácil de usar, el san quedó claro desde el primer día.", "momento": "tras_pagar", "version": "0.38.1", "persona": {"id": "p1", "nombre": "Carmen Peña Ejemplo"}, "de_prueba": False},
        {"id": "o02", "creado": _hace(d + 3600), "puntaje": 4, "comentario": None, "momento": "tras_pagar", "version": "0.38.1", "persona": {"id": "p2", "nombre": "Luis Mota Prueba"}, "de_prueba": False},
        {"id": "o03", "creado": _hace(2 * d), "puntaje": 5, "comentario": "Me gustó.", "momento": None, "version": None, "persona": {"id": "p3", "nombre": None}, "de_prueba": False},
        {"id": "o04", "creado": _hace(3 * d), "puntaje": 5, "comentario": PWN_OP, "momento": "tras_pagar", "version": "0.37.0", "persona": {"id": "p4", "nombre": "Rosa Ejemplo"}, "de_prueba": False},
        {"id": "o05", "creado": _hace(5 * d), "puntaje": 5, "comentario": "Todo bien, solo que tarda un poco en abrir.", "momento": "tras_pagar", "version": "0.37.0", "persona": {"id": "p5", "nombre": "Mario Inventado"}, "de_prueba": False},
        {"id": "o06", "creado": _hace(9 * d), "puntaje": 3, "comentario": "Regular. Me costó encontrar dónde subir el comprobante.", "momento": None, "version": "0.36.2", "persona": {"id": "p6", "nombre": "Ana Falsa Ejemplo"}, "de_prueba": False},
        {"id": "o07", "creado": _hace(12 * d), "puntaje": 4, "comentario": "Bien.", "momento": "tras_pagar", "version": "0.36.2", "persona": {"id": "p7", "nombre": "Pedro Muestra"}, "de_prueba": False},
        {"id": "o08", "creado": _hace(15 * d), "puntaje": 4, "comentario": None, "momento": None, "version": None, "persona": {"id": "p8", "nombre": "Julia Dato"}, "de_prueba": False},
        {"id": "o09", "creado": _hace(20 * d), "puntaje": 2, "comentario": "No me llegó el aviso del pago.", "momento": "tras_pagar", "version": "0.35.0", "persona": {"id": "p9", "nombre": "Tomás Ficticio"}, "de_prueba": False},
        {"id": "o10", "creado": _hace(25 * d), "puntaje": 5, "comentario": "Excelente.", "momento": "tras_pagar", "version": "0.35.0", "persona": {"id": "p10", "nombre": "Elena Simulada"}, "de_prueba": False},
        {"id": "o11", "creado": _hace(4 * 3600), "puntaje": 1, "comentario": "Cuenta de prueba, ignorar.", "momento": None, "version": "0.38.1", "persona": {"id": "p11", "nombre": "Cuenta QA Uno"}, "de_prueba": True},
        {"id": "o12", "creado": _hace(6 * d), "puntaje": 2, "comentario": None, "momento": None, "version": None, "persona": {"id": "p12", "nombre": None}, "de_prueba": True},
    ]


def opiniones_resumen(filas):
    por = {str(n): sum(1 for f in filas if f["puntaje"] == n) for n in range(1, 6)}
    corte = time.time() - 7 * 86400
    ult = sum(1 for f in filas if time.mktime(time.strptime(f["creado"], "%Y-%m-%dT%H:%M:%SZ")) - time.timezone >= corte)
    prom = round(sum(f["puntaje"] for f in filas) / len(filas), 2) if filas else None
    return por, ult, prom


def encuesta_base():
    """Resultado inventado de admin_encuesta: 40 respuestas, un precio con pocas respuestas, notas y correos de ejemplo."""
    return {
        "total": 40, "terminadas": 30, "con_correo": 12, "con_permiso": 8, "ultimos_7_dias": 14, "repetidas_quitadas": 3, "de_prueba": 2,
        "filtro": {"solo_confirmadas": False, "grupo": "todos", "con_prueba": False},
        "origenes": {"whatsapp": 22, "instagram": 9, "(sin origen)": 6, "amigo_ejemplo": 3},
        "por_dia": [{"dia": f"2026-12-{d:02d}", "n": n} for d, n in zip(range(8, 21), [1, 0, 3, 2, 5, 4, 0, 6, 2, 1, 7, 4, 5])],
        "preguntas": {
            "p1": {"organizo": 12, "participo": 9, "ambos": 5, "nunca_si": 3, "nunca_tal_vez": 1, "nunca_no": 0, "nunca": 2, "raro_codigo": 1},
            "p2": {"1-5": 4, "6-10": 14, "11-15": 6, "16-20": 3, "21+": 1},
            "p3": {"semanal": 5, "quincenal": 16, "mensual": 6, "otra": 1},
            "p4": {"-1000": 2, "1000-2999": 9, "3000-5999": 10, "6000-9999": 4, "10000+": 3},
            "p5": {"pesos": 24, "dolares": 1, "ambas": 3},
            "p6": {"-3m": 3, "3-6m": 7, "7-12m": 12, "12m+": 6},
            "p7": {"1": 10, "2": 9, "3+": 4, "seguido": 5},
            "p8": {"libreta": 10, "excel": 4, "whatsapp": 12, "memoria": 5, "app": 1, "otro": 1},
            "p9": {"atrasos": 17, "fechas": 9, "cuadre": 11, "confianza": 6, "nada": 1},
            "p10": {"si": 3, "no": 20, "a_veces": 4, "no_se": 3},
            "p12": {"iphone": 12, "android": 17, "otro": 1},
        },
        "precio": {"99": {"si": 0, "tal_vez": 0, "no": 0, "total": 0},
                   "125": {"si": 5, "tal_vez": 4, "no": 5, "total": 14},
                   "150": {"si": 6, "tal_vez": 4, "no": 4, "total": 14},
                   "199": {"si": 2, "tal_vez": 3, "no": 3, "total": 8}},
        "cruce_personas_frecuencia": {"1-5|semanal": 1, "1-5|quincenal": 2, "6-10|semanal": 2, "6-10|quincenal": 9, "6-10|mensual": 3,
                                      "11-15|quincenal": 4, "11-15|mensual": 2, "16-20|mensual": 1, "16-20|otra": 1, "21+|quincenal": 1},
        "notas": [{"creada": _hace(5 * 86400), "nota": "Me gustaría que avisara cuando alguien no pague."},
                  {"creada": _hace(3600), "nota": PWN_OP},
                  {"creada": _hace(2 * 86400), "nota": "Uso un cuaderno y se me pierden las fechas.\nSegunda línea de ejemplo."}],
        "correos": [{"correo": "ana.ejemplo@ejemplo.test", "permiso": True, "creada": _hace(3600)},
                    {"correo": "luis.muestra@ejemplo.test", "permiso": False, "creada": _hace(86400)},
                    {"correo": "rosa.inventada@ejemplo.test", "permiso": True, "creada": _hace(3 * 86400)}],
    }


def visitas_base():
    """Visitas inventadas: 30 días hasta hoy; un día sin ninguna."""
    dias = []
    for i in range(30):
        if i == 4:
            continue
        dia = time.strftime("%Y-%m-%d", time.localtime(time.time() - i * 86400))
        dias.append({"dia": dia, "sitio": "portada", "visitas": 20 + (i * 7) % 23, "personas": 12 + (i * 5) % 11})
        dias.append({"dia": dia, "sitio": "app", "visitas": 5 + (i * 3) % 13, "personas": 3 + i % 4})
    return {"desde": "2026-11-25", "hasta": "2026-12-24", "por_dia": dias,
            "rutas": [{"sitio": "portada", "ruta": "/", "visitas": 610}, {"sitio": "app", "ruta": "/entrar", "visitas": 180},
                      {"sitio": "portada", "ruta": "/encuesta", "visitas": 95}, {"sitio": "portada", "ruta": PWN_OP, "visitas": 2}],
            "origenes": [{"origen": "whatsapp", "visitas": 320}, {"origen": "", "visitas": 250}, {"origen": "instagram.com", "visitas": 90}]}


def datos_base():
    t = "2026-12-1"
    return {
        "admin_resumen": {
            "personas": {"total": 128, "nuevas_7d": 9},
            "sanes": {"activo": 14, "en_formacion": 5, "cerrado": 3},
            "pagos": {"confirmados_7d": 41, "confirmados_30d": 163, "esperando_revision": 4,
                      "confirmados_por_dia": [{"dia": f"2026-11-{19 + i:02d}" if i < 12 else f"2026-12-{i - 11:02d}", "n": (i * 7) % 9} for i in range(30)]},
            "reportes": {"abiertos": 2, "mas_viejo": _hace(6 * 86400)},
            "avisos": {"pendientes": 6, "enviados_24h": 52, "fallidos_24h": 2, "pausado": False, "pausado_desde": None, "pausado_por": None},
            "salud": {"estado": "bien", "cuando": _hace(15 * 60), "vencida": False},
            "versiones": [
                {"pieza": "app", "version": "1.8.2", "sha": "a1b2c3d4e5f60718", "cuando": "2026-12-13T21:10:00Z"},
                {"pieza": "portada", "version": "1.3.0", "sha": "0f9e8d7c6b5a4321", "cuando": "2026-12-12T18:02:00Z"},
                {"pieza": "base", "version": "20261214180000", "sha": "77aa88bb99cc00dd", "cuando": "2026-12-14T18:30:00Z"},
            ],
        },
        "admin_personas": {"total": 2, "filas": [
            {"id": "p1", "nombre": "Carmen Peña Ejemplo", "correo": "c•••@ejemplo.test", "sanes": 2, "organiza": 1, "desde": "2026-10-03T14:00:00Z", "de_prueba": False},
            {"id": "p2", "nombre": "Luis Mota Prueba", "correo": "l•••@ejemplo.test", "sanes": 1, "organiza": 0, "desde": "2026-11-20T09:30:00Z", "de_prueba": True},
        ]},
        "admin_persona": {"id": "p1", "nombre": "Carmen Peña Ejemplo", "correo": "carmen.pena@ejemplo.test", "telefono": "809-555-0100",
                          "desde": "2026-10-03T14:00:00Z", "acceso": None, "whatsapp": True,
                          "reportes": [{"id": 41, "creado": "2026-12-13T20:15:00Z", "texto": "No me deja subir el comprobante.", "estado": "abierto", "origen": "persona"}],
                          "fallos": [{"id": 9, "canal": "push", "plantilla": "recordatorio_pago", "error": "Dispositivo no registrado", "creado": _hace(3 * 3600)}],
                          "sanes": [{"id": "s1", "nombre": "San de los vecinos", "estado": "activo", "papel": "organiza"},
                                    {"id": "s2", "nombre": "San del colmado", "estado": "en_formacion", "papel": "participa"}]},
        "admin_sanes": {"total": 4, "filas": [
            {"id": "s1", "nombre": "San de los vecinos", "estado": "activo", "organiza": "Carmen Peña Ejemplo", "miembros": 10, "cuota": 1500, "moneda": "DOP", "proxima_fecha": "2026-12-20", "plus": True},
            {"id": "s2", "nombre": "San del colmado", "estado": "en_formacion", "organiza": "Rosa Gil Ejemplo", "miembros": 4, "cuota": 500, "proxima_fecha": None, "plus": False},
            {"id": "s3", "nombre": "San de los primos", "estado": "activo", "organiza": "Luis Mota Prueba", "miembros": 6, "cuota": 2000, "moneda": "USD", "proxima_fecha": "2026-12-28", "plus": False},
            {"id": "s4", "nombre": "San de la oficina", "estado": "activo", "organiza": "Ana Falsa Ejemplo", "miembros": 5, "cuota": 100, "moneda": "USD", "proxima_fecha": "2026-12-30", "plus": False},
        ]},
        "admin_san": {"id": "s1", "nombre": "San de los vecinos", "estado": "activo", "organiza": {"id": "p1", "nombre": "Carmen Peña Ejemplo"},
                      "cuota": 1500, "moneda": "DOP", "miembros": [{"persona_id": "p1", "nombre": "Carmen Peña Ejemplo", "numeros": 2}, {"persona_id": "p2", "nombre": "Luis Mota Prueba", "numeros": 1}],
                      "fechas": [{"n": 1, "fecha": "2026-11-20", "entregada": True, "pagos": {"confirmados": 10, "esperando": 0, "pendientes": 0}},
                                 {"n": 2, "fecha": "2026-12-20", "entregada": False, "pagos": {"confirmados": 7, "esperando": 2, "pendientes": 1}}],
                      "plus": {"activo": True, "hasta": "2027-03-01"}},
        "admin_san_plus": None,
        "admin_reportes": {"total": 7, "filas": [
            {"id": 41, "creado": "2026-12-13T20:15:00Z", "texto": "No me deja subir el comprobante.\nSe queda cargando.", "pantalla": "pagos", "version": "1.8.2",
             "estado": "abierto", "nota_interna": None, "persona": {"id": "p1", "nombre": "Carmen Peña Ejemplo"}, "de_prueba": False},
            {"id": 40, "creado": "2026-12-12T11:00:00Z", "texto": "Falta mi número en el san.", "pantalla": "san", "version": "1.8.1",
             "estado": "abierto", "nota_interna": "Revisar con la organizadora.", "persona": {"id": "p2", "nombre": "Luis Mota Prueba"}, "de_prueba": True,
             "origen": "persona", "detalle": None},
            {"id": 38, "creado": "2026-12-11T13:40:00Z", "texto": "(antes de entrar)", "pantalla": "entrada", "version": "1.8.2",
             "estado": "abierto", "nota_interna": None, "persona": {"id": None, "nombre": None}, "de_prueba": False, "origen": "error",
             "detalle": "TypeError: no se pudo leer «codigo» de un valor vacío\n    en pedirCodigo (entrada.js:41)\n    en enviar (entrada.js:88)\n<b>sin negrita</b> " + "x" * 300},
            {"id": 39, "creado": "2026-12-10T15:20:00Z", "texto": "No me llegó el código al correo.", "pantalla": "entrada", "version": "1.8.1",
             "estado": "resuelto", "nota_interna": "Se reenvió.", "persona": {"id": "p1", "nombre": "Carmen Peña Ejemplo"}, "de_prueba": False},
            {"id": 36, "creado": "2026-12-09T10:00:00Z", "texto": "(antes de entrar)", "pantalla": "entrada", "version": "1.8.1", "estado": "visto", "nota_interna": None,
             "persona": {"id": "p1", "nombre": "Carmen Peña Ejemplo"}, "de_prueba": False, "origen": "error", "detalle": "mensaje: Failed to fetch\n    en pedirCodigo"},
            {"id": 35, "creado": "2026-12-08T10:00:00Z", "texto": "(antes de entrar)", "pantalla": "entrada", "version": "1.8.1", "estado": "visto", "nota_interna": None,
             "persona": {"id": "p3", "nombre": "Rosa Ejemplo"}, "de_prueba": False, "origen": "error", "detalle": "mensaje: Failed to fetch\n    en pedirCodigo"},
            {"id": 34, "creado": "2026-12-07T10:00:00Z", "texto": "Prueba mía, no es nada.", "pantalla": "san", "version": "1.8.0", "estado": "descartado", "nota_interna": None,
             "persona": {"id": "p3", "nombre": "Rosa Ejemplo"}, "de_prueba": False, "origen": "persona", "detalle": None},
        ]},
        "admin_reporte_marcar": None,
        "admin_opiniones": {"filas": opiniones_base()},
        "admin_encuesta": encuesta_base(),
        "admin_errores_app": {"total": 3, "filas": [
            {"mensaje": "StateError: no hay ningún elemento", "pila": "#0      List.first (dart:core)\n#1      PantallaSan.build (pantalla_san.dart:212)\n#2      StatelessElement.build", "version": "0.45.2",
             "plataforma": "android", "ruta": "/san", "veces": 14, "personas": 3, "primera": _hace(3 * 86400), "ultima": _hace(2 * 3600)},
            {"mensaje": "TypeError: null is not a subtype of type String " + "x" * 160, "pila": "at pagar (main.dart.js:1:%s)" % ("9" * 200), "version": "0.45.1",
             "plataforma": "web", "ruta": "/pagos/confirmar", "veces": 2, "personas": 0, "primera": _hace(5 * 86400), "ultima": _hace(86400)},
            {"mensaje": PWN_OP, "pila": PWN_OP, "version": "0.45.0", "plataforma": "web", "ruta": "/", "veces": 1, "personas": 1,
             "primera": _hace(6 * 86400), "ultima": _hace(6 * 86400)},
        ]},
        "admin_visitas": visitas_base(),
        "admin_avisos": {"por_canal": [
            {"canal": "correo", "pendientes": 4, "enviados_24h": 40, "fallidos_24h": 0},
            {"canal": "push", "pendientes": 2, "enviados_24h": 12, "fallidos_24h": 2}],
            "ultimos_fallos": [{"id": 9, "canal": "push", "plantilla": "recordatorio_pago", "error": "Dispositivo no registrado", "creado": _hace(3 * 3600), "persona_id": "p1", "persona_nombre": "Carmen Peña Ejemplo"},
                               {"id": 8, "canal": "push", "plantilla": "te_toca_cobrar", "error": "Dispositivo no registrado", "creado": _hace(3 * 86400), "persona_id": None, "persona_nombre": None}],
            "ajustes": {"whatsapp": {
                "pausado": False, "numero_publico": "18095550123", "tope_diario": 300, "tope_destino": 3, "gratis_hasta": "2027-01-31",
                "plantillas": [{"nombre": "recordatorio_pago", "estado": "approved"}, {"nombre": "te_toca_cobrar", "estado": "pending"},
                               {"nombre": "pago_confirmado", "estado": "rejected"}, {"nombre": "pago_avisado", "estado": None}],
                "vinculados": 12, "ultimas_24h": {"enviados": 41, "pendientes": 3, "omitidos": 2, "fallidos": 1},
                "pausado_desde": None, "pausado_por": None, "omitidos_motivos": {"vencido": 1, "tope_destino": 1},
                "san_mayor": {"nombre": "San de los vecinos", "miembros": 10}, "sanes_sin_plus": 1}}},
        "admin_wa_consumo": {"mes": "2026-12", "recibidos": 42, "enviados": 118, "gratis": 61, "con_costo": 57, "costo": 1.36, "moneda": "USD",
                             "por_dia": [{"dia": f"2026-12-{d:02d}", "enviados": n} for d, n in enumerate([4, 6, 5, 8, 9, 3, 2, 7, 8, 6, 9, 10, 4, 3, 8, 11, 7, 8], 1)],
                             "limite": "TIER_250", "calidad": "GREEN", "actualizado": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 12 * 60))},
        "admin_bitacora": {"total": 4, "filas": [
            {"id": 4, "cuando": "2026-12-14T16:30:00Z", "quien_nombre": "Dueño Ejemplo", "accion": "avisos_guardar", "seccion": "avisos", "objetivo": "wa_pausado", "objetivo_nombre": None, "datos": {"antes": "no", "despues": "si"}},
            {"id": 3, "cuando": "2026-12-14T16:10:00Z", "quien_nombre": "Dueño Ejemplo", "accion": "cosa_nueva", "seccion": "personas", "objetivo": "x1", "objetivo_nombre": None, "datos": {"a": 1}},
            {"id": 2, "cuando": "2026-12-14T16:00:00Z", "quien_nombre": "Dueño Ejemplo", "accion": "san_plus", "seccion": "personas", "objetivo": "s1", "objetivo_nombre": "San de los vecinos", "datos": {"activo": True, "hasta": "2027-03-01"}},
            {"id": 1, "cuando": "2026-12-14T15:40:00Z", "quien_nombre": "Dueño Ejemplo", "accion": "ver_persona", "seccion": "personas", "objetivo": "p1", "objetivo_nombre": "Carmen Peña Ejemplo", "datos": {}},
        ]},
        "admin_versiones": {"publicaciones": [
            {"pieza": "app", "version": "1.8.2", "sha": "a1b2c3d4e5f60718", "cuando": "2026-12-13T21:10:00Z"},
            {"pieza": "admin", "version": "0.1.0", "sha": "5566778899aabbcc", "cuando": "2026-12-14T19:00:00Z"}],
            "migraciones": [{"version": "20261214180000", "nombre": "back_office"}, {"version": "20261210120000", "nombre": "avisos_cola"}]},
        "admin_accesos": {"filas": [
            {"persona_id": UID, "nombre": "Dueño Ejemplo", "correo": CORREO, "rol": "dueno", "permisos": ROLES["dueno"], "desde": "2026-12-14T12:00:00Z"},
            {"persona_id": "22222222-2222-4222-8222-222222222222", "nombre": "Ana Soporte Ejemplo", "correo": "ana@ejemplo.test", "rol": "soporte", "permisos": ROLES["soporte"], "desde": "2026-12-14T12:30:00Z"}]},
        "admin_acceso_poner": None,
        "admin_acceso_quitar": None,
    }


class Api:
    def __init__(self, rol="dueno", es=True, factores="verificado", errores=None, codigo_ok="123456", datos=None, permisos=None, logout_cae=False, faltan=()):
        self.rol, self.es, self.factores = rol, es, factores
        self.permisos, self.logout_cae = permisos, logout_cae  # factores: "verificado" | "ninguno"
        self.errores = errores or {}   # {"admin_avisos": "sin_acceso"}
        self.codigo_ok = codigo_ok
        self.faltan = set(faltan)   # funciones que este servidor todavía no tiene
        self.aal = "aal1"
        self.datos = datos_base()
        if datos:
            self.datos.update(datos)
        self.llamadas = []     # (fn, cuerpo)
        self.auth = []         # rutas de auth llamadas
        self.cerro = False
        self.cabeceras = []    # (ruta, x-misan-app) de cada petición a auth y rpc

    def yo(self):
        if not self.es:
            return {"es": False}
        return {"es": True, "nombre": "Dueño Ejemplo", "rol": self.rol, "permisos": self.permisos or ROLES.get(self.rol, ROLES["vista"]),
                "segundo_paso": self.aal == "aal2"}

    def sesion(self):
        return {"access_token": jwt(self.aal), "token_type": "bearer", "expires_in": 3600, "expires_at": int(time.time()) + 3600,
                "refresh_token": "r" + self.aal, "user": self.usuario()}

    def usuario(self):
        f = [{"id": "f1", "factor_type": "totp", "status": "verified", "friendly_name": "x", "created_at": "2026-12-01T00:00:00Z", "updated_at": "2026-12-01T00:00:00Z"}] if self.factores == "verificado" else []
        return {"id": UID, "aud": "authenticated", "role": "authenticated", "email": CORREO, "app_metadata": {}, "user_metadata": {},
                "created_at": "2026-12-01T00:00:00Z", "factors": f}

    def conectar(self, page):
        page.route(re.compile(r".*/auth/v1/.*"), self._auth)
        page.route(re.compile(r".*/rest/v1/rpc/.*"), self._rpc)

    def _json(self, ruta, cuerpo, status=200):
        ruta.fulfill(status=status, content_type="application/json", body=json.dumps(cuerpo))

    def _auth(self, ruta):
        req = ruta.request
        p = re.sub(r".*/auth/v1", "", req.url.split("?")[0])
        self.cabeceras.append(("/auth/v1" + p, req.headers.get("x-misan-app")))
        self.auth.append((req.method, p))
        if p == "/otp":
            return self._json(ruta, {})
        if p == "/verify":
            cuerpo = json.loads(req.post_data or "{}")
            if cuerpo.get("token") != self.codigo_ok:
                return self._json(ruta, {"code": 403, "error_code": "otp_expired", "msg": "Token has expired or is invalid"}, 403)
            return self._json(ruta, self.sesion())
        if p == "/user":
            return self._json(ruta, self.usuario())
        if p == "/factors" and req.method == "POST":
            self.factores = "ninguno"
            return self._json(ruta, {"id": "f2", "type": "totp", "friendly_name": "", "totp": {
                "qr_code": qr_falso(), "secret": "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP", "uri": "otpauth://totp/MiSan:dueno@ejemplo.test?secret=JBSWY3DPEHPK3PXP"}})
        m = re.match(r"/factors/(\w+)/challenge", p)
        if m:
            return self._json(ruta, {"id": "c1", "type": "totp", "expires_at": int(time.time()) + 300})
        m = re.match(r"/factors/(\w+)/verify", p)
        if m:
            cuerpo = json.loads(req.post_data or "{}")
            if cuerpo.get("code") != self.codigo_ok:
                return self._json(ruta, {"code": 422, "error_code": "mfa_verification_failed", "msg": "Invalid TOTP code entered"}, 422)
            self.aal = "aal2"
            self.factores = "verificado"
            return self._json(ruta, self.sesion())
        if p.startswith("/factors/") and req.method == "DELETE":
            return self._json(ruta, {"id": "x"})
        if p == "/token":
            return self._json(ruta, self.sesion())
        if p == "/logout" and self.logout_cae:
            return ruta.abort()
        if p == "/logout":
            self.cerro = True
            self.aal = "aal1"
            return ruta.fulfill(status=204, body="")
        return self._json(ruta, {}, 404)

    def _rpc(self, ruta):
        req = ruta.request
        fn = req.url.split("?")[0].rsplit("/", 1)[-1]
        cuerpo = json.loads(req.post_data or "{}")
        self.llamadas.append((fn, cuerpo))
        self.cabeceras.append(("/rest/v1/rpc/" + fn, req.headers.get("x-misan-app")))
        if fn in self.faltan:
            return self._json(ruta, {"code": "PGRST202", "details": None, "hint": None, "message": "Could not find the function public." + fn}, 404)
        if fn in self.errores:
            return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": self.errores[fn]}, 400)
        if fn == "admin_yo":
            return self._json(ruta, self.yo())
        if fn != "admin_yo" and self.aal != "aal2":
            return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": "falta_segundo_paso"}, 400)
        if fn == "admin_avisos_guardar":
            wa = self.datos["admin_avisos"]["ajustes"]["whatsapp"]
            k, v = cuerpo["p_clave"], cuerpo["p_valor"]
            if k == "wa_pausado":
                wa["pausado"] = v == "si"
                wa["pausado_desde"] = _hace(0) if v == "si" else None
                wa["pausado_por"] = "Dueño Ejemplo" if v == "si" else None
            elif k == "wa_numero_publico":
                wa["numero_publico"] = v or None
            elif k in ("wa_tope_diario", "wa_tope_destino"):
                wa["tope_diario" if k == "wa_tope_diario" else "tope_destino"] = int(v)
            elif k == "wa_gratis_hasta":
                wa["gratis_hasta"] = v
            return ruta.fulfill(status=204, body="")
        if fn == "admin_avisos_guardar_varios":
            wa = self.datos["admin_avisos"]["ajustes"]["whatsapp"]
            cambios = cuerpo["p_cambios"]
            if not all(isinstance(v, str) for v in cambios.values()):
                return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": "dato_invalido"}, 400)
            if cambios.get("wa_gratis_hasta") and cambios["wa_gratis_hasta"] < time.strftime("%Y-%m-%d"):
                return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": "dato_invalido"}, 400)
            for k, v in cambios.items():
                if k == "wa_numero_publico":
                    wa["numero_publico"] = v or None
                elif k in ("wa_tope_diario", "wa_tope_destino"):
                    wa["tope_diario" if k == "wa_tope_diario" else "tope_destino"] = int(v)
                elif k == "wa_gratis_hasta":
                    wa["gratis_hasta"] = v or None
            return ruta.fulfill(status=204, body="")
        if fn == "admin_resumen":
            d = json.loads(json.dumps(self.datos[fn]))
            ab = [f for f in self.datos["admin_reportes"]["filas"] if f["estado"] == "abierto" and not f["de_prueba"]]
            if "mas_viejo" in d["reportes"]:
                d["reportes"]["abiertos"] = len(ab)
            wa = self.datos["admin_avisos"]["ajustes"]["whatsapp"]
            if "pausado" in d["avisos"]:
                d["avisos"].update(pausado=wa["pausado"], pausado_desde=wa.get("pausado_desde"), pausado_por=wa.get("pausado_por"))
            return self._json(ruta, d)
        if fn == "admin_reportes":
            # como la base: sin p_estado vale «abierto»; con p_estado nulo, todos
            estado = cuerpo.get("p_estado", "abierto")
            filas = [f for f in self.datos[fn]["filas"] if (estado is None or f["estado"] == estado) and not (cuerpo.get("p_sin_prueba") and f["de_prueba"])]
            desde, limite = cuerpo.get("p_desde", 0), cuerpo.get("p_limite", 50)
            return self._json(ruta, {"total": len(filas), "filas": filas[desde:desde + limite]})
        if fn in ("admin_reporte_marcar", "admin_reportes_marcar_varios"):
            ids = cuerpo.get("p_ids") or [cuerpo.get("p_id")]
            hallados = [f for f in self.datos["admin_reportes"]["filas"] if f["id"] in ids]
            if not hallados:
                return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": "no_encontrado"}, 400)
            for f in hallados:
                f["estado"] = cuerpo["p_estado"]
                if fn == "admin_reporte_marcar" and cuerpo.get("p_nota") is not None:
                    f["nota_interna"] = cuerpo["p_nota"].strip() or None
            return ruta.fulfill(status=204, body="") if fn == "admin_reporte_marcar" else self._json(ruta, len(hallados))
        if fn == "admin_opiniones":
            filas = [f for f in self.datos[fn]["filas"] if cuerpo.get("p_con_prueba") or not f["de_prueba"]]
            desde, limite = cuerpo.get("p_desde", 0), cuerpo.get("p_limite", 50)
            por, ult, prom = opiniones_resumen(filas)
            return self._json(ruta, {"total": len(filas), "promedio": prom, "por_puntaje": por, "ultimos_7_dias": ult, "filas": filas[desde:desde + limite]})
        if fn in ("admin_personas", "admin_sanes", "admin_bitacora"):
            d = self.datos[fn]
            desde = cuerpo.get("p_desde", 0)
            return self._json(ruta, {"total": d["total"], "filas": d["filas"][desde:]})
        if fn not in self.datos:
            return self._json(ruta, {"code": "P0001", "details": None, "hint": None, "message": "no_encontrado"}, 400)
        d = self.datos[fn]
        if fn == "admin_san" and cuerpo.get("p_id") == "s3":
            d = dict(d, id="s3", nombre="San de los primos", cuota=2000, moneda="USD")
        if d is None:
            return ruta.fulfill(status=204, body="")
        return self._json(ruta, d)

    def llamadas_a(self, fn):
        return [c for f, c in self.llamadas if f == fn]
