#!/usr/bin/env python3
# SPDX-FileCopyrightText: Copyright 2026 NEWSLab, National Taiwan University
# SPDX-License-Identifier: Apache-2.0
"""Pack an RTU0 R52 ELF into an S32Z2 QSPI boot blob.

The S32Z2 BootROM reads an Image Vector Table (IVT) at offset 0 of the boot
flash. With the IVT's boot target set to R52_0, it copies one block -- the
application boot image -- from flash into RTU0 code RAM (0x32100000 to
0x327FFFFF, at most 7 MiB) and starts the R52_0 core at the image's entry
pointer.

The island's image is linked for RAM, so it also has initialised data
outside code RAM (DRAM at 0x31780000, the non-cacheable SRAM at 0x31800000),
which the BootROM's single copy cannot place. This packer appends those
segments to the code-RAM block, past the image's last code-RAM byte (its
.bss included), and adds a short Thumb stub after them. The entry pointer is
the stub: as NXP's startup.s for an R52_0 QSPI boot, it enables the LLPP,
disables R52_0's watchdog and ECC-initialises RTU0's data RAM banks (D0..D2,
which nothing has touched since power-on), copies each appended segment to its address, then jumps to the ELF
entry (Reset_Handler) in the state its mapping symbol says. Nothing in
the image itself changes, so the flash-booted image is byte for byte the one
loaded over JTAG.

Blob layout (offsets in flash):
  0x000  IVT, 256 bytes: tag 0xD1, length 0x0100, version 0x60; the
         application boot image pointer at +0x20; boot configuration at
         +0x28 (0x1 = boot target R52_0, the word NXP's IVT tool
         writes); the rest erased.
  0x200  QuadSPI parameter block, left erased (no 0x5A5A5A5A magic): the
         BootROM's flash setup then comes from the RCON switches alone.
  0x1000 Application boot image header: tag 0xD5, version 0x60; RAM start
         pointer (+0x4), RAM entry pointer (+0x8), code length (+0xC);
         48 reserved bytes.
  0x1040 Code: the bytes copied to the RAM start pointer.
  then   16 bytes reserved for a GMAC (unused without secure boot).

Usage:
  scripts/s32-qspi-image.py <elf> <out.bin> [--as <arm-none-eabi-as>]
"""

import argparse
import os
import shutil
import struct
import subprocess
import sys
import tempfile

RTU0_CODE_LO = 0x32100000
RTU0_CODE_HI = 0x32800000  # exclusive
MAX_CODE_LEN = 7340032
IVT_SIZE = 0x100
# 0x200-0x3FF is the BootROM's optional QuadSPI parameter block (magic
# 0x5A5A5A5A); NXP's IVT tool keeps every pointer out of it. Keep it erased.
APP_HDR = 0x1000
CODE_OFF = APP_HDR + 0x40
BOOT_TARGET_R52_0 = 0x1  # the word NXP's IVT tool writes for R52_0 (0x0 is the M33)
PT_LOAD = 1


