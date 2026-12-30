#! /usr/bin/env bash

# Copyright (c) 2025, Arm Limited.
# SPDX-License-Identifier: Apache-2.0
#
# Build script for supported Autoware Safety Island runtime targets.
#
# This script builds Zephyr and FreeRTOS runtime targets.
#
# Usage: ./build.sh [OPTIONS]

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

# Root directory
ROOT_DIR=$(dirname "$(realpath "$0")")
set -e
set -u
CYCLONEDDS_TARGET_BUILD_DIR=${CYCLONEDDS_TARGET_BUILD_DIR:-"${ROOT_DIR}/build/cyclonedds_target"}
CYCLONEDDS_TARGET_PREFIX=${CYCLONEDDS_TARGET_PREFIX:-"${ROOT_DIR}/build/cyclonedds_target_out"}

# Build options
BUILD_TEST_FLAG=0
BUILD_DIR="build/actuation_module"
BUILD_DIR_SET=0
BUILD_PLATFORM="zephyr-fvp"
BUILD_PLATFORM_SET=0
NETWORK_PROFILE="default"
TRACE_ENABLED=0
TRACE_STATS_ENABLED=0
TRACE_RING_ENABLED=0
RUNTIME_TARGET_LIST=("zephyr-fvp" "zephyr-s32z" "freertos-posix" "freertos-posix-carla" "freertos-posix-vp" "freertos-posix-vp-command" "freertos-s32z2" "freertos-s32z2-linkonly" "freertos-an536")
# -t names a Zephyr board; which one each platform builds is not listed here
# but looked up (zephyr_west_board): the platform's base image in
# controller_bringup/system.toml names its nano-ros board, and that board's
# nros-board.toml names the west board. ZEPHYR_TARGET_ALIASES keeps the
# pre-HWMv2 ids older docs and scripts pass.
ZEPHYR_PLATFORM_IMAGES=("zephyr-fvp:fvp" "zephyr-s32z:s32z")
ZEPHYR_TARGET_ALIASES=("fvp_baser_aemv8r_smp:zephyr-fvp" "s32z270dc2_rtu0_r52@D:zephyr-s32z")
ZEPHYR_TARGET=""
ZEPHYR_TARGET_PLATFORM=""
ZEPHYR_TARGET_SET=0

function usage() {
  echo -e "${GREEN}Usage: $0 [OPTIONS]${NC}"
  echo -e "------------------------------------------------"
  echo -e "${GREEN}    --platform         ${NC}Runtime target: ${RUNTIME_TARGET_LIST[*]}."
  echo -e "${GREEN}                         default: zephyr-fvp.${NC}"
  echo -e "${GREEN}    --network          ${NC}Network profile: default, tap. tap is valid for zephyr-fvp."
  echo -e "${GREEN}    -t                 ${NC}Zephyr west board; picks the zephyr-* platform that builds it."
  echo -e "${GREEN}                         ${NC}$(zephyr_target_help)"
  echo -e "${GREEN}    -d                 ${NC}Build directory. Default: ${BUILD_DIR}."
  echo -e "${GREEN}    --trace-stats      ${NC}Thread runtime scheduling statistics only (no CTF)."
  echo -e "${GREEN}    --trace-ring       ${NC}CTF into an overwrite-oldest RAM ring (flight recorder)."
  echo -e "${GREEN}    --trace            ${NC}Zephyr FVP only: build with CTF tracing + thread runtime"
  echo -e "${GREEN}                         stats, streaming the trace to uart1. See"
  echo -e "${GREEN}                         documentation/design/rt_evaluation_zephyr.rst.${NC}"
  echo -e "${GREEN}    --run              ${NC}Zephyr only: start the model for an already-built -d"
  echo -e "${GREEN}                         directory, in the same environment the build had.${NC}"
  echo -e "${GREEN}    -c                 ${NC}Clean all builds and exit."
  echo -e "${GREEN}    -h                 ${NC}Display the usage and exit."
  echo ""
  echo -e "${GREEN}    Optional arguments to build test programs:${NC}"
  echo -e "${GREEN}    --unit-test        ${NC}Build the unit test program (Zephyr FVP; elsewhere nros run unit_test_bringup:unit-test-<board>)."
  echo -e "${GREEN}    --dds-publisher    ${NC}Build DDS publisher test program."
  echo -e "${GREEN}    --dds-subscriber   ${NC}Build DDS subscriber test program."
  echo -e "${GREEN}    --can-output-test  ${NC}Build CAN output test program (freertos-posix: the"
  echo -e "${GREEN}                       ${NC}controller image plus the can_vcan_sender host program)."
  echo -e "${GREEN}    --dds-loopback-test${NC}Build the Zephyr DDS loopback test program (--trace-stats:"
  echo -e "${GREEN}                       ${NC}its dds-loopback-fvp-stats image)."
  echo -e "${GREEN}                       ${NC}The unit and DDS loopback tests are images on every board:"
  echo -e "${GREEN}                       ${NC}actuation_module/src/test_bringup (nros run <program>_bringup:<board>)."
  echo ""
  echo -e "${GREEN}    Runtime target matrix:${NC}"
  echo -e "    zephyr-fvp       Zephyr on Arm FVP for local validation / AVH."
  echo -e "    zephyr-s32z      Zephyr on S32Z hardware."
  echo -e "    freertos-posix   FreeRTOS POSIX runtime for local validation."
  echo -e "    freertos-posix-carla  The POSIX runtime bound to the CARLA ego (integration/carla)."
  echo -e "    freertos-posix-vp     The POSIX runtime in SI_CONTROL with VisionPilot's reference."
  echo -e "    freertos-posix-vp-command  The POSIX runtime in VP_CONTROL (VisionPilot's command, checked)."
  echo -e "    freertos-s32z2   FreeRTOS on S32Z2 hardware: the island's board asi-s32z270-rtd,"
  echo -e "                     built against the NXP software (S32_RTD_PATH, FREERTOS_PATH, LWIP_PATH,"
  echo -e "                     S32CT_GENERATED_DIR; documentation/roadmap/phase-16-s32z2-board-package.md)."
  echo -e "    freertos-s32z2-linkonly  The same controller on nano-ros's s32z270-freertos board:"
  echo -e "                     no NXP software, links but does not boot (CI)."
  echo -e "    freertos-an536   FreeRTOS on QEMU mps3-an536 (emulated Cortex-R52; phase-6)."
  echo ""
  echo -e "${GREEN}    Examples:${NC}"
  echo -e "    $0 --platform zephyr-fvp --network tap -d build/zephyr-fvp-tap"
  echo -e "    $0 --platform freertos-posix -d build/freertos-posix"
  echo -e "    $0 --platform freertos-s32z2 -d build/freertos-s32z2"
}

