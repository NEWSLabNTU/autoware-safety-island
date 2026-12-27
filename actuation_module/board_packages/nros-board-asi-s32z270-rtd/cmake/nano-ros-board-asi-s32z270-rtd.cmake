# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# CMake module of the board package `asi-s32z270-rtd` (nano-ros RFC-0135 D2):
# the NXP S32Z270 RTU0 Cortex-R52 (X-S32Z27X-DC kit) on NXP's FreeRTOS_S32ZE
# kernel, NXP's lwIP 2.2.1 and the S32Z real-time drivers (RTD).
#
# `nros build` names this file on the configure line (-DNROS_BOARD_MODULE) and
# nano-ros's FreeRTOS platform module includes it. Its own files are reached
# through CMAKE_CURRENT_LIST_DIR, nano-ros's shared FreeRTOS family files
# through NROS_SOURCE_DIR, and the NXP software through four variables, each a
# CMake variable or an environment variable of the same name:
#
#   S32_RTD_PATH         RTD_S32ZE 2.0.1   .../PlatformSDK_S32ZE (holds RTD/)
#   FREERTOS_PATH        FreeRTOS_S32ZE    .../PlatformSDK_S32ZE/FreeRTOS (holds Source/)
#   LWIP_PATH            TCPIP_S32ZE       .../PlatformSDK_S32ZE/stacks/tcpip (holds lwip/, code/)
#   S32CT_GENERATED_DIR  S32 Config Tools output for the lwIP FreeRTOS R52
#                        example (holds board/ and generate/{include,src})
#
# All four are NXP-licensed (the generated set carries NXP's Confidential
# header). They are never committed and never fetched; how to get them is
# documentation/roadmap/phase-16-s32z2-board-package.md, "Getting the NXP
# software". Without them this board refuses to configure. The NXP-free image
# of the same controller is [image.s32z2-linkonly] on nano-ros's
# `s32z270-freertos` board.
#
# What the board builds, and from where:
#
#   kernel    NXP's FreeRTOS_S32ZE Source/, copied to the build tree and
#             patched there (vendor_patched/port.c.patch, the ARM-state
#             solicited-resume CPSR fix); port GCC/ARM_CR52_GIC
#   lwIP      NXP's lwIP 2.2.1 core with its bundled upstream
#             contrib/ports/freertos sys_arch (the one nano-ros's socket use
#             needs: per-thread netconn semaphores), built through nano-ros's
#             FreeRTOS family wrapper, which keeps those semaphores in TLS
#             slot 1, clear of the port's FPU-context slot 0
#   BSP       an OBJECT library: NXP's startup code and the RAM linker script
#             of the FreeRTOS R52 example, the RTD drivers the NETC path and
#             the clocks need, the generated configuration, NXP's NETC<->lwIP
#             glue (eth_port.c, patched), the generic-timer tick, and this
#             package's C (console, hooks, netif, CP15 helpers)
#   entry     c/board_entry.c beside nano-ros's shared FreeRTOS glue, in the
#             application target (it reads the image's NROS_APP_CONFIG)
#
# The C optimisation level of the kernel, the port and the BSP is
# ASI_S32Z2_C_OPT, and lwIP's is ASI_S32Z2_LWIP_C_OPT; both default to -O2.
# They were -O0 because the image crashed at -O2 once DDS traffic flowed. The
# cause was NXP's xTaskCreateFpu, which set a task's FPU save-area pointer
# only after the task could already have run, so tcpip_thread's lazy FPU
# saves overwrote its own stack; lwIP at -O0 never used the FPU and hid it.
# nano-ros creates its own tasks with the scheduler suspended (#7867), and
# c/fpu_tasks.c does the same for every other task (phase 16 E11). Change either level only
# together with a closed-loop hardware run.

if(DEFINED _ASI_BOARD_S32Z270_RTD_INCLUDED)
    return()
endif()
set(_ASI_BOARD_S32Z270_RTD_INCLUDED TRUE)

set(_asi_pkg "${CMAKE_CURRENT_LIST_DIR}/..")
get_filename_component(_asi_pkg "${_asi_pkg}" ABSOLUTE)
set(_asi_config "${_asi_pkg}/config")

