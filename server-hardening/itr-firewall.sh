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

# ITR host firewall. Developed for Ubuntu Server 26.04 LTS (see README.md).
#
# Installed by harden-ubuntu.sh as /usr/local/sbin/itr-firewall and run at boot
# by itr-firewall.service. Settings: /etc/itr/firewall.conf.
#
# Usage: itr-firewall [apply|close-postgres|status]
#   apply           (default) (re)build the rules from the settings file
#   close-postgres  remove all PostgreSQL access (PG_ALLOWED_IPS="") and apply
#   status          show the current ITR rules
#
# Rules are kept in two places:
#   - chain ITR-INPUT (jumped to from INPUT): traffic to the host itself (SSH, HAProxy, ...)
#   - chain DOCKER-USER: traffic to ports published by Docker containers.
#     Docker-published ports never pass INPUT, so they can only be filtered here.
# Docker's own chains (DOCKER, DOCKER-FORWARD, ...) are never touched.
# The rules are rebuilt on every run, so running this script twice is safe.

set -euo pipefail

CONF=${ITR_FIREWALL_CONF:-/etc/itr/firewall.conf}
ACTION=${1:-apply}

die() { printf 'itr-firewall: ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf 'itr-firewall: %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "run as root"
[ -r "$CONF" ] || die "settings file $CONF not found"
# shellcheck source=/dev/null
. "$CONF"

: "${SSH_PORT:?SSH_PORT is missing in $CONF}"
PUBLIC_TCP_PORTS=${PUBLIC_TCP_PORTS-"80 443"}
PG_PORTS=${PG_PORTS-"25432"}
PG_ALLOWED_IPS=${PG_ALLOWED_IPS-""}
ALLOW_PING=${ALLOW_PING:-yes}
EXT_IFS=${EXT_IFS:-auto}

is_v6() { [[ $1 == *:* ]]; }

external_interfaces() {
    if [ "$EXT_IFS" != "auto" ]; then
        printf '%s\n' $EXT_IFS
        return
    fi
    { ip -o -4 route show default; ip -o -6 route show default; } 2>/dev/null |
        awk '{for (i = 1; i < NF; i++) if ($i == "dev") print $(i + 1)}' | sort -u
}

# apply_family <iptables command> <yes|no: IPv6>
apply_family() {
    local ipt=$1 v6=$2 ip p ifc

    # --- traffic to the host itself
    $ipt -N ITR-INPUT 2>/dev/null || true
    $ipt -F ITR-INPUT
    $ipt -A ITR-INPUT -i lo -j ACCEPT
    $ipt -A ITR-INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    $ipt -A ITR-INPUT -m conntrack --ctstate INVALID -j DROP
    if [ "$v6" = yes ]; then
        # IPv6 does not work without ICMPv6 (neighbour discovery, router advertisements)
        $ipt -A ITR-INPUT -p ipv6-icmp -j ACCEPT
    elif [ "$ALLOW_PING" = yes ]; then
        $ipt -A ITR-INPUT -p icmp --icmp-type echo-request -j ACCEPT
    fi
    $ipt -A ITR-INPUT -p tcp --dport "$SSH_PORT" -j ACCEPT
    for p in $PUBLIC_TCP_PORTS; do
        $ipt -A ITR-INPUT -p tcp --dport "$p" -j ACCEPT
    done
    for ip in $PG_ALLOWED_IPS; do
        if is_v6 "$ip"; then [ "$v6" = yes ] || continue; else [ "$v6" = no ] || continue; fi
        for p in $PG_PORTS; do
            $ipt -A ITR-INPUT -p tcp -s "$ip" --dport "$p" -j ACCEPT
        done
    done
    $ipt -C INPUT -j ITR-INPUT 2>/dev/null || $ipt -A INPUT -j ITR-INPUT
    $ipt -P INPUT DROP
    $ipt -P FORWARD DROP

    # --- traffic to Docker-published ports
    if ! $ipt -n -L DOCKER-USER >/dev/null 2>&1; then
        note "$ipt: no DOCKER-USER chain (Docker not running, or not managing this IP version); skipped"
        return
    fi
    $ipt -F DOCKER-USER
    $ipt -A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
    for ifc in $IFS_LIST; do
        # --ctorigdstport matches the port on the host (before Docker's DNAT to the container port)
        for p in $PUBLIC_TCP_PORTS; do
            $ipt -A DOCKER-USER -i "$ifc" -p tcp -m conntrack --ctorigdstport "$p" --ctdir ORIGINAL -j RETURN
        done
        for ip in $PG_ALLOWED_IPS; do
            if is_v6 "$ip"; then [ "$v6" = yes ] || continue; else [ "$v6" = no ] || continue; fi
            for p in $PG_PORTS; do
                $ipt -A DOCKER-USER -i "$ifc" -p tcp -s "$ip" -m conntrack --ctorigdstport "$p" --ctdir ORIGINAL -j RETURN
            done
        done
        $ipt -A DOCKER-USER -i "$ifc" -j DROP
    done
    $ipt -A DOCKER-USER -j RETURN
}

show_family() {
    local ipt=$1
    echo "### $ipt ITR-INPUT"
    $ipt -S ITR-INPUT 2>/dev/null || echo "(not present)"
    echo "### $ipt DOCKER-USER"
    $ipt -S DOCKER-USER 2>/dev/null || echo "(not present)"
}

ipv6_available() { [ -e /proc/net/if_inet6 ] && command -v ip6tables >/dev/null; }

case "$ACTION" in
    apply)
        IFS_LIST=$(external_interfaces | tr '\n' ' ')
        [ -n "${IFS_LIST// /}" ] || die "no external interface found; set EXT_IFS in $CONF"
        apply_family "iptables -w" no
        if ipv6_available; then apply_family "ip6tables -w" yes; else note "IPv6 not available; skipped"; fi
        note "rules applied (external interfaces: $IFS_LIST)"
        ;;
    close-postgres)
        sed -i 's/^PG_ALLOWED_IPS=.*/PG_ALLOWED_IPS=""/' "$CONF"
        note "PostgreSQL access removed from $CONF"
        exec "$0" apply
        ;;
    status)
        show_family iptables
        if ipv6_available; then show_family ip6tables; fi
        ;;
    *)
        die "unknown action '$ACTION' (use apply, close-postgres or status)"
        ;;
esac
