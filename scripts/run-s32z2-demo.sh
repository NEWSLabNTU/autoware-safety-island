#!/usr/bin/env bash
# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# run-s32z2-demo.sh - the planning-simulator demo against the island running
# on an S32Z2 board (freertos-s32z2 or zephyr-s32z), cabled straight to this
# host.
#
# The board sibling of run-posix-demo.sh: the island is not started here, it
# already runs on the board (scripts/s32-ram-run.sh, or flash boot). This
# script starts Autoware's planning simulator and the domain bridge
# (docker-compose.board.yaml: Autoware's domain 1 on lo, the island's domain 2
# on the board cable), drives a mission, and meanwhile measures the island's
# control timing on domain 2 (scripts/island-timing-probe.py): the MPC and PID
# solve times the board publishes, and the control_cmd period.
#
# Usage:
#   SAFETY_ISLAND_DDS_INTERFACE=<nic> scripts/run-s32z2-demo.sh          # up + drive + timing
#   SAFETY_ISLAND_DDS_INTERFACE=<nic> scripts/run-s32z2-demo.sh --hold   # up + seed only, timing
#   scripts/run-s32z2-demo.sh --down
#
# Environment:
#   SAFETY_ISLAND_DDS_INTERFACE  host NIC cabled to the board (required)
#   BOARD_IP                     board address for the ping preflight (192.168.0.105)
#   PROBE_SECONDS                timing window (default 90)
#   PERIOD_MS                    the image's control period, for the probe (default
#                                250: [image.s32z2] binds ctrl_period 0.25 s; the
#                                zephyr-s32z image keeps the stock 30)
#   CONSOLE_LOG                  board console capture; the island's CYCLE and
#                                timer warnings are copied from it if set
#
# Results go to log/s32z2-demo-*.
set -euo pipefail

ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
LOG_DIR="${ROOT}/log"
AUTOWARE_CTR="demo-safety-island-autoware-1"
ISLAND_LOG="${CONSOLE_LOG:-/dev/null}"
COMPOSE_FILES=(-f docker-compose.yaml -f docker-compose.board.yaml)
COMPOSE_SERVICES=(safety-island-autoware safety-island-bridge)
BOARD_IP="${BOARD_IP:-192.168.0.105}"
PROBE_SECONDS="${PROBE_SECONDS:-90}"
PROBE_OUT="${LOG_DIR}/s32z2-demo-timing.txt"
PROBE_CSV="${LOG_DIR}/s32z2-demo-solve.csv"
CMD_TOPIC=/control/trajectory_follower/control_cmd

say()  { echo -e "\033[0;32m[s32z2-demo]\033[0m $*"; }
warn() { echo -e "\033[0;33m[s32z2-demo]\033[0m $*" >&2; }
die()  {
  echo -e "\033[0;31m[s32z2-demo]\033[0m $*" >&2
  # A stack left up keeps publishing into the island: the next run's route
  # clear then reads as a stale trajectory and latches SI_STOP before it starts.
  if ((STACK_UP)); then
    ( cd "${ROOT}/demo" && docker compose "${COMPOSE_FILES[@]}" down ) >/dev/null 2>&1 || true
  fi
  exit 1
}
STACK_UP=0

in_autoware() {
  docker exec "${AUTOWARE_CTR}" bash -c "source /opt/autoware/setup.bash 2>/dev/null && $*"
}
in_autoware_d2() {
  docker exec -e ROS_DOMAIN_ID=2 "${AUTOWARE_CTR}" \
    bash -c "source /opt/autoware/setup.bash 2>/dev/null && $*"
}

demo_down() {
  say "stopping compose stack…"
  ( cd "${ROOT}/demo" && SAFETY_ISLAND_DDS_INTERFACE="${SAFETY_ISLAND_DDS_INTERFACE:-lo}" \
      docker compose "${COMPOSE_FILES[@]}" down )
  say "done (the island keeps running on the board)."
}

DO_DRIVE=1
case "${1:-}" in
  --down) demo_down; exit 0 ;;
  --hold) DO_DRIVE=0 ;;
  "")     ;;
  *) die "unknown arg '$1' (usage: run-s32z2-demo.sh [--hold|--down])" ;;
esac

# ---- preflight ----
docker info >/dev/null 2>&1 || die "docker not available."
[[ -n "${SAFETY_ISLAND_DDS_INTERFACE:-}" ]] || \
  die "set SAFETY_ISLAND_DDS_INTERFACE to the host NIC cabled to the board."
