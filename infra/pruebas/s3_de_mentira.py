#!/usr/bin/env python3
"""S3 de mentira para las pruebas: se porta como una llave de AWS que SOLO puede escribir y listar.

  python3 -I s3_de_mentira.py <puerto> <carpeta> <registro> [--con-lectura]

Se usa como PROXY HTTP (HTTP_PROXY) con «endpoint = http://s3.prueba.invalid»: así rclone habla con el
proveedor AWS de verdad (el bucket va en el nombre del servidor) sin salir de la máquina.

PutObject (simple y por partes) y ListObjects: permitidos. Leer un objeto (HEAD/GET), borrar, crear el bucket y
mandar una ACL distinta de bucket-owner-full-control (la única que admite un bucket con las ACL desactivadas): 403 (con --con-lectura, HEAD/GET sí). No comprueba la firma. En el registro queda una línea por
petición: método, ruta, nombres de los parámetros y código (nunca cabeceras con la llave).
"""
import hashlib
import os
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from xml.sax.saxutils import escape

PUERTO, RAIZ, REGISTRO = int(sys.argv[1]), sys.argv[2], sys.argv[3]
LECTURA = "--con-lectura" in sys.argv[4:]
BUCKET = "cubo-inventado"
OBJETOS = {}  # clave -> (bytes, etag)
PARTES = {}  # id de subida -> {número: bytes}


class S3(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def anotar(self, codigo):
        u = urllib.parse.urlsplit(self.path)
        params = ",".join(sorted(urllib.parse.parse_qs(u.query, keep_blank_values=True)))
        acl = self.headers.get("x-amz-acl", "-")
        sse = self.headers.get("x-amz-server-side-encryption", "-")
        with open(REGISTRO, "a") as f:
            f.write(f"{self.command} {u.path} [{params}] acl={acl} sse={sse} -> {codigo}\n")

    def responder(self, codigo, cuerpo=b"", cabeceras=()):
        self.anotar(codigo)
        self.send_response(codigo)
        for k, v in cabeceras:
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(cuerpo)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(cuerpo)

    def negar(self):
        x = b"<?xml version='1.0'?><Error><Code>AccessDenied</Code><Message>Access Denied</Message></Error>"
        self.responder(403, x, [("Content-Type", "application/xml")])

    def partes_ruta(self):
        u = urllib.parse.urlsplit(self.path)
        ruta = urllib.parse.unquote(u.path).lstrip("/")
        anfitrion = u.netloc or self.headers.get("Host", "")
        if anfitrion.endswith(".s3.prueba.invalid"):  # bucket en el nombre
            bucket, clave = anfitrion[: -len(".s3.prueba.invalid")], ruta
        else:
            bucket, _, clave = ruta.partition("/")
        return bucket, clave, urllib.parse.parse_qs(u.query, keep_blank_values=True)

    def cuerpo(self):
        return self.rfile.read(int(self.headers.get("Content-Length") or 0))

    def do_PUT(self):
        bucket, clave, q = self.partes_ruta()
        datos = self.cuerpo()
        acl = self.headers.get("x-amz-acl")
        if bucket != BUCKET or not clave or acl not in (None, "bucket-owner-full-control"):  # p. ej. crear el bucket
            return self.negar()
        etag = hashlib.md5(datos).hexdigest()
        if "partNumber" in q:
            PARTES.setdefault(q["uploadId"][0], {})[int(q["partNumber"][0])] = datos
        else:
            OBJETOS[clave] = (datos, etag)
            destino = os.path.join(RAIZ, clave)
            os.makedirs(os.path.dirname(destino), exist_ok=True)
            open(destino, "wb").write(datos)
        self.responder(200, cabeceras=[("ETag", f'"{etag}"')])

    def do_POST(self):
        bucket, clave, q = self.partes_ruta()
        self.cuerpo()
        if bucket != BUCKET or self.headers.get("x-amz-acl") not in (None, "bucket-owner-full-control"):
            return self.negar()
        if "uploads" in q:
            ident = f"subida{len(PARTES) + 1}"
            PARTES[ident] = {}
            x = f"<InitiateMultipartUploadResult><Bucket>{BUCKET}</Bucket><Key>{escape(clave)}</Key><UploadId>{ident}</UploadId></InitiateMultipartUploadResult>"
        elif "uploadId" in q:
            partes = PARTES.pop(q["uploadId"][0])
            datos = b"".join(partes[n] for n in sorted(partes))
            etag = hashlib.md5(b"".join(hashlib.md5(partes[n]).digest() for n in sorted(partes))).hexdigest() + f"-{len(partes)}"
            OBJETOS[clave] = (datos, etag)
            x = f"<CompleteMultipartUploadResult><Bucket>{BUCKET}</Bucket><Key>{escape(clave)}</Key><ETag>\"{etag}\"</ETag></CompleteMultipartUploadResult>"
        else:
            return self.negar()
        self.responder(200, x.encode(), [("Content-Type", "application/xml")])

    def do_GET(self):
        bucket, clave, q = self.partes_ruta()
        if bucket != BUCKET:
            return self.negar()
        if clave:
            return self.objeto(clave)
        prefijo = q.get("prefix", [""])[0]
        sep = q.get("delimiter", [""])[0]
        llaves, carpetas = [], set()
        for k in sorted(OBJETOS):
            if not k.startswith(prefijo):
                continue
            resto = k[len(prefijo):]
            if sep and sep in resto:
                carpetas.add(prefijo + resto.split(sep)[0] + sep)
            else:
                llaves.append(k)
        x = f"<ListBucketResult><Name>{BUCKET}</Name><Prefix>{escape(prefijo)}</Prefix><IsTruncated>false</IsTruncated>"
        for k in llaves:
            x += (f"<Contents><Key>{escape(k)}</Key><LastModified>2000-01-01T00:00:00.000Z</LastModified>"
                  f"<ETag>\"{OBJETOS[k][1]}\"</ETag><Size>{len(OBJETOS[k][0])}</Size></Contents>")
        for c in sorted(carpetas):
            x += f"<CommonPrefixes><Prefix>{escape(c)}</Prefix></CommonPrefixes>"
        self.responder(200, (x + "</ListBucketResult>").encode(), [("Content-Type", "application/xml")])

    def objeto(self, clave):
        if not LECTURA:
            return self.negar()
        if clave not in OBJETOS:
            return self.responder(404)
        datos, etag = OBJETOS[clave]
        self.responder(200, datos, [("ETag", f'"{etag}"'), ("Last-Modified", "Sat, 01 Jan 2000 00:00:00 GMT")])

    def do_HEAD(self):
        bucket, clave, _ = self.partes_ruta()
        if bucket != BUCKET:
            return self.negar()
        if not clave:
            return self.responder(200)
        self.objeto(clave)

    def do_DELETE(self):
        self.negar()


ThreadingHTTPServer(("127.0.0.1", PUERTO), S3).serve_forever()
