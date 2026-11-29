local mod = arg[1]
package.path = mod .. "/?.lua;" .. package.path
local Locale = require("locale")
local translations = require("locale_translations")
local function selectLanguage(code)
    Locale.refresh({ NetrunnerVRLanguage = function() return code end })
end
function NameToString(value) return value end

local tested = 0
for language, catalog in pairs(translations) do
    selectLanguage(language)
    assert(Locale.language() == language)
    for key, text in pairs(catalog) do assert(Locale.text(key) == text, language .. " " .. key) end
    assert(Locale.text("breachClose") ~= "CLOSE")
    assert(Locale.text("breachDevice"):format(1):find("1", 1, true))
    tested = tested + 1
end
assert(tested == 17)
selectLanguage("FR_fr")
assert(Locale.text("breachClose") == "FERMER")
selectLanguage("en-gb")
assert(Locale.text("breachClose") == "CLOSE")
selectLanguage("xx")
assert(Locale.text("breachClose") == "CLOSE")
for alias, expected in pairs({ ["es-419"] = "es-mx", ["ja-jp"] = "jp-jp", ["ko-kr"] = "kr-kr",
    ["zh-Hant"] = "zh-tw", ["cs-CZ"] = "cz-cz", ["uk-UA"] = "ua-ua" }) do
    selectLanguage(alias)
    assert(Locale.language() == expected, alias)
end

local selectedFont, selectedStyle
inkTextWidget = { new = function()
    return setmetatable({}, { __index = function(_, key)
        if key == "SetFontFamily" then return function(_, path, style) selectedFont, selectedStyle = path, style end end
        return function() end
    end })
end }
inkEAnchor = { TopLeft = 0 }
inkMargin, Vector2, HDRColor = { new = function(v) return v end }, { new = function(v) return v end },
    { new = function(v) return v end }
local Theme = require("theme")
for code, family in pairs({ ["ar-ar"] = "ara_es_nawar", ["ja-jp"] = "mgenplus", ["ko-kr"] = "nanum_square",
    ["zh-cn"] = "jing_xi_heig", ["zh-tw"] = "jing_xi_heig_b5", ["th-th"] = "th_sarabun_new",
    ["ru-ru"] = "raj_rus", ["uk-ua"] = "raj_rus" }) do
    selectLanguage(code)
    Theme.text({}, 0, 0, 32, Theme.color.white, { style = "Semi-Bold" })
    assert(selectedFont:find(family .. ".inkfontfamily", 1, true))
    assert(selectedStyle == "Semi-Bold")
end
print("OK - 19 display languages, locale aliases and native font families")
