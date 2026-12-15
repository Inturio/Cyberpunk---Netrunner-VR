local Native = require("vr_api")
-- Scanner reticle on the headset's real aim, and the native quickhack list kept hidden while the
-- wrist dial stands in for it.
local Theme = require("theme")
local C = Theme.color
local vector, live, place = Theme.vector, Theme.live, Theme.place

local Reticle = {}
Reticle.__index = Reticle

local size = 56
local half = size / 2
local tipRadius, tipLength = 18, 5
-- The scanner's own reticle (scannerGameController): the "crosshair" group with its circle
-- "center_frame" and the progress squares "dots_square" / "dots_filled". The port draws it on the
-- offset ray, below the real view axis.
local stockCrosshair = { "center_frame", "dots_square", "dots_filled" }
-- Free aim in the HUD's red; cyan on a hackable target, ivory on a scan-only one, yellow while a
-- released target waits for the next one.
local modes = {
    free = { color = C.red, scale = 1, opacity = 0.82, vertical = 0.52 },
    target = { color = C.cyan, scale = 0.82, opacity = 1, vertical = 0.82 },
    locked = { color = C.cyan, scale = 0.72, opacity = 1, vertical = 1 },
    scan = { color = C.white, scale = 0.9, opacity = 0.92, vertical = 0.72 },
    acquiring = { color = C.yellow, scale = 1.06, opacity = 0.90, vertical = 0.72 },
}

local function findChild(root, name)
    if not live(root) then return end
    local child = root:GetWidgetByPathName(CName.new(name))
    if live(child) and NameToString(child:GetName()) == name then return child end
end

-- Depth-first search by name through compound widgets, for a layout that nests the group deeper.
local function findDeep(root, name, depth)
    if not live(root) or depth < 0 then return end
    local direct = findChild(root, name)
    if direct then return direct end
    local ok, count = pcall(function() return root:GetNumChildren() end)
    if not ok or type(count) ~= "number" then return end
    for i = 0, count - 1 do
        local okChild, child = pcall(function() return root:GetWidgetByIndex(i) end)
        if okChild and live(child) then
            local found = findDeep(child, name, depth - 1)
            if found then return found end
        end
    end
end

local function restorePanel(saved)
    if saved and live(saved.root) and saved.root:GetOpacity() == 0 then
        saved.root:SetOpacity(saved.opacity)
        saved.root:FlagForVisualInvalidation()
    end
end

local function mutePanel(root, saved)
    if live(root) then
        local opacity = root:GetOpacity()
        if opacity > 0 then
            restorePanel(saved)
            root:SetOpacity(0)
            root:FlagForVisualInvalidation()
            return { root = root, opacity = opacity }
        end
    end
    return saved
end

