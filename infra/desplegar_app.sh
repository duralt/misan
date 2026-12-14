#!/usr/bin/env bash
# Publica una versión de la app web (Flutter) en el servidor, sin tocar ningún contenedor.
# (desplegar_portada.sh es lo mismo para la portada: DESPLEGAR_SITIO=portada; ahí solo hacen falta
# index.html y ahora.json. desplegar_admin.sh, para el back office: DESPLEGAR_SITIO=admin; hacen
# falta index.html, admin.js, config.json y ahora.json; se sirve en https://<API_HOST>/admin/.)
# Tras publicar (o volver), anota pieza, versión y sha en la base (public.anotar_publicacion);
# si la base no responde o la función no existe, solo avisa: nunca tumba el despliegue.
#
#   desplegar_app.sh <entorno> <archivo.tar.gz>    valida, descomprime y deja esa versión en línea
#   desplegar_app.sh <entorno> --volver            vuelve a la versión anterior (otra vez --volver, regresa)
#   desplegar_app.sh <entorno> --estado            dice qué versión está en línea
#
# El archivo es el contenido de build/web comprimido (index.html, flutter_bootstrap.js, ahora.json
# en la raíz). Cada versión queda en web/<entorno>/app/versiones/<sha>-<fecha>/ (junto a /opt/misan, fuera del
# entorno: es lo único que ve el Caddy del frente) y «app/actual» es un
# enlace relativo que se cambia de golpe (nunca se ve una versión a medias). Se guardan las últimas 5.
#
# Rechaza: rutas absolutas o con «..», enlaces simbólicos o duros, archivos especiales, demasiados
# archivos o demasiado peso, y paquetes sin los archivos obligatorios de la raíz o con un ahora.json sin
# «version» y «sha».
#
# Gancho para pruebas en seco: MISAN_RAIZ=/ruta cambia /opt/misan.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
ACCION="${2:-}"
[[ -n "$ENTORNO" && -n "$ACCION" ]] || fallar "uso: desplegar_app.sh <entorno> <archivo.tar.gz> | --volver | --estado"
carpeta_entorno "$ENTORNO"
SITIO="${DESPLEGAR_SITIO:-app}"
case "$SITIO" in
  app) CLAVE_HOST=APP_HOST; OBLIGATORIOS="index.html,flutter_bootstrap.js,ahora.json" ;;
  portada) CLAVE_HOST=PORTADA_HOST; OBLIGATORIOS="index.html,ahora.json" ;;
  admin) CLAVE_HOST=API_HOST; OBLIGATORIOS="index.html,admin.js,config.json,ahora.json" ;;
  *) fallar "DESPLEGAR_SITIO debe ser app, portada o admin" ;;
esac
APP="${RAIZ_MISAN}/web/${ENTORNO}/${SITIO}"
VERS="$APP/versiones"
[[ -n "$(leer_env "$DIR/.env" "$CLAVE_HOST" || true)" ]] \
  || fallar "este entorno no tiene $CLAVE_HOST: corre crear_entorno.sh con $CLAVE_HOST=<nombre> primero"
mkdir -p "$VERS"

MAX_COMPRIMIDO=$((200 * 1024 * 1024))
MAX_DESCOMPRIMIDO=$((600 * 1024 * 1024))
MAX_ARCHIVOS=20000
CONSERVAR=5

# Un solo despliegue a la vez
exec 9> "$APP/.candado"
flock -n 9 || fallar "ya hay otro despliegue en marcha"

# «version sha» de un ahora.json (vacío si no se puede leer)
leer_ahora() {
  python3 -I -c '
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    print(d["version"], d["sha"])
except Exception:
    pass
' "$1" 2>/dev/null || true
}

actual_nombre() { # nombre de la carpeta a la que apunta «actual» (vacío si no hay)
  local destino
  destino=$(readlink "$APP/actual" 2>/dev/null || true)
  printf '%s' "${destino##*/}"
}

# Anota la versión en línea en la base. Tolerante: cualquier fallo es un aviso.
anotar_en_linea() {
  local nombre info
  nombre=$(actual_nombre)
  [[ -n "$nombre" && -d "$VERS/$nombre" ]] || return 0
  info=$(leer_ahora "$VERS/$nombre/ahora.json")
  [[ -n "$info" ]] || return 0
  anotar_publicacion "$SITIO" "${info% *}" "${info#* }" || true
}

informar() {
  local nombre info
  nombre=$(actual_nombre)
  if [[ -z "$nombre" || ! -d "$VERS/$nombre" ]]; then
    dec "No hay ninguna versión en línea todavía."
    return 0
  fi
  info=$(leer_ahora "$VERS/$nombre/ahora.json")
  dec "En línea: versión ${info% *}, sha ${info#* } (carpeta $nombre)"
}

apuntar() { # nombre: cambia «actual» de golpe (enlace relativo, rename atómico)
  rm -f "$APP/actual.nuevo"
  ln -s "versiones/$1" "$APP/actual.nuevo"
  mv -T "$APP/actual.nuevo" "$APP/actual"
}

