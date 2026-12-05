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

# Temporary outside access to PostgreSQL, for maintenance only.
# Developed for Ubuntu Server 26.04 LTS (see README.md).
#
# Installed by harden-ubuntu.sh as /usr/local/sbin/itr-postgres-access.
# PostgreSQL is closed by default; itr-firewall never opens it. This script adds
# rules to the chain ITR-PG that itr-firewall creates, and closes them again:
#   - automatically after the chosen number of minutes (default 60),
#   - with 'itr-postgres-access close',
#   - and on every 'itr-firewall apply': at boot and whenever Docker restarts.
# The rules are never saved.
#
# Usage:
#   itr-postgres-access open <your IP address> [minutes] [port ...]
#       minutes: 1 to 1440, default 60. ports: default 25432 (instance n: 25432 + n).
#   itr-postgres-access close
#   itr-postgres-access status
#
# Remember the network firewall of your hosting provider as well.

set -euo pipefail

TIMER_UNIT=itr-postgres-autoclose
DEFAULT_MINUTES=60
DEFAULT_PORT=25432

die() { printf 'itr-postgres-access: ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf 'itr-postgres-access: %s\n' "$*"; }
usage() { sed -n '/^# Usage:/,/^# Remember/p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root (sudo)"
ACTION=${1:-}

ipv6_available() { [ -e /proc/net/if_inet6 ] && command -v ip6tables >/dev/null; }

stop_timer() {
    systemctl stop "$TIMER_UNIT.timer" 2>/dev/null || true
    systemctl reset-failed "$TIMER_UNIT.timer" "$TIMER_UNIT.service" 2>/dev/null || true
}

close_all() {
    iptables -w -F ITR-PG 2>/dev/null || true
    if ipv6_available; then ip6tables -w -F ITR-PG 2>/dev/null || true; fi
}

case "$ACTION" in
    open)
        ip=${2:-}
        [ -n "$ip" ] || usage
        minutes=${3:-$DEFAULT_MINUTES}
        shift $(( $# < 3 ? $# : 3 ))
        ports=${*:-$DEFAULT_PORT}
        [[ $minutes =~ ^[0-9]+$ ]] && [ "$minutes" -ge 1 ] && [ "$minutes" -le 1440 ] || die "minutes must be between 1 and 1440"
        for p in $ports; do [[ $p =~ ^[0-9]+$ ]] || die "invalid port: $p"; done
        if [[ $ip == *:* ]]; then
            ipv6_available || die "IPv6 is not available on this server"
            ipt="ip6tables -w"
            [[ $ip =~ ^[0-9A-Fa-f:]+(/[0-9]{1,3})?$ ]] || die "invalid IPv6 address: $ip"
        else
            ipt="iptables -w"
            [[ $ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}(/[0-9]{1,2})?$ ]] || die "invalid IPv4 address: $ip"
        fi
        [[ $ip == 0.0.0.0* || $ip == ::/0 || $ip == */0 ]] && die "opening PostgreSQL to the whole internet is not allowed"
        $ipt -n -L ITR-PG >/dev/null 2>&1 || die "chain ITR-PG not found; run 'sudo itr-firewall' first"
        for p in $ports; do
            rule=(-s "$ip" -p tcp -m conntrack --ctorigdstport "$p" --ctdir ORIGINAL -j ACCEPT)
            $ipt -C ITR-PG "${rule[@]}" 2>/dev/null || $ipt -A ITR-PG "${rule[@]}"
        done
        stop_timer
        systemd-run --quiet --collect --unit="$TIMER_UNIT" --on-active="${minutes}min" \
            "$(readlink -f "$0")" close
        note "PostgreSQL port(s) $ports open for $ip for $minutes minutes."
        note "Close it earlier with: sudo itr-postgres-access close"
        note "Remember the network firewall of your hosting provider as well."
        ;;
    close)
        close_all
        stop_timer
        note "PostgreSQL access closed."
        ;;
    status)
        echo "### iptables ITR-PG"
        iptables -w -S ITR-PG 2>/dev/null || echo "(not present)"
        if ipv6_available; then
            echo "### ip6tables ITR-PG"
            ip6tables -w -S ITR-PG 2>/dev/null || echo "(not present)"
        fi
        echo "### automatic close"
        systemctl list-timers --all "$TIMER_UNIT.timer" --no-pager 2>/dev/null || true
        ;;
    *)
        usage
        ;;
esac
