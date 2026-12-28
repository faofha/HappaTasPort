-- ================================================================================================
-- TASpectrum 3.5: the TAS editor's timeline, its numbers (engine/lanes): what every row shows at every zoom, against the
-- frames themselves; edits, undo, cuts and new frames; a long run a little per frame (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local tl, ed = E.tl, E.editor
local Lanes = __T3("engine/lanes")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local W, D, SPACE, Q = 23, 4, 37, 17
local function turned(deg) local c, s = math.cos(math.rad(deg)), math.sin(math.rad(deg)) return c, 0, s, 0, 1, 0, -s, 0, c end
-- n frames written straight into the columns: W held 5 .. 20, Space tapped on 12, Q (another key) on 30 .. 33; a jump's
-- height on 40 .. 59; the camera turns on 70 .. 79; zoom 12 then 5 from 90; walk from 5, dance2 from 100; frame 50 is long
local function fill(n)
	if E.mode ~= 1 then E.modes:request("idle") M.steps(4) end
	E.modes:setRun({ { FrameTime = 0.01, TotalTime = 0.01, Cframe = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 } } })
	tl:resize(n)
	local total = 0
	for i = 1, n do
		local ft = i == 50 and 0.05 or 0.01
		total = total + ft
		tl:set("FrameTime", i, 1, ft)
		tl:set("TotalTime", i, 1, total)
		tl:setN("Cframe", i, 7, (i >= 40 and i < 60) and 5 + i - 39 or 5, 3, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		tl:setN("CamCframe", i, 7, 8, 15, turned(math.clamp(i - 69, 0, 10) * 9))
		tl:set("Zoom", i, 1, i < 90 and 12 or 5)
		tl:set("AnimSpeed", i, 1, 1)
		tl:set("State", i, 1, 8)
	end
	tl:setList("Input", 5, { W }) tl:setList("Input", 21, { -W }) tl:setList("Input", 12, { SPACE, -SPACE })
	tl:setList("Input", 30, { Q }) tl:setList("Input", 34, { -Q })
	tl:setList("AnimList", 1, { { 1, 0 } }) tl:setList("AnimList", 5, { { 2, 0.1 } }) tl:setList("AnimList", 100, { { 8, 0.1 } })
	E.modes:request("create")
	M.steps(4)
	ed:follow()
end
local lanes
local function ready() local g = 0 repeat lanes:update() g = g + 1 until not lanes:busy() or g > 5000 end
-- the runs of a row at a level over the cells k0 .. k1, "from-to[:height or name][*]" (* = something changed there)
local function runs(key, level, k0, k1)
	local out = {}
	lanes:runs(level, k0, k1, function(row, a, b, h, changed, name)
		if Lanes.ROWS[row].key ~= key then return end
		out[#out + 1] = a .. "-" .. b .. (name and ":" .. name or (h and ":" .. h) or "") .. (changed and "*" or "")
	end)
	return table.concat(out, " ")
end

section("single frames")
fill(200)
lanes = Lanes.new(E)
ready()
eq(runs("W", 0, 0, 39), "4-19", "W from frame 5 to 20 (cells count from 0)")
eq(runs("Space", 0, 0, 39), "11-11", "a tap inside one frame shows")
eq(runs("D", 0, 0, 39), "", "D: nothing")
eq(runs("Other", 0, 0, 39), "29-32", "a key without a row of its own: Other")
eq(runs("W", 0, 10, 14), "10-14", "a view that starts while it is held")
eq(runs("zoom", 0, 86, 92), "86-88:" .. Lanes.STEPS .. " 89-89:1* 90-92:1", "the zoom: where it changes, and its height")
eq(runs("frameTime", 0, 47, 51), "47-48:1 49-49:" .. Lanes.STEPS .. "* 50-50:1* 51-51:1", "a long frame")
eq(runs("animation", 0, 0, 110), "0-3:idle 4-98:walk* 99-110:dance2*", "animations by name")
eq(runs("rotation", 0, 0, 110), "0-110:1", "never turned: flat")
check(runs("position", 0, 38, 41):find("^38%-38:1 39%-39:3%* 40%-40:4%* 41%-41:6%*") ~= nil, "going up: " .. runs("position", 0, 38, 41))
eq(select(2, runs("camera", 0, 60, 90):gsub("%*", "")) >= 1, true, "the camera turns: " .. runs("camera", 0, 60, 90))
eq(runs("camera", 0, 60, 68), "60-68:1", "still before")
eq(runs("position", 0, 58, 61), "58-58:" .. Lanes.STEPS .. "* 59-59:1* 60-61:1", "as high as the highest one in view")

section("further out: nothing gets lost")
for level = 1, 7 do
	local size = 2 ^ level
	local last = math.ceil(200 / size) - 1
	local function covers(key, a, b) -- the row's runs cover the cells of frames a .. b and nothing else
		local want = math.floor((a - 1) / size) .. "-" .. math.floor((b - 1) / size)
		eq(runs(key, level, 0, last), want, key .. " at " .. size .. " frames a cell")
	end
	covers("W", 5, 20) covers("Space", 12, 12) covers("Other", 30, 33)
	local z = runs("zoom", level, 0, last)
	eq(select(2, z:gsub("%*", "")), 1, "one change of the zoom: " .. z)
	check(runs("animation", level, 0, last):find("dance2") ~= nil, "dance2 is there")
end

section("an edit, undo and redo show at once, only where they are")
do
	local seen = 0
	local scan = lanes.scanFrames
	lanes.scanFrames = function(self, ...) seen = seen + 1 return scan(self, ...) end
	ed:setRange(150, 152)
	check(ed:write("keys", "D"), "D on three frames")
	eq(lanes:update(), true, "it says something changed")
	eq(lanes:busy(), false, "all there after one update")
	check(seen <= 1, "one short look at the frames (" .. seen .. ")")
	eq(runs("D", 0, 140, 160), "149-151", "single frames") eq(runs("D", 2, 0, 49), "37-37", "and further out")
	eq(runs("W", 2, 0, 49), "1-4", "W as before")
	ed:write("zoom", "8")
	lanes:update()
	eq(select(2, runs("zoom", 0, 140, 160):gsub("%*", "")), 2, "the zoom changes there and back")
	ed:undo() ed:undo()
	ready()
	eq(runs("D", 0, 140, 160) .. runs("D", 2, 0, 49), "", "undone: gone")
	eq(runs("zoom", 0, 140, 160), "140-160:1", "the zoom flat again")
	ed:redo()
	lanes:update()
	eq(runs("D", 2, 0, 49), "37-37", "redone")
	ed:undo()
	eq(lanes:update(), true, "a change") eq(lanes:update(), false, "then none")
	-- frames made longer move what comes after
	ed:setRange(1, 1)
	ed:write("framesLong", "11")
	ready()
	eq(runs("W", 0, 0, 60), "14-29", "ten frames later")
	eq(runs("W", 3, 0, 26), "1-3", "further out too")
	ed:undo()
	ready()
	eq(runs("W", 0, 0, 60), "4-19", "and back")
	lanes.scanFrames = nil
end

section("any edits in any order: the same as reading the run anew")
do
	fill(333)
	lanes = Lanes.new(E)
	ready()
	local rnd = Random.new(7)
	local keys = { "W", "D", "Space", "Q", "none", "RMB E" }
	local names = { "walk", "idle", "jump", "dance2" }
	local bad = nil
	local function all(l)
		local out = {}
		for L = 0, 9 do
			l:runs(L, 0, 400, function(...) out[#out + 1] = L .. ":" .. table.concat({ ... }, ",", 1, 3) .. "," .. tostring((select(4, ...))) .. "," .. tostring((select(5, ...))) .. "," .. tostring((select(6, ...))) end)
		end
		return table.concat(out, "\n")
	end
	for turn = 1, 150 do
		local n = tl:count()
		local a = rnd:NextInteger(1, n)
		ed:setRange(a, math.min(n, a + rnd:NextInteger(0, 30)))
		local what = rnd:NextInteger(1, 9)
		if what <= 2 then ed:write("keys", keys[rnd:NextInteger(1, #keys)])
		elseif what == 3 then ed:write("animation", names[rnd:NextInteger(1, #names)])
		elseif what == 4 then ed:write("position", rnd:NextInteger(0, 9) .. ", " .. rnd:NextInteger(0, 9) .. ",")
		elseif what == 5 then ed:write("cameraRotation", "0, " .. rnd:NextInteger(-170, 170) .. ", 0")
		elseif what == 6 and n < 380 then ed:setRange(a, a) ed:write("framesLong", "3")
		elseif what == 7 then ed:undo() if turn % 3 == 0 then ed:undo() end
		elseif what == 8 then ed:redo()
		elseif turn % 4 == 0 and n > 200 then tl:cut(n - 7)
		else ed:write("frameTime", "0.0" .. rnd:NextInteger(1, 5)) end
		ready()
		local new = Lanes.new(E)
		new:update()
		while new:busy() do new:update() end
		if all(lanes) ~= all(new) then bad = bad or (turn .. " (" .. what .. ")") end
	end
	eq(bad, nil, "150 random edits, undos and cuts")
	ed:follow()
	fill(200)
	lanes = Lanes.new(E)
	ready()
end

section("a cut, new frames, another run")
do
	tl:cut(110)
	ready()
	eq(runs("animation", 0, 95, 109), "95-98:walk 99-109:dance2*", "after a cut")
	eq(lanes.n, 110, "its frames")
	for i = 111, 130 do
		tl:append()
		tl:setN("Cframe", i, 7, 5, 3, 1, 0, 0, 0, 1, 0, 0, 0, 1) tl:setN("CamCframe", i, tl:getN("CamCframe", 110))
		tl:set("Zoom", i, 1, i < 120 and 5 or 9) tl:set("FrameTime", i, 1, 0.01) tl:set("AnimSpeed", i, 1, 1) tl:setFilled(i)
		if i == 125 then tl:setList("Input", i, { W }) end
		lanes:update()
	end
	eq(runs("W", 2, 0, 32), "1-4 31-32", "recorded frames join in") eq(runs("W", 0, 118, 129), "124-129", "single frames")
	eq(select(2, runs("zoom", 0, 100, 129):gsub("%*", "")), 1, "and their zoom")
	fill(60)
	ready()
	eq(lanes.n .. " " .. runs("Other", 0, 0, 59), "60 29-32", "another run")
	fill(1)
	ready()
	eq(runs("W", 0, 0, 0) .. runs("animation", 0, 0, 0), "0-0:idle", "one frame")
end

section("the exact values of a frame")
do
	fill(200)
	local l = ed:describe(12)
	eq(#l, 4, "four lines")
	eq(l[1], "Frame 12 of 200, 0.12 s in, 0.01 s long", "which one")
	eq(l[2], "Keys W, walk at 0.08 s, speed 1", "keys and animation")
	eq(l[3], "Position 7, 5, 3   Rotation 0, 0, 0", "the character")
	eq(l[4], "Camera 0, 0, 0   Zoom 12", "the camera")
	eq(ed:describe(0)[1] .. ed:describe(201)[1], "", "no such frame")
end

section("a long run: a little per frame, then as exact as a short one")
do
	local n = 120000
	fill(n)
	tl:setList("Input", 90001, { D }) tl:setList("Input", 90002, { -D })
	tl:touch()
	lanes = Lanes.new(E)
	os.clock = M.realClock
	local worst, updates = 0, 0
	repeat
		local t = os.clock()
		lanes:update()
		worst, updates = math.max(worst, os.clock() - t), updates + 1
	until not lanes:busy() or updates > 3000
	check(updates > 5, "spread over " .. updates .. " updates")
	check(worst < 0.05, string.format("the longest took %.1f ms", worst * 1000))
	local level = 10
	eq(runs("D", level, 0, math.ceil(n / 1024) - 1), "87-87", "one frame's key press in 120000 is still seen")
	eq(runs("W", level, 0, math.ceil(n / 1024) - 1), "0-0", "W at the start")
	local t = os.clock()
	for _ = 1, 50 do lanes:runs(level, 0, math.ceil(n / 1024) - 1, function() end) end
	local far = (os.clock() - t) / 50
	t = os.clock()
	for _ = 1, 50 do lanes:runs(0, n - 118, n - 1, function() end) end
	local near = (os.clock() - t) / 50
	check(far < 0.01 and near < 0.01, string.format("a redraw reads only what shows: all %.2f ms, the last frames %.2f ms", far * 1000, near * 1000))
	M.realPrint(string.format("long run: %d updates, worst %.1f ms, whole %.2f ms, single frames %.2f ms", updates, worst * 1000, far * 1000, near * 1000))
	-- an edit in the middle of it
	ed:setRange(60000, 60010)
	ed:write("keys", "D")
	updates = 0
	repeat lanes:update() updates = updates + 1 until not lanes:busy() or updates > 3000
	eq(updates, 1, "an edit: one update")
	eq(runs("D", level, 50, 90), "58-58 87-87", "there it is")
end
finish()
