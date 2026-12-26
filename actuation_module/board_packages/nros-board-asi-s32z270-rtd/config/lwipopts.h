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

/* eth_port.c's RX poll thread: NXP's stack size (bytes) and priority.
 * The priority must stay BELOW the threads that consume what it receives
 * (lwIP's tcpip_thread, Cyclone's receive thread): it copies each frame into
 * a PBUF_POOL pbuf and queues it to tcpip_thread (TCPIP_MBOX_SIZE 16,
 * PBUF_POOL_SIZE 24), so running below them is its back-pressure. Measured
 * at nano-ros's transport rx_priority (4, equal to tcpip_thread): it drained
 * bursts ahead of lwIP, fragments of the 8.8 KiB trajectories were lost, and
 * SI_STOP latched ("trajectory arrived 1.0 s ago") within 50 s, 3 of 3 runs;
 * at 1, three clean closed loops. nano-ros assigns no priority to a driver
 * thread yet; until it does, NXP's value. */
#undef DEFAULT_THREAD_STACKSIZE
#define DEFAULT_THREAD_STACKSIZE 8192
#ifndef DEFAULT_THREAD_PRIO
#define DEFAULT_THREAD_PRIO 1
#endif

#endif /* ASI_S32Z270_RTD_LWIPOPTS_H */
