-- The 0.2.45 host provides Lua globals. Standalone CET also resolves engine natives through Game.
-- Use explicit getters because CET does not expose the Lua global environment to mods.
local legacy = {
    GetVRSharedSlot = function() return GetVRSharedSlot end,
    GetVRTwoHandActive = function() return GetVRTwoHandActive end,
    NetrunnerVRBreachFinishNative = function() return NetrunnerVRBreachFinishNative end,
    NetrunnerVRBreachNativeReady = function() return NetrunnerVRBreachNativeReady end,
    NetrunnerVRBreachPlayableNative = function() return NetrunnerVRBreachPlayableNative end,
    NetrunnerVRBreachScene = function() return NetrunnerVRBreachScene end,
    NetrunnerVRBreachSceneRunning = function() return NetrunnerVRBreachSceneRunning end,
    NetrunnerVRBreachSelectNative = function() return NetrunnerVRBreachSelectNative end,
    NetrunnerVREyeGaze = function() return NetrunnerVREyeGaze end,
    SetVRDiagCapture = function() return SetVRDiagCapture end,
    SetVRHapticPulse = function() return SetVRHapticPulse end,
    VRBodyBonePos = function() return VRBodyBonePos end,
    VRBoneModelPos = function() return VRBoneModelPos end,
    VRBoneModelRot = function() return VRBoneModelRot end,
    VRComponentChangeAppearance = function() return VRComponentChangeAppearance end,
    VREntitySetWorldTransform = function() return VREntitySetWorldTransform end,
    VRFingerClosed = function() return VRFingerClosed end,
    VRFingerContact = function() return VRFingerContact end,
    VRGraspBlend = function() return VRGraspBlend end,
    VRGraspClear = function() return VRGraspClear end,
    VRGraspSeat = function() return VRGraspSeat end,
    VRGraspSet = function() return VRGraspSet end,
    VRHandHolds = function() return VRHandHolds end,
    VRHandRawRot = function() return VRHandRawRot end,
    VRHandRawWorld = function() return VRHandRawWorld end,
    VRHapticEvent = function() return VRHapticEvent end,
    VRInkLayer = function() return VRInkLayer end,
    VRLeftHanded = function() return VRLeftHanded end,
    VRMenuPointer = function() return VRMenuPointer end,
    VRMenuSurfaceReady = function() return VRMenuSurfaceReady end,
    VRPalmModelPos = function() return VRPalmModelPos end,
    VRPalmModelRot = function() return VRPalmModelRot end,
    VRPalmWorldPos = function() return VRPalmWorldPos end,
    VRReloadFingerApply = function() return VRReloadFingerApply end,
    VRReloadFingerBlend = function() return VRReloadFingerBlend end,
    VRReloadFingerClear = function() return VRReloadFingerClear end,
    VRReloadFingerSet = function() return VRReloadFingerSet end,
    VRRigSignature = function() return VRRigSignature end,
    VRRigWriteAbs = function() return VRRigWriteAbs end,
    VRRigWriteClear = function() return VRRigWriteClear end,
    VRRigWriteDiag = function() return VRRigWriteDiag end,
    VRRigWriteOff = function() return VRRigWriteOff end,
    VRSpawnDelete = function() return VRSpawnDelete end,
    VRSpawnDeleteTagged = function() return VRSpawnDeleteTagged end,
    VRSpawnTemplate = function() return VRSpawnTemplate end,
    VRSpawnedEntity = function() return VRSpawnedEntity end,
    VRViewWorldPos = function() return VRViewWorldPos end,
    VRViewWorldRot = function() return VRViewWorldRot end,
    VRWorldMarkerAnchor = function() return VRWorldMarkerAnchor end,
    VRWorldMarkerScreenPoint = function() return VRWorldMarkerScreenPoint end,
}

local function fromGame(name)
    return Game[name]
end

local Native = setmetatable({}, {
    __index = function(_, name)
        local getter = legacy[name]
        if not getter then return nil end
        local fn = getter()
        if type(fn) == "function" then return fn end
        -- A missing Game property raises an error in CET. Look it up when the caller needs it.
        if Game == nil then return nil end
        local ok, native = pcall(fromGame, name)
        if ok and type(native) == "function" then return native end
    end,
})

function Native.missing(names)
    local missing = {}
    for _, name in ipairs(names) do
        if Native[name] == nil then missing[#missing + 1] = name end
    end
    return missing
end

return Native
