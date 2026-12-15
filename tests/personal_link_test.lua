-- The physical personal link against stubbed game and port natives: the copy of the plug, taking it from
-- the wrist, the bones written (and where they land), insertion, the native link, taking it back and
-- reeling it in. The hands are the port's solved hand bones (VRPalmModelPos/Rot) in the player's model
-- space; the player stands at the origin, so model and world coincide, then the player is moved.
local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local V = require("personal_link_math")
local REF = require("personal_link_rig")

local lines = {}
spdlog = { info = function(message) lines[#lines + 1] = message end }
local function logged(text)
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then return true end
    end
    return false
end
local function count(text)
    local n = 0
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then n = n + 1 end
    end
    return n
end

Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
Quaternion = { new = function(i, j, k, r) return { i = i, j = j, k = k, r = r } end }
CName = { new = function(name) return { name = name } end }
local placed, placements = nil, 0
WorldTransform = { new = function()
    local tr = {}
    function tr:SetPosition(p) self.p = { p.x, p.y, p.z } end
    function tr:SetOrientation(q) self.q = { q.i, q.j, q.k, q.r } end
    return tr
end }
function IsDefined(value) return value ~= nil end

-- The player's transform, and the solved hand bones in its model space.
local body = V.t({ 0, 0, 0 }, { 0, 0, 0, 1 })
local hands = { valid = { [0] = true, [1] = true } }
local function setHands(left, right)
    hands[0] = V.t(left, { 0, 0, 0, 1 })
    hands[1] = V.t(right, { 0, 0, 0, 1 })
end
setHands({ 0, 0, 1.2 }, { 0.6, 0, 1.2 })
local grip, weapon, tracking = false, false, true
function GetVRSharedSlot(slot)
    if slot == 49 then return grip and 1 or 0 end
    if slot == 144 then return weapon and 1 or 0 end
    return 0
end
local rawRight, shownRightPalm
function VRHandRawWorld(side)
    local p = side == 1 and rawRight or V.tpoint(body, hands[side].p)
    return Vector4.new(p[1], p[2], p[3], tracking and 1 or 0)
end
function VRPalmWorldPos(side)
    if side == 1 and shownRightPalm then
        return Vector4.new(shownRightPalm[1], shownRightPalm[2], shownRightPalm[3], 1)
    end
end
local headWorld
function VRViewWorldPos()
    if headWorld then return Vector4.new(headWorld[1], headWorld[2], headWorld[3], 1) end
end
function VRPalmModelPos(side)
    local h = hands[side]
    return Vector4.new(h.p[1], h.p[2], h.p[3], hands.valid[side] and 1 or 0)
end
function VRPalmModelRot(side)
    local h = hands[side]
    return Quaternion.new(h.q[1], h.q[2], h.q[3], h.q[4])
end
function VRHandHolds() return false end
local vibrations = {}
function VRHapticEvent(event, hands)
    assert(hands == 1, "cable feedback goes to the left wrist")
    vibrations[#vibrations + 1] = event
end
local motionHaptics, grabHaptics = {}, 0
function SetVRHapticPulse(hand, amplitude, duration)
    if hand == 1 then
        assert(amplitude == 0.42 and duration == 48)
        grabHaptics = grabHaptics + 1
        return
    end
    assert(hand == 0 and amplitude >= 0.46 and amplitude <= 0.78 and duration == 80)
    motionHaptics[#motionHaptics + 1] = amplitude
end

-- The port's rig writes: the last local transform per bone, and a pass counter per slot.
local writes, frame, cleared, signature = {}, 0, 0, nil
function VRRigSignature(which, bones, i0, n0) signature = { which = which, bones = bones, i0 = i0, n0 = n0 }; return 3 end
function VRRigWriteAbs(which, bone, x, y, z, qi, qj, qk, qr, abs)
    assert(which == 2 and abs == 1)
    writes[bone] = { p = { x, y, z }, q = { qi, qj, qk, qr }, on = true }
    return bone
end
function VRRigWriteOff(which, bone) assert(which == 2); writes[bone].on = false end
function VRRigWriteClear() cleared = cleared + 1 end
local diagFrozen = false
function VRRigWriteDiag(slot, field) assert(field == 3); return diagFrozen and 0 or frame end

local function component(extra)
    local c = extra or {}
    c.on = true
    function c:Toggle(on) self.on = on end
    return c
end
local mesh = component({ chunkMask = 31 })
local scanning = component()
local copy = { parts = { a0_001_wa__personal_link_prototype = mesh, scanning = scanning } }
function copy:FindComponentByName(name) return self.parts[name.name] end
function copy:GetWorldPosition() return Vector4.new(placed.p[1], placed.p[2], placed.p[3], 1) end
function copy:GetEntityID() return { hash = 7 } end
function mesh:IsEnabled() return self.on end
local toggles = 0
local toggle = mesh.Toggle
function mesh:Toggle(on) toggles = toggles + 1; toggle(self, on) end

local socket = { p = { 0.6, 0.3, 1.3 }, q = { 0, 0, 0, 1 } }
local status, insertResult, inserts, lastTip = 0, 1, 0, nil
local deviceLoaded, disconnects = true, 0
local breachAborts = 0
local device = { GetEntityID = function() return { hash = 2 } end }
function device:NetrunnerVRLinkHeldSocket()
    return { Vector4.new(socket.p[1], socket.p[2], socket.p[3], 1), Vector4.new(table.unpack(socket.q)) }
end
function device:NetrunnerVRLinkSocket()
    if status ~= 0 then return {} end
    return self:NetrunnerVRLinkHeldSocket()
end
function device:NetrunnerVRLinkInsert(_, plug)
    lastTip = { plug.x, plug.y, plug.z }
    assert(V.dist(lastTip, socket.p) < 0.10)
    inserts = inserts + 1
    return insertResult
end
function device:NetrunnerVRLinkStatus() return status end

local player = {
    GetEntityID = function() return { hash = 1 } end,
    IsDead = function() return false end,
    GetWorldPosition = function() return Vector4.new(body.p[1], body.p[2], body.p[3], 1) end,
    GetWorldOrientation = function() return Quaternion.new(body.q[1], body.q[2], body.q[3], body.q[4]) end,
    GetPlayerStateMachineBlackboard = function() return {
        GetInt = function() return 0 end,
        GetBool = function() return false end,
    } end,
}
function player:NetrunnerVRLinkDevices(range) assert(range > 2); return { device } end
function player:NetrunnerVRLinkOwnedStatus(id) assert(id.hash == 2); return status end
function player:NetrunnerVRLinkDisconnect(id)
    assert(id.hash == 2 and (status == 1 or status == 2))
    disconnects = disconnects + 1
    status = 3
    return true
end
function player:NetrunnerVRLinkAbortBreach(id)
    assert(id.hash == 2 and status == 2)
    breachAborts = breachAborts + 1
    status = 3
    return true
end
function player:NetrunnerVRLinkReleaseDevice(id) assert(id.hash == 2 and status == 0) end

local spawned, placementFails
local audioEvents = {}
local stopped = {}
local movementSoundAttempts = 0
function VRMenuPlayWav() movementSoundAttempts = movementSoundAttempts + 1 end
function player:NetrunnerVRLinkFoley() movementSoundAttempts = movementSoundAttempts + 1 end
local function sounds(name)
    local n = 0
    for _, item in ipairs(audioEvents) do if item.name == name then n = n + 1 end end
    return n
end
Game = {
    GetPlayer = function() return player end,
    GetAudioSystem = function() return {
        Play = function(_, event, emitter)
            audioEvents[#audioEvents + 1] = { name = event.name, source = emitter.hash }
        end,
        Stop = function(_, name, emitter)
            stopped[#stopped + 1] = { name = name.name, source = emitter.hash }
        end,
    } end,
    GetTransactionSystem = function() return {} end,
    GetAllBlackboardDefs = function() return {
        UI_System = { IsInMenu = 1 }, PlayerStateMachine = { Vision = 2, Carrying = 3 },
    } end,
    GetBlackboardSystem = function() return { Get = function() return { GetBool = function() return false end } end } end,
    VRSpawnTemplate = function(path, appearance)
        assert(path:find("player_personal_link.ent", 1, true) and appearance.name == "player_personal_link_personal_link_&None")
        spawned = { hash = 7 }
        return spawned
    end,
    VRSpawnedEntity = function(id) return id == spawned and copy or nil end,
    VREntitySetWorldTransform = function(entity, tr)
        assert(entity == copy)
        if placementFails then return false end
        placed, placements = tr, placements + 1
        return true
    end,
    VRSpawnDeleteTagged = function() spawned = nil; return 1 end,
    FindEntityByID = function(id) if id.hash == 2 and deviceLoaded then return device end end,
}

-- A native the port has not bound yet when the module loads: the module waits for it.
local writeAbs = VRRigWriteAbs
VRRigWriteAbs = nil
local Link = require("personal_link")
local function run(seconds)
    for _ = 1, math.max(1, math.floor(seconds / 0.02 + 0.5)) do
        frame = frame + 1
        Link.update(0.02, false)
    end
end

-- Geometry: the reference relations the module uses, rebuilt here from the rig data.
local function ref(i) return V.t(REF[i].t, REF[i].q) end
local PLUG_IN_HAND = V.tmul(V.tinv(ref(4)), ref(44))
local PORT_IN_HAND = V.tmul(V.tinv(ref(4)), ref(5)).p
local GRIP = V.t({ -0.059, -0.007, 0.018 }, { 0, 0, 1, 0 })
local function world(side) return V.tmul(body, hands[side]) end
local function rightPalm() return V.tpoint(world(1), { -0.0396, -0.0039, 0.0124 }) end
local function port() return V.tpoint(world(0), PORT_IN_HAND) end
-- The mesh's front edge is 15.7 mm ahead of bone 44.
local function tipAt(point) return V.sub(point, V.tpoint(GRIP, { 0.0157, 0, 0 })) end
-- Where a written bone lands: the copy's placed root, the bone's reference parent, then the written local.
local function landed(bone)
    local root = V.t(placed.p, placed.q)
    if bone == 61 then
        local w = writes[bone]
        return V.tmul(landed(44), V.t(w.p, w.q))
    end
    local parent = bone <= 43 and 6 or bone - 37
    local w = writes[bone]
    return V.tmul(V.tmul(root, ref(parent)), V.t(w.p, w.q))
end

run(0.5)
assert(not spawned and not logged("module actif"))
VRRigWriteAbs = writeAbs
run(0.02)
assert(logged("module actif"))

-- Nothing of the copy exists while the plug rests in the wrist.
run(3.5)
assert(not spawned and not placed and Link.phase() == "parked")

-- A grip away from the wrist takes nothing, and says why once a second.
grip = true
run(0.1)
assert(logged("diagnostic grip droit · phase parked · paume–fiche") and logged("contexte ok") and logged("mains gauche/droite"))
-- Closed too long before reaching the wrist: nothing.
run(0.4)
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
run(0.05)
assert(Link.phase() == "parked")
grip = false
setHands({ 0, 0, 1.2 }, { 0.6, 0, 1.2 })
run(0.1)
assert(Link.phase() == "parked" and not Link.ownsGrip())
-- Closed just before the right palm reaches the inner left wrist: taken.
local propHeld = true
function GetMod(name)
    if name == "CyberpunkVRPort_HandCollision" then
        return { graspState = function(side) return { held = side == 1 and propHeld } end }
    end
end
grip = true
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
run(0.06)
assert(Link.phase() == "parked" and not Link.ownsGrip(), "a physical object owns the right grip")
propHeld, grip = false, false
run(0.02)
setHands({ 0, 0, 1.2 }, { 0.6, 0, 1.2 })
grip = true
run(0.1)
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
assert(V.dist(rightPalm(), V.tmul(world(0), PLUG_IN_HAND).p) < 0.05)
run(0.02)
assert(Link.phase() == "parked" and not Link.ownsGrip(), "wait for the previous object's pose to fade")
run(0.12)
assert(Link.phase() == "grabbing" and Link.ownsGrip() and logged("fiche saisie au poignet"))
assert(sounds("w_cyb_personal_link_disconnect") == 0, "pickup is silent before the plug is drawn")
-- Spawned when taken, masked to plug and cable, then placed and shown: never hidden, its components
-- left as the game made them.
assert(spawned and not placed)
run(0.04)
assert(logged("copie de la fiche prête") and mesh.chunkMask == 24 and mesh.on and toggles == 2 and scanning.on)
assert(placed and logged("fiche affichée"))
assert(sounds("w_cyb_personal_link_disconnect") == 1, "pickup clicks on the first rendered frame")
assert(signature.which == 2 and signature.bones == 62 and cleared == 1)
run(0.2)
assert(Link.phase() == "held" and mesh.on and logged("fiche affichée"))
for bone = 0, 61 do
    assert((writes[bone] ~= nil) == (bone >= 35 and bone <= 61), "bone " .. bone)
end

-- The fallback plug sits toward the fingertips, tip along -X of the right hand; the cable leaves the
-- port of the left wrist and every joint points to the plug. The player is turned and moved first.
body = V.t({ 10, -4, 2 }, V.qnorm({ 0, 0, 0.38268, 0.92388 }))
run(0.1)
local plugEnd = landed(44)
local hold = V.tmul(world(1), GRIP)
assert(V.dist(plugEnd.p, hold.p) < 1e-4)
assert(V.dot(V.qrot(plugEnd.q, { 1, 0, 0 }), V.qrot(world(1).q, { -1, 0, 0 })) > 0.999)
assert(V.dist(landed(58).p, port()) < 1e-4)
local exit = V.qrot(world(0).q, { 0.99579, -0.08337, 0.0382 })
assert(V.dot(V.norm(V.sub(landed(57).p, landed(58).p)), V.norm(exit)) > 0.999,
    "the flexible cable leaves on the wrist aperture axis")
local exitBone = V.tpoint(V.tinv(world(0)), landed(60).p)
assert(math.abs(exitBone[2]) < 1e-4 and math.abs(exitBone[3]) < 1e-4 and exitBone[1] < PORT_IN_HAND[1] - 0.02,
    "the last cable joint runs towards the elbow at the centre of the wrist")
for bone = 45, 58 do
    local a, b = landed(bone), landed(bone - 1)
    assert(V.dot(V.qrot(a.q, { 1, 0, 0 }), V.norm(V.sub(b.p, a.p))) > 0.99, "joint " .. bone)
end
for bone = 35, 43 do
    local expected = V.tmul(hold, V.tmul(V.tinv(ref(44)), ref(bone)))
    assert(V.dist(landed(bone).p, expected.p) < 1e-4, "plug bone " .. bone)
end
body = V.t({ 0, 0, 0 }, { 0, 0, 0, 1 })

-- Moving the hand: the plug stays in it, the cable stretches and hangs below the straight line.
setHands({ 0, 0, 1.2 }, { 0.4, 0.2, 1.2 })
run(0.5)
assert(V.dist(landed(44).p, V.tmul(world(1), GRIP).p) < 1e-4)
local mid = landed(51).p
local straight = V.lerp(landed(44).p, port(), 0.5)
assert(mid[3] < straight[3] - 0.01, "the cable hangs")
setHands({ 0, 0, 1.2 }, { 0.45, 0.2, 1.2 })
run(0.02)
local disconnect = "w_cyb_personal_link_disconnect"
local heldAudio = #audioEvents
assert(heldAudio == 1 and sounds(disconnect) == 1, "only pickup is audible while holding the plug")
local outwardHaptics = #motionHaptics
assert(outwardHaptics > 0, "outward movement vibrates the wrist where the cable comes out")
local strongPulse = motionHaptics[outwardHaptics]
run(0.18)
local step = 1 / 120
for i = 1, 40 do
    setHands({ 0, 0, 1.2 }, { 0.45 - i * step * 0.15, 0.2, 1.2 })
    frame = frame + 1
    Link.update(step, false)
end
assert(Link.phase() == "held" and Link.ownsGrip() and sounds(disconnect) == 1)
assert(#motionHaptics > outwardHaptics and motionHaptics[#motionHaptics] < strongPulse,
    "slow manual shortening vibrates less than fast extension")
assert(#audioEvents == heldAudio, "extension and shortening are silent")
local movingAudio, movingHaptics = #audioEvents, #motionHaptics
run(0.3)
assert(#audioEvents == movingAudio and #motionHaptics == movingHaptics, "stationary hands are silent")

for i = 1, 48 do
    setHands({ 0, 0, 1.2 }, { 0.4, 0.2 + (i % 2) * 0.001, 1.2 })
    frame = frame + 1
    Link.update(step, false)
end
assert(#audioEvents == movingAudio and #motionHaptics == movingHaptics, "one millimetre of jitter stays quiet")

local pivot = port()
local chord = V.sub(V.tmul(world(1), GRIP).p, pivot)
for i = 1, 36 do
    local a = i * 0.008
    local rotated = { math.cos(a) * chord[1] - math.sin(a) * chord[2],
        math.sin(a) * chord[1] + math.cos(a) * chord[2], chord[3] }
    setHands({ 0, 0, 1.2 }, V.sub(V.add(pivot, rotated), GRIP.p))
    frame = frame + 1
    Link.update(step, false)
end
assert(#audioEvents == heldAudio and #motionHaptics > movingHaptics, "sideways motion vibrates without sound")
assert(logged("relevé de la copie · copie à 0.0 cm de sa place · mesh actif true · masque 24 · os appliqués"))
assert(not logged("os appliqués 0 passes"))

-- The cable still vibrates on the left when direct vibration is unavailable.
local haptic = SetVRHapticPulse
SetVRHapticPulse = function() error("pulse unavailable") end
run(0.25)
local fallbackVibrations = #vibrations
setHands({ 0, 0, 1.2 }, { 0.55, 0.2, 1.2 })
run(0.02)
assert(#vibrations == fallbackVibrations + 1 and vibrations[#vibrations] == 20)
assert(#audioEvents == heldAudio and movementSoundAttempts == 0)
SetVRHapticPulse = haptic
run(0.1)

-- The left hand lost for a moment: the cable keeps leaving the last wrist seen, nothing breaks.
hands.valid[0] = false
local beforeReel, beforeReelSound = #motionHaptics, sounds(disconnect)
run(0.1)
assert(Link.phase() == "retracting" and logged("suivi des mains perdu"))
assert(#motionHaptics > beforeReel and sounds(disconnect) == beforeReelSound + 1
    and #audioEvents == heldAudio + 1 and audioEvents[#audioEvents].source == 7,
    "automatic rewind uses the native unplug cue on the plug and a short vibration")
run(0.3)
assert(Link.phase() == "parked")
hands.valid[0] = true
grip = false
run(0.05)

-- A refused insertion waits for the plug to be drawn back, then tries again.
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.3)
assert(Link.phase() == "held")
insertResult = -5
local approach = V.add(socket.p, { -0.135, 0, 0 })
setHands({ 0, 0, 1.2 }, tipAt(approach))
run(0.2)
assert(inserts == 0, "the magnet preview alone never triggers native insertion")
assert(V.dist(landed(44).p, V.tmul(world(1), GRIP).p) > 0.003, "the preview starts aligning before the capture radius")
local within = V.add(socket.p, { -0.085, 0, 0 })
setHands({ 0, 0, 1.2 }, tipAt(within))
placementFails = true
run(0.2)
assert(inserts == 0, "an undisplayed plug cannot be docked")
placementFails = false
run(0.2)
assert(inserts == 1 and Link.phase() == "held" and logged("insertion refusée (-5)"))
assert(#stopped == 0, "a refused insertion never stops the native cue")
assert(V.dist(lastTip, within) < 1e-4, "the game receives the position of the real tip")
run(0.3)
assert(inserts == 1)
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, { -0.3, 0, 0 })))
run(0.1)
insertResult = 1
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.06)
assert(inserts == 2 and logged("insertion acceptée"))
assert(stopped[1] and stopped[1].name == "w_cyb_personal_link_connect" and stopped[1].source == 1)
assert(sounds("cmn_generic_work_tap_button") == 0, "dispatch itself plays no click")
run(0.14)
assert(Link.phase() == "inserted")
assert(sounds("cmn_generic_work_tap_button") == 1, "only a visibly seated plug clicks")
local seated = V.t(placed.p, placed.q)
local seatedPlug = landed(44)
local nativeGroup = V.t({ 0, -0.015, 0 }, { -0.5, 0.5, 0.5, 0.5 })
local nativePlug = V.tmul(V.tmul(socket, nativeGroup), V.tmul(V.tinv(ref(6)), ref(44)))
assert(V.dist(seatedPlug.p, nativePlug.p) < 1e-4, "the plug uses the native lateral offset and depth")
assert(V.dist(landed(61).p, V.tmul(nativePlug, V.tmul(V.tinv(ref(44)), ref(61))).p) < 1e-4,
    "the plug mesh joint is held in its authored pose")
assert(V.dot(V.qrot(seatedPlug.q, { 1, 0, 0 }), V.qrot(nativePlug.q, { 1, 0, 0 })) > 0.999
    and V.dot(V.qrot(seatedPlug.q, { 0, 1, 0 }), V.qrot(nativePlug.q, { 0, 1, 0 })) > 0.999,
    "the plug keeps the direction and roll of the native socket")

-- The native link opens; the plug stays in the socket whatever the hands do; the game disconnects it.
status = 1
run(0.2)
assert(Link.phase() == "connected" and logged("connexion native en cours"))
assert(sounds("ui_terminal_positive") == 0, "connecting is not yet a confirmation")
grip = false
status = 2
setHands({ 0, 0, 1.2 }, { 0.3, 0, 1.0 })
run(1)
assert(sounds("ui_terminal_positive") == 1, "connected confirmation plays just once")
assert(Link.phase() == "connected" and mesh.on and V.dist(placed.p, seated.p) < 1e-6)
assert(V.dist(landed(58).p, port()) < 1e-4)
local previousPose, previousRotation = socket.p, socket.q
socket.p, socket.q = V.add(socket.p, { 0, 0.030, 0 }), V.qnorm({ 0, 0, 0.267, 0.964 })
run(0.04)
local movedPlug = V.tmul(V.tmul(socket, nativeGroup), V.tmul(V.tinv(ref(6)), ref(44)))
assert(V.dist(landed(44).p, movedPlug.p) < 1e-4 and V.dot(V.qrot(landed(44).q, { 0, 1, 0 }),
    V.qrot(movedPlug.q, { 0, 1, 0 })) > 0.999, "a seated plug follows a moving or turning socket")
socket.p, socket.q = previousPose, previousRotation
status = 0
run(0.2)
assert(Link.phase() == "returning" and logged("déconnexion native"))
assert(Link.disconnectBreach({ hash = 2 }, true), "an already closed native link still keeps its seated plug")

-- The right hand takes it back from the socket (no re-insertion there) and puts it into the wrist.
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.05)
grip = true
run(0.05)
assert(Link.phase() == "returning" and Link.ownsGrip(), "gripping a completed socket does not pull the plug out")
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, V.qrot(seatedPlug.q, { -0.07, 0, 0 }))))
run(0.05)
assert(Link.phase() == "grabbing" and logged("fiche reprise dans la prise"))
run(0.2)
assert(inserts == 2)
setHands({ 0, 0, 1.2 }, V.sub(port(), GRIP.p))
run(0.2)
grip = false
run(0.19)
assert(Link.phase() == "retracting" and logged("fiche rangée"))
run(0.3)
assert(Link.phase() == "parked" and spawned == nil and not writes[35].on and not writes[60].on)

-- Let go in the air: reeled in. A weapon in hand or lost tracking reels it in too.
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.3)
setHands({ 0, 0, 1.2 }, { 0.5, 0.2, 1.3 })
run(0.2)
grip = false
run(0.05)
assert(logged("fiche lâchée, rappelée au poignet"))
run(0.3)
assert(Link.phase() == "parked")
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.3)
assert(Link.phase() == "held")
weapon = true
run(0.05)
assert(Link.phase() == "retracting" and logged("arme en main"))
run(0.3)
weapon, grip = false, false
run(0.05)
grip = true
run(0.3)
assert(Link.phase() == "held")
tracking = false
run(0.05)
assert(count("suivi des mains perdu") == 2)
tracking, grip = true, false
run(0.3)
assert(Link.phase() == "parked")

-- A socket that never connects returns the plug; walking away from it reels the plug in.
grip = true
run(0.3)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.3)
assert(inserts == 3 and Link.phase() == "inserted")
grip = false
run(3.2)
assert(Link.phase() == "returning" and logged("le jeu n'a pas ouvert la connexion"))
body = V.t({ 5, 0, 0 }, { 0, 0, 0, 1 })
run(0.2)
assert(logged("trop loin de la prise"))
run(0.3)
assert(Link.phase() == "parked")

-- A live link is explicitly detached before offering the plug again, even if the device streams out.
body = V.t({ 0, 0, 0 }, { 0, 0, 0, 1 })
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
headWorld = { 0, 0, 1.6 }
run(0.02)
grip = true
run(0.3)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.3)
assert(inserts == 4 and Link.phase() == "inserted")
status, grip = 2, false
run(0.2)
setHands({ -0.6, 0, 1.2 }, { 0.3, 0, 1.0 })
run(0.25)
assert(Link.phase() == "connected" and disconnects == 0, "arm motion alone does not break the connection")
headWorld, deviceLoaded = { -0.65, 0, 1.6 }, false
run(0.25)
assert(Link.phase() == "disconnecting" and disconnects == 1 and spawned == nil,
    "room-scale walking out of cable range queues native disconnect even with V's root pinned")
