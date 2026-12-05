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

echo 1 > /var/run/nginx.pid
cd /etc/certbot/
# acquire certificates
export WWWOLD=$WWW

# create required files
mkdir -p /usr/share/nginx/html/.well-known/acme-challenge
echo test > /usr/share/nginx/html/.well-known/acme-challenge/test

# build nginx production configuration
export WWW=$WWWOLD
sed 's/${INSTANCE_SUFFIX}/'$INSTANCE_SUFFIX'/g' nginx.A > nginx.conf
for value in $WWW
do
 export WWWInstance=$value
 sed 's/$WWWInstance/'$WWWInstance'/g' nginx.B >> nginx.conf
done
echo } >> nginx.conf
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
fi

cp nginx.conf /etc/nginx/nginx.conf
nginx -s reload
