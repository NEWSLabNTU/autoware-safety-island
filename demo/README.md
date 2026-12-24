# Demo

The demo runs Autoware, the DDS domain bridge, and the visualizer using host networking.

Run compose commands from this `demo/` directory.

## AVH Safety Island

The default compose file uses `cyclonedds.xml`, where DDS Domain 2 is pinned to `tap0` for the AVH VPN path.

```bash
docker compose up -d
```

## S32Z Hardware Safety Island

Do not use the default compose file for S32Z hardware (Zephyr `zephyr-s32z` or FreeRTOS `freertos-s32z2`): `cyclonedds.xml` pins Domain 2 to `tap0`, not the board LAN. Copy the LAN template over the bind-mounted path before starting the stack:

```bash
cp cyclonedds-s32z2.xml cyclonedds.xml
# edit Domain 2 NetworkInterface to the host NIC or IP on the board LAN
docker compose up -d
```

For a board cabled straight to the host, `scripts/run-s32z2-demo.sh` does this without editing files: it layers `docker-compose.board.yaml`, which keeps Autoware's Domain 1 on `lo` and pins Domain 2 to the NIC you name, drives a mission, and measures the island's control timing on Domain 2 (`scripts/island-timing-probe.py`):

```bash
SAFETY_ISLAND_DDS_INTERFACE=enx00e04d696b9a scripts/run-s32z2-demo.sh   # the island already runs on the board
scripts/run-s32z2-demo.sh --down
```

See `documentation/user_guide/s32z_board.rst` and `documentation/user_guide/freertos_s32z2.rst` for the board-side network setup.

## FreeRTOS POSIX Safety Island

For the local FreeRTOS POSIX runtime, use the POSIX compose override. It mounts `cyclonedds.posix.xml`, which keeps Domain 1 autodetected and pins Domain 2 to a multicast-capable host interface.

```bash
SAFETY_ISLAND_DDS_INTERFACE=wlp2s0 docker compose -f docker-compose.yaml -f docker-compose.posix.yaml up -d
```

Build and run the FreeRTOS POSIX runtime from the repository root with the same interface:

```bash
./build.sh --platform freertos-posix -d build/freertos-posix

CYCLONEDDS_URI='<General><Interfaces><NetworkInterface name="wlp2s0"/></Interfaces></General>' \
  ./build/freertos-posix/actuation_posix_entry
```

