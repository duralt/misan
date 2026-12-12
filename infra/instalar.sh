#!/usr/bin/env bash
# Prepara un servidor Ubuntu 24.04 LTS (VPS de OVHcloud) para MiSan.
# Se puede correr dos veces sin dañar nada (idempotente).
#
#   sudo bash instalar.sh
#
# Variables opcionales:
#   USUARIO_DESPLIEGUE   nombre del usuario de despliegue (por defecto «misan»)
#   LLAVE_SSH_PUBLICA    llave pública SSH (una línea) que podrá entrar como usuario de despliegue.
#                        Si no se pasa, se copian las llaves autorizadas de quien corre el script
#                        (SUDO_USER, o root).
#   SWAP_GB              tamaño del swap si no hay ninguno (por defecto 2)
#   FORZAR=1             seguir aunque el sistema no sea Ubuntu 24.04
#
# Qué hace: paquetes, Docker Engine + compose, usuario de despliegue con sudo, ufw
# (22, 80, 443), fail2ban, actualizaciones automáticas de seguridad, swap, zona UTC y,
# AL FINAL y solo si hay una llave SSH autorizada, SSH solo con llave.
#
# Salida: 0 todo aplicado · 3 todo aplicado salvo el endurecimiento de SSH (faltaba una llave).

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

USUARIO="${USUARIO_DESPLIEGUE:-misan}"
SWAP_GB="${SWAP_GB:-2}"
AVISOS=0

paso() { printf '\n==> %s\n' "$*"; }
dec() { printf '    %s\n' "$*"; }
aviso() { printf '    AVISO: %s\n' "$*"; AVISOS=$((AVISOS + 1)); }
fallar() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ "$(id -u)" == "0" ]] || fallar "corre este script con sudo (como root)"
[[ "$USUARIO" =~ ^[a-z][a-z0-9_-]{1,30}$ ]] || fallar "USUARIO_DESPLIEGUE no es válido: «$USUARIO»"

# --- 0. Sistema ---
paso "Comprobando el sistema"
# shellcheck disable=SC1091
. /etc/os-release
if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
  [[ "${FORZAR:-0}" == "1" ]] || fallar "este script es para Ubuntu 24.04 LTS (aquí: ${PRETTY_NAME:-desconocido}); usa FORZAR=1 bajo tu responsabilidad"
  aviso "sistema distinto de Ubuntu 24.04, se sigue por FORZAR=1"
fi
dec "${PRETTY_NAME:-Ubuntu}"

# --- 1. Paquetes ---
paso "Paquetes base"
apt-get update -q
apt-get install -y -q --no-install-recommends \
  ca-certificates curl gnupg ufw fail2ban unattended-upgrades \
  age zstd rclone jq python3 openssl sudo util-linux iproute2 openssh-server cron
systemctl enable --now cron >/dev/null 2>&1
dec "listo (incluye cron, que corre la copia diaria)"

# --- 2. Docker Engine + compose (repositorio oficial de Docker) ---
paso "Docker Engine y plugin compose"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  dec "ya instalados: $(docker --version)"
else
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc.tmp
  # La llave de Docker debe tener esta huella (la publica Docker en su documentación)
  huella=$(gpg --show-keys --with-colons /etc/apt/keyrings/docker.asc.tmp | awk -F: '$1 == "fpr" && !ya {print $10; ya = 1}')
  if [[ "$huella" != "9DC858229FC7DD38854AE2D88D81803C0EBFCD88" ]]; then
    rm -f /etc/apt/keyrings/docker.asc.tmp
    fallar "la llave de Docker descargada tiene otra huella; no se instala"
  fi
  mv /etc/apt/keyrings/docker.asc.tmp /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' \
    "$(dpkg --print-architecture)" "${VERSION_CODENAME:?}" > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

# Los registros de los contenedores no pueden llenar el disco
DAEMON=/etc/docker/daemon.json
if [[ ! -f "$DAEMON" ]]; then
  install -d -m 755 /etc/docker
  cat > "$DAEMON" <<'JSON'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
JSON
  systemctl restart docker
  dec "rotación de registros de Docker configurada (10 MB x 3 por contenedor)"
