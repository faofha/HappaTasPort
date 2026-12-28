-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: the route search heads down the way ahead (world/auto/waymap): round a winding tower
-- instead of into its dead ends, a leg of it at a time, and the jump to look for by sampling is the one the way goes over
-- (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Known = __T3("world/auto/known")
local Route = __T3("world/auto/route")
local Way = __T3("world/auto/waymap")
local Sampler = __T3("world/auto/sampler")
local folder = Instance.new("Folder")
folder.Name = "AutoFarWorld"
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
local LO, HI = V(-150, Y - 100, -150), V(150, Y + 250, 150)
local function map()
	local m = Floors.Map.new({ E.char.model })
	m:scan(LO, HI)
	m:split()
	return m
end
local function top(p) return p.Position + V(0, p.Size.Y / 2, 0) end
-- a search from part s to part g; way: with the way ahead
local function search(s, g, withWay, opts)
	local m = map()
	local o = opts or {}
	local r = Route.new(m, m.byPart[s], top(s), m.byPart[g], top(g), body, E.trajectory:world(), o)
	if withWay then
		m:findLadders()
		r.way = Way.new(m, body, m.byPart[g], top(g), E.trajectory:world(), { known = o.known, barred = o.barred })
		r.way:solve()
	end
	return r
end
local function names(r)
	local t = {}
	for _, st in ipairs(r.result.steps) do if st.to ~= st.from then t[#t + 1] = st.to.part.Name end end
	return table.concat(t, " ")
end
-- a tower that winds round: eight platforms a turn, 3 studs up each; a post of small platforms up its middle that ends
-- short of the target: nearer to it all the way
local function tower(turns, post)
	local p, n = {}, turns * 8
	local ring = { { -14, -14 }, { 0, -14 }, { 14, -14 }, { 14, 0 }, { 14, 14 }, { 0, 14 }, { -14, 14 }, { -14, 0 } }
	for i = 0, n do
		local r = ring[i % 8 + 1]
		p[i] = part("T" .. i, V(5, 1, 5), V(r[1], Y + 3 * i, r[2]))
	end
	for i = 1, post or 0 do
		local s = i % 2 == 0 and 1 or -1
		part("Post" .. i, V(2, 1, 2), V(-3 + 3 * s, Y + 4 * i - 1, -3 - 3 * s))
	end
	return p, n
end

section("up a winding tower, past a post that leads nowhere")
do
	local p, n = tower(2, 8)
	local plain = search(p[0], p[n])
	plain:run()
	local r = search(p[0], p[n], true)
	r:run()
	eq(r.result.reached, true, "there")
	check(r.sims < plain.sims, "with fewer sims (" .. r.sims .. ", " .. plain.sims .. " without)")
	clear()
end

section("a leg of the way at a time")
do
	local p, n = tower(3)
	local r = search(p[0], p[n], true, { leg = 6 })
	r:run()
	local res = r.result
	eq(res.reached, false, "not all the way")
	eq(res.timedOut, true, "a part of it to follow")
	local first, last = r.way:left(r.start, top(p[0])), res.steps[#res.steps]
	near(res.gain, first - r.way:left(last.to, last.q), 1e-6, "what it gets nearer in seconds")
	check(res.gain >= 6, "at least the leg (" .. tostring(res.gain) .. " s)")
	local k = #res.steps - 1
	check(k >= 3 and k < n - 2, k .. " platforms of " .. n)
	eq(names(r), (function() local t = {} for i = 1, k do t[i] = "T" .. i end return table.concat(t, " ") end)(), "along the way")
	-- (the leg's own last platform ends it too, without a walk to a spot on it; the target's is reached)
	local q = search(p[0], p[4], true, { leg = 60 })
	q:run()
	eq(q.result.timedOut, true, "the leg's last platform")
	near((q.result.steps[#q.result.steps].q - q.at[q.goal]).Magnitude, 0, 1e-6, "where it lands on it")
	q = search(p[0], p[4], true)
	q:run()
	eq(q.result.reached, true, "without a leg: the target")
	clear()
end

section("how long it goes on without a way, and past the end of one")
do
	-- (a field of small platforms, the target high over its far corner)
	local first, last = nil, nil
	for i = 0, 6 do
		for k = 0, 6 do
			last = part("F" .. i .. "_" .. k, V(3, 1, 3), V(-30 + 9 * i, Y, -30 + 9 * k))
			first = first or last
		end
	end
	local g = part("Goal", V(4, 1, 4), V(30, Y + 60, 30))
	local r = search(first, g, false, { patience = true })
	r:run()
	eq(r.result.reached, false, "no way there")
	check(r.sims > Route.PATIENCE and r.sims <= Route.PATIENCE + 24, "it gives up soon, for the way ahead to be made (" .. r.sims .. " sims)")
	local w = search(first, g, true, { leg = 3, patience = true })
	w:run()
	check(#w.result.steps > 3 and w.sims < Route.PATIENCE, "a leg of it (" .. #w.result.steps .. " moves, " .. w.sims .. " sims)")
	-- (at the end of the way a little further on, and no more)
	w = search(last, g, true, { leg = 3 })
	w.goal, w.goalPos = w.start, w.startPos
	w:run()
	check(w.sims >= Route.PATIENCE and w.sims <= Route.PATIENCE + 24, "past the end of it: so many sims more (" .. w.sims .. ")")
	check(w.result.why ~= nil, "to say why")
	eq(#w.result.steps, 1, "it stays there")
	clear()
end

section("no way on: it ends where the least of the way is left")
do
	local p, n = tower(2)
	local cut = 6
	for i = 9, 12 do p[i]:Destroy() end -- (a hole in the way, and platforms nearer the target in a straight line than its edge)
	part("Near", V(5, 1, 5), V(0, Y + 3 * 7, -14))
	local r = search(p[0], p[n], true)
	r:run()
	eq(r.result.reached, false, "no way")
	local last = r.result.steps[#r.result.steps].to
	local best, bestF = math.huge, nil
	for _, f in ipairs(r.order) do
		local l = r.way:left(f, r.at[f])
		if l < best then best, bestF = l, f end
	end
	eq(last, bestF, "the platform with the least left (" .. last.part.Name .. ")")
	near(r.result.left, best, 0.5, "and says how much that is")
	clear()
end

section("why there is no way: the next move of the way ahead")
do
	-- (a tower with a wall across the gap to T3, and a tall wall by the target, the nearest thing to it in a straight line)
	local p, n = tower(1)
	part("Gate", V(20, 40, 0.5), V(14, Y + 20, -7))
	part("Side", V(1, 200, 30), V(-30, Y + 40, -14))
	local r = search(p[0], p[n], true)
	r:run()
	eq(r.result.reached, false, "no way")
	local why = r.result.why or {}
	local last = r.result.steps[#r.result.steps]
	local l = r.way:ahead(last.to, last.q, 1)[1]
	check(l ~= nil and why.b ~= nil and r.way:find(why.b) == l.b and r.way:find(why.a) == l.a, "the move from where it ends, not the one onto the wall ("
		.. tostring(Route.whyText(why)) .. ")")
	eq(why.miss ~= "nomove", true, "and how it missed")
	clear()
	-- (nothing to go on to: the nearest of the platforms that are nearer to the target, not the one nearest it)
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("Low", V(6, 1, 6), V(-20, Y - 3, 0)) -- (near, but away from it)
	part("Aside", V(6, 1, 6), V(3, Y - 1, 22)) -- (nearer to it, by two studs: no use)
	part("Next", V(6, 1, 6), V(30, Y + 2, 0))
	part("Beyond", V(6, 1, 6), V(30, Y + 25, 25))
	local g = part("Goal", V(6, 1, 6), V(60, Y + 60, 12))
	r = search(a, g, true)
	r:run()
	eq(r.result.reached, false, "nothing in reach")
	why = r.result.why
	eq(why and why.b.part.Name, "Next", "the nearest one on is named (" .. tostring(Route.whyText(why)) .. ")")
	clear()
end

section("the next jump to look for: the one the way goes over")
do
	-- A > B > C > goal; B > C has no recipe (barred here); X is as near as C, but leads nowhere
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local b = part("B", V(6, 1, 6), V(13, Y, 0))
	local c = part("C", V(6, 1, 6), V(26, Y, 0))
	local x = part("X", V(6, 1, 6), V(13, Y + 6, -15))
	local g = part("G", V(6, 1, 6), V(39, Y, 0))
	local known = Known.new()
	local real, asked = Route.sampleMove, {}
	Route.sampleMove = function(self, from, to, ...)
		asked[#asked + 1] = from.part.Name .. ">" .. to.part.Name
		self.sampled = self.sampled or {}
		self.sampled[from] = self.sampled[from] or {}
		self.sampled[from][to] = (self.sampled[from][to] or 0) + 1
		self.opts.known:entry(from, to, true).looks = (self.opts.known:entry(from, to).looks or 0) + 1
		return false
	end
	local m0 = map()
	known:use(body)
	known:look(m0, LO, HI)
	local function none(p, q)
		local k = known:entry(m0.byPart[p], m0.byPart[q], true)
		k.no = { kind = "jump", p = Floors.nearest(m0.byPart[p], top(q), 1), miss = "wall" }
	end
	none(b, c)
	none(b, x)
	none(a, x)
	local r = search(a, g, true, { known = known })
	r:run()
	eq(r.result.reached, false, "not there")
	r:sample()
	eq(asked[1], "B>C", "the jump of the way first")
	r:sample()
	r:sample()
	check(#asked >= 2, "then others (" .. table.concat(asked, " ") .. ")")
	-- (Z is nowhere near the way: never)
	part("Z", V(6, 1, 6), V(-10, Y - 40, 0))
	part("Bar", V(1, 140, 60), V(-5, Y, 0))
	none(a, x)
	r = search(a, g, true, { known = known })
	known:entry(r.map.byPart[a], r.map:floorAt(V(-10, Y - 39.5, 0), 1), true).no = { kind = "jump", p = V(-2, Y + 0.5, 0), miss = "wall" }
	r:run()
	-- (looks that don't count: the way keeps going over B > C)
	local counted = Route.sampleMove
	Route.sampleMove = function(self, from, to)
		asked[#asked + 1] = from.part.Name .. ">" .. to.part.Name
		self.sampled = self.sampled or {}
		self.sampled[from] = self.sampled[from] or {}
		self.sampled[from][to] = (self.sampled[from][to] or 0) + 1
		return false
	end
	asked = {}
	for _ = 1, 30 do if r:sample() == nil then break end end
	check(not table.concat(asked, " "):find(">Z"), "with the way going on: not onto one far from it (" .. table.concat(asked, " ") .. ")")
	Route.sampleMove = counted
	r = search(a, g, true, { known = known })
	r:run()
	asked = {}
	for _ = 1, 30 do if r:sample() == nil then break end end
	check(#asked >= 2 and #asked < 30, #asked .. " looks, then none left")
	check(not table.concat(asked, " "):find(">Z"), "not onto one far from the way (" .. table.concat(asked, " ") .. ")")
	clear()
	-- (where the way ends: only onto what is clearly nearer)
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	x = part("X", V(6, 1, 6), V(0.3, Y, 10))
	g = part("G", V(6, 1, 6), V(90, Y, 5))
	known = Known.new()
	m0 = map()
	known:use(body)
	known:look(m0, LO, HI)
	none(a, x)
	r = search(a, g, true, { known = known })
	r:run()
	eq(r.way:ends(r.map.byPart[a], top(a)), true, "it ends on A")
	asked = {}
	eq(r:sample(), nil, "nothing to look for: X is no nearer (" .. table.concat(asked, " ") .. ")")
	Route.sampleMove = real
	clear()
end

section("the squeeze to try: the one of the way too")
do
	-- (over C to the target; X is nearer to it, but leads nowhere)
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local c = part("C", V(6, 1, 6), V(0, Y, 13))
	local d = part("D", V(6, 1, 6), V(13, Y, 20))
	local x = part("X", V(6, 1, 6), V(13, Y - 9, 0))
	local g = part("G", V(6, 1, 6), V(24, Y, 13))
	local r = search(a, g, true)
	local fa, fc, fx = r.map.byPart[a], r.map.byPart[c], r.map.byPart[x]
	local asked = nil
	r.result = { closest = 60, left = r.way:left(fa, top(a)) }
	r.at, r.order = { [fa] = top(a) }, { fa }
	r.squeezables = { { a = fa, b = fx }, { a = fa, b = fc } }
	r.edge = function(_, _, b) asked = asked or b.part.Name return false end
	check((top(x) - top(g)).Magnitude < (top(c) - top(g)).Magnitude, "X is nearer in a straight line")
	r:squeeze()
	eq(asked, "C", "the one the way goes over")
	clear()
end

finish()
