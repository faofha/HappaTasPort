-- ================================================================================================
-- TASpectrum 3.27, Auto Complete: ladders made of plain parts (rungs). Roblox's ladder rule (27 rays forward from the
-- root, 1.05 long, every 1/7 stud from 2.7 under it: a truss anywhere, or a pattern of hits within 0.7 with a gap),
-- the sim climbing such a ladder onto the platform at its top, and the planner finding that climb (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Route = __T3("world/auto/route")
local Sense = __T3("world/trajectory/sense")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoLadderWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos, cls)
	local p = Instance.new(cls or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local X = Vector3.xAxis

-- rungs 2 wide (along Z), 0.3 tall, 0.4 deep, their front face at x = faceX, every `every` studs from y0 up to y1
local function rungs(faceX, y0, y1, every)
	local n = 0
	local y = y0
	while y <= y1 + 1e-6 do
		n = n + 1
		part("Rung" .. n, Vector3.new(0.4, 0.3, 2), Vector3.new(faceX + 0.2, y - 0.15, 0))
		y = y + every
	end
	return n
end

section("Roblox's ladder rule")
do
	part("Floor", Vector3.new(20, 1, 20), Vector3.new(0, Y, 0))
	local root = Vector3.new(0, Y + 0.5 + G, 0)
	-- (rungs every stud, their face 0.6 in front of the root: hits within 0.7, gaps between)
	rungs(0.6, Y + 1.5, Y + 12, 1)
	local w = E.trajectory:world()
	local L = Sense.ladderRule(w, root, X, 0)
	check(L ~= nil and not L.truss, "rungs every stud: a ladder")
	check(L and L.hit and math.abs(L.hit.pos.X - 0.6) < 1e-3, "the hit is the rungs' face")
	near(Sense.ladderTop(w, root, X, 0), Y + 11.5, 0.15, "its top: the highest rung's (Y + 11.5)")
	clear()
	-- (a plain wall: every ray hits, no gap: not a ladder)
	part("Floor", Vector3.new(20, 1, 20), Vector3.new(0, Y, 0))
	part("Wall", Vector3.new(1, 12, 4), Vector3.new(1.1, Y + 6.5, 0))
	w = E.trajectory:world()
	eq(Sense.ladderRule(w, root, X, 0), nil, "a wall isn't a ladder")
	clear()
	-- (nothing in front; rungs out of reach, their face 0.9 out)
	part("Floor", Vector3.new(20, 1, 20), Vector3.new(0, Y, 0))
	w = E.trajectory:world()
	eq(Sense.ladderRule(w, root, X, 0), nil, "nothing: no ladder")
	rungs(0.9, Y + 1.5, Y + 12, 1)
	w = E.trajectory:world()
	eq(Sense.ladderRule(w, root, X, 0), nil, "rungs 0.9 out (past 0.7): no ladder")
	clear()
	-- (a truss anywhere in the rays: a ladder, the truss kind)
	part("Floor", Vector3.new(20, 1, 20), Vector3.new(0, Y, 0))
	part("Truss", Vector3.new(2, 12, 2), Vector3.new(1.6, Y + 6.5, 0), "TrussPart")
	w = E.trajectory:world()
	local T = Sense.ladderRule(w, root, X, 0)
	check(T ~= nil and T.truss == true, "a truss: the truss kind")
	clear()
end

-- the course: floor A, rungs on the side of a tower whose top is B
local function course(height)
	local a = part("A", Vector3.new(12, 1, 8), Vector3.new(-4, Y, 0))
	local b = part("B", Vector3.new(6, height, 6), Vector3.new(4.5, Y + 0.5 + height / 2, 0)) -- (x 1.5 .. 7.5)
	rungs(1.1, Y + 1.5, top(b) - 0.2, 1)
	return a, b
end

section("the sim climbs a rung ladder onto the platform at its top")
do
	local a, b = course(14)
	local w = E.trajectory:world()
	local st = table.clone(body)
	st.pos = Vector3.new(-3, top(a) + G, 0)
	st.vel = X * 16
	st.cf = CFrame.lookAt(Vector3.zero, X)
	st.onFloor, st.offTime, st.jumping, st.airJumped, st.state = true, 0, false, false, "Running"
	st.autoRotate = true
	local pts, info = Sim.run(st, { script = { { t = 0, toward = Vector3.new(6, top(a), 0) } } }, w, { time = 3.5, every = 1 / 60 })
	check(info.climbed, "grabbed the rungs")
	-- (the first point standing on the tower: the planner's moves end at their landing)
	local on, onI = nil, #pts
	for i = 2, #pts do
		if pts[i].X > 1.6 and math.abs(pts[i].Y - (top(b) + G)) <= 0.3 then on, onI = pts[i], i break end
	end
	check(on ~= nil, "stood on the tower's top")
	-- (live 2026-12-15: 11.2 stud/s up, the climb over with the root 2.0 above the top rung's top)
	local y0, t0, y1, t1 = nil, nil, nil, nil
	for i = 2, onI do
		if pts[i].Y > top(a) + G + 1 and pts[i].Y < top(b) - 1 then
			if not y0 then y0, t0 = pts[i].Y, pts.t[i] end
			y1, t1 = pts[i].Y, pts.t[i]
		end
	end
	near((y1 - y0) / (t1 - t0), 0.7 * 16, 0.3, "climbing speed 0.7 x WalkSpeed")
	-- (on the ladder X stays put: the last such point, a sample is 1/60 s = 0.19 studs of climb)
	local climbX, peak = nil, 0
	for i = 2, onI do
		if pts[i].Y > top(a) + G + 3 and not climbX then climbX = pts[i].X end
		if climbX and math.abs(pts[i].X - climbX) < 0.02 then peak = math.max(peak, pts[i].Y) end
	end
	near(peak - (top(b) - 1), Sim.PLAIN_OVER, 0.25, "over the top with the root 2.0 above the top rung (" .. string.format("%.2f", peak - (top(b) - 1)) .. ")")
	local up = 0
	for i = 2, onI do if pts[i].Y < pts[i - 1].Y - 0.5 then up = up + 1 end end
	eq(up, 0, "no fall on the way up")
	clear()
end

section("the planner climbs a rung ladder")
do
	local a, b = course(14)
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100))
	local search = Route.new(m, m.byPart[a], Vector3.new(-6, top(a), 0), m.byPart[b], Vector3.new(5, top(b), 0), body, E.trajectory:world())
	search:run()
	local r = search.result
	eq(r and r.reached, true, "reached the top")
	eq(r and r.steps[1].kind, "climb", "by climbing")
	check(r and r.steps[1].ladder ~= nil, "the rung ladder")
	clear()
	-- (the same tower with no rungs: no way)
	a = part("A", Vector3.new(12, 1, 8), Vector3.new(-4, Y, 0))
	b = part("B", Vector3.new(6, 14, 6), Vector3.new(4.5, Y + 7.5, 0))
	m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-100, Y - 60, -100), Vector3.new(100, Y + 60, 100))
	search = Route.new(m, m.byPart[a], Vector3.new(-6, top(a), 0), m.byPart[b], Vector3.new(5, top(b), 0), body, E.trajectory:world())
	search:run()
	eq(search.result and search.result.reached, false, "no rungs: no way")
	clear()
end

finish()
