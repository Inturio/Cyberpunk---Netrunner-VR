local path = assert(arg[1], "expected path to Netrunner VR Lua modules")
package.path = path .. "/?.lua;" .. package.path

local nativePanel = { opacity = 0.8, visible = true }
function nativePanel:GetOpacity() return self.opacity end
function nativePanel:SetOpacity(opacity) self.opacity = opacity end
function nativePanel:FlagForVisualInvalidation() end
local controller = {
    GetRootWidget = function() return nativePanel end,
    PL_Visible = function() return nativePanel.visible end,
}

local frame, projects = nil, true
package.loaded.wrist = {
    update = function(view)
        frame = view and projects and view or nil
        return frame ~= nil
    end,
    healthy = function() return true end,
}
local tracked = true
package.loaded.vr_api = { VRHandRawWorld = function() return { w = tracked and 1 or 0 } end }
local warning
spdlog = { info = function() end, warning = function(message) warning = message end }
IsDefined = function(value) return value ~= nil end

local origin = { 0.18, 0.39, 1.6 }
local body = { x = 0, y = 0, z = 0 }
local player = {
    GetEntityID = function() return { hash = 1 } end,
    GetWorldPosition = function() return body end,
}
local target = { GetEntityID = function() return { hash = 2 } end }
local linkedTarget, state = target, 3
local selected, actions = nil, {}
local plugin = {
    State = function() return state end,
    GetPlayer = function() return player end,
    LinkedTarget = function() return linkedTarget end,
    SelectNativeEntry = function(_, entry) selected = entry end,
    Run = function(_, entry)
        assert(selected == entry, "the native selection is synchronized before executing the exact entry")
        actions[#actions + 1] = entry
    end,
}
Game = {
    GetScriptableSystemsContainer = function()
        return { Get = function(_, name) return name == "PersonalLinkSystem" and plugin or nil end }
    end,
}
CName = { new = function(value) return value end }
local Wheel = require("personal_link_wheel")
assert(not Wheel.install(), "no hooks or renderer needed before CET is available")
local hooks = {}
ObserveAfter = function(class, method, callback)
    assert(class == "QuickhacksListGameController")
    hooks[method] = callback
end
assert(Wheel.install())

local aimedRow, distance = nil, 0
local function tick(pressed, id)
    return Wheel.update(player, id or target:GetEntityID(), 0, pressed == true, 0.016,
        function() return { origin[1], origin[2], origin[3] } end,
        function(radial)
            assert(radial.first == 1 and radial.floating and radial.count <= 8)
            return aimedRow, distance, { x = distance, y = 0 }
        end)
end
local function center()
    aimedRow, distance = nil, 0
    return tick()
end
local function aim(index, pressed)
    aimedRow, distance = index, 0.1
    return tick(pressed)
end
local function show(entries, index)
    hooks.PL_Show(controller, target, entries, index or 0, nil)
end
local function entry(label, enabled)
    return { id = "device_action", label = label, enabled = enabled ~= false }
end

assert(not tick() and nativePanel.opacity == 0.8, "no PL_Show leaves the native interface alone")
local first, second, blocked = entry("Open"), entry("Close"), entry("Locked", false)
show({ first, second, blocked })
assert(not tick(false, { hash = 7 }), "a menu opened for another target is never hidden")
assert(center() and frame.radialIdle and nativePanel.opacity == 0 and nativePanel.visible)
assert(aim(1, true) and #actions == 0 and frame.title == "Close", "a click on a new detent must wait")
assert(tick(true) and #actions == 1 and actions[1] == second, "dispatch uses the entry, even with repeated ids")
tick(true)
assert(#actions == 1, "an action requires returning to center before a new selection")
center()
aim(2)
tick(true)
assert(#actions == 1 and frame.state == "blocked", "disabled rows remain visible but cannot run")

local many = {}
for i = 1, 10 do many[i] = entry("Action " .. i) end
show(many)
assert(center() and frame.count == 8)
aim(7)
assert(frame.title == "1 / 2 ›")
tick(true)
assert(center() and frame.count == 6 and frame.rows[1].entry == many[7])
aim(3)
assert(tick(true) and #actions == 2 and actions[2] == many[10], "later pages keep exact entries")

center()
aim(1)
local replacement = entry("Replacement")
show({ first, replacement, blocked })
tick(true)
assert(#actions == 2, "a native redraw invalidates the previously shown detent")
center()
aim(1)
tick(true)
assert(#actions == 3 and actions[3] == replacement)

center()
assert(not tick(true) and nativePanel.opacity == 0.8 and frame == nil, "center click restores the native list")
assert(not tick() and not frame, "the wheel stays closed")
assert(tick(true) and nativePanel.opacity == 0, "another grip opens the wheel again")
tracked = false
assert(not tick() and nativePanel.opacity == 0.8 and frame == nil, "tracking loss restores native rendering")
tracked = true
projects = false
assert(not center() and nativePanel.opacity == 0.8, "a failed projection leaves the list available")
projects = true
assert(center() and nativePanel.opacity == 0)
body = { x = 0.25, y = 0, z = 0 }
assert(tick() and math.abs(frame.anchorPoint[1] - (origin[1] + body.x)) < 0.00001)
state = 2
assert(not tick() and nativePanel.opacity == 0.8, "an intrusion in progress does not show the actions wheel")
state = 3
linkedTarget = { GetEntityID = function() return { hash = 5 } end }
assert(not tick() and nativePanel.opacity == 0.8)
linkedTarget = target
assert(tick())
hooks.PL_Hide(controller)
assert(not tick() and nativePanel.opacity == 0.8 and frame == nil and not warning)
print("OK - Personal Link radial entries, pagination, session checks and native fallback")
