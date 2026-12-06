#!/bin/bash
# Copyright (C) 2018-2026 Quopt IT Services B.V.
# SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Quopt-Commercial
#
# This file is part of ITR (ITR-Docker). It is dual licensed. You may use it
# under the terms of:
#   - the GNU Affero General Public License, version 3, as published by the
#     Free Software Foundation (see the LICENSE file), or
#   - a commercial licence agreement with Quopt IT Services B.V. (see LICENSING.md).
#
# This program is distributed in the hope that it will be useful, but WITHOUT
# ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
# FOR A PARTICULAR PURPOSE. See the GNU Affero General Public License for details.

# Installs Docker and hardens a fresh server for ITR.
#
# DEVELOPED FOR UBUNTU SERVER 26.04 LTS. Other versions are refused unless
# ALLOW_UNTESTED_OS=yes is set. Read README.md in this folder before use.
#
# This is a BASIC hardening, a starting point and not a complete security setup.
# You remain responsible for your own server: check for yourself whether it is
# sufficient for you or your organisation. Provided as is, without any warranty.
#
# Usage:
#   cp harden-ubuntu.conf.example harden-ubuntu.conf   # then edit it
#   sudo ./harden-ubuntu.sh [harden-ubuntu.conf]
#
# Steps:
#   1. check the operating system, conflicting firewall tools and a Docker snap
#   2. update the system
#   3. install Docker from Docker's own repository (optionally with its storage on a data disk)
#   4. automatic daily updates (unattended-upgrades), including Docker's own packages
#   5. create the admin account (password is asked interactively, never stored)
#   6. SSH: other port, no root login (drop-in file, original sshd_config untouched)
#   7. fail2ban for SSH on the new port
#   8. firewall: itr-firewall + systemd service (IPv4 and IPv6, Docker-aware).
#      PostgreSQL stays closed; itr-postgres-access opens it temporarily when needed.
#   8. clear root's shell history
# Keep your current SSH session open until you have logged in through the new port.

set -euo pipefail

TESTED_UBUNTU_VERSION="26.04"
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONFIG=${1:-$SCRIPT_DIR/harden-ubuntu.conf}

