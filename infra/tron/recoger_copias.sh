#!/usr/bin/env bash
# Para el servidor de casa: trae por SSH las copias (ya cifradas) del servidor de MiSan y las guarda.
# Autocontenido (bash, ssh, ssh-keygen, ssh-keyscan, sha256sum): se copia tal cual.
#
#   recoger_copias.sh preparar [huella]  crea la carpeta y la llave; imprime SOLO la llave PÚBLICA. Con SERVIDOR ya
#                                        puesto en «config», fija la huella del servidor (si se pasa SHA256:..., exige esa)
#   recoger_copias.sh recoger            baja lo que falte, comprueba tamaño y sha256, y aplica la retención
#   recoger_copias.sh estado             cuántas copias hay, la más nueva, espacio usado y libre
#   recoger_copias.sh instalar-tarea     tarea diaria (systemd de usuario, o cron) con reintentos
#
# Todo vive en ~/misan-copias (o MISAN_CASA). La dirección del servidor solo se escribe en ~/misan-copias/config.
# Esta máquina no puede abrir las copias (no tiene la llave privada de age): solo las almacena.

set -euo pipefail
export LC_ALL=C
umask 077

BASE="${MISAN_CASA:-$HOME/misan-copias}"
CONFIG="$BASE/config"
LLAVE="$BASE/llave/id_ed25519"
CONOCIDOS="$BASE/known_hosts"
COPIAS="$BASE/copias"
REGISTRO="$BASE/recoger.log"
SELLO_RE='[0-9]{8}-[0-9]{6}Z'
ARCHIVOS_RE='base\.dump\.age|almacen\.tar\.zst\.age|manifiesto\.txt|SHA256SUMS'
ARCHIVOS=(base.dump.age almacen.tar.zst.age manifiesto.txt SHA256SUMS)

