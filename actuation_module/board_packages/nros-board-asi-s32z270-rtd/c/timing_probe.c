// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// nano-ros's executor timing probe on the board (CMake option
// ASI_S32Z2_TIMING_PROBE, which also builds nros-cpp with the
// `pass-timing-probe` feature).
//
// The probe times the executor's contract-monitor check and its end-of-pass
// chores. On FreeRTOS at 1 kHz the platform clock reads 0 or one tick, so the
// probe gets the R52's PMU cycle counter instead: the raw 32-bit PMCCNTR at
// the core clock (800 MHz, measured by c/timing_suite.c). The probe takes
// each difference modulo 2^32, so no software extension is needed while a
// reading stays under half a wrap (about 2.7 s).
//
// The island's executor never stops, so the table is printed on demand: a
// task at the lowest application priority prints it every
// ASI_S32Z2_TIMING_PROBE_PERIOD_MS. Each print is the high-water mark so far;
// the last one is the one to keep. The lines start with NROS_TIMING_V1 and go
// through the nros logger to the console, each followed by the app task's
// stack peak and the heap's so far.

#include <stdint.h>
#include <stdio.h>

#include "FreeRTOS.h"
#include "task.h"

#ifndef ASI_S32Z2_TIMING_PROBE_PERIOD_MS
#define ASI_S32Z2_TIMING_PROBE_PERIOD_MS 60000u
#endif

#define ASI_S32Z2_CORE_HZ 800000000u

// nros-cpp's C ABI (rclcpp/detail/nros_cpp_ffi.h); declared here because this
// file is C. 0 is NROS_CPP_RET_OK.
extern int32_t nros_cpp_set_timing_cycle_reader(uint64_t (*reader)(void), uint64_t clock_hz,
                                                uint32_t bits);
extern int32_t nros_cpp_print_timing_report(void);
// c/board_entry.c: the app task's stack peak and the heap's, one line.
extern void asi_s32z2_print_peaks(void);

static uint64_t read_pmccntr(void) {
    uint32_t c;
    __asm__ volatile("mrc p15, 0, %0, c9, c13, 0" : "=r"(c));
    return c;
}

static void pmu_cycle_counter_on(void) {
    uint32_t pmcr;
    __asm__ volatile("mrc p15, 0, %0, c9, c12, 0" : "=r"(pmcr));
    pmcr = (pmcr | 1u) & ~(1u << 3); /* E: enable; D clear: count every cycle */
    __asm__ volatile("mcr p15, 0, %0, c9, c12, 0" ::"r"(pmcr));
    __asm__ volatile("mcr p15, 0, %0, c9, c12, 1" ::"r"(1u << 31)); /* PMCNTENSET.C */
    __asm__ volatile("isb" ::: "memory");
}

static void report_task(void *arg) {
    (void)arg;
    for (;;) {
        vTaskDelay(pdMS_TO_TICKS(ASI_S32Z2_TIMING_PROBE_PERIOD_MS));
        (void)nros_cpp_print_timing_report();
        asi_s32z2_print_peaks();
    }
}

// Called by c/board_entry.c from the app task, before the executor spins.
void asi_s32z2_timing_probe_start(void) {
    pmu_cycle_counter_on();
    const int32_t r = nros_cpp_set_timing_cycle_reader(read_pmccntr, ASI_S32Z2_CORE_HZ, 32u);
    printf("asi-s32z270-rtd: timing probe %s (PMCCNTR, %u Hz, 32 bits)\n",
           r == 0 ? "on" : "not built in", (unsigned)ASI_S32Z2_CORE_HZ);
    if (r == 0) {
        (void)xTaskCreate(report_task, "timing_rpt", 2048, NULL, 1, NULL);
    }
}
