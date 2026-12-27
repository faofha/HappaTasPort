-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: the flight map (world/auto/airpath): the ways through the air between two platforms, and
-- the jumps the sampler makes of them (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
M.turnedBounds = true -- (the room checks with the body turned as it is, see tests/mock/svc.lua)
local Floors = __T3("world/auto/floors")
local Air = __T3("world/auto/airpath")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
local folder = Instance.new("Folder")
folder.Name = "AirWorld"
folder.Parent = workspace
local V = Vector3.new
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local world = E.trajectory:world()

-- a place of its own for every case: list = { { sx, sy, sz, x, y, z }, ... }, a and b their indexes
local nextX = 1000
local function build(list, ia, ib)
	folder:ClearAllChildren()
	nextX = nextX + 400
	local C = V(nextX, 200, 0)
	local parts = {}
	for i, s in ipairs(list) do parts[i] = part("P" .. i, V(s[1], s[2], s[3]), V(s[4], s[5], s[6]) + C) end
	local map = Floors.Map.new({ E.char.model })
	map:scan(C - V(60, 60, 60), C + V(60, 60, 60))
	return map.byPart[parts[ia]], map.byPart[parts[ib]], C, parts
end
local function show(w)
	local s = {}
	for i, p in ipairs(w.points) do s[i] = string.format("(%.1f %.1f)%.2f", p.X - nextX, p.Z, w.times[i]) end
	return table.concat(s, " > ") .. string.format(" r %.2f late %.1f%s%s", w.r, w.late, w.pull and " pull" or "", w.cap and " head" or "")
end

section("nothing in the way: straight across, with room on every side")
do
	local a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 2, 10 } }, 1, 2)
	local ways = Air.ways(a, b, body, world)
	check(ways ~= nil, "a way")
	local w = ways[1]
	check(w.r == 1 and #w.points == 2 and not w.pull, "straight: " .. show(w))
	check(Floors.inside(a, w.points[1], -Air.OVER_A) and Floors.inside(b, w.points[#w.points], 0), "from a onto b")
	check(math.abs(w.points[#w.points].Y - b.y) < 1e-6, "its landing at b's height")
	for i, x in ipairs(ways) do
		for j = 1, i - 1 do
			check(ways[j].late ~= x.late or (ways[j].points[1] - x.points[1]).Magnitude >= Air.APART, "another time to jump or another takeoff")
		end
	end
end

section("too far, too high, walled in: sure that there is none, and nothing is run in the sim")
do
	local a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 0, 20 } }, 1, 2)
	local ways, sure = Air.ways(a, b, body, world)
	check(ways == nil and sure, "14 studs level")
	a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 12, 8 } }, 1, 2)
	ways, sure = Air.ways(a, b, body, world)
	check(ways == nil and sure, "12 studs up")
	-- (a cage around b: walls from below up to a roof)
	a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 4, 1, 4, 0, 1, 9 }, { 8, 30, 1, 0, 0, 5.5 }, { 8, 30, 1, 0, 0, 12.5 }, { 1, 30, 8, -3.5, 0, 9 }, { 1, 30, 8, 3.5, 0, 9 } }, 1, 2)
	ways, sure = Air.ways(a, b, body, world)
	check(ways == nil and sure, "walls all round it")
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
	local list, sims = Sampler.search(step, body, world, nil, { tries = 350 })
	check(list == nil and sims == 0, "the sampler leaves it at once (" .. tostring(sims) .. " sims)")
end

section("a wall across the way: around its end")
do
	local a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 0, 7.5 }, { 12, 30, 1, 2, 0, 3.75 } }, 1, 2)
	local ways = Air.ways(a, b, body, world)
	check(ways ~= nil, "a way")
	local w = ways and ways[1]
	if w then
		local worst = math.huge
		for i = 1, #w.points - 1 do
			for k = 0, 20 do
				local p = w.points[i] + (w.points[i + 1] - w.points[i]) * (k / 20)
				if math.abs(p.Z - 3.75) < 0.5 then worst = math.min(worst, -4 - (p.X - nextX)) end
			end
		end
		check(worst >= w.r - 0.3 and worst < 5, "past its end at x -4: " .. show(w))
	end
