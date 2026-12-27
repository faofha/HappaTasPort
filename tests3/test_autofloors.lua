-- ================================================================================================
-- TASpectrum 3.22, Auto Complete step 1: the map of floors (world/auto/floors): the walkable top of each part, its
-- outline, height, nearest point and gap, and the map that reads the parts in a box (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local world = Instance.new("Folder")
world.Name = "AutoFloorsWorld"
world.Parent = workspace
local function part(name, size, pos, class)
	local p = Instance.new(class or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = world
	return p
end
local function halves(f)
	local a, b = f.hu, f.hv
	if a > b then a, b = b, a end
	return a, b
end

section("a block")
do
	local b = part("Block", Vector3.new(10, 2, 6), Vector3.new(0, 1, 0))
	local f = Floors.of(b, 89)
	check(f ~= nil, "a block has a floor")
	near(f.y, 2, 1e-9, "its top at 2")
	local lo, hi = halves(f)
	near(lo, 3, 1e-9, "half extents 3")
	near(hi, 5, 1e-9, "and 5")
	near(f.normal.Y, 1, 1e-9, "flat: the normal points up")
	eq(f.truss, false, "not a truss")
	eq(Floors.inside(f, Vector3.new(4, 2, 2), 0), true, "a point on it is inside")
	eq(Floors.inside(f, Vector3.new(4.9, 2, 2), 1), false, "near the edge with a 1 stud margin: not inside")
	eq(Floors.inside(f, Vector3.new(6, 2, 0), 0), false, "past the edge: not inside")
	near(Floors.heightAt(f, 3, -2), 2, 1e-9, "flat: the height is the top's")
	b:Destroy()
end

section("tilted")
do
	local b = part("Tilted", Vector3.new(10, 2, 6), Vector3.new(0, 1, 0))
	b.CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(30), 0, 0)
	local f = Floors.of(b, 89)
	check(f ~= nil, "a 30 degree slope is a floor")
	-- (the top plane: through the top face's centre, normal = the part's up)
	local up = b.CFrame.UpVector
	local top = b.Position + up * 1
	local expect = top.Y - (up.X * (0 - top.X) + up.Z * (1 - top.Z)) / up.Y
	near(Floors.heightAt(f, 0, 1), expect, 1e-6, "the height follows the slope")
	near(f.normal.Y, math.cos(math.rad(30)), 1e-6, "the normal is the part's up")
	eq(Floors.of(b, 20), nil, "steeper than Max Slope 20: no floor")
	b.CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(60), 0, 0)
	local f60 = Floors.of(b, 89)
	check(f60 ~= nil, "60 degrees: its most upright axis is 30 off, still a floor")
	near(f60.normal.Y, math.cos(math.rad(30)), 1e-6, "on the other face")
	b.CFrame = CFrame.new(0, 5, 0) * CFrame.Angles(math.rad(90), 0, 0)
	local wall = Floors.of(b, 89)
	check(wall ~= nil, "a part stood on its side: its top")
	local lo, hi = halves(wall)
	near(lo, 1, 1e-6, "the thin top: half 1")
	near(hi, 5, 1e-6, "and 5")
	near(wall.y, 5 + 3, 1e-6, "at 8")
	b:Destroy()
end

section("not floors")
do
	local g = part("Ghost", Vector3.new(4, 1, 4), Vector3.new(0, 0, 0))
	g.CanCollide = false
	eq(Floors.of(g, 89), nil, "CanCollide off: no floor")
	g:Destroy()
	local ball = part("Ball", Vector3.new(4, 4, 4), Vector3.new(0, 0, 0))
	ball.Shape = Enum.PartType.Ball
	eq(Floors.of(ball, 89), nil, "a ball: no floor")
	ball:Destroy()
	local t = part("Truss", Vector3.new(2, 10, 2), Vector3.new(0, 5, 0), "TrussPart")
	local tf = Floors.of(t, 89)
	check(tf ~= nil and tf.truss == true, "a truss: its top, marked truss")
	t:Destroy()
end

