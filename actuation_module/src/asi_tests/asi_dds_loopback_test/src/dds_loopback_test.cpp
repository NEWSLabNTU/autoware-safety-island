// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// The DDS loopback test; see dds_loopback_test.hpp.

#include "asi_dds_loopback_test/dds_loopback_test.hpp"

#include <chrono>
#include <cstdlib>

#include "common/clock/clock.hpp"
#include "common/logger/logger.hpp"

using namespace common::logger;

namespace asi_dds_loopback_test
{

namespace
{
constexpr const char * kTopic = "/vehicle/status/steering_status";
constexpr int kNeeded = 2;
constexpr int kMaxPublishes = 20;
}  // namespace

DdsLoopbackTest::DdsLoopbackTest(rclcpp::NodeHandle handle)
: rclcpp::Node(handle, "dds_loopback_test")
{
  log_info("--------------------------------\n");
  log_info("Starting DDS loopback test\n");
  log_info("--------------------------------\n");
  create_subscription<SteeringReportMsg>(
    kTopic, rclcpp::QoS::default_profile(),
    [this](const SteeringReportMsg & msg) { on_steering_report(msg); });
  pub_ = create_publisher<SteeringReportMsg>(kTopic);
  timer_ = create_wall_timer(rclcpp::Duration::from_seconds(1.0), [this]() { on_tick(); });
}

void DdsLoopbackTest::on_steering_report(const SteeringReportMsg & msg)
{
  log_info("\n------ STEERING REPORT ------\n");
  log_info("Timestamp: %f\n", Clock::toDouble(msg.stamp));
  log_info("Steering tire angle: %f\n", msg.steering_tire_angle);
  log_info("-------------------------------\n");
  ++received_;
}

void DdsLoopbackTest::on_tick()
{
  if (done_) {
    return;
  }
  if (received_ >= kNeeded) {
    log_info("DDS loopback test passed\n");
    done_ = true;
    return;
  }
  if (published_ >= kMaxPublishes) {
    log_error("DDS loopback subscriber did not receive enough steering reports\n");
    std::exit(1);
  }
  SteeringReportMsg msg{};
  msg.stamp = Clock::toRosTime(Clock::now());
  msg.steering_tire_angle = 0.5;
  if (!pub_->publish(msg).ok()) {
    log_error("Failed to publish DDS loopback steering report\n");
    std::exit(1);
  }
  ++published_;
}

}  // namespace asi_dds_loopback_test

// Unqualified, so the marker reads asi_dds_loopback_test::DdsLoopbackTest.
using namespace asi_dds_loopback_test;
NROS_COMPONENT(DdsLoopbackTest);
