#!/usr/bin/env bash
# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# run-an536-netns-demo.sh -- the AN536 closed loop with no sudo and nothing
# on the host network.
#
# scripts/run-tap-demo.sh --an536 needs a host tap1 (sudo setup-tap.sh) and
# a docker compose stack on the host network. This runs the same loop in ONE
# throwaway container with a network namespace of its own:
#
#   docker run --rm --cap-add NET_ADMIN --device /dev/net/tun --network none
#
# Inside it (scripts/netns/an536-closed-loop.sh): tap1, the SNTP responder,
# the island on QEMU mps3-an536, domain_bridge and Autoware's planning
# simulator. It seeds the ego pose and a goal and passes when the island's
# control_cmd reaches domain 1. The container and everything in it stop
# when the run ends.
#
#   scripts/run-an536-netns-demo.sh [--elf PATH] [--seconds N]
#
# The image is the demo's bridge image (Autoware + domain_bridge;
# `docker compose -f demo/docker-compose.yaml build safety-island-bridge`
# makes it), ASI_DEMO_IMAGE to use another. The island image is
# `nros build controller_bringup:an536`'s, found under the build root unless
# --elf names it. QEMU is the nano-ros SDK's (QEMU_BIN to override); its
# libslirp comes from the host, the one library the Autoware image lacks.
# The three Autoware config overrides demo/docker-compose.yaml mounts are
# mounted the same way. Logs go to log/an536-netns/.

set -euo pipefail

ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
IMAGE="${ASI_DEMO_IMAGE:-demo-safety-island-bridge:latest}"
ELF=""
SECONDS_ARG=25
while [ $# -gt 0 ]; do
  case "$1" in
    --elf) ELF="$2"; shift ;;
    --seconds) SECONDS_ARG="$2"; shift ;;
    -h|--help) sed -n '5,29p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "run-an536-netns-demo: unknown option $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

die() { echo "run-an536-netns-demo: $*" >&2; exit 1; }

if [ -z "${ELF}" ]; then
  # `nros build controller_bringup:an536` writes <build>/<...>-controller_bringup-an536/cmake/an536_entry.
  ELF="$(ls -t "${ROOT}"/actuation_module/build/*-controller_bringup-an536/cmake/an536_entry 2>/dev/null | head -n1 || true)"
fi
[ -n "${ELF}" ] && [ -f "${ELF}" ] || die "no an536 image; build it (nros build controller_bringup:an536) or pass --elf"
ELF="$(realpath "${ELF}")"

# The newest SDK QEMU unless QEMU_BIN names one.
QEMU_BIN="${QEMU_BIN:-$(ls -d "${NROS_HOME:-${HOME}/.nros}"/sdk/qemu/*/bin/qemu-system-arm 2>/dev/null | sort -V | tail -n1)}"
[ -x "${QEMU_BIN}" ] || die "no QEMU at ${QEMU_BIN} (nros setup mps3-an536-freertos installs it; or set QEMU_BIN)"
QEMU_ROOT="$(realpath "$(dirname "${QEMU_BIN}")/..")"
SLIRP="$(ldd "${QEMU_BIN}" | awk '/libslirp/ {print $3}')"
[ -n "${SLIRP}" ] || die "cannot find the host libslirp QEMU links"
SLIRP="$(realpath "${SLIRP}")"

docker image inspect "${IMAGE}" >/dev/null 2>&1 || \
  die "no image ${IMAGE}; build it: (cd demo && docker compose build safety-island-bridge)"

LOG_DIR="${ROOT}/log/an536-netns"
mkdir -p "${LOG_DIR}"
rm -f "${LOG_DIR}"/*.log "${LOG_DIR}"/*.txt

echo "run-an536-netns-demo: island ${ELF}"
echo "run-an536-netns-demo: logs   ${LOG_DIR}"
exec docker run --rm --init \
  --name "asi-an536-netns-$$" \
  --cap-add NET_ADMIN --device /dev/net/tun \
  --network none \
  --entrypoint bash \
  -v "${ROOT}:${ROOT}:ro" \
  -v "${LOG_DIR}:${LOG_DIR}" \
  -v "${ELF}:${ELF}:ro" \
  -v "${QEMU_ROOT}:${QEMU_ROOT}:ro" \
  -v "${SLIRP}:/opt/asi-qemu-libs/libslirp.so.0:ro" \
  -v "${ROOT}/demo/launch/safety_island_preset.yaml:/opt/autoware/autoware_control_config/share/autoware_control_config/config/preset/safety_island_preset.yaml:ro" \
  -v "${ROOT}/demo/launch/autoware-main.yaml:/opt/autoware/autoware_launch/share/autoware_launch/config/system/diagnostics/autoware-main.yaml:ro" \
  -v "${ROOT}/demo/component_state_monitor_topics.yaml:/opt/autoware/autoware_launch/share/autoware_launch/config/system/component_state_monitor/topics.yaml:ro" \
  -e LD_LIBRARY_PATH=/opt/asi-qemu-libs \
  -e ASI_ROOT="${ROOT}" -e ISLAND_ELF="${ELF}" \
  -e QEMU_BIN="${QEMU_ROOT}/bin/$(basename "${QEMU_BIN}")" \
  -e LOG_DIR="${LOG_DIR}" -e DEMO_SECONDS="${SECONDS_ARG}" \
  "${IMAGE}" "${ROOT}/scripts/netns/an536-closed-loop.sh"
