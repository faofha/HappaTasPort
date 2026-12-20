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
	clearOfPoles(pts, poles, "cage")
	if pts then
		local last = pts[#pts]
		check(Floors.inside(Floors.of(b, 89), last, 0), "lands on B")
	end
	local hasCam = false
	for _, sg in ipairs(step.script or {}) do if sg.cam then hasCam = true end end
	check(hasCam, "the script carries the camera plan")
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
	local pts = Moves.check(step, body, world)
	Sim.run, Recipes.threadHook = real, nil
	clearOfPoles(pts, poles, "retry")
	check((step.retries or 0) >= 1, "landed after a retry (" .. tostring(step.retries) .. ")")
	check(n <= Recipes.MAX_SIMS, "sims counted (" .. n .. ")")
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
	local step = link(a, b)
	local pts = Moves.check(step, body, world)
	eq(step.recipe, "thread", "a thread to follow")
	for _, dt in ipairs({ 1 / 60, 1 / 240 }) do
		local d = Drive.new({ step }, body)
		d.phase, d.clock, d.fresh = "script", 0, true
		local script = step.script
		local okKeys, okLook, okSnap, frames = true, true, true, 0
		local look = CamPlan.dir(CamPlan.yaw(script[1].cam, 0))
		local t = 0
		while pts and t < pts.t[#pts] - 1e-9 do
			-- (the body where the sim had it at this time: the nearest earlier point)
			local k = 1
			while pts.t[k + 1] and pts.t[k + 1] <= t + 1e-9 do k = k + 1 end
			local pos = pts[k]
			local c = d:frame({ pos = pos, look = look, onFloor = k == 1, vy = -1, shiftLocked = false }, dt)
			if not c or not c.look then break end
			frames = frames + 1
			local seg = script[1]
			for _, sg in ipairs(script) do if sg.t <= t + 1e-9 then seg = sg end end
			local camDir = CamPlan.dir(CamPlan.yaw(seg.cam, t))
			local tw = seg.toward - pos
			local want = Vector3.new(tw.X, 0, tw.Z)
			want = want.Magnitude > 1e-6 and want.Unit or nil
			local w, aa, ss, dd = Sim.camKeys(want, camDir)
			if c.w ~= w or c.a ~= aa or c.s ~= ss or c.d ~= dd then okKeys = false end
			local cl = Vector3.new(c.look.X, 0, c.look.Z).Unit
			if cl:Dot(camDir) < 1 - 1e-9 then okLook = false end
			if c.snap ~= true or c.shiftLock == true then okSnap = false end
			look = c.look
			t = t + dt
		end
		local tag = dt == 1 / 60 and "60" or "240"
		check(frames > 10, tag .. " FPS: followed for a while (" .. frames .. ")")
		check(okKeys, tag .. " FPS: the same keys as the sim's rule")
		check(okLook, tag .. " FPS: the camera on its plan")
		check(okSnap, tag .. " FPS: set exactly each frame, no shift lock")
	end
	clear()
end

finish()
