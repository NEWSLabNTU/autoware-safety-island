// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi-s32z270-rtd: nano-ros's kernel-overhead timing suite (nano-ros #6328,
// RFC-0151 D9), on FreeRTOS on the Cortex-R52. Built in place of the app when
// ASI_S32Z2_TIMING_SUITE is ON (c/board_entry.c's main() starts this task
// instead of the app task), so the image measures the kernel and nothing else runs: no
// network, no nano-ros executor, no controller.
//
// It follows nano-ros's Zephyr suite (packages/testing/nros-bench/
// timing-suite-zephyr/src/main.c) benchmark for benchmark, with the
// FreeRTOS calls in place of Zephyr's, and prints the same NROS_TIMING_V1
// lines, so nano-ros's scripts/bench/timing-log-to-profile.py writes the
// board's measured timing profile from the console log.
//
// Times are cycles of the R52's PMU cycle counter (PMCCNTR, the core clock).
// Each term is an UPPER BOUND on its mechanism, measured from the
// application, and some include part of another's work: a semaphore give
// includes the no-preempt decision, and on this port every yield is an SVC
// into the kernel and a full context save and restore. Their sum
// over-charges, which errs toward "unschedulable". The counter read itself is
// inside every sample and is not subtracted, for the same reason. Every
// sample is kept, cold ones included.
//
// The kernel, the port and this file are compiled at the board's
// ASI_S32Z2_C_OPT (-O0 by default), the level the island image runs at.

#include <stdint.h>
#include <stdio.h>

#include "FreeRTOS.h"
#include "semphr.h"
#include "task.h"

/* NXP RTD startup: core.c and gic500.c. */
extern void Core_registerIsrHandler(uint16_t irq_id, void (*isr_handler)(void));
extern void Core_enableIsrSource(uint16_t id, uint8_t prio);
extern void Core_disableIsrSource(uint16_t id);
extern void gic500_setIntPending(uint32_t id);
extern void gic500_clearIntPending(uint32_t id);

#define MARKER "NROS_TIMING_V1"

#ifndef TIMING_ITERATIONS
#define TIMING_ITERATIONS 1000
#endif
/* The interrupt line: a software-generated interrupt the port does not use
 * (it takes SGI 1 for its cross-core yield), at the tick's GIC priority, so
 * it enters through the same OS path the tick does. */
#ifndef TIMING_IRQ
#define TIMING_IRQ 3
#endif
#define TIMING_IRQ_PRIO 1
/* How long the tick handler is sampled, in milliseconds. */
#ifndef TIMING_TICK_WINDOW_MS
#define TIMING_TICK_WINDOW_MS 2000
#endif

/* The suite task's priority; the release waiter runs one below it. */
#define SUITE_PRIO (configMAX_PRIORITIES - 2)

static inline uint32_t cyc(void) {
    uint32_t v;
    __asm__ volatile("mrc p15, 0, %0, c9, c13, 0" : "=r"(v));
    return v;
}

static void pmu_cycle_counter_on(void) {
    uint32_t pmcr;
    __asm__ volatile("mrc p15, 0, %0, c9, c12, 0" : "=r"(pmcr));
    pmcr |= (1u << 0) | (1u << 2); /* E: enable; C: reset the cycle counter */
    pmcr &= ~(1u << 3);            /* D: count every cycle, not every 64th */
    __asm__ volatile("mcr p15, 0, %0, c9, c12, 0" ::"r"(pmcr));
    __asm__ volatile("mcr p15, 0, %0, c9, c12, 1" ::"r"(1u << 31)); /* PMCNTENSET.C */
    __asm__ volatile("isb" ::: "memory");
}

struct stat {
    uint32_t min;
    uint32_t max;
    uint32_t n;
};

static void stat_init(struct stat *s) {
    s->min = UINT32_MAX;
    s->max = 0;
    s->n = 0;
}

static void stat_add(struct stat *s, uint32_t v) {
    if (v < s->min) {
        s->min = v;
    }
    if (v > s->max) {
        s->max = v;
    }
    s->n++;
}

static void report(const char *term, const char *what, const struct stat *s) {
    printf("%s: %s: min %lu, max %lu cycles over %lu runs\n", term, what, (unsigned long)s->min,
           (unsigned long)s->max, (unsigned long)s->n);
    printf("%s\tterm\t%s\t%lu\t%lu\t%lu\n", MARKER, term, (unsigned long)s->min,
           (unsigned long)s->max, (unsigned long)s->n);
}

