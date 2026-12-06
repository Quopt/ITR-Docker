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

# Public ITR API (ITR-Public-API). Same base as the internal API: Ubuntu 26.04, pinned.
# Python (3.14), Node.js (22) and npm come from Ubuntu itself: no PPAs, no nodesource script and
# no npm self-upgrade. Node.js runs the scoring of the public API (NodeJS/score_test.js).
# System packages are installed here, at build time. Patch them by rebuilding the image.
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get -y upgrade && \
    apt-get install -y --no-install-recommends tzdata ca-certificates && \
    apt-get install -y python3 python3-venv python3-dev python3-pip build-essential libpq-dev libssl-dev libffi-dev git vim wget curl zip nodejs npm && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /etc/ITR
COPY package.json .
ENV NPM_CONFIG_LOGLEVEL=error
ENV NPM_CONFIG_FUND=false
ENV NPM_CONFIG_AUDIT=false
RUN npm install && npm cache clean --force

# Python packages are installed at build time too, in a virtual environment outside the mounted code
# folder, so a container starts in seconds instead of minutes (psycopg2 and cffi are built from
# source). requirements.txt is taken from the same branch that prepareITR.sh deploys. startMe.sh
# still runs pip install at every start: that is quick when nothing changed, and it picks up a
# requirements.txt that was updated later (installpublics/itr-public-api).
ADD https://raw.githubusercontent.com/Quopt/ITR-Public-API/master/requirements.txt /opt/itr/requirements.txt
RUN python3 -m venv /opt/venv &&     /opt/venv/bin/pip install --no-cache-dir --upgrade pip &&     /opt/venv/bin/pip install --no-cache-dir -r /opt/itr/requirements.txt

COPY startMe.sh .
RUN chmod 755 startMe.sh
ENTRYPOINT ["bash","-c","/etc/ITR/startMe.sh"]
