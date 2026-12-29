#!/usr/bin/env bash
# Borra un entorno DE PRUEBA: baja el stack con sus volúmenes, quita la tarea de copia,
# borra la carpeta del entorno y sus copias locales.
#
#   borrar_entorno.sh <entorno> --si-borra-todo
#
# Se NIEGA si el entorno no tiene la marca ES_DE_PRUEBA (los entornos reales no se borran
# con este script). Imprime qué borró; nunca imprime secretos.
# Solo quita SUS sitios del frente (Caddy único) y lo recarga sin corte: los otros entornos no se enteran.
# MISAN_SIN_DOCKER=1 salta Docker y el crontab (pruebas en seco).

set -euo pipefail

AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/comun.sh
source "$AQUI/lib/comun.sh"
# shellcheck source=lib/frente.sh
source "$AQUI/lib/frente.sh"

ENTORNO="${1:-}"
validar_entorno "$ENTORNO"
[[ "${2:-}" == "--si-borra-todo" ]] || fallar "uso: borrar_entorno.sh <entorno> --si-borra-todo"
[[ -n "$RAIZ_MISAN" && "$RAIZ_MISAN" != "/" && -n "$RAIZ_COPIAS" && "$RAIZ_COPIAS" != "/" ]] || fallar "rutas de trabajo no válidas"

DIR="${RAIZ_MISAN}/${ENTORNO}"
COPIAS="${RAIZ_COPIAS}/${ENTORNO}"

if [[ ! -d "$DIR" && ! -d "$COPIAS" ]]; then
  echo "No existe el entorno «$ENTORNO»: no hay nada que borrar."
  exit 0
fi
if [[ ! -f "$DIR/ES_DE_PRUEBA" ]]; then
  fallar "«$ENTORNO» NO es un entorno de prueba (falta la marca ES_DE_PRUEBA en $DIR). No se borra nada."
fi

# Primero se le quitan los nombres al frente (así nadie recibe errores de un stack a medio bajar)
if [[ "${MISAN_SIN_DOCKER:-0}" == "1" ]]; then
  rm -f "$FRENTE/sitios/$ENTORNO.caddy" "$FRENTE/sitios/$ENTORNO.caddy.anterior"
elif [[ -d "$FRENTE/sitios" ]]; then
  frente_quitar_sitio "$ENTORNO"
fi

if [[ "${MISAN_SIN_DOCKER:-0}" != "1" ]]; then
  if [[ -f "$DIR/compose.yml" && -f "$DIR/.env" ]] && command -v docker >/dev/null 2>&1; then
    docker compose --project-directory "$DIR" --env-file "$DIR/.env" -f "$DIR/compose.yml" down -v --remove-orphans >/dev/null 2>&1 \
      || fallar "docker compose down falló; no se borró la carpeta"
    echo "Borrado: contenedores, red y volúmenes de Docker de «$ENTORNO»"
  fi
  # crontab -l a una variable: nada de «| grep -q» (grep -q corta la lectura y daría SIGPIPE)
  cron_actual=$(crontab -l 2>/dev/null || true)
  if command -v crontab >/dev/null 2>&1 && grep -qE "# misan-copia:${ENTORNO}\$" <<< "$cron_actual"; then
    { grep -vE "# misan-copia:${ENTORNO}\$" <<< "$cron_actual" || true; } | crontab -
    echo "Borrado: tarea diaria de copia de «$ENTORNO» (crontab)"
  fi
  cron_actual=$(crontab -l 2>/dev/null || true)
  if command -v crontab >/dev/null 2>&1 && grep -qE "# misan-visitas:${ENTORNO}\$" <<< "$cron_actual"; then
    { grep -vE "# misan-visitas:${ENTORNO}\$" <<< "$cron_actual" || true; } | crontab -
    echo "Borrado: tarea diaria de visitas de «$ENTORNO» (crontab)"
  fi
  cron_actual=$(crontab -l 2>/dev/null || true)
  if command -v crontab >/dev/null 2>&1 && grep -qE "# misan-vigilante:${ENTORNO}\$" <<< "$cron_actual"; then
    { grep -vE "# misan-vigilante:${ENTORNO}\$" <<< "$cron_actual" || true; } | crontab -
    echo "Borrado: vigilante de «$ENTORNO» (crontab)"
  fi
fi

# La llave de recogida desde casa de este entorno deja de entrar (no toca las demás líneas de authorized_keys)
if [[ -f "$DIR/recogida_permitida.txt" && -f "$DIR/compose.yml" && -f "$DIR/.env" ]]; then
  bash "$AQUI/copias_recoger.sh" quitar "$ENTORNO" || dec "  aviso: no se pudo retirar la llave de recogida de «$ENTORNO»"
fi

if [[ -d "$DIR" ]]; then
  tenia_app=no
  [[ -d "$FRENTE_WEB/$ENTORNO/app/versiones" && -n "$(ls -A "$FRENTE_WEB/$ENTORNO/app/versiones" 2>/dev/null || true)" ]] && tenia_app=sí
  tenia_llave=no
  [[ -f "$DIR/age_servidor.key" ]] && tenia_llave=sí
  rm -rf -- "${DIR:?}"
  rm -rf -- "${RAIZ_MISAN:?}/registros/${ENTORNO:?}"
  [[ -n "$FRENTE_WEB" && "$FRENTE_WEB" != "/" ]] && rm -rf -- "${FRENTE_WEB:?}/${ENTORNO:?}"
  echo "Borrado: carpeta $DIR (llave age del servidor incluida: $tenia_llave; versiones de la app incluidas: $tenia_app)"
fi
if [[ -d "$COPIAS" ]]; then
  n=$(find "$COPIAS" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*Z' | wc -l)
  rm -rf -- "${COPIAS:?}"
  echo "Borrado: $COPIAS ($n copia(s) local(es))"
fi
