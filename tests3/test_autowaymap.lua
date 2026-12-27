-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: the way ahead (world/auto/waymap): fixed standing spots on every platform, the platforms
-- chained from the target back, and how long it still is from each of them; round a winding tower, round a jump that
-- can't be made, over a truss nobody can stand on, to a target whose platform isn't loaded (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Known = __T3("world/auto/known")
local Sampler = __T3("world/auto/sampler")
local Way = __T3("world/auto/waymap")
local folder = Instance.new("Folder")
folder.Name = "AutoWayWorld"
folder.Parent = workspace
local Y = 200
local V = Vector3.new
local function part(name, size, pos, class)
	local p = Instance.new(class or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local LO, HI = V(-150, Y - 100, -150), V(150, Y + 200, 150)
local function map()
	local m = Floors.Map.new({ E.char.model })
	m:scan(LO, HI)
	m:split()
	m:findLadders()
	return m
end
local function top(p) return p.Position + V(0, p.Size.Y / 2, 0) end
local function way(m, goal, opts, target)
	local w = Way.new(m, body, goal and m.byPart[goal] or nil, target or top(goal), E.trajectory:world(), opts)
	w:solve()
	return w
end
local function names(list)
	local t = {}
	for _, l in ipairs(list) do t[#t + 1] = l.b.part.Name end
	return table.concat(t, " ")
end
-- the chain from the middle of part p
local function chain(w, p)
	local list, there = w:ahead(w.map.byPart[p], top(p))
	return names(list), there, list
end

section("a tower's falls onto a platform don't crowd out the way up to it (3.5)")
do
	-- (40 platforms over it, each a quick fall, and one below it: a jump)
	local b = part("B", V(16, 1, 2), V(0, Y, 0))
	local a = part("Below", V(3, 1, 3), V(0, Y - 6, 9.5))
	for i = 1, 45 do part("Over" .. i, V(1, 1, 1), V(-12 + 24 * i / 45, Y + 20, (i % 3) * 2 + 3)) end
	local m = map()
	local w = way(m, b)
	local from, deep = false, 0
	for _, l in ipairs(w:into(m.byPart[b])) do
		if l.a.part == a then from = true end
		if l.a.y > Y + 15 then deep = deep + 1 end
	end
	check(from, "the jump up from below is kept")
	eq(deep, 2 * Way.FALLS, "of the falls the quickest few, and the least deep few")
	eq(chain(w, a), "B", "and it is the way")
	clear()
end

section("a lamp of little parts over a platform doesn't crowd out the jump down onto it (3.5)")
do
	-- (40 little parts high over it, each a quicker fall than the jump from the platform 10 studs over it)
	local b = part("B", V(16, 1, 2), V(0, Y, 0))
	local a = part("Before", V(3, 1, 3), V(0, Y + 10, 12))
	for i = 1, 40 do part("Lamp" .. i, V(1, 1, 1), V(-10 + 20 * i / 40, Y + 22, (i % 3) + 1)) end
	local m = map()
	local w = way(m, b)
	local from = false
	for _, l in ipairs(w:into(m.byPart[b])) do if l.a.part == a then from = true end end
	check(from, "the jump down onto it is kept")
	clear()
end

section("the standing spots of a platform")
do
	local a = part("A", V(10, 1, 6), V(0, Y, 0))
	local s = Way.spots(Floors.of(a))
	eq(#s, 9, "the middle, four corners and the middles of the four edges")
	near((s[1] - top(a)).Magnitude, 0, 1e-6, "the middle first")
	local corner = 0
	for _, p in ipairs(s) do
		if math.abs(math.abs(p.X) - 4) < 1e-6 and math.abs(math.abs(p.Z) - 2) < 1e-6 then corner = corner + 1 end
		near(p.Y, Y + 0.5, 1e-6, "on its top")
	end
	eq(corner, 4, "the corners a stud inside")
	eq(#Way.spots(Floors.of(part("Tiny", V(1, 1, 1), V(20, Y, 0)))), 1, "a tiny one: its middle")
	local long = Way.spots(Floors.of(part("Long", V(60, 1, 4), V(0, Y + 20, 0))))
	local xs = {}
	for _, p in ipairs(long) do if p.Z > 0.5 then xs[#xs + 1] = p.X end end
	table.sort(xs)
	local worst = 0
	for i = 2, #xs do worst = math.max(worst, xs[i] - xs[i - 1]) end
	check(#xs >= 5 and worst <= Way.EVERY + 1e-6, "more of them along a long edge (" .. #xs .. ", at most " .. worst .. " apart)")
	-- (along the edges, not all over a big one)
	local big = Way.spots(Floors.of(part("Big", V(60, 1, 60), V(0, Y + 40, 0))))
	for i = 2, #big do
		check(math.abs(math.abs(big[i].X) - 29) < 1e-6 or math.abs(math.abs(big[i].Z) - 29) < 1e-6, "a spot at an edge")
	end
	local round = part("Round", V(1, 8, 8), V(0, Y + 60, 0))
	round.Shape = Enum.PartType.Cylinder
	round.CFrame = CFrame.new(0, Y + 60, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local rs = Way.spots(Floors.of(round))
	eq(#rs, 9, "a round one: the middle and eight round it")
	near((rs[6] - rs[2]).Magnitude, 6, 1e-6, "across from each other, a stud inside")
	clear()
end

-- a tower that winds round: eight platforms a turn, 3 studs up each, the target on the last, right over the start
local function tower(turns)
	local p, n = {}, 0
	local ring = { { -14, -14 }, { 0, -14 }, { 14, -14 }, { 14, 0 }, { 14, 14 }, { 0, 14 }, { -14, 14 }, { -14, 0 } }
	for i = 0, turns * 8 do
		local r = ring[i % 8 + 1]
		p[i] = part("T" .. i, V(5, 1, 5), V(r[1], Y + 3 * i, r[2]))
		n = i
	end
	return p, n
end

section("a tower that winds round")
do
	local p, n = tower(2)
	local w = way(map(), p[n])
	local got, there = chain(w, p[0])
	local want = {}
	for i = 1, n do want[i] = "T" .. i end
	eq(got, table.concat(want, " "), "platform by platform, all the way round")
	eq(there, true, "up to the target")
	local last, down = math.huge, true
	for i = 0, n do
		local l = w:left(w.map.byPart[p[i]], top(p[i]))
		if l >= last then down = false end
		last = l
	end
	check(down, "each platform of it is less time from the target than the one before")
	near(w:left(w.map.byPart[p[n]], top(p[n]) + V(1.6, 0, 0)), 0.1, 1e-6, "on the target's platform: the walk to the spot")
	local aside = way(w.map, p[n], nil, top(p[n]) + V(0.7, 0, 0.4))
	near(aside:left(w.map.byPart[p[n]], top(p[n]) + V(0.7, 0, -0.6)), 1 / 16, 1e-6, "straight there, not over a spot")
	-- (half way round the straight line to the target grows)
	local function far(i) return (top(p[i]) - top(p[n])).Magnitude end
	check(far(4) > far(8) and w:left(w.map.byPart[p[3]], top(p[3])) > w:left(w.map.byPart[p[4]], top(p[4])), "whatever the straight line says")
	eq(w:ahead(w.map.byPart[p[0]], top(p[0]), 3)[4], nil, "only so many of them when asked")
	clear()
end

section("a jump that can't be made: another way")
do
	-- two ways from A to B: over C (short), over D and E (longer)
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local c = part("C", V(4, 1, 4), V(12, Y, 0))
	local b = part("B", V(6, 1, 6), V(24, Y, 0))
	local d = part("D", V(4, 1, 4), V(3, Y, 13))
	local e = part("E", V(4, 1, 4), V(15, Y, 13))
	local m = map()
	eq((chain(way(m, b), a)), "C B", "the short way")
	local known = Known.new()
	known:use(body)
	known:look(m, LO, HI)
	local function cut(x, y, looks) known:entry(m.byPart[x], m.byPart[y], true).looks = looks or math.huge end
	cut(c, d)
	cut(c, e)
	cut(a, d)
	local free = way(m, b, { known = known }):left(m.byPart[c], top(c))
	local k = known:entry(m.byPart[c], m.byPart[b], true)
	k.no = { kind = "jump", p = top(c) }
	local w = way(m, b, { known = known })
	eq((chain(w, a)), "C B", "no recipe made it, no other way: it may still be looked for")
	near(w:left(m.byPart[c], top(c)) - free, Way.DOUBT.no, 1e-6, "which takes longer")
	cut(a, d, 0)
	w:solve()
	eq((chain(w, a)), "D E B", "one plain jump more is quicker than looking for one")
	k.looks, k.near = 1, 6
	w:solve()
	eq((chain(w, c)), "A D E B", "looked for in vain: back and round")
	k.looks = math.huge
	w:solve()
	eq((chain(w, c)), "A D E B", "no way through the air at all: the same")
	-- (without another way: looked for again, each time it counts more, until a straight line is as good)
	cut(a, d)
	k.looks = 1
	w:solve()
	eq((chain(w, a)), "C B", "nothing else left: again")
	local once = w:left(m.byPart[c], top(c))
	k.near = 2
	w:solve()
	near(once - w:left(m.byPart[c], top(c)), 4 * Way.DOUBT.near, 1e-6, "less when the closest try only just missed")
	k.looks = 2
	w:solve()
	check(w:left(m.byPart[c], top(c)) > once + 40, "a second time in vain counts much more")
	k.looks = 6
	w:solve()
	eq((chain(w, a)), "C", "too often: the way ends there")
	eq(w:ends(m.byPart[c], top(c)), true, "and says so")
	eq(w:ends(m.byPart[a], top(a)), false, "it goes on from A")
	eq(w:ends(m.byPart[b], top(b)), false, "the target's platform is no end short of it")
	cut(a, d, 0)
	-- a jump that lands counts what it takes
	k.looks, k.no, k.near, k.step = 3, nil, nil, { time = 0.6 }
	w:solve()
	eq((chain(w, a)), "C B", "one that is known to land")
	-- (which can't be used from where one comes)
	for _, l in ipairs(w:into(m.byPart[b])) do if l.a.part == c then w:none(l) end end
	w:solve()
	eq((chain(w, a)), "D E B", "known to land, but of no use here: round it")
	k.looks = 0
	-- missed in the game
	local level = 0
	k.step = nil
	w = way(m, b, { known = known, barred = function(x, y) return x.part == c and y.part == b and level or 0 end })
	eq((chain(w, a)), "C B", "nothing barred")
	level = 2
	w:solve()
	eq((chain(w, a)), "D E B", "missed in the game every way: round it")
	clear()
end

section("a platform that isn't in the way's reach, and a wall in the way")
do
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local b = part("B", V(6, 1, 6), V(16, Y, 0))
	local far = part("Far", V(6, 1, 6), V(60, Y, 0))
	local m = map()
	local got, there = chain(way(m, far), a)
	eq(got, "B", "no chain there: to the platform nearest the target")
	eq(there, false, "and it says that it isn't there")
	local w = way(m, nil, nil, V(60, Y + 40, 0))
	eq((chain(w, a)), "B", "the target's platform isn't loaded: towards it")
	near(w:left(m.byPart[b], top(b)) / (Way.FLY / 16), (top(b) - V(60, Y + 40, 0)).Magnitude, 3, "the rest in a straight line, many times over")
	-- a wall right across between A and B
	local free = way(m, b):left(m.byPart[a], top(a))
	part("Wall", V(1, 30, 30), V(8, Y + 5, 0))
	check(way(map(), b):left(Floors.of(a), top(a)) >= free + Way.DOUBT.blocked - 1e-6, "a wall in the way counts longer")
	clear()
end

section("does it get one nearer")
do
	local a = part("A", V(20, 1, 6), V(0, Y, 0))
	local b = part("B", V(20, 1, 6), V(26, Y, 0))
	local far = part("Far", V(6, 1, 6), V(90, Y, 0))
	local m = map()
	local fa, fb = m.byPart[a], m.byPart[b]
	local on = way(m, b)
	eq(on:nearer(fa, top(a), fa, top(a) + V(2, 0, 0)), false, "two studs along the way: not worth a plan")
	eq(on:nearer(fa, top(a), fa, top(a) + V(8, 0, 0)), true, "eight: yes")
	eq(on:nearer(fa, top(a), fa, top(a) - V(8, 0, 0)), false, "the other way: no")
	-- (it ends on B: every stud toward the target counts FLY times there, so by the straight line)
	local w = way(m, far)
	eq(w:nearer(fa, top(a), fb, top(b)), true, "to the platform it ends on")
	eq(w:nearer(fb, top(b), fb, top(b) + V(3, 0, 0)), false, "three studs nearer on that one: no")
	eq(w:nearer(fb, top(b), fb, top(b) + V(7, 0, 0)), true, "seven: yes")
	clear()
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	local c = part("C", V(6, 1, 6), V(2, Y, 12))
	m = map()
	w = way(m, nil, nil, V(90, Y, 6))
	eq((chain(w, a)), "C", "it leads to one a little nearer")
	eq(w:nearer(m.byPart[a], top(a), m.byPart[c], top(c)), false, "only two studs: not worth going there")
	clear()
end

section("what a move of the way may be")
do
	-- (a wallhop up a wall higher than a jump; higher than a wallhop: none)
	local a = part("A", V(10, 1, 10), V(0, Y, 0))
	local b = part("B", V(10, 10, 10), V(10, Y + 5.5, 0))
	check(10 > Sampler.lift(Floors.of(b), body), "ten studs up onto a thick part is no jump")
	eq((chain(way(map(), b), a)), "B", "up a wall by a wallhop")
	b.Size, b.Position = V(10, 30, 10), V(10, Y + 15.5, 0)
	eq(select(2, chain(way(map(), b), a)), false, "thirty up: no")
	clear()
	-- (up a tall truss one can stand on, from its foot)
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	local t = part("Truss", V(2, 34, 2), V(6, Y + 17.5, 0), "TrussPart")
	b = part("B", V(6, 1, 6), V(14, Y + 34, 0))
	eq((chain(way(map(), b), a)), "Truss B", "up a truss from its foot")
	-- (its foot out of a jump's reach: none)
	t.Size, t.Position = V(2, 20, 2), V(6, Y + 24.5, 0)
	eq(select(2, chain(way(map(), b), a)), false, "its foot fourteen studs up: no")
	part("Cap", V(3, 2, 3), V(6, Y + 35.5, 0))
	eq(select(2, chain(way(map(), b), a)), false, "nor onto the side of one nobody can stand on")
	clear()
	-- (rungs on a wall)
	a = part("A", V(10, 1, 10), V(0, Y, 0))
	b = part("Wall", V(10, 30, 2), V(0, Y + 15.5, -6))
	for i = 1, 14 do part("Rung" .. i, V(2, 0.4, 0.6), V(0, Y + 0.5 + 2 * i, -4.7)) end
	eq((chain(way(map(), b), a)):match("%S+$"), "Wall", "up a ladder of plain parts from its foot")
	clear()
	-- (off the side of a truss: no farther than a jump)
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("Truss", V(2, 16, 2), V(9, Y + 8.5, 0), "TrussPart")
	part("Cap", V(5, 5, 5), V(9, Y + 16, 0))
	b = part("B", V(6, 1, 6), V(40, Y + 9, 0))
	eq(select(2, chain(way(map(), b), a)), false, "thirty studs from its side: no")
	clear()
	-- (the target's platform has a lid: the user knows)
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	b = part("B", V(6, 1, 6), V(12, Y, 0))
	part("Lid", V(8, 20, 8), V(12, Y + 12, 0))
	eq((chain(way(map(), b), a)), "B", "onto the target's platform whatever is over it")
	clear()
end

section("a thin bar where a thick part would be too high (Tower of True Skill's second jump)")
do
	-- (4x1x4, and 10.2 over it a bar one stud thick, five studs off: a body gets onto a thin one from under its top)
	local a = part("A", V(4, 1, 4), V(0, Y, 0))
	local b = part("Bar", V(6, 1, 1), V(0, Y + 10.2, -7.5))
	eq((chain(way(map(), b), a)), "Bar", "10.2 up onto a bar one stud thick")
	eq(Sampler.worth(Floors.of(a), Floors.of(b), body), true, "as the search for a jump says")
	b.Position = V(0, Y + 11.4, -7.5)
	eq(select(2, chain(way(map(), b), a)), false, "11.4 up: no")
	b.Size, b.Position = V(6, 4, 1), V(0, Y + 8.7, -7.5)
	eq(select(2, chain(way(map(), b), a)), false, "10.2 up onto a thick one: no")
	-- (off the side of a truss nobody can stand on)
	clear()
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("Truss", V(2, 8, 2), V(6, Y + 4.5, 0), "TrussPart")
	part("Cap", V(5, 5, 5), V(6, Y + 11, 0))
	b = part("Bar", V(1, 1, 6), V(14, Y + 13.5, 0))
	local function offTruss()
		local w = way(map(), b)
		for _, l in ipairs(w:into(w.map.byPart[b])) do if l.a.part.Name == "Truss" then return true end end
		return false
	end
	eq(offTruss(), true, "off a truss's side onto a bar 10.5 over a climber's feet")
	b.Size, b.Position = V(1, 4, 6), V(14, Y + 12, 0)
	eq(offTruss(), false, "onto a thick part there: no")
	clear()
end

section("a platform with more ways onto it than are kept")
do
	-- (the way over C, the last of them in the map; the others are farther off)
	local b = part("B", V(4, 1, 4), V(0, Y, 0))
	for i = 1, Way.LINKS + 6 do
		local r = i * math.pi / 2 / (Way.LINKS + 7)
		part("Decoy" .. i, V(0.3, 1, 0.3), V(-12.5 * math.cos(r), Y, -12.5 * math.sin(r)))
	end
	local a = part("A", V(4, 1, 4), V(0, Y, 20))
	local c = part("C", V(4, 1, 4), V(0, Y, 10))
	local m = map()
	local w = way(m, b)
	eq(#w:into(m.byPart[b]), Way.LINKS, "so many of them")
	eq((chain(w, a)), "C B", "the quickest are kept")
	clear()
end

section("a jump off the middle of a big platform")
do
	local g = part("Ground", V(200, 1, 200), V(0, Y, 0))
	local b = part("B", V(4, 1, 4), V(40, Y + 5, 37))
	local m = map()
	local w = way(m, b)
	local f, at = m.byPart[g], V(37, Y + 0.5, 37)
	check(w:left(f, at) < 3, "beside it: soon there (" .. tostring(w:left(f, at)) .. " s), not back to a spot of the edge first")
	clear()
end

section("a truss nobody can stand on")
do
	-- the truss's top is inside a block; from its side one gets to B, 12 studs up
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local t = part("Truss", V(2, 16, 2), V(9, Y + 8.5, 0), "TrussPart")
	part("Cap", V(5, 5, 5), V(9, Y + 16, 0))
	local b = part("B", V(6, 1, 6), V(18, Y + 9, 0))
	local m = map()
	local got, there = chain(way(m, b), a)
	eq(got, "Truss B", "up its side and off it")
	eq(there, true, "there")
	-- (without the block over it: stood on)
	for _, x in ipairs(folder:GetChildren()) do if x.Name == "Cap" then x:Destroy() end end
	m = map()
	eq((chain(way(m, b), a)), "Truss B", "an open one: over its top")
	clear()
	-- (one hung on goes nowhere near a platform much higher than its top)
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("Truss", V(2, 8, 2), V(9, Y + 4.5, 0), "TrussPart")
	part("Cap", V(5, 5, 5), V(9, Y + 8, 0))
	b = part("B", V(6, 1, 6), V(18, Y + 22, 0))
	eq(select(2, chain(way(map(), b), a)), false, "too high from its side")
	clear()
end

section("no room to stand")
do
	local a = part("A", V(4, 1, 4), V(0, Y, 0))
	local c = part("C", V(4, 1, 4), V(10, Y, 0))
	part("Lid", V(6, 1, 6), V(10, Y + 2.5, 0))
	local d = part("D", V(4, 1, 4), V(6, Y, 9))
	local b = part("B", V(4, 1, 4), V(17, Y, 0))
	local got = chain(way(map(), b), a)
	check(not got:find("C"), "not over a platform with a lid on it (" .. got .. ")")
	clear()
end

section("a damage brick on the way")
do
	local a = part("A", V(4, 1, 4), V(0, Y, 0))
	local c = part("C", V(4, 1, 4), V(10, Y, 0))
	local d = part("D", V(4, 1, 4), V(5, Y, 9))
	local e = part("E", V(4, 1, 4), V(15, Y, 9))
	local b = part("B", V(4, 1, 4), V(20, Y, 0))
	local m = map()
	eq((chain(way(m, b), a)), "C B", "harmless: straight on")
	m.byPart[c].harm = 20
	eq((chain(way(m, b), a)), "D E B", "it hurts: round it")
	clear()
end

section("another plan's map")
do
	local p, n = tower(1)
	local w = way(map(), p[n])
	local m2 = map()
	local f = m2.byPart[p[3]]
	check(f ~= w.map.byPart[p[3]], "another floor of the same part")
	eq(w:find(f), w.map.byPart[p[3]], "found by its part")
	near(w:left(f, top(p[3])), w:left(w.map.byPart[p[3]], top(p[3])), 1e-9, "the same time left")
	eq(names((w:ahead(f, top(p[3]), 2))), "T4 T5", "and the same way on")
	local x = part("New", V(4, 1, 4), V(80, Y, 0))
	near(w:left(map().byPart[x], top(x)), Way.FLY * (top(x) - top(p[n])).Magnitude / 16, 1e-6, "one it doesn't know: in a straight line")
	-- a platform split by a wall: the piece nearest
	clear()
	local s = part("Split", V(20, 1, 4), V(0, Y, 0))
	part("Across", V(1, 12, 6), V(0, Y + 6, 0))
	local b = part("B", V(4, 1, 4), V(18, Y, 0))
	w = way(map(), b)
	m2 = map()
	local left, right = m2:pieceAt(m2.byPart[s], V(-8, Y, 0)), m2:pieceAt(m2.byPart[s], V(8, Y, 0))
	check(left ~= right, "two platforms")
	check(w:left(left, left.c) > w:left(right, right.c) + 1, "each its own time")
	clear()
end

section("the next leg")
do
	local p, n = tower(3)
	local w = way(map(), p[n])
	local f, at = w.map.byPart[p[0]], top(p[0])
	local leg = w:leg(f, at, 6, 200)
	eq(leg.last, false, "not up to the target")
	check(leg.gain <= 6 + 1e-6 and leg.gain > 4.5, "about six seconds of it (" .. string.format("%.2f", leg.gain) .. ")")
	near(w:left(f, at) - w:left(leg.floor, leg.at), leg.gain, 1e-6, "the seconds it covers")
	local k = tonumber(leg.floor.part.Name:sub(2))
	for i = 0, k do
		local q = p[i].Position
		check(q.X > leg.lo.X + 40 and q.X < leg.hi.X - 40 and q.Z > leg.lo.Z + 40 and q.Z < leg.hi.Z - 40 and q.Y > leg.lo.Y + 40 and q.Y < leg.hi.Y - 40,
			"T" .. i .. " well inside its box")
	end
	check(leg.hi.Y < p[n].Position.Y + 60 or k > n - 4, "not the whole tower's")
	eq(w:leg(f, at, 1e9, 1e9).last, true, "without a limit up to the target")
	local far = w:leg(f, at, 1e9, 30)
	check((far.at - at).Magnitude <= 30, "no farther than told")
	eq(w:leg(f, at, 1e-3, 1e-3).floor.part.Name, "T1", "one platform at least")
	local own = w:leg(w.map.byPart[p[n]], top(p[n]) + V(2, 0, 0), 6, 200)
	eq(own.last, true, "on the target's platform already")
	eq(own.floor, w.goal, "that one")
	-- (over a truss nobody can stand on: not to it)
	clear()
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("Truss", V(2, 16, 2), V(9, Y + 8.5, 0), "TrussPart")
	part("Cap", V(5, 5, 5), V(9, Y + 16, 0))
	local b = part("B", V(6, 1, 6), V(18, Y + 9, 0))
	w = way(map(), b)
	eq(w:leg(w.map.byPart[a], top(a), 0.5, 200).floor.part.Name, "B", "a leg never ends hanging on a truss")
	-- (nothing leads on)
	clear()
	a = part("A", V(6, 1, 6), V(0, Y, 0))
	w = way(map(), nil, nil, V(200, Y, 0))
	leg = w:leg(w.map.byPart[a], top(a), 6, 200)
	eq(leg.floor, nil, "no platform to go to")
	check(leg.lo.X < -50 and leg.hi.X > 50, "a box round here")
	clear()
end

section("the whole way to a far target")
do
	local p = {}
	for i = 0, 40 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y + 2 * i, 0)) end
	local w = Way.far(Floors.Map.new({ E.char.model }), body, top(p[0]) + V(0, 3, 0), top(p[40]) + V(1, 0, 1), E.trajectory:world())
	w:solve()
	eq(w.goal, w.map.byPart[p[40]], "the target's platform")
	eq(#w.map.floors, 41, "every platform")
	local list, there = w:ahead(w.map.byPart[p[0]], top(p[0]))
	eq(there, true, "a chain up to it")
	-- (a target on a wall beside a platform; one nothing is near of)
	eq(Way.far(Floors.Map.new({ E.char.model }), body, top(p[0]), top(p[20]) + V(0, 2, 6), E.trajectory:world()).goal.part, p[20], "a spot beside a platform: that one")
	eq(Way.far(Floors.Map.new({ E.char.model }), body, top(p[0]), top(p[20]) + V(0, 90, 0), E.trajectory:world()).goal, nil, "a spot far from any: none")
	-- (a cap on how much it takes in: what is near the start first)
	local most = Floors.Map.MOST
	Floors.Map.MOST = 20
	for i = 41, 120 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y + 2 * i, 0)) end
	w = Way.far(Floors.Map.new({ E.char.model }), body, top(p[0]), top(p[120]), E.trajectory:world())
	Floors.Map.MOST = most
	check(#w.map.floors >= 20 and #w.map.floors < 60 and w.map.byPart[p[0]] and w.map.byPart[p[10]], "capped: those round the start (" .. #w.map.floors .. ")")
	-- (parts of the target's platform come in later)
	clear()
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	w = Way.far(Floors.Map.new({ E.char.model }), body, top(a), V(12, Y + 0.5, 0), E.trajectory:world())
	eq(w.goal and w.goal.part, a, "the nearest one so far")
	local b = part("B", V(6, 1, 6), V(12, Y, 0))
	eq(w:grow(LO, HI), true, "it came in")
	eq(w.goal and w.goal.part, b, "the target's platform now")
	clear()
end

section("parts that came in later")
do
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	local b = part("B", V(6, 1, 6), V(40, Y, 0))
	local w = way(map(), b)
	eq(select(2, chain(w, a)), false, "no way yet")
	eq(w:grow(LO, HI), false, "nothing new")
	part("C", V(6, 1, 6), V(13, Y, 0))
	part("D", V(6, 1, 6), V(27, Y, 0))
	eq(w:grow(LO, HI), true, "two new platforms")
	w:solve()
	eq((chain(w, a)), "C D B", "over them")
	-- a ladder among them is found, those of before aren't listed twice
	for i = 0, 6 do part("Rung" .. i, V(4, 1, 1), V(45, Y + 2 + 2 * i, 0)) end
	local up = part("Up", V(6, 1, 6), V(49, Y + 14, 0))
	eq(w:grow(LO, HI), true, "and a ladder")
	w:solve()
	local f = w.map.byPart[up]
	eq(#(f.ladders or {}), 1, "leads up to the platform beside it")
	part("Z", V(4, 1, 4), V(-40, Y, 0))
	w:grow(LO, HI)
	w:solve()
	eq(#(w.map.byPart[up].ladders or {}), 1, "still once")
	clear()
end

section("spread over frames")
do
	local p, n = tower(2)
	local m = map()
	local w = Way.new(m, body, m.byPart[p[n]], top(p[n]), E.trajectory:world())
	local slice = { sliceEnd = -1, spent = 0 }
	local co = coroutine.create(function() w:solve(slice) end)
	local rounds = 0
	while coroutine.status(co) ~= "dead" and rounds < 1e5 do
		local ok, err = coroutine.resume(co)
		if not ok then check(false, tostring(err)) break end
		rounds = rounds + 1
	end
	check(rounds > 20, "gives the frame back (" .. rounds .. " times)")
	eq((chain(w, p[n - 2])), "T" .. (n - 1) .. " T" .. n, "the same way")
	clear()
end

finish()
