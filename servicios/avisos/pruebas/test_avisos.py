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
BSUID_P = "DO.PRUEBA0001"     # inventado
BSUID_P2 = "DO.PRUEBA0002"
BSUID_MASCARA = "u:•••01"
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


def payload_usuario(msg_id="wamid.IN1", bsuid=BSUID_P, wa=None, texto=TEXTO_CODIGO, phone_id="PHONE123", from_bsuid=False):
    """Entrante de quien tiene nombre de usuario: sin «from» (salvo que se pida), con «from_user_id»."""
    msg = {"id": msg_id, "timestamp": "1790000000", "type": "text", "text": {"body": texto}, "from_user_id": bsuid}
    if wa:
        msg["from"] = wa
    if from_bsuid:
        msg["from"] = bsuid
    contacto = {"profile": {"name": "Persona Inventada"}, "user_id": bsuid}
    if wa:
        contacto["wa_id"] = wa
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "messages", "value": {
        "messaging_product": "whatsapp", "metadata": {"display_phone_number": "18095550100", "phone_number_id": phone_id},
        "contacts": [contacto], "messages": [msg]}}]}]}


def payload_cambio_usuario(antes=BSUID_P, ahora=BSUID_P2):
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "user_id_update", "value": {
        "messaging_product": "whatsapp", "metadata": {"display_phone_number": "18095550100", "phone_number_id": "PHONE123"},
        "contacts": [{"profile": {"name": "Persona Inventada"}}],
        "user_id_update": [{"detail": "User changed phone number", "user_id": {"previous": antes, "current": ahora}, "timestamp": "1790000002"}]}}]}]}


def payload_estado(wamid="wamid.OUT1", estado="delivered", codigo=None, mensaje_error=None, phone_id="PHONE123"):
    st = {"id": wamid, "status": estado, "timestamp": "1790000001", "recipient_id": TEL}
    if codigo is not None:
        st["errors"] = [{"code": codigo, "title": mensaje_error or "titulo", "message": mensaje_error or "detalle"}]
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "messages", "value": {
        "messaging_product": "whatsapp", "metadata": {"phone_number_id": phone_id}, "statuses": [st]}}]}]}


def payload_plantilla(nombre="recordatorio_pago", evento="APPROVED", idioma="es"):
    return {"object": "whatsapp_business_account", "entry": [{"id": "WABA1", "changes": [{"field": "message_template_status_update",
            "value": {"event": evento, "message_template_id": 1, "message_template_name": nombre, "message_template_language": idioma}}]}]}


def payload_varios(*ids, wa=TEL):
    base = payload_texto(ids[0], wa=wa)
    msgs = base["entry"][0]["changes"][0]["value"]["messages"]
    for i in ids[1:]:
        msgs.append({"from": wa, "id": i, "timestamp": "1790000000", "type": "text", "text": {"body": "hola"}})
    return base


def crudo(d):
    return json.dumps(d).encode()


class BaseFalsa:
    """Doble de la base: guarda cada llamada a las funciones wa_* y devuelve lo que se le prepare."""

    def __init__(self):
        self.llamadas = []
        self.cola = []                      # lo que devolverá wa_tomar (se va gastando)
        self.respuesta_recibir = {"accion": "vinculado", "responder": "Listo, Persona. Desde ahora MiSan te avisa por aquí. Para dejar de recibirlos escribe BAJA."}
        self.respuesta_numero = {"accion": "vinculado", "responder": "Listo, Persona. Tu celular terminado en 0142 quedó validado."}
        self.recibir_vistos = {}
        self.fallos = {}                    # nombre -> cuántas veces fallar antes de funcionar (-1 = siempre)
        self.negocio = set()                # ids de mensaje para los que la base lanza una excepción de negocio

    def _fallar(self, nombre):
        n = self.fallos.get(nombre, 0)
        if n != 0:
            if n > 0:
                self.fallos[nombre] = n - 1
            raise avisos.ErrorBase("base caida")

    def recibir(self, wa, texto, mensaje_id, usuario=None):
        self._fallar("recibir")
        self.llamadas.append(("recibir", wa, texto, mensaje_id, usuario))
        if mensaje_id in self.negocio:
            raise avisos.ErrorBase("sqlstate=P0001", transitorio=False)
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

    def plantilla_idioma(self, nombre, idioma, estado):
        self._fallar("plantilla_idioma")
        self.llamadas.append(("plantilla_idioma", nombre, idioma, estado))

    def usuario_cambio(self, anterior, actual):
        self._fallar("usuario_cambio")
        self.llamadas.append(("usuario_cambio", anterior, actual))

    def numero_compartido(self, wa, usuario, telefono, mensaje_id):
        self._fallar("numero_compartido")
        self.llamadas.append(("numero_compartido", wa, usuario, telefono, mensaje_id))
        if mensaje_id in self.recibir_vistos:
            return {"accion": "nada", "responder": None}
        self.recibir_vistos[mensaje_id] = True
        return dict(self.respuesta_numero)

    def consumo_guardar(self, dias, estado):
        self._fallar("consumo_guardar")
        self.llamadas.append(("consumo_guardar", dias, estado))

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
        self.rechaza_interactivo = None     # (estado, cuerpo) con que se rechazan los mensajes «interactive»
        yo = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                n = int(self.headers.get("Content-Length", 0))
                crudo_ = self.rfile.read(n)
                enviado = json.loads(crudo_ or b"{}")
                yo.peticiones.append({"ruta": self.path, "auth": self.headers.get("Authorization"), "cuerpo": enviado})
                cuerpo, estado = yo.cuerpo, yo.estado
                if yo.rechaza_interactivo and enviado.get("type") == "interactive":
                    estado, cuerpo = yo.rechaza_interactivo
                if cuerpo is None:
                    cuerpo = {"messaging_product": "whatsapp", "contacts": [{"wa_id": TEL}], "messages": [{"id": "wamid.OUT%d" % len(yo.peticiones)}]}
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
        self.srv.esperas_resultado = (0.01, 0.01, 0.01)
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
        self.assertEqual(self.base.de("recibir"), [("recibir", TEL, TEXTO_CODIGO, "wamid.IN1", None)])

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