run(0.9)
assert(Link.phase() == "disconnecting" and disconnects == 1 and Link.breachDevice() == nil,
    "the link waits for the game's confirmation without toggling it again")
status, deviceLoaded = 0, true
headWorld = nil
run(0.02)
assert(Link.phase() == "parked" and logged("prise libérée"))
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.3)
assert(Link.phase() == "held", "the wrist can immediately supply a new plug after confirmed disconnection")
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.35)
assert(Link.phase() == "inserted")
status, grip = 2, false
run(0.12)
assert(not Link.disconnectBreach({ hash = 123 }))
assert(Link.disconnectBreach(Link.breachDevice(), true))
local retainedPose = V.t(placed.p, placed.q)
run(0.6)
assert(Link.phase() == "settling" and mesh.on and spawned and Link.breachDevice() == nil
    and V.dist(placed.p, retainedPose.p) < 1e-6 and breachAborts == 0 and disconnects == 1,
    "the native result gets a grace period with the visible plug still in the socket")
run(0.65)
assert(breachAborts == 1 and disconnects == 1 and status == 3,
    "an owned breach that remains connected is stopped through the native dive action")
assert(Link.phase() == "settling" and mesh.on and V.dist(placed.p, retainedPose.p) < 1e-6,
    "native teardown never withdraws the visible plug")