elif ! grep -q 'max-size' "$DAEMON"; then
  aviso "$DAEMON ya existe sin rotación de registros; ponle log-opts max-size/max-file a mano"
fi
systemctl enable --now docker >/dev/null 2>&1
dec "$(docker --version) · $(docker compose version)"

# --- 3. Usuario de despliegue ---
paso "Usuario de despliegue «$USUARIO»"
if id "$USUARIO" >/dev/null 2>&1; then
  dec "ya existe"
else
  adduser --disabled-password --gecos "" "$USUARIO" >/dev/null
  dec "creado (sin contraseña: solo entra con llave SSH)"
fi
usermod -aG sudo,docker "$USUARIO"
SUDOERS="/etc/sudoers.d/90-misan-$USUARIO"
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$USUARIO" > "$SUDOERS.tmp"
chmod 440 "$SUDOERS.tmp"
if visudo -cf "$SUDOERS.tmp" >/dev/null; then
  mv "$SUDOERS.tmp" "$SUDOERS"
else
  rm -f "$SUDOERS.tmp"
  fallar "el archivo de sudoers no pasó visudo"
fi
dec "sudo sin contraseña (no tiene contraseña; la llave SSH es la puerta)"

# --- 4. Llaves SSH del usuario de despliegue ---
paso "Llaves SSH autorizadas"
HOME_U=$(getent passwd "$USUARIO" | cut -d: -f6)
install -d -m 700 -o "$USUARIO" -g "$USUARIO" "$HOME_U/.ssh"
AUTH="$HOME_U/.ssh/authorized_keys"
touch "$AUTH"
chown "$USUARIO:$USUARIO" "$AUTH"
chmod 600 "$AUTH"

