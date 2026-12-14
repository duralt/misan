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