set(ASI_S32Z2_C_OPT "-O2" CACHE STRING
    "C optimisation of the S32Z2 kernel, port and BSP (asi-s32z270-rtd)")
set(ASI_S32Z2_LWIP_C_OPT "-O2" CACHE STRING
    "C optimisation of lwIP on the S32Z2 (asi-s32z270-rtd)")
# Bring-up aid: trace the poll-mode TX pbuf path (c/pbuf_trace.c) to the
# console. Off by default; one line per sent frame and per TX confirmation.
# Every dynamically created task gets an FPU context (c/fpu_tasks.c). NXP's
# port aborts in its lazy-FPU trap when a task without one touches VFP/NEON,
# which lwIP's and FreeRTOS's own tasks do (measured on the S32Z280-400EVB).
option(ASI_S32Z2_ALL_TASKS_FPU
    "asi-s32z270-rtd: route xTaskCreate through the port's xTaskCreateFpu" ON)
option(ASI_S32Z2_NETC_DIAG
    "asi-s32z270-rtd: print NETC ring registers and MAC counters every 5 s" OFF)
option(ASI_S32Z2_PBUF_TRACE
    "asi-s32z270-rtd: trace pbuf_coalesce / pbuf_free_callback in eth_port.c" OFF)
# Measurement image: run nano-ros's kernel timing suite (c/timing_suite.c)
# instead of the app, for the board's measured timing profile.
# The NETC RX/TX interrupts (MSI-X through the RTU0 MRU) wake eth_port.c's
# poll thread instead of a 1 ms sleep between ring sweeps (c/ethif_shim.c).
option(ASI_S32Z2_NETC_IRQ
    "asi-s32z270-rtd: wake the NETC poll thread from the RX/TX interrupt" ON)
option(ASI_S32Z2_TIMING_SUITE
    "asi-s32z270-rtd: run nano-ros's kernel timing suite instead of the app" OFF)
# Measurement image: nano-ros's executor timing probe on the PMU cycle counter
# (c/timing_probe.c), its table printed every 60 s. Build it with
# -DNROS_EXTRA_CPP_FEATURES=pass-timing-probe too, or the probe is not built
# in and the board says so at boot.
option(ASI_S32Z2_TIMING_PROBE
    "asi-s32z270-rtd: feed nano-ros's executor timing probe the PMU cycle counter" OFF)

# ---- The NXP software -------------------------------------------------------
set(_asi_nxp_doc "documentation/roadmap/phase-16-s32z2-board-package.md, \"Getting the NXP software\"")
function(_asi_nxp_dir var probe what)
    if(NOT DEFINED ${var} OR "${${var}}" STREQUAL "")
        if(DEFINED ENV{${var}})
            set(${var} "$ENV{${var}}")
        endif()
    endif()
    if(NOT DEFINED ${var} OR "${${var}}" STREQUAL "")
        message(FATAL_ERROR
            "asi-s32z270-rtd: ${var} is not set. It names ${what}, which is NXP-licensed "
            "and never fetched: see ${_asi_nxp_doc}. Set it in the environment or pass "
            "-D${var}=<dir>. The NXP-free image of the controller is "
            "controller_bringup:s32z2-linkonly.")
    endif()
    if(NOT EXISTS "${${var}}/${probe}")
        message(FATAL_ERROR
            "asi-s32z270-rtd: ${var}=${${var}} does not hold ${probe}; it should name ${what} "
            "(${_asi_nxp_doc}).")
    endif()
    set(${var} "${${var}}" CACHE PATH "${what}" FORCE)
endfunction()
_asi_nxp_dir(S32_RTD_PATH "RTD" "the RTD_S32ZE PlatformSDK_S32ZE directory")
_asi_nxp_dir(FREERTOS_PATH "Source/portable/GCC/ARM_CR52_GIC/port.c"
    "the FreeRTOS_S32ZE FreeRTOS directory")
_asi_nxp_dir(LWIP_PATH "lwip/src/Filelists.cmake" "the TCPIP_S32ZE stacks/tcpip directory")
_asi_nxp_dir(S32CT_GENERATED_DIR "generate/src"
    "the S32 Config Tools output of the lwIP FreeRTOS R52 example")

