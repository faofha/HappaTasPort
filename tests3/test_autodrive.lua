-- ================================================================================================
-- TASpectrum 3.24, Auto Complete step 3: the follower's decisions (world/auto/drive): walking to each takeoff, lining
-- up only before tight moves, playing each move's recipe script (keys, Space, shift lock), landing, drift, stuck
-- (headless; the character is a small model: 16 studs/s walks, the jump's speed, gravity, the camera turning
-- with the pilot's strokes, the keys along the camera)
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
folder.Name = "AutoDriveWorld"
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
local G = body.ground or 3
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function plan(s, sPos, g, gPos)
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100))
	local search = Route.new(m, m.byPart[s], sPos, m.byPart[g], gPos, body, E.trajectory:world())
	search:run()
	return search.result
end

-- the model character: pos = the root; floors = the folder's parts (boxes); a TrussPart is climbed while walked into
local function newChar(pos, look)
	return { pos = pos, vy = 0, onFloor = true, climbing = false, look = look, locked = false, lockWant = {}, spaceWas = false }
end
local function floorUnder(c, oldY)
	for _, p in ipairs(folder:GetChildren()) do
		local h = p.Size / 2
		local t = top(p)
		if math.abs(c.pos.X - p.Position.X) <= h.X + 0.5 and math.abs(c.pos.Z - p.Position.Z) <= h.Z + 0.5
			and oldY - G >= t - 0.05 and c.pos.Y - G <= t + 1e-6 then return p, t end
	end
	return nil
end
local function trussNear(c)
	for _, p in ipairs(folder:GetChildren()) do
		if p:IsA("TrussPart") then
			local h = p.Size / 2
			if math.abs(c.pos.X - p.Position.X) <= h.X + 1.2 and math.abs(c.pos.Z - p.Position.Z) <= h.Z + 1.2
				and c.pos.Y - G < top(p) - 0.05 then return p end
		end
	end
	return nil
end
-- one frame: the drive's command moves the model
local function stepChar(c, cmd, dt)
	-- (the camera turns towards cmd.look as the pilot turns it (3.44: CamPlan.turn; a snap all the way); the keys go
	-- along the camera, as in Roblox with or without shift lock)
	if cmd.look then
		local want = flat(cmd.look)
		if want.Magnitude > 1e-6 then
			c.cam = c.cam or CamPlan.newTurn(CamPlan.yawOf(c.look))
			c.cam.yaw = CamPlan.yawOf(c.look)
			if cmd.camSeed then c.cam = CamPlan.newTurn(c.cam.yaw, cmd.camSeed) end
			if cmd.snap then c.cam.yaw, c.cam.turning = CamPlan.yawOf(want), false else CamPlan.turn(c.cam, CamPlan.yawOf(want), dt, cmd.exact) end
			c.look = CamPlan.dir(c.cam.yaw)
		end
	end
	-- (shift lock follows the wanted state two frames later)
	table.insert(c.lockWant, cmd.shiftLock == true)
	if #c.lockWant > 2 then c.locked = table.remove(c.lockWant, 1) end
	local move = Sim.keyDir(cmd.w, cmd.a, cmd.s, cmd.d, c.look)
	local tr = trussNear(c)
	if tr and move.Magnitude > 0 and move:Dot(flat(tr.Position - c.pos)) > 0 then
		c.climbing, c.onFloor, c.vy = true, false, 0
		c.pos = c.pos + Vector3.new(0, 0.7 * 16 * dt, 0)
		if c.pos.Y - G >= top(tr) then c.pos = Vector3.new(tr.Position.X, top(tr) + G, tr.Position.Z); c.climbing, c.onFloor = false, true end
		return
	end
	c.climbing = false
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
-- runs the drive to an event; returns the char, the last command, the phases seen (joined), and a per-frame log
local function drive(d, c, dt, maxT, onFrame)
	local phases, log, cmd = {}, {}, nil
	local t = 0
	while t < (maxT or 10) do
		cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked, dt = dt })
		if phases[#phases] ~= d.phase then phases[#phases + 1] = d.phase end
		log[#log + 1] = { t = t, w = cmd.w, a = cmd.a, d = cmd.d, s = cmd.s, space = cmd.space, lock = cmd.shiftLock, pos = c.pos, phase = d.phase, look = c.look, index = d.index }
		if onFrame then onFrame(c, cmd, t) end
		if cmd.event then break end
		stepChar(c, cmd, dt)
		t = t + dt
	end
	return c, cmd, table.concat(phases, "|"), log
end

section("walk to the spot")
do
	local s = part("S", Vector3.new(40, 1, 40), Vector3.new(0, Y, 0))
	local r = plan(s, Vector3.new(-5, top(s), 0), s, Vector3.new(5, top(s), 3))
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-5, top(s) + G, 0), Vector3.new(10, 0, 3).Unit)
	local _, cmd, phases, log = drive(d, c, 1 / 60, 3)
	eq(log[1].w, true, "facing the spot: W held at once")
	eq(cmd.event, "arrived", "arrives")
	check(#log < 60, "in under a second (" .. #log .. " frames)")
	eq(cmd.w, false, "W let go on arrival")
	eq(phases, "walk", "one walk")
	clear()
end

section("turning before walking")
do
	local s = part("S", Vector3.new(40, 1, 40), Vector3.new(0, Y, 0))
	local r = plan(s, Vector3.new(-5, top(s), 0), s, Vector3.new(5, top(s), 0))
	local d = Drive.new(r.steps, body)
	local cmd = d:update({ pos = Vector3.new(-5, top(s) + G, 0), onFloor = true, look = Vector3.new(-1, 0, 0), dt = 1 / 60 })
	eq(cmd.w or cmd.a or cmd.d or cmd.s, false, "looking away: no keys (no walking backwards), just the turn")
	near(flat(cmd.look).Unit:Dot(Vector3.new(1, 0, 0)), 1, 1e-6, "asks to look at the spot")
	clear()
end

-- (S and G with a 4-stud gap along +X: an easy running jump)
local function jumpCourse(gap)
	local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(8, 1, 8), Vector3.new(8 + gap, Y, 0))
	return s, g, plan(s, Vector3.new(-2, top(s), 0), g, Vector3.new(8 + gap + 2, top(g), 0))
