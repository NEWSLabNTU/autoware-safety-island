..
 # Copyright (c) 2026, Arm Limited.
 #
 # SPDX-License-Identifier: Apache-2.0

##############
CAN output
##############

The controller can send the final
``autoware_control_msgs/msg/Control`` command over DDS, CAN, or both. DDS
inputs are unchanged; only the final control-command output is gated by this
mode.

**********************
Output modes
**********************

The launch arg ``control_output`` (``system.launch.xml``, passed to the node
as a parameter) selects one mode at run time:

- ``DDS_ONLY`` (the default) — publish
  ``/control/trajectory_follower/control_cmd`` only.
- ``CAN_ONLY`` — send CAN frames only.
- ``DDS_AND_CAN`` — publish DDS and send CAN frames.

An image binds it in its ``[image.<id>] args`` row of ``system.toml``; no
image does today, so every image runs ``DDS_ONLY``. An unknown value falls
back to ``DDS_ONLY``.

Whether an image can send CAN at all is a build fact,
``CONFIG_CONTROL_CMD_CAN_OUTPUT``:

- ``zephyr-fvp``: not built. The tap network's ``--can-output-test``
  program builds it over the UDP tunnel.
- ``zephyr-s32z``: built (native CAN).
- ``freertos-posix``: built, on the CAN stub (no SocketCAN in the image).
  SocketCAN runs in the ``--can-output-test`` host program
  ``can_vcan_sender`` with ``SAFETY_ISLAND_CAN_IFACE``. The in-memory mock
  is test-only.
- ``freertos-s32z2``: the CAN stub; CAN is not part of this stack there.

``build.sh`` has no ``--control-output`` option.

**********************
Frame format
**********************

The CAN mapping is a placeholder contract intended for integration testing and
early bring-up. Each command produces three classic 8-byte CAN frames:

.. list-table::
   :widths: 20 35 45
   :header-rows: 1

   * - CAN ID
     - Payload
     - Scaling
   * - ``0x100``
     - steering angle, steering rate
     - signed little-endian ``int32``, value * 1,000,000
   * - ``0x101``
     - velocity, acceleration
     - signed little-endian ``int32``, value * 1,000
   * - ``0x102``
     - output mode and supervisor decision, flags, sequence, timestamp,
       fault id, CRC
     - see the status frame layout below

Non-finite command values are rejected before any CAN frame is sent.

Status frame
============

``0x102`` closes a command and tells the receiver what the supervisor decided:

.. list-table::
   :widths: 15 85
   :header-rows: 1

   * - Byte
     - Content
   * - 0
     - bits 0-1: output mode (``0`` DDS_ONLY, ``1`` CAN_ONLY, ``2`` DDS_AND_CAN);
       bits 4-5: supervisor decision (``0`` NORMAL, ``1`` SI_STOP, ``2`` HOLD);
       other bits ``0``
   * - 1
     - flags: ``0x01`` steering rate defined, ``0x02`` acceleration defined,
       ``0x04`` jerk defined, ``0x08`` command valid, ``0x10`` supervised layout
   * - 2-3
     - sequence, little-endian ``uint16``, one step per command
   * - 4-5
     - producer timestamp in ms modulo 65536, little-endian ``uint16``
   * - 6
     - fault id of the latched fault, ``0`` when none is latched (a latched
       fault always maps into 1-255)
   * - 7
     - CRC-8 SAE J1850 (polynomial ``0x1D``, initial value ``0xFF``, final XOR
       ``0xFF``) over the ``0x100`` payload, the ``0x101`` payload and bytes 0-6
       of this frame, in that order

The decision is the one on ``ApprovedRequest``: with CAN as the only output, a
receiver can tell an ``SI_STOP`` from a normal command and read which fault
caused it. The payload of an ``SI_STOP`` or ``HOLD`` command is the stop
command itself, so a receiver that only applies the payload still stops.

The CRC covers all three frames. A receiver must reject a command whose CRC
does not match, and must reject a status frame without the ``0x10`` flag:
that is the earlier layout, which carried a 32-bit timestamp in bytes 4-7 and
no decision, fault id or CRC.

The CRC also catches most commands assembled from frames of different cycles,
but not all: ``0x100`` and ``0x101`` carry no sequence number, so a stale
lateral or longitudinal frame combined with a fresh status frame is rejected
only when the 8-bit CRC differs, about 255 times in 256. A receiver that needs
a deterministic check uses the CAN-FD frame ``0x103`` below, which carries all
three payloads in one frame.

``freertos-posix`` can instead send the same three payloads as one 24-byte
CAN-FD frame ``0x103`` when ``SAFETY_ISLAND_CAN_FORMAT=fd`` is set. That mode
is opt-in and documented in :doc:`can_fd`; every other runtime stays classic.

**********************
Backends
**********************

Zephyr uses the selected ``zephyr,canbus`` device. The S32Z board package's
overlay sets this to ``&can0`` in
``actuation_module/src/s32z270_zephyr_board/boards/s32z2xxdc2_s32z270_rtu0.overlay``.
Real bus validation requires the board CAN pins to be connected to an external
CAN transceiver and bus.

``freertos-posix`` uses Linux SocketCAN when CAN output is enabled and
``SAFETY_ISLAND_CAN_IFACE`` is set. The in-memory mock is compiled only
into ``--can-output-test``. That test program
(``actuation_module/test/can_output_test.cpp``) validates the encoder,
output modes, and recorded mock frames.

Host SocketCAN (``vcan`` or a real adapter), the Zephyr FVP UDP tunnel, and
the CARLA ego bridge are specified in :doc:`can_carla_integration` and
:doc:`can_carla_implementation_plan`. Those paths sit on top of this
placeholder contract and carry the frames unchanged.
