-- ================================================================================================
-- Live check of Show Trajectory on a truss with a ceiling (development only, never released). Load a HappaTAS 3
-- debug build whose debug handle has `import` first, then:
--   local C = loadfile("HappaTasTest/trussceil.lua")()
--   C.rig()                       -- client-side parts far above the map: a floor and trusses with ceilings
--   C.run(spec) -> { path, line, st, switchS }
--     spec = { truss = "t05", out = studs from the face, phases = { { frames, move = "in"|"none", jump = bool }, ... },
--              lineAt = phase index the line is taken at the end of (the input after it is the line's input) }
--   C.done()                      -- the rig removed, controls back on
-- Runs are recorded every physics step (PostSimulation); the line has a point every step.
-- ================================================================================================
local C = {}
local T = assert(getgenv().__TASpectrum_T, "a HappaTAS 3 debug build first")
local E = T.engine
local TR = E.trajectory
local Sim = T.import("world/trajectory/sim")
local RS = game:GetService("RunService")
local player = game:GetService("Players").LocalPlayer

C.O = Vector3.new(0, 600, 3000)

local function part(cls, name, size, cf, parent)
	local p = Instance.new(cls)
	p.Name, p.Anchored, p.Size, p.CFrame = name, true, size, cf
	p.Material = Enum.Material.Plastic
	p.Parent = parent
	return p
end

-- trusses (2 wide) standing on the floor, faced from +Z (the climber walks -Z into them), ceilings 6 x 1 x 6
C.TRUSSES = {
	t0 = { x = -30, h = 12, gap = 0 },
	t05 = { x = -20, h = 12, gap = 0.5 },
	t2 = { x = -10, h = 12, gap = 2 },
	t4 = { x = 0, h = 12, gap = 4 },
	half = { x = 10, h = 12, gap = 0.5, shiftX = 3 }, -- (the ceiling covers half of the truss's top)
	tall = { x = 20, h = 24, gap = 0.5 },
	turned = { x = 35, h = 12, gap = 0.5, yaw = 45 },
	open = { x = 50, h = 12 }, -- (no ceiling: the reference)
}

function C.rig()
	if C.folder then C.folder:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "TrussCeilRig"
	f.Parent = workspace
	C.folder = f
	local O = C.O
	part("Part", "Floor", Vector3.new(200, 2, 200), CFrame.new(O + Vector3.new(0, -1, 0)), f)
	for name, t in pairs(C.TRUSSES) do
		local base = CFrame.new(O + Vector3.new(t.x, 0, 0)) * CFrame.Angles(0, math.rad(t.yaw or 0), 0)
		t.cf = base
		t.truss = part("TrussPart", "Truss_" .. name, Vector3.new(2, t.h, 2), base * CFrame.new(0, t.h / 2, 0), f)
		if t.gap then
			t.ceil = part("Part", "Ceil_" .. name, Vector3.new(6, 1, 6), base * CFrame.new(t.shiftX or 0, t.h + t.gap + 0.5, 0), f)
		end
		-- the face the climber uses: the truss's +Z face (in its own frame)
		t.n = base:VectorToWorldSpace(Vector3.new(0, 0, 1))
		t.faceP = (base * CFrame.new(0, 0, 1)).Position
	end
	return "rig at " .. tostring(O)
end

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

local function steps(dt) return math.floor(dt * 240 + 0.5) end

-- one run; returns the path (every frame: physics step count, root, velocity, state) and the line (a point every
-- step) taken at the end of phase spec.lineAt, for the input of the phase after it
function C.run(spec)
	local t = C.TRUSSES[spec.truss]
	local ch = player.Character
	local hum, hrp = ch:FindFirstChildOfClass("Humanoid"), ch:FindFirstChild("HumanoidRootPart")
	controlsOff(true)
	local into = -t.n
	local wantMove, wantJump = Vector3.zero, false
	local bind = "TrussCeil" .. tostring(math.random(1, 1e6))
	RS:BindToRenderStep(bind, Enum.RenderPriority.Last.Value + 50, function()
		hum:Move(wantMove, false)
		hum.Jump = wantJump
	end)
	local physSteps, frameDt = 0, 0
	local post = RS.PostSimulation:Connect(function(dt) physSteps = physSteps + steps(dt) end)
	local hb = RS.Heartbeat:Connect(function(dt) frameDt = dt; TR:noteFrame(dt, 1) end)
	-- start: on the floor, `out` studs from the face, facing it, still
	local start = t.faceP + t.n * (spec.out or 2.5) + Vector3.new(0, 3, 0)
	hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	hrp.CFrame = CFrame.lookAt(start, start + into)
	hum:ChangeState(Enum.HumanoidStateType.Running)
	for _ = 1, spec.settle or 30 do
		hrp.AssemblyLinearVelocity = Vector3.new(0, hrp.AssemblyLinearVelocity.Y, 0)
		RS.Heartbeat:Wait()
	end
	local path, line, st, switchS = {}, nil, nil, nil
	local s0 = physSteps
	for k, ph in ipairs(spec.phases) do
		wantMove = (ph.move == "in") and into or ((ph.move == "out") and -into or Vector3.zero)
		wantJump = ph.jump == true
		for _ = 1, ph.frames do
			RS.Heartbeat:Wait()
			path[#path + 1] = { s = physSteps - s0, pos = hrp.Position, vel = hrp.AssemblyLinearVelocity, state = hum:GetState().Name, phase = k }
		end
		if k == spec.lineAt then
			-- the line as onFrameEnd takes it at the end of this frame, with the next phase's input
			local nx = spec.phases[k + 1]
			local mv = (nx.move == "in") and into or ((nx.move == "out") and -into or Vector3.zero)
			st = TR:start(false)
			local world = TR:world(TR:findMovers(false, st.pos, 76))
			line = Sim.run(st, { move = mv, jump = nx.jump == true }, world, { time = spec.time or 1.5, every = 1 / 240 })
			switchS = physSteps - s0
		end
	end
	wantMove, wantJump = Vector3.zero, false
	RS:UnbindFromRenderStep(bind)
	post:Disconnect()
	hb:Disconnect()
	return { path = path, line = line, st = st, switchS = switchS, t = t }
end

-- the truss-relative coordinates of a world point: out (along the face normal from the face), up (from the truss top),
-- side (along the face)
function C.rel(t, p)
	local d = p - t.faceP
	local side = t.cf:VectorToWorldSpace(Vector3.new(1, 0, 0))
	return d:Dot(t.n), p.Y - (t.cf.Position.Y + t.h), d:Dot(side)
end

function C.done()
	controlsOff(false)
	if C.folder then C.folder:Destroy() C.folder = nil end
end

return C