-- A coloured stroke over a dark outline, readable on the scanner's bright green scenery.
local function stroke(parent, strokes, x1, y1, x2, y2, thickness)
    Theme.line(parent, x1, y1, x2, y2, thickness + 2.5, C.panel, 0.82)
    strokes[#strokes + 1] = Theme.line(parent, x1, y1, x2, y2, thickness, C.red, 1)
end

function Reticle.new()
    return setmetatable({}, Reticle)
end

function Reticle:hide()
    self:restoreCompact()
    restorePanel(self.nativePanel)
    self.nativePanel = nil
end

local function sameScale(a, b)
    return a.X == b.X and a.Y == b.Y
end

function Reticle:restoreCompact()
    local saved = self.compactPanel
    self.compactPanel = nil
    if saved and live(saved.root) and sameScale(saved.root:GetScale(), saved.applied) then
        saved.root:SetScale(saved.original)
        saved.root:FlagForVisualInvalidation()
    end
end

function Reticle:compact(controller)
    restorePanel(self.nativePanel)
    self.nativePanel = nil
    local ok, err = pcall(function()
        local root = live(controller) and controller:GetRootWidget()
        local saved = self.compactPanel
        if saved and (saved.root ~= root or not live(root) or not root:IsVisible()) then
            self:restoreCompact()
            saved = nil
        end
        if not live(root) or not root:IsVisible() then return end
        local scale = root:GetScale()
        if saved and sameScale(scale, saved.applied) then return end
        local applied = vector(scale.X * 0.62, scale.Y * 0.62)
        self.compactPanel = { root = root, original = scale, applied = applied }
        root:SetScale(applied)
        root:FlagForVisualInvalidation()
    end)
    if not ok and self.compactError ~= tostring(err) then
        self.compactError = tostring(err)
        spdlog.info("Panneau classique compact indisponible · " .. self.compactError)
    end
end

-- With a view, the native panel is hidden (its controller and selection stay active); without one,
-- it is given back. init.lua passes no view only when the dial cannot replace the panel.
function Reticle:update(controller, view)
    local ok, shown = pcall(function()
        if not view or not live(controller) then return false end
        local root = controller:GetRootWidget()
        if not live(root) then return false end
        self.nativePanel = mutePanel(root, self.nativePanel)
        return true
    end)
    if not ok or not shown then self:hide() end
    if not ok and self.panelError ~= tostring(shown) then
        self.panelError = tostring(shown)
        spdlog.info("Masquage de la liste native indisponible · " .. self.panelError)
    end
    if ok then self.panelError = nil end
    return ok and shown
end

function Reticle:hideMarker()
    if self.markerShown and live(self.marker) then self.marker:SetVisible(false) end
    if self.markerAnchored and live(self.marker) and type(Native.VRWorldMarkerAnchor) == "function" then
        Native.VRWorldMarkerAnchor(self.marker, Vector4.new(0, 0, 0, 0))
    end
    self.markerShown, self.markerAnchored, self.smoothed, self.focus = false, false, nil, nil
end

function Reticle:restoreStockAim()
    for _, widget in ipairs(self.stockAim or {}) do
        restorePanel(widget.saved)
        widget.saved = nil
    end
end

function Reticle:clearAim()
    self:hideMarker()
    self:restoreStockAim()
end

function Reticle:removeMarker()
    self:hideMarker()
    if live(self.marker) then
        local parent = self.marker:GetParentWidget()
        if live(parent) then parent:RemoveChild(self.marker) end
    end
    self.marker, self.markerHud = nil, nil
    self.markerStrokes = nil
end

function Reticle:shutdown()
    self:hide()
    self:restoreStockAim()
    self:removeMarker()
    self.scannerOverlay, self.stockAim, self.scanTime = nil, nil, nil
end

function Reticle:scanHud()
    local root = self.scannerOverlay
    if live(root) and live(root:GetParentWidget()) and live(self.markerHud) then
        return self.markerHud
    end
    local now = os.time()
    if self.scanTime == now then return end
    self.scanTime = now
    self:restoreStockAim()
    self:removeMarker()
    self.scannerOverlay, self.stockAim = nil, nil

    local layer = Native.VRInkLayer(CName.new("inkHUDLayer"))
    if not live(layer) then return end
    local hud = layer:GetVirtualWindow()
    if not live(hud) then return end
    for _, controller in ipairs(layer:GetGameControllers()) do
        if NameToString(controller:GetClassName()) == "gameuiScannerGameController" then
            local scanner = controller:GetRootWidget()
            local border = findChild(scanner, "border")
            local overlay = findChild(border, "scanner_overlay") or border
            if live(overlay) then
                local native, names = {}, {}
                -- The whole group when it exists; its known parts otherwise.
                local crosshair = findDeep(overlay, "crosshair", 4)
                if live(crosshair) then
                    native[1], names[1] = { root = crosshair }, "crosshair"
                else
                    for _, name in ipairs(stockCrosshair) do
                        local part = findDeep(overlay, name, 5)
                        if live(part) then
                            native[#native + 1], names[#names + 1] = { root = part }, name
                        end
                    end
                end
                local report = #names > 0 and table.concat(names, ", ") or "aucun élément trouvé"
                if self.stockReport ~= report then
                    self.stockReport = report
                    spdlog.info("Viseur du scanner natif masqué · " .. report)
                end
                self.scannerOverlay, self.stockAim, self.markerHud = overlay, native, hud
                return hud
            end
        end
    end
end

-- Four separated diamond tips keep the centre clear. The horizontal tips are stronger so the
-- free aim stays readable over the scanner tint without filling the centre.
function Reticle:buildMarker(hud)
    local marker = Theme.canvas(hud, 0, 0, size, size)
    marker:SetVisible(false)
    marker:SetRenderTransformPivot(vector(0.5, 0.5))
    local strokes = {}
    local shoulder = tipRadius - tipLength
    for _, direction in ipairs({ -1, 1 }) do
        stroke(marker, strokes, half + direction * shoulder, half - tipLength,
            half + direction * tipRadius, half, 2.5)
        stroke(marker, strokes, half + direction * tipRadius, half,
            half + direction * shoulder, half + tipLength, 2.5)
    end
    local horizontalCount = #strokes
    for _, direction in ipairs({ -1, 1 }) do
        stroke(marker, strokes, half - tipLength, half + direction * shoulder,
            half, half + direction * tipRadius, 2)
        stroke(marker, strokes, half, half + direction * tipRadius,
            half + tipLength, half + direction * shoulder, 2)
    end
    self.marker, self.markerStrokes, self.horizontalCount = marker, strokes, horizontalCount
    self.markerX, self.markerY, self.markerScale, self.markerMode, self.focus = nil, nil, nil, nil, nil
end

function Reticle:styleMarker(mode, style)
    if self.markerMode == mode then return end
    self.markerMode = mode
    for index, part in ipairs(self.markerStrokes) do
        Theme.tint(part, style.color, index <= self.horizontalCount and 1 or style.vertical)
    end
    self.marker:SetOpacity(style.opacity)
end

-- Glide towards a new aim point instead of jumping: the reticle sweeps onto a target.
function Reticle:smooth(point, elapsed)
    local last = self.smoothed
    if not last then
        self.smoothed = { x = point.x, y = point.y, z = point.z }
        return point
    end
    local k = 1 - math.exp(-(elapsed or 0) * 16)
    last.x = last.x + (point.x - last.x) * k
    last.y = last.y + (point.y - last.y) * k
    last.z = last.z + (point.z - last.z) * k
    return Vector4.new(last.x, last.y, last.z, 1)
end

function Reticle:drawAim(point, locked, mode, elapsed, silhouette)
    local validPoint = point and point.w > 0.5
    if (not validPoint and mode ~= "locked") or type(Native.VRWorldMarkerScreenPoint) ~= "function"
        or type(Native.VRWorldMarkerAnchor) ~= "function" then
        self:clearAim()
        return false
    end
    local hud = self:scanHud()
    if not live(hud) or not self.scannerOverlay:IsVisible() then
        self:clearAim()
        return false
    end
    local screenSize = hud:GetSize()
    if not screenSize or screenSize.X <= 1 or screenSize.Y <= 1 then
        self:clearAim()
        return false
    end
    for _, widget in ipairs(self.stockAim) do
        widget.saved = mutePanel(widget.root, widget.saved)
    end
    if not validPoint or silhouette then
        self:hideMarker()
        return true
    end
    if locked then self.smoothed = nil end
    local aim = locked and point or self:smooth(point, elapsed)
    local projected = Native.VRWorldMarkerScreenPoint(aim)
    if not projected or projected.w <= 0.5 or math.abs(projected.x) > 0.94 or math.abs(projected.y) > 0.94 then
        self:hideMarker()
    else
        if not live(self.marker) or not live(self.marker:GetParentWidget()) then self:buildMarker(hud) end
        local style = modes[mode] or modes.free
        self:styleMarker(mode, style)
        local focus = self.focus or style.scale
        focus = focus + (style.scale - focus) * (1 - math.exp(-(elapsed or 0) * 18))
        self.focus = math.abs(style.scale - focus) < 0.002 and style.scale or focus
        local scale = math.min(screenSize.X / 2296, screenSize.Y / 2480) * self.focus
        -- The marker scales about its centre, so its unscaled half size centres it on the point.
        local x, y = (projected.x + 1) * screenSize.X * 0.5 - half, (projected.y + 1) * screenSize.Y * 0.5 - half
        if not self.markerX or math.abs(x - self.markerX) >= 0.35 or math.abs(y - self.markerY) >= 0.35 then
            self.markerX, self.markerY = x, y
            place(self.marker, x, y)
        end
        if self.markerScale ~= scale then
            self.markerScale = scale
            self.marker:SetScale(vector(scale, scale))
        end
        Native.VRWorldMarkerAnchor(self.marker, aim)
        self.markerAnchored = true
        if not self.markerShown then self.marker:SetVisible(true) end
        self.markerShown = true
    end
    return true
end

function Reticle:aim(point, locked, mode, elapsed, silhouette)
    local ok, shown = pcall(self.drawAim, self, point, locked, mode, elapsed, silhouette)
    if not ok then
        pcall(self.clearAim, self)
        local error = tostring(shown)
        if self.aimError ~= error then
            self.aimError = error
            spdlog.info("Repère de visée indisponible · " .. error)
        end
        return false
    end
    self.aimError = nil
    return shown
end

return Reticle
