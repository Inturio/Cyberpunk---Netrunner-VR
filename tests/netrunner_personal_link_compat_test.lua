local path = assert(arg[1], "expected path to Netrunner VR Lua modules")
package.path = path .. "/?.lua;" .. package.path
local Compat = require("personal_link_compat")

local physicalPort = true
local target = { PL_HasLinkPort = function() return physicalPort end }
assert(not Compat.available() and not Compat.busy() and not Compat.canJack(target) and not Compat.jack(target),
    "the bridge is optional even before the game globals are available")

local present, state, eligible, begin = false, 0, true, true
local requestCount = 0
local liveHost, unplugged = true, 0
local plugin = {
    State = function() return state end,
    CanJackInObject = function(_, object) return eligible and object == target end,
    JackInObject = function(_, object)
        assert(object == target and state == 0)
        requestCount = requestCount + 1
        if begin then state = 4 end
    end,
    IsBreachHost = function(_, object) return object == target end,
    Unplug = function() unplugged = unplugged + 1; state = 1 end,
}
CName = { new = function(value) return value end }
IsDefined = function(value) return value ~= nil end
Game = {
    FindEntityByID = function(id) return liveHost and id == 12 and target or nil end,
    GetScriptableSystemsContainer = function()
        return { Get = function(_, name)
            assert(name == "PersonalLinkSystem")
            return present and plugin or nil
        end }
    end,
}

assert(not Compat.available() and not Compat.busy() and not Compat.canJack(target), "absent optional script system")
present = true
assert(Compat.available() and not Compat.busy() and Compat.canJack(target))
state = "0"
assert(not Compat.busy() and Compat.canJack(target), "numeric conversion is allowed for the state")
for active = 1, 7 do
    state = active
    assert(Compat.busy() and not Compat.canJack(target) and not Compat.jack(target),
        "all third-party non-idle states own their session")
end
state = nil
assert(not Compat.available() and not Compat.busy() and not Compat.jack(target),
    "an incompatible binding cannot stop local play or receive a hand-off")
state, eligible = 0, false
assert(not Compat.canJack(target) and not Compat.jack(target) and requestCount == 0)
physicalPort, eligible = false, true
assert(not Compat.canJack(target) and not Compat.jack(target) and requestCount == 0,
    "eligibility for the other mod does not imply a physical port")
assert(not Compat.canJack({}), "targets lacking the Device hook are rejected")
physicalPort = true
eligible, begin = true, false
assert(Compat.canJack(target) and not Compat.jack(target) and requestCount == 1,
    "a refused Void call stays idle")
begin = true
assert(Compat.jack(target) and Compat.busy())
assert(not Compat.jack(target) and requestCount == 2, "no second request once it owns the cable")
state = 0
assert(not Compat.busy() and Compat.canJack(target), "the local link can resume after the external cable is stowed")
state, liveHost = 2, false
assert(not Compat.abortBreach(12) and unplugged == 0, "a missing host cannot cancel some other cable session")
liveHost = true
assert(not Compat.abortBreach(9) and unplugged == 0, "a different host cannot be unplugged")
assert(Compat.abortBreach(12) and unplugged == 1 and state == 1, "an explicit cancel closes only the owned third-party breach")
present = false
assert(not Compat.available() and not Compat.busy() and not Compat.canJack(target),
    "the optional system can disappear on session exit")
print("OK - optional Personal Link Cable hand-off")
