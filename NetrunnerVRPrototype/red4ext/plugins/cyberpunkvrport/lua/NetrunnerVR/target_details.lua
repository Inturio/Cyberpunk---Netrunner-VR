local Native = require("vr_api")
-- Scanner dossier anchored beside the target, in the world: the vanilla scan results (name,
-- affiliation, threat, NCPD bounty, abilities, resistances...) laid out for the headset.
-- Night City Nemesis keeps its own dossier when it is installed and has the scanned actor.
local Theme = require("theme")
local Locale = require("locale")
local C = Theme.color
local vector, live, place = Theme.vector, Theme.live, Theme.place

local TargetDetails = {}
local state = {}

local width, gutter = 600, 24
local inner = width - 2 * gutter
local attitudes = {
    hostile = C.redHot, neutral = C.yellow, friendly = C.green,
}

local function namedChild(parent, name)
    if not live(parent) then return end
    local child = parent:GetWidgetByPathName(CName.new(name))
    if live(child) and NameToString(child:GetName()) == name then return child end
end

local function readTransform(widget, method, fallback)
    local ok, value = pcall(function() return widget[method](widget) end)
    if ok and value ~= nil then return value end
    return fallback
end

-- Night City Nemesis -----------------------------------------------------------------------------

local function clearNemesisAnchor(dossier)
    if dossier.anchored then
        Native.VRWorldMarkerAnchor(dossier.root, Vector4.new(0, 0, 0, 0))
        dossier.anchored = false
    end
end

local function restoreNemesis()
    local dossier = state.nemesis
    state.nemesis = nil
    if not dossier or not live(dossier.root) then return end
    local root = dossier.root
    clearNemesisAnchor(dossier)
    if dossier.positioned then
        root:SetAnchor(dossier.anchor)
        root:SetAnchorPoint(dossier.point)
        root:SetRenderTransformPivot(dossier.pivot)
        root:SetTranslation(dossier.translation)
        root:SetMargin(dossier.margin)
        root:SetScale(dossier.scale)
    end
    root:SetOpacity(dossier.opacity)
    root:FlagForVisualInvalidation()
end

local function getNemesis(hud, hudHeight, elapsed)
    local current = state.nemesis
    if current and live(current.root) and live(current.root:GetParentWidget()) then
        return current
    end
    if current then
        restoreNemesis()
        state.nemesisLookup = nil
    end
    state.nemesisLookup = (state.nemesisLookup or 0) - (elapsed or 0)
    if state.nemesisLookup > 0 then return end
    state.nemesisLookup = 0.15
    local root = namedChild(namedChild(hud, "NcnHudRoot"), "NcnDossier")
    if not live(root) then return end

    -- Night City Nemesis authors this canvas in the bottom right at its HUD scale.
    local scale = hudHeight > 100 and hudHeight / 1440 or 1.5
    current = {
        root = root,
        anchor = readTransform(root, "GetAnchor", inkEAnchor.BottomRight),
        point = readTransform(root, "GetAnchorPoint", vector(1, 1)),
        pivot = readTransform(root, "GetRenderTransformPivot", vector(1, 1)),
        translation = readTransform(root, "GetTranslation", vector(0, 0)),
        margin = readTransform(root, "GetMargin", inkMargin.new({ right = 32 * scale, bottom = 32 * scale })),
        scale = readTransform(root, "GetScale", vector(scale, scale)),
        opacity = root:GetOpacity(),
    }
    state.nemesis = current
    return current
end

local function hideNemesis(dossier)
    if not dossier then return end
    clearNemesisAnchor(dossier)
    if dossier.root:GetOpacity() ~= 0 then
        dossier.root:SetOpacity(0)
        dossier.root:FlagForVisualInvalidation()
    end
end

local function screenPlacement(size, screen, panelWidth, panelHeight, scale)
    local x, y = (screen.x + 1) * size.X * 0.5, (screen.y + 1) * size.Y * 0.5
    local gap = size.X * 0.026
    local w, h = panelWidth * scale, panelHeight * scale
    local leftOfActor = x + gap + w > size.X * 0.95
    local left = leftOfActor and x - gap - w or x + gap
    local top = math.min(size.Y * 0.96 - h, math.max(size.Y * 0.04, y - h * 0.42))
    return left, top, leftOfActor
end

