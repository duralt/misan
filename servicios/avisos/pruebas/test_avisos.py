"""Pruebas del servicio de avisos de WhatsApp.

Corren con la biblioteca estándar:  python3 -I servicios/avisos/pruebas/test_avisos.py
Nada de aquí toca internet: Meta es un servidor de mentira en 127.0.0.1 y la base es un doble en memoria.
Todos los nombres, teléfonos y llaves son inventados.
"""
import hashlib
import hmac
import http.client
import http.server
import json
import logging
import os
import socket
import sys
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import avisos  # noqa: E402

SECRETO = "secreto-de-prueba-app"
VERIFICACION = "verificacion-de-prueba"
TOKEN = "token-de-prueba-meta"
TEL = "18095550142"          # inventado
TEL_MASCARA = "•••0142"
TEXTO_CODIGO = "Quiero recibir los avisos de MiSan. Mi código es K7M4QX"


def firmar(cuerpo, secreto=SECRETO):
    return "sha256=" + hmac.new(secreto.encode(), cuerpo, hashlib.sha256).hexdigest()


def payload_texto(msg_id="wamid.IN1", wa=TEL, texto=TEXTO_CODIGO, phone_id="PHONE123", tipo="text"):
    msg = {"from": wa, "id": msg_id, "timestamp": "1790000000", "type": tipo}
    if tipo == "text":
        msg["text"] = {"body": texto}
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "messages", "value": {
        "messaging_product": "whatsapp", "metadata": {"display_phone_number": "18095550100", "phone_number_id": phone_id},
        "contacts": [{"profile": {"name": "Persona Inventada"}, "wa_id": wa}], "messages": [msg]}}]}]}


def payload_estado(wamid="wamid.OUT1", estado="delivered", codigo=None, mensaje_error=None, phone_id="PHONE123"):
    st = {"id": wamid, "status": estado, "timestamp": "1790000001", "recipient_id": TEL}
    if codigo is not None:
        st["errors"] = [{"code": codigo, "title": mensaje_error or "titulo", "message": mensaje_error or "detalle"}]
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "messages", "value": {
        "messaging_product": "whatsapp", "metadata": {"phone_number_id": phone_id}, "statuses": [st]}}]}]}


def payload_plantilla(nombre="recordatorio_pago", evento="APPROVED"):
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "message_template_status_update",
            "value": {"event": evento, "message_template_id": 1, "message_template_name": nombre, "message_template_language": "es"}}]}]}


def crudo(d):
    return json.dumps(d).encode()


class BaseFalsa:
    """Doble de la base: guarda cada llamada a las funciones wa_* y devuelve lo que se le prepare."""

    def __init__(self):
        self.llamadas = []
        self.cola = []                      # lo que devolverá wa_tomar (se va gastando)
        self.respuesta_recibir = {"accion": "vinculado", "responder": "Listo, Persona. Desde ahora MiSan te avisa por aquí. Para dejar de recibirlos escribe BAJA."}
        self.recibir_vistos = {}
        self.fallos = {}                    # nombre -> cuántas veces fallar antes de funcionar (-1 = siempre)

    def _fallar(self, nombre):
        n = self.fallos.get(nombre, 0)
        if n != 0:
            if n > 0:
                self.fallos[nombre] = n - 1
            raise avisos.ErrorBase("base caida")

    def recibir(self, wa, texto, mensaje_id):
        self._fallar("recibir")
        self.llamadas.append(("recibir", wa, texto, mensaje_id))
        if mensaje_id in self.recibir_vistos:           # idempotente, como la base real
            return {"accion": "nada", "responder": None}
        self.recibir_vistos[mensaje_id] = True
        return dict(self.respuesta_recibir)

    def tomar(self, maximo):
        self._fallar("tomar")
        self.llamadas.append(("tomar", maximo))
        lote, self.cola = self.cola[:maximo], self.cola[maximo:]
        return lote

    def resultado(self, id_, ok, wa_mensaje_id, error):
        self._fallar("resultado")
        self.llamadas.append(("resultado", id_, ok, wa_mensaje_id, error))

    def entrega(self, wa_mensaje_id, estado, error):
        self._fallar("entrega")
        self.llamadas.append(("entrega", wa_mensaje_id, estado, error))

    def plantilla(self, nombre, estado):
        self._fallar("plantilla")
        self.llamadas.append(("plantilla", nombre, estado))

    def ping(self):
        self._fallar("tomar")
        return True

    def de(self, nombre):
        return [c for c in self.llamadas if c[0] == nombre]


