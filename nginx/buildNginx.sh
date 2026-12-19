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

# Reload nginx only when it runs. Until 2026-12 this script wrote 1 into /var/run/nginx.pid, so that
# 'nginx -s reload' never signalled a stale pid. But when the script ran while nginx was running (a
# configuration rebuild), the real pid was lost and every later reload, including the one in the
# certificate renewal deploy hook, went to pid 1 and was ignored (CHG-004 item 21).
reload_nginx() {
 if pgrep -x nginx > /dev/null; then
  nginx -s reload
 fi
}
cd /etc/certbot/
# acquire certificates
export WWWOLD=$WWW

# create required files
mkdir -p /usr/share/nginx/html/.well-known/acme-challenge
echo test > /usr/share/nginx/html/.well-known/acme-challenge/test

# build nginx production configuration
# A name without a certificate in /etc/nginx/ssl/<name>/ gets no HTTPS server block: nginx refuses
# to start when one certificate file is missing, which would take every name offline.
build_conf() {
 sed 's/${INSTANCE_SUFFIX}/'$INSTANCE_SUFFIX'/g' nginx.A > nginx.conf
 for value in $WWW
 do
  export WWWInstance=$value
  if [ -f "/etc/nginx/ssl/$value/fullchain.pem" ] && [ -f "/etc/nginx/ssl/$value/privkey.pem" ]; then
   sed 's/$WWWInstance/'$WWWInstance'/g' nginx.B >> nginx.conf
  else
   echo "No certificate in /etc/nginx/ssl/$value: HTTPS for $value is skipped"
  fi
 done
 echo } >> nginx.conf
}
export WWW=$WWWOLD
build_conf
cp nginx.conf /etc/nginx/nginx.conf

if [ "$1" == "FIRSTSTART" ]
then
 DOMAINLIST=""
 for value in $WWW
 do
  DOMAINLIST="-d $value"
  cp nginx.A2 nginx.conf.A2
  sed 's/$WWWInstance/'$value'/g' nginx.conf.A2 > /etc/nginx/nginx.conf
  cat /etc/nginx/nginx.conf
  nginx &
  nginx -s reload
  #certbot run --agree-tos -n --nginx $DOMAINLIST -m $EMAIL -v --force-renewal
  certbot certonly --webroot -w /usr/share/nginx/html -d "$value" --agree-tos -m "$EMAIL" -n
 done
 cp -rL /etc/letsencrypt/live/. /etc/nginx/ssl/.
 # the new certificates are there now: build the configuration again
 build_conf
fi

cp nginx.conf /etc/nginx/nginx.conf
reload_nginx
