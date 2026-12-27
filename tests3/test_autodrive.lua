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
-- (noLock: as planned for a game without shift lock; look: where the camera looks at the start)
local function plan(s, sPos, g, gPos, noLock, look)
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100))
	local search = Route.new(m, m.byPart[s], sPos, m.byPart[g], gPos, body, E.trajectory:world(), { noLock = noLock, yaw = look and CamPlan.yawOf(look) })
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
	local r = plan(s, Vector3.new(-5, top(s), 0), s, Vector3.new(5, top(s), 0), true)
	local d = Drive.new(r.steps, body, true)
	local cmd = d:update({ pos = Vector3.new(-5, top(s) + G, 0), onFloor = true, look = Vector3.new(-1, 0, 0), dt = 1 / 60 })
	eq(cmd.w or cmd.a or cmd.d or cmd.s, false, "looking away: no keys (no walking backwards), just the turn")
	near(flat(cmd.look).Unit:Dot(Vector3.new(1, 0, 0)), 1, 1e-6, "asks to look at the spot")
	eq(cmd.shiftLock, false, "no shift lock")
	-- (3.5: in shift lock the body can go any way it faces: the keys at once, the camera beside the way with D held)
	r = plan(s, Vector3.new(-5, top(s), 0), s, Vector3.new(5, top(s), 0))
	d = Drive.new(r.steps, body)
	cmd = d:update({ pos = Vector3.new(-5, top(s) + G, 0), onFloor = true, look = Vector3.new(-1, 0, 0), dt = 1 / 60 })
	eq(cmd.shiftLock, true, "shift lock from the start")
	check(cmd.s and not (cmd.w or cmd.a or cmd.d), "looking away: S held, no wait")
	near(flat(cmd.look).Unit:Dot(Vector3.new(0, 0, -1)), 1, 1e-6, "asks to look a quarter turn left of the way: D goes along it")
	cmd = d:update({ pos = Vector3.new(-5, top(s) + G, 0), onFloor = true, look = Vector3.new(0, 0, -1), dt = 1 / 60 })
	check(cmd.d and not (cmd.w or cmd.a or cmd.s), "there: D alone")
	clear()
end

-- (S and G with a 4-stud gap along +X: an easy running jump; look: as plan's)
local function jumpCourse(gap, look)
	local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(8, 1, 8), Vector3.new(8 + gap, Y, 0))
	return s, g, plan(s, Vector3.new(-2, top(s), 0), g, Vector3.new(8 + gap + 2, top(g), 0), nil, look)
end

section("an easy jump isn't stopped for")
do
	local s, g, r = jumpCourse(4, Vector3.xAxis)
	eq(r.steps[1].tight, false, "the planner says easy")
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local _, cmd, phases, log = drive(d, c, 1 / 60, 6)
	eq(cmd.event, "arrived", "arrives on G")
	check(not phases:find("lineup"), "no line-up (" .. phases .. ")")
	check(phases:find("script") ~= nil and phases:find("air") ~= nil, "script then air (" .. phases .. ")")
	local wOff = false
	for _, l in ipairs(log) do
		if l.index == 1 and l.phase ~= "air" and l.t > 0.1 and not (l.w or l.a or l.s or l.d) then wOff = true end
	end
	check(not wOff, "the keys never let go before the jump")
	check(Floors.inside({ c = g.Position, hu = 4, hv = 4, normal = Vector3.yAxis, y = top(g), u = Vector3.xAxis, v = Vector3.zAxis }, c.pos, -1) or math.abs(c.pos.X - g.Position.X) < 4.5, "standing on G")
	clear()
end