set(_asi_rtd "${S32_RTD_PATH}/RTD")
set(_asi_ex "${FREERTOS_PATH}/examples/S32DS/FreeRTOS_Toggle_Led_Example_S32Z2XX_R52/Project_Settings")
set(_asi_startup "${_asi_ex}/Startup_Code")
set(_asi_nxp_ld "${_asi_ex}/Linker_Files/linker_ram_r52.ld")
set(_asi_lwip_port "${LWIP_PATH}/code/ports")
if(NOT EXISTS "${_asi_startup}/startup.s" OR NOT EXISTS "${_asi_nxp_ld}")
    message(FATAL_ERROR
        "asi-s32z270-rtd: ${FREERTOS_PATH} has no FreeRTOS_Toggle_Led_Example_S32Z2XX_R52 "
        "startup code or linker script (Project_Settings/Startup_Code/startup.s, "
        "Linker_Files/linker_ram_r52.ld); the board takes both from that example.")
endif()

# An RTD module's directory: <name>_TS_<version>, the version read from the tree.
function(_asi_rtd_module out name)
    file(GLOB _dirs LIST_DIRECTORIES true "${_asi_rtd}/${name}_TS_*")
    list(LENGTH _dirs _n)
    if(NOT _n EQUAL 1)
        message(FATAL_ERROR
            "asi-s32z270-rtd: expected one RTD module ${name}_TS_* under ${_asi_rtd}, found ${_n}.")
    endif()
    set(${out} "${_dirs}" PARENT_SCOPE)
endfunction()
foreach(_m BaseNXP Det Eth_43_NETC EthSwt_43_NETC EthIf Mcu Port Platform Rte Mcl Mka Gpt)
    _asi_rtd_module(_asi_rtd_${_m} ${_m})
endforeach()

# ---- Build-tree copies of what is patched or filtered -----------------------
# The kernel and the NETC glue need small fixes. Their NXP originals are never
# edited and never committed; the copies live in the build tree and are made
# again when the NXP tree or a patch changes.
find_program(_asi_patch patch REQUIRED)
set(_asi_stage "${CMAKE_BINARY_DIR}/asi-s32z270-rtd")
file(SHA256 "${_asi_pkg}/vendor_patched/port.c.patch" _asi_port_patch_sha)
file(SHA256 "${_asi_pkg}/vendor_patched/eth_port.c.patch" _asi_eth_patch_sha)
# The stamp is only compared when CMake configures, so an edited patch must
# make the build reconfigure; without this the old staged copies were built.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${_asi_pkg}/vendor_patched/port.c.patch"
    "${_asi_pkg}/vendor_patched/eth_port.c.patch")
set(_asi_stamp_text "stage-2|${FREERTOS_PATH}|${LWIP_PATH}|${S32CT_GENERATED_DIR}|${_asi_port_patch_sha}|${_asi_eth_patch_sha}")
set(_asi_stamp "${_asi_stage}/.stamp")
set(_asi_old_stamp "")
if(EXISTS "${_asi_stamp}")
    file(READ "${_asi_stamp}" _asi_old_stamp)
