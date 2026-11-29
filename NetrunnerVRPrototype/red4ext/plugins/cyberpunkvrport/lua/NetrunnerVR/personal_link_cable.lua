local Native = require("vr_api")
-- The game's own plug and cable, drawn from a copy of the personal link item.
--
-- The player's arms carry the port but no plug: the plug and cable exist only in the scene appearance
-- of player_personal_link.ent. A copy of it is spawned when the plug is taken, reduced to its plug and
-- cable chunks, placed in the world on the plug every frame, and deleted when the plug is back in the
-- wrist: nothing of it lingers hidden (a hidden copy is not animated, test of 2026-11-18 23:38). The hands come from the port's solved hand bones: the
-- engine's slots give the animated pose, hands at the thighs, not the hands the player sees (test of
-- 2026-11-18: 30 to 78 cm off). Every frame the skin bones of the plug (35-43) and of the
-- cable (44-60) are written through the port's pose hook (VRRigWriteAbs on rig slot 2, identified by
-- the link rig's own bone names). Indices 35 and up are past every weapon rig the port registers on
-- that slot, so the writes reach the link alone.
local V = require("personal_link_math")
local REF = require("personal_link_rig")

local Cable = {}

local TEMPLATE = "base\\gameplay\\cyberware\\personal_link\\player_personal_link.ent"
local APPEARANCE = "player_personal_link_personal_link_&None" -- scene appearance, female rig and mesh
local TAG = "NetrunnerVRLink"
local MESH = "a0_001_wa__personal_link_prototype"
local CHUNKS = 24 -- 3 plug, 4 cable
local PLUG_ONLY = 8
local RIG = 2
local PLUG_BONES = { 35, 36, 37, 38, 39, 40, 41, 42, 43 }
local FIRST_CABLE, LAST_CABLE = 44, 60
local PLUG_JOINT = 61
local OUTSIDE = 14 -- cable joints from the plug to the port; the last two stay inside the forearm
local INSIDE = { 0.011, 0.025 }
local MAX_LENGTH = 0.95
local PHYSICS_STEP = 1 / 120

Cable.PLUG_TIP = { 0.0157, 0, 0 } -- the forward edge of plug mesh chunk 3 relative to bone 44
Cable.maxLength = MAX_LENGTH

local function ref(index)
    local b = REF[index]
    return V.t(b.t, b.q)
end

-- Fixed relations, from the reference pose.
local F_REF = ref(FIRST_CABLE)          -- the plug frame: the cable's end joint, X toward the plug tip
-- The vanilla socket constraint turns group 6. This copy is moved by the frame of cable joint 44.
local SOCKET_GROUP = V.t({ 0, -0.015, 0 }, { -0.5, 0.5, 0.5, 0.5 })
local SOCKET_TO_PLUG = V.tmul(SOCKET_GROUP, V.tmul(V.tinv(ref(6)), F_REF))
local HAND_REF = ref(4)
local PLUG_IN_HAND = V.tmul(V.tinv(HAND_REF), F_REF)
local PORT_IN_HAND = V.tmul(V.tinv(HAND_REF), ref(5)).p
local EXIT_IN_HAND = { 0.99579, -0.08337, 0.0382 } -- forearm axis in the hand frame: the cable leaves toward the fingers
local ROOT_OFFSET = V.tinv(F_REF)       -- the copy's root, so that its rest plug sits on the plug frame
-- The palm centre in each hand bone's frame (port: CyberpunkVRPort_Reach PALM_AT): fingers +X on the
-- left hand, -X on the right one, palm facing -Z and +Z.
local PALM_AT = { [0] = { 0.0396, 0.0039, -0.0124 }, [1] = { -0.0396, -0.0039, 0.0124 } }
local PARENT_INV, PLUG_REL = {}, {}
for _, index in ipairs(PLUG_BONES) do
    PARENT_INV[index] = V.tinv(ref(6))
    PLUG_REL[index] = V.tmul(V.tinv(F_REF), ref(index))