function require_arg() {
  local option="$1"
  local value="${2:-}"
  if [ -z "${value}" ]; then
    echo -e "${RED}${option} requires an argument${NC}" 1>&2
    exit 1
  fi
}

# The west board a zephyr-* platform builds: its base image's `board` in
# controller_bringup/system.toml, then that board's [board.zephyr] west_board
# in the nano-ros board crates or the island's board packages.
function zephyr_west_board() {
  local image="$1" board toml
  board="$(awk -v img="[image.${image}]" '
    $0 == img { in_img = 1; next }
    /^\[/ { in_img = 0 }
    in_img && $1 == "board" { gsub(/"/, "", $3); print $3; exit }
  ' "${ROOT_DIR}/actuation_module/src/controller_bringup/system.toml")"
  [ -n "${board}" ] || return 1
  toml="$(grep -rlE --include=nros-board.toml "^names *= *\[[^]]*\"${board}\"" \
    "${ROOT_DIR}/modules/nros/packages/boards" "${ROOT_DIR}/actuation_module/board_packages" 2>/dev/null | head -1)"
  [ -n "${toml}" ] || return 1
  awk '
    /^\[board\.zephyr\]/ { in_z = 1; next }
    /^\[/ { in_z = 0 }
    in_z && $1 == "west_board" { gsub(/"/, "", $3); print $3; exit }
  ' "${toml}"
}

function zephyr_target_help() {
  local entry platform west
  for entry in "${ZEPHYR_PLATFORM_IMAGES[@]}"; do
    platform="${entry%%:*}"
    west="$(zephyr_west_board "${entry#*:}" || true)"
    printf '%s -> %s; ' "${west:-?}" "${platform}"
  done
  printf 'also %s.' "${ZEPHYR_TARGET_ALIASES[*]%%:*}"
}

function validate_zephyr_target() {
  local target="$1" entry west
  for entry in "${ZEPHYR_PLATFORM_IMAGES[@]}"; do
    west="$(zephyr_west_board "${entry#*:}" || true)"
    if [ -n "${west}" ] && [ "${west}" = "${target}" ]; then
      ZEPHYR_TARGET_PLATFORM="${entry%%:*}"
      return 0
    fi
  done
  for entry in "${ZEPHYR_TARGET_ALIASES[@]}"; do
    if [ "${entry%:*}" = "${target}" ]; then
      ZEPHYR_TARGET_PLATFORM="${entry##*:}"
      return 0
    fi
  done

  echo -e "${RED}Invalid Zephyr target: ${target}${NC}\n" 1>&2
  echo -e "${YELLOW}Valid targets: $(zephyr_target_help)${NC}" 1>&2
  exit 1
}

function parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --help|-h)
        usage
        exit 0
        ;;
      --platform)
        require_arg "$1" "${2:-}"
        BUILD_PLATFORM="$2"
        BUILD_PLATFORM_SET=1
        shift 2
        ;;
      --network)
        require_arg "$1" "${2:-}"
        NETWORK_PROFILE="$2"
        shift 2
        ;;
      --run)
        # Start the model for an ALREADY-BUILT -d directory, in the same
        # environment a build gets. See ZEPHYR_RUN_ONLY in
        # build_zephyr_actuation_module for why the run has to come from here.
        ZEPHYR_RUN_ONLY=1
        shift
        ;;
      --unit-test)
        BUILD_TEST_FLAG=1
        shift
        ;;
      --dds-publisher)
        BUILD_TEST_FLAG=2
        shift
        ;;
      --dds-subscriber)
        BUILD_TEST_FLAG=3
        shift
        ;;
      --can-output-test)
        BUILD_TEST_FLAG=4
        shift
        ;;
      --dds-loopback-test)
        BUILD_TEST_FLAG=5
        shift
        ;;
      --trace)
        TRACE_ENABLED=1
        shift
        ;;
      --trace-ring)
        # Implies --trace: the ring chooses WHERE the stream goes, it does not
        # turn tracing on.
        TRACE_ENABLED=1
        TRACE_RING_ENABLED=1
        shift
        ;;
      --trace-stats)
        TRACE_STATS_ENABLED=1
        shift
        ;;
      -t)
        require_arg "$1" "${2:-}"
        validate_zephyr_target "$2"
        ZEPHYR_TARGET="$2"
        ZEPHYR_TARGET_SET=1
        shift 2
        ;;
      -d)
        require_arg "$1" "${2:-}"
        BUILD_DIR="$2"
        BUILD_DIR_SET=1
        shift 2
        ;;
      -c)
        clean
        exit 0
        ;;
      *)
        echo -e "${RED}Invalid option: $1${NC}\n" 1>&2
        usage
        exit 1
        ;;
    esac
  done
}

