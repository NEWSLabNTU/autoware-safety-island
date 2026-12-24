// Copyright (c) 2026, Arm Limited and contributors.
// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi-s32z270-rtd: everything about this board that is not the netif.
//
//   * bring-up: the S32CT clock configuration, the RTU0 core clock to 800 MHz,
//     the generated pin mux (NETC ETH0 RGMII + PHY control) and the UART9 TX
//     pad -- the hardware-proven sequence of the legacy lane's board_init.c;
//   * the console: LINFLEXD9 (the kit's FT232 USB-serial), polled TX at
//     115200 8N1. printf, nano-ros's console hook and the lwIP assert all
//     reach it. Every byte also goes to a RAM log a debugger can read with
//     no UART attached (asi_console_log, below);
//   * newlib syscalls a bare-metal image needs;
//   * the FreeRTOS application hooks and the heap_4 heap.
//
// nano-ros's family hooks (nros-board-freertos/c/freertos_hooks.c) are not
// linked: they report through ARM semihosting, which on silicon without a
// debugger attached traps into the kernel's SVC handler. This file defines the
// same symbols over the UART.

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>

#include "FreeRTOS.h"
#include "task.h"

#include "Clock_Ip.h"
#include "S32Z2_LINFLEXD.h"
#include "Siul2_Port_Ip.h"
#include "Siul2_Port_Ip_Cfg.h"

/* ---- Console: LINFLEXD9, polled ------------------------------------------
 *
 * A minimal driver of our own rather than the RTD UART driver: the S32CT
 * configuration this board is generated from (NXP's lwIP example) has no UART
 * component, so there is no Linflexd_Uart_Ip configuration to hand the RTD
 * driver. LINFLEXD9's module clock (LIN9_CLK, 48 MHz) is gated on by that
 * clock configuration. */
#define ASI_CONSOLE_UART       IP_LINFLEX_9
#define ASI_CONSOLE_CLOCK_HZ   48000000UL
#define ASI_CONSOLE_BAUD       115200UL

static volatile uint8_t s_console_ready;

// SIUL2_5 PORT150 -> ALT1 -> LIN_9_TX. The pad is not in the generated pin
// table (the lwIP example muxes no UART), so it is set here.
static const Siul2_Port_Ip_PinSettingsConfig kLin9TxPin = {
    .base = IP_SIUL2_5,
    .pinPortIdx = 150U,
    .mux = PORT_MUX_ALT1,
    .safeMode = PORT_SAFE_MODE_DISABLED,
    .pullConfig = PORT_INTERNAL_PULL_NOT_ENABLED,
    .slewRateCtrlSel = PORT_SLEW_RATE_CONTROL0,
    .receiverSel = PORT_RECEIVER_NOT_AVAILABLE,
    .terminationResistor = PORT_TERMINATION_RESISTOR_NOT_AVAILABLE,
    .currentReferenceControl = PORT_CURRENT_REFERENCE_CONTROL_NOT_AVAILABLE,
    .rxCurrentBoost = PORT_RX_CURRENT_BOOST_NOT_AVAILABLE,
    .openDrain = PORT_OPEN_DRAIN_DISABLED,
    .inputBuffer = PORT_INPUT_BUFFER_DISABLED,
    .outputBuffer = PORT_OUTPUT_BUFFER_ENABLED,
    .initValue = 0U,
    .inputMuxReg = {0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U},
    .inputMux = {0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U},
};

static void console_init(void) {
    LINFLEXD_Type *const u = ASI_CONSOLE_UART;

    Siul2_Port_Ip_PinInit(&kLin9TxPin);

    // Initialisation mode: SLEEP off, INIT on, and wait for LINS == INIT (1).
    u->LINCR1 = (u->LINCR1 & ~LINFLEXD_LINCR1_SLEEP_MASK) | LINFLEXD_LINCR1_INIT_MASK;
    for (uint32_t t = 0U; t < 100000U; ++t) {
        if (((u->LINSR & LINFLEXD_LINSR_LINS_MASK) >> LINFLEXD_LINSR_LINS_SHIFT) == 1U) {
            break;
        }
    }
    // UART mode first (UARTCR.UART alone), then the frame: 8 data bits (WL0),
    // no parity, buffer mode (TFBM = 0, one byte per transfer), TX enabled.
    u->UARTCR = LINFLEXD_UARTCR_UART_MASK;
    u->UARTCR = LINFLEXD_UARTCR_UART_MASK | LINFLEXD_UARTCR_WL0_MASK | LINFLEXD_UARTCR_TxEn_MASK;
    // Baud = clock / (16 * (IBR + FBR / 16)): 48 MHz / 115200 / 16 = 26.04,
    // so IBR 26 and FBR round(0.04 * 16) = 1.
    const uint32_t div16 = (ASI_CONSOLE_CLOCK_HZ + (ASI_CONSOLE_BAUD / 2U)) / ASI_CONSOLE_BAUD;
    u->LINIBRR = div16 / 16U;
    u->LINFBRR = div16 % 16U;
    // Leave initialisation mode.
    u->LINCR1 &= ~LINFLEXD_LINCR1_INIT_MASK;
    s_console_ready = 1U;
}

