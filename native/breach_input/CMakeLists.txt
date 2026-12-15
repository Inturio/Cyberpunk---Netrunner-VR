cmake_minimum_required(VERSION 3.21)
project(NetrunnerVRBreachInput LANGUAGES CXX)

if(NOT MSVC OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "Build with MSVC for Windows x64.")
endif()

set(NETRUNNER_GAME_PATCH "2.51" CACHE STRING "Cyberpunk game patch to build for (2.50 or 2.51)")
set_property(CACHE NETRUNNER_GAME_PATCH PROPERTY STRINGS "2.50" "2.51")
if(NOT NETRUNNER_GAME_PATCH STREQUAL "2.50" AND NOT NETRUNNER_GAME_PATCH STREQUAL "2.51")
    message(FATAL_ERROR "NETRUNNER_GAME_PATCH must be 2.50 or 2.51.")
endif()

set(RED4EXT_SDK "" CACHE PATH "Path to the RED4ext SDK checkout matching NETRUNNER_GAME_PATCH")
if(NOT EXISTS "${RED4EXT_SDK}/include/RED4ext/RED4ext.hpp")
    message(FATAL_ERROR "Set RED4EXT_SDK to the local RED4ext SDK checkout.")
endif()

add_library(NetrunnerVRBreachInput SHARED breach_input.cpp)
target_compile_features(NetrunnerVRBreachInput PRIVATE cxx_std_20)
target_compile_definitions(NetrunnerVRBreachInput PRIVATE $<$<STREQUAL:${NETRUNNER_GAME_PATCH},2.51>:NETRUNNER_CYBERPUNK_251> WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(NetrunnerVRBreachInput SYSTEM PRIVATE "${RED4EXT_SDK}/include" "${RED4EXT_SDK}/vendor/D3D12MemAlloc")
target_compile_options(NetrunnerVRBreachInput PRIVATE /W4 /WX /permissive- /EHsc)
target_link_libraries(NetrunnerVRBreachInput PRIVATE user32)
set_property(TARGET NetrunnerVRBreachInput PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

install(TARGETS NetrunnerVRBreachInput RUNTIME DESTINATION red4ext/plugins/NetrunnerVRBreachInput)