class PruebasEndurecimiento(Base):
    def setUp(self):
        super().setUp()

    # --- 1. recursos
    def _abrir(self, largo, enviar_cabeceras=True):
        s = socket.create_connection(("127.0.0.1", self.puerto), timeout=10)
        if enviar_cabeceras:
            s.sendall(("POST /wa/webhook HTTP/1.1\r\nHost: x\r\nContent-Length: %s\r\nX-Hub-Signature-256: sha256=00\r\n\r\n" % largo).encode())
        return s

    def test_conexion_lenta_se_corta_por_plazo_total(self):
        self.srv.cfg.plazo_cuerpo = 0.6
        s = self._abrir(1000)
        t0 = __import__("time").monotonic()
        cerrada = False
        try:
            while __import__("time").monotonic() - t0 < 5:
                s.sendall(b"x")                   # un byte cada 0,15 s: cada lectura individual sí llega a tiempo
                threading.Event().wait(0.15)
                s.settimeout(0.01)
                try:
                    if s.recv(100) == b"" or True:
                        cerrada = True
                        break
                except socket.timeout:
                    pass
        except OSError:
            cerrada = True
        s.close()
        self.assertTrue(cerrada)
        self.assertLess(__import__("time").monotonic() - t0, 3)
        self.assertEqual(self.base.llamadas, [])

    def test_el_post_13_simultaneo_recibe_503_sin_leer_el_cuerpo(self):
        abiertos = [self._abrir(100) for _ in range(12)]
        try:
            threading.Event().wait(0.4)
            st, _ = self.post(payload_texto())
            self.assertEqual(st, 503)
            self.assertEqual(self.base.llamadas, [])
        finally:
            for a in abiertos:
                a.close()
        threading.Event().wait(0.3)
        self.assertEqual(self.post(payload_texto())[0], 200)      # al liberarse, vuelve a entrar

    def test_tope_de_conexiones_simultaneas(self):
        cfg = avisos.Config(modo="simulado", app_secret=SECRETO, dsn="x", max_conexiones=3)
        srv = avisos.Servicio(cfg, BaseFalsa())
        http_ = srv.servidor(("127.0.0.1", 0))
        threading.Thread(target=http_.serve_forever, args=(0.02,), daemon=True).start()
        puerto = http_.server_address[1]
        ocupadas = [socket.create_connection(("127.0.0.1", puerto), timeout=5) for _ in range(3)]
        try:
            threading.Event().wait(0.3)
            extra = socket.create_connection(("127.0.0.1", puerto), timeout=5)
            extra.settimeout(3)
            try:
                dato = extra.recv(100)
            except OSError:
                dato = b""
            self.assertEqual(dato, b"")          # la que pasa del tope se cierra enseguida
            extra.close()
        finally:
            for o in ocupadas:
                o.close()
            http_.shutdown()
            http_.server_close()

    def test_content_length_con_digitos_raros_da_400(self):
        for valor in ("²", "１２", "-5", "1e3", "0x10", "99999999999999999999"):
            s = self._abrir(valor)
            resp = s.recv(300)
            s.close()
            self.assertTrue(resp.startswith(b"HTTP/1.1 400") or resp.startswith(b"HTTP/1.1 413"), (valor, resp[:40]))
            self.assertNotIn(b"Traceback", resp)

    # --- 2. plantillas ajenas
    def test_plantilla_desconocida_se_descarta_con_200(self):
        st, _ = self.post(payload_plantilla("plantilla_ajena", "APPROVED"))
        self.assertEqual(st, 200)
        self.assertEqual(self.base.de("plantilla"), [])
        for n in ("recordatorio_pago", "te_toca_cobrar", "pago_confirmado", "pago_avisado", "pago_avisado_org"):
            self.post(payload_plantilla(n, "APPROVED"))
        self.assertEqual(len(self.base.de("plantilla")), 5)

    # --- 3. errores de la base
    def test_excepcion_de_negocio_da_200_y_el_resto_del_lote_se_procesa(self):
        self.base.negocio = {"wamid.MALO"}
        st, _ = self.post(payload_varios("wamid.MALO", "wamid.BUENO"))
        self.assertEqual(st, 200)
        self.assertEqual([c[3] for c in self.base.de("recibir")], ["wamid.MALO", "wamid.BUENO"])
        self.post(payload_varios("wamid.MALO"))          # no se reintenta lo que la base rechazó por negocio
        self.assertEqual(len(self.base.de("recibir")), 2)
        self.assertIn("P0001", self.salida())

    def test_fallo_transitorio_procesa_los_demas_y_contesta_503(self):
        self.base.fallos["recibir"] = 1
        st, _ = self.post(payload_varios("wamid.A", "wamid.B"))
        self.assertEqual(st, 503)
        self.assertEqual([c[3] for c in self.base.de("recibir")], ["wamid.B"])
        st, _ = self.post(payload_varios("wamid.A", "wamid.B"))     # el reintento de Meta
        self.assertEqual(st, 200)
        self.assertEqual([c[3] for c in self.base.de("recibir")], ["wamid.B", "wamid.A"])

    # --- 4. enviado sin anotar
    def test_enviado_sin_anotar_no_se_reenvia_y_se_anota_en_la_vuelta_siguiente(self):
        self.base.fallos["resultado"] = -1
        self.base.cola = [fila(1)]
        self.srv.ciclo()
        self.assertEqual(len(self.meta.peticiones), 1)
        self.assertEqual(self.base.de("resultado"), [])
        self.base.cola = [fila(1), fila(2)]          # la base lo vuelve a entregar (pasaron 5 min) y sigue sin anotar
        self.srv.ciclo()
        self.assertEqual(len(self.meta.peticiones), 2)           # solo salió el 2
        self.base.fallos["resultado"] = 0
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 1, True, "wamid.OUT1", None), ("resultado", 2, True, "wamid.OUT2", None)])
        self.srv.ciclo()
        self.assertEqual(len(self.base.de("resultado")), 2)      # ya anotados: no se repite

    def test_reintentos_de_resultado_usan_las_esperas_del_plan(self):
        self.assertEqual(avisos.Servicio(self.cfg, self.base).esperas_resultado, (1, 5, 20))

    # --- 5. freno por remitente
    def test_freno_por_remitente_al_sexto_intento(self):
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": "Ese código no sirve o ya venció."}
        for i in range(8):
            st, _ = self.post(payload_texto("wamid.X%d" % i))
            self.assertEqual(st, 200)
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.base.de("recibir")), 5)
        self.assertEqual(len(self.meta.peticiones), 5)
        self.post(payload_texto("wamid.OTRO", wa="18095550999"))      # otro número no se afecta
        self.assertEqual(len(self.base.de("recibir")), 6)

    def test_el_freno_se_levanta_pasada_la_hora_y_solo_cuenta_codigo_invalido(self):
        ahora = [1000.0]
        self.srv.reloj = lambda: ahora[0]
        self.base.respuesta_recibir = {"accion": "vinculado", "responder": "Listo"}
        for i in range(8):
            self.post(payload_texto("wamid.V%d" % i))
        self.assertEqual(len(self.base.de("recibir")), 8)
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": "x"}
        for i in range(6):
            self.post(payload_texto("wamid.C%d" % i))
        self.assertEqual(len(self.base.de("recibir")), 13)
        ahora[0] += 3601
        self.post(payload_texto("wamid.D"))
        self.assertEqual(len(self.base.de("recibir")), 14)

    def test_el_freno_esta_acotado(self):
        self.srv.max_frenos = 50
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": None}
        for i in range(120):
            self.post(payload_texto("wamid.M%d" % i, wa="1809555%04d" % i))
        self.assertLessEqual(len(self.srv.intentos_malos), 50)

    # --- 6. acciones nuevas
    def test_accion_nueva_con_responder_se_contesta_y_sin_responder_no(self):
        self.base.respuesta_recibir = {"accion": "por_confirmar", "responder": "Responde SI para confirmar."}
        self.post(payload_texto("wamid.P1"))
        self.base.respuesta_recibir = {"accion": "cancelado", "responder": None}
        self.post(payload_texto("wamid.P2"))
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.meta.peticiones), 1)
        self.assertEqual(self.meta.peticiones[0]["cuerpo"]["text"]["body"], "Responde SI para confirmar.")


