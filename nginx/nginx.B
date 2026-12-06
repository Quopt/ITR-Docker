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


   server {
    client_max_body_size 20M;
    listen 443 ssl;
    listen [::]:443 ssl;
    # HTTP/2: a browser fetches all web client files over one connection (needs nginx 1.25.1 or later)
    http2 on;

    ssl_certificate      /etc/nginx/ssl/$WWWInstance/fullchain.pem;
    ssl_certificate_key  /etc/nginx/ssl/$WWWInstance/privkey.pem;

    root /usr/share/nginx/html/;
    server_name $WWWInstance;

    location ~ /\.git {
      deny all;
    }

    location ~ ^(\/api).* {
      proxy_pass http://backend-itr-api;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
      proxy_set_header X-Forwarded-Host  $host;
      proxy_set_header X-Forwarded-Port  $server_port;
      proxy_http_version 1.1;
      proxy_set_header Connection "";
    }

    location ~ ^(\/externalapi).* {
      proxy_pass http://backend-itr-api-public;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
      proxy_set_header X-Forwarded-Host  $host;
      proxy_set_header X-Forwarded-Port  $server_port;
      proxy_http_version 1.1;
      proxy_set_header Connection "";
    }

    location ~ ^(?!\/api|\/externalapi).* {
      try_files $uri $uri_lowercase /default.htm =404;
      expires 15m;
      add_header Cache-Control "public, no-transform";
    }
  }
