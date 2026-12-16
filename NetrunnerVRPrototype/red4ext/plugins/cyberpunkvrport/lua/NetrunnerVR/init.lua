local Native = require("vr_api")
local settings = require("settings")
local Theme = require("theme")
local Locale = require("locale")
local Wrist = require("wrist")
local Reticle = require("reticle")
local TargetDetails = require("target_details")
local HackIndicator = require("hack_indicator")
local TargetLock = require("target_lock")
local ExternalWheel = require("personal_link_wheel")
-- The physical personal link lives in its own modules; the HUD keeps working without them.
local linkLoaded, Link, linkError = pcall(require, "personal_link")
if not linkLoaded or type(Link) ~= "table" then
    spdlog.info("Lien personnel indisponible · " .. tostring(linkError or Link))
    Link = nil
end
local breachLoaded, Breach, breachError = pcall(require, "breach")
if not breachLoaded or type(Breach) ~= "table" then
    spdlog.warning("Intrusion VR indisponible · " .. tostring(breachError or Breach))
    Breach = nil
end
local deviceViewLoaded, DeviceView = pcall(require, "device_view")
if not deviceViewLoaded or type(DeviceView) ~= "table" then
    spdlog.info("Masquage de l’appareil contrôlé indisponible · " .. tostring(DeviceView))
    DeviceView = nil
end
local linkGripHold = false
local gripBlocked = false
local reticle = Reticle.new(settings)
local targetLock = TargetLock.new(settings)

local controllerClass = "QuickhacksListGameController"
local gripSlots = { [0] = 155, [1] = 49 }
local validSlots = { [0] = 0, [1] = 8 }
local menuModeSlot = 81
local hand = 0
local stepHaptic = 20
local cancelHaptic = 22
-- The port's haptic events (Runtimes/Haptics.hpp): a hack sent lands like a hit, a refusal like a block, and a
-- new target like a hover, so each one reads without looking.
local sentHaptic, refusedHaptic, targetHaptic = 14, 10, 21
local radial, gripWasDown = nil, true
local controller
local overlayOpen = false
local runtimeReady = false
local disabled = true
local focusMode
local conflictingActions
local lastGripStatus
local lastPanelReveal
local view
local viewAge = 0
local visualFailed = false
local detailsFailed = false
local scannerRayAge = 0
local aimHud, aimAge = nil, 0
local aimFailed = false
local readEyeGaze, usingEyeGaze
local gazeProbeFailed = false
local stickPlayer, stickPlayerKey
local stickFallback, stickPress
local stickPressedType, stickReleasedType
local listFailAge, listFailLogged = 0, false
local atan2 = math.atan2 or math.atan

local function log(message)
    spdlog.info(message)
end

local function live(object)
    return object ~= nil and IsDefined(object)
end

local function probeScannerRay(elapsed)
    if overlayOpen or Native.GetVRSharedSlot(menuModeSlot) ~= 0 then return end
    scannerRayAge = scannerRayAge + (elapsed or 0)
    if scannerRayAge < 1.0 then return end
    scannerRayAge = 0
    local player = Game.GetPlayer()
    if not live(player) or player.vrpScanEditing then return end
    local psm = player:GetPlayerStateMachineBlackboard()
    local defs = Game.GetAllBlackboardDefs()
    if not live(psm) or psm:GetInt(defs.PlayerStateMachine.Vision) ~= 1 then return end
    local ray = player:NetrunnerVRReadScannerRay()
    if not ray or not ray[3] then return end
    local origin, direction, camera = ray[1], ray[2], ray[3]
    local function pitch(vector)
        return math.deg(atan2(vector.z, math.sqrt(vector.x^2 + vector.y^2)))
    end
    local screen = type(Native.VRWorldMarkerScreenPoint) == "function" and Native.VRWorldMarkerScreenPoint(Vector4.new(
        origin.x + direction.x * 20, origin.y + direction.y * 20, origin.z + direction.z * 20, 1))
    local projected = screen and screen.w > 0.5 and (" · NDC %.2f, %.2f"):format(screen.x, screen.y) or ""
    log(("Diagnostic scanner · rayon %+.1f° · caméra %+.1f° · écart %+.1f°%s")
        :format(pitch(direction), pitch(camera), pitch(direction) - pitch(camera), projected))
end

local function targetKey(id)
    local hash = id and id.hash
    if hash and hash ~= 0 then
        return tostring(hash)
    end
end

local function listenForStick(player)
    local key = live(player) and targetKey(player:GetEntityID()) or nil
    if key == stickPlayerKey and (not key or live(stickPlayer)) then return end
    if live(stickPlayer) then stickPlayer:NetrunnerVRListenRadialStick(false) end
    stickPlayer, stickPlayerKey = nil, nil
    if key then
        player:NetrunnerVRListenRadialStick(true)
        stickPlayer, stickPlayerKey = player, key
    end
end

local function cancel()
    radial = nil
    listenForStick(nil)
    stickFallback, stickPress = nil, nil
    targetLock:stop()
    view = nil
end

local function selection(targetId)
    local list = controller:NetrunnerVRGetList()
    if not live(list) then return nil, "liste native absente" end
    local index = list:GetSelectedIndex()
    local count = list:Size()
    if index < 0 or index >= count then
        return nil, ("indice natif %d, taille %d"):format(index, count)
    end
    if not controller:NetrunnerVRGetSelection(targetId) then
        local owner = targetKey(controller:NetrunnerVRGetOwner())
        return nil, ("ligne %d refusée · cible HUD %s · propriétaire natif %s")
            :format(index + 1, targetKey(targetId), tostring(owner))
    end
    return {
        list = list,
        index = index,
        count = count,
    }
