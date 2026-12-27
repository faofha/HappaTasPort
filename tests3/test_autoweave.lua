-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a jump that winds between walls (world/auto/weave), and the tight search and route with it
-- (headless; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Flyer = __T3("world/auto/flyer")
local Air = __T3("world/auto/airpath")
local Style = __T3("world/auto/style")
local Drive = __T3("world/auto/drive")
local CamPlan = __T3("world/auto/camplan")
local Tight = __T3("world/auto/tight")
local Known = __T3("world/auto/known")
local Sim = __T3("world/trajectory/sim")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoTightWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, cf, class)
	local p = Instance.new(class or "Part")
	p.Name, p.Anchored, p.Size = name, true, size
	p.CFrame = typeof(cf) == "CFrame" and cf or CFrame.new(cf)
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local Weave = __T3("world/auto/weave")
local function mapOf()
	local m = Floors.Map.new({ E.char.model }, 89)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	m:split()
	return m
end
-- (the searches count real seconds)
local mockClock = os.clock
local function real(f, ...)
	os.clock = M.realClock
	local out = table.pack(pcall(f, ...))
	os.clock = mockClock
	if not out[1] then error(out[2], 0) end
	return table.unpack(out, 2, out.n)
end

-- (or the work they do, in about the seconds it takes in the game: the same whatever else the computer is at)
local function counted(f, ...)
	local clock, new, run, lines = 0, Flyer.new, Recipes.run, Weave.lines
	Flyer.new = function(g, bd, fld, harms, exact)
		local fly = new(g, bd, fld, harms, exact)
		return function(...) clock = clock + (exact and 0.0032 or 0.0003) return fly(...) end
	end
	Recipes.run = function(...) clock = clock + 0.05 return run(...) end
	Weave.lines = function(m, bd, fld, slice, time, from, loose)
		local was = clock
		local list = lines(m, bd, fld, slice, time, from, loose)
		clock = was + time
		return list
	end
	os.clock = function() return clock end
	local out = table.pack(pcall(f, ...))
	os.clock, Flyer.new, Recipes.run, Weave.lines = mockClock, new, run, lines
	if not out[1] then error(out[2], 0) end
	return table.unpack(out, 2, out.n)
end

-- a bar, and another 9 studs further and 10.5 lower, with walls to go round on the left, on the right and in the middle, each pair lower
-- than the one before
local function cluster(open)
	local a = part("A", V(5, 1, 1), V(0, Y - 0.5, 0))
	local b = part("B", V(7, 1, 1), V(-15.25, Y - 11, -0.25))
	if not open then
		for i, w in ipairs({ { -3, 0.5, 1, 4, 11.5 }, { -2.5, -3.5, 1, 1, 11.5 }, { -5.25, -2.5, 1, 2, 8.5 }, { -5.25, -5.75, 1, 1, 8.5 }, { -8.25, -4.75, 1, 3, 5.5 },
			{ -7.5, -0.5, 1, 2, 5.5 }, { -10.25, 3.5, 1, 4, 2 }, { -10.25, -2.25, 1, 2, 2 }, { -9.75, 1, 2, 1, 2 } }) do
			part("Wall" .. i, V(w[3], 25, w[4]), V(w[1], Y + w[5], w[2]))
		end
	end
	local m = mapOf()
	return m.byPart[a], m.byPart[b], m
end
local function gridOf(fa, fb)
	local cell, radii = Air.CELL, Air.RADII
	local grid, field = Weave.map(fa, fb, body, E.trajectory:world())
	check(Air.CELL == cell and Air.RADII == radii, "the other maps stay as they are")
	return grid, field
end

