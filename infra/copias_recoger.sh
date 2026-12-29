#!/usr/bin/env bash
# Segunda copia fuera del servidor: un servidor de casa viene a BUSCAR las copias por SSH (este servidor nunca
# entra allí ni guarda llaves de allí). Aquí solo se autoriza su llave PÚBLICA, y solo para leer las copias.
#
#   copias_recoger.sh permitir <entorno>   lee de la entrada estándar UNA llave pública ssh-ed25519
#   copias_recoger.sh estado <entorno>     si hay llave (huella, no la llave) y cuándo fue la última recogida
#   copias_recoger.sh quitar <entorno>     retira la autorización
#
# La línea de authorized_keys lleva «restrict» (sin pty ni reenvíos) y un «command=» forzado a
# lib/servir_copias.sh, que solo atiende «lista» y «dame <nombre>». Se corre como el usuario de despliegue
# (el dueño de las copias). Las demás líneas de authorized_keys no se tocan. No imprime secretos.

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

uso() { echo "uso: copias_recoger.sh permitir|estado|quitar <entorno>" >&2; exit 2; }
(( $# == 2 )) || uso
ORDEN="$1"
ENTORNO="$2"
case "$ORDEN" in permitir|estado|quitar) ;; *) uso ;; esac
carpeta_entorno "$ENTORNO"

AUTH="${HOME}/.ssh/authorized_keys"
MARCA="misan-recogida:${ENTORNO}"
# Las líneas que puso este script para este entorno (y ninguna otra).
NUESTRA="^restrict,command=\"[^\"]*\" ssh-ed25519 [A-Za-z0-9+/]+ ${MARCA}\$"
SERVIR="${RAIZ_MISAN}/infra/lib/servir_copias.sh"
COPIAS="${RAIZ_COPIAS}/${ENTORNO}"

linea_actual() { grep -E -m1 "$NUESTRA" "$AUTH" 2>/dev/null || true; }

# Reescribe authorized_keys sin las líneas de este entorno y, si se pasa, con una línea nueva. De golpe y con 600.
reescribir() { # [línea nueva]
  local tmp
  tmp=$(umask 077; mktemp "${AUTH}.XXXXXX")
  if [[ -f "$AUTH" ]]; then
    # awk (y no grep -v) para que un archivo que queda vacío no cuente como error; además cierra la última línea
    NUESTRA_ENV="$NUESTRA" awk 'BEGIN { p = ENVIRON["NUESTRA_ENV"] } $0 !~ p' "$AUTH" > "$tmp"
  fi
  if [[ -n "${1:-}" ]]; then printf '%s\n' "$1" >> "$tmp"; fi
  chmod 600 "$tmp"
  mv "$tmp" "$AUTH"
}

candado() {
  install -d -m 700 "${HOME}/.ssh"
  exec 8> "${HOME}/.ssh/.misan-recogida.candado"
  flock -w 30 8 || fallar "hay otra orden de copias_recoger.sh corriendo"
}

case "$ORDEN" in
  permitir)
    command -v ssh-keygen >/dev/null || fallar "falta «ssh-keygen»"
    entrada=$(head -c 2000 | tr -d '\r')   # $(...) ya quita los saltos de línea del final
    [[ -n "$entrada" ]] || fallar "no llegó ninguna llave por la entrada estándar"
    [[ "$entrada" != *$'\n'* ]] || fallar "la llave debe ser UNA sola línea"
    patron='^ssh-ed25519 (AAAAC3NzaC1lZDI1NTE5AAAAI[A-Za-z0-9+/]{43})( [^[:cntrl:]]*)?$'
    [[ "$entrada" =~ $patron ]] || fallar "no es una llave pública ssh-ed25519 bien formada (sin opciones delante)"
    blob="${BASH_REMATCH[1]}"
    printf 'ssh-ed25519 %s\n' "$blob" | ssh-keygen -lf - >/dev/null 2>&1 || fallar "ssh-keygen no reconoce esa llave"
    for ruta in "$SERVIR" "$COPIAS" "$DIR"; do
      [[ "$ruta" =~ ^/[A-Za-z0-9._/-]+$ ]] || fallar "hay una ruta con caracteres que no se admiten en authorized_keys"
    done
    candado
    # sshd usa la PRIMERA línea que coincide: si la llave ya entra por otra línea, las restricciones no valdrían.
    if [[ -f "$AUTH" ]] && NUESTRA_ENV="$NUESTRA" BLOB="$blob" awk '
         BEGIN { p = ENVIRON["NUESTRA_ENV"]; b = ENVIRON["BLOB"] } $0 !~ p && $0 !~ /^[[:space:]]*#/ && index($0, b) { hay = 1 } END { exit !hay }' "$AUTH"; then
      fallar "esa llave ya está autorizada para otra cosa (otra línea de authorized_keys): usa una llave nueva, solo para esto"
    fi
    # La copia fija del guion forzado (crear_entorno.sh también la refresca); ~/infra se reemplaza en cada instalación.
    install -d -m 755 "${SERVIR%/*}"
    if [[ ! "$AQUI/lib/servir_copias.sh" -ef "$SERVIR" ]]; then install -m 755 "$AQUI/lib/servir_copias.sh" "$SERVIR"; fi
    nueva="restrict,command=\"/bin/bash ${SERVIR} ${ENTORNO} ${COPIAS} ${DIR}\" ssh-ed25519 ${blob} ${MARCA}"
    anterior=$(linea_actual)
    if [[ "$anterior" != *" ssh-ed25519 ${blob} ${MARCA}" ]]; then
      # llave nueva: el reloj de salud.sh empieza de cero
      rm -f "${DIR:?}/recogida_fuera.txt" "${DIR:?}/recogida_permitida.txt"
    fi
    [[ -s "$DIR/recogida_permitida.txt" ]] || date -u +%Y-%m-%dT%H:%M:%SZ > "$DIR/recogida_permitida.txt"
    reescribir "$nueva"
    if [[ -z "$anterior" ]]; then echo "Llave autorizada: solo puede leer las copias de «$ENTORNO»."
    elif [[ "$anterior" == *" ssh-ed25519 ${blob} ${MARCA}" ]]; then echo "Esa llave ya estaba autorizada para «$ENTORNO»."
    else echo "Llave cambiada: la anterior de «$ENTORNO» ya no entra."; fi
    ;;
  estado)
    linea=$(linea_actual)
    if [[ -z "$linea" ]]; then
      echo "llave autorizada: no"
    else
      read -r -a campos <<< "${linea##*\" }"
      huella=$(printf '%s %s\n' "${campos[0]}" "${campos[1]}" | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')
      echo "llave autorizada: sí (${huella:-huella ilegible})"
    fi
    marca=$(head -n1 "$DIR/recogida_fuera.txt" 2>/dev/null || true)
    ep=""
    [[ -z "$marca" ]] || ep=$(date -u -d "$marca" +%s 2>/dev/null || true)
    if [[ -n "$ep" ]]; then echo "última recogida: $marca (hace $(( ($(date +%s) - ep) / 3600 )) h)"
    else echo "última recogida: ninguna"; fi
    ;;
  quitar)
    candado
    if [[ -n "$(linea_actual)" ]]; then
      reescribir
      echo "Autorización de «$ENTORNO» retirada."
    else
      echo "No había ninguna llave autorizada para «$ENTORNO»."
    fi
    rm -f "${DIR:?}/recogida_fuera.txt" "${DIR:?}/recogida_permitida.txt"
    ;;
esac
