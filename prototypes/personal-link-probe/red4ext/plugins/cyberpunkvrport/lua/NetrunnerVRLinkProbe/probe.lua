-- Sonde du lien personnel. Elle n'agit sur le jeu que pendant deux essais déclenchés par le
-- joueur ; le reste du temps, elle lit et journalise.
--
-- 1. Relevé  · 8 s après le chargement : composants du joueur, objets des emplacements du bras
--    et du lien, ressources candidates, os des deux rigs du lien, prises proches.
-- 2. Rig     · la signature du rig du lien est déclarée au hook de pose du port (emplacement de
--    rig 2, celui du boîtier des fusils à canon basculant, libre sans arme). La relecture dit si
--    ce rig est évalué et donne les transformations locales du bras, de la base, de la fiche et
--    du câble. Le port ne compte les passes que pour les emplacements 0 et 1 : ici, des valeurs
--    non nulles qui suivent le bras prouvent l'évaluation.
-- 3. Écriture · grip droit serré, paume droite près de la main gauche, sans arme : la fiche et le
--    câble sont décalés tant que le grip reste serré. Le joueur dit si le câble de V bouge.
-- 4. Instance · 2 s après le premier essai d'écriture, une copie du lien apparaît devant le
--    joueur : entière, puis réduite à la fiche et au câble, puis pilotée par l'IK du graphe
--    vers la paume droite. Elle disparaît au bout de 24 s.
-- 5. Connexion · quand l'objet entre dans AttachmentSlots.PersonalLink (connexion native),
--    l'objet, les prises et la relecture du rig sont journalisés pendant 8 s.
local Probe = {}

local TAG = "NetrunnerVRLinkProbe"
local LEFT, RIGHT = 0, 1
local RIGHT_GRIP_SLOT, WEAPON_SLOT, MENU_SLOT = 49, 144, 81
local RIG = 2
local RIG_BONES = 62
local DUMP_DELAY = 8
local SIGNATURE_EVERY = 2
local SLOT_EVERY = 0.25
local TEST_RADIUS = 0.20
local SPAWN_DELAY = 2
local SPAWN_MASK_AT, SPAWN_IK_AT, SPAWN_END = 6, 12, 24
local CONNECT_SAMPLES = { 0.5, 1, 2, 3, 5, 8 }
local TEMPLATE = "base\\gameplay\\cyberware\\personal_link\\player_personal_link.ent"
local APPEARANCE = { Male = "player_personal_link_scenes_&Male", Female = "player_personal_link_personal_link_&None" }
local SLOTS = {
    "AttachmentSlots.PersonalLink", "AttachmentSlots.RightArm",
    "AttachmentSlots.ArmsCyberwareGeneralSlot", "AttachmentSlots.WeaponLeft",
}
-- Female rig indices, read from a0_001__personal_link.rig. The male rig is checked in the log.
local BONES = {
    { 3, "LeftForeArm" }, { 4, "LeftHand" }, { 5, "linkBase01_null_GRP" }, { 6, "linkPlug01_null_GRP" },
    { 7, "linkCable01_GRP" }, { 15, "linkCable09_GRP" }, { 19, "linkCable13_GRP" },
}
local PLUG_GROUP, FIRST_CABLE, LAST_CABLE = 6, 7, 23
local KNOWN = {
    ["5434265578388249516"] = "mesh lien femme",
    ["4822056727306764622"] = "mesh lien homme",
    ["3940989648488356121"] = "rig lien femme",
    ["14927601556308285059"] = "rig lien homme",
    ["11324692285006397663"] = "graphe lien",
    ["4386075486742956863"] = "player_personal_link.ent",
    ["14704148202083079763"] = "player_personal_link_ep1.ent",
    ["3538821077062964815"] = "a0_001_ma__personal_link_anim.ent",
    ["11818574884506599814"] = "a0_001__personal_link_default.mesh",
    ["430674864011012105"] = "a0_001__personal_link_tpp.mesh",
    ["2217577183487916648"] = "a0_001_ma__personal_link_default.mesh",
    ["8171599441484081279"] = "a0_001_wa__personal_link_port.mesh",
    ["14866852719141940747"] = "a0_001_wa__personal_link_prototype.mesh",
    ["16326500422665117343"] = "a0_000_pwa_base__personal_link_dec_l.mesh",
    ["5118416127150122279"] = "a0_000_pma_base__personal_link_dec_l.mesh",
    ["11357592174182819463"] = "a0_000_pwa_fpp__personal_link_dec_l.mesh",
}

