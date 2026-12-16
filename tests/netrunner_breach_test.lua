local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local textWidgets = {}
local function widget()
    return setmetatable({}, { __index = function(_, key)
        if key == "SetText" then return function(self, value) self.text = value; textWidgets[value] = self end end
        if key == "SetFontSize" then
            return function(_, size)
                assert(type(size) == "number" and size == math.floor(size)
                    and size >= 1 and size <= 2147483647, "SetFontSize requires a positive Int32")
            end
        end
        if key == "SetTintColor" then return function(self, value) self.tint = value end end
        if key == "SetMargin" then return function(self, value) self.margin = value end end
        if key == "SetVisible" then return function(self, value) self.visible = value end end
        if key == "RemoveChild" then return function(self, child) assert(child.parent == self); child.parent = nil end end
        if key == "Reparent" then return function(self, parent) self.parent = parent end end
        return function() end
    end })
end
inkCanvas, inkRectangleWidget, inkTextWidget = { new = widget }, { new = widget }, { new = widget }
inkEAnchor = { TopLeft = 0 }
inkMargin = { new = function(t) return t end }
HDRColor = { new = function(t) return t end }
Vector2 = { new = function(t) return t end }
Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
Quaternion = { new = function(i, j, k, r) return { i = i, j = j, k = k, r = r } end }
CName = { new = function(text) return text end }
function NameToString(name) return name end
function IsDefined(value) return type(value) == "table" end
WorldTransform = { new = function()
    return { SetPosition = function(self, p) self.position = p end, SetOrientation = function(self, q) self.rot = q end }
end }
local head = Vector4.new(0, 0, 1.6, 1)
local gaze = Quaternion.new(0, 0, 0, 1)
function VRViewWorldPos() return head end
function VRViewWorldRot() return gaze end

local natives, loaded, gpu, worldRunning, render = true, true, false, false, false
local spawnCount, removals, closes, commits, finishes, haptics = 0, 0, 0, 0, 0, 0
local controller, logic, root = {}, {}, widget()
local attached, covered, shown, successReady, backed = true, false, false, true, false
local modelReady, modelRejectTouch = true, false
local authorized, transitioning = false, false
local plane, state, revision, buffer, noAck = nil, 1, 0, "", false
local modelStarted, routeQueued, enabled, networkActive = false, false, false, false
local disconnects, gpuPanel, routeWrites = 0, true, 0
local device = { hash = 23 }
local sounds, placement = {}, "clear"
local freezeWorld, worldFrozen, freezeWrites = false, false, 0
local grip, triggerAmount, rightHand = 0, 0, Vector4.new(0, 0, 0, 1)
local aimTracking, planeRight, planeUp = true, nil, nil
local edgePoses, edgeFingers = {}, { [0] = {}, [1] = {} }
local visualPalm
local clearanceChecks, clipAtX, clipUntilX, drawn = 0, nil, nil, 0
local appliance
local component = { GetWidget = function() return root end }
local display = { Toggle = function(_, enabled) shown = enabled end }
local backingSwitches = 0
local backing = { Toggle = function(_, enabled)
    backed, backingSwitches = enabled, backingSwitches + 1
end }
local glass = {}
for i = 1, 9 do
    glass[i] = { Toggle = function(_, enabled) backed = enabled and i or false end }
