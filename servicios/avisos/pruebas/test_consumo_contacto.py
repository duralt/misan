"""Pruebas del botón «compartir número», del contacto compartido y de la consulta de consumo a Meta.

Corren con la biblioteca estándar:  python3 -I servicios/avisos/pruebas/test_consumo_contacto.py
Meta es un servidor de mentira en 127.0.0.1 y la base es un doble en memoria. Todo inventado.
"""
import http.server
import json
import os
import sys
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_avisos as t  # noqa: E402

avisos = t.avisos
WABA = "1234567890123"
NUMERO = "18095550199"            # inventado: el que la persona comparte
PREGUNTA = "¿Conectar este WhatsApp con la cuenta de MiSan? Toca el botón para compartir tu número."
DIA_RD = 1797000000               # inventado; se calcula el día con dia_rd()


def payload_contacto(msg_id="wamid.C1", wa=t.TEL, bsuid=None, origin="contact_request", phones=None, contactos=None, phone_id="PHONE123"):
    if phones is None:
        phones = [{"phone": "+1 (809) 555-0199", "wa_id": NUMERO, "type": "CELL"}]
    msg = {"id": msg_id, "timestamp": "1790000000", "type": "contacts"}
    if wa:
        msg["from"] = wa
    if bsuid:
        msg["from_user_id"] = bsuid
    msg["contacts"] = contactos if contactos is not None else [{"name": {"formatted_name": "Persona Inventada"}, "phones": phones, "origin": origin}]
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "messages", "value": {
        "messaging_product": "whatsapp", "metadata": {"phone_number_id": phone_id}, "messages": [msg]}}]}]}