local function submitLayout(root, saved, x, y, scale)
    if not saved.x or math.abs(x - saved.x) >= 0.35 or math.abs(y - saved.y) >= 0.35 then
        saved.x, saved.y = x, y
        place(root, x, y)
    end
    if not saved.zoom or math.abs(scale - saved.zoom) >= 0.001 then
        saved.zoom = scale
        root:SetScale(vector(scale, scale))
    end
end

local function paintNemesis(dossier, size, screen, point)
    local root = dossier.root
    local dimensions = root:GetSize()
    if not dimensions or dimensions.X <= 0 or dimensions.Y <= 0 then return false end
    local scale = math.min(size.X * 0.115 / dimensions.X, size.Y * 0.24 / dimensions.Y)
        * math.max(0.76, math.min(1, 7 / screen.z))
    local x, y = screenPlacement(size, screen, dimensions.X, dimensions.Y, scale)
    if not dossier.positioned then
        dossier.positioned = true
        root:SetAnchor(inkEAnchor.TopLeft)
        root:SetAnchorPoint(vector(0, 0))
        root:SetRenderTransformPivot(vector(0, 0))
        root:SetTranslation(vector(0, 0))
    end
    submitLayout(root, dossier, x, y, scale)
    Native.VRWorldMarkerAnchor(root, point)
    dossier.anchored = true
    if root:GetOpacity() ~= dossier.opacity then
        root:SetOpacity(dossier.opacity)
        root:FlagForVisualInvalidation()
    end
    if not state.reportedNemesis then
        state.reportedNemesis = true
        spdlog.info("Dossier Night City Nemesis attaché à la cible")
    end
    return true
end

-- Vanilla scanner panel: muted while a VR dossier stands in for it ------------------------------

local function findVanillaDetails()
    local layer = Native.VRInkLayer(CName.new("inkHUDLayer"))
    if not live(layer) or type(layer.GetGameControllers) ~= "function" then return end
    for _, controller in ipairs(layer:GetGameControllers()) do
        if NameToString(controller:GetClassName()) == "scannerDetailsGameController" then
            local root = controller:GetRootWidget()
            if live(root) and live(root:GetParentWidget()) then return root end
        end
    end
end

local function getVanilla(elapsed)
    local saved = state.vanilla
    if saved and live(saved.root) and live(saved.root:GetParentWidget()) then return saved end
    state.vanilla = nil
    state.vanillaLookup = (state.vanillaLookup or 0) - (elapsed or 0)
    if state.vanillaLookup > 0 then return end
    state.vanillaLookup = 0.15
    local root = findVanillaDetails()
    if not live(root) then return end
    saved = { root = root }
    state.vanilla = saved
    return saved
end

local function restoreVanilla(saved)
    saved = saved or state.vanilla
    if saved and saved.opacity then
        if live(saved.root) and saved.root:GetOpacity() == 0 then
            saved.root:SetOpacity(saved.opacity)
            saved.root:FlagForVisualInvalidation()
        end
        saved.opacity = nil
    end
end

local function muteVanilla(saved)
    if saved and live(saved.root) then
        local opacity = saved.root:GetOpacity()
        if opacity > 0 then
            saved.opacity = opacity
            saved.root:SetOpacity(0)
            saved.root:FlagForVisualInvalidation()
        end
    end
end

-- Dossier data -----------------------------------------------------------------------------------

