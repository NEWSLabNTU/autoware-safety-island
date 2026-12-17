..
 # Copyright (c) 2021-2026, Arm Limited.
 #
 # SPDX-License-Identifier: Apache-2.0

########
Testing
########

The repository ships standalone test programs that share the same build system
as the main application. Each one replaces the controller with a small driver
that exercises one subsystem in isolation.

Pass at most one of the flags below; if more than one is passed, only the
last takes effect.

The unit and DDS loopback tests are images, run with ``nros run`` (below).
``zephyr-fvp`` and ``zephyr-s32z`` support the other test flags.
``freertos-posix`` supports the CAN output test. ``freertos-s32z2`` does not
support test build flags.

**********************************
Unit test (node + DDS round-trip)
**********************************

.. code-block:: console

  $ cd actuation_module
  $ nros run unit_test_bringup:unit-test-fvp --expect "=== All Tests Passed ===" --timeout 200

Runs the ``asi_unit_test::UnitTest`` component
(``actuation_module/src/asi_tests/asi_unit_test``), launched by
``src/unit_test_bringup``, on every board that runs it: the FVP
(``unit-test-fvp``), the FreeRTOS POSIX simulator (``unit-test-posix``) and
QEMU's mps3-an536 (``unit-test-an536``). Like the controller, each test is a
nano-ros component with a launch file and contract, and nano-ros generates
the image's entry. ``nros run`` builds the image when it is
stale and passes once the line has appeared. A Zephyr image builds against
this checkout's west workspace (``west init -l actuation_module`` and
``west update`` at the repository root): ``nros`` finds it from
``actuation_module`` with no flag. The test creates a DDS
publisher and subscriber on the same topic, drives a node timer, and checks
that messages arrive and callbacks fire as expected. Useful as a smoke test
after changes to the node, parameter or DDS paths.

**********************
DDS publisher only
**********************

.. code-block:: console

  $ ./build.sh --dds-publisher

Builds ``actuation_module/src/asi_tests/asi_dds_pub_test/src/dds_pub.cpp`` as
the image ``dds_pub_test_bringup:dds-pub-fvp`` (``-tap`` with ``--network
tap``; ``src/dds_pub_test_bringup``). The firmware creates a DDS
writer and publishes sample messages in a loop. Pair with a DDS subscriber
on another machine (for example ``ddsperf``) to validate discovery and
network path.

**********************
DDS subscriber only
**********************

.. code-block:: console

  $ ./build.sh --dds-subscriber

Builds ``actuation_module/src/asi_tests/asi_dds_sub_test/src/dds_sub.cpp`` as
the image ``dds_sub_test_bringup:dds-sub-fvp`` (``-tap`` with ``--network
tap``; ``src/dds_sub_test_bringup``). The firmware creates a DDS
reader and logs every message it receives. Pair with an external publisher
to validate the inbound path.

**********
CAN output
**********

.. code-block:: console

  $ cd actuation_module
  $ nros run can_output_test_bringup:can-output-fvp --expect "CAN output tests passed" \
      --forbid "ZEPHYR FATAL ERROR" --timeout 200

Runs ``actuation_module/src/asi_tests/asi_can_output_test/src/can_output_test.cpp`` as an image of its own
(``src/can_output_test_bringup``) on the FVP. The test validates the
control-command encoder and the output modes, then sends a command through
nano-ros's CAN frame driver over ``zephyr,can-loopback`` and reads the frames
back. ``./build.sh --can-output-test`` builds the same image (with ``--network
tap``, its ``can-output-fvp-tap`` image for the UDP tunnel below). The
``freertos-posix`` controller image sends through nano-ros's SocketCAN backend
on its ``[image.<id>.can] device`` (``vcan0``). See ``demo/can_carla_bridge/README.md``.

Network tests with no password
==============================

