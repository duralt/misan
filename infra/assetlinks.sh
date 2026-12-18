#!/usr/bin/env bash
# Escribe (o quita) el archivo de Android App Links de un entorno:
#   https://<APP_HOST>/.well-known/assetlinks.json
# lo sirve el Caddy del frente (frente/app.plantilla) desde <raíz>/web/<entorno>/well-known/assetlinks.json.
#
#   assetlinks.sh <entorno>
#
# La huella SHA-256 sale de «firma_android.sh --estado», que abre el almacén con la contraseña de su archivo y solo
# imprime la huella del CERTIFICADO público: la llave y la contraseña no pasan por aquí ni salen por pantalla.
# Sin APP_HOST en el entorno no hay nada que servir. Si la firma todavía no existe (o no abre), el archivo se quita
# (el sitio contesta 404), se dice en UNA línea y el script sale con 0: nunca rompe una instalación ni una publicación.
# Gancho para pruebas en seco: MISAN_RAIZ=/ruta cambia /opt/misan.

set -euo pipefail
umask 022

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"

PAQUETE="com.misanrd.misan"
[[ $# -eq 1 ]] || fallar "uso: assetlinks.sh <entorno>"
carpeta_entorno "$1"
ENTORNO="$1"
APP_HOST=$(leer_env "$DIR/.env" APP_HOST || true)
CARPETA="${RAIZ_MISAN}/web/${ENTORNO}/well-known"
ARCHIVO="$CARPETA/assetlinks.json"

if [[ -z "$APP_HOST" ]]; then
  rm -f -- "$ARCHIVO"
  dec "  assetlinks: «$ENTORNO» no sirve la app (sin APP_HOST); no hay enlaces de Android que declarar"
  exit 0
fi

sal=$(bash "$AQUI/firma_android.sh" --estado 2>/dev/null) || sal=""
if [[ "$sal" =~ ^FIRMA\ lista\ sha256=([0-9a-f]{64})$ ]]; then
  hex="${BASH_REMATCH[1]^^}"
  huella=$(sed 's/../&:/g; s/:$//' <<< "$hex")
  install -d -m 755 "$CARPETA"
  tmp=$(mktemp "$CARPETA/.json.XXXXXX")
  trap 'rm -f -- "$tmp"' EXIT
  printf '[{"relation":["delegate_permission/common.handle_all_urls"],"target":{"namespace":"android_app","package_name":"%s","sha256_cert_fingerprints":["%s"]}}]\n' \
    "$PAQUETE" "$huella" > "$tmp"
  chmod 644 "$tmp"
  mv -f -- "$tmp" "$ARCHIVO"
  trap - EXIT
  dec "  assetlinks: https://${APP_HOST}/.well-known/assetlinks.json listo (huella ${huella:0:11}…)"
elif [[ "$sal" == "FIRMA no creada" ]]; then
  rm -f -- "$ARCHIVO"
  dec "  assetlinks: la firma de Android todavía no existe; /.well-known/assetlinks.json da 404 hasta que se cree (firma_android.sh --asegurar) y se corra assetlinks.sh $ENTORNO"
else
  rm -f -- "$ARCHIVO"
  dec "  AVISO assetlinks: la firma de Android no se pudo leer; /.well-known/assetlinks.json da 404 (revisa: firma_android.sh --estado)"
fi
exit 0
