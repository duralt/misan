#!/usr/bin/env bash
# Prueba local de lib/leer_puerta.py con registros de Kong INVENTADOS (sin servidor ni Docker):
#   bash infra/pruebas/probar_lector_puerta.sh
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LECTOR="$AQUI/../lib/leer_puerta.py"
mal=0
ver() { # «qué» texto-esperado texto-donde-buscar
  if grep -qF -- "$2" <<< "$3"; then echo "PRUEBA bien: $1"; else echo "PRUEBA MAL: $1 (no apareció: $2)"; mal=1; fi
}
no_ver() { # «qué» texto-prohibido texto-donde-buscar
  if grep -qE -- "$2" <<< "$3"; then echo "PRUEBA MAL: $1"; mal=1; else echo "PRUEBA bien: $1"; fi
}
linea() { # remoto hora petición estado ip
  printf '%s - - [%s] "%s" %s 25 "ip=%s" kong_request_id: "abc123"\n' "$1" "$2" "$3" "$4" "$5"
}

# ---------- registro (salud.sh): direcciones de ejemplo (RFC 5737); la de prueba de instalación es 198.51.100.x ----------
REG=$(
  # visitante A: 5 peticiones en el mismo minuto, 2 frenadas
  for i in 1 2 3; do linea 172.18.0.1 "16/Dec/2026:10:00:0$i +0000" "GET /rest/v1/san HTTP/1.1" 200 203.0.113.5; done
  for i in 4 5; do linea 172.18.0.1 "16/Dec/2026:10:00:0$i +0000" "GET /rest/v1/san HTTP/1.1" 429 203.0.113.5; done
  # visitante A otro minuto: 1 petición
  linea 172.18.0.1 "16/Dec/2026:10:01:00 +0000" "GET /rest/v1/san HTTP/1.1" 200 203.0.113.5
  # visitante B: 2 en un minuto
  for i in 1 2; do linea 172.18.0.1 "16/Dec/2026:10:00:1$i +0000" "POST /auth/v1/otp HTTP/1.1" 200 203.0.113.6; done
  # la prueba de instalación: 50 con 429 y 198.51.100.77 (NO se cuentan)
  for i in $(seq 1 50); do linea 172.18.0.1 "16/Dec/2026:10:00:30 +0000" "GET /api/mcp HTTP/1.1" 429 198.51.100.77; done
  # internas sin cabecera: una frenada (cuenta en 429, no en el pico) y otras tantas que pasan
  linea 172.18.0.1 "16/Dec/2026:10:00:40 +0000" "GET /rest/v1/ HTTP/1.1" 429 -
  for i in $(seq 1 20); do linea 172.18.0.1 "16/Dec/2026:10:00:41 +0000" "GET /rest/v1/ HTTP/1.1" 200 -; done
  # ruido
  echo 'basura sin formato'
  echo '2026/12/16 10:00:00 [notice] 1#0: start worker processes'
  echo '172.18.0.1 - - [16/Dec/2026:10:00:00 +0000] "GET / HTTP/1.1" 200 5 "-" "curl" kong_request_id: "x"'
)
SAL=$(printf '%s\n' "$REG" | python3 -I "$LECTOR" registro 1200)
echo "$SAL"
ver "cuenta 3 frenadas (2 del visitante A + 1 interna; sin las 50 de la prueba)" "ok|puerta: 3 peticiones frenadas por ritmo (429) en 24 h" "$SAL"
ver "pico del visitante A: 5 de 1200" "ok|puerta: pico de un mismo visitante en un minuto (24 h): 5 de 1200" "$SAL"
no_ver "no aparece ninguna dirección en la salida" '[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}' "$SAL"

SAL2=$(printf '%s\n' "$REG" | python3 -I "$LECTOR" registro 6)
ver "con límite 6: el pico 5 llega al 80% -> AVISO" "aviso|puerta: pico de un mismo visitante en un minuto (24 h): 5 de 6" "$SAL2"
SAL3=$(printf 'nada\n' | python3 -I "$LECTOR" registro 1200)
ver "registro sin líneas reconocibles" "ok|puerta: sin peticiones reconocibles en el registro de Kong (24 h)" "$SAL3"

# ---------- clave (comprobar_puerta.sh) ----------
M=abc123def456
bueno() { # a, b y c bien: a = una dirección pública, b = loopback, c = reemplazada por la real
  linea 172.18.0.1 "16/Dec/2026:10:00:00 +0000" "GET /auth/v1/health?marca=${M}a HTTP/1.1" 200 192.0.2.10
  linea 172.18.0.1 "16/Dec/2026:10:00:00 +0000" "GET /auth/v1/health?marca=${M}b HTTP/1.1" 200 127.0.0.1
  linea 172.18.0.1 "16/Dec/2026:10:00:00 +0000" "GET /auth/v1/health?marca=${M}c HTTP/1.1" 200 192.0.2.10
}
SAL=$(bueno | python3 -I "$LECTOR" clave "$M"); echo "$SAL"
ver "clave bien: la cabecera es la del visitante" "ok|puerta: la cabecera X-Misan-Ip llega a Kong con la dirección del visitante" "$SAL"
ver "clave bien: Caddy reemplaza la falsa" "ok|puerta: Caddy reemplaza la X-Misan-Ip" "$SAL"
ver "clave bien: dos orígenes, dos direcciones" "ok|puerta: dos orígenes distintos llegaron a Kong con direcciones distintas" "$SAL"
no_ver "clave: sin direcciones en la salida" '[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}' "$SAL"

SAL=$(bueno | sed 's/"ip=192.0.2.10"/"ip=-"/' | python3 -I "$LECTOR" clave "$M")
ver "cabecera vacía -> FALLA" "falla|puerta: la cabecera X-Misan-Ip NO llegó a Kong con una dirección" "$SAL"

SAL=$(bueno | sed 's/^172.18.0.1 \(.*\)ip=192.0.2.10"/172.18.0.1 \1ip=172.18.0.1"/' | python3 -I "$LECTOR" clave "$M")
ver "cabecera = dirección de Caddy/Docker -> FALLA" "falla|puerta: la cabecera X-Misan-Ip lleva la dirección de Caddy/Docker" "$SAL"

SAL=$(bueno | sed '3s/ip=192.0.2.10/ip=203.0.113.99/' | python3 -I "$LECTOR" clave "$M")
ver "Caddy no reemplazó la falsa -> FALLA" "falla|puerta: Caddy NO reemplazó la X-Misan-Ip" "$SAL"

SAL=$(bueno | sed 's/ip=127.0.0.1/ip=192.0.2.10/' | python3 -I "$LECTOR" clave "$M")
ver "dos orígenes con la misma dirección -> AVISO" "aviso|puerta: las dos comprobaciones desde orígenes distintos llegaron con la misma dirección" "$SAL"

SAL=$(bueno | head -2 | python3 -I "$LECTOR" clave "$M")
ver "faltan peticiones -> AVISO" "aviso|puerta: en el registro de Kong faltan 1 de las 3" "$SAL"
SAL=$(echo nada | python3 -I "$LECTOR" clave "$M")
ver "sin peticiones en el registro -> AVISO" "aviso|puerta: las peticiones de comprobación no aparecieron" "$SAL"

exit "$mal"