def fila(id_=1, plantilla="recordatorio_pago", datos=None, destino=TEL, intentos=0):
    return {"id": id_, "destino": destino, "plantilla": plantilla, "intentos": intentos,
            "datos": datos if datos is not None else {"fecha": "mar 15 dic", "monto": "RD$ 1,500", "san": "San de Prueba"}}


class MetaFalso:
    """Servidor local que hace de Graph API: cuenta y guarda lo que le llega."""

    def __init__(self):
        self.peticiones = []
        self.estado = 200
        self.cuerpo = None
        yo = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                n = int(self.headers.get("Content-Length", 0))
                crudo_ = self.rfile.read(n)
                yo.peticiones.append({"ruta": self.path, "auth": self.headers.get("Authorization"), "cuerpo": json.loads(crudo_ or b"{}")})
                cuerpo = yo.cuerpo
                if cuerpo is None:
                    cuerpo = {"messaging_product": "whatsapp", "contacts": [{"wa_id": TEL}], "messages": [{"id": "wamid.OUT%d" % len(yo.peticiones)}]}
                data = json.dumps(cuerpo).encode()
                self.send_response(yo.estado)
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


class Registro(logging.Handler):
    def __init__(self):
        super().__init__(logging.DEBUG)
        self.lineas = []

    def emit(self, r):
        self.lineas.append(self.format(r))


class Base(unittest.TestCase):
    modo = "real"

    def setUp(self):
        self.meta = MetaFalso()
        self.addCleanup(self.meta.cerrar)
        self.base = BaseFalsa()
        self.registro = Registro()
        avisos.log.addHandler(self.registro)
        avisos.log.setLevel(logging.DEBUG)
        self.addCleanup(avisos.log.removeHandler, self.registro)
        self.cfg = avisos.Config(modo=self.modo, token=TOKEN, phone_id="PHONE123", app_secret=SECRETO,
                                 verify_token=VERIFICACION, api_version="v99.0", dsn="postgresql://x", api_base=self.meta.url)
        self.srv = avisos.Servicio(self.cfg, self.base)
        self.http = self.srv.servidor(("127.0.0.1", 0))
        self.puerto = self.http.server_address[1]
        threading.Thread(target=self.http.serve_forever, args=(0.02,), daemon=True).start()
        self.addCleanup(self._parar)

    def _parar(self):
        self.http.shutdown()
        self.http.server_close()
        self.srv.esperar_respuestas()

    def pedir(self, metodo, ruta, cuerpo=None, cabeceras=None):
        c = http.client.HTTPConnection("127.0.0.1", self.puerto, timeout=10)
        c.request(metodo, ruta, body=cuerpo, headers=cabeceras or {})
        r = c.getresponse()
        data = r.read()
        c.close()
        return r.status, data

    def post(self, d, firma=True, cabecera=None):
        cuerpo = crudo(d) if not isinstance(d, bytes) else d
        h = {"Content-Type": "application/json"}
        if firma:
            h["X-Hub-Signature-256"] = cabecera or firmar(cuerpo)
        return self.pedir("POST", "/wa/webhook", cuerpo, h)

    def salida(self):
        return "\n".join(self.registro.lineas)