section("an easy jump right in front, the camera looking elsewhere: turned first (3.5)")
do
	-- (live, True Skill 309 > 311: 79 degrees left to turn as the run-in began, and the jump went past the block)
	local s, g, r = jumpCourse(4)
	eq(r.steps[1].tight, false, "the planner says easy")
	for _, look in ipairs({ Vector3.new(0.2, 0, 1).Unit, Vector3.new(-1, 0, 0) }) do
		local d = Drive.new(r.steps, body)
		local rec = r.steps[1].recipes[r.steps[1].index]
		local c = newChar(Vector3.new(rec.p.X - Drive.RUNUP, top(s) + G, rec.p.Z), look)
		local _, cmd, phases, log = drive(d, c, 1 / 60, 6)
		eq(cmd.event, "arrived", "arrives on G")
		check(phases:find("lineup") ~= nil, "lined up (" .. phases .. ")")
		local off = 0
		for _, l in ipairs(log) do
			if l.phase == "script" or l.phase == "air" then off = math.max(off, math.deg(math.acos(math.clamp(flat(l.look).Unit:Dot(rec.look), -1, 1)))) end
		end
		check(off <= 10, string.format("%.0f degrees off at most from the takeoff on", off))
	end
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
	local st = r.steps[1]
	eq(st.recipes[st.index].lock, true, "in shift lock (3.5: those come first)")
	for i, x in ipairs(st.recipes) do if not x.lock then st.index = i break end end
	local rec = st.recipes[st.index]
	check(rec ~= nil and not rec.lock, "a plain wrap")
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-5, top(a) + G, 0), Vector3.new(1, 0, 0))
	local looks = {}
	local _, cmd = drive(d, c, 1 / 60, 6, function(ch, cm)
		if d.phase == "script" or d.phase == "air" then looks[#looks + 1] = flat(cm.look).Unit end
	end)
	local turned = false
	for i = 2, #looks do if looks[i]:Dot(looks[1]) < 0.9 then turned = true end end
	check(turned, "the look follows the corners")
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
	eq(wantAfter, true, "3.5: shift lock stays on after the landing")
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

section("arrived means standing there: not while falling past the spot, not on a floor far under it (3.5)")
do
	local s = part("S", Vector3.new(40, 1, 40), Vector3.new(0, Y, 0))
	local q = Vector3.new(5, top(s), 0)
	local function walk() return Drive.new({ { kind = "walk", from = nil, to = nil, p = Vector3.new(0, top(s), 0), q = q, time = 0 } }, body) end
	local look = Vector3.xAxis
	local d = walk()
	local ev, t = nil, 0
	while not ev and t < 2 do
		t = t + 1 / 60
		ev = d:update({ pos = q + Vector3.new(0.1, G - 100 * t * t, 0), onFloor = false, look = look, dt = 1 / 60, vy = -100 * t }).event
	end
	check(ev == "replan" and d.event.reason == "fell", "falling past it: fell (" .. tostring(ev) .. " " .. tostring(d.event and d.event.reason) .. ")")
	d = walk()
	local c = d:update({ pos = q + Vector3.new(0.1, G - 12, 0), onFloor = true, look = look, dt = 1 / 60, vy = 0 })
	check(c.event == "replan" and c.reason == "fell", "standing 12 studs under it: fell")
	d = walk()
	eq(d:update({ pos = q + Vector3.new(0.1, G + 0.3, 0), onFloor = true, look = look, dt = 1 / 60, vy = 0 }).event, "arrived", "standing there: arrived")
	clear()
end

section("along a damage brick in hops: Space at speed, the last one stopped in the air to come down at the spot (3.5)")
do
	local s = part("S", Vector3.new(60, 1, 4), Vector3.new(0, Y, 0))
	local q = Vector3.new(25, top(s), 0)
	local function go(hops)
		local d = Drive.new({ { kind = "walk", from = nil, to = nil, p = Vector3.new(0, top(s), 0), q = q, time = 0, hops = hops } }, body)
		local pos, vy, vx, floor = Vector3.new(0, top(s) + G, 0), 0, 0, true
		local jumps, minLeft, t, ev, steps = 0, math.huge, 0, nil, 0
		while not ev and t < 4 do
			local c = d:update({ pos = pos, onFloor = floor, look = Vector3.xAxis, dt = 1 / 60, vy = vy, vel = Vector3.new(vx, vy, 0) })
			ev = c.event
			if c.space and floor then
				jumps, vy, floor = jumps + 1, 53, false
				minLeft = math.min(minLeft, q.X - pos.X)
			end
			if floor then steps = steps + 1 end
			vx = c.w and math.min(16, vx + 4) or math.max(0, vx - 4)
			if not floor then vy = vy - 196.2 / 60 end
			pos = pos + Vector3.new(vx / 60, floor and 0 or vy / 60, 0)
			if not floor and pos.Y <= top(s) + G then pos, vy, floor = Vector3.new(pos.X, top(s) + G, 0), 0, true end
			t = t + 1 / 60
		end
		return ev, jumps, minLeft, pos, steps
	end
	local ev, jumps, left, pos, steps = go(true)
	eq(ev, "arrived", "arrives")
	eq(jumps, 3, "three hops over 25 studs")
	check(left >= Drive.HOP_LEFT and left < 9, "the last a short one (" .. string.format("%.1f", left) .. " studs left)")
	check(math.abs(pos.X - 25) <= 0.7, "at the spot (" .. string.format("%.2f", pos.X) .. ")")
	local ev2, j2, _, _, steps2 = go(nil)
	check(ev2 == "arrived" and j2 == 0, "an ordinary floor: walked")
	check(steps < steps2 / 4, "hardly any time on it (" .. steps .. " / " .. steps2 .. " frames)")
	-- (one frame: x studs before the spot at a speed, on the floor or in a hop)
	local function keys(x, v, hopping)
		local d = Drive.new({ { kind = "walk", p = Vector3.new(0, top(s), 0), q = q, time = 0, hops = true } }, body)
		if hopping then
			local c = d:update({ pos = Vector3.new(0, top(s) + G, 0), onFloor = true, look = Vector3.xAxis, dt = 1 / 60, vy = 0, vel = Vector3.new(16, 0, 0) })
			check(c.space, "(a hop)")
		end
		return d:update({ pos = Vector3.new(q.X - x, top(s) + G + (hopping and 2 or 0), 0), onFloor = not hopping, look = Vector3.xAxis, dt = 1 / 60, vy = 0, vel = Vector3.new(v, 0, 0) })
	end
	eq(keys(12, 5).space, false, "too slow yet: no hop")
	eq(keys(12, 15).space, true, "at speed: a hop")
	eq(keys(3, 16).space, false, "not worth one")
	eq(keys(1.5, 16, true).w, true, "in the air, 1.5 studs to go: on")
	eq(keys(1.1, 16, true).w, false, "1.1 studs to go: let go, the air stops it over the spot")
	eq(keys(1.1, 6, true).w, true, "slower: later")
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

section("a coyote jump (late tap) keeps Space held TAP after the jump took (3.5)")
do
	-- (live: a jump started while already falling off the edge, Space let go as it took: one push, rose 5.9 studs, not
	-- 7.5 as a player's held 0.1 s tap did; the sim holds it TAP_HOLD)
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	st.recipes, st.index = { { name = "thread", late = 0.1, p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
		script = { { t = 0, move = rec.dir }, { t = 0.1, move = rec.dir, tap = true } } } }, 1
	st.tight = false
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local first, last = nil, nil
	local t = 0
	while t < 3 do
		-- (as live: walking off the edge is still Running (coyote time); the jump took once Space was pressed in the air)
		local cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked,
			dt = 1 / 240, jumped = first ~= nil and not c.onFloor })
		if cmd.space then first = first or t; last = t end
		if cmd.event then break end
		stepChar(c, cmd, 1 / 240)
		t = t + 1 / 240
	end
	check(first ~= nil, "Space pressed")
	check(first and last and last - first >= Drive.TAP - 2 / 240 - 1e-6, string.format("held %.3f s", (last or 0) - (first or 0)))
	clear()
