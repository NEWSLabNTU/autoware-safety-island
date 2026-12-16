#!/usr/bin/env bash
# FVP TAP UDP -> gateway -> vcan0. Exit 77 if tap/vcan cannot be set up.
#
# The image has no CAN controller: nano-ros's udp frame-driver backend sends
# each frame as one datagram to 192.168.10.1:5555, and `nros dev can-gateway`
# puts it on vcan0, where a decoder must accept one control command.
#
# Run it with no password through scripts/run-in-netns.sh, which makes tap0
# and vcan0 in a container's own network namespace:
#
#   scripts/run-in-netns.sh --vcan --tap -- \
#     actuation_module/test/run-fvp-tap-tunnel.sh
#
# The network comes from, in order:
#   1. a tap0 (and vcan0) already configured: used as found, no
#      CAP_NET_ADMIN needed (a tap owned by this user, 192.168.10.1/24, up;
#      what run-in-netns.sh --tap makes);
#   2. creating them (CAP_NET_ADMIN);
#   3. a private network namespace (`unshare -rn`, unprivileged user
#      namespaces): the script re-runs itself there with its own tap0 and
#      vcan0, so nothing on the host changes. FVP_TAP_NETNS=0 disables it.
#
# The program is the image can_output_test_bringup:can-output-fvp-tap
# (actuation_module/src/can_output_test_bringup/system.toml), booted with
#
#   nros run can_output_test_bringup:can-output-fvp-tap \
#     --expect "CAN output tests passed" --forbid "ZEPHYR FATAL ERROR"
#
# which builds it when it is stale and runs the model on tap0 (the image's
# run.nic). `nros build can_output_test_bringup:can-output-fvp-tap` ahead of
# this script keeps the build out of the run's timeout. The CLI is $NROS_CLI,
# or `nros` on PATH; it needs the environment a build needs (ARMFVP_BIN_PATH,
# the message prefixes), so the namespace is the job container's own on CI
# (ASI_NETNS_DIRECT=1), not run-in-netns.sh's plain container.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
IMAGE="${FVP_TAP_CAN_IMAGE:-can_output_test_bringup:can-output-fvp-tap}"
NROS_CLI="${NROS_CLI:-nros}"
TAP="${FVP_TAP_INTERFACE:-tap0}"
IFACE="${VCAN_IFACE:-vcan0}"
TIMEOUT_SECONDS="${FVP_TAP_TIMEOUT_SECONDS:-120}"
SETTLE_SECONDS="${SETTLE_SECONDS:-15}"
# The collector starts before the model, so its deadline must outlive the
# run's timeout and settle to count commands emitted after a slow boot.
COLLECTOR_TIMEOUT_SECONDS=$((TIMEOUT_SECONDS + SETTLE_SECONDS + 30))

if [ ! -e /dev/net/tun ]; then
  echo "SKIP: /dev/net/tun is missing" >&2
  exit 77
fi

if ! command -v "${NROS_CLI}" >/dev/null 2>&1; then
  echo "No nano-ros CLI: NROS_CLI=${NROS_CLI} is not executable (source scripts/nros-cli.sh && nros_cli_select installs the pinned one)" >&2
  exit 1
fi

TAP_HOST_ADDR="192.168.10.1/24"

# Re-run this script inside a private user + network namespace, where it holds
# CAP_NET_ADMIN over its own devices. Returns only when that is unavailable.
run_in_netns() {
  if [ "${FVP_TAP_IN_NETNS:-0}" = "1" ] || [ "${FVP_TAP_NETNS:-1}" = "0" ]; then
    return 0
  fi
  if ! unshare -rn true 2>/dev/null; then
    return 0
  fi
  echo "No usable ${TAP} on the host: running in a private network namespace"
  exec unshare -rn env FVP_TAP_IN_NETNS=1 "$0"
}

link_is_up() {
  ip -o link show "$1" 2>/dev/null | grep -q '<[^>]*\bUP\b'
}

tap_is_ready() {
  link_is_up "${TAP}" &&
    ip -o addr show dev "${TAP}" 2>/dev/null | grep -q "inet ${TAP_HOST_ADDR} "
}

setup_tap() {
  if tap_is_ready; then
    return 0
  fi
  if ! ip link show "${TAP}" >/dev/null 2>&1; then
    ip tuntap add dev "${TAP}" mode tap 2>/dev/null || return 1
  fi
  ip addr replace "${TAP_HOST_ADDR}" dev "${TAP}" 2>/dev/null &&
    ip link set dev "${TAP}" up 2>/dev/null
}

setup_vcan() {
  if ! ip link show "${IFACE}" >/dev/null 2>&1; then
    ip link add "${IFACE}" type vcan 2>/dev/null || return 1
  fi
  link_is_up "${IFACE}" || ip link set up "${IFACE}" 2>/dev/null
}

if [ "${FVP_TAP_IN_NETNS:-0}" = "1" ]; then
  ip link set lo up
fi
if ! setup_tap; then
  run_in_netns
  echo "SKIP: cannot set up ${TAP} (need a configured user-owned ${TAP}, CAP_NET_ADMIN, or user namespaces)" >&2
  exit 77