class PruebasBoton(t.Base):
    def setUp(self):
        super().setUp()
        self.base.respuesta_recibir = {"accion": "por_confirmar", "responder": PREGUNTA, "boton_numero": True}

    def test_boton_por_telefono_sale_interactivo_con_to(self):
        self.post(t.payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.meta.peticiones), 1)
        p = self.meta.peticiones[0]
        self.assertEqual(p["auth"], "Bearer " + t.TOKEN)
        self.assertEqual(p["cuerpo"], {"messaging_product": "whatsapp", "recipient_type": "individual", "to": t.TEL, "type": "interactive",
                                       "interactive": {"type": "request_contact_info", "body": {"text": PREGUNTA},
                                                       "action": {"name": "request_contact_info"}}})

    def test_boton_por_bsuid_sale_con_recipient_y_sin_to(self):
        self.post(t.payload_usuario())
        self.srv.esperar_respuestas()
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["recipient"], t.BSUID_P)
        self.assertNotIn("to", c)
        self.assertEqual(c["type"], "interactive")

    def test_sin_boton_numero_sigue_siendo_texto(self):
        self.base.respuesta_recibir = {"accion": "vinculado", "responder": "Listo."}
        self.post(t.payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones[0]["cuerpo"]["type"], "text")

    def test_boton_numero_no_verdadero_no_cuenta(self):
        for v in ("true", 1, None, "si"):
            self.meta.peticiones.clear()
            self.srv.vistos.clear()
            self.base.recibir_vistos.clear()
            self.base.respuesta_recibir = {"accion": "por_confirmar", "responder": PREGUNTA, "boton_numero": v}
            self.post(t.payload_texto())
            self.srv.esperar_respuestas()
            self.assertEqual(self.meta.peticiones[0]["cuerpo"]["type"], "text", v)

    def test_si_meta_rechaza_el_interactivo_se_reintenta_una_vez_como_texto(self):
        self.meta.rechaza_interactivo = (400, {"error": {"code": 131009, "message": "detalle con 18095550142"}})
        self.post(t.payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual([p["cuerpo"]["type"] for p in self.meta.peticiones], ["interactive", "text"])
        self.assertEqual(self.meta.peticiones[1]["cuerpo"]["text"]["body"], PREGUNTA)
        self.assertEqual(self.meta.peticiones[1]["cuerpo"]["to"], t.TEL)
        self.assertIn("boton_rechazado codigo=meta_131009", self.salida())
        self.assertIn("respuesta a=%s ok=True" % t.TEL_MASCARA, self.salida())
        self.assertNotIn("18095550142", self.salida())

    def test_si_tambien_falla_el_texto_no_hay_tercer_intento(self):
        self.meta.estado = 500
        self.post(t.payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual([p["cuerpo"]["type"] for p in self.meta.peticiones], ["interactive", "text"])
        self.assertIn("boton_rechazado codigo=http_500", self.salida())
        self.assertIn("ok=False", self.salida())

    def test_error_de_red_no_se_trata_como_rechazo(self):
        self.srv.cfg.api_base = "http://127.0.0.1:1"
        ok, err = self.srv._enviar_respuesta(t.TEL, PREGUNTA, True)
        self.assertEqual((ok, err), (False, "red"))
        self.assertNotIn("boton_rechazado", self.salida())


class PruebasBotonSimulado(t.Base):
    modo = "simulado"

    def test_en_simulado_no_sale_nada(self):
        self.base.respuesta_recibir = {"accion": "por_confirmar", "responder": PREGUNTA, "boton_numero": True}
        self.post(t.payload_texto())
        self.post(payload_contacto())
        self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones, [])
        self.assertIn("respuesta a=%s ok=True" % t.TEL_MASCARA, self.salida())


class PruebasContacto(t.Base):
    def lineas(self, prefijo):
        return [l for l in self.registro.lineas if l.startswith(prefijo)]

    def test_contacto_compartido_por_telefono(self):
        st, _ = self.post(payload_contacto())
        self.assertEqual(st, 200)
        self.srv.esperar_respuestas()
        self.assertEqual(self.base.de("numero_compartido"), [("numero_compartido", t.TEL, None, NUMERO, "wamid.C1")])
        self.assertEqual(self.base.de("recibir"), [])
        p = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual((p["type"], p["to"], p["text"]["body"]), ("text", t.TEL, self.base.respuesta_numero["responder"]))

    def test_contacto_compartido_por_bsuid(self):
        self.post(payload_contacto(wa=None, bsuid=t.BSUID_P))
        self.srv.esperar_respuestas()
        self.assertEqual(self.base.de("numero_compartido"), [("numero_compartido", None, t.BSUID_P, NUMERO, "wamid.C1")])
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["recipient"], t.BSUID_P)
        self.assertNotIn("to", c)

    def test_con_los_dos_se_pasan_los_dos(self):
        self.post(payload_contacto(wa=t.TEL, bsuid=t.BSUID_P))
        self.assertEqual(self.base.de("numero_compartido"), [("numero_compartido", t.TEL, t.BSUID_P, NUMERO, "wamid.C1")])

    def test_sin_wa_id_se_usa_phone_y_solo_digitos(self):
        self.post(payload_contacto(phones=[{"phone": "+1 (809) 555-0188"}]))
        self.assertEqual(self.base.de("numero_compartido")[0][3], "18095550188")

    def test_contacto_reenviado_a_mano_se_ignora(self):
        for origen in ("other", "Contact_Request", "contact_request ", None, 7):
            self.srv.vistos.clear()
            self.post(payload_contacto(msg_id="wamid.R%s" % origen, origin=origen))
        self.assertEqual(self.base.llamadas, [])
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_reenviado")), 4)
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_sin_origen")), 1)
        self.assertEqual(self.meta.peticiones, [])

    def test_motivo_sin_origen_cuando_ningun_contacto_trae_origin(self):
        self.post(payload_contacto(msg_id="wamid.O1", contactos=[{"phones": [{"wa_id": NUMERO}]}, {"phones": []}]))
        self.post(payload_contacto(msg_id="wamid.O2", contactos=[]))
        self.assertEqual(self.base.llamadas, [])
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_sin_origen")), 2)
        self.assertEqual(self.lineas("entrante_ignorado motivo=contacto_reenviado"), [])

    def test_motivo_reenviado_si_alguno_trae_otro_origin(self):
        self.post(payload_contacto(msg_id="wamid.O3", contactos=[{"phones": []}, {"origin": "other", "phones": []}]))
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_reenviado")), 1)

    def test_wa_id_invalido_prueba_phone(self):
        self.post(payload_contacto(msg_id="wamid.P1", phones=[{"wa_id": "12", "phone": "+1 809 555 0177"}]))
        self.post(payload_contacto(msg_id="wamid.P2", phones=[{"wa_id": "abc", "phone": "+1 809 555 0166"}]))
        self.assertEqual([c[3] for c in self.base.de("numero_compartido")], ["18095550177", "18095550166"])

    def test_wa_id_y_phone_invalidos_se_ignora(self):
        self.post(payload_contacto(msg_id="wamid.P3", phones=[{"wa_id": "12", "phone": "no"}]))
        self.assertEqual(self.base.llamadas, [])
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_sin_numero")), 1)

    def test_solo_cuenta_el_contacto_con_origin_exacto(self):
        otro = {"phones": [{"wa_id": "18095550111"}], "origin": "other"}
        bueno = {"phones": [{"wa_id": NUMERO}], "origin": "contact_request"}
        self.post(payload_contacto(contactos=[otro, bueno]))
        self.assertEqual(self.base.de("numero_compartido")[0][3], NUMERO)

    def test_sin_numero_valido_se_ignora_con_motivo(self):
        casos = {"vacio": [], "sin_wa": [{}], "corto": [{"wa_id": "12345"}], "largo": [{"wa_id": "1" * 21}],
                 "letras": [{"phone": "no es un numero"}], "raro": ["x"], "numero": [{"wa_id": 18095550199}]}
        for nombre, phones in casos.items():
            self.post(payload_contacto(msg_id="wamid.S" + nombre, phones=phones))
        self.assertEqual(self.base.llamadas, [])
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=contacto_sin_numero")), len(casos))
        self.assertEqual(self.meta.peticiones, [])

    def test_contactos_no_lista_es_forma_invalida(self):
        d = payload_contacto()
        d["entry"][0]["changes"][0]["value"]["messages"][0]["contacts"] = "x"
        self.post(d)
        self.assertEqual(self.base.llamadas, [])
        self.assertIn("motivo=forma_invalida parte=cuerpo", self.salida())

    def test_sin_remitente_valido_no_se_procesa(self):
        self.post(payload_contacto(wa=None))
        self.assertEqual(self.base.llamadas, [])
        self.assertIn("motivo=forma_invalida parte=from", self.salida())

    def test_repetido_no_se_procesa_dos_veces(self):
        for _ in range(3):
            self.assertEqual(self.post(payload_contacto())[0], 200)
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("numero_compartido")), 1)
        self.assertEqual(len(self.meta.peticiones), 1)
        self.assertEqual(len(self.lineas("entrante_ignorado motivo=repetido")), 2)

    def test_repeticion_tras_reinicio_la_frena_la_base(self):
        self.post(payload_contacto())
        self.srv.esperar_respuestas()
        self.srv.vistos.clear()
        self.post(payload_contacto())
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("numero_compartido")), 2)
        self.assertEqual(len(self.meta.peticiones), 1)

    def test_base_caida_503_y_el_reintento_si_se_procesa(self):
        self.base.fallos["numero_compartido"] = 1
        self.assertEqual(self.post(payload_contacto())[0], 503)
        self.assertEqual(self.post(payload_contacto())[0], 200)
        self.assertEqual(len(self.base.de("numero_compartido")), 1)

    def test_el_freno_por_abuso_tambien_vale_para_contactos(self):
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": "no"}
        for i in range(avisos.MAX_MALOS_POR_HORA):
            self.post(t.payload_texto(msg_id="wamid.M%d" % i))
        self.post(payload_contacto())
        self.assertEqual(self.base.de("numero_compartido"), [])
        self.assertIn("entrante_frenado", self.salida())

    def test_registro_sin_el_numero_y_con_tipo_contacto(self):
        self.post(payload_contacto())
        self.post(payload_contacto(msg_id="wamid.C2", origin="other"))
        self.srv.esperar_respuestas()
        sal = self.salida()
        self.assertIn("entrante id=%s de=%s via=telefono tipo=contacto accion=vinculado responde=True" % (avisos.corto("wamid.C1"), t.TEL_MASCARA), sal)
        for secreto in (NUMERO, "18095550199", "0199", "555-0199", "wamid.C1", t.TEL, t.TOKEN):
            self.assertNotIn(secreto, sal)
        self.assertIn("webhook recibido", sal)

    def test_registro_por_bsuid_sin_el_numero(self):
        self.post(payload_contacto(wa=None, bsuid=t.BSUID_P))
        self.srv.esperar_respuestas()
        self.assertIn("via=usuario tipo=contacto accion=vinculado", self.salida())
        self.assertNotIn(NUMERO, self.salida())
        self.assertNotIn(t.BSUID_P, self.salida())

    def test_otro_numero_de_negocio_se_ignora(self):
        self.post(payload_contacto(phone_id="OTRO"))
        self.assertEqual(self.base.llamadas, [])