end

section("walked off an edge: Space before Roblox starts the fall, not only when planned (3.5)")
do
	-- (live, 240 FPS: planned 0.12 s after the edge, the key one frame after Running had become Freefall: 10 tries in a row
	-- fell. The jump works while the time off the floor, counted from the last frame on it, is at most 0.125)
	local function run(hz, tapAt, lag)
		local s, g, r = jumpCourse(4)
		local st = r.steps[1]
		local rec = st.recipes[st.index]
		st.recipes, st.index = { { name = "sampled", late = 0.1, fine = true, p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
			script = { { t = 0, move = rec.dir }, { t = tapAt, move = rec.dir, tap = true } } } }, 1
		st.tight = false
		local d = Drive.new(r.steps, body)
		local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
		local off, first, t = nil, nil, 0
		while t < 3 do
			local cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked,
				dt = 1 / hz, jumped = false, lag = lag })
			if not c.onFloor and d.phase == "air" then off = off or d.clock end
			if cmd.space then first = first or d.clock end
			if cmd.event or (off and d.clock - off > 0.3) then break end
			stepChar(c, cmd, 1 / hz)
			t = t + 1 / hz
		end
		clear()
		return off, first
	end
	for _, hz in ipairs({ 60, 165, 240 }) do
		for _, lag in ipairs({ 0, 2 }) do
			local off = run(hz, 9, lag)
			-- (off: the first frame the follower sees it off the floor, that frame's evaluation is the third since the last on it)
			local _, at = run(hz, off + 0.115, lag)
			local count = at and at - off + (3 + lag) / hz or 9
			check(count <= 0.125 + 1e-6, string.format("%d FPS, lag %d: off for %.3f s when Roblox sees the key", hz, lag, count))
			check(count > 0.125 - 1.5 / hz, string.format("%d FPS, lag %d: and no earlier than it has to (%.3f)", hz, lag, count))
			local _, soon = run(hz, off + 0.03, lag)
			check(soon and math.abs(soon - off - 0.03) <= 1 / hz + 1e-6, hz .. " FPS: a jump planned in time comes when planned")
			local _, far = run(hz, off + 0.17, lag)
			check(not far or math.abs(far - off - 0.17) <= 1 / hz + 1e-6, hz .. " FPS: one planned long after it is no jump off the edge")
		end
	end
end

section("a line that winds between walls jumps when planned, not some frames before (3.5)")
do
	-- (live, 200 FPS, 35 jumps: pressed two frames early the body went up 0.01 s before the sim's, and came down half a stud lower)
	for _, hz in ipairs({ 60, 165, 240 }) do
		for _, lag in ipairs({ 0, 2 }) do
			local s, g, r = jumpCourse(4)
			local st = r.steps[1]
			local rec = st.recipes[st.index]
			local path = { rec.p, rec.p + rec.dir * 6, rec.p + rec.dir * 12 }
			local yaw = math.atan2(rec.dir.X, rec.dir.Z)
			path.at = { yaw, yaw }
			local T = 0.08
			st.recipes, st.index = { { name = "sampled", late = T, fine = true, p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
				script = { { t = 0, path = path, side = 0 }, { t = T, path = path, side = 0, tap = true } } } }, 1
			st.tight = false
			local d = Drive.new(r.steps, body)
			local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
			local first, t = nil, 0
			while t < 3 and not first do
				local cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked,
					dt = 1 / hz, jumped = false, lag = lag, vel = c.vel })
				if cmd.space then first = d.clock end
				if cmd.event then break end
				stepChar(c, cmd, 1 / hz)
				t = t + 1 / hz
			end
			clear()
			check(first ~= nil and first >= T - 1e-6 and first < T + 1 / hz + 1e-6,
				string.format("%d FPS, lag %d: planned at %.3f, pressed at %s", hz, lag, T, tostring(first)))
		end
	end
