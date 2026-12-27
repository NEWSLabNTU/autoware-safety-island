// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// Give every dynamically created task an FPU context (CMake option
// ASI_S32Z2_ALL_TASKS_FPU, through -Wl,--wrap=xTaskCreate).
//
// NXP's ARM_CR52_GIC port switches the FPU lazily and keeps a task's FPU
// context in its stack, found through thread-local storage slot 0; only
// xTaskCreateFpu / xTaskCreateStaticFpu set that up. nano-ros creates its own
// tasks that way (nrosconfigTASK_CREATE_FPU), but lwIP's sys_thread_new
// (tcpip_thread, ethif_poll_thread), the FreeRTOS timer task and the island's
// SNTP task call plain xTaskCreate, and GCC may emit VFP/NEON in any function
// (memcpy, struct copies). Routing xTaskCreate through xTaskCreateFpu gives
// those tasks a context too. xTaskCreateFpu calls xTaskCreate itself; the
// re-entry flag sends that inner call to the real function.
//
// NXP's xTaskCreateFpu sets the new task's lazy-FPU save area (TLS slot 0)
// only after xTaskCreate returns, from the task's CURRENT top of stack. A task
// created above its creator's priority has already run by then, so the slot
// points into its live stack and each FPU save (272 bytes) overwrites its
// frames; at -O2 that crashed the island (phase 16 E11). The create therefore
// runs with the scheduler suspended. nano-ros does the same for the tasks it
// creates (nano-ros #7867: sched and level tasks, the task glue, lwIP's
// sys_thread_new); this wrapper covers the other plain xTaskCreate callers,
// Cyclone DDS's ddsrt_thread_create and the board's diagnostic tasks.
//
// Task creation is assumed not to race (it happens at start-up and from one
// task at a time); the flag is not locked.

#include "FreeRTOS.h"
#include "task.h"

BaseType_t __real_xTaskCreate(TaskFunction_t pxTaskCode, const char *const pcName,
                              const configSTACK_DEPTH_TYPE usStackDepth, void *const pvParameters,
                              UBaseType_t uxPriority, TaskHandle_t *const pxCreatedTask);

BaseType_t xTaskCreateFpu(TaskFunction_t pxTaskCode, const char *const pcName,
                          const configSTACK_DEPTH_TYPE usStackDepth, void *const pvParameters,
                          UBaseType_t uxPriority, TaskHandle_t *const pxCreatedTask);

static volatile int s_in_fpu_create;

BaseType_t __wrap_xTaskCreate(TaskFunction_t pxTaskCode, const char *const pcName,
                              const configSTACK_DEPTH_TYPE usStackDepth, void *const pvParameters,
                              UBaseType_t uxPriority, TaskHandle_t *const pxCreatedTask) {
    if (s_in_fpu_create) {
        return __real_xTaskCreate(pxTaskCode, pcName, usStackDepth, pvParameters, uxPriority,
                                  pxCreatedTask);
    }
    const int suspended = xTaskGetSchedulerState() == taskSCHEDULER_RUNNING;
    if (suspended) {
        vTaskSuspendAll();
    }
    s_in_fpu_create = 1;
    const BaseType_t r =
        xTaskCreateFpu(pxTaskCode, pcName, usStackDepth, pvParameters, uxPriority, pxCreatedTask);
    s_in_fpu_create = 0;
    if (suspended) {
        (void)xTaskResumeAll();
    }
    return r;
}
