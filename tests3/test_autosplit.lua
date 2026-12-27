-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a platform with a wall right across it is two platforms, with a jump round the
-- wall between them (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Sim = __T3("world/trajectory/sim")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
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

section("a wall right across a platform: two floors, a jump round it")
do
	local Route = __T3("world/auto/route")
	local top = part("Split", Vector3.new(4, 14, 4), Vector3.new(1500, Y + 30, 0))
	local wall = part("SplitWall", Vector3.new(2, 14, 4), Vector3.new(1500, Y + 44, 0))
	local plain = part("Plain", Vector3.new(6, 1, 6), Vector3.new(1520, Y + 36.5, 0))
	local post = part("Post", Vector3.new(1, 8, 1), Vector3.new(1520, Y + 41, 0))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1490, Y + 20, -10), Vector3.new(1530, Y + 60, 10))
	map:split()
	local ly = Y + 37
	local e, w = map:floorUnder(Vector3.new(1501.5, ly + 1, 0), 3), map:floorUnder(Vector3.new(1498.5, ly + 1, 0), 3)
	check(e and w and e ~= w and e.part == top and w.part == top, "two floors of the one part")
	check(math.abs(e.c.X - 1501.5) < 1e-6 and math.abs(math.min(e.hu, e.hv) - 0.5) < 1e-6 and math.abs(w.c.X - 1498.5) < 1e-6 and math.max(e.hu, e.hv) == 2, "each its own strip")
	check(#map:near(e, 0) > 0 and not table.find(map.floors, map.whole[top]) and table.find(map.floors, e) ~= nil, "the whole one is gone from the map")
	check(map:floorUnder(Vector3.new(1518, ly + 1, 0), 3) == map:floorUnder(Vector3.new(1522, ly + 1, 0), 3), "a post you can walk round splits nothing")
	local r = Route.new(map, e, e.c, w, w.c, body, E.trajectory:world())
	r:run()
	for _ = 1, 12 do if r.result.reached then break end; if r:sample() then r:run() end end
	check(r.result.reached, "a way from one to the other")
	local far
	for _, s in ipairs(r.result.steps) do if s.kind ~= "walk" then far = s end end
	check(far ~= nil and far.points ~= nil, "it is a jump")
end

section("a ramp with walls across it")
do
	-- (live: a 44 stud ramp 2 wide, tilted 35 degrees, two walls standing square on it)
	local cf = CFrame.new(1700, Y + 60, 0) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(35))
	local function on(name, size, off) local p = part(name, size, Vector3.zero); p.CFrame = cf * CFrame.new(off); return p end
	local ramp = on("Ramp", Vector3.new(44, 1, 2), Vector3.zero)
	on("RampWall1", Vector3.new(1, 13, 2), Vector3.new(-12, 7, 0))
	on("RampWall2", Vector3.new(2, 13, 2), Vector3.new(4, 7, 0))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1680, Y + 20, -40), Vector3.new(1720, Y + 110, 40))
	map:split()
	local own = map.pieces[ramp]
	check(own ~= nil and #own == 3, "three floors (" .. tostring(own and #own) .. ")")
	local good = own ~= nil
	for i, x in ipairs({ -17.25, -4.25, 13.5 }) do
		local want = (cf * CFrame.new(x, 0.5, 0)).Position
		local f = own and map:pieceAt(map.whole[ramp], want)
		if not f or (f.c - want).Magnitude > 1e-3 or math.abs(Floors.heightAt(f, want.X, want.Z) - want.Y) > 1e-3 or not Floors.inside(f, want, 0) then good = false end
	end
	check(good, "each in its place, at its height")
end

section("walls turned against the platform")
do
	local function split(rot, size, roll)
		local top = part("Long", Vector3.new(16, 1, 4), Vector3.new(1800, Y + 30, 0))
		local w = part("Turned", size, Vector3.zero)
		w.CFrame = CFrame.new(1800, Y + 36, 0) * CFrame.Angles(0, math.rad(rot), 0) * CFrame.Angles(0, 0, math.rad(roll or 0))
		local map = Floors.Map.new({ E.char.model })
		map:scan(Vector3.new(1780, Y + 20, -20), Vector3.new(1820, Y + 60, 20))
		map:split()
		local own = map.pieces[top]
		top:Destroy(); w:Destroy()
		return own
	end
	local own = split(30, Vector3.new(1, 12, 8))
	check(own and #own == 2, "30 degrees, right across: two floors (" .. tostring(own and #own) .. ")")
	-- (its reach along the platform: 2 tan 30 + 0.5 / cos 30 each side)
	local w = own and math.max(own[1].h3u, own[1].h3v) * 2 or 0
	if own and own[1].h3v == 8 then w = own[1].h3u * 2 end
	check(math.abs(w - (8 - 2 * math.tan(math.rad(30)) - 0.5 / math.cos(math.rad(30)))) < 1e-3, "each up to the wall (" .. w .. ")")
	check(split(30, Vector3.new(1, 12, 2)) == nil, "a short one leaves a way past")
	own = split(0, Vector3.new(1, 14, 6), 15)
	check(own and #own == 2, "a leaning wall: two floors")
end

section("a wall over one end of a platform")
do
	local beam = part("Beam", Vector3.new(2, 1, 11), Vector3.new(1900, Y + 30, 0))
	local block = part("Block", Vector3.new(2, 12, 6), Vector3.new(1900, Y + 37.5, 2.5))
	local before = part("Before", Vector3.new(2, 1, 3), Vector3.new(1900, Y + 30, 7))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1880, Y + 20, -20), Vector3.new(1920, Y + 60, 20))
	map:split()
	local own = map.pieces[beam]
	check(own and #own == 1 and math.abs(own[1].c.Z + 3) < 1e-3, "only the open end is a floor")
	check(own and not Floors.inside(own[1], Vector3.new(1900, 0, 5.9), -0.5), "the block's edge before the wall isn't on it")
	check(map.pieces[before] == nil, "the block before the wall stays whole")
end

section("a jump that keeps missing in the game: another way, then another route")
do
	local Route = __T3("world/auto/route")
	local a = part("From", Vector3.new(6, 1, 6), Vector3.new(1600, Y + 10, 0))
	local b = part("To", Vector3.new(6, 1, 6), Vector3.new(1612, Y + 10, 0))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1590, Y + 5, -10), Vector3.new(1625, Y + 30, 10))
	local A, B = map.byPart[a], map.byPart[b]
	local function route(level)
		local asked = {}
		local r = Route.new(map, A, A.c, B, B.c, body, E.trajectory:world(), { barred = function(f, t) asked[#asked + 1] = { f, t } return f == A and t == B and level or 0 end })
		r:run()
		for _ = 1, 6 do if r.result.reached then break end; local ok = r:sample(); if ok == nil then break end; if ok then r:run() end end
		return r
	end
	local r0, r1, r2 = route(0), route(1), route(2)
	check(r0.result.reached and not r0.result.steps[1].recipes[1].sampled, "nothing missed: the usual jump")
	check(r1.result.reached and r1.result.steps[1].recipes[1].sampled, "the usual jump missed: a sampled one")
	check(not r2.result.reached, "that missed too: no jump there")
	r2:unbar()
	r2:run()
	check(r2.result.reached, "nothing else works: tried again after all")
	-- (what the follower remembers)
	local auto = E.auto
	auto.barList = nil
	local st = { kind = "jump", from = A, to = B }
	eq(auto:barLevel(A, B), 0, "not remembered yet")
	auto:bar(st, 1)
	eq(auto:barLevel(A, B), 1, "remembered")
	auto:bar(st, 2)
	eq(auto:barLevel(A, B), 2, "raised")
	eq(auto:barLevel(B, A), 0, "the way back is its own move")
	eq(auto:barLevel(table.clone(A), table.clone(B)), 2, "a new plan's floors of the same parts count")
	auto.barList = nil
end

finish()