end

section("an easy jump isn't stopped for")
do
	local s, g, r = jumpCourse(4)
	eq(r.steps[1].tight, false, "the planner says easy")
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local _, cmd, phases, log = drive(d, c, 1 / 60, 6)
	eq(cmd.event, "arrived", "arrives on G")
	check(not phases:find("lineup"), "no line-up (" .. phases .. ")")
	check(phases:find("script") ~= nil and phases:find("air") ~= nil, "script then air (" .. phases .. ")")
	local wOff = false
	for _, l in ipairs(log) do
		if l.index == 1 and l.phase ~= "air" and l.t > 0.1 and not l.w then wOff = true end
	end
	check(not wOff, "W never let go before the jump")
	check(Floors.inside({ c = g.Position, hu = 4, hv = 4, normal = Vector3.yAxis, y = top(g), u = Vector3.xAxis, v = Vector3.zAxis }, c.pos, -1) or math.abs(c.pos.X - g.Position.X) < 4.5, "standing on G")
	clear()
end

section("a tight jump lines up")
do
	local s, g, r = jumpCourse(4)
	r.steps[1].tight = true
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(0, 0, 1))
	local still, lined = 0, false
	local _, cmd, phases = drive(d, c, 1 / 60, 8, function(ch, cm)
		if d.phase == "lineup" then
			lined = true
			if not cm.w then still = still + 1 / 60 end
		end
	end)
	eq(cmd.event, "arrived", "arrives")
	check(lined and phases:find("lineup") ~= nil, "lines up (" .. phases .. ")")
	check(still >= Drive.SETTLE - 1e-6, "stood still at least SETTLE (" .. string.format("%.2f", still) .. ")")
	clear()
end

