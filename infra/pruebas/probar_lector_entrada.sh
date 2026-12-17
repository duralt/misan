#!/usr/bin/env bash
# Prueba local de lib/leer_entrada.py con un registro INVENTADO (sin servidor ni Docker):
#   bash infra/pruebas/probar_lector_entrada.sh
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LECTOR="$AQUI/../lib/leer_entrada.py"

REGISTRO=$(cat <<'FIN'
{"level":"info","path":"/otp","status":200,"msg":"request completed"}
{"level":"info","path":"/otp","status":200,"msg":"request completed"}
{"level":"info","path":"/otp","status":429,"msg":"request completed"}
{"level":"info","path":"/otp?x=1","status":500,"msg":"request completed"}
{"level":"info","path":"/auth/v1/verify","status":200}
{"level":"info","path":"/verify","status":403}
{"level":"info","path":"/verify","status":503}
{"level":"info","path":"/token","status":502}
{"level":"info","path":"/token","status":200}
{"level":"info","path":"/factors/abc/challenge","status":400}
{"level":"info","path":"/settings","status":200}
esto no es json
{"level":"info","path":"/otp","status":
{"level":"error","msg":"fallo enviando a usuario.inventado@ejemplo.test desde 203.0.113.77 tras 3 intentos","error":"smtp 535 para usuario.inventado@ejemplo.test desde 203.0.113.77"}
{"level":"error","msg":"fallo enviando a otra.persona@ejemplo.test desde 198.51.100.9 tras 4 intentos","error":"smtp 535 para otra.persona@ejemplo.test desde 198.51.100.9"}
{"level":"fatal","msg":"token aB3dE5gH7jK9mN1pQ3sT5vX7zA9cE1gI3kM5 rechazado"}
{"level":"info","msg":"sin error"}
[1,2,3]
FIN
)

SALIDA=$(printf '%s\n' "$REGISTRO" | python3 -I "$LECTOR")
VACIO=$(printf 'basura\n\n{roto\n' | python3 -I "$LECTOR")
echo "$SALIDA"; echo "$VACIO"

mal=0
chequear() { # «qué» texto-esperado-en-SALIDA
  if grep -qF -- "$2" <<< "$SALIDA"; then echo "PRUEBA bien: $1"; else echo "PRUEBA MAL: $1"; mal=1; fi
}
chequear "pedir código 2xx=2 429=1 4xx=0 5xx=1" "pedir código 2xx=2 429=1 4xx=0 5xx=1"
chequear "verificar 2xx=1 429=0 4xx=1 5xx=1" "verificar código 2xx=1 429=0 4xx=1 5xx=1"
chequear "sesión 5xx=1" "sesión 5xx=1"
chequear "aviso de 2 respuestas 5xx" "aviso|entrada: 2 respuestas 5xx al pedir o verificar el código en 24 h"
chequear "error repetido contado dos veces y saneado" "error ×2: smtp ### para <correo> desde <ip>"
chequear "error fatal con token tapado" "error ×1: token <…> rechazado"
if grep -qE 'ejemplo\.test|203\.0\.113|198\.51\.100|aB3dE5' <<< "$SALIDA"; then echo "PRUEBA MAL: aparece un dato personal"; mal=1; else echo "PRUEBA bien: no aparece correo, IP ni token"; fi
if grep -qF "sin líneas reconocibles en el registro (3 líneas leídas)" <<< "$VACIO"; then echo "PRUEBA bien: registro sin nada reconocible"; else echo "PRUEBA MAL: registro vacío"; mal=1; fi
exit "$mal"
