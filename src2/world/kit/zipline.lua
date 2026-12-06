-- ================================================================================================
--  OLD KIT ZIPLINES  (TASpectrum world plugin, order 62, always on: it only starts or ends the game's own ride): the ziplines of the older
--  EToH kit (a Part "Zipline" with a ClientObjectScript module, a PrismaticConstraint "PC" and a "Start"
--  attachment, in ClientParts). Touching one runs the game's own ride: a slider part on a copy of PC, a handle
--  welded 2.6 studs above the root, PlatformStand on until the slider reaches the end or you jump (read live,
--  2026-12-06). The ride lives in the game's script, so going back in Create could lose it: unpausing on a
--  frame in the middle of a ride that had already ended dropped the character. A frame "rides" a zipline when
--  its state is PlatformStanding and the handle point is on the zipline's line; then:
--   * unpausing there with no ride going: the game's Touched handler starts one, and the slider is put where
--     the frame had it (under the handle, at the frame's speed along the line)
--   * unpausing there with the ride going: the slider is put there too
--   * paused on a frame that doesn't ride that zipline, or Test starting: a ride going is ended the game's way
--     (its jump listener sets the ride's "jumped" flag; a zipline you can't jump off has none: its slider goes
--     to the end, where the game ends the ride itself)
-- ================================================================================================
local Env = import("platform/env")

local Zipline = { name = "zipline", order = 62 }
Zipline.__index = Zipline

local HANDLE = Vector3.new(0, 2.6, 0) -- (the game's handle: HumanoidRootPart.CFrame * CFrame.new(0, 2.6, 0))
local NEAR = 1.5 -- (studs from the line; live the handle stayed within 0.1 of the slider)
local RESCAN = 2 -- (seconds between looks for the ziplines)

function Zipline.new(E)
	return setmetatable({ E = E, list = nil, scanned = -math.huge, uis = Env.svc("UserInputService") }, Zipline)
end

local function isZipline(p)
	if not (p:IsA("BasePart") and p.Name == "Zipline") then return false end
	local pc = p:FindFirstChild("PC")
	return p:FindFirstChild("ClientObjectScript") ~= nil and pc ~= nil and pc:IsA("PrismaticConstraint")
		and pc.Attachment0 ~= nil
end

function Zipline:ziplines()
	local now = os.clock()
	if self.list and now - self.scanned < RESCAN then return self.list end
	local list = {}
	local cp = workspace:FindFirstChild("ClientParts")
	if cp then
		for _, d in ipairs(cp:GetDescendants()) do
			if isZipline(d) then list[#list + 1] = d end
		end
	end
	self.list, self.scanned = list, now
	return list
end

-- the ride going on zipline z: its copy of PC (the original is the first child named PC) and the slider
local function liveRide(z)
	local orig = z:FindFirstChild("PC")
	for _, c in ipairs(z:GetChildren()) do
		if c ~= orig and c:IsA("PrismaticConstraint") then
			local a1 = c.Attachment1
			local slider = a1 and a1.Parent
			if slider and slider:IsA("BasePart") then return c, slider end
		end
	end
	return nil
end
Zipline.liveRide = liveRide

-- where along zipline z the handle point h is: (distance from Start along the line, the point on the line
-- through the zipline part), or nil when h isn't on it
local function along(z, h)
	local pc = z:FindFirstChild("PC")
	local a0 = pc and pc.Attachment0
	if not a0 then return nil end
	local ax = a0.WorldAxis
	local s = (h - a0.WorldPosition):Dot(ax)
	local onLine = z.Position + ax * (h - z.Position):Dot(ax)
	if (h - onLine).Magnitude > NEAR then return nil end
	-- (the game ends a ride 1 stud before the end)
	if s < pc.LowerLimit - NEAR or s > pc.UpperLimit - 1 then return nil end
	return s, onLine
end
Zipline.along = along

-- the zipline frame i rides and the slider's place on it, or nil
function Zipline:ridingAt(tl, i)
	if i < 1 or i > tl:count() then return nil end
	if tl:get("State", i, 1) ~= Enum.HumanoidStateType.PlatformStanding.Value then return nil end
	local h = self.E.char:cframeAt(tl, i) * HANDLE
	for _, z in ipairs(self:ziplines()) do
		local s, onLine = along(z, h)
		if s then return z, onLine end
	end
	return nil
end

-- ends the ride going on zipline z the game's way (the ride's own script cleans up at its next wait)
function Zipline:endRide(z)
	local pc, slider = liveRide(z)
	if not pc then return end
	local done = false
	local get = Env.getconnections
	local script = z:FindFirstChild("ClientObjectScript")
	if get and script then
		local src = script:GetFullName()
		local ok, conns = pcall(get, self.uis.JumpRequest)
		if ok and type(conns) == "table" then
			for _, c in ipairs(conns) do
				local f = c.Function
				-- (each ride connects one listener that sets its "jumped" flag and is never disconnected: calling
				-- them all only sets flags of rides that are over already)
				if f and debug.info(f, "s") == src then pcall(f); done = true end
			end
		end
	end
	if not done and slider then
		local a0 = pc.Attachment0
		if a0 then
			slider.CFrame = CFrame.new(z.Position + a0.WorldAxis * pc.UpperLimit) * z.CFrame.Rotation
			slider.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

function Zipline:endAll(except)
	for _, z in ipairs(self:ziplines()) do
		if z ~= except and liveRide(z) then self:endRide(z) end
	end
end

-- the slider of the ride on z put where frame n had it
local function place(slider, z, onLine, lin)
	local pc = z:FindFirstChild("PC")
	local ax = pc.Attachment0.WorldAxis
	slider.CFrame = CFrame.new(onLine) * z.CFrame.Rotation
	slider.AssemblyLinearVelocity = ax * lin:Dot(ax)
	slider.AssemblyAngularVelocity = Vector3.zero
end

-- starts a ride on z with the game's Touched handler (true when it started)
function Zipline:startRide(z)
	local get = Env.getconnections
	local hrp = self.E.char.hrp
	if not (get and hrp) then return false end
	local ok, conns = pcall(get, z.Touched)
	if not ok or type(conns) ~= "table" then return false end
	for _, c in ipairs(conns) do
		local f = c.Function
		-- (on its own thread: a game function touching instances from ours takes CoreGui access away; it runs
		-- up to its first wait, so the ride's parts exist when task.spawn returns)
		if f then task.spawn(pcall, f, hrp) end
	end
	return liveRide(z) ~= nil
end

-- ------------------------------------------------------------------------------------------------ hooks
function Zipline:onShowFrame(tl, i)
	local z = self:ridingAt(tl, i)
	self:endAll(z)
end

function Zipline:onBeginRecording(tl, n)
	local z, onLine = self:ridingAt(tl, n)
	if not z then return end
	if not liveRide(z) and not self:startRide(z) then return end
	local _, slider = liveRide(z)
	if slider then place(slider, z, onLine, self.E.char:linAt(tl, n)) end
end

function Zipline:onPlaybackBegin()
	self:endAll(nil)
end

return Zipline
