local Native = require("vr_api")
-- The physical personal link. The right hand takes the game's plug out of the left wrist (grip near the
-- port), the cable follows from the wrist to the hand, and the plug pushed into a physical socket
-- asks the device for its native link action. The game then runs the connection and the
-- mini-game; the plug stays in the socket until the right hand takes it back to the wrist. Letting go
-- anywhere else reels it in.
--
-- Entry points: Link.update(elapsed, overlayOpen) every frame, Link.ownsGrip() while the right grip is
-- the link's, Link.shutdown() when the mod stops.
local V = require("personal_link_math")
local Cable = require("personal_link_cable")
local Hud = require("personal_link_hud")
local Grip = require("personal_link_grip")
local Compat = require("personal_link_compat")
local settings = require("settings")

local Link = {}

local LEFT, RIGHT = 0, 1
local RIGHT_GRIP_SLOT, WEAPON_SLOT, MENU_SLOT = 49, 144, 81
local PICKUP_RADIUS, STOW_RADIUS = 0.16, 0.10
local REGRAB_RADIUS, WRIST_INSET = 0.16, 0.075
local WITHDRAW_TRAVEL, WITHDRAW_RETREAT, WITHDRAW_GRACE = 0.018, 0.012, 0.15
-- A grip closed a moment before the hand reaches the wrist still takes the plug.
local PRESS_GRACE, DIAGNOSTIC_EVERY = 0.4, 1.0
-- HeldBody fades out the other object's fingers for 180 ms after it is released.
local PROP_RELEASE_SETTLE = 0.24
local INSERT_RADIUS, INSERT_DWELL, RETRY_DISTANCE = 0.10, 0.06, 0.16
local GUIDE_RADIUS, MAGNET_RADIUS, SWITCH_MARGIN = 0.85, 0.18, 0.045
local GRAB_TIME, SNAP_TIME, REEL_TIME = 0.12, 0.08, 0.22
local QUERY_EVERY, QUERY_RANGE, STATUS_EVERY = 0.12, 2.8, 0.1
local NATIVE_WAIT, LEAVE_DISTANCE = 3.0, 3.0
local LEAVE_MARGIN, LEAVE_GRACE, DISCONNECT_EVERY = 0.30, 0.16, 0.4
local HAPTIC_MIN_SPEED, HAPTIC_DISPLACEMENT = 0.065, 0.006
local HAPTIC_INTERVAL, HAPTIC_DURATION_MS = 0.064, 80

local s

local function reset(keepTime)
    s = { phase = "parked", t = keepTime or 0, gripWas = true, sockets = {}, queryAge = QUERY_EVERY }
end
reset()

local function log(message) spdlog.info("Lien personnel · " .. message) end
local function live(object) return object ~= nil and IsDefined(object) end

local function pulse(kind)
    if type(Native.VRHapticEvent) ~= "function" then return false end
    return pcall(Native.VRHapticEvent, kind, 1)
end

local SOUNDS = {
    pickup = "w_cyb_personal_link_disconnect",
    contact = "cmn_generic_work_tap_button",
    connected = "ui_terminal_positive",
    reel = "w_cyb_personal_link_disconnect",
}

local function sound(key, entity)
    return pcall(function()
        local audio = Game.GetAudioSystem()
        if not live(audio) or not live(entity) then error("source audio indisponible") end
        audio:Play(CName.new(SOUNDS[key]), entity:GetEntityID(), CName.new(""))
    end)
end

local function cableVibration(speed)
    if s.t < (s.motionHapticAt or 0) then return false end
    s.motionHapticAt = s.t + HAPTIC_INTERVAL
    local ok, backend
    if type(Native.SetVRHapticPulse) == "function" then
        local strength = 0.46 + 0.32 * V.clamp((speed - HAPTIC_MIN_SPEED) / 0.55, 0, 1)
        ok = pcall(Native.SetVRHapticPulse, LEFT, strength, HAPTIC_DURATION_MS)
        if ok then backend = "impulsion" end
    end
    if not ok and pulse(20) then backend = "événement" end
    if s.motionHapticBackend ~= (backend or false) then
        s.motionHapticBackend = backend or false
        log(backend and ("haptique mouvement · " .. backend .. " main gauche") or "haptique mouvement indisponible")
    end
    return backend ~= nil
end

local function cableMotionHaptics(plug, port, elapsed)
    local chord = V.sub(plug.p, port)
    local previous = s.hapticPrevious
    s.hapticPrevious = chord
    -- Relative motion excludes body travel. Net travel rejects small tracking oscillations.
    if not previous or elapsed <= 0 or elapsed > 0.12 or V.dist(chord, previous) < elapsed * HAPTIC_MIN_SPEED then
        s.hapticChord, s.hapticChordAt = chord, s.t
        return
    end
    local distance = V.dist(chord, s.hapticChord)
    local speed = distance / math.max(elapsed, s.t - s.hapticChordAt)
    if distance >= HAPTIC_DISPLACEMENT and speed >= HAPTIC_MIN_SPEED and cableVibration(speed) then
        s.hapticChord, s.hapticChordAt = chord, s.t
    end
end