decir() { printf '%s\n' "$*" >&2; }
fallar() { decir "ERROR: $*"; exit 1; }
anotar() { decir "$*"; printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$REGISTRO"; }

# Lee «CLAVE=valor» de config sin ejecutarlo.
conf() { # CLAVE valor-por-defecto
  local v=""
  [[ ! -f "$CONFIG" ]] || v=$(sed -n "s/^[[:space:]]*$1=//p" "$CONFIG" | tail -n 1 | tr -d "\"' \t\r")
  printf '%s' "${v:-$2}"
}

leer_config() {
  SERVIDOR=$(conf SERVIDOR "")
  PUERTO=$(conf PUERTO 22)
  ENTORNO=$(conf ENTORNO piloto)
  RETENER_DIAS=$(conf RETENER_DIAS 90)
  RETENER_MINIMO=$(conf RETENER_MINIMO 14)
  [[ -z "$SERVIDOR" || "$SERVIDOR" =~ ^[a-z_][a-z0-9_-]*@[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || fallar "SERVIDOR debe ser usuario@host (en $CONFIG)"
  [[ "$PUERTO" =~ ^[0-9]{1,5}$ ]] || fallar "PUERTO no es un número"
  [[ "$ENTORNO" =~ ^[a-z][a-z0-9-]{1,20}$ ]] || fallar "ENTORNO no es válido"
  [[ "$RETENER_DIAS" =~ ^[1-9][0-9]{0,4}$ && "$RETENER_MINIMO" =~ ^[1-9][0-9]{0,4}$ ]] || fallar "RETENER_DIAS y RETENER_MINIMO deben ser números mayores que 0"
}

preparar() { # [huella esperada]
  local esperada="${1:-}" host vista tmp
  [[ -z "$esperada" || "$esperada" =~ ^SHA256:[A-Za-z0-9+/]{43}$ ]] || fallar "la huella esperada debe tener la forma SHA256:..."
  mkdir -p "$BASE/llave" "$COPIAS"
  chmod 700 "$BASE" "$BASE/llave" "$COPIAS"
  if [[ ! -f "$CONFIG" ]]; then
    printf '%s\n' '# Servidor de MiSan (usuario@host). Este archivo se queda en esta máquina.' 'SERVIDOR=' 'PUERTO=22' \
      'ENTORNO=piloto' 'RETENER_DIAS=90' 'RETENER_MINIMO=14' > "$CONFIG"
  fi
  [[ -f "$LLAVE" ]] || ssh-keygen -q -t ed25519 -N '' -C "misan-casa" -f "$LLAVE" >&2
  chmod 600 "$LLAVE"
  [[ -f "$LLAVE.pub" ]] || ssh-keygen -y -f "$LLAVE" > "$LLAVE.pub"
  leer_config
  if [[ -z "$SERVIDOR" ]]; then
    decir "Falta SERVIDOR=usuario@host en $CONFIG; ponlo y corre «preparar <huella>» otra vez para fijar la huella."
  else
    host="${SERVIDOR#*@}"
    tmp=$(mktemp "$BASE/.huella.XXXXXX")
    ssh-keyscan -T 20 -t ed25519 -p "$PUERTO" "$host" > "$tmp" 2>/dev/null || true
    [[ -s "$tmp" ]] || { rm -f "${tmp:?}"; fallar "no se pudo leer la huella del servidor (¿dirección y puerto correctos?)"; }
    vista=$(ssh-keygen -lf "$tmp" | awk 'NR == 1 {print $2}')
    if [[ -n "$esperada" ]]; then
      [[ "$vista" == "$esperada" ]] || { rm -f "${tmp:?}"; fallar "la huella del servidor es $vista y NO la esperada: no se fija nada"; }
      mv "$tmp" "$CONOCIDOS"
      decir "Huella del servidor comprobada y fijada: $vista"
    elif [[ -s "$CONOCIDOS" ]]; then
      if [[ "$(ssh-keygen -lf "$CONOCIDOS" | awk 'NR == 1 {print $2}')" != "$vista" ]]; then
        rm -f "${tmp:?}"; fallar "el servidor presenta OTRA huella ($vista) que la fijada; si de verdad cambió, corre «preparar SHA256:...»"
      fi
      rm -f "${tmp:?}"
    else
      mv "$tmp" "$CONOCIDOS"
      decir "Huella fijada SIN comprobar: $vista  (compárala con la del servidor)"
    fi
  fi
  cat "$LLAVE.pub"
}

remoto() { # orden
  ssh -F /dev/null -n -T -p "$PUERTO" -i "$LLAVE" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile="$CONOCIDOS" -o GlobalKnownHostsFile=/dev/null -o HostKeyAlgorithms=ssh-ed25519 \
    -o ConnectTimeout=20 -o ServerAliveInterval=30 -o ServerAliveCountMax=10 "$SERVIDOR" "$1"
}

# Del mensaje de ssh solo se guarda la causa (su texto lleva la dirección del servidor).
causa_ssh() {
  if grep -qiE 'host key verification failed|identification has changed' "$1"; then echo "la huella del servidor no coincide con la fijada"
  elif grep -qi 'permission denied' "$1"; then echo "el servidor no acepta la llave (¿está autorizada?)"
  elif grep -qiE 'could not resolve|connection refused|timed out|unreachable|no route|connection closed|reset by peer' "$1"; then echo "no se pudo conectar"
  else echo "falló la conexión"; fi
}

coincide() { # archivo bytes sha256
  [[ -f "$1" ]] && [[ "$(stat -c %s "$1")" == "$2" ]] && [[ "$(sha256sum < "$1" | cut -c1-64)" == "$3" ]]
}

completa() { # carpeta de una copia
  local f
  for f in "${ARCHIVOS[@]}"; do [[ -f "$1/$f" ]] || return 1; done
}

sellos() { # todas las carpetas de copias, de la más vieja a la más nueva
  local d
  for d in "$COPIAS"/*/; do
    d="${d%/}"
    if [[ "${d##*/}" =~ ^${SELLO_RE}$ && ! -L "$d" ]]; then printf '%s\n' "${d##*/}"; fi
  done
}

limpiar_temporales() {
  rm -f "${BASE:?}"/.ssh.* "${BASE:?}"/.lista.* "${COPIAS:?}"/*/.parcial.* 2>/dev/null || true
}

retencion() {
  local corte s i n completas=()
  corte=$(date -u -d "$RETENER_DIAS days ago" +%Y%m%d-%H%M%SZ)
  while IFS= read -r s; do
    if [[ -n "$s" ]] && completa "$COPIAS/$s"; then completas+=("$s"); fi
  done < <(sellos)
  n=${#completas[@]}
  # solo copias completas y viejas, y nunca ninguna de las RETENER_MINIMO más nuevas
  for (( i = 0; i < n - RETENER_MINIMO; i++ )); do
    s="${completas[$i]}"
    [[ "$s" < "$corte" ]] || continue
    rm -rf -- "${COPIAS:?}/${s:?}"
    anotar "copia vieja borrada: $s"
  done
}

recoger() {
  leer_config
  [[ -n "$SERVIDOR" ]] || fallar "falta SERVIDOR=usuario@host en $CONFIG"
  [[ -f "$LLAVE" && -s "$CONOCIDOS" ]] || fallar "falta la llave o la huella del servidor: corre «preparar <huella>»"
  mkdir -p "$COPIAS"
  if command -v flock >/dev/null; then
    exec 9> "$BASE/.candado"
    flock -n 9 || fallar "ya hay otra recogida corriendo"
  fi
  if [[ -f "$REGISTRO" ]] && (( $(stat -c %s "$REGISTRO") > 262144 )); then mv -f "$REGISTRO" "$REGISTRO.1"; fi
  : > "$BASE/fallo"   # se quita solo al terminar bien (lo mira «reintentar»)
  limpiar_temporales

  local err lista linea nombre bytes suma sello archivo destino tmp libre n=0 bajadas=0 malas=0 fin=""
  err=$(mktemp "$BASE/.ssh.XXXXXX"); lista=$(mktemp "$BASE/.lista.XXXXXX")
  trap limpiar_temporales EXIT
  if ! remoto lista > "$lista" 2> "$err"; then anotar "FALLA: no hay lista: $(causa_ssh "$err")"; exit 1; fi
  local patron="^(${SELLO_RE})_(${ARCHIVOS_RE}) ([0-9]{1,15}) ([0-9a-f]{64})\$"
  local entradas=()
  while IFS= read -r linea; do
    if [[ -z "$fin" && "$linea" =~ $patron ]]; then entradas+=("$linea")
    elif [[ -z "$fin" && "$linea" =~ ^FIN\ ([0-9]+)$ ]]; then fin="${BASH_REMATCH[1]}"
    else anotar "FALLA: la lista del servidor trae algo que no se esperaba"; exit 1; fi
  done < "$lista"
  [[ -n "$fin" && "$fin" == "${#entradas[@]}" ]] || { anotar "FALLA: la lista llegó incompleta"; exit 1; }

  for linea in ${entradas[@]+"${entradas[@]}"}; do
    read -r nombre bytes suma <<< "$linea"
    sello="${nombre%%_*}"; archivo="${nombre#*_}"
    destino="$COPIAS/$sello/$archivo"
    n=$((n + 1))
    if coincide "$destino" "$bytes" "$suma"; then continue; fi
    mkdir -p "$COPIAS/$sello"
    libre=$(df -Pk "$COPIAS" | awk 'NR == 2 {print $4}')
    if (( libre < bytes / 1024 + 102400 )); then anotar "FALLA: no hay espacio para $nombre"; malas=$((malas + 1)); continue; fi
    tmp="$COPIAS/$sello/.parcial.$archivo"
    if ! remoto "dame $nombre" > "$tmp" 2> "$err"; then
      anotar "FALLA: no se pudo bajar $nombre: $(causa_ssh "$err")"; rm -f "${tmp:?}"; malas=$((malas + 1)); continue
    fi
    if ! coincide "$tmp" "$bytes" "$suma"; then
      anotar "FALLA: $nombre llegó distinto (tamaño o sha256); se descarta"; rm -f "${tmp:?}"; malas=$((malas + 1)); continue
    fi
    # Nunca se pisa lo que ya había: si cambió (disco dañado aquí, o el servidor cambió una copia), se aparta.
    if [[ -e "$destino" ]]; then
      mv "$destino" "$destino.anterior-$(date -u +%Y%m%d%H%M%S)"
      anotar "AVISO: $nombre era distinto del que ya había; el anterior se guardó aparte"
    fi
    mv "$tmp" "$destino"
    bajadas=$((bajadas + 1))
  done

  retencion
  if (( malas > 0 )); then anotar "FALLA: $bajadas archivo(s) bajados, $malas sin bajar"; exit 1; fi
  rm -f "${BASE:?}/fallo"
  date -u +%Y-%m-%dT%H:%M:%SZ > "$BASE/ultima_recogida"
  if (( n == 0 )); then anotar "AVISO: el servidor no tiene ninguna copia que ofrecer"
  else anotar "bien: $bajadas archivo(s) nuevos de $n en el servidor"; fi
}

estado() {
  local s total=0 nueva=""
  [[ -d "$COPIAS" ]] || fallar "todavía no hay nada: corre «preparar»"
  while IFS= read -r s; do
    if [[ -n "$s" ]] && completa "$COPIAS/$s"; then total=$((total + 1)); nueva="$s"; fi
  done < <(sellos)
  echo "copias completas: $total"
  echo "la más nueva: ${nueva:-ninguna}"
  echo "última recogida buena: $(head -n1 "$BASE/ultima_recogida" 2>/dev/null || echo ninguna)"
  [[ ! -e "$BASE/fallo" ]] || echo "AVISO: el último intento no terminó bien (mira $REGISTRO)"
  echo "espacio usado: $(du -sh "$COPIAS" | cut -f1)"
  echo "espacio libre: $(df -Ph "$COPIAS" | awk 'NR == 2 {print $4}')"
}

instalar_tarea() {
  local yo destino="$BASE/recoger_copias.sh" unidades
  yo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
  [[ -f "$LLAVE" ]] || fallar "corre primero «preparar»"
  [[ "$BASE" =~ ^/[A-Za-z0-9._/-]+$ ]] || fallar "la carpeta $BASE tiene espacios o caracteres raros"
  [[ "$yo" -ef "$destino" ]] || install -m 700 "$yo" "$destino"
  if command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
    unidades="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
    mkdir -p "$unidades"
    cat > "$unidades/misan-copias.service" <<FIN
[Unit]
Description=Recoger las copias de MiSan
StartLimitIntervalSec=20h
StartLimitBurst=6

[Service]
Type=oneshot
Environment=MISAN_CASA=$BASE
ExecStart=/bin/bash $destino recoger
# si falla, otra vez en una hora (hasta agotar StartLimitBurst)
Restart=on-failure
RestartSec=1h
FIN
    cat > "$unidades/misan-copias.timer" <<FIN
[Unit]
Description=Recoger las copias de MiSan cada día

[Timer]
OnCalendar=*-*-* 09:00:00
# si la máquina estaba apagada a esa hora, corre al encender
Persistent=true
RandomizedDelaySec=10m

[Install]
WantedBy=timers.target
FIN
    systemctl --user daemon-reload
    systemctl --user enable --now misan-copias.timer
    echo "Tarea puesta: temporizador de usuario «misan-copias.timer», cada día a las 09:00; si falla, reintenta cada hora."
    if loginctl enable-linger "$(id -un)" >/dev/null 2>&1; then echo "Corre aunque no haya sesión abierta (linger activado)."
    else echo "FALTA para que corra sin sesión abierta: sudo loginctl enable-linger $(id -un)"; fi
  elif command -v crontab >/dev/null; then
    local orden="MISAN_CASA=$BASE /bin/bash $destino" actual
    actual=$(crontab -l 2>/dev/null || true)
    { [[ -z "$actual" ]] || grep -v '# misan-casa$' <<< "$actual" || true
      echo "0 9 * * * $orden recoger >/dev/null 2>&1 # misan-casa"
      echo "0 11,13,15,17,19,21 * * * $orden reintentar >/dev/null 2>&1 # misan-casa"
      echo "@reboot sleep 120; $orden recoger >/dev/null 2>&1 # misan-casa"
    } | crontab -
    echo "Tarea puesta en cron: cada día a las 09:00 y al encender; si falló, reintenta cada 2 h hasta las 21:00."
  else
    fallar "no hay systemd de usuario ni crontab en esta máquina"
  fi
  echo "La tarea usa $destino"
}

case "${1:-}" in
  preparar) preparar "${2:-}" ;;
  recoger) recoger ;;
  reintentar) if [[ -e "$BASE/fallo" ]]; then recoger; fi ;;   # lo usa cron
  estado) estado ;;
  instalar-tarea) instalar_tarea ;;
  *) decir "uso: recoger_copias.sh preparar [huella] | recoger | estado | instalar-tarea"; exit 2 ;;
esac
