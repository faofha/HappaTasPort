-- ================================================================================================
-- TASpectrum 3.22, Auto Complete step 1: moves between floors (world/auto/moves): how far a running jump reaches,
-- which move links two floors (walk, jump, fall), and the trajectory sim's check that it really lands (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local folder = Instance.new("Folder")
folder.Name = "AutoMovesWorld"
folder.Parent = workspace
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2

local Y = 200 -- (high above everything else in the mock)
local function floorOf(p) return Floors.of(p, 89) end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end

section("reach")
near(Moves.reach(body, 0), 16 * 2 * 53 / 196.2, 0.05, "level: about 8.64 studs")
-- (3.27: R6 needs only the torso over a ledge, the hips lift the rest: the feet's top 7.27 + 1.75)
check(Moves.reach(body, 7.5) > 0, "a 7.5-stud ledge: the torso clears it")
eq(Moves.reach(body, 9.1), 0, "above the jump's top + the ledge (9.02): 0")
near(Moves.reach(body, 1), Moves.reach(body, 0), 1e-9, "a low ledge counts as level, no farther")
check(Moves.reach(body, -10) > Moves.reach(body, 0), "lower lands farther")
check(Moves.reach(body, 3) < Moves.reach(body, 0), "higher lands nearer")

section("walk")
do
	local a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(6, Y + 1, 0)))
	local s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "walk", "touching, 1 stud up: a walk")
	check(s and s.time > 0, "a walk has its time")
	clear()
	a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(6, Y + 3, 0)))
	s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "jump", "touching, 3 studs up: a jump")
	clear()
end

section("jump")
do
	local a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0)))
	local s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "jump", "a 4-stud gap: a jump")
	near(s.p.X, 2, 1e-6, "takes off 1 stud inside a's edge")
	near(s.q.X, 8, 1e-6, "aims 1 stud inside b's edge")
	local pts = Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands it")
	if pts then
		local last = pts[#pts]
		eq(Floors.inside(b, last, 0), true, "the last point is on b")
		near(last.Y, b.y + body.ground, 0.5, "standing on b")
		check(s.time > 0.3 and s.time < 0.8, "it takes 0.3 - 0.8 s (" .. tostring(s.time) .. ")")
	end
	clear()
	a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(18, Y, 0)))
	-- (3.35: past a jump it is a sideways wallhop's to try; with no wall beside the way the sim finds none)
	local s12 = Moves.link(a, b, a.c, body)
	eq(s12 and s12.kind, "hop", "a 12-stud gap: only a wallhop could")
	eq(s12 and Moves.check(s12, body, E.trajectory:world()), nil, "no wall beside it: no move")
	clear()
end

section("a small block: the takeoff moves back so the jump doesn't fly over it (live, 3.22)")
do
	-- (live: from a 10-stud floor, a full-speed jump from 1 stud inside the edge flew 9 studs and over a 3-stud block 4
	-- studs away, so a grid of small blocks had "No way found")
	local a = floorOf(part("A", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(3, 1, 3), Vector3.new(10.5, Y, 0)))
	local s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "jump", "a jump")
	local pts = s and Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands it")
	if pts then
		local last = pts[#pts]
		eq(Floors.inside(b, last, 0), true, "on the small block")
		check(s.p.X < 4 - 0.5, "from farther back than 1 stud inside the edge (" .. s.p.X .. ")")
		eq(Floors.inside(a, s.p, 0), true, "a takeoff still on a")
	end
	clear()
end

section("fall")
do
	local a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(8, 1, 8), Vector3.new(10, Y - 10, 0)))
	local s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "fall", "10 lower, 3 away: a fall")
	local pts = s and Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands it")
	if pts then near(pts[#pts].Y, b.y + body.ground, 0.5, "standing on b") end
	clear()
end

section("a floor high above (review: no sim for a jump that can't reach)")
do
	local a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(0, Y + 20, 0)))
	eq(Moves.link(a, b, a.c, body), nil, "20 studs straight up: no move")
	clear()
end

section("a wall in the way")
do
	local a = floorOf(part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)))
	local b = floorOf(part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0)))
	part("Wall", Vector3.new(1, 30, 30), Vector3.new(5, Y + 10, 0))
	local s = Moves.link(a, b, a.c, body)
	eq(s and s.kind, "jump", "the outlines say jump")
	eq(Moves.check(s, body, E.trajectory:world()), nil, "the sim hits the wall: no")
	clear()
end

section("a platform 6 studs over the floor, the character close to it (Tower of True Skill's first jump)")
do
	-- (live: a 4x1x4 platform, its top 6 over a 101x101 floor; from 1-4 studs off its edge the takeoff just outside the
	-- edge hit the platform's side, and the takeoff from further back was only tried after a jump that flew over)
	local a = floorOf(part("Ground", Vector3.new(101, 1, 101), Vector3.new(0, Y, 0)))
	local b = floorOf(part("Platform", Vector3.new(4, 1, 4), Vector3.new(7, Y + 6, 0))) -- (top 6 over the floor's top, underside 5)
	local w = E.trajectory:world()
	for _, x in ipairs({ 6, 4, 2 }) do
		local s = Moves.link(a, b, Vector3.new(x, Y + 0.5, 0), body, Vector3.new(7, Y + 6.5, 0))
		eq(s and s.kind, "jump", "from x " .. x .. ": a jump")
		local pts = s and Moves.check(s, body, w)
		check(pts ~= nil, "from x " .. x .. ": the sim lands it (" .. tostring(s and s.miss) .. ", " .. tostring(s and s.recipe) .. ")")
		if pts then near(pts[#pts].Y, b.y + body.ground, 0.5, "from x " .. x .. ": standing on the platform") end
	end
	-- (live every takeoff just outside the edge hit the platform's side (the sim caught it there; the mock's doesn't):
	-- as there, every recipe but the one from further back hits the wall; that one must be tried after a wall)
	local Recipes = __T3("world/auto/recipes")
	local run = Recipes.run
	local tried = {}
	Recipes.run = function(step, r, ...)
		tried[#tried + 1] = r.name
		if r.name ~= "back" then return nil, false, { wall = true, wallPart = b.part } end
		return run(step, r, ...)
	end
	local s = Moves.link(a, b, Vector3.new(4, Y + 0.5, 0), body, Vector3.new(7, Y + 6.5, 0))
	local pts = s and Moves.check(s, body, w)
	Recipes.run = run
	check(pts ~= nil, "after a wall hit the takeoff from further back is tried (" .. table.concat(tried, " ") .. ")")
	eq(s and s.recipe, "back", "and it makes it")
	check(s and s.p and (b.part.Position.X - 2) - s.p.X > 2.5, "taking off well outside the edge (" .. tostring(s and s.p) .. ")")
	clear()
end

finish()
