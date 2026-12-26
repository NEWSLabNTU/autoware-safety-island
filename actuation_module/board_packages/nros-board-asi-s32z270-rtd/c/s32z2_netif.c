// Copyright (c) 2026, Arm Limited and contributors.
// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// The NETC ethernet netif of the asi-s32z270-rtd board: the strong
// `nros_board_register_netif` / `nros_board_poll_netif` that nano-ros's FreeRTOS
// network glue (nros-board-freertos/c/network_glue.c) calls.
//
// The bring-up is the hardware-proven sequence of the legacy lane's
// `lwip_bringup.c` (upstream actuation_module/freertos_s32z2), with two changes
// the nano-ros entry dictates:
//
//   * nano-ros's `nros_freertos_init_network` has already run `tcpip_init`
//     before it calls this function, so it is not run again here (a second
//     tcpip_init re-initialises the stack and hangs);
//   * the address, netmask and gateway are the image's (NROS_APP_CONFIG,
//     handed in by the caller), not compile-time strings.
//
// RX runs in POLL mode (ETH_43_NETC_RX_IRQ_ENABLED=STD_OFF, set by the board's
// CMake module): eth_port.c's own poll thread drains the BD ring, so
// `nros_board_poll_netif` has nothing to do.

#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "FreeRTOS.h"
#include "task.h"

#include "lwip/etharp.h"
#include "lwip/ip4_addr.h"
#include "lwip/netif.h"
#include "lwip/tcpip.h"

#include "EthSwt_43_NETC.h"
#include "Eth_43_NETC.h"
#include "OsIf.h"

// NXP-provided NETC <-> lwIP glue from
// $LWIP_PATH/code/ports/netif/ethif/rtd/generic/eth_port.c (built patched).
extern err_t ethif_ethernetif_init(struct netif *netif);

static struct netif s_netif;

#define NETC_REG32(a) (*(volatile uint32_t *)(uintptr_t)(a))

// Enable the NETC ETH0 RX RGMII clock (MC_CGM_1 MUX_7, source ETH0_EXT_RX_CLK =
// the PHY's RXC). Clock_Ip_Init selects the source but leaves the mux switch
// incomplete (SELSTAT stuck at 0) and the divider disabled, because the PHY's
// RXC is not toggling that early in boot. Re-trigger the switch (keep SELCTL,
// set CLK_SW bit2; poll SWIP clear) and enable the divider (DE=1, DIV=0 => /1).
// Without it the MAC RX state machine has no clock and receives 0 frames while
// TX (SoC-sourced TXC) works.
//
// The switch only takes while the PHY's RXC is toggling, i.e. after the PHY has
// link. From a cold start the PHY is still autonegotiating (~2-3 s) when
// bring-up reaches this point, so verify SELSTAT==SELCTL and retry with a delay
// until the switch takes (up to ~10 s).
#define MC_CGM_1_MUX_7_CSC 0x408304C0U
#define MC_CGM_1_MUX_7_CSS 0x408304C4U
#define MC_CGM_1_MUX_7_DC0 0x408304C8U
static void s32z2_enable_eth0_rx_clock(void) {
    const uint32_t selctl = (NETC_REG32(MC_CGM_1_MUX_7_CSC) >> 24) & 0x3FU;
    uint32_t css = 0U;
    for (int attempt = 0; attempt < 100; ++attempt) {
        uint32_t csc = NETC_REG32(MC_CGM_1_MUX_7_CSC);
        NETC_REG32(MC_CGM_1_MUX_7_CSC) = (csc & 0x3F000000U) | 0x4U; /* keep SELCTL, set CLK_SW */
        for (int t = 0; t < 200000; ++t) { /* wait for SWIP (CSS bit16) to clear */
            if ((NETC_REG32(MC_CGM_1_MUX_7_CSS) & 0x10000U) == 0U) {
                break;
            }
        }
        css = NETC_REG32(MC_CGM_1_MUX_7_CSS);
        if (((css >> 24) & 0x3FU) == selctl) {
            break; /* SELSTAT == SELCTL */
        }
        vTaskDelay(pdMS_TO_TICKS(100));
    }
    printf("asi-s32z270-rtd: eth0 RX clock mux CSS=0x%08lx (%s)\n", (unsigned long)css,
           (((css >> 24) & 0x3FU) == selctl) ? "switched" : "FAILED - RX will be dead");
    NETC_REG32(MC_CGM_1_MUX_7_DC0) = 0x80000000U; /* DE=1, DIV=0 (/1) */
    for (volatile int i = 0; i < 20000; ++i) {
    }
}

