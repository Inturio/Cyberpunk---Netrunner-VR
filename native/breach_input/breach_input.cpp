#include <Windows.h>
#include <RED4ext/RED4ext.hpp>
#include <RED4ext/Scripting/Natives/Generated/Vector2.hpp>
#include <cstring>

#if defined(NETRUNNER_CYBERPUNK_251) && !defined(RED4EXT_V1_RUNTIME_VERSION_2_51)
#error The 2.51 build requires a RED4ext SDK with Cyberpunk 2.51 support.
#elif !defined(RED4EXT_V1_RUNTIME_VERSION_2_50)
#error The tactile bridge requires a RED4ext SDK with Cyberpunk 2.50 support.
#endif

static_assert(sizeof(RED4ext::Callback<void (*)()>) == 0x48);
static_assert(sizeof(RED4ext::CStackFrame) == 0xA8);
static_assert(sizeof(RED4ext::CBaseFunction) == 0xF0);

namespace
{
const RED4ext::v1::Logger* logger{};
RED4ext::v1::PluginHandle pluginHandle{};

// These addresses are specific to the executable checked by RecognizeGame().
#ifdef NETRUNNER_CYBERPUNK_251
using NativeResultType = const RED4ext::rtti::IType*;
const auto GameRuntime = RED4EXT_V1_RUNTIME_VERSION_2_51;
constexpr const char* ReadyMessage = "Breach world and native grid ready for Cyberpunk 2.51";
constexpr DWORD GameTimestamp = 0x6B0DCF48;
constexpr DWORD GameImageSize = 0x6BBF000;
constexpr uintptr_t CanSelectRva = 0x3096280;
constexpr uintptr_t SelectRva = 0x30921B0;
constexpr uintptr_t ClearHoverRva = 0x3090DC0;
constexpr uintptr_t ShutdownAnimationRva = 0x3094DF0;
constexpr uintptr_t FinishControllerRva = 0x3054B70;
constexpr uintptr_t GridCellRva = 0x308D580;
constexpr uintptr_t RuntimeUiVtableRva = 0x46D4AE0;
#else
using NativeResultType = int64_t;
const auto GameRuntime = RED4EXT_V1_RUNTIME_VERSION_2_50;
constexpr const char* ReadyMessage = "Breach world and native grid ready for Cyberpunk 2.50";
constexpr DWORD GameTimestamp = 0x6AD55DAF;
constexpr DWORD GameImageSize = 0x581B000;
constexpr uintptr_t CanSelectRva = 0x2D7581C;
constexpr uintptr_t SelectRva = 0x2D756DC;
constexpr uintptr_t ClearHoverRva = 0x2D75214;
constexpr uintptr_t ShutdownAnimationRva = 0x2D76470;
constexpr uintptr_t FinishControllerRva = 0x2D66168;
constexpr uintptr_t GridCellRva = 0x2D74968;
constexpr uintptr_t RuntimeUiVtableRva = 0x361FC10;
#endif

constexpr size_t FinishProxyOffset = 0x3D8;
constexpr size_t LogicOwnerOffset = 0x438;
constexpr size_t LogicOutcomeOffset = 0x470;
constexpr size_t AnimatedExitOffset = 0x47E;
constexpr size_t ControllerGridOffset = 0x1B8;
constexpr size_t ControllerActiveOffset = 0x1F9;
constexpr size_t ControllerFinishedOffset = 0x1FA;
constexpr size_t ControllerResultOffset = 0x1FD;
constexpr size_t RuntimeUiOffset = 0x48;
constexpr size_t WorldStoppedOffset = 0x128;

uintptr_t imageBase{};
RED4ext::CClass* logicClass{};
RED4ext::CClass* gameControllerClass{};
RED4ext::CClass* uiSystemClass{};
bool supported{};

struct SceneLease
{
    uint8_t* runtime{};
    DWORD thread{};
};
SceneLease sceneLease;

using ScriptableHandle = RED4ext::Handle<RED4ext::IScriptable>;
using ScriptableWeakHandle = RED4ext::WeakHandle<RED4ext::IScriptable>;
using SelectPredicate = bool (*)(RED4ext::IScriptable*, const RED4ext::Vector2*);

// The native grid lookup indexes this array of rows without checking either bound.
struct GridArray
{
    const void* elements;
    uint32_t capacity;
    uint32_t size;
};
static_assert(sizeof(GridArray) == 0x10 && offsetof(GridArray, size) == 0xC);

template <size_t Size>
bool Matches(uintptr_t rva, const char (&bytes)[Size])
{
    return std::memcmp(reinterpret_cast<const void*>(imageBase + rva), bytes, Size - 1) == 0;
}

bool RecognizeGame()
{
    if (!imageBase)
        return false;
    const auto* dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(imageBase);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE)
        return false;
    const auto* pe = reinterpret_cast<const IMAGE_NT_HEADERS64*>(imageBase + dos->e_lfanew);
    if (pe->Signature != IMAGE_NT_SIGNATURE || pe->FileHeader.TimeDateStamp != GameTimestamp
        || pe->OptionalHeader.SizeOfImage != GameImageSize)
        return false;

#ifdef NETRUNNER_CYBERPUNK_251
    // Validate the grid call sites and the UI scene fields before touching engine state.
    return Matches(CanSelectRva, "\x40\x53\x48\x83\xec\x30\x48\x8b\x81\x40\x04\x00\x00\x0f\x57\xc0\x4c\x8b\xca\x4c\x8b\xc1")
        && Matches(0x3096381, "\xe8\xfa\x71\xff\xff\x80\x78\x18\x00")
        && Matches(GridCellRva, "\x40\x53\x48\x83\xec\x30\x48\x8b\x81\x40\x04\x00\x00\x0f\x57\xc0\x4c\x8b\xca\x4c\x8b\xc1")
        && Matches(0x308D5EA, "\x48\x8b\x88\xb8\x01\x00\x00\xf3\x49\x0f\x2c\x59\x04")
        && Matches(SelectRva, "\x40\x55\x53\x56\x48\x8d\x6c\x24\xb9\x48\x81\xec\xc0\x00\x00\x00\x48\x8b\x81\x40\x04\x00\x00")
        && Matches(ClearHoverRva, "\x89\x54\x24\x10\x48\x89\x4c\x24\x08\x55\x41\x56\x41\x57\x48\x8d\xac\x24\x20\xfe\xff\xff")
        && Matches(ShutdownAnimationRva, "\x48\x89\x5c\x24\x18\x48\x89\x7c\x24\x20\x55\x48\x8d\x6c\x24\xa9\x48\x81\xec\xd0\x00\x00\x00")
        && Matches(FinishControllerRva, "\x40\x53\x48\x83\xec\x30\x80\xb9\xfd\x01\x00\x00\x00\x48\x8b\xd9\xc6\x81\xf9\x01\x00\x00\x00")
        && Matches(0x3055667, "\x80\xb9\xf9\x01\x00\x00\x00\x48\x8b\xf9\x74\x60")
        && Matches(0x3054BF8, "\xc6\x83\xfd\x01\x00\x00\x01")
        && Matches(0x3056732, "\x44\x89\x88\x70\x04\x00\x00")
        && Matches(0x3090736, "\x44\x38\xbf\x7e\x04\x00\x00\x74\x0d")
        && Matches(0x3090711, "\x4c\x89\xbf\xd8\x03\x00\x00")
        && Matches(0x3206A09, "\x48\x89\x59\x48")
        && Matches(0x1A43EF2, "\x48\x8d\x05\xe7\x0b\xc9\x02\x48\x89\x01")
        && Matches(0x1A49482, "\x8b\x83\x28\x01\x00\x00\x85\xc0");
#else
    return Matches(CanSelectRva, "\x40\x53\x48\x83\xec\x30\x48\x8b\x81\x40\x04\x00\x00\x33\xdb\x0f\x57\xc0\x4c\x8b\xc2\x4c\x8b\xc9")
        && Matches(GridCellRva, "\x40\x53\x48\x83\xec\x30\x48\x8b\x81\x40\x04\x00\x00\x0f\x57\xc0\x4c\x8b\xca\x4c\x8b\xc1")
        && Matches(0x2D66C13, "\x44\x38\x89\xf9\x01\x00\x00\x74\x63")
        && Matches(SelectRva, "\x48\x89\x5c\x24\x10\x55\x56\x57\x48\x83\xec\x30\x48\x8b\x81\x40\x04\x00\x00\x0f\x57\xc0\x48\x8b\xf2\x48\x8b\xf9")
        && Matches(ClearHoverRva, "\x48\x89\x5c\x24\x20\x89\x54\x24\x10\x55\x56\x57\x41\x54\x41\x55\x41\x56\x41\x57\x48\x8d\xac\x24")
        && Matches(ShutdownAnimationRva, "\x48\x89\x5c\x24\x08\x55\x48\x8d\x6c\x24\xa9\x48\x81\xec\xa0\x00\x00\x00\x48\x8b\xd9\x33\xd2")
        && Matches(FinishControllerRva, "\x40\x53\x48\x83\xec\x30\x80\xb9\xfd\x01\x00\x00\x00\x48\x8b\xd9\xc6\x81\xf9\x01\x00\x00\x00")
        && Matches(0x2D661DC, "\xc6\x83\xfd\x01\x00\x00\x01")
        && Matches(0x2D6786A, "\x44\x89\x88\x70\x04\x00\x00");
#endif
}

