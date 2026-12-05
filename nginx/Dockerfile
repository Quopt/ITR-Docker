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

FROM docker.io/nginx:alpine-perl

USER root

# check https://geko.cloud/en/nginx-letsencrypt-certbot-docker-alpine/
RUN apk update && apk add wget cifs-utils samba samba-common-tools supervisor apache2-utils openrc py-pip gcc musl-dev build-base openldap-dev
RUN apk add python3 python3-dev py3-pip build-base libressl-dev musl-dev libffi-dev rust cargo certbot certbot-nginx
#RUN pip3 install pip --upgrade # --break-system-packages
#RUN pip3 install certbot-nginx # --break-system-packages
RUN mkdir /etc/letsencrypt

RUN mkdir /etc/nginx/ssl
RUN chmod 666 /etc/nginx/ssl

WORKDIR /etc/certbot
COPY buildNginx.sh buildNginx.sh
COPY nginx.A nginx.A
COPY nginx.A2 nginx.A2
COPY nginx.B nginx.B
RUN chmod +x buildNginx.sh

RUN echo "0    0       *       *       0      /usr/bin/certbot renew --quiet > /etc/nginx/ssl/certbot.log" >> /etc/crontabs/root
RUN echo "10    0       *       *       0      cp -rL /etc/letsencrypt/live/. /etc/nginx/ssl/. && nginx -s reload > /etc/nginx/ssl/certbot.log" >> /etc/crontabs/root

COPY startMe.sh /tmp/startMe.sh
RUN chmod +x /tmp/startMe.sh

CMD ["sh","-c","/tmp/startMe.sh"]
