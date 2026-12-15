#include "eye_gaze_bootstrap.hpp"

#include <array>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

namespace
{
constexpr wchar_t Paths[] = L"XR_API_LAYER_PATH";
constexpr wchar_t Layers[] = L"XR_ENABLE_API_LAYERS";
constexpr wchar_t ProtonEnable[] = L"NETRUNNER_VR_ENABLE_PROTON_GAZE";

bool IsRegisteredForProton(const std::filesystem::path& manifest)
{
    DWORD value{};
    DWORD size = sizeof(value);
    return RegGetValueW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Khronos\\OpenXR\\1\\ApiLayers\\Implicit",
                        manifest.c_str(), RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS && value == 0;
}

void Check(bool condition, const char* message)
{
    if (!condition)
    {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

std::wstring Environment(const wchar_t* name)
{
    std::array<wchar_t, 32768> buffer{};
    return {buffer.data(), GetEnvironmentVariableW(name, buffer.data(), static_cast<DWORD>(buffer.size()))};
}
}

int main()
{
    SetEnvironmentVariableW(Paths, L"C:\\Existing layer one;C:\\Existing layer two");
    SetEnvironmentVariableW(Layers, L"XR_APILAYER_TEST_first;XR_APILAYER_TEST_second");
    const auto originalPaths = Environment(Paths);
    const auto originalLayers = Environment(Layers);

    std::array<wchar_t, 32768> executable{};
    Check(GetModuleFileNameW(nullptr, executable.data(), static_cast<DWORD>(executable.size())) > 0, "test executable path unavailable");
    const auto originalFolder = std::filesystem::path(executable.data()).parent_path();
    const auto testFolder = originalFolder / (L"fixture-" + std::to_wstring(GetCurrentProcessId()));
    std::filesystem::create_directory(testFolder);
    const auto moduleFile = testFolder / L"NetrunnerVREyeGaze.dll";
    const auto manifest = testFolder / L"XR_APILAYER_NETRUNNER_scanner_gaze.json";
    std::filesystem::copy_file(originalFolder / moduleFile.filename(), moduleFile);
    const auto module = LoadLibraryW(moduleFile.c_str());
    Check(module != nullptr, "native bridge should be loadable");
    const auto missing = ConfigureEyeLayerEnvironment(module);
    Check(missing != EyeLayerStartup::Ready && missing != EyeLayerStartup::ProtonReady
          && Environment(Paths) == originalPaths && Environment(Layers) == originalLayers,
          "missing manifest must not modify the loader environment");

    std::ofstream(manifest) << "{\"file_format_version\": \"1.0.0\",\"api_layer\":";
    const auto invalid = ConfigureEyeLayerEnvironment(module);
    Check(invalid != EyeLayerStartup::Ready && invalid != EyeLayerStartup::ProtonReady
          && Environment(Paths) == originalPaths && Environment(Layers) == originalLayers,
          "a malformed manifest must not modify the loader environment");
    std::filesystem::copy_file(originalFolder / manifest.filename(), manifest, std::filesystem::copy_options::overwrite_existing);
    const auto result = ConfigureEyeLayerEnvironment(module);
    if (GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "wine_get_version"))
    {
        const auto attached = result == EyeLayerStartup::ProtonReady && IsRegisteredForProton(manifest)
            && Environment(ProtonEnable) == L"1" && Environment(Paths) == originalPaths
            && Environment(Layers) == originalLayers;
        const auto repeats = ConfigureEyeLayerEnvironment(module) == EyeLayerStartup::ProtonReady;
        ReleaseProtonEyeLayer();
        Check(attached && repeats, "Wine startup should register the manifest and preserve the OpenXR environment");
        Check(Environment(ProtonEnable).empty() && !IsRegisteredForProton(manifest),
              "Wine shutdown should remove its process flag and registration");
    }
    else if (result == EyeLayerStartup::Elevated)
    {
        Check(Environment(Paths) == originalPaths && Environment(Layers) == originalLayers,
              "elevated startup must preserve the loader environment");
        FreeLibrary(module);
        return 0;
    }
    else
    {
    Check(result == EyeLayerStartup::Ready, "side-by-side manifest must be discovered");
    Check(Environment(Paths).starts_with(originalPaths + L';'), "must preserve explicit layer search paths and their order");
    Check(Environment(Layers) == originalLayers + L";XR_APILAYER_NETRUNNER_scanner_gaze",
          "must append the Netrunner layer while preserving existing layers");
    const auto activePaths = Environment(Paths);
    const auto activeLayers = Environment(Layers);
    Check(ConfigureEyeLayerEnvironment(module) == EyeLayerStartup::Ready
          && Environment(Paths) == activePaths && Environment(Layers) == activeLayers,
          "repeat startup must not duplicate the layer");
    const auto alias = testFolder.native() + L"\\.";
    SetEnvironmentVariableW(Paths, alias.c_str());
    Check(ConfigureEyeLayerEnvironment(module) == EyeLayerStartup::Ready
          && Environment(Paths) == alias, "equivalent Windows directory paths must not duplicate the layer");

    SetEnvironmentVariableW(Paths, nullptr);
    SetEnvironmentVariableW(Layers, nullptr);
    Check(ConfigureEyeLayerEnvironment(module) == EyeLayerStartup::Ready,
          "normal launch must not need any OpenXR variables set by the user");
    Check(Environment(Layers) == L"XR_APILAYER_NETRUNNER_scanner_gaze" && !Environment(Paths).empty(),
          "normal launch must declare its manifest and enable the bridge");
    }
    FreeLibrary(module);
    std::filesystem::remove(manifest);
    std::filesystem::remove(moduleFile);
    std::filesystem::remove(testFolder);
}