end

section("a ceiling over all of it: the jump that hits its head")
do
	local a, b = build({ { 4, 1, 8, 0, 0, 0 }, { 4, 1, 4, 0, 0, 9 }, { 12, 1, 24, 0, 9, 4 } }, 1, 2)
	local ways = Air.ways(a, b, body, world)
	check(ways ~= nil, "a way")
	for _, w in ipairs(ways or {}) do check(w.cap, "off the ceiling: " .. show(w)) end
	-- (as low as it swallows the jump: none over a gap wider than a body walks across)
	a, b = build({ { 4, 1, 8, 0, 0, 0 }, { 4, 1, 4, 0, 0, 12 }, { 12, 1, 28, 0, 7, 6 } }, 1, 2)
	ways = Air.ways(a, b, body, world)
	check(ways == nil, "none under a ceiling 6 over the floor" .. (ways and ": " .. show(ways[1]) or ""))
end

-- (live, True Skill: out past the corner, along the outside of the wall, in at its end: 100 random tries came no
-- closer than 7.9 studs)
local TWELVE = {
	{ 4, 1, 9, 176.18, 58.6, -103.92 }, { 1, 4, 13, 171.68, 64.1, -105.92 }, { 1, 1, 13, 168.68, 58.6, -105.92 },
	{ 1, 13, 2, 177.68, 51.6, -102.42 }, { 1, 2, 13, 170.68, 62.1, -105.92 }, { 1, 2, 13, 177.68, 67.1, -105.92 },
	{ 1, 3, 13, 169.68, 59.6, -105.92 }, { 1, 31, 13, 178.68, 53.6, -105.92 }, { 1, 7, 8, 177.68, 54.6, -107.42 },
	{ 2, 1, 13, 175.18, 65.6, -105.92 }, { 3, 1, 13, 174.68, 66.6, -105.92 }, { 4, 1, 1, 172.18, 58.6, -99.92 },
	{ 4, 1, 4, 176.18, 58.6, -110.42 }, { 4, 19.75, 2, 176.18, 48.23, -100.42 }, { 4, 3, 1, 174.18, 66.6, -99.92 },
	{ 4, 8, 13, 174.18, 73.1, -105.92 }, { 5, 2, 13, 174.68, 67.1, -105.92 }, { 5, 3, 1, 173.68, 63.6, -99.92 },
	{ 6, 1, 13, 175.18, 68.6, -105.92 }, { 6, 3, 1, 173.18, 60.6, -99.92 },
}
-- (live: a wall across a platform, its end past the platform's; up onto a block on its other side)
local TWENTYTHREE = {
	{ 1, 14, 4, 151.68, 24.1, -66.42 }, { 2, 1, 2, 148.18, 37.6, -66.42 }, { 1, 15, 6, 152.68, 53.6, -66.42 }, { 3, 14, 4, 149.68, 24.1, -66.42 },
	{ 2, 14, 6, 150.18, 38.1, -66.42 }, { 5, 1, 6, 150.68, 45.6, -66.42 },
}
local function moved(list, x, y, z)
	local out = {}
	for i, s in ipairs(list) do out[i] = { s[1], s[2], s[3], s[4] - x, s[5] - y, s[6] - z } end
	return out
end

section("out past the corner, along the outside of a wall and in at its end")
do
	local a, b, C = build(moved(TWELVE, 176, 60, -100), 1, 2)
	local ways = Air.ways(a, b, body, world)
	check(ways ~= nil, "a way")
	for i, w in ipairs(ways or {}) do check(w ~= nil, i .. ": " .. show(w)) end
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
	local list, sims = Sampler.search(step, body, world, nil, { tries = 350 })
	check(list ~= nil, "the sampler lands it (" .. sims .. " sims, near " .. tostring(Sampler.lastNear and Sampler.lastNear.miss) .. ")")
end

section("round a wall's end and up onto a block behind it")
do
	local a, b = build(moved(TWENTYTHREE, 150, 30, -66), 1, 2)
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
	check(Air.ways(a, b, body, world) ~= nil, "a way")
	local list, sims = Sampler.search(step, body, world, nil, { tries = 350 })
	check(list ~= nil, "the sampler lands it (" .. sims .. " sims, near " .. tostring(Sampler.lastNear and Sampler.lastNear.miss) .. ")")
end

section("the quick flight: what it says lands, lands in the sim too")
do
	M.turnedBounds = true
	local Flyer = __T3("world/auto/flyer")
	local GAP = { { 4, 1, 4, 0, 0, 0 }, { 4, 1, 4, 0, 0, 12 } }
	local WALL = { { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 0, 7.5 }, { 12, 30, 1, 2, 0, 3.75 } }
	local HEAD = { { 4, 1, 8, 0, 0, 0 }, { 4, 1, 4, 0, 0, 9 }, { 12, 1, 24, 0, 9, 4 } }
	for _, c in ipairs({ { "a gap", GAP, 0.95 }, { "round a wall", WALL, 0.8 }, { "off a ceiling", HEAD, 0.8 } }) do
		local a, b = build(c[2], 1, 2)
		local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
		local ways, _, grid = Air.ways(a, b, body, world, nil, 5)
		local fly = Flyer.new(grid, body, Air.field(grid))
		local rng = Random.new(3)
		local said, right, closest = 0, 0, 0
		for k = 1, 60 do
			local w = ways[rng:NextInteger(1, #ways)]
			local pts, j = {}, rng:NextNumber(0, 1)
			for i, p in ipairs(w.points) do pts[i] = p + V(rng:NextNumber(-j, j), 0, rng:NextNumber(-j, j)) end
			pts[1], pts[#pts] = Floors.nearest(a, pts[1], -Sampler.OVERHANG), Floors.nearest(b, pts[#pts], Sampler.IN)
			local r = Sampler.recipe(pts, ({ 1, 2, -1, 0 })[rng:NextInteger(1, 4)], Sampler.LATE[rng:NextInteger(1, 4)], body, a, b, w.times)
			local ok, miss = fly(r)
			if ok then
				said = said + 1
				if Recipes.run(step, r, body, world) then right = right + 1 end
			elseif type(miss) == "number" and miss >= 0 then closest = closest + 1 end
		end
		check(said >= 20 and right >= c[3] * said, c[1] .. ": " .. right .. " of " .. said .. " land")
		check(said + closest == 60, c[1] .. ": the others say how close they came")
	end
	-- (jumps just off an edge with a corner past it: until the jump the keys do nothing there)
	local a, b = build({ { 4, 1, 4, 0, 0, 0 }, { 2, 1, 2, 11.4, 0, 4.5 } }, 1, 2)
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
	local grid = Air.grid(a, b, body, world)
	local fly = Flyer.new(grid, body, Air.field(grid))
	local rng, same, said = Random.new(4), 0, 0
	for k = 1, 80 do
		local p = V(nextX + rng:NextNumber(-1.8, 1.8), a.y, 2.15)
		local corner = p + V(0, 0, rng:NextNumber(0.2, 1.2))
		local q = Floors.nearest(b, V(nextX + rng:NextNumber(10, 13), 0, rng:NextNumber(3, 6)), Sampler.IN)
		local r = Sampler.recipe({ p, corner, q }, 2, 0.15, body, a, b)
		local ok = fly(r) == true
		local land = Recipes.run(step, r, body, world) ~= nil
		if ok then said = said + 1 end
		if ok == land then same = same + 1 end
	end
	check(said >= 15 and said <= 72 and same >= 72, "off an edge: " .. same .. " of 80 as in the sim (" .. said .. " land)")
	-- (off an edge the floor rises to, however little, it stays level until the jump, as in the sim: 3.5)
	do
		local a1, b1, _, parts = build({ { 4, 1, 4, 0, 0, 0 }, { 4, 1, 4, 0, 0, 11 } }, 1, 2)
		for _, c in ipairs({ { -1.3e-5, "up" }, { 1.3e-5, "down" }, { 0, "flat" } }) do
			parts[1].CFrame = CFrame.new(parts[1].Position) * CFrame.Angles(c[1], 0, 0)
			a1 = Floors.of(parts[1])
			local grid1 = Air.grid(a1, b1, body, world)
			local fly1 = Flyer.new(grid1, body, nil)
			local low, y0, up = 0, nil, false
			Flyer.trace = function(_, y) y0 = y0 or y up = up or y > y0 + 0.5 if not up then low = math.min(low, y - y0) end end
			fly1(Sampler.recipe({ V(nextX, a1.y, 1.5), V(nextX, b1.y, 10) }, 2, 0.1, body, a1, b1))
			Flyer.trace = nil
			if c[2] == "up" then check(low > -0.01, "up a millionth of a slope: level before the jump (" .. low .. ")")
			else check(low < -0.1, c[2] .. ": it falls (" .. low .. ")") end
		end
	end
	-- (a still camera's corner by the clock; steering by where the body is, 3.5, in either key: the same way as the sim)
	a, b = build({ { 4, 1, 4, 0, 0, 0 }, { 4, 1, 4, 8, 0, 8 } }, 1, 2)
	fly = Flyer.new(Air.grid(a, b, body, world), body, nil)
	local bend = { V(nextX, a.y, 1.9), V(nextX, a.y, 5), V(nextX + 7, b.y, 7) }
	local function flown(r)
		local at = {}
		Flyer.trace = function(x, y, z, fx, fz, tx, tz, t) at[#at + 1] = { x = x, z = z, tx = tx, t = t } end
		local ok = fly(r)
		Flyer.trace = nil
		return at, ok
	end
	local turned
	for _, q in ipairs(flown(Sampler.recipe(bend, 2, 0, body, a, b, { 0, 0.08, 0.7 }))) do if not turned and math.abs(q.tx) > 1 then turned = q.z end end
	check(turned and turned > 2.2 and turned < 3.2, "a still camera's corner planned too early: turned at z " .. tostring(turned))
	step = { kind = "wrap", from = a, to = b, p = bend[1], q = bend[3] }
	for _, side in ipairs({ 1, 0 }) do
		local r = Sampler.recipe(bend, side, 0.05, body, a, b)
		check(r.steered and r.script[1].path and (side == 0) == (r.lock == nil), "steered, key " .. tostring(r.side))
		local at, ok = flown(r)
		check(ok == true and Recipes.run(step, r, body, world) ~= nil, "lands in both")
		local worst, n = 0, 0
		for _, q in ipairs(at) do
			local best = math.huge
			for _, p in ipairs(Recipes.last) do best = math.min(best, (V(p.X, 0, p.Z) - V(q.x, 0, q.z)).Magnitude) end
			worst, n = math.max(worst, best), n + 1
		end
		check(n > 20 and worst < 0.3, "the same way as in the sim: " .. worst .. " studs beside it at most")
	end
	eq(Sampler.recipe(bend, 1, 0, body, a, b, { 0, 0.6, 1.1 }), nil, "one that waits at a corner isn't steered")
	check(Sampler.recipe(bend, 2, 0, body, a, b, { 0, 0.6, 1.1 }) ~= nil, "but goes with a still camera")
	-- (the bend goes round the left: A, the body facing what it goes round: 3.5)
	eq(Sampler.recipe({ bend[1], V(nextX + 2, a.y, 4), bend[3] }, 1, 0, body, a, b).side, 1, "D round the right of something")
	eq(Sampler.recipe({ bend[1], V(nextX + 4, a.y, 2.5), bend[3] }, 1, 0, body, a, b).side, -1, "A round the left")
	-- (a takeoff inside a wall)
	a, b = build({ { 6, 1, 6, 0, 0, 0 }, { 6, 1, 6, 0, 0, 10 }, { 2, 8, 2, -2, 4.5, 2 } }, 1, 2)
	grid = Air.grid(a, b, body, world)
	fly = Flyer.new(grid, body, Air.field(grid))
	local function from(x) return fly(Sampler.recipe({ V(nextX + x, a.y, 2.9), V(nextX + 1.5, b.y, 8) }, 2, 0, body, a, b)) end
	check(from(1.5) == true, "beside the block: lands")
	check(from(-1.5) == false, "inside it: doesn't")
	-- (0.2 past a corner both ways: turned a little no foot is on the floor any more, square on one is)
	a, b = build({ { 4, 1, 4, 0, 0, 0 }, { 4, 1, 4, 5, 0, 5 } }, 1, 2)
	grid = Air.grid(a, b, body, world)
	fly = Flyer.new(grid, body, Air.field(grid))
	local corner = Sampler.recipe({ V(nextX + 2.2, a.y, 2.2), V(nextX + 4, b.y, 4) }, 2, 0, body, a, b)
	check(fly(corner) == true, "square on over the corner: lands")
	local out = V(0.91, 0, 0.41).Unit
	corner.dir, corner.look = out, out
	for _, sg in ipairs(corner.script) do sg.face = out end
	check(fly(corner) == false, "turned a little: not from there")
	Recipes.run({ kind = "wrap", from = a, to = b, p = corner.p, q = corner.aim }, corner, body, world)
	check(Recipes.last[2].Y < corner.p.Y + 3 - 0.01 or Recipes.last[4].Y < corner.p.Y + 3 + 7, "in the sim it falls at once: " .. tostring(Recipes.last[2] - corner.p))
end

-- (the sim's ladder rule lifts a body onto a slab from far under its top, onto a block hardly)
section("up onto a ledge: how thick it is says from how far under its top")
do
	local Flyer = __T3("world/auto/flyer")
	local same, n, wrong = 0, 0, {}
	for _, T in ipairs({ 0.5, 1, 1.5, 2, 3 }) do
		for _, rise in ipairs({ 8, 9, 9.8, 10.4, 11.2 }) do
			local a, b = build({ { 4, 1, 4, 0, 0, 0 }, { 4, T, 4, 0, 0.5 + rise - T / 2, 5 } }, 1, 2)
			local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0) }
			local grid = Air.grid(a, b, body, world)
			local fly = Flyer.new(grid, body, Air.field(grid))
			local lands = false
			for _, k in ipairs({ 0, 1.2, 2.4 }) do
				local r = Sampler.recipe({ V(nextX, a.y, 1 - k), V(nextX, b.y, 4) }, 2, 0, body, a, b)
				local ok, land = fly(r) == true, Recipes.run(step, r, body, world) ~= nil
				n = n + 1
				if ok == land then same = same + 1 else wrong[#wrong + 1] = T .. "/" .. rise .. (ok and " flight" or " sim") end
				lands = lands or land
			end
			if lands then check(Sampler.worth(a, b, body) and Air.ways(a, b, body, world) ~= nil, "the flight map has a way: " .. T .. " thick, " .. rise .. " up") end
		end
	end
	check(same >= n - 3, "the quick flight as the sim: " .. same .. " of " .. n .. " (" .. table.concat(wrong, ", ") .. ")")
	local function lift(T) local _, b = build({ { 4, 1, 4, 0, 0, 0 }, { 4, T, 4, 0, 5, 5 } }, 1, 2) return Air.lift(b) end
	check(lift(0.5) < 0 and lift(1) < -0.5 and lift(1.5) < -1 and lift(2) >= 1 and lift(6) >= 1, "0.5: " .. lift(0.5) .. ", 1: " .. lift(1) .. ", 1.5: " .. lift(1.5) .. ", 2: " .. lift(2))
	local a, b = build({ { 4, 1, 4, 0, 0, 0 }, { 4, 3, 4, 0, 10.2, 5 } }, 1, 2)
	check(not Sampler.worth(a, b, body), "a block 11.2 up isn't tried")
end

finish()
