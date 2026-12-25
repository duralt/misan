#!/usr/bin/env bash
# Prueba local de vigilante.sh con un entorno INVENTADO, un SMTP de mentira y «docker», «curl» y «df» falsos.
# Sin Docker ni red.   bash infra/pruebas/probar_vigilante.sh
set -uo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
V="$AQUI/../vigilante.sh"
TMP=$(mktemp -d) || exit 1
PID=""
trap '[[ -z "$PID" ]] || kill "$PID" 2>/dev/null; rm -rf -- "${TMP:?}"' EXIT
mal=0
chequear() { if [[ "$2" == "$3" ]]; then echo "PRUEBA bien: $1 ($3)"; else echo "PRUEBA MAL: $1 (esperado $2, salió $3)"; mal=1; fi; }

export MISAN_RAIZ="$TMP/raiz" MISAN_COPIAS="$TMP/copias"
DIR="$MISAN_RAIZ/piloto"
CORREOS="$TMP/correos"
DESTINO="alerta-inventada@ejemplo.test"
PUERTO=19525
mkdir -p "$DIR" "$CORREOS" "$TMP/correos2" "$TMP/bin" "$MISAN_RAIZ/web/piloto/app/actual" "$MISAN_COPIAS/piloto/$(date -u +%Y%m%d-%H%M%SZ)"
touch "$DIR/compose.yml" "$MISAN_RAIZ/web/piloto/app/actual/index.html"
echo age1inventada > "$DIR/age_publica.txt"
printf "COMPOSE_PROJECT_NAME='misan-piloto'\nAPI_HOST='api.ejemplo.test'\nAPP_HOST='app.ejemplo.test'\nANON_KEY='llave-inventada'\nSMTP_HOST='127.0.0.1'\nSMTP_PORT='%s'\nSMTP_USER=''\nSMTP_PASS='clave-inventada'\nSMTP_SENDER='avisos@ejemplo.test'\nSMTP_SENDER_NAME='MiSan'\n" "$PUERTO" > "$DIR/.env"
printf 'MemAvailable:    4000000 kB\n' > "$TMP/meminfo"
export VIGILANTE_MEMINFO="$TMP/meminfo"

# Falsos: el archivo $TMP/falla_<algo> rompe esa comprobación
cat > "$TMP/bin/curl" <<FIN
#!/bin/sh
for a in "\$@"; do
  case "\$a" in
    https://api.*) [ -f "$TMP/falla_api" ] && { printf 502; exit 0; } ;;
    https://app.*) [ -f "$TMP/falla_app" ] && { printf 000; exit 7; } ;;
  esac
done
printf 200
FIN
cat > "$TMP/bin/docker" <<FIN
#!/bin/sh
if [ "\$1" = exec ]; then [ -f "$TMP/falla_base" ] && exit 1; echo 1; exit 0; fi
for s in db auth rest storage kong plantillas; do
  estado="Up 2 hours (healthy)"
  [ -f "$TMP/falla_\$s" ] && estado="Up 2 hours (unhealthy)"
  echo "\$s|running|id-\$s|\$estado"
done
FIN
cat > "$TMP/bin/df" <<FIN
#!/bin/sh
echo Use%
if [ -f "$TMP/falla_disco" ]; then echo ' 93%'; else echo ' 40%'; fi
FIN
chmod +x "$TMP/bin/curl" "$TMP/bin/docker" "$TMP/bin/df"
export PATH="$TMP/bin:$PATH"

smtp() { # carpeta
  python3 -I "$AQUI/smtp_de_mentira.py" "$PUERTO" "$1" &
  PID=$!
  for _ in $(seq 1 50); do (exec 3<>"/dev/tcp/127.0.0.1/$PUERTO") 2>/dev/null && break; sleep 0.1; done
}
smtp "$CORREOS"

T=$(date +%s)
SALIDAS="$TMP/salidas.txt"
pasada() { # minutos desde el comienzo
  VIGILANTE_AHORA=$((T + $1 * 60)) bash "$V" correr piloto >> "$SALIDAS" 2>&1 || { echo "PRUEBA MAL: correr salió con error"; mal=1; }
}
enviados() { find "$CORREOS" -name '*.eml' | wc -l | tr -d ' '; }
asunto() { # N
  python3 -I -c 'import email,sys; from email import policy; print(email.message_from_binary_file(open(sys.argv[1],"rb"),policy=policy.default)["Subject"])' "$CORREOS/$(printf '%03d' "$1").eml"
}
valor() { sed -n "s/^$1=//p" "$DIR/vigilante_estado"; }

# 1) Sin destinatario: no falla ni manda nada
pasada 0
chequear "todo bien sin destinatario" bien "$(valor RESULTADO)"
touch "$TMP/falla_api"
pasada 5; pasada 10; pasada 15
chequear "mal sin destinatario: escribe el estado y no falla" "mal|0|0" "$(valor RESULTADO)|$(valor AVISADO)|$(enviados)"
rm -- "${TMP:?}/falla_api"; pasada 20
chequear "recuperado sin destinatario: nada que mandar" "bien|0" "$(valor RESULTADO)|$(enviados)"
sal=$(bash "$V" estado piloto); echo "$sal" >> "$SALIDAS"
chequear "estado dice que no hay destinatario" "destinatario: no" "$(head -n 1 <<< "$sal")"
bash "$V" probar piloto >> "$SALIDAS" 2>&1; chequear "probar sin destinatario falla claro" 1 "$?"