endif()
if(NOT _asi_old_stamp STREQUAL _asi_stamp_text)
    message(STATUS "asi-s32z270-rtd: staging the patched NXP kernel, eth_port.c and the generated headers")
    file(REMOVE_RECURSE "${_asi_stage}")
    file(MAKE_DIRECTORY "${_asi_stage}")
    # The kernel: the whole Source/ tree (its CMakeLists.txt builds it).
    file(COPY "${FREERTOS_PATH}/Source/" DESTINATION "${_asi_stage}/freertos-kernel")
    execute_process(
        COMMAND "${_asi_patch}" -p1 -d "${_asi_stage}/freertos-kernel/portable/GCC/ARM_CR52_GIC"
                -i "${_asi_pkg}/vendor_patched/port.c.patch"
        RESULT_VARIABLE _rc OUTPUT_VARIABLE _log ERROR_VARIABLE _log)
    if(NOT _rc EQUAL 0)
        message(FATAL_ERROR "asi-s32z270-rtd: port.c.patch does not apply to ${FREERTOS_PATH}:\n${_log}")
    endif()
    file(MAKE_DIRECTORY "${_asi_stage}/eth_port")
    configure_file("${_asi_lwip_port}/netif/ethif/rtd/generic/eth_port.c"
                   "${_asi_stage}/eth_port/eth_port.c" COPYONLY)
    execute_process(
        COMMAND "${_asi_patch}" "${_asi_stage}/eth_port/eth_port.c"
                "${_asi_pkg}/vendor_patched/eth_port.c.patch"
        RESULT_VARIABLE _rc OUTPUT_VARIABLE _log ERROR_VARIABLE _log)
    if(NOT _rc EQUAL 0)
        message(FATAL_ERROR "asi-s32z270-rtd: eth_port.c.patch does not apply to ${LWIP_PATH}:\n${_log}")
    endif()
    # The generated headers WITHOUT their FreeRTOSConfig.h / lwipopts.h /
    # lwippools.h: this board's config/ states those, and a generated copy
    # beside the other generated headers would win a quoted include from them.
    file(COPY "${S32CT_GENERATED_DIR}/generate/include/" DESTINATION "${_asi_stage}/s32ct-include"
         PATTERN "FreeRTOSConfig.h" EXCLUDE
         PATTERN "lwipopts.h" EXCLUDE
         PATTERN "lwippools.h" EXCLUDE)
    # file(COPY) keeps the NXP files' own (old) times, so a re-staged header
    # looked older than the objects built from the previous stage and nothing
    # was rebuilt. Date every staged file now.
    file(GLOB_RECURSE _asi_staged LIST_DIRECTORIES false "${_asi_stage}/*")
    file(TOUCH ${_asi_staged})
    file(WRITE "${_asi_stamp}" "${_asi_stamp_text}")
endif()
set(_asi_s32ct_include "${_asi_stage}/s32ct-include")

# ---- Definitions every translation unit sees --------------------------------
# The RTD and NXP's startup choose the device, the core and the R52 features
# from these (the FreeRTOS_Toggle_Led RTU0 R52 example's project settings):
#   S32Z27 / CPU_CORTEX_R52 / RTU_R52  the device, the core, an RTU R52 (core.c
#                                      takes the per-core vector-table path)
#   USING_RTD                          the RTD branches of NXP's lwIP port
#   ENABLE_FPU                         Core_FPU_Init enables CP10/CP11 (the
#                                      compiler emits VFP/NEON anywhere)
#   MPU_ENABLE                         SystemInit programs the MPU first, so the
#                                      peripheral space is Device memory
#   I_CACHE_ENABLE / D_CACHE_ENABLE    SystemInit enables the L1 caches (uncached
#                                      the R52 ran the MPC cycle ~100x slower)
#   ETH_43_NETC_RX_IRQ_ENABLED=STD_OFF the driver and eth_port.c receive in
#                                      eth_port.c's thread, never in the ISR;
#                                      ASI_S32Z2_NETC_IRQ wakes that thread
#                                      from the RX/TX MSI-X (through the MRU)
add_compile_definitions(
    S32Z27=1 CPU_CORTEX_R52=1 RTU_R52 USING_RTD=1
    ENABLE_FPU=1 MPU_ENABLE=1 I_CACHE_ENABLE=1 D_CACHE_ENABLE=1
    ETH_43_NETC_RX_IRQ_ENABLED=STD_OFF)

set(_asi_rtd_includes
    "${_asi_rtd_BaseNXP}/header"
    "${_asi_rtd_BaseNXP}/include"
    "${_asi_rtd_Platform}/include"
    "${_asi_rtd_Platform}/startup/include"
    "${_asi_rtd_Mcl}/include"
    "${_asi_rtd_Mcu}/include"
    "${_asi_rtd_Port}/include"
    "${_asi_rtd_Gpt}/include"
    "${_asi_rtd_Det}/include"
    "${_asi_rtd_Rte}/include"
    "${_asi_rtd_Eth_43_NETC}/include"
    "${_asi_rtd_EthSwt_43_NETC}/include"
    "${_asi_rtd_EthIf}/include"
    "${_asi_rtd_Mka}/include"
    "${_asi_s32ct_include}"
    "${S32CT_GENERATED_DIR}/board"
    # What S32DS's project wizard copies into every new project and S32 Config
    # Tools does not regenerate (Siul2_Port_Ip_Defines.h): last, so a generated
    # header of the same name wins.
    "${_asi_rtd_BaseNXP}/wizard_data/S32Z2XX")

