local Native = require("vr_api")
-- A physical Ink surface for the game's cable intrusion. World geometry and touch share one plane.
local Theme = require("theme")
local Panel = require("breach_panel")
local V = require("personal_link_math")

local Breach = {}
local asset = "netrunnervr\\breach\\surface.ent"
local modelAsset = "netrunnervr\\breach\\controller.ent"
local press, release, through = 0.005, 0.028, -0.030
local setupLimit, trackingNotice, confirmLimit = 4.5, 0.9, 0.55
local sceneStability = 0.12
local attachLimit, warmupLimit, readInterval = 6, 4, 0.05
local clearanceInterval, clearanceLimit = 0.28, 0.90
local modelWait, modelSettle = 3.6, 0.28
local pulling = { grabbing = true, held = true, inserting = true }
local placements = {
    { 0.42, -0.07, -0.13 }, { 0.31, -0.04, -0.10 }, { 0.34, 0.18, -0.10 },
    { 0.34, -0.22, -0.10 }, { 0.32, 0.00, 0.03 }, { 0.25, 0.00, -0.06 },
}
local sounds = {
    connect = "ui_hacking_access_panel",
    hover = "ui_hacking_hover",
    press = "ui_hacking_press",
    exit = "ui_hacking_close",
    silence = "ui_hacking_loop_stop",
}
local surface, session, attempt, routedPlayer, routedPlayerKey, disconnect
local restoreScene = false
local retiring = {}
local preferredScale, opacity = Panel.scale, 10
local gripSlots = { 155, 49 }
local edgeClosure = { 0.35, 0.52, 0.62, 0.58, 0.51 }

local function weaponDrawn()
    return type(Native.GetVRSharedSlot) == "function" and (Native.GetVRSharedSlot(144) or 0) > 0.5
end

local function clearEdgePose(current)
    local pose = current and current.edgePose
    if not pose then return end
    current.edgePose = nil
    for digit = 0, 4 do pcall(Native.VRFingerContact, pose.side, digit, 1, false) end
end

local function startEdgePose(current, hand)
    if weaponDrawn() or type(Native.VRFingerContact) ~= "function" or type(Native.VRFingerClosed) ~= "function" then return end
    clearEdgePose(current)
    local pose = { side = hand - 1, start = {}, age = 0 }
    for i = 1, #edgeClosure do
        pose.start[i] = V.clamp(Native.VRFingerClosed(pose.side, i - 1) or 0, 0, 1)
    end
    current.edgePose = pose
end

local function animateEdgePose(current, elapsed)
    local pose = current.edgePose
    if not pose then return end
    local held = current.drag and current.drag.control.kind ~= "opacity" and current.drag.hand == pose.side + 1
    if not held or weaponDrawn() or (type(Native.VRHandHolds) == "function" and Native.VRHandHolds(pose.side)) then
        clearEdgePose(current)
        return
    end
    -- Use the port's own calibrated finger flexion. No object profile or bone
    -- rotations are imposed, and the port gives tracked gloves priority.
    pose.age = math.min(0.14, pose.age + math.min(0.06, elapsed))
    local blend = V.smooth(pose.age / 0.14)
    for i, goal in ipairs(edgeClosure) do
        local amount = pose.start[i] + (goal - pose.start[i]) * blend
        Native.VRFingerContact(pose.side, i - 1, amount, true)
    end
end

local function play(key)
    local ok, err = pcall(function()
        Game.GetAudioSystem():Play(CName.new(sounds[key]))
    end)
    if not ok then spdlog.warning("Mini-jeu · son " .. key .. " · " .. tostring(err)) end
end

local function vector(v, w)
    return Vector4.new(v[1], v[2], v[3], w)
end

local function planeAt(center, right, up)
    local normal = V.cross(right, up)
    local rotation = V.qbasis(V.scale(right, -1), V.scale(up, -1), normal)
    local orientation = Quaternion.new(rotation[1], rotation[2], rotation[3], rotation[4])
    local transform = WorldTransform.new()
    transform:SetPosition(vector(center, 1))
    transform:SetOrientation(orientation)
    return { center = vector(center, 1), right = vector(right, 0), up = vector(up, 0),
        normal = normal, transform = transform, orientation = orientation, q = rotation, r = right, u = up, p = center }
end

local function makePlane(head, forward, right, placement)
    local reach = V.add(V.scale(forward, placement[1]), { 0, 0, placement[3] })
    local center = V.add({ head.x, head.y, head.z }, V.add(reach, V.scale(right, placement[2])))
    return planeAt(center, right, V.cross(right, V.norm(reach)))
end

local function clearPlane(player, head, plane, scale)
    local offset = { head.x - plane.center.x, head.y - plane.center.y, head.z - plane.center.z }
    return V.dot(offset, plane.normal) > 0.10 and V.len(offset) < 0.80
        and player:NetrunnerVRBreachClearance(head, plane.center, plane.right, plane.up, (scale or preferredScale) / Panel.scale)
end

local function worldPlane(player, device)
    local head, rot = Native.VRViewWorldPos(), Native.VRViewWorldRot()
    if not head or head.w < 0.5 or not rot then return end
    local gaze = V.qrot({ rot.i, rot.j, rot.k, rot.r }, { 0, 1, 0 })
    local forward = { gaze[1], gaze[2], 0 }
    if V.len(forward) < 0.2 then return end
    forward = V.norm(forward)
    local right = { forward[2], -forward[1], 0 }
    if not player then return makePlane(head, forward, right, placements[1]) end
    local appliance = device and Game.FindEntityByID(device)
    if Theme.live(appliance) and appliance:IsA("VendingMachine") then
        -- Decorative screens may extend beyond the vendor's collision shapes.
        local pos = appliance:GetWorldPosition()
        local offset = { pos.x - head.x, pos.y - head.y, 0 }
        if V.len(offset) < 1.15 then
            local side = V.dot(offset, right)
            local preferred = math.abs(side) < 0.14 and placements[2]
                or { 0.46, side < 0 and 0.095 or -0.095, -0.13 }
            local plane = makePlane(head, forward, right, preferred)
            if clearPlane(player, head, plane) then
                spdlog.info("Mini-jeu · panneau décalé devant le distributeur")
                return plane
            end
        end
    end
    for index, placement in ipairs(placements) do
        local plane = makePlane(head, forward, right, placement)
        if clearPlane(player, head, plane) then
            if index > 1 then spdlog.info("Mini-jeu · panneau déplacé pour dégager le terminal") end
            return plane
        end
    end
