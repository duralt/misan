#!/usr/bin/env python3
"""Servicio «avisos» de MiSan: entrega por la WhatsApp Cloud API oficial de Meta.

Dos tareas en un solo proceso:
  1. Webhook (GET/POST /wa/webhook): comprueba la firma de Meta, pasa los mensajes entrantes a la base
     (wa_recibir), los estados de entrega (wa_entrega) y los estados de plantilla (wa_plantilla en español,
     wa_plantilla_idioma en inglés y francés).
  2. Bucle cada 20 s: wa_tomar_idioma (o wa_tomar si la base es vieja) -> envío de la plantilla -> wa_resultado.

La base decide qué se manda y a quién; este servicio solo entrega. Biblioteca estándar y, para hablar con
Postgres, psycopg (que se importa solo cuando de verdad se conecta, así las pruebas no lo necesitan).

Reglas que este archivo cumple (ver LEEME.md):
  - En WA_MODO=simulado no sale ninguna petición hacia Meta.
  - Los registros llevan solo ids, estados y códigos de error: nunca teléfonos completos, textos ni llaves.
"""
import collections
import hashlib
import hmac
import http.client
import http.server
import json
import logging
import os
import re
import signal
import sys
import threading
import time
import urllib.parse
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

log = logging.getLogger("avisos")

ESTADOS_ENTREGA = ("delivered", "read", "failed")
RE_TELEFONO = re.compile(r"^[0-9]{6,20}\Z")
RE_PLANTILLA = re.compile(r"^[a-z0-9_]{1,64}\Z")
RE_ESTADO_PLANTILLA = re.compile(r"^[a-z_]{1,32}\Z")
RE_PARAMETRO = re.compile(r"^[a-z_][a-z0-9_]{0,63}\Z")
RE_RETO = re.compile(r"^[A-Za-z0-9._-]{1,128}\Z")
PLANTILLAS_PROPIAS = ("recordatorio_pago", "te_toca_cobrar", "pago_confirmado", "pago_avisado", "pago_avisado_org")
IDIOMAS = ("es", "en", "fr")       # códigos EXACTOS de Meta que usa MiSan (en_US, es_DO… no son nuestros)
SIN_FUNCION = "42883"             # SQLSTATE undefined_function: la base aún no tiene esa función
RE_LARGO = re.compile(r"[0-9]{1,9}")
RE_ACCION = re.compile(r"[a-z_]{1,30}")
MAX_MALOS_POR_HORA = 5
RE_VERSION = re.compile(r"^v[0-9]{1,3}\.[0-9]{1,2}\Z")
MAX_LOTES_POR_CICLO = 50
CADA_PLANTILLAS_S = 900          # cada cuánto se le pregunta a Meta el estado de las plantillas
PLAZO_CONSUMO_S = 8              # tiempo de espera de cada consulta de consumo a Meta (no frena la entrega más que esto)
CADA_CONSUMO_S = 1800            # cada cuánto se le pregunta a Meta el consumo del mes (mensajes y costo)
UTC_RD = timedelta(hours=-4)     # República Dominicana: UTC−4 fijo, sin horario de verano
MAX_BOTON_TEXTO = 1024           # límite de Meta para el cuerpo de un mensaje interactivo
RE_CODIGO_META = re.compile(r"^[A-Za-z0-9_]{1,40}\Z")
RE_MONEDA = re.compile(r"^[A-Z]{3}\Z")
RE_WABA = re.compile(r"^[0-9]{5,25}\Z")
MAX_TEXTO_ENTRANTE = 500
RE_BSUID = re.compile(r"^[A-Z]{2}\.[A-Za-z0-9]{1,128}\Z")
RE_ID_SEGURO = re.compile(r"^[A-Za-z0-9._=+-]{1,200}\Z")
MAX_CAMPOS_REGISTRADOS = 10


class ErrorConfig(Exception):
    pass


class ErrorBase(Exception):
    """La base no respondió o rechazó la llamada. El texto lleva solo el tipo de error y su código SQLSTATE.
    transitorio=True: conexión, base sin lista o función aún sin subir (conviene que Meta reintente).
    transitorio=False: una función lanzó una excepción de negocio (dato_invalido…); repetirlo no la arregla."""

    def __init__(self, msg="", transitorio=True, sqlstate=None):
        super().__init__(msg)
        self.transitorio = transitorio
        self.sqlstate = sqlstate


def sanear(valor, largo):
    """Para registrar algo que viene del cuerpo: solo [a-z_] y acotado. Vacío o no texto: «?»."""
    if not isinstance(valor, str):
        return "?"
    return re.sub(r"[^a-z_]", "", valor.lower())[:largo] or "?"


def corto(ident):
    """Resumen de un id de mensaje de Meta para el registro: un wamid lleva el teléfono dentro (base64), así que nunca va en claro.
    El mismo id da siempre el mismo resumen (sirve para casar un envío con su estado)."""
    return "h:" + hashlib.sha256(str(ident).encode("utf-8", "replace")).hexdigest()[:10]


