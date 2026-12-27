<!--
SPDX-FileCopyrightText: Copyright 2026 NEWSLab NTU
SPDX-License-Identifier: Apache-2.0
-->

# Phase 16 - the island's own S32Z2 FreeRTOS board package

Status: branch `asi-s32z2-evb`, `asi-s32z2-board` rebased onto `nano-ros`
(pin nightly-2026-12-18, 9f7dfa6885) on 2026-12-18. B0-B5 done 2026-12-10:
`[image.s32z2]` builds and links on the island's board against the NXP
software. B6, the first boot, is under way on an S32Z280-400EVB (campaign
below).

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
private repository's `s32ct_config` submodule is gone (B3): its files were
generated from a modified `.mex` with other symbol names, which this board's
code does not use.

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

A workspace board package, reached through `NROS_EXTRA_BOARD_PATH` (build.sh
sets it), as nano-ros's "Add a board" guide describes:

```
actuation_module/board_packages/nros-board-asi-s32z270-rtd/
  nros-board.toml     descriptor: asi-s32z270-rtd, freertos, lwip, CMake road
  package.xml         the board announcement
  cmake/nano-ros-board-asi-s32z270-rtd.cmake   the whole build
  config/             FreeRTOSConfig.h, lwipopts.h, arch/cc.h
  c/                  board_entry.c   main() and the app task (UART console)
                      board_s32z2.c   clocks, pins, UART9, newlib, FreeRTOS hooks
                      s32z2_netif.c   strong nros_board_register_netif (NETC)
                      ethif_shim.c    EthIf callbacks -> eth_port.c
                      cp15_arm.S      ARM-mode CP15/GIC helpers, IRQ/undef vectors
                      operator_new.cpp  all allocation -> nros_platform_alloc
  ld/                 INSERT fragments for NXP's RAM linker script
  vendor_patched/     port.c.patch, eth_port.c.patch (our diffs only)
  docs/legacy-lane-bringup.md   the legacy lane's bench notes (wiring, debugger)
```

The CMake module refuses a configure without the four variables above,
naming this document. It builds:

- **kernel**: a copy of `$FREERTOS_PATH/Source` in the build tree with
  `port.c.patch` applied (the ARM-state solicited-resume CPSR fix), port
  `GCC/ARM_CR52_GIC` built by nano-ros's `nros_freertos_build_kernel` as a
  vendor port, `port.c` on its `_S32DS_FREERTOS_` branch;
- **lwIP**: NXP's `lwip/` 2.2.1 core with its bundled upstream
  `contrib/ports/freertos` `sys_arch.c` (`nros_freertos_build_lwip`'s
  default), not NXP's `code/ports/OS/FreeRTOS` one: nano-ros's socket use needs
  per-thread netconn semaphores (`LWIP_NETCONN_SEM_PER_THREAD`, nano-ros issue
  0906), which NXP's lacks;
- **BSP**, an OBJECT library (nothing names the vector table or the hook
  overrides, so an archive would drop them): NXP's startup code from the
  FreeRTOS R52 example, the RTD drivers the NETC path and the clocks need (Det,
  BaseNXP, Eth_43_NETC, EthSwt_43_NETC, Mcu `Clock_Ip*`, Port `Siul2_Port_Ip`,
  the default `SchM_*`), the generated configuration, `eth_port.c` patched,
  `generic_timer.c` (the tick), and the package's C;
- **entry**: `c/board_entry.c` with nano-ros's shared FreeRTOS glue
  (`network_glue.c`, task glue, sched tasks, the C runner), in the application
  target where the image's `NROS_APP_CONFIG` is visible.

The source of truth for every workaround is the hardware-proven legacy lane,
upstream `main`'s `actuation_module/freertos_s32z2/CMakeLists.txt`; each one
kept carries its reason in the module or the file it lives in.

`[image.s32z2]` is on `asi-s32z270-rtd`, with its static address in
`controller_bringup/freertos/net-s32z2.toml` (192.168.0.105, gateway .101: the
legacy bench network, unverified for this image). `[image.s32z2-linkonly]` is
the same controller on nano-ros's `s32z270-freertos`, which CI builds
(`build.sh --platform freertos-s32z2-linkonly`; the AN536 lane's phase 1c).

## Steps

- B0. Get the NXP inputs and the configuration; document how. Done
  2026-12-10: the four inputs above, on the lab NAS, with README, checksums
  and scripts; S32 Design Studio 3.6.10 at
  `/mnt/mx500/aeon/nxp/S32DS.3.6.10` (newslab-175-26-server).
- B1. Scaffold the board package (`nros board new asi-s32z270-rtd
  --platform freertos --out-of-tree board_packages`). Done 2026-12-10.
- B2. Descriptor and CMake module: kernel, port patch, lwIP, linker and
  startup. Done 2026-12-10.
- B3. The RTD driver set, the generated configuration and the NETC glue
  wired in. Done 2026-12-10: `src/s32z2_board_glue` is gone, its glue and
  patches moved into the board package, and the private `s32ct_config`
  submodule with it.
- B4. `[image.s32z2]` on the new board links. Done 2026-12-10:
  `./build.sh --platform freertos-s32z2` with the four variables set.
  `nros build` reports text 1,822,436 + data 192,492 + bss 3,661,816 B (the
  bss includes the 3 MiB heap_4 pool), 52.5 % of int_sram. Placement:
  code, constructors, unwind tables, the heap and nano-ros's executor arenas
  in int_sram (0x3210_0000, 7 MiB); `.sram_data` 166 KiB of the 512 KiB
  int_sram_dram; the NETC descriptor rings and buffers in the non-cacheable
  SRAM (0x3180_0000). For comparison, nano-ros's link-only board links the same
  controller at text 1,597,764 + data 21,400 + bss 1,192,060 B; the legacy
  lane's image was never built here (its private configuration is not
  available).
