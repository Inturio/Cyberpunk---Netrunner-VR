local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path
local made = {}
local function W(name)
  local w = { name = name, children = {}, visible = true, opacity = 1 }
  return setmetatable(w, { __index = function(t, k)
    if k == "Reparent" then return function(self, p) self.parent = p; p.children[#p.children+1] = self end end
    if k == "GetParentWidget" then return function(self) return self.parent end end
    if k == "GetWidgetByPathName" then return function(self, n) for _, c in ipairs(self.children) do if c.name == n then return c end end end end
    if k == "GetName" then return function(self) return self.name end end
    if k == "IsVisible" then return function(self) return self.visible end end
    if k == "SetVisible" then return function(self, v) self.visible = v end end
    if k == "GetOpacity" then return function(self) return self.opacity end end
    if k == "SetOpacity" then return function(self, v) self.opacity = v end end
    if k == "SetTintColor" then return function(self, c) self.color = c end end
    if k == "SetText" then return function(self, t) self.text = t end end
    if k == "SetScale" then return function(self, s) self.scale = s end end
    if k == "GetScale" then return function(self) return rawget(self, "scale") or { X = 1, Y = 1 } end end
    if k == "SetMargin" then return function(self, m) self.margin = m end end
    if k == "GetSize" then return function() return { X = 2296, Y = 2480 } end end
    return function() end end })
end
IsDefined = function(v) return v ~= nil end
NameToString = function(v) return v end
CName = { new = function(v) return v end }
Vector2, inkMargin, HDRColor = CName, CName, { new = function(c) return c end }
Vector4 = { new = function(x,y,z,w) return {x=x,y=y,z=z,w=w} end }
inkCanvas = { new = function() return W() end }; inkRectangleWidget = inkCanvas; inkTextWidget = inkCanvas
inkEAnchor = { TopLeft = 0 }
spdlog = { info = function(m) print("LOG", m) end }
local hud = W("hud")
local scanner = W("root"); local border = W("border"); border:Reparent(scanner)
local overlay = W("scanner_overlay"); overlay:Reparent(border)
local cross = W("crosshair"); cross:Reparent(overlay)
local dot = W("center_frame"); dot:Reparent(cross)
Game = { VRInkLayer = function() return { GetVirtualWindow = function() return hud end,
  GetGameControllers = function() return { { GetClassName = function() return "gameuiScannerGameController" end, GetRootWidget = function() return scanner end } } end } end }
VRWorldMarkerScreenPoint = function(p) return { x = 0.1, y = -0.05, z = 5, w = 1 } end
local anchored; VRWorldMarkerAnchor = function(w, p) anchored = p end
local Reticle = require("reticle")
local r = Reticle.new({})
local targetPoint = Vector4.new(1,5,1.6,1)
assert(r:aim(targetPoint, false, "free", 1/60))
assert(r.marker and r.marker.visible and anchored == targetPoint and cross.opacity == 0)
assert(#r.markerStrokes == 8 and #r.marker.children == 16)
assert(r.marker.scale.X == 1 and r.markerStrokes[5].opacity < r.markerStrokes[1].opacity)
assert(math.abs(r.marker.margin.left + 28 - 2296 * 0.55) < 0.001)
assert(r:aim(targetPoint, false, "target", 1/60))
assert(r.markerStrokes[1].color.Blue == 1.00 and r.markerStrokes[1].color.Red == 0.37)
assert(r.marker.scale.X < 1 and r.marker.scale.X > 0.82)
assert(r:aim(targetPoint, false, "target", 0.5) and r.marker.scale.X == 0.82)
assert(r:aim(targetPoint, false, "scan", 1/60) and r.markerStrokes[1].color.Red == 0.93)
assert(r:aim(targetPoint, false, "acquiring", 1/60) and r.markerStrokes[1].color.Green == 0.91)
local lockedPoint = Vector4.new(2,5,1.6,1)
assert(r:aim(lockedPoint, true, "locked", 1/60) and r.marker.visible and anchored == lockedPoint)
assert(r.markerStrokes[5].opacity == 1)
assert(r:aim(lockedPoint, true, "locked", 0.5, true))
assert(not r.marker.visible and anchored.w == 0 and cross.opacity == 0)
assert(r:aim(lockedPoint, true, "locked", 1/60) and r.marker.scale.X == 0.72)
assert(not r:aim(nil, false, "free") and cross.opacity == 1)
local panel = W("quickhacks")
local panelController = { GetRootWidget = function() return panel end }
assert(r:update(panelController, {}) and panel.opacity == 0)
r:compact(panelController)
assert(panel.scale.X == 0.62 and panel.opacity == 1)
r:compact(panelController)
assert(panel.scale.X == 0.62)
local replacement = W("replacement")
r:compact({ GetRootWidget = function() return replacement end })
assert(panel.scale.X == 1 and replacement.scale.X == 0.62)
r:restoreCompact()
assert(replacement.scale.X == 1)
r:shutdown()
print("OK - reticle marker styles and restores the stock crosshair")