static void console_putc(char c) {
    LINFLEXD_Type *const u = ASI_CONSOLE_UART;
    if (!s_console_ready) {
        return;
    }
    u->BDRL = (uint32_t)(uint8_t)c;
    // Data transmission complete (DTFTFF), cleared by writing 1. Bounded, so a
    // dead UART slows the image down instead of hanging it.
    for (uint32_t t = 0U; t < 200000U; ++t) {
        if ((u->UARTSR & LINFLEXD_UARTSR_DTFTFF_MASK) != 0U) {
            break;
        }
    }
    u->UARTSR = LINFLEXD_UARTSR_DTFTFF_MASK;
}

// The RAM log: every console byte, readable over JTAG with no serial cable
// (scripts/s32-console-log.sh). It lives in the non-cacheable SRAM
// (`.mcal_bss_no_cacheable`, 0x3180_0000, non-cacheable in the MPU table), so
// a debugger reading physical memory while the core runs sees what the core
// wrote, not a stale line behind the write-back D-cache.
//
// Layout, read by the script: `magic` (ASI_CONSOLE_LOG_MAGIC once set up),
// `written` (bytes ever written, so the newest byte is at
// `(written - 1) % ASI_CONSOLE_LOG_BYTES`; it wraps after 4 GiB), then the
// ring. Set up on first use rather than trusting the startup code to zero the
// section. Not locked: tasks that write at once may interleave, as on the UART.
#define ASI_CONSOLE_LOG_BYTES  16384U
#define ASI_CONSOLE_LOG_MAGIC  0x41534931UL  // "ASI1"

typedef struct {
    volatile uint32_t magic;
    volatile uint32_t written;
    volatile char ring[ASI_CONSOLE_LOG_BYTES];
} asi_console_log_t;

__attribute__((section(".mcal_bss_no_cacheable"), used, aligned(64)))
asi_console_log_t asi_console_log;

static void console_log_putc(char c) {
    if (asi_console_log.magic != ASI_CONSOLE_LOG_MAGIC) {
        asi_console_log.written = 0U;
        asi_console_log.magic = ASI_CONSOLE_LOG_MAGIC;
    }
    const uint32_t n = asi_console_log.written;
    asi_console_log.ring[n % ASI_CONSOLE_LOG_BYTES] = c;
    asi_console_log.written = n + 1U;
}

static void console_write(const char *buf, int len) {
    for (int i = 0; i < len; ++i) {
        console_log_putc(buf[i]);
        if (buf[i] == '\n') {
            console_putc('\r');
        }
        console_putc(buf[i]);
    }
}

void asi_s32z2_console_puts(const char *s) {
    console_write(s, (int)strlen(s));
}

// nano-ros's FreeRTOS family reports through this hook (task census, sched
// task notices).
void nros_board_freertos_console_write(const char *s) {
    asi_s32z2_console_puts(s);
}

// nano-ros's shared lwIP arch/cc.h (nros_freertos_family_cc.h) names this in
// LWIP_PLATFORM_ASSERT. On this board it is the UART, not semihosting.
void semihosting_write0(const char *s) {
    asi_s32z2_console_puts(s);
}

/* ---- Bring-up ------------------------------------------------------------- */

// The S32CT clock configuration sets up COREPLL and the partition clocks but
// has no selector for RTU0_CORE_CLK, so Clock_Ip_Init() leaves the RTU0 core
// CGM mux (IP_RTU0__MC_CGM->MUX_0) at its reset source, FIRC = 48 MHz: a ~16x
// under-clock the legacy lane measured on the MPC cycle. COREPLL_DFS0 reads
// 800 MHz (CGM selector source 11) and Clock_Ip_Init already provisioned the
// RTU0 SRAM wait states for 800 MHz, so switch the mux glitchlessly here.
#define RTU0_MC_CGM_MUX_0_CSC      0x762C0300UL
#define RTU0_MC_CGM_MUX_0_CSS      0x762C0304UL
#define RTU0_MC_CGM_MUX_0_DC_0     0x762C0308UL
#define RTU0_CORE_SRC_COREPLL_DFS0 11U
#define RTU0_CGM_REG32(a)          (*(volatile uint32_t *)(a))

