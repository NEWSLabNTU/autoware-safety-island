# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# asi_can_output_test: the CAN output test, asi_can_output_test::CanOutputTest, registered as a nano-ros
# component (RFC-0057). Its bringup's launch file starts it and each image's
# entry is generated from that bringup, so this package names no board.

cmake_minimum_required(VERSION 3.22.1)
project(asi_can_output_test LANGUAGES C CXX)

nano_ros_auto_add_library(can_output_test_lib STATIC src/can_output_test.cpp)
nros_components_register_node(can_output_test_lib
  PLUGIN     asi_can_output_test::CanOutputTest
  EXECUTABLE can_output_test
  TYPED
  SHAPE      rclcpp
  HEADER     asi_can_output_test/can_output_test.hpp
)
target_link_libraries(can_output_test_lib PUBLIC asi_common)
target_compile_features(can_output_test_lib PUBLIC cxx_std_17)
