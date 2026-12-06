-- ================================================================================================
-- TASpectrum, NohBoard in the game (ui/nohboard/nohboard): Show NohBoard draws the chosen layout in a
-- ScreenGui of its own. Live it shows the keys held; while testing, or paused in Create, the shown frame's
-- keys (the same frame the cursor shows). A layout that can't be read shows nothing and says why once; a
-- phone builds nothing; Unload removes it (headless mock)
-- ================================================================================================
local ROOT = "TASpectrum/NohBoard/keyboards/Normal/us"
local KB = '{ "Width": 100, "Height": 50, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
	.. '[ { "X": 0, "Y": 0 }, { "X": 40, "Y": 0 }, { "X": 40, "Y": 40 }, { "X": 0, "Y": 40 } ], "KeyCodes": [ 87 ], "Text": "W", '
	.. '"ShiftText": "W", "ChangeOnCaps": false, "TextPosition": { "X": 20, "Y": 20 } } ] }'
makefolder(ROOT)
M.fs[ROOT .. "/keyboard.json"] = KB
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local core = M.services.CoreGui

local function gui() return core:FindFirstChild("TASpectrumNohBoard") end
local function key()
	local g = gui()
	local nb = g and g:FindFirstChild("NohBoard", true)
	return nb and nb:FindFirstChild("Key0")
end
local LOOSE, PRESSED = Color3.fromRGB(100, 100, 100), Color3.fromRGB(255, 255, 255)

section("off by default")
M.steps(3)
eq(gui(), nil, "nothing shown")

section("shown")
E.settings:set("nohboardLayout", "Normal/us")
E.settings:set("showNohBoard", 1)
M.steps(3)
check(key() ~= nil, "the layout is drawn")
eq(key() and key().BackgroundColor3, LOOSE, "W up")
M.pressKey(Enum.KeyCode.W)
M.steps(2)
eq(key() and key().BackgroundColor3, PRESSED, "live: W held")
M.releaseKey(Enum.KeyCode.W)
M.steps(2)
eq(key() and key().BackgroundColor3, LOOSE, "live: W let go")

section("the shown frame's keys")
E.modes:request("create")
M.steps(2)
E.modes:request("unpause")
M.steps(5)
M.pressKey(Enum.KeyCode.W)
M.steps(5)
M.releaseKey(Enum.KeyCode.W)
M.steps(5)
E.modes:request("pause")
M.steps(2)
local tl = E.tl
local downAt
for i = 1, tl:count() do
	local ev = tl:getList("Input", i)
	if ev and table.find(ev, 23) then downAt = i end
end
check(downAt ~= nil, "W was recorded")
E.modes:seek(downAt + 1)
M.steps(2)
eq(key() and key().BackgroundColor3, PRESSED, "paused on a frame with W held")
E.modes:seek(1)
M.steps(2)
eq(key() and key().BackgroundColor3, LOOSE, "paused before it")
E.modes:request("test")
local lit, wrong, seen = 0, 0, 0
for _ = 1, tl:count() + 3 do
	M.step(1 / 60)
	local on = key() and key().BackgroundColor3 == PRESSED
	if on then lit = lit + 1 end
	if E.nohboard.shown then seen = seen + 1 end
	local sf = E.nohboard.shown -- (the frame drawn: the one the cursor shows, set in LateRender)
	if sf and on ~= (E.inputs:heldAt(tl, sf)[23] == true) then wrong = wrong + 1 end
end
check(lit >= 3, "lit while the test plays the frames with W (" .. lit .. ")")
eq(wrong, 0, "every played frame shows exactly its keys")
check(seen >= tl:count() - 1, "every frame was shown (" .. seen .. ")")
E.modes:request("idle")
M.steps(2)

section("a layout that can't be read")
E.settings:set("nohboardLayout", "Normal/nope")
M.steps(3)
eq(key(), nil, "nothing drawn")
E.settings:set("nohboardLayout", "Normal/us")
M.steps(3)
check(key() ~= nil, "back")

section("off and unload")
E.settings:set("showNohBoard", 0)
M.steps(2)
eq(gui() and gui().Enabled, false, "hidden")
E.settings:set("showNohBoard", 1)
M.steps(2)
getgenv().__TASpectrum.Unload()
M.steps(2)
eq(gui(), nil, "Unload removes it")

section("a phone")
local uis = M.services.UserInputService
uis.TouchEnabled, uis.KeyboardEnabled = true, false
check(boot(30), "boots on a phone")
M.steps(5)
eq(gui(), nil, "no NohBoard (the settings say show it)")
uis.TouchEnabled, uis.KeyboardEnabled = false, true
finish()
