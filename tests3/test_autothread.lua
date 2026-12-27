-- ================================================================================================
-- TASpectrum 3.37, Auto Complete: curved jumps between blockers (threads): the sim playing a camera plan (keys picked
-- around the camera), the thread recipes through a cage of poles, and the follower agreeing with the sim (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local CamPlan = __T3("world/auto/camplan")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoThreadWorld"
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
local ground = body.ground or 3
-- (runs a script from standing at (0, Y, 0) on the floor, every 1/60 s)
local function runScript(script, time, world)
	local st = table.clone(body)
	st.pos = Vector3.new(0, Y + ground, 0)
	st.vel = Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, Vector3.zAxis)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	return Sim.run(st, { script = script }, world, { time = time, every = 1 / 60 })
end
local function heading(a, b) local d = b - a return math.atan2(d.X, d.Z) end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

section("scripts without cam unchanged")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	local s1 = { { t = 0, toward = Vector3.new(30, Y, 12), tap = true } }
	local s2 = { { t = 0, toward = Vector3.new(30, Y, 12), tap = true, cam = nil } }
	local a, b = runScript(s1, 1, world), runScript(s2, 1, world)
	local same = #a == #b
	for i = 1, math.min(#a, #b) do if (a[i] - b[i]).Magnitude > 1e-9 then same = false end end
	check(same, "the same points")
	clear()
end

section("keys follow the camera")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	-- (camera looking +Z, the way to go 20 degrees off +X toward +Z: the nearest key is D, so the walk is +X)
	local want = Vector3.new(math.cos(math.rad(20)), 0, math.sin(math.rad(20))) * 30
	local pts = runScript({ { t = 0, toward = Vector3.new(want.X, Y, want.Z), cam = CamPlan.new(0, {}) } }, 1, world)
	-- (the first frames, before the way to go crosses to another key: then the keys switch, as a person's would)
	local last = pts[13]
	check(last.X > 2, "moved toward +X (" .. last.X .. ")")
	check(math.abs(last.Z - pts[1].Z) < 1e-6, "straight along +X, one key (z " .. last.Z .. ")")
	clear()
end

section("camera between keys")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	local yaw = math.rad(20)
	local pts = runScript({ { t = 0, toward = Vector3.new(30, Y, 0), cam = CamPlan.new(yaw, {}) } }, 1, world)
	local h = heading(pts[3], pts[13])
	local rel = wrap(h - yaw) / (math.pi / 4)
	check(math.abs(rel - math.floor(rel + 0.5)) < 1e-3, "a key direction around the camera (" .. math.deg(h) .. ")")
	check(math.abs(math.deg(h) - 110) < 0.5, "D around a camera at 20 degrees: 110 (" .. math.deg(h) .. ")")
	clear()
end

local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local function link(pa, pb)
	local a, b = Floors.of(pa, 89), Floors.of(pb, 89)
	local step = Moves.link(a, b, a.c, body)
	if step then step.kind = "jump" end
	return step
end
-- (the cage: pads A and B, a pole on the straight line, then two poles with a narrow gap off the line: a wrap round
-- the first pole alone hits the second either way; the way is round the first on +Z, then through the gap)
local POLES = { { 2.5, 0 }, { 5.5, -0.6 }, { 5.5, 2.8 } }
local function cage(extra)
	local a = part("A", Vector3.new(4, 1, 4), Vector3.new(-1, Y - 0.5, 0))
	local b = part("B", Vector3.new(4, 1, 4), Vector3.new(10, Y - 0.5, 0))
	local poles = {}
	for _, xz in ipairs(POLES) do poles[#poles + 1] = part("Pole", Vector3.new(0.5, 22, 0.5), Vector3.new(xz[1], Y + 11, xz[2])) end
	for _, xz in ipairs(extra or {}) do poles[#poles + 1] = part("Pole", Vector3.new(0.5, 22, 0.5), Vector3.new(xz[1], Y + 11, xz[2])) end
	return a, b, poles
end
local function clearOfPoles(pts, poles, label)
	for i, pt in ipairs(pts or {}) do
		for _, pole in ipairs(poles) do
			local d = Vector3.new(pt.X - pole.Position.X, 0, pt.Z - pole.Position.Z).Magnitude
			if d < 0.25 + 0.5 and pt.Y < pole.Position.Y + 11 then
				check(false, label .. ": point " .. i .. " inside a pole (" .. d .. ")")
				return
			end
		end
	end
	check(pts ~= nil, label .. ": found")
end

section("a cage of poles")
do
	local a, b, poles = cage()
	local world = E.trajectory:world()
	local step = link(a, b)
	check(step ~= nil, "a link")
	local pts = Moves.check(step, body, world)
	eq(step.recipe, "thread", "a thread")
	eq(step.technique, true, "a technique")
	-- (3.5: as players wrap: in shift lock, D held round the right side, A round the left)
	local rec = step.recipes and step.recipes[step.index]
	check(rec and rec.lock == true and rec.side == (rec.points[2].Z > step.p.Z and 1 or -1), "in shift lock, facing the pole (" .. tostring(rec and rec.side) .. ")")
	local plainAt = nil
	for i, r in ipairs(step.recipes or {}) do
		if r.side == 0 then plainAt = plainAt or i elseif plainAt and r.rank > step.recipes[plainAt].rank then plainAt = -1 end
	end
	check(plainAt ~= 1, "facing the way after that (" .. tostring(plainAt) .. ")")
	clearOfPoles(pts, poles, "cage")
	if pts then
		local last = pts[#pts]
		check(Floors.inside(Floors.of(b, 89), last, 0), "lands on B")
	end
	check(step.script and step.script[1].path and #step.script[1].path >= 3 and step.script[1].side == rec.side, "the script carries the way to steer along")
	-- (and past it with one key: the camera turns smoothly, nothing snaps: 3.5)
	local fastest, last = 0, nil
	local real = Sim.run
	Sim.run = function(st, input, w, o)
		o = table.clone(o)
		o.trace = function(t, _, _, yaw)
			if last and t > last[1] then fastest = math.max(fastest, math.abs(wrap(yaw - last[2])) / (t - last[1])) end
			last = { t, yaw }
		end
		return real(st, input, w, o)
	end
	Recipes.run(step, rec, body, world)
	Sim.run = real
	check(fastest > math.rad(60) and fastest <= CamPlan.RATE + 1e-6, "the camera turns at most RATE a second (" .. math.deg(fastest) .. ")")
	clear()
end

section("a closed cage")
do
	-- (a fence of poles 1.4 apart: gaps of 0.9 studs, too narrow even for the body turned sideways)
	local extra = {}
	for k = 1, 8 do extra[#extra + 1] = { 2.5, 1.4 * k }; extra[#extra + 1] = { 2.5, -1.4 * k } end
	local a, b, poles = cage(extra)
	local world = E.trajectory:world()
	local step = link(a, b)
	local pts = Moves.check(step, body, world)
	eq(pts, nil, "no way through (" .. tostring(step.recipe) .. ")")
	check((step.sims or 0) <= Recipes.MAX_SIMS, "within MAX_SIMS (" .. tostring(step.sims) .. ")")
	clear()
end

section("a clip retry")
do
	local a, b, poles = cage()
	local world = E.trajectory:world()
	local step = link(a, b)
	local hooked = 0
	-- (the first path taken is pulled 0.6 studs toward the first pole: its first run clips it, a retry moves it out)
	Recipes.threadHook = function(path)
		hooked = hooked + 1
		if hooked == 1 and path.points[2] then
			local c = Vector3.new(poles[1].Position.X, path.points[2].Y, poles[1].Position.Z)
			path.points[2] = path.points[2] + (c - path.points[2]).Unit * 0.6
		end
	end
	local real, n = Sim.run, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	step.noLock = true
	local pts = Moves.check(step, body, world)
	clearOfPoles(pts, poles, "retry")
	check((step.retries or 0) >= 1, "landed after a retry (" .. tostring(step.retries) .. ")")
	check(n <= Recipes.MAX_SIMS, "sims counted (" .. n .. ")")
	for _, r in ipairs(step.recipes or {}) do if r.lock or r.side ~= 0 then check(false, "none in shift lock without it") break end end
	-- (3.5: side on it is narrower: every path pulled right to the pole clips it; the retry is side on too)
	n = 0
	Recipes.threadHook = function(path)
		local best, at = math.huge, nil
		for i = 2, #path.points - 1 do
			local d = path.points[i] - poles[1].Position
			d = Vector3.new(d.X, 0, d.Z)
			if d.Magnitude < best then best, at = d.Magnitude, i end
		end
		if at then
			local c = Vector3.new(poles[1].Position.X, path.points[at].Y, poles[1].Position.Z)
			path.points[at] = c + (path.points[at] - c).Unit * 0.3
		end
	end
	local step2 = link(a, b)
	pts = Moves.check(step2, body, world)
	Sim.run, Recipes.threadHook = real, nil
	clearOfPoles(pts, poles, "side on")
	local rec = step2.recipes and step2.recipes[step2.index]
	check((step2.retries or 0) >= 1 and rec and rec.lock and rec.side ~= 0, "a retry, still side on (" .. tostring(step2.retries) .. ", " .. tostring(rec and rec.side) .. ")")
	clear()
end

section("a low bump the jump clears is no blocker (review)")
do
	local a = part("A", Vector3.new(4, 1, 4), Vector3.new(-1, Y - 0.5, 0))
	local b = part("B", Vector3.new(4, 1, 4), Vector3.new(8, Y - 0.5, 0))
	-- (1 stud high, mid-flight: the feet pass several studs above it)
	part("Bump", Vector3.new(1, 1, 1), Vector3.new(3.5, Y + 0.5, 0))
	local world = E.trajectory:world()
	local step = link(a, b)
	eq(#Recipes.threads(step, body, world), 0, "no detour round it")
	clear()
end

section("threads leave the wraps some sims (review)")
do
	-- (one block in the way that a wrap goes round; every thread misses: the wraps still get their turn)
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(-3, Y - 0.5, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(4.5, Y - 0.5, 0))
	part("Block", Vector3.new(1, 12, 2), Vector3.new(0.75, Y + 6, 0))
	local world = E.trajectory:world()
	local step = link(a, b)
	local real = Recipes.threads
	Recipes.threads = function(st, bd, w, lock)
		local list = {}
		for i = 1, 30 do
			-- (straight back off the takeoff: lands nowhere)
			list[i] = { name = "thread", p = st.p, aim = st.p - Vector3.xAxis * 20, dir = -Vector3.xAxis, run = true, technique = true,
				script = { { t = 0, move = -Vector3.xAxis, tap = true } } }
		end
		return list
	end
	local pts = Moves.check(step, body, world)
	Recipes.threads = real
	check(pts ~= nil and step.recipe and step.recipe:sub(1, 4) == "wrap", "a wrap after the threads (" .. tostring(step.recipe) .. ", sims " .. tostring(step.sims) .. ")")
	clear()
end

section("drive and sim agree")
do
	local Drive = __T3("world/auto/drive")
	local a, b = cage()
	local world = E.trajectory:world()
	for _, run in ipairs({ { 1 / 60, false }, { 1 / 240, false }, { 1 / 60, true }, { 1 / 240, true } }) do
		local dt, lock = run[1], run[2]
		local step = link(a, b)
		step.noLock = not lock or nil
		local pts = Moves.check(step, body, world)
		eq(step.recipe, "thread", "a thread to follow")
		local d = Drive.new({ step }, body)
		d.phase, d.clock, d.fresh = "script", 0, true
		-- (the sim's own frames at this frame rate: where the body was, its keys' walk, its camera)
		local rec, seen = step.recipes[step.index], {}
		local real, frameSteps = Sim.run, body.frameSteps
		body.frameSteps = { math.floor(240 * dt + 0.5) }
		Sim.run = function(st, input, w, o)
			o = table.clone(o)
			o.trace = function(t, pos, move, yaw, _, vel) seen[#seen + 1] = { pos = pos, move = move, yaw = yaw, vel = vel } end
			return real(st, input, w, o)
		end
		Recipes.run(step, rec, body, world)
		Sim.run, body.frameSteps = real, frameSteps
		local okKeys, okLook, okSnap, frames = true, true, true, 0
		local look = rec.look
		for i, f in ipairs(seen) do
			local c = d:frame({ pos = f.pos, vel = f.vel, lag = 0, look = look, onFloor = i == 1, vy = -1, shiftLocked = lock }, dt)
			if not c or not c.look then break end
			frames = frames + 1
			local cl = Vector3.new(c.look.X, 0, c.look.Z).Unit
			if (Sim.keyDir(c.w, c.a, c.s, c.d, cl) - f.move).Magnitude > 1e-6 then okKeys = false end
			if cl:Dot(CamPlan.dir(f.yaw)) < 1 - 1e-9 then okLook = false end
			if c.snap ~= true or c.shiftLock ~= lock then okSnap = false end
			-- (3.5: side on it is D (or A) all the way, else W)
			if c.s or (lock and (c.w or c.a and c.d)) or (not lock and (c.a or c.d)) then okSnap = false end
			look = c.look
		end
		local tag = (lock and "shift lock, " or "") .. (dt == 1 / 60 and "60" or "240")
		check(frames > 10, tag .. " FPS: followed for a while (" .. frames .. ")")
		check(okKeys, tag .. " FPS: the same walk as the sim's")
		check(okLook, tag .. " FPS: the camera on its plan")
		check(okSnap, tag .. " FPS: set exactly each frame, " .. (lock and "shift lock on and D or A held" or "no shift lock"))
	end
	clear()
end

section("a long jump past a wall's edge: walk off, Space in coyote time, side on (Tower of True Skill's second)")
do
	-- (the parts as in the game, the floor's top at Y: a 4x1x4 platform 6 up, a 4x1x4 block on a 4x11x4 pillar 11.8 up
	-- 13 studs on, a 4x34x1 wall between them in line with both; 9 studs edge to edge, 5.8 up: past a running jump's
	-- 7.2. A player strafed off the platform's corner side on (shift lock), jumped 0.13 s later and passed the wall's
	-- edge 0.5 out, landing on the block's corner)
	local Floors = __T3("world/auto/floors")
	local Moves = __T3("world/auto/moves")
	part("Ground", Vector3.new(60, 1, 60), Vector3.new(0, Y - 0.5, 0))
	local plat = part("Platform", Vector3.new(4, 1, 4), Vector3.new(0, Y + 5.5, 0))
	part("Wall", Vector3.new(4, 34, 1), Vector3.new(0, Y + 22, 6.5))
	-- (and the 6x1x1 bar sticking out 1 stud each side of the wall 21 up: far over the jump's head, no blocker)
	part("Bar", Vector3.new(6, 1, 1), Vector3.new(0, Y + 21.5, 5.5))
	part("Pillar", Vector3.new(4, 11, 4), Vector3.new(0, Y + 5.3, 13))
	local block = part("Block", Vector3.new(4, 1, 4), Vector3.new(0, Y + 11.3, 13))
	local a, b = Floors.of(plat, 89), Floors.of(block, 89)
	local s = Moves.link(a, b, a.c, body, b.c + Vector3.new(0, 0.5, 0))
	eq(s and s.kind, "jump", "a jump, not a wallhop")
	check(s and s.long, "marked long: past a running jump's reach")
	local pts = s and Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands it (" .. tostring(s and s.recipe) .. ", " .. tostring(s and s.miss) .. ", sims " .. tostring(s and s.sims) .. ")")
	if pts then
		near(pts[#pts].Y, b.y + ground, 0.5, "standing on the block")
		local r = s.recipes[s.index]
		check(r.late ~= nil, "Space after walking off the edge (late " .. tostring(r.late) .. ")")
		check(r.side ~= nil and r.lock, "side on, with shift lock")
		-- (live: 0.6 from the wall's corner the body, not yet turned fully side on, hit it; a player passed 1.05 out)
		local out = math.huge
		for i = 2, #r.points - 1 do out = math.min(out, math.abs(r.points[i].X) - 2) end
		check(out >= 0.95, string.format("the path passes the wall's corner a stud out (%.2f)", out))
		-- (live: a landing aimed at the block's very edge, the root over its corner, fell off when the body drifted 0.3)
		check(Floors.inside(b, r.aim, 0.5), "aimed half a stud inside the block (" .. tostring(r.aim) .. ")")
		-- (3.5: wraps are done holding D (side +1), round the right side (here -X), as players do with shift lock's
		-- camera offset on the right; the left only when clearly shorter, A only after every D way)
		eq(r.side, 1, "holding D (side on, the camera a quarter turn left of the way)")
		check(r.points[2].X < 0, "round the wall's right side (" .. tostring(r.points[2]) .. ")")
		local firstA, lastD = nil, nil
		for i, rr in ipairs(s.recipes) do
			if rr.side == -1 and not firstA then firstA = i end
			if rr.side == 1 then lastD = i end
		end
		check(firstA == nil or lastD == nil or lastD < firstA, "every D way before any A way")
	end
	clear()
end

finish()
