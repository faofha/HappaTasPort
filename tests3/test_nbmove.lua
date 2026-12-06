-- ================================================================================================
-- TASpectrum, NohBoard: moving and resizing (ui/nohboard/nohboard). NohBoard X / Y are where it sits, as % of the
-- screen, and the same share of the keyboard lines up there (0 / 100 = flush in the bottom-left corner, 100 / 0 =
-- the top-right one); NohBoard Size is % of the layout's own size, 0 = fits the corner (at most 45 % of the screen
-- wide, 35 % high, never bigger than 100 %). With Move NohBoard on, dragging the keyboard moves it and dragging
-- its bottom-right corner resizes it; the result is saved in those settings, and a click on it isn't recorded.
-- With it off, clicks over it are recorded as before (headless mock)
-- ================================================================================================
local ROOT = "TASpectrum/NohBoard/keyboards/Normal/us"
local KB = '{ "Width": 400, "Height": 200, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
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
local VP = M.viewport

local function holder()
	local g = core:FindFirstChild("TASpectrumNohBoard")
	return g and g:FindFirstChild("NohBoardHolder")
end
-- the keyboard's box in screen pixels (GetMouseLocation space)
local function box()
	local h, g = holder(), core:FindFirstChild("TASpectrumNohBoard")
	local p = h.AbsolutePosition - g.AbsolutePosition
	return p.X, p.Y, h.AbsoluteSize.X, h.AbsoluteSize.Y
end
local function near(a, b, tol) return math.abs(a - b) <= (tol or 1) end

section("the settings")
eq(s:get("nohboardX"), 0, "X 0 by default")
eq(s:get("nohboardY"), 100, "Y 100 by default")
eq(s:get("nohboardSize"), 0, "Size 0 (fit) by default")
eq(s:get("nohboardMove"), 0, "Move off by default")

section("where it sits")
s:set("nohboardLayout", "Normal/us")
s:set("showNohBoard", 1)
M.steps(3)
check(holder() ~= nil, "drawn")
local x, y, w, h = box()
eq(x, 0, "flush left")
check(near(y + h, VP.Y), "flush with the bottom (" .. (y + h) .. " / " .. VP.Y .. ")")
local fit = math.min(1, VP.X * 0.45 / 400, VP.Y * 0.35 / 200)
check(near(w, 400 * fit) and near(h, 200 * fit), "fits the corner (" .. w .. " x " .. h .. ")")
s:set("nohboardSize", 50)
M.steps(2)
x, y, w, h = box()
check(near(w, 200) and near(h, 100), "Size 50: half the layout (" .. w .. " x " .. h .. ")")
s:set("nohboardX", 100)
s:set("nohboardY", 0)
M.steps(2)
x, y, w, h = box()
check(near(x + w, VP.X) and near(y, 0), "100 / 0: top-right corner (" .. x .. ", " .. y .. ")")
s:set("nohboardX", 50)
s:set("nohboardY", 50)
M.steps(2)
x, y, w, h = box()
check(near(x + w / 2, VP.X / 2) and near(y + h / 2, VP.Y / 2), "50 / 50: in the middle")
local kept = holder()
eq(holder(), kept, "moving doesn't rebuild it")

section("dragging it")
s:set("nohboardMove", 1)
M.steps(2)
check(table.find(E.inputs.ownWindows, holder()) ~= nil, "while Move is on it counts as TASpectrum's own window")
x, y, w, h = box()
M.moveMouse(x + w / 2, y + h / 2)
M.mouseDown(1, false)
M.moveMouse(x + w / 2 - 100, y + h / 2 + 60)
M.steps(1)
do
	local xm, ym = box()
	check(near(xm, x - 100) and near(ym, y + 60), "follows the mouse while dragging (" .. xm .. ", " .. ym .. ")")
end
M.mouseUp(1, false)
M.steps(2)
local x2, y2 = box()
check(near(x2, x - 100) and near(y2, y + 60), "moved with the mouse (" .. x2 .. ", " .. y2 .. ")")
check(s:get("nohboardX") < 50 and s:get("nohboardY") > 50, "saved in NohBoard X / Y")
x, y, w, h = box()
M.moveMouse(x + w - 2, y + h - 2)
M.mouseDown(1, false)
M.moveMouse(x + w - 2 + 100, y + h - 2 + 50)
M.steps(1)
M.mouseUp(1, false)
M.steps(2)
local x3, y3, w3, h3 = box()
check(near(w3, 300, 2) and near(h3, 150, 2), "the corner resizes it, keeping its shape (" .. w3 .. " x " .. h3 .. ")")
check(near(x3, x) and near(y3, y), "from its top-left corner")
check(near(s:get("nohboardSize"), 75, 1), "saved in NohBoard Size (" .. s:get("nohboardSize") .. ")")

section("clicks on it")
-- (Left Click pauses by default: moved to P here, so a click while recording is recorded)
E.controls:set("pause", "P")
E.controls:set("unpause", "P")
E.modes:request("create")
M.steps(2)
E.modes:request("unpause")
M.steps(2)
local function clicksRecorded()
	local n = 0
	for i = 1, E.tl:count() do
		local ev = E.tl:getList("Input", i)
		if ev then for _, e in ipairs(ev) do if e == 96 then n = n + 1 end end end
	end
	return n
end
x, y, w, h = box()
M.moveMouse(x + 10, y + h / 2)
M.mouseDown(1, false)
M.steps(2)
M.mouseUp(1, false)
M.steps(2)
eq(clicksRecorded(), 0, "Move on: a click on it isn't recorded")
s:set("nohboardMove", 0)
M.steps(2)
eq(table.find(E.inputs.ownWindows, holder()), nil, "Move off: not TASpectrum's window")
M.mouseDown(1, false)
M.steps(2)
M.mouseUp(1, false)
M.steps(2)
eq(clicksRecorded(), 1, "Move off: recorded as before")
local bx = box()
M.moveMouse(x + w / 2, y + h / 2)
M.mouseDown(1, false)
M.moveMouse(x + w / 2 + 80, y + h / 2)
M.steps(1)
M.mouseUp(1, false)
M.steps(2)
eq(box(), bx, "Move off: dragging doesn't move it")
E.modes:request("idle")
M.steps(2)
finish()