section("the script's timing: a late jump, Space held TAP")
do
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	-- (a late recipe by hand: W along dir, Space 0.1 s after the takeoff)
	local late = { name = "late", p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
		script = { { t = 0, move = rec.dir }, { t = 0.1, move = rec.dir, tap = true } } }
	st.recipes, st.index, st.tight = { late }, 1, false
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local t0, sFrom, sTo, pressAt = nil, nil, nil, nil
	drive(d, c, 1 / 60, 6, function(ch, cm, t)
		if d.phase == "script" and not t0 then t0 = t end
		if cm.space and not sFrom then sFrom = t; pressAt = (ch.pos - rec.p):Dot(rec.dir) end
		if sFrom and not cm.space and not sTo then sTo = t end
	end)
	check(t0 ~= nil and sFrom ~= nil, "script ran and Space pressed")
	near((sFrom or 0) - (t0 or 0), 0.1, 1 / 60 + 1e-6, "Space 0.1 s after the takeoff")
	near((sTo or 0) - (sFrom or 0), Drive.TAP, 1 / 60 + 1e-6, "held TAP seconds")
	near(pressAt or -99, 16 * 0.1, 0.4, "the clock starts at the takeoff: Space 1.6 studs past it")
	clear()
end

section("letting go of W at its time")
do
	local s, g, r = jumpCourse(3)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	local let = { name = "let", p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
		script = { { t = 0, move = rec.dir, tap = true }, { t = 0.2 } } }
	st.recipes, st.index = { let }, 1
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local t0, wOff = nil, nil
	drive(d, c, 1 / 60, 6, function(ch, cm, t)
		if (d.phase == "script" or d.phase == "air") and not t0 then t0 = t end
		if t0 and d.index == 1 and not cm.w and not wOff then wOff = t end
	end)
	near((wOff or 0) - (t0 or 0), 0.2, 1 / 60 + 1e-6, "W let go 0.2 s after the takeoff")
	clear()
end

section("a wrap's toward points")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(3, Y, 0))
	part("Block", Vector3.new(2, 12, 6), Vector3.new(0, Y + 6.5, 0))
	local r = plan(a, Vector3.new(-5, top(a), 0), b, Vector3.new(5, top(b), 0))
	eq(r.steps[1].kind, "wrap", "a wrap")
	local rec = r.steps[1].recipes[r.steps[1].index]
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-5, top(a) + G, 0), Vector3.new(1, 0, 0))
	local looks = {}
	local _, cmd = drive(d, c, 1 / 60, 6, function(ch, cm)
		if d.phase == "script" or d.phase == "air" then looks[#looks + 1] = flat(cm.look).Unit end
	end)
	local turned = false
	for i = 2, #looks do if looks[i]:Dot(looks[1]) < 0.9 then turned = true end end
	check(turned, "the look follows the corners")
	eq(rec.lock == true, false, "a plain wrap (plain wraps come first)")
	clear()
end

section("a shift-lock wrap")
do
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	local side = Vector3.new(0, 0, 1)
	local lock = { name = "wrap lock", p = rec.p, dir = rec.dir, run = true, aim = rec.aim, lock = true, technique = true,
		script = { { t = 0, toward = rec.aim, tap = true, face = side } } }
	st.recipes, st.index, st.tight = { lock }, 1, true
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local wantedBefore, scriptBeforeLock, keysOk, lookOk, wantAfter = false, false, true, true, nil
	local _, cmd = drive(d, c, 1 / 60, 8, function(ch, cm, t)
		if d.phase == "lineup" and cm.shiftLock then wantedBefore = true end
		if (d.phase == "script") and not ch.locked then scriptBeforeLock = true end
		if d.phase == "script" and ch.locked then
			local w, a2, s2, d2 = Sim.keysFor(flat(rec.aim - ch.pos).Unit, side)
			if cm.w ~= w or cm.a ~= a2 or cm.s ~= s2 or cm.d ~= d2 then keysOk = false end
			if flat(cm.look).Unit:Dot(side) < 0.999 then lookOk = false end
		end
		if d.index == 2 and wantAfter == nil then wantAfter = cm.shiftLock end
	end)
	check(wantedBefore, "shift lock wanted in the line-up")
	check(not scriptBeforeLock, "the script waits for shift lock")
	check(keysOk, "keys from Sim.keysFor")
	check(lookOk, "the camera stays on the facing")
	eq(wantAfter, false, "shift lock off after the landing")
	eq(cmd.event, "arrived", "arrives")
	clear()
end

section("a climb")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 11, 2), Vector3.new(4, Y + 5, 0), "TrussPart")
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(8, Y + 10, 0))
	local r = plan(a, Vector3.new(-2, top(a), 0), g, Vector3.new(9, top(g), 0))
	check(r.steps[1].kind == "climb", "the route climbs (" .. r.steps[1].kind .. ")")
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(a) + G, 0), Vector3.new(1, 0, 0))
	local _, cmd, phases = drive(d, c, 1 / 60, 10)
	eq(cmd.event, "arrived", "climbs and arrives (" .. tostring(cmd.reason) .. ", " .. phases .. ", " .. tostring(c.pos) .. ", step " .. d.index .. ")")
	check(c.pos.Y > top(g), "up on G")
	clear()
