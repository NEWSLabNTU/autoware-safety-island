# CLAUDE.md

Guidance for Claude Code working in this repo. See `AGENTS.md` for the
human-facing contributor guide; this file repeats key bits and adds
Claude-specific notes.

## Project

Autoware Safety Island: standalone app running Autoware's trajectory follower
(MPC lateral + PID longitudinal) on an Arm safety-class processor. Exchanges
control commands with Autoware over DDS (and optionally CAN). On this branch
the middleware is nano-ros (modules/nros, pinned in lockstep with the
nano-ros project in actuation_module/west.yml). Targets:

- Zephyr: FVP `fvp_baser_aemv8r/fvp_aemv8r_aarch64/smp` (default) and the
  NXP S32Z270 RTU0 R52 (`s32z270dc2_rtu0_r52@D`, link only).
- FreeRTOS: POSIX simulator (Linux host), QEMU mps3-an536 (emulated
  Cortex-R52), NXP S32Z2 (link only).

No changes to Autoware itself are required; this repo bundles the relevant
Autoware components under `actuation_module/src/autoware/`.

## Layout

```
actuation_module/            nano-ros workspace root (`nros configure .`)
                             (no build file at the root: every image is
                             `nros build <image>`, which generates its app)
  west.yml                   West manifest (zephyr v3.7.0, nano-ros pin)
  nros-codegen.toml          Message field bounds for codegen
  nros-sdk.lock              SDK tool versions (`nros setup`)
  board_packages/
    nros-board-asi-s32z270-rtd/  The island's FreeRTOS S32Z270 board (NXP RTD,
                             kernel, lwIP; NXP software never committed;
                             documentation/roadmap/phase-16-*.md)
  src/
    controller_pkg/          The controller component (rclcpp API) + the vendored
                             autoware_trajectory_follower_node (the node class);
                             test/ = dependency-free host tests + the vcan sender
    visionpilot_msgs/, safety_island_msgs/  Supervision message packages
    controller_bringup/      system.toml (images, sched tasks, knob rows) + launch
                             file + contract; zephyr/ = the Zephyr images'
                             os_config fragments (prj-*.conf, overlays);
                             freertos/ = the S32Z2 image's network file
    autoware/                Vendored Autoware packages, one ament package each as
                             upstream (MPC, PID, follower base, motion, universe and
                             vehicle-info utils, interpolation)
    eigen/                   The island's Eigen 3.4.0 headers (psincos patch for
                             arm-none-eabi applied); find_package(Eigen3) finds it
    asi_common/              Platform layer: include/{common,platform}, message
                             umbrella, support sources;
                             a Zephyr module for the application's Kconfig
                             symbols (zephyr/module.yml, zephyr/Kconfig)
    asi_tests/               The test programs, one nano-ros component package
                             each (found through nros.toml package_paths)
    <program>_bringup/       One bringup per test program: system.toml +
                             launch file + contract (unit_test, dds_loopback_test,
                             can_output_test, dds_pub_test, dds_sub_test)
  test/                      Integration scripts (vcan, tap tunnel, re-sync)
                             and the rosbag replay data
build.sh                     Top-level build driver
scripts/                     Provisioning, demo runners, trace tools
demo/                        Docker Compose demo (Autoware 2.0.0 + bridge)
documentation/
  design/                    Design notes
  roadmap/                   Phase records (phase-15 = current platform-agnostic work)
  user_guide/                Sphinx user docs
modules/nros/                nano-ros (submodule; move with west.yml)
zephyr/                      Zephyr v3.7.0 - do NOT edit
```

## Build & test commands

