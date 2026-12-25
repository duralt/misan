#!/usr/bin/env bash
# Funciones del «frente»: el UNICO Caddy de cara a internet de la máquina (80/443), que vive en
# <raíz>/frente/ fuera de los entornos. Se carga con «source» después de comun.sh.
# Cada entorno aporta frente/sitios/<entorno>.caddy; aplicar un cambio es validar + recargar
# (sin corte). Nada de aquí imprime secretos (los sitios no llevan ninguno).

FRENTE="${RAIZ_MISAN}/frente"
# shellcheck disable=SC2034  # la usan crear_entorno.sh y borrar_entorno.sh
FRENTE_WEB="${RAIZ_MISAN}/web"

frente_compose() { docker compose --project-directory "$FRENTE" -f "$FRENTE/compose.yml" "$@"; }

frente_corriendo() { [[ -n "$(frente_compose ps -q caddy 2>/dev/null || true)" ]]; }

# Valida TODA la configuración del frente (todos los entornos) con un Caddy de usar y tirar.
frente_validar() {
  frente_compose run --rm --no-deps -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1
}

# Escribe el contenido del sitio de un entorno a la salida estándar.
# Lee del .env del entorno: API_HOST PUERTO_KONG PUERTO_AVISOS CORS_ORIGINS_RE APP_HOST APP_ALIAS PORTADA_HOST PORTADA_ALIAS
frente_generar_sitio() { # <entorno> <archivo .env>
  local ent="$1" envf="$2" t anon api_host puerto puerto_avisos re app_host app_alias portada portada_alias sin
  api_host=$(leer_env "$envf" API_HOST); puerto=$(leer_env "$envf" PUERTO_KONG); puerto_avisos=$(leer_env "$envf" PUERTO_AVISOS || true); re=$(leer_env "$envf" CORS_ORIGINS_RE)
  app_host=$(leer_env "$envf" APP_HOST || true); app_alias=$(leer_env "$envf" APP_ALIAS || true)
  portada=$(leer_env "$envf" PORTADA_HOST || true); portada_alias=$(leer_env "$envf" PORTADA_ALIAS || true)

  # Sin la marca ES_DE_PRUEBA (entorno real) la API solo deja pasar las rutas de entrada que usa la app.
  local estricta=""
  [[ -f "$(dirname "$envf")/ES_DE_PRUEBA" ]] || estricta=$(cat "$FRENTE/auth_estricta.plantilla")
  t=$(cat "$FRENTE/api.plantilla")
  t="${t//__AUTH_ESTRICTA__/"$estricta"}"
  t="${t//__ENTORNO__/$ent}"; t="${t//__API_HOST__/$api_host}"; t="${t//__PUERTO_KONG__/$puerto}"; t="${t//__PUERTO_AVISOS__/${puerto_avisos:-8090}}"; t="${t//__CORS_RE__/$re}"
  printf '%s\n' "$t"

  if [[ -n "$app_host" ]]; then
    t=$(cat "$FRENTE/app.plantilla")
    t="${t//__ENTORNO__/$ent}"; t="${t//__APP_HOST__/$app_host}"
    printf '\n%s\n' "$t"
    if [[ -n "$app_alias" ]]; then
      printf '\n# Otros nombres de la app: redirigen al principal conservando ruta y parámetros.\n'
      printf '%s {\n\tredir https://%s{uri} 308\n}\n' "${app_alias//,/, }" "$app_host"
    fi
  fi

  if [[ -n "$portada" ]]; then
    if [[ -n "$app_host" ]]; then
      sin="		redir https://${app_host}{uri} 302"
    else
      sin=$'\t\theader Cache-Control "no-store"\n\t\trespond "MiSan se está preparando" 503'
    fi
    # La llave pública (anon) de ESTE entorno, del mismo .env (clave ANON_KEY): la plantilla la usa para el proxy de la
    # encuesta. Es la misma que lleva la app (no es secreta) pero igual no se imprime ni vive en el repositorio.
    anon=$(leer_env "$envf" ANON_KEY || true)
    if [[ -z "$anon" ]]; then echo "ERROR: falta ANON_KEY en $envf (la portada la necesita para el proxy de la encuesta)" >&2; return 1; fi
    t=$(cat "$FRENTE/portada.plantilla")
    t="${t//__ANON__/$anon}"; t="${t//__PUERTO_KONG__/$puerto}"
    t="${t//__ENTORNO__/$ent}"; t="${t//__PORTADA_HOST__/$portada}"; t="${t//__SIN_VERSION__/$sin}"
    printf '\n%s\n' "$t"
    if [[ -n "$portada_alias" ]]; then
      printf '\n# Otros nombres de la portada: redirigen al principal conservando ruta y parámetros.\n'
      printf '%s {\n\tredir https://%s{uri} 308\n}\n' "${portada_alias//,/, }" "$portada"
    fi
  fi
}

