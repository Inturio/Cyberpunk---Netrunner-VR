local Native = require("vr_api")
local Reticle = require("reticle")
local settings = require("settings")
local Theme = require("theme")
local Wrist = require("wrist")

local Wheel = {}
local panel = Reticle.new()
local controllerClass = "QuickhacksListGameController"
local wheelSlots = Theme.wheelSlots
local pageSize = wheelSlots - 2
local reach = 0.7
local installed, menu, radial, rendering
local systemName

local function key(id)
    if not id or not id.hash then return nil end
    local value = tostring(id.hash)
    if not value:match("^0U*L*$") then return value end
end

local function objectKey(object)
    if Theme.live(object) then return key(object:GetEntityID()) end
end

local function capture(controller, target, entries, selected)
    local targetKey = objectKey(target)
    if not targetKey or type(entries) ~= "table" or #entries == 0 then return end
    -- The complete list is in the callback even if Personal Link only renders a sliding window.
    -- Use its already prepared icons/descriptions when CET exposes the underlying data.
    local ok, nativeRows = pcall(function() return controller.m_plAll end)
    nativeRows = ok and type(nativeRows) == "table" and nativeRows or {}
    local rows = {}
    for i, entry in ipairs(entries) do
        if not Theme.live(entry) or type(entry.label) ~= "string" then return end
        local native = nativeRows[i]
        local read, description, reason, icon = pcall(function()
            if Theme.live(native) then return native.m_description, native.m_inactiveReason, native.m_icon end
        end)
        rows[i] = {
            entry = entry,
            label = entry.label,
            description = Theme.plain(read and type(description) == "string" and description or entry.note),
            reason = Theme.plain(reason),
            icon = icon,
            state = entry.enabled == true and "ready" or "blocked",
        }
    end
    return { controller = controller, target = targetKey, rows = rows, selected = tonumber(selected) or 0 }
end

local function hideRenderer()
    panel:hide()
    if rendering then Wrist.update(nil, 0) end
    rendering = false
end

function Wheel.hide()
    hideRenderer()
    radial = nil
end

function Wheel.install()
    if installed then return true end
    if type(ObserveAfter) ~= "function" then return false end
    local ok, result = pcall(ObserveAfter, controllerClass, "PL_Show", function(controller, target, entries, selected)
        local captured, nextMenu = pcall(capture, controller, target, entries, selected)
        menu = captured and nextMenu or nil
    end)
    if not ok or result == false then return false end
    pcall(ObserveAfter, controllerClass, "PL_Hide", function()
        menu = nil
        pcall(Wheel.hide)
    end)
    installed = true
    return true
end

local function linkedSystem(player, target)
    local container = Game.GetScriptableSystemsContainer()
    if not Theme.live(container) then return end
    systemName = systemName or CName.new("PersonalLinkSystem")
    local system = container:Get(systemName)
    if Theme.live(system) and tonumber(system:State()) == 3 and objectKey(system:GetPlayer()) == objectKey(player)
        and objectKey(system:LinkedTarget()) == target then
        return system
    end
end