# 2) poner-correo
echo 'no es un correo' | bash "$V" poner-correo piloto >> "$SALIDAS" 2>&1
chequear "poner-correo rechaza lo que no es una dirección" "1|no" "$?|$([[ -e "$DIR/alerta_correo.txt" ]] && echo si || echo no)"
printf '%s\r\n' "$DESTINO" | bash "$V" poner-correo piloto >> "$SALIDAS" 2>&1
chequear "poner-correo guarda con permisos 600" "0|600|$DESTINO" "$?|$(stat -c %a "$DIR/alerta_correo.txt")|$(cat "$DIR/alerta_correo.txt")"
bash "$V" probar piloto >> "$SALIDAS" 2>&1
chequear "probar manda un correo" "0|1|MiSan (piloto): correo de prueba" "$?|$(enviados)|$(asunto 1)"

# 3) bien -> mal -> mal (avisa una vez) -> bien (avisa la recuperación)
pasada 30
touch "$TMP/falla_api" "$TMP/falla_rest"
pasada 35
chequear "un solo fallo no avisa" 1 "$(enviados)"
pasada 40
chequear "el segundo fallo seguido avisa y dice qué" "2|MiSan (piloto): algo falla: la API, el contenedor rest" "$(enviados)|$(asunto 2)"
pasada 45; pasada 50; pasada 300
chequear "mientras siga mal no repite antes de 6 h" 2 "$(enviados)"
sal=$(VIGILANTE_AHORA=$((T + 300 * 60)) bash "$V" estado piloto); echo "$sal" >> "$SALIDAS"
chequear "estado: mal y desde cuándo" "último resultado: mal (falla: la API, el contenedor rest)|desde: $(date -u -d "@$((T + 35 * 60))" '+%Y-%m-%d %H:%M UTC')" \
  "$(grep '^último resultado' <<< "$sal")|$(grep '^desde' <<< "$sal")"
pasada 401
chequear "a las 6 h recuerda" "3|MiSan (piloto): sigue fallando: la API, el contenedor rest" "$(enviados)|$(asunto 3)"
rm -- "${TMP:?}/falla_api" "${TMP:?}/falla_rest"
pasada 405; pasada 410
chequear "al recuperarse manda un solo «ya volvió»" "4|MiSan (piloto): ya volvió" "$(enviados)|$(asunto 4)"

# 4) Un parpadeo (mal, bien) no avisa
touch "$TMP/falla_app"; pasada 415; rm -- "${TMP:?}/falla_app"; pasada 420
chequear "un parpadeo no avisa" 4 "$(enviados)"

# 5) Cada comprobación
for par in 'app|la app' 'base|la base de datos' 'db|el contenedor db' 'disco|el disco (93 %)'; do
  touch "$TMP/falla_${par%%|*}"; pasada 425
  chequear "detecta: ${par#*|}" "${par#*|}" "$(valor DETALLE)"
  rm -- "${TMP:?}/falla_${par%%|*}"; pasada 426
done
printf 'MemAvailable:    100000 kB\n' > "$TMP/meminfo"; pasada 430
chequear "detecta: memoria" "la memoria (quedan 97 MB)" "$(valor DETALLE)"
printf 'MemAvailable:    4000000 kB\n' > "$TMP/meminfo"
pasada $((31 * 60))
chequear "detecta: copia de más de 30 h" "la copia nocturna (más de 30 h)" "$(valor DETALLE)"
pasada 431

# 6) Si el correo no sale, se reintenta en la pasada siguiente
kill "$PID"; wait "$PID" 2>/dev/null; PID=""
touch "$TMP/falla_api"; pasada 440; pasada 445
chequear "sin servidor de correo no se marca como avisado" "0|2" "$(valor AVISADO)|$(valor SEGUIDOS)"
smtp "$TMP/correos2"
CORREOS2="$TMP/correos2"
pasada 450
chequear "con el correo de vuelta, avisa" "1|1" "$(valor AVISADO)|$(find "$CORREOS2" -name '*.eml' | wc -l | tr -d ' ')"

# 7) Nada sensible en ninguna salida ni en el estado
cat "$DIR/vigilante_estado" >> "$SALIDAS"
chequear "la dirección, las llaves y las claves no aparecen en ninguna salida" 0 "$(grep -cE "$DESTINO|llave-inventada|clave-inventada|127\.0\.0\.1" "$SALIDAS")"
chequear "tampoco en los correos (salvo la cabecera To)" 0 "$(cat "$CORREOS"/*.eml "$CORREOS2"/*.eml | sed '/^To:/d' | grep -cE "$DESTINO|llave-inventada|clave-inventada|127\.0\.0\.1")"

exit "$mal"