-- Stop the vanilla deployment cue if a fallback connection plays it after a VR insertion.
local personalLinkSlot
local function quietNativeDeploy(player)
    if not s.quietUntil or s.t >= s.quietUntil or s.t < s.quietAt then return end
    s.quietAt = s.t + 0.05
    pcall(function()
        local audio = Game.GetAudioSystem()
        local cue = CName.new("w_cyb_personal_link_connect")
        audio:Stop(cue, player:GetEntityID())
        local transactions = Game.GetTransactionSystem()
        if live(transactions) then
            personalLinkSlot = personalLinkSlot or TweakDBID.new("AttachmentSlots.PersonalLink")
            local item = transactions:GetItemInSlot(player, personalLinkSlot)
            if live(item) then audio:Stop(cue, item:GetEntityID()) end
        end
    end)
end

local function vec(v) return { v.x, v.y, v.z } end

local function distanceToSocket(player, socket)
    local p = player:GetWorldPosition()
    return V.dist(vec(p), socket.p)
end

local function headDistanceToSocket(socket)
    if type(Native.VRViewWorldPos) ~= "function" then return end
    local head = Native.VRViewWorldPos()
    if head and head.w > 0.5 then return V.dist(vec(head), socket.p) end
end

local function rawHand(side)
    local ok, raw = pcall(Native.VRHandRawWorld, side)
    if ok and raw and raw.w > 0.5 then return vec(raw) end
end

local function palm(rightHand) return Cable.palm(rightHand, RIGHT) end

local function holdingProp()
    if type(GetMod) ~= "function" then return false end
    local port = GetMod("CyberpunkVRPort_HandCollision")
    if type(port) ~= "table" or type(port.graspState) ~= "function" then return false end
    local ok, state = pcall(port.graspState, RIGHT)
    return ok and type(state) == "table" and state.held == true
end

local function holding()
    -- The cable's finger layer itself registers as held in the port.
    if Grip.ownsPose() or type(Native.VRHandHolds) ~= "function" then return false end
    local ok, holds = pcall(Native.VRHandHolds, RIGHT)
    return ok and holds == true
end

-- Whether the player may handle the plug now, and why not.
local function context(player, overlayOpen)
    if overlayOpen then return false, "overlay" end
    if Native.GetVRSharedSlot(MENU_SLOT) ~= 0 then return false, "menu VR" end
    if player:IsDead() then return false, "mort" end
    local defs = Game.GetAllBlackboardDefs()
    local menu = Game.GetBlackboardSystem():Get(defs.UI_System)
    local psm = player:GetPlayerStateMachineBlackboard()
    if not live(menu) or not live(psm) then return false, "tableaux absents" end
    if menu:GetBool(defs.UI_System.IsInMenu) then return false, "menu" end
    local vision = psm:GetInt(defs.PlayerStateMachine.Vision)
    if vision ~= 0 and vision ~= 1 then return false, "vision " .. tostring(vision) end
    if psm:GetBool(defs.PlayerStateMachine.Carrying) then return false, "porte un corps" end
    return true, "ok"
end

-- Seed the pinch ahead of the palm, with the plug pointing along the right fingers (-X).
local PINCH = V.t({ -0.059, -0.007, 0.018 }, { 0, 0, 1, 0 })

local function device()
    return s.deviceId and Game.FindEntityByID(s.deviceId) or nil
end

local function enter(phase, from)
    s.phase, s.phaseTime, s.from = phase, 0, from
end

local function release(reason)
    Grip.clear()
    Hud.hide()
    Cable.remove()
    s.plug, s.socket, s.deviceId, s.shownAt, s.reported = nil, nil, nil, nil, nil
    s.visiblePlug = nil
    s.guideKey, s.contact, s.inCapture = nil, 0, false
    s.probedDevice, s.probeAt = nil, nil
    s.hapticPrevious, s.hapticChord, s.hapticChordAt = nil, nil, nil
    s.motionHapticAt, s.motionHapticBackend, s.taut, s.reelSound = nil, nil, false, nil
    s.quietUntil, s.quietAt = nil, nil
    s.pickupAudio, s.contactAudio, s.confirmAudio = nil, nil, nil
    s.linkStartDistance, s.linkStartHead, s.leaveAge, s.detachAt = nil, nil, nil, nil
    s.breachAbortAt = nil
    s.withdrawOrigin, s.withdrawReady = nil, nil
    s.withdrawCarried, s.withdrawGripUntil, s.withdrawTrackingUntil = nil, nil, nil
    s.ownsGrip, s.pressedAt = false, nil
    enter("parked")
    if reason then log(reason) end
end

local function reel(reason)
    if s.phase == "parked" or s.phase == "retracting" then return end
    Grip.clear()
    s.withdrawCarried = nil
    enter("retracting", s.visiblePlug or s.plug)
    if reason then log(reason) end
end

local function applySocketPose(socket, device, pose)
    socket.p = vec(pose[1])
    socket.q = { pose[2].x, pose[2].y, pose[2].z, pose[2].w }
    local ok, visual = pcall(function() return device:NetrunnerVRLinkVisualSocket() end)
    if ok and visual and visual[2] then
        local q = visual[2]
        socket.visual = V.t(vec(visual[1]), { q.x, q.y, q.z, q.w })
    else
        socket.visual = nil
    end
    socket.face = Cable.socketFace(socket)
    return socket
