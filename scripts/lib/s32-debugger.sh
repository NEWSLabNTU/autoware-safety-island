# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
#
# Shared by scripts/s32-*.sh: start the NXP S32 Debugger's CCS and gta servers
# from the user's own S32 Design Studio install, run one gdb Python script
# against them, and stop both on exit. Source it; it defines functions only.
#
# Needs, from the caller's environment:
#   S32DEBUGGER_DIR  <S32DS>/S32DS/tools/S32Debugger/Debugger (gta, CCS, scripts)
#   GDB              a Python-enabled arm gdb (S32DS arm-none-eabi-gdb-py)
# Optional: PROBE (probe IP), JTAG_KHZ (default 4000), GTA_PORT (45000).
#
# The gta server listens on all interfaces while it runs (it has no bind
# option); it is started for one gdb session and stopped after it.

s32_die() { echo "$(basename "$0"): $*" >&2; exit 1; }

# s32_port_listening <port>: true when something listens on TCP <port>. Not
# `ss | grep -q`: under `set -o pipefail` grep's early exit SIGPIPEs ss and the
# pipeline reads as failed even when the port is there.
s32_port_listening() {
    [ -n "$(ss -Hltn "sport = :$1" 2>/dev/null)" ]
}

# s32_debugger_check: validate the environment; sets S32_CCS_BIN, S32_GTA_BIN,
# S32_SCRIPTS and the defaults.
s32_debugger_check() {
    PROBE="${PROBE:-169.254.156.94}"
    JTAG_KHZ="${JTAG_KHZ:-4000}"
    GTA_PORT="${GTA_PORT:-45000}"
    S32_CCS_PORT=41475  # NXP's gta_lib connects to CCS on this fixed port
    [ -n "${S32DEBUGGER_DIR:-}" ] || s32_die "set S32DEBUGGER_DIR to <S32DS>/S32DS/tools/S32Debugger/Debugger"
    [ -n "${GDB:-}" ] || s32_die "set GDB to a Python-enabled arm gdb (S32DS arm-none-eabi-gdb-py)"
    S32_CCS_BIN="$S32DEBUGGER_DIR/Server/CCS/bin"
    S32_GTA_BIN="$S32DEBUGGER_DIR/Server/gta"
    S32_SCRIPTS="$S32DEBUGGER_DIR/scripts"
    [ -x "$S32_CCS_BIN/ccs" ] || s32_die "no CCS server at $S32_CCS_BIN/ccs"
    [ -x "$S32_GTA_BIN/gta" ] || s32_die "no gta server at $S32_GTA_BIN/gta"
    [ -f "$S32_SCRIPTS/s32z2e2/s32z2e2_init_sequence.py" ] || s32_die "no S32Z2/E2 debugger scripts under $S32_SCRIPTS"
    "$GDB" --batch -nx -ex "python print('py-ok')" 2>/dev/null | grep -q py-ok \
        || s32_die "$GDB has no Python; use the -py gdb"
    local p
    for p in "$S32_CCS_PORT" "$GTA_PORT"; do
        if s32_port_listening "$p"; then s32_die "port $p already in use (another debug session?)"; fi
    done
}

# s32_debugger_start: make $S32_WORK, start CCS and gta, wait for both ports.
s32_debugger_start() {
    S32_WORK="$(mktemp -d)"
    S32_CCS_PID=""
    S32_GTA_PID=""
    trap s32_debugger_stop EXIT
    (cd "$S32_CCS_BIN" && exec ./ccs -nogfx -noportquit -port "$S32_CCS_PORT" -client local) \
        >"$S32_WORK/ccs.log" 2>&1 &
    S32_CCS_PID=$!
    (cd "$S32_GTA_BIN" && exec ./gta -p "$GTA_PORT") >"$S32_WORK/gta.log" 2>&1 &
    S32_GTA_PID=$!
    local _
    for _ in $(seq 150); do
        s32_port_listening "$S32_CCS_PORT" && s32_port_listening "$GTA_PORT" && return 0
        sleep 0.2
    done
    echo "$(basename "$0"): the CCS or gta server did not start in 30 s:" >&2
    tail -n 5 "$S32_WORK/ccs.log" "$S32_WORK/gta.log" >&2 || true
    exit 1
}

s32_debugger_stop() {
    [ -n "${S32_GTA_PID:-}" ] && kill "$S32_GTA_PID" 2>/dev/null || true
    [ -n "${S32_CCS_PID:-}" ] && kill "$S32_CCS_PID" 2>/dev/null || true
    wait 2>/dev/null || true
    [ -n "${S32_WORK:-}" ] && rm -rf "$S32_WORK"
}

# s32_gdb_run <script.py>: run gdb in batch on one Python script; its output
# goes to $S32_WORK/gdb.log. The S32 Debugger's optional gdb extensions may
# fail to load (they want a full Python stdlib); none of these scripts need them.
s32_gdb_run() {
    "$GDB" --batch -nx -ex "source $1" >"$S32_WORK/gdb.log" 2>&1 || true
}

# s32_gdb_errors: the gdb log without Python's traceback noise.
s32_gdb_errors() {
    grep -vE '^(  File|    |Traceback|ModuleNotFoundError|Warning: Loading)' "$S32_WORK/gdb.log" | tail -"${1:-15}"
}

# The Python prologue every script starts with: NXP's S32Z2/E2 modules on the
# path. Printed, for a heredoc.
s32_py_prologue() {
    cat <<EOF
import sys, gdb
sys.path.insert(0, "$S32_SCRIPTS/s32z2e2")
sys.path.insert(0, "$S32_SCRIPTS/utils")
EOF
}
