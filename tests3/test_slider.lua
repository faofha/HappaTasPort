-- needs: ui
-- ================================================================================================
-- TASpectrum: the speed hack slider (Tasability's CONTROLS tab since V3.12; the New Settings window is gone)
-- Before: dragging it showed "Speed Hack: 0.37x ..." on every mouse move (one notification per change).
-- Now: the speed changes live while dragging, the notification comes once you let the value settle; a press at
-- the track's ends gives the ends.
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local ui = E.ui
local s = E.settings
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
s:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
if cp.folded then cp:setFolded(false) end
cp:showTab("controls")
M.steps(2)
local sl = cp.controls.speedSlider
check(sl ~= nil, "the speed slider")
local statuses = {}
E.bus:on("status", function(text) statuses[#statuses + 1] = text end)
local function speedNotes()
	local n = 0
	for _, t in ipairs(statuses) do if t:find("^Speed Hack: ") then n = n + 1 end end
	return n
end

s:set("speedHack", 1)
s:set("speedHackSpeed", 0.5)
M.steps(60)
local track = sl.track
local function at(a)
	local x0, w = track.AbsolutePosition.X, track.AbsoluteSize.X
	return Vector2.new(x0 + a * w, track.AbsolutePosition.Y + track.AbsoluteSize.Y / 2)
end

section("dragging: the speed follows the knob, one notification")
statuses = {}
UIH.press(at(0.5))
M.steps(1)
local seen = {}
for i = 1, 30 do
	local a = 0.5 + 0.45 * math.sin(i / 3)
	UIH.move(at(a))
	M.steps(1)
	seen[s:get("speedHackSpeed")] = true
end
local distinct = 0
for _ in pairs(seen) do distinct = distinct + 1 end
check(distinct > 10, "the speed changed live while dragging (" .. distinct .. " values)")
UIH.release(at(0.2))
M.steps(60)
eq(speedNotes(), 1, "one notification for the whole drag")
check(statuses[#statuses] and statuses[#statuses]:find(tostring(s:get("speedHackSpeed")), 1, true) ~= nil, "it says the final speed (" .. tostring(statuses[#statuses]) .. ")")

section("typing a value: one notification")
statuses = {}
UIH.typeInto(sl.valueLabel, "0.3", true)
M.steps(60)
eq(s:get("speedHackSpeed"), 0.3, "typed 0.3")
eq(speedNotes(), 1, "one notification")

section("the ends")
UIH.click(at(0))
M.steps(1)
eq(s:get("speedHackSpeed"), 0.1, "a press at the start: the minimum")
UIH.click(at(1))
M.steps(1)
eq(s:get("speedHackSpeed"), 1, "a press at the end: the maximum")
s:set("speedHackSpeed", 0.55)
M.steps(2)
local kc = sl.knob.AbsolutePosition.X + sl.knob.AbsoluteSize.X / 2
local fillEnd = sl.fill.AbsolutePosition.X + sl.fill.AbsoluteSize.X
check(math.abs(kc - fillEnd) < 0.6, "the fill ends under the knob's centre (" .. kc .. " / " .. fillEnd .. ")")

s:set("speedHack", 0)
finish()
