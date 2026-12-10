<!--
SPDX-FileCopyrightText: Copyright 2026 NEWSLab NTU
SPDX-License-Identifier: Apache-2.0
-->

# Phase 16 - the island's own S32Z2 FreeRTOS board package

Status: started 2026-12-10 on branch `asi-s32z2-board` (off `nano-ros-next`
3202e85, pin cffca7e61a). B0 and B1 are done; B2 is next.

## Decision

User ruling, 2026-12-10: the island owns the board package for FreeRTOS on
the NXP S32Z270 RTU (Cortex-R52) with NXP's real-time drivers (RTD). nano-ros
does not carry it: its `s32z270-freertos-rtd` variant (nano-ros issue 2632,
GitHub 4015) is not the island's path. The island documents how to get NXP's
SDK and drivers. No NXP file is ever committed.

Why: the RTD, NXP's FreeRTOS port, NXP's lwIP port and the S32 Config Tools
output are NXP software under licences that make them Confidential and forbid
redistribution. A public package (nano-ros) cannot carry them, ship them in
CI, or carry patches with NXP lines.

## The NXP inputs

| input | version | variable | where (lab) |
|---|---|---|---|
| S32ZE Real-Time Drivers, AUTOSAR R21-11 | 2.0.1 (D2505) | `S32_RTD_PATH` | `~/nas/autoveh/apps/NXP-S32ZE/extracted/RTD_S32ZE_2.0.1/S32DS/software/PlatformSDK_S32ZE` |
| SW32ZE FreeRTOS 11.1.0 (NXP port, `GCC/ARM_CR52_GIC`) | 4.0.0 (D2505) | `FREERTOS_PATH` | `.../extracted/FreeRTOS_S32ZE_4.0.0/S32DS/software/PlatformSDK_S32ZE/FreeRTOS` |
| SW32ZE TCP/IP stack (lwIP 2.2.1 + NETC `eth_port.c`) | 3.0.0 (D2505) | `LWIP_PATH` | `.../extracted/TCPIP_S32ZE_3.0.0/S32DS/software/PlatformSDK_S32ZE/stacks/tcpip` |
| S32 Config Tools output (RTD `*_PBcfg` / `*_Cfg`) | from NXP's stock `lwip_S32Z27X_FreeRTOS_R52.mex` | `S32CT_GENERATED_DIR` | `~/nas/autoveh/apps/NXP-S32ZE/s32ct_generated/lwip_S32Z27X_FreeRTOS_R52` |

How to get them, step by step: see "Getting the NXP software" below. The
lab's copy, its checksums, an unpack script (`extract.sh`) and a headless
regeneration script for the configuration (`generate-s32ct.sh`) are in
`~/nas/autoveh/apps/NXP-S32ZE/` with a README.

The configuration no longer needs upstream's private
`autoware-safety-island-s32z2-config` repository: S32 Config Tools regenerates
it headless from NXP's stock example. The stock `.mex` is enough because the
island's FreeRTOS tick runs on the Arm generic timer and its UART9 console is
set up in the board code, so no PIT or UART component is generated. The
`s32ct_config` submodule stays an optional source.

## Getting the NXP software

Needs an NXP account; each package's licence is accepted per release by the
account holder, for their organisation.

1. Sign in at <https://www.nxp.com>, then **My NXP Account** > **Software
   Licensing and Support** > **Software accounts: View accounts**. This opens
   NXP's Flexera portal (`nxp.flexnetoperations.com`). (The "Automotive
   Software Package Manager" page builds Windows installers only.)
2. **RTD**: Product List > **Automotive SW - S32Z/E Standard Software** >
   **Automotive SW - S32Z/E - Real Time Drivers (RTD)** > **S32ZE Real Time
   Drivers Version 2.0.1** (2025-05-08; not the FS86, PF5030 or QLP01
   entries). Accept the licence, then download
   `SW32ZE_RTD_R21-11_2.0.1_D2505_DesignStudio_updatesite.zip` (plus its
   release notes, SCR and SBOM).
