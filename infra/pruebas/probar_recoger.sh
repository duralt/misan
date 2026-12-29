#!/usr/bin/env bash
# Prueba de la recogida de copias desde casa (copias_recoger.sh, lib/servir_copias.sh, tron/recoger_copias.sh y la
# línea de salud.sh) con datos INVENTADOS, sin Docker ni red.
#   bash infra/pruebas/probar_recoger.sh
# La parte principal usa un «ssh» de mentira que hace lo que sshd (corre el command= forzado con
# SSH_ORIGINAL_COMMAND). Si hay sshd, además levanta uno local en 127.0.0.1 y repite con ssh de verdad.
# shellcheck disable=SC2016
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
INFRA=$(cd "$AQUI/.." && pwd)
for c in ssh ssh-keygen ssh-keyscan sha256sum flock; do command -v "$c" >/dev/null || { echo "PRUEBA MAL: falta «$c» en esta máquina"; exit 1; }; done
TMP=$(mktemp -d) || exit 1
SSHD_PID=""
trap '[[ -z "$SSHD_PID" ]] || kill "$SSHD_PID" 2>/dev/null; rm -rf "${TMP:?}"' EXIT
mal=0
bien() { echo "PRUEBA bien: $*"; }
malo() { echo "PRUEBA MAL: $*"; mal=1; }
si() { local que="$1"; shift; if "$@"; then bien "$que"; else malo "$que"; fi; }

