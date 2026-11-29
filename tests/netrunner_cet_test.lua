local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

if arg[2] then
    -- Reuse the feature tests with the adapter in its own CET-like environment. Their stubs are
    -- only visible through the simulated Game index and never as bare globals in that adapter.
    local function isNative(name)
        return name:match("^VR[A-Z]") or name:match("^GetVR[A-Z]") or name:match("^SetVR[A-Z]")
            or name:match("^NetrunnerVRBreach[A-Z]")
    end
    local game = setmetatable({}, {
        __index = function(_, name)
            local underlying = _G.Game
            local fn = underlying and underlying[name] or _G[name]
            if not fn then error("Unknown RTTI global: " .. name) end
            return fn
        end,
    })
    local sandbox = setmetatable({ Game = game }, {
        __index = function(_, name)
            if name ~= "_G" and name ~= "getfenv" and not isNative(name) then return _G[name] end
        end,
    })
    package.loaded.vr_api = assert(loadfile(mod .. "/vr_api.lua", "t", sandbox))()
    dofile(arg[2])
    return
end

local exports = {}
Game = setmetatable({}, {
    __index = function(_, name)
        local fn = exports[name]
        if not fn then error("Unknown RTTI global: " .. name) end
        return fn
    end,
})

local Native = require("vr_api")
assert(Native.GetVRSharedSlot == nil, "lookup must allow natives that register after the module loads")
assert(Native.SetVRHapticPulse == nil, "an absent optional native must behave like nil")

exports.GetVRSharedSlot = function(slot) return slot == 155 and 1 or 0 end
exports.VRSpawnTemplate = function(path, _, _, _, tags) return path .. tags[1] end
exports.NetrunnerVRBreachSelectNative = function(_, _, cell, size) return cell < size * size end
assert(Native.GetVRSharedSlot(155) == 1, "CET controller slot is available")
assert(Native.VRSpawnTemplate("surface", nil, nil, nil, { "_tag" }) == "surface_tag",
    "the Game lookup preserves arguments, including nils")
assert(Native.NetrunnerVRBreachSelectNative(nil, nil, 15, 4), "CET can reach Netrunner's RED4ext DLL")

GetVRSharedSlot = function() return 0.5 end
assert(Native.GetVRSharedSlot(155) == 0.5, "legacy VR globals take precedence")
GetVRSharedSlot = nil
assert(Native.GetVRSharedSlot(155) == 1, "CET works with the legacy globals absent")
exports.GetVRSharedSlot = function() return 2 end
assert(Native.GetVRSharedSlot(155) == 2, "late Game replacement does not keep a stale callable")

print("OK Netrunner CET bridge")