# ---- Kernel -----------------------------------------------------------------
set(FREERTOS_DIR "${_asi_stage}/freertos-kernel")
set(FREERTOS_CONFIG_DIR "${_asi_config}" CACHE PATH
    "Directory containing FreeRTOSConfig.h for asi-s32z270-rtd" FORCE)
nros_freertos_board_port(nano-ros-board-asi-s32z270-rtd "GCC/ARM_CR52_GIC")
if(NOT TARGET freertos_kernel)
    # The port's FreeRTOS includes reach the RTD startup headers (core.h,
    # gic500.h) and BaseNXP's.
    nros_freertos_build_kernel(PORT "${FREERTOS_PORT}" EXTRA_INCLUDES ${_asi_rtd_includes})
endif()
# The port on the S32DS branch: its IRQ dispatcher finds ISRs through the
# per-core R52VtabeRefArray that generic_timer.c registers the tick in.
target_compile_definitions(freertos_kernel_port PRIVATE _S32DS_FREERTOS_=1)
target_compile_options(freertos_kernel PRIVATE ${ASI_S32Z2_C_OPT})
target_compile_options(freertos_kernel_port PRIVATE ${ASI_S32Z2_C_OPT})

# ---- lwIP -------------------------------------------------------------------
set(LWIP_DIR "${LWIP_PATH}/lwip")
nros_freertos_validate(REQUIRE LWIP_DIR FREERTOS_PORT)
if(NOT TARGET lwip)
    nros_freertos_build_lwip(EXTRA_INCLUDES ${_asi_rtd_includes})
endif()
target_compile_options(lwip PRIVATE ${ASI_S32Z2_LWIP_C_OPT})

# ---- BSP: NXP startup, RTD, generated configuration, NETC glue, board C ------
# NXP's startup code and the CP15 helpers are assembly; CMake drops sources of a
# language the project has not enabled without a word.
enable_language(ASM)
set(_asi_startup_asm
    "${_asi_startup}/startup.s"
    "${_asi_startup}/Vector_Table.s"
    "${_asi_startup}/core_utility.s"
    "${_asi_startup}/exceptions_stack.s")
set_source_files_properties(${_asi_startup_asm} "${_asi_pkg}/c/cp15_arm.S"
    PROPERTIES COMPILE_OPTIONS "-x;assembler-with-cpp")
# c/cntfrq_reset.S is the image's Reset_Handler: it writes CNTFRQ at EL2
# (nothing in NXP's startup does, so nano-ros's generic-timer clock fell back
# to the 1 ms tick, nano-ros #7983) and branches to NXP's handler, renamed
# here so every entry path (vector, ENTRY, JTAG load, QSPI stub) runs it.
set_source_files_properties("${_asi_startup}/startup.s"
    PROPERTIES COMPILE_DEFINITIONS "Reset_Handler=asi_nxp_reset_handler")
set_source_files_properties("${_asi_pkg}/c/cntfrq_reset.S"
    PROPERTIES COMPILE_OPTIONS "-x;assembler-with-cpp")

file(GLOB _asi_generated_src
    "${S32CT_GENERATED_DIR}/generate/src/*.c"
    "${S32CT_GENERATED_DIR}/board/*.c")
file(GLOB _asi_rtd_src
    "${_asi_rtd_Det}/src/*.c"
    "${_asi_rtd_BaseNXP}/src/*.c"
    "${_asi_rtd_Eth_43_NETC}/src/*.c"
    "${_asi_rtd_EthSwt_43_NETC}/src/*.c"
    "${_asi_rtd_Mcu}/src/Clock_Ip*.c")