podar() { # deja las últimas CONSERVAR (por fecha del nombre) y nunca borra la actual ni la anterior
  local actual anterior lineas n nombre cont=0
  actual=$(actual_nombre)
  anterior=$(cat "$APP/anterior" 2>/dev/null || true)
  lineas=""
  for d in "$VERS"/*/; do
    [[ -d "$d" ]] || continue
    n="${d%/}"; n="${n##*/}"
    lineas+="${n#*-} $n"$'\n'
  done
  [[ -n "$lineas" ]] || return 0
  lineas=$(sort -r <<< "$lineas")
  while read -r _ nombre; do
    [[ -n "$nombre" ]] || continue
    cont=$((cont + 1))
    if (( cont > CONSERVAR )) && [[ "$nombre" != "$actual" && "$nombre" != "$anterior" ]]; then
      rm -rf "${VERS:?}/$nombre"
    fi
  done <<< "$lineas"
}

case "$ACCION" in
  --estado)
    informar
    exit 0
    ;;
  --volver)
    ant=$(cat "$APP/anterior" 2>/dev/null || true)
    [[ -n "$ant" && -d "$VERS/$ant" ]] || fallar "no hay una versión anterior a la que volver"
    act=$(actual_nombre)
    apuntar "$ant"
    printf '%s\n' "$act" > "$APP/anterior"
    dec "Se volvió a la versión anterior."
    anotar_en_linea
    informar
    exit 0
    ;;
  -*) fallar "opción desconocida: $ACCION" ;;
esac

PAQUETE="$ACCION"
[[ -f "$PAQUETE" ]] || fallar "no existe el archivo: $PAQUETE"
tam=$(stat -c %s "$PAQUETE")
(( tam <= MAX_COMPRIMIDO )) || fallar "el archivo pesa demasiado ($((tam / 1048576)) MB; máximo $((MAX_COMPRIMIDO / 1048576)) MB)"

TMP=$(mktemp -d "$VERS/.subiendo.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

# Valida TODO el paquete antes de escribir nada y lo extrae a mano (sin confiar en permisos ni dueños del tar).
# Imprime «sha» en la salida si todo está bien; si no, sale con error y un motivo.
sha=$(python3 -I - "$PAQUETE" "$TMP" "$MAX_ARCHIVOS" "$MAX_DESCOMPRIMIDO" "$OBLIGATORIOS" <<'PY'
import json, os, re, shutil, sys, tarfile

paquete, destino, max_archivos, max_bytes = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
obligatorios = sys.argv[5].split(",")

def no(motivo):
    sys.stderr.write("ERROR: " + motivo + "\n")
    sys.exit(1)

try:
    tar = tarfile.open(paquete, "r:gz")
except Exception:
    no("no es un .tar.gz válido")

miembros, total = [], 0
for m in tar:
    nombre = m.name
    while nombre.startswith("./"):
        nombre = nombre[2:]
    nombre = nombre.rstrip("/")
    if nombre in ("", "."):
        continue
    if nombre.startswith("/") or "\\" in nombre or "\0" in nombre:
        no("ruta no permitida dentro del paquete: " + repr(m.name))
    partes = nombre.split("/")
    if ".." in partes or "" in partes:
        no("ruta no permitida dentro del paquete: " + repr(m.name))
    if m.isdir():
        miembros.append((nombre, m, True))
    elif m.isreg():
        total += m.size
        miembros.append((nombre, m, False))
    else:
        no("el paquete lleva algo que no es archivo ni carpeta (enlace o especial): " + repr(m.name))
    if len(miembros) > max_archivos:
        no("demasiados archivos en el paquete")
    if total > max_bytes:
        no("el paquete descomprimido pesa demasiado")

nombres = {n for n, _, d in miembros if not d}
for req in obligatorios:
    if req not in nombres:
        no("falta «" + req + "» en la raíz del paquete")

for nombre, m, es_dir in miembros:
    ruta = os.path.join(destino, *nombre.split("/"))
    if es_dir:
        os.makedirs(ruta, mode=0o755, exist_ok=True)
        continue
    os.makedirs(os.path.dirname(ruta), mode=0o755, exist_ok=True)
    with tar.extractfile(m) as origen, open(ruta, "wb") as salida:
        shutil.copyfileobj(origen, salida)
    os.chmod(ruta, 0o644)
for raiz, dirs, _ in os.walk(destino):
    for d in dirs:
        os.chmod(os.path.join(raiz, d), 0o755)
os.chmod(destino, 0o755)

try:
    ahora = json.load(open(os.path.join(destino, "ahora.json"), encoding="utf-8"))
    version, sha = ahora["version"], ahora["sha"]
except Exception:
    no("ahora.json no se puede leer o no trae «version» y «sha»")
if not isinstance(version, str) or not isinstance(sha, str) or not version or not re.fullmatch(r"[A-Za-z0-9]{4,64}", sha):
    no("ahora.json: «sha» debe ser letras y números (4 a 64) y «version» un texto")
print(sha)
PY
) || fallar "el paquete no se publicó (nada cambió)"

ver_nombre="${sha}-$(date -u +%Y%m%d-%H%M%S)"
[[ ! -e "$VERS/$ver_nombre" ]] || fallar "ya existe la versión $ver_nombre (espera un segundo y repite)"
mv -T "$TMP" "$VERS/$ver_nombre"
trap - EXIT

antes=$(actual_nombre)
apuntar "$ver_nombre"
if [[ -n "$antes" && "$antes" != "$ver_nombre" ]]; then printf '%s\n' "$antes" > "$APP/anterior"; fi
podar
dec "Publicada la versión nueva."
anotar_en_linea
informar