3. **FreeRTOS**: Product List > **Automotive SW - S32Z/E Reference Software**
   > **Automotive SW - S32Z/E - FreeRTOS** > **SW32ZE FreeRTOS 11.1.0 version
   4.0.0**. Download `SW32ZE_FreeRTOS_11.1.0_4.0.0_D2505_DesignStudio_updatesite.zip`.
4. **TCP/IP**: same Reference Software page > **Automotive SW - S32Z/E -
   TCP/IP Stack** > **SW32ZE_TCPIP_STACK_3.0.0_D2505**. Download
   `SW32ZE_TCPIP_STACK_3.0.0_D2505_DesignStudio_updatesite.zip`.
5. Each update-site zip is an Eclipse p2 repository; its payload is every
   `binary/com.nxp.*` entry, a plain zip holding `S32DS/software/PlatformSDK_S32ZE/...`.
   Unzip those payloads into one directory per package and point the
   variables above at them.
6. The configuration: install S32 Design Studio 3.6.10 (silent mode works
   without sudo), install the three update sites into it with the p2
   director, then run S32 Config Tools headless on
   `$LWIP_PATH/examples/S32Z270/lwip_S32Z27X_FreeRTOS_R52/lwip_S32Z27X_FreeRTOS_R52.mex`
   for the `Peripherals`, `Clocks` and `Pins` tools
   (`s32ds -nosplash -application com.nxp.swtools.framework.application
   -HeadlessTool <tool> -Load <mex> -ExportAll <dir>`). Assemble
   `{board,generate/include,generate/src}` as `S32CT_GENERATED_DIR`. The lab's
   `generate-s32ct.sh` does exactly this.

Never commit any of it, attach it to CI, a release or a container image, or
paste NXP source lines into a patch that goes public.

## Design

A workspace board package, reached through `NROS_EXTRA_BOARD_PATH`, as
nano-ros's "Add a board" guide describes:

```
actuation_module/board_packages/
  nros-board-asi-s32z270-rtd/
    nros-board.toml   descriptor: board `asi-s32z270-rtd`, freertos, lwip
    package.xml       the board announcement
    cmake/nano-ros-board-asi-s32z270-rtd.cmake   the C/C++ road
    config/           FreeRTOSConfig.h, lwipopts.h (island-written)
```

The CMake module refuses a configure without the four variables above,
naming the step that gets each. It builds the image from:

- the kernel: `$FREERTOS_PATH/Source` with the `GCC/ARM_CR52_GIC` port, and
  `port.c` patched at configure time into the build directory
  (`s32z2_board_glue/vendor_patched/port.c.patch`, the Thumb-resume fix);
- lwIP: `$LWIP_PATH/lwip` (2.2.1) with NXP's FreeRTOS `sys_arch.c`, and
  `eth_port.c` patched at configure time (`vendor_patched/eth_port.c.patch`);
- the RTD drivers the legacy lane compiled (Eth_43_NETC, EthSwt_43_NETC,
  EthIf, Mcu Clock_Ip, Port Siul2_Port_Ip, Uart Linflexd, Platform, BaseNXP),
  plus the generated configuration from `$S32CT_GENERATED_DIR`;
- NXP's startup and linker script from the FreeRTOS example, in place,
  with the legacy lane's link fixes (the `--wrap` list for the Thumb
  `core_utility.s` helpers, the INSERT fragments for heap, node stack,
  NETC descriptors and unwind tables, the `--defsym` aliases);
- the island's glue: `s32z2_board_glue` (strong `nros_board_register_netif` /
  `nros_board_poll_netif`, `lwip_bringup.c`, `ethif_shim.c`) and the board
  wall clock (`board_wall_clock.cpp`).

The source of truth for every workaround is the hardware-proven legacy lane,
upstream `main`'s `actuation_module/freertos_s32z2/CMakeLists.txt` (787 lines;
each workaround carries its reason there). The port keeps those reasons.

