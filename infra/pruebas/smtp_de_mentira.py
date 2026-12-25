#!/usr/bin/env python3
"""SMTP de mentira (solo para pruebas): sin cifrado ni clave, guarda cada correo en un archivo numerado.

    python3 -I smtp_de_mentira.py <puerto> <carpeta>
"""
import itertools
import os
import socketserver
import sys

carpeta = sys.argv[2]
numero = itertools.count(1)


class Manejador(socketserver.StreamRequestHandler):
    def responder(self, texto):
        self.wfile.write((texto + "\r\n").encode())

    def handle(self):
        self.responder("220 mentira")
        while True:
            linea = self.rfile.readline()
            if not linea:
                return
            orden = linea.decode("utf-8", "replace").strip().upper()
            if orden.startswith("DATA"):
                self.responder("354 adelante")
                cuerpo = []
                for fila in iter(self.rfile.readline, b""):
                    if fila in (b".\r\n", b".\n"):
                        break
                    cuerpo.append(fila)
                destino = os.path.join(carpeta, "%03d.eml" % next(numero))
                with open(destino + ".tmp", "wb") as f:
                    f.write(b"".join(cuerpo))
                os.rename(destino + ".tmp", destino)
                self.responder("250 recibido")
            elif orden.startswith("QUIT"):
                self.responder("221 adios")
                return
            else:
                self.responder("250 ok")


socketserver.TCPServer.allow_reuse_address = True
with socketserver.ThreadingTCPServer(("127.0.0.1", int(sys.argv[1])), Manejador) as s:
    s.serve_forever()
