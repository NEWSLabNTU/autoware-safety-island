#!/usr/bin/env python3
# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
"""Measure a running Safety Island's control timing from its own topics.

Joins the island's DDS domain (run it with ROS_DOMAIN_ID set to that domain,
2 in the demo) and records for --seconds:

  * the lateral (MPC) and longitudinal (PID) solve times the island publishes
    on .../debug/processing_time_ms, measured on the island itself;
  * the control_cmd period, both from the island's own stamps (its clock, so
    no network jitter) and from the arrival times here (what a consumer sees).

Prints one summary block and exits 0 when samples arrived, 1 otherwise.
--period-ms is the declared control period the misses are counted against.
Needs rclpy and the Autoware message packages (the Autoware image has both).
"""
import argparse
import sys
import time

import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy, HistoryPolicy

from autoware_control_msgs.msg import Control
from tier4_debug_msgs.msg import Float64Stamped

LAT = "/control/trajectory_follower/lateral/debug/processing_time_ms"
LON = "/control/trajectory_follower/longitudinal/debug/processing_time_ms"
CMD = "/control/trajectory_follower/control_cmd"


def stats(name, xs, period=None):
    if not xs:
        return f"{name:<22} no samples"
    s = sorted(xs)
    n = len(s)

    def q(p):
        return s[min(n - 1, int(p * n))]

    line = (f"{name:<22} n={n:<6} min={s[0]:7.2f} p50={q(0.5):7.2f} "
            f"p99={q(0.99):7.2f} max={s[-1]:7.2f} mean={sum(s) / n:7.2f} ms")
    if period is not None:
        over = sum(1 for x in s if x > period)
        line += f"  >{period:g}ms: {over}"
    return line


class Probe(Node):
    def __init__(self):
        super().__init__("island_timing_probe")
        qos = QoSProfile(depth=50, reliability=ReliabilityPolicy.BEST_EFFORT,
                         history=HistoryPolicy.KEEP_LAST)
        self.lat, self.lon = [], []
        self.stamp_dt, self.arrive_dt = [], []
        self._last_stamp = None
        self._last_arrive = None
        self.create_subscription(Float64Stamped, LAT, lambda m: self.lat.append(m.data), qos)
        self.create_subscription(Float64Stamped, LON, lambda m: self.lon.append(m.data), qos)
        self.create_subscription(Control, CMD, self._on_cmd, qos)

    def _on_cmd(self, m):
        now = time.monotonic()
        st = m.stamp.sec + m.stamp.nanosec * 1e-9
        if self._last_stamp is not None and st > self._last_stamp:
            self.stamp_dt.append((st - self._last_stamp) * 1e3)
        if self._last_arrive is not None:
            self.arrive_dt.append((now - self._last_arrive) * 1e3)
        self._last_stamp, self._last_arrive = st, now


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--seconds", type=float, default=60.0)
    ap.add_argument("--period-ms", type=float, default=30.0)
    ap.add_argument("--csv", help="write lat,lon solve times (ms) here")
    a = ap.parse_args()

    rclpy.init()
    p = Probe()
    end = time.monotonic() + a.seconds
    while time.monotonic() < end:
        rclpy.spin_once(p, timeout_sec=0.1)

    print(f"island timing over {a.seconds:g} s (declared period {a.period_ms:g} ms)")
    print(stats("lateral solve (MPC)", p.lat))
    print(stats("longitudinal (PID)", p.lon))
    both = [x + y for x, y in zip(p.lat, p.lon)]
    print(stats("lat+lon", both, a.period_ms))
    print(stats("cmd period (stamps)", p.stamp_dt, a.period_ms * 1.5))
    print(stats("cmd period (arrival)", p.arrive_dt, a.period_ms * 1.5))
    if a.csv:
        with open(a.csv, "w") as f:
            f.write("lat_ms,lon_ms\n")
            for x, y in zip(p.lat, p.lon):
                f.write(f"{x:.3f},{y:.3f}\n")
    p.destroy_node()
    rclpy.shutdown()
    return 0 if (p.lat or p.stamp_dt) else 1


if __name__ == "__main__":
    sys.exit(main())