# Contenedor del Caddy del diseño viejo (uno por entorno) de este entorno, si existe.
frente_caddy_viejo() { # <entorno>
  local ids
  ids=$(docker ps -q --filter "label=com.docker.compose.project=misan-$1" --filter "label=com.docker.compose.service=caddy" 2>/dev/null || true)
  printf '%s' "${ids%%$'\n'*}"
}

frente_al_dia() { frente_compose up -d --wait --wait-timeout 120 >/dev/null 2>&1; }

# Pone el sitio nuevo de <entorno> en marcha: valida todo, y recarga (o arranca el frente la primera vez).
# $1 = entorno. Si algo falla, devuelve el sitio anterior (o lo quita) y sale con 1.
# Antes de llamarla, el archivo sitios/<entorno>.caddy ya está escrito y sitios/<entorno>.caddy.anterior
# guarda el de antes (o no existe si es nuevo).
frente_aplicar() {
  local ent="$1" sitio="$FRENTE/sitios/$1.caddy" ant="$FRENTE/sitios/$1.caddy.anterior" salida viejo imagen
  deshacer() {
    if [[ -f "$ant" ]]; then mv -f "$ant" "$sitio"; else rm -f "$sitio"; fi
  }
  if ! salida=$(frente_validar); then
    deshacer
    dec "ERROR: Caddy rechazó la configuración (se dejó todo como estaba):"
    printf '%s\n' "$salida" | tail -n 8 | sed 's/^/  | /' >&2
    return 1
  fi
  if frente_corriendo; then
    # Si cambió compose.yml (p. ej. un volumen nuevo), se recrea el Caddy (unos segundos, una vez); si no, no hace nada.
    if ! frente_al_dia; then
      deshacer
      dec "ERROR: no se pudo actualizar el contenedor del frente; mira: docker compose -f $FRENTE/compose.yml logs caddy"
      return 1
    fi
    if frente_compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
      rm -f "$ant"
      dec "  frente: Caddy recargó los sitios de «$ent» (sin corte para los demás)"
      return 0
    fi
    deshacer
    dec "ERROR: Caddy no pudo recargar (se dejó todo como estaba); mira: docker compose -f $FRENTE/compose.yml logs caddy"
    return 1
  fi

  # Primera vez en esta máquina. ¿Hay un Caddy del diseño viejo de este entorno sujetando 80/443?
  viejo=$(frente_caddy_viejo "$ent")
  if [[ -z "$viejo" ]]; then
    local escuchando
    escuchando=$(ss -ltnH 2>/dev/null | awk '{print $4}' || true)   # a una variable: «| grep -q» daría SIGPIPE
    if grep -Eq '(^|:)(80|443)$' <<< "$escuchando"; then
      deshacer
      fallar "los puertos 80 o 443 ya los usa otra cosa que no es el frente de MiSan"
    fi
    frente_compose up -d --wait --wait-timeout 120 >/dev/null
  else
    # Migración: el Caddy propio del entorno se retira y entra el frente (unos segundos de corte, una vez).
    imagen=$(docker inspect -f '{{.Config.Image}}' "$viejo")
    frente_compose create >/dev/null
    local vol_viejo="misan-${ent}_caddy-data" vol_nuevo="misan-frente_caddy-data"
    if docker volume inspect "$vol_viejo" >/dev/null 2>&1; then
      # los certificados ya emitidos pasan al frente (evita pedirlos otra vez)
      docker run --rm -v "$vol_viejo:/desde:ro" -v "$vol_nuevo:/hasta" "$imagen" sh -c 'cp -a /desde/. /hasta/' >/dev/null 2>&1 \
        || dec "  aviso: no se pudieron copiar los certificados del Caddy viejo (se pedirán de nuevo)"
    fi
    docker rm -f "$viejo" >/dev/null
    frente_compose up -d --wait --wait-timeout 120 >/dev/null
    docker volume rm "$vol_viejo" "misan-${ent}_caddy-config" >/dev/null 2>&1 || true
    dec "  frente: el Caddy propio de «$ent» pasó al frente de la máquina (datos intactos)"
  fi
  rm -f "$ant"
  dec "  frente: Caddy en marcha para 80/443"
}

# Quita los sitios de un entorno y recarga (si el frente corre). No toca a los demás.
frente_quitar_sitio() { # <entorno>
  local ent="$1"
  rm -f "$FRENTE/sitios/$ent.caddy" "$FRENTE/sitios/$ent.caddy.anterior"
  if frente_corriendo; then
    if frente_validar >/dev/null && frente_compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
      echo "Recargado: el frente ya no sirve los nombres de «$ent» (los demás entornos siguen)"
    else
      echo "AVISO: el frente no pudo recargarse tras quitar «$ent»; revisa: docker compose -f $FRENTE/compose.yml logs caddy"
    fi
  fi
}
