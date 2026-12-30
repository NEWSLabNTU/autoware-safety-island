// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi-s32z270-rtd: the C/C++ image's entry. NXP's startup code calls main()
// after SystemInit (MPU, caches, FPU) and the .data/.bss initialisation.
//
// The boot sequence is nano-ros's FreeRTOS C entry
// (nros-board-freertos/c/freertos_c_entry.c, nano-ros, MIT OR Apache-2.0),
// without its semihosting: the console here is the UART of c/board_s32z2.c,
// and an app that returns parks instead of exiting a debugger session. It is
// compiled in the application target, where the image's NROS_APP_CONFIG
// (network, scheduling, stack sizes) is visible.

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>

#include "FreeRTOS.h"
#include "task.h"

#include <nros/platform.h>
#include <rclc/detail/app_config.h>

/* c/board_s32z2.c */
extern void asi_s32z2_board_init(void);
extern void asi_s32z2_console_puts(const char *s);
extern void nros_board_freertos_run_init_array(void);
/* nros-board-freertos/c/network_glue.c */
extern int nros_freertos_init_network(const uint8_t mac[6], const uint8_t ip[4],
                                      const uint8_t netmask[4], const uint8_t gw[4]);
extern void nros_freertos_net_drain_loop(uint32_t poll_ms);
extern void nros_freertos_start_scheduler(void);
extern int nros_freertos_create_task(void (*entry)(void *), const char *name,
                                     uint32_t stack_words, void *arg, uint32_t priority);
/* nros-platform-freertos */
extern void nros_platform_freertos_seed_rng(uint32_t value);
extern void nros_platform_freertos_clock_resolve_point(void);
extern void nros_platform_register_log_writer(void (*writer)(uint8_t, const uint8_t *, uintptr_t,
                                                             const uint8_t *, uintptr_t),
                                              void (*flusher)(void));
/* The application (nros-c's NROS_APP_MAIN emits it). */
extern void app_main(void);
/* c/timing_suite.c, linked only when ASI_S32Z2_TIMING_SUITE is ON: the image
 * then runs nano-ros's kernel timing suite instead of the app. */
extern void asi_s32z2_timing_suite_start(void) __attribute__((weak));
/* c/timing_probe.c, linked only when ASI_S32Z2_TIMING_PROBE is ON: gives
 * nano-ros's executor timing probe the PMU cycle counter. */
extern void asi_s32z2_timing_probe_start(void) __attribute__((weak));

/* `<rclc/detail/app_main.h>`'s void shim reports the app's status here; it
 * must be strong in this object, beside the call to app_main (nano-ros issue
 * 1770). */
void nros_app_main_returned(int exit_code);
static volatile int s_app_exit_code;
void nros_app_main_returned(int exit_code) {
    s_app_exit_code = exit_code;
}

/* ---- Time and sleep for the hosted C++ library ----
 * libstdc++'s steady_clock and system_clock, from nano-ros's monotonic clock
 * and its wall clock (the board's SNTP source once synced): the same
 * definitions as nano-ros's entry, for the same reason (nano-ros phase-582
 * W2). Weak where a board might have better. */
__attribute__((weak)) int _gettimeofday(struct timeval *tv, void *tz) {
    (void)tz;
    if (tv != NULL) {
        const uint64_t ns = nros_platform_time_now_ns();
        tv->tv_sec = (time_t)(ns / 1000000000u);
        tv->tv_usec = (suseconds_t)((ns % 1000000000u) / 1000u);
    }
    return 0;
}

typedef struct {
    long long ns;
} asi_chrono_time_point_t;
asi_chrono_time_point_t _ZNSt6chrono3_V212steady_clock3nowEv(void);
asi_chrono_time_point_t _ZNSt6chrono3_V212system_clock3nowEv(void);
asi_chrono_time_point_t _ZNSt6chrono3_V212steady_clock3nowEv(void) {
    asi_chrono_time_point_t tp = {(long long)nros_platform_clock_ns()};
    return tp;
}
asi_chrono_time_point_t _ZNSt6chrono3_V212system_clock3nowEv(void) {
    asi_chrono_time_point_t tp = {(long long)nros_platform_time_now_ns()};
    return tp;
}

__attribute__((weak)) int usleep(useconds_t usec) {
    const uint64_t us_per_tick = (uint64_t)portTICK_PERIOD_MS * 1000u;
    TickType_t ticks = (TickType_t)(((uint64_t)usec + us_per_tick - 1u) / us_per_tick);
    if (usec != 0 && ticks == 0) {
        ticks = 1;
    }
    vTaskDelay(ticks);
    return 0;
}

__attribute__((weak)) unsigned int sleep(unsigned int seconds) {
    vTaskDelay(pdMS_TO_TICKS((uint64_t)seconds * 1000u));
    return 0;
}

