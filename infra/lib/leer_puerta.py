"""Lector del registro de acceso de Kong (contenedor «kong») para salud.sh y comprobar_puerta.sh.

Dos usos, los dos leen el registro por la entrada estándar y escriben líneas «ok|texto», «aviso|texto» o
«falla|texto». NUNCA escriben la dirección de un visitante: solo cuentas y veredictos (la salida es pública).

  leer_puerta.py registro <límite-por-minuto>
      Cuenta las peticiones frenadas por ritmo (429) y el pico de un mismo visitante en un minuto. No cuenta lo
      que viene de las direcciones de documentación 198.51.100.0/24 (la prueba de instalación) ni las
      peticiones sin cabecera X-Misan-Ip en el pico (son internas: salud, panel).
  leer_puerta.py clave <marca>
      Mira las peticiones de comprobación hechas a través de Caddy con ?marca=<marca>a|b|c y verifica que la
      cabecera X-Misan-Ip llegó a Kong con la dirección real del visitante y no con la de Caddy/Docker.

Formato de línea (compose.yml, log_format «misan»):
  <remote_addr> - <usuario> [<hora>] "<petición>" <estado> <bytes> "ip=<X-Misan-Ip>" kong_request_id: "<id>"
"""
import ipaddress
import re
import sys
from collections import Counter

RE_LINEA = re.compile(r'^(\S+) - \S+ \[([^\]]+)\] "([^"]*)" (\d{3}) \d+ "ip=([^"]*)"')
DOC = ipaddress.ip_network("198.51.100.0/24")   # RFC 5737: las que usa la prueba de instalación
FALSA = "203.0.113.99"                          # la «dirección» que la comprobación intenta colar desde el cliente (RFC 5737)


def direccion(txt):
    try:
        return ipaddress.ip_address(txt.strip())
    except ValueError:
        return None


def lineas(flujo):
    for crudo in flujo:
        m = RE_LINEA.match(crudo.strip())
        if m:
            yield m.group(1), m.group(2), m.group(3), int(m.group(4)), m.group(5)


def es_prueba(ip_txt):
    ip = direccion(ip_txt)
    return ip is not None and ip.version == 4 and ip in DOC


# ---------------------------------------------------------------- registro (salud)
def informe_registro(flujo, limite):
    leidas = 0
    n429 = 0
    por_minuto = Counter()
    for _remoto, hora, _peticion, estado, ip_txt in lineas(flujo):
        leidas += 1
        if es_prueba(ip_txt):
            continue
        if estado == 429:
            n429 += 1
        if direccion(ip_txt) is not None:
            por_minuto[(ip_txt, hora[:17])] += 1   # «dd/Mon/AAAA:HH:MM»
    if leidas == 0:
        return [("ok", "puerta: sin peticiones reconocibles en el registro de Kong (24 h)")]
    pico = max(por_minuto.values()) if por_minuto else 0
    out = [("ok", "puerta: %d peticiones frenadas por ritmo (429) en 24 h" % n429),
           ("ok", "puerta: pico de un mismo visitante en un minuto (24 h): %d de %d" % (pico, limite))]
    if limite > 0 and pico * 100 >= limite * 80:
        out[1] = ("aviso", "puerta: pico de un mismo visitante en un minuto (24 h): %d de %d (llegó al 80%% del límite: "
                  "¿ataque o límite corto para una oficina?)" % (pico, limite))
    return out


# ---------------------------------------------------------------- clave (instalación)
def informe_clave(flujo, marca):
    por_letra = {}
    for remoto, _hora, peticion, _estado, ip_txt in lineas(flujo):
        m = re.search(r"marca=%s([abc])\b" % re.escape(marca), peticion)
        if m:
            por_letra[m.group(1)] = (remoto, ip_txt)
    if not por_letra:
        return [("aviso", "puerta: las peticiones de comprobación no aparecieron en el registro de Kong con el formato «misan» "
                 "(¿Kong sin recrear tras el cambio del compose?)")]
    faltan = [x for x in "abc" if x not in por_letra]
    if faltan:
        return [("aviso", "puerta: en el registro de Kong faltan %d de las 3 peticiones de comprobación" % len(faltan))]
    fallas = []
    for letra, (remoto, ip_txt) in por_letra.items():
        ip = direccion(ip_txt)
        if ip is None:
            fallas.append("la cabecera X-Misan-Ip NO llegó a Kong con una dirección (llegó vacía o con otra cosa): sin ella todos "
                          "los visitantes compartirían un solo cupo")
        elif direccion(remoto) is not None and ip == direccion(remoto):
            fallas.append("la cabecera X-Misan-Ip lleva la dirección de Caddy/Docker y no la del visitante: todos compartirían "
                          "un solo cupo")
    if ip_txt_de(por_letra, "c") == FALSA:
        fallas.append("Caddy NO reemplazó la X-Misan-Ip que mandó el cliente: se podría falsificar para esquivar el límite")
    if fallas:
        return [("falla", "puerta: " + f) for f in sorted(set(fallas))]
    out = [("ok", "puerta: la cabecera X-Misan-Ip llega a Kong con la dirección del visitante (no la de Caddy/Docker)"),
           ("ok", "puerta: Caddy reemplaza la X-Misan-Ip que mande el cliente (no se puede falsificar)")]
    if ip_txt_de(por_letra, "a") == ip_txt_de(por_letra, "b"):
        out.append(("aviso", "puerta: las dos comprobaciones desde orígenes distintos llegaron con la misma dirección: no se pudo "
                    "comprobar que la clave cambia con el visitante (la comprobación desde un solo origen sí pasó)"))
    else:
        out.append(("ok", "puerta: dos orígenes distintos llegaron a Kong con direcciones distintas (la clave del límite sigue al "
                    "visitante)"))
    return out


def ip_txt_de(por_letra, letra):
    return por_letra[letra][1].strip()


def main():
    modo = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if modo == "registro":
            res = informe_registro(sys.stdin, int(sys.argv[2]))
        elif modo == "clave":
            res = informe_clave(sys.stdin, sys.argv[2])
        else:
            res = [("aviso", "puerta: modo desconocido")]
    except Exception:
        res = [("aviso", "puerta: no se pudo leer el registro de Kong")]
    for tipo, texto in res:
        print("%s|%s" % (tipo, texto))


if __name__ == "__main__":
    main()