local S

local function reset()
    S = {
        t = 0, playerKey = nil, readyAt = nil, dumped = false, rigs = {}, sigAt = 0, sigSlot = nil,
        readAt = 0, readCount = 0, lastSeen = nil, slotAt = 0, item = nil, samples = {},
        grip = true, test = nil, tests = 0, spawnAt = nil, spawn = nil, spawned = false,
    }
end
reset()

local function log(format, ...)
    local ok, text = pcall(string.format, format, ...)
    spdlog.info("[Sonde lien] " .. (ok and text or tostring(format)))
end

local function live(object)
    return object ~= nil and IsDefined(object)
end

local function annotate(text)
    return (string.gsub(tostring(text), "(%d%d%d%d%d%d%d%d%d%d%d%d+)", function(hash)
        local name = KNOWN[hash]
        return name and (hash .. "<" .. name .. ">") or hash
    end))
end

local unpackArgs = table.unpack or unpack

local function call(object, method, ...)
    local count, args = select("#", ...), { ... }
    local ok, result = pcall(function() return object[method](object, unpackArgs(args, 1, count)) end)
    if ok then return result end
    return nil, tostring(result)
end

local function vector(v)
    if not v then return "nil" end
    return ("%.3f,%.3f,%.3f%s"):format(v.x or 0, v.y or 0, v.z or 0, (v.w and v.w < 0.5) and " (invalide)" or "")
end

