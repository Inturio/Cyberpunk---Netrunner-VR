local Native = require("vr_api")
-- Quickhack dial and the selected hack card beneath it.
local Theme = require("theme")
local Locale = require("locale")
local C = Theme.color
local vector = Theme.vector

local Wrist = {}
local asset = "vrport\\ui\\vr_menu.ent"
local canvasSize, slots = 720, Theme.wheelSlots
local cx, cy = canvasSize / 2, canvasSize / 2
local slotRadius, tile, tickRadius, innerRadius = 250, 112, 334, 182
local pixelsPerMetre = 3200
local detailWidth, gutter, panelGap = 980, 38, 34
local canvasWidth, canvasHeight = 2 * (cx + detailWidth + panelGap), 1600
local anchorX, anchorY = canvasWidth / 2, canvasHeight / 2
local worldGeometry = { x = 1600, y = 800, width = 3200, height = 1600 }
local maxCells, cellHeight, cellGap = 40, 22, 5
local selectedScale, peakScale = 1.16, 1.34
local riseTime, settleTime = 0.055, 0.13
local minimumDepth = 0.22
local wristClearance = 0.026
local s = {}
local defined = Theme.live

local function pose(side)
    local hand = Native.VRHandRawWorld(side)
    local head = Native.VRViewWorldPos()
    if not hand or hand.w < 0.5 or not head or head.w < 0.5 then return end
    local q = Native.VRViewWorldRot()
    if not q then return end
    local dx, dy, dz = hand.x - head.x, hand.y - head.y, hand.z - head.z
    local fx = 2 * (q.i * q.j - q.k * q.r)
    local fy = 1 - 2 * (q.i * q.i + q.k * q.k)
    local fz = 2 * (q.j * q.k + q.i * q.r)
    local ux = 2 * (q.i * q.k + q.j * q.r)
    local uy = 2 * (q.j * q.k - q.i * q.r)
    local uz = 1 - 2 * (q.i * q.i + q.j * q.j)
    -- Keep the plane ahead of the viewpoint for close, low wrist positions.
    local depth = dx * fx + dy * fy + dz * fz
    if depth < -0.12 then return end
    local advance = math.max(minimumDepth - depth, -wristClearance)
    local lift = 0.045 + math.min(math.max(advance, 0), 0.06)
    -- Canvas local X looks left, Y down and Z back towards the viewer.
    local k = math.sqrt(0.5)
    local r = Quaternion.new(-(q.j + q.k) * k, (q.r + q.i) * k, (q.i - q.r) * k, (q.k - q.j) * k)
    return {
        point = Vector4.new(hand.x + fx * advance + ux * lift,
            hand.y + fy * advance + uy * lift, hand.z + fz * advance + uz * lift, 1),
        right = { 1 - 2 * (q.j * q.j + q.k * q.k),
            2 * (q.i * q.j + q.r * q.k), 2 * (q.i * q.k - q.r * q.j) },
        up = { ux, uy, uz },
        orientation = r,
    }
end

-- The view's frame: eye position, forward, up and right, and the canvas orientation that faces the eyes.
local function viewFrame()
    local head = Native.VRViewWorldPos()
    local q = Native.VRViewWorldRot()
    if not head or head.w < 0.5 or not q then return end
    local k = math.sqrt(0.5)
    return {
        head = head,
        forward = { 2 * (q.i * q.j - q.k * q.r), 1 - 2 * (q.i * q.i + q.k * q.k), 2 * (q.j * q.k + q.i * q.r) },
        up = { 2 * (q.i * q.k + q.j * q.r), 2 * (q.j * q.k - q.i * q.r), 1 - 2 * (q.i * q.i + q.j * q.j) },
        right = { 1 - 2 * (q.j * q.j + q.k * q.k), 2 * (q.i * q.j + q.r * q.k), 2 * (q.i * q.k - q.r * q.j) },
        orientation = Quaternion.new(-(q.j + q.k) * k, (q.r + q.i) * k, (q.i - q.r) * k, (q.k - q.j) * k),
    }
end

-- Store the position and heading once, then translate with V while the HUD faces the viewer.
local function floatingPlacement(offset)
    local f = viewFrame()
    if not f then return end
    local player = Game.GetPlayer()
    local body = defined(player) and player:GetWorldPosition()
    if not s.floatAnchor then
        local fx, fy = f.forward[1], f.forward[2]
        local heading = body and player:GetWorldOrientation()
        if heading then
            fx = 2 * (heading.i * heading.j - heading.k * heading.r)
            fy = 1 - 2 * (heading.i * heading.i + heading.k * heading.k)
        end
        local horizontal = math.sqrt(fx * fx + fy * fy)
        if horizontal <= 0.2 then return end
        fx, fy = fx / horizontal, fy / horizontal
        local ahead, side, lift = offset[1], offset[2], offset[3]
        local origin = body or f.head
        s.floatAnchor = {
            x = origin.x + fx * ahead + fy * side,
            y = origin.y + fy * ahead - fx * side,
            z = f.head.z + lift,
            body = body and { x = body.x, y = body.y, z = body.z },
        }
    end
    local anchor = s.floatAnchor
    local x, y, z = anchor.x, anchor.y, anchor.z
    if body and anchor.body then
        x, y, z = x + body.x - anchor.body.x, y + body.y - anchor.body.y, z + body.z - anchor.body.z
    end
    return {
        point = Vector4.new(x, y, z, 1),
        right = f.right, up = f.up, orientation = f.orientation,
    }
