/*
 * Copyright (c) 2026, NEWSLab NTU.
 * SPDX-License-Identifier: Apache-2.0
 *
 * lwIP options of the asi-s32z270-rtd board: nano-ros's shared FreeRTOS
 * lwIP options (BSD sockets, IGMP, per-thread netconn semaphores: what Cyclone
 * DDS on nano-ros needs), plus what NXP's NETC<->lwIP glue (eth_port.c) needs.
 * Those are taken from the S32 Config Tools lwipopts.h of NXP's lwIP example,
 * which is NOT on this board's include path (the board's CMake module stages
 * the generated headers without it).
 */
#ifndef ASI_S32Z270_RTD_LWIPOPTS_H
#define ASI_S32Z270_RTD_LWIPOPTS_H

#include <stdint.h>

/* The heap TX pbufs come from: eth_port.c sends PBUF_RAM frames, and a
 * Cyclone DDS trajectory goes out as ~10 back-to-back datagrams. */
#define MEM_SIZE 65535

#include "nros_freertos_family_lwipopts.h"

/* ---- What eth_port.c needs ---- */
/* RX frames are zero-copy custom pbufs over the driver's receive buffers; the
 * pbuf carries the buffer it must hand back to the driver when freed. */
#define LWIP_SUPPORT_CUSTOM_PBUF 1
#define LWIP_PBUF_CUSTOM_DATA    uint8_t *rx_buf;
/* One contiguous buffer per TX frame (the NETC TX path takes one). */
#define LWIP_NETIF_TX_SINGLE_PBUF 1
/* The driver's DMA buffers and descriptors are 16-byte aligned. */
#undef MEM_ALIGNMENT
#define MEM_ALIGNMENT 16

/* The per-socket receive notification is a nano-ros lwIP fork addition (for
 * the XRCE transport); NXP's lwIP 2.2.1 does not have it. */
#undef LWIP_SOCKET_RX_NOTIFY
#define LWIP_SOCKET_RX_NOTIFY 0

/* netif_add and the gratuitous ARP run from the app task under the core lock
 * (c/s32z2_netif.c), as on NXP's configuration. */
#undef LWIP_TCPIP_CORE_LOCKING
#define LWIP_TCPIP_CORE_LOCKING 1

/* eth_port.c's RX poll thread: NXP's stack size (bytes), and a priority in
 * nano-ros's FreeRTOS transport band (4, with tcpip_thread and the timer
 * task), above every sched task nano-ros allocates (app pool 1-3). The poll
 * thread is the only thing that frees NETC receive descriptors: it copies
 * each frame into a PBUF_POOL pbuf (eth_port.c patch #9) and re-arms the
 * descriptor. At NXP's priority 1 it ran only when the control tier (3, 70 to
 * 110 ms per MPC + PID cycle on the S32Z) and Cyclone's threads were idle,
 * the 16-descriptor ring filled, and NETC discarded about 30 % of received
 * frames (SI0 RBDCR0: 3827 of 12809 over one planning-simulator drive).
 * Lost trajectory fragments latched SI_STOP on a stale trajectory in most
 * drives. Here the ring discarded 0 to 7 frames per drive, and 8 of 8 drives
 * reached the goal with no SI_STOP.
 *
 * Draining at transport priority moves the backlog into lwIP while Cyclone's
 * receive thread (3) waits behind a control cycle: about 400 frames/s over
 * up to ~110 ms. The pools are sized for that. (With 24 pbufs and a 16-entry
 * mailbox, a poll thread at 4 under a control tier at 7 lost fragments in
 * lwIP instead.) 128 pool pbufs take ~200 KiB of RAM. */
#undef DEFAULT_THREAD_STACKSIZE
#define DEFAULT_THREAD_STACKSIZE 8192
#define DEFAULT_THREAD_PRIO 4
#undef PBUF_POOL_SIZE
#define PBUF_POOL_SIZE 128
#undef TCPIP_MBOX_SIZE
#define TCPIP_MBOX_SIZE 128
#undef DEFAULT_UDP_RECVMBOX_SIZE
#define DEFAULT_UDP_RECVMBOX_SIZE 64

#endif /* ASI_S32Z270_RTD_LWIPOPTS_H */
