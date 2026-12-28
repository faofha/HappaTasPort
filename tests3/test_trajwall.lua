-- ================================================================================================
-- TASpectrum 3.5: a wall met in the air (world/trajectory/force's Force.wall, sim, auto/flyer): the body comes back off
-- it and rubs along it, so a jump at a wall tops out lower and a fall along one is slower. The numbers are live ones:
-- a character walking at a 60-stud Plastic wall from rest, jumping 0.1 s later (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local Force = __T3("world/trajectory/force")
local folder = Instance.new("Folder")
folder.Name = "SimWallWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos, cls)
	local p = Instance.new(cls or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local function start(pos, dir)
	local st = table.clone(body)
	st.pos, st.vel = pos + Vector3.new(0, body.ground or 3, 0), Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	st.frameSteps = { 1, 2, 1, 2, 1, 1, 2 }
	return st
end
part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
local wall = part("Wall", Vector3.new(60, 60, 1), Vector3.new(0, Y + 30, -20.5)) -- (its face at z -20)
-- dist studs from the body's front to the wall, `angle` degrees off straight at it: the top over the floor, the points
local function jump(dist, angle, at)
	local a = math.rad(angle or 0)
	local way = Vector3.new(math.sin(a), 0, -math.cos(a))
	local pts = Sim.run(start(Vector3.new(0, Y, -20 + 0.5 + dist), way), { script = { { t = 0, move = way }, { t = at or 0.108, move = way, tap = true } } },
		E.trajectory:world(), { time = 1.1, every = 1 / 240 })
	local top = 0
	for _, p in ipairs(pts) do top = math.max(top, p.Y - Y - 3) end
	return top, pts
end
-- the speeds before and after the first step in the air that isn't free flight
local function hit(pts, from)
	for i = 3, #pts do
		local v0, v1 = (pts[i - 1] - pts[i - 2]) * 240, (pts[i] - pts[i - 1]) * 240
		if pts.t[i] > from and pts[i].Y > Y + 3.3 and math.abs(v1.Y - v0.Y + 196.2 / 240) > 0.3 then return v0, v1, (pts[math.min(#pts, i + 1)] - pts[i]) * 240 end
	end
end

section("the tops of jumps at a wall, as live")
do
	for _, c in ipairs({ { 15, 0, 7.269 }, { 4, 0, 6.556 }, { 5, 0, 7.039 }, { 6, 0, 7.269 }, { 8, 0, 7.269 }, { 4, 45, 7.136 } }) do
		local top = jump(c[1], c[2])
		check(math.abs(top - c[3]) < 0.06, string.format("%g studs away, %d degrees: %.3f (live %.3f)", c[1], c[2], top, c[3]))
	end
	local top = jump(0.1, 0, 0.208)
	check(math.abs(top - 6.632) < 0.12, string.format("pressed on the wall all the way up: %.3f (live 6.632)", top))
	-- (from the jump's first steps on, the floor still under it)
	local _, on = jump(0.1, 0, 0.208)
	local _, free = jump(15, 0, 0.208)
	for i, tt in ipairs(on.t) do
		if math.abs(tt - 0.254) < 0.001 then
			check(free[i].Y - on[i].Y > 0.01, string.format("0.05 s after Space it is already behind a free jump (%.3f)", free[i].Y - on[i].Y))
		end
	end
end

section("a truss is grabbed, not bounced off")
do
	local truss = part("Truss", Vector3.new(2, 40, 2), Vector3.new(30, Y + 20, -20), "TrussPart")
	local way = Vector3.new(0, 0, -1)
	local pts = Sim.run(start(Vector3.new(30, Y, -15), way), { script = { { t = 0, move = way }, { t = 0.02, move = way, tap = true } } },
		E.trajectory:world(), { time = 1.1, every = 1 / 240 })
	local best, back, top = math.huge, 0, 0
	for _, q in ipairs(pts) do best = math.min(best, q.Z) back = math.max(back, q.Z - best) top = math.max(top, q.Y - Y - 3) end
	check(back < 0.01, "never back off it (" .. string.format("%.3f", back) .. ")")
	check(top > 9, "and climbing it (" .. string.format("%.1f", top) .. " up after 1.1 s)")
	truss:Destroy()
end

section("what one hit does")
do
	local _, pts = jump(8, 0)
	local v0, v1, v2 = hit(pts, 0.13)
	near(v0.Z, -16, 0.01, "falling, at the wall at 16")
	near(v1.Y - v0.Y, 6.7 - 196.2 / 240, 0.2, "the fall is slowed by 6.7 (live 6.70)")
	near(v2.Z, 8 - 143 / 240, 0.1, "and it comes back off it at 8 (live 7.99), the walk pulling it in again")
	_, pts = jump(4, 45)
	v0, v1, v2 = hit(pts, 0.13)
	near(v2.Z, 3.0, 0.8, "a corner first: back at 3 of 11.3 only (live 2.99)")
	near(v0.Y - v1.Y - 196.2 / 240, 2.5, 0.4, "and 2.5 of the upward speed lost (live 2.50)")
	check(v2.X < 11.3 and v2.X > 8, "the speed along the wall loses its share too (live 9.8): " .. string.format("%.2f", v2.X))
end

section("Force.wall")
do
	local e, rub = Force.wall(16, 1, 1, 0.5, 0.3, 0.5)
	near(e, 0.5, 1e-9, "flat on it: half the speed back")
	near(rub, 0.3 * 0.93 * 24, 1e-6, "rubs 0.28 of the push")
	local e2, rub2 = Force.wall(16, 0, 1, 0.5, 0.3, 0.5)
	near(e2, 0.5, 1e-9, "its side flat on it the same")
	near(rub2, rub, 1e-9, "and the same rub")
	local e3 = Force.wall(16, math.cos(math.rad(20)), 1, 0.5, 0.3, 0.5)
	eq(e3, 0, "turned 20 degrees: a corner far beside its middle: it turns, nothing back")
	local _, slow = Force.wall(0.6, 1, 1, 0.5, 0.3, 0.5)
	check(slow / 0.9 < 0.18 and slow / 0.9 > 0.15, "a soft push rubs about 0.16 of it (" .. string.format("%.3f", slow / 0.9) .. ")")
	local _, ice = Force.wall(16, 1, 1, 0.5, 0, 0.5)
	eq(ice, 0, "no friction, no rub")
end

section("the wall's own material")
do
	-- (the mock's parts have no physical properties: the world's surface() answers for the wall)
	local w = setmetatable({ surface = function(p) return p == wall and { friction = 0, frictionWeight = 100, elasticity = 0, elasticityWeight = 100 } or nil end },
		{ __index = E.trajectory:world() })
	local way = Vector3.new(0, 0, -1)
	local pts = Sim.run(start(Vector3.new(0, Y, -20 + 0.5 + 4), way), { script = { { t = 0, move = way }, { t = 0.108, move = way, tap = true } } }, w, { time = 1.1, every = 1 / 240 })
	local top = 0
	for _, p in ipairs(pts) do top = math.max(top, p.Y - Y - 3) end
	near(top, 7.269, 0.02, "a wall without friction takes nothing of the jump")
	local out = -math.huge
	for i, p in ipairs(pts) do if pts.t[i] > 0.27 and pts.t[i] < 0.5 then out = math.max(out, p.Z + 20) end end
	check(out < 0.55, "and one without any bounce keeps the body on it (" .. string.format("%.3f", out) .. ")")
end

section("the quick flight knows it too (world/auto/flyer)")
do
	-- (at a block 12 studs up, met on the way up: as high as the sim gets, so it isn't taken for a jump that lands)
	local Floors, Sampler, Recipes = __T3("world/auto/floors"), __T3("world/auto/sampler"), __T3("world/auto/recipes")
	local Air, Flyer = __T3("world/auto/airpath"), __T3("world/auto/flyer")
	local V = Vector3.new
	local low = part("Low", V(6, 1, 9), V(300, Y - 0.5, 0))
	local high = part("High", V(6, 12, 6), V(300, Y + 6, -9)) -- (its face at z -6, 1.5 studs from the edge of the other)
	local m = Floors.Map.new({ E.char.model })
	m:scan(V(280, Y - 10, -20), V(320, Y + 30, 20))
	local a, b = m.byPart[low], m.byPart[high]
	local world = E.trajectory:world()
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
	local grid = select(3, Air.ways(a, b, body, world, nil, 5))
	local fly = Flyer.new(grid, body, nil)
	-- (start `far` from the face, walking at it, the jump at once)
	local function tops(far)
		local p = V(300, Y, -6 + far)
		local r = Sampler.recipe({ p, V(300, Y + 12, -8) }, 0, 0, body, a, b)
		r.p = p
		local flown, simmed, met = 0, 0, false
		Flyer.trace = function(_, y, z) flown = math.max(flown, y - Y - 3) if z < -5.4 then met = true end end
		fly(r)
		Flyer.trace = nil
		local pts = Recipes.run(step, r, body, world) or Recipes.last
		for _, q in ipairs(pts or {}) do simmed = math.max(simmed, math.min(q.Y - Y - 3, 7.27)) end
		return flown, simmed, met
	end
	for _, far in ipairs({ 1.6, 2, 2.4, 2.8, 3.2 }) do
		local flown, simmed, met = tops(far)
		check(met, "it gets to the wall")
		near(flown, simmed, 0.1, string.format("%.1f studs from it: %.2f up, the sim %.2f", far, flown, simmed))
	end
	low:Destroy() high:Destroy()
end

section("on the floor nothing changes")
do
	local way = Vector3.new(0, 0, -1)
	local pts = Sim.run(start(Vector3.new(0, Y, -20 + 0.5 + 4), way), { script = { { t = 0, move = way } } }, E.trajectory:world(), { time = 1, every = 1 / 240 })
	local far = -math.huge
	for i, p in ipairs(pts) do if pts.t[i] > 0.4 then far = math.max(far, p.Z + 20) end end
	check(far < 0.55, "walking into it the body stays on it (" .. string.format("%.3f", far) .. " from its face)")
	-- (the frame it meets the wall too: no way back at all)
	local best, back = math.huge, 0
	for _, p in ipairs(pts) do best = math.min(best, p.Z) back = math.max(back, p.Z - best) end
	check(back < 0.01, "and never comes back off it (" .. string.format("%.3f", back) .. ")")
end
section("a bounce off a truss at 60 / 100 / 240 FPS, as live: the grab takes up the climbing speed a step at a time")
-- (live, a tall truss walked at with Space held: { steps a frame, the frame before the grab: the distance out, the speed up; the speed
-- up at the end of the climbing frame; the speed up and out at the end of the jump's. The climbing speed at once left every
-- jump about 4 too fast up, so the line of a jump held at a truss went up it without end)
do
	local tr = part("Truss", Vector3.new(2, 90, 2), Vector3.new(30, Y + 45, -10), "TrussPart")
	for _, c in ipairs({ { 4, 1.01, -27.6, 10.4, 46.9, 26.1 }, { 3, 0.95, -30.7, 9.0, 48.1, 26.6 }, { 2, 0.92, -39, 4.1, 46.8, 28.7 }, { 1, 1.0, -45.4, nil, 40, 35.5 } }) do
		local n = c[1]
		local st = start(Vector3.new(30, Y + 20, -9 + c[2]), Vector3.new(0, 0, -1))
		st.vel = Vector3.new(0, c[3], -16)
		st.onFloor, st.offTime, st.airJumped, st.state, st.floorNormal, st.frameSteps = false, 0.4, true, "Freefall", nil, { n }
		local pts = Sim.run(st, { move = Vector3.new(0, 0, -1), jump = true }, E.trajectory:world(), { time = 0.1, every = 1 / 240 })
		local v = {}
		for i = 2, #pts do
			local d = pts.t[i] - pts.t[i - 1]
			if d > 1e-6 then v[math.floor(pts.t[i] * 240 + 0.5)] = (pts[i] - pts[i - 1]) / d end
		end
		if c[4] then near(v[n].Y, c[4], 0.4, n .. " steps a frame: climbing at " .. c[4] .. " when the grab's frame ends") end
		near(v[2 * n].Y, c[5], 0.8, n .. " steps a frame: the jump off it " .. c[5] .. " up")
		near(v[2 * n].Z, c[6], 0.8, "and " .. c[6] .. " out")
	end
	tr:Destroy()
end

section("falling with no key held: a truss or a climbable part in front is grabbed, and it hangs there (live)")
-- (live 240 FPS, dropped from 24 studs facing them, no key: { what, the distance out, where the root ends over the floor })
do
	local X = -30
	local function drop(d, y, climb)
		local st = start(Vector3.new(X, Y + (y or 21), d), Vector3.new(0, 0, -1))
		st.onFloor, st.offTime, st.airJumped, st.state, st.floorNormal, st.frameSteps = false, 0.4, true, "Freefall", nil, { 1 }
		if climb then st.state, st.climb = "Climbing", climb end
		local pts, info = Sim.run(st, { move = Vector3.zero, jump = false }, E.trajectory:world(), { time = 0.9, every = 1 / 60 })
		return pts[#pts].Y - Y, info, pts
	end
	local rig
	local function with(f) rig = f() return rig end
	with(function() return part("T12", Vector3.new(2, 12, 2), Vector3.new(X, Y + 6, -1), "TrussPart") end)
	for _, c in ipairs({ { 0.55, 14.40 }, { 0.8, 14.40 }, { 1.0, 14.40 }, { 1.2, 3.0 } }) do
		near((drop(c[1])), c[2], 0.2, "a truss 12 high, " .. c[1] .. " out: " .. c[2])
	end
	rig:Destroy()
	with(function() return part("Ledge1", Vector3.new(4, 1, 4), Vector3.new(X, Y + 12, -2)) end)
	for _, c in ipairs({ { 0.55, 13.35 }, { 0.8, 3.0 } }) do near((drop(c[1])), c[2], 0.4, "a ledge 1 thick, " .. c[1] .. " out: " .. c[2]) end
	rig:Destroy()
	with(function() return part("Ledge2", Vector3.new(4, 2, 4), Vector3.new(X, Y + 12, -2)) end)
	for _, c in ipairs({ { 0.55, 13.07 }, { 0.8, 3.0 } }) do near((drop(c[1])), c[2], 0.35, "a ledge 2 thick, " .. c[1] .. " out: " .. c[2]) end
	rig:Destroy()
	with(function() return part("Wall", Vector3.new(4, 40, 2), Vector3.new(X, Y + 20, -1)) end)
	near((drop(0.55)), 3.0, 0.1, "a plain wall is no ladder: all the way down")
	rig:Destroy()
	-- (already on the rungs of a ladder of plain parts, as the line starts it)
	local rungs = {}
	for i = 0, 20 do rungs[#rungs + 1] = part("Rung", Vector3.new(3, 0.4, 0.6), Vector3.new(X, Y + 1 + 1.6 * i, -0.3)) end
	near((drop(0.55, 21, { n = Vector3.zAxis, top = Y + 23.2, plain = true, face = Vector3.zAxis })), 24, 0.1, "on rungs with no key: it stays")
	for _, q in ipairs(rungs) do q:Destroy() end
end

finish()
