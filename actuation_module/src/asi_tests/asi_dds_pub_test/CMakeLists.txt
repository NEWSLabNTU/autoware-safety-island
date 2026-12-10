# Copyright (c) 2026, NEWSLab NTU.
# SPDX-License-Identifier: Apache-2.0
#
# asi_dds_pub_test: the DDS publisher test, asi_dds_pub_test::DdsPubTest, registered as a nano-ros
# component (RFC-0057). Its bringup's launch file starts it and each image's
# entry is generated from that bringup, so this package names no board.

cmake_minimum_required(VERSION 3.22.1)
project(asi_dds_pub_test LANGUAGES C CXX)

nano_ros_auto_add_library(dds_pub_test_lib STATIC src/dds_pub.cpp)
nros_components_register_node(dds_pub_test_lib
  PLUGIN     asi_dds_pub_test::DdsPubTest
  EXECUTABLE dds_pub_test
  TYPED
  SHAPE      rclcpp
  HEADER     asi_dds_pub_test/dds_pub_test.hpp
)
target_link_libraries(dds_pub_test_lib PUBLIC asi_common)
target_compile_features(dds_pub_test_lib PUBLIC cxx_std_17)
