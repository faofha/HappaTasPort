-- the Pathfinder following tests' small game (a suite whose first line says "-- needs: ui follow" gets it before its own
-- code): boots the script, makes the folder of platforms; the pilot's keys move the character
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local AC = __T3("world/autocomplete")
local folder = Instance.new("Folder")
folder.Name = "AutoFollowWorld"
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
local G = E.trajectory:start(false).ground or 3
local LOCKED = "rbxasset://textures/MouseLockedCursor.png"

-- the game: the pilot's keys move the character (the camera's direction, or with shift lock the key directions around
-- it), Space jumps, gravity, landings on the folder's parts; LeftShift presses switch shift lock
local mdl = { vy = 0, onFloor = true, space = false, off = false, seen = 0 }
-- (slack: studs under a top the feet may be and still get onto it: a falling body stands up onto an edge it catches, as live)
local function floorTop(pos, prevY, slack)
	local best = nil
	for _, p in ipairs(folder:GetChildren()) do
		if p:IsA("BasePart") and not p:GetAttribute("TestGhost") then -- (TestGhost: there for the planner, not for the body)
			local h, t = p.Size / 2, top(p)
			-- (0.8 past an edge the corner rays of the standing sensor still find it)
			if math.abs(pos.X - p.Position.X) <= h.X + 0.8 and math.abs(pos.Z - p.Position.Z) <= h.Z + 0.8 and prevY - G >= t - (slack or 0.05) then
				if not best or t > best then best = t end
			end
		end
	end
	return best
end
M.physics = function(dt)
	for i = mdl.seen + 1, #M.inputLog do
		local e = M.inputLog[i]
		if e[1] == "keypress" and e[2] == 0xA0 then M.mouseIcon = (M.mouseIcon == LOCKED) and "" or LOCKED end
	end
	mdl.seen = #M.inputLog
	local hrp, hum = E.char.hrp, E.char.hum
	if mdl.off or not hrp or hrp.Anchored then return end
	local p = E.auto and E.auto.pilot
	local held = (p and p.held) or {}
	local l = workspace.CurrentCamera.CFrame.LookVector
	local move = Sim.keyDir(held.W, held.A, held.S, held.D, Vector3.new(l.X, 0, l.Z))
	local pos = hrp.Position
	if mdl.onFloor and held.Space and not mdl.space then
		mdl.vy, mdl.onFloor = 50 * Sim.JUMP_SCALE, false
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
	mdl.space = held.Space == true
	if not mdl.onFloor then mdl.vy = mdl.vy - 196.2 * dt end
	local np = pos + move * 16 * dt + Vector3.new(0, mdl.onFloor and 0 or mdl.vy * dt, 0)
	local t = floorTop(np, pos.Y + 0.01, not mdl.onFloor and mdl.vy < 0 and 0.6 or nil)
	if mdl.onFloor then
		if not t or math.abs(np.Y - (t + G)) > 0.05 then
			mdl.onFloor, mdl.vy = false, 0
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	elseif t and mdl.vy <= 0 and np.Y <= t + G then
		np = Vector3.new(np.X, t + G, np.Z)
		mdl.vy, mdl.onFloor = 0, true
		hum:ChangeState(Enum.HumanoidStateType.Running)
	end
	-- (PR 6: a part with TestKillAir kills on the first touch, the root still 1.2 - 2 studs over it, as live; the body's
	-- Touched event names it)
	if not mdl.onFloor and mdl.vy < 0 then
		for _, p in ipairs(folder:GetChildren()) do
			-- (3.43: passed through that height this frame, not only seen in it: a fall of ~0.8 a frame can step over it)
			if p:IsA("BasePart") and p:GetAttribute("TestKillAir") and np.Y - G - top(p) < 2 and pos.Y - G - top(p) > 1.2
				and math.abs(np.X - p.Position.X) <= p.Size.X / 2 and math.abs(np.Z - p.Position.Z) <= p.Size.Z / 2 then
				hrp.CFrame = CFrame.new(np)
				hum.Touched:Fire(p, hrp)
				hum.Health = 0
				hum:ChangeState(Enum.HumanoidStateType.Dead)
				hum.Died:Fire()
				mdl.off = true
				return
			end
		end
	end
	-- (PR 6: landing on a part with the TestKill attribute kills, like a kill brick)
	if mdl.onFloor then
		for _, p in ipairs(folder:GetChildren()) do
			if p:IsA("BasePart") and p:GetAttribute("TestKill") and math.abs(np.Y - G - top(p)) < 0.1
				and math.abs(np.X - p.Position.X) <= p.Size.X / 2 + 0.5 and math.abs(np.Z - p.Position.Z) <= p.Size.Z / 2 + 0.5 then
				hrp.CFrame = CFrame.new(np)
				hum.Health = 0
				hum:ChangeState(Enum.HumanoidStateType.Dead)
				hum.Died:Fire()
				mdl.off = true
				return
			end
		end
	end
	hum.FloorMaterial = mdl.onFloor and Enum.Material.Plastic or Enum.Material.Air
	local face = move.Magnitude > 0 and move or Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if face.Magnitude < 1e-6 then face = Vector3.new(0, 0, -1) end
	hrp.CFrame = CFrame.lookAt(np, np + face.Unit)
	hrp.AssemblyLinearVelocity = move * 16 + Vector3.new(0, mdl.vy, 0)
end
local function place(pos, look)
	E.char.hrp.CFrame = CFrame.lookAt(pos, pos + (look or Vector3.xAxis))
	E.char.hrp.AssemblyLinearVelocity = Vector3.zero
	mdl.vy, mdl.onFloor, mdl.space = 0, true, false
	-- (standing: Running on a floor, as Roblox reports it; the state left from an earlier fall read as in the air)
	E.char.hum:ChangeState(Enum.HumanoidStateType.Running)
	E.char.hum.FloorMaterial = Enum.Material.Plastic
	local cam = workspace.CurrentCamera
	cam.CFrame = CFrame.lookAt(pos + Vector3.new(0, 5, 0) - (look or Vector3.xAxis) * 12, pos + Vector3.new(0, 1.5, 0))
end
local statuses = {}
local replanPaused = {}
E.bus:on("autoStatus", function(t)
	statuses[#statuses + 1] = t
	if t:find("^Replanning") then replanPaused[#replanPaused + 1] = E.paused end
end)
local function saw(pat)
	for _, s in ipairs(statuses) do if s:find(pat) then return true end end
	return false
end
local function held()
	local p = E.auto.pilot
	return p and next(p.held) ~= nil
end
local function vkCount(kind, vk)
	local n = 0
	for _, e in ipairs(M.inputLog) do if e[1] == kind and e[2] == vk then n = n + 1 end end
	return n
end
-- runs frames until the run ends (or n frames); onFrame(i) each frame
local function run(n, onFrame)
	local i = 0
	while E.auto.running and i < (n or 900) do
		M.step(1 / 60)
		i = i + 1
		if onFrame then onFrame(i) end
	end
	return i
end
local function yaw(v) return math.deg(math.atan2(-v.X, -v.Z)) end
local function idle()
	if E.auto.running then E.auto:stopRun("Stopped") end
	E.modes:request("idle")
	M.steps(3)
end
local function toIdleEmpty()
	idle()
	E.modes:setRun({})
	M.steps(2)
end
M.windowActive = true
E.settings:set("windowGuarding", 1)
