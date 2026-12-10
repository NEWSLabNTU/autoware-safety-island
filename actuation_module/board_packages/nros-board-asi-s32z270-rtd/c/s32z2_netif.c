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
    // Eth_T_EnableIRQs() is deliberately not called: poll mode.
    printf("asi-s32z270-rtd: initialising NETC...\n");
    OsIf_Init(NULL_PTR);
    EthSwt_43_NETC_Init(NULL_PTR);
    Eth_43_NETC_Init(NULL_PTR);
    s32z2_enable_eth0_rx_clock();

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
    return 0;
}

void nros_board_poll_netif(void) {
    // Poll-mode RX is serviced by eth_port.c's own thread.
}
