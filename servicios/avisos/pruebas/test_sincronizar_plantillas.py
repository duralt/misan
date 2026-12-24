"""Pruebas de la consulta de estado de plantillas a Meta (Servicio.sincronizar_plantillas).

Corren con la biblioteca estándar:  python3 -I servicios/avisos/pruebas/test_sincronizar_plantillas.py
Meta es un servidor de mentira en 127.0.0.1 y la base es un doble en memoria. Todo inventado.
"""
import http.server
import json
import logging
import os
import sys
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_avisos as t  # noqa: E402  (reutiliza BaseFalsa, Registro)

avisos = t.avisos
WABA = "1234567890123"
PROPIAS = avisos.PLANTILLAS_PROPIAS


class MetaPlantillas:
    """Graph API de mentira para GET /<vNN.N>/<waba>/message_templates."""

    def __init__(self):
        self.peticiones = []
        self.estado = 200
        self.cuerpo = {"data": []}
        self.crudo = None          # bytes que sustituyen al JSON (para respuestas rotas)
        self.demora = 0.0
        yo = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                yo.peticiones.append({"metodo": "GET", "ruta": self.path, "auth": self.headers.get("Authorization")})
                if yo.demora:
                    threading.Event().wait(yo.demora)
                data = yo.crudo if yo.crudo is not None else json.dumps(yo.cuerpo).encode()
                try:
                    self.send_response(yo.estado)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                except OSError:
                    pass

            def do_POST(self):
                yo.peticiones.append({"metodo": "POST", "ruta": self.path})
                self.send_response(500)
                self.send_header("Content-Length", "0")
                self.end_headers()

            def log_message(self, *a):
                pass

        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = "http://127.0.0.1:%d" % self.srv.server_address[1]
        threading.Thread(target=self.srv.serve_forever, args=(0.02,), daemon=True).start()

    def cerrar(self):
        self.srv.shutdown()
        self.srv.server_close()


def elemento(nombre, status="PENDING", language="es"):
    e = {"name": nombre, "status": status, "id": "9000"}
    if language is not None:
        e["language"] = language
    return e


class Base(unittest.TestCase):
    modo = "real"
    waba = WABA

    def setUp(self):
        self.meta = MetaPlantillas()
        self.addCleanup(self.meta.cerrar)
        self.base = t.BaseFalsa()
        self.registro = t.Registro()
        self.registro.setFormatter(logging.Formatter("%(levelname)s %(message)s"))
        avisos.log.addHandler(self.registro)
        avisos.log.setLevel(logging.DEBUG)
        self.addCleanup(avisos.log.removeHandler, self.registro)
        self.cfg = avisos.Config(modo=self.modo, token=t.TOKEN, phone_id="PHONE123", app_secret=t.SECRETO,
                                 verify_token=t.VERIFICACION, api_version="v99.0", dsn="postgresql://x",
                                 api_base=self.meta.url, waba_id=self.waba)
        self.srv = avisos.Servicio(self.cfg, self.base)

    def salida(self):
        return "\n".join(self.registro.lineas)


