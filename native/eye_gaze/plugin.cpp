#include "eye_gaze_bootstrap.hpp"
#include "eye_gaze_layer.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/Scripting/Natives/Generated/Vector4.hpp>

namespace
{
RED4ext::v1::PluginHandle pluginHandle{};
const RED4ext::v1::Logger* logger{};
#ifdef NETRUNNER_CYBERPUNK_251
using NativeResultType = const RED4ext::rtti::IType*;
#else
using NativeResultType = int64_t;
#endif

void OnEyeLayerAttached()
{
    logger->Info(pluginHandle, "OpenXR gaze bridge attached to the VR session");
}

void ReadGaze(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, RED4ext::Vector4* out, NativeResultType)
{
    ++frame->code;
    if (!out)
        return;
    *out = {};
    EyeDirection gaze{};
    if (ReadEyeDirection(gaze))
        *out = {gaze.right, gaze.forward, gaze.up, 1.0f};
}

void RegisterNatives()
{
    auto* gaze = RED4ext::CGlobalFunction::Create("NetrunnerVREyeGaze", "NetrunnerVREyeGaze", &ReadGaze);
    if (!gaze)
        return;
    gaze->flags = {.isNative = true, .isStatic = true};
    if (gaze->SetReturnType("Vector4"))
        RED4ext::CRTTISystem::Get()->RegisterFunction(gaze);
}
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle handle, RED4ext::v1::EMainReason reason,
                                      const RED4ext::v1::Sdk* sdk)
{
    if (reason == RED4ext::v1::EMainReason::Load)
    {
        pluginHandle = handle;
        logger = sdk->logger;
        SetEyeLayerAttachedCallback(OnEyeLayerAttached);
        // Main runs before the first swapchain creates the VR Port's OpenXR instance.
        const auto startup = ConfigureEyeLayerEnvironment(handle);
        if (startup == EyeLayerStartup::Ready)
            logger->Info(handle, "OpenXR gaze bridge enabled for this game process");
        else if (startup == EyeLayerStartup::ProtonReady)
            logger->Info(handle, "OpenXR gaze bridge enabled through the Wine/Proton prefix");
        else if (startup == EyeLayerStartup::ProtonUnavailable)
            logger->Warn(handle, "OpenXR gaze bridge could not register in the Wine/Proton prefix; using headset aim");
        else if (startup == EyeLayerStartup::Elevated)
            logger->Warn(handle, "OpenXR gaze bridge requires a non-elevated game process; using headset aim");
        else
            logger->Warn(handle, "OpenXR gaze bridge setup unavailable; using headset aim");
        RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterNatives);
    }
    else if (reason == RED4ext::v1::EMainReason::Unload)
    {
        SetEyeLayerAttachedCallback(nullptr);
        ReleaseProtonEyeLayer();
    }
    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* info)
{
    info->name = L"Netrunner VR Eye Gaze";
    info->author = L"Improve UI Netrunner";
    info->version = RED4EXT_V1_SEMVER(0, 2, 2);
#ifdef NETRUNNER_CYBERPUNK_251
    info->runtime = RED4EXT_V1_RUNTIME_VERSION_2_51;
#else
    info->runtime = RED4EXT_V1_RUNTIME_VERSION_2_50;
#endif
    info->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}
