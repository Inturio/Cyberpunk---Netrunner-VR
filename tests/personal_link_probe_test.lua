-- Smoke test of the personal link probe: every stage runs against stubbed game and port natives.
local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local lines = {}
spdlog = { info = function(message) lines[#lines + 1] = message end }
local function logged(text)
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
Quaternion = { new = function(i, j, k, r) return { i = i, j = j, k = k, r = r } end }
CName = { new = function(name) return { name = name } end }
TweakDBID = { new = function(name) return { name = name } end }
function NameToString(name) return type(name) == "table" and name.name or tostring(name) end
function IsDefined(value) return value ~= nil end

local grip, weapon = false, false
local leftPalm, rightPalm = Vector4.new(0, 0, 1, 1), Vector4.new(0.5, 0, 1, 1)
function GetVRSharedSlot(slot)
    if slot == 49 then return grip and 1 or 0 end
    if slot == 144 then return weapon and 1 or 0 end
    return 0
end
function VRHandRawWorld(side) return side == 0 and leftPalm or rightPalm end
function VRPalmWorldPos(side) return side == 0 and leftPalm or rightPalm end
function VRHandRawRot() return Quaternion.new(0, 0, 0, 1) end
function VRHapticEvent() end

local signatures, writes, clears = {}, {}, 0
function VRRigSignature(which, bones, i0, n0)
    signatures[#signatures + 1] = { which = which, bones = bones, i0 = i0, n0 = n0 }
    return 7
end
function VRRigStatus() return 0 end
function VRRigBone(which, bone, field) assert(which == 2); return bone + field / 10 end
function VRRigWrite(which, bone, x, y, z)
    assert(which == 2 and x >= 0 and y >= 0 and z >= 0)
    writes[bone] = (writes[bone] or 0) + 1
    return bone
end
function VRRigWriteClear() clears = clears + 1 end

local spawned, attachPlug, drives, deleted = nil, {}, 0, 0
local masked = { chunkMask = 31 }
function masked:Toggle() end
local instance = { components = { masked } }
local item = { components = {}, GetEntityID = function() return { hash = 99 } end }
local slotted = nil

local player = {
    components = { "a", "b" },
    GetEntityID = function() return { hash = 1 } end,
    GetResolvedGenderName = function() return CName.new("Female") end,
    GetWorldPosition = function() return Vector4.new(0, 0, 0, 1) end,
    GetWorldForward = function() return Vector4.new(0, 1, 0, 0) end,
}
function player:NrvLinkProbeDescribe(component)
    if component == masked then
        return "entGarmentSkinnedMeshComponent 'a0_001_wa__personal_link_prototype' actif mesh=5434265578388249516"
            .. " os=103 osLien=46 apparences=15 matériaux[monowire]=0:lambert2|1:part_hide|2:monowire|"
            .. "3:a0_001__personal_link_1_masksset|4:ml_a0_001__personal_link_cable_masksset"
    end
    return "AnimatedComponent '" .. tostring(component) .. "' actif rig=3940989648488356121"
end
function player:NrvLinkProbeEntity() return "gameItemObject modèle=4386075486742956863" end
function player:NrvLinkProbeComponents(entity) return entity.components end
function player:NrvLinkProbeSlotItem(slot)
    if slot.name == "AttachmentSlots.PersonalLink" then return slotted end
end
function player:NrvLinkProbeResources() return { "graphe hash=11324692285006397663 existe=oui" } end
function player:NrvLinkProbeSockets() return { "AccessPoint prise=oui" } end
function player:NrvLinkProbeDepotRig(male) return male and "nbOs=62" or "en attente" end
function player:NrvLinkProbeSetAttachPlug(value) attachPlug[#attachPlug + 1] = value; return "rig0" end
function player:NrvLinkProbeDriveIk(entity, point, rotation, enabled)
    assert(entity == instance and point.x == rightPalm.x and enabled)
    drives = drives + 1
end
function player:NrvLinkProbePose() return "pos=0,0,0" end

Game = {
    GetPlayer = function() return player end,
    VREntityComponents = function(entity) return entity.components end,
    VRSpawnTemplate = function(path, appearance)
        assert(path:find("player_personal_link.ent", 1, true) and appearance.name == "player_personal_link_personal_link_&None")
        spawned = { hash = 5 }
        return spawned
    end,
    VRSpawnedEntity = function(id) return id == spawned and instance or nil end,
    VRSpawnDeleteTagged = function() deleted = deleted + 1; return 1 end,
}

local Probe = require("probe")
local function run(seconds)
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do Probe.update(0.05, false) end
end

-- The initial dump waits for the player, then lists the player and the slots.
run(9)
assert(logged("Relevé initial") and logged("Joueur #1") and logged("<rig lien femme>"))
assert(logged("Ressource · graphe") and logged("Prise proche · AccessPoint"))
assert(logged("Rig du lien homme · nbOs=62") and not logged("Rig du lien femme"))
assert(signatures[1].which == 2 and signatures[1].bones == 62 and signatures[1].n0 == "linkPlug01_null_GRP")

-- A grip far from the left hand does nothing; near it, the plug and the 17 cable groups are written.
grip = true
run(0.2)
assert(not logged("Essai d'écriture n°1"))
grip = false
run(0.1)
rightPalm = Vector4.new(0.1, 0, 1, 1)
grip = true
run(1)
assert(logged("Essai d'écriture n°1 · début") and writes[6] and writes[7] and writes[23] and not writes[24])
grip = false
run(0.1)
assert(logged("Essai d'écriture · fin") and clears >= 2)

-- Two seconds later the instance appears, is reduced to the plug and cable, then follows the right palm.
run(3)
assert(logged("Instance · création demandée") and logged("Instance · présente"))
run(6)
assert(masked.chunkMask == 24 and logged("masque 24"))
run(7)
assert(attachPlug[1] == 1.0 and drives > 0)
run(14)
assert(deleted == 1 and attachPlug[#attachPlug] == 0.0 and logged("Instance · fin"))

-- The native connection is followed while the item stays in its slot.
slotted = item
run(9)
assert(logged("objet du lien présent") and logged("Connexion native · échantillon"))
slotted = nil
run(0.5)
assert(logged("objet du lien retiré"))

-- A weapon in hand stops a running bone write at once.
weapon = false
grip = false
run(0.1)
grip = true
run(0.3)
weapon = true
run(0.1)
assert(logged("Essai d'écriture n°2 · début"))
local ends = 0
for _, line in ipairs(lines) do if line:find("Essai d'écriture · fin", 1, true) then ends = ends + 1 end end
assert(ends == 2, "a weapon in hand ends the write test")
assert(not logged("Erreur, sonde arrêtée"), lines[#lines])
Probe.shutdown()
print("OK - personal link probe: dump, rig signature, bone write test, instance stages, native connection")