class PruebasConsulta(Base):
    def test_cinco_pendientes_llegan_a_la_base(self):
        self.meta.cuerpo = {"data": [elemento(n) for n in PROPIAS]}
        self.srv.sincronizar_plantillas()
        self.assertEqual(self.base.de("plantilla"), [("plantilla", n, "pending") for n in PROPIAS])
        self.assertEqual(len(self.meta.peticiones), 1)
        p = self.meta.peticiones[0]
        self.assertEqual(p["metodo"], "GET")
        self.assertEqual(p["auth"], "Bearer " + t.TOKEN)
        self.assertTrue(p["ruta"].startswith("/v99.0/%s/message_templates?" % WABA), p["ruta"])
        self.assertIn("fields=name,status,language", p["ruta"])
        self.assertIn("limit=100", p["ruta"])
        self.assertIn("origen=consulta", self.salida())

    def test_mezcla_solo_pasan_las_validas(self):
        self.meta.cuerpo = {"data": [
            elemento("recordatorio_pago", "APPROVED"),
            elemento("te_toca_cobrar", "REJECTED"),
            elemento("plantilla_ajena", "APPROVED"),
            elemento("pago_confirmado", "APPROVED", language="en_US"),
            elemento("pago_avisado", None),
            elemento("pago_avisado_org", 5),
            {"status": "APPROVED"},
            "basura",
            elemento("pago_confirmado", "EN RARO!!", language=None),
        ]}
        self.srv.sincronizar_plantillas()
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "recordatorio_pago", "approved"),
                                                      ("plantilla", "te_toca_cobrar", "rejected")])

    def test_idioma_ausente_vale_como_es(self):
        self.meta.cuerpo = {"data": [elemento("pago_confirmado", "APPROVED", language=None)]}
        self.srv.sincronizar_plantillas()
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "pago_confirmado", "approved")])

    def test_las_que_meta_no_devuelve_no_se_tocan(self):
        self.meta.cuerpo = {"data": [elemento("pago_avisado", "APPROVED")]}
        self.srv.sincronizar_plantillas()
        self.assertEqual(len(self.base.de("plantilla")), 1)

    def test_paginacion_solo_avisa(self):
        self.meta.cuerpo = {"data": [elemento("pago_avisado", "APPROVED")], "paging": {"next": "https://x.invalid/otra"}}
        self.srv.sincronizar_plantillas()
        self.assertEqual(len(self.meta.peticiones), 1)
        self.assertEqual(len(self.base.de("plantilla")), 1)
        self.assertTrue(any("paging" in l or "pagin" in l for l in self.registro.lineas))

    def test_fallo_de_la_base_no_lanza(self):
        self.meta.cuerpo = {"data": [elemento(n) for n in PROPIAS]}
        self.base.fallos["plantilla"] = -1
        self.srv.sincronizar_plantillas()
        self.assertNotIn(t.TOKEN, self.salida())


class PruebasSinPeticion(unittest.TestCase):
    def _probar(self, modo, waba):
        meta = MetaPlantillas()
        self.addCleanup(meta.cerrar)
        base = t.BaseFalsa()
        cfg = avisos.Config(modo=modo, token=t.TOKEN, phone_id="PHONE123", app_secret=t.SECRETO, verify_token=t.VERIFICACION,
                            dsn="postgresql://x", api_base=meta.url, waba_id=waba)
        meta.cuerpo = {"data": [elemento(n) for n in PROPIAS]}
        avisos.Servicio(cfg, base).sincronizar_plantillas()
        self.assertEqual(meta.peticiones, [])
        self.assertEqual(base.llamadas, [])

    def test_simulado_cero_peticiones(self):
        self._probar("simulado", WABA)

    def test_real_sin_waba_cero_peticiones(self):
        self._probar("real", "")


class PruebasFallos(Base):
    def _no_lanza(self):
        self.srv.sincronizar_plantillas()
        self.assertEqual(self.base.de("plantilla"), [])
        self.assertNotIn(t.TOKEN, self.salida())
        self.assertTrue(any("WARNING" in l for l in self.registro.lineas))

    def test_401(self):
        self.meta.estado = 401
        self.meta.cuerpo = {"error": {"code": 190, "message": "token " + t.TOKEN + " vencido"}}
        self._no_lanza()
        self.assertIn("190", self.salida())

    def test_500(self):
        self.meta.estado = 500
        self._no_lanza()

    def test_json_roto(self):
        self.meta.crudo = b"{no es json"
        self._no_lanza()

    def test_forma_inesperada(self):
        for cuerpo in ([], {"data": "x"}, {"sin": "data"}, {"data": {"a": 1}}):
            self.meta.cuerpo = cuerpo
            self._no_lanza()

    def test_tarda_demasiado(self):
        self.srv.plazo_consulta = 0.2
        self.meta.demora = 1.0
        self.meta.cuerpo = {"data": [elemento("pago_avisado", "APPROVED")]}
        self._no_lanza()

    def test_plazo_maximo_diez_segundos(self):
        self.assertLessEqual(self.srv.plazo_consulta, 10)

    def test_sin_red(self):
        self.meta.cerrar()
        self._no_lanza()


