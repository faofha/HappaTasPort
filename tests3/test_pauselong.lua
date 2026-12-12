-- ================================================================================================
-- Pausing / unpausing a long run: the timed buttons' press index and the client objects' "is there any
-- client object data" check only read the frames that changed since they last looked, not the whole run
-- (a pause on a 30,000-frame run took ~60 ms: both re-read every frame)
-- ================================================================================================
M.clockStep = 0
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local tl = E.tl
local hrp = E.char.hrp

-- the EToH kit's button (as in test_buttons)
local folder = Instance.new("Folder"); folder.Name = "Buttons"; folder.Parent = workspace
local model = Instance.new("Model"); model.Name = "Button"; model.Parent = folder
local bp = Instance.new("Part"); bp.Name = "ButtonPart"; bp.Anchored = true; bp.Parent = model
local cfg = Instance.new("Configuration"); cfg.Name = "ButtonConfiguration"; cfg.Parent = model
local timer = Instance.new("NumberValue"); timer.Name = "Timer"; timer.Value = 1; timer.Parent = cfg
local timerStart = Instance.new("NumberValue"); timerStart.Name = "TimerStart"; timerStart.Parent = cfg
local pressed = Instance.new("BoolValue"); pressed.Name = "Pressed"; pressed.Parent = model
local kitLoop = M.services.RunService.Heartbeat:Connect(function()
	if pressed.Value and timer.Value - (os.clock() - timerStart.Value) <= 0 then pressed.Value = false end
end)
local function press()
	timerStart.Value = os.clock()
	pressed.Value = true
end
E.settings:set("syncButtonTimers", 1)
M.steps(5)
eq(E.buttons:count(), 1, "one button bound")

local function walk()
	hrp.AssemblyLinearVelocity = Vector3.new(16, 0, 0)
	if hrp.Position.X > 400 then hrp.CFrame = CFrame.new(0, 3, 0) end
end
local function recordTo(n, pressAt)
	while tl:count() < n do
		if pressAt and tl:count() == pressAt then press() end
		walk(); M.step(1 / 60)
	end
