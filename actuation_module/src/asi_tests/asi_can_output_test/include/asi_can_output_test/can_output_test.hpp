// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi_can_output_test::CanOutputTest -- checks the control command encoders,
// the output modes and the UDP tunnel datagram, then sends a command through
// nano-ros's CAN frame driver (over the CAN loopback device, or the UDP tunnel
// on the tap image) and reads the frames back. It creates no ROS endpoint; a
// timer runs the checks once and the last line is "CAN output tests passed".
// can_output_test_bringup's launch file starts it.

#ifndef ASI_CAN_OUTPUT_TEST__CAN_OUTPUT_TEST_HPP_
#define ASI_CAN_OUTPUT_TEST__CAN_OUTPUT_TEST_HPP_

#include <rclcpp/rclcpp.hpp>

namespace asi_can_output_test
{

class CanOutputTest : public rclcpp::Node
{
public:
  explicit CanOutputTest(rclcpp::NodeHandle handle);

private:
  void on_tick();

  rclcpp::Timer::SharedPtr timer_;
  bool done_{false};
};

}  // namespace asi_can_output_test

#endif  // ASI_CAN_OUTPUT_TEST__CAN_OUTPUT_TEST_HPP_