end
-- The mesh also weights the separate plug joint, whose parent is the cable end.
-- Pin its local offset explicitly so the copy's animation cannot displace the tip.
local PLUG_JOINT_LOCAL = V.tmul(V.tinv(F_REF), ref(PLUG_JOINT))
for index = FIRST_CABLE, LAST_CABLE do
    PARENT_INV[index] = V.tinv(ref(index - 37))
end

local S = { writes = {} }

local function log(message) spdlog.info("Lien personnel · " .. message) end
local function live(object) return object ~= nil and IsDefined(object) end
local function call(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

local function component(entity, name)
    return call(function() return entity:FindComponentByName(CName.new(name)) end)
end

local function mask(mesh, chunks)
    mesh.chunkMask = chunks
    mesh:Toggle(false)
    mesh:Toggle(true)
end

-- The hand bone the player sees (side 0 left, 1 right) in the world: the port's solved hand in the
-- player's model space, carried by the player's transform as the port's reach and lobby modules do.
function Cable.hand(player, side)
    local ok, m, r = pcall(function() return Native.VRPalmModelPos(side), Native.VRPalmModelRot(side) end)
    if not ok or not m or not r or m.w <= 0.5 then return nil end
    if math.abs(r.i) + math.abs(r.j) + math.abs(r.k) + math.abs(r.r) < 1e-6 then return nil end
    local pos, rot = player:GetWorldPosition(), player:GetWorldOrientation()
    local body = V.t({ pos.x, pos.y, pos.z }, { rot.i, rot.j, rot.k, rot.r })
    return V.tmul(body, V.t({ m.x, m.y, m.z }, { r.i, r.j, r.k, r.r }))
end

function Cable.palm(hand, side) return V.tpoint(hand, PALM_AT[side]) end

-- Where the plug rests in the left wrist, where the cable leaves the port and in which direction.
function Cable.restPlug(leftHand) return V.tmul(leftHand, PLUG_IN_HAND) end
function Cable.port(leftHand) return V.tpoint(leftHand, PORT_IN_HAND), V.qrot(leftHand.q, EXIT_IN_HAND) end

function Cable.socketFrame(socket)
    if socket.visual then
        local visual = socket.visual
        local inward = V.qrot(visual.q, { 0, 0, -1 })
        local q = V.qlook(inward, V.qrot(visual.q, { 1, 0, 0 }))
        local tip = V.add(visual.p, V.scale(inward, 0.0028))
        return V.t(V.sub(tip, V.qrot(q, Cable.PLUG_TIP)), q)
    end
    return V.tmul(socket, SOCKET_TO_PLUG)
end

function Cable.socketFace(socket)
    return socket.visual and socket.visual.p or V.tpoint(Cable.socketFrame(socket), Cable.PLUG_TIP)
end

-- Spawn the copy if needed; true once it exists with its plug and cable chunks only. It is spawned below
-- the player and first placed on the plug the frame after its mask is set.
function Cable.ensure(player)
    if S.entity and not live(S.entity) then
        S.entity, S.mesh, S.world, S.id = nil, nil, nil, nil
    end
    if S.entity then return S.mesh ~= nil end
    if not S.id then
        if S.spawnFailed then return false end
        local pos = player:GetWorldPosition()
        local ok, id = pcall(function()
            return Native.VRSpawnTemplate(TEMPLATE, CName.new(APPEARANCE), Vector4.new(pos.x, pos.y, pos.z - 3, 1),
                Quaternion.new(0, 0, 0, 1), { CName.new(TAG) })
        end)
        if not ok or not id then
            S.spawnFailed = true
            log("copie de la fiche refusée · " .. tostring(id))
            return false
        end
        S.id, S.spawnAge = id, 0
        log("copie de la fiche demandée")
        return false
    end
    local entity = call(function() return Native.VRSpawnedEntity(S.id) end)
    if not live(entity) then return false end
    S.entity = entity
    local mesh = component(entity, MESH)
    if live(mesh) then
        -- The mask is rebuilt by switching the component off and on, as the port's hands-only mode does.
        pcall(mask, mesh, CHUNKS)
        S.chunkMask = CHUNKS
        S.mesh = mesh
        log("copie de la fiche prête")
    else
        log("copie de la fiche sans mesh")
    end
    return false
end

function Cable.spawnTick(elapsed)
    if S.id and not S.entity then
        S.spawnAge = (S.spawnAge or 0) + elapsed
        if S.spawnAge > 8 then
            log("copie de la fiche absente après 8 s")
            pcall(function() Native.VRSpawnDeleteTagged(CName.new(TAG)) end)
            S.id, S.spawnFailed = nil, true
        end
    end
end

-- Put the copy in the world, its rest plug on `frame`: the plug itself rides the copy's transform.
function Cable.place(frame)
    if not S.entity or not frame then return false end
    local root = V.tmul(frame, ROOT_OFFSET)
    local ok, moved = pcall(function()
        local tr = WorldTransform.new()
        tr:SetPosition(Vector4.new(root.p[1], root.p[2], root.p[3], 1))
        tr:SetOrientation(Quaternion.new(root.q[1], root.q[2], root.q[3], root.q[4]))
        return Native.VREntitySetWorldTransform(S.entity, tr)
    end)
    ok = ok and moved == true
    if ok then S.world = root end
    if not ok and not S.placeFailed then
        S.placeFailed = true
        log("placement de la copie refusé")
    end
    return ok
end

-- The copy's root in the world, as last placed.
function Cable.root() return S.world end
function Cable.emitter() return S.entity end

function Cable.status()
    if S.mesh then return "affichée" end
    if S.entity then return "sans mesh" end
    if S.id then return "en attente" end
    return S.spawnFailed and "refusée" or "absente"
end

function Cable.register()
    if type(Native.VRRigSignature) ~= "function" then return false end
    local ok, slot = pcall(Native.VRRigSignature, RIG, 62, 6, "linkPlug01_null_GRP", 7, "linkCable01_GRP",
        44, "linkCable01_JNT", 61, "linkPlug01_JNT")
    return ok and slot ~= nil and slot >= 0
end

local function passes(slot)
    if not slot or slot < 0 or type(Native.VRRigWriteDiag) ~= "function" then return 0 end
    local ok, count = pcall(Native.VRRigWriteDiag, slot, 3)
    return ok and count or 0
end

local function writeLocal(index, l)
    local ok, slot = pcall(Native.VRRigWriteAbs, RIG, index, l.p[1], l.p[2], l.p[3], l.q[1], l.q[2], l.q[3], l.q[4], 1)
    slot = ok and slot or -1
    S.writes[index] = slot
    -- Passes counted from this use of the slot on: a slot reused from an earlier hold already has some.
    if index == PLUG_BONES[1] and S.base == nil and slot >= 0 then S.base = passes(slot) end
    return slot
end

local function write(index, worldPose, rootInv)
    return writeLocal(index, V.tmul(PARENT_INV[index], V.tmul(rootInv, worldPose)))
end

local function initializeChain(plug, port, length, distance)
    local chain = { nodes = {}, previous = {}, accumulator = 0, length = length }
    local sag = math.min(0.12, 0.31 * math.sqrt(math.max(0, length ^ 2 - distance ^ 2)))
    for i = 0, OUTSIDE do
        local u = i / OUTSIDE
        local point = V.lerp(plug.p, port, u)
        point[3] = point[3] - sag * 4 * u * (1 - u)
        chain.nodes[i], chain.previous[i] = point, point
    end
    return chain
end

local function limitSegments(points, lastPinned, segmentLength)
    for pass = 1, 8 do
        for part = 1, lastPinned do
            local i = pass % 2 == 1 and part or lastPinned + 1 - part
            local a, b = points[i - 1], points[i]
            local delta = V.sub(b, a)
            local distance = V.len(delta)
            if distance > segmentLength then
                local weight = (i == 1 or i == lastPinned) and 1 or 0.5
                local correction = V.scale(delta, weight * (distance - segmentLength) / distance)
                if i > 1 then points[i - 1] = V.add(a, correction) end
                if i < lastPinned then points[i] = V.sub(b, correction) end
            end
        end
    end
end

local function chainLength(points)
    local length = 0
    for i = 1, OUTSIDE do length = length + V.dist(points[i - 1], points[i]) end
    return length
end

-- A damped Verlet strand, pinned at both ends. The waist of the strand retains momentum when either hand moves.
local function curve(plug, port, exit, elapsed, reeling)
    local distance = V.dist(plug.p, port)
    local dt = V.clamp(elapsed or 0, 0, 0.05)
    local slack = reeling and 0 or math.min(0.10, distance * 0.20)
    local payout = math.min(MAX_LENGTH, distance + slack)
    local chain = S.chain
    if not chain or V.dist(chain.nodes[0], plug.p) > 0.30 or V.dist(chain.nodes[OUTSIDE], port) > 0.30 then
        chain = initializeChain(plug, port, payout, distance)
        S.chain = chain
    end
    local points = chain.nodes
    points[0], points[OUTSIDE] = plug.p, port
    if distance >= MAX_LENGTH or distance < 0.005 then
        for i = 1, OUTSIDE - 1 do
            points[i] = V.lerp(plug.p, port, i / OUTSIDE)
            chain.previous[i] = points[i]
        end
        chain.length, chain.accumulator = payout, 0
        return points, distance
    end
    local change = V.clamp(payout - chain.length, -dt * (reeling and 3.0 or 1.4), dt * 2.8)
    chain.length = math.max(distance, chain.length + change)
    -- The last visible joint before the mouth is guided by the wrist fitting, never by inertia.
    local lip = OUTSIDE - 1
    local collar = math.min(0.011, (chain.length - distance) * 0.45)
    local guide = V.add(port, V.scale(exit, collar))
    local segment = (chain.length - collar) / lip
    points[lip], chain.previous[lip] = guide, guide
    chain.accumulator = chain.accumulator + dt
    while chain.accumulator >= PHYSICS_STEP do
        chain.accumulator = chain.accumulator - PHYSICS_STEP
        for i = 1, lip - 1 do
            local current = points[i]
            local velocity = V.scale(V.sub(current, chain.previous[i]), 0.985)
            points[i] = V.add(V.add(current, velocity), { 0, 0, -9.81 * PHYSICS_STEP ^ 2 })
            chain.previous[i] = current
        end
        limitSegments(points, lip, segment)
    end
    -- Keep a short bend where the cable exits the connector and turns into the wrist.
    local lead = math.min(segment * 0.52, (chain.length - distance) * 0.55)
    if lead > 0 then
        points[1] = V.lerp(points[1], V.tpoint(plug, { -lead, 0, 0 }), 0.25)
    end
    limitSegments(points, lip, segment)
    local length = chainLength(points)
    if length > chain.length then
        -- Blend towards the chord by a convex bound so the rendered strand never extends past the payout.
        local minimum = V.dist(plug.p, guide) + collar
        local factor = V.clamp((length - chain.length) / (length - minimum), 0, 1)
        for i = 1, lip - 1 do
            points[i] = V.lerp(points[i], V.lerp(plug.p, guide, i / lip), factor)
        end
        length = chainLength(points)
    end
    return points, length
end

-- Pose the plug (frame `plug`, X toward its tip) and the cable to the port of `leftHand`, the copy's
-- root being `root`. Returns the number of writes the pose hook took, or nil when one was refused.
function Cable.draw(plug, leftHand, root, elapsed, reeling)
    local rootInv = V.tinv(root)
    local refused = false
    for _, index in ipairs(PLUG_BONES) do
        if write(index, V.tmul(plug, PLUG_REL[index]), rootInv) < 0 then refused = true end
    end
    if writeLocal(PLUG_JOINT, PLUG_JOINT_LOCAL) < 0 then refused = true end
    local port, exit = Cable.port(leftHand)
    local inReach = V.dist(plug.p, port) <= MAX_LENGTH
    local chunks = inReach and CHUNKS or PLUG_ONLY
    if chunks ~= S.chunkMask then
        if not pcall(mask, S.mesh, chunks) then return false end
        S.chunkMask = chunks
    end
    if not inReach then
        S.chain, S.length = nil, 0
        return not refused
    end
    local points, length = curve(plug, port, exit, elapsed, reeling)
    for k, depth in ipairs(INSIDE) do
        local inside = V.sub(PORT_IN_HAND, V.scale(EXIT_IN_HAND, depth))
        local surface = 1 - k / #INSIDE
        inside[2], inside[3] = inside[2] * surface, inside[3] * surface
        points[OUTSIDE + k] = V.tpoint(leftHand, inside)
    end
    local up = V.qrot(plug.q, { 0, 1, 0 })
    if write(FIRST_CABLE, plug, rootInv) < 0 then refused = true end
    for k = 1, LAST_CABLE - FIRST_CABLE do
        local x = V.norm(V.sub(points[k - 1], points[k]), V.scale(exit, 1))
        local q = V.qlook(x, up)
        up = V.qrot(q, { 0, 1, 0 })
        if write(FIRST_CABLE + k, V.t(points[k], q), rootInv) < 0 then refused = true end
    end
    S.length = length
    return not refused
end

-- How many passes the pose hook applied the plug's first write in since this hold began.
function Cable.applied()
    return passes(S.writes[PLUG_BONES[1]]) - (S.base or 0)
end

function Cable.length() return S.length or 0 end

-- Where the engine has the copy compared with where it was placed, whether its mesh is on, and whether
-- the port's pose hook animates it: the three things a headset test cannot tell apart by eye.
function Cable.report()
    local gap = "?"
    pcall(function()
        local p = S.entity:GetWorldPosition()
        if S.world then gap = ("%.1f cm"):format(V.dist({ p.x, p.y, p.z }, S.world.p) * 100) end
    end)
    local on = "?"
    pcall(function() on = tostring(S.mesh:IsEnabled()) end)
    local mask = "?"
    pcall(function() mask = (string.gsub(tostring(S.mesh.chunkMask), "U?LL$", "")) end)
    return ("copie à %s de sa place · mesh actif %s · masque %s · os appliqués %d passes"):format(gap, on, mask,
        Cable.applied())
end

function Cable.release()
    if type(Native.VRRigWriteOff) == "function" then
        for index in pairs(S.writes) do pcall(Native.VRRigWriteOff, RIG, index) end
    end
    S.writes, S.chain, S.base, S.length = {}, nil, nil, nil
end

-- The copy deleted with its writes: nothing left behind once the plug is back in the wrist.
function Cable.remove()
    Cable.release()
    if S.id or S.entity then pcall(function() Native.VRSpawnDeleteTagged(CName.new(TAG)) end) end
    S.id, S.entity, S.mesh, S.world, S.spawnFailed = nil, nil, nil, nil, nil
end

function Cable.clearTable()
    if type(Native.VRRigWriteClear) == "function" then pcall(Native.VRRigWriteClear) end
    S.writes, S.base = {}, nil
end

function Cable.shutdown()
    Cable.release()
    pcall(function() Native.VRSpawnDeleteTagged(CName.new(TAG)) end)
    S = { writes = {} }
end

return Cable