function normalize_platform() {
  if [ "${BUILD_PLATFORM_SET}" = "0" ] && [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
    BUILD_PLATFORM="${ZEPHYR_TARGET_PLATFORM}"
  fi

  case "${BUILD_PLATFORM}" in
    zephyr-fvp)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ] && [ "${ZEPHYR_TARGET_PLATFORM}" != "zephyr-fvp" ]; then
        echo -e "${RED}--platform zephyr-fvp conflicts with -t ${ZEPHYR_TARGET}${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/zephyr-fvp"
      fi
      ;;
    zephyr-s32z)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ] && [ "${ZEPHYR_TARGET_PLATFORM}" != "zephyr-s32z" ]; then
        echo -e "${RED}--platform zephyr-s32z conflicts with -t ${ZEPHYR_TARGET}${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/zephyr-s32z"
      fi
      ;;
    freertos-posix)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/freertos-posix"
      fi
      ;;
    freertos-posix-carla)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/freertos-posix-carla"
      fi
      ;;
    freertos-posix-vp)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/freertos-posix-vp"
      fi
      ;;
    freertos-posix-vp-command)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/freertos-posix-vp-command"
      fi
      ;;
    freertos-s32z2|freertos-s32z2-linkonly)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/${BUILD_PLATFORM}"
      fi
      ;;
    freertos-an536)
      if [ "${ZEPHYR_TARGET_SET}" = "1" ]; then
        echo -e "${RED}-t is only valid for Zephyr platforms${NC}" 1>&2
        exit 1
      fi
      if [ "${BUILD_DIR_SET}" = "0" ]; then
        BUILD_DIR="build/freertos-an536"
      fi
      ;;
    *)
      echo -e "${RED}Invalid platform: ${BUILD_PLATFORM}${NC}" 1>&2
      echo -e "${YELLOW}Valid platforms: ${RUNTIME_TARGET_LIST[*]}${NC}" 1>&2
      exit 1
      ;;
  esac

  if [ "${NETWORK_PROFILE}" != "default" ] && [ "${NETWORK_PROFILE}" != "tap" ]; then
    echo -e "${RED}Invalid network profile: ${NETWORK_PROFILE}${NC}" 1>&2
    echo -e "${YELLOW}Valid network profiles: default tap${NC}" 1>&2
    exit 1
  fi

  if [ "${NETWORK_PROFILE}" = "tap" ] && [ "${BUILD_PLATFORM}" != "zephyr-fvp" ]; then
    echo -e "${RED}--network tap is only valid for --platform zephyr-fvp${NC}" 1>&2
    exit 1
  fi

  if [ "${BUILD_PLATFORM#freertos-s32z2}" != "${BUILD_PLATFORM}" ] && [ "${BUILD_TEST_FLAG}" != "0" ]; then
    echo -e "${RED}Test build options are not supported for --platform ${BUILD_PLATFORM}${NC}" 1>&2
    exit 1
  fi
}