section("lines between the walls")
do
	local fa, fb = cluster()
	local grid, field = gridOf(fa, fb)
	-- (too narrow for the camera's own turns: the loose ones, which are learnt)
	local list = real(Weave.lines, grid, body, field, nil, 10, nil, true)
	check(list and #list >= 1 and #list <= Weave.MOST, "found (" .. tostring(list and #list) .. ")")
	check(list and list[1] and list[1].at == nil, "a loose line has no ways of its own")
	for n, w in ipairs(list or {}) do
		local first, last = w.pts[1], w.pts[#w.pts]
		check(math.abs(first.X) <= 2.51 and math.abs(first.Z) <= 0.51, n .. ": from the bar")
		check(math.abs(last.X + 15.25) <= 3.5 + Weave.FEET and math.abs(last.Z + 0.25) <= 0.5 + Weave.FEET, n .. ": onto the other")
		-- (round the first wall's end, not through it)
		local through, turns = false, 0
		for _, p in ipairs(w.pts) do if math.abs(p.X + 3) < 0.5 and math.abs(p.Z - 0.5) < 2 then through = true end end
		check(not through, n .. ": not through the first wall")
		check(#w.points <= #w.pts and #w.points >= 4, n .. ": the points it turns at")
		check(w.late >= Weave.LATES[1] and w.late <= Weave.LATES[#Weave.LATES], n .. ": the time of its jump")
		local function worth(l) return l.rubs - Weave.ROOMY * l.clear end
		if n > 1 then check(worth(w) >= worth(list[n - 1]), n .. ": the ones with more room and less rubbing first") end
		-- (there are some as wide as the real body: narrower ones rub less and hardly ever land, and with a lot of time they pushed those out)
		check(w.clear >= 0.075, n .. ": as wide as the real body (" .. w.clear .. ")")
	end
	-- (different ones)
	for i = 1, #(list or {}) do
		for j = i + 1, #list do
			local p, q, most = list[i].pts, list[j].pts, 0
			for k = 1, math.max(#p, #q) do most = math.max(most, (p[math.min(k, #p)] - q[math.min(k, #q)]).Magnitude) end
			check(most >= 0.3, i .. " and " .. j .. " aren't the same line")
		end
	end
	-- (of several times of the jump. LIVE: six of one, of which no flight came near, where offline, a few ten thousandths of a stud
	-- off, they were of another and most searches found the jump)
	local lates, times = {}, 0
	for _, w in ipairs(list or {}) do if not lates[w.late] then lates[w.late] = true times = times + 1 end end
	check(times >= math.min(4, #(list or {})), "jumps at several times (" .. times .. " of " .. #(list or {}) .. ")")
	-- (hardly any of those: narrower ones too, live a jump with a single wide one needed them)
	local enough, all, narrow = Weave.ENOUGH, Weave.MOST, false
	Weave.ENOUGH, Weave.MOST = 99, 40
	for _, w in ipairs(real(Weave.lines, grid, body, field, nil, 10, nil, true) or {}) do narrow = narrow or w.clear < 0.075 end
	Weave.ENOUGH, Weave.MOST = enough, all
	check(narrow, "too few as wide as the body: narrower ones as well")
	-- (no time: none, and no error)
	eq(real(Weave.lines, grid, body, field, nil, 0), nil, "no time, no lines")
	clear()
end

section("nothing in the way, and no way at all")
do
	local fa, fb = cluster(true)
	local grid, field = gridOf(fa, fb)
	local list = real(Weave.lines, grid, body, field, nil, 10)
	check(list and list[1] and list[1].rubs == 0, "with no walls a line touches none")
	eq(list and list[1] and list[1].clear, Weave.CLEAR[1], "with the most room")
	-- (its size a hair off by rounding: the same starts. LIVE: a bar 8 long was 7.9999, and the lines found were others)
	do
		local long, wide = grid.a.hu, grid.a.hv
		for _, by in ipairs({ -5e-5, 5e-5 }) do
			grid.a.hu, grid.a.hv = long + by, wide + by
			local found = real(Weave.lines, grid, body, field, nil, 10) or {}
			check(#found > 0, "found")
			for _, w in ipairs(found) do
				local d = w.pts[1] - grid.a.c
				local i, k = (d:Dot(grid.a.u) / long + 1) / 2 * 3, (d:Dot(grid.a.v) / wide + 1) / 2 * 11
				check(math.abs(i - math.floor(i + 0.5)) < 0.01 and math.abs(k - math.floor(k + 0.5)) < 0.01, string.format("by %g: from one of 4 x 12 places (%.3f, %.3f)", by, i, k))
			end
		end
		grid.a.hu, grid.a.hv = long, wide
	end
	-- (not the same line with another end, which says nothing. LIVE: three such were all a search got)
	for i = 1, #(list or {}) do
		for j = i + 1, #list do
			local p, q, most = list[i].pts, list[j].pts, 0
			for k = 1, math.max(#p, #q) - 8 do most = math.max(most, (p[math.min(k, #p)] - q[math.min(k, #q)]).Magnitude) end
			check(most >= 0.3, i .. " and " .. j .. " differ before their ends (" .. most .. ")")
		end
	end
	-- (the way it walks to each place, turned no more at once than the camera can)
	local w, most = list[1], 0
	eq(#w.at, #w.pts - 1, "a way for each leg")
	for k = 2, #w.at do most = math.max(most, math.abs(math.atan2(math.sin(w.at[k] - w.at[k - 1]), math.cos(w.at[k] - w.at[k - 1])))) end
	check(most <= 0.42 + 1e-6, "turned " .. most .. " at most")
	-- (a start inside a wall is none, however near its edge is)
	part("Beside", V(6, 25, 1), V(0, Y + 10, 1))
	grid, field = gridOf(fa, fb)
	list = real(Weave.lines, grid, body, field, nil, 10)
	local inside = 0
	for _, w in ipairs(list or {}) do if w.pts[1].Z > 0.35 then inside = inside + 1 end end
	check(list and #list > 0, "past a wall along the bar")
	eq(inside, 0, "none starts with the body in the wall")
	part("Shut", V(1, 60, 60), V(-7, Y, 0))
	grid, field = gridOf(fa, fb)
	eq(real(Weave.lines, grid, body, field, nil, 10), nil, "a wall right across: none")
	clear()
end

section("walked off an edge the floor rises to, however little, it doesn't fall before the jump (live)")
do
	for _, c in ipairs({ { -1.3e-5, true, "up a millionth of a slope" }, { 0, false, "flat" }, { 1.3e-5, false, "down it" } }) do
		local a = part("A", V(4, 1, 4), CFrame.new(0, Y - 0.5, 0) * CFrame.Angles(c[1], 0, 0))
		local b = part("B", V(4, 1, 4), V(0, Y - 0.5, 15.5))
		local m = mapOf()
		local grid, field = Weave.map(m.byPart[a], m.byPart[b], body, E.trajectory:world())
		eq(real(Weave.lines, grid, body, field, nil, 1.5, nil, true) ~= nil, c[2], c[3] .. ": 11.5 studs")
		clear()
	end
end

section("learnt: the camera steers nearer to the line each time")
do
	local fa, fb = cluster()
	local grid, field = gridOf(fa, fb)
	-- (from closer places than usual: of those lines one is hard enough to have something to learn)
	local starts = Weave.STARTS
	Weave.STARTS = 0.4
	local w = real(Weave.lines, grid, body, field, nil, 10, nil, true)[1]
	Weave.STARTS = starts
	local air = Air.grid(fa, fb, body, E.trajectory:world())
	local fly = Flyer.new(air, body, Air.field(air))
	local step = { kind = "wrap", from = fa, to = fb, p = Floors.nearest(fa, fb.c, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	local goal = { floor = fb }
	-- (how far across the line a flight with a thin body is off it, on average)
	local function off(points)
		local r = Tight.recipe({ points = points, late = w.late, turn = w.late + 0.05, wound = true }, 1, step, goal, body)
		local at = {}
		Flyer.trace = function(x, _, z) at[#at + 1] = V(x, 0, z) end
		fly(r, 0, 0, -Tight.LEARN_THIN)
		Flyer.trace = nil
		local sum, n = 0, 0
		for k = 3, #w.pts - 2 do
			local best = math.huge
			for _, p in ipairs(at) do best = math.min(best, (p - w.pts[k] * V(1, 0, 1)).Magnitude) end
			sum, n = sum + best, n + 1
		end
		return sum / n
	end
	local tries, before = {}, table.clone(w.pts)
	Flyer.trace = nil
	Tight.learn(w, 1, step, goal, fly, body, function(points) tries[#tries + 1] = points end)
	eq(#tries, Tight.LEARN, "so many practice flights")
	eq(Flyer.trace, nil, "nothing left behind")
	eq(tries[1][5], w.pts[5], "the line itself first")
	eq(tries[#tries][1], w.pts[1], "from the same place")
	for i, p in ipairs(before) do if p ~= w.pts[i] then check(false, "the line is changed") end end
	local list = {}
	for i, points in ipairs(tries) do list[i] = off(points) end
	local best = math.min(table.unpack(list))
	check(best < list[1] * 0.9, string.format("nearer than at first (%.3f, was %.3f)", best, list[1]))
	-- (a flight that fails leaves nothing behind either)
	local ok = pcall(Tight.learn, w, 1, step, goal, function() error("no") end, body, function() end)
	check(not ok and Flyer.trace == nil, "an error is one, and nothing left behind")
	clear()
end

section("a corner it only clips counts")
do
	-- (straight on past the corner of a wall that reaches 0.1 studs into its way)
	local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-10, Y - 0.5, 0))
	local function rubsOf()
		local m = mapOf()
		local fa, fb = m.byPart[a], m.byPart[b]
		local grid = Air.grid(fa, fb, body, E.trajectory:world())
		local r = Recipes.steered({ V(1, Y, 0), V(-10, Y, 0) }, body, 1, 0.12)
		local _, _, _, rubs = Flyer.new(grid, body, Air.field(grid))(r)
		return rubs
	end
	eq(rubsOf(), 0, "nothing in the way: none")
	part("Corner", V(1, 25, 2), V(-5, Y, 1.35))
	local rubs = rubsOf()
	local pushed = Flyer.PUSHED
	Flyer.PUSHED = 0
	local speed = rubsOf()
	Flyer.PUSHED = pushed
	check(rubs and rubs > speed + 0.05 * 15, string.format("clipped: more than its speed against it (%s, %s)", tostring(rubs), tostring(speed)))
	clear()
end

section("frames of no step or of several: a quick flight as the sim (live at 240 FPS: 1, 1, 1, 1, 2, 0, 1, 1)")
do
	local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-10, Y - 0.5, 0))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local world = E.trajectory:world()
	local grid = Air.grid(fa, fb, body, world)
	local step = { kind = "wrap", from = fa, to = fb, p = V(1, Y, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	for _, frames in ipairs({ { 1 }, { 1, 1, 1, 1, 2, 0, 1, 1 }, { 2 }, { 2, 0 }, { 0, 3, 0, 1 } }) do
		for _, late in ipairs({ 0.12, 0.15, 0.18, 0.2, 0.24 }) do
			local body2 = table.clone(body)
			body2.frameSteps, body2.autoRotate = frames, false
			local r = Recipes.steered({ V(1, Y, 0), V(-10, Y, 0) }, body2, 1, late)
			r.below, r.run = Y - 4, false
			local flown = {}
			Flyer.trace = function(x, y, z, _, _, _, _, t) flown[#flown + 1] = { t, V(x, y, z) } end
			Flyer.new(grid, body2, Air.field(grid), nil, true)(r)
			Flyer.trace = nil
			Recipes.run(step, r, body2, world, nil)
			local pts, most, n = Recipes.last, 0, 0
			for _, f in ipairs(flown) do
				for i, t in ipairs(pts.t) do
					if math.abs(t - f[1]) < 1e-4 then most, n = math.max(most, (pts[i] - f[2]).Magnitude), n + 1 end
				end
			end
			check(n >= 5 and most < 0.1, string.format("frames of %s steps, jumped after %.2f: the same flight (%.2f off at most, %d places)", table.concat(frames, " "), late, most, n))
		end
	end
	clear()
end

section("walked off the edge: a jump as late as the sim lets it, and none after")
do
	local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-10, Y - 0.5, 0))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local world = E.trajectory:world()
	local grid = Air.grid(fa, fb, body, world)
	local step = { kind = "wrap", from = fa, to = fb, p = V(1, Y, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	for _, frames in ipairs({ { 1 }, { 2 }, { 4 }, { 1, 1, 1, 1, 2, 0, 1, 1 } }) do
		local body2 = table.clone(body)
		body2.frameSteps, body2.autoRotate = frames, false
		local fly = Flyer.new(grid, body2, Air.field(grid), nil, true)
		local apart, went, not_ = 0, 0, 0
		for k = 0, 44 do
			local r = Recipes.steered({ V(1, Y, 0), V(-10, Y, 0) }, body2, 1, 0.28 + k / 240)
			r.below, r.run = Y - 4, false
			local top, simTop = -math.huge, -math.huge
			Flyer.trace = function(_, y) top = math.max(top, y) end
			fly(r)
			Flyer.trace = nil
			Recipes.run(step, r, body2, world, nil)
			for _, p in ipairs(Recipes.last) do simTop = math.max(simTop, p.Y) end
			local up, simUp = top > Y + G + 2, simTop > Y + G + 2
			if up ~= simUp then apart = apart + 1 end
			if simUp then went = went + 1 else not_ = not_ + 1 end
		end
		check(went >= 4 and not_ > 5, string.format("frames of %s steps: %d jump, %d too late", table.concat(frames, " "), went, not_))
		eq(apart, 0, "frames of " .. table.concat(frames, " ") .. " steps: the flights that jump are the ones that do in the sim")
	end
	clear()
end

section("standing on the platform's edge, the root a little past it, is a landing")
do
	local world = E.trajectory:world()
	for _, c in ipairs({ { 0.05, true }, { 0.15, true }, { 0.35, false } }) do
		-- (a wall on b stops it with the root that far outside b's edge)
		local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-8, Y - 2.5, 0))
		part("Stop", V(1, 12, 3), V(-6.5 + c[1] - 0.425 - 0.5, Y + 4, 0))
		local m = mapOf()
		local fa, fb = m.byPart[a], m.byPart[b]
		local step = { kind = "wrap", from = fa, to = fb, p = V(1, Y, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
		local function run(wound)
			local r = Recipes.steered({ V(1, Y, 0), V(-6.6, Y, 0) }, body, 1, 0.16)
			r.below, r.wound = Y - 8, wound
			-- (facing the wall all along)
			for _, sg in ipairs(r.script) do sg.path, sg.side, sg.face, sg.toward = nil, nil, V(-1, 0, 0), V(-9, Y, 0) end
			return Recipes.run(step, r, body, world, nil), Recipes.last
		end
		local land, all = run(true)
		local last = all[#all]
		near(last.X, -6.5 + c[1], 0.03, c[1] .. " outside: where it stops")
		near(last.Y, Y - 2 + G, 0.03, c[1] .. " outside: on the platform")
		eq(land ~= nil, c[2], c[1] .. " outside: landed")
		check(not land or #land >= 3 and #land < #all and land.t[#land] < all.t[#all], c[1] .. " outside: up to there")
		eq((run(nil)), nil, c[1] .. " outside: not for the other moves")
		clear()
	end
	-- (and one that only falls past there isn't)
	local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-8, Y - 2.5, 0))
	part("Stop", V(1, 12, 3), V(-6.5 + 0.1 - 1, Y + 4, 3))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local step = { kind = "wrap", from = fa, to = fb, p = V(1, Y, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	local r = Recipes.steered({ V(1, Y, 0), V(-6, Y, 3.2) }, body, 1, 0.16)
	r.below, r.wound = Y - 8, true
	eq((Recipes.run(step, r, body, world, nil)), nil, "falling past its side: no")
	clear()
end

section("how far off a flight was: to the inch, given up only when it can't get near, and from a lower jump")
do
	local fa, fb = cluster()
	local world = E.trajectory:world()
	local grid = Air.grid(fa, fb, body, world)
	local coarse, fine = Air.field(grid), Air.field(grid, nil, true)
	-- (walked across the map: hardly ever a step bigger than the walk (past a wall there is one), and about the same as in squares)
	local jump, step, apart, n = 0, 0, 0, 0
	for z = -4, 4, 1 do
		local lastF, lastC = nil, nil
		for x = -14, 2, 0.05 do
			local f, c = fine(x, z), coarse(x, z)
			if f and c then
				n = n + 1
				apart = math.max(apart, math.abs(f - c))
				if lastF and math.abs(f - lastF) > 0.15 then jump = jump + 1 end
				if lastF and math.abs(c - lastC) > 0.15 then step = step + 1 end
				lastF, lastC = f, c
			else lastF, lastC = nil, nil end
		end
	end
	check(n > 500 and step > 100 and jump < step * 0.2, string.format("%d places: %d steps, %d in squares", n, jump, step))
	check(apart < 1, string.format("as far as those say, or nearly (%.2f)", apart))
	-- (flights to the other platform or a bit past it: the same answer with the stop and without, unless it is further off than asked)
	clear()
	fa, fb = cluster(true)
	grid = Air.grid(fa, fb, body, world)
	local fly = Flyer.new(grid, body, Air.field(grid, nil, true), nil, true)
	local rng = Random.new(5)
	local given, same = 0, 0
	for k = 1, 60 do
		local pts = { V(-1 + rng:NextNumber(-1, 1), Y, 0) }
		local side = rng:NextNumber(-12, 12)
		for i = 2, 6 do pts[i] = V(pts[1].X - (i - 1) * 2.6, Y, side * (i - 1) / 5) end
		local r = Recipes.steered(pts, body, k % 2 == 0 and 1 or -1, 0.12)
		r.below = Y - 14
		local ok, miss, hurt, rubs = fly(r, 0, 0, 0)
		local most = rng:NextNumber(0.1, 2)
		local ok2, miss2, hurt2, rubs2 = fly(r, 0, 0, 0, 0, 0, most)
		if ok2 == ok and miss2 == miss and rubs2 == rubs then same = same + 1
		else
			given = given + 1
			if ok or miss <= most then check(false, string.format("given up at %.2f, but it came as near as %.2f", most, miss)) end
		end
	end
	check(given >= 5 and same >= 5, string.format("%d given up, %d flown to the end", given, same))
	clear()
	-- (a jump that comes out lower: as in the sim with that much less)
	local a, b = part("A", V(3, 1, 3), V(0, Y - 0.5, 0)), part("B", V(3, 1, 3), V(-10, Y - 0.5, 0))
	local m = mapOf()
	local g2 = Air.grid(m.byPart[a], m.byPart[b], body, world)
	local r = Recipes.steered({ V(1, Y, 0), V(-10, Y, 0) }, body, 1, 0.12)
	local function top(low, js)
		local bd = table.clone(body)
		bd.jumpSpeed = js
		local most = -math.huge
		Flyer.trace = function(_, y) most = math.max(most, y) end
		Flyer.new(g2, bd, Air.field(g2), nil, true)(r, 0, 0, 0, 0, 0, nil, low)
		Flyer.trace = nil
		return most
	end
	near(top(2.4, 50), top(nil, 47.6), 1e-6, "as high as with that much less")
	check(top(nil, 50) - top(2.4, 50) > 0.4, "lower than without")
	clear()
end

section("moves of them")
do
	local fa, fb, m = cluster()
	local step = { kind = "wrap", from = fa, to = fb, p = Floors.nearest(fa, fb.c, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	local world = E.trajectory:world()
	local got, wound, most = 0, false, 0
	local R, rubs = __T3("world/auto/recipes"), {}
	local ran = R.run
	R.run = function(st, r, bd, ...) if bd.turnRub then rubs[bd.turnRub] = true end return ran(st, r, bd, ...) end
	-- (the sims take the body as wide as it really is)
	local widths, was, last = {}, Tight.steady, nil
	Tight.steady = function(st, goal, r, bd, ...) widths[bd.box.X] = true if r.wound then last = { st, goal, r, bd, ... } end return was(st, goal, r, bd, ...) end
	local landing, sorted = 0, true
	local learn, learnt = Tight.learn, 0
	Tight.learn = function(...) learnt = learnt + 1 return learn(...) end
	for _, seed in ipairs({ 11, 18, 3 }) do
		local list = counted(Tight.search, step, body, world, nil, { time = 14, seed = seed })
		-- (once one lands the flights go on from it, and most of those land too; and none is kept over a better one)
		for _, l in ipairs(Tight.last.lanes) do
			local n = 0
			for _, try in ipairs(l.late and l.pool or {}) do if try.rank < 100 then n = n + 1 end end
			landing = math.max(landing, n)
			for k = 2, #l.pool do if l.pool[k].rank < l.pool[k - 1].rank then sorted = false end end
		end
		if list then
			got = got + 1
			most = math.max(most, list[1].steady)
			check(list[1].steady > 0, string.format("seed %d: steady (%.2f)", seed, list[1].steady))
			for _, sg in ipairs(list[1].script) do if sg.flick == CamPlan.WOUND then wound = true end end
		end
	end
	check(landing >= 15, "flights that land lead to more of them (" .. landing .. ")")
	check(sorted, "each search's flights stay in order, the best first")
	check(got >= 2, "found with at least two of three seeds (" .. got .. ")")
	check(most >= 0.4, "one of them steady (" .. most .. ")")
	check(wound, "the camera keeps closer to such a line")
	Tight.steady, Tight.learn, R.run = was, learn, ran
	check(next(rubs) == nil, "the contacts know how a wall rubs: not tried with others")
	check(learnt >= 2, "its lines practised first (" .. learnt .. ")")
	check(widths[2] and next(widths, next(widths)) == nil, "tried with the body as wide as it is")
	-- (no flight that knows the walls near b: the rest of the time as before, with the lines it has)
	do
		local new, search, wl, looks, looked, near = Flyer.new, Tight.search, Weave.lines, {}, 0, false
		Flyer.new = function(g, bd, fld, harms, exact)
			local fly = new(g, bd, fld, harms, exact)
			if exact and not near and #looks < 2 then return function() return false, 9, false, 0 end end
			return fly
		end
		Weave.lines = function(...) looked = looked + 1 return wl(...) end
		Tight.search = function(s, bd, w, sl, o) looks[#looks + 1] = o return search(s, bd, w, sl, o) end
		local list, n = counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		eq(#looks, 2, "looked at once more")
		local o = looks[2] or {}
		check(o.lines and o.lines[1] and #o.lines[1] > 0, "with the lines of the first")
		check(o.time and o.time > 14 * Tight.AGAIN_LEAST and o.time < 14, "in the time that is left (" .. tostring(o.time) .. ")")
		check(list and list[1] and n > 0, "a way found so")
		local once = looked
		-- (and one that comes near but has no flight landing by half of the time. LIVE: a single one 2 - 4 studs off took all of it)
		looks = {}
		Flyer.new = function(g, bd, fld, harms, exact)
			local fly = new(g, bd, fld, harms, exact)
			if exact and #looks < 2 then return function() return false, 2, false, 0 end end
			return fly
		end
		list = counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		eq(#looks, 2, "near but never there: the other way as well")
		check(looks[2] and looks[2].time <= 14 * (1 - Tight.VAIN) + 0.1 and looks[2].time > 14 * Tight.AGAIN_LEAST, "from half of the time on (" .. tostring(looks[2] and looks[2].time) .. ")")
		check(list and list[1], "a way found so")
		-- (that one ends as soon as all of its flights got stuck: again from other places, for as long as there is time)
		looks = {}
		Flyer.new = function(g, bd, fld, harms, exact)
			local fly = new(g, bd, fld, harms, exact)
			if #looks < (exact and 2 or 3) then return function() return false, 9, false, 0 end end
			return fly
		end
		list = counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		eq(#looks, 3, "until one of them comes near")
		check(looks[3] and looks[2].seed ~= looks[3].seed, "each from other places")
		check(looks[3] and looks[3].time < looks[2].time and looks[3].lines == looks[2].lines, "in what is left, with the same lines")
		check(list and list[1], "a way found so too")
		Flyer.new = function(g, bd, fld, harms, exact)
			local fly = new(g, bd, fld, harms, exact)
			if exact and not near and #looks < 2 then return function() return false, 9, false, 0 end end
			return fly
		end
		looks, near, looked = {}, true, 0
		counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		eq(#looks, 1, "not where flights came near")
		eq(once, looked, "the lines looked for as often with one look as with two")
		-- (nothing landed, but there is a line with the real body's room: worth the longer look)
		Flyer.new = function(...) return function() return false, 9, false, 0 end end
		local none, _, off = counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		eq(none, nil, "no way") check(off and off <= Route.AGAIN_NEAR, "worth another look (" .. tostring(off) .. ")")
		Weave.lines = function(...) looked = looked + 1 local l = wl(...) for _, w in ipairs(l or {}) do w.clear = 0.03 end return l end
		none, _, off = counted(function(...) return Tight.search(...) end, step, body, world, nil, { time = 14, seed = 11 })
		check(none == nil and not (off and off <= Route.AGAIN_NEAR), "not with lines only a thinner one fits on (" .. tostring(off) .. ")")
		Flyer.new, Tight.search, Weave.lines = new, search, wl
	end
	-- (how such a line is tried: with the contacts, moved a little; by the rules before, with walls that rub more or not too)
	local Sim = __T3("world/trajectory/sim")
	local lows
	local function tried()
		local seen, boxes = {}, {}
		lows = {}
		R.run = function(st, r, bd, ...) lows[bd.jumpSpeed or 50] = true if bd.turnRub then seen[bd.turnRub] = true end boxes[bd.box.X] = true return ran(st, r, bd, ...) end
		local _, n = was(last[1], last[2], last[3], last[4], last[5], last[6], 0)
		R.run = ran
		return seen, boxes, n
	end
	check(last ~= nil, "one of them tried")
	if last then
		last[4] = table.clone(last[4]) last[4].box = V(2, 2, 1)
		local seen, boxes, n = tried()
		eq(n, #Tight.WOUND_RIGID + 2, "every error with the contacts, and two that come out lower")
		local js = last[4].jumpSpeed or 50
		check(lows[js] and lows[js - 1.2] and lows[js - 2.4], "a little of its way up lost at the walls")
		check(next(seen) == nil, "none with another rub") check(boxes[2], "and the real width")
		Sim.RIGID = false
		seen, boxes, n = tried()
		Sim.RIGID = true
		eq(n, #Tight.WOUND, "every error by the rules before")
		check(seen[0] and next(seen, 0) or next(seen) and next(seen, next(seen)), "with walls that rub more, and not at all")
	end
	eq((body.box or V(2, 2, 1)).X, 2, "which stays as it is")
	-- (lines only a thinner body gets through: the loose ones with the real one's room instead)
	local lines, looseToo = Weave.lines, false
	Weave.lines = function(g, bd, f, sl, t, fr, loose)
		if loose then looseToo = true return { { points = { step.p, step.q }, pts = { step.p, step.q }, late = 0.1, clear = 0.1, rubs = 0, y = 0, tag = "loose" } } end
		return { { points = { step.p, step.q }, pts = { step.p, step.q }, at = { 0 }, late = 0.1, clear = Weave.narrow, rubs = 0, y = 0, tag = "strict" } }
	end
	for _, c in ipairs({ { 0.03, 0.1 }, { 0.075, 0.075 } }) do
		Weave.narrow, looseToo = c[1], false
		local seenAt = nil
		local learn2 = Tight.learn
		Tight.learn = function(w) seenAt = w.clear end
		real(Tight.search, step, body, world, nil, { time = 0.5, seed = 1 })
		Tight.learn = learn2
		eq(looseToo, c[1] < 0.075, c[1] .. " wide: loose ones looked for")
		eq(seenAt, c[1] < 0.075 and 0.1 or nil, c[1] .. ": the ones taken")
	end
	-- (into a slot or out of one the flights don't know the landing: none is given up or ranked by the errors there)
	Weave.narrow = 0.1
	for _, c in ipairs({ { "platform", {}, true }, { "slot", { lodge = true, miss = function() return 1 end }, false }, { "out of one", { recipe = function(try, side, st, _, bd) return Tight.recipe(try, side, st, { floor = fb }, bd) end }, false } }) do
		local goal, asked, new = c[2], false, Flyer.new
		goal.floor = fb
		Flyer.new = function(...)
			local fly = new(...)
			return function(...) if select(7, ...) ~= nil then asked = true end return fly(...) end
		end
		local st = table.clone(step)
		st.goals = { goal }
		counted(Tight.search, st, body, world, nil, { time = 3, seed = 1 })
		Flyer.new = new
		eq(asked, c[3], c[1] .. ": flights given up early")
	end
	Weave.lines, Weave.narrow = lines, nil
	-- (down further than a jump is high: still one for the tight search)
	check(Floors.rise(fa, fb) < -10, "a drop of more than 10 studs")
	local route = Route.new(m, fa, fa.c, fb, fb.c, body, world, {})
	route.order = { fa }
	local c = route:tightNext()
	check(c and c.a == fa and c.b == fb, "the route looks at it")
	-- (a plan stopped in the middle of the search hasn't looked: it isn't remembered as done)
	local known = Known.new()
	route = Route.new(m, fa, fa.c, fb, fb.c, body, world, { known = known })
	route.order = { fa }
	local search = Tight.search
	Tight.search = function() coroutine.yield() return nil, 1 end
	local co = coroutine.create(function() return route:tight({ a = fa, b = fb }, nil) end)
	coroutine.resume(co)
	eq(known:entry(fa, fb, true).tight, nil, "stopped halfway: not looked yet")
	coroutine.resume(co)
	eq(known:entry(fa, fb, true).tight, route.more, "to its end: looked")
	Tight.search = search
	clear()
	-- (12 studs between the two: looked at, wherever they are on the map's squares. 14: too far to jump)
	for _, gap in ipairs({ 12, 14 }) do
		for at = 0, 15 do
			local a, b = part("A", V(5, 1, 1), V(at, Y - 0.5, 0)), part("B", V(7, 1, 1), V(at - 6 - gap, Y - 7, 0))
			local map = mapOf()
			local fa2, fb2 = map.byPart[a], map.byPart[b]
			route = Route.new(map, fa2, fa2.c, fb2, fb2.c, body, world, {})
			route.order = { fa2 }
			eq(route:tightNext() ~= nil, gap == 12, gap .. " studs away, from x " .. at)
			clear()
		end
	end
end

finish()
