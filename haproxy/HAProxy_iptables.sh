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

sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 81 -j ACCEPT
sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 82 -j ACCEPT
sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 444 -j ACCEPT
sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 445 -j ACCEPT
sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 25433 -j ACCEPT
sudo iptables -A INPUT -p tcp -s 127.0.0.1 --dport 25434 -j ACCEPT
sudo netfilter-persistent save
sudo netfilter-persistent reload


# for postgresql if required (DO NOT USE ON THE INTERNET !)
#sudo iptables -A INPUT -p tcp -s <LIMIT TO IP> --dport 5432 -j ACCEPT
#sudo iptables -A INPUT -p tcp -s <LIMIT TO IP> --dport 5432 -j ACCEPT