class PruebasRegistroWebhook(Base):
    """Ningún POST a /wa/webhook pasa sin dejar rastro, y el rastro no lleva datos personales."""
    OTRO = "PHONE999OTRO"
    WABA = "WABA777"
    TEXTO = "texto-secreto-del-mensaje-inventado"

    def lineas(self, prefijo):
        return [l for l in self.registro.lineas if prefijo in l]

    def sin_datos_personales(self):
        sal = self.salida()
        for prohibido in (TEL, self.TEXTO, self.OTRO, self.WABA, "PHONE123", "18095550100", "Persona Inventada"):
            self.assertNotIn(prohibido, sal)

    def crudo_http(self, cabeceras, cuerpo=b""):
        s = socket.create_connection(("127.0.0.1", self.puerto), timeout=10)
        s.sendall(b"POST /wa/webhook HTTP/1.1\r\nHost: x\r\n" + cabeceras + b"\r\n" + cuerpo)
        s.settimeout(5)
        resp = b""
        try:
            while b"\r\n" not in resp:
                trozo = s.recv(100)
                if not trozo:
                    break
                resp += trozo
        finally:
            s.close()
        return int(resp.split(b" ")[1])

    # --- resumen
    def test_resumen_de_cada_post_valido(self):
        d = payload_texto(texto=self.TEXTO)
        d["entry"][0]["id"] = self.WABA
        d["entry"][0]["changes"].append(payload_plantilla()["entry"][0]["changes"][0])
        self.assertEqual(self.post(d)[0], 200)
        self.assertEqual(self.lineas("webhook recibido"), [
            "webhook recibido objeto=whatsapp_business_account cambios=2 campos=message_template_status_update,messages mensajes=1 estados=0 contactos=1"])
        self.assertEqual(self.post(payload_estado())[0], 200)
        self.assertIn("campos=messages mensajes=0 estados=1 contactos=0", self.lineas("webhook recibido")[-1])
        self.assertEqual(self.post({})[0], 200)
        self.assertIn("objeto=? cambios=0 campos=- mensajes=0 estados=0 contactos=0", self.lineas("webhook recibido")[-1])
        self.sin_datos_personales()

    def test_campo_y_objeto_raros_se_sanean_y_acotan(self):
        d = {"object": "Raro<script>" + "x" * 100, "entry": [{"changes": [
            {"field": "A/B;" + TEL + "z" * 100, "value": {}}, {"field": 5, "value": 7}, "no-es-dict"]}]}
        self.assertEqual(self.post(d)[0], 200)
        linea = self.lineas("webhook recibido")[0]
        self.assertLess(len(linea), 200)
        self.assertNotIn(TEL, linea)
        self.assertRegex(linea, r"^webhook recibido objeto=[a-z_?]{1,40} cambios=2 campos=[a-z_?,.]+ mensajes=0 estados=0 contactos=0$")

    def test_muchos_campos_distintos_se_acotan(self):
        d = {"object": "x", "entry": [{"changes": [{"field": "c" + "abcdefghijklmnopqrstuvwxyz"[i], "value": {}} for i in range(20)]}]}
        self.post(d)
        self.assertIn("...", self.lineas("webhook recibido")[0])
        self.assertLess(len(self.lineas("webhook recibido")[0]), 250)

    # --- entrantes ignorados
    def test_otro_numero_sin_ningun_identificador(self):
        d = payload_texto(msg_id="wamid.OTRO1", phone_id=self.OTRO, texto=self.TEXTO)
        d["entry"][0]["id"] = self.WABA
        self.assertEqual(self.post(d)[0], 200)
        self.assertEqual(self.lineas("entrante_ignorado"), ["entrante_ignorado motivo=otro_numero"])
        self.assertEqual(self.base.llamadas, [])
        self.sin_datos_personales()

    def test_otro_numero_una_linea_por_mensaje(self):
        self.post(payload_varios("wamid.A1", "wamid.A2", "wamid.A3"))
        self.assertEqual(len(self.lineas("entrante_ignorado")), 0)          # numero propio: se procesan
        d = payload_varios("wamid.B1", "wamid.B2", "wamid.B3")
        d["entry"][0]["changes"][0]["value"]["metadata"]["phone_number_id"] = self.OTRO
        self.post(d)
        self.assertEqual(self.lineas("entrante_ignorado"), ["entrante_ignorado motivo=otro_numero"] * 3)

    def test_tipo_distinto_de_texto(self):
        self.assertEqual(self.post(payload_texto(msg_id="wamid.IMG1", tipo="image"))[0], 200)
        self.assertEqual(self.lineas("entrante_ignorado"), ["entrante_ignorado motivo=tipo_image id=" + avisos.corto("wamid.IMG1")])
        self.assertEqual(self.base.llamadas, [])

    def test_tipo_raro_se_sanea(self):
        d = payload_texto(msg_id="wamid.X1", tipo="Sticker/../%0aFAKE " + "q" * 50)
        self.post(d)
        linea = self.lineas("entrante_ignorado")[0]
        self.assertRegex(linea, r"^entrante_ignorado motivo=tipo_[a-z_]{1,20} id=h:[0-9a-f]{10}$")
        self.assertNotIn("\n", linea)

    BSUID = "US.13491208655302741918"

    def forma(self, msg, **extra):
        d = payload_texto(msg_id="wamid.OK0")
        d["entry"][0]["changes"][0]["value"]["messages"] = [msg]
        d["entry"][0]["changes"][0]["value"]["contacts"] = [{"user_id": self.BSUID}, {"user_id": "US.2"}]
        self.assertEqual(self.post(d)[0], 200)
        lineas = self.lineas("entrante_ignorado")
        self.assertEqual(len(lineas), 1)
        self.assertEqual(self.base.llamadas, [])
        self.assertNotIn(self.BSUID, self.salida())
        self.sin_datos_personales()
        return lineas[0]

    def test_forma_parte_from_con_cada_forma(self):
        """Sin teléfono ni BSUID válidos se ignora por «from»; con cualquiera de los dos, ya no."""
        txt = {"body": self.TEXTO}
        base = {"type": "text", "id": "wamid.P1", "text": txt, "timestamp": "1"}
        h = " id=" + avisos.corto("wamid.P1")
        self.assertEqual(self.forma(dict(base, from_user_id="usuario raro")),
            "entrante_ignorado motivo=forma_invalida parte=from from=ausente largo_from=0 from_user_id=si claves=from_user_id,id,text,timestamp,type" + h)
        self.registro.lineas.clear()
        self.assertEqual(self.forma(dict(base, **{"from": "Persona Rara 1"})),
            "entrante_ignorado motivo=forma_invalida parte=from from=otro largo_from=14 from_user_id=no claves=from,id,text,timestamp,type" + h)
        self.registro.lineas.clear()
        self.assertEqual(self.forma(dict(base, **{"from": "Persona Rara 1", "from_user_id": "x.y"})).split(" parte=from from=")[1][:4], "otro")
        self.registro.lineas.clear()
        self.assertEqual(self.forma(dict(base, **{"from": ""})).split(" parte=from from=")[1][:7], "ausente")

    def test_forma_from_telefono_con_otra_parte(self):
        self.registro.lineas.clear()
        l = self.forma({"type": "text", "from": TEL, "text": {"body": self.TEXTO}})
        self.assertIn("parte=id from=telefono largo_from=%d from_user_id=no claves=from,text,type" % len(TEL), l)
        self.assertNotIn(" id=h:", l)

    def test_forma_parte_cuerpo(self):
        l = self.forma({"type": "text", "id": "wamid.C1", "from": TEL, "text": {"body": 5}})
        self.assertIn("parte=cuerpo from=telefono", l)
        self.registro.lineas.clear()
        l = self.forma({"type": "text", "id": "wamid.C2", "from": TEL, "text": {"cuerpo": self.TEXTO}})
        self.assertIn("parte=cuerpo", l)
        self.assertIn("claves=from,id,text,type", l)

    def test_forma_claves_saneadas_y_acotadas(self):
        msg = {"type": "text", "id": "wamid.K1", "from": "x"}
        for i in range(30):
            msg["clave_" + "abcdefghijklmnopqrstuvwxyzabcd"[i] + "-" + TEL] = 1
        msg["Raro/%0a" + "q" * 40] = 1
        l = self.forma(msg)
        claves = l.split("claves=")[1].split(" ")[0].split(",")
        self.assertLessEqual(len(claves), 15)
        self.assertTrue(all(__import__("re").fullmatch(r"[a-z_?]{1,20}", c) for c in claves))

    def test_forma_otros_casos_sin_parte_de_mensaje(self):
        d = payload_texto(msg_id="wamid.F1")
        d["entry"][0]["changes"][0]["value"]["messages"] = ["texto-suelto", {"type": 5, "id": "wamid.F2"}]
        self.post(d)
        a, b = self.lineas("entrante_ignorado")
        self.assertEqual(a, "entrante_ignorado motivo=forma_invalida parte=mensaje from=ausente largo_from=0 from_user_id=no claves=-")
        self.assertIn("parte=tipo from=ausente", b)
        self.assertIn("claves=id,type id=" + avisos.corto("wamid.F2"), b)
        self.sin_datos_personales()

    def test_id_con_caracteres_raros_no_se_imprime(self):
        l = self.forma({"type": "text", "id": "id con espacios/\n" + TEL, "from": "x", "text": {"body": "a"}})
        self.assertNotIn(" id=", l)
        self.assertNotIn(TEL, l)

    def test_repetido(self):
        self.post(payload_texto(msg_id="wamid.R1"))
        self.assertEqual(self.lineas("entrante_ignorado"), [])
        self.post(payload_texto(msg_id="wamid.R1", texto=self.TEXTO))
        self.assertEqual(self.lineas("entrante_ignorado"), ["entrante_ignorado motivo=repetido id=" + avisos.corto("wamid.R1")])
        self.assertEqual(len(self.base.de("recibir")), 1)
        self.sin_datos_personales()

    # --- rechazos
    def test_rechazos_de_cabeceras_y_tamano(self):
        for i, (cab, codigo, motivo) in enumerate([
                (b"X-Hub-Signature-256: sha256=00\r\n", 411, "sin_longitud"),
                (b"Content-Length: 12abc\r\nX-Hub-Signature-256: sha256=00\r\n", 400, "longitud_invalida"),
                (b"Content-Length: 99999999\r\nX-Hub-Signature-256: sha256=00\r\n", 413, "cuerpo_grande")]):
            self.srv.reloj = lambda i=i: i * 10.0                          # cada uno en su segundo
            self.assertEqual(self.crudo_http(cab), codigo)
            self.assertEqual(self.lineas("webhook rechazado motivo=" + motivo), ["webhook rechazado motivo=" + motivo])
        self.assertEqual(self.base.llamadas, [])

    def test_rechazo_por_cola_llena(self):
        abiertos = []
        try:
            for _ in range(12):
                s = socket.create_connection(("127.0.0.1", self.puerto), timeout=10)
                s.sendall(b"POST /wa/webhook HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\nX-Hub-Signature-256: sha256=00\r\n\r\n")
                abiertos.append(s)
            threading.Event().wait(0.4)
            self.assertEqual(self.post(payload_texto())[0], 503)
            self.assertEqual(self.lineas("webhook rechazado motivo=ocupado"), ["webhook rechazado motivo=ocupado"])
            self.assertEqual(self.base.llamadas, [])
        finally:
            for a in abiertos:
                a.close()

    def test_json_invalido(self):
        t = [0.0]
        self.srv.reloj = lambda: t[0]
        for malo in (b"{no es json", b"[1, 2]"):
            t[0] += 10
            self.assertEqual(self.post(malo)[0], 400)
        self.assertEqual(self.lineas("webhook rechazado motivo=json_invalido"), ["webhook rechazado motivo=json_invalido"] * 2)
        self.assertEqual(self.lineas("webhook recibido"), [])
        self.assertEqual(self.base.llamadas, [])

    def test_limite_de_lineas_de_rechazo(self):
        t = [100.0]
        self.srv.reloj = lambda: t[0]
        for _ in range(50):
            self.srv.rechazo("ocupado")
        self.assertEqual(self.lineas("webhook rechazado"), ["webhook rechazado motivo=ocupado"])
        t[0] += 0.5
        self.srv.rechazo("ocupado")
        self.assertEqual(len(self.lineas("webhook rechazado")), 1)
        t[0] += 1.0
        self.srv.rechazo("cuerpo_grande")
        self.assertEqual(self.lineas("webhook rechazado")[-1], "webhook rechazado motivo=cuerpo_grande omitidas=50")
        t[0] += 1.0
        self.srv.rechazo("cuerpo_grande")
        self.assertEqual(self.lineas("webhook rechazado")[-1], "webhook rechazado motivo=cuerpo_grande")
        self.assertEqual(len(self.lineas("webhook rechazado")), 3)

    def test_ningun_id_de_meta_ni_telefono_en_claro(self):
        self.post(payload_texto(msg_id="wamid.IN1"))
        self.post(payload_texto(msg_id="wamid.IN1"))                       # repetido
        self.post(payload_texto(msg_id="wamid.IMG9", tipo="image"))
        self.post(payload_estado("wamid.OUT1", "failed", codigo=131026))
        self.base.negocio.add("wamid.NEG1")
        self.post(payload_texto(msg_id="wamid.NEG1"))                      # evento_descartado
        self.base.fallos["recibir"] = 1
        self.post(payload_texto(msg_id="wamid.PEN1"))                      # evento_pendiente
        self.base.fallos["entrega"] = 1
        self.post(payload_estado("wamid.PEN2"))
        for i in range(6):                                                 # entrante_frenado
            self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": None}
            self.post(payload_texto(msg_id="wamid.MAL%d" % i))
        self.base.cola = [fila(7)]
        self.srv.ciclo()                                                   # envio wamid=
        sal = self.salida()
        self.assertIn("envio id=7", sal)
        self.assertIn("wamid=" + avisos.corto(self.base.de("resultado")[-1][3]), sal)
        self.assertIn("estado id=" + avisos.corto("wamid.OUT1"), sal)
        self.assertIn("entrante_frenado", sal)
        self.assertIn("evento_descartado", sal)
        self.assertIn("evento_pendiente", sal)
        self.assertNotIn("wamid.", sal)
        self.assertNotIn(TEL, sal)
        self.assertNotIn("0142\n", sal.replace("•••0142", ""))

    def test_corto_es_estable_y_no_revela_el_id(self):
        self.assertEqual(avisos.corto("wamid.A"), avisos.corto("wamid.A"))
        self.assertNotEqual(avisos.corto("wamid.A"), avisos.corto("wamid.B"))
        self.assertRegex(avisos.corto("wamid.A"), r"^h:[0-9a-f]{10}$")

    def test_sin_firma_y_firma_invalida_van_limitadas(self):
        t = [50.0]
        self.srv.reloj = lambda: t[0]
        for _ in range(5):
            self.assertEqual(self.post(payload_texto(), firma=False)[0], 401)
        self.assertEqual(self.lineas("webhook rechazado"), ["webhook rechazado motivo=sin_firma"])
        t[0] += 2
        self.assertEqual(self.post(payload_texto(), cabecera="sha256=00")[0], 403)
        self.assertEqual(self.lineas("webhook rechazado")[-1], "webhook rechazado motivo=firma_invalida omitidas=4")
        self.assertEqual(self.base.llamadas, [])

    def test_el_comportamiento_no_cambia(self):
        st, _ = self.post(payload_texto(msg_id="wamid.C1"))
        self.assertEqual(st, 200)
        self.assertEqual(self.base.de("recibir"), [("recibir", TEL, TEXTO_CODIGO, "wamid.C1", None)])
        self.assertEqual(self.post(payload_estado("wamid.S1"))[0], 200)
        self.assertEqual(self.base.de("entrega"), [("entrega", "wamid.S1", "delivered", None)])
        self.assertEqual(self.post(payload_plantilla())[0], 200)
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "recordatorio_pago", "approved")])
        self.assertEqual(self.post(payload_texto(msg_id="wamid.C2"), firma=False)[0], 401)
        self.assertEqual(self.post(payload_texto(msg_id="wamid.C3"), cabecera="sha256=00")[0], 403)
        self.assertEqual(len(self.base.llamadas), 3)


