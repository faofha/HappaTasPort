-- ================================================================================================
-- TASpectrum 3.43, Auto Complete: the look along a move before any sim (world/auto/wrapsense): a clear line, a pole to
-- go round (a wraparound), a wall too wide to go round, rising onto a ledge from under its side, a clear line beside
-- the blocked one; and what the route then spends (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local WrapSense = __T3("world/auto/wrapsense")
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "WrapSenseWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local function stepOf(a, b, kind, p, q)
	return { kind = kind or "jump", from = Floors.of(a, 89), to = Floors.of(b, 89), p = p, q = q, time = 1 }
end
local function sense(step)
	return WrapSense.check(step, body, E.trajectory:world(), Moves.reach(body, step.q.Y - step.p.Y))
end

section("the arc's pieces")
do
	local pts = WrapSense.arc(Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), body, true)
	eq(#pts, 3, "takeoff, top, landing")
	local v = 50 * Sim.JUMP_SCALE
	near(pts[2].Y, v * v / (2 * 196.2), 1e-6, "the top at the jump's height")
	near(pts[2].X, 5, 1e-6, "half way along a level jump")
	eq(#WrapSense.arc(Vector3.new(0, 5, 0), Vector3.new(4, 0, 0), body, false), 2, "a fall: one straight piece")
end

section("a clear line")
do
	local a = part("A", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(8, 1, 8), Vector3.new(12, Y, 0))
	eq(sense(stepOf(a, b, "jump", Vector3.new(3, top(a), 0), Vector3.new(9, top(b), 0))).kind, "clear", "nothing in the way")
	clear()
end

section("a pole on the line: go round it")
do
	local a = part("A", Vector3.new(8, 1, 2), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(8, 1, 2), Vector3.new(14, Y, 0))
	local pole = part("Pole", Vector3.new(1, 14, 1), Vector3.new(7, Y + 7, 0))
	local r = sense(stepOf(a, b, "jump", Vector3.new(3, top(a), 0), Vector3.new(11, top(b), 0)))
	eq(r.kind, "wrap", "a wraparound")
	eq(r.blocker, pole, "round the pole")
	check(r.detour and r.detour > 8, "the way round is longer than the line (" .. tostring(r.detour) .. ")")
	clear()
end

section("a wall too wide to go round in one jump")
do
	local a = part("A", Vector3.new(8, 1, 2), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(8, 1, 2), Vector3.new(14, Y, 0))
	local wall = part("Wall", Vector3.new(1, 14, 30), Vector3.new(7, Y + 7, 0))
	local r = sense(stepOf(a, b, "jump", Vector3.new(3, top(a), 0), Vector3.new(11, top(b), 0)))
	eq(r.kind, "blocked", "blocked")
	eq(r.blocker, wall, "by the wall")
	clear()
end

section("rising onto a ledge from under its side")
do
	local a = part("A", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	-- (higher than the jump's top: only the hip spring gets the body up there, the line to it crosses its side)
	local b = part("B", Vector3.new(4, 8.3, 8), Vector3.new(6.5, Y + 3.65, 0))
	local r = sense(stepOf(a, b, "jump", Vector3.new(3.4, top(a), 0), Vector3.new(5.5, top(b), 0)))
	eq(r.kind, "ledge", "the landing's own side")
	clear()
end

section("blocked straight on, clear beside it: a plain jump from the side")
do
	local a = part("A", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(8, 1, 8), Vector3.new(14, Y, 0))
	part("Post", Vector3.new(1, 14, 1), Vector3.new(7, Y + 7, 0))
	local r = sense(stepOf(a, b, "jump", Vector3.new(3, top(a), 0), Vector3.new(11, top(b), 0)))
	eq(r.kind, "side", "a takeoff along the edge has a clear line")
	clear()
end

section("the route: a blocked move costs one sim, a wrap is tried round the part the rays met")
do
	local a = part("A", Vector3.new(8, 1, 2), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(8, 1, 2), Vector3.new(14, Y, 0))
	part("Wall", Vector3.new(1, 14, 30), Vector3.new(7, Y + 7, 0))
	local step = Moves.link(Floors.of(a, 89), Floors.of(b, 89), Vector3.new(0, top(a), 0), body)
	check(step ~= nil, "a jump between them")
	local real, n = Sim.run, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	local pts = Moves.check(step, body, E.trajectory:world())
	Sim.run = real
	eq(pts, nil, "no way")
	eq(n, 1, "one sim")
	clear()
	local a2 = part("A", Vector3.new(8, 1, 2), Vector3.new(0, Y, 0))
	local b2 = part("B", Vector3.new(8, 1, 2), Vector3.new(14, Y, 0))
	part("Pole", Vector3.new(1, 14, 1), Vector3.new(7, Y + 7, 0))
	local s2 = Moves.link(Floors.of(a2, 89), Floors.of(b2, 89), Vector3.new(0, top(a2), 0), body)
	local p2 = Moves.check(s2, body, E.trajectory:world())
	eq(s2.sense, "wrap", "seen as a wrap")
	check(p2 ~= nil, "and made, round the pole (" .. tostring(s2.recipe) .. ")")
	clear()
end

finish()
