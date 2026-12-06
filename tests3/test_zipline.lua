-- ================================================================================================
-- TASpectrum: the older EToH kit's ziplines (world/kit/zipline.lua).
-- Found live (a tower on "EToH Kit v19.4", 2026-12-06): the ride is the game's script (a slider on a copy of the
-- zipline's PrismaticConstraint, a handle welded above the root, PlatformStand until the end or a jump). Going back
-- in Create to a frame in the middle of a ride that had already ended and unpausing dropped the character: nothing
-- started the ride again. Now: unpausing on a riding frame starts the game's ride with the slider where the frame
-- had it; showing a frame off the zipline (or starting Test) ends a ride going, the game's way.
-- ================================================================================================
local UIS = M.services.UserInputService
local cp = Instance.new("Folder"); cp.Name = "ClientParts"; cp.Parent = workspace
local z = Instance.new("Part"); z.Name = "Zipline"; z.Anchored = true; z.CanCollide = false
z.Size = Vector3.new(1.5, 1, 2); z.CFrame = CFrame.new(23, 14.5, 38)
local script = Instance.new("ModuleScript"); script.Name = "ClientObjectScript"; script.Parent = z
local start = Instance.new("Attachment"); start.Name = "Start"; start.CFrame = CFrame.Angles(0, math.pi, 0); start.Parent = z
local pc = Instance.new("PrismaticConstraint"); pc.Name = "PC"; pc.Attachment0 = start; pc.Parent = z
pc.LowerLimit, pc.UpperLimit = 0, 15
z.Parent = cp
local AX = Vector3.new(-1, 0, 0)

