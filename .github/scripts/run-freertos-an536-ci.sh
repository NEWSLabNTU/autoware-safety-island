#!/usr/bin/env bash
# FreeRTOS AN536 runtime CI — the EMULATED Cortex-R52 lane (phase-6 A6).
#
# This is the lane that gives the ARMv8-R code path runtime coverage without
# hardware. The S32Z2 lane compiles the same controller for the same CPU but
# can only be LINKED here: no emulator models the S32Z270 RTU, so until a board
# exists nothing proves that code ever ran. QEMU's mps3-an536 is a dual
# Cortex-R52 with a LAN9118, and nano-ros phase-385's board bundle boots on it —
# so the same image shape that will one day be flashed to silicon is executed on
# every CI run.
#
# Every run is `nros run <image> --expect <line>... --timeout N`; nothing here
# starts QEMU or greps its output by hand.
#
# What it proves: the R52 image boots (EL2->EL1, GICv3, generic-timer tick),
# lwIP comes up over the emulated NIC, the nros entry constructs the controller
# with its launch-seeded parameters and real-time tier, and the control loop
# spins. What it does NOT prove: NETC, the S32 Config Tools PBcfg, the licensed
# GCC/ARM_CR52_GIC port, the S32Z270 memory map, or real-time timing — those
# stay bench-gated (ASI phase-4 W5.b item 5).

set -euo pipefail

ROOT_DIR="${GITHUB_WORKSPACE:-$(pwd)}"
NROS="${ROOT_DIR}/modules/nros"

source "${ROOT_DIR}/.github/scripts/ci-helpers.sh"

cd "${ROOT_DIR}"

echo "Phase 0 - nano-ros provisioning (CLI, the boards' toolchains and sources)"
nros_cli_select
# The board plan brings, from the nano-ros SDK store, what a stock runner
# lacks, so CI matches what a developer gets locally:
#
#   * QEMU >= 9.0 -- mps3-an536 does not exist before it, and Ubuntu 22.04 ships
#     6.2. The store's build is 11.0.0.
#   * arm-none-eabi-gcc 13.2 -- the system 10.3 REJECTS the entry codegen's C++
#     designated initializers, which fails deep in the build with an error that
#     reads as a codegen bug rather than a toolchain-age one (the same trap
#     build.sh's SDK-first PATH order exists to avoid).
#   * the FreeRTOS kernel, lwIP, Cyclone DDS and corrosion.
#
# Plus zenoh for the test entries' census host. See nros_provision in
# ci-helpers.sh.
nros_provision mps3-an536-freertos:cyclonedds s32z270-freertos:cyclonedds linux:cyclonedds linux:zenoh

# The image's build environment: message sources from the ROS / Autoware
# install (AMENT_PREFIX_PATH). nano-ros reads no NROS_REPO_DIR: the CLI the
# build runs names its own nano-ros SDK, and nros_provision above fetches
# that SDK's sources (FreeRTOS kernel, lwIP, Cyclone DDS).
source_ament_env
export CMAKE_PREFIX_PATH=""

echo "Phase 1 - AN536 (emulated Cortex-R52) controller build"
( cd "${ROOT_DIR}/actuation_module" && "${NROS_CLI}" build controller_bringup:an536 )

# nros build ran `nros configure` before the cmake configure; this asserts
# nothing it writes is missing or stale afterwards (nano-ros's CI hook for the
# same check).
echo "Phase 1b - nros configure --check"
( cd "${ROOT_DIR}/actuation_module" && "${NROS_CLI}" configure --check . )