end
Vector3 = { new = function(x, y, z) return { x, y, z } end }
local logs = {}
spdlog = { info = function(line) logs[#logs + 1] = line end, warning = function(line) logs[#logs + 1] = line end }
local Panel = require("breach_panel")
-- REDscript and the native grid bridge accept square grids from 2 through 9.
for dimension = 2, 9 do
    local ok, err = pcall(function()
        local preview = Panel.build(widget(), dimension)
        local view = {
            cells = {}, playable = {}, buffer = {}, capacity = 6, network = {},
            programs = { "-\nPremier\nFF  1C\nRécompense A\n10" },
        }
        for index = 1, dimension * dimension do view.cells[index] = "FF" end
        view.playable[1] = true
        Panel.paint(preview, view)
        assert(#preview.cells == dimension * dimension and preview.cells[#view.cells].value == "FF")
    end)
    assert(ok, ("grid %dx%d: %s"):format(dimension, dimension, tostring(err)))
end
if arg[2] == "--panel-dimensions" then
    print("OK - panel dimensions 2x2 through 9x9")
    return
end

local entity = { FindComponentByName = function(_, name)
    local level = name:match("^backing_(%d+)$")
    return level and glass[tonumber(level)] or name == "vrp_menu_ui" and component
        or name == "backing" and backing or display
end }
local modelRoot = { SetOpacity = function(_, value) assert(value == 0); covered = true end }
local modelComponent = {
    GetWidget = function() return attached and modelRoot end,
    GetGameController = function() return attached and controller end,
}
local modelEntity = { FindComponentByName = function() return modelComponent end }
exEntitySpawner = {
    Spawn = function(path, tr)
        local model = path == "netrunnervr\\breach\\controller.ent"
        assert(model or path == "vrport\\ui\\vr_menu.ent" or path == "netrunnervr\\breach\\surface.ent")
        spawnCount = spawnCount + 1
        return { hash = spawnCount, model = model }
    end,
    Despawn = function(who) assert(who == entity or who == modelEntity); removals = removals + 1 end,
}
local player = {
    GetEntityID = function() return { hash = 101 } end,
    NetrunnerVRBreachEnableRouting = function(_, active)
        routeWrites = routeWrites + 1
        enabled = active
    end,
    NetrunnerVRBreachNetworkActive = function(_, subject) return subject == device and networkActive end,
    NetrunnerVRBreachOwnsRequest = function(_, subject) return routeQueued and subject == device end,
    NetrunnerVRBreachAuthorized = function(_, subject) return authorized and subject == device end,
    NetrunnerVRBreachClearance = function(_, origin, center)
        clearanceChecks = clearanceChecks + 1
        return (not clipAtX or center.x < clipAtX or clipUntilX and center.x > clipUntilX)
            and (placement == "clear" or (placement == "near" and center.y - origin.y < 0.35))
    end,
    NetrunnerVRBreachBeginWorld = function(_, subject)
        assert(subject == device and enabled and routeQueued and networkActive and render)
        modelStarted = true
        return true
    end,
    NetrunnerVRBreachKeepWorldLive = function(_, subject)
        assert(subject == device and modelStarted)
        return true
    end,
    NetrunnerVRBreachSetWorldFrozen = function(_, subject, value)
        assert(subject == device and modelStarted)
        assert(not value or shown, "freeze after the panel is shown")
        freezeWrites, worldFrozen = freezeWrites + 1, value
        return worldFrozen
    end,
    NetrunnerVRBreachEndWorld = function(_, subject)
        assert(subject == device)
        assert(not worldFrozen, "resume the world before closing the native controller")
        closes = closes + 1
        modelStarted, routeQueued, covered = false, false, false
    end,
}
Game = {
    GetAudioSystem = function()
        return { Play = function(_, sound) sounds[#sounds + 1] = sound end }
    end,
    FindEntityByID = function(id)
        if id == device then return appliance end
        return loaded and (id.model and modelEntity or entity) or nil
    end,
    -- The port boxes the same native handle in a new Lua userdata on every call.
    GetPlayer = function() return setmetatable({}, { __index = player }) end,
    VRInkLayer = function() error("world breach must not use the fullscreen Ink layer") end,
    VREntitySetWorldTransform = function(who, tr)
        assert(who == entity)
        plane = tr.position
        return true
    end,
}
function VRMenuSurfaceReady(c, r) return c == component and r == root and gpu and (not modelStarted or gpuPanel) end
function SetVRDiagCapture(on) assert(on == 1) end
function VRHapticEvent(kind, side) assert(kind == 20 and side == 2); haptics = haptics + 1 end
function NetrunnerVRBreachSceneRunning() return render and worldRunning end
function GetVRSharedSlot(slot)
    if slot == 49 then return grip >= 0.62 and 1 or 0 end
    assert(slot == 144)
    return drawn
end
function VRHandHolds() return false end
function VRGraspSet() error("panel fingers must not inherit an object profile") end
function VRFingerClosed(_, digit) return digit < 2 and 0 or 0.8 end
function VRFingerContact(side, digit, amount, held)
    assert(digit >= 0 and digit <= 4 and amount >= 0 and amount <= 1)
    assert(held or amount == 1, "release should return control to the tracked hand")
    edgeFingers[side][digit], edgePoses[side] = amount, held
    return true
end
function VRPalmWorldPos(side) return side == 1 and visualPalm end

local invalid = Vector4.new(0, 0, 0, 0)
local tip, tracking = invalid, true
local function at(x, y, depth, scale)
    scale = scale or require("breach_panel").scale
    return Vector4.new(0.5 + scale * (x / 3200 - 0.5), 0.5 + scale * (y / 1600 - 0.5), depth, 1)
end
function VRHandRawWorld(side) return side == 1 and tracking and rightHand or invalid end
function VRMenuPointer(center, right, up, size)
    assert(center.x == plane.x and center.y == plane.y and center.z == plane.z)
    assert(up.z > 0.75 and size.x == 1 and size.y == 0.5)
    planeRight, planeUp = right, up
    local ray = at(900, 575, 0.25)
    local trigger = aimTracking and Vector4.new(1, 0, 0, triggerAmount) or invalid
    local hit = aimTracking and Vector4.new(1, 1, 1, grip) or invalid
    return { invalid, invalid, invalid, invalid, tip, ray, trigger, hit }
end

function controller:IsA(class) return class == "gameuiHackingMinigameGameController" end
function controller:NetrunnerVRBreachBindDevice(subject) assert(subject == device and covered) end
function controller:NetrunnerVRBreachStage() return state end
function controller:NetrunnerVRBreachInProgress() return state == 1 and not transitioning end
function controller:NetrunnerVRBreachDimension() return 2 end
function controller:NetrunnerVRBreachCells() return { "E9", "FF", "55", "1C" } end
function controller:NetrunnerVRBreachTraps() return { false, false, true, false } end
function controller:NetrunnerVRBreachColumnMajor() return true end
function controller:NetrunnerVRBreachBuffer() return { buffer, "", "" } end
function controller:NetrunnerVRBreachCapacity() return 3 end
function controller:NetrunnerVRBreachPrograms()
    return { "-\nRécupération\nFF  1C\nEurodollars et composants\n" .. (buffer == "FF" and "10" or "00") }
end
function controller:NetrunnerVRBreachTimer() return 0.8 end
function controller:NetrunnerVRBreachTimerText() return "18.4" end
function controller:NetrunnerVRBreachTimerConfig() return { 22.56, 30, 2, 1, 1 } end
function controller:NetrunnerVRBreachNetworkInfo() return { "Réseau de test", "2" } end
function controller:NetrunnerVRBreachRevision() return revision end
function controller:NetrunnerVRBreachSelectionLogic() return covered and logic end
function controller:NetrunnerVRBreachResultLogic() return successReady and logic end
function NetrunnerVRBreachNativeReady() return natives end
function NetrunnerVRBreachScene(on) render = on; return true end
function NetrunnerVRBreachPlayableNative(target, owner, n, columnMajor)
    assert(target == logic and owner == controller and n == 2 and columnMajor and covered)
    if not modelReady then return {} end -- owner or model may need another frame after the Ink grid exists
    return revision == 0 and { true, true, false, false } or { false, true, false, true }
end
function NetrunnerVRBreachSelectNative(target, owner, index, n)
    assert(target == logic and owner == controller and n == 2 and render and covered and shown)
    if modelRejectTouch then return false end
    commits = commits + 1
    if not noAck then
        if commits == 1 then
            assert(index == 2, "row zero / column one must address native child 2")
            revision, buffer = 1, "FF"
        else
            assert(index == 3)
            state = 2 -- the engine may finish without calling OnGridCellPressed
        end
    end
    return true
end
function NetrunnerVRBreachFinishNative(target, owner)
    assert(target == logic and owner == controller and covered and render and state == 2)
    finishes = finishes + 1
    networkActive = false -- the device clears the board independently of menu observations
    return true
end

local Breach = require("breach")
natives = false
local retained, pendingResult = {}, {}
local function disconnect(subject, keepPlug, resultPending)
    assert(subject == device and not modelStarted)
    disconnects = disconnects + 1
    retained[disconnects], pendingResult[disconnects] = keepPlug, resultPending
    return true
end
assert(not Breach.install(disconnect))
natives = true
assert(Breach.install(disconnect))
local function frame(dt, phase)
    return Breach.update(Game.GetPlayer(), dt or 1 / 90, device, phase or "connected", freezeWorld)
end
local function opening()
    frame(nil, "held")
    assert(enabled and not covered and not shown and not render)
    routeQueued, networkActive = true, true
end
local function stable()
    for _ = 1, 12 do frame() end
    return covered and shown
end

-- A new controller can attach while the previous terminal result is still visible to Lua.
opening()
gpu, worldRunning, tip, state, successReady = true, true, at(1450, 575, 0.045), 3, false
frame()
assert(disconnects == 0 and render, "a stale result must not close a new connection")
state, successReady = 1, true
assert(stable())
networkActive = false
frame()
frame(nil, "parked")
disconnects, closes, spawnCount, removals, worldRunning, gpu, tip = 0, 0, 0, 0, false, false, invalid

opening()
frame()
assert(modelStarted and render and covered and spawnCount == 2 and not shown,
    "start the native controller while the visible surface is still loading")
frame(10)
assert(logs[#logs]:find("texture du panneau indisponible", 1, true) and disconnects == 1)
frame(nil, "parked")
gpu = true
opening()
routeQueued, networkActive, authorized = false, false, true
assert(not frame(nil, "inserted") and shown and not modelStarted,
    "show connection feedback as soon as the cable is inserted")
assert(sounds[#sounds] == "ui_hacking_access_panel", table.concat(sounds, ", "))
routeQueued, authorized, shown = true, false, false
networkActive = false
assert(not frame(0.40) and not modelStarted and not render,
    "wait until the board exposes this exact device, before starting the world controller")
head = Vector4.new(0.18, -0.04, 1.6, 1)
networkActive, attached = true, false
assert(not frame() and modelStarted and render and not covered)
assert(math.abs(plane.x - 0.11) < 1e-8 and math.abs(plane.y - 0.38) < 1e-8,
    "anchor at the end of the jack-in animation, after the connection message")
assert(not frame() and not covered and not shown, "wait for the controller to attach to the world")
attached = true
worldRunning = true
assert(not frame(), "gaze, ray and trigger cannot substitute for fingertip tracking")
tip = at(1450, 575, 0.003)
gpuPanel = false
for _ = 1, 12 do assert(not frame()) end
assert(render, "reject the warmup pixel as proof of a panel upload")
gpuPanel, modelReady = true, false
assert(stable() and commits == 0, "show the physical panel while the authoritative grid is still starting")
assert(textWidgets["18.4"] and textWidgets["FF"] and textWidgets["1C"] and textWidgets["Alterne lignes et colonnes."]
    and textWidgets["Eurodollars et composants"] and textWidgets["Tentative 2"]
    and textWidgets["Réseau de test  ·  2 appareils reliés"])
local anchored = plane
head, gaze = Vector4.new(0.35, -0.19, 1.6, 1), Quaternion.new(0, 0, 0.2, math.sqrt(0.96))
assert(frame() and plane == anchored, "translation and rotation of the headset must not move the panel")
head, gaze = Vector4.new(0, 0, 1.6, 1), Quaternion.new(0, 0, 0, 1)
tip = at(900, 1120, 0.045)
frame()
tip = at(900, 1120, 0.003)
frame()
tip = at(1450, 575, 0.003)
frame()
assert(commits == 0, "a disabled cell consumes contact, so a slide cannot select a legal neighbour")
modelReady = true
for _ = 1, 7 do frame() end
modelRejectTouch = true
tip = at(1450, 575, 0.045)
frame()
tip = at(1450, 575, 0.003)
assert(frame() and commits == 0, "the engine can reject a cell that was available in the last snapshot")
modelRejectTouch = false
tip = at(1450, 575, 0.045)
frame()
grip, tip = 0.8, at(1450, 575, 0.003)
assert(frame() and commits == 0, "the pose change on the grip edge must not press a matrix cell")
triggerAmount = 0.9
tip = at(1450, 575, 0.045)
frame()
tip = at(1450, 575, 0.003)
assert(frame() and commits == 0, "a curled index must not press a matrix cell")
triggerAmount = 0
tip = at(1450, 575, 0.045)
frame()
tip = at(1450, 575, 0.003)
assert(frame() and commits == 1 and haptics == 0, "touch is accepted with the pointing grip held")
grip = 0
assert(frame() and haptics == 1 and textWidgets["FF   ·   ·"])
local colors = require("theme").color
assert(textWidgets.FF.tint.Green == colors.green[2] and textWidgets["1C"].tint.Blue == colors.cyan[3],
    "paint only the program symbols the native model has resolved")
assert(sounds[#sounds] == "ui_hacking_press")
tip = at(1450, 1120, 0.045)
frame()
tracking = false
frame()
tracking, tip = true, at(1450, 1120, 0.003)
frame()
assert(commits == 1, "loss of tracking disarms an approaching finger")
tip = at(1450, 1120, 0.045)
frame()
tip = at(1450, 1120, 0.003)
frame()
successReady = false
transitioning, state = true, 0
assert(frame() and covered, "allow native result to arrive after the shared board leaves InProgress")
transitioning, state = false, 2
assert(frame() and covered and textWidgets["Intrusion réussie"] and haptics == 2)
assert(sounds[#sounds] == "ui_hacking_press", "do not duplicate the native result sound")
successReady = true
tip = at(2350, 1300, 0.003)
assert(frame() and finishes == 0)
tip = at(2350, 1300, 0.045)
frame()
tip = at(2350, 1300, 0.003)
assert(frame() and finishes == 1 and render)
assert(not frame() and not modelStarted and not render and not covered and not shown,
    "consume native completion without depending on a close callback")
assert(retained[disconnects] == true, "a submitted result leaves the plug seated")
assert(sounds[#sounds] == "ui_hacking_loop_stop", "stop any remaining loop without replaying the native exit cue")
frame(nil, "parked")

state, revision, buffer = 1, 0, ""
worldRunning, tip = false, at(1450, 575, 0.045)
opening()
assert(not frame() and render and covered and not shown)
assert(not frame(4.6) and not render and not covered and not modelStarted and disconnects == 3,
    "close the hidden controller if a world panel cannot be displayed")
frame(nil, "parked")
worldRunning, noAck = true, true
opening()
assert(not frame(0.06) and not shown)
worldRunning = false
assert(not frame(0.08) and not shown)
worldRunning = true
assert(not frame(0.08), "a brief gameplay camera signal cannot enable the grid")
assert(stable() and render)
tip = at(1450, 575, 0.003)
assert(frame() and commits == 3)
assert(not frame(0.6) and not covered and not render and disconnects == 4)
frame(nil, "parked")
opening()
assert(stable() and render)
worldRunning = false
assert(not frame(0.1) and render and covered)
assert(not frame(0.25) and not render and not covered and disconnects == 5,
    "scene loss during play releases the game")
frame(nil, "parked")
worldRunning, tip = true, at(2350, 1300, 0.045)
opening()
assert(stable())
-- Controllers resting on the player's lap can sleep while the grid is being read.
tracking = false
for _ = 1, 120 do
    assert(frame(0.5) and shown and render and modelStarted and disconnects == 5,
        "an open grid waits for the hands to come back")
end
tracking, tip = true, at(2350, 1300, 0.003)
assert(frame() and disconnects == 5, "a hand that returns past a button must withdraw before it can press")
tip = at(2350, 1300, 0.045)
frame()
tip = at(2350, 1300, 0.003)
assert(not frame() and not modelStarted and disconnects == 6 and finishes == 1, "touching Disconnect cancels a live grid")
assert(retained[disconnects] == true and pendingResult[disconnects] == false,
    "closing an untouched grid cancels immediately and leaves the plug seated")
assert(sounds[#sounds - 1] == "ui_hacking_close" and sounds[#sounds] == "ui_hacking_loop_stop")
frame(nil, "parked")
tip = at(1450, 575, 0.045)
opening()
assert(stable())
networkActive = false
assert(not Breach.update(Game.GetPlayer(), 1 / 90, nil, "returning") and disconnects == 7 and not render and not shown,
    "native network release closes the surface even if Link already moved to its manual-return state")
assert(retained[disconnects] == true, "native closure of an open puzzle leaves the plug seated")
frame(nil, "parked")
opening()
placement = "near"
assert(stable() and math.abs(plane.y - 0.31) < 1e-8, "a close terminal must make the panel move in front of it")
head = Vector4.new(0, 0.45, 1.6, 1)
assert(frame(0.32) and math.abs(plane.y - 0.76) < 1e-8, "keep the panel facing V after forward movement")
placement = "blocked"
assert(not frame(0.32) and render and not backed and commits == 3, "occlusion hides the backing and suspends touch")
assert(not frame(1) and not render and not shown and disconnects == 8,
    "release the cable if all candidate placements are blocked")
frame(nil, "parked")
head = Vector4.new(0, 0, 1.6, 1)
placement = "clear"
opening()
assert(stable())
placement, state = "blocked", 2
assert(not frame(0.32) and render)
assert(not frame(1) and render and finishes == 2,
    "hold the result controller while the native closing animation runs")
assert(not frame() and not render and disconnects == 9)
assert(retained[disconnects] == true, "automatic native result delivery leaves the plug seated too")
frame(nil, "parked")
appliance = {
    IsA = function(_, name) return name == "VendingMachine" end,
    GetWorldPosition = function() return Vector4.new(-0.65, 0.15, 0, 1) end,
}
state, placement = 1, "clear"
opening()
assert(stable() and math.abs(plane.x - 0.095) < 1e-8,
    "place the panel away from the vendor's screen even when its visual geometry has no collider")
networkActive = false
frame()
frame(nil, "parked")
appliance = nil
assert(freezeWrites == 0, "the default setting leaves the world running")
freezeWorld = true
opening()
frame()
assert(not worldFrozen, "the initial texture and controller are prepared at normal speed")
assert(stable() and worldFrozen)
freezeWorld = false
assert(frame() and not worldFrozen, "turning the setting off releases its dilation immediately")
freezeWorld = true
assert(frame() and worldFrozen, "the option can be applied on an already opened panel")
tracking = false
assert(frame(2) and frame(2) and worldFrozen, "the world stays frozen while the hands are away")
tracking = true
assert(frame() and worldFrozen)
local sliderX = require("breach_panel").sliderX
grip = 0.8
tip = at(sliderX, 850, 0.045)
frame()
frame()
tip = at(sliderX, 850, 0.003)
assert(frame() and backed == 5 and textWidgets["50 %"], "touch the opacity slider with the pointing grip held")
tip = at(sliderX, 1055, 0.003)
assert(frame() and not backed and textWidgets["0 %"], "drag to a truly transparent backing")
tip = at(sliderX, 645, 0.003)
assert(frame() and backed == true and textWidgets["100 %"], "slide back to the full matte backing")
local function screenPoint(x, y, scale)
    local dx, dy = (x / 3200 - 0.5) * scale, (0.5 - y / 1600) * scale * 0.5
    return { plane.x + dx * planeRight.x + dy * planeUp.x,
        plane.y + dx * planeRight.y + dy * planeUp.y, plane.z + dx * planeRight.z + dy * planeUp.z }
end
local function grab(x, y, scale)
    grip, tip = 0, at(x, y, 0.04, scale)
    local point = screenPoint(x, y, scale)
    rightHand = Vector4.new(point[1], point[2] - 0.085, point[3], 1)
    frame()
    tip, grip = invalid, 0.8 -- curling the hand loses the open-index sample
    frame()
end
local function pull(x, y, z)
    rightHand = Vector4.new(rightHand.x + x, rightHand.y + y, rightHand.z + z, 1)
    assert(frame(0.045))
end
local function settle(frames)
    for _ = 1, frames or 16 do assert(frame()) end
end
local oldHandle = screenPoint(518, 800, 0.70)
rightHand = Vector4.new(oldHandle[1], oldHandle[2] - 0.085, oldHandle[3], 1)
grip, tip = 0, at(518, 800, 0.040)
frame()
grip, tip = 0.8, at(690, 800, 0.003)
frame()
local still = plane
pull(0.05, 0.02, 0.01)
assert(plane == still and commits == 3, "an index already on the board discards the old handle")
grab(2682, 810, 0.70)
assert(edgePoses[1] and not edgePoses[0] and edgeFingers[1][1] > 0 and edgeFingers[1][1] < 0.52,
    "the grabbing index curls from its current pose using calibrated flexion")
local previousPlane = plane
local grabbedAt = screenPoint(2682, 810, 0.70)
pull(0.15, 0.035, 0.05)
settle()
assert(plane.x > previousPlane.x + 0.10 and math.abs(plane.y - previousPlane.y) > 0.01
    and plane.z > previousPlane.z + 0.025 and planeRight.y < -0.1 and commits == 3,
    ("side drag should move in 3D and face the player: dx %.3f dy %.3f dz %.3f, yaw basis %.3f, commits %d")
        :format(plane.x - previousPlane.x, plane.y - previousPlane.y, plane.z - previousPlane.z, planeRight.y, commits))
local math3d = require("personal_link_math")
assert(math3d.dist(screenPoint(2682, 810, 0.70), math3d.add(grabbedAt, {0.15, 0.035, 0.05})) < 0.001,
    "the grabbed edge stays in the hand as the panel turns")
assert(edgeFingers[1][0] == 0.35 and edgeFingers[1][1] == 0.52 and edgeFingers[1][2] == 0.62)
local writes, checks = 0, clearanceChecks
for _ = 1, 20 do
    local previous = plane
    rightHand = Vector4.new(rightHand.x + 0.001, rightHand.y, rightHand.z, 1)
    frame()
    if previous ~= plane then writes = writes + 1 end
end
assert(writes >= 16 and clearanceChecks - checks >= writes,
    "move most frames at 90 Hz and check every pose actually displayed")
settle()
local beforeObstacle = plane
clipAtX = plane.x + 0.005
pull(0.060, 0, 0)
settle()
assert(plane.x < clipAtX, "a blocked movement must stop at the last cleared preview")
clipAtX, clipUntilX = plane.x + 0.04, plane.x + 0.11
pull(0.08, 0, 0)
settle()
assert(plane.x < clipAtX and plane.x >= beforeObstacle.x,
    "a move must not cross an obstacle simply because its endpoint is clear")
clipAtX = nil
aimTracking = false
assert(frame() and edgePoses[1],
    "a lost aim sample preserves the drag through the raw grip")
aimTracking = true
grip = 0
frame()
assert(not edgePoses[1], "releasing a grip returns the fingers to the native interpolation")
settle()
assert(not edgePoses[1], "the released hand returns to native tracking")
grip, tip, aimTracking = 0, invalid, false
local corner = screenPoint(2747, 42, 0.70)
rightHand = Vector4.new(corner[1], corner[2] - 0.16, corner[3], 1)
visualPalm = Vector4.new(corner[1], corner[2] - 0.035, corner[3], 1)
frame()
grip = 0.8
frame()
assert(edgePoses[1], "the visible palm can catch a corner with the raw grip and no aim ray")
aimTracking, visualPalm = true, nil
local opposite = screenPoint(3200 - 2682, 1600 - 107, 0.70)
local resizeWrites, checkStart, switches = 0, clearanceChecks, backingSwitches
for _ = 1, 20 do
    local last = backing.visualScale
    rightHand = Vector4.new(rightHand.x + 0.0025, rightHand.y - 0.001, rightHand.z + 0.002, 1)
    assert(frame())
    if backing.visualScale ~= last then resizeWrites = resizeWrites + 1 end
    local size = backing.visualScale and backing.visualScale[1] / 0.458 * 0.70 or 0.70
    assert(math3d.dist(screenPoint(3200 - 2682, 1600 - 107, size), opposite) < 0.00001,
        "each visible resize step anchors the opposite corner")
end
assert(resizeWrites >= 17 and clearanceChecks - checkStart >= resizeWrites and backingSwitches == switches,
    "resize at 90 Hz without blinking the backing, after testing the current pose")
pull(0.30, -0.11, 0.14)
settle()
assert(math.abs(backing.visualScale[1] - 0.458 * 0.90 / 0.70) < 1e-8,
    "a corner resizes the backing and grid after releasing a side")
grab(1600, 47, 0.90)
previousPlane = plane
pull(0.01, -0.06, 0.07)
settle()
assert(plane.z > previousPlane.z + 0.055, "the top grip can move the resized board")
grab(1600, 1544, 0.90)
previousPlane = plane
pull(0.02, 0.03, -0.055)
settle()
assert(plane.z < previousPlane.z - 0.045, "the bottom grip can move the same board again")
grab(518, 1488, 0.90)
pull(0.29, -0.11, 0.17)
settle(24)
assert(math.abs(backing.visualScale[1] - 0.458 * 0.55 / 0.70) < 1e-8,
    ("a second corner grab respects the lower size limit (got %.6f)"):format(backing.visualScale[1] / 0.458 * 0.70))
placement = "blocked"
assert(not frame(0.32) and not edgePoses[1] and not worldFrozen, "an occluded panel releases its pose and freeze")
placement = "clear"
assert(frame(0.32) and worldFrozen, "freeze again if the panel is restored")
local afterOcclusion = plane
pull(0.08, 0, 0)
assert(plane == afterOcclusion and not edgePoses[1], "clearing the obstruction does not restart a held grip")
grab(1600, 47, 0.55)
assert(edgePoses[1], "reopening the grip can start a fresh hold after an occlusion")
drawn = 1
frame()
assert(not edgePoses[1], "drawing a weapon releases the shared finger layer")
drawn = 0
grab(1600, 47, 0.55)
assert(edgePoses[1])
networkActive = false
frame()
assert(not edgePoses[1] and not worldFrozen, "native disconnect clears the hand pose and freeze immediately")
freezeWorld = false
frame(nil, "parked")
grip = 0
tip = at(1450, 575, 0.045, 0.55)
local liveModels, nativeRequests, cancelled = {}, 0, 0
Game.VRSpawnTemplate = function(path)
    assert(path == "netrunnervr\\breach\\controller.ent")
    nativeRequests = nativeRequests + 1
    spawnCount = spawnCount + 1
    local id = { hash = spawnCount, model = true, managed = true }
    if nativeRequests > 1 then liveModels[id] = modelEntity end
    return id
end
Game.VRSpawnedEntity = function(id) return liveModels[id] end
Game.VRSpawnDelete = function(id)
    liveModels[id] = nil
    removals, cancelled = removals + 1, cancelled + 1
    return true
end
local findEntity = Game.FindEntityByID
Game.FindEntityByID = function(id) return (not id.managed) and findEntity(id) or nil end
opening()
assert(not frame() and modelStarted and nativeRequests == 1)
assert(not frame(3.65) and cancelled == 1 and nativeRequests == 1
    and sounds[#sounds] == "ui_hacking_loop_stop", "cancel the previous pending model before retrying")
assert(not frame(0.35) and nativeRequests == 2, "retry once within the existing connection")
assert(stable() and nativeRequests == 2)
networkActive = false
frame()
frame(nil, "parked")
opening()
assert(stable())
state, successReady = 2, true
frame()
assert(frame(30.1) and finishes == 3, "an unattended result is submitted through the native controller")
assert(not frame() and retained[disconnects] == true, "result expiry waits for manual cable removal")
Breach.shutdown()
assert(removals == spawnCount and not shown and not enabled and closes == disconnects and routeWrites == 2)

-- A third-party jack may still be playing its insertion while the overlay is open.
routeQueued = false
Breach.update(player, 0.02, nil, "parked")
assert(enabled)
Breach.shutdown(nil, "overlay", true)
assert(enabled, "keep catching a delayed third-party signal during the overlay")
routeQueued = true
local beforeDelayedCancel = disconnects
Breach.shutdown(device, "overlay", true)
assert(enabled and disconnects == beforeDelayedCancel + 1 and not shown,
    "a late request is cancelled while the overlay stays open")
Breach.shutdown()
assert(not enabled)

local preview = Panel.build(widget(), 2)
local programs = {
    "-\nPremier\nFF  1C\nRécompense A\n10",
    "-\nSecond\n1C  55\nRécompense B\n00",
}
local view = { programs = programs, cells = { "FF", "1C", "55", "BD" }, playable = {}, buffer = {}, capacity = 6, network = {} }
Panel.paint(preview, view)
local row, nextRow = preview.programs[1], preview.programs[2]
local initialX = row.codes[1].margin.left
local othersX = nextRow.codes[1].margin.left
local titleX, rewardX = row.title.margin.left, row.reward.margin.left
local codePitch = row.codes[2].margin.left - initialX
programs[1] = "-\nPremier\nFF  1C\nRécompense A\n00\n2"
Panel.paint(preview, view)
assert(math.abs(row.codes[1].margin.left - initialX - 2 * codePitch) < 0.01
    and nextRow.codes[1].margin.left == othersX and row.title.margin.left == titleX and row.reward.margin.left == rewardX,
    "native shift moves only the codes of that sequence by the number of buffer slots")
local shiftedX = row.codes[1].margin.left
programs[1] = "+\nPremier\nFF  1C\nRécompense A\n11\n-1"
Panel.paint(preview, view)
assert(row.codes[1].margin.left == shiftedX and row.codes[1].tint.Green == colors.green[2],
    "a completed row keeps its last placement when native layout is unavailable")
Panel.finish(preview, true, true)
assert(preview.exitLabel.text == "FERMER")
local sideHandle = Panel.control(Vector4.new(2682 / 3200, 0.5, 0, 1))
local function controlAt(x)
    local hit = Panel.control(Vector4.new(x / 3200, 0.5, 0, 1))
    return hit and hit.kind
end
assert(controlAt(2730) == "move" and controlAt(2760) == nil and controlAt(2790) == "opacity",
    "the right grip and opacity slider have disjoint targets with a gap")
local side = preview.handles[sideHandle]
assert(side.visual.visible == false, "hide inactive handles before the hand approaches")
local approaching = { palm = Vector4.new(2682 / 3200, 0.5, 0.105, 1) }
Panel.reveal(preview, {}, { approaching }, 0.70, 0.05)
assert(side.visual.visible and side.alpha > 0 and side.alpha < 0.4, "fade in from the tracked palm")
Panel.highlight(preview, nil, sideHandle)
Panel.reveal(preview, {}, {}, 0.70, 0.25)
assert(side.alpha > 0.9, "a held handle stays fully visible during the gesture")
Panel.highlight(preview, nil)
Panel.reveal(preview, {}, {}, 0.70, 0.06)
assert(side.visual.visible and side.alpha < 0.75, "fade out after dropping the handle")
Panel.reveal(preview, {}, {}, 0.70, 0.6)
assert(side.visual.visible == false, "hide fully after both hands leave")
print("OK - hidden engine controller, world breach, physical presses and safe disconnect")