end

local function rememberSelection(row)
    return {
        index = row.index,
        record = controller:NetrunnerVRGetActionRecord(),
        action = controller:NetrunnerVRGetActionName(),
    }
end

local function linkConnected()
    return Link and (Link.breachDevice() ~= nil or Link.externalActive())
end

local function compactScannerActive()
    if settings.classicCompact then return true end
    local player = Game.GetPlayer()
    if not live(player) then return false end
    local psm = player:GetPlayerStateMachineBlackboard()
    local key = Game.GetAllBlackboardDefs().PlayerStateMachine.IsControllingDevice
    return live(psm) and key ~= nil and psm:GetBool(key)
end

local function readScanner()
    if overlayOpen then return nil, "overlay ouvert" end
    if linkConnected() then return nil, "lien personnel connecté" end
    local menuMode = Native.GetVRSharedSlot(menuModeSlot)
    if menuMode ~= 0 then return nil, "mode menu VR " .. tostring(menuMode) end
    local player = Game.GetPlayer()
    if not live(player) then return nil, "joueur absent" end
    if player.vrpScanEditing then return nil, "éditeur du scanner actif" end
    local hud = player:GetHudManager()
    local psm = player:GetPlayerStateMachineBlackboard()
    local defs = Game.GetAllBlackboardDefs()
    local boards = Game.GetBlackboardSystem()
    local menu = boards:Get(defs.UI_System)
    if not live(hud) then return nil, "gestionnaire du HUD absent" end
    if not live(psm) then return nil, "blackboard du joueur absent" end
    if not live(menu) then return nil, "blackboard UI absent" end
    if menu:GetBool(defs.UI_System.IsInMenu) then return nil, "menu du jeu ouvert" end
    local vision = psm:GetInt(defs.PlayerStateMachine.Vision)
    if vision ~= 1 then return nil, "état scanner " .. tostring(vision) end
    local mode = hud:GetActiveMode()
    if EnumInt(mode) ~= focusMode then return nil, "mode du HUD " .. tostring(mode) end
    if hud:IsHackingMinigameActive() then return nil, "mini-jeu actif" end
    local targetId = hud:GetCurrentTargetID()
    local target = targetKey(targetId)
    return { player = player, hud = hud, targetId = targetId, target = target, boards = boards, defs = defs }
end

local function readSample()
    if Native.GetVRSharedSlot(validSlots[hand]) <= 0.5 then return nil, "suivi du poignet absent" end
    local scanner, unavailable = readScanner()
    if not scanner then return nil, unavailable end
    local boards, defs = scanner.boards, scanner.defs
    local target, targetId = scanner.target, scanner.targetId
    if not target then return nil, "cible HUD absente" end
    if not live(controller) then return nil, "contrôleur de quickhacks non reçu", target end
    if controller:NetrunnerVRIsLocked() then return nil, "panneau de quickhacks verrouillé", target end
    local quickSlots = boards:Get(defs.UI_QuickSlotsData)
    if not live(quickSlots) then return nil, "blackboard des quickhacks absent" end
    if quickSlots:GetBool(defs.UI_QuickSlotsData.quickhackPanelBlocked) then
        return nil, "panneau de quickhacks bloqué par le scanner", target
    end
    if not quickSlots:GetBool(defs.UI_QuickSlotsData.quickhackPanelOpen) then
        return nil, "panneau de quickhacks fermé selon le scanner", target
    end

    local row, reason = selection(targetId)
    if not row then return nil, reason, target end
    local position = Native.VRHandRawWorld(hand)
    if not position or position.w < 0.5 then return nil, "pose de la main indisponible", target end
    return { target = target, targetId = targetId, player = scanner.player, hud = scanner.hud,
        position = position, row = row, hand = hand }
end

-- The view's right and up axes (world), from the port's view rotation.
local function viewAxes()
    local q = type(Native.VRViewWorldRot) == "function" and Native.VRViewWorldRot()
    if not q then return end
    return { 1 - 2 * (q.j * q.j + q.k * q.k), 2 * (q.i * q.j + q.r * q.k), 2 * (q.i * q.k - q.r * q.j) },
        { 2 * (q.i * q.k + q.j * q.r), 2 * (q.j * q.k - q.i * q.r), 1 - 2 * (q.i * q.i + q.j * q.j) },
        { 2 * (q.i * q.j - q.k * q.r), 1 - 2 * (q.i * q.i + q.k * q.k), 2 * (q.j * q.k + q.i * q.r) }
end

-- THE HACK ZONE of the floating wheel: the dial hand raised in front of the chest, never near the head, where
-- the port's ear gesture opens the scanner. Thresholds in settings.lua.
local function inHackZone()
    local p = Native.VRHandRawWorld(hand)
    local head = type(Native.VRViewWorldPos) == "function" and Native.VRViewWorldPos()
    local _, _, forward = viewAxes()
    if not p or p.w < 0.5 or not head or head.w < 0.5 or not forward then return false end
    local dx, dy, dz = p.x - head.x, p.y - head.y, p.z - head.z
    if -dz < settings.zoneBelowHead[1] or -dz > settings.zoneBelowHead[2] then return false end
    if math.sqrt(dx * dx + dy * dy + dz * dz) < settings.zoneHeadClearance then return false end
    local length = math.sqrt(forward[1] ^ 2 + forward[2] ^ 2)
    return length > 0.2 and (dx * forward[1] + dy * forward[2]) / length >= settings.zoneAhead
