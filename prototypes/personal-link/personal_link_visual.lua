local Visual = {}

local asset = "vrport\\ui\\vr_menu_beam.ent"
local ownershipTag = "NetrunnerVRPersonalLinkVisual"
local beamLength, beamPixels = 1.5, 2048
local segmentCount = 5
local state = {}

local function live(object)
    return object ~= nil and IsDefined(object)
end

local function xyz(vector)
    return { vector.x, vector.y, vector.z }
end

local function add(a, b)
    return { a[1] + b[1], a[2] + b[2], a[3] + b[3] }
end

local function subtract(a, b)
    return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

local function multiply(vector, factor)
    return { vector[1] * factor, vector[2] * factor, vector[3] * factor }
end

local function dot(a, b)
    return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function cross(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

local function unit(vector)
    local length = math.sqrt(dot(vector, vector))
    if length > 0.0001 then return multiply(vector, 1 / length), length end
end

-- Rotation whose columns are the beam plane's local X, Y and Z in the world.
local function orientation(x, y, z)
    local trace = x[1] + y[2] + z[3]
    if trace > 0 then
        local s = 2 * math.sqrt(trace + 1)
        return Quaternion.new((y[3] - z[2]) / s, (z[1] - x[3]) / s, (x[2] - y[1]) / s, s * 0.25)
    end
    if x[1] > y[2] and x[1] > z[3] then
        local s = 2 * math.sqrt(1 + x[1] - y[2] - z[3])
        return Quaternion.new(s * 0.25, (y[1] + x[2]) / s, (z[1] + x[3]) / s, (y[3] - z[2]) / s)
    end
    if y[2] > z[3] then
        local s = 2 * math.sqrt(1 + y[2] - x[1] - z[3])
        return Quaternion.new((y[1] + x[2]) / s, s * 0.25, (z[2] + y[3]) / s, (z[1] - x[3]) / s)
    end
    local s = 2 * math.sqrt(1 + z[3] - x[1] - y[2])
    return Quaternion.new((z[1] + x[3]) / s, (z[2] + y[3]) / s, s * 0.25, (x[2] - y[1]) / s)
end

local function position(vector)
    return Vector4.new(vector[1], vector[2], vector[3], 1)
end

local function beamPose(from, to, eye)
    local direction, length = unit(subtract(to, from))
    if not direction then return end
    local towardEye = subtract(eye, from)
    local normal = unit(subtract(towardEye, multiply(direction, dot(towardEye, direction))))
    if not normal then
        local reference = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
        normal = unit(cross(direction, reference))
    end
    -- Ink paints down the beam from its first edge, 0.75 m before the entity center.
    return add(from, multiply(direction, beamLength * 0.5)),
        orientation(cross(direction, normal), direction, normal), math.min(length, beamLength)
end

local cable = {
    { x = 0, width = 16, start = 0, finish = 1, color = { 0.37, 0.40, 0.43 }, opacity = 0.72 },
    { x = 4, width = 6, start = 0, finish = 1, color = { 0.67, 0.58, 0.43 }, opacity = 0.72 },
}

local plug = {
    { x = 0, width = 16, start = 0, finish = 0.72, color = { 0.40, 0.47, 0.53 }, opacity = 0.94 },
    { x = 2, width = 12, start = 0.12, finish = 0.24, color = { 0.76, 0.80, 0.84 }, opacity = 0.82 },
    { x = 4, width = 8, start = 0.71, finish = 1, color = { 0.88, 0.78, 0.55 }, opacity = 0.95 },
}

local socket = {
    { x = 0, width = 16, start = 0.1, finish = 0.82, color = { 0.36, 0.43, 0.47 }, opacity = 0.78 },
    { x = 2, width = 12, start = 0.72, finish = 0.91, color = { 0.96, 0.65, 0.32 }, opacity = 0.93 },
}

local insertionMarker = {
    { x = 0, width = 16, start = 0, finish = 0.22, color = { 0.39, 0.91, 0.89 }, opacity = 0.88 },
    { x = 0, width = 16, start = 0.78, finish = 1, color = { 0.39, 0.91, 0.89 }, opacity = 0.88 },
}

local function build(layer, definition)
    local node = inkRectangleWidget.new()
    node:SetAnchor(inkEAnchor.TopLeft)
    node:SetAnchorPoint(Vector2.new({ X = 0, Y = 0 }))
    local rgb = definition.color
    node:SetTintColor(HDRColor.new({ Red = rgb[1], Green = rgb[2], Blue = rgb[3], Alpha = 1 }))
    node:SetOpacity(definition.opacity)
    node:Reparent(layer)
    return node
end

local function proximityGlow(beam, near)
    if beam.highlighted == near then return end
    beam.highlighted = near
    local rgb = near and { 1, 0.75, 0.32 } or plug[3].color
    beam.nodes[3]:SetTintColor(HDRColor.new({ Red = rgb[1], Green = rgb[2], Blue = rgb[3], Alpha = 1 }))
    beam.nodes[3]:SetOpacity(near and 1 or 0.67)
end

local function layout(beam, length)
    local pixels = math.floor(length * beamPixels / beamLength + 0.5)
    if beam.pixels == pixels then return end
    beam.pixels = pixels
    for i, node in ipairs(beam.nodes) do
        local style = beam.style[i]
        node:SetMargin(inkMargin.new({ left = style.x, top = style.start * pixels, right = 0, bottom = 0 }))
        node:SetSize(Vector2.new({ X = style.width, Y = (style.finish - style.start) * pixels }))
    end
end

local function show(beam, visible)
    if beam and beam.visible ~= visible and live(beam.display) then
        beam.display:Toggle(visible)
        beam.visible = visible
    end
end

local function place(key, from, to, eye, style, width, highlight)
    local center, rotation, length = beamPose(from, to, eye)
    local beam = state[key]
    if not center then show(beam, false); return end
    if not beam then
        local id = Game.VRSpawnTemplate(asset, CName.new(""), position(center), rotation,
            { CName.new(ownershipTag) })
        if not id or id.hash == 0 then return end
        beam = { id = id, style = style }
        state[key] = beam
    end
    if not live(beam.entity) then beam.entity = Game.VRSpawnedEntity(beam.id) end
    if not live(beam.entity) then
        if not Game.VRSpawnManaged(beam.id) then state[key] = nil end
        return false
    end
    if not beam.nodes then
        beam.component = beam.entity:FindComponentByName(CName.new("vrp_menu_ui"))
        beam.display = beam.entity:FindComponentByName(CName.new("display"))
        beam.root = live(beam.component) and beam.component:GetWidget()
        if not live(beam.root) or not live(beam.display) then return end
        if width then
            pcall(function() beam.display.visualScale = Vector3.new(width, beamLength, 1) end)
        end
        pcall(function() beam.component.glitchValue = 0 end)
        beam.nodes = {}
        for i, definition in ipairs(style) do beam.nodes[i] = build(beam.root, definition) end
    end
    if key == "plug" then proximityGlow(beam, highlight == true) end
    local transform = WorldTransform.new()
    transform:SetPosition(position(center))
    transform:SetOrientation(rotation)
    Game.VREntitySetWorldTransform(beam.entity, transform)
    layout(beam, length)
    if not beam.ready then beam.ready = VRMenuSurfaceReady(beam.component, beam.root) end
    if beam.ready then
        show(beam, true)
        if key == "plug" and beam.visible and not state.plugReadyLogged then
            state.plugReadyLogged = true
            spdlog.info("Lien personnel · fiche visible")
        end
    end
    return beam.visible == true
end

local function hideCable()
    for i = 1, segmentCount do show(state[i], false) end
end

local function update(origin, target, phase, nearbySocket, pickupNear)
    local view = VRViewWorldPos()
    if not view or view.w < 0.5 then
        hideCable()
        show(state.plug, false)
        show(state.socket, false)
        show(state.marker, false)
        return false
    end
    local eye, start, finish = xyz(view), xyz(origin), xyz(target)
    if phase == "parked" then
        show(state.socket, false)
    else
        place("socket", add(start, { 0, 0, -0.011 }), add(start, { 0, 0, 0.011 }), eye, socket, 0.014)
    end
    if nearbySocket and phase == "held" then
        local point = xyz(nearbySocket)
        place("marker", add(point, { 0, 0, -0.019 }), add(point, { 0, 0, 0.019 }),
            eye, insertionMarker, 0.016)
    else
        show(state.marker, false)
    end
    local direction, distance = unit(subtract(finish, start))
    if phase == "parked" or not direction or distance < 0.025 then
        hideCable()
        return place("plug", add(finish, { 0, 0, -0.026 }), finish, eye, plug, 0.013, pickupNear)
    end
    local connectorLength = math.min(0.033, distance * 0.5)
    local connectorBase = subtract(finish, multiply(direction, connectorLength))
    local delta = subtract(connectorBase, start)
    local sag = math.min(0.105, distance * 0.24) * (1 - 0.68 * math.min(distance / 1.25, 1))
    local previous = start
    for i = 1, segmentCount do
        local t = i / segmentCount
        local point = add(start, multiply(delta, t))
        point[3] = point[3] - 4 * sag * t * (1 - t)
        place(i, previous, point, eye, cable)
        previous = point
    end
    return place("plug", connectorBase, finish, eye, plug, 0.013, pickupNear)
end

function Visual.shutdown()
    pcall(function() Game.VRSpawnDeleteTagged(CName.new(ownershipTag)) end)
    state = {}
end

function Visual.update(origin, plugPosition, phase, _, nearbySocket, pickupNear)
    if not origin or not phase then
        if next(state) then Visual.shutdown() end
        return false
    end
    if state.disabled then return false end
    local ok, drawn = pcall(update, origin, plugPosition or origin, phase, nearbySocket, pickupNear)
    if ok then return drawn == true end
    spdlog.warning("Rendu du lien personnel indisponible · " .. tostring(drawn))
    Visual.shutdown()
    state.disabled = true
    return false
end

return Visual
