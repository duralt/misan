#!/usr/bin/env bash
# Copias FUERA del servidor en un bucket S3 de AWS. Se corre EN EL SERVIDOR, como el usuario de las copias.
#
#   copias_fuera.sh poner <entorno>    por la ENTRADA ESTÁNDAR, tres líneas: id de llave · llave secreta · «bucket región»
#   copias_fuera.sh probar <entorno>   sube ahora la copia local más nueva (si no hay, hace una) y comprueba que está fuera
#   copias_fuera.sh estado <entorno>   si hay destino, la última subida y cuántas copias hay fuera (sin llaves ni bucket)
#   copias_fuera.sh quitar <entorno>   quita el destino de ese entorno (no borra nada del bucket)
#
# Las llaves entran SOLO por la entrada estándar: no van en argumentos, no se imprimen y quedan únicamente en la
# configuración de rclone (600) del usuario. La llave solo necesita escribir y listar (ver LEEME).
# Salida: 0 bien · 1 algo falló (en «probar»: no quedó fuera) · 2 mal llamado.

set +x +v   # aunque se llame con «bash -x»: aquí pasan secretos
set -euo pipefail
umask 077

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

REMOTO=misan-s3
CONF="${RCLONE_CONFIG:-${HOME}/.config/rclone/rclone.conf}"

# Nunca se repiten los argumentos: si alguien pasa una llave ahí por error, no debe salir en pantalla.
uso() { echo "uso: copias_fuera.sh poner|probar|estado|quitar <entorno>   (las llaves van por la entrada estándar)" >&2; exit 2; }
[[ $# -eq 2 ]] || uso
ORDEN="$1"
ENTORNO="$2"
case "$ORDEN" in poner|probar|estado|quitar) ;; *) uso ;; esac
[[ "$ENTORNO" =~ ^[a-z][a-z0-9-]{1,20}$ ]] || fallar "entorno no válido (minúsculas, números y guiones; 2 a 21 caracteres)"
carpeta_entorno "$ENTORNO"
# La tarea nocturna es del usuario que corrió crear_entorno.sh (dueño del .env): con otro, la configuración no le serviría.
[[ "$(id -u)" == "$(stat -c %u "$DIR/.env")" ]] \
  || fallar "corre esto como «$(stat -c %U "$DIR/.env")», el usuario que hace las copias (no como «$(id -un)»)"

destino_actual() { # el mismo orden que copia.sh y salud.sh
  local d="${COPIA_RCLONE_DESTINO:-}"
  if [[ -z "$d" && -f "$DIR/rclone_destino.txt" ]]; then d=$(head -n1 "$DIR/rclone_destino.txt" | tr -d '[:space:]'); fi
  printf '%s' "$d"
}

sin_remoto() { # la configuración de rclone sin la sección [misan-s3] (lo demás, intacto)
  [[ -f "$CONF" ]] || return 0
  awk -v s="[$REMOTO]" '/^[[:space:]]*\[/ { t = $0; gsub(/[[:space:]]/, "", t); fuera = (t == s) } !fuera' "$CONF"
}

