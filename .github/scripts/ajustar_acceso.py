"""Lee (y, si se pide, ajusta) cómo manda Supabase el correo para entrar a MiSan.

Con SOLO_VER=true no cambia nada: enseña los ajustes que importan (nunca secretos ni el texto completo).
Con SOLO_VER=false pone el correo con un código de 6 cifras en vez de un enlace, en los dos correos
que usa «entrar con código»: el de quien ya tiene cuenta y el de quien entra por primera vez.
"""
import json
import os
import sys
import urllib.error
import urllib.request

REF = os.environ["SUPABASE_PROJECT_ID"]
TOKEN = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
SOLO_VER = os.environ.get("SOLO_VER", "true").lower() != "false"
URL = f"https://api.supabase.com/v1/projects/{REF}/config/auth"
CAB = {"Authorization": f"Bearer {TOKEN}", "User-Agent": "misan-ci", "Content-Type": "application/json"}

ASUNTO = "Tu código para entrar a MiSan"
CUERPO = (
    "<h2>MiSan</h2>"
    "<p>Tu código para entrar es:</p>"
    "<p style=\"font-size:28px;font-weight:700;letter-spacing:4px\">{{ .Token }}</p>"
    "<p>Vale por una hora. Si no lo pediste, no hagas nada.</p>"
)


def llamar(metodo, cuerpo=None):
    datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
    r = urllib.request.Request(URL, data=datos, headers=CAB, method=metodo)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        sys.exit(f"Supabase respondió {e.code} al {metodo} de los ajustes de acceso")


def resumen(c):
    """Solo lo que importa para entrar; nada secreto."""
    def trae_codigo(clave):
        return "{{ .Token }}" in (c.get(clave) or "")
    return {
        "site_url": c.get("site_url"),
        "altas_cerradas": c.get("disable_signup"),
        "entrar_por_correo": c.get("external_email_enabled"),
        "correo_sin_confirmar": c.get("mailer_autoconfirm"),
        "cifras_del_codigo": c.get("mailer_otp_length"),
        "codigo_vale_segundos": c.get("mailer_otp_exp"),
        "correos_por_hora": c.get("rate_limit_email_sent"),
        "correo_propio_smtp": bool(c.get("smtp_host")),
        "asunto_ya_tiene_cuenta": c.get("mailer_subjects_magic_link"),
        "asunto_primera_vez": c.get("mailer_subjects_confirmation"),
        "correo_ya_tiene_cuenta_trae_codigo": trae_codigo("mailer_templates_magic_link_content"),
        "correo_primera_vez_trae_codigo": trae_codigo("mailer_templates_confirmation_content"),
    }


if not TOKEN:
    sys.exit("Falta el secreto SUPABASE_ACCESS_TOKEN")
antes = llamar("GET")
print("AJUSTES DE ACCESO (antes):")
print(json.dumps(resumen(antes), ensure_ascii=False, indent=2))
if SOLO_VER:
    print("::notice::ACCESO: solo se miró; no se cambió nada.")
    sys.exit(0)
despues = llamar("PATCH", {
    "mailer_otp_length": 6,
    "mailer_subjects_magic_link": ASUNTO,
    "mailer_templates_magic_link_content": CUERPO,
    "mailer_subjects_confirmation": ASUNTO,
    "mailer_templates_confirmation_content": CUERPO,
})
print("AJUSTES DE ACCESO (después):")
r = resumen(despues)
print(json.dumps(r, ensure_ascii=False, indent=2))
bien = r["cifras_del_codigo"] == 6 and r["correo_ya_tiene_cuenta_trae_codigo"] and r["correo_primera_vez_trae_codigo"]
if not bien:
    sys.exit("Los ajustes no quedaron como se pidió")
print("::notice::ACCESO: el correo para entrar ahora manda un código de 6 cifras.")