export MISAN_RAIZ="$TMP/raiz" MISAN_COPIAS="$TMP/copias"
export HOME="$TMP/servidor"   # authorized_keys de mentira: nunca se toca el de quien corre la prueba
mkdir -p "$HOME/.ssh"
D="$MISAN_RAIZ/ensayo"
crear_entorno() {
  mkdir -p "$MISAN_RAIZ/$1" "$MISAN_COPIAS/$1"
  printf "ANON_KEY='x'\nSERVICE_ROLE_KEY='x'\nPUERTO_KONG='1'\nAPI_HOST='api.ejemplo.test'\n" > "$MISAN_RAIZ/$1/.env"; : > "$MISAN_RAIZ/$1/compose.yml"
}
crear_copia() { # entorno sello
  local d="$MISAN_COPIAS/$1/$2"
  mkdir -p "$d"
  printf 'volcado cifrado de mentira %s %s\n' "$1" "$2" > "$d/base.dump.age"
  head -c 70000 /dev/urandom > "$d/almacen.tar.zst.age"
  printf 'entorno=%s\n' "$1" > "$d/manifiesto.txt"
  ( cd "$d" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
}
crear_entorno ensayo; crear_entorno otro
S1="$(date -u -d '2 days ago' +%Y%m%d-%H%M%SZ)"
S2="$(date -u -d '1 day ago' +%Y%m%d-%H%M%SZ)"
crear_copia ensayo "$S1"; crear_copia ensayo "$S2"
AJENO=20000101-000000Z; crear_copia otro "$AJENO"
mkdir -p "$MISAN_COPIAS/ensayo/.parcial-$S2"; echo x > "$MISAN_COPIAS/ensayo/.parcial-$S2/base.dump.age"

AUTH="$HOME/.ssh/authorized_keys"
ssh-keygen -q -t ed25519 -N '' -C despliegue -f "$TMP/despliegue"
printf '%s' "$(cat "$TMP/despliegue.pub")" > "$AUTH"   # sin salto de línea al final, a propósito
chmod 600 "$AUTH"
DESPLIEGUE=$(cat "$TMP/despliegue.pub")

recoger_srv() { SAL=$(bash "$INFRA/copias_recoger.sh" "$@" 2>&1); RC=$?; }
salud() { SAL=$(PATH="$TMP/sin-docker:$PATH" SALUD_SIN_PUBLICO=1 bash "$INFRA/salud.sh" ensayo 2>&1); }
mkdir -p "$TMP/sin-docker"; printf '#!/bin/sh\nexit 1\n' > "$TMP/sin-docker/docker"; chmod +x "$TMP/sin-docker/docker"

salud
si "salud: sin configurar -> AVISO" grep -q '^AVISO  copias en casa: nunca se configuró' <<< "$SAL"

# --- 1) Casa: preparar imprime solo la pública ---
CASA="$TMP/casa"
tron() { MISAN_CASA="$CASA" bash "$INFRA/tron/recoger_copias.sh" "$@"; }
PUB=$(tron preparar 2>/dev/null)
si "preparar imprime SOLO la llave pública" test "$PUB" = "$(cat "$CASA/llave/id_ed25519.pub")"
si "la llave privada queda con 600 y la carpeta con 700" test "$(stat -c '%a' "$CASA/llave/id_ed25519" "$CASA" | tr '\n' ' ')" = "600 700 "
tron preparar >/dev/null 2>&1
si "preparar otra vez no cambia la llave" test "$(cat "$CASA/llave/id_ed25519.pub")" = "$PUB"

# --- 2) permitir: llaves mal formadas, repetidas, idempotencia ---
BLOB=$(cut -d' ' -f2 <<< "$PUB")
rechaza_llave() { # etiqueta texto
  SAL=$(printf '%s' "$2" | bash "$INFRA/copias_recoger.sh" permitir ensayo 2>&1); RC=$?
  if (( RC != 0 )) && ! grep -q misan-recogida "$AUTH"; then bien "permitir rechaza $1"; else malo "permitir rechaza $1 (salida $RC)"; fi
}
ssh-keygen -q -t rsa -b 2048 -N '' -f "$TMP/rsa"
rechaza_llave "una entrada vacía" ""
rechaza_llave "una llave rsa" "$(cat "$TMP/rsa.pub")"
rechaza_llave "texto cualquiera" "hola"
rechaza_llave "una llave recortada" "ssh-ed25519 ${BLOB:0:40}"
rechaza_llave "una llave con opciones delante" "command=\"/bin/sh\" $PUB"
rechaza_llave "dos líneas" "$PUB"$'\n'"$DESPLIEGUE"
rechaza_llave "la llave del despliegue (ya entra sin restricciones)" "$DESPLIEGUE"
permitir() { SAL=$(printf '%s\n' "$2" | bash "$INFRA/copias_recoger.sh" permitir "$1" 2>&1); RC=$?; }
permitir ensayo "$PUB"
si "permitir una llave buena" test "$RC" = 0
permitir ensayo "$PUB"
si "permitir dos veces no duplica" test "$RC/$(grep -c 'misan-recogida:ensayo' "$AUTH")" = "0/1"
si "la línea lleva restrict y command forzado" grep -qE '^restrict,command="/bin/bash [^"]*/infra/lib/servir_copias\.sh ensayo [^"]*" ssh-ed25519 ' "$AUTH"
si "la llave del despliegue sigue igual" grep -qxF "$DESPLIEGUE" "$AUTH"
si "authorized_keys sigue con 600" test "$(stat -c %a "$AUTH")" = 600
permitir otro "$PUB"
si "la misma llave no sirve para otro entorno" test "$RC" != 0
recoger_srv estado ensayo
si "estado da la huella y no la llave" bash -c '[[ "$1" == *"llave autorizada: sí (SHA256:"* && "$1" == *"última recogida: ninguna"* && "$1" != *"$2"* ]]' _ "$SAL" "$BLOB"
salud
si "salud: recién autorizada -> AVISO" grep -q '^AVISO  copias en casa: llave recién autorizada' <<< "$SAL"
date -u -d '51 hours ago' +%Y-%m-%dT%H:%M:%SZ > "$D/recogida_permitida.txt"
salud
si "salud: autorizada hace 51 h sin ninguna recogida -> FALLA" grep -q '^FALLA  copias en casa: ninguna recogida' <<< "$SAL"

# --- 3) El guion forzado: solo «lista» y «dame», nada más ---
forzado() { grep -E 'misan-recogida:ensayo$' "$AUTH" | sed 's/^restrict,command="//; s/" ssh-ed25519 .*//'; }
pedir() { env SSH_ORIGINAL_COMMAND="$1" /bin/sh -c "$(forzado)" > "$TMP/pedido.out" 2> "$TMP/pedido.err"; RC=$?; }
niega() {
  pedir "$1"
  if (( RC != 0 )) && [[ ! -s "$TMP/pedido.out" && ! -e "$D/recogida_fuera.txt" ]]; then bien "rechaza: $2"; else malo "rechaza: $2 (salida $RC)"; fi
}
niega "" "sin orden (intento de sesión)"
niega "id" "una orden cualquiera"
niega "lista; id" "lista con algo pegado"
niega "lista extra" "lista con argumentos"
niega $'lista\nid' "dos líneas"
niega "dame ../ensayo/${S1}_base.dump.age" "una ruta con .."
niega "dame ${S1}/base.dump.age" "una ruta con /"
niega "dame /etc/passwd" "una ruta absoluta"
niega "dame ${S1}_../../../.env" "un archivo fuera de la copia"
niega "dame ${S1}_*" "un comodín"
niega "dame ${AJENO}_base.dump.age" "una copia de otro entorno"
niega "dame ${S1}_conteos.txt" "un archivo que no es de la copia"
niega "dame ${S1}_base.dump.age ${S2}_base.dump.age" "dos nombres"
niega "dame .parcial-${S2}_base.dump.age" "una copia a medias"
niega 'dame $(id)' "una sustitución de órdenes"
niega "scp -f ${S1}_base.dump.age" "scp"
pedir lista
si "lista: 8 archivos de este entorno y ninguno de otro" bash -c '[[ $1 == 0 && $(grep -c . "$2") == 9 && $(tail -n1 "$2") == "FIN 8" ]] && ! grep -q "$3" "$2"' _ "$RC" "$TMP/pedido.out" "$AJENO"
si "lista deja la marca" test -s "$D/recogida_fuera.txt"
rm -f "${D:?}/recogida_fuera.txt"
pedir "dame ${S1}_almacen.tar.zst.age"
si "dame vuelca el archivo idéntico" cmp -s "$TMP/pedido.out" "$MISAN_COPIAS/ensayo/$S1/almacen.tar.zst.age"
si "dame deja la marca" test -s "$D/recogida_fuera.txt"
salud
si "salud: recogida reciente -> OK" grep -q '^OK     copias en casa: última recogida hace 0 h$' <<< "$SAL"
date -u -d '51 hours ago' +%Y-%m-%dT%H:%M:%SZ > "$D/recogida_fuera.txt"
salud
si "salud: última recogida hace 51 h -> FALLA" grep -q '^FALLA  copias en casa: última recogida hace 51 h' <<< "$SAL"

# --- 4) recoger (ssh de mentira) ---
mkdir -p "$TMP/falso-ssh"
cat > "$TMP/falso-ssh/ssh" <<FIN
#!/usr/bin/env bash
orden="\${*: -1}"
echo "\$orden" >> "$TMP/ordenes"
forzado=\$(grep -E 'misan-recogida:ensayo\$' "$AUTH" | sed 's/^restrict,command="//; s/" ssh-ed25519 .*//')
[[ -n "\$forzado" ]] || { echo "Permission denied (publickey)." >&2; exit 255; }
if [[ -e "$TMP/corromper" && "\$orden" == dame*base.dump.age ]]; then echo basura; exit 0; fi
if [[ -e "$TMP/cortar" && "\$orden" == lista ]]; then SSH_ORIGINAL_COMMAND=lista /bin/sh -c "\$forzado" | head -n 2; exit 0; fi
SSH_ORIGINAL_COMMAND="\$orden" exec /bin/sh -c "\$forzado"
FIN
chmod +x "$TMP/falso-ssh/ssh"
printf 'SERVIDOR=nadie@servidor.invalid\nPUERTO=22\nENTORNO=ensayo\nRETENER_DIAS=90\nRETENER_MINIMO=14\n' > "$CASA/config"
echo "servidor.invalid ssh-ed25519 $BLOB" > "$CASA/known_hosts"
recoger() { : > "$TMP/ordenes"; SAL=$(PATH="$TMP/falso-ssh:$PATH" tron recoger 2>&1); RC=$?; }
recoger
si "recoger sale bien" test "$RC" = 0
si "las dos copias quedan idénticas" bash -c 'diff -r "$1/$3" "$2/$3" && diff -r "$1/$4" "$2/$4"' _ "$MISAN_COPIAS/ensayo" "$CASA/copias" "$S1" "$S2"
recoger
si "recoger otra vez no baja nada" test "$RC/$(grep -c '^dame' "$TMP/ordenes")" = "0/0"
SAL=$(tron estado 2>&1)
si "estado: 2 copias y la más nueva" bash -c '[[ "$1" == *"copias completas: 2"* && "$1" == *"la más nueva: $2"* && "$1" == *"espacio libre:"* ]]' _ "$SAL" "$S2"

# un archivo que llega corrupto no sustituye a uno bueno
BUENO=$(sha256sum < "$CASA/copias/$S1/base.dump.age")
printf 'otra cosa\n' >> "$MISAN_COPIAS/ensayo/$S1/base.dump.age"
( cd "$MISAN_COPIAS/ensayo/$S1" && sha256sum base.dump.age almacen.tar.zst.age manifiesto.txt > SHA256SUMS )
: > "$TMP/corromper"
recoger
si "con un archivo corrupto, recoger sale con 1" test "$RC" = 1
si "y el bueno sigue intacto, sin restos" bash -c '[[ $(sha256sum < "$1") == "$2" ]] && ! ls -A "${1%/*}" | grep -q parcial' _ "$CASA/copias/$S1/base.dump.age" "$BUENO"
si "queda pendiente para reintentar" test -e "$CASA/fallo"
rm -f "${TMP:?}/corromper"
recoger
si "si el servidor cambió una copia, la nueva entra y la anterior se guarda aparte" bash -c '[[ $1 == 0 ]] && cmp -s "$2" "$3" && [[ $(sha256sum < "$2".anterior-*) == "$4" ]]' _ "$RC" "$CASA/copias/$S1/base.dump.age" "$MISAN_COPIAS/ensayo/$S1/base.dump.age" "$BUENO"
: > "$TMP/cortar"
recoger
si "una lista cortada se rechaza" test "$RC" = 1
rm -f "${TMP:?}/cortar"
recoger
si "tras la falla, la siguiente sale bien y limpia la marca" test "$RC$([[ -e "$CASA/fallo" ]] && echo x)" = 0

# retención: viejas fuera, pero nunca menos de RETENER_MINIMO
for n in 01 02 03 04; do cp -r "$CASA/copias/$S2" "$CASA/copias/200001$n-000000Z"; done
sed -i 's/^RETENER_MINIMO=.*/RETENER_MINIMO=4/' "$CASA/config"
recoger
si "retención: borra las viejas pero conserva las 4 más nuevas" test "$(cd "$CASA/copias" && printf '%s ' *)" = "20000103-000000Z 20000104-000000Z $S1 $S2 "
si "el registro no lleva la dirección del servidor" bash -c '[[ -s "$1" ]] && ! grep -q "servidor.invalid\|nadie@" "$1"' _ "$CASA/recoger.log"

# quitar
recoger_srv quitar ensayo
si "quitar retira la línea y deja la del despliegue" bash -c '! grep -q misan-recogida "$1" && grep -qxF "$2" "$1"' _ "$AUTH" "$DESPLIEGUE"
recoger
si "sin autorización, recoger falla diciendo por qué" bash -c '(( $1 == 1 )) && [[ "$2" == *"no acepta la llave"* ]]' _ "$RC" "$SAL"
salud
si "salud: tras quitar -> AVISO" grep -q '^AVISO  copias en casa: nunca se configuró' <<< "$SAL"

# instalar-tarea con crontab de mentira (sin systemd de usuario) y con systemctl de mentira
mkdir -p "$TMP/tarea"
printf '#!/bin/sh\nexit 1\n' > "$TMP/tarea/systemctl"
printf '#!/bin/sh\nif [ "$1" = -l ]; then cat "%s" 2>/dev/null; else cat > "%s"; fi\n' "$TMP/crontab" "$TMP/crontab" > "$TMP/tarea/crontab"
chmod +x "$TMP/tarea/systemctl" "$TMP/tarea/crontab"
echo '1 2 * * * otra-cosa' > "$TMP/crontab"
PATH="$TMP/tarea:$PATH" tron instalar-tarea >/dev/null 2>&1; PATH="$TMP/tarea:$PATH" tron instalar-tarea >/dev/null 2>&1
si "cron: 3 líneas propias sin duplicar y respeta las demás" test "$(grep -c 'misan-casa' "$TMP/crontab")/$(grep -c otra-cosa "$TMP/crontab")" = "3/1"
printf '#!/bin/sh\nexit 0\n' > "$TMP/tarea/systemctl"; printf '#!/bin/sh\nexit 0\n' > "$TMP/tarea/loginctl"; chmod +x "$TMP/tarea/systemctl" "$TMP/tarea/loginctl"
XDG_CONFIG_HOME="$TMP/xdg" PATH="$TMP/tarea:$PATH" tron instalar-tarea >/dev/null 2>&1
si "systemd: temporizador diario y reintento" bash -c 'grep -q "^Persistent=true" "$1/misan-copias.timer" && grep -q "^Restart=on-failure" "$1/misan-copias.service"' _ "$TMP/xdg/systemd/user"

# --- 5) Con sshd de verdad (en 127.0.0.1) ---
SSHD=$(command -v sshd || echo /usr/sbin/sshd)
if [[ ! -x "$SSHD" ]]; then
  echo "(sin sshd en esta máquina: se salta la parte con ssh de verdad)"
else
  [[ $(id -u) != 0 ]] || mkdir -p /run/sshd
  ssh-keygen -q -t ed25519 -N '' -f "$TMP/host"
  PUERTO=$(( 20000 + RANDOM % 20000 ))
  printf '%s\n' "Port $PUERTO" "ListenAddress 127.0.0.1" "HostKey $TMP/host" "PidFile $TMP/sshd.pid" "AuthorizedKeysFile $AUTH" \
    "StrictModes no" "UsePAM no" "PasswordAuthentication no" "PermitRootLogin prohibit-password" "Subsystem sftp internal-sftp" > "$TMP/sshd_config"
  "$SSHD" -D -f "$TMP/sshd_config" -E "$TMP/sshd.log" & SSHD_PID=$!
  for _ in $(seq 1 50); do (: < "/dev/tcp/127.0.0.1/$PUERTO") 2>/dev/null && break; sleep 0.1; done
  permitir ensayo "$PUB"
  CASA="$TMP/casa2"
  mkdir -p "$CASA/llave"; cp "$TMP/casa/llave/"* "$CASA/llave/"
  printf 'SERVIDOR=%s@127.0.0.1\nPUERTO=%s\nENTORNO=ensayo\n' "$(id -un)" "$PUERTO" > "$CASA/config"
  HUELLA=$(ssh-keygen -lf "$TMP/host.pub" | awk '{print $2}')
  tron preparar "SHA256:$(printf 'A%.0s' {1..43})" >/dev/null 2>&1; RC=$?
  si "sshd: una huella distinta de la esperada hace fallar y no fija nada" test "$RC$([[ -e "$CASA/known_hosts" ]] && echo x)" = 1
  tron preparar "$HUELLA" >/dev/null 2>&1
  si "sshd: con la huella esperada queda fijada" test -s "$CASA/known_hosts"
  SAL=$(tron recoger 2>&1); RC=$?
  si "sshd: recoger de verdad baja las copias iguales" bash -c '(( $1 == 0 )) && diff -r "$2/$4" "$3/$4" && diff -r "$2/$5" "$3/$5"' _ "$RC" "$MISAN_COPIAS/ensayo" "$CASA/copias" "$S1" "$S2"
  (( RC == 0 )) || { printf '%s\n' "$SAL"; tail -n 15 "$TMP/sshd.log"; }
  S=(ssh -F /dev/null -p "$PUERTO" -i "$CASA/llave/id_ed25519" -o IdentitiesOnly=yes -o BatchMode=yes -o UserKnownHostsFile="$CASA/known_hosts" -o StrictHostKeyChecking=yes "$(id -un)@127.0.0.1")
  SAL=$("${S[@]}" 'cat /etc/passwd' </dev/null 2>&1); RC=$?
  si "sshd: otra orden se rechaza" bash -c '(( $1 != 0 )) && [[ "$2" == *rechazado* && "$2" != *root:* ]]' _ "$RC" "$SAL"
  SAL=$("${S[@]}" -tt </dev/null 2>&1); RC=$?
  si "sshd: sin terminal" bash -c '(( $1 != 0 )) && [[ "$2" == *"PTY allocation request failed"* ]]' _ "$RC" "$SAL"
  SAL=$("${S[@]}" </dev/null 2>&1); RC=$?
  si "sshd: sin orden no hay sesión" bash -c '(( $1 != 0 )) && [[ "$2" == *rechazado* ]]' _ "$RC" "$SAL"
  SAL=$(timeout 15 "${S[@]}" -W "127.0.0.1:$PUERTO" </dev/null 2>&1); RC=$?
  si "sshd: sin reenvío de puertos" bash -c '(( $1 != 0 )) && [[ "$2" != *SSH-2.0* ]]' _ "$RC" "$SAL"
  SAL=$(timeout 15 "${S[@]}" -s sftp </dev/null 2>&1); RC=$?
  si "sshd: sin sftp" test "$RC" != 0
fi

(( mal == 0 )) && echo "RESULTADO recogida en casa: todo bien" || echo "RESULTADO recogida en casa: hay fallas"
exit "$mal"
