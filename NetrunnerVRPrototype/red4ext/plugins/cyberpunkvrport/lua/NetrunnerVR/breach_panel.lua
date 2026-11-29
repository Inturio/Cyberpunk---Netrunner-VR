-- Ink coordinates for the 1.00 x 0.50 m world surface and its physical hit testing.
local Theme = require("theme")
local Locale = require("locale")
local C = Theme.color

local Panel = {
    width = 3200, height = 1600, scale = 0.70,
    minScale = 0.55, maxScale = 0.90,
    gridX = 620, gridY = 292, gridSize = 1134,
    exitX = 2130, exitY = 1220, exitWidth = 450, exitHeight = 170,
    sliderX = 2840,
}
local sliderX, sliderTop, sliderBottom = Panel.sliderX, 645, 1055

local backplate = { 0.035, 0.012, 0.021 }
local redWash = { 0.23, 0.028, 0.047 }
local codeRed = { 1.0, 0.72, 0.69 }
local mutedRed = { 0.78, 0.43, 0.43 }
local controls = {
    { kind = "move", x = 518, y = 800, w = 64, h = 245, axis = "x", side = -1 },
    { kind = "move", x = 2682, y = 800, w = 64, h = 245, axis = "x", side = 1 },
    { kind = "move", x = 1600, y = 47, w = 270, h = 64, axis = "y", vertical = 1 },
    { kind = "move", x = 1600, y = 1544, w = 270, h = 64, axis = "y", vertical = -1 },
    { kind = "resize", x = 518, y = 107, w = 138, h = 138, side = -1, vertical = 1 },
    { kind = "resize", x = 2682, y = 107, w = 138, h = 138, side = 1, vertical = 1 },
    { kind = "resize", x = 518, y = 1488, w = 138, h = 138, side = -1, vertical = -1 },
    { kind = "resize", x = 2682, y = 1488, w = 138, h = 138, side = 1, vertical = -1 },
}
local slider = { kind = "opacity", x = sliderX, y = (sliderTop + sliderBottom) / 2, w = 104, h = 484 }
local contentRight, contentWidth = 1885, 695
local timerWidth = 1960
local introTime, contactTime, resultTime = 0.58, 0.28, 0.65

local function text(parent, x, y, size, color, value, options)
    local widget = Theme.text(parent, x, y, size, color, options)
    if value then widget:SetText(value) end
    return widget
end

local function cellPosition(ui, index)
    local column = (index - 1) % ui.dimension
    local row = math.floor((index - 1) / ui.dimension)
    return Panel.gridX + column * ui.pitch, Panel.gridY + row * ui.pitch
end

local function frame(parent)
    local panel = Theme.canvas(parent, 0, 0, Panel.width, Panel.height)
    panel:SetRenderTransformPivot(Theme.vector(0.5, 0.5))
    panel:SetScale(Theme.vector(Panel.scale, Panel.scale))
    -- A local backing behind the data keeps both the grid and rewards readable over bright screens.
    local background = Theme.rect(panel, 554, 96, 2092, 1408, backplate, 0.98)
    Theme.rect(panel, 554, 96, 2092, 146, redWash, 0.84)
    Theme.frame(panel, 554, 96, 2092, 1408, 36, 4, C.red, 0.86)
    Theme.rect(panel, 620, 96, 250, 8, C.redHot, 1)
    Theme.rect(panel, 2360, 1497, 220, 7, C.redHot, 0.78)
    text(panel, 620, 127, 73, codeRed, Locale.text("breachTitle"), { style = "Semi-Bold" })
    return panel, background
end

function Panel.loading(parent, opacity)
    local panel, background = frame(parent)
    background:SetOpacity(opacity * 0.098)
    text(panel, 1600, 752, 76, codeRed, Locale.text("breachConnecting"), { alignX = 0.5 })
    return panel
end

