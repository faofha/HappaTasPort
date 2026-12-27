-- ================================================================================================
-- TASpectrum 3.22, Auto Complete step 1: the route search (world/auto/route): the cheapest chain of walks, jumps and
-- falls from the character's floor to the target, walking preferred, the closest floor when there's no way, the
-- line to draw, and the search spread over frames (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoRouteWorld"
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
local function map() local m = Floors.Map.new({ E.char.model }); m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100)); return m end
local function plan(m, s, sPos, g, gPos)
	local search = Route.new(m, m.byPart[s], sPos, m.byPart[g], gPos, body, E.trajectory:world())
	search:run()
	return search.result
end
local function kinds(r)
	local t = {}
	for _, st in ipairs(r.steps) do t[#t + 1] = st.kind end
	return table.concat(t, ",")
end
local function top(p) return p.Position.Y + p.Size.Y / 2 end

section("same floor")
do
	local s = part("S", Vector3.new(20, 1, 20), Vector3.new(0, Y, 0))
	local r = plan(map(), s, Vector3.new(-5, top(s), 0), s, Vector3.new(5, top(s), 3))
	eq(r.reached, true, "reached")
	eq(kinds(r), "walk", "one walk")
	eq(r.closest, 0, "closest 0")
	clear()
end

section("stairs")
do
	local p = {}
	for i = 0, 3 do p[i] = part("Stair" .. i, Vector3.new(6, 1, 6), Vector3.new(i * 6, Y + i * 1.5, 0)) end
	local r = plan(map(), p[0], Vector3.new(0, top(p[0]), 0), p[3], Vector3.new(18, top(p[3]), 0))
	eq(r.reached, true, "reached")
	eq(kinds(r), "walk,walk,walk,walk", "walked up: 3 steps up and the walk to the spot, no jump")
	clear()
end

section("a gap")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(10, top(g), 0))
	eq(r.reached, true, "reached")
	eq(kinds(r), "jump,walk", "jump, then walk to the spot")
	check(r.steps[1].points ~= nil and #r.steps[1].points > 2, "the jump keeps its sim points")
	clear()
end

section("walk rather than jump: a preference, not a ban")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	part("Low", Vector3.new(4, 1, 6), Vector3.new(5, Y - 1.5, 0)) -- (fills the gap 1.5 lower: walkable)
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(10, top(g), 0))
	eq(r.reached, true, "reached")
	eq(kinds(r), "walk,walk,walk", "walks down into the gap and up again")
	clear()
	s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	g = part("G", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	-- (a way round, about 90 studs: more than 5 s of walking)
	part("Left", Vector3.new(6, 1, 40), Vector3.new(0, Y, 23))
	part("Top", Vector3.new(16, 1, 6), Vector3.new(5, Y, 46))
	part("Right", Vector3.new(6, 1, 40), Vector3.new(10, Y, 23))
	r = plan(map(), s, Vector3.new(0, top(s), -2), g, Vector3.new(10, top(g), -2))
	eq(r.reached, true, "reached")
	eq(r.steps[1].kind, "jump", "the long way round costs more: it jumps")
	clear()
end

section("unreachable")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(30, Y, 0))
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(30, top(g), 0))
	eq(r.reached, false, "not reached")
	eq(kinds(r), "walk", "walks to the start block's edge nearest the goal")
	near(r.steps[#r.steps].q.X, 2, 1e-6, "1 stud inside the edge")
	near(r.closest, 28, 1e-6, "28 studs short")
	clear()
end

section("only nearby floors are compared (review)")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(3000, Y, 0))
	-- (a walkable strip of 150 blocks: every one is explored, none reaches the goal)
	for i = 1, 150 do part("Strip" .. i, Vector3.new(4, 1, 4), Vector3.new(1 + i * 4, Y, 0)) end
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(6100, Y + 60, 700))
	local calls, real = 0, Floors.gap
	Floors.gap = function(a, b) calls = calls + 1; return real(a, b) end
	local search = Route.new(m, m.byPart[s], Vector3.new(0, top(s), 0), m.byPart[g], Vector3.new(3000, top(g), 0), body, E.trajectory:world())
	search:run()
	Floors.gap = real
	eq(search.result.reached, false, "not reached")
	-- (3.35: floors within a jump + HOP_CHAIN sideways wallhops are compared, ~4400 here; every pair would be ~22600)
	check(calls < 6000, "the nearby floors' gap checks, not every pair (" .. calls .. ")")
	clear()
end

