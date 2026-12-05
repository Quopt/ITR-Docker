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

# run in either bash or sh
# this script demonstrates a way to start the ITR with docker
# this script takes the following parameters in this specific order
# $1 Name of the website
# $2 Your mail address
# $3 The DB password
# $4 SSH or NOSSH (case sensitive)

# Set the following variables
export WWW=$1
export EMAIL=$2
export PG_PASSWORD=$3

if [ "$WWW" == "" -o "$EMAIL" == "" ] ; then
        echo Please supply the following parameters in the following order
        echo $1 Name of the website
        echo $2 Your mail address
        echo $3 The DB password
        echo $4 SSH or SSHPRIVATE or NOSSH. SSH tries to fetch a new certificatie for the name of the website
        echo Parameter 3 and 4 should only be entered when the server is installed for the first time
        echo Example
        echo './prepareITR.sh training.testdimensions.com info@testdimensionss.com change-me-example-password SSH'
        echo
        echo If you want the server to list to multiple DNS names then create a file multiwww.txt
        echo 'Example for filling (all on one line): itr.mydomain.com itr2.mydomain.com itr3.mydomain.com'
        exit
fi
set -x

# the following variable can be changed but that is optional
export DBPREFIX=ITR

# Install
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
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo docker run hello-world


cd /
sudo mkdir data | true
sudo chmod 777 data | true
cd /data
# the following folder will hold all state information for the ITR
# in case of multiple servers this setup needs to be reconsidered
sudo mkdir ITR-data | true
sudo chmod 777 ITR-data | true
sudo mkdir ITR-data/instance | true
sudo mkdir ITR-data/instance/media | true
sudo mkdir -p ITR-data/instance/log/internal | true
sudo mkdir -p ITR-data/instance/log/external | true
sudo mkdir ITR-data/instance/translations | true
sudo mkdir ITR-data/instance/cache | true
sudo mkdir -p ITR-data/database/data | true
sudo mkdir -p ITR-data/database/backup | true
sudo mkdir -p ITR-data/nginx/certificates | true
# get the latest source code from github
sudo git clone https://github.com/Quopt/ITR-webclient.git
sudo git clone https://github.com/Quopt/ITR-public-API.git
sudo git clone https://github.com/Quopt/ITR-API.git
sudo git clone https://github.com/Quopt/ITR-Docker.git

cd ITR-webclient
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..
sudo chmod -R 777 ITR-webclient/
cd ITR-public-API
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..
cd ITR-API
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..
cd ITR-Docker
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..
cd ITR-API
sudo git fetch --all
sudo git reset --hard origin/master
sudo git pull origin master
cd ..

sudo rm ITR-Docker/python3-internal/requirements.txt | true
sudo rm ITR-Docker/python3-external/requirements.txt | true
sudo cp ITR-API/requirements.txt ITR-Docker/python3-internal/.
sudo cp ITR-API/requirements.txt ITR-Docker/python3-external/.

# change the application configuration file
sudo touch /data/ITR-data/instance/application.cfg
envsubst < /data/ITR-API/instance/application.cfg.template > /data/ITR-data/instance/application.cfg

if [ "$4" == "SSH" -o "$4" == "SSHPRIVATE" ]; then
 sed 's/$WWW/'$WWW'/g' /data/ITR-Docker/nginx/nginx.conf.template.public > /data/ITR-Docker/nginx/nginx.conf
fi

# prepare for docker start
cd /data/ITR-Docker
sudo rm .env
sudo touch .env
sudo chmod 666 .env
sudo echo POSTGRES_PASSWORD=${PG_PASSWORD} > .env
sudo echo PG_PASSWORD=${PG_PASSWORD} >> .env
if [ -f "multiwww.txt" ]
then
 echo Multiple www listening addresses found
 sudo echo WWW=$(cat multiwww.txt) >> .env
else
 sudo echo WWW=${WWW} >> .env
fi
sudo echo EMAIL=${EMAIL} >> .env
sudo echo DBPREFIX=${DBPREFIX} >> .env

# build whatever containers are necessary
sudo chmod +x build.sh
sudo ./build.sh

# install certificates
if [ "$4" == "SSH" ]; then
 echo -------------------
 echo INSTALL CERTIFICATE
 echo -------------------
 sudo docker run -i --rm -v /data/ITR-data/nginx/certificates:/etc/nginx/ssl:z -v /data/ITR-webclient/:/usr/share/nginx/html:z -v /data/ITR-data/nginx/certbot:/etc/letsencrypt/live:z -p 80:80 -e WWW=$WWW -e EMAIL=$EMAIL itr-nginx-container sh -c "/etc/certbot/buildNginx.sh FIRSTSTART"
fi

# The following docker containers will be started
# itr-nginx - hosts the static website and does SSL offloading
# itr-api - the api for the web application
# itr-public-api - the external api for other users
# itr-postgresql - the database for the ITR
sudo apt install -y docker-compose
sudo docker compose -f ITRStack.yml up -d --force-recreate

sleep 60 

echo DONE! Wait for the docker containers to start and install
echo Use for monitoring
echo  sudo docker logs -f itr-api
