local Native = require("vr_api")
-- Pose the thumb and index around the small connector.
local V = require("personal_link_math")
local Grip = {}
local RIGHT, BOX = 1, 0
local HALF_X, HALF_Y, HALF_Z = 0.0084, 0.00375, 0.0042
local THUMB = { {38, "RightInHandThumb"}, {50, "RightHandThumb1"}, {60, "RightHandThumb2"} }
local INDEX = { {51, "RightHandIndex1"}, {61, "RightHandIndex2"}, {69, "RightHandIndex3"} }
local INDEX_FLEX = { 32, 38, 16 }
local INDEX_PAD_DEPTH, THUMB_PAD_DEPTH = 0.0085, 0.010
local slotComponent, seated, blend, pinchOffset

local function slotPose(component)
    local found, transform = component:GetSlotTransform(CName.new("WeaponRight"))
    if not found or not transform then return end
    local p, q = transform:GetWorldPosition(), transform:GetOrientation()
    return V.t({ p:GetX(), p:GetY(), p:GetZ() }, { q.i, q.j, q.k, q.r })
end

local function vector(p) return Vector4.new(p[1], p[2], p[3], 1) end
local function quaternion(q) return Quaternion.new(q[1], q[2], q[3], q[4]) end

local function bone(index)
    local p, q = Native.VRBoneModelPos(index), Native.VRBoneModelRot(index)
    if not p or not q or p.w <= 0.5 then return end
    return V.t({ p.x, p.y, p.z }, { q.i, q.j, q.k, q.r })
end

local function digit(wrist, names, padLength)
    local chain, parent = {}, wrist
    for i, definition in ipairs(names) do
        local current = bone(definition[1])
        if not current then return end
        local length = V.dist(current.p, parent.p)
        if not (length >= 0.003 and length <= 0.08) then return end
        local rest = V.tmul(V.tinv(parent), current)
        chain[i] = { name = definition[2], rest = rest, localPose = rest, model = current }
        parent = current
    end
    return chain, { -padLength, 0, 0 }
end

