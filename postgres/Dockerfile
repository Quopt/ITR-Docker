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

FROM postgres:18

RUN apt-get update && apt-get upgrade -y
RUN apt-get install -y postgresql-18-cron cron zip

COPY startMe.sh /tmp/startMe.sh
# Not used: PostgreSQL reads the postgresql.conf in its data folder; startMe.sh sets max_connections.
# Kept for reference (CHG-004 item 16b). Do not activate as is: its values (1000 connections, work_mem 64MB)
# do not fit a small server, and it may hold parameters an older PostgreSQL version had.
COPY postgresql.conf /tmp/postgresql.conf
RUN chmod +x /tmp/startMe.sh

USER root
CMD ["sh","-c","./tmp/startMe.sh"]