# ---------------------------------------------------------------- consumo
class MetaConsumo:
    """Graph API de mentira para las tres consultas de consumo (GET)."""

    def __init__(self):
        self.peticiones = []
        self.analytics = {"pricing_analytics": {"data": [{"data_points": []}]}}
        self.estado_analytics = 200
        self.telefono = {"quality_rating": "GREEN", "messaging_limit_tier": "TIER_250", "id": "PHONE123"}
        self.moneda = {"currency": "USD", "id": WABA}
        self.estado_telefono = 200
        yo = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                yo.peticiones.append({"ruta": self.path, "auth": self.headers.get("Authorization")})
                if "pricing_analytics" in self.path:
                    estado, cuerpo = yo.estado_analytics, yo.analytics
                elif "/PHONE123?" in self.path:
                    estado, cuerpo = yo.estado_telefono, yo.telefono
                else:
                    estado, cuerpo = 200, yo.moneda
                data = json.dumps(cuerpo).encode()
                self.send_response(estado)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *a):
                pass

        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = "http://127.0.0.1:%d" % self.srv.server_address[1]
        threading.Thread(target=self.srv.serve_forever, args=(0.02,), daemon=True).start()

    def cerrar(self):
        self.srv.shutdown()
        self.srv.server_close()


def punto(inicio, tipo="REGULAR", cat="UTILITY", vol=1, costo=0.01):
    return {"start": inicio, "end": inicio + 86400, "pricing_type": tipo, "pricing_category": cat, "volume": vol, "cost": costo}


