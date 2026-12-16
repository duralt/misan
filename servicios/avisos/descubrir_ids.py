#!/usr/bin/env python3
"""Descubre el id de la cuenta de WhatsApp Business (WABA) y el del número REAL (no el de prueba de Meta), a partir del token.

  python3 -I servicios/avisos/descubrir_ids.py                        # solo comprueba y dice si encontró cuenta y número
  python3 -I servicios/avisos/descubrir_ids.py --github               # además escribe WA_WABA_ID y WA_PHONE_ID en $GITHUB_ENV
  python3 -I servicios/avisos/descubrir_ids.py --github --suscribir   # además suscribe la app a la cuenta si no lo estaba

Variables de entorno: WA_TOKEN (obligatoria); WA_APP_ID y WA_APP_SECRET (opcionales, para debug_token);
WA_NEGOCIO_ID (opcional, camino de respaldo); WA_API_VERSION (por defecto v25.0); WA_API_BASE (solo pruebas).
Imprime solo «Cuenta y número encontrados (número terminado en NNNN).» y las líneas ::add-mask:: con --github.
Nunca imprime el token, el secreto de la app ni los identificadores (salvo en las líneas ::add-mask::).
Códigos de salida: 0 bien; 2 uso o entorno incompleto; 1 fallo de Meta o resultado ambiguo. Solo biblioteca estándar.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

ESPERA = 20
RE_VERSION = re.compile(r"^v[0-9]{1,3}\.[0-9]{1,2}$")
RE_ID = re.compile(r"^[0-9]{5,25}$")
ALCANCES = ("whatsapp_business_management", "whatsapp_business_messaging")


class Fallo(Exception):
    pass


def _sin_token(texto, secretos):
    texto = str(texto)
    for s in secretos:
        if s:
            texto = texto.replace(s, "***")
    return texto


def _error_de_meta(e, secretos):
    """Texto «código N: mensaje» a partir de un HTTPError de Meta (sin token)."""
    try:
        d = json.loads(e.read(65536))
        err = d.get("error", {}) if isinstance(d, dict) else {}
        detalle = err.get("message") or "sin mensaje"
        if err.get("error_user_msg"):
            detalle += " (%s)" % err["error_user_msg"]
        return "HTTP %s, código %s: %s" % (e.code, err.get("code", "?"), _sin_token(detalle, secretos))
    except Exception:  # noqa: BLE001
        return "HTTP %s" % e.code


class Graph:
    def __init__(self, base, token, extra_secretos=()):
        self.base, self.token = base.rstrip("/"), token
        self.secretos = [token] + [s for s in extra_secretos if s]
        self.host = urllib.parse.urlsplit(self.base).netloc

    def _pedir(self, url, post=False):
        if urllib.parse.urlsplit(url).netloc != self.host:
            raise Fallo("Meta mandó un enlace hacia otro servidor; no se sigue")
        req = urllib.request.Request(url, data=b"{}" if post else None, method="POST" if post else "GET")
        req.add_header("Authorization", "Bearer " + self.token)
        if post:
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=ESPERA) as r:
                d = json.loads(r.read(1048576))
        except urllib.error.HTTPError as e:
            raise Fallo(_error_de_meta(e, self.secretos)) from None
        except (OSError, ValueError) as e:
            raise Fallo("error de red o respuesta ilegible (%s)" % type(e).__name__) from None
        return d if isinstance(d, dict) else {}

    def get(self, version, ruta, params=None):
        q = "?" + urllib.parse.urlencode(params, safe=",|") if params else ""
        return self._pedir("%s/%s/%s%s" % (self.base, version, ruta, q))

    def post(self, version, ruta):
        return self._pedir("%s/%s/%s" % (self.base, version, ruta), post=True)

    def lista(self, version, ruta, params):
        url = "%s/%s/%s?%s" % (self.base, version, ruta, urllib.parse.urlencode(params, safe=","))
        vistas, todas = set(), []
        while url:
            if url in vistas:
                raise Fallo("la paginación de Meta da vueltas")
            vistas.add(url)
            d = self._pedir(url)
            todas.extend(x for x in d.get("data", []) if isinstance(x, dict))
            url = (d.get("paging") or {}).get("next")
        return todas


def cuentas_por_token(g, version, token, app_id, secreto):
    acceso = "%s|%s" % (app_id, secreto) if app_id and secreto else token
    d = g.get(version, "debug_token", {"input_token": token, "access_token": acceso})
    vistos = []
    for a in (d.get("data") or {}).get("granular_scopes") or []:
        if isinstance(a, dict) and a.get("scope") in ALCANCES:
            for i in a.get("target_ids") or []:
                i = str(i)
                if RE_ID.match(i) and i not in vistos:
                    vistos.append(i)
    return vistos


def cuentas_por_negocio(g, version, negocio):
    ids = []
    for x in g.lista(version, "%s/owned_whatsapp_business_accounts" % negocio, {"fields": "id", "limit": 50}):
        i = str(x.get("id") or "")
        if RE_ID.match(i) and i not in ids:
            ids.append(i)
    return ids


def solo_digitos(s):
    return re.sub(r"\D", "", str(s or ""))


def es_de_prueba(numero):
    return solo_digitos(numero.get("display_phone_number")).startswith("1555")


def principal(argv, env, out, err):
    args = set(argv)
    if not args <= {"--github", "--suscribir"}:
        print("uso: descubrir_ids.py [--github] [--suscribir]", file=err)
        return 2
    github, suscribir = "--github" in args, "--suscribir" in args
    token = (env.get("WA_TOKEN") or "").strip()
    app_id = (env.get("WA_APP_ID") or "").strip()
    secreto = (env.get("WA_APP_SECRET") or "").strip()
    negocio = (env.get("WA_NEGOCIO_ID") or "").strip()
    version = (env.get("WA_API_VERSION") or "v25.0").strip()
    base = (env.get("WA_API_BASE") or "https://graph.facebook.com").strip()      # solo para pruebas
    if not token:
        print("Falta WA_TOKEN (el token del usuario del sistema de Meta).", file=err)
        return 2
    if not RE_VERSION.match(version):
        print("WA_API_VERSION no tiene el formato vNN.N", file=err)
        return 2
    if app_id and not RE_ID.match(app_id):
        print("WA_APP_ID no es un número.", file=err)
        return 2
    if negocio and not RE_ID.match(negocio):
        print("WA_NEGOCIO_ID no es un número.", file=err)
        return 2
    u = urllib.parse.urlsplit(base)
    if not (u.scheme == "https" or (u.scheme == "http" and u.hostname in ("127.0.0.1", "localhost"))):
        print("WA_API_BASE no es válida", file=err)
        return 2
    archivo_env = (env.get("GITHUB_ENV") or "").strip()
    if github and not archivo_env:
        print("Con --github hace falta la variable GITHUB_ENV.", file=err)
        return 2

    g = Graph(base, token, [("%s|%s" % (app_id, secreto)) if app_id and secreto else "", secreto])
    try:
        cuentas = []
        try:
            cuentas = cuentas_por_token(g, version, token, app_id, secreto)
        except Fallo:
            cuentas = []
        if not cuentas and negocio:
            cuentas = cuentas_por_negocio(g, version, negocio)
        if not cuentas:
            print("No encontré ninguna cuenta de WhatsApp Business con ese token. "
                  "Revisa que el token tenga los permisos de WhatsApp o fija WA_NEGOCIO_ID.", file=err)
            return 1
        reales = []
        for waba in cuentas:
            for n in g.lista(version, "%s/phone_numbers" % waba, {"fields": "id,display_phone_number,verified_name", "limit": 50}):
                if RE_ID.match(str(n.get("id") or "")) and not es_de_prueba(n) and solo_digitos(n.get("display_phone_number")):
                    reales.append((waba, str(n["id"]), solo_digitos(n.get("display_phone_number"))))
        if not reales:
            print("No encontré ningún número real (solo los de prueba de Meta, o ninguno) en las cuentas del token.", file=err)
            return 1
        if len(reales) > 1:
            print("Encontré %d números reales (terminados en %s). Fija WA_WABA_ID y WA_PHONE_ID a mano en los secretos."
                  % (len(reales), ", ".join(r[2][-4:] for r in reales)), file=err)
            return 1
        waba, phone, digitos = reales[0]
        if github:
            print("::add-mask::" + waba, file=out)
            print("::add-mask::" + phone, file=out)
            try:
                with open(archivo_env, "a", encoding="utf-8") as f:
                    f.write("WA_WABA_ID=%s\nWA_PHONE_ID=%s\n" % (waba, phone))
            except OSError:
                print("No pude escribir en GITHUB_ENV.", file=err)
                return 1
        print("Cuenta y número encontrados (número terminado en %s)." % digitos[-4:], file=out)
        if suscribir:
            apps = g.lista(version, "%s/subscribed_apps" % waba, {"limit": 50})
            if app_id:
                ya = any(str((a.get("whatsapp_business_api_data") or {}).get("id") or a.get("id") or "") == app_id for a in apps)
            else:
                ya = bool(apps)
            if ya:
                print("La app ya estaba suscrita a la cuenta.", file=out)
            else:
                g.post(version, "%s/subscribed_apps" % waba)
                print("La app quedó suscrita a la cuenta.", file=out)
    except Fallo as e:
        print("ERROR: %s" % e, file=err)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(principal(sys.argv[1:], os.environ, sys.stdout, sys.stderr))
