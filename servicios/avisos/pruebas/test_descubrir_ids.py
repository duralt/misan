"""Pruebas de descubrir_ids.py contra un Graph API de mentira en 127.0.0.1 (nada sale a internet).
Corren con:  python3 -I servicios/avisos/pruebas/test_descubrir_ids.py"""
import http.server
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, ".."))
import descubrir_ids as D  # noqa: E402

TOKEN = "token-de-prueba-xyz"
APP, SECRETO = "7770001", "secreto-de-app-abc"
WABA_PRUEBA, WABA_REAL, NEGOCIO = "1110001", "2220002", "3330003"
TEL_PRUEBA, TEL_REAL = "4440004", "5550005"
NUM_PRUEBA, NUM_REAL = "+1 555 000 0001", "+1 829 000 0001"      # inventados


def alcances(*ids):
    return [{"scope": "whatsapp_business_management", "target_ids": list(ids)},
            {"scope": "whatsapp_business_messaging", "target_ids": list(ids)},
            {"scope": "business_management", "target_ids": ["999999"]}]


class GraphFalso:
    def __init__(self):
        self.debug = {"data": {"granular_scopes": alcances(WABA_PRUEBA, WABA_REAL)}}
        self.debug_error = None
        self.negocio = {"data": [{"id": WABA_PRUEBA}, {"id": WABA_REAL}]}
        self.numeros = {WABA_PRUEBA: [{"id": TEL_PRUEBA, "display_phone_number": NUM_PRUEBA, "verified_name": "Test Number"}],
                        WABA_REAL: [{"id": TEL_REAL, "display_phone_number": NUM_REAL, "verified_name": "Nombre Inventado"}]}
        self.suscritas = {"data": []}
        self.error_numeros = None
        self.gets, self.posts = [], []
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
                partes = u.path.strip("/").split("/")          # v25.0 / id / recurso
                if partes[1] == "debug_token":
                    return self._json(*yo.debug_error) if yo.debug_error else self._json(200, yo.debug)
                if partes[2] == "owned_whatsapp_business_accounts":
                    return self._json(200, yo.negocio)
                if partes[2] == "phone_numbers":
                    if yo.error_numeros:
                        return self._json(*yo.error_numeros)
                    return self._json(200, {"data": yo.numeros.get(partes[1], [])})
                if partes[2] == "subscribed_apps":
                    return self._json(200, yo.suscritas)
                self._json(404, {"error": {"message": "no", "code": 100}})

            def do_POST(self):
                yo.posts.append({"ruta": self.path, "auth": self.headers.get("Authorization")})
                self._json(200, {"success": True})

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
        self.tmp = tempfile.mkdtemp()
        self.gh = os.path.join(self.tmp, "github_env")
        self.addCleanup(lambda: [os.remove(os.path.join(self.tmp, f)) for f in os.listdir(self.tmp)] and os.rmdir(self.tmp))

    def correr(self, *args, env=None):
        e = {"WA_TOKEN": TOKEN, "WA_API_BASE": self.g.url, "GITHUB_ENV": self.gh}
        e.update(env or {})
        e = {k: v for k, v in e.items() if v is not None}
        out, err = io.StringIO(), io.StringIO()
        cod = D.principal(list(args), e, out, err)
        return cod, out.getvalue(), err.getvalue()

    def todo(self, *args, **kw):
        cod, out, err = self.correr(*args, **kw)
        for secreto in (TOKEN, SECRETO):
            self.assertNotIn(secreto, out + err)
        return cod, out + err