end

section("a tap lasts its whole time when a turn starts right after it (3.5)")
do
	-- (live, 165 FPS: the tap at 0.050 s, the next leg at 0.052 s: no frame was in between, Space was never pressed and
	-- the character walked off the bar, 10 tries in a row)
	for _, hz in ipairs({ 60, 165, 240 }) do
		local s, g, r = jumpCourse(4)
		local st = r.steps[1]
		local rec = st.recipes[st.index]
		st.recipes, st.index = { { name = "sampled", late = 0.05, p = rec.p, dir = rec.dir, run = true, aim = rec.aim,
			script = { { t = 0, move = rec.dir }, { t = 0.05, move = rec.dir, tap = true }, { t = 0.052, move = rec.dir } } } }, 1
		st.tight = false
		local d = Drive.new(r.steps, body)
		local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
		local first, last, t = nil, nil, 0
		while t < 3 do
			local cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked,
				dt = 1 / hz, jumped = first ~= nil and not c.onFloor })
			if cmd.space then first = first or t; last = t end
			if cmd.event then break end
			stepChar(c, cmd, 1 / hz)
			t = t + 1 / hz
		end
		check(first ~= nil and last - first >= Drive.TAP - 2 / hz - 1e-6, hz .. " FPS: held " .. tostring(first and last - first))
		clear()
	end
end