end

-- FIXED: where the radial was opened (the hand's position at the press), facing the eyes.
local function fixedPlacement(point)
    local f = viewFrame()
    if not f then return end
    return { point = Vector4.new(point[1], point[2], point[3], 1), right = f.right, up = f.up,
        orientation = f.orientation }
end

-- Halo: inner dashed circle, outer graduation, a rotating sweep and pointer on the selection.
-- A stroke over a dark outline, so the halo reads against the scanner's bright green scenery.
local function stroke(parent, x1, y1, x2, y2, thickness, color, opacity)
    Theme.line(parent, x1, y1, x2, y2, thickness + 5, C.panel, 0.6)
    return Theme.line(parent, x1, y1, x2, y2, thickness, color, opacity)
end

local function polar(radius, angle)
    return cx + radius * math.cos(angle), cy + radius * math.sin(angle)
end

local function buildHalo(ring)
    for i = 0, 47 do
        local a = i * math.pi / 24
        local x1, y1 = polar(innerRadius, a)
        local x2, y2 = polar(innerRadius, a + math.pi / 24 * 0.55)
        stroke(ring, x1, y1, x2, y2, 3.5, C.red, 0.7)
    end
    for i = 0, 71 do
        local a = -math.pi / 2 + i * math.pi / 36
        local major = i % 9 == 0
        local x1, y1 = polar(tickRadius - (major and 28 or 12), a)
        local x2, y2 = polar(tickRadius, a)
        stroke(ring, x1, y1, x2, y2, major and 4.5 or 3, C.red, major and 1 or 0.7)
    end
    local ramArc = Theme.canvas(ring, 0, 0, canvasSize, canvasSize)
    ramArc:SetVisible(false)
    s.ramArc, s.ramSegments = ramArc, {}
    local pitch = math.rad(294) / maxCells
    for i = 1, maxCells do
        local a = math.rad(123) + (i - 1) * pitch
        local x1, y1 = polar(tickRadius + 12, a)
        local x2, y2 = polar(tickRadius + 12, a + pitch * 0.72)
        s.ramSegments[i] = stroke(ramArc, x1, y1, x2, y2, 6, C.redDeep, 1)
    end
    -- Drawn pointing up; the whole canvas turns towards the selected slot.
    local sweep = Theme.canvas(ring, 0, 0, canvasSize, canvasSize)
    sweep:SetRenderTransformPivot(vector(0.5, 0.5))
    for i = -4, 4 do
        local a = -math.pi / 2 + i * math.pi / 36
        local length = i == 0 and 30 or 16
        Theme.line(sweep, cx + (tickRadius - length) * math.cos(a), cy + (tickRadius - length) * math.sin(a),
            cx + tickRadius * math.cos(a), cy + tickRadius * math.sin(a), i == 0 and 5 or 3.5, C.cyan,
            1 - math.abs(i) * 0.17)
    end
    Theme.line(sweep, cx, cy - innerRadius - 4, cx, cy - innerRadius - 34, 4, C.cyan, 0.95)
    local diamond = Theme.rect(sweep, cx - 8, cy - innerRadius - 50, 16, 16, C.cyan, 1)
    diamond:SetRenderTransformPivot(vector(0.5, 0.5))
    diamond:SetRotation(45)
    s.sweep = sweep
end

local function buildTrace(ring)
    local root = Theme.canvas(ring, 0, 0, canvasSize, canvasSize)
    local track = Theme.canvas(root, cx, cy - 12, canvasSize, 24)
    track:SetRenderTransformPivot(vector(0, 0.5))
    local tip = Theme.canvas(root, 0, 0, 32, 32)
    Theme.frame(tip, 6, 6, 20, 20, 6, 2, C.cyan, 0.95)
    Theme.line(tip, 12, 16, 20, 16, 2, C.white, 0.95)
    Theme.line(tip, 16, 12, 16, 20, 2, C.white, 0.95)
    Theme.frame(root, cx - 11, cy - 11, 22, 22, 5, 2, C.red, 0.9)
    Theme.rect(root, cx - 2, cy - 2, 4, 4, C.white, 0.95)
    root:SetVisible(false)
    s.trace = {
        root = root, track = track, tip = tip, time = 0,
        shadow = Theme.rect(track, 0, 7, 1, 10, C.panel, 0.62),
        glow = Theme.rect(track, 0, 10, 1, 4, C.cyan, 0.24),
        core = Theme.rect(track, 0, 11, 1, 2, C.cyan, 0.9),
        rail = Theme.rect(track, 0, 6, 1, 1, C.cyan, 0.7),
        tail = Theme.rect(track, 0, 17, 1, 1, C.cyan, 0.7),
        pulse = Theme.rect(track, 0, 11, 1, 2, C.white, 0.9),
        echo = Theme.rect(track, 0, 14, 1, 2, C.cyan, 0.82),
    }
end

local function paintTrace(view, elapsed)
    local trace, point = s.trace, view.radialPointer
    trace.root:SetVisible(point ~= nil)
    if not point then return end
    local scale = pixelsPerMetre / (view.scale or 1)
    local x, y = point.x * scale, -point.y * scale
    local length = math.sqrt(x * x + y * y)
    local visible = length > 9
    trace.track:SetVisible(visible)
    trace.tip:SetVisible(visible)
    if not visible then return end
    local reach = math.min(length, canvasSize * 0.49)
    trace.track:SetRotation(math.deg((math.atan2 or math.atan)(y, x)))
    trace.shadow:SetSize(vector(reach, 10))
    trace.glow:SetSize(vector(reach, 4))
    trace.core:SetSize(vector(reach, 2))
    Theme.place(trace.rail, reach * 0.17, 6)
    trace.rail:SetSize(vector(reach * 0.46, 1))
    Theme.place(trace.tail, reach * 0.53, 17)
    trace.tail:SetSize(vector(reach * 0.30, 1))
    local intensity = view.radialIdle and 0.48 or 1
    trace.track:SetOpacity(intensity)
    trace.tip:SetOpacity(intensity)
    trace.time = (trace.time + elapsed * 320) % 3600
    local packet = math.min(reach * 0.30, 26)
    local run = reach - packet
    local offset = trace.time % run
    trace.pulse:SetSize(vector(packet, 2))
    trace.echo:SetSize(vector(packet * 0.50, 2))
    Theme.place(trace.pulse, offset, 11)
    Theme.place(trace.echo, (offset - packet * 0.8) % run, 14)
    Theme.place(trace.tip, cx + x * reach / length - 16, cy + y * reach / length - 16)
end

local cooldownSegments = 24
local function buildTile(ring)
    local base = Theme.canvas(ring, 0, 0, tile, tile)
    base:SetRenderTransformPivot(vector(0.5, 0.5))
    local node = { base = base }
    node.glow = Theme.rect(base, -7, -7, tile + 14, tile + 14, C.cyan, 0)
    node.fill = Theme.rect(base, 0, 0, tile, tile, C.panel, 0.88)
    node.cooldown = {}
    for i = 1, cooldownSegments do
        local a = -math.pi / 2 + (i - 1) * 2 * math.pi / cooldownSegments
        local dx, dy = math.cos(a), math.sin(a)
        local mark = Theme.line(base, tile / 2 + 34 * dx, tile / 2 + 34 * dy,
            tile / 2 + 51 * dx, tile / 2 + 51 * dy, 5, C.yellow, 0.82)
        mark:SetVisible(false)
        node.cooldown[i] = mark
    end
    node.frame = Theme.frame(base, 0, 0, tile, tile, 20, 2.5, C.redDim, 0.95)
    node.img = Theme.attach(base, inkImageWidget.new(), 19, 13, 74, 74)
    node.fallback = Theme.text(base, tile / 2, tile / 2 - 6, 52, C.red, { alignX = 0.5, alignY = 0.5, style = "Semi-Bold" })
    node.badge = Theme.rect(base, tile - 40, tile - 30, 40, 30, C.redDeep, 0.96)
    node.cost = Theme.text(base, tile - 20, tile - 15, 24, C.yellow, { alignX = 0.5, alignY = 0.5, style = "Semi-Bold" })
    node.slash = Theme.line(base, 18, tile - 18, tile - 18, 18, 4, C.redHot, 0.9)
    return node
end

local function buildCard(attachment)
    local panel = Theme.canvas(attachment, 0, 0, detailWidth, 1)
    panel:SetRenderTransformPivot(vector(0, 0))
    panel:SetVisible(false)
    local inner = detailWidth - 2 * gutter
    local d = { panel = panel, cells = {} }
    d.fill = Theme.rect(panel, 0, 0, detailWidth, 1, C.panel, 0.84)
    d.edge = Theme.rect(panel, 0, 0, 6, 1, C.red, 0.95)
    Theme.rect(panel, 0, 0, detailWidth - 44, 2, C.redDim, 0.9)
    Theme.line(panel, detailWidth - 44, 0, detailWidth, 44, 2, C.redDim, 0.9)
    Theme.rect(panel, 0, 0, 190, 7, C.red, 0.95)
    d.header = Theme.text(panel, gutter, 22, 26, C.red, { label = true, upper = true })
    d.index = Theme.text(panel, detailWidth - gutter - 30, 22, 26, C.grey, { label = true, alignX = 1 })
    d.title = Theme.text(panel, gutter, 0, 58, C.red, { style = "Semi-Bold", upper = true, wrap = inner })
    d.stats = Theme.text(panel, gutter, 0, 30, C.cyan, { upper = true, wrap = inner })
    d.ram = Theme.canvas(panel, gutter, 0, inner, 92)
    d.ramLabel = Theme.text(d.ram, 0, 4, 26, C.grey, { label = true, upper = true })
    d.balance = Theme.text(d.ram, inner, 0, 38, C.cyan, { alignX = 1, style = "Semi-Bold" })
    d.priceText = Theme.text(d.ram, inner - 210, 0, 38, C.redHot, { alignX = 1, style = "Semi-Bold" })
    d.description = Theme.text(panel, gutter, 0, 38, C.white, { wrap = inner })
    d.reason = Theme.text(panel, gutter, 0, 34, C.redHot, { style = "Semi-Bold", wrap = inner })
    d.queue = Theme.text(panel, gutter, 0, 32, C.cyan, { wrap = inner })
    d.hint = Theme.text(panel, gutter, 0, 24, C.grey, { label = true, upper = true, wrap = inner, opacity = 0.85 })
    return d
end

local function build(root, centerX, centerY)
    s.attachment = Theme.canvas(root, centerX - anchorX, centerY - anchorY, canvasWidth, canvasHeight)
    s.attachment:SetRenderTransformPivot(vector(0.5, 0.5))
    s.ring = Theme.canvas(s.attachment, anchorX - cx, anchorY - cy, canvasSize, canvasSize)
    buildHalo(s.ring)
    s.nodes = {}
    for i = 1, slots do s.nodes[i] = buildTile(s.ring) end
    buildTrace(s.ring)
    s.details = buildCard(s.attachment)
    s.pulse = 0
end

-- Vanilla-style memory bar: free cells in cyan, the selected hack's cost pulsing red, spent RAM dark.
local function ramFill(count, total, usable, cost)
    local filled = math.ceil(count * usable / total)
    local remaining = math.ceil(count * math.max(0, usable - cost) / total)
    if filled > 0 and cost > 0 then remaining = math.min(remaining, filled - 1) end
    return filled, remaining
end

local function tintRam(widget, index, filled, remaining, preview)
    if index <= remaining then
        Theme.tint(widget, C.cyan, 1)
    elseif index <= filled then
        Theme.tint(widget, C.redHot, 1)
        preview[#preview + 1] = widget
    else
        Theme.tint(widget, C.redDeep, 0.95)
    end
end

local function updateRam(d, view)
    local available, total, cost = tonumber(view.ram), tonumber(view.maxRam), tonumber(view.cost)
    if (tonumber(view.healthCost) or 0) > 0 and available and cost then cost = math.min(available, cost) end
    if d.available == available and d.total == total and d.price == cost then return d.hasRam end
    d.available, d.total, d.price = available, total, cost
    available = available and math.max(0, math.floor(available))
    total = total and math.floor(total)
    cost = cost and math.max(0, math.floor(cost))
    local hasCells = available and total and total > 0
    d.hasRam = available ~= nil
    d.ram:SetVisible(d.hasRam)
    s.ramArc:SetVisible(hasCells == true)
    d.preview = {}
    if not d.hasRam then return false end
    d.balance:SetText(hasCells and ("%d / %d"):format(math.min(available, total), total) or tostring(available))
    d.priceText:SetText(cost and cost > 0 and ("-%d"):format(cost) or "")
    local inner = detailWidth - 2 * gutter
    local count = hasCells and math.min(total, maxCells) or 0
    local usable = count > 0 and math.min(available, total) or 0
    local filled, remaining = 0, 0
    if count > 0 then
        filled, remaining = ramFill(count, total, usable, cost or 0)
        local arcFilled, arcRemaining = ramFill(maxCells, total, usable, cost or 0)
        for i, segment in ipairs(s.ramSegments) do tintRam(segment, i, arcFilled, arcRemaining, d.preview) end
    end
    local pitch = count > 0 and inner / count or 0
    for i = 1, math.max(count, #d.cells) do
        local cell = d.cells[i]
        if i <= count then
            if not cell then
                cell = Theme.rect(d.ram, 0, 0, 1, 1, C.cyan, 1)
                d.cells[i] = cell
            end
            Theme.place(cell, (i - 1) * pitch, 56)
            cell:SetSize(vector(math.max(2, pitch - math.min(cellGap, pitch * 0.25)), cellHeight))
            tintRam(cell, i, filled, remaining, d.preview)
        end
        if cell then cell:SetVisible(i <= count) end
    end
    return true
end

local function placeDetails(d, geometry)
    local x, y, sx, sy = geometry.x, geometry.y, geometry.scaleX, geometry.scaleY
    local marginX = geometry.width * 0.05
    local top = y + (cy + 12) * sy
    local room = geometry.height * 0.97 - top
    local scale = math.min(0.8, geometry.width * 0.26 / (detailWidth * sx),
        math.min(room, geometry.height * 0.32) / (d.height * sy))
    if scale <= 0 or d.height * sy * scale < 0.055 * geometry.height then
        if d.visible then d.panel:SetVisible(false); d.visible = false end
        return
    end
    local w = detailWidth * sx * scale
    local left = math.max(marginX, math.min(x - w / 2, geometry.width - marginX - w))
    local localX, localY = anchorX + (left - x) / sx, anchorY + (top - y) / sy
    if not d.left or math.abs(localX - d.left) > 0.25 or math.abs(localY - d.top) > 0.25 then
        Theme.place(d.panel, localX, localY)
        d.left, d.top = localX, localY
    end
    if d.scale ~= scale then
        d.panel:SetScale(vector(scale, scale))
        d.scale = scale
    end
    if not d.visible then d.panel:SetVisible(true); d.visible = true end
end

local function statsLine(view)
    local parts = {}
    local cost, health = tonumber(view.cost) or 0, tonumber(view.healthCost) or 0
    if health > 0 then
        local ram = math.min(math.max(0, tonumber(view.ram) or 0), cost)
        parts[#parts + 1] = Locale.text("ramAndHealth"):format(math.floor(ram), math.ceil(health))
    elseif cost > 0 then
        parts[#parts + 1] = Locale.text("cost"):format(math.floor(cost))
    end
    local english = Locale.english()
    local upload = Theme.seconds(view.upload, english)
    local duration = Theme.seconds(view.duration, english)
    local cooldown = Theme.seconds(view.cooldown, english)
    if upload then parts[#parts + 1] = Locale.text("upload") .. upload end
    if duration then parts[#parts + 1] = Locale.text("duration") .. duration end
    if cooldown then parts[#parts + 1] = Locale.text("cooldown") .. cooldown end
    return table.concat(parts, "   ·   ")
end

local function overviewLine(view)
    local parts = {}
    if view.overclockActive then
        local time = Theme.seconds(view.overclockTime, Locale.english())
        parts[#parts + 1] = time and Locale.text("overclockTime"):format(time) or Locale.text("overclock")
    else
        local charge = tonumber(view.overclockCooldown)
        if charge and charge >= 0 and charge < 1 then
            parts[#parts + 1] = Locale.text("overclockCooldown"):format(("%d%%"):format(math.floor(charge * 100 + 0.5)))
        end
    end
    local trace = tonumber(view.traceProgress)
    if view.traceStarts or (tonumber(view.traceRisk) or 0) > 0 then
        parts[#parts + 1] = Locale.text(trace and trace >= 0 and "traceAcceleration" or "traceRisk")
    end
    if trace and trace >= 0 then
        parts[#parts + 1] = Locale.text("traceProgress"):format(math.floor(math.min(trace, 1) * 100 + 0.5))
    end
    return table.concat(parts, "   ·   ")
end

local function queueText(view)
    local queue = view.queue or {}
    local capacity = tonumber(view.queueCapacity) or 0
    if #queue == 0 and capacity <= 0 then return "" end
    local lines = { Locale.text("queue") }
    if capacity > 0 then
        lines[1] = lines[1] .. "  ·  " .. Locale.text("queueSlots"):format(math.floor(view.queueUsed or 0), math.floor(capacity))
    end
    local uploading = Theme.plain(queue[1] or "")
    if uploading ~= "" then
        local progress = tonumber(view.queueProgress)
        local percent = progress and progress >= 0 and ("  %d%%"):format(math.floor(math.min(progress, 1) * 100 + 0.5)) or ""
        lines[#lines + 1] = Locale.text("uploading"):format(uploading) .. percent
    end
    for i = 2, #queue do
        local title = Theme.plain(queue[i])
        if title ~= "" then lines[#lines + 1] = ("%d. %s"):format(i - 1, title) end
    end
    return (#lines > 1 or capacity > 0) and table.concat(lines, "\n") or ""
end

local function updateDetails(view, geometry, elapsed)
    local d = s.details
    local title, description = view.title or "", view.description or ""
    local blocked = view.state == "blocked"
    local reason = blocked and (view.reason or "") or ""
    local category = view.category or ""
    local header = category ~= "" and ("Quickhack  ·  " .. category) or "Quickhack"
    local index = ("%d / %d"):format((view.index or 0) + 1, view.count or 0)
    local stats, overview = statsLine(view), overviewLine(view)
    if overview ~= "" then stats = stats == "" and overview or stats .. "\n" .. overview end
    local queue = queueText(view)
    local hint = view.hint or Locale.text("radialHint")
    local ramLabel = Locale.text("memory")
    if d.currentRamLabel ~= ramLabel then
        d.currentRamLabel = ramLabel
        d.ramLabel:SetText(ramLabel)
    end
    if d.currentHint ~= hint then
        d.currentHint = hint
        d.hint:SetText(hint)
        d.relayout = 3
    end
    local previousRam = d.hasRam
    local hasRam = updateRam(d, view)
    if d.currentTitle ~= title or d.currentDescription ~= description or d.currentReason ~= reason
        or d.currentHeader ~= header or d.currentIndex ~= index or d.currentStats ~= stats
        or d.currentBlocked ~= blocked or d.currentQueue ~= queue then
        d.currentTitle, d.currentDescription, d.currentReason = title, description, reason
        d.currentHeader, d.currentIndex, d.currentStats, d.currentBlocked = header, index, stats, blocked
        d.currentQueue = queue
        d.header:SetText(header)
        d.index:SetText(index)
        d.title:SetText(title)
        Theme.tint(d.title, blocked and C.redDim or C.red)
        Theme.tint(d.edge, blocked and C.redDim or C.red)
        d.stats:SetText(stats)
        d.description:SetText(description)
        d.reason:SetText(reason)
        d.queue:SetText(queue)
        d.title:SetVisible(title ~= "")
        d.stats:SetVisible(stats ~= "")
        d.description:SetVisible(description ~= "")
        d.reason:SetVisible(reason ~= "")
        d.queue:SetVisible(queue ~= "")
        d.relayout = 3
    end
    if previousRam ~= hasRam then d.relayout = 3 end
    if title == "" and description == "" and reason == "" and queue == "" and not hasRam then
        if d.visible then d.panel:SetVisible(false); d.visible = false end
        return
    end
    if d.preview and #d.preview > 0 then
        s.pulse = (s.pulse or 0) + (elapsed or 0)
        local opacity = 0.5 + 0.5 * (0.5 + 0.5 * math.cos(s.pulse * 7))
        for _, cell in ipairs(d.preview) do cell:SetOpacity(opacity) end
    end
    if d.relayout and d.relayout > 0 then
        d.relayout = d.relayout - 1
        local height = 64
        local function stack(node, visible, minimum, gap)
            if not visible then return end
            Theme.place(node, gutter, height)
            height = height + Theme.height(node, minimum) + (gap or 10)
        end
        stack(d.title, title ~= "", 62, 6)
        stack(d.stats, stats ~= "", 34, 18)
        stack(d.ram, hasRam, 0, 0)
        if hasRam then height = height + 92 end
        stack(d.description, description ~= "", 44, 14)
        stack(d.reason, reason ~= "", 40, 14)
        stack(d.queue, queue ~= "", 38, 14)
        stack(d.hint, true, 28, 0)
        d.height = height + 22
        d.panel:SetSize(vector(detailWidth, d.height))
        d.fill:SetSize(vector(detailWidth, d.height))
        d.edge:SetSize(vector(6, d.height))
    end
    if view.radialIdle and not view.loading then
        if d.visible then d.panel:SetVisible(false); d.visible = false end
        return
    end
    placeDetails(d, geometry)
end

local function setIcon(node, row)
    local id = row and row.icon
    local key = id and tostring(id) or false
    if key == node.iconKey then return node.hasIcon end
    node.iconKey, node.hasIcon = key, Theme.icon(node.img, id)
    node.img:SetVisible(node.hasIcon)
    node.fallback:SetVisible(not node.hasIcon)
    return node.hasIcon
end

local function setScale(node, scale)
    node.base:SetScale(vector(scale, scale))
end

local function animateSelection(view, elapsed)
    local first = view.firstRow or Theme.wheelWindow(view.count, view.index)
    local node = not view.radialIdle and s.nodes[view.index + 2 - first] or nil
    if s.focusedNode ~= node or s.focusedIndex ~= view.index or s.focusedTarget ~= view.target then
        if s.focusedNode then setScale(s.focusedNode, 1) end
        s.focusedNode, s.focusedIndex, s.focusedTarget, s.popTime = node, view.index, view.target, 0
        if node then setScale(node, selectedScale) end
        return
    end
    if not node or not s.popTime then return end
    local time = s.popTime + elapsed
    local scale = selectedScale
    if time < riseTime then
        local progress = time / riseTime
        scale = selectedScale + (peakScale - selectedScale) * (1 - (1 - progress) ^ 2)
    elseif time < riseTime + settleTime then
        local progress = (time - riseTime) / settleTime
        scale = selectedScale + (peakScale - selectedScale) * (1 - progress) ^ 2
    end
    setScale(node, scale)
    s.popTime = time < riseTime + settleTime and time or nil
end

local function repaint(view)
    local first, last = Theme.wheelWindow(view.count, view.index)
    if view.loading then last = 0 end
    first = view.firstRow or first
    local showSweep = false
    for i, node in ipairs(s.nodes) do
        node.base:SetVisible(i <= last)
        if i <= last then
            local index = first + i - 1
            local a = Theme.wheelSlotAngle(i, last)
            Theme.place(node.base, cx + slotRadius * math.cos(a) - tile / 2, cy + slotRadius * math.sin(a) - tile / 2)
            local current = not view.radialIdle and index == view.index + 1
            local row = view.rows and view.rows[index]
            local unavailable = (current and view.state == "blocked") or (row and row.state == "blocked")
            local cooldown = row and tonumber(row.cooldown) or 0
            local visible = math.ceil(math.max(0, math.min(1, cooldown)) * cooldownSegments)
            if visible ~= node.visibleCooldown then
                for j, mark in ipairs(node.cooldown) do mark:SetVisible(j <= visible) end
                node.visibleCooldown = visible
            end
            local accent = current and (unavailable and C.redHot or C.cyan) or (unavailable and C.redDim or C.red)
            Theme.tintAll(node.frame, current and accent or (unavailable and C.redDeep or C.redDim), current and 1 or 0.95)
            node.glow:SetOpacity(current and 0.2 or 0)
            Theme.tint(node.glow, accent)
            node.fill:SetOpacity(current and 0.94 or 0.82)
            node.slash:SetVisible(unavailable == true)
            local cost = row and tonumber(row.cost)
            node.badge:SetVisible(cost ~= nil and cost > 0)
            node.cost:SetVisible(cost ~= nil and cost > 0)
            if cost and cost > 0 then
                node.cost:SetText(tostring(math.floor(cost)))
                Theme.tint(node.cost, unavailable and C.redHot or (current and C.cyan or C.yellow))
            end
            local iconColor = current and (unavailable and C.redHot or C.white) or (unavailable and C.grey or C.red)
            local iconOpacity = unavailable and not current and 0.55 or 1
            if setIcon(node, row) then
                Theme.tint(node.img, iconColor, iconOpacity)
            else
                node.fallback:SetText(tostring(index))
                Theme.tint(node.fallback, iconColor, iconOpacity)
            end
            if current then
                s.sweep:SetRotation(math.deg(a + math.pi / 2))
                showSweep = true
            end
        end
    end
    s.sweep:SetVisible(showSweep)
end

local function release()
    if defined(s.entity) then exEntitySpawner.Despawn(s.entity) end
    if defined(s.hud) and defined(s.attachment) then s.hud:RemoveChild(s.attachment) end
    s.id, s.entity, s.component, s.display, s.ring, s.ready, s.shown = nil, nil, nil, nil, nil, nil, nil
    s.hud, s.projected, s.projectionWait = nil, nil, nil
    s.root, s.nodes, s.sweep, s.ramArc, s.ramSegments, s.trace = nil, nil, nil, nil, nil, nil
    s.attachment, s.details = nil, nil
    s.worldScale, s.worldLayout = nil, nil
    s.lastView, s.pendingSince = nil, nil
    s.focusedNode, s.focusedIndex, s.focusedTarget, s.popTime = nil, nil, nil, nil
end

local function paint(view, elapsed, geometry)
    if not s.lastView or view.index ~= s.lastView.index
        or view.count ~= s.lastView.count or view.target ~= s.lastView.target
        or view.state ~= s.lastView.state or view.rows ~= s.lastView.rows
        or view.firstRow ~= s.lastView.firstRow or view.radialIdle ~= s.lastView.radialIdle
        or view.loading ~= s.lastView.loading then
        repaint(view)
        s.lastView = { index = view.index, count = view.count, target = view.target,
            state = view.state, rows = view.rows, firstRow = view.firstRow, radialIdle = view.radialIdle,
            loading = view.loading }
    end
    animateSelection(view, elapsed)
    paintTrace(view, elapsed)
    updateDetails(view, geometry, elapsed)
end

local function projectedPlacement(placement)
    local point = placement.point
    local center = Native.VRWorldMarkerScreenPoint(point)
    if not center or center.w < 0.5 then return nil, "caméra de projection du port indisponible" end
    local hud = s.hud
    if not defined(hud) then
        local layer = Native.VRInkLayer(CName.new("inkHUDLayer"))
        hud = defined(layer) and layer:GetVirtualWindow()
    end
    if not defined(hud) or not hud:IsA(CName.new("inkVirtualWindow")) then
        return nil, "fenêtre principale du HUD introuvable"
    end
    local size = hud:GetSize()
    if not size or size.X <= 1 or size.Y <= 1 then return nil, "dimensions du HUD indisponibles" end
    local function projectOffset(axis)
        return Native.VRWorldMarkerScreenPoint(Vector4.new(point.x + 0.1 * axis[1], point.y + 0.1 * axis[2],
            point.z + 0.1 * axis[3], 1))
    end
    local right, up = projectOffset(placement.right), projectOffset(placement.up)
    if not right or right.w < 0.5 or not up or up.w < 0.5 then
        return nil, "orientation du poignet hors projection"
    end
    local wheelScale = placement.scale or 1
    local scaleX = math.abs(right.x - center.x) * size.X / (0.2 * pixelsPerMetre) * wheelScale
    local scaleY = math.abs(up.y - center.y) * size.Y / (0.2 * pixelsPerMetre) * wheelScale
    if scaleX < 0.01 or scaleY < 0.01 or scaleX > 8 or scaleY > 8 then
        return nil, "échelle projetée du poignet invalide"
    end
    return hud, {
        x = (center.x + 1) * size.X * 0.5, y = (center.y + 1) * size.Y * 0.5,
        width = size.X, height = size.Y, scaleX = scaleX, scaleY = scaleY,
    }
end

local function clearFocus()
    if s.focusedNode then setScale(s.focusedNode, 1) end
    s.focusedNode, s.popTime = nil, nil
end

local function paintProjected(view, placement, elapsed)
    local hud, geometry = projectedPlacement(placement)
    if not hud then return false, geometry end
    if not s.projected then
        if s.id then release() end
        s.hud, s.projected = hud, true
        build(hud, geometry.x, geometry.y)
        s.reportedFallback = nil
        spdlog.info("Anneau au poignet · projection stéréo Ink")
    end
    s.projectionWait = 0
    Theme.place(s.attachment, geometry.x - anchorX, geometry.y - anchorY)
    s.attachment:SetScale(vector(geometry.scaleX, geometry.scaleY))
    Native.VRWorldMarkerAnchor(s.attachment, placement.point)
    s.attachment:SetVisible(true)
    s.shown = true
    paint(view, elapsed, geometry)
    return true
end

local function reportFallback(reason)
    if s.reportedFallback == reason then return end
    s.reportedFallback = reason
    spdlog.info("Anneau au poignet · surface de secours · " .. reason)
end

-- Where the wheel goes: fixed where the radial opened, floating ahead of the player, or on the wrist.
local function placementFor(view)
    if not view or view.count <= 0 then return end
    local placement
    if view.anchorPoint then placement = fixedPlacement(view.anchorPoint)
    elseif view.anchor == "floating" and view.floatingOffset then placement = floatingPlacement(view.floatingOffset)
    else placement = pose(view.hand == 1 and 1 or 0) end
    if placement then placement.scale = view.scale or 1 end
    return placement
end

local function update(view, elapsed)
    local placement = placementFor(view)
    if view and (view.anchor ~= "floating" or view.anchorPoint) then s.floatAnchor = nil end
    s.pendingSince = (s.pendingSince or 0) + elapsed
    if not placement then
        if s.shown then
            if s.projected then s.attachment:SetVisible(false)
            else s.display:Toggle(false) end
            s.shown = false
        end
        clearFocus()
        -- Resolve and retire asynchronous spawns cancelled by a quick scanner close.
        if s.id and not defined(s.entity) then s.entity = Game.FindEntityByID(s.id) end
        s.hiddenFor = (s.hiddenFor or 0) + elapsed
        if s.hiddenFor > 1 and (s.projected or
            (s.id and (defined(s.entity) or s.pendingSince > 4))) then release() end
        return false
    end
    s.hiddenFor = 0
    -- Use the game's final per-eye Ink pass when the port has a current UI camera.
    -- An attached world marker inherits the wrist depth without the scene's color grade.
    local hasProjection = type(Native.VRWorldMarkerScreenPoint) == "function" and type(Native.VRWorldMarkerAnchor) == "function"
    if s.id and s.ready then
        s.projectionRetry = (s.projectionRetry or 0) + elapsed
    end
    if hasProjection and not s.projectionFailed
        and (not s.id or (s.ready and (s.projectionRetry or 0) >= 0.25)) then
        s.projectionRetry = 0
        local ok, shown, reason = pcall(paintProjected, view, placement, elapsed)
        if ok and shown then return true end
        if ok and not s.id then
            if s.shown and s.projected then s.attachment:SetVisible(false); s.shown = false; clearFocus() end
            s.projectionWait = (s.projectionWait or 0) + elapsed
            if s.projectionWait < 0.5 then return false end
            reportFallback(reason or "projection stéréo indisponible")
        elseif not ok then
            s.projectionFailed = true
            spdlog.warning("Projection Ink indisponible · " .. tostring(shown))
        end
        if s.projected then pcall(release) end
    elseif not hasProjection then
        reportFallback("fonctions de projection stéréo introuvables")
    end
    local transform = WorldTransform.new()
    transform:SetPosition(placement.point)
    transform:SetOrientation(placement.orientation)
    if not s.id then
        s.id = exEntitySpawner.Spawn(asset, transform, "")
        s.pendingSince = 0
        return false
    end
    if not defined(s.entity) then s.entity = Game.FindEntityByID(s.id) end
    if not defined(s.entity) then
        if s.pendingSince > 4 then error("apparition de la surface expirée") end
        return false
    end
    if not s.ring then
        s.component = s.entity:FindComponentByName(CName.new("vrp_menu_ui"))
        s.display = s.entity:FindComponentByName(CName.new("display"))
        local root = defined(s.component) and s.component:GetWidget()
        if not defined(root) or not defined(s.display) then
            if s.pendingSince > 4 then error("surface Ink indisponible") end
            return false
        end
        build(root, worldGeometry.x, worldGeometry.y)
        s.root = root
    end
    local scale = placement.scale
    if s.worldScale ~= scale then
        s.worldScale = scale
        s.attachment:SetScale(vector(scale, scale))
        s.worldLayout = {
            x = worldGeometry.x, y = worldGeometry.y, width = worldGeometry.width, height = worldGeometry.height,
            scaleX = scale, scaleY = scale,
        }
    end
    paint(view, elapsed, s.worldLayout)
    pcall(function()
        if s.component.glitchValue ~= 0 then s.component.glitchValue = 0 end
    end)
    Native.VREntitySetWorldTransform(s.entity, transform)
    if not s.ready then
        s.ready = Native.VRMenuSurfaceReady(s.component, s.root)
        if not s.ready then
            if s.pendingSince > 4 then error("texture de la surface non rendue") end
            return false
        end
        spdlog.info("Anneau au poignet · surface Ink prête")
    end
    if not s.shown then s.display:Toggle(true); s.shown = true end
    return s.shown
end

function Wrist.update(view, elapsed)
    if not view then s.floatAnchor = nil end
    if s.disabled then return false end
    if not view and not s.id and not s.projected then
        s.projectionWait = nil
        return false
    end
    local ok, shown = pcall(update, view, elapsed or 0)
    if ok then return shown end
    spdlog.warning("Anneau au poignet indisponible · " .. tostring(shown))
    pcall(release)
    s.disabled = true
    return false
end

-- Intersect the view-space gaze with the same plane and pixel scale used to paint the dial.
function Wrist.gazeOverWheel(gaze, origin, scale)
    if not s.shown then return nil end
    local frame = viewFrame()
    if not frame or not (gaze.y > 0) then return nil end
    local dx, dy, dz = origin[1] - frame.head.x, origin[2] - frame.head.y, origin[3] - frame.head.z
    local function project(axis)
        return dx * axis[1] + dy * axis[2] + dz * axis[3]
    end
    local depth = project(frame.forward)
    if depth <= 0 then return false end
    local distance = depth / gaze.y
    local pixels = pixelsPerMetre / scale
    local x = (distance * gaze.x - project(frame.right)) * pixels
    local y = (project(frame.up) - distance * gaze.z) * pixels
    local margin = 12
    if x * x + y * y <= (cx + margin) ^ 2 then return true end
    local card = s.details
    if not card or not card.visible then return false end
    x, y = x + anchorX, y + anchorY
    return x >= card.left - margin and x <= card.left + detailWidth * card.scale + margin
        and y >= card.top - margin and y <= card.top + card.height * card.scale + margin
end

-- False once the dial has failed for good: the native quickhack list is then the fallback.
function Wrist.healthy()
    return not s.disabled
end

function Wrist.shutdown()
    s.floatAnchor = nil
    if s.id and not defined(s.entity) then s.entity = Game.FindEntityByID(s.id) end
    pcall(release)
end

return Wrist
