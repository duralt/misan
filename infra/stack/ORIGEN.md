# Origen de los archivos del stack

Repositorio: https://github.com/supabase/supabase (carpeta `docker/`)
Commit leído: `6cf74b7e208c3682e80d6fc0046357675a48177d` (11 dic 2026)

## Imágenes (las mismas etiquetas del `docker-compose.yml` oficial en ese commit)

| Servicio | Imagen |
|---|---|
| db | `supabase/postgres:17.6.1.136` |
| auth | `supabase/gotrue:v2.199.0` |
| rest | `postgrest/postgrest:v14.18` |
| storage | `supabase/storage-api:v1.98.7` |
| meta | `supabase/postgres-meta:v0.100.1` |
| studio | `supabase/studio:2026.11.30-sha-2135b29` |
| kong | `kong/kong:3.9.5` (del override `docker-compose.kong.yml`) |
| caddy | `caddy:2.11.9` (el oficial trae `caddy:2` flotante; aquí fijado a la última 2.x.y publicada según GitHub, 5 nov 2026; la etiqueta de Docker Hub no se pudo verificar aquí) |

## Archivos copiados TAL CUAL (suma sha256 del original en ese commit)

| Aquí | Original | sha256 |
|---|---|---|
| `db/realtime.sql` | `volumes/db/realtime.sql` | `7e9e442e7fc4dae05544c07b67bede37a00d84644304dfce4d937134cb4c8f88` |
| `db/webhooks.sql` | `volumes/db/webhooks.sql` | `46e79bea8f674e0d1fe875c44a12098e456f78e71bc84b4396898e66e5077a13` |
| `db/roles.sql` | `volumes/db/roles.sql` | `3ad717b225daa38aa982da26750f35641eb404e1eb5e69a763c22236ab96c1b2` |
| `db/jwt.sql` | `volumes/db/jwt.sql` | `c1d3f5c01e44646c2e533c5a1c111821cc49cb5a4c2534e08cddad61d8fb0339` |
| `kong/kong-entrypoint.sh` | `volumes/api/kong-entrypoint.sh` | `aacdadade6adde6284163ea79e0d88decce0276796ae4749a15f018d56eda933` |

Para comprobarlo contra una copia del oficial en ese commit:
`sha256sum docker/volumes/db/roles.sql` (etc.) y comparar con la tabla.

## Archivos ADAPTADOS (no son copia)

- `kong/kong.yml`: recorte de `volumes/api/kong.yml` (sha256 del original `3f3b119d…7a52d1`). Se quitan realtime, functions, graphql, meta, OAuth/SSO/callbacks y analytics; se quita el complemento `cors` (lo pone Caddy). Los bloques que se quedan son los del oficial.
- `compose.yml`: reescrito a partir de `docker-compose.yml` (sha256 del original `b788d1f6…e2e2`) con solo los servicios que usa MiSan, `kong` en lugar del `api-gw` de Envoy, volúmenes con nombre y límites de memoria.
- `frente/` (Caddy único de la máquina): propio (el oficial, sha256 `191d9ee4…b79`, reenvía todo y protege el panel con contraseña; aquí solo sale la API, el CORS lo pone Caddy y cada entorno aporta su sitio).

## Archivos del oficial que NO se usan

`_supabase.sql`, `logs.sql`, `pooler.sql` (analytics y supavisor), `vector.yml`, `pooler.exs`, `volumes/functions/*`, `volumes/api/envoy/*`, `docker-compose.s3.yml` y los demás overrides.