class PruebasFirmaYSaludo(Base):
    def test_firma_buena_procesa_y_responde_200(self):
        st, _ = self.post(payload_texto())
        self.assertEqual(st, 200)
        self.assertEqual(self.base.de("recibir"), [("recibir", TEL, TEXTO_CODIGO, "wamid.IN1")])

    def test_firma_mala_se_rechaza_y_no_se_procesa(self):
        cuerpo = crudo(payload_texto())
        st, _ = self.post(cuerpo, cabecera=firmar(cuerpo, "otro-secreto"))
        self.assertEqual(st, 403)
        self.assertEqual(self.base.llamadas, [])
        self.assertEqual(self.meta.peticiones, [])

    def test_sin_firma_se_rechaza(self):
        st, _ = self.post(payload_texto(), firma=False)
        self.assertEqual(st, 401)
        self.assertEqual(self.base.llamadas, [])

    def test_firma_de_otro_cuerpo_o_formato_raro_se_rechaza(self):
        cuerpo = crudo(payload_texto())
        otra = firmar(crudo(payload_texto(texto="otro")))
        for cab in (otra, firmar(cuerpo).replace("sha256=", "sha1="), firmar(cuerpo)[7:], "sha256=", "sha256=zz", "sha256=" + "é" * 64):
            st, _ = self.post(cuerpo, cabecera=cab)
            self.assertIn(st, (401, 403), cab)
        self.assertEqual(self.base.llamadas, [])

    def test_firma_se_compara_en_tiempo_constante(self):
        with mock.patch.object(avisos.hmac, "compare_digest", wraps=hmac.compare_digest) as cd:
            self.post(payload_texto())
        self.assertTrue(cd.called)

    def test_sin_secreto_configurado_nada_entra(self):
        self.srv.cfg.app_secret = ""
        cuerpo = crudo(payload_texto())
        st, _ = self.post(cuerpo, cabecera=firmar(cuerpo, ""))
        self.assertIn(st, (401, 403))
        self.assertEqual(self.base.llamadas, [])

    def test_saludo_con_token_correcto_devuelve_el_reto(self):
        st, data = self.pedir("GET", "/wa/webhook?hub.mode=subscribe&hub.verify_token=%s&hub.challenge=1158201444" % VERIFICACION)
        self.assertEqual((st, data), (200, b"1158201444"))

    def test_saludo_con_token_malo_o_modo_malo_no_devuelve_el_reto(self):
        for q in ("hub.mode=subscribe&hub.verify_token=malo&hub.challenge=123",
                  "hub.mode=subscribe&hub.challenge=123",
                  "hub.mode=otro&hub.verify_token=%s&hub.challenge=123" % VERIFICACION,
                  "hub.verify_token=%s&hub.challenge=123" % VERIFICACION):
            st, data = self.pedir("GET", "/wa/webhook?" + q)
            self.assertEqual(st, 403, q)
            self.assertNotIn(b"123", data)

    def test_saludo_sin_token_configurado_nunca_pasa(self):
        self.srv.cfg.verify_token = ""
        st, _ = self.pedir("GET", "/wa/webhook?hub.mode=subscribe&hub.verify_token=&hub.challenge=123")
        self.assertEqual(st, 403)

    def test_reto_con_caracteres_raros_se_rechaza(self):
        st, data = self.pedir("GET", "/wa/webhook?hub.mode=subscribe&hub.verify_token=%s&hub.challenge=%%3Cscript%%3E" % VERIFICACION)
        self.assertEqual(st, 400)
        self.assertNotIn(b"script", data)

    def test_cuerpo_demasiado_grande_se_rechaza_sin_leerlo(self):
        self.srv.cfg.max_cuerpo = 1000
        cuerpo = b"x" * 5000
        st, _ = self.post(cuerpo, cabecera=firmar(cuerpo))
        self.assertEqual(st, 413)
        self.assertEqual(self.base.llamadas, [])

    def test_sin_largo_declarado_se_rechaza(self):
        s = socket.create_connection(("127.0.0.1", self.puerto), timeout=5)
        s.sendall(b"POST /wa/webhook HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
        resp = s.recv(200)
        s.close()
        self.assertIn(b" 411 ", resp.split(b"\r\n")[0])

    def test_json_malo_con_firma_buena_es_400(self):
        st, _ = self.post(b"{no es json")
        self.assertEqual(st, 400)
        self.assertEqual(self.base.llamadas, [])

    def test_rutas_y_metodos_desconocidos(self):
        self.assertEqual(self.pedir("GET", "/otra")[0], 404)
        self.assertEqual(self.pedir("POST", "/wa/otra", b"{}")[0], 404)
        self.assertEqual(self.pedir("PUT", "/wa/webhook", b"{}")[0], 405)
        self.assertEqual(self.pedir("DELETE", "/wa/webhook")[0], 405)

    def test_no_dice_que_servidor_es(self):
        c = http.client.HTTPConnection("127.0.0.1", self.puerto)
        c.request("GET", "/wa/salud")
        r = c.getresponse()
        r.read()
        self.assertNotIn("Python", r.getheader("Server") or "")
        c.close()


class PruebasWebhook(Base):
    def test_mensaje_de_texto_llama_recibir_y_manda_la_respuesta(self):
        self.post(payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.meta.peticiones), 1)
        p = self.meta.peticiones[0]
        self.assertEqual(p["ruta"], "/v99.0/PHONE123/messages")
        self.assertEqual(p["auth"], "Bearer " + TOKEN)
        self.assertEqual(p["cuerpo"]["to"], TEL)
        self.assertEqual(p["cuerpo"]["type"], "text")
        self.assertEqual(p["cuerpo"]["text"]["body"], self.base.respuesta_recibir["responder"])

    def test_el_mismo_webhook_dos_veces_no_vincula_ni_responde_dos_veces(self):
        for _ in range(3):
            st, _ = self.post(payload_texto())
            self.assertEqual(st, 200)
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("recibir")), 1)
        self.assertEqual(len(self.meta.peticiones), 1)

    def test_repeticion_tras_reinicio_la_frena_la_base(self):
        """Tras un reinicio el servicio olvida lo visto; la base (idempotente) responde «nada» y no se contesta."""
        self.post(payload_texto())
        self.srv.esperar_respuestas()
        self.srv.vistos.clear()
        self.post(payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("recibir")), 2)
        self.assertEqual(len(self.meta.peticiones), 1)

    def test_codigo_ajeno_o_vencido_solo_recibe_la_respuesta_generica(self):
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": "Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo."}
        self.post(payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones[0]["cuerpo"]["text"]["body"], "Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.")
        self.assertEqual(len(self.meta.peticiones), 1)

    def test_sin_respuesta_de_la_base_no_se_escribe_nada(self):
        self.base.respuesta_recibir = {"accion": "nada", "responder": None}
        self.post(payload_texto())
        self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones, [])

    def test_baja_se_pasa_a_la_base_y_se_confirma(self):
        self.base.respuesta_recibir = {"accion": "baja", "responder": "Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras."}
        self.post(payload_texto(texto="BAJA"))
        self.srv.esperar_respuestas()
        self.assertEqual(self.base.de("recibir")[0][2], "BAJA")
        self.assertIn("ya no te escribe", self.meta.peticiones[0]["cuerpo"]["text"]["body"])

    def test_si_la_base_cae_responde_503_y_el_reintento_de_meta_si_se_procesa(self):
        self.base.fallos["recibir"] = 1
        st, _ = self.post(payload_texto())
        self.assertEqual(st, 503)
        st, _ = self.post(payload_texto())
        self.assertEqual(st, 200)
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("recibir")), 1)
        self.assertEqual(len(self.meta.peticiones), 1)

    def test_otros_tipos_de_mensaje_se_ignoran(self):
        for tipo in ("image", "audio", "sticker", "reaction", "unsupported"):
            self.post(payload_texto(msg_id="wamid." + tipo, tipo=tipo))
        self.assertEqual(self.base.llamadas, [])

    def test_otro_numero_de_telefono_de_negocio_se_ignora(self):
        self.post(payload_texto(phone_id="OTRO"))
        self.assertEqual(self.base.llamadas, [])

    def test_estados_delivered_read_failed_llaman_entrega(self):
        self.post(payload_estado("wamid.A", "delivered"))
        self.post(payload_estado("wamid.A", "read"))
        self.post(payload_estado("wamid.B", "failed", codigo=131026, mensaje_error="Message undeliverable a 18095550142"))
        self.assertEqual(self.base.de("entrega"), [("entrega", "wamid.A", "delivered", None), ("entrega", "wamid.A", "read", None),
                                                    ("entrega", "wamid.B", "failed", "131026")])

    def test_estado_sent_y_desconocidos_se_ignoran(self):
        self.post(payload_estado("wamid.A", "sent"))
        self.post(payload_estado("wamid.A", "raro"))
        self.assertEqual(self.base.llamadas, [])

    def test_estado_repetido_no_se_repite(self):
        self.post(payload_estado("wamid.A", "delivered"))
        self.post(payload_estado("wamid.A", "delivered"))
        self.assertEqual(len(self.base.de("entrega")), 1)

    def test_estado_de_plantilla_llama_plantilla(self):
        self.post(payload_plantilla("pago_confirmado", "APPROVED"))
        self.post(payload_plantilla("pago_avisado", "REJECTED"))
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "pago_confirmado", "approved"), ("plantilla", "pago_avisado", "rejected")])

    def test_nombre_de_plantilla_raro_no_pasa(self):
        self.post(payload_plantilla("x'; drop table", "APPROVED"))
        self.assertEqual(self.base.de("plantilla"), [])

    def test_en_el_registro_no_hay_telefonos_textos_ni_llaves(self):
        self.post(payload_texto())
        self.post(payload_estado("wamid.B", "failed", codigo=131026, mensaje_error="detalle con 18095550142"))
        self.srv.esperar_respuestas()
        self.base.cola = [fila(7)]
        self.srv.ciclo()
        todo = self.salida()
        self.assertTrue(todo)
        for prohibido in (TEL, TEXTO_CODIGO, "K7M4QX", TOKEN, SECRETO, VERIFICACION, "Listo, Persona", "San de Prueba", "RD$"):
            self.assertNotIn(prohibido, todo)


