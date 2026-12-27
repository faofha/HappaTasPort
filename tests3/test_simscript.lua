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

section("walked off an edge: held level when the floor rises that way, however little (3.5, live)")
do
	M.exactParts = true
	local p = part("Floor", Vector3.new(8, 1, 8), Vector3.new(0, Y - 0.5, 0))
	local function off(tilt, dir, want)
		p.CFrame = CFrame.new(0, Y - 0.5, 0) * CFrame.Angles(0, 0, tilt)
		local n = p.CFrame.UpVector
		local st = start(dir * 3, dir)
		st.pos = Vector3.new(st.pos.X, Y + (body.ground or 3) + dir.X * 3 * math.tan(tilt), st.pos.Z)
		st.vel = (dir - n * dir:Dot(n)).Unit * 16
		st.floorNormal = n
		local pts, info = run(st, { move = dir }, 0.4)
		-- (how far below the walk's line it is 0.1 s past the edge)
		local out, last = 0, nil
		for i = 1, #pts do
			local along = pts[i]:Dot(dir)
			if along > 5.9 and not last then last = pts[i] end
		end
		return last and last.Y - (Y + (body.ground or 3) + last:Dot(dir) * dir.X * math.tan(tilt)) or 99
	end
	check(math.abs(off(1.3e-5, X)) < 0.05, "up a millionth of a slope: level (" .. off(1.3e-5, X) .. ")")
	check(off(1.3e-5, -X) < -0.2, "down it: falls at once (" .. off(1.3e-5, -X) .. ")")
	check(off(0, X) < -0.2, "exactly flat: falls at once (" .. off(0, X) .. ")")
	check(off(0.2, Z) < -0.2, "along a slope: falls at once (" .. off(0.2, Z) .. ")")
	M.exactParts = nil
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
	-- (3.5: live 9 of 9 flicks of 0.35 - 0.55 into a wall were pushed out within 3 frames, here to x -0.501 .. -0.505)
	check(math.abs(deep[#deep].X + 0.503) < 0.07, "flicked 0.475 into it: out as live (3.5), x " .. string.format("%.3f", deep[#deep].X))
	-- (3.40: the same turn swept over 8 frames: out at every step of it)
	local sweep = { { t = 0, face = X } }
	for k = 1, 8 do local a = k / 8 * math.pi / 2 sweep[#sweep + 1] = { t = 0.1 + k / 60, face = Vector3.new(math.cos(a), 0, math.sin(a)) } end
	local swept = run(still(Vector3.new(0, Y, 0)), { script = sweep }, 0.5)
	-- (3.5: live to x -0.617, 3 of 3: the corner that sweeps past pushes it further than the flat side)
	check(math.abs(swept[#swept].X + 0.617) < 0.07, "swept 0.475 into it: out as live (3.5), x " .. string.format("%.3f", swept[#swept].X))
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

section("a jump under a low ceiling does nothing (live: dead up to 3.10 over the root, a jump from 3.20)")
do
	for _, c in ipairs({ { 3.0, true }, { 3.1, true }, { 3.2, false }, { 4, false } }) do
		clear()
		part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
		part("Lid", Vector3.new(80, 1, 80), Vector3.new(0, Y + 3 + c[1] + 0.5, 0))
		local pts = run(start(Vector3.new(0, Y, 0), X), { move = X, jump = true, script = { { t = 0, dir = X, jump = true, tap = true } } }, 0.5)
		local up = 0
		for _, q in ipairs(pts) do up = math.max(up, q.Y - Y - 3) end
		check((up < 0.05) == c[2], c[1] .. " studs: " .. (c[2] and "stays down" or "jumps") .. " (rise " .. up .. ")")
	end
	clear()
end

section("a climb on a ledge ends when the game's ladder rule ends it (3.5)")
do
	-- (live, a 2 stud thick ledge over an opening: let go with the root 0.27 over its top, 0.3 more, then down: it hung there
	-- while the sim had stood up on top)
	for _, c in ipairs({ { 1, true }, { 2, false } }) do
		clear()
		part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
		part("Ledge", Vector3.new(40, c[1], 20), Vector3.new(21.2, Y + 9.5 - c[1] / 2, 0)) -- (its face at x 1.2, its top 9.5 up)
		local pts, info = run(still(Vector3.new(0.4, Y, 0)), { script = { { t = 0, face = X, tap = true }, { t = 0.2, move = X, face = X } } }, 1.4)
		local up = 0
		for _, q in ipairs(pts) do up = math.max(up, q.Y - Y - 9.5) end
		check(info.climbed, c[1] .. " thick: grabbed")
		if c[2] then
			check(up > 1.2 and pts[#pts].Y > Y + 11.5, string.format("%d thick: over it, on top (%.2f)", c[1], up))
		else
			check(up > 0.2 and up < 0.8 and pts[#pts].Y < Y + 11.5, string.format("%d thick: not over it (%.2f)", c[1], up))
		end
	end
	clear()
end

section("a ladder of 2 stud thick bars: the torso stays in front of them, the head clears the next bar (3.5)")
do
	-- (live, bars of 1 with gaps of 1, their face at x 167.18: grabbed at a jump's height, held 0.53 out, up past bar after
	-- bar at 8 - 16 stud/s; the sim's body went in to 0.33 and hung under the next bar for good)
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	part("Wall", Vector3.new(2, 9, 16), Vector3.new(2.2, Y + 4.5, 0))
	for k = 0, 4 do part("Bar" .. k, Vector3.new(2, 1, 16), Vector3.new(2.2, Y + 10.5 + 2 * k, 0)) end
	local st = still(Vector3.new(-0.3, Y, 0))
	local pts, info = run(st, { script = { { t = 0, face = X, tap = true }, { t = 0.2, move = X, face = X } } }, 1.6)
	local up, near = 0, 9
	for i, q in ipairs(pts) do up = math.max(up, q.Y - 3 - Y); if pts.t[i] > 0.4 and q.Y - 3 - Y < 13 then near = math.min(near, 1.2 - q.X) end end
	check(info.climbed, "grabbed")
	check(near > 0.45 and near < 0.6, string.format("held in front of the bars (%.2f out)", near))
	check(up > 14, string.format("up the bars (%.2f)", up))
	-- (heading for a point the body reaches while climbing: it keeps going up, as the follower does)
	local pts2, info2 = run(st, { script = { { t = 0, face = X, tap = true }, { t = 0.2, toward = Vector3.new(0.68, Y, 0), face = X } } }, 1.6)
	local up2 = 0
	for _, q in ipairs(pts2) do up2 = math.max(up2, q.Y - 3 - Y) end
	check(info2.climbed and up2 > 14, string.format("up them past the point too (%.2f)", up2))
	clear()
end

-- (live 2026-12-23, 34 runs off a ledge: the keys changed on the last frame with a floor went on steering in the air (143),
-- changed one frame later or more they did nothing, the speed stayed 16.00 until it fell (0.125 s off the floor))
section("3.5: off an edge the last floor frame's keys go on until it falls")
do
	part("Ledge", Vector3.new(8, 1, 40), Vector3.new(-4, Y - 0.5, 0)) -- (its edge at x 0)
	local function fine(script, st, t) return Sim.run(st or start(Vector3.new(-2, Y, 0), X), { script = script }, E.trajectory:world(), { time = t or 0.6, every = 1 / 240 }) end
	local plain = fine({ { t = 0, move = X } })
	local off
	for i = 2, #plain do if plain[i].Y < plain[i - 1].Y - 1e-6 then off = i break end end
	check(off ~= nil and plain[off].X > 0.3 and plain[off].X < 1, "off the edge at x " .. tostring(off and plain[off].X))
	local tOff = plain.t[off] -- (the first step that falls ends here)
	local function vx(pts, i) return (pts[i].X - pts[i - 1].X) * 240 end
	for _, c in ipairs({ { "turned round", -X }, { "let go" }, { "sideways", Z } }) do
		-- (one frame past the edge)
		local pts = fine({ { t = 0, move = X }, { t = tOff + 1 / 60, move = c[2] } })
		local kept, z = 0, 0
		for i = off + 1, #pts do
			if math.abs(vx(pts, i) - 16) < 0.01 then kept = i - off else break end
		end
		for i = off + 1, off + 28 do z = math.max(z, math.abs(pts[i].Z)) end
		check(kept >= 26 and kept <= 33, c[1] .. ": 16 kept for 0.11 - 0.14 s off the floor (" .. kept / 240 .. " s)")
		check(z < 0.01, c[1] .. ": nothing sideways meanwhile")
		local i = off + kept + 6
		local a = (Vector3.new(pts[i + 1].X - pts[i].X, 0, pts[i + 1].Z - pts[i].Z) - Vector3.new(pts[i].X - pts[i - 1].X, 0, pts[i].Z - pts[i - 1].Z)).Magnitude * 240 * 240
		check(math.abs(a - 143) < 2, c[1] .. ": falling it steers again (" .. a .. ")")
	end
	-- (turned round while a floor is still there: that goes on in the air)
	local early = fine({ { t = 0, move = X }, { t = tOff - 2 / 60, move = -X } }, start(Vector3.new(-2, Y, 0), X))
	check(early[#early].X < plain[#plain].X - 3, "turned round before the edge: it comes back (" .. early[#early].X .. ")")
	clear()
end

section("3.5: off an edge a body still turning goes on turning as it did")
do
	part("Ledge", Vector3.new(8, 1, 40), Vector3.new(-4, Y - 0.5, 0))
	local function look(script, t)
		local _, info = Sim.run(start(Vector3.new(-1, Y, 0), X), { script = script }, E.trajectory:world(), { time = t, every = 1 / 60 })
		return math.deg(math.atan2(-info.look.Z, info.look.X))
	end
	-- (off the edge at about 0.09 s)
	check(math.abs(look({ { t = 0, move = X }, { t = 0.15, move = Z } }, 0.2)) < 0.01, "keys sideways past the edge: it doesn't turn")
	check(math.abs(look({ { t = 0, move = X }, { t = 0.15, move = Z } }, 0.4)) > 10, "falling it does")
	-- (turned sideways on the last frame with a floor, let go of after: Roblox goes on turning it by the angle left then)
	local way = (X + Z).Unit
	local on = look({ { t = 0, move = X }, { t = 0.083, move = way }, { t = 0.12 } }, 0.2)
	local off = look({ { t = 0, move = X }, { t = 0.083, move = way }, { t = 0.12, move = way } }, 0.2)
	check(math.abs(on) > 10 and math.abs(on - off) < 1e-6, "turning already: the same turn with or without the keys (" .. on .. ", " .. off .. ")")
	clear()
end

section("3.5: just let go of a ladder: the keys steer without a floor too")
do
	part("Ledge", Vector3.new(8, 1, 40), Vector3.new(-4, Y - 0.5, 0))
	local st = start(Vector3.new(-2, Y, 0), X)
	st.cameFrom = "Climbing"
	local pts = Sim.run(st, { script = { { t = 0, move = X }, { t = 0.2, move = -X } } }, E.trajectory:world(), { time = 0.28, every = 1 / 240 })
	local n = #pts
	check((pts[n].X - pts[n - 1].X) * 240 < 10, "it brakes (" .. (pts[n].X - pts[n - 1].X) * 240 .. ")")
	clear()
end

section("3.5: started in the air, still Running: the walk it left the floor with, or the speed it has")
do
	local function air(more)
		local st = start(Vector3.new(0, Y, 0), X)
		st.onFloor, st.offTime, st.floorNormal = false, 0.02, nil
		for k, v in pairs(more or {}) do st[k] = v end
		local pts = Sim.run(st, { move = -X }, E.trajectory:world(), { time = 0.08, every = 1 / 240 })
		return (pts[#pts].X - pts[#pts - 1].X) * 240
	end
	check(math.abs(air() - 16) < 0.01, "the speed kept (" .. air() .. ")")
	check(math.abs(air({ walkKept = Vector3.zero }) - (16 - 143 * 0.08)) < 1, "let go before the edge: it brakes on (" .. air({ walkKept = Vector3.zero }) .. ")")
end

finish()