local function drawControl(panel, control)
    local x, y = control.x, control.y
    if control.kind == "move" then
        local vertical = control.axis == "x"
        local w, h = vertical and 39 or 158, vertical and 158 or 39
        Theme.rect(panel, x - w / 2, y - h / 2, w, h, backplate, 0.92)
        local strokes = Theme.frame(panel, x - w / 2, y - h / 2, w, h, 11, 2.5, C.red, 0.76)
        for offset = -34, 34, 34 do
            local cx, cy = x + (vertical and 0 or offset), y + (vertical and offset or 0)
            strokes[#strokes + 1] = Theme.line(panel, cx - 9, cy + 6, cx + 9, cy - 6, 3, C.red, 0.76)
        end
        return strokes
    end
    local sx, sy = -control.side, control.vertical
    x, y = x - 22 * sx, y - 22 * sy
    return {
        Theme.line(panel, x + 64 * sx, y, x + 17 * sx, y, 4, C.red, 0.76),
        Theme.line(panel, x + 17 * sx, y, x, y + 17 * sy, 4, C.red, 0.76),
        Theme.line(panel, x, y + 17 * sy, x, y + 64 * sy, 4, C.red, 0.76),
        Theme.line(panel, x + 16 * sx, y + 37 * sy, x + 37 * sx, y + 16 * sy, 3, C.red, 0.76),
    }
end

function Panel.build(parent, dimension)
    local panel, background = frame(parent)
    local ui = {
        panel = panel, background = background, dimension = dimension, pitch = Panel.gridSize / dimension,
        cells = {}, programs = {}, handles = {},
    }
    ui.timerText = text(panel, 2580, 132, 64, codeRed, nil, { alignX = 1 })
    ui.attemptText = text(panel, 2580, 251, 32, codeRed, nil, { alignX = 1 })
    ui.networkText = text(panel, 620, 249, 32, codeRed, nil)
    Theme.rect(panel, 620, 230, timerWidth, 8, C.redDeep, 0.86)
    ui.timerBar = Theme.rect(panel, 620, 230, timerWidth, 8, C.redHot, 1)
    ui.resultBar = Theme.rect(panel, 620, 1432, timerWidth, 4, C.green, 0)
    ui.resultBar:SetVisible(false)

    -- The scan crosses the board once on opening and stays behind its labels.
    ui.scan = Theme.canvas(panel, 620, 267, timerWidth, 24)
    Theme.rect(ui.scan, 0, 0, timerWidth, 20, C.redHot, 0.14)
    Theme.rect(ui.scan, 0, 18, timerWidth, 3, C.redHot, 0.85)
    ui.scan:SetVisible(false)
    ui.introAge = 0

    local pitch = ui.pitch
    for index = 1, dimension * dimension do
        local x, y = cellPosition(ui, index)
        ui.cells[index] = {
            base = Theme.rect(panel, x + 4, y + 4, pitch - 8, pitch - 8, C.redDeep, 0.45),
            glyph = text(panel, x + pitch / 2, y + pitch / 2, math.min(98, pitch * 0.53), codeRed, nil,
                { alignX = 0.5, alignY = 0.5, style = "Semi-Bold" }),
        }
        local trap = Theme.rect(panel, x + pitch - 23, y + 10, 11, 11, C.yellow, 1)
        trap:SetVisible(false)
        ui.cells[index].trap = trap
    end
    ui.focus = Theme.canvas(panel, 0, 0, pitch, pitch)
    Theme.frame(ui.focus, 0, 0, pitch - 12, pitch - 12, 13, 5, C.cyan, 0.9)
    ui.focus:SetVisible(false)
    ui.contact = Theme.canvas(panel, 0, 0, pitch, pitch)
    Theme.rect(ui.contact, 6, 6, pitch - 12, pitch - 12, C.cyan, 0.23)
    Theme.frame(ui.contact, 6, 6, pitch - 12, pitch - 12, 13, 4, C.cyan, 0.95)
    ui.contact:SetVisible(false)

    Theme.rect(panel, 1825, 292, 4, 1134, C.red, 0.42)
    text(panel, contentRight, 302, 49, codeRed, Locale.text("breachBuffer"), { label = true })
    ui.buffer = text(panel, contentRight, 379, 53, C.cyan, nil, { wrap = contentWidth })
    Theme.rect(panel, contentRight, 489, contentWidth, 3, C.red, 0.48)
    text(panel, contentRight, 514, 48, codeRed, Locale.text("breachSequences"), { label = true })
    ui.status = text(panel, 620, 1440, 35, codeRed, Locale.text("breachTouchHint"), { label = true })
    text(panel, contentRight, 1128, 32, codeRed, Locale.text("breachAlternate"), { wrap = contentWidth })
    text(panel, contentRight, 1172, 32, codeRed, Locale.text("breachMatch"), { wrap = contentWidth })

    ui.exit = Theme.canvas(panel, Panel.exitX, Panel.exitY, Panel.exitWidth, Panel.exitHeight)
    Theme.rect(ui.exit, 0, 0, Panel.exitWidth, Panel.exitHeight, C.redDim, 0.9)
    Theme.frame(ui.exit, 0, 0, Panel.exitWidth, Panel.exitHeight, 12, 4, C.red, 1)
    ui.exitLabel = text(ui.exit, Panel.exitWidth / 2, Panel.exitHeight / 2, 58, C.white,
        Locale.text("breachClose"), { alignX = 0.5, alignY = 0.5 })

    ui.touchPoint = Theme.rect(panel, 0, 0, 22, 22, C.cyan, 1)
    ui.touchPoint:SetRenderTransformPivot(Theme.vector(0.5, 0.5))
    ui.touchPoint:SetRotation(45)
    ui.touchPoint:SetVisible(false)
    for _, control in ipairs(controls) do
        local visual = Theme.canvas(panel, 0, 0, Panel.width, Panel.height)
        ui.handles[control] = { visual = visual, strokes = drawControl(visual, control), alpha = 0 }
        visual:SetVisible(false)
    end
    text(panel, sliderX, 546, 31, codeRed, Locale.text("breachOpacity"), { alignX = 0.5 })
    Theme.rect(panel, sliderX - 48, 612, 96, 475, backplate, 0.93)
    ui.handles[slider] = { strokes = Theme.frame(panel, sliderX - 48, 612, 96, 475, 18, 3, C.red, 0.76) }
    Theme.rect(panel, sliderX - 3, sliderTop, 6, sliderBottom - sliderTop, C.redDim, 1)
    for notch = 0, 10 do
        local y = sliderTop + (sliderBottom - sliderTop) * notch / 10
        Theme.rect(panel, sliderX + 20, y - 1, notch % 5 == 0 and 16 or 8, 3, mutedRed, 0.8)
    end
    ui.sliderFill = Theme.rect(panel, sliderX - 3, sliderTop, 6, sliderBottom - sliderTop, C.redHot, 1)
    ui.sliderKnob = Theme.canvas(panel, sliderX - 23, sliderTop - 13, 46, 26)
    Theme.rect(ui.sliderKnob, 1, 1, 44, 24, backplate, 1)
    Theme.frame(ui.sliderKnob, 0, 0, 46, 26, 7, 3, C.cyan, 1)
    Theme.rect(ui.sliderKnob, 14, 11, 18, 4, C.cyan, 1)
    ui.opacityText = text(panel, sliderX, 1107, 33, codeRed, nil, { alignX = 0.5 })
    text(panel, 620, 1472, 25, codeRed, Locale.text("breachGripHint"), { wrap = 1700 })
    return ui
end

function Panel.control(tip)
    if not tip or tip.z < -0.035 or tip.z > 0.065 then return end
    local x, y = tip.x * Panel.width, tip.y * Panel.height
    if math.abs(x - slider.x) <= slider.w / 2 and math.abs(y - slider.y) <= slider.h / 2 then return slider end
    for _, control in ipairs(controls) do
        if math.abs(x - control.x) <= control.w / 2 + 20 and math.abs(y - control.y) <= control.h / 2 + 20 then
            return control
        end
    end
end

local function overSlider(sample)
    return sample.x * Panel.width >= slider.x - slider.w / 2 - 28
        and math.abs(sample.y * Panel.height - slider.y) <= slider.h / 2 + 24
end

function Panel.grabPoint(control, sample)
    local x = math.max(control.x - control.w / 2, math.min(control.x + control.w / 2, sample.x * Panel.width))
    local y = math.max(control.y - control.h / 2, math.min(control.y + control.h / 2, sample.y * Panel.height))
    return x / Panel.width, y / Panel.height
end

-- A controller squeeze is aimed with either the fingertip or the visible palm.
-- Leave the slider lane and the board interior to direct index touches.
function Panel.gripAt(tip, palm, scale)
    if tip and tip.z >= -0.035 and tip.z <= 0.065 then
        local x, y = tip.x * Panel.width, tip.y * Panel.height
        if overSlider(tip) or (x >= 554 and x <= 2646 and y >= 96 and y <= 1504) then
            return nil, nil, true
        end
    end
    local best, contact, bestDistance
    local function consider(sample, radius, bias)
        if not sample or sample.z < -0.045 or sample.z > 0.12 or overSlider(sample) then return end
        for _, control in ipairs(controls) do
            local x, y = Panel.grabPoint(control, sample)
            local dx = (sample.x - x) * scale
            local dy = (sample.y - y) * scale * 0.5
            local inward = math.max(control.side and -dx * control.side or 0,
                control.vertical and dy * control.vertical or 0)
            local dz = math.max(0, sample.z - 0.05, -sample.z)
            local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
            if inward <= 0.023 and distance <= radius
                    and (not bestDistance or distance + bias < bestDistance) then
                best, contact, bestDistance = control, sample, distance + bias
            end
        end
    end
    consider(tip, 0.049, 0)
    consider(palm, 0.063, 0.012)
    return best, contact
end

function Panel.highlight(ui, hovered, held)
    local control = held or hovered
    if control == ui.highlighted and (held ~= nil) == ui.handleHeld then return end
    if ui.highlighted then Theme.tintAll(ui.handles[ui.highlighted].strokes, C.red, 0.76) end
    if control then Theme.tintAll(ui.handles[control].strokes, held and C.white or C.cyan, 1) end
    ui.highlighted, ui.handleHeld = control, held ~= nil
end

local function proximity(control, sample, scale)
    if not sample or math.abs(sample.z) >= 0.14 then return 0 end
    local x = math.max(0, math.abs(sample.x * Panel.width - control.x) - control.w * 0.35) * scale / Panel.width
    local y = math.max(0, math.abs(sample.y * Panel.height - control.y) - control.h * 0.35) * scale * 0.5 / Panel.height
    local distance = math.sqrt(x * x + y * y + sample.z * sample.z)
    local near = math.max(0, math.min(1, (0.14 - distance) / 0.105))
    return near * near * (3 - 2 * near)
end

function Panel.reveal(ui, tips, hands, scale, elapsed)
    local left, right = hands[1], hands[2]
    for _, control in ipairs(controls) do
        local handle = ui.handles[control]
        local target = ui.highlighted == control and 1 or math.max(
            proximity(control, tips[1], scale), proximity(control, left and left.palm, scale),
            proximity(control, tips[2], scale), proximity(control, right and right.palm, scale))
        local nextAlpha = handle.alpha + (target - handle.alpha) *
            (1 - math.exp(-elapsed * (target > handle.alpha and 14 or 10)))
        if math.abs(nextAlpha - target) < 0.012 then nextAlpha = target end
        if nextAlpha ~= handle.alpha then
            local visible = nextAlpha > 0.015
            if visible ~= (handle.alpha > 0.015) then handle.visual:SetVisible(visible) end
            if visible then handle.visual:SetOpacity(nextAlpha) end
            handle.alpha = nextAlpha
        end
    end
end

function Panel.opacityAt(tip)
    return math.max(0, math.min(10, math.floor(10 * (sliderBottom - tip.y * Panel.height) / (sliderBottom - sliderTop) + 0.5)))
end

function Panel.appearance(ui, scale, opacity)
    if ui.scale ~= scale then
        ui.panel:SetScale(Theme.vector(scale, scale))
        ui.scale = scale
    end
    if ui.opacity ~= opacity then
        ui.background:SetOpacity(opacity * 0.098)
        local height = (sliderBottom - sliderTop) * opacity / 10
        Theme.place(ui.sliderKnob, sliderX - 23, sliderBottom - height - 13)
        Theme.place(ui.sliderFill, sliderX - 3, sliderBottom - height)
        ui.sliderFill:SetSize(Theme.vector(6, math.max(1, height)))
        ui.sliderFill:SetVisible(opacity > 0)
        ui.opacityText:SetText(("%d %%"):format(opacity * 10))
        ui.opacity = opacity
    end
end

local function paintPrograms(ui, programs, capacity)
    local count = #programs
    local pitch = math.min(178, 530 / math.max(1, count))
    local completed = 0
    for index, program in ipairs(programs) do
        local row = ui.programs[index]
        if not row then
            row = {
                title = text(ui.panel, contentRight, 0, 42, codeRed),
                codes = {},
                reward = text(ui.panel, contentRight, 0, 31, codeRed, nil, { wrap = contentWidth }),
            }
            ui.programs[index] = row
        end
        local status, title, sequence, reward, marks, offset =
            program:match("^([+!-])\n([^\n]*)\n([^\n]*)\n([^\n]*)\n([01]+)\n(%-?%d+)$")
        if not status then
            status, title, sequence, reward, marks = program:match("^([+!-])\n([^\n]*)\n([^\n]*)\n([^\n]*)\n([01]+)$")
        end
        if not status then status, title, sequence, reward = program:match("^([+!-])\n([^\n]*)\n([^\n]*)\n(.*)$") end
        local done = status == "+"
        if done then completed = completed + 1 end
        if not row.value or row.status ~= status then
            Theme.tint(row.title, done and C.green or status == "!" and mutedRed or codeRed)
            row.status = status
        end
        if row.value ~= program or ui.programCount ~= count or ui.programCapacity ~= capacity then
            local top = 578 + (index - 1) * pitch
            sequence = sequence or program
            local hasTitle = title and title ~= ""
            if hasTitle then
                row.title:SetText(title)
                row.title:SetFontSize(math.floor(math.min(43, pitch * 0.29, contentWidth * 1.7 / math.max(1, #title))))
                Theme.place(row.title, contentRight, top)
            end
            local codes = {}
            for code in sequence:gmatch("%S+") do codes[#codes + 1] = code end
            offset = tonumber(offset) or 0
            offset = offset == -1 and (row.offset or 0) or math.max(0, math.min(capacity, offset))
            local slotWidth = 2 * 0.62 + 0.8
            local slots = math.max(1, capacity, offset + #codes)
            local font = math.floor(math.min(50, pitch * 0.27, contentWidth / (slotWidth * slots)))
            local x, y = contentRight + offset * slotWidth * font, top + (hasTitle and pitch * 0.28 or 0)
            row.nextCode = nil
            for position, code in ipairs(codes) do
                local glyph = row.codes[position] or text(ui.panel, x, y, font, C.cyan, nil, { style = "Semi-Bold" })
                row.codes[position] = glyph
                Theme.place(glyph, x, y)
                glyph:SetFontSize(font)
                glyph:SetText(code)
                glyph:SetVisible(true)
                local matched = done or marks and marks:sub(position, position) == "1"
                Theme.tint(glyph, matched and C.green or status == "!" and mutedRed or C.cyan)
                if not matched and status == "-" and not row.nextCode then row.nextCode = { glyph = glyph, code = code } end
                x = x + (#code * 0.62 + 0.8) * font
            end
            for position = #codes + 1, #row.codes do row.codes[position]:SetVisible(false) end
            row.reward:SetText(reward or "")
            row.reward:SetFontSize(math.floor(math.min(32, pitch * 0.19, contentWidth * 3.4 / math.max(1, #(reward or "")))))
            Theme.place(row.reward, contentRight, top + pitch * 0.59)
            row.title:SetVisible(hasTitle == true)
            row.reward:SetVisible(reward ~= nil and reward ~= "")
            row.offset = offset
            row.value = program
        end
    end
    for index = count + 1, ui.programCount or 0 do
        ui.programs[index].title:SetVisible(false)
        for _, glyph in ipairs(ui.programs[index].codes) do glyph:SetVisible(false) end
        ui.programs[index].reward:SetVisible(false)
        ui.programs[index].value, ui.programs[index].offset = nil, nil
    end
    ui.programCount, ui.programCapacity, ui.completed = count, capacity, completed
end

function Panel.paint(ui, view)
    for index, cell in ipairs(ui.cells) do
        local glyph, playable = view.cells[index], view.playable[index] == true
        if cell.value ~= glyph then
            cell.glyph:SetText(glyph)
            cell.value = glyph
        end
        if cell.playable ~= playable then
            Theme.tint(cell.base, playable and C.redDim or C.redDeep, playable and 0.66 or 0.44)
            Theme.tint(cell.glyph, playable and codeRed or mutedRed, playable and 1 or 0.78)
            cell.playable = playable
        end
        local trap = view.traps and view.traps[index] == true or false
        if cell.hasTrap ~= trap then cell.trap:SetVisible(trap); cell.hasTrap = trap end
    end

    local filled = {}
    for index = 1, math.min(24, math.max(#view.buffer, tonumber(view.capacity) or 0)) do
        local code = view.buffer[index]
        filled[index] = code and code ~= "" and code or "·"
    end
    local buffer = table.concat(filled, "   ")
    if buffer ~= ui.bufferText then
        ui.buffer:SetText(buffer)
        ui.bufferText = buffer
    end

    local fraction = math.max(0, math.min(1, tonumber(view.timer) or 1))
    local timerText = view.timerText
    if view.timerOff then timerText, fraction = Locale.text("breachNoTimer"), 1
    elseif not timerText or timerText == "" then
        timerText = view.duration and string.format("%.2f", fraction * view.duration) or "—"
    end
    if timerText ~= ui.timerValue then
        ui.timerText:SetText(timerText)
        ui.timerValue = timerText
    end
    if fraction ~= ui.fraction then
        ui.timerBar:SetSize(Theme.vector(math.max(1, timerWidth * fraction), 8))
        ui.fraction = fraction
    end
    local urgent = not view.timerOff and fraction <= 0.20
    if urgent ~= ui.urgent then
        Theme.tint(ui.timerBar, urgent and C.yellow or C.redHot)
        Theme.tint(ui.timerText, urgent and C.yellow or codeRed)
        ui.urgent = urgent
    end
    if view.attempt ~= ui.attempt then
        ui.attemptText:SetText(view.attempt and Locale.text("breachAttempt"):format(view.attempt) or "")
        ui.attempt = view.attempt
    end
    if view.network ~= ui.network then
        local name, count = view.network[1], tonumber(view.network[2])
        local label = count and (count == 1 and Locale.text("breachDevice") or Locale.text("breachDevices")):format(count)
        ui.networkText:SetText(name and name ~= "" and label and (name .. "  ·  " .. label) or label or name or "")
        ui.network = view.network
    end

    paintPrograms(ui, view.programs, tonumber(view.capacity) or #view.buffer)
end

function Panel.finish(ui, success, ready)
    local partial = success and (ui.completed or 0) > 0 and ui.completed < ui.programCount
    ui.status:SetText(Locale.text(partial and "breachPartial" or success and "breachComplete" or "breachFailed"))
    Theme.tint(ui.status, success and C.green or C.red)
    ui.exit:SetOpacity(ready and 1 or 0.35)
    if ui.outcome ~= success then
        ui.outcome, ui.resultAge = success, 0
        Theme.tint(ui.resultBar, success and C.green or C.redHot, 1)
        ui.resultBar:SetVisible(true)
    end
    Panel.select(ui, nil)
end

function Panel.contact(ui, index)
    if not ui.cells[index] then return end
    local x, y = cellPosition(ui, index)
    Theme.place(ui.contact, x, y)
    ui.contactAge = 0
    ui.contact:SetOpacity(1)
    ui.contact:SetVisible(true)
end

function Panel.animate(ui, elapsed)
    if ui.introAge then
        local progress = math.min(1, (ui.introAge + elapsed) / introTime)
        Theme.place(ui.scan, 620, 267 + 1120 * progress)
        ui.scan:SetOpacity(1 - progress)
        ui.scan:SetVisible(progress < 1)
        ui.introAge = progress < 1 and progress * introTime or nil
    end
    if ui.contactAge then
        local progress = math.min(1, (ui.contactAge + elapsed) / contactTime)
        ui.contact:SetOpacity((1 - progress) ^ 2)
        ui.contact:SetVisible(progress < 1)
        ui.contactAge = progress < 1 and progress * contactTime or nil
    end
    if ui.resultAge then
        local progress = math.min(1, (ui.resultAge + elapsed) / resultTime)
        ui.resultBar:SetOpacity(1 - 0.58 * progress)
        ui.resultAge = progress < 1 and progress * resultTime or nil
    end
end

function Panel.exitHit(sample)
    local x, y = sample.x * Panel.width, sample.y * Panel.height
    return x >= Panel.exitX and x < Panel.exitX + Panel.exitWidth
        and y >= Panel.exitY and y < Panel.exitY + Panel.exitHeight
end

function Panel.select(ui, index)
    if ui.focused ~= index then
        ui.focused = index
        if index then
            local x, y = cellPosition(ui, index)
            Theme.place(ui.focus, x + 6, y + 6)
        end
        ui.focus:SetVisible(index ~= nil)
    end
    local code = index and ui.cells[index].value
    for rowIndex = 1, ui.programCount or 0 do
        local nextCode = ui.programs[rowIndex].nextCode
        if nextCode then
            local selected = nextCode.code == code
            if nextCode.selected ~= selected then
                Theme.tint(nextCode.glyph, selected and C.white or C.cyan)
                nextCode.selected = selected
            end
        end
    end
end

-- The surface sample is UV and distance in front of the world plane, as returned by VRMenuPointer.
function Panel.point(ui, sample)
    if sample then
        Theme.place(ui.touchPoint, sample.x * Panel.width - 11, sample.y * Panel.height - 11)
        ui.touchPoint:SetOpacity(1 - 0.6 * math.max(0, math.min(1, sample.z / 0.09)))
    end
    ui.touchPoint:SetVisible(sample ~= nil)
end

return Panel