-- Close the thumb from its distal joint back toward the wrist, keeping the measured segment lengths.
-- Limit each correction relative to the tracked pose.
local function closeThumb(wrist, chain, pad, target)
    for _ = 1, 6 do
        for i = #chain, 1, -1 do
            local joint = chain[i]
            local tip = V.tpoint(chain[#chain].model, pad)
            local from = V.norm(V.sub(tip, joint.model.p))
            local toward = V.norm(V.sub(target, joint.model.p))
            local axis = V.cross(from, toward)
            local length = V.len(axis)
            if length > 1e-5 then
                local parent = i == 1 and wrist or chain[i - 1].model
                axis = V.qrot(V.qconj(parent.q), V.scale(axis, 1 / length))
                local halfAngle = math.acos(V.clamp(V.dot(from, toward), -1, 1)) * 0.5
                local sin = math.sin(halfAngle)
                local delta = { axis[1] * sin, axis[2] * sin, axis[3] * sin, math.cos(halfAngle) }
                local nextRotation = V.qmul(delta, joint.localPose.q)
                local relative = V.qmul(V.qconj(joint.rest.q), nextRotation)
                local angle = 2 * math.acos(V.clamp(math.abs(relative[4]), 0, 1))
                local limit = i == 1 and 0.5 or 0.85
                joint.localPose = V.t(joint.rest.p, V.qslerp(joint.rest.q, nextRotation, angle > limit and limit / angle or 1))
                for j = i, #chain do
                    chain[j].model = V.tmul(parent, chain[j].localPose)
                    parent = chain[j].model
                end
            end
        end
    end
    return V.tpoint(chain[#chain].model, pad)
end

local function geometricPinch(player, desired)
    local p, q = player:GetWorldPosition(), player:GetWorldOrientation()
    local body = V.t({ p.x, p.y, p.z }, { q.i, q.j, q.k, q.r })
    local wrist, metacarpal, middle = bone(24), bone(39), bone(52)
    if not wrist or not metacarpal or not middle then return end
    local target = V.tmul(V.tinv(body), desired)
    if V.dist(wrist.p, target.p) > 0.18 then return end
    local thumb, thumbPad = digit(wrist, THUMB, 0.021)
    local index, indexPad = digit(metacarpal, INDEX, 0.012)
    if not thumb or not index then return end
    -- The right index phalanges have neutral local rotations in the port's FBT rig.
    -- Flex their local -Z hinges without rotating the metacarpal or twisting the finger.
    local parent = metacarpal
    for i, joint in ipairs(index) do
        local half = math.rad(INDEX_FLEX[i]) * 0.5
        joint.localPose = V.t(joint.rest.p, { 0, 0, -math.sin(half), math.cos(half) })
        joint.model = V.tmul(parent, joint.localPose)
        parent = joint.model
    end
    local indexEnd = V.tpoint(parent, indexPad)
    local knuckle = index[1].model.p
    local forward = V.norm(V.sub(middle.p, wrist.p))
    local radial = V.sub(knuckle, middle.p)
    radial = V.sub(radial, V.scale(forward, V.dot(radial, forward)))
    if V.len(radial) < 0.008 then return end
    radial = V.norm(radial)
    -- Reject a folded tracking basis that would place the index in the middle finger's lane.
    local laneEdge = V.lerp(knuckle, middle.p, 0.5)
    for i = 2, #index do
        if V.dot(V.sub(index[i].model.p, laneEdge), radial) < 0 then return end
    end
    if V.dot(V.sub(indexEnd, laneEdge), radial) < 0 or V.dot(V.sub(indexEnd, knuckle), forward) < 0.022 then
        return
    end

    local outward = V.qrot(target.q, { 1, 0, 0 })
    local padNormal = V.qrot(parent.q, { 0, 1, 0 })
    local towardThumb = V.sub(V.tpoint(thumb[#thumb].model, thumbPad), indexEnd)
    local across = V.norm(V.add(towardThumb, V.scale(padNormal, 0.025)), padNormal)
    local axis = V.sub(outward, V.scale(across, V.dot(outward, across)))
    if V.len(axis) < 1e-5 then
        axis = V.cross(across, math.abs(V.dot(radial, across)) < 0.9 and radial or forward)
    end
    axis = V.norm(axis)
    -- Center the connector against the distal pad. The opposite face is the thumb's target.
    local center = V.add(indexEnd, V.scale(across, INDEX_PAD_DEPTH + HALF_Y))
    local thumbTarget = V.add(center, V.scale(across, HALF_Y + THUMB_PAD_DEPTH))
    local thumbEnd = closeThumb(wrist, thumb, thumbPad, thumbTarget)
    if V.dist(thumbEnd, thumbTarget) > THUMB_PAD_DEPTH then return end
    local side = V.qrot(target.q, { 0, 1, 0 })
    if V.dot(side, across) < 0 then across = V.scale(across, -1) end
    target = V.t(V.sub(center, V.scale(axis, 0.005)), V.qlook(axis, across))
    return V.tmul(V.tinv(desired), V.tmul(body, target)), thumb, index
end

local function supportsFingerLayer()
    return type(Native.VRBoneModelPos) == "function" and type(Native.VRBoneModelRot) == "function"
        and type(Native.VRReloadFingerSet) == "function" and type(Native.VRReloadFingerApply) == "function"
        and type(Native.VRReloadFingerClear) == "function" and type(Native.VRReloadFingerBlend) == "function"
end

function Grip.ownsPose() return pinchOffset ~= nil end

function Grip.clear()
    if pinchOffset then
        pcall(Native.VRReloadFingerApply, RIGHT, 0)
        pcall(Native.VRReloadFingerClear, RIGHT)
    elseif seated then
        pcall(Native.VRGraspClear, RIGHT)
    end
    slotComponent, seated, blend, pinchOffset = nil, nil, nil, nil
end

function Grip.start(player, desired)
    Grip.clear()
    if supportsFingerLayer() then
        -- The shared VRGraspSet retains physical props' mesh profiles. Fit the cable to the rig directly.
        local observed, offset, thumb, index = pcall(geometricPinch, player, desired)
        if not observed or not offset then return false end
        local applied, success = pcall(function()
            Native.VRReloadFingerClear(RIGHT)
            for _, chain in ipairs({ thumb, index }) do
                for _, joint in ipairs(chain) do
                    local rotation = joint.localPose.q
                    local slot = Native.VRReloadFingerSet(RIGHT, joint.name, rotation[1], rotation[2], rotation[3], rotation[4])
                    if type(slot) ~= "number" or slot < 0 then return false end
                end
            end
            Native.VRReloadFingerBlend(RIGHT, 0)
            return Native.VRReloadFingerApply(RIGHT, 1) == 1
        end)
        if not applied or not success then
            pcall(Native.VRReloadFingerClear, RIGHT)
            return false
        end
        pinchOffset, blend = offset, 0
        return true
    end
    if type(Native.VRGraspSeat) ~= "function" or type(Native.VRGraspSet) ~= "function"
        or type(Native.VRGraspBlend) ~= "function" or type(Native.VRGraspClear) ~= "function" then return false end
    local ok, component, fitted = pcall(function()
        local slots = player:FindComponentByName(CName.new("ItemAttachmentSlots"))
        if not slots then return end
        local slot = slotPose(slots)
        if not slot then return end
        local localPose = V.tmul(V.tinv(slot), desired)
        local result = Native.VRGraspSeat(RIGHT, BOX, HALF_X, HALF_Y, HALF_Z, vector(localPose.p), quaternion(localPose.q))
        if not result or result.position.w <= 0.5 then return end
        local p, q = result.position, result.orientation
        local candidate = V.t({ p.x, p.y, p.z }, { q.i, q.j, q.k, q.r })
        if V.dist(V.tpoint(slot, candidate.p), desired.p) > 0.12 then return end
        return slots, candidate
    end)
    if not ok or not fitted then return false end
    local applied, success = pcall(Native.VRGraspSet, RIGHT, BOX, HALF_X, HALF_Y, HALF_Z, vector(fitted.p), quaternion(fitted.q))
    if not applied or not success then return false end
    slotComponent, seated, blend = component, fitted, 0
    pcall(Native.VRGraspBlend, RIGHT, 0)
    return true
end

function Grip.pose(fallback, fraction)
    if pinchOffset then
        if blend ~= fraction then
            pcall(Native.VRReloadFingerBlend, RIGHT, fraction)
            blend = fraction
        end
        return V.tmul(fallback, pinchOffset)
    end
    if not seated then return fallback end
    local ok, slot = pcall(slotPose, slotComponent)
    if ok and slot then
        local world = V.tmul(slot, seated)
        if V.dist(world.p, fallback.p) <= 0.12 then
            if blend ~= fraction then
                pcall(Native.VRGraspBlend, RIGHT, fraction)
                blend = fraction
            end
            return world
        end
    end
    Grip.clear()
    return fallback
end

return Grip
