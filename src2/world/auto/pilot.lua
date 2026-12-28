-- ================================================================================================
--  PATHFINDER: PILOT  (TASpectrum world, 3.24, docs/superpowers/specs/2026-12-14-auto-complete-design.md): what
--  world/auto/drive decides, done for real: W / A / S / D / Space pressed and released with the executor's keypress /
--  keyrelease (only on a change; nothing is pressed while another window is in front: setAway), shift lock switched with a
--  LeftShift tap (Roblox's own shift lock key), the camera turned about the character's head the way a hand turns a
--  mouse (3.44: CamPlan.turn's strokes, the turn the planner's sim checked the moves with), and the keys the user presses watched so following can hand
--  control back. On a phone (ui/touch's Touch.wanted, or no keypress at all) the keys become Humanoid:Move along the
--  camera and Humanoid.Jump, written every frame after the game's own touch controls (they write them every frame too);
--  3.5: its camera is held against Roblox's touch camera (holdCamera) and shift lock goes through the camera script.
-- ================================================================================================
local Env = import("platform/env")
local Sim = import("world/trajectory/sim")
local Touch = import("ui/touch")
local CamPlan = import("world/auto/camplan")

local Pilot = {}
Pilot.__index = Pilot
Pilot.TURN_RATE = Sim.SCRIPT_TURN -- (radians a second: 3.42's flat rate, kept for older callers; 3.44 turns with CamPlan.turn)
Pilot.PITCH_MOST = math.rad(79) -- (Roblox's own camera stops at 80 degrees up or down)
Pilot.TAP = 0.1 -- (seconds LeftShift is held for a shift lock switch)
Pilot.RETRY = 0.5 -- (seconds before another LeftShift tap when shift lock didn't change)
Pilot.OWN = 0.5 -- (seconds a key the pilot pressed or released still counts as its own when Roblox reports it)
Pilot.VK = { W = 0x57, A = 0x41, S = 0x53, D = 0x44, Space = 0x20, LeftShift = 0xA0 }
local KEYS = { { "W", "w" }, { "A", "a" }, { "S", "s" }, { "D", "d" }, { "Space", "space" } }

-- whether keys go through Humanoid:Move / Jump (a touch device, or an executor without keypress)
function Pilot.isPhone()
	return Touch.wanted(Env.svc("UserInputService")) or Env.keypress == nil
end

function Pilot.new(E)
	return setmetatable({ E = E, held = {}, recent = {}, tapT = nil, pendT = nil, phone = Pilot.isPhone(),
		away = false, frames = 0, sentAt = {}, lag = nil }, Pilot)
end

-- (3.43) frames between a key the pilot presses and Roblox seeing it (UserInputService.InputBegan), measured on the pilot's
-- own presses while following, smoothed; 0 until measured, and on a phone (Humanoid:Move is written in the frame)
Pilot.LAG_KEEP = 0.7 -- (how much of the last value a new measurement keeps)
function Pilot:inputLag()
	if self.phone or self.away then return 0 end
	return self.lag or 0
end

-- (phone, or another window in front) the held keys as a move along the camera and a jump
function Pilot:moveHeld()
	local hum = self.E.char and self.E.char.hum
	if not hum then return end
	local h = self.held
	local x = (h.D and 1 or 0) - (h.A and 1 or 0)
	local z = (h.S and 1 or 0) - (h.W and 1 or 0)
	local v = Vector3.new(x, 0, z)
	pcall(function()
		hum:Move(v.Magnitude > 0 and v.Unit or Vector3.zero, true)
		hum.Jump = h.Space == true
	end)
end

-- whether the Roblox window is in front, whatever Window Guarding says (that setting is for replays; the pilot's
-- keys would go to another program); true when the executor can't tell
function Pilot.windowActive()
	if not Env.isactive then return true end
	local ok, a = pcall(Env.isactive)
	return not ok or a ~= false
end

local function active() return Pilot.windowActive() end
local function wrapAngle(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- (3.5) with another window in front no key reaches Roblox: the character is moved as on a phone, shift lock switched
-- through the game's camera script and the keys only recorded. Back in front it stays so until no key is down (real
-- presses take a frame or two to arrive: a change over in the middle of a jump would leave a gap)
function Pilot:canAway() return self.phone or (self.E.cs ~= nil and self.E.cs:canShiftlock()) end

function Pilot:setAway(on)
	if on == self.away then return end
	if on then
		self:setRight(false)
		if self.tapT then self:send("LeftShift", false); self.held.LeftShift, self.tapT = nil, nil end
		for name in pairs(self.held) do self:send(name, false) end
		self.sentAt = {}
	end
	self.away = on
	if on then for name in pairs(self.held) do self.E.inputs:own(name, true) end end
end

function Pilot:send(name, down)
	if self.away then self.E.inputs:own(name, down) return end
	self.recent[name] = os.clock()
	if down then self.sentAt[name] = self.frames end
	if self.phone then return end -- (moveHeld and phoneLock do it)
	local f = down and Env.keypress or Env.keyrelease
	if f then pcall(f, Pilot.VK[name]) end
end

-- (3.5, a phone: Roblox's own shift lock, or where its camera script has none to switch, the character turned with the
-- camera all the same)
function Pilot:phoneLock(on)
	local cs = self.E.cs
	if not cs then return end
	if cs:canShiftlock() then pcall(cs.shiftlockSwitch, cs) else pcall(cs.setOwnLock, cs, on) end
end

function Pilot:shiftLocked()
	local cs = self.E.cs
	if not cs then return false end
	local ok, on = pcall(cs.isShiftlocked, cs)
	return ok and on == true
end

-- (3.5: in first person the body faces the camera too: as good as shift lock, and nothing to switch)
function Pilot:firstPerson()
	local cs = self.E.cs
	if not cs then return false end
	local ok, on = pcall(cs.isFirstPerson, cs)
	return ok and on == true
end

-- the keys and shift lock a drive command wants (dt: this frame's length, for the LeftShift tap)
function Pilot:apply(c, dt)
	self.frames = self.frames + 1
	local on = active(self)
	if not self.phone then
		if not on and self:canAway() then self:setAway(true) elseif on and next(self.held) == nil then self:setAway(false) end
	end
	on = on or self.away or self.phone -- (a phone's go to no window: whatever the executor says is in front)
	for _, k in ipairs(KEYS) do
		local name, want = k[1], c[k[2]] == true
		if want ~= (self.held[name] == true) then
			if want then
				if on then self:send(name, true); self.held[name] = true end
			else
				self:send(name, false); self.held[name] = nil
			end
		end
	end
	if self.phone or self.away then self:moveHeld() end
	-- (shift lock: a LeftShift tap when the state differs from the one wanted. 3.32: after a tap nothing taps again until
	-- the state changed or RETRY s passed, whatever the route wants meanwhile: a second tap before the first one shows
	-- (live: 2 frames) switches it straight back)
	if self.tapT then
		self.tapT = self.tapT + dt
		if self.tapT >= Pilot.TAP - 1e-9 then self:send("LeftShift", false); self.held.LeftShift, self.tapT = nil, nil end
	end
	local now = self:shiftLocked()
	if self.pendT then
		self.pendT = self.pendT + dt
		if now ~= self.pendFrom or self.pendT >= Pilot.RETRY - 1e-9 then self.pendT = nil end
	end
	if (c.shiftLock == true) ~= now and not self.pendT and not self.tapT and on and not self:firstPerson() then
		self:send("LeftShift", true)
		if self.phone then self:phoneLock(c.shiftLock == true) elseif self.away then pcall(self.E.cs.shiftlockSwitch, self.E.cs) end
		self.held.LeftShift, self.tapT, self.pendT, self.pendFrom = true, 0, 0, now
	end
end

-- (3.5, a phone) Roblox's touch camera ("Follow") turns the camera by itself while the character walks, every frame back to
-- the way from where it last put it to the character: the pilot's turns were undone and the keys, which go along the
-- camera, led the wrong way. The camera goes back to where the pilot left it before anything is worked out from it.
function Pilot:holdCamera(pivot)
	local cam, yaw = workspace.CurrentCamera, self.heldYaw
	if not (self.phone and yaw and cam) then return end
	local l = cam.CFrame.LookVector
	local flat = Vector3.new(l.X, 0, l.Z)
	if flat.Magnitude < 1e-6 then return end
	local ang = wrapAngle(yaw - CamPlan.yawOf(flat))
	if math.abs(ang) < 1e-6 then return end
	local p = pivot or cam.Focus.Position
	local turn = CFrame.new(p) * CFrame.Angles(0, ang, 0) * CFrame.new(-p)
	cam.CFrame, cam.Focus = turn * cam.CFrame, turn * cam.Focus
end
-- (paused, rewound or done: the camera is the player's or the shown frame's)
function Pilot:letCamera() self.heldYaw = nil end

-- lets go of every key the pilot holds (safe to call again)
function Pilot:releaseAll()
	self:letCamera()
	self:setRight(false)
	for name in pairs(self.held) do self:send(name, false) end
	self.held, self.tapT = {}, nil -- (pendT stays: a tap sent may still be on its way)
	if self.phone or self.away then self:moveHeld() end
end

-- turns the camera about pivot (the character's head) towards the flat direction look (3.44: with CamPlan.turn, a stroke
-- shaped like a hand on a mouse, the turn the planner's sim checked, from the camera's real yaw and the stroke state kept
-- here; snap: all the way at once, 3.35's wallhop flick and the plans that already move the camera smoothly; exact:
-- lined up to within CamPlan.DONE; seed: a move's script starts, the stroke state starts again with the sim's seed); the
-- distance and roll are kept, the pitch goes a little up and down with the turns and comes back (3.5: CamPlan.arc). The right
-- mouse button is held while a stroke turns (a camera drag, as a player's; in shift lock the mouse alone turns it)
function Pilot:turn(look, dt, pivot, snap, exact, seed)
	local cam = workspace.CurrentCamera
	if not (cam and look) then return end
	local want = Vector3.new(look.X, 0, look.Z)
	local cur = cam.CFrame.LookVector
	cur = Vector3.new(cur.X, 0, cur.Z)
	if want.Magnitude < 1e-6 or cur.Magnitude < 1e-6 then return end
	local curYaw, wantYaw = CamPlan.yawOf(cur), CamPlan.yawOf(want)
	local st = self.aim
	-- (the stroke carries on only while the camera is where the pilot left it: a user's turn or a rewind starts again)
	if seed or not st or not self.lastYaw or math.abs(wrapAngle(curYaw - self.lastYaw)) > 1e-3 then
		st = CamPlan.newTurn(curYaw, seed or (st and st.seed))
	end
	st.yaw = curYaw
	local yaw
	if snap then
		yaw, st.turning, st.hold = wantYaw, false, 0
		st.yaw = yaw
	else
		yaw = CamPlan.turn(st, wantYaw, dt or 1 / 60, exact)
	end
	self.aim, self.lastYaw, self.heldYaw = st, yaw, yaw
	self:setRight(st.turning == true and not self.phone and not self:shiftLocked())
	local ang = wrapAngle(yaw - curYaw)
	-- (no further up or down than the camera goes)
	local pitch = math.asin(math.clamp(cam.CFrame.LookVector.Y, -1, 1))
	local arc = CamPlan.arc(self.arc or 0, ang)
	local up = math.clamp(pitch + arc - (self.arc or 0), math.min(pitch, -Pilot.PITCH_MOST), math.max(pitch, Pilot.PITCH_MOST)) - pitch
	self.arc = (self.arc or 0) + up
	if math.abs(ang) < 1e-9 and math.abs(up) < 1e-9 then return end
	local p = pivot or cam.Focus.Position
	local at = CFrame.new(-p) * cam.CFrame
	if math.abs(up) >= 1e-9 then at = CFrame.fromAxisAngle(cam.CFrame.RightVector, up) * at end
	local turn = CFrame.new(p) * CFrame.Angles(0, ang, 0)
	-- (3.5: its focus with it: in shift lock Roblox turns the body toward the focus, not along the look. With the camera pulled
	-- in to 0.2 studs beside a wall a turn of 8 degrees a frame without it left the body 163 degrees off, live)
	local focus = CFrame.new(-p) * cam.Focus
	if math.abs(up) >= 1e-9 then focus = CFrame.fromAxisAngle(cam.CFrame.RightVector, up) * focus end
	cam.CFrame = turn * at
	cam.Focus = turn * focus
end

-- (3.44) the right mouse button held while the camera turns, as a player drags the camera
function Pilot:setRight(on)
	if on and self.E.inputs and self.E.inputs.fake then return end -- (3.5: the fake mouse holds it all the time)
	if on and not self.rmb and active() then
		self.rmb = true
		if Env.mouse2press then pcall(Env.mouse2press) end
	elseif not on and self.rmb then
		self.rmb = false
		if Env.mouse2release then pcall(Env.mouse2release) end
	end
end

-- calls onUserKey(keyCode) for a keyboard key the user pressed (not one the pilot holds or just sent, not while
-- typing); returns a function that stops watching
function Pilot:watch(onUserKey)
	local uis = Env.svc("UserInputService")
	if not uis then return function() end end
	local conn = uis.InputBegan:Connect(function(inp)
		if inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
		local name = inp.KeyCode.Name
		local sent = self.sentAt[name]
		if sent then
			-- (3.43: one of the pilot's own presses arriving: how many frames it took)
			self.sentAt[name] = nil
			local n = math.max(0, self.frames - sent)
			self.lag = self.lag and (self.lag * Pilot.LAG_KEEP + n * (1 - Pilot.LAG_KEEP)) or n
		end
		if (self.held[name] and not self.away) or (self.recent[name] and os.clock() - self.recent[name] < Pilot.OWN) then return end
		if self.E.typing and self.E.typing:active(inp) then return end
		-- (3.42: the menu key opens the menu, the run goes on)
		local controls = self.E.controls
		if controls and controls.matches then
			local ok, menu = pcall(function() return controls:matches(inp, "menu") end)
			if ok and menu then return end
		end
		onUserKey(inp.KeyCode)
	end)
	return function() conn:Disconnect() end
end

return Pilot