class PruebasConfig(unittest.TestCase):
    def entorno(self, **kw):
        e = {"WA_MODO": "simulado", "AVISOS_DSN": "postgresql://u:p@db/postgres"}
        e.update(kw)
        return e

    def test_waba_invalido(self):
        for malo in ("abc", "123", "12 34 56", "1234567890123456789012345678"):
            with self.assertRaises(avisos.ErrorConfig, msg=malo) as cm:
                avisos.Config.desde_entorno(self.entorno(WA_WABA_ID=malo))
            self.assertIn("WA_WABA_ID debe ser solo números", str(cm.exception))

    def test_waba_vacio_o_ausente_es_valido(self):
        self.assertEqual(avisos.Config.desde_entorno(self.entorno()).waba_id, "")
        self.assertEqual(avisos.Config.desde_entorno(self.entorno(WA_WABA_ID="  ")).waba_id, "")

    def test_waba_valido_con_strip(self):
        self.assertEqual(avisos.Config.desde_entorno(self.entorno(WA_WABA_ID=" 1234567890123 ")).waba_id, WABA)

    def test_no_es_obligatorio_en_real(self):
        c = avisos.Config.desde_entorno(self.entorno(WA_MODO="real", WA_TOKEN="t", WA_PHONE_ID="1", WA_APP_SECRET="s", WA_VERIFY_TOKEN="v"))
        self.assertEqual(c.waba_id, "")


class PruebasBucle(Base):
    def _correr(self, ahora, esperar):
        llamadas = []
        self.srv.sincronizar_plantillas = lambda: llamadas.append(ahora[0])
        self.srv.reloj = lambda: ahora[0]
        self.cfg.intervalo = 0.01
        hilo = threading.Thread(target=self.srv.bucle, daemon=True)
        hilo.start()
        esperar(llamadas)
        self.srv.parar()
        hilo.join(5)
        self.assertFalse(hilo.is_alive())
        return llamadas

    def test_llama_al_empezar_y_no_antes_de_900_s(self):
        ahora = [1000.0]

        def esperar(llamadas):
            for _ in range(200):
                if llamadas and len(self.base.de("tomar")) >= 5:
                    break
                threading.Event().wait(0.01)
            ahora[0] += 899          # todavía no toca
            n = len(self.base.de("tomar"))
            for _ in range(200):
                if len(self.base.de("tomar")) >= n + 3:
                    break
                threading.Event().wait(0.01)
        llamadas = self._correr(ahora, esperar)
        self.assertEqual(len(llamadas), 1)

    def test_vuelve_a_llamar_pasados_900_s(self):
        ahora = [1000.0]

        def esperar(llamadas):
            for _ in range(200):
                if llamadas:
                    break
                threading.Event().wait(0.01)
            ahora[0] += 901
            for _ in range(300):
                if len(llamadas) >= 2:
                    break
                threading.Event().wait(0.01)
        llamadas = self._correr(ahora, esperar)
        self.assertEqual(len(llamadas), 2)

    def test_constante(self):
        self.assertEqual(avisos.CADA_PLANTILLAS_S, 900)

    def test_aviso_de_arranque_sin_waba(self):
        self.cfg.waba_id = ""
        self.cfg.intervalo = 0.01
        hilo = threading.Thread(target=self.srv.bucle, daemon=True)
        hilo.start()
        for _ in range(100):
            if self.base.de("tomar"):
                break
            threading.Event().wait(0.01)
        self.srv.parar()
        hilo.join(5)
        self.assertEqual(self.salida().count("sin WA_WABA_ID: el estado de las plantillas solo llega por webhook"), 1)
        self.assertEqual(self.meta.peticiones, [])


if __name__ == "__main__":
    unittest.main()
