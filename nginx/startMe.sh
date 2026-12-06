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

cd /etc/certbot/
# cron runs the certificate renewal (see Dockerfile); busybox crond puts itself in the background
crond -l 8
while sleep 10
do
  cd /etc/certbot
  export test=$(pgrep nginx)
  if [[ -z "$test" ]]; then
    ./buildNginx.sh
    nginx
  fi
done
