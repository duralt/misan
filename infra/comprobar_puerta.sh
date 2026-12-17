#!/usr/bin/env bash
# Comprueba la «puerta» de un entorno EN MARCHA (Caddy + Kong). Lo corre crear_entorno.sh al final; también se
# puede correr a mano. Sale con 0 si todo está bien (o solo hay avisos) y con 1 si algo FALLA.
#
#   comprobar_puerta.sh <entorno>
#
# A) La clave del límite es la dirección REAL del visitante (si no, todos compartirían un solo cupo y nos
#    tumbaríamos nosotros mismos): hace 3 peticiones a través de Caddy (por el nombre público de la API) con una
#    marca única y lee el registro de Kong (formato «misan», ver stack/compose.yml):
#      a) por el nombre público; b) forzando que Caddy lo vea llegar desde 127.0.0.1 (otro origen); c) mandando
#      una X-Misan-Ip FALSA desde el cliente. Exige: la cabecera llegó con una dirección, no es la de Caddy/Docker,
#      Caddy reemplazó la falsa, y los dos orígenes llegaron con direcciones distintas.
# B) El límite funciona: lib/probar_limite.py manda límite+15 peticiones directas a Kong (127.0.0.1) con
#    X-Misan-Ip 198.51.100.77 a /api/mcp (la contesta Kong solo, sin tocar la base), exige 429 al pasar el límite
#    y que 198.51.100.78 siga pasando. Esas peticiones quedan en el registro de Kong con direcciones de
#    documentación y salud.sh no las cuenta.
#
# No imprime direcciones de visitantes ni secretos. Variables:
#   PUERTA_SIN_PUBLICO=1 (o SALUD_SIN_PUBLICO=1)  salta la parte A (por ejemplo antes de tener certificado)

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

ENTORNO="${1:-}"
carpeta_entorno "$ENTORNO"
ENVF="$DIR/.env"

FALLAS=0
AVISOS=0
ok() { printf 'OK     %s\n' "$*"; }
aviso() { printf 'AVISO  %s\n' "$*"; AVISOS=$((AVISOS + 1)); }
falla() { printf 'FALLA  %s\n' "$*"; FALLAS=$((FALLAS + 1)); }
# repartir: lee líneas «tipo|texto» de la entrada estándar
repartir() {
  local tipo texto
  while IFS='|' read -r tipo texto; do
    case "$tipo" in
      ok) ok "$texto" ;;
      aviso) aviso "$texto" ;;
      falla) falla "$texto" ;;
    esac
  done
}

PUERTO=$(leer_env "$ENVF" PUERTO_KONG)
HOST=$(leer_env "$ENVF" API_HOST)
ANON=$(leer_env "$ENVF" ANON_KEY)
LIMITE=$(leer_env "$ENVF" LIMITE_IP_MINUTO || true)
LIMITE="${LIMITE:-1200}"
[[ "$LIMITE" =~ ^[0-9]+$ ]] || { falla "puerta: LIMITE_IP_MINUTO del .env no es un número"; LIMITE=1200; }

echo "== Puerta de «$ENTORNO»: clave del visitante y límite por minuto ($LIMITE) =="

# --- A) la clave es el visitante ---
if [[ "${PUERTA_SIN_PUBLICO:-0}" == "1" || "${SALUD_SIN_PUBLICO:-0}" == "1" ]]; then
  aviso "puerta: la comprobación por HTTPS público se saltó (PUERTA_SIN_PUBLICO/SALUD_SIN_PUBLICO): no se probó que la clave sea el visitante"
else
  marca=$(openssl rand -hex 6)
  pedir() { # sufijo [opciones de curl] -> código HTTP
    local suf="$1" r
    shift
    r=$(curl_con_llave apikey "$ANON" -sS -o /dev/null -w '%{http_code}' --max-time 15 "$@" \
      "https://${HOST}/auth/v1/health?marca=${marca}${suf}" 2>/dev/null || true)
    printf '%s' "${r:-000}"
  }
  ca=000
  for _ in 1 2 3 4 5 6; do   # la primera vez Caddy pide el certificado al recibir la primera visita
    ca=$(pedir a)
    [[ "$ca" != "000" ]] && break
    sleep 5
  done
  if [[ "$ca" != "200" ]]; then
    aviso "puerta: https://${HOST}/auth/v1/health respondió ${ca} (se esperaba 200): no se pudo comprobar que la clave sea el visitante (¿certificado aún sin emitir? corre este script otra vez)"
  else
    cb=$(pedir b --resolve "${HOST}:443:127.0.0.1")
    cc=$(pedir c -H 'X-Misan-Ip: 203.0.113.99')
    if [[ "$cb" != "200" || "$cc" != "200" ]]; then
      aviso "puerta: las peticiones de comprobación b/c respondieron ${cb}/${cc} (se esperaba 200)"
    fi
    registro=""
    for _ in 1 2 3 4 5 6 7 8; do
      registro=$(compose logs --no-color --no-log-prefix --since 5m kong 2>/dev/null | grep -F "marca=${marca}" || true)
      [[ "$(grep -c . <<< "$registro" || true)" -ge 3 ]] && break
      sleep 1
    done
    printf '%s\n' "$registro" | python3 -I "$AQUI/lib/leer_puerta.py" clave "$marca" | repartir
  fi
fi

# --- B) el límite funciona ---
python3 -I "$AQUI/lib/probar_limite.py" "$PUERTO" "$LIMITE" | repartir

echo
if (( FALLAS > 0 )); then
  echo "PUERTA: $FALLAS comprobación(es) FALLARON (la API sigue en marcha, pero su protección contra envíos en masa NO está comprobada)"
  exit 1
fi
if (( AVISOS > 0 )); then echo "PUERTA: bien, con $AVISOS aviso(s)"; else echo "PUERTA: todo bien"; fi
