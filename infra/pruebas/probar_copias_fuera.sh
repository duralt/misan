#!/usr/bin/env bash
# Prueba de copias_fuera.sh con datos INVENTADOS: sin Docker ni AWS ni red.
#   bash infra/pruebas/probar_copias_fuera.sh          (necesita rclone y python3)
# Primero con un remoto local de rclone (tipo «alias») y después con un S3 de mentira (s3_de_mentira.py) que
# solo deja escribir y listar, para ver que lo que escribe «poner» le sirve a una llave así.
# shellcheck disable=SC2016  # los «bash -c» reciben sus valores como argumentos
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INFRA="$AQUI/.."
for c in rclone age-keygen python3; do command -v "$c" >/dev/null || { echo "PRUEBA MAL: falta «$c» en esta máquina"; exit 1; }; done
TMP=$(mktemp -d)
PIDS=()
trap 'for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"' EXIT
unset COPIA_RCLONE_DESTINO COPIA_SIN_RCLONE AWS_CA_BUNDLE
mal=0
bien() { echo "PRUEBA bien: $*"; }
malo() { echo "PRUEBA MAL: $*"; mal=1; }
si() { local que="$1"; shift; if "$@"; then bien "$que"; else malo "$que"; fi; }

# Llaves inventadas, armadas en trozos para que no parezcan llaves a quien busca secretos en el repo.
ID="AKIA""INVENTADA0000001"
SECRETA="Inventada/Secreta+DeMentira""0000000000000"
ID2="AKIA""INVENTADA0000002"
export MISAN_RAIZ="$TMP/raiz" MISAN_COPIAS="$TMP/copias" RCLONE_CONFIG="$TMP/rclone/rclone.conf"
SELLO=20000101-000000Z
crear() { # entorno: carpeta mínima y una copia local inventada
  mkdir -p "$MISAN_RAIZ/$1" "$MISAN_COPIAS/$1/$SELLO"
  printf "ANON_KEY='x'\nSERVICE_ROLE_KEY='x'\nPUERTO_KONG='1'\nAPI_HOST='api.ejemplo.test'\n" > "$MISAN_RAIZ/$1/.env"; : > "$MISAN_RAIZ/$1/compose.yml"
  printf 'age1inventada\n' > "$MISAN_RAIZ/$1/age_publica.txt"
  local d="$MISAN_COPIAS/$1/$SELLO"
  printf 'volcado cifrado de mentira\n' > "$d/base.dump.age"
  head -c 5000 /dev/urandom > "$d/almacen.tar.zst.age"
  printf 'entorno=%s\n' "$1" > "$d/manifiesto.txt"
  ( cd "$d" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
}
crear ensayo
D="$MISAN_RAIZ/ensayo"
TODO="$TMP/todo-lo-que-salio"
: > "$TODO"
SAL="" RC=0
correr() { SAL=$(bash "$INFRA/copias_fuera.sh" "$@" 2>&1 </dev/null); RC=$?; printf '%s\n' "$SAL" >> "$TODO"; }
poner() { # entorno id secreta «bucket región»
  SAL=$(printf '%s\n%s\n%s\n' "$2" "$3" "$4" | bash "$INFRA/copias_fuera.sh" poner "$1" 2>&1); RC=$?; printf '%s\n' "$SAL" >> "$TODO"
}

# --- 1) Formatos no válidos: se rechazan y no se escribe nada ---
rechaza() { # qué id secreta linea [entorno]
  poner "${5:-ensayo}" "$2" "$3" "$4"
  if (( RC != 0 )) && [[ ! -e "$D/rclone_destino.txt" && ! -e "$RCLONE_CONFIG" ]]; then bien "rechaza $1"; else malo "rechaza $1 (salida $RC)"; fi
}
BL="cubo-inventado us-east-1"
rechaza "un id de llave corto" AKIACORTA "$SECRETA" "$BL"
rechaza "una llave secreta corta" "$ID" corta "$BL"
rechaza "líneas cambiadas de sitio" "$SECRETA" "$ID" "$BL"
rechaza "un bucket con mayúsculas" "$ID" "$SECRETA" "Cubo us-east-1"
rechaza "un bucket con ruta" "$ID" "$SECRETA" "cubo/otra us-east-1"
rechaza "un bucket de 2 letras" "$ID" "$SECRETA" "ab us-east-1"
rechaza "una región inventada" "$ID" "$SECRETA" "cubo-inventado marte"
rechaza "la línea 3 sin región" "$ID" "$SECRETA" "cubo-inventado"
rechaza "la línea 3 con algo de más" "$ID" "$SECRETA" "cubo-inventado us-east-1 extra"
rechaza "una cuarta línea" "$ID" "$SECRETA" $'cubo-inventado us-east-1\notra cosa'
rechaza "un entorno con ruta" "$ID" "$SECRETA" "$BL" "../ensayo"
rechaza "un entorno que no existe" "$ID" "$SECRETA" "$BL" "noexiste"
correr poner ensayo "$ID"
si "rechaza argumentos de más (una llave pasada por argumento no se repite)" test "$RC" = 2
correr "$SECRETA" ensayo
si "rechaza una orden desconocida sin repetirla" test "$RC" = 2

# --- 2) poner: remoto, permisos y destino ---
mkdir -p "$(dirname "$RCLONE_CONFIG")"
printf '[otro]\ntype = local\n' > "$RCLONE_CONFIG"
printf '2000-01-01T00:00:00Z\n' > "$D/subida_fuera.txt"
# la única llave de age es la del «servidor»
age-keygen -o "$D/age_servidor.key" >/dev/null 2>&1
age-keygen -y "$D/age_servidor.key" > "$D/age_publica.txt"
poner ensayo "$ID" "$SECRETA" "$BL"
si "poner sale bien" test "$RC" = 0
si "configuración de rclone con permisos 600" test "$(stat -c %a "$RCLONE_CONFIG")" = 600
si "destino escrito" test "$(cat "$D/rclone_destino.txt")" = "misan-s3:cubo-inventado/copias"
si "la marca de otro destino se quita" test ! -e "$D/subida_fuera.txt"
for linea in "[otro]" "[misan-s3]" "provider = AWS" "region = us-east-1" "server_side_encryption = AES256" \
             "acl = bucket-owner-full-control" "no_check_bucket = true" "secret_access_key = $SECRETA"; do
  grep -qxF "$linea" "$RCLONE_CONFIG" || malo "en la configuración falta: ${linea%%=*}"
done
si "la configuración no pide ninguna ACL pública" bash -c '! grep -qE "^acl = (public|authenticated)" "$1"' _ "$RCLONE_CONFIG"
si "avisa de que sin llave de age de fuera las copias no sirven si se pierde el servidor" grep -q 'AVISO: las copias solo se abren' <<< "$SAL"
age-keygen 2>/dev/null | age-keygen -y >> "$D/age_publica.txt"   # ahora hay una de fuera
poner ensayo "$ID2" "$SECRETA" "$BL"
si "con una llave de age de fuera no avisa" bash -c '[[ "$1" != *"las copias solo se abren"* ]]' _ "$SAL"
si "poner otra vez cambia la llave sin repetir la sección" test "$(grep -c '^\[misan-s3\]' "$RCLONE_CONFIG")/$(grep -c "$ID2" "$RCLONE_CONFIG")/$(grep -c "$ID\$" "$RCLONE_CONFIG")" = "1/1/0"

# con «bash -x» tampoco salen
SAL=$(printf '%s\n%s\n%s\n' "$ID" "$SECRETA" "$BL" | bash -x "$INFRA/copias_fuera.sh" poner ensayo 2>&1); printf '%s\n' "$SAL" >> "$TODO"
si "con bash -x las llaves no aparecen" bash -c '[[ "$1" != *"$2"* && "$1" != *"$3"* ]]' _ "$SAL" "$ID" "$SECRETA"

# ni llegan como argumento a ningún programa
mkdir -p "$TMP/espia"
for p in rclone awk mktemp chmod mv mkdir grep tr stat head; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/argumentos"\nexec %s "$@"\n' "$TMP" "$(command -v "$p")" > "$TMP/espia/$p"
  chmod +x "$TMP/espia/$p"
done
PATH="$TMP/espia:$PATH" poner ensayo "$ID" "$SECRETA" "$BL"
si "las llaves no van en los argumentos de ningún programa" bash -c '[[ -s "$1" ]] && ! grep -qF -e "$2" -e "$3" "$1"' _ "$TMP/argumentos" "$ID" "$SECRETA"

# --- 3) probar / estado / quitar con un remoto local ---
alias_local() { # carpeta: cambia el remoto de S3 por una carpeta
  printf '[otro]\ntype = local\n[misan-s3]\ntype = alias\nremote = %s\n' "$1" > "$RCLONE_CONFIG"
}
alias_local "$TMP/fuera"
correr estado ensayo
si "estado antes de subir: puesto, ninguna subida, 0 copias" bash -c '[[ "$1" == *"destino: puesto"* && "$1" == *"última subida: ninguna"* && "$1" == *"copias fuera: 0"* ]]' _ "$SAL"
correr probar ensayo
si "probar sale bien" test "$RC" = 0
F="$TMP/fuera/cubo-inventado/copias/ensayo/$SELLO"
si "la copia más nueva está fuera, igual" diff -r "$MISAN_COPIAS/ensayo/$SELLO" "$F"
si "probar deja la marca" bash -c 'date -d "$(cat "$1" 2>/dev/null || echo nada)" >/dev/null 2>&1' _ "$D/subida_fuera.txt"
si "probar no hizo una copia nueva" test "$(find "$MISAN_COPIAS/ensayo" -mindepth 1 -maxdepth 1 -type d | wc -l)" = 1
correr probar ensayo
si "probar repetido sigue bien" test "$RC" = 0
correr estado ensayo
si "estado: 1 copia fuera y la subida de hace 0 h" bash -c '[[ "$1" == *"(hace 0 h)"* && "$1" == *"copias fuera: 1"* && "$1" != *cubo-inventado* ]]' _ "$SAL"

# salud.sh (con un docker de mentira que falla: aquí solo importa su línea de las copias de fuera)
mkdir -p "$TMP/sin-docker"; printf '#!/bin/sh\nexit 1\n' > "$TMP/sin-docker/docker"; chmod +x "$TMP/sin-docker/docker"
SAL=$(PATH="$TMP/sin-docker:$PATH" SALUD_SIN_PUBLICO=1 bash "$INFRA/salud.sh" ensayo 2>&1); printf '%s\n' "$SAL" >> "$TODO"
si "salud.sh dice «OK copias fuera del servidor»" grep -q '^OK     copias fuera del servidor: la última hace 0 h$' <<< "$SAL"

# si no queda fuera: distinto de 0 y la marca como estaba
printf '2000-01-01T00:00:00Z\n' > "$D/subida_fuera.txt"
: > "$TMP/no-es-carpeta"
alias_local "$TMP/no-es-carpeta"
correr probar ensayo
si "probar con el destino roto sale con 1" test "$RC" = 1
si "y no toca la marca" test "$(cat "$D/subida_fuera.txt")" = 2000-01-01T00:00:00Z

alias_local "$TMP/fuera"
crear otro
printf 'misan-s3:cubo-inventado/copias\n' > "$MISAN_RAIZ/otro/rclone_destino.txt"
correr quitar ensayo
si "quitar borra el destino y la marca" test "$RC$([[ -e "$D/rclone_destino.txt" || -e "$D/subida_fuera.txt" ]] && echo quedan)" = 0
si "la llave se queda si la usa otro entorno" grep -qxF '[misan-s3]' "$RCLONE_CONFIG"
correr quitar otro
si "sin nadie que la use, la sección se borra y las demás quedan" bash -c 'grep -qxF "[otro]" "$1" && ! grep -qF misan-s3 "$1"' _ "$RCLONE_CONFIG"
si "quitar no borra nada del destino" test -f "$F/base.dump.age"
correr estado ensayo
si "estado sin destino" bash -c '[[ "$1" == "destino: no hay"* ]]' _ "$SAL"
correr probar ensayo
si "probar sin destino sale con 1" test "$RC" = 1

# --- 4) falta rclone y no se puede instalar: mensaje claro ---
mkdir -p "$TMP/poco"
for p in bash env dirname id stat cat tr head grep awk mktemp chmod mv mkdir rm; do ln -s "$(command -v "$p")" "$TMP/poco/$p"; done
printf '#!/bin/sh\nexit 1\n' > "$TMP/poco/sudo"; cp "$TMP/poco/sudo" "$TMP/poco/apt-get"; chmod +x "$TMP/poco/sudo" "$TMP/poco/apt-get"
PATH="$TMP/poco" poner ensayo "$ID" "$SECRETA" "$BL"
si "sin rclone y sin poder instalarlo: falla diciendo por qué" bash -c '(( $1 != 0 )) && [[ "$2" == *"rclone"* && ( "$2" == *sudo* || "$2" == *apt* ) ]]' _ "$RC" "$SAL"
si "y no deja destino a medias" test ! -e "$D/rclone_destino.txt"

# --- 5) S3 de mentira: la llave solo escribe y lista ---
s3() { # puerto registro [--con-lectura]
  python3 -I "$AQUI/s3_de_mentira.py" "$1" "$TMP/s3-$1" "$2" "${@:3}" & PIDS+=("$!")
  for _ in $(seq 1 50); do (: < "/dev/tcp/127.0.0.1/$1") 2>/dev/null && return 0; sleep 0.1; done
  malo "el S3 de mentira no arrancó en el puerto $1"
}
por_s3() { export HTTP_PROXY="http://127.0.0.1:$1" http_proxy="http://127.0.0.1:$1" NO_PROXY="" no_proxy=""; }
rm -f "$RCLONE_CONFIG"
REG="$TMP/s3.log"; : > "$REG"
s3 19561 "$REG"; por_s3 19561
# más de 200 MiB: con los valores de rclone subiría por partes y la segunda pasada pediría permiso de lectura
head -c 215000000 /dev/zero > "$MISAN_COPIAS/ensayo/$SELLO/almacen.tar.zst.age"
( cd "$MISAN_COPIAS/ensayo/$SELLO" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
poner ensayo "$ID" "$SECRETA" "$BL"
printf 'endpoint = http://s3.prueba.invalid\n' >> "$RCLONE_CONFIG"   # la única diferencia con AWS
correr probar ensayo
si "S3: probar sale bien con una llave que solo escribe y lista" test "$RC" = 0
correr probar ensayo
si "S3: probar repetido (copia grande ya subida) sigue bien" test "$RC" = 0
printf 'cambiado\n' >> "$MISAN_COPIAS/ensayo/$SELLO/manifiesto.txt"
( cd "$MISAN_COPIAS/ensayo/$SELLO" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
correr probar ensayo
si "S3: un archivo cambiado se vuelve a subir sin permiso de borrado" test "$RC" = 0
correr estado ensayo
si "S3: estado cuenta 1 copia" grep -q '^copias fuera: 1$' <<< "$SAL"
si "S3: cifrado del lado de AWS en cada subida" bash -c 'grep -q "^PUT " "$1" && ! grep "^PUT [^ ]* \[\] " "$1" | grep -qv "sse=AES256"' _ "$REG"
si "S3: nunca pide borrar, crear el bucket, subir por partes ni leer" bash -c '! grep -qE "^(DELETE|HEAD|POST) |^PUT / |-> 403" "$1"' _ "$REG"
# la subida de siempre (la de un copia.sh anterior, sin la barra final) también vale
rclone copy "$MISAN_COPIAS/ensayo/$SELLO" "misan-s3:cubo-inventado/copias/ensayo/20000102-000000Z" --checksum > /dev/null 2>&1
si "S3: «rclone copy --checksum» sin barra final también sube" test "$?" = 0
rclone copy "misan-s3:cubo-inventado/copias/ensayo/$SELLO/" "$TMP/traida" --retries 1 > /dev/null 2>&1
si "S3: sin permiso de lectura NO se puede traer una copia" test ! -s "$TMP/traida/base.dump.age"
s3 19562 "$TMP/s3-lectura.log" --con-lectura; por_s3 19562
rclone copy "$MISAN_COPIAS/ensayo/$SELLO" "misan-s3:cubo-inventado/copias/ensayo/$SELLO/" --checksum > /dev/null 2>&1
rclone copy "misan-s3:cubo-inventado/copias/ensayo/$SELLO/" "$TMP/traida" --retries 1 > /dev/null 2>&1
si "S3: con permiso de lectura se trae igual que la local" diff -r "$MISAN_COPIAS/ensayo/$SELLO" "$TMP/traida"
por_s3 19561
poner ensayo "$ID" "$SECRETA" "otro-cubo us-east-1"
printf 'endpoint = http://s3.prueba.invalid\n' >> "$RCLONE_CONFIG"
correr probar ensayo
si "S3: acceso denegado -> sale con 1 y dice la causa" bash -c '(( $1 == 1 )) && [[ "$2" == *"CAUSA: acceso denegado"* && "$2" != *otro-cubo* ]]' _ "$RC" "$SAL"

si "las llaves no aparecen en ninguna salida" bash -c '! grep -qF -e "$2" -e "$3" -e "$4" "$1"' _ "$TODO" "$ID" "$SECRETA" "$ID2"

(( mal == 0 )) && echo "RESULTADO copias fuera: todo bien" || echo "RESULTADO copias fuera: hay fallas"
exit "$mal"
