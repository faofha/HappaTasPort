-- ================================================================================================
-- TASpectrum 3.5: walls in the air in shift lock as a rigid body meets them (world/trajectory/contact), alone, in the
-- sim (world/trajectory/sim) and in the exact quick flights (world/auto/flyer). LIVE: jumps at a wall 60 wide and 120
-- high (its face at z -10) measured in the game step by step: { name, key, yaw, friction, elasticity, the state it
-- began to fall with { x, y, z, vx, vy, vz, wx, wy, wz, its rotation vector }, { steps later, x, y, z } } (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Contact = __T3("world/trajectory/contact")
local Sim = __T3("world/trajectory/sim")
local Flyer, Floors, Air = __T3("world/auto/flyer"), __T3("world/auto/floors"), __T3("world/auto/airpath")
local LIVE = {
	{ "e2", "W", 30, 0.0030, 0.0050, { 0.0000, 10.2215, -8.0125, 0.0000, 53.1530, -3.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.5236, 0.0000 }, { { 57, -1.827, 17.212, -9.057 }, { 114, -4.707, 13.133, -9.044 }, { 172, -7.354, -2.372, -9.074 }, { 228, -9.283, -28.194, -9.071 } } },
	{ "e3", "D", 45, 0.0030, 0.0050, { 0.0000, 10.2215, -8.0125, 0.0000, 53.1530, -3.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.7854, 0.0000 }, { { 57, 2.042, 17.214, -8.937 }, { 115, 4.491, 12.967, -8.931 }, { 171, 6.984, -2.002, -8.954 }, { 227, 9.619, -27.633, -8.966 } } },
	{ "e4", "D", 110, 0.0030, 0.0050, { 0.0000, 10.4396, -8.0250, 0.0000, 52.3360, -3.0000, 0.0000, 0.0000, 0.0000, 0.0000, 1.9199, 0.0000 }, { { 57, -1.098, 17.234, -8.878 }, { 114, -2.477, 12.958, -8.869 }, { 172, -3.865, -2.747, -8.897 }, { 227, -5.126, -28.203, -8.885 } } },
	{ "e8", "W", 30, 0.3000, 0.5000, { 0.0000, 10.2215, -8.0125, 0.0000, 53.1530, -3.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.5236, 0.0000 }, { { 57, -1.739, 16.752, -9.043 }, { 115, -4.420, 11.685, -9.057 }, { 171, -6.712, -3.235, -9.069 }, { 227, -8.543, -26.554, -9.068 } } },
	{ "e9", "D", 45, 0.3000, 0.5000, { 0.0000, 10.2215, -8.0125, 0.0000, 53.1530, -3.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.7854, 0.0000 }, { { 57, 2.027, 16.918, -8.944 }, { 115, 4.412, 12.081, -8.940 }, { 171, 6.840, -2.991, -8.962 }, { 228, 9.404, -27.122, -8.955 } } },
	{ "e11", "D", 45, 0.3000, 0.5000, { 0.0000, 10.2215, -4.5333, 0.0000, 53.1530, -8.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.7854, 0.0000 }, { { 57, 2.243, 17.215, -7.091 }, { 114, 4.780, 13.298, -8.913 }, { 171, 7.181, -0.891, -8.953 }, { 228, 9.737, -23.988, -8.955 } } },
}
local h, g = 1 / 240, 196.2
local function look(yaw) return -math.sin(yaw), -math.cos(yaw) end
-- the walk with that key, and the turn to it
local function walk(key, yaw)
	local x, z = look(yaw)
	if key == "D" then return -z * 16, x * 16, -math.pi / 2 end
	return x * 16, z * 16, 0
end
local HEAD = { { 0, 1, 1, 0.5 }, { 1.5, 1, 0.5, 0.5 } }
local function step(s, walls, wx, wz, turn)
	Contact.touch(s, walls, h)
	local ax, az, gx, gz = Contact.unstickStep(s, h, g, wx, wz)
	local sx, sz = (gx - s.vx) * 0.625, (gz - s.vz) * 0.625
	local l = math.sqrt(sx * sx + sz * sz)
	if l > 143 * h then sx, sz = sx * 143 * h / l, sz * 143 * h / l end
	Contact.solve(s, h, s.vx + sx + ax, s.vy - g * h, s.vz + sz + az, turn)
end
local function body(c)
	local s, a = Contact.new({ { 0, 1, 1, 0.5 }, { 1.5, 1, 0.5, 0.5 } }), c[6]
	s.x, s.y, s.z, s.vx, s.vy, s.vz, s.wx, s.wy, s.wz = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]
	Contact.face(s, math.rad(c[3]))
	Contact.falling(s)
	return s