class PruebasDescubrir(Base):
    def test_sin_token_sale_2(self):
        cod, txt = self.todo(env={"WA_TOKEN": None})
        self.assertEqual(cod, 2)
        self.assertIn("WA_TOKEN", txt)
        self.assertEqual(self.g.gets, [])

    def test_argumento_raro_sale_2(self):
        self.assertEqual(self.todo("--otra")[0], 2)

    def test_github_sin_archivo_sale_2(self):
        self.assertEqual(self.todo("--github", env={"GITHUB_ENV": ""})[0], 2)

    def test_elige_el_numero_real_entre_dos_cuentas(self):
        cod, txt = self.todo()
        self.assertEqual(cod, 0)
        self.assertEqual(txt.strip(), "Cuenta y número encontrados (número terminado en 0001).")
        for i in (WABA_PRUEBA, WABA_REAL, TEL_PRUEBA, TEL_REAL):
            self.assertNotIn(i, txt)
        self.assertFalse(os.path.exists(self.gh))
        d = self.g.gets[0]
        self.assertEqual(d["ruta"], "/v25.0/debug_token")
        self.assertEqual(d["q"]["input_token"], [TOKEN])
        self.assertEqual(d["q"]["access_token"], [TOKEN])
        self.assertEqual(d["auth"], "Bearer " + TOKEN)

    def test_con_app_usa_app_id_y_secreto_para_debug_token(self):
        self.todo(env={"WA_APP_ID": APP, "WA_APP_SECRET": SECRETO})
        self.assertEqual(self.g.gets[0]["q"]["access_token"], ["%s|%s" % (APP, SECRETO)])

    def test_pide_numeros_con_campos_y_limite(self):
        self.todo()
        n = [g for g in self.g.gets if g["ruta"].endswith("/phone_numbers")][0]
        self.assertEqual(n["q"]["fields"], ["id,display_phone_number,verified_name"])
        self.assertEqual(n["q"]["limit"], ["50"])

    def test_sin_granular_scopes_usa_el_negocio(self):
        self.g.debug = {"data": {}}
        cod, txt = self.todo(env={"WA_NEGOCIO_ID": NEGOCIO})
        self.assertEqual(cod, 0)
        r = [g for g in self.g.gets if "owned_whatsapp" in g["ruta"]][0]
        self.assertEqual(r["ruta"], "/v25.0/%s/owned_whatsapp_business_accounts" % NEGOCIO)
        self.assertEqual(r["q"]["fields"], ["id"])
        self.assertEqual(r["auth"], "Bearer " + TOKEN)

    def test_debug_token_que_falla_usa_el_negocio(self):
        self.g.debug_error = (400, {"error": {"message": "x", "code": 100}})
        self.assertEqual(self.todo(env={"WA_NEGOCIO_ID": NEGOCIO})[0], 0)

    def test_sin_cuentas_ni_negocio_falla(self):
        self.g.debug = {"data": {}}
        cod, txt = self.todo()
        self.assertEqual(cod, 1)
        self.assertIn("No encontré", txt)

    def test_ningun_numero_real(self):
        self.g.numeros[WABA_REAL] = []
        cod, txt = self.todo()
        self.assertEqual(cod, 1)
        self.assertIn("No encontré ningún número real", txt)

    def test_dos_numeros_reales_lista_solo_ultimas_cuatro(self):
        self.g.numeros[WABA_REAL].append({"id": "6660006", "display_phone_number": "+1 849 000 0002"})
        cod, txt = self.todo()
        self.assertEqual(cod, 1)
        self.assertIn("0001", txt)
        self.assertIn("0002", txt)
        for i in (WABA_REAL, TEL_REAL, "6660006", "18290000001", "829"):
            self.assertNotIn(i, txt)

    def test_error_de_meta_con_token_en_el_mensaje_no_lo_deja_pasar(self):
        self.g.error_numeros = (400, {"error": {"message": "mal %s y %s|%s" % (TOKEN, APP, SECRETO), "code": 190}})
        cod, txt = self.todo(env={"WA_APP_ID": APP, "WA_APP_SECRET": SECRETO})
        self.assertEqual(cod, 1)
        self.assertIn("190", txt)
        self.assertIn("***", txt)

    def test_github_enmascara_y_escribe_el_archivo(self):
        cod, out, err = self.correr("--github")
        self.assertEqual(cod, 0)
        lineas = out.strip().splitlines()
        self.assertEqual(lineas[:2], ["::add-mask::" + WABA_REAL, "::add-mask::" + TEL_REAL])
        self.assertEqual(lineas[2], "Cuenta y número encontrados (número terminado en 0001).")
        self.assertEqual(len(lineas), 3)
        with open(self.gh, encoding="utf-8") as f:
            self.assertEqual(f.read(), "WA_WABA_ID=%s\nWA_PHONE_ID=%s\n" % (WABA_REAL, TEL_REAL))
        self.assertNotIn(TOKEN, out + err)

    def test_suscribir_cuando_ya_esta(self):
        self.g.suscritas = {"data": [{"whatsapp_business_api_data": {"id": APP, "name": "x"}}]}
        cod, txt = self.todo("--suscribir", env={"WA_APP_ID": APP, "WA_APP_SECRET": SECRETO})
        self.assertEqual(cod, 0)
        self.assertIn("La app ya estaba suscrita a la cuenta.", txt)
        self.assertEqual(self.g.posts, [])

    def test_suscribir_cuando_falta(self):
        self.g.suscritas = {"data": [{"whatsapp_business_api_data": {"id": "123456"}}]}
        cod, txt = self.todo("--suscribir", env={"WA_APP_ID": APP})
        self.assertEqual(cod, 0)
        self.assertIn("La app quedó suscrita a la cuenta.", txt)
        self.assertEqual([p["ruta"] for p in self.g.posts], ["/v25.0/%s/subscribed_apps" % WABA_REAL])
        self.assertEqual(self.g.posts[0]["auth"], "Bearer " + TOKEN)

    def test_suscribir_sin_app_id_usa_si_la_lista_no_esta_vacia(self):
        self.g.suscritas = {"data": [{"whatsapp_business_api_data": {"id": "123456"}}]}
        self.assertIn("ya estaba", self.todo("--suscribir")[1])
        self.g.suscritas = {"data": []}
        self.assertIn("quedó suscrita", self.todo("--suscribir")[1])

    def test_meta_inalcanzable(self):
        self.g.cerrar()
        cod, txt = self.todo(env={"WA_NEGOCIO_ID": NEGOCIO})
        self.assertEqual(cod, 1)

    def test_el_guion_sin_token_como_proceso(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("WA_")}
        r = subprocess.run([sys.executable, "-I", os.path.join(AQUI, "..", "descubrir_ids.py")], env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 2)
        self.assertIn("WA_TOKEN", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