end

section("a rung ladder: a touch on the top rung's edge isn't a missed landing (3.27)")
do
	-- (live 2026-12-15: after the step-over the body touched down for a frame on the top rung's edge, short of the
	-- tower, then walked on; the follower called it a missed landing and replanned with no floor under it)
	local a = part("A", Vector3.new(12, 1, 8), Vector3.new(-4, Y, 0))
	local b = part("B", Vector3.new(6, 14, 6), Vector3.new(4.5, Y + 7.5, 0))
	for k = 0, 12 do part("Rung" .. k, Vector3.new(0.4, 0.3, 2), Vector3.new(1.3, Y + 1.35 + k, 0)) end
	local r = plan(a, Vector3.new(-6, top(a), 0), b, Vector3.new(5, top(b), 0))
	check(r and r.steps[1] and r.steps[1].ladder ~= nil, "a ladder climb")
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-6, top(a) + G, 0), Vector3.new(1, 0, 0))
	local stage, cmd = "ground", nil
	local t, touched = 0, false
	while t < 10 do
		cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked, dt = 1 / 60 })
		if cmd.event then break end
		if stage == "ground" then
			stepChar(c, cmd, 1 / 60)
			if c.pos.X >= 0.6 and cmd.w then stage = "climb" end
		elseif stage == "climb" then
			c.climbing, c.onFloor = true, false
			c.pos = Vector3.new(0.67, c.pos.Y + 0.7 * 16 / 60, 0)
			if c.pos.Y >= Y + 13.5 + 2 then stage, c.climbing = "touch", false end
		elseif stage == "touch" then
			-- (one frame on the top rung's edge, then on: W walks onto the tower)
			c.onFloor, touched, stage = true, true, "over"
		elseif stage == "over" then
			c.onFloor = false
			if cmd.w then c.pos = c.pos + Vector3.new(16 / 60, 0, 0) end
			if c.pos.X > 1.8 then c.pos, c.onFloor, stage = Vector3.new(c.pos.X, top(b) + G, 0), true, "on" end
		else
			stepChar(c, cmd, 1 / 60)
		end
		t = t + 1 / 60
	end
	check(touched, "it touched the top rung's edge")
	eq(cmd and cmd.event, "arrived", "walks on and arrives (" .. tostring(cmd and cmd.reason) .. ", " .. tostring(c.pos) .. ")")
	-- (let go half way up and back on A's floor at the ladder's foot: that is a missed landing)
	d = Drive.new(r.steps, body)
	c = newChar(Vector3.new(-6, top(a) + G, 0), Vector3.new(1, 0, 0))
	stage, t = "ground", 0
	while t < 10 do
		cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked, dt = 1 / 60 })
		if cmd.event then break end
		if stage == "ground" then
			stepChar(c, cmd, 1 / 60)
			if c.pos.X >= 0.6 and cmd.w then stage = "climb" end
		elseif stage == "climb" then
			c.climbing, c.onFloor = true, false
			c.pos = Vector3.new(0.67, c.pos.Y + 0.7 * 16 / 60, 0)
			if c.pos.Y >= Y + 8 then stage, c.climbing = "fall", false end
		elseif stage == "fall" then
			c.pos = Vector3.new(0.4, top(a) + G, 0)
			c.onFloor, stage = true, "down"
		end
		t = t + 1 / 60
	end
	eq(cmd and cmd.event, "replan", "fell off half way: replan")
	eq(cmd and cmd.reason, "missed the landing", "missed the landing")
	clear()
end

