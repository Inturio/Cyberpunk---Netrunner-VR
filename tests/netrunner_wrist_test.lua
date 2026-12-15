local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local hud = { children = {} }
local attachment, anchor, requests, textWidgets, spawns = nil, nil, {}, {}, 0
local created = {}
local screenYOffset, headX, bodyX = 0, 0, 0
local bodyHeading = { i = 0, j = 0, k = 0, r = 1 }
local function widget()
    local node = setmetatable({ children = {} }, {
        __index = function(_, key)
            if key == "Reparent" then
                return function(self, parent)
                    self.parent = parent
                    if parent == hud then attachment = self end
                    parent.children[#parent.children + 1] = self
                end
            end
            if key == "SetVisible" then
                return function(self, visible) self.visible = visible end
            end
            if key == "SetText" then
                return function(self, text) self.content = text; textWidgets[text] = self end
            end
            if key == "SetMargin" then return function(self, margin) self.margin = margin end end
            if key == "SetSize" then return function(self, size) self.size = size end end
            if key == "SetScale" then return function(self, scale) self.scale = scale end end
            if key == "SetRotation" then return function(self, degrees) self.rotation = degrees end end
            if key == "SetOpacity" then return function(self, opacity) self.opacity = opacity end end
            if key == "SetTintColor" then return function(self, color) self.color = color end end
            if key == "SetRenderTransformPivot" then return function(self, pivot) self.pivot = pivot end end
            if key == "SetWrappingAtPosition" then return function(self, width) self.wrap = width end end
            if key == "GetDesiredSize" then return function() return { Y = 70 } end end
            return function() end
        end,
    })
    created[#created + 1] = node
    return node
end
function hud:GetSize() return { X = 3840, Y = 2160 } end
function hud:IsA(name) return name == "inkVirtualWindow" end
function hud:RemoveChild(child)
    assert(child == attachment)
    attachment = nil
end

inkCanvas = { new = widget }
inkRectangleWidget = { new = widget }
inkImageWidget = { new = widget }
inkTextWidget = { new = widget }
inkEAnchor = { TopLeft = 0 }
inkMargin = { new = function(t) return t end }
HDRColor = { new = function(t) return t end }
Vector2 = { new = function(t) return t end }
Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
Quaternion = { new = function() return {} end }
CName = { new = function(name) return name end }
Game = {
    VRInkLayer = function() return { GetVirtualWindow = function() return hud end } end,
    GetPlayer = function()
        return {
            GetWorldPosition = function() return Vector4.new(bodyX, 0, 0, 1) end,
            GetWorldOrientation = function() return bodyHeading end,
        }
    end,
}
spdlog = { info = function() end, warning = function(message) error(message) end }
exEntitySpawner = { Spawn = function() spawns = spawns + 1 end }
function IsDefined(value) return type(value) == "table" end
function VRHandRawWorld(side)
    requests[#requests + 1] = side
    return Vector4.new(side == 0 and -0.15 or 0.15, 0.48, 0, 1)
end
function VRViewWorldPos() return Vector4.new(headX, 0, 0.5, 1) end
function VRViewWorldRot() return { i = 0, j = 0, k = 0, r = 1 } end
function VRWorldMarkerScreenPoint(world)
    return Vector4.new(world.x, screenYOffset - world.z, world.y, 1)
end
function VRWorldMarkerAnchor(node, world)
    assert(node == attachment)
    anchor = world
end

local function same(color, rgb)
    return color and math.abs(color.Red - rgb[1]) < 1e-6 and math.abs(color.Green - rgb[2]) < 1e-6
        and math.abs(color.Blue - rgb[3]) < 1e-6
end

local Theme = require("theme")
local Locale = require("locale")
local C = Theme.color
local Wrist = require("wrist")
local rows = {
    { label = "Surchauffe", cost = 5, state = "ready" },
    { label = "Court-circuit", cost = 10, state = "blocked", cooldown = 0.5 },
}
local view = {
    index = 0, count = 2, target = "test", state = "ready", hand = 0, rows = rows,
    title = "Surchauffe", description = "Inflige des dégâts thermiques pendant toute la durée.",
    category = "Combat", upload = 1.5, duration = 10, cooldown = 0,
    ram = 12, maxRam = 16, cost = 5, queue = { "Surchauffe", "Court-circuit" },
}
assert(Wrist.update(view, 1 / 90))
assert(attachment.visible and anchor.x < 0 and spawns == 0)
local firstDescription = textWidgets[view.description]
local panel = firstDescription.parent
assert(panel.visible and firstDescription.wrap == 904 and panel.parent == attachment)
local function rayTo(x, y, z)
    return Vector4.new((x - headX) / y, 1, (z - 0.5) / y, 1)
end
do
    local cardOffsetX = (panel.margin.left - attachment.size.X / 2 + panel.size.X * panel.scale.X / 2) / 3200
    local cardOffsetY = (panel.margin.top - attachment.size.Y / 2 + panel.size.Y * panel.scale.Y / 2) / 3200
    local origin = { anchor.x, anchor.y, anchor.z }
    assert(Wrist.gazeOverWheel(rayTo(anchor.x + cardOffsetX, anchor.y, anchor.z - cardOffsetY), origin, 1) == true,
        "the visible card also blocks gaze transfer")
end
assert(panel.margin.top > attachment.size.Y / 2 + 360, "the description sits below the wheel")
assert(firstDescription.margin.top > textWidgets[view.title].margin.top)
assert(textWidgets["Quickhack  ·  Combat"] and textWidgets["1 / 2"], "card header names category and position")
assert(textWidgets["Coût 5 RAM   ·   Envoi 1,5 s   ·   Durée 10 s"], "stats line lists the vanilla timings")
local queue = textWidgets["File de quickhacks\nEn cours · Surchauffe\n1. Court-circuit"]
assert(queue and queue.visible, "the card shows the current upload followed by the native queue")

-- Memory bar: 7 free cells, the 5-RAM cost pulsing in red, 4 cells already spent.
local ram = textWidgets["12 / 16"].parent
assert(textWidgets["-5"].parent == ram and ram.parent == panel)
assert(#ram.children == 3 + 16)
for i = 1, 16 do
    local color = ram.children[i + 3].color
    if i <= 7 then assert(same(color, C.cyan), "free cell " .. i)
    elseif i <= 12 then assert(same(color, C.redHot), "cost cell " .. i)
    else assert(same(color, C.redDeep), "spent cell " .. i) end
end
local before = ram.children[11].opacity
local arc
for _, node in ipairs(created) do
    if #node.children == 80 then arc = node end
end
assert(arc and arc.visible, "the RAM arc is visible")
assert(same(arc.children[2].color, C.cyan) and same(arc.children[38].color, C.redHot)
    and same(arc.children[80].color, C.redDeep), "the arc has free, preview and spent RAM")
local arcBefore = arc.children[38].opacity
Wrist.update(view, 0.07)
assert(ram.children[11].opacity ~= before, "the RAM cost pulses")
assert(arc.children[38].opacity ~= arcBefore, "the arc also pulses the cost")

-- Tiles carry their RAM cost; the sweep points at the selection.
assert(textWidgets["5"] and textWidgets["10"], "each tile shows its RAM cost")
local coolingTile = textWidgets["10"].parent
local function visibleCooldownMarks()
    local visible = 0
    for _, node in ipairs(coolingTile.children) do
        if node.visible and same(node.color, C.yellow) and node.opacity == 0.82 then visible = visible + 1 end
    end
    return visible
end
assert(visibleCooldownMarks() == 12, "a half-finished cooldown paints half the tile's rim")
local function sweepRotation()
    for _, node in ipairs(created) do
        local rotation = rawget(node, "rotation")
        if rotation and #node.children > 10 then return rotation end
    end
end
assert(sweepRotation() == 0)

view.hand, view.index, view.state = 1, 1, "blocked"
view.title, view.description, view.reason = "Court-circuit", "Perturbe les implants.", "RAM insuffisante"
view.ram, view.cost = 3, 10
view.queue = {}
view.rows = { rows[1], { label = "Court-circuit", cost = 10, state = "blocked" } }
screenYOffset = 0.38
headX = 0.18
assert(Wrist.update(view, 1 / 90) and Wrist.update(view, 1 / 90))
assert(requests[1] == 0 and requests[#requests] == 1 and anchor.x > 0 and spawns == 0)
assert(panel.visible, "the selected hack remains readable on the right hand")
assert(math.abs(sweepRotation() - 120) < 1e-6, "the sweep turns to the second slot")
local pivotY = attachment.pivot.Y * attachment.size.Y
local centerY = attachment.margin.top + pivotY
local panelBottom = centerY + (panel.margin.top - pivotY + panel.size.Y * panel.scale.Y) * attachment.scale.Y
assert(panelBottom <= 2160 * 0.97 + 1e-6, "card must stay above the lower view margin")
assert(same(ram.children[4].color, C.redHot) and same(ram.children[7].color, C.redDeep))
assert(textWidgets[view.description] == firstDescription and textWidgets[view.reason].visible)
assert(not queue.visible and visibleCooldownMarks() == 0, "queue and cooldown marks clear when their data is gone")
view.state, view.description = "ready", ""
assert(Wrist.update(view, 1 / 90))
assert(not firstDescription.visible and not textWidgets["RAM insuffisante"].visible)
view.radialIdle = true
assert(Wrist.update(view, 1 / 90) and not panel.visible, "an idle wheel hides the card")
view.radialIdle = false
view.anchor, view.floatingOffset, view.scale = "floating", { 0.42, -0.1, -0.32 }, 0.65
screenYOffset = 0
assert(Wrist.update(view, 1 / 90))
local startX = anchor.x
local origin = { anchor.x, anchor.y, anchor.z }
assert(Wrist.gazeOverWheel(rayTo(anchor.x, anchor.y, anchor.z), origin, view.scale) == true,
    "the displayed wheel centre blocks gaze transfer")
assert(Wrist.gazeOverWheel(rayTo(anchor.x + 0.2, anchor.y, anchor.z), origin, view.scale) == false,
    "the nearby scene remains available for gaze transfer")
headX = 0.2
assert(Wrist.update(view, 1 / 90) and anchor.x == startX, "the wheel stays still when the head translates")
bodyX = 0.2
assert(Wrist.update(view, 1 / 90) and math.abs(anchor.x - startX - bodyX) < 1e-6, "the wheel follows V's translation")
bodyHeading = { i = 0, j = 0, k = math.sqrt(0.5), r = math.sqrt(0.5) }
assert(Wrist.update(view, 1 / 90) and math.abs(anchor.x - startX - bodyX) < 1e-6, "the opening heading stays fixed")
NameToString = function(name) return name end
Locale.refresh({ NetrunnerVRLanguage = function() return "en-us" end })
assert(Wrist.update(view, 1 / 90))
assert(textWidgets["Memory"] and textWidgets["Cost 10 RAM   ·   Upload 1.5 s   ·   Duration 10 s"],
    "the HUD labels and decimal separator follow the game's language")
view.healthCost, view.overclockActive, view.overclockTime = 70, true, 4.5
view.traceRisk, view.traceProgress = 10, 0.25
view.queue, view.queueUsed, view.queueCapacity, view.queueProgress = { "Overheat", "Short Circuit" }, 2, 4, 0.5
assert(Wrist.update(view, 1 / 90))
assert(textWidgets["3 RAM + 70 HP   ·   Upload 1.5 s   ·   Duration 10 s\nOverclock · 4.5 s   ·   May accelerate the trace   ·   Tracing · 25%"])
assert(textWidgets["Quickhack queue  ·  2 / 4 slots\nUploading · Overheat  50%\n1. Short Circuit"])
assert(not Wrist.update(nil, 1 / 90) and not attachment.visible)
Wrist.shutdown()
assert(attachment == nil)

local surface = widget()
local display = { Toggle = function(self, visible) self.visible = visible end }
local entity = {
    FindComponentByName = function(_, name)
        if name == "display" then return display end
        return { glitchValue = 0, GetWidget = function() return surface end }
    end,
}
VRWorldMarkerScreenPoint = nil
WorldTransform = { new = function() return { SetPosition = function() end, SetOrientation = function() end } end }
VRMenuSurfaceReady = function() return true end
Game.FindEntityByID = function(id) return id == 1 and entity or nil end
Game.VREntitySetWorldTransform = function() end
exEntitySpawner = { Spawn = function() return 1 end, Despawn = function() end }
assert(not Wrist.update(view, 1 / 90), "the fallback surface spawns before drawing")
assert(Wrist.update(view, 1 / 90) and display.visible, "the surface renders when projection is unavailable")
local worldAttachment = surface.children[1]
local worldCard = worldAttachment.children[2]
assert(worldAttachment.scale.X == 0.65 and worldCard.visible and worldCard.margin.top > worldAttachment.size.Y / 2)
view.scale = 0.60
assert(Wrist.update(view, 1 / 90) and worldAttachment.scale.X == 0.60, "fallback scale also updates live")
Wrist.shutdown()
print("OK - cyberdeck dial follows both hands, shows tile costs, pulses the RAM cost and cleans up")