# 2026-12-18 12:00 UTC = 08:00 en RD
AHORA = 1797595200
INICIO_MES = 1796097600          # 2026-12-01 00:00 en RD = 04:00 UTC


class BaseConsumo(t.Base):
    waba = WABA

    def setUp(self):
        super().setUp()
        self.mc = MetaConsumo()
        self.addCleanup(self.mc.cerrar)
        self.cfg.api_base = self.mc.url
        self.cfg.waba_id = self.waba
        self.srv.ahora_unix = lambda: AHORA

    def guardados(self):
        return self.base.de("consumo_guardar")


class PruebasConsumo(BaseConsumo):
    def test_las_fechas_de_prueba_son_las_esperadas(self):
        self.assertEqual(self.srv.inicio_de_mes_unix(AHORA), INICIO_MES)
        self.assertEqual(avisos.Servicio.dia_rd(INICIO_MES), "2026-12-01")
        self.assertEqual(avisos.Servicio.dia_rd(INICIO_MES - 1), "2026-11-30")

    def test_inicio_de_mes_en_hora_rd_al_borde(self):
        # 2026-12-01 03:59:59 UTC todavía es 30 de noviembre en RD; 04:00:00 UTC ya es diciembre
        self.assertEqual(self.srv.inicio_de_mes_unix(INICIO_MES - 1), INICIO_MES - 30 * 86400)
        self.assertEqual(self.srv.inicio_de_mes_unix(INICIO_MES), INICIO_MES)

    def test_consulta_y_guarda(self):
        self.mc.analytics = {"pricing_analytics": {"data": [{"data_points": [
            punto(INICIO_MES, "REGULAR", "UTILITY", 2, 0.01), punto(INICIO_MES + 86400, "FREE_CUSTOMER_SERVICE", "SERVICE", 4, 0)]}]}}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados(), [("consumo_guardar", [
            {"dia": "2026-12-01", "tipo": "REGULAR", "categoria": "UTILITY", "cantidad": 2, "costo": 0.01},
            {"dia": "2026-12-02", "tipo": "FREE_CUSTOMER_SERVICE", "categoria": "SERVICE", "cantidad": 4, "costo": 0}],
            {"limite": "TIER_250", "calidad": "GREEN", "moneda": "USD"})])
        self.assertIn("consumo ok dias=2 puntos=2", self.salida())

    def test_las_tres_peticiones_llevan_el_token_en_la_cabecera_y_no_en_la_url(self):
        self.srv.sincronizar_consumo()
        rutas = [p["ruta"] for p in self.mc.peticiones]
        self.assertEqual(rutas, [
            "/v99.0/%s?fields=pricing_analytics.start(%d).end(%d).granularity(DAILY).dimensions(PRICING_CATEGORY,PRICING_TYPE)" % (WABA, INICIO_MES, AHORA),
            "/v99.0/PHONE123?fields=quality_rating,messaging_limit_tier",
            "/v99.0/%s?fields=currency" % WABA])
        for p in self.mc.peticiones:
            self.assertEqual(p["auth"], "Bearer " + t.TOKEN)
            self.assertNotIn(t.TOKEN, p["ruta"])
            self.assertNotIn("access_token", p["ruta"])

    def test_suma_por_dia_tipo_y_categoria(self):
        self.mc.analytics = {"pricing_analytics": {"data": [
            {"data_points": [punto(INICIO_MES + 3600, vol=2, costo=0.01), punto(INICIO_MES + 7200, vol=3, costo=0.02),
                             punto(INICIO_MES + 7200, "REGULAR", "MARKETING", 1, 0.05), punto(INICIO_MES + 7200, "FREE_ENTRY_POINT", "UTILITY", 7, 0)]},
            {"data_points": [punto(INICIO_MES + 80000, vol=1, costo=0.1)]}]}}
        self.srv.sincronizar_consumo()
        dias = self.guardados()[0][1]
        self.assertEqual(dias, [
            {"dia": "2026-12-01", "tipo": "FREE_ENTRY_POINT", "categoria": "UTILITY", "cantidad": 7, "costo": 0},
            {"dia": "2026-12-01", "tipo": "REGULAR", "categoria": "MARKETING", "cantidad": 1, "costo": 0.05},
            {"dia": "2026-12-01", "tipo": "REGULAR", "categoria": "UTILITY", "cantidad": 6, "costo": 0.13}])
        self.assertIn("consumo ok dias=1 puntos=5", self.salida())

    def test_el_dia_cambia_a_la_hora_de_republica_dominicana(self):
        # 03:59:59 UTC del 2 de diciembre = 23:59:59 del día 1 en RD; 04:00:00 UTC ya es el día 2 en RD
        self.mc.analytics = {"pricing_analytics": {"data": [{"data_points": [
            punto(INICIO_MES + 86399, vol=1, costo=0.01), punto(INICIO_MES + 86400, vol=1, costo=0.01)]}]}}
        self.srv.sincronizar_consumo()
        self.assertEqual([(f["dia"], f["cantidad"]) for f in self.guardados()[0][1]], [("2026-12-01", 1), ("2026-12-02", 1)])

    def test_sin_puntos_manda_lista_vacia_con_el_estado(self):
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados(), [("consumo_guardar", [], {"limite": "TIER_250", "calidad": "GREEN", "moneda": "USD"})])
        self.assertIn("consumo ok dias=0 puntos=0", self.salida())

    def test_campos_de_estado_que_faltan_se_omiten(self):
        self.mc.telefono = {"quality_rating": "YELLOW"}
        self.mc.moneda = {}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados()[0][2], {"calidad": "YELLOW"})

    def test_estado_del_telefono_con_error_se_omite_y_se_guarda_igual(self):
        self.mc.estado_telefono = 400
        self.mc.telefono = {"error": {"code": 100}}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados()[0][2], {"moneda": "USD"})

    def test_puntos_mal_formados_se_saltan(self):
        self.mc.analytics = {"pricing_analytics": {"data": [{"data_points": [
            "x", {}, {**punto(INICIO_MES), "start": "ayer"}, punto(INICIO_MES, tipo="mal tipo"), {**punto(INICIO_MES), "volume": "2"}, punto(INICIO_MES, vol=2, costo=0.01)]}, "y"]}}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados()[0][1], [{"dia": "2026-12-01", "tipo": "REGULAR", "categoria": "UTILITY", "cantidad": 2, "costo": 0.01}])

    def test_sin_waba_no_consulta(self):
        self.cfg.waba_id = ""
        self.srv.sincronizar_consumo()
        self.assertEqual(self.mc.peticiones, [])
        self.assertEqual(self.guardados(), [])

    def test_plazo_de_8_s_por_consulta(self):
        self.assertEqual(avisos.PLAZO_CONSUMO_S, 8)
        usados = []
        orig = avisos.http.client.HTTPConnection

        class Espia(orig):
            def __init__(self, *a, **k):
                usados.append(k.get("timeout"))
                super().__init__(*a, **k)
        with mock.patch.object(avisos.http.client, "HTTPConnection", Espia):
            self.srv.sincronizar_consumo()
        self.assertEqual(usados, [8, 8, 8])

    def test_si_falla_la_primera_no_se_hacen_las_otras_dos(self):
        self.mc.estado_analytics = 500
        self.srv.sincronizar_consumo()
        self.assertEqual(len(self.mc.peticiones), 1)
        self.assertIn("pricing_analytics", self.mc.peticiones[0]["ruta"])

    def test_si_se_agota_la_primera_no_se_hacen_las_otras_dos(self):
        with mock.patch.object(avisos.Servicio, "_get_meta", side_effect=TimeoutError) as g:
            self.srv.sincronizar_consumo()
        self.assertEqual(g.call_count, 1)
        self.assertIn("consumo fallo=red", self.salida())

    def test_fallo_de_meta_no_tumba_y_deja_una_linea(self):
        self.mc.estado_analytics = 400
        self.mc.analytics = {"error": {"code": 190, "message": "token malo " + t.TOKEN}}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados(), [])
        self.assertEqual([l for l in self.registro.lineas if l.startswith("consumo")], ["consumo fallo=meta_190"])
        self.assertNotIn(t.TOKEN, self.salida())

    def test_http_sin_codigo_de_meta(self):
        self.mc.estado_analytics = 502
        self.mc.analytics = {}
        self.srv.sincronizar_consumo()
        self.assertIn("consumo fallo=http_502", self.salida())

    def test_forma_inesperada(self):
        self.mc.analytics = {"data": []}
        self.srv.sincronizar_consumo()
        self.assertEqual(self.guardados(), [])
        self.assertIn("consumo fallo=forma_inesperada", self.salida())

    def test_sin_red(self):
        self.cfg.api_base = "http://127.0.0.1:1"
        self.srv.sincronizar_consumo()
        self.assertIn("consumo fallo=red", self.salida())

    def test_fallo_de_la_base_se_registra_y_sigue(self):
        self.base.fallos["consumo_guardar"] = -1
        self.srv.sincronizar_consumo()
        self.assertIn("consumo fallo=base", self.salida())
        self.assertNotIn("consumo ok", self.salida())

    def test_error_inesperado_no_se_escapa(self):
        self.srv.ahora_unix = lambda: (_ for _ in ()).throw(RuntimeError("x"))
        self.srv.sincronizar_consumo()
        self.assertIn("consumo fallo=RuntimeError", self.salida())

    def test_registro_sin_llaves_ni_ids(self):
        self.mc.analytics = {"pricing_analytics": {"data": [{"data_points": [punto(INICIO_MES)]}]}}
        self.srv.sincronizar_consumo()
        sal = self.salida()
        for secreto in (t.TOKEN, WABA, "PHONE123"):
            self.assertNotIn(secreto, sal)