The vcan roundtrip and the FVP tap tunnel need a ``vcan0`` and a ``tap0``
they can configure (``CAP_NET_ADMIN`` over them). ``scripts/run-in-netns.sh``
gives a test a network namespace of its own: it starts a throwaway container
with ``docker run --rm --cap-add NET_ADMIN --device /dev/net/tun --network
none`` (an Ubuntu 22.04 helper image, ``scripts/netns/Dockerfile``, built on
first use), creates the devices inside it and runs the test there, as the
calling user unless ``--root``. It needs no sudo and no password, only a
docker the user can run (the ``docker`` group). The host's interfaces are
never touched, a host ``vcan0`` included; there is no ``--privileged`` and no
host network. The host kernel needs the ``vcan`` module (loaded on demand)
and ``/dev/net/tun``.

SocketCAN ``vcan`` roundtrip (phase-15 P7):

.. code-block:: console

  $ .github/scripts/run-freertos-vcan-ci.sh

or by hand:

.. code-block:: console

  $ ./build.sh --platform freertos-posix --can-output-test -d build/freertos-posix-can
  $ scripts/run-in-netns.sh --vcan --root -- \
      actuation_module/test/run-vcan-roundtrip.sh build/freertos-posix-can/can_vcan_sender

On ``freertos-posix``, ``--can-output-test`` builds the controller image and,
beside it, ``can_vcan_sender``: the island's encoder through nano-ros's
SocketCAN backend of ``<nros/platform_can.h>``. The sender emits one classic
batch and one CAN-FD frame on ``vcan0``; the Python decoder receives and
checks both; then, with ``vcan0`` at the classic MTU, CAN-FD init must fail
closed. ``--root`` because that check changes ``vcan0``'s MTU. Run outside a
namespace, the script still falls back to ``unshare -rn`` and exits 77 when
neither works. CI runs it in the
FreeRTOS POSIX job, whose container has ``NET_ADMIN`` (``ASI_NETNS_DIRECT=1``:
the job container is the namespace).

Python decoder golden vectors (no ``vcan``, no ``python-can``, no CARLA):

.. code-block:: console

  $ python3 demo/can_carla_bridge/test_decoder.py
  $ python3 demo/can_carla_bridge/test_bridge.py

The closed-loop deployment contract check runs in Open AD Kit PR #146:

.. code-block:: console

  $ python3 deployments/safety-island-carla-simulation/test_contract.py

Zephyr FVP TAP, CAN over UDP (phase-15 P10; needs the FVP):

.. code-block:: console

  $ export ARMFVP_BIN_PATH=~/.nros/sdk/arm-fvp/11.31.28/bin
  $ .github/scripts/run-zephyr-fvp-tap-ci.sh

or by hand:

.. code-block:: console

  $ (cd actuation_module && nros build can_output_test_bringup:can-output-fvp-tap)
  $ scripts/run-in-netns.sh --vcan --tap -- \
      actuation_module/test/run-fvp-tap-tunnel.sh

The program is the image ``can_output_test_bringup:can-output-fvp-tap``
(``actuation_module/src/can_output_test_bringup/system.toml``): the
controller's tap network (``net-fvp-tap.toml``, ``prj-fvp-tap.conf``) plus
``CAN_ONLY`` (``output_can_only.conf``) over nano-ros's udp frame-driver
backend (``[image.can-output-fvp-tap.can] driver = "udp"``, peer
``192.168.10.1:5555``), and ``run.nic = { tap = "tap0" }`` for the model.
``build.sh --network tap --can-output-test`` refuses and names it. ``--tap``
makes ``tap0`` (owned by the calling user, ``192.168.10.1/24``, up) in the
namespace; the script boots the image with ``nros run ... --expect "CAN
output tests passed"``, its frames reach the gateway on
``192.168.10.1:5555`` and land on the namespace's ``vcan0``, where the
decoder must accept a command. ``nros run`` needs the build's environment
(the CLI, west, ``ARMFVP_BIN_PATH``, the message prefixes) inside the
namespace, which the CI job container has (``ASI_NETNS_DIRECT=1``); the
plain ``run-in-netns.sh`` container does not.
The namespace is also the safe choice on a host whose LAN is already
``192.168.10.0/24``. Outside a namespace the script still uses a ``tap0``
already configured on the host, or ``unshare -rn``. CI runs it in the Zephyr
FVP job, whose container has ``NET_ADMIN`` and ``/dev/net/tun``.

