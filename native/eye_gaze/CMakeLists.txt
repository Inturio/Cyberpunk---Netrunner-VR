cmake_minimum_required(VERSION 3.21)
project(NetrunnerVREyeGaze LANGUAGES CXX)

if(NOT MSVC OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "Build with MSVC for Windows x64.")
endif()

set(NETRUNNER_GAME_PATCH "2.51" CACHE STRING "Cyberpunk game patch to build for (2.50 or 2.51)")
set_property(CACHE NETRUNNER_GAME_PATCH PROPERTY STRINGS "2.50" "2.51")
if(NOT NETRUNNER_GAME_PATCH STREQUAL "2.50" AND NOT NETRUNNER_GAME_PATCH STREQUAL "2.51")
    message(FATAL_ERROR "NETRUNNER_GAME_PATCH must be 2.50 or 2.51.")
endif()

set(RED4EXT_SDK "" CACHE PATH "Path to the RED4ext SDK checkout matching NETRUNNER_GAME_PATCH")
set(OPENXR_INCLUDE "" CACHE PATH "Path to the Khronos OpenXR SDK include directory")
if(NOT EXISTS "${RED4EXT_SDK}/include/RED4ext/RED4ext.hpp" OR
   NOT EXISTS "${OPENXR_INCLUDE}/openxr/openxr_loader_negotiation.h")
    message(FATAL_ERROR "Set RED4EXT_SDK and OPENXR_INCLUDE to the local SDK paths.")
endif()

file(READ "${CMAKE_CURRENT_SOURCE_DIR}/XR_APILAYER_NETRUNNER_scanner_gaze.json" eye_layer_manifest)
string(REPLACE "\r\n" "\n" eye_layer_manifest "${eye_layer_manifest}")
configure_file(eye_gaze_manifest.hpp.in eye_gaze_manifest.hpp @ONLY NEWLINE_STYLE UNIX)

add_library(NetrunnerVREyeGaze SHARED eye_gaze_bootstrap.cpp eye_gaze_layer.cpp plugin.cpp)
target_compile_features(NetrunnerVREyeGaze PRIVATE cxx_std_20)
target_compile_definitions(NetrunnerVREyeGaze PRIVATE $<$<STREQUAL:${NETRUNNER_GAME_PATCH},2.51>:NETRUNNER_CYBERPUNK_251> WIN32_LEAN_AND_MEAN NOMINMAX XR_NO_PROTOTYPES)
target_include_directories(NetrunnerVREyeGaze SYSTEM PRIVATE
    "${RED4EXT_SDK}/include" "${RED4EXT_SDK}/vendor/D3D12MemAlloc" "${OPENXR_INCLUDE}")
target_include_directories(NetrunnerVREyeGaze PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
target_compile_options(NetrunnerVREyeGaze PRIVATE /W4 /WX /permissive- /EHsc)
target_link_libraries(NetrunnerVREyeGaze PRIVATE advapi32)
set_property(TARGET NetrunnerVREyeGaze PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

install(TARGETS NetrunnerVREyeGaze RUNTIME DESTINATION red4ext/plugins/NetrunnerVREyeGaze)
install(FILES XR_APILAYER_NETRUNNER_scanner_gaze.json DESTINATION red4ext/plugins/NetrunnerVREyeGaze)

include(CTest)
if(BUILD_TESTING)
    add_executable(NetrunnerVREyeGazeTest eye_gaze_layer.cpp ../../tests/eye_gaze_layer_test.cpp)
    target_compile_features(NetrunnerVREyeGazeTest PRIVATE cxx_std_20)
    target_compile_definitions(NetrunnerVREyeGazeTest PRIVATE XR_NO_PROTOTYPES)
    target_include_directories(NetrunnerVREyeGazeTest PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
    target_include_directories(NetrunnerVREyeGazeTest SYSTEM PRIVATE "${OPENXR_INCLUDE}")
    target_compile_options(NetrunnerVREyeGazeTest PRIVATE /W4 /WX /permissive- /EHsc)
    add_test(NAME EyeGazeLayer COMMAND NetrunnerVREyeGazeTest)

    add_executable(NetrunnerVREyeStartupTest eye_gaze_bootstrap.cpp ../../tests/eye_gaze_startup_test.cpp)
    target_compile_features(NetrunnerVREyeStartupTest PRIVATE cxx_std_20)
    target_compile_definitions(NetrunnerVREyeStartupTest PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
    target_include_directories(NetrunnerVREyeStartupTest PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}" "${CMAKE_CURRENT_BINARY_DIR}")
    target_compile_options(NetrunnerVREyeStartupTest PRIVATE /W4 /WX /permissive- /EHsc)
    target_link_libraries(NetrunnerVREyeStartupTest PRIVATE advapi32)
    add_dependencies(NetrunnerVREyeStartupTest NetrunnerVREyeGaze)
    add_custom_command(TARGET NetrunnerVREyeStartupTest POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/XR_APILAYER_NETRUNNER_scanner_gaze.json"
            "$<TARGET_FILE_DIR:NetrunnerVREyeStartupTest>/XR_APILAYER_NETRUNNER_scanner_gaze.json")
    add_test(NAME EyeGazeStartup COMMAND NetrunnerVREyeStartupTest)
endif()