# `nros run` boots the image on the board's runner (QEMU mps3-an536 from the
# SDK store, semihosting console, lwIP over the LAN9118) and passes once every
# --expect line has appeared:
#   - Network ready: lwIP is up, which also proves the scheduler and tick run
#     (the netif bring-up waits on FreeRTOS delays);
#   - the boot markers and "is Live";
#   - DDS_ONLY: the bringup's seeded control_output reached the node
#     (launch-parameter seeding end to end, on the cross target);
#   - the [tasks.control] real-time model reached the board's scheduler;
#   - no Autoware upstream here, so the loop takes the not-ready path every
#     cycle, and the supervisor (vp_si_control_contract) publishes HOLD there;
#   - the stamp clock line of the first control cycle. The image's
#     [knobs.clock] source is `board`, the island's SNTP task asking the
#     image's gateway on port 12123; QEMU's user network forwards the gateway
#     (10.0.2.2) to this host's loopback, so the demo responder serves it
#     here. nano-ros resolves the source after the network is up, so the
#     verdict line says `board`, the first cycle stamps absolute, and the
#     sync line names source 3 (board);
#   - the board re-ask (nano-ros issue 2866, closing 0772): the responder
#     steps its time by +1000 s 15 s after its first answer, and the island,
#     re-asking its board hook every 2 s (clock.board_resync_interval_ms),
#     says "Stamp clock moved: +1000 s" once its stamps follow. The island
#     rounds the move to whole seconds, and the guest's clock and the first
#     sync's latency put it within a second of the step (+999 s from
#     nros-nightly-2026-12-27.2 on, whose ARMv8-R platform clock reads the
#     generic timer), so 999 to 1001 s pass.
# The S32Z270 hardware image ([image.s32z2], the island's board
# asi-s32z270-rtd) needs the NXP software, which CI never has. Its link-only
# twin builds the same controller for the same Cortex-R52 on nano-ros's
# s32z270-freertos board, so a change that breaks the ARMv8-R link of the
# S32Z2 image's code is caught here. It does not boot (no NXP port, no NETC).
echo "Phase 1c - S32Z2 link-only controller build"
( cd "${ROOT_DIR}/actuation_module" && "${NROS_CLI}" build controller_bringup:s32z2-linkonly )

echo "Phase 2 - runtime smoke on QEMU (nros run)"
python3 "${ROOT_DIR}/scripts/sntp-server.py" --bind 127.0.0.1 --port 12123 \
    --step-seconds 1000 --step-after-seconds 15 &
SNTP_PID=$!
trap 'kill "${SNTP_PID}" 2>/dev/null || true' EXIT
( cd "${ROOT_DIR}/actuation_module" && "${NROS_CLI}" run controller_bringup:an536 --timeout 90 \
    --expect "Network ready" \
    --expect "nros: wall clock from board" \
    --expect "Stamp clock:" \
    --expect "Stamp clock: absolute" \
    --expect "nano-ros wall clock synced, source 3" \
    --expect "Starting Controller Node" \
    --expect "Controller Node Started" \
    --expect "Actuation Safety Island is Live" \
    --expect "Control command output mode: DDS_ONLY" \
    --expect "sched task priority set sched_task=\`control\`" \
    --expect "Supervision mode: si" \
    --expect "Control is skipped since input data is not ready." \
    --expect "Stamp clock moved: +" )
kill "${SNTP_PID}" 2>/dev/null || true
AN536_CONSOLE="${ROOT_DIR}/actuation_module/build/nros/run/controller_bringup_an536/console.log"
if ! grep -Eq 'Stamp clock moved: \+(999|1000|1001) s' "${AN536_CONSOLE}"; then
    echo "AN536 smoke: the stamp clock did not move by the responder's +1000 s step:" >&2
    grep 'Stamp clock moved' "${AN536_CONSOLE}" >&2 || true
    exit 1
fi
echo "AN536 smoke OK: R52 boot + lwIP + controller markers + control-loop spin"

# The test programs, each a nano-ros component (src/asi_tests) launched by
# a bringup of its own (src/<program>_bringup), on the same board; nano-ros
# generates each image's entry, as for the controller.
echo "Phase 3 - unit test on QEMU (nros run)"
( cd "${ROOT_DIR}/actuation_module" && \
    "${NROS_CLI}" build unit_test_bringup:unit-test-an536 && \
    "${NROS_CLI}" run unit_test_bringup:unit-test-an536 --timeout 120 \
      --expect "=== All Tests Passed ===" )

echo "Phase 4 - DDS loopback test on QEMU (nros run)"
( cd "${ROOT_DIR}/actuation_module" && \
    "${NROS_CLI}" build dds_loopback_test_bringup:dds-loopback-an536 && \
    "${NROS_CLI}" run dds_loopback_test_bringup:dds-loopback-an536 --timeout 120 \
      --expect "Starting DDS loopback test" \
      --expect "STEERING REPORT" \
      --expect "DDS loopback test passed" )

echo "FreeRTOS AN536 (emulated Cortex-R52) runtime validation OK"