end

section("live jumps at a wall: where it is a quarter, a half, three quarters of the way and at the end")
for _, c in ipairs(LIVE) do
	local s, yaw = body(c), math.rad(c[3])
	local wall = { x = 0, y = 0, z = -10.5, r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, hx = 30, hy = 60, hz = 0.5, mu = c[4], el = c[5] }
	local wx, wz, turn = walk(c[2], yaw)
	local n = 0
	for _, m in ipairs(c[7]) do
		while n < m[1] do n = n + 1; Contact.face(s, yaw); step(s, { wall }, wx, wz, turn) end
		local off = math.sqrt((s.x - m[2]) ^ 2 + (s.z - m[4]) ^ 2)
		check(off < 0.25 and math.abs(s.y - m[3]) < 0.6, string.format("%s after %d: %.2f %.2f %.2f, live %.2f %.2f %.2f", c[1], m[1], s.x, s.y, s.z, m[2], m[3], m[4]))
	end
end

section("the spin: walking to its side it goes on turning at 8 rad/s though it faces the camera")
do
	local s = Contact.new(HEAD)
	Contact.falling(s)
	for _ = 1, 60 do Contact.free(s, h, -math.pi / 2, true) end
	near(s.wy, -8, 1e-3, "with D")
	for _ = 1, 60 do Contact.free(s, h, 0, true) end
	near(s.wy, 0, 1e-3, "and stops")
end

section("tipped over by a wall, the humanoid stands it up again")
do
	local s = Contact.new(HEAD)
	s.wx = 3
	check(Contact.leaning(s), "tipping")
	local most = 0
	for _ = 1, 240 do Contact.solve(s, h, 0, 0, 0, 0) most = math.max(most, math.abs(s.r[8])) end
	check(most > 0.01 and most < 0.3, "leans a little (" .. most .. ")")
	check(math.abs(s.r[8]) < 0.01 and s.r[5] > 0.999, "straight a second later")
end

section("unstick: pushed off what it touches from 0.1 s of not falling half a stud, never while it falls")
do
	local wall = { x = 0, y = 0, z = -1.004, r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, hx = 5, hy = 50, hz = 0.5, mu = 0.3, el = 0.5 }
	local function push(vy)
		local s = Contact.new({ { 0, 1, 1, 0.5 } })
		Contact.falling(s)
		local first, most = nil, 0
		for i = 1, 60 do
			s.y = s.y + vy * h
			Contact.touch(s, { wall })
			local _, az, _, wz = Contact.unstickStep(s, h, g, 0, -16)
			if az > 0 then first = first or i; most = math.max(most, az); near(wz, 0, 1e-6, "the walk into it is gone") end
		end
		return first, most
	end
	local at, most = push(20)
	eq(at, 25, "rising: from the 25th step on")
	check(most > 1 and most <= 4 * g * h, "up to four times gravity (" .. most .. " a step)")
	eq(push(-20), nil, "falling 20 studs/s: never")
end

