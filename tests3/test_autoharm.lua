-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: damage bricks (world/auto/danger, world/auto/route): the EToH kit's kill bricks cost
-- health for each touch. Floors with a price: a way without them when there is one near, over them when there isn't,
-- never along their sides when the jump goes another way too (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Danger = __T3("world/auto/danger")
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoHarmWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
-- a kit damage brick
local function brick(kind, size, pos, damage)
	local p = part("Kill Brick", size, pos)
	local c = Instance.new("Configuration")
	c.Name = "DamageBrickConfiguration"
	c:SetAttribute("Type", kind)
	if damage then c:SetAttribute("Damage", damage) end
	c.Parent = p
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local function top(p) return p.Position + V(0, p.Size.Y / 2, 0) end
local function flat(v) return V(v.X, 0, v.Z) end

section("what a touch costs: the kit's own table")
do
	eq(Danger.damage(part("Part", V(1, 1, 1), V(0, 0, 0))), nil, "no damage brick")
	eq(Danger.damage(brick("kills", V(1, 1, 1), V(0, 0, 0))), 5, "kills")
	eq(Danger.damage(brick("double", V(1, 1, 1), V(0, 0, 0))), 10, "double")
	eq(Danger.damage(brick("ouch", V(1, 1, 1), V(0, 0, 0))), 20, "ouch")
	eq(Danger.damage(brick("instakills", V(1, 1, 1), V(0, 0, 0))), math.huge, "instakills")
	eq(Danger.damage(brick("custom", V(1, 1, 1), V(0, 0, 0), 33)), 33, "custom: its own number")
	eq(Danger.damage(brick("custom", V(1, 1, 1), V(0, 0, 0))), 0, "custom without one")
	eq(Danger.damage(brick("heals", V(1, 1, 1), V(0, 0, 0))), 0, "a healing brick costs nothing")
	local off = brick("kills", V(1, 1, 1), V(0, 0, 0))
	off:SetAttribute("Activated", false)
	eq(Danger.damage(off), 0, "switched off")
	-- (older kits: a child with the kind's name)
	local old = part("Part", V(1, 1, 1), V(0, 0, 0))
	local v = Instance.new("BoolValue")
	v.Name = "ouch"
	v.Parent = old
	eq(Danger.damage(old), 20, "an older kit's: a child named after the kind")
	clear()
end

-- plans from s to g as the Pathfinder does; the parts the route stands on, the root's points in the air
local function plan(s, g, opts, from)
	local m = Floors.Map.new({ E.char.model }, nil, function(p)
		local d = Danger.damage(p)
		if d == nil then return false end
		if d <= 0 then return false end
		return d < 50 and d or true
	end)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	local r = Route.new(m, m.byPart[s], from or top(s), m.byPart[g], top(g), body, E.trajectory:world(), opts)
	r:run()
	local on, pts = {}, { f = {} }
	for _, st in ipairs(r.result.steps) do
		on[st.to.part] = true
		for i, p in ipairs(st.points or {}) do pts[#pts + 1] = p pts.f[#pts] = st.points.f and st.points.f[i] end
	end
	return r, on, pts, m
end

section("a damage brick is a floor with a price")
do
	-- (S and G 20 apart: a kill brick right between them, a safe part a little to the side)
	local s = part("S", V(6, 1, 6), V(0, Y, 0))
	local g = part("G", V(6, 1, 6), V(24, Y, 0))
	local kb = brick("kills", V(4, 1, 4), V(12, Y, 0))
	local r, on, _, m = plan(s, g)
	eq(m.byPart[kb] and m.byPart[kb].harm, 5, "the map knows its price")
	eq(#m.hazards, 0, "it isn't one of the parts never stepped on")
	check(r.result.reached and on[kb], "the only way: over it")
	local side = part("Side", V(4, 1, 4), V(12, Y, 7))
	r, on = plan(s, g)
	check(r.result.reached and on[side] and not on[kb], "a safe one beside it: over that")
	clear()
	-- (one that kills is never a floor)
	s, g = part("S", V(6, 1, 6), V(0, Y, 0)), part("G", V(6, 1, 6), V(24, Y, 0))
	kb = brick("instakills", V(4, 1, 4), V(12, Y, 0))
	r, on, _, m = plan(s, g)
	check(not r.result.reached and m.byPart[kb] == false, "one that kills at once never is")
	clear()
end

section("a jump keeps off the bricks it doesn't land on")
do
	-- (a kill wall across the straight way: low enough to jump over, or past its end)
	local s = part("S", V(10, 1, 10), V(0, Y, 0))
	local g = part("G", V(10, 1, 10), V(16, Y, 0))
	local wall = brick("kills", V(1, 9, 6), V(8, Y + 2, 2))
	local r, on, pts = plan(s, g)
	check(r.result.reached, "there is a way")
	eq(Danger.grazes({ wall }, pts, G), nil, "and it doesn't touch the wall")
	eq(Danger.grazes({ wall }, { V(8, Y + 4, 5.3) }, G), wall, "(a body beside it would)")
	eq(Danger.grazes({ wall }, { V(8, Y + 4, 6.8) }, G), nil, "(one a little farther out not)")
	clear()
end

section("the brick jumped off and the one landed on: their tops are no graze, their sides are")
do
	local kb = brick("kills", V(4, 6, 4), V(0, Y, 0)) -- (its top at Y + 3)
	eq(Danger.grazes({ kb }, { V(0, Y + 3 + G, 0) }, G, kb), nil, "standing on it")
	eq(Danger.grazes({ kb }, { V(0, Y + 3 + G + 4, 0) }, G, kb), nil, "over it")
	eq(Danger.grazes({ kb }, { V(2.6, Y + G, 0) }, G, kb), kb, "sliding down its side")
	eq(Danger.grazes({ kb }, { V(0, Y + 3 + G, 0) }, G), kb, "another jump's: its top counts too")
	clear()
end

section("the arms touch too: 2 studs out to either side, from the hip up (live: 5 health at a kill wall's corner)")
do
	local Flyer, Air = __T3("world/auto/flyer"), __T3("world/auto/airpath")
	local wall = brick("kills", V(1, 12, 6), V(0, Y, 0)) -- (its side at x 0.5)
	local function at(x, y, face)
		local pts = { V(x, y, 0) }
		pts.f = { face }
		return Danger.grazes({ wall }, pts, G)
	end
	eq(at(2.4, Y, V(0, 0, -1)), wall, "beside it, an arm on its side")
	eq(at(2.4, Y, V(-1, 0, 0)), nil, "facing it: nothing sticks out")
	eq(at(3, Y, V(0, 0, -1)), nil, "far enough for the arm")
	eq(at(1.5, Y + 6 + 1.5, V(0, 0, -1)), wall, "its top at the legs: they are only 1 out, near enough here")
	eq(at(2.4, Y + 6 + 1.5, V(0, 0, -1)), nil, "and not at arm's length, over it with the hip")
	eq(at(2.4, Y - 6 - 2.4, V(0, 0, -1)), wall, "under its lower edge: arms up")
	-- (the quick flight sees the same)
	local a0, b0 = part("A", V(4, 1, 4), V(3.2, Y - 3.5, 8)), part("B", V(4, 1, 4), V(3.2, Y - 3.5, -8))
	local m = Floors.Map.new({ E.char.model }, nil, function(p) local d = Danger.damage(p) return d and d > 0 and d or false end)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	local fa, fb = m.byPart[a0], m.byPart[b0]
	local grid = Air.grid(fa, fb, body, E.trajectory:world(), { wall })
	local fly = Flyer.new(grid, body, nil, { wall })
	local function hurt(x, side)
		local dir = V(0, 0, -1)
		local p, q = V(x, Y - 3, 6.4), V(x, Y - 3, -7)
		-- (side 1: D held, the body side on to its way: facing the wall or away from it)
		local yaw = side and math.atan2(-side.X, -side.Z) or 0
		local r = { p = p, dir = side or dir, span = 0.9, script = { { t = 0, toward = q, tap = true, face = side or dir } }, yaw = yaw }
		local _, _, h = fly(r)
		return h ~= nil
	end
	eq(hurt(2.5, nil), true, "a flight past it, facing the way: the arm")
	eq(hurt(2.5, V(-1, 0, 0)), false, "facing the wall")
	eq(hurt(3.2, nil), false, "farther out")
	clear()
end

section("what a jump's line costs: a hit when it touches a brick, another every " .. Danger.HIT_EVERY .. " s it stays at it")
do
	local wall = brick("kills", V(1, 12, 6), V(0, Y, 0))
	local two = brick("double", V(1, 12, 1), V(0, Y, 20))
	local function line(x, z0, z1, secs)
		local pts = { t = {}, f = {} }
		for i = 0, 60 do pts[i + 1], pts.t[i + 1], pts.f[i + 1] = V(x, Y, z0 + (z1 - z0) * i / 60), secs * i / 60, V(-1, 0, 0) end
		return pts
	end
	eq(Danger.cost({ wall, two }, line(3, -8, 8, 1), G), nil, "past them: nothing")
	eq(Danger.cost({ wall }, line(1.1, -8, 8, 1), G), 5 * 4, "along 6 studs of it, a body's width more, at 16 a second: four hits")
	eq(Danger.cost({ wall, two }, line(1.1, 17, 23, 0.2), G), 10, "past the double one: its own damage")
	local side = line(1.1, 17, 23, 0.4)
	for i = 1, 61 do side.f[i] = V(0, 0, -1) end
	eq(Danger.cost({ two }, side, G), 10 * 2, "slower, an arm on its side: twice")
	eq(Danger.cost({ wall }, line(1.1, 0, 0.1, 0.1), G), 5, "a touch: once")
	clear()
end

section("arms and legs swing: farther out they may touch it, no reason to leave a jump out but a price (3.5)")
do
	-- (measured live on an R6 body: arms 2.17 out, 1.6 ahead and 0.8 behind in the air; legs 1.5 ahead, 2 behind)
	local wall = brick("kills", V(1, 12, 6), V(0, Y, 0)) -- (its side at x 0.5)
	local function at(x, y, face, secs)
		local pts = { t = {}, f = {} }
		for i = 0, 40 do pts[i + 1], pts.t[i + 1], pts.f[i + 1] = V(x, y, 0), (secs or 0.1) * i / 40, face end
		return Danger.cost({ wall }, pts, G), Danger.grazes({ wall }, pts, G)
	end
	local to, from, side = V(-1, 0, 0), V(1, 0, 0), V(0, 0, 1)
	local cost, graze = at(2, Y, to)
	eq(cost, 5, "1.5 from it, facing it: the arms ahead")
	eq(graze, nil, "but it is not on its way")
	eq(at(2.4, Y, from), 5, "1.9 from it, its back to it: a leg behind")
	eq(at(2.7, Y, from), nil, "2.2: nothing")
	eq(at(2.3, Y, to), nil, "1.8, facing it: nothing")
	eq(at(2.65, Y, side), 5, "2.15 beside it: an arm")
	eq(at(2.8, Y, side), nil, "2.3: nothing")
	eq(at(2, Y, to, 0.65), 15, "staying there: again every " .. Danger.SWING_EVERY .. " s")
	-- (heights: over it with the hands, under it with the head)
	eq(at(2, Y - 6 - 2.3, to), 5, "under it: the arms up")
	eq(at(2, Y - 6 - 2.5, to), nil, "lower")
	eq(at(2.4, Y + 6 + 2.4, from), 5, "over it: the legs")
	eq(at(2.4, Y + 6 + 2.6, from), nil, "its feet as good as over it")
	eq(at(2, Y + 6 + 1.6, side), nil, "arms and their side: over it")
	clear()
end

section("walking and turning round beside a damage brick (3.5)")
do
	local wall = brick("kills", V(1, 12, 6), V(0, Y, 0))
	local two = brick("double", V(1, 12, 6), V(4.5, Y, 0))
	local function b(ax, az, bx, bz, own, y) return Danger.brush({ wall }, V(ax, (y or Y), az), V(bx, (y or Y), bz), G, own) end
	eq(b(2.5, 0, 2.5, 0), 5, "standing 2 studs beside it")
	eq(b(2.7, 0, 2.7, 0), 0, "2.2 beside it")
	eq(b(0.5 + 1.6, 3 + 1.6, 2.1, 4.6), 0, "off its corner: 2.26")
	eq(b(0.5 + 1.4, 3 + 1.4, 1.9, 4.4), 5, "off its corner: 1.98")
	eq(b(2.5, 12, 2.5, 6), 0, "a walk that ends before it")
	eq(b(2.5, 12, 2.5, -12), 10, "past it: 10 studs beside it, two hits")
	eq(b(2.5, 0, 2.5, 0, wall), 0, "the brick it is on: no")
	eq(Danger.brush({ wall, two }, V(2.25, Y, 0), V(2.25, Y, 0), G), 15, "one on either side: both")
	eq(b(2.5, 0, 2.5, 0, nil, Y + 6 - 0.6), 5, "its top a little over the feet: the legs swing over that")
	eq(b(2.5, 0, 2.5, 0, nil, Y + 6 - 0.4), 0, "a floor as good as level with its top")
	eq(b(2.5, 0, 2.5, 0, nil, Y - 6 - 4.6), 0, "its underside over the shoulders")
	eq(Danger.brush(nil, V(0, 0, 0), V(0, 0, 0), G), 0, "none around")
	clear()
end

section("only along a kill brick: taken when nothing else gets there")
do
	-- (a tunnel as wide as the body, a kill brick on one side of it)
	local s = part("S", V(6, 1, 2.4), V(0, Y, 0))
	local g = part("G", V(6, 1, 2.4), V(14, Y, 0))
	part("W1", V(20, 14, 1), V(7, Y + 5, 1.6))
	brick("kills", V(20, 14, 1), V(7, Y + 5, -1.6))
	local r = plan(s, g)
	check(not r.result.reached, "kept off it: no way")
	eq(r:unharm(), true, "there were jumps left out for that")
	r:run()
	check(r.result.reached, "taken now")
	check((r.result.steps[1].hurts or 0) >= 5, "and it says how much it hurts (" .. tostring(r.result.steps[1].hurts) .. ")")
	eq(r:unharm(), false, "nothing more to give in on")
	clear()
end

section("the sampler: a clean jump, or one along a brick when there is no other")
do
	-- (a floor 6 studs overhead: off the side and back in. A kill wall on one side of it; without the move of its own such a
	-- shape has, world/auto/upin)
	local UpIn = __T3("world/auto/upin")
	local may = UpIn.may
	UpIn.may = function() return false end
	local s = part("S", V(4, 1, 1), V(0, Y - 0.5, 0))
	local g = part("G", V(4, 1, 1), V(0, Y + 5.5, 0))
	local wall = brick("kills", V(8, 14, 1), V(0, Y + 5, 2.2))
	local r, _, _, m = plan(s, g)
	check(not r.result.reached, "no recipe makes it")
	local ok = false
	while ok == false do ok = r:sample() end
	check(ok == true, "the sampler does")
	r:run()
	local st
	for _, x in ipairs(r.result.steps) do if x.recipe == "sampled" then st = x end end
	check(st ~= nil and (st.hurts or 0) <= 10, "a clean one, an arm's swing near the wall at most " .. tostring(st and st.hurts))
	local clean = 0
	for _, rec in ipairs(st and st.recipes or {}) do if not Danger.grazes({ wall }, rec.pts, G) then clean = clean + 1 end end
	check(st ~= nil and clean == #st.recipes, "every way keeps off the wall (" .. clean .. ")")
	-- (kill walls on both long sides, 0.2 from the body side on, and plain ones at the ends)
	brick("kills", V(8, 14, 1), V(0, Y + 5, -2.2))
	wall.Position = V(0, Y + 5, 2.2)
	part("E1", V(1, 14, 8), V(3.2, Y + 5, 0)) part("E2", V(1, 14, 8), V(-3.2, Y + 5, 0))
	r = plan(s, g)
	ok = false
	while ok == false do ok = r:sample() end
	check(ok == true, "between two kill walls: still a way")
	r:run()
	st = nil
	for _, x in ipairs(r.result.steps) do if x.recipe == "sampled" then st = x end end
	check(st and (st.hurts or 0) >= 5, "it says how much it hurts (" .. tostring(st and st.hurts) .. ")")
	eq(m.byPart[wall] and m.byPart[wall].harm, 5, "(the wall's top is a floor with its price)")
	clear()
	UpIn.may = may
end

section("round the end of a kill wall: the map's ways keep off it, the sampler finds clean ones soon (live, True Skill 298)")
do
	local Sampler, Air = __T3("world/auto/sampler"), __T3("world/auto/airpath")
	local o = V(-162.6, Y - 728, 70)
	local a0 = brick("kills", V(1, 5, 1), V(162.6, 725.6, -64.9) + o)
	local wall = brick("kills", V(5, 12, 1), V(162.6, 729.1, -70.9) + o)
	local block = brick("kills", V(7, 5, 6), V(162.6, 725.6, -74.4) + o)
	local g0 = part("G", V(3, 1, 1), V(162.6, 730.6, -74.4) + o)
	local m = Floors.Map.new({ E.char.model }, nil, function(p) local d = Danger.damage(p) return d and d > 0 and d or false end)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	local a, b = m.byPart[a0], m.byPart[g0]
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0), harms = { a0, wall, block } }
	local world = E.trajectory:world()
	local ways, _, grid = Air.ways(a, b, body, world, nil, 5, step.harms)
	check(ways ~= nil and not grid.touch, "a way round it")
	local least = math.huge
	for _, w in ipairs(ways or {}) do
		for i = 2, #w.points do
			local p0, p1 = w.points[i - 1], w.points[i]
			for k = 0, 40 do
				local p = p0 + (p1 - p0) * (k / 40) - (wall.Position)
				local dx, dz = math.max(0, math.abs(p.X) - 2.5), math.max(0, math.abs(p.Z) - 0.5)
				least = math.min(least, math.sqrt(dx * dx + dz * dz))
			end
		end
	end
	check(least >= 0.6, "never nearer than " .. string.format("%.2f", least) .. " studs to the wall")
	for seed = 8, 9 do -- (about 2 seeds in 3 find such ways)
		local list, sims = Sampler.search(step, body, world, nil, { seed = seed, tries = 400 })
		-- (an arm brushes the corner at best, and swings by it: two hits; over the wall's top it is three and more)
		local cheap = 0
		for _, r in ipairs(list or {}) do
			local price = (Danger.cost(step.harms, r.pts, G, a0, g0) or 0) + Danger.brush(step.harms, r.p, r.p, G, a0)
			eq(r.hurts or 0, price, "says what it costs, the line-up beside the wall too")
			near(r.score, r.steady - (r.clear and 0 or Sampler.RUB) - (r.hurts or 0) * Sampler.HURTS, 1e-6, "ranked by it")
			if (r.hurts or 0) <= 10 then cheap = cheap + 1 end
		end
		check(list ~= nil and cheap >= 2 and (list[1].hurts or 0) <= 10, "seed " .. seed .. ": " .. cheap .. " ways that cost two hits at most in " .. sims .. " sims, " .. tostring(Sampler.lastFlights) .. " flights")
		check((Sampler.lastFlights or 1e9) <= 12000, "soon enough (" .. tostring(Sampler.lastFlights) .. " flights, " .. sims .. " sims, hurts " .. tostring(list and list[1].hurts) .. ")")
	end
	-- (a kill wall nobody gets past clean: a way that touches it, said so)
	for _, side in ipairs({ 1, -1 }) do brick("kills", V(8, 30, 1), V(162.6 + side * 7, 729.1, -70.9) + o) end
	m = Floors.Map.new({ E.char.model }, nil, function(p) local d = Danger.damage(p) return d and d > 0 and d or false end)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	step.harms = m.harms
	ways, _, grid = Air.ways(a, b, body, world, nil, 5, step.harms)
	check(grid ~= nil and grid.touch == true, "none that keeps off it: the map says so")
	clear()
	-- (one the body goes through, right across the way: through it, when nothing keeps off it)
	local s1, g1 = part("S", V(4, 1, 4), V(0, Y, 0)), part("G", V(4, 1, 4), V(9, Y, 0))
	local veil = brick("kills", V(1, 60, 60), V(4.5, Y, 0))
	veil.CanCollide = false
	m = Floors.Map.new({ E.char.model }, nil, function(p) local d = Danger.damage(p) return d and d > 0 and d or false end)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	ways, _, grid = Air.ways(m.byPart[s1], m.byPart[g1], body, world, nil, 5, { veil })
	check(ways ~= nil and #ways >= 1 and grid.touch == true, "a brick that isn't solid: through it")
	clear()
end

-- (the next jump past a damage brick: true made, false not, nil none left)
local function spare(r)
	local jump = r:spareNext()
	if not jump then return nil end
	check(jump.saved > 0, "it saves health (" .. tostring(jump.saved) .. ")")
	return r:spare(jump, nil)
end

section("over a kill brick on the way: a jump past it that no recipe makes is looked for, the cheaper way taken (3.5)")
do
	-- (live, True Skill 298: over a kill wall's top and down behind it; round its end hurts nobody)
	local o = V(-162.6, Y - 728, 70)
	local a0 = brick("kills", V(1, 5, 1), V(162.6, 725.6, -64.9) + o)
	local wall = brick("kills", V(5, 12, 1), V(162.6, 729.1, -70.9) + o)
	brick("kills", V(7, 5, 6), V(162.6, 725.6, -74.4) + o)
	local g0 = part("G", V(3, 1, 1), V(162.6, 730.6, -74.4) + o)
	local r, on = plan(a0, g0)
	check(r.result.reached and on[wall], "first over the wall's top")
	-- (the wrap round its end that the camera steers makes it as well, at the same price within a hair: as if none did)
	for a, row in pairs(r.pairs) do for b in pairs(row) do if a.part == a0 and b.part == g0 then row[b] = false end end end
	local ok, n = nil, 0
	repeat ok = spare(r) n = n + 1 until ok ~= false or n > 6
	eq(ok, true, "a jump past it is found")
	r:run(nil, true)
	on = {}
	for _, st in ipairs(r.result.steps) do on[st.to.part] = true if st.hurts then on.hurts = true end end
	check(r.result.reached and not on[wall], "and taken")
	check((r.result.steps[1].hurts or 0) <= 10, "at two hits, an arm's, at most (" .. tostring(r.result.steps[1].hurts) .. ")")
	eq(#r.result.steps, 2, "in one move")
	clear()
	-- (nothing to spare on a way without damage bricks; nor again when it didn't work)
	local s, g = part("S", V(6, 1, 6), V(0, Y, 0)), part("G", V(6, 1, 6), V(24, Y, 0))
	part("P", V(4, 1, 4), V(12, Y, 0))
	r = plan(s, g)
	eq(r:spareNext(), nil, "a way that hurts nobody: nothing to look for")
	-- (a jump of it that brushes along a brick: a cleaner one of the same two platforms)
	local st = r.result.steps[1]
	local old = r.pairs[st.from][st.to]
	st.hurts, old.hurts = 5, 5
	eq(r:spareNext(), nil, "one hit an arm may take: not worth a search")
	st.hurts, old.hurts = 10, 10
	local next1 = r:spareNext()
	check(next1 ~= nil and next1.a == st.from and next1.b == st.to and next1.saved == 10, "the same jump again, clean")
	-- (Search Power: the time and the sims for these, times as much)
	for _, k in ipairs({ { "spareSpent", Route.SPARE_TIME }, { "sampleSims", Route.SAMPLE_SIMS } }) do
		r[k[1]] = k[2]
		eq(r:spareNext(), nil, k[1] .. ": none left")
		r.more = 4
		check(r:spareNext() ~= nil, "four times as much: more")
		r[k[1]] = k[2] * 4
		eq(r:spareNext(), nil, "up to there")
		r[k[1]], r.more = nil, 1
	end
	-- (only one steady enough, and cheaper than what it is for)
	eq(r:sampleMove(next1.a, next1.b, nil, 1.5, 99), false, "none is that steady")
	eq(r.pairs[next1.a][next1.b], old, "the old one stays")
	r.sampled = nil
	eq(r:sampleMove(next1.a, next1.b, nil, 0, 0), false, "none is cheaper than nothing")
	r.sampled = nil
	eq(r:sampleMove(next1.a, next1.b, nil, 0.5, 5), true, "a steady one that costs less")
	check(r.pairs[next1.a][next1.b] ~= old, "taken")
	clear()
	s, g = part("S", V(6, 1, 6), V(0, Y, 0)), part("G", V(6, 1, 6), V(24, Y, 0))
	brick("kills", V(4, 1, 4), V(12, Y, 0))
	r, on = plan(s, g)
	ok, n = nil, 0
	repeat ok = spare(r) n = n + 1 until ok ~= false or n > 6
	eq(ok, nil, "18 studs of gap: too far for any jump, not even tried")
	eq(n, 1, "at once")
	clear()
end

section("a kill wall beside the way: what the line-up, the jump and the walks may cost is in the route (3.5)")
do
	-- (live, True Skill 154: a kill wall 1.5 studs beside the takeoff: 15 health lost where the plan said none)
	local s = part("S", V(12, 1, 4), V(0, Y, 0))
	local g = part("G", V(6, 1, 4), V(16, Y, 0))
	local wall = brick("kills", V(3, 14, 1), V(4.5, Y + 6, 3.1)) -- (beside the takeoff, its side at z 2.6)
	local r = plan(s, g)
	local st = r.result.steps[1]
	check(r.result.reached and st.kind == "jump", "a jump")
	local at, own = st.p, s
	local lineup = Danger.brush({ wall }, at, at, G, own)
	eq(st.hurts or 0, (Danger.cost({ wall }, st.points, G, s, g) or 0) + lineup, "the jump's own")
	-- (the walk to it: from beside the wall only when the takeoff isn't)
	local far, near1 = V(-5, Y + 0.5, 0), V(4.5, Y + 0.5, 0.8)
	eq(Route.beside({ harms = { wall }, from = { part = s }, p = far }, near1, G), 5, "from beside the wall")
	eq(Route.beside({ harms = { wall }, from = { part = s }, p = near1 }, far, G), 0, "to beside it: that is the line-up's")
	eq(Route.beside({ harms = { wall }, from = { part = s }, p = far }, far, G), 0, "far from it")
	eq(Route.beside({ from = { part = s }, p = far }, near1, G), 0, "no brick near")
	eq(Route.beside({ harms = { wall }, from = { part = s }, p = far }, nil, G), 0, "from nowhere known")
	-- (a walk from floor to floor past it)
	local t = part("T", V(12, 1, 4), V(-12, Y, 0))
	r = plan(t, g)
	local walk = r.result.steps[1]
	check(walk.kind == "walk" and not walk.hurts, "a walk away from it costs nothing (" .. tostring(walk.kind) .. ")")
	wall.Position = V(-6, Y + 6, 3.1)
	r = plan(t, g)
	walk = r.result.steps[1]
	local toll = (walk.hurts or 0) + Route.beside(walk, walk.at, G) + Route.beside(r.result.steps[2], r.result.steps[2].at, G)
	eq(walk.kind, "walk", "over the joint beside it")
	check(toll >= 0, "its price (" .. toll .. ")")
	wall.Position = V(-6, Y + 6, 2.4)
	r = plan(t, g)
	walk = r.result.steps[1]
	toll = (walk.hurts or 0) + Route.beside(walk, walk.at, G) + Route.beside(r.result.steps[2], r.result.steps[2].at, G)
	check(toll >= 5, "nearer: at least a hit (" .. toll .. ")")
	clear()
end

section("two ways, a kill wall along the walk of the shorter one: the other way round (3.5)")
do
	-- (the walk to the +x takeoff passes the wall, an arm brushes it; at the takeoff itself it is out of reach)
	local s, g = part("S", V(24, 1, 4), V(0, Y, 0)), part("G", V(4, 1, 4), V(0, Y, -26))
	local right, left = part("Right", V(4, 1, 4), V(16, Y, -10)), part("Left", V(4, 1, 4), V(-16, Y, -10))
	part("Right2", V(4, 1, 4), V(9, Y, -19)) part("Left2", V(4, 1, 4), V(-9, Y, -19))
	local from = V(1, Y + 0.5, 1)
	local r, on = plan(s, g, nil, from)
	check(r.result.reached and on[right] and not on[left], "the right is nearer: that way")
	brick("kills", V(5, 8, 1), V(5.5, Y + 4, 3.1)) -- (its side at z 2.6, from x 3 to 8)
	r, on = plan(s, g, nil, from)
	check(r.result.reached and on[left] and not on[right], "the wall along the walk there: the left")
	clear()
end

section("the health a way needs: the walk to a takeoff beside a brick is in it (3.5)")
do
	local s, t = part("S", V(12, 1, 4), V(0, Y, 0)), part("T", V(4, 1, 4), V(12, Y, 0))
	local wall = brick("kills", V(3, 14, 1), V(-4.5, Y + 6, 3.1))
	local AC = __T3("world/autocomplete")
	local was = E.auto.drive
	local st = { kind = "jump", from = { part = s }, to = { part = t }, p = V(5, Y + 0.5, 0), q = V(11, Y + 0.5, 0), harms = { wall } }
	E.auto.drive = { index = 1, steps = { st } }
	st.at = V(-4.5, Y + 0.5, 0.8)
	eq(E.auto:healthNeeded(), 5 + AC.HEALTH_SPARE, "from beside it: a hit, and what is kept to spare")
	st.at = V(0, Y + 0.5, 0)
	eq(E.auto:healthNeeded(), nil, "from elsewhere: nothing to heal for")
	E.auto.drive = was
	clear()
end

section("a long kill brick: walking on it costs again and again, jumping along it once a landing")
do
	eq(Route.harmWalk(5, 0), 0, "standing")
	near(Route.harmWalk(5, 6.6), 10, 0.01, "a few steps: once every " .. Route.HARM_STEP .. " studs")
	near(Route.harmWalk(5, 20, true), 5 * (2 + 2.8 / Route.HARM_STEP), 0.01, "20 studs in hops: two landings and the last steps")
	eq(Route.harmWalk(5, 6, true), 5, "a short hop: one landing")
	near(Route.harmWalk(5, 4, true), 5 * 4 / Route.HARM_STEP, 0.01, "too short for one: walked")
	check(Route.harmWalk(5, 20) >= 28, "walked: " .. Route.harmWalk(5, 20))
	local s = part("S", V(6, 1, 6), V(0, Y, 0))
	local long = brick("kills", V(26, 1, 2), V(20, Y, 0))
	local g = part("G", V(6, 1, 6), V(40, Y, 0))
	local r = plan(s, g)
	check(r.result.reached, "over it")
	local hops
	for _, st in ipairs(r.result.steps) do if st.from.part == long then hops = st.hops end end
	eq(hops, true, "in hops")
	-- (something overhead: walked)
	part("Roof", V(20, 1, 6), V(20, Y + 9, 0))
	r = plan(s, g)
	hops = nil
	for _, st in ipairs(r.result.steps) do if st.from.part == long then hops = st.hops or false end end
	eq(hops, false, "no room over it: walked")
	-- (a safe way beside it that takes longer: that one)
	for i = 0, 3 do part("Safe" .. i, V(4, 1, 4), V(8 + i * 8, Y, 9)) end
	local on
	r, on = plan(s, g)
	check(r.result.reached and not on[long], "a safe way beside it: that one")
	clear()
	-- (standing on one end of it already: along a safe platform beside it, though that is a jump more)
	long = brick("kills", V(56, 1, 2), V(0, Y, 0))
	local safe = part("Safe", V(56, 1, 2), V(0, Y, 7))
	g = part("G", V(4, 1, 4), V(36, Y, 0))
	r, on = plan(long, g, nil, V(-26, Y + 0.5, 0))
	check(r.result.reached and on[safe], "off it first, not 50 studs along it")
	clear()
end

section("walks: round a kill brick on the floor, past a kill wall")
do
	local s = part("S", V(30, 1, 30), V(0, Y, 0))
	local up = part("G", V(6, 1, 6), V(22, Y + 5, 0))
	local kb = brick("kills", V(4, 1, 4), V(9, Y + 1, 0))
	local r, on = plan(s, up)
	check(r.result.reached and not on[kb], "not over a brick lying on the floor")
	clear()
end

finish()
