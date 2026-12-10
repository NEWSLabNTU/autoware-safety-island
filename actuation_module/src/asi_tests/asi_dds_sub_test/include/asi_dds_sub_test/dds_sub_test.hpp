// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// asi_dds_sub_test::DdsSubTest -- subscribes to every controller input topic
// and to the controller's control output, and logs each sample, so a host
// publisher (or the controller image) can check the ROS 2 <-> board message
// conversion and the round trip. dds_sub_test_bringup's launch file starts it.

#ifndef ASI_DDS_SUB_TEST__DDS_SUB_TEST_HPP_
#define ASI_DDS_SUB_TEST__DDS_SUB_TEST_HPP_

#include <rclcpp/rclcpp.hpp>

#include "autoware/autoware_msgs/messages.hpp"

namespace asi_dds_sub_test
{

class DdsSubTest : public rclcpp::Node
{
public:
  explicit DdsSubTest(rclcpp::NodeHandle handle);

private:
  void on_steering_report(const SteeringReportMsg & msg);
  void on_operation_mode_state(const OperationModeStateMsg & msg);
  void on_odometry(const OdometryMsg & msg);
  void on_acceleration(const AccelerationMsg & msg);
  void on_trajectory(const TrajectoryMsg_Raw & msg);
  void on_control_cmd(const ControlMsg & msg);

  rclcpp::Timer::SharedPtr timer_;
  int trajectory_count_{0};
  int control_cmd_count_{0};
};

}  // namespace asi_dds_sub_test

#endif  // ASI_DDS_SUB_TEST__DDS_SUB_TEST_HPP_
