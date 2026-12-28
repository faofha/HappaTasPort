-- ================================================================================================
--  TRAJECTORY  (TASpectrum world plugin, order 70, V3.1 Show Trajectory, spec 2026-11-23): like Geometry Dash's
--  Show Trajectory mods. Green: where the character goes with the keys held now; red: where it goes if it jumps now
--  (only while jump isn't held and a jump can start: on the floor or in coyote time). Predicted by world/trajectory/sim
--  from the character's real position and speed (Idle, recording) or the paused frame's (Create, paused), for
--  Trajectory Time seconds, every frame while moving (phones too, 3.19) and once per change while paused, within a time budget.
--  Settings: Show Trajectory, Trajectory Time, Show Trajectory In (Idle / Create). Never in Test. The lines only
--  draw: they never move the character, touch the world or change the run.
-- ================================================================================================
local Env = import("platform/env")
local Contact = import("world/trajectory/contact")
local Sim = import("world/trajectory/sim")
local Draw = import("world/trajectory/draw")
local Beats = import("world/trajectory/beats")

local Trajectory = { name = "trajectory", order = 70 }
Trajectory.__index = Trajectory
Trajectory.Beats = Beats -- (3.18, for live checks)
Trajectory.Sim = Sim -- (this copy's predictor, for live checks: several loaded builds leave several in memory)

local GREEN, RED = Color3.fromRGB(0, 255, 0), Color3.fromRGB(255, 60, 60)
-- (seconds of work per update: green may use 60 % of it, red the rest. The lines are worked out again on every frame
-- the character or its keys change (every 4th frame before: it looked slow to follow). Live, 1 s lines: both together
-- about 0.6 - 1.2 ms walking in the open, more near walls and moving parts; the budget cuts a line short rather than
-- the frame going over it)
local BUDGET = 0.003
local MAX_JOB = 1 -- (seconds: a line not done by then is cut, whatever the device)
local TRIM_NEAR = 2 -- (studs: the character this close to a finished line is on it)
local EVERY = 1 -- (frames between updates while the character moves)
local Air = Enum.Material.Air
local JUMPING, FREEFALL, CLIMBING = Enum.HumanoidStateType.Jumping, Enum.HumanoidStateType.Freefall, Enum.HumanoidStateType.Climbing
local RUNNING, RUNNING_NP, LANDED = Enum.HumanoidStateType.Running, Enum.HumanoidStateType.RunningNoPhysics, Enum.HumanoidStateType.Landed
-- the humanoid states the line follows, by Roblox's state (nil: anything else, the line decides from its own reads)
local STATE_NAMES = { [RUNNING] = "Running", [RUNNING_NP] = "Running", [JUMPING] = "Jumping", [FREEFALL] = "Freefall",
	[LANDED] = "Landed", [CLIMBING] = "Climbing" }
local STATE_TIMER = { Jumping = 0.5, Landed = 0.05 }

-- (walking on with the same keys at the same speed, still on the line drawn: it is kept, not worked out again. Live it
-- was 2.6 ms a frame redone every frame; at most this old in game time, the velocity within KEEP_SPEED of the line's start)
local KEEP_TIME, KEEP_SPEED, KEEP_NEAR = 0.1, 0.1, 0.05
local CONTROLS_EVERY = 2 -- (seconds between looks for the game's control script)
local MAX_SEGMENTS = 60 -- (per line: a long Trajectory Time gets longer segments, not more of them)
-- (phase 3: moving parts near the character, nearest first; one that moves less than this is part of the still world)
local MAX_MOVERS, STILL = 24, 1e-3
local SPIN = 0.01 -- (rad/s: slower spins are taken as none, 0.03 studs a second 3 studs from the centre)
local CAND_MOVE = 16 -- (studs the character may move before the list of parts in reach is made again)
-- (3.19, the checked-empty space over a floor: on a plain block's flat top, one box query CLEAR_HALF studs to each side
-- (inside the top) and at least CLEAR_UP high finds nothing; inside it a ray down meets the top, and a ray, a cast or an
-- overlap that stays inside meets nothing, with no query. Live a line asked ~2400 rays, most of them the floor sensor's
-- 5 a frame on the same floor)
Trajectory.CLEAR = true
local CLEAR_HALF, CLEAR_UP, CLEAR_SKIN, CLEAR_KEEP = 6, 10, 1e-3, 8

local LODGED_SPEED, LODGED_TIME = 0.5, 0.03 -- (3.5: a lodge: under this many stud/s up or down for this long in the air)

function Trajectory.new(E)
	local self = setmetatable({ E = E, uis = Env.svc("UserInputService"), n = 0, air = 0, key = nil, draw = nil,
		lines = {}, budget = nil, runs = 0, jumped = false, clock = 0, seen = setmetatable({}, { __mode = "k" }), movers = {},
		controlsFound = nil, controlsAt = -math.huge, lastRun = -math.huge }, Trajectory)
	self.touchOnly = self.uis ~= nil and self.uis.TouchEnabled == true and self.uis.KeyboardEnabled ~= true
	E.life:own(function()
		if self.draw then self.draw:destroy() end
		if self.gui then pcall(function() self.gui:Destroy() end) end
	end)
	return self
end

-- in the air for the start state: no floor, or Jumping / Freefall. Live, the floor material still showed the floor for
-- about 2 frames after a takeoff (rising at 49) and the line started "on the floor" with no upward speed (a 5.4 stud
-- jump of the line); a start still falling onto the floor is found by the predictor itself (it looks under the root)
function Trajectory.airborne(state, floorMaterial, vy)
	if floorMaterial == Air then return true end
	return state == JUMPING or state == FREEFALL
end

-- a jump still to come at the start: Jumping and not risen yet. Roblox pushes the jump speed on the first step only; the
-- state stays Jumping a frame or two longer while the speed already falls (live: Jumping at +51.4 after the push), and
-- pushing again there moved the line's landing 0.27 - 0.40 studs for a frame
-- is a paused frame on the floor: no coyote timer, not in the air, and still, or running no faster up or down than the
-- walk speed (running up or down a slope moves the root up or down: a vy test alone called it falling; Roblox stays
-- Running for about 0.1 s after walking off a ledge, so a faster one is falling)
function Trajectory.pausedOnFloor(cy, state, vy, walkSpeed)
	if cy ~= nil or state == JUMPING.Value or state == FREEFALL.Value then return false end
	if math.abs(vy) <= 1e-3 then return true end
	return (state == RUNNING.Value or state == RUNNING_NP.Value or state == LANDED.Value) and math.abs(vy) <= (walkSpeed or 16)
end

function Trajectory.jumpPending(state, vy)
	return state == JUMPING and vy < 1
end

function Trajectory:wanted()
	local E = self.E
	local s = E.settings
	if not s:on("showTrajectory") or not E.char:loaded() then return false end
	if not E.char.model:IsDescendantOf(workspace) then return false end -- (a removed character: respawning)
	local hum = E.char.hum
	if not hum or hum.Health <= 0 then return false end
	if E.mode == 1 then return s:has("showTrajectoryIn", "Idle") end
	if E.mode == 2 then return s:has("showTrajectoryIn", "Create") end
	if E.mode == 3 then return s:has("showTrajectoryIn", "Test") end
	return false
end

function Trajectory:clear()
	self.lines = {}
	self.key = nil
	self.job = nil
	if self.draw then self.draw:hide("green"); self.draw:hide("red") end -- (the TAS path has its own rules)
end

function Trajectory:jumpHeld()
	local hum = self.E.char.hum
	local held = false
	local typing = self.E.typing and self.E.typing:active(nil)
	if self.uis and not typing then pcall(function() held = self.uis:IsKeyDown(Enum.KeyCode.Space) end) end
	return held or (hum ~= nil and hum.Jump == true)
end

-- how far the stick is pushed, 0..1 (1 when nothing says otherwise). Humanoid.MoveDirection is always length 1
-- (live 2026-11-29: Humanoid:Move at half length walks at 8, MoveDirection length 1): the strength of a phone's
-- thumbstick or a gamepad's stick is only in Roblox's control script, PlayerModule.controls.activeController.moveVector.
-- Read as plain fields (no call into the game's code); a keyboard's diagonal (length 1.41) is 1
function Trajectory:controls()
	if self.controlsFound then return self.controlsFound end
	local now = os.clock()
	if now - self.controlsAt < CONTROLS_EVERY then return nil end
	self.controlsAt = now
	pcall(function()
		local lp = Env.svc("Players").LocalPlayer
		local ps = lp and lp:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if not pm then return end
		local mod = require(pm)
		local c = type(mod) == "table" and rawget(mod, "controls")
		if type(c) == "table" then self.controlsFound = c end
	end)
	return self.controlsFound
end
function Trajectory:stickScale()
	local c = self:controls()
	local ac = c and rawget(c, "activeController")
	local mv = type(ac) == "table" and rawget(ac, "moveVector")
	if typeof(mv) ~= "Vector3" then return 1 end
	local m = Vector3.new(mv.X, 0, mv.Z).Magnitude
	if m < 1e-6 then return 1 end
	return math.min(1, m)
end

-- the world as the predictor sees it: Roblox's own casts, without the character or TASpectrum's parts (under the camera)
-- the highest point of a part (its box, turned)
local function topOf(part)
	local cf, sz = part.CFrame, part.Size
	return part.Position.Y + (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2
end

-- what a part does to the character (phase 2: the EToH kit's objects, with the kit's defaults, v6.1.3): a bounce pad
-- (BouncePadConfiguration: Power 100, RelativeForce false), a conveyor (ConveyorConfiguration: Speed 10, along
-- LookVector; any other anchored part that moves too), a truss (TrussPart: top). Attributes are the unscaled values:
-- the speed hack scales the kit's config tables, not them
local function effectOf(part)
	if part:IsA("TrussPart") then return { kind = "truss", top = topOf(part) } end
	if part:GetAttribute("Activated") == false then return nil end
	local c = part:FindFirstChild("BouncePadConfiguration")
	if c then
		local power = tonumber(c:GetAttribute("Power")) or 100
		local rel = c:GetAttribute("RelativeForce") == true
		return { kind = "bounce", power = power, relative = rel and (-part.CFrame.RightVector * power) or nil }
	end
	local cc = part:FindFirstChild("ConveyorConfiguration")
	if cc then return { kind = "conveyor", vel = part.CFrame.LookVector * (tonumber(cc:GetAttribute("Speed")) or 10) } end
	if part.Anchored and part.AssemblyLinearVelocity.Magnitude > 1e-3 then return { kind = "conveyor", vel = part.AssemblyLinearVelocity } end
	return nil
end

-- a kit jump launcher's hitbox (JumpLauncherHitbox, next to the launcher with LauncherConfiguration: Force 60)
local function launcherOf(hitbox)
	local parent = hitbox.Parent
	if not parent then return nil end
	for _, k in ipairs(parent:GetChildren()) do
		if k:IsA("BasePart") and k:FindFirstChild("LauncherConfiguration") then
			if k:GetAttribute("Activated") == false then return nil end
			return { up = k.CFrame.UpVector, force = tonumber(k.LauncherConfiguration:GetAttribute("Force")) or 60 }
		end
	end
	return nil
end

-- ------------------------------------------------------------------------------------------------ moving parts (phase 3)
-- a moving part's motion { part, o, v (the speed at o), w (spin, rad/s), carry }: its pose t seconds on is guessed
-- from that (turning about o by w x t while o moves on by v x t). Live, a physics part carries a character standing
-- on it (the floor's speed, like a conveyor); an anchored part moved by setting its CFrame carries nothing, velocity
-- set or not (2026-11-23)
local function poseAt(m, t)
	local c = m.cache
	if c.t == t then return c.M, c.inv end
	Trajectory.poseBuilds = (Trajectory.poseBuilds or 0) + 1
	local M = CFrame.new(m.v * t)
	local a = m.w.Magnitude * t
	if a > 1e-9 then M = M * CFrame.new(m.o) * CFrame.fromAxisAngle(m.w.Unit, a) * CFrame.new(-m.o) end
	c.t, c.M, c.inv = t, M, M:Inverse()
	return M, c.inv
end

-- (a part's motion read from the CO player's state for the frame shown: 1-3 its keyframe's position, 36-38 speed,
-- 39-41 spin, x1000; 49 = 3: the speed is the one at that position, else the assembly's at its centre of mass)
local function recorded(s)
	if not (s and s[1] and s[36]) then return nil end
	return Vector3.new(s[1], s[2], s[3]) / 1000, Vector3.new(s[36], s[37], s[38]) / 1000, Vector3.new(s[39], s[40], s[41]) / 1000
end

-- how a part moves now: live: a loose part's assembly velocity and spin; an anchored one by its CFrame change since the
-- last update (game time between them). Paused in Create: the frame's recorded motion (the parts are held there)
function Trajectory:motionOf(part, paused, reg, player)
	local o, v, w, carry
	if paused then
		local id = reg and reg.ids and reg.ids[part]
		local cur = player and player.cur
		local s = id and cur and cur[id]
		local key
		key, v, w = recorded(s)
		if not key then return nil end
		-- (the part is held on the frame's pose, turned on from its keyframe: the speed where it is now)
		o = part.Position
		local from = key
		if s[49] ~= 3 then
			local okC, com = pcall(function() return part.AssemblyCenterOfMass end)
			from = (okC and typeof(com) == "Vector3") and com or o
		end
		v = v + w:Cross(o - from)
		local was = reg.orig and reg.orig[part]
		if was == nil then was = part.Anchored end
		carry = was == false
	elseif not part.Anchored then
		o, v, w, carry = part.AssemblyCenterOfMass, part.AssemblyLinearVelocity, part.AssemblyAngularVelocity, true
	else
		local cf, now = part.CFrame, self.clock
		local last = self.seen[part]
		if not last then
			self.seen[part] = { cf = cf, t = now }
			self.watching = true -- (looked at once: the next update measures it)
			return nil
		end
		local lcf, dt = last.cf, now - last.t
		last.cf, last.t = cf, now
		if lcf == cf then return nil end -- (still: nothing to measure, the lines can rest)
		self.watching = true -- (it moves: the lines keep updating to follow it)
		-- (0.15 s at most between the two looks: longer, a fast spin could read backwards)
		if dt < 1e-4 or dt > 0.15 then return nil end
		cf, last = cf, { cf = lcf }
		local axis, angle = (cf.Rotation * last.cf.Rotation:Inverse()):ToAxisAngle()
		o, v, w, carry = cf.Position, (cf.Position - last.cf.Position) / dt, (angle > 1e-9) and axis * (angle / dt) or Vector3.zero, false
	end
	if v.Magnitude < STILL and w.Magnitude < STILL then return nil end
	return { part = part, o = o, v = v, w = w, carry = carry, r = part.Size.Magnitude / 2, cache = {} }
end

-- (3.19) no Terrain voxels (the checked-empty space's box query doesn't see Terrain): looked at once a second
function Trajectory:terrainEmpty()
	local now = os.clock()
	if self.terrainAt and now - self.terrainAt < 1 then return self.terrainOk end
	self.terrainAt = now
	local ok, n = pcall(function() return workspace.Terrain:CountCells() end)
	self.terrainOk = ok and n == 0
	return self.terrainOk
end

-- forget the anchored parts' last looks (a pause, a mode change: their next look starts a new measure)
function Trajectory:clearSeen()
	table.clear(self.seen)
	self.cand = nil
end

-- the moving parts near `center`: client objects (the CO registry) or, without it, loose parts within reach
function Trajectory:findMovers(paused, center, reach)
	local E = self.E
	local co = E.co
	local reg = co and co.reg
	local player = co and co.player
	local list = {}
	self.watching = false
	-- (the parts in reach are listed about once a second, or after the character moved CAND_MOVE studs: a tower's
	-- registry can hold thousands of client objects; each update then looks at that short list only)
	local ready = reg and reg.isReady and reg:isReady()
	local cand = self.cand
	if not cand or os.clock() - cand.at > 1 or (center - cand.c).Magnitude > CAND_MOVE or cand.reach ~= reach
		or cand.ready ~= (ready and true or false) or cand.paused ~= paused then
		cand = { at = os.clock(), c = center, reach = reach, ready = ready and true or false, paused = paused, parts = {} }
		local within = reach + CAND_MOVE
		local function list1(part)
			if part.Parent and part.CanCollide and (part.Position - center).Magnitude <= within + part.Size.Magnitude / 2 then
				cand.parts[#cand.parts + 1] = part
			end
		end
		if ready then
			reg:eachPart(list1)
		elseif not paused then
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Exclude
			op.FilterDescendantsInstances = { E.char.model }
			for _, part in ipairs(workspace:GetPartBoundsInRadius(center, within, op)) do
				if not part.Anchored then list1(part) end
			end
		end
		self.cand = cand
	end
	for _, part in ipairs(cand.parts) do
		if part.Parent and part.CanCollide and (part.Position - center).Magnitude <= reach + part.Size.Magnitude / 2 then
			local m = self:motionOf(part, paused, reg, player)
			if m then m.d = (part.Position - center).Magnitude; list[#list + 1] = m end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for k = MAX_MOVERS + 1, #list do list[k] = nil end
	return list
end

-- (3.18) beats: the beat block groups near (world/trajectory/beats): their blocks are left out of the queries and met
-- by the group's own solid-at-a-time maths instead
function Trajectory:world(movers, beats)
	movers = movers or {}
	beats = beats or {}
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { self.E.char.model }
	if workspace.CurrentCamera then ex[#ex + 1] = workspace.CurrentCamera end
	for _, g in ipairs(beats) do ex[#ex + 1] = g.cfg.Parent end
	for _, m in ipairs(movers) do
		ex[#ex + 1] = m.part
		local mp = RaycastParams.new()
		mp.FilterType = Enum.RaycastFilterType.Include
		mp.FilterDescendantsInstances = { m.part }
		mp.RespectCanCollide = true
		m.params = mp
	end
	p.FilterDescendantsInstances = ex
	p.RespectCanCollide = true
	local o = OverlapParams.new()
	o.FilterType = Enum.RaycastFilterType.Exclude
	o.FilterDescendantsInstances = { self.E.char.model, workspace.CurrentCamera }
	local effects, launchers, surfaces, wallOf = {}, {}, {}, {}
	-- ---------------------------------------------------------------- the checked-empty space over floors
	local regions, failed = {}, {}
	local bcache = {} -- (3.19: the beat blocks' looks for this prediction, see Beats.hit)
	local clearOn = Trajectory.CLEAR and self:terrainEmpty()
	local cp = nil
	if clearOn then
		cp = OverlapParams.new()
		cp.FilterType = Enum.RaycastFilterType.Exclude
		cp.FilterDescendantsInstances = ex
		cp.RespectCanCollide = true
	end
	-- (the space the box lo .. hi is inside, if any)
	local function within(lo, hi)
		for k = #regions, 1, -1 do
			local R = regions[k]
			if lo.X >= R.x0 and hi.X <= R.x1 and lo.Z >= R.z0 and hi.Z <= R.z1 and lo.Y > R.top + CLEAR_SKIN and hi.Y <= R.y1 then return R end
		end
		return nil
	end
	-- (the space a ray straight down from origin starts in)
	local function over(origin)
		for k = #regions, 1, -1 do
			local R = regions[k]
			if origin.X >= R.x0 and origin.X <= R.x1 and origin.Z >= R.z0 and origin.Z <= R.z1 and origin.Y > R.top + CLEAR_SKIN
				and origin.Y <= R.y1 then return R end
		end
		return nil
	end
	-- (a ray down from origin met r: on a plain block's flat top along the axes, check the space over it once)
	local function learn(origin, r)
		local P = r.Instance
		if not (P and P.ClassName == "Part" and P.Shape == Enum.PartType.Block) or r.Normal.Y < 1 - 1e-9 then return end
		local cf, sz = P.CFrame, P.Size
		local R, U = cf.RightVector, cf.UpVector
		if U.Y < 1 - 1e-9 or not (math.abs(R.X) > 1 - 1e-9 or math.abs(R.Z) > 1 - 1e-9) then return end
		local hx = (math.abs(R.X) > 0.5) and sz.X / 2 or sz.Z / 2
		local hz = (math.abs(R.X) > 0.5) and sz.Z / 2 or sz.X / 2
		local c = cf.Position
		local top = c.Y + sz.Y / 2
		local at = r.Position
		for _, f in ipairs(failed) do
			if f.part == P and math.abs(f.x - at.X) < 2 and math.abs(f.z - at.Z) < 2 then return end
		end
		local x0, x1 = math.max(c.X - hx, at.X - CLEAR_HALF), math.min(c.X + hx, at.X + CLEAR_HALF)
		local z0, z1 = math.max(c.Z - hz, at.Z - CLEAR_HALF), math.min(c.Z + hz, at.Z + CLEAR_HALF)
		local hgt = math.max(CLEAR_UP, origin.Y - top + 6)
		local ok = x1 - x0 >= 1 and z1 - z0 >= 1
		if ok then
			local box = Vector3.new(x1 - x0, hgt, z1 - z0)
			-- (the floor itself is listed too: live its bounds touch a box 0.001 over its top)
			for _, q in ipairs(workspace:GetPartBoundsInBox(CFrame.new((x0 + x1) / 2, top + CLEAR_SKIN + hgt / 2, (z0 + z1) / 2), box, cp)) do
				if q ~= P then ok = false break end
			end
		end
		if not ok then
			if #failed >= CLEAR_KEEP then table.remove(failed, 1) end
			failed[#failed + 1] = { part = P, x = at.X, z = at.Z }
			return
		end
		if #regions >= CLEAR_KEEP then table.remove(regions, 1) end
		regions[#regions + 1] = { part = P, top = top, normal = r.Normal, x0 = x0, x1 = x1, z0 = z0, z1 = z1, y1 = top + CLEAR_SKIN + hgt }
	end
	-- (the still world's answer to a ray: from the checked space when it can, else asked)
	local function staticRay(origin, d)
		if clearOn then
			local e = origin + d
			if within(Vector3.new(math.min(origin.X, e.X), math.min(origin.Y, e.Y), math.min(origin.Z, e.Z)),
				Vector3.new(math.max(origin.X, e.X), math.max(origin.Y, e.Y), math.max(origin.Z, e.Z))) then return nil end
			if d.X == 0 and d.Z == 0 and d.Y < 0 then
				local R = over(origin)
				if R then
					if e.Y > R.top then return nil end
					return { pos = Vector3.new(origin.X, R.top, origin.Z), normal = R.normal, part = R.part, dist = origin.Y - R.top }
				end
				local r = workspace:Raycast(origin, d, p)
				if r then learn(origin, r) end
				return r and { pos = r.Position, normal = r.Normal, part = r.Instance, dist = r.Distance } or nil
			end
		end
		local r = workspace:Raycast(origin, d, p)
		return r and { pos = r.Position, normal = r.Normal, part = r.Instance, dist = r.Distance } or nil
	end
	-- (a box's reach along the axes, turned as cf)
	local function aabbHalf(cf, size)
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local hs = size / 2
		return Vector3.new(math.abs(r.X) * hs.X + math.abs(u.X) * hs.Y + math.abs(l.X) * hs.Z,
			math.abs(r.Y) * hs.X + math.abs(u.Y) * hs.Y + math.abs(l.Y) * hs.Z,
			math.abs(r.Z) * hs.X + math.abs(u.Z) * hs.Y + math.abs(l.Z) * hs.Z)
	end
	-- (each mover's box at the update: turned parts by their turned size, spinning ones as a ball; at t its centre has
	-- moved by v x t, plus at most its distance from the spin's centre when it spins about another point)
	for _, m in ipairs(movers) do
		local cf, sz = m.part.CFrame, m.part.Size / 2
		-- (physics jitter: live the kit's sliding platform read 0.00009 rad/s; under SPIN it doesn't turn)
		if m.w.Magnitude < SPIN then m.w = Vector3.zero end
		m.c, m.ws, m.arm = cf.Position, m.w.Magnitude, (cf.Position - m.o).Magnitude
		if m.ws > 1e-9 then
			m.half = Vector3.new(m.r, m.r, m.r)
		else
			local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
			m.half = Vector3.new(math.abs(R.X) * sz.X + math.abs(U.X) * sz.Y + math.abs(L.X) * sz.Z,
				math.abs(R.Y) * sz.X + math.abs(U.Y) * sz.Y + math.abs(L.Y) * sz.Z,
				math.abs(R.Z) * sz.X + math.abs(U.Z) * sz.Y + math.abs(L.Z) * sz.Z)
		end
	end
	-- (can mover m at time t touch the box lo .. hi)
	local function touches(m, t, lo, hi)
		local c, h = m.c + m.v * t, m.half
		local g = m.arm * math.min(2, m.ws * t)
		return c.X + h.X + g >= lo.X and c.X - h.X - g <= hi.X and c.Y + h.Y + g >= lo.Y and c.Y - h.Y - g <= hi.Y
			and c.Z + h.Z + g >= lo.Z and c.Z - h.Z - g <= hi.Z
	end
	-- (the movers' hit at time t, if nearer than `best`: the query moved back to where the part was at the update; a
	-- part that only slides is just shifted back, no turned pose)
	local function moverHit(t, a, d, reach, best, query)
		local hit = nil
		t = t or 0
		local b = a + d
		local lo = Vector3.new(math.min(a.X, b.X) - reach, math.min(a.Y, b.Y) - reach, math.min(a.Z, b.Z) - reach)
		local hi = Vector3.new(math.max(a.X, b.X) + reach, math.max(a.Y, b.Y) + reach, math.max(a.Z, b.Z) + reach)
		for _, m in ipairs(movers) do
			if m.part.Parent and touches(m, t, lo, hi) then
				local r, pos, normal
				if m.ws <= 1e-9 then
					local off = m.v * t
					r = query(m, nil, off)
					if r then pos, normal = r.Position + off, r.Normal end
				else
					local M, inv = poseAt(m, t)
					r = query(m, inv)
					if r then pos, normal = M * r.Position, M:VectorToWorldSpace(r.Normal) end
				end
				local dist = r and r.Distance
				if r and dist < best then
					best = dist
					hit = { pos = pos, normal = normal, dist = dist, part = r.Instance,
						vel = m.v + m.w:Cross(pos - (m.o + m.v * t)), carry = m.carry }
				end
			end
		end
		return hit
	end
	return {
		-- (a mover may be near pos at t: the predictor checks for walls on that step instead of trusting a clear look-ahead)
		near = function(pos, t)
			-- (the wall check: the body box (1 stud above and below the root) and its look-ahead)
			local lo, hi = pos - Vector3.new(2.5, 1.1, 2.5), pos + Vector3.new(2.5, 1.1, 2.5)
			for _, m in ipairs(movers) do
				if touches(m, t or 0, lo, hi) then return true end
			end
			return #beats > 0 and Beats.touches(beats, lo, hi, bcache)
		end,
		-- (3.19) rays straight down from every point of the box c +- ext, ln long: the floor's checked-empty space they
		-- all start in and reach the top of, when no beat block or moving part can be in between; else nil
		flatFloor = function(c, ext, ln, t)
			if not clearOn or #regions == 0 then return nil end
			local lo, hi = c - ext, c + ext
			local R = within(lo, hi)
			if not R or hi.Y - ln > R.top then return nil end
			local blo = Vector3.new(lo.X, R.top, lo.Z)
			if #beats > 0 and Beats.touches(beats, blo, hi, bcache) then return nil end
			for _, m in ipairs(movers) do
				if touches(m, t or 0, blo, hi) then return nil end
			end
			return R
		end,
		ray = function(origin, d, t)
			local hit = staticRay(origin, d)
			if #beats > 0 then hit = Beats.hit(beats, t, origin, d, nil, nil, hit and hit.dist or math.huge, bcache) or hit end
			if #movers == 0 then return hit end
			return moverHit(t, origin, d, 0, hit and hit.dist or math.huge, function(m, inv, off)
				if off then return workspace:Raycast(origin - off, d, m.params) end
				return workspace:Raycast(inv * origin, inv:VectorToWorldSpace(d), m.params)
			end) or hit
		end,
		cast = function(cf, size, d, t)
			local hit = nil
			local inside = false
			if clearOn and #regions > 0 then
				local h, a = aabbHalf(cf, size), cf.Position
				local b = a + d
				inside = within(Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z)) - h,
					Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z)) + h) ~= nil
			end
			if not inside then
				local r = workspace:Blockcast(cf, size, d, p)
				hit = r and { pos = r.Position, normal = r.Normal, dist = r.Distance, part = r.Instance } or nil
			end
			if #beats > 0 then hit = Beats.hit(beats, t, cf.Position, d, cf, size, hit and hit.dist or math.huge, bcache) or hit end
			if #movers == 0 then return hit end
			return moverHit(t, cf.Position, d, size.Magnitude / 2, hit and hit.dist or math.huge, function(m, inv, off)
				if off then return workspace:Blockcast(cf - off, size, d, m.params) end
				return workspace:Blockcast(inv * cf, size, inv:VectorToWorldSpace(d), m.params)
			end) or hit
		end,
		-- (a part's elasticity and friction for a head bounce; nil: Plastic)
		surface = function(part)
			local sf = surfaces[part]
			if sf == nil then
				local ok, pp = pcall(function() return part.CurrentPhysicalProperties end)
				sf = (ok and pp and { elasticity = pp.Elasticity, elasticityWeight = pp.ElasticityWeight, friction = pp.Friction,
					frictionWeight = pp.FrictionWeight }) or false
				surfaces[part] = sf
			end
			return sf or nil
		end,
		effect = function(part)
			local e = effects[part]
			if e == nil then e = effectOf(part) or false; effects[part] = e end
			return e or nil
		end,
		-- (is a solid part in this box: once per prediction, see Sim.run's turn)
		overlap = function(cf, size)
			-- (the checked space leaves out moving parts and beat blocks: with none near it answers for everything)
			if clearOn and #regions > 0 and #movers == 0 and #beats == 0 then
				local h = aabbHalf(cf, size)
				if within(cf.Position - h, cf.Position + h) then return false end
			end
			for _, hit in ipairs(workspace:GetPartBoundsInBox(cf, size, o)) do
				if hit.CanCollide then return true end
			end
			return false
		end,
		-- (3.5: the solid parts in this box, for the flight map: world/auto/airpath)
		solids = function(cf, size)
			local list = {}
			for _, hit in ipairs(workspace:GetPartBoundsInBox(cf, size, o)) do
				if hit.CanCollide and hit.Name ~= "HappaTASIgnore" and not hit:IsA("Terrain") then list[#list + 1] = hit end
			end
			return list
		end,
		-- (3.5: the solid boxes near c, half = how far each way, as world/trajectory/contact takes them; false when something
		-- else is there: a truss, a round or a wedge or a mesh, a kit part that throws or carries, a part that moves)
		walls = function(c, half)
			local lo, hi = c - half, c + half
			if clearOn and #regions > 0 and #movers == 0 and #beats == 0 and within(lo, hi) then return {} end
			if #beats > 0 and Beats.touches(beats, lo, hi, bcache) then return false end
			for _, m in ipairs(movers) do
				if touches(m, 0, lo, hi) then return false end
			end
			local list = {}
			for _, hit in ipairs(workspace:GetPartBoundsInBox(CFrame.new(c), half * 2, o)) do
				if hit.CanCollide then
					local b = wallOf[hit]
					if b == nil then
						b = false
						local e = effects[hit]
						if e == nil then e = effectOf(hit) or false; effects[hit] = e end
						if not e and hit:IsA("Part") and hit.Shape == Enum.PartType.Block then
							local ok, pp = pcall(function() return hit.CurrentPhysicalProperties end)
							b = Contact.wall(hit.CFrame, hit.Size, ok and pp or nil, hit)
						end
						wallOf[hit] = b
					end
					if not b then return false end
					list[#list + 1] = b
				end
			end
			return Contact.sorted(list)
		end,
		-- (asked only while a jump is wanted: one box query at the body)
		launcher = function(pos, box, rot)
			for _, hit in ipairs(workspace:GetPartBoundsInBox(rot + pos, box, o)) do
				if hit.Name == "JumpLauncherHitbox" then
					local l = launchers[hit]
					if l == nil then l = launcherOf(hit) or false; launchers[hit] = l end
					if l then return l end
				end
			end
			return nil
		end,
	}
end

-- a climbing character's truss: the TrussPart in front of the root; `anyPart` (the humanoid is climbing): any part
-- there, Roblox climbs the edges of plain parts too
function Trajectory:trussAhead(cf, anyPart)
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if look.Magnitude < 1e-6 then return nil end
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { self.E.char.model, workspace.CurrentCamera }
	-- (from the root down to the feet: near the top the root is already above the truss, live; Roblox climbs on to
	-- 2.4 studs above it. A truss at any of the three heights wins over a plain part: dzr's file, a pillar on a truss's
	-- top was in front of the root and the line climbed it. The rays start 1 stud behind the root: a ray that starts
	-- inside the truss doesn't see it)
	local r, plain
	for _, dy in ipairs({ 0, -1.5, -2.9 }) do
		local hit = workspace:Raycast(cf.Position + Vector3.new(0, dy, 0) - look.Unit, look.Unit * 4, p)
		if hit and hit.Instance then
			if hit.Instance:IsA("TrussPart") then r = hit break end
			plain = plain or hit
		end
	end
	if not r and anyPart then r = plain end
	if not r then return nil end
	local n = Vector3.new(r.Normal.X, 0, r.Normal.Z)
	if n.Magnitude < 1e-6 then return nil end
	return { n = n.Unit, top = topOf(r.Instance), part = r.Instance, plain = not r.Instance:IsA("TrussPart") or nil }
end

-- the floor's normal right under the root (nil when nothing is there within a stud of the feet): on a wedge's top edge
-- only the footprint is still on it, and Roblox's own floor there is reported flat
function Trajectory:floorUnder(cf, ground)
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { self.E.char.model, workspace.CurrentCamera }
	p.RespectCanCollide = true
	local hit = workspace:Raycast(cf.Position, Vector3.new(0, -(ground + 1), 0), p)
	return hit and hit.Normal or nil
end

-- the body's collision box (R6 Torso, R15 UpperTorso + LowerTorso) and how far its head reaches above the root (R6:
-- 2.2, the head's top; the default 2 hit ceilings 0.2 studs late), worked out once per character
function Trajectory:body(model, hrp, r6)
	if self.bodyOf == model and self.bodyBox then return self.bodyBox, self.bodyTop end
	local box, top = Vector3.new(2, 2, 1), 2
	pcall(function()
		local parts = r6 and { model:FindFirstChild("Torso") } or { model:FindFirstChild("UpperTorso"), model:FindFirstChild("LowerTorso") }
		if #parts > 0 then
			local x, y, z = 0, 0, 0
			for _, q in ipairs(parts) do x, y, z = math.max(x, q.Size.X), y + q.Size.Y, math.max(z, q.Size.Z) end
			if x > 0 and y > 0 and z > 0 then box = Vector3.new(x, y, z) end
		end
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local h = hrp.CFrame:PointToObjectSpace(head.Position).Y + head.Size.Y / 2
			if h > 0.5 and h < 10 then top = h end
		end
	end)
	self.bodyOf, self.bodyBox, self.bodyTop = model, box, top
	return box, top
end

-- where the prediction starts: the paused frame (Create, paused) or the character now
-- the client's UserGameSettings (shift lock and first person set its RotationType), looked up once
function Trajectory.userGameSettings()
	if Trajectory.ugs == nil then
		Trajectory.ugs = false
		pcall(function() Trajectory.ugs = UserSettings():GetService("UserGameSettings") end)
	end
	return Trajectory.ugs or nil
end

function Trajectory:start(paused)
	local E = self.E
	local ch, hum, hrp = E.char, E.char.hum, E.char.hrp
	local r6 = hum.RigType == Enum.HumanoidRigType.R6
	local box, top = self:body(ch.model, hrp, r6)
	-- (the rest height: live R6 3 + Hip Height (3, 4, 5, 7 at 0, 1, 2, 4), R15 Hip Height + half the root)
	local st = { ground = (r6 and 2 + hum.HipHeight or hum.HipHeight) + hrp.Size.Y / 2, hipHeight = hum.HipHeight, box = box, top = top,
		walkSpeed = hum.WalkSpeed, jumpSpeed = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * workspace.Gravity * hum.JumpHeight) / Sim.JUMP_SCALE,
		maxSlope = hum.MaxSlopeAngle, gravity = workspace.Gravity, jumping = false }
	-- (physics steps a frame: Roblox works the humanoid out once a frame, which decides when a truss can be grabbed
	-- again after a jump off it)
	st.stepsPerFrame = self.spf or 1
	-- (V3.13: the frames' own step counts, and the humanoid's state and its timer: the line runs Roblox's frames)
	if self.frameLog and #self.frameLog > 0 then st.frameSteps = table.clone(self.frameLog) end
	local cf, vel
	if paused and E.frame >= 1 and E.frame <= E.tl:count() then
		cf, vel = ch:cframeAt(E.tl, E.frame), ch:linAt(E.tl, E.frame)
		local cy = E.tl:getList("CY", E.frame)
		local state = E.tl:get("State", E.frame, 1)
		-- (CY isn't saved: a run loaded from a file has none, so a fall is told by its speed and state)
		st.onFloor = Trajectory.pausedOnFloor(cy, state, vel.Y, hum.WalkSpeed)
		st.offTime = (type(cy) == "table" and tonumber(cy[1])) or (st.onFloor and 0 or 1)
		st.airJumped = (type(cy) == "table" and cy[2] == 1) or state == JUMPING.Value
		-- (3.5: a lodge: it hung there over the last LODGED_TIME)
		local n, t = E.frame, 0
		while n >= 1 and t < LODGED_TIME and E.tl:get("State", n, 1) == FREEFALL.Value and math.abs(ch:linAt(E.tl, n).Y) < LODGED_SPEED do
			t = t + (tonumber(E.tl:get("FrameTime", n, 1)) or 0)
			n = n - 1
		end
		st.lodged = t >= LODGED_TIME
	else
		cf, vel = hrp.CFrame, hrp.AssemblyLinearVelocity
		local state = hum:GetState()
		st.state = STATE_NAMES[state]
		local seed = st.state and STATE_TIMER[st.state]
		-- (the state's timer, from the frames seen in it: one frame in, Roblox has already counted that frame)
		if seed and self.lastState == state then st.timer = seed - (self.stateSince or 0) - ((self.frameLog and self.frameLog[#self.frameLog] or 0) / 240) end
		st.onFloor = not Trajectory.airborne(state, hum.FloorMaterial, vel.Y)
		st.lodged = (self.hang or 0) >= LODGED_TIME
		st.jumping = Trajectory.jumpPending(state, vel.Y)
		st.offTime = st.onFloor and 0 or self.air
		if state == FREEFALL and self.lastState == FREEFALL then st.fallTime, st.fallY = self.stateSince, self.fallY end
		st.walkKept, st.turnKept, st.cameFrom = self.walkKept, self.turnKept, STATE_NAMES[self.cameFrom]
		st.airJumped = not st.onFloor and (self.jumped or hum:GetState() == JUMPING or (hum:GetState() == FREEFALL and vel.Y > 1))
		-- (the slope walked on, kept while the ray under the root misses: on a wedge's top edge only the footprint is on
		-- it, and a line started there left a "flat" floor with no upward speed, landing 2.5 studs short live. Off a
		-- slope Roblox holds the velocity for Sim.SLOPE_HOLD while still Running: a line started in it fell at once)
		local under = self:floorUnder(cf, st.ground)
		if state == JUMPING or state == FREEFALL or state == CLIMBING then
			self.slope = nil
		elseif under then
			self.slope = under
		end
		if st.onFloor then
			st.floorNormal = under or self.slope
		elseif (state == RUNNING or state == RUNNING_NP) and self.slope and (self.slope.X ~= 0 or self.slope.Z ~= 0) and self.air < Sim.SLOPE_HOLD then
			st.slopeHold, st.floorNormal = Sim.SLOPE_HOLD - self.air, self.slope
		end
	end
	local climbing = (paused and E.frame >= 1 and E.frame <= E.tl:count() and E.tl:get("State", E.frame, 1) == CLIMBING.Value) or (not paused and hum:GetState() == CLIMBING)
	if climbing then
		st.climb = self:trussAhead(cf, true)
		-- (a jump off goes away from where the body faces, live: turned 30 degrees it left 30 degrees off the face)
		local lf = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		if st.climb and lf.Magnitude > 1e-6 then st.climb.face = -lf.Unit end
	end
	-- (Roblox's AutoRotate turns the body toward the walk a step at a time (Sim.TURN_A): its turning speed now, and none
	-- in shift lock / first person, where the body faces the camera (rotation type CameraRelative))
	local ugs = Trajectory.userGameSettings()
	st.autoRotate = hum.AutoRotate and not (ugs and ugs.RotationType == Enum.RotationType.CameraRelative)
	if paused and E.frame >= 2 and E.frame <= E.tl:count() then
		local prev = ch:cframeAt(E.tl, E.frame - 1)
		local dt = tonumber(E.tl:get("FrameTime", E.frame, 1)) or 0
		local function yaw(c) return math.atan2(-c.LookVector.X, -c.LookVector.Z) end
		st.spin = dt > 1e-6 and (((yaw(cf) - yaw(prev)) + math.pi) % (2 * math.pi) - math.pi) / dt or 0
	elseif not paused then
		st.spin = hrp.AssemblyAngularVelocity.Y
	end
	local look = cf.LookVector
	st.pos, st.vel = cf.Position, vel
	st.cf = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z).Magnitude > 1e-6 and Vector3.new(look.X, 0, look.Z) or Vector3.new(0, 0, -1))
	return st
end

-- once a frame: the frame's physics steps (whole 1/240 s steps, the rest carried, as Roblox runs them: 165 FPS gives 1
-- and 2 in turn; the last 8 kept) and how long the humanoid has been in its state, in game time (the speed hack)
function Trajectory:noteFrame(dt, rate)
	if dt and dt > 0 then
		self.stepCarry = (self.stepCarry or 0) + dt * 240
		local k = math.floor(self.stepCarry + 1e-6)
		self.stepCarry = self.stepCarry - k
		local log = self.frameLog or {}
		log[#log + 1] = math.clamp(k, 0, 8)
		if #log > 8 then table.remove(log, 1) end
		self.frameLog = log
	end
	local s = self.E.char.hum:GetState()
	if s ~= self.lastState then
		self.cameFrom, self.lastState, self.stateSince = self.lastState, s, 0
		self.fallY = s == FREEFALL and self.E.char.hrp.Position.Y or nil -- (3.5: for the unstick rule, world/trajectory/contact)
	else
		self.stateSince = (self.stateSince or 0) + (dt or 0) * (rate or 1)
	end
	-- (3.5: hanging in the air, a lodge: Freefall and not falling, longer than the top of a jump takes)
	if s == FREEFALL and math.abs(self.E.char.hrp.AssemblyLinearVelocity.Y) < LODGED_SPEED then
		self.hang = (self.hang or 0) + (dt or 0) * (rate or 1)
	else
		self.hang = 0
	end
end

-- ------------------------------------------------------------------------------------------------ the TAS path
-- (Show TAS Path: the run's recorded root positions, start to finish, while testing and paused in Create)
local PATH_COLOR, PATH_JUMP = Color3.fromRGB(0, 170, 255), Color3.fromRGB(255, 220, 0)

-- a colour setting ("#RRGGBB"), its default when the value isn't a colour
local function colorOf(settings, key, default)
	local hex = tostring(settings:get(key) or "")
	if hex:sub(1, 1) == "#" then hex = hex:sub(2) end
	if not hex:match("^%x%x%x%x%x%x$") then return default end
	local ok, c = pcall(Color3.fromHex, hex)
	return (ok and c) or default
end
Trajectory.colorOf = colorOf
local PATH_TOLERANCE = 0.05 -- (studs: a point is left out when the line without it passes this close to it)
local PATH_BREAK = 20 -- (studs between two frames: a teleport or a respawn, the line is broken there)
local PATH_TICK = 1.5 -- (studs: the tick up from where a jump starts)
local JUMPING_VALUE = Enum.HumanoidStateType.Jumping.Value

-- one piece's points kept (Douglas-Peucker, without recursion)
local PATH_CHUNK = 256 -- (frames: a long stretch is thinned in pieces this long, so more frames only redo the last one)

-- (skipFirst: pos[a] is already in out, as the end of the piece before)
local function thin(pos, a, b, out, skipFirst)
	local keep = { [a] = true, [b] = true }
	local stack = { a, b }
	while #stack > 0 do
		local j = table.remove(stack)
		local i = table.remove(stack)
		if j > i + 1 then
			local p0, p1 = pos[i], pos[j]
			local d = p1 - p0
			local len2 = d:Dot(d)
			local far, at = -1, nil
			for k = i + 1, j - 1 do
				local v = pos[k] - p0
				local e
				if len2 < 1e-12 then e = v.Magnitude else
					local t = math.clamp(v:Dot(d) / len2, 0, 1)
					e = (v - d * t).Magnitude
				end
				if e > far then far, at = e, k end
			end
			if at and far > PATH_TOLERANCE then
				keep[at] = true
				stack[#stack + 1] = i; stack[#stack + 1] = at
				stack[#stack + 1] = at; stack[#stack + 1] = j
			end
		end
	end
	for k = skipFirst and a + 1 or a, b do if keep[k] then out[#out + 1] = pos[k] end end
end

-- the path is built frame by frame (Trajectory.pathAdd): a stretch between teleports is thinned in pieces of
-- PATH_CHUNK frames; only the last piece is open, the ones before are final, so more frames only thin the last piece
-- again (a pause on a 30,000-frame run read and thinned every frame: ~50 ms)
function Trajectory.newPath()
	return { pos = {}, states = {}, n = 0, closed = {}, jumps = {}, s = 1, c0 = 1, marks = {} }
end

-- (after each piece made final: where the builder was, so a cut can go back to it: Trajectory.pathCut)
local function mark(P)
	local marks = P.marks
	marks[#marks + 1] = { n = P.n, closed = #P.closed, jumps = #P.jumps, s = P.s, c0 = P.c0 }
end

-- back to frames 1 .. m (the frames after them were cut): the builder goes back to the last final piece before m
-- and adds the frames from there to m again from what it keeps (nothing is read from the run)
function Trajectory.pathCut(P, m)
	if m >= P.n then return end
	local marks = P.marks
	while #marks > 0 and marks[#marks].n > m do marks[#marks] = nil end
	local mk = marks[#marks]
	local from = mk and mk.n or 0
	local pos, states = P.pos, P.states
	local again, againS = table.move(pos, from + 1, m, 1, {}), table.move(states, from + 1, m, 1, {})
	for f = from + 1, P.n do pos[f], states[f] = nil, nil end
	if mk then
		P.n, P.s, P.c0 = mk.n, mk.s, mk.c0
		local closed, jumps = P.closed, P.jumps
		for i = #closed, mk.closed + 1, -1 do closed[i] = nil end
		for i = #jumps, mk.jumps + 1, -1 do jumps[i] = nil end
	else
		P.n, P.s, P.c0, P.closed, P.jumps = 0, 1, 1, {}, {}
	end
	for i = 1, m - from do Trajectory.pathAdd(P, again[i], againS[i]) end
end

-- frame n + 1's position and humanoid state value
function Trajectory.pathAdd(P, p, state)
	local f = P.n + 1
	local pos = P.pos
	pos[f], P.states[f] = p, state
	P.n = f
	if state == JUMPING_VALUE and (f == 1 or P.states[f - 1] ~= JUMPING_VALUE) then
		local jumps = P.jumps
		if #jumps > 0 then jumps[#jumps + 1] = false end
		jumps[#jumps + 1] = p
		jumps[#jumps + 1] = p + Vector3.new(0, PATH_TICK, 0)
	end
	if f > 1 and (p - pos[f - 1]).Magnitude > PATH_BREAK then
		-- (a teleport: the open piece is final, a new stretch starts here)
		if P.c0 == P.s and #P.closed > 0 then P.closed[#P.closed + 1] = false end
		thin(pos, P.c0, f - 1, P.closed, P.c0 > P.s)
		P.s, P.c0 = f, f
		mark(P)
	elseif f - P.c0 >= PATH_CHUNK then
		if P.c0 == P.s and #P.closed > 0 then P.closed[#P.closed + 1] = false end
		thin(pos, P.c0, f, P.closed, P.c0 > P.s)
		P.c0 = f
		mark(P)
	end
end

-- { points (false = a break), jumps (pairs of tick points, false between) }
function Trajectory.pathResult(P)
	local out = table.clone(P.closed)
	if P.n >= P.c0 and not (P.c0 > P.s and P.n == P.c0) then
		if P.c0 == P.s and #out > 0 then out[#out + 1] = false end
		thin(P.pos, P.c0, P.n, out, P.c0 > P.s)
	end
	return { points = out, jumps = table.clone(P.jumps) }
end

-- positions (every frame) and states (the humanoid state's value every frame) -> { points (false = a break), jumps
-- (pairs of tick points, false between) }
function Trajectory.pathPoints(pos, states)
	local P = Trajectory.newPath()
	for i = 1, #pos do Trajectory.pathAdd(P, pos[i], states and states[i]) end
	return Trajectory.pathResult(P)
end

-- the path while it is wanted, worked out again only when the run changes
function Trajectory:updatePath()
	local E = self.E
	local tl = E.tl
	-- (the mode first: in Idle and while recording this is all it costs)
	local want = (E.mode == 3 or (E.mode == 2 and E.paused)) and E.settings:on("showTasPath") and tl:count() >= 2
		and E.char:loaded()
	if not want then
		if self.pathShown then
			if self.draw then self.draw:hide("path"); self.draw:hide("pathJumps") end
			self.pathShown = false
		end
		return
	end
	local key = tostring(tl.version) .. "|" .. tostring(tl:count()) .. "|" .. tostring(E.settings:get("trajectoryThickness"))
		.. "|" .. tostring(E.settings:get("tasPathColor")) .. "|" .. tostring(E.settings:get("tasPathJumpColor"))
	if self.pathShown and key == self.pathKey then return end
	self.pathKey = key
	-- (the frames read before stay while only frames were added or cut: same timeline, Timeline:keptSince)
	local n = tl:count()
	local P = self.pathData
	local kept = P and P.tl == tl and tl:keptSince(P.version)
	if not kept then
		P = Trajectory.newPath()
		P.tl = tl
		self.pathData = P
	else
		Trajectory.pathCut(P, math.min(kept, n))
	end
	P.version = tl.version
	for f = P.n + 1, n do Trajectory.pathAdd(P, E.char:cframeAt(tl, f).Position, tl:get("State", f, 1)) end
	self.path = Trajectory.pathResult(P)
	self:paint()
	local th = E.settings:get("trajectoryThickness")
	self.draw:line("path", self.path.points, colorOf(E.settings, "tasPathColor", PATH_COLOR), th, false)
	self.draw:line("pathJumps", self.path.jumps, colorOf(E.settings, "tasPathJumpColor", PATH_JUMP), th, false)
	self.pathShown = true
end

function Trajectory:rests()
	local s = self.E.settings
	return not self.pathShown and not self.job and next(self.lines) == nil
		and not (s:on("showTrajectory") and s:has("showTrajectoryIn", "Idle"))
end

function Trajectory:onFrameEnd(dt)
	local mode = self.E.mode
	if self.pathShown or mode == 3 or (mode == 2 and self.E.paused) then self:updatePath() end
	local E = self.E
	if not self:wanted() then
		-- (off: no engine read at all; turned on mid-air, the coyote timer starts from 0)
		self.air, self.jumped = 0, false
		if self.lines.green or self.lines.red then self:clear() end
		return
	end
	local hum = E.char.hum
	-- (the frame rate as physics steps a frame, 1..8, smoothed: 165 FPS alternates 1 and 2)
	if dt and dt > 0 then
		local k = math.clamp(dt * 240, 1, 8)
		self.spf = self.spf and (self.spf * 0.9 + k * 0.1) or k
	end
	local rate = E.time and E.time.rate and E.time:rate() or 1
	self:noteFrame(dt, rate)
	self.clock = self.clock + (dt or 0) * rate -- (game time: anchored movers' speeds are measured on it)
	-- (3.5: the walk and the angle left to turn that Roblox took on the last frame it found a floor: off an edge they go on
	-- until it jumps or falls, see world/trajectory/sim. FloorMaterial now is the last frame's)
	if hum.FloorMaterial ~= Air then self.walkKept, self.turnKept = self.walkNow, self.turnNow end
	local md = hum.MoveDirection
	if md.Magnitude > 1e-6 then
		local lv = E.char.hrp.CFrame.LookVector
		local d = math.atan2(-md.X, -md.Z) - math.atan2(-lv.X, -lv.Z)
		self.walkNow = Vector3.new(md.X, 0, md.Z) * (self:stickScale() * hum.WalkSpeed)
		self.turnNow = (d + math.pi) % (2 * math.pi) - math.pi
	else
		self.walkNow, self.turnNow = Vector3.zero, 0
	end
	-- (time off the floor in game time: the speed hack slows it like Roblox's own timer; a jump since the floor)
	if hum.FloorMaterial == Air then
		self.air = self.air + (dt or 0) * rate
		if hum:GetState() == JUMPING then self.jumped = true end
	else
		self.air, self.jumped = 0, false
	end
	local paused = E.mode == 2 and E.paused
	local state = tostring(E.mode) .. tostring(paused)
	if state ~= self.state then self.state = state; self:clearSeen(); self.job = nil end
	-- (a line still being worked out: it goes on this frame, within the budget; nothing new starts meanwhile)
	if self.job then
		self:resume()
		if self.job and not paused then self:follow() end
		return
	end
	local move = hum.MoveDirection
	if move.Magnitude > 1e-6 then move = move * self:stickScale() end
	local held = self:jumpHeld()
	-- (shift lock / first person on or off: the body turns or not, a different line)
	local ugs = Trajectory.userGameSettings()
	local turnKey = tostring(hum.AutoRotate) .. tostring(ugs and ugs.RotationType)
		-- (the humanoid's own values: the Physics tab or a game changes them while paused or standing still)
		.. string.format("|%g|%g|%g|%g|%g", hum.WalkSpeed, hum.UseJumpPower and hum.JumpPower or -hum.JumpHeight, hum.HipHeight,
			hum.MaxSlopeAngle, workspace.Gravity)
	if paused then
		local key = turnKey .. "|" .. tostring(E.frame) .. "|" .. tostring(E.tl.version) .. "|" .. tostring(E.tl:count()) .. "|" .. tostring(move) .. "|"
			.. tostring(held) .. "|" .. tostring(E.settings:get("trajectoryTime"))
		if key == self.key then return end
		self.key = key
	else
		self.n = self.n + 1
		if self.n % EVERY ~= 0 and self.lines.green then return end
		-- (nothing changed since the last prediction: standing still costs nothing)
		local hrp = E.char.hrp
		local p, v = hrp.Position, hrp.AssemblyLinearVelocity
		-- (the body's facing too: on a truss a jump off goes away from it, and shift lock turns it with the camera alone)
		local lk = E.char.hrp.CFrame.LookVector
		local input = turnKey .. string.format("|%.2f,%.2f|", lk.X, lk.Z) .. tostring(move) .. "|" .. tostring(held) .. "|"
			.. tostring(hum:GetState()) .. "|" .. tostring(E.settings:get("trajectoryTime"))
		local key = string.format("%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|", p.X, p.Y, p.Z, v.X, v.Y, v.Z) .. input
		-- (moving parts near: the lines follow them even while the character stands still)
		if key == self.key and self.lines.green and #self.movers == 0 and not self.watching then return end
		local keep = self.key ~= nil and self:keeps(p, v, input)
		self.key = key
		if keep then self:follow() return end
		self.pending = { input = input, v = v, clock = self.clock, time = E.settings:get("trajectoryTime") }
	end
	if paused then self.pending = nil end
	local pending = self.pending
	local st = self:start(paused)
	local t0 = os.clock()
	-- (the lines are worked out as a job: within the budget each frame, over as many frames as a slow device needs,
	-- never cut short; live on a PC a 1 s line took ~4 ms and every one was cut at the 3 ms budget, a phone's far more)
	self.job = coroutine.create(function()
		local time = E.settings:get("trajectoryTime")
		self.movers = self:findMovers(paused, st.pos, 16 + 60 * time)
		-- (beat blocks near: the line changes as their beat goes on, so it keeps updating like near moving parts)
		self.beats = self.beats or Beats.new(E)
		local beats = self.beats:near(st.pos, 16 + 60 * time)
		if #beats > 0 then self.watching = true end
		local world = self:world(self.movers, beats)
		-- (a line that may be kept is worked out KEEP_TIME longer: shown, it is cut to Trajectory Time from now)
		local span = pending and time + KEEP_TIME or time
		local every = math.max(1 / 30, span / MAX_SEGMENTS)
		self.runs = self.runs + 1
		self.lastRun = os.clock()
		local opts = { time = span, every = every, slice = self, deadline = t0 + MAX_JOB }
		local green = Sim.run(st, { move = move, jump = held }, world, opts)
		local red = nil
		if not held and Sim.canJump(st) then red = Sim.run(st, { move = move, tap = true }, world, opts) end
		self:finish(green, red, paused, st.pos, pending)
	end)
	self:resume()
	-- (not ready this frame: the lines shown follow the character meanwhile)
	if self.job and not paused then self:follow() end
end

-- one frame's slice of the job
function Trajectory:resume()
	local job = self.job
	self.sliceEnd = os.clock() + (self.budget or BUDGET)
	local ok, err = coroutine.resume(job)
	if not ok then
		self.job = nil
		self.E.errs:report("trajectory", err)
	elseif coroutine.status(job) == "dead" then
		self.job = nil
	end
end

-- a line from `from` on: a line worked out over several frames started where the character was then, so the part
-- already behind it is left out (when the character is on it; else it is joined to it)
local function trimLine(line, from)
	if not (line and from and #line > 1) then return line end
	local best, at = math.huge, 1
	for i = 1, math.max(2, math.floor(#line / 2)) do
		local d = (line[i] - from).Magnitude
		if d < best then best, at = d, i end
	end
	if best > TRIM_NEAR then
		local out = { from }
		for i = 1, #line do out[#out + 1] = line[i] end
		return out
	end
	-- (from the point nearest the character, along the segment it is on)
	local out = { from }
	local nxt = at + 1
	if at > 1 and nxt <= #line then
		local seg = line[nxt] - line[at]
		if seg:Dot(from - line[at]) < 0 then nxt = at end
	end
	for i = nxt, #line do out[#out + 1] = line[i] end
	if #out == 1 then out[2] = line[#line] end
	return out
end

-- where the lines start now (nil while paused: the frame shown)
function Trajectory:from(paused)
	if paused then return nil end
	local E = self.E
	-- (Smooth Slow Motion draws the character a little behind its real place: the lines start at the picture)
	local pic = E.time and E.time.picture and E.time:picture()
	return pic and pic.Position or E.char.hrp.Position
end

-- the jump line moved to start at `from`: it is a jump from now, and a line worked out over several frames (or a
-- phone's 20 a second) began where the character was then (live: up to 0.8 studs behind on a PC, 1.07 on a phone)
local function shiftLine(line, at, from)
	if not (line and at and from and #line > 1) then return line end
	local d = from - at
	if d.Magnitude < 1e-4 then return line end
	local out = table.create(#line)
	for i = 1, #line do out[i] = line[i] + d end
	return out
end

-- the line up to game time `upTo` from its start (points.t from Sim.run; nil: all of it)
local function cutLine(line, upTo)
	local ts = line and line.t
	if not (ts and upTo) or (ts[#line] or 0) <= upTo + 1e-9 then return line end
	local out = { line[1] }
	for i = 2, #line do
		local t = ts[i]
		if t > upTo + 1e-9 then
			local t0 = ts[i - 1]
			if upTo - t0 > 1e-6 then out[#out + 1] = line[i - 1]:Lerp(line[i], (upTo - t0) / (t - t0)) end
			break
		end
		out[#out + 1] = line[i]
	end
	return out
end

-- the lines to draw from the raw ones (the walking line stays where the world puts it, cut at the character; a kept
-- line is cut to Trajectory Time from now)
function Trajectory:shown(from)
	local raw = self.raw
	local age = raw.clock and math.max(0, self.clock - raw.clock) or 0
	local green = cutLine(raw.green, raw.time and raw.time + age)
	local red = cutLine(raw.red, raw.time)
	return { green = trimLine(green, from), red = shiftLine(red, raw.at, from) }
end

-- is the line drawn still the one a new job would give (the same input, the same velocity, the character on it, young)
function Trajectory:keeps(p, v, input)
	local raw = self.raw
	if not (raw and raw.input == input and raw.v and raw.green and #self.movers == 0 and not self.watching) then return false end
	if self.clock - raw.clock > KEEP_TIME or (v - raw.v).Magnitude > KEEP_SPEED then return false end
	local g = raw.green
	for i = 1, #g - 1 do
		local a = g[i]
		local ab = g[i + 1] - a
		local l2 = ab:Dot(ab)
		local t = l2 > 0 and math.clamp((p - a):Dot(ab) / l2, 0, 1) or 0
		if (a + ab * t - p).Magnitude < KEEP_NEAR then return true end
	end
	return false
end

-- a finished job's lines (at = where the character was when the job began; meta = its input, velocity and game time)
function Trajectory:finish(green, red, paused, at, meta)
	self.raw = { green = green, red = red, at = at }
	if meta then self.raw.input, self.raw.v, self.raw.clock, self.raw.time = meta.input, meta.v, meta.clock, meta.time end
	self.lines = self:shown(self:from(paused))
	self:paint()
end

-- every frame until the next lines are ready: the ones shown keep starting at the character
function Trajectory:follow()
	local raw = self.raw
	local from = self:from(false)
	if not (raw and raw.green and from) then return end
	self.lines = self:shown(from)
	self:paint()
end

-- (the lines get their own ScreenGui next to TASpectrum's interface: the interface's own is switched off in Classic and
-- while hidden, and a disabled ScreenGui draws no adornment)
function Trajectory:paint()
	local E = self.E
	local root = E.ui and E.ui.root and E.ui.root.gui
	local place = root and root.Parent
	if not place then return end
	if not (self.gui and self.gui.Parent) then
		local g = Instance.new("ScreenGui")
		g.Name = "TASpectrumTrajectory"
		g.ResetOnSpawn = false
		g.Enabled = true
		g.Parent = place
		self.gui = g
		if self.draw then self.draw:destroy() end
		self.draw = nil
	end
	-- (a phone draws boxes: its renderer showed no line adornments)
	self.draw = self.draw or Draw.new(self.gui, { boxes = self.touchOnly })
	local th = E.settings:get("trajectoryThickness")
	self.draw:line("green", self.lines.green or {}, colorOf(E.settings, "trajectoryColor", GREEN), th, false)
	self.draw:line("red", self.lines.red or {}, colorOf(E.settings, "trajectoryJumpColor", RED), th, false)
end

return Trajectory
