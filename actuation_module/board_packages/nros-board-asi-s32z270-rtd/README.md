<!--
SPDX-FileCopyrightText: Copyright 2026 NEWSLab NTU
SPDX-License-Identifier: Apache-2.0
-->

# asi-s32z270-rtd

The island's nano-ros board package for FreeRTOS on the NXP S32Z270 RTU0
Cortex-R52 (X-S32Z27X-DC kit), built against NXP's FreeRTOS_S32ZE kernel and
`GCC/ARM_CR52_GIC` port, NXP's lwIP 2.2.1 and the S32Z real-time drivers.
`[image.s32z2]` in `controller_bringup/system.toml` runs on it;
`./build.sh --platform freertos-s32z2` builds it.

nano-ros finds the board through `NROS_EXTRA_BOARD_PATH`, which `build.sh`
points at `actuation_module/board_packages`.

## The NXP software

The board builds against four NXP inputs, named by variables (CMake or
environment):

| variable | what |
|---|---|
| `S32_RTD_PATH` | S32ZE RTD 2.0.1, the `PlatformSDK_S32ZE` directory |
| `FREERTOS_PATH` | SW32ZE FreeRTOS 4.0.0, the `FreeRTOS` directory |
| `LWIP_PATH` | SW32ZE TCP/IP 3.0.0, the `stacks/tcpip` directory |
| `S32CT_GENERATED_DIR` | S32 Config Tools output of NXP's `lwip_S32Z27X_FreeRTOS_R52` example |

They are NXP-licensed: never commit them, put them in CI or a release, or
paste their lines into a public patch. This package carries only our own
code and our diffs to two NXP files (`vendor_patched/`). How to get the
software: `documentation/roadmap/phase-16-s32z2-board-package.md`, "Getting
the NXP software".

## Flash, monitor and run

The descriptor states how the nros CLI reaches the board (RFC-0118 D4):
`[board.flash]` is nano-ros's `s32z-jtag-load` command template, which
loads the image into RTU0 code RAM over JTAG through the NXP S32 Debug Probe
and starts it (nothing is written to QSPI), and `[board.console]` is the
FT232R serial console (0403:6001, 115200). From `actuation_module/`, with
the ROS 2 Humble + Autoware environment sourced and
`NROS_EXTRA_BOARD_PATH=$PWD/board_packages` (build.sh sets it):

```sh
export S32DEBUGGER_DIR=<S32DS>/S32DS/tools/S32Debugger/Debugger
export S32_GDB=<S32DS>/S32DS/tools/gdb-arm/arm32-eabi/bin/arm-none-eabi-gdb-py
nros flash s32z2 --probe <probe-ip> --monitor --expect "Actuation Safety Island is Live"
nros monitor s32z2
```

`nros run s32z2` refuses, as for every silicon board: `nros flash
--monitor` is the run. To boot from QSPI without a debugger, pack and write
the image with `scripts/s32-qspi-image.py` and `scripts/s32-qspi.sh`.

## Kernel timing suite

`-DASI_S32Z2_TIMING_SUITE=ON` builds a measurement image: `main()` starts
nano-ros's kernel-overhead timing suite (`c/timing_suite.c`, a FreeRTOS port
of nano-ros's `timing-suite-zephyr`, timed with the R52's PMU cycle counter)
instead of the app, so nothing else runs. Load it like the island image; it
prints `NROS_TIMING_V1` lines on the console within ~5 s of boot and ends with
`nano-ros timing suite: done`. nano-ros's
`scripts/bench/timing-log-to-profile.py` turns that log into the board's
measured `[timing.profiles.<name>]` table. The kernel and the suite compile at
`ASI_S32Z2_C_OPT`, the level the island image runs at.

## Layout

| path | what |
|---|---|
| `nros-board.toml`, `package.xml` | the descriptor and the board announcement |
| `cmake/nano-ros-board-asi-s32z270-rtd.cmake` | the build: kernel, lwIP, BSP, link |
| `config/` | `FreeRTOSConfig.h`, `lwipopts.h`, `arch/cc.h` on nano-ros's family defaults |
| `c/board_entry.c` | `main()` and the app task (nano-ros's C entry, over the UART) |
| `c/fpu_tasks.c` | gives every `xTaskCreate` task an FPU context, created with the scheduler suspended so NXP's `xTaskCreateFpu` sets its save area before it can run |
| `c/timing_suite.c` | nano-ros's kernel timing suite, built with `ASI_S32Z2_TIMING_SUITE` |
| `c/timing_probe.c` | the PMU cycle counter for nano-ros's executor timing probe, and its report every 60 s, built with `ASI_S32Z2_TIMING_PROBE` |
| `c/board_s32z2.c` | clocks, pins, the LINFLEXD9 console, newlib, FreeRTOS hooks, the heap |
| `c/s32z2_netif.c`, `c/ethif_shim.c` | the NETC netif for nano-ros's network glue |
| `c/cp15_arm.S` | ARM-mode CP15/GIC helpers (NXP's are Thumb and do not interwork), IRQ and undef vectors to the port |
| `c/cntfrq_reset.S` | the image's `Reset_Handler`: writes CNTFRQ (8 MHz) at EL2, then NXP's handler |
| `c/operator_new.cpp` | C++ allocation on the heap_4 pool |
| `ld/` | INSERT fragments for NXP's `linker_ram_r52.ld` |
| `vendor_patched/` | `port.c.patch` (CPSR on solicited resume), `eth_port.c.patch` (poll mode) |
| `docs/legacy-lane-bringup.md` | the legacy lane's bench notes: wiring, jumpers, debugger |

## Options

- `ASI_S32Z2_C_OPT` (default `-O0`): the C optimisation of the kernel, lwIP
  and the BSP. The legacy lane's C port worked on hardware at -O0 only; raise
  it together with a hardware run.