def read_elf(path):
    data = open(path, "rb").read()
    if data[:4] != b"\x7fELF" or data[4] != 1 or data[5] != 1:
        sys.exit("%s: not a 32-bit little-endian ELF" % path)
    e_entry, e_phoff, e_shoff = struct.unpack_from("<III", data, 24)
    e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx = struct.unpack_from(
        "<HHHHH", data, 42)
    segs = []
    for i in range(e_phnum):
        p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, _f, _a = struct.unpack_from(
            "<8I", data, e_phoff + i * e_phentsize)
        if p_type == PT_LOAD and p_filesz:
            segs.append((p_paddr, p_memsz, data[p_offset:p_offset + p_filesz]))
    # Mapping symbols ($a / $t) at the entry decide ARM or Thumb state.
    secs = [struct.unpack_from("<10I", data, e_shoff + i * e_shentsize) for i in range(e_shnum)]
    state = None
    best = -1
    for s in secs:
        if s[1] != 2:  # SHT_SYMTAB
            continue
        strtab = secs[s[6]]
        for j in range(s[5] // 16):
            st_name, st_value, _sz, _info, _oth, _shn = struct.unpack_from(
                "<IIIBBH", data, s[4] + j * 16)
            off = strtab[4] + st_name
            name = data[off:data.index(b"\0", off)]
            if name in (b"$a", b"$t") and best < st_value <= e_entry & ~1:
                best, state = st_value, name
    if state is None:
        sys.exit("%s: no $a/$t mapping symbol at or below the entry 0x%x" % (path, e_entry))
    return e_entry, segs, state == b"$t"


STUB_S = r"""
    .syntax unified
    .arch armv8-r
    .thumb
    .global _start
    @ The BootROM releases R52_0 at the entry pointer in Thumb state (HYP
    @ mode, CPSR.T set: read back over JTAG from a core parked by an A32
    @ entry word), so the stub is Thumb from its first instruction.
_start:
    @ What NXP's startup.s does for a QSPI boot with boot target R52_0
    @ (NXP Community, "Guidance for IVT Flash Image Creation for R52_0_0
    @ Core", startup.patch), before any RTU0 data RAM access: enable the
    @ LLPP (IMP_PERIPHREGIONR.ENABLEEL2/EL10), disable R52_0's watchdog
    @ (RTU0.SWT_0: unlock keys in SR, then CR), then ECC-initialise data RAM
    @ banks D0..D2 through their SRAM controllers: RAMIAE (+8) and RAMIAS
    @ (+4) take the bank's end and start addresses, RAMCR (+0) 0x101 starts
    @ it; wait for RAMSR.IDONE (+0xC bit 0) on all three. (The S32 Debugger's
    @ JTAG sequence, with RAMMAXA and offset limits, hung the chip when the
    @ R52 ran it at power-on.)
    mrc     p15, 0, r0, c15, c0, 0
    orr     r0, r0, #3
    mcr     p15, 0, r0, c15, c0, 0
    isb
    ldr     r0, =0x76000010     @ RTU0.SWT_0.SR
    movw    r1, #0xC520
    str     r1, [r0]
    movw    r1, #0xD928
    str     r1, [r0]
    ldr     r0, =0x76000000     @ RTU0.SWT_0.CR
    ldr     r1, =0xFF000040
    str     r1, [r0]
    adr     r5, srams
4:  ldr     r0, [r5], #4        @ SRAM controller base, 0 ends the list
    cbz     r0, 5f
    ldr     r1, [r5], #4        @ bank start
    ldr     r2, [r5], #4        @ bank end
    str     r2, [r0, #8]
    str     r1, [r0, #4]
    movw    r2, #0x101
    str     r2, [r0]
    b       4b
5:  adr     r5, srams
7:  ldr     r0, [r5], #12
    cbz     r0, 6f
8:  ldr     r2, [r0, #0xC]
    lsls    r2, r2, #31
    beq     8b
    b       7b
6:  dsb     sy
    adr     r0, table
1:  ldr     r1, [r0], #4        @ source (in code RAM), 0 ends the table
    cbz     r1, 3f
    ldr     r2, [r0], #4        @ destination
    ldr     r3, [r0], #4        @ length, a multiple of 4
2:  ldr     r4, [r1], #4
    str     r4, [r2], #4
    subs    r3, r3, #4
    bne     2b
    b       1b
3:  dsb     sy
    isb
    ldr     r0, entry
    bx      r0
    .balign 4
srams:                          @ RTU0_SRAMCTL_D0..D2, bank start, bank end
    .word   0x761D0000, 0x31780000, 0x317BFFFF
    .word   0x761E0000, 0x317C0000, 0x317FFFFF
    .word   0x761F0000, 0x31800000, 0x3187FFFF
    .word   0
    .ltorg
entry:
    .word   0
table:
"""


def thumb_bw(at, target):
    """Thumb-2 B.W (encoding T4) at `at` to `target`, as two halfwords."""
    off = target - (at + 4)
    if off % 2 or not -(1 << 24) <= off < (1 << 24):
        sys.exit("B.W from 0x%x cannot reach 0x%x" % (at, target))
    off &= (1 << 25) - 1
    sign = off >> 24
    i1, i2 = (off >> 23) & 1, (off >> 22) & 1
    j1, j2 = (~(i1 ^ sign)) & 1, (~(i2 ^ sign)) & 1
    return (0xF000 | sign << 10 | (off >> 12) & 0x3FF,
            0x9000 | j1 << 13 | j2 << 11 | (off >> 1) & 0x7FF)


def assemble_stub(as_bin, entry_target, copies):
    """Thumb stub; the table and the entry word are patched in after."""
    with tempfile.TemporaryDirectory() as d:
        s, o = os.path.join(d, "stub.s"), os.path.join(d, "stub.o")
        open(s, "w").write(STUB_S)
        subprocess.run([as_bin, "-o", o, s], check=True)
        objcopy = as_bin[:-2] + "objcopy"
        b = os.path.join(d, "stub.bin")
        subprocess.run([objcopy, "-O", "binary", "-j", ".text", o, b], check=True)
        code = bytearray(open(b, "rb").read())
    # `entry` is the word before `table`, which is the end of .text.
    struct.pack_into("<I", code, len(code) - 4, entry_target)
    for src, dst, n in copies:
        code += struct.pack("<III", src, dst, n)
    code += struct.pack("<I", 0)
    return bytes(code)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("elf")
    ap.add_argument("out")
    ap.add_argument("--as", dest="as_bin", default=shutil.which("arm-none-eabi-as"),
                    help="arm-none-eabi-as (default: from PATH)")
    a = ap.parse_args()
    if not a.as_bin:
        sys.exit("no arm-none-eabi-as on PATH; pass --as")

    entry, segs, thumb = read_elf(a.elf)
    inside = [s for s in segs if RTU0_CODE_LO <= s[0] and s[0] + s[1] <= RTU0_CODE_HI]
    outside = [s for s in segs if s not in inside]
    if not inside:
        sys.exit("no loadable segment in RTU0 code RAM")
    base = min(s[0] for s in inside)
    mem_end = max(s[0] + s[1] for s in inside)  # past .bss: the stash cannot be cleared early

    img = bytearray(b"\0" * (mem_end - base))
    for addr, _memsz, blob in inside:
        img[addr - base:addr - base + len(blob)] = blob
    img += b"\0" * ((-len(img)) % 0x100)

    copies = []
    for addr, _memsz, blob in outside:
        blob = blob + b"\0" * ((-len(blob)) % 4)
        copies.append((base + len(img), addr, len(blob)))
        img += blob
        img += b"\0" * ((-len(img)) % 0x100)

    # The BootROM starts R52_0 at the RAM start pointer, in Thumb state
    # (NXP: the entry pointer must be the VTABLE address; a pointer elsewhere
    # in code RAM does not start the core). The image's first word becomes a
    # Thumb B.W to the stub, and the stub's last copy puts the original word
    # back before it jumps to the ELF entry.
    copies.append((base + len(img), base, 4))
    img += img[0:4]

    stub_addr = base + len(img)
    struct.pack_into("<HH", img, 0, *thumb_bw(base, stub_addr))
    target = entry | 1 if thumb else entry & ~1
    img += assemble_stub(a.as_bin, target, copies)
    img += b"\0" * ((-len(img)) % 64)
    if base + len(img) > RTU0_CODE_HI or len(img) > MAX_CODE_LEN:
        sys.exit("image is %d bytes; RTU0 code RAM takes at most %d" % (len(img), MAX_CODE_LEN))

    ivt = bytearray(b"\xff" * IVT_SIZE)
    ivt[0:4] = bytes([0xD1, 0x01, 0x00, 0x60])
    struct.pack_into("<I", ivt, 0x20, APP_HDR)
    struct.pack_into("<I", ivt, 0x28, BOOT_TARGET_R52_0)
    struct.pack_into("<I", ivt, 0x2C, 0)
    hdr = bytearray(b"\xff" * (CODE_OFF - APP_HDR))
    hdr[0:4] = bytes([0xD5, 0x00, 0x00, 0x60])
    struct.pack_into("<III", hdr, 4, base, base, len(img))

    with open(a.out, "wb") as f:
        f.write(ivt + b"\xff" * (APP_HDR - IVT_SIZE) + hdr + img + b"\xff" * 16)
    print("%s: code 0x%08x..0x%08x (%d bytes), entry 0x%08x -> stub 0x%08x -> %s 0x%08x"
          % (a.out, base, base + len(img), len(img), base, stub_addr,
             "Thumb" if thumb else "ARM", entry & ~1))
    for src, dst, n in copies:
        print("  copy 0x%08x -> 0x%08x, %d bytes" % (src, dst, n))


if __name__ == "__main__":
    main()