- `scripts/bootstrap-asi.sh` provisions a host (west workspace, then
  `nros setup --workspace` for every image's toolchains and `nros doctor`);
  the devcontainer does the same (`./launch-dev-container.sh`).
- Messages come from the ROS 2 + Autoware install: source its setup.bash
  before building (`. /opt/autoware/setup.bash` in the devcontainer; CI's
  `source_ament_env`).
- The nros CLI is the released nano-ros that
  `actuation_module/nros-toolchain.toml` pins (installed into `~/.nros` on
  first use, `scripts/nros-cli.sh`); `modules/nros` and `west.yml` pin the
  same release's tag commit; any other checkout is refused. Unreleased
  nano-ros is pinned as a dated nightly (`version = "nightly-<date>"`),
  never built from source.
- `./build.sh --platform zephyr-fvp|zephyr-s32z|freertos-posix|freertos-an536|freertos-s32z2|freertos-s32z2-linkonly -d <dir>`
  runs `nros build <image>` (images in controller_bringup/system.toml; on
  the FVP `--network tap`, `--trace-stats`, `--trace`, `--trace-ring` pick
  the `fvp-tap*` / `*-stats` / `*-trace*` image). Sizing is knob rows in
  system.toml, never exported variables (an exported one wins over a row).
- The unit and DDS loopback tests are images on every board:
  `nros run unit_test_bringup:unit-test-<posix|an536|fvp> --expect ...`
  (and `dds_loopback_test_bringup:dds-loopback-<...>`, its
  `dds-loopback-fvp-stats` image, and the FVP-only
  `can_output_test_bringup:can-output-fvp`). Each test is a component, so
  nano-ros generates every entry; image ids are unique across the workspace,
  and each bringup has a `<prefix>-linux` host image for the census.
- `./build.sh --unit-test | --dds-publisher | --dds-subscriber |
  --can-output-test | --dds-loopback-test` on the FVP build one test
  program's image (`nros build <program>_bringup:<prefix>-fvp[-tap|-stats]`,
  by --network / --trace-stats); use one `-d` per program.
- CI lanes run locally as `.github/scripts/run-freertos-posix-ci.sh`,
  `run-freertos-an536-ci.sh` and `run-zephyr-fvp-ci.sh` from the repo root
  (plus the network tests below).
  Unset `CYCLONEDDS_URI`, `ROS_DOMAIN_ID` and `RMW_IMPLEMENTATION` first: an
  inherited Cyclone config changes the POSIX smoke's interface line.
- Network tests need no sudo or password: `scripts/run-in-netns.sh
  [--vcan] [--tap] [--root] -- <cmd>` runs <cmd> in a throwaway container
  (`docker run --rm --cap-add NET_ADMIN --device /dev/net/tun --network
  none`) with vcan0 / tap0 made inside it; the host's interfaces (its own
  vcan0 too) are never touched. The vcan roundtrip is
  `.github/scripts/run-freertos-vcan-ci.sh`, the FVP tap tunnel
  `.github/scripts/run-zephyr-fvp-tap-ci.sh` (set `ARMFVP_BIN_PATH`). CI runs
  both in its job containers (`ASI_NETNS_DIRECT=1`, NET_ADMIN in the job's
  options). Never `--privileged`, never host network with NET_ADMIN, never a
  tap or vcan on the host.
- Host tests: `cmake -S actuation_module/src/controller_pkg/test -B build/host-tests`.
- Docs: `python3 -m pip install -r documentation/requirements.txt`, then
  `sphinx-build -b html documentation documentation/_build/html`.
- On the fork, CI runs on non-main branches only by
  `gh workflow run "Build and Test" --ref <branch>`.

## Coding conventions

- C++17, embedded-friendly. Allocations, blocking calls, platform assumptions
  stay explicit.
- 2-space indentation in CMake and nearby C/C++.
- `snake_case` for files, functions, locals. `PascalCase` only where matching
  existing Autoware or message types.
- Platform-specific code behind nano-ros or std facilities, or Kconfig /
  board facts. asi_common defines no `PLATFORM_ZEPHYR` / `PLATFORM_FREERTOS`
  (phase-15 P5, P6); add none.
- Keep SPDX copyright headers in new source + docs files.

## nano-ros branch context

- `nano-ros` holds the attempts; `nano-ros-migration` is the clean series
  (same tree at each sync point). Upstream is
  autowarefoundation/autoware-safety-island `main`.
- Moving the nano-ros pin: update modules/nros and the nano-ros `revision`
  in actuation_module/west.yml together (the FVP lane asserts the lockstep).
- Current work: documentation/roadmap/phase-15-platform-agnostic-island.md.
- Keep MPC / PID / CAN application logic in C++. Keep CAN tests
  middleware-independent.

## Commits & PRs

- Conventional Commits: `feat:`, `fix:`, `docs:`, `ci:`, `chore:`. Imperative,
  scoped subjects (e.g. `feat: add CAN output path for control commands`).
- PR body: describe behavior changes, list build/test commands run, link
  issues, attach logs/screenshots for demo / AVH / visualizer work.

## Security & secrets

Do not commit: `.env`, AVH tokens, generated VPN configs, logs, local build
outputs. Start AVH config from `template.env`. Keep machine-specific files
untracked.

## Things to avoid

- Editing `zephyr/` unless explicitly
  updating that dependency.
- Modifying upstream Autoware components under `src/autoware/` beyond what
  the port requires - prefer adapter shims in `common/`.
- Skipping the `./build.sh -c` clean step when switching test modes
  (`--unit-test` <-> `--dds-publisher` etc.) - stale CMake cache will bite.
