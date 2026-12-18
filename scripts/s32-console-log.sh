#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Print the console of a running asi-s32z270-rtd image from its RAM log, over
# JTAG, with no serial cable: the board's console also writes every byte to
# `asi_console_log` in non-cacheable SRAM (board_s32z2.c), and this reads it
# through the SoC debug context's physical memory, so the core keeps running.
#
#   S32DEBUGGER_DIR=... GDB=... scripts/s32-console-log.sh <image.elf> [PROBE]
#
# The ELF names the log's address (its symbol table); it must be the image
# that is running. Prints the log oldest first; if the ring has wrapped, the
# oldest bytes are gone and a note says how many.

set -euo pipefail

ELF="${1:?usage: $0 <image.elf> [PROBE]}"
PROBE="${2:-${PROBE:-}}"
[ -f "$ELF" ] || { echo "s32-console-log: no such file: $ELF" >&2; exit 1; }

NM="${NM:-$(dirname "$GDB")/arm-none-eabi-nm}"
command -v "$NM" >/dev/null 2>&1 || NM=arm-none-eabi-nm
addr_hex="$("$NM" "$ELF" | awk '$3 == "asi_console_log" {print $1}')"
[ -n "$addr_hex" ] || { echo "s32-console-log: $ELF has no asi_console_log symbol" >&2; exit 1; }
RING_BYTES=16384  # ASI_CONSOLE_LOG_BYTES in board_s32z2.c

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
base = 0x$addr_hex
def read(addr, words):
    out = gdb.execute("monitor mem read 0x%x 4 physical %d" % (addr, words), to_string=True)
    return out.strip()
gdb.write("LOG-HEAD %s\n" % read(base, 2))
chunks = []
for off in range(0, $RING_BYTES, 4096):
    chunks.append(read(base + 8 + off, 1024))
gdb.write("LOG-RING %s\n" % "".join(chunks))
EOF
} >"$S32_WORK/log.py"

s32_gdb_run "$S32_WORK/log.py"
head_hex="$(sed -n 's/^.*LOG-HEAD \([0-9a-fA-F]\{16\}\).*$/\1/p' "$S32_WORK/gdb.log" | tail -1)"
ring_hex="$(sed -n 's/^.*LOG-RING \([0-9a-fA-F]*\).*$/\1/p' "$S32_WORK/gdb.log" | tail -1)"
if [ -z "$head_hex" ] || [ -z "$ring_hex" ]; then
    echo "s32-console-log: attach or read failed; gdb said:" >&2
    s32_gdb_errors >&2
    exit 1
fi

python3 -I - "$head_hex" "$ring_hex" "$RING_BYTES" <<'EOF'
import struct, sys
head, ring, size = bytes.fromhex(sys.argv[1]), bytes.fromhex(sys.argv[2]), int(sys.argv[3])
magic, written = struct.unpack("<II", head)
if magic != 0x41534931:
    sys.exit("s32-console-log: no log at that address (magic 0x%08x): is this "
             "image running, and is it the ELF given?" % magic)
if written <= size:
    text = ring[:written]
else:
    start = written % size
    text = ring[start:] + ring[:start]
    print("[s32-console-log: %d older bytes overwritten]" % (written - size))
sys.stdout.write(text.decode("utf-8", "replace"))
if text and not text.endswith(b"\n"):
    sys.stdout.write("\n")
print("[s32-console-log: %d bytes written in all]" % written, file=sys.stderr)
EOF