/* ---- release: an event makes a waiting task ready ---------------------- */

static SemaphoreHandle_t release_go;
static SemaphoreHandle_t release_ack;

/* Below the suite, so a give readies it without preempting the suite. */
static void release_waiter(void *arg) {
    (void)arg;
    for (;;) {
        if (xSemaphoreTake(release_go, pdMS_TO_TICKS(100)) == pdTRUE) {
            (void)xSemaphoreGive(release_ack);
        }
    }
}

static void bench_release(void) {
    struct stat s;
    stat_init(&s);
    release_go = xSemaphoreCreateBinary();
    release_ack = xSemaphoreCreateBinary();
    TaskHandle_t waiter = NULL;
    if (release_go == NULL || release_ack == NULL ||
        xTaskCreate(release_waiter, "t_release", 512, NULL, SUITE_PRIO - 1, &waiter) != pdPASS) {
        printf("release: could not create the waiter; refusing the term\n");
        return;
    }
    /* Let the waiter reach its take. */
    vTaskDelay(pdMS_TO_TICKS(10));
    for (int i = 0; i < TIMING_ITERATIONS; i++) {
        uint32_t t0 = cyc();
        (void)xSemaphoreGive(release_go);
        uint32_t t1 = cyc();
        stat_add(&s, t1 - t0);
        /* The suite blocks; the waiter runs, takes, acks. */
        if (xSemaphoreTake(release_ack, pdMS_TO_TICKS(1000)) != pdTRUE) {
            printf("release: the waiter never acknowledged; refusing the term\n");
            vTaskDelete(waiter);
            return;
        }
    }
    vTaskDelete(waiter);
    report("release", "a semaphore give readying a lower-priority waiter", &s);
}

/* ---- scheduling: one decision, nothing else to run --------------------- */

static void bench_scheduling(void) {
    struct stat s;
    stat_init(&s);
    for (int i = 0; i < TIMING_ITERATIONS; i++) {
        uint32_t t0 = cyc();
        taskYIELD();
        uint32_t t1 = cyc();
        stat_add(&s, t1 - t0);
    }
    report("scheduling", "a yield with no other task ready at its priority", &s);
}

/* ---- context switch: a hand-off between two tasks ---------------------- */

static volatile uint32_t cs_stamp;
/* A stamp waiting to be read: a flag, not a sentinel value, because the
 * counter can read any value, zero included. */
static volatile int cs_armed;
static volatile int cs_run;
static struct stat cs_stat;

/* At the suite's priority: each yield hands the CPU to the other. */
static void cs_partner(void *arg) {
    (void)arg;
    for (;;) {
        if (cs_run) {
            uint32_t now = cyc();
            if (cs_armed) {
                stat_add(&cs_stat, now - cs_stamp);
                cs_armed = 0;
            }
        }
        taskYIELD();
    }
}

static void bench_context_switch(void) {
    stat_init(&cs_stat);
    /* Created here and gone after: alive during the scheduling bench, it
     * would turn each of that bench's yields into a switch. */
    TaskHandle_t partner = NULL;
    if (xTaskCreate(cs_partner, "t_cs", 512, NULL, SUITE_PRIO, &partner) != pdPASS) {
        printf("context_switch: could not create the partner; refusing the term\n");
        return;
    }
    cs_run = 1;
    while (cs_stat.n < TIMING_ITERATIONS) {
        cs_stamp = cyc();
        cs_armed = 1;
        taskYIELD();
    }
    cs_run = 0;
    vTaskDelete(partner);
    report("context_switch", "a yield handing over to another task at its priority", &cs_stat);
}

/* ---- interrupt: entry and exit, around an empty handler ---------------- */

static volatile uint32_t isr_seen;

static void bench_isr(void) {
    gic500_clearIntPending(TIMING_IRQ);
    isr_seen = 1;
}

