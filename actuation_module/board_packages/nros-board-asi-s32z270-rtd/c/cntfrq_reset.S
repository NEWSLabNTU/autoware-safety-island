/* Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * State the generic timer's frequency in CNTFRQ before NXP's reset handler
 * leaves EL2. This is the image's Reset_Handler: the board's CMake compiles
 * NXP's startup.s with -DReset_Handler=asi_nxp_reset_handler, so the vector
 * table, the linker script's ENTRY, a JTAG load (which starts at the symbol
 * Reset_Handler) and the QSPI stub all start here, and this branches on to
 * NXP's handler unchanged.
 *
 * The R52's generic timer counts the 40 MHz system counter divided by
 * RTU_GPR.CFG_CNTDV.CNTDV + 1 (NXP's generic_timer.c computes its tick from
 * the same: configCPU_CLOCK_HZ / (CNTDV + 1)). CNTDV is 4 at reset and nothing
 * in this image changes it: 8 MHz, measured 8.06 MHz against the PMU cycle
 * counter. Nothing in NXP's startup writes CNTFRQ, so it reads 0, and
 * nano-ros's ARMv8-R platform clock (CNTPCT at CNTFRQ) falls back to the 1 ms
 * tick (nano-ros #7983). CNTFRQ is writable only at EL2 on the R52, which the
 * core is in from reset until NXP's Reset_Handler drops to EL1.
 *
 * CFG_CNTDV itself cannot be read here: the load data-aborts at EL2 (measured;
 * NXP reads it at EL1). So the reset divider is a constant, and c/board_entry.c
 * reads CFG_CNTDV at EL1 and says so on the console if the two disagree.
 *
 * Runs before any stack exists, and before NXP sets HVBAR: r0 only, and no
 * instruction that can fault. */

    .syntax unified
    .thumb
    .section .text.asi_cntfrq_reset, "ax", %progbits

    /* 40 MHz / (CFG_CNTDV reset value 4 + 1) */
    .equ ASI_GENERIC_TIMER_HZ, 8000000

    .global Reset_Handler
    .type Reset_Handler, %function
    .thumb_func
Reset_Handler:
    ldr r0, =ASI_GENERIC_TIMER_HZ
    mcr p15, 0, r0, c14, c0, 0      /* CNTFRQ */
    isb
    b.w asi_nxp_reset_handler
    .size Reset_Handler, . - Reset_Handler
    .ltorg
