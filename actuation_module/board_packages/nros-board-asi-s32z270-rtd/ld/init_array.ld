/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * Static constructors for NXP's linker_ram_r52.ld, which places no
 * .init_array. nano-ros walks __init_array_start .. __init_array_end before
 * app_main (c/board_entry.c), and the Cyclone DDS type-support registration
 * units are constructors; without this section they never run and every
 * publisher/subscriber create fails.
 *
 * An INSERT fragment, so it augments NXP's script (given with
 * --default-script) instead of replacing it. The image is loaded into RAM by
 * the debugger, so the section is placed in int_sram and not copied.
 */
SECTIONS
{
    .preinit_array :
    {
        . = ALIGN(4);
        PROVIDE_HIDDEN(__preinit_array_start = .);
        KEEP(*(.preinit_array))
        PROVIDE_HIDDEN(__preinit_array_end = .);
    } > int_sram
    .init_array :
    {
        . = ALIGN(4);
        PROVIDE_HIDDEN(__init_array_start = .);
        KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*) SORT_BY_INIT_PRIORITY(.ctors.*)))
        KEEP(*(.init_array .ctors))
        PROVIDE_HIDDEN(__init_array_end = .);
    } > int_sram
    .fini_array :
    {
        . = ALIGN(4);
        PROVIDE_HIDDEN(__fini_array_start = .);
        KEEP(*(SORT_BY_INIT_PRIORITY(.fini_array.*) SORT_BY_INIT_PRIORITY(.dtors.*)))
        KEEP(*(.fini_array .dtors))
        PROVIDE_HIDDEN(__fini_array_end = .);
    } > int_sram
} INSERT AFTER .sram_code;
