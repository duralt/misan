#!/usr/bin/env python3
"""Manda un aviso del vigilante con el SMTP del .env del entorno.

    python3 -I vigilante_correo.py <.env> <archivo-destinatario> <asunto> <texto>

Solo biblioteca estándar. Nunca imprime la dirección, la clave ni el texto de un error de SMTP
(puede llevar direcciones): únicamente una causa fija.
"""
import re
import smtplib
import ssl
import sys
from email.message import EmailMessage
from email.utils import formataddr, formatdate, make_msgid

LOCALES = ("127.0.0.1", "localhost", "::1")


def leer_env(ruta):
    valores = {}
    with open(ruta, encoding="utf-8") as f:
        for linea in f:
            m = re.match(r"([A-Z0-9_]+)=(.*)$", linea.rstrip("\n"))
            if m:
                v = m.group(2)
                if len(v) >= 2 and v[0] == v[-1] == "'":
                    v = v[1:-1]
                valores.setdefault(m.group(1), v)
    return valores


def enviar(env, destino, asunto, texto):
    host, remitente = env.get("SMTP_HOST", ""), env.get("SMTP_SENDER", "")
    if not host or not remitente:
        return "el entorno no tiene SMTP configurado"
    puerto = int(env.get("SMTP_PORT") or 587)
    usuario, clave = env.get("SMTP_USER", ""), env.get("SMTP_PASS", "")

    msg = EmailMessage()
    msg["From"] = formataddr((env.get("SMTP_SENDER_NAME") or "MiSan", remitente))
    msg["To"] = destino
    msg["Subject"] = asunto
    msg["Date"] = formatdate()
    msg["Message-ID"] = make_msgid(domain=remitente.rsplit("@", 1)[-1])
    msg.set_content(texto)

    contexto = ssl.create_default_context()
    if puerto == 465:
        servidor = smtplib.SMTP_SSL(host, puerto, timeout=15, context=contexto)
    else:
        servidor = smtplib.SMTP(host, puerto, timeout=15)
    with servidor:
        if puerto != 465:
            servidor.ehlo()
            if servidor.has_extn("starttls"):
                servidor.starttls(context=contexto)
                servidor.ehlo()
            elif usuario and host not in LOCALES:
                return "el servidor de correo no ofrece cifrado: no se mandó la clave"
        if usuario and servidor.has_extn("auth"):
            servidor.login(usuario, clave)
        servidor.send_message(msg)
    return None


def main():
    try:
        with open(sys.argv[2], encoding="utf-8") as f:
            destino = f.readline().strip()
        causa = enviar(leer_env(sys.argv[1]), destino, sys.argv[3], sys.argv[4])
    except smtplib.SMTPAuthenticationError:
        causa = "el servidor de correo rechazó el usuario o la clave"
    except (smtplib.SMTPRecipientsRefused, smtplib.SMTPSenderRefused):
        causa = "el servidor de correo rechazó el remitente o el destinatario"
    except ssl.SSLError:
        causa = "falló el cifrado con el servidor de correo"
    except (smtplib.SMTPException, OSError):
        causa = "no se pudo entregar al servidor de correo"
    except Exception:
        causa = "error no reconocido al preparar el correo"
    if causa:
        print("CAUSA: " + causa)
        sys.exit(1)


if __name__ == "__main__":
    main()
