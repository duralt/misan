"""Manda el correo de alarma cuando «Servidor · salud» falla.

Lee del entorno SMTP_PASS (ZeptoMail) y ALERTA_PARA (a quién avisar; solo vive como secreto).
No escribe la dirección en el registro: el repositorio es público.
"""
import os
import smtplib
import ssl
from email.message import EmailMessage

para = os.environ["ALERTA_PARA"].strip()
repo = os.environ.get("GITHUB_REPOSITORY", "")
corrida = os.environ.get("GITHUB_RUN_ID", "")
m = EmailMessage()
m["From"] = "MiSan <codigos@misan.do>"
m["To"] = para
m["Subject"] = "MiSan: el servidor necesita atención"
m.set_content(
    "La revisión automática del servidor de MiSan acaba de fallar.\n\n"
    "Puede ser la app, la base de datos, el disco o las copias.\n"
    f"Detalle: https://github.com/{repo}/actions/runs/{corrida}\n\n"
    "Este aviso llega una sola vez por problema: cuando la revisión vuelva a pasar y falle de nuevo, llegará otro.\n"
)
with smtplib.SMTP("smtp.zeptomail.com", 587, timeout=30) as s:
    s.starttls(context=ssl.create_default_context())
    s.login("emailapikey", os.environ["SMTP_PASS"])
    s.send_message(m)
print("Aviso enviado.")
