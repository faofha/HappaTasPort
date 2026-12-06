-- ================================================================================================
-- Live check of Show Trajectory (V3.13, development only, never released). Load a HappaTAS 3 debug build whose debug
-- handle has `import` (tools: sed 'k.debug = { errs = errs,' -> 'k.debug = { import = import, errs = errs,'), then:
--   local L = loadfile("HappaTasTest/trajlive.lua")()
--   L.rig()                                  -- client-side test parts far above the map (floor, ledge, wedges, truss)
--   L.run({ at = CFrame, move = Vector3, runup = frames, tap = bool, hold = bool, frames = n })
--       -> { gap = largest distance line vs real, gapAt = game time, lineLand, realLand, path, line }
--   L.done()                                 -- controls back on, the rig removed
-- The character is driven with Humanoid:Move / Humanoid.Jump in PreRender (the ControlModule off); the line is the
-- one HappaTAS would draw at the end of the frame the run starts (TR:start, TR:world, Sim.run with a point every
-- 1/240 s step); the real root is read after every frame, the physics steps counted from PostSimulation.
-- ================================================================================================
local L = {}
local T = assert(getgenv().__TASpectrum_T, "a HappaTAS 3 debug build first")
local E = T.engine
local TR = E.trajectory
local Sim = T.import("world/trajectory/sim")
local RS = game:GetService("RunService")
local player = game:GetService("Players").LocalPlayer
local UP = Vector3.yAxis