function clean() {
  rm -rf "${ROOT_DIR}"/build "${ROOT_DIR}"/install
}

function require_nros_checkout() {
  if [ ! -d "${ROOT_DIR}"/modules/nros ]; then
    echo -e "${RED}nano-ros checkout missing at modules/nros.${NC}" 1>&2
    echo -e "${YELLOW}Run \`west update\` to fetch nano-ros from the manifest.${NC}" 1>&2
    exit 1
  fi
}

# The nros CLI: the released one actuation_module/nros-toolchain.toml pins.
# See scripts/nros-cli.sh.
# shellcheck source=scripts/nros-cli.sh
. "${ROOT_DIR}/scripts/nros-cli.sh"

# The message sources (AMENT_PREFIX_PATH): the caller's sourced ROS 2 and
# Autoware environment, as for any ROS build (`. /opt/autoware/setup.bash` in
# the devcontainer). nano-ros generates the bindings from it and names a
# missing package itself.
function require_ament_env() {
  if [ -z "${AMENT_PREFIX_PATH:-}" ]; then
    echo -e "${RED}AMENT_PREFIX_PATH is empty: source your ROS 2 Humble + Autoware setup.bash (devcontainer: . /opt/autoware/setup.bash).${NC}" 1>&2
    exit 1
  fi
}

# --run: start the model for an ALREADY-BUILT -d directory. Needs only the
# build dir and ARMFVP_BIN_PATH, so it runs BEFORE anything that touches
# cargo. It used to run after the CLI build, and that "~0.1 s no-op" waits
# on the shared ~/.cargo package-cache lock whenever another session's build
# or test holds it: a model launch that needs no compiler at all sat blocked
# on one for as long as the other session kept it.
function run_zephyr_model() {
  if [ ! -f "${BUILD_DIR}/zephyr/zephyr.elf" ]; then
    echo -e "${RED}--run: no ELF at ${BUILD_DIR}/zephyr/zephyr.elf — build first.${NC}" 1>&2
    exit 1
  fi
  local ninja_file="${BUILD_DIR}/build.ninja"
  if [ ! -f "${ninja_file}" ]; then
    echo -e "${RED}--run: no build.ninja in ${BUILD_DIR}.${NC}" 1>&2
    exit 1
  fi
  # The `run_armfvp` custom command, verbatim: `cd <dir> && <fvp> -C ... -a elf`.
  # Ninja escapes `$` as `$$` and a literal space in a path as `$ `; undo both.
  local run_cmd
  run_cmd="$(awk '/Custom command for zephyr\/CMakeFiles\/run_armfvp/{f=1} f && /^  COMMAND = /{sub(/^  COMMAND = /,""); print; exit}' \
             "${ninja_file}" | sed 's/\$\$/$/g; s/\$ / /g')"
  if [ -z "${run_cmd}" ]; then
    echo -e "${RED}--run: no run_armfvp command in ${ninja_file}.${NC}" 1>&2
    echo -e "${YELLOW}The board's run target is what supplies the model command line.${NC}" 1>&2
    exit 1
  fi
  # ARMFVP-NOTFOUND is what cmake records when no model was on PATH at
  # CONFIGURE time. Substitute the one resolved now rather than failing with
  # a shell "command not found", which says nothing about the cause.
  if [ "${run_cmd#*ARMFVP-NOTFOUND}" != "${run_cmd}" ]; then
    if [ -n "${ARMFVP_BIN_PATH:-}" ] && [ -x "${ARMFVP_BIN_PATH}/FVP_BaseR_AEMv8R" ]; then
      run_cmd="${run_cmd//ARMFVP-NOTFOUND/${ARMFVP_BIN_PATH}/FVP_BaseR_AEMv8R}"
    else
      echo -e "${RED}--run: this build dir was configured with no FVP on PATH${NC}" 1>&2
      echo -e "${YELLOW}(cmake recorded ARMFVP-NOTFOUND). Set ARMFVP_BIN_PATH, or rebuild"\
" with the model installed.${NC}" 1>&2
      exit 1
    fi
  fi
  echo -e "${GREEN}Starting the model for ${BUILD_DIR}...${NC}"
  # Subshell: the recorded command begins with a `cd`, and that must not
  # follow us back into the rest of this script.
  ( eval "${run_cmd}" )
}