status = 0
run(0.04)
assert(Link.phase() == "returning" and mesh.on and V.dist(placed.p, retainedPose.p) < 1e-6)
run(4)
assert(Link.phase() == "returning" and mesh.on and Link.breachDevice() == nil,
    "the plug can stay seated indefinitely in reach after the native session ends")
hands.valid[0] = false
run(0.3)
assert(Link.phase() == "returning" and mesh.on, "a missing left-hand sample keeps the last valid wrist and seated plug")
hands.valid[0] = true
setHands({ 0, 0, 1.2 }, { 0.3, 0, 1.0 })
grip = true
run(0.10)
assert(Link.phase() == "returning", "a grip away from the socket cannot withdraw the plug")
grip = false
run(0.05)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
grip = true
run(0.5)
assert(Link.phase() == "returning" and Link.ownsGrip() and V.dist(placed.p, retainedPose.p) < 1e-6,
    "holding a grip without pulling leaves the plug in the socket")
socket.p = V.sub(socket.p, V.qrot(seatedPlug.q, { -0.07, 0, 0 }))
run(0.15)
assert(Link.phase() == "returning" and Link.ownsGrip(), "a moving socket does not withdraw the plug for a stationary hand")
socket.p = previousPose
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, V.qrot(seatedPlug.q, { 0.07, 0, 0 }))))
run(0.08)
assert(Link.phase() == "returning" and Link.ownsGrip(), "pushing the plug deeper is not a withdrawal")
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, V.qrot(seatedPlug.q, { 0, 0.07, 0 }))))
run(0.08)
assert(Link.phase() == "returning" and Link.ownsGrip(), "moving sideways is not a withdrawal")
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
grip = false
run(0.18)
assert(Link.phase() == "returning" and not Link.ownsGrip(), "releasing a stationary grip does not reel the cable in")
-- The view frame shows a palm outside the socket, while the body-space rig and wall collision
-- keep the solved wrist far from the plug during the short pull.
local outward = V.qrot(seatedPlug.q, { -1, 0, 0 })
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, V.scale(outward, 0.25))))
shownRightPalm = V.add(socket.p, V.scale(outward, -0.07))
rawRight = V.add(socket.p, V.scale(outward, -0.10))
local previousGrabHaptics = grabHaptics
grip = true
run(0.08)
assert(Link.phase() == "returning" and not Link.ownsGrip() and grabHaptics == previousGrabHaptics,
    "closing against the inner side of the terminal cannot grab through it")
