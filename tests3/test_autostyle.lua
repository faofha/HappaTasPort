-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: how a route is played (world/auto/style): shift lock on all the way, the key of each move
-- and long walk that leaves the camera the least to turn, the camera on its way to the next move before the landing; plus
-- the parts that play it: the sim's locked legs, the follower's stop on an exact spot, the pitch's arc, first person
-- (headless; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Style = __T3("world/auto/style")
local Drive = __T3("world/auto/drive")
local Pilot = __T3("world/auto/pilot")
local CamPlan = __T3("world/auto/camplan")
local Force = __T3("world/trajectory/force")
local Sim = __T3("world/trajectory/sim")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoStyleWorld"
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
local G = body.ground or 3
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function plan(s, g, opts, from, goal)
	local m = Floors.Map.new({ E.char.model })
	m:scan(V(-90, Y - 40, -90), V(90, Y + 60, 90))
	local a, b = m.byPart[s], m.byPart[g]
	local r = Route.new(m, a, from or a.c, b, goal or b.c, body, E.trajectory:world(), opts)
	r:run()
	return r.result
end
local function rec(st) return st.recipes and st.recipes[st.index or 1] end
local function yaw(v) return CamPlan.yawOf(v) end

section("the key: the camera turns the least, D before the others")
do
	-- (a row of platforms along +X, no turn needed whatever the key: the start decides)
	local p = {}
	for i = 0, 3 do p[i] = part("P" .. i, V(5, 1, 5), V(i * 10, Y, 0)) end
	local function keys(look)
		local res = plan(p[0], p[3], { yaw = look and yaw(look) })
		check(res.reached and res.steps.locked, "reached, shift lock on all the way")
		local t = {}
		for _, st in ipairs(res.steps) do if rec(st) then t[#t + 1] = tostring(rec(st).key) end end
		return table.concat(t, " ")
	end
	eq(keys(nil), "1 1 1", "anywhere: D")
	eq(keys(V(0, 0, -1)), "1 1 1", "looking left of the way: D")
	eq(keys(V(1, 0, 0)), "0 0 0", "looking along it: W")
	eq(keys(V(0, 0, 1)), "-1 -1 -1", "looking right of it: A")
	clear()
end

section("round a corner: another key, no turn")
do
	local a, b, c = part("A", V(4, 1, 4), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 0)), part("C", V(4, 1, 4), V(11, Y, 11))
	local res = plan(a, c)
	local r1, r2 = rec(res.steps[1]), rec(res.steps[2])
	near(wrap(yaw(r1.look) - yaw(r2.look)), 0, 1e-6, "both moves looking the same way")
	eq(r1.key, 0, "W, then")
	eq(r2.key, 1, "D")
	clear()
end

section("a way that hardly turns goes round nothing: any key")
do
	-- (its points a half stud to the side, as past a pole; how far the way itself turns decides)
	local function keys(deg)
		local a = math.rad(deg)
		local path = { V(0, 0, 0), V(8, 0, 0), V(8 + 8 * math.cos(a), 0, 8 * math.sin(a)) }
		local r = { steered = true, look = V(1, 0, 0), dir = V(1, 0, 0), points = path, script = { { t = 0, path = path, side = 0 } } }
		local t = {}
		for _, o in ipairs(Style.options(r)) do t[#t + 1] = o.key end
		table.sort(t)
		return table.concat(t, " ")
	end
	eq(keys(10), "-1 0 1", "10 degrees: D, W or A")
	check(#keys(60) < #"-1 0 1", "60 degrees: only the side it goes round, or W (" .. keys(60) .. ")")
end

section("each move's own line with the key: a plain jump lands as with W")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 2))
	local res = plan(a, b)
	local st = res.steps[1]
	local r = rec(st)
	eq(r.held, true, "one key held")
	for _, sg in ipairs(r.script) do check(sg.lock and math.abs(sg.turn - r.key * math.pi / 2) < 1e-9, "shift lock, the camera beside the way") end
	-- (W, no shift lock)
	local w = table.clone(r)
	w.script, w.look = { { t = 0, move = r.dir, tap = true } }, nil
	local p1, p2 = Recipes.run(st, r, body, E.trajectory:world()), Recipes.run(st, w, body, E.trajectory:world())
	check(p1 and p2, "both land")
	near((p1[#p1] - p2[#p2]).Magnitude, 0, 0.05, "on the same spot")
	-- (the body faces the camera all along)
	local worst = 0
	local s0 = table.clone(body)
	s0.pos, s0.vel, s0.cf = r.p + V(0, G, 0), r.dir * 16, CFrame.lookAt(Vector3.zero, r.look)
	s0.onFloor, s0.offTime, s0.jumping, s0.airJumped, s0.state, s0.spin, s0.autoRotate = true, 0, false, false, "Running", 0, true
	s0.floorNormal, s0.camSeed = Vector3.yAxis, CamPlan.seedOf(r.p)
	local _, info = Sim.run(s0, { script = r.script }, E.trajectory:world(), { time = 0.5, every = 1 / 60,
		trace = function(_, _, _, y) worst = math.max(worst, math.abs(wrap(y - yaw(r.look)))) end })
	near(info.look:Dot(r.look), 1, 1e-6, "the body faces the camera at the end")
	near(worst, 0, 1e-6, "the camera still")
	clear()
end

section("the camera turns to the next move before the landing")
do
	local a, b, c = part("A", V(5, 1, 5), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 0)), part("C", V(5, 1, 5), V(19, Y, 8))
	local res = plan(a, c)
	local st, nx = res.steps[1], res.steps[2]
	local last = st.script[#st.script]
	check(last.look ~= nil, "a last part that looks on")
	near(last.look:Dot(rec(nx).look), 1, 1e-4, "to where the next move looks")
	local T = st.time
	near(T - last.t, Style.EARLY[1], 0.05, "so many seconds before it lands")
	check(Recipes.run(st, rec(st), body, E.trajectory:world()) ~= nil, "it still lands")
	eq(rec(res.steps[#res.steps - 1]) and rec(res.steps[#res.steps - 1]).script[#rec(res.steps[#res.steps - 1]).script].look, nil, "the last move has none to look at")
	clear()
end

section("a game without shift lock: played as before")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 2))
	local res = plan(a, b, { noLock = true })
	eq(res.steps.locked, nil, "no shift lock")
	eq(rec(res.steps[1]).held, nil, "no held key")
	for _, sg in ipairs(rec(res.steps[1]).script) do eq(sg.lock, nil, "no leg in shift lock") end
	clear()
end

section("a long walk has a key of its own")
do
	local a = part("A", V(60, 1, 6), V(0, Y, 0))
	local res = plan(a, a, nil, V(-25, Y + 0.5, 0), V(25, Y + 0.5, 0))
	eq(res.steps[1].walkTurn, math.pi / 2, "D along it")
	res = plan(a, a, { yaw = yaw(V(1, 0, 0)) }, V(-25, Y + 0.5, 0), V(25, Y + 0.5, 0))
	eq(res.steps[1].walkTurn, 0, "looking along it: W")
	res = plan(a, a, nil, V(-2, Y + 0.5, 0), V(2, Y + 0.5, 0))
	eq(res.steps[1].walkTurn, nil, "a short one: made looking at what comes next")
	clear()
end

section("a jump past a damage wall isn't played along it")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 0))
	local st = plan(a, b, { noLock = true }).steps[1]
	local real = Recipes.run
	-- (every key but W brushes along one)
	Recipes.run = function(step, r, ...)
		local pts, over, info = real(step, r, ...)
		if pts and r.key and r.key ~= 0 then pts.graze = b end
		return pts, over, info
	end
	local steps = { st }
	Style.route(steps, body, E.trajectory:world(), nil, nil)
	Recipes.run = real
	eq(rec(steps[1]).key, 0, "W then")
	clear()
end

section("stopping on an exact spot: let go where it glides there")
do
	local floor = part("A", V(40, 1, 40), V(0, Y, 0))
	local d = Drive.new({ { kind = "walk", q = V(10, Y + 0.5, 0), p = V(0, Y + 0.5, 0) } }, body)
	-- (a body as Roblox moves one: the keys arrive `lag` frames late, 62.5 % of the gap a step, CAP_FLOOR at most)
	for _, fps in ipairs({ 30, 60, 165, 240 }) do
		for _, lag in ipairs({ 1, 2 }) do
			for _, start in ipairs({ 0.4, 2.13, 4.6 }) do
				d.tapWait = 0
				local x, v, t, q = 0, 0, 0, {}
				for _ = 1, lag do q[#q + 1] = false end
				local acc = 0
				while t < 2 do
					local left = start - x
					local held = math.abs(left) > 0.02 and d:holdsTo({ vel = V(left >= 0 and v or -v, 0, 0), lag = lag }, V(math.abs(left), 0, 0), 1 / fps)
					q[#q + 1] = held and (left >= 0 and 1 or -1) or false
					local k = table.remove(q, 1)
					acc = acc + 240 / fps
					while acc >= 1 do
						acc = acc - 1
						local want = k and k * 16 or 0
						v = v + math.clamp((want - v) * 0.625, -Force.CAP_FLOOR / 240, Force.CAP_FLOOR / 240)
						x = x + v / 240
					end
					t = t + 1 / fps
				end
				check(math.abs(start - x) <= (fps >= 60 and 0.2 or 0.45), fps .. " FPS, " .. lag .. " frames late, " .. start .. " studs: stops " .. string.format("%.2f", x - start) .. " off")
			end
		end
	end
	clear()
end

section("the pitch: a hand's arc")
do
	local off = 0
	for _ = 1, 90 do off = CamPlan.arc(off, math.rad(1)) end
	check(off < 0 and math.deg(off) > -90 * 0.057 and math.deg(off) < -2, "90 degrees right: a little down (" .. math.deg(off) .. ")")
	local was = off
	eq(CamPlan.arc(off, 0), off, "a still camera: no change")
	for _ = 1, 90 do off = CamPlan.arc(off, -math.rad(1)) end
	check(math.abs(math.deg(off)) < math.abs(math.deg(was)), "and back again (" .. math.deg(off) .. ")")
	for _ = 1, 3600 do off = CamPlan.arc(off, math.rad(1)) end
	check(math.deg(off) > -8, "never far, however long it turns one way (" .. math.deg(off) .. ")")
end

section("first person: the body faces the camera too, no shift lock switched")
do
	local p = Pilot.new(E)
	local cs = E.cs
	local own = rawget(cs, "isFirstPerson")
	local first = true
	cs.isFirstPerson = function() return first end
	eq(p:firstPerson(), true, "in first person")
	M.mouseIcon = ""
	local n = #M.inputLog
	p:apply({ shiftLock = true }, 1 / 60)
	eq(p.held.LeftShift, nil, "LeftShift isn't pressed")
	first = false
	eq(p:firstPerson(), false, "third person")
	p:apply({ shiftLock = true }, 1 / 60)
	eq(p.held.LeftShift, true, "there it is")
	p:releaseAll()
	cs.isFirstPerson = own
end

section("a way to the takeoff with room for the body as it faces there")
do
	-- (a platform with a wall along it that leaves 1.3 studs: side on the body fits, square on it doesn't)
	local a = part("A", V(14, 1, 6), V(0, Y, 0))
	part("Wall", V(4, 8, 4.2), V(0, Y + 4.5, 0.9))
	local w = E.trajectory:world()
	local fa = Floors.of(a, 89)
	local from, to = V(-5, Y + 0.5, -2.1), V(5, Y + 0.5, -2.1)
	eq(Route.lead(w, body, fa, from, to, V(0, 0, 1)), false, "facing the wall: straight along it")
	check(Route.clearWalk(w, body, from, to, nil, nil, nil, V(0, 0, 1)), "clear that way")
	check(not Route.clearWalk(w, body, from, to, nil, nil, nil, V(1, 0, 0)), "not facing along it")
	clear()
end

finish()