# The Zephyr environment every Zephyr build gets: the host nros CLI (on
# PATH, scripts/nros-cli.sh), the message prefixes and nano-ros's checkout.
# Shared by the controller images and the test programs. The FVP model
# parameters are not here: a controller image's come from its rows
# (build_zephyr_controller), a test program's from build_zephyr_test.
function zephyr_env() {
  require_nros_checkout
  nros_cli_select || exit 1
  NROS_CLI_BIN="${NROS_CLI}"
  # The Zephyr module's Cyclone DDS is a checkout source in the release's
  # tree, provisioned on first use. Idempotent.
  ( cd "${ROOT_DIR}/actuation_module" && "${NROS_CLI}" setup --source cyclonedds-src ) || exit 1
  # CMAKE_PREFIX_PATH stays cleared (host ROS cmake packages must not leak
  # into the cross build); AMENT_PREFIX_PATH resolves the messages.
  export CMAKE_PREFIX_PATH=""
  require_ament_env
  # The Zephyr module resolves the codegen tool, the SDK store and its own
  # nano-ros through the CLI on PATH (nano-ros reads no NROS_REPO_DIR).
}

# The bringup image a controller build is: [image.<id>] in
# actuation_module/src/controller_bringup/system.toml.
function zephyr_image_id() {
  if [ "${BUILD_PLATFORM}" = "zephyr-s32z" ]; then
    if [ "${TRACE_ENABLED}" = "1" ] || [ "${TRACE_STATS_ENABLED}" = "1" ]; then
      echo -e "${RED}--trace / --trace-stats are FVP images only.${NC}" 1>&2
      exit 1
    fi
    echo "s32z"
    return
  fi
  local id="fvp"
  if [ "${NETWORK_PROFILE}" = "tap" ]; then
    id="${id}-tap"
  fi
  if [ "${TRACE_RING_ENABLED}" = "1" ]; then
    id="${id}-trace-ring"
  elif [ "${TRACE_ENABLED}" = "1" ]; then
    id="${id}-trace"
  elif [ "${TRACE_STATS_ENABLED}" = "1" ]; then
    id="${id}-stats"
  fi
  echo "${id}"
}

# The controller images: `nros build <image>` generates the west application
# from the image row (board, domain, os_config fragments, sizing knobs) and
# runs west on it, into the -d directory.
function build_zephyr_controller() {
  local image
  image="$(zephyr_image_id)"
  # The FVP model parameters are the image's: fvp-aemv8r-smp's
  # [board.run.fvp] params (the SMSC 91C111 NIC, promiscuous), then the
  # image's [image.<id>.run] nic (the tap images: tap0) and run.fvp params
  # (the trace images: uart1 into trace.ctf). nros build hands them to
  # armfvp.cmake at configure (nano-ros issue 2629), and `--run` replays the
  # run target it writes. So the TAP name is the rows' too.
  if [ "${NETWORK_PROFILE}" = "tap" ] && [ "${FVP_TAP_INTERFACE:-tap0}" != "tap0" ]; then
    echo -e "${RED}FVP_TAP_INTERFACE=${FVP_TAP_INTERFACE}: a controller image names its TAP in${NC}" 1>&2
    echo -e "${RED}controller_bringup/system.toml ([image.${image}] run.nic); change it there.${NC}" 1>&2
    exit 1
  fi
  if [ "${TRACE_ENABLED}" = "1" ] && [ "${TRACE_RING_ENABLED}" != "1" ]; then
    echo -e "${GREEN}Tracing enabled: CTF stream -> $(realpath -m "${BUILD_DIR}")/trace.ctf${NC}"
  fi
  echo -e "${GREEN}Building Zephyr controller image (nros build ${image})...${NC}"
  local build_dir
  build_dir="$(realpath -m "${BUILD_DIR}")"
  # West's own options go before the CMake ones; nros build routes each.
  local native=(-d "${build_dir}" -p auto
    -DEXTRA_CFLAGS=-Wno-error -DEXTRA_CXXFLAGS=-Wno-error)
  ( cd "${ROOT_DIR}/actuation_module" && \
      "${NROS_CLI_BIN}" build "controller_bringup:${image}" -- "${native[@]}" )
}

