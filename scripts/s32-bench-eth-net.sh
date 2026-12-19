#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Give the bench host's Ethernet port to the S32Z board the island's address
# on the board's LAN, so the host can reach the island's NETC ETH0 port.
#
# The island image (board asi-s32z270-rtd) runs no DHCP client: its network
# file (controller_bringup/freertos/net-s32z2.toml) fixes the board at
# 192.168.0.105/24 and the bench host -- the Autoware side, the DDS peer and
# the SNTP server -- at 192.168.0.101. This script adds one NetworkManager
# profile bound to the host port cabled to the board's ETH0 (J53, "GMAC0 1GE"
# on the S32Z280-400EVB daughtercard) with that static host address. It never
# sets a default route or DNS, so the host's other traffic is untouched.
#
# Usage:
#   scripts/s32-bench-eth-net.sh            # create or update the profile, bring it up, ping the board
#   scripts/s32-bench-eth-net.sh --status   # show the interface, profile and address
#   scripts/s32-bench-eth-net.sh --down     # take the profile down
#   scripts/s32-bench-eth-net.sh --remove   # delete the profile
#
# The interface is the one USB Ethernet adapter plugged in (the S32 Debug
# Probe's own USB network link is skipped). Override with IFACE=<name>, and the
# addresses with HOST_ADDR=<a.b.c.d/nn> and BOARD_ADDR=<a.b.c.d>.
# Changing a system profile needs NetworkManager's settings.modify.system
# permission; when it is not plainly granted the script runs nmcli through
# sudo, which asks in the terminal.

set -euo pipefail

CON_NAME="${CON_NAME:-s32z-bench}"
HOST_ADDR="${HOST_ADDR:-192.168.0.101/24}"
BOARD_ADDR="${BOARD_ADDR:-192.168.0.105}"
# The S32 Debug Probe's USB network link: never this profile's port.
PROBE_VID="15a2"

# The single USB-attached Ethernet interface that is not the probe's.
find_iface() {
    local dev vid found=()
    for dev in /sys/class/net/*; do
        [ -e "$dev/device" ] || continue
        [ -d "$dev/wireless" ] && continue
        vid="$(cat "$dev/device/../idVendor" 2>/dev/null || true)"
        [ -n "$vid" ] || continue # not on USB
        [ "$vid" = "$PROBE_VID" ] && continue
        found+=("$(basename "$dev")")
    done
    if [ "${#found[@]}" -eq 1 ]; then
        echo "${found[0]}"
        return 0
    fi
    if [ "${#found[@]}" -gt 1 ]; then
        echo "error: several USB Ethernet interfaces (${found[*]}); pick one with IFACE=<name>." >&2
    fi
    return 1
}

NMCLI=(nmcli)

need_nmcli() {
    command -v nmcli >/dev/null 2>&1 || {
        echo "error: nmcli not found (NetworkManager is required)" >&2
        exit 1
    }
}

# nmcli itself when this login may change system profiles, else via sudo.
pick_nmcli() {
    if nmcli -t general permissions 2>/dev/null |
        grep -qx 'org.freedesktop.NetworkManager.settings.modify.system:yes'; then
        NMCLI=(nmcli)
    else
        echo "note: NetworkManager wants a password for this change; using sudo." >&2
        NMCLI=(sudo nmcli)
    fi
}

status() {
    local iface="$1"
    echo "interface: $iface"
    ip -br addr show dev "$iface" || true
    if nmcli -t -f NAME connection show | grep -qx "$CON_NAME"; then
        echo "profile:   $CON_NAME"
        nmcli -t -f GENERAL.STATE,IP4.ADDRESS connection show "$CON_NAME" || true
    else
        echo "profile:   $CON_NAME (absent)"
    fi
}

main() {
    need_nmcli
    local action="${1:-up}"
    case "$action" in
        -h | --help)
            sed -n '2,27p' "$0"
            exit 0
            ;;
    esac
    local iface="${IFACE:-}"
    if [ -z "$iface" ]; then
        if ! iface="$(find_iface)"; then
            echo "error: no USB Ethernet adapter found to use for the board's LAN." >&2
            echo "       Plug the adapter in, cable it to the board's ETH0 (J53), and run again" >&2
            echo "       (or set IFACE=<name> for a built-in port)." >&2
            exit 1
        fi
    fi

    case "$action" in
        up | "" | --down | --remove) pick_nmcli ;;
    esac
    case "$action" in
        up | "")
            local props=(
                connection.interface-name "$iface"
                ipv4.method manual ipv4.addresses "$HOST_ADDR"
                ipv4.never-default yes ipv4.ignore-auto-dns yes
                ipv6.method disabled
                connection.autoconnect yes
            )
            if nmcli -t -f NAME connection show | grep -qx "$CON_NAME"; then
                "${NMCLI[@]}" connection modify "$CON_NAME" "${props[@]}"
            else
                "${NMCLI[@]}" connection add type ethernet ifname "$iface" con-name "$CON_NAME" "${props[@]}"
            fi
            "${NMCLI[@]}" connection up "$CON_NAME"
            sleep 2
            status "$iface"
            echo "ping $BOARD_ADDR:"
            if ping -c 3 -W 1 -I "$iface" "$BOARD_ADDR"; then
                echo "board reachable."
            else
                echo "no answer from $BOARD_ADDR: is the island image running (serial console says" >&2
                echo "'NETC up, static IP $BOARD_ADDR') and the cable in ETH0 (J53)?" >&2
                exit 3
            fi
            ;;
        --status)
            status "$iface"
            ;;
        --down)
            "${NMCLI[@]}" connection down "$CON_NAME"
            ;;
        --remove)
            "${NMCLI[@]}" connection delete "$CON_NAME"
            ;;
        *)
            echo "error: unknown option '$action' (try --help)" >&2
            exit 2
            ;;
    esac
}

main "$@"