-- the game's ride (the zipline's ClientObjectScript, shortened; its functions report its path, as in Roblox)
local rideLog = {}
local GAME = [[
local z, UIS, rideLog = ...
local busy = false
return function(a1)
	local char = a1.Parent
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or busy then return end
	busy = true
	local jumped = false
	UIS.JumpRequest:Connect(function() jumped = true end)
	hum.PlatformStand = true
	local v1 = z.PC:Clone(); v1.Parent = z
	local slider = Instance.new("Part"); slider.Size = Vector3.new(1, 1, 1); slider.CFrame = z.CFrame
	local att = Instance.new("Attachment"); att.Parent = slider; v1.Attachment1 = att
	local handle = Instance.new("Part"); handle.CFrame = char.HumanoidRootPart.CFrame * CFrame.new(0, 2.6, 0)
	local weld = Instance.new("WeldConstraint"); weld.Part0 = char.HumanoidRootPart; weld.Part1 = handle; weld.Parent = handle
	handle.Parent = z.Parent; slider.Parent = z.Parent
	rideLog[#rideLog + 1] = "start"
	repeat task.wait() until jumped or (slider.Position - z.Position).Magnitude >= z.PC.UpperLimit - 1
	v1:Destroy(); weld:Destroy(); handle:Destroy(); slider:Destroy()
	hum.PlatformStand = false
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	busy = false
	rideLog[#rideLog + 1] = jumped and "end jump" or "end"
end
]]
local handler = loadstring(GAME, "=" .. script:GetFullName())(z, UIS, rideLog)
z.Touched:Connect(handler)

check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local tl = E.tl
local hrp, hum = E.char.hrp, E.char.hum
local ZL = __T3("world/kit/zipline")
local PS = Enum.HumanoidStateType.PlatformStanding

local function sliderOf() local _, s = ZL.liveRide(z) return s end
local function live() return ZL.liveRide(z) ~= nil end
local function count(word) local n = 0 for _, w in ipairs(rideLog) do if w == word then n = n + 1 end end return n end

-- a run: 10 frames standing away from the zipline, the touch, the ride (the character hangs under the slider,
-- which moves 0.4 studs a frame), the end of the ride, 10 more frames
local rideStart, rideEnd
local function hang(slider)
	hrp.CFrame = CFrame.new(slider.Position - Vector3.new(0, 2.6, 0))
	hrp.AssemblyLinearVelocity = AX * 24
	hum:ChangeState(PS)
end
E.modes:request("create"); M.steps(2)
hrp.CFrame = CFrame.new(40, 4, 38)
E.modes:request("unpause")
M.steps(10)
task.spawn(handler, hrp)
check(live(), "the game's ride started on the touch")
rideStart = tl:count() + 1
guard = 0
while live() and guard < 100 do
	local s = sliderOf()
	s.CFrame = s.CFrame + AX * 0.4
	hang(s)
	M.step(1 / 60)
	guard = guard + 1
end
rideEnd = tl:count()
check(not live() and count("end") == 1, "the ride ended at the end of the zipline (" .. guard .. " frames)")
hrp.CFrame = CFrame.new(5, 4, 38); hrp.AssemblyLinearVelocity = Vector3.zero
M.steps(10)
E.modes:request("pause"); M.steps(2)
local n = tl:count()
check(rideEnd - rideStart > 20, "frames on the ride (" .. rideStart .. " .. " .. rideEnd .. ")")

section("which frames ride the zipline")
local zp = E.zipline
local mid = rideStart + 10
eq(tl:get("State", mid, 1), PS.Value, "a riding frame's state is PlatformStanding")
check(zp:ridingAt(tl, 5) == nil, "a frame before the touch: not riding")
check(zp:ridingAt(tl, mid) == z, "a frame in the ride: riding this zipline")
check(zp:ridingAt(tl, n) == nil, "a frame after the ride: not riding")
local o = z.Position
check(ZL.along(z, o + AX * 7) ~= nil, "on the line, half way: on it")
check(ZL.along(z, o + AX * 7 + Vector3.new(0, 3, 0)) == nil, "3 studs above the line: off it")
check(ZL.along(z, o + AX * 14.5) == nil, "past where the game ends a ride (1 stud before the end): off it")
check(ZL.along(z, o - AX * 5) == nil, "behind the start: off it")

section("unpausing in the middle of a ride that already ended")
E.modes:seek(mid); M.steps(2)
check(not live(), "paused there: no ride going")
E.modes:request("unpause"); M.step(1 / 60)
check(live(), "unpausing started the game's ride again")
eq(count("start"), 2, "through the game's own Touched handler")
local want = (E.char:cframeAt(tl, mid) * Vector3.new(0, 2.6, 0))
local s = sliderOf()
check(s and (s.Position - want).Magnitude < 0.6, "the slider starts where the frame had it, not at the zipline's start ("
	.. tostring(s and s.Position) .. " vs " .. tostring(want) .. ")")
check(s and (s.Position - z.Position).Magnitude > 3, "(far from the start)")
check(s and math.abs(s.AssemblyLinearVelocity:Dot(AX) - 24) < 0.01, "and moves at the frame's speed along the line")

section("a frame off the zipline ends a ride going")
E.modes:request("pause"); M.steps(2)
check(live(), "paused on a riding frame: the ride stays")
E.modes:seek(5); M.steps(3)
check(not live(), "paused on a frame before the touch: the ride ended")
eq(count("end jump"), 1, "the game's way (its jump flag)")
check(not hum.PlatformStand, "PlatformStand off again")

section("Test ends a ride going")
E.modes:seek(mid); M.steps(2)
E.modes:request("unpause"); M.step(1 / 60)
check(live(), "a ride going")
E.modes:request("pause"); M.steps(2)
E.modes:request("test"); M.steps(3)
check(not live(), "Test started: the ride ended")
E.modes:request("idle"); M.steps(3)

section("no jump listener (a zipline you can't jump off)")
E.modes:request("create"); M.steps(2)
E.modes:seek(mid); M.steps(2)
E.modes:request("unpause"); M.step(1 / 60)
check(live(), "a ride going")
E.modes:request("pause"); M.steps(2)
local before = count("end")
for _, c in ipairs(getconnections(UIS.JumpRequest)) do
	if c.Function and debug.info(c.Function, "s") == script:GetFullName() then c:Disconnect() end
end
E.modes:seek(5); M.steps(3)
check(not live(), "the slider went to the end and the game ended the ride")
eq(count("end"), before + 1, "(the end of the zipline, not a jump)")

section("Sync Client Objects off: still restarted (it only starts the game's own ride)")
E.settings:set("syncClientObjects", 0); M.steps(2)
E.modes:seek(mid); M.steps(2)
local starts = count("start")
E.modes:request("unpause"); M.step(1 / 60)
eq(count("start"), starts + 1, "the ride started")
E.modes:request("pause"); M.steps(2)
E.settings:set("syncClientObjects", 1)

finish()
