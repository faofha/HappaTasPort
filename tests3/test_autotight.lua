-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: tight moves (world/auto/tight): off a platform round a wall the body rubs along, jumped in
-- coyote time, one key held, onto a platform or the side of a truss with a block on its top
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
local function mapOf()
	local m = Floors.Map.new({ E.char.model }, 89)
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	m:split()
	m:findLadders()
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

section("the keys of a side, and while the camera swings from one to another")
do
	local names = { [0] = "w", [0.5] = "wd", [1] = "d", [1.5] = "sd", [-0.5] = "wa", [-1] = "a", [-1.5] = "as" }
	for side, want in pairs(names) do
		local w, a, s, d = CamPlan.keys(side)
		eq((w and "w" or "") .. (a and "a" or "") .. (s and "s" or "") .. (d and "d" or ""), want, "side " .. side)
	end
	-- (the way these keys go is the way the side stands for)
	for _, side in ipairs({ -1.5, -0.5, 0.5, 1.5 }) do
		local yaw = 0.7
		local w, a, s, d = CamPlan.keys(side)
		local go = Sim.keyDir(w, a, s, d, CamPlan.dir(yaw))
		near(math.cos(CamPlan.yawOf(go) - (yaw - side * math.pi / 2)), 1, 1e-6, "goes its way: " .. side)
	end
	-- (from A to W along a straight line: A, then W + A, then W, never more than half a step off the way)
	local path = { V(0, 0, 0), V(0, 0, 100) }
	local st = CamPlan.newSteer(path, -1)
	local z, seen, worst = 0, {}, 0
	for i = 1, 200 do
		local yaw, held, key = CamPlan.steer(st, 0, z, 1 / 240, 0, 16, i > 20 and 0 or -1, true)
		z = z + 16 / 240
		if seen[#seen] ~= key then seen[#seen + 1] = key end
		local w, a, s, d = CamPlan.keys(key)
		local go = Sim.keyDir(w, a, s, d, CamPlan.dir(yaw))
		worst = math.max(worst, math.deg(math.acos(math.clamp(go.Z, -1, 1))))
		if not held then seen[#seen + 1] = "let go" end
	end
	eq(table.concat(seen, " "), "-1 -0.5 0", "A, W + A, W")
	check(worst <= 23, string.format("on its way all the time (%.1f degrees off at most)", worst))
	-- (without `on`: the side it was given, whatever the camera does)
	st = CamPlan.newSteer(path, -1)
	CamPlan.steer(st, 0, 0, 1 / 240, 0, 16, -1)
	local _, _, key = CamPlan.steer(st, 0, 0, 1 / 240, 0, 16, 0)
	eq(key, 0, "another leg: its key at once")
end

section("the floor's friction in a quick flight: as in the sim")
do
	-- (walked along a wall, pressed into it)
	local a, b = part("A", V(6, 1, 30), V(0, Y, 0)), part("B", V(6, 1, 6), V(0, Y, 28))
	part("Wall", V(1, 12, 30), V(2, Y + 6, 0))
	local m = mapOf()
	local world = E.trajectory:world()
	local fa, fb = m.byPart[a], m.byPart[b]
	local rec = { p = V(0.4, Y + 0.5, 3), dir = V(0, 0, 1), look = V(1, 0, 0), run = false, span = 0.8, sampled = true, aim = fb.c, name = "t",
		script = { { t = 0, toward = V(10, Y + 0.5, 18), face = V(1, 0, 0) } } }
	local grid = Air.grid(fa, fb, body, world)
	local last = nil
	Flyer.trace = function(x, _, z) last = V(x, 0, z) end
	local ok, miss = Flyer.new(grid, body)(rec)
	Flyer.trace = nil
	Recipes.run({ from = fa, to = fb, p = rec.p }, rec, body, world, nil)
	local pts = Recipes.last
	local sim = pts[#pts]
	check(last and sim and last.Z > 5, "both walked")
	near(last and last.Z or 0, sim.Z, 1, "as far as each other")
	check(last and last.Z < 3 + 0.8 * 16 * 0.8, "slower than with no wall")
	clear()
end

-- a wall on the platform's edge with the landing behind it, a ceiling pillar beside: only close round the wall's end
local function corner()
	local a = part("A", V(3, 17, 4), V(0, Y - 8, 0))
	part("Wall", V(5.1, 37, 1), V(0.35, Y, -2.6))
	part("Outer", V(1, 17, 1), V(-4.4, Y + 8.5, -2.4))
	local b = part("B", V(4, 3, 3), V(0.4, Y + 2, -11))
	local m = mapOf()
	return m, m.byPart[a], m.byPart[b], E.trajectory:world()
end

section("round the end of a wall")
local best, list, sims
do
	local m, fa, fb, world = corner()
	check(fa and fb, "both platforms")
	local step = { kind = "wrap", from = fa, to = fb, p = Floors.nearest(fa, fb.c, 0), q = fb.c, time = 0, technique = true }
	local goals = Tight.goals(step, body)
	eq(#goals, 1, "one goal")
	eq(goals[1].floor, fb, "the platform")
	list, sims = real(Tight.search, step, body, world, nil, { time = 12 })
	check(list and #list >= 1 and #list <= Tight.KEEP, "found (" .. tostring(list and #list) .. " ways, " .. tostring(sims) .. " sims)")
	best = list and list[1]
	if best then
		check(best.sampled and best.fine and best.look and not best.run, "starts standing, as it is")
		check(best.sideOf == 1 or best.sideOf == -1, "one key held")
		check(best.steady >= 0.4, string.format("steady (%.2f)", best.steady))
		for i = 2, #list do check(list[i].steady <= best.steady + 1e-6, "the steadiest first") end
		local land = Recipes.run(step, best, body, world, nil)
		check(land ~= nil, "lands in the sim")
		-- (a line right along the wall's end is not steady: the same moved over by as much as the follower may be off)
		local off = table.clone(best)
		off.script = {}
		for i, sg in ipairs(best.script) do
			local s2 = table.clone(sg)
			s2.path = table.clone(sg.path)
			for k = 2, #s2.path do s2.path[k] = s2.path[k] + V(2.5, 0, 0) end
			off.script[i] = s2
		end
		do local st2 = Tight.steady(step, goals[1], off, body, world, nil, 0) check(st2 < best.steady, "into the wall: less steady (" .. st2 .. " / " .. best.steady .. " side " .. best.sideOf .. " " .. tostring(best.script[1].path[2]) .. tostring(best.script[1].path[3]) .. ")") end
		-- (given up as soon as it can't be as steady as asked for)
		local _, all = Tight.steady(step, goals[1], off, body, world, nil, 0)
		local _, few = Tight.steady(step, goals[1], off, body, world, nil, 0.99)
		eq(all, #Tight.ERRORS, "every error tried")
		check(few < all, "stopped early")
		-- (the camera's styles leave it alone)
		local st = { kind = "wrap", from = fa, to = fb, p = best.p, q = fb.c, recipes = list, index = 1, script = best.script, points = best.pts, time = best.pts.t[#best.pts], recipe = "sampled" }
		Style.route({ st }, body, world, nil, 1.2)
		local r = st.recipes[st.index]
		eq(r.lateOf, best.lateOf, "the same jump")
		eq(#r.script, #best.script, "and script")
	end
	clear()
end

section("onto the side of a truss with a block on its top")
do
	local a = part("A", V(4, 1, 1.5), V(0, Y, 0))
	part("Wall", V(1.4, 18, 1), V(1.6, Y + 8, -2.4))
	local truss = part("Truss", V(2, 12, 2), V(2, Y + 5.4, -10), "TrussPart")
	local cap = part("Cap", V(2, 1, 2), V(2, Y + 11.9, -10))
	local m = mapOf()
	local world = E.trajectory:world()
	local fa, ft, fc = m.byPart[a], m.byPart[truss], m.byPart[cap]
	check(ft and fc and fc.onTruss == ft, "a block on the truss")
	local step = { kind = "wrap", from = fa, to = fc, truss = ft, p = Floors.nearest(fa, ft.c, 0), q = fc.c, time = 0, technique = true }
	local goals = Tight.goals(step, body)
	eq(#goals, 4, "its four sides")
	near((goals[1].floor.c - step.p).Magnitude, math.huge, math.huge, "in order")
	for i = 2, 4 do
		local function d(g) return V(g.floor.c.X - step.p.X, 0, g.floor.c.Z - step.p.Z).Magnitude end
		check(d(goals[i]) >= d(goals[i - 1]) - 1e-6, "the nearest first")
	end
	local g = goals[1]
	near((g.floor.c - g.face):Dot(g.n), (Tight.STRIP_IN + Tight.STRIP_OUT) / 2, 0.01, "beside its face")
	near(g.floor.grab[1], Y - 0.6 + Tight.UP, 0.01, "not at its lowest end")
	local ways, n = real(Tight.search, step, body, world, nil, { time = 14 })
	check(ways and ways[1], "found (" .. tostring(n) .. " sims)")
	local r = ways and ways[1]
	if r then
		eq(r.climb, true, "a climb")
		eq(r.script[#r.script].side, 0, "W at the truss")
		check(r.hang and r.hang > 0.45, "hangs with its head clear of the block (" .. tostring(r.hang) .. " out)")
		check(r.grabT and r.grabT < r.pts.t[#r.pts], "grabbed on the way")
		near(r.pts[#r.pts].Y, Y + 12.4 + G, 0.6, "and up on the block")
	end
	clear()
end

section("in a route: the one that gets furthest, once a plan")
do
	local m, fa, fb, world = corner()
	local known = Known.new and Known.new() or nil
	local r = Route.new(m, fa, V(0, Y + 0.5, 0), fb, fb.c, body, world, {})
	r:run()
	r.order = r.order or { fa }
	local c = r:tightNext()
	check(c and c.a == fa and c.b == fb, "it is the one to look at")
	local was = Tight.search
	local calls, timeOf, seedOf = 0, nil, nil
	Tight.search = function(step, _, _, _, o)
		calls, timeOf, seedOf = calls + 1, o.time, o.seed
		return best and { best } or nil, 5
	end
	eq(c and r:tight(c, nil), best ~= nil, "made")
	eq(calls, 1, "looked for once")
	near(timeOf, Tight.TIME, 1e-6, "for its time")
	local e = r.pairs[fa] and r.pairs[fa][fb]
	check(e and e.recipes and e.recipes[1] == best and e.kind == "wrap", "a move of the route")
	eq(r:tightNext(), nil, "not again")
	-- (one that doesn't work: not again either)
	Tight.search = function() calls = calls + 1 return nil, 3 end
	r = Route.new(m, fa, V(0, Y + 0.5, 0), fb, fb.c, body, world, {})
	r:run()
	r.order = r.order or { fa }
	c = r:tightNext()
	eq(c and r:tight(c, nil), false, "nothing")
	eq(r:tightNext(), nil, "not again in this plan")
	eq(r:tightAgain(), nil, "nor longer: it never came near")
	-- (one that came near: once more, longer, when nothing else is left)
	local function plan(near, more)
		r = Route.new(m, fa, V(0, Y + 0.5, 0), fb, fb.c, body, world, { more = more })
		r:run()
		r.order = r.order or { fa }
		c = r:tightNext()
		Tight.search = function(_, _, _, _, o) timeOf, seedOf = o.time, o.seed return nil, 3, near end
		r:tight(c, nil)
	end
	plan(Route.AGAIN_NEAR + 0.1)
	eq(r:tightAgain(), nil, "too far off: no")
	plan(1.2)
	local first, spent = seedOf, r.tightSpent
	eq(r:tightNext(), nil, "not among the others")
	c = r:tightAgain()
	check(c and c.a == fa and c.b == fb, "near: that one")
	local slice = { spent = 0, sliceEnd = math.huge }
	Tight.search = function(_, _, _, sl, o) timeOf, seedOf = o.time, o.seed sl.spent = sl.spent + 7 return nil, 3, 1.2 end
	eq(r:tight(c, slice), false, "in vain") near(timeOf, Route.AGAIN_TIME, 1e-6, "longer") check(seedOf ~= first, "from other tries")
	eq(r.tightSpent, spent, "not from the others' time")
	eq(r:tightAgain(), nil, "and no third time")
	plan(1.2)
	Tight.search = function() return best and { best } or nil, 5 end
	eq(r:tight(r:tightAgain(), nil), best ~= nil, "made this time")
	-- (an earlier plan's look, with the same memory: on its way ahead)
	do
		local memory = Known.new()
		local function look(near, list, more)
			r = Route.new(m, fa, V(0, Y + 0.5, 0), fb, fb.c, body, world, { known = memory, more = more })
			r:run()
			r.order = r.order or { fa }
			Tight.search = function() return list, 5, near end
		end
		look(1.2) r:tight(r:tightNext(), nil)
		look(1.2)
		eq(r:tightNext(), nil, "known: not looked at like the others again")
		c = r:tightAgain()
		check(c and c.b == fb, "but longer: it came near")
		r:tight(c, nil)
		look(1.2)
		eq(r:tightNext(), nil, "known") eq(r:tightAgain(), nil, "a third plan: no more")
		memory = Known.new()
		look(Route.AGAIN_NEAR + 0.1) r:tight(r:tightNext(), nil)
		look(1.2) r:tightNext()
		eq(r:tightAgain(), nil, "one that never came near: no")
		memory = Known.new()
		look(1.2) c = r:tightNext()
		Tight.search = function() return best and { best } or nil, 5 end
		r:tight(c, nil)
		look(1.2) r:tightNext()
		eq(r:tightAgain(), nil, "one that was found: no")
		-- (one that missed in the game: that one at once, before any other jump. LIVE: 20 s went into the others each time)
		memory = Known.new()
		look(1.2) eq(r:tightNext(true), nil, "none that missed yet: a new one waits its turn")
		local e = memory:entry(fa, fb, true)
		e.missed, e.tight, e.found, e.redo = 1, nil, nil, true
		look(1.2)
		c = r:tightNext(true)
		check(c and c.b == fb, "the one that missed")
		r:tight(c, nil)
		eq(e.redo, nil, "looked for again")
		look(1.2) eq(r:tightNext(true), nil, "and not a second time at once")
	end
	-- (of several the one that gets furthest, AGAINS of them)
	r.nears, r.againN = { { key = 5 }, { key = 2 }, { key = 9 } }, 0
	eq(r:tightAgain().key, 2, "the best") eq(r:tightAgain().key, 5, "the next") eq(r:tightAgain(), nil, "two a plan")
	-- (no shift lock: none of these)
	r = Route.new(m, fa, V(0, Y + 0.5, 0), fb, fb.c, body, world, { noLock = true })
	r:run()
	eq(r:tightNext(), nil, "no shift lock: none")
	Tight.search = was
	clear()
end

section("the follower: right on the start, Space held as planned")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(4, 1, 4), V(0, Y, -11))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local P = V(0, Y + 0.5, 0)
	local function drive(fine, off)
		local rec = Recipes.steered({ P, V(0, Y + 0.5, -11) }, body, 1, 0.2)
		rec.sampled, rec.fine, rec.run = true, fine, false
		local st = { kind = "jump", from = fa, to = fb, p = P, q = fb.c, recipes = { rec }, index = 1, script = rec.script, time = 0.8, recipe = "sampled" }
		local d = Drive.new({ st }, body)
		local keys = 0
		local s = { pos = P + V(off, G, 0), vel = V(0, 0, 0), vy = 0, onFloor = true, look = rec.look, shiftLocked = true, lag = 1 }
		for _ = 1, 60 do
			local c = d:frame(s, 1 / 60)
			if d.phase == "script" then break end
			if c and (c.w or c.a or c.s or c.d) then keys = keys + 1 end
		end
		return keys
	end
	check(drive(true, 0.15) > 0, "0.15 off: it steps onto it")
	eq(drive(nil, 0.15), 0, "any other jump: near enough")
	eq(drive(true, 0.03), 0, "0.03 off: near enough")
	clear()
end

section("what the walls take from a jump, and the press of one that winds between them")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(0, Y, -14))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local step = { kind = "jump", from = fa, to = fb, p = V(0, Y + 0.5, -1), q = V(0, Y + 0.5, -13), time = 0 }
	local function knocks()
		local r = Recipes.steered({ step.p, step.q }, body, 1, 0.15)
		r.lateOf = 0.15
		return select(2, Tight.scrapes(step, r, body, E.trajectory:world()))
	end
	local free = knocks()
	near(free, 0, 0.5, "in the open: nothing")
	local wall = part("Wall", V(1, 30, 1), V(0.8, Y, -7))
	check(knocks() > free + 3, "a pole in its way: thrown off it (" .. knocks() .. ")")
	wall:Destroy()
	-- (a line with its own ways is no other: pressed two frames early live the body went up 0.01 s too soon)
	local function pressAt(guided)
		local rec = Recipes.steered({ step.p, step.q }, body, 1, 0.1)
		if guided then for _, sg in ipairs(rec.script) do if sg.path then sg.path.at = { math.pi } end end end
		rec.sampled, rec.fine, rec.run = true, true, false
		local st = { kind = "jump", from = fa, to = fb, p = step.p, q = step.q, recipes = { rec }, index = 1, script = rec.script, time = 0.8, recipe = "sampled" }
		local d = Drive.new({ st }, body)
		local s = { pos = step.p + V(0, G, 0), vel = V(0, 0, 0), vy = 0, onFloor = true, look = rec.look, shiftLocked = true, lag = 1 }
		for _ = 1, 400 do
			local c = d:frame(s, 1 / 240)
			if c and c.space then return d.clock end
			if d.phase == "script" then s.pos = step.p + V(0, G, -8 * (d.clock or 0)) s.vel = V(0, 0, -8) end
		end
	end
	-- (a start with its shoulder in a pillar: pushed off its line before it begins)
	local r = Recipes.steered({ step.p, step.q }, body, 1, 0.15)
	check(not Tight.crowded(r, body, E.trajectory:world()), "room to stand")
	local side = Vector3.new(-r.look.Z, 0, r.look.X)
	local post = part("Post", V(1, 30, 1), V(0, Y, 0) + V(0, 0, -1) + side * (1.5 - 0.1))
	check(Tight.crowded(r, body, E.trajectory:world()), "0.1 in the pillar beside it")
	post.CFrame = post.CFrame + side * 0.12
	check(not Tight.crowded(r, body, E.trajectory:world()), "beside it, 0.02 clear")
	post:Destroy()
	local plain, guided = pressAt(false), pressAt(true)
	check(plain ~= nil and guided ~= nil, "both pressed")
	near(plain - guided, 0, 1e-6, "at the same time")
	clear()
end

section("the follower: the next key of a steered jump waits for the body to be where the plan has it")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(4, 1, 4), V(0, Y, -11))
	local m = mapOf()
	local fa, fb = m.byPart[a], m.byPart[b]
	local P = V(0, Y + 0.5, 0)
	-- D held from the start, W from 0.4 s; the body flies along the line `late` s behind the plan: when W comes
	local function turnAt(late, noPlan)
		local rec = Recipes.steered({ P, V(0, Y + 0.5, -11) }, body, 1, 0.1)
		local way = rec.script[1].path
		rec.script = { { t = 0, path = way, side = 1 }, { t = 0.1, path = way, side = 1, tap = true }, { t = 0.4, path = way, side = 0 } }
		rec.sampled, rec.fine, rec.run, rec.pts = true, true, false, { t = {} }
		for i = 0, 48 do rec.pts[i + 1] = P + V(0, G + 3, -16 * i / 60); rec.pts.t[i + 1] = i / 60 end
		if noPlan then rec.pts = nil end
		local st = { kind = "jump", from = fa, to = fb, p = P, q = fb.c, recipes = { rec }, index = 1, script = rec.script, time = 0.8, recipe = "sampled" }
		local d = Drive.new({ st }, body)
		local s = { pos = P + V(0, G, 0), vel = V(0, 0, 0), vy = 0, onFloor = true, look = rec.look, shiftLocked = true, lag = 1 }
		for _ = 1, 200 do d:frame(s, 1 / 240) if d.phase == "script" then break end end
		eq(d.phase, "script", "off it goes")
		s.onFloor, s.vel = false, V(0, 0, -16)
		local press
		for _ = 1, 140 do
			local t = (d.clock or 0) + 1 / 240
			s.pos = P + V(0, G + 3, -16 * math.max(0, t - late))
			local c = d:frame(s, 1 / 240)
			if c and c.space and not press then press = d.clock end
			if c and c.w and not c.d then return d.clock, press end
		end
	end
	near(turnAt(0), 0.4, 0.005, "on the plan: at its time")
	near(turnAt(0.025), 0.4 + 0.025 - Drive.LEG_BEHIND / 16, 0.006, "25 ms behind: that much later")
	local turned, pressed = turnAt(0.09)
	near(turned, 0.4 + Drive.LEG_WAIT, 0.006, "far behind: only so long")
	near(pressed, 0.1, 0.005, "the jump itself doesn't wait")
	near(turnAt(-0.05), 0.4, 0.005, "ahead of it: at its time")
	near(turnAt(0.3, true), 0.4, 0.005, "no planned line: at its time")
	clear()
end

finish()