list(APPEND _asi_rtd_src
    "${_asi_rtd_Port}/src/Siul2_Port_Ip.c"
    # Default (non-AUTOSAR) exclusive-area hooks: taskENTER/EXIT_CRITICAL.
    "${_asi_rtd_Rte}/src/SchM_Eth_43_NETC.c"
    "${_asi_rtd_Rte}/src/SchM_EthSwt_43_NETC.c"
    "${_asi_rtd_Rte}/src/SchM_Mcu.c"
    "${_asi_rtd_Rte}/src/SchM_Port.c"
    # The MRU, which turns the NETC's MSI-X writes into an interrupt.
    "${_asi_rtd_Platform}/src/Mru_Ip.c"
    "${_asi_rtd_Platform}/src/Mru_Ip_Irq.c")
foreach(_f IN LISTS _asi_rtd_src)
    if(NOT EXISTS "${_f}")
        list(REMOVE_ITEM _asi_rtd_src "${_f}")
        message(STATUS "asi-s32z270-rtd: ${_f} not in this RTD, skipped")
    endif()
endforeach()

add_library(asi_s32z2_bsp OBJECT
    ${_asi_startup_asm}
    "${_asi_startup}/core.c"
    "${_asi_startup}/exceptions.c"
    "${_asi_startup}/gic500.c"
    "${_asi_startup}/startup_init.c"
    "${_asi_startup}/system.c"
    ${_asi_rtd_src}
    ${_asi_generated_src}
    "${_asi_stage}/eth_port/eth_port.c"
    "${FREERTOS_DIR}/generic_timer.c"
    "${_asi_pkg}/c/cp15_arm.S"
    "${_asi_pkg}/c/cntfrq_reset.S"
    "${_asi_pkg}/c/board_s32z2.c"
    "${_asi_pkg}/c/s32z2_netif.c"
    "${_asi_pkg}/c/ethif_shim.c"
    "${_asi_pkg}/c/operator_new.cpp")
# freertos_config carries the image's FreeRTOS settings, among them
# NROS_FREERTOS_HEAP_KB from [image.<id>.knobs.memory] heap_bytes (nano-ros
# adds it after this module runs; a link name resolves at generate time).
# c/board_s32z2.c sizes ucHeap from configTOTAL_HEAP_SIZE, so without this
# it took the FreeRTOSConfig.h default while heap_4 took the knob.
target_link_libraries(asi_s32z2_bsp PRIVATE freertos_config)
if(ASI_S32Z2_NETC_DIAG)
    target_compile_definitions(asi_s32z2_bsp PRIVATE ASI_S32Z2_NETC_DIAG=1)
endif()
if(ASI_S32Z2_PBUF_TRACE)
    target_sources(asi_s32z2_bsp PRIVATE "${_asi_pkg}/c/pbuf_trace.c")
endif()
if(ASI_S32Z2_ALL_TASKS_FPU)
    target_sources(asi_s32z2_bsp PRIVATE "${_asi_pkg}/c/fpu_tasks.c")
endif()
option(ASI_S32Z2_NETC_STATS
    "asi-s32z270-rtd: print the NETC interrupt/wake counters every 10 s" OFF)
if(ASI_S32Z2_NETC_IRQ)
    target_compile_definitions(asi_s32z2_bsp PRIVATE ASI_S32Z2_NETC_IRQ=1)
    if(ASI_S32Z2_NETC_STATS)
        target_compile_definitions(asi_s32z2_bsp PRIVATE ASI_S32Z2_NETC_STATS=1)
    endif()
endif()
if(ASI_S32Z2_TIMING_SUITE)
    target_sources(asi_s32z2_bsp PRIVATE "${_asi_pkg}/c/timing_suite.c")
endif()
if(ASI_S32Z2_TIMING_PROBE)
    target_sources(asi_s32z2_bsp PRIVATE "${_asi_pkg}/c/timing_probe.c")
endif()
target_include_directories(asi_s32z2_bsp PRIVATE
    ${NROS_FREERTOS_INCLUDES}
    ${NROS_FREERTOS_LWIP_INCLUDES}
    "${_asi_lwip_port}/netif/ethif/rtd/generic"
    "${_asi_lwip_port}/osif/rtd"
    ${_asi_rtd_includes})
