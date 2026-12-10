// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi_dds_pub_test::DdsPubTest -- publishes every controller input topic at
// 10 Hz (the controller's input cadence), so a host subscriber or the
// controller image can check the ROS 2 <-> board message conversion.
// dds_pub_test_bringup's launch file starts it.

#ifndef ASI_DDS_PUB_TEST__DDS_PUB_TEST_HPP_
#define ASI_DDS_PUB_TEST__DDS_PUB_TEST_HPP_

#include <rclcpp/rclcpp.hpp>

#include "autoware/autoware_msgs/messages.hpp"

namespace asi_dds_pub_test
{

class DdsPubTest : public rclcpp::Node
{
public:
  explicit DdsPubTest(rclcpp::NodeHandle handle);

private:
  void on_tick();

  rclcpp::Publisher<SteeringReportMsg>::SharedPtr steering_pub_;
  rclcpp::Publisher<TrajectoryMsg_Raw>::SharedPtr trajectory_pub_;
  rclcpp::Publisher<OdometryMsg>::SharedPtr odometry_pub_;
  rclcpp::Publisher<AccelerationMsg>::SharedPtr acceleration_pub_;
  rclcpp::Publisher<OperationModeStateMsg>::SharedPtr operation_mode_pub_;
  rclcpp::Timer::SharedPtr timer_;
};

}  // namespace asi_dds_pub_test

#endif  // ASI_DDS_PUB_TEST__DDS_PUB_TEST_HPP_
