/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * The C++ unwind tables for NXP's linker_ram_r52.ld, which places none.
 *
 * Left as orphans, .ARM.exidx / .ARM.extab are placed by ld's heuristics, and
 * the legacy lane saw ld 2.42 crash on that at -O1 and above; it then
 * discarded both and defsym'd __exidx_start/__exidx_end to 0, so every C++
 * throw, caught or not, ended in std::terminate. Placing them keeps exceptions
 * working: libgcc's unwinder finds the index between the two symbols.
 *
 * An INSERT fragment (see init_array.ld), after the constructors.
 */
SECTIONS
{
    .ARM.extab :
    {
        *(.ARM.extab* .gnu.linkonce.armextab.*)
    } > int_sram
    .ARM.exidx :
    {
        __exidx_start = .;
        *(.ARM.exidx* .gnu.linkonce.armexidx.*)
        __exidx_end = .;
    } > int_sram
} INSERT AFTER .fini_array;