end
local function pressFrames()
	local out = {}
	for i = 1, tl:count() do
		local bt = tl:getList("v2BT", i)
		if bt then for _, e in ipairs(bt) do if e[2] == 1 then out[#out + 1] = i end end end
	end
	return out
end

-- counts the saved-frame lists read (the instance field shadows the class method)
local reads = { v2BT = 0, v2CO = 0 }
local getList = tl.getList
tl.getList = function(self, name, i)
	if reads[name] then reads[name] = reads[name] + 1 end
	return getList(self, name, i)
end
local function counted(f)
	reads.v2BT, reads.v2CO = 0, 0
	f()
	return reads.v2BT, reads.v2CO
end
local function seekPressed(f)
	E.modes:seek(f)
	M.step(1 / 60)
	return pressed.Value
end

E.modes:request("create"); M.steps(3); E.modes:request("unpause"); M.steps(2)
recordTo(200, 100)
local first = pressFrames()[1]
check(first ~= nil, "a press recorded")

section("a pause on a long run reads only the new frames")
recordTo(20000)
E.modes:request("pause"); M.steps(3)
E.modes:request("unpause"); M.steps(3)
recordTo(20300)
local bt, co = counted(function() E.modes:request("pause"); M.step(1 / 60) end)
M.realPrint(("pause: %d button lists, %d client object lists read"):format(bt, co))
check(bt < 2000, "pause: button lists read < 2000 (" .. bt .. ")")
M.steps(3)
bt, co = counted(function() E.modes:request("unpause"); M.step(1 / 60) end)
M.realPrint(("unpause: %d button lists, %d client object lists read"):format(bt, co))
check(bt < 2000, "unpause: button lists read < 2000 (" .. bt .. ")")

section("the button state on paused frames stays right")
recordTo(20600, 20450)
local late
for _, f in ipairs(pressFrames()) do if f > 20000 then late = f end end
check(late ~= nil, "a press recorded after the long stretch")
E.modes:request("pause"); M.steps(3)
eq(seekPressed(first + 5), true, "pressed just after the first press")
eq(seekPressed(first - 5), false, "not pressed before it")
eq(seekPressed(late + 5), true, "pressed just after the late press")
eq(seekPressed(late - 5), false, "not pressed before it")
-- unpause before the late press: the frames after are cut and recorded again without it
E.modes:seek(late - 20); M.steps(2)
E.modes:request("unpause"); M.steps(2)
recordTo(20600)
E.modes:request("pause"); M.steps(3)
eq(#pressFrames(), 1, "only the first press is left")
eq(seekPressed(late + 5), false, "the cut press is gone from the paused frame")
eq(seekPressed(first + 5), true, "the first press still shows")
-- a press recorded, paused on, then another pause: its frame shows pressed
E.modes:request("unpause"); M.steps(2)
recordTo(20700, 20650)
E.modes:request("pause"); M.steps(3)
local newest
for _, f in ipairs(pressFrames()) do if f > 20600 then newest = f end end
check(newest ~= nil, "a third press recorded")
eq(seekPressed(newest + 3), true, "pressed after the third press")
eq(seekPressed(newest - 3), false, "not pressed before it")

section("writes on frames the index already has")
local btn = E.plugins.byName.buttons
local id = tl:getList("v2BT", first)[1][1]
-- a frame written again through fill (here: emptied)
local k = newest
eq(seekPressed(k + 3), true, "pressed after the third press (index made)")
btn:fill(tl, k)
eq(seekPressed(k + 3), false, "a frame filled again is read again")
-- (the plugin calls in the engine's order) recording resumed on the last frame, a press, paused before a
-- new frame was filled: the press goes on the frame resumed from, which the index already had
E.modes:request("unpause"); M.steps(2)
recordTo(20800)
E.modes:request("pause"); M.steps(3)
local c = tl:count()
eq(pressed.Value, false, "not pressed at the end")
btn:onBeginRecording(tl, c)
press()
btn:onPause(tl:get("TotalTime", c, 1))
btn:onShowFrame(tl, c)
local onC = false
for _, e in ipairs(tl:getList("v2BT", c) or {}) do if e[2] == 1 then onC = true end end
eq(onC, true, "the press went on the frame resumed from")
eq(seekPressed(c), true, "and that frame shows pressed")
-- the frames replaced (version bump), no fill, no data change call
local j = 300
tl:setList("v2BT", j, { { id, 1, 0 } })
tl.version = tl.version + 1
eq(seekPressed(j + 2), true, "a press on replaced frames is read")

section("client object data: only new frames are looked at")
local player = E.plugins.byName.clientobjects.player
local co = E.plugins.byName.clientobjects
-- a stand-in timeline: frame count, version, the v2CO list
local fake = { n = 20000, version = 1, lists = {}, reads = 0 }
function fake:count() return self.n end
function fake:getList(name, i) if name == "v2CO" then self.reads = self.reads + 1 end; return self.lists[i] end
eq(player:hasCOData(fake), false, "none on a long run")
fake.n, fake.reads = 20300, 0
eq(player:hasCOData(fake), false, "still none after 300 more frames")
check(fake.reads < 2000, "300 more frames: lists read < 2000 (" .. fake.reads .. ")")
fake.reads = 0
eq(player:hasCOData(fake), false, "asked again")
check(fake.reads < 5, "nothing new: lists read < 5 (" .. fake.reads .. ")")
-- the newest frame was looked at while still empty, then filled; one more frame comes
fake.lists[20300] = "x"; fake.n = 20301
eq(player:hasCOData(fake), true, "found on the frame that was newest at the last look")
-- frames cut (version bump) and recorded again without data
fake.lists[20300] = nil; fake.n = 20200; fake.version = 2
eq(player:hasCOData(fake), false, "gone after a cut")
fake.lists[50] = "x"
co.dataVersion = co.dataVersion + 1
eq(player:hasCOData(fake), true, "found on an old frame after a data change")
fake.lists[50] = nil; fake.version = 3
eq(player:hasCOData(fake), false, "gone after the frames were replaced")
fake.lists[60] = "x"; fake.version = 4; fake.n = 20200
eq(player:hasCOData(fake), true, "found after a load / replace (same count, new version)")
co.dataVersion = co.dataVersion + 1

section("the TAS path: a pause reads only the new frames, the line is the same as one made from scratch")
do
	local TR = E.plugins.byName.trajectory
	local P = __T3("world/trajectory").pathPoints
	eq(E.settings:get("showTasPath"), 1, "Show TAS Path is on (the default)")
	local calls = 0
	local cframeAt = E.char.cframeAt
	E.char.cframeAt = function(...) calls = calls + 1; return cframeAt(...) end
	local function fresh()
		local pos, states = {}, {}
		for f = 1, tl:count() do pos[f] = cframeAt(E.char, tl, f).Position; states[f] = tl:get("State", f, 1) end
		return P(pos, states)
	end
	local function same(a, b)
		if #a ~= #b then return false end
		for i = 1, #a do
			if (a[i] == false) ~= (b[i] == false) then return false end
			if a[i] and (a[i] - b[i]).Magnitude > 1e-9 then return false end
		end
		return true
	end
	-- (the path is drawn while paused: made once here)
	E.modes:seek(tl:count()); M.steps(3)
	E.modes:request("unpause"); M.steps(2)
	recordTo(tl:count() + 300)
	calls = 0
	E.modes:request("pause"); M.steps(2)
	M.realPrint(("path after a pause: %d frames read, %d points"):format(calls, TR.path and #TR.path.points or -1))
	check(calls < 2000, "pause: frames read for the path < 2000 (" .. calls .. ")")
	local f1 = fresh()
	check(TR.path ~= nil and same(TR.path.points, f1.points), "the line = one made from scratch")
	check(TR.path ~= nil and same(TR.path.jumps, f1.jumps), "the jump ticks = from scratch")
	-- a teleport while recording (a break), more frames, a jump
	E.modes:request("unpause"); M.steps(2)
	recordTo(tl:count() + 40)
	hrp.CFrame = CFrame.new(0, 3, 900)
	recordTo(tl:count() + 40)
	E.char.hum.Jump = true
	recordTo(tl:count() + 40)
	E.modes:request("pause"); M.steps(2)
	f1 = fresh()
	check(TR.path ~= nil and same(TR.path.points, f1.points), "after a teleport: = from scratch")
	check(TR.path ~= nil and same(TR.path.jumps, f1.jumps), "after a jump: ticks = from scratch")
	-- cut in the middle and recorded again
	E.modes:seek(tl:count() - 70); M.steps(2)
	E.modes:request("unpause"); M.steps(2)
	recordTo(tl:count() + 120)
	E.modes:request("pause"); M.steps(2)
	f1 = fresh()
	check(TR.path ~= nil and same(TR.path.points, f1.points), "after a cut and more recording: = from scratch")
	-- the TAS loop: back a little, record again, pause (the cut keeps the frames before it)
	for round = 1, 3 do
		E.modes:seek(tl:count() - 150 * round); M.steps(2)
		E.modes:request("unpause"); M.steps(2)
		recordTo(tl:count() + 60)
		calls = 0
		E.modes:request("pause"); M.steps(2)
		check(calls < 2000, "back, record, pause " .. round .. ": frames read for the path < 2000 (" .. calls .. ")")
		f1 = fresh()
		check(TR.path ~= nil and same(TR.path.points, f1.points), "back, record, pause " .. round .. ": = from scratch")
		check(TR.path ~= nil and same(TR.path.jumps, f1.jumps), "back, record, pause " .. round .. ": ticks = from scratch")
	end
	E.char.cframeAt = nil
end

section("the TAS path builder on long stretches: every frame within the tolerance, breaks at teleports")
do
	local T = __T3("world/trajectory")
	local RUN, JUMP = Enum.HumanoidStateType.Running.Value, Enum.HumanoidStateType.Jumping.Value
	local pos, states = {}, {}
	for i = 1, 2000 do
		local a = i / 150
		local off = (i >= 1600 and 3000) or (i >= 900 and 1000) or 0 -- (two teleports)
		pos[i] = Vector3.new(off + math.cos(a) * 40, 3 + (i % 97) / 40, math.sin(a) * 40)
		states[i] = (i > 1 and (i % 333 == 0 or i % 333 == 1)) and JUMP or RUN
	end
	local line = T.pathPoints(pos, states)
	local idx = {}
	for i, p in ipairs(pos) do idx[p] = i end
	local at, ok, dup, breaks, last = {}, true, false, 0, nil
	for _, p in ipairs(line.points) do
		if p == false then breaks = breaks + 1; last = nil else
			local k = nil
			for i, q in ipairs(pos) do if q == p then k = i break end end
			if not k then ok = false break end
			if last and k <= last then dup = true end
			at[#at + 1] = k
			last = k
		end
	end
	check(ok, "every point is a frame's position")
	check(not dup, "in frame order, none twice")
	eq(breaks, 2, "two teleports: two breaks")
	local has = {}
	for _, k in ipairs(at) do has[k] = true end
	check(has[1] and has[899] and has[900] and has[1599] and has[1600] and has[2000], "each stretch's ends kept")
	-- every frame lies near the segment of the line around it
	local worst, j = 0, 1
	for k = 1, 2000 do
		while j < #at and at[j + 1] < k do j = j + 1 end
		local a, b = at[j], at[j + 1]
		if b and a <= k and k <= b and not ((a < 900 and b >= 900) or (a < 1600 and b >= 1600)) then
			local p0, d = pos[a], pos[b] - pos[a]
			local t = (d:Dot(d) > 0) and math.clamp((pos[k] - p0):Dot(d) / d:Dot(d), 0, 1) or 0
			worst = math.max(worst, (pos[k] - (p0 + d * t)).Magnitude)
		end
	end
	check(worst <= 0.05 + 1e-9, ("every frame within 0.05 studs of the line (worst %.4f)"):format(worst))
	local ticks = 0
	for _, p in ipairs(line.jumps) do if p ~= false then ticks = ticks + 1 end end
	eq(ticks, 12, "six jumps: six ticks")
	-- built in pieces = built at once
	local P = T.newPath()
	local pieces = {}
	for i = 1, 2000 do
		T.pathAdd(P, pos[i], states[i])
		if i % 377 == 0 then pieces[#pieces + 1] = T.pathResult(P) end
	end
	local whole = T.pathResult(P)
	eq(#whole.points, #line.points, "built frame by frame (results asked on the way) = at once")
	local early = T.pathPoints(table.move(pos, 1, 754, 1, {}), table.move(states, 1, 754, 1, {}))
	eq(#pieces[2].points, #early.points, "a result asked half way = that many frames at once")
end

section("the TAS path builder: cut back to any frame, then more frames = built at once")
do
	local T = __T3("world/trajectory")
	local RUN, JUMP = Enum.HumanoidStateType.Running.Value, Enum.HumanoidStateType.Jumping.Value
	local function posAt(i, alt)
		local a = i / 150
		local off = (i >= 1600 and 3000) or (i >= 900 and 1000) or 0
		return Vector3.new(off + math.cos(a) * 40 + (alt and 5 or 0), 3 + (i % 97) / 40, math.sin(a) * 40)
	end
	local function stateAt(i, alt) return (i > 1 and (i % (alt and 211 or 333) == 0)) and JUMP or RUN end
	local function same(a, b)
		if #a ~= #b then return false end
		for i = 1, #a do
			if (a[i] == false) ~= (b[i] == false) then return false end
			if a[i] and (a[i] - b[i]).Magnitude > 1e-9 then return false end
		end
		return true
	end
	local allOk = true
	for _, m in ipairs({ 0, 1, 255, 256, 257, 512, 899, 900, 901, 1300, 1599, 1600, 1999 }) do
		local P = T.newPath()
		for i = 1, 2000 do T.pathAdd(P, posAt(i), stateAt(i)) end
		T.pathCut(P, m)
		eq(P.n, m, "cut to " .. m .. ": frames kept")
		-- frames after m recorded again, differently
		local pos, st = {}, {}
		for i = 1, m do pos[i], st[i] = posAt(i), stateAt(i) end
		for i = m + 1, 1800 do
			pos[i], st[i] = posAt(i, true), stateAt(i, true)
			T.pathAdd(P, pos[i], st[i])
		end
		local got, want = T.pathResult(P), T.pathPoints(pos, st)
		local ok = same(got.points, want.points) and same(got.jumps, want.jumps)
		if not ok then allOk = false; M.realPrint("  differs after a cut to " .. m) end
	end
	check(allOk, "every cut, then other frames: = built at once")
end

section("the timeline says how many frames a cut kept")
do
	local Timeline = __T3("engine/timeline")
	local t = Timeline.new()
	t:addColumn("X", "f64", 1)
	for i = 1, 100 do local k = t:append(); t:set("X", k, 1, i) end
	local v0 = t.version
	eq(t:keptSince(v0), math.huge, "no change: every frame kept")
	t:cut(80)
	eq(t:keptSince(v0), 80, "a cut: the frames before it")
	for _ = 1, 30 do t:append() end
	t:cut(90)
	eq(t:keptSince(v0), 80, "two cuts: the lower one")
	local v1 = t.version
	eq(t:keptSince(v1), math.huge, "from after the cuts: every frame")
	t:resize(50)
	eq(t:keptSince(v1), nil, "a resize: nothing known")
	eq(t:keptSince(v0), nil, "nor from before")
	local v2 = t.version
	for _ = 1, 40 do t:cut(t:count() - 1) end
	eq(t:keptSince(v2), nil, "too many changes since: nothing known")
end

tl.getList = nil
kitLoop:Disconnect()
finish()
