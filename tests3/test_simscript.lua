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
	local best = math.huge
	for _, q in ipairs(pts) do best = math.min(best, Vector3.new(q.X - P.X, 0, q.Z - P.Z).Magnitude) end
	check(best < 1, "passes within a stud of the point (" .. string.format("%.2f", best) .. "; 3.24: it turns at the camera's pace, so it can circle past)")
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

section("turn rate: the camera turns with the spring, the keys the nearest of the 8 around it (3.43)")
do
	part("Floor", Vector3.new(200, 1, 200), Vector3.new(0, Y - 0.5, 0))
	local pts = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X }, { t = 0.2, move = Z } } }, 1)
	local function headingAt(t)
		for i = 2, #pts do
			if pts.t[i] >= t - 1e-6 then
				local d = Vector3.new(pts[i].X - pts[i - 1].X, 0, pts[i].Z - pts[i - 1].Z)
				return d.Unit
			end
		end
	end
	local function deg(v, w) return math.deg(math.acos(math.clamp(v:Dot(w), -1, 1))) end
	-- (the camera has barely turned 2 frames after the change: the key is D, a strafe toward +Z, not W along the camera)
	local h1 = headingAt(0.2 + 2 / 60)
	check(deg(h1, X) > 20, "2 frames after the change it already heads off +X: the keys, not the camera (" .. string.format("%.1f", deg(h1, X)) .. ")")
	check(deg(h1, X) < 90, "but not all the way yet: the body's speed changes over a few frames (" .. string.format("%.1f", deg(h1, X)) .. ")")
	local h2 = headingAt(0.2 + 0.7)
	check(h2:Dot(Z) > 0.999, "walks +Z once the camera is round (" .. string.format("%.4f", h2:Dot(Z)) .. ")")
	-- (no keys for a while: the camera stays where it was, so the next way doesn't jump there; the old sim snapped)
	local pts2 = run(start(Vector3.new(0, Y, 0), X), { script = { { t = 0, move = X }, { t = 0.2 }, { t = 0.4, move = -X } } }, 0.6)
	local back = false
	for i = 2, #pts2 do
		if pts2.t[i] > 0.42 and pts2.t[i] < 0.5 and pts2[i].X < pts2[i - 1].X - 1e-3 then back = true end
	end
	check(back, "3.44: a way straight behind after a pause: S at once while the camera strokes round (a script's keys are any of the 8)")
	clear()
end

section("shift-lock keys (3.24)")
do
	local UPV = Vector3.yAxis
	local face = Z
	local right = face:Cross(UPV)
	local function at(deg) return face * math.cos(math.rad(deg)) + right * math.sin(math.rad(deg)) end
	local function keys(deg)
		local w, a, s, d = Sim.keysFor(at(deg), face)
		return (w and "W" or "") .. (a and "A" or "") .. (s and "S" or "") .. (d and "D" or "")
	end
	eq(keys(30), "WD", "30 degrees right: W + D")
	eq(keys(10), "W", "10 degrees: W only")
	eq(keys(90), "D", "straight right: D")
	eq(keys(-90), "A", "straight left: A")
	eq(keys(180), "S", "behind: S")
	eq(keys(-135), "AS", "back left: S + A")
	near(Sim.keyDir(true, false, false, true, face):Dot(at(45)), 1, 1e-6, "W + D walks 45 degrees right")
	part("Floor", Vector3.new(200, 1, 200), Vector3.new(0, Y - 0.5, 0))
	local p0 = Vector3.new(0, Y, 0)
	local pts = run(start(p0, face), { script = { { t = 0, toward = p0 + at(30) * 60, face = face } } }, 0.8)
	local d = Vector3.new(pts[#pts].X - pts[#pts - 10].X, 0, pts[#pts].Z - pts[#pts - 10].Z).Unit
	near(d:Dot(at(45)), 1, 0.002, "a shift-lock walk toward a point 30 degrees off goes along the W + D diagonal")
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

local function still(pos) local st = start(pos, X); st.vel = Vector3.zero; return st end
section("a turn a little into a wall is pushed out (3.39)")
do
	-- (live: a body turned 0.45 into a wall was pushed back out within a frame or two; deeper than PUSH_OUT it stays, 3.35)
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	part("Wall", Vector3.new(1, 10, 10), Vector3.new(1.2, Y + 5, 0)) -- (face at x 0.7)
	local pts = run(still(Vector3.new(0, Y, 0)), { script = { { t = 0, face = X }, { t = 0.1, face = Z } } }, 0.4)
	local x = pts[#pts].X
	check(x < -0.2 and x > -0.35, "turned 0.225 into it: out again, x " .. string.format("%.3f", x))
	clear()
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	part("Wall", Vector3.new(1, 10, 10), Vector3.new(0.95, Y + 5, 0)) -- (face at x 0.45)
	local deep = run(still(Vector3.new(0, Y, 0)), { script = { { t = 0, face = X }, { t = 0.1, face = Z } } }, 0.4)
	check(math.abs(deep[#deep].X) < 0.05, "flicked 0.475 into it: stays (3.35), x " .. string.format("%.3f", deep[#deep].X))
	-- (3.40: the same turn swept over 8 frames: out at every step of it)
	local sweep = { { t = 0, face = X } }
	for k = 1, 8 do local a = k / 8 * math.pi / 2 sweep[#sweep + 1] = { t = 0.1 + k / 60, face = Vector3.new(math.cos(a), 0, math.sin(a)) } end
	local swept = run(still(Vector3.new(0, Y, 0)), { script = sweep }, 0.5)
	check(swept[#swept].X < -0.4 and swept[#swept].X > -0.6, "swept 0.475 into it: out (3.40), x " .. string.format("%.3f", swept[#swept].X))
	-- (a wallhop's flick: deeper than PUSH_OUT it stays, 3.35)
	local flick = run(still(Vector3.new(0, Y, 0)), { script = { { t = 0, face = X }, { t = 0.1, face = Z, hop = Y + 50 } } }, 0.4)
	check(math.abs(flick[#flick].X) < 0.05, "a wallhop flick 0.475 into it: stays, x " .. string.format("%.3f", flick[#flick].X))
	clear()
end

section("a turn into a thin pole is pushed out the shortest way (3.40)")
do
	-- (live: a body turned into a 0.5 stud pole's corner ended outside it along the diagonal or an axis; a pole met
	-- face on, along the facing)
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	-- (facing Z the box spans x -1..1, z -0.5..0.5 (turnBox 0.925 / 0.425): a pole whose corner reaches 0.5 into it)
	part("Pole", Vector3.new(0.5, 10, 0.5), Vector3.new(0.925 + 0.25 - 0.5, Y + 5, 0.425 + 0.25 - 0.5))
	local sw = { { t = 0, face = X } }
	for k = 1, 8 do local a = k / 8 * math.pi / 2 sw[#sw + 1] = { t = 0.1 + k / 60, face = Vector3.new(math.cos(a), 0, math.sin(a)) } end
	local pts = run(still(Vector3.new(0, Y, 0)), { script = sw }, 0.5)
	local e = pts[#pts]
	check(e.X < -0.1 or e.Z < -0.1, string.format("out of the pole's corner: %.3f, %.3f", e.X, e.Z))
	check(math.sqrt(e.X * e.X + e.Z * e.Z) < 0.75, string.format("by the shortest way (%.3f)", math.sqrt(e.X * e.X + e.Z * e.Z)))
	clear()
end

section("walking along a wall: its friction slows the slide (3.40)")
do
	-- (live: walking into a long wall at 30 degrees slid 3.85 stud/s, not 16 x sin 30 = 8)
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	part("Wall", Vector3.new(1, 10, 60), Vector3.new(2.5, Y + 5, 0)) -- (face at x 2)
	local dir = Vector3.new(math.cos(math.rad(30)), 0, math.sin(math.rad(30)))
	local pts = run(still(Vector3.new(0.95, Y, 0)), { script = { { t = 0, move = dir } } }, 0.6)
	local n = #pts
	local vz = (pts[n].Z - pts[n - 6].Z) / (pts.t[n] - pts.t[n - 6])
	check(vz > 4 and vz < 6.5, string.format("slid at %.2f stud/s (no friction: 8)", vz))
	clear()
end

section("a truss the facing rays see past a plain part in front is grabbed (3.40)")
do
	-- (live, the end of a squeeze round a pole: the look-ahead met the pole beside the truss, the rays along the facing
	-- met the truss within reach, and Roblox grabbed it)
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	part("Pole", Vector3.new(1, 10, 0.5), Vector3.new(3, Y + 5, -0.75)) -- (face at x 2.5, beside the body's right half)
	part("Truss", Vector3.new(2, 12, 2), Vector3.new(4, Y + 6, 0.5), "TrussPart") -- (face at x 3)
	local _, info = run(still(Vector3.new(0, Y, 0)), { script = { { t = 0, move = X, face = X } } }, 1.2)
	eq(info.climbed, true, "grabbed the truss")
	clear()
end

finish()
