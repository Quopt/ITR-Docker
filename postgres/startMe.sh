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

echo Setting rights ....
set -x

echo Starting PostGreSQL ....
date
cd /usr/local/bin

# create the postgresql.conf file with the proper configuration for internal network usage
if [ ! -f /tmp/password ]; then
  echo Creating database and connection permission files ...
  if [ -z "$PG_PASSWORD" ]; then
    echo PG$(date -I) > /tmp/password
    export pwd=$(echo PG$(date -I))
    echo Created password for user postgres =
    cat /tmp/password
    export POSTGRES_PASSWORD=$pwd
  else
    export pwd=$PG_PASSWORD
    echo $PG_PASSWORD > /tmp/password
  fi
fi

# make sure everybody can access the backup. The docker host might break in which case these files are as readable as possible.
chmod -R 777 /var/lib/postgresql/backup || true
mkdir -p /backup
chmod -R 777 /backup || true
# setup the data folder rights
chmod -R 777 /var/lib/postgresql/18/docker || true
chmod -R 0750 /var/lib/postgresql/18/docker
chown -R postgres /var/lib/postgresql/18/docker

# check if this is the first run and then init the db
if [ ! -f /var/lib/postgresql/18/docker/pg_hba.conf ]; then
  su -c "/usr/lib/postgresql/18/bin/initdb -D /var/lib/postgresql/18/docker -U postgres --pwfile=/tmp/password" postgres
fi

# setup network access for postgresql
echo "# TYPE  DATABASE        USER            ADDRESS                 METHOD" > /var/lib/postgresql/18/docker/pg_hba.conf
echo "# access for all with an encrypted password" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    all             all             0.0.0.0/0               scram-sha-256 " >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# local is for Unix domain socket connections only" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "local   all             all                                     trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# IPv4 local connections:" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    all             all             127.0.0.1/32            trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# IPv6 local connections:" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    all             all             ::1/128                 trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# Allow replication connections from localhost, by a user with the" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# replication privilege." >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "local   replication     all                                     trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    replication     all             127.0.0.1/32            trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    replication     all             ::1/128                 trust" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "# TYPE DATABASE USER CIDR-ADDRESS  METHOD" >> /var/lib/postgresql/18/docker/pg_hba.conf
echo "host    all             all             0.0.0.0/0               md5" >> /var/lib/postgresql/18/docker/pg_hba.conf

# Scheduled database maintenance: backup of all databases at 2 AM, vacuum at 3 AM, reindex at 4 AM
# (container time, UTC). mountAndBackup.sh on the host copies /backup (database/backup on the host) to the
# backup disk. Until 2026-12 these jobs never ran (CHG-004 item 25): no cron daemon was started, the lines had
# no user field (required in /etc/cron.d) and a check that never matched appended them again at every start.
# The file is now written fresh at every start and cron is started below.
mkdir -p /etc/cron.d
echo Scheduling db maintenance : backup of all databases at 2 AM, vacuum at 3 AM, reindex at 4 AM
cat > /etc/cron.d/root <<'CRONEOF'
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
0 2 * * * root /usr/lib/postgresql/18/bin/pg_dumpall --disable-triggers -U postgres > /backup/full-daily-backup.sql && zip /backup/full-daily-backup.zip /backup/full-daily-backup.sql && rm /backup/full-daily-backup.sql
0 3 * * * root /usr/lib/postgresql/18/bin/vacuumdb -z -U postgres -a
0 4 * * * root /usr/lib/postgresql/18/bin/reindexdb -U postgres -a
CRONEOF
chmod 644 /etc/cron.d/root
# the cron daemon runs in the background next to PostgreSQL
cron

# start postgres as main docker process. If postgres crashes the container will automatically restart
cd /usr/lib/postgresql/18
cd bin
# max_connections comes from PG_MAX_CONNECTIONS (.env, default 300). PostgreSQL reads the postgresql.conf
# that initdb wrote into the data folder; its default of 100 connections was too low for two APIs with a
# connection pool per database (CHG-004 item 16b). The value must be a number.
case "$PG_MAX_CONNECTIONS" in
  ''|*[!0-9]*) PG_MAX_CONNECTIONS=300 ;;
esac
echo "Starting PostgreSQL with max_connections=$PG_MAX_CONNECTIONS"
echo "postgres -c max_connections=$PG_MAX_CONNECTIONS" | su postgres -p
