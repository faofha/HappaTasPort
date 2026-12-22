-- ================================================================================================
-- TASpectrum 3.43, Auto Complete: the follower plays what the planner simulated. The sim's script (world/trajectory/sim)
-- and the follower (world/auto/drive) with the pilot's camera (world/auto/pilot: CamPlan.turn) are run frame by frame
-- from the same places: the keys and the camera give the same walk every frame. Plus: the camera strokes, a wrap's
-- corners passed by position (the wall hug), the takeoff half a frame early, and the pilot's measured input lag
-- (headless; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local CamPlan = __T3("world/auto/camplan")
local Drive = __T3("world/auto/drive")
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local Pilot = __T3("world/auto/pilot")
local folder = Instance.new("Folder")
folder.Name = "AutoPlayWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local world = E.trajectory:world()
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- the sim's start for a recipe, as Recipes.run makes it, at 60 FPS
local function startOf(r, speed)
	local st = table.clone(body)
	st.pos = r.p + Vector3.new(0, G, 0)
	st.vel = r.dir * (speed or 16)
	st.cf = CFrame.lookAt(Vector3.zero, r.dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	st.frameSteps = { 4 }
	st.camSeed = CamPlan.seedOf(r.p)
	return st
end

-- runs the script in the sim with a trace; then the follower is asked, frame by frame from the sim's places, for its
-- keys and camera, and the pilot's spring turns the camera: the walk from those keys around that camera, against the
-- sim's. Returns the worst difference (studs a second of walk) and the frames compared
local function playMatches(step, r, time)
	local frames = {}
	local _, info = Sim.run(startOf(r), { script = r.script }, world, { time = time or 0.8, every = 1 / 60,
		trace = function(t, pos, move, yaw) frames[#frames + 1] = { t = t, pos = pos, move = move, yaw = yaw } end })
	step.recipes, step.index = { r }, 1
	local d = Drive.new({ step }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local cam = CamPlan.newTurn(CamPlan.yawOf(r.dir), CamPlan.seedOf(r.p))
	local worst, n = 0, 0
	for i, f in ipairs(frames) do
		local c = d:update({ pos = f.pos, onFloor = false, climbing = false, jumped = i > 1, look = CamPlan.dir(cam.yaw),
			shiftLocked = false, dt = 1 / 60, vy = 0 })
		if c.event then break end
		local before = cam.yaw
		if c.camSeed then cam = CamPlan.newTurn(cam.yaw, c.camSeed) end
		if c.snap then cam.yaw, cam.turning = CamPlan.yawOf(c.look), false else CamPlan.turn(cam, CamPlan.yawOf(c.look) or before, 1 / 60, c.exact) end
		local walk = Sim.keyDir(c.w, c.a, c.s, c.d, CamPlan.dir(cam.yaw))
		local diff = (walk - f.move).Magnitude
		if diff > worst then worst = diff end
		n = n + 1
	end
	return worst, n, info
end

-- a takeoff floor, a landing floor across a gap and a pole on the straight line between them
local function poleCourse()
	local a = part("A", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(10, 1, 10), Vector3.new(16, Y, 0))
	local pole = part("Pole", Vector3.new(1, 12, 1), Vector3.new(8, Y + 6, 0))
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	local step = { kind = "jump", from = fa, to = fb, p = Vector3.new(4, top(a), 0), q = Vector3.new(12, top(b), 0), time = 1 }
	return step, pole, a, b
end

section("the camera strokes (CamPlan.turn)")
do
	-- (one turn from still: its length, its bell-shaped speed, the end on the target)
	local function stroke(deg, dt, seed)
		local st, t = CamPlan.newTurn(0, seed or 777), 0
		local peak, back, steps = 0, false, {}
		while t < 3 do
			local y0 = st.yaw
			CamPlan.turn(st, math.rad(deg), dt)
			local v = (st.yaw - y0) / dt
			if v < -1e-9 then back = true end
			peak = math.max(peak, v)
			steps[#steps + 1] = v
			t = t + dt
			if not st.turning and math.abs(st.yaw - math.rad(deg)) < CamPlan.DONE then return t, peak, back, steps end
		end
		return t, peak, back, steps
	end
	local t90, p90, b90, v90 = stroke(90, 1 / 240)
	check(t90 >= 0.42 and t90 <= 0.495 * (1 + CamPlan.JITTER) + 2 / 240, "90 degrees in ~0.5 s, up to 8 % longer (" .. t90 .. " s)")
	check(not b90, "never turns back")
	check(math.deg(p90) < 360, "its peak under 360 degrees a second (" .. math.deg(p90) .. ")")
	check(v90[1] < p90 / 10 and v90[#v90] < p90 / 5, "a soft start and a soft stop (bell-shaped)")
	local t10 = stroke(10, 1 / 240)
	check(t10 >= 0.12 and t10 <= 0.17, "a small turn takes about STROKE_MIN (" .. t10 .. ")")
	-- (the dead zone: 1 degree off, no turn; exact: lined up anyway)
	local st = CamPlan.newTurn(0)
	CamPlan.turn(st, math.rad(1), 1 / 60)
	eq(st.yaw, 0, "1 degree off: the dead zone, no turn")
	for _ = 1, 30 do CamPlan.turn(st, math.rad(1), 1 / 60, true) end
	near(st.yaw, math.rad(1), CamPlan.DONE, "exact: lined up to within DONE")
	-- (the same seed: the same turn; another seed: another length)
	local a1, b1 = CamPlan.newTurn(0, 99), CamPlan.newTurn(0, 99)
	for _ = 1, 20 do CamPlan.turn(a1, 1.5, 1 / 60); CamPlan.turn(b1, 1.5, 1 / 60) end
	eq(a1.yaw, b1.yaw, "the same seed: the same strokes")
	local seen = {}
	for s0 = 1, 6 do
		local x = CamPlan.newTurn(0, s0 * 1000)
		CamPlan.turn(x, 1.5, 1 / 60)
		seen[string.format("%.6f", x.D)] = true
	end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	check(n > 1, "seeds draw different lengths")
	-- (a target that flips to the other side mid-stroke: it stops and holds still HOLD s)
	local f = CamPlan.newTurn(0)
	for _ = 1, 6 do CamPlan.turn(f, 1.5, 1 / 60) end
	local y = f.yaw
	CamPlan.turn(f, -1.5, 1 / 60)
	eq(f.turning, false, "a reversal stops the stroke")
	CamPlan.turn(f, -1.5, 1 / 60)
	eq(f.yaw, y, "and it holds still")
	for _ = 1, 30 do CamPlan.turn(f, -1.5, 1 / 60) end
	check(f.yaw < y, "then turns the other way")
	-- (the short way round)
	local c = CamPlan.newTurn(math.rad(170))
	for _ = 1, 60 do CamPlan.turn(c, math.rad(-170), 1 / 60) end
	near(math.abs(wrap(c.yaw - math.rad(-170))), 0, CamPlan.DONE, "170 to -170 goes 20 degrees through 180")
	eq(CamPlan.seedOf(Vector3.new(4, 200.5, 2)), CamPlan.seedOf(Vector3.new(4, 200.5, 2)), "a move's seed comes from its takeoff")
end

section("a plain jump: the follower's keys and camera walk where the sim walked")
do
	local step = poleCourse()
	folder.Pole:Destroy()
	local dir = Vector3.new(1, 0, 0)
	local turn = Vector3.new(0.6, 0, 0.8)
	-- (a jump, a pause in the keys, then a new way: the camera stays still in the pause, then turns with the spring)
	local r = { name = "test", p = step.p, aim = step.q, dir = dir, run = true,
		script = { { t = 0, move = dir, tap = true }, { t = 0.15 }, { t = 0.25, move = turn } } }
	local worst, n = playMatches(step, r, 0.7)
	check(n > 30, "compared " .. n .. " frames")
	near(worst, 0, 1e-6, "the same walk every frame (" .. worst .. ")")
	clear()
end

section("a wrap round a pole: the same walk every frame, and it goes round")
do
	local step, pole = poleCourse()
	local list = Recipes.wraps(step, body, pole)
	check(#list > 0, "wraps found")
	local plain = nil
	for _, r in ipairs(list) do if not r.lock then plain = r break end end
	check(plain ~= nil, "a plain (no shift lock) wrap")
	check(plain.script[2] and plain.script[2].pass ~= nil, "its corners after the first are passed by position (3.43)")
	local worst, n = playMatches(step, plain, 0.8)
	check(n > 30, "compared " .. n .. " frames")
	near(worst, 0, 1e-6, "the same walk every frame (" .. worst .. ")")
	clear()
end

section("the wall hug: a late body still goes round the wall's end")
do
	-- (a wall across the way, its end beside the straight line: the wrap goes round the end. A body later than planned
	-- (taking off a quarter stud back): by the clock the wrap turned for the far corner before reaching the near one and cut into the
	-- wall's end; passed by position (3.43) it goes round)
	-- (narrow floors: the takeoff and the landing on the line, so the wrap has to turn out and back in)
	local a = part("A", Vector3.new(10, 1, 2), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(10, 1, 2), Vector3.new(16, Y, 0))
	local wall = part("Wall", Vector3.new(1, 12, 21), Vector3.new(8, Y + 6, -9.5))
	local step = { kind = "jump", from = Floors.of(a, 89), to = Floors.of(b, 89), p = Vector3.new(4, top(a), 0),
		q = Vector3.new(12, top(b), 0), time = 1 }
	local r
	for _, w in ipairs(Recipes.wraps(step, body, wall)) do if not w.lock and #w.script >= 3 then r = w break end end
	check(r ~= nil, "a plain wrap round the end")
	if r then
		local function run(script, back)
			local st = startOf(r, 16)
			st.pos = st.pos - r.dir * back
			local pts, info = Sim.run(st, { script = script }, world, { time = 1, every = 1 / 240 })
			local best = math.huge
			for _, p in ipairs(pts) do
				local dz = p.Z - (wall.Position.Z + wall.Size.Z / 2)
				local dx = math.abs(p.X - wall.Position.X) - wall.Size.X / 2
				if p.Y < top(wall) + G then best = math.min(best, math.max(dx, dz)) end
			end
			return best, info
		end
		local byClock = {}
		for i, sg in ipairs(r.script) do
			local c = table.clone(sg)
			c.pass, c.along = nil, nil
			byClock[i] = c
		end
		local gapPass, infoPass = run(r.script, 0.25)
		local gapClock, infoClock = run(byClock, 0.25)
		check(gapPass > gapClock + 0.1, "passed by position keeps farther from the wall's end (" .. string.format("%.2f vs %.2f", gapPass, gapClock) .. ")")
		check(infoPass.wallPart ~= wall, "and doesn't hit it (by the clock: " .. tostring(infoClock.wallPart and infoClock.wallPart.Name) .. ")")
		local g16 = run(r.script, 0)
		check(g16 >= 0.5, "on time it goes round too (" .. string.format("%.2f", g16) .. ")")
	end
	clear()
end

section("the takeoff: half a frame early, and the measured lag ahead")
do
	local a = part("A", Vector3.new(30, 1, 10), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(10, 1, 10), Vector3.new(25, Y, 0))
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	local dir = Vector3.new(1, 0, 0)
	local step = { kind = "jump", from = fa, to = fb, p = Vector3.new(14, top(a), 0), q = Vector3.new(21, top(b), 0), time = 1 }
	local r = { name = "test", p = step.p, aim = step.q, dir = dir, run = true, script = { { t = 0, move = dir, tap = true } } }
	step.recipes, step.index = { r }, 1
	local function startsAt(x, lag)
		local d = Drive.new({ step }, body)
		d.phase, d.leg, d.lined, d.legFrom = "approach", 2, true, Vector3.new(x, top(a) + G, 0)
		local c = d:update({ pos = Vector3.new(x, top(a) + G, 0), vel = dir * 16, onFloor = true, look = dir, dt = 1 / 60, lag = lag })
		return c.space == true
	end
	local f = 16 / 60
	check(not startsAt(14 - 0.6 * f), "0.6 of a frame before the takeoff: not yet")
	check(startsAt(14 - 0.4 * f), "0.4 of a frame before: the jump (the frame's crossing, on average on the spot)")
	check(not startsAt(14 - 1.6 * f, 1), "with a 1 frame lag, 1.6 frames before: not yet")
	check(startsAt(14 - 1.4 * f, 1), "with a 1 frame lag, 1.4 frames before: the jump")
	check(startsAt(14 + 0.1), "past it: the jump")
	clear()
end

section("the pilot measures its keys' lag")
do
	local p = Pilot.new(E)
	eq(p:inputLag(), p.phone and 0 or 0, "0 until measured")
	if not p.phone then
		local fired = {}
		local uis = game:GetService("UserInputService")
		local stop = p:watch(function(k) fired[#fired + 1] = k end)
		local function cmd(w) return { w = w, a = false, s = false, d = false, space = false, shiftLock = false } end
		p:apply(cmd(true), 1 / 60)
		p:apply(cmd(true), 1 / 60)
		M.pressKey(Enum.KeyCode.W)
		eq(p:inputLag(), 1, "W seen a frame after the press: 1")
		eq(#fired, 0, "its own key isn't the user's")
		p:apply(cmd(false), 1 / 60)
		p:apply(cmd(true), 1 / 60)
		M.pressKey(Enum.KeyCode.W)
		near(p:inputLag(), 0.7, 1e-9, "the next one, seen at once, moves it 30 %")
		stop()
		p:releaseAll()
	end
end

finish()