uint8_t* RuntimeUi()
{
    auto* engine = RED4ext::CGameEngine::Get();
    auto* framework = engine ? engine->framework : nullptr;
    auto* game = framework ? framework->gameInstance : nullptr;
    auto* system = game && uiSystemClass ? game->GetSystem(uiSystemClass) : nullptr;
    if (!system)
        return nullptr;
    auto* runtime = *reinterpret_cast<uint8_t**>(reinterpret_cast<uint8_t*>(system) + RuntimeUiOffset);
    return runtime && *reinterpret_cast<uintptr_t*>(runtime) == imageBase + RuntimeUiVtableRva ? runtime : nullptr;
}

bool SetSceneLease(bool enabled)
{
    if (!enabled)
    {
        if (sceneLease.runtime && GetCurrentThreadId() != sceneLease.thread)
            return false;
        sceneLease = {};
        return true;
    }

    auto* runtime = supported ? RuntimeUi() : nullptr;
    if (!runtime || (sceneLease.runtime && sceneLease.runtime != runtime))
        return false;
    sceneLease = {runtime, GetCurrentThreadId()};
    return true;
}
void ReadReady(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* out, NativeResultType)
{
    ++frame->code;
    if (out)
        *out = supported;
}

void SetScene(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* out, NativeResultType)
{
    bool enabled = false;
    RED4ext::GetParameter(frame, &enabled);
    ++frame->code;
    const bool changed = SetSceneLease(enabled);
    if (out)
        *out = changed;
}

