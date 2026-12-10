/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * lwIP arch/cc.h of the asi-s32z270-rtd board: nano-ros's shared one (newlib
 * errno values, packing, LWIP_RAND from the platform PRNG). Its assert prints
 * through semihosting_write0, which c/board_s32z2.c routes to the UART.
 */
#include "nros_freertos_family_cc.h"
