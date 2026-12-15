#include "eye_gaze_bootstrap.hpp"
#include "eye_gaze_manifest.hpp"

#include <array>
#include <filesystem>
#include <fstream>
#include <string>
#include <string_view>

namespace
{
constexpr wchar_t LayerName[] = L"XR_APILAYER_NETRUNNER_scanner_gaze";
constexpr wchar_t LayerManifest[] = L"XR_APILAYER_NETRUNNER_scanner_gaze.json";
constexpr wchar_t LayerLibrary[] = L"NetrunnerVREyeGaze.dll";
constexpr wchar_t LayerPathVar[] = L"XR_API_LAYER_PATH";
constexpr wchar_t EnabledLayersVar[] = L"XR_ENABLE_API_LAYERS";
constexpr wchar_t ExplicitLayerKey[] = L"SOFTWARE\\Khronos\\OpenXR\\1\\ApiLayers\\Explicit";
constexpr wchar_t ImplicitLayerKey[] = L"SOFTWARE\\Khronos\\OpenXR\\1\\ApiLayers\\Implicit";
constexpr wchar_t ProtonEnableVar[] = L"NETRUNNER_VR_ENABLE_PROTON_GAZE";
constexpr wchar_t ProtonDisableVar[] = L"NETRUNNER_VR_DISABLE_PROTON_GAZE";
constexpr size_t MaxWindowsPathLength = 32768;
std::wstring protonManifest;
bool protonRegistrationOwned{};
bool protonFlagOwned{};

bool IsWine()
{
    const auto ntdll = GetModuleHandleW(L"ntdll.dll");
    return ntdll && GetProcAddress(ntdll, "wine_get_version");
}

bool AllowsOpenXrPathOverride()
{
    HANDLE token{};
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token))
        return false;

    alignas(TOKEN_MANDATORY_LABEL) std::array<BYTE, sizeof(TOKEN_MANDATORY_LABEL) + SECURITY_MAX_SID_SIZE> storage{};
    DWORD size{};
    const bool success = GetTokenInformation(token, TokenIntegrityLevel, storage.data(),
                                             static_cast<DWORD>(storage.size()), &size) != FALSE;
    CloseHandle(token);
    if (!success)
        return false;

    const auto sid = reinterpret_cast<const TOKEN_MANDATORY_LABEL*>(storage.data())->Label.Sid;
    if (!IsValidSid(sid))
        return false;
    const auto levels = *GetSidSubAuthorityCount(sid);
    return levels > 0 && *GetSidSubAuthority(sid, levels - 1) <= SECURITY_MANDATORY_MEDIUM_RID;
}

std::wstring ReadEnvironment(const wchar_t* name)
{
    const auto size = GetEnvironmentVariableW(name, nullptr, 0);
    if (!size)
        return {};
    std::wstring value(size, L'\0');
    const auto length = GetEnvironmentVariableW(name, value.data(), size);
    value.resize(length < size ? length : 0);
    return value;
}

void AppendEntry(std::wstring& list, std::wstring_view entry, bool directory = false)
{
    if (entry.empty() || entry.find(L';') != std::wstring_view::npos)
        return;
    std::wstring_view remaining = list;
    while (!remaining.empty())
    {
        const auto separator = remaining.find(L';');
        const auto candidate = remaining.substr(0, separator);
        std::error_code error;
        if (candidate == entry || (directory && std::filesystem::equivalent(candidate, entry, error)))
            return;
        if (separator == std::wstring_view::npos)
            break;
        remaining.remove_prefix(separator + 1);
    }
    if (!list.empty() && list.back() != L';')
        list += L';';
    list += entry;
}

void AppendRegisteredLayerFolders(HKEY hive, std::wstring& folders)
{
    std::wstring filename(MaxWindowsPathLength, L'\0');
    HKEY key{};
    if (RegOpenKeyExW(hive, ExplicitLayerKey, 0, KEY_QUERY_VALUE, &key) != ERROR_SUCCESS)
        return;
    try
    {
        for (DWORD index = 0;; ++index)
        {
            DWORD length = static_cast<DWORD>(filename.size());
            DWORD disabled{};
            DWORD size = sizeof(disabled);
            DWORD type{};
            const auto result = RegEnumValueW(key, index, filename.data(), &length, nullptr, &type,
                                               reinterpret_cast<BYTE*>(&disabled), &size);
            if (result == ERROR_MORE_DATA)
                continue;
            if (result != ERROR_SUCCESS)
                break;
            if (type == REG_DWORD && size == sizeof(disabled) && disabled == 0)
            {
                const std::filesystem::path manifest(std::wstring_view(filename.data(), length));
                if (manifest.is_absolute() && manifest.extension() == L".json")
                    AppendEntry(folders, manifest.parent_path().native(), true);
            }
        }
    }
    catch (...)
    {
        RegCloseKey(key);
        throw;
    }
    RegCloseKey(key);
}

bool LayerMatchesPackage(HMODULE module, const std::filesystem::path& dll)
{
    const auto name = dll.filename();
    if (CompareStringOrdinal(name.c_str(), -1, LayerLibrary, -1, TRUE) != CSTR_EQUAL
        || !GetProcAddress(module, "xrNegotiateLoaderApiLayerInterface"))
        return false;

    // Asking for an undiscoverable layer can fail xrCreateInstance. Verify the installed manifest
    // against the same source CMake used to build this DLL before declaring it to the loader.
    std::ifstream stream(dll.parent_path() / LayerManifest);
    std::array<char, sizeof(ExpectedEyeGazeManifest)> bytes{};
    stream.read(bytes.data(), static_cast<std::streamsize>(bytes.size()));
    return std::string_view(bytes.data(), static_cast<size_t>(stream.gcount())) == ExpectedEyeGazeManifest;
}

