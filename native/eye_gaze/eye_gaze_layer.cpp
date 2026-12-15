#include "eye_gaze_layer.hpp"

#include <openxr/openxr_loader_negotiation.h>

#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <mutex>

namespace
{
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;
constexpr char LayerName[] = "XR_APILAYER_NETRUNNER_scanner_gaze";
constexpr auto MaxSampleAge = 100ms;

// The Khronos loader activates one XrInstance per process. Wrappers delegate through its next layer.
PFN_xrGetInstanceProcAddr nextGetInstanceProcAddr{};
PFN_xrLocateSpace nextLocateSpace{};
PFN_xrDestroySpace nextDestroySpace{};
PFN_xrEndSession nextEndSession{};
PFN_xrDestroySession nextDestroySession{};
PFN_xrDestroyInstance nextDestroyInstance{};
std::atomic<void (*)()> layerAttached{};

std::mutex sampleMutex;
struct
{
    XrSpace eyeSpace{};
    XrSpace viewSpace{};
    XrTime sampleTime{};
    Clock::time_point received{};
    EyeDirection direction{};
    bool valid{};
} sample;

const XrEyeGazeSampleTimeEXT* EyeSampleTime(const XrSpaceLocation& location)
{
    auto* entry = static_cast<const XrBaseOutStructure*>(location.next);
    while (entry)
    {
        if (entry->type == XR_TYPE_EYE_GAZE_SAMPLE_TIME_EXT)
            return reinterpret_cast<const XrEyeGazeSampleTimeEXT*>(entry);
        entry = entry->next;
    }
    return nullptr;
}

bool ToDirection(XrQuaternionf pose, EyeDirection& direction)
{
    const float length = pose.x * pose.x + pose.y * pose.y + pose.z * pose.z + pose.w * pose.w;
    if (!std::isfinite(length) || length < 1e-6f)
        return false;

    // Rotate OpenXR forward (0, 0, -1) and map VIEW to REDengine (right, forward, up).
    const float scale = 2.0f / length;
    direction.right = -(pose.x * pose.z + pose.w * pose.y) * scale;
    direction.forward = 1.0f - (pose.x * pose.x + pose.y * pose.y) * scale;
    direction.up = (pose.w * pose.x - pose.y * pose.z) * scale;
    return direction.forward > 0.0f;
}

XrResult XRAPI_CALL LocateSpace(XrSpace space, XrSpace base, XrTime time, XrSpaceLocation* location)
{
    // VR Port locates its gaze action in VIEW and appends this extension structure. A runtime
    // may reject the chain, so remember this pair for the port's subsequent unchained retry.
    const auto* gazeTime = location ? EyeSampleTime(*location) : nullptr;
    const auto result = nextLocateSpace(space, base, time, location);
    const std::lock_guard lock(sampleMutex);
    if (gazeTime && (space != sample.eyeSpace || base != sample.viewSpace))
    {
        sample = {};
        sample.eyeSpace = space;
        sample.viewSpace = base;
    }
    if (space != sample.eyeSpace || base != sample.viewSpace || !location)
        return result;

    constexpr auto tracked = XR_SPACE_LOCATION_ORIENTATION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_TRACKED_BIT;
    EyeDirection direction{};
    if (XR_FAILED(result) || (location->locationFlags & tracked) != tracked
        || !ToDirection(location->pose.orientation, direction))
    {
        sample.valid = false;
        return result;
    }

    const XrTime timestamp = gazeTime ? gazeTime->time : 0;
    if (timestamp <= 0 || timestamp != sample.sampleTime)
    {
        sample.sampleTime = timestamp;
        sample.received = Clock::now();
        sample.direction = direction;
        sample.valid = true;
    }
    return result;
}

XrResult XRAPI_CALL DestroySpace(XrSpace space)
{
    const auto result = nextDestroySpace(space);
    if (XR_SUCCEEDED(result))
    {
        const std::lock_guard lock(sampleMutex);
        if (space == sample.eyeSpace || space == sample.viewSpace)
            sample = {};
    }
    return result;
}

XrResult XRAPI_CALL EndSession(XrSession session)
{
    const auto result = nextEndSession(session);
    if (XR_SUCCEEDED(result))
    {
        const std::lock_guard lock(sampleMutex);
        sample.valid = false;
        sample.received = {};
    }
    return result;
}

XrResult XRAPI_CALL DestroySession(XrSession session)
{
    const auto result = nextDestroySession(session);
    if (XR_SUCCEEDED(result))
    {
        const std::lock_guard lock(sampleMutex);
        sample = {};
    }
    return result;
}

XrResult XRAPI_CALL DestroyInstance(XrInstance instance)
{
    const auto result = nextDestroyInstance(instance);
    if (XR_SUCCEEDED(result))
    {
        const std::lock_guard lock(sampleMutex);
        sample = {};
    }
    return result;
}

XrResult XRAPI_CALL GetInstanceProcAddr(XrInstance instance, const char* name, PFN_xrVoidFunction* function)
{
    if (!nextGetInstanceProcAddr || !name || !function)
        return XR_ERROR_VALIDATION_FAILURE;

    const auto result = nextGetInstanceProcAddr(instance, name, function);
    if (XR_FAILED(result) || !*function || instance == XR_NULL_HANDLE || !nextLocateSpace)
        return result;

    if (std::strcmp(name, "xrGetInstanceProcAddr") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(GetInstanceProcAddr);
    else if (std::strcmp(name, "xrLocateSpace") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(LocateSpace);
    else if (nextDestroySpace && std::strcmp(name, "xrDestroySpace") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(DestroySpace);
    else if (nextEndSession && std::strcmp(name, "xrEndSession") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(EndSession);
    else if (nextDestroySession && std::strcmp(name, "xrDestroySession") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(DestroySession);
    else if (nextDestroyInstance && std::strcmp(name, "xrDestroyInstance") == 0)
        *function = reinterpret_cast<PFN_xrVoidFunction>(DestroyInstance);
    return result;
}

template<class Function>
void Resolve(XrInstance instance, const char* name, Function& function)
{
    PFN_xrVoidFunction address{};
    function = XR_SUCCEEDED(nextGetInstanceProcAddr(instance, name, &address))
        ? reinterpret_cast<Function>(address) : nullptr;
}

XrResult XRAPI_CALL CreateApiLayerInstance(const XrInstanceCreateInfo* info, const XrApiLayerCreateInfo* layer,
                                         XrInstance* instance)
{
    if (!info || !instance || !layer || !layer->nextInfo)
        return XR_ERROR_INITIALIZATION_FAILED;
    const auto* next = layer->nextInfo;
    // Alternate paths to the same DLL can make the loader discover this layer twice.
    while (next && (next->nextCreateApiLayerInstance == CreateApiLayerInstance
                    || next->nextGetInstanceProcAddr == GetInstanceProcAddr))
        next = next->next;
    if (!next || !next->nextCreateApiLayerInstance || !next->nextGetInstanceProcAddr)
        return XR_ERROR_INITIALIZATION_FAILED;

    auto remaining = *layer;
    remaining.nextInfo = next->next;
    const auto result = next->nextCreateApiLayerInstance(info, &remaining, instance);
    if (XR_SUCCEEDED(result))
    {
        nextGetInstanceProcAddr = next->nextGetInstanceProcAddr;
        Resolve(*instance, "xrLocateSpace", nextLocateSpace);
        Resolve(*instance, "xrDestroySpace", nextDestroySpace);
        Resolve(*instance, "xrEndSession", nextEndSession);
        Resolve(*instance, "xrDestroySession", nextDestroySession);
        Resolve(*instance, "xrDestroyInstance", nextDestroyInstance);
        if (const auto notify = layerAttached.load(std::memory_order_acquire))
            notify();
    }
    return result;
}
}

bool ReadEyeDirection(EyeDirection& direction)
{
    const std::lock_guard lock(sampleMutex);
    if (!sample.valid || Clock::now() - sample.received > MaxSampleAge)
        return false;
    direction = sample.direction;
    return true;
}

void SetEyeLayerAttachedCallback(void (*callback)())
{
    layerAttached.store(callback, std::memory_order_release);
}

extern "C" __declspec(dllexport) XRAPI_ATTR XrResult XRAPI_CALL xrNegotiateLoaderApiLayerInterface(
    const XrNegotiateLoaderInfo* loader, const char* name, XrNegotiateApiLayerRequest* request)
{
    if (!loader || !name || !request || std::strcmp(name, LayerName) != 0
        || loader->structType != XR_LOADER_INTERFACE_STRUCT_LOADER_INFO
        || loader->structVersion != XR_LOADER_INFO_STRUCT_VERSION || loader->structSize < sizeof(*loader)
        || request->structType != XR_LOADER_INTERFACE_STRUCT_API_LAYER_REQUEST
        || request->structVersion != XR_API_LAYER_INFO_STRUCT_VERSION || request->structSize < sizeof(*request)
        || loader->minInterfaceVersion > XR_CURRENT_LOADER_API_LAYER_VERSION
        || loader->maxInterfaceVersion < XR_CURRENT_LOADER_API_LAYER_VERSION
        || XR_VERSION_MAJOR(loader->maxApiVersion) != 1)
        return XR_ERROR_INITIALIZATION_FAILED;

    request->layerInterfaceVersion = XR_CURRENT_LOADER_API_LAYER_VERSION;
    request->layerApiVersion = loader->maxApiVersion < XR_CURRENT_API_VERSION
        ? loader->maxApiVersion : XR_CURRENT_API_VERSION;
    if (request->layerApiVersion < loader->minApiVersion)
        return XR_ERROR_INITIALIZATION_FAILED;
    request->getInstanceProcAddr = GetInstanceProcAddr;
    request->createApiLayerInstance = CreateApiLayerInstance;
    return XR_SUCCESS;
}