section("jumps are sim-checked only when the search wants them (live, 3.22)")
do
	-- (live: a 30 x 30 grid of small blocks took 34 s, every possible jump was simulated before the search went on)
	local parts = {}
	for i = 0, 5 do for j = 0, 5 do parts[i .. "," .. j] = part("G" .. i .. j, Vector3.new(3, 1, 3), Vector3.new(i * 10, Y, j * 10)) end end
	local Moves = __T3("world/auto/moves")
	local calls, real = 0, Moves.check
	Moves.check = function(...) calls = calls + 1; return real(...) end
	local s, g = parts["0,0"], parts["5,5"]
	local patience = Route.PATIENCE
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(50, top(g), 50))
	Moves.check = real
	eq(r.reached, true, "reached across the grid")
	eq(kinds(r), "jump,jump,jump,jump,jump,jump,jump,jump,jump,jump,walk", "ten jumps")
	check(calls <= 45, "a few sim checks, not every jump in the grid (" .. calls .. ")")
	-- (live, 900 blocks: 1920 sims of ~5 ms each when the search fans out over every block as close as the target;
	-- after PATIENCE sims it stops for the way ahead to be made, and goes on along that)
	clear()
	for i = 0, 5 do for j = 0, 5 do parts[i .. "," .. j] = part("G" .. i .. j, Vector3.new(3, 1, 3), Vector3.new(i * 10, Y, j * 10)) end end
	s, g = parts["0,0"], parts["5,5"]
	Route.PATIENCE = 5
	local known, Way = __T3("world/auto/known").new(), __T3("world/auto/waymap")
	local m = map()
	known:look(m, Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100))
	local function go(way)
		local search = Route.new(m, m.byPart[s], Vector3.new(0, top(s), 0), m.byPart[g], Vector3.new(50, top(g), 50), body, E.trajectory:world(),
			{ known = known, patience = true })
		search.way = way
		calls = 0
		Moves.check = function(...) calls = calls + 1; return real(...) end
		search:run()
		Moves.check = real
		return search.result
	end
	r = go(nil)
	check(not r.reached and calls <= 7, "impatient: gives up early (" .. calls .. ")")
	local way = Way.new(m, body, m.byPart[g], Vector3.new(50, top(g), 50), E.trajectory:world(), { known = known })
	way:solve()
	r = go(way)
	eq(r.reached, true, "with the way ahead: reached")
	eq(#r.steps, 11, "as short as before")
	check(calls <= 12, "only the jumps on it (" .. calls .. ")")
	Route.PATIENCE = patience
	clear()
end

section("a block between touching floors: no walk through it (3.23)")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(6, Y, 0))
	part("Block", Vector3.new(2, 10, 6), Vector3.new(3, Y + 5.5, 0))
	local r = plan(map(), s, Vector3.new(-1, top(s), 0), g, Vector3.new(7, top(g), 0))
	check(kinds(r) ~= "walk,walk", "not a walk through the block (" .. kinds(r) .. ")")
	clear()
end

section("a pillar on one floor: walks go round or not at all (review)")
do
	local s = part("S", Vector3.new(30, 1, 6), Vector3.new(0, Y, 0))
	part("Pillar", Vector3.new(2, 10, 6), Vector3.new(5, Y + 5.5, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(20, Y, 0))
	local r = plan(map(), s, Vector3.new(-10, top(s), 0), g, Vector3.new(20, top(g), 0))
	for i, st in ipairs(r.steps) do
		local function across(u, v) return u and v and math.min(u.X, v.X) < 6 and math.max(u.X, v.X) > 4 end
		local crosses = across(st.at, st.p) or (st.kind == "walk" and across(st.p, st.q))
		check(not crosses, "step " .. i .. " (" .. st.kind .. ") doesn't walk through the pillar")
	end
	clear()
end

section("a wrap in a route, and walking round beats it (3.23)")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(-3, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(3, Y, 0))
	part("Block", Vector3.new(2, 12, 6), Vector3.new(0, Y + 6.5, 0))
	local r = plan(map(), s, Vector3.new(-4, top(s), 0), g, Vector3.new(4, top(g), 0))
	eq(r.reached, true, "reached")
	eq(kinds(r), "wrap,walk", "a wrap round the block")
	clear()
	s = part("S", Vector3.new(6, 1, 6), Vector3.new(-3, Y, 0))
	g = part("G", Vector3.new(6, 1, 6), Vector3.new(3, Y, 0))
	part("Block", Vector3.new(2, 12, 4), Vector3.new(0, Y + 6.5, -1)) -- (z -3 .. 1)
	part("C", Vector3.new(14, 1, 4), Vector3.new(0, Y, 5)) -- (a way round: touching both, past the block)
	-- (walks on one floor are straight lines: from (-4, 0) the walk to the way round would clip the block's corner)
	r = plan(map(), s, Vector3.new(-4, top(s), 2), g, Vector3.new(4, top(g), 0))
	eq(r.reached, true, "reached the long way")
	check(not kinds(r):find("wrap"), "walked round instead of wrapping (" .. kinds(r) .. ")")
	clear()
end

section("too far to jump, but a truss (3.23)")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	part("Truss", Vector3.new(2, 11, 2), Vector3.new(6, Y + 5, 0)) -- (2 studs from S, top 10 above)
	folder:FindFirstChild("Truss"):Destroy()
	local t = Instance.new("TrussPart")
	t.Name, t.Anchored, t.Size, t.Position = "Truss", true, Vector3.new(2, 11, 2), Vector3.new(6, Y + 5, 0)
	t.Parent = folder
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(18, Y, 0)) -- (12 studs from S: no jump)
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(18, top(g), 0))
	eq(r.reached, true, "reached")
	check(kinds(r):sub(1, 5) == "climb", "up the truss first (" .. kinds(r) .. ")")
	clear()
