# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# asi_unit_test: the node unit test, asi_unit_test::UnitTest, registered as a
# nano-ros component (RFC-0057). unit_test_bringup's launch file starts it,
# and each image's entry is generated from that bringup, on every board
# (FreeRTOS POSIX, QEMU mps3-an536, the FVP), so this package names no board.

cmake_minimum_required(VERSION 3.22.1)
project(asi_unit_test LANGUAGES C CXX)

nano_ros_auto_add_library(unit_test_lib STATIC src/unit_test.cpp)
nros_components_register_node(unit_test_lib
  PLUGIN     asi_unit_test::UnitTest
  EXECUTABLE unit_test
  TYPED
  SHAPE      rclcpp
  HEADER     asi_unit_test/unit_test.hpp
)
target_link_libraries(unit_test_lib PUBLIC asi_common)
target_compile_features(unit_test_lib PUBLIC cxx_std_17)