static void bench_interrupt(void) {
    struct stat s;
    stat_init(&s);
    Core_registerIsrHandler(TIMING_IRQ, bench_isr);
    Core_enableIsrSource(TIMING_IRQ, TIMING_IRQ_PRIO);
    for (int i = 0; i < TIMING_ITERATIONS; i++) {
        isr_seen = 0;
        uint32_t t0 = cyc();
        gic500_setIntPending(TIMING_IRQ);
        __asm__ volatile("dsb sy\n\tisb" ::: "memory");
        /* The GIC delivers a little after the write lands: wait for it,
         * inside the sample, so the sample spans the whole round trip. */
        while (!isr_seen) {
        }
        uint32_t t1 = cyc();
        stat_add(&s, t1 - t0);
    }
    Core_disableIsrSource(TIMING_IRQ);
    report("interrupt", "pending an interrupt to an empty handler and back", &s);
}

/* ---- tick handler: the gap the tick leaves in a tight loop ------------- */

static void bench_tick_handler(void) {
    struct stat s;
    stat_init(&s);
    /* The loop's own step, tick read included, with nothing interrupting
     * it. (Two back-to-back counter reads alone are a few cycles at -O2,
     * below the tick read the loop also makes, which would count every
     * iteration as a gap.) */
    uint32_t step = UINT32_MAX;
    for (int i = 0; i < 1000; i++) {
        uint32_t a = cyc();
        (void)xTaskGetTickCount();
        uint32_t b = cyc();
        if (b - a < step) {
            step = b - a;
        }
    }
    uint32_t threshold = step * 8 + 64;
    const TickType_t until = xTaskGetTickCount() + pdMS_TO_TICKS(TIMING_TICK_WINDOW_MS);
    uint32_t prev = cyc();
    while ((int32_t)(xTaskGetTickCount() - until) < 0) {
        uint32_t now = cyc();
        if (now - prev > threshold) {
            stat_add(&s, now - prev);
        }
        prev = now;
    }
    if (s.n == 0) {
        printf("tick_handler: no tick seen in %d ms; refusing the term\n", TIMING_TICK_WINDOW_MS);
        return;
    }
    report("tick_handler", "the longest gap a tick leaves in a tight loop", &s);
}

/* ---- conditions -------------------------------------------------------- */

/* The core clock, measured: PMU cycles over one second of kernel ticks. */
static uint32_t measure_clock_hz(void) {
    TickType_t start = xTaskGetTickCount();
    while (xTaskGetTickCount() == start) {
    }
    start = xTaskGetTickCount();
    uint32_t c0 = cyc();
    while ((TickType_t)(xTaskGetTickCount() - start) < pdMS_TO_TICKS(1000)) {
    }
    uint32_t c1 = cyc();
    return c1 - c0;
}

static void timing_suite_task(void *arg) {
    (void)arg;
    setvbuf(stdout, NULL, _IONBF, 0);
    pmu_cycle_counter_on();

    uint32_t a = cyc();
    vTaskDelay(pdMS_TO_TICKS(2));
    uint32_t b = cyc();
    int valid = b != a;

    printf("nano-ros timing suite: FreeRTOS %s on cortex-r52 (S32Z280 RTU0), %d iterations per "
           "term\n",
           tskKERNEL_VERSION_NUMBER, TIMING_ITERATIONS);
    printf("%s\tcondition\tcpu\tcortex-r52\n", MARKER);
    printf("%s\tcondition\tkernel\tFreeRTOS %s (NXP ARM_CR52_GIC port), configTICK_RATE_HZ=%lu\n",
           MARKER, tskKERNEL_VERSION_NUMBER, (unsigned long)configTICK_RATE_HZ);
    printf("%s\tcondition\ttick_us\t%lu\n", MARKER, (unsigned long)(1000000u / configTICK_RATE_HZ));
    printf("%s\tcondition\tcounter_valid\t%d\n", MARKER, valid);
    if (!valid) {
        printf("the PMU cycle counter did not advance: no term is measured\n");
        printf("nano-ros timing suite: refused\n");
        vTaskDelete(NULL);
        return;
    }
    printf("%s\tcondition\tclock_hz\t%lu\n", MARKER, (unsigned long)measure_clock_hz());

    bench_release();
    bench_scheduling();
    bench_context_switch();
    bench_interrupt();
    bench_tick_handler();
    printf("nano-ros timing suite: done\n");
    for (;;) {
        vTaskDelay(portMAX_DELAY);
    }
}

/* Called by c/board_entry.c's main() in place of the app task, when this
 * file is linked (ASI_S32Z2_TIMING_SUITE). */
void asi_s32z2_timing_suite_start(void) {
    (void)xTaskCreate(timing_suite_task, "timing", 2048, NULL, SUITE_PRIO, NULL);
}