#ifdef ASI_S32Z2_NETC_DIAG
// Every 5 s: ENETC0 SI0 Tx/Rx BD ring 0 registers and switch port 0's MAC
// counters, read by the core (the debug probe cannot reach NETC). For chasing
// a datapath that stops; off by default (ASI_S32Z2_NETC_DIAG).
#define SI0_BASE 0x74B00000U
#define SW0_MAC0_BASE 0x74A05000U
#define SW0_P0_BASE 0x74A04000U
#define SW0_P2_BASE 0x74A0C000U
#define ENETC0_PORT_BASE 0x74B14000U
#define ENETC0_BASE 0x74B10000U
static void s32z2_netc_diag_task(void *arg) {
    (void)arg;
    for (;;) {
        vTaskDelay(pdMS_TO_TICKS(5000));
        printf("netc-diag: tx pi/ci r0 %lu/%lu r1 %lu/%lu r2 %lu/%lu r3 %lu/%lu sr0-3 %lx %lx %lx %lx"
               " | rx0 sr=%lx pi=%lu ci=%lu | mac0 tfrm=%lu terr=%lu rfrm=%lu rerr=%lu rdrp=%lu rxpf=%lu\n",
               (unsigned long)NETC_REG32(SI0_BASE + 0x8018U), (unsigned long)NETC_REG32(SI0_BASE + 0x801CU),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8218U), (unsigned long)NETC_REG32(SI0_BASE + 0x821CU),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8418U), (unsigned long)NETC_REG32(SI0_BASE + 0x841CU),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8618U), (unsigned long)NETC_REG32(SI0_BASE + 0x861CU),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8004U), (unsigned long)NETC_REG32(SI0_BASE + 0x8204U),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8404U), (unsigned long)NETC_REG32(SI0_BASE + 0x8604U),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8104U),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8118U),
               (unsigned long)NETC_REG32(SI0_BASE + 0x810CU),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x220U),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x238U),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x120U),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x138U),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x158U),
               (unsigned long)NETC_REG32(SW0_MAC0_BASE + 0x118U));
        printf("netc-diag: discards sw0p0 rx=%lu(%08lx) br=%lu(%08lx) | sw0p2 tx=%lu(%08lx) br=%lu(%08lx)"
               " | enetc rx=%lu(%08lx) | si0 rbdcr0=%lu\n",
               (unsigned long)NETC_REG32(SW0_P0_BASE + 0x1C0U), (unsigned long)NETC_REG32(SW0_P0_BASE + 0x1C8U),
               (unsigned long)NETC_REG32(SW0_P0_BASE + 0x580U), (unsigned long)NETC_REG32(SW0_P0_BASE + 0x588U),
               (unsigned long)NETC_REG32(SW0_P2_BASE + 0x1E0U), (unsigned long)NETC_REG32(SW0_P2_BASE + 0x1E8U),
               (unsigned long)NETC_REG32(SW0_P2_BASE + 0x580U), (unsigned long)NETC_REG32(SW0_P2_BASE + 0x588U),
               (unsigned long)NETC_REG32(ENETC0_PORT_BASE + 0x1C0U), (unsigned long)NETC_REG32(ENETC0_PORT_BASE + 0x1C8U),
               (unsigned long)NETC_REG32(SI0_BASE + 0x8180U));
        printf("netc-diag: si0 simr=%08lx sisr=%08lx | pmr=%08lx | port pcr=%08lx por=%08lx psr=%08lx\n",
               (unsigned long)NETC_REG32(SI0_BASE + 0x0U), (unsigned long)NETC_REG32(SI0_BASE + 0x4U),
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x10U),
               (unsigned long)NETC_REG32(ENETC0_PORT_BASE + 0x10U), (unsigned long)NETC_REG32(ENETC0_PORT_BASE + 0x100U),
               (unsigned long)NETC_REG32(ENETC0_PORT_BASE + 0x104U));
        printf("netc-diag: psi pmmr=%08lx si0 mac=%08lx:%08lx cfgr0=%08lx umhf=%08lx:%08lx mmhf=%08lx:%08lx\n",
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x200U),
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x2000U), (unsigned long)NETC_REG32(ENETC0_BASE + 0x2004U),
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x2010U),
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x2050U), (unsigned long)NETC_REG32(ENETC0_BASE + 0x2054U),
               (unsigned long)NETC_REG32(ENETC0_BASE + 0x2058U), (unsigned long)NETC_REG32(ENETC0_BASE + 0x205CU));
    }
}
#endif

