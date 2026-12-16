local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local Widget = {}
Widget.__index = Widget
function Widget.new(name)
    return setmetatable({ name = name, visible = true, opacity = 1, children = {} }, Widget)
end
for _, name in ipairs({ "Anchor", "AnchorPoint", "RenderTransformPivot", "Margin", "Scale", "Size", "Rotation",
    "AtlasResource", "TexturePart" }) do
    Widget["Set" .. name] = function(self, value)
        self[name] = value
        self[name .. "Writes"] = (self[name .. "Writes"] or 0) + 1
    end
    Widget["Get" .. name] = function(self) return self[name] end
end
function Widget:SetTintColor(color) self.color = color end
function Widget:SetOpacity(opacity) self.opacity = opacity end
function Widget:SetVisible(visible) self.visible = visible end
local drawn = 0
function Widget:Reparent(parent)
    drawn = drawn + 1
    self.parent, self.order = parent, drawn
    parent.children[self] = self
end
function Widget:RemoveChild(child) assert(self.children[child]); self.children[child] = nil; child.parent = nil end
function Widget:GetParentWidget() return self.parent end

IsDefined = function(value) return value ~= nil and value ~= false end
NameToString = function(value) return value end
CName = { new = NameToString }
Vector2, inkMargin, HDRColor = CName, CName, CName
Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
inkCanvas, inkRectangleWidget, inkTextWidget, inkImageWidget = Widget, Widget, Widget, Widget
inkEAnchor = { TopLeft = "top left" }
local logs = {}
spdlog = { info = function(message) logs[#logs + 1] = message end }
TweakDB = { GetRecord = function(_, id)
    return id ~= "broken" and {
        AtlasResourcePath = function() return "atlas" end,
        AtlasPartName = function() return id end,
    } or nil
end }

local Hud = Widget.new("inkHUDLayer")
Hud.Size = { X = 2000, Y = 2200 }
local hudReady = true
-- One entry per hacked target: the upload in progress first, then what waits behind it.
local uploads, tracked, forgotten, ready = {}, {}, {}, nil
local anchorAt = { x = 1, y = 6, z = 2, w = 1 }
local player = {
    NetrunnerVRHackTargetCount = function(_, shown) ready = shown; return #tracked end,
    NetrunnerVRHackTarget = function(_, index) return { hash = tracked[index + 1] } end,
    NetrunnerVRForgetHackTarget = function(_, id)
        forgotten[#forgotten + 1] = id.hash
        for i, hash in ipairs(tracked) do
            if hash == id.hash then table.remove(tracked, i); break end
        end
    end,
    NetrunnerVRHackState = function(_, id)
        local upload = uploads[id.hash]
        return upload and { #upload.icons, upload.progress } or {}
    end,
    NetrunnerVRHackIcon = function(_, id, index) return uploads[id.hash].icons[index + 1] end,
    NetrunnerVRHackAnchor = function() return anchorAt end,
}
Game = { VRInkLayer = function()
    return hudReady and { GetVirtualWindow = function() return Hud end } or nil
end }
local projection = { x = 0, y = 0, z = 6, w = 1 }
VRWorldMarkerScreenPoint = function(point) assert(point == anchorAt); return projection end
local anchors = {}
VRWorldMarkerAnchor = function(widget, point) anchors[widget] = point end

local Indicator = require("hack_indicator")
local function roots()
    local found = {}
    for _, child in pairs(Hud.children) do found[#found + 1] = child end
    return found
end
-- What the player can read: the visible icons from the left (upload in progress) to the right.
local function icons(root)
    local found = {}
    for _, tile in pairs(root.children) do
        if tile.visible then
            for _, node in pairs(tile.children) do
                if node.TexturePart and node.visible then
                    local size = tile.Scale.X
                    found[#found + 1] = { part = node.TexturePart, size = size, order = tile.order,
                        x = tile.Margin.left + tile.Size.X * size / 2, y = tile.Margin.top + tile.Size.Y * size / 2 }
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.x < b.x end)
    local names = {}
    for i, icon in ipairs(found) do names[i] = icon.part end
    return table.concat(names, ","), found
end

-- Nothing uploading: nothing on the HUD, and the game's own indicator steps aside in advance.
Indicator.update(player, true, 0.1)
assert(#roots() == 0 and ready == true)

-- The reported bug: two hacks sent to the same enemy must show both, the running one first.
tracked, uploads = { 10 }, { [10] = { icons = { "overheat", "synapse" }, progress = 0.25 } }
Indicator.update(player, true, 0.1)
local root = roots()[1]
assert(#roots() == 1 and root.visible and icons(root) == "overheat,synapse")
assert(anchors[root] == anchorAt, "the indicator is lifted to the target's depth, so both eyes see it there")

-- The running hack stands on the projected point; the queue goes to its right and does not move it.
local _, row = icons(root)
local centre = root.Margin.left + row[1].x * root.Scale.X
local bottom = root.Margin.top + root.Size.Y * root.Scale.Y
assert(math.abs(centre - 1000) < 0.5 and math.abs(bottom - 1100) < 0.5)

-- Progress fills the running tile from the bottom.
local function heights()
    local found = {}
    for _, tile in pairs(root.children) do
        for _, node in pairs(tile.children) do if node.Size then found[node] = { node.Size.Y, tile } end end
    end
    return found
end
local low = heights()
uploads[10].progress = 0.75
Indicator.update(player, true, 0.1)
local bars = 0
for node, high in pairs(heights()) do
    if high[1] ~= low[node][1] then
        bars = bars + 1
        assert(high[1] > low[node][1] * 2.5 and high[2].Size.Y == node.Margin.top + node.Size.Y)
        assert(high[2].Scale.X == 1, "the running hack's tile")
    end
end
assert(bars == 1)

-- A third one joins, then the first completes: the next one takes its place.
uploads[10] = { icons = { "overheat", "synapse", "suicide" }, progress = 0.9 }
Indicator.update(player, true, 0.1)
assert(icons(root) == "overheat,synapse,suicide")

-- Side by side as in the game (quick_hack_mappin.inkwidget): one line, its spacing, its sizes, the first on top.
uploads[10] = { icons = { "overheat", "synapse", "suicide", "ping" }, progress = 0.9 }
Indicator.update(player, true, 0.1)
local _, four = icons(root)
for i, expected in ipairs({ { 0, 1 }, { 68, 0.8 }, { 129, 0.7 }, { 169, 0.6 } }) do
    assert(math.abs(four[i].x - four[1].x - expected[1]) < 0.01 and four[i].size == expected[2], "tile " .. i)
    assert(math.abs(four[i].y - four[1].y) < 0.01, "same height")
    assert(i == 1 or four[i].order < four[i - 1].order, "each one slides under the previous")
end
uploads[10] = { icons = { "synapse", "suicide" }, progress = 0 }
Indicator.update(player, true, 0.1)
assert(icons(root) == "synapse,suicide")

-- Same icons, same place: nothing is written again while the target and the head stand still.
local writes = root.MarginWrites
local iconWrites = 0
for _, tile in pairs(root.children) do
    for _, node in pairs(tile.children) do iconWrites = iconWrites + (node.TexturePartWrites or 0) end
end
for _ = 1, 5 do Indicator.update(player, true, 0.1) end
local after = 0
for _, tile in pairs(root.children) do
    for _, node in pairs(tile.children) do after = after + (node.TexturePartWrites or 0) end
end
assert(root.MarginWrites == writes and after == iconWrites)

-- Between two queued hacks the game has no upload for a moment: the indicator must not blink.
uploads[10] = nil
Indicator.update(player, true, 0.1)
assert(root.visible and #forgotten == 0)
uploads[10] = { icons = { "suicide" }, progress = 0.1 }
Indicator.update(player, true, 0.1)
assert(root.visible and icons(root) == "suicide")

-- Two enemies at once: one indicator each.
tracked, uploads[20] = { 10, 20 }, { icons = { "overheat" }, progress = 0.5 }
Indicator.update(player, true, 0.1)
assert(#roots() == 2)

-- Out of view or behind the head, in a menu: hidden, and back afterwards.
for _, point in ipairs({ { x = 1.2, y = 0, z = 6, w = 1 }, { x = 0, y = 0, z = 6, w = 0 }, { x = 0, y = 0, z = 0.1, w = 1 } }) do
    projection = point
    Indicator.update(player, true, 0.1)
    assert(not root.visible)
end
projection = { x = 0, y = 0, z = 6, w = 1 }
Indicator.update(player, true, 0.1)
assert(root.visible)
Indicator.update(player, false, 0.1)
assert(not root.visible)
Indicator.update(player, true, 0.1)
assert(root.visible)

-- The last hack lands: the indicator goes away and the target is forgotten.
uploads = {}
for _ = 1, 10 do Indicator.update(player, true, 0.1) end
assert(#roots() == 0 and #tracked == 0 and #forgotten == 2)
local ended = 0
for _, message in ipairs(logs) do if message:find("Indicateur de hack · terminé", 1, true) then ended = ended + 1 end end
assert(ended == 2, "each indicator leaves its result in the log")

-- An icon the game does not know still leaves its tile and its progress.
tracked, uploads = { 30 }, { [30] = { icons = { "broken" }, progress = 0.5 } }
Indicator.update(player, true, 0.1)
assert(#roots() == 1 and icons(roots()[1]) == "" and roots()[1].visible)

-- Without the HUD layer, the game keeps its own indicator.
hudReady = false
Indicator.shutdown(player)
assert(#roots() == 0 and ready == false)
Indicator.update(player, true, 0.1)
assert(ready == false and #roots() == 0)

-- Scripts older than this module: no error, nothing drawn.
hudReady = true
Indicator.update({}, true, 0.1)
Indicator.shutdown({})
print("OK - indicateur de hacks au-dessus de la cible")
