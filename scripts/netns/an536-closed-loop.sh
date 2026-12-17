#!/usr/bin/env bash
# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# Runs INSIDE the throwaway container scripts/run-an536-netns-demo.sh starts
# (its own network namespace: lo plus the tap made here). It brings up the
# AN536 closed loop with nothing on the host network:
#
#   QEMU mps3-an536 (the island, DDS domain 2) -- tap1 (10.0.2.2/24)
#     -- domain_bridge (2 <-> 1) -- Autoware planning simulator (domain 1, lo)
#
# The image keeps the board's QEMU user-network addressing (guest 10.0.2.15,
# gateway 10.0.2.2), so the tap takes the gateway's address: the island's
# SNTP task asks it on port 12123, and its DDS locators are on that subnet.
# Domain 1 is pinned to lo, so Autoware's traffic never reaches the island's
# emulated NIC; only the bridged topics cross onto tap1.
#
# Environment (set by the host script):
#   ASI_ROOT          the repository, mounted read-only
#   ISLAND_ELF        the an536 controller image
#   QEMU_BIN          qemu-system-arm (>= 9.0, mps3-an536)
#   LOG_DIR           a writable directory for the logs
#   DEMO_SECONDS      how long to measure control_cmd on domain 1 (default 25)

set -euo pipefail

ASI_ROOT="${ASI_ROOT:?}"
ISLAND_ELF="${ISLAND_ELF:?}"
QEMU_BIN="${QEMU_BIN:?}"
LOG_DIR="${LOG_DIR:?}"
DEMO_SECONDS="${DEMO_SECONDS:-25}"
TAP=tap1
TAP_CIDR=10.0.2.2/24
TAP_HOST_IP=10.0.2.2
BOOT_MARKER="Actuation Safety Island is Live"
BOOT_TIMEOUT_S=200

say()  { echo "[an536-netns] $*"; }
die()  { echo "[an536-netns] $*" >&2; exit 1; }

pids=()
cleanup() {
  local p
  for p in "${pids[@]}"; do
    kill "${p}" 2>/dev/null || true
  done
  wait 2>/dev/null || true
}
trap cleanup EXIT

# ---- the network: lo (domain 1) and tap1 (domain 2) ----
ip link set lo up
# Cyclone needs a multicast-capable interface for SPDP; lo is not one by
# default.
ip link set lo multicast on
ip tuntap add dev "${TAP}" mode tap
ip addr add "${TAP_CIDR}" dev "${TAP}"
ip link set "${TAP}" up
say "${TAP} ${TAP_CIDR} up; lo multicast on"

# ---- DDS: domain 1 on lo, domain 2 on tap1, demo sizing kept ----
cat > /tmp/cyclonedds-netns.xml <<EOF
<?xml version="1.0" encoding="UTF-8" ?>
<CycloneDDS xmlns="https://cdds.io/config">
  <Domain id="1">
    <General>
      <AllowMulticast>spdp</AllowMulticast>
      <MaxMessageSize>1400B</MaxMessageSize>
      <Interfaces>
        <NetworkInterface autodetermine="false" name="lo" multicast="true"/>
      </Interfaces>
    </General>
    <Sizing>
      <ReceiveBufferSize>16384B</ReceiveBufferSize>
      <ReceiveBufferChunkSize>2048B</ReceiveBufferChunkSize>
    </Sizing>
    <Discovery><ParticipantIndex>none</ParticipantIndex></Discovery>
  </Domain>
  <Domain id="2">
    <General>
      <AllowMulticast>spdp</AllowMulticast>
      <Interfaces>
        <NetworkInterface autodetermine="false" name="${TAP}" multicast="true"/>
      </Interfaces>
    </General>
    <Sizing>
      <ReceiveBufferSize>16384B</ReceiveBufferSize>
      <ReceiveBufferChunkSize>2048B</ReceiveBufferChunkSize>
    </Sizing>
    <Discovery><ParticipantIndex>none</ParticipantIndex></Discovery>
  </Domain>
</CycloneDDS>
EOF
export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp
export ROS_DOMAIN_ID=1
# The released domain-2 contract file last, as the demo loads it.
export CYCLONEDDS_URI="file:///tmp/cyclonedds-netns.xml,file://${ASI_ROOT}/demo/bridge/cyclonedds-domain2.xml"

set +u
# shellcheck disable=SC1091
source /opt/ros/humble/setup.bash
# shellcheck disable=SC1091
source /opt/autoware/setup.bash
set -u