section("a sampled jump: slipped off the takeoff onto a part under it: fell, not jumped from there (3.5)")
do
	local s, g, r = jumpCourse(4)
	local st = r.steps[1]
	local rec = st.recipes[st.index]
	st.recipes, st.index = { { name = "sampled", sampled = true, late = 0, p = rec.p, dir = rec.dir, run = false, aim = rec.aim,
		script = { { t = 0, move = rec.dir, tap = true } } } }, 1
	local function try(drop)
		local d = Drive.new(r.steps, body)
		local pos = Vector3.new(rec.p.X, top(s) + G - drop, rec.p.Z)
		local ev, space = nil, false
		for _ = 1, 480 do
			local cmd = d:update({ pos = pos, onFloor = true, climbing = false, look = rec.dir, shiftLocked = false, dt = 1 / 240 })
			if cmd.space then space = true end
			if cmd.event then ev = cmd break end
			if space then break end
		end
		return ev, space
	end
	local ev, space = try(7)
	check(ev and ev.reason == "fell" and not space, "7 studs under: " .. tostring(ev and ev.reason) .. ", Space " .. tostring(space))
	ev, space = try(0.4)
	check(ev == nil and space, "low in the hip spring only: it jumps: " .. tostring(ev and ev.reason))
	-- (live: standing 2.5 studs down a ramp from the takeoff near its top: called "fell" before it had moved)
	local ramp = part("Ramp", Vector3.new(20, 1, 4), Vector3.zero)
	ramp.CFrame = CFrame.new(200, Y + 10, 0) * CFrame.Angles(0, 0, math.rad(35))
	local f = Floors.of(ramp, 45)
	st.from = f
	st.recipes[1].p = Vector3.new(204, Floors.heightAt(f, 204, 0), 0)
	local function on(x, under)
		local d = Drive.new(r.steps, body)
		return d:update({ pos = Vector3.new(x, Floors.heightAt(f, x, 0) + G - under, 0), onFloor = true, climbing = false,
			look = rec.dir, shiftLocked = false, dt = 1 / 240 })
	end
	local cmd = on(200, 0)
	check(cmd.event == nil, "further down the ramp it stands on: not fallen (" .. tostring(cmd.reason) .. ")")
	eq(on(200, 7).reason, "fell", "under the ramp: fell")
	clear()
end

section("a corner landing: down low past b's edge, then the hip spring stands it up: not a miss (3.5)")
do
	-- (live, Tower of True Skill: Landed on Plastic with the root 0.4 past the block's corner and 1.5 low; Roblox lifts it
	-- onto the block over the next frames, the sim too. Judged on that first frame it was called a miss and rewound)
	local function corner(rise)
		local s, g, r = jumpCourse(4)
		local d = Drive.new(r.steps, body)
		local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
		local t, cmd = 0, nil
		while t < 6 and d.phase ~= "air" do
			cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = c.climbing, look = c.look, shiftLocked = c.locked, dt = 1 / 60 })
			if cmd.event then break end
			stepChar(c, cmd, 1 / 60)
			t = t + 1 / 60
		end
		local ev = nil
		for i = 1, 60 do
			local y = top(g) + G - 1.5 + (rise and math.min(1.5, i * 0.15) or 0)
			cmd = d:update({ pos = Vector3.new(7.6, y, 0), onFloor = true, look = Vector3.xAxis, dt = 1 / 60 })
			if cmd and cmd.event then ev = cmd.event; break end
			if d.index > 1 then ev = "next"; break end
		end
		clear()
		return ev
	end
	local ev = corner(true)
	check(ev == "arrived" or ev == "next", "stood up on b's corner: landed (" .. tostring(ev) .. ")")
	eq(corner(false), "replan", "still low past the edge after the wait: a miss")
end

section("a touchdown somewhere else: the keys go on, a miss only when it is still standing there (3.5)")
do
	-- (live: a brush of another part, or a small hop first, and the jump gets there after all: it was rewound on the
	-- first frame it touched anything)
	local function flight(after)
		local s, g, r = jumpCourse(4)
		local far = part("Later", Vector3.new(6, 1, 6), Vector3.new(24, Y + 3, 0))
		local L, B = Floors.of(far, 89), r.steps[1].to
		local steps = { r.steps[1], { kind = "jump", from = B, to = L, p = B.c, q = L.c, recipes = r.steps[1].recipes, index = 1, time = 0.6 },
			{ kind = "walk", from = L, to = L, p = L.c, q = L.c + Vector3.new(2, 0, 0), time = 0.2 } }
		local d = Drive.new(steps, body)
		d:enter(1)
		d.phase, d.fresh, d.clock = "script", true, 0
		local ev, t = nil, 0
		for i = 1, 120 do
			local pos, floor = after(i / 60, s, g, far)
			local cmd = d:update({ pos = pos, onFloor = floor, climbing = false, look = Vector3.xAxis, shiftLocked = false, dt = 1 / 60, vy = 0 })
			t = i / 60
			if cmd.event then ev = cmd break end
			if d.index > 1 then break end
		end
		local index = d.index
		clear()
		return ev, index, t
	end
	local brush = function(back) return function(t, s, g)
		if t < 0.2 then return Vector3.new(3, Y + 6, 0), false end
		if t < 0.2 + back then return Vector3.new(4.5, Y - 2, 0), true end
		if t < 0.6 then return Vector3.new(6, Y + 6, 0), false end
		return Vector3.new(g.Position.X, top(g) + G, 0), true
	end end
	local ev, i = flight(brush(0.1))
	check(ev == nil and i == 2, "a touch of 0.1 s on the way, then the landing: goes on (" .. tostring(ev and ev.reason) .. ", move " .. i .. ")")
	local t
	ev, i, t = flight(brush(5))
	check(ev and ev.reason == "missed the landing" and t < 0.65, "standing there: a miss, " .. string.format("%.2f", t) .. " s in")
	ev, i = flight(function(t, s, g, far)
		if t < 0.4 then return Vector3.new(12, Y + 8, 0), false end
		return Vector3.new(far.Position.X, top(far) + G, 0), true
	end)
	check(ev == nil and i == 3, "down on a later platform of the route: on from there (" .. tostring(ev and ev.reason) .. ", move " .. i .. ")")
