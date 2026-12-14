#!/usr/bin/env bash
# Publica el back office (sitio estático): igual que desplegar_app.sh (mismas validaciones, versiones,
# enlace atómico, --volver y --estado), pero en web/<entorno>/admin y con index.html, admin.js,
# config.json y ahora.json obligatorios en la raíz del paquete. Se sirve en https://<API_HOST>/admin/.
#
#   desplegar_admin.sh <entorno> <archivo.tar.gz> | --volver | --estado
set -euo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DESPLEGAR_SITIO=admin exec bash "$AQUI/desplegar_app.sh" "$@"
