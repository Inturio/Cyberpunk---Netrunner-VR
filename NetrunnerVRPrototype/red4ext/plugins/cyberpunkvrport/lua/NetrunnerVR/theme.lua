-- Shared look of the Netrunner VR panels: Cyberpunk 2077 HUD palette, fonts and Ink primitives.
local Locale = require("locale")
local Theme = {}

Theme.font = "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily"
Theme.fontLabel = "base\\gameplay\\gui\\fonts\\blender\\blender.inkfontfamily"
local foreign = "base\\gameplay\\gui\\fonts\\foreign\\"
local cyrillic = { "russian\\raj_rus.inkfontfamily", "Medium" }
local localizedFonts = {
    ["ar-ar"] = { "arabic\\ara_es_nawar\\ara_es_nawar.inkfontfamily", "Regular" },
    ["jp-jp"] = { "japanese\\mgenplus\\mgenplus.inkfontfamily", "Medium" },
    ["kr-kr"] = { "korean\\nanum_square\\nanum_square.inkfontfamily", "Regular" },
    ["th-th"] = { "thai\\th_sarabun_new\\th_sarabun_new.inkfontfamily", "Regular" },
    ["zh-cn"] = { "chinese\\jing_xi_heig\\jing_xi_heig.inkfontfamily", "Regular" },
    ["zh-tw"] = { "chinese_traditional\\jing_xi_heig_b5\\jing_xi_heig_b5.inkfontfamily", "Medium" },
    ["ru-ru"] = cyrillic, ["ua-ua"] = cyrillic,
}

Theme.wheelSlots = 8

function Theme.wheelWindow(count, index)
    local slots = Theme.wheelSlots
    return math.max(1, math.min(count - slots + 1, index - 3)), math.min(slots, count)
end

function Theme.wheelSlotAngle(slot, count)
    return -math.pi / 2 + (slot - 1) * 2 * math.pi / math.max(3, count)
end

Theme.color = {
    red = { 1.00, 0.38, 0.35 },      -- the HUD's salmon red
    redHot = { 1.00, 0.20, 0.25 },
    redDim = { 0.56, 0.17, 0.18 },
    redDeep = { 0.22, 0.05, 0.07 },
    cyan = { 0.37, 0.96, 1.00 },
    cyanDim = { 0.16, 0.45, 0.50 },
    yellow = { 0.97, 0.91, 0.24 },
    green = { 0.40, 0.95, 0.56 },
    white = { 0.93, 0.95, 0.96 },
    grey = { 0.56, 0.58, 0.61 },
    panel = { 0.035, 0.011, 0.020 },
}

local function vector(x, y)
    return Vector2.new({ X = x, Y = y })
end
Theme.vector = vector

function Theme.live(object)
    return object ~= nil and IsDefined(object)
end

function Theme.place(widget, x, y)
    widget:SetMargin(inkMargin.new({ left = x, top = y, right = 0, bottom = 0 }))
end

function Theme.tint(widget, color, opacity)
    widget:SetTintColor(HDRColor.new({ Red = color[1], Green = color[2], Blue = color[3], Alpha = 1.0 }))
    if opacity then widget:SetOpacity(opacity) end
end

function Theme.attach(parent, node, x, y, width, height)
    node:SetAnchor(inkEAnchor.TopLeft)
    node:SetAnchorPoint(vector(0, 0))
    Theme.place(node, x or 0, y or 0)
    if width and height then node:SetSize(vector(width, height)) end
    node:Reparent(parent)
    return node
end

function Theme.canvas(parent, x, y, width, height)
    return Theme.attach(parent, inkCanvas.new(), x, y, width, height)
end

function Theme.rect(parent, x, y, width, height, color, opacity)
    local node = Theme.attach(parent, inkRectangleWidget.new(), x, y, width, height)
    Theme.tint(node, color, opacity or 1)
    return node
end

