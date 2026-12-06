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

# Python and the system packages are part of the image (see Dockerfile). Only the Python packages
# are installed at start: the API can update its own code (installpublics/itr-api), and with it
# requirements.txt.
cd /etc/ITR/API

# The virtual environment lives in the mounted code folder. Recreate it when it was made with
# another Python version (for example 3.11 from an older image).
if [ "$(.venv/bin/python3 --version 2>/dev/null)" != "$(python3 --version)" ]; then
    rm -rf .venv
    python3 -m venv .venv
fi
source .venv/bin/activate
pip install -r requirements.txt
python application.py
