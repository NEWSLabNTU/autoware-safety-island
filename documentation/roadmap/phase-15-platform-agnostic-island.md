# Phase 15 - a platform-agnostic island on nano-ros

Status: in progress (2026-11-16). P1, P2 done; P3 done with interim
workarounds waiting on nano-ros; P12 done: the default build runs the
released nano-ros 0.6.0-nros11. The work that needs nano-ros past nros11 (a
main pin, the parameter workarounds' removal, P4) waits on branch
`nano-ros-next` for nros12. nano-ros gaps filed as issues 4005-4018.
On branch `nano-ros-next` nano-ros is pinned at main 650d92fbb0 (2026-12-06,
the dated nightly `nros-nightly-2026-12-06`) and the CLI is that nightly's
prebuilt one (`nros-toolchain.toml` pins `nightly-2026-12-06`); there P4, P5 and P7 are done too, P6 for
the FVP images, P8, P10 but one console check (every lane runs the
controller and the unit and loopback tests on `nros run --expect`; the vcan
roundtrip and the FVP tap tunnel run in CI in a network namespace of their
own, no password; the tap tunnel still starts its model and greps its
console itself, see P10),
and the P9 `fabsl` and
Eigen items and the P11 S32Z Zephyr board item (see "Dropped on
nano-ros-next", below). nano-ros phase-478 T4 (2026-11-23) dropped every
workaround whose fix is in the pin but two: the P9 dependency fallbacks,
the P10 bringup guards and `--plan` step, the P11 trace marker went; the P3
`declare_parameter()` defaults and the test entries' `asi_common` fallback
stay (see "Dropped on nano-ros-next (pin
7066a4c436, T4)"). Pin 9c6b9aebdb dropped two more: the Zephyr test
entries' `NROS_INTERFACE_SEARCH_PATH` and the `--zephyr-workspace` flags
(see "Dropped on nano-ros-next (pin 9c6b9aebdb)"). Pin 55d9a6d761 dropped
the last carried Zephyr patch (0003, with `scripts/apply-zephyr-patches.sh`)
and the logger's `CONFIG_LOG_LEVEL` gate (see "Dropped on nano-ros-next
(pin 55d9a6d761)"). Pin d92c369a14 dropped the hand pins of
`zephyr-lang-rust`, `hal_nxp` and `cmsis` from `west.yml` (see "Dropped on
nano-ros-next (pin d92c369a14)"). Pin 1a638e9958 dropped the S32Z's own
network bring-up, the last `PLATFORM_*` reader (see "Dropped on
nano-ros-next (pin 1a638e9958)"). Pin ebbb3a570d drops no island code; it
fixes the fresh S32Z build's stack-floor `RecursionError` (see "Dropped on
nano-ros-next (pin ebbb3a570d)"). Pin 1afe48ca78 dropped asi_common's
hand-derived log floor off Zephyr (see "Dropped on nano-ros-next (pin
1afe48ca78)"). Pin 52fcb58126 drops no island code (see "Dropped on
nano-ros-next (pin 52fcb58126)"). Pin 0e4afce2fa drops the last hand grep
of a lane's own run and asi_common's stale `PLATFORM_*` note; the FreeRTOS
test entries' `asi_common` fallback stays, because the census closure that
nano-ros issue 2899 added misses it (see "Dropped on nano-ros-next (pin
0e4afce2fa, I50 and P10)" and "(pin 0e4afce2fa)"). Pin 3106e89f96 drops
the source-built CLI on `nano-ros-next` (see "Pin on nano-ros-next") and
controller_pkg's Zephyr `app` re-link; every other workaround was checked
against it and stays: the FreeRTOS test entries' `asi_common` fallback
(issue 2899's closure still misses `src/asi_tests/`) and the P3
`declare_parameter()` defaults (issue 2901's fix was reverted for nros12)
(see "Dropped on nano-ros-next (pin 3106e89f96)"). Pin f9328488ab drops
the FreeRTOS test entries' `asi_common` fallback: the census closure of a
nested entry now scans the whole workspace `src/` (nano-ros issue 3011,
#5487). The P3 `declare_parameter()` defaults are the last nano-ros
workaround the branch carries (see "Dropped on nano-ros-next (pin
f9328488ab)"). Pin 650d92fbb0 drops them: nano-ros issue 2901's per-key
seeding (#5571) is in it, so `nano-ros-next` carries no nano-ros
workaround (see "Dropped on nano-ros-next (pin 650d92fbb0)").

Goal: leave the island with application code only. What still ties it to
a platform after phase 14 moves to nano-ros (rclcpp API, platform, board
packages, `nros run`), so that:

- `asi_common` has no `PLATFORM_*` dispatch, and the controller builds for
  the `linux` board;
- the contract census builds (`entities = "census"` replaces
  `[census] on_missing = "warn"`), so nano-ros checks
  `launch/system.contract.yaml` against the code and derives the pools;
- `build.sh` and the CI scripts shrink to `nros build <id>` /
  `nros run <id> --expect`.

Branches: as in phase 14. Attempts land on `nano-ros`; each finished step
is folded into `nano-ros-migration` as one clean commit whose tree equals
`nano-ros` at that point.

Every step lands green on the five run lanes (posix, posix-carla, an536,
fvp, fvp-tap) before the next. The link-only lanes (s32z, freertos-s32z2)
must still link.

## What still ties the port to a platform

Read on `nano-ros-migration` 7f23105 at nano-ros pin 5b9e8844a4.

1. `asi_common` is a hand-written platform layer: 20 `include/platform/*`
   headers with `PLATFORM_*` dispatch, the logging shim, the clock and
   SNTP, Zephyr network bring-up, the CAN backends, pthread shims. This is
   why the census cannot build a host image.
2. `build.sh` (738 lines) and the CI scripts carry workarounds. Two are
   already fixed in nano-ros at the pin (`profile` on the CMake road, issue
   3899; the SDK gcc lookup, issue 1117); the rest are nano-ros gaps.
3. Dead or orphaned trees: the `freertos_x5h` lane, the asi_common s32z2
   headers, `cmake/actuation_core.cmake`, `src/autoware/autoware_msgs/*.idl`,
   `autoware_osqp_interface`, dead Kconfig symbols.

## nano-ros issues this phase depends on

| issue | gap | step |
|---|---|---|
| 4005 | consumer evidence for tracker issues 0758 (SNTP re-acquire, epoch failure policy), 0772 (FreeRTOS epoch), 2165 (Zephyr SMP log stops after four records; closed 2026-11-19 as not reproducing at 93368ca929, see P4) | P4, P5 |
| 4006 | `nros-toolchain.toml` cannot pin a git commit | P11 |
| 4007 | fvp runner: model parameters (SMSC NIC, tap hostbridge, uart out_file) | P10, P11 |
| 4008 | carry the Zephyr CTF app_marker and k_thread_priority_set patches | P11 |
| 4009 | public trace marker through the installed trace sink; fixed at the pin (issue 2641, dbd56b4bf9), used on nano-ros-next (T4) | P11 |
| 4010 | `RCLCPP_*_THROTTLE` (steady clock) and `RCLCPP_*_ONCE`; fixed at the pin (PR 4042) | P4 |
| 4011 | board network file for Zephyr images (`NET_CONFIG_*`); fixed at the pin (issue 2679, 41ffa35b7f); the FVP images state their address in a board network file (P6) | P6 |
| 4012 | board-owned CAN frame driver | P7 |
| 4013 | SDK Eigen 3.4 for arm-none-eabi; closed won't fix: nano-ros ships no general-purpose C++ library, so the island brings its own (`src/eigen`, a workspace package) | P9 |
| 4014 | Zephyr board descriptor for S32Z270 RTU0 (`s32z2xxdc2@D`); fixed on main (PR 4086), used on nano-ros-next | P11 |
| 4015 | s32z270-freertos RTD variant (GIC port, NETC netif); the variant is on main (PR 4096), without the NETC netif | P11 |
| 4016 | public opt-out for a host helper executable in a board build; fixed at the pin (issue 2678, 67ba69c7ef: `nano_ros_add_plain_executable`), used on nano-ros-next | P9 |
| 4017 | fvp-aemv8r-smp newlib lacks `fabsl`; fixed on main (PR 4039), used on nano-ros-next | P9 |
| 4018 | bug: `declare_parameter` past the store capacity silently returns the default; fixed at the pin (PR 4030: the boot stops) | P3, P8 |

Related, not ours: 3761 (CAN FD E2E profile and a FlexCAN helper).

## Pin on nano-ros-next

nano-ros main 650d92fbb0 (2026-12-06), published as the dated nightly
`nros-nightly-2026-12-06`: 82 commits past f9328488ab. It adds issue 2901's
per-key launch-seed probe (#5571, which re-lands #5039 after issue 3020's
`has_parameter()` fix #5546) and the census host's fixed parameter store
(#5569: d42552e859 had left it at the 32-slot fallback, which failed every
lane of witness run 47532397506). The s32z270 west fragment is unchanged.

Before that, nano-ros main f9328488ab (2026-12-05), published as the dated nightly
`nros-nightly-2026-12-05`: 176 commits past 3106e89f96. It adds issue 3011
(#5487: a nested entry's census and probe scan the whole workspace `src/`),
#3109/#3110 (an installed SDK provisions the census host), issue 2957 (the
configure hands its host the resolved board descriptor), #3111 (a run can
report ready and keep the target running), issue 2978 (xrce-agent
2.4.3-nros2) and the freertos-posix tick catching up with host time under
load. The s32z270 west fragment is unchanged.

Before that, nano-ros main 3106e89f96 (2026-12-04), published as the dated
nightly `nros-nightly-2026-12-03`: 241 commits past the nros12 cut
7b81934ce6. The branch went through a73e626748 (re-cut 4), c9cf98690d (re-cut 6) and
af5d49be0f (release/nros12 head) since 0e4afce2fa; af5d49be0f is not an
ancestor of this pin, but its four picks (#5244, #5273, #5295, #5316)
have their main originals here. It adds phase-581 W9-W12 (hand-written
`zephyr/Kconfig` settings become registry rows; `nros-env` reads the
run-time rows), phase-593 (an unstated heap is refused), issue 2956 (zenoh
on-demand puts), the E2E validator re-baseline on a restarted publisher,
#2726 (the CLI decides image-crate bundling) and the nightly channel. Every
`CONFIG_NROS_*` symbol the island sets still exists. The s32z270 west
fragment is unchanged. Also on the branch since 0e4afce2fa: the FVP
re-sync check reports its boot window instead of grading it, the CI apt
fix, and the CAN output tunnel test as an nros image booted by `nros run`.

The CLI is the nightly's prebuilt one, not built from source:
`actuation_module/nros-toolchain.toml` pins `version =
"nightly-2026-12-05"`, the tag is `modules/nros`'s commit, so
`nros_cli_select` takes the release road and installs it with the pinned
commit's `install.sh --version nightly-2026-12-05` (sha256-checked) into
`$NROS_HOME/sdk/nros/nightly-2026-12-05` (since pin 3106e89f96, then with
`nightly-2026-12-03`). Never the rolling `nros-nightly`
tag, whose assets change every night; nightlies are deleted after about 30
days, after which the pin must move or build the source CLI
(`NROS_DEV_CLI=1`). What this drops: the source build of the CLI, the
launch resolver and the runner packages in every lane. What it costs: an
installed nano-ros tree carries no checkout sources, so each lane provisions
them from the SDK store. Since aee830d that is `nros_provision`
(ci-helpers.sh): `nros setup <board> --rmw cyclonedds` for the boards its
images name (toolchains, emulator, FreeRTOS kernel, lwIP, the Zephyr
module's Cyclone DDS source, corrosion) plus `nros setup linux --rmw zenoh`
for the census host of the test images, which links the zenoh backend
whatever the image's RMW (nano-ros issue 3109). It replaced
`nros_release_sources` (per-source `nros setup --source`). Not `nros setup
--workspace`: it plans every image's board, emulator and SDK in every lane
(a scoped `--image` is nano-ros intake, low priority). CI run 47298246219
is green on all three lanes; aee830d's is 47500986362.

Before that, nano-ros main 0e4afce2fa (2026-11-27), 46 commits over 52fcb58126. It adds
PR 4941 (issue 2950: a one-attempt or forever zenoh open bounds its TCP
connect), PR 4943 (issue 2994: a TCP connect a signal interrupted is
finished; nros12 B46), PR 4947 (issue 2992: a launch seed is parsed into
its store slot, not the seeding frame; nros12 B45), PR 4945 (the CLI
sidecar schema accepts a device's callback row; nros12 B47), PRs 4892 and
4922 (`nros build` reports flash and RAM use; a pre-build check reports
every reason an image cannot build for its board), PRs 4919 and 4936
(phase-579: the device-port ABI header; a device is an executor event
source), PRs 4923, 4928, 4926 and 4931, and docs PRs 4933 (issue 2989),
4890, 4929, 4932, 4934, 4940, 4946, 4950, 4951, 4958, 4960, 4961, 4964,
4965, 4974, 4978 and 4980. The zenoh-pico submodule moves; the s32z270
west fragment and `nros-sdk.lock` are unchanged.

Before that, nano-ros main 52fcb58126 (2026-11-27), 15 commits over 1afe48ca78. It adds
PR 4917 (issue 2983: an owned census records absolute inputs, so an
image's configure reads it fresh; nros12 B44), PR 4913 (issue 2981), PR
4908 (issue 2977: QEMU refuses a Zephyr image on a non-Zephyr board
descriptor), PR 4898 (phase-578 W4: `nros fix`), PR 4877 (issue 2961),
docs PRs 4912 and 4916 (issue 2982: the S32Z stack-floor walk's 194 KB
lower bound is an over-approximation), 4918 and 4920 (the nros12 release
page), 4924, 4914, 4915 and 4860. The s32z270 west fragment and
`nros-sdk.lock` are unchanged.

Before that, nano-ros main 1afe48ca78 (2026-11-26), 10 commits over ebbb3a570d. It adds
PR 4907 (issue 2952: the image's `log.max_level` is exported to C/C++ on
every CMake platform as `NROS_LOG_MAX_LEVEL`, 0 trace .. 6 off, a compile
definition on `NanoRos::NanoRos` and a cache variable, resolved over the
`nros-log` ladder by `nros config explain --get log.max_level`), PR 4902
(issue 2980: an image's configure currency reads only its own bringup's
censuses and refused resolves), PR 4879 (issue 2852: a musl Linux cross
board), PR 4861 (the Rust metadata probe takes the launch seeds), PR 4838
(issue 2954) and docs PRs 4905, 4906, 4910 and 4911. nano-ros does not set
`RCLC_LOG_MIN_SEVERITY` itself; a consumer names the exported symbol. The
s32z270 west fragment and `nros-sdk.lock` are unchanged.

Before that, nano-ros main ebbb3a570d (2026-11-26), the nros12 candidate; 44 commits over
1a638e9958. It adds PR 4901 (issue 2979: `nros-stack-floor.py` walks the call
graph iteratively), PR 4825 (issues 2899, 2900: the owned-entry census adds
the entry's workspace dependencies and goes stale when its build files
change), PR 4741 (issues 2913, 2925: a Zephyr SDK without the board's
toolchain is refused before configure; `NROS_ZEPHYR_BUILD_ROOT`), PR 4862
(issue 2969: a declaration adopts the launch seed of its name), and PRs
4870, 4854, 4849, 4850, 4782 and 4859. The s32z270 west fragment and
`nros-sdk.lock` are unchanged. Not in it: PR 4831 (the CMake-road export of
the log floor), so asi_common's `NROS_LOG_MAX_LEVEL` fallback stays.

Before that, nano-ros main 1a638e9958 (2026-11-26). Over d92c369a14 it adds PR 4829 (issue
2879, phase-478 I39: `s32z270-rtu0-zephyr` declares its NETC port in
`[board.net]`, and a board network file may tag an interface with `vlan =
<tag>`, rendered into `NET_VLAN` and nano-ros's own VLAN bring-up) and PR 4826
(issue 2951: a `log.max_level` name is carried as its index on every road).
The s32z270 west fragment, Cyclone and `nros-sdk.lock` are unchanged.

Before that, nano-ros main d92c369a14 (2026-11-26), the nros12 release candidate; 111
commits over 55d9a6d761. It adds PR 4817 (issue 2880: `s32z270-rtu0-zephyr`
ships `west-downstream.yml`, the west projects a consumer imports instead of
pinning them), PR 4851 (issue 2965: a spawned executor level parks at the
port's finest park, not in whole milliseconds), PR 4569 (issue 2780: the
Zephyr per-node heap floor counts the nodes serving the parameter and
lifecycle services), PR 4795 (issue 2904: managed nodes an owned entry's main
makes), PR 4763 (issue 2884: SNTP re-sync paced on the server's clock), PR
4737 (issue 2916 and the Zephyr 4.4 line's environment), and PRs 4788, 4844
and 4775 (issues 2939, 2960, 2932). No rename touched the island. Cyclone is
unchanged, `nros-sdk.lock` as it was; nano-ros's own `west.yml` is unchanged
(it pins Zephyr v3.7.2, the island v3.7.0, as before).

Before that, nano-ros main 55d9a6d761 (2026-11-24, post-submit green). Over 9c6b9aebdb it
adds PR 4735 (issue 2878: nano-ros's Zephyr 3.7 and 4.4 patch sets add
`CONFIG_TRACING_BACKEND_CUSTOM` and `CONFIG_TRACING_BACKEND_CUSTOM_NAME`,
`scripts/zephyr/tracing-custom-backend-patch.sh`, the names the island's
0003 used) and PR 4733 (issue 2881: the `RCLC_LOG_MIN_SEVERITY` and
`RCLCPP_LOG_MIN_SEVERITY` compile-time floors), and fixes for issues 2687,
2816, 2847, 2875, 2903, 2906, 2910, 2914, 2915, 2920, 2923 and 2924. No
rename touched the island. Cyclone is unchanged, `nros-sdk.lock` as it was.

Before that, nano-ros main 9c6b9aebdb (2026-11-23). Over 7066a4c436 it adds PR 4696
(issue 2876: `nros build` passes `-DNROS_INTERFACE_SEARCH_PATH=<workspace>/src`
on an owned Zephyr west entry's line, the path the entry's census build
uses), PR 4698 (issue 2877: with no `--zephyr-workspace`, `ZEPHYR_BASE` or
`NROS_ZEPHYR_WORKSPACE`, `nros build` and `nros run` take the nearest
`.west/` at or above the workspace root whose manifest lists a `zephyr`
project, ahead of the store's Zephyr workspace; the build prints the tree it
chose), phase-581 W6 (knob renames batch 2), and fixes for issues 2762,
2815, 2825, 2846, 2890 and 2896. W6 refuses two spellings the island used:
`build.sh` exports `NROS_PARAMS_MAX_PARAMETERS` (was `NROS_MAX_PARAMETERS`)
for the Zephyr test programs and `test/zephyr_app` sets
`CONFIG_NROS_PARAMS_STORE` (was `CONFIG_NROS_PARAM_STORE`); the values are
unchanged. Cyclone is unchanged, `nros-sdk.lock` as it was.

Before that, nano-ros main 7066a4c436 (2026-11-23). Over 8d4e70a382 it adds PR 4671
(issue 2871: `[image.<id>] runs_nano_ros = false` states that an image's
owned entry never initialises nano-ros; its configure records an empty
census without a host build and sizes the image for zero entities).
`can_output_test_bringup:fvp-aemv8r-smp` states it and drops
`[census] on_missing = "warn"`, so no bringup on the branch has a
`[census]` table. Also past it: issues 2810 and 2869 (a build refuses,
naming the re-configure command, when a knob's environment variable or
`NROS_CARGO_PROFILE` / `NROS_INTERFACE_SEARCH_PATH` /
`NROS_PLATFORM_CFFI_INCLUDE` / `NROS_STACK_FLOOR` moved since its
configure), 2815 (parameter-service registration frames), 2868 (`nros run`
gives 3 s between SIGTERM and SIGKILL) and 2867 (Zephyr 4.4 patch scripts).
No knob the island sets was renamed. Cyclone is unchanged, `nros-sdk.lock`
as it was.

Before that, nano-ros main 8d4e70a382 (2026-11-23), past PR 4646 (issues
2861-2864; see P10).

Before that, nano-ros main 9e9deb715f (2026-11-23). Over 7a17fe7395 it adds PR 4639
(issue 2865: bare-metal FreeRTOS resolves the wall clock at a boot point in
the app task, after the network is up and the log writer is registered; a
read before it reads 0 and spends no window; see P5), 4637 (issue 2702:
every C/C++ workspace image gets its own cmake configure, so the build dir
is `build/<...>-<bringup>-<image>/cmake`; the FreeRTOS POSIX lane's
parameter-seed check follows it), 4634 (phase-554 W6: a managed node's
publishers follow its state; the island runs no managed node), 4592
(`nros image show --nodes / --topics`) and 4626 (issue 2814, the CI gate
lock). Cyclone is unchanged, `nros-sdk.lock` as it was. The bump (b819b1d)
changes `west.yml`, the `modules/nros` pointer and that one glob. CI:
run 45075448610 (5daee05) green on all three lanes. FVP "nros:
wall clock from sntp", "clock resolution took 39 ms", Live; AN536 "nros:
wall clock from board" 18 ms after "Network ready", then "Stamp clock:
absolute (1795386102 s); nano-ros wall clock synced, source 3" (22:21:42
UTC, logged at 22:21:41.72); POSIX "Stamp clock: absolute (1795385753 s);
nano-ros wall clock synced, source 0".

Before that, nano-ros main 7a17fe7395 (2026-11-23). Over 61ce897f21 it adds PR 4622
(phase-582 W1d: the `board` wall-clock source and its hook
`nros_board_wall_clock_ns`, asked every 10 ms within
`clock.fallback_settle_ms` and resolved lazily, on the first wall-clock
read, on POSIX and FreeRTOS; the freertos-posix board's `platform` is the
host's `CLOCK_REALTIME`; see P5), 4605 (every node a `/parameter_events`
publisher; the island has one node), 4607, 4612, 4620, 4621, 4624 and 4625
(issue 2819: a Cyclone client holds a request only until it matches; the
Cyclone source is unchanged, `nros-sdk.lock` as it was). The bump alone
(bcfdedf) changes only `west.yml` and the `modules/nros` pointer. CI:
run 45064631438 (16356fc, window 0) green on all three lanes. Its
clock lines: FVP "nros: wall clock from platform" (three SNTP attempts to
216.239.35.0 failed, rc -22, on that runner); POSIX "Stamp clock: absolute
(1795378733 s); nano-ros wall clock synced, source 0"; AN536 no "nros: wall
clock from" line and "Stamp clock: boot-relative (3 s); nano-ros wall clock
unsynced, source 3" (the ordering gap in P5). Throwaway run 45067445572,
pinned at PR 4639's head 449011acb9 with the window at 6000, then logged
FVP "nros: wall clock from sntp", AN536 "nros: wall clock from board"
15 ms after "Network ready" (3.1 s from QEMU start, 12.3 s before) and
"Stamp clock: absolute ... synced, source 3".

Before that, nano-ros main 61ce897f21 (2026-11-22), past PRs 4604
(phase-582 W2, the FreeRTOS libc time shims) and 4609 (phase-582 W3,
`clock.sntp_resync_interval_ms`); held on branch `p5-clock-freertos`
until the `board` source merged, and folded into the bump above.

Before that, nano-ros main 4406b7f4e5 (2026-11-22). Over 118cfd3f09 it adds phase-582
W1c-2 (the Zephyr wiring of the `[knobs.clock]` wall-clock source: resolved
after every component has registered and before anything spins, timers
restarted when the wait ends; see P5), issue 2738 (the Zephyr log sink
formats into buffers it owns), 2780 (a Zephyr image prints its heap peak),
2768 (launch seeds count in the parameter store), 2791 (single-thread zenoh
refused), 2824 (zenoh source stamps on the wall clock), 2770 (`nros pin
--rev`) and the Zephyr setup fixes 2764, 2804, 2821 and 2831. Cyclone is
unchanged (`nros-sdk.lock` as it was), and no rename reaches the island: the
bump alone (8c504f0) changes only `west.yml` and the `modules/nros`
pointer. It is before PR 4604 (phase-582 W2, the FreeRTOS libc time shims,
eacd7649c9), which takes the next bump with the FreeRTOS half of P5. CI run
45014898003 (8671660: the bump and P5's Zephyr half) is green on all three
lanes: Zephyr FVP 40 min (the controller "Actuation Safety Island is Live",
"nros: wall clock from sntp" in 39 ms), FreeRTOS POSIX 17, FreeRTOS AN536
18. The run before it, 45012644474 (258bc95), stopped at the unit test's
build (`sleep` came through the removed `zephyr_clock.h`) after the
controller phase passed.

Before that, nano-ros main 118cfd3f09 (2026-11-22). Over dc97616723 it adds PR 4588
(issue 2822: the CAN backend archive, `nros_can_census_mock` or
`nros_can_socketcan`, goes on each component archive's link interface, so a
component that calls the platform CAN driver links in a census host build,
a metadata probe and a host image with a CAN device; see P7), 4582 (issue
2817: the native carrier of an `EXISTING_TARGET` registration links its
library and takes its usage requirements, instead of compiling its sources
again bare; see P8), 4565 (issue 2811: `s32z270-rtu0-zephyr` reads Builds,
and `nros build` finds an image's `boards/<board>/` fragments for a board id
that carries a revision; the island has no `boards/` fragment dir, so nothing
moves), 4589 (issue 2820: no Cyclone service path puts a 64 KiB buffer on the
stack) and 4530 (phase-569 W7a: `nros image list` and `nros image show`).
Cyclone is unchanged (`nros-sdk.lock` as it was). No consumer-facing rename
in the range; the bump alone (cca06ff) changes only `west.yml` and the
`modules/nros` pointer. CI run 44970533489 (3784ddc: the bump, P7 and the
carrier workaround's removal) is green on all three lanes: Zephyr FVP 39 min
(the controller "Actuation Safety Island is Live", the CAN loopback test
and the tap build smoke pass, every census taken fresh, none "could not be
taken"), FreeRTOS POSIX 19, FreeRTOS AN536 20.

Before that, nano-ros main dc97616723 (2026-11-22). Over ee02c58931 it adds PR 4577
(issues 2787, 2788: the metadata probe links the census CAN mock through
`nros_link_can_census_mock`, and every non-host, non-Zephyr board gets
fail-loud weak CAN defaults from one place, so the AN536 links with the CAN
output on and `nros_platform_can_open` returns ENOTSUP at run time; see P7),
4578 (issue 2690, RFC-0136: a top-level `[image_alternatives]` table lets
images that never run together share a static address or MAC; see P6), 4585
and 4580 (phase-583: an owned entry's programs' censuses fold, stack floors
per program), 4575 (`nros run --exec`), 4573 (phase-581 W5 knob renames
batch 1), 4526 (issue 2792), 4488 (issue 2777), 4549, 4561, 4574 and 4581.
Cyclone is unchanged (`nros-sdk.lock` as it was).

PR 4573 refuses the old spellings, so the first CI run on the bare bump
(44950138759, ec91a83) stopped at every lane's configure: "`[image.fvp.knobs.executor]
subscription_buffer_size` is retired: write `... subscription_buffer_bytes`
instead", the same for `params.max_string_value_len` (now
`max_string_value_bytes`) and `zephyr.heap_size` (now `memory.heap_bytes`).
The bump renames the island's rows in the three `system.toml` files, and the
environment `build.sh` exports for the Zephyr test programs
(`NROS_SUBSCRIPTION_BUFFER_SIZE` is now `NROS_EXECUTOR_SUBSCRIPTION_BUFFER_BYTES`,
`NROS_ZEPHYR_HEAP_SIZE` is now `NROS_MEMORY_HEAP_BYTES`); the values are
unchanged. CI run 44951533482 (f15d71b, the bump with the renames) is green on
all three lanes: Zephyr FVP 35 min (the controller "Actuation Safety Island
is Live", the CAN loopback test and the tap build smoke pass), FreeRTOS POSIX
19, FreeRTOS AN536 21.

Before that, nano-ros main ee02c58931 (2026-11-22). Over 14be463e27 it adds PR 4505
(phase-583 W1: a registered component's carrier is named for its
`EXECUTABLE`, and an owned entry's census refuses a package that builds
several programs), 4552 (issue 2805: the owned entry's host census build puts
the workspace's `src/` first on `NROS_INTERFACE_SEARCH_PATH`, so the test
programs' census generates `safety_island_msgs` and `visionpilot_msgs`),
4540 and 4553 (issues 2802, 2808: the Arm FVP is user-provided; the island's
CI already downloads it and exports `ARMFVP_BIN_PATH`), 4520 (issue 2771:
`nros doctor` compares the toolchain pin with `west.yml`'s nano-ros), 4521
(issue 2793: Zephyr DTCM stacks in a section `--gc-sections` can trim), 4560
(issue 2780), 4554, 4564, 4571 and 4572 (the stack floor walk), and 4532 /
4538 (issues 2779, 2799). Cyclone is unchanged (`nros-sdk.lock` as it was).
The island needed no change for it: CI run 44926900989 (a559bd0) green on all
three lanes, the FVP controller "Actuation Safety Island is Live", and the test
programs' owned-entry census taken (no "could not be taken" warning). P8 (the
census on) followed; see there.

Before that, nano-ros main 14be463e27 (2026-11-21). Over 1866c0594f it adds PR 4444
(the AN536 LAN9118 RX drain), 4452, 4457 and 4491 (the platform CAN frame
driver `<nros/platform_can.h>`, an image's CAN device, the `board` backend's
fail-loud weak defaults and the census CAN mock; issue 4012, see P7), 4451
(a toolchain pin can name a commit; not used: the prebuilt nros11 launcher
`scripts/nros-cli.sh` compares against cannot read it), 4460 (zenoh-pico
split lock), 4472 (a transient-local subscription re-reads a publisher
cache), 4478 and 4484 (issues 2774 and 2779: every TCP read reports
end-of-stream, so a zenoh-pico client reopens after its router dies; the
zenoh-pico pin moves to e9675d97), 4504 (issue 2786: a conf fragment that
sets `CONFIG_NROS_CAPABILITY_{PARAM_SERVICES,ROSOUT,SIM_TIME}` is refused;
`node_interfaces` owns them), 4507 (issue 2785: the Zephyr module refuses a
socket service stack below `POLL_MAX * sizeof(k_poll_event)` plus a
margin), 4517 (phase-581 W4: the knob naming rule is enforced by the catalog
loader), 4518 (issue 2702: an image's own `features` / `node_interfaces`
must equal `[system]`'s on a shared C/C++ configure), 4468 (phase-582
`[knobs.clock]`; `CONFIG_NROS_SNTP_EPOCH` and `CONFIG_NROS_EPOCH_FROM_ZENOH`
retired) and 4516 (phase-584 gate lanes). Cyclone is unchanged (05b3c9eda5,
`nros-sdk.lock` as it was).

Two island changes came with it. The parameter store's value capacities are
no longer defaulted (nano-ros issue 2768: the store is sized from what the
code declares), and the first build stopped in `nros-params`' build script,
"parameter `control_output` on node `/controller` is declared with a type
that needs it, so the parameter store needs NROS_MAX_STRING_VALUE_LEN, and
NROS_MAX_STRING_VALUE_LEN is stated nowhere". `[image_defaults]` now states
`knobs.params.max_string_value_len = 256` and `max_array_len = 32`, the
sizes every image ran with before (read back from the generated
`nros_params_config.rs`). And every image now serves the stock node
interfaces (nano-ros 6229085857, phase-556 W13), so the FVP controller image
has rosout and sim_time on besides the parameter services; its 4096-byte
`net_socket_service` stack overflowed into `.bss` (zsock_poll keeps
`POLL_MAX` = 256 `k_poll_event`s on it), the rosout dispatch guard read as
held, and the image printed no nros log record after
`nros: sched task priority set sched_task=\`control\` prio=9` (nano-ros
issue 2785). `prj-actuation.conf` now sets
`CONFIG_NET_SOCKETS_SERVICE_STACK_SIZE=16384` (13df09d), above the 13,312 B
floor nano-ros enforces here; the image is Live at 1.28 s model time. The
island sets no `CONFIG_NROS_CAPABILITY_*` in a conf fragment, no retired
clock symbol, and no image row's `features` differs from `[system]`'s, so
4504, 4468 and 4518 need nothing.
A third came with PR 4462 (nano-ros issue 2766): nano-ros's own Zephyr patch
set now adds the CTF `app_marker` event (id 0x70, same name and fields) and
the `k_thread_priority_set` CTF mapping, so the island's
`patches/zephyr/0001` and `0002` no longer applied after it and the FVP lane
stopped at Phase 1 (CI run 44889894023, ef5198d). They are removed (2c9cfca);
`0003` (out-of-tree tracing backend selection) stays. Local POSIX lane exit 0
on ef5198d. CI run 44892025658 (2c9cfca) green on all three lanes: the FVP
controller prints "Starting Controller Node", "Controller Node Started" and
"Actuation Safety Island is Live" at 1.28 s model time; AN536 Live at 8.74 s.
The FreeRTOS POSIX test programs' owned-entry census still cannot be taken
(warn only, as at 1866c0594f; it now stops compiling, not configuring: the
host census build generates no `safety_island_msgs` or `visionpilot_msgs`;
nano-ros issue 2805, fixed at ee02c58931, and the census is on since P8).

Before that, nano-ros main 1866c0594f (2026-11-20, 2b6fe0c). Over 011a9c4c5b it adds PR
4423 (issue 2758: the RMW ABI enums are pinned int-wide, so C and Rust agree
on their layout on arm-none-eabi) and PR 4430 (issue 2761: every RTOS runner
takes `nros_board_network_wait` as a weak reference). Cyclone is unchanged.
Local lanes on it: POSIX exit 0, AN536 exit 0 (controller Live at 8.9 s
model time; unit and loopback tests pass).

Before that, nano-ros main 011a9c4c5b (2026-11-20, d3a2941). Over 93368ca929 it adds PR
4414 (issue 2755): arm-none-eabi enums are one byte, and Cyclone's generic
QoS (plist) code treated enum fields as four, so validation read heap
padding and intermittently refused the AN536 controller's parameter
services (about 9 boots in 69 before, 0 in 50 after; Cyclone 05b3c9eda5 in
`nros-sdk.lock`). It also adds PR 4415 (issue 2753: `nros run --base-paths`
keeps the image argument). Local AN536 lane on it: controller Live at
11.9 s model time with no parameter-service error. CI run 44655818128
(d3a2941) green on all three lanes.

Before that, nano-ros main 93368ca929 (2026-11-19, 5b600fe). Over 9afb5c8a19 it adds the
nano-ros issue 2704 fix (PRs 4223, 4278): the Zephyr road now generates the
runtime's own `rcl_interfaces` types for Cyclone, so the FVP image's six
parameter services come up. At 9afb5c8a19 the image booted and printed
"parameter services could not be created for node /controller ...
Transport(Unsupported)" and ran without them. Booted on the FVP
(user-mode networking) at 93368ca929: no such line and no descriptor
overflow, "parameter store: 164 slots ... carved", Live, and the
controller logging through 121 s. `nros-sdk.lock` records the sources and
system packages this build resolved.

Before that, nano-ros main 9afb5c8a19 (2026-11-18). Over a49a8dacaf it adds PR 4190
(575f694215, issue 2689: `SourceMetadata` reads the schema v6 probe
sidecar and a stamp failure is loud), which fixes the configure break
below; the Zephyr FVP controller image configures, links and boots on it
(P6). play_launch and rlm are unchanged; `nros build --dry-run` resolves
fvp, fvp-tap and s32z. CI run 44262797472 (9be8383) is green on all
three lanes.

Before that, a49a8dacaf (2026-11-18). Over 5871cd6e45 it adds PR 4016
(67ba69c7ef, issue 2678: `nano_ros_add_plain_executable`), 4011
(e7827f2195 / 41ffa35b7f, issue 2679: a Zephyr board network file renders
into `NET_CONFIG_*`), 4018 (f3d185fd44: a launch value of another type
than its declaration stops the boot), the CAN frame driver's Zephyr backend
(7e9088d214, 61364bbd78) and issue 2650 (d8c4a1383f, a49a8dacaf: the
probe records the longest parameter description). play_launch and rlm are
unchanged, so the contract needs no migrate; `nros build --dry-run`
resolves fvp, fvp-tap and s32z.

Broken at a49a8dacaf (nano-ros, fixed by 4190): the Zephyr FVP
controller configure stops in `NanoRosPromise.cmake:402` ("this image's
entity inventory was composed after this configure's readers ran, and no
`nros configure` seeded them"). Cause: since d8c4a1383f the C++ metadata
probe emits `parameter_description_max_len` /
`parameter_constraints_max_len`, but the CLI's `SourceMetadata`
(`nros-cli-core/src/orchestration/source_metadata.rs`,
`deny_unknown_fields`) has neither field, so `stamp_provenance` fails to
parse the sidecar and `metadata_refresh.rs` drops the error (`let _ =`).
`src/controller_pkg/metadata/controller.json` is rewritten with no
`provenance` on every `nros configure`, reads stale at once, and the
image's configure takes no seed. zephyr-s32z stops the same way. CI run
44203831657 (c35a136): FreeRTOS POSIX and FreeRTOS AN536 green, Zephyr FVP
red at this configure in phase 1 (job 134464551728).

Before that, 5871cd6e45 (2026-11-17), past the nros11 tag (09219edc75).
Over e845661f0b it adds PR 4080 (89d696e5d7, issue 2652: `nros build`
passes its own `-D_NANO_ROS_CODEGEN_TOOL` on every configure it starts),
4039 (f29f50aa0d, issue 2630: `fabsl` / `copysignl` in nano-ros's Zephyr
`<cmath>` on newlib aarch64), 4086 (3ceb48628d, issue 2631: board
`s32z270-rtu0-zephyr`, the revision in `west_board`), 4066 (3c2e8cf685:
board-facts uses `nros build`'s lookup and finds workspace board packages),
4096 (5871cd6e45, issue 2632: board `s32z270-freertos-rtd`), 4090
(`PYO3_PYTHON` pin), 4095 and 4081 (play_launch 0.36.0, rlm v0.3.27; the
contract needed no edit). The workarounds these made dead went, each its own
commit (below).
CI run 43968504048 (adc0cab) is green on all three lanes: Zephyr FVP 24
min, FreeRTOS POSIX 13, FreeRTOS AN536 13.

Before that, e845661f0b (2026-11-17): over ea94566e87 it adds PR 4063 (phase-567 W4, an island-shaped workspace in
nano-ros's merge queue) and 7f2e306c13 (issue 2644, a C + Rust image with no
C++ source configures and seeds its bounds); the island needed no change for
either.

Earlier on this branch, ea94566e87 (2026-11-16): a
declaration with no store slot stops the boot (PR 4030, issue 2634), a launch
list parameter seeds as a typed array (PR 4034, 2638), `RCLCPP_*_THROTTLE` on
the clock argument plus `_ONCE` / `_SKIPFIRST` (PR 4042, 2636),
`list_parameters` past 64 names with rclcpp's prefix and depth filtering
(PR 4043, 2639), and a metadata probe store of 1024 (PR 4044, 2640). Every
param file and launch value was re-checked for the coming type-mismatch
refusal: every double is a float literal, every integer an integer.

### How nano-ros-next is built and tested

- `nros_cli_select` (scripts/nros-cli.sh) with `NROS_DEV_CLI` unset compares
  `modules/nros` with the tag of the release `nros-toolchain.toml` pins
  (fetching that one tag when a narrow clone lacks it). Here the two differ,
  so it builds the CLI and the launch resolver from `modules/nros` and logs
  `nros-cli: modules/nros is <sha>, not release nros-<v> (<tag sha>):
  building the source CLI`. Since pin 3106e89f96 the two agree here too:
  `nros-toolchain.toml` pins the dated nightly (now `nightly-2026-12-05`),
  whose tag (`nros-nightly-2026-12-05`) is the submodule's commit, so this branch
  takes the release path (the prebuilt nightly), as `nano-ros` does with
  `0.6.0-nros11`. `NROS_DEV_CLI=1` forces source, `NROS_DEV_CLI=0` forces
  release. A pin that is no nightly's tag goes back to the source path.
- The submodule, `west.yml` and `nros-toolchain.toml` move together
  (LOCKSTEP).
- After a pin bump: `git -C modules/nros submodule update --init
  packages/cli/third-party/play_launch`, then `just setup-launch-resolve` in
  `modules/nros` (or let the source path's own cargo build do it).
- CI: `build-ci.yml` runs on push to `main` only, so a `nano-ros-next` run is
  dispatched: `gh workflow run build-ci.yml -R
  NEWSLabNTU/autoware-safety-island --ref nano-ros-next`. At e845661f0b run
  43919140736 is green on all three lanes (Zephyr FVP 22 min, FreeRTOS
  POSIX 11, FreeRTOS AN536 11), each on the source CLI.
- The source CLI is built once per run: a select exports
  `NROS_CLI_SOURCE_BUILT=<commit>` on a clean checkout, and a child select
  (build.sh under a lane) of the same commit skips cargo. Without it every
  select rebuilt the CLI and resolver for about 2 min (pyo3 reruns on the
  PATH the select changes; cargo-nano-ros's build script watches all of
  `packages/`, target/ included); the Zephyr lane selects seven times and
  took 35 min.
- The one contract (`controller_bringup/launch/system.contract.yaml`) is
  already in rlm v0.3.27's spellings: it parses, and `migrate` finds 0
  edits (a node's own `paths:` keep the word), so nano-ros PR 4081 needs no
  island change.
- `build.sh` no longer states `-D_NANO_ROS_CODEGEN_TOOL=<cli>` on an
  `nros build` configure (PR 4080). The Zephyr test programs keep it: there
  `build.sh` runs `west build` itself, not `nros build`.

### Dropped on nano-ros-next (pin a49a8dacaf)

Each is done on `nano-ros-next` only; on `nano-ros` it waits for nros12.

- c35a136, `controller_pkg/CMakeLists.txt`: the private
  `_NROS_IN_IMAGE_ADD_EXECUTABLE` switch around `can_vcan_sender`'s
  `add_executable` (P9, issue 4016, PR 4016's
  `nano_ros_add_plain_executable`). `./build.sh --platform freertos-posix
  --can-output-test` builds the sender as a plain x86-64 PIE with its own
  `main` and no nros entry symbol; it runs and reports the missing
  `SAFETY_ISLAND_CAN_IFACE`.

- cdc5c01, `build.sh`: the `-D_NANO_ROS_CODEGEN_TOOL` on the Zephyr
  controller and FreeRTOS `nros build` configures (PR 4080). The existing
  `build/zephyr-fvp` and `build/freertos-posix` directories build.
- 6d3d71e, `asi_common/CMakeLists.txt`: the `fvp_baser_aemv8r`
  `-Dfabsl(x)=...` define (P9, issue 4017, PR 4039). zephyr-fvp rebuilds
  its 34 C++ units and links.
- 940e06f, 57d3fb1, b8ef477, `src/eigen/` (new), `asi_common/CMakeLists.txt`
  (the `asi_eigen` target, the host Eigen lookup and the configure-time
  copy-and-patch, removed), `src/autoware/` (P9, issue 4013). nano-ros
  closed 4013 won't fix: it ships no general-purpose C++ library, and a
  package finds and links its own as it would without nano-ros. So
  `src/eigen` is a workspace package: upstream Eigen 3.4.0's headers
  (tarball sha256 b4c19846...6e626) with the psincos patch applied in the
  tree (`patches/` keeps it as the record), a `cmake/Eigen3Config.cmake`
  defining `Eigen3::Eigen`, and a `CMakeLists.txt` that sets `Eigen3_DIR`
  there and calls `ament_package()`. `autoware_controller_libs`
  `<depend>`s on `eigen` (so the image closure configures it first) and
  writes upstream's `find_package(Eigen3 3.4 REQUIRED)`. It does not need
  the pin: the same change works on `nano-ros`. Built: freertos-an536,
  zephyr-fvp, freertos-posix, and zephyr-s32z on a fresh directory; each
  configure caches `Eigen3_DIR=src/eigen/cmake`, none reads
  `/usr/include/eigen3`. zephyr-s32z text / data / bss 1948912 / 43964 /
  4595678 (was 1947888 / 43964 / 4595678): `.text` unchanged, rodata +1024
  (Eigen's assert `__FILE__` strings carry the longer path). CI run
  44083208345 green (an536, posix, fvp).
- Checked, kept at that pin (gone at 7066a4c436, see T4 below): the
  controller_pkg `add_subdirectory` fallbacks (`:18-23`). Without them the metadata probe fails: its generated
  `CMakeLists.txt` adds `src/controller_pkg` alone, not the package's
  `<depend>` closure, so `controller_node.hpp` cannot find
  `autoware/trajectory_follower_base/control_horizon.hpp` and `nros build
  freertos-posix` stops ("1 metadata probe(s) failed"). The `TARGET app`
  block (`:65-70`) is not a fallback but the Zephyr entry's include
  context; not touched. `src/autoware` gets the same fallback for `src/eigen`.
- a3e3df1, `src/s32z270_zephyr_board/` (removed), `build.sh`
  (`-DBOARD_REVISION=D`, the `NROS_EXTRA_BOARD_PATH` export),
  `system.toml` and the S32Z docs (P11, issue 4014, PRs 4086 and 4066):
  `[image.s32z]` names nano-ros's `s32z270-rtu0-zephyr`. The image still
  states what that board leaves to it: `CONFIG_MAIN_STACK_SIZE=32768` and
  the C++ runtime (`zephyr/prj-actuation.conf`; the S32ZE SoC default 1024
  wins otherwise), and `hal_nxp` in `actuation_module/west.yml` (not in
  nano-ros's west allowlist). Read back from the build: the configure says
  `Board: s32z2xxdc2, Revision: D`; `zephyr.dts` chooses `uart9` (Zephyr's
  revision-D overlay), `can0` (the RTU0 devicetree) and `sram2` (nano-ros's
  overlay). zephyr-s32z links on a fresh directory: text / data / bss
  1947888 / 43964 / 4595678, RAM 89.72% of 7 MiB (nros11, P12: 1954456 /
  43972 / 4556655).
- Not switched: `[image.s32z2]` to `s32z270-freertos-rtd`. That variant
  refuses a configure without both `NXP_FREERTOS_S32ZE_DIR` and
  `S32_RTD_PATH`, and `s32z2_board_glue` stops the configure when
  `S32_RTD_PATH` is set (its RTD source wiring is the hardware bring-up's,
  phase-4 W5.b item 5). So the switch lands with that wiring, on a host with
  the NXP trees: the image (or a second one) names `s32z270-freertos-rtd`;
  `build.sh` passes `NXP_FREERTOS_S32ZE_DIR` (what
  `scripts/provision-nxp-freertos.sh` stages) instead of `FREERTOS_DIR` /
  `FREERTOS_PORT`; the pthread shim keys its `xTaskCreate*Fpu` choice on the
  variant's `nrosconfigTASK_CREATE_FPU` (its `config-rtd/FreeRTOSConfig.h`)
  instead of the `ASI_S32Z2_NXP_PORT` switch in `asi_common/CMakeLists.txt`.
  The s32ct_config submodule and the NXP RTD are not on this host, so none
  of it can be built here.
- Pin 1866c0594f, 7cfb9bc, the seven `src/autoware/*/CMakeLists.txt`:
  the add-once guard (`if(TARGET <self>) return()`) at the top of each
  Autoware package (P9). nano-ros issue 2756 (00dbf47f37): the generated
  Zephyr application adds an image's packages in `<depend>` order, as the
  FreeRTOS road's `ORDER_FROM_DEPENDS` does, so a package's own line comes
  before any dependent's fallback looks for it. The `add_subdirectory`
  fallbacks stay (see "Checked, kept" above). Local lanes without the
  guards (2026-11-20): `run-freertos-posix-ci.sh` exit 0,
  `run-freertos-an536-ci.sh` exit 0 (controller Live at 8.9 s model time),
  `run-zephyr-fvp-ci.sh` exit 0 (all six phases; phase 1 controller Live,
  `prio=9`; phase 5 builds the fvp-tap controller image).
- Pin 1866c0594f, 35229f3, `build.sh`, `controller_bringup/system.toml`
  (P11, issue 4007, nano-ros issue 2629, cbbcf089a6): the controller
  images' FVP model parameters come from rows, not `ARMFVP_EXTRA_FLAGS` in
  the environment. fvp-aemv8r-smp's `[board.run.fvp] params` states the
  SMSC 91C111 enable and promiscuous mode; the four tap images state
  `run.nic = { tap = "tap0" }` (host bridge TAP mode); the four trace
  images state `run.fvp.params = ["bp.pl011_uart1.out_file=trace.ctf"]`,
  relative to the build directory the model runs in (the old default
  path). `nros build` hands them to `armfvp.cmake` as
  `-DARMFVP_EXTRA_FLAGS`. `TRACE_OUT_FILE` is gone (its one caller,
  `capture-fvp-trace.sh`, passed the default); `FVP_TAP_INTERFACE` other
  than tap0 now stops a controller build with a pointer to the rows.
  Read back from the generated `run_armfvp` command: fvp ends
  `-C bp.smsc_91c111.enabled=1 -C bp.smsc_91c111.promiscuous=1`; fvp-tap
  adds `-C bp.hostbridge.userNetworking=0 -C
  bp.hostbridge.interfaceName=tap0`; fvp-trace adds `-C
  bp.pl011_uart1.out_file=trace.ctf`. Local `run-zephyr-fvp-ci.sh` exit 0
  (six phases).
  Not covered: the Zephyr test programs (`build_zephyr_test`, the
  hand-written west application `test/zephyr_app`) are no bringup image,
  so no board or image row reaches them, and the board's
  `[board.run.fvp]` params are applied only on `nros build`'s west road.
  `build_zephyr_test` states the same parameters itself, now as a
  `-DARMFVP_EXTRA_FLAGS` cache list (always passed) instead of the
  environment, and keeps `FVP_TAP_INTERFACE` (the tap CI lane's CAN
  tunnel program reads it). They go when the test programs become images
  (P10's FVP half). `scripts/run-tap-demo.sh` still exports `-C
  cache_state_modelled=0` for interactive demo runs; Zephyr's
  `armfvp.cmake` appends the environment after the rows, so it still
  applies.
- CI run 44738961021 (35229f3, both entries above) green on all three
  lanes; local FreeRTOS POSIX and AN536 lanes rerun on 35229f3, exit 0
  (AN536 controller Live at 9.4 s model time). `can_vcan_sender` was
  already `nano_ros_add_plain_executable` (c35a136); no use of the private
  `_NROS_IN_IMAGE_ADD_EXECUTABLE` is left.

What remains of P9 and P11 after this:

- P9: nothing on nano-ros-next. The `add_subdirectory` fallbacks went at
  pin 7066a4c436 (T4, below); the Autoware packages' add-once guard is
  gone (nano-ros issue 2756, see below).
- P11: the NETC netif glue (`s32z2_board_glue`; nano-ros's RTD variant has
  none, issue 4015 stays open for it); the NXP `port.c` Thumb-resume patch
  (`vendor_patched/port.c.patch`), NXP-licensed source the island cannot
  hand upstream as is; the RTD switch above; one pin (4006). The west
  import is done since pin d92c369a14 (issue 2880, below). The Zephyr patch 0003 is nano-ros's since pin 55d9a6d761 (issue
  2878, below). The trace
  marker is nano-ros's (4009, T4 below). FVP model
  parameters come from the board and image rows (4007, see below), except
  for the test programs, which are no image.
- P7 (CAN behind one interface) is done on nano-ros-next (pin 118cfd3f09)
  over the board-owned CAN frame driver (4012).

### Dropped on nano-ros-next (pin 7066a4c436, T4)

nano-ros phase-478 T4: each workaround whose nano-ros fix is in the pin,
one commit each on branch `t4-cleanups`, landed on `nano-ros-next`. Each
fix was checked with `git merge-base --is-ancestor <fix> 7066a4c436`.
CI run 45151249929 (ebb1924) green on all three lanes: FreeRTOS POSIX
31 min (unit test 0.3 s, loopback 2.2 s), FreeRTOS AN536 33 min ("nros:
wall clock from board"; unit test 3.8 s, loopback 6.0 s), Zephyr FVP 57
min ("nros: wall clock from sntp"; unit test 6.1 s). freertos-an536
controller text 1605928 -> 1606468 (+540: the seven markers are calls
now, where `CONFIG_TRACING_CTF` compiled them away off Zephyr); data and
bss unchanged.

- 2d54310, controller_pkg and the seven `src/autoware/*/CMakeLists.txt`:
  the `add_subdirectory` fallbacks for `asi_common`, `eigen` and each
  other (P9). The metadata probe adds a node package's workspace
  `<depend>` closure (nano-ros issue 2680, PR 4153, 444e3f7c5c). `nros
  build controller_bringup:freertos-posix` probes and links without them.
- 7dc229f, controller_pkg, the seven Autoware packages, `asi_unit_test`,
  `asi_dds_loopback_test`: the `NROS_BRINGUP_DIR` guards (P10). A
  generated root adds only its bringup's closure (nano-ros issue 2754,
  976970a3da): the `unit_test_bringup:freertos-posix` root adds
  `asi_common` and `asi_unit_test` alone.
- aa44bfd, `.github/scripts/ci-helpers.sh` and the two FreeRTOS lanes:
  `nros_run_program` (`nros run --plan` over a dry-run plan with the ELF
  added) is gone; the lanes `nros build` and `nros run` the test images
  (nano-ros issue 2752, 68aaaaebe0: the executable comes from CMake's
  file API). POSIX: unit test matched at 0.3 s, loopback at 2.3 s.
- Kept, P10: the `asi_common` fallback in `asi_unit_test` and
  `asi_dds_loopback_test` (removed in 78c7e37, restored by its revert).
  The census of an owned entry is a host build of the entry package
  alone, and it does not add the package's workspace `<depend>`s (nano-ros
  issue 2680 covers the metadata probe only). CI run 45143801025 on a
  clean checkout: `unit_test_bringup:freertos-posix` and
  `:mps3-an536-freertos` stop in `NanoRosLeafEntityFacts.cmake:291` ("the
  census could not be taken"; `unit_test.cpp:23: fatal error:
  common/clock/clock.hpp: No such file or directory`). Locally the same
  change passed only because the census read fresh: its one freshness
  input is the host binary, which an edit of the entry's `CMakeLists.txt`
  does not rebuild. Both reported to nano-ros. The Zephyr entries
  (`asi_*_zephyr`) keep theirs too: the entry is the west application
  itself, and asi_common is a Kconfig-only Zephyr module.
- cc4892c, `asi_common/include/common/diag/trace_marker.hpp`: the markers
  call `rclcpp::trace_marker` (nano-ros issue 2641, dbd56b4bf9) instead of
  declaring `sys_trace_app_marker` under `CONFIG_TRACING_CTF` (P11, 4009).
  On Zephyr the sched-task entry's default sink writes the same CTF
  `app_marker` event. `controller_bringup:fvp-trace`, 35 s on the FVP:
  4866 `app_marker` events, 1195 cycle enter / 1194 exit markers, period
  p50 30.000 ms, beside the executor's callback events.
- Kept, P3: the C++ `declare_parameter()` defaults. The probe seeds launch
  values (nano-ros issue 2640, a7574ca6eb) only when every launch
  instance agrees. Two models name `/controller`, `system_model.yaml`
  and `system_carla_model.yaml`, and they differ on `wheel_base` (2.74,
  3.005), `max_pitch_rad` (0.1, 0.2) and `min_pitch_rad` (-0.1, -0.2), so
  the probe constructs the node on its declaration defaults for every
  parameter. Without the defaults (`declare_parameter<T>(name)`, 148
  calls) the probe exits 1 and `nros build controller_bringup:freertos-posix`
  stops ("1 metadata probe(s) failed ... the node cannot be constructed on
  its declaration defaults ... its launch instances disagree"). Keeping
  defaults for only those three parameters fails the same way. Reported
  to nano-ros: seed the agreeing parameters and fall back per parameter,
  or probe per model.
- Kept, P10/P11: `build.sh` `build_zephyr_test`'s FVP model parameters
  (`-DARMFVP_EXTRA_FLAGS`, `FVP_TAP_INTERFACE`). The test images take the
  board's rows (nano-ros issue 2629); what is left of `test/zephyr_app`
  (the tap UDP tunnel CAN build the FVP tap lane runs, and the
  trace / statistics builds) is no image and still needs them.

### Dropped on nano-ros-next (pin 9c6b9aebdb)

Each fix is in the pin (`git merge-base --is-ancestor`). CI run
45185201105 (b1de533) green on all three lanes: FreeRTOS POSIX 20 min,
FreeRTOS AN536 28 min, Zephyr FVP 46 min (unit test matched at 4.4 s;
every `nros build` printed "Zephyr tree .../zephyr (the west workspace
... this project is in")).

- `src/asi_tests/asi_*_zephyr/CMakeLists.txt`: the hand-set
  `NROS_INTERFACE_SEARCH_PATH` (P10). `nros build` puts the workspace's
  `src/` on an owned west entry's search path (nano-ros issue 2876, PR
  4696). `test/zephyr_app` keeps its line: it is a plain west application
  `build.sh` builds with `west build`, not an owned entry.
- `.github/scripts/run-zephyr-fvp-ci.sh` (`nros_fvp`) and `build.sh`
  (`build_zephyr_controller`): `--zephyr-workspace "${ROOT_DIR}"` on `nros
  build` and `nros run` (P10). nros takes this checkout, the nearest
  `.west/` whose manifest lists `zephyr`, ahead of the store's Zephyr
  workspace (nano-ros issue 2877, PR 4698).
- Kept: `bootstrap-asi.sh`'s `nros setup board fvp-aemv8r-smp
  --zephyr-workspace "${ROOT}"`. The flag is required there (it names the
  tree the patch set is applied to); the issue 2877 ladder is `nros build`
  and `nros run`'s.

### Dropped on nano-ros-next (pin d92c369a14)

Each fix is in the pin (`git merge-base --is-ancestor`). CI run 45769783165
(f9d1e59) green on all three lanes: FreeRTOS POSIX 23 min, FreeRTOS AN536
39 min, Zephyr FVP 53 min.

- `actuation_module/west.yml`'s own `cmsis`, `hal_nxp` and `zephyr-lang-rust`
  entries (P11). `self: import:` names nano-ros's
  `packages/boards/nros-board-zephyr/boards/s32z270-rtu0-zephyr/west-downstream.yml`
  (issue 2880, PR 4817), the way nano-ros's board schema page says a consumer
  imports it; nano-ros's `just check zephyr-west-downstream` holds its
  revisions to nano-ros's own Zephyr pins. The revisions are the ones the
  island pinned (Zephyr v3.7.0's for `hal_nxp` and `cmsis`). nano-ros stays
  `import: false` and the fragment names neither `zephyr` nor `nano-ros`, so
  `west list` still shows zephyr at v3.7.0.
- Moved: `hal_nxp` and `cmsis` from `actuation_module/zephyr_modules/hal/` to
  the fragment's `modules/hal/nxp` and `modules/hal/cmsis` (Zephyr's own
  layout). A west `path-prefix` cannot keep the old paths: it prefixes every
  imported path (`.../modules/hal/nxp`) and would move `modules/lang/rust`
  too. The build finds the modules through `west list`
  (`zephyr_modules.txt` names `modules/hal/nxp`); nothing read the old paths
  but the CI cache list, which drops them.
- New: `.github/scripts/ensure-nros-checkout.sh`. A self-import is read from
  disk, so `west update` cannot load the manifest before `modules/nros`
  exists, and a stale checkout would hand it an older fragment. The Zephyr
  CI job (after its cache restore), `release.yml` and the FVP tap lane's
  workspace set-up put `modules/nros` at the gitlink first, as a clone of
  its own with a `newslab` remote and the tags (the shape `west update`
  leaves: the lockstep check fetches that remote, `nros-cli.sh` reads the
  release tag). `bootstrap-asi.sh` already ran `git submodule update --init
  modules/nros` before `west update`.
- Checked locally: the FVP lane and FreeRTOS POSIX and AN536 lanes (the CI
  scripts), and zephyr-s32z on a fresh directory: `Board: s32z2xxdc2,
  Revision: D`, links, text / data / bss 1991436 / 49612 / 3315565, RAM
  72.95 % of 7 MiB (was 89.72 %; the heap floor of issue 2780). Its first
  build stopped in nano-ros's post-link stack-floor check
  (`nros-stack-floor.py`, Python `RecursionError` in the walk's worker pool);
  the same build dir rebuilt clean, check included. Every fresh zephyr-s32z
  build since has done the same (see pin 1a638e9958).

### Dropped on nano-ros-next (pin 650d92fbb0)

Checked against nano-ros main 650d92fbb0 with the prebuilt CLI
`nightly-2026-12-06`, no `nros-sdk.lock` change. CI run 47610756666
(bb89176) green on all three lanes: POSIX job 145959667597 ("parameters:
149 declared, 149 seeded, 6 param files"; rosbag replay 0.0067 rad), AN536
145959667460, FVP 145959667662; every lane's controller boots "domain 2
(baked)", and the census host counts 189 parameters for linux_entry. The
pin alone (2a52ac6, run 47610415843) was green on POSIX and AN536; its FVP
tap tunnel failed the SNTP re-sync check ("a stamp carried the old offset
outside the step window"), green on rerun. The check's own fault, fixed
after: scripts/sntp-server.py logged its step in the same millisecond as
its last 0-offset answer (...684.737), run-fvp-tap-resync.sh took that
answer for the first post-step one (`a >= step_at`) and closed the step
window at +2.0 s, before the real first post-step answer (+2.17 s; nano-ros
applied it 0.02 s later). The checker now tells the answers apart by the
offset each answer line names; on that run's artifacts it reports the
first post-step answer at +2.17 s and passes.

- bb89176, the P3 `declare_parameter()` defaults: 143 calls (142 names) in
  `mpc_lateral_controller.cpp` (54), `pid_longitudinal_controller.cpp`
  (60), `vehicle_info_utils.cpp` (10) and `controller_node.cpp` (19) now
  state no default, as upstream Autoware's do; the values live only in
  `controller_bringup/config/` and the launch args. The other declarations
  of the 149 had none already (the `has_parameter() ? get : declare`
  idiom for `ego_nearest_*`). Issue 2901's per-key seeding seeds every key
  the two `/controller` models agree on; the three that differ
  (`wheel_base`, `max_pitch_rad`, `min_pitch_rad`) are launch args of each
  model. Upstream ASI main keeps its C++ defaults in `src/autoware/`, so a
  merge of upstream main conflicts on those lines: keep ours.
- Census: 187 -> 189 parameters for linux_entry since f9328488ab (witness
  run 47561052601). The two added rows are `ego_nearest_dist_threshold` and
  `ego_nearest_yaw_threshold`: on f9328488ab `has_parameter()` answered
  true for their undeclared launch seeds, so nothing declared them; after
  issue 3020's fix (#5546) the first caller does (dump runs 47566617280 and
  47566614771).

### Dropped on nano-ros-next (pin f9328488ab)

Checked against nano-ros main f9328488ab with the prebuilt CLI
`nightly-2026-12-05`. CI run 47494394004 (d12ccdb) green on all three lanes:
FreeRTOS POSIX 18 min, FreeRTOS AN536 15 min, Zephyr FVP 38 min. On the
POSIX lane `entity-census take` takes the census of both owned test
entries (`fresh`), and the unit and loopback tests pass on `nros run`.

- d12ccdb, `nros-sdk.lock`: `[source.freertos-kernel]` moves to
  c365701264, the SDK's pin. nano-ros 514e22f31f moved the kernel to the
  NEWSLabNTU/FreeRTOS-Kernel fork (V11.2.0 plus one commit: the POSIX
  port's tick catches up with host time under load). Without it both
  FreeRTOS lanes of run 47490062370 stopped after the build with "the
  build finished, but it resolved off the pin set"; `nros update --source
  freertos-kernel` wrote the one-line diff.

- 2c56d62, `src/asi_tests/asi_unit_test` and `asi_dds_loopback_test`: the
  `if(NOT TARGET asi_common) add_subdirectory(...)` fallback (I50, kept at
  3106e89f96 above). nano-ros issue 3011 (#5487, 3281e4dfa4) makes
  `probe_deps::workspace_deps` scan the whole workspace `src/` for a
  nested entry, so the census host build of
  `unit_test_bringup:freertos-posix` and
  `dds_loopback_test_bringup:freertos-posix` finds
  asi_common through the entry's package.xml `<depend>`.
- Kept, P3: the C++ `declare_parameter()` defaults (issue 2901, behind
  3020), as at 3106e89f96.
- Gone after the pin, aee830d: `nros_release_sources`. The board plans of
  `nros setup <board> --rmw <rmw>` bring every source it fetched, and
  `nros setup linux --rmw zenoh` the census host's (issue 3109, in the pin).
  CI run 47500986362 green on all three lanes.
- Added after the pin, 2f4e908: the board re-ask (nano-ros issue 2866,
  #4767, in the pin). The AN536 and S32Z2 images state
  `knobs.clock.board_resync_interval_ms = 2000`; the island's SNTP task
  (`board_wall_clock.cpp`) re-queries every `ASI_SNTP_REQUERY_MS` (2 s)
  while nano-ros keeps asking, behind a sequence lock; the controller logs
  "Stamp clock moved: <+/-n> s" when the wall clock moves 10 s or more
  against the age clock (nano-ros counts no step for a re-answer by the
  latched source, RFC-0141 D2). The AN536 lane steps its responder +1000 s
  15 s after its first answer and expects the line: CI run 47498108573,
  step at 08:25:29.30, answer at +1000 s at 30.35, "Stamp clock moved:
  +1000 s at cycle 481" at 32.36. That is the evidence nano-ros issue 0772
  closes on (criterion 3 amended to it, nano-ros #5532).
- Kept, as at 3106e89f96: the other non-nano-ros items listed there. Still
  open upstream: 2982, 3013, 2632 / 4015, 4006.

### Dropped on nano-ros-next (pin 3106e89f96)

Every workaround this document still lists, checked against nano-ros main
3106e89f96 with the prebuilt CLI `nightly-2026-12-03`. One goes. CI run
47321175588 (921b666) green on all three lanes: FreeRTOS POSIX
14 min, FreeRTOS AN536 19 min, Zephyr FVP 34 min.

- 921b666, `controller_pkg/CMakeLists.txt`: the `if(TARGET app)` block
  (P9's `:65-70`, "To confirm"), which added controller_pkg's include
  directories, the six Autoware packages and asi_common to Zephyr's `app`.
  nano-ros's `nano_ros_entry()` already does it: on Zephyr it links the
  component libraries into `app` through the entry's sidecar target and
  copies each linked component's `INTERFACE_INCLUDE_DIRECTORIES` onto
  `app` (`cmake/NanoRosEntry.cmake`, phase-263 C2c, 9333619625). The block
  was redundant before this pin; the a49a8dacaf note above left it
  untouched. A fresh `./build.sh --platform zephyr-s32z` compiles the entry
  TU and links, text / data / bss 2002136 / 49612 / 1219048; the FVP
  controller image is the Zephyr FVP lane's. `freertos-s32z2` (no `app`)
  links too, 1593840 / 21384 / 1191556.
- Kept, I50: the `asi_common` fallback in `asi_unit_test` and
  `asi_dds_loopback_test`. Removed on a fresh build directory, `nros build
  unit_test_bringup:freertos-posix` stops at the census as before
  (`unit_test.cpp:23:10: fatal error: common/clock/clock.hpp: No such file
  or directory`, `NanoRosLeafEntityFacts.cmake:324`, "the census could not
  be taken"). nano-ros archived issue 2899 as fixed, but
  `probe_deps::workspace_deps` (unchanged since 444e3f7c5c) still scans the
  entry's parent directory: for `src/asi_tests/asi_unit_test` that is
  `src/asi_tests`, so the generated `census-project-include.cmake` adds no
  package. Reported to nano-ros as a gap of its own.
- Kept, P3: the C++ `declare_parameter()` defaults. Per-key seeding (issue
  2901, b5b5b581c5) was reverted for nros12 (a73e626748, in this pin) and
  2901 is open again, behind issue 3020 (`has_parameter()` answers true for
  an unadopted launch seed). `probe_seeds.rs` seeds all or nothing, and the
  two `/controller` models still differ on `wheel_base`, `max_pitch_rad` and
  `min_pitch_rad` (system.toml `[image.freertos-posix-carla]` args).
- Checked, already gone: the P9 `fabsl` define, the Eigen workarounds,
  `src/s32z270_zephyr_board/`, `-DBOARD_REVISION=D` and the
  `NROS_EXTRA_BOARD_PATH` export (`git grep` finds none in the island's
  build files), and the `add_subdirectory` fallbacks of controller_pkg and
  the Autoware packages. `nros dev image board-facts src/controller_bringup
  --deploy s32z` with no `NROS_EXTRA_BOARD_PATH` resolves
  `NROS_BOARD=s32z270-rtu0-zephyr` from the installed SDK's board tree.
- Kept, not nano-ros fixes in this pin: the Zephyr test entries' own
  `add_subdirectory` of asi_common (an owned west entry adds its own,
  issue 2861); `build_zephyr_test`'s FVP parameters and `test/zephyr_app`'s
  search path (no image); `run-fvp-tap-tunnel.sh`'s own model start (no
  nros in the netns container); `bootstrap-asi.sh`'s `--zephyr-workspace`;
  `nros_release_sources` (gone at aee830d, see pin f9328488ab; an installed SDK carries no zenoh-pico or mbedtls
  source; nano-ros is fixing it); the FreeRTOS `board_wall_clock.cpp` SNTP
  task (the design, 0772). Still open upstream: 2982 (the S32Z stack-floor
  walk), 3013 (the SNTP boot window), 2632 / 4015 (the RTD variant's NETC
  netif), 4006.

### Dropped on nano-ros-next (pin 0e4afce2fa, I50 and P10)

nano-ros phase-478 I50 and I51 (issues 2899 and 2900) are fixed in the pin.
CI run 46009994514 (7fa7ca0, the tree of 762ebf0 before its rebase onto
the docs-only 9745663) green on all three lanes: FreeRTOS POSIX
29 min (unit test 0.3 s, loopback 2.1 s, the `nosuch0` refusal matched at
0.1 s with `--forbid`), FreeRTOS AN536 37 min (unit test 3.9 s, loopback
6.1 s), Zephyr FVP 42 min (unit test 4.3 s, loopback 4.5 s, CAN output
19.2 s, the tap tunnel 1 command). Checked locally on a fresh worktree:
the FreeRTOS POSIX lane (`run-freertos-posix-ci.sh`, exit 0) and `nros
build` of `controller_bringup:an536` and `unit_test_bringup:mps3-an536-freertos`.

- Kept, I50: the `asi_common` fallback in `asi_unit_test` and
  `asi_dds_loopback_test`. a3c3421 removed it; CI run 46002985809
  (f3cb3d6, now bfcfba9) stopped both FreeRTOS lanes at the
  `unit_test_bringup` census as run 45143801025 did (`unit_test.cpp:23:
  fatal error: common/clock/clock.hpp: No such file or directory`,
  `NanoRosLeafEntityFacts.cmake:324`, "the census could not be taken"), and
  the local POSIX lane on a fresh worktree did the same; 762ebf0 puts it
  back. The census now adds the entry's workspace `<depend>` closure (issue
  2899), but the closure (`probe_deps::workspace_deps`) scans the entry
  package's parent directory for workspace packages. For
  `src/asi_tests/asi_unit_test` that is `src/asi_tests`, which holds no
  `asi_common`, so the generated `census-project-include.cmake` adds
  nothing. The metadata probe works because `controller_pkg` and the
  Autoware packages sit directly under `src/`. Reported to nano-ros.
- Kept, I50: the same `add_subdirectory` in the Zephyr entries
  (`asi_unit_test_zephyr`, `asi_dds_loopback_test_zephyr`,
  `asi_can_output_test_zephyr`). There it is not a census workaround: an
  owned west entry is the application itself, and `nros build` adds a
  workspace `<depend>` to it as a Zephyr module only
  (`owned_entry_zephyr_modules`, issue 2861), which for `asi_common` is its
  Kconfig (`zephyr/module.yml` has no `cmake:`). A generated west
  application `add_subdirectory`s its closure; an owned one adds its own.
  Each entry now says so.
- P8, `asi_common/CMakeLists.txt`: the header comment no longer lists a
  `PLATFORM_*` define or the Zephyr network bring-up. Neither exists since
  pin 1a638e9958; `git grep PLATFORM_ actuation_module` finds only the CAN
  header's include guard.
- P10, `.github/scripts/run-freertos-posix-ci.sh`: the `CYCLONEDDS_URI`
  `nosuch0` refusal is graded by `nros run --expect "RMW session open
  failed" --forbid "Actuation Safety Island is Live"`, not by a teed log
  and `forbid_marker`. `ci-helpers.sh` loses the helpers no lane calls any
  more: `run_with_timeout`, `run_command_with_timeout`, `kill_with_timeout`,
  `require_marker` and `forbid_marker`.
- Kept, P10: `actuation_module/test/run-fvp-tap-tunnel.sh` starts the model
  from the build dir's recorded `run_armfvp` command (`build.sh --run`) and
  greps its console for "CAN output tests passed". It runs inside
  `scripts/run-in-netns.sh`, whose local container (`scripts/netns/Dockerfile`:
  iproute2, python3, can-utils) has no nros, west or ninja, and `nros run`'s
  FVP runner boots the model through `west build -t run_armfvp`. Moving it
  to `nros run` needs that tooling in the namespace, or a runner that
  replays the recorded command. Also kept: `require_stack_headroom`, which
  reads the thread analyzer's numbers out of a console `nros run` already
  graded and teed (a threshold, not a line), and release.yml's smoke of the
  released POSIX binary on bare Ubuntu images, which has no nros by design.

### Dropped on nano-ros-next (pin 0e4afce2fa)

No island change. CI run 45946528825 (b243249) green on all three lanes:
FreeRTOS POSIX 21 min, FreeRTOS AN536 26 min, Zephyr FVP 45 min.

- nros12 B44: the FVP job prints the unseeded message-bound warning
  (`NanoRosPromise.cmake:408`, "composed after this configure's readers
  ran") once, as at 52fcb58126: the tap step's CAN output test into
  `build/zephyr-fvp-tap-can`, which no `nros configure` seeds (by design).
- nros12 B43: a fresh zephyr-s32z build (both build directories removed
  first, nano-ros's make 4.4.1 and ninja 1.13.2 first on PATH) exits 0 on
  its first try, RAM 72.97 % of 7 MiB. ninja joins the FIFO jobserver
  (`ninja: Jobserver mode detected: -j20 --jobserver-auth=fifo:...`) and
  the stack-floor walk runs 8 walk orders on 8 job tokens. The walk
  refuses as before (issue 2982), at least 193996 B from `main` over the
  32768 B stack. That build ran on Zephyr SDK 0.16.8:
  `ZEPHYR_SDK_INSTALL_DIR` named the 0.16.9 install's parent directory,
  not its nested `zephyr-sdk-0.16.9` root, so CMake fell back to 0.16.8.

### Dropped on nano-ros-next (pin 52fcb58126)

No island change. CI run 45868911896 (a7e77d4) green on all three lanes:
FreeRTOS POSIX 21 min, FreeRTOS AN536 26 min, Zephyr FVP 44 min.

- nros12 B44 (issue 2983, PR 4917): the FVP job's "composed after this
  configure's readers ran ... no `nros configure` seeded them" warning
  (`NanoRosPromise.cmake:408`, `_nros_promise_check_unseeded`) went from
  4 at 1afe48ca78 (run 45836615727) to 1. The three `nros run` test images
  (`unit_test_bringup`, `dds_loopback_test_bringup` on
  `fvp-aemv8r-smp` and `fvp-aemv8r-smp-stats`) no longer print it. The one
  left is the tap step's CAN output test, `build.sh --platform zephyr-fvp
  --network tap --can-output-test` into `build/zephyr-fvp-tap-can`: the
  hand-written west application `actuation_module/test/zephyr_app`, which
  no bringup names and no `nros configure` seeds.
- nros12 B43: a fresh zephyr-s32z build (`build.sh --platform zephyr-s32z`
  on a new build directory) links, RAM 72.96 % of 7 MiB. With nano-ros's
  make 4.4.1 and ninja 1.13.2 first on PATH, ninja joins the FIFO
  jobserver (`ninja: Jobserver mode detected`) and the stack-floor walk
  runs 8 walk orders on 8 job tokens; with the host's make 4.3 the
  jobserver is a pipe and the walk runs serial on 1 token, and with the
  host's ninja 1.10 ninja does not read the jobserver. The walk refuses as
  before (issue 2982), at least 194248 B from `main` over the 32768 B
  stack.
- Checked locally: the Zephyr FVP lane (`run-zephyr-fvp-ci.sh`) exits 0
  with no unseeded warning; the tap CAN output test build alone exits 0
  and prints the one warning, as in CI.

### Dropped on nano-ros-next (pin 1afe48ca78)

CI run 45836615727 (55541d7) green on all three lanes: FreeRTOS POSIX 20
min, FreeRTOS AN536 35 min, Zephyr FVP 45 min (the `fvp-tap` controller
configure and the tap tunnel included). The census staleness that stopped
the FVP lane at ebbb3a570d is fixed in this pin (issue 2980, PR 4902).

- asi_common's hand-derived log floor (issue 2952, PR 4907). Off Zephyr it
  read an exported `NROS_LOG_MAX_LEVEL` (a name through its own trace..off
  ladder, or a number) and took INFO otherwise, because the CMake road
  handed the image's `log.max_level` to cargo only. nano-ros now exports
  the resolved level to C/C++ on every CMake platform, so asi_common's
  interface states `RCLC_LOG_MIN_SEVERITY=CONFIG_NROS_LOG_MAX_LEVEL` on
  Zephyr and `RCLC_LOG_MIN_SEVERITY=NROS_LOG_MAX_LEVEL` elsewhere: the
  level lives only in system.toml (`knobs.log.max_level = "info"`), the
  ladder and the INFO default are gone, and `logger.hpp` refuses a TU that
  sees neither symbol (`#error`, as for `RCLC_LOG_MIN_SEVERITY`).
- The floor in the generated builds, controller images: FreeRTOS POSIX
  and AN536 configures print `nano-ros: log.max_level = 2
  (NROS_LOG_MAX_LEVEL)` and every asi_common TU in `compile_commands.json`
  carries `-DNROS_LOG_MAX_LEVEL=2` with
  `-DRCLC_LOG_MIN_SEVERITY=NROS_LOG_MAX_LEVEL` (POSIX 39 TUs, AN536 43);
  the FVP and zephyr-s32z `.config` have `CONFIG_NROS_LOG_MAX_LEVEL=2` and
  32 TUs carry `-DRCLC_LOG_MIN_SEVERITY=CONFIG_NROS_LOG_MAX_LEVEL`.
- Changed: an image that states no level gets nano-ros's builtin, 0
  (trace), as its C/C++ floor too. The FreeRTOS unit and loopback test
  images now compile `log_debug` in (not shown: the run-time threshold
  stays INFO), as the Zephyr test images already did.
- Checked locally: FreeRTOS POSIX, AN536 and Zephyr FVP lanes exit 0 (the
  FVP lane's `fvp-tap` build smoke included: PR 4902 fixes the
  ebbb3a570d census stop below); zephyr-s32z on a fresh directory links,
  RAM 72.96 % of 7 MiB, the stack-floor walk as at ebbb3a570d (8 walk
  orders, REFUSED on the same five frameless functions, at least 194260 B
  from `main` over the 32768 B stack).

### Dropped on nano-ros-next (pin ebbb3a570d)

No island change. CI run 45825154165 (e53a738): FreeRTOS POSIX and FreeRTOS
AN536 green (22, 28 min); Zephyr FVP red (32 min). Its `fvp-tap` controller
configure stops at NanoRosPromise.cmake ("entity inventory was composed
after this configure's readers ran", unseeded): `nros build` judged the
configure stale on the owned-entry census of another bringup
(`dds_loopback_test_bringup/fvp-aemv8r-smp.census.json`, "source_tree ``
changed"), right after the CAN output test passed. Pin 1a638e9958 was green
on the same lane; the owned-entry census staleness (PR 4825, issues 2899,
2900) is new in this pin. The census fix is nano-ros's (not in this pin).

- The fresh S32Z build's stack-floor stop (nano-ros issue 2979, PR 4901).
  The nros12 acceptance check: `./build.sh --platform zephyr-s32z -d
  build/zephyr-s32z` on a directory that did not exist, first try, under
  nano-ros's jobserver (`ninja: Jobserver mode detected: -j20`), printed
  ``nros-stack-floor: 8 walk order(s) from `main` on 8 job token(s)`` and
  exited 0, no `RecursionError`. RAM 72.96 % of 7 MiB. The walk's verdict
  is unchanged: REFUSED (no frame for `__aeabi_uidiv`, `__aeabi_uidivmod`,
  `arch_cpu_idle`, `z_arm_cortex_r_svc`, `z_arm_int_exit`), so the image is
  UNMEASURED and not enforced. The check now also states the depth it
  reached before refusing: at least 194260 B from `main`, over the 32768 B
  main stack (deepest frames: rclcpp's `register_subscription_capturing`
  lambda for `Trajectory` 22096 B, `MpcLateralController::run` 17432 B,
  nros_node's `action_client_raw_try_process` 16488 B). Open; nano-ros's to
  confirm against a measured row.

### Dropped on nano-ros-next (pin 1a638e9958)

Each fix is in the pin. CI run 45779296670 (7657dd4) green on all three
lanes: FreeRTOS POSIX 29 min, FreeRTOS AN536 34 min, Zephyr FVP 42 min.

- The S32Z's network bring-up (P6, P8; nano-ros issue 2879, PR 4829).
  `[image.s32z]` names `zephyr/net-s32z.toml` first in `os_config`: `[eth0]`
  (the board's one NETC port, `enetc_psi0`) on `network = "s32z"`, `address
  = "dhcp"`, `[network.s32z] subnet = "192.168.0.0/24"` (the host LAN the S32Z
  Cyclone configuration names), `dhcp = true`, untagged. nros build renders
  `NET_CONFIG_SETTINGS`, `NET_CONFIG_AUTO_INIT`, `NET_CONFIG_NEED_IPV4` and
  `NET_DHCPV4=y`, so Zephyr's net_config holds the application until the
  lease. `prj-s32z.conf` drops `CONFIG_NET_CONFIG_SETTINGS` and
  `CONFIG_NET_DHCPV4` (nano-ros refuses a rendered symbol in a fragment);
  `CONFIG_NET_DHCPV4_INITIAL_DELAY_MAX=10` is not rendered and stays.
- Gone with it: `network_config.cpp` / `.hpp` (the interface-2 and VLAN path,
  `NET_IFACE2_*`, which no in-tree configuration set),
  `board_network_hook.cpp` (the 10 s DHCP sleep before `nros::init`; the
  weak nano-ros default takes over), asi_common's `NET_IFACE2_*` Kconfig, the
  `ASI_COMMON_ENTRY_HOOK` switch the Zephyr test programs set off, and the
  unused `platform/platform_network.h` with its Zephyr and FreeRTOS headers.
  Those were the last readers of `PLATFORM_ZEPHYR` / `PLATFORM_FREERTOS`,
  so asi_common defines neither any more (`git grep PLATFORM_ asi_common`
  is empty). Not kept: a second interface. nano-ros refuses one on Zephyr
  (issue 2879's open decision); the island had none configured.
- A tagged switch port is one line, `vlan = <1-4094>` under `[eth0]`.
  Checked with `vlan = 20` (not committed): the rendered
  `build/nros/net/s32z.conf` and `zephyr/.config` have `NET_VLAN=y`,
  `NROS_NET_VLAN_TAG=20`, `NET_IF_MAX_IPV4_COUNT=2` and no
  `NET_CONFIG_AUTO_INIT`, and the image links (RAM 73.01 %).
- `knobs.log.max_level = "info"` in `[image_defaults]` (was `2`, P4): the
  Zephyr images take the name (issue 2951, PR 4826). The CMake-road export
  of the floor (nano-ros PR 4831) is not in the pin, so asi_common's
  `NROS_LOG_MAX_LEVEL` fallback stays.
- Checked locally: the FVP lane and FreeRTOS POSIX and AN536 lanes, and
  zephyr-s32z on a fresh directory: links, text / data / bss 1990744 /
  49612 / 3315553, RAM 72.94 %. Two things on the way: the first S32Z
  configure stopped at NanoRosPromise.cmake ("entity inventory was composed
  after this configure's readers ran"), because the census of another
  bringup (`can_output_test_bringup`, whose test CMakeLists changed) was
  stale when the S32Z ran first; after the FVP lane rebuilt it the
  configure seeded. And every fresh S32Z build stops in the post-link
  stack-floor check with a `RecursionError` (a call path deeper than
  Python's 1000 frames in `worst_path`); a second `cmake --build` of the
  same directory passes. Both are nano-ros's to fix (the second is fixed
  in pin ebbb3a570d).

### Dropped on nano-ros-next (pin 55d9a6d761)

Each fix is in the pin (`git merge-base --is-ancestor`). CI run 45337319462
(5abcec2) green on all three lanes: FreeRTOS POSIX 20 min, FreeRTOS AN536
25 min, Zephyr FVP 64 min ("Actuation Safety Island is Live" and the
controller's other lines as `<inf> nros:` records, no debug line; the
workspace configure printed `[tracing-custom-backend-patch] patched .../zephyr/subsys/tracing`, and the trace-ring images configured with
`prj-trace-ring.conf`). The pin commit alone (50c5a85) was green too, run
45330201341.

- `patches/zephyr/0003-tracing-allow-an-out-of-tree-backend.patch`, the last
  file of `patches/zephyr/`, and `scripts/apply-zephyr-patches.sh` with its
  four callers (`bootstrap-asi.sh`, `build.sh`'s `zephyr_env`,
  `run-zephyr-fvp-ci.sh`, `run-zephyr-fvp-tap-ci.sh`) (P11). nano-ros's
  patch set adds the same two symbols (issue 2878, PR 4735) through
  `nros setup board` locally and `scripts/zephyr/patches/3.7.sh` in both
  FVP lanes. Removed in the pin commit: once nano-ros has made the edit,
  0003 neither applies nor reverse-applies, and the applier stops the
  build. A tree that still carries 0003 (a restored CI cache, an old
  checkout) gets nano-ros's copy beside it; Kconfig merges the repeated
  symbols and `tracing_core.c`'s first `#elif` wins, so it still selects
  the backend (checked with kconfiglib on the 3.7 Kconfig).
- Kept: `prj-trace-ring.conf` (it states `CONFIG_TRACING_BACKEND_CUSTOM=y`
  and the name; the symbols are now nano-ros's) and the ring backend.
- `logger.hpp`'s `CONFIG_LOG_LEVEL` gate, its fallback define and
  asi_common's Kconfig `LOG_LEVEL` (P4). The floor is nano-ros's
  `RCLC_LOG_MIN_SEVERITY` (issue 2881, PR 4733): `log_info`, `log_warn`,
  `log_error`, `log_debug` and `log_success` (INFO) are macros, so a call
  below the floor evaluates nothing; `PROFILE_LOG` is `log_debug` and
  `PROFILE_POINT` / `PROFILE_MS` exist only when the floor admits DEBUG.
  `log_debug` emits at DEBUG (it was INFO, to pass the run-time threshold);
  a floor of exactly DEBUG lowers the default logger's threshold to DEBUG
  once, so `knobs.log.max_level = 1` alone shows debug lines.
  asi_common sets the floor on its interface: `CONFIG_NROS_LOG_MAX_LEVEL`
  on Zephyr; elsewhere `NROS_LOG_MAX_LEVEL` from the configure's
  environment, else INFO. The controller's `[image_defaults]` state
  `knobs.log.max_level = 2` (info; a level name is refused on Zephyr, "an int"), so the output is as before: info, warn
  and error lines, no debug. Callers name the macros unqualified (six
  files dropped `common::logger::`).
- Kept: a thin `emit_` behind the macros, not `RCLC_LOG_*` itself. It
  strips one trailing newline (at least 34 format strings end in `\n`) and
  emits without the call site, as before, so the console lines are
  unchanged.
- Gap: on the CMake road (FreeRTOS POSIX, AN536, S32Z2, the census's
  linux images) nano-ros hands the image's `log.max_level` to its cargo
  builds as a cargo config and not to the CMake configure, so asi_common
  cannot read it there and takes INFO. A debug FreeRTOS build exports
  `NROS_LOG_MAX_LEVEL=debug` to the configure. Closed at pin 1afe48ca78
  (issue 2952, PR 4907).

## Steps

### P1. Cleanup, no behaviour change - S

- What: delete dead files and config. Decide the x5h lane: delete it and
  its ifdefs, or move it to a branch. Use the public parameter API in the
  unit test. Use the codegen's `Msg::CONSTANT` spelling.
- Files: `actuation_module/cmake/actuation_core.cmake`;
  `src/autoware/autoware_msgs/msg/*.idl`; `src/autoware/autoware_osqp_interface/`
  and `qp_solver_osqp.cpp`; `src/asi_common/include/platform/freertos/s32z2/`
  except `pthread.h`; asi_common Kconfig `DDS_DOMAIN_ID`,
  `DDS_NETWORK_INTERFACE`, `DDS_LOG_LEVEL`, `THREAD_STACK_SIZE`,
  `MAX_PTHREAD_MUTEX_COUNT` and their assignments in `prj-fvp.conf`,
  `prj-s32z.conf`, `freertos_config_generated.h.in`; `choice
  CONTROL_CMD_OUTPUT_MODE` (the launch arg `control_output` owns it);
  `freertos_x5h/`, `.github/workflows/x5h-freertos-ci.yml`,
  `PLATFORM_FREERTOS_X5H` code in `controller_node.cpp`; the second Eigen
  patch copy; `test/unit_test.cpp:102` (`rclcpp::detail::node_param_set`
  -> `set_parameter`); `asi_common/include/autoware/autoware_msgs/messages.hpp`
  (`OperationModeState::UNKNOWN`).
- Depends on: nothing.
- Done when: all lanes green, `rg PLATFORM_FREERTOS_X5H` and
  `rg PLATFORM_FREERTOS_S32Z2` return nothing.
- Status: done (2026-11-16).
  - x5h: deleted (it was unbuilt, absent from build.sh, its CI stale). Gone
    with it: `.github/workflows/x5h-freertos-ci.yml`, the `rcar_bsp` and
    `lwip` submodules, `asi_common/include/platform/freertos/x5h/`, the
    controller's `PLATFORM_FREERTOS_X5H` si_channel fault input, the two
    x5h host tests (`test_rpmsg_netif_core.c`, `test_si_channel.c`), the
    second Eigen patch copy, `cmake/actuation_core.cmake`. Git history keeps
    the lane.
  - Deleted, never compiled: `autoware_msgs/msg/*.idl`,
    `autoware_osqp_interface/`, `qp_solver_osqp.cpp`; the s32z2 headers
    except `pthread.h` (the NETC bring-up's `lwip_init.h` moved to
    `s32z2_board_glue/board/`, next to `lwip_bringup.c`).
  - Kconfig: `DDS_DOMAIN_ID`, `DDS_NETWORK_INTERFACE`, `DDS_LOG_LEVEL`,
    `THREAD_STACK_SIZE`, their conf assignments and FreeRTOS mirrors, gone.
    `choice CONTROL_CMD_OUTPUT_MODE` and `CONTROL_CMD_DDS_OUTPUT` gone; the
    launch arg `control_output` is the mode (it always overrode the choice:
    every image already ran the launch default `DDS_ONLY`), and Kconfig keeps
    `CONTROL_CMD_CAN_OUTPUT` as "build the CAN backend" (set by
    `prj-s32z.conf` and the CAN test confs). The `MAX_PTHREAD_MUTEX_COUNT`
    range override went too: Zephyr 3.7 states no range for it, so the
    override only added a cap (the confs assign 1024 and 64). The unused `output_dds_and_can.conf` test fragment went too.
  - `OperationModeStateMsg::AUTONOMOUS` replaces the legacy namespace-level
    constant; the unused `SIR_*` defines went; `unit_test.cpp` uses the
    public `set_parameter<T>()`.
  - Checks: `rg PLATFORM_FREERTOS_X5H` and `rg PLATFORM_FREERTOS_S32Z2`
    return nothing outside the roadmap. Host tests 5/5. CI run 43806537782
    (posix, an536, fvp incl. the test programs) green on 62f8a3a. Link-only
    lanes built locally; the s32z `.config` has
    `CONFIG_CONTROL_CMD_CAN_OUTPUT=y` and `..._TRANSPORT_NATIVE=y` as before.
  - Sizes (text / data / bss, bytes), before (f8904f5) -> after:
    s32z Zephyr 2104024 / 43984 / 4556707 -> 2104024 / 43984 / 4556643;
    s32z2 FreeRTOS 1710896 / 15880 / 2355588 -> 1710752 / 15880 / 2355580.

### P2. Fold the bringup - S

- What: one `[image_defaults]` for the knob rows, launch and the common
  `os_config` prefix; `[system] default_images`; `profile =
  "RelWithDebInfo"` on the FreeRTOS images; the S32Z revision in the board
  descriptor's `west_board`.
- Files: `src/controller_bringup/system.toml` (13 `[image.*]` blocks);
  `build.sh` (`-DCMAKE_BUILD_TYPE` :628, the gcc PATH `find` :616-620,
  `-DBOARD_REVISION=D` :475); `src/s32z270_zephyr_board/nros-board.toml`.
- Depends on: issue 3899 and 1117 (fixed in the pin).
- Done when: every knob value is stated once (the two
  `subscription_buffer_size` values stay per image on purpose), build.sh
  has none of the three lines, all lanes green.
- Status: done (2026-11-16), two items waiting on nano-ros.
  - `[image_defaults]` states `knobs.params.max_parameters = 164` and
    `knobs.executor = { max_cbs = 16, subscription_buffer_size = 16384 }`;
    an536 and s32z2 restate only `subscription_buffer_size = 65536`.
    `knobs.zephyr.heap_size = 8388608` stays on the eight FVP blocks:
    `[image_defaults]` reaches every image, and on s32z it would override the
    board package's 2 MiB. `os_config` stays per image for the same reason
    (the FreeRTOS images take none). A per-board-family default would fold
    both; nano-ros has none.
  - The nine `launch = "system.launch.xml"` rows went (`default_launch`
    names it). `[system] default_images = ["fvp", "freertos-posix", "an536"]`.
  - `profile = "RelWithDebInfo"` on the four FreeRTOS images replaces
    build.sh's `-DCMAKE_BUILD_TYPE` (3899 fixed): the configure now gets
    `-DCMAKE_BUILD_TYPE=RelWithDebInfo -DNROS_CARGO_PROFILE=nros-relwithdebinfo`
    from `nros build` itself (the configuration hash, and so the build
    directory, changes once).
  - The build.sh gcc PATH `find` went (1117 fixed): the configure prints
    `arm-none-eabi-gcc 13.2.1 via SDK store ... (pin 13.2.rel1, store
    package 13.2-nros5)`.
  - `prj-fvp.conf` dropped `CONFIG_MDIO`, the eth/mdio/phy init priorities
    (80/81/82) and `CONFIG_CHECK_INIT_PRIORITIES=n`: the nano-ros fvp board
    conf (`fvp_baser_aemv8r_fvp_aemv8r_aarch64_smp.conf`) states the same
    values. A configure-only build of `[image.fvp]` still resolves all five.
  - Waiting on nano-ros: `-DBOARD_REVISION=D` stays (the descriptor cannot
    carry `@D`: the Kconfig symbol nano-ros derives from `west_board` keeps
    the revision, and the board-file names flatten `@`; folded into the 4014
    fix). `NROS_EXTRA_BOARD_PATH` stays (see "To confirm", below).
  - Checks: `nros dev image leaf-system` renders (Kconfig fragment, knob
    defaults, image env) are byte-identical before and after for all 13
    images. CI run 43815518694 on 421f96e. Sizes (text / data / bss) are
    unchanged from P1: s32z 2104024 / 43984 / 4556643, s32z2 1710752 /
    15880 / 2355580.

### P3. Parameters to YAML - S-M

- What: the 149 parameter defaults move from C++ into the upstream Autoware
  param YAMLs (`lateral/mpc.param.yaml`, `longitudinal/pid.param.yaml`,
  `vehicle_info.param.yaml`), loaded by launch `<param from="..."/>` or
  `[image.<id>] params_files`. The compile-time profile becomes two YAML
  files or a launch arg. Optionally declare the input QoS in the contract
  so a bridge mismatch is a build-time refusal.
- Files: `src/asi_common/include/common/actuation_param_profile.h`;
  `pid_longitudinal_controller.cpp`, `mpc_lateral_controller.cpp`,
  `vehicle_info_utils.cpp`, `controller_node.cpp` (`declare_parameter`);
  `src/controller_bringup/launch/system.launch.xml`, `system.contract.yaml`.
- Depends on: launch `<param from>` / `params_files` (exist). 4018: until
  it is fixed, a parameter past `max_parameters` silently keeps the C++
  default, so keep the 164 count and add a boot check that reads back one
  YAML-only value.
- Done when: `actuation_param_profile.h` is gone, the YAML values reach
  the node on every lane (checked by `ros2 param get` on posix), all lanes
  green.
- Status: done (2026-11-16); one sub-item waits on nano-ros.
  - The values are `controller_bringup/config/`:
    `trajectory_follower_node.param.yaml` (16: control period, supervision
    timeouts and bounds, controller modes, the shared `ego_nearest_*`),
    `vehicle/vehicle_info.param.yaml` (9), `lateral/mpc.param.yaml` (54),
    `longitudinal/pid.param.yaml` (53) and
    `longitudinal/pid_profile_{after,before}.param.yaml` (5 each), loaded by
    `<param from="$(dirname)/../config/...">` in `system.launch.xml`; the
    launch arg `actuation_param_profile` (default `after`) picks the profile
    file. `actuation_param_profile.h` is gone; the inline `ctrl_period` and
    `mpc_prediction_horizon` moved into the files. The eight arg-bound
    parameters (`control_output`, the four supervision selections,
    `wheel_base`, `max_pitch_rad`, `min_pitch_rad`) stay inline. Every double
    is a float literal.
  - `.github/scripts/check-param-seeds.py` (posix CI phase 1d) refuses a
    declared parameter no file seeds (the four arrays included), a seeded
    one nobody declares, a param file value of another type than the
    declaration (so the coming nano-ros refusal of a mistyped launch value is
    safe to pin), and an image whose `max_parameters` is below the declared
    count (164 >= 149 on all 13).
  - The four steer-rate-limit arrays (`steer_rate_lim_dps_list_by_*`,
    `*_list_for_steer_rate_lim`) are in `lateral/mpc.param.yaml`: a launch
    list seeds as a typed array since nano-ros PR 4034.
  - No island boot check: a declaration past the store's capacity stops the
    boot in nano-ros (PR 4030) and the metadata probe's store holds 1024
    (PR 4044), so the `has_parameter("control_output")` check and the CI
    lanes' "Safety Island parameters incomplete" refusal went at the pin
    move to ea94566e87.
  - Waiting on nano-ros, interim in place (dropped at pin 650d92fbb0 on
    `nano-ros-next`, see "Dropped on nano-ros-next (pin 650d92fbb0)"):
    - the C++ `declare_parameter()` defaults stay (same values as the files).
      The probe seeds launch values since nano-ros issue 2640 (in the pin),
      but only when every launch instance agrees, and the CARLA model
      differs on three values; see "Dropped on nano-ros-next (pin
      7066a4c436, T4)". Still so at pin 3106e89f96: issue 2901's per-key
      seeding was reverted for nros12 (see "Dropped on nano-ros-next (pin
      3106e89f96)").
  - Checks: on the posix image, all 149 parameters read back by name
    (`~/get_parameters`) have the same type and value as on the pre-P3 image.
    At ea94566e87 `ros2 param list /controller` on the posix image lists all
    149, and `ros2 param get` reads the four steer-rate-limit lists back as
    double arrays with the file's values. The resolved models give the
    `before` profile exactly the old `ACTUATION_PARAM_PROFILE_BEFORE` values
    (stopped_acc -0.4, emergency_acc -0.75, emergency_jerk -1.0, min_acc
    -0.75, min_jerk -1.0), and the CARLA image its three args, with every
    other value unchanged. Kept as found then (since set to upstream's, see
    "Findings to decide"):
    `ego_nearest_dist_threshold` and `ego_nearest_yaw_threshold` are 0.0 (no
    TU ever gave them a default; upstream's common.param.yaml has 3.0 and
    1.046). Both S32Z270 entries seed the 145 values
    (`nros_cpp_declare_node_param`). Sizes (text / data / bss), P2 -> P3:
    s32z 2104024 / 43984 / 4556643 -> 2109592 / 43984 / 4556643 (+5568
    text, the seed table); s32z2 1710752 / 15880 / 2355580 -> 1716432 /
    15880 / 2355580 (+5680).

### P4. Logging - M

- What: `RCLCPP_*(get_logger(), ...)` in the controller; a thin `log_*` ->
  `RCLCPP_*` / `RCLC_LOG_*` mapping header for the vendored Autoware TUs
  (or restore their upstream calls); level from `knobs.log.max_level`.
  Throttle via `RCLC_LOG_*_THROTTLE` until 4010 lands.
- Files: `src/asi_common/include/common/logger/logger.hpp` (printk bypass
  :54-67, throttle map :117-188, `CONFIG_LOG_LEVEL` gating :71-114).
- Depends on: 2165 (via 4005) for removing the printk bypass; 4010 for
  upstream `RCLCPP_*_THROTTLE` call sites.
- Done when: no `std::map` / pthread mutex in the logger, CI greps still
  see "Actuation Safety Island is Live" through nros_log (printk only while
  2165 is open), all lanes green.
- Status: done (2026-11-16) at nano-ros ea94566e87 (4010 fixed by PR 4042);
  two sub-items wait on nano-ros.
  - Every throttled line is upstream's `RCLCPP_{INFO,WARN}_THROTTLE(logger,
    clock, 3000, ...)`, measured on the clock argument: the node's
    `get_logger()` / `*get_clock()` in `controller_node.cpp` (17 sites);
    `logger_` / `clock_` members taken from the node in
    `PidLongitudinalController` (3) and `MpcLateralController` (4), and
    `m_logger` / `m_clock` in `MPC` (1), as upstream Autoware holds them;
    `rclcpp::get_logger("mpc_utils")` and a steady `rclcpp::Clock` in the
    free function `calcNearestPoseInterp` (2). The window stays 3 s. The
    SNTP re-sync failure (`clock_resync.cpp`) is a plain `log_warn`: its loop
    already paces at `CONFIG_ASI_SNTP_RESYNC_INTERVAL_S` (>= 1 s).
  - `logger.hpp` lost `log_{info,warn}_throttle`, the `std::map` and the two
    pthread mutexes; `CONFIG_LOG_THROTTLE_RATE` went from the Kconfig, the
    FreeRTOS config header and asi_common's CMake. No site needed `_ONCE` or
    `_SKIPFIRST`: the island had no hand-rolled once or skip-first logging.
  - 2165 closed (2026-11-19) and the Zephyr printk bypass is gone (80ff827):
    every `log_*` line goes through nros_log on every target. Measured on the
    SMP FVP at 93368ca929 with the bypass compiled out: the island's lines,
    "Actuation Safety Island is Live" included, arrive as `<inf> nros:`
    records, 259 records through 121 s, no "log record(s) lost", and
    `nros_log::DISPATCH_GUARD`, `early::PENDING` and `early::LOST` read 0 at
    10, 31, 61 and 121 s (read over Iris, with a rodata cross-check against
    the ELF). nano-ros 139 closed 2165 on these runs and is hardening the
    Zephyr sink separately (no caller-stack buffer).
    Doable now, not done: the controller's own unthrottled `log_*` lines can
    become `RCLCPP_*(get_logger(), ...)` (they stayed `log_*` only for the
    bypass). It touches `controller_node.cpp`, so it waits for the P9 work
    there.
  - Waiting on nano-ros:
    - done at pin 55d9a6d761: the level is nano-ros's compile-time floor
      `RCLC_LOG_MIN_SEVERITY` (issue 2881), set from the image's
      `knobs.log.max_level` on Zephyr; `CONFIG_LOG_LEVEL` is gone. See
      "Dropped on nano-ros-next (pin 55d9a6d761)".
    - done at pin 1afe48ca78: on every CMake platform too (issue 2952,
      PR 4907); asi_common derives no level. See "Dropped on nano-ros-next
      (pin 1afe48ca78)".

### P5. Clock - M

- What: stamps from `now()` / `rclcpp::Clock`; input ages and timeouts on
  a steady clock (an SNTP step must not fire or mask the staleness gate);
  `CONFIG_NROS_SNTP_EPOCH` + `CONFIG_NROS_SNTP_SERVER` on Zephyr.
- Files: `src/asi_common/include/common/clock/clock.hpp`;
  `include/platform/zephyr/zephyr_clock.h`; `src/zephyr/board_network_hook.cpp`
  (SNTP retries, `std::exit(1)`); `src/common/clock/clock_resync.cpp`;
  `src/platform/freertos/wall_clock.cpp`; `controller_node.cpp` (`Clock::now()`
  users, `ASI_FREERTOS_WALL_CLOCK`).
- Depends on: 0758 (re-acquisition) and 0772 (FreeRTOS epoch), evidence in
  4005. `clock_resync.cpp` and `wall_clock.cpp` stay until those close.
- Done when: `zephyr_clock.h` and the hook's SNTP are gone, the CARLA run
  shows no stale-stamp rejection at `vehicle_cmd_gate`, all lanes green.
- Status on nano-ros-next (pin 4406b7f4e5): the Zephyr half is done; the
  CARLA run and the FreeRTOS half remain.
  - The Zephyr images state their wall clock in `[knobs.clock]` (nano-ros
    phase-582 W1, RFC-0141), and the island runs no SNTP of its own there.
    `zephyr_clock.h` is gone, and so are the hook's SNTP retries and
    `std::exit(1)`, asi_common's `ENABLE_SNTP`, `SNTP_SERVER_ADDRESS` and
    `ASI_SNTP_RESYNC_*` symbols, `CONFIG_SNTP` in `prj-actuation.conf` (the
    knob selects it) and the SNTP calls of the Zephyr test programs (they
    have no knob rows and stamp boot-relative).
  - Per image: the four tap images `source = "sntp"`, `epoch_failure =
    "halt"`, `sntp.server = "192.168.10.1:12123"` (scripts/sntp-server.py),
    10 attempts of `sntp.timeout_ms = 60000`: the hook's behaviour, retry
    count and guest timeout (the FVP races an idle guest's clock, and a
    shorter guest timeout expired before the reply). `s32z`: `sntp` with
    `halt`, `sntp.server = "time.nist.gov"` (the old Kconfig default), 10
    attempts; new there, since the S32Z ran no SNTP before and stamped
    boot-relative, which `vehicle_cmd_gate` rejects; a deployment states its
    own server. The four user-mode FVP images (CI): `sntp,platform`,
    `unstamped` (the default), `sntp.server = "216.239.35.0"`: the lane's
    network is the runner's, so `halt` would make CI depend on the
    internet. The address, not a name: the model's DHCP gives the guest no
    DNS server, and run 45012644474 showed three attempts to
    `time.google.com` failing at once (rc -22), then "nros: wall clock from
    platform". With the address, run 45014898003 logs "nros: wall clock
    from sntp" and "clock resolution took 39 ms", after "Actuation Safety
    Island is Live" (the node is constructed before the resolution).
  - On Zephyr `platform` always answers, with no clock (stamps read 0), so
    a list that ends in it never reaches `halt`: a `halt` image names `sntp`
    alone (a nano-ros issue is drafted for it).
  - Stamps: `Clock::now()` reads `rclcpp::Clock(RCL_SYSTEM_TIME)` on
    Zephyr once `wall_clock_state().synced`, and the time since boot until
    then, so the vendored follower's intervals keep advancing on an
    `unstamped` image (nano-ros reads 0 there). `si_session` is taken at the
    first ApprovedRequest, after the resolution, not in the constructor.
  - Ages: the new `Clock::steady_now()` (`rclcpp::Clock(RCL_STEADY_TIME)`,
    the port's monotonic clock on every target, also on bare-metal FreeRTOS
    where newlib may answer `steady_clock` from `gettimeofday`) carries
    every arrival note, the control cycle's staleness checks, the re-enable
    window and the stop ramp's odometry age. `isTimeOut` stays on the stamp
    clock: it compares the follower's stamps of this cycle.
  - `clock_resync.cpp` stays in the tree but is not built: it stepped
    `CLOCK_REALTIME`, which no longer feeds a stamp, and it was off
    (interval 0) on the tap images, the one profile that ran SNTP.
    Phase-582 W3 (`sntp_resync_interval_ms`, not on main) replaces it.
  - Remaining (as of pin 4406b7f4e5): the CARLA run (no stale-stamp
    rejection at `vehicle_cmd_gate`); W3; the FreeRTOS half.
- Status on nano-ros-next (pin 9e9deb715f): the FreeRTOS half is done; the
  CARLA run (no stale-stamp rejection at `vehicle_cmd_gate`) remains.
  - Pin 9e9deb715f (PR 4639, issue 2865): nano-ros resolves the FreeRTOS
    wall clock at a boot point after the network is up, so an536 and s32z2
    state `fallback_settle_ms = 6000` again (the old task's bounded boot
    wait, 60 x 100 ms). The AN536 lane expects "nros: wall clock from
    board", "Stamp clock: absolute" and "nano-ros wall clock synced, source
    3". CI run 45075448610 (5daee05): AN536
    "nros: wall clock from board" 18 ms after "Network ready", the first
    cycle "Stamp clock: absolute (1795386102 s); nano-ros wall clock
    synced, source 3", within 1 s of the runner's clock.
  - What follows is the interim state at pin 7a17fe7395.
  - Gone: `wall_clock.cpp` (its strong `_gettimeofday` and its
    `nros_board_network_wait` override), `freertos_clock.h`,
    `platform_clock.h`, `ASI_FREERTOS_WALL_CLOCK`, `clock_resync.*` and the
    `CONFIG_ENABLE_SNTP` mirror row. nano-ros owns `_gettimeofday` and
    libstdc++'s clocks on bare-metal FreeRTOS (PR 4604, W2).
  - The island's SNTP task is nano-ros's `board` hook now
    (`asi_common/src/platform/freertos/board_wall_clock.cpp`): cheap and
    non-blocking, false until the task has an epoch. The first ask starts
    the task (a 16 KiB lwIP thread, priority 2), which waits for the default
    netif, queries the image's gateway on port 12123 (`ASI_SNTP_SERVER_IP`
    overrides) every second, and ends once it has an epoch or nano-ros has
    stopped asking. It is an object library whose objects ride
    `asi_common`'s interface link, so the hook is an object of the image
    (RFC-0141 D2's link rule) without a component TU or a hook override.
    `controller_bringup:s32z2` links it (local build, `nros_board_wall_clock_ns`
    and `nros_clock_board_try__set_by__knobs_clock_source` in the image).
  - an536 and s32z2: `source = "board"`, `epoch_failure = "unstamped"` (the
    old task booted on with boot-relative stamps when no epoch came; the
    S32Z Zephyr image keeps `halt`), and, until pin 9e9deb715f,
    `fallback_settle_ms = 0`.
  - Why 0 then: nano-ros resolves the FreeRTOS wall clock on the first read from
    a task, and that read is Cyclone's static constructor (`ddsrt_ctor` ->
    `ddsrt_random_init` -> `dds_time`), which the board's app task runs
    before it brings the network up. The window stalls that very task, so
    no SNTP exchange can happen inside it; it runs out, `unstamped` applies,
    and `board` is never asked again. CI run 45062069569 (6db71d5, window
    6000) measured it on the AN536: "Network ready" 6 s late, the responder
    answering right after it, the first control cycle "Stamp clock:
    boot-relative (10 s); nano-ros wall clock unsynced, source 3", and no
    verdict line (the board's log writer is registered after the
    constructors). 0 asked once and cost no boot time. nano-ros issue 2865
    (PR 4639) moved the resolution after the network.
  - The AN536 lane serves `scripts/sntp-server.py` on 127.0.0.1:12123
    (QEMU's user network forwards the gateway 10.0.2.2 there); at pin
    7a17fe7395 it expected the "Stamp clock:" line, not yet `absolute`.
  - `Clock::now()` no longer tests the platform: the freertos-posix board's
    `platform` answers the host's clock (PR 4622), so every target reads
    `rclcpp::Clock(RCL_SYSTEM_TIME)` once `wall_clock_state().synced`, and
    the monotonic clock before. `PLATFORM_*` is read by the S32Z network
    set-up alone (P6).
  - The island banner moved from the network hooks to the controller's
    constructor, on every image (no CI step greps it).
  - W3 (`clock.sntp_resync_interval_ms`) stays 0 on every image. Its thread
    is paced by `k_msleep` (guest time, raced ~10x to ~100x by the FVP when
    the guest idles, so a 10 s interval re-queries several times a real
    second, as the island's own re-sync thread did) and runs on a fixed
    2048-byte stack, while the same `sntp_simple` call measured 7024 bytes
    on the FVP. nano-ros PR 4632 (the stack as a knob, issue 2846) is a
    draft at the bump; the pacing has no issue yet (drafted). With 0, the
    FVP log shows the one boot exchange and no "SNTP re-sync every" line:
    in run 45075448610 the FVP controller logs "nros: wall clock from sntp"
    and "clock resolution took 39 ms", with no "SNTP attempt" retry and no
    "SNTP re-sync every" line (the `zephyr-fvp-logs` artifact holds only
    `stats.log` and `can.log`; the controller's console is in the job
    log).
- Status on nano-ros-next (pin 0e4afce2fa, 2026-11-27): done. The CARLA
  run shows no stale-stamp rejection at `vehicle_cmd_gate`; the lanes are
  green in CI run 45946528825.
  - Target: `freertos-posix-carla` through `integration/carla/run-carla.sh`
    (the L4 runner, Autoware 2.0.0, swb `drive_to_goal`, CARLA 0.9.16).
    This is the lightest image with a real wall clock: `platform` answers
    the host's clock. The Zephyr images do not fit this run. The user-mode
    FVP images run `unstamped`. `fvp-tap` needs a host `tap0`, and the
    island would also have to be on the runner's network.
  - Clock line (the first control cycle): "Stamp clock: absolute
    (1795786381 s); nano-ros wall clock synced, source 0, steps 0".
  - Stamps: the island's `/control/trajectory_follower/control_cmd` on the
    ego's domain (rosbag2, receive time minus stamp): 14969 samples, all
    of them 0.1 ms to 182 ms old (median 2.3 ms, p99 26 ms). None is
    negative and none is over 0.5 s.
  - `vehicle_cmd_gate` (the run's own log): no stamp or age message at all.
    Autoware 2.0.0's gate has no stamp check. What it does log is
    `VehicleCmdFilter` limit lines, the startup heartbeat warning, and
    "Emergency!" twice before the drive and once during it (wall time
    1795786813.7). The command did not change then: 4.17 m/s before and
    after. The
    gate output was non-zero while driving (max |v| 4.17 m/s, max |steer|
    0.064 rad). swb passed: the ego reached the goal in 23 s of
    AUTONOMOUS driving. The island's control_cmd ran at 32.7 Hz (p50 33,
    lowest second 32).
  - `island-check.sh` failed one check, and the failure has nothing to do
    with the clock. The odometry latch at the scenario's end ("SI_STOP
    latched: odometry (fault_id 2)") falls in the drive window's last
    second. The monitor works in 1 s bins: the last fresh odometry sample
    and the latch 0.4 s after it landed in the same bin. From the next
    second on, the speed stays frozen (the world is paused).
  - The SNTP step (nano-ros 0758's acceptance) is not covered by this run.
    It needs a synced Zephyr image, which means `fvp-tap`: see the W3
    status below.
  - Stack: on `freertos-posix` the FreeRTOS stack size is not the thread's
    stack. The port creates each task's pthread with default attributes
    (8 MiB), and `app_stack_bytes` (65536) sizes only the FreeRTOS buffer.
    Over the run, the controller task's pthread stack (the first 8 MiB
    task stack, picked by creation order) reached a peak resident size of
    220 KiB (page-granular `/proc/<pid>/smaps` Rss, sampled every 2 s,
    the TLS block included). These are x86-64 host frames. The build's
    stack-floor walk (OPEN, not enforced) gives an upper bound of 418616 B
    from `app_task_entry`, through an indirect call bound by type
    (`Logger::dispatch` -> `MpcLateralController::run`). Neither number
    is the S32Z's 32768 B Zephyr `main` stack. That walk still refuses
    (UNMEASURED, at least 193996 B), and no S32Z high-water mark is
    measured yet: the headroom there stays open.
- Status on nano-ros-next (pin 0e4afce2fa, 2026-11-27): W3 is on for the
  tap images, and the SNTP step is checked at the island's output (nano-ros
  0758, part 2 of its revised acceptance).
  - The four tap images state `clock.sntp_resync_interval_ms = 2000` and
    `clock.sntp_resync_stack_bytes = 8192` (the default, stated; 7024 B were
    measured around `sntp_simple` on the FVP). The user-mode FVP images and
    `s32z` stay at 0.
  - The boot window (nros12 candidate B57, 2026-12-01): until the first
    re-sync answer the island runs on the boot exchange's epoch. On a slow
    CI runner (guest 1.5-2.4x slower than real) that epoch is already
    behind, and the first gap is paced on the guest's own time because no
    rate is known yet: measured 1.1-1.35 s stale until an answer 2.4-3.1 s
    of host time after boot (ASI runs 46395883685, 46418338492), while
    every later sample stayed under 0.3 s. The check reports the boot
    window's ages and does not grade them; the product side (boot-exchange
    delay compensation, a shorter first gap) is nano-ros issue 3013's.
  - Why 2000 ms: nano-ros paces the re-query on the server's clock (issue
    2884), so the interval is host time even though the FVP runs its guest
    clock about 2x real while the island runs. Between two answers the wall
    clock still advances on the guest's clock, so the stamps run ahead of
    the server and fall back at each answer: a sawtooth of about the
    interval times the guest's excess. Measured: 11.5 s at 10000 ms, 2.3 s
    at 2000 ms. A step of the server reaches the stamps within one
    interval.
  - The check: `actuation_module/test/run-fvp-tap-resync.sh`, run by the
    Zephyr FVP CI job after the tap tunnel
    (`.github/scripts/run-zephyr-fvp-tap-ci.sh`, tap0 in the job container's
    own network namespace). It builds `build/zephyr-fvp-tap` (the
    controller), starts `scripts/sntp-server.py --step-seconds 1000
    --step-after-seconds 60` (the server's time steps +1000 s 60 s after
    its first answer, the boot exchange) and `scripts/stamp-age-probe.py` (an
    rclpy reader of the island's `/control/trajectory_follower/control_cmd`
    on domain 2, which the island publishes every cycle, HOLD included).
    Stamp age is the server's clock at receipt (host clock, plus the step
    once it applied) minus the stamp. It fails when a sample carries the old
    offset outside the step window (from the step to the first post-step
    answer plus 2 s), when any sample outside the boot window (from the
    first stamp to the first re-sync answer plus 2 s) and the step window
    is older than 1 s once the guest's drift since the last answer is
    taken off, or when a
    stamp is ahead of the server, or goes back, by more than twice the
    interval plus 1 s. The console, server log, probe CSV and summary go to
    the `zephyr-fvp-logs` artifact.
  - The guest's drift (2026-12-23): the sawtooth also runs the other way. A
    GitHub runner under load ran the FVP guest at 0.63x real time (ASI runs
    50585166343 and 50594725663), so between two answers the stamps fell
    behind by 37% of the time since the answer: 0.7 s in a 2 s gap, 1.13 s
    in one 3.2 s gap, which failed the old flat 1 s limit with the clock
    working as designed (the residual after the drift was at most 105 ms).
    The check now measures the guest's rate from the stamps (the median,
    over the gaps between answers, of stamp time per host second), reports
    it, takes `time since the last answer x (1 - rate)` off each graded age
    when the rate is below 1, and fails when the rate is below 0.2 so that a
    stalled clock cannot pass as a slow one. Re-graded offline: the two
    failing runs pass (rates 0.618 and 0.634), the passing run 50646655789 is
    unchanged (rate 1.121), and 1.5 s stale stamps injected mid-run, or a
    clock that stops between answers, still fail.
  - Local run (docker `--network none`, NET_ADMIN, /dev/net/tun; image
    `asi-demo-bridge:2.0.0` for rclpy), interval 2000 ms: the console logs
    "nros: SNTP re-sync every 2000 ms", "nros: SNTP re-sync paced on the
    server's clock (0.697420 server s per image s)", then after the step
    "the server's rate between its last two answers is out of range (a
    step?); pacing this gap on the image's own time" and "paced on the
    server's clock (0.489583 ...)". The server answered 61 times, about
    every 2.0 s of host time (31 before the step, 30 after). The probe got
    8134 samples. Age before the step: -2321 ms to 380 ms (p50 -972 ms; the
    380 ms is the first sample after boot). The step: 106 samples carried
    the old offset, up to 1.49 s after it; the first stamp on the stepped
    clock arrived 1.52 s after the step, 0.01 s after the first post-step
    answer. Age after the window: -2286 ms to 20 ms (p50 -1063 ms). No stamp
    was older than 1 s outside the window; stamps went back 59 times, at
    most 2.30 s (each answer taking the guest's excess back).
  - The same run at 10000 ms: the first stepped stamp 5.66 s after the step,
    0.01 s after the first post-step answer; ages -11.5 s to 0.36 s on both
    sides of the step.
  - `wall_clock_state().steps` stays 0 through the step: it counts changes
    of the answering source, and a re-install by the latched `sntp` is not
    one (nano-ros `wall_clock_state.h`). The step shows in the server log,
    the pacing lines and the stamps.

### P6. Network - S-M

- What: Zephyr `NET_CONFIG_*` instead of ASI's interface symbols and the
  manual DHCP wait; per-image `rmw_config` (and `CYCLONEDDS_URI` on host
  images) instead of `SI_DDS_INTERFACE`; FVP board fixes moved upstream.
- Files: `src/asi_common/src/common/net/network_config.cpp`; asi_common
  Kconfig `NET_IFACE*`; `board_network_hook.cpp` DHCP sleep;
  `src/asi_common/src/freertos_posix/si_dds_interface.cpp`;
  `run-freertos-posix-ci.sh:99-125`, `release.yml`; `prj-fvp.conf` (MDIO,
  ETH/PHY init priorities), `prj-actuation.conf` (network floor).
- Depends on: Zephyr net_config and `rmw_config` (exist); 4011 to state the
  address in a board network file. The S32Z VLAN tag stays a board hook.
  Moving the FVP board fixes upstream is filed when done, with measured
  values.
- Done when: `network_config.cpp` and `si_dds_interface.cpp` are gone, the
  FVP boot has no fixed 10 s DHCP sleep, the tap demo addresses unchanged.
- Status on nano-ros-next (pin 9afb5c8a19): the FVP address landed.
  `controller_bringup/zephyr/net-fvp.toml` (`[eth0] network = "fvp"`,
  `address = "dhcp"`; `[network.fvp] subnet = "172.20.51.0/24"`, `dhcp =
  true`) is first in the four user-mode FVP images' `os_config`;
  `CONFIG_NET_DHCPV4=y` and `CONFIG_NET_CONFIG_SETTINGS=y` moved out of
  `prj-actuation.conf` (the fragment check refuses any rendered symbol) into
  `prj-s32z.conf` with the 10 s initial delay, and into `prj-fvp-tap.conf`
  (settings only); `prj-fvp.conf` states
  `CONFIG_NET_DHCPV4_INITIAL_DELAY_MAX=2`; `network_config.cpp` skips
  interface 1 and `board_network_hook.cpp` the DHCP sleep when
  `CONFIG_NET_CONFIG_NEED_IPV4` is set (IFACE2 / VLAN stay for the S32Z);
  the FVP test programs take `test/zephyr_app/net-fvp.conf`, the rendered
  rows by hand. Booted on the FVP (user-mode networking): Zephyr's
  net_config leases 172.20.51.1 (netmask 255.255.255.0, router
  172.20.51.254, lease 86400 s) at 1.172 s model time, the island prints no
  "Waiting for DHCP" and is Live at 1.245 s; the subnet in net-fvp.toml is
  the one the model hands out. zephyr-s32z links at 9be8383 (fresh
  directory; `NET_DHCPV4=y`, `INITIAL_DELAY_MAX=10`, `NET_CONFIG_SETTINGS=y`
  from `prj-s32z.conf`, no `NEED_IPV4`): text / data / bss 1952800 / 43964
  / 4585134. CI run 44262797472 (9be8383) green: Zephyr FVP 24 min,
  FreeRTOS POSIX 13, FreeRTOS AN536 12. Still open for P6: the `network_config.cpp`
  paths the S32Z and the tap images keep.
- `SI_DDS_INTERFACE` is gone (19c14c1, user decision 2026-11-20): the POSIX
  images take their DDS interface from Cyclone's own `CYCLONEDDS_URI`, which
  nano-ros's hosted Cyclone reads when it opens the session.
  `si_dds_interface.cpp` (a strong `nros_board_network_wait()`) and its
  OBJECT library are removed; the POSIX lane selects by address and by name
  through the URI and keeps the refusal check (`nosuch0` fails the session,
  never "is Live"); the release smoke runs with Cyclone's choice and with
  `lo` named; guides, demo READMEs and the changelog show the URI form.
  The POSIX test images briefly included `<rclc/detail/main.h>` (a35c5aa)
  for nano-ros's weak no-op hook, because the FreeRTOS runner called it
  through a plain extern and their hand-written entries emit no default
  (the island hook had hidden it). nano-ros PR 4430 makes every RTOS runner
  take the hook as a weak reference, and the include went with the pin
  bump to 1866c0594f (2b6fe0c).
- The tap images' address landed (pin dc97616723): nano-ros PR 4578
  (issue 2690, RFC-0136) adds `[image_alternatives]`, and
  `controller_bringup/system.toml` states `fvp-tap = ["fvp-tap",
  "fvp-tap-stats", "fvp-tap-trace", "fvp-tap-trace-ring"]`. The four images
  name `zephyr/net-fvp-tap.toml` first in `os_config` (`[eth0] network =
  "tap"`, `address = "192.168.10.2"`; `[network.tap] subnet =
  "192.168.10.0/24"`, `gateway = "192.168.10.1"`). `nros build --dry-run`
  of each renders `build/nros/net/<image>.conf` with
  `CONFIG_NET_CONFIG_SETTINGS=y`, `AUTO_INIT=y`, `NEED_IPV4=y`,
  `CONFIG_NET_DHCPV4=n`, `CONFIG_NET_CONFIG_MY_IPV4_ADDR="192.168.10.2"`,
  netmask 255.255.255.0 and gateway 192.168.10.1 (the four files differ
  only in their header comment). `prj-fvp-tap.conf` no longer sets
  `CONFIG_NET_CONFIG_SETTINGS`, `CONFIG_NET_DHCPV4` or
  `CONFIG_NET_IFACE1_*`; the tap test programs take
  `test/zephyr_app/net-fvp-tap.conf`, the same rows by hand (checked equal
  to the rendered file), and the UDP tunnel test no longer calls
  `configure_network()`.
- Removed from `network_config.cpp`: the interface-1 path (the tap images
  were its only user) and the `ASI_NET_IFACE1_OWNED_BY_NET_CONFIG` switch;
  from asi_common's Kconfig: `NET_IFACE1_ADDR`, `_GW`, `_NETMASK`, `_VLAN`.
  Kept, for the S32Z: the interface-2 path (`NET_IFACE2_*`, with the VLAN
  tag `setup_iface` applies) and the DHCPv4 wait of an image without
  `NET_CONFIG_AUTO_INIT`. No in-tree configuration sets either today
  (`prj-s32z.conf` states DHCPv4 through net_config and no `NET_IFACE2_*` or
  `NET_VLAN`), so both are a board hook for a hardware deployment that
  states a second interface; the S32Z board declares no interface for a
  board network file. Also kept: `board_network_hook.cpp`'s 10 s DHCP grace,
  which only the S32Z takes (no `NEED_IPV4` there).
- Done-when check: `si_dds_interface.cpp` is gone; the FVP boot has no fixed
  DHCP sleep (every FVP image renders `NEED_IPV4`); the tap demo addresses
  are unchanged (192.168.10.2, gateway and peers .1). `network_config.cpp`
  is not gone: its S32Z interface-2 / VLAN path and DHCP wait stay until the
  S32Z states its network in a board file or the hook moves to its board
  package. The FVP tap tunnel boots a tap image in CI since P7's
  `net-tests` change (tap0 in the job container's namespace). CI run
  44953249873 (e182201, P6 over the pin) is green on all three lanes:
  Zephyr FVP 38 min (the user-mode controller "Actuation Safety Island is
  Live"; Phase 5 builds the `fvp-tap` controller image with
  `net-fvp-tap.toml` and links `zephyr.elf`), FreeRTOS POSIX 26, FreeRTOS
  AN536 21.

### P7. CAN behind one interface - L

- What: one CAN output interface backed by a board-selected driver; the
  interface name from an image or board fact, not `getenv`. The encoder,
  output mode and frame layout stay the app's. The x5h fault input becomes
  a topic or goes with x5h. The pthread shims and `K_THREAD_STACK` shim go.
- Files: `include/platform/platform_can.h` and its five backends;
  `common/can/control_command_can_output.hpp`;
  `platform/freertos/freertos_threading.h`;
  `platform/freertos/s32z2/pthread.h`.
- Depends on: 4012. Fallback with no nano-ros change: publish ControlMsg
  and let a separate CAN gateway own the bus.
- Done when: no `#if` backend chain, vcan roundtrip CI and the FVP tap
  tunnel pass, all lanes green.
- Status on nano-ros-next (pin 118cfd3f09): done, commit b2c81f0 (the
  draft 342ba67 replayed over P6 and the bump; tree as 9a4794c):
  - `platform/platform_can.h` and its five backends (`zephyr_can.h`,
    `zephyr_can_udp_tunnel.h`, `freertos_can_socketcan.h`,
    `freertos_can_mock.h`, `freertos_can_stub.h`, `freertos_can.h`) go;
    `common/can/can_platform.hpp` wraps nano-ros's `<nros/platform_can.h>`
    with one `#if` (whether the image builds the output at all), no backend
    chain. The board picks the backend: Zephyr's (native CAN, the S32Z),
    SocketCAN on the host-stack boards (`[image.<id>.can] device = "vcan0"`
    on freertos-posix, freertos-posix-carla, linux, linux-carla, replacing
    `SAFETY_ISLAND_CAN_IFACE`), the fail-loud defaults on AN536 and the
    FreeRTOS S32Z2 (PR 4577; no `ASI_CONTROL_CMD_CAN_OUTPUT` option is
    needed, and `[image.an536]` states no CAN override), the census mock in
    a census or probe build.
  - The FVP tunnel is the image's strong `nros_platform_can_*` driver,
    `asi_common/src/zephyr/can_udp_tunnel_driver.cpp` (same datagram bytes).
  - `SAFETY_ISLAND_CAN_FORMAT` becomes the launch arg `can_format`
    (classic | fd), a controller parameter declared in every mode.
  - CI run 44970533489 (3784ddc, over pin 118cfd3f09): green on all three
    lanes (see "Pin on nano-ros-next"). The CAN code has no `PLATFORM_*`
    left: `can_platform.hpp`, the tunnel driver and `controller_node.cpp`
    test only `CONFIG_CONTROL_CMD_CAN_*` and nano-ros's own macros.
  - Earlier, CI run 44951633475 (9a4794c, P7 + P6 over pin dc97616723): red
    on all three lanes at the controller's census. The host image `controller_bringup:linux`
    (`NROS_LEAF_CENSUS_HOST=1`) fails to link `linux_entry`: "undefined
    reference to `nros_platform_can_open`" (and `_close`, `_send`,
    `_fd_active`) from `libcontroller_lib.a(controller_node.cpp.o)`.
    `nros_entry_can_image` links the `nros_can_census_mock` archive onto the
    entry, and CMake places it on the link line before the component
    archives the entry reaches through its `<pkg>_<exec>_component`
    INTERFACE wrapper, so ld's single pass has left the mock behind when
    `libcontroller_lib.a` asks for it. A six-line CMake project reproduces
    the order (`cc main.o -o entry libmock.a libcomp_lib.a`). nano-ros's own
    test (`tests/can-census-mock-tests.sh`) calls the driver from the entry's
    own source, so it does not see it. The `nros_can_socketcan` archive the
    freertos-posix image links goes the same way. A nano-ros issue is
    filed as nano-ros issue 2822 and fixed by PR 4588 (118cfd3f09); the
    island never worked around it.
  - The vcan roundtrip and the FVP tap tunnel (the rest of Done when) run
    with no sudo and no password (branch `net-tests`, 2026-11-23, pin
    8d4e70a382, no pin move). `scripts/run-in-netns.sh` runs a test in a
    network namespace of its own: `docker run --rm --cap-add NET_ADMIN
    --device /dev/net/tun --network none` over a small Ubuntu 22.04 helper
    image (`scripts/netns/Dockerfile`: iproute2, python3, can-utils,
    libatomic1), with vcan0 and tap0 made inside it by
    `scripts/netns/entry.sh` (tap0 owned by the caller, 192.168.10.1/24);
    the test then runs as the caller unless `--root`. No `--privileged`, no
    host network, no tap or vcan on the host (the host's own vcan0 is never
    seen). On CI each job container gets `--cap-add NET_ADMIN --device
    /dev/net/tun` in its options and the script runs in it directly
    (`ASI_NETNS_DIRECT=1`): the job container is the namespace.
    - vcan roundtrip: `.github/scripts/run-freertos-vcan-ci.sh` (a step in
      the FreeRTOS POSIX job) builds `controller_bringup:freertos-posix`
      with `can_vcan_sender` (the island's encoder over nano-ros's SocketCAN
      backend of `<nros/platform_can.h>`), then, in the namespace as root,
      `run-vcan-roundtrip.sh` (one classic batch and one CAN-FD frame
      decoded back; CAN-FD init fails closed at MTU 16) and
      `run-udp-tunnel-roundtrip.sh` (a tunnelled batch through the host
      gateway onto vcan0, accepted by the decoder). Local run: all pass in
      0.7 s. The controller image itself boots on the namespace's vcan0
      ("Actuation Safety Island is Live") but launches with the
      `control_output` default, DDS_ONLY (system.launch.xml), so it opens no
      CAN device; the frames on the bus are the sender's.
    - FVP tap tunnel: `.github/scripts/run-zephyr-fvp-tap-ci.sh` (a step in
      the Zephyr FVP job) builds `build.sh --platform zephyr-fvp --network
      tap --can-output-test` and runs `run-fvp-tap-tunnel.sh` in the
      namespace with tap0 and vcan0: the model on tap0 reports "CAN output
      tests passed", its frames reach the gateway at 192.168.10.1:5555 and
      the decoder on vcan0 accepts a command. The model starts from the
      build dir's recorded `run_armfvp` command (`build.sh --run`, no west
      in the container) and is stopped once both checks hold. Its console
      and the gateway log go to the zephyr-fvp-logs artifact
      (`fvp_tap_tunnel.log`, `fvp_tap_gateway.log`). Local run: pass in
      1.7 s (gateway injected seq 0 and 1).
    - Still wanting a host tap0 (`sudo scripts/setup-tap.sh`): the FVP tap
      demo with the Autoware compose stack (`scripts/run-tap-demo.sh`),
      which is a demo, not a test.

### P8. Census on - M

- What: asi_common has no `PLATFORM_*` left. Add a `linux` image, set
  `entities = "census"`, drop `[census] on_missing = "warn"`, let nano-ros
  derive the pools and, if the census can, `max_parameters`.
- Files: `src/controller_bringup/system.toml`; `asi_common/CMakeLists.txt`
  (platform detection :25-42, `CONFIG_*` mirror :58-81).
- Depends on: P4-P7; 4018 for a derived or loud parameter capacity.
- Done when: `nros build` with the census checks the contract against the
  code on every image, all lanes green.
- Status on nano-ros-next (pin 0e4afce2fa): done. The census is on for
  every image (each lane's `nros build` checks it against the code), and
  asi_common has no `PLATFORM_*` left: pin 1a638e9958 removed the last
  readers and the defines, and the header comment's mention went at this
  pin (see "Dropped on nano-ros-next (pin 0e4afce2fa, I50 and P10)"). What
  is left of the platform detection (`zephyr_interface`, `NROS_PLATFORM`,
  `CMAKE_SYSTEM_PROCESSOR`) picks support sources and the newlib pthread
  shim, which are build facts, not dispatch. CI run 46009994514 (7fa7ca0) green on all three lanes.
- Earlier status (pin 9e9deb715f): the census is on; `asi_common`
  still defines `PLATFORM_ZEPHYR` / `PLATFORM_FREERTOS`, and the S32Z
  network set-up (`platform/platform_network.h`,
  `src/common/net/network_config.cpp`, P6) is their only reader. P5's
  FreeRTOS half removed the clock's (`platform_clock.h`,
  `clock_resync.*`; `common/clock/clock.hpp` tests no platform).
- Earlier status (pin ee02c58931): the census is on; `asi_common`
  still has `PLATFORM_*` (P5, P6 and P7 are not done).
  - `controller_bringup` declares the census's host images,
    `[image.linux] board = "linux"` and `[image.linux-carla]` (the CARLA
    image's `args`: a census is taken from a host image resolved from the
    same launch file and arguments), and no `[census]` table, so a missing or
    stale census refuses the build. In a workspace bringup no `entities` key
    is needed: `entities = "census"` is the leaf (standalone `system.toml`)
    spelling. The test bringups drop `[census] on_missing = "warn"` too;
    nano-ros issue 2805 (PR 4552) generates the workspace's own message
    packages in the owned entry's host census build, so `asi_unit_test` (1
    node, 1 sub, 1 pub, 1 timer, 2 parameters) and `asi_dds_loopback_test`
    (1 node, 1 sub, 1 pub) are counted.
  - The controller's census (7 sub, 5 pub, 6 service servers, 1 timer)
    confirms 12 contract rows. The two VisionPilot subscriptions are
    `phantom` (created only in the VP modes; the census boots the default
    ones) and carry a `[census.waive."controller:sub:<topic>"]` with that
    reason; the contract keeps them so a VP boot is sized for them.
  - Derived, no longer stated: `knobs.params.max_parameters` (the
    controller's 164 and the tests' 16; nano-ros sizes the store from the
    declarations, 149 + `use_sim_time` = 150 slots on the controller) and
    `knobs.executor.max_cbs` (16; derived 11). Still stated:
    `max_string_value_bytes`, `max_array_len` (nano-ros derives only whether
    they are needed) and `subscription_buffer_bytes` (the take buffer keeps
    its configured value). `check-param-seeds.py` no longer checks the store
    size.
  - On the `linux` board the component registration also builds a native
    carrier (`controller_pkg__controller`, nano-ros PR 4505). Up to pin
    dc97616723 it compiled `controller_lib`'s sources without its include
    directories or links, and `controller_pkg/CMakeLists.txt` stated them on
    it (34ab106). nano-ros PR 4582 (issue 2817, pin 118cfd3f09) links the
    library instead, so 3784ddc drops that block; CI run 44970533489 builds
    the carrier without it.
  - Checks: local POSIX lane exit 0 (parameter store 150 slots, unit and
    loopback tests pass); `nros build` of `controller_bringup:an536`,
    `unit_test_bringup:mps3-an536-freertos` and `controller_bringup:fvp`
    (each checks the census) succeed. CI run 44929146307 (34ab106) green on
    all three lanes: every lane takes the controller's census (and the CARLA
    variant's on POSIX and FVP) and the test programs', none warns that a
    census could not be taken, and the FVP controller is Live.
  - Threading and config dispatch removed (pin 4406b7f4e5, no pin move;
    f72d7bc, with 769c095's zephyr_app shim; CI run 45057376732 on f72d7bc
    alone stopped at the FVP lane's old zephyr_app unit test build, `int
    main(int, char**)` against Zephyr's `main(void)`, fixed by 769c095;
    CI run 45061252458 green): `platform_threading.h` had no includer (the one
    `K_THREAD_STACK_DEFINE` user, the Zephyr-only `clock_resync.cpp`, takes
    Zephyr's own and is not built), so it and both backends are deleted.
    `platform_config.h` served one macro, the logger's `CONFIG_LOG_LEVEL`:
    on Zephyr it is asi_common's Kconfig symbol, elsewhere `logger.hpp`
    defaults it to that symbol's default (1). The FreeRTOS `CONFIG_*`
    mirror header (`freertos_config_generated.h.in`, its `configure_file`
    and include directories) went with it; its `CONFIG_ENABLE_SNTP` and
    `CONFIG_NET_DHCPV4_INITIAL_DELAY_MAX` had no built reader. The unit and
    loopback test sources no longer test `PLATFORM_ZEPHYR` (a DHCP sleep the
    board network file's `NET_CONFIG_NEED_IPV4` already covers) or
    `__ZEPHYR__` (`main(void)`): `main` is the hosted signature on every
    board (ROS2_MAIN on the images; test/zephyr_app renames it for the
    statistics build).
  - Still defines `PLATFORM_ZEPHYR` / `PLATFORM_FREERTOS`
    (`asi_common/CMakeLists.txt`, from `TARGET zephyr_interface`): its
    readers are the clock (`common/clock/clock.hpp`,
    `platform/platform_clock.h`, `src/common/clock/clock_resync.cpp`; P5's
    FreeRTOS half, held with the pin) and the S32Z interface set-up
    (`platform/platform_network.h`, `src/common/net/network_config.cpp`;
    P6). The same detection also picks the Zephyr support sources (network
    hook, CAN UDP tunnel, diagnostics) and the newlib pthread shim, which
    are build facts, not dispatch.
  - Earlier, not removed (pin 118cfd3f09): the `asi_common` platform detection and
    the `CONFIG_*` mirror. For CAN the removal is now possible: with P7 in,
    no CAN header or source tests `PLATFORM_*`. The removal as a whole is
    still not possible: `platform_clock.h` (P5's FreeRTOS half),
    `platform_network.h` (the S32Z's `network_config.cpp`, P6),
    `platform_threading.h` and `platform_config.h` still dispatch on it,
    and `asi_common/CMakeLists.txt` still defines `PLATFORM_ZEPHYR` /
    `PLATFORM_FREERTOS` for them.
    Earlier (pin dc97616723): P7 waited on the link-order bug (the CAN chain
    was still `PLATFORM_*`).
    Earlier: the `asi_common` platform detection and the `CONFIG_*`
    mirror. Twenty `include/platform/*` headers still dispatch on
    `PLATFORM_*` (clock P5, network P6, CAN P7, threading), so they go with
    those steps. The census's host images take the FreeRTOS road there, as
    the metadata probe does.

### P9. Packages and API shape - M

- What: split `autoware_controller_libs` into one ament package per
  upstream package; move the controller to upstream rclcpp spellings
  (`create_subscription`, `create_wall_timer`, `create_publisher`) where
  measured cheap on the R52 lanes; build `can_vcan_sender` as a host
  project; drop the Eigen and `fabsl` workarounds as nano-ros provides them.
- Files: `src/autoware/CMakeLists.txt`; `controller_node.cpp:59-273`;
  `src/controller_pkg/CMakeLists.txt` (:18-23 and :65-70 fallbacks,
  :84-126 sender, :119-121 `_NROS_IN_IMAGE_ADD_EXECUTABLE`);
  `asi_common/CMakeLists.txt` (:51-56 `fabsl`, :158-192 Eigen patch).
- Depends on: 4013 (Eigen), 4016 (host helper opt-out), 4017 (`fabsl`).
  To confirm with a build: whether the controller_pkg fallbacks are still
  needed after nano-ros phase-478 I10.
- Done when: no private nano-ros variable and no board-keyed define in
  ASI CMake, all lanes green.
- Status on nano-ros-next (pending nros12 for `nano-ros`): the `fabsl`
  define is gone (6d3d71e); Eigen is the `eigen` workspace package
  (b8ef477); `can_vcan_sender` is `nano_ros_add_plain_executable` (c35a136,
  4016); the Autoware packages' add-once guard is gone (nano-ros issue
  2756); the `add_subdirectory` fallbacks are gone (pin 7066a4c436,
  nano-ros issue 2680, T4); the Zephyr `app` re-link is gone (pin
  3106e89f96). See "Dropped on nano-ros-next".
  - Package split (b39a736): `autoware_controller_libs` is gone;
    `src/autoware/<pkg>/` holds seven ament packages, one per vendored
    upstream package (`autoware_universe_utils`, `_interpolation`,
    `_motion_utils`, `_vehicle_info_utils`, `_trajectory_follower_base`,
    `_mpc_lateral_controller`, `_pid_longitudinal_controller`). Each
    `<depend>`s on what upstream 1.5.0 declares that exists here
    (`autoware_utils*` is `autoware_universe_utils`; rclcpp, tf2,
    diagnostic_*, osqp and the internal message packages are not here),
    plus `nros` and `asi_common`; `autoware_universe_utils` also takes the
    message packages asi_common's umbrella header names. controller_pkg
    `<depend>`s on the six upstream `autoware_trajectory_follower_node`
    names. Each package keeps an `add_subdirectory` fallback for its own
    `<depend>`s. Until pin 1866c0594f each also returned at once when its
    target existed: nano-ros's generated Zephyr root (`west_app.rs`) added
    the image's packages in name order, not `<depend>` order, so
    `autoware_interpolation`'s fallback added `autoware_universe_utils`
    before the root did (without the guard the FVP configure stopped:
    "cannot create target ... already exists"). nano-ros issue 2756 orders
    the Zephyr root as the FreeRTOS one
    (`nano_ros_workspace(ORDER_FROM_DEPENDS)`), and the guard is gone.
  - rclcpp spellings in `controller_node.cpp`, all kept: the control timer
    is `create_wall_timer(period, [this]{...}, &control_group)` in a
    `TimerBase::SharedPtr` member, same named group and same whole-ms
    period, and the base is `rclcpp::Node` (4551531); the nine
    subscriptions are `create_subscription<M>(topic, qos, [this](const M&)
    {...})` (a72efce); the four publishers are `create_publisher<M>(topic)`
    into `Publisher<M>::SharedPtr` members (0934230). A failed create now
    stops the boot at the call instead of latching `ok()` for the entry.
  - text / data / bss (bytes). Each spelling measured alone on the split:

    | build | freertos-an536 | zephyr-fvp | zephyr-s32z |
    |---|---|---|---|
    | before split | 1603576 / 15864 / 35635604 | 2169166 / 33658 / 15475453 | 1985944 / 44056 / 4585363 |
    | split | 1603868 / 15864 / 35635604 | 2169339 / 33658 / 15475453 | 1986236 / 44056 / 4585327 |
    | + timer only | -668 / 0 / -8 | -353 / 0 / -24 | +76 / 0 / +52 |
    | + subscriptions only | -872 / 0 / 0 | -678 / 0 / 0 | -640 / 0 / 0 |
    | + publishers only | +528 / 0 / +32 | +501 / 0 / +32 | +692 / 0 / +76 |
    | all three | 1602300 / 15864 / 35635628 | 2168255 / 33658 / 15475461 | 1985504 / 44056 / 4585355 |

    The split's text delta is the linker keeping another TU's copy of a
    weak Eigen instantiation (`product_evaluator`,
    `dense_assignment_loop`) once the archives link in another order. With
    all three spellings the images are smaller than before the split
    (-1276, -911, -440 text); zephyr-s32z RAM 90.09% of 7 MiB.
  - Run: freertos-posix (`run-freertos-posix-ci.sh`) and freertos-an536
    (`run-freertos-an536-ci.sh`, `nros run` on QEMU) green; zephyr-fvp
    phase 1 boots to "Actuation Safety Island is Live" with the controller
    in DDS_ONLY; zephyr-s32z links. FVP phase 2 (unit_test) stops at
    configure in the P10 test packages, not in these: `nros dev image
    board-facts` for `src/asi_tests/asi_dds_loopback_test --deploy linux`
    finds no system.toml declaring `[image.linux]`.

### P10. Tests and CI on nros run - M

- What: a `test_bringup` package with one image per test program on every
  board; CI via `nros run <image> --expect "Actuation Safety Island is Live"
  --timeout N`; `build.sh` to a thin wrapper or removed; `nros setup` and
  `nros doctor` instead of `bootstrap-asi.sh`; `ament-env.sh` to a doc line.
- Files: `actuation_module/test/zephyr_app/`; `build.sh:486-552`,
  `:683-697`; `.github/scripts/run-freertos-an536-ci.sh`,
  `run-zephyr-fvp-ci.sh`, `run-freertos-posix-ci.sh`;
  `scripts/bootstrap-asi.sh`, `.devcontainer/Dockerfile`,
  `scripts/ament-env.sh`.
- Depends on: `nros run` QEMU and native runners (exist); 4007 for the FVP
  lanes.
- Done when: FreeRTOS lanes run the unit tests too, CI greps no QEMU or FVP
  output by hand, all lanes green.
- Status on nano-ros-next (pin 0e4afce2fa): done but one console check.
  The FreeRTOS lanes run the unit and loopback tests; every lane phase that
  boots an image is `nros run --expect`, the POSIX `nosuch0` refusal
  included (`--forbid`, this pin), and `ci-helpers.sh` has no helper that
  starts an image or greps its console. Left: the FVP tap tunnel
  (`test/run-fvp-tap-tunnel.sh`) starts the model and greps "CAN output
  tests passed" itself, because its network-namespace container has no
  nros, west or ninja (see "Dropped on nano-ros-next (pin 0e4afce2fa, I50
  and P10)"). CI run 46009994514 (7fa7ca0) green on all three lanes.
- Earlier status (pin 8d4e70a382): every FVP lane phase is on
  `nros run` (below). The FVP tap tunnel runs in CI too, in the Zephyr FVP
  job, with tap0 made in the job container's own network namespace and no
  password (`scripts/run-in-netns.sh`; see P7).
- Earlier status (branch `nros-next-p10`, pin 93368ca929): the
  FreeRTOS POSIX and AN536 lanes are done; the FVP lanes are unchanged
  (`run-zephyr-fvp-ci.sh`, `build.sh` `build_zephyr_test` and
  `test/zephyr_app`). 4007 is fixed at pin 1866c0594f and the controller
  images use it (see "Dropped on nano-ros-next"); the test programs still
  state their FVP parameters in `build_zephyr_test` until they are images.
  - Test images: the unit and DDS loopback tests are one image per board,
    `unit_test_bringup:{freertos-posix,mps3-an536-freertos}` and
    `dds_loopback_test_bringup:{...}` (`src/test_bringup/<program>/`), whose
    entry is the program's own package (`src/asi_tests/asi_<program>`,
    `nano_ros_add_executable(... ROS2_MAIN)` over `test/<program>.cpp`).
    One bringup per program, not one `test_bringup`, and images named after
    their boards: a hand-written entry's configure resolves board facts by
    `NROS_DEPLOY`, which nano-ros sets to the board id, so the image key
    must be the board id. The controller's images are therefore named
    `controller_bringup:<id>` in build.sh and CI (`freertos-posix` is an
    image of three bringups).
  - CI: both lanes build with `nros build controller_bringup:<id>` and run
    every image with `nros run ... --expect <line>... --timeout N`; nothing
    starts QEMU or the POSIX entry, or greps their output, by hand. The test
    images go through `nros_run_program` (ci-helpers.sh): `nros run --plan`
    over the resolved plan with the program's executable added, because
    `nros run` resolves no artifact for a hand-written entry. Local runs
    (2026-11-19): POSIX lane exit 0 (controller, three SI_DDS_INTERFACE
    overrides and the nosuch0 refusal, unit test, loopback, host tests);
    AN536 lane exit 0 (controller on QEMU 12.7 s, unit test 4.1 s, loopback
    6.6 s). A wrong `--expect` line fails the run (exit 1 on timeout).
    CI run 44547138407 (c8e931a): FreeRTOS POSIX green (20 min), FreeRTOS
    AN536 green (21 min); Zephyr FVP red before any build, at the lockstep
    check: `west.yml` still pins 9afb5c8a19 while the submodule is
    93368ca929 (5b600fe moved only the submodule), as on `nano-ros-next`.
  - Workarounds, each to drop when nano-ros covers it: the bringup guards in `controller_pkg`,
    the seven Autoware packages and the test packages (a workspace configure
    adds every package; the controller's component executable does not
    build in another bringup's root); the `--plan` step above. Both gone
    at pin 7066a4c436 (nano-ros issues 2754, 2752; T4).
  - `build.sh`: the FreeRTOS lanes no longer call it. Its FreeRTOS path
    stays for the CARLA image, the S32Z2 link, the vcan sender and the
    demos, which read its `actuation_*_entry` links; the FVP lanes keep
    `build_zephyr_test`. What went is the QEMU command in its comments and
    the "Zephyr-lane only" refusal, now a pointer to the test images.
  - The source CLI path builds the runner packages too
    (`scripts/nros-cli.sh`); `nros run` needs them.
  - Seen on the AN536 controller (an image this branch does not change):
    "parameter services
    could not be created for node /controller at service
    describe_parameters: Transport(Backend("rmw_ret error"))" after "is
    Live". The POSIX image creates them. Fixed at pin 011a9c4c5b (nano-ros
    issue 2755, see "Pin on nano-ros-next").
  - FVP lane on `nros run` (pin 4406b7f4e5, no pin move; de4746a, 74ce75e, 769c095; CI run 45061252458 green on all three lanes:
    Zephyr FVP 33 min (`nros run` matched the controller in 4.7 s, Live;
    unit test 4.2 s; loopback 4.4 s; the CAN, tap and statistics phases
    pass), FreeRTOS AN536 19, FreeRTOS POSIX 17): the
    controller (`controller_bringup:fvp`), the unit test and the DDS
    loopback test are `nros build <image>` then `nros run <image> --expect
    <line>... --timeout 200`; nothing in those phases starts the model or
    greps its output. The test programs are
    `unit_test_bringup:fvp-aemv8r-smp` and
    `dds_loopback_test_bringup:fvp-aemv8r-smp`. On Zephyr an owned entry
    is the west application itself, so each has a Zephyr entry package over
    the same source, `src/asi_tests/asi_<program>_zephyr` (`find_package(Zephyr)`,
    `nano_ros_add_executable(... ROS2_MAIN)`); the FreeRTOS images keep
    `asi_<program>`. Their Kconfig is the controller FVP image's fragments
    and board network file (`os_config`, resolved from the west
    application's directory). The model parameters are the board's
    (`[board.run.fvp]`, issue 4007); `nros run` runs the build dir's
    `run_armfvp`. Workarounds the entry packages carry, each a nano-ros
    gap (drafted issues in the report of this change): they state
    `BOARD zephyr DEPLOY ${NROS_IMAGE}` (an owned west entry gets no
    `NROS_DEPLOY`), append asi_common to the cached `ZEPHYR_EXTRA_MODULES`
    (a generated application gets its workspace modules, an owned one does
    not) and set `NROS_INTERFACE_SEARCH_PATH` for the workspace messages;
    the images are not census-sized (nano-ros reports the nested bringup's
    model as unresolved and keeps the configured defaults, which the tests
    fit). The lane exports `NROS_ZEPHYR_WORKSPACE`: `nros run` rebuilds a
    stale image and takes no `--zephyr-workspace`. (From pin 9c6b9aebdb
    the entries set no search path, nano-ros issue 2876.)
    `build.sh --unit-test` on Zephyr now points at the image; `test/zephyr_app`
    keeps `--dds-loopback-test` for the statistics and trace builds.
    Local runs (2026-11-23): unit test passed at 5.4 s, loopback at 3.3 s,
    controller matched every line at 3.7 s.
  - Pin 8d4e70a382 (2026-11-23, nano-ros issues 2861-2864) finished the
    FVP lane: every runtime phase is `nros run --expect ... --forbid
    "ZEPHYR FATAL ERROR"`. Phase 4 is an image,
    `can_output_test_bringup:fvp-aemv8r-smp` (entry
    `src/asi_tests/asi_can_output_test_zephyr`, os_config the controller's
    FVP fragments plus `test/zephyr_app`'s `can_loopback.conf` and
    `.overlay`; the program never starts nano-ros on the host, so its
    census records nothing; at that pin the bringup stated `[census]
    on_missing = "warn"`, and from pin 7066a4c436 the image states
    `runs_nano_ros = false`, nano-ros issue 2871). Phase 6 is `dds_loopback_test_bringup:fvp-aemv8r-smp-stats`
    (adds `prj-trace-stats.conf`), run with `--settle 15` so the console
    holds the whole thread-analyzer report; `require_stack_headroom` reads
    that console. `run_fvp_variant` and `build_variant` are gone. The test
    entries state no `DEPLOY` and append no `ZEPHYR_EXTRA_MODULES` (issue
    2861), and are census-sized (issue 2862). The lane passes
    `--zephyr-workspace` to `nros build` and `nros run` instead of
    exporting `NROS_ZEPHYR_WORKSPACE`: with neither, nros takes the store's
    Zephyr workspace, which lacks this repo's Zephyr patches (measured: a
    Kconfig abort on NET_SOCKETS_POLL_MAX). From pin 9c6b9aebdb the lane
    passes neither: nros takes this checkout's west workspace itself
    (nano-ros issue 2877). `build.sh --can-output-test`
    stays for the tap network's UDP tunnel build.
    The tap build smoke (phase 5) is a `build.sh` build with no output to
    grade.
  - `ament-env.sh` is gone: the lanes source the devcontainer's Autoware
    `setup.bash` (`ci-helpers.sh` `source_ament_env`, and release.yml's
    S32Z step), and `build.sh` asks for a sourced environment (one line in
    CLAUDE.md and its error message). Before, it composed prefixes for
    other layouts; a host without `/opt/autoware` now sources its own.
  - `bootstrap-asi.sh` provisions with `nros setup --workspace .` (every
    image's board and RMW: the Zephyr SDK, arm-none-eabi-gcc, QEMU, the
    FreeRTOS kernel, lwIP, Cyclone DDS; checked with `--check` here, not
    run on this host) and ends with `nros doctor --config
    src/controller_bringup` (run here: every controller image OK, the FVP
    reported user-provided). It writes the store's SDK
    (`nros sdk-path zephyr-sdk`) into `activate-asi.sh`. Kept as its own:
    the system packages west and Zephyr need, foreign-owned paths, rustup
    and the armv8r target, `git submodule` + `west init/update`, Zephyr's
    python requirements, `nros setup board fvp-aemv8r-smp` (patches; the
    repo's own Zephyr patch went at pin 55d9a6d761), `activate-asi.sh`. The FVP stays provisioned as
    before (`ensure_fvp_available`, the devcontainer image): nothing
    depends on nano-ros issue 2802's behaviour.
  - Earlier, not started: `nros setup` / `nros doctor` for `bootstrap-asi.sh`,
    `ament-env.sh` to a doc line.

### P11. Pins and boards - M-L, parallel with P4-P10

- What: one nano-ros pin; west imports the board's
  `west-downstream.yml`; the zephyr submodule or the west project goes;
  the S32Z270 Zephyr board moves upstream; the RTD variant of
  s32z270-freertos; the Zephyr patches and the trace marker come from
  nano-ros; FVP model parameters from the runner.
- Files: `.gitmodules`; `actuation_module/west.yml`;
  `run-zephyr-fvp-ci.sh:48-106` (`assert_pin_lockstep`);
  `build.sh:315-323`, `:386`, `:411-431`;
  `src/s32z270_zephyr_board/`; `src/s32z2_board_glue/`,
  `scripts/provision-nxp-freertos.sh`; `patches/zephyr/`,
  `scripts/apply-zephyr-patches.sh`;
  `asi_common/include/common/diag/trace_marker.hpp`.
- Depends on: 4006, 4007, 4008, 4009, 4014, 4015. To confirm with a
  build: whether a workspace board package is found without
  `NROS_EXTRA_BOARD_PATH` (nano-ros PR 3709 should cover it); file only if
  it reproduces.
- Done when: one pin, no carried Zephyr patch, no consumer-owned board
  package, `build.sh` exports no `NROS_*` or `ARMFVP_*` variable.
- Status on nano-ros-next (pending nros12 for `nano-ros`): no Zephyr patch
  is carried since pin 55d9a6d761 (`patches/zephyr/` and
  `scripts/apply-zephyr-patches.sh` are gone; nano-ros issue 2878). The S32Z270
  Zephyr board moved upstream; `src/s32z270_zephyr_board/`,
  `-DBOARD_REVISION=D` and the `NROS_EXTRA_BOARD_PATH` export are gone
  (a3e3df1). The RTD variant exists upstream but is not used yet; see
  "Dropped on nano-ros-next".

### P12. The released nano-ros CLI by default - S

- What: the island uses nano-ros as a released product. The default build,
  CI and the runbook run the prebuilt CLI of the release
  `actuation_module/nros-toolchain.toml` pins (`version = "0.6.0-nros11"`),
  installed the way the nano-ros book pins one
  (`book/src/guide/build/install-options.md`, "Pinning a version"). Building
  the CLI from `modules/nros` is opt-in, for nano-ros changes no release has
  yet.
- Files: `scripts/nros-cli.sh` (new, `nros_cli_select`);
  `actuation_module/nros-toolchain.toml` (new); `build.sh`;
  `.github/scripts/ci-helpers.sh`, `run-freertos-posix-ci.sh`,
  `run-freertos-an536-ci.sh`, `run-zephyr-fvp-ci.sh`;
  `.github/workflows/release.yml`; `scripts/bootstrap-asi.sh`;
  `actuation_module/west.yml`, `modules/nros`; `actuation_module/nros-sdk.lock`.
- Status: done (2026-11-16).
  - Default: `nros_cli_select` runs `$NROS_HOME/sdk/nros/<version>/bin/nros`
    (default `~/.nros`) and its `nros-launch-resolve`, installing the release
    with its own `install.sh --version <version>` when it is missing. The
    release's binary runs, not the launcher, so no dispatch is involved. No
    staleness gate applies: the binary is the release's.
  - Opt-in: `./build.sh --dev-cli ...` or `NROS_DEV_CLI=1` (build.sh, CI
    scripts, `bootstrap-asi.sh`) builds the CLI and the launch resolver from
    `modules/nros`. Only this path sets `NROS_SKIP_STALE_CHECK`, and only on
    a checkout with no edits (nested submodule pointers ignored).
  - `modules/nros` and `west.yml` pin 09219edc75, the commit tag
    `nros-0.6.0-nros11` names (LOCKSTEP kept). On the release path a Zephyr
    image takes the release's own module (`nros build` names
    `share/nano-ros` in `ZEPHYR_EXTRA_MODULES`), while the FreeRTOS images'
    CMake road reads `NROS_REPO_DIR=modules/nros`; `nros_cli_select`
    refuses a checkout that is not the pinned release's tag commit, so the
    two are the same sources. Moving to a new release is three edits
    together: the pin file's `version`, the submodule and `west.yml`.
  - The release's Cyclone DDS is a checkout source in its own tree:
    `build.sh` runs `nros setup --source cyclonedds-src` before a Zephyr
    build on the release path, and `nros setup <board> --rmw cyclonedds`
    (the FreeRTOS kernel, lwIP and Cyclone DDS sources, from the SDK store)
    before an an536 or s32z2 one (idempotent); the posix images use the
    host's Cyclone DDS.
  - `build.sh` states `-D_NANO_ROS_CODEGEN_TOOL=<cli>` on every configure: a
    build directory configured with the other CLI otherwise keeps it from
    its CMake cache (the in-tree CLI, then refused as stale).
  - `nros setup` runs from `actuation_module/` with the release's own index
    (with `--dev-cli`, `modules/nros/nros-sdk-index.toml`), so
    `nros-sdk.lock` records the FreeRTOS kernel source too; that entry is
    committed. The `[system.*]` rows a build appends are the host's ROS
    package versions and stay uncommitted.
  - nros11 already re-resolves the model when a `<param from>` file changes,
    so P3's "delete the model after editing `config/`" note went.
  - Checks: the posix lane passes on the release CLI (149 declared, 145
    seeded, the 4 arrays on their C++ defaults, store 164). `zephyr-s32z`
    links on it: text / data / bss 1954456 / 43972 / 4556655 (P3 at
    5b9e8844a4: 2109592 / 43984 / 4556643). nros11's 34 commits past
    5b9e8844a4 needed no island change beyond this step (the island creates
    no rclc node, the one break they carry).
- The nros12 work, on branch `nano-ros-next` (source CLI, chosen
  automatically): the main pin e845661f0b; the steer-rate arrays in `lateral/mpc.param.yaml`
  (nano-ros PR 4034); dropping the `has_parameter("control_output")` boot
  check (PRs 4030, 4044) and the ListParameters 64-name note (PR 4043); P4
  on `RCLCPP_*_THROTTLE` (PR 4042). It lands when nros12 ships, with the pin
  moved to that release.

## AWF main 7af6298 merged (2026-12-06)

nano-ros-next merges upstream AWF main at 7af6298 (6 commits past ec3f08a:
#77, #85, #96, #99, the v0.4.0 changelog and a demo TODO note). Merged on
2026-12-06; on 2026-12-10 (user decision) nano-ros-next and nano-ros were
rewritten as linear history on 7af6298, the merge becoming one
`chore(awf): carry AWF main 7af6298` commit with the same tree, and the old
heads kept as tags `archive/nano-ros-next-2026-12-10` and
`archive/nano-ros-2026-12-10` (commit ids quoted above this date resolve
through them). What each part became on the nano-ros side:

- #77, visible subscription failures: kept ours. nano-ros's
  `create_subscription` already stops the boot when a reader cannot be
  created, which is what upstream's `require()` adds to the DDS build.
- #77, monotonic watchdogs: already ours. `Clock::steady_now()` (nano-ros's
  steady clock) is upstream's `Clock::monotonic()`; every arrival, the
  re-enable window and the SI_STOP ramp origin run on it, and the stamps on
  `Clock::now()`.
- #77, the supervised CAN status frame (BREAKING): taken as is. 0x102 and
  0x103 carry the output mode, the supervisor decision, a 16-bit timestamp,
  the fault id and a CRC-8 over the three frames; `publishApprovedRequest`
  passes the decision and fault id to the CAN output, and a `static_assert`
  pins `supervision::Decision` to the frame's values.
- #77, dead code: `timeout_thr_sec` (and `isTimeOut()`), `reset_data_flags()`,
  `PURE_PURSUIT` and `input_staleness_gate.hpp` with its host test are gone.
  The controller now declares 149 parameters (150 store slots with
  `use_sim_time`); `timeout_thr_sec` left `trajectory_follower_node.param.yaml`
  too, since check-param-seeds.py refuses a seed nothing declares.
- #77, rosbag replay CI: ported. `run-freertos-posix-replay-ci.sh` runs the
  Phase 1 `controller_bringup:freertos-posix` executable (the path its
  `nros build` reports) on the image's domain (2 since 2026-12-06, below), as
  Phase 8 of the POSIX lane.
  The reference was recorded at a 0.15 s control period (upstream's
  ctrl_period default) and this controller runs at 0.03 s, so the checker
  pairing by index failed (0.116 rad, run 47545942326); it now takes the
  reference period and resamples the followed commands onto that grid by
  arrival time. Measured: 1075 followed commands, 0.0065 rad mean steering
  difference (upstream 0.005), with ego_nearest 3.0 m / 1.046 rad.
- #96, arm64 POSIX: not yet. The arm64 lane ran (run 47545942326, job
  145754456461) and `nros build` refused the pin set: `nros-sdk.lock` records
  one sha256 per host tool (arm-none-eabi-gcc, qemu), the x86_64 dist's, and
  the arm64 dists differ ("2 dependency drift(s) from the pin set"). The
  matrix shape is kept, amd64 only, in build-ci.yml and release.yml; the
  release ships `actuation_freertos-<arch>.tar.gz` (the binary and its
  `libddsc.so.0`), so adding arm64 is one matrix row once nano-ros records
  a pin per host architecture.
- #99 (docs published per release, Sphinx warnings fatal), #85 (hardware
  requirements page): taken as is. The changelog page is frozen upstream
  (release notes come from PR titles), so the hand-written "Unreleased" entry
  for the CYCLONEDDS_URI switch is dropped; it is recorded above.
- `build.sh`: ours. Upstream's `export_cyclonedds_host_env` fixes the legacy
  CycloneDDS host build, which this branch no longer has.

## Migration review (2026-12-10)

Three goals, checked on nano-ros-next 4d07827:

1. The island keeps only its own logic; RMW and ROS boilerplate live in
   nano-ros. Done for the RMW, the node, the executor, the entries, the
   parameter store and the codegen. This pass dropped the last ROS
   wrappers: `common/node/node.hpp` (`AsiNode`, `Publisher<M>`; the vendored
   controllers take `rclcpp::Node &` and `rclcpp::Publisher<M>::SharedPtr`
   as upstream Autoware does), the unused `common/node/timer.hpp`, and the
   FreeRTOS pthread shim (its one user, the CAN output's mutex, guarded
   nothing: the controller opens the device before the executor spins and
   sends from its control timer alone). `common/logger/logger.hpp` stays as
   the adapter for the vendored code's `log_*` calls, which upstream AWF's
   copy uses too (CLAUDE.md: adapters over edits to vendored Autoware).
   Still in the island and filed against nano-ros phase-478:
   - I53, #6198: the CAN UDP tunnel (`can_udp_tunnel.hpp`, the Zephyr
     driver, three Kconfig symbols) as a frame-driver transport.
   - I54, #6199: the RAM trace ring and the thread-stats report as image
     knobs.
   - I56, #6201: a C++ surface over the CAN frame driver
     (`can_platform.hpp`).
   The FreeRTOS SNTP task (`board_wall_clock.cpp`) stays by ruling: nano-ros
   ships no lwIP SNTP and `source = "board"` is the supported path.
2. A ROS/colcon workspace that nano-ros knows, sources under `src/`. The
   workspace root is `actuation_module/`. Every test source is in its
   package: the five test programs under `src/asi_tests/<pkg>/src/`, the
   host tests and the vcan sender in `src/controller_pkg/test/`.
   `actuation_module/test/` keeps only integration scripts and the rosbag
   data, and the hand-run west application `test/zephyr_app` is gone.
   `nros.toml` names `src/asi_tests` as a package root, since nano-ros finds
   packages one level below each root.
3. nano-ros's declarative design. The controller: `system.toml`,
   `system.launch.xml`, `system.contract.yaml`. The five test programs (unit,
   DDS loopback, CAN output, DDS publisher, DDS subscriber) are now
   components too, each launched by a bringup of its own at
   `src/<program>_bringup/` with a launch file and contract, so nano-ros
   generates every test entry and the Zephyr twin packages are gone (which
   also makes I55's ask moot for the island). Each bringup has a
   `<prefix>-linux` host image for the census. What it took: bringups must
   sit directly under `src/`, image ids are unique across the workspace
   (`unit-test-posix`, `dds-loopback-fvp`, ...), a node that subscribes to
   its own topic marks that input `sampled: true`, and timers take an
   `rclcpp::Duration` (the `std::chrono` overload is hosted-only).

## Findings to decide

- Decided 2026-12-06: `ego_nearest_dist_threshold` and
  `ego_nearest_yaw_threshold` take upstream's `common.param.yaml` values,
  3.0 m and 1.046 rad, in `config/trajectory_follower_node.param.yaml`.
  Before, they were 0.0 on every image: no translation unit gave them a
  default and no launch value seeded them, so the MPC and PID nearest-index
  search ran with 0 m / 0 rad soft limits. P3 had kept 0.0 so as not to
  change behaviour. Measured on CARLA 2026-12-25 (the L4 runner at
  fa3ebcf81: scensim, Autoware 2.1.0, CARLA 1.0, `drive_to_goal` on
  Town01, `freertos-posix-carla`): scensim passed, 21-23 s of AUTONOMOUS
  driving at up to 5.2 m/s, the island's control_cmd at 33.3 Hz (rosbag2
  p50 33, min second 33), no SI_STOP while driving. The 3.0 m / 1.046 rad
  limits never tripped; keep them.
- Fixed 2026-12-06: the island's DDS domain is 2 again on every
  controller_bringup image. Upstream bakes 2 everywhere (Kconfig
  `DDS_DOMAIN_ID` default 2, FreeRTOS `CONFIG_DDS_DOMAIN_ID` 2), and the
  release contract (open_ad_kit.rst, freertos_posix.rst, the bridge config)
  runs the island on 2. Our system.toml default was 0, with only the tap
  images and an536 stating 2. So the released freertos-posix binary booted
  on domain 0 ("boot config: domain 0 (baked)"), and the docs' run lines set
  no ROS_DOMAIN_ID, which left the bridge talking to nobody. The s32z and
  s32z2 images (no runtime override on hardware) had the same gap.
  scripts/run-posix-demo.sh only worked because it exports ROS_DOMAIN_ID=2,
  which overrides the baked value on a hosted board. The system.toml default
  is now 2; the replay CI uses 2; release.yml's smoke test requires
  "boot config: domain 2 (baked)". The test bringups (unit, dds_loopback,
  can_output) keep their own domain 0.

## To confirm: results (2026-11-16, nano-ros 5b9e8844a4)

- `NROS_EXTRA_BOARD_PATH` after nano-ros PR 3709: still needed. Without it
  `build.sh --platform zephyr-s32z` stops in the west configure at
  `cmake/NanoRosBoardFacts.cmake:227`: `nros dev image board-facts` "no board
  descriptor claims `s32z270-rtu0-zephyr` (deploy `s32z`)". `nros build s32z
  --dry-run` resolves the same board from the workspace; only the
  configure-time board-facts verb misses it (reproduced without a build:
  `nros dev image board-facts src/controller_bringup --deploy s32z`).
  Reported; waiting on nano-ros.
- controller_pkg CMake fallbacks after phase-478 I10: the
  `add_subdirectory` fallbacks (:18-23) are still needed. Without them the
  metadata probe, which configures controller_pkg alone, fails
  (`autoware/trajectory_follower_base/control_horizon.hpp: No such file`)
  and the FVP configure then refuses ("entity inventory was composed after
  this configure's readers ran"). The `if(TARGET app)` re-link (:65-70) is
  not needed: the FVP image builds and links without it (the entry inherits
  the include dirs through the component). It goes with P9.
- Results on nano-ros-next (pin 3106e89f96): `NROS_EXTRA_BOARD_PATH` is
  gone since a3e3df1 (the board is nano-ros's), and `nros dev image
  board-facts src/controller_bringup --deploy s32z` resolves it without the
  variable. The `add_subdirectory` fallbacks went at pin 7066a4c436, the
  `if(TARGET app)` re-link at 3106e89f96 (921b666).
- FVP board conf: the SMSC MDIO bus and the eth/mdio/phy 80/81/82 order with
  `CHECK_INIT_PRIORITIES=n` are already the nano-ros board's, with the same
  values (dropped from `prj-fvp.conf` in P2). The rest of `prj-fvp.conf`
  still differs from the board and stays: `HEAP_MEM_POOL_SIZE` 4194304 (board
  196608), `MAIN_STACK_SIZE` 524288 (board: per image), `MAX_PTHREAD_MUTEX_COUNT`
  1024 (board 64), `MAX_PTHREAD_COND_COUNT` 512 (16),
  `SYSTEM_WORKQUEUE_STACK_SIZE` 8192 (4096), `NET_BUF_RX/TX_COUNT` 128 (64),
  `NET_PKT_RX/TX_COUNT` 64 (32). Those are the measured island needs to file
  with P6.

## What stays in the island

- The vendored Autoware controllers (MPC lateral, PID longitudinal, utils).
- Supervision: `supervision.hpp`, `supervision_latch.hpp`,
  `candidate_identity.hpp`, `vp_reference.hpp`, `startup_config.hpp`, and
  their host tests. (`input_staleness_gate.hpp` was removed upstream in AWF
  578252a, merged 2026-12-06.)
- The CAN encoder, output mode and frame layout, `demo/can_carla_bridge`;
  the UDP tunnel (`can_udp_tunnel.hpp`, `demo/can_tunnel_bridge`) until
  nano-ros I53.
- `visionpilot_msgs`, `safety_island_msgs`, `nros-codegen.toml` bounds.
- The bringup: `[[component]]`, `[tasks.control]` and its raw per-RTOS
  priorities, image ids, `[[model]]`, the launch file and the contract.
- The asi_common Zephyr module for the app's own Kconfig symbols
  (`ENABLE_*`, `ASI_TRACE_RING*`, `ASI_THREAD_STATS*`, CAN transport).
- RT-evaluation tooling (trace ring backend and thread stats until
  nano-ros I54, CTF and trace parsers, an536 gdb probes). The markers go through nano-ros's portable
  `rclcpp::trace_marker` (4009); FreeRTOS has no default sink.
- Deployment: `demo/`, `integration/carla/`, the domain split with
  domain_bridge, `check-bridge-contract.py`, `scripts/sntp-server.py`
  while SNTP is the epoch source.
- Host unit tests in `src/controller_pkg/test`.

## Links

- Phase 14: [phase-14-nano-ros-conventions.md](phase-14-nano-ros-conventions.md)
- nano-ros issues: https://github.com/NEWSLabNTU/nano-ros/issues/4005 to
  https://github.com/NEWSLabNTU/nano-ros/issues/4018
- nano-ros tracker issues 0758, 0772, 2165: `docs/issues/` in nano-ros
- nano-ros book: `book/src/reference/system-toml.md`,
  `book/src/reference/rclcpp-compatibility.md`, `book/src/guide/port/port-a-cpp-node.md`,
  `book/src/guide/platforms/zephyr.md`, `book/src/reference/cli.md`
