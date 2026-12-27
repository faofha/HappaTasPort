-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: the jumps worked out in one plan are kept for the next ones (world/auto/known): the
-- second plan over the same parts runs no sims, and a jump near a part that moved is worked out again (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Known = __T3("world/auto/known")
local Route = __T3("world/auto/route")
local Sim = __T3("world/trajectory/sim")
local Danger = __T3("world/auto/danger")
local folder = Instance.new("Folder")
folder.Name = "AutoKnownWorld"
folder.Parent = workspace
local Y = 200
local V = Vector3.new
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local nSims, real = 0, Sim.run
Sim.run = function(...) nSims = nSims + 1; return real(...) end
local LO, HI = V(-100, Y - 60, -100), V(100, Y + 60, 100)
local danger = Danger.new()
-- one plan as the Pathfinder makes them: a new map each time, the same memory
local function plan(known, s, g, opts, lo, hi)
	local LO, HI = lo or LO, hi or HI
	local m = Floors.Map.new({ E.char.model }, 89, function(p)
		if danger:isKiller(p) then return true end
		local c = Danger.damage(p)
		return c and c > 0 and c or false
	end)
	m:scan(LO, HI)
	m:split()
	known:look(m, LO, HI)
	local o = opts or {}
	o.known = known
	local a, b = m.byPart[s], m.byPart[g]
	local search = Route.new(m, a, Floors.nearest(a, a.c, 0), b, Floors.nearest(b, b.c, 0), body, E.trajectory:world(), o)
	nSims = 0
	search:run()
	return search, nSims
end
local function kinds(r)
	local t = {}
	for _, st in ipairs(r.steps) do t[#t + 1] = st.kind end
	return table.concat(t, ",")
end
local function row(n, gap)
	local p = {}
	for i = 0, n do p[i] = part("P" .. i, V(4, 1, 4), V(i * (4 + (gap or 6)), Y, 0)) end
	return p
end

section("the second plan: no sims, the same way")
do
	local p = row(3)
	local known = Known.new()
	local s1, n1 = plan(known, p[0], p[3])
	eq(s1.result.reached, true, "reached")
	check(n1 >= 3, "the first plan runs sims (" .. n1 .. ")")
	local s2, n2 = plan(known, p[0], p[3])
	eq(s2.result.reached, true, "reached again")
	eq(kinds(s2.result), kinds(s1.result), "the same moves")
	eq(n2, 0, "not a single sim")
	eq(s2.result.steps[1].tight, s1.result.steps[1].tight, "whether it is a tight jump is known too")
	check(s2.map ~= s1.map and s2.result.steps[1].from == s2.map.byPart[p[0]], "on the new map's floors")
	-- from the middle on, as after a miss
	local _, n3 = plan(known, p[1], p[3])
	eq(n3, 0, "part of the way too")
	-- (the search is run again after every jump it finds)
	nSims = 0
	s1:run()
	eq(nSims, 0, "nor when the same plan's search is run again")
	clear()
end

section("round a corner: the camera's turn before the landing is worked out once")
do
	local a, b, c = part("A", V(4, 1, 4), V(0, Y, 0)), part("B", V(6, 1, 6), V(11, Y, 0)), part("C", V(4, 1, 4), V(11, Y, 11))
	for _, noLock in ipairs({ true, false }) do
		-- (in shift lock the second jump is made with another key when nothing has to turn: here it has to, 45 degrees)
		local how = noLock and " (no shift lock)" or ""
		if not noLock then c:Destroy(); c = part("C", V(4, 1, 4), V(18, Y, 8)) end
		local s1 = plan(Known.new(), a, c, { noLock = noLock or nil })
		local function turns()
			local r = s1.result.steps[1]
			return r.script[#r.script].look ~= nil
		end
		eq(turns(), true, "the first jump turns to the second" .. how)
		nSims = 0
		s1:run()
		eq(nSims, 0, "the search run again: no sims" .. how)
		eq(turns(), true, "it still turns" .. how)
	end
	clear()
end

section("a part that moved into the way")
do
	local p = row(3)
	local wall = part("Wall", V(1, 12, 1), V(15, Y + 30, 40))
	local known = Known.new()
	local _, n1st = plan(known, p[0], p[3])
	wall.Position = V(15, Y + 4, 0) -- (between the 2nd and the 3rd platform)
	local s2, n2 = plan(known, p[0], p[3])
	eq(s2.result.reached, true, "still gets there")
	check(n2 > 0, "the jump there is worked out again (" .. n2 .. ")")
	local mid = s2.result.steps[2]
	check(mid.recipe ~= "near" or #mid.points > 0, "with another way")
	for _, q in ipairs(mid.points) do
		if math.abs(q.X - 15) < 0.5 and math.abs(q.Z) < 0.5 then check(false, "goes through the wall") break end
	end
	-- out again: known for good after that
	wall.Position = V(15, Y + 30, 40)
	local _, n3 = plan(known, p[0], p[3])
	check(n3 > 0, "and again when it left (" .. n3 .. ")")
	local _, n4 = plan(known, p[0], p[3])
	eq(n4, 0, "then nothing changed any more")
	-- far away: no matter
	wall.Position = V(90, Y + 30, 90)
	local _, n5 = plan(known, p[0], p[3])
	eq(n5, 0, "a part moving far away changes nothing")
	-- one that can't be touched doesn't count
	wall.CanCollide = false
	wall.Position = V(15, Y + 4, 0)
	local _, n6 = plan(known, p[0], p[3])
	eq(n6, 0, "nor one without collision")
	wall.CanCollide = true
	local s7, n7 = plan(known, p[0], p[3])
	check(n7 > 0 and s7.result.reached, "until it gets it back")
	wall:Destroy()
	local _, n8 = plan(known, p[0], p[3])
	check(n8 > 0, "a part taken away counts too")
	-- (one that moves with every plan, near the first jump: only that one is worked out each time)
	local mover = part("Mover", V(1, 1, 1), V(5, Y + 12, 6))
	plan(known, p[0], p[3])
	local least, most = math.huge, 0
	for i = 1, 12 do
		mover.Position = V(5, Y + 12, 6 + i * 0.1)
		local _, n = plan(known, p[0], p[3])
		least, most = math.min(least, n), math.max(most, n)
	end
	check(least > 0 and most < n1st, string.format("near one that keeps moving: again each time (%d - %d sims, all of it %d)", least, most, n1st))
	check(#known.moved[mover] <= 2 * Known.KEPT, "its moves don't pile up (" .. #known.moved[mover] .. " boxes)")
	mover.Position = V(5, Y + 12, 60)
	plan(known, p[0], p[3])
	mover.Position = V(5, Y + 12, 61)
	local _, n9 = plan(known, p[0], p[3])
	eq(n9, 0, "until it moves somewhere else")
	clear()
end

section("a long way in pieces: what lies outside a piece's box isn't new when the next one gets there")
do
	local p = row(6)
	local known = Known.new()
	part("Lamp", V(1, 1, 1), V(35, Y + 5, 0)) -- (past the first box, close to the jump at its end)
	local mid = V(31, Y + 60, 50)
	local _, n1 = plan(known, p[0], p[3], nil, V(-20, Y - 60, -50), mid)
	check(n1 > 0, n1 .. " sims for the first piece")
	local _, n2 = plan(known, p[2], p[3], nil, V(0, Y - 60, -50), V(100, Y + 60, 50))
	eq(n2, 0, "the jump both boxes hold is known")
	-- (but one that turned up inside a box looked at before is)
	part("New", V(1, 12, 1), V(25, Y + 4, 0))
	local _, n3 = plan(known, p[2], p[3], nil, V(0, Y - 60, -50), V(100, Y + 60, 50))
	check(n3 > 0, "a part that turned up there counts")
	clear()
end

section("a jump that can't be made is kept too")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(12, Y, 0))
	local wall = part("Wall", V(1, 40, 60), V(6, Y + 10, 0))
	local known = Known.new()
	local s1, n1 = plan(known, a, b)
	eq(s1.result.reached, false, "walled off")
	check(n1 > 0, n1 .. " sims to find out")
	local s2, n2 = plan(known, a, b)
	eq(n2, 0, "none the second time")
	eq(s2.result.reached, false, "still no way")
	eq(Route.whyText(s2.result.why), Route.whyText(s1.result.why), "for the same reason")
	wall:Destroy()
	local s3 = plan(known, a, b)
	eq(s3.result.reached, true, "without the wall there is one")
	clear()
end

section("another body, another memory")
do
	local p = row(2)
	local known = Known.new()
	plan(known, p[0], p[2])
	body.walkSpeed = 20
	local _, n2 = plan(known, p[0], p[2])
	check(n2 > 0, "a faster one works them out for itself (" .. n2 .. ")")
	body.walkSpeed = 16
	local _, n3 = plan(known, p[0], p[2])
	eq(n3, 0, "back at 16: known")
	clear()
end

section("what the sampler found or didn't")
do
	-- (a gap no plain jump covers; and a platform behind a wall)
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 8, 6), V(9, Y, 0))
	part("Wall", V(1, 60, 60), V(4.5, Y + 20, 0))
	local known = Known.new()
	local s1 = plan(known, a, b)
	local tried = 0
	for _ = 1, 4 do if s1:sample() == nil then break end tried = tried + 1 end
	local n1 = s1.sampleSims
	eq(n1, 0, "no way through the air: no sim")
	eq(tried, 1, "and only one look at it")
	local s2 = plan(known, a, b)
	eq(s2:sample(), nil, "none in the next plan")
	clear()
	-- (one it finds: a bar one stud wide right over the edge)
	local c, d = part("C", V(6, 1, 6), V(0, Y, 0)), part("D", V(6, 1, 6), V(1, Y + 6, 0))
	-- (without the move of its own such a shape has, world/auto/upin)
	local UpIn = __T3("world/auto/upin")
	local may = UpIn.may
	UpIn.may = function() return false end
	known = Known.new()
	s1 = plan(known, c, d)
	if not s1.result.reached then
		local ok
		for _ = 1, 6 do ok = s1:sample() if ok ~= false then break end end
		eq(ok, true, "found by sampling")
		s1:run(nil, true)
		eq(s1.result.reached, true, "and used")
		s2 = plan(known, c, d)
		eq(s2.result.reached, true, "the next plan has it at once")
		check(nSims < 10, "without looking for it again (" .. nSims .. " sims)")
		s2 = plan(known, c, d, { barred = function() return 1 end })
		eq(s2.result.reached, true, "also after the usual ways missed in the game")
		s2 = plan(known, c, d, { barred = function() return 2 end })
		eq(s2.result.reached, false, "not after this one did too")
	else
		check(false, "(made without sampling: the test needs another shape)")
	end
	UpIn.may = may
	clear()
end

section("clicked again: other tries, not the same ones")
do
	-- (a platform just out of reach)
	local a, b = part("A", V(4, 1, 4), V(0, Y, 0)), part("B", V(4, 8, 4), V(4 + 10.5, Y + 3.5, 0))
	local known = Known.new()
	local Sampler = __T3("world/auto/sampler")
	local seeds, real2 = {}, Sampler.search
	Sampler.search = function(step, bd, world, slice, opts) seeds[#seeds + 1] = opts.seed; return real2(step, bd, world, slice, opts) end
	local s1 = plan(known, a, b)
	eq(s1.result.reached, false, "too far")
	local n = 0
	while s1:sample() ~= nil and n < 10 do n = n + 1 end
	eq(n, 2, "two looks a plan")
	local s2 = plan(known, a, b)
	while s2:sample() ~= nil and n < 10 do n = n + 1 end
	eq(n, 4, "two more in the next one")
	eq(table.concat(seeds, " "), "7 8 9 10", "each with its own seed")
	Sampler.search = real2
	clear()
end

section("a jump that kept missing in the game isn't taken from memory")
do
	local p = row(1)
	local known = Known.new()
	local s1 = plan(known, p[0], p[1])
	eq(s1.result.reached, true, "found")
	local s2 = plan(known, p[0], p[1], { barred = function() return 1 end })
	eq(s2.result.reached, false, "left out while it is barred")
	local s3 = plan(known, p[0], p[1])
	eq(s3.result.reached, true, "and known again after that run")
	clear()
end

section("the Pathfinder keeps one memory")
do
	local p = row(2)
	local hrp, hum = E.char.hrp, E.char.hum
	hrp.CFrame = CFrame.new(0, Y + 0.5 + 3, 0)
	hum.FloorMaterial = Enum.Material.Plastic
	hrp.AssemblyLinearVelocity = V(0, 0, 0)
	local function run(x, y)
		E.auto.target = V(x, y, 0)
		nSims = 0
		E.auto:start()
		local g = 0
		while E.auto.planning and g < 2000 do M.step(1 / 60) g = g + 1 end
		local r = E.auto.route
		local n = nSims
		E.auto:stopRun(nil, true)
		E.auto:stop()
		E.modes:request("idle")
		hrp.CFrame = CFrame.new(0, Y + 0.5 + 3, 0)
		hrp.AssemblyLinearVelocity = V(0, 0, 0)
		hum.FloorMaterial = Enum.Material.Plastic
		return r, n
	end
	local r1, n1 = run(20, Y + 0.5)
	check(r1 and r1.reached and n1 > 0, "the first click works the jumps out (" .. n1 .. " sims)")
	local r2, n2 = run(20, Y + 0.5)
	check(r2 and r2.reached, "the second gets there too")
	eq(n2, 0, "with no sim at all")
	clear()
	-- (a way over a damage brick: a jump past it was looked for once and isn't there)
	part("A", V(4, 1, 4), V(0, Y, 0))
	local brick = part("Brick", V(2, 1, 4), V(7, Y + 3, 0))
	part("B", V(4, 8, 4), V(14.5, Y + 3.5, 0))
	local c = Instance.new("Configuration")
	c.Name = "DamageBrickConfiguration"
	c:SetAttribute("Type", "double")
	c.Parent = brick
	r1, n1 = run(14.5, Y + 7.5)
	check(r1 and r1.reached and #r1.steps == 3 and n1 > 10, string.format("over the brick (%d moves, %d sims)", r1 and #r1.steps or 0, n1))
	r2, n2 = run(14.5, Y + 7.5)
	check(r2 and r2.reached and #r2.steps == 3, "the second time too")
	eq(n2, 0, "with nothing looked for again")
	clear()
end

section("a platform that turned into a damage brick")
do
	local p = row(2)
	local known = Known.new()
	local s1 = plan(known, p[0], p[2])
	eq(s1.result.steps[1].to.harm, nil, "harmless")
	local c = Instance.new("Configuration")
	c.Name = "DamageBrickConfiguration"
	c:SetAttribute("Type", "kills")
	c.Parent = p[1]
	local s2 = plan(known, p[0], p[2])
	local harmed = false
	for _, st in ipairs(s2.result.steps) do if st.to.harm then harmed = true end end
	check(harmed, "its cost counts in the next plan")
	clear()
	-- (a part beside the way: what it costs to brush along it is worked out)
	p = row(1)
	local post = part("Post", V(1, 8, 1), V(5, Y + 4, 4))
	known = Known.new()
	plan(known, p[0], p[1])
	c = Instance.new("Configuration")
	c.Name = "DamageBrickConfiguration"
	c:SetAttribute("Type", "kills")
	c.Parent = post
	local _, n = plan(known, p[0], p[1])
	check(n > 0, "one beside the way: the jump is worked out again")
	clear()
end
Sim.run = real
section("Search Power: harder looks count anew, and get more of everything")
do
	local Sampler = __T3("world/auto/sampler")
	local function top(p) return p.Position + V(0, p.Size.Y / 2, 0) end
	local function map()
		local m = Floors.Map.new({ E.char.model })
		m:scan(LO, HI)
		return m
	end
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local b = part("B", V(6, 1, 6), V(16, Y, 0))
	local known = Known.new()
	local m = map()
	local fa, fb = m.byPart[a], m.byPart[b]
	known:use(body)
	known:look(m, LO, HI)
	local e = known:entry(fa, fb, true)
	e.looks, e.near, e.no = 2, 1.5, { kind = "jump" }
	known:use(body, nil, 1)
	eq(known:entry(fa, fb).looks, 2, "the same power: looked for twice")
	known:use(body, nil, 4)
	local h = known:entry(fa, fb)
	eq(h.looks, 0, "a higher one: not looked for yet")
	eq(h.near, nil, "nor how close it came")
	check(h.no ~= nil, "what the recipes said stays")
	h.looks = 1
	known:use(body, nil, 2)
	eq(known:entry(fa, fb).looks, 1, "a lower one again: the harder look counts")
	h.looks = math.huge
	known:use(body, nil, 8)
	eq(known:entry(fa, fb).looks, math.huge, "no way through the air: none with more looking either")
	-- (the limits)
	local function limits(more)
		local r = Route.new(map(), fa, top(a), fb, top(b), body, E.trajectory:world(), { more = more })
		local real, got = Sampler.search, nil
		Sampler.search = function(_, _, _, _, o) got = o return nil, 10 end
		r.at = { [fa] = top(a) }
		r:sampleMove(fa, fb, { spent = 0 })
		Sampler.search = real
		return got, r
	end
	local one, r1 = limits(nil)
	local four, r4 = limits(4)
	eq(four.tries, one.tries * 4, "four times the tries for a pair (" .. one.tries .. ")")
	eq(four.time, one.time * 4, "and the time (" .. one.time .. " s)")
	local function gaveUp(r, key, v)
		local was, asked = r[key], false
		r[key], r.order, r.result = v, { fa }, { closest = 10 }
		r.map = { near = function() asked = true return {} end }
		r:sample({ spent = 0, sliceEnd = math.huge })
		r[key] = was
		return not asked
	end
	eq(gaveUp(r1, "sampleSpent", Route.SAMPLE_TIME), true, "Normal gives up after SAMPLE_TIME")
	eq(gaveUp(r4, "sampleSpent", Route.SAMPLE_TIME), false, "four times: not yet")
	eq(gaveUp(r4, "sampleSpent", Route.SAMPLE_TIME * 4), true, "but then")
	eq(gaveUp(r1, "sampleSims", Route.SAMPLE_SIMS), true, "nor past SAMPLE_SIMS")
	eq(gaveUp(r4, "sampleSims", Route.SAMPLE_SIMS), false, "four times: further")
	-- (the search over the floors, 1.5 x TIME_LIMIT in)
	local c = part("C", V(6, 1, 6), V(0, Y, 10))
	local m2 = map()
	local function late(more)
		local s, g = m2.byPart[a], m2.byPart[c]
		local r = Route.new(m2, s, top(a), g, top(c), body, E.trajectory:world(), { more = more })
		-- (over it once the first platform is done)
		local reads = 0
		r:run(setmetatable({ sliceEnd = math.huge }, { __index = function(_, k)
			if k ~= "spent" then return nil end
			reads = reads + 1
			return reads > 1 and Route.TIME_LIMIT * 1.5 or 0
		end }))
		return r.result
	end
	local n, f = late(nil), late(4)
	check(n.timedOut and not n.reached, "Normal stops after TIME_LIMIT")
	check(f.reached and not f.timedOut, "four times: it goes on and gets there")
	clear()
end

finish()
