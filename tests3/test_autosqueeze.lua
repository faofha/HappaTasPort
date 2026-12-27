-- ================================================================================================
-- TASpectrum 3.41, Auto Complete: squeezes past poles (world/auto/squeeze). The guide's cost, the truss face whose
-- climb reaches the top, a squeeze found where the straight jump hits a pole (smooth camera sweeps, shift lock), the
-- route searching without squeezes and trying the noted ones after, the follower's line and its correction event,
-- and Sim's `below` cut (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local Route = __T3("world/auto/route")
local Squeeze = __T3("world/auto/squeeze")
local Drive = __T3("world/auto/drive")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoSqueezeWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos, cls)
	local p = Instance.new(cls or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
body.frameSteps = { 1 }
local G = body.ground or 3
local function mapOf()
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-60, Y - 30, -60), Vector3.new(60, Y + 40, 60))
	m:findLadders()
	return m
end

section("the guide: what is left of it, plus LATERAL x how far off it")
do
	local g = Squeeze.guide({ Vector3.new(0, 5, 0), Vector3.new(10, 9, 0), Vector3.new(20, 0, 0) })
	near(g.len, 20, 1e-6, "two legs of 10, flat")
	near(Squeeze.cost(Vector3.new(15, 0, 0), g), 5, 1e-6, "half way down the second leg")
	near(Squeeze.cost(Vector3.new(0, 0, 0), g), math.min(20, 10 + 10 * Squeeze.LATERAL), 1e-6, "at its start: the cheaper leg")
	local one = Squeeze.guide({ Vector3.new(0, 0, 0), Vector3.new(10, 0, 0) })
	near(Squeeze.cost(Vector3.new(5, 3, 2), one), 5 + 2 * Squeeze.LATERAL, 1e-6, "2 off its middle (height left out)")
	local q = { goal = { at = Vector3.new(10, 0, 0), y = 5, climb = true }, guide = one }
	near(Squeeze.score(Vector3.new(5, 3, 0), q, false), 5 + 2 * 2, 1e-6, "a score counts the height short of the goal")
	check(Squeeze.score(Vector3.new(10.5, 9, 0), q, true) < -1, "climbing at the goal: below every other")
	check(Squeeze.score(Vector3.new(10.5, 12, 0), q, true) < Squeeze.score(Vector3.new(10.5, 9, 0), q, true), "higher is better")
	eq(Squeeze.score(Vector3.new(5, 9, 0), q, true) >= 0, true, "climbing away from the goal: a plain score")
	local bent = { goal = q.goal, guide = Squeeze.guide({ Vector3.new(0, 0, 0), Vector3.new(0, 0, 10), Vector3.new(10, 0, 0) }) }
	near(Squeeze.score(Vector3.new(1, 9, 9), bent, false), (Vector3.new(1, 0, 9) - Vector3.new(10, 0, 0)).Magnitude, 1e-6,
		"by the distance to the goal, not along the guide (beside its last leg's start)")
end

section("a nudge: a smooth camera offset, the jump a few frames off, the keys kept")
do
	local f0 = Vector3.new(1, 0, 0)
	local sc = {}
	for i = 0, 29 do
		local face = CFrame.Angles(0, math.rad(i * 2), 0):VectorToWorldSpace(f0)
		sc[#sc + 1] = { t = i / 60, face = face, move = face, key = "W", jump = (i >= 12 and i < 14) or nil, squeeze = true }
	end
	local seq = { 0.9, 0.1, 0.5, 0.95, 0.3, 0.7, 0.2, 0.6 }
	local n = 0
	local rand = function() n = n % #seq + 1 return seq[n] end
	local out = Squeeze.nudge(sc, 1, rand)
	check(#out >= 28 and #out <= 32, "about as many segments (" .. #out .. ")")
	local worst, prev, prevT = 0, nil, -1
	local ok = true
	for _, sg in ipairs(out) do
		if prev then worst = math.max(worst, math.deg(math.acos(math.clamp(prev:Dot(sg.face), -1, 1)))) end
		if sg.t < prevT then ok = false end
		prev, prevT = sg.face, sg.t
		if (sg.face - sg.move).Magnitude > 1e-6 then ok = false end
		if sg.key ~= "W" then ok = false end
	end
	check(ok, "in time order, keys kept, the move turned with the camera")
	check(worst < 2 + 2 * Squeeze.NUDGE_DEG * 1 / 6 + 0.5, string.format("still a sweep (%.2f degrees a frame at most)", worst))
	local jt
	for _, sg in ipairs(out) do if sg.jump then jt = sg.t break end end
	check(jt and math.abs(jt - 12 / 60) <= Squeeze.NUDGE_JUMP / 60 + 1e-9, "the jump within NUDGE_JUMP frames")
	local zero = Squeeze.nudge(sc, 0, rand)
	local same = #zero == #sc
	for i, sg in ipairs(zero) do if same and ((sg.face - sc[i].face).Magnitude > 1e-9 or math.abs(sg.t - sc[i].t) > 1e-9) then same = false end end
	check(same, "size 0: the same script")
end

section("a climb's goal: the face whose climb reaches the top")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 12, 2), Vector3.new(8, Y + 6, 0), "TrussPart") -- (top Y + 12)
	part("Cap", Vector3.new(2, 1, 2), Vector3.new(8, Y + 12.5, 0)) -- (a block on its top)
	-- (a slab over the face toward the takeoff (-X) stops the head there; the other faces are clear)
	part("Roof", Vector3.new(2, 1, 4), Vector3.new(6.2, Y + 10, 0))
	local m = mapOf()
	local cap = m.byPart[folder.Cap]
	local step = Moves.link(m.byPart[a], cap, m.byPart[a].c, body)
	eq(step and step.kind, "climb", "a climb to the block")
	local goal = step and Squeeze.goal(step, body, E.trajectory:world())
	check(goal ~= nil and goal.climb, "a truss goal")
	if goal then
		check(goal.n:Dot(Vector3.new(-1, 0, 0)) < 0.5, "not the face under the slab (n " .. tostring(goal.n) .. ")")
		near((goal.at - Vector3.new(8, 0, 0)).Magnitude, 1.55, 0.05, "just off a face")
	end
	clear()