class PruebasEntrega(Base):
    def test_ciclo_envia_la_plantilla_con_parametros_con_nombre(self):
        self.base.cola = [fila(5)]
        self.srv.ciclo()
        self.assertEqual(len(self.meta.peticiones), 1)
        p = self.meta.peticiones[0]
        self.assertEqual(p["auth"], "Bearer " + TOKEN)
        c = p["cuerpo"]
        self.assertEqual(c["messaging_product"], "whatsapp")
        self.assertEqual(c["to"], TEL)
        self.assertEqual(c["type"], "template")
        self.assertEqual(c["template"]["name"], "recordatorio_pago")
        self.assertEqual(c["template"]["language"], {"code": "es"})
        params = c["template"]["components"][0]
        self.assertEqual(params["type"], "body")
        self.assertEqual(params["parameters"], [{"type": "text", "parameter_name": "fecha", "text": "mar 15 dic"},
                                                {"type": "text", "parameter_name": "monto", "text": "RD$ 1,500"},
                                                {"type": "text", "parameter_name": "san", "text": "San de Prueba"}])
        self.assertEqual(self.base.de("resultado"), [("resultado", 5, True, "wamid.OUT1", None)])

    def test_parametros_se_limpian_para_meta(self):
        self.base.cola = [fila(1, datos={"san": "San\nde   Prueba\t\t   x", "monto": 1500, "fecha": ""})]
        self.srv.ciclo()
        ps = {x["parameter_name"]: x["text"] for x in self.meta.peticiones[0]["cuerpo"]["template"]["components"][0]["parameters"]}
        self.assertEqual(ps["san"], "San de Prueba x")
        self.assertEqual(ps["monto"], "1500")
        self.assertEqual(ps["fecha"], "-")

    def test_error_5xx_de_meta_marca_fallo(self):
        self.meta.estado = 503
        self.meta.cuerpo = {"error": {"message": "mensaje con 18095550142", "code": 2}}
        self.base.cola = [fila(9)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 9, False, None, "meta_2")])
        self.assertNotIn(TEL, self.salida())

    def test_error_4xx_con_codigo_de_meta(self):
        self.meta.estado = 400
        self.meta.cuerpo = {"error": {"message": "x", "code": 131026, "error_data": {"details": "detalle"}}}
        self.base.cola = [fila(3)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 3, False, None, "meta_131026")])

    def test_error_sin_cuerpo_util_usa_el_codigo_http(self):
        self.meta.estado = 502
        self.meta.cuerpo = {"raro": True}
        self.base.cola = [fila(3)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 3, False, None, "http_502")])

    def test_respuesta_200_sin_id_es_fallo(self):
        self.meta.cuerpo = {"messages": []}
        self.base.cola = [fila(3)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 3, False, None, "sin_id")])

    def test_meta_inalcanzable_es_fallo_de_red(self):
        self.meta.cerrar()
        self.base.cola = [fila(4)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 4, False, None, "red")])

    def test_el_ciclo_vacia_la_cola_en_lotes(self):
        self.srv.cfg.lote = 2
        self.base.cola = [fila(i) for i in range(1, 6)]
        self.srv.ciclo()
        self.assertEqual(len(self.meta.peticiones), 5)
        self.assertEqual([c[1] for c in self.base.de("resultado")], [1, 2, 3, 4, 5])
        self.assertEqual(self.base.de("tomar"), [("tomar", 2)] * 3 + [])  # 2, 2, 1 y ya no pide más

    def test_cola_vacia_no_manda_nada(self):
        self.srv.ciclo()
        self.assertEqual(self.meta.peticiones, [])
        self.assertEqual(self.base.de("resultado"), [])

    def test_un_error_inesperado_en_uno_no_frena_a_los_demas(self):
        self.base.cola = [fila(1, datos="no-es-un-objeto"), fila(2)]
        self.srv.ciclo()
        res = {c[1]: c for c in self.base.de("resultado")}
        self.assertEqual(res[1][2], False)
        self.assertEqual(res[1][4], "error_interno")
        self.assertEqual(res[2][2], True)

    def test_si_wa_resultado_falla_se_reintenta_y_si_sigue_cayendo_no_revienta(self):
        self.base.fallos["resultado"] = 1
        self.base.cola = [fila(1)]
        self.srv.ciclo()
        self.assertEqual(len(self.base.de("resultado")), 1)
        self.base.fallos["resultado"] = -1
        self.base.cola = [fila(2)]
        self.srv.ciclo()   # no lanza
        self.assertEqual(len(self.meta.peticiones), 2)

    def test_si_wa_tomar_falla_el_ciclo_no_revienta_y_la_salud_lo_dice(self):
        self.base.fallos["tomar"] = -1
        self.srv.ciclo()
        st, data = self.pedir("GET", "/wa/salud")
        self.assertEqual(st, 200)
        self.assertIs(json.loads(data)["base"], False)
        self.base.fallos["tomar"] = 0
        self.srv.ciclo()
        self.assertIs(json.loads(self.pedir("GET", "/wa/salud")[1])["base"], True)

    def test_el_hilo_del_ciclo_se_puede_parar(self):
        self.cfg.intervalo = 0.05
        self.base.cola = [fila(1)]
        t = threading.Thread(target=self.srv.bucle, daemon=True)
        t.start()
        for _ in range(100):
            if self.base.de("resultado"):
                break
            threading.Event().wait(0.05)
        self.srv.parar()
        t.join(5)
        self.assertFalse(t.is_alive())
        self.assertEqual(len(self.base.de("resultado")), 1)

    def test_salud_no_lleva_secretos(self):
        st, data = self.pedir("GET", "/wa/salud")
        self.assertEqual(st, 200)
        texto = data.decode()
        for s in (TOKEN, SECRETO, VERIFICACION, "postgresql"):
            self.assertNotIn(s, texto)
        self.assertEqual(json.loads(texto)["modo"], "real")


