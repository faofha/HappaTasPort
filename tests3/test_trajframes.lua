-- needs: ui
-- ================================================================================================
-- TASpectrum, V3.13: the trajectory at every frame rate. Roblox works the humanoid out once a rendered frame
-- (states, targets) and moves it every 1/240 s step: at 60 FPS a frame is 4 steps, at 240 one, at 165 one or two in
-- turn. The ground truth is the mock's Roblox humanoid (the same frame structure, as measured live); the line
-- predicted from the same start must follow it within 0.1 stud up to the first landing (the mock lands flat, Roblox
-- and the line sink on the hip spring: compared live) (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
M.pressKey(Enum.KeyCode.One); M.releaseKey(Enum.KeyCode.One)
M.steps(2)
local Sim = __T3("world/trajectory/sim")
Sim.JUMP_SCALE = 1 -- (the mock pushes to JumpPower; live Roblox 1.06 x)
local hrp, hum = E.char.hrp, E.char.hum
M.humanoidPhysics = true
M.robloxController = true
M.landedTime = 0.05
M.jumpAtStage = true
M.floorY = 0
M.floorEdgeX = 40
M.floorEdgeFoot = 0.4 -- (Roblox's floor sensor: the rays behind the root keep the floor until it is 0.4 past)
local folder = Instance.new("Folder")
folder.Name = "FramesWorld"
folder.Parent = workspace
local floor = Instance.new("Part")
floor.Anchored, floor.Size, floor.Position, floor.Parent = true, Vector3.new(400, 1, 400), Vector3.new(40 - 200, -0.5, 0), folder
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { E.char.model }
local W = {
	ray = function(o, d)
		local r = workspace:Raycast(o, d, params)
		return r and { pos = r.Position, normal = r.Normal, part = r.Instance } or nil
	end,
	cast = function(cf, size, d)
		local r = workspace:Blockcast(cf, size, d, params)
		return r and { pos = r.Position, normal = r.Normal, dist = r.Distance, part = r.Instance } or nil
	end,
}
-- the steps each frame takes at `fps` (whole 1/240 s steps, the rest carried, as Roblox and the speed hack measured)
local function pattern(fps, n)
	local out, carry = {}, 0
	for i = 1, n do
		carry = carry + 240 / fps
		local k = math.floor(carry + 1e-9)
		carry = carry - k
		out[i] = k
	end
	return out
end
local function place(p, v, state)
	M.resetRobloxController()
	hum:ChangeState(state or Enum.HumanoidStateType.Running)
	hrp.CFrame = CFrame.new(p)
	hrp.AssemblyLinearVelocity = v or Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hum:Move(Vector3.zero)
	hum.Jump = false
end
-- runs the mock `frames` frames at the pattern, returns the root's height and x after each one, and the game time
local function real(steps, frames, beforeEach)
	local out, t = {}, 0
	local i = 0
	M.simDt = function()
		i = i + 1
		return steps[(i - 1) % #steps + 1] / 240
	end
	for f = 1, frames do
		if beforeEach then beforeEach(f) end
		local n = steps[(f - 1) % #steps + 1]
		M.step(n / 240)
		t = t + n / 240
		out[f] = { t = t, pos = hrp.Position }
	end
	M.simDt = nil
	return out
end
-- the line's point at game time t (points every step)
local function at(pts, t) return pts[math.floor(t * 240 + 0.5) + 1] end
local function base(extra)
	local v = hrp.AssemblyLinearVelocity
	local onFloor = hrp.Position.Y <= 3 + 1e-6 and v.Y <= 1e-9
	local st = { pos = hrp.Position, vel = v, onFloor = onFloor, offTime = onFloor and 0 or 1, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = hum.WalkSpeed, jumpSpeed = hum.JumpPower, maxSlope = 89,
		gravity = workspace.Gravity, state = onFloor and "Running" or "Freefall" } -- (no facing given: it faces the walk)
	for k, x in pairs(extra or {}) do st[k] = x end
	return st
end
-- the worst gap between the line and the mock up to its first landing after a takeoff (or the whole run)
local function worst(pts, path)
	local w, rose = 0, false
	for _, p in ipairs(path) do
		if p.pos.Y > 3 + 1e-3 then rose = true end
		if rose and p.pos.Y <= 3 + 1e-6 then break end
		local q = at(pts, p.t)
		if q then w = math.max(w, (q - p.pos).Magnitude) end
	end
	return w
end
local FPS = { { 60, "60 FPS" }, { 120, "120 FPS" }, { 240, "240 FPS" }, { 165, "165 FPS (1 and 2 steps in turn)" } }

section("a standing jump")
for _, c in ipairs(FPS) do
	local steps = pattern(c[1], 64)
	place(Vector3.new(0, 3, 0))
	local st = base({ frameSteps = steps })
	local pts = Sim.run(st, { move = Vector3.zero, tap = true }, W, { time = 1, every = 1 / 240 })
	local path = real(steps, math.floor(c[1] * 0.9), function(f) if f == 1 then hum.Jump = true end end)
	local w = worst(pts, path)
	check(w <= 0.1, c[2] .. ": within 0.1 stud of the real jump (" .. string.format("%.3f", w) .. ")")
end

section("a running jump")
for _, c in ipairs(FPS) do
	local steps = pattern(c[1], 64)
	place(Vector3.new(-20, 3, 0), Vector3.new(16, 0, 0))
	hum:Move(Vector3.new(1, 0, 0))
	local st = base({ frameSteps = steps })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0), tap = true }, W, { time = 1, every = 1 / 240 })
	local path = real(steps, math.floor(c[1] * 0.9), function(f) if f == 1 then hum.Jump = true end end)
	local w = worst(pts, path)
	check(w <= 0.1, c[2] .. ": within 0.1 stud (" .. string.format("%.3f", w) .. ")")
	hum:Move(Vector3.zero)
end

section("walking off a ledge")
for _, c in ipairs(FPS) do
	local steps = pattern(c[1], 64)
	place(Vector3.new(36.05, 3, 0), Vector3.new(16, 0, 0)) -- (not on a frame boundary at the edge: a tie)
	hum:Move(Vector3.new(1, 0, 0))
	local st = base({ frameSteps = steps })
	local pts = Sim.run(st, { move = Vector3.new(1, 0, 0) }, W, { time = 0.8, every = 1 / 240 })
	local path = real(steps, math.floor(c[1] * 0.8))
	local w = 0
	for _, p in ipairs(path) do
		local q = at(pts, p.t)
		if q then w = math.max(w, (q - p.pos).Magnitude) end
	end
	check(w <= 0.1, c[2] .. ": within 0.1 stud over 0.8 s (" .. string.format("%.3f", w) .. ")")
	hum:Move(Vector3.zero)
end

-- (landing, Landed and the held jump after it: the mock lands at contact, Roblox's floor sensor 1.1 above rest, so
-- the mock is no yardstick for the landing's moment: test_trajstates pins the rules, Task 6 measures it live)
M.landedTime = nil
M.jumpAtStage = nil
M.floorEdgeFoot = nil
folder:Destroy()
finish()