- B5. CI keeps linking the S32Z2 controller without NXP software
  (`[image.s32z2-linkonly]`, built in the AN536 job), and the docs point at
  this phase. Done 2026-12-10.
- B6. Hardware: load and boot on a kit. Planned on the X-S32Z27X-DC kit;
  the lab's board is an S32Z280-400EVB. See "First boot" and "Campaign:
  S32Z280-400EVB" below.

## What B2-B4 found

- **No board crate on the CMake road.** `nros check` accepts a
  `cmake_module` alone. But an out-of-tree board must state its Rust triple
  and the Cortex-R52 C flags in `cargo_config`: nano-ros's Rust crates compile
  C through cc-rs, and an in-tree board gets those flags from its SDK-index
  row (`arch = "cortex-r52"`), which an out-of-tree board does not have.
  Without them cc-rs fails with "-mfloat-abi=hard: selected architecture lacks
  an FPU".
- **The tick clock is 40 MHz, not 800 MHz.** NXP's port computes the tick from
  `configCPU_CLOCK_HZ` as the generic timer's counter frequency (the 40 MHz
  FXOSC system counter). nano-ros's in-tree S32Z board states 800 MHz there;
  this board states 40 MHz, as NXP's configuration does.
- **Interrupt priorities are NXP's.** `config/FreeRTOSConfig.h` takes nano-ros's
  family configuration and replaces the priority macros with the port's
  (lowest 0x0F, max syscall 1, 5 priority bits) and puts the heap in
  `.freertos_heap` (`configAPPLICATION_ALLOCATED_HEAP 1`).
- **No semihosting.** nano-ros's `freertos_c_entry.c` and `freertos_hooks.c`
  print through ARM semihosting, an SVC into the kernel on a kit with no
  debugger attached. The board compiles neither: `c/board_entry.c` is that
  entry's boot sequence over the UART, and `c/board_s32z2.c` defines the hooks
  and `nros_board_freertos_console_write`. The image has no `svc #0x123456`.
- **The UART is a 40-line driver of our own.** NXP's lwIP example has no UART
  component, so the generated configuration has no `Linflexd_Uart_Ip`
  structure; LINFLEXD9 is programmed directly (115200 8N1 from the 48 MHz
  LIN9 clock the generated clock configuration gates on). Its TX pad
  (SIUL2_5 PORT150 ALT1) is set by hand, as on the legacy lane.
- **The S32 Design Studio wizard headers.** `Siul2_Port_Ip_Defines.h` is not
  in S32 Config Tools' output; S32DS's project wizard copies it from the RTD's
  `BaseNXP/wizard_data/S32Z2XX`, which the module puts last on the include path.
