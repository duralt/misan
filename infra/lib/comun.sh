#!/usr/bin/env bash
# Funciones comunes de los scripts de infra/. Se carga con «source»; no se ejecuta.
# Regla de oro: nada de aquí imprime un secreto.

# Dónde viven los entornos y las copias (se pueden mover para pruebas en seco).
RAIZ_MISAN="${MISAN_RAIZ:-/opt/misan}"
# shellcheck disable=SC2034  # la usan copia.sh y restaurar.sh
RAIZ_COPIAS="${MISAN_COPIAS:-/var/copias/misan}"

dec() { printf '%s\n' "$*" >&2; }                 # mensaje normal (a la salida de errores)
fallar() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# El nombre del entorno va en rutas y nombres de Docker: solo minúsculas, números y guiones.
validar_entorno() {
  [[ "${1:-}" =~ ^[a-z][a-z0-9-]{1,20}$ ]] || fallar "entorno no válido: «${1:-}» (minúsculas, números y guiones; 2 a 21 caracteres)"
}

# Lee UNA clave de un .env sin «source» (no ejecuta nada). Valores entre comillas simples.
# Uso: valor=$(leer_env /ruta/.env CLAVE)
leer_env() {
  local archivo="$1" clave="$2" linea
  [[ -f "$archivo" ]] || return 1
  linea=$(grep -m1 "^${clave}=" "$archivo") || return 1
  linea="${linea#"${clave}="}"
  linea="${linea#\'}"
  linea="${linea%\'}"
  printf '%s' "$linea"
}

# Cambia o agrega UNA clave en un .env conservando permisos 600. El valor no puede
# llevar comillas simples ni saltos de línea (se rechaza, para no romper el archivo).
poner_env() {
  local archivo="$1" clave="$2" valor="$3" tmp
  [[ "$valor" != *"'"* && "$valor" != *$'\n'* ]] || fallar "el valor de $clave lleva comillas simples o saltos de línea"
  tmp=$(umask 077; mktemp "${archivo}.XXXXXX")
  # El valor viaja por el entorno de awk (ENVIRON), no por -v, para que las barras invertidas no se interpreten.
  CLAVE_ENV="$clave" VALOR_ENV="$valor" awk '
    BEGIN { k = ENVIRON["CLAVE_ENV"]; v = ENVIRON["VALOR_ENV"]; hecho = 0 }
    index($0, k "=") == 1 { print k "=\x27" v "\x27"; hecho = 1; next }
    { print }
    END { if (!hecho) print k "=\x27" v "\x27" }
  ' "$archivo" > "$tmp"
  chmod 600 "$tmp"
  mv "$tmp" "$archivo"
}

# Pone una clave solo si todavía no existe en el .env (no pisa lo que ya hay).
poner_env_si_falta() {
  local archivo="$1" clave="$2" valor="$3"
  grep -q "^${clave}=" "$archivo" || poner_env "$archivo" "$clave" "$valor"
}

# Por qué falló rclone, en una frase FIJA: su texto no se repite (podría llevar el id de la llave o el bucket
# y la salida de los flujos es pública).
causa_rclone() { # <archivo con la salida de errores de rclone>
  if grep -q 'InvalidAccessKeyId' "$1"; then echo "AWS no reconoce el id de la llave"
  elif grep -q 'SignatureDoesNotMatch' "$1"; then echo "la llave secreta no corresponde a ese id"
  elif grep -q 'NoSuchBucket' "$1"; then echo "ese bucket no existe"
  elif grep -qE 'PermanentRedirect|AuthorizationHeaderMalformed|BucketRegionError' "$1"; then echo "la región no es la del bucket"
  elif grep -q 'RequestTimeTooSkewed' "$1"; then echo "el reloj del servidor está desfasado"
  elif grep -qE 'AccessDenied|Forbidden|status code: 403' "$1"; then echo "acceso denegado (revisa la política de la llave)"
  elif grep -qE 'send request failed|no such host|connection refused|i/o timeout' "$1"; then echo "no se pudo conectar con el destino"
  else echo "error de rclone no reconocido"; fi
}

