#pragma once

#include <Windows.h>

enum class EyeLayerStartup
{
    Ready,
    ProtonReady,
    ProtonUnavailable,
    Elevated,
    Unavailable,
};

EyeLayerStartup ConfigureEyeLayerEnvironment(HMODULE module) noexcept;
void ReleaseProtonEyeLayer() noexcept;