class PruebasConsumoSimulado(BaseConsumo):
    modo = "simulado"

    def test_en_simulado_no_consulta(self):
        self.srv.sincronizar_consumo()
        self.assertEqual(self.mc.peticiones, [])
        self.assertEqual(self.guardados(), [])


class PruebasConsumoBucle(BaseConsumo):
    def _correr(self, ahora, esperar):
        llamadas = []
        self.srv.sincronizar_plantillas = lambda: None
        self.srv.sincronizar_consumo = lambda: llamadas.append(ahora[0])
        self.srv.reloj = lambda: ahora[0]
        self.cfg.intervalo = 0.01
        hilo = threading.Thread(target=self.srv.bucle, daemon=True)
        hilo.start()
        esperar(llamadas)
        self.srv.parar()
        hilo.join(5)
        self.assertFalse(hilo.is_alive())
        return llamadas

    def _esperar_hasta(self, cond):
        for _ in range(300):
            if cond():
                return
            threading.Event().wait(0.01)

    def test_constante(self):
        self.assertEqual(avisos.CADA_CONSUMO_S, 1800)

    def test_llama_al_empezar_y_no_antes_de_1800_s(self):
        ahora = [1000.0]

        def esperar(llamadas):
            self._esperar_hasta(lambda: llamadas and len(self.base.de("tomar")) >= 5)
            ahora[0] += 1799
            n = len(self.base.de("tomar"))
            self._esperar_hasta(lambda: len(self.base.de("tomar")) >= n + 3)
        self.assertEqual(len(self._correr(ahora, esperar)), 1)

    def test_vuelve_a_llamar_pasados_1800_s(self):
        ahora = [1000.0]

        def esperar(llamadas):
            self._esperar_hasta(lambda: llamadas)
            ahora[0] += 1801
            self._esperar_hasta(lambda: len(llamadas) >= 2)
        self.assertEqual(len(self._correr(ahora, esperar)), 2)

    def test_sin_waba_el_bucle_no_consulta_consumo(self):
        self.cfg.waba_id = ""
        self.cfg.intervalo = 0.01
        hilo = threading.Thread(target=self.srv.bucle, daemon=True)
        hilo.start()
        self._esperar_hasta(lambda: self.base.de("tomar"))
        self.srv.parar()
        hilo.join(5)
        self.assertEqual(self.mc.peticiones, [])


if __name__ == "__main__":
    unittest.main()
