-- ================================================================================================
-- TASpectrum, NohBoard colours (ui/nohboard/nohboard + overlay): NohBoard Background Transparency and NohBoard Key
-- Transparency (% see-through, 0 = the style as it is) always apply; with NohBoard Own Colours on, the background,
-- key, pressed key, text and pressed text colours come from the settings instead of the style. Changing any of
-- them redraws the keyboard; turning Own Colours off gives the style's colours back (headless mock)
-- ================================================================================================
local ROOT = "TASpectrum/NohBoard/keyboards/Normal/us"
local KB = '{ "Width": 100, "Height": 50, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
	.. '[ { "X": 0, "Y": 0 }, { "X": 40, "Y": 0 }, { "X": 40, "Y": 40 }, { "X": 0, "Y": 40 } ], "KeyCodes": [ 87 ], "Text": "W", '
	.. '"ShiftText": "W", "ChangeOnCaps": false, "TextPosition": { "X": 20, "Y": 20 } } ] }'
makefolder(ROOT)
M.fs[ROOT .. "/keyboard.json"] = KB
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local s = E.settings
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local core = M.services.CoreGui

local function board()
	local g = core:FindFirstChild("TASpectrumNohBoard")
	return g and g:FindFirstChild("NohBoard", true)
end
local function key() local b = board(); return b and b:FindFirstChild("Key0") end
local function text() local b = board(); return b and b:FindFirstChild("Text0") end
local function hex(c) return c and c:ToHex() end
local LOOSE, PRESSED = "646464", "FFFFFF"

section("the settings")
eq(s:get("nohboardOwnColors"), 0, "Own Colours off by default")
eq(s:get("nohboardBackgroundTransparency"), 0, "background not see-through by default")
eq(s:get("nohboardKeyTransparency"), 0, "keys not see-through by default")
for _, k in ipairs({ "nohboardBackgroundColor", "nohboardKeyColor", "nohboardPressedColor", "nohboardTextColor",
	"nohboardPressedTextColor" }) do
	check(type(s:get(k)) == "string" and s:get(k):sub(1, 1) == "#", k .. " is a colour")
end

section("the style's look by default")
s:set("nohboardLayout", "Normal/us")
s:set("showNohBoard", 1)
M.steps(3)
check(key() ~= nil, "drawn")
local styleBg = hex(board().BackgroundColor3)
local styleText = hex(text().TextColor3)
eq(hex(key().BackgroundColor3), LOOSE, "the style's key colour")
eq(board().BackgroundTransparency, 0, "background solid")
eq(key().BackgroundTransparency, 0, "keys solid")

section("transparency")
s:set("nohboardBackgroundTransparency", 50)
M.steps(2)
check(math.abs(board().BackgroundTransparency - 0.5) < 1e-6, "background 50 % see-through")
s:set("nohboardKeyTransparency", 30)
M.steps(2)
check(math.abs(key().BackgroundTransparency - 0.3) < 1e-6, "keys 30 % see-through")
eq(text().TextTransparency, 0, "the text stays solid")
M.pressKey(Enum.KeyCode.W)
M.steps(2)
check(math.abs(key().BackgroundTransparency - 0.3) < 1e-6, "a pressed key too")
M.releaseKey(Enum.KeyCode.W)
M.steps(2)
eq(hex(key().BackgroundColor3), LOOSE, "colours still the style's")

section("own colours")
s:set("nohboardBackgroundColor", "#102030")
s:set("nohboardKeyColor", "#203040")
s:set("nohboardPressedColor", "#405060")
s:set("nohboardTextColor", "#A0B0C0")
s:set("nohboardPressedTextColor", "#C0D0E0")
M.steps(2)
eq(hex(key().BackgroundColor3), LOOSE, "colours set but Own Colours off: still the style's")
s:set("nohboardOwnColors", 1)
M.steps(2)
eq(hex(board().BackgroundColor3), "102030", "background colour")
eq(hex(key().BackgroundColor3), "203040", "key colour")
eq(hex(text().TextColor3), "A0B0C0", "text colour")
check(math.abs(key().BackgroundTransparency - 0.3) < 1e-6, "the transparency stays")
M.pressKey(Enum.KeyCode.W)
M.steps(2)
eq(hex(key().BackgroundColor3), "405060", "pressed key colour")
eq(hex(text().TextColor3), "C0D0E0", "pressed text colour")
M.releaseKey(Enum.KeyCode.W)
M.steps(2)
eq(hex(key().BackgroundColor3), "203040", "let go: key colour again")
s:set("nohboardKeyColor", "#112233")
M.steps(2)
eq(hex(key().BackgroundColor3), "112233", "a changed colour shows at once")
s:set("showNohBoard", 0)
M.steps(2)
s:set("showNohBoard", 1)
M.steps(2)
eq(hex(key().BackgroundColor3), "112233", "drawn again: own colours kept")
check(math.abs(board().BackgroundTransparency - 0.5) < 1e-6, "drawn again: background see-through kept")

section("back to the style")
s:set("nohboardOwnColors", 0)
s:set("nohboardBackgroundTransparency", 0)
s:set("nohboardKeyTransparency", 0)
M.steps(2)
eq(hex(board().BackgroundColor3), styleBg, "the style's background")
eq(hex(key().BackgroundColor3), LOOSE, "the style's key colour")
eq(hex(text().TextColor3), styleText, "the style's text colour")
eq(board().BackgroundTransparency, 0, "background solid again")
eq(key().BackgroundTransparency, 0, "keys solid again")
M.pressKey(Enum.KeyCode.W)
M.steps(2)
eq(hex(key().BackgroundColor3), PRESSED, "the style's pressed colour")
M.releaseKey(Enum.KeyCode.W)
M.steps(2)
finish()
