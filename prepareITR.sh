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

# Usage: ./prepareITR.sh <WWW> <EMAIL> <PG_PASSWORD> <SSH/NOSSH> <DBPREFIX> [instance_number]

export WWW=$1
export EMAIL=$2
export PG_PASSWORD=$3
export SSH_MODE=$4
export DBPREFIX=${5:-ITR}
export INSTANCE_NUMBER=${6:-}

if [ -z "$WWW" ] || [ -z "$EMAIL" ] || [ -z "$PG_PASSWORD" ] || [ -z "$DBPREFIX" ]; then
    echo "Usage: $0 <WWW> <EMAIL> <PG_PASSWORD> <SSH/NOSSH> <DBPREFIX> [instance_number]"
	echo Please supply the following parameters in the following order
	echo $1 Name of the website
	echo $2 Your mail address
	echo $3 The DB password
	echo $4 SSH or NOSSH. SSH tries to fetch a new certificatie for the name of the website. NO SSH skips that. 
	echo $5 Database prefix to use. Usually ITR. 
	echo $6 Instance number. If you want to run multiple customers on a single server specify the customer number. Use 1 for the first instance.
	echo Example
	echo './prepareITR.sh training.testdimensions.com info@testdimensionss.com change-me-example-password SSH ITR 1'
	echo
	echo If you want the server to list to multiple DNS names then create a file multiwww.txt
	echo 'Example for filling (all on one line): itr.mydomain.com itr2.mydomain.com itr3.mydomain.com'  
    exit 1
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
sudo mkdir -p /data/ITR-data/nginx/certbot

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
sudo touch /data/ITR-data/instance$INSTANCE_SUFFIX/application.cfg
envsubst < /data/ITR-API$INSTANCE_SUFFIX/instance/application.cfg.template > /data/ITR-data/instance$INSTANCE_SUFFIX/application.cfg

# .env file voor deze instantie
ENV_FILE=".env${INSTANCE_SUFFIX}"
sudo rm -f "$ENV_FILE"
sudo touch "$ENV_FILE"
sudo chmod 666 "$ENV_FILE"

echo "POSTGRES_PASSWORD=${PG_PASSWORD}" | sudo tee "$ENV_FILE"
echo "PG_PASSWORD=${PG_PASSWORD}" | sudo tee -a "$ENV_FILE"
if [ -f "multiwww.txt" ]; then
  echo "WWW=$(cat multiwww.txt)" | sudo tee -a "$ENV_FILE"
else
  echo "WWW=${WWW}" | sudo tee -a "$ENV_FILE"
fi
echo "EMAIL=${EMAIL}" | sudo tee -a "$ENV_FILE"
echo "DBPREFIX=${DBPREFIX}" | sudo tee -a "$ENV_FILE"
echo "NGINX_HTTP_PORT=${NGINX_HTTP_PORT}" | sudo tee -a "$ENV_FILE"
echo "NGINX_HTTPS_PORT=${NGINX_HTTPS_PORT}" | sudo tee -a "$ENV_FILE"
echo "ITR_API_PORT=${API_PORT}" | sudo tee -a "$ENV_FILE"
echo "ITR_PUBLIC_API_PORT=${PUBLIC_API_PORT}" | sudo tee -a "$ENV_FILE"
echo "PG_PORT=${PG_PORT}" | sudo tee -a "$ENV_FILE"
echo "INSTANCE_SUFFIX=${INSTANCE_SUFFIX}" | sudo tee -a "$ENV_FILE"
echo "NETWORK_NAME=${NETWORK_NAME}" | sudo tee -a "$ENV_FILE"
export ITR_API_PORT=$API_PORT
export ITR_PUBLIC_API_PORT=$PUBLIC_API_PORT

# Build containers
sudo chmod +x build.sh
sudo chmod +x cleanup.sh
sudo ./build.sh

# Certificaten indien nodig
if [ "$SSH_MODE" == "SSH" ]; then
  sudo docker run -i --rm \
    -v /data/ITR-data/nginx/certificates:/etc/nginx/ssl:z \
    -v /data/ITR-webclient/:/usr/share/nginx/html:z \
    -v /data/ITR-data/nginx/certbot:/etc/letsencrypt/live:z \
    -p ${NGINX_HTTP_PORT}:80 \
    -e WWW=$WWW -e EMAIL=$EMAIL \
    itr-nginx-container sh -c "/etc/certbot/buildNginx.sh FIRSTSTART"
fi

# Start containers met eigen netwerk en env file
rm -f ITRStack${INSTANCE_SUFFIX}.yml
#cp ITRStack.yml.base ITRStack${INSTANCE_SUFFIX}.yml
#echo 'networks:' >>  ITRStack${INSTANCE_SUFFIX}.yml
#echo "  ${NETWORK_NAME}:" >> ITRStack${INSTANCE_SUFFIX}.yml
#echo '    driver: bridge'  >> ITRStack${INSTANCE_SUFFIX}.yml

envsubst < ITRStack.yml.base > ITRStack${INSTANCE_SUFFIX}.yml

sudo docker compose --env-file "$ENV_FILE" -f ITRStack${INSTANCE_SUFFIX}.yml up -d --force-recreate

set +x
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
