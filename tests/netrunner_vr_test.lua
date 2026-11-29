local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local settings = require("settings")
settings.uploadOnPress = true
settings.wheelAnchor = "wrist"
local events, after, before, overrides = {}, {}, {}, {}
local grip, handAt = false, { 0, 0.4, 1.2 }
local bodyAt, headAt = { 0, 0, 0 }, { 0, 0, 1.7 }
local chestAt, bodyYaw
local headYaw, headPitch = 0, 0
local leftHanded, wrongGrip = false, false
function VRLeftHanded() return leftHanded end
local tracked, inMenu, vision, minigame = true, false, 1, false
local twoHanded, modSettings = false, nil
local panelOpen, panelBlocked = true, false
local nativePanelVisible = true
local targetId = 117
local lockEnabled, pinnedTarget, occluded, headAzimuth = false, nil, false, 0
local lastRayLog
-- Head-forward aim: candidates in order of preference along the real view axis.
local aimCandidates, aimTarget, aimRaw, aimExcluded = {}, nil, nil, nil
local reticleMode, reticlePoint
local scanOnly = 999
local nativeScan
local cycleCandidates = {}
local wristHealthy, wristVisible = true, true
local refreshLater, lockRefused = false, {}
local rows, index, deferSelection = {}, 0, false
local sent, vibrations, logs = {}, {}, {}
local ctrl = { m_active = true, m_isUILocked = false }
local list = {}

local function createRows(count)
    rows = {}
    for i = 1, count do
        rows[i] = {
            m_actionOwner = { hash = targetId },
            m_action = {
                GetObjectActionID = function() return "hack" .. i end,
                GetActionID = function() return "action" .. i end,
            },
            m_title = "hack" .. i,
            m_isLocked = false,
            m_actionState = "Ready",
        }
    end
    list:SetSelectedIndex(0)
end

function list:Size() return #rows end
function list:GetSelectedIndex() return index end
function list:GetItemAt(i)
    return { GetController = function()
        return { GetData = function() return rows[i + 1] end }
    end }
end
function list:SetSelectedIndex(i)
    index = i
    if not deferSelection then ctrl.m_selectedData = rows[i + 1] end
end

function ctrl:GetRootWidget() return { IsVisible = function() return panelOpen and nativePanelVisible end } end
function ctrl:NetrunnerVRGetList() return list end
function ctrl:NetrunnerVRGetSelection(target)
    local row = rows[index + 1]
    if row and row.m_actionOwner.hash == target.hash then return row end
end
function ctrl:NetrunnerVRGetOwner() return rows[index + 1].m_actionOwner end
function ctrl:NetrunnerVRGetTitle() return rows[index + 1].m_title end
function ctrl:NetrunnerVRGetDescription() return "description " .. self:NetrunnerVRGetTitle() end
function ctrl:NetrunnerVRIsLocked() return self.m_isUILocked end
function ctrl:NetrunnerVRGetActionRecord() return rows[index + 1].m_action.GetObjectActionID() end
function ctrl:NetrunnerVRGetActionName() return rows[index + 1].m_action.GetActionID() end
function ctrl:NetrunnerVRGetCost() return 5 end
function ctrl:NetrunnerVRGetRam() return 12 end
function ctrl:NetrunnerVRGetMaxRam() return 20 end
function ctrl:NetrunnerVRGetRowLabel(i) return rows[i + 1].m_title end
function ctrl:NetrunnerVRGetRowIcon() return nil end
function ctrl:NetrunnerVRIsRowReady(i)
    return not rows[i + 1].m_isLocked and rows[i + 1].m_actionState == "Ready"
end
function ctrl:NetrunnerVRGetReason() return "" end
function ctrl:NetrunnerVRGetRowCost(i) return i + 1 end
function ctrl:NetrunnerVRGetRowCooldown(i) return i == 1 and 0.5 or 0 end
function ctrl:NetrunnerVRGetQueue(target) return target.hash == 117 and { "uploading", "queued" } or {} end
function ctrl:NetrunnerVRRowMatches(i, record, action)
    local native = rows[i + 1].m_action
    return native.GetObjectActionID() == record and native.GetActionID() == action
