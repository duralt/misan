#!/usr/bin/env bash
# Publica la portada (sitio estático de la raíz del dominio): igual que desplegar_app.sh
# (mismas validaciones, versiones, enlace atómico, --volver y --estado), pero en web/<entorno>/portada
# y con solo index.html y ahora.json obligatorios en la raíz del paquete.
#
#   desplegar_portada.sh <entorno> <archivo.tar.gz> | --volver | --estado
set -euo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DESPLEGAR_SITIO=portada exec bash "$AQUI/desplegar_app.sh" "$@"