section("missed landing")
do
	local s, g, r = jumpCourse(4)
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	part("Beside", Vector3.new(80, 1, 80), Vector3.new(0, Y - 20, 0))
	local blown = 0
	local _, cmd = drive(d, c, 1 / 60, 6, function(ch)
		if d.phase == "air" and blown < 10 then ch.pos = ch.pos + Vector3.new(0, 0, 0.6); blown = blown + 1 end -- (blown sideways off G)
	end)
	eq(cmd.event, "replan", "replan")
	eq(cmd.reason, "missed the landing", "reason")
	eq(cmd.w, false, "keys let go")
	clear()
end

section("no circling and no walking back (3.27)")
do
	-- (W held while the camera turns walks a curve about 2.5 studs wide: a spot close and to the side was circled or
	-- overshot and walked back to. Now W waits until the camera points near enough to the spot)
	local function pathOf(spot, look)
		local s = part("S", Vector3.new(30, 1, 30), Vector3.new(0, Y, 0))
		local steps = { { kind = "walk", from = nil, to = nil, p = Vector3.new(0, top(s), 0), q = Vector3.new(spot.X, top(s), spot.Z), time = 0 } }
		local d = Drive.new(steps, body)
		local c = newChar(Vector3.new(0, top(s) + G, 0), look)
		local len, last = 0, c.pos
		local _, cmd = drive(d, c, 1 / 60, 4, function(ch) len = len + flat(ch.pos - last).Magnitude; last = ch.pos end)
		clear()
		return cmd.event, len
	end
	for _, case in ipairs({ { Vector3.new(0, 0, 1.6), "1.6 studs to the side" }, { Vector3.new(-2, 0, 0), "2 studs behind" },
		{ Vector3.new(1.5, 0, 2.5), "close, ahead and to the side" } }) do
		local ev, len = pathOf(case[1], Vector3.new(1, 0, 0))
		eq(ev, "arrived", case[2] .. ": arrives")
		check(len <= case[1].Magnitude + 0.5, case[2] .. ": a straight walk, no curve or way back (" .. string.format("%.2f", len) .. " studs for " .. string.format("%.2f", case[1].Magnitude) .. ")")
	end
	-- (an easy jump's run-in: joined where the character already is on its line, not 2 studs back at the run-up point)
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	local side = Vector3.new(-rec.dir.Z, 0, rec.dir.X)
	local startAt = rec.p - rec.dir * 0.8 + side * 1.4
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(startAt.X, top(s) + G, startAt.Z), rec.dir)
	local minAlong = math.huge
	local _, cmd = drive(d, c, 1 / 60, 6, function(ch)
		if d.index == 1 and d.phase == "approach" then minAlong = math.min(minAlong, (ch.pos - rec.p):Dot(rec.dir)) end
	end)
	eq(cmd.event, "arrived", "beside the takeoff: arrives")
	check(minAlong >= -0.8 - 0.3, "beside the takeoff: no walk back to the run-up point (" .. string.format("%.2f", minAlong) .. ")")
	clear()
end

