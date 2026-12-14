"""Servidor local de pruebas: sirve admin/ con la misma política de contenido que el servidor real."""
import json
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
POLITICA = ("default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; "
            "connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")


class Manejador(SimpleHTTPRequestHandler):
    entorno = "pruebas"

    def end_headers(self):
        self.send_header("Content-Security-Policy", POLITICA)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self):
        if self.path.split("?")[0] == "/config.json":
            cuerpo = json.dumps({"entorno": self.entorno, "anon": "llave-publica-de-prueba"}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(cuerpo)))
            self.end_headers()
            self.wfile.write(cuerpo)
            return
        super().do_GET()

    def log_message(self, *a):
        pass


def levantar(entorno="pruebas"):
    clase = type("M", (Manejador,), {"entorno": entorno})
    srv = ThreadingHTTPServer(("127.0.0.1", 0), partial(clase, directory=str(RAIZ)))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv, f"http://127.0.0.1:{srv.server_address[1]}"
