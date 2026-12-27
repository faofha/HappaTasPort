-- needs: ui
-- ================================================================================================
-- TASpectrum, V3.1: Show Trajectory (like Geometry Dash's mods): green = what the held keys do, red = what a jump
-- now does, predicted ahead by TASpectrum's copy of the measured movement rules (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("settings")
do
	local st, tt, si = Settings.byKey.showTrajectory, Settings.byKey.trajectoryTime, Settings.byKey.showTrajectoryIn
	check(st ~= nil and st.default == 0, "Show Trajectory, off by default")
	check(tt ~= nil and tt.default == 1 and tt.min == 0.1 and tt.max == 5, "Trajectory Time: 1 s, 0.1 - 5")
	check(si ~= nil and si.kind == "multi" and si.default == "Idle,Create,Test", "Show Trajectory In: Idle, Create and Test")
	eq(st and st.section, "Trajectory", "in a Trajectory section")
	s:set("interface", "Tasability")
	M.steps(2)
	ui.compact:showTab("settings")
	M.steps(1)
	local rows = ui.compact.settingsPage.rows
	check(rows.showTrajectory ~= nil and rows.trajectoryTime ~= nil and rows.showTrajectoryIn ~= nil, "Tasability's SETTINGS page has the three rows")
	s:set("interface", "HappaTAS")
	M.steps(2)
	local cr = ui.classic.settingsRows
	check(cr.showTrajectory ~= nil and cr.trajectoryTime ~= nil, "TASpectrum has Show Trajectory and Trajectory Time")
	check(cr["showTrajectoryIn:Idle"] ~= nil and cr["showTrajectoryIn:Create"] ~= nil and cr["showTrajectoryIn:Test"] ~= nil, "and a switch per mode, Test too")
	s:set("interface", "Tasability")
	M.steps(2)
end

-- ------------------------------------------------------------------------------------------------ the predictor
local Sim = __T3("world/trajectory/sim")
local LIVE_JUMP_SCALE, LIVE_CLIMB_JUMP_SCALE = Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE
Sim.JUMP_SCALE = 1 -- (the mock controller pushes to JumpPower; live Roblox pushes 1.06 x, measured)
Sim.CLIMB_JUMP_SCALE = 1
local hrp, hum = E.char.hrp, E.char.hum
M.humanoidPhysics = true
M.robloxController = true
M.floorY = 0
M.floorEdgeX = 40
M.floorEdgeFoot = 0.45 -- (live: the body stands on the edge until the root is 0.45 past it)
local world = Instance.new("Folder")
world.Name = "TrajWorld"
world.Parent = workspace
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = world
	return p
end
-- (the floor the mock character walks on: top at M.floorY, ending at x = M.floorEdgeX)
part("Floor", Vector3.new(400, 1, 400), Vector3.new(40 - 200, -0.5, 0))
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { E.char.model }
local W = {
	ray = function(o, d)
		local r = workspace:Raycast(o, d, params)
		return r and { pos = r.Position, normal = r.Normal } or nil
	end,
	cast = function(cf, size, d)
		local r = workspace:Blockcast(cf, size, d, params)
		return r and { pos = r.Position, normal = r.Normal, dist = r.Distance } or nil
	end,
}
local function place(p, v)
	M.resetRobloxController()
	hum:ChangeState(Enum.HumanoidStateType.Running)
	hrp.CFrame = CFrame.new(p)
	hrp.AssemblyLinearVelocity = v or Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hum:Move(Vector3.zero)
	hum.Jump = false
end
local function startNow(extra)
	local v = hrp.AssemblyLinearVelocity
	local onFloor = hrp.Position.Y <= M.floorY + 3 + 1e-6 and v.Y <= 1e-9 and hrp.Position.X < M.floorEdgeX
	local st = { pos = hrp.Position, vel = v, onFloor = onFloor, offTime = onFloor and 0 or 1, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = hum.WalkSpeed, jumpSpeed = hum.JumpPower, maxSlope = 89, gravity = workspace.Gravity,
		cf = CFrame.new() }
	for k, x in pairs(extra or {}) do st[k] = x end
	return st
end
-- the prediction against the mock character for `time`: the worst distance between a predicted point and where
-- the root really was then (points every 1/30 s; the mock stepped one physics step (1/240 s) at a time, as Roblox
-- checks the floor every step: the mock only checks it at a frame start)
local function compare(st, input, time)
	-- (a point every step, compared every 1/30 s: the line also has points around a landing since PR 1)
	local pts = Sim.run(st, input, W, { time = time, every = 1 / 240 })
	local worst = 0
	for k = 9, #pts, 8 do
		for _ = 1, 8 do M.step(1 / 240) end
		local d = (pts[k] - hrp.Position).Magnitude
		if d > worst then worst = d end
	end
	return worst, pts
end
key(Enum.KeyCode.One)
M.steps(2)

section("predictor: standing")
place(Vector3.new(0, 3, 0))
M.steps(2)
do
	local pts = Sim.run(startNow(), { move = Vector3.zero, jump = false }, W, { time = 1, every = 1 / 30 })
	eq(#pts, 31, "a point every 1/30 s for 1 s, and the start")
	local far = 0
	for _, p in ipairs(pts) do far = math.max(far, (p - pts[1]).Magnitude) end
	check(far < 1e-6, "all at the start (" .. far .. ")")
end

section("predictor: walking")
place(Vector3.new(0, 3, 0))
M.steps(2)
hum:Move(Vector3.new(1, 0, 0))
do
	local worst = compare(startNow(), { move = Vector3.new(1, 0, 0), jump = false }, 1)
	check(worst < 0.002, "on the real walk (the same rules as the measured controller: " .. worst .. ")")
end

section("predictor: a jump")
place(Vector3.new(-60, 3, 0))
M.steps(2)
hum:Move(Vector3.new(1, 0, 0))
M.steps(10)
hum.Jump = true
M.step(1 / 60) -- (the mock turns the state Jumping after this frame's steps: the push starts on the next one)
do
	-- (to just before the landing: the mock character has no landing sink, the line does since PR 1)
	local worst = compare(startNow({ jumping = true, onFloor = true }), { move = Vector3.new(1, 0, 0), jump = false }, 0.52)
	check(worst < 0.05, "within 0.05 studs of the real jump, up to the landing (" .. worst .. ")")
end

section("predictor: walking off the edge")
place(Vector3.new(30, 3, 0))
M.steps(2)
hum:Move(Vector3.new(1, 0, 0))
M.steps(2)
do
	local worst = compare(startNow(), { move = Vector3.new(1, 0, 0), jump = false }, 1.2)
	-- (0.06: the mock looks for the floor before a step moves, the predictor after: on the edge that is part of a step)
	check(worst < 0.06, "within 0.06 studs of the real fall (" .. worst .. ")")
end

section("predictor: coyote time")
check(Sim.canJump({ onFloor = false, offTime = 0.1, jumping = false }), "a jump 0.1 s off the floor")
check(not Sim.canJump({ onFloor = false, offTime = 0.14, jumping = false }), "none 0.14 s off it")
check(Sim.canJump({ onFloor = true, offTime = 0, jumping = false }), "on the floor")
check(not Sim.canJump({ onFloor = false, offTime = 0.05, jumping = true }), "not while a jump is going on")
do
	-- (a held jump in the air: it starts inside coyote time, once, not after it)
	local base = { pos = Vector3.new(0, 50, 0), vel = Vector3.zero, onFloor = false, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2 }
	local none = { ray = function() return nil end, cast = function() return nil end }
	base.offTime = 0.05
	local pts, info = Sim.run(base, { move = Vector3.zero, jump = true }, none, { time = 0.5, every = 1 / 30 })
	check(info.jumped and pts[2].Y > 50, "held 0.05 s off the floor: it jumps (" .. pts[2].Y .. ")")
	local apex = -math.huge
	for _, p in ipairs(pts) do apex = math.max(apex, p.Y) end
	check(apex < 50 + 7.5, "once, not again in the air (apex " .. apex .. ")")
	base.offTime = 0.2
	local _, info2 = Sim.run(base, { move = Vector3.zero, jump = true }, none, { time = 0.5, every = 1 / 30 })
	check(not info2.jumped, "held 0.2 s off the floor: no jump")
end

section("predictor: a tap (one jump, the red line)")
do
	local st = startNow({ pos = Vector3.new(-60, 3, 0), vel = Vector3.zero, onFloor = true })
	local pts, info = Sim.run(st, { move = Vector3.zero, tap = true }, W, { time = 1.5, every = 1 / 30 })
	check(info.jumped, "it jumps")
	local ups = 0
	-- (a rise of more than 0.05 between points: the settle back up after the landing sink is slower)
	for k = 2, #pts do if pts[k].Y > pts[k - 1].Y + 0.05 and (k == 2 or pts[k - 1].Y <= pts[k - 2].Y + 0.05) then ups = ups + 1 end end
	eq(ups, 1, "once: it lands and stays down")
	check(math.abs(pts[#pts].Y - 3) < 1e-6, "on the floor at the end (" .. pts[#pts].Y .. ")")
	local st2 = startNow({ pos = Vector3.new(-60, 40, 0), vel = Vector3.zero, onFloor = false, offTime = 1 })
	local _, info2 = Sim.run(st2, { move = Vector3.zero, tap = true }, W, { time = 1, every = 1 / 30 })
	check(not info2.jumped, "no tap jump in the air past coyote time")
end

section("predictor: a wall")
local wall = part("Wall", Vector3.new(2, 20, 40), Vector3.new(-80, 10, 0))
do
	local st = startNow({ pos = Vector3.new(-90, 3, 0), vel = Vector3.zero, onFloor = true })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0), jump = false }, W, { time = 1.5, every = 1 / 30 })
	local face = -81
	local maxX = -math.huge
	for _, p in ipairs(pts) do maxX = math.max(maxX, p.X) end
	-- (the body turns to the move direction like Roblox's AutoRotate: the torso meets the wall with the root 0.39 - 0.48
	-- from it, live: Roblox's contacts let the 1 stud deep box in a little; the predictor uses 0.425)
	check(maxX <= face - 0.425 + 0.01 and maxX > face - 0.425 - 0.05, "stops at the wall face, torso turned to it (" .. maxX .. ")")
	local diag = Vector3.new(1, 0, 1).Unit
	local pts2 = Sim.run(st, { move = diag, jump = false }, W, { time = 1.5, every = 1 / 30 })
	local last = pts2[#pts2]
	check(last.X <= face - 0.3 and last.Z > 10, "a diagonal walk slides along it (" .. tostring(last) .. ")")
end
wall:Destroy()

section("predictor: fewer wall checks, the same line")
do
	local wall2 = part("Wall2", Vector3.new(2, 20, 40), Vector3.new(-80, 10, 0))
	local st = startNow({ pos = Vector3.new(-95, 3, 0), vel = Vector3.zero, onFloor = true })
	local c0 = M.casts
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 1).Unit, jump = false }, W, { time = 1.5, every = 1 / 30 })
	local used = M.casts - c0
	Sim.CLEAR = 0 -- (no clear distance: a check every step)
	local c1 = M.casts
	local ref = Sim.run(st, { move = Vector3.new(1, 0, 1).Unit, jump = false }, W, { time = 1.5, every = 1 / 30 })
	local every = M.casts - c1
	Sim.CLEAR = nil
	local worst = 0
	for k = 1, #ref do worst = math.max(worst, (pts[k] - ref[k]).Magnitude) end
	check(worst < 1e-6, "the same line as checking every step (" .. worst .. ")")
	check(used < every / 2, "with far fewer wall checks (the open part; pressed against the wall every step still meets it: " .. used .. " vs " .. every .. ")")
	wall2:Destroy()
end

section("predictor: slopes")
do
	local function slopeWorld(deg)
		local n = Vector3.new(-math.sin(math.rad(deg)), math.cos(math.rad(deg)), 0)
		return {
			-- (a plane through the origin with normal n)
			ray = function(o, d)
				local den = n:Dot(d)
				if math.abs(den) < 1e-9 then return nil end
				local t = -n:Dot(o) / den
				if t < 0 or t > 1 then return nil end
				return { pos = o + d * t, normal = n }
			end,
			cast = function() return nil end,
		}
	end
	local st = startNow({ pos = Vector3.new(0, 3, 0), vel = Vector3.zero, onFloor = true, maxSlope = 89 })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0), jump = false }, slopeWorld(30), { time = 1, every = 1 / 30 })
	local last = pts[#pts]
	-- (V3.13: the hip spring lags a rising floor by KD x rise / KP: 110 x 8 / 3011 = 0.29 under the straight-down rest;
	-- live the root sat 0.31 under it on a 30 degree wedge)
	check(last.X > 10 and math.abs(last.Y - (last.X * math.tan(math.rad(30)) + 3 - 0.31)) < 0.1, "a 30 degree slope is walked up, 0.31 under the rest as live (" .. tostring(last) .. ")")
	-- (Roblox walks along the surface at the walk speed: across, that is walk speed x cos(slope); live on an 18 degree
	-- wedge the line drifted 0.7 studs ahead in 0.8 s without it)
	local across = (pts[#pts].X - pts[#pts - 3].X) / (3 / 30)
	check(math.abs(across - 16 * math.cos(math.rad(30))) < 0.3, "across the slope at walk speed x cos 30 (" .. across .. ")")
	st.maxSlope = 45
	local pts2 = Sim.run(st, { move = Vector3.new(1, 0, 0), jump = false }, slopeWorld(60), { time = 1, every = 1 / 30 })
	check(pts2[#pts2].Y < 3, "a 60 degree slope with Max Slope 45 cannot be walked up: it slides down (" .. tostring(pts2[#pts2]) .. ")")
end

section("3.17: Hip Height and Max Slope (live)")
do
	local UPV = Vector3.yAxis
	local flatW = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			return { pos = o + d * tt, normal = UPV }
		end,
		cast = function() return nil end,
	}
	-- (the floor y = 0 up to x0, then a slope rising toward +X at deg)
	local function rampW(deg, x0)
		local n = Vector3.new(-math.sin(math.rad(deg)), math.cos(math.rad(deg)), 0)
		local origin = Vector3.new(x0, 0, 0)
		return {
			ray = function(o, d)
				local best = nil
				if math.abs(d.Y) > 1e-9 then
					local tt = -o.Y / d.Y
					local p = o + d * tt
					if tt >= 0 and tt <= 1 and p.X < x0 then best = { pos = p, normal = UPV, t = tt } end
				end
				local den = n:Dot(d)
				if math.abs(den) > 1e-9 then
					local tt = -n:Dot(o - origin) / den
					local p = o + d * tt
					if tt >= 0 and tt <= 1 and p.X >= x0 and (not best or tt < best.t) then best = { pos = p, normal = n, t = tt } end
				end
				return best
			end,
			cast = function() return nil end,
		}
	end
	local function st(extra)
		local s0 = { pos = Vector3.new(0, 3, 0), vel = Vector3.zero, onFloor = true, offTime = 0, jumping = false, ground = 3,
			box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2, cf = CFrame.new() }
		for k, x in pairs(extra or {}) do s0[k] = x end
		return s0
	end
	-- (live R6, Hip Height 2: the root stays 5 over the floor standing and walking; the line dropped to 3)
	local idle = Sim.run(st({ pos = Vector3.new(0, 5, 0), ground = 5 }), { move = Vector3.zero, jump = false }, flatW, { time = 1, every = 1 / 30 })
	near(idle[#idle].Y, 5, 0.05, "Hip Height 2, standing: the line stays 5 over the floor")
	local walk = Sim.run(st({ pos = Vector3.new(0, 5, 0), ground = 5 }), { move = Vector3.new(1, 0, 0), jump = false }, flatW, { time = 1, every = 1 / 30 })
	local lowest = math.huge
	for _, p in ipairs(walk) do lowest = math.min(lowest, p.Y) end
	check(lowest > 4.9 and walk[#walk].X > 14, string.format("walking: still 5 over it (lowest %.2f, x %.2f)", lowest, walk[#walk].X))
	-- (live, Hip Height 4: a fall from 12 over the rest ends at rest 7 over the floor, not 3)
	local fall = Sim.run(st({ pos = Vector3.new(0, 19, 0), ground = 7, onFloor = false, offTime = 1 }), { move = Vector3.zero, jump = false }, flatW, { time = 1.5, every = 1 / 30 })
	near(fall[#fall].Y, 7, 0.1, "Hip Height 4: a fall lands 7 over the floor")
	-- (live, Max Slope 89: 50 and 65 degree wedges are walked up, 68 stalls part way, 69 and 70 stop at the foot)
	local w50 = Sim.run(st(), { move = Vector3.new(1, 0, 0), jump = false }, rampW(50, 10), { time = 1.5, every = 1 / 30 })
	check(w50[#w50].Y > 8, "a 50 degree slope is walked up (" .. tostring(w50[#w50]) .. ")")
	local w65 = Sim.run(st(), { move = Vector3.new(1, 0, 0), jump = false }, rampW(65, 10), { time = 1.5, every = 1 / 30 })
	check(w65[#w65].Y > 8, "a 65 degree slope too (" .. tostring(w65[#w65]) .. ")")
	local w70 = Sim.run(st(), { move = Vector3.new(1, 0, 0), jump = false }, rampW(70, 10), { time = 1.5, every = 1 / 30 })
	check(w70[#w70].Y < 5, "a 70 degree one is not (" .. tostring(w70[#w70]) .. ")")
	local w60 = Sim.run(st({ maxSlope = 50 }), { move = Vector3.new(1, 0, 0), jump = false }, rampW(60, 10), { time = 1.5, every = 1 / 30 })
	check(w60[#w60].Y < 5, "Max Slope 50: a 60 degree one is not (" .. tostring(w60[#w60]) .. ")")
	-- (live, Max Slope 30, walking into a 40 degree wedge: it stopped 0.41 past the foot, 3.40 up, and stayed there)
	local w40 = Sim.run(st({ maxSlope = 30 }), { move = Vector3.new(1, 0, 0), jump = false }, rampW(40, 10), { time = 1.5, every = 1 / 30 })
	local far = 0
	for k = 25, #w40 do far = math.max(far, w40[k].X) end
	check(far < 10.8 and w40[#w40].Y < 3.8, string.format("Max Slope 30 into a 40 degree slope: stops at its foot (furthest %.2f, end %s)", far, tostring(w40[#w40])))
	-- (live: standing on a 30 degree slope, Max Slope 20, let go: 10.36 down across in 0.49 s, the root 3.0 - 3.1 over it)
	local a = math.rad(30)
	local n30 = Vector3.new(-math.sin(a), math.cos(a), 0)
	local slope = rampW(30, -1000)
	local function slide(mv)
		local pts = Sim.run(st({ maxSlope = 20, floorNormal = n30, pos = Vector3.new(0, 1000 * math.tan(a) + 3, 0) }), { move = mv, jump = false }, slope, { time = 0.5, every = 1 / 240 })
		local last = pts[#pts]
		local over = last.Y - (last.X + 1000) * math.tan(a)
		return last, over
	end
	local want = -0.5 * 196.2 * math.sin(a) * math.cos(a) * 0.25
	local p0, over0 = slide(Vector3.zero)
	check(math.abs(p0.X - want) < 0.8, string.format("Max Slope 20 on 30 degrees: slides down (%.2f across, %.2f expected)", p0.X, want))
	check(over0 > 2.8 and over0 < 3.3, string.format("the root kept about 3 over it (%.2f)", over0))
	local p1 = slide(Vector3.new(1, 0, 0))
	check(math.abs(p1.X - p0.X) < 0.3, string.format("walking up it slides the same (%.2f vs %.2f)", p1.X, p0.X))
	-- (3.18, live R6: a jump keeps the floor sensor's standing reach while it still sees the floor. Hip Height 10, 25
	-- and 50: "Landed" at 0.27 - 0.28 s, at the top of the jump (7.27 up), and back on the rest height by 0.5 s; the line
	-- drew the whole arc, landing at 0.6 s)
	Sim.JUMP_SCALE = 1.06 -- (the live push, for these live numbers)
	local function jumpAt(hh, tt)
		local pts = Sim.run(st({ pos = Vector3.new(0, 3 + hh, 0), ground = 3 + hh }), { move = Vector3.zero, tap = true }, flatW, { time = 1, every = 1 / 240 })
		local top, bi, bd = -math.huge, 1, math.huge
		for k, q in ipairs(pts) do top = math.max(top, q.Y); local d = math.abs(pts.t[k] - tt) if d < bd then bi, bd = k, d end end
		return top, pts[bi].Y
	end
	for _, hh in ipairs({ 10, 25, 50 }) do
		local top, y = jumpAt(hh, 0.5)
		near(top, 3 + hh + 7.27, 0.3, "Hip Height " .. hh .. ": the jump still goes 7.27 up")
		near(y, 3 + hh, 0.6, "Hip Height " .. hh .. ": landed at the top, back on the rest height at 0.5 s")
	end
	local top0, y0 = jumpAt(0, 0.45)
	check(y0 > 7, string.format("Hip Height 0: the jump still comes down the whole arc (%.2f at 0.45 s)", y0))
	Sim.JUMP_SCALE = 1
end

-- ------------------------------------------------------------------------------------------------ phase 2: kit effects
-- (a made-up world: a floor at y = 0, its x 10..14 strip a bounce pad; a pad wall at x = 20 (its face at 19);
-- the floor at z >= 100 a conveyor moving +Z at 10)
local FLOOR, PAD, SIDEPAD, BELT = {}, {}, {}, {}
local effects = {
	[PAD] = { kind = "bounce", power = 100 },
	[SIDEPAD] = { kind = "bounce", power = 100 },
	[BELT] = { kind = "conveyor", vel = Vector3.new(0, 0, 10) },
}
local function kitWorld(relative)
	return {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local t = -o.Y / d.Y
			if t < 0 or t > 1 then return nil end
			local p = o + d * t
			local part = FLOOR
			if p.X >= 10 and p.X <= 14 then part = PAD end
			if p.Z >= 100 then part = BELT end
			return { pos = p, normal = Vector3.yAxis, part = part }
		end,
		cast = function(cf, size, d)
			local o = cf.Position
			local half = 0.5 -- (the turned box's depth along +X)
			if d.X <= 0 then return nil end
			local face = 19 - half
			if o.X > face or o.X + d.X < face then return nil end
			local t = (face - o.X) / d.X
			return { pos = o + d * t, normal = Vector3.new(-1, 0, 0), dist = d.Magnitude * t, part = SIDEPAD }
		end,
		effect = function(part)
			local e = effects[part]
			if e and e.kind == "bounce" and relative then return { kind = "bounce", power = 100, relative = relative } end
			return e
		end,
	}
end
local function base(extra)
	local st = { pos = Vector3.new(0, 3, 0), vel = Vector3.zero, onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2 }
	for k, v in pairs(extra or {}) do st[k] = v end
	return st
end
local function top(pts, from)
	local m = -math.huge
	for k = from or 1, #pts do m = math.max(m, pts[k].Y) end
	return m
end

section("phase 2: a bounce pad from above")
do
	local pts = Sim.run(base({ pos = Vector3.new(12, 20, 0), onFloor = false, offTime = 1 }), { move = Vector3.zero }, kitWorld(), { time = 1.6, every = 1 / 30 })
	local up = top(pts) -- (it starts at 20, below the bounce's top)
	local want = 3 + 100 * 100 / (2 * 196.2)
	check(math.abs(up - want) < 0.5, "it bounces as high as Power 100 gives (" .. up .. " vs " .. want .. ")")
end

section("phase 2: a bounce pad from the side")
do
	local pts = Sim.run(base({ pos = Vector3.new(15, 3, 0) }), { move = Vector3.new(1, 0, 0) }, kitWorld(), { time = 0.6, every = 1 / 30 })
	check(top(pts) > 10, "touching the pad wall bounces too (" .. top(pts) .. ")")
end

section("phase 2: a relative pad")
do
	local pts = Sim.run(base({ pos = Vector3.new(12, 6, 0), onFloor = false, offTime = 1 }), { move = Vector3.zero }, kitWorld(Vector3.new(40, 60, 0)), { time = 0.6, every = 1 / 30 })
	check(pts[#pts].X > 12 + 5, "pushed along -RightVector x Power (" .. pts[#pts].X .. ")")
end

section("phase 2: a conveyor")
do
	local pts = Sim.run(base({ pos = Vector3.new(0, 3, 100) }), { move = Vector3.zero }, kitWorld(), { time = 1, every = 1 / 30 })
	local z = pts[#pts].Z - 100
	check(math.abs(z - 10) < 0.3, "standing: carried at the belt speed (" .. z .. ")")
	local pts2 = Sim.run(base({ pos = Vector3.new(0, 3, 200) }), { move = Vector3.new(0, 0, -1) }, kitWorld(), { time = 0.5, every = 1 / 30 })
	local v = (pts2[#pts2].Z - pts2[#pts2 - 3].Z) / (3 / 30)
	check(math.abs(v - (-6)) < 0.3, "walking against it: 16 - 10 = 6 (" .. v .. ")")
	local pts3 = Sim.run(base({ pos = Vector3.new(0, 3, 100), vel = Vector3.new(0, 0, 10) }), { move = Vector3.zero, tap = true }, kitWorld(), { time = 0.4, every = 1 / 30 })
	local late = (pts3[13].Z - pts3[10].Z) / (3 / 30)
	check(math.abs(late) < 0.5, "jumped off: the belt speed fades in the air (" .. late .. ")")
end

-- (a launcher hitbox x 30..34, y 0..4, z -2..2: upright, Force 60; another one tilted at x 50..54)
local function launchWorld(up2)
	local w = kitWorld()
	w.launcher = function(pos)
		if pos.Y > 0 and pos.Y < 6 and math.abs(pos.Z) < 2.5 then
			if pos.X > 29 and pos.X < 35 then return { up = Vector3.yAxis, force = 60 } end
			if pos.X > 49 and pos.X < 55 then return { up = up2 or Vector3.new(0.6, 0.8, 0), force = 60 } end
		end
		return nil
	end
	return w
end

section("phase 2: a jump in a launcher")
do
	local pts, info = Sim.run(base({ pos = Vector3.new(32, 3, 0) }), { move = Vector3.zero, tap = true }, launchWorld(), { time = 1.2, every = 1 / 30 })
	-- (the kit polls for the launch once a frame and its push starts the frame after, about 0.05 s late; the jump key
	-- starts a normal jump meanwhile: live the real top was 21.4 - 22.2, 1 - 2 above a launch from the floor)
	local y2 = pts[2].Y -- (0.033 s: a normal jump rising)
	check(y2 > 3 + 1, "a normal jump during the kit's delay (" .. y2 .. ")")
	local v = (pts[6].Y - pts[5].Y) * 30 -- (0.13 - 0.17 s)
	check(math.abs(v - 60) < 1, "then 60 up (" .. v .. ")")
	local want = 3 + 60 * 0.125 + 60 * 60 / (2 * 196.2) + 1.5
	check(math.abs(top(pts) - want) < 1, "then gravity: top " .. top(pts) .. " vs " .. want)
	check(info.jumped, "it counts as the jump")
end

section("phase 2: a tap outside a launcher is a normal jump")
do
	local pts = Sim.run(base({ pos = Vector3.new(0, 3, 0) }), { move = Vector3.zero, tap = true }, launchWorld(), { time = 0.8, every = 1 / 30 })
	check(top(pts) < 3 + 7, "a normal jump's height (" .. top(pts) .. ")")
end

section("phase 2: a held jump into a launcher")
do
	local pts = Sim.run(base({ pos = Vector3.new(24, 3, 0) }), { move = Vector3.new(1, 0, 0), jump = true }, launchWorld(), { time = 1.5, every = 1 / 30 })
	check(top(pts) > 15, "launched when the body is inside (" .. top(pts) .. ")")
end

section("phase 2: a tilted launcher pushes along its up")
do
	local pts = Sim.run(base({ pos = Vector3.new(52, 3, 0) }), { move = Vector3.zero, tap = true }, launchWorld(), { time = 0.3, every = 1 / 30 })
	check(pts[#pts].X > 52 + 4, "all axes: it moves along X too (" .. pts[#pts].X .. ")")
	local pts2 = Sim.run(base({ pos = Vector3.new(32, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0), tap = true }, launchWorld(), { time = 0.3, every = 1 / 30 })
	check(math.abs((pts2[#pts2].X - 32) - 16 * 0.3) < 0.8, "upright: only Y is forced, walking goes on (" .. pts2[#pts2].X .. ")")
end

-- (a truss x 11..13, its face toward -X at x = 11, top at y = 20; the floor at y = 0)
local TRUSS = {}
local function trussWorld()
	return {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then
				-- (a sideways ray at the truss face x = 11, from y 0 to its top, 20)
				if d.X <= 0 or o.X > 11 or o.Y < 0 or o.Y > 20 then return nil end
				local t = (11 - o.X) / d.X
				if t > 1 then return nil end
				return { pos = o + d * t, normal = Vector3.new(-1, 0, 0), part = TRUSS, dist = d.Magnitude * t }
			end
			-- the truss top (x 11..13), then the floor
			for _, y in ipairs({ 20, 0 }) do
				local t = (y - o.Y) / d.Y
				if t >= 0 and t <= 1 then
					local p = o + d * t
					if y == 0 then return { pos = p, normal = Vector3.yAxis, part = FLOOR } end
					if p.X >= 11 and p.X <= 13 then return { pos = p, normal = Vector3.yAxis, part = TRUSS } end
				end
			end
			return nil
		end,
		cast = function(cf, size, d)
			local o = cf.Position
			if d.X <= 0 or o.Y - 1 >= 20 then return nil end
			local face = 11 - 0.5
			if o.X > face + 1e-6 or o.X + d.X < face then return nil end
			local t = (face - o.X) / d.X
			return { pos = o + d * t, normal = Vector3.new(-1, 0, 0), dist = d.Magnitude * t, part = TRUSS }
		end,
		effect = function(part) if part == TRUSS then return { kind = "truss", top = 20 } end return nil end,
	}
end

section("phase 2: walking into a truss climbs it")
do
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0) }), { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 1.5, every = 1 / 30 })
	local last = pts[#pts]
	check(last.X <= 10.6 and last.Y > 14 and last.Y < 18, "climbing up the face (" .. tostring(last) .. ")")
	local v = (pts[#pts].Y - pts[#pts - 3].Y) / (3 / 30)
	check(math.abs(v - 11.2) < 0.3, "at 0.7 x WalkSpeed (" .. v .. ")")
end

section("phase 2: the climb starts once the truss is in reach, before the body touches it (live)")
-- (V3.13, live 2026-11-30: facing a truss and walking at it, the grab came 0.90 out and the body climbed 0.70 - 0.90
-- from the face; touching it is 0.48 out)
do
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0) }), { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.6, every = 1 / 240 })
	local touch, up
	for k, p in ipairs(pts) do
		if not touch and p.X >= 10.48 then touch = k end
		if not up and p.Y > 3.001 then up = k end
	end
	check(up ~= nil and touch == nil, "climbing, never touching it (" .. tostring(touch) .. ", " .. tostring(up) .. ")")
	local out = 11 - pts[#pts].X
	check(out > 0.6 and out < 1.06, "it climbs 0.6 - 1.05 from the face (" .. string.format("%.2f", out) .. ")")
end

section("phase 2: the truss top")
do
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0) }), { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 2.4, every = 1 / 30 })
	local onTop = false
	for _, p in ipairs(pts) do if p.X > 11.2 and math.abs(p.Y - 23) < 0.05 then onTop = true end end
	check(onTop, "it steps over and stands on the top")
end

section("phase 2: hanging and climbing down")
do
	local st = base({ pos = Vector3.new(10.4, 10, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local pts = Sim.run(st, { move = Vector3.zero }, trussWorld(), { time = 0.5, every = 1 / 30 })
	check(math.abs(pts[#pts].Y - 10) < 1e-6, "no input: it hangs (" .. pts[#pts].Y .. ")")
	local pts2 = Sim.run(st, { move = Vector3.new(-1, 0, 0) }, trussWorld(), { time = 0.3, every = 1 / 30 })
	check(math.abs(pts2[#pts2].Y - (10 - 11.2 * 0.3)) < 0.2, "moving away: down at 11.2 (" .. pts2[#pts2].Y .. ")")
	local pts3 = Sim.run(st, { move = Vector3.new(-1, 0, 0) }, trussWorld(), { time = 1.5, every = 1 / 30 })
	check(math.abs(pts3[#pts3].Y - 3) < 0.05 and pts3[#pts3].X < 10.3, "and lets go at the floor, walking away (" .. tostring(pts3[#pts3]) .. ")")
end

section("phase 3: the three jumps off a truss (live, a lone truss: still, climbing up, climbing down)")
do
	local function jumpV(vy0)
		local st = base({ pos = Vector3.new(10.4, 10, 0), vel = Vector3.new(0, vy0, 0), onFloor = false, offTime = 1,
			climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
		local pts = Sim.run(st, { move = Vector3.zero, tap = true }, trussWorld(), { time = 0.05, every = 1 / 240 })
		return (pts[2] - pts[1]) * 240
	end
	-- (live: 1.0757 x JumpPower at 45 degrees, half the climbing speed moved from out to up; the tests run at JUMP_SCALE 1)
	local function want(vy0, scale)
		local n = Vector3.new(-1, 0, 0)
		return (n + Vector3.yAxis) * (50 * (scale or 1) / math.sqrt(2)) + (Vector3.yAxis - n) * (vy0 / 2)
	end
	-- (V3.13, live 2026-11-30: the push makes up only gravity's part along the jump, its part across it still acts on the
	-- push step: the first step's speed is that much lower, (0.41, 0.41) here; the flight then followed the game's within
	-- 0.04 - 0.19 stud, 0.4 before)
	local acrossG = (Vector3.yAxis - (Vector3.new(-1, 1, 0) / 2)) * (196.2 / 240)
	for _, c in ipairs({ { 0, "still: 45 degrees" }, { 11.2, "climbing up: steeper" }, { -11.2, "climbing down: flatter" } }) do
		local got, w = jumpV(c[1]), want(c[1]) - acrossG
		check((got - w).Magnitude < 0.5, c[2] .. " (" .. tostring(got) .. " vs " .. tostring(w) .. ")")
	end
	local k = 1.0757
	check(math.abs(want(0, k).X + 38.03) < 0.02 and math.abs(want(11.2, k).X + 32.43) < 0.02 and math.abs(want(11.2, k).Y - 43.63) < 0.02
		and math.abs(want(-11.2, k).X + 43.63) < 0.02 and math.abs(want(-11.2, k).Y - 32.43) < 0.02,
		"the measured values: 38.03 / 38.03, 32.43 / 43.63, 43.63 / 32.43")
end

section("truss: jumping off close to it grabs it again at high FPS (live, 240 / 60 FPS)")
-- (live 2026-11-29, the practice game's long truss, still on it at y 10 then a jump held: a start 0.30 - 0.40 from the
-- face is grabbed again 2 steps after the jump (no key: up 36.4 -> 13.7, the climb speed with no key is 0) and the
-- held jump jumps off again (49.7 out / 24.8 up): far and flat. From 0.50 it is grabbed and let go out of reach the
-- next step (up 13.4: apex +0.94 instead of +3.61). From 0.60 it is never back in reach. At 60 FPS the humanoid is
-- worked out once every 4 steps: the grab could come 8 steps after the jump, ~1.5 out, never)
do
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = LIVE_JUMP_SCALE, LIVE_CLIMB_JUMP_SCALE
	local function hop(o, move, k)
		local st = base({ pos = Vector3.new(11 - o, 10, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 },
			stepsPerFrame = k })
		local pts = Sim.run(st, { move = move or Vector3.zero, jump = true }, trussWorld(), { time = 0.4, every = 1 / 240 })
		local apex, fast = -1e9, 0
		for i = 2, #pts do
			apex = math.max(apex, pts[i].Y - 10)
			fast = math.max(fast, (pts[i - 1].X - pts[i].X) * 240)
		end
		return pts, apex, fast
	end
	local _, normal = hop(0.90)
	local _, a3, f3 = hop(0.30)
	check(f3 > 47 and f3 < 52, "0.30, no key: jumped off again, ~49.7 out (" .. f3 .. ")")
	check(a3 > 1.5 and a3 < 2.8, "and low: apex ~+2.1 (" .. a3 .. ")")
	local _, a5, f5 = hop(0.50)
	check(f5 < 39, "0.50: no second jump (" .. f5 .. ")")
	check(a5 > 0.6 and a5 < 1.4, "grabbed and let go: apex ~+0.94 (" .. a5 .. ")")
	local _, a6 = hop(0.60)
	check(math.abs(a6 - normal) < 0.05, "0.60: a normal jump (" .. a6 .. " vs " .. normal .. ")")
	local _, aW, fW = hop(0.30, Vector3.new(1, 0, 0))
	check(fW > 43 and fW < 49, "0.30, forward held: jumped off again, ~46.2 out (" .. fW .. ")")
	local _, aW5 = hop(0.50, Vector3.new(1, 0, 0))
	check(aW5 > 1.2 and aW5 < 1.9, "0.50, forward held: grabbed with the climb speed and let go, apex ~+1.55 (" .. aW5 .. ")")
	local _, a60 = hop(0.30, nil, 4)
	check(math.abs(a60 - normal) < 0.05, "60 FPS (4 steps a frame): no grab, a normal jump (" .. a60 .. ")")
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = 1, 1
end

-- (an endless flat floor at y = 0)
local function flatWorld()
	return { ray = function(o, d)
		if d.Y >= 0 then return nil end
		local t = -o.Y / d.Y
		if t < 0 or t > 1 then return nil end
		return { pos = Vector3.new(o.X, 0, o.Z), normal = Vector3.yAxis, part = FLOOR, dist = d.Magnitude * t }
	end, cast = function() return nil end }
end

section("the body turns toward the walk the way Roblox's AutoRotate does, a step at a time")
-- (V2.38.17's live model: every 1/240 s step spin = 0.58312 x spin + 10/3 x the angle left, the body turns spin / 240;
-- the angle left is taken once a frame; in the air it counts up to 1 rad)
do
	local function yawOf(v) return math.atan2(-v.X, -v.Z) end
	local function run(steps, st, move)
		local _, info = Sim.run(base(st), { move = move }, flatWorld(), { time = steps / 240, every = 1 / 240 })
		return info.look
	end
	local away = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
	-- (facing -Z, walking +X: 90 degrees to the right)
	local spin, yaw = 0, 0
	for _ = 1, 3 do
		spin = 0.58312 * spin + (10 / 3) * (-math.pi / 2 - yaw)
		yaw = yaw + spin / 240
	end
	local look = run(3, { cf = away, frameSteps = { 1 } }, Vector3.new(1, 0, 0))
	check(look ~= nil, "Sim.run tells the body's facing at the end")
	if look then near(yawOf(look), yaw, 1e-6, "3 steps at 240 FPS: turned as the rule says") end
	-- (60 FPS: the angle left is held for the frame's 4 steps)
	spin, yaw = 0, 0
	local e = -math.pi / 2
	for _ = 1, 4 do spin = 0.58312 * spin + (10 / 3) * e; yaw = yaw + spin / 240 end
	local look4 = run(4, { cf = away, frameSteps = { 4 } }, Vector3.new(1, 0, 0))
	if look4 then near(yawOf(look4), yaw, 1e-6, "one frame of 4 steps: the angle left held") end
	local done = run(240, { cf = away, frameSteps = { 1 } }, Vector3.new(1, 0, 0))
	if done then near(yawOf(done), -math.pi / 2, 1e-3, "after a second: facing the walk") end
	local still = run(60, { cf = away, frameSteps = { 1 }, spin = 4 }, Vector3.zero)
	if still then check(math.abs(yawOf(still)) > 0.01 and math.abs(yawOf(still)) < 0.06, "no key: the spin it had dies out (" .. yawOf(still) .. ")") end
	local locked = run(60, { cf = away, frameSteps = { 1 }, autoRotate = false }, Vector3.new(1, 0, 0))
	if locked then near(yawOf(locked), 0, 1e-9, "shift lock (no AutoRotate): it keeps facing the camera") end
end

section("truss: only a truss the body faces is climbed (Roblox's ladder sensor looks along the torso)")
do
	-- (the truss face at x = 11 faces -X; the body walks +X into it)
	local function climbed(st)
		local pts = Sim.run(base(st), { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 1.0, every = 1 / 240 })
		for i, p in ipairs(pts) do if p.Y > 3.3 then return (i - 1) / 240 end end
		return nil
	end
	local facing = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0))
	local back = CFrame.lookAt(Vector3.zero, Vector3.new(-1, 0, 0))
	local tFace = climbed({ pos = Vector3.new(9.8, 3, 0), cf = facing, frameSteps = { 1 } })
	check(tFace ~= nil and tFace < 0.1, "facing it: climbed at once (" .. tostring(tFace) .. ")")
	-- (live 2026-11-30: walking at a truss facing it, the grab came as soon as the look reached it, 0.90 out, not when the
	-- body touched it, 0.48 out)
	do
		local pts = Sim.run(base({ pos = Vector3.new(8.5, 3, 0), vel = Vector3.new(16, 0, 0), cf = facing, frameSteps = { 1 } }),
			{ move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.3, every = 1 / 240 })
		local grabOut
		for i = 2, #pts do if not grabOut and pts[i].Y > pts[i - 1].Y + 1e-4 then grabOut = 11 - pts[i - 1].X end end
		check(grabOut ~= nil and grabOut > 0.85 and grabOut <= 1.06, "facing it: grabbed within reach, before touching it (" .. tostring(grabOut) .. " out)")
	end
	check(climbed({ pos = Vector3.new(9.8, 3, 0), cf = back, frameSteps = { 1 }, autoRotate = false }) == nil,
		"shift lock, the back to it, walking into it: never climbed")
	local tTurn = climbed({ pos = Vector3.new(9.8, 3, 0), cf = back, frameSteps = { 1 } })
	check(tTurn ~= nil and tFace ~= nil and tTurn > tFace + 0.05, "the back to it: climbed only once turned to it (" .. tostring(tTurn) .. ")")
	-- (live 2026-11-30: pressed on the truss with the back to it, the body still turned (the contact pushed it out, it
	-- ended 0.87 from the face) and climbed 68 steps in; a world that knows overlaps must not stop that turn)
	local w = trussWorld()
	w.overlap = function(cf, size)
		local far = -math.huge
		for _, sx in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
			far = math.max(far, (cf * Vector3.new(sx * size.X / 2, 0, sz * size.Z / 2)).X)
		end end
		return far > 11 + 1e-3
	end
	local pts = Sim.run(base({ pos = Vector3.new(10.45, 3, 0), cf = back, frameSteps = { 1 } }), { move = Vector3.new(1, 0, 0) }, w, { time = 1.0, every = 1 / 240 })
	local tPress
	for i, p in ipairs(pts) do if not tPress and p.Y > 3.3 then tPress = (i - 1) / 240 end end
	check(tPress ~= nil, "pressed on it with the back to it: turned (pushed out) and climbed (" .. tostring(tPress) .. ")")
	local out = 11 - pts[#pts].X
	check(out > 0.4 and out < 1.06, "and climbs within reach of the face (" .. string.format("%.2f", out) .. ")")
end

-- the truss with a ceiling: a 6 x 1 x 6 part 0.5 over its top (x 9 .. 15, z -3 .. 3, bottom y 20.5), as the live rig
local CEIL_Y = 20.5
local function ceilWorld()
	local w = trussWorld()
	local ray0, cast0 = w.ray, w.cast
	local function under(x, z) return x >= 9 and x <= 15 and z >= -3 and z <= 3 end
	w.ray = function(o, d)
		if d.Y > 0 and o.Y < CEIL_Y and o.Y + d.Y >= CEIL_Y then
			local t = (CEIL_Y - o.Y) / d.Y
			local p = o + d * t
			if under(p.X, p.Z) then return { pos = p, normal = -Vector3.yAxis, part = FLOOR, dist = d.Magnitude * t } end
		end
		return ray0(o, d)
	end
	w.cast = function(cf, size, d)
		if d.Y > 0 then
			local o = cf.Position
			local topY = o.Y + size.Y / 2
			if topY <= CEIL_Y and topY + d.Y >= CEIL_Y and o.X + size.X / 2 >= 9 and o.X - size.X / 2 <= 15 then
				local t = (CEIL_Y - topY) / d.Y
				return { pos = o + d * t, normal = -Vector3.yAxis, part = FLOOR, dist = d.Magnitude * t }
			end
			return nil
		end
		return cast0(cf, size, d)
	end
	return w
end

section("truss with a ceiling: climbing stops with the head on it, then the body is pushed in (live)")
-- (live 2026-12-06, practice game rig, a ceiling 0.5 over a 12-stud truss: the climb stopped with the root 2.03 under
-- the ceiling, then with forward held the body slid in from 0.59 to 0.33 out within ~0.5 s and stayed; let go, it
-- settled 0.08 lower)
do
	local look = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0))
	local st = base({ pos = Vector3.new(10.41, 16, 0), onFloor = false, offTime = 1, cf = look, frameSteps = { 4 },
		climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, ceilWorld(), { time = 1.5, every = 1 / 240 })
	local stopAt
	for i = 2, #pts do if not stopAt and pts[i].Y > 18 and math.abs(pts[i].Y - pts[i - 1].Y) < 1e-6 then stopAt = i end end
	check(stopAt ~= nil, "the climb stops under the ceiling")
	if stopAt then
		near(pts[stopAt].Y, CEIL_Y - 2.03, 0.01, "the root 2.03 under it (the head on it)")
		local outAfter = 11 - pts[math.min(#pts, stopAt + 100)].X
		check(outAfter < 0.42 and outAfter > 0.3, string.format("100 steps later pushed in to about 0.33 (%.3f)", outAfter))
		local last = 11 - pts[#pts].X
		check(last > 0.3 and last < 0.37, string.format("and stays there (%.3f)", last))
	end
	-- (grabbed from the floor it climbs 0.45 out, live it is still pushed in to about 0.33 under the ceiling)
	local stF = base({ pos = Vector3.new(8, 3, 0), vel = Vector3.zero, onFloor = true, offTime = 0, cf = look, frameSteps = { 4 } })
	local pF = Sim.run(stF, { move = Vector3.new(1, 0, 0) }, ceilWorld(), { time = 3.5, every = 1 / 240 })
	check(pF[#pF].Y > CEIL_Y - 2.2, "grabbed from the floor, it climbed to the ceiling (" .. tostring(pF[#pF]) .. ")")
	local lastF = 11 - pF[#pF].X
	check(lastF > 0.3 and lastF < 0.37, string.format("grabbed from the floor: pushed in to about 0.33 too (%.3f)", lastF))
	-- (live the head's measured top is 1.97 over the root: the stop is still 2.03 under the ceiling)
	local st97 = base({ pos = Vector3.new(10.41, 16, 0), onFloor = false, offTime = 1, cf = look, frameSteps = { 4 }, top = 1.97,
		climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local p97 = Sim.run(st97, { move = Vector3.new(1, 0, 0) }, ceilWorld(), { time = 1.5, every = 1 / 240 })
	near(p97[#p97].Y, CEIL_Y - 2.03, 0.01, "with the head's top at 1.97 it stops 2.03 under the ceiling too")
	local pressed = base({ pos = Vector3.new(10.67, CEIL_Y - 2.03, 0), onFloor = false, offTime = 1, cf = look, frameSteps = { 4 },
		climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local idle = Sim.run(pressed, { move = Vector3.zero }, ceilWorld(), { time = 0.5, every = 1 / 240 })
	near(idle[#idle].Y, CEIL_Y - 2.03 - 0.08, 0.02, "let go under the ceiling: it settles 0.08 lower")
end

section("truss with a ceiling: a jump with the head on it does nothing, it slides down, then jumps off (live)")
-- (live: Climbing -> Jumping (no push) -> Freefall -> Climbing, a 3-frame loop sliding ~0.1 stud a loop at 60 FPS; the
-- jump that works came after 0.35 - 0.45 s at 60 FPS. Forward held too: the climbing frames pull it back up, it loops
-- under the ceiling)
do
	local look = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0))
	local function start() return base({ pos = Vector3.new(10.41, CEIL_Y - 2.03, 0), onFloor = false, offTime = 1, cf = look,
		frameSteps = { 4 }, climb = { n = Vector3.new(-1, 0, 0), top = 20 } }) end
	local pts = Sim.run(start(), { move = Vector3.zero, jump = true }, ceilWorld(), { time = 1.2, every = 1 / 240 })
	local p30 = pts[math.floor(0.3 * 240) + 1]
	check(p30 and 11 - p30.X < 1.2, "0.3 s in: still at the truss (" .. tostring(p30) .. ")")
	check(p30 and p30.Y < CEIL_Y - 2.03 - 0.15, "and slid down (" .. tostring(p30 and p30.Y) .. ")")
	local off
	for i, p in ipairs(pts) do if not off and 11 - p.X > 2 then off = (i - 1) / 240 end end
	check(off ~= nil and off > 0.3 and off < 0.65, "then it jumps off, 0.3 - 0.65 s in (" .. tostring(off) .. ")")
	local both = Sim.run(start(), { move = Vector3.new(1, 0, 0), jump = true }, ceilWorld(), { time = 1.2, every = 1 / 240 })
	local far, low = 0, math.huge
	for _, p in ipairs(both) do far = math.max(far, 11 - p.X); low = math.min(low, p.Y) end
	check(far < 1.0, "jump and forward held: it stays at the truss (" .. string.format("%.2f", far) .. " out at most)")
	check(low > CEIL_Y - 2.03 - 0.6, "looping just under the ceiling (" .. string.format("%.2f", low) .. ")")
end

section("truss: grabbed again flying in, the body keeps going in, slowed at 143 (live)")
-- (live 2026-11-30, 240 FPS: a jump off the rig's truss with forward held came back at 16 stud/s and grabbed it 0.98
-- out; the speed into it went 16 -> 12.4 in 5 steps (143 stud/s^2) and the body stopped 0.18 out, 0.54 further in:
-- 12.4^2 / (2 x 143). The line stopped dead at 0.98 and climbed 0.8 further out than the game)
do
	local st = base({ pos = Vector3.new(9.5, 10, 0), vel = Vector3.new(16, 0, 0), onFloor = false, offTime = 1, state = "Freefall" })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.4, every = 1 / 240 })
	local last = pts[#pts]
	check(last.Y > 10 + 0.3 * 11.2 - 1, "it grabbed and climbs (" .. tostring(last) .. ")")
	local out = 11 - last.X
	-- (grabbed at 1.05 out with 16 - a step of 143 in: 16^2 / (2 x 143) = 0.90 further in)
	check(out > 0.05 and out < 0.3, "the body went on in and stopped near the face, 0.15 out (" .. string.format("%.3f", out) .. ")")
end

section("truss: a fast grab from the ground stops where the body meets the truss (live: WalkSpeed 32, 0.39 - 0.50 out)")
do
	for _, k in ipairs({ 1, 4 }) do
		local st = base({ pos = Vector3.new(7, 3, 0), vel = Vector3.new(32, 0, 0), walkSpeed = 32,
			cf = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0)), frameSteps = { k } })
		local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.3, every = 1 / 240 })
		local out = 11 - pts[#pts].X
		check(pts[#pts].Y > 4 and out > 0.38 and out < 0.52, string.format("%d step(s) a frame: climbing %.2f out", k, out))
	end
end

section("truss: a very fast grab bounces off the truss (live: WalkSpeed 50 on the ground, a jump at 32: 0.55 - 0.94 out)")
do
	local function endOut(st)
		local pts = Sim.run(base(st), { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.3, every = 1 / 240 })
		return 11 - pts[#pts].X, pts[#pts].Y
	end
	local look = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0))
	local g, gy = endOut({ pos = Vector3.new(5, 3, 0), vel = Vector3.new(50, 0, 0), walkSpeed = 50, cf = look, frameSteps = { 1 } })
	check(gy > 4 and g > 0.55 and g < 0.95, string.format("ground at 50: bounced out, climbing %.2f out", g))
	local a = endOut({ pos = Vector3.new(8, 8, 0), vel = Vector3.new(32, 2, 0), onFloor = false, offTime = 1, state = "Freefall", walkSpeed = 32, cf = look, frameSteps = { 1 } })
	check(a > 0.55 and a < 0.95, string.format("in the air at 32: bounced out, %.2f out", a))
	local s = endOut({ pos = Vector3.new(7, 3, 0), vel = Vector3.new(32, 0, 0), walkSpeed = 32, cf = look, frameSteps = { 1 } })
	check(s > 0.38 and s < 0.52, string.format("ground at 32 (about 23 - 26 at the stop): no bounce, %.2f out", s))
end

section("truss: a fast grab carries the body in, never past 0.1 from the face (live: 0.11 at the closest)")
do
	for _, c in ipairs({ { 32, 1 }, { 32, 4 }, { 50, 1 }, { 50, 4 } }) do
		local st = base({ pos = Vector3.new(8, 8, 0), vel = Vector3.new(c[1], 2, 0), onFloor = false, offTime = 1, state = "Freefall",
			walkSpeed = c[1], cf = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0)), frameSteps = { c[2] } })
		-- (0.3 s: climbing at 0.7 x the walk speed it would reach the top and step over it later)
		local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, trussWorld(), { time = 0.3, every = 1 / 240 })
		local worst = math.huge
		for _, p in ipairs(pts) do worst = math.min(worst, 11 - p.X) end
		check(worst >= 0.099, string.format("speed %d, %d step(s) a frame: never closer than 0.1 to the face (%.2f)", c[1], c[2], worst))
	end
end

section("truss: the jump off goes the way the body faces, not the truss face (live)")
-- (live 2026-11-29, hanging on the long truss: the camera alone turned 45 / -60 degrees didn't turn the body and the
-- jump went straight out; the body turned 30 degrees (shift lock and first person turn it with the camera) jumped
-- out at (-19.0, -33.0), 38.1 away from where it faces; turned -45: (26.8, -27.1); a held key didn't change it)
do
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = LIVE_JUMP_SCALE, LIVE_CLIMB_JUMP_SCALE
	local n = Vector3.new(-1, 0, 0)
	for _, deg in ipairs({ 30, -45 }) do
		local a = math.rad(deg)
		local look = -(CFrame.Angles(0, a, 0) * n) -- (the body faces into the truss, turned `deg`)
		local st = base({ pos = Vector3.new(10.4, 10, 0), onFloor = false, offTime = 1, climb = { n = n, top = 20, face = -look },
			cf = CFrame.lookAt(Vector3.zero, look) })
		local pts = Sim.run(st, { move = Vector3.zero, tap = true }, trussWorld(), { time = 0.05, every = 1 / 240 })
		local v = (pts[2] - pts[1]) * 240
		local want = -look * (LIVE_CLIMB_JUMP_SCALE * 50 / math.sqrt(2))
		check((Vector3.new(v.X, 0, v.Z) - want).Magnitude < 0.6, deg .. " degrees: out the way it faces (" .. tostring(v) .. " vs " .. tostring(want) .. ")")
	end
	local st = base({ pos = Vector3.new(10.4, 10, 0), onFloor = false, offTime = 1, climb = { n = n, top = 20 } })
	local pts = Sim.run(st, { move = Vector3.zero, tap = true }, trussWorld(), { time = 0.05, every = 1 / 240 })
	local v = (pts[2] - pts[1]) * 240
	check(v.X < -37 and math.abs(v.Z) < 1e-6, "no facing given: straight out from the face (" .. tostring(v) .. ")")
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = 1, 1
end

section("truss: the red line (a tap) close to it at high FPS jumps off again, as a real tap does")
-- (a press of jump lasts longer than a step: a quick tap is held 0.05 - 0.1 s, 12 - 24 steps at 240 FPS, and the truss
-- is grabbed again 2 steps after the jump while it is still held, live: the far, flat bounce. The red line held jump
-- for one step and hung on the truss: short)
do
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = LIVE_JUMP_SCALE, LIVE_CLIMB_JUMP_SCALE
	local function tapHop(o, k)
		local st = base({ pos = Vector3.new(11 - o, 10, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 },
			stepsPerFrame = k })
		local pts = Sim.run(st, { move = Vector3.zero, tap = true }, trussWorld(), { time = 0.4, every = 1 / 240 })
		local fast = 0
		for i = 2, #pts do fast = math.max(fast, (pts[i - 1].X - pts[i].X) * 240) end
		return pts, fast
	end
	local p3, f3 = tapHop(0.30)
	check(f3 > 47, "240 FPS, 0.30 out: the tap jumps off again (" .. f3 .. ")")
	check(11 - p3[#p3].X > 6, "and goes far (" .. (11 - p3[#p3].X) .. " out after 0.4 s)")
	local p60, f60 = tapHop(0.30, 4)
	check(f60 < 39 and 11 - p60[#p60].X > 4, "60 FPS: one jump, no grab (" .. f60 .. ")")
	local _, f9 = tapHop(0.90)
	check(f9 < 39, "0.90 out: one jump (" .. f9 .. ")")
	-- (a tap on the floor is still one jump)
	local pts = Sim.run(base({ pos = Vector3.new(-60, 3, 0) }), { move = Vector3.new(1, 0, 0), tap = true }, W, { time = 1.2, every = 1 / 240 })
	local ups = 0
	for i = 3, #pts do if pts[i].Y > pts[i - 1].Y + 1e-6 and pts[i - 1].Y <= pts[i - 2].Y + 1e-6 then ups = ups + 1 end end
	eq(ups, 1, "on the floor: one jump")
	Sim.JUMP_SCALE, Sim.CLIMB_JUMP_SCALE = 1, 1
end

-- (a 6 x 1 x 6 platform, top at y = 0, centre moving along `vel` from the origin; a still floor far below at y = -50)
local MOVER = {}
local function moverWorld(vel)
	local function at(t) return vel * t end
	local function onTop(p, c, half)
		return math.abs(p.X - c.X) <= 3 + (half and half.X or 0) and math.abs(p.Z - c.Z) <= 3 + (half and half.Z or 0)
	end
	return {
		near = function() return true end,
		ray = function(o, d, t)
			if math.abs(d.Y) < 1e-9 then return nil end
			local c = at(t or 0)
			local tt = (c.Y - o.Y) / d.Y
			if tt >= 0 and tt <= 1 then
				local p = o + d * tt
				if onTop(p, c) then return { pos = p, normal = Vector3.yAxis, part = MOVER, vel = vel, carry = true } end
			end
			tt = (-50 - o.Y) / d.Y
			if tt >= 0 and tt <= 1 then return { pos = o + d * tt, normal = Vector3.yAxis, part = FLOOR } end
			return nil
		end,
		cast = function(cf, size, d, t)
			if d.Y >= 0 then return nil end
			local o, c = cf.Position, at(t or 0)
			local tt = (c.Y - o.Y) / d.Y
			if tt < 0 or tt > 1 or not onTop(o, c, size / 2) then return nil end
			return { pos = Vector3.new(o.X, c.Y, o.Z), normal = Vector3.yAxis, dist = d.Magnitude * tt, part = MOVER, vel = vel, carry = true }
		end,
	}
end

section("phase 3: standing on a moving platform carries the line")
do
	local pts = Sim.run(base({ vel = Vector3.new(8, 0, 0) }), { move = Vector3.zero }, moverWorld(Vector3.new(8, 0, 0)), { time = 1, every = 1 / 30 })
	local last = pts[#pts]
	check(math.abs(last.X - 8) < 0.3 and math.abs(last.Y - 3) < 1e-6, "carried 8 x 1 s (" .. tostring(last) .. ")")
	local pts2 = Sim.run(base({ vel = Vector3.new(0, 0, 0) }), { move = Vector3.zero }, moverWorld(Vector3.new(8, 0, 0)), { time = 1, every = 1 / 30 })
	check(math.abs(pts2[#pts2].X - 8) < 0.5, "standing still on it: picked up (" .. pts2[#pts2].X .. ")")
end

section("phase 3: walking off a moving platform's back edge")
do
	local pts = Sim.run(base({ vel = Vector3.new(8, 0, 0) }), { move = Vector3.new(-1, 0, 0) }, moverWorld(Vector3.new(8, 0, 0)), { time = 1, every = 1 / 30 })
	check(pts[#pts].Y < -5, "it falls once the platform has moved on (" .. tostring(pts[#pts]) .. ")")
	check(math.abs(pts[4].X - (-8 * 0.1)) < 0.4, "walking -16 on a +8 floor: -8 (" .. pts[4].X .. ")")
end

section("phase 3: a rising platform lifts the line")
do
	local pts = Sim.run(base(), { move = Vector3.zero }, moverWorld(Vector3.new(0, 4, 0)), { time = 1, every = 1 / 30 })
	check(math.abs(pts[#pts].Y - 7) < 0.2, "up 4 x 1 s (" .. pts[#pts].Y .. ")")
end

section("phase 3: a ledge: the body stands on the edge until the root is 0.45 past it (live)")
do
	-- (a still floor x <= 40, top 0; below it nothing)
	local w = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			local p = o + d * tt
			if p.X <= 40 then return { pos = p, normal = Vector3.yAxis, part = FLOOR } end
			return nil
		end,
		cast = function(cf, size, d)
			if d.Y >= 0 then return nil end
			local o = cf.Position
			-- (the box turned to face +X: its depth (Z size) lies along X)
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 or o.X - size.Z / 2 > 40 then return nil end
			return { pos = Vector3.new(math.min(o.X, 40), 0, o.Z), normal = Vector3.yAxis, dist = d.Magnitude * tt, part = FLOOR }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(38, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0) }, w, { time = 0.4, every = 1 / 240 })
	local lastOn
	for _, p in ipairs(pts) do if p.Y >= 3 - 1e-6 then lastOn = p.X end end
	check(lastOn and lastOn > 40.3 and lastOn < 40.6, "on the edge until x " .. tostring(lastOn))
end

section("phase 3 bugs: a launch lasts exactly 0.125 s")
do
	local pts = Sim.run(base({ pos = Vector3.new(32, 3, 0) }), { move = Vector3.zero, tap = true }, launchWorld(), { time = 0.4, every = 1 / 240 })
	local n = 0
	for k = 2, #pts do if math.abs((pts[k].Y - pts[k - 1].Y) * 240 - 60) < 1e-6 then n = n + 1 end end
	eq(n, 30, "30 launched steps (0.125 x 240)")
end

section("phase 3 bugs: a pending launch is dropped when a climb starts")
do
	local w = trussWorld()
	w.launcher = function(pos) if pos.X > 9 and pos.X < 11 then return { up = Vector3.yAxis, force = 60 } end return nil end
	local pts = Sim.run(base({ pos = Vector3.new(10.2, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0), tap = true }, w,
		{ time = 2.6, every = 1 / 240 })
	local launched = false
	for k = 2, #pts do if math.abs((pts[k].Y - pts[k - 1].Y) * 240 - 60) < 1e-6 then launched = true end end
	check(not launched, "no launch after the climb")
end

section("phase 3 bugs: climbing up stops under a ceiling")
do
	local w = trussWorld()
	local ray = w.ray
	w.ray = function(o, d, t)
		if d.Y > 0 then
			local tt = (12 - o.Y) / d.Y
			if tt >= 0 and tt <= 1 then return { pos = o + d * tt, normal = -Vector3.yAxis, part = FLOOR } end
			return nil
		end
		return ray(o, d, t)
	end
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0) }), { move = Vector3.new(1, 0, 0) }, w, { time = 2, every = 1 / 30 })
	check(top(pts) <= 10 + 1e-6, "the head stays under the ceiling (" .. top(pts) .. ")")
end

section("phase 3 live: a ceiling the body's width touches, the root's centre not")
do
	-- (a block from x 0.5 on, bottom at y 9: a ray up from the root at x 0 misses it, the 2-wide body doesn't)
	local function ceilingWorld(climbing)
		local w = climbing and trussWorld() or kitWorld()
		local ray = w.ray
		w.ray = function(o, d, t)
			if d.Y > 0 then return nil end
			return ray(o, d, t)
		end
		local cast = w.cast
		w.cast = function(cf, size, d, t)
			if d.Y > 0 then
				local o = cf.Position
				if o.X + size.X / 2 < 0.5 + (climbing and 10 or 0) then return nil end
				local topY = o.Y + size.Y / 2
				if topY > 9 + 1e-9 or topY + d.Y < 9 then return nil end
				return { pos = Vector3.new(o.X, 9, o.Z), normal = -Vector3.yAxis, dist = 9 - topY, part = FLOOR }
			end
			return cast(cf, size, d, t)
		end
		return w
	end
	local pts = Sim.run(base(), { move = Vector3.zero, tap = true }, ceilingWorld(false), { time = 0.6, every = 1 / 60 })
	check(top(pts) <= 9 - 2 + 1e-6, "a jump: the head stops at it (" .. top(pts) .. ")")
	local st = base({ pos = Vector3.new(10.4, 5, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local pts2 = Sim.run(st, { move = Vector3.new(1, 0, 0) }, ceilingWorld(true), { time = 1, every = 1 / 60 })
	check(top(pts2) <= 9 - 2 + 1e-6, "climbing: the head stops at it (" .. top(pts2) .. ")")
end

section("friend's report: a wall above a truss top is not walked through")
do
	-- (a wall x 10.5 .. 12.5 from y 0 up; the box starts 0.005 inside its face: Roblox's casts skip a part they start in)
	local face = 10.5
	local w = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			return { pos = o + d * tt, normal = Vector3.yAxis, part = FLOOR }
		end,
		cast = function(cf, size, d)
			local o = cf.Position
			if d.X <= 0 then return nil end
			local front = o.X + size.Z / 2 -- (turned to face +X: its depth along X)
			if front > face then return nil end -- (starts inside: not hit)
			if front + d.X < face then return nil end
			local tt = (face - front) / d.X
			return { pos = o + d * tt, normal = Vector3.new(-1, 0, 0), dist = d.Magnitude * tt, part = FLOOR }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(face - 0.5 + 0.005, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0) }, w,
		{ time = 0.5, every = 1 / 30 })
	check(pts[#pts].X < face, "it stays at the wall (" .. tostring(pts[#pts]) .. ")")
end

section("PR 2: a body already overlapping a wall by 0.3 (a corner) doesn't walk through it")
do
	-- (Roblox's casts skip a part they start in: the wall check must start far enough back to see the wall)
	local face = 10.5
	local w = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			return { pos = o + d * tt, normal = Vector3.yAxis, part = FLOOR }
		end,
		cast = function(cf, size, d)
			local o = cf.Position
			if d.X <= 0 then return nil end
			local front = o.X + size.Z / 2
			if front > face then return nil end -- (starts inside: not hit)
			if front + d.X < face then return nil end
			local tt = (face - front) / d.X
			return { pos = o + d * tt, normal = Vector3.new(-1, 0, 0), dist = d.Magnitude * tt, part = FLOOR }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(face - 0.5 + 0.3, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0) }, w,
		{ time = 0.5, every = 1 / 30 })
	check(pts[#pts].X < face, "it stays at the wall (" .. tostring(pts[#pts]) .. ")")
end

section("friend's report: slipping onto an edge lands")
do
	-- (a still floor x <= 40, top 0: falling with the root 0.3 past its edge, the body's width is still over it)
	local w = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			local p = o + d * tt
			if p.X <= 40 then return { pos = p, normal = Vector3.yAxis, part = FLOOR } end
			return nil
		end,
		cast = function(cf, size, d)
			if d.Y >= 0 then return nil end
			local o = cf.Position
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 or o.X - size.X / 2 > 40 then return nil end
			return { pos = Vector3.new(math.min(o.X, 40), 0, o.Z), normal = Vector3.yAxis, dist = d.Magnitude * tt, part = FLOOR }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(40.3, 6, 0), onFloor = false, offTime = 1 }), { move = Vector3.zero }, w, { time = 0.6, every = 1 / 30 })
	check(math.abs(pts[#pts].Y - 3) < 1e-6, "it lands on the edge (" .. tostring(pts[#pts]) .. ")")
end

section("live: a head hitting a ceiling bounces down (elasticity) and loses speed (friction)")
do
	-- (a Plastic ceiling at y 9 everywhere: the head (2 above the root) reaches it at root 7)
	local CEIL = {}
	local function world(surface)
		local w = kitWorld()
		local ray = w.ray
		w.ray = function(o, d, t)
			if d.Y > 0 then
				local tt = (9 - o.Y) / d.Y
				if tt >= 0 and tt <= 1 then return { pos = o + d * tt, normal = -Vector3.yAxis, part = CEIL } end
				return nil
			end
			return ray(o, d, t)
		end
		w.surface = surface
		return w
	end
	local function bump(w, vx)
		local pts = Sim.run(base({ vel = Vector3.new(vx, 0, 0) }), { move = Vector3.new(vx > 0 and 1 or 0, 0, 0), tap = true }, w, { time = 0.5, every = 1 / 240 })
		-- (the contact step is cut short by the ceiling: the speed coming in is the step before it; the step after the
		-- contact moves at the bounced speed less one step of gravity)
		for k = 4, #pts do
			local v1, v2 = (pts[k - 1].Y - pts[k - 2].Y) * 240, (pts[k].Y - pts[k - 1].Y) * 240
			if v1 > 0 and v2 < 0 then
				return (pts[k - 2].Y - pts[k - 3].Y) * 240, v2 + 196.2 / 240, (pts[k].X - pts[k - 1].X) * 240
			end
		end
	end
	local up, down = bump(world(nil), 0)
	check(up and math.abs(down + 0.5 * up) < 1.5, "Plastic on Plastic: half the speed back down (" .. tostring(up) .. " -> " .. tostring(down) .. ")")
	local _, _, vx = bump(world(nil), 16)
	check(vx and vx < 8, "walking: friction takes most of the sideways speed (" .. tostring(vx) .. ")")
	local upI, downI, vxI = bump(world(function() return { elasticity = 0.15, elasticityWeight = 1, friction = 0.02, frictionWeight = 1 } end), 16)
	check(upI and math.abs(downI + 0.325 * upI) < 1.5, "Ice: the average elasticity, 0.325 (" .. tostring(upI) .. " -> " .. tostring(downI) .. ")")
	check(vxI and vxI > 11, "Ice: most of the sideways speed kept (" .. tostring(vxI) .. ")")
end

section("live: a truss under a block on its top is still grabbed")
do
	-- (the wall check meets a plain block at x 10.5 first; a ray at the legs finds the truss face there)
	local BLOCK = {}
	local w = trussWorld()
	local ray = w.ray
	w.ray = function(o, d, t)
		if math.abs(d.Y) < 1e-9 and d.X > 0 then
			if o.X + d.X >= 10.5 and o.X <= 10.5 and o.Y < 4 then
				local tt = (10.5 - o.X) / d.X
				return { pos = o + d * tt, normal = Vector3.new(-1, 0, 0), part = TRUSS }
			end
			return nil
		end
		return ray(o, d, t)
	end
	w.cast = function(cf, size, d)
		local o = cf.Position
		if d.X <= 0 then return nil end
		local face = 11 - 0.5
		if o.X > face + 1e-6 or o.X + d.X < face then return nil end
		local tt = (face - o.X) / d.X
		return { pos = o + d * tt, normal = Vector3.new(-1, 0, 0), dist = d.Magnitude * tt, part = BLOCK }
	end
	local pts = Sim.run(base({ pos = Vector3.new(8, 3, 0) }), { move = Vector3.new(1, 0, 0) }, w, { time = 0.6, every = 1 / 30 })
	check(top(pts) > 5, "it climbs (" .. top(pts) .. ")")
end

-- (a small world of axis-aligned boxes for the predictor, with Roblox's rules: casts skip a box they start in)
local function boxWorld(boxes, effects2)
	local function slab(o, d, lo, hi)
		local t0, t1, nrm = 0, 1, nil
		for _, ax in ipairs({ "X", "Y", "Z" }) do
			local dd = d[ax]
			if math.abs(dd) < 1e-12 then
				if o[ax] < lo[ax] or o[ax] > hi[ax] then return nil end
			else
				local a, b = (lo[ax] - o[ax]) / dd, (hi[ax] - o[ax]) / dd
				local sgn = -1
				if a > b then a, b, sgn = b, a, 1 end
				if a > t0 then t0 = a; nrm = Vector3.new(ax == "X" and (dd > 0 and -1 or 1) or 0, ax == "Y" and (dd > 0 and -1 or 1) or 0, ax == "Z" and (dd > 0 and -1 or 1) or 0) end
				if b < t1 then t1 = b end
				if t0 > t1 then return nil end
			end
		end
		return t0, nrm
	end
	local function first(o, d, grow)
		local best, bt, bn = nil, math.huge, nil
		for _, b in ipairs(boxes) do
			local lo, hi = b.lo - grow, b.hi + grow
			local inside = o.X > lo.X and o.X < hi.X and o.Y > lo.Y and o.Y < hi.Y and o.Z > lo.Z and o.Z < hi.Z
			if not inside then
				local t, n = slab(o, d, lo, hi)
				if t and n and t < bt then best, bt, bn = b, t, n end
			end
		end
		if not best then return nil end
		return { pos = o + d * bt, normal = bn, dist = d.Magnitude * bt, part = best.part }
	end
	return {
		ray = function(o, d) return first(o, d, Vector3.zero) end,
		cast = function(cf, size, d)
			-- (the turned box's axis-aligned extent)
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local h = Vector3.new(math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
				math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
				math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z) / 2
			return first(cf.Position, d, h)
		end,
		overlap = function(cf, size)
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local h = Vector3.new(math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
				math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
				math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z) / 2
			local o = cf.Position
			for _, b in ipairs(boxes) do
				if o.X + h.X > b.lo.X and o.X - h.X < b.hi.X and o.Y + h.Y > b.lo.Y and o.Y - h.Y < b.hi.Y and o.Z + h.Z > b.lo.Z and o.Z - h.Z < b.hi.Z then return true end
			end
			return false
		end,
		effect = function(part) return effects2[part] end,
	}
end

section("friend's report: a 2 x 2 part on a truss top: walking a little sideways slides off it (live)")
do
	local T2, COL, GROUND = {}, {}, {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = GROUND },
		{ lo = Vector3.new(-1, 0, -1), hi = Vector3.new(1, 10, 1), part = T2 },
		{ lo = Vector3.new(-1, 10, -1), hi = Vector3.new(1, 20, 1), part = COL },
	}, { [T2] = { kind = "truss", top = 10 } })
	local st = base({ pos = Vector3.new(0, 5, 1.5), onFloor = false, offTime = 1, climb = { n = Vector3.new(0, 0, 1), top = 10 },
		cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1)) })
	local pts = Sim.run(st, { move = Vector3.new(0.3, 0, -1).Unit }, w, { time = 2.2, every = 1 / 30 })
	local passed = false
	for _, p in ipairs(pts) do if math.abs(p.X) < 1 + 0.35 and p.Z < 1 + 0.35 and p.Y > 9 and p.Y < 21 then passed = true end end -- (the root closer than the body allows)
	check(not passed, "never through the part")
	-- (live the real one hops between climbing and falling at the top and drifts sideways: 0.9 studs by 2 s in one run,
	-- off the edge at 1.6 s in another)
	local last = pts[#pts]
	check(last.X > 0.8, "it drifts sideways along it (x " .. last.X .. " at 2.2 s)")
	check(last.Y < 13.5, "and never stands on top of it (y " .. last.Y .. ")")
end

section("live: climbing is full speed up unless the move points more than 0.2 away from the truss")
do
	local st = base({ pos = Vector3.new(10.4, 8, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local function speed(away)
		local side = math.sqrt(1 - away * away)
		local pts = Sim.run(st, { move = Vector3.new(-away, 0, side) }, trussWorld(), { time = 0.2, every = 1 / 240 })
		-- (once at its speed: from rest it takes up 0.625 of the gap each step)
		return (pts[#pts].Y - pts[25].Y) / (pts.t[#pts] - pts.t[25])
	end
	check(math.abs(speed(-0.7) - 11.2) < 0.05, "45 degrees into it: 11.2 up (" .. speed(-0.7) .. ")")
	check(math.abs(speed(0) - 11.2) < 0.05, "sideways: 11.2 up (" .. speed(0) .. ")")
	check(math.abs(speed(0.19) - 11.2) < 0.05, "0.19 away: still up (" .. speed(0.19) .. ")")
	check(math.abs(speed(0.25) + 11.2) < 0.05, "0.25 away: 11.2 down (" .. speed(0.25) .. ")")
end

section("live: a jump off a truss with the head already against a block over it does nothing")
do
	-- (a block's bottom exactly at the head: y 12 over the climber at root 10, live the character jumps and is back on the
	-- truss at once, not moving)
	local w = trussWorld()
	local ray = w.ray
	w.ray = function(o, d, t)
		if d.Y > 0 then
			local tt = (12 - o.Y) / d.Y
			if tt >= 0 and tt <= 1 and o.X > 8 then return { pos = o + d * tt, normal = -Vector3.yAxis, part = FLOOR } end
			return nil
		end
		return ray(o, d, t)
	end
	local st = base({ pos = Vector3.new(10.4, 10, 0), onFloor = false, offTime = 1, climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local pts = Sim.run(st, { move = Vector3.zero, tap = true }, w, { time = 0.3, every = 1 / 30 })
	-- (2026-12-06: measured again on the ceiling rig: the jump does nothing, the body falls a little and grabs the truss
	-- again, so it slides down slowly while jump is held; with a tap only the first loop)
	check(math.abs(pts[#pts].X - 10.4) < 0.3 and pts[#pts].Y <= 10 + 1e-6 and pts[#pts].Y > 9.5, "it stays on the truss, a little lower (" .. tostring(pts[#pts]) .. ")")
	check(top(pts) <= 10 + 1e-6, "never into the block")
end

section("live: an edge only catches the body within a small step of its feet")
do
	-- (beside a block whose top is 2.8 above the feet: live the body hits its side, it doesn't pop up on top)
	local w = {
		ray = function() return nil end,
		cast = function(cf, size, d)
			if d.Y >= 0 then return nil end
			return { pos = Vector3.new(cf.Position.X, 9.8, cf.Position.Z), normal = Vector3.yAxis, dist = cf.Position.Y - 9.8, part = FLOOR }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(0, 10, 0), vel = Vector3.new(0, -1, 0), onFloor = false, offTime = 1 }), { move = Vector3.zero }, w,
		{ time = 0.3, every = 1 / 30 })
	check(top(pts) <= 10 + 1e-6 and pts[#pts].Y < 9, "it falls past it (" .. tostring(pts[#pts]) .. ")")
end

local LANDINGS = {
	[5] = { { 1, 0.6570, -40.875 }, { 1, 0.4833, -41.693 }, { 1, 0.3061, -42.510 }, { 1, 0.1256, -43.328 }, { 2, -0.1550, -23.182 }, { 1, -0.1992, -10.619 }, { 1, -0.2128, -3.261 }, { 1, -0.2091, 0.895 }, { 1, -0.1962, 3.099 }, { 1, -0.1790, 4.132 }, { 2, -0.1236, 4.403 }, { 1, -0.0930, 3.675 }, { 2, -0.0690, 2.871 }, { 1, -0.0509, 2.174 }, { 2, -0.0374, 1.620 }, { 1, -0.0275, 1.198 }, { 1, -0.0201, 0.882 }, { 2, -0.0148, 0.648 }, { 2, -0.0108, 0.476 }, { 2, -0.0079, 0.349 }, { 2, -0.0057, 0.255 }, { 1, -0.0042, 0.187 } },
	[20] = { { 1, 0.6831, -86.655 }, { 1, 0.3187, -87.472 }, { 2, -0.2459, -47.208 }, { 1, -0.3397, -22.496 }, { 1, -0.3727, -7.939 }, { 2, -0.3511, 4.836 }, { 2, -0.2893, 7.821 }, { 2, -0.2255, 7.462 }, { 1, -0.1970, 6.862 }, { 1, -0.1486, 5.810 }, { 1, -0.1277, 5.005 }, { 2, -0.0943, 3.706 }, { 1, -0.0810, 3.187 }, { 1, -0.0696, 2.739 }, { 1, -0.0597, 2.354 }, { 2, -0.0441, 1.738 }, { 1, -0.0378, 1.493 }, { 1, -0.0325, 1.283 }, { 1, -0.0279, 1.101 }, { 1, -0.0239, 0.946 }, { 1, -0.0206, 0.812 }, { 1, -0.0176, 0.698 }, { 1, -0.0151, 0.599 }, { 1, -0.0130, 0.515 }, { 1, -0.0112, 0.442 }, { 1, -0.0096, 0.380 }, { 1, -0.0082, 0.326 }, { 1, -0.0071, 0.281 }, { 1, -0.0061, 0.241 }, { 1, -0.0053, 0.208 }, { 1, -0.0045, 0.179 } },
	[70] = { { 1, 0.8497, -164.317 }, { 1, 0.1617, -165.135 }, { 1, -0.5298, -165.952 }, { 1, -0.8767, -83.268 }, { 1, -1.0190, -34.144 }, { 2, -1.0016, 9.920 }, { 1, -0.9271, 17.895 }, { 1, -0.8384, 21.282 }, { 1, -0.6517, 22.402 }, { 1, -0.5671, 20.281 }, { 1, -0.4918, 18.076 }, { 1, -0.4254, 15.939 }, { 1, -0.3673, 13.952 }, { 1, -0.3167, 12.150 }, { 1, -0.2728, 10.541 }, { 1, -0.2347, 9.120 }, { 1, -0.2019, 7.875 }, { 1, -0.1736, 6.790 }, { 1, -0.1492, 5.849 }, { 1, -0.1282, 5.034 }, { 1, -0.1102, 4.330 }, { 1, -0.0947, 3.724 }, { 1, -0.0813, 3.201 }, { 1, -0.0698, 2.751 }, { 1, -0.0600, 2.364 }, { 1, -0.0515, 2.031 }, { 1, -0.0442, 1.745 }, { 1, -0.0380, 1.499 }, { 1, -0.0326, 1.288 }, { 1, -0.0280, 1.107 }, { 1, -0.0240, 0.950 }, { 1, -0.0206, 0.816 }, { 1, -0.0177, 0.701 }, { 1, -0.0152, 0.602 }, { 1, -0.0131, 0.517 }, { 1, -0.0112, 0.444 }, { 1, -0.0096, 0.382 }, { 1, -0.0083, 0.328 }, { 1, -0.0071, 0.282 }, { 1, -0.0061, 0.243 }, { 1, -0.0053, 0.209 }, { 1, -0.0045, 0.179 } },
}

section("PR 1: the landing sink and settle follow the measured landings (live, 2026-11-28)")
do
	-- (each trace: steps since the previous row, root height over rest, vertical speed; the floor's top at y 0, rest 3)
	for _, h in ipairs({ 5, 20, 70 }) do
		local tr = LANDINGS[h]
		local st = base({ pos = Vector3.new(0, 3 + tr[1][2], 0), vel = Vector3.new(0, tr[1][3], 0), onFloor = false, offTime = 1, airJumped = true })
		local pts = Sim.run(st, { move = Vector3.zero }, kitWorld(), { time = 0.6, every = 1 / 240 })
		local k, worst, lowR, lowP = 1, 0, 0, 0
		for i = 2, #tr do
			k = k + tr[i][1]
			local p = pts[k]
			if p then
				local d = math.abs((p.Y - 3) - tr[i][2])
				if d > worst then worst = d end
			end
			lowR = math.min(lowR, tr[i][2])
		end
		for _, p in ipairs(pts) do lowP = math.min(lowP, p.Y - 3) end
		-- (70 studs: the four real runs differ by 0.024 themselves)
		check(math.abs(lowP - lowR) < (h >= 70 and 0.03 or 0.01), h .. " studs: the same sink (" .. string.format("%.3f vs %.3f", lowP, lowR) .. ")")
		check(worst < (h >= 70 and 0.1 or 0.04), h .. " studs: step by step within " .. string.format("%.3f", worst))
		check(math.abs(pts[#pts].Y - 3) < 0.002, h .. " studs: settled at the resting height (" .. string.format("%.4f", pts[#pts].Y - 3) .. ")")
	end
end

section("PR 1: a floor jump reaches the measured top: 7.269 at JumpPower 50 (live, 240 / 120 / 60 / 30 FPS)")
do
	local was = Sim.JUMP_SCALE
	Sim.JUMP_SCALE = LIVE_JUMP_SCALE
	local pts = Sim.run(base(), { move = Vector3.zero, tap = true }, kitWorld(), { time = 0.6, every = 1 / 240 })
	Sim.JUMP_SCALE = was
	check(math.abs(top(pts) - 3 - 7.269) < 0.01, "the top 7.269 above the floor (" .. string.format("%.3f", top(pts) - 3) .. ")")
	check(LIVE_CLIMB_JUMP_SCALE ~= nil and math.abs(LIVE_CLIMB_JUMP_SCALE - 1.0757) < 1e-9, "a jump off a truss keeps its own measured 1.0757")
end

section("PR 1: a held jump waits for Roblox's Landed state (0.05 s, live)")
do
	local st = base({ pos = Vector3.new(0, 8, 0), vel = Vector3.zero, onFloor = false, offTime = 1, airJumped = true })
	local pts = Sim.run(st, { move = Vector3.zero, jump = true }, kitWorld(), { time = 0.6, every = 1 / 240 })
	local contact, rise
	for i = 2, #pts do
		if not contact and pts[i].Y <= 3 then contact = i end
		if contact and not rise and i > contact + 2 and pts[i].Y - pts[i - 1].Y > 0.1 then rise = i end
	end
	local wait = contact and rise and (rise - contact) / 240
	-- (V3.13, live 2026-11-30: contact -> the held jump's rise 10 - 11 steps at 240 FPS, 12 - 16 at 60; the line matched
	-- the real one within a step at 240: Landed (0.05 s) starts at the floor sensor's touch, a little before the contact)
	check(wait and wait > 0.025 and wait < 0.07, "the next jump 0.03 - 0.07 s after the contact (" .. tostring(wait) .. ")")
end

section("PR 1: one landing point, whatever frame the line starts on")
do
	-- (a running jump: each start further along the same path must land the line on the same spot)
	local path = Sim.run(base({ vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0), tap = true }, kitWorld(), { time = 1, every = 1 / 240 })
	local landings = {}
	for k = 8, 80, 7 do
		local v = (path[k] - path[k - 1]) * 240 -- (the speed it reached p[k] with: the state there)
		local st = base({ pos = path[k], vel = v, onFloor = false, offTime = 1, airJumped = true })
		local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, kitWorld(), { time = 1, every = 1 / 30 })
		local above = false
		for _, p in ipairs(pts) do
			if p.Y > 3.3 then above = true elseif above and p.Y <= 3 + 1e-3 then landings[#landings + 1] = p.X break end
		end
	end
	local lo, hi = math.huge, -math.huge
	for _, x in ipairs(landings) do lo = math.min(lo, x); hi = math.max(hi, x) end
	check(#landings >= 8 and hi - lo < 0.02, "the landing point stays put (spread " .. string.format("%.3f", hi - lo) .. " over " .. #landings .. " starts)")
end

section("PR 1: a start on the floor but still falling onto it lands with the sink (the Landed frame, live)")
do
	-- (live: Landed, the floor material Plastic, 0.58 above rest, falling at 50.8; then it sank 0.26)
	local st = base({ pos = Vector3.new(0, 3.58, 0), vel = Vector3.new(0, -50.8, 0), onFloor = true })
	local pts = Sim.run(st, { move = Vector3.zero }, kitWorld(), { time = 0.4, every = 1 / 240 })
	local low = math.huge
	for _, p in ipairs(pts) do low = math.min(low, p.Y - 3) end
	check(low < -0.2 and low > -0.35, "it sinks like the real one (" .. string.format("%.3f", low) .. ", real -0.262 .. -0.267)")
end

section("PR 1: the line always ends with its final point")
do
	local pts = Sim.run(base({ vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0) }, kitWorld(), { time = 0.51, every = 1 / 30 })
	check(math.abs(pts[#pts].X - (16 * 0.51)) < 0.1, "the last point is at 0.51 s, not the last 1/30 s mark (" .. pts[#pts].X .. ")")
end

section("PR 1: the start state is in the air right after a takeoff and right before a landing (live)")
do
	local A = __T3("world/trajectory").airborne
	check(A ~= nil, "Trajectory.airborne exists")
	if A then
		local P, Air = Enum.Material.Plastic, Enum.Material.Air
		local S = Enum.HumanoidStateType
		check(A(S.Freefall, P, 49) == true, "rising 49 with the floor material still Plastic: in the air")
		check(A(S.Jumping, P, 49) == true, "Jumping: in the air")
		check(A(S.Running, P, 0) == false, "standing: on the floor")
		check(A(S.Running, P, 4) == false, "settling back up after a landing: on the floor")
		check(A(S.Running, Air, 0) == true, "no floor: in the air")
	end
end

section("PR 1: still Jumping but already risen: no second push (live, the last takeoff switches)")
do
	local A = __T3("world/trajectory").jumpPending
	check(A ~= nil, "Trajectory.jumpPending exists")
	if A then
		local S = Enum.HumanoidStateType
		check(A(S.Jumping, 0) == true, "Jumping, not risen yet: the push comes")
		check(A(S.Jumping, 51.36) == false, "Jumping at 51 (pushed already, gravity since): no push again")
		check(A(S.Freefall, 0) == false, "Freefall: no push")
	end
end


-- a wedge rising along +Z from z = 0 to z = L (height H), the floor at y 0 around it; no walls (the slope and its back
-- face are never walked into in these runs)
local function wedgeWorld(deg, H)
	local k = math.tan(math.rad(deg))
	local L = H / k
	local n = Vector3.new(0, math.cos(math.rad(deg)), -math.sin(math.rad(deg)))
	local function surface(x, z)
		if z >= 0 and z <= L and math.abs(x) <= 6 then return k * z, n end
		return 0, Vector3.yAxis
	end
	local function ray(o, d)
		if math.abs(d.Y) < 1e-9 then return nil end
		-- (straight down only, as the predictor asks)
		local y, nn = surface(o.X, o.Z)
		local tt = (y - o.Y) / d.Y
		if tt < 0 or tt > 1 then return nil end
		return { pos = Vector3.new(o.X, y, o.Z), normal = nn, part = FLOOR, dist = d.Magnitude * tt }
	end
	return { ray = ray, cast = function(cf, size, d)
		if d.Y >= 0 then return nil end
		-- (the footprint going down meets the highest point of the wedge under it: across the top edge, the edge, which
		-- Roblox's Blockcast reports with a flat normal, live)
		local o = cf.Position
		local z0, z1 = o.Z - size.Z / 2, o.Z + size.Z / 2
		local y, nn = 0, Vector3.yAxis
		if z1 >= 0 and z0 <= L and math.abs(o.X) <= 6 + size.X / 2 then y, nn = k * math.min(L, z1), (z1 > L and Vector3.yAxis or n) end
		local tt = (y - o.Y) / d.Y
		if tt < 0 or tt > 1 then return nil end
		return { pos = Vector3.new(o.X, y, math.min(o.Z, L)), normal = nn, part = FLOOR, dist = d.Magnitude * tt }
	end }, L
end

section("wedge: the landing stays put through the top edge (live, frame by frame)")
-- (live 2026-11-29, a 30 degree wedge 6 high, walking up and off its top: up the slope the line said z 12.16 every
-- frame, the real landing 12.09; the last two frames on the wedge said 9.59 / 9.62 (only the footprint on it: the
-- line started from a flat floor and left it with no upward speed) and the frames in Roblox's hold after the edge
-- crept 10.32 -> 11.97 (the line didn't know it was in the hold and fell at once). Here the line from the slope is the
-- reference; a start on the edge with the floor's slope, and a start inside the hold with the time left of it, land
-- where it does)
do
	local w, L = wedgeWorld(30, 6)
	local k = math.tan(math.rad(30))
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30)))
	local vel = Vector3.new(0, 7.95, 13.86)
	local function landing(st)
		local pts = Sim.run(st, { move = Vector3.new(0, 0, 1) }, w, { time = 1.5, every = 1 / 240 })
		for i = 2, #pts do
			if pts[i].Z > L and pts[i].Y <= 3.001 then return pts[i].Z end
		end
		return nil
	end
	local ref = landing(base({ pos = Vector3.new(0, 3 + k * 3.54, 3.54), vel = vel }))
	check(ref ~= nil, "(the line from the slope lands: " .. tostring(ref) .. ")")
	-- (V3.13, live 2026-11-30: lines taken on the slope, at the top and past it in one real run landed within 0.13 of each
	-- other and of the real landing: a start on the edge is taken from the reference's own path, as the game gives it)
	local rp0 = Sim.run(base({ pos = Vector3.new(0, 3 + k * 3.54, 3.54), vel = vel }), { move = Vector3.new(0, 0, 1) }, w, { time = 1.5, every = 1 / 240 })
	local ie = 2
	while rp0[ie + 1] and rp0[ie].Z < L - 0.1 do ie = ie + 1 end
	local withN = landing(base({ pos = rp0[ie], vel = (rp0[ie] - rp0[ie - 1]) * 240, floorNormal = n }))
	check(withN and math.abs(withN - ref) < 0.3, "on the edge, with the slope it walked on: the same landing (" .. tostring(withN) .. " vs " .. tostring(ref) .. ")")
	-- (6 steps past the top in the reference's own path: still Running (6 / 240 s off the floor), Roblox's floor sensor
	-- and state table decide the rest (V3.13: no separate hold rule)
	local rp = Sim.run(base({ pos = Vector3.new(0, 3 + k * 3.54, 3.54), vel = vel }), { move = Vector3.new(0, 0, 1) }, w, { time = 1.5, every = 1 / 240 })
	local j
	for i = 2, #rp do
		if rp[i].Z > L then j = i break end
	end
	check(j ~= nil, "(the reference passes the top)")
	local tIn = 6 / 240
	local i = (j or 2) + 6
	local inHold = base({ pos = rp[i], vel = (rp[i] - rp[i - 1]) * 240, onFloor = false, offTime = tIn })
	local withHold = landing(inHold)
	check(withHold and math.abs(withHold - ref) < 0.3, "6 steps past the top, Running: the same landing (" .. tostring(withHold) .. " vs " .. tostring(ref) .. ")")
end

section("wedge: a jump from the slope jumps (the red line, live)")
-- (live 2026-11-29, walking up a 30 degree wedge: the red line peaked at 10.07, the walk's own height, and landed where
-- the green one did: no jump at all until the top edge. A jump there goes ~7.3 over where it started. On a slope the
-- real root rests 0.31 under the 3 studs straight above the slope (live): the line took that for a landing's sink and
-- its floor spring caught the jump on its second step)
do
	local w, L = wedgeWorld(30, 6)
	local k = math.tan(math.rad(30))
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30)))
	for _, z0 in ipairs({ 2.0, 3.5, 5.0 }) do
		local y0 = 3 + k * z0 - 0.31
		local st = base({ pos = Vector3.new(0, y0, z0), vel = Vector3.new(0, 7.95, 13.86), floorNormal = n })
		local pts = Sim.run(st, { move = Vector3.new(0, 0, 1), tap = true }, w, { time = 0.6, every = 1 / 240 })
		local apex = -1e9
		for _, p in ipairs(pts) do apex = math.max(apex, p.Y - y0) end
		local walk = Sim.run(st, { move = Vector3.new(0, 0, 1) }, w, { time = 0.6, every = 1 / 240 })
		-- (at the jump's top, 0.25 s in, the jump is well over the walk, which only climbs the slope; the mock's jump
		-- speed is 50 here, so its top is 6.4 over the start)
		local k25 = math.floor(0.25 * 240) + 1
		local over = pts[k25].Y - walk[k25].Y
		check(apex > 6 and over > 3.5, "from " .. z0 .. " up the slope: a jump (apex +" .. string.format("%.2f", apex) .. ", " .. string.format("%.2f", over) .. " over the walk at 0.25 s)")
	end
end

section("wedge: the landing doesn't depend on where on the slope the line starts (live, 45 degrees)")
-- (live 2026-11-29: on a 45 degree wedge the real root sits 0.4 - 0.72 under the line's straight-down rest, more near the
-- top; walking on, the line pulls itself up to its rest, so a line started mid-slope left the top from there and one
-- started on the edge left 0.72 lower: 3 frames' landings 0.5 short, then back. Real landing 9.84 - 9.94 against the
-- mid-slope line's 10.01)
do
	-- (V3.13, live 2026-11-30 at 240 FPS: the root sits 0.41 under the straight-down rest on a 45 degree wedge and 0.29 - 0.30
	-- on a 30 degree one, the same near the top; the 0.72 measured before was the old line's own start)
	for _, c in ipairs({ { 45, 0.41 }, { 30, 0.29 } }) do
		local deg, off = c[1], c[2]
		local w, L = wedgeWorld(deg, 6)
		local k = math.tan(math.rad(deg))
		local n = Vector3.new(0, math.cos(math.rad(deg)), -math.sin(math.rad(deg)))
		local vel = Vector3.new(0, 16 * math.cos(math.rad(deg)) * k, 16 * math.cos(math.rad(deg)))
		local function landing(z)
			local y = 3 + k * math.min(z, L) - off
			local pts = Sim.run(base({ pos = Vector3.new(0, y, z), vel = vel, floorNormal = n }), { move = Vector3.new(0, 0, 1) }, w, { time = 1.5, every = 1 / 240 })
			for i = 2, #pts do
				if pts[i].Z > L and pts[i].Y <= 3.001 then return pts[i].Z, pts end
			end
			return nil, pts
		end
		local ref, rp = landing(L / 3)
		check(ref ~= nil and (rp[1] - Vector3.new(0, 3 + k * L / 3 - off, L / 3)).Magnitude < 1e-6, deg .. ": the line starts at the character")
		-- (V3.13: the starts near the edge are taken from the reference's own path, the state the game gives there: live
		-- such lines landed within 0.13 of each other and of the real landing)
		local worst = 0
		for _, dz in ipairs({ -0.3, -0.1, 0, 0.1, 0.2, 0.3 }) do
			local ie = 2
			while rp[ie + 1] and rp[ie].Z < L + dz do ie = ie + 1 end
			local onF = rp[ie].Z <= L
			local pts = Sim.run(base({ pos = rp[ie], vel = (rp[ie] - rp[ie - 1]) * 240, onFloor = onF, offTime = 0, floorNormal = n }),
				{ move = Vector3.new(0, 0, 1) }, w, { time = 1.5, every = 1 / 240 })
			local got
			for i = 2, #pts do if not got and pts[i].Z > L and pts[i].Y <= 3.001 then got = pts[i].Z end end
			worst = math.max(worst, got and math.abs(got - ref) or 99)
		end
		check(worst < 0.15, deg .. " degrees: from the edge, the landing within 0.15 of the mid-slope line's (" .. string.format("%.3f", worst) .. ")")
	end
end

section("PR 3: walking up a 30 degree wedge and off its top keeps the speed along the slope (live)")
do
	-- (V3.13, live 2026-11-30, 240 FPS, a wedge 6 high, the character facing the way it walks: the line's start as
	-- TASpectrum took it (its last 8 frames' physics steps) and the real root every 20 steps after it: up the slope, the dips
	-- at the top edge as the floor sensor's rays pass it, off the top at the slope's speed (13.86 out / 8.00 up, no gravity
	-- until Freefall) and the landing. Live the line stayed within 0.098 of the real root all the way. The game itself
	-- varies with the frame times: another run from the same start was 0.2 lower at step 260 (Freefall a frame earlier))
	local w = wedgeWorld(30, 6)
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30)))
	local st = base({ pos = Vector3.new(0, 3.2701, 0.8518), vel = Vector3.new(0, 5.5124, 14.6022), floorNormal = n, state = "Running",
		frameSteps = { 1, 1, 1, 1, 1, 0, 2, 0 }, cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)) })
	local pts = Sim.run(st, { move = Vector3.new(0, 0, 1) }, w, { time = 1.6, every = 1 / 240 })
	local real = { [60] = Vector3.new(0, 5.1949, 4.3115), [120] = Vector3.new(0, 7.1917, 7.7686), [160] = Vector3.new(0, 8.4475, 10.0732),
		[180] = Vector3.new(0, 9.0090, 11.2256), [200] = Vector3.new(0, 9.6755, 12.3779), [220] = Vector3.new(0, 9.6950, 13.6895),
		[260] = Vector3.new(0, 5.6465, 16.3555), [280] = Vector3.new(0, 2.7960, 17.6885), [300] = Vector3.new(0, 2.9886, 19.0215),
		[340] = Vector3.new(0, 2.9998, 21.6875) }
	local worst, at = 0, 0
	for s, r in pairs(real) do
		local p = pts[s + 1]
		local d = p and (p - r).Magnitude or 99
		if d > worst then worst, at = d, s end
	end
	check(worst < 0.15, string.format("the line within 0.15 of the real root, up the slope, off the top and down (%.3f at step %d)", worst, at))
end

section("PR 3: a paused frame on a slope starts on the floor, not falling")
do
	local F = __T3("world/trajectory").pausedOnFloor
	check(F ~= nil, "Trajectory.pausedOnFloor exists")
	if F then
		local RUN, FALL = Enum.HumanoidStateType.Running.Value, Enum.HumanoidStateType.Freefall.Value
		check(F(nil, RUN, 7.95) == true, "running up a slope (vy 7.95): on the floor")
		check(F(nil, RUN, 0) == true, "running on flat ground: on the floor")
		check(F(nil, FALL, 0) == false, "falling: not")
		check(F({ 0.05, 0 }, RUN, 0) == false, "a coyote timer running: not")
		check(F(nil, RUN, -22.89, 16) == false, "still Running but falling faster than the walk speed (off a ledge): not")
	end
end



section("PR 4: holding jump and forward on a truss: the jump keeps the speed across it, and the truss is grabbed again in the air (live)")
do
	-- (the practice game's long truss: 2 x 2, y 6 .. 26, its face here at z = 0, the root 0.6 out climbing at 11.2; jump and
	-- the move into the truss held. Live, every physics step: jump off at 32.4 out / 43.6 up, grabbed again 2 steps after
	-- Jumping ended, 1.00 out, still flying (one controller step toward the climb speed: 41.2 up -> 22.5, 31.3 out ->
	-- 30.7), that step carried it to 1.13 out, past the reach: let go, no second jump; out to 4.34 and back down)
	local TRUSS = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-1, 6, 0), hi = Vector3.new(1, 26, 2), part = TRUSS },
	}, { [TRUSS] = { kind = "truss", top = 26 } })
	local st = base({ pos = Vector3.new(0, 10.05, -0.6), vel = Vector3.new(0, 11.2, 0), onFloor = false, offTime = 1,
		climb = { n = Vector3.new(0, 0, -1), top = 26 }, cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)) })
	local info = {}
	Sim.CLIMB_JUMP_SCALE = LIVE_CLIMB_JUMP_SCALE
	local pts = Sim.run(st, { move = Vector3.new(0, 0, 1), jump = true }, w, { time = 0.4, every = 1 / 240, info = info })
	Sim.CLIMB_JUMP_SCALE = 1
	-- (live times shifted by the harness's 2-step delay before the first jump: 0.008 s)
	local real = { [0.05] = { 1.84, 11.25 }, [0.1] = { 3.00, 11.86 }, [0.15] = { 3.80, 11.98 }, [0.2] = { 4.25, 11.61 }, [0.25] = { 4.34, 10.75 },
		[0.3] = { 4.07, 9.40 }, [0.35] = { 3.44, 7.56 } }
	for tt, r in pairs(real) do
		local p = pts[math.floor((tt - 0.008) * 240 + 0.5) + 1]
		local out = -p.Z
		check(math.abs(out - r[1]) < 0.3 and math.abs(p.Y - r[2]) < 0.3, string.format("%.2f s: out %.2f y %.2f, live %.2f / %.2f", tt, out, p.Y, r[1], r[2]))
	end
end



section("PR 4: a truss jump right after a grab keeps the speed across it (live, both ways)")
do
	local TRUSS = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-1, 6, 0), hi = Vector3.new(1, 26, 2), part = TRUSS },
	}, { [TRUSS] = { kind = "truss", top = 26 } })
	Sim.CLIMB_JUMP_SCALE = LIVE_CLIMB_JUMP_SCALE
	-- (live, the step after each grab, one step of gravity in: out / up)
	for _, c in ipairs({ { out = 0.81, v = Vector3.new(0, 27.7, -16.7), want = { 32.5, 42.8 } }, { out = 0.51, v = Vector3.new(0, 23.8, 15.4), want = { 18.4, 56.8 } } }) do
		local st = base({ pos = Vector3.new(0, 12, -c.out), vel = c.v, onFloor = false, offTime = 1,
			climb = { n = Vector3.new(0, 0, -1), top = 26 }, cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)) })
		local pts = Sim.run(st, { move = Vector3.new(0, 0, 1), jump = true }, w, { time = 3 / 240, every = 1 / 240 })
		local vout, vup = (pts[2].Z - pts[3].Z) * 240, (pts[3].Y - pts[2].Y) * 240
		check(math.abs(vout - c.want[1]) < 0.8 and math.abs(vup - c.want[2]) < 0.8,
			string.format("from %.1f out / %.1f up: %.1f / %.1f, live %.1f / %.1f", -c.v.Z, c.v.Y, vout, vup, c.want[1], c.want[2]))
	end
	Sim.CLIMB_JUMP_SCALE = 1
end



section("PR 4: jumping from the ground into a truss that starts above the head: grabbed once the root is near its bottom (live)")
do
	-- (live, jump and the move into the truss held, the truss from y 6: off the ground 1.24 out, grabbed at 0.533 s with the
	-- root at 5.19 (0.81 under the truss's bottom; at 4.98 it wasn't), jumped off at once, grabbed again 0.81 out, jumped off
	-- again: out 2.27 at 0.600, out to 4.55, landed at 1.042)
	local TRUSS = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-1, 6, 0), hi = Vector3.new(1, 26, 2), part = TRUSS },
	}, { [TRUSS] = { kind = "truss", top = 26 } })
	Sim.CLIMB_JUMP_SCALE = LIVE_CLIMB_JUMP_SCALE
	Sim.JUMP_SCALE = LIVE_JUMP_SCALE
	local st = base({ pos = Vector3.new(0, 3, -1.31), vel = Vector3.new(0, 0, 16), cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)) })
	local pts = Sim.run(st, { move = Vector3.new(0, 0, 1), jump = true }, w, { time = 0.6, every = 1 / 240 })
	Sim.CLIMB_JUMP_SCALE, Sim.JUMP_SCALE = 1, 1
	-- (times from the live 0.479 s, less the harness's 2 steps before the ground jump)
	local real = { [0.600] = { 2.27, 7.92 }, [0.650] = { 3.37, 9.34 }, [0.700] = { 4.12, 10.28 }, [0.750] = { 4.51, 10.72 }, [0.900] = { 3.54, 9.10 } }
	for tt, r in pairs(real) do
		local p = pts[math.floor((tt - 0.479 - 0.008) * 240 + 0.5) + 1]
		-- (the two grabs and jumps land within a step of live; 0.7 is what half a second of flight after them adds)
		check(math.abs(-p.Z - r[1]) < 0.7 and math.abs(p.Y - r[2]) < 0.7, string.format("%.3f s: out %.2f y %.2f, live %.2f / %.2f", tt, -p.Z, p.Y, r[1], r[2]))
	end
end



section("PR 4: touching a truss only above the probe (its bottom over the root by more than 0.9) is no grab (live 5.19 grabbed, 4.98 not)")
do
	local TRUSS = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-1, 6, 0), hi = Vector3.new(1, 26, 2), part = TRUSS },
	}, { [TRUSS] = { kind = "truss", top = 26 } })
	-- (in the air at y 4.5, flying into the face, the move held: the body's box touches the truss from 6, the probe looks up
	-- to 5.4 only)
	local st = base({ pos = Vector3.new(0, 4.5, -0.6), vel = Vector3.new(0, 0, 16), onFloor = false, offTime = 1, cf = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)) })
	local pts = Sim.run(st, { move = Vector3.new(0, 0, 1) }, w, { time = 0.3, every = 1 / 240 })
	local top = -math.huge
	for _, p in ipairs(pts) do top = math.max(top, p.Y) end
	check(top <= 4.5 + 1e-6 and pts[#pts].Y < 3.5, string.format("it falls (highest %.2f, end %.2f)", top, pts[#pts].Y))
end

section("PR 2: a bar at head height stops the line (the head collides, live)")
do
	-- (a bar from y 4.1 to 5.1 at x 10.5 .. 12.5: the torso box (root +- 1 = 2 .. 4) passes under it, the head (4 .. 5) doesn't)
	local BAR = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(10.5, 4.1, -10), hi = Vector3.new(12.5, 5.1, 10), part = BAR },
	}, {})
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0) }, w, { time = 1, every = 1 / 30 })
	check(pts[#pts].X < 10.5, "it stops at the bar (" .. tostring(pts[#pts]) .. ")")
end

section("PR 2: a wall leaning back 5 degrees is a wall, not a floor to walk up (live: the real one stopped)")
do
	-- (a face through x = 10.5 at y 0, leaning back 5 degrees: x grows by tan 5 per stud of height)
	local LEAN = {}
	local k = math.tan(math.rad(5))
	local n = Vector3.new(-math.cos(math.rad(5)), math.sin(math.rad(5)), 0)
	local w = {
		ray = function(o, d)
			if math.abs(d.Y) < 1e-9 then return nil end
			local tt = -o.Y / d.Y
			if tt < 0 or tt > 1 then return nil end
			return { pos = o + d * tt, normal = Vector3.yAxis, part = FLOOR }
		end,
		cast = function(cf, size, d)
			if d.X <= 0 then return nil end
			local o = cf.Position
			-- (the box's front-bottom corner meets the face first)
			local bottom = o.Y - size.Y / 2
			local front = o.X + size.Z / 2
			local faceX = 10.5 + k * math.max(0, bottom)
			if front > faceX then return nil end
			if front + d.X < faceX then return nil end
			local tt = (faceX - front) / d.X
			return { pos = Vector3.new(faceX, bottom, o.Z), normal = n, dist = d.Magnitude * tt, part = LEAN }
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(6, 3, 0), vel = Vector3.new(16, 0, 0) }), { move = Vector3.new(1, 0, 0), jump = true }, w, { time = 1, every = 1 / 30 })
	local beyond = false
	for _, p in ipairs(pts) do if p.X > 10.5 + k * math.max(0, p.Y - 1) then beyond = true end end
	check(not beyond, "it never gets past the face (end " .. tostring(pts[#pts]) .. ")")
end

section("PR 2: a start already inside a wall is pushed out first (a corner, live: the real one was pushed out)")
do
	local SIDE = {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-5, 0, -20), hi = Vector3.new(-3, 14, 20), part = SIDE },
	}, {})
	-- (the root at x -5.2, the 2 wide body from -6.2 to -4.2: 0.8 inside the wall; walking +X into it)
	local pts = Sim.run(base({ pos = Vector3.new(-5.2, 3, 0), vel = Vector3.zero, cf = CFrame.lookAt(Vector3.zero, Vector3.new(1, 0, 0)) }), { move = Vector3.new(1, 0, 0) }, w,
		{ time = 1, every = 1 / 30 })
	check(pts[#pts].X < -5, "it ends on its own side of the wall (" .. tostring(pts[#pts]) .. ")")
end


section("PR 2: sliding along a wall into a corner at 60 degrees, jumping: the line stays in the corner (live)")
do
	-- (the walls battery's corner: a wall across z = -1 .. 1 and one across x = -5 .. -3; the character pressed against the
	-- second one, walking (0.866, 0, 0.5); live it stays in the corner, the line went through the second wall. Live the
	-- root was at x -5.50 still facing +X (it can't turn into the wall): the line's body, turned to the walk at once, is
	-- 0.33 inside the wall there)
	local W1, W2 = {}, {}
	local w = boxWorld({
		{ lo = Vector3.new(-40, -1, -40), hi = Vector3.new(40, 0, 40), part = FLOOR },
		{ lo = Vector3.new(-10, 0, -1), hi = Vector3.new(10, 14, 1), part = W1 },
		{ lo = Vector3.new(-5, 0, -19), hi = Vector3.new(-3, 14, 1), part = W2 },
	}, {})
	local dir = Vector3.new(math.sin(math.rad(60)), 0, math.cos(math.rad(60)))
	for _, jmp in ipairs({ false, true }) do
		-- (-5.5: the live start, the body still facing +X; the others already facing the walk, as far from the wall as that
		-- body rests)
		for _, s in ipairs({ { -5.5, Vector3.xAxis }, { -5.85, dir }, { -5.9, dir } }) do
			local x = s[1]
			local pts = Sim.run(base({ pos = Vector3.new(x, 3, -6.5), vel = Vector3.new(0, 0, 4), cf = CFrame.lookAt(Vector3.zero, s[2]) }), { move = dir, jump = jmp }, w,
				{ time = 1.2, every = 1 / 30 })
			local worst = -math.huge
			for _, p in ipairs(pts) do worst = math.max(worst, p.X) end
			check(worst < -5, string.format("%s from x %.2f: never past the wall (largest x %.2f)", jmp and "jump" or "walk", x, worst))
		end
	end
end

section("phase 3 bugs: the launcher query runs per quarter stud moved, not per step")
do
	local w = launchWorld()
	local q, launcher = 0, w.launcher
	w.launcher = function(...) q = q + 1 return launcher(...) end
	Sim.run(base({ pos = Vector3.new(0, 3, 0) }), { move = Vector3.zero, jump = true }, w, { time = 1, every = 1 / 30 })
	check(q > 0 and q < 100, "a held jump in place: " .. q .. " queries in 240 steps")
end

section("phase 2 review: a pad touched from below bounces")
do
	-- (a pad as a ceiling at y = 9 that pushes down: RelativeForce, its -RightVector pointing down)
	local CEIL = {}
	local w = kitWorld()
	local floorRay = w.ray
	w.ray = function(o, d)
		if d.Y > 0 then
			local t = (9 - o.Y) / d.Y
			if t >= 0 and t <= 1 then return { pos = o + d * t, normal = Vector3.new(0, -1, 0), part = CEIL } end
			return nil
		end
		return floorRay(o, d)
	end
	local effect = w.effect
	w.effect = function(part)
		if part == CEIL then return { kind = "bounce", power = 100, relative = Vector3.new(0, -100, 0) } end
		return effect(part)
	end
	local pts = Sim.run(base({ pos = Vector3.new(0, 3, 0) }), { move = Vector3.zero, tap = true }, w, { time = 0.4, every = 1 / 60 })
	local fastest = 0
	for k = 2, #pts do fastest = math.min(fastest, (pts[k].Y - pts[k - 1].Y) * 60) end
	check(fastest < -60, "pushed down by the pad, not just stopped (" .. fastest .. ")")
end

section("predictor: a start inside a part")
do
	local block = part("Block", Vector3.new(6, 6, 6), Vector3.new(-120, 3, 0))
	local st = startNow({ pos = Vector3.new(-120, 3, 0), vel = Vector3.zero, onFloor = true })
	local ok, pts = pcall(Sim.run, st, { move = Vector3.new(1, 0, 0), jump = false }, W, { time = 1, every = 1 / 30 })
	check(ok and type(pts) == "table", "no error")
	local far = 0
	if ok then for _, p in ipairs(pts) do far = math.max(far, (p - st.pos).Magnitude) end end
	check(far <= 16 + 0.1, "nothing shoots off (" .. far .. ")")
	block:Destroy()
end
hum:Move(Vector3.zero)
M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil

-- ------------------------------------------------------------------------------------------------ the lines
local TR = E.trajectory
-- the green and red lines' segments shown (not the TAS path's)
local function predicted()
	local d = TR.draw
	return d and ((d.shown.green or 0) + (d.shown.red or 0)) or 0
end
local function shownSegments()
	local n = 0
	for _, d in ipairs(game:GetDescendants()) do
		if d.ClassName == "LineHandleAdornment" and d.Visible and d.Parent then n = n + 1 end
	end
	for _, d in ipairs(game:GetService("CoreGui"):GetDescendants()) do
		if d.ClassName == "LineHandleAdornment" and d.Visible and d.Parent then n = n + 1 end
	end
	return n
end
M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
s:set("showTrajectory", 1)
key(Enum.KeyCode.One)
M.steps(2)

section("lines: drawn in Idle")
place(Vector3.new(0, 3, 0))
M.steps(6)
check(TR ~= nil and TR.lines.green ~= nil and #TR.lines.green > 1, "a green line")
check(TR and TR.lines.red ~= nil, "and a red one (on the floor a jump can start)")
check(shownSegments() > 0, "drawn")

section("lines: standing still, nothing to recompute")
do
	local r0 = TR.runs or 0
	M.steps(12)
	eq((TR.runs or 0) - r0, 0, "no prediction while nothing changes")
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(6)
	check((TR.runs or 0) > r0, "moving again: predicted again")
	place(Vector3.new(0, 3, 0))
	M.steps(6)
end
do
	-- (each line has its own share of the budget: a green line that runs out leaves red its own time)
	-- (31 marks for 1 s, plus a point on every step of the landing since PR 1)
	check(TR.lines.red ~= nil and #TR.lines.red >= 31, "red has all its points (" .. tostring(TR.lines.red and #TR.lines.red) .. ")")
end

section("lines: holding jump shows only green")
M.pressKey(Enum.KeyCode.Space)
M.steps(6)
check(TR.lines.green ~= nil and TR.lines.red == nil, "only green")
M.releaseKey(Enum.KeyCode.Space)
place(Vector3.new(0, 3, 0))
M.steps(6)

section("lines: in the air past coyote time, only green")
place(Vector3.new(0, 60, 0))
M.steps(20)
check(TR.lines.green ~= nil and TR.lines.red == nil, "only green (" .. tostring(TR.lines.red) .. ")")
place(Vector3.new(0, 3, 0))
M.steps(6)

section("lines: Show Trajectory In = Create, nothing in Idle")
s:set("showTrajectoryIn", "Create")
M.steps(6)
check(TR.lines.green == nil and shownSegments() == 0, "nothing in Idle")

section("lines: paused in Create, from the frame shown")
key(Enum.KeyCode.Two)
M.steps(2)
E.modes:request("unpause")
hum:Move(Vector3.new(1, 0, 0))
M.steps(20)
E.modes:request("pause")
M.steps(2)
hum:Move(Vector3.zero)
E.modes:seek(5)
M.steps(4)
do
	local want = E.char:cframeAt(E.tl, E.frame).Position
	check(TR.lines.green ~= nil and (TR.lines.green[1] - want).Magnitude < 1e-3, "the line starts on the paused frame")
	check(TR.lines.green ~= nil and (TR.lines.green[2] - TR.lines.green[1]).Magnitude > 0.01,
		"with the frame's own speed (it was recorded walking; the held character has none)")
end
s:set("showTrajectoryIn", "Idle")
E.modes:seek(6)
M.steps(4)
check(TR.lines.green == nil and predicted() == 0, "Show Trajectory In = Idle: nothing while paused in Create")
s:set("showTrajectoryIn", "Idle,Create")

section("TAS path: the recorded run thinned to its turns, broken at teleports, ticks where jumps start")
do
	local P = __T3("world/trajectory").pathPoints
	check(P ~= nil, "Trajectory.pathPoints exists")
	if P then
		local JUMP = Enum.HumanoidStateType.Jumping.Value
		local RUN = Enum.HumanoidStateType.Running.Value
		local pos, states = {}, {}
		for i = 1, 100 do pos[i] = Vector3.new(i * 0.2, 3, 0); states[i] = RUN end
		local line = P(pos, states)
		eq(#line.points, 2, "a straight walk: one segment")
		for i = 101, 200 do pos[i] = Vector3.new(20, 3, (i - 100) * 0.2); states[i] = RUN end
		line = P(pos, states)
		eq(#line.points, 3, "a corner: two segments")
		check((line.points[2] - Vector3.new(20, 3, 0)).Magnitude < 0.25, "the corner kept")
		pos[201] = Vector3.new(500, 3, 500); states[201] = RUN
		pos[202] = Vector3.new(500.2, 3, 500); states[202] = RUN
		line = P(pos, states)
		local breaks = 0
		for _, p in ipairs(line.points) do if p == false then breaks = breaks + 1 end end
		eq(breaks, 1, "a teleport breaks the line")
		states[50], states[51] = JUMP, JUMP
		line = P(pos, states)
		local ticks = 0
		for _, p in ipairs(line.jumps) do if p ~= false then ticks = ticks + 1 end end
		eq(ticks, 2, "one jump: one tick (two points)")
		-- (a minute at 240 FPS: 14,400 frames of a zigzag stay a few hundred segments)
		local big, bs = {}, {}
		for i = 1, 14400 do big[i] = Vector3.new(i * 16 / 240, 3, ((math.floor(i / 120) % 2 == 0) and (i % 120) or (120 - i % 120)) * 16 / 240); bs[i] = RUN end
		local t0 = os.clock()
		local bl = P(big, bs)
		check(#bl.points < 600, "a minute's zigzag: " .. #bl.points .. " points")
		check(os.clock() - t0 < 0.5, "worked out quickly (" .. string.format("%.3f", os.clock() - t0) .. " s)")
	end
end

section("TAS path: drawn in Test and paused in Create, for the whole run")
do
	key(Enum.KeyCode.Two)
	M.steps(2)
	E.modes:request("unpause")
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(30)
	hum:Move(Vector3.new(0, 0, 1))
	M.steps(30)
	E.modes:request("pause")
	hum:Move(Vector3.zero)
	M.steps(3)
	local n = E.tl:count()
	local first, last = E.char:cframeAt(E.tl, 1).Position, E.char:cframeAt(E.tl, n).Position
	s:set("showTasPath", 1)
	M.steps(3)
	local pts = TR.path and TR.path.points
	check(pts ~= nil and #pts >= 3, "paused in Create: the path (" .. tostring(pts and #pts) .. " points)")
	if pts and #pts >= 2 then
		check((pts[1] - first).Magnitude < 1e-3 and (pts[#pts] - last).Magnitude < 1e-3, "from the run's first frame to its last")
	end
	check(TR.draw and (TR.draw.shown.path or 0) > 0, "drawn")
	do
		local seg = TR.draw.pools.path and TR.draw.pools.path[1]
		eq(seg and seg.Color3, Color3.fromRGB(0, 170, 255), "blue by default")
		s:set("tasPathColor", "#FF00FF")
		M.steps(3)
		seg = TR.draw.pools.path and TR.draw.pools.path[1]
		eq(seg and seg.Color3, Color3.fromHex("FF00FF"), "TAS Path Colour: redrawn in it")
		s:set("tasPathColor", "#00AAFF")
		M.steps(3)
	end
	E.modes:request("test")
	M.steps(5)
	check(TR.draw and (TR.draw.shown.path or 0) > 0, "in Test: drawn")
	s:set("showTasPath", 0)
	M.steps(3)
	check(TR.draw and (TR.draw.shown.path or 0) == 0, "Show TAS Path off: hidden")
	s:set("showTasPath", 1)
	M.steps(3)
	key(Enum.KeyCode.One)
	M.steps(4)
	check(TR.draw and (TR.draw.shown.path or 0) == 0, "in Idle: hidden")
	local row = Settings.byKey.showTasPath
	check(row ~= nil and row.section == "Trajectory", "Show TAS Path, in the Trajectory section")
end

section("a slow device: the line takes more frames, it isn't cut (live: every PC line was cut at 3 ms, phones far more)")
do
	key(Enum.KeyCode.One)
	M.steps(4)
	place(Vector3.new(0, 3, 0))
	M.steps(6)
	local root, h2 = E.char.hrp, E.char.hum
	-- (a slow device: every os.clock() call is 0.2 ms of work, the 3 ms budget runs out after ~15 simulated frames)
	local step0 = M.clockStep
	M.clockStep = 2e-4
	TR:clear()
	TR.lines = {}
	h2:Move(Vector3.new(1, 0, 0))
	local full = false
	for _ = 1, 400 do
		M.step(1 / 60)
		local g = TR.lines.green
		if g and #g > 1 and (g[1] - root.Position).Magnitude < 1.5 and (g[#g] - g[1]).Magnitude > 13 then full = true break end
	end
	check(full, "a 1 s walking line reaches about 16 studs ahead (" .. tostring(TR.lines.green and #TR.lines.green) .. " points)")
	local g = TR.lines.green
	check(g ~= nil and (g[1] - root.Position).Magnitude < 1.5, "and starts where the character is now, not where it was")
	-- (while the next one is worked out, the line shown keeps starting at the character as it walks along it)
	local worst = 0
	for _ = 1, 30 do
		M.step(1 / 60)
		local gg = TR.lines.green
		if gg and #gg > 1 then worst = math.max(worst, (gg[1] - root.Position).Magnitude) end
	end
	check(worst < 0.6, "every frame the line starts at the character (" .. string.format("%.2f", worst) .. " at most)")
	h2:Move(Vector3.zero)
	M.clockStep = step0
	M.steps(10)
end

section("lines: in Test only when Show Trajectory In has Test")
E.modes:request("test")
M.steps(6)
check(TR.lines.green == nil and predicted() == 0, "Idle,Create: nothing while testing")
s:set("showTrajectoryIn", "Idle,Create,Test")
M.steps(6)
check(TR.lines.green ~= nil and shownSegments() > 0, "with Test ticked: the lines while testing")
s:set("showTrajectoryIn", "Idle,Create")
key(Enum.KeyCode.One)
M.steps(4)

section("lines: off hides them")
place(Vector3.new(0, 3, 0))
M.steps(6)
check(shownSegments() > 0, "(shown)")
s:set("showTrajectory", 0)
M.steps(1)
eq(shownSegments(), 0, "all hidden at once")
s:set("showTrajectory", 1)
M.steps(6)

section("lines: respawn")
do
	local errs0 = #E.errs.last
	local old = E.char.model
	old.Parent = nil
	M.steps(4)
	check(TR.lines.green == nil, "no line without a character")
	local ch2 = M.makeCharacter(Vector3.new(0, 3, 0))
	M.player.CharacterAdded:Fire(ch2)
	local g2 = 0
	while not E.char:loaded() and g2 < 100 do M.step(1 / 60); g2 = g2 + 1 end
	M.steps(6)
	check(TR.lines.green ~= nil, "back with the new character")
	eq(#E.errs.last, errs0, "no error (" .. tostring(E.errs.last[#E.errs.last]) .. ")")
	hrp, hum = E.char.hrp, E.char.hum
end

section("lines: the time budget cuts the line, not the frame")
s:set("trajectoryTime", 5)
TR.budget = 0
M.steps(6)
check(TR.lines.green ~= nil and #TR.lines.green < 5 * 30 + 1, "cut short (" .. tostring(TR.lines.green and #TR.lines.green) .. " points)")
TR.budget = nil
s:set("trajectoryTime", 1)
s:set("showTrajectory", 0)
M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil

-- ------------------------------------------------------------------------------------------------ review fixes
local function drawnSegments()
	-- (a segment counts only inside a ScreenGui that is switched on: a disabled one draws nothing, live)
	local n = 0
	for _, root in ipairs({ game:GetService("CoreGui"), game }) do
		for _, d in ipairs(root:GetDescendants()) do
			if d.ClassName == "LineHandleAdornment" and d.Visible and d.Parent then
				local sg = d:FindFirstAncestorWhichIsA("ScreenGui")
				if sg == nil or sg.Enabled then n = n + 1 end
			end
		end
	end
	return n
end
M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
s:set("showTrajectory", 1)
s:set("trajectoryTime", 1)
key(Enum.KeyCode.One)
M.steps(2)

section("review: the lines draw in TASpectrum too")
s:set("interface", "HappaTAS")
M.steps(2)
place(Vector3.new(0, 3, 0))
hum:Move(Vector3.new(1, 0, 0))
M.steps(8)
check(drawnSegments() > 0, "drawn while the interface is TASpectrum (" .. drawnSegments() .. ")")
s:set("interface", "Tasability")
M.steps(2)
hum:Move(Vector3.zero)

section("the line's start: the body's turning speed, and no turning in shift lock / first person")
place(Vector3.new(-60, 3, 0))
M.steps(4)
do
	hrp.AssemblyAngularVelocity = Vector3.new(0, 3.5, 0)
	local st = TR:start(false)
	near(st.spin or 0, 3.5, 1e-9, "the root's spin about +Y")
	check(st.autoRotate == true, "AutoRotate on, rotation type MovementRelative: it turns")
	local ugs = UserSettings():GetService("UserGameSettings")
	ugs.RotationType = Enum.RotationType.CameraRelative
	check(TR:start(false).autoRotate == false, "shift lock / first person (CameraRelative): no turning")
	ugs.RotationType = Enum.RotationType.MovementRelative
	hum.AutoRotate = false
	check(TR:start(false).autoRotate == false, "Humanoid.AutoRotate off: no turning")
	hum.AutoRotate = true
	hrp.AssemblyAngularVelocity = Vector3.zero
	-- (3.17: the rest height is the character's: live R6 3 + Hip Height)
	near(TR:start(false).ground, 3, 1e-9, "R6, Hip Height 0: the root rests 3 over the floor")
	hum.HipHeight = 2
	near(TR:start(false).ground, 5, 1e-9, "Hip Height 2: 5")
	hum.HipHeight = 0
end

section("review: a jump going up is not jumped again")
place(Vector3.new(-60, 3, 0))
M.steps(4)
hum.Jump = true
M.steps(3)
do
	local v = hrp.AssemblyLinearVelocity
	check(v.Y > 0, "(rising: " .. v.Y .. ")")
	local st = TR:start(false)
	check(not Sim.canJump(st), "no jump can start mid-jump")
	TR.key = nil
	M.steps(4)
	check(TR.lines.red == nil, "no red line mid-jump")
end
for _ = 1, 60 do M.step(1 / 60) end
place(Vector3.new(0, 3, 0))
M.steps(4)

section("review: a paused falling frame without coyote data is not on the floor")
key(Enum.KeyCode.Two)
M.steps(2)
place(Vector3.new(0, 30, 0))
E.modes:request("unpause")
M.steps(10)
E.modes:request("pause")
M.steps(2)
do
	local n = E.tl:count()
	E.modes:seek(n - 2)
	M.steps(2)
	E.tl:setList("CY", E.frame, nil) -- (a run loaded from a file has no CY)
	local st = TR:start(true)
	check(st.vel.Y < -1, "(falling: " .. st.vel.Y .. ")")
	check(not st.onFloor, "not on the floor")
end
key(Enum.KeyCode.One)
M.steps(4)

section("speed hack: under Frame Step the line is the 1x line, in game time")
-- (dzr's item 5: exact at every speed. Frame Step runs Roblox's physics on a share of the frames and holds it on
-- the rest; the line is drawn in game time, so on any frame, held or not, it must be where the root will be after
-- the steps that run. Live the walk went 19.4 studs a game second at 0.5x until Fixed stepping, test_fixedstep)
do
	local function fsCompare(speed, from, move, time, warm)
		s:set("speedHackModes", "Idle,Create")
		s:set("speedHackSpeed", speed)
		s:set("speedHack", speed < 1 and 1 or 0)
		place(from)
		M.steps(2)
		hum:Move(move)
		local ran, g0 = 0, 0
		while ran < (warm or 0.2) * 240 and g0 < 240 * 30 do
			M.step(1 / 240)
			g0 = g0 + 1
			if speed == 1 or E.time:stepDt() > 0 then ran = ran + 1 end
		end
		local st = TR:start(false)
		local pts = Sim.run(st, { move = move, jump = false }, W, { time = time, every = 1 / 240 })
		local worst, k, guard = 0, 1, 0
		while k < #pts and guard < 240 * time * 12 do
			M.step(1 / 240)
			guard = guard + 1
			if speed == 1 or E.time:stepDt() > 0 then
				k = k + 1
				worst = math.max(worst, (pts[k] - hrp.Position).Magnitude)
			end
		end
		s:set("speedHack", 0)
		hum:Move(Vector3.zero)
		M.steps(2)
		return worst, k == #pts
	end
	for _, sp in ipairs({ 1, 0.5, 0.25, 0.1 }) do
		local w, all = fsCompare(sp, Vector3.new(-60, 3, 0), Vector3.new(1, 0, 0), 0.5)
		check(all and w < 0.002, sp .. "x: walking, on the real walk (" .. w .. ")")
	end
	for _, sp in ipairs({ 1, 0.25 }) do
		local w, all = fsCompare(sp, Vector3.new(30, 3, 0), Vector3.new(1, 0, 0), 1.0, 0.05)
		check(all and w < 0.06, sp .. "x: walking off the edge, on the real fall (" .. w .. ")")
	end
	check(E.time:stepping() == false, "Frame Step off again")
end

section("truss: the line knows the frame rate (physics steps a frame)")
do
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	for _ = 1, 60 do M.step(1 / 60) end
	local k60 = TR:start(false).stepsPerFrame
	check(k60 and math.abs(k60 - 4) < 0.2, "60 FPS: 4 steps a frame (" .. tostring(k60) .. ")")
	for _ = 1, 120 do M.step(1 / 240) end
	local k240 = TR:start(false).stepsPerFrame
	check(k240 and math.abs(k240 - 1) < 0.2, "240 FPS: 1 (" .. tostring(k240) .. ")")
	for _ = 1, 4 do M.step(1) end -- (a hitch: one very long frame doesn't make it a 240-step frame rate)
	local kHitch = TR:start(false).stepsPerFrame
	check(kHitch and kHitch <= 8, "at most 8 after a hitch (" .. tostring(kHitch) .. ")")
	for _ = 1, 120 do M.step(1 / 240) end
end

section("wedge: the line's start remembers the slope (top edge, then Roblox's hold)")
do
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30)))
	local under = n
	TR.floorUnder = function() return under end
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:ChangeState(Enum.HumanoidStateType.Running)
	local st = TR:start(false)
	check(st.onFloor and st.floorNormal == n, "on a slope: its normal")
	under = nil -- (on the top edge: the ray under the root misses, only the footprint is on it)
	st = TR:start(false)
	check(st.onFloor and st.floorNormal == n, "on the edge: the slope it walked on")
	eq(st.slopeHold, nil, "no hold on the floor")
	hum.FloorMaterial = Enum.Material.Air
	TR.air = 0.03
	st = TR:start(false)
	check(not st.onFloor and st.slopeHold and math.abs(st.slopeHold - (26 / 240 - 0.03)) < 1e-9, "Running over air off a slope: inside the hold (" .. tostring(st.slopeHold) .. ")")
	TR.air = 0.2
	st = TR:start(false)
	eq(st.slopeHold, nil, "past the hold: none")
	TR.air = 0.03
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	st = TR:start(false)
	eq(st.slopeHold, nil, "Freefall: none")
	hum:ChangeState(Enum.HumanoidStateType.Running)
	st = TR:start(false)
	eq(st.slopeHold, nil, "the slope is forgotten after Freefall")
	under = Vector3.yAxis
	hum.FloorMaterial = Enum.Material.Plastic
	st = TR:start(false)
	hum.FloorMaterial = Enum.Material.Air
	st = TR:start(false)
	eq(st.slopeHold, nil, "off a flat floor: no hold (gravity from the first step, live)")
	-- (3.5: a floor tilted by a millionth is a slope too, and the line knows which way it goes)
	under = Vector3.new(-1.3e-5, 1, 0)
	hum.FloorMaterial = Enum.Material.Plastic
	st = TR:start(false)
	hum.FloorMaterial = Enum.Material.Air
	st = TR:start(false)
	check(st.slopeHold and st.floorNormal == under, "off one tilted by a millionth: a hold, with its normal")
	TR.floorUnder = nil -- (back to the class's own)
	TR.air = 0
	hum.FloorMaterial = Enum.Material.Plastic
	place(Vector3.new(0, 3, 0))
	M.steps(4)
end

section("3.5: a line started just off an edge knows the walk the character left the floor with")
do
	M.steps(4)
	place(Vector3.new(30, 3, 0))
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(6)
	local ws = hum.WalkSpeed
	check(TR:start(false).walkKept ~= nil and (TR:start(false).walkKept - Vector3.new(ws, 0, 0)).Magnitude < 1e-6, "on the floor: this walk")
	hum.FloorMaterial = Enum.Material.Air
	TR.air = 0.02
	-- (the frame the floor is gone: what it walked the frame before)
	hum:Move(Vector3.new(0, 0, 1))
	TR:onFrameEnd(1 / 60)
	TR:onFrameEnd(1 / 60)
	local st = TR:start(false)
	check(st.walkKept and (st.walkKept - Vector3.new(ws, 0, 0)).Magnitude < 1e-6, "off it: the walk before, not the keys now (" .. tostring(st.walkKept) .. ")")
	check(st.cameFrom ~= "Climbing", "it wasn't climbing")
	hum.FloorMaterial = Enum.Material.Plastic
	hum:Move(Vector3.zero)
	place(Vector3.new(0, 3, 0))
	M.steps(4)
end

section("review: coyote time counts game time (speed hack)")
do
	local realRate = E.time.rate
	E.time.rate = function() return 0.1 end
	place(Vector3.new(30, 3, 0))
	hum:Move(Vector3.new(1, 0, 0))
	local g0 = 0
	while hrp.Position.X < 40.5 and g0 < 200 do M.step(1 / 60); g0 = g0 + 1 end
	for _ = 1, 12 do M.step(1 / 60) end -- (0.2 s of real time off the floor = 0.02 s of game time)
	check(TR:start(false).offTime < 0.13, "0.2 s real at 0.1x is inside coyote time (" .. TR:start(false).offTime .. ")")
	E.time.rate = realRate
	hum:Move(Vector3.zero)
	place(Vector3.new(0, 3, 0))
	M.steps(4)
end

section("mobile: the stick's strength (a phone's thumbstick, a gamepad)")
-- (live 2026-11-29: Humanoid:Move at half length walks at 8 with MoveDirection still length 1; the strength is only in
-- the control script's move vector, PlayerModule.controls.activeController.moveVector)
do
	local saved = TR.controlsFound
	TR.controlsFound = { activeController = { moveVector = Vector3.new(0, 0, -0.5) } }
	eq(TR:stickScale(), 0.5, "half pushed: 0.5")
	TR.controlsFound.activeController.moveVector = Vector3.new(1, 0, -1)
	eq(TR:stickScale(), 1, "a keyboard diagonal: 1")
	TR.controlsFound.activeController.moveVector = Vector3.zero
	eq(TR:stickScale(), 1, "let go: 1 (MoveDirection is zero then)")
	TR.controlsFound = { activeController = {} }
	eq(TR:stickScale(), 1, "no move vector: 1")
	TR.controlsFound = { activeController = { moveVector = Vector3.new(0.3, 0, 0) } }
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(0.3, 0, 0))
	M.steps(10)
	eq(hum.MoveDirection.Magnitude, 1, "(the mock's MoveDirection is length 1, as Roblox's)")
	local worst = compare(startNow(), { move = Vector3.new(0.3, 0, 0), jump = false }, 1)
	check(worst < 0.002, "a 0.3 stick: the line walks with the real one (" .. worst .. ")")
	s:set("showTrajectory", 1)
	TR.key = nil
	M.steps(2)
	local g = TR.lines.green
	local run = g and (g[#g] - g[1]) or Vector3.zero
	local t = s:get("trajectoryTime")
	check(math.abs(run.X - 0.3 * 16 * t) < 0.3, "the drawn line goes 0.3 x 16 x the time (" .. run.X .. " for " .. t .. " s)")
	hum:Move(Vector3.zero)
	TR.controlsFound = saved
	M.steps(2)
end

section("mobile: the jump button is a held jump")
-- (Roblox's touch jump button sets Humanoid.Jump while it is held, like Space)
do
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(4)
	check(TR.lines.red ~= nil, "nothing held: a red line")
	hum.Jump = true
	TR.key = nil
	E.trajectory:onFrameEnd(1 / 60)
	check(TR:jumpHeld(), "Humanoid.Jump on: held")
	eq(TR.lines.red, nil, "held: no red line")
	hum.Jump = false
	hum:Move(Vector3.zero)
	M.steps(4)
end

section("look: Trajectory Thickness and the lines' colours (Dashed Jump Line removed)")
do
	local S = __T3("engine/settings")
	local defT = S.byKey.trajectoryThickness
	check(defT ~= nil and defT.classicToo == true, "Trajectory Thickness, in TASpectrum too")
	eq(s:get("trajectoryThickness"), 6, "6 px by default (the old width)")
	eq(defT.min, 2, "2 px at least")
	eq(defT.max, 16, "16 px at most")
	eq(S.byKey.trajectoryDashed, nil, "no Dashed Jump Line setting")
	local want = { trajectoryColor = "#00FF00", trajectoryJumpColor = "#FF3C3C", tasPathColor = "#00AAFF", tasPathJumpColor = "#FFDC00" }
	for key, hex in pairs(want) do
		local d = S.byKey[key]
		check(d ~= nil and d.kind == "color" and d.default == hex and d.classicToo == true and d.section == "Trajectory",
			key .. ": a colour (" .. hex .. "), in the Trajectory section of both interfaces")
	end
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(1, 0, 0))
	local function shown(id)
		local n, th, col = 0, nil, nil
		for _, a in ipairs(TR.draw.pools[id] or {}) do
			if a.Visible then n = n + 1; th = a.Thickness; col = a.Color3 end
		end
		return n, th, col
	end
	s:set("trajectoryThickness", 10)
	TR.key = nil
	M.steps(2)
	local _, thG, cG = shown("green")
	local _, thR, cR = shown("red")
	eq(thG, 10, "green 10 px")
	eq(thR, 10, "red 10 px")
	eq(cG, Color3.fromRGB(0, 255, 0), "green by default")
	eq(cR, Color3.fromRGB(255, 60, 60), "red by default")
	s:set("trajectoryColor", "#123456")
	s:set("trajectoryJumpColor", "#ABCDEF")
	TR.key = nil
	M.steps(2)
	local _, _, cG2 = shown("green")
	local _, _, cR2 = shown("red")
	eq(cG2, Color3.fromHex("123456"), "the walk line in its colour")
	eq(cR2, Color3.fromHex("ABCDEF"), "the jump line in its colour")
	s:set("trajectoryColor", "not a colour")
	eq(s:get("trajectoryColor"), "#123456", "a value that isn't a colour isn't taken")
	local colorOf = __T3("world/trajectory").colorOf
	eq(colorOf({ get = function() return "nope" end }, "x", Color3.new(0, 1, 0)), Color3.new(0, 1, 0), "a broken saved value: the default colour")
	eq(colorOf({ get = function() return "#FF0000" end }, "x", Color3.new(0, 1, 0)), Color3.fromRGB(255, 0, 0), "and a good one read")
	do
		s:set("interface", "HappaTAS")
		M.steps(2)
		local Picker = __T3("ui/classic/colorpicker")
		local okP, pk = pcall(Picker.open, ui.classic, "trajectoryColor")
		check(okP and pk ~= nil, "TASpectrum's colour picker opens for Trajectory Colour (" .. tostring(okP and "" or pk) .. ")")
		if okP and pk then
			local h, sat, v = Color3.fromHex("123456"):ToHSV()
			check(math.abs(pk.h - h) < 1e-3 and math.abs(pk.s - sat) < 1e-3 and math.abs(pk.v - v) < 1e-3, "starting from the colour set")
			pcall(function() pk:close() end)
		end
		s:set("interface", "Tasability")
		M.steps(2)
	end
	s:set("trajectoryColor", "#00FF00")
	s:set("trajectoryJumpColor", "#FF3C3C")
	s:set("trajectoryThickness", 6)
	hum:Move(Vector3.zero)
	M.steps(2)
end

section("mobile: a touch screen updates the line at most 20 times a second")
do
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(2)
	-- (a curve: new keys every frame, so no line drawn can be kept)
	local a = 0
	local function curve() a = a + 0.05; hum:Move(Vector3.new(math.cos(a), 0, math.sin(a))); M.step(1 / 60) end
	local r0 = TR.runs
	for _ = 1, 60 do curve() end
	local pc = TR.runs - r0
	TR.touchOnly = true
	r0 = TR.runs
	for _ = 1, 60 do curve() end
	local tc = TR.runs - r0
	TR.touchOnly = false
	check(pc >= 55, "a PC: every frame while moving (" .. pc .. ")")
	check(tc >= 55, "a touch screen: every frame too (3.19; 20 a second before) (" .. tc .. ")")
	hum:Move(Vector3.zero)
	M.steps(2)
end

section("the lines stay on the character every frame (live: PC every 2nd frame, a phone 17 a second, the jump arc behind)")
-- (a line takes more than a frame's budget to work out: it starts where the character was when it began. Live at 60
-- FPS walking at 16 studs/s the jump arc took off up to 0.8 studs behind on a PC and 1.07 with a phone's 20 updates a
-- second. The jump arc is a jump from now: it is moved to start at the character; both lines follow every frame)
do
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(6)
	for _, case in ipairs({ { false, 0.00002 }, { true, 0.00002 }, { true, nil } }) do
		local touch = case[1]
		TR.touchOnly = touch
		TR.budget = case[2] -- (0.00002: every line takes several frames, as on a slow device; nil: a phone's frames between its 20 updates a second)
		local worst, moved, frames, lastRed = 0, 0, 0, nil
		for _ = 1, 40 do
			M.step(1 / 60)
			local red = TR.lines.red
			if red and red[1] and red[2] then
				frames = frames + 1
				local p = E.char.hrp.Position
				local tk = TR.raw and TR.raw.red and TR.raw.red[1]
				if tk then
					local off = TR.lines.red[2] - p
					worst = math.max(worst, -(off.X)) -- (how far the arc's next point is behind the character)
				end
				if red[1] ~= lastRed then moved = moved + 1 end
				lastRed = red[1]
			end
		end
		local name = (touch and "a phone" or "a PC") .. (case[2] and ", slow" or "")
		check(frames >= 30, name .. ": a jump line shown (" .. frames .. " frames)")
		check(worst < 0.02, name .. ": the jump arc never starts behind the character (" .. string.format("%.3f", worst) .. " studs)")
		check(moved >= frames - 1, name .. ": the lines move every frame (" .. moved .. " of " .. frames .. ")")
	end
	TR.budget, TR.touchOnly = nil, false
	hum:Move(Vector3.zero)
	M.steps(2)
end

section("walking straight on: the line drawn is kept while the character is on it (live: 2.6 ms a frame redoing it)")
-- (the same keys, the same velocity and the character still on the line: working it out again gives the same line;
-- it is redone at least every 0.1 s of game time, and at once when the keys, the speed or the path change)
do
	s:set("showTrajectory", 1)
	place(Vector3.new(-60, 3, 0))
	M.steps(2)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(30) -- (up to walking speed)
	local runs0 = TR.runs
	for _ = 1, 60 do M.step(1 / 60) end
	local runs = TR.runs - runs0
	check(runs >= 8 and runs <= 14, "1 s walking straight at 60 FPS: the line worked out 8 - 14 times, not 60 (" .. runs .. ")")
	-- (what is shown is what a fresh line would show)
	local kept = TR.lines.green
	local keptEnd = kept[#kept]
	local keptRed = TR.lines.red and TR.lines.red[#TR.lines.red]
	TR.key = nil
	M.step(1 / 60)
	local fresh = TR.lines.green
	local d = (fresh[#fresh] - keptEnd).Magnitude
	check(d < 0.6, "the kept line ends where a fresh one does (" .. string.format("%.3f", d) .. " studs, one frame's walk 0.27)")
	local dr = keptRed and TR.lines.red and (TR.lines.red[#TR.lines.red] - keptRed).Magnitude or 99
	check(dr < 0.6, "the kept jump arc lands where a fresh one does (" .. string.format("%.3f", dr) .. " studs)")
	-- (new keys: a new line on that frame)
	M.steps(3)
	local r1 = TR.runs
	hum:Move(Vector3.new(0, 0, 1))
	M.step(1 / 60)
	check(TR.runs > r1, "a new direction: a new line at once")
	-- (a jump: the velocity changes, a new line every frame while it does)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(30)
	local r2 = TR.runs
	hum.Jump = true
	for _ = 1, 10 do M.step(1 / 60) end
	hum.Jump = false
	check(TR.runs - r2 >= 9, "in the air the speed changes: a new line every frame (" .. (TR.runs - r2) .. " of 10)")
	hum:Move(Vector3.zero)
	M.steps(40)
end

section("review: long lines stay at most 60 segments")
s:set("trajectoryTime", 5)
TR.key = nil
hum:Move(Vector3.new(0, 0, 1))
M.steps(8)
check(TR.lines.green ~= nil and #TR.lines.green <= 61, "5 s: at most 61 points (" .. tostring(TR.lines.green and #TR.lines.green) .. ")")
hum:Move(Vector3.zero)
s:set("trajectoryTime", 1)
s:set("showTrajectory", 0)
M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil

-- ------------------------------------------------------------------------------------------------ phase 2: the kit in the world
do
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
	s:set("showTrajectory", 1)
	s:set("trajectoryTime", 1.5)
	key(Enum.KeyCode.One)
	M.steps(2)
	local kit = Instance.new("Folder")
	kit.Name = "KitStandIns"
	kit.Parent = workspace
	local function kpart(name, size, pos, class)
		local p = Instance.new(class or "Part")
		p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
		p.Parent = kit
		return p
	end
	local function config(part, name, attrs)
		local c = Instance.new("Configuration")
		c.Name = name
		for k, v in pairs(attrs or {}) do c:SetAttribute(k, v) end
		c.Parent = part
		return c
	end
	local function fresh(p, move)
		place(p)
		if move then hum:Move(move) end
		TR.key = nil
		M.steps(6)
	end
	local function topY(pts) local m = -math.huge for _, p in ipairs(pts or {}) do m = math.max(m, p.Y) end return m end

	section("phase 2 plugin: a bounce pad (its config, the kit's defaults)")
	local pad = kpart("BouncePad", Vector3.new(4, 0.5, 4), Vector3.new(-200, 0.25, 0))
	config(pad, "BouncePadConfiguration", {}) -- (no attributes: the kit's defaults, Power 100, not relative)
	fresh(Vector3.new(-205, 3, 0), Vector3.new(1, 0, 0))
	check(topY(TR.lines.green) > 15, "walking onto the pad: the green line bounces (" .. topY(TR.lines.green) .. ")")
	pad:Destroy()

	section("phase 2 plugin: a conveyor")
	local belt = kpart("Conveyor", Vector3.new(6, 1, 40), Vector3.new(-200, -0.49, 0)) -- (0.01 above the test floor)
	config(belt, "ConveyorConfiguration", { Speed = 10 }) -- (its config alone)
	fresh(Vector3.new(-200, 3, 0))
	local g = TR.lines.green
	check(g ~= nil and math.abs((g[#g] - g[1]).Magnitude - 15) < 0.6, "standing on it: carried 10 x 1.5 s (" .. tostring(g and (g[#g] - g[1]).Magnitude) .. ")")
	belt.ConveyorConfiguration:Destroy()
	belt.AssemblyLinearVelocity = Vector3.new(0, 0, 8) -- (no config: an anchored part that moves)
	fresh(Vector3.new(-200, 3, 0))
	g = TR.lines.green
	check(g ~= nil and math.abs((g[#g] - g[1]).Magnitude - 12) < 0.6, "any moving anchored part carries too (" .. tostring(g and (g[#g] - g[1]).Magnitude) .. ")")
	belt:Destroy()

	section("phase 2 plugin: a jump launcher")
	local model = Instance.new("Model")
	model.Parent = kit
	local launcher = Instance.new("Part")
	launcher.Name, launcher.Anchored, launcher.Size, launcher.Position = "JumpLauncher", true, Vector3.new(2, 2, 2), Vector3.new(-230, -1.5, 0)
	launcher.Parent = model
	config(launcher, "LauncherConfiguration", { Force = 60 })
	local hitbox = Instance.new("Part")
	-- (only the legs in it, like standing on a launcher: live the kit checks the whole body, the torso is above)
	hitbox.Name, hitbox.Anchored, hitbox.CanCollide, hitbox.Size, hitbox.Position = "JumpLauncherHitbox", true, false, Vector3.new(4, 4, 4), Vector3.new(-230, -1, 0)
	hitbox.Parent = model
	TR.launchersAt = nil -- (look for launchers again now)
	fresh(Vector3.new(-230, 3, 0))
	check(TR.lines.red ~= nil and topY(TR.lines.red) > 3 + 15, "inside its hitbox: the red line launches (" .. topY(TR.lines.red) .. ")")
	model:Destroy()
	TR.launchersAt = nil

	section("phase 2 plugin: a truss")
	local truss = kpart("Truss", Vector3.new(2, 20, 6), Vector3.new(-249, 10, 0), "TrussPart")
	fresh(Vector3.new(-256, 3, 0), Vector3.new(1, 0, 0))
	check(topY(TR.lines.green) > 8, "walking into it: the green line climbs (" .. topY(TR.lines.green) .. ")")
	hum:Move(Vector3.zero)
	place(Vector3.new(-250.6, 8, 0))
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + Vector3.new(1, 0, 0))
	hrp.Anchored = true -- (the mock character has no climbing: held where a climb would hold it)
	hum:ChangeState(Enum.HumanoidStateType.Climbing)
	local st = TR:start(false)
	check(st.climb ~= nil and math.abs(st.climb.top - 20) < 1e-6, "a climbing character starts on the truss (top " .. tostring(st.climb and st.climb.top) .. ")")
	check(Sim.canJump(st), "and can jump off it")
	hrp.Anchored = false
	truss:Destroy()

	kit:Destroy()
	hum:Move(Vector3.zero)
	s:set("trajectoryTime", 1)
	s:set("showTrajectory", 0)
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil
end

section("phase 2 review: paused on frame 0, rising after a bounce")
do
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
	s:set("showTrajectory", 1)
	key(Enum.KeyCode.Two)
	M.steps(2)
	local was = E.frame
	E.frame = 0 -- (after Delete TAS while paused)
	local ok, st = pcall(function() return TR:start(true) end)
	check(ok and type(st) == "table", "no error on frame 0 (" .. tostring(st) .. ")")
	E.frame = was
	key(Enum.KeyCode.One)
	M.steps(2)
	-- (bounced: in the air, Freefall, going up fast without a jump)
	place(Vector3.new(0, 30, 0))
	hrp.AssemblyLinearVelocity = Vector3.new(0, 80, 0)
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	M.steps(1)
	TR.air = 0.05
	local st2 = TR:start(false)
	check(not Sim.canJump(st2), "rising after a bounce: no coyote jump")
	place(Vector3.new(0, 3, 0))
	M.steps(4)
	s:set("showTrajectory", 0)
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil
end

-- ------------------------------------------------------------------------------------------------ phase 3: moving parts
do
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
	s:set("showTrajectory", 1)
	s:set("trajectoryTime", 1)
	key(Enum.KeyCode.One)
	M.steps(2)
	local folder = Instance.new("Folder")
	folder.Name = "ClientParts" -- (a kit folder: the CO registry knows its anchored parts too)
	folder.Parent = workspace
	local function lastOf(pts) return pts and pts[#pts] end
	local function lowest(pts) local m = math.huge for _, p in ipairs(pts or {}) do m = math.min(m, p.Y) end return m end

	section("phase 3 plugin: a physics platform carries the line")
	local plat = Instance.new("Part")
	plat.Name, plat.Anchored, plat.Size, plat.Position = "Platform", false, Vector3.new(6, 1, 6), Vector3.new(-400, -0.5, 0)
	plat.Parent = folder
	plat.AssemblyLinearVelocity = Vector3.new(8, 0, 0)
	place(Vector3.new(-400, 3, 0))
	TR.key = nil
	M.steps(8)
	local g = lastOf(TR.lines.green)
	check(g ~= nil and math.abs(g.X - (plat.Position.X + 8)) < 0.6 and math.abs(g.Y - 3) < 0.05,
		"standing on it: the line ends 8 studs on (" .. tostring(g) .. ", platform " .. tostring(plat.Position) .. ")")
	check(#TR.movers == 1 and TR.movers[1].carry == true, "one mover, it carries")

	section("phase 3 plugin: a mover removed between updates")
	local errs0 = #E.errs.last
	plat:Destroy()
	M.steps(8)
	eq(#E.errs.last, errs0, "no error (" .. tostring(E.errs.last[#E.errs.last]) .. ")")
	check(TR.lines.green ~= nil, "the line goes on without it")

	section("phase 3 plugin: an anchored part moved by its CFrame: where it will be, not carried")
	local slider = Instance.new("Part")
	slider.Name, slider.Anchored, slider.Size, slider.Position = "Slider", true, Vector3.new(8, 1, 8), Vector3.new(-458, -20.5, 0)
	slider.Parent = folder
	place(Vector3.new(-450, 3, 0))
	TR.key = nil
	for _ = 1, 12 do
		slider.CFrame = slider.CFrame + Vector3.new(10 / 60, 0, 0)
		M.step(1 / 60)
	end
	g = TR.lines.green
	-- (with the landing sink since PR 1: down to about 0.4 below the resting height, then back up to it)
	local restY = slider.Position.Y + 0.5 + 3
	check(g ~= nil and lowest(g) < restY + 0.1 and lowest(g) > restY - 0.6 and math.abs(g[#g].Y - restY) < 0.05,
		"the line lands on it (lowest " .. tostring(lowest(g)) .. ", end " .. tostring(g and g[#g].Y) .. ", rest " .. restY .. ")")
	check(g ~= nil and math.abs(lastOf(g).X - (-450)) < 0.3, "and isn't carried (" .. tostring(lastOf(g)) .. ")")
	check(#TR.movers >= 1 and TR.movers[1].carry == false and math.abs(TR.movers[1].v.X - 10) < 0.5, "measured 10 stud/s, no carry")
	slider:Destroy()

	section("phase 3 plugin: paused, the frame's recorded motion")
	do
		local p = Instance.new("Part")
		p.Anchored, p.Size, p.Position = true, Vector3.new(4, 1, 4), Vector3.new(1, 2, 3)
		local reg = { ids = { [p] = 7 }, orig = { [p] = false } }
		local player = { cur = { [7] = { 1000, 2000, 3000, [36] = 5000, [37] = 0, [38] = 0, [39] = 0, [40] = 2000, [41] = 0 } } }
		local m = TR:motionOf(p, true, reg, player)
		check(m ~= nil and m.v == Vector3.new(5, 0, 0) and m.w == Vector3.new(0, 2, 0) and m.carry == true,
			"speed, spin and carry from the frame (" .. tostring(m and m.v) .. ", " .. tostring(m and m.w) .. ")")
		check(TR:motionOf(p, true, reg, { cur = {} }) == nil, "no record: still")
	end
	folder:Destroy()

	section("phase 3 bugs: the truss check skips TASpectrum's own parts under the camera")
	do
		local t = Instance.new("TrussPart")
		t.Anchored, t.Size = true, Vector3.new(2, 10, 2)
		t.Position = hrp.Position + Vector3.new(0, 0, -2)
		t.Parent = workspace.CurrentCamera
		check(TR:trussAhead(CFrame.lookAt(hrp.Position, hrp.Position + Vector3.new(0, 0, -1))) == nil, "not grabbed")
		t:Destroy()
	end

	section("phase 3 live: near a truss's top (the root above it, still climbing) the truss is still seen")
	do
		local t = Instance.new("TrussPart")
		t.Anchored, t.Size, t.Position = true, Vector3.new(2, 10, 2), Vector3.new(-600, 5, -2)
		t.Parent = workspace
		local root = Vector3.new(-600, 11.5, 0) -- (1.5 above the top: Roblox climbs on to 2.4 above it)
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)))
		check(got ~= nil and math.abs(got.top - 10) < 1e-6, "seen (" .. tostring(got and got.top) .. ")")
		t:Destroy()
	end

	section("friend's report: climbing a plain part's edge counts as a climb (the three jumps)")
	do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Size, wall.Position = true, Vector3.new(4, 10, 2), Vector3.new(-650, 5, -2)
		wall.Parent = workspace
		local root = Vector3.new(-650, 6, 0)
		check(TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1))) == nil, "walking: a plain part isn't a truss")
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 10) < 1e-6 and got.n.Z > 0.99, "climbing it: its face and top (" .. tostring(got and got.top) .. ")")
		place(root)
		hrp.CFrame = CFrame.lookAt(root, root + Vector3.new(0, 0, -1))
		hrp.Anchored = true -- (the mock character has no climbing: held where a climb would hold it)
		hum:ChangeState(Enum.HumanoidStateType.Climbing)
		local st = TR:start(false)
		check(st.climb ~= nil, "a character climbing it starts the line on it")
		hrp.Anchored = false
		hum:ChangeState(Enum.HumanoidStateType.Running)
		place(Vector3.new(0, 3, 0))
		wall:Destroy()
	end

	section("truss: the line's start takes the body's facing, and turning the body redraws the line")
	do
		local t = Instance.new("TrussPart")
		t.Anchored, t.Size, t.Position = true, Vector3.new(2, 10, 2), Vector3.new(-700, 5, -2)
		t.Parent = workspace
		local root = Vector3.new(-700, 6, 0)
		local look = (CFrame.Angles(0, math.rad(30), 0) * Vector3.new(0, 0, -1))
		place(root)
		hrp.CFrame = CFrame.lookAt(root, root + look)
		hrp.Anchored = true
		hum:ChangeState(Enum.HumanoidStateType.Climbing)
		local st = TR:start(false)
		check(st.climb ~= nil and st.climb.face ~= nil and (st.climb.face + look).Magnitude < 1e-6, "climbing: the jump goes away from where it faces")
		s:set("showTrajectory", 1)
		TR.key = nil
		M.steps(2)
		local r0 = TR.runs
		M.steps(2)
		eq(TR.runs, r0, "(nothing changed: no new prediction)")
		hrp.CFrame = CFrame.lookAt(root, root + Vector3.new(0, 0, -1))
		M.steps(1)
		check(TR.runs > r0, "the body turned: a new prediction")
		hrp.Anchored = false
		hum:ChangeState(Enum.HumanoidStateType.Running)
		place(Vector3.new(0, 3, 0))
		t:Destroy()
		M.steps(2)
	end

	section("friend's report: the lines update every frame")
	do
		place(Vector3.new(0, 3, 0))
		hum:Move(Vector3.new(0, 0, 1))
		M.steps(4)
		-- (walking straight the line may be kept: what is drawn still moves with the character every frame)
		local moved, last = 0, TR.lines.green
		for _ = 1, 8 do
			M.step(1 / 60)
			if TR.lines.green ~= last and TR.lines.green[1] ~= last[1] then moved = moved + 1 end
			last = TR.lines.green
		end
		eq(moved, 8, "walking: 8 frames, the lines drawn moved 8 times")
		hum:Move(Vector3.zero)
		M.steps(4)
	end

	section("friend's report: climbing a plain part's edge counts as a climb (the three jumps)")
	do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Size, wall.Position = true, Vector3.new(4, 10, 2), Vector3.new(-650, 5, -2)
		wall.Parent = workspace
		local root = Vector3.new(-650, 6, 0)
		check(TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1))) == nil, "walking: a plain part isn't a truss")
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 10) < 1e-6 and got.n.Z > 0.99, "climbing it: its face and top (" .. tostring(got and got.top) .. ")")
		wall:Destroy()
	end

	section("friend's report: climbing a plain part's edge counts as a climb (the three jumps)")
	do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Size, wall.Position = true, Vector3.new(4, 10, 2), Vector3.new(-650, 5, -2)
		wall.Parent = workspace
		local root = Vector3.new(-650, 6, 0)
		check(TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1))) == nil, "walking: a plain part isn't a truss")
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 10) < 1e-6 and got.n.Z > 0.99, "climbing it: its face and top (" .. tostring(got and got.top) .. ")")
		wall:Destroy()
	end

	section("friend's report: climbing a plain part's edge counts as a climb (the three jumps)")
	do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Size, wall.Position = true, Vector3.new(4, 10, 2), Vector3.new(-650, 5, -2)
		wall.Parent = workspace
		local root = Vector3.new(-650, 6, 0)
		check(TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1))) == nil, "walking: a plain part isn't a truss")
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 10) < 1e-6 and got.n.Z > 0.99, "climbing it: its face and top (" .. tostring(got and got.top) .. ")")
		wall:Destroy()
	end

	section("friend's report: climbing a plain part's edge counts as a climb (the three jumps)")
	do
		local wall = Instance.new("Part")
		wall.Anchored, wall.Size, wall.Position = true, Vector3.new(4, 10, 2), Vector3.new(-650, 5, -2)
		wall.Parent = workspace
		local root = Vector3.new(-650, 6, 0)
		check(TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1))) == nil, "walking: a plain part isn't a truss")
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 10) < 1e-6 and got.n.Z > 0.99, "climbing it: its face and top (" .. tostring(got and got.top) .. ")")
		wall:Destroy()
	end

	section("PR 2: climbing a truss with a plain part on its top: the truss, not the part (dzr's file)")
	do
		local t = Instance.new("TrussPart")
		t.Anchored, t.Size, t.Position = true, Vector3.new(2, 2, 2), Vector3.new(-700, 18, -2)
		t.Parent = workspace
		local pillar = Instance.new("Part")
		pillar.Anchored, pillar.Size, pillar.Position = true, Vector3.new(2, 18, 2), Vector3.new(-700, 28, -2)
		pillar.Parent = workspace
		local root = Vector3.new(-700, 21.3, -0.5) -- (dzr's frame: 2.3 above the truss top, the pillar in front)
		local got = TR:trussAhead(CFrame.lookAt(root, root + Vector3.new(0, 0, -1)), true)
		check(got ~= nil and math.abs(got.top - 19) < 1e-6, "the truss (top 19), not the pillar (top 37) (" .. tostring(got and got.top) .. ")")
		local inside = Vector3.new(-700, 18, -1.6) -- (the root a little inside the truss)
		local got2 = TR:trussAhead(CFrame.lookAt(inside, inside + Vector3.new(0, 0, -1)), true)
		check(got2 ~= nil and math.abs(got2.top - 19) < 1e-6, "a root already inside the truss still finds it (" .. tostring(got2 and got2.top) .. ")")
		t:Destroy(); pillar:Destroy()
	end

	section("PR 2: the start's turn check counts solid parts only")
	do
		local zone = Instance.new("Part")
		zone.Anchored, zone.CanCollide, zone.Size, zone.Position = true, false, Vector3.new(4, 4, 4), Vector3.new(-800, 3, 0)
		zone.Parent = workspace
		local w = TR:world({})
		check(w.overlap(CFrame.new(-800, 3, 0), Vector3.new(1.85, 2, 0.85)) == false, "a part you can walk through: no")
		zone.CanCollide = true
		check(w.overlap(CFrame.new(-800, 3, 0), Vector3.new(1.85, 2, 0.85)) == true, "a solid part: yes")
		zone:Destroy()
	end

	section("phase 3 bugs: Space isn't a held jump while typing")
	do
		M.keysDown[Enum.KeyCode.Space] = true
		check(TR:jumpHeld(), "Space held: a held jump")
		local active = E.typing.active
		E.typing.active = function() return true end
		check(not TR:jumpHeld(), "typing: not a jump")
		E.typing.active = active
		M.keysDown[Enum.KeyCode.Space] = nil
	end

	section("phase 3 bugs: head room from the character's head")
	do
		local head = E.char.model:FindFirstChild("Head")
		local was = head.Size
		head.Size = Vector3.new(2, 1.4, 1)
		TR.bodyOf = nil
		local st = TR:start(false)
		check(math.abs(st.top - 2.2) < 1e-6, "head top 2.2 above the root (" .. tostring(st.top) .. ")")
		head.Size = was
		TR.bodyOf = nil
	end

	section("phase 3 bugs: Smooth Slow Motion: the lines start at the picture")
	do
		local pic = hrp.Position + Vector3.new(0.3, 0, 0)
		E.time.picture = function() return CFrame.new(pic) end
		TR.key = nil
		hum:Move(Vector3.new(0, 0, 1))
		M.steps(8)
		check(TR.lines.green ~= nil and (TR.lines.green[1] - pic).Magnitude < 1e-6, "green starts at the picture")
		E.time.picture = nil
		hum:Move(Vector3.zero)
	end

	section("phase 3 bugs: paused, a changed run on the same frame redraws")
	do
		key(Enum.KeyCode.Two)
		M.steps(6)
		local runs = TR.runs
		M.steps(4)
		eq(TR.runs, runs, "nothing changed: no new prediction")
		E.tl.version = E.tl.version + 1
		M.steps(2)
		check(TR.runs > runs, "a new run version: predicted again")
		-- (3.17: the Physics tab changes the humanoid while paused: the line follows at once)
		M.steps(4)
		runs = TR.runs
		local hh0, ms0 = hum.HipHeight, hum.MaxSlopeAngle
		hum.HipHeight = hh0 + 1
		M.steps(2)
		check(TR.runs > runs, "Hip Height changed: predicted again")
		M.steps(2)
		runs = TR.runs
		hum.MaxSlopeAngle = 40
		M.steps(2)
		check(TR.runs > runs, "Max Slope changed: predicted again")
		hum.HipHeight, hum.MaxSlopeAngle = hh0, ms0
		key(Enum.KeyCode.One)
		M.steps(2)
	end

	place(Vector3.new(0, 3, 0))
	M.steps(4)
	s:set("showTrajectory", 0)
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil
end

section("phase 3 review: still kit objects don't keep the lines busy")
do
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = true, true, 40
	s:set("showTrajectory", 1)
	key(Enum.KeyCode.One)
	local folder = Instance.new("Folder")
	folder.Name = "ClientParts"
	folder.Parent = workspace
	for k = 1, 5 do
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Position = "Still" .. k, true, Vector3.new(2, 1, 2), Vector3.new(-500 + k * 3, 5, 6)
		p.Parent = folder
	end
	place(Vector3.new(-500, 3, 0))
	TR.key = nil
	M.steps(12)
	local runs = TR.runs
	M.steps(16)
	eq(TR.runs, runs, "standing still beside still kit objects: no new prediction")
	-- (the registry is walked about once a second, not every update)
	local reg = E.co.reg
	local walks, each = 0, reg.eachPart
	reg.eachPart = function(r, fn) walks = walks + 1 return each(r, fn) end
	hum:Move(Vector3.new(0, 0, 1))
	M.steps(30) -- (0.5 s of updates while walking)
	reg.eachPart = each
	hum:Move(Vector3.zero)
	check(walks <= 1, "the registry walked at most once in 0.5 s (" .. walks .. ")")
	folder:Destroy()
	place(Vector3.new(0, 3, 0))
	M.steps(4)
	s:set("showTrajectory", 0)
	M.humanoidPhysics, M.robloxController, M.floorEdgeX = false, false, nil
end

section("phase 3 review: paused, a spinning part's speed at where it is held")
do
	local p = Instance.new("Part")
	p.Anchored, p.Size, p.Position = true, Vector3.new(4, 1, 4), Vector3.new(4, 2, 3) -- (held 3 studs on from its keyframe at 1, 2, 3)
	local reg = { ids = { [p] = 7 }, orig = { [p] = false } }
	local s3 = { 1000, 2000, 3000, [36] = 0, [37] = 0, [38] = 0, [39] = 0, [40] = 2000, [41] = 0, [49] = 3 }
	local m = TR:motionOf(p, true, reg, { cur = { [7] = s3 } })
	local want = Vector3.new(0, 2, 0):Cross(Vector3.new(3, 0, 0))
	check(m ~= nil and (m.o - p.Position).Magnitude < 1e-6 and (m.v - want).Magnitude < 1e-6,
		"turning about the keyframe's point: its speed where it is now (" .. tostring(m and m.v) .. " vs " .. tostring(want) .. ")")
end

section("phase 3 review: far movers cost no pose and no extra wall checks")
do
	local far = Instance.new("Part")
	far.Anchored, far.Size, far.Position = false, Vector3.new(4, 1, 4), Vector3.new(0, 3, 300)
	far.Parent = workspace
	local movers = { { part = far, o = far.Position, v = Vector3.new(1, 0, 0), w = Vector3.zero, carry = true, r = 3, cache = {} } }
	local st = { pos = Vector3.new(0, 3, 0), vel = Vector3.new(16, 0, 0), onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2 }
	local c0 = M.casts
	Sim.run(st, { move = Vector3.new(1, 0, 0) }, TR:world({}), { time = 0.5, every = 1 / 30 })
	local plain = M.casts - c0
	local b0 = TR.poseBuilds or 0
	c0 = M.casts
	Sim.run(st, { move = Vector3.new(1, 0, 0) }, TR:world(movers), { time = 0.5, every = 1 / 30 })
	check(M.casts - c0 <= plain + 2, "the same wall checks (" .. (M.casts - c0) .. " vs " .. plain .. ")")
	eq((TR.poseBuilds or 0) - b0, 0, "no pose worked out for it")
	far:Destroy()
end

section("phase 3 review: motion measured across a pause isn't a speed")
do
	local p = Instance.new("Part")
	p.Anchored, p.Size, p.Position = true, Vector3.new(4, 1, 4), Vector3.new(0, 50, 0)
	TR.clock = 10
	TR:motionOf(p, false, nil, nil)
	TR.clock = 10.2 -- (0.2 s: too long to tell a speed from)
	p.Position = Vector3.new(5, 50, 0)
	check(TR:motionOf(p, false, nil, nil) == nil, "0.2 s apart: not measured")
	TR.seen[p] = { cf = p.CFrame, t = 10.2 }
	TR:clearSeen()
	check(next(TR.seen) == nil, "a pause or a mode change forgets the old looks")
	s:set("showTrajectory", 1)
	key(Enum.KeyCode.One)
	M.steps(2)
	TR.seen[p] = { cf = p.CFrame, t = TR.clock }
	key(Enum.KeyCode.Two)
	M.steps(2)
	check(next(TR.seen) == nil, "Create after Idle: forgotten")
	key(Enum.KeyCode.One)
	M.steps(2)
	s:set("showTrajectory", 0)
end

section("phase 3 review: a jump off a truss with JumpPower 0 is no NaN")
do
	local st = base({ pos = Vector3.new(10.4, 10, 0), onFloor = false, offTime = 1, jumpSpeed = 0, climb = { n = Vector3.new(-1, 0, 0), top = 20 } })
	local pts = Sim.run(st, { move = Vector3.zero, tap = true }, trussWorld(), { time = 0.2, every = 1 / 30 })
	local p = pts[#pts]
	check(p.X == p.X and p.Y == p.Y, "a number (" .. tostring(p) .. ")")
end

section("phase 3 review: the ledge footprint doesn't stand on a steep part")
do
	local w = {
		ray = function() return nil end,
		cast = function(cf, size, d)
			if d.Y >= 0 then return nil end
			return { pos = cf.Position - Vector3.new(0, 4, 0), normal = Vector3.new(1, 0.005, 0).Unit, dist = 3, part = FLOOR } -- (steeper than the 89 degree limit)
		end,
	}
	local pts = Sim.run(base({ pos = Vector3.new(0, 3, 0) }), { move = Vector3.zero }, w, { time = 0.3, every = 1 / 30 })
	check(pts[#pts].Y < 2, "it falls (" .. pts[#pts].Y .. ")")
end

section("phase 3 live: standing on a moving platform keeps the cheap wall checks")
do
	local plat = Instance.new("Part")
	plat.Anchored, plat.Size, plat.Position = false, Vector3.new(6, 1, 6), Vector3.new(0, -0.5, 600)
	plat.Parent = workspace
	local st = { pos = Vector3.new(0, 3, 600), vel = Vector3.new(8, 0, 0), onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2 }
	local c0 = M.casts
	Sim.run(st, { move = Vector3.zero }, TR:world({}), { time = 0.5, every = 1 / 30 })
	local plain = M.casts - c0
	-- (with the physics jitter of a spin the kit's sliding platform had live)
	local movers = { { part = plat, o = plat.Position, v = Vector3.new(8, 0, 0), w = Vector3.new(0, 0.0000874, 0), carry = true, r = plat.Size.Magnitude / 2, cache = {} } }
	c0 = M.casts
	local pts = Sim.run(st, { move = Vector3.zero }, TR:world(movers), { time = 0.5, every = 1 / 30 })
	check(M.casts - c0 <= plain + 12, "about the same wall checks as a still floor (" .. (M.casts - c0) .. " vs " .. plain .. ")")
	check(math.abs(pts[#pts].X - 4) < 0.3, "and carried 8 x 0.5 s (" .. tostring(pts[#pts]) .. ")")
	plat:Destroy()
end

section("phase 3 live: a spinning platform carries the line around")
do
	local plat = Instance.new("Part")
	plat.Anchored, plat.Size, plat.Position = false, Vector3.new(10, 1, 10), Vector3.new(0, -0.5, 700)
	plat.Parent = workspace
	local w = Vector3.new(0, 1, 0)
	local st = { pos = Vector3.new(3, 3, 700), vel = w:Cross(Vector3.new(3, 0, 0)), onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = 196.2 }
	local movers = { { part = plat, o = plat.Position, v = Vector3.zero, w = w, carry = true, r = plat.Size.Magnitude / 2, cache = {} } }
	local b0 = TR.poseBuilds or 0
	local pts = Sim.run(st, { move = Vector3.zero }, TR:world(movers), { time = 1, every = 1 / 30 })
	local want = Vector3.new(3 * math.cos(1), 3, 700 - 3 * math.sin(1))
	check((pts[#pts] - want).Magnitude < 0.35, "round the centre (" .. tostring(pts[#pts]) .. " vs " .. tostring(want) .. ")")
	check((TR.poseBuilds or 0) > b0, "through the turned pose")
	plat:Destroy()
end

section("V3.13 start: the humanoid's state, its timer and the frame's steps")
do
	place(Vector3.new(0, 3, 0))
	M.steps(4)
	TR.frameLog, TR.stepCarry, TR.lastState, TR.stateSince = nil, nil, nil, nil
	for _ = 1, 8 do TR:noteFrame(1 / 165, 1) end
	local st = TR:start(false)
	local sum, ones, twos = 0, 0, 0
	for _, k in ipairs(st.frameSteps or {}) do
		sum = sum + k
		if k == 1 then ones = ones + 1 elseif k == 2 then twos = twos + 1 end
	end
	eq(#(st.frameSteps or {}), 8, "the last 8 frames' steps")
	check(ones > 0 and twos > 0 and ones + twos == 8, "165 FPS: 1 and 2 steps in turn (" .. ones .. " / " .. twos .. ")")
	eq(sum, 11, "whole steps, the rest carried (8 x 240 / 165 = 11.6)")
	eq(st.state, "Running", "Running")
	hum:ChangeState(Enum.HumanoidStateType.Landed)
	TR:noteFrame(1 / 60, 1)
	st = TR:start(false)
	eq(st.state, "Landed", "Landed")
	near(st.timer or -1, 0.05 - 1 / 60, 1e-6, "its timer: 0.05 less the frame since the landing")
	TR:noteFrame(1 / 60, 0.5)
	st = TR:start(false)
	near(st.timer or -1, 0.05 - 1 / 60 - 0.5 / 60, 1e-6, "counted in game time (the speed hack)")
	hum:ChangeState(Enum.HumanoidStateType.Running)
	TR:noteFrame(1 / 60, 1)
	st = TR:start(false)
	eq(st.state, "Running", "Running again")
	eq(st.timer, nil, "no timer to carry for Running")
end

section("help and the update log")
do
	local body
	for _, t in ipairs(__T3("ui/win/helptext").topics(E)) do
		if t.body:find("Show Trajectory", 1, true) then body = t.body end
	end
	check(body ~= nil and body:find("Red", 1, true) ~= nil and body:find("Green", 1, true) ~= nil, "a Help topic explains Show Trajectory")
end

finish()
