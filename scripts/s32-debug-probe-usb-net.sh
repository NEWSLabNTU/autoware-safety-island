#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Give the NXP S32 Debug Probe's USB network link a link-local address, so the
# S32 Debugger's CCS server (S32DS tools/S32Debugger/Debugger/Server/ccs) can
# reach the probe over USB.
#
# Over USB the probe is a virtual serial port (/dev/ttyACM*, its `core>`
# console) plus a virtual Ethernet interface. The probe's side (`usb0`) uses a
# 169.254.0.0/16 link-local address and runs no DHCP server, so the host's side
# needs a link-local address too. NetworkManager leaves the interface
# unconfigured by default; this script adds one NM profile bound to that
# interface only. It never sets a default route or DNS.
#
# Usage:
#   scripts/s32-debug-probe-usb-net.sh            # create or update the profile, bring it up
#   scripts/s32-debug-probe-usb-net.sh --status   # show the interface, profile and address
#   scripts/s32-debug-probe-usb-net.sh --down     # take the profile down
#   scripts/s32-debug-probe-usb-net.sh --remove   # delete the profile
#
# The interface is found by the probe's USB id (15a2:0067, "CodeWarrior TAP"),
# so it works whatever name udev gave it. Override with IFACE=<name>.
# Changing a system profile needs NetworkManager's settings.modify.system
# permission. Over SSH polkit has no agent to ask for the password (nmcli then
# fails with "Timeout was reached"), so when the permission is not plainly
# granted the script runs nmcli through sudo, which asks in the terminal.

set -euo pipefail

CON_NAME="${CON_NAME:-s32dbgprobe-usb}"
PROBE_VID="15a2"
PROBE_PID="0067"

find_iface() {
    local dev vid pid
    for dev in /sys/class/net/*; do
        [ -e "$dev/device" ] || continue
        # The interface's USB device is the parent of its USB interface.
        vid="$(cat "$dev/device/../idVendor" 2>/dev/null || true)"
        pid="$(cat "$dev/device/../idProduct" 2>/dev/null || true)"
        if [ "$vid" = "$PROBE_VID" ] && [ "$pid" = "$PROBE_PID" ]; then
            basename "$dev"
            return 0
        fi
    done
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
        nmcli -t -f GENERAL.STATE,IP4.ADDRESS,IP6.ADDRESS connection show "$CON_NAME" || true
    else
        echo "profile:   $CON_NAME (absent)"
    fi
}

main() {
    need_nmcli
    local action="${1:-up}"
    local iface="${IFACE:-}"
    if [ -z "$iface" ]; then
        if ! iface="$(find_iface)"; then
            echo "error: no network interface of the S32 Debug Probe (USB $PROBE_VID:$PROBE_PID)." >&2
            echo "       Plug the probe's USB cable into this computer, wait for its LED to flash" >&2
            echo "       green, and run again (or set IFACE=<name>)." >&2
            exit 1
        fi
    fi

    case "$action" in
        up | "" | --down | --remove) pick_nmcli ;;
    esac
    case "$action" in
        up | "")
            if nmcli -t -f NAME connection show | grep -qx "$CON_NAME"; then
                "${NMCLI[@]}" connection modify "$CON_NAME" \
                    connection.interface-name "$iface" \
                    ipv4.method link-local ipv6.method link-local \
                    ipv4.never-default yes ipv6.never-default yes \
                    ipv4.ignore-auto-dns yes ipv6.ignore-auto-dns yes \
                    connection.autoconnect yes
            else
                "${NMCLI[@]}" connection add type ethernet ifname "$iface" con-name "$CON_NAME" \
                    ipv4.method link-local ipv6.method link-local \
                    ipv4.never-default yes ipv6.never-default yes \
                    ipv4.ignore-auto-dns yes ipv6.ignore-auto-dns yes \
                    connection.autoconnect yes
            fi
            "${NMCLI[@]}" connection up "$CON_NAME"
            # Link-local takes a moment to settle (address conflict probing).
            sleep 3
            status "$iface"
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
        -h | --help)
            sed -n '2,27p' "$0"
            ;;
        *)
            echo "error: unknown option '$action' (try --help)" >&2
            exit 2
            ;;
    esac
}

main "$@"
