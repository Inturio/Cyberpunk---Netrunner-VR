local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path

local Widget = {}
Widget.__index = Widget
function Widget.new(name)
    return setmetatable({ name = name, visible = true, opacity = 1, children = {} }, Widget)
end
for _, name in ipairs({ "Anchor", "AnchorPoint", "RenderTransformPivot", "Translation", "Margin", "Scale", "Size" }) do
    Widget["Set" .. name] = function(self, value)
        self[name] = value
        self[name .. "Writes"] = (self[name .. "Writes"] or 0) + 1
    end
    Widget["Get" .. name] = function(self) return self[name] end
end
for _, method in ipairs({ "SetFontFamily", "SetFontSize", "SetWrappingAtPosition", "FlagForVisualInvalidation",
    "SetRotation", "SetAtlasResource", "SetTexturePart" }) do
    Widget[method] = function() end
end
function Widget:SetTintColor(color) self.color = color end
function Widget:Reparent(parent)
    if self.parent then self.parent:RemoveChild(self) end
    self.parent = parent
    parent.children[self.name or self] = self
end
function Widget:RemoveChild(child)
    assert(self.children[child.name or child] == child)
    self.children[child.name or child] = nil
    child.parent = nil
end
function Widget:GetParentWidget() return self.parent end
function Widget:GetName() return self.name end
function Widget:GetWidgetByPathName(name) return self.children[name] or self end
function Widget:GetDesiredSize() return { Y = 24 } end
function Widget:SetText(text) self.text = text end
function Widget:SetVisible(visible) self.visible = visible end
function Widget:IsVisible()
    return self.visible and self.opacity > 0 and (not self.parent or self.parent:IsVisible())
end
function Widget:SetOpacity(opacity) self.opacity = opacity end
function Widget:GetOpacity() return self.opacity end

IsDefined = function(value) return value ~= nil and value ~= false end
NameToString = function(value) return value end
CName = { new = NameToString }
Vector2, inkMargin, HDRColor = CName, CName, CName
Vector4 = { new = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end }
inkCanvas, inkRectangleWidget, inkTextWidget, inkImageWidget = Widget, Widget, Widget, Widget
inkEAnchor = { TopLeft = "top left", BottomRight = "bottom right" }
spdlog = { info = function() end }

local Hud = Widget.new("inkHUDLayer")
Hud.Size = { X = 2296, Y = 2480 }
local host = Widget.new("NcnHudRoot")
host:Reparent(Hud)
local function makeDossier(margin)
    local dossier = Widget.new("NcnDossier")
    dossier.Anchor = inkEAnchor.BottomRight
    dossier.AnchorPoint = { X = 1, Y = 1 }
    dossier.RenderTransformPivot = { X = 1, Y = 1 }
    dossier.Translation = { X = 12, Y = 18 }
    dossier.Margin = margin
    dossier.Scale = { X = 1.71, Y = 1.71 }
    dossier.Size = { X = 620, Y = 1068 }
    dossier.opacity = 0.82
    dossier:Reparent(host)
    return dossier
end

