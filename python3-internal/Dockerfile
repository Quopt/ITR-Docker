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

# Internal ITR API (ITR-API). Same Ubuntu release as the tested host (Ubuntu Server 26.04 LTS),
# pinned so the base does not change with a new Ubuntu release. Python (3.14) and Node.js (22)
# come from Ubuntu itself: no PPAs, no third-party install scripts.
# System packages are installed here, at build time. Patch them by rebuilding the image.
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive
WORKDIR /etc/ITR

RUN apt-get update && \
    apt-get -y upgrade && \
    apt-get install -y --no-install-recommends tzdata ca-certificates && \
    apt-get install -y python3 python3-venv python3-dev python3-pip build-essential libpq-dev libssl-dev libffi-dev git vim wget nodejs && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

COPY startMe.sh .
RUN chmod 755 startMe.sh
ENTRYPOINT ["bash","-c","/etc/ITR/startMe.sh"]