- **NXP's script places no `.init_array` and no unwind tables.**
  `ld/init_array.ld` and `ld/unwind.ld` place them (the Cyclone type-support
  registrations are constructors; with the index placed, C++ exceptions
  unwind, which the legacy lane's discard did not allow).
- **nano-ros's executor arenas do not fit int_sram_dram.** ~800 KiB of
  `.bss` (`__nros_sched_task_executor_storage`, `EXECUTOR_BACKING`) against
  512 KiB. `ld/bss_in_sram.ld` moves nano-ros's Rust library `.bss`, the
  generated entry's and the newlib heap into int_sram, as loaded zeros, and
  `main()` clears the range again (NXP's zero table cannot be extended).
- **ld crashes on the debug sections.** binutils' ld segfaults linking this
  image with DWARF (the RelWithDebInfo profile), as the legacy lane found; the
  board links with `--strip-debug`. Symbols and the map file remain.
- **C at -O0.** The kernel, lwIP and the BSP build at `ASI_S32Z2_C_OPT`
  (default `-O0`), the legacy lane's hardware finding. nano-ros's own C and
  the controller keep the profile's `-O2`. On the legacy lane, mixing -O0 and
  -O2 *within C++* broke DDS at boot; here all C++ is at one level.

## First boot (B6)

What the bench needs:

- the X-S32Z27X-DC kit, powered (8-36 V on J2), J7 Ethernet 0 on the bench
  LAN, the J11 USB-C console (`/dev/ttyUSB0`, 115200 8N1);
- a debug probe on J6 JTAG that can load an ELF into the RTU0 R52's RAM: NXP's
  S32 Debug Probe with S32 Design Studio's debugger (`s32dbg`; the lab's S32DS
  install has no debugger component yet: install it from the IDE's update
  sites), or a Lauterbach TRACE32 (NXP's example ships `debug_t32/` scripts).
  The image is linked for RAM (`linker_ram_r52.ld`) and entered at
  `Reset_Handler`; booting from flash is later work.

What to look for on the console, in order:

1. `asi-s32z270-rtd: S32Z270 RTU0 R52, FreeRTOS + nano-ros`, then the I/D-cache
   lines (both `on`). Nothing at all: the UART pad, the LIN9 clock or the baud
   divisor (`c/board_s32z2.c`).
2. `asi-s32z270-rtd: initialising NETC...`, the RX clock line `switched`, and
   `NETC up, static IP 192.168.0.105`. A hang before it: the tick (no
   scheduler progress) or the NETC init.
3. `asi-s32z270-rtd: network ready`, then the controller's own lines
   (`Controller Node Started`, `Actuation Safety Island is Live`).
4. From the bench host: ping 192.168.0.105; then DDS with Autoware on domain 2
   and the SNTP verdict line (`nros: wall clock from board`).

Things to suspect first, all untested on silicon: the tick rate (a 1 s
`vTaskDelay` that takes 20 s means `configCPU_CLOCK_HZ`), the interrupt
priorities, the int_sram `.bss` move, and the network file's addresses.

Also suspect the tasks that lwIP creates. nano-ros creates its own tasks with
`xTaskCreateFpu` (`nrosconfigTASK_CREATE_FPU`), as the NXP ARM_CR52_GIC port's
lazy FPU switch requires. lwIP's contrib `sys_thread_new` calls plain
`xTaskCreate`, so `ethif_poll_thread` (eth_port.c) and the island's `asi_sntp`
task (board_wall_clock.cpp) run with no FPU context. If either uses VFP/NEON,
including compiler-emitted code, expect an undefined-instruction fault or FP
state corrupted across switches once SNTP or the RX path runs. If that
happens, map lwIP's task creation to `xTaskCreateFpu` in the board.

## Campaign: S32Z280-400EVB (B6)

The lab has an S32Z280-400EVB (plus an S32K389EVB-Q437 and an S32 Debug
Probe), not the X-S32Z27X-DC kit this phase planned on. The first boot loads
the image into RAM over JTAG and runs it: nothing is written to the board's
flash until E6, which needs the user's go-ahead.

- E0. Probe and JTAG. Done 2026-12-18. The probe's USB network link is up
  (`scripts/s32-debug-probe-usb-net.sh`; probe 169.254.156.94). The S32
  Debugger's gta and CCS servers come from the S32 Design Studio 3.6.0
  S32Z/E development package (S32DS 3.6.10 lacks them); gdb is S32DS 3.6.10's
  `arm-none-eabi-gdb-py`. `scripts/s32-jtag-read-id.sh` attaches to the SoC
  context and reads SIUL2 MIDR1 `0x4D0E0010` (part number field 270, major 1,
  minor 0), MIDR2 `0x50EA0000`.
- E1. Board facts. From NXP's user guide UG10272 Rev. 1.0 (lab NAS,
  `NXP-S32ZE/docs/`; schematics SCH-89955 and SCH-54935 not yet read). The
  EVB is a daughtercard (S32Z280-400EVB) on the S32X-MB motherboard.
  - Console: "LIN9 ... dedicated to the daughtercard USB-UART" (section 3.5),
    LIN9 TX on GPIO[150], RX on GPIO[151]: the board package's LINFLEXD9 and
    PORT150 already. The motherboard's own USB/UART is J63 (4.4). Not yet
    connected to the host.
  - Ethernet: two 1 Gbit/s RGMII PHYs on the daughtercard, U12 on ETH0 and U58
    on ETH1 (3.10, 4.6); the board package drives NETC ETH0 over RGMII. PHY
    part and MDIO address: in the schematic.
  - Clock: 40 MHz crystal by default (3.3.1.1), as the board states.
  - JTAG: J129 on the daughtercard, 20-pin 2.54 mm (3.11.2).
  - Boot: BOOTMOD jumpers J124/J125 and four banks of RCON switches; the
    defaults boot from QSPI flash "and allow for debug connection" (3.4).
    Serial boot (UART on LIN9, or CAN): J124 2-3, J125 1-2 (2.2). A RAM load
    over JTAG needs no change to either.
  - Power: 12 V supply, switch SW1 (getting-started guide).
- E2. Silicon revision. Open: map MIDR1 major 1 / minor 0 to the silicon
  revision with the S32Z2 reference manual, and decide the RTD processor
  (`S32Z270` as NXP's lwIP example states, or `S32Z280`; RTD 2.0.1 has both,
  each with the `S32Z2XX_400BGA` package the example already uses).
- E3. The rebased branch builds `[image.s32z2]` against the NXP trees at
  the current pin. Done 2026-12-18: text 1,846,848 + data 192,476 + bss
  3,661,808 B, 52.5 % of int_sram, as on 2026-12-10.
- E4. Console without a cable (the user was off-site): the board's console
  also writes every byte to `asi_console_log`, a 16 KiB ring in non-cacheable
  SRAM (`c/board_s32z2.c`); `scripts/s32-console-log.sh` reads it over JTAG
  while the core runs. `scripts/s32-ram-run.sh` loads and starts an image the
  way S32 Design Studio does (NXP's `s32z2e2_generic_bareboard`: SoC reset,
  RTU0 partition 0 up, R52_0_0 released and halted, then `load`, PC =
  `Reset_Handler`, detach). The image's own first lines (banner, caches, tick)
  replace the separate smoke image planned here. Done 2026-12-18.
- E5. The controller in RAM. First boot 2026-12-18: 2,055,908 B loaded at
  129 KB/s (23 s). Console: banner, I- and D-cache on, `NETC up, static IP
  192.168.0.105` with the ETH0 RX clock `switched`, `network ready`; no
  wall-clock source answered (no SNTP server; 6 s settle); `Controller Node
  Started` at 8.193 s and `Actuation Safety Island is Live` at 8.198 s, 14
  tasks; then timer-overrun and release-jitter warnings (spin 72 ms against
  30 ms declared) and `lwIP ASSERT: pbuf_free: p->ref > 0`, where it stops.
  Backtrace (attach without reset): `tcpip_thread` -> `tcpip_thread_handle_msg`
  -> `pbuf_free_int` -> `pbuf_free`: a TX pbuf released by
  `Tcpip_TxConfirmation` (`pbuf_free_callback`, the poll-mode in-flight queue)
  after its count had already reached 0, despite patches #5 and #8.
  Root cause, found with an opt-in trace (`ASI_S32Z2_PBUF_TRACE`,
  `c/pbuf_trace.c`): not the pbuf path. Every caller freed once; the in-flight
  pbuf's header was overwritten. NXP's ARM_CR52_GIC port keeps each task's FPU
  context pointer in FreeRTOS TLS slot 0, and lwIP's FreeRTOS `sys_arch.c`
  keeps the per-thread netconn semaphore (`LWIP_NETCONN_SEM_PER_THREAD`, on in
  nano-ros's FreeRTOS family) in slot 0 too, with one slot configured. The
  lazy FPU switch saved VFP/NEON registers into lwIP's semaphore memory, and
  tasks without an FPU context used lwIP's semaphore as their save area. Fix
  (board side): two TLS slots, lwIP's netconn semaphore in slot 1
  (`c/lwip_netconn_sem_tls.c`, linker-wrapped, allocated from the FreeRTOS
  heap because nano-ros calls `lwip_socket_thread_init()` before
  `tcpip_init()`), and every `xTaskCreate` routed through `xTaskCreateFpu`
  (`c/fpu_tasks.c`, `ASI_S32Z2_ALL_TASKS_FPU`, on by default: without it the
  port's FPU trap aborts on a task with no context). Result, 2026-12-18: the
  controller runs past 65 s, cycling "Control is skipped since input data is
  not ready" (no Autoware attached), no assert. Open: network to the host
  (ping 192.168.0.105), DDS with Autoware on domain 2, the start-up timer
  overrun and spin jitter (69 ms against 30 ms declared, first spin only).
  Since nano-ros nightly-2026-12-20 the FreeRTOS family carries the slot
  move itself (two TLS slots, lwIP's netconn semaphore in slot 1, and
  `lwip_socket_thread_init()` after `tcpip_init()`; nano-ros GitHub #7104 and
  #7105), so `c/lwip_netconn_sem_tls.c`, its three linker wraps and the
  board's own TLS count are gone; `c/fpu_tasks.c` stays for the tasks that
  NXP's and the island's code create with plain `xTaskCreate`. Checked
  2026-12-21 by a RAM run over JTAG: console, NETC up, SNTP, 14 tasks, ping,
  and the island's topics seen from the host on domain 2; no lwIP assert.
- E6. Boot from flash (QSPI). User go-ahead 2026-12-19. Done 2026-12-25:
  after a 12 V power cycle, with no debugger attached, the island booted
  from QSPI0 (NETC up at 192.168.0.105, "Actuation Safety Island is Live",
  ping answered).
  - Flash: QSPI0 HyperFlash S26HS512, 64 MiB, 256 KiB sectors. Before the
    first write the whole part was read back over JTAG and kept outside the
    repository (/mnt/mx500/aeon/s32z-qspi-backup/qspi0-orig-64M.bin, sha256
    ef86418f...): erased except 1 KiB at 0xFF0000, which the island blob
    (0 to 5.7 MB) does not touch.
  - `scripts/s32-qspi.sh dump|write`: the S32 Debugger's flash programmer
    over JTAG, no jumper change. NXP's board init for flash, then gta's
    `monitor flash` commands (NXP's `fl_*` gdb commands need Python C modules
    the S32DS gdb lacks). `write` erases, programs, reads back and compares;
    5.7 MB take 3 min 20 s.
  - `scripts/s32-qspi-image.py <elf> <out>`: the BootROM blob. IVT at 0,
    boot configuration word 0x1 (boot target R52_0), application boot image
    header at 0x1000, code at 0x1040, which the BootROM copies to RTU0 code
    RAM (0x32100000 to 0x327FFFFF, at most 7 MiB). The entry pointer is the
    RAM start, where the BootROM releases R52_0 in Thumb state (HYP mode):
    the image's first word is replaced by a Thumb B.W to a stub past the
    image. The stub, as NXP's startup.s for an R52_0 QSPI boot (NXP
    Community, "Guidance for IVT Flash Image Creation for R52_0_0 Core"),
    enables the LLPP, disables R52_0's watchdog (RTU0.SWT_0) and
    ECC-initialises RTU0's data RAM banks D0..D2 through their SRAM
    controllers (RAMIAS/RAMIAE the bank's start and end, RAMCR 0x101, wait
    for RAMSR.IDONE), then copies the island's
    DRAM (0x31780000) and non-cacheable SRAM (0x31800000) initialised data
    into place, restores the first word and branches to Reset_Handler. The
    running image is unchanged from the JTAG one.
  - Board settings for flash boot (UG10272; read back over JTAG from the
    BootROM's latched BOOT_CFG, BMR1 at 0x42280000, whose bytes are in
    reverse order: [31:24] = SW4 = BOOT_CFG[7:0], then SW5, SW6, SW7):
    J124 1-2 and J125 2-3 (parallel RCON boot; BMR2 BOOTMODE 00); the RCON
    DIP switches as UG10272 Figure 22 (SW4 {3}, SW5 {4,5}, SW6 {4,7}, SW7
    {5,6,8} ON; BMR1 = 0x041848B0: HyperFlash, CAS 3, differential clock);
    J247 and J248 at 2-4, their default, where the RCON/LIN multiplexers
    follow SOFT_RESET (RCON lines at reset, LIN9 console after). At 1-2 the
    LIN transceivers corrupted RCON bits (one read 0x141048B0, an invalid
    flash type). The board had arrived with SW4 switch 4 also ON (Octal
    flash) and J247/J248 at 1-2.
  - 2026-12-23 on site: NXP's S32 Flash Tool example blob (M33 boot target,
    IVT word 0x0) was copied by the BootROM to SMU SRAM 0x25000000 after a
    power cycle: the flash path works. No R52 blob started. Checked with
    NXP's IVT tool run headless (S32DS 3.6.10, `-HeadlessTool IVT -Load
    <mex> -ExportBlob <dir>`, boot target R52_0): its boot configuration
    word is 0x1, the packer had written 0x2. Fixed (8911065) together with
    the entry pointer and the D0..D2 init above, written and verified, not
    yet power-cycled. A reset from the probe (RESET_B, or an MC_ME
    destructive-reset request) did not re-run the BootROM's flash boot, so
    each test needs a power cycle (unplug P1, or the slide switch by
    12V_IN). SW8 POR RESET and SW9 SOFT RESET were only tried with the old
    0x2 blob.
  - 2026-12-24/25: with boot configuration 0x1 the chip looked hung after a
    power cycle (no console; a plain JTAG attach gave "CCS: Bus error").
    The attach only lacked the S32 Debugger's debug enable: with its
    `_enable_debug` step (no reset) the SoC read back fine. RTU0 was
    clocked, R52_0 out of reset with MC_ME_PRTN1_CORE0_ADDR 0x32100000,
    the image copied, and none of the stub's writes done. Halting R52_0
    showed PC 0x32100004, CPSR 0x1FA (HYP, T set): the core starts in
    Thumb, read the A32 branch as `movs r0, #0xbf` and fell into the RTD
    startup's `_core_loop` at 0x32100000. With a Thumb B.W entry the
    island boots. (The S32 Debugger's own D0..D2 init sequence, with
    RAMMAXA and offset limits, was swapped for NXP's startup.s one at the
    same time.) NXP Community reports R52 flash boots on the EVB that start
    only on some power-ons; pressing reset helped there.
- E7. Network stall under DDS discovery. Seen on the RAM-run island: a host
  starting DDS discovery (`ros2 topic list` on domain 2) made the board deaf
  (no ARP, ping dead) while the island ran on, at once or after a few
  rounds. A stress script (repeated discovery, ping after each round) and an
  opt-in register print (`ASI_S32Z2_NETC_DIAG`: SI0 ring indices, the
  switch port's MAC counters, the discard counters; the probe cannot read
  NETC) separated five causes, all fixed 2026-12-24:
  - RX zero-copy: each frame stayed in one of the 16 NETC buffers until
    lwIP freed it, and CycloneDDS's socket backlogs held all of them. Frames
    are now copied into a pool pbuf (eth_port.c patch #9).
  - Broadcast filtered: SI0's multicast hash filter was empty, so the ENETC
    port discarded broadcasts (PRXDCRR0 SIFDR) and ARP requests never
    arrived. `c/s32z2_netif.c` opens the filter (PSIMMHFR0/1 all ones).
  - RX descriptors lost: with external RX buffers the driver consumes a
    frame with an error or an unknown host reason without indicating it,
    and never re-arms its descriptor; the ring ran dry. The poll thread now
    re-arms one descriptor per consumed one, with the slot's own buffer
    (patch #9). The driver's own release after reception cannot replace
    this: for those frames it re-provides a stale or NULL pointer.
  - TX queue race: `Eth_TxConfirmation` (poll thread) and
    `Eth_43_NETC_SendFrame` (tcpip context, higher priority) edit the
    driver's transmission queue without a lock; a send that preempted a
    dequeue lost its entry, the driver kept the descriptor locked, and every
    later send was refused as busy. Confirmation now runs under the same
    `sys_arch_protect` as the send, and the in-flight pbufs are freed after
    it (patch #10).
  - Build: the staged NXP copies kept their original times, so a re-staged
    header or patch did not rebuild its objects. Patch files are configure
    dependencies and every staged file is re-dated. The NETC descriptors
    and driver state (`ld/netc_bd_no_cacheable.ld`) are outside NXP's zero
    table and are cleared in `main()`.
  Result: 40 discovery rounds in a row, the island's topics seen each round,
  ping 4/4; before, the board went deaf by round 1 to 19. Tested with EEE
  off on the host adapter (it was ruled out as a cause along the way).
- E8. Closed loop with Autoware, and the control cycle on silicon
  (2026-12-24, RAM run). `scripts/run-s32z2-demo.sh` starts Autoware 2.0.0's
  planning simulator and the domain bridge (Autoware's domain 1 on lo, the
  island's domain 2 on the board cable; `demo/docker-compose.board.yaml`),
  drives a mission and runs `scripts/island-timing-probe.py` on domain 2,
  which reads the solve times the island publishes on
  `.../debug/processing_time_ms`.
  - Stack overflow: the first trajectory crashed the board (console and
    network silent, the core in Undefined mode with the PC in `ucHeap`).
    The app task's stack had no free byte left of 64 KiB; the idle
    controller peaks at 12.6 KiB, with Autoware traffic at 187 KiB.
    `[image.s32z2]` now states `knobs.memory.app_stack_bytes = 262144`.
  - Control cycle at 800 MHz (RTU0 core clock checked: CGM MUX_0 on
    COREPLL_DFS0), solve times from the island itself:

    | horizon N | period | MPC (lateral) p50 | PID p50 | samples |
    |---|---|---|---|---|
    | 50 | 30 ms | 161 ms | 15 ms | 2 |
    | 50 | 250 ms | 165 ms (162-169) | 15 ms (15-22) | 15 |
    | 15 | 100 ms | 113 ms | 16 ms | 5 |

    Upstream's legacy S32Z lane reported the same order (~150-170 ms per
    cycle, commit a76b63f). This answers the question phase 7 deferred to
    silicon: the controller does not meet 30 ms on this core, and the
    horizon is not the lever. On the FVP N=15 was ~5x cheaper than N=50;
    here it is 1.46x: about 108 ms of the cycle does not depend on N, and
    PID's 15 ms does not either. The cost is in the work both controllers
    share before the solve (trajectory resampling, interpolation, nearest
    point search), not in the QP.
  - The floor, profiled (a temporary build reading the R52's PMU cycle
    counter around each stage of Autoware's own profile points; not
    committed). One cycle with a 152-point trajectory, N = 50:

    | stage | 0.1 m resample | 0.5 m resample |
    |---|---|---|
    | `setReferenceTrajectory` (resample, smooth, curvature; every cycle) | 64.6 ms | 25 ms |
    | velocity filter | 17.8 ms | 3.7 ms |
    | `getData` (nearest point, errors) | 11.2 ms | 2.4 ms |
    | reference resample at the horizon's times | 13.4 ms | 3.6 ms |
    | prediction matrices | ~20 ms | ~22 ms |
    | cost build 26.6 ms + QP solve 4.0 ms | 42 ms | 42 ms |
    | lateral total | ~185 ms | ~115 ms |
    | PID | 15.6 ms | 7-16 ms |

    The QP is 4 ms. The path work scales with the trajectory's resampled
    length, so the 0.5 m resample (and 3-point curvature smoothing, to keep
    the same 1.5 m smoothing window) took the cycle from ~200 ms to
    ~130 ms; the matrices and the dense cost build (~65 ms) depend on N
    only.
  - Why the loop stopped: a timer that overruns. Every cycle took longer
    than the 30 ms period, so the executor found the timer due again as
    soon as it returned and ran it back to back, and the odometry
    subscription was not serviced in between; after 2-3 cycles (0.44-0.49
    s) the island latched SI_STOP on stale odometry (correctly). Raising the
    network tasks above the control task and lwIP's queues (pbuf pool 96,
    mailboxes 96/64) changed nothing, so neither is committed. The cycle
    has to fit in the period.
  - The S32Z image's control period and path: `[image.s32z2]` binds the
    launch args `ctrl_period = 0.25` (4 Hz) and `traj_resample_dist =
    0.5`, `curvature_smoothing_num_traj = curvature_smoothing_num_ref_steer
    = 3`; every other image keeps stock Autoware's 0.03 s and 0.1 m / 15 /
    15. The contract derives the control timer's rate from `ctrl_period`
    (`rate: 1 / $(var ctrl_period) s`; the generated entry's spin period is
    250 ms). `ctrl_period` has a declaration default (0.03): the images
    disagree on it, and nano-ros's metadata probe constructs the node with
    disagreeing keys at their declaration defaults, where 0 s fails the
    probe (nano-ros issue 2901); the census for the image is taken from
    `[image.linux-s32z2]`.
  - Closed loop: done (2026-12-24, RAM run). The planning-simulator
    mission drove from rest to 1.9 m/s and arrived at the goal (route state
    3) under the board's MPC + PID; no SI_STOP while driving. Over 120 s:

    | | p50 | p99 | max |
    |---|---|---|---|
    | MPC (lateral) | 69 ms | 98 ms | 98 ms |
    | PID | 7 ms | 16 ms | 22 ms |
    | MPC + PID | 76 ms | 113 ms | 116 ms |
    | control_cmd period | 250 ms | 286 ms | 345 ms |

    `ros2 topic hz` on Autoware's side of the bridge: 4.000 Hz, 247-253 ms.
  - Toward 30 ms (about 4x): skip `setReferenceTrajectory` when the
    trajectory has not changed (no behaviour change; 6-25 ms most cycles),
    exploit the structure of the cost build, or a shorter horizon.
- E9. Memory sizing on silicon (2026-12-24, RAM run). Peaks read over the
  probe after the closed-loop mission (non-halting reads of heap_4's
  `xMinimumEverFreeBytesRemaining`, newlib's `__malloc_max_sbrked_mem`,
  and the app task's 0xa5 stack fill). nano-ros's own peak line prints
  ~15 s after boot, before Autoware sends anything, so it reads the idle
  controller (12.9 KiB stack, ~0.9-1.1 MB heap).
  - Why the stack peaked at 187 KiB: Eigen puts a product's blocking
    buffers on the stack up to `EIGEN_STACK_ALLOCATION_LIMIT`, 128 KiB by
    default, and the MPC's N = 50 products reach it (the deepest frames
    were `gebp_kernel` under `general_matrix_matrix_product`). The eigen
    package now defines the limit as 16 KiB on `Eigen3::Eigen`, for every
    target; larger buffers go to the heap. MPC p50 69 -> 71 ms.
  - The executor arena: the trajectory subscription holds three buffers
    of `subscription_buffer_bytes` (64 KiB). At 32 KiB (370 points; the
    largest trajectory seen is 13.4 KiB, 152 points; the other images take
    16 KiB) the arena is 199,132 B, of which nano-ros reports 90,752
    claimed at first spin in SI mode. It stays derived: a VP-mode boot adds
    the two VisionPilot subscriptions, which this run did not create.
  - The heap knob had not reached the board's `ucHeap`: nano-ros puts
    `NROS_FREERTOS_HEAP_KB` on `freertos_config`, which heap_4 compiled
    with but `c/board_s32z2.c` did not, so a smaller heap would have been
    a mismatch (heap_4 managing less than the array) and a larger one an
    overrun. The board's objects now link `freertos_config`.

    | | before | after | peak after a drive |
    |---|---|---|---|
    | app task stack | 256 KiB | 64 KiB | 25.9 KiB (was 187 KiB) |
    | heap_4 (incl. the app stack) | 3 MiB | 2.25 MiB | 1.62 MB |
    | newlib heap | 64 KiB | 16 KiB | 5.4 KiB |
    | executor storage (arena + parameter store) | 402,792 B | 304,488 B | arena 90,752 of 199,132 B |
    | image in RAM (`size -A` total) | 5.73 MB | 4.79 MB | |

    Closed loop unchanged: the mission arrives, MPC + PID p50 79 ms,
    max 116 ms, no SI_STOP while driving.
- E10. One heap behind nano-ros's funnel (2026-12-25, RAM run). C++
  `new`/`delete`, the C malloc family and newlib's reentrant `_malloc_r`
  family (stdio buffers, float formatting, reent cleanup, which bypass
  `malloc`) now all call `nros_platform_alloc` / `nros_platform_dealloc`,
  the funnel nano-ros, Cyclone DDS and lwIP already use. libc's allocator
  objects drop out of the link; `_sbrk` refuses and is garbage-collected
  (nothing references it), and the 16 KiB newlib heap is gone:
  `.bss_int_sram` 346 -> 330 KB. Whatever allocator nano-ros puts behind
  the FreeRTOS funnel now serves the whole image.
  - Measured: heap_4 high-water 1,637,392 B of 2,359,296 (was 1,616,928
    plus newlib's 5,424 on its own heap); app stack 26.0 KiB. A/B on the
    same day, same sim: MPC p50 77 ms (funnel) vs 81 ms (before), both
    ARRIVED; the difference is run-to-run noise.
  - Real-time property: the funnel is O(1) TLSF (rlsf) on Zephyr and
    bare metal but heap_4 (first-fit, O(free blocks), scheduler suspended)
    on FreeRTOS: nano-ros-project/nano-ros#7706. Fragmentation stays
    unbounded with ROS 2-ported packages mixing 8 B to 285 KiB blocks in
    one arena: #7707 (per-size-class arenas). Allocating only at start-up
    is not a general rule for ported packages; it remains an opt-in check
    for chosen callbacks.
- E11. Optimisation level on silicon (2026-12-26, RAM runs, closed loop
  with Autoware 2.0.0's planning simulator each time). The kernel, port and
  BSP were at -O0 because the legacy lane lost RX at -O1 and hung at -O2.
  - Everything at -O2: boots, pings, then dies once DDS traffic flows
    (~48 s): a prefetch abort to 0x0 in Thumb SVC mode with
    `tcpip_thread` blocked in `xQueueReceive`, or a data abort in memcpy
    with a return address in the heap, i.e. memory corruption.
  - Bisected by component and by lwIP directory: port.c at -O0, kernel +
    port at -O0, lwIP's `api/` at -O0 and lwIP's `core/` at -O0 each still
    fail; lwIP wholly at -O0 passes. Interim ship: kernel, port and BSP at
    -O2 with lwIP at -O0 (d5f272b).
  - Root cause (found with a task-switch log in non-cacheable RAM, read over
    JTAG): NXP's `xTaskCreateFpu` creates the task and only then sets its
    FPU save-area pointer (TLS slot 0) from the task's *current*
    `pxTopOfStack`. A task that gets to run before that (it preempts its
    creator inside `xTaskCreate`) gets a pointer into its own live stack:
    measured, `tcpip_thread`'s slot 0 was 0x30 bytes below where `app`'s and
    `ethif_poll_thread`'s sit relative to their TCBs (`poll`'s was off too). Every lazy
    FPU save (D0-D31, FPSCR, FPEXC: 272 bytes) then overwrote its outermost
    frames. lwIP at -O0 never touched the FPU; at -O2 GCC emits NEON in
    lwIP, so `tcpip_thread` started trapping and corrupting itself.
  - Fix: `c/fpu_create_atomic.c` wraps `xTaskCreateFpu` /
    `xTaskCreateStaticFpu` and suspends the scheduler until slot 0 is set.
    Both `ASI_S32Z2_C_OPT` and `ASI_S32Z2_LWIP_C_OPT` now default to -O2.
    Three closed loops with everything at -O2 arrived; MPC + PID p50
    67 ms (77 ms at -O0), max 104 ms.
  - nano-ros fixed its own task creation (#7867, in nros-nightly-2026-12-27):
    sched and level tasks, the task glue and lwIP's `sys_thread_new` (the
    island's SNTP task) now create with the scheduler suspended. The island's
    wrap shrank to what nano-ros does not create: `c/fpu_tasks.c`'s
    `xTaskCreate` route (Cyclone DDS's `ddsrt_thread_create`, the board's
    diagnostic tasks) suspends the scheduler itself, and the link-wide
    `xTaskCreateFpu` wrap and `c/fpu_create_atomic.c` are gone. The FreeRTOS
    timer task is created static before the scheduler starts and needs neither.
  - The kernel-only timing suite at -O2: release 2, scheduling 3,
    context switch 4, tick handler 3, interrupt 4 us (nano-ros #7830).
- E12. NETC interrupts wake the RX thread (2026-12-26, RAM runs). eth_port.c's
  poll thread swept the ring and slept 1 ms (`OsIf_TimeDelay(1)`), at
  priority 1; the note "no RX MSI-X to the R52 GIC" was wrong. The S32CT
  configuration already routes the NETC's RX and TX MSI-X writes to RTU0
  MRU0 mailboxes (`Mru_Ip_Cfg.c`), and the IP driver programs the SI's MSI-X
  table and ring interrupt enables at init whatever `ETH_43_NETC_RX_IRQ`
  says; only the MRU was never initialised. Now (`ASI_S32Z2_NETC_IRQ`, on):
  `Mru_Ip_Init` plus `RTU_MRU0_INT0` at GIC priority 2; the RX ring
  callback and the (wrapped) TX callback only notify the poll thread, which
  waits on the notification with a 10 ms fallback, so receive, re-arm and
  TX confirmation stay in task context under eth_port.c's locking. NXP's
  own IRQ path was not taken: it calls `netif->input` from the ISR and goes
  back to the zero-copy pbufs 7be33fa removed.
  - Idle ping RTT 0.9 ms -> 0.3-0.5 ms (200 pings, no loss). Three closed
    loops arrived; MPC + PID p50 70-72 ms (67-68 with the 1 ms poll: the
    per-frame interrupt costs a little; coalescing is a follow-up).
  - Seen: right after a run a ping took 65 ms, about one MPC solve: the
    RX thread (priority 1) waits behind the control task (priority 7).
    Priorities, not the wake-up, bound that.
  - Tuned (2026-12-27), with counters (`ASI_S32Z2_NETC_STATS` prints them):
    the MRU interrupt runs ~200/s in a closed loop at ~5 us each (0.1% CPU),
    so no coalescing; MPC p50 59-63 ms against 63 with the 1 ms poll (the
    70-72 above was run-to-run spread). The fallback wake went 10 -> 100 ms:
    it had fired ~60/s, now almost never (347 in three runs).
  - The RX thread stays at NXP's priority 1, BELOW its consumers. At
    nano-ros's transport `rx_priority` (4, equal to tcpip_thread) it drained
    bursts ahead of lwIP (TCPIP_MBOX_SIZE 16, PBUF_POOL_SIZE 24), trajectory
    fragments were lost and SI_STOP latched within 50 s, 3 of 3 runs.
    nano-ros assigns no priority to a driver thread; filed as #7902 (a
    producer band "below its transport consumers"), reason beside the
    setting in lwipopts.h.
- E13. Executor timing probe (2026-12-27, nros-nightly-2026-12-27, RAM runs).
  `ASI_S32Z2_TIMING_PROBE` (off) with
  `-DNROS_EXTRA_CPP_FEATURES=pass-timing-probe` gives nano-ros's
  pass-timing probe the raw 32-bit PMCCNTR at 800 MHz (`c/timing_probe.c`)
  and prints its `NROS_TIMING_V1` table every 60 s, each followed by the app
  task's stack peak and the heap's. Over three closed loops (135500 passes):
  monitor check 252-5700 cycles (0.3-7.1 us), end-of-pass chores at 8 of 11
  entries 3906-14396 cycles (4.9-18 us), `counter_bits 32`, `wrap_safe 1`.
  Peaks over a whole drive: app task stack 26260 of 65536 bytes (the 30 s
  line says 13284: the drive had not started), heap 1528144 of 2359808.
  - Open: 2 of 9 closed loops on the probe image latched SI_STOP
    ("trajectory arrived 1.0 s ago") 2-5 s into the third run; 0 of 12
    without the probe, and the same image later passed 3 of 3. MRU interrupts
    stayed at ~184/s (no storm). Not reproduced on demand; watched on the
    next pin.
- E14. The generic timer's frequency (2026-12-27, nano-ros #7983). From
  nros-nightly-2026-12-27.2 nano-ros's ARMv8-R platform clock reads CNTPCT at
  CNTFRQ, but nothing in NXP's startup writes CNTFRQ, so it read 0 and the
  clock fell back to the 1 ms tick. The timer counts the 40 MHz system counter
  divided by RTU_GPR CFG_CNTDV + 1 (4 at reset: 8 MHz; NXP's generic_timer.c
  computes its tick the same way). CNTFRQ is writable only at EL2, and
  CFG_CNTDV data-aborts when read at EL2 (single-stepped over JTAG), so
  `c/cntfrq_reset.S` is the image's Reset_Handler and writes the reset value,
  8 MHz, before branching to NXP's handler (renamed by a define on startup.s,
  so the vector, ENTRY, a JTAG load and the QSPI stub all run it). At EL1 the
  board reads CFG_CNTDV and prints both: "CNTFRQ 8000000 Hz (CFG_CNTDV 4:
  8000000 Hz), CNTPCT 7999449 counts per 1 s of ticks". 3/3 closed loops,
  MPC p50 62 ms, MPC+PID p50 69 ms, max 110 ms; the island's timings now
  resolve below a millisecond.
