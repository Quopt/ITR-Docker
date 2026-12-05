#!/bin/bash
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

cd
mount ~/stack

cd stack

export myhost=$(hostname)
export daynr=$(date "+%d")

mkdir $myhost || true
cd $myhost
mkdir $daynr || true
cd $daynr


echo rm -rf ~/stack/$myhost/$daynr/*
rm -rf ~/stack/$myhost/$daynr/*

mkdir database || true
mkdir certificates || true
mkdir -p instance/log || true
mkdir -p instance/media || true
mkdir -p instance/translations || true

cp /data/ITR-data/database/backup/* database
cp /data/ITR-data/instance/* instance
cp -R /data/ITR-data/instance/log/* instance/log
cp -R /data/ITR-data/instance/media/* instance/media
cp -R /data/ITR-data/instance/translations/* instance/translations
cp -R /data/ITR-data/nginx/certificates/* certificates

umount ~/stack
