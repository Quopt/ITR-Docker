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

# Usage: ./prepareITR.sh <WWW> <EMAIL> <PG_PASSWORD> <ADMIN_PASSWORD> <SSH/NOSSH> <DBPREFIX> [instance_number]
# A password given as - is asked for without showing it on the screen (recommended: a password
# on the command line ends up in the shell history).

export WWW=$1
export EMAIL=$2
export PG_PASSWORD=$3
export ITR_ADMIN_PASSWORD=$4
export SSH_MODE=$5
export DBPREFIX=${6:-ITR}
export INSTANCE_NUMBER=${7:-}

# $5 must be SSH or NOSSH. This also catches a command in the older order without the admin
# password (until 2026-12), which would otherwise use SSH/NOSSH as the admin password.
if [ -z "$WWW" ] || [ -z "$EMAIL" ] || [ -z "$PG_PASSWORD" ] || [ -z "$ITR_ADMIN_PASSWORD" ] || [ -z "$DBPREFIX" ] || { [ "$SSH_MODE" != "SSH" ] && [ "$SSH_MODE" != "NOSSH" ]; }; then
    echo "Usage: $0 <WWW> <EMAIL> <PG_PASSWORD> <ADMIN_PASSWORD> <SSH/NOSSH> <DBPREFIX> [instance_number]"
	echo Please supply the following parameters in the following order
	echo '$1 Name of the website'
	echo '$2 Your mail address'
	echo '$3 The DB password. Use - to be asked for it without showing it.'
	echo '$4 The password of the Admin account for the first login. Use - to be asked for it without showing it.'
	echo '$5 SSH or NOSSH (in capitals). SSH requests a certificate for each website name. NOSSH skips that.'
	echo '$6 Database prefix to use. Usually ITR.'
	echo '$7 Instance number. If you want to run multiple customers on a single server specify the customer number. Use 1 for the first instance.'
	echo Example
	echo './prepareITR.sh training.testdimensions.com info@testdimensions.com - - SSH ITR 1'
	echo
	echo
	echo 'More than one website name: put them between quotes, separated by spaces, for example'
	echo '"itr.mydomain.com itr2.mydomain.com". Each name gets its own certificate.'
	echo 'The older way still works: a file multiwww.txt in /data/ITR-Docker with all names on one line.'
    exit 1
fi

# ask a password without showing it (when given as -), twice to catch typing errors
ask_password() {
    local label=$1 first second
    while true; do
        read -r -s -p "$label: " first; echo >&2
        read -r -s -p "$label (again): " second; echo >&2
        if [ -z "$first" ]; then
            echo "The password must not be empty." >&2
        elif [ "$first" != "$second" ]; then
            echo "The passwords do not match. Please try again." >&2
        else
            printf '%s' "$first"
            return
        fi
    done
}
if [ "$PG_PASSWORD" = "-" ]; then
    PG_PASSWORD=$(ask_password "Database password") || exit 1
    export PG_PASSWORD
fi
if [ "$ITR_ADMIN_PASSWORD" = "-" ]; then
    ITR_ADMIN_PASSWORD=$(ask_password "Admin password (first login)") || exit 1
    export ITR_ADMIN_PASSWORD
fi

# Server hardening (server-hardening/harden-ubuntu.sh) is best done before the installation.
# /etc/itr/firewall.conf is written by that script, so it shows the server has been hardened.
# The question is only asked in an interactive terminal; unattended runs continue as before.
if [ ! -f /etc/itr/firewall.conf ] && [ -t 0 ]; then
    echo
    echo "This server has not been hardened with the ITR server hardening script."
    echo "It installs Docker, creates an admin account, allows SSH login with a key only,"
    echo "moves SSH to another port, and sets up fail2ban and a firewall that also protects the Docker containers."
    while true; do
        read -r -p "Do you want to harden this server first? [y/n] " HARDEN_ANSWER
        case "$HARDEN_ANSWER" in
            [Yy]*)
                echo
                echo "Installation stopped. Harden the server first (developed for Ubuntu Server 26.04 LTS):"
                echo
                echo "  git clone https://github.com/Quopt/ITR-Docker.git ~/ITR-Docker"
                echo "  cd ~/ITR-Docker/server-hardening"
                echo "  cp harden-ubuntu.conf.example harden-ubuntu.conf"
                echo "  nano harden-ubuntu.conf        # set ADMIN_USER and ADMIN_SSH_PUBLIC_KEY"
                echo "  sudo ./harden-ubuntu.sh harden-ubuntu.conf"
                echo
                echo "Keep your SSH session open and test the new login in a second terminal."
                echo "Then log in as the new admin account and run this script again."
                echo "More information: https://wiki.itr365.com/index.php?title=Server_hardening"
                exit 0
                ;;
            [Nn]*)
                echo "Continuing without server hardening."
                break
                ;;
        esac
    done
fi

# Stop with a clear message when an essential step fails (CHG-004 item 2). Until 2026-12 the script
# printed DONE! even when building the containers or starting the stack had failed.
fail() {
    set +x
    echo
    echo "ERROR: $1 failed. The installation is NOT complete; see the messages above." >&2
    exit 1
}