-- A straight stroke between two points, as a rotated rectangle.
function Theme.line(parent, x1, y1, x2, y2, thickness, color, opacity)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    local node = Theme.rect(parent, x1, y1 - thickness / 2, length, thickness, color, opacity)
    node:SetRenderTransformPivot(vector(0, 0.5))
    node:SetRotation(math.deg((math.atan2 or math.atan)(dy, dx)))
    return node
end

-- A chamfered outline (top-left and bottom-right corners cut), the HUD's tile shape.
-- Returns its strokes so they can be recoloured together.
function Theme.frame(parent, x, y, width, height, cut, thickness, color, opacity)
    local t = thickness
    return {
        Theme.rect(parent, x + cut, y, width - cut, t, color, opacity),
        Theme.rect(parent, x, y + height - t, width - cut, t, color, opacity),
        Theme.rect(parent, x, y + cut, t, height - cut, color, opacity),
        Theme.rect(parent, x + width - t, y, t, height - cut, color, opacity),
        Theme.line(parent, x, y + cut, x + cut, y, t, color, opacity),
        Theme.line(parent, x + width - cut, y + height, x + width, y + height - cut, t, color, opacity),
    }
end

function Theme.tintAll(nodes, color, opacity)
    for _, node in ipairs(nodes) do Theme.tint(node, color, opacity) end
end

function Theme.text(parent, x, y, size, color, options)
    options = options or {}
    local node = inkTextWidget.new()
    node:SetAnchor(inkEAnchor.TopLeft)
    node:SetAnchorPoint(vector(options.alignX or 0, options.alignY or 0))
    Theme.place(node, x, y)
    node:Reparent(parent)
    local localized = localizedFonts[Locale.language()]
    if localized then
        node:SetFontFamily(foreign .. localized[1], options.style == "Semi-Bold" and "Semi-Bold" or localized[2])
    else
        node:SetFontFamily(options.label and Theme.fontLabel or Theme.font,
            options.style or (options.label and "Book" or "Medium"))
    end
    -- CET expects Int32 even when the layout computes a fractional size.
    node:SetFontSize(math.floor(size + 0.5))
    if options.upper then pcall(function() node:SetLetterCase(textLetterCase.UpperCase) end) end
    if options.wrap then node:SetWrappingAtPosition(options.wrap) end
    Theme.tint(node, color, options.opacity or 1)
    return node
end

function Theme.height(node, minimum)
    local size = node:GetDesiredSize()
    return math.max(minimum or 0, size and size.Y or 0)
end

function Theme.width(node, minimum)
    local size = node:GetDesiredSize()
    return math.max(minimum or 0, size and size.X or 0)
end

-- Sets an image from a UIIcon-like TweakDB record. False when the record has no atlas part.
function Theme.icon(image, id)
    local ok, shown = pcall(function()
        if not id then return false end
        local record = TweakDB:GetRecord(id)
        if not Theme.live(record) then return false end
        local atlas, part = record:AtlasResourcePath(), record:AtlasPartName()
        if not atlas or not part or NameToString(part) == "None" then return false end
        image:SetAtlasResource(atlas)
        image:SetTexturePart(part)
        return true
    end)
    return ok and shown == true
end

-- Game descriptions carry inline markup the plain text widget prints verbatim.
function Theme.plain(text)
    text = tostring(text or "")
    text = text:gsub("<[bB][rR]%s*/?>", "\n")
    text = text:gsub("<[rR][iI][cC][hH][^>]*>", "")
    text = text:gsub("</[rR][iI][cC][hH]%s*>", "")
    text = text:gsub("</>", "")
    text = text:gsub("<[%a/][^<>]*>", "")
    text = text:gsub("{TEXT_[%u_]+}", "")
    text = text:gsub("[ \t]+\n", "\n"):gsub("\n\n+", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return text
end

-- Seconds in the HUD's style: "1,5 s", "10 s".
function Theme.seconds(value, english)
    value = tonumber(value) or 0
    if value <= 0 then return nil end
    if math.abs(value - math.floor(value + 0.5)) < 0.05 then
        return ("%d s"):format(math.floor(value + 0.5))
    end
    local text = ("%.1f s"):format(value)
    return english and text or (text:gsub("%.", ","))
end

return Theme
