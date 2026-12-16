local Native = require("vr_api")
-- The hacks running on a target, above it: the one uploading with its progress, then the queued ones.
-- The game's own indicator (QuickHackMappinController) does not survive the port's world markers, so it is
-- redrawn here with the mod's own widgets, lifted to the target's depth like the scanner dossier. The game's
-- one stays hidden while this one is able to draw (quickhack_icons.reds).
local Theme = require("theme")
local C = Theme.color
local vector, live, place = Theme.vector, Theme.live, Theme.place

local HackIndicator = {}
local state = { cards = {} }

local tileWidth, tileHeight = 80, 88
-- The running hack, then the three places the game gives the queue on its right: centre of the tile from the
-- centre of the first one, and size (quick_hack_mappin.inkwidget). Each tile slides a little under the previous.
local places = { { 0, 1 }, { 68, 0.8 }, { 129, 0.7 }, { 169, 0.6 } }
local rowWidth = tileWidth / 2 + places[#places][1] + tileWidth * places[#places][2] / 2
local refreshEvery = 0.05
-- The next queued upload starts a moment after the previous one lands.
local lingerTime, forgetTime = 0.3, 0.8

local function newTile(root, index)
    local offset, size = places[index][1], places[index][2]
    local node = Theme.canvas(root, offset + tileWidth * (1 - size) / 2, tileHeight * (1 - size) / 2,
        tileWidth, tileHeight)
    node:SetRenderTransformPivot(vector(0, 0))
    node:SetScale(vector(size, size))
    Theme.rect(node, 0, 0, tileWidth, tileHeight, C.panel, 0.78)
    local tile = { node = node, shown = false }
    if index == 1 then tile.bar = Theme.rect(node, 0, tileHeight, tileWidth, 0, C.redHot, 0.5) end
    Theme.frame(node, 0, 0, tileWidth, tileHeight, 12, 3, index == 1 and C.redHot or C.red, index == 1 and 1 or 0.75)
    tile.icon = Theme.attach(node, inkImageWidget.new(), 8, 12, 64, 64)
    Theme.tint(tile.icon, index == 1 and C.white or C.red)
    tile.icon:SetVisible(false)
    node:SetVisible(false)
    return tile
end

local function newCard(hud)
    local root = Theme.canvas(hud, 0, 0, rowWidth, tileHeight)
    root:SetVisible(false)
    root:SetRenderTransformPivot(vector(0, 0))
    local card = { root = root, tiles = {}, idle = 0, age = refreshEvery, time = 0, seen = 0, most = 0 }
    for i = #places, 1, -1 do card.tiles[i] = newTile(root, i) end
    return card
end

local function conceal(card)
    if card.anchored and live(card.root) then Native.VRWorldMarkerAnchor(card.root, Vector4.new(0, 0, 0, 0)) end
    if card.shown and live(card.root) then card.root:SetVisible(false) end
    card.shown, card.anchored = false, false
end

local function remove(card)
    conceal(card)
    if live(card.root) and live(state.hud) then state.hud:RemoveChild(card.root) end
end

local function refresh(card, player, id)
    local hack = player:NetrunnerVRHackState(id)
    local count = math.min(hack and hack[1] or 0, #places)
    if count < 1 then return false end
    for i, tile in ipairs(card.tiles) do
        local shown = i <= count
        if shown then
            local icon = player:NetrunnerVRHackIcon(id, i - 1)
            local key = tostring(icon)
            if tile.key ~= key then
                tile.key = key
                tile.known = Theme.icon(tile.icon, icon)
                tile.icon:SetVisible(tile.known)
            end
        end
        if tile.shown ~= shown then
            tile.shown = shown
            tile.node:SetVisible(shown)
        end
    end
    local bar = card.tiles[1].bar
    local height = math.floor(tileHeight * math.max(0, math.min(1, hack[2] or 0)) + 0.5)
    if card.height ~= height then
        card.height = height
        bar:SetSize(vector(tileWidth, height))
        place(bar, 0, tileHeight - height)
    end
    card.count, card.most = count, math.max(card.most, count)
    return true
end

local function locate(card, player, id, size)
    local point = player:NetrunnerVRHackAnchor(id)
    if not point or point.w < 0.5 then return nil, "position introuvable" end
    local screen = Native.VRWorldMarkerScreenPoint(point)
    if not screen or screen.w < 0.5 or screen.z < 0.35 then return nil, "derrière la tête" end
    if math.abs(screen.x) > 0.92 or math.abs(screen.y) > 0.92 then return nil, "hors du champ de vision" end
    local scale = size.X * 0.030 / tileWidth * math.max(0.7, math.min(1, 8 / screen.z))
    local x = (screen.x + 1) * size.X * 0.5 - tileWidth * scale * 0.5
    local y = (screen.y + 1) * size.Y * 0.5 - tileHeight * scale
    if not card.zoom or math.abs(scale - card.zoom) >= 0.001 then
        card.zoom = scale
        card.root:SetScale(vector(scale, scale))
    end
    if not card.x or math.abs(x - card.x) >= 0.35 or math.abs(y - card.y) >= 0.35 then
        card.x, card.y = x, y
        place(card.root, x, y)
    end
    return point, nil, screen
end

local function report(card)
    spdlog.info(("Indicateur de hack · terminé · visible %.1f s sur %.1f s · %d hack(s) au plus%s"):format(
        card.seen, card.time, card.most, card.seen == 0 and " · " .. (card.reason or "jamais affiché") or ""))
end

local function findHud()
    local hud = state.hud
    if not live(hud) then
        local layer = Native.VRInkLayer(CName.new("inkHUDLayer"))
        hud = live(layer) and layer:GetVirtualWindow()
    end
    if not live(hud) then return end
    local size = hud:GetSize()
    if not size or size.X < 1 or size.Y < 1 then return end
    return hud, size
end

local function supported(player)
    return live(player) and type(player.NetrunnerVRHackTargetCount) == "function"
end

function HackIndicator.update(player, visible, elapsed)
    if not supported(player) then return end
    elapsed = elapsed or 0
    local hud, size
    if type(Native.VRWorldMarkerScreenPoint) == "function" and type(Native.VRWorldMarkerAnchor) == "function"
        and type(Native.VRInkLayer) == "function" then
        hud, size = findHud()
    end
    local count = player:NetrunnerVRHackTargetCount(hud ~= nil)
    if not hud then
        for _, card in pairs(state.cards) do conceal(card) end
        return
    end
    state.hud = hud
    if count == 0 and not next(state.cards) then return end

    local current, finished = {}, {}
    for i = 0, count - 1 do
        local id = player:NetrunnerVRHackTarget(i)
        local key = tostring(id.hash)
        local card = state.cards[key]
        if not card or not live(card.root) or not live(card.root:GetParentWidget()) then
            card = newCard(hud)
            state.cards[key] = card
        end
        current[key] = true
        card.age, card.time = card.age + elapsed, card.time + elapsed
        if card.age >= refreshEvery then
            card.active = refresh(card, player, id)
            card.idle = card.active and 0 or card.idle + card.age
            card.age = 0
        end
        local point, reason, screen
        if not visible then
            reason = "menu ouvert"
        elseif not card.count or card.idle >= lingerTime then
            reason = card.count and card.reason or "aucun envoi en cours"
        else
            point, reason, screen = locate(card, player, id, size)
        end
        card.reason = reason
        if point then
            Native.VRWorldMarkerAnchor(card.root, point)
            card.anchored = true
            card.seen = card.seen + elapsed
            if not card.shown then
                card.shown = true
                card.root:SetVisible(true)
            end
            if not card.reported then
                card.reported = true
                local known = 0
                for _, tile in ipairs(card.tiles) do if tile.shown and tile.known then known = known + 1 end end
                spdlog.info(("Indicateur de hack · affiché · %d hack(s) · %d icône(s) · %.1f m · écran %.2f, %.2f"):format(
                    card.count, known, screen.z, screen.x, screen.y))
            end
        else
            conceal(card)
        end
        if card.idle >= forgetTime then finished[#finished + 1] = { id = id, key = key } end
    end
    for _, entry in ipairs(finished) do
        player:NetrunnerVRForgetHackTarget(entry.id)
        current[entry.key] = nil
    end
    for key, card in pairs(state.cards) do
        if not current[key] then
            report(card)
            remove(card)
            state.cards[key] = nil
        end
    end
end

-- The game's own indicator comes back with this one gone.
function HackIndicator.shutdown(player)
    for _, card in pairs(state.cards) do pcall(remove, card) end
    state = { cards = {} }
    if supported(player) then player:NetrunnerVRHackTargetCount(false) end
end

return HackIndicator