target_compile_options(asi_s32z2_bsp PRIVATE $<$<COMPILE_LANGUAGE:C>:${ASI_S32Z2_C_OPT}>)
# NXP's sources are built as shipped; their warnings are not this board's.
set_property(SOURCE
    ${_asi_rtd_src} ${_asi_generated_src}
    "${_asi_startup}/core.c" "${_asi_startup}/exceptions.c" "${_asi_startup}/gic500.c"
    "${_asi_startup}/startup_init.c" "${_asi_startup}/system.c"
    "${_asi_stage}/eth_port/eth_port.c"
    APPEND PROPERTY COMPILE_OPTIONS -w)
# The tick: generic_timer.c on the S32DS branch (OsIf_ArchCfg.h + core.h), and
# without FP/SIMD registers -- it runs in interrupt context, and the port's
# lazy-FPU save does not cover an FP-using ISR: GCC zeroing a uint64_t local
# with `vmov.i32 d16` made the 1 kHz tick clobber live d8/d9 in tasks.
set_source_files_properties("${FREERTOS_DIR}/generic_timer.c" PROPERTIES
    COMPILE_DEFINITIONS "_S32DS_FREERTOS_=1"
    COMPILE_OPTIONS "-mgeneral-regs-only")

# ---- Link -------------------------------------------------------------------
include("${NROS_SOURCE_DIR}/integrations/freertos/NanoRosFreertos.cmake")
set(FREERTOS_LINKER_SCRIPT "${_asi_nxp_ld}" CACHE INTERNAL
    "asi-s32z270-rtd: NXP's RTU0 R52 RAM linker script (the default script)")
set(_asi_link_options
    # NXP's script as the DEFAULT script (--default-script, not -T), so the
    # INSERT fragments below augment it: INSERT only augments the default
    # script, and -T would replace it.
    "-Wl,--default-script=${_asi_nxp_ld}"
    # .init_array / .preinit_array, which NXP's script does not place: nano-ros
    # walks __init_array_start..__init_array_end (the Cyclone type-support
    # registration constructors).
    "-T${_asi_pkg}/ld/init_array.ld"
    # The heap_4 heap (ucHeap, .freertos_heap) in the 7 MiB int_sram instead of
    # the 512 KiB int_sram_dram that .bss fills.
    "-T${_asi_pkg}/ld/heap_in_sram.ld"
    # nano-ros's executor arenas (~800 KiB of .bss) in int_sram as well: they
    # do not fit int_sram_dram beside the rest of .data/.bss.
    "-T${_asi_pkg}/ld/bss_in_sram.ld"
    # C++ unwind tables in int_sram with __exidx_start/__exidx_end, instead of
    # orphans (an orphan .ARM.exidx made ld 2.42 crash on the legacy lane).
    "-T${_asi_pkg}/ld/unwind.ld"
    # The NETC buffer-descriptor rings in the non-cacheable SRAM, coherent with
    # the NETC DMA once the D-cache is on (the driver's _NO_CACHEABLE MemMap is
    # a Green Hills pragma GCC ignores).
    "-T${_asi_pkg}/ld/netc_bd_no_cacheable.ld"
    "-Wl,--gc-sections"
    "-nostartfiles"
    "--specs=nosys.specs"
    # No DWARF in the image. GNU ld (binutils 2.41/2.42) segfaults garbage-
    # collecting this image's debug sections: measured 2026-12-10 with the
    # RelWithDebInfo profile, and the legacy lane saw the same crash and built
    # with -g0. Symbols stay (nm, the map file, a debugger's symbol view);
    # source-level debugging needs a -gsplit-dwarf build.
    "-Wl,--strip-debug"
    # The port's FPU handlers share one input section with its IRQ dispatcher,
    # whose non-S32DS path names __VECTOR_RAM; point it at the core-0 RAM
    # vector table.
    "-Wl,--defsym=__VECTOR_RAM=__VTABLE_0"
    # NXP's core_utility.s ships its CP15 / VFP / GIC accessors in Thumb with a
    # `mov pc, lr` return that does not interwork on this R52, so a call from
    # ARM code returns still in Thumb state. c/cp15_arm.S has ARM-mode
    # replacements; route every caller to them.
    "-Wl,--wrap=read_CPACR" "-Wl,--wrap=write_CPACR"
    "-Wl,--wrap=write_FPEXC" "-Wl,--wrap=read_FPEXC"
    "-Wl,--wrap=write_64bit"
    "-Wl,--wrap=read_SCTLR" "-Wl,--wrap=write_SCTLR"
    "-Wl,--wrap=write_PRSELR" "-Wl,--wrap=write_PRBAR" "-Wl,--wrap=write_PRLAR"
    "-Wl,--wrap=write_MAIR0" "-Wl,--wrap=write_MAIR1"
    "-Wl,--wrap=read_MPIDR"
    "-Wl,--wrap=write_ICC_SRE" "-Wl,--wrap=write_ICC_PMR"
    "-Wl,--wrap=write_ICC_BPR0" "-Wl,--wrap=write_ICC_BPR1"
    "-Wl,--wrap=write_ICC_IGRPEN0" "-Wl,--wrap=write_ICC_IGRPEN1"
    "-Wl,--wrap=read_ICC_CTLR" "-Wl,--wrap=write_ICC_CTLR"
    "-Wl,--wrap=write_IMP_CSCTLR" "-Wl,--wrap=write_CSSELR" "-Wl,--wrap=read_CCSIDR"
    "-Wl,--wrap=write_DCISW" "-Wl,--wrap=write_ICIALLU"
    # c/ethif_shim.c: the TX interrupt only wakes the poll thread.
    "-Wl,--wrap=Eth_43_NETC_TxIrqCallback")