def enmascarar(ident):
    """Para el registro. Teléfono: «•••1234». BSUID: «u:•••» + últimos 4 (solo si lo de después del punto es largo; si no, sin cola)."""
    if isinstance(ident, str) and RE_BSUID.match(ident):
        resto = ident.split(".", 1)[1]
        n = min(4, len(resto) // 4) if len(resto) >= 8 else 0     # nunca más de la cuarta parte, máx. 4
        return "u:•••" + (resto[-n:] if n else "")
    t = "".join(c for c in str(ident or "") if c.isdigit())
    return "•••" + t[-4:] if len(t) >= 6 else "•••"


def identidad(m):
    """(telefono, bsuid) de un mensaje entrante; cada uno es None si no viene o no tiene la forma esperada.
    `from` con forma de BSUID se trata como BSUID; `from_user_id` válido manda sobre él."""
    origen, uid = m.get("from"), m.get("from_user_id")
    origen = origen if isinstance(origen, str) else ""
    uid = uid if isinstance(uid, str) else ""
    tel = origen if RE_TELEFONO.match(origen) else None
    bsuid = uid if RE_BSUID.match(uid) else (origen if RE_BSUID.match(origen) else None)
    return tel, bsuid


def destino_meta(ident):
    """Campo de Meta para mandar a esta identidad: {'to': dígitos} o {'recipient': BSUID}; None si no es ninguna.
    Nunca los dos (si van los dos, Meta usa «to»)."""
    ident = ident if isinstance(ident, str) else ""
    if RE_TELEFONO.match(ident):
        return {"to": ident}
    if RE_BSUID.match(ident):
        return {"recipient": ident}
    return None


@dataclass
class Config:
    modo: str = "simulado"
    token: str = ""
    phone_id: str = ""
    waba_id: str = ""               # opcional: sin él el estado de las plantillas solo llega por webhook
    app_secret: str = ""
    verify_token: str = ""
    api_version: str = "v25.0"
    dsn: str = ""
    api_base: str = "https://graph.facebook.com"
    puerto: int = 8080
    intervalo: float = 20.0
    max_cuerpo: int = 262144
    lote: int = 20
    max_conexiones: int = 64        # conexiones simultáneas al webhook; la que pase se cierra enseguida
    max_posts: int = 12             # POST leyendo o procesando a la vez; si está lleno, 503 sin leer el cuerpo
    plazo_cuerpo: float = 5.0       # plazo TOTAL para leer el cuerpo completo

    @classmethod
    def desde_entorno(cls, env):
        g = lambda k, d="": (env.get(k) or d).strip()  # noqa: E731
        c = cls(modo=g("WA_MODO", "simulado"), token=g("WA_TOKEN"), phone_id=g("WA_PHONE_ID"), waba_id=g("WA_WABA_ID"), app_secret=g("WA_APP_SECRET"),
                verify_token=g("WA_VERIFY_TOKEN"), api_version=g("WA_API_VERSION", "v25.0"), dsn=g("AVISOS_DSN"),
                api_base=g("WA_API_BASE", "https://graph.facebook.com").rstrip("/"))
        if c.modo not in ("simulado", "real"):
            raise ErrorConfig("WA_MODO debe ser «simulado» o «real»")
        if not c.dsn:
            raise ErrorConfig("falta AVISOS_DSN")
        if not RE_VERSION.match(c.api_version):
            raise ErrorConfig("WA_API_VERSION no tiene el formato vNN.N")
        u = urllib.parse.urlsplit(c.api_base)
        if not (u.scheme == "https" or (u.scheme == "http" and u.hostname in ("127.0.0.1", "localhost", "::1"))) or not u.hostname:
            raise ErrorConfig("WA_API_BASE debe ser https (o http solo hacia esta misma máquina)")
        if c.waba_id and not RE_WABA.match(c.waba_id):
            raise ErrorConfig("WA_WABA_ID debe ser solo números")
        if c.modo == "real":
            faltan = [k for k, v in (("WA_TOKEN", c.token), ("WA_PHONE_ID", c.phone_id), ("WA_APP_SECRET", c.app_secret),
                                     ("WA_VERIFY_TOKEN", c.verify_token)) if not v]
            if faltan:
                raise ErrorConfig("en modo real faltan: " + ", ".join(faltan))
        return c


def _es_transitorio(sqlstate):
    """Sin SQLSTATE (conexión caída) o de las clases de infraestructura: transitorio. Función o permiso que aún no
    existen (42883, 42501, 3F000, 42P01: la base todavía no se sube) también. Lo demás son excepciones de negocio."""
    if not sqlstate:
        return True
    return sqlstate[:2] in ("08", "53", "57", "58", "40", "55", "XX") or sqlstate in ("42883", "42501", "3F000", "42P01")


# ---------------------------------------------------------------- base de datos
class BasePg:
    """Llama a las funciones wa_* con el rol avisos_worker. Reconecta sola; una conexión a la vez."""

    def __init__(self, dsn):
        self.dsn = dsn
        self.con = None
        self.cierre = threading.Lock()
        self.sin_idioma = False          # True mientras la base no tenga wa_tomar_idioma (solo para anotarlo una vez)

    def _conectar(self):
        import psycopg
        from psycopg.rows import dict_row
        return psycopg.connect(self.dsn, autocommit=True, connect_timeout=5, row_factory=dict_row,
                               options="-c statement_timeout=15000 -c application_name=misan-avisos")

    def _correr(self, sql, params):
        with self.cierre:
            for intento in (1, 2):
                try:
                    if self.con is None or self.con.closed:
                        self.con = self._conectar()
                    with self.con.cursor() as cur:
                        cur.execute(sql, params)
                        return cur.fetchall() if cur.description else []
                except Exception as e:  # noqa: BLE001
                    try:
                        if self.con is not None:
                            self.con.close()
                    except Exception:  # noqa: BLE001
                        pass
                    self.con = None
                    estado = getattr(e, "sqlstate", None)
                    # un error de SQL (función que no existe, permiso) no se arregla reconectando
                    if intento == 2 or estado:
                        raise ErrorBase("%s%s" % (type(e).__name__, " sqlstate=%s" % estado if estado else ""),
                                        transitorio=_es_transitorio(estado), sqlstate=estado) from None

    def recibir(self, wa, texto, mensaje_id, usuario=None):
        r = self._correr("select public.wa_recibir(%s::text, %s::text, %s::text, %s::text) as r", (wa, texto, mensaje_id, usuario))
        v = r[0]["r"] if r else None
        return json.loads(v) if isinstance(v, str) else (v or {})

    def tomar(self, maximo):
        """Toma un lote. Primero prueba wa_tomar_idioma; con la base vieja (no existe) usa wa_tomar y todo va en español.
        Se vuelve a probar en cada llamada, así la base nueva se aprovecha sin reiniciar el servicio."""
        try:
            filas = self._correr("select id, destino, plantilla, datos, intentos, idioma from public.wa_tomar_idioma(%s::int)",
                                 (maximo,))
        except ErrorBase as e:
            if e.sqlstate != SIN_FUNCION:
                raise
            if not self.sin_idioma:
                log.warning("base sin wa_tomar_idioma: se usa wa_tomar (avisos en español)")
                self.sin_idioma = True
            filas = self._correr("select id, destino, plantilla, datos, intentos from public.wa_tomar(%s::int)", (maximo,))
            return [{**f, "idioma": "es"} for f in filas]
        self.sin_idioma = False
        return filas

    def resultado(self, id_, ok, wa_mensaje_id, error):
        self._correr("select public.wa_resultado(%s::bigint, %s::boolean, %s::text, %s::text)", (id_, ok, wa_mensaje_id, error))

    def entrega(self, wa_mensaje_id, estado, error):
        self._correr("select public.wa_entrega(%s::text, %s::text, %s::text)", (wa_mensaje_id, estado, error))

    def plantilla(self, nombre, estado):
        self._correr("select public.wa_plantilla(%s::text, %s::text)", (nombre, estado))

    def plantilla_idioma(self, nombre, idioma, estado):
        self._correr("select public.wa_plantilla_idioma(%s::text, %s::text, %s::text)", (nombre, idioma, estado))

    def usuario_cambio(self, anterior, actual):
        self._correr("select public.wa_usuario_cambio(%s::text, %s::text)", (anterior, actual))

    def numero_compartido(self, wa, usuario, telefono, mensaje_id):
        r = self._correr("select public.wa_numero_compartido(%s::text, %s::text, %s::text, %s::text) as r",
                         (wa, usuario, telefono, mensaje_id))
        v = r[0]["r"] if r else None
        return json.loads(v) if isinstance(v, str) else (v or {})

    def consumo_guardar(self, dias, estado):
        self._correr("select public.wa_consumo_guardar(%s::jsonb, %s::jsonb)", (json.dumps(dias), json.dumps(estado)))


# ---------------------------------------------------------------- servicio
class Servicio:
    def __init__(self, cfg, base):
        self.cfg = cfg
        self.base = base
        self.vistos = collections.OrderedDict()      # eventos ya procesados en este arranque (Meta repite)
        self.candado = threading.Lock()
        self.hilos = []
        self.parando = threading.Event()
        self.base_ok = None
        self.ultimo_ciclo = None
        self.esperas_resultado = (1, 5, 20)           # segundos entre reintentos de wa_resultado
        self.sin_anotar = collections.OrderedDict()   # id -> (ok, wa_mensaje_id, error): enviado pero sin anotar
        self.max_sin_anotar = 5000
        self.puerta_post = threading.BoundedSemaphore(cfg.max_posts)
        self.reloj = time.monotonic
        self.ahora_unix = time.time                   # reloj de pared (UNIX); las pruebas lo cambian
        self.plazo_consulta = 10.0                    # segundos máximos para preguntarle a Meta por las plantillas
        self.intentos_malos = collections.OrderedDict()   # hash del remitente -> instantes de codigo_invalido
        self.max_frenos = 10000
        self.sal = os.urandom(16)
        self.ultimo_rechazo = None                    # límite de líneas «webhook rechazado»: 1 por segundo
        self.rechazos_omitidos = 0

    def rechazo(self, motivo):
        """WARNING «webhook rechazado», como mucho una por segundo; las demás se cuentan y se anotan en la siguiente."""
        ahora = self.reloj()
        with self.candado:
            if self.ultimo_rechazo is not None and 0 <= ahora - self.ultimo_rechazo < 1.0:
                self.rechazos_omitidos += 1
                return
            omitidas, self.rechazos_omitidos, self.ultimo_rechazo = self.rechazos_omitidos, 0, ahora
        if omitidas:
            log.warning("webhook rechazado motivo=%s omitidas=%d", motivo, omitidas)
        else:
            log.warning("webhook rechazado motivo=%s", motivo)

    # ----- Meta
    def _post_meta(self, cuerpo):
        """(ok, wa_mensaje_id, error). Solo se llama en modo real."""
        u = urllib.parse.urlsplit(self.cfg.api_base)
        clase = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        ruta = "%s/%s/%s/messages" % (u.path.rstrip("/"), self.cfg.api_version, self.cfg.phone_id)
        try:
            con = clase(u.hostname, u.port, timeout=15)
            try:
                con.request("POST", ruta, body=json.dumps(cuerpo).encode(),
                            headers={"Authorization": "Bearer " + self.cfg.token, "Content-Type": "application/json"})
                r = con.getresponse()
                datos = r.read(65536)
                estado = r.status
            finally:
                con.close()
        except (OSError, http.client.HTTPException):
            return False, None, "red"
        try:
            d = json.loads(datos)
        except ValueError:
            d = {}
        if 200 <= estado < 300:
            m = d.get("messages") if isinstance(d, dict) else None
            wamid = m[0].get("id") if isinstance(m, list) and m and isinstance(m[0], dict) else None
            return (True, str(wamid), None) if wamid else (False, None, "sin_id")
        err = d.get("error") if isinstance(d, dict) else None
        codigo = err.get("code") if isinstance(err, dict) else None
        if isinstance(codigo, int) and not isinstance(codigo, bool):
            return False, None, "meta_%d" % codigo
        return False, None, "http_%d" % estado

    @staticmethod
    def _limpiar_parametro(v):
        t = re.sub(r"[\r\n\t]+", " ", str(v))
        t = re.sub(r" {2,}", " ", t).strip()[:1024]
        return t or "-"

    def _enviar(self, f):
        destino, plantilla, datos = str(f.get("destino") or ""), f.get("plantilla"), f.get("datos")
        if isinstance(datos, str):
            try:
                datos = json.loads(datos)
            except ValueError:
                datos = None
        if self.cfg.modo == "simulado":
            if not isinstance(datos, dict):
                raise ValueError("datos")
            return True, "simulado-%s" % f["id"], None
        quien = destino_meta(destino)
        if quien is None:
            return False, None, "destino_invalido"
        if not isinstance(plantilla, str) or not RE_PLANTILLA.match(plantilla) or not isinstance(datos, dict):
            raise ValueError("fila")
        parametros = []
        for k, v in datos.items():
            if not RE_PARAMETRO.match(str(k)):
                raise ValueError("parametro")
            parametros.append({"type": "text", "parameter_name": str(k), "text": self._limpiar_parametro(v)})
        idioma = f.get("idioma")
        if idioma not in IDIOMAS:
            idioma = "es"
        cuerpo = {"messaging_product": "whatsapp", **quien, "type": "template",
                  "template": {"name": plantilla, "language": {"code": idioma},
                               "components": [{"type": "body", "parameters": parametros}]}}
        return self._post_meta(cuerpo)

    def _enviar_texto(self, wa, texto):
        if self.cfg.modo == "simulado":
            return True, None
        quien = destino_meta(wa)
        if quien is None:
            return False, "destino_invalido"
        ok, _, err = self._post_meta({"messaging_product": "whatsapp", **quien, "type": "text",
                                      "text": {"preview_url": False, "body": texto}})
        return ok, err

    def _enviar_respuesta(self, wa, texto, boton=False):
        """Respuesta libre. Con boton=True sale como interactivo «request_contact_info»; si Meta lo rechaza (no 2xx)
        se reintenta UNA vez como texto simple. Devuelve (ok, error). En simulado no sale nada."""
        if self.cfg.modo == "simulado":
            return True, None
        if not boton:
            return self._enviar_texto(wa, texto)
        quien = destino_meta(wa)
        if quien is None:
            return False, "destino_invalido"
        ok, _, err = self._post_meta({"messaging_product": "whatsapp", "recipient_type": "individual", **quien, "type": "interactive",
                                      "interactive": {"type": "request_contact_info", "body": {"text": texto[:MAX_BOTON_TEXTO]},
                                                      "action": {"name": "request_contact_info"}}})
        if ok:
            return True, None
        if not (isinstance(err, str) and (err.startswith("meta_") or err.startswith("http_"))):
            return False, err                       # red o sin_id: no es un rechazo del interactivo
        log.warning("boton_rechazado codigo=%s", err)
        return self._enviar_texto(wa, texto)

    # ----- bucle de entrega
    def _guardar_resultado(self, id_, ok, wamid, error):
        """Anota el resultado. Si no se puede, queda en memoria como «enviado sin anotar» y NUNCA se reenvía
        mientras el proceso viva; cada vuelta del bucle vuelve a intentar anotarlo."""
        esperas = (0,) + tuple(self.esperas_resultado)
        for n, espera in enumerate(esperas):
            if n and self.parando.wait(espera):
                break
            try:
                self.base.resultado(id_, ok, wamid, error)
                return True
            except ErrorBase as e:
                log.error("resultado_sin_anotar id=%s intento=%d motivo=%s", id_, n + 1, e)
        self.sin_anotar[id_] = (ok, wamid, error)
        while len(self.sin_anotar) > self.max_sin_anotar:
            self.sin_anotar.popitem(last=False)
        return False

    def _reanotar(self):
        for id_, (ok, wamid, error) in list(self.sin_anotar.items()):
            try:
                self.base.resultado(id_, ok, wamid, error)
            except ErrorBase:
                continue
            self.sin_anotar.pop(id_, None)
            log.info("resultado_anotado_despues id=%s", id_)

    def _entregar(self, f):
        id_ = f.get("id")
        try:
            ok, wamid, error = self._enviar(f)
        except Exception as e:  # noqa: BLE001
            log.error("envio_inesperado id=%s tipo=%s", id_, type(e).__name__)
            ok, wamid, error = False, None, "error_interno"
        self._guardar_resultado(id_, ok, wamid, error)
        log.info("envio id=%s plantilla=%s a=%s ok=%s wamid=%s error=%s modo=%s", id_, f.get("plantilla"),
                 enmascarar(f.get("destino")), ok, corto(wamid) if wamid else "-", error or "-", self.cfg.modo)

    def ciclo(self):
        """Vacía la cola: toma lotes hasta que llegue uno incompleto. Nunca lanza."""
        total = 0
        try:
            self._reanotar()
            for _ in range(MAX_LOTES_POR_CICLO):
                filas = self.base.tomar(self.cfg.lote)
                self._cambio_base(True)
                for f in filas:
                    if self.parando.is_set():
                        return total
                    if f.get("id") in self.sin_anotar:
                        continue          # ya salió: solo falta anotarlo; reenviarlo se cobraría dos veces
                    self._entregar(f)
                    total += 1
                if len(filas) < self.cfg.lote:
                    break
        except ErrorBase as e:
            self._cambio_base(False, str(e))
        except Exception as e:  # noqa: BLE001
            log.error("ciclo_inesperado tipo=%s", type(e).__name__)
        finally:
            self.ultimo_ciclo = datetime.now(timezone.utc).isoformat(timespec="seconds")
        return total

    def _cambio_base(self, ok, motivo=""):
        if self.base_ok is not ok:
            if ok:
                log.info("base ok")
            else:
                log.error("base no responde motivo=%s", motivo)
        self.base_ok = ok

    def sincronizar_plantillas(self):
        """Le pregunta a Meta el estado de las plantillas propias y lo pasa a la base (Meta solo manda el webhook
        cuando el estado CAMBIA). Solo en modo real y con waba_id. Nunca lanza y nunca escribe el token."""
        if self.cfg.modo != "real" or not self.cfg.waba_id:
            return
        try:
            self._sincronizar_plantillas()
        except Exception as e:  # noqa: BLE001
            log.warning("plantillas_consulta_fallida motivo=%s", type(e).__name__)

    def _sincronizar_plantillas(self):
        u = urllib.parse.urlsplit(self.cfg.api_base)
        clase = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        ruta = "%s/%s/%s/message_templates?fields=name,status,language&limit=100" % (
            u.path.rstrip("/"), self.cfg.api_version, self.cfg.waba_id)
        try:
            con = clase(u.hostname, u.port, timeout=min(self.plazo_consulta, 10))
            try:
                con.request("GET", ruta, headers={"Authorization": "Bearer " + self.cfg.token})
                r = con.getresponse()
                datos = r.read(262144)
                estado = r.status
            finally:
                con.close()
        except (OSError, http.client.HTTPException):
            log.warning("plantillas_consulta_fallida motivo=red")
            return
        try:
            d = json.loads(datos)
        except ValueError:
            d = None
        if estado != 200:
            err = d.get("error") if isinstance(d, dict) else None
            codigo = err.get("code") if isinstance(err, dict) else None
            if isinstance(codigo, int) and not isinstance(codigo, bool):
                log.warning("plantillas_consulta_fallida motivo=meta_%d http=%d", codigo, estado)
            else:
                log.warning("plantillas_consulta_fallida motivo=http_%d", estado)
            return
        lista = d.get("data") if isinstance(d, dict) else None
        if not isinstance(lista, list):
            log.warning("plantillas_consulta_fallida motivo=forma_inesperada")
            return
        paging = d.get("paging")
        if isinstance(paging, dict) and paging.get("next"):
            log.warning("plantillas_consulta_incompleta motivo=paging_next (no se pagina)")
        for e in lista:
            if not isinstance(e, dict):
                continue
            nombre, idioma, estado_p = e.get("name"), e.get("language"), e.get("status")
            idioma = "es" if idioma is None else idioma
            if nombre not in PLANTILLAS_PROPIAS or idioma not in IDIOMAS:
                continue
            if not isinstance(estado_p, str) or not RE_ESTADO_PLANTILLA.match(estado_p.lower()):
                continue
            try:
                self._guardar_plantilla(nombre, idioma, estado_p.lower())
            except ErrorBase as ex:
                log.warning("plantillas_consulta_fallida motivo=base %s nombre=%s idioma=%s", ex, nombre, idioma)
                if ex.sqlstate == SIN_FUNCION or not ex.transitorio:
                    continue          # falta esa función o la rechazó: las demás sí se pueden anotar
                return                # la base no responde: se reintenta en la próxima consulta
            log.info("plantilla nombre=%s idioma=%s estado=%s origen=consulta", nombre, idioma, estado_p.lower())

    # ----- consumo de WhatsApp (mensajes y costo del mes, para el panel)
    def _get_meta(self, ruta_consulta):
        """GET a Graph API con el token en la cabecera. Devuelve (estado, json|None). Lanza OSError/HTTPException si no hay red."""
        u = urllib.parse.urlsplit(self.cfg.api_base)
        clase = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        ruta = "%s/%s/%s" % (u.path.rstrip("/"), self.cfg.api_version, ruta_consulta)
        con = clase(u.hostname, u.port, timeout=PLAZO_CONSUMO_S)
        try:
            con.request("GET", ruta, headers={"Authorization": "Bearer " + self.cfg.token})
            r = con.getresponse()
            datos = r.read(262144)
            estado = r.status
        finally:
            con.close()
        try:
            d = json.loads(datos)
        except ValueError:
            d = None
        return estado, d

    @staticmethod
    def _motivo_http(estado, d):
        err = d.get("error") if isinstance(d, dict) else None
        codigo = err.get("code") if isinstance(err, dict) else None
        if isinstance(codigo, int) and not isinstance(codigo, bool):
            return "meta_%d" % codigo
        return "http_%d" % estado

    def inicio_de_mes_unix(self, ahora):
        """Primer instante del mes en curso en hora de República Dominicana (UTC−4), como UNIX."""
        rd = datetime.fromtimestamp(ahora, timezone.utc) + UTC_RD
        inicio = rd.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
        return int((inicio - UTC_RD).timestamp())

    @staticmethod
    def dia_rd(unix):
        return (datetime.fromtimestamp(unix, timezone.utc) + UTC_RD).date().isoformat()

    def agrupar_consumo(self, d):
        """pricing_analytics -> ([{dia, tipo, categoria, cantidad, costo}], puntos válidos). None si la forma no es la esperada."""
        pa = d.get("pricing_analytics") if isinstance(d, dict) else None
        bloques = pa.get("data") if isinstance(pa, dict) else None
        if not isinstance(bloques, list):
            return None
        suma, puntos = {}, 0
        for b in bloques:
            for p in _lista(b.get("data_points") if isinstance(b, dict) else None):
                if not isinstance(p, dict):
                    continue
                ini, tipo, cat = p.get("start"), p.get("pricing_type"), p.get("pricing_category")
                vol, costo = p.get("volume"), p.get("cost", 0)
                num = lambda x: isinstance(x, (int, float)) and not isinstance(x, bool) and x == x and abs(x) < 1e12  # noqa: E731
                # la base rechaza la tanda entera si una fila trae negativos: un punto así se salta aquí
                if not (num(ini) and num(vol) and num(costo) and vol >= 0 and costo >= 0 and isinstance(tipo, str) and isinstance(cat, str)
                        and RE_CODIGO_META.match(tipo) and RE_CODIGO_META.match(cat)):
                    continue
                k = (self.dia_rd(int(ini)), tipo, cat)
                a = suma.setdefault(k, [0, 0.0])
                a[0] += int(vol)
                a[1] += float(costo)
                puntos += 1
        filas = [{"dia": k[0], "tipo": k[1], "categoria": k[2], "cantidad": v[0], "costo": round(v[1], 6)}
                 for k, v in sorted(suma.items())]
        return filas, puntos

    def sincronizar_consumo(self):
        """Pregunta a Meta cuántos mensajes y cuánto costo lleva el mes y lo guarda con wa_consumo_guardar. Solo en modo real
        y con waba_id. Nunca lanza; un fallo deja UNA línea «consumo fallo=…» (sin llaves ni ids)."""
        if self.cfg.modo != "real" or not self.cfg.waba_id:
            return
        try:
            self._sincronizar_consumo()
        except Exception as e:  # noqa: BLE001
            log.warning("consumo fallo=%s", type(e).__name__)

    def _sincronizar_consumo(self):
        ahora = int(self.ahora_unix())
        s_, e_ = self.inicio_de_mes_unix(ahora), ahora
        campos = "pricing_analytics.start(%d).end(%d).granularity(DAILY).dimensions(PRICING_CATEGORY,PRICING_TYPE)" % (s_, e_)
        try:
            estado, d = self._get_meta("%s?fields=%s" % (self.cfg.waba_id, campos))
        except (OSError, http.client.HTTPException):
            log.warning("consumo fallo=red")
            return
        if estado != 200:
            log.warning("consumo fallo=%s", self._motivo_http(estado, d))
            return
        agrupado = self.agrupar_consumo(d)
        if agrupado is None:
            log.warning("consumo fallo=forma_inesperada")
            return
        dias, puntos = agrupado
        est = {}
        for ruta, claves in (("%s?fields=quality_rating,messaging_limit_tier" % self.cfg.phone_id,
                              (("calidad", "quality_rating", RE_CODIGO_META), ("limite", "messaging_limit_tier", RE_CODIGO_META))),
                             ("%s?fields=currency" % self.cfg.waba_id, (("moneda", "currency", RE_MONEDA),))):
            try:
                st, dd = self._get_meta(ruta)
            except (OSError, http.client.HTTPException):
                log.warning("consumo estado_omitido=red")
                continue
            if st != 200 or not isinstance(dd, dict):
                log.warning("consumo estado_omitido=%s", self._motivo_http(st, dd))
                continue
            for nombre, campo, patron in claves:
                v = dd.get(campo)
                if isinstance(v, str) and patron.match(v):
                    est[nombre] = v
        try:
            self.base.consumo_guardar(dias, est)
        except ErrorBase as ex:
            log.warning("consumo fallo=base %s", ex)
            return
        log.info("consumo ok dias=%d puntos=%d", len({f["dia"] for f in dias}), puntos)

    def bucle(self):
        log.info("bucle de entrega en marcha modo=%s cada=%ss", self.cfg.modo, self.cfg.intervalo)
        if self.cfg.modo == "real" and not self.cfg.waba_id:
            log.info("sin WA_WABA_ID: el estado de las plantillas solo llega por webhook")
        proxima = proxima_consumo = None
        while not self.parando.is_set():
            ahora = self.reloj()
            if proxima is None or ahora >= proxima:
                self.sincronizar_plantillas()
                proxima = ahora + CADA_PLANTILLAS_S
            self.ciclo()
            if proxima_consumo is None or ahora >= proxima_consumo:      # tras el primer ciclo de entrega, poco después de arrancar
                self.sincronizar_consumo()
                proxima_consumo = ahora + CADA_CONSUMO_S
            self.parando.wait(self.cfg.intervalo)

    def parar(self):
        self.parando.set()

    # ----- webhook
    def firma_valida(self, cuerpo, cabecera):
        if not self.cfg.app_secret or not cabecera:
            return False
        esperado = "sha256=" + hmac.new(self.cfg.app_secret.encode(), cuerpo, hashlib.sha256).hexdigest()
        return hmac.compare_digest(esperado.encode(), cabecera.encode("utf-8", "replace"))

    def reto_de_saludo(self, consulta):
        """Devuelve el reto si el saludo de Meta es válido; 'raro' si el reto trae caracteres no permitidos; None si no."""
        q = urllib.parse.parse_qs(consulta, keep_blank_values=True)
        uno = lambda k: (q.get(k) or [""])[0]  # noqa: E731
        esperado = self.cfg.verify_token
        if not esperado or uno("hub.mode") != "subscribe":
            return None
        if not hmac.compare_digest(uno("hub.verify_token").encode(), esperado.encode()):
            return None
        reto = uno("hub.challenge")
        return reto if RE_RETO.match(reto) else "raro"

    def _visto(self, clave):
        with self.candado:
            return clave in self.vistos

    def _marcar(self, clave):
        with self.candado:
            self.vistos[clave] = True
            while len(self.vistos) > 20000:
                self.vistos.popitem(last=False)

    def procesar(self, datos):
        """Pasa a la base lo que trae un webhook, evento por evento y aislados.
        Devuelve (respuestas libres por mandar [(wa, texto, con_boton)], hubo_fallo_transitorio)."""
        respuestas, estado = [], {"transitorio": False}
        self._resumen(datos)
        for entrada in _lista(datos.get("entry")):
            for cambio in _lista(entrada.get("changes") if isinstance(entrada, dict) else None):
                if not isinstance(cambio, dict):
                    continue
                valor = cambio.get("value") if isinstance(cambio.get("value"), dict) else {}
                campo = cambio.get("field")
                if campo == "messages":
                    self._mensajes(valor, respuestas, estado)
                elif campo == "message_template_status_update":
                    self._aislar("plantilla", valor.get("message_template_name"), estado, self._plantilla, valor)
                elif campo == "user_id_update":
                    self._cambios_usuario(valor, estado)
        return respuestas, estado["transitorio"]

    def _resumen(self, datos):
        """Una línea INFO por webhook válido: solo conteos y nombres de campo saneados (nada de ids ni teléfonos)."""
        cambios = mensajes = estados = contactos = 0
        campos = set()
        for entrada in _lista(datos.get("entry")):
            for cambio in _lista(entrada.get("changes") if isinstance(entrada, dict) else None):
                if not isinstance(cambio, dict):
                    continue
                cambios += 1
                campos.add(sanear(cambio.get("field"), 40))
                valor = cambio.get("value")
                if isinstance(valor, dict):
                    mensajes += len(_lista(valor.get("messages")))
                    estados += len(_lista(valor.get("statuses")))
                    contactos += len(_lista(valor.get("contacts")))
        lista = sorted(campos)
        lista = lista[:MAX_CAMPOS_REGISTRADOS] + (["..."] if len(lista) > MAX_CAMPOS_REGISTRADOS else [])
        log.info("webhook recibido objeto=%s cambios=%d campos=%s mensajes=%d estados=%d contactos=%d",
                 sanear(datos.get("object"), 40), cambios, ",".join(lista) or "-", mensajes, estados, contactos)

    def _ignorado_forma(self, parte, m):
        """forma_invalida con la parte que falla y la forma (nunca valores): tipo de «from», su largo y los nombres de las claves."""
        m = m if isinstance(m, dict) else {}
        origen = m.get("from")
        wa = "" if origen is None else str(origen)
        if not wa:
            forma = "ausente"
        elif RE_TELEFONO.match(wa):
            forma = "telefono"
        elif RE_BSUID.match(wa):
            forma = "bsuid"
        else:
            forma = "otro"
        claves = sorted({sanear(k, 20) for k in m if isinstance(k, str)})[:15]
        mid = str(m.get("id") or "")[:200]
        extra = " id=" + corto(mid) if mid and RE_ID_SEGURO.match(mid) else ""
        log.info("entrante_ignorado motivo=forma_invalida parte=%s from=%s largo_from=%d from_user_id=%s claves=%s%s",
                 parte, forma, min(len(wa), 999), "si" if m.get("from_user_id") else "no", ",".join(claves) or "-", extra)

    def _ignorado(self, motivo, mid=None):
        if mid and RE_ID_SEGURO.match(mid):
            log.info("entrante_ignorado motivo=%s id=%s", motivo, corto(mid))
        else:
            log.info("entrante_ignorado motivo=%s", motivo)

    def _aislar(self, tipo, ident, estado, f, *args):
        """Corre un evento; un fallo de la base no frena a los demás. Devuelve True si salió bien.
        De negocio: se anota solo el código y se sigue (repetirlo no sirve). Transitorio: se marca para el 503."""
        try:
            f(*args)
            return True
        except ErrorBase as e:
            if e.transitorio:
                estado["transitorio"] = True
                log.error("evento_pendiente tipo=%s id=%s motivo=%s", tipo, ident, e)
            else:
                log.error("evento_descartado tipo=%s id=%s motivo=%s", tipo, ident, e)
                return None
        return False

    def _frenado(self, wa):
        k = hashlib.sha256(self.sal + wa.encode()).digest()
        corte = self.reloj() - 3600
        with self.candado:
            v = self.intentos_malos.get(k)
            if v is None:
                return False
            while v and v[0] <= corte:
                v.pop(0)
            if not v:
                del self.intentos_malos[k]
            return len(v) >= MAX_MALOS_POR_HORA

    def _anotar_malo(self, wa):
        k = hashlib.sha256(self.sal + wa.encode()).digest()
        with self.candado:
            v = self.intentos_malos.setdefault(k, [])
            v.append(self.reloj())
            self.intentos_malos.move_to_end(k)
            while len(self.intentos_malos) > self.max_frenos:
                self.intentos_malos.popitem(last=False)

    def _mensajes(self, valor, respuestas, estado):
        pid = (valor.get("metadata") or {}).get("phone_number_id") if isinstance(valor.get("metadata"), dict) else None
        if self.cfg.phone_id and pid and str(pid) != self.cfg.phone_id:
            for _ in _lista(valor.get("messages")):
                self._ignorado("otro_numero")             # sin ningún identificador
            return
        for m in _lista(valor.get("messages")):
            if not isinstance(m, dict):
                self._ignorado_forma("mensaje", m)
                continue
            tipo_m = m.get("type")
            if tipo_m not in ("text", "contacts"):
                tipo = sanear(tipo_m, 20)
                if tipo == "?":
                    self._ignorado_forma("tipo", m)
                else:
                    self._ignorado("tipo_" + tipo, str(m.get("id") or "")[:200])
                continue
            es_contacto = tipo_m == "contacts"
            tel, bsuid = identidad(m)
            wa, mid = tel or bsuid, str(m.get("id") or "")[:200]     # wa: la identidad que se usa para frenar y responder
            if es_contacto:
                texto, cuerpo_ok = None, isinstance(m.get("contacts"), list)
            else:
                texto = (m.get("text") or {}).get("body") if isinstance(m.get("text"), dict) else None
                cuerpo_ok = isinstance(texto, str)
            if not wa or not mid or not cuerpo_ok:
                self._ignorado_forma("from" if not wa else "id" if not mid else "cuerpo", m)
                continue
            via = "ambos" if tel and bsuid else "telefono" if tel else "usuario"
            if self._visto(("m", mid)):
                self._ignorado("repetido", mid)
                continue
            numero = None
            if es_contacto:
                numero, motivo = self._numero_compartido(m["contacts"])
                if numero is None:
                    self._ignorado(motivo, mid)
                    continue
            clave = bsuid or tel                 # el freno es por persona: el BSUID manda siempre que venga
            if self._frenado(clave):
                self._marcar(("m", mid))
                log.warning("entrante_frenado id=%s de=%s", corto(mid), enmascarar(wa))
                continue
            r = {}

            def uno(tel=tel, bsuid=bsuid, mid=mid, texto=texto, numero=numero):
                if numero is not None:
                    r.update(self.base.numero_compartido(tel, bsuid, numero, mid) or {})
                else:
                    r.update(self.base.recibir(tel, texto[:MAX_TEXTO_ENTRANTE], mid, bsuid) or {})

            resultado = self._aislar("mensaje", corto(mid), estado, uno)
            if resultado is False:
                continue                      # transitorio: sin marcar, Meta lo reintenta
            self._marcar(("m", mid))
            if resultado is None:
                continue                      # de negocio: descartado
            accion = r.get("accion")
            accion = accion if isinstance(accion, str) and RE_ACCION.fullmatch(accion) else "?"
            responder = r.get("responder")
            log.info("entrante id=%s de=%s via=%s%s accion=%s responde=%s", corto(mid), enmascarar(wa), via,
                     " tipo=contacto" if es_contacto else "", accion, bool(responder))
            if accion == "codigo_invalido":
                self._anotar_malo(clave)
            if isinstance(responder, str) and responder:
                respuestas.append((wa, responder, not es_contacto and r.get("boton_numero") is True))
        for s_ in _lista(valor.get("statuses")):
            if not isinstance(s_, dict):
                continue
            wamid, est = str(s_.get("id") or "")[:200], s_.get("status")
            if not wamid or est not in ESTADOS_ENTREGA or self._visto(("s", wamid, est)):
                continue
            error = None
            errs = s_.get("errors")
            if isinstance(errs, list) and errs and isinstance(errs[0], dict):
                c = errs[0].get("code")
                if isinstance(c, int) and not isinstance(c, bool):
                    error = str(c)           # solo el código; el texto de Meta puede traer datos de la persona

            def dos(wamid=wamid, est=est, error=error):
                self.base.entrega(wamid, est, error)

            resultado = self._aislar("estado", corto(wamid), estado, dos)
            if resultado is False:
                continue
            self._marcar(("s", wamid, est))
            if resultado:
                log.info("estado id=%s estado=%s error=%s", corto(wamid), est, error or "-")

    @staticmethod
    def _numero_compartido(contactos):
        """(número, None) del contacto que la persona compartió con el botón; (None, motivo) si no hay.
        Solo vale un contacto con origin == «contact_request» exacto; uno reenviado a mano no prueba que el número sea suyo.
        Número: phones[0].wa_id si viene, si no phones[0].phone; solo dígitos, 6 a 20."""
        hay_otro_origen = False
        for c in contactos:
            if not isinstance(c, dict):
                continue
            if c.get("origin") != "contact_request":
                hay_otro_origen = hay_otro_origen or c.get("origin") is not None
                continue
            tels = _lista(c.get("phones"))
            p = tels[0] if tels and isinstance(tels[0], dict) else {}
            for bruto in (p.get("wa_id"), p.get("phone")):      # si wa_id no sirve, se prueba phone
                digitos = "".join(ch for ch in bruto[:40] if "0" <= ch <= "9") if isinstance(bruto, str) else ""
                if RE_TELEFONO.match(digitos):
                    return digitos, None
            return None, "contacto_sin_numero"
        return None, "contacto_reenviado" if hay_otro_origen else "contacto_sin_origen"

    def _plantilla(self, valor):
        nombre = valor.get("message_template_name")
        estado = str(valor.get("event") or "").lower()
        idioma = valor.get("message_template_language")
        idioma = "es" if idioma is None else idioma
        if nombre not in PLANTILLAS_PROPIAS or idioma not in IDIOMAS or not RE_ESTADO_PLANTILLA.match(estado):
            return
        self._guardar_plantilla(nombre, idioma, estado)
        log.info("plantilla nombre=%s idioma=%s estado=%s", nombre, idioma, estado)

    def _guardar_plantilla(self, nombre, idioma, estado):
        if idioma == "es":
            self.base.plantilla(nombre, estado)
        else:
            self.base.plantilla_idioma(nombre, idioma, estado)

    def _cambios_usuario(self, valor, estado):
        """user_id_update: Meta avisa que el BSUID de una persona cambió (value.user_id_update[].user_id.previous/current).
        Solo se pasa a la base si los dos tienen forma de BSUID."""
        eventos = [e for e in _lista(valor.get("user_id_update")) if isinstance(e, dict)]
        if not eventos and isinstance(valor.get("user_id"), dict):     # forma alternativa, por si Meta lo manda sin la lista
            eventos = [valor]
        for e in eventos:
            u = e.get("user_id") if isinstance(e.get("user_id"), dict) else {}
            antes, ahora = u.get("previous"), u.get("current")
            if not (isinstance(antes, str) and isinstance(ahora, str) and RE_BSUID.match(antes) and RE_BSUID.match(ahora)):
                log.info("usuario_cambio_ignorado motivo=forma_invalida")
                continue
            if self._visto(("u", antes, ahora)):
                continue

            def tres(antes=antes, ahora=ahora):
                self.base.usuario_cambio(antes, ahora)

            resultado = self._aislar("usuario_cambio", "u:" + corto(antes + ">" + ahora)[2:], estado, tres)
            if resultado is False:
                continue
            self._marcar(("u", antes, ahora))
            if resultado:
                log.info("usuario_cambio de=%s a=%s", enmascarar(antes), enmascarar(ahora))

    def _mandar_respuestas(self, respuestas):
        for wa, texto, boton in respuestas:
            try:
                ok, err = self._enviar_respuesta(wa, texto, boton)
            except Exception as e:  # noqa: BLE001
                ok, err = False, type(e).__name__
            log.info("respuesta a=%s ok=%s error=%s modo=%s", enmascarar(wa), ok, err or "-", self.cfg.modo)

    def lanzar_respuestas(self, respuestas):
        if not respuestas:
            return
        t = threading.Thread(target=self._mandar_respuestas, args=(respuestas,), daemon=True)
        with self.candado:
            self.hilos = [h for h in self.hilos if h.is_alive()] + [t]
            t.start()

    def esperar_respuestas(self):
        with self.candado:
            hilos = list(self.hilos)
        for h in hilos:
            h.join(10)

    def salud(self):
        return {"ok": True, "modo": self.cfg.modo, "base": self.base_ok, "ultimo_ciclo": self.ultimo_ciclo}

    def servidor(self, direccion):
        servicio = self

        class Manejador(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"
            timeout = 5
            server_version = "avisos"
            sys_version = ""

            def log_message(self, *a):
                pass

            def _responder(self, codigo, cuerpo=b"", tipo="text/plain; charset=utf-8", cerrar=True):
                self.send_response(codigo)
                self.send_header("Content-Type", tipo)
                self.send_header("Content-Length", str(len(cuerpo)))
                self.send_header("Cache-Control", "no-store")
                self.send_header("X-Content-Type-Options", "nosniff")
                if cerrar:
                    self.send_header("Connection", "close")
                    self.close_connection = True
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(cuerpo)
                    self.wfile.flush()

            def do_GET(self):
                u = urllib.parse.urlsplit(self.path)
                if u.path == "/wa/webhook":
                    reto = servicio.reto_de_saludo(u.query)
                    if reto is None:
                        return self._responder(403, b"no")
                    if reto == "raro":
                        return self._responder(400, b"reto no valido")
                    return self._responder(200, reto.encode())
                if u.path == "/wa/salud":
                    return self._responder(200, json.dumps(servicio.salud()).encode(), "application/json")
                self._responder(404, b"no encontrado")

            def do_POST(self):
                if urllib.parse.urlsplit(self.path).path != "/wa/webhook":
                    return self._responder(404, b"no encontrado")
                largo = self.headers.get("Content-Length")
                if largo is None:
                    servicio.rechazo("sin_longitud")
                    return self._responder(411, b"falta Content-Length")
                if not RE_LARGO.fullmatch(largo):          # solo dígitos ASCII (isdigit() acepta «²»)
                    servicio.rechazo("longitud_invalida")
                    return self._responder(400, b"largo no valido")
                if int(largo) > servicio.cfg.max_cuerpo:
                    servicio.rechazo("cuerpo_grande")
                    return self._responder(413, b"cuerpo demasiado grande")
                if not self.headers.get("X-Hub-Signature-256"):    # sin firma no se lee ni un byte del cuerpo
                    servicio.rechazo("sin_firma")
                    return self._responder(401, b"sin firma")
                if not servicio.puerta_post.acquire(blocking=False):
                    servicio.rechazo("ocupado")
                    return self._responder(503, b"ocupado")      # sin leer el cuerpo
                try:
                    self._post(int(largo))
                finally:
                    servicio.puerta_post.release()

            def _leer_cuerpo(self, n):
                """Lee n bytes con plazo TOTAL (no por lectura). None si se pasa."""
                limite = time.monotonic() + servicio.cfg.plazo_cuerpo
                partes, falta = [], n
                while falta > 0:
                    resto = limite - time.monotonic()
                    if resto <= 0:
                        return None
                    self.connection.settimeout(resto)
                    try:
                        trozo = self.rfile.read1(min(falta, 8192))
                    except OSError:
                        return None
                    if not trozo:
                        return None
                    partes.append(trozo)
                    falta -= len(trozo)
                return b"".join(partes)

            def _post(self, n):
                cuerpo = self._leer_cuerpo(n)
                if cuerpo is None:
                    log.warning("webhook cortado motivo=cuerpo_lento")
                    self.close_connection = True
                    return
                cab = self.headers.get("X-Hub-Signature-256")
                if not cab:
                    servicio.rechazo("sin_firma")
                    return self._responder(401, b"sin firma")
                if not servicio.firma_valida(cuerpo, cab):
                    servicio.rechazo("firma_invalida")
                    return self._responder(403, b"firma no valida")
                try:
                    datos = json.loads(cuerpo)
                    if not isinstance(datos, dict):
                        raise ValueError
                except ValueError:
                    servicio.rechazo("json_invalido")
                    return self._responder(400, b"json no valido")
                respuestas, transitorio = servicio.procesar(datos)
                if transitorio:
                    log.error("webhook con fallo transitorio de la base (Meta reintentará)")
                servicio.lanzar_respuestas(respuestas)     # en otro hilo: enviar la respuesta libre no hace esperar a Meta
                self._responder(503 if transitorio else 200, b"base no disponible" if transitorio else b"ok")

            def _no_permitido(self):
                self._responder(405, b"metodo no permitido", cerrar=True)

            do_PUT = do_DELETE = do_PATCH = do_OPTIONS = _no_permitido

        class Servidor(http.server.ThreadingHTTPServer):
            daemon_threads = True
            allow_reuse_address = True
            puerta = threading.BoundedSemaphore(max(1, servicio.cfg.max_conexiones))

            def process_request(self, request, client_address):
                if not self.puerta.acquire(blocking=False):
                    self.shutdown_request(request)         # tope de conexiones: se cierra enseguida
                    return
                try:
                    super().process_request(request, client_address)
                except BaseException:
                    self.puerta.release()
                    raise

            def process_request_thread(self, request, client_address):
                try:
                    super().process_request_thread(request, client_address)
                finally:
                    self.puerta.release()

        return Servidor(direccion, Manejador)


def _lista(x):
    return x if isinstance(x, list) else []


def principal(env=None):
    logging.basicConfig(stream=sys.stdout, level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    logging.Formatter.converter = time.gmtime
    try:
        cfg = Config.desde_entorno(env if env is not None else os.environ)
    except ErrorConfig as e:
        log.error("configuración no válida: %s", e)
        return 2
    servicio = Servicio(cfg, BasePg(cfg.dsn))
    httpd = servicio.servidor(("0.0.0.0", cfg.puerto))

    def apagar(*_):
        servicio.parar()
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, apagar)
    signal.signal(signal.SIGINT, apagar)
    hilo = threading.Thread(target=servicio.bucle, daemon=True)
    hilo.start()
    log.info("avisos escuchando en el puerto %d modo=%s", cfg.puerto, cfg.modo)
    httpd.serve_forever()
    hilo.join(10)
    log.info("avisos detenido")
    return 0


if __name__ == "__main__":
    sys.exit(principal())
