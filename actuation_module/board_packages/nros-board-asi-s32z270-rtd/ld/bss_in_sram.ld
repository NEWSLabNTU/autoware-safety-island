/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * The large zero-initialised arenas of nano-ros in the 7 MiB int_sram.
 *
 * NXP's linker_ram_r52.ld puts every .bss into .sram_data in int_sram_dram,
 * 512 KiB. nano-ros's executor storage alone is ~800 KiB there (the generated
 * entry's __nros_sched_task_executor_storage and nros_node's
 * EXECUTOR_BACKING, ~400 KiB each), so the controller does not fit. This
 * output section claims the .bss of nano-ros's Rust library and of the
 * generated entry before .sram_data's greedy *(.bss*) can (INSERT BEFORE
 * .sram_data puts this statement first in the script), and the board's own
 * buffers (the newlib heap).
 *
 * Zeroing. NXP's startup zeroes only the regions in its count-prefixed
 * .zero_table, which an object cannot extend. This section is therefore
 * PROGBITS, not NOLOAD: the RAM image the debugger loads carries its zeros.
 * c/board_entry.c's main() also clears __asi_bss_int_sram_start .. _end
 * before anything reads them, so a reset that re-enters the image without
 * reloading it starts from zero too. None of it is DMA memory: the NETC
 * buffers stay in the non-cacheable SRAM (netc_bd_no_cacheable.ld, eth_port.c).
 */
SECTIONS
{
    .bss_int_sram :
    {
        . = ALIGN(16);
        __asi_bss_int_sram_start = .;
        *libnros_cpp.a:*(.bss .bss.* COMMON)
        *libnros_c.a:*(.bss .bss.* COMMON)
        *_nros_main_generated.cpp.obj(.bss .bss.* COMMON)
        *board_s32z2.c.obj(.bss.s_newlib_heap)
        . = ALIGN(16);
        __asi_bss_int_sram_end = .;
    } > int_sram
} INSERT BEFORE .sram_data;