# Carpeta del entorno y comprobaciones básicas.
carpeta_entorno() {
  validar_entorno "$1"
  DIR="${RAIZ_MISAN}/$1"
  [[ -f "$DIR/.env" && -f "$DIR/compose.yml" ]] || fallar "no existe el entorno «$1» en $DIR (corre primero crear_entorno.sh)"
}

# docker compose del entorno (lee .env de la carpeta; el nombre de proyecto sale de COMPOSE_PROJECT_NAME).
compose() {
  docker compose --project-directory "$DIR" --env-file "$DIR/.env" -f "$DIR/compose.yml" "$@"
}

# curl que lleva la cabecera con la llave por la entrada estándar (no queda en la lista de procesos).
# Uso: curl_con_llave NOMBRE_CABECERA LLAVE [opciones de curl] URL
curl_con_llave() {
  local cab="$1" llave="$2"
  shift 2
  printf 'header = "%s: %s"\n' "$cab" "$llave" | curl --config - "$@"
}

# Corre SQL (por la entrada estándar) en la base del entorno con variables de psql (:'nombre').
# Uso: sql_en_base "select ..." nombre=valor ...   Los valores NO se pegan en el SQL: van como variables
# de psql, así que las comillas no pueden romper nada. Devuelve el código de psql.
# Necesita DIR (carpeta_entorno). Mismo acceso que copia.sh (supabase_admin dentro del contenedor db).
sql_en_base() {
  local sql="$1" args=() par
  shift
  for par in "$@"; do args+=(-v "$par"); done
  printf '%s\n' "$sql" | timeout 20 docker compose --project-directory "$DIR" --env-file "$DIR/.env" -f "$DIR/compose.yml" \
    exec -T db psql -U "${PG_USUARIO_COPIA:-supabase_admin}" -h localhost -d postgres -At -q -v ON_ERROR_STOP=1 "${args[@]}" >/dev/null 2>&1
}

# Anota en la base qué versión de una pieza quedó en línea (public.anotar_publicacion). TOLERANTE:
# sin Docker, sin base o sin la función, solo avisa y devuelve 0. Sin secretos.
anotar_publicacion() { # <pieza> <version> <sha>
  [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]] || return 0
  command -v docker >/dev/null 2>&1 || { dec "  aviso: no se anotó la versión en la base (no hay Docker)"; return 0; }
  if sql_en_base "select public.anotar_publicacion(:'pieza', :'version', :'sha');" "pieza=$1" "version=$2" "sha=$3"; then
    dec "  anotada en la base: $1 $2"
  else
    dec "  aviso: no se pudo anotar la versión en la base (¿falta la función o la base no responde?); el despliegue sigue valiendo"
  fi
  return 0
}

# Anota el resultado de salud.sh (public.anotar_salud). Misma tolerancia; sale en silencio (no cambia la salida de salud.sh).
anotar_salud() { # <bien|aviso|falla> <json>
  [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]] || return 0
  command -v docker >/dev/null 2>&1 || return 0
  sql_en_base "select public.anotar_salud(:'estado', :'detalle');" "estado=$1" "detalle=$2" || true
  return 0
}

# APK de Android publicado en un entorno (lo escribe publicar_apk.sh en web/<entorno>/android/ultima.json).
# Imprime «<version> <compilacion> <url>» o nada si no hay (o el archivo no es válido). Solo lee; sin secretos.
# Uso: info=$(apk_publicado <entorno>)
apk_publicado() {
  python3 -I -c '
import json, re, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    v, c, u = d["version"], d["compilacion"], d["url"]
    if (isinstance(v, str) and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", v) and type(c) is int and c > 0
            and isinstance(u, str) and u.startswith("https://") and " " not in u):
        print(v, c, u)
except Exception:
    pass
' "${RAIZ_MISAN}/web/$1/android/ultima.json" 2>/dev/null || true
}