# The Zephyr test programs (--unit-test, --dds-publisher, --dds-subscriber,
# --can-output-test, --dds-loopback-test) are images of their own:
# actuation_module/src/test_bringup/<program>_bringup launches the program,
# a nano-ros component under src/asi_tests, and nano-ros generates the entry.
# `nros build <program>_bringup:<image>` builds the image --network and
# --trace-stats pick (<prefix>-fvp[-tap|-stats]; image ids are unique across
# the workspace) into the -d directory. Its Kconfig is the controller images'
# fragments, so a test runs on the configuration the controller ships with.
function build_zephyr_test() {
  local programs=("" unit_test dds_pub_test dds_sub_test can_output_test dds_loopback_test)
  local prefixes=("" unit-test dds-pub dds-sub can-output dds-loopback)
  local program="${programs[${BUILD_TEST_FLAG}]}"
  local bringup_dir="${ROOT_DIR}/actuation_module/src/${program}_bringup"
  if [ "${BUILD_PLATFORM}" = "zephyr-s32z" ]; then
    echo -e "${RED}the Zephyr test programs are FVP images (${bringup_dir#"${ROOT_DIR}/"}/system.toml); the S32Z has none.${NC}" 1>&2
    exit 1
  fi
  if [ "${TRACE_ENABLED}" = "1" ]; then
    echo -e "${RED}--trace / --trace-ring are controller images; a test program takes --trace-stats where its bringup has a -stats image.${NC}" 1>&2
    exit 1
  fi
  local image="${prefixes[${BUILD_TEST_FLAG}]}-fvp"
  if [ "${NETWORK_PROFILE}" = "tap" ]; then
    image="${image}-tap"
  fi
  if [ "${TRACE_STATS_ENABLED}" = "1" ]; then
    image="${image}-stats"
  fi
  if ! grep -q "^\[image\.${image}\]" "${bringup_dir}/system.toml"; then
    echo -e "${RED}${program}_bringup has no [image.${image}] (${bringup_dir#"${ROOT_DIR}/"}/system.toml).${NC}" 1>&2
    exit 1
  fi
  echo -e "${GREEN}Building Zephyr test program ${program} (nros build ${program}_bringup:${image})...${NC}"
  local build_dir
  build_dir="$(realpath -m "${BUILD_DIR}")"
  # West's own options go before the CMake ones; nros build routes each.
  local native=(-d "${build_dir}" -p auto
    -DEXTRA_CFLAGS=-Wno-error -DEXTRA_CXXFLAGS=-Wno-error)
  ( cd "${ROOT_DIR}/actuation_module" && \
      "${NROS_CLI_BIN}" build "${program}_bringup:${image}" -- "${native[@]}" )
}

function build_zephyr_actuation_module() {
  if [ "${ZEPHYR_RUN_ONLY:-0}" = "1" ]; then
    run_zephyr_model
    return
  fi
  zephyr_env
  if [ "${BUILD_TEST_FLAG}" = "0" ]; then
    build_zephyr_controller
  else
    build_zephyr_test
  fi
}