`[image.s32z2]` moves from `s32z270-freertos` (nano-ros's in-tree board,
link-only) to `asi-s32z270-rtd`. The link-only image stays as
`[image.s32z2-linkonly]` on `s32z270-freertos` so CI, which has no NXP
software, still links the S32Z2 controller.

## Steps

- B0. Get the NXP inputs and the configuration; document how. Done
  2026-12-10: the four inputs above, on the lab NAS, with README, checksums
  and scripts; S32 Design Studio 3.6.10 at
  `/mnt/mx500/aeon/nxp/S32DS.3.6.10` (newslab-175-26-server).
- B1. Scaffold the board package (`nros board new asi-s32z270-rtd
  --platform freertos --out-of-tree board_packages`). Done 2026-12-10.
- B2. Descriptor and CMake module: kernel, port patch, lwIP, linker and
  startup; `nros board info` / `nros check asi-s32z270-rtd` resolve it. Find
  out whether a CMake-road FreeRTOS image needs a board crate, and if it
  does, a minimal one on the family crate.
- B3. The RTD driver set, the generated configuration and
  `s32z2_board_glue` wired in; `S32_RTD_PATH` no longer stops
  `s32z2_board_glue` (its FATAL_ERROR goes).
- B4. `[image.s32z2]` on the new board links: `./build.sh --platform
  freertos-s32z2` with the variables set. Record text / data / bss, compare
  with the legacy lane's image.
- B5. CI keeps linking the S32Z2 controller without NXP software
  (`[image.s32z2-linkonly]`), and the docs (user guide, AGENTS.md) point at
  this phase for the hardware image.
- B6. Hardware: flash and boot on the X-S32Z27X-DC kit (needs a board on the
  bench): console, NETC link, DDS with Autoware, the SNTP wall clock.

## Answered (2026-12-10, nano-ros cffca7e61a)

- **No board crate needed on the CMake road.** `nros check asi-s32z270-rtd`
  accepts either road: a `board_crate` (the Rust road) or
  `cmake/nano-ros-board-asi-s32z270-rtd.cmake` (the C/C++ road). The island's
  images are C++, so the package ships only the CMake module. `nros build`
  passes it as `-DNROS_BOARD_MODULE=<file>`
  (`share/nano-ros/cmake/NanoRosBoardModule.cmake`), and the module reaches
  nano-ros's shared FreeRTOS glue through `NROS_SOURCE_DIR`.
- **nano-ros's FreeRTOS helpers take NXP's trees.**
  `nros_freertos_build_kernel` needs a kernel with upstream's
  `CMakeLists.txt`: NXP's `FreeRTOS/Source` has one, with
  `portable/GCC/ARM_CR52_GIC`, a vendor port the helper builds as
  `A_CUSTOM_PORT` (every `*.c` in the port directory). So the module copies the
  kernel into the build directory at configure time, applies
  `vendor_patched/port.c.patch` there, and points `FREERTOS_DIR` at the copy.
  `nros_freertos_build_lwip` needs `src/Filelists.cmake` and a contrib
  directory with `sys_arch.c`: NXP's `stacks/tcpip/lwip` (2.2.1) and
  `stacks/tcpip/code/ports/OS/FreeRTOS` match. NXP's `sys_arch.c` also needs
  `code/ports/osif/rtd` and `code/ports/platform/generic/gcc/setting` on its
  include path (the legacy lane's list).
- **Configuration headers.** nano-ros's S32Z board config
  (`FreeRTOSConfig.h` on `nros_freertos_family_config.h`, with
  `nrosconfigTASK_CREATE_FPU 1` for the NXP port's per-task FP context) and the
  S32 Config Tools output (its own `FreeRTOSConfig.h`, `lwipopts.h`) both
  name these headers. The board's `config/` directory must come first on the
  include path and decide; which generated settings it keeps (tick rate, heap,
  NETC buffer counts) is B2's first task, checked against the legacy lane's
  include order.