end

section("the walk to the spot on the goal floor is checked too (review)")
do
	-- (G is cut in two by a wall; the jump from S lands on its near half, H's jump on the far half where the spot is)
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(20, 1, 6), Vector3.new(14, Y, 0)) -- (x 4 .. 24)
	part("Wall", Vector3.new(1, 10, 6), Vector3.new(10, Y + 5.5, 0))
	part("H", Vector3.new(30, 1, 4), Vector3.new(14, Y, 8)) -- (z 6 .. 10)
	local r = plan(map(), s, Vector3.new(0, top(s), 0), g, Vector3.new(20, top(g), 0))
	eq(r.reached, true, "reached")
	local last = r.steps[#r.steps]
	check(last.p.X > 10.5, "the last walk starts past the wall (from x " .. string.format("%.1f", last.p.X) .. ", " .. kinds(r) .. ")")
	clear()
end

section("PATIENCE counts sims (review)")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	part("Wall", Vector3.new(1, 12, 12), Vector3.new(4.5, Y + 6.5, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(9, Y, 0))
	local Sim = __T3("world/trajectory/sim")
	local Recipes = __T3("world/auto/recipes")
	local real, tight, n = Sim.run, Recipes.tighten, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	Recipes.tighten = function() end
	local m = map()
	local search = Route.new(m, m.byPart[s], Vector3.new(0, top(s), 0), m.byPart[g], Vector3.new(9, top(g), 0), body, E.trajectory:world())
	search:run()
	Sim.run, Recipes.tighten = real, tight
	check(n >= 1, "the wall costs sims (" .. n .. "; 3.43: one a move, the line's rays see it is too wide to go round)")
	eq(search.sims, n, "the search counts every sim")
	clear()
end

section("a shift-lock wrap whose takeoff is beside a wall is still reached (live, 3.25)")
do
	-- (two touching floors split by walls with a 1.6-stud slot; the character starts away from the slot. The walk to
	-- the takeoff beside the wall was checked with the torso box carried past the takeoff: it clipped the wall)
	local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 8), Vector3.new(3, Y, 0))
	part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
	part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
	part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
	local m = map()
	local r = plan(m, a, Vector3.new(-4.5, top(a), 0), b, Vector3.new(4.5, top(b), 0))
	eq(r and r.reached, true, "reached")
	eq(r and kinds(r), "wrap,walk", "through the slot")
	-- (a wall across the whole walk to the takeoff still blocks it)
	part("Across", Vector3.new(0.4, 12, 8), Vector3.new(-3.2, Y + 6.5, 0))
	m = map()
	r = plan(m, a, Vector3.new(-4.5, top(a), 0), b, Vector3.new(4.5, top(b), 0))
	eq(r and r.reached, false, "a wall between the character and the takeoff: no way")
	clear()
end