set -x # all commands to stdout

# install packages 
# remove current docker installation
for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do sudo apt-get remove -y $pkg; done
# Add Docker's official GPG key:
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
# Add the repository to Apt sources:
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin git
sudo docker run hello-world


# calc network name
if [ -z "$INSTANCE_NUMBER" ]; then
  export INSTANCE_SUFFIX=""
  export NETWORK_NAME="itr-network"
else
  export INSTANCE_SUFFIX="$INSTANCE_NUMBER"
  export NETWORK_NAME="itr-network-$INSTANCE_NUMBER"
fi

# Port base numbers (pas aan indien nodig)
export NGINX_HTTP_BASE=80
export NGINX_HTTPS_BASE=443
export API_BASE=8080
export PUBLIC_API_BASE=8081
export PG_BASE=25432

add_instance() {
  local base=$1
  if [ -z "$INSTANCE_NUMBER" ]; then
    echo "$base"
  else
    echo "$((base + INSTANCE_NUMBER))"
  fi
}

export NGINX_HTTP_PORT=$(add_instance $NGINX_HTTP_BASE)
export NGINX_HTTPS_PORT=$(add_instance $NGINX_HTTPS_BASE)
export API_PORT=$(add_instance $API_BASE)
export PUBLIC_API_PORT=$(add_instance $PUBLIC_API_BASE)
export PG_PORT=$(add_instance $PG_BASE)

# Folders per instantie
sudo mkdir -p /data/ITR-data/instance${INSTANCE_SUFFIX}/media
sudo mkdir -p /data/ITR-data/instance${INSTANCE_SUFFIX}/log/internal
sudo mkdir -p /data/ITR-data/instance${INSTANCE_SUFFIX}/log/external
sudo mkdir -p /data/ITR-data/instance${INSTANCE_SUFFIX}/translations
sudo mkdir -p /data/ITR-data/instance${INSTANCE_SUFFIX}/cache
sudo mkdir -p /data/ITR-data/database${INSTANCE_SUFFIX}/data
sudo mkdir -p /data/ITR-data/database${INSTANCE_SUFFIX}/backup
sudo mkdir -p /data/ITR-data/nginx/certificates
# all of /etc/letsencrypt of the nginx container, per instance (needed for certificate renewal)
sudo mkdir -p /data/ITR-data/nginx/letsencrypt${INSTANCE_SUFFIX}

# get docker setup repo 
sudo mkdir -p /data/ITR-Docker
cd /data
sudo git clone https://github.com/Quopt/ITR-Docker.git
cd ITR-Docker
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..

# Git clone/update per instance
for repo in ITR-webclient ITR-public-API ITR-API; do
  TARGET="/data/${repo}${INSTANCE_SUFFIX}"
  sudo mkdir -p $TARGET
  cd "$TARGET"
  if [ ! -d "$TARGET/.git" ]; then
    sudo git clone "https://github.com/Quopt/$repo.git" .
  fi
  # force fetch in case of local changes (which will be removed !)
  sudo git fetch --all
  sudo git reset --hard origin/master
  sudo git pull origin master
  cd ..
  sudo chmod -R 777 "$TARGET"
done
cd /data/ITR-Docker

# Application config
# The template holds no password: application.cfg reads PG_PASSWORD from the environment of the
# API containers (see ITRStack.yml.base). Written with sudo because /data/ITR-data belongs to root.
envsubst '${INSTANCE_SUFFIX} ${DBPREFIX}' < /data/ITR-API$INSTANCE_SUFFIX/instance/application.cfg.template | sudo tee /data/ITR-data/instance$INSTANCE_SUFFIX/application.cfg > /dev/null

# .env file voor deze instantie
ENV_FILE=".env${INSTANCE_SUFFIX}"
sudo rm -f "$ENV_FILE"
sudo touch "$ENV_FILE"
sudo chmod 600 "$ENV_FILE"   # holds the passwords: readable for root only (docker compose runs with sudo)

# the passwords are written without tracing and without echoing them to the screen
set +x
echo "POSTGRES_PASSWORD=${PG_PASSWORD}" | sudo tee "$ENV_FILE" > /dev/null
echo "PG_PASSWORD=${PG_PASSWORD}" | sudo tee -a "$ENV_FILE" > /dev/null
# initial password of the Admin account; used only when the master database is created
echo "ITR_ADMIN_PASSWORD=${ITR_ADMIN_PASSWORD}" | sudo tee -a "$ENV_FILE" > /dev/null
echo "Passwords written to $ENV_FILE"
set -x
# multiwww.txt (older way to give more than one website name) replaces the names of $1, also for
# the certificates and the stack file. Until 2026-12 it was only written to the .env file, so the
# certificate request and nginx used the first name only.
if [ -f "multiwww.txt" ]; then
  export WWW="$(cat multiwww.txt)"