# ---- the island's wall clock ----
python3 "${ASI_ROOT}/scripts/sntp-server.py" --bind "${TAP_HOST_IP}" --port 12123 \
  > "${LOG_DIR}/sntp.log" 2>&1 &
pids+=("$!")

# ---- the island first: booting into a live domain-2 graph is the case
#      phase-6 records as failing, so it comes up alone ----
# -netdev hubport is not optional: without it host-to-guest frames are
# never delivered (nano-ros issue 0830).
say "booting the island on QEMU mps3-an536"
"${QEMU_BIN}" -machine mps3-an536 -nographic \
  -icount shift=auto \
  -semihosting-config enable=on,target=native -kernel "${ISLAND_ELF}" \
  -net nic,model=lan9118 -net tap,ifname="${TAP}",script=no,downscript=no \
  -netdev hubport,id=h0,hubid=0 > "${LOG_DIR}/island.log" 2>&1 &
island_pid=$!
pids+=("${island_pid}")
for ((i = 0; i < BOOT_TIMEOUT_S; i++)); do
  grep -q "${BOOT_MARKER}" "${LOG_DIR}/island.log" 2>/dev/null && break
  kill -0 "${island_pid}" 2>/dev/null || die "QEMU exited early; see island.log"
  sleep 1
done
grep -q "${BOOT_MARKER}" "${LOG_DIR}/island.log" || die "no '${BOOT_MARKER}' in ${BOOT_TIMEOUT_S} s; see island.log"
say "island is live"

# ---- the bridge and the planning simulator ----
ros2 run domain_bridge domain_bridge --wait-for-publisher false \
  "${ASI_ROOT}/demo/bridge/bridge-config.yaml" > "${LOG_DIR}/bridge.log" 2>&1 &
pids+=("$!")

ros2 launch autoware_launch planning_simulator.launch.xml \
  map_path:="${ASI_ROOT}/demo/map/sample-map-planning" \
  vehicle_model:=sample_vehicle sensor_model:=sample_sensor_kit \
  control_module_preset:=safety_island rviz:=false \
  > "${LOG_DIR}/autoware.log" 2>&1 &
pids+=("$!")

# ---- seed ego + goal (run-tap-demo.sh's pair: the e-stop closed loop) ----
INITIALPOSE='{header: {frame_id: map}, pose: {pose: {position: {x: 3722.16, y: 73723.1, z: 0.0}, orientation: {z: 0.777, w: 0.629}}}}'
GOALPOSE='{header: {frame_id: map}, pose: {position: {x: 3715.9, y: 73752.5, z: 0.0}, orientation: {z: 0.777, w: 0.629}}}'
say "waiting for the planning simulator"
for ((i = 0; i < 90; i++)); do
  ros2 topic list 2>/dev/null | grep -q /initialpose && break
  sleep 2
done
ok=0
for ((i = 0; i < 10; i++)); do
  ros2 topic pub --once /initialpose geometry_msgs/msg/PoseWithCovarianceStamped "${INITIALPOSE}" >/dev/null || true
  if timeout 8 ros2 topic echo --once /localization/kinematic_state >/dev/null 2>&1; then ok=1; break; fi
done
((ok)) || die "initialpose never accepted; see autoware.log"
ok=0
for ((i = 0; i < 10; i++)); do
  ros2 topic pub --once /planning/mission_planning/goal geometry_msgs/msg/PoseStamped "${GOALPOSE}" >/dev/null || true
  if timeout 8 ros2 topic echo --once /planning/trajectory >/dev/null 2>&1; then ok=1; break; fi
done
((ok)) || die "the goal produced no trajectory; see autoware.log"
say "ego + goal seeded; trajectory streaming"

# ---- verify: the island's control_cmd reaches Autoware on domain 1 ----
say "measuring /control/trajectory_follower/control_cmd on domain 1 for ${DEMO_SECONDS} s"
hz="$(timeout "${DEMO_SECONDS}" ros2 topic hz /control/trajectory_follower/control_cmd 2>&1 | tail -4 || true)"
echo "${hz}" | tee "${LOG_DIR}/control_cmd_hz.txt"
kill -0 "${island_pid}" 2>/dev/null || die "the island died during the run; see island.log"
echo "${hz}" | grep -q "average rate" || die "no control_cmd on domain 1; see island.log and bridge.log"
say "CLOSED LOOP OK"
