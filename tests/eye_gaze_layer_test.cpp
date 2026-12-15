#include "eye_gaze_layer.hpp"

#include <openxr/openxr_loader_negotiation.h>

#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <thread>

extern "C" XrResult XRAPI_CALL xrNegotiateLoaderApiLayerInterface(
    const XrNegotiateLoaderInfo*, const char*, XrNegotiateApiLayerRequest*);

namespace
{
const auto Instance = reinterpret_cast<XrInstance>(1);
const auto Eye = reinterpret_cast<XrSpace>(2);
const auto View = reinterpret_cast<XrSpace>(3);
const auto Hand = reinterpret_cast<XrSpace>(4);
XrTime sampleTime = 500;
XrQuaternionf pose{0, 0, 0, 1};
bool tracking = true;
bool rejectSampleTime = false;
bool attached = false;

void Check(bool condition, const char* message)
{
    if (!condition)
    {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

XrResult XRAPI_CALL TestLocate(XrSpace space, XrSpace, XrTime, XrSpaceLocation* location)
{
    if (location->next && rejectSampleTime)
        return XR_ERROR_VALIDATION_FAILURE;
    if (location->next)
        static_cast<XrEyeGazeSampleTimeEXT*>(location->next)->time = sampleTime;
    location->locationFlags = space == Hand || !tracking ? XR_SPACE_LOCATION_ORIENTATION_VALID_BIT
        : XR_SPACE_LOCATION_ORIENTATION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_TRACKED_BIT;
    location->pose.orientation = pose;
    return XR_SUCCESS;
}

XrResult XRAPI_CALL TestDestroySpace(XrSpace) { return XR_SUCCESS; }
XrResult XRAPI_CALL TestEndSession(XrSession) { return XR_SUCCESS; }

XrResult XRAPI_CALL TestProc(XrInstance, const char* name, PFN_xrVoidFunction* result)
{
    if (std::strcmp(name, "xrLocateSpace") == 0)
        *result = reinterpret_cast<PFN_xrVoidFunction>(TestLocate);
    else if (std::strcmp(name, "xrDestroySpace") == 0)
        *result = reinterpret_cast<PFN_xrVoidFunction>(TestDestroySpace);
    else if (std::strcmp(name, "xrEndSession") == 0)
        *result = reinterpret_cast<PFN_xrVoidFunction>(TestEndSession);
    else
        return XR_ERROR_FUNCTION_UNSUPPORTED;
    return XR_SUCCESS;
}

XrResult XRAPI_CALL TestCreate(const XrInstanceCreateInfo*, const XrApiLayerCreateInfo* info, XrInstance* out)
{
    Check(info->nextInfo == nullptr, "the layer must advance the OpenXR loader chain");
    *out = Instance;
    return XR_SUCCESS;
}
}

int main()
{
    XrNegotiateLoaderInfo loader{XR_LOADER_INTERFACE_STRUCT_LOADER_INFO, XR_LOADER_INFO_STRUCT_VERSION,
        sizeof(XrNegotiateLoaderInfo), 1, 1, XR_MAKE_VERSION(1, 0, 0), XR_CURRENT_API_VERSION};
    XrNegotiateApiLayerRequest request{XR_LOADER_INTERFACE_STRUCT_API_LAYER_REQUEST,
        XR_API_LAYER_INFO_STRUCT_VERSION, sizeof(XrNegotiateApiLayerRequest), 0, 0, nullptr, nullptr};
    Check(xrNegotiateLoaderApiLayerInterface(&loader, "XR_APILAYER_NETRUNNER_scanner_gaze", &request) == XR_SUCCESS,
        "OpenXR layer negotiation failed");
    XrApiLayerNextInfo next{};
    next.nextCreateApiLayerInstance = TestCreate;
    next.nextGetInstanceProcAddr = TestProc;
    XrApiLayerNextInfo duplicate{};
    duplicate.nextCreateApiLayerInstance = request.createApiLayerInstance;
    duplicate.nextGetInstanceProcAddr = request.getInstanceProcAddr;
    duplicate.next = &next;
    XrApiLayerCreateInfo layerInfo{};
    layerInfo.nextInfo = &duplicate;
    XrInstanceCreateInfo createInfo{};
    XrInstance instance{};
    SetEyeLayerAttachedCallback([] { attached = true; });
    Check(request.createApiLayerInstance(&createInfo, &layerInfo, &instance) == XR_SUCCESS,
        "OpenXR instance creation failed");
    Check(attached, "the bridge must report successful attachment after instance creation");
    PFN_xrVoidFunction address{};
    Check(request.getInstanceProcAddr(instance, "xrLocateSpace", &address) == XR_SUCCESS,
        "OpenXR locate-space dispatch failed");
    const auto locate = reinterpret_cast<PFN_xrLocateSpace>(address);
    XrEyeGazeSampleTimeEXT time{XR_TYPE_EYE_GAZE_SAMPLE_TIME_EXT, nullptr, 0};
    XrSpaceLocation loc{XR_TYPE_SPACE_LOCATION, nullptr, 0, {}};
    EyeDirection direction{};
    Check(locate(Hand, View, 700, &loc) == XR_SUCCESS && !ReadEyeDirection(direction),
        "a controller pose must pass through without publishing gaze");
    loc.next = &time;
    Check(locate(Eye, View, 700, &loc) == XR_SUCCESS && ReadEyeDirection(direction)
        && direction.right == 0 && direction.forward == 1 && direction.up == 0,
        "neutral eye pose must point forward in game space");
    ++sampleTime;
    pose = {0, -0.38268343f, 0, 0.92387953f};
    locate(Eye, View, 700, &loc);
    Check(ReadEyeDirection(direction) && direction.right > 0.70f && direction.forward > 0.70f,
        "rightward gaze must follow the correct axis");
    std::this_thread::sleep_for(std::chrono::milliseconds(120));
    locate(Eye, View, 700, &loc);
    Check(!ReadEyeDirection(direction), "a repeated timestamp must not extend sample freshness");

    ++sampleTime;
    pose = {0.38268343f, 0, 0, 0.92387953f};
    locate(Eye, View, 700, &loc);
    Check(ReadEyeDirection(direction) && direction.up > 0.70f && direction.forward > 0.70f,
        "upward gaze must follow the correct axis");
    tracking = false;
    locate(Eye, View, 700, &loc);
    Check(!ReadEyeDirection(direction), "untracked eye pose must invalidate immediately");
    tracking = true;
    rejectSampleTime = true;
    Check(locate(Eye, View, 700, &loc) == XR_ERROR_VALIDATION_FAILURE, "must preserve runtime result");
    loc.next = nullptr;
    Check(locate(Eye, View, 700, &loc) == XR_SUCCESS && ReadEyeDirection(direction),
        "the port's retry without sample time must work");
    Check(request.getInstanceProcAddr(instance, "xrEndSession", &address) == XR_SUCCESS, "must resolve end session");
    Check(reinterpret_cast<PFN_xrEndSession>(address)(reinterpret_cast<XrSession>(5)) == XR_SUCCESS
        && !ReadEyeDirection(direction), "end session must clear gaze");
    locate(Eye, View, 700, &loc);
    Check(ReadEyeDirection(direction), "session can resume with the same spaces");
    Check(request.getInstanceProcAddr(instance, "xrDestroySpace", &address) == XR_SUCCESS, "must resolve destroy space");
    Check(reinterpret_cast<PFN_xrDestroySpace>(address)(Eye) == XR_SUCCESS, "must forward space destruction");
    locate(Eye, View, 700, &loc);
    Check(!ReadEyeDirection(direction), "a recycled handle must not be identified as gaze");
}
