-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: jumps off a truss's side (world/auto/bounce): hanging on it, turned a little, out of the
-- body's back through a gap, round its corners, onto another truss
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
local Bounce = __T3("world/auto/bounce")
local Sim = __T3("world/trajectory/sim")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoBounceWorld"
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

-- a truss with a lid on it (it can't be climbed over) and another one with a block on its top behind it, off the side away
-- from the start
local function map(wall)
	local a = part("A", V(4, 1, 4), V(9, Y, 0))
	local t = part("T", V(2, 16, 2), V(0, Y + 7.5, 0), "TrussPart")
	part("Lid", V(6, 1, 6), V(0, Y + 18, 0))
	local t2 = part("T2", V(2, 16, 2), V(0, Y + 7.5, -9), "TrussPart")
	local cap = part("Cap", V(2, 1, 2), V(0, Y + 16, -9))
	if wall then part("Wall", V(6, 24, 1), V(0, Y + 8, -2)) end
	local m = mapOf()
	return m, m.byPart[a], m.byPart[t], m.byPart[t2], m.byPart[cap], E.trajectory:world()
end
local function stepOf(fa, ft, ft2, fc)
	return { kind = "wrap", from = fa, to = fc, truss = ft2, over = ft, p = Floors.nearest(fa, ft.c, 0), q = fc.c, time = 0, technique = true }
end

section("a hang on a side")
do
	local m, fa, ft, ft2, fc, world = map()
	check(fa and ft and ft2 and fc, "the map")
	local h = Bounce.hang(ft, V(0, 0, -1), 0.3, body, world)
	near((h.face - V(0, 0, -1)).Magnitude, 0, 1e-3, "on its face")
	near(h.lat, 0.3, 1e-6, "beside its middle")
	eq(h.shut, true, "a lid over it")
	near(h.hi, Y + 14.5, 0.8, "not up to where the lid is")
	near(h.out, Bounce.OUT, 1e-6, "as far out as a hang is")
	near(Bounce.hang(ft, V(0, 0, -1), 0, body, world, 0.7).out, 0.7, 1e-6, "pushed out it stays there")
	near(Bounce.hang(ft, V(0, 0, -1), 5, body, world).lat, 1 + Bounce.PAST, 1e-3, "never further past the side than its arms reach")
	-- (live: caught at its corner, 0.19 past the edge, 0.43 out: it hangs there only while it looks toward the middle; planned as
	-- on the edge, looking straight in, it slipped off on the way down in every try)
	near(Bounce.hang(ft, V(0, 0, -1), -1.19, body, world, 0.43).lat, -1.19, 1e-3, "a hang past the edge is planned where it is")
	for _, lat in ipairs({ -1.19, 1.19 }) do
		local h2 = Bounce.hang(ft, V(0, 0, -1), lat, body, world, 0.43)
		for _, a in ipairs({ 0, 20, -20 }) do
			local q = { y = Y + 6, lat = lat, a = a, k = 0, jump = false, side = 1, points = { V(0, 0, -1), V(0, 0, -9) }, turn = 0.3 }
			local r = Bounce.recipe(q, stepOf(fa, ft, ft2, fc), h2, { floor = fc }, body)
			if r then
				local c = r.look:Dot(-h2.n)
				local sees = lat + math.max(0.43, Sim.hangOut(c, 1 - math.abs(lat))) * r.look:Dot(h2.u) / c
				check(math.abs(sees) <= 1 - Bounce.SEE_EDGE + 1e-6 and math.abs(q.a) <= Bounce.TURN_EDGE, string.format("at %.2f wanted %d: turned %d, sees the bars at %.2f", lat, a, q.a, sees))
			else
				check(false, "a recipe at " .. lat .. " wanted " .. a)
			end
		end
	end
	eq(Bounce.recipe({ y = Y + 6, lat = 1.4, a = 0, k = 0, jump = false, side = 1, points = { V(0, 0, -1), V(0, 0, -9) }, turn = 0.3 }, stepOf(fa, ft, ft2, fc),
		Bounce.hang(ft, V(0, 0, -1), 1.4, body, world), { floor = fc }, body), nil, "so far past it no turn keeps it on: nothing planned")
	-- (turned as far as it holds on)
	local goal = Tight.goals(stepOf(fa, ft, ft2, fc), body)[1]
	local function turnOf(lat, out, a)
		local q = { y = Y + 8, lat = lat, a = a, k = 0, jump = true, side = 1, points = { V(0, Y, -2), V(0, Y, -8) }, turn = 0.3 }
		Bounce.recipe(q, stepOf(fa, ft, ft2, fc), Bounce.hang(ft, V(0, 0, -1), lat, body, world, out), goal, body)
		return q.a
	end
	-- (that close to the bars it would grab them again right after the jump: only turned far, or from further out)
	local function made(out, a)
		local q = { y = Y + 8, lat = 0, a = a, k = 0, jump = true, side = 1, points = { V(0, Y, -2), V(0, Y, -8) }, turn = 0.3 }
		return Bounce.recipe(q, stepOf(fa, ft, ft2, fc), Bounce.hang(ft, V(0, 0, -1), 0, body, world, out), goal, body) ~= nil
	end
	eq(made(nil, 5), false, "right at the bars: no jump")
	eq(made(nil, 36), true, "turned far: a jump")
	eq(made(0.8, 5), true, "from further out: a jump")
	-- (round a corner too: live 32 of the 42 up were gone when it grabbed them again, and it fell past the truss's foot)
	local function round(jump, out, a)
		local g = table.clone(Tight.goals({ to = ft, truss = ft, p = V(0, 0, -1) }, body)[1])
		g.hang, g.round = true, true
		return Bounce.recipe({ y = Y + 8, lat = 0, a = a, k = 0, jump = jump, side = 1, points = { V(0, Y, -2), V(2, Y, 0) }, turn = 0.3 }, stepOf(fa, ft, ft2, fc),
			Bounce.hang(ft, V(0, 0, -1), 0, body, world, out), g, body) ~= nil
	end
	eq(round(true, nil, 5), false, "right at the bars, round a corner: no jump")
	eq(round(true, 0.8, 5), true, "from further out: a jump")
	eq(round(false, nil, 5), true, "letting go is no jump")
	near(turnOf(0, nil, 35), 35, 1e-6, "in the middle: as far as asked")
	check(turnOf(0, 0.85, 38) < 33, "far out: less, the bars are out of reach along its look")
	local one, other = turnOf(0.6, nil, 35), turnOf(0.6, nil, -35)
	check(math.min(one, -other) < 28 and math.max(one, -other) > 34, "by the edge: less toward it (" .. one .. ", " .. other .. ")")
	clear()
end

section("where it hangs")
do
	local _, fa, ft, ft2, fc = map()
	local goal = Tight.goals(stepOf(fa, ft, ft2, fc), body)[1]
	local at = Bounce.at(goal, goal.face + goal.n * 0.4 + V(0, Y + 5, 0))
	check(at and math.abs(at.out - 0.4) < 1e-6 and math.abs(at.lat) < 1e-6 and at.n == goal.n, "on that side")
	eq(Bounce.at(goal, goal.face + goal.n * 1.6), nil, "too far out")
	eq(Bounce.at(goal, goal.face - goal.n * 0.6), nil, "inside")
	eq(Bounce.at(goal, goal.face + V(-goal.n.Z, 0, goal.n.X) * 2.2), nil, "beside it")
	clear()
end

section("off its side onto another truss")
local legList
do
	local _, fa, ft, ft2, fc, world = map()
	local step = stepOf(fa, ft, ft2, fc)
	local h = Bounce.hang(ft, V(0, 0, -1), 0, body, world)
	local list, sims = real(Bounce.leg, step, h, Tight.goals(step, body), body, world, nil, { time = 12 })
	check(list and list[1], "found (" .. tostring(sims) .. " sims)")
	local r = list and list[1]
	legList = list
	if r then
		check(r.steady > 0.5, "steady (" .. r.steady .. ")")
		eq(r.hold, h, "from that hang")
		check(r.y >= h.lo - 1e-6 and r.y <= h.hi + 1e-6, "from a height it can be at")
		check(r.script[2].tap, "a jump")
		check(r.script[3].path and r.script[3].t - r.script[2].t >= 0.01, "the camera waits until it is off")
		eq(Tight.missOf(step, r.goal, r, body, world), 0, "and it gets there again")
	end
	clear()
end

section("not onto the very foot of a truss")
do
	-- (live, jumps between two poles: 0.7 s after it let go it was 1 - 2 studs lower than planned; grabs planned at the foot of
	-- the bars went past under it)
	local goal = { n = V(0, 0, -1), floor = { grab = { Y, Y + 10 } } }
	local function flight(y, t) return { lateOf = 0.1, grabT = 0.1 + t, pts = { V(0, Y + 9, 0), V(0, y + 0.4, 0), V(0, y, 0), V(0, y + 2, 0), t = { 0, 0.05 + t, 0.1 + t, 0.4 + t } } } end
	eq(Bounce.low(goal, flight(Y + 0.5, 0.6)), true, "half a stud over its foot after 0.6 s: too low")
	eq(Bounce.low(goal, flight(Y + 1.5, 0.6)), false, "1.5 over it: high enough")
	eq(Bounce.low(goal, flight(Y + 0.5, 0.2)), false, "a short flight: near enough to the plan")
	eq(Bounce.low({ floor = goal.floor }, flight(Y, 0.6)), false, "onto a floor: no foot")
	-- (it counts against a leg's steadiness: never sure)
	local _, fa, ft, ft2, fc, world = map()
	local h = Bounce.hang(ft, V(0, 0, -1), 0, body, world)
	local step = { kind = "wrap", from = ft, to = fc, truss = ft2, p = V(0, Y + 0.5, 0), q = fc.c, time = 0, technique = true }
	local goals = Tight.goals(step, body)
	local list = real(Bounce.leg, step, h, goals, body, world, nil, { time = 12 })
	check(list and list[1], "a leg")
	if list and list[1] then
		local low = Bounce.low
		local r = list[1]
		Bounce.low = function() return false end
		local one = Bounce.steady(step, h, r.goal, r, body, world)
		Bounce.low = function() return true end
		local two = Bounce.steady(step, h, r.goal, r, body, world)
		Bounce.low = low
		check(two < one - 0.1 and two < Bounce.SURE, string.format("planned too low: %.2f, not %.2f", two, one))
	end
	-- (live its ways were near copies of each other: all six tries went wrong at the same spot)
	local function way(y, a, x) return { lane = "l", y = y, lat = 0, a = a, turn = 0.3, points = { V(0, 0, 0), V(x, 0, 2), V(0, 0, 9) } } end
	eq(Bounce.same(way(5, 10, 1), way(5.1, 11, 1.1)), true, "a near copy")
	eq(Bounce.same(way(5, 10, 1), way(6, 10, 1)), false, "from another height")
	eq(Bounce.same(way(5, 10, 1), way(5, 20, 1)), false, "turned otherwise")
	eq(Bounce.same(way(5, 10, 1), way(5, 10, 2)), false, "through another spot")
	local other = way(5, 10, 1)
	other.lane = "m"
	eq(Bounce.same(way(5, 10, 1), other), false, "another side")
	for i = 1, #(list or {}) do
		for k = i + 1, #list do check(not Bounce.same(list[i].q, list[k].q), "ways " .. i .. " and " .. k .. " differ") end
	end
	clear()
end

section("round its corner first")
do
	local _, fa, ft, ft2, fc, world = map()
	local step = stepOf(fa, ft, ft2, fc)
	local h = Bounce.hang(ft, V(1, 0, 0), 0, body, world)
	local list, sims = real(Bounce.on, step, h, body, world, nil, { time = 8 })
	check(list and list[1], "found (" .. tostring(sims) .. " sims)")
	if list then
		check(#list[1].legs >= 0 and #list[1].legs < Bounce.LEGS, "with the legs after it (" .. #list[1].legs .. ")")
		check(list[1].steadyAll <= list[1].steady + 1e-9, "as sure as all of them")
		if #list[1].legs > 0 then
			eq(list[1].goal.hang, true, "the first one ends hanging")
			check(list[1].hangAt and list[1].hangAt.out, "and says where")
			local q, g = table.clone(list[1]), table.clone(list[1].goal)
			q.pts, g.lat = nil, list[1].hangAt.lat
			eq(Tight.missOf(step, g, q, body, world), 0, "hanging where the next one goes from: it does")
			q.pts, g.lat = nil, list[1].hangAt.lat + 0.6
			check(Tight.missOf(step, g, q, body, world) > 0, "beside it: it doesn't")
		end
	end
	clear()
	-- (a wall over the side the jump goes from: no way)
	_, fa, ft, ft2, fc, world = map(true)
	step = stepOf(fa, ft, ft2, fc)
	h = Bounce.hang(ft, V(0, 0, -1), 0, body, world)
	list = real(Bounce.leg, step, h, Tight.goals(step, body), body, world, nil, { time = 1 })
	eq(list, nil, "a wall in front of it: nothing")
	clear()
end

section("round a corner: to the spot the next one goes from")
do
	local _, fa, ft, ft2, fc, world = map()
	local h = Bounce.hang(ft, V(1, 0, 0), 0, body, world)
	local turn = { from = ft, to = ft, p = V(0, Y + 0.5, 0), q = ft.c, hang = true }
	local goal
	for _, g in ipairs(Tight.goals({ to = ft, truss = ft, p = h.face }, body)) do
		if g.n:Dot(V(0, 0, -1)) > 0.9 then goal = g end
	end
	goal.hang, goal.round = true, true
	local list = real(Bounce.leg, turn, h, { goal }, body, world, nil, { time = 12 })
	check(list and list[1], "found")
	local r = list and list[1]
	if r then
		local function miss(lat)
			local q, g = table.clone(r), table.clone(goal)
			q.pts, g.lat = nil, lat
			return Tight.missOf(turn, g, q, body, world)
		end
		eq(miss(nil), 0, "it hangs there")
		eq(miss(r.hangAt.lat), 0, "right where it should")
		check(miss(r.hangAt.lat + 0.6) > 0, "beside it: not good enough")
		local EDGE = Tight.EDGE
		Tight.EDGE = -1
		check(miss(nil) > 0, "too near the side's edge: neither")
		Tight.EDGE = EDGE
		check(Tight.EDGE <= 0.8, "the edge is off limits")
		local touched = Tight.touched
		Tight.touched = function() return true end
		check(miss(nil) > 0, "brushed the bars side on first: neither")
		Tight.touched = touched
	end
	clear()
end

section("in a route: a way over a truss with a lid")
do
	local m, fa, ft, ft2, fc, world = map()
	local r = Route.new(m, fa, V(9, Y + 0.5, 0), fc, fc.c, body, world, {})
	r:run()
	r.order = r.order or { fa }
	local c = r:bounceNext()
	check(c and c.a == fa and c.b == fc and c.over == ft, "it is the one to look at")
	local was, calls = Bounce.chain, 0
	Bounce.chain = function() calls = calls + 1 return nil, 3 end
	eq(c and r:bounce(c, nil), false, "nothing found")
	local again = r:bounceNext()
	check(not again or again.b ~= fc or again.over ~= ft or again.a ~= fa, "not again in this plan")
	Bounce.chain = was
	r = Route.new(m, fa, V(9, Y + 0.5, 0), fc, fc.c, body, world, { noLock = true })
	r:run()
	eq(r:bounceNext(), nil, "no shift lock: none")
	clear()
end

section("the follower: to the height, then off")
do
	local _, fa, ft, ft2, fc = map()
	local rec = legList and legList[1]
	if rec then
		local st = stepOf(fa, ft, ft2, fc)
		st.recipes, st.index, st.script, st.recipe, st.time = { rec }, 1, rec.script, "sampled", 2
		local d = Drive.new({ st }, body)
		d:hold(rec)
		eq(d.phase, "hold", "holding")
		local pos = rec.hold.face + rec.hold.n * 0.31 + V(0, rec.y - 1, 0)
		local s = { pos = pos, vel = V(0, 0, 0), vy = 0, onFloor = false, climbing = true, look = rec.look, shiftLocked = true, lag = 1 }
		local c = d:frame(s, 1 / 60)
		check(c.w and not c.s, "up to it")
		s.pos = pos + V(0, 2, 0)
		c = d:frame(s, 1 / 60)
		check(c.s and not c.w, "down to it")
		s.pos = pos + V(0, 1, 0)
		for _ = 1, 40 do
			c = d:frame(s, 1 / 60)
			if d.phase ~= "hold" then break end
			check(not c.space, "no jump while it waits")
		end
		eq(d.phase, "script", "there: the jump")
		local space, at, off = 0, nil, nil
		for k = 1, 40 do
			c = d:frame(s, 1 / 240)
			if c and c.space then space, at = space + 1, at or d.clock end
			s.jumped = at ~= nil
			if at and not off and d.clock > at + 0.02 then
				-- (Climbing already says the jump took: it is held until it is off)
				check(c.space, "Space held while it still climbs")
				s.climbing, off = false, true
			end
		end
		near(at or 0, rec.lateOf - Drive.OFF_EARLY, 1 / 240 + 1e-6, "pressed a little early: the press takes that long")
		check(at and at < rec.lateOf - 0.003, "at least 3 ms before")
		check(space < 14, "let go once it is off (" .. space .. " frames)")
		-- (lost the bars while it waits)
		d:hold(rec)
		s.climbing, s.jumped, c = false, false, nil
		for _ = 1, 60 do
			d:frame(s, 1 / 60)
			if d.event then break end
		end
		eq(d.event and d.event.reason, "missed the landing", "fell off: a miss")
	end
	clear()
end

section("the sim: it lets go where it stops seeing the bars")
do
	local _, fa, ft = map()
	local world = E.trajectory:world()
	local function after(lat, a)
		local h = Bounce.hang(ft, V(0, 0, -1), lat, body, world)
		local st = table.clone(body)
		local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
		local look = V(s, 0, c)
		Recipes.hangStart(st, { hold = h, y = Y + 9, lat = h.lat, look = -h.n })
		local pts = Sim.run(st, { script = { { t = 0, face = -h.n }, { t = 0.05, face = look } } }, world, { time = 0.4, every = 1 / 60 })
		return pts[#pts].Y
	end
	near(after(0, 25), Y + 9, 0.05, "in the middle, turned 25 degrees: it holds on")
	check(after(0.9, 25) < Y + 8.5 or after(0.9, -25) < Y + 8.5, "by the edge, turned past it: it falls")
	check(after(0.9, 25) > Y + 8.9 or after(0.9, -25) > Y + 8.9, "turned the other way it holds on there too")
	-- (live, 0.7 and 0.9 beside the middle: turned 55 degrees toward the middle it held on, 0.46 out: the shoulder that would
	-- push it out is past the edge; in the middle of a side it lets go at 43 - 45)
	check(math.max(after(0.7, 55), after(0.7, -55)) > Y + 8.9, "by the edge, turned 55 degrees toward the middle: it holds on")
	check(math.min(after(0.7, 55), after(0.7, -55)) < Y + 8.5, "and away from it, it falls")
	check(math.max(after(0, 50), after(0, -50)) < Y + 8.5, "in the middle, turned 50 degrees: it falls")
	local cos = function(a) return math.cos(math.rad(a)) end
	near(Sim.hangOut(cos(40)), 0.6975, 1e-3, "pushed out in the middle of a side")
	near(Sim.hangOut(cos(40), 1.3), 0.6975, 1e-3, "and turned toward the edge")
	check(Sim.hangOut(cos(40), 0.5) <= 0.48, "less with the edge half a stud beside it (live 0.45)")
	near(Sim.hangOut(cos(45), 0.5), 0.55, 0.03, "live 0.55 at 45 degrees")
	check(Sim.hangOut(cos(55), 0.3) <= 0.46, "live 0.45 with the edge 0.3 beside it, at 55 degrees")
	clear()
end

section("against the truss before it faces it")
do
	local goal = { face = V(0, 0, -1), n = V(0, 0, -1), floor = { v = V(1, 0, 0), hv = 1 } }
	local function path(look, speed)
		local pts = { t = {}, f = {} }
		for i = 1, 12 do
			pts[i], pts.t[i], pts.f[i] = V(0, Y, -1 - 1.6 + speed * (i - 1) / 60), (i - 1) / 60, look
		end
		return pts
	end
	eq(Tight.touched(path(V(0, 0, 1), 8), 1, goal), false, "facing it: fine")
	eq(Tight.touched(path(V(1, 0, 0), 8), 1, goal), true, "side on, fast: it bounces off")
	eq(Tight.touched(path(V(1, 0, 0), 3), 1, goal), false, "side on, slowly: it slides along")
	eq(Tight.touched(path(V(1, 0, 0), 8), 0.01, goal), false, "only up to the grab")
end

section("missed: from where it hung again")
do
	local AutoComplete = __T3("world/autocomplete")
	local A = E.auto
	E.modes:request("create")
	M.steps(5)
	E.modes:request("unpause")
	M.steps(60)
	local n = E.tl:count()
	check(n > 30, "a recording (" .. n .. " frames)")
	local st = { kind = "wrap", p = V(0, Y, 0), over = {}, recipes = {} }
	local list = { { name = "one" }, { name = "two" }, { name = "three" } }
	local held, at = nil, nil
	A.running, A.following, A.body, A.stepFrame = true, true, body, 5
	local pilot = A.pilot
	A.pilot = { releaseAll = function() end, apply = function() end }
	A.drive = { index = 1, steps = { st }, step = st, holding = true, retry = function() end, frame = function() return { look = V(0, 0, 1) } end,
		hold = function(_, r) held, at = r, E.tl:count() end }
	A.hold = { step = st, goal = {}, list = list, index = 1, tries = 0, looks = 1, frame = 20, count = 1 }
	local go = A.go
	A.go = function() end
	A:recover("missed the landing")
	check(held == nil, "it waits first")
	local steps = 0
	while not held and steps < 60 do M.step(1 / 60); steps = steps + 1 end
	eq(held, list[2], "then its next way")
	check(steps / 60 >= 0.09, "after " .. steps .. " frames")
	eq(E.frame, 20, "back at the frame it hung on")
	-- (all of them tried: a new look, from there)
	eq(AutoComplete.hangTries({ { steady = 0.9 }, { steady = 0.8 }, { steady = 0.7 } }), AutoComplete.HANG_TRIES, "three good ways: twice each")
	eq(AutoComplete.hangTries({ { steady = 0.9 } }), 2, "one: twice")
	eq(AutoComplete.hangTries({ { steady = 0.3 }, { steady = 0.2 } }), 2, "shaky ones: once each")
	A.hold.tries = AutoComplete.HANG_TRIES - 1
	A.hold.goal = { n = V(0, 0, -1), face = V(E.char.hrp.Position.X, 0, E.char.hrp.Position.Z) + V(0, 0, 0.4), floor = { hv = 1 } }
	local was, was2, looks = Bounce.on, Bounce.hang, 0
	local fresh = { { name = "new" } }
	Bounce.hang = function() return {} end
	Bounce.on = function() looks = looks + 1 return fresh, 1 end
	held, A.following, A.running = nil, true, true
	A:recover("missed the landing")
	for _ = 1, 40 do M.step(1 / 60) if held then break end end
	eq(looks, 1, "a new look")
	eq(held, fresh[1], "and what it found")
	eq(A.hold.tries, 0, "from the first try again")
	Bounce.on, Bounce.hang, A.go = was, was2, go
	A.hold = nil
	A:stopRun(nil)
	A.drive, A.pilot = nil, pilot
	E.modes:request("idle")
	M.steps(5)
end

finish()
