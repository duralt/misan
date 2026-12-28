#!/usr/bin/env bash
# Prepara la conexión SSH con el servidor de MiSan (alias «servidor») para los pasos siguientes.
# Entradas (variables de entorno, vienen de los secretos del repositorio):
#   VPS_HOST      IP o nombre del servidor
#   VPS_SSH_KEY   llave privada SSH
#   VPS_USER      usuario (por defecto «misan»)
#   VPS_PORT      puerto (por defecto 22)
#   VPS_HOST_KEY  línea(s) de known_hosts del servidor (opcional; si falta se toma la huella al vuelo)
# No imprime secretos. La IP se tapa en el registro.
set -euo pipefail

falta=0
for v in VPS_HOST VPS_SSH_KEY; do
  if [ -z "${!v:-}" ]; then
    echo "::error::Falta el secreto $v (Settings → Secrets and variables → Actions)"
    falta=1
  fi
done
[ "$falta" = 0 ] || exit 1

HOST="$(printf '%s' "$VPS_HOST" | tr -d ' \r\n')"
USUARIO="${VPS_USER:-misan}"
PUERTO="${VPS_PORT:-22}"
[[ "$HOST" =~ ^[A-Za-z0-9.:-]+$ ]] || { echo "::error::VPS_HOST no parece una IP ni un nombre"; exit 1; }
[[ "$USUARIO" =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || { echo "::error::Usuario no válido"; exit 1; }
[[ "$PUERTO" =~ ^[0-9]{1,5}$ ]] || { echo "::error::Puerto no válido"; exit 1; }
echo "::add-mask::$HOST"

install -d -m 700 ~/.ssh
umask 077
printf '%s\n' "$VPS_SSH_KEY" | tr -d '\r' > ~/.ssh/misan_servidor
chmod 600 ~/.ssh/misan_servidor
if ! ssh-keygen -y -f ~/.ssh/misan_servidor >/dev/null 2>&1; then
  echo "::error::El secreto VPS_SSH_KEY no es una llave privada SSH válida (¿se pegó completa, con las líneas BEGIN y END?)"
  exit 1
fi

if [ -n "${VPS_HOST_KEY:-}" ]; then
  # Admite la línea completa de known_hosts o solo la llave pública («ssh-ed25519 AAAA…»): en ese caso se le antepone el servidor.
  case "$VPS_HOST_KEY" in
    ssh-*|ecdsa-*) if [ "$PUERTO" = "22" ]; then printf '%s %s\n' "$HOST" "$VPS_HOST_KEY" >> ~/.ssh/known_hosts; else printf '[%s]:%s %s\n' "$HOST" "$PUERTO" "$VPS_HOST_KEY" >> ~/.ssh/known_hosts; fi ;;
    *) printf '%s\n' "$VPS_HOST_KEY" >> ~/.ssh/known_hosts ;;
  esac
else
  if ! ssh-keyscan -T 15 -p "$PUERTO" -t ed25519 "$HOST" > ~/.ssh/misan_huella 2>/dev/null || [ ! -s ~/.ssh/misan_huella ]; then
    echo "::error::No se pudo alcanzar el servidor por SSH"
    exit 1
  fi
  cat ~/.ssh/misan_huella >> ~/.ssh/known_hosts
  echo "::notice::SERVIDOR huella de la máquina: $(ssh-keygen -lf ~/.ssh/misan_huella | awk '{print $2}' | head -n 1)"
fi

cat > ~/.ssh/config <<CONF
Host servidor
  HostName $HOST
  User $USUARIO
  Port $PUERTO
  IdentityFile ~/.ssh/misan_servidor
  IdentitiesOnly yes
  BatchMode yes
  StrictHostKeyChecking yes
  ServerAliveInterval 30
  ServerAliveCountMax 4
  ConnectTimeout 20
CONF
chmod 600 ~/.ssh/config

if ssh servidor true 2> ~/.ssh/misan_error; then
  echo "::notice::SERVIDOR conectado como $USUARIO"
else
  echo "::error::No se pudo entrar al servidor como $USUARIO con la llave: $(tail -n 1 ~/.ssh/misan_error | sed "s/$HOST/<servidor>/g" | cut -c1-200)"
  exit 1
fi
