// Copyright (c) 2026, Arm Limited and contributors.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal EthIf / OsIf glue for the NETC <-> lwIP datapath.
//
// The RTD NETC driver (Eth_43_NETC.c / Eth_43_NETC_Ipw.c) reports received
// frames and completed transmissions through the AUTOSAR EthIf upper-layer
// callbacks EthIf_RxIndication() / EthIf_TxConfirmation(). In a full AUTOSAR
// stack those live in EthIf.c, which classifies the frame and forwards it to
// the TcpIp layer. The NXP RTD lwIP port short-circuits that: its eth_port.c
// implements Tcpip_RxIndication() / Tcpip_TxConfirmation() (which push the
// frame into lwIP via netif->input). We build no EthIf.c and S32CT generates
// none, so we provide a thin pass-through bridge here. The argument lists are
// identical, and the driver already hands EthIf_RxIndication the payload
// pointer + length that Tcpip_RxIndication expects (it backs the pointer up by
// the Ethernet-header offset internally).
//
// OsIf_TimeDelay() is referenced by eth_port.c's poll thread (poll mode only)
// but is not shipped by this RTD's BaseNXP OsIf; it is defined below.

#include "EthIf.h"      // EthIf_* prototypes + Eth_FrameType/Eth_BufIdxType/etc.

#include "FreeRTOS.h"
#include "task.h"

// Defined in the NXP RTD lwIP port (eth_port.c); no public header declares them.
extern void Tcpip_RxIndication(uint8 CtrlIdx,
                               Eth_FrameType FrameType,
                               boolean IsBroadcast,
                               const uint8 *PhysAddrPtr,
                               const uint8 *DataPtr,
                               uint16 LenByte);
extern void Tcpip_TxConfirmation(uint8 CtrlIdx,
                                 Eth_BufIdxType BufIdx,
                                 Std_ReturnType Result);

void EthIf_RxIndication(uint8 CtrlIdx,
                        Eth_FrameType FrameType,
                        boolean IsBroadcast,
                        const uint8 *PhysAddrPtr,
                        const Eth_DataType *DataPtr,
                        uint16 LenByte) {
    Tcpip_RxIndication(CtrlIdx, FrameType, IsBroadcast, PhysAddrPtr,
                       (const uint8 *)DataPtr, LenByte);
}

void EthIf_TxConfirmation(uint8 CtrlIdx,
                          Eth_BufIdxType BufIdx,
                          Std_ReturnType Result) {
    Tcpip_TxConfirmation(CtrlIdx, BufIdx, Result);
}

// The driver also signals controller mode transitions (Eth_SetControllerMode);
// lwIP does not need it, so absorb it.
void EthIf_CtrlModeIndication(uint8 CtrlIdx, Eth_ModeType CtrlMode) {
    (void)CtrlIdx;
    (void)CtrlMode;
}

// eth_port.c poll thread: OsIf_TimeDelay(1) between Eth_Receive sweeps; it is
// the only caller. With ASI_S32Z2_NETC_IRQ the sweep instead waits for the
// NETC RX or TX interrupt (delivered as MSI-X through the RTU0 MRU, see
// asi_s32z2_netc_irq_init below), with a fallback timeout (100 ms) in
// case an interrupt is missed. Without it, it sleeps the requested time as before.
#ifndef ASI_S32Z2_NETC_IRQ_FALLBACK_MS
#define ASI_S32Z2_NETC_IRQ_FALLBACK_MS 100u
#endif
static TaskHandle_t volatile s_netc_waiter;
static volatile int s_netc_irq_on;

// Counters for the JTAG (peek) and for tuning; never reset.
volatile uint32_t asi_s32z2_netc_rx_irqs;      // RX ring interrupts
volatile uint32_t asi_s32z2_netc_tx_irqs;      // TX ring interrupts
volatile uint32_t asi_s32z2_netc_wakes;        // poll-thread wakes by notification
volatile uint32_t asi_s32z2_netc_wake_timeouts; // poll-thread wakes by the fallback
volatile uint32_t asi_s32z2_netc_mru_irqs;     // MRU interrupt entries
volatile uint64_t asi_s32z2_netc_mru_cycles;   // CPU cycles spent in the MRU interrupt

void OsIf_TimeDelay(uint32 milliseconds) {
    if (s_netc_irq_on) {
        if (s_netc_waiter == NULL) {
            s_netc_waiter = xTaskGetCurrentTaskHandle();
        }
        if (ulTaskNotifyTake(pdTRUE, pdMS_TO_TICKS(ASI_S32Z2_NETC_IRQ_FALLBACK_MS)) != 0u) {
            asi_s32z2_netc_wakes++;
        } else {
            asi_s32z2_netc_wake_timeouts++;
        }
        return;
    }
    vTaskDelay(pdMS_TO_TICKS(milliseconds));
}

// Called by the NETC driver from the MRU interrupt (Netc_Eth_Ip_MSIX_Rx/Tx,
// which clear the SI's interrupt status first): wake the poll thread, which
// does all the driver work (receive, re-arm, TX confirmation) in task
// context, under the locking eth_port.c's patches rely on.
static void netc_wake_from_isr(void) {
    TaskHandle_t t = s_netc_waiter;
    if (t != NULL) {
        BaseType_t woken = pdFALSE;
        vTaskNotifyGiveFromISR(t, &woken);
        portYIELD_FROM_ISR(woken);
    }
}