section("squeezed, square, free")
do
	local s = Contact.new({ { 0, 1, 1, 0.5 } })
	local function side(x) return { x = x, y = 0, z = 0, r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, hx = 0.5, hy = 5, hz = 5, mu = 0.3, el = 0.5 } end
	Contact.touch(s, { side(1.49), side(-1.49) })
	check(Contact.squeezed(s), "between two walls")
	Contact.touch(s, { side(1.49) })
	check(not Contact.squeezed(s) and Contact.square(s), "one: only square on it")
	Contact.face(s, math.rad(20))
	Contact.touch(s, { side(1.49) })
	check(s.points.n > 0 and not Contact.square(s), "turned 20 degrees: on its corner")
	local a = math.rad(20) -- (a post's edge in the middle of its side)
	local post = side(0) post.hz = 0.5 post.hx = 0.5
	local q = math.sqrt(0.5)
	local c65, s65 = math.cos(math.rad(65)), math.sin(math.rad(65))
	post.r = { c65, 0, s65, 0, 1, 0, -s65, 0, c65 }
	post.x, post.z = math.cos(a) * (1 + q - 0.01), -math.sin(a) * (1 + q - 0.01)
	Contact.touch(s, { post })
	check(s.points.n > 0 and not Contact.square(s), "its side on a post's edge: not square")
	eq(Contact.touch(s, { side(3) }), 0, "a stud and a half off: nothing")
end

local folder = Instance.new("Folder")
folder.Name = "ContactWorld"
folder.Parent = workspace
local function part(size, pos, cls)
	local p = Instance.new("Part")
	p.Anchored, p.Size, p.Position = true, size, pos
	if cls then p.Shape = cls end
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local start = E.trajectory:start(false)
start.walkSpeed, start.jumpSpeed, start.gravity = 16, 50, g

section("the sim: the same jumps")
do
	eq(Sim.RIGID, true, "it uses the contacts")
	local Y = 500
	part(Vector3.new(60, 120, 1), Vector3.new(0, Y, -10.5))
	local world = E.trajectory:world()
	for _, c in ipairs(LIVE) do
		if c[5] > 0.4 then
			local a, yaw = c[6], math.rad(c[3])
			local lx, lz = look(yaw)
			local wx, wz = walk(c[2], yaw)
			local st = table.clone(start)
			st.pos, st.vel = Vector3.new(a[1], a[2] + Y, a[3]), Vector3.new(a[4], a[5], a[6])
			st.cf = CFrame.lookAt(Vector3.zero, Vector3.new(lx, 0, lz))
			st.onFloor, st.offTime, st.airJumped, st.jumping, st.state, st.timer, st.spin, st.autoRotate = false, 1, true, false, "Freefall", 0, 0, false
			st.frameSteps, st.stepsPerFrame, st.fallTime, st.fallY = { 1 }, 1, 0, a[2] + Y
			local function run(rigid)
				Sim.RIGID = rigid
				local pts = Sim.run(st, { script = { { t = 0, face = Vector3.new(lx, 0, lz), move = Vector3.new(wx, 0, wz).Unit } } }, world, { time = 0.95, every = h })
				Sim.RIGID = true
				local worst = 0
				for _, m in ipairs(c[7]) do
					local p = pts[m[1] + 1]
					if p then worst = math.max(worst, math.sqrt((p.X - m[2]) ^ 2 + (p.Z - m[4]) ^ 2)) end
				end
				return worst
			end
			local new, old = run(true), run(false)
			check(new < 0.4, string.format("%s: at most %.2f studs off the game's (%.2f by the rules before)", c[1], new, old))
			check(new < old, c[1] .. ": nearer than those")
		end
	end
	clear()
end

section("which walls it takes: boxes; anything round, moving or special leaves it to the rules before")
do
	local Y = 700
	local near1 = Vector3.new(2.3, 3, 2.3)
	local w = part(Vector3.new(1, 20, 10), Vector3.new(2, Y, 0))
	local world = E.trajectory:world()
	local list = world.walls(Vector3.new(0, Y, 0), near1)
	eq(list and #list, 1, "a block")
	near(list[1].x, 2, 1e-6, "where it is") near(list[1].hy, 10, 1e-6, "its height") near(list[1].mu, 0.3, 1e-6, "Plastic on Plastic")
	eq(#world.walls(Vector3.new(0, Y + 100, 0), near1), 0, "nothing near: an empty list")
	part(Vector3.new(20, 1, 1), Vector3.new(-2, Y, 0), Enum.PartType.Cylinder)
	world = E.trajectory:world()
	eq(world.walls(Vector3.new(0, Y, 0), near1), false, "a cylinder too")
	check(Sim.rigid(start), "this body")
	local big = table.clone(start) big.box = Vector3.new(3, 2, 2)
	check(not Sim.rigid(big), "not one of another size")
	clear()
end

section("the exact quick flight goes where the sim goes")
do
	local Y = 900
	local a, b = part(Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)), part(Vector3.new(8, 1, 8), Vector3.new(4, Y - 4, -14))
	part(Vector3.new(6, 24, 1), Vector3.new(-3.2, Y, -7))
	local world = E.trajectory:world()
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	local grid = Air.grid(fa, fb, start, world)
	local c = Vector3.new(0, 0, -1)
	local r = { name = "t", p = Vector3.new(0.2, Y + 0.5, -2), dir = c, look = c, run = false, span = 0.9,
		script = { { t = 0, face = c, move = c, toward = Vector3.new(0.2, Y, -40) }, { t = 0.1, tap = true, face = c, move = c, toward = Vector3.new(0.2, Y, -40) },
			{ t = 0.2, face = Vector3.new(-0.6, 0, -0.8), toward = Vector3.new(0.2, Y, -40) } } }
	local st = table.clone(start)
	st.pos, st.vel, st.cf = r.p + Vector3.new(0, start.ground, 0), Vector3.zero, CFrame.lookAt(Vector3.zero, c)
	st.onFloor, st.offTime, st.state, st.floorNormal, st.autoRotate, st.frameSteps = true, 0, "Running", Vector3.yAxis, false, { 1 }
	local pts, info = Sim.run(st, { script = r.script }, world, { time = 0.6, every = h })
	check(info.wallPart ~= nil, "it meets the wall")
	local fly = table.clone(start) fly.frameSteps = { 1 }
	local function off(exact)
		local worst = 0
		Flyer.trace = function(x, y, z, _, _, _, _, t)
			local p = pts[math.floor(t / h + 0.5) + 1]
			if p and t < 0.55 then worst = math.max(worst, math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2)) end
		end
		Flyer.new(grid, fly, nil, nil, exact)(r)
		Flyer.trace = nil
		return worst
	end
	local exact, rough = off(true), off(false)
	check(exact < 0.3, string.format("within %.2f studs of it (the rough one %.2f)", exact, rough))
	check(exact < rough, "nearer than the rough one")
	clear()
end

section("a corner past a wall's corner: the face it came in through throws it back (live)")
do
	-- (where it was as it hit, its speed, its yaw; the wall 1 thick, 4 long, turned 7.5 degrees; the speed after it, live)
	for _, c in ipairs({ { -0.348, 0.254, -13.8, 8.1, 26.7, 5.7, 5.1 }, { -0.352, 0.258, -13.8, 8.1, 26.6, 5.7, 5.2 } }) do
		local s = Contact.new({ { 0, 1, 1, 0.5 }, { 1.5, 1, 0.5, 0.5 } })
		s.x, s.y, s.z, s.vx, s.vy, s.vz = c[1], 0, c[2], c[3], 0, c[4]
		Contact.face(s, math.rad(c[5]))
		local wall = { x = -1.663, y = 8, z = -1.772, r = { 0, -0.1306, 0.9914, 1, 0, 0, 0, 0.9914, 0.1306 }, hx = 12.5, hy = 2, hz = 0.5, mu = 0.3, el = 0.5 }
		check(Contact.touch(s, { wall }, h) > 0, "it touches")
		Contact.solve(s, h, s.vx, 0, s.vz, 0)
		check(math.abs(s.vx - c[6]) < 1 and math.abs(s.vz - c[7]) < 0.6, string.format("%.1f %.1f (live %.1f %.1f)", s.vx, s.vz, c[6], c[7]))
		-- (standing there: the way out that is nearest, as before)
		s.x, s.z = c[1], c[2]
		Contact.face(s, math.rad(c[5]))
		check(Contact.touch(s, { wall }) > 0 and s.points[1].nx < 0.5, "with no step before it: another one, nearer")
	end
end

section("the contacts begun in the middle of a jump go on as those from its start")
do
	local Y = 500
	part(Vector3.new(6, 1, 6), Vector3.new(0, Y - 0.5, 0))
	part(Vector3.new(30, 60, 1), Vector3.new(0, Y, -6))
	local face = Vector3.new(0, 0, -1)
	local function fly(turned)
		local st = table.clone(start)
		st.pos, st.vel, st.cf = Vector3.new(0, Y + start.ground, 2), face * 16, CFrame.lookAt(Vector3.zero, turned)
		st.onFloor, st.offTime, st.state, st.floorNormal, st.autoRotate, st.frameSteps = true, 0, "Running", Vector3.yAxis, false, { 1 }
		return (Sim.run(st, { script = { { t = 0, face = turned, move = face, tap = true } } }, E.trajectory:world(), { time = 1.1, every = h }))
	end
	local turned = Vector3.new(-0.5, 0, -0.866).Unit
	local a1, a2 = fly(face), fly(turned)
	-- (balls beside the takeoff, touched by nothing: the contacts take no round things, so the body starts in mid-air)
	for z = 2, 0.5, -1.5 do for y = 0, 9, 1.5 do part(Vector3.new(1, 1, 1), Vector3.new(-2, Y + y, z), Enum.PartType.Ball) end end
	for k, p in ipairs({ { a1, fly(face) }, { a2, fly(turned) } }) do
		local worst = 0
		for i = 1, #p[1] do worst = math.max(worst, (p[1][i] - p[2][i]).Magnitude) end
		check(worst < 0.02, string.format("the same way (%d: %.3f studs)", k, worst))
	end
	clear()
end

section("just past an edge, still Running: a wall's corner throws it back as live, and it doesn't spin yet")
do
	local Y = 500
	M.exactParts = true
	near(Contact.spun(-math.pi / 2, 1), -3.33, 0.01, "live -3.33 a step into the fall")
	near(Contact.spun(-math.pi / 2, 2), -5.28, 0.01, "-5.28")
	near(Contact.spun(-math.pi / 2, 4), -7.07, 0.01, "-7.07")
	near(Contact.spun(-math.pi / 2, 60), -8, 0.01, "-8.00 at last")
	-- (a bar a millionth off level, so it holds its height past the edge; the corner of a wall beside it)
	local bar = part(Vector3.new(1, 8, 1), Vector3.zero)
	bar.CFrame = CFrame.new(2.7393, Y - 0.5, -0.7381, -1.33514404e-05, -0.991436899, 0.130586892, -1, 1.32918358e-05, -8.7171793e-07, -8.7171793e-07, -0.130586892, -0.991436958)
	local wall = part(Vector3.new(25, 4, 1), Vector3.zero)
	wall.CFrame = CFrame.new(-1.663, Y + 11.5, -1.772, 0, -0.1306, 0.9914, 1, 0, 0, 0, 0.9914, 0.1306)
	local lx, lz = look(math.rad(30))
	local face = Vector3.new(lx, 0, lz)
	local way = Vector3.new(lz, 0, -lx)
	local st = table.clone(start)
	st.pos, st.vel, st.cf = Vector3.new(0.056, Y + start.ground, -0.062), way * 16, CFrame.lookAt(Vector3.zero, face)
	st.onFloor, st.offTime, st.state, st.floorNormal, st.autoRotate, st.frameSteps = true, 0, "Running", -bar.CFrame.RightVector, false, { 1 }
	local world = E.trajectory:world()
	local pts = Sim.run(st, { script = { { t = 0, face = face, move = way } } }, world, { time = 0.1, every = h })
	local v = (pts[11] - pts[10]) / h
	near(v.X, 5.6, 0.7, "back at 5.8 live, 13.9 before")
	near(v.Z, 4.8, 0.3, "and on at 4.8, 8.0 before")
	near(v.Y, 0, 0.05, "still level")
	near(pts[22].X, -0.193, 0.03, "0.09 s later where it was live")
	near(pts[22].Z, 0.505, 0.03, "sideways too")
	-- (the quick flight, on through the jump: as the sim's)
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-30, Y - 5, -30), Vector3.new(30, Y + 5, 30))
	local far = part(Vector3.new(4, 1, 4), Vector3.new(-9, Y - 0.5, 1))
	m:scan(Vector3.new(-30, Y - 5, -30), Vector3.new(30, Y + 5, 30))
	local grid = Air.grid(m.byPart[bar], m.byPart[far], start, world)
	local p = Vector3.new(2.05, Y, -1.22)
	local to = p + way * 60
	local r = { name = "t", p = p, dir = way, look = face, run = false, span = 0.9,
		script = { { t = 0, face = face, move = way, toward = to }, { t = 0.29, tap = true, face = face, move = way, toward = to } } }
	st = table.clone(st)
	st.pos, st.vel = p + Vector3.new(0, start.ground, 0), Vector3.zero
	local fly = table.clone(start) fly.frameSteps = { 1 }
	local function compare(what, most)
		local got, info = Sim.run(st, { script = { { t = 0, face = face, move = way }, { t = 0.29, tap = true, face = face, move = way } } }, world, { time = 0.6, every = h })
		check(info.wallPart == wall and got[90].Y > Y + start.ground + 0.5, what .. ": it meets it, then jumps")
		local worst, n = 0, 0
		Flyer.trace = function(x, y, z, _, _, _, _, t)
			local q = got[math.floor(t / h + 0.5) + 1]
			if q and t < 0.59 then worst, n = math.max(worst, (q - Vector3.new(x, y, z)).Magnitude), n + 1 end
		end
		Flyer.new(grid, fly, nil, nil, true)(r)
		Flyer.trace = nil
		check(n > 80 and worst < most, string.format("%s: the quick flight within %.3f studs of it (%d steps)", what, worst, n))
	end
	compare("the corner", 0.01)
	-- (across its way, not quite square: it stays pressed on it, past the edge and as it jumps)
	wall.CFrame = CFrame.lookAt(Vector3.new(0.056, Y + 11.5, -0.062) + way * 2, Vector3.new(0.056, Y + 11.5, -0.062)) * CFrame.Angles(0, 0.2, math.pi / 2)
	world = E.trajectory:world()
	grid = Air.grid(m.byPart[bar], m.byPart[far], start, world)
	compare("a wall across", 0.1)
	M.exactParts = nil
	clear()
