// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// The DDS subscriber test; see dds_sub_test.hpp.

#include "asi_dds_sub_test/dds_sub_test.hpp"

#include <chrono>

#include "common/clock/clock.hpp"
#include "common/logger/logger.hpp"

using namespace common::logger;

namespace asi_dds_sub_test
{

DdsSubTest::DdsSubTest(rclcpp::NodeHandle handle)
: rclcpp::Node(handle, "dds_test_sub")
{
  log_info("--------------------------------\n");
  log_info("Starting DDS subscriber\n");
  log_info("--------------------------------\n");
  const rclcpp::QoS qos = rclcpp::QoS::default_profile();
  create_subscription<SteeringReportMsg>(
    "/vehicle/status/steering_status", qos,
    [this](const SteeringReportMsg & msg) { on_steering_report(msg); });
  create_subscription<TrajectoryMsg_Raw>(
    "/planning/trajectory", qos,
    [this](const TrajectoryMsg_Raw & msg) { on_trajectory(msg); });
  create_subscription<OdometryMsg>(
    "/localization/kinematic_state", qos,
    [this](const OdometryMsg & msg) { on_odometry(msg); });
  create_subscription<AccelerationMsg>(
    "/localization/acceleration", qos,
    [this](const AccelerationMsg & msg) { on_acceleration(msg); });
  create_subscription<OperationModeStateMsg>(
    "/system/operation_mode/state", qos,
    [this](const OperationModeStateMsg & msg) { on_operation_mode_state(msg); });
  create_subscription<ControlMsg>(
    "/control/trajectory_follower/control_cmd", qos,
    [this](const ControlMsg & msg) { on_control_cmd(msg); });
  timer_ = create_wall_timer(
    rclcpp::Duration::from_nanoseconds(int64_t{500} * 1000000),
    []() { log_info("Callback timer\n"); });
  log_info("DDS subscriber started\n");
}

void DdsSubTest::on_steering_report(const SteeringReportMsg & msg)
{
  log_info("\n------ STEERING REPORT ------\n");
  log_info("Timestamp: %f\n", Clock::toDouble(msg.stamp));
  log_info("-------------------------------\n");
}

void DdsSubTest::on_operation_mode_state(const OperationModeStateMsg & msg)
{
  log_info("\n------ OPERATION MODE STATE ------\n");
  log_info("Timestamp: %f\n", Clock::toDouble(msg.stamp));
  log_info("-------------------------------\n");
}

void DdsSubTest::on_odometry(const OdometryMsg & msg)
{
  log_info("\n------ ODOMETRY ------\n");
  log_info("Timestamp: %f\n", Clock::toDouble(msg.header.stamp));
  log_info("-------------------------------\n");
}

void DdsSubTest::on_acceleration(const AccelerationMsg & msg)
{
  log_info("\n------ ACCELERATION ------\n");
  log_info("Timestamp: %f\n", Clock::toDouble(msg.header.stamp));
  log_info("-------------------------------\n");
}

void DdsSubTest::on_trajectory(const TrajectoryMsg_Raw & msg)
{
  TrajectoryMsg trajectory_msg(&msg);  // Raw DDS sequence -> vector
  log_success("\n------ TRAJECTORY --IDX: %d ------\n", trajectory_count_++);
  log_success("Timestamp: %f\n", Clock::toDouble(trajectory_msg.header.stamp));
  log_success("Trajectory size: %d\n", static_cast<int>(trajectory_msg.points.size()));
  log_success("-------------------------------\n");
}

// Round-trip endpoint: the board's controller output. Receiving this closes
// the loop (host inputs -> board MPC/PID -> control_cmd -> host).
void DdsSubTest::on_control_cmd(const ControlMsg & msg)
{
  log_success("\n====== CONTROL CMD #%d (from board) ======\n", control_cmd_count_++);
  log_success("Timestamp: %f\n", Clock::toDouble(msg.stamp));
  log_success("steering_tire_angle: %f rad\n", msg.lateral.steering_tire_angle);
  log_success("accel: %f m/s^2  velocity: %f m/s\n",
              msg.longitudinal.acceleration, msg.longitudinal.velocity);
  log_success("==========================================\n");
}

}  // namespace asi_dds_sub_test

// Unqualified, so the marker reads asi_dds_sub_test::DdsSubTest.
using namespace asi_dds_sub_test;
NROS_COMPONENT(DdsSubTest);