# The FreeRTOS images -- the POSIX simulator, QEMU mps3-an536 and NXP
# S32Z270 hardware -- are `[image.freertos-posix]`, `[image.an536]` and
# `[image.s32z2]` in controller_bringup/system.toml, built by
# `nros build <image>`: nano-ros generates the workspace root and the entry
# from the image row (board, domain, sizing knobs), so this only provisions the
# environment and forwards the facts a build machine supplies.
#
#   $1 image id          freertos-posix | an536 | s32z2
#   $2 human label       e.g. "S32Z2"
#   $3 artifact name     the link left at ${BUILD_DIR}/<name>
function build_freertos_nros() {
  local image="$1"
  local label="$2"
  local artifact_name="$3"
  echo -e "${GREEN}Building FreeRTOS ${label} runtime (nros build ${image})...${NC}"
  # The FreeRTOS test programs are images of their own (src/test_bringup),
  # built and run by `nros run`, not by this script. One exception: on the
  # POSIX simulator --can-output-test also builds can_vcan_sender, the host
  # SocketCAN sender actuation_module/test/run-vcan-roundtrip.sh drives (beside
  # the controller image, which it does not replace).
  local vcan_sender=0
  if [ "${BUILD_TEST_FLAG}" = "4" ] && [ "${image}" = "freertos-posix" ]; then
    vcan_sender=1
  elif [ "${BUILD_TEST_FLAG}" != "0" ]; then
    echo -e "${RED}on FreeRTOS a test program is an image: nros run <program>_bringup:<board> --expect <line> (actuation_module/src/test_bringup). freertos-posix takes --can-output-test.${NC}" 1>&2
    exit 1
  fi
  # The domain is the image's ([image.<id>] domain_id), rendered into the
  # generated entry. The old override would now be silently ignored.
  if [ -n "${NROS_DOMAIN_ID:-}" ]; then
    echo -e "${RED}NROS_DOMAIN_ID is no longer read: the domain is [image.${image}] domain_id in actuation_module/src/controller_bringup/system.toml.${NC}" 1>&2
    exit 1
  fi

  require_nros_checkout
  nros_cli_select || exit 1
  local nros_cli_bin="${NROS_CLI}"
  # The island's own board packages (asi-s32z270-rtd) are out of nano-ros's
  # tree; nano-ros's board catalog finds them through this path.
  export NROS_EXTRA_BOARD_PATH="${ROOT_DIR}/actuation_module/board_packages${NROS_EXTRA_BOARD_PATH:+:${NROS_EXTRA_BOARD_PATH}}"
  if [ "${image}" = "s32z2" ]; then
    # The hardware image builds against the NXP software, which is never
    # committed or fetched. Say which variable is missing before nano-ros
    # provisions anything; the board's CMake module checks the trees.
    local nxp_var missing=0
    for nxp_var in S32_RTD_PATH FREERTOS_PATH LWIP_PATH S32CT_GENERATED_DIR; do
      if [ -z "${!nxp_var:-}" ]; then
        echo -e "${RED}${nxp_var} is not set.${NC}" 1>&2
        missing=1
      fi
    done
    if [ "${missing}" = "1" ]; then
      echo -e "${RED}--platform freertos-s32z2 builds against the NXP S32Z software (documentation/roadmap/phase-16-s32z2-board-package.md, \"Getting the NXP software\"). Without it, build --platform freertos-s32z2-linkonly.${NC}" 1>&2
      exit 1
    fi
  fi
  if [ "${image#freertos-posix}" = "${image}" ]; then
    # A cross board's sources (FreeRTOS kernel, lwIP, the
    # Cyclone DDS tree) come from the SDK store, not modules/nros's
    # submodules: provision the image's board the way the nano-ros book does
    # (`nros setup <board> --rmw cyclonedds`). Idempotent. The posix images
    # build against the host's Cyclone DDS and need none of it.
    local board
    board="$(awk -v img="[image.${image}]" '
      $0 == img { in_img = 1; next }
      /^\[/ { in_img = 0 }
      in_img && $1 == "board" { gsub(/"/, "", $3); print $3; exit }
    ' "${ROOT_DIR}/actuation_module/src/controller_bringup/system.toml")"
    if [ -z "${board}" ]; then
      echo -e "${RED}[image.${image}] states no board in controller_bringup/system.toml.${NC}" 1>&2
      exit 1
    fi
    ( cd "${ROOT_DIR}/actuation_module" && \
        "${nros_cli_bin}" setup "${board}" --rmw cyclonedds ) || exit 1
  fi
  export CMAKE_PREFIX_PATH=""
  require_ament_env

  # The cross toolchain (the ARMv8-R boards) is the SDK store's pinned
  # arm-none-eabi-gcc, which nano-ros's toolchain file resolves itself
  # (nano-ros issue 1117); the configure prints which one it took. Provision
  # with: (cd modules/nros && nros setup --tool arm-none-eabi-gcc)

  # Native arguments to the CMake configure nros build drives. The build
  # type is the image's `profile` (system.toml).
  local native=()
  # Stated either way: nros build reuses the image's CMake cache, where an
  # earlier ON would otherwise stay. freertos-posix-carla, freertos-posix-vp
  # and freertos-posix-vp-command share that cache (same board and
  # configuration hash), so they state the flag too.
  if [ "${image}" = "freertos-posix" ] || [ "${image}" = "freertos-posix-carla" ] ||
     [ "${image}" = "freertos-posix-vp" ] || [ "${image}" = "freertos-posix-vp-command" ]; then
    if [ "${vcan_sender}" = "1" ]; then
      native+=(-DASI_CAN_VCAN_SENDER=ON)
    else
      native+=(-DASI_CAN_VCAN_SENDER=OFF)
    fi
  fi

  # Qualified: the test programs' bringups (src/test_bringup) name images
  # after their boards too, so a bare `freertos-posix` is ambiguous.
  local log
  log="$(mktemp)"
  ( cd "${ROOT_DIR}/actuation_module" && \
      "${nros_cli_bin}" build "controller_bringup:${image}" -- "${native[@]}" ) 2>&1 | tee "${log}"
  local rc=${PIPESTATUS[0]}
  if [ "${rc}" != "0" ]; then
    rm -f "${log}"
    exit "${rc}"
  fi
  # nros build names the artifact it produced; leave a stable link to it in
  # the build directory the caller chose.
  local artifact
  artifact="$(sed -n 's/^  artifact: //p' "${log}" | tail -1)"
  rm -f "${log}"
  if [ -z "${artifact}" ] || [ ! -f "${artifact}" ]; then
    echo -e "${RED}nros build ${image} reported no artifact.${NC}" 1>&2
    exit 1
  fi
  mkdir -p "${BUILD_DIR}"
  ln -sfn "${artifact}" "${BUILD_DIR}/${artifact_name}"
  echo -e "${GREEN}${label} image: ${BUILD_DIR}/${artifact_name} -> ${artifact}${NC}"
  if [ "${vcan_sender}" = "1" ]; then
    local sender
    sender="$(dirname "${artifact}")/can_vcan_sender"
    if [ ! -x "${sender}" ]; then
      echo -e "${RED}nros build ${image} built no can_vcan_sender (${sender}).${NC}" 1>&2
      exit 1
    fi
    ln -sfn "${sender}" "${BUILD_DIR}/can_vcan_sender"
    echo -e "${GREEN}vcan sender: ${BUILD_DIR}/can_vcan_sender -> ${sender}${NC}"
  fi
}

# The FreeRTOS POSIX simulator: a host process, board-owned main() and
# scheduler, the node as a FreeRTOS task over host CycloneDDS.
function build_freertos_posix() {
  build_freertos_nros freertos-posix "POSIX" actuation_posix_entry
}

# The same simulator bound to the CARLA ego (system.toml [image.freertos-posix-carla]).
function build_freertos_posix_carla() {
  build_freertos_nros freertos-posix-carla "POSIX (CARLA)" actuation_posix_entry
}

# The simulator in SI_CONTROL with VisionPilot's reference
# (system.toml [image.freertos-posix-vp]).
function build_freertos_posix_vp() {
  build_freertos_nros freertos-posix-vp "POSIX (VisionPilot)" actuation_posix_entry
}

# The simulator in VP_CONTROL, VisionPilot's command checked and passed
# through (system.toml [image.freertos-posix-vp-command]).
function build_freertos_posix_vp_command() {
  build_freertos_nros freertos-posix-vp-command "POSIX (VisionPilot command)" actuation_posix_entry
}

# The NXP S32Z270 hardware image: the island's board asi-s32z270-rtd
# (actuation_module/board_packages), built against the NXP software named by
# S32_RTD_PATH, FREERTOS_PATH, LWIP_PATH and S32CT_GENERATED_DIR.
function build_freertos_s32z2_nros() {
  build_freertos_nros s32z2 "S32Z2" actuation_s32z2_entry
}

# The same controller on nano-ros's s32z270-freertos board: no NXP software,
# so it links anywhere (CI) and does not boot.
function build_freertos_s32z2_linkonly_nros() {
  build_freertos_nros s32z2-linkonly "S32Z2 (link-only)" actuation_s32z2_linkonly_entry
}

# The EMULATED Cortex-R52 image (QEMU mps3-an536). Same CPU and kernel port as
# the S32Z2 image, but nothing is licensed or hardware-gated: the board bundle
# carries startup, GICv3, tick and the LAN9118 netif, so this image BOOTS
# (QEMU from the SDK store): `nros run controller_bringup:an536`.
function build_freertos_an536_nros() {
  build_freertos_nros an536 "AN536 (emulated R52)" actuation_an536_entry
}

## MAIN ##
parse_args "$@"
normalize_platform

# Create build directory
cd "${ROOT_DIR}"
mkdir -p build

case "${BUILD_PLATFORM}" in
  zephyr-fvp|zephyr-s32z)
    build_zephyr_actuation_module
    ;;
  freertos-posix)
    build_freertos_posix
    ;;
  freertos-posix-carla)
    build_freertos_posix_carla
    ;;
  freertos-posix-vp)
    build_freertos_posix_vp
    ;;
  freertos-posix-vp-command)
    build_freertos_posix_vp_command
    ;;
  freertos-s32z2)
    build_freertos_s32z2_nros
    ;;
  freertos-s32z2-linkonly)
    build_freertos_s32z2_linkonly_nros
    ;;
  freertos-an536)
    build_freertos_an536_nros
    ;;
esac
