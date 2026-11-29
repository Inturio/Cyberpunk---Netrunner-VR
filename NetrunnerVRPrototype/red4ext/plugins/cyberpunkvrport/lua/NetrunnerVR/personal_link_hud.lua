local Native = require("vr_api")
-- A small additive mesh on the socket face, with scene depth. No Ink widget or wrist marker.
local V = require("personal_link_math")
local Cable = require("personal_link_cable")
local Glow = {}
local TEMPLATE = "netrunnervr\\socket\\socket_bezel.ent"
local TAG = "NetrunnerVRLinkGlow"
local FINISH = { approach = "search", magnet = "capture" }
local s = {}

local function live(object) return object ~= nil and IsDefined(object) end

function Glow.hide()
    if s.shown then
        s.shown = false
        pcall(function() s.bezel:Toggle(false) end)
    end
end

function Glow.shutdown()
    Glow.hide()
    if s.id then pcall(function() Native.VRSpawnDeleteTagged(CName.new(TAG)) end) end
    s = {}
end

local function update(socket, mode, time)
    if not s.id then
        if time < (s.retryAt or 0) then return end
        s.retryAt = time + 2
        local p = socket.p
        s.id = Native.VRSpawnTemplate(TEMPLATE, CName.new(""), Vector4.new(p[1], p[2], p[3] - 3, 1),
            Quaternion.new(0, 0, 0, 1), { CName.new(TAG) })
        s.deadline = time + 4
        return
    end
    if not live(s.entity) then
        s.entity = Native.VRSpawnedEntity(s.id)
        if not live(s.entity) then
            if time > s.deadline then error("entité de prise non chargée") end
            return
        end
        s.bezel = s.entity:FindComponentByName(CName.new("socket_bezel"))
        if not live(s.bezel) then error("composant de surbrillance absent") end
        s.bezel:Toggle(false)
        s.look, s.pose, s.shown = nil, nil, false
    end
    local q = socket.visual and socket.visual.q or socket.q
    local clearance = socket.visual and 0.0007 or 0.0015
    local p = V.add(socket.face or Cable.socketFace(socket), V.qrot(q, { 0, 0, clearance }))
    local pose = table.concat(p, ",") .. "/" .. table.concat(q, ",")
    if pose ~= s.pose then
        local transform = WorldTransform.new()
        transform:SetPosition(Vector4.new(p[1], p[2], p[3], 1))
        transform:SetOrientation(Quaternion.new(q[1], q[2], q[3], q[4]))
        if not Native.VREntitySetWorldTransform(s.entity, transform) then return Glow.hide() end
        s.pose = pose
    end
    local look = FINISH[mode]
    if s.look ~= look then
        if time < (s.lookRetryAt or 0) then return end
        if not Native.VRComponentChangeAppearance(s.bezel, CName.new(look), true) then
            s.lookRetryAt = time + 0.20
            return Glow.hide()
        end
        s.look = look
    end
    if not s.shown then s.bezel:Toggle(true); s.shown = true end
end

function Glow.update(socket, mode, time)
    if not socket or not FINISH[mode] then return Glow.hide() end
    if s.failed or type(Native.VRComponentChangeAppearance) ~= "function" then return end
    local ok, message = pcall(update, socket, mode, time)
    if not ok then
        Glow.shutdown()
        s.failed = true
        spdlog.info("Lien personnel · surbrillance de prise indisponible · " .. tostring(message))
    end
end

return Glow
