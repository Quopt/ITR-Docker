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

# Only what nginx and Let's Encrypt need: certbot (webroot, see buildNginx.sh) and its nginx plugin
# (renewal configurations made before 2026-11 used it). The perl module comes with the base image.
# Removed 2026-12-06 because nothing used them: samba, cifs-utils, supervisor, openrc,
# apache2-utils, compilers (gcc, build-base, rust, cargo) and development headers.
RUN apk update && apk upgrade && apk add --no-cache certbot certbot-nginx
RUN mkdir /etc/letsencrypt

RUN mkdir /etc/nginx/ssl
RUN chmod 666 /etc/nginx/ssl

WORKDIR /etc/certbot
COPY buildNginx.sh buildNginx.sh
COPY nginx.A nginx.A
COPY nginx.A2 nginx.A2
COPY nginx.B nginx.B
RUN chmod +x buildNginx.sh

# Certificate renewal. crond is started by startMe.sh. certbot renew only renews a certificate that
# expires within 30 days; the deploy hook copies a renewed certificate to /etc/nginx/ssl (where
# nginx.B reads it) and reloads nginx. /etc/letsencrypt must be a mounted folder (see
# ITRStack.yml.base): it holds the account, the renewal settings and the certificates.
# Until 2026-12 two weekly jobs did this, but crond was never started, so nothing was renewed.
RUN echo "0    3       *       *       *      /usr/bin/certbot renew --quiet --deploy-hook 'cp -rL /etc/letsencrypt/live/. /etc/nginx/ssl/. && nginx -s reload' >> /etc/nginx/ssl/certbot.log 2>&1" >> /etc/crontabs/root

COPY startMe.sh /tmp/startMe.sh
RUN chmod +x /tmp/startMe.sh

CMD ["sh","-c","/tmp/startMe.sh"]
