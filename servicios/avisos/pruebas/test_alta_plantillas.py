"""Pruebas de alta_plantillas.py contra un Graph API de mentira en 127.0.0.1 (nada sale a internet).
Corren con:  python3 -I servicios/avisos/pruebas/test_alta_plantillas.py"""
import http.server
import io
import json
import os
import subprocess
import sys
import threading
import unittest
import urllib.parse

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, ".."))
import alta_plantillas as A  # noqa: E402

TOKEN = "token-de-prueba-xyz"
WABA = "9990001112223"
DEF = json.load(open(os.path.join(AQUI, "..", "plantillas.json"), encoding="utf-8"))["plantillas"]
NOMBRES = [p["name"] for p in DEF if p["language"] == "es"]
CLAVES = [(p["name"], p["language"]) for p in DEF]


class GraphFalso:
    def __init__(self):
        self.existentes = []          # lista de dicts {name, language, status, category}
        self.pagina = 100
        self.gets, self.posts = [], []
        self.error_post = None        # (estado, cuerpo)
        self.error_get = None
        yo = self

        class H(http.server.BaseHTTPRequestHandler):
            def _json(self, estado, d):
                b = json.dumps(d).encode()
                self.send_response(estado)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(b)))
                self.end_headers()
                self.wfile.write(b)

            def do_GET(self):
                u = urllib.parse.urlsplit(self.path)
                q = urllib.parse.parse_qs(u.query)
                yo.gets.append({"ruta": u.path, "q": q, "auth": self.headers.get("Authorization")})
                if yo.error_get:
                    return self._json(*yo.error_get)
                desde = int((q.get("after") or ["0"])[0])
                lote = yo.existentes[desde:desde + yo.pagina]
                d = {"data": lote}
                if desde + yo.pagina < len(yo.existentes):
                    d["paging"] = {"cursors": {"after": str(desde + yo.pagina)},
                                   "next": "%s%s?fields=name&limit=100&after=%d" % (yo.url, u.path, desde + yo.pagina)}
                self._json(200, d)

            def do_POST(self):
                n = int(self.headers.get("Content-Length", 0))
                cuerpo = json.loads(self.rfile.read(n))
                yo.posts.append({"ruta": self.path, "auth": self.headers.get("Authorization"), "cuerpo": cuerpo})
                if yo.error_post:
                    return self._json(*yo.error_post)
                self._json(200, {"id": "1", "status": "PENDING", "category": "UTILITY"})

            def log_message(self, *a):
                pass

        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = "http://127.0.0.1:%d" % self.srv.server_address[1]
        threading.Thread(target=self.srv.serve_forever, args=(0.02,), daemon=True).start()

    def cerrar(self):
        self.srv.shutdown()
        self.srv.server_close()


class Base(unittest.TestCase):
    def setUp(self):
        self.g = GraphFalso()
        self.addCleanup(self.g.cerrar)

    def correr(self, *args, env=None):
        e = {"WA_TOKEN": TOKEN, "WA_WABA_ID": WABA, "WA_API_BASE": self.g.url}
        e.update(env or {})
        e = {k: v for k, v in e.items() if v is not None}
        out, err = io.StringIO(), io.StringIO()
        cod = A.principal(list(args), e, out, err)
        return cod, out.getvalue(), err.getvalue()

    def todo(self, *args, **kw):
        cod, out, err = self.correr(*args, **kw)
        self.assertNotIn(TOKEN, out + err)
        return cod, out + err


