// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi_dds_loopback_test::DdsLoopbackTest -- one node publishes a steering
// report and receives it back on the same topic. A 1 s timer publishes until
// two reports arrived ("DDS loopback test passed") or 20 went unanswered
// (exit non-zero). dds_loopback_test_bringup's launch file starts it.

#ifndef ASI_DDS_LOOPBACK_TEST__DDS_LOOPBACK_TEST_HPP_
#define ASI_DDS_LOOPBACK_TEST__DDS_LOOPBACK_TEST_HPP_

#include <rclcpp/rclcpp.hpp>

#include "autoware/autoware_msgs/messages.hpp"

namespace asi_dds_loopback_test
{

class DdsLoopbackTest : public rclcpp::Node
{
public:
  explicit DdsLoopbackTest(rclcpp::NodeHandle handle);

private:
  void on_tick();
  void on_steering_report(const SteeringReportMsg & msg);

  rclcpp::Publisher<SteeringReportMsg>::SharedPtr pub_;
  rclcpp::Timer::SharedPtr timer_;
  int received_{0};
  int published_{0};
  bool done_{false};
};

}  // namespace asi_dds_loopback_test

#endif  // ASI_DDS_LOOPBACK_TEST__DDS_LOOPBACK_TEST_HPP_
