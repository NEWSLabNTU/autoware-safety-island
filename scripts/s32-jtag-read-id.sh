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
# The gta server listens on all interfaces while it runs (it has no bind
# option); the script starts it just for this check and stops it on exit.

set -euo pipefail

PROBE="${1:-${PROBE:-169.254.156.94}}"
JTAG_KHZ="${JTAG_KHZ:-4000}"
GTA_PORT="${GTA_PORT:-45000}"
CCS_PORT=41475  # gta's scripts connect to CCS on this fixed port

die() { echo "s32-jtag-read-id: $*" >&2; exit 1; }

[ -n "${S32DEBUGGER_DIR:-}" ] || die "set S32DEBUGGER_DIR to <S32DS>/S32DS/tools/S32Debugger/Debugger"
[ -n "${GDB:-}" ] || die "set GDB to a Python-enabled arm gdb (S32DS arm-none-eabi-gdb-py)"
CCS_BIN="$S32DEBUGGER_DIR/Server/CCS/bin"
GTA_BIN="$S32DEBUGGER_DIR/Server/gta"
SCRIPTS="$S32DEBUGGER_DIR/scripts"
[ -x "$CCS_BIN/ccs" ] || die "no CCS server at $CCS_BIN/ccs"
[ -x "$GTA_BIN/gta" ] || die "no gta server at $GTA_BIN/gta"
[ -f "$SCRIPTS/s32z2e2/s32z2e2_init_sequence.py" ] || die "no S32Z2/E2 debugger scripts under $SCRIPTS"
"$GDB" --batch -nx -ex "python print('py-ok')" 2>/dev/null | grep -q py-ok \
    || die "$GDB has no Python; use the -py gdb"
for p in "$CCS_PORT" "$GTA_PORT"; do
    if ss -ltn | grep -q ":$p "; then die "port $p already in use (another debug session?)"; fi
done

work="$(mktemp -d)"
ccs_pid=""
gta_pid=""
cleanup() {
    [ -n "$gta_pid" ] && kill "$gta_pid" 2>/dev/null || true
    [ -n "$ccs_pid" ] && kill "$ccs_pid" 2>/dev/null || true
    wait 2>/dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT

(cd "$CCS_BIN" && exec ./ccs -nogfx -noportquit -port "$CCS_PORT" -client local) \
    >"$work/ccs.log" 2>&1 &
ccs_pid=$!
(cd "$GTA_BIN" && exec ./gta -p "$GTA_PORT") >"$work/gta.log" 2>&1 &
gta_pid=$!
for _ in $(seq 50); do
    ss -ltn | grep -q ":$CCS_PORT " && ss -ltn | grep -q ":$GTA_PORT " && break
    sleep 0.2
done

cat >"$work/read_id.py" <<EOF
import sys, gdb
sys.path.insert(0, "$SCRIPTS/s32z2e2")
sys.path.insert(0, "$SCRIPTS/utils")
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

# The S32Debugger's optional gdb extensions may fail to load (they want a
# full Python stdlib); the attach does not need them.
"$GDB" --batch -nx -ex "source $work/read_id.py" >"$work/gdb.log" 2>&1 || true
bytes="$(sed -n 's/^.*MIDR-BYTES \([0-9a-fA-F]\{16\}\).*$/\1/p' "$work/gdb.log" | tail -1)"
if [ -z "$bytes" ]; then
    echo "s32-jtag-read-id: attach or read failed; gdb said:" >&2
    grep -vE '^(  File|    |Traceback|ModuleNotFoundError|Warning: Loading)' "$work/gdb.log" | tail -15 >&2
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