class PruebasUsuarioBsuid(Base):
    """Personas con nombre de usuario de WhatsApp: llegan solo con BSUID (sin teléfono)."""

    def sin_enteros(self):
        sal = self.salida()
        for prohibido in (TEL, BSUID_P, BSUID_P2, "13491208655302741918"):
            self.assertNotIn(prohibido, sal)

    def test_entrante_solo_bsuid_llega_a_la_base_sin_telefono(self):
        self.assertEqual(self.post(payload_usuario("wamid.U1"))[0], 200)
        self.assertEqual(self.base.de("recibir"), [("recibir", None, TEXTO_CODIGO, "wamid.U1", BSUID_P)])
        self.assertEqual(self.registro.lineas and [l for l in self.registro.lineas if "entrante_ignorado" in l], [])
        self.sin_enteros()

    def test_entrante_con_telefono_y_bsuid_manda_los_dos(self):
        self.post(payload_usuario("wamid.U2", wa=TEL))
        self.assertEqual(self.base.de("recibir"), [("recibir", TEL, TEXTO_CODIGO, "wamid.U2", BSUID_P)])
        self.assertIn(" via=ambos ", self.salida())
        self.sin_enteros()

    def test_entrante_solo_telefono_manda_usuario_nulo(self):
        self.post(payload_texto("wamid.U3"))
        self.assertEqual(self.base.de("recibir"), [("recibir", TEL, TEXTO_CODIGO, "wamid.U3", None)])
        self.assertIn(" via=telefono ", self.salida())

    def test_from_con_forma_de_bsuid_se_trata_como_bsuid(self):
        self.post(payload_usuario("wamid.U4", from_bsuid=True))
        self.assertEqual(self.base.de("recibir"), [("recibir", None, TEXTO_CODIGO, "wamid.U4", BSUID_P)])

    def test_solo_bsuid_via_usuario_en_el_registro(self):
        self.post(payload_usuario("wamid.U5"))
        self.assertRegex(self.salida(), r"entrante id=h:[0-9a-f]{10} de=u:•••01 via=usuario accion=vinculado responde=True")

    def test_sin_telefono_ni_bsuid_validos_se_ignora_por_from(self):
        d = payload_usuario("wamid.U6", bsuid="usuario raro")
        self.assertEqual(self.post(d)[0], 200)
        self.assertEqual(self.base.llamadas, [])
        self.assertIn("parte=from", self.salida())

    def test_respuesta_libre_a_bsuid_lleva_recipient_y_no_to(self):
        self.post(payload_usuario("wamid.U7"))
        self.srv.esperar_respuestas()
        self.assertEqual(len(self.meta.peticiones), 1)
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["recipient"], BSUID_P)
        self.assertNotIn("to", c)
        self.assertEqual(c["type"], "text")
        self.assertEqual(c["text"]["body"], self.base.respuesta_recibir["responder"])
        self.assertIn("respuesta a=" + BSUID_MASCARA, self.salida())
        self.sin_enteros()

    def test_respuesta_libre_con_telefono_y_bsuid_va_al_telefono(self):
        self.post(payload_usuario("wamid.U8", wa=TEL))
        self.srv.esperar_respuestas()
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["to"], TEL)
        self.assertNotIn("recipient", c)

    def test_plantilla_a_bsuid_lleva_recipient_y_no_to(self):
        self.base.cola = [fila(7, destino=BSUID_P)]
        self.srv.ciclo()
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["recipient"], BSUID_P)
        self.assertNotIn("to", c)
        self.assertEqual(c["type"], "template")
        self.assertEqual(c["template"]["name"], "recordatorio_pago")
        self.assertEqual(self.base.de("resultado"), [("resultado", 7, True, "wamid.OUT1", None)])
        self.assertIn("a=" + BSUID_MASCARA, self.salida())
        self.sin_enteros()

    def test_plantilla_a_telefono_lleva_to_y_no_recipient(self):
        self.base.cola = [fila(8)]
        self.srv.ciclo()
        c = self.meta.peticiones[0]["cuerpo"]
        self.assertEqual(c["to"], TEL)
        self.assertNotIn("recipient", c)

    def test_destino_con_otra_forma_es_invalido(self):
        for malo in ("", "abc", "do.PRUEBA0001", "DO.", "D.X", "18095550142x", "DO.PRUEBA 1"):
            self.meta.peticiones.clear()
            self.base.llamadas.clear()
            self.base.cola = [fila(9, destino=malo)]
            self.srv.ciclo()
            self.assertEqual(self.meta.peticiones, [], malo)
            self.assertEqual(self.base.de("resultado"), [("resultado", 9, False, None, "destino_invalido")], malo)

    def test_error_131062_se_anota_como_los_demas(self):
        self.meta.estado = 400
        self.meta.cuerpo = {"error": {"message": "x", "code": 131062}}
        self.base.cola = [fila(11, destino=BSUID_P)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 11, False, None, "meta_131062")])
        self.assertEqual(len(self.meta.peticiones), 1)          # sin reintento en bucle: lo decide la base
        self.sin_enteros()

    def test_user_id_update_llama_a_wa_usuario_cambio(self):
        self.assertEqual(self.post(payload_cambio_usuario())[0], 200)
        self.assertEqual(self.base.de("usuario_cambio"), [("usuario_cambio", BSUID_P, BSUID_P2)])
        self.assertIn("usuario_cambio de=u:•••01 a=u:•••02", self.salida())
        self.sin_enteros()
        self.post(payload_cambio_usuario())                      # repetido: no se vuelve a pasar
        self.assertEqual(len(self.base.de("usuario_cambio")), 1)

    def test_user_id_update_con_formas_malas_no_llama(self):
        for a, b in (("x", BSUID_P2), (BSUID_P, "12345"), (None, None), (BSUID_P, 5)):
            self.assertEqual(self.post(payload_cambio_usuario(a, b))[0], 200)
        self.assertEqual(self.base.de("usuario_cambio"), [])

    def test_user_id_update_falla_transitoria_da_503_y_negocio_se_aisla(self):
        self.base.fallos["usuario_cambio"] = 1
        self.assertEqual(self.post(payload_cambio_usuario())[0], 503)
        self.assertEqual(self.post(payload_cambio_usuario())[0], 200)
        self.assertEqual(len(self.base.de("usuario_cambio")), 1)

    def test_estado_no_depende_de_recipient_id(self):
        d = payload_estado("wamid.S9")
        del d["entry"][0]["changes"][0]["value"]["statuses"][0]["recipient_id"]
        self.assertEqual(self.post(d)[0], 200)
        self.assertEqual(self.base.de("entrega"), [("entrega", "wamid.S9", "delivered", None)])

    def test_freno_por_remitente_usa_el_bsuid(self):
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": None}
        for i in range(5):
            self.post(payload_usuario("wamid.F%d" % i))
        self.post(payload_usuario("wamid.F9"))
        self.assertEqual(len(self.base.de("recibir")), 5)
        self.post(payload_usuario("wamid.G1", bsuid=BSUID_P2))     # otra persona: no frenada
        self.assertEqual(len(self.base.de("recibir")), 6)
        self.sin_enteros()

    def test_salto_de_linea_final_se_rechaza(self):
        self.post(payload_usuario("wamid.NL1", bsuid=BSUID_P + "\n"))
        self.post(payload_texto("wamid.NL2", wa=TEL + "\n"))
        self.assertEqual(self.base.llamadas, [])
        for malo in (TEL + "\n", BSUID_P + "\n"):
            self.base.cola = [fila(21, destino=malo)]
            self.srv.ciclo()
        self.assertEqual(self.meta.peticiones, [])
        self.assertEqual([c[4] for c in self.base.de("resultado")], ["destino_invalido"] * 2)

    def test_mascara_de_bsuid(self):
        self.assertEqual(avisos.enmascarar(BSUID_P), BSUID_MASCARA)
        self.assertEqual(avisos.enmascarar("US.13491208655302741918"), "u:•••1918")
        self.assertEqual(avisos.enmascarar("DO.AB"), "u:•••")
        for resto, esperado in (("A1B2", ""), ("ABCD1234", "34"), ("ABCDEFGH1234", "234"), ("A" * 16 + "1234", "1234"), ("ABCDEFG", "")):
            self.assertEqual(avisos.enmascarar("DO." + resto), "u:•••" + esperado, resto)

    def test_freno_junta_mensajes_con_y_sin_telefono_del_mismo_bsuid(self):
        self.base.respuesta_recibir = {"accion": "codigo_invalido", "responder": None}
        for i in range(5):
            self.post(payload_usuario("wamid.H%d" % i, wa=TEL if i % 2 else None))
        self.assertEqual(len(self.base.de("recibir")), 5)
        self.post(payload_usuario("wamid.H8"))
        self.post(payload_usuario("wamid.H9", wa=TEL))
        self.assertEqual(len(self.base.de("recibir")), 5)


class PruebasUsuarioSimulado(Base):
    modo = "simulado"

    def test_en_simulado_no_sale_nada_a_meta_ni_para_bsuid(self):
        self.base.cola = [fila(1, destino=BSUID_P)]
        self.srv.ciclo()
        self.assertEqual(self.base.de("resultado"), [("resultado", 1, True, "simulado-1", None)])
        self.post(payload_usuario("wamid.SIM1"))
        self.srv.esperar_respuestas()
        self.assertEqual(self.meta.peticiones, [])


class PruebasConfig(unittest.TestCase):
    def entorno(self, **kw):
        e = {"WA_MODO": "simulado", "AVISOS_DSN": "postgresql://u:p@db/postgres"}
        e.update(kw)
        return e

    def test_por_defecto_es_simulado(self):
        c = avisos.Config.desde_entorno({"AVISOS_DSN": "postgresql://u:p@db/postgres"})
        self.assertEqual(c.modo, "simulado")
        self.assertEqual(c.api_version, "v25.0")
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