end

-- RADIAL: the slot the hand points at from where the radial opened, in the view's plane, matched to the wheel's
-- slots (wrist.lua slotAngle: first slot at the top, clockwise). Returns the 0-based row and the distance.
local function radialRow(radial)
    local p = Native.VRHandRawWorld(hand)
    local right, up, forward = viewAxes()
    if not p or p.w < 0.5 or not right then return nil end
    local origin = radial.origin
    local dx, dy, dz = p.x - origin[1], p.y - origin[2], p.z - origin[3]
    if radial.floating and math.abs(dx * forward[1] + dy * forward[2] + dz * forward[3]) > 0.12 then return nil end
    local x = dx * right[1] + dy * right[2] + dz * right[3]
    local y = dx * up[1] + dy * up[2] + dz * up[3]
    local distance = math.sqrt(x * x + y * y)
    if radial.automatic and distance > settings.radialSelect * radial.reachScale * 2.25 then return nil end
    local angle = atan2(-y, x)
    local best, bestGap, previousGap = nil, math.huge, math.huge
    for i = 1, (radial.count or 0) do
        local slot = Theme.wheelSlotAngle(i, radial.count)
        local gap = math.abs((angle - slot + math.pi) % (2 * math.pi) - math.pi)
        local row = radial.first + i - 2
        if row == radial.row then previousGap = gap end
        if gap < bestGap then best, bestGap = row, gap end
    end
    if previousGap <= bestGap + math.rad(settings.radialDetentDegrees) then best = radial.row end
    return best, distance, { x = x, y = y }
end

local permanentDrop = { [0] = 0.13, [1] = 0.18, [2] = 0.23 }

local function permanentOrigin()
    local head = type(Native.VRViewWorldPos) == "function" and Native.VRViewWorldPos()
    local right, _, forward = viewAxes()
    if not head or head.w < 0.5 or not forward then return end
    local fx, fy = forward[1], forward[2]
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.2 then
        -- At vertical pitch the view's horizontal right axis still gives its heading.
        fx, fy = -right[2], right[1]
        length = math.sqrt(fx * fx + fy * fy)
        if length < 0.2 then return end
    end
    fx, fy = fx / length, fy / length
    -- Sample the tracked eye height and horizontal heading at opening, then follow player translation.
    -- Body bones can be offset from the tracked head after a recenter or while seated.
    local ahead, side = 0.39, hand == 0 and -0.18 or 0.18
    local drop = permanentDrop[settings.permanentWheelHeight] or permanentDrop[1]
    return { head.x + fx * ahead + fy * side, head.y + fy * ahead - fx * side, head.z - drop }
end

local function openWheel(sample, automatic)
    if not automatic and settings.wheelAnchor == "floating" and not inHackZone() then return end
    local p = sample.position
    local body = sample.player:GetWorldPosition()
    local floating = automatic
    local origin = { p.x, p.y, p.z }
    if floating then origin = permanentOrigin() end
    if not origin or not targetLock:start(sample.hud, sample.targetId) then return end
    -- The permanent dial uses a smaller physical ring and shorter hand movements.
    radial = { target = sample.target, targetId = sample.targetId, origin = origin,
        body = body, automatic = automatic, floating = floating,
        reachScale = floating and 0.70 or 1 }
    if not automatic then
        log("Cible verrouillée · " .. sample.target)
        Native.VRHapticEvent(stepHaptic, hand + 1)
    end
end

local function translateRadialOrigin(player)
    local body = player:GetWorldPosition()
    if not body then return end
    local previous, origin = radial.body, radial.origin
    if previous then
        -- The display and detents share this point. Only V's translation moves it.
        origin[1] = origin[1] + (body.x - previous.x)
        origin[2] = origin[2] + (body.y - previous.y)
        origin[3] = origin[3] + (body.z - previous.z)
    end
    radial.body = body
end

local function clearRadialSelection()
    radial.row, radial.selection, radial.shown = nil, nil, false
end

-- A click only uploads the detent already shown for this target and this list.
local function chooseRadial(pressed, sample)
    if radial.total ~= sample.row.count or radial.waiting then
        radial.first, radial.count = Theme.wheelWindow(sample.row.count, sample.row.index)
        radial.total, radial.waiting = sample.row.count, nil
        clearRadialSelection()
    end
    local row, distance, pointer = radialRow(radial)
    if not distance then
        clearRadialSelection()
        radial.armed = false
        radial.pointer = nil
        return
    end
    radial.pointer = pointer
    local deadZone = settings.radialDeadZone * radial.reachScale
    if radial.automatic and not radial.armed then
        radial.armed = distance < deadZone
        row = nil
        radial.pointer = nil
    elseif distance < deadZone then
        row = nil
    elseif distance < settings.radialSelect * radial.reachScale then
        row = radial.row
    end
    if radial.selection and (sample.row.index ~= radial.selection.index
        or not controller:NetrunnerVRRowMatches(radial.selection.index, radial.selection.record, radial.selection.action)) then
        clearRadialSelection()
        view = nil
    end
    if pressed and row == radial.row and radial.selection and radial.shown and Wrist.healthy() then
        return radial.selection
    end
    if row == radial.row and (row == nil or radial.selection) then return end
    clearRadialSelection()
    radial.row = row
    if not row then return end
    if row ~= sample.row.index then sample.row.list:SetSelectedIndex(row, true) end
    local selected = selection(sample.targetId)
    if selected and selected.index == row then
        sample.row = selected
        radial.selection = rememberSelection(selected)
        Native.VRHapticEvent(stepHaptic, hand + 1)
        log(("Radial · %d/%d · %s"):format(row + 1, sample.row.count, controller:NetrunnerVRGetTitle()))
    end