void ReadScene(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* out, NativeResultType)
{
    ++frame->code;
    if (!out)
        return;
    auto* runtime = supported && sceneLease.runtime ? RuntimeUi() : nullptr;
    *out = runtime && runtime == sceneLease.runtime
        && *reinterpret_cast<const int32_t*>(runtime + WorldStoppedOffset) == 0;
}

bool OwnsLogic(const ScriptableHandle& logic, const ScriptableHandle& controller)
{
    if (!supported || !sceneLease.runtime || GetCurrentThreadId() != sceneLease.thread
        || RuntimeUi() != sceneLease.runtime || !logic || logic->GetType() != logicClass
        || !controller || !controller->GetType()->IsA(gameControllerClass))
        return false;
    const auto* logicData = reinterpret_cast<const uint8_t*>(logic.GetPtr());
    const auto owner = reinterpret_cast<const ScriptableWeakHandle*>(logicData + LogicOwnerOffset)->Lock();
    return owner.GetPtr() == controller.GetPtr();
}

bool HasGrid(const ScriptableHandle& logic, const ScriptableHandle& controller, int32_t dimension)
{
    if (dimension < 2 || dimension > 9 || !OwnsLogic(logic, controller))
        return false;
    const auto* controllerData = reinterpret_cast<const uint8_t*>(controller.GetPtr());
    if (!controllerData[ControllerActiveOffset])
        return false;
    const auto& matrix = *reinterpret_cast<const GridArray*>(controllerData + ControllerGridOffset);
    const auto count = static_cast<uint32_t>(dimension);
    if (matrix.size != count || matrix.capacity < count || !matrix.elements)
        return false;
    const auto* rows = static_cast<const GridArray*>(matrix.elements);
    for (uint32_t row = 0; row < count; ++row)
    {
        if (rows[row].size != count || rows[row].capacity < count || !rows[row].elements)
            return false;
    }
    return true;
}

