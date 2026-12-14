-- ================================================================================================
-- TASpectrum 3.23, Auto Complete step 2: the trajectory sim runs timed input scripts (world/trajectory/sim
-- input.script): a one-segment script is the old input, turning and letting go of W in the air, steering toward a
-- point, a shift lock facing, and the wall / truss flags in info (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "SimScriptWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos, cls)
	local p = Instance.new(cls or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local function start(pos, dir)
	local st = table.clone(body)
	st.pos = pos + Vector3.new(0, body.ground or 3, 0)
	st.vel = dir * 16
	st.cf = CFrame.lookAt(Vector3.zero, dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	return st
end
local X, Z = Vector3.new(1, 0, 0), Vector3.new(0, 0, 1)
local function run(st, input, t) return Sim.run(st, input, E.trajectory:world(), { time = t or 1, every = 1 / 60 }) end

section("a one-segment script = the old input")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local a = run(start(Vector3.new(0, Y, 0), X), { move = X, tap = true })
	local b = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X, tap = true } } })
	local worst = 0
	for i = 1, math.max(#a, #b) do
		local d = (a[i] and b[i]) and (a[i] - b[i]).Magnitude or math.huge
		if d > worst then worst = d end
	end
	eq(#a, #b, "same number of points")
	check(worst < 1e-9, "every point the same (" .. worst .. ")")
	clear()
end

section("turning in the air")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 30, 0))
	local pts = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X, tap = true }, { t = 0.25, move = Z } } }, 0.6)
	local last = pts[#pts]
	check(last.Z > 2, "went +Z after the turn (" .. last.Z .. ")")
	local held = run(start(Vector3.new(0, Y, 0), X), { move = X, tap = true }, 0.6)
	check(held[#held].Z < 0.01, "the held jump didn't")
	clear()
end

section("letting go of W")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local held = run(start(Vector3.new(0, Y, 0), X), { move = X, tap = true }, 0.6)
	local let = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X, tap = true }, { t = 0.2 } } }, 0.6)
	check(held[#held].X - let[#let].X > 2, "shorter: " .. held[#held].X .. " vs " .. let[#let].X)
	clear()
end

section("toward a point")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local P = Vector3.new(6, Y, 8)
	local pts = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, toward = P } } }, 1)
	local last = pts[#pts]
	check(Vector3.new(last.X - P.X, 0, last.Z - P.Z).Magnitude < 1, "reached the point (" .. tostring(last) .. ")")
	clear()
end

section("shift lock face")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local pts, info = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = Z, face = X } } }, 0.5)
	near(info.look:Dot(X), 1, 1e-3, "the body still faces +X")
	check(pts[#pts].Z > 5, "and walks +Z (" .. pts[#pts].Z .. ")")
	local _, free = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = Z } } }, 0.5)
	check(free.look:Dot(Z) > 0.9, "without face it turns to its walk")
	clear()
end

section("info.wall / info.climbed")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local w = part("Wall", Vector3.new(1, 10, 10), Vector3.new(4, Y + 5, 0))
	local _, info = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X } } }, 0.6)
	eq(info.wall, true, "walked into a wall")
	eq(info.wallPart, w, "which wall")
	local _, open = run(start(Vector3.new(0, Y, 0), -X), { script = { { t = 0, move = -X } } }, 0.6)
	check(not open.wall, "no wall the other way")
	w:Destroy()
	part("Truss", Vector3.new(2, 12, 2), Vector3.new(4, Y + 6, 0), "TrussPart")
	local _, tinfo = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X } } }, 1.5)
	eq(tinfo.climbed, true, "grabbed the truss")
	clear()
end

finish()