end

local function send(sample, chosen)
    if not targetLock.active or not targetLock:validate(true) then
        if radial.automatic then
            cancel()
            aimAge = 0
        else
            targetLock:stop()
            clearRadialSelection()
        end
        Native.VRHapticEvent(refusedHaptic, hand + 1)
        log("Envoi annulé · cible masquée ou invalide")
        return
    end
    -- Sample again so a native refresh during the gesture cannot substitute a different row.
    local current, reason = readSample()
    if current then
        if current.target ~= sample.target then
            reason = "cible modifiée"
        elseif not chosen or chosen.index ~= current.row.index then
            reason = "ligne sélectionnée modifiée"
        else
            reason = controller:NetrunnerVRGetApplyBlocker(current.targetId, chosen.index, chosen.record, chosen.action)
        end
    end
    if not current or reason ~= "" then
        log("Envoi annulé · " .. (reason or "contexte indisponible"))
        Native.VRHapticEvent(refusedHaptic, hand + 1)
        return
    end
    local title = controller:NetrunnerVRGetTitle()
    if not settings.uploadOnPress then
        log("Simulation d’envoi · " .. title)
        return
    end
    -- The native immediate branch queues the selected action to its owner.
    if controller:NetrunnerVRApply(current.targetId, chosen.index, chosen.record, chosen.action) then
        Native.VRHapticEvent(sentHaptic, hand + 1)
        log("Envoi demandé au jeu · " .. title)
    else
        Native.VRHapticEvent(refusedHaptic, hand + 1)
        log("Envoi refusé par le contrôleur")
    end
end

local function updateVisuals(sample, elapsed)
    local scale = (settings.wheelScale or 1) * (radial and radial.reachScale or 1)
    if not sample then
        view = nil
        if radial then
            local title = targetLock.active and "loadingHacks" or "unavailableTarget"
            Wrist.update({ target = radial.target, index = 0, count = 1, loading = true, radialIdle = true,
                anchorPoint = radial.origin, scale = scale, hand = hand,
                title = Locale.text(title) }, elapsed)
        else
            Wrist.update(nil, elapsed)
        end
        reticle:update(controller, (Wrist.healthy() and listFailAge < 1.5) and {} or nil)
        return
    end
    local row = sample.row
    viewAge = viewAge + elapsed
    if not view or view.target ~= sample.target or view.index ~= row.index
        or view.count ~= row.count or viewAge >= 0.1 then
        local rows = {}
        for i = 0, row.count - 1 do
            rows[i + 1] = {
                label = controller:NetrunnerVRGetRowLabel(i),
                icon = controller:NetrunnerVRGetRowIcon(i),
                cost = controller:NetrunnerVRGetRowCost(i),
                cooldown = controller:NetrunnerVRGetRowCooldown(i),
                state = controller:NetrunnerVRIsRowReady(i) and "ready" or "blocked",
            }
        end
        local reason = controller:NetrunnerVRGetReason()
        local timings = controller:NetrunnerVRGetTimings() or {}
        local overclock = type(controller.NetrunnerVRGetOverclock) == "function" and controller:NetrunnerVRGetOverclock() or {}
        local queueInfo = type(controller.NetrunnerVRGetQueueInfo) == "function" and controller:NetrunnerVRGetQueueInfo(sample.targetId) or {}
        local trace = type(controller.NetrunnerVRGetTrace) == "function" and controller:NetrunnerVRGetTrace(sample.targetId) or {}
        view = {
            target = sample.target, index = row.index, count = row.count, rows = rows,
            title = controller:NetrunnerVRGetTitle(), cost = controller:NetrunnerVRGetCost(),
            ram = controller:NetrunnerVRGetRam(), maxRam = controller:NetrunnerVRGetMaxRam(),
            description = Theme.plain(controller:NetrunnerVRGetDescription()),
            category = Theme.plain(controller:NetrunnerVRGetCategory()),
            queue = controller:NetrunnerVRGetQueue(sample.targetId),
            queueUsed = queueInfo[1], queueCapacity = queueInfo[2], queueProgress = queueInfo[3],
            overclockActive = overclock[1] == 1, overclockTime = overclock[2],
            healthCost = overclock[4], overclockCooldown = overclock[5],
            traceRisk = trace[1], traceProgress = trace[2], traceStarts = trace[3] == 1,
            upload = timings[1], duration = timings[2], cooldown = timings[3],
            state = rows[row.index + 1].state, reason = Theme.plain(reason),
        }
        viewAge = 0
    end
    view.active = true
    view.locked = targetLock.active ~= nil
    view.hand = sample.hand
    view.scale = scale
    view.anchorPoint = radial.origin
    view.firstRow = radial.first
    view.radialPointer = radial.pointer
    view.radialIdle = not radial.selection or radial.row ~= view.index
    local wristShown = Wrist.update(view, elapsed)
    radial.shown = wristShown and not view.radialIdle
    reticle:update(controller, (wristShown or Wrist.healthy()) and view or nil)
end

local function hideTargetDetails()
    TargetDetails.hide()
end