/* ---- nros-log writer ---- */
static void board_log_writer(uint8_t severity, const uint8_t *name_ptr, uintptr_t name_len,
                             const uint8_t *msg_ptr, uintptr_t msg_len) {
    static const char *const kLabel[] = {"TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"};
    const char *label = severity < 6u ? kLabel[severity] : "?";
    if (name_len == 0 || name_ptr == NULL) {
        printf("[%s] %.*s\n", label, (int)msg_len, (const char *)msg_ptr);
    } else {
        printf("[%s] %.*s: %.*s\n", label, (int)name_len, (const char *)name_ptr, (int)msg_len,
               (const char *)msg_ptr);
    }
}

/* zenoh-pico's read-task tuning; weak so a DDS-only image links without it. */
__attribute__((weak, used)) void zpico_set_task_config(uint32_t read_priority,
                                                       uint32_t read_stack_bytes) {
    (void)read_priority;
    (void)read_stack_bytes;
}

static inline UBaseType_t clamp_prio(uint32_t p) {
    if (p >= (uint32_t)configMAX_PRIORITIES) {
        return (UBaseType_t)(configMAX_PRIORITIES - 1);
    }
    return (UBaseType_t)p;
}

static void poll_task_entry(void *arg) {
    (void)arg;
    nros_freertos_net_drain_loop(NROS_APP_CONFIG.scheduling.poll_interval_ms);
}

static void seed_platform_rng(const uint8_t ip[4], const uint8_t mac[6]) {
    uint32_t seed = ((uint32_t)ip[0] << 24) | ((uint32_t)ip[1] << 16) | ((uint32_t)ip[2] << 8) |
                    (uint32_t)ip[3];
    seed = seed * 2654435761u;
    seed ^= ((uint32_t)mac[4] << 8) | (uint32_t)mac[5];
    if (seed == 0) {
        seed = 1;
    }
    nros_platform_freertos_seed_rng(seed);
}

/* The app task's stack peak and the heap's, one line: what a resize of
 * NROS_MEMORY_APP_STACK_BYTES / NROS_MEMORY_HEAP_BYTES is decided from.
 * Printed 30 s after boot and once more after input traffic has run (see
 * peaks_task_entry): the boot line alone misses every callback's frames. */
extern size_t nros_platform_heap_total_bytes(void);
static TaskHandle_t s_app_task;

// Also called by c/timing_probe.c with each timing report, so a measurement
// image states the peaks over the whole run, not only the first 30 s.
void asi_s32z2_print_peaks(void) {
    if (s_app_task == NULL) {
        return;
    }
    const uint32_t stack_total = NROS_APP_CONFIG.scheduling.app_stack_bytes;
    const uint32_t stack_free =
        (uint32_t)uxTaskGetStackHighWaterMark(s_app_task) * (uint32_t)sizeof(StackType_t);
    const uint32_t heap_total = (uint32_t)nros_platform_heap_total_bytes();
    const uint32_t heap_free = (uint32_t)xPortGetMinimumEverFreeHeapSize();
    printf("nros: app task stack peak %lu of %lu bytes; heap peak %lu of %lu bytes\n",
           (unsigned long)(stack_total - stack_free), (unsigned long)stack_total,
           (unsigned long)(heap_total - heap_free), (unsigned long)heap_total);
}

static void report_peaks(void) {
    static bool reported;
    if (reported) {
        return;
    }
    reported = true;
    asi_s32z2_print_peaks();
}

// Stack bytes the app task has used so far (its high-water mark).
static uint32_t app_stack_used(void) {
    return NROS_APP_CONFIG.scheduling.app_stack_bytes -
           (uint32_t)uxTaskGetStackHighWaterMark(s_app_task) * (uint32_t)sizeof(StackType_t);
}

// Growth of the app task's stack peak past the boot line that marks input
// traffic, and how long after it the second line waits. The boot line comes
// before Autoware sends anything, so it misses the subscription callbacks:
// a trajectory alone decodes into a 22 KB frame (nano-ros #8153), and a
// 2026-12-30 Open AD Kit drive took the peaks from 13 KB / 0.67 MB at boot
// to 26 KB / 1.47 MB. The wait covers a drive's engage and most of the
// drive itself, so the second line holds the MPC's worst passes too.
#define PEAKS_TRAFFIC_GROWTH_BYTES 1024u
#define PEAKS_AFTER_TRAFFIC_MS 30000u

static void peaks_task_entry(void *arg) {
    (void)arg;
    vTaskDelay(pdMS_TO_TICKS(30000));
    report_peaks();
    if (s_app_task == NULL) {
        vTaskDelete(NULL);
    }
    const uint32_t boot_used = app_stack_used();
    while (app_stack_used() < boot_used + PEAKS_TRAFFIC_GROWTH_BYTES) {
        vTaskDelay(pdMS_TO_TICKS(1000));
    }
    vTaskDelay(pdMS_TO_TICKS(PEAKS_AFTER_TRAFFIC_MS));
    printf("asi-s32z270-rtd: peaks %u s after input traffic started:\n",
           (unsigned)(PEAKS_AFTER_TRAFFIC_MS / 1000u));
    asi_s32z2_print_peaks();
    vTaskDelete(NULL);
}