section("a wedge")
do
	local w = part("Wedge", Vector3.new(4, 4, 8), Vector3.new(0, 2, 0), "WedgePart")
	local f = Floors.of(w, 89)
	check(f ~= nil, "a wedge is a floor")
	near(f.normal.Y, math.cos(math.atan(4 / 8)), 1e-6, "its slope's normal")
	-- (measured live, 3.22: a 4 x 4 x 8 wedge at y 302 is 300.5 at z -3, 302 in the middle, 303.5 at z +3)
	near(Floors.heightAt(f, 0, -3), 0.5, 1e-6, "low at -Z (live: 300.5 of 302)")
	near(Floors.heightAt(f, 0, 3), 3.5, 1e-6, "high at +Z, the wedge's back (live: 303.5)")
	eq(f.hv, 4, "its whole length")
	-- (a Part with the shape: the same, not a block)
	local p = part("Shaped", Vector3.new(4, 4, 8), Vector3.new(0, 2, 0))
	p.Shape = Enum.PartType.Wedge
	local s = Floors.of(p, 89)
	check(s and s.normal.Y < 0.95, "a Part of the shape is one too")
	near(Floors.heightAt(s, 0, 3), 3.5, 1e-6, "as high")
	near(Floors.of(p, 20) and 1 or 0, 0, 0, "steeper than one can stand: none")
	-- (turned: what points up)
	local function turned(rot)
		p.CFrame = CFrame.new(0, 10, 0) * rot
		return Floors.of(p, 89)
	end
	local down = turned(CFrame.Angles(math.pi, 0, 0))
	near(down.normal.Y, 1, 1e-6, "upside down: flat")
	near(down.y, 12, 1e-6, "its bottom's height")
	near(down.hu, 2, 1e-6, "as wide")
	near(down.hv, 4, 1e-6, "and as long as the box")
	local back = turned(CFrame.Angles(-math.pi / 2, 0, 0))
	near(back.y, 14, 1e-6, "standing on its thin end: its back, half its length up")
	near(back.normal.Y, 1, 1e-6, "flat")
	near(back.hv, 2, 1e-6, "as deep as it was high")
	local side = turned(CFrame.Angles(0, 0, math.pi / 2))
	near(side.y, 12, 1e-6, "on its side: the side")
	near(side.normal.Y, 1, 1e-6, "flat, not a slope that isn't there")
	near(side.hu * side.hv, 1 * 2, 1e-6, "a quarter of the box: the biggest rectangle in the triangle")
	-- (that rectangle is on the wedge: every corner of it over the solid half)
	local inv = p.CFrame:Inverse()
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do
			local q = inv * (side.c + side.u * side.hu * a + side.v * side.hv * b)
			check(q.Y <= q.Z / 8 * 4 + 1e-6, "a corner of it on the solid half")
		end
	end
	for _, d in ipairs({ 1, 2, 3, 5, 7 }) do
		local g = turned(CFrame.Angles(d, d * 1.7, d * 0.6))
		local h = g and Floors.heightAt(g, g.c.X + g.hu * 0.9, g.c.Z)
		check(not g or (h == h and math.abs(h) < 1e6 and math.abs(h - 10) < 100), "any turn: a height that is one (" .. tostring(h) .. ")")
	end
	p:Destroy()
	near(Floors.heightAt(f, 0, 0), 2, 1e-6, "half way up at the middle")
	w:Destroy()
end

section("nearest and gap")
do
	local a = part("A", Vector3.new(4, 1, 4), Vector3.new(0, 0, 0))
	local b = part("B", Vector3.new(4, 1, 4), Vector3.new(8, 0, 0))
	local c = part("C", Vector3.new(4, 1, 4), Vector3.new(3, 0, 1))
	local fa, fb, fc = Floors.of(a, 89), Floors.of(b, 89), Floors.of(c, 89)
	near(Floors.gap(fa, fb), 4, 1e-9, "4 studs apart")
	near(Floors.gap(fa, fc), 0, 1e-9, "overlapping: 0")
	local n = Floors.nearest(fa, Vector3.new(20, 5, 0), 0.5)
	near(n.X, 1.5, 1e-9, "the nearest point 0.5 inside the edge")
	near(n.Z, 0, 1e-9, "straight across")
	near(n.Y, 0.5, 1e-9, "at the top")
	local m = Floors.nearest(fa, Vector3.new(0.3, 9, -0.4), 0.5)
	near(m.X, 0.3, 1e-9, "a point above it: itself")
	near(m.Z, -0.4, 1e-9, "both ways")
	a:Destroy(); b:Destroy(); c:Destroy()
end

