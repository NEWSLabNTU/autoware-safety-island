/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * FreeRTOS configuration of the asi-s32z270-rtd board: NXP S32Z270 RTU0
 * Cortex-R52 on NXP's FreeRTOS_S32ZE kernel and its GCC/ARM_CR52_GIC port.
 *
 * nano-ros's shared FreeRTOS family configuration is the base (task sizes,
 * static allocation, hooks, trace facility: what nano-ros's glue relies on).
 * This file states the board facts before it and, after it, replaces the few
 * values NXP's port needs to be different. The S32 Config Tools output also
 * carries a FreeRTOSConfig.h; it is NOT on this board's include path ahead of
 * this one, and the values taken from it are restated here with the reason.
 */
#ifndef ASI_S32Z270_RTD_FREERTOS_CONFIG_H
#define ASI_S32Z270_RTD_FREERTOS_CONFIG_H

#ifndef __ASSEMBLER__
#include <stdint.h>
#endif

/* configCPU_CLOCK_HZ is the frequency the port's tick is computed from, and on
 * this port that is the Cortex-R52 GENERIC TIMER (generic_timer.c:
 * (configCPU_CLOCK_HZ / CNTDV) / configTICK_RATE_HZ counts per tick), which
 * runs from the 40 MHz FXOSC system counter -- not the 800 MHz core clock.
 * NXP's own configuration states 40 MHz for the same reason. Stating the core
 * clock here would make every tick 20x too long. */
#define NROS_BOARD_CPU_CLOCK_HZ 40000000
/* GICv3 on the RTU implements 5 priority bits. */
#define NROS_BOARD_PRIO_BITS    5

/* The C/C++ heap of nano-ros, Cyclone DDS and the controller (heap_4). It
 * lives in the 7 MiB code/data SRAM (int_sram), not the 512 KiB int_sram_dram
 * where .bss goes: see configAPPLICATION_ALLOCATED_HEAP below and
 * ld/heap_in_sram.ld. An image overrides it with memory.heap_bytes. */
#ifndef NROS_FREERTOS_HEAP_KB
#define NROS_FREERTOS_HEAP_KB 3072
#endif

/* Every task gets an FPU context. The ARM_CR52_GIC port's lazy FPU switch
 * needs each FP-using task created by xTaskCreateFpu / xTaskCreateStaticFpu
 * (the context pointer lives in thread-local storage slot 0), and the compiler
 * may emit VFP/NEON in any function. nrosconfigTASK_CREATE_FPU makes nano-ros's
 * own task creation use them (nros-board-freertos/c/nros_freertos_task_create.h). */
#define nrosconfigTASK_CREATE_FPU 1
#define configENABLE_FPU          1

/* The port's tick source: the EL1 physical timer (PPI 30). */
#define configUSE_PHYSICAL_TIMER 1
#define configUSE_VIRTUAL_TIMER  0
#define configUSE_SMP            0
#define configENABLE_MPU         0
#define configENABLE_TRUSTZONE   0

#include "nros_freertos_family_config.h"

/* ---- The values NXP's port needs, replacing the family's ---- */

/* Two thread-local storage slots: NXP's port owns slot 0 (each task's FPU
 * context, set by xTaskCreateFpu), so lwIP's per-thread netconn semaphore
 * moves to slot 1 (c/lwip_netconn_sem_tls.c). With one slot shared, the FPU
 * switch overwrote lwIP's semaphores (first boot on the S32Z280-400EVB). */
#undef configNUM_THREAD_LOCAL_STORAGE_POINTERS
#define configNUM_THREAD_LOCAL_STORAGE_POINTERS 2

/* Interrupt priorities, as NXP's configuration for this port states them. The
 * port masks with configMAX_SYSCALL_INTERRUPT_PRIORITY and routes an IRQ
 * through its OS path when its priority is at or below it; generic_timer.c
 * registers the tick at TIMER_PRIO (1). */
#undef configLIBRARY_LOWEST_INTERRUPT_PRIORITY
#undef configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY
#undef configKERNEL_INTERRUPT_PRIORITY
#undef configMAX_SYSCALL_INTERRUPT_PRIORITY
#define configLIBRARY_LOWEST_INTERRUPT_PRIORITY      (0x0F)
#define configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY (1)
#define configKERNEL_INTERRUPT_PRIORITY \
    (configLIBRARY_LOWEST_INTERRUPT_PRIORITY << (8 - configPRIO_BITS))
#define configMAX_SYSCALL_INTERRUPT_PRIORITY \
    (configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY << (8 - configPRIO_BITS))

/* The board defines ucHeap itself, in the .freertos_heap section that
 * ld/heap_in_sram.ld places in int_sram (c/board_s32z2.c). */
#undef configAPPLICATION_ALLOCATED_HEAP
#define configAPPLICATION_ALLOCATED_HEAP 1

/* generic_timer.c reads the RTU cluster number through this (it defines it). */
#ifndef __ASSEMBLER__
extern uint32_t GET_CLUSTER_ID(void);
#endif

#endif /* ASI_S32Z270_RTD_FREERTOS_CONFIG_H */