class PruebasSimulado(Base):
    modo = "simulado"

    def test_el_ciclo_no_hace_ninguna_peticion_a_meta_ni_abre_sockets(self):
        self.base.cola = [fila(1), fila(2, plantilla="te_toca_cobrar")]
        with mock.patch.object(socket.socket, "connect", side_effect=AssertionError("salió a la red")), \
                mock.patch.object(socket, "create_connection", side_effect=AssertionError("salió a la red")), \
                mock.patch.object(socket, "getaddrinfo", side_effect=AssertionError("salió a la red")):
            self.srv.ciclo()
        self.assertEqual(self.meta.peticiones, [])
        self.assertEqual(self.base.de("resultado"), [("resultado", 1, True, "simulado-1", None), ("resultado", 2, True, "simulado-2", None)])

    def test_la_respuesta_libre_tampoco_sale_a_meta(self):
        st, _ = self.post(payload_texto())
        self.assertEqual(st, 200)
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("recibir")), 1)   # el webhook sí se procesa (QA lo firma con su secreto)
        self.assertEqual(self.meta.peticiones, [])

    def test_en_simulado_la_firma_tambien_se_exige(self):
        st, _ = self.post(payload_texto(), firma=False)
        self.assertEqual(st, 401)

    def test_ningun_cliente_http_se_construye_en_simulado(self):
        import urllib.request
        with mock.patch.object(urllib.request, "urlopen", side_effect=AssertionError("salió a la red")), \
                mock.patch.object(http.client.HTTPSConnection, "connect", side_effect=AssertionError("salió a la red")):
            self.base.cola = [fila(1)]
            self.srv.ciclo()
            self.post(payload_texto(msg_id="wamid.IN9"))
            self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones, [])

    def test_salud_dice_simulado(self):
        self.assertEqual(json.loads(self.pedir("GET", "/wa/salud")[1])["modo"], "simulado")


