"""Prueba del límite por visitante de Kong (rate-limiting) para comprobar_puerta.sh.

Uso: python3 -I probar_limite.py <puerto-de-kong-en-127.0.0.1> <límite-por-minuto> [--sin-espera]

Manda peticiones DIRECTAS a Kong (127.0.0.1) con la cabecera X-Misan-Ip de una dirección de documentación
(198.51.100.77, RFC 5737) contra /api/mcp, que Kong contesta con el complemento `request-termination` (403) SIN
tocar la base ni ningún otro servicio. Exige:
  1) las primeras peticiones pasan (403 de /api/mcp, nunca 429) y la n.º límite+1 ya recibe 429;
  2) desde ahí, hasta el final (límite+15 peticiones), todas dan 429;
  3) OTRA dirección (198.51.100.78), justo después, sigue pasando (el cupo es por visitante, no de todos).
El contador de Kong es por minuto natural, así que se arranca con tiempo de sobra dentro del minuto y, si la
tanda cruzó un cambio de minuto (o quedaba cupo gastado de una corrida anterior del mismo minuto), se repite.

Salida: líneas «ok|texto», «aviso|texto» o «falla|texto» (nunca una dirección de visitante real: solo las dos
de documentación). Código de salida 0 siempre; quien llama lee las líneas.
"""
import http.client
import sys
import time

RUTA = "/api/mcp"
IP_A = "198.51.100.77"
IP_B = "198.51.100.78"
IP_CALENTAR = "198.51.100.79"
EXTRA = 15
TOLERANCIA_TARDE = 10   # el contador de Kong se suma en un temporizador: como mucho unas pocas peticiones de retraso


class Cliente:
    def __init__(self, puerto):
        self.puerto = puerto
        self.con = None

    def pedir(self, ip):
        for _ in range(3):
            try:
                if self.con is None:
                    self.con = http.client.HTTPConnection("127.0.0.1", self.puerto, timeout=15)
                self.con.request("GET", RUTA, headers={"X-Misan-Ip": ip})
                r = self.con.getresponse()
                r.read()
                if r.getheader("Connection", "").lower() == "close":
                    self.con.close()
                    self.con = None
                return r.status
            except (OSError, http.client.HTTPException):
                try:
                    if self.con is not None:
                        self.con.close()
                finally:
                    self.con = None
        return 0


def tanda(cli, limite):
    codigos = [cli.pedir(IP_A) for _ in range(limite + EXTRA)]
    otras = [cli.pedir(IP_B) for _ in range(3)]
    return codigos, otras


def evaluar(codigos, otras, limite):
    """Devuelve lista de (tipo, texto)."""
    out = []
    raros = sorted({c for c in codigos if c not in (403, 429)})
    if raros:
        return [("falla", "límite: /api/mcp respondió %s (se esperaba 403 y luego 429; 0 = sin respuesta): ¿Kong no está "
                 "respondiendo como debe?" % ", ".join(str(c) for c in raros))]
    p429 = next((i for i, c in enumerate(codigos) if c == 429), None)
    if p429 is None:
        out.append(("falla", "límite: tras %d peticiones del mismo visitante NO hubo ningún 429: el límite por visitante no se está "
                    "aplicando (¿falta rate-limiting en KONG_PLUGINS o en kong.yml?)" % len(codigos)))
    elif p429 < limite:
        out.append(("falla", "límite: el primer 429 llegó en la petición n.º %d, antes del límite configurado (%d por minuto): "
                    "hay cupo gastado por otra cosa, el límite real es menor o el cupo se comparte entre visitantes" % (p429 + 1, limite)))
    elif p429 > limite + TOLERANCIA_TARDE:
        out.append(("falla", "límite: el primer 429 llegó tarde: n.º %d con el límite en %d por minuto" % (p429 + 1, limite)))
    elif any(c != 429 for c in codigos[p429:]):
        out.append(("falla", "límite: después del primer 429 volvieron a pasar peticiones (el contador no es estable)"))
    else:
        out.append(("ok", "límite por visitante: pasaron %d peticiones seguidas de una misma dirección y desde la n.º %d "
                    "todas recibieron 429 (límite %d por minuto)" % (p429, p429 + 1, limite)))
    if all(c == 403 for c in otras):
        if p429 is not None:
            out.append(("ok", "límite por visitante: otra dirección, justo después, siguió pasando (el cupo es de cada visitante, "
                        "no de todos)"))
    else:
        out.append(("falla", "límite: otra dirección distinta también fue frenada o falló (códigos %s): el cupo parece compartido "
                    "entre visitantes" % " ".join(str(c) for c in otras)))
    return out


def correr(puerto, limite, espera=True):
    cli = Cliente(puerto)
    # Calentar con una tercera dirección: mide la velocidad para saber cuánto dura la tanda.
    n = 100
    t0 = time.time()
    for _ in range(n):
        cli.pedir(IP_CALENTAR)
    dt = max(time.time() - t0, 0.001)
    estimado = (limite + EXTRA + 10) / (n / dt) * 1.5 + 2
    if estimado > 45:
        return [("falla", "límite: la prueba no cabe en un minuto (≈ %d s para %d peticiones): no se puede comprobar"
                 % (estimado, limite + EXTRA))]
    ultimo = None
    for intento in range(1, 4):
        seg = time.time() % 60
        if espera and seg + estimado > 56:
            time.sleep(60 - seg + 1)
        minuto0 = int(time.time() // 60)
        codigos, otras = tanda(cli, limite)
        if int(time.time() // 60) != minuto0:
            ultimo = "la tanda cruzó un cambio de minuto (el contador empieza de cero)"
            continue
        if codigos and codigos[0] == 429:
            ultimo = "había cupo gastado de una corrida anterior del mismo minuto"
            if espera:
                time.sleep(61 - time.time() % 60)
            continue
        return evaluar(codigos, otras, limite)
    return [("falla", "límite: no se pudo hacer una tanda limpia en 3 intentos (%s)" % ultimo)]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    try:
        puerto, limite = int(args[0]), int(args[1])
    except (IndexError, ValueError):
        print("falla|límite: uso: probar_limite.py <puerto> <límite>")
        return
    for tipo, texto in correr(puerto, limite, espera="--sin-espera" not in sys.argv):
        print("%s|%s" % (tipo, texto))


if __name__ == "__main__":
    main()