The FVP tap demo with the Autoware compose stack (``scripts/run-tap-demo.sh``)
is not a test and still wants a host ``tap0`` (``sudo
scripts/setup-tap.sh``): its compose stack reaches the island over that host
interface.

The AN536 closed loop needs neither a host tap nor the compose stack:

.. code-block:: console

  $ (cd actuation_module && nros build controller_bringup:an536)
  $ scripts/run-an536-netns-demo.sh

It starts one throwaway container (``docker run --rm --cap-add NET_ADMIN
--device /dev/net/tun --network none``, the demo's bridge image) and, in its
own network namespace, brings up ``tap1`` (``10.0.2.2/24``, the AN536
image's gateway), the SNTP responder, the island on QEMU ``mps3-an536``,
``domain_bridge`` and Autoware's planning simulator
(``scripts/netns/an536-closed-loop.sh``). Domain 1 stays on ``lo``, so only
the bridged topics reach the emulated NIC. It seeds the ego pose and a goal
and passes when the island's ``control_cmd`` reaches domain 1. Logs go to
``log/an536-netns/``; the island's ``nros: heap peak`` line there is the heap
a live Autoware graph costs on the R52.

Native FVP ``--can-output-test`` without ``--network tap`` stays on
``zephyr,can-loopback``, as the image does.

************
DDS loopback
************

.. code-block:: console

  $ cd actuation_module
  $ nros run dds_loopback_test_bringup:dds-loopback-fvp --expect "DDS loopback test passed" --timeout 200

Runs ``actuation_module/src/asi_tests/asi_dds_loopback_test/src/dds_loopback_test.cpp`` as an image of its own
(``src/dds_loopback_test_bringup``), on the same boards as the unit
test. ``dds_loopback_test_bringup:dds-loopback-fvp-stats`` adds the thread
runtime statistics; the FVP lane runs it with ``--settle`` so the console
holds the whole thread-analyzer report for its stack check.
``./build.sh --dds-loopback-test`` still builds it as a Zephyr test program,
for the real-time evaluation's ``--trace`` builds.

*************
Rosbag replay
*************

.. code-block:: console

  $ ./build.sh --platform freertos-posix
  $ .github/scripts/run-freertos-posix-replay-ci.sh

Runs the FreeRTOS POSIX controller against the recorded follower inputs in
``actuation_module/test/rosbag_test/rosbag`` and records the ``control_cmd``
it publishes. The check passes when the steering follows
``test_control_cmd_outputs/autoware_original_control_cmd.yaml``, what
Autoware's own follower produced for the same bag, and when the controller
latches ``SI_STOP`` and publishes only the stop command once the bag ends and
its inputs stop arriving. It needs ROS 2 and the Autoware message packages, so
run it inside the devcontainer. CI runs it as the last phase of the FreeRTOS
POSIX job.

**********************
Running tests
**********************

Zephyr test binaries are produced at
``build/<platform>/zephyr/zephyr.elf`` (``zephyr-fvp`` or ``zephyr-s32z``,
or the directory passed with ``-d``) and are deployed in exactly the same
way as the main application:

- AVH: upload via ``./avh.py`` — see :doc:`avh`.
- S32Z: flash via ``west flash`` — see :doc:`s32z_board`.
- Local FVP: boot the ELF with a locally installed Arm FVP simulator.

The test programs above are Zephyr programs. ``freertos-posix`` takes only
``--can-output-test``, which adds the host ``can_vcan_sender`` beside the
controller image:

.. code-block:: console

  $ ./build.sh --platform freertos-posix --can-output-test -d build/freertos-posix-can
  $ scripts/run-in-netns.sh --vcan --root -- \
      actuation_module/test/run-vcan-roundtrip.sh build/freertos-posix-can/can_vcan_sender

Clean between builds if switching flags:

.. code-block:: console

  $ ./build.sh -c
