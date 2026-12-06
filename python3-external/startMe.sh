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

# Python, Node.js, the system packages and the Python packages are part of the image (see
# Dockerfile), in the virtual environment /opt/venv. pip install still runs at every start: the
# public API can be updated with new code (installpublics/itr-public-api), and with it
# requirements.txt. When nothing changed this only checks the installed packages.
# (Until 2026-12 the virtual environment was .venv in the mounted code folder and was rebuilt at
# every start. A .venv folder left there by an older image is no longer used.)
cd /etc/ITR/Public-API
source /opt/venv/bin/activate
pip install -r requirements.txt
python3 application.py