-- The dossier follows the locked target; otherwise what the real view axis holds (passers-by
-- that are not HUD actors included), then the HUD target, then the native scan itself.
local function dossierTarget(scanner)
    if radial and (not radial.automatic or targetLock.active) then
        return targetLock.active and targetLock.active.targetId
    end
    local candidates = {}
    if live(aimHud) and not aimFailed then candidates[#candidates + 1] = aimHud:NetrunnerVRCenterAimTarget() end
    candidates[#candidates + 1] = scanner.targetId
    local ok, native = pcall(function() return Game.GetPlayer():NetrunnerVRScannedObject() end)
    if ok then candidates[#candidates + 1] = native end
    for _, id in ipairs(candidates) do
        local key = targetKey(id)
        if key then return id end
    end
end

local function updateTargetDetails(elapsed)
    local scanner = readScanner()
    if not scanner or compactScannerActive() then
        hideTargetDetails()
        return
    end
    TargetDetails.update(dossierTarget(scanner), targetLock.active ~= nil, elapsed or 0)
end

local scanSilhouettePlayer, scanSilhouetteKey, scanSilhouetteFailed

local function clearScanSilhouette()
    local player = scanSilhouettePlayer
    scanSilhouettePlayer, scanSilhouetteKey = nil, nil
    if live(player) then pcall(function() player:NetrunnerVRSilhouetteClearScan() end) end
end

local function showScanSilhouette(id, point)
    if not targetKey(id) or not point or point.w <= 0.5 or scanSilhouetteFailed then
        clearScanSilhouette()
        return false
    end
    local player = Game.GetPlayer()
    local playerKey = live(player) and targetKey(player:GetEntityID())
    if scanSilhouetteKey ~= playerKey then clearScanSilhouette() end
    if not playerKey then return false end
    local ok, shown = pcall(function() return player:NetrunnerVRSilhouetteScan(id, point, true) end)
    if ok and shown then
        scanSilhouettePlayer, scanSilhouetteKey = player, playerKey
        return true
    end
    clearScanSilhouette()
    if not ok then
        scanSilhouetteFailed = true
        log("Contour du scanner indisponible · " .. tostring(shown))
    end
    return false
end

local function clearAim()
    clearScanSilhouette()
    if live(aimHud) then aimHud:NetrunnerVRClearCenterAim() end
    aimHud, aimAge = nil, 0
    usingEyeGaze = false
    reticle:aim(nil, false)
end

local function transferRadial(hud, id, key)
    if not targetLock:transfer(hud, id) then return false end
    radial.target, radial.targetId, radial.waiting, radial.fixation = key, id, true, nil
    clearRadialSelection()
    view = nil
    Native.VRHapticEvent(targetHaptic, hand + 1)
    return true
end

local function cycleTarget(hud, direction)
    local nextId = hud:NetrunnerVRCycleAim(radial.targetId, direction)
    local key = targetKey(nextId)
    if not key or key == radial.target then
        Native.VRHapticEvent(refusedHaptic, hand + 1)
        log("Changement de cible · aucune autre cible piratable de ce côté")
        return
    end
    if not transferRadial(hud, nextId, key) then
        Native.VRHapticEvent(refusedHaptic, hand + 1)
        log("Changement de cible · verrou refusé sur " .. key .. " · cible précédente conservée")
        return
    end
    log(("Cible %s · %s"):format(direction > 0 and "suivante" or "précédente", key))
end

local function eyeSample()
    if not settings.eyeTracking or not readEyeGaze then return nil end
    local ok, sample = pcall(readEyeGaze)
    if ok and sample and sample.w > 0.5 then return sample end
end

local function updateGazeTransfer(hud, elapsed, gripActive)
    if not radial.automatic then return end
    local gaze
    if not gripActive and (radial.stickCooldown or 0) == 0 then
        gaze = eyeSample()
    end
    local _, handDistance
    if gaze and radial.armed then _, handDistance = radialRow(radial) end
    local scale = (settings.wheelScale or 1) * radial.reachScale
    if not gaze or (handDistance and handDistance >= settings.radialDeadZone * radial.reachScale)
        or Wrist.gazeOverWheel(gaze, radial.origin, scale) == true then
        radial.fixation = nil
        return
    end

    local fixation = radial.fixation
    if not fixation or elapsed > 0.10 then
        fixation = { sinceProbe = 0, duration = 0 }
        radial.fixation = fixation
    else
        fixation.sinceProbe = fixation.sinceProbe + elapsed
    end
    local previous = fixation.gaze
    -- Probe at 20 Hz and recheck a saccade on the frame it leaves the previous aim.
    if previous and fixation.sinceProbe < 0.05
        and gaze.x * previous.x + gaze.y * previous.y + gaze.z * previous.z >= 0.99863 then return end

    local id = hud:NetrunnerVRProbeGazeTarget(gaze)
    local key = targetKey(id)
    if key and key ~= radial.target then
        fixation.duration = key == fixation.key and fixation.duration + fixation.sinceProbe or 0
        if fixation.duration >= 0.30 then
            radial.fixation = nil
            if transferRadial(hud, id, key) then
                radial.armed, radial.pointer = false, nil
                log("Cible au regard · " .. key)
            end
            return
        end
    else
        key, fixation.duration = nil, 0
    end
    fixation.gaze, fixation.key, fixation.sinceProbe = gaze, key, 0
end

local function updateAcquisition(scanner, elapsed)
    if not scanner then
        if aimHud or scanSilhouettePlayer then clearAim() end
        return
    end
    aimHud = scanner.hud
    if radial and (not radial.automatic or targetLock.active) then
        usingEyeGaze, aimAge = false, 0
        local lock = targetLock.active
        local point = lock and aimHud:NetrunnerVRLockedAimPoint() or nil
        reticle:aim(point, lock ~= nil, "locked", elapsed, showScanSilhouette(lock and lock.targetId, point))
        return
    end
    local gaze = eyeSample()
    local useGaze = gaze ~= nil
    if useGaze ~= usingEyeGaze then
        usingEyeGaze, aimAge = useGaze, 0
    end
    aimAge = aimAge - elapsed
    local player = Game.GetPlayer()
    local point
    if gaze then
        local ok, result = pcall(function()
            if aimAge <= 0 then
                aimHud:NetrunnerVRRefreshGazeAim(gaze)
                aimAge = 1 / 30
            end
            return player:NetrunnerVRCenterAimPoint(gaze)
        end)
        if ok then
            point = result
        else
            readEyeGaze, usingEyeGaze, aimAge = nil, false, 0
            log("Suivi oculaire indisponible · " .. tostring(result))
        end
    end
    if not point then
        if aimAge <= 0 then
            aimHud:NetrunnerVRRefreshCenterAim()
            aimAge = 0.1
        end
        point = player:NetrunnerVRCenterAimPoint()
    end
    local id = aimHud:NetrunnerVRCenterAimTarget()
    local mode = "free"
    if targetKey(id) then
        mode = aimHud:NetrunnerVRCenterAimHackable() and "target" or "scan"
    end
    reticle:aim(point, false, mode, elapsed, showScanSilhouette(id, point))
end

local function update(elapsed)
    elapsed = elapsed or 0
    pcall(probeScannerRay, elapsed)
    local nextHand = type(Native.VRLeftHanded) == "function" and Native.VRLeftHanded() == true and 1 or 0
    if hand ~= nextHand then
        cancel()
        gripBlocked = true
        hand = nextHand
    end
    local rawHeld = Native.GetVRSharedSlot(gripSlots[hand]) > 0.5
    if hand == 1 and Link then
        local ok, owns = pcall(Link.ownsGrip)
        if ok and owns == true then linkGripHold = true end
    end
    if not rawHeld then
        linkGripHold, gripBlocked = false, false
    end
    local gripInhibited = linkGripHold
    if type(Native.GetVRTwoHandActive) == "function" then
        local ok, twoHand = pcall(Native.GetVRTwoHandActive)
        gripInhibited = gripInhibited or (ok and (twoHand == true or (type(twoHand) == "number" and twoHand > 0)))
    end
    local pressed = rawHeld and not gripWasDown and not gripBlocked and not gripInhibited
    gripWasDown = rawHeld
    if Link and Link.externalActive() then
        if radial then
            cancel()
            Wrist.update(nil, elapsed)
        end
        if aimHud or scanSilhouettePlayer then clearAim() end
        reticle:hide()
        local target = Link.externalDevice()
        if target and not overlayOpen and Native.GetVRSharedSlot(menuModeSlot) == 0
            and not Link.breachDevice() and ExternalWheel.install() then
            ExternalWheel.update(Game.GetPlayer(), target, hand, pressed, elapsed, permanentOrigin, radialRow)
        else
            ExternalWheel.hide()
        end
        return
    end
    ExternalWheel.hide()
    if compactScannerActive() then
        if radial then cancel() end
        if aimHud or scanSilhouettePlayer then clearAim() end
        Wrist.update(nil, elapsed)
        reticle:compact(controller)
        return
    end
    reticle:restoreCompact()
    local scanner = readScanner()
    local chosen, canceledThisFrame
    if not scanner or (radial and radial.automatic and (not settings.permanentWheelAvailable
        or not settings.permanentWheel or gripInhibited or visualFailed or not Wrist.healthy())) then
        if radial then cancel() end
    elseif radial then
        translateRadialOrigin(scanner.player)
        radial.stickCooldown = math.max(0, (radial.stickCooldown or 0) - elapsed)
        if pressed and Native.GetVRSharedSlot(validSlots[hand]) > 0.5 then
            local _, distance = radialRow(radial)
            if distance and distance < settings.radialDeadZone * radial.reachScale then
                if radial.automatic then
                    clearRadialSelection()
                    radial.pointer, radial.armed = nil, false
                else
                    cancel()
                end
                pressed, canceledThisFrame = false, true
                Native.VRHapticEvent(cancelHaptic, hand + 1)
                log("Sélection annulée · clic au centre")
            end
        end
        if radial then
            listenForStick(settings.stickCycleTargets and Wrist.healthy() and not visualFailed and Game.GetPlayer() or nil)
            local wasLocked = targetLock.active
            if wasLocked and not targetLock:validate(false) then
                if radial.automatic then
                    cancel()
                    pressed = false
                else
                    targetLock:stop()
                    clearRadialSelection()
                end
                aimAge = 0
            end
            if stickPlayer then
                local moves = stickPlayer:NetrunnerVRReadRadialStick() or {}
                local gesture = moves[#moves] or stickFallback
                stickFallback = nil
                if gesture then
                    local direction = gesture > 0 and 1 or -1
                    -- The HUD and player listeners can both see the port's button event.
                    if direction ~= radial.stickDirection or gesture == radial.stickGesture or radial.stickCooldown == 0 then
                        radial.stickDirection, radial.stickGesture, radial.stickCooldown = direction, gesture, 0.18
                        radial.fixation = nil
                        cycleTarget(scanner.hud, direction)
                    end
                end
            end
        end
    end

    if scanner and radial and targetLock.active and radial.automatic and not gazeProbeFailed then
        local ok, err = pcall(updateGazeTransfer, scanner.hud, elapsed, rawHeld or canceledThisFrame)
        if not ok then
            gazeProbeFailed, radial.fixation = true, nil
            log("Changement de cible au regard indisponible · " .. tostring(err))
        end
    end
    if not aimFailed then
        local ok, err = pcall(updateAcquisition, scanner, elapsed)
        if not ok then
            aimFailed = true
            pcall(clearAim)
            log("Visée centrée indisponible · " .. tostring(err))
        end
    end
    local sample, reason
    if scanner then sample, reason = readSample() end
    if radial and not radial.automatic and sample and sample.target == radial.target and not targetLock.active then
        if targetLock:start(sample.hud, sample.targetId) then
            clearRadialSelection()
            pressed = false
        end
    end
    local automatic = settings.permanentWheelAvailable and settings.permanentWheel and not gripInhibited and not canceledThisFrame
    if (pressed or automatic) and not radial and sample and not visualFailed and Wrist.healthy() then
        openWheel(sample, automatic)
        if radial and settings.stickCycleTargets then listenForStick(Game.GetPlayer()) end
        pressed = false
    end
    local listBroken = not sample and type(reason) == "string" and (reason:find("ligne", 1, true)
        or reason:find("indice natif", 1, true) or reason:find("liste native", 1, true))
    listFailAge = listBroken and listFailAge + elapsed or 0
    if listFailAge >= 1.5 and not listFailLogged then
        listFailLogged = true
        log("Liste native rendue · " .. reason)
    elseif listFailAge == 0 then
        listFailLogged = false
    end
    if rawHeld then
        local status = sample and (radial and "suivi du radial" or "cible et liste prêtes") or reason
        if status and status ~= lastGripStatus then log("Grip · " .. status) end
        lastGripStatus = status
    else
        lastGripStatus = nil
    end
    if radial then
        if sample and sample.target == radial.target and targetLock.active and not gripInhibited then
            chosen = chooseRadial(pressed, sample)
        else
            clearRadialSelection()
            sample = nil
        end
    else
        sample = nil
    end
    if not visualFailed then
        local ok, err = pcall(updateVisuals, sample, elapsed)
        if not ok then
            visualFailed = true
            listenForStick(nil)
            pcall(Wrist.shutdown)
            pcall(clearScanSilhouette)
            pcall(function() reticle:hide() end)
            log("Affichage VR désactivé · " .. tostring(err))
        elseif chosen and radial and radial.shown and sample then
            send(sample, chosen)
        end
    end
end

-- In-game options (settings.reds, through Mod Settings), read once a second. Without Mod Settings the call
-- fails and settings.lua stays as it is.
local modSettingsWait, modSettingsState = 0, nil
local WHEEL_SCALES = { [0] = 0.6, [1] = 0.65, [2] = 1.0 }
local function refreshModSettings(elapsed)
    modSettingsWait = modSettingsWait - (elapsed or 0)
    if modSettingsWait > 0 then return end
    modSettingsWait = 1
    local player = Game.GetPlayer()
    if not live(player) then return end
    Locale.refresh(player)
    local ok, values = pcall(function() return player:NetrunnerVRModSettings() end)
    if not ok or type(values) ~= "table" or #values < 5 then
        if modSettingsState == nil and not ok then
            modSettingsState = "absent"
            log("Réglages · Mod Settings absent, settings.lua appliqué")
        end
        return
    end
    settings.wheelAnchor = values[2] == 1 and "wrist" or "floating"
    settings.wheelScale = WHEEL_SCALES[values[3]] or WHEEL_SCALES[1]
    settings.stickCycleTargets = values[4] == 1
    if values[6] ~= nil then settings.permanentWheel = settings.permanentWheelAvailable and values[6] == 1 end
    if values[7] ~= nil then settings.freezeWorld = values[7] == 1 end
    if values[8] ~= nil and permanentDrop[values[8]] and values[8] ~= settings.permanentWheelHeight then
        settings.permanentWheelHeight = values[8]
        if radial and radial.automatic then cancel() end
    end
    if values[10] ~= nil then settings.personalLinkHandoff = values[10] == 1 end
    if values[11] ~= nil then settings.eyeTracking = values[11] == 1 end
    if values[12] ~= nil then settings.classicCompact = values[12] == 1 end
    local state = table.concat(values, ",", 1, math.min(12, #values))
    if state ~= modSettingsState then
        modSettingsState = state
        log(("Réglages · ouverture %s · taille %.2f · stick %s · roue automatique %s · monde figé %s"
            .. " · relais Personal Link %s · suivi oculaire %s · scanner compact %s"):format(
            settings.wheelAnchor, settings.wheelScale, tostring(settings.stickCycleTargets),
            tostring(settings.permanentWheel), tostring(settings.freezeWorld), tostring(settings.personalLinkHandoff),
            tostring(settings.eyeTracking), tostring(settings.classicCompact)))
    end
end

registerForEvent("onInit", function()
    local missing = Native.missing({ "GetVRSharedSlot", "VRHandRawWorld", "VRHandRawRot", "VRHapticEvent" })
    if #missing > 0 then
        log("Fonctions Cyberpunk VR indisponibles · " .. table.concat(missing, ", "))
        return
    end
    readEyeGaze = Native.NetrunnerVREyeGaze
    focusMode = EnumInt(Enum.new("ActiveMode", "FOCUS"))
    stickPressedType = EnumInt(Enum.new("gameinputActionType", "BUTTON_PRESSED"))
    stickReleasedType = EnumInt(Enum.new("gameinputActionType", "BUTTON_RELEASED"))
    -- The radial handles its own stick and upload. The old list must not page or send during a target switch.
    conflictingActions = {
        CName.new("UI_MoveUp"),
        CName.new("UI_MoveDown"),
        CName.new("UI_MoveAxis"),
        CName.new("UI_ApplyAndClose"),
    }
    ObserveAfter(controllerClass, "OnQuickhackStarted", function(self, event)
        controller = self
        if event.shouldReveal ~= lastPanelReveal then
            lastPanelReveal = event.shouldReveal
            log("Événement du panneau de quickhacks · " .. (lastPanelReveal and "ouverture" or "fermeture"))
        end
    end)
    ObserveAfter(controllerClass, "OnUninitialize", function(self)
        if controller == self then controller = nil end
    end)
    Override(controllerClass, "OnAction", function(_, action, consumer, wrapped)
        if not disabled and not visualFailed and radial and Wrist.healthy() and not linkConnected()
            and not compactScannerActive() then
            local name = ListenerAction.GetName(action)
            for i, conflict in ipairs(conflictingActions) do
                if name == conflict then
                    if i <= 2 and settings.stickCycleTargets then
                        if type(ListenerAction.GetType) == "function" then
                            local kind = EnumInt(ListenerAction.GetType(action))
                            local direction = i == 1 and -2 or 2
                            if kind == stickPressedType then
                                stickPress, stickFallback = direction, direction
                            elseif kind == stickReleasedType then
                                if stickPress ~= direction then stickFallback = direction end
                                if stickPress == direction then stickPress = nil end
                            end
                        end
                        return false -- Leave the port's directions for the independent player listener.
                    end
                    ListenerActionConsumer.Consume(consumer)
                    return true
                end
            end
        end
        return wrapped(action, consumer)
    end)
    runtimeReady, disabled = true, false
    log(settings.uploadOnPress and "Netrunner VR · roue radiale · envoi au clic"
        or "Netrunner VR · roue radiale · envois simulés")
    if Breach and Link then
        local ok, ready = pcall(Breach.install, Link.disconnectBreach)
        if ok and ready then
            log("Mini-jeu · surface physique et grille native disponibles")
        else
            log("Mini-jeu · interface du jeu disponible · " .. tostring(ready))
            Breach = nil
        end
    end
end)

registerForEvent("onUpdate", function(elapsed)
    if not runtimeReady then return end
    pcall(refreshModSettings, elapsed)
    if DeviceView then
        local ok, err = pcall(DeviceView.update, elapsed)
        if not ok then
            DeviceView.clear()
            DeviceView = nil
            log("Masquage de l’appareil contrôlé indisponible · " .. tostring(err))
        end
    end
    if Link then
        local ok, err = pcall(Link.update, elapsed, overlayOpen)
        if not ok then
            log("Lien personnel arrêté · " .. tostring(err))
            pcall(Link.shutdown)
            Link = nil
        end
    end
    if Breach then
        if overlayOpen or not Link then
            Breach.shutdown(Link and Link.breachDevice(), overlayOpen and "overlay de réglages ouvert" or "lien indisponible",
                Link and Link.externalDevice() ~= nil)
        else
            Breach.update(Game.GetPlayer(), elapsed, Link.breachDevice(), Link.breachPhase(), settings.freezeWorld)
        end
    end
    if HackIndicator then
        local ok, err = pcall(HackIndicator.update, Game.GetPlayer(),
            not overlayOpen and Native.GetVRSharedSlot(menuModeSlot) == 0, elapsed)
        if not ok then
            log("Indicateur de hack indisponible · " .. tostring(err))
            pcall(HackIndicator.shutdown, Game.GetPlayer())
            HackIndicator = nil
        end
    end
    if disabled then return end
    local ok, err = pcall(update, elapsed)
    if not ok then
        disabled = true
        pcall(cancel)
        pcall(clearAim)
        pcall(ExternalWheel.hide)
        pcall(Wrist.shutdown)
        pcall(function() reticle:hide() end)
        pcall(hideTargetDetails)
        log("Prototype désactivé · " .. tostring(err))
        return
    end
    if not detailsFailed then
        ok, err = pcall(updateTargetDetails, elapsed)
        if not ok then
            detailsFailed = true
            pcall(hideTargetDetails)
            log("Fiche de cible indisponible · " .. tostring(err))
        end
    end
end)

registerForEvent("onOverlayOpen", function() overlayOpen = true end)
registerForEvent("onOverlayClose", function() overlayOpen = false end)
registerForEvent("onShutdown", function()
    if not runtimeReady then return end
    if DeviceView then DeviceView.clear() end
    pcall(cancel)
    pcall(clearAim)
    pcall(ExternalWheel.hide)
    pcall(reticle.shutdown, reticle)
    pcall(Wrist.shutdown)
    pcall(function() reticle:hide() end)
    pcall(hideTargetDetails)
    pcall(TargetDetails.shutdown)
    if HackIndicator then pcall(HackIndicator.shutdown, Game.GetPlayer()) end
    if Breach then pcall(Breach.shutdown, Link and Link.breachDevice()) end
    if Link then pcall(Link.shutdown) end
end)