end

local function retire(id)
    local entity = Game.FindEntityByID(id)
    if not Theme.live(entity) then return false end
    exEntitySpawner.Despawn(entity)
    return true
end

local function reap(elapsed)
    for i = #retiring, 1, -1 do
        local request = retiring[i]
        request.age = request.age + elapsed
        local ok, removed = pcall(retire, request.id)
        if ok and removed and request.model and not (session and session.modelId) then play("silence") end
        if (ok and removed) or request.age > 8 then table.remove(retiring, i) end
    end
end

local function discardEntity(id, model)
    local ok, removed = pcall(retire, id)
    if not ok or not removed then retiring[#retiring + 1] = { id = id, age = 0, model = model } end
end

local function modelEntity(current)
    if not current.modelId then return nil end
    if current.managed then
        local entity = Native.VRSpawnedEntity(current.modelId)
        if Theme.live(entity) then return entity end
    end
    return Game.FindEntityByID(current.modelId)
end

local function spawnModel(current)
    local plane = current.plane
    if current.managed then
        current.modelId = Native.VRSpawnTemplate(modelAsset, CName.new(""), plane.center, plane.orientation, {})
    else
        current.modelId = exEntitySpawner.Spawn(modelAsset, plane.transform, "")
    end
    if not current.modelId or not current.modelId.hash or current.modelId.hash == 0 then
        current.modelId = nil
        return false
    end
    current.modelAt = current.time
    spdlog.info("Mini-jeu · contrôleur natif demandé dans le monde")
    return true
end

local function removeModel(current)
    if not current.modelId then return false end
    if current.managed then return Native.VRSpawnDelete(current.modelId) == true end
    return retire(current.modelId)
end

local function setBacking(s, visible, scale)
    local nextBacking = visible and opacity > 0 and s.backings[opacity] or nil
    scale = scale or preferredScale
    local changed = s.activeBacking ~= nextBacking
    if changed and Theme.live(s.activeBacking) then s.activeBacking:Toggle(false) end
    if Theme.live(nextBacking) then
        local ratio = scale / Panel.scale
        if s.scales[nextBacking] ~= scale then
            nextBacking.visualScale = Vector3.new(0.458 * ratio, 0.308 * ratio, 1)
            s.scales[nextBacking] = scale
        end
        if changed then nextBacking:Toggle(true) end
    end
    s.activeBacking = nextBacking
end

local function dropSurface()
    if not surface then return end
    if surface.ui then pcall(function() surface.ui.panel:SetVisible(false) end) end
    if surface.loading then pcall(function() surface.loading:SetVisible(false) end) end
    pcall(setBacking, surface, false)
    if Theme.live(surface.display) and surface.shown then pcall(function() surface.display:Toggle(false) end) end
    discardEntity(surface.id)
    surface = nil
end

local function showLoading(plane)
    local s = surface
    if not s or not s.ready or s.shown then return end
    if Native.VREntitySetWorldTransform(s.entity, plane.transform) then
        setBacking(s, true)
        s.display:Toggle(true)
        s.shown = true
        play("connect")
        spdlog.info("Mini-jeu · connexion affichée dans la scène")
    end
end

local function restore()
    if not restoreScene then return end
    local ok, restored = pcall(Native.NetrunnerVRBreachScene, false)
    if ok and restored then restoreScene = false end
end

local function setWorldFrozen(current, player, wanted)
    if not wanted and not current.worldFrozen then return end
    local active = player:NetrunnerVRBreachSetWorldFrozen(current.device, wanted)
    current.worldFrozen = wanted and active
end

local function stop(reason, retainCable, resultPending)
    local old, request = session, attempt
    session = nil
    if old and request and Theme.live(request.player) then pcall(setWorldFrozen, old, request.player, false) end
    clearEdgePose(old)
    dropSurface()
    if old and old.modelId then
        local ok, removed = pcall(removeModel, old)
        if not (ok and removed) then discardEntity(old.modelId, true) end
        play("silence")
    end
    if request and not request.routed and Theme.live(request.player) then
        local ok, owned = pcall(function() return request.player:NetrunnerVRBreachOwnsRequest(request.device) end)
        request.routed = ok and owned
    end
    if request and request.routed then
        request.routed, request.done = false, true
        local ok, err = pcall(function() request.player:NetrunnerVRBreachEndWorld(request.device) end)
        if not ok then spdlog.warning("Mini-jeu · fermeture du contrôleur · " .. tostring(err)) end
        local keepPlug = retainCable == true or (old ~= nil and (old.finishing ~= nil or old.resultTime ~= nil))
        local notified, queued = pcall(disconnect, request.device, keepPlug, resultPending, old and old.finishing ~= nil)
        if not notified then spdlog.warning("Mini-jeu · fermeture du lien · " .. tostring(queued)) end
        spdlog.info("Mini-jeu · écran fermé · " .. tostring(reason or "fermeture demandée")
            .. (notified and queued and (keepPlug and " · retrait manuel du câble attendu" or " · retour du câble demandé") or ""))
    elseif reason then
        spdlog.warning("Mini-jeu · " .. reason)
    end
    restore()
end

local function capabilities()
    return exEntitySpawner ~= nil and type(Native.VREntitySetWorldTransform) == "function"
        and type(Native.VRMenuSurfaceReady) == "function" and type(Native.VRMenuPointer) == "function"
        and type(Native.VRViewWorldPos) == "function" and type(Native.VRViewWorldRot) == "function"
        and type(Native.VRHandRawWorld) == "function"
        and type(Native.SetVRDiagCapture) == "function" and type(Native.NetrunnerVRBreachNativeReady) == "function"
        and type(Native.NetrunnerVRBreachPlayableNative) == "function"
        and type(Native.NetrunnerVRBreachScene) == "function" and type(Native.NetrunnerVRBreachSelectNative) == "function"
        and type(Native.NetrunnerVRBreachSceneRunning) == "function"
        and type(Native.NetrunnerVRBreachFinishNative) == "function"
        and Native.NetrunnerVRBreachNativeReady()
end

local function warm(elapsed)
    if not surface then
        local plane = worldPlane()
        if not plane then return end
        local id = exEntitySpawner.Spawn(asset, plane.transform, "")
        if not id then return end
        surface = { id = id, age = 0, backings = {}, scales = {} }
        Native.SetVRDiagCapture(1)
    end
    local s = surface
    if s.ready then return end
    s.age = s.age + elapsed
    if s.age > warmupLimit then
        spdlog.warning("Mini-jeu · surface du monde non prête")
        dropSurface()
        return
    end
    if not Theme.live(s.entity) then s.entity = Game.FindEntityByID(s.id) end
    if not Theme.live(s.entity) then return end
    if not Theme.live(s.component) then s.component = s.entity:FindComponentByName(CName.new("vrp_menu_ui")) end
    if not Theme.live(s.display) then s.display = s.entity:FindComponentByName(CName.new("display")) end
    if not Theme.live(s.backings[10]) then s.backings[10] = s.entity:FindComponentByName(CName.new("backing")) end
    if not Theme.live(s.component) or not Theme.live(s.display) or not Theme.live(s.backings[10]) then return end
    if not Theme.live(s.root) then s.root = s.component:GetWidget() end
    if not Theme.live(s.root) then return end
    if not s.pixel then
        -- A black pixel marks the empty canvas dirty so Ink writes to the GPU while the mesh is off.
        s.pixel = Theme.rect(s.root, 0, 0, 1, 1, { 0, 0, 0 }, 1)
        s.loading = Panel.loading(s.root, opacity)
        s.loading:SetScale(Theme.vector(preferredScale, preferredScale))
        for i = 1, 9 do s.backings[i] = s.entity:FindComponentByName(CName.new("backing_" .. i)) end
        s.scales[s.backings[10]] = Panel.scale
        for i = 1, 9 do if Theme.live(s.backings[i]) then s.scales[s.backings[i]] = Panel.scale end end
        pcall(function() s.component.glitchValue = 0 end)
    end
    s.ready = Native.VRMenuSurfaceReady(s.component, s.root) == true
    if s.ready then spdlog.info("Mini-jeu · texture de la surface physique prête") end
end

local function openAttempt(player, device, elapsed)
    local key = tostring(device.hash)
    if not attempt or attempt.key ~= key then
        attempt = { key = key, player = player, device = device, age = 0 }
    end
    if attempt.done then return end
    attempt.age = attempt.age + elapsed
    local routed = player:NetrunnerVRBreachOwnsRequest(device)
    if attempt.routed and not routed then
        stop("demande d’intrusion interrompue")
        return
    end
    if routed and not attempt.routed then
        attempt.routed = true
        spdlog.info("Mini-jeu · prise en charge du point d’accès dans la scène · " .. key)
    end
    local reason
    if not routed then reason = "demande native absente ou interrompue"
    elseif not player:NetrunnerVRBreachNetworkActive(device) then reason = "point d’accès non confirmé"
    elseif restoreScene then reason = "transition précédente encore active" end
    if reason then
        if attempt.age >= attachLimit then
            attempt.done = true
            stop(attempt.routed and reason or nil)
        end
        return
    end
    -- The stock jack-in animation can move V after the connection message has appeared.
    if attempt.nextPlacement and attempt.age < attempt.nextPlacement then return end
    attempt.nextPlacement = attempt.age + clearanceInterval
    local plane = worldPlane(player, device)
    if not plane then
        if attempt.age >= attachLimit then
            attempt.done = true
            stop("aucune place libre pour le panneau")
        end
        return
    end
    attempt.done = true
    session = { device = device, key = key, plane = plane, scale = preferredScale,
        time = 0, read = 0, hands = { {}, {} }, setupDeadline = setupLimit,
        managed = type(Native.VRSpawnTemplate) == "function" and type(Native.VRSpawnDelete) == "function"
            and type(Native.VRSpawnedEntity) == "function" }
    if not Native.NetrunnerVRBreachScene(true) then stop("scène VR indisponible"); return end
    restoreScene = true
    if not player:NetrunnerVRBreachBeginWorld(device) then stop("initialisation native refusée"); return end
    if not spawnModel(session) then stop("entité du contrôleur indisponible") end
end

local function findController(current)
    if Theme.live(current.controller) then return current.controller end
    local entity = modelEntity(current)
    if not Theme.live(entity) then current.modelMissing = "entité"; return end
    local component = entity:FindComponentByName(CName.new("vrp_menu_ui"))
    if not Theme.live(component) then current.modelMissing = "composant"; return end
    local controller = component:GetGameController()
    if not Theme.live(controller) or not controller:IsA("gameuiHackingMinigameGameController") then
        current.modelMissing = "contrôleur"
        return
    end
    local root = component:GetWidget() or controller:GetRootWidget()
    if not Theme.live(root) then current.modelMissing = "widget"; return end
    root:SetOpacity(0)
    controller:NetrunnerVRBreachBindDevice(current.device)
    current.controller = controller
    return controller
end

local function retryModel(current)
    if current.retryAt then
        if current.time < current.retryAt or Theme.live(modelEntity(current)) then return end
        current.retryAt, current.modelId = nil, nil
        if not spawnModel(current) then stop("entité du contrôleur indisponible") end
    elseif not current.retried and (current.managed or Theme.live(modelEntity(current)))
            and current.time - current.modelAt >= modelWait and removeModel(current) then
        play("silence")
        current.retried, current.retryAt = true, current.time + modelSettle
        current.setupDeadline = current.time + setupLimit + modelSettle
        spdlog.info("Mini-jeu · nouvelle tentative de charger le modèle · " .. tostring(current.modelMissing))
    end
end

function Breach.install(disconnectBreach)
    if not capabilities() or type(disconnectBreach) ~= "function" then return false end
    disconnect = disconnectBreach
    if type(ObserveBefore) == "function" then
        pcall(ObserveBefore, "MenuScenario_NetworkBreach", "OnEnterScenario", function()
            spdlog.info("Mini-jeu · scénario plein écran natif appelé")
        end)
    end
    return true
end

local function snapshot(current, terminal)
    local controller = current.controller
    local n = controller:NetrunnerVRBreachDimension()
    if type(n) ~= "number" or n < 2 or n > 9 then return end
    local cells = controller:NetrunnerVRBreachCells()
    if not cells or #cells ~= n * n then return end
    local columnMajor = controller:NetrunnerVRBreachColumnMajor()
    local logic = not terminal and controller:NetrunnerVRBreachSelectionLogic()
    local playable = Theme.live(logic) and Native.NetrunnerVRBreachPlayableNative(logic, controller, n, columnMajor) or {}
    local ready = #playable == #cells
    if not ready then
        for i = 1, #cells do playable[i] = false end
    end
    if not current.timer then
        local config = controller:NetrunnerVRBreachTimerConfig()
        if config and #config == 5 then
            current.timer = { duration = config[1], attempt = config[3], waits = config[4] == 1,
                enabled = config[5] == 1 and config[1] > 0 }
            spdlog.info(("Mini-jeu · chrono natif · tentative %d · base %.2f s · durée %.2f s · départ au toucher %s · actif %s")
                :format(config[3], config[2], config[1], tostring(current.timer.waits), tostring(current.timer.enabled)))
        end
    end
    if not current.networkInfo then current.networkInfo = controller:NetrunnerVRBreachNetworkInfo() or {} end
    return {
        dimension = n, cells = cells, playable = playable, traps = controller:NetrunnerVRBreachTraps(),
        gridReady = ready, columnMajor = columnMajor,
        buffer = controller:NetrunnerVRBreachBuffer() or {}, capacity = controller:NetrunnerVRBreachCapacity(),
        programs = controller:NetrunnerVRBreachPrograms() or {}, timer = controller:NetrunnerVRBreachTimer(),
        timerText = controller:NetrunnerVRBreachTimerText(), revision = controller:NetrunnerVRBreachRevision(),
        duration = current.timer and current.timer.duration, timerOff = current.timer and not current.timer.enabled,
        attempt = current.timer and current.timer.attempt, network = current.networkInfo,
    }
end

local function cellAt(sample, n)
    local x = sample.x * Panel.width - Panel.gridX
    local y = sample.y * Panel.height - Panel.gridY
    if x < 0 or y < 0 or x >= Panel.gridSize or y >= Panel.gridSize then return end
    local pitch = Panel.gridSize / n
    return math.floor(y / pitch) * n + math.floor(x / pitch) + 1
end

local function visibleInScene()
    if not Native.NetrunnerVRBreachSceneRunning() then return false end
    local head, rot = Native.VRViewWorldPos(), Native.VRViewWorldRot()
    -- World widgets render independently of the port's optional HUD marker reprojection.
    return head and head.w >= 0.5 and rot ~= nil
end

local function handPoint(plane, scale, point)
    local offset = V.sub(point, plane.p)
    return Vector4.new(0.5 + V.dot(offset, plane.r) / scale,
        0.5 - V.dot(offset, plane.u) / (scale * 0.5), V.dot(offset, plane.normal), 1)
end

local function pointer(plane, scale)
    local samples = Native.VRMenuPointer(plane.center, plane.right, plane.up, Vector4.new(1, 0.5, 0, 0))
    if not samples or #samples < 8 then return {}, {} end
    local tips, hands = {}, {}
    for i = 1, 2 do
        local hand = Native.VRHandRawWorld(i - 1)
        local tip = samples[4 * (i - 1) + 1]
        if hand and hand.w > 0.5 then
            local hit, origin = samples[4 * i], samples[4 * i - 1]
            local input = hit.w > 0 or hit.x ~= 0 or hit.y ~= 0 or hit.z ~= 0
                or origin.x ~= 0 or origin.y ~= 0 or origin.z ~= 0
            local p = { hand.x, hand.y, hand.z }
            local visiblePalm = type(Native.VRPalmWorldPos) == "function" and Native.VRPalmWorldPos(i - 1)
            local palm = visiblePalm and visiblePalm.w > 0.5 and { visiblePalm.x, visiblePalm.y, visiblePalm.z } or p
            local grip = input and hit.w
            if not input and type(Native.GetVRSharedSlot) == "function" then grip = Native.GetVRSharedSlot(gripSlots[i]) end
            hands[i] = { p = p, grip = grip or nil, trigger = origin.w, palm = handPoint(plane, scale, palm) }
            if tip.w > 0.5 then
                tips[i] = Vector4.new(0.5 + (tip.x - 0.5) / scale, 0.5 + (tip.y - 0.5) / scale, tip.z, tip.w)
            end
        end
    end
    return tips, hands
end

local function applyAppearance(current)
    Panel.appearance(surface.ui, current.scale, opacity)
    setBacking(surface, true, current.scale)
end

local function touched(hand, tip, elapsed)
    if not tip or tip.z < through or elapsed <= 0 or elapsed > 0.1 then
        hand.armed, hand.previous = false, nil
        return false
    end
    if tip.z >= release then hand.armed = true end
    local contact = hand.armed and hand.previous and hand.previous > press and tip.z <= press
    hand.previous = tip.z
    if contact then hand.armed = false end
    return contact
end

local function canGrip(side)
    if type(Native.VRHandHolds) == "function" and Native.VRHandHolds(side) then return false end
    local collision = type(GetMod) == "function" and GetMod("CyberpunkVRPort_HandCollision")
    local state = collision and collision.graspState and collision.graspState(side)
    return not state or not state.held
end

local upAxis = { 0, 0, 1 }

local function faceWhileHeld(eye, contact, dx, dy)
    -- In the resulting basis, eye - contact has components (-dx, -dy, depth).
    local sight = V.sub(eye, contact)
    local horizontal = { sight[1], sight[2], 0 }
    local reach = V.len(horizontal)
    local depthSquared = V.dot(sight, sight) - dx * dx - dy * dy
    if reach <= math.abs(dx) + 0.02 or depthSquared < 0.105 ^ 2 then return end
    local sine = dx / reach
    local yaw = V.scale(horizontal, 1 / reach)
    local right = V.sub(V.scale(V.cross(upAxis, yaw), math.sqrt(1 - sine * sine)), V.scale(yaw, sine))
    local depth = math.sqrt(depthSquared)
    local axial = V.add(sight, V.scale(right, dx))
    local normal = V.norm(V.add(V.scale(axial, depth), V.scale(V.cross(axial, right), dy)))
    local up = V.cross(normal, right)
    return V.sub(contact, V.add(V.scale(right, dx), V.scale(up, dy))), right, up
end

local function dragTarget(drag, hand, head)
    local eye = { head.x, head.y, head.z }
    local delta = V.sub(hand.p, drag.start)
    local plane, scale = drag.plane, drag.scale
    local right, up = plane.r, plane.u
    local center = V.add(plane.p, delta)
    if drag.control.kind == "resize" then
        local diagonal = V.add(V.scale(right, drag.dx + drag.cornerX), V.scale(up, drag.dy + drag.cornerY))
        local ratio = 1 + V.dot(delta, diagonal) / V.dot(diagonal, diagonal)
        scale = math.max(Panel.minScale, math.min(Panel.maxScale, drag.scale * ratio))
        local opposite = V.add(V.scale(right, drag.cornerX), V.scale(up, drag.cornerY))
        center = V.add(plane.p, V.scale(opposite, scale / drag.scale - 1))
    else
        if not drag.moved and V.len(delta) < 0.006 then return end
        drag.moved = true
        -- The contact point, not the centre, follows the motion of the hand.
        center, right, up = faceWhileHeld(eye, V.add(drag.contact, delta), drag.dx, drag.dy)
        if not center then return end
    end

    return center, right, up, scale
end

local function planeDifference(a, b)
    return V.dist(a.p, b.p) > 0.0002 or V.dot(a.r, b.r) < 0.999999 or V.dot(a.u, b.u) < 0.999999
end

local function blendDragPlane(from, to, drag, alpha)
    local rotation = V.qslerp(from.q, to.q, alpha)
    local right, up = V.qrot(rotation, { -1, 0, 0 }), V.qrot(rotation, { 0, -1, 0 })
    local a = V.add(from.p, V.add(V.scale(from.r, drag.dx), V.scale(from.u, drag.dy)))
    local b = V.add(to.p, V.add(V.scale(to.r, drag.dx), V.scale(to.u, drag.dy)))
    local center = V.sub(V.lerp(a, b, alpha), V.add(V.scale(right, drag.dx), V.scale(up, drag.dy)))
    return planeAt(center, right, up)
end

local function dragPanel(current, player, drag, hand, elapsed)
    local isResize = drag.control.kind == "resize"
    if elapsed <= 0 then return end
    local head = Native.VRViewWorldPos()
    if not head or head.w < 0.5 then return end
    local center, right, up, scale = dragTarget(drag, hand, head)
    if not center then return end
    local applied
    local alpha = 1 - math.exp(-math.min(0.1, elapsed) / 0.024)
    if isResize then
        if scale == current.scale then return end
        local from = current.plane
        local reach = 2 * V.dist(from.p, center)
        -- Apply the same fraction to the center and scale so the opposite
        -- corner remains fixed. Keep each display step inside the clearance margin.
        alpha = reach < 0.0005 and 1 or math.min(alpha, 0.032 / math.max(reach, 0.032))
        applied = planeAt(V.lerp(from.p, center, alpha), right, up)
        scale = current.scale + (scale - current.scale) * alpha
    else
        local goal = { p = center, r = right, u = up }
        local from = current.plane
        if not planeDifference(from, goal) then return end
        goal.q = V.qbasis(V.scale(right, -1), V.scale(up, -1), V.cross(right, up))
        local reach = V.dist(from.p, center) + scale / Panel.scale
            * (0.28 * V.dist(from.r, right) + 0.17 * V.dist(from.u, up))
        -- Limit the step before checking the pose that will actually be displayed.
        applied = blendDragPlane(from, goal, drag, math.min(alpha, 0.032 / math.max(reach, 0.032)))
    end
    if clearPlane(player, head, applied, scale) and Native.VREntitySetWorldTransform(surface.entity, applied.transform) then
        current.plane = applied
        if current.scale ~= scale then
            current.scale, preferredScale = scale, scale
            applyAppearance(current)
        end
    end
end

local function tactileTip(hand, tip)
    -- Squeeze with the trigger up extends the index in the port. Wait one sample when it changes pose.
    if hand and (hand.gripStarted or (hand.grip or 0) >= 0.40 and hand.trigger >= 0.55) then return nil end
    return tip
end

local function manipulate(current, player, tips, hands, elapsed)
    current.grips = current.grips or { {}, {} }
    local hover
    for i = 1, 2 do
        local hand, tip, grip = hands[i], tips[i], current.grips[i]
        local control, sample, onContent = Panel.gripAt(tip, hand and hand.palm, current.scale)
        local candidate
        if hand and control then
            local x, y = Panel.grabPoint(control, sample)
            local dx, dy = (x - 0.5) * current.scale, (0.5 - y) * current.scale * 0.5
            local contact = V.add(current.plane.p, V.add(V.scale(current.plane.r, dx), V.scale(current.plane.u, dy)))
            if V.dist(hand.p, contact) < 0.22 then
                candidate = { control = control, dx = dx, dy = dy, point = contact }
            end
        end
        if not hand or hand.grip == nil then
            grip.armed, grip.candidate, grip.pending = nil, nil, nil
        elseif hand.grip < 0.40 then
            grip.armed, grip.pending = true, nil
            if candidate then grip.candidate, grip.untilTime = candidate, current.time + 0.18 end
        elseif grip.armed and hand.grip >= 0.62 then
            grip.armed, grip.pending = false, current.time + 0.24
            hand.gripStarted = true
            current.hands[i] = {}
        end
        if onContent then grip.candidate, grip.pending = nil, nil end
        if grip.untilTime and current.time > grip.untilTime then grip.candidate = nil end
        if grip.pending and current.time > grip.pending then grip.pending = nil end
        grip.hover = candidate
        local touchedControl = Panel.control(tip)
        hover = hover or (candidate and candidate.control)
            or (touchedControl and touchedControl.kind == "opacity" and touchedControl)
    end

    local drag = current.drag
    if drag then
        local i = drag.hand
        local hand = hands[i]
        local tip = tactileTip(hand, tips[i])
        local released = not hand or (drag.touch and (not tip or tip.z > release or tip.z < -0.07))
            or (not drag.touch and hand.grip ~= nil and hand.grip < 0.40)
        if not drag.touch and hand and hand.grip == nil then
            drag.missingSince = drag.missingSince or current.time
            released = current.time - drag.missingSince > 0.18
        else
            drag.missingSince = nil
        end
        if released then
            current.drag, current.hands = nil, { {}, {} }
        else
            if drag.control.kind == "opacity" and not drag.missingSince then
                opacity = Panel.opacityAt(tip)
                applyAppearance(current)
                Panel.point(surface.ui, tip)
            elseif not drag.missingSince then
                dragPanel(current, player, drag, hand, elapsed)
            end
            Panel.highlight(surface.ui, nil, drag.control)
            return true
        end
    end
    for i = 1, 2 do
        local hand, grip = hands[i], current.grips[i]
        local tip = tactileTip(hand, tips[i])
        local control = Panel.control(tip)
        local nearTouch = control and control.kind == "opacity" and touched(current.hands[i], tip, elapsed)
        local cached = grip.candidate
        if cached and grip.hover and grip.hover.control ~= cached.control then cached = nil end
        local targetGrip = grip.pending and (cached or grip.hover)
        local nearGrip = hand and targetGrip and V.dist(hand.p, targetGrip.point) < 0.22
        local gripped = nearGrip and canGrip(i - 1)
        if gripped then grip.pending = nil end
        local target = gripped and targetGrip.control or (nearTouch and control)
        if hand and target then
            local plane, scale = current.plane, current.scale
            current.drag = { control = target, hand = i, touch = not gripped,
                plane = plane, scale = scale, start = hand.p }
            if gripped then
                current.drag.dx, current.drag.dy = targetGrip.dx, targetGrip.dy
                current.drag.contact = targetGrip.point
                current.drag.cornerX = (target.x / Panel.width - 0.5) * scale
                current.drag.cornerY = (0.5 - target.y / Panel.height) * scale * 0.5
                startEdgePose(current, i)
                if type(Native.VRHapticEvent) == "function" then pcall(Native.VRHapticEvent, 20, i) end
            end
            if target.kind == "opacity" then
                opacity = Panel.opacityAt(tip)
                applyAppearance(current)
            end
            current.hands, current.hovered = { {}, {} }, nil
            Panel.highlight(surface.ui, nil, target)
            Panel.select(surface.ui, nil)
            Panel.point(surface.ui, nil)
            return true
        end
    end
    Panel.highlight(surface.ui, hover)
    return drag ~= nil
end

local function pick(index, hand, view)
    local current = session
    local n = view.dimension
    local row, col = math.floor((index - 1) / n), (index - 1) % n
    local controller = current.controller
    local nativeIndex = view.columnMajor and col * n + row or row * n + col
    local logic = controller:NetrunnerVRBreachSelectionLogic()
    if not Theme.live(logic) then return end
    if Native.NetrunnerVRBreachSelectNative(logic, controller, nativeIndex, n) and session == current then
        current.pick = { index = index, hand = hand, time = current.time, revision = view.revision,
            value = view.cells[index], buffer = table.concat(view.buffer, "\0") }
        current.read = 0
    end
end

local function confirm(view, terminal)
    local current = session
    local pending = current.pick
    if not pending then return end
    if terminal or view and (pending.revision ~= view.revision or pending.value ~= view.cells[pending.index]
            or pending.buffer ~= table.concat(view.buffer, "\0")) then
        current.pick = nil
        spdlog.info("Mini-jeu · toucher validé par la grille native · case " .. pending.index)
        Panel.contact(surface.ui, pending.index)
        play("press")
        if type(Native.VRHapticEvent) == "function" then pcall(Native.VRHapticEvent, 20, pending.hand) end
    elseif current.time - pending.time > confirmLimit then
        stop("sélection native non confirmée")
    end
end

local function track(view, tips, elapsed)
    local current = session
    local point, focus
    for hand = 2, 1, -1 do
        local tip = tips[hand]
        local near = tip and tip.z < 0.09 and tip.z >= through
        local exit = near and Panel.exitHit(tip)
        local index = near and cellAt(tip, view.dimension)
        local contact = touched(current.hands[hand], tip, elapsed)
        if exit and contact then
            play("exit")
            stop("fermeture tactile", true, false)
            return
        end
        if (exit or index) and not point then point = tip end
        if index and view.playable[index] then
            if not focus then focus = index end
            if contact and not current.pick then pick(index, hand, view) end
            if session ~= current then return end
        end
    end
    -- Directly submitting a grid cell skips the original Ink hover/press handlers.
    if focus and focus ~= current.hovered and current.time >= (current.nextHoverSound or 0) then
        play("hover")
        current.nextHoverSound = current.time + 0.12
    end
    current.hovered = focus
    Panel.point(surface.ui, point)
    Panel.select(surface.ui, focus)
end

local function submitResult(current, logic)
    -- The native exit may close the network before it returns.
    current.finishing = current.time
    if Native.NetrunnerVRBreachFinishNative(logic, current.controller) then return true end
    current.finishing = nil
    return false
end

local function result(current, stage, tips, elapsed)
    confirm(nil, true)
    if not current.resultTime then
        current.resultTime = current.time
        local view = snapshot(current, true)
        if view and view.dimension == current.view.dimension then Panel.paint(surface.ui, view) end
    end
    local logic = current.controller:NetrunnerVRBreachResultLogic()
    local ready = Theme.live(logic)
    if not current.resultShown or current.exitReady ~= ready then
        Panel.finish(surface.ui, stage == 2, ready)
        current.resultShown, current.exitReady = true, ready
        if ready then current.hands = { {}, {} } end
    end
    local point
    for hand = 2, 1, -1 do
        local tip = tips[hand]
        local contact = touched(current.hands[hand], tip, elapsed)
        if tip and tip.z < 0.09 and tip.z >= through and Panel.exitHit(tip) then
            point = point or tip
            if ready and contact and not current.finishing then
                local accepted = submitResult(current, logic)
                if session ~= current then return false end
                if not accepted then stop("fermeture native refusée"); return false end
                if type(Native.VRHapticEvent) == "function" then pcall(Native.VRHapticEvent, 20, hand) end
            end
        end
    end
    Panel.point(surface.ui, point)
    if current.finishing then
        if current.time - current.finishing > 3 then stop("résultat transmis") end
    elseif current.time - current.resultTime > (ready and 30 or 4) then
        if not ready or not submitResult(current, logic) then stop("fermeture native indisponible") end
    end
    return session ~= nil
end

local function prepareSurface(current, elapsed)
    warm(elapsed)
    if not surface or not surface.ready then return false end
    if not surface.anchored then
        surface.anchored = Native.VREntitySetWorldTransform(surface.entity, current.plane.transform)
        if not surface.anchored then return false end
    end
    return true
end

local function keepClear(current, player, elapsed)
    current.nextClearance = (current.nextClearance or 0) - elapsed
    if current.nextClearance > 0 then return not current.blockedAt end
    local head = Native.VRViewWorldPos()
    if not head or head.w < 0.5 then return false end
    current.nextClearance = clearanceInterval
    if clearPlane(player, head, current.plane, current.scale) then
        current.blockedAt = nil
        return true
    end
    current.blockedAt = current.blockedAt or current.time
    current.hands, current.grips, current.drag = { {}, {} }, nil, nil
    clearEdgePose(current)
    local plane = worldPlane(player, current.device)
    if plane and Native.VREntitySetWorldTransform(surface.entity, plane.transform) then
        current.plane, current.sceneStable, current.blockedAt = plane, 0, nil
        current.hovered = nil
        if surface.ui then
            Panel.highlight(surface.ui, nil)
            Panel.point(surface.ui, nil)
            Panel.select(surface.ui, nil)
        end
        return true
    end
    return false
end

local function update(player, elapsed, device, phase, freezeWorld)
    reap(elapsed)
    -- The port creates a different Lua wrapper for the same PlayerPuppet on every call.
    local playerKey = Theme.live(player) and tostring(player:GetEntityID().hash) or nil
    if routedPlayerKey ~= playerKey then
        if routedPlayer then Breach.shutdown(nil, "changement de joueur") end
        if playerKey then
            player:NetrunnerVRBreachEnableRouting(true)
            routedPlayer, routedPlayerKey = player, playerKey
        end
    end
    if restoreScene and not session then restore() end
    if not session then
        if device and Theme.live(player) and (phase == "inserting" or phase == "inserted" or phase == "connected") then
            openAttempt(player, device, elapsed)
            if not session and not attempt.done then
                warm(elapsed)
                if phase ~= "inserting" and surface and surface.ready and not surface.shown
                        and player:NetrunnerVRBreachAuthorized(device)
                        and attempt.age >= (attempt.nextLoadingPlacement or 0) then
                    attempt.nextLoadingPlacement = attempt.age + clearanceInterval
                    local plane = worldPlane(player, device)
                    if plane then showLoading(plane) end
                end
            end
        elseif not pulling[phase] or not Theme.live(player) then
            stop(attempt and attempt.routed and "prise libérée" or nil)
            attempt = nil
        elseif capabilities() then
            attempt = nil
            warm(elapsed)
        end
        if not session then return false end
    end
    local current = session
    if not device or tostring(device.hash) ~= current.key then
        -- The link polls first, and may already be awaiting a manual pull when the network closes.
        local returning = not device and phase == "returning" and current.firstPlayable
        stop(returning and "fermeture native détectée" or "prise libérée", returning)
        return false
    end
    if not player:NetrunnerVRBreachNetworkActive(current.device) then
        -- Some terminals consume their shared result before the panel can show the exit button.
        stop(current.finishing and "résultat transmis" or "fermeture native détectée", current.firstPlayable)
        return false
    end
    if not player:NetrunnerVRBreachKeepWorldLive(current.device) then
        stop("scène interrompue")
        return false
    end
    current.time, current.read = current.time + elapsed, current.read - elapsed
    local surfaceReady = prepareSurface(current, elapsed)
    local sceneReady = visibleInScene()
    local clear = surfaceReady and keepClear(current, player, elapsed)
    local tips, hands = {}, {}
    if clear then tips, hands = pointer(current.plane, current.scale) end
    local hasTip = tips[1] or tips[2]
    current.sceneStable = hasTip and sceneReady and elapsed <= 0.1 and ((current.sceneStable or 0) + elapsed) or 0
    if surfaceReady and current.sceneStable >= sceneStability and not surface.ui then showLoading(current.plane) end
    local controller
    if not current.retryAt then controller = findController(current) end
    if not Theme.live(controller) then
        if current.covered or current.time > current.setupDeadline then
            stop("contrôleur de l’intrusion indisponible · " .. tostring(current.modelMissing))
        else
            retryModel(current)
        end
        return false
    end
    local stage = controller:NetrunnerVRBreachStage()
    setWorldFrozen(current, player, freezeWorld == true and current.covered and sceneReady
        and clear and not current.finishing)
    if current.blockedAt then
        setBacking(surface, false)
        local ui = surface.ui
        if ui then ui.panel:SetVisible(false)
        elseif surface.loading then surface.loading:SetVisible(false) end
        local blockedFor = current.time - current.blockedAt
        if current.finishing then
            if current.time - current.finishing > 3 then stop("résultat transmis") end
        elseif blockedFor > clearanceLimit then
            local logic = (stage == 2 or stage == 3) and controller:NetrunnerVRBreachResultLogic()
            if not (Theme.live(logic) and submitResult(current, logic))
                    and (controller:NetrunnerVRBreachInProgress() or blockedFor > setupLimit) then
                stop("le décor bloque le panneau")
            end
        end
        return false
    end
    if surface and surface.loading then
        surface.loading:SetVisible(sceneReady)
        if surface.shown then setBacking(surface, sceneReady) end
    end
    local tracked = hasTip or (current.drag and hands[current.drag.hand])
    if tracked then
        if current.handsAway then
            spdlog.info(("Mini-jeu · mains de nouveau suivies · %.1f s"):format(current.trackingLoss))
        end
        current.trackingLoss, current.handsAway = 0, nil
    else
        -- Controllers sleep or leave the cameras' view while the player studies the grid. Keep it open:
        -- touched() already makes a returning finger withdraw before it can press.
        current.trackingLoss = (current.trackingLoss or 0) + elapsed
        if current.covered and not current.handsAway and current.trackingLoss > trackingNotice then
            current.handsAway = true
            spdlog.info("Mini-jeu · mains non suivies, panneau conservé")
        end
    end
    if current.covered then
        current.sceneLoss = sceneReady and 0 or (current.sceneLoss or 0) + elapsed
        if current.sceneLoss > 0.33 then stop("composition de la scène interrompue"); return false end
        if current.sceneLoss > 0 then
            current.hands, current.drag, current.grips = { {}, {} }, nil, nil
            clearEdgePose(current)
            surface.ui.panel:SetVisible(false)
            setBacking(surface, false)
            return false
        end
        surface.ui.panel:SetVisible(true)
        setBacking(surface, true, current.scale)
        Panel.animate(surface.ui, elapsed)
    end
    local interacting = current.covered and manipulate(current, player, tips, hands, elapsed)
    if current.covered then
        animateEdgePose(current, elapsed)
        Panel.reveal(surface.ui, tips, hands, current.scale, elapsed)
    end
    for i = 1, 2 do tips[i] = tactileTip(hands[i], tips[i]) end
    if current.covered and (stage == 2 or stage == 3) then
        return result(current, stage, interacting and {} or tips, elapsed)
    end
    if current.finishing then
        if current.time - current.finishing > 3 then stop("résultat transmis"); return false end
        return true
    end
    if not controller:NetrunnerVRBreachInProgress() then
        if current.covered and current.firstPlayable then
            -- The shared board can leave InProgress before this controller's result becomes available.
            current.resultPending = current.resultPending or current.time
            if current.time - current.resultPending <= setupLimit then
                Panel.point(surface.ui, nil)
                return true
            end
        end
        if current.covered or current.time > current.setupDeadline then stop("grille d’intrusion inactive") end
        return false
    end
    current.resultPending = nil

    if current.read <= 0 then
        current.read = readInterval
        local view = snapshot(current)
        if not view or current.view and view.dimension ~= current.view.dimension then
            if current.covered or current.time > current.setupDeadline then stop("matrice native indisponible") end
            return false
        end
        confirm(view)
        if session ~= current then return false end
        current.view = view
        if not current.firstPlayable then
            local active = 0
            for _, allowed in ipairs(view.playable) do if allowed then active = active + 1 end end
            if active > 0 then
                current.firstPlayable = true
                spdlog.info(("Mini-jeu · grille du moteur · %d cases jouables sur %d"):format(active, #view.cells))
            elseif current.time > current.setupDeadline + 2 then
                stop(view.gridReady and "le moteur ne propose aucune case" or "modèle de grille non initialisé")
                return false
            end
        end
        if surface and surface.ui then Panel.paint(surface.ui, view) end
    end
    if not current.view then return false end
    if not current.covered then
        if current.time > current.setupDeadline then
            local reason = not surfaceReady and "texture du panneau indisponible"
                or not hasTip and "index non suivi dans la scène"
                or not Native.NetrunnerVRBreachSceneRunning() and "moteur encore en mode menu"
                or "rendu du panneau non confirmé"
            stop(reason)
            return false
        end
        if current.sceneStable < sceneStability then return false end
        if not surface.ui then
            surface.ui = Panel.build(surface.root, current.view.dimension)
            applyAppearance(current)
            if surface.loading then surface.root:RemoveChild(surface.loading); surface.loading = nil end
            Panel.paint(surface.ui, current.view)
            if surface.pixel then surface.root:RemoveChild(surface.pixel); surface.pixel = nil end
            return false -- Wait for the actual panel's texture upload, after the warm-up pixel.
        end
        if not Native.VRMenuSurfaceReady(surface.component, surface.root) then return false end
        current.covered = true
        setBacking(surface, true, current.scale)
        surface.display:Toggle(true)
        surface.shown = true
        setWorldFrozen(current, player, freezeWorld == true)
        spdlog.info("Mini-jeu · panneau physique rouge affiché dans la scène")
    end
    if not interacting then track(current.view, tips, elapsed) end
    return session ~= nil
end

function Breach.update(player, elapsed, device, phase, freezeWorld)
    local ok, active = pcall(update, player, math.max(0, tonumber(elapsed) or 0), device, phase, freezeWorld)
    if ok then return active end
    stop(tostring(active))
    if attempt then attempt.done = true end
    return false
end

function Breach.shutdown(device, reason, keepRouting)
    if device and Theme.live(routedPlayer) and not (attempt and attempt.routed) then
        pcall(function()
            if routedPlayer:NetrunnerVRBreachOwnsRequest(device) then
                attempt = { player = routedPlayer, device = device, routed = true }
            end
        end)
    end
    stop(attempt and attempt.routed and (reason or "arrêt du module") or nil)
    attempt = nil
    -- An accepted external jack can still be playing its animation or progress bar. When an
    -- overlay is open, catch that delayed request and cancel it instead of opening fullscreen.
    if not keepRouting then
        if routedPlayer then pcall(function() routedPlayer:NetrunnerVRBreachEnableRouting(false) end) end
        routedPlayer, routedPlayerKey = nil, nil
    end
    reap(0)
end

return Breach
