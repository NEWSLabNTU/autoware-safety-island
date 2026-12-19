#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Read or program the S32Z280-400EVB's QSPI0 HyperFlash (S26HS512, 64 MiB,
# 256 KiB sectors) over JTAG through the S32 Debug Probe, with the S32
# Debugger's flash programmer: NXP's board init for flash
# (s32z2e2_generic_bareboard.py, which runs the flash algorithm on the M33)
# and then gta's own `monitor flash` commands. No board jumper changes: the
# BOOTMOD/RCON defaults boot from this flash and allow a debug connection.
#
# Usage:
#   scripts/s32-qspi.sh dump <offset> <size> <file>  # read flash into a file
#   scripts/s32-qspi.sh write <file> [<offset>]      # erase, program, read back and compare
#
# Both reset the SoC and stop whatever the R52 was running.
# Environment as scripts/s32-ram-run.sh: S32DEBUGGER_DIR, GDB, PROBE (default
# 169.254.156.94), JTAG_KHZ. NXP's scripts are read from the S32 Debugger
# install; nothing NXP is in this repository.
#
# NXP's own `fl_*` gdb commands are not used: they import Python C modules
# (_struct, array, select, _posixsubprocess) that the S32DS gdb's embedded
# Python lacks. The `monitor flash` commands they wrap need none of them.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/s32-debugger.sh
. "$HERE/lib/s32-debugger.sh"

PROBE="${PROBE:-169.254.156.94}"
SOC="${SOC:-S32Z270}"
FLASH_NAME="${FLASH_NAME:-S26HS512}"
SECTOR=$((0x40000))

usage() { sed -n '2,23p' "$0"; exit 2; }

[ $# -ge 1 ] || usage
cmd="$1"; shift
case "$cmd" in
    dump) [ $# -eq 3 ] || usage ;;
    write) { [ $# -ge 1 ] && [ $# -le 2 ]; } || usage ;;
    *) usage ;;
esac

s32_debugger_check
trap s32_debugger_stop EXIT
s32_debugger_start

gdbcmd="$S32_WORK/qspi.gdb"
{
    cat <<EOF
python
import sys
sys.path.insert(0, "$S32_SCRIPTS/s32z2e2")
sys.path.insert(0, "$S32_SCRIPTS/utils")
import s32z2e2_generic_bareboard as bb
# flash_init.py's argument order: jtag_speed, gta port, reset type, probe, '',
# reset delay, timeout, flash name, log, then soc, secure type, secure key,
# lifecycle, ccs port, ccs ip (as many as bb.setup takes).
import inspect
args = [$JTAG_KHZ, $GTA_PORT, "default", "s32dbg:$PROBE", "", 2, 7200, "$FLASH_NAME", True,
        "$SOC", None, None, None, $S32_CCS_PORT, "127.0.0.1"]
n = len(inspect.getfullargspec(bb.setup).args)
bb.setup(*args[:n])
bb.board_flash_init()
gdb.write("=== flash init done ===\n")
end
monitor flash current qspi
EOF
    case "$cmd" in
        dump)
            printf 'monitor flash dump binary %s offset 0x%x size 0x%x\n' \
                "$(readlink -f "$3")" "$(($1))" "$(($2))"
            ;;
        write)
            f="$(readlink -f "$1")"
            [ -f "$f" ] || s32_die "no such file: $1"
            off=$(( ${2:-0} ))
            [ $((off % SECTOR)) -eq 0 ] || s32_die "offset must be 256 KiB aligned"
            size=$(stat -c %s "$f")
            esize=$(( (size + SECTOR - 1) / SECTOR * SECTOR ))
            printf 'monitor flash erase offset 0x%x size 0x%x\n' "$off" "$esize"
            printf 'echo === erased ===\\n\n'
            printf 'monitor flash write binary %s offset 0x%x\n' "$f" "$off"
            printf 'echo === written ===\\n\n'
            printf 'monitor flash dump binary %s offset 0x%x size 0x%x\n' \
                "$S32_WORK/readback.bin" "$off" "$size"
            ;;
    esac
    echo "detach"
    echo "quit"
} >"$gdbcmd"

"$GDB" --batch -nx -x "$gdbcmd" >"$S32_WORK/gdb.log" 2>&1 || true
grep -vE '^(Warning: Loading|\s*$|  File |    )|Traceback|ModuleNotFoundError' \
    "$S32_WORK/gdb.log" | tail -n 25
grep -q '=== flash init done ===' "$S32_WORK/gdb.log" || s32_die "flash init failed"
if grep -qE '^\^?Error|failed\.' "$S32_WORK/gdb.log"; then
    s32_die "a flash command failed (log above)"
fi

case "$cmd" in
    dump)
        [ -s "$3" ] || s32_die "no data dumped"
        echo "dumped $(stat -c %s "$3") bytes to $3"
        ;;
    write)
        if cmp -s "$S32_WORK/readback.bin" "$f"; then
            echo "verified: $size bytes at offset $off read back identical"
        else
            s32_die "VERIFY FAILED: read-back differs from $f"
        fi
        ;;
esac
