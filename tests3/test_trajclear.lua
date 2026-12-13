-- ================================================================================================
-- TASpectrum 3.19: the trajectory's checked-empty space above a floor (Trajectory:world): on a plain block's flat top,
-- one box query finds the space above it empty; inside it a ray down meets the top and a ray, a cast or an overlap
-- that stays inside meets nothing, with no query. The lines come out the same as with every query asked (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local TR = E.trajectory
local Trajectory = __T3("world/trajectory")
local Sim = __T3("world/trajectory/sim")
local UP = Vector3.yAxis
Sim.JUMP_SCALE = 1
-- (live a box query 0.001 over a part's top still lists that part: its bounds touch)
M.boundsMargin = 0.01

local world = Instance.new("Folder"); world.Name = "ClearWorld"; world.Parent = workspace
local function part(name, size, pos, props)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	for k, v in pairs(props or {}) do p[k] = v end
	p.Parent = world
	return p
end
-- (far from the mock character's own floor: x 1000 .. 1100)
local floor = part("Floor", Vector3.new(100, 1, 40), Vector3.new(1050, 99.5, 0)) -- (top at 100)
part("Wall", Vector3.new(2, 10, 40), Vector3.new(1080, 105, 0))
part("Step", Vector3.new(6, 1, 6), Vector3.new(1060, 100.5, 0)) -- (a 1-stud step)
part("Ceiling", Vector3.new(6, 1, 6), Vector3.new(1030, 108.5, 0)) -- (8 over the floor)
part("Ghost", Vector3.new(4, 4, 4), Vector3.new(1020, 102, 0), { CanCollide = false })
local function st(pos, vel)
	return { pos = pos, vel = vel or Vector3.zero, onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = workspace.Gravity, cf = CFrame.new() }
end
local function runBoth(s, input, time)
	Trajectory.CLEAR = false
	M.rays, M.casts = 0, 0
	local a = Sim.run(s, input, TR:world({}, {}), { time = time, every = 1 / 60 })
	local raysOff, castsOff = M.rays, M.casts
	Trajectory.CLEAR = true
	M.rays, M.casts, M.boxQueries = 0, 0, 0
	local b = Sim.run(s, input, TR:world({}, {}), { time = time, every = 1 / 60 })
	local worst = #a == #b and 0 or math.huge
	for k = 1, math.min(#a, #b) do worst = math.max(worst, (a[k] - b[k]).Magnitude) end
	return worst, raysOff, M.rays, castsOff, M.casts, #a, #b
end
local function same(label, s, input, time, fewer)
	local worst, r0, r1, c0, c1, n0, n1 = runBoth(s, input, time)
	check(worst < 1e-4, string.format("%s: the same line (worst %.6f, points %d / %d)", label, worst, n0, n1))
	if fewer then
		check(r1 * 3 < r0, string.format("%s: far fewer rays (%d instead of %d)", label, r1, r0))
	end
	return r0, r1, c0, c1
end

section("the same lines, far fewer queries")
do
	same("standing", st(Vector3.new(1010, 103, 0)), { move = Vector3.zero, jump = false }, 1, true)
	same("walking across the floor", st(Vector3.new(1005, 103, 5)), { move = Vector3.new(0, 0, -1), jump = false }, 1, true)
	same("a jump", st(Vector3.new(1005, 103, 5)), { move = Vector3.new(1, 0, 0), tap = true }, 1, true)
	same("into the wall", st(Vector3.new(1070, 103, 10)), { move = Vector3.new(1, 0, 0), jump = false }, 1.5)
	same("up the step", st(Vector3.new(1050, 103, 0)), { move = Vector3.new(1, 0, 0), jump = false }, 1.2)
	same("a jump under the ceiling", st(Vector3.new(1027, 103, 0)), { move = Vector3.new(1, 0, 0), tap = true }, 1)
	same("through the part you can walk through", st(Vector3.new(1012, 103, 0)), { move = Vector3.new(1, 0, 0), jump = false }, 1)
	same("off the floor's edge", st(Vector3.new(1050, 103, 17)), { move = Vector3.new(0, 0, 1), jump = false }, 1.5)
end

section("only over a plain block's flat top with nothing above it")
do
	local w = TR:world({}, {})
	M.boxQueries = 0
	local h = w.ray(Vector3.new(1005, 102, 5), -UP * 5, 0)
	check(h and math.abs(h.pos.Y - 100) < 1e-6 and h.part == floor, "the floor, asked")
	eq(M.boxQueries, 1, "one box query checks the space above it")
	M.rays = 0
	local h2 = w.ray(Vector3.new(1006, 102, 6), -UP * 5, 0)
	eq(M.rays, 0, "the next ray down there: no query")
	check(h2 and math.abs(h2.pos.Y - 100) < 1e-6 and h2.part == floor and h2.normal == UP, "the floor's top")
	near(h2 and h2.dist or 0, 2, 1e-9, "at the ray's length to it")
	eq(w.ray(Vector3.new(1006, 104, 6), -UP * 3, 0), nil, "a ray that stops short of it: nothing, no query")
	eq(w.cast(CFrame.new(1006, 103, 6), Vector3.new(1.8, 2, 0.8), Vector3.new(0, 0, -2), 0), nil, "a cast inside: nothing")
	eq(w.overlap(CFrame.new(1006, 103, 6), Vector3.new(1.85, 2, 0.85)), false, "an overlap inside: nothing")
	eq(w.ray(Vector3.new(1006, 102, 6), -UP * 1.9995, 0), nil, "a ray ending just over the top: nothing")
	eq(M.rays, 0, "no ray asked")
	-- (the floor sensor over it: one answer for its 5 rays, no ray asked; the same as the rays give)
	local Sense = __T3("world/trajectory/sense")
	local calls = 0
	local wc = setmetatable({ ray = function(...) calls = calls + 1 return w.ray(...) end }, { __index = w })
	local f = Sense.floor(wc, Vector3.new(1006, 103.2, 6), CFrame.new(), Vector3.new(2, 2, 1), 1, true, 0, 0, nil, 2, 3)
	eq(calls, 0, "the floor sensor over it: no ray")
	check(f.found and math.abs(f.y - 100) < 1e-9 and f.part == floor and f.normal == UP and f.hits == 5, "found: the top, the floor, 5 hits")
	local fr = Sense.floor(setmetatable({ flatFloor = false }, { __index = w }), Vector3.new(1006, 103.2, 6), CFrame.new(), Vector3.new(2, 2, 1), 1, true, 0, 0, nil, 2, 3)
	check(fr.found and math.abs(fr.y - f.y) < 1e-9 and fr.part == f.part and fr.hits == f.hits, "the same as its rays")
	-- (a body turned 30 degrees, a sensor reaching short of the floor, one over the floor's edge: the rays)
	calls = 0
	Sense.floor(wc, Vector3.new(1006, 103.2, 6), CFrame.Angles(0, math.rad(30), 0), Vector3.new(2, 2, 1), 1, true, 0, 0, nil, 2, 3)
	eq(calls, 0, "turned: still one answer")
	local short = Sense.floor(wc, Vector3.new(1006, 106, 6), CFrame.new(), Vector3.new(2, 2, 1), 1, false, 0, 0, nil, 2, 3)
	check(not short.found, "too high over it: no floor")
	calls = 0
	Sense.floor(wc, Vector3.new(1099.9, 103.2, 6), CFrame.new(), Vector3.new(2, 2, 1), 1, true, 0, 0, nil, 2, 3)
	check(calls > 0, "over the floor's edge: rays")
	-- (a mesh floor: its collision shape isn't its box, always asked)
	local mesh = Instance.new("MeshPart")
	mesh.Name, mesh.Anchored, mesh.Size, mesh.Position = "MeshFloor", true, Vector3.new(20, 1, 20), Vector3.new(1050, 299.5, 0)
	mesh.Parent = world
	local w3 = TR:world({}, {})
	w3.ray(Vector3.new(1050, 302, 0), -UP * 5, 0)
	M.rays = 0
	w3.ray(Vector3.new(1050.5, 302, 0.5), -UP * 5, 0)
	eq(M.rays, 1, "a MeshPart floor: asked every time")
	-- (next to the wall the space isn't empty: the queries are asked)
	M.rays = 0
	local hw = w.ray(Vector3.new(1076, 102, 0), -UP * 5, 0)
	check(hw ~= nil and M.rays >= 1, "next to the wall: asked")
	local c = w.cast(CFrame.new(1076, 103, 0), Vector3.new(1.8, 2, 0.8), Vector3.new(4, 0, 0), 0)
	check(c ~= nil and math.abs(c.dist - 2.1) < 1e-3, "and the wall is met (" .. tostring(c and c.dist) .. ")")
	-- (a turned floor: not a plain flat top along the axes, always asked)
	local tilted = part("Tilted", Vector3.new(20, 1, 20), Vector3.new(1050, 199.5, 0))
	tilted.CFrame = CFrame.new(1050, 199.5, 0) * CFrame.Angles(0, math.rad(30), 0)
	local w2 = TR:world({}, {})
	w2.ray(Vector3.new(1050, 202, 0), -UP * 5, 0)
	M.rays = 0
	w2.ray(Vector3.new(1050.5, 202, 0.5), -UP * 5, 0)
	eq(M.rays, 1, "a floor turned 30 degrees: asked every time")
	tilted:Destroy()
end
section("a moving part sliding over a checked floor is still met")
do
	local Sense = __T3("world/trajectory/sense")
	local plat = Instance.new("Part")
	plat.Anchored, plat.Size, plat.Position = false, Vector3.new(6, 1, 6), Vector3.new(1030, 101.5, 0)
	plat.Parent = world
	local movers = { { part = plat, o = plat.Position, v = Vector3.new(4, 0, 0), w = Vector3.zero, carry = true, r = plat.Size.Magnitude / 2, cache = {} } }
	local w = TR:world(movers, {})
	-- (the floor under 1040 learnt while the platform is 10 studs away; at 2.5 s it is under the sensor)
	local h0 = w.ray(Vector3.new(1040, 103.5, 0), -UP * 6, 0)
	check(h0 ~= nil and h0.part == floor, "the floor first")
	local f = Sense.floor(w, Vector3.new(1040, 103.5, 0), CFrame.new(), Vector3.new(2, 2, 1), 1, true, 0, 2.5, nil, 2, 3)
	check(f.found and math.abs(f.y - 102) < 1e-6 and f.part == plat, "2.5 s on: the platform's top (" .. tostring(f.y) .. ")")
	local f0 = Sense.floor(w, Vector3.new(1040, 103.5, 0), CFrame.new(), Vector3.new(2, 2, 1), 1, true, 0, 0, nil, 2, 3)
	check(f0.found and math.abs(f0.y - 100) < 1e-6 and f0.part == floor, "now: the floor (" .. tostring(f0.y) .. ")")
	plat:Destroy()
end
world:Destroy()
Sim.JUMP_SCALE = 1
M.boundsMargin = 0
finish()