end

section("into the corner of two walls: the same way in whatever order the engine lists them")
do
	local Y = 500
	M.exactParts = true
	local floor = part(Vector3.new(4, 1, 4), Vector3.new(0, Y - 0.5, 0))
	local walls = {}
	-- (one across its way, one beside it: it comes against both at once)
	walls[1] = part(Vector3.new(1, 30, 6), Vector3.zero)
	walls[1].CFrame = CFrame.new(-4.6, Y, 0) * CFrame.Angles(0, -0.5, 0)
	walls[2] = part(Vector3.new(4, 30, 1), Vector3.new(-4.4, Y, 1.4))
	local far = part(Vector3.new(4, 1, 4), Vector3.new(-9, Y - 0.5, 0))
	local lx, lz = look(math.rad(20))
	local face, way = Vector3.new(lx, 0, lz), Vector3.new(-1, 0, 0.35).Unit
	local st = table.clone(start)
	st.pos, st.vel, st.cf = Vector3.new(-1.2, Y + start.ground, 0), way * 16, CFrame.lookAt(Vector3.zero, face)
	st.onFloor, st.offTime, st.state, st.floorNormal, st.autoRotate, st.frameSteps = true, 0, "Running", Vector3.yAxis, false, { 1 }
	local function run(reversed)
		M.boundsReversed = reversed
		local world = E.trajectory:world()
		local pts, info = Sim.run(st, { script = { { t = 0, face = face, move = way }, { t = 0.02, tap = true, face = face, move = way } } }, world, { time = 0.5, every = h })
		local m = Floors.Map.new({ E.char.model })
		m:scan(Vector3.new(-30, Y - 5, -30), Vector3.new(30, Y + 5, 30))
		local grid = Air.grid(m.byPart[floor], m.byPart[far], start, world)
		local p = Vector3.new(-1.2, Y, 0)
		local to = p + way * 60
		local fly = table.clone(start) fly.frameSteps = { 1 }
		local flown = {}
		Flyer.trace = function(x, y, z) flown[#flown + 1] = Vector3.new(x, y, z) end
		Flyer.new(grid, fly, nil, nil, true)({ name = "t", p = p, dir = way, look = face, run = false, span = 0.5,
			script = { { t = 0, face = face, move = way, toward = to }, { t = 0.05, tap = true, face = face, move = way, toward = to } } })
		Flyer.trace = nil
		M.boundsReversed = nil
		return pts, info, flown
	end
	local a, info, fa = run(nil)
	local b, _, fb = run(true)
	check(info.wallPart ~= nil, "it meets them")
	local worst, worstF = 0, 0
	for i = 1, math.min(#a, #b) do worst = math.max(worst, (a[i] - b[i]).Magnitude) end
	for i = 1, math.min(#fa, #fb) do worstF = math.max(worstF, (fa[i] - fb[i]).Magnitude) end
	near(worst, 0, 1e-9, "the sim")
	check(#fa > 20 and #fa == #fb, "flown")
	near(worstF, 0, 1e-9, "the quick flight")
	M.exactParts = nil
	clear()
end
section("a corner beside the edge it still stands on: it hits it as in the air (live 0 of 23 tries got past, the sim all)")
do
	local Y = 500
	M.exactParts = true
	-- (live, 240 FPS: 0.03 s before it from the root's place, 12.4 and 10.1 studs/s; thrown back to -2.1, -7.0, then 3.1, -6.3)
	local bar = part(Vector3.new(9, 1, 1), Vector3.new(3.120, Y - 0.5, 0.990))
	local wall = part(Vector3.new(1, 25, 4), Vector3.new(-1.881, Y + 11.5, 1.490))
	local function L(d) local y = math.rad(d) return Vector3.new(-math.sin(y), 0, -math.cos(y)) end
	local face = L(-39.2)
	local way = Vector3.new(-0.775, 0, -0.632).Unit
	local st = table.clone(start)
	st.pos, st.vel, st.cf = Vector3.new(0, Y + start.ground, 0), way * 16, CFrame.lookAt(Vector3.zero, face)
	st.onFloor, st.offTime, st.state, st.floorNormal, st.autoRotate, st.frameSteps = true, 0, "Running", Vector3.yAxis, false, { 1 }
	local world = E.trajectory:world()
	local pts, info = Sim.run(st, { script = { { t = 0, face = face, move = way } } }, world, { time = 0.06, every = h })
	eq(info.wallPart, wall, "it meets the wall")
	check(pts[13].X > -0.36, "it doesn't get past it (" .. pts[13].X .. ")")
	near(pts[13].Z, -0.42, 0.08, "it goes on along it, slower")
	-- (the quick flight, over the same edge)
	local far = part(Vector3.new(4, 1, 4), Vector3.new(-9, Y - 0.5, -6))
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-30, Y - 5, -30), Vector3.new(30, Y + 5, 30))
	local grid = Air.grid(m.byPart[bar], m.byPart[far], start, world)
	local fly, p = table.clone(start), Vector3.new(0, Y, 0) - way * 1.2
	fly.frameSteps = { 1 }
	st = table.clone(st)
	st.pos, st.vel = p + Vector3.new(0, start.ground, 0), Vector3.zero
	local got = Sim.run(st, { script = { { t = 0, face = face, move = way }, { t = 0.2, tap = true, face = face, move = way } } }, world, { time = 0.4, every = h })
	local worst, n = 0, 0
	Flyer.trace = function(x, y, z, _, _, _, _, t)
		local q = got[math.floor(t / h + 0.5) + 1]
		if q and t < 0.39 then worst, n = math.max(worst, (q - Vector3.new(x, y, z)).Magnitude), n + 1 end
	end
	Flyer.new(grid, fly, nil, nil, true)({ name = "t", p = p, dir = way, look = face, run = false, span = 0.4,
		script = { { t = 0, face = face, move = way, toward = p + way * 60 }, { t = 0.2, tap = true, face = face, move = way, toward = p + way * 60 } } })
	Flyer.trace = nil
	check(n > 80 and worst < 0.02, string.format("the quick flight within %.3f studs of it (%d steps)", worst, n))
	M.exactParts = nil
	clear()
end

section("the rounds over the points end once they change nothing: the same as all of them")
do
	local settled, walls = Contact.SETTLED, { { x = 0, y = 0, z = -10.5, r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, hx = 30, hy = 60, hz = 0.5, mu = 0.3, el = 0.5 },
		{ x = 1.6, y = 14, z = -8, r = { math.cos(0.4), 0, math.sin(0.4), 0, 1, 0, -math.sin(0.4), 0, math.cos(0.4) }, hx = 0.4, hy = 9, hz = 1, mu = 0.3, el = 0.5 } }
	local function run(limit, yaw)
		Contact.SETTLED = limit
		local s, touched = body({ 0, 0, yaw, 0, 0, { -1, 10.2, -8.01, 3, 50, -6, 0, 0, 0 } }), 0
		for k = 1, 100 do
			Contact.face(s, math.rad(yaw + 0.2 * k))
			if Contact.touch(s, walls, h) > 0 then touched = touched + 1 end
			step(s, walls, 9, -13, -1)
		end
		Contact.SETTLED = settled
		return s, touched
	end
	for _, yaw in ipairs({ 5, 35, 80, 130, 200, 300 }) do
		local a, na = run(-1, yaw)
		local b = run(settled, yaw)
		check(na > 5, yaw .. ": it touches them (" .. na .. ")")
		local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
		check(d < 1e-4, yaw .. ": the same path (" .. d .. ")")
	end
end
finish()
