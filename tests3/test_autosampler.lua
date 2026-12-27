-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: the sampler (world/auto/sampler): jumps no recipe makes, found by trying many in the
-- sim (a platform right overhead: step off the side and swing back in), steady ones first, and the route using them
-- (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
-- (what the sampler finds by itself: these shapes have a move of their own, world/auto/upin)
local UpIn = __T3("world/auto/upin")
UpIn.may = function() return false end
local folder = Instance.new("Folder")
folder.Name = "AutoSamplerWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
-- (the tower's jump: two bars 4x1x1, one 6 studs right over the other)
local a = part("Low", Vector3.new(4, 1, 1), Vector3.new(0, Y - 0.5, 0))
local b = part("Over", Vector3.new(4, 1, 1), Vector3.new(0, Y + 5.5, 0))
local m = Floors.Map.new({ E.char.model })
m:scan(Vector3.new(-40, Y - 20, -40), Vector3.new(40, Y + 40, 40))
local fa, fb = m.byPart[a], m.byPart[b]
local world = E.trajectory:world()
local start, goal = Vector3.new(0, Y, 0), Vector3.new(0, Y + 6, 0)

section("a platform right overhead")
do
	local search = Route.new(m, fa, start, fb, goal, body, world)
	search:run()
	check(not search.result.reached, "no recipe makes it")
	local ok = false
	while ok == false do ok = search:sample() end
	check(ok == true, "the sampler does")
	search:run()
	check(search.result.reached, "the route uses it")
	local st
	for _, s in ipairs(search.result.steps) do if s.recipe == "sampled" then st = s end end
	check(st ~= nil and #st.recipes >= 1 and #st.recipes <= Sampler.KEEP, "a sampled move with its ways")
	if st then
		local all, order = true, true
		for i, r in ipairs(st.recipes) do
			if not Recipes.run(st, r, body, world) then all = false end
			if r.steady > st.recipes[1].steady then order = false end -- (near-identical ways go last, however steady)
		end
		check(all, "every way kept lands in the sim")
		check(order, "the steadiest first")
		check((st.land - goal).Magnitude < 4, "it ends on the platform")
	end
end

section("a head that only just clears an edge isn't steady (3.5)")
do
	-- (live: the plan's head passed 0.1 beside a lintel over the way, the game's hit it)
	local floor = part("Under", Vector3.new(30, 1, 30), Vector3.new(0, Y - 0.5, 200))
	local high = part("High", Vector3.new(12, 1, 12), Vector3.new(0, Y + 5.5, 210)) -- (6 up, from z 204)
	local w4 = E.trajectory:world()
	local r = { name = "sampled", sampled = true, p = Vector3.new(0, Y, 200), aim = Vector3.new(0, Y + 6, 207), dir = Vector3.zAxis, run = false, span = 0.9,
		below = Y - 5, script = { { t = 0, move = Vector3.zAxis, face = Vector3.zAxis, tap = true } } }
	local m4 = Floors.Map.new({ E.char.model })
	m4:scan(Vector3.new(-20, Y - 5, 180), Vector3.new(20, Y + 20, 220))
	local st = { kind = "wrap", from = m4.byPart[floor], to = m4.byPart[high], p = r.p, q = r.aim }
	local lintel = part("Lintel", Vector3.new(4, 2, 30), Vector3.new(4, Y + 8, 200)) -- (its edge at x 2, 7 up)
	local clearOf = Sampler.steady(st, r, body, w4)
	lintel.Position = Vector3.new(3.0, Y + 8, 200) -- (at x 1: the head passes 0.07 beside it)
	local close = Sampler.steady(st, r, body, w4)
	check(clearOf > 0.5 and clearOf > close, "beside it by a stud " .. clearOf .. ", by a hair " .. close)
	lintel:Destroy(); high:Destroy(); floor:Destroy()
end

section("where the keys bring it to a stop: further in than it lands (3.5)")
do
	-- (let go to stop right at b's edge, a jump a little short stood beside it)
	local V = Vector3.new
	local big = Floors.of(part("RestBig", V(6, 1, 6), V(20, Y - 0.5, 0)), 45)
	local bar = Floors.of(part("RestBar", V(1, 1, 6), V(20, Y - 0.5, 20)), 45)
	local at = Sampler.rest(big, { V(10, Y, 0), V(17.2, Y, 0) })
	near(at.X, 17.2 + Sampler.HOLD, 1e-6, "its landing and HOLD on, the way it comes in")
	near(at.Z, 0, 1e-6, "straight on")
	near(Sampler.rest(big, { V(10, Y, 0), V(22, Y, 0) }).X, 22.5, 1e-6, "not past HOLD_IN from the far edge")
	local thin = Sampler.rest(bar, { V(10, Y, 20), V(19.7, Y, 20) })
	near(thin.X, 19.95, 0.16, "on a bar one stud wide: its middle at most")
	local pts = { V(10, Y, 0), V(17.2, Y, 0) }
	local r = Sampler.recipe(pts, 1, 0, body, Floors.of(part("RestFrom", V(4, 1, 4), V(9, Y - 0.5, 0)), 45), big)
	near(r.script[1].path[#r.script[1].path].X, at.X, 1e-6, "the steered way ends there")
	near(r.aim.X, 17.2, 1e-6, "still aimed at its landing")
	r = Sampler.recipe(pts, 2, 0, body, Floors.of(part("RestFrom2", V(4, 1, 4), V(9, Y - 0.5, 0)), 45), big)
	check(r.script[1].stop and (r.script[1].toward - V(at.X, r.script[1].toward.Y, at.Z)).Magnitude < 1e-6, "with a still camera too")
	for _, n in ipairs({ "RestBig", "RestBar", "RestFrom", "RestFrom2" }) do folder:FindFirstChild(n):Destroy() end
end

section("limits")
do
	check(not Sampler.worth(fa, { c = Vector3.new(0, Y + 14, 0), y = Y + 14, u = Vector3.xAxis, v = Vector3.zAxis, hu = 2, hv = 2, normal = Vector3.yAxis }, body), "14 studs up isn't tried")
	local step = { kind = "wrap", from = fa, to = fb, p = start, q = goal }
	local _, n = Sampler.search(step, body, world, nil, { tries = 5 })
	check(n <= 5 + 4 * 5, "no more sims than given: " .. n)
	local list = Sampler.search(step, body, world, nil, { noLock = true, tries = 400 })
	local locked = false
	for _, r in ipairs(list or {}) do if r.lock or not (r.free or r.script[1].cam) then locked = true end end
	check(not locked, "no side-on way without shift lock")
	local search = Route.new(m, fa, start, fb, goal, body, world)
	search:run()
	search.sampleSims = Route.SAMPLE_SIMS
	check(search:sample() == nil, "the plan's sims used up: no more sampling")
end

section("after a sampled jump: the moves already known first")
do
	-- (live: the whole search ran its full time again after every one found)
	local m2 = Floors.Map.new({ E.char.model })
	m2:scan(Vector3.new(-40, Y - 20, -40), Vector3.new(40, Y + 40, 40))
	local search = Route.new(m2, m2.byPart[a], start, m2.byPart[b], goal, body, world)
	search:run()
	local ok = false
	while ok == false do ok = search:sample() end
	local other = part("Unseen", Vector3.new(4, 1, 4), Vector3.new(7, Y - 0.5, 0))
	local fo = Floors.of(other, 45)
	m2:add(fo)
	local looked, edge = 0, search.edge
	search.edge = function(...) looked = looked + 1; return edge(...) end
	search:run(nil, true)
	check(ok and search.result.reached and looked == 0, "there, no other move worked out (" .. looked .. ")")
	check(not (search.pairs[m2.byPart[a]] or {})[fo], "the pair not looked at stays open")
	search:run()
	check(looked > 0, "the whole search still looks at it")
	other:Destroy()
end

section("a pole beside the takeoff")
do
	-- (0.8 studs from the bar's middle line: wider than the torso box walking along the bar, live on jump 4)
	local pole = part("Pole", Vector3.new(0.4, 6, 0.4), Vector3.new(-1, Y + 3, -0.8))
	local w = E.trajectory:world()
	local p, q = Vector3.new(0, Y, 0), Vector3.new(-1.9, Y, 0)
	check(not Route.clearWalk(w, body, p, q), "the wide box calls it blocked")
	check(Route.clearWalk(w, body, p, q, nil, nil, true), "the narrow one doesn't")
	-- (the whole route past two of them: ways from the bar's far side, found while there were no poles)
	pole.Position = Vector3.new(0, Y - 40, 0)
	local far, seed = nil, 1
	while not far and seed < 12 do
		for _, r in ipairs(Sampler.search({ kind = "wrap", from = fa, to = fb, p = start, q = goal }, body, E.trajectory:world(), nil, { seed = seed, tries = 200 }) or {}) do
			if r.p.X < -1.2 and math.abs(r.p.Z) < 0.5 then far = { r } end
		end
		seed = seed + 1
	end
	check(far ~= nil, "a way from the far side")
	pole.Position = Vector3.new(0, Y + 3, -0.8)
	local pole2 = part("Pole2", Vector3.new(0.4, 6, 0.4), Vector3.new(0, Y + 3, 0.8))
	local search = Route.new(m, fa, Vector3.new(1.4, Y, 0), fb, goal, body, E.trajectory:world())
	search:run()
	local real = Sampler.search
	Sampler.search = function() return far, 1 end
	local made = search:sample()
	Sampler.search = real
	check(made == true, "kept: the walk between the poles is clear")
	search:run()
	check(search.result.reached, "and the route takes it")
	pole2:Destroy()
	pole.Position = Vector3.new(-1, Y + 3, 0)
	check(not Route.clearWalk(E.trajectory:world(), body, p, q, nil, nil, true), "a pole on the bar still blocks")
	pole:Destroy()
end

section("the first look at a jump is a short one (3.5)")
do
	local real, asked = Sampler.search, {}
	Sampler.search = function(_, _, _, _, o) asked[#asked + 1] = o.quick or 0; return nil, 1 end
	local search = Route.new(m, fa, start, fb, goal, body, world)
	search.order, search.at, search.result = { fa }, { [fa] = start }, { closest = 6 }
	search:sampleMove(fa, fb)
	search:sampleMove(fa, fb)
	Sampler.search = real
	eq(asked[1], Route.SAMPLE_QUICK, "few quick flights")
	eq(asked[2], 0, "the second: as many as ever")
	check(Route.SAMPLE_QUICK < Sampler.FLIGHTS_NONE, "fewer than those")
	-- (nothing lands on a platform too far off: the first look ends there)
	local far = part("TooFar", Vector3.new(4, 1, 1), Vector3.new(0, Y + 5.5, 12))
	local m3 = Floors.Map.new({ E.char.model })
	m3:scan(Vector3.new(-40, Y - 20, -40), Vector3.new(40, Y + 40, 40))
	local list = Sampler.search({ kind = "wrap", from = m3.byPart[a], to = m3.byPart[far], p = start, q = far.Position }, body, world, nil, { seed = 7, tries = 100, quick = 5 })
	check(list == nil and Sampler.lastFlights and Sampler.lastFlights <= 510, "after " .. tostring(Sampler.lastFlights) .. " quick flights")
	far:Destroy()
end

section("a platform over a closed ceiling: given up early, the pairs that came close get the long look")
do
	local lid = part("Lid", Vector3.new(30, 1, 30), Vector3.new(0, Y + 7, 60))
	local lo = part("LidLow", Vector3.new(4, 1, 4), Vector3.new(0, Y - 0.5, 60))
	local hi = part("LidOver", Vector3.new(4, 1, 4), Vector3.new(0, Y + 9.5, 60))
	local m2 = Floors.Map.new({ E.char.model })
	m2:scan(Vector3.new(-20, Y - 5, 40), Vector3.new(20, Y + 20, 80))
	local A, B = m2.byPart[lo], m2.byPart[hi]
	local list, n = Sampler.search({ kind = "wrap", from = A, to = B, p = A.c, q = B.c }, body, E.trajectory:world())
	-- (no way through the air, but the lid ends past the flight map: only the closest quick flights get a sim)
	check(list == nil and n <= Sampler.DOUBT, "no way, after " .. n .. " sims")
	-- (hi is a slab one stud thick: climbed onto from 0.7 under its top)
	check(Sampler.need(10.2, body, B) == 0 and math.abs(Sampler.need(11.2, body, B) - 0.5) < 0.3, "a pull-up's miss isn't hopeless: " .. Sampler.need(11.2, body, B))
	-- (the order of the looks: a and b near the target, c farther: c's first look came closest, so its second is first)
	local old, seen = Sampler.search, {}
	local miss = { [1] = 9, [2] = 7, [3] = 1 }
	local fl = {}
	for i = 1, 3 do fl[i] = { c = Vector3.new(i * 3, Y + 5, 0), y = Y + 5, u = Vector3.xAxis, v = Vector3.zAxis, hu = 1, hv = 1, n = i, part = lo, normal = Vector3.yAxis } end
	Sampler.search = function(step) seen[#seen + 1] = step.to.n; Sampler.lastNear = { miss = miss[step.to.n] }; return nil, 1 end
	local r = Route.new({ near = function() return fl end, hazards = {} }, fa, start, fl[1], Vector3.new(3, Y + 5, 0), body, world)
	r.order, r.at, r.result = { fa }, { [fa] = start }, { closest = 50, reached = false, steps = {} }
	for _ = 1, 6 do r:sample() end
	Sampler.search = old
	check(table.concat(seen, " ") == "1 2 3 3 2 1", "nearest first, then the closest misses first: " .. table.concat(seen, " "))
	-- (a slab on a slab: nobody stands on the lower one; a smaller one on it leaves room beside)
	local under, over = part("Under", Vector3.new(4, 1, 6), Vector3.new(0, Y + 0.5, 90)), part("OnTop", Vector3.new(5.4, 1, 7.4), Vector3.new(0, Y + 1.5, 90))
	local small = part("Small", Vector3.new(2, 1, 6), Vector3.new(0, Y + 2.5, 90))
	local m3 = Floors.Map.new({ E.char.model })
	m3:scan(Vector3.new(-10, Y - 5, 80), Vector3.new(10, Y + 10, 100))
	local w3 = E.trajectory:world()
	check(m3.byPart[under] == nil or Sampler.room(m3.byPart[under], body, w3) == false, "a covered top has no room")
	check(Sampler.room(m3.byPart[over], body, w3) and Sampler.room(m3.byPart[small], body, w3), "the ones over it do")
	under:Destroy(); over:Destroy(); small:Destroy()
	lid:Destroy(); lo:Destroy(); hi:Destroy()
end

section("the Roblox menu open")
do
	E.auto.target = goal
	M.services.GuiService.MenuIsOpen = true
	check(E.auto:start() == false, "doesn't start")
	eq(E.auto.status, "Close the Roblox menu first", "says why")
	M.services.GuiService.MenuIsOpen = false
end

section("gives the frame back")
do
	local step = { kind = "wrap", from = fa, to = fb, p = start, q = goal }
	local function yields()
		local slice = { sliceEnd = -1, spent = 0 }
		local co = coroutine.create(function() return Sampler.search(step, body, E.trajectory:world(), slice, { tries = 20 }) end)
		local n, ok, list, sims = 0, true, nil, nil
		while coroutine.status(co) ~= "dead" and n < 5000 do ok, list, sims = coroutine.resume(co); n = n + 1 end
		return n, ok, list, sims
	end
	local n, ok = yields()
	check(ok and n >= 20, "while it looks: " .. n)
	-- (the takeoffs all inside a block: nothing gets through, no sim runs)
	part("Block", Vector3.new(8, 4.5, 8), Vector3.new(0, Y + 2.5, 0))
	local ok2, list, sims = select(2, yields())
	check(ok2 and list == nil and sims == 0, "blocked takeoffs: left at once")
end

finish()
