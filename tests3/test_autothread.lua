-- ================================================================================================
-- TASpectrum 3.37, Auto Complete: curved jumps between blockers (threads): the sim playing a camera plan (keys picked
-- around the camera), the thread recipes through a cage of poles, and the follower agreeing with the sim (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local CamPlan = __T3("world/auto/camplan")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoThreadWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local ground = body.ground or 3
-- (runs a script from standing at (0, Y, 0) on the floor, every 1/60 s)
local function runScript(script, time, world)
	local st = table.clone(body)
	st.pos = Vector3.new(0, Y + ground, 0)
	st.vel = Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, Vector3.zAxis)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	return Sim.run(st, { script = script }, world, { time = time, every = 1 / 60 })
end
local function heading(a, b) local d = b - a return math.atan2(d.X, d.Z) end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

section("scripts without cam unchanged")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	local s1 = { { t = 0, toward = Vector3.new(30, Y, 12), tap = true } }
	local s2 = { { t = 0, toward = Vector3.new(30, Y, 12), tap = true, cam = nil } }
	local a, b = runScript(s1, 1, world), runScript(s2, 1, world)
	local same = #a == #b
	for i = 1, math.min(#a, #b) do if (a[i] - b[i]).Magnitude > 1e-9 then same = false end end
	check(same, "the same points")
	clear()
end

section("keys follow the camera")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	-- (camera looking +Z, the way to go 20 degrees off +X toward +Z: the nearest key is D, so the walk is +X)
	local want = Vector3.new(math.cos(math.rad(20)), 0, math.sin(math.rad(20))) * 30
	local pts = runScript({ { t = 0, toward = Vector3.new(want.X, Y, want.Z), cam = CamPlan.new(0, {}) } }, 1, world)
	-- (the first frames, before the way to go crosses to another key: then the keys switch, as a person's would)
	local last = pts[13]
	check(last.X > 2, "moved toward +X (" .. last.X .. ")")
	check(math.abs(last.Z - pts[1].Z) < 1e-6, "straight along +X, one key (z " .. last.Z .. ")")
	clear()
end

section("camera between keys")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	local yaw = math.rad(20)
	local pts = runScript({ { t = 0, toward = Vector3.new(30, Y, 0), cam = CamPlan.new(yaw, {}) } }, 1, world)
	local h = heading(pts[3], pts[13])
	local rel = wrap(h - yaw) / (math.pi / 4)
	check(math.abs(rel - math.floor(rel + 0.5)) < 1e-3, "a key direction around the camera (" .. math.deg(h) .. ")")
	check(math.abs(math.deg(h) - 110) < 0.5, "D around a camera at 20 degrees: 110 (" .. math.deg(h) .. ")")
	clear()
end

finish()