section("the walk on from a landing beside a wall (live, 3.25; boxes turned as in Roblox)")
do
	-- (the slot again, floors touching and 2 studs apart: live, the box at the landing, turned towards the spot,
	-- clipped the corner of the wall the jump had just passed, so the arrival didn't count)
	M.turnedBounds = true
	for _, gap in ipairs({ 0, 2 }) do
		local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-3 - gap / 2, Y, 0))
		local b = part("B", Vector3.new(6, 1, 8), Vector3.new(3 + gap / 2, Y, 0))
		part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
		part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
		part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
		local r = plan(map(), a, Vector3.new(-4.5 - gap / 2, top(a), 0), b, Vector3.new(4.5 + gap / 2, top(b), 0))
		eq(r and r.reached, true, "gap " .. gap .. ": reached")
		eq(r and kinds(r), "wrap,walk", "gap " .. gap .. ": through the slot")
		clear()
	end
	-- (and on from the landing to the next jump's takeoff: the slot, then a gap onto a third floor)
	do
		local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-3, Y, 0))
		local b = part("B", Vector3.new(6, 1, 8), Vector3.new(3, Y, 0))
		part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
		part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
		part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
		local c = part("C", Vector3.new(6, 1, 8), Vector3.new(13, Y, 1))
		local r = plan(map(), a, Vector3.new(-4.5, top(a), 0), c, Vector3.new(13, top(c), 1))
		eq(r and r.reached, true, "slot then a gap: reached")
		eq(r and kinds(r), "wrap,jump,walk", "slot then a gap: wrap, jump")
		clear()
	end
	-- (a wall across the goal floor between the landing and the spot still counts)
	local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-4, Y, 0))
	local b = part("B", Vector3.new(12, 1, 8), Vector3.new(6, Y, 0))
	part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
	part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
	part("Back", Vector3.new(30, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
	part("Across", Vector3.new(0.4, 12, 8), Vector3.new(6, Y + 6.5, 0))
	local r = plan(map(), a, Vector3.new(-5, top(a), 0), b, Vector3.new(10, top(b), 0))
	eq(r and r.reached, false, "a wall between the landing and the spot: not reached")
	M.turnedBounds = nil
	clear()
end

section("a tall block standing on the floor, and down from it (3.27)")
do
	-- (the floor under a block is no takeoff: before, the takeoff was put inside the block and every jump was skipped.
	-- R6 only needs the torso over the top, the hips lift the body the rest: about 9 studs, live 8 was jumped onto)
	for _, h in ipairs({ 6, 8 }) do
		local s = part("S", Vector3.new(30, 1, 10), Vector3.new(0, Y, 0))
		local b = part("B", Vector3.new(4, h, 6), Vector3.new(6, top(s) + h / 2, 0))
		local r = plan(map(), s, Vector3.new(-5, top(s), 0), b, Vector3.new(6, top(b), 0))
		eq(r and r.reached, true, h .. " studs tall: reached")
		eq(r and kinds(r), "jump,walk", h .. " studs tall: one jump")
		local st = r and r.steps[1]
		check(st and not (math.abs(st.p.X - 6) < 2 + 0.5 and math.abs(st.p.Z) < 3 + 0.5), h .. " studs tall: the takeoff isn't under the block")
		-- (and back down onto the floor it stands on: the landing isn't under the block either)
		local r2 = plan(map(), b, Vector3.new(6, top(b), 0), s, Vector3.new(-5, top(s), 0))
		eq(r2 and r2.reached, true, h .. " studs tall: down again")
		local land = r2 and r2.steps[1] and r2.steps[1].land
		check(land and not (math.abs(land.X - 6) < 2 and math.abs(land.Z) < 3), h .. " studs tall: lands beside the block")
		clear()
	end
	-- (too tall for the torso to clear: still no way)
	local s = part("S", Vector3.new(30, 1, 10), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(4, 10, 6), Vector3.new(6, top(s) + 5, 0))
	local r = plan(map(), s, Vector3.new(-5, top(s), 0), b, Vector3.new(6, top(b), 0))
	eq(r and r.reached, false, "10 studs tall: no way")
	clear()
	-- (a platform 8 higher across a gap, not standing on anything)
	s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	b = part("B", Vector3.new(6, 1, 6), Vector3.new(7, Y + 8, 0))
	r = plan(map(), s, Vector3.new(-1, top(s), 0), b, Vector3.new(7, top(b), 0))
	eq(r and r.reached, true, "a platform 8 higher across a 1-stud gap: reached")
	clear()
end

section("the line")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	local startPos = Vector3.new(0, top(s), 0)
	local r = plan(map(), s, startPos, g, Vector3.new(10, top(g), 0))
	local walks, jumps = Route.points(r.steps, body)
	near((walks[1] - (startPos + Vector3.new(0, body.ground, 0))).Magnitude, 0, 1e-6, "the line starts at the root")
	local breaks = 0
	for _, v in ipairs(walks) do if v == false then breaks = breaks + 1 end end
	check(breaks >= 1, "the walk line breaks where the jump is")
	eq(jumps[1], r.steps[1].points[1], "the jump line is the jump's sim points")
	clear()
end

section("slices")
do
	local s = part("S", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	local m = map()
	local search = Route.new(m, m.byPart[s], Vector3.new(0, top(s), 0), m.byPart[g], Vector3.new(10, top(g), 0), body, E.trajectory:world())
	local slice = { sliceEnd = -1 }
	local co = coroutine.create(function() return search:run(slice) end)
	local yields, done = 0, false
	while not done and yields < 10000 do
		local ok, res = coroutine.resume(co)
		check(ok, "resumes without an error")
		if coroutine.status(co) == "dead" then done = true else yields = yields + 1 end
	end
	check(yields >= 1, "it gave the frame back at least once (" .. yields .. ")")
	eq(search.result and search.result.reached, true, "and still found the route")
	eq(search.result and kinds(search.result), "jump,walk", "the same route")
	clear()
end

section("a route through a cage of poles: a thread (3.37)")
do
	local s = part("S", Vector3.new(4, 1, 4), Vector3.new(-1, Y - 0.5, 0))
	local g = part("G", Vector3.new(4, 1, 4), Vector3.new(10, Y - 0.5, 0))
	for _, xz in ipairs({ { 2.5, 0 }, { 5.5, -0.6 }, { 5.5, 2.8 } }) do
		part("Pole", Vector3.new(0.5, 22, 0.5), Vector3.new(xz[1], Y + 11, xz[2]))
	end
	local r = plan(map(), s, Vector3.new(-1, top(s), 0), g, Vector3.new(10, top(g), 0))
	eq(r.reached, true, "reached")
	local thread = false
	for _, st in ipairs(r.steps) do if st.recipe == "thread" then thread = true end end
	check(thread, "a thread on the way (" .. kinds(r) .. ")")
	clear()
end

section("a 6 x 6 part 1 stud tall floating 6 studs over the ground: jumped onto (3.44, Tower of True Skill's first jump)")
do
	local keep = body.jumpSpeed
	-- (JumpPower 50, and JumpHeight 7.2 the way a game with UseJumpPower off sets it)
	for _, jp in ipairs({ 50, math.sqrt(2 * 196.2 * 7.2) / Sim.JUMP_SCALE }) do
		body.jumpSpeed = jp
		for _, sx in ipairs({ 0, 4, 9 }) do
			local g = part("Ground", Vector3.new(60, 1, 60), Vector3.new(0, Y - 0.5, 0))
			local t = part("First", Vector3.new(6, 1, 6), Vector3.new(10, Y + 6.5, 0))
			local m = map()
			local r = plan(m, g, Vector3.new(sx, Y, 0), t, Vector3.new(10, top(t), 0))
			local tag = string.format("jump speed %.1f, from x = %d", jp, sx)
			eq(r.reached, true, tag .. ": reached (" .. kinds(r) .. ")")
			eq(r.steps[1].kind, "jump", tag .. ": by a jump")
			clear()
		end
	end
	body.jumpSpeed = keep
end

section("no way: the reason names the move that got closest and how it missed (3.44)")
do
	-- (the same part under a ceiling 4 studs over its top: the head hits it, no landing)
	local g = part("Ground", Vector3.new(60, 1, 60), Vector3.new(0, Y - 0.5, 0))
	local t = part("First", Vector3.new(6, 1, 6), Vector3.new(10, Y + 6.5, 0))
	part("Ceil", Vector3.new(60, 1, 60), Vector3.new(0, Y + 11.5, 0))
	local m = map()
	local r = plan(m, g, Vector3.new(4, Y, 0), t, Vector3.new(10, top(t), 0))
	eq(r.reached, false, "no way")
	eq(r.why and r.why.b and r.why.b.part, t, "the move onto First")
	local text = Route.whyText(r.why) or ""
	check(text:find('"First"', 1, true) ~= nil and text:find("head", 1, true) ~= nil, "says what: " .. text)
	clear()
	-- (a part 20 studs up: no move at all)
	g = part("Ground", Vector3.new(60, 1, 60), Vector3.new(0, Y - 0.5, 0))
	t = part("High", Vector3.new(6, 1, 6), Vector3.new(10, Y + 20.5, 0))
	m = map()
	r = plan(m, g, Vector3.new(4, Y, 0), t, Vector3.new(10, top(t), 0))
	eq(r.reached, false, "no way up")
	text = Route.whyText(r.why) or ""
	check(text:find('"High" is 21.0 studs up', 1, true) ~= nil and text:find("no move", 1, true) ~= nil, "says what: " .. text)
	clear()
end

finish()