log() { printf '\n==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
is_yes() { [ "${1,,}" = "yes" ]; }

[ "$(id -u)" -eq 0 ] || die "run as root: sudo $0 [config file]"
[ -r "$CONFIG" ] || die "config file $CONFIG not found (copy harden-ubuntu.conf.example and edit it)"
# shellcheck source=/dev/null
. "$CONFIG"

SSH_PORT=${SSH_PORT:-2243}
ADMIN_USER=${ADMIN_USER:-}
ADMIN_SSH_PUBLIC_KEY=${ADMIN_SSH_PUBLIC_KEY:-}
DISABLE_SSH_PASSWORD_AUTH=${DISABLE_SSH_PASSWORD_AUTH:-yes}
PUBLIC_TCP_PORTS=${PUBLIC_TCP_PORTS-"80 443"}
ALLOW_PING=${ALLOW_PING:-yes}
EXT_IFS=${EXT_IFS:-auto}
INSTALL_DOCKER=${INSTALL_DOCKER:-yes}
RUN_DOCKER_HELLO_WORLD=${RUN_DOCKER_HELLO_WORLD:-yes}
DOCKER_STORAGE_DIR=${DOCKER_STORAGE_DIR:-}
AUTO_UPDATE_DOCKER=${AUTO_UPDATE_DOCKER:-yes}
CLEAR_ROOT_HISTORY=${CLEAR_ROOT_HISTORY:-yes}
ALLOW_UNTESTED_OS=${ALLOW_UNTESTED_OS:-no}

# ---------------------------------------------------------------- 1. checks
log "1. Checking settings and operating system"

[[ $SSH_PORT =~ ^[0-9]+$ ]] && [ "$SSH_PORT" -ge 1 ] && [ "$SSH_PORT" -le 65535 ] || die "SSH_PORT must be a number between 1 and 65535"
[ "$SSH_PORT" != "22" ] || warn "SSH_PORT is 22; the SSH port is not moved"
[[ $ADMIN_USER =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "ADMIN_USER is empty or not a valid user name"
[ "$ADMIN_USER" != "root" ] || die "ADMIN_USER must not be root"
for p in $SSH_PORT $PUBLIC_TCP_PORTS; do
    [[ $p =~ ^[0-9]+$ ]] || die "invalid port number: $p"
done
ADMIN_KEY=""
if [ -n "$ADMIN_SSH_PUBLIC_KEY" ]; then
    ADMIN_KEY=$ADMIN_SSH_PUBLIC_KEY
    [ -f "$ADMIN_KEY" ] && ADMIN_KEY=$(cat "$ADMIN_KEY")
    ssh-keygen -l -f /dev/stdin <<< "$ADMIN_KEY" >/dev/null 2>&1 ||
        die "ADMIN_SSH_PUBLIC_KEY is not a valid SSH public key (use the contents of your .pub file)"
fi
if is_yes "$DISABLE_SSH_PASSWORD_AUTH" && [ -z "$ADMIN_KEY" ]; then
    die "SSH login is key-only (DISABLE_SSH_PASSWORD_AUTH=yes), so ADMIN_SSH_PUBLIC_KEY is required; otherwise nobody can log in"
fi

# shellcheck source=/dev/null
. /etc/os-release
[ "${ID:-}" = "ubuntu" ] || die "this script is for Ubuntu; found ${PRETTY_NAME:-unknown}"
if [ "${VERSION_ID:-}" != "$TESTED_UBUNTU_VERSION" ]; then
    is_yes "$ALLOW_UNTESTED_OS" || die "developed for Ubuntu $TESTED_UBUNTU_VERSION LTS; found ${PRETTY_NAME:-unknown}. Set ALLOW_UNTESTED_OS=yes to continue at your own risk."
    warn "untested operating system ${PRETTY_NAME:-unknown}; continuing because ALLOW_UNTESTED_OS=yes"
fi

if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
    die "ufw is active. It would conflict with itr-firewall. Disable it first (ufw disable)."
fi
if systemctl is-enabled --quiet netfilter-persistent 2>/dev/null; then
    die "netfilter-persistent is enabled (saved iptables rules are restored at boot). This script is meant for a fresh server; see README.md, section 'Existing servers'."
fi
if command -v snap >/dev/null && snap list docker >/dev/null 2>&1; then
    die "Docker is installed as a snap (an option of the Ubuntu installer). ITR needs Docker from Docker's own repository: the snap is confined and cannot reach folders such as /data/ITR-data, and two Docker installations would conflict. Remove the snap first with 'sudo snap remove --purge docker' (this removes its containers and images), then run this script again."
fi
[ -t 0 ] || die "run this script from an interactive terminal (the admin password is asked)"

# ---------------------------------------------------------------- 2. updates
log "2. Updating the system"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade

# Put Docker's storage on a data disk. Docker 29 and later keep images and build layers in the
# containerd image store (/var/lib/containerd), not in Docker's data-root, so both are moved.
set_docker_storage() {
    local dir=$1 fstype changed=no
    [ -d "$dir" ] || die "DOCKER_STORAGE_DIR $dir does not exist. Mount the data disk first."
    fstype=$(findmnt -n -o FSTYPE -T "$dir")
    case "$fstype" in
        ext4|xfs|btrfs) ;;
        *) die "DOCKER_STORAGE_DIR $dir is on a $fstype file system; Docker needs ext4, xfs or btrfs" ;;
    esac
    # Docker's own data-root
    if [ ! -s /etc/docker/daemon.json ]; then
        install -d -m 0755 /etc/docker
        printf '{ "data-root": "%s/docker" }\n' "$dir" > /etc/docker/daemon.json
        changed=yes
    elif ! grep -q '"data-root"' /etc/docker/daemon.json; then
        warn "/etc/docker/daemon.json exists without data-root; add \"data-root\": \"$dir/docker\" yourself"
    fi
    # containerd's root (image store)
    if [ -f /etc/containerd/config.toml ] && ! grep -qE '^[[:space:]]*root[[:space:]]*=' /etc/containerd/config.toml; then
        sed -i "1i # ITR: images and containers on the data disk (harden-ubuntu.sh)\nroot = \"$dir/containerd\"" /etc/containerd/config.toml
        changed=yes
    fi
    if [ "$changed" = yes ]; then
        systemctl stop docker.socket docker containerd 2>/dev/null || true
        install -d -m 0711 "$dir/docker" "$dir/containerd"
        # move what a fresh installation already wrote (the hello-world image at most)
        [ -d /var/lib/containerd ] && cp -a /var/lib/containerd/. "$dir/containerd/" && rm -rf /var/lib/containerd
        [ -d /var/lib/docker ] && cp -a /var/lib/docker/. "$dir/docker/" && rm -rf /var/lib/docker
        systemctl start containerd docker
    fi
    echo "Docker storage: $(docker info --format '{{.DockerRootDir}}'), containerd: $(containerd config dump 2>/dev/null | sed -n 's/^root = //p' | tr -d "'\"")"
}

# ---------------------------------------------------------------- 3. Docker
if is_yes "$INSTALL_DOCKER"; then
    log "3. Installing Docker"
    if dpkg-query -W -f='${Status}' docker-ce 2>/dev/null | grep -q "install ok installed"; then
        echo "docker-ce is already installed; skipped"
    else
        # remove unofficial packages that conflict with Docker's own packages
        for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do
            if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
                apt-get -y remove "$pkg"
            fi
        done
        apt-get -y install ca-certificates curl
        install -m 0755 -d /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
        chmod a+r /etc/apt/keyrings/docker.asc
        codename=${UBUNTU_CODENAME:-$VERSION_CODENAME}
        curl -fsI "https://download.docker.com/linux/ubuntu/dists/$codename/Release" >/dev/null ||
            die "Docker has no repository for Ubuntu '$codename' (yet). Install Docker by hand, then run again with INSTALL_DOCKER=no."
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $codename stable" \
            > /etc/apt/sources.list.d/docker.list
        apt-get update
        apt-get -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    fi
    if [ -n "$DOCKER_STORAGE_DIR" ]; then
        set_docker_storage "$DOCKER_STORAGE_DIR"
    fi
    systemctl enable --now docker
    if is_yes "$RUN_DOCKER_HELLO_WORLD"; then
        docker run --rm hello-world
    fi
else
    log "3. Docker installation skipped (INSTALL_DOCKER=no)"
fi

# ---------------------------------------------------------------- 4. automatic updates
log "4. Automatic updates (unattended-upgrades)"
# Ubuntu installs its own security updates daily with unattended-upgrades. It only takes packages
# from the origins it allows, so Docker (from Docker's own repository) is not updated by default.
# Our settings go in a separate file, so Ubuntu's 50unattended-upgrades stays untouched.
apt-get -y install unattended-upgrades
UU_CONF=/etc/apt/apt.conf.d/52itr-unattended-upgrades
{
    echo "// Written by ITR-Docker server-hardening/harden-ubuntu.sh"
    echo "APT::Periodic::Update-Package-Lists \"1\";"
    echo "APT::Periodic::Unattended-Upgrade \"1\";"
    if is_yes "$AUTO_UPDATE_DOCKER"; then
        # updating Docker restarts the Docker service and with it the running containers
        echo "Unattended-Upgrade::Origins-Pattern { \"origin=Docker,label=Docker CE\"; };"
    fi
} > "$UU_CONF"
apt-config dump >/dev/null || { rm -f "$UU_CONF"; die "the unattended-upgrades settings are invalid; $UU_CONF removed"; }
if is_yes "$AUTO_UPDATE_DOCKER"; then
    [ -f /etc/apt/sources.list.d/docker.list ] ||
        warn "AUTO_UPDATE_DOCKER=yes, but Docker's own repository is not configured; only Ubuntu updates are installed"
    echo "Ubuntu security updates and Docker updates are installed automatically every day"
else
    echo "Ubuntu security updates are installed automatically every day; Docker is not (AUTO_UPDATE_DOCKER=no)"
fi

# ---------------------------------------------------------------- 5. admin account
log "5. Admin account '$ADMIN_USER'"
if id "$ADMIN_USER" >/dev/null 2>&1; then
    echo "user $ADMIN_USER already exists; password not changed"
else
    adduser --disabled-password --comment "" "$ADMIN_USER"
    echo "Choose a password for $ADMIN_USER (needed for sudo):"
    until passwd "$ADMIN_USER"; do echo "Please try again."; done
fi
usermod -aG sudo "$ADMIN_USER"

if [ -n "$ADMIN_KEY" ]; then
    key=$ADMIN_KEY
    home=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
    group=$(id -gn "$ADMIN_USER")
    install -d -m 0700 -o "$ADMIN_USER" -g "$group" "$home/.ssh"
    touch "$home/.ssh/authorized_keys"
    grep -qxF "$key" "$home/.ssh/authorized_keys" || printf '%s\n' "$key" >> "$home/.ssh/authorized_keys"
    chown "$ADMIN_USER:$group" "$home/.ssh/authorized_keys"
    chmod 0600 "$home/.ssh/authorized_keys"
    echo "SSH public key installed for $ADMIN_USER"
fi

# ---------------------------------------------------------------- 6. SSH
log "6. SSH: port $SSH_PORT, no root login, key-only: $DISABLE_SSH_PASSWORD_AUTH"
grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config ||
    die "/etc/ssh/sshd_config does not include /etc/ssh/sshd_config.d/*.conf"
# The name starts with 00 so these values win: for most settings sshd uses the first value it reads
# (cloud images often set PasswordAuthentication or PermitRootLogin in a later file).
SSH_DROPIN=/etc/ssh/sshd_config.d/00-itr-hardening.conf
{
    echo "# Written by ITR-Docker server-hardening/harden-ubuntu.sh"
    echo "Port $SSH_PORT"
    echo "PermitRootLogin no"
    if is_yes "$DISABLE_SSH_PASSWORD_AUTH"; then
        # key-only: no passwords, no keyboard-interactive (PAM) prompts, and publickey as the only method
        echo "PubkeyAuthentication yes"
        echo "PasswordAuthentication no"
        echo "KbdInteractiveAuthentication no"
        echo "PermitEmptyPasswords no"
        echo "AuthenticationMethods publickey"
    fi
} > "$SSH_DROPIN"
if ! sshd -t; then
    rm -f "$SSH_DROPIN"
    die "the SSH configuration is invalid; change removed, SSH not restarted"
fi
# Check the settings sshd will really use (after all include files), for the admin account and for root.
for u in "$ADMIN_USER" root; do
    eff=$(sshd -T -C "user=$u,host=localhost,addr=127.0.0.1" | tr '[:upper:]' '[:lower:]')
    expect=("permitrootlogin no")
    if is_yes "$DISABLE_SSH_PASSWORD_AUTH"; then
        expect+=("passwordauthentication no" "kbdinteractiveauthentication no" "authenticationmethods publickey")
    fi
    for e in "${expect[@]}"; do
        if ! grep -qx "$e" <<< "$eff"; then
            rm -f "$SSH_DROPIN"
            die "sshd would not use '$e' for user $u (another setting overrides it). Change removed, SSH not restarted."
        fi
    done
done
if grep -qiE '^[[:space:]]*Match[[:space:]]' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null; then
    warn "the SSH configuration contains Match blocks. Check that none of them allows password login: grep -ri '^ *match' /etc/ssh/"
fi
if is_yes "$DISABLE_SSH_PASSWORD_AUTH"; then
    echo "SSH accepts key login only; passwords are refused"
else
    warn "DISABLE_SSH_PASSWORD_AUTH=no: SSH still accepts passwords"
fi
if systemctl is-enabled --quiet ssh.socket 2>/dev/null; then
    # socket activation (Ubuntu 22.10 and later): the listening port comes from the socket unit,
    # which a generator rebuilds from sshd_config on daemon-reload
    systemctl daemon-reload
    systemctl restart ssh.socket
else
    systemctl restart ssh
fi
sleep 2
ss -Hltn "( sport = :$SSH_PORT )" | grep -q . ||
    die "SSH does not listen on port $SSH_PORT. The firewall has NOT been applied. Check: systemctl status ssh.socket ssh"
echo "SSH listens on port $SSH_PORT"

# ---------------------------------------------------------------- 7. fail2ban
log "7. fail2ban for SSH on port $SSH_PORT"
apt-get -y install fail2ban python3-systemd
cat > /etc/fail2ban/jail.d/itr-sshd.local <<EOF
# Written by ITR-Docker server-hardening/harden-ubuntu.sh
[sshd]
enabled = true
port = $SSH_PORT
backend = systemd
EOF
systemctl enable fail2ban

# ---------------------------------------------------------------- 8. firewall
log "8. Firewall"
install -d -m 0755 /etc/itr
cat > /etc/itr/firewall.conf <<EOF
# ITR host firewall settings, read by /usr/local/sbin/itr-firewall.
# Written by harden-ubuntu.sh. After a change run: sudo itr-firewall
SSH_PORT=$SSH_PORT
PUBLIC_TCP_PORTS="$PUBLIC_TCP_PORTS"
ALLOW_PING=$ALLOW_PING
EXT_IFS="$EXT_IFS"
EOF
chmod 0600 /etc/itr/firewall.conf
install -m 0755 "$SCRIPT_DIR/itr-firewall.sh" /usr/local/sbin/itr-firewall
install -m 0755 "$SCRIPT_DIR/itr-postgres-access.sh" /usr/local/sbin/itr-postgres-access
cat > /etc/systemd/system/itr-firewall.service <<'EOF'
[Unit]
Description=ITR host firewall (chains ITR-INPUT and DOCKER-USER)
Wants=network-online.target
After=network-online.target docker.service
# re-apply the rules whenever Docker is restarted
PartOf=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/itr-firewall apply

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable itr-firewall
systemctl restart itr-firewall
systemctl restart fail2ban
/usr/local/sbin/itr-firewall status

# ---------------------------------------------------------------- 9. history
if is_yes "$CLEAR_ROOT_HISTORY"; then
    log "9. Clearing root's shell history"
    : > /root/.bash_history
    echo "Done. Your current shell keeps its own history in memory; run 'history -c' in it before you log out."
fi

# ---------------------------------------------------------------- done
cat <<EOF

==> Hardening finished.

Next steps:
  1. Keep this session open. In a NEW terminal, test:  ssh -p $SSH_PORT $ADMIN_USER@<server>
     and run 'sudo -v' there. Check that a password login is refused ("Permission denied (publickey)"):
     ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password -p $SSH_PORT $ADMIN_USER@<server>
  2. Only when that works: reboot (sudo reboot) and test the login once more.
  3. Set the provider's network firewall (for OVH: the Network Firewall in the control panel).
     See README.md.
  4. PostgreSQL is closed to the outside. For maintenance, open it temporarily for your own
     IP address (closes itself after 60 minutes):  sudo itr-postgres-access open <your IP address>
EOF
