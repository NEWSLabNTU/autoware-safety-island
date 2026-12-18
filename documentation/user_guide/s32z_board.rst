..
 # Copyright (c) 2021-2026, Arm Limited.
 #
 # SPDX-License-Identifier: Apache-2.0

##########################
NXP S32Z270DC2 (real HW)
##########################

This guide builds the Zephyr ``zephyr-s32z`` runtime target for the NXP S32Z270DC2
evaluation board (Cortex-R52, RTU0 core) and flashes it using the S32 Debug
Probe.

Before you start, make sure you can complete the :doc:`quickstart` on the
FVP target — the S32Z flow reuses the same development container and build
script.

*********************
Build for the S32Z
*********************

Inside the development container:

.. code-block:: console

  $ ./build.sh --platform zephyr-s32z

``build.sh`` runs ``nros build s32z``: the image ``[image.s32z]`` in
``actuation_module/src/controller_bringup/system.toml`` names
nano-ros's board ``s32z270-rtu0-zephyr``, whose descriptor names the Zephyr
board ``s32z2xxdc2@D/s32z270/rtu0`` (board revision D, the ARM Automotive
Kit).

Resulting binary:

.. code-block:: text

  build/zephyr-s32z/zephyr/zephyr.elf

**********************
Board-specific notes
**********************

The S32Z configuration lives in nano-ros's board package, Zephyr's own
revision-D board files and the image's own fragments, applied after the
application's settings
(``actuation_module/src/controller_bringup/zephyr/prj-actuation.conf``, which
also states ``CONFIG_MAIN_STACK_SIZE`` and the C++ runtime the board leaves to
the image):

- nano-ros ``packages/boards/nros-board-zephyr/boards/s32z270-rtu0-zephyr/``
  -- the board package (``s32z270-rtu0-zephyr``), which ``nros build``
  applies. Its overlay places code in ``sram2``, pins a MAC address on
  ``enetc_psi0`` (working around `Zephyr #61478
  <https://github.com/zephyrproject-rtos/zephyr/issues/61478>`_) and pins the
  PHY to index 2. Zephyr's revision-D overlay switches the console to UART9;
  its RTU0 devicetree selects ``&can0`` as ``zephyr,canbus``.
- ``actuation_module/src/controller_bringup/zephyr/prj-s32z.conf`` -- the
  image's Kconfig fragment (``[image.s32z] os_config``). Names the DDS
  interface ``ethernet@74b00000`` and raises the NXP S32 RX thread stack to
  16 KiB.
- The board descriptor's ``[knobs.zephyr] heap_size`` sizes the nros heap at
  2 MiB (the R52 is 32-bit, and the image has to fit the 7 MiB SRAM).
- ``actuation_module/west.yml`` names ``hal_nxp``, which nano-ros's own west
  allowlist leaves out.

*********************************
Connecting the S32 Debug Probe
*********************************

The NXP S32 Debug Probe sits between the host and the board: its JTAG cable
goes to the board's debug header, its USB cable to the host. Over USB it shows
up as ``15a2:0067`` ("CodeWarrior TAP") with two functions:

- a virtual serial port (``/dev/ttyACM*``, group ``dialout``) carrying the
  probe's own ``core>`` console (``netparam``, ``netstat``, ``ping`` ...);
- a virtual Ethernet link. The probe's side uses a 169.254.0.0/16 link-local
  address and runs no DHCP server, so the host's side needs a link-local
  address too. The S32 Debugger's CCS server talks to the probe over this
  link.

Give the host's side of the link an address with NetworkManager (one profile
bound to that interface; no default route, no DNS):

.. code-block:: console

  $ scripts/s32-debug-probe-usb-net.sh           # create the profile and bring it up
  $ scripts/s32-debug-probe-usb-net.sh --status  # interface, profile, address

The probe's own address is printed by ``netparam`` on its console (open
``/dev/ttyACM*`` with any serial terminal).

The S32 Debugger (its ``gta`` and CCS servers and the S32Z2/E2 Python
scripts) comes from S32 Design Studio 3.6 with the S32Z2/E2 development
package; it is NXP-licensed and not part of this repository. With it, check
the JTAG link without changing the target:

.. code-block:: console

  $ S32DEBUGGER_DIR=<S32DS>/S32DS/tools/S32Debugger/Debugger \
    GDB=<S32DS>/S32DS/tools/gdb-arm/arm32-eabi/bin/arm-none-eabi-gdb-py \
    scripts/s32-jtag-read-id.sh <probe-ip>

The script attaches to the SoC debug context (powering up the debug port and
setting the debug-enable bits, as any debug session does), reads the SIUL2
MCU ID registers MIDR1/MIDR2 and prints the part number and revision fields.
It does not reset the chip, halt a core or write memory.

.. note::

   This guide and the ``s32z270-rtu0-zephyr`` board target the S32Z270DC2
   (silicon revision 1.0). The S32Z280 (revision 2.0, e.g. on the
   S32Z280-400EVB) is a different part; check its memory map, boot core,
   console UART and Ethernet PHY against the board target before flashing
   it. On an S32Z280-400EVB the check above reads MIDR1 ``0x4D0E0010``
   (part number field 270, major 1, minor 0); map the major/minor fields to
   the silicon revision with the S32Z2 reference manual.

**********
Flashing
**********

Flash with the default Zephyr runner for the board (the NXP S32 Debug Probe
is the official supported option):

.. code-block:: console

  $ west flash

Console output comes out over UART9. Configure your serial terminal for
115200 8N1.

****************
Network setup
****************

The S32Z and the Autoware main compute (e.g. an AVA Developer Platform or
another host) must be on the same L2 network. The Zephyr image requests DHCP
— watch the console for ``dhcpv4`` log lines announcing the acquired address.

Do not reuse the AVH compose defaults for this path. ``demo/cyclonedds.xml``
pins domain 2 to ``tap0``, which is the AVH VPN / FVP TAP interface, not the
board Ethernet. Point domain 2 at the host NIC (or IP) on the same LAN as
the board. ``demo/cyclonedds-s32z2.xml`` is a starting template for a
``192.168.0.0/24`` bench; copy it and set ``NetworkInterface`` to the host
interface if the LAN differs.

From ``demo/``, replace the TAP XML that compose bind-mounts
(``./cyclonedds.xml`` → ``/autoware/cyclonedds.xml``) with the LAN template
before bringing the stack up:

.. code-block:: console

  $ cp cyclonedds-s32z2.xml cyclonedds.xml
  $ # edit Domain 2 NetworkInterface to the host NIC or IP on the board LAN
  $ docker compose up

If you have trouble with discovery or dropped messages, see
:doc:`troubleshooting`.