Replace `wlp2s0` with the multicast-capable interface on your host, for example `eth0`.
The interface is a runtime choice (CycloneDDS's `CYCLONEDDS_URI`); the build
has no interface option. A released binary takes the same variable, before
`./actuation_freertos`.

## Autoware image, controller preset and bridge

`docker-compose.yaml` runs Autoware `universe-humble-2.0.0`, the Autoware 2.0.0
release the Safety Island targets. The bridge and visualizer Dockerfiles use the
same image; keep the three in step.

- Autoware's own trajectory follower is disabled by the control module preset
  `launch/safety_island_preset.yaml` (`trajectory_follower_mode: none`),
  launched with `control_module_preset:=safety_island`. No launch file is
  replaced.
- Autoware's diagnostic graph drops `controller_node_exe`'s `control_state`,
  which the disabled follower never publishes. Without that,
  `change_to_autonomous` fails with "The target mode is not available".
  `launch/autoware-safety-island.yaml` is the graph to pass as
  `diagnostic_graph_aggregator_graph_path`. `planning_simulator.launch.xml` does
  not accept that argument yet, so for now the demo mounts
  `launch/autoware-main.yaml` (the image's file plus the same edit) over the
  image's `autoware-main.yaml`. CI checks the copy against the pinned image.
  Delete it once the image's planning simulator accepts the argument (TODO in
  the file).
- The bridge runs the released topic contract `bridge/bridge-config.yaml`,
  which maps every topic 1:1.

`common.env` loads two CycloneDDS files: the `cyclonedds*.xml` mounted as
`/autoware/cyclonedds.xml` (interfaces, discovery), then
`bridge/cyclonedds-domain2.xml` (the released domain-2 `MaxMessageSize`, which
every domain-2 writer must use). Do not set `MaxMessageSize` for domain 2 in
the `cyclonedds*.xml` files.

See `documentation/user_guide/open_ad_kit.rst`.

## FreeRTOS POSIX CAN to CARLA (open-loop)

Bring up virtual CAN, build with CAN output, and run the host bridge. Details:
`demo/can_carla_bridge/README.md`.

```bash
sudo ip link add vcan0 type vcan
sudo ip link set up vcan0

./build.sh --platform freertos-posix -d build/freertos-posix

CYCLONEDDS_URI='<General><Interfaces><NetworkInterface name="lo"/></Interfaces></General>' \
  ./build/freertos-posix/actuation_posix_entry
python3 demo/can_carla_bridge/bridge.py --interface vcan0 --dry-run
```

`CAN_ONLY` is not built on the nano-ros branch: `build.sh` has no
`--control-output`, and the `freertos-posix` image is fixed at `DDS_AND_CAN`
on the CAN stub (no SocketCAN), so nothing reaches `vcan0` yet. The CAN path
is tested by `./build.sh --platform freertos-posix --can-output-test`
(`actuation_module/test/run-vcan-roundtrip.sh`).

From this `demo/` directory, verify the bridge output:

```bash
docker compose -f docker-compose.yaml -f docker-compose.posix.yaml exec safety-island-bridge bash -lc \
  'source /opt/ros/humble/setup.bash && source /opt/autoware/setup.bash && ROS_DOMAIN_ID=1 ros2 topic echo --once /control/trajectory_follower/control_cmd'
```

## Open AD Kit closed-loop CAN to CARLA

Autoware plus CARLA and the domain-bridge run from Open AD Kit PR
[#146](https://github.com/autowarefoundation/openadkit/pull/146)
(`deployments/safety-island-carla-simulation/`). This repository supplies
Safety Island `CAN_ONLY` and the CAN-CARLA bridge. Details:
`documentation/user_guide/can_carla_closed_loop.rst`.

From the repository root:

```bash
# in the Open AD Kit checkout:
#   git fetch origin pull/146/head && git checkout FETCH_HEAD
#   ./openadkit run safety-island-carla-simulation --gpu

sudo ip link add vcan0 type vcan
sudo ip link set up vcan0

./build.sh --platform freertos-posix -d build/freertos-posix
CYCLONEDDS_URI='<General><Interfaces><NetworkInterface name="lo"/></Interfaces></General>' \
  ./build/freertos-posix/actuation_posix_entry
python3 demo/can_carla_bridge/bridge.py --interface vcan0 --ego-role ego_vehicle
```

The same `CAN_ONLY` gap applies (see the section above).

## Zephyr FVP Safety Island

The Zephyr FVP runtime uses the default compose file because `cyclonedds.xml` already pins DDS Domain 2 to `tap0`.

Build the Zephyr FVP runtime from the repository root. Set `ARMFVP_BIN_PATH` to the directory containing `FVP_BaseR_AEMv8R` if it is not already on the FVP search path.

```bash
export ARMFVP_BIN_PATH=/path/to/fvp/bin

./build.sh --platform zephyr-fvp --network tap -d build/zephyr-fvp-tap
```

If your TAP interface is not named `tap0`, change `run.nic` in the `fvp-tap` image rows of `actuation_module/src/controller_bringup/system.toml`; the TAP interface name is embedded in the generated FVP runner command.

Set up the host TAP interface (idempotent; `--help` for options,
`--delete` to tear down):

```bash
sudo ./scripts/setup-tap.sh
```

From this `demo/` directory, start the demo containers:

```bash
docker compose up -d
```

Run FVP:

```bash
west build -d build/zephyr-fvp-tap --target run
```

## Zephyr FVP CAN to CARLA (TAP UDP)

FVP has no host-reachable CAN IP. An image whose system.toml states
`[image.<id>.can] driver = "udp"` sends each frame as one UDP datagram
(nano-ros's udp frame-driver backend), and `nros dev can-gateway` puts it on
`vcan0`.

```bash
sudo ip tuntap add dev tap0 mode tap user "$(id -un)" 2>/dev/null || true
sudo ip addr replace 192.168.10.1/24 dev tap0
sudo ip link set dev tap0 up
sudo ip link add vcan0 type vcan
sudo ip link set up vcan0

./build.sh --platform zephyr-fvp --network tap -d build/zephyr-fvp-tap
nros dev can-gateway --listen 192.168.10.1:5555 --image 192.168.10.2:5555 --can vcan0
west build -d build/zephyr-fvp-tap --target run
python3 demo/can_carla_bridge/bridge.py --interface vcan0 --timeout 5 --ego-role ego_vehicle
```

The `fvp-tap` controller image publishes on DDS only (`build.sh` has no
`--control-output`), so nothing reaches the gateway yet. The udp path runs in
the tap network's CAN output test image
(`can_output_test_bringup:can-output-fvp-tap`):
`.github/scripts/run-zephyr-fvp-tap-ci.sh`.