local function split(line)
    local fields, start = {}, 1
    while true do
        local stop = line:find("|", start, true)
        if not stop then
            fields[#fields + 1] = line:sub(start)
            return fields
        end
        fields[#fields + 1] = line:sub(start, stop - 1)
        start = stop + 1
    end
end

local function parse(player, lines)
    local model = { abilities = {}, crimes = {}, resists = {}, vulns = {}, descriptions = {} }
    local function icon(index)
        index = tonumber(index)
        if index then return player:NetrunnerVRDossierIcon(index) end
    end
    for _, line in ipairs(lines or {}) do
        local f = split(tostring(line))
        local kind = f[1]
        if kind == "type" then model.type = f[2]
        elseif kind == "name" then model.name = Theme.plain(f[2])
        elseif kind == "role" then model.role = Theme.plain(f[2])
        elseif kind == "faction" then model.faction = Theme.plain(f[2])
        elseif kind == "rarity" then model.rarity = f[2]
        elseif kind == "threat" then model.threat = tonumber(f[2])
        elseif kind == "attitude" then model.attitude = f[2]
        elseif kind == "health" then model.health, model.healthMax = tonumber(f[2]), tonumber(f[3])
        elseif kind == "bounty" then
            model.bounty = { issuer = Theme.plain(f[2]), money = tonumber(f[3]) or 0, cred = tonumber(f[4]) or 0,
                level = tonumber(f[5]) or 0, access = f[6] == "1" }
        elseif kind == "crime" then model.crimes[#model.crimes + 1] = Theme.plain(f[2])
        elseif kind == "weapon" then model.weapon = Theme.plain(f[2])
        elseif kind == "ability" then model.abilities[#model.abilities + 1] = { name = Theme.plain(f[2]), icon = icon(f[3]) }
        elseif kind == "resist" then model.resists[#model.resists + 1] = { kind = f[2], value = tonumber(f[3]) or 0 }
        elseif kind == "vuln" then
            model.vulns[#model.vulns + 1] = { name = Theme.plain(f[2]), icon = icon(f[3]), active = f[4] == "1" }
        elseif kind == "desc" then model.descriptions[#model.descriptions + 1] = Theme.plain(f[2])
        elseif kind == "status" then model.status = Theme.plain(f[2])
        elseif kind == "maker" then model.maker = { name = Theme.plain(f[2]), icon = icon(f[3]) }
        elseif kind == "years" then model.years = Theme.plain(f[2])
        elseif kind == "power" then model.power = tonumber(f[2])
        elseif kind == "mass" then model.mass = tonumber(f[2])
        elseif kind == "drive" then model.drive = Theme.plain(f[2])
        end
    end
    if not model.name and not model.faction and not model.maker and not model.status
        and #model.descriptions == 0 then return end
    return model
end

local function applyVitals(model, lines)
    for _, line in ipairs(lines or {}) do
        local f = split(tostring(line))
        if f[1] == "attitude" then model.attitude = f[2]
        elseif f[1] == "health" then model.health, model.healthMax = tonumber(f[2]), tonumber(f[3]) end
    end
end

-- Dossier card -----------------------------------------------------------------------------------

local function newCard(hud)
    local root = Theme.canvas(hud, 0, 0, width, 1)
    root:SetVisible(false)
    root:SetRenderTransformPivot(vector(0, 0))
    state.root, state.hud = root, hud
    state.fill = Theme.rect(root, 0, 0, width, 1, C.panel, 0.84)
    state.edge = Theme.rect(root, 0, 0, 4, 1, C.red, 0.95)
    Theme.rect(root, 0, 0, width - 30, 2, C.redDim, 0.9)
    Theme.line(root, width - 30, 0, width, 30, 2, C.redDim, 0.9)
    state.tab = Theme.rect(root, gutter, 40, 128, 3, C.cyan, 0.9)
    state.tabText = Theme.text(root, gutter, 10, 24, C.cyan, { label = true, upper = true })
    state.lock = Theme.text(root, width - gutter - 24, 10, 24, C.yellow, { label = true, upper = true, alignX = 1 })
    state.content = nil
    state.x, state.y, state.zoom, state.height, state.locked = nil, nil, nil, nil, nil
end

local function clearContent()
    if live(state.content) then state.root:RemoveChild(state.content) end
    state.content = Theme.canvas(state.root, 0, 0, width, 1)
    state.rows, state.vitals = {}, nil
end

local function row(node, minimum, gap, x)
    state.rows[#state.rows + 1] = { node = node, minimum = minimum, gap = gap or 6, x = x or gutter }
    return node
end

local function label(text, color)
    local node = Theme.text(state.content, 0, 0, 20, color or C.red, { label = true, upper = true })
    node:SetText(text)
    return row(node, 22, 2)
end

local function value(text, size, color, options)
    options = options or {}
    options.wrap = options.wrap or inner
    local node = Theme.text(state.content, 0, 0, size, color, options)
    node:SetText(text)
    return row(node, size + 4, options.gap or 10)
end

local function pips(parent, x, y, count, filled, color)
    for i = 1, count do
        local pip = Theme.rect(parent, x + (i - 1) * 24 + 4, y + 4, 13, 13, i <= filled and color or C.redDeep,
            i <= filled and 1 or 0.9)
        pip:SetRenderTransformPivot(vector(0.5, 0.5))
        pip:SetRotation(45)
    end
end

local function iconRow(name, id, color)
    local line = Theme.canvas(state.content, 0, 0, inner, 40)
    local image = Theme.attach(line, inkImageWidget.new(), 0, 2, 36, 36)
    local shown = Theme.icon(image, id)
    image:SetVisible(shown)
    if shown then Theme.tint(image, color) end
    local text = Theme.text(line, shown and 48 or 0, 6, 24, color, { upper = true, wrap = inner - 48 })
    text:SetText(name)
    return row(line, 40, 4)
end

local function vitalsRow(model)
    local line = Theme.canvas(state.content, 0, 0, inner, 46)
    local caption = Theme.text(line, 0, 0, 20, C.grey, { label = true, upper = true })
    caption:SetText(Locale.text("health"))
    local track = Theme.rect(line, 0, 30, 360, 8, C.redDeep, 0.95)
    local fill = Theme.rect(line, 0, 30, 360, 8, C.red, 1)
    local amount = Theme.text(line, 372, 20, 24, C.white, { style = "Semi-Bold" })
    local mood = Theme.text(line, inner, 20, 24, C.white, { label = true, upper = true, alignX = 1 })
    state.vitals = { fill = fill, amount = amount, mood = mood, track = track }
    row(line, 46, 10)
end

local function paintVitals(model)
    local v = state.vitals
    if not v then return end
    local key = tostring(model.health) .. "/" .. tostring(model.healthMax) .. "/" .. tostring(model.attitude)
    if v.key == key then return end
    v.key = key
    local ratio = model.health and model.healthMax and model.healthMax > 0 and model.health / model.healthMax or 0
    ratio = math.max(0, math.min(1, ratio))
    v.fill:SetSize(vector(math.max(1, 360 * ratio), 8))
    v.fill:SetVisible(ratio > 0)
    v.amount:SetText(("%d %%"):format(math.floor(ratio * 100 + 0.5)))
    local attitude = attitudes[model.attitude]
    v.mood:SetText(attitude and Locale.text(model.attitude) or "")
    if attitude then Theme.tint(v.mood, attitude) end
end

local function bountyBlock(model)
    local bounty = model.bounty
    label(bounty.issuer ~= "" and Locale.text("database"):format(bounty.issuer) or Locale.text("ncpd"))
    local reward = Theme.canvas(state.content, 0, 0, inner, 44)
    local caption = Theme.text(reward, 0, 0, 20, C.grey, { label = true, upper = true })
    caption:SetText(Locale.text("reward"))
    local money = Theme.text(reward, 0, 16, 30, C.yellow, { style = "Semi-Bold" })
    money:SetText(("€$ %d"):format(bounty.money))
    local cred = Theme.text(reward, 190, 16, 26, C.green, { style = "Semi-Bold" })
    cred:SetText(bounty.cred > 0 and ("SC %d"):format(bounty.cred) or "")
    local category = Theme.text(reward, inner - 130, 0, 20, C.grey, { label = true, upper = true, alignX = 1 })
    category:SetText(Locale.text("category"))
    pips(reward, inner - 120, 18, 5, bounty.level, C.cyan)
    row(reward, 50, 8)
    if #model.crimes > 0 then
        label(Locale.text("wanted"))
        value(table.concat(model.crimes, " ; "), 22, C.cyan, { gap = 12 })
    end
end

-- Two figures side by side, as the vanilla vehicle scan lays out its specifications.
local function specRow(left, right)
    local line = Theme.canvas(state.content, 0, 0, inner, 52)
    for i, entry in ipairs({ left, right }) do
        if entry then
            local x = (i - 1) * inner / 2
            local caption = Theme.text(line, x, 0, 20, C.grey, { label = true, upper = true })
            caption:SetText(entry[1])
            local text = Theme.text(line, x, 20, 28, C.cyan, { style = "Semi-Bold", upper = true, wrap = inner / 2 - 10 })
            text:SetText(entry[2])
        end
    end
    return row(line, 52, 8)
end

local function vehicleBlock(model)
    if model.maker then iconRow(model.maker.name, model.maker.icon, C.cyan) end
    local specs = {}
    if model.years then specs[#specs + 1] = { Locale.text("production"), model.years } end
    if model.power then specs[#specs + 1] = { Locale.text("power"), Locale.text("horsepower"):format(model.power) } end
    if model.mass then specs[#specs + 1] = { Locale.text("mass"), ("%d kg"):format(model.mass) } end
    if model.drive then specs[#specs + 1] = { Locale.text("drivetrain"), model.drive } end
    for i = 1, #specs, 2 do specRow(specs[i], specs[i + 1]) end
end

local function build(model)
    clearContent()
    state.tabText:SetText(Locale.text("data"))
    state.lock:SetText(Locale.text("locked"))
    label(Locale.text(model.type) or Locale.text("npc"))
    value(model.name or "", 40, C.yellow, { style = "Semi-Bold", upper = true, gap = 2 })
    if model.type == "vehicle" then vehicleBlock(model) end
    if model.role then value(model.role, 22, C.grey, { label = true, upper = true, gap = 8 }) end
    local rarity = Locale.text(model.rarity)
    if rarity or model.threat then
        local line = Theme.canvas(state.content, 0, 0, inner, 34)
        local x = 0
        if rarity then
            local boxWidth = 20 + 14 * #rarity
            Theme.rect(line, 0, 2, boxWidth, 28, C.yellow, 1)
            local text = Theme.text(line, boxWidth / 2, 16, 22, C.panel, { label = true, upper = true, alignX = 0.5, alignY = 0.5 })
            text:SetText(rarity)
            x = boxWidth + 18
        end
        if model.threat then
            local caption = Theme.text(line, x, 6, 20, C.grey, { label = true, upper = true })
            caption:SetText(Locale.text("threat"))
            pips(line, x + 92, 4, 5, model.threat, model.threat >= 4 and C.redHot or C.red)
        end
        row(line, 34, 10)
    end
    if model.faction then
        label(Locale.text("affiliation"))
        value(model.faction, 28, C.cyan, { upper = true, gap = 10 })
    end
    if model.health then vitalsRow(model) end
    if model.weapon then
        label(Locale.text("weapon"))
        value(model.weapon, 24, C.white, { upper = true, gap = 10 })
    end
    if model.bounty then bountyBlock(model) end
    if model.status then
        label(Locale.text("status"))
        value(model.status, 26, C.cyan, { upper = true, gap = 10 })
    end
    for _, text in ipairs(model.descriptions) do value(text, 24, C.white, { gap = 10 }) end
    if #model.abilities > 0 then
        label(Locale.text("abilities"))
        for _, ability in ipairs(model.abilities) do iconRow(ability.name, ability.icon, C.cyan) end
        state.rows[#state.rows].gap = 10
    end
    local resists, weaknesses = {}, {}
    for _, entry in ipairs(model.resists) do
        local text = ("%s %d %%"):format(Locale.text(entry.kind) or entry.kind, math.abs(entry.value))
        if entry.value > 0 then resists[#resists + 1] = text else weaknesses[#weaknesses + 1] = text end
    end
    if #resists > 0 then
        label(Locale.text("resistant"))
        value(table.concat(resists, "  ·  "), 24, C.red, { upper = true, gap = 10 })
    end
    if #weaknesses > 0 then
        label(Locale.text("vulnerable"), C.cyan)
        value(table.concat(weaknesses, "  ·  "), 24, C.cyan, { upper = true, gap = 10 })
    end
    if #model.vulns > 0 then
        label(Locale.text("vulnerabilities"))
        for _, entry in ipairs(model.vulns) do
            iconRow(entry.name, entry.icon, entry.active and C.cyan or C.grey)
        end
        state.rows[#state.rows].gap = 10
    end
    state.hint = Theme.text(state.content, 0, 0, 20, C.yellow, { label = true, upper = true, wrap = inner })
    state.hint:SetText(Locale.text("retargetHint"))
    row(state.hint, 24, 0)
    state.relayout = 4
    paintVitals(model)
end

local function layout(locked)
    local y = 56
    for _, entry in ipairs(state.rows) do
        local visible = entry.node ~= state.hint or locked
        entry.node:SetVisible(visible)
        if visible then
            place(entry.node, entry.x, y)
            y = y + Theme.height(entry.node, entry.minimum) + entry.gap
        end
    end
    local height = y + 18
    if state.height ~= height then
        state.height = height
        state.root:SetSize(vector(width, height))
        state.content:SetSize(vector(width, height))
        state.fill:SetSize(vector(width, height))
        state.edge:SetSize(vector(4, height))
    end
    return height
end

local function conceal()
    if state.shown and live(state.root) then state.root:SetVisible(false) end
    if state.anchored and live(state.root) then Native.VRWorldMarkerAnchor(state.root, Vector4.new(0, 0, 0, 0)) end
    state.shown, state.anchored = false, false
end

local function restoreChunks()
    if not state.compiled then return end
    state.compiled = nil
    local player = Game.GetPlayer()
    if live(player) then pcall(function() player:NetrunnerVRRestoreScannerChunks() end) end
end

function TargetDetails.hide()
    conceal()
    restoreNemesis()
    restoreVanilla()
    restoreChunks()
    state.nemesisLookup = nil
    state.vanilla, state.vanillaLookup = nil, nil
    state.target, state.model, state.vitalsAge = nil, nil, nil
end

function TargetDetails.shutdown()
    TargetDetails.hide()
    if live(state.hud) and live(state.root) then state.hud:RemoveChild(state.root) end
    state = {}
end

local function update(targetId, locked, elapsed)
    local hash = targetId and targetId.hash
    if type(Native.VRWorldMarkerScreenPoint) ~= "function" or type(Native.VRWorldMarkerAnchor) ~= "function" then
        TargetDetails.hide()
        return false
    end
    local player = Game.GetPlayer()
    if not live(player) then
        TargetDetails.hide()
        return false
    end
    local hud = state.hud
    if not live(hud) then
        local layer = Native.VRInkLayer(CName.new("inkHUDLayer"))
        hud = live(layer) and layer:GetVirtualWindow()
    end
    if not live(hud) then
        conceal()
        return false
    end
    local size = hud:GetSize()
    if not size or size.X < 1 or size.Y < 1 then
        conceal()
        return false
    end
    state.hud = hud
    local dossier = getNemesis(hud, size.Y, elapsed)
    local vanilla = getVanilla(elapsed)
    if not hash or hash == 0 then
        conceal()
        hideNemesis(dossier)
        muteVanilla(vanilla)
        restoreChunks()
        state.target, state.model = nil, nil
        return false
    end
    local target = tostring(hash)
    local language = Locale.language()
    if state.target ~= target or state.language ~= language then
        state.target, state.vitalsAge, state.language = target, 0, language
        state.model = parse(player, player:NetrunnerVRTargetDossier(targetId, true))
        state.compiled = true
        state.built = nil
    else
        state.vitalsAge = (state.vitalsAge or 0) + (elapsed or 0)
        if state.model and state.vitalsAge >= 0.3 then
            state.vitalsAge = 0
            applyVitals(state.model, player:NetrunnerVRTargetVitals(targetId))
            paintVitals(state.model)
        end
    end
    local scanned = player:NetrunnerVRTargetDetailsScanned(targetId) == true
    local matchedDossier = dossier and scanned
    if not matchedDossier then hideNemesis(dossier) end
    if not state.model then
        -- Nothing readable for this target: show nothing rather than the flat vanilla panel.
        conceal()
        muteVanilla(vanilla)
        return false
    end
    local point = player:NetrunnerVRTargetDetailsAnchor(targetId)
    local screen = point and point.w >= 0.5 and Native.VRWorldMarkerScreenPoint(point)
    if not screen or screen.w < 0.5 or screen.z < 0.35 or math.abs(screen.x) > 0.87 or math.abs(screen.y) > 0.8 then
        -- The actor left the view: keep the native panel hidden rather than flashing it back.
        conceal()
        hideNemesis(dossier)
        muteVanilla(vanilla)
        return true
    end
    muteVanilla(vanilla)
    if matchedDossier and paintNemesis(dossier, size, screen, point) then
        conceal()
        return true
    end
    if not live(state.root) or not live(state.root:GetParentWidget()) then
        newCard(hud)
        state.built = nil
    end
    if state.built ~= state.model then
        build(state.model)
        state.built = state.model
    end
    if state.locked ~= locked or (state.relayout or 0) > 0 then
        state.relayout = math.max(0, (state.relayout or 0) - 1)
        state.locked = locked
        state.lock:SetVisible(locked == true)
        Theme.tint(state.edge, locked and C.yellow or C.red)
        layout(locked)
    end
    local height = state.height or 400
    local scale = math.min(size.X * 0.115 / width, size.Y * 0.26 / height)
        * math.max(0.75, math.min(1, 6 / screen.z))
    local x, y = screenPlacement(size, screen, width, height, scale)
    submitLayout(state.root, state, x, y, scale)
    Native.VRWorldMarkerAnchor(state.root, point)
    state.anchored = true
    if not state.shown then
        state.root:SetVisible(true)
        if not state.reported then
            state.reported = true
            spdlog.info("Dossier scanner VR attaché à la cible")
        end
    end
    state.shown = true
    return true
end

function TargetDetails.update(targetId, locked, elapsed)
    local ok, managed = pcall(update, targetId, locked == true, elapsed)
    if not ok then
        pcall(TargetDetails.hide)
        local message = tostring(managed)
        if state.error ~= message then
            state.error = message
            spdlog.info("Dossier cible indisponible · " .. message)
        end
        return false
    end
    state.error = nil
    return managed
end

return TargetDetails