local actor = { hash = 10 }
local other = { hash = 20 }
local unsupported = { hash = 30 }
local compiles, restores, health = {}, 0, 44
local player = {
    NetrunnerVRTargetDossier = function(_, id, compile)
        assert(compile == true)
        compiles[#compiles + 1] = id.hash
        if id.hash == unsupported.hash then return {} end
        if id.hash == 40 then
            return { "maker|quadra|0", "years|2069-2077", "power|570", "mass|1640", "drive|Propulsion",
                "status|Intact", "desc|Muscle car de Quadra.", "type|vehicle", "name|Quadra Turbo-R V-Tech" }
        end
        return {
            "type|npc", "name|Voodoo Boy Vengeur", "role|Netrunner", "faction|Voodoo Boys",
            "rarity|Elite|0", "threat|4", "attitude|hostile", "health|44|100",
            "bounty|NCPD|414|720|3|1", "crime|Agression en réunion", "crime|Coups et blessures sur un agent du NCPD",
            "ability|Sandevistan Mk.2|0", "ability|Grenades IEM|1",
            "resist|electric|20", "resist|physical|-15",
        }
    end,
    NetrunnerVRTargetVitals = function() return { "attitude|neutral", "health|" .. health .. "|100" } end,
    NetrunnerVRDossierIcon = function() return nil end,
    NetrunnerVRRestoreScannerChunks = function() restores = restores + 1 end,
    NetrunnerVRTargetDetailsAnchor = function(_, id) return { w = 1, x = id.hash, y = 3, z = 4 } end,
    NetrunnerVRTargetDetailsScanned = function(_, id) return id.hash == actor.hash end,
}
local nativeWindow = Widget.new("scanner_details")
local nativeRoot = Widget.new("Root")
nativeRoot:Reparent(nativeWindow)
nativeRoot.opacity = 0.9
local controllers = { {
    GetClassName = function() return "scannerDetailsGameController" end,
    GetRootWidget = function() return nativeRoot end,
} }
Game = {
    GetPlayer = function() return player end,
    VRInkLayer = function()
        return {
            GetVirtualWindow = function() return Hud end,
            GetGameControllers = function() return controllers end,
        }
    end,
}
local projection = { x = 0, y = 0, z = 6, w = 1 }
VRWorldMarkerScreenPoint = function() return projection end
local anchors = {}
VRWorldMarkerAnchor = function(widget, point) anchors[widget] = point end

local function texts(node, found)
    found = found or {}
    if node.text and node.visible then found[node.text] = node end
    for _, child in pairs(node.children) do
        if child.visible then texts(child, found) end
    end
    return found
end

local TargetDetails = require("target_details")
local originalMargin = { right = 55, bottom = 57 }
local original = makeDossier(originalMargin)
assert(not TargetDetails.update(nil, false, 0.1) and original.opacity == 0)
assert(nativeRoot.opacity == 0, "the native panel stays hidden while the scanner looks around")

-- Night City Nemesis keeps the actor it scanned.
assert(TargetDetails.update(actor, true, 0.1))
assert(original.opacity == 0.82 and anchors[original].w == 1 and anchors[original].x == actor.hash)
assert(original.Size.Y * original.Scale.Y <= Hud.Size.Y * 0.34)
assert(original.Anchor == inkEAnchor.TopLeft and original.AnchorPoint.X == 0 and original.Translation.X == 0)

-- Another actor: the VR dossier, complete like the vanilla scan.
assert(TargetDetails.update(other, true, 0.1))
assert(original.opacity == 0 and anchors[original].w == 0)
local card
for key in pairs(Hud.children) do
    if type(key) == "table" then card = key end
end
assert(card and card.visible and anchors[card].x == other.hash and nativeRoot.opacity == 0)
for _ = 1, 5 do assert(TargetDetails.update(other, true, 0.05)) end
local shown = texts(card)
for _, expected in ipairs({ "Voodoo Boy Vengeur", "Netrunner", "Voodoo Boys", "Élite", "Affiliation",
    "Récompense", "€$ 414", "SC 720", "Recherché pour",
    "Agression en réunion ; Coups et blessures sur un agent du NCPD",
    "Capacités", "Sandevistan Mk.2", "Grenades IEM", "Résiste à", "Électrique 20 %",
    "Vulnérable à", "Physique 15 %", "Hostile", "44 %", "Verrouillé",
    "Stick haut / bas pour changer de cible" }) do
    assert(shown[expected], "missing in the dossier: " .. expected)
end
local count = 0
for _, hash in ipairs(compiles) do if hash == other.hash then count = count + 1 end end
assert(count == 1, "the game's scan chunks are compiled once per target")
assert(card.Size.X * card.Scale.X <= Hud.Size.X * 0.115 + 1e-6)
assert(card.Size.Y * card.Scale.Y <= Hud.Size.Y * 0.26 + 1e-6)

-- Health and attitude follow the fight without a recompile.
health = 10
assert(TargetDetails.update(other, false, 0.35))
shown = texts(card)
assert(shown["10 %"] and shown["Neutre"] and not shown["Verrouillé"] and not shown["Stick haut / bas pour changer de cible"])

-- Off screen: hidden, the native panel stays muted.
projection.x = 0.97
assert(TargetDetails.update(other, false, 0.1) and not card.visible and nativeRoot.opacity == 0)
projection.x = 0
assert(TargetDetails.update(other, false, 0.1) and card.visible)

-- No data: nothing is shown, and the flat native panel stays hidden while scanning.
assert(not TargetDetails.update(unsupported, false, 0.1) and not card.visible and nativeRoot.opacity == 0)

-- A vehicle: its own scan block, never the flat vanilla panel.
local car = { hash = 40 }
assert(TargetDetails.update(car, false, 0.1))
for _ = 1, 5 do assert(TargetDetails.update(car, false, 0.05)) end
shown = texts(card)
for _, expected in ipairs({ "Analyse du véhicule", "Quadra Turbo-R V-Tech", "quadra", "Production", "2069-2077",
    "Puissance", "570 ch", "Masse", "1640 kg", "Transmission", "Propulsion", "État", "Intact", "Muscle car de Quadra." }) do
    assert(shown[expected], "missing in the vehicle scan: " .. expected)
end
assert(not shown["Voodoo Boys"] and not shown["€$ 414"], "nothing from the previous target leaks in")
assert(card.visible and nativeRoot.opacity == 0)

TargetDetails.shutdown()
assert(original.Anchor == inkEAnchor.BottomRight and original.Margin == originalMargin)
assert(original.Translation.X == 12 and original.opacity == 0.82 and anchors[original].w == 0)
assert(Hud.children[card] == nil and nativeRoot.opacity == 0.9 and restores >= 1)
print("Dossier VR complet (NCPD, capacités, résistances), Night City Nemesis et restauration vérifiés")