end

section("fallen past everywhere the move goes: a miss at once, not when a floor far below stops it (3.5)")
do
	-- (live, True Skill 309 > 311: 400 studs down and on from there)
	local s, g, r = jumpCourse(4)
	part("Bottom", Vector3.new(80, 1, 80), Vector3.new(0, Y - 150, 0))
	local d = Drive.new(r.steps, body)
	local c = newChar(Vector3.new(-2, top(s) + G, 0), Vector3.new(1, 0, 0))
	local blown = 0
	local _, cmd, _, log = drive(d, c, 1 / 60, 8, function(ch)
		if d.phase == "air" and blown < 10 then ch.pos = ch.pos + Vector3.new(0, 0, 0.6); blown = blown + 1 end -- (blown sideways off G)
	end)
	eq(cmd.event, "replan", "replan")
	eq(cmd.reason, "missed the landing", "reason")
	local under = top(s) + G - c.pos.Y
	check(under > Drive.BELOW and under < Drive.BELOW + 3, "noticed " .. string.format("%.1f", under) .. " studs under it")
	-- (a move down to a floor far below: that is where it goes)
	clear()
	s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	g = part("G", Vector3.new(12, 1, 12), Vector3.new(12, Y - 30, 0))
	r = plan(s, Vector3.new(0, top(s), 0), g, Vector3.new(12, top(g), 0))
	check(r.reached and #r.steps >= 1, "a way down")
	d = Drive.new(r.steps, body)
	_, cmd = drive(d, newChar(Vector3.new(0, top(s) + G, 0), Vector3.new(1, 0, 0)), 1 / 60, 8)
	eq(cmd.event, "arrived", "30 studs down: no miss (" .. tostring(cmd.reason) .. ")")
	clear()
end

section("hanging in one place in the air: given up after a second (3.5)")
do
	-- (live: bobbing under a ledge for 5 s before each new try)
	local function hang(move)
		local s, g, r = jumpCourse(4)
		local d = Drive.new(r.steps, body)
		d:enter(1)
		d.phase, d.fresh, d.clock = "script", true, 0
		local at = nil
		for i = 1, 360 do
			local t = i / 60
			local cmd = d:update({ pos = Vector3.new(4 + move * t, Y + 6 + 0.1 * math.sin(t * 20), 0), onFloor = false, climbing = false, look = Vector3.xAxis,
				shiftLocked = false, dt = 1 / 60, vy = 0 })
			if cmd.event then at = { t, cmd.reason } break end
		end
		local len = r.steps[1].time or 1
		clear()
		return at, len
	end
	local at, len = hang(0)
	check(at and at[2] == "stuck" and at[1] < len + 1.3, "stuck after " .. tostring(at and at[1]) .. " s (the move takes " .. len .. ")")
	at = hang(2)
	check(at == nil or at[1] > len + 2, "still getting somewhere: goes on")
end

section("turned at a tight takeoff: pushed off it, walked back before the jump (3.5)")
do
	-- (live: the turn into shift lock beside a low ceiling pushed the body 0.65 off, the jump went from there and missed)
	local s, g, r = jumpCourse(4)
	local rec = { name = "sampled", sampled = true, p = Vector3.new(0, Y, 0), aim = Vector3.new(6, Y, 0), dir = Vector3.xAxis, run = false,
		script = { { t = 0, move = Vector3.xAxis, face = Vector3.xAxis, tap = true } } }
	r.steps[1].recipes, r.steps[1].index, r.steps[1].p = { rec }, 1, rec.p
	local function go(held)
		local d = Drive.new(r.steps, body)
		d:enter(1)
		d.phase, d.settle, d.lineT = "lineup", 0, 0
		local pos, n = Vector3.new(0, Y + 3, 0.65), 0
		while d.phase == "lineup" and n < 400 do
			n = n + 1
			local c = d:update({ pos = pos, onFloor = true, climbing = false, look = Vector3.xAxis, shiftLocked = true, dt = 1 / 60, vy = 0 })
			if c.event then return c.reason, pos, n end
			-- (looking along +X: W is +X, D is +Z)
			local m = Vector3.new((c.w and 1 or 0) - (c.s and 1 or 0), 0, (c.d and 1 or 0) - (c.a and 1 or 0))
			if not held and m.Magnitude > 0 then pos = pos + m.Unit * (16 / 60) * 0.5 end
		end
		return d.phase, pos, n
	end
	local ph, pos = go(false)
	check(ph ~= "lineup" and math.abs(pos.Z) <= 0.25, "back on it first (" .. tostring(ph) .. ", " .. pos.Z .. ")")
	local ph2, _, n2 = go(true)
	check(ph2 ~= "lineup" and ph2 ~= "couldn't line up" and n2 < 120, "held off it: jumps all the same (" .. tostring(ph2) .. ", " .. n2 .. ")")
	clear()
end

section("climbing beside the point it heads for: the way stays, never back down (3.5)")
do
	-- (live: the body reached the point while climbing; W / A / S / D and the camera flipped every frame, S climbs down)
	for _, face in ipairs({ false, Vector3.xAxis }) do
		local s, g, r = jumpCourse(4)
		local goal = Vector3.new(3, Y, 0)
		local rec = { name = "sampled", sampled = true, p = Vector3.new(0, Y, 0), aim = Vector3.new(6, Y, 0), dir = Vector3.xAxis, run = false,
			script = { { t = 0, toward = goal, face = face or nil, tap = true } } }
		r.steps[1].recipes, r.steps[1].index, r.steps[1].p, r.steps[1].time = { rec }, 1, rec.p, 2
		local d = Drive.new(r.steps, body)
		d:enter(1)
		d.phase, d.clock, d.fresh = "script", 0, true
		local pos, bad, worst, look = Vector3.new(0, Y + 3, 0), 0, 0, Vector3.xAxis
		for i = 1, 60 do
			local climbing = i > 15
			-- (to the point, then climbing just past it and a little to its sides)
			if not climbing then pos = Vector3.new(math.min(3, i * 0.25), Y + 4, 0)
			else pos = Vector3.new(3.1 + 0.05 * math.sin(i * 2), Y + 4 + i * 0.1, 0.15 * math.sin(i * 3)) end
			local c = d:update({ pos = pos, onFloor = false, climbing = climbing, jumped = true, look = look, shiftLocked = face ~= false, dt = 1 / 60,
				vy = 5, vel = Vector3.new(0, 5, 0) })
			if c.event then bad = 999 break end
			if climbing then
				if not c.w or c.s or c.a or c.d then bad = bad + 1 end
				worst = math.max(worst, math.abs(math.atan2(c.look.Z, c.look.X)))
			end
		end
		local how = face and "shift lock" or "no shift lock"
		eq(bad, 0, "W all the way (" .. how .. ")")
		check(worst < 0.2, "the camera stays (" .. how .. ", " .. worst .. ")")
		clear()
	end
end

section("jammed in a gap as wide as the body: on through it side on, with shift lock (3.5)")
do
	local s, g, r = jumpCourse(4)
	-- (the model stays at x 1 while it is square to the way: only side on, shift lock taken, it gets through)
	local function go(noLock)
		r.steps[1].recipes = { { name = "sampled", sampled = true, p = Vector3.new(3, Y + 0.5, 0), aim = Vector3.new(9, Y + 0.5, 0), dir = Vector3.xAxis, run = false,
			script = { { t = 0, toward = Vector3.new(9, Y + 0.5, 0), tap = true } } } }
		r.steps[1].index, r.steps[1].p = 1, Vector3.new(3, Y + 0.5, 0)
		local d = Drive.new(r.steps, body, noLock)
		local c = newChar(Vector3.new(-2, Y + 0.5 + G, 0), Vector3.new(-1, 0, 0))
		local before, lockAt, through, event = false, nil, nil, nil
		for i = 1, 300 do
			local old = c.pos
			local cmd = d:update({ pos = c.pos, onFloor = c.onFloor, climbing = false, look = c.look, shiftLocked = c.locked, dt = 1 / 60 })
			if cmd.event then event = cmd.reason break end
			if d.phase ~= "approach" then through = i break end
			if cmd.shiftLock and not lockAt then lockAt = i before = old.X > 0.9 end
			stepChar(c, cmd, 1 / 60)
			if c.pos.X > 1 and old.X <= 1 and not (c.locked and math.abs(c.look.X) < 0.3) then c.pos = Vector3.new(1, c.pos.Y, c.pos.Z) end
		end
		return through, before, event, c
	end
	local through, before, event = go()
	check(through ~= nil and event == nil, "through it (" .. tostring(event) .. ")")
	check(before, "no shift lock on the way to it, nor while turning round to walk")
	local t2, _, e2 = go(true)
	check(t2 == nil and e2 == "stuck", "a game without shift lock: stuck, as before (" .. tostring(e2) .. ")")
	clear()
end

section("a takeoff block too small for a run-up: still going back to it, turned round before the jump, never jumped backwards (3.5)")
do
	-- (live, a block one stud wide: the run-up point is half a stud behind the takeoff; it walked back with S, was there at
	-- once and jumped with 16 studs/s the wrong way: a miss each time)
	local a, b = part("A", Vector3.new(1, 1, 1), Vector3.new(0, Y, 0)), part("B", Vector3.new(1, 1, 1), Vector3.new(0, Y + 5, 7))
	local r = plan(a, Vector3.new(0, top(a), 0.3), b, Vector3.new(0, top(b), 7))
	eq(r.steps[1].kind, "jump", "a jump")
	eq(r.steps[1].recipes[r.steps[1].index].run, true, "a running one")
	local d = Drive.new(r.steps, body)
	local look = r.steps[1].recipes[r.steps[1].index].look or Vector3.new(0, 0, 1)
	local function at(z, vz, floor)
		return d:update({ pos = Vector3.new(0, top(a) + G, z), vel = Vector3.new(0, 0, vz), onFloor = floor ~= false, look = look, dt = 1 / 165, lag = 1 })
	end
	-- (where the keys go: 1 along the move, -1 back)
	local function way(cm)
		local v = Sim.keyDir(cm.w, cm.a, cm.s, cm.d, look)
		return math.floor(v.Z + 0.5)
	end
	local c = at(0.3, 0)
	eq(way(c), -1, "goes back to the run-up point")
	c = at(0.08, -16)
	eq(c.space, false, "there, still going back: no jump")
	eq(way(c), 1, "the keys turn it round")
	c = at(-0.02, -16)
	eq(c.space, false, "still going back a frame later: no jump")
	c = at(-0.05, 4)
	eq(c.space, false, "short of the takeoff: walks up to it")
	eq(way(c), 1, "along the move")
	c = at(0.02, 16)
	eq(c.space, true, "past it, going forward: jumps")
	-- (at the takeoff and standing: at once, there is nothing to turn)
	d = Drive.new(r.steps, body)
	c = at(0.05, 0)
	eq(c.space, true, "standing at the takeoff: jumps")
	-- (carried off the block's edge going back: the script starts, as off any edge)
	d = Drive.new(r.steps, body)
	at(0.3, 0)
	c = at(0.08, -16)
	c = at(-0.9, -16, false)
	eq(d.phase, "air", "off the edge: the move has begun")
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
	-- standing `side` studs beside the jump's line (0.1 behind the takeoff): the way it is told to step, nil when none
	local function step(side, again)
		local e = Drive.new(r.steps, body)
		if again then e:retry(1) else e:enter(1) e.tightNow = true end
		local rec = e.rec
		local across = e.dir:Cross(Vector3.yAxis)
		local st = { pos = rec.p + Vector3.new(0, G, 0) + across * side - e.dir * 0.1, vel = Vector3.zero, vy = 0, onFloor = true,
			look = rec.look or e.dir, shiftLocked = true, lag = 1 }
		e.phase = "lineup"
		for _ = 1, 40 do
			local c = e:frame(st, 1 / 60)
			if e.phase ~= "lineup" then return nil end
			if c and (c.w or c.a or c.s or c.d) then
				local look = c.look
				local right = look:Cross(Vector3.yAxis)
				local go = look * ((c.w and 1 or 0) - (c.s and 1 or 0)) + right * ((c.d and 1 or 0) - (c.a and 1 or 0))
				return go.Unit:Dot(across)
			end
		end
	end
	check((step(0.2, true) or 0) < -0.7, "0.2 beside its line after a miss: back onto it")
	check((step(-0.2, true) or 0) > 0.7, "from the other side too")
	eq(step(0.03, true), nil, "0.03 beside it: near enough")
	eq(step(0.2, false), nil, "the first try: no stop for it")
	clear()
end

finish()