export SAFETY_ISLAND_DDS_INTERFACE
ip link show "${SAFETY_ISLAND_DDS_INTERFACE}" >/dev/null 2>&1 || \
  die "interface '${SAFETY_ISLAND_DDS_INTERFACE}' does not exist."
ping -c2 -W2 -I "${SAFETY_ISLAND_DDS_INTERFACE}" "${BOARD_IP}" >/dev/null 2>&1 || \
  die "board ${BOARD_IP} does not answer on ${SAFETY_ISLAND_DDS_INTERFACE} — is the island running?"
mkdir -p "${LOG_DIR}"

# ---- compose stack ----
say "starting Autoware + domain bridge (domain 1 on lo, domain 2 on ${SAFETY_ISLAND_DDS_INTERFACE})…"
( cd "${ROOT}/demo" && docker compose "${COMPOSE_FILES[@]}" up -d "${COMPOSE_SERVICES[@]}" )
STACK_UP=1

say "waiting for the board's control_cmd on domain 2…"
ok=0
for ((i = 0; i < 30; i++)); do
  if in_autoware_d2 "timeout 10 ros2 topic echo --once ${CMD_TOPIC} >/dev/null 2>&1"; then
    ok=1; break
  fi
  sleep 2
done
((ok)) || die "no control_cmd from the board on domain 2 — check the cable, the NIC, and the board console."
say "board island seen on domain 2."

# ---- timing probe (background, domain 2) ----
start_probe() {
  docker cp "${ROOT}/scripts/island-timing-probe.py" \
    "${AUTOWARE_CTR}:/tmp/island-timing-probe.py" >/dev/null
  say "timing probe: ${PROBE_SECONDS} s on domain 2 → ${PROBE_OUT}"
  in_autoware_d2 "python3 /tmp/island-timing-probe.py --seconds ${PROBE_SECONDS} --period-ms ${PERIOD_MS:-250} \
    --csv /tmp/island-solve.csv" > "${PROBE_OUT}" 2>&1 &
  PROBE_PID=$!
}
finish_probe() {
  wait "${PROBE_PID}" || warn "timing probe saw no samples"
  docker cp "${AUTOWARE_CTR}:/tmp/island-solve.csv" "${PROBE_CSV}" >/dev/null 2>&1 || true
  cat "${PROBE_OUT}"
}

# ---- operator re-enable ----
# The island latches SI_STOP when a source it has seen goes stale, and the
# mission set-up does exactly that: the route is cleared and re-planned, so the
# trajectory pauses for more than source_timeout_candidate_s. Only an operator
# request (/control/safety_island/reenable, domain 2, not bridged) leaves the
# latch, and only while every source is fresh. Send it once the mission's
# driveable trajectory streams, a few times inside the re-enable window.
reenable_when_driveable() {
  for ((i = 0; i < 90; i++)); do
    if in_autoware_d2 "timeout 5 ros2 topic echo --once /planning/trajectory \
        2>/dev/null | grep -m1 -E 'longitudinal_velocity_mps: [1-9]' >/dev/null"; then
      for ((k = 0; k < 3; k++)); do
        in_autoware_d2 "ros2 topic pub --once /control/safety_island/reenable \
          std_msgs/msg/Bool '{data: true}'" >/dev/null 2>&1 || true
        sleep 1
      done
      return 0
    fi
    sleep 2
  done
}

# ---- mission ----
# shellcheck source=scripts/demo-drive-mission.sh
source "${ROOT}/scripts/demo-drive-mission.sh"
if ((DO_DRIVE)); then
  start_probe
  reenable_when_driveable > "${LOG_DIR}/s32z2-demo-reenable.log" 2>&1 &
  drive_mission
  finish_probe
else
  start_probe
  finish_probe
fi

# ---- verify the closed loop on domain 1 ----
say "verifying control_cmd on domain 1 (board MPC+PID → bridge)…"
HZ_OUT="$(in_autoware "timeout 20 ros2 topic hz ${CMD_TOPIC} 2>&1 | tail -4" || true)"
echo "${HZ_OUT}"
if [[ "${ISLAND_LOG}" != /dev/null ]]; then
  grep -aE "CYCLE|overrun|jitter|too large|SI_STOP" "${ISLAND_LOG}" | tail -20 \
    > "${LOG_DIR}/s32z2-demo-console.txt" || true
fi
echo "${HZ_OUT}" | grep -q "average rate" || \
  die "no control_cmd on domain 1 — bridge: docker logs demo-safety-island-bridge-1"
say "CLOSED LOOP OK (rate above; declared period ${PERIOD_MS:-250} ms). Stop: scripts/run-s32z2-demo.sh --down"
