// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// The node unit test: parameters, a node timer, a publish/subscribe round
// trip on one topic, and the clock conversions. See unit_test.hpp for how the
// checks are split between the constructor and the timer.

#include "asi_unit_test/unit_test.hpp"

#include <chrono>
#include <cmath>
#include <cstdlib>

#include "common/clock/clock.hpp"
#include "common/logger/logger.hpp"

using namespace common::logger;

// A failed check exits non-zero rather than assert()s: the release builds
// compile assert out, and `nros run --expect` grades the image by its log.
#define ASSERT_MSG(condition, message) \
  do { \
    if (!(condition)) { \
      log_error("Assertion failed: %s\n", message); \
      std::exit(1); \
    } \
  } while (0)

namespace asi_unit_test
{

namespace
{
constexpr int kTickMs = 100;
// How long a dispatch check may wait, in timer ticks (2 s).
constexpr int kWaitTicks = 20;
constexpr int kRounds = 3;
constexpr const char * kPoseTopic = "test_pose";
}  // namespace

UnitTest::UnitTest(rclcpp::NodeHandle handle)
: rclcpp::Node(handle, "test_node")
{
  log_info("=== Starting Node Test Suite ===\n");
  // Backs the parameter write on_tick exercises from dispatch context.
  (void)declare_parameter<int64_t>("int_param", 0);
  pose_pub_ = create_publisher<PoseStampedMsg>(kPoseTopic);
  create_subscription<PoseStampedMsg>(
    kPoseTopic, rclcpp::QoS::default_profile(),
    [this](const PoseStampedMsg & msg) { on_pose(msg); });
  timer_ = create_wall_timer(
    rclcpp::Duration::from_nanoseconds(int64_t{kTickMs} * 1000000), [this]() { on_tick(); });

  test_parameters();
  log_info("=== Testing Timer Operations ===\n");
}

void UnitTest::test_parameters()
{
  log_info("=== Testing Parameters ===\n");
  ASSERT_MSG(declare_parameter<bool>("enabled", true) == true,
             "Parameter declaration failed");
  ASSERT_MSG(has_parameter("enabled"), "Should have declared parameter");
  ASSERT_MSG(get_parameter<bool>("enabled") == true, "Parameter value retrieval failed");
  ASSERT_MSG(set_parameter<bool>("enabled", false).ok(), "Parameter set failed");
  ASSERT_MSG(get_parameter<bool>("enabled") == false, "Updated value retrieval failed");
  ASSERT_MSG(!has_parameter("disabled"), "Should not have undeclared parameter");
  ASSERT_MSG(!set_parameter<bool>("disabled", true).ok(),
             "Should not be able to set undeclared parameter");
  log_info("Parameters tests passed\n");
}

void UnitTest::test_clock_utils()
{
  log_info("=== Testing Clock Utilities ===\n");

  const double now = Clock::now();
  log_info("Current time: %f\n", now);
  ASSERT_MSG(now > 0, "Current time should be positive");

  // Round trip: double -> ROS time -> double.
  const double test_time = 1234.567;
  const TimeMsg ros_time = Clock::toRosTime(test_time);
  ASSERT_MSG(ros_time.sec == 1234, "Seconds conversion error");
  ASSERT_MSG(ros_time.nanosec == 567000000, "Nanoseconds conversion error");
  ASSERT_MSG(std::fabs(Clock::toDouble(ros_time) - test_time) < 1e-9,
             "Round-trip conversion error");

  const TimeMsg zero_ros_time = Clock::toRosTime(0.0);
  ASSERT_MSG(zero_ros_time.sec == 0, "Zero seconds conversion error");
  ASSERT_MSG(zero_ros_time.nanosec == 0, "Zero nanoseconds conversion error");

  const TimeMsg large_ros_time = Clock::toRosTime(1e9);  // ~31.7 years
  ASSERT_MSG(large_ros_time.sec == 1000000000, "Large time seconds conversion error");
  ASSERT_MSG(large_ros_time.nanosec == 0, "Large time nanoseconds conversion error");

  const TimeMsg precise_ros_time = Clock::toRosTime(12.000000008);  // 12 s + 8 ns
  ASSERT_MSG(precise_ros_time.sec == 12, "Precise time seconds conversion error");
  ASSERT_MSG(precise_ros_time.nanosec == 8, "Precise time nanoseconds conversion error");

  log_info("Clock Utilities tests passed\n");
}

void UnitTest::on_pose(const PoseStampedMsg & msg)
{
  pose_received_ = true;
  pose_x_ = msg.pose.position.x;
  pose_y_ = msg.pose.position.y;
  pose_z_ = msg.pose.position.z;
  log_info("Received pose: (%.1f, %.1f, %.1f)\n", pose_x_, pose_y_, pose_z_);
}

void UnitTest::on_tick()
{
  if (phase_ == Phase::DONE) {
    return;
  }
  ++tick_count_;
  ++phase_ticks_;
  log_info("Timer #%d\n", tick_count_);
  // A parameter write from a dispatched callback.
  (void)set_parameter<int64_t>("int_param", tick_count_);

  switch (phase_) {
    case Phase::TIMER:
      // The timer fired twice: dispatch works.
      if (tick_count_ >= 2) {
        log_info("Timer Operations tests passed\n");
        log_info("=== Testing DDS Communication ===\n");
        phase_ = Phase::DDS_PUBLISH;
      }
      break;

    case Phase::DDS_PUBLISH: {
      PoseStampedMsg msg{};
      msg.pose.position.x = round_ * 1.0;
      msg.pose.position.y = round_ * 2.0;
      msg.pose.position.z = round_ * 3.0;
      pose_received_ = false;
      (void)pose_pub_->publish(msg);
      phase_ = Phase::DDS_WAIT;
      phase_ticks_ = 0;
      break;
    }

    case Phase::DDS_WAIT:
      if (pose_received_) {
        ASSERT_MSG(pose_x_ == round_ * 1.0, "X coordinate mismatch");
        ASSERT_MSG(pose_y_ == round_ * 2.0, "Y coordinate mismatch");
        ASSERT_MSG(pose_z_ == round_ * 3.0, "Z coordinate mismatch");
        if (++round_ == kRounds) {
          log_info("DDS Communication tests passed\n");
          phase_ = Phase::CLOCK;
        } else {
          phase_ = Phase::DDS_PUBLISH;
        }
      } else {
        ASSERT_MSG(phase_ticks_ < kWaitTicks, "Message delivery timeout");
      }
      break;

    case Phase::CLOCK:
      test_clock_utils();
      log_info("\n=== All Tests Passed ===\n");
      phase_ = Phase::DONE;
      break;

    case Phase::DONE:
      break;
  }
}

}  // namespace asi_unit_test

// Unqualified, so the marker reads asi_unit_test::UnitTest (NROS_PKG_NAME is
// the package; see controller_pkg/src/controller.cpp).
using namespace asi_unit_test;
NROS_COMPONENT(UnitTest);