end

local function querySockets(player, elapsed)
    s.queryAge = s.queryAge + elapsed
    if s.queryAge < QUERY_EVERY then return end
    s.queryAge = 0
    local list = {}
    local external = settings.personalLinkHandoff and Compat.prepareBreach()
    local ok, devices = pcall(function() return player:NetrunnerVRLinkDevices(QUERY_RANGE) end)
    for _, d in ipairs(ok and devices or {}) do
        local pose = d:NetrunnerVRLinkSocket()
        if pose and pose[2] then
            list[#list + 1] = applySocketPose({ id = d:GetEntityID() }, d, pose)
        elseif external then
            pose = d:NetrunnerVRLinkExternalSocket()
            if pose and pose[2] and Compat.canJack(d) then
                list[#list + 1] = applySocketPose({ id = d:GetEntityID(), external = true }, d, pose)
            end
        end
    end
    s.sockets = list
    if s.t >= (s.probeAt or 0) then
        s.probeAt = s.t + DIAGNOSTIC_EVERY
        local logged, message = pcall(function() return player:NetrunnerVRLinkLookedDevice(QUERY_RANGE) end)
        if logged and message and message ~= "" and message ~= s.probedDevice then
            s.probedDevice = message
            log("appareil visé · " .. message)
        end
    end
end

local function guideSocket(tip, port)
    local best, bestDistance = nil, GUIDE_RADIUS
    local previous, previousDistance
    local eligible, eligibleDistance = nil, INSERT_RADIUS
    for _, socket in ipairs(s.sockets) do
        local distance = V.dist(tip, socket.face)
        local key = tostring(socket.id.hash)
        if s.refused and s.refused.key == key and distance > RETRY_DISTANCE then s.refused = nil end
        if key == s.guideKey then previous, previousDistance = socket, distance end
        if distance < bestDistance then best, bestDistance = socket, distance end
        if distance < eligibleDistance and (not s.refused or s.refused.key ~= key)
            and V.dist(Cable.socketFrame(socket).p, port) <= Cable.maxLength then
            eligible, eligibleDistance = socket, distance
        end
    end
    if eligible then best, bestDistance = eligible, eligibleDistance end
    if best and previous and previousDistance < GUIDE_RADIUS and previousDistance <= bestDistance + SWITCH_MARGIN
        and (not eligible or (previousDistance < INSERT_RADIUS
            and (not s.refused or s.refused.key ~= s.guideKey)
            and V.dist(Cable.socketFrame(previous).p, port) <= Cable.maxLength)) then
        best, bestDistance = previous, previousDistance
    end
    return best, bestDistance
end

local function updateGuide(port, elapsed)
    local tip = V.tpoint(s.plug, Cable.PLUG_TIP)
    local best, bestDistance = guideSocket(tip, port)
    local key = best and tostring(best.id.hash)
    if key ~= s.guideKey then
        s.guideKey, s.contact, s.inCapture = key, 0, false
    end
    local refused = s.refused and s.refused.key == key
    local seated = best and Cable.socketFrame(best)
    local reachable = seated and V.dist(seated.p, port) <= Cable.maxLength
    local capture = reachable and bestDistance < INSERT_RADIUS and not refused
    local visible = s.plug
    if reachable and bestDistance < MAGNET_RADIUS and not refused then
        local blend = 0.78 * V.smooth(1 - bestDistance / MAGNET_RADIUS)
        visible = V.tlerp(s.plug, seated, blend)
    end
    if capture and not s.inCapture then pulse(21) end
    s.inCapture = capture
    s.contact = capture and ((s.contact or 0) + elapsed) or 0
    if not capture or s.contact < INSERT_DWELL then
        return visible, best, (refused or not reachable) and "refused" or (capture and "magnet" or "approach")
    end
    return visible, best, "magnet", { tip = tip, distance = bestDistance, key = key }
end

local function tryInsert(player, visible, best, approach)
    s.contact = 0
    if Compat.busy() then
        s.compatBusy = true
        release("Personal Link Cable utilise déjà le lien")
        return nil
    end
    local tip = approach.tip
    local target = Game.FindEntityByID(best.id)
    if best.external then
        local pose = settings.personalLinkHandoff and live(target) and target:NetrunnerVRLinkExternalSocket()
        if pose and pose[2] and V.dist(tip, applySocketPose(best, target, pose).face) <= INSERT_RADIUS
            and player:NetrunnerVRReserveExternalBreach(best.id) then
            if Compat.jack(target) then
                s.externalDevice, s.compatBusy = best.id, true
                s.compatAt = s.t + STATUS_EVERY
                release("fiche transmise à Personal Link Cable")
                return nil
            end
            player:NetrunnerVRClearExternalBreach(best.id)
        end
        s.refused = { key = approach.key }
        return "refused"
    end
    local result = live(target) and target:NetrunnerVRLinkInsert(player, Vector4.new(tip[1], tip[2], tip[3], 1)) or -1
    if result == 1 then s.deviceId = best.id end
    local plugAxis = V.qrot(s.plug.q, { 1, 0, 0 })
    local socketAxis = V.qrot(best.visual and best.visual.q or best.q, { 0, 0, -1 })
    log(("insertion %s · écart %.1f cm · axes %.2f · repère %s %.3f,%.3f,%.3f"):format(
        result == 1 and "acceptée" or ("refusée (" .. tostring(result) .. ")"), approach.distance * 100,
        V.dot(plugAxis, socketAxis), best.visual and "maillage" or "animation", best.face[1], best.face[2], best.face[3]))
    if result == 1 then
        s.socket, s.pending, s.statusAge, s.connected = best, 0, 0, false
        s.linkStartDistance = distanceToSocket(player, best)
        s.linkStartHead = headDistanceToSocket(best)
        s.contactAudio, s.confirmAudio = true, nil
        s.quietUntil, s.quietAt = s.t + 1.6, s.t
        quietNativeDeploy(player)
        Grip.clear()
        enter("inserting", visible)
        pulse(20)
        return "connected"
    else
        s.refused = { key = approach.key }
        return "refused"
    end
end

local function nativeStatus(player)
    local ok, status = pcall(function() return player:NetrunnerVRLinkOwnedStatus(s.deviceId) end)
    if ok and type(status) == "number" and status >= 0 then return status end
    local target = device()
    return live(target) and target:NetrunnerVRLinkStatus() or -1
end

-- The native link once the plug is in: connecting, connected, then disconnected by the game.
local function followNative(player, elapsed)
    s.statusAge = (s.statusAge or 0) + elapsed
    s.pending = (s.pending or 0) + elapsed
    if s.statusAge < STATUS_EVERY then return end
    s.statusAge = 0
    local status = nativeStatus(player)
    if status < 0 then
        reel("prise disparue, fiche rappelée")
    elseif status > 0 then
        if not s.connected then log("connexion native en cours") end
        if status == 2 and s.confirmAudio == nil then s.confirmAudio = true end
        s.connected = true
        if s.phase == "inserted" then enter("connected") end
    elseif s.connected or s.pending > NATIVE_WAIT then
        pcall(function() player:NetrunnerVRLinkReleaseDevice(s.deviceId) end)
        enter("returning")
        log(s.connected and "déconnexion native, fiche à reprendre dans la prise" or "le jeu n'a pas ouvert la connexion")
    end
end

local function refreshSocket()
    local target = device()
    if not live(target) then return end
    local ok, pose = pcall(function() return target:NetrunnerVRLinkHeldSocket() end)
    if ok and pose and pose[2] then applySocketPose(s.socket, target, pose) end
end

local function startDeparture(reason)
    Grip.clear()
    Hud.hide()
    Cable.remove()
    s.ownsGrip, s.withdrawOrigin, s.withdrawReady = false, nil, nil
    enter("disconnecting")
    log(reason)
end

local function disconnectIfLeaving(player, left, elapsed)
    local distance = distanceToSocket(player, s.socket)
    local head = headDistanceToSocket(s.socket)
    local wearerMoved = distance > s.linkStartDistance + LEAVE_MARGIN
        or (head and s.linkStartHead and head > s.linkStartHead + LEAVE_MARGIN)
    -- Arm reach alone is not a walk-away. Include room-scale translation when V's root is pinned.
    local tooFar = distance > LEAVE_DISTANCE or (head and head > LEAVE_DISTANCE)
        or (left and wearerMoved and V.dist(Cable.socketFrame(s.socket).p, Cable.port(left)) > Cable.maxLength)
    s.leaveAge = tooFar and (s.leaveAge or 0) + elapsed or 0
    if s.leaveAge < LEAVE_GRACE then return end
    startDeparture("trop loin de la prise, déconnexion native demandée")
end

local function followDeparture(player, elapsed)
    s.pending = (s.pending or 0) + elapsed
    local status = nativeStatus(player)
    if status == 1 or status == 2 then
        s.connected = true
        if s.breachAbortAt and s.t >= s.breachAbortAt then
            s.breachAbortAt = nil
            local ok, queued = pcall(function() return player:NetrunnerVRLinkAbortBreach(s.deviceId) end)
            if ok and queued then s.detachAt = s.t + 0.6 end
        end
        if s.t >= (s.detachAt or 0) then
            s.detachAt = s.t + DISCONNECT_EVERY
            pcall(function() player:NetrunnerVRLinkDisconnect(s.deviceId) end)
        end
    elseif status == 3 then
        s.connected = true
    elseif (status == 0 and (s.connected or s.phase == "settling")) or s.pending >= NATIVE_WAIT then
        pcall(function() player:NetrunnerVRLinkReleaseDevice(s.deviceId) end)
        if status == 0 and s.phase == "settling" then
            s.breachAbortAt, s.detachAt = nil, nil
            enter("returning")
            log("session native fermée, fiche à retirer de la prise")
            return
        end
        pulse(22)
        release("prise libérée, fiche disponible au poignet")
    end
end

local function take(from, player, rightHand)
    local seeded = V.tmul(rightHand, PINCH)
    if Grip.start(player, seeded) and Grip.ownsPose() then
        log("pince index–pouce calculée")
    else
        log("pince index–pouce de secours")
    end
    s.refused, s.guideKey, s.contact, s.inCapture = nil, nil, 0, false
    s.hapticPrevious, s.taut = nil, false
    enter("grabbing", from)
    pulse(20)
end

local function housingDistance(point, toPlug)
    local localPoint = V.tpoint(toPlug, point)
    local housing = { V.clamp(localPoint[1], -0.024, 0.005), 0, 0 }
    return V.dist(localPoint, housing)
end

local function plugContact(rightHand, rawRight, plug)
    local shownPalm = palm(rightHand)
    local pinchOffset = V.sub(V.tpoint(rightHand, PINCH.p), shownPalm)
    -- This uses the port's view-to-skeleton transform, which is also used by hand collisions.
    if type(Native.VRPalmWorldPos) == "function" then
        local ok, shown = pcall(Native.VRPalmWorldPos, RIGHT)
        if ok and shown and shown.w > 0.5 then
            shownPalm = vec(shown)
        end
    end
    local toPlug = V.tinv(plug)
    local gap = math.min(housingDistance(shownPalm, toPlug),
        housingDistance(V.add(shownPalm, pinchOffset), toPlug))
    -- The estimated pinch may cross the plane even when the controller can reach the housing from the side.
    local wristDepth = rawRight and V.tpoint(toPlug, rawRight)[1] - Cable.PLUG_TIP[1]
    return gap, wristDepth
end

local function pullPlug(rawRight, head, ready, grip, rawGrip, pressed, nearPlug, trackingGrace)
    if not ready or not grip then
        if s.withdrawOrigin then
            if grip and trackingGrace then return false end
            s.ownsGrip, s.withdrawOrigin = false, nil
        end
        return false
    end
    if not s.withdrawOrigin then
        if not pressed or not nearPlug then return false end
        s.pressedAt = nil
        local toward = head and V.sub(head, s.plug.p)
        s.withdrawOrigin = {
            hand = rawRight, housing = s.plug.p,
            toward = toward and V.len(toward) > 0.16 and V.norm(toward) or nil,
            outward = V.qrot(s.plug.q, { -1, 0, 0 }),
        }
        s.withdrawGripUntil, s.withdrawTrackingUntil = s.t + WITHDRAW_GRACE, s.t + WITHDRAW_GRACE
        local haptic = Native.SetVRHapticPulse
        local pulsed = haptic and pcall(haptic, RIGHT, 0.42, 48)
        if not pulsed and Native.VRHapticEvent then pcall(Native.VRHapticEvent, 20, RIGHT + 1) end
        log("fiche saisie dans la prise, tirer pour la retirer")
    end
    s.ownsGrip = true
    if not rawGrip then return false end
    -- Use the tracked controller, even if the visible hand is blocked by the terminal.
    -- Keep the grasp's original frame so a moving socket can't supply the pull.
    local origin = s.withdrawOrigin
    local travel = V.sub(rawRight, origin.hand)
    local travelOut = V.dot(travel, origin.outward)
    local travelBack = origin.toward and V.dot(travel, origin.toward) or 0
    if travelOut >= WITHDRAW_TRAVEL then return true end
    return travelBack >= WITHDRAW_TRAVEL
        and V.dist(rawRight, origin.housing) - V.dist(origin.hand, origin.housing) >= WITHDRAW_RETREAT
end

local function update(elapsed, overlayOpen)
    s.t = s.t + elapsed
    Cable.spawnTick(elapsed)
    local player = Game.GetPlayer()
    if not live(player) then
        if s.phase ~= "parked" then release() end
        s.playerKey = nil
        return
    end
    local key = tostring(player:GetEntityID().hash)
    if key ~= s.playerKey then
        if s.phase ~= "parked" then release() end
        local t = s.t
        reset(t)
        s.playerKey = key
    end
    if not s.deviceId and s.t >= (s.compatAt or 0) then
        s.compatAt = s.t + STATUS_EVERY
        s.compatBusy = Compat.busy()
        if not s.compatBusy and s.externalDevice then
            player:NetrunnerVRClearExternalBreach(s.externalDevice)
            s.externalDevice, s.externalBreachEnding = nil, nil
        end
    end
    if s.externalBreachEnding and s.t >= s.externalBreachEnding then
        Compat.abortBreach(s.externalDevice)
        s.externalBreachEnding = nil
    end
    if not s.deviceId and s.compatBusy then
        if s.phase ~= "parked" then release("Personal Link Cable utilise déjà le lien") end
        s.pressedAt = nil
        s.gripWas = Native.GetVRSharedSlot(RIGHT_GRIP_SLOT) > 0.5
        return
    end

    local inContext, why = context(player, overlayOpen)
    local leftHand, rightHand = Cable.hand(player, LEFT), Cable.hand(player, RIGHT)
    local rawLeft, rawRight = rawHand(LEFT), rawHand(RIGHT)
    local hands = leftHand ~= nil and rightHand ~= nil and rawLeft ~= nil and rawRight ~= nil
    -- The wrist the cable leaves from: the last one seen while tracking drops out for a moment.
    if leftHand then s.lastLeft = leftHand end
    local left = leftHand or s.lastLeft
    local rawGrip = Native.GetVRSharedSlot(RIGHT_GRIP_SLOT) > 0.5
    local withdrawHeld = s.withdrawOrigin or s.withdrawCarried
    if withdrawHeld and rawGrip then s.withdrawGripUntil = s.t + WITHDRAW_GRACE end
    if withdrawHeld and hands then s.withdrawTrackingUntil = s.t + WITHDRAW_GRACE end
    local grip = rawGrip or (withdrawHeld and s.t < (s.withdrawGripUntil or 0)) or false
    local trackingGrace = withdrawHeld and s.t < (s.withdrawTrackingUntil or 0)
    local prop = holdingProp()
    if prop then s.propReleasedAt = s.t + PROP_RELEASE_SETTLE end
    if inContext and rawGrip and not s.gripWas and not withdrawHeld then s.pressedAt = s.t end
    if prop then s.pressedAt = nil end
    local handOccupied = prop or holding()
    local handFree = not handOccupied and s.t >= (s.propReleasedAt or 0) and Native.GetVRSharedSlot(WEAPON_SLOT) <= 0.5
    local pressed = grip and s.pressedAt ~= nil and s.t - s.pressedAt <= PRESS_GRACE
    s.gripWas = rawGrip
    if not grip then s.ownsGrip, s.pressedAt = false, nil end

    if s.phase == "inserting" or s.phase == "inserted" or s.phase == "connected"
            or s.phase == "settling" or s.phase == "returning" then
        refreshSocket()
        disconnectIfLeaving(player, left, elapsed)
    end
    if s.phase == "disconnecting" then
        followDeparture(player, elapsed)
        return
    end

    local withdrawing = s.phase == "settling" or s.phase == "returning"
    local canWithdraw = inContext and rightHand ~= nil and rawRight ~= nil and handFree
    local grabDistance, wristDepth, head, inFront
    if withdrawing then
        s.plug = Cable.socketFrame(s.socket)
        if rightHand then grabDistance, wristDepth = plugContact(rightHand, rawRight, s.plug) end
        local view = type(Native.VRViewWorldPos) == "function" and Native.VRViewWorldPos()
        head = view and view.w > 0.5 and vec(view) or nil
        if wristDepth and wristDepth > WRIST_INSET and head then
            -- From the side, the cabinet's authored normal can read a visible wrist as inside it.
            local towardPlayer = V.norm(V.sub(head, s.plug.p))
            inFront = V.dot(V.sub(rawRight, s.plug.p), towardPlayer) >= 0
        end
    end
    local nearPlug = grabDistance and grabDistance <= REGRAB_RADIUS and wristDepth
        and (wristDepth <= WRIST_INSET or inFront)

    -- One line a second while the right grip is closed: why the plug is or is not taken.
    if grip and s.t >= (s.diagnosticAt or 0) then
        s.diagnosticAt = s.t + DIAGNOSTIC_EVERY
        local gap = left and rightHand and V.dist(palm(rightHand), Cable.restPlug(left).p)
        local apart = leftHand and rightHand and V.dist(leftHand.p, rightHand.p)
        local target = withdrawing and "pince–fiche en prise" or "paume–fiche au poignet"
        if withdrawing then
            gap = grabDistance
            target = ("%s (poignet/plan %s)"):format(target,
                wristDepth and ("%+.1f cm"):format(wristDepth * 100) or "?")
        end
        log(("diagnostic grip droit · phase %s · %s %s · poignets %s · rayon %.0f cm · pression récente %s"
            .. " · main tenant un objet %s · arme %.2f · contexte %s · suivi %s/%s · mains %s/%s · copie %s"):format(
            s.phase, target, gap and ("%.1f cm"):format(gap * 100) or "?", apart and ("%.1f cm"):format(apart * 100) or "?",
            (withdrawing and REGRAB_RADIUS or PICKUP_RADIUS) * 100, tostring(pressed), tostring(handOccupied), Native.GetVRSharedSlot(WEAPON_SLOT), why,
            tostring(rawLeft ~= nil), tostring(rawRight ~= nil), leftHand and "gauche" or "-", rightHand and "droite" or "-",
            Cable.status()))
    end

    if not left then
        if s.phase ~= "parked" then release("main gauche introuvable, fiche rangée") end
        return
    end
    if not hands and not trackingGrace and (s.phase == "grabbing" or s.phase == "held") then
        reel("suivi des mains perdu, fiche rappelée")
    end
    if not inContext and (s.phase == "grabbing" or s.phase == "held") then reel() end
    if (s.phase == "grabbing" or s.phase == "held") and not handFree then
        local reason = Native.GetVRSharedSlot(WEAPON_SLOT) > 0.5 and "arme en main" or "main occupée"
        reel(reason .. ", fiche rappelée")
    end

    s.phaseTime = (s.phaseTime or 0) + elapsed
    local phase = s.phase
    if phase == "parked" then
        if inContext and hands and pressed then
            local rest = Cable.restPlug(left)
            if V.dist(palm(rightHand), rest.p) <= PICKUP_RADIUS and handFree and not Compat.busy() then
                s.pressedAt = nil
                Cable.register()
                Cable.clearTable()
                s.plug = rest
                take(rest, player, rightHand)
                s.ownsGrip = true
                s.pickupAudio = true
                log("fiche saisie au poignet")
            end
        end
    elseif phase == "grabbing" or phase == "held" then
        if not grip then
            local port = Cable.port(left)
            reel(V.dist(s.plug.p, port) <= STOW_RADIUS and "fiche rangée" or "fiche lâchée, rappelée au poignet")
        elseif hands then
            s.ownsGrip = true
            local port = Cable.port(left)
            local fraction = phase == "grabbing" and V.smooth(s.phaseTime / GRAB_TIME) or 1
            local hold = Grip.pose(V.tmul(rightHand, PINCH), fraction)
            local distance = V.dist(hold.p, port)
            if distance > Cable.maxLength then
                reel("longueur du câble dépassée, fiche rappelée")
            elseif phase == "grabbing" then
                s.plug = V.tlerp(s.from, hold, fraction)
                if s.phaseTime >= GRAB_TIME then enter("held") end
            else
                if distance >= Cable.maxLength * 0.94 and not s.taut then
                    s.taut = true
                    pulse(21)
                elseif distance < Cable.maxLength * 0.86 then
                    s.taut = false
                end
                s.plug = hold
            end
        end
    elseif phase == "inserting" then
        local seated = Cable.socketFrame(s.socket)
        s.plug = V.tlerp(s.from, seated, V.smooth(s.phaseTime / SNAP_TIME))
        if s.phaseTime >= SNAP_TIME then
            s.plug = seated
            enter("inserted")
        end
        followNative(player, elapsed)
    elseif phase == "inserted" or phase == "connected" then
        s.plug = Cable.socketFrame(s.socket)
        followNative(player, elapsed)
    elseif phase == "settling" then
        -- Allow the player to take hold during the native result animation. The plug stays seated until it settles.
        s.withdrawReady = s.withdrawReady or pullPlug(rawRight, head, canWithdraw, grip, rawGrip, pressed, nearPlug,
            inContext and handFree and trackingGrace)
        followDeparture(player, elapsed)
    elseif phase == "returning" then
        if (canWithdraw and s.withdrawReady) or pullPlug(rawRight, head, canWithdraw, grip, rawGrip, pressed, nearPlug,
                inContext and handFree and trackingGrace) then
            -- Wait until the plug leaves this socket before permitting another insertion there.
            local open = { key = tostring(s.socket.id.hash) }
            if grip and s.withdrawOrigin then
                take(s.plug, player, rightHand)
                s.ownsGrip, s.withdrawCarried = true, true
            else
                reel("fiche retirée puis lâchée, rappel au poignet")
            end
            s.socket, s.deviceId, s.refused = nil, nil, open
            s.withdrawOrigin, s.withdrawReady = nil, nil
            log("fiche reprise dans la prise")
        end
    elseif phase == "retracting" then
        s.plug = V.tlerp(s.from, Cable.restPlug(left), V.smooth(s.phaseTime / REEL_TIME))
        if s.phaseTime >= REEL_TIME then
            pulse(22)
            release()
            return
        end
    end

    if s.phase == "parked" or not s.plug then return end
    quietNativeDeploy(player)
    -- The copy, spawned when the plug was taken, is visible from its first placement: the plug rides its
    -- transform and starts in the wrist, where its rest pose already is.
    if not Cable.ensure(player) then
        local status = Cable.status()
        if status == "refusée" or status == "sans mesh" then
            if s.deviceId and s.phase ~= "retracting" then
                startDeparture("copie inutilisable, déconnexion native demandée · " .. status)
                followDeparture(player, elapsed)
            else
                release("copie inutilisable, fiche rangée · " .. status)
            end
        end
        return
    end
    local visible, guide, mode, approach = s.plug, s.socket, "connected"
    if s.phase == "held" then
        querySockets(player, elapsed)
        visible, guide, mode, approach = updateGuide(Cable.port(left), elapsed)
    elseif (s.phase == "settling" or s.phase == "returning") and canWithdraw then
        if s.withdrawOrigin then
            mode = "magnet"
        elseif nearPlug then
            mode = "approach"
        end
    end
    -- The copy rides the plug: placed on it, then its cable drawn from it to the wrist.
    if not Cable.place(visible) then
        s.contact = 0
        Hud.hide()
        return
    end
    s.visiblePlug = visible
    local drawn = Cable.draw(visible, left, Cable.root(), elapsed, s.phase == "retracting")
    if not s.shownAt then
        s.shownAt, s.reported = s.t, false
        log(("fiche affichée · câble %.2f m"):format(Cable.length()))
    end
    if not s.reported and s.t - s.shownAt >= 1 then
        s.reported = true
        log("relevé de la copie · " .. Cable.report())
    end
    if not drawn then
        s.contact = 0
        Hud.hide()
        if not s.tableCleared and Native.GetVRSharedSlot(WEAPON_SLOT) <= 0.5 then
            s.tableCleared = true
            Cable.clearTable()
            log("table d'écritures du port pleine, vidée")
        end
        return
    end
    s.tableCleared = nil
    if s.pickupAudio and (s.phase == "grabbing" or s.phase == "held") then
        s.pickupAudio = nil
        sound("pickup", Cable.emitter())
    end
    local seated = s.phase == "inserted" or s.phase == "connected"
    if seated and s.contactAudio then
        s.contactAudio = nil
        sound("contact", device())
    end
    if seated and s.confirmAudio then
        s.confirmAudio = false
        sound("connected", device())
    end
    if s.phase == "retracting" and inContext then
        if not s.reelSound then
            -- A reel is one short motion. Its sound starts when its first pose is drawn.
            s.reelSound = true
            local ok, why = sound("reel", Cable.emitter())
            log(ok and "son de rappel envoyé" or ("son de rappel indisponible · " .. tostring(why)))
        end
        cableVibration((1 - s.phaseTime / REEL_TIME) * 0.65)
    end
    if inContext and s.phase == "held" then
        cableMotionHaptics(visible, Cable.port(left), elapsed)
    else
        s.hapticPrevious, s.hapticChord, s.hapticChordAt = nil, nil, nil
    end
    if approach then
        mode = tryInsert(player, visible, guide, approach)
        if not mode then return end
    end
    if inContext and (hands or (withdrawing and canWithdraw)) then
        Hud.update(guide, mode, s.t)
    else
        Hud.hide()
    end
end

-- The port's natives are looked up when the module runs, not when it loads, and the first frame with
-- all of them says so in the log; a missing one is named once.
local NATIVES = { "GetVRSharedSlot", "VRHandRawWorld", "VRRigWriteAbs", "VRRigSignature", "VRPalmModelPos", "VRPalmModelRot" }
local disabled, active, waited, reported = false, false, 0, false

function Link.update(elapsed, overlayOpen)
    if disabled then return end
    if not active then
        local missing = Native.missing(NATIVES)
        if #missing > 0 then
            waited = waited + (elapsed or 0)
            if waited > 10 and not reported then
                reported = true
                log("natives du port absentes, lien inactif · " .. table.concat(missing, ", "))
            end
            return
        end
        active = true
        log("module actif")
    end
    local ok, err = pcall(update, elapsed or 0, overlayOpen)
    if not ok then
        disabled = true
        Link.shutdown()
        log("module désactivé · " .. tostring(err))
    end
end

function Link.ownsGrip() return s.ownsGrip == true end

function Link.phase() return s.phase end

function Link.externalActive() return s.compatBusy == true end
function Link.externalDevice() return s.externalDevice end

function Link.breachDevice()
    if s.phase == "inserting" or s.phase == "inserted" or s.phase == "connected" then
        return s.deviceId
    end
    if s.externalDevice then
        local player = Game.GetPlayer()
        if live(player) and player:NetrunnerVRIsExternalBreach(s.externalDevice) then return s.externalDevice end
    end
end

function Link.breachPhase()
    if s.externalDevice and Link.breachDevice() then return "connected" end
    return s.phase
end

function Link.disconnectBreach(device, keepPlug, resultPending, submitted)
    if s.externalDevice and tostring(device.hash) == tostring(s.externalDevice.hash) then
        if submitted and resultPending ~= false then
            -- Give the game's Device result event a chance to reach Personal Link first.
            s.externalBreachEnding = s.t + 2.0
        else
            Compat.abortBreach(device)
        end
        return true
    end
    local owned = keepPlug and s.deviceId or Link.breachDevice()
    if not owned or tostring(owned.hash) ~= tostring(device.hash) then return false end
    if keepPlug and (s.phase == "settling" or s.phase == "returning") then return true end
    if not Link.breachDevice() then return false end
    local player = Game.GetPlayer()
    if not live(player) then return false end
    if keepPlug then
        enter("settling")
        log(resultPending == false and "intrusion quittée, fiche maintenue dans la prise"
            or "intrusion terminée, fiche maintenue dans la prise")
    else
        startDeparture("intrusion quittée, déconnexion native demandée")
    end
    s.pending = 0
    -- Give a submitted result time to reach the device before requesting a fallback disconnect.
    s.breachAbortAt = s.t + (keepPlug and resultPending ~= false and 1.2 or 0)
    s.detachAt = s.breachAbortAt
    followDeparture(player, 0)
    return true
end

function Link.shutdown()
    if s.deviceId then
        pcall(function()
            local player = Game.GetPlayer()
            if live(player) then player:NetrunnerVRLinkDisconnect(s.deviceId) end
        end)
    end
    if s.externalDevice then
        Compat.abortBreach(s.externalDevice)
        pcall(function()
            local player = Game.GetPlayer()
            if live(player) then player:NetrunnerVRClearExternalBreach(s.externalDevice) end
        end)
    end
    pcall(Grip.clear)
    pcall(Cable.shutdown)
    pcall(Hud.shutdown)
    reset(s.t)
end

return Link