local function distance(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- The port's natives, through Game as its own mods call them. A missing one answers nil.
local function native(name, ...)
    local count, args = select("#", ...), { ... }
    local ok, result = pcall(function() return Game[name](unpackArgs(args, 1, count)) end)
    if ok then return result end
    return nil, tostring(result)
end

local function components(player, entity)
    local list = native("VREntityComponents", entity)
    if type(list) == "table" and #list > 0 then return list, "VREntityComponents" end
    list = call(player, "NrvLinkProbeComponents", entity)
    if type(list) == "table" then return list, "Codeware" end
    return {}, "aucune source"
end

local function describe(player, component)
    local text, err = call(player, "NrvLinkProbeDescribe", component)
    if text then return annotate(text) end
    local ok, name = pcall(function() return NameToString(component:GetName()) end)
    return ("? '%s' (%s)"):format(ok and name or "?", tostring(err))
end

local function linkRelated(line)
    local lower = string.lower(line)
    return lower:find("link", 1, true) or lower:find("cable", 1, true) or lower:find("plug", 1, true)
        or line:find("AnimatedComponent", 1, true) or line:find("<", 1, true)
end

local function dumpEntity(player, entity, label, filter)
    log("%s · %s", label, annotate(call(player, "NrvLinkProbeEntity", entity) or "?"))
    local list, source = components(player, entity)
    local shown = 0
    for index, component in ipairs(list) do
        local line = describe(player, component)
        if not filter or filter(line) then
            shown = shown + 1
            log("%s #%d %s", label, index, line)
        end
    end
    log("%s · %d composants (%s), %d journalisés", label, #list, source, shown)
    return list
end

local function slotItem(player, slot)
    local ok, item = pcall(function() return player:NrvLinkProbeSlotItem(TweakDBID.new(slot)) end)
    if ok and live(item) then return item end
end

local function armed()
    return GetVRSharedSlot(WEAPON_SLOT) > 0.5
end

local function hands()
    local result = {}
    for _, side in ipairs({ LEFT, RIGHT }) do
        local okRaw, raw = pcall(VRHandRawWorld, side)
        local okPalm, palm = false, nil
        if type(VRPalmWorldPos) == "function" then okPalm, palm = pcall(VRPalmWorldPos, side) end
        result[side] = { raw = okRaw and raw or nil, palm = okPalm and palm or nil }
    end
    return result
end

local function handsText()
    local h = hands()
    return ("main gauche brute=%s paume=%s · main droite brute=%s paume=%s"):format(
        vector(h[LEFT].raw), vector(h[LEFT].palm), vector(h[RIGHT].raw), vector(h[RIGHT].palm))
end

local function bone(index)
    local values = {}
    for field = 0, 6 do
        local ok, value = pcall(VRRigBone, RIG, index, field)
        values[field + 1] = ok and value or 0
    end
    return values
end

-- Pass counts exist only for rig slots 0 and 1: -1 for the slot used here.
local function rigStatus(field)
    if type(VRRigStatus) ~= "function" or RIG > 1 then return -1 end
    local ok, value = pcall(VRRigStatus, field * 2 + RIG)
    return ok and value or -1
end

local function readback(label)
    if type(VRRigBone) ~= "function" then return end
    local parts = {}
    for _, entry in ipairs(BONES) do
        local v = bone(entry[1])
        parts[#parts + 1] = ("%s t=%.4f,%.4f,%.4f q=%.4f,%.4f,%.4f,%.4f"):format(entry[2], v[1], v[2], v[3], v[4], v[5], v[6], v[7])
    end
    local seen, counts = rigStatus(0), ""
    if seen >= 0 then
        counts = (" · passes=%d (+%d) os=%d"):format(seen, seen - (S.lastSeen or seen), rigStatus(1))
        S.lastSeen = seen
    end
    log("%s%s%s · %s", label, counts, armed() and " · ARME EN MAIN, relecture partagée avec le rechargement" or "",
        table.concat(parts, " | "))
end

local function registerSignature()
    if type(VRRigSignature) ~= "function" then return end
    local ok, slot = pcall(VRRigSignature, RIG, RIG_BONES, 6, "linkPlug01_null_GRP", 7, "linkCable01_GRP",
        44, "linkCable01_JNT", 61, "linkPlug01_JNT")
    slot = ok and slot or ("erreur " .. tostring(slot))
    if slot ~= S.sigSlot then
        log("Signature du rig du lien · emplacement de signature %s", tostring(slot))
        S.sigSlot = slot
    end
end

local function fullDump(player)
    log("Natives · VRRigSignature=%s VRRigBone=%s VRRigWrite=%s VRRigWriteClear=%s VRPalmWorldPos=%s VRHandRawRot=%s",
        type(VRRigSignature), type(VRRigBone), type(VRRigWrite), type(VRRigWriteClear), type(VRPalmWorldPos),
        type(VRHandRawRot))
    local okGender, gender = pcall(function() return NameToString(player:GetResolvedGenderName()) end)
    log("Corps · %s · %s", okGender and gender or "?", handsText())
    for _, line in ipairs(call(player, "NrvLinkProbeResources") or {}) do log("Ressource · %s", annotate(line)) end
    dumpEntity(player, player, "Joueur")
    for _, slot in ipairs(SLOTS) do
        local item = slotItem(player, slot)
        if item then dumpEntity(player, item, slot) else log("%s · vide", slot) end
    end
    for _, line in ipairs(call(player, "NrvLinkProbeSockets") or {}) do log("Prise proche · %s", line) end
end

local function depotRigs(player)
    for _, male in ipairs({ false, true }) do
        local key = male and "homme" or "femme"
        if not S.rigs[key] then
            local text = call(player, "NrvLinkProbeDepotRig", male) or "erreur"
            if text ~= "en attente" then
                S.rigs[key] = true
                log("Rig du lien %s · %s", key, text)
            end
        end
    end
end

-- 3. Bone writes while the right grip stays closed near the left hand.
local function clearWrites()
    if type(VRRigWriteClear) == "function" then pcall(VRRigWriteClear) end
end

local function writeTest(player, now, grip)
    local h = hands()
    if S.test then
        if not grip or armed() then
            clearWrites()
            log("Essai d'écriture · fin après %.1f s, écritures effacées", now - S.test.start)
            readback("Après l'essai d'écriture")
            S.test = nil
            if not S.spawned then S.spawnAt = now + SPAWN_DELAY end
            return
        end
        local phase = now - S.test.start
        local a = math.max(0.002, 0.12 * (0.5 - 0.5 * math.cos(phase * math.pi)))
        local results = {}
        local ok, slot = pcall(VRRigWrite, RIG, PLUG_GROUP, a, a * 0.5, a * 0.5)
        results[#results + 1] = ok and slot or -2
        for index = FIRST_CABLE, LAST_CABLE do
            local w = (LAST_CABLE - index) / (LAST_CABLE - FIRST_CABLE)
            ok, slot = pcall(VRRigWrite, RIG, index, a * w, a * 0.5 * w, a * 0.5 * w)
            results[#results + 1] = ok and slot or -2
        end
        if now >= S.test.logAt then
            S.test.logAt = now + 0.5
            log("Essai d'écriture · décalage %.3f m · emplacements %s", a, table.concat(results, ","))
            readback("Pendant l'essai d'écriture")
        end
        return
    end
    if not grip or S.grip or armed() then return end
    local left, right = h[LEFT].palm or h[LEFT].raw, h[RIGHT].palm or h[RIGHT].raw
    if not left or not right or (left.w and left.w < 0.5) or (right.w and right.w < 0.5) then return end
    local gap = distance(left, right)
    if gap > TEST_RADIUS then
        if gap < 0.45 then log("Essai d'écriture · grip droit à %.0f cm de la main gauche, rapprocher à moins de %.0f cm", gap * 100, TEST_RADIUS * 100) end
        return
    end
    S.tests = S.tests + 1
    S.test = { start = now, logAt = now }
    clearWrites()
    registerSignature()
    if type(VRHapticEvent) == "function" then pcall(VRHapticEvent, 20, 2) end
    log("Essai d'écriture n°%d · début, mains à %.0f cm · %s", S.tests, gap * 100, handsText())
    readback("Avant l'essai d'écriture")
end

-- 4. A separate instance of the link in front of the player.
local function chunkMaskFromLine(line)
    local materials = line:match("matériaux%[[^%]]*%]=(%S+)")
    if not materials then return nil end
    local mask, kept = 0, {}
    for index, material in materials:gmatch("(%d+):([^|]+)") do
        if material:find("masksset", 1, true) then
            mask = mask + math.floor(2 ^ tonumber(index))
            kept[#kept + 1] = index .. ":" .. material
        end
    end
    return mask > 0 and mask or nil, table.concat(kept, ",")
end

local function maskInstance(player)
    for _, component in ipairs((components(player, S.spawn.entity))) do
        local line = describe(player, component)
        local mask, kept = chunkMaskFromLine(line)
        if mask then
            local ok, err = pcall(function()
                component.chunkMask = mask
                component:Toggle(false)
                component:Toggle(true)
            end)
            log("Instance · masque %d (%s) sur %s · %s", mask, kept, line:match("'[^']*'") or "?", ok and "appliqué" or tostring(err))
        end
    end
end

local function spawnTest(player, now)
    if S.spawnAt and now >= S.spawnAt and not S.spawn then
        S.spawnAt, S.spawned = nil, true
        local okGender, gender = pcall(function() return NameToString(player:GetResolvedGenderName()) end)
        local appearance = APPEARANCE[okGender and gender or "Female"] or APPEARANCE.Female
        local pos, forward = player:GetWorldPosition(), player:GetWorldForward()
        local point = Vector4.new(pos.x + forward.x * 0.8, pos.y + forward.y * 0.8, pos.z, 1)
        local angle = (math.atan2 or math.atan)(forward.x, -forward.y)
        local orientation = Quaternion.new(0, 0, math.sin(angle / 2), math.cos(angle / 2))
        local id, err = native("VRSpawnTemplate", TEMPLATE, CName.new(appearance), point, orientation, { CName.new(TAG) })
        log("Instance · création %s · apparence %s · position %s", id and "demandée" or ("refusée " .. tostring(err)),
            appearance, vector(point))
        if id then S.spawn = { id = id, at = now, stage = "entière" } end
        return
    end
    if not S.spawn then return end
    local age = now - S.spawn.at
    if not S.spawn.entity then
        local entity = native("VRSpawnedEntity", S.spawn.id)
        if live(entity) then
            S.spawn.entity = entity
            log("Instance · présente après %.1f s", age)
            dumpEntity(player, entity, "Instance")
        elseif age > 6 then
            log("Instance · toujours absente après 6 s, essai abandonné")
            native("VRSpawnDeleteTagged", CName.new(TAG))
            S.spawn = nil
            return
        end
    end
    local entity = S.spawn.entity
    if entity and S.spawn.stage == "entière" and age >= SPAWN_MASK_AT then
        S.spawn.stage = "fiche et câble"
        log("Instance · étape 2 : seuls la fiche et le câble restent visibles")
        maskInstance(player)
        readback("Instance masquée")
    end
    if entity and S.spawn.stage == "fiche et câble" and age >= SPAWN_IK_AT then
        S.spawn.stage = "IK"
        log("Instance · étape 3 : IK du graphe vers la paume droite · %s", call(player, "NrvLinkProbeSetAttachPlug", 1.0) or "?")
    end
    if entity and S.spawn.stage == "IK" then
        local h = hands()
        local palm = h[RIGHT].palm or h[RIGHT].raw
        local okRot, rotation = pcall(VRHandRawRot, RIGHT)
        if palm then
            pcall(function()
                player:NrvLinkProbeDriveIk(entity, Vector4.new(palm.x, palm.y, palm.z, 1),
                    okRot and rotation or Quaternion.new(0, 0, 0, 1), true)
            end)
        end
        if not S.spawn.ikLogAt or now >= S.spawn.ikLogAt then
            S.spawn.ikLogAt = now + 1
            readback("Instance pilotée par IK · paume " .. vector(palm))
        end
    end
    if age >= SPAWN_END then
        log("Instance · fin · %s", call(player, "NrvLinkProbeSetAttachPlug", 0.0) or "?")
        native("VRSpawnDeleteTagged", CName.new(TAG))
        S.spawn = nil
    end
end

-- 5. Native connection: the item appears in AttachmentSlots.PersonalLink.
local function watchConnection(player, now)
    if now < S.slotAt then return end
    S.slotAt = now + SLOT_EVERY
    local item = slotItem(player, SLOTS[1])
    local id = item and call(item, "GetEntityID")
    local key = item and tostring(id and id.hash or "?") or nil
    if key ~= S.item then
        if key then
            log("Connexion native · objet du lien présent · %s", handsText())
            dumpEntity(player, item, "Objet du lien")
            for _, line in ipairs(call(player, "NrvLinkProbeSockets") or {}) do log("Prise proche · %s", line) end
            dumpEntity(player, player, "Joueur pendant la connexion", linkRelated)
            S.samples = {}
            for _, delay in ipairs(CONNECT_SAMPLES) do S.samples[#S.samples + 1] = now + delay end
            S.itemObject = item
        else
            log("Connexion native · objet du lien retiré")
            dumpEntity(player, player, "Joueur après la connexion", linkRelated)
            S.samples, S.itemObject = {}, nil
        end
        S.item = key
    end
    if S.samples[1] and now >= S.samples[1] then
        table.remove(S.samples, 1)
        log("Connexion native · échantillon · %s", handsText())
        readback("Connexion native")
        if live(S.itemObject) then
            for _, component in ipairs((components(player, S.itemObject))) do
                local line = describe(player, component)
                if line:find("AnimatedComponent", 1, true) or line:find("SkinnedMesh", 1, true) then
                    log("Objet du lien · %s · %s", line:match("'[^']*'") or "?", call(player, "NrvLinkProbePose", component) or "?")
                end
            end
        end
        for _, line in ipairs(call(player, "NrvLinkProbeSockets") or {}) do log("Prise proche · %s", line) end
    end
end

local function update(elapsed, overlayOpen)
    S.t = S.t + (elapsed or 0)
    local now = S.t
    local player = Game.GetPlayer()
    if not live(player) then
        S.playerKey = nil
        return
    end
    local key = tostring(player:GetEntityID().hash)
    if key ~= S.playerKey then
        local t = S.t
        reset()
        S.t, S.playerKey, S.readyAt = t, key, t + DUMP_DELAY
        return
    end
    local menu = overlayOpen or GetVRSharedSlot(MENU_SLOT) ~= 0
    local grip = GetVRSharedSlot(RIGHT_GRIP_SLOT) > 0.5
    if menu then
        if S.test then writeTest(player, now, false) end
        S.grip = true
        return
    end
    if not S.dumped then
        if now < S.readyAt then
            S.grip = grip
            return
        end
        S.dumped = true
        log("Relevé initial")
        fullDump(player)
    end
    depotRigs(player)
    if now >= S.sigAt then
        S.sigAt = now + SIGNATURE_EVERY
        if not armed() then registerSignature() end
    end
    if now >= S.readAt and not S.test then
        S.readCount = S.readCount + 1
        S.readAt = now + (S.readCount < 15 and 2 or 10)
        readback("Relecture périodique")
    end
    writeTest(player, now, grip)
    S.grip = grip
    spawnTest(player, now)
    watchConnection(player, now)
end

function Probe.update(elapsed, overlayOpen)
    if S.disabled then return end
    if type(GetVRSharedSlot) ~= "function" or type(VRHandRawWorld) ~= "function" then
        S.disabled = true
        log("Natives du port absentes, sonde arrêtée")
        return
    end
    local ok, err = pcall(update, elapsed, overlayOpen)
    if not ok then
        S.disabled = true
        clearWrites()
        log("Erreur, sonde arrêtée · %s", tostring(err))
    end
end

function Probe.shutdown()
    if S.test then clearWrites() end
    if S.spawn then
        local player = Game.GetPlayer()
        if live(player) then pcall(function() player:NrvLinkProbeSetAttachPlug(0.0) end) end
        native("VRSpawnDeleteTagged", CName.new(TAG))
    end
    reset()
end

return Probe
