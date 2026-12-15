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

The CAN output goes through nano-ros's platform CAN frame driver
(``<nros/platform_can.h>``, RFC-0132) through nano-ros's C++ wrapper,
``rclcpp::can::Bus`` (``<rclcpp/can.hpp>``), held by
``common/can/control_command_can_output.hpp``. The board selects the backend and the image
names the device; the island keeps the frame ids, the payload layout and the
classic / FD choice. Whether an image can send CAN at all:

- ``zephyr-fvp``: no backend (``CONFIG_CONTROL_CMD_CAN_OUTPUT`` and
  ``CONFIG_CAN`` off): nano-ros's fail-loud defaults, so a CAN mode fails at
  init. The tap
  network's ``--can-output-test`` program builds it over nano-ros's udp
  frame-driver backend (``[image.can-output-fvp-tap.can] driver = "udp"``):
  one frame per datagram to the host, where ``nros dev can-gateway`` puts it
  on a SocketCAN interface.
- ``zephyr-s32z``: built (native CAN, nano-ros's Zephyr backend).
- ``freertos-posix``: built, on nano-ros's SocketCAN backend. The image names
  its device, ``[image.freertos-posix.can] device = "vcan0"`` in
  ``controller_bringup/system.toml``.
- ``freertos-an536``, ``freertos-s32z2``: built, on nano-ros's fail-loud
  defaults: the CAN open returns "not supported", so a CAN mode fails at
  start (``CAN_ONLY`` exits; ``DDS_AND_CAN`` keeps DDS).
- The census's host build links nano-ros's CAN mock.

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
CAN-FD frame ``0x103`` when the launch arg ``can_format`` is ``fd``. That mode
is opt-in and documented in :doc:`can_fd`; every other runtime stays classic.

**********************
Backends
**********************

Zephyr uses the ``nros,can`` chosen device, else ``zephyr,canbus``. On the
S32Z270 RTU0 that is ``&can0``, which Zephyr's own board devicetree
(``s32z2xxdc2_s32z270_rtu0.dts``) chooses.
Real bus validation requires the board CAN pins to be connected to an external
CAN transceiver and bus.

``freertos-posix`` uses Linux SocketCAN on the image's device
(``[image.<id>.can] device``). To use another interface, change that row.
The Zephyr test program ``--can-output-test``
(``actuation_module/src/asi_tests/asi_can_output_test_zephyr/src/can_output_test.cpp``) validates the encoder and
the output modes over the FVP's CAN loopback controller, or over the UDP
tunnel on the tap network.

Host SocketCAN (``vcan`` or a real adapter), the Zephyr FVP UDP tunnel, and
the CARLA ego bridge are specified in :doc:`can_carla_integration` and
:doc:`can_carla_implementation_plan`. Those paths sit on top of this
placeholder contract and carry the frames unchanged.
