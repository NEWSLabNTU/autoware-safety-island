..
 # Copyright (c) 2026, Arm Limited / NEWSLab NTU.
 #
 # SPDX-License-Identifier: Apache-2.0

##############
FreeRTOS S32Z2
##############

This guide covers the ``freertos-s32z2`` runtime target: FreeRTOS on the NXP
S32Z270 RTU0 Cortex-R52 (X-S32Z27X-DC kit), built by nano-ros on the
island's own board package ``asi-s32z270-rtd``
(``actuation_module/board_packages/nros-board-asi-s32z270-rtd``). The board
builds against NXP's FreeRTOS kernel and Cortex-R52 port, NXP's lwIP and the
S32Z real-time drivers (RTD). The plan, the findings and the first-boot
checklist are ``documentation/roadmap/phase-16-s32z2-board-package.md``.

.. note::

   ``freertos-s32z2`` is not a local validation target. Validate FreeRTOS DDS
   and controller behavior locally with :doc:`freertos_posix` and on the
   emulated Cortex-R52 (``freertos-an536``), then treat ``freertos-s32z2`` as
   a bench-only hardware build. The image builds and links; it has not yet
   booted on a kit.

*******************
NXP-licensed pieces
*******************

Four inputs, all NXP software under licences that forbid redistribution:
never commit them, attach them to CI or a release, or paste their lines into a
public patch.

- ``S32_RTD_PATH``: S32ZE Real-Time Drivers 2.0.1 (``.../PlatformSDK_S32ZE``).
- ``FREERTOS_PATH``: SW32ZE FreeRTOS 11.1.0 version 4.0.0
  (``.../PlatformSDK_S32ZE/FreeRTOS``).
- ``LWIP_PATH``: SW32ZE TCP/IP stack 3.0.0 (``.../PlatformSDK_S32ZE/stacks/tcpip``).
- ``S32CT_GENERATED_DIR``: the S32 Config Tools output for NXP's
  ``lwip_S32Z27X_FreeRTOS_R52`` example, generated headless.

How to get each one, step by step, is the phase-16 document's "Getting the
NXP software" section.

*****
Build
*****

With the four variables set:

.. code-block:: console

  $ ./build.sh --platform freertos-s32z2 -d build/freertos-s32z2

Output:

.. code-block:: text

  build/freertos-s32z2/actuation_s32z2_entry

The image is linked for the RTU0 R52's RAM (NXP's ``linker_ram_r52.ld``) and
is loaded by a debugger. Its console is LINFLEXD9 on the kit's USB serial
(115200 8N1). Its address is ``controller_bringup/freertos/net-s32z2.toml``
(static 192.168.0.105).

Without the NXP software, the same controller links on nano-ros's
``s32z270-freertos`` board, which CI builds. That image does not boot:

.. code-block:: console

  $ ./build.sh --platform freertos-s32z2-linkonly

******
Status
******

``freertos-s32z2`` builds and links (phase 16, steps B0-B5). Loading it on a
kit and checking the console, the NETC link, DDS with Autoware and the SNTP
wall clock is step B6.