section("a shift-lock run-in doesn't flip keys back and forth (3.27)")
do
	-- (side on with shift lock only 8 key directions exist: steering at a point ahead flipped between the straight key
	-- and a diagonal every few frames as the body drifted. Now it corrects only past CORRECT studs off the line, until
	-- back within CORRECT_DONE)
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	local face = Vector3.new(-rec.dir.Z, 0, rec.dir.X)
	local lock = { name = "wrap lock", p = rec.p - rec.dir * 1, dir = rec.dir, run = true, aim = rec.aim, lock = true, technique = true,
		script = { { t = 0, toward = rec.aim, tap = true, face = face } } }
	st.recipes, st.index, st.tight = { lock }, 1, true
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-3, top(s) + G, 0), Vector3.new(1, 0, 0))
	local flips, last, worst = 0, nil, 0
	local _, cmd = drive(d, c, 1 / 60, 8, function(ch, cm)
		if d.index == 1 and d.phase == "approach" and d.leg == 2 then
			ch.pos = ch.pos + face * 0.1 -- (a steady drift, like the real body's)
			local key = tostring(cm.w) .. tostring(cm.a) .. tostring(cm.s) .. tostring(cm.d)
			if last and key ~= last then flips = flips + 1 end
			last = key
			local along = (ch.pos - lock.p):Dot(lock.dir)
			worst = math.max(worst, flat((ch.pos - lock.p) - lock.dir * along).Magnitude)
		end
	end)
	check(flips <= 2, "few key changes on the run-in (" .. flips .. ")")
	check(worst <= Drive.CORRECT + 0.25, "kept near the line (two frames of this drift) (" .. string.format("%.2f", worst) .. ")")
	clear()
end

section("drift and stuck")
do
	local s = part("S", Vector3.new(60, 1, 60), Vector3.new(0, Y, 0))
	local r = plan(s, Vector3.new(-20, top(s), 0), s, Vector3.new(20, top(s), 0))
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-20, top(s) + G, 0), Vector3.new(1, 0, 0))
	local pushed = false
	local _, cmd = drive(d, c, 1 / 60, 4, function(ch, cm, t)
		if t > 0.5 and not pushed then ch.pos = ch.pos + Vector3.new(0, 0, 4); pushed = true end
	end)
	eq(cmd.event, "replan", "pushed 4 studs off: replan")
	eq(cmd.reason, "drifted off the route", "reason")
	d = Drive.new(r.steps, body)
	c = newChar(Vector3.new(-20, top(s) + G, 0), Vector3.new(1, 0, 0))
	local start = c.pos
	_, cmd = drive(d, c, 1 / 60, 4, function(ch) ch.pos = start end) -- (held in place: a wall)
	eq(cmd.event, "replan", "held in place: replan")
	eq(cmd.reason, "stuck", "reason")
	clear()
end

section("long and short frames")
do
	for _, dt in ipairs({ 1 / 30, 1 / 240 }) do
		local s, g, r = jumpCourse(4)
		local st = r.steps[1]
		local rec = st.recipes[st.index]
		st.recipes, st.index = { { name = "tap", p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
			script = { { t = 0, move = rec.dir, tap = true } } } }, 1
		local d = Drive.new(r.steps, body)
		local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
		local held = 0
		local _, cmd = drive(d, c, dt, 6, function(ch, cm) if cm.space then held = held + dt end end)
		check(held >= Drive.TAP - dt - 1e-6, string.format("dt %.4f: Space held %.3f s", dt, held))
		eq(cmd.event, "arrived", string.format("dt %.4f: arrives", dt))
		clear()
	end
end

section("events stay")
do
	local s = part("S", Vector3.new(40, 1, 40), Vector3.new(0, Y, 0))
	local r = plan(s, Vector3.new(-1, top(s), 0), s, Vector3.new(0, top(s), 0))
	local d = Drive.new(r.steps, body)
	local p = Vector3.new(0, top(s) + G, 0)
	local cmd = d:update({ pos = p, onFloor = true, look = Vector3.xAxis, dt = 1 / 60 })
	eq(cmd.event, "arrived", "already there")
	cmd = d:update({ pos = p, onFloor = true, look = Vector3.xAxis, dt = 1 / 60 })
	eq(cmd.event, "arrived", "and it stays")
	eq(cmd.w or cmd.space or false, false, "no keys after it")
	clear()
end

section("Space let go once the jump took: no truss grabbed and jumped off (PR 2)")
do
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	st.recipes, st.index = { { name = "tap", p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
		script = { { t = 0, move = rec.dir, tap = true } } } }, 1
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local pressed, inAir, cmd = false, 0, nil
	local t = 0
	while t < 6 do
		cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked,
			dt = 1 / 240, jumped = not c.onFloor })
		if cmd.space then
			pressed = true
			if not c.onFloor then inAir = inAir + 1 end
		end
		if cmd.event then break end
		stepChar(c, cmd, 1 / 240)
		t = t + 1 / 240
	end
	check(pressed, "Space pressed for the jump")
	eq(inAir, 0, "never held once the character left the floor")
	eq(cmd.event, "arrived", "arrives")
	clear()
end

section("a retry starts the move again, lined up (PR 2)")
do
	local s, g, r = jumpCourse(4)
	local d = Drive.new(r.steps, body)
	d:fail("replan", "missed the landing", { look = Vector3.xAxis })
	d:retry(1)
	eq(d.event, nil, "the event is gone")
	eq(d.index, 1, "the same move")
	eq(d.tightNow, true, "lined up this time")
	clear()
end

finish()