end
function ctrl:NetrunnerVRGetTimings() return { 1.5, 10, 30, 3 } end
function ctrl:NetrunnerVRGetCategory() return "Contrôle" end
function ctrl:NetrunnerVRGetApplyBlocker(target, expectedIndex, record, action)
    local row = self:NetrunnerVRGetSelection(target)
    if row ~= nil and index == expectedIndex and target.hash == (pinnedTarget or targetId)
        and self:NetrunnerVRGetActionRecord() == record and self:NetrunnerVRGetActionName() == action
        and self.m_selectedData.m_action.GetObjectActionID() == record
        and self.m_selectedData.m_action.GetActionID() == action
        and not row.m_isLocked and row.m_actionState == "Ready" then return "" end
    return "envoi refusé"
end
function ctrl:NetrunnerVRApply(target, expectedIndex, record, action)
    if self:NetrunnerVRGetApplyBlocker(target, expectedIndex, record, action) ~= "" then return false end
    sent[#sent + 1] = self.m_selectedData.m_title
    return true
end
createRows(8)

function registerForEvent(name, handler) events[name] = handler end
function ObserveAfter(_, name, handler) after[name] = handler end
function ObserveBefore(_, name, handler) before[name] = handler end
function Override(_, name, handler) overrides[name] = handler end
function IsDefined(object) return type(object) == "table" end
function EnumInt(value) return value end
Enum = { new = function(_, value) return value end }
CName = { new = function(value) return value end }
-- Actions are their names; actionType says whether the key event is the press or the release.
ListenerAction = {
    GetName = function(action) return action end,
    GetType = function() return nil end,
}
ListenerActionConsumer = { Consume = function(consumer) consumer.consumed = true end }
function GetVRSharedSlot(slot)
    if slot == 155 then return (leftHanded and wrongGrip or not leftHanded and grip) and 1 or 0 end
    if slot == 49 then return (leftHanded and grip or not leftHanded and wrongGrip) and 1 or 0 end
    if slot == 0 or slot == 8 then return tracked and 1 or 0 end
    return 0
end
function VRHandRawWorld() return { x = handAt[1], y = handAt[2], z = handAt[3], w = tracked and 1 or 0 } end
function VRHandRawRot() return { i = 0, j = 0, k = 0, r = 1 } end
function VRViewWorldRot()
    local sinYaw, cosYaw = math.sin(headYaw / 2), math.cos(headYaw / 2)
    local sinPitch, cosPitch = math.sin(headPitch / 2), math.cos(headPitch / 2)
    return { i = cosYaw * sinPitch, j = sinYaw * sinPitch, k = sinYaw * cosPitch, r = cosYaw * cosPitch }
end
function VRViewWorldPos() return { x = headAt[1], y = headAt[2], z = headAt[3], w = 1 } end
function VRBodyBonePos(index)
    assert(index == 2)
    if chestAt == false then error("chest tracking is unavailable") end
    return chestAt and { x = chestAt[1], y = chestAt[2], z = chestAt[3], w = 1 }
end
function GetVRTwoHandActive() return twoHanded end
Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
Quaternion = { new = function(i, j, k, r) return { i = i, j = j, k = k, r = r } end }
function VRReachAim() error("the scanner must leave hand reach alone") end
function VRHapticEvent(kind, hand)
    if kind == 20 then assert(hand == (leftHanded and 2 or 1)) end
    vibrations[#vibrations + 1] = kind
end

local hud = {
    GetActiveMode = function() return "FOCUS" end,
    IsHackingMinigameActive = function() return minigame end,
    GetCurrentTargetID = function() return { hash = pinnedTarget or aimTarget or targetId } end,
    NetrunnerVRRefreshCenterAim = function(_, exclude)
        aimExcluded = exclude and exclude.hash
        aimTarget, aimRaw = nil, aimCandidates[1]
        for _, id in ipairs(aimCandidates) do
            if id ~= aimExcluded then aimTarget = id; break end
        end
        return aimTarget ~= nil
    end,
    NetrunnerVRCenterAimTarget = function() return { hash = aimTarget or 0 } end,
    NetrunnerVRCenterAimHackable = function() return aimTarget ~= nil and aimTarget ~= scanOnly end,
    NetrunnerVRCenterAimRaw = function() return { hash = aimRaw or 0 } end,
    NetrunnerVRClearCenterAim = function() aimTarget, aimRaw = nil, nil end,
    NetrunnerVRStartTargetLock = function(_, target)
        if not lockEnabled or target.hash ~= (aimTarget or targetId) or lockRefused[target.hash] or occluded then return false end
        pinnedTarget = target.hash
        return true
    end,
    NetrunnerVRTransferTargetLock = function(_, target)
        if not lockEnabled or lockRefused[target.hash] then return false end
        pinnedTarget, targetId = target.hash, target.hash
        if not refreshLater then createRows(8) end
        return true
    end,
    NetrunnerVRLockedAimPoint = function() return Vector4.new(pinnedTarget, 5, 1.6, pinnedTarget and 1 or 0) end,
    NetrunnerVRRefreshTargetLock = function(_, target, releasing)
        return pinnedTarget == target.hash and headAzimuth <= settings.lockViewDegrees
            and (not occluded or not releasing)
    end,
    NetrunnerVRStopTargetLock = function() pinnedTarget = nil end,
    NetrunnerVRCycleAim = function(_, current, direction)
        local nextTarget = cycleCandidates[direction]
        return { hash = nextTarget ~= current.hash and nextTarget or 0 }
    end,
}
local stickListening, pendingStick = false, {}
local player = {
    GetEntityID = function() return { hash = 1 } end,
    GetWorldPosition = function() return bodyAt and Vector4.new(bodyAt[1], bodyAt[2], bodyAt[3], 1) end,
    GetWorldOrientation = function()
        return Quaternion.new(0, 0, math.sin((bodyYaw or 0) / 2), math.cos((bodyYaw or 0) / 2))
    end,
    NetrunnerVRListenRadialStick = function(_, enabled) stickListening, pendingStick = enabled, {} end,
    NetrunnerVRReadRadialStick = function()
        local pending = pendingStick
        pendingStick = {}
        return pending
    end,
    NetrunnerVRModSettings = function()
        if not modSettings then error("Mod Settings unavailable") end
        return modSettings
    end,
    GetHudManager = function() return hud end,
    GetPlayerStateMachineBlackboard = function() return { GetInt = function() return vision end } end,
    NetrunnerVRCenterAimPoint = function() return Vector4.new(0, 5, 1.6, 1) end,
    NetrunnerVRScannedObject = function() return { hash = nativeScan or 0 } end,
    NetrunnerVRReadScannerRay = function()
        return { Vector4.new(0, 0, 0, 1), Vector4.new(0, 1, 0.15, 0), Vector4.new(0, 1, 0, 0) }
    end,
}
Game = {
    GetPlayer = function() return player end,
    GetAllBlackboardDefs = function() return {
        UI_System = { IsInMenu = 1 },
        PlayerStateMachine = { Vision = 2 },
        UI_QuickSlotsData = { quickhackPanelOpen = 3, quickhackPanelBlocked = 4 },
    } end,
    GetBlackboardSystem = function() return { Get = function()
        return { GetBool = function(_, key)
            if key == 3 then return panelOpen end
            if key == 4 then return panelBlocked end
            return inMenu
        end }
    end } end,
}

local realPrint = print
spdlog = { info = function(message)
    logs[#logs + 1] = message
    if message:find("Diagnostic scanner", 1, true) then lastRayLog = message end
end }
local wristView, reticleView
local detailsTarget, detailsLocked, detailsMuted
local detailsAvailable = true
local detailsClosed = false
package.loaded.wrist = {
    lookingAt = require("wrist").lookingAt,
    update = function(view)
        wristView = wristHealthy and wristVisible and view or nil
        return wristView ~= nil
    end,
    healthy = function() return wristHealthy end,
    shutdown = function() wristView = nil end,
}
local linkUpdates, linkOwns, linkShutdown, linkDevice = 0, false, false, nil
package.loaded.personal_link = {
    update = function() linkUpdates = linkUpdates + 1 end,
    ownsGrip = function() return linkOwns end,
    breachDevice = function() return linkDevice end,
    disconnectBreach = function() return true end,
    phase = function() return linkDevice and "connected" or "parked" end,
    shutdown = function() linkShutdown = true end,
}
local scanSilhouette, hideAimMarker
local breachCalls, breachCloses = 0, 0
package.loaded.breach = {
    install = function(disconnectBreach) assert(disconnectBreach == package.loaded.personal_link.disconnectBreach); return true end,
    update = function(owner, _, device, phase)
        assert(owner == player and device == linkDevice)
        assert(phase == (device and "connected" or "parked"))
        breachCalls = breachCalls + 1
    end,
    shutdown = function() breachCloses = breachCloses + 1 end,
}
function player:NetrunnerVRSilhouetteScan(id) scanSilhouette = id.hash; return true end
function player:NetrunnerVRSilhouetteClearScan() scanSilhouette = nil end
package.loaded.target_details = {
    update = function(id, locked)
        detailsTarget, detailsLocked = id and id.hash, locked
        return detailsTarget ~= nil and detailsAvailable
    end,
    hide = function() detailsTarget, detailsLocked = nil, nil end,
    shutdown = function() detailsClosed = true end,
}
package.loaded.reticle = {
    new = function() return {
        update = function(_, _, view) reticleView = view end,
        hide = function() reticleView = nil end,
        aim = function(_, point, _, mode, _, silhouette)
            reticleMode, reticlePoint, hideAimMarker = point and mode or nil, point, silhouette
        end,
        shutdown = function() reticleMode = nil end,
    } end,
}
package.preload.port_fixes = function() error("the removed Smart Weapons module must never load") end
dofile(mod .. "/init.lua")
events.onInit()
assert(logs[1] and logs[1]:find("roue radiale", 1, true), "startup must write to the mod log")
after.OnQuickhackStarted(ctrl, { shouldReveal = true })

local checks = 0
local function tick(held, elapsed)
    grip = held
    events.onUpdate(elapsed or 1 / 90)
    assert(not logs[#logs]:find("désactivé", 1, true), logs[#logs])
end

local function check(label, test)
    leftHanded, wrongGrip, lockEnabled, occluded = false, false, true, false
    aimCandidates, cycleCandidates, wristHealthy, wristVisible = {}, {}, true, true
    twoHanded, modSettings, inMenu, linkOwns = false, nil, false, false
    minigame, linkDevice = false, nil
    refreshLater, lockRefused, deferSelection = false, {}, false
    targetId, headAzimuth, vision, tracked, panelOpen, panelBlocked = 117, 0, 0, true, true, false
    settings.wheelAnchor, settings.stickCycleTargets = "wrist", true
    settings.permanentWheel = false
    settings.permanentWheelAvailable = true -- exercise the retained experimental implementation
    handAt = { 0, 0.4, 1.2 }
    bodyAt, headAt = { 0, 0, 0 }, { 0, 0, 1.7 }
    chestAt, bodyYaw = nil, nil
    headYaw, headPitch = 0, 0
    nativeScan = nil
    after.OnQuickhackStarted(ctrl, { shouldReveal = true })
    tick(false)
    createRows(8)
    sent, vibrations = {}, {}
    vision = 1
    tick(false)
    test()
    checks = checks + 1
    realPrint("OK - " .. label)
end

local function open()
    tick(true)
    tick(false)
    assert(wristView and pinnedTarget, "the opening click locks the target and displays the wheel")
end

local function pressStick(action, kind)
    local consumer = {}
    overrides.OnAction(ctrl, action, consumer, function() error("the visible dial owns the stick") end)
    local direction = ({ UI_MoveUp = -1, UI_MoveDown = 1 })[action]
    if direction then
        assert(stickListening and not consumer.consumed)
        if kind ~= "BUTTON_RELEASED" then pendingStick[#pendingStick + 1] = direction end
    else
        assert(consumer.consumed)
    end
end

check("click opens, detents select and successive clicks upload", function()
    assert(wristView == nil)
    open()
    assert(wristView.radialIdle and wristView.rows[2].cooldown == 0.5 and wristView.queue[2] == "queued")
    local origin = wristView.anchorPoint
    handAt[1] = 0.05
    tick(true)
    assert(wristView and wristView.radialIdle and #sent == 0, "the neutral band neither closes nor uploads")
    tick(false)
    handAt[1] = 0.08
    tick(false)
    assert(index == 2 and not wristView.radialIdle)
    assert(math.abs(wristView.radialPointer.x - 0.08) < 1e-6)
    handAt[1] = 0.05
    tick(true)
    tick(true)
    assert(#sent == 1 and sent[1] == "hack3" and wristView.anchorPoint == origin)
    local near = math.rad(24)
    handAt[1], handAt[3] = 0.08 * math.cos(near), 1.2 + 0.08 * math.sin(near)
    tick(false)
    assert(index == 2, "hysteresis holds the selected detent")
    local beyond = math.rad(32)
    handAt[1], handAt[3] = 0.08 * math.cos(beyond), 1.2 + 0.08 * math.sin(beyond)
    tick(false)
    assert(index == 1)
    tick(true)
    assert(#sent == 2 and sent[2] == "hack2")
end)

check("lowering the arm preserves the wheel, only a centre click closes", function()
    open()
    local origin = wristView.anchorPoint
    handAt[3] = 0.9
    tick(false, 0.5)
    assert(pinnedTarget == 117 and wristView.anchorPoint == origin and #sent == 0)
    handAt[3] = 1.2
    tick(false)
    tick(true)
    assert(pinnedTarget == nil and wristView == nil and #sent == 0)
    tick(true)
    assert(wristView == nil, "the centre click cannot reopen the wheel")
end)

check("the open wheel and its detents move with V through a fall and a target switch", function()
    local function assertAnchor(x, y, z)
        local point = wristView.anchorPoint
        assert(math.abs(point[1] - x) < 1e-6 and math.abs(point[2] - y) < 1e-6
            and math.abs(point[3] - z) < 1e-6, "the drawn wheel follows V's translation")
    end
    open()
    headAt = { 0.18, 0.07, 1.5 }
    tick(false)
    assertAnchor(0, 0.4, 1.2)

    bodyAt, handAt = { 2, 3, -1 }, { 2.08, 3.4, 0.2 }
    tick(false)
    assertAnchor(2, 3.4, 0.2)
    assert(index == 2 and not wristView.radialIdle
        and math.abs(wristView.radialPointer.x - 0.08) < 1e-6, "the pointer shares the translated origin")
    tick(true)
    assert(#sent == 1 and sent[1] == "hack3", "the click uses the translated detent")

    cycleCandidates, refreshLater, panelBlocked = { [1] = 118 }, true, true
    bodyAt, handAt = { 3, 3, -2 }, { 3, 3.4, -0.8 }
    pressStick("UI_MoveDown")
    tick(false)
    assert(wristView.loading and pinnedTarget == 118, "the same wheel waits for target 118")
    assertAnchor(3, 3.4, -0.8)

    bodyAt = nil
    tick(false)
    assertAnchor(3, 3.4, -0.8)
    tick(true)
    assert(wristView == nil and pinnedTarget == nil and #sent == 1, "a click at the moved centre closes the wheel")
end)

check("centre click still closes while the native list is unavailable", function()
    open()
    panelOpen = false
    tick(false)
    assert(wristView and wristView.loading)
    tick(true)
    assert(pinnedTarget == nil and wristView == nil and #sent == 0)
end)

check("a lost target suspends the wheel and cannot receive an upload", function()
    open()
    local origin = wristView.anchorPoint
    handAt[1] = 0.08
    tick(false)
    occluded = true
    tick(true)
    assert(#sent == 0 and pinnedTarget == nil)
    tick(false)
    assert(wristView.loading and wristView.anchorPoint == origin and detailsTarget == nil)
    cycleCandidates = { [1] = 118 }
    occluded = false
    pressStick("UI_MoveDown")
    tick(false)
    assert(pinnedTarget == 118 and wristView.target == "118" and wristView.anchorPoint == origin)
end)

check("no upload on a changed row, a blocked row or a lost projection", function()
    open()
    handAt[1] = 0.08
    tick(false)
    list:SetSelectedIndex(1)
    tick(true)
    assert(#sent == 0, "a native refresh cannot substitute another row")
    tick(false)
    list:SetSelectedIndex(2)
    rows[3].m_isLocked = true
    tick(true)
    assert(#sent == 0, "a blocked row refuses a click")
    tick(false)
    rows[3].m_isLocked = false
    wristVisible = false
    tick(true)
    assert(#sent == 0 and wristView == nil, "a lost projection refuses a click")
end)

check("the radial window matches the renderer with more than eight hacks", function()
    createRows(10)
    list:SetSelectedIndex(9)
    open()
    handAt[1] = 0.08
    tick(false)
    assert(wristView.firstRow == 3 and index == 4)
end)

check("the port's press edges switch targets without native scrolling or repeats", function()
    open()
    cycleCandidates = { [1] = 118, [-1] = 116 }
    pressStick("UI_MoveAxis")
    pressStick("UI_MoveDown")
    tick(false)
    assert(pinnedTarget == 118 and reticleMode == "locked" and reticlePoint.x == 118 and detailsTarget == 118)
    cycleCandidates[1] = 119
    pressStick("UI_MoveAxis")
    tick(false)
    assert(pinnedTarget == 118, "holding the stick will not repeat")
    pressStick("UI_MoveDown")
    tick(false)
    assert(pinnedTarget == 119)
    pressStick("UI_MoveUp", "BUTTON_RELEASED")
    tick(false)
    assert(pinnedTarget == 119)
    pressStick("UI_MoveUp")
    tick(false)
    assert(pinnedTarget == 116, "the port's discrete key remains available")
    cycleCandidates[1] = 118
    ListenerAction.GetType = function() return "BUTTON_RELEASED" end
    overrides.OnAction(ctrl, "UI_MoveDown", {}, function() error("wheel owns target selection") end)
    ListenerAction.GetType = function() return nil end
    tick(false)
    assert(pinnedTarget == 118, "a HUD fallback can advance without the player listener")
    cycleCandidates[1] = 119
    pressStick("UI_MoveDown")
    tick(false)
    assert(pinnedTarget == 118, "the same flick reaching the other listener must not advance a second time")
    ListenerAction.GetType = function() return "BUTTON_RELEASED" end
    overrides.OnAction(ctrl, "UI_MoveDown", {}, function() error("wheel owns target selection") end)
    ListenerAction.GetType = function() return nil end
    tick(false)
    assert(pinnedTarget == 119, "a distinct flick on the same input path can advance immediately")
end)

check("same-index native replacements are shown before a fresh click can send them", function()
    open()
    handAt[1] = 0.08
    tick(false)
    rows[3].m_title = "replacement"
    rows[3].m_action.GetObjectActionID = function() return "new_record" end
    tick(true)
    assert(#sent == 0 and wristView.title == "replacement")
    tick(false)
    tick(true)
    assert(#sent == 1 and sent[1] == "replacement")
end)

check("a refused transfer preserves target and detent", function()
    open()
    handAt[1] = 0.08
    tick(false)
    cycleCandidates, lockRefused = { [1] = 118 }, { [118] = true }
    pressStick("UI_MoveDown")
    tick(false)
    assert(pinnedTarget == 117 and wristView.target == "117" and not wristView.radialIdle)
    tick(true)
    assert(#sent == 1 and sent[1] == "hack3")
end)

check("a switch waits for the new native list and rejects inherited grip", function()
    open()
    handAt[1] = 0.08
    tick(false)
    local origin = wristView.anchorPoint
    cycleCandidates, refreshLater, panelBlocked = { [1] = 118 }, true, true
    pressStick("UI_MoveDown")
    tick(true)
    assert(pinnedTarget == 118 and #sent == 0)
    assert(wristView.loading and wristView.anchorPoint == origin and wristView.rows == nil)
    pressStick("UI_ApplyAndClose")
    after.OnUninitialize(ctrl)
    tick(true, 2)
    assert(wristView.loading and wristView.anchorPoint == origin and stickListening)
    local nextController = setmetatable({}, { __index = ctrl })
    after.OnQuickhackStarted(nextController, { shouldReveal = true })
    after.OnUninitialize(ctrl)
    createRows(5)
    panelBlocked = false
    tick(true)
    assert(wristView and not wristView.loading and wristView.target == "118" and #sent == 0)
    tick(false)
    tick(true)
    assert(#sent == 1)
end)

check("the stick returns to the native list while the radial is closed", function()
    local reached = false
    overrides.OnAction(ctrl, "UI_MoveDown", {}, function() reached = true return true end)
    assert(reached and pinnedTarget == nil)
end)

check("tracker loss and hands occupied do not send or close on a false press", function()
    open()
    local origin = wristView.anchorPoint
    handAt[1] = 0.08
    tick(false)
    twoHanded = true
    tick(true)
    twoHanded = false
    tick(true)
    assert(#sent == 0 and wristView.anchorPoint == origin)
    tick(false)
    tracked = false
    tick(true)
    tracked = true
    tick(true)
    assert(#sent == 0 and wristView.anchorPoint == origin)
end)

check("the left-handed cable grip does not open the wheel", function()
    leftHanded = true
    tick(false)
    linkOwns = true
    tick(true)
    linkOwns = false
    tick(true)
    assert(wristView == nil)
    tick(false)
    open()
    assert(wristView.hand == 1 and linkUpdates > 0)
end)

check("a held grip stays ignored when opening the scanner or leaving a menu", function()
    vision = 0
    tick(true)
    vision = 1
    tick(true)
    assert(wristView == nil)
    tick(false)
    open()
    inMenu = true
    tick(true)
    assert(wristView == nil and pinnedTarget == nil)
    inMenu = false
    tick(true)
    assert(wristView == nil)
end)

check("the chest check applies to opening only", function()
    settings.wheelAnchor = "floating"
    handAt = { 0.2, 0.05, 0.95 }
    tick(true)
    assert(wristView == nil)
    tick(false)
    handAt = { 0, 0.35, 1.25 }
    open()
    handAt[3] = 0.93
    tick(false)
    assert(wristView and pinnedTarget == 117)
end)

check("old Mod Settings values keep the radial active", function()
    open()
    local origin = wristView.anchorPoint
    modSettings = { 0, 1, 1, 1, 1 }
    tick(false, 1.2)
    assert(settings.wheelScale == 0.65 and wristView.anchorPoint == origin)
end)

check("persistent wheel opens in scan without a grip and uploads only a shown detent", function()
    modSettings = { 1, 0, 1, 1, 1, 1 }
    handAt = { -0.10, 0.40, 1.50 }
    tick(false, 1.2)
    assert(wristView and not pinnedTarget and #sent == 0 and wristView.radialIdle)
    local origin = wristView.anchorPoint
    assert(origin[1] == -0.17 and origin[2] == 0.40
        and math.abs(origin[3] - handAt[3]) < 1e-6,
        "the wheel opens in the lower field and on the support side")
    assert(math.abs(wristView.scale - 0.65 * 0.70) < 1e-6,
        "the permanent wheel retains its compact selection radius")
    tick(true)
    assert(wristView.radialIdle and #sent == 0, "gripping away from the newly opened dial must be safe")
    handAt = origin
    tick(false)
    handAt = { origin[1] + 0.05, origin[2], origin[3] }
    tick(false)
    assert(not wristView.radialIdle and not pinnedTarget and #sent == 0)
    tick(false)
    tick(true)
    assert(#sent == 1 and sent[1] == "hack3" and not pinnedTarget and wristView.anchorPoint == origin)
    modSettings = { 1, 0, 1, 1, 1, 0 }
    tick(false, 1.2)
    assert(wristView == nil and not settings.permanentWheel)
end)

check("the permanent dial mirrors its placement for left-handed play", function()
    settings.permanentWheel, settings.wheelAnchor = true, "floating"
    leftHanded = true
    chestAt = false
    headAt = { 0.4, 0.2, 1.7 }
    tick(false)
    local origin = wristView.anchorPoint
    assert(wristView.hand == 1 and math.abs(origin[1] - 0.17) < 1e-6 and math.abs(origin[2] - 0.40) < 1e-6)
    assert(math.abs(origin[3] - (headAt[3] - (origin[2] - headAt[2]) * 0.5)) < 1e-6 and not pinnedTarget)
end)

check("looking at the floating persistent wheel holds its target until the gaze leaves", function()
    settings.permanentWheel, settings.wheelAnchor = true, "floating"
    aimCandidates = { 117 }
    tick(false, 0.11)
    local origin = wristView.anchorPoint
    assert(not pinnedTarget, "ordinary scanner aim remains free")
    headYaw = math.atan(-origin[1], origin[2])
    headPitch = math.atan(origin[3] - headAt[3], math.sqrt(origin[1] ^ 2 + origin[2] ^ 2))
    aimCandidates = {}
    tick(false, 0.11)
    assert(wristView.target == "117" and pinnedTarget == 117)
    handAt = origin
    tick(false)
    handAt = { origin[1] + 0.05 * math.cos(headYaw), origin[2] + 0.05 * math.sin(headYaw), origin[3] }
    tick(false)
    tick(true)
    assert(#sent == 1 and pinnedTarget == 117, "the shown detent uploads while looking at the wheel")
    cycleCandidates[1] = 119
    pressStick("UI_MoveDown")
    tick(false)
    assert(wristView.target == "119" and pinnedTarget == 119 and #sent == 1)
    headYaw, headPitch, aimCandidates, targetId = 0, 0, { 118 }, 118
    createRows(8)
    tick(true)
    assert(not pinnedTarget and wristView.target == "118" and #sent == 1,
        "looking away immediately reacquires without sending the previous selection")
end)

check("the permanent wheel opens beside a downward scan and holds its target", function()
    settings.permanentWheel, settings.wheelAnchor = true, "floating"
    headPitch, aimCandidates = math.rad(-35), { 117 }
    chestAt, bodyYaw = { 0.05, 0.02, 1.35 }, math.pi / 2
    tick(false, 0.11)
    local origin = wristView.anchorPoint
    local height = headAt[3] - 0.45 * 0.5
    assert(math.abs(origin[1] + 0.19) < 1e-6 and math.abs(origin[2] - 0.45) < 1e-6
        and math.abs(origin[3] - height) < 1e-6, "the chest anchor uses the same height limit even when looking down")
    assert(not pinnedTarget, "looking straight at the lower target still uses ordinary scanner aim")
    settings.permanentWheel = false
    tick(false)
    headPitch, settings.permanentWheel = 0, true
    tick(false)
    local atLevel = wristView.anchorPoint
    for i = 1, 3 do assert(math.abs(atLevel[i] - origin[i]) < 1e-6, "opening with a level gaze keeps the same anchor") end
    origin = atLevel
    headYaw = math.atan(-origin[1], origin[2])
    headPitch = math.atan(origin[3] - headAt[3], math.sqrt(origin[1] ^ 2 + origin[2] ^ 2))
    aimCandidates, targetId = {}, 0
    tick(false, 0.11)
    assert(wristView and wristView.target == "117" and pinnedTarget == 117,
        "looking at the chest-level wheel preserves the lower target")
    bodyAt = { 1, 0.5, -0.20 }
    tick(false)
    assert(math.abs(origin[1] - 0.81) < 1e-6 and math.abs(origin[2] - 0.95) < 1e-6
        and math.abs(origin[3] - (height - 0.20)) < 1e-6, "the wheel follows V's movement")
end)

check("persistent wheel follows aim and discards a click from the previous target", function()
    settings.permanentWheel = true
    tick(false)
    handAt = { 0.08, 0.4, 1.2 }
    tick(false)
    assert(wristView.target == "117" and not wristView.radialIdle and not pinnedTarget)
    targetId = 118
    createRows(8)
    tick(true)
    assert(wristView.target == "118" and not pinnedTarget and #sent == 0)
    tick(false)
    tick(true)
    assert(#sent == 1 and not pinnedTarget)
    cycleCandidates[1] = 119
    pressStick("UI_MoveDown")
    tick(false)
    assert(wristView and wristView.target == "119" and pinnedTarget == 119)
end)

check("persistent wheel gives the physical cable and native minigame priority", function()
    settings.permanentWheel = true
    tick(false)
    assert(wristView)
    linkDevice = { hash = 180 }
    local forwarded = false
    overrides.OnAction(ctrl, "UI_ApplyAndClose", {}, function() forwarded = true; return true end)
    assert(forwarded, "a cable insertion takes priority before the next update")
    tick(true)
    assert(wristView == nil and not stickListening and #sent == 0)
    linkDevice, minigame = nil, true
    tick(true)
    assert(wristView == nil and #sent == 0)
    minigame, twoHanded = false, true
    tick(true)
    assert(wristView == nil and #sent == 0)
    twoHanded = false
    tick(true)
    assert(wristView and #sent == 0, "holding the grip during resumption cannot send an upload")
end)

check("a rendering failure returns the native list and its inputs", function()
    open()
    wristHealthy = false
    tick(false)
    assert(reticleView == nil)
    local reached = false
    overrides.OnAction(ctrl, "UI_MoveAxis", {}, function() reached = true return true end)
    assert(reached)
end)

check("head-forward aim and the dossier work without a quickhack list", function()
    panelOpen, targetId = false, 0
    nativeScan = 777
    tick(false)
    assert(detailsTarget == 777)
    aimCandidates = { 999 }
    lastRayLog = nil
    tick(false, 1.1)
    assert(aimTarget == 999 and detailsTarget == 999 and reticleMode == "scan")
    assert(scanSilhouette == 999 and hideAimMarker, "a silhouette replaces the scanner marker")
    assert(lastRayLog and lastRayLog:find("écart +8.5°", 1, true))
    vision = 0
    tick(false)
    assert(detailsTarget == nil and reticleMode == nil and scanSilhouette == nil)
end)

check("the cable feeds the world breach and the overlay suspends it", function()
    local before, beforeBreach, beforeCloses = linkUpdates, breachCalls, breachCloses
    linkDevice = { hash = 180 }
    tick(false)
    events.onOverlayOpen()
    tick(false)
    events.onOverlayClose()
    tick(false)
    linkDevice = nil
    assert(linkUpdates == before + 3 and breachCalls == beforeBreach + 2 and breachCloses == beforeCloses + 1)
end)

check("release gate suppresses the wheel even with an old saved value", function()
    settings.permanentWheelAvailable, settings.permanentWheel = false, true
    modSettings = { 1, 0, 1, 1, 0, 1, 1 }
    tick(false, 1.2)
    assert(wristView == nil and not settings.permanentWheel and settings.freezeWorld)
end)

events.onShutdown()
assert(detailsClosed and detailsTarget == nil and linkShutdown)
assert(breachCloses > 1)
realPrint(("OK - %d scénarios de roue radiale et validation au grip"):format(checks))