RED4ext::Vector2 GridCoordinate(int32_t index, int32_t dimension)
{
    return {static_cast<float>(index / dimension), static_cast<float>(index % dimension)};
}

void ReadPlayable(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, RED4ext::DynArray<bool>* out, NativeResultType)
{
    ScriptableHandle logic, controller;
    int32_t dimension = 0;
    bool columnMajor = false;
    RED4ext::GetParameter(frame, &logic);
    RED4ext::GetParameter(frame, &controller);
    RED4ext::GetParameter(frame, &dimension);
    RED4ext::GetParameter(frame, &columnMajor);
    ++frame->code;
    if (!out)
        return;
    out->Clear();
    if (!HasGrid(logic, controller, dimension))
        return;
    const auto canSelect = reinterpret_cast<SelectPredicate>(imageBase + CanSelectRva);
    for (int32_t row = 0; row < dimension; ++row)
    {
        for (int32_t column = 0; column < dimension; ++column)
        {
            const int32_t index = columnMajor ? column * dimension + row : row * dimension + column;
            const auto coordinate = GridCoordinate(index, dimension);
            out->PushBack(canSelect(logic.GetPtr(), &coordinate));
        }
    }
}

void SelectCell(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* out, NativeResultType)
{
    ScriptableHandle logic, controller;
    int32_t index = -1, dimension = 0;
    RED4ext::GetParameter(frame, &logic);
    RED4ext::GetParameter(frame, &controller);
    RED4ext::GetParameter(frame, &index);
    RED4ext::GetParameter(frame, &dimension);
    ++frame->code;
    if (!out)
        return;
    *out = false;
    if (!HasGrid(logic, controller, dimension) || index < 0 || index >= dimension * dimension)
        return;
    using ApplySelection = void (*)(RED4ext::IScriptable*, const RED4ext::Vector2*);
    using ClearHover = void (*)(RED4ext::IScriptable*, int32_t);
    const auto coordinate = GridCoordinate(index, dimension);
    auto* instance = logic.GetPtr();
    if (!reinterpret_cast<SelectPredicate>(imageBase + CanSelectRva)(instance, &coordinate))
        return;
    reinterpret_cast<ApplySelection>(imageBase + SelectRva)(instance, &coordinate);
    reinterpret_cast<ClearHover>(imageBase + ClearHoverRva)(instance, -1);
    *out = true;
}

int32_t ResultStage(const ScriptableHandle& logic, const ScriptableHandle& controller)
{
    if (!OwnsLogic(logic, controller))
        return 0;
    const auto* fields = reinterpret_cast<const uint8_t*>(controller.GetPtr());
    if (fields[ControllerActiveOffset] || fields[ControllerFinishedOffset] || !fields[ControllerResultOffset])
        return 0;
    // The native result screen treats outcomes 3 and 4 as partial and full success respectively.
    const auto* logicFields = reinterpret_cast<const uint8_t*>(logic.GetPtr());
    const auto outcome = *reinterpret_cast<const int32_t*>(logicFields + LogicOutcomeOffset);
    if (outcome == 3 || outcome == 4)
        return 2;
    return outcome == 5 ? 3 : 0;
}

void ReadResultStage(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, int32_t* out, NativeResultType)
{
    ScriptableHandle logic, controller;
    RED4ext::GetParameter(frame, &logic);
    RED4ext::GetParameter(frame, &controller);
    ++frame->code;
    if (out)
        *out = ResultStage(logic, controller);
}

