-- ================================================================================================
--  AUTO COMPLETE: PILOT  (TASpectrum world, 3.24, docs/superpowers/specs/2026-12-14-auto-complete-design.md): what
--  world/auto/drive decides, done for real: W / A / S / D / Space pressed and released with the executor's keypress /
--  keyrelease (only on a change; nothing is pressed while the Roblox window isn't active), shift lock switched with a
--  LeftShift tap (Roblox's own shift lock key), the camera turned about the character's head at most TURN_RATE a second
--  (the rate the planner's sim checked the moves with), and the keys the user presses watched so following can hand
--  control back. On a phone (ui/touch's Touch.wanted, or no keypress at all) the keys become Humanoid:Move along the
--  camera and Humanoid.Jump, written every frame after the game's own touch controls (they write them every frame too).
-- ================================================================================================
local Env = import("platform/env")
local Sim = import("world/trajectory/sim")
local Touch = import("ui/touch")

local Pilot = {}
Pilot.__index = Pilot
Pilot.TURN_RATE = Sim.SCRIPT_TURN -- (radians a second)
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
	return setmetatable({ E = E, held = {}, recent = {}, tapT = nil, pendT = nil, phone = Pilot.isPhone() },
		Pilot)
end

-- (phone) the held keys as a move along the camera and a jump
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

function Pilot:send(name, down)
	self.recent[name] = os.clock()
	if self.phone and name ~= "LeftShift" then return end -- (moveHeld does it)
	local f = down and Env.keypress or Env.keyrelease
	if f then pcall(f, Pilot.VK[name]) end
end

function Pilot:shiftLocked()
	local cs = self.E.cs
	if not cs then return false end
	local ok, on = pcall(cs.isShiftlocked, cs)
	return ok and on == true
end

-- the keys and shift lock a drive command wants (dt: this frame's length, for the LeftShift tap)
function Pilot:apply(c, dt)
	local on = active(self)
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
	if self.phone then self:moveHeld() end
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
	if (c.shiftLock == true) ~= now and not self.pendT and not self.tapT and on then
		self:send("LeftShift", true)
		self.held.LeftShift, self.tapT, self.pendT, self.pendFrom = true, 0, 0, now
	end
end

-- lets go of every key the pilot holds (safe to call again)
function Pilot:releaseAll()
	for name in pairs(self.held) do self:send(name, false) end
	self.held, self.tapT = {}, nil -- (pendT stays: a tap sent may still be on its way)
	if self.phone then self:moveHeld() end
end

-- turns the camera about pivot (the character's head) towards the flat direction look, at most TURN_RATE * dt (snap:
-- all the way, 3.35's wallhop flick); the pitch, distance and roll are kept
function Pilot:turn(look, dt, pivot, snap)
	local cam = workspace.CurrentCamera
	if not (cam and look) then return end
	local want = Vector3.new(look.X, 0, look.Z)
	local cur = cam.CFrame.LookVector
	cur = Vector3.new(cur.X, 0, cur.Z)
	if want.Magnitude < 1e-6 or cur.Magnitude < 1e-6 then return end
	want, cur = want.Unit, cur.Unit
	local ang = math.atan2(cur:Cross(want).Y, cur:Dot(want))
	local cap = snap and math.huge or Pilot.TURN_RATE * dt
	if math.abs(ang) > cap then ang = ang > 0 and cap or -cap end
	if math.abs(ang) < 1e-9 then return end
	local p = pivot or cam.Focus.Position
	cam.CFrame = CFrame.new(p) * CFrame.Angles(0, ang, 0) * CFrame.new(-p) * cam.CFrame
end

-- calls onUserKey(keyCode) for a keyboard key the user pressed (not one the pilot holds or just sent, not while
-- typing); returns a function that stops watching
function Pilot:watch(onUserKey)
	local uis = Env.svc("UserInputService")
	if not uis then return function() end end
	local conn = uis.InputBegan:Connect(function(inp)
		if inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
		local name = inp.KeyCode.Name
		if self.held[name] or (self.recent[name] and os.clock() - self.recent[name] < Pilot.OWN) then return end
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
