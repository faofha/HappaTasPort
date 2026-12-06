-- ================================================================================================
-- TASpectrum, NohBoard: the keys' font and Caps Lock. NohBoard Font = "Layout" keeps the style's font, any other
-- choice draws every key's text in that font (the style's bold / italic kept). Caps Lock as NohBoard shows it: a key
-- the layout marks ChangeOnCaps (the letters) shows its shift text while Caps Lock is on (a -> A), and its own text
-- again with Shift held too; other keys (1 / !) only follow Shift. Live, every Caps Lock press switches it; testing
-- or paused, the Caps Lock presses recorded up to the frame shown (headless mock)
-- ================================================================================================
local ROOT = "TASpectrum/NohBoard/keyboards/Normal/us"
local function keyJson(id, x, text, shiftText, caps, code)
	return string.format('{ "__type": "KeyboardKey", "Id": %d, "Boundaries": [ { "X": %d, "Y": 0 }, { "X": %d, "Y": 0 }, '
		.. '{ "X": %d, "Y": 40 }, { "X": %d, "Y": 40 } ], "KeyCodes": [ %d ], "Text": "%s", "ShiftText": "%s", '
		.. '"ChangeOnCaps": %s, "TextPosition": { "X": %d, "Y": 20 } }', id, x, x + 40, x + 40, x, code, text, shiftText,
		caps and "true" or "false", x + 20)
end
local KB = '{ "Width": 150, "Height": 50, "Elements": [ ' .. keyJson(0, 0, "a", "A", true, 65) .. ", "
	.. keyJson(1, 50, "1", "!", false, 49) .. ' ] }'
makefolder(ROOT)
M.fs[ROOT .. "/keyboard.json"] = KB
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local core = M.services.CoreGui
local Settings = __T3("engine/settings")

local function label(id)
	local g = core:FindFirstChild("TASpectrumNohBoard")
	return g and g:FindFirstChild("Text" .. id, true)
end
local function text(id) local l = label(id); return l and l.Text end
local function tap(kc) M.pressKey(kc); M.steps(1); M.releaseKey(kc); M.steps(2) end

E.settings:set("nohboardLayout", "Normal/us")
E.settings:set("showNohBoard", 1)
M.steps(3)
check(label(0) ~= nil, "the layout is drawn")

section("the font setting")
eq(E.settings:get("nohboardFont"), "Layout", "default: the layout's own font")
local styleFamily = label(0) and label(0).FontFace.Family
check(styleFamily ~= nil and styleFamily:find("RobotoMono") ~= nil, "Layout: the style's font (Courier New -> RobotoMono: " .. tostring(styleFamily) .. ")")
for _, f in ipairs({ "Oswald", "Inconsolata" }) do
	check(table.find(Settings.FONTS, f) ~= nil, f .. " is a font the interface knows")
	E.settings:set("nohboardFont", f)
	M.steps(2)
	local fam = label(0) and label(0).FontFace.Family
	eq(fam, "rbxasset://fonts/families/" .. f .. ".json", f .. " on the letter key")
	eq(label(1) and label(1).FontFace.Family, "rbxasset://fonts/families/" .. f .. ".json", f .. " on the number key")
end
E.settings:set("nohboardFont", "Layout")
M.steps(2)
eq(label(0) and label(0).FontFace.Family, styleFamily, "back to the style's font")

section("Caps Lock, live")
eq(text(0), "a", "a")
eq(text(1), "1", "1")
tap(Enum.KeyCode.CapsLock)
eq(text(0), "A", "Caps Lock on: A")
eq(text(1), "1", "Caps Lock on: a number stays 1")
M.pressKey(Enum.KeyCode.LeftShift)
M.steps(2)
eq(text(0), "a", "Caps Lock on + Shift: a")
eq(text(1), "!", "Caps Lock on + Shift: !")
M.releaseKey(Enum.KeyCode.LeftShift)
M.steps(2)
tap(Enum.KeyCode.CapsLock)
eq(text(0), "a", "Caps Lock off again: a")
M.pressKey(Enum.KeyCode.LeftShift)
M.steps(2)
eq(text(0), "A", "Shift only: A")
M.releaseKey(Enum.KeyCode.LeftShift)
M.steps(2)

section("Caps Lock in a recording: the presses up to the frame shown")
E.modes:request("create")
M.steps(2)
E.modes:request("unpause")
M.steps(5)
tap(Enum.KeyCode.CapsLock)
M.steps(8)
tap(Enum.KeyCode.CapsLock)
M.steps(5)
E.modes:request("pause")
M.steps(2)
local tl = E.tl
local capsId = __T3("world/inputs").idOf(M.input(Enum.UserInputType.Keyboard, Enum.KeyCode.CapsLock))
local presses = {}
for i = 1, tl:count() do
	local ev = tl:getList("Input", i)
	if ev and table.find(ev, capsId) then presses[#presses + 1] = i end
end
eq(#presses, 2, "two Caps Lock presses recorded")
if #presses == 2 then
	E.modes:seek(presses[1] - 1)
	M.steps(2)
	eq(text(0), "a", "paused before the first press: a")
	E.modes:seek(presses[1] + 2)
	M.steps(2)
	eq(text(0), "A", "paused after it: A")
	E.modes:seek(presses[2] + 1)
	M.steps(2)
	eq(text(0), "a", "paused after the second: a")
	E.modes:seek(presses[1] + 3)
	M.steps(2)
	eq(text(0), "A", "back between them: A")
	E.modes:request("test")
	local wrong, seen = 0, 0
	for _ = 1, tl:count() + 3 do
		M.step(1 / 60)
		local sf = E.nohboard.shown
		if sf then
			seen = seen + 1
			local want = (sf >= presses[1] and sf < presses[2]) and "A" or "a"
			if text(0) ~= want then wrong = wrong + 1 end
		end
	end
	check(seen > 10, "frames shown in Test (" .. seen .. ")")
	eq(wrong, 0, "every played frame: A between the two presses, a outside")
end
E.modes:request("idle")
M.steps(2)

finish()