static void rtu0_core_clock_to_800mhz(void) {
    if (((RTU0_CGM_REG32(RTU0_MC_CGM_MUX_0_CSS) >> 24) & 0x3FU) == RTU0_CORE_SRC_COREPLL_DFS0) {
        return;
    }
    for (int attempt = 0; attempt < 4; ++attempt) {
        RTU0_CGM_REG32(RTU0_MC_CGM_MUX_0_CSC) = (RTU0_CORE_SRC_COREPLL_DFS0 << 24) | (1U << 2);
        for (int t = 0; t < 200000; ++t) {
            if ((RTU0_CGM_REG32(RTU0_MC_CGM_MUX_0_CSS) & 0x10000U) == 0U) {
                break;
            }
        }
        if (((RTU0_CGM_REG32(RTU0_MC_CGM_MUX_0_CSS) >> 24) & 0x3FU) ==
            RTU0_CORE_SRC_COREPLL_DFS0) {
            break;
        }
    }
    RTU0_CGM_REG32(RTU0_MC_CGM_MUX_0_DC_0) = 0x80000000U; /* DE=1, DIV=0: /1 */
}

extern uint32_t __wrap_read_SCTLR(void);

// Called by c/board_entry.c's main(), after NXP's startup and SystemInit
// (MPU, caches, FPU) and before the scheduler starts.
void asi_s32z2_board_init(void) {
    (void)Clock_Ip_Init(&Clock_Ip_aClockConfig[0U]);
    rtu0_core_clock_to_800mhz();
    console_init();
    // NETC ETH0 RGMII + PHY control pins. Without them the MAC<->PHY pins stay
    // at their reset function and the wire is dead in both directions.
    (void)Siul2_Port_Ip_Init(NUM_OF_CONFIGURED_PINS_PortContainer_0_VS_0,
                             g_pin_mux_InitConfigArr_PortContainer_0_VS_0);

    asi_s32z2_console_puts("\nasi-s32z270-rtd: S32Z270 RTU0 R52, FreeRTOS + nano-ros\n");
    // Ground truth for this boot's L1 cache state (SystemInit's Core_Cache_Init
    // is compile-time gated): SCTLR.I is bit 12, SCTLR.C bit 2.
    const uint32_t sctlr = __wrap_read_SCTLR();
    asi_s32z2_console_puts((sctlr & (1UL << 12)) ? "asi-s32z270-rtd: I-cache on\n"
                                                 : "asi-s32z270-rtd: I-cache OFF\n");
    asi_s32z2_console_puts((sctlr & (1UL << 2)) ? "asi-s32z270-rtd: D-cache on\n"
                                                : "asi-s32z270-rtd: D-cache OFF\n");
}

/* ---- newlib ---------------------------------------------------------------- */

int _write(int fd, const char *buf, int len) {
    if (fd != 1 && fd != 2) {
        errno = EBADF;
        return -1;
    }
    console_write(buf, len);
    return len;
}

int _close(int fd) {
    (void)fd;
    errno = EBADF;
    return -1;
}

int _lseek(int fd, int off, int whence) {
    (void)fd;
    (void)off;
    (void)whence;
    errno = EBADF;
    return -1;
}

int _read(int fd, char *buf, int len) {
    (void)fd;
    (void)buf;
    (void)len;
    errno = EBADF;
    return -1;
}

int _fstat(int fd, struct stat *st) {
    if (st != NULL && (fd == 1 || fd == 2)) {
        memset(st, 0, sizeof(*st));
        st->st_mode = S_IFCHR;
        return 0;
    }
    errno = EBADF;
    return -1;
}

int _isatty(int fd) {
    return (fd == 1 || fd == 2) ? 1 : 0;
}

int _getpid(void) {
    return 1;
}

int _kill(int pid, int sig) {
    (void)pid;
    (void)sig;
    errno = EINVAL;
    return -1;
}

void _exit(int status) {
    (void)status;
    taskDISABLE_INTERRUPTS();
    for (;;) {
    }
}

int _open(const char *path, int flags, int mode) {
    (void)path;
    (void)flags;
    (void)mode;
    errno = ENOENT;
    return -1;
}

// newlib's own malloc serves only what reaches it directly (libc internals,
// stdio buffers): C++ allocation goes to the heap_4 pool (c/operator_new.cpp)
// and nano-ros, Cyclone DDS and lwIP allocate through pvPortMalloc. NXP's
// script leaves newlib a 4 KiB heap, so give it a static one: 16 KiB. On
// the S32Z280-400EVB its high-water (__malloc_max_sbrked_mem) was 5,424 B
// after a closed-loop drive (phase 16, E8); it was 64 KiB.
#define ASI_NEWLIB_HEAP_BYTES (16U * 1024U)
static uint8_t s_newlib_heap[ASI_NEWLIB_HEAP_BYTES] __attribute__((aligned(8)));