grip = false
run(0.05)
shownRightPalm = V.add(seatedPlug.p, V.qrot(seatedPlug.q, { 0.064, 0.083, 0 }))
rawRight = V.add(socket.p, V.scale(outward, 0.11))
grip = true
run(0.05)
assert(Link.phase() == "returning" and Link.ownsGrip(),
    "a hand within reach beside the housing can grab even when its estimated pinch overshoots the socket plane")
assert(grabHaptics == previousGrabHaptics + 1 and logged("fiche saisie dans la prise"),
    "the grip gets one confirm pulse in the right hand")
rawRight = V.add(rawRight, V.qrot(seatedPlug.q, { -0.03, 0.03, 0 }))
run(0.05)
assert(Link.phase() == "grabbing" and Link.ownsGrip(), "a short diagonal physical pull frees the plug even if the solved hand stays still")
rawRight, shownRightPalm = nil, nil
setHands({ 0, 0, 1.2 }, tipAt(V.add(socket.p, V.scale(outward, 0.07))))
run(0.2)
grip = false
run(0.43)
assert(Link.phase() == "parked" and breachAborts == 1 and disconnects == 1)

setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.35)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.35)
status, grip = 2, false
run(0.12)
assert(Link.disconnectBreach(Link.breachDevice(), true) and Link.phase() == "settling")
shownRightPalm = V.add(socket.p, V.scale(outward, 0.075))
rawRight = V.add(socket.p, V.scale(outward, 0.11))
grip = true
run(0.05)
rawRight = V.add(rawRight, V.scale(outward, 0.04))
run(0.05)
grip = false
run(0.17)
assert(Link.phase() == "settling", "keep the visible plug seated until the result reaches the terminal")
status = 0
run(0.10)
assert(Link.phase() == "retracting", "a completed pull before the native result settles is still honoured")
run(0.35)
rawRight, shownRightPalm = nil, nil
assert(Link.phase() == "parked")

setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.35)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.35)
status, grip = 2, false
run(0.12)
local previousAborts = breachAborts
assert(Link.disconnectBreach(Link.breachDevice(), true, false) and Link.phase() == "settling"
    and breachAborts == previousAborts + 1 and status == 3,
    "closing without playing aborts the native session immediately while preserving the physical plug")
status = 0
run(0.10)
assert(Link.phase() == "returning" and mesh.on and V.dist(placed.p, retainedPose.p) < 1e-6,
    "closing without a result leaves the plug within reach")
shownRightPalm = V.add(seatedPlug.p, V.qrot(seatedPlug.q, { 0.06, 0.075, 0 }))
rawRight = V.add(seatedPlug.p, V.qrot(seatedPlug.q, { 0.11, 0.10, 0 }))
headWorld = V.add(seatedPlug.p, V.qrot(seatedPlug.q, { 0.32, 0.55, 0.23 }))
grip = true
run(0.05)
assert(Link.phase() == "returning" and Link.ownsGrip(),
    "an oblique first grip on the player's side is valid even when the authored axis reads behind the plane")
local received = rawRight
rawRight = V.add(received, V.qrot(seatedPlug.q, { 0, -0.065, 0 }))
run(0.05)
assert(Link.phase() == "returning", "a lateral move toward the housing must not remove the plug")
local graspCount = grabHaptics
grip = false
rawRight = V.add(received, V.qrot(seatedPlug.q, { 0.013, 0.018, 0.008 }))
run(0.03)
assert(Link.phase() == "returning", "a sample with the grip open cannot detach the plug")
hands.valid[1] = false
run(0.03)
assert(Link.phase() == "returning" and Link.ownsGrip(), "short grip and hand tracking gaps preserve the socket grasp")
grip, hands.valid[1] = true, true
rawRight = V.add(received, V.qrot(seatedPlug.q, { 0.013, 0.018, 0.008 }))
run(0.05)
assert(Link.phase() == "grabbing" and Link.ownsGrip() and grabHaptics == graspCount,
    "a short off-axis pull toward V removes the plug after a noisy grip without reacquiring it")