static void ip4_from_bytes(ip4_addr_t *out, const uint8_t b[4]) {
    IP4_ADDR(out, b[0], b[1], b[2], b[3]);
}

// Bench note (2026-06-12, legacy lane): do NOT read the port MAC RMON counters
// from this firmware. Both Eth_43_NETC_GetRxStats(0,..) and
// EthSwt_43_NETC_GetRxStats(0, port,..) data-abort on this part, and the abort
// handler is a spin.
int nros_board_register_netif(const uint8_t mac[6], const uint8_t ip[4],
                              const uint8_t netmask[4], const uint8_t gw[4]) {
    // The MAC comes from the S32CT NETC configuration (the PB config's station
    // address), as on the legacy lane; the image's MAC is not applied.
    (void)mac;

    // Initialise the NETC switch and controller BEFORE netif_add() (netif_add ->
    // ethif_ethernetif_init -> ethif_low_level_init only sets the controller
    // ACTIVE and assumes the BD rings, SI and MAC are configured). Runs in this
    // task's context so the driver's OsIf timeout loops have a live tick.
    // RX is drained by eth_port.c's poll thread; with ASI_S32Z2_NETC_IRQ the NETC
    // interrupts (through the MRU) wake it instead of a 1 ms sleep.
    printf("asi-s32z270-rtd: initialising NETC...\n");
    OsIf_Init(NULL_PTR);
    EthSwt_43_NETC_Init(NULL_PTR);
    Eth_43_NETC_Init(NULL_PTR);
#ifdef ASI_S32Z2_NETC_IRQ
    {
        extern void asi_s32z2_netc_irq_init(void); /* c/ethif_shim.c */
        asi_s32z2_netc_irq_init();
    }
#endif
    s32z2_enable_eth0_rx_clock();
    // Accept broadcast (and multicast) on SI0. The S32CT configuration leaves
    // SI0's multicast hash filter empty and the driver keeps lwIP's multicast
    // joins out of it, so broadcast frames were discarded at the ENETC port
    // (PRXDCRR0 SIFDR): ARP requests never arrived, and once a host's ARP
    // entry for the board went stale it could not reach the board again.
    NETC_REG32(0x74B10000U + 0x2058U) = 0xFFFFFFFFU; // PSIMMHFR0, SI0
    NETC_REG32(0x74B10000U + 0x205CU) = 0xFFFFFFFFU; // PSIMMHFR1, SI0

    ip4_addr_t ipaddr, mask, gateway;
    ip4_from_bytes(&ipaddr, ip);
    ip4_from_bytes(&mask, netmask);
    ip4_from_bytes(&gateway, gw);

    LOCK_TCPIP_CORE();
    struct netif *added = netif_add(&s_netif, &ipaddr, &mask, &gateway, NULL,
                                    ethif_ethernetif_init, tcpip_input);
    if (added != NULL) {
        netif_set_default(&s_netif);
        netif_set_up(&s_netif);
    }
    UNLOCK_TCPIP_CORE();
    if (added == NULL) {
        printf("asi-s32z270-rtd: netif_add failed\n");
        return -3;
    }

    char ip_str[16];
    ip4addr_ntoa_r(netif_ip4_addr(&s_netif), ip_str, sizeof(ip_str));
    printf("asi-s32z270-rtd: NETC up, static IP %s\n", ip_str);

    // Announce ourselves so peers learn our IP->MAC without having to solicit.
    LOCK_TCPIP_CORE();
    etharp_gratuitous(&s_netif);
    UNLOCK_TCPIP_CORE();
#ifdef ASI_S32Z2_NETC_DIAG
    (void)xTaskCreate(s32z2_netc_diag_task, "netc_diag", 1024, NULL, 1, NULL);
#endif
    return 0;
}

void nros_board_poll_netif(void) {
    // Poll-mode RX is serviced by eth_port.c's own thread.
}