section("the map")
do
	local root = E.char.hrp.Position
	local under = part("Under", Vector3.new(6, 1, 6), Vector3.new(root.X, root.Y - 3.5, root.Z))
	local p1 = part("P1", Vector3.new(4, 1, 4), Vector3.new(root.X + 10, root.Y - 3.5, root.Z))
	local p2 = part("P2", Vector3.new(4, 1, 4), Vector3.new(root.X + 20, root.Y, root.Z))
	local far = part("Far", Vector3.new(4, 1, 4), Vector3.new(root.X + 500, root.Y, root.Z))
	local map = Floors.Map.new({ E.char.model })
	map:scan(root - Vector3.new(10, 20, 10), root + Vector3.new(30, 20, 10))
	local have = {}
	for _, f in ipairs(map.floors) do have[f.part] = true end
	eq(have[under] and have[p1] and have[p2], true, "the three parts in the box")
	eq(have[far], nil, "not the one outside it")
	local own = false
	for _, f in ipairs(map.floors) do if f.part:IsDescendantOf(E.char.model) then own = true end end
	eq(own, false, "not the character's own parts")
	local fu = map:floorUnder(root, 10)
	check(fu ~= nil and fu.part == under, "the floor under the character")
	eq(map:floorUnder(root + Vector3.new(0, 100, 0), 10), nil, "nothing within 10 studs down: nil")
	under:Destroy(); p1:Destroy(); p2:Destroy(); far:Destroy()
end

section("terrain is not a floor (review)")
eq(Floors.of(workspace.Terrain, 89), nil, "Terrain: no floor (its CFrame and Size are not a part's)")

section("a big box is read in tiles, giving the frame back between them (review)")
do
	local map = Floors.Map.new({ E.char.model })
	local slice = { sliceEnd = -1 }
	local co = coroutine.create(function() map:scan(Vector3.new(-1000, -100, -1000), Vector3.new(1000, 100, 1000), slice) end)
	local yields = 0
	while coroutine.status(co) ~= "dead" and yields < 10000 do
		assert(coroutine.resume(co))
		if coroutine.status(co) ~= "dead" then yields = yields + 1 end
	end
	check(yields >= 16, "a 2000-stud box: at least 16 tiles, a yield each (" .. yields .. ")")
end

