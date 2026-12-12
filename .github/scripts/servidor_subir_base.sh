#!/usr/bin/env bash
# Aplica las migraciones a un entorno del servidor por un túnel SSH.
#   servidor_subir_base.sh <entorno> <solo_ver: true|false> <carpeta del repo con supabase/>
# Antes hay que correr servidor_conectar.sh. No imprime secretos ni datos de personas.
set -euo pipefail
ENTORNO="${1:?entorno}"; SOLO_VER="${2:-true}"; REPO="${3:-.}"
LL="${RUNNER_TEMP:-/tmp}/llaves_base"
bash "$(dirname "$0")/servidor_llaves.sh" "$ENTORNO" base "$LL"
URL="$(cat "$LL/base")"
PUERTO_REMOTO="$(printf '%s' "$URL" | sed -E 's#.*@127\.0\.0\.1:([0-9]+)/.*#\1#')"
[[ "$PUERTO_REMOTO" =~ ^[0-9]+$ ]] || { echo "::error::No entendí la dirección de la base"; exit 1; }
SOCK="${RUNNER_TEMP:-/tmp}/tunel_base.sock"
ssh -f -N -M -S "$SOCK" -o ExitOnForwardFailure=yes -L "15432:127.0.0.1:$PUERTO_REMOTO" servidor
cerrar() { ssh -S "$SOCK" -O exit servidor 2>/dev/null || true; rm -rf "$LL"; }
trap cerrar EXIT
DB="$(printf '%s' "$URL" | sed -E 's#@127\.0\.0\.1:[0-9]+/#@127.0.0.1:15432/#')?sslmode=disable"
echo "::add-mask::$DB"

echo "Pendiente por aplicar:"
supabase db push --workdir "$REPO" --db-url "$DB" --dry-run
if [ "$SOLO_VER" = "false" ]; then
  supabase db push --workdir "$REPO" --db-url "$DB" --yes
fi

p() { psql "$DB" -At -c "$1" 2>/dev/null | while IFS= read -r l; do echo "::notice::SERVIDOR BASE ($ENTORNO): $l"; done || true; }
p "select 'migraciones aplicadas = ' || count(*) || ' · última = ' || coalesce(max(version), '-') from supabase_migrations.schema_migrations"
p "select 'tablas en public = ' || count(*) from information_schema.tables where table_schema='public'"
p "select 'tablas de public SIN seguridad por filas = ' || count(*) from pg_tables where schemaname='public' and not rowsecurity"
p "select 'tarea ' || jobname || ' · ' || schedule || ' · activa=' || active from cron.job"
p "select 'buckets = ' || coalesce(string_agg(id || (case when public then ' (PÚBLICO)' else ' (privado)' end), ', '), 'ninguno') from storage.buckets"
p "select 'cuentas = ' || count(*) from auth.users"
