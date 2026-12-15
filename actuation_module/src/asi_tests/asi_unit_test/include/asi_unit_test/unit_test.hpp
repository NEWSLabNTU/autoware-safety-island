// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi_unit_test::UnitTest -- the node unit test as a nano-ros component
// (NROS_COMPONENT, src/unit_test.cpp). unit_test_bringup's launch file starts
// it on every board; nano-ros generates the entry.
//
// The constructor creates every entity (the image is sized from them and from
// launch/system.contract.yaml) and runs the checks that need no executor: the
// parameter API. The checks that need dispatch (the timer, the publish and
// subscribe round trip) and the clock conversions run from the 10 Hz timer as
// a small state machine. A failed check logs and exits non-zero; the last
// line is "=== All Tests Passed ===", which `nros run --expect` waits for.

#ifndef ASI_UNIT_TEST__UNIT_TEST_HPP_
#define ASI_UNIT_TEST__UNIT_TEST_HPP_

#include <cstdint>

#include <rclcpp/rclcpp.hpp>

#include "autoware/autoware_msgs/messages.hpp"

namespace asi_unit_test
{

class UnitTest : public rclcpp::Node
{
public:
  explicit UnitTest(rclcpp::NodeHandle handle);

private:
  enum class Phase : uint8_t { TIMER, DDS_PUBLISH, DDS_WAIT, CLOCK, DONE };

  void on_tick();
  void on_pose(const PoseStampedMsg & msg);
  void test_parameters();
  void test_clock_utils();

  rclcpp::Publisher<PoseStampedMsg>::SharedPtr pose_pub_;
  rclcpp::Timer::SharedPtr timer_;

  Phase phase_{Phase::TIMER};
  int tick_count_{0};
  int phase_ticks_{0};
  int round_{0};
  bool pose_received_{false};
  double pose_x_{0.0};
  double pose_y_{0.0};
  double pose_z_{0.0};
};

}  // namespace asi_unit_test

#endif  // ASI_UNIT_TEST__UNIT_TEST_HPP_
