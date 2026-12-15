#ifndef COMMON__CAN__CONTROL_COMMAND_CAN_OUTPUT_HPP_
#define COMMON__CAN__CONTROL_COMMAND_CAN_OUTPUT_HPP_

#include <cstddef>
#include <cstdint>
#include <cstring>

#include <rclcpp/can.hpp>

#include "autoware/autoware_msgs/messages.hpp"
#include "common/can/can_fd_frame.hpp"
#include "common/can/can_frame.hpp"
#include "common/can/control_command_encoder.hpp"
#include "common/can/control_command_output_mode.hpp"
#include "common/logger/logger.hpp"

namespace common::can
{

// The CAN output goes through nano-ros's CAN frame driver
// (<nros/platform_can.h>), wrapped by rclcpp::can::Bus. The board picks the
// backend (Zephyr's CAN API, SocketCAN on a Linux-process board, a board
// package's driver, the census mock, or nano-ros's weak fail-loud defaults,
// whose open returns ENOTSUP, on an image with no backend) and the image
// names the device: devicetree on Zephyr (the `nros,can` chosen, else
// `zephyr,canbus`), `[image.<id>.can] device` in system.toml on a host board.
// The island keeps the frame ids, the payload layout and the classic/FD
// choice (want_fd).

// How long a send waits for the controller to take a frame.
constexpr uint32_t kCanSendTimeoutUs = 10000U;

inline rclcpp::can::Frame to_bus_frame(const CanFrame & frame)
{
  rclcpp::can::Frame wire{};
  wire.id = frame.id;
  wire.flags = frame.extended ? static_cast<uint8_t>(NROS_PLATFORM_CAN_FLAG_EXT) : 0U;
  wire.len = frame.dlc;
  std::memcpy(wire.data, frame.data.data(), frame.dlc);
  return wire;
}

inline rclcpp::can::Frame to_bus_frame(const CanFdFrame & frame)
{
  rclcpp::can::Frame wire{};
  wire.id = frame.id;
  wire.flags = static_cast<uint8_t>(
    NROS_PLATFORM_CAN_FLAG_FD | (frame.brs ? NROS_PLATFORM_CAN_FLAG_BRS : 0U));
  wire.len = frame.length;
  std::memcpy(wire.data, frame.data.data(), frame.length);
  return wire;
}

class ControlCommandCanOutput
{
public:
  ControlCommandCanOutput() = default;
  ControlCommandCanOutput(const ControlCommandCanOutput &) = delete;
  ControlCommandCanOutput & operator=(const ControlCommandCanOutput &) = delete;

  /// Open the CAN device: the image's (`device` nullptr) or the named one.
  /// `want_fd` sends the one-frame CAN-FD command instead of the classic
  /// three-frame batch; it is the application's choice, not the image's.
  bool init(const bool want_fd = false, const char * device = nullptr)
  {
    fd_active_ = false;
    initialized_ = false;
    const char * name = device != nullptr ? device : "the image's CAN device";
    const rclcpp::can::Status status = bus_.open(device, want_fd);
    if (!status.ok()) {
      log_error(
        "CAN open failed for %s (format=%s): %s (%d)",
        name, want_fd ? "fd" : "classic", status.name(), static_cast<int>(status.code()));
      return false;
    }
    initialized_ = true;
    fd_active_ = bus_.fd_active();
    log_info(
      "CAN opened %s (format=%s, fd_active=%d)",
      name, want_fd ? "fd" : "classic", fd_active_ ? 1 : 0);
    return true;
  }

  bool initialized() const
  {
    return initialized_;
  }

  bool send(
    const ControlMsg & msg, const ControlCommandOutputMode mode,
    const CommandSupervisionStatus & supervision = {})
  {

    if (!output_mode_uses_can(mode)) {
      return true;
    }

    if (!initialized_) {
      log_error("CAN output is not initialized");
      return false;
    }

    if (fd_active_) {
      const auto encoded = encode_control_command_fd(msg, mode, sequence_, supervision);
      if (!encoded.ok) {
        log_error("CAN-FD control command encoding failed: %s", encoded.error);
        return false;
      }

      if (encoded.count != 0U) {
        if (encoded.frame.length > kCanFdMaxDataLength) {
          log_error("CAN-FD frame id=0x%03x has length=%u",
            static_cast<unsigned int>(encoded.frame.id),
            static_cast<unsigned int>(encoded.frame.length));
          return false;
        }
        const rclcpp::can::Status status =
          bus_.send(to_bus_frame(encoded.frame), kCanSendTimeoutUs);
        if (!status.ok()) {
          log_error(
            "CAN-FD control command send failed for id=0x%03x: %s (%d)",
            static_cast<unsigned int>(encoded.frame.id), status.name(),
            static_cast<int>(status.code()));
          return false;
        }
      }

      ++sequence_;
      return true;
    }

    const auto encoded = encode_control_command(msg, mode, sequence_, supervision);
    if (!encoded.ok) {
      log_error("CAN control command encoding failed: %s", encoded.error);
      return false;
    }

    // The classic three-frame command, frame by frame; stops at the first
    // failure.
    for (std::size_t index = 0U; index < encoded.count; ++index) {
      const CanFrame & frame = encoded.frames[index];
      if (frame.dlc > kCanMaxDataLength) {
        log_error("CAN frame id=0x%03x has dlc=%u", static_cast<unsigned int>(frame.id),
          static_cast<unsigned int>(frame.dlc));
        return false;
      }
      const rclcpp::can::Status status = bus_.send(to_bus_frame(frame), kCanSendTimeoutUs);
      if (!status.ok()) {
        log_error(
          "CAN control command send failed for id=0x%03x: %s (%d)",
          static_cast<unsigned int>(frame.id), status.name(), static_cast<int>(status.code()));
        return false;
      }
    }

    ++sequence_;
    return true;
  }

private:
  // No lock: the controller opens the device in its constructor, before the
  // executor spins, and sends from its control timer alone (one sched task).
  rclcpp::can::Bus bus_;
  bool initialized_{false};
  bool fd_active_{false};
  uint16_t sequence_{0U};
};

}  // namespace common::can

#endif  // COMMON__CAN__CONTROL_COMMAND_CAN_OUTPUT_HPP_