class PruebasVer(Base):
    def test_por_defecto_solo_ve_y_no_crea(self):
        self.g.existentes = [{"name": "recordatorio_pago", "language": "es", "status": "APPROVED", "category": "UTILITY"}]
        cod, txt = self.todo()
        self.assertEqual(cod, 0)
        self.assertEqual(self.g.posts, [])
        self.assertIn("recordatorio_pago", txt)
        self.assertIn("APPROVED", txt)
        for n in NOMBRES[1:]:
            self.assertRegex(txt, r"%s\s+es\s+falta" % n)

    def test_ver_explicito_tampoco_crea(self):
        self.todo("--ver")
        self.assertEqual(self.g.posts, [])

    def test_la_peticion_lleva_version_waba_campos_y_token_en_cabecera(self):
        self.todo(env={"WA_API_VERSION": "v77.0"})
        g = self.g.gets[0]
        self.assertEqual(g["ruta"], "/v77.0/%s/message_templates" % WABA)
        self.assertEqual(g["q"]["fields"], ["name,language,status,category"])
        self.assertEqual(g["q"]["limit"], ["100"])
        self.assertEqual(g["auth"], "Bearer " + TOKEN)

    def test_version_por_defecto_v25(self):
        self.todo()
        self.assertTrue(self.g.gets[0]["ruta"].startswith("/v25.0/"))

    def test_pagina_hasta_el_final(self):
        self.g.pagina = 2
        self.g.existentes = [{"name": "otra%d" % i, "language": "es", "status": "APPROVED"} for i in range(5)] + \
                            [{"name": "pago_avisado", "language": "es", "status": "PENDING"}]
        cod, txt = self.todo()
        self.assertEqual(cod, 0)
        self.assertEqual(len(self.g.gets), 3)
        self.assertRegex(txt, r"pago_avisado\s+es\s+PENDING")
        self.assertNotRegex(txt, r"pago_avisado\s+es\s+falta")

    def test_otro_idioma_con_el_mismo_nombre_cuenta_como_falta(self):
        self.g.existentes = [{"name": "pago_avisado", "language": "en_US", "status": "APPROVED"}]
        _, txt = self.todo()
        self.assertRegex(txt, r"pago_avisado\s+es\s+falta")

    def test_no_imprime_nada_mas_que_nombre_y_estado(self):
        self.g.existentes = [{"name": "pago_avisado", "language": "es", "status": "REJECTED", "id": "123456", "components": [{"text": "secreto"}]}]
        _, txt = self.todo()
        self.assertNotIn("123456", txt)
        self.assertNotIn("secreto", txt)
        self.assertRegex(txt, r"pago_avisado\s+es\s+REJECTED")


class PruebasCrear(Base):
    def test_crea_solo_las_que_faltan(self):
        self.g.existentes = [{"name": n, "language": "es", "status": "APPROVED"} for n in NOMBRES[:3]]
        cod, txt = self.todo("--crear")
        self.assertEqual(cod, 0)
        self.assertEqual([(p["cuerpo"]["name"], p["cuerpo"]["language"]) for p in self.g.posts], CLAVES[3:])
        self.assertRegex(txt, r"pago_avisado\s+es\s+creada.*PENDING")

    def test_cuerpo_de_la_peticion(self):
        self.todo("--crear")
        p = self.g.posts[-1]
        self.assertEqual(p["ruta"], "/v25.0/%s/message_templates" % WABA)
        self.assertEqual(p["auth"], "Bearer " + TOKEN)
        d = next(x for x in DEF if (x["name"], x["language"]) == ("pago_avisado_org", "es"))
        p = next(x for x in self.g.posts if (x["cuerpo"]["name"], x["cuerpo"]["language"]) == ("pago_avisado_org", "es"))
        self.assertEqual(p["cuerpo"], {
            "name": "pago_avisado_org", "language": "es", "category": "UTILITY", "parameter_format": "named",
            "components": [{"type": "BODY", "text": d["cuerpo"], "example": {"body_text_named_params": [
                {"param_name": "nombre", "example": "Carlos"}, {"param_name": "monto", "example": "RD$ 1,500"},
                {"param_name": "recibe", "example": "Marta"}, {"param_name": "san", "example": "San de Prueba"}]}}]})

    def test_si_ya_estan_todas_no_crea_nada(self):
        self.g.existentes = [{"name": n, "language": i, "status": "APPROVED"} for n, i in CLAVES]
        cod, _ = self.todo("--crear")
        self.assertEqual((cod, self.g.posts), (0, []))

    def test_nunca_toca_las_existentes_aunque_esten_rechazadas(self):
        self.g.existentes = [{"name": "pago_avisado", "language": "es", "status": "REJECTED"}]
        _, txt = self.todo("--crear")
        self.assertNotIn(("pago_avisado", "es"), [(p["cuerpo"]["name"], p["cuerpo"]["language"]) for p in self.g.posts])
        self.assertRegex(txt, r"pago_avisado\s+es\s+REJECTED")

    def test_error_de_meta_se_muestra_con_codigo_y_mensaje_sin_token_y_sale_con_1(self):
        self.g.error_post = (400, {"error": {"message": "Invalid parameter", "code": 100, "error_user_msg": "Texto no permitido"}})
        cod, txt = self.todo("--crear")
        self.assertEqual(cod, 1)
        self.assertIn("100", txt)
        self.assertIn("Invalid parameter", txt)
        self.assertEqual(len(self.g.posts), 15)       # sigue con las demás y al final sale con 1

    def test_error_que_trae_el_token_en_el_mensaje_se_tapa(self):
        self.g.error_post = (400, {"error": {"message": "mal %s mal" % TOKEN, "code": 190}})
        cod, out, err = self.correr("--crear")
        self.assertNotIn(TOKEN, out + err)
        self.assertEqual(cod, 1)

    def test_ver_y_crear_a_la_vez_no_vale(self):
        cod, txt = self.todo("--ver", "--crear")
        self.assertEqual(cod, 1)
        self.assertEqual(self.g.gets, [])