fi
echo "WWW=${WWW}" | sudo tee -a "$ENV_FILE"
echo "EMAIL=${EMAIL}" | sudo tee -a "$ENV_FILE"
echo "DBPREFIX=${DBPREFIX}" | sudo tee -a "$ENV_FILE"
echo "NGINX_HTTP_PORT=${NGINX_HTTP_PORT}" | sudo tee -a "$ENV_FILE"
echo "NGINX_HTTPS_PORT=${NGINX_HTTPS_PORT}" | sudo tee -a "$ENV_FILE"
echo "ITR_API_PORT=${API_PORT}" | sudo tee -a "$ENV_FILE"
echo "ITR_PUBLIC_API_PORT=${PUBLIC_API_PORT}" | sudo tee -a "$ENV_FILE"
echo "PG_PORT=${PG_PORT}" | sudo tee -a "$ENV_FILE"
# maximum number of PostgreSQL connections; export PG_MAX_CONNECTIONS before running this script to change it
echo "PG_MAX_CONNECTIONS=${PG_MAX_CONNECTIONS:-300}" | sudo tee -a "$ENV_FILE"
echo "INSTANCE_SUFFIX=${INSTANCE_SUFFIX}" | sudo tee -a "$ENV_FILE"
echo "NETWORK_NAME=${NETWORK_NAME}" | sudo tee -a "$ENV_FILE"
export ITR_API_PORT=$API_PORT
export ITR_PUBLIC_API_PORT=$PUBLIC_API_PORT

# Build containers
sudo chmod +x build.sh
sudo chmod +x cleanup.sh
sudo ./build.sh || fail "Building the containers (build.sh)"

# Certificaten indien nodig
if [ "$SSH_MODE" == "SSH" ]; then
  # On an existing installation the running nginx container holds the HTTP port, which the
  # certificate request needs. It is stopped here; docker compose below starts it again.
  sudo docker stop itr-nginx${INSTANCE_SUFFIX} 2>/dev/null || true
  sudo docker run -i --rm \
    -v /data/ITR-data/nginx/certificates:/etc/nginx/ssl:z \
    -v /data/ITR-webclient${INSTANCE_SUFFIX}/:/usr/share/nginx/html:z \
    -v /data/ITR-data/nginx/letsencrypt${INSTANCE_SUFFIX}:/etc/letsencrypt:z \
    -p ${NGINX_HTTP_PORT}:80 \
    -e "WWW=$WWW" -e "EMAIL=$EMAIL" \
    itr-nginx-container sh -c "/etc/certbot/buildNginx.sh FIRSTSTART"
fi

# A failed certificate request does not stop the installation: nginx then serves that name over
# HTTP only (see nginx/buildNginx.sh). It is reported at the end instead of a plain DONE!.
MISSING_CERTS=""
if [ "$SSH_MODE" == "SSH" ]; then
  for name in $WWW; do
    if ! sudo test -f "/data/ITR-data/nginx/certificates/$name/fullchain.pem"; then
      MISSING_CERTS="$MISSING_CERTS $name"
    fi
  done
fi

# Start containers met eigen netwerk en env file
# /data/ITR-Docker belongs to root (cloned with sudo), so remove and write the file with sudo
sudo rm -f ITRStack${INSTANCE_SUFFIX}.yml

# Only these variables are filled in. PG_PASSWORD and ITR_ADMIN_PASSWORD stay as references, so
# Docker Compose takes them from the .env file and no password ends up in the generated stack file.
envsubst '${INSTANCE_SUFFIX} ${NETWORK_NAME} ${NGINX_HTTP_PORT} ${NGINX_HTTPS_PORT} ${PG_PORT} ${WWW} ${EMAIL}' < ITRStack.yml.base | sudo tee ITRStack${INSTANCE_SUFFIX}.yml > /dev/null

sudo docker compose --env-file "$ENV_FILE" -f ITRStack${INSTANCE_SUFFIX}.yml up -d --force-recreate \
  || fail "Starting the containers (docker compose)"

set +x
if [ -n "$MISSING_CERTS" ]; then
  echo
  echo "WARNING: no certificate was obtained for:$MISSING_CERTS"
  echo "These names are served over HTTP only. Check that DNS points to this server and that port 80"
  echo "is reachable from the internet, then run this script again."
  echo
fi
echo "DONE! Stack $INSTANCE_NUMBER draait in netwerk $NETWORK_NAME."
echo "Please note that if you are using multiple networks/customers on a single server you will need to enable HAProxy. "
echo "The HAProxy files are in the folder haproxy (see haproxy/README.md)."
echo "Change the config file haproxy/HAProxy.cfg to your needs and run ./HAProxy.sh from that folder to start the ha proxy server."
echo "Enable traffic to HAProxy on used ports using haproxy/HAProxy_iptables.sh as inspiration. "
echo "(Not needed on a server hardened with server-hardening/harden-ubuntu.sh: it already allows local traffic and ports 80/443.)"
echo "After you have enabled HAProxy check the connection using curl and get the certificates" 
echo "Using docker exec -it itr-nginx0 sh"
echo "and then execeute ./builgNginx.sh FIRSTSTART"
echo "repeat this on each nginx container to get the certificate from lets encrypt" 
