#include <cassert>
#include <cstdlib>
#include <cstring>

#include "autoware/autoware_msgs/messages.hpp"
#include "common/can/control_command_can_output.hpp"
#include "common/logger/logger.hpp"

// A host program, not an image: it links nano-ros's SocketCAN backend of the
// platform CAN frame driver (<nros/platform_can.h>) and no image hands it a
// device, so it opens vcan0 by name.

#define ASSERT_MSG(condition, message) \
  do { \
    if (!(condition)) { \
      log_error("Assertion failed: %s", message); \
      assert(false && message); \
    } \
  } while (0)

namespace
{
constexpr const char * kIface = "vcan0";
}

static ControlMsg make_sample_control_msg()
{
  ControlMsg msg{};
  msg.stamp.sec = 12;
  msg.stamp.nanosec = 345000000;
  msg.lateral.stamp = msg.stamp;
  msg.lateral.steering_tire_angle = 0.125F;
  msg.lateral.steering_tire_rotation_rate = -0.5F;
  msg.lateral.is_defined_steering_tire_rotation_rate = true;
  msg.longitudinal.stamp = msg.stamp;
  msg.longitudinal.velocity = 12.25F;
  msg.longitudinal.acceleration = -1.5F;
  msg.longitudinal.jerk = 0.0F;
  msg.longitudinal.is_defined_acceleration = true;
  msg.longitudinal.is_defined_jerk = false;
  return msg;
}

// Fail-closed check for an interface below the CAN-FD MTU (run with the vcan
// MTU lowered by run-vcan-roundtrip.sh).
static int expect_fd_init_failure()
{
  common::can::ControlCommandCanOutput output;
  ASSERT_MSG(!output.init(true, kIface), "CAN-FD init fails closed below the FD MTU");
  log_info("low-MTU CAN-FD init failed closed");
  return 0;
}

int main(int argc, char ** argv)
{
  if (argc > 1 && std::strcmp(argv[1], "expect-fd-init-failure") == 0) {
    log_info("=== Starting SocketCAN low-MTU FD check ===");
    return expect_fd_init_failure();
  }

  log_info("=== Starting SocketCAN vcan sender ===");

  // No image named a device for this program, so open(NULL) has none.
  {
    rclcpp::can::Bus bus;
    ASSERT_MSG(!bus.open().ok(), "no image device fails open");
    ASSERT_MSG(!bus.open("does_not_exist").ok(), "missing device fails open");
  }

  common::can::ControlCommandCanOutput output;
  ASSERT_MSG(output.init(false, kIface), "SocketCAN TX initializes on vcan0");
  ASSERT_MSG(
    output.send(make_sample_control_msg(), common::can::ControlCommandOutputMode::CAN_ONLY),
    "encoded command is sent");

  const auto fd_encoded = common::can::encode_control_command_fd(
    make_sample_control_msg(), common::can::ControlCommandOutputMode::CAN_ONLY, 0U);
  ASSERT_MSG(fd_encoded.ok, "FD sample encodes");
  {
    rclcpp::can::Bus bus;
    ASSERT_MSG(bus.open(kIface).ok(), "classic SocketCAN opens vcan0");
    const rclcpp::can::Status status =
      bus.send(common::can::to_bus_frame(fd_encoded.frame), common::can::kCanSendTimeoutUs);
    ASSERT_MSG(
      status.code() == NROS_PLATFORM_CAN_ENOFD, "classic SocketCAN refuses a CAN-FD send");
  }

  ASSERT_MSG(output.init(true, kIface), "SocketCAN CAN-FD TX initializes on vcan0");
  ASSERT_MSG(
    output.send(make_sample_control_msg(), common::can::ControlCommandOutputMode::CAN_ONLY),
    "encoded command is sent as CAN-FD");

  log_info("vcan sender passed");
  return 0;
}