fi
if ! setup_vcan; then
  run_in_netns
  echo "SKIP: cannot set up ${IFACE} (need CAP_NET_ADMIN and the vcan module)" >&2
  exit 77
fi

accepted_file="$(mktemp)"
gateway_log="$(mktemp)"
fvp_log="$(mktemp)"
# The image's [image.can-output-fvp-tap.can] row: peer 192.168.10.1, port
# 5555, local_port 5555 (the default) on its tap address 192.168.10.2.
"${NROS_CLI}" dev can-gateway --listen 192.168.10.1:5555 \
  --image 192.168.10.2:5555 --can "${IFACE}" \
  >"${gateway_log}" 2>&1 &
gateway_pid=$!
# Up once its banner is out.
for _ in $(seq 1 50); do
  grep -qF -- '<->' "${gateway_log}" 2>/dev/null && break
  kill -0 "${gateway_pid}" 2>/dev/null || break
  sleep 0.1
done
if ! grep -qF -- '<->' "${gateway_log}" 2>/dev/null; then
  echo "nros dev can-gateway did not start" >&2
  cat "${gateway_log}" >&2
  exit 1
fi

python3 - "${ROOT_DIR}" "${IFACE}" "${accepted_file}" "${COLLECTOR_TIMEOUT_SECONDS}" <<'PY' &
import os
import socket
import struct
import sys
import time

root, iface, out, collector_timeout = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
sys.path.insert(0, os.path.join(root, "demo/can_carla_bridge"))
from decoder import ControlCommandDecoder, DecoderEvent

can_sock = socket.socket(socket.AF_CAN, socket.SOCK_RAW, socket.CAN_RAW)
can_sock.bind((iface,))
can_sock.settimeout(1.0)
fmt = struct.Struct("=IB3x8s")
decoder = ControlCommandDecoder()
accepted = 0
deadline = time.monotonic() + collector_timeout
while time.monotonic() < deadline:
    try:
        raw = can_sock.recv(16)
    except socket.timeout:
        continue
    can_id, dlc, data = fmt.unpack(raw)
    event = decoder.feed(can_id, data[:dlc], dlc, False, time.monotonic())
    if event == DecoderEvent.ACCEPTED:
        accepted += 1
        if accepted >= 1:
            break
with open(out, "w", encoding="utf-8") as handle:
    handle.write(str(accepted))
PY
collector_pid=$!

# FVP_TAP_LOG_DIR keeps the model console and the gateway log (CI's artifact).
cleanup() {
  kill "${gateway_pid}" "${collector_pid}" 2>/dev/null || true
  wait "${gateway_pid}" 2>/dev/null || true
  wait "${collector_pid}" 2>/dev/null || true
  if [ -n "${FVP_TAP_LOG_DIR:-}" ]; then
    mkdir -p "${FVP_TAP_LOG_DIR}"
    cp -f "${fvp_log}" "${FVP_TAP_LOG_DIR}/fvp_tap_tunnel.log" 2>/dev/null || true
    cp -f "${gateway_log}" "${FVP_TAP_LOG_DIR}/fvp_tap_gateway.log" 2>/dev/null || true
  fi
  rm -f "${accepted_file}" "${gateway_log}" "${fvp_log}"
}
trap cleanup EXIT

# nros run stops the model once the console has said the test passed and the
# settle window is over (a crash in it still fails the run), or when the
# timeout passes first (exit 1). The datagrams leave before the pass line,
# so the collector has its command by then or soon after.
set +e
( cd "${ROOT_DIR}/actuation_module" && \
    "${NROS_CLI}" run "${IMAGE}" --timeout "${TIMEOUT_SECONDS}" \
      --expect "CAN output tests passed" \
      --forbid "ZEPHYR FATAL ERROR" --settle "${SETTLE_SECONDS}" ) >"${fvp_log}" 2>&1
fvp_rc=$?
set -e
# The collector stops at its first accepted command; give it a few seconds
# past the run, then end it: a collector still waiting then has none.
for _ in $(seq 1 10); do
  kill -0 "${collector_pid}" 2>/dev/null || break
  sleep 1
done
kill "${collector_pid}" 2>/dev/null || true
wait "${collector_pid}" 2>/dev/null || true

if [ "${fvp_rc}" != "0" ]; then
  echo "nros run ${IMAGE} failed (exit ${fvp_rc})" >&2
  cat "${fvp_log}" >&2
  cat "${gateway_log}" >&2
  exit 1
fi

if ! grep -q "CAN output tests passed" "${fvp_log}"; then
  echo "FVP UART did not report CAN output tests passed" >&2
  cat "${fvp_log}" >&2
  cat "${gateway_log}" >&2
  exit 1
fi

accepted="$(cat "${accepted_file}" 2>/dev/null || true)"
accepted="${accepted:-0}"
if [ "${accepted}" -lt 1 ]; then
  echo "gateway/vcan decoder received no accepted command" >&2
  cat "${gateway_log}" >&2
  cat "${fvp_log}" >&2
  exit 1
fi

grep "nros run: matched" "${fvp_log}" || true
echo "FVP TAP CAN over UDP roundtrip OK (${accepted} command(s))"
