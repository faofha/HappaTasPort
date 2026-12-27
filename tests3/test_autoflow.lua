-- ================================================================================================
-- TASpectrum 3.44, Auto Complete keeps moving across spaced poles (world/auto/drive's flow, Recipes.flow): after a
-- landing on the next move's floor it runs on into that move, no walk back to a run-up point and no line-up stop; the
-- camera turns toward the next move before each landing (a `look` segment the sim checked), and the follower's keys
-- and camera still give the sim's walk every frame (headless; the character is a small model as in test_autodrive:
-- keys along the camera, the camera on the pilot's strokes; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Drive = __T3("world/auto/drive")
local Sim = __T3("world/trajectory/sim")
local CamPlan = __T3("world/auto/camplan")
local folder = Instance.new("Folder")
folder.Name = "AutoFlowWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the model character (test_autodrive's): keys along the camera, the camera on the pilot's strokes, Space jumps, gravity
local function newChar(pos, look) return { pos = pos, vy = 0, onFloor = true, look = look, spaceWas = false } end
local function floorUnder(c, oldY)
	for _, p in ipairs(folder:GetChildren()) do
		local h, t = p.Size / 2, top(p)
		if math.abs(c.pos.X - p.Position.X) <= h.X + 0.5 and math.abs(c.pos.Z - p.Position.Z) <= h.Z + 0.5
			and oldY - G >= t - 0.05 and c.pos.Y - G <= t + 1e-6 then return p, t end
	end
	return nil
end
local function stepChar(c, cmd, dt)
	if cmd.look and flat(cmd.look).Magnitude > 1e-6 then
		c.cam = c.cam or CamPlan.newTurn(CamPlan.yawOf(c.look))
		c.cam.yaw = CamPlan.yawOf(c.look)
		if cmd.camSeed then c.cam = CamPlan.newTurn(c.cam.yaw, cmd.camSeed) end
		if cmd.snap then c.cam.yaw, c.cam.turning = CamPlan.yawOf(cmd.look), false else CamPlan.turn(c.cam, CamPlan.yawOf(cmd.look), dt, cmd.exact) end
		c.look = CamPlan.dir(c.cam.yaw)
	end
	local move = Sim.keyDir(cmd.w, cmd.a, cmd.s, cmd.d, c.look)
	if cmd.space and not c.spaceWas and c.onFloor then c.vy, c.onFloor = 50 * Sim.JUMP_SCALE, false end
	c.spaceWas = cmd.space and true or false
	local old = c.pos
	if not c.onFloor then c.vy = c.vy - 196.2 * dt end
	c.pos = c.pos + move * 16 * dt + Vector3.new(0, c.onFloor and 0 or c.vy * dt, 0)
	if c.onFloor then
		local _, t = floorUnder(c, old.Y + 0.01)
		if not t then c.onFloor = false end
	else
		local _, t = floorUnder(c, old.Y)
		if t and c.vy <= 0 then c.pos, c.vy, c.onFloor = Vector3.new(c.pos.X, t + G, c.pos.Z), 0, true end
	end
end

-- a row of small poles, 2 studs across, `gap` studs apart, each a little to the side of the last (bend: studs)
local function poles(n, gap, bend)
	local list = {}
	for i = 0, n - 1 do
		list[#list + 1] = part("Pole" .. i, Vector3.new(2, 1, 2), Vector3.new(i * (2 + gap), Y, (i % 2) * (bend or 0)))
	end
	return list
end
-- (noLock: for a game without shift lock, played with W; else 3.5's: shift lock on, one key held, the camera beside the way)
local function plan(list, noLock)
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-50, Y - 60, -50), Vector3.new(200, Y + 60, 50))
	local a, b = list[1], list[#list]
	local search = Route.new(m, m.byPart[a], Vector3.new(a.Position.X, top(a), a.Position.Z), m.byPart[b],
		Vector3.new(b.Position.X, top(b), b.Position.Z), body, E.trajectory:world(), { noLock = noLock })
	search:run()
	return search.result
end
-- follows the route: on the ground the model above moves the body; each move's flight is played exactly as the sim
-- planned it (its points), so what is checked is the follower between moves. Returns the event, the frames on a pole
-- after a landing with no walking key held (a stop) before the last move, and the body
local function follow(r, list, noLock)
	local d = Drive.new(r.steps, body, noLock)
	local first = list[1]
	local c = newChar(Vector3.new(first.Position.X, top(first) + G, first.Position.Z), Vector3.new(1, 0, 0))
	local stops, landed, t, cmd = 0, false, 0, nil
	local locked = false
	local flying, airT = nil, 0
	while t < 15 do
		cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = false, look = c.look, shiftLocked = locked, dt = 1 / 60,
			jumped = not c.onFloor, vy = c.vy })
		if cmd.event then break end
		locked = cmd.shiftLock
		if landed and c.onFloor and d.index < #r.steps and not (cmd.w or cmd.a or cmd.s or cmd.d) and not flying then
			stops = stops + 1
		end
		local st = d.step
		if (d.phase == "script" or d.phase == "air") and st and st.points then
			if flying ~= st then flying, airT = st, 0 end
			airT = airT + 1 / 60
			local p = Drive.lineAt(st.points, airT)
			if p then
				c.pos, c.onFloor = p, false
			else
				local last = st.points[#st.points]
				local _, h = floorUnder({ pos = last }, last.Y + 1)
				c.pos, c.onFloor, c.vy, landed = Vector3.new(last.X, (h or last.Y - G) + G, last.Z), true, 0, true
			end
			-- (the camera still turns as the pilot turns it)
			if cmd.look and flat(cmd.look).Magnitude > 1e-6 then
				c.cam = c.cam or CamPlan.newTurn(CamPlan.yawOf(c.look))
				c.cam.yaw = CamPlan.yawOf(c.look)
				if cmd.camSeed then c.cam = CamPlan.newTurn(c.cam.yaw, cmd.camSeed) end
				if cmd.snap then c.cam.yaw, c.cam.turning = CamPlan.yawOf(cmd.look), false else CamPlan.turn(c.cam, CamPlan.yawOf(cmd.look), 1 / 60, cmd.exact) end
				c.look = CamPlan.dir(c.cam.yaw)
			end
		else
			flying = nil
			stepChar(c, cmd, 1 / 60)
		end
		t = t + 1 / 60
	end
	return cmd and cmd.event, stops, c
end

section("the route turns the camera before each landing")
do
	local list = poles(5, 5, 2)
	for _, noLock in ipairs({ false, true }) do
		local how = noLock and " (no shift lock)" or ""
		local r = plan(list, noLock)
		check(r and r.reached, "a route over the poles" .. how)
		local looks, chained = 0, 0
		for i = 1, #r.steps - 1 do
			local a, b = r.steps[i], r.steps[i + 1]
			if a.kind == "jump" and b.kind == "jump" and b.from == a.to then chained = chained + 1 end
			local last = a.script[#a.script]
			if last.look then
				looks = looks + 1
				check(last.t <= a.time + 1e-6, "move " .. i .. ": before the landing (" .. last.t .. " of " .. a.time .. " s)")
				local nx = b.recipes[b.index]
				near(last.look:Dot(noLock and nx.dir or nx.look), 1, 1e-3, "move " .. i .. ": to where the next one looks" .. how)
			end
		end
		check(chained >= 3, "jumps that chain (" .. chained .. ")" .. how)
		check(looks >= 2, "the turning ones look ahead (" .. looks .. ")" .. how)
	end
	clear()
end

section("no stop on the poles: it runs on into each jump")
do
	local list = poles(6, 5, 2)
	for _, noLock in ipairs({ false, true }) do
		local how = noLock and " (no shift lock)" or ""
		local r = plan(list, noLock)
		local ev, stops, c = follow(r, list, noLock)
		eq(ev, "arrived", "arrives" .. how)
		check(math.abs(c.pos.X - list[#list].Position.X) < 1.5, "on the last pole (" .. tostring(c.pos) .. ")" .. how)
		check(stops <= 2, "at most a frame or two without a key on the poles (" .. stops .. ")" .. how)
		-- (the follower before 3.44, for the record: it went back to a run-up point on each pole)
		Drive.FLOW = false
		local r2 = plan(list, noLock)
		local ev2, stops2 = follow(r2, list, noLock)
		Drive.FLOW = true
		eq(ev2, "arrived", "3.43's way arrives too" .. how)
		check(stops2 >= stops + 4 * 4, "but stood still on the poles (" .. stops2 .. " frames)" .. how)
	end
	clear()
end

section("a retry after a miss still lines up")
do
	local list = poles(3, 5, 0)
	local r = plan(list)
	local d = Drive.new(r.steps, body)
	d:retry(2)
	eq(d.flow, false, "no flow on a retry")
	eq(d.tightNow, true, "lined up")
	clear()
end

section("a look segment: the follower's keys and camera walk where the sim walked")
do
	local a = part("A", Vector3.new(30, 1, 10), Vector3.new(0, Y, 0))
	local dir, nd = Vector3.new(1, 0, 0), Vector3.new(0.6, 0, 0.8)
	local p0 = Vector3.new(0, top(a), 0)
	local script = { { t = 0, move = dir, tap = true }, { t = 0.2, move = dir, look = nd } }
	local st = table.clone(body)
	st.pos, st.vel, st.cf = p0 + Vector3.new(0, G, 0), dir * 16, CFrame.lookAt(Vector3.zero, dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped, st.state, st.spin, st.autoRotate = true, 0, false, false, "Running", 0, true
	st.floorNormal, st.frameSteps, st.camSeed = Vector3.yAxis, { 4 }, CamPlan.seedOf(p0)
	local frames = {}
	Sim.run(st, { script = script }, E.trajectory:world(), { time = 0.5, every = 1 / 60,
		trace = function(t, pos, move) frames[#frames + 1] = { pos = pos, move = move } end })
	local step = { kind = "jump", from = Floors.of(a, 89), to = Floors.of(a, 89), p = p0, q = p0 + dir * 8, time = 1 }
	step.recipes, step.index = { { name = "test", p = p0, aim = p0 + dir * 8, dir = dir, run = true, script = script } }, 1
	local d = Drive.new({ step }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local cam, worst, turned = CamPlan.newTurn(CamPlan.yawOf(dir), CamPlan.seedOf(p0)), 0, false
	for i, f in ipairs(frames) do
		local c = d:update({ pos = f.pos, onFloor = false, climbing = false, jumped = i > 1, look = CamPlan.dir(cam.yaw),
			shiftLocked = false, dt = 1 / 60, vy = 0 })
		if c.event then break end
		if c.camSeed then cam = CamPlan.newTurn(cam.yaw, c.camSeed) end
		CamPlan.turn(cam, CamPlan.yawOf(c.look), 1 / 60, c.exact)
		local walk = Sim.keyDir(c.w, c.a, c.s, c.d, CamPlan.dir(cam.yaw))
		worst = math.max(worst, (walk - f.move).Magnitude)
		if CamPlan.dir(cam.yaw):Dot(nd) > 0.9 then turned = true end
	end
	check(#frames > 20, "frames compared (" .. #frames .. ")")
	near(worst, 0, 1e-6, "the same walk every frame (" .. worst .. ")")
	check(turned, "the camera turned to the next way")
	clear()
end

section("landed on a damage brick with the camera still to turn: lined up, a miss there costs health (3.5)")
do
	-- (live, True Skill 308 > 309 > 311: run on 45 degrees off, past the block, 15 health lost)
	local dir = Vector3.new(1, 0, 0)
	local function enter(harm, look, tight)
		local from = { c = Vector3.new(0, Y, 0), hu = 3, hv = 3, u = Vector3.xAxis, v = Vector3.zAxis, normal = Vector3.yAxis, y = Y, harm = harm }
		local to = { c = Vector3.new(9, Y, 0), hu = 2, hv = 2, u = Vector3.xAxis, v = Vector3.zAxis, normal = Vector3.yAxis, y = Y }
		local rec = { name = "near", p = Vector3.new(2.5, Y, 0), aim = Vector3.new(8, Y, 0), dir = dir, run = true, script = { { t = 0, move = dir, tap = true } } }
		local before = { kind = "jump", from = to, to = from, p = Vector3.new(-9, Y, 0), q = Vector3.new(0, Y, 0), time = 0.6 }
		local step = { kind = "jump", from = from, to = to, p = rec.p, q = rec.aim, time = 0.6, recipes = { rec }, index = 1, tight = tight }
		local d = Drive.new({ before, step }, body)
		d:enter(2, { pos = Vector3.new(0.5, Y + G, 0.2), look = look, onFloor = true })
		return d.flow, d.tightNow
	end
	local side = Vector3.new(0.7, 0, 0.7).Unit
	eq(select(1, enter(nil, side)), true, "a plain platform: it runs on")
	eq(select(1, enter(5, dir)), true, "a damage brick, looking along the next jump: it runs on")
	local flow, tight = enter(5, side)
	eq(flow, false, "a damage brick, 45 degrees to turn: no running on")
	eq(tight, true, "lined up")
	flow, tight = enter(5, dir, true)
	check(flow == false and tight == true, "a tight jump off one: lined up whatever it looks at")
	eq(select(1, enter(nil, dir, true)), true, "a tight one off a plain platform: runs on, as before")
end

finish()