void *_sbrk(intptr_t incr) {
    static size_t used;
    if (incr < 0 || used + (size_t)incr > sizeof(s_newlib_heap)) {
        errno = ENOMEM;
        return (void *)-1;
    }
    void *prev = &s_newlib_heap[used];
    used += (size_t)incr;
    return prev;
}

/* ---- FreeRTOS ---------------------------------------------------------------- */

// heap_4's pool, in int_sram (ld/heap_in_sram.ld); NOLOAD, so it costs the ELF
// nothing. configAPPLICATION_ALLOCATED_HEAP is 1 in config/FreeRTOSConfig.h.
uint8_t ucHeap[configTOTAL_HEAP_SIZE] __attribute__((section(".freertos_heap"), aligned(8)));

static void console_put_uint(unsigned long v) {
    char buf[12];
    char *p = buf + sizeof(buf) - 1;
    *p = '\0';
    do {
        *--p = (char)('0' + (v % 10U));
        v /= 10U;
    } while (v != 0U);
    asi_s32z2_console_puts(p);
}

void freertos_assert_failed(const char *file, int line) {
    taskDISABLE_INTERRUPTS();
    asi_s32z2_console_puts("FreeRTOS ASSERT FAILED: ");
    asi_s32z2_console_puts(file);
    asi_s32z2_console_puts(":");
    console_put_uint((unsigned long)line);
    asi_s32z2_console_puts("\n");
    for (;;) {
    }
}

#if (configSUPPORT_STATIC_ALLOCATION == 1)
static StaticTask_t s_idle_tcb;
static StackType_t s_idle_stack[configMINIMAL_STACK_SIZE];

void vApplicationGetIdleTaskMemory(StaticTask_t **tcb, StackType_t **stack,
                                   configSTACK_DEPTH_TYPE *depth) {
    *tcb = &s_idle_tcb;
    *stack = s_idle_stack;
    *depth = configMINIMAL_STACK_SIZE;
}

#if (configUSE_TIMERS == 1)
static StaticTask_t s_timer_tcb;
static StackType_t s_timer_stack[configTIMER_TASK_STACK_DEPTH];

void vApplicationGetTimerTaskMemory(StaticTask_t **tcb, StackType_t **stack,
                                    configSTACK_DEPTH_TYPE *depth) {
    *tcb = &s_timer_tcb;
    *stack = s_timer_stack;
    *depth = configTIMER_TASK_STACK_DEPTH;
}
#endif
#endif

void vApplicationMallocFailedHook(void) {
    taskDISABLE_INTERRUPTS();
    asi_s32z2_console_puts("*** MALLOC FAILED ***\n");
    for (;;) {
    }
}

void vApplicationStackOverflowHook(TaskHandle_t task, char *name) {
    (void)task;
    taskDISABLE_INTERRUPTS();
    asi_s32z2_console_puts("*** STACK OVERFLOW: ");
    asi_s32z2_console_puts(name != NULL ? name : "?");
    asi_s32z2_console_puts(" ***\n");
    for (;;) {
    }
}

void vApplicationIdleHook(void) {
    __asm__ volatile("wfi");
}

#if (configUSE_TICK_HOOK == 1)
void vApplicationTickHook(void) {
}
#endif

// generic_timer.c registers SysTick_Handler as the physical-timer ISR; the
// port's tick handler is xPortSysTickHandler.
extern void xPortSysTickHandler(void);
void SysTick_Handler(void) {
    xPortSysTickHandler();
}

// A flat image has no crt0, so nothing runs .init_array unless the board does
// (ld/init_array.ld places it). Idempotent; c/board_entry.c calls it before
// app_main.
void nros_board_freertos_run_init_array(void) {
    extern void (*__preinit_array_start[])(void);
    extern void (*__preinit_array_end[])(void);
    extern void (*__init_array_start[])(void);
    extern void (*__init_array_end[])(void);
    static uint8_t done;
    if (done) {
        return;
    }
    done = 1U;
    for (void (**f)(void) = __preinit_array_start; f < __preinit_array_end; ++f) {
        (*f)();
    }
    for (void (**f)(void) = __init_array_start; f < __init_array_end; ++f) {
        (*f)();
    }
}

__attribute__((weak)) void nros_trace_scheduler_started(void) {}
__attribute__((weak)) void nros_trace_trigger_and_dump(void) {}