class PruebasConfig(unittest.TestCase):
    def entorno(self, **kw):
        e = {"WA_MODO": "simulado", "AVISOS_DSN": "postgresql://u:p@db/postgres"}
        e.update(kw)
        return e

    def test_por_defecto_es_simulado(self):
        c = avisos.Config.desde_entorno({"AVISOS_DSN": "postgresql://u:p@db/postgres"})
        self.assertEqual(c.modo, "simulado")
        self.assertEqual(c.api_version, "v23.0")
        self.assertEqual(c.api_base, "https://graph.facebook.com")

    def test_modo_raro_no_arranca(self):
        with self.assertRaises(avisos.ErrorConfig):
            avisos.Config.desde_entorno(self.entorno(WA_MODO="real2"))

    def test_real_sin_llaves_no_arranca(self):
        for falta in ("WA_TOKEN", "WA_PHONE_ID", "WA_APP_SECRET", "WA_VERIFY_TOKEN"):
            e = self.entorno(WA_MODO="real", WA_TOKEN="t", WA_PHONE_ID="1", WA_APP_SECRET="s", WA_VERIFY_TOKEN="v")
            del e[falta]
            with self.assertRaises(avisos.ErrorConfig, msg=falta):
                avisos.Config.desde_entorno(e)

    def test_real_completo_arranca(self):
        c = avisos.Config.desde_entorno(self.entorno(WA_MODO="real", WA_TOKEN="t", WA_PHONE_ID="1", WA_APP_SECRET="s", WA_VERIFY_TOKEN="v"))
        self.assertEqual(c.modo, "real")

    def test_sin_dsn_no_arranca(self):
        with self.assertRaises(avisos.ErrorConfig):
            avisos.Config.desde_entorno({"WA_MODO": "simulado"})

    def test_version_de_api_con_formato_raro_no_arranca(self):
        with self.assertRaises(avisos.ErrorConfig):
            avisos.Config.desde_entorno(self.entorno(WA_API_VERSION="../v1"))

    def test_base_de_api_solo_https_o_local(self):
        with self.assertRaises(avisos.ErrorConfig):
            avisos.Config.desde_entorno(self.entorno(WA_API_BASE="http://ejemplo.invalid"))
        avisos.Config.desde_entorno(self.entorno(WA_API_BASE="http://127.0.0.1:9999"))

    def test_el_error_de_config_no_muestra_valores(self):
        try:
            avisos.Config.desde_entorno(self.entorno(WA_MODO="real", WA_TOKEN="token-secreto-xyz"))
        except avisos.ErrorConfig as e:
            self.assertNotIn("token-secreto-xyz", str(e))

    def test_mascara(self):
        self.assertEqual(avisos.enmascarar("18095550142"), "•••0142")
        self.assertEqual(avisos.enmascarar("12"), "•••")
        self.assertEqual(avisos.enmascarar(None), "•••")


if __name__ == "__main__":
    unittest.main()
