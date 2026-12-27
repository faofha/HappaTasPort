-- ================================================================================================
-- TASpectrum 3.5: the TAS editor's edits (engine/editor): one frame or a range, the frames outside as they were,
-- keys, times, places, camera, animations, frames made longer, undo / redo (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local tl, ed = E.tl, E.editor
local Editor = __T3("engine/editor")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local W, A, D, SPACE, LMB = 23, 1, 4, 37, 96
local WALK, IDLE, DANCE2 = 2, 1, 8
local N = 40
-- 40 frames: W held 5 .. 20, Space tapped on 12, a wheel notch on 15; walking from frame 5, idle from 21
local function frames(noTimes)
	local out = {}
	local total = 0
	for i = 1, N do
		local ft = 0.01 + i * 0.0001
		total = math.round((total + ft) * 1e6) / 1e6
		local ev = {}
		if i == 5 then ev = { W } elseif i == 12 then ev = { SPACE, -SPACE } elseif i == 15 then ev = { 10001 } elseif i == 21 then ev = { -W } end
		local s, c = 0.6, 0.8
		out[i] = { FrameTime = ft, TotalTime = total, Cframe = { i, 5, -i, 1, 0, 0, 0, 1, 0, 0, 0, 1 },
			Velocity = { Linear = { 16, 0, i }, Angular = { 0, 1, 0 } }, State = 8,
			CamCframe = { i, 7 + 10 * s, -i + 10 * c, 1, 0, 0, 0, c, s, 0, -s, c }, Zoom = 10, ShiftLock = 0, Input = ev,
			MX = 100 + i, MY = 50, UVX = (100 + i) / 1000, UVY = 0.1, VX = i == 1 and 1000 or nil, VY = i == 1 and 500 or nil,
			Anim = { Pose = 1, JumpTime = 0, Speed = i >= 5 and i < 21 and 1.1 or 1,
				Anims = i == 1 and { { IDLE, 0 } } or i == 5 and { { WALK, 0.1 } } or i == 21 and { { IDLE, 0.1 } } or {},
				Time = not noTimes and math.round(i * 0.01 * 1000) / 1000 or nil } }
	end
	return out
end
local function create(noTimes)
	if E.mode ~= 1 then E.modes:request("idle") M.steps(4) end
	E.modes:setRun(frames(noTimes))
	E.modes:request("create")
	M.steps(4)
	ed:follow()
	ed.add = false
end
local function deep(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not deep(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end
-- the frames that aren't as they were (keys left out), "" when all are
local function differ(before, but)
	local now, out = tl:toV2All(), {}
	for i = 1, math.max(#before, #now) do
		local x, y = before[i] and table.clone(before[i]), now[i] and table.clone(now[i])
		for _, k in ipairs(but or {}) do if x then x[k] = nil end if y then y[k] = nil end end
		if not deep(x, y) then out[#out + 1] = i end
	end
	return table.concat(out, " ")
end
local function held(i) return E.inputs:describe(E.inputs:heldAt(tl, i)) end
local function go(f) E.modes:request("seek", { frame = f }) M.steps(1) end

section("when it can edit")
do
	local ok, why = ed:ready()
	eq(ok, false, "no run")
	check(why:find("no frames"), "and says so: " .. why)
	E.modes:setRun(frames())
	ok, why = ed:ready()
	check(not ok and why:find("Create"), "Idle: " .. tostring(why))
	eq((ed:write("zoom", "5")), false, "nothing is written then")
	create()
	eq(ed:ready(), true, "paused in Create")
	eq(select(1, ed:range()), N, "the frame shown")
	go(10)
	eq(table.concat({ ed:range() }, " "), "10 10", "it follows it")
end

section("one frame's position: the next frame stays, the camera comes along, the character is put there")
do
	local was = tl:toV2All()
	eq(ed:read("position"), "10, 5, -10", "its value")
	local ok, text = ed:write("position", "1, 1.5, 1")
	check(ok, text)
	eq(text, "Edited: Position (frame 10)", "what it did")
	eq(ed:read("position"), "1, 1.5, 1", "changed")
	eq(differ(was), "10", "only frame 10")
	local c = { tl:getN("CamCframe", 10) }
	near(c[1], 1, 1e-6, "the camera's x") near(c[2], 13 - 3.5, 1e-6, "y") near(c[3], 9, 1e-6, "z")
	near((E.char.hrp.Position - Vector3.new(1, 1.5, 1)).Magnitude, 0, 1e-3, "the character stands there")
	ed:write("position", ", 9,")
	eq(ed:read("position"), "1, 9, 1", "only y: the others left out")
	eq((ed:write("position", "1, 2")), false, "two numbers aren't a place")
	eq((ed:write("position", "1, x, 2")), false, "nor is a word")
	eq((ed:write("position", ", ,")), false, "nor nothing")
	eq((ed:write("position", "1, nan, 2")), false, "nor nan")
	eq(ed:read("position"), "1, 9, 1", "nothing changed by those")
	eq(ed:canUndo(), true, "it can be undone")
	check(ed:undo()) check(ed:undo())
	eq(differ(was), "", "undone twice: all as it was")
	eq(ed:canUndo(), false, "no more")
	check(ed:redo()) check(ed:redo())
	eq(ed:read("position"), "1, 9, 1", "redone")
	eq((ed:redo()), false, "no more to redo")
	ed:undo() ed:undo()
end

section("a range, set and added")
do
	local was = tl:toV2All()
	check(ed:setRange("12", "8"), "from and to, either way round")
	eq(table.concat({ ed:range() }, " "), "8 12", "in order")
	ed:write("velocity", "0, 50, 0")
	eq(differ(was), "8 9 10 11 12", "those frames")
	eq(tl:get("Lin", 12, 2), 50, "each has it") eq(tl:get("Lin", 12, 3), 0, "all of it")
	ed:undo()
	ed.add = true
	ed:write("velocity", "0, 50, 1")
	eq(tl:get("Lin", 9, 3), 10, "added to each frame's own") eq(tl:get("Lin", 12, 3), 13, "(12 + 1)")
	ed:write("position", "0, 1, 0")
	eq(table.concat({ tl:get("Cframe", 11, 1), tl:get("Cframe", 11, 2), tl:get("Cframe", 11, 3) }, " "), "11 6 -11", "moved up by one")
	ed.add = false
	ed:undo() ed:undo()
	eq(differ(was), "", "undone")
	ed:setRange(35, 900)
	eq(table.concat({ ed:range() }, " "), "35 40", "no further than the run")
	eq(ed:setRange("a", 2), false, "a word isn't a frame")
	ed:follow()
end

section("directions, in degrees")
do
	local was = tl:toV2All()
	go(10)
	eq(ed:read("rotation"), "0, 0, 0", "straight")
	ed:write("rotation", "0, 45, 10")
	eq(ed:read("rotation"), "0, 45, 10", "what was typed")
	eq(ed:read("position"), "10, 5, -10", "in place")
	ed:write("rotation", ", -170,")
	eq(ed:read("rotation"), "0, -170, 10", "one of them")
	eq(ed:read("cameraRotation"), "-36.87, 0, 0", "the camera looks down")
	ed:write("cameraRotation", "-36.87, 90, 0")
	eq(ed:read("cameraRotation"), "-36.87, 90, 0", "turned")
	local c = { tl:getN("CamCframe", 10) }
	near(c[1], 18, 2e-3, "it went round the head: x") near(c[2], 13, 2e-3, "y") near(c[3], -10, 2e-3, "z")
	eq(differ(was), "10", "one frame")
	ed:write("cameraPosition", "1, 2, 3")
	eq(ed:read("cameraPosition"), "1, 2, 3", "the camera's place on its own")
	for _ = 1, 4 do ed:undo() end
	eq(differ(was), "", "undone")
	ed:write("shiftLock", true)
	eq(ed:read("shiftLock"), "on", "shift lock on")
	ed:write("cameraRotation", "0, 0, 0")
	c = { tl:getN("CamCframe", 10) }
	near(c[1], 10, 2e-3, "round the head to its left (shift lock)") near(c[2], 7, 2e-3, "level") near(c[3], 0, 2e-3, "ten behind")
	ed:undo() ed:undo()
end

section("zoom: from further away, looking at the same place")
do
	local was = tl:toV2All()
	eq(ed:read("zoom"), "10", "its value")
	ed:write("zoom", "20")
	eq(ed:read("zoom"), "20", "set")
	local c = { tl:getN("CamCframe", 10) }
	near(c[2], 19, 1e-3, "6 up") near(c[3], 6, 1e-3, "8 back")
	eq(differ(was), "10", "one frame")
	ed:write("zoom", "-5")
	eq(ed:read("zoom"), "0", "never under 0")
	ed:undo() ed:undo()
	eq(differ(was), "", "undone")
end

section("frame time: the times after it are summed again")
do
	local was = tl:toV2All()
	eq(ed:read("frameTime"), "0.011", "its value")
	ed:write("frameTime", "0.05")
	eq(differ(was, { "TotalTime" }), "10", "one frame's length")
	near(tl:get("TotalTime", 10, 1), was[10].TotalTime + 0.039, 1e-9, "its own time")
	near(tl:get("TotalTime", N, 1), was[N].TotalTime + 0.039, 1e-9, "and the end's")
	eq(tl:get("TotalTime", 9, 1), was[9].TotalTime, "not before it")
	ed:undo()
	eq(differ(was), "", "undone")
	ed:write("frameTime", "0")
	eq(ed:read("frameTime"), "0.0001", "never 0")
	ed:undo()
end

section("keys: pressed on these frames only")
do
	local was = tl:toV2All()
	go(10)
	eq(ed:read("keys"), "W", "held there")
	check(ed:write("keys", "a space"))
	eq(held(9) .. "|" .. held(10) .. "|" .. held(11), "W|A Space|W", "one frame, the next as it was")
	eq(differ(was), "10 11", "(the next frame lets go again)")
	ed:undo()
	eq(differ(was), "", "undone")
	ed:setRange(10, 13)
	ed:write("keys", "none")
	local s = {}
	for i = 9, 14 do s[#s + 1] = held(i) end
	eq(table.concat(s, "|"), "W|-|-|-|-|W", "none held in the range")
	ed:undo()
	ed.add = true
	ed:write("keys", "D")
	eq(held(9) .. "|" .. held(10) .. "|" .. held(13) .. "|" .. held(14), "W|D W|D W|W", "added to what is held")
	eq(table.concat(tl:getList("Input", 12), " "), SPACE .. " " .. -SPACE, "a tap in the range stays")
	ed.add = false
	ed:undo()
	eq(ed:holds("W"), true, "W is held") eq(ed:holds("LMB"), false, "the left button isn't")
	ed:hold("W", false)
	eq(held(9) .. "|" .. held(10) .. "|" .. held(13) .. "|" .. held(14), "W|-|-|W", "let go")
	ed:undo()
	ed:setRange(18, 20)
	ed:hold("W", false)
	eq(held(17) .. "|" .. held(20) .. "|" .. held(21), "W|-|-", "it was let go on 21 anyway")
	eq(tl:getList("Input", 21), nil, "so nothing happens there now")
	ed:undo()
	ed:setRange(N, N)
	ed:write("keys", "lmb, shift")
	eq(held(N), "LShift LMB", "the last frame")
	ed:undo()
	ed:setRange(1, 3)
	ed:hold("A", true)
	eq(held(1) .. "|" .. held(3) .. "|" .. held(4), "A|A|-", "the first frame")
	ed:undo()
	local ok, why = ed:write("keys", "W foo")
	check(not ok and why:find("foo"), "an unknown key: " .. tostring(why))
	eq(differ(was), "", "all undone")
	-- (every range of the run, whatever is held: outside it nothing changes)
	local bad = 0
	local want = {}
	for i = 1, N do want[i] = held(i) end
	for a = 3, 23 do
		for b = a, 23, 3 do
			for _, id in ipairs({ "W", "Space", "D" }) do
				for _, down in ipairs({ true, false }) do
					ed:setRange(a, b)
					ed:hold(id, down)
					for i = 1, N do
						local set = E.inputs:heldAt(tl, i)
						local k = id == "W" and W or id == "D" and D or SPACE
						if i >= a and i <= b then
							if (set[k] == true) ~= down then bad = bad + 1 end
						elseif held(i) ~= want[i] then bad = bad + 1 end
					end
					ed:undo()
				end
			end
		end
	end
	eq(bad, 0, "any range, pressed or let go: right inside it, the same outside")
	eq(differ(was), "", "and undone")
	ed:follow()
end

section("mouse and wheel")
do
	local was = tl:toV2All()
	go(10)
	eq(ed:read("mouse"), "110, 50", "where it is")
	ed:write("mouse", "500, 250")
	eq(table.concat({ tl:getN("Mouse", 10) }, " "), "500 250 0.5 0.5", "moved, as a share of the window too")
	ed:write("mouse", ", 100")
	eq(ed:read("mouse"), "500, 100", "one of them")
	go(15)
	eq(ed:read("wheel"), "1", "a notch")
	ed:write("wheel", "-2")
	eq(table.concat(tl:getList("Input", 15), " "), "9998", "two down")
	ed:write("wheel", "0")
	eq(tl:getList("Input", 15), nil, "none")
	for _ = 1, 4 do ed:undo() end
	eq(differ(was), "", "undone")
end

section("state")
do
	go(10)
	eq(ed:read("state"), "Running", "its value")
	ed:write("state", "Climbing")
	eq(tl:get("State", 10, 1), Enum.HumanoidStateType.Climbing.Value, "set")
	eq(tl:get("State", 11, 1), 8, "the next one not")
	eq((ed:write("state", "Sleeping")), false, "not any word")
	ed:undo()
end

section("animation: dance2 at 1.2, a quarter as fast, over a range; what follows goes on as it was")
do
	local was = tl:toV2All()
	ed:setRange(10, 14)
	eq(ed:read("animation"), "walk", "walking")
	eq(ed:read("animTime"), "0.1", "its time") eq(ed:read("animSpeed"), "1.1", "its speed")
	ed:write("animation", "dance2")
	ed:write("animTime", "1.2")
	ed:write("animSpeed", "0.25")
	eq(ed:read("animation"), "dance2", "dancing")
	eq(ed:read("animTime"), "1.2", "from 1.2") eq(ed:read("animSpeed"), "0.25", "slowly")
	local t = 1.2
	for i = 11, 14 do
		t = t + tl:get("FrameTime", i, 1) * 0.25
		near(tl:getList("AnimTime", i), t, 2e-3, "frame " .. i .. " a quarter of its length on")
		eq(E.anim:stateAt(tl, i).number, DANCE2, "still dancing")
	end
	eq(E.anim:stateAt(tl, 15).number, WALK, "15 walks again") near(E.anim:stateAt(tl, 15).time, 0.15, 1e-9, "at its own time")
	eq(tl:get("AnimSpeed", 15, 1), 1.1, "at its own speed")
	eq(E.anim:stateAt(tl, 9).number, WALK, "9 as before")
	eq(differ(was), "10 11 12 13 14 15", "(15 starts the walk again)")
	for i = 16, N do if not deep(was[i], tl:toV2(i)) then check(false, "frame " .. i) end end
	go(12)
	eq(E.anim.current.GetState().currentAnimName, "dance2", "shown on the character")
	near(E.anim.current.GetState().currentTimePosition, tl:getList("AnimTime", 12), 1e-3, "at that time")
	go(16)
	eq(E.anim.current.GetState().currentAnimName, "walk", "walking after it")
	for _ = 1, 3 do ed:undo() end
	eq(differ(was), "", "undone")
	-- one frame
	ed:setRange(30, 30)
	ed:write("animation", "wave")
	eq(E.anim:stateAt(tl, 30).number, 10, "one frame waves")
	eq(E.anim:stateAt(tl, 31).number, IDLE, "the next is idle again") near(E.anim:stateAt(tl, 31).time, 0.31, 1e-9, "at its time")
	ed:undo()
	-- over another animation's start: gone with a new one, kept when only the speed changes
	ed:setRange(18, 24)
	ed:write("animSpeed", "2")
	eq(E.anim:stateAt(tl, 20).number, WALK, "the speed alone: walking") eq(E.anim:stateAt(tl, 21).number, IDLE, "then idle, as it was")
	near(E.anim:stateAt(tl, 21).time, 0.21, 1e-9, "from its own time") near(E.anim:stateAt(tl, 22).time, 0.21 + 2 * tl:get("FrameTime", 22, 1), 2e-3, "twice as fast on")
	ed:undo()
	ed:write("animation", "dance2")
	eq(E.anim:stateAt(tl, 23).number, DANCE2, "a new one over all of them") eq(E.anim:stateAt(tl, 25).number, IDLE, "then what played there")
	ed:undo()
	eq((ed:write("animation", "sleep")), false, "one it has")
	eq(differ(was), "", "undone")
end

section("animation in an older run, without saved times")
do
	create(true)
	local was, wanted = tl:toV2All(), {}
	for i = 1, N do wanted[i] = E.anim:stateAt(tl, i) end
	ed:setRange(8, 10)
	ed:write("animation", "dance2")
	local bad = 0
	for i = 1, N do
		local st = E.anim:stateAt(tl, i)
		if (i < 8 or i > 10) and (st.number ~= wanted[i].number or math.abs(st.time - wanted[i].time) > 1e-3) then bad = bad + 1 end
	end
	eq(bad, 0, "the frames around it play as before")
	eq(E.anim:stateAt(tl, 9).number, DANCE2, "it dances in between")
	ed:undo()
	eq(differ(was), "", "undone")
	create()
end

section("frames long: a frame three times")
do
	local was = tl:toV2All()
	go(12)
	eq(ed:read("framesLong"), "1", "once")
	local marker = tl:getList("Input", 12)
	check(ed:write("framesLong", "3"))
	eq(tl:count(), N + 2, "two frames more")
	eq(E.frame, 12, "the same frame shown")
	for i = 12, 14 do eq(tl:get("Cframe", i, 1), 12, "frame " .. i .. " is it") end
	eq(tl:get("Cframe", 15, 1), 13, "then the next one")
	eq(tl:getList("Input", 12), marker, "the tap once") eq(tl:getList("Input", 13), nil, "not again")
	eq(held(20), "W", "keys after it as they were") eq(held(23), "-", "let go two frames later")
	near(tl:get("TotalTime", N + 2, 1), was[N].TotalTime + 2 * was[12].FrameTime, 1e-9, "the run is longer")
	near(tl:getList("AnimTime", 14), 0.12 + 2 * 1.1 * was[12].FrameTime, 2e-3, "its animation goes on")
	eq(E.anim:stateAt(tl, 23).number, IDLE, "the next animation two frames later")
	ed:undo()
	eq(differ(was), "", "undone")
	ed:redo()
	eq(tl:count(), N + 2, "redone")
	ed:undo()
	go(30)
	ed:setRange(5, 6)
	ed:write("framesLong", "4")
	eq(tl:count(), N + 6, "a range: each of them")
	eq(E.frame, 36, "the frame shown moved along")
	eq(table.concat({ ed:range() }, " "), "5 12", "the range is all of them now")
	eq(held(4) .. "|" .. held(5) .. "|" .. held(12), "-|W|W", "W pressed once")
	ed:undo()
	eq(E.frame, 30, "and back")
	eq(differ(was), "", "undone")
	eq((ed:write("framesLong", "0")), false, "not 0")
	eq((ed:write("framesLong", "9999999")), false, "nor more than a run can have")
	ed:follow()
end

section("undo after recording on, or another run")
do
	create()
	go(10)
	ed:write("zoom", "15")
	go(20)
	E.modes:request("unpause")
	M.steps(6)
	eq((ed:write("zoom", "3")), false, "not while recording")
	E.modes:request("pause")
	M.steps(3)
	check(tl:count() > 20, "recorded on from frame 20")
	eq(ed:canUndo(), true, "frame 10 is still there")
	ed:undo()
	eq(tl:get("Zoom", 10, 1), 10, "undone")
	ed:redo()
	go(5)
	E.modes:request("unpause")
	M.steps(6)
	E.modes:request("pause")
	M.steps(3)
	eq(ed:canUndo(), false, "recorded over: nothing to undo")
	go(3)
	ed:write("zoom", "15")
	E.modes:setRun(frames())
	eq(ed:canUndo(), false, "another run")
end

section("saved, unsaved; played in Test")
do
	create()
	E.persist.mark = { count = tl:count(), version = tl.version, edits = tl.edits or 0 }
	eq(E.persist:dirty(), false, "as saved")
	ed:setRange(10, 30)
	ed:write("animation", "dance2")
	eq(E.persist:dirty(), true, "an edit is unsaved")
	E.modes:request("test")
	local seen = false
	for _ = 1, 20 do
		M.step(1 / 60)
		local c = E.anim.current.GetState()
		if E.mode == 3 and E.frame >= 12 and E.frame < 29 and c.currentAnimName == "dance2" then seen = true end
	end
	check(seen, "Test dances")
	eq((ed:write("zoom", "3")), false, "not while testing")
end

section("the fields")
for _, f in ipairs(Editor.FIELDS) do
	check(f.label and f.section and (f.kind ~= "choice" or #f.options > 5), f.key .. " is described")
end
eq(ed:stamp() == ed:stamp(), true, "stamp stays while nothing changes")
finish()
