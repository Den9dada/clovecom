# Project-level configuration.
cmake_minimum_required(VERSION 3.14)
project(clovecom LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "clovecom")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# Define build configuration option.
get_property(IS_MULTICONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(IS_MULTICONFIG)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()
# Define settings for the Profile build mode.
set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Use Unicode for all projects.
add_definitions(-DUNICODE -D_UNICODE)

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /wd"4100" /FS)
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")
add_subdirectory("../native/lua_runner" "lua_runner")


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)


# === Installation ===
# Support files are copied into place next to the executable, so that it can
# run in place. This is done instead of making a separate bundle (as on Linux)
# so that building and running from within Visual Studio will work.
set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

if(PLUGIN_BUNDLED_LIBRARIES)
  install(FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/windows/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  CONFIGURATIONS Profile;Release
  COMPONENT Runtime)

# Lua 解释器和宿主 SDK 随应用分发，不依赖用户安装 Dart/Lua。
install(TARGETS clovecom_lua_runner RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}/lua" COMPONENT Runtime)
install(FILES "../native/lua_runner/host_sdk.lua" "../third_party/lua/README" "../third_party/lua/LICENSE"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/lua" COMPONENT Runtime)

# Rust RTT 多探针 Sidecar（clovecom_rtt_probe.exe）若已构建，随应用输出目录一并安装。
set(CLOVECOM_RTT_PROBE_EXE "${CMAKE_CURRENT_SOURCE_DIR}/../packages/clovecom_core/native/rtt_probe/target/release/clovecom_rtt_probe.exe")
install(CODE "
  if(EXISTS \"${CLOVECOM_RTT_PROBE_EXE}\")
    file(INSTALL DESTINATION \"${CMAKE_INSTALL_PREFIX}\"
      TYPE EXECUTABLE
      FILES \"${CLOVECOM_RTT_PROBE_EXE}\")
  endif()
" COMPONENT Runtime)

# 无头 CLI（bin/clovecom.exe + lib/ 共享原生资产）随 Release 构建自动生成并安装到输出目录。
get_filename_component(CLOVECOM_REPO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
find_program(CLOVECOM_FLUTTER_BAT NAMES flutter.bat REQUIRED)
get_filename_component(CLOVECOM_FLUTTER_BIN "${CLOVECOM_FLUTTER_BAT}" DIRECTORY)
set(CLOVECOM_DART_EXE "${CLOVECOM_FLUTTER_BIN}/cache/dart-sdk/bin/dart.exe")
set(CLOVECOM_CLI_DIR "${CLOVECOM_REPO_ROOT}/packages/clovecom_cli")
set(CLOVECOM_CLI_BUILD_DIR "${CMAKE_BINARY_DIR}/cli_bundle")
install(CODE "
  if(CMAKE_INSTALL_CONFIG_NAME MATCHES \"^([Rr][Ee][Ll][Ee][Aa][Ss][Ee])$\")
    message(STATUS \"Building CloveCOM headless CLI (bin/clovecom.exe)...\")
    execute_process(
      COMMAND \"${CLOVECOM_DART_EXE}\" build cli --target=bin/clovecom.dart -o \"${CLOVECOM_CLI_BUILD_DIR}\"
      WORKING_DIRECTORY \"${CLOVECOM_CLI_DIR}\"
      RESULT_VARIABLE _cli_res
    )
    if(NOT _cli_res EQUAL 0)
      message(FATAL_ERROR \"dart build cli failed with exit code \${_cli_res}\")
    endif()
    file(INSTALL DESTINATION \"${CMAKE_INSTALL_PREFIX}/bin\"
      TYPE EXECUTABLE
      FILES \"${CLOVECOM_CLI_BUILD_DIR}/bundle/bin/clovecom.exe\")
    file(GLOB _cli_libs \"${CLOVECOM_CLI_BUILD_DIR}/bundle/lib/*.dll\")
    if(_cli_libs)
      file(INSTALL DESTINATION \"${CMAKE_INSTALL_PREFIX}/lib\"
        TYPE FILE
        FILES \${_cli_libs})
    endif()
  endif()
  " COMPONENT Runtime)