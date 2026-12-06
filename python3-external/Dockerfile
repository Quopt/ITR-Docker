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

FROM docker.io/ubuntu:noble

RUN apt-get update && \
    apt-get -y upgrade && \
    apt-get install -y --no-install-recommends tzdata && \
    apt-get install -y firefox build-essential libssl-dev libffi-dev libpq-dev vim git wget xvfb libpq-dev zip curl unixodbc unixodbc-dev postgresql
RUN apt-get install -y python3 python3-dev python3-venv python3-pip python3-setuptools python3-dev python3-venv cargo libpython3-dev
RUN pip3 install -U selenium --break-system-packages && \
    pip3 install -U pyvirtualdisplay --break-system-packages && \
    apt-get install -y python3-bs4

RUN apt-get install -y software-properties-common
RUN add-apt-repository ppa:deadsnakes/ppa -y
RUN apt-get update
RUN apt-get install -y \
       python3.11 \
       python3.11-dev \
       python3.11-venv \
       python3.11-distutils \
       libpython3.11-dev

RUN mkdir -p /opt/geckodriver && \
    cd /opt/geckodriver && \
    wget https://github.com/mozilla/geckodriver/releases/download/v0.36.0/geckodriver-v0.36.0-linux64.tar.gz && \
    tar -xzf geckodriver-v0.36.0-linux64.tar.gz && \
    chmod +x geckodriver && \
    rm geckodriver-v0.36.0-linux64.tar.gz

ENV PATH="/opt/geckodriver:${PATH}"

RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - && \
    apt-get install -y nodejs
RUN apt-get clean && rm -rf /var/lib/apt/lists/*

ENV PATH="/opt/geckodriver:${PATH}"

WORKDIR /etc/ITR
COPY package.json .
# install regular NPM
ENV NPM_CONFIG_LOGLEVEL=error
ENV NPM_CONFIG_FUND=false
ENV NPM_CONFIG_AUDIT=false
RUN npm cache clean --force
# npm 11 and later need Node.js 22 or newer; this image uses Node.js 20 (nodesource setup_20.x).
# Changing the Node.js version touches scoring (score_test.js) and needs a regression test first.
RUN npm install -g npm@10
RUN npm install

COPY startMe.sh .
RUN chmod 777 startMe.sh && chmod +X startMe.sh

ENTRYPOINT ["bash","-c","/etc/ITR/startMe.sh"]
