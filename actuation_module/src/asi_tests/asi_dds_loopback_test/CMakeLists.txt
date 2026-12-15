# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# asi_dds_loopback_test: the DDS loopback test, asi_dds_loopback_test::DdsLoopbackTest, registered as a nano-ros
# component (RFC-0057). Its bringup's launch file starts it and each image's
# entry is generated from that bringup, so this package names no board.

cmake_minimum_required(VERSION 3.22.1)
project(asi_dds_loopback_test LANGUAGES C CXX)

nano_ros_auto_add_library(dds_loopback_test_lib STATIC src/dds_loopback_test.cpp)
nros_components_register_node(dds_loopback_test_lib
  PLUGIN     asi_dds_loopback_test::DdsLoopbackTest
  EXECUTABLE dds_loopback_test
  TYPED
  SHAPE      rclcpp
  HEADER     asi_dds_loopback_test/dds_loopback_test.hpp
)
target_link_libraries(dds_loopback_test_lib PUBLIC asi_common)
target_compile_features(dds_loopback_test_lib PUBLIC cxx_std_17)
