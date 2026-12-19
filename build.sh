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

# The images are always built from scratch (--pull --no-cache): the system packages are
# installed and patched at build time, so a cached build layer would keep old packages.
# Run prepareITR.sh again (with NOSSH) or this script to install the latest patches.
# stop at the first image that fails to build, so prepareITR.sh can report it (CHG-004 item 2)
set -e
BUILD="sudo docker build --pull --no-cache"
cd postgres
$BUILD -t itr-postgres-container .
cd ..
cd nginx
$BUILD -t itr-nginx-container .
cd ..
cd python3-external
$BUILD -t itr-external-api-container .
cd ..
cd python3-internal
$BUILD -t itr-internal-api-container .
cd ..