agregar_llaves_desde() { # archivo con llaves públicas; agrega solo las válidas que falten
  local origen="$1" l
  [[ -f "$origen" ]] || return 0
  while IFS= read -r l; do
    [[ -n "$l" && "$l" != \#* ]] || continue
    if printf '%s\n' "$l" | ssh-keygen -lf - >/dev/null 2>&1; then
      grep -qxF "$l" "$AUTH" || printf '%s\n' "$l" >> "$AUTH"
    else
      aviso "una línea de $origen no es una llave pública válida; se ignora"
    fi
  done < "$origen"
}

if [[ -n "${LLAVE_SSH_PUBLICA:-}" ]]; then
  tmp=$(mktemp)
  printf '%s\n' "$LLAVE_SSH_PUBLICA" > "$tmp"
  agregar_llaves_desde "$tmp"
  rm -f "$tmp"
fi
QUIEN="${SUDO_USER:-root}"
if [[ "$QUIEN" != "$USUARIO" ]]; then
  HOME_Q=$(getent passwd "$QUIEN" | cut -d: -f6)
  agregar_llaves_desde "$HOME_Q/.ssh/authorized_keys"
fi
N_LLAVES=$(grep -c . "$AUTH" || true)
dec "llaves autorizadas para $USUARIO: $N_LLAVES"

# --- 5. Carpetas ---
paso "Carpetas de trabajo"
install -d -m 750 -o "$USUARIO" -g "$USUARIO" /opt/misan
install -d -m 700 -o "$USUARIO" -g "$USUARIO" /var/copias /var/copias/misan
dec "/opt/misan y /var/copias/misan listas"

# --- 6. Cortafuegos (ufw): 22, 80, 443 ---
paso "Cortafuegos (ufw)"
PUERTO_SSH=$(sshd -T 2>/dev/null | awk '$1 == "port" && !ya {print $2; ya = 1}')
PUERTO_SSH="${PUERTO_SSH:-22}"
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow "${PUERTO_SSH}/tcp" >/dev/null     # SSH primero: nunca se cierra la puerta con uno dentro
ufw allow 80/tcp >/dev/null
ufw allow 443 >/dev/null                      # tcp y udp (HTTP/3)
ufw --force enable >/dev/null
dec "abiertos: ${PUERTO_SSH}/tcp, 80/tcp, 443 (tcp y udp); lo demás, cerrado"
dec "nota: Postgres y el panel se publican solo en 127.0.0.1, así que Docker no los abre al exterior"

# --- 7. fail2ban ---
paso "fail2ban (SSH)"
install -d /etc/fail2ban/jail.d
cat > /etc/fail2ban/jail.d/misan.local <<EOF
[sshd]
enabled  = true
port     = ${PUERTO_SSH}
backend  = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
EOF
systemctl enable fail2ban >/dev/null 2>&1
systemctl restart fail2ban
dec "activo"

# --- 8. Actualizaciones automáticas de seguridad ---
paso "Actualizaciones automáticas de seguridad"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable --now unattended-upgrades >/dev/null 2>&1
dec "activas (solo seguridad; sin reinicio automático: si hace falta reiniciar, /var/run/reboot-required existe)"

# --- 9. Swap ---
paso "Swap de ${SWAP_GB} GB"
if [[ -n "$(swapon --show --noheadings)" ]]; then
  dec "ya hay swap: $(swapon --show --noheadings | awk '{print $1, $3}' | tr '\n' ';')"
else
  if [[ ! -f /swapfile ]]; then
    fallocate -l "${SWAP_GB}G" /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=$((SWAP_GB * 1024)) status=none
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
  fi
  swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  dec "creado y activado"
fi
printf 'vm.swappiness=10\n' > /etc/sysctl.d/99-misan.conf
sysctl -q -p /etc/sysctl.d/99-misan.conf

# --- 10. Zona horaria ---
paso "Zona horaria UTC"
timedatectl set-timezone UTC
dec "$(timedatectl show -p Timezone --value)"

# --- 11. SSH solo con llave (AL FINAL, y solo si hay llave autorizada) ---
paso "SSH solo con llave"
SSH_ENDURECIDO=0
if (( N_LLAVES >= 1 )); then
  CONF=/etc/ssh/sshd_config.d/00-misan.conf
  [[ -d /etc/ssh/sshd_config.d ]] || fallar "este sshd no lee /etc/ssh/sshd_config.d; no se toca (revisa a mano)"
  grep -Eq '^\s*Include\s+/etc/ssh/sshd_config.d/\*\.conf' /etc/ssh/sshd_config \
    || fallar "/etc/ssh/sshd_config no incluye sshd_config.d; no se toca (revisa a mano)"
  PREVIO=""
  [[ -f "$CONF" ]] && PREVIO=$(cat "$CONF")
  cat > "$CONF" <<'EOF'
# MiSan: SSH solo con llave. Este archivo se llama 00- para ganar a los demás de sshd_config.d.
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
PubkeyAuthentication yes
MaxAuthTries 4
X11Forwarding no
EOF
  if sshd -t && [[ "$(sshd -T | awk '$1 == "passwordauthentication" {print $2}')" == "no" ]]; then
    systemctl reload ssh 2>/dev/null || systemctl reload sshd
    SSH_ENDURECIDO=1
    dec "contraseñas desactivadas; root solo con llave"
    dec "ANTES de cerrar esta sesión, abre OTRA y comprueba que entras con tu llave"
  else
    # Algo no cuadra: se deja todo como estaba
    if [[ -n "$PREVIO" ]]; then printf '%s\n' "$PREVIO" > "$CONF"; else rm -f "$CONF"; fi
    aviso "sshd no aceptó la configuración o otra directiva gana; SSH queda como estaba"
  fi
else
  aviso "no hay NINGUNA llave SSH autorizada para $USUARIO; NO se cierra la contraseña (te dejarías fuera). Pasa LLAVE_SSH_PUBLICA y corre otra vez."
fi

paso "Resumen"
dec "usuario de despliegue: $USUARIO · docker: $(docker --version | cut -d, -f1) · SSH solo con llave: $([[ $SSH_ENDURECIDO == 1 ]] && echo sí || echo no)"
if [[ -f /var/run/reboot-required ]]; then dec "hay actualizaciones que piden reinicio (/var/run/reboot-required)"; fi
if (( SSH_ENDURECIDO == 0 )); then exit 3; fi
exit 0
