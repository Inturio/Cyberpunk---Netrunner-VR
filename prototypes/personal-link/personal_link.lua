local Visual = require("personal_link_visual")
local Link = {}

local s = { phase = "parked", wasGripped = true }
local leftHand, rightHand = 0, 1
local rightGripSlot, weaponSlot, mapSlot = 49, 144, 81
local pickupRadius, returnRadius, insertionRadius = 0.16, 0.085, 0.047
local insertionDelay, queryInterval, nativeDelay = 0.055, 0.12, 2.5

local function live(object)
    return object ~= nil and IsDefined(object)
end

local function log(message)
    spdlog.info("Lien personnel · " .. message)
end

local function pulse(profile)
    if type(VRHapticEvent) == "function" then VRHapticEvent(profile, 2) end
end

local function park()
    s.phase = "parked"
    s.deviceId, s.socket, s.sockets, s.nearId = nil, nil, nil, nil
    s.queryAge, s.contactTime, s.pending = nil, nil, nil
end

local function scanSockets(player)
    local query = type(TSQ_ALL) == "function" and TSQ_ALL() or TargetSearchQuery.new()
    query.maxDistance = 2.8
    query.testedSet = TargetingSet.Complete
    query.ignoreInstigator = true
    local ok, parts = Game.GetTargetingSystem():GetTargetParts(player, query)
    local sockets, seen = {}, {}
    if not ok or not parts then return sockets end
    for _, part in ipairs(parts) do
        local component = part:GetComponent()
        local object = live(component) and component:GetEntity()
        if live(object) and NameToString(object:GetClassName()) == "AccessPoint" then
            local id = object:GetEntityID()
            local key = tostring(id.hash)
            if not seen[key] then
                seen[key] = true
                local pose = object:NetrunnerVRPersonalLinkSocket()
                if pose and pose[1] and pose[1].w > 0.5 then
                    sockets[#sockets + 1] = { id = id, key = key, position = pose[1] }
                end
            end
        end
    end
    return sockets
end

local function nearestSocket(plug)
    local closest, distance = nil, 0.25
    for _, candidate in ipairs(s.sockets or {}) do
        local separation = Vector4.Distance(plug, candidate.position)
        if separation < distance then closest, distance = candidate, separation end
    end
    return closest, distance
end

local function tryInsert(player, plug, elapsed)
    s.queryAge = (s.queryAge or queryInterval) + elapsed
    if s.queryAge >= queryInterval then
        s.sockets = scanSockets(player)
        s.queryAge = 0
    end
    local socket, distance = nearestSocket(plug)
    if not socket or distance > insertionRadius then
        s.contactTime, s.nearId, s.attempted = 0, nil, false
        return socket
    end
    if s.nearId ~= socket.key then
        s.contactTime, s.nearId, s.attempted = 0, socket.key, false
    end
    s.contactTime = s.contactTime + elapsed
    if s.contactTime >= insertionDelay and not s.attempted then
        s.attempted = true
        local object = Game.FindEntityByID(socket.id)
        if live(object) and object:NetrunnerVRInsertPersonalLink(player, plug) then
            s.phase, s.deviceId, s.socket, s.pending = "inserting", socket.id, socket.position, 0
            s.sockets = nil
            pulse(20)
            log("insertion acceptée par le jeu")
        else
            log("insertion refusée · reculer la fiche avant de réessayer")
        end
    end
    return socket
end

local function nativeLifecycle(elapsed)
    if s.phase ~= "inserting" and s.phase ~= "connected" then return end
    local object = Game.FindEntityByID(s.deviceId)
    if not live(object) then
        park()
        return
    end
    local status = object:NetrunnerVRPersonalLinkStatus()
    if status > 0 then
        if s.phase ~= "connected" then log("connexion native active") end
        s.phase = "connected"
        return
    end
    s.pending = (s.pending or 0) + elapsed
    if s.phase == "connected" or status < 0 or s.pending >= nativeDelay then
        s.phase = "returning"
        log("fiche à récupérer")
    end
end

local function handIsFree()
    if type(VRHandHolds) == "function" and VRHandHolds(rightHand) then return false end
    if GetVRSharedSlot(weaponSlot) > 0.5 then
        return type(VRWeaponInLeftHand) == "function" and VRWeaponInLeftHand() == true
    end
    return true
end

local function pickupDistance(raw, point)
    local distance = Vector4.Distance(raw, point)
    if type(VRPalmWorldPos) == "function" then
        local palm = VRPalmWorldPos(rightHand)
        if palm and palm.w > 0.5 then distance = math.min(distance, Vector4.Distance(palm, point)) end
    end
    return distance
end

local function update(elapsed, overlayOpen)
    local player = Game.GetPlayer()
    if not live(player) or player:IsDead() then
        park()
        s.playerId, s.wasGripped, s.claimedGrip = nil, true, false
        Visual.update(nil, nil, nil, elapsed)
        return
    end
    local playerId = tostring(player:GetEntityID().hash)
    if s.playerId ~= playerId then
        park()
        s.playerId, s.wasGripped, s.claimedGrip = playerId, true, false
    end

    nativeLifecycle(elapsed)
    local origin = VRHandRawWorld(leftHand)
    local palm = VRHandRawWorld(rightHand)
    local defs = Game.GetAllBlackboardDefs()
    local menu = Game.GetBlackboardSystem():Get(defs.UI_System)
    local psm = player:GetPlayerStateMachineBlackboard()
    local vision = live(psm) and psm:GetInt(defs.PlayerStateMachine.Vision)
    local context = live(menu) and live(psm) and not overlayOpen
        and GetVRSharedSlot(mapSlot) == 0 and not menu:GetBool(defs.UI_System.IsInMenu)
        and (vision == 0 or vision == 1)
        and not psm:GetBool(defs.PlayerStateMachine.Carrying)
    local tracked = origin and origin.w > 0.5 and palm and palm.w > 0.5
    local grip = GetVRSharedSlot(rightGripSlot) > 0.5
    if not grip then s.claimedGrip = false end
    local pressed = grip and not s.wasGripped
    s.wasGripped = not (context and tracked) or grip
    if not tracked or not context then
        if s.phase == "held" then park() end
        if s.phase == "recovering" then s.phase = "returning" end
        Visual.update(nil, nil, nil, elapsed)
        return
    end

    origin = Vector4.new(origin.x, origin.y, origin.z + 0.025, 1)
    local plug, nearby, pickupNear
    if s.phase == "parked" then
        local distance = pickupDistance(palm, origin)
        pickupNear = distance <= pickupRadius and handIsFree()
        if pressed and distance <= 0.35 and not pickupNear then
            local reason = distance > pickupRadius and "main trop loin" or "main droite occupée"
            log(("saisie refusée · %s · %.0f cm"):format(reason, distance * 100))
        end
        if pressed and pickupNear then
            s.phase = "held"
            s.claimedGrip = true
            s.attempted = false
            pulse(20)
            log("fiche saisie au poignet")
        end
    elseif s.phase == "returning" then
        if Vector4.Distance(origin, s.socket) > 2.0 then
            park()
        else
            pickupNear = pickupDistance(palm, s.socket) <= pickupRadius and handIsFree()
            if pressed and pickupNear then
                s.phase = "recovering"
                s.claimedGrip = true
                pulse(20)
                log("fiche reprise après déconnexion")
            end
        end
    end

    if s.phase == "held" then
        if grip then
            plug = palm
            nearby = tryInsert(player, plug, elapsed)
            if s.phase == "inserting" then plug, nearby = s.socket, nil end
        else
            park()
        end
    elseif s.phase == "recovering" then
        if Vector4.Distance(palm, origin) <= returnRadius then
            park()
            pulse(22)
            log("fiche rangée dans le bras")
        elseif grip then
            plug = palm
        else
            s.phase = "returning"
        end
    end

    plug = plug or s.socket or origin
    Visual.update(origin, plug, s.phase, elapsed, nearby and nearby.position, pickupNear)
end

function Link.update(elapsed, overlayOpen)
    if s.disabled or type(VRHandRawWorld) ~= "function" or type(GetVRSharedSlot) ~= "function" then return end
    local ok, errorMessage = pcall(update, elapsed or 0, overlayOpen)
    if not ok then
        s.disabled = true
        pcall(Visual.shutdown)
        log("module désactivé · " .. tostring(errorMessage))
    end
end

function Link.shutdown()
    park()
    s.claimedGrip = false
    Visual.shutdown()
end

function Link.ownsGrip()
    return s.claimedGrip == true
end

return Link
