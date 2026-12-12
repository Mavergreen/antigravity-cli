cmake_minimum_required(VERSION 3.25)

file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/UPSTREAM_VERSION" ANTIGRAVITY_UPSTREAM LIMIT_COUNT 1)
set(ANTIGRAVITY_VERSION "${ANTIGRAVITY_UPSTREAM}")
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION")
  file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" ANTIGRAVITY_VERSION LIMIT_COUNT 1)
endif()

project(Antigravity LANGUAGES C OBJC)

find_package(MavericksShipyard REQUIRED)
include(Mavericks)
include(MavericksCompatGuard)
include(MavericksMode)
mavericks_build_mode(MAVERICKS_MODE)
message(STATUS "Antigravity for Mavericks ${ANTIGRAVITY_VERSION}: build mode ${MAVERICKS_MODE}")

add_library(agy-seatbelt SHARED src/agy-seatbelt.c)
set_target_properties(agy-seatbelt PROPERTIES
  OUTPUT_NAME "agy-seatbelt"
  INSTALL_NAME_DIR "@rpath")
mavericks_assert_binary_compatible(agy-seatbelt)

option(ANTIGRAVITY_BUILD_UPDATER "Build the Sparkle updater (needs antigravity-cli in the installed shipyard's product registry)" OFF)

if(ANTIGRAVITY_BUILD_UPDATER)
  include(MavericksSparkle)
  mavericks_add_updater_app(
    PRODUCT antigravity-cli
    PRODUCT_NAME "Mavericks Antigravity CLI"
    ALLOW_GENERIC
    VERSION "${ANTIGRAVITY_VERSION}"
    CONFIRM_TITLE "Mavericks Antigravity CLI updated"
    CONFIRM_BODY "The next agy you start uses the new launcher.")
endif()
