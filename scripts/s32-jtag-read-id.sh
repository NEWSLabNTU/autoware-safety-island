#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Read-only JTAG check of an S32Z2/E2 board through the NXP S32 Debug Probe:
# attach to the SoC debug context and read the SIUL2 MCU ID registers
# (MIDR1/MIDR2), which name the part number and silicon revision.
#
# What it touches on the target: the attach powers up the debug port (DAP) and
# sets the MDM debug-enable bits, as any S32 Debugger session does. It does not
# reset the chip, halt or attach a core, or write memory or flash.
#
# Needs the S32 Debugger from S32 Design Studio 3.6 (its gta and CCS servers
# and Python scripts) and a Python-enabled arm gdb. Neither ships with this
# repo; point at your own S32DS install:
#
#   S32DEBUGGER_DIR=<S32DS>/S32DS/tools/S32Debugger/Debugger \
#   GDB=<S32DS>/S32DS/tools/gdb-arm/arm32-eabi/bin/arm-none-eabi-gdb-py \
#   scripts/s32-jtag-read-id.sh [PROBE]
#
# PROBE is the probe's IP address (default: the address the probe reports for
# its USB network link; see scripts/s32-debug-probe-usb-net.sh). Set
# JTAG_KHZ to change the JTAG clock (default 4000).
#
# The servers are started for this check and stopped on exit
# (scripts/lib/s32-debugger.sh).

set -euo pipefail

PROBE="${1:-${PROBE:-}}"
# shellcheck source=lib/s32-debugger.sh
. "$(dirname "$0")/lib/s32-debugger.sh"
s32_debugger_check
s32_debugger_start

{
    s32_py_prologue
    cat <<EOF
import gta_lib
import s32z2e2_context as context
import s32z2e2_init_sequence as init

gta_lib.establish_connection(
    context.CORE_SOC_CONTEXT, "$PROBE", $JTAG_KHZ, $GTA_PORT, 30, False,
    init._enable_debug,
).unwrap()
# SIUL2_4 MIDR1 (0x42520004) and MIDR2 (0x42520008), read through the SoC
# context's physical space: no core involved.
out = gdb.execute("monitor mem read 0x42520004 4 physical 2", to_string=True)
gdb.write("MIDR-BYTES %s\n" % out.strip())
EOF
} >"$S32_WORK/read_id.py"

s32_gdb_run "$S32_WORK/read_id.py"
bytes="$(sed -n 's/^.*MIDR-BYTES \([0-9a-fA-F]\{16\}\).*$/\1/p' "$S32_WORK/gdb.log" | tail -1)"
if [ -z "$bytes" ]; then
    echo "s32-jtag-read-id: attach or read failed; gdb said:" >&2
    s32_gdb_errors >&2
    exit 1
fi

python3 - "$bytes" "$PROBE" <<'EOF'
import struct, sys
m1, m2 = struct.unpack("<II", bytes.fromhex(sys.argv[1]))
print(f"probe      {sys.argv[2]}")
print(f"MIDR1      0x{m1:08X}  part number {(m1 >> 16) & 0x3FF}, "
      f"major {(m1 >> 4) & 0xF}, minor {m1 & 0xF}")
print(f"MIDR2      0x{m2:08X}  package {(m2 >> 20) & 0x3F}, frequency {(m2 >> 16) & 0xF}, "
      f"temperature {(m2 >> 26) & 0x7}, technology {(m2 >> 29) & 0x7}")
print("Map major/minor to the silicon revision with the S32Z2 reference manual "
      "(SIUL2 MIDR1).")
EOF
