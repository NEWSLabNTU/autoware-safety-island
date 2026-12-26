// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// Make NXP's xTaskCreateFpu / xTaskCreateStaticFpu atomic with respect to the
// scheduler (linked through -Wl,--wrap=xTaskCreateFpu,--wrap=xTaskCreateStaticFpu).
//
// NXP's ARM_CR52_GIC port keeps each task's lazy-FPU save area at the top of
// its stack and finds it through thread-local storage slot 0. xTaskCreateFpu
// creates the task first and only then sets slot 0, computing the address
// from the new task's CURRENT pxTopOfStack:
//
//     xTaskCreate(...);
//     vTaskSetThreadLocalStoragePointer(task, 0,
//         *(StackType_t *)task->pxTopOfStack + portSIZE_OF_TASK_STACK_USE_FPU);
//
// When the new task has a higher priority than its creator it runs inside
// xTaskCreate, blocks, and leaves pxTopOfStack somewhere else; slot 0 then
// points into the task's live stack instead of its reserved save area. Each
// lazy FPU save writes D0-D31, FPSCR and FPEXC (272 bytes) over the task's
// own outermost frames. Measured on the S32Z280-400EVB (2026-12-26):
// tcpip_thread (priority 4, created while the app task ran below it) got a
// save area 0x30 bytes low; with lwIP at -O0 it never touched the FPU, but at
// -O2 GCC emits NEON in lwIP and the island crashed within seconds of DDS
// traffic (a corrupted saved context restored to PC 0, or a data abort with
// a heap address as the return address).
//
// Suspending the scheduler across the create keeps the new task from running
// before slot 0 is set, so pxTopOfStack is still the initial frame the
// formula expects. Before the scheduler starts there is nothing to suspend.

#include "FreeRTOS.h"
#include "task.h"

BaseType_t __real_xTaskCreateFpu(TaskFunction_t pxTaskCode, const char *const pcName,
                                 const configSTACK_DEPTH_TYPE usStackDepth,
                                 void *const pvParameters, UBaseType_t uxPriority,
                                 TaskHandle_t *const pxCreatedTask);
TaskHandle_t __real_xTaskCreateStaticFpu(TaskFunction_t pxTaskCode, const char *const pcName,
                                         const uint32_t ulStackDepth, void *const pvParameters,
                                         UBaseType_t uxPriority, StackType_t *const puxStackBuffer,
                                         StaticTask_t *const pxTaskBuffer);

static int suspend(void) {
    if (xTaskGetSchedulerState() == taskSCHEDULER_RUNNING) {
        vTaskSuspendAll();
        return 1;
    }
    return 0;
}

static void resume(int suspended) {
    if (suspended) {
        (void)xTaskResumeAll();
    }
}

BaseType_t __wrap_xTaskCreateFpu(TaskFunction_t pxTaskCode, const char *const pcName,
                                 const configSTACK_DEPTH_TYPE usStackDepth,
                                 void *const pvParameters, UBaseType_t uxPriority,
                                 TaskHandle_t *const pxCreatedTask) {
    const int s = suspend();
    const BaseType_t r = __real_xTaskCreateFpu(pxTaskCode, pcName, usStackDepth, pvParameters,
                                               uxPriority, pxCreatedTask);
    resume(s);
    return r;
}

TaskHandle_t __wrap_xTaskCreateStaticFpu(TaskFunction_t pxTaskCode, const char *const pcName,
                                         const uint32_t ulStackDepth, void *const pvParameters,
                                         UBaseType_t uxPriority, StackType_t *const puxStackBuffer,
                                         StaticTask_t *const pxTaskBuffer) {
    const int s = suspend();
    const TaskHandle_t r = __real_xTaskCreateStaticFpu(pxTaskCode, pcName, ulStackDepth,
                                                       pvParameters, uxPriority, puxStackBuffer,
                                                       pxTaskBuffer);
    resume(s);
    return r;
}