grip = false
run(0.07)
assert(Link.phase() == "held" or Link.phase() == "grabbing", "a grip glitch just after extraction cannot recall the cable")
rawRight, shownRightPalm, headWorld = nil, nil, nil
grip = false
run(0.43)
assert(Link.phase() == "parked")

-- Writes the port never applies: still shown, and said once.
diagFrozen = true
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.05)
assert(Link.phase() == "grabbing" and mesh.on)
run(1.1)
assert(logged("os appliqués 0 passes") and mesh.on)
grip = false
run(0.4)
diagFrozen = false

-- Both hands gone (a menu, a loading screen): nothing is drawn and nothing breaks.
hands.valid[0], hands.valid[1] = false, false
run(0.5)
assert(Link.phase() == "parked")

assert(not logged("module désactivé"), lines[#lines])
hands.valid[0], hands.valid[1] = true, true
grip = false
run(0.05)
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
grip = true
run(0.35)
assert(Link.phase() == "held")
setHands({ 0, 0, 1.2 }, { 0.995, 0, 1.2 })
run(0.02)
assert(Link.phase() == "held" and vibrations[#vibrations] == 21, "the cable vibrates when it approaches maximum payout")
local Cable = require("personal_link_cable")
assert(Cable.length() <= Cable.maxLength + 1e-6, "the visible strand respects the physical length limit")
local atTension = #vibrations
run(0.1)
assert(#vibrations == atTension, "holding the tension does not repeat the vibration")
local previousSocket, beforeReach = socket.p, inserts
socket.p = V.add(port(), { 1.01, 0, 0 })
run(0.2)
assert(inserts == beforeReach and Link.phase() == "held", "the magnet cannot dock beyond the cable length")
socket.p = previousSocket
setHands({ 0, 0, 1.2 }, { 1.18, 0, 1.2 })
run(0.02)
assert(Link.phase() == "retracting", "moving past the available length releases the cable")
Link.shutdown()
assert(spawned == nil)

-- A socket without a standard Breach route can be handed to the optional companion.
local settings = require("settings")
settings.personalLinkHandoff = true
local companion = { state = 4, requests = 0, accept = false }
local reserved, claimed, watchBreach, unplugged
local watchReschedules = 0
function companion:State() return self.state end
function companion:GetPlayer() return player end
function companion:LinkedTarget() return device end
function companion:IsBreachHost(target) return target == device and claimed end
function companion:Schedule(kind, delay)
    assert(kind.name == "breach_watch" and delay == 0.25)
    watchReschedules = watchReschedules + 1
end
function companion:Unplug() unplugged = true; self.state = 0 end
function player:NetrunnerVRReserveExternalBreach(id) reserved = id; return true end
function player:NetrunnerVRClearExternalBreach(id) assert(id == reserved); reserved = nil end
function player:NetrunnerVRIsExternalBreach(id) return claimed == true and reserved and reserved.hash == id.hash end
function Override(class, method, callback)
    assert(class == "PersonalLinkSystem" and method == "WatchBreach")
    watchBreach = callback
end
function companion:CanJackInObject(target) return target == device end
function companion:JackInObject(target)
    assert(target == device)
    self.requests = self.requests + 1
    if self.accept then self.state = 2 end
end
Game.GetScriptableSystemsContainer = function()
    return { Get = function(_, name) if name.name == "PersonalLinkSystem" then return companion end end }
end
function device:PL_HasLinkPort() return true end
function device:NetrunnerVRLinkSocket() return {} end
function device:NetrunnerVRLinkExternalSocket() return self:NetrunnerVRLinkHeldSocket() end
grip = false
setHands({ 0, 0, 1.2 }, { 0.05, 0.01, 1.19 })
run(0.1)
assert(Link.externalActive(), "the companion already owns the cable")
grip = true
run(0.3)
assert(Link.phase() == "parked" and not spawned, "no second cable while Personal Link is drawing")
companion.state = 0
run(0.15)
assert(Link.phase() == "parked", "ending an external session requires a fresh grip")
grip = false
run(0.04)
grip = true
run(0.3)
assert(Link.phase() == "held")
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.25)
assert(companion.requests == 1 and Link.phase() == "held", "a refused hand-off keeps the Netrunner cable")
assert(inserts == beforeReach and not reserved, "refusal releases the tentative Kiroshi reservation")
companion.accept = true
setHands({ 0, 0, 1.2 }, { 0.2, 0, 1.2 })
run(0.2)
setHands({ 0, 0, 1.2 }, tipAt(socket.p))
run(0.25)
assert(companion.requests == 2 and Link.externalActive(), "the accepting companion owns the cable")
assert(not spawned and not Link.ownsGrip() and reserved.hash == 2 and not Link.breachDevice(),
    "the panel waits for the actual Breach notification")
local defaultWatchCalls = 0
local function defaultWatch() defaultWatchCalls = defaultWatchCalls + 1 end
watchBreach(companion, defaultWatch)
assert(defaultWatchCalls == 1)
claimed = true
assert(Link.breachDevice() == reserved and Link.breachPhase() == "connected")
watchBreach(companion, defaultWatch)
assert(defaultWatchCalls == 1 and watchReschedules == 1, "Kiroshi defers the timeout without disarming the native watcher")
companion.Schedule = nil
watchBreach(companion, defaultWatch)
assert(defaultWatchCalls == 2, "an unavailable rescheduler restores the native watchdog")
assert(Link.disconnectBreach(reserved, true, nil, true))
run(0.1)
assert(not unplugged, "an accepted native result can reach Personal Link first")
companion.state = 3
run(2.2)
assert(not unplugged, "a live action menu survives cleanup of the panel")
Link.shutdown()
claimed = false

Game.GetScriptableSystemsContainer = nil
settings.personalLinkHandoff = false

local Grip = require("personal_link_grip")
local slotX, blend, clearedPinch = 10, nil, 0
local slots = { GetSlotTransform = function(_, name)
    assert(name.name == "WeaponRight")
    return true, {
        GetWorldPosition = function() return { GetX = function() return slotX end,
            GetY = function() return 0 end, GetZ = function() return 1 end } end,
        GetOrientation = function() return Quaternion.new(0, 0, 0, 1) end,
    }
end }
function player:FindComponentByName(name) assert(name.name == "ItemAttachmentSlots"); return slots end
function VRGraspSeat(side, shape, hx, hy, hz, p, q)
    assert(side == 1 and shape == 0 and math.max(hx, hy, hz) < 0.012)
    return { position = Vector4.new(p.x + 0.01, p.y, p.z, 1), orientation = q }
end
function VRGraspSet(side, _, _, _, _, p) assert(side == 1 and math.abs(p.x - 0.03) < 1e-6); return true end
function VRGraspBlend(side, amount) assert(side == 1); blend = amount end
function VRGraspClear(side) assert(side == 1); clearedPinch = clearedPinch + 1 end
local seed = V.t({ 10.02, 0, 1 }, { 0, 0, 0, 1 })
assert(Grip.start(player, seed) and blend == 0)
assert(V.dist(Grip.pose(seed, 0.5).p, { 10.03, 0, 1 }) < 1e-6 and blend == 0.5)
slotX = 10.2
seed.p[1] = 10.22
assert(V.dist(Grip.pose(seed, 1).p, { 10.23, 0, 1 }) < 1e-6 and blend == 1)
slotX = 12
assert(Grip.pose(seed, 1) == seed and clearedPinch == 1, "a stale slot releases the native pinch")
Grip.clear()
assert(clearedPinch == 1, "clearing an inactive pinch does not affect other grips")

-- Right-hand model positions and rotations from the port's female FBT reference rig.
-- The last physical prop's palm-centered fit must not influence a fingertip pinch.
body = V.t({ 0, 0, 0 }, { 0, 0, 0, 1 })
local fingerBones = {
    [24] = V.t({ 0.746054, -0.057679, 1.489581 }, { 0.000117, -1, -0.000008, -0.000158 }),
    [38] = V.t({ 0.765643, -0.041047, 1.474217 }, { 0.234807, -0.103485, 0.905491, -0.337998 }),
    [39] = V.t({ 0.763868, -0.040875, 1.489479 }, { 0.027522, -0.655046, 0.753435, -0.049932 }),
    [50] = V.t({ 0.792743, -0.013969, 1.459657 }, { 0.234814, -0.103475, 0.905490, -0.338000 }),
    [51] = V.t({ 0.828528, -0.033632, 1.491037 }, { 0.027522, -0.655046, 0.753435, -0.049932 }),
    [52] = V.t({ 0.827244, -0.055992, 1.495934 }, { -0.047009, -0.723811, 0.688244, 0.014416 }),
    [60] = V.t({ 0.816021, 0.009290, 1.447150 }, { 0.234774, -0.103486, 0.905500, -0.337997 }),
    [61] = V.t({ 0.868452, -0.029159, 1.492000 }, { 0.027522, -0.655046, 0.753435, -0.049932 }),
    [69] = V.t({ 0.891608, -0.026565, 1.492558 }, { 0.027522, -0.655046, 0.753435, -0.049932 }),
}
local applied, overrides, resetFingers = false, {}, 0
function VRBoneModelPos(i)
    local p = fingerBones[i].p
    return Vector4.new(p[1], p[2], p[3], 1)
end
function VRBoneModelRot(i)
    local q = fingerBones[i].q
    return Quaternion.new(q[1], q[2], q[3], q[4])
end
function VRReloadFingerClear(side) assert(side == 1); overrides = {}; resetFingers = resetFingers + 1; return 1 end
function VRReloadFingerSet(side, name, x, y, z, w)
    assert(side == 1 and (name:find("Thumb", 1, true) or name:find("Index", 1, true)))
    assert(math.abs(x * x + y * y + z * z + w * w - 1) < 1e-5)
    overrides[name] = { x, y, z, w }
    return 0
end
function VRReloadFingerBlend(side, amount) assert(side == 1); blend = amount; return 1 end
function VRReloadFingerApply(side, on) assert(side == 1); applied = on == 1; return 1 end
function VRGraspSet() error("the previous object's meshed grasp must not be used by the cable") end
local seatCalls = 0
function VRGraspSeat(_, _, _, _, _, _, q)
    seatCalls = seatCalls + 1
    return { position = Vector4.new(0.801 - slotX, -0.045, 0.477, 1), orientation = q }
end
body = V.t({ 4, -2, 1 }, { 0, 0, 0.382683, 0.92388 })
local padSeed = V.tmul(body, V.tmul(fingerBones[24], V.t({ -0.059, -0.007, 0.018 }, { 0, 0, 1, 0 })))
assert(Grip.start(player, padSeed) and Grip.ownsPose() and applied and blend == 0)
assert(seatCalls == 0, "the modern grip is built from finger geometry")
assert(not overrides.RightInHandIndex, "the index metacarpal stays in the palm")
for i = 1, 3 do
    local q = overrides["RightHandIndex" .. i]
    assert(q and math.abs(q[1]) < 1e-5 and math.abs(q[2]) < 1e-5 and q[3] < -0.05,
        "the index bends around its flexion hinges")
end
local padPose = Grip.pose(padSeed, 1)
local modelPlug = V.tmul(V.tinv(body), padPose)
assert(modelPlug.p[1] > fingerBones[51].p[1] + 0.02 and blend == 1, "the plug sits beyond the index knuckle")

local function placedDigit(parentId, ids, names)
    local referenceParent = fingerBones[parentId]
    local placedParent = referenceParent
    for i, id in ipairs(ids) do
        local child = fingerBones[id]
        local rest = V.tmul(V.tinv(referenceParent), child)
        placedParent = V.tmul(placedParent, V.t(rest.p, overrides[names[i]]))
        referenceParent = child
    end
    return placedParent
end
local modelIndex = placedDigit(39, { 51, 61, 69 }, { "RightHandIndex1", "RightHandIndex2", "RightHandIndex3" })
local modelThumb = placedDigit(24, { 38, 50, 60 }, { "RightInHandThumb", "RightHandThumb1", "RightHandThumb2" })
local indexEnd = V.tpoint(modelIndex, { -0.012, 0, 0 })
local thumbEnd = V.tpoint(modelThumb, { -0.021, 0, 0 })
local plugContact = V.tpoint(modelPlug, { 0.005, 0, 0 })
assert(V.dist(indexEnd, plugContact) < 0.014 and V.dist(thumbEnd, plugContact) < 0.019,
    "the plug is within pad distance of both distal bones")
assert(V.dot(V.sub(indexEnd, plugContact), V.sub(thumbEnd, plugContact)) < 0,
    "the two pads sit on opposite sides of the plug")
local offset = V.tmul(V.tinv(padSeed), padPose)
local carried = V.t({ 3, 5, 2 }, { 0, 0, 0.707107, 0.707107 })
assert(V.dist(Grip.pose(carried, 1).p, V.tpoint(carried, offset.p)) < 1e-6)
Grip.clear()
assert(not Grip.ownsPose() and not applied and resetFingers == 2 and next(overrides) == nil)
Grip.clear()
assert(resetFingers == 2, "clearing twice does not reset another mod's fingers")
local indexKnuckle = fingerBones[51].p
local twist = { -math.sqrt(0.5), 0, 0, math.sqrt(0.5) }
for _, id in ipairs({ 39, 51, 61, 69 }) do
    local pose = fingerBones[id]
    fingerBones[id] = V.t(V.add(indexKnuckle, V.qrot(twist, V.sub(pose.p, indexKnuckle))), V.qmul(twist, pose.q))
end
assert(not Grip.start(player, padSeed) and not applied and next(overrides) == nil,
    "a tracked index that bends toward the middle finger leaves the fallback grip available")

-- The highlighted bezel follows the native aperture in the scene.
local Glow = require("personal_link_hud")
local bezel = { Toggle = function(self, enabled) self.on = enabled end }
local glowPose, glowDeleted
local glowEntity = { FindComponentByName = function(_, name) return name.name == "socket_bezel" and bezel or nil end }
Game.VRSpawnTemplate = function(path, _, _, _, tags)
    assert(path == "netrunnervr\\socket\\socket_bezel.ent" and tags[1].name == "NetrunnerVRLinkGlow")
    return { hash = 20 }
end
Game.VRSpawnedEntity = function(id) return id.hash == 20 and glowEntity or nil end
Game.VRComponentChangeAppearance = function(component, name) component.appearance = name.name; return true end
Game.VREntitySetWorldTransform = function(entity, transform)
    assert(entity == glowEntity)
    glowPose = transform
    return true
end
Game.VRSpawnDeleteTagged = function(tag) glowDeleted = tag.name end
Glow.update(socket, "approach", 0)
Glow.update(socket, "approach", 0.02)
assert(bezel.on and bezel.appearance == "search")
assert(V.dist(glowPose.p, V.add(V.tpoint(nativePlug, Cable.PLUG_TIP), { 0, 0, 0.0015 })) < 1e-6)
assert(V.dot(V.qrot(glowPose.q, { 0, 0, 1 }), { 0, 0, 1 }) > 0.999)
Glow.update(socket, "magnet", 0.04)
assert(bezel.appearance == "capture", "the glow brightens at capture distance")
Glow.update(socket, "connected", 0.06)
assert(not bezel.on, "the light goes out once the plug is seated")
local physical = { p = { 0.62, 0.3, 1.36 }, q = V.qnorm({ -0.7, 0, 0, 0.7 }) }
socket.visual = physical
local meshPlug = Cable.socketFrame(socket)
assert(V.dist(Cable.socketFace(socket), physical.p) < 1e-6)
assert(V.dist(V.tpoint(meshPlug, Cable.PLUG_TIP), V.tpoint(physical, { 0, 0, -0.0028 })) < 1e-6)
assert(V.dot(V.qrot(meshPlug.q, { 1, 0, 0 }), V.qrot(physical.q, { 0, 0, -1 })) > 0.999)
Glow.update(socket, "approach", 0.08)
assert(bezel.on and V.dist(glowPose.p, V.tpoint(physical, { 0, 0, 0.0007 })) < 1e-6)
socket.visual = nil
Glow.shutdown()
assert(glowDeleted == "NetrunnerVRLinkGlow", "only the guide copy is removed")

print("OK - personal link: VR hands, wrist pickup, bone poses, cable sag, insertion, native link, return, reel-in")
