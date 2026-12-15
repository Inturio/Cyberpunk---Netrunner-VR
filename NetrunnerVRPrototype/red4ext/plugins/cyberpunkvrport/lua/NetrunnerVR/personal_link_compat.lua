-- Optional bridge to Personal Link Cable. The caller supplies only devices with a physical port.
local Compat = {}
local IDLE = 0
local INSERTING = 2
local DRAWING = 4
local LAST_STATE = 7
local systemName
local watcherInstalled

local function lookup()
    local container = Game.GetScriptableSystemsContainer()
    if not IsDefined(container) then return nil end
    systemName = systemName or CName.new("PersonalLinkSystem")
    local system = container:Get(systemName)
    if IsDefined(system) then return system end
end

local function system()
    local ok, value = pcall(lookup)
    if ok then return value end
end

local function stateOf(instance)
    if instance == nil then return end
    local ok, state = pcall(function() return tonumber(instance:State()) end)
    if ok and state and state >= IDLE and state <= LAST_STATE and state % 1 == 0 then return state end
end

function Compat.busy()
    local state = stateOf(system())
    return state ~= nil and state ~= IDLE
end

function Compat.available()
    return stateOf(system()) ~= nil
end

local function ownedBreach(instance, target)
    if stateOf(instance) ~= INSERTING or not IsDefined(target) then return false end
    return instance:IsBreachHost(target) == true
end

function Compat.prepareBreach()
    if watcherInstalled then return true end
    if not Compat.available() or type(Override) ~= "function" then return false end
    local watch = CName.new("breach_watch")
    local ok, installed = pcall(Override, "PersonalLinkSystem", "WatchBreach", function(instance, wrapped)
        local checked, handled = pcall(function()
            local player = instance:GetPlayer()
            local target = instance:LinkedTarget()
            if not IsDefined(player) or not ownedBreach(instance, target)
                or not player:NetrunnerVRIsExternalBreach(target:GetEntityID()) then
                return false
            end
            -- Keep the original watcher scheduled in case the panel or the terminal disappears.
            instance:Schedule(watch, 0.25)
            return true
        end)
        -- The in-world controller submits the same result event. Its own watchdog takes over.
        if not checked or not handled then return wrapped() end
    end)
    watcherInstalled = ok and installed ~= false
    return watcherInstalled
end

function Compat.abortBreach(device)
    local ok, done = pcall(function()
        local instance = system()
        local target = Game.FindEntityByID(device)
        if not ownedBreach(instance, target) then return false end
        instance:Unplug("Netrunner VR closed the Breach Protocol")
        return true
    end)
    return ok and done == true
end

local function canJack(instance, target)
    if target == nil or stateOf(instance) ~= IDLE then return false end
    local ok, allowed = pcall(function()
        return IsDefined(target) and target:PL_HasLinkPort() == true and instance:CanJackInObject(target)
    end)
    return ok and allowed == true
end

function Compat.canJack(target)
    return canJack(system(), target)
end

function Compat.jack(target)
    local instance = system()
    if not canJack(instance, target) then return false end
    -- JackInObject returns Void. It starts Drawing or Inserting before returning if it accepted.
    local ok, state = pcall(function()
        instance:JackInObject(target)
        return stateOf(instance)
    end)
    return ok and (state == INSERTING or state == DRAWING)
end

return Compat
