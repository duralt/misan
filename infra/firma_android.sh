#!/usr/bin/env bash
# La FIRMA de la app de Android: una sola para todos los entornos (el identificador de la app es el mismo).
# Vive SOLO en el servidor, en una carpeta que solo lee el usuario del servicio, fuera de todo lo que sirve Caddy.
# Si se pierde, quienes ya tienen la app tendrán que desinstalarla una vez para poder instalar una nueva firmada con otra.
#
#   firma_android.sh --asegurar   si no hay firma, la crea; si ya hay, no la toca (idempotente).
#                                 Sale: «FIRMA lista sha256=<huella> creada=<si|no>»
#   firma_android.sh --rutas      imprime «ALMACEN=<ruta del .p12>» y «CLAVE=<ruta del archivo de contraseña>»
#                                 (para copiarlos con scp; falla si todavía no existe)
#   firma_android.sh --estado     «FIRMA lista sha256=<huella>» o «FIRMA no creada» (código 0 en los dos casos)
#
# Qué crea (en <raíz>/firma/android/, carpeta 700, archivos 600):
#   misan.p12     almacén PKCS12 hecho con openssl (OpenSSL 3, AES-256 + PBKDF2; lo abre el JDK 17), llave RSA 2048,
#                 certificado autofirmado de 10950 días (~30 años), CN=MiSan, alias «misan»
#   misan.clave   la contraseña (aleatoria, 48 caracteres hexadecimales), sin salto de línea al final
# La huella SHA-256 del certificado es pública. La llave y la contraseña NUNCA salen por pantalla ni por la lista
# de procesos (openssl lee la contraseña de un archivo con «-passin/-passout file:»).
#
# NUNCA regenera ni borra una firma que ya existe: si falta el almacén o la contraseña (o no abren), sale con error y no toca nada.
# Gancho para pruebas en seco: MISAN_RAIZ=/ruta cambia /opt/misan.

set -euo pipefail
umask 077

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

command -v openssl >/dev/null 2>&1 || fallar "falta «openssl»"

MODO="${1:-}"
[[ $# -eq 1 && ( "$MODO" == "--asegurar" || "$MODO" == "--rutas" || "$MODO" == "--estado" ) ]] \
  || fallar "uso: firma_android.sh --asegurar | --rutas | --estado"

FIRMA="${RAIZ_MISAN}/firma"
FINAL="$FIRMA/android"
ALMACEN="$FINAL/misan.p12"
CLAVE="$FINAL/misan.clave"
ALIAS=misan

# Huella SHA-256 del certificado (hex en minúsculas, sin dos puntos). Abre el almacén con la contraseña del archivo;
# si no abre, sale con error sin imprimir nada secreto.
huella() { # <almacén> <archivo de contraseña>
  local cert h
  cert=$(openssl pkcs12 -in "$1" -nokeys -clcerts -passin "file:$2" 2>/dev/null) || return 1
  h=$(printf '%s\n' "$cert" | openssl x509 -noout -fingerprint -sha256 2>/dev/null) || return 1
  h="${h#*=}"; h="${h//:/}"; h="${h,,}"
  [[ "$h" =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s' "$h"
}

# Estado de lo que haya en disco, en la variable HAY: «no» (nada), «si» (los dos archivos) o error (a medias).
# (No se llama dentro de $(...): ahí «fallar» solo saldría de la subcapa.)
estado_disco() {
  if [[ -e "$ALMACEN" && -e "$CLAVE" ]]; then HAY=si
  elif [[ -e "$ALMACEN" ]]; then fallar "hay almacén de firma pero falta el archivo de la contraseña; NO se toca nada (restaura $CLAVE de donde esté guardada)"
  elif [[ -e "$CLAVE" ]]; then fallar "hay contraseña de firma pero falta el almacén; NO se toca nada (restaura $ALMACEN de donde esté guardado)"
  else HAY=no; fi
}

# Pone la huella en HUELLA o sale con error claro.
abrir_o_fallar() {
  HUELLA=$(huella "$ALMACEN" "$CLAVE") || fallar "el almacén de firma existe pero NO se abre con su contraseña (¿archivo dañado o contraseña de otra firma?); NO se toca nada"
}

case "$MODO" in
  --estado)
    estado_disco
    if [[ "$HAY" == "si" ]]; then
      abrir_o_fallar
      echo "FIRMA lista sha256=$HUELLA"
    else
      echo "FIRMA no creada"
    fi
    exit 0 ;;
  --rutas)
    estado_disco
    [[ "$HAY" == "si" ]] || fallar "la firma de Android todavía no existe (corre: firma_android.sh --asegurar)"
    printf 'ALMACEN=%s\nCLAVE=%s\n' "$ALMACEN" "$CLAVE"
    exit 0 ;;
esac

# --asegurar
install -d -m 700 "$FIRMA"
chmod 700 "$FIRMA"
exec 9> "$FIRMA/.candado"
flock -w 60 9 || fallar "otra corrida de firma_android.sh tiene el candado"

estado_disco
if [[ "$HAY" == "si" ]]; then
  chmod 700 "$FINAL"; chmod 600 "$ALMACEN" "$CLAVE"
  abrir_o_fallar
  echo "FIRMA lista sha256=$HUELLA creada=no"
  exit 0
fi

# Crear: todo se arma en una carpeta nueva 700 dentro de la de la firma y entra de un solo golpe (rename).
NUEVA=$(mktemp -d "$FIRMA/.nueva.XXXXXX")
limpiar() { rm -rf -- "$NUEVA"; }
trap limpiar EXIT
chmod 700 "$NUEVA"

printf '%s' "$(openssl rand -hex 24)" > "$NUEVA/misan.clave"
[[ "$(wc -c < "$NUEVA/misan.clave")" -eq 48 ]] || fallar "no se pudo generar la contraseña"
openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 10950 -subj "/CN=MiSan" \
  -keyout "$NUEVA/llave.pem" -out "$NUEVA/cert.pem" >/dev/null 2>&1 || fallar "openssl no pudo crear la llave y el certificado"
openssl pkcs12 -export -inkey "$NUEVA/llave.pem" -in "$NUEVA/cert.pem" -name "$ALIAS" \
  -out "$NUEVA/misan.p12" -passout "file:$NUEVA/misan.clave" >/dev/null 2>&1 || fallar "openssl no pudo armar el almacén PKCS12"
rm -f -- "$NUEVA/llave.pem" "$NUEVA/cert.pem"
chmod 600 "$NUEVA/misan.p12" "$NUEVA/misan.clave"
HUELLA=$(huella "$NUEVA/misan.p12" "$NUEVA/misan.clave") || fallar "el almacén recién creado no se abre; no se guarda nada"

# Entra de golpe. Si por un descuido apareció algo mientras tanto, NO se pisa.
[[ ! -e "$FINAL" ]] || fallar "apareció $FINAL mientras se creaba la firma; NO se pisa nada"
mv -T "$NUEVA" "$FINAL"
trap - EXIT
echo "FIRMA lista sha256=$HUELLA creada=si"
