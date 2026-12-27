-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: turned and tilted parts (a ramp with walls standing square on it, Tower of True Skill's),
-- the run-up beside a wall, and the straight jump instead of the way back over another platform
-- (headless; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
local Flyer = __T3("world/auto/flyer")
local Air = __T3("world/auto/airpath")
local Style = __T3("world/auto/style")
local Drive = __T3("world/auto/drive")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoTiltWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, cf)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size = name, true, size
	p.CFrame = typeof(cf) == "CFrame" and cf or CFrame.new(cf)
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local function mapOf()
	local m = Floors.Map.new({ E.char.model }, 89)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	m:split()
	return m
end

section("the way out of a tilted box, against tries in all directions")
do
	-- (is the body's box clear of a tilted one? Sampled points of both)
	local rng = Random.new(3)
	local function points(cf, h, n)
		local out = {}
		for i = 0, n do for j = 0, n do for k = 0, n do
			out[#out + 1] = cf * V((i / n * 2 - 1) * h.X, (j / n * 2 - 1) * h.Y, (k / n * 2 - 1) * h.Z)
		end end end
		return out
	end
	local apart, shallow, wrong, tooFar = 0, 0, 0, 0
	for _ = 1, 60 do
		local half = V(rng:NextNumber(0.5, 2), rng:NextNumber(0.5, 4), rng:NextNumber(0.5, 2))
		local cf = CFrame.new(0, 0, 0) * CFrame.Angles(rng:NextNumber(-1, 1), rng:NextNumber(-3, 3), rng:NextNumber(-1, 1))
		local s = { cf = cf, half = half }
		local yaw = rng:NextNumber(-3, 3)
		local x, y, z, fx, fz = rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), math.sin(yaw), math.cos(yaw)
		local function inside(ox, oy, oz)
			local c = V(x + ox, y + 0.5 + oy, z + oz)
			local bcf = CFrame.lookAt(c, c + V(fx, 0, fz))
			local deep = 0
			for _, p in ipairs(points(bcf, V(1, 1.5, 0.5), 8)) do
				local q = cf:PointToObjectSpace(p)
				deep = math.max(deep, math.min(half.X - math.abs(q.X), half.Y - math.abs(q.Y), half.Z - math.abs(q.Z)))
			end
			for _, p in ipairs(points(cf, half, 8)) do
				local q = bcf:PointToObjectSpace(p)
				deep = math.max(deep, math.min(1 - math.abs(q.X), 1.5 - math.abs(q.Y), 0.5 - math.abs(q.Z)))
			end
			return deep
		end
		local p, nx, ny, nz = Flyer.tiltOut(s, x, z, y - 1, y + 2, fx, fz, 1, 0.5)
		if not p then
			apart = apart + 1
			if inside(0, 0, 0) > 1e-6 then wrong = wrong + 1 end
		else
			near(nx * nx + ny * ny + nz * nz, 1, 1e-6, "a direction")
			if inside(nx * p, ny * p, nz * p) > 1e-3 then wrong = wrong + 1 end
			-- (no way out is much shorter)
			if p > 0.3 and inside(nx * p * 0.6, ny * p * 0.6, nz * p * 0.6) <= 0 then tooFar = tooFar + 1 end
			if p < 0.3 then shallow = shallow + 1 end
		end
	end
	eq(wrong, 0, "apart when it says so, and after the push (" .. apart .. " apart)")
	check(apart > 5 and apart < 55, "both happen")
	check(tooFar <= 3, "not pushed farther than needed (" .. tooFar .. ")")
end

-- (True Skill's ramp, 35 degrees up along +Z, 2 wide; a wall 1 or 2 thick square on it at `at` studs along it, so it leans
-- back over whoever comes up)
local tilt = CFrame.new(0, Y, 0) * CFrame.fromMatrix(Vector3.zero, V(1, 0, 0), V(0, math.cos(math.rad(35)), -math.sin(math.rad(35))))
local function ramp(at)
	local r = part("Ramp", V(2, 1, 40), tilt)
	local w = part("Wall", V(2, 13, 2), tilt * CFrame.new(0, 7, -at))
	return r, w
end

section("a steep ramp is a floor with room to stand")
do
	local r = part("Ramp", V(2, 1, 40), tilt)
	local m = mapOf()
	local f = m.byPart[r]
	check(f ~= nil and f.normal.Y < 0.83, "35 degrees")
	eq(Sampler.room(f, body, E.trajectory:world()), true, "room on it")
	-- (one under something low has none)
	part("Lid", V(6, 1, 48), tilt * CFrame.new(0, 3, 0))
	eq(Sampler.room(f, body, E.trajectory:world()), false, "none under a lid")
	clear()
end

section("a wall leaning over the ramp: quick flights don't rise through it")
do
	local r = ramp(0)
	local m = mapOf()
	local own = m.pieces[r]
	eq(own and #own, 2, "the wall makes two of it")
	local lo, hi = own[1], own[2]
	if lo.c.Y > hi.c.Y then lo, hi = hi, lo end
	local world = E.trajectory:world()
	local step = { kind = "wrap", from = lo, to = hi, p = Floors.nearest(lo, hi.c, 0), q = Floors.nearest(hi, lo.c, 0), time = 0, technique = true }
	local _, _, grid = Air.ways(lo, hi, body, world, nil, 4)
	local fly = Flyer.new(grid, body, nil, nil)
	-- (straight at it, from one and two studs before it)
	local through = 0
	for _, back in ipairs({ 0.6, 1.2, 2 }) do
		local p = Floors.nearest(lo, hi.c, back)
		local q = Floors.nearest(hi, p, 0.5)
		for _, side in ipairs({ 0, 1 }) do
			local rec = Sampler.recipe({ p, q }, side, 0, body, lo, hi)
			if rec and fly(rec) then through = through + 1 end
		end
	end
	eq(through, 0, "not one gets through")
	local hits = Sampler.search(step, body, world, nil, { seed = 7, tries = 1500, time = 60 })
	check(hits ~= nil and #hits > 0, "round it: a way is found")
	local out = 0
	for _, p in ipairs(hits and hits[1].pts or {}) do out = math.max(out, math.abs(p.X)) end
	check(out > 1.4, "beside it (" .. string.format("%.1f", out) .. " studs out)")
	clear()
end

section("the run-up: no farther back than the body fits as it faces")
do
	local a = part("A", V(4, 1, 2), V(0, Y, 0))
	part("Back", V(1, 12, 2), V(2.5, Y + 6.5, 0)) -- (a wall on its end)
	local b = part("B", V(4, 1, 4), V(-13, Y, 0))
	local m = mapOf()
	local world = E.trajectory:world()
	local function play(yaw)
		local r = Route.new(m, m.byPart[a], V(0, Y + 0.5, 0), m.byPart[b], m.byPart[b].c, body, world, { yaw = yaw })
		r:run()
		local st = r.result.reached and r.result.steps[1]
		return st, st and st.recipes[st.index or 1]
	end
	local st, rec = play(0)
	check(st ~= nil, "a way")
	-- (looking along Z it goes with a key held sideways: a stud each way, not half a stud)
	local d = Drive.new({ st }, body)
	d:enter(1)
	local size = V(1.9, 4, 0.9)
	local at = d.runup + V(0, G, 0)
	check(not world.overlap(CFrame.lookAt(at, at + rec.look), size), "room at the run-up point (" .. tostring(rec.runup) .. " back)")
	-- (nothing behind: all of it)
	clear()
	a, b = part("A", V(8, 1, 2), V(2, Y, 0)), part("B", V(4, 1, 4), V(-13, Y, 0))
	m = mapOf() world = E.trajectory:world()
	st, rec = play(0)
	eq(rec and rec.runup, nil, "no wall: the whole run-up")
	clear()
end

section("the straight jump, not back over another platform")
do
	-- (a shelf with a wall across it, and a platform beside it to go round by; the same shelf goes on behind the wall)
	local a = part("A", V(2, 1, 5), V(0, Y, -4.5))
	local b = part("B", V(2, 1, 5), V(0, Y, 2.5))
	part("Wall", V(2, 14, 1.9), V(0, Y + 4, -1))
	local x = part("X", V(4, 1, 4), V(10, Y, -8))
	local m = mapOf()
	local world = E.trajectory:world()
	local fa, fb, fx = m.byPart[a], m.byPart[b], m.byPart[x]
	local r = Route.new(m, fa, V(0, Y + 0.5, -6), fb, fb.c, body, world, {})
	-- (a way back over X, as if no recipe made the straight one)
	r.result = { reached = true, steps = { { kind = "jump", from = fa, to = fx }, { kind = "jump", from = fx, to = fb }, { kind = "walk", from = fb, to = fb } } }
	r.at = { [fa] = V(0, Y + 0.5, -6) }
	local j = r:straightNext()
	check(j and j.a == fa and j.b == fb, "it is the one to look for")
	local ok = false
	for _ = 1, 4 do
		if not j then break end
		ok = r:straight(j, nil)
		if ok then break end
		j = r:straightNext()
	end
	eq(ok, true, "found")
	eq(r.pairs[fa][fb].straight, true, "and as good as any jump")
	eq(r:straightNext(), nil, "nothing more to look for")
	-- (a platform on the way is no way back)
	r = Route.new(m, fa, fa.c, fb, fb.c, body, world, {})
	r.result = { reached = true, steps = { { kind = "jump", from = fx, to = fa }, { kind = "jump", from = fa, to = fb } } }
	eq(r:straightNext(), nil, "one between them: as it is")
	clear()
end

finish()