end

section("Sim's below: cut once falling under it")
do
	part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local st = table.clone(body)
	st.pos, st.vel = Vector3.new(0, Y + 0.5 + G, 0), Vector3.zero
	st.onFloor, st.offTime, st.jumping, st.airJumped, st.state = true, 0, false, false, "Running"
	st.cf = CFrame.lookAt(Vector3.zero, Vector3.xAxis)
	local script = { { t = 0, move = Vector3.xAxis } }
	local pts, info = Sim.run(table.clone(st), { script = script }, E.trajectory:world(), { time = 2, every = 1 / 60, below = Y - 5 })
	check(info.cut, "cut")
	check(pts[#pts].Y >= Y - 5 - 2, "near the line (" .. string.format("%.2f", pts[#pts].Y) .. ")")
	check(pts.t[#pts] < 1.5, "early")
	local p2, i2 = Sim.run(table.clone(st), { script = script }, E.trajectory:world(), { time = 2, every = 1 / 60 })
	check(not i2.cut and p2[#p2].Y < Y - 20, "without it the fall goes on")
	clear()
end

section("a pole on the straight jump: a squeeze found with smooth camera sweeps")
local squeezeStep
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)) -- (x -3 .. 3)
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0)) -- (x 7 .. 13)
	part("Pole", Vector3.new(1, 30, 1), Vector3.new(5, Y + 10, 0))
	local m = mapOf()
	local step = Moves.link(m.byPart[a], m.byPart[b], Vector3.new(2, Y + 0.5, 0), body)
	check(step ~= nil, "a move")
	local list, sims = Squeeze.search(step, body, E.trajectory:world(), nil, 2.2, {})
	check(list and #list >= 1, "recipes (" .. tostring(sims) .. " sims)")
	local r = list and list[1]
	eq(r and r.score, -2, "the first got there in the sim")
	-- (3.5: the guides stop once its time is up)
	local late = { sliceEnd = math.huge, spent = 0 }
	local DEPTH, TIME = Squeeze.DEPTH, Squeeze.TIME
	local ways = { { points = { Vector3.new(5, Y, 4) } }, { points = { Vector3.new(5, Y, -4) } } }
	Squeeze.DEPTH, Squeeze.TIME = 1, -1
	local _, none = Squeeze.search(step, body, E.trajectory:world(), late, 2.2, ways)
	Squeeze.TIME = 5
	local _, some = Squeeze.search(step, body, E.trajectory:world(), late, 2.2, ways)
	Squeeze.DEPTH, Squeeze.TIME = DEPTH, TIME
	eq(none, 0, "no time: no guide")
	check(some > 0, "with time: them all (" .. some .. " sims)")
	eq(r and r.name, "squeeze", "named squeeze")
	check(r and r.squeeze and r.squeeze.goal and r.squeeze.guide, "it keeps its goal and guide (for corrections)")
	if r then
		-- (every turn is a sweep: at most OFFS / (DT / SWEEP) degrees a segment)
		local worst, prev = 0, nil
		for _, sg in ipairs(r.script) do
			if sg.face then
				if prev then worst = math.max(worst, math.deg(math.acos(math.clamp(prev:Dot(sg.face), -1, 1)))) end
				prev = sg.face
			end
		end
		check(worst <= 10.5, string.format("no snap: at most %.1f degrees a segment", worst))
		local pts = Recipes.run(step, r, body, E.trajectory:world())
		check(pts ~= nil, "Recipes.run lands it too (shift lock: the body faces the camera)")
	end
	squeezeStep = { step = step, r = r }
	clear()
end

section("a wall, not poles: no squeeze through it")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	part("Wall", Vector3.new(1, 30, 30), Vector3.new(5, Y + 10, 0))
	local m = mapOf()
	local step = Moves.link(m.byPart[a], m.byPart[b], Vector3.new(2, Y + 0.5, 0), body)
	local W0, D0 = Squeeze.WIDTH, Squeeze.DEPTH
	Squeeze.WIDTH, Squeeze.DEPTH = 4, 8
	local list = Squeeze.search(step, body, E.trajectory:world(), nil, 2.2, {})
	Squeeze.WIDTH, Squeeze.DEPTH = W0, D0
	local r = list and list[1]
	check(not (r and r.score == -2), "nothing gets there (" .. tostring(r and r.score) .. ")")
	check(not (r and r.pts and Squeeze.through(r.pts, E.trajectory:world())), "and the best never has its root in the wall")
	local inWall = { Vector3.new(0, Y + 3.5, 0), Vector3.new(5, Y + 10, 0), t = { 0, 0.1 } }
	eq(Squeeze.through(inWall, E.trajectory:world()), true, "a line with a point inside the wall: through")
	eq(Squeeze.through({ Vector3.new(0, Y + 3.5, 0), t = { 0 } }, E.trajectory:world()), false, "standing on A: not")
	clear()
end

section("the route: no squeeze while searching, the noted one tried after")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	-- (a wide pole and walls either side: 1.5 stud gaps, too narrow for a body facing its way (2 wide); threads and
	-- wraps left out, so only a squeeze (side on, shift lock) makes it)
	part("Pole", Vector3.new(1, 30, 3), Vector3.new(5, Y + 10, 0))
	part("WallL", Vector3.new(30, 30, 1), Vector3.new(5, Y + 10, 3.5))
	part("WallR", Vector3.new(30, 30, 1), Vector3.new(5, Y + 10, -3.5))
	local threads, wraps, search0 = Recipes.threads, Recipes.wraps, Squeeze.search
	Recipes.threads = function() return {} end
	Recipes.wraps = function() return {} end
	-- (the search itself is checked above; here a stand-in that counts its calls and gives a near miss with a line, the
	-- kind the route keeps as a try for the game)
	local calls = 0
	Squeeze.search = function(st)
		calls = calls + 1
		local line = { st.p + Vector3.new(0, G, 0), st.q + Vector3.new(0, G, 0), t = { 0, 0.6 } }
		return { { name = "squeeze", p = st.p, aim = st.q, dir = Vector3.xAxis, run = false, technique = true,
			script = { { t = 0, move = Vector3.xAxis, face = Vector3.zAxis, squeeze = true } }, score = 0.3, pts = line,
			squeeze = { goal = { at = Vector3.new(st.q.X, 0, st.q.Z), y = st.q.Y + G - 0.5 }, guide = Squeeze.guide({ st.p, st.q }) } } }, 1
	end
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local step = Moves.link(fa, fb, Vector3.new(-2, Y + 0.5, 0), body) -- (room to turn side on first)
	local pts = Moves.check(step, body, E.trajectory:world())
	eq(pts, nil, "no plain jump, thread or wrap")
	eq(step.squeezable, true, "noted as one a squeeze might make")
	eq(calls, 0, "and no squeeze searched")
	step.squeezable = nil
	step.noLock = true
	Moves.check(step, body, E.trajectory:world())
	eq(step.squeezable, nil, "without shift lock: not even noted")
	step.noLock, step.squeeze = nil, true
	local p2 = Moves.check(step, body, E.trajectory:world())
	eq(calls, 1, "asked for (step.squeeze): searched")
	check(p2 ~= nil and step.risky, "and kept as a try for the game")
	calls = 0
	local search = Route.new(m, fa, Vector3.new(-2, Y + 0.5, 0), fb, Vector3.new(10, Y + 0.5, 0), body, E.trajectory:world(), {})
	search:run(nil)
	eq(search.result.reached, false, "the search alone doesn't get there")
	check(search.squeezables and #search.squeezables >= 1, "it noted the move")
	eq(calls, 0, "none while searching")
	local ok = search:squeeze(nil)
	check(ok, "the squeeze made it")
	eq(calls, 1, "one search for it")
	search:run(nil)
	eq(search.result.reached, true, "the search again gets there")
	local kinds = {}
	for _, s in ipairs(search.result.steps) do kinds[#kinds + 1] = s.kind end
	local by
	for _, st in ipairs(search.result.steps) do if st.recipe == "squeeze" then by = st end end
	check(by ~= nil, "by the squeeze (" .. table.concat(kinds, " ") .. ")")
	check(by and by.risky and by.technique, "kept as a try for the game, lined up")
	eq(search:squeeze(nil), false, "nothing left to try after")
	Recipes.threads, Recipes.wraps, Squeeze.search = threads, wraps, search0
	clear()
end

section("in the game: a squeeze that never comes near is given up, a close one goes on (3.5)")
do
	local AC = __T3("world/autocomplete")
	local a, b = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)), part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	local function run(score)
		local rec = { squeeze = {}, script = { { t = 0, move = Vector3.xAxis, face = Vector3.zAxis, squeeze = true } } }
		local st = { kind = "jump", from = { part = a, c = a.Position }, to = { part = b, c = b.Position }, recipes = { rec }, index = 1, recipe = "squeeze" }
		local me = setmetatable({ E = setmetatable({ modes = { request = function() end }, tl = { n = 5 } }, { __index = E }), stepFrames = { 1 }, tries = {}, lastIndex = 1, stepFrame = 1,
			pilot = { releaseAll = function() end }, drive = { index = 1, steps = { st }, tryScore = score, retry = function() end } }, { __index = AC })
		me.rewindTo, me.go, me.setStatus = function() end, function() end, function() end
		local planned = nil
		me.replan = function(_, why) planned = why end
		for i = 1, 40 do
			me.tries = {}
			me:recover("missed the landing")
			if planned then return i, me:barLevel(st.from, st.to) end
		end
		return nil, me:barLevel(st.from, st.to)
	end
	local n, level = run(13)
	eq(n, 13, "13 studs off each time: 12 tries, then another way")
	eq(level, 2, "and not planned again")
	n, level = run(0.8)
	eq(n, nil, "0.8 studs off: it goes on trying")
	eq(level, 0, "and stays a move")
	clear()
end

section("the follower: the sim's line, and a correction when off it")
do
	local pts = { Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), Vector3.new(1, 0, 2), t = { 0, 0.1, 0.3 } }
	near((Drive.lineAt(pts, 0.05) - Vector3.new(0.5, 0, 0)).Magnitude, 0, 1e-6, "between its points")
	near((Drive.lineAt(pts, 0.2) - Vector3.new(1, 0, 1)).Magnitude, 0, 1e-6, "on the second leg")
	eq(Drive.lineAt(pts, 0.5), nil, "nothing past its end")
	local s0 = squeezeStep
	if s0 and s0.r then
		local step = table.clone(s0.step)
		step.recipes, step.index, step.technique, step.time = { s0.r }, 1, true, 2
		local d = Drive.new({ step }, body)
		d.phase, d.clock, d.fresh = "script", 0, true
		local r = s0.r
		local at = Drive.lineAt(r.pts, 0)
		local c = d:frame({ pos = at, onFloor = true, look = Vector3.xAxis, shiftLocked = true }, 1 / 60)
		check(c and c.event == nil, "on the line: keys (" .. tostring(c and c.event) .. " " .. tostring(c and c.reason) .. ")")
		check(d.tryScore ~= nil and d.tryScore < math.huge, "the try's score kept (" .. tostring(d.tryScore) .. ")")
		d.clock = 0.2
		local off = Drive.lineAt(r.pts, 0.2 + 1 / 60) + Vector3.new(0, 0, 1)
		c = d:frame({ pos = off, onFloor = true, look = Vector3.xAxis, shiftLocked = true }, 1 / 60)
		eq(c and c.event, "correct", "a stud off: a correction")
		check(c and c.off > 0.9, "how far off")
		local c2 = d:frame({ pos = off + Vector3.new(0, 0, 1), onFloor = true, look = Vector3.xAxis, shiftLocked = true }, 1 / 60)
		check(c2 and c2.event ~= "correct", "SQUEEZE_FIXES (" .. Drive.SQUEEZE_FIXES .. "): no more after that")
		-- (the rest replaced from now: the kept part, then the new script shifted to start at the clock)
		local new = { { t = 0, move = Vector3.zAxis, face = Vector3.zAxis, squeeze = true } }
		local line = { off, off + Vector3.new(0, 0, 1), t = { 0, 0.1 } }
		d:correct(new, line, r.squeeze, c.clock)
		local nr = d.rec
		check(nr ~= r, "a new recipe")
		eq(nr.t0, c.clock, "starting at the clock")
		local last = nr.script[#nr.script]
		near(last.t, c.clock, 1e-9, "the new script's first segment at the clock")
		for _, sg in ipairs(nr.script) do if sg ~= last then check(sg.t < c.clock, "older segments before it") break end end
		near(nr.pts.t[1], c.clock, 1e-9, "the line shifted too")
		eq(step.recipes[1], nr, "the step plays it from now")
	end
	clear()
end

finish()
