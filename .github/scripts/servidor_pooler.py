"""Imprime el servidor del pooler de Supabase si el token puede leerlo; si no, no imprime nada.

Lee de la entrada estándar la respuesta de /v1/projects/<ref>/config/database/pooler.
"""
import json
import sys

try:
    d = json.load(sys.stdin)
    d = d[0] if isinstance(d, list) and d else d
    host = d.get("db_host") if isinstance(d, dict) else None
    if host:
        print(host, end="")
    else:
        sys.stderr.write("Pooler por API: %s\n" % json.dumps(d)[:300])
except Exception as e:  # respuesta vacía o que no es JSON
    sys.stderr.write("Pooler por API: sin respuesta útil (%s)\n" % e)