bool ConfigureProtonLayer(const std::filesystem::path& folder)
{
    // The PE Khronos loader rejects custom environment paths for Wine's high-integrity token.
    // Implicit discovery consults the prefix's HKLM and activates this layer only in this process.
    if (!protonManifest.empty())
        return true;
    if (GetEnvironmentVariableW(ProtonDisableVar, nullptr, 0))
        return false;
    const bool alreadyEnabled = GetEnvironmentVariableW(ProtonEnableVar, nullptr, 0) != 0;
    auto manifest = (folder / LayerManifest).native();
    HKEY key{};
    if (RegCreateKeyExW(HKEY_LOCAL_MACHINE, ImplicitLayerKey, 0, nullptr, 0,
                       KEY_QUERY_VALUE | KEY_SET_VALUE | KEY_WOW64_64KEY, nullptr, &key, nullptr) != ERROR_SUCCESS)
        return false;

    DWORD disabled{};
    DWORD size = sizeof(disabled);
    DWORD type{};
    const auto present = RegQueryValueExW(key, manifest.c_str(), nullptr, &type,
                                          reinterpret_cast<BYTE*>(&disabled), &size);
    const bool created = present == ERROR_FILE_NOT_FOUND
        && RegSetValueExW(key, manifest.c_str(), 0, REG_DWORD,
                          reinterpret_cast<const BYTE*>(&disabled), sizeof(disabled)) == ERROR_SUCCESS;
    const bool registered = created
        || (present == ERROR_SUCCESS && type == REG_DWORD && size == sizeof(disabled) && disabled == 0);
    const bool enabled = registered && (alreadyEnabled || SetEnvironmentVariableW(ProtonEnableVar, L"1"));
    if (created && !enabled)
        RegDeleteValueW(key, manifest.c_str());
    RegCloseKey(key);
    if (enabled)
    {
        protonManifest.swap(manifest);
        protonRegistrationOwned = created;
        protonFlagOwned = !alreadyEnabled;
    }
    return enabled;
}
}

void ReleaseProtonEyeLayer() noexcept
{
    if (protonManifest.empty())
        return;
    if (protonFlagOwned)
        SetEnvironmentVariableW(ProtonEnableVar, nullptr);
    HKEY key{};
    if (protonRegistrationOwned
        && RegOpenKeyExW(HKEY_LOCAL_MACHINE, ImplicitLayerKey, 0,
                         KEY_QUERY_VALUE | KEY_SET_VALUE | KEY_WOW64_64KEY, &key) == ERROR_SUCCESS)
    {
        DWORD value{};
        DWORD size = sizeof(value);
        if (RegGetValueW(key, nullptr, protonManifest.c_str(), RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS
            && value == 0)
            RegDeleteValueW(key, protonManifest.c_str());
        RegCloseKey(key);
    }
    protonManifest.clear();
    protonRegistrationOwned = false;
    protonFlagOwned = false;
}

EyeLayerStartup ConfigureEyeLayerEnvironment(HMODULE module) noexcept
{
    try
    {
        // Khronos ignores XR_API_LAYER_PATH at high integrity while still reading XR_ENABLE_API_LAYERS.
        const bool wine = IsWine();
        if (!wine && !AllowsOpenXrPathOverride())
            return EyeLayerStartup::Elevated;

        std::wstring dllName(MaxWindowsPathLength, L'\0');
        const auto length = GetModuleFileNameW(module, dllName.data(), static_cast<DWORD>(dllName.size()));
        if (!length || length >= dllName.size())
            return EyeLayerStartup::Unavailable;
        dllName.resize(length);
        const std::filesystem::path dll(dllName);
        const auto folder = dll.parent_path();
        if (folder.empty() || folder.native().find(L';') != std::wstring::npos
            || !LayerMatchesPackage(module, dll))
            return EyeLayerStartup::Unavailable;
        if (wine)
            return ConfigureProtonLayer(folder) ? EyeLayerStartup::ProtonReady : EyeLayerStartup::ProtonUnavailable;

        const auto previousPaths = ReadEnvironment(LayerPathVar);
        auto folders = previousPaths;
        auto enabled = ReadEnvironment(EnabledLayersVar);
        if (folders.empty())
        {
            // An override hides registry discovery. Retain the registered explicit layer paths, whether
            // the consumer requests them through the environment or when creating its instance.
            AppendRegisteredLayerFolders(HKEY_LOCAL_MACHINE, folders);
            AppendRegisteredLayerFolders(HKEY_CURRENT_USER, folders);
        }
        AppendEntry(folders, folder.native(), true);
        AppendEntry(enabled, LayerName);

        if (!SetEnvironmentVariableW(LayerPathVar, folders.c_str()))
            return EyeLayerStartup::Unavailable;
        if (!SetEnvironmentVariableW(EnabledLayersVar, enabled.c_str()))
        {
            SetEnvironmentVariableW(LayerPathVar, previousPaths.empty() ? nullptr : previousPaths.c_str());
            return EyeLayerStartup::Unavailable;
        }
        return EyeLayerStartup::Ready;
    }
    catch (...)
    {
        return EyeLayerStartup::Unavailable;
    }
}