static void app_task_entry(void *arg) {
    (void)arg;
    s_app_task = xTaskGetCurrentTaskHandle();

    // Static constructors first: the Cyclone type-support registrations are
    // constructors, and a lookup before they run is a miss.
    nros_board_freertos_run_init_array();
    seed_platform_rng(NROS_APP_CONFIG.network.ip, NROS_APP_CONFIG.network.mac);

    if (nros_freertos_init_network(NROS_APP_CONFIG.network.mac, NROS_APP_CONFIG.network.ip,
                                   NROS_APP_CONFIG.network.netmask,
                                   NROS_APP_CONFIG.network.gateway) != 0) {
        asi_s32z2_console_puts("asi-s32z270-rtd: network init failed\n");
        for (;;) {
            vTaskDelay(portMAX_DELAY);
        }
    }
    // Let the tcpip thread and the netif settle; the generic timer's count
    // over that wait is stated once stdout is unbuffered, below.
    uint64_t cntpct0, cntpct1;
    {
        uint32_t lo, hi;
        __asm__ volatile("isb; mrrc p15, 0, %0, %1, c14" : "=r"(lo), "=r"(hi));
        cntpct0 = ((uint64_t)hi << 32) | lo;
        vTaskDelay(pdMS_TO_TICKS(2000));
        __asm__ volatile("isb; mrrc p15, 0, %0, %1, c14" : "=r"(lo), "=r"(hi));
        cntpct1 = ((uint64_t)hi << 32) | lo;
    }
    asi_s32z2_console_puts("asi-s32z270-rtd: network ready\n");

    nros_freertos_create_task(poll_task_entry, "poll", 256, 0,
                              clamp_prio(NROS_APP_CONFIG.scheduling.poll_priority));
    nros_freertos_create_task(peaks_task_entry, "peaks", 1024, 0, 1);

    setvbuf(stdout, NULL, _IONBF, 0);
    {
        // c/cntfrq_reset.S writes CNTFRQ; nano-ros's platform clock reads
        // CNTPCT at it (nano-ros #7983).
        // c/cntfrq_reset.S states the reset divider as a constant (CFG_CNTDV
        // cannot be read at EL2); check it against the register here.
        uint32_t frq;
        __asm__ volatile("mrc p15, 0, %0, c14, c0, 0" : "=r"(frq));
        const uint32_t cntdv = *(volatile uint32_t *)(0x76120000u + 0x10u) & 7u; /* RTU0 GPR CFG_CNTDV */
        const uint32_t expect = (uint32_t)configCPU_CLOCK_HZ / (cntdv + 1u);
        printf("asi-s32z270-rtd: generic timer CNTFRQ %lu Hz (CFG_CNTDV %lu: %lu Hz), "
               "CNTPCT %lu counts per 1 s of ticks%s\n",
               (unsigned long)frq, (unsigned long)cntdv, (unsigned long)expect,
               (unsigned long)((cntpct1 - cntpct0) / 2u),
               frq == expect ? "" : " -- MISMATCH: nano-ros's clock runs at the wrong rate");
    }
    nros_platform_register_log_writer(board_log_writer, NULL);
    // The wall clock's boot point: after the network (an SNTP-backed board
    // clock needs it) and after the log writer (the verdict goes through it).
    nros_platform_freertos_clock_resolve_point();

    zpico_set_task_config(clamp_prio(NROS_APP_CONFIG.scheduling.rx_priority),
                          NROS_APP_CONFIG.scheduling.rx_stack_bytes);

    if (asi_s32z2_timing_probe_start != NULL) {
        asi_s32z2_timing_probe_start();
    }

    app_main();

    report_peaks();
    printf("asi-s32z270-rtd: app returned (exit code %d)\n", (int)s_app_exit_code);
    for (;;) {
        vTaskDelay(portMAX_DELAY);
    }
}

int main(void) {
    // ld/bss_in_sram.ld: the .bss moved out of NXP's .sram_data is not in NXP's
    // startup zero table. Clear it before anything reads it.
    extern uint8_t __asi_bss_int_sram_start[];
    extern uint8_t __asi_bss_int_sram_end[];
    memset(__asi_bss_int_sram_start, 0,
           (size_t)(__asi_bss_int_sram_end - __asi_bss_int_sram_start));
    // ld/netc_bd_no_cacheable.ld: the NETC descriptors and driver state, also
    // outside the zero table; a stale RX consumer index offsets the ring.
    extern uint8_t __asi_netc_bss_start[];
    extern uint8_t __asi_netc_bss_end[];
    memset(__asi_netc_bss_start, 0, (size_t)(__asi_netc_bss_end - __asi_netc_bss_start));

    asi_s32z2_board_init();
    if (asi_s32z2_timing_suite_start != NULL) {
        asi_s32z2_timing_suite_start();
        nros_freertos_start_scheduler();
        for (;;) {
        }
    }
    const uint32_t app_stack_words = NROS_APP_CONFIG.scheduling.app_stack_bytes / 4;
    nros_freertos_create_task(app_task_entry, "app", app_stack_words, 0,
                              clamp_prio(NROS_APP_CONFIG.scheduling.app_priority));
    nros_freertos_start_scheduler();
    for (;;) {
    }
}