class PruebasIdiomas(Base):
    def test_ver_y_crear_dicen_el_idioma_en_cada_linea(self):
        self.g.existentes = [{"name": n, "language": "es", "status": "APPROVED"} for n in NOMBRES]
        for args, resto in ((("--ver",), "falta"), (("--crear",), r"creada \(PENDING\)")):
            _, txt = self.todo(*args)
            lineas = txt.strip().splitlines()
            self.assertEqual(len(lineas), 15)
            for linea, (nombre, idioma) in zip(lineas, CLAVES):
                self.assertRegex(linea, r"^%s\s+%s\s+%s$" % (nombre, idioma, "APPROVED" if idioma == "es" else resto))
        self.assertEqual([(p["cuerpo"]["name"], p["cuerpo"]["language"]) for p in self.g.posts], CLAVES[5:])

    def test_el_error_tambien_dice_el_idioma(self):
        self.g.existentes = [{"name": n, "language": i, "status": "APPROVED"} for n, i in CLAVES if i != "fr"]
        self.g.error_post = (400, {"error": {"message": "no", "code": 100}})
        cod, txt = self.todo("--crear")
        self.assertEqual(cod, 1)
        self.assertRegex(txt, r"pago_avisado\s+fr\s+ERROR")


class PruebasFallos(Base):
    def test_sin_token_mensaje_claro_y_salida_1(self):
        cod, txt = self.todo(env={"WA_TOKEN": None})
        self.assertEqual(cod, 1)
        self.assertIn("WA_TOKEN", txt)
        self.assertEqual(self.g.gets, [])

    def test_sin_waba_mensaje_claro_y_salida_1(self):
        cod, txt = self.todo(env={"WA_WABA_ID": ""})
        self.assertEqual(cod, 1)
        self.assertIn("WA_WABA_ID", txt)

    def test_version_o_waba_con_formato_raro(self):
        self.assertEqual(self.todo(env={"WA_API_VERSION": "../x"})[0], 1)
        self.assertEqual(self.todo(env={"WA_WABA_ID": "12/../3"})[0], 1)

    def test_error_al_leer_se_muestra_y_sale_1_sin_crear(self):
        self.g.error_get = (401, {"error": {"message": "Invalid OAuth access token", "code": 190}})
        cod, txt = self.todo("--crear")
        self.assertEqual(cod, 1)
        self.assertIn("190", txt)
        self.assertIn("Invalid OAuth", txt)
        self.assertEqual(self.g.posts, [])

    def test_meta_inalcanzable(self):
        self.g.cerrar()
        cod, txt = self.todo()
        self.assertEqual(cod, 1)
        self.assertIn("red", txt.lower())

    def test_no_sigue_un_next_hacia_otro_servidor(self):
        self.g.pagina = 1
        self.g.existentes = [{"name": "a", "language": "es", "status": "APPROVED"}, {"name": "b", "language": "es", "status": "APPROVED"}]
        orig = self.g.srv.RequestHandlerClass.do_GET

        def malo(h):
            h.send_response(200)
            b = json.dumps({"data": [], "paging": {"next": "http://127.0.0.2:1/robar"}}).encode()
            h.send_header("Content-Length", str(len(b)))
            h.end_headers()
            h.wfile.write(b)
        self.g.srv.RequestHandlerClass.do_GET = malo
        self.addCleanup(setattr, self.g.srv.RequestHandlerClass, "do_GET", orig)
        cod, txt = self.todo()
        self.assertEqual(cod, 1)

    def test_el_guion_sin_token_como_proceso(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("WA_")}
        r = subprocess.run([sys.executable, "-I", os.path.join(AQUI, "..", "alta_plantillas.py")], env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 1)
        self.assertIn("WA_TOKEN", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