L.Y = 600 -- (the rig's floor top)
L.O = Vector3.new(0, L.Y, 3000)

local controls
local function controlsOff(off)
	task.spawn(function()
		pcall(function()
			local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
			controls = controls or pm:GetControls()
			if off then controls:Disable() else controls:Enable() end
		end)
	end)
end

local function part(cls, name, size, cf, parent)
	local p = Instance.new(cls)
	p.Name, p.Anchored, p.Size, p.CFrame = name, true, size, cf
	p.Material = Enum.Material.Plastic
	p.Parent = parent
	return p
end

function L.rig()
	if L.folder then L.folder:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "TrajLiveRig"
	f.Parent = workspace
	L.folder = f
	local O = L.O
	-- the floor: x -100 .. 100, z -100 .. 100, top at L.Y; its +X side is the ledge (x = 100)
	L.floor = part("Part", "Floor", Vector3.new(200, 2, 200), CFrame.new(O + Vector3.new(0, -1, 0)), f)
	L.edgeX = O.X + 100
	-- wedges rising toward -Z (a WedgePart's slope), 6 high, at x -60 (30 degrees) and x -30 (45 degrees)
	local function wedge(x, deg)
		local len = 6 / math.tan(math.rad(deg))
		local w = part("WedgePart", "Wedge" .. deg, Vector3.new(12, 6, len), CFrame.new(O + Vector3.new(x, 3, -20 - len / 2)), f)
		return w, len
	end
	L.w30, L.len30 = wedge(-60, 30)
	L.w45, L.len45 = wedge(-30, 45)
	-- a lone truss 20 high at x 40, z -40
	L.truss = part("TrussPart", "Truss", Vector3.new(2, 20, 2), CFrame.new(O + Vector3.new(40, 10, -40)), f)
	-- a 1.2 stud gap in a raised floor (4 high): x -80 .. -70, then -68.8 .. -58.8, at z 40 .. 50
	L.gapA = part("Part", "GapA", Vector3.new(10, 4, 10), CFrame.new(O + Vector3.new(-75, 2, 45)), f)
	L.gapB = part("Part", "GapB", Vector3.new(10, 4, 10), CFrame.new(O + Vector3.new(-63.8, 2, 45)), f)
	-- a 1.2 stud slot between two walls 6 high along X (x 0 .. 10): z 70 .. 72 and 73.2 .. 75.2
	L.slotA = part("Part", "SlotA", Vector3.new(10, 6, 2), CFrame.new(O + Vector3.new(5, 3, 71)), f)
	L.slotB = part("Part", "SlotB", Vector3.new(10, 6, 2), CFrame.new(O + Vector3.new(5, 3, 74.2)), f)
	return "rig at " .. tostring(O)
end

local function steps(dt)
	local k = dt * 240
	return math.floor(k + 0.5)
end

-- one scenario; spec = { at, move (world, unit or zero), runup (frames walking before the line is taken), tap (the red
-- line: jump pressed on the next frame for Sim.TAP_HOLD), hold (the jump held the whole time), frames, settle }
function L.run(spec)
	local ch = player.Character
	local hum, hrp = ch:FindFirstChildOfClass("Humanoid"), ch:FindFirstChild("HumanoidRootPart")
	controlsOff(true)
	task.wait(0.2)
	local move = spec.move or Vector3.zero
	local wantJump, wantMove = false, Vector3.zero
	local bind = "TrajLive" .. tostring(math.random(1, 1e6))
	RS:BindToRenderStep(bind, Enum.RenderPriority.Last.Value + 50, function()
		hum:Move(wantMove, false)
		hum.Jump = wantJump
	end)
	local physSteps = 0
	local post = RS.PostSimulation:Connect(function(dt) physSteps = physSteps + steps(dt) end)
	local frameDt = 0
	local hb = RS.Heartbeat:Connect(function(dt) frameDt = dt; TR:noteFrame(dt, 1) end)
	-- settle at the start
	hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	hrp.CFrame = spec.at
	hum:ChangeState(spec.state or Enum.HumanoidStateType.Running)
	for _ = 1, spec.settle or 40 do
		hrp.AssemblyLinearVelocity = Vector3.new(0, hrp.AssemblyLinearVelocity.Y, 0)
		RS.Heartbeat:Wait()
	end
	wantMove = move
	for _ = 1, spec.runup or 0 do RS.Heartbeat:Wait() end
	if spec.hold then wantJump = true end
	RS.Heartbeat:Wait()
	-- the line, as onFrameEnd takes it at the end of this frame
	local st = TR:start(false)
	local movers = TR:findMovers(false, st.pos, 76)
	local world = TR:world(movers)
	local line = Sim.run(st, { move = move, jump = spec.hold, tap = spec.tap }, world, { time = spec.time or 1, every = 1 / 240 })
	local s0 = physSteps
	local path = {}
	local tapLeft = spec.tap and Sim.TAP_HOLD or 0
	for _ = 1, spec.frames or 70 do
		if tapLeft > 1e-9 then wantJump = true elseif not spec.hold then wantJump = false end
		RS.Heartbeat:Wait()
		tapLeft = tapLeft - frameDt
		path[#path + 1] = { s = physSteps - s0, pos = hrp.Position, state = hum:GetState().Name, mat = hum.FloorMaterial.Name }
	end
	wantJump, wantMove = false, Vector3.zero
	RS:UnbindFromRenderStep(bind)
	post:Disconnect()
	hb:Disconnect()
	-- compare: the line's point at the same physics step
	local gap, gapAt = 0, 0
	for _, p in ipairs(path) do
		local q = line[p.s + 1]
		if q then
			local dx, dy, dz = q.X - p.pos.X, q.Y - p.pos.Y, q.Z - p.pos.Z
			local d = math.sqrt(dx * dx + dy * dy + dz * dz)
			if d > gap then gap, gapAt = d, p.s / 240 end
		end
	end
	return { gap = gap, gapAt = gapAt, path = path, line = line, st = st }
end

-- the first step (from the line's start) the height is back at or under y after having been over it by `over`
function L.landStep(list, y, over, get)
	local up = false
	for i, x in ipairs(list) do
		local py, s = get(x, i)
		if py > y + over then up = true end
		if up and py <= y then return s end
	end
	return nil
end

function L.done()
	controlsOff(false)
	if L.folder then L.folder:Destroy() L.folder = nil end
end

return L
