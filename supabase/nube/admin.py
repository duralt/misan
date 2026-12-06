#!/usr/bin/env python3
"""Hace administradora (puede leer los reportes) a la cuenta PRINCIPAL del dueño. Solo con la llave de servicio.
La cuenta se reconoce por la huella SHA-256 de su correo (la misma constante de mundo.py); no se imprime nada más que el resultado.
No quita ni lista administradores."""
import sys

import mundo
import pruebas_nube as pn


def main():
    if not (pn.URL and pn.SERVICIO):
        print("ADMIN: faltan variables de entorno")
        return 1
    usuarios = mundo.todos_los_usuarios()
    if usuarios is None:
        print("ADMIN: no se pudo leer las cuentas")
        return 1
    cuenta = next((u for u in usuarios if mundo.huella(u.get("email")) == mundo.HUELLA_ALEXIS), None)
    if cuenta is None:
        print("ADMIN: no se encontró la cuenta")
        return 1
    st, _ = pn.http("POST", "/rest/v1/rpc/hacer_admin", {"p_persona": cuenta["id"], "p_si": True}, llave=pn.SERVICIO)
    if st >= 300:
        print(f"ADMIN: falló ({st})")
        return 1
    print("ADMIN: listo")
    return 0


if __name__ == "__main__":
    sys.exit(main())
