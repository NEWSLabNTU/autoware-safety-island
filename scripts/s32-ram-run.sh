#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Load an S32Z2 RTU0 Cortex-R52 image into RAM over JTAG and run it, through
# the NXP S32 Debug Probe. Nothing is written to flash: a power cycle (or the
# next reset) brings the board back to whatever its flash boots.
#
#   S32DEBUGGER_DIR=<S32DS>/S32DS/tools/S32Debugger/Debugger \
#   GDB=<S32DS>/S32DS/tools/gdb-arm/arm32-eabi/bin/arm-none-eabi-gdb-py \
#   scripts/s32-ram-run.sh <image.elf> [PROBE]
#
# The start is NXP's own RAM-debug sequence (s32z2e2_generic_bareboard.py, as
# S32 Design Studio runs it): reset the SoC, power up RTU0 partition 0, release
# core R52_0_0 parked on a branch-to-self, halt and attach. Then the image's
# loadable sections are written, the PC is set to the ELF entry
# (Reset_Handler) and the core is resumed and left running. CORE (default
# R52_0_0) and SOC (default S32Z270, what SIUL2 MIDR1 reports) select the core.
#
# Read what the image prints with scripts/s32-console-log.sh (no UART needed).

set -euo pipefail

ELF="${1:?usage: $0 <image.elf> [PROBE]}"
PROBE="${2:-${PROBE:-}}"
SOC="${SOC:-S32Z270}"
CORE="${CORE:-R52_0_0}"
[ -f "$ELF" ] || { echo "s32-ram-run: no such file: $ELF" >&2; exit 1; }
ELF="$(realpath "$ELF")"

# shellcheck source=lib/s32-debugger.sh
. "$(dirname "$0")/lib/s32-debugger.sh"
s32_debugger_check
s32_debugger_start

{
    s32_py_prologue
    cat <<EOF
import s32z2e2_generic_bareboard as bb

bb._PROBE_IP = "$PROBE"
bb._SOC_NAME = "$SOC"
bb._CORE_NAME = "${SOC}_${CORE}"
bb._JTAG_SPEED = $JTAG_KHZ
bb._GDB_SERVER_PORT = $GTA_PORT
bb.core_init()
gdb.write("=== attached ${SOC}_${CORE} ===\n")

gdb.execute("file $ELF")
gdb.execute("load")
entry = int(gdb.parse_and_eval("(unsigned int)Reset_Handler"))
gdb.execute("set \$pc = %d" % entry)
gdb.write("=== loaded; pc = 0x%08x ===\n" % int(gdb.parse_and_eval("\$pc")))
gdb.execute("detach")
gdb.write("=== resumed ===\n")
EOF
} >"$S32_WORK/ram_run.py"

s32_gdb_run "$S32_WORK/ram_run.py"
if ! grep -q "=== resumed ===" "$S32_WORK/gdb.log"; then
    echo "s32-ram-run: load or start failed; gdb said:" >&2
    s32_gdb_errors 25 >&2
    exit 1
fi
grep -E "^=== |Loading section|Start address|Transfer rate" "$S32_WORK/gdb.log"