section("floors near a floor (review: the search looks only there)")
do
	local map = Floors.Map.new({ E.char.model })
	for i = 0, 9 do part("Row" .. i, Vector3.new(4, 1, 4), Vector3.new(i * 50, 500, 0)) end
	map:scan(Vector3.new(-10, 490, -10), Vector3.new(470, 510, 10))
	eq(#map.floors, 10, "ten floors 50 apart")
	local first = map.floors[1]
	for _, f in ipairs(map.floors) do if f.c.X < first.c.X then first = f end end
	local near = map:near(first, 20)
	eq(#near, 1, "within 20 studs of the first: only itself")
	near = map:near(first, 60)
	eq(#near, 2, "within 60: itself and the next")
	for _, c in ipairs(world:GetChildren()) do c:Destroy() end
end

section("cylinders: a round top standing up, a strip lying down, no ball (3.23)")
do
	local up = part("Up", Vector3.new(4, 10, 10), Vector3.new(0, 2, 40))
	up.Shape = Enum.PartType.Cylinder
	up.CFrame = CFrame.new(0, 2, 40) * CFrame.Angles(0, 0, math.pi / 2) -- (its X axis, the cylinder's, points up)
	local f = Floors.of(up, 89)
	check(f ~= nil, "a standing cylinder has a floor")
	eq(f and f.round, 5, "round, radius 5")
	near(f and f.y or 0, 4, 1e-6, "its top at 4")
	check(f and Floors.inside(f, Vector3.new(4.9, 4, 40), 0), "inside the circle")
	check(f and not Floors.inside(f, Vector3.new(4, 4, 44), 0), "inside the box but outside the circle")
	local n = f and Floors.nearest(f, Vector3.new(20, 4, 60), 0)
	near(n and (Vector3.new(n.X, 0, n.Z) - Vector3.new(0, 0, 40)).Magnitude or 0, 5, 1e-6, "nearest: on the circle")
	local lying = part("Lying", Vector3.new(10, 10, 10), Vector3.new(30, 5, 40))
	lying.Shape = Enum.PartType.Cylinder
	local s = Floors.of(lying, 89)
	check(s ~= nil, "a lying cylinder has a strip")
	local a, b = halves(s)
	near(a, 1.25, 1e-6, "the strip is 2.5 wide")
	near(b, 5, 1e-6, "and as long as the cylinder")
	near(s.y, 10, 1e-6, "on its top line")
	local ball = part("Ball", Vector3.new(6, 6, 6), Vector3.new(60, 3, 40))
	ball.Shape = Enum.PartType.Ball
	eq(Floors.of(ball, 89), nil, "a ball has none")
	local up2 = part("Up2", Vector3.new(4, 10, 10), Vector3.new(12, 2, 40))
	up2.Shape = Enum.PartType.Cylinder
	up2.CFrame = CFrame.new(12, 2, 40) * CFrame.Angles(0, 0, math.pi / 2)
	near(Floors.gap(f, Floors.of(up2, 89)), 2, 1e-3, "the gap between two round tops 12 apart: 2")
	up:Destroy(); lying:Destroy(); ball:Destroy(); up2:Destroy()
end

section("the takeoff beside a platform over a big floor, from far away on it (3.5)")
do
	-- (live, Tower of True Skill: 101x101 floor, 4x4 platform 5 up; from 15 studs off the takeoff was a grid point of the
	-- floor next to the character, a 30-stud "jump": no way found)
	local fl = part("BigFloor", Vector3.new(101, 1, 101), Vector3.new(0, 0, 0))
	local pl = part("Plat", Vector3.new(4, 1, 4), Vector3.new(20, 6, 0))
	local a, b = Floors.of(fl, 89), Floors.of(pl, 89)
	for _, from in ipairs({ Vector3.new(-30, 0.5, 3), Vector3.new(5, 0.5, 0), Vector3.new(20, 0.5, 40), Vector3.new(18.5, 0.5, -1) }) do
		local p = Floors.outside(a, b, from, 1, 1.25)
		local q = Floors.nearest(b, p, 0)
		local d = Vector3.new(p.X - q.X, 0, p.Z - q.Z).Magnitude
		check(d <= 1.3, string.format("from %s: the takeoff %.2f from the platform (%s)", tostring(from), d, tostring(p)))
	end
	fl:Destroy(); pl:Destroy()
end

section("trim: slivers beside each other are one floor (3.5)")
do
	local made = {}
	local function p(name, size, pos) local x = part(name, size, pos) made[#made + 1] = x return x end
	local base = p("Base", Vector3.new(4, 1, 1), Vector3.new(0, 20, 0))
	local flush = p("Flush", Vector3.new(0.1, 0.1, 0.8), Vector3.new(0, 20.5, 0)) -- (on the platform, 0.05 higher)
	local frame = {}
	for i = 0, 5 do frame[i] = p("Trim" .. i, Vector3.new(0.13, 0.1, 0.8), Vector3.new(i * 0.4, 22 + i * 0.05, 0)) end
	local far = p("Far", Vector3.new(0.13, 0.1, 0.8), Vector3.new(6, 22, 0))
	local high = p("High", Vector3.new(0.13, 0.1, 0.8), Vector3.new(6, 23, 0)) -- (a rung over it)
	local wide = p("Wide", Vector3.new(0.6, 0.1, 0.8), Vector3.new(2.4, 22, 0.9)) -- (no sliver: stays)
	local m = Floors.Map.new({ E.char.model }, 89)
	m:scan(Vector3.new(-5, 15, -5), Vector3.new(10, 30, 5))
	local names = {}
	for _, f in ipairs(m.floors) do names[#names + 1] = f.part.Name end
	table.sort(names)
	eq(table.concat(names, " "), "Base Far High Trim1 Trim3 Trim5 Wide", "the highest of each bunch, what stands apart and the platforms")
	eq(m:floorOf(flush).over, m:floorOf(base), "the platform stands for the sliver on it")
	eq(m:floorUnder(Vector3.new(0.8, 23, 0), 2).part.Name, "Trim3", "standing on a dropped one: on the one that stands for it")
	local seen = false
	for _, g in ipairs(m:near(m:floorOf(base), 5)) do if g == m:floorOf(flush) then seen = true end end
	eq(seen, false, "not a neighbour any more")
	for _, x in ipairs(made) do x:Destroy() end
end

finish()