if(ASI_S32Z2_ALL_TASKS_FPU)
    list(APPEND _asi_link_options "-Wl,--wrap=xTaskCreate")
endif()
if(ASI_S32Z2_PBUF_TRACE)
    list(APPEND _asi_link_options
        "-Wl,--wrap=pbuf_coalesce" "-Wl,--wrap=pbuf_free_callback"
        "-Wl,--wrap=pbuf_free")
endif()
if(NOT TARGET freertos_platform)
    nros_freertos_integrate(NETSTACK lwip LINK_OPTIONS ${_asi_link_options})
endif()

# ---- The application target's share ----------------------------------------
set(_asi_family "${NROS_SOURCE_DIR}/packages/boards/nros-board-freertos")
set(_asi_common_c "${NROS_SOURCE_DIR}/packages/boards/nros-board-common/c")
set(FREERTOS_STARTUP_SOURCE
    # nano-ros's shared FreeRTOS glue, minus freertos_hooks.c and
    # freertos_c_entry.c: those two speak ARM semihosting, which on silicon
    # without a debugger attached is an SVC into the kernel. c/board_s32z2.c
    # (in the BSP) and c/board_entry.c are this board's UART versions.
    "${_asi_family}/c/network_glue.c"
    "${_asi_family}/c/freertos_task_glue.c"
    "${_asi_family}/c/freertos_run_sched_tasks.c"
    "${_asi_common_c}/nros_rtos_run_components.c"
    "${_asi_common_c}/cxx_static_abi.c"
    "${NROS_SOURCE_DIR}/packages/platform/nros-platform-freertos/src/net.c"
    "${_asi_pkg}/c/board_entry.c"
    CACHE INTERNAL "FreeRTOS / asi-s32z270-rtd startup + net translation units")
set(FREERTOS_STARTUP_INCLUDES
    ${NROS_FREERTOS_INCLUDES}
    ${NROS_FREERTOS_LWIP_INCLUDES}
    CACHE INTERNAL "Include dirs for FREERTOS_STARTUP_SOURCE TUs")

function(nros_board_link_app target)
    if(NOT TARGET ${target})
        message(FATAL_ERROR "nros_board_link_app: '${target}' is not a CMake target.")
    endif()
    # The BSP as objects, not an archive: nothing references the vector table,
    # the startup code or the strong hook overrides by name, and the linker
    # pulls archive members only for undefined references.
    target_sources(${target} PRIVATE $<TARGET_OBJECTS:asi_s32z2_bsp>)
endfunction()