otros_entornos() { # los demás entornos que usan el remoto
  local f d
  for f in "$RAIZ_MISAN"/*/rclone_destino.txt; do
    [[ -f "$f" ]] || continue
    d=$(dirname "$f")
    if [[ "$d" != "$DIR" ]] && grep -q "^${REMOTO}:" "$f"; then basename "$d"; fi
  done
}

# Sin una llave de age de fuera, lo que sale del servidor no se podría abrir si el servidor se pierde.
avisar_llave_de_fuera() {
  local propia="" n
  [[ -f "$DIR/age_publica.txt" ]] || return 0
  if [[ -f "$DIR/age_servidor.key" ]] && command -v age-keygen >/dev/null; then
    propia=$(age-keygen -y "$DIR/age_servidor.key" 2>/dev/null || true)
  fi
  n=$(grep -E '^age1' "$DIR/age_publica.txt" | grep -cvxF "${propia:-ninguna}" || true)
  if (( n == 0 )); then
    echo "AVISO: las copias solo se abren con la llave que está en este servidor: si se pierde, las de fuera NO sirven (pon AGE_PUBLICA y vuelve a instalar)."
  fi
}

instalar_rclone() {
  command -v rclone >/dev/null && return 0
  command -v apt-get >/dev/null || fallar "falta rclone y esta máquina no tiene apt-get: instálalo a mano"
  local como=()
  if [[ "$(id -u)" != "0" ]]; then
    sudo -n true >/dev/null 2>&1 </dev/null || fallar "falta rclone y no hay sudo sin contraseña para instalarlo: corre «sudo apt-get install rclone» (o «Servidor · instalar»)"
    como=(sudo -n)
  fi
  local instalar=(env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends rclone ca-certificates)
  if ! "${como[@]}" "${instalar[@]}" </dev/null >/dev/null 2>&1; then
    "${como[@]}" apt-get update -q </dev/null >/dev/null 2>&1 || true
    "${como[@]}" "${instalar[@]}" </dev/null >/dev/null 2>&1 || fallar "apt no pudo instalar rclone"
  fi
  command -v rclone >/dev/null || fallar "rclone sigue sin aparecer después de instalarlo"
  echo "rclone instalado (paquete de Ubuntu)."
}

poner() {
  local id="" secreta="" linea="" resto="" bucket="" region="" sobra="" destino anterior tmp otros
  [[ ! -t 0 ]] || fallar "las llaves van por la entrada estándar: tres líneas (id · secreta · «bucket región»)"
  IFS= read -r id || true
  IFS= read -r secreta || true
  IFS= read -r linea || true
  resto=$(tr -d '[:space:]')
  id="${id%$'\r'}"; secreta="${secreta%$'\r'}"; linea="${linea%$'\r'}"
  # Los errores dicen QUÉ línea está mal, nunca lo que traía.
  [[ -z "$resto" ]] || fallar "sobran líneas en la entrada: son exactamente tres"
  [[ "$id" =~ ^AKIA[A-Z0-9]{16}$ ]] || fallar "línea 1: no es un id de llave de AWS (AKIA y 16 letras o números)"
  [[ "$secreta" =~ ^[A-Za-z0-9/+]{40}$ ]] || fallar "línea 2: no es una llave secreta de AWS (40 caracteres)"
  read -r bucket region sobra <<< "$linea" || true
  [[ -n "$bucket" && -n "$region" && -z "$sobra" ]] || fallar "línea 3: debe ser «bucket región», separados por un espacio"
  [[ "$bucket" =~ ^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$ && "$bucket" != *..* && "$bucket" != *.-* && "$bucket" != *-.* ]] \
    || fallar "línea 3: nombre de bucket no válido (3 a 63: minúsculas, números, puntos y guiones)"
  [[ "$region" =~ ^[a-z]{2}(-gov)?-(north|south|east|west|central|northeast|northwest|southeast|southwest)-[0-9]$ ]] \
    || fallar "línea 3: región no válida (por ejemplo us-east-1)"

  instalar_rclone
  [[ ! -f "$CONF" ]] || ! grep -q '^RCLONE_ENCRYPT' "$CONF" || fallar "la configuración de rclone está cifrada: no se puede escribir en ella"
  mkdir -p "$(dirname "$CONF")"
  tmp=$(mktemp "${CONF}.XXXXXX")
  {
    sin_remoto
    # printf es interno de bash: las llaves no aparecen en la lista de procesos.
    printf '[%s]\ntype = s3\nprovider = AWS\nenv_auth = false\n' "$REMOTO"
    printf 'access_key_id = %s\nsecret_access_key = %s\nregion = %s\n' "$id" "$secreta" "$region"
    # acl: rclone 1.60 manda siempre una; esta no es pública y es la única que admite un bucket con las ACL desactivadas.
    printf 'acl = bucket-owner-full-control\nserver_side_encryption = AES256\n'
    # Para una llave que solo escribe y lista: no crear el bucket ni leer los objetos (HEAD).
    printf 'no_check_bucket = true\nno_head = true\nno_head_object = true\n'
    # Subida de una sola pieza (hasta 5 GiB): por partes, comparar lo ya subido pediría permiso de lectura.
    printf 'upload_cutoff = 5Gi\n'
  } > "$tmp"
  chmod 600 "$tmp"
  mv "$tmp" "$CONF"

  destino="${REMOTO}:${bucket}/copias"
  anterior=$(head -n1 "$DIR/rclone_destino.txt" 2>/dev/null || true)
  [[ "$anterior" == "$destino" ]] || rm -f "$DIR/subida_fuera.txt"   # la marca era de otro sitio
  printf '%s\n' "$destino" > "$DIR/rclone_destino.txt"
  chmod 600 "$DIR/rclone_destino.txt"
  echo "Destino puesto para «$ENTORNO»: S3 en ${region}, remoto «${REMOTO}». Falta comprobarlo: copias_fuera.sh probar $ENTORNO"
  otros=$(otros_entornos | tr '\n' ' ')
  [[ -z "$otros" ]] || echo "AVISO: la llave es una por servidor; ahora también la usa: ${otros% }"
  avisar_llave_de_fuera
}

probar() {
  local destino salida marca_antes="" ultima sello f n=0 rc=0
  destino=$(destino_actual)
  [[ -n "$destino" ]] || fallar "no hay destino para «$ENTORNO»: corre primero «poner»"
  command -v rclone >/dev/null || fallar "falta rclone (corre «poner»)"
  [[ -f "$DIR/subida_fuera.txt" ]] && marca_antes=$(cat "$DIR/subida_fuera.txt")
  restaurar_marca() {
    if [[ -n "$marca_antes" ]]; then printf '%s\n' "$marca_antes" > "$DIR/subida_fuera.txt"; else rm -f "$DIR/subida_fuera.txt"; fi
  }
  buscar_ultima() {
    find "${RAIZ_COPIAS}/${ENTORNO}" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}Z' 2>/dev/null | sort | tail -n 1 || true
  }
  salida=$(mktemp)
  # shellcheck disable=SC2064
  trap "rm -f '$salida' '$salida.lista'" EXIT
  local args=(--solo-subir)
  if [[ -z "$(buscar_ultima)" ]]; then
    echo "No hay ninguna copia local: se hace una completa."
    args=()
  fi
  # La salida de copia.sh no se repite (lleva el nombre del bucket); solo sus líneas de error sin él.
  COPIA_SIN_RCLONE=0 bash "$AQUI/copia.sh" "$ENTORNO" "${args[@]}" > "$salida" 2>&1 </dev/null || rc=$?
  if (( rc != 0 )); then
    grep -E '^(CAUSA|ERROR):' "$salida" >&2 || true
    restaurar_marca
    fallar "la copia NO quedó fuera del servidor (copia.sh salió con $rc)"
  fi
  ultima=$(buscar_ultima)
  [[ -n "$ultima" ]] || fallar "no apareció ninguna copia local"
  sello=$(basename "$ultima")
  if ! rclone lsf --files-only --format sp "${destino%/}/${ENTORNO}/${sello}/" --contimeout 20s > "$salida.lista" 2> "$salida"; then
    echo "CAUSA: $(causa_rclone "$salida")" >&2
    restaurar_marca
    fallar "no se pudo listar el destino: no se comprobó que la copia esté fuera"
  fi
  for f in "$ultima"/*; do
    if ! grep -qxF "$(stat -c %s "$f");$(basename "$f")" "$salida.lista"; then
      restaurar_marca
      fallar "en el destino falta «$(basename "$f")» o su tamaño no coincide (copia $sello)"
    fi
    n=$((n + 1))
  done
  (( n > 0 )) || fallar "la copia local $sello está vacía"
  date -u +%Y-%m-%dT%H:%M:%SZ > "$DIR/subida_fuera.txt"
  echo "COPIA FUERA comprobada: $sello, $n archivos con el mismo tamaño que aquí."
  avisar_llave_de_fuera
}

estado() {
  local destino marca ep lista errores n
  destino=$(destino_actual)
  if [[ -z "$destino" ]]; then
    echo "destino: no hay (las copias solo están en este servidor)"
    return 0
  fi
  echo "destino: puesto"
  marca=$(head -n1 "$DIR/subida_fuera.txt" 2>/dev/null || true)
  ep=""
  [[ -z "$marca" ]] || ep=$(date -u -d "$marca" +%s 2>/dev/null || true)
  if [[ -n "$ep" ]]; then echo "última subida: $marca (hace $(( ($(date +%s) - ep) / 3600 )) h)"
  else echo "última subida: ninguna"; fi
  command -v rclone >/dev/null || fallar "falta rclone (corre «poner»)"
  lista=$(mktemp); errores=$(mktemp)
  # shellcheck disable=SC2064
  trap "rm -f '$lista' '$errores'" EXIT
  local rc=0
  rclone lsf --dirs-only "${destino%/}/${ENTORNO}/" --contimeout 20s --retries 1 > "$lista" 2> "$errores" || rc=$?
  if (( rc != 0 && rc != 3 )); then   # 3 = la carpeta todavía no existe
    echo "copias fuera: no se pudo preguntar ($(causa_rclone "$errores"))"
    return 1
  fi
  n=$(grep -cE '^[0-9]{8}-[0-9]{6}Z/$' "$lista" || true)
  echo "copias fuera: $n"
}

quitar() {
  local tmp
  rm -f "$DIR/rclone_destino.txt" "$DIR/subida_fuera.txt"
  echo "Destino quitado de «$ENTORNO». No se borró nada del bucket."
  if [[ -n "$(otros_entornos)" ]]; then
    echo "La llave se queda en rclone: la usa otro entorno."
  elif [[ -f "$CONF" ]]; then
    tmp=$(mktemp "${CONF}.XXXXXX")
    sin_remoto > "$tmp"
    chmod 600 "$tmp"
    mv "$tmp" "$CONF"
    echo "La llave se borró de la configuración de rclone."
  fi
}

"$ORDEN"
