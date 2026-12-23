#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Bring an island image up on the S32Z280-400EVB and check it, with no hands
# on the board: load it, wait for the controller's "Live" line on the USB-UART
# console, ping it and look for its DDS topics from the host.
#
#   scripts/s32-evb-check.sh [--flash] <image.elf>
#
# Default: a RAM run over JTAG (scripts/s32-ram-run.sh). --flash packs the
# image into a BootROM blob (scripts/s32-qspi-image.py), writes it to QSPI
# (scripts/s32-qspi.sh) and power-cycles the board with $S32_POWER_CYCLE, a
# command of your own (a smart plug, a USB relay); without it the script
# stops after the write and asks for a power cycle by hand.
#
# Environment:
#   CONSOLE_LOG   a file something else appends the console to (for example
#                 `cat /dev/ttyUSB0 >> uart.log`). Unset: the script reads
#                 CONSOLE_TTY (default /dev/ttyUSB0, 115200 8N1) itself.
#   BOARD_IP      default 192.168.0.105
#   HOST_IFACE    the host's interface on the board's network, for the DDS
#                 check (default enx00e04d696b9a); NO_DDS=1 skips it.
#   ROS_SETUP     default /opt/ros/humble/setup.bash; ROS_DOMAIN_ID default 2
#   CHECK_TOPIC   the island topic the host must see (default
#                 /control/trajectory_follower/control_cmd)
#   BOOT_TIMEOUT  seconds to wait for the Live line (default 60)
#   plus what s32-ram-run.sh and s32-qspi.sh take (S32DEBUGGER_DIR, GDB, PROBE).
#
# Exit 0 when every check passes, 1 when one fails, 2 on usage.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

flash=0
if [ "${1:-}" = "--flash" ]; then flash=1; shift; fi
[ $# -eq 1 ] || { sed -n '2,29p' "$0"; exit 2; }
elf="$1"
[ -f "$elf" ] || { echo "no such ELF: $elf" >&2; exit 2; }

BOARD_IP="${BOARD_IP:-192.168.0.105}"
HOST_IFACE="${HOST_IFACE:-enx00e04d696b9a}"
ROS_SETUP="${ROS_SETUP:-/opt/ros/humble/setup.bash}"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-60}"
CHECK_TOPIC="${CHECK_TOPIC:-/control/trajectory_follower/control_cmd}"
CONSOLE_TTY="${CONSOLE_TTY:-/dev/ttyUSB0}"
work="$(mktemp -d)"
reader=""
cleanup() {
    [ -n "$reader" ] && kill "$reader" 2>/dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT

# The console from now on, in $work/console.
if [ -n "${CONSOLE_LOG:-}" ]; then
    tail -c 0 -F "$CONSOLE_LOG" > "$work/console" 2>/dev/null &
else
    stty -F "$CONSOLE_TTY" 115200 cs8 -cstopb -parenb raw -echo -crtscts
    cat "$CONSOLE_TTY" > "$work/console" &
fi
reader=$!

if [ "$flash" = 1 ]; then
    python3 "$HERE/s32-qspi-image.py" "$elf" "$work/blob.bin"
    "$HERE/s32-qspi.sh" write "$work/blob.bin"
    if [ -z "${S32_POWER_CYCLE:-}" ]; then
        echo "written; power-cycle the board by hand (no S32_POWER_CYCLE set)"
        exit 0
    fi
    : > "$work/console"
    sh -c "$S32_POWER_CYCLE"
else
    "$HERE/s32-ram-run.sh" "$elf"
fi

fails=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fails=$((fails + 1)); fi; }

desc="console shows 'Actuation Safety Island is Live' within ${BOOT_TIMEOUT} s"
live() {
    local t=0
    while [ "$t" -lt "$BOOT_TIMEOUT" ]; do
        grep -q "Actuation Safety Island is Live" "$work/console" && return 0
        sleep 1; t=$((t + 1))
    done
    return 1
}
check live
desc="console shows 'NETC up'"
check grep -q "NETC up" "$work/console"
desc="ping $BOARD_IP"
pingq() { ping -c 3 -W 2 "$BOARD_IP" > /dev/null; }
check pingq

if [ "${NO_DDS:-0}" != 1 ]; then
    cat > "$work/cyclone.xml" <<EOF
<CycloneDDS><Domain><General><Interfaces>
<NetworkInterface name="$HOST_IFACE"/>
</Interfaces></General></Domain></CycloneDDS>
EOF
    desc="host sees $CHECK_TOPIC on domain ${ROS_DOMAIN_ID:-2}"
    dds() {
        bash -c "source '$ROS_SETUP'; export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp \
            ROS_DOMAIN_ID='${ROS_DOMAIN_ID:-2}' CYCLONEDDS_URI='file://$work/cyclone.xml'; \
            ros2 topic list --no-daemon --spin-time 15" | grep -qxF "$CHECK_TOPIC"
    }
    check dds
fi

echo "--- console (first 40 lines) ---"
head -n 40 "$work/console" | tr -d '\r'
[ "$fails" = 0 ]