// The RX ring's interrupt callback (the generated PB config names it). The
// driver is built with ETH_43_NETC_RX_IRQ_ENABLED=STD_OFF, so it neither
// compiles its own (which would receive in the ISR) nor calls Eth_Receive
// here: the poll thread drains the ring.
void Eth_43_NETC_RxIrqCallback(const uint8 CtrlIdx, const uint8 DMAChannel) {
    (void)CtrlIdx;
    (void)DMAChannel;
    asi_s32z2_netc_rx_irqs++;
    netc_wake_from_isr();
}

// The TX rings' interrupt callback, -Wl,--wrap'ed: the driver's own (TX IRQ
// is STD_ON in the generated config) would confirm transmissions in the ISR,
// racing the poll thread's locked Eth_TxConfirmation (eth_port.c patch #10).
void __wrap_Eth_43_NETC_TxIrqCallback(const uint8 CtrlIdx, const uint8 DMAChannel) {
    (void)CtrlIdx;
    (void)DMAChannel;
    asi_s32z2_netc_tx_irqs++;
    netc_wake_from_isr();
}

#ifdef ASI_S32Z2_NETC_IRQ
#include "Mru_Ip.h"
extern const Mru_Ip_ConfigType Mru_Ip_HWUnitConfig_RTU0_MRU0; /* Mru_Ip_Cfg.c (S32CT) */
extern void Mru_Ip_RTU0_MRU0_Int0_IRQHandler(void);
extern void Core_registerIsrHandler(uint16 irq_id, void (*isr_handler)(void));
extern void Core_enableIsrSource(uint16 id, uint8 prio);

// The NETC posts its RX and TX MSI-X messages to RTU0 MRU0 mailboxes (the
// S32CT configuration: CH2_MB1 for RX, CH1_MB0 for TX), and the MRU raises
// RTU_MRU0_INT0 on this core. Call after Eth_43_NETC_Init (which programs the
// SI's MSI-X table and ring interrupt enables). GIC priority 2: below the
// tick (1), inside configMAX_SYSCALL_INTERRUPT_PRIORITY, so the handler may
// use the FromISR API and stays masked inside critical sections.
#ifdef ASI_S32Z2_NETC_STATS
#include <stdio.h>
// Print the counters every 10 s (ASI_S32Z2_NETC_STATS, a tuning aid).
static void netc_stats_task(void *arg) {
    (void)arg;
    for (;;) {
        vTaskDelay(pdMS_TO_TICKS(10000));
        printf("asi-s32z270-rtd: netc t=%lu ms mru=%lu mru_us=%lu rx_irq=%lu tx_irq=%lu wakes=%lu timeouts=%lu\n",
               (unsigned long)(xTaskGetTickCount() * portTICK_PERIOD_MS),
               (unsigned long)asi_s32z2_netc_mru_irqs,
               (unsigned long)(asi_s32z2_netc_mru_cycles / 800u),
               (unsigned long)asi_s32z2_netc_rx_irqs, (unsigned long)asi_s32z2_netc_tx_irqs,
               (unsigned long)asi_s32z2_netc_wakes, (unsigned long)asi_s32z2_netc_wake_timeouts);
    }
}
#endif

static inline uint32_t ccnt(void) {
    uint32_t v;
    __asm__ volatile("mrc p15, 0, %0, c9, c13, 0" : "=r"(v));
    return v;
}

// The MRU interrupt, counted and timed (PMCCNTR, enabled below).
static void mru_isr_counted(void) {
    const uint32_t t0 = ccnt();
    Mru_Ip_RTU0_MRU0_Int0_IRQHandler();
    asi_s32z2_netc_mru_cycles += (uint32_t)(ccnt() - t0);
    asi_s32z2_netc_mru_irqs++;
}

void asi_s32z2_netc_irq_init(void) {
    {   /* PMU cycle counter on (E), every cycle (D clear), counter enabled. */
        uint32_t pmcr;
        __asm__ volatile("mrc p15, 0, %0, c9, c12, 0" : "=r"(pmcr));
        pmcr = (pmcr | 1u) & ~(1u << 3);
        __asm__ volatile("mcr p15, 0, %0, c9, c12, 0" ::"r"(pmcr));
        __asm__ volatile("mcr p15, 0, %0, c9, c12, 1" ::"r"(1u << 31));
        __asm__ volatile("isb" ::: "memory");
    }
    Mru_Ip_Init(&Mru_Ip_HWUnitConfig_RTU0_MRU0);
    Core_registerIsrHandler((uint16)RTU_MRU0_INT0_IRQn, mru_isr_counted);
    Core_enableIsrSource((uint16)RTU_MRU0_INT0_IRQn, 2u);
    s_netc_irq_on = 1;
#ifdef ASI_S32Z2_NETC_STATS
    (void)xTaskCreate(netc_stats_task, "netcstat", 2048, NULL, 1, NULL);
#endif
}
#endif