void FinishBreach(RED4ext::IScriptable*, RED4ext::CStackFrame* frame, bool* out, NativeResultType)
{
    RED4ext::Handle<RED4ext::IScriptable> logic, controller;
    RED4ext::GetParameter(frame, &logic);
    RED4ext::GetParameter(frame, &controller);
    ++frame->code;
    if (!out)
        return;
    *out = false;
    if (!ResultStage(logic, controller))
        return;

    using Weak = RED4ext::WeakHandle<RED4ext::IScriptable>;
    using Finish = void (*)(RED4ext::IScriptable*);
    auto* fields = reinterpret_cast<uint8_t*>(logic.GetPtr());
    // The original exit button releases its result animation proxy before closing.
    reinterpret_cast<Weak*>(fields + FinishProxyOffset)->Reset();
    if (fields[AnimatedExitOffset])
        reinterpret_cast<Finish>(imageBase + ShutdownAnimationRva)(logic.GetPtr());
    else
        reinterpret_cast<Finish>(imageBase + FinishControllerRva)(controller.GetPtr());
    *out = true;
}

void RegisterNatives()
{
    auto* rtti = RED4ext::CRTTISystem::Get();
    auto* ready = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachNativeReady", "NetrunnerVRBreachNativeReady", &ReadReady);
    auto* scene = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachScene", "NetrunnerVRBreachScene", &SetScene);
    auto* sceneVisible = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachSceneRunning", "NetrunnerVRBreachSceneRunning", &ReadScene);
    auto* playable = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachPlayableNative", "NetrunnerVRBreachPlayableNative", &ReadPlayable);
    auto* select = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachSelectNative", "NetrunnerVRBreachSelectNative", &SelectCell);
    auto* result = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachResultStageNative", "NetrunnerVRBreachResultStageNative", &ReadResultStage);
    auto* finish = RED4ext::CGlobalFunction::Create("NetrunnerVRBreachFinishNative", "NetrunnerVRBreachFinishNative", &FinishBreach);
    if (!ready || !scene || !sceneVisible || !playable || !select || !result || !finish)
    {
        logger->Error(pluginHandle, "Breach world could not create its native functions");
        return;
    }
    for (auto* function : {ready, scene, sceneVisible, playable, select, result, finish})
        function->flags = {.isNative = true, .isStatic = true};
    if (!ready->SetReturnType("Bool") || !scene->SetReturnType("Bool") || !sceneVisible->SetReturnType("Bool")
        || !select->SetReturnType("Bool")
        || !playable->SetReturnType("array:Bool") || !playable->AddParam("handle:IScriptable", "logic")
        || !playable->AddParam("handle:IScriptable", "controller") || !playable->AddParam("Int32", "dimension")
        || !playable->AddParam("Bool", "columnMajor")
        || !scene->AddParam("Bool", "enabled") || !select->AddParam("handle:IScriptable", "logic")
        || !select->AddParam("handle:IScriptable", "controller")
        || !select->AddParam("Int32", "index") || !select->AddParam("Int32", "dimension")
        || !result->SetReturnType("Int32") || !result->AddParam("handle:IScriptable", "logic")
        || !result->AddParam("handle:IScriptable", "controller")
        || !finish->SetReturnType("Bool") || !finish->AddParam("handle:IScriptable", "logic")
        || !finish->AddParam("handle:IScriptable", "controller"))
    {
        logger->Error(pluginHandle, "Breach world could not bind its native functions");
        return;
    }
    imageBase = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
    logicClass = rtti->GetClass("gameuiHackingMinigameLogicController");
    gameControllerClass = rtti->GetClass("gameuiHackingMinigameGameController");
    uiSystemClass = rtti->GetClass("gameuiGameSystemUI");
    supported = logicClass && gameControllerClass && uiSystemClass && RecognizeGame();
    for (auto* function : {ready, scene, sceneVisible, playable, select, result, finish})
        rtti->RegisterFunction(function);
    logger->Info(pluginHandle, supported ? ReadyMessage
                                        : "Breach world disabled: unsupported game layout");
}
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle handle, RED4ext::v1::EMainReason reason, const RED4ext::v1::Sdk* sdk)
{
    if (reason == RED4ext::v1::EMainReason::Load)
    {
        pluginHandle = handle;
        logger = sdk->logger;
        RED4ext::CRTTISystem::Get()->AddPostRegisterCallback(RegisterNatives);
    }
    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* info)
{
    info->name = L"Netrunner VR Breach Input";
    info->author = L"Improve UI Netrunner";
    info->version = RED4EXT_V1_SEMVER(0, 4, 1);
    info->runtime = GameRuntime;
    info->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}