local function rebuild(state, page)
    local rows = state.menu.rows
    local pages = #rows > wheelSlots and math.ceil(#rows / pageSize) or 1
    state.page = math.max(1, math.min(pages, page))
    state.rows = {}
    if pages == 1 then
        state.rows = rows
    else
        local first = (state.page - 1) * pageSize + 1
        for i = first, math.min(first + pageSize - 1, #rows) do
            state.rows[#state.rows + 1] = rows[i]
        end
        local pageLabel = ("%d / %d"):format(state.page, pages)
        state.rows[#state.rows + 1] = {
            label = "‹ " .. pageLabel, page = state.page - 1, state = state.page > 1 and "ready" or "blocked",
        }
        state.rows[#state.rows + 1] = {
            label = pageLabel .. " ›", page = state.page + 1, state = state.page < pages and "ready" or "blocked",
        }
    end
    state.row, state.shown, state.armed = nil, false, false
    state.count = #state.rows
end

local function pulse(event, hand)
    if type(Native.VRHapticEvent) == "function" then pcall(Native.VRHapticEvent, event, hand + 1) end
end

local function update(player, targetId, hand, pressed, elapsed, originFor, rowFor)
    local target = key(targetId)
    if not target or not menu or menu.target ~= target or not Theme.live(player)
        or not Theme.live(menu.controller) or not menu.controller:PL_Visible() then
        Wheel.hide()
        return false
    end
    local system = linkedSystem(player, target)
    if not system or not Wrist.healthy() then
        Wheel.hide()
        return false
    end
    local tracked = Native.VRHandRawWorld(hand)
    if not tracked or tracked.w < 0.5 then
        Wheel.hide()
        return false
    end
    if not radial or radial.hand ~= hand or radial.target ~= target then
        radial = { first = 1, floating = true, hand = hand, target = target }
    end
    local state, current = radial, menu
    local body = player:GetWorldPosition()
    if not body then
        Wheel.hide()
        return false
    end
    if state.closed and not pressed then return false end
    if not state.origin or state.closed then
        state.origin, state.body = originFor(), body
        if not state.origin then return false end
        if state.closed then pressed = false end
        state.closed = nil
    end
    if state.menu ~= current then
        state.menu = current
        rebuild(state, math.floor(current.selected / pageSize) + 1)
        pressed = false
    end
    local origin, previous = state.origin, state.body
    origin[1], origin[2], origin[3] = origin[1] + body.x - previous.x, origin[2] + body.y - previous.y,
        origin[3] + body.z - previous.z
    state.body = body
    local row, distance, pointer = rowFor(state)
    local center = distance and distance < settings.radialDeadZone * reach
    if pressed and center and state.visible then
        hideRenderer()
        state.closed, state.armed, state.row, state.shown, state.visible = true, false, nil, false, false
        pulse(22, hand)
        return false
    end
    if not distance then
        state.armed, row = false, nil
    elseif not state.armed then
        state.armed, row = center == true, nil
    elseif center then
        row = nil
    elseif distance < settings.radialSelect * reach then
        row = state.row
    end
    local same = row ~= nil and row == state.row and state.shown
    if row ~= nil and row ~= state.row then pulse(20, hand) end
    state.row = row
    local selected = row and state.rows[row + 1]
    rendering = true
    local shown = Wrist.update({
        target = target, index = row or 0, count = state.count, rows = state.rows, active = true,
        hand = hand, scale = (settings.wheelScale or 1) * reach, anchorPoint = origin, firstRow = 1,
        radialPointer = state.armed and pointer or nil, radialIdle = selected == nil, category = "Personal Link",
        title = selected and selected.label, description = selected and selected.description,
        state = selected and selected.state, reason = selected and selected.reason,
    }, elapsed)
    state.shown = shown and selected ~= nil
    state.visible = shown == true
    if not shown then
        panel:hide()
        return false
    end
    if not panel:update(current.controller, true) then
        Wheel.hide()
        return false
    end
    if pressed and same and selected and menu == current then
        if selected.state ~= "ready" then pulse(10, hand)
        elseif selected.page then
            rebuild(state, selected.page)
        elseif settings.uploadOnPress and Theme.live(selected.entry) and selected.entry.enabled == true then
            state.row, state.shown, state.armed = nil, false, false
            system:SelectNativeEntry(selected.entry)
            system:Run(selected.entry)
        end
    end
    return true
end

function Wheel.update(player, targetId, hand, pressed, elapsed, originFor, rowFor)
    if not installed then return false end
    local ok, shown = pcall(update, player, targetId, hand, pressed, elapsed or 0, originFor, rowFor)
    if not ok then
        pcall(Wheel.hide)
        menu = nil
        spdlog.warning("Roue Personal Link indisponible · " .. tostring(shown))
        return false
    end
    return shown
end

return Wheel
