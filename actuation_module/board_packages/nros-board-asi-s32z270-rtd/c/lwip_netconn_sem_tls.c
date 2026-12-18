// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// lwIP's per-thread netconn semaphore in FreeRTOS thread-local storage slot 1.
//
// NXP's ARM_CR52_GIC port keeps each task's FPU-context pointer in TLS slot 0
// (xTaskCreateFpu sets it; the lazy FPU switch in vPortUndefinedInstruction
// and vPortYield reads it). lwIP's FreeRTOS sys_arch.c keeps the per-thread
// netconn semaphore (LWIP_NETCONN_SEM_PER_THREAD, which nano-ros's FreeRTOS
// family turns on) in TLS slot 0 as well, and nano-ros's family configuration
// has one slot. So a socket-using task's slot 0 named a semaphore one moment
// and an FPU save area the next: the port saved VFP/NEON registers into lwIP's
// semaphore memory (the heap), and lwIP waited on an FPU save area as a
// semaphore. Measured on the S32Z280-400EVB's first boot: a TX pbuf's header
// overwritten while in flight (lwIP "pbuf_free: p->ref > 0"), and, with every
// task given an FPU context, a data abort in xQueueSemaphoreTake from
// lwip_select on a handle reading 0xa5a5a5a5 (the stack fill pattern).
//
// The board raises configNUM_THREAD_LOCAL_STORAGE_POINTERS to 2
// (config/FreeRTOSConfig.h) and the linker wraps the three sys_arch functions
// (-Wl,--wrap=sys_arch_netconn_sem_{get,alloc,free}) onto these, which are
// lwIP's own bodies with the slot moved to 1 and one more change: the
// semaphore's memory comes from the FreeRTOS heap, not lwIP's mem_malloc.
// nano-ros's nros_freertos_init_network() calls lwip_socket_thread_init()
// before tcpip_init(), so lwIP's heap mutex does not exist yet ("mutex->mut !=
// NULL"); with one shared slot the FPU-context pointer already sat there and
// the allocation was skipped, which hid that order.

#include "lwip/opt.h"

#if LWIP_NETCONN_SEM_PER_THREAD

#include "FreeRTOS.h"
#include "task.h"

#include "lwip/sys.h"

#define ASI_LWIP_NETCONN_SEM_TLS 1

#if configNUM_THREAD_LOCAL_STORAGE_POINTERS <= ASI_LWIP_NETCONN_SEM_TLS
#error "asi-s32z270-rtd: lwIP's netconn semaphore needs TLS slot 1 (slot 0 is the port's FPU context)"
#endif

sys_sem_t *__wrap_sys_arch_netconn_sem_get(void) {
    TaskHandle_t task = xTaskGetCurrentTaskHandle();
    LWIP_ASSERT("task != NULL", task != NULL);
    return (sys_sem_t *)pvTaskGetThreadLocalStoragePointer(task, ASI_LWIP_NETCONN_SEM_TLS);
}

void __wrap_sys_arch_netconn_sem_alloc(void) {
    TaskHandle_t task = xTaskGetCurrentTaskHandle();
    LWIP_ASSERT("task != NULL", task != NULL);
    if (pvTaskGetThreadLocalStoragePointer(task, ASI_LWIP_NETCONN_SEM_TLS) == NULL) {
        sys_sem_t *sem = (sys_sem_t *)pvPortMalloc(sizeof(sys_sem_t));
        LWIP_ASSERT("sem != NULL", sem != NULL);
        const err_t err = sys_sem_new(sem, 0);
        LWIP_ASSERT("err == ERR_OK", err == ERR_OK);
        LWIP_UNUSED_ARG(err);
        LWIP_ASSERT("sem invalid", sys_sem_valid(sem));
        vTaskSetThreadLocalStoragePointer(task, ASI_LWIP_NETCONN_SEM_TLS, sem);
    }
}

void __wrap_sys_arch_netconn_sem_free(void) {
    TaskHandle_t task = xTaskGetCurrentTaskHandle();
    LWIP_ASSERT("task != NULL", task != NULL);
    sys_sem_t *sem = (sys_sem_t *)pvTaskGetThreadLocalStoragePointer(task, ASI_LWIP_NETCONN_SEM_TLS);
    if (sem != NULL) {
        sys_sem_free(sem);
        vPortFree(sem);
        vTaskSetThreadLocalStoragePointer(task, ASI_LWIP_NETCONN_SEM_TLS, NULL);
    }
}

#endif /* LWIP_NETCONN_SEM_PER_THREAD */
