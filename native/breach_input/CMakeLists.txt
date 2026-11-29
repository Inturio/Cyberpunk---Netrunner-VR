cmake_minimum_required(VERSION 3.21)
project(NetrunnerVRBreachInput LANGUAGES CXX)

if(NOT MSVC OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "Build with MSVC for Windows x64.")
endif()

set(RED4EXT_SDK "" CACHE PATH "Path to a local RED4ext SDK checkout supporting Cyberpunk 2.50 (5246e65 or compatible)")
if(NOT EXISTS "${RED4EXT_SDK}/include/RED4ext/RED4ext.hpp")
    message(FATAL_ERROR "Set RED4EXT_SDK to the local RED4ext SDK checkout.")
endif()

add_library(NetrunnerVRBreachInput SHARED breach_input.cpp)
target_compile_features(NetrunnerVRBreachInput PRIVATE cxx_std_20)
target_compile_definitions(NetrunnerVRBreachInput PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(NetrunnerVRBreachInput SYSTEM PRIVATE "${RED4EXT_SDK}/include" "${RED4EXT_SDK}/vendor/D3D12MemAlloc")
target_compile_options(NetrunnerVRBreachInput PRIVATE /W4 /WX /permissive- /EHsc)
target_link_libraries(NetrunnerVRBreachInput PRIVATE user32)
set_property(TARGET NetrunnerVRBreachInput PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

install(TARGETS NetrunnerVRBreachInput RUNTIME DESTINATION red4ext/plugins/NetrunnerVRBreachInput)
