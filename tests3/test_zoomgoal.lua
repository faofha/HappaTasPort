-- ================================================================================================
-- TASpectrum: the zoom target is kept with each frame. Roblox's ZoomController.GetZoomRadius() is the
-- spring's distance right now (zoomSpring.x), the zoom TASpectrum records; the goal (where you scrolled to) was
-- not kept, so pausing or going back into a zoom tween and unpausing stopped the camera part way (headless mock:
-- Roblox's current PlayerModule: GetZoomRadius, SetCameraToSubjectDistance -> SetZoomParameters)
-- ================================================================================================
local spring = { x = 12.5, v = 0, goal = 12.5, freq = 4.5, minValue = 0.5, maxValue = 128 }
-- (Roblox's ConstrainedSpring:Step, critically damped)
local function stepSpring(s, dt)
	local f = s.freq * 2 * math.pi
	local offset = s.goal - s.x
	local st = f * dt
	local decay = math.exp(-st)
	local x1 = s.goal + (s.v * dt - offset * (st + 1)) * decay
	local v1 = ((offset * f - s.v) * st + s.v) * decay
	s.x, s.v = math.clamp(x1, s.minValue, s.maxValue), v1
	return s.x
end
local ZoomController = {}
function ZoomController.Update(dt) return stepSpring(spring, dt) end
function ZoomController.SetZoomParameters(target) spring.goal = target end
function ZoomController.GetZoomRadius() return spring.x end
function ZoomController.ReleaseSpring() spring.x = spring.goal; spring.v = 0 end
-- (the executor's upvalue reader: Real / sUNC debug.getupvalues; the mock's debug table is read-only)
local upvals = { [ZoomController.Update] = { spring, 0, 0.5, 128 } }
getupvalues = function(f) return upvals[f] or {} end

-- (Roblox's BaseCamera: the camera controller's class; SetCameraToSubjectDistance passes the zoom to the spring)
local BaseCamera = {}
BaseCamera.__index = BaseCamera
function BaseCamera:GetCameraToSubjectDistance() return self.currentSubjectDistance end
function BaseCamera:SetCameraToSubjectDistance(d)
	self.currentSubjectDistance = d
	ZoomController.SetZoomParameters(d, 0)
	return d
end
local camCtrl = setmetatable({ currentSubjectDistance = 12.5, inFirstPerson = false }, BaseCamera)
local mlc = { isMouseLocked = false }
function mlc:GetIsMouseLocked() return self.isMouseLocked end
function mlc:OnMouseLockToggled() self.isMouseLocked = not self.isMouseLocked end
local cams = { activeCameraController = camCtrl, activeMouseLockController = mlc }
M.gcTables = { cams, mlc }
do
	local pm = Instance.new("ModuleScript"); pm.Name = "PlayerModule"; pm.Parent = M.player:FindFirstChild("PlayerScripts")
	local cm = Instance.new("ModuleScript"); cm.Name = "CameraModule"; cm.Parent = pm
	local zc = Instance.new("ModuleScript"); zc.Name = "ZoomController"; zc.Parent = cm
	local bc = Instance.new("ModuleScript"); bc.Name = "BaseCamera"; bc.Parent = cm
	local mods = { [pm] = { GetCameras = function() return cams end }, [zc] = ZoomController, [bc] = BaseCamera }
	local realRequire = require
	require = function(x)
		if mods[x] then return mods[x] end
		return realRequire(x)
	end
end

check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
-- (the camera script is looked at once a second of os.clock: step until its zoom update is patched)
local origUpdate = ZoomController.Update
guard = 0
local function hooked() return ZoomController.Update ~= origUpdate or M.hooks[origUpdate] ~= nil end
while not hooked() and guard < 300 do M.step(1 / 60); guard = guard + 1 end
check(hooked(), "the zoom update is patched")
local UIS = M.services.UserInputService
local RS = M.services.RunService
local tl, cam = E.tl, workspace.CurrentCamera
local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
local function click()
	UIS.InputBegan:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.Begin), false)
	UIS.InputEnded:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.End), false)
end
-- the game's camera: each frame the zoom spring steps (through the patched Update) and the camera sits at its
-- distance behind the head (TASpectrum poses it itself while paused)
local camConn = RS.RenderStepped:Connect(function(dt)
	local x = M.callHooked(ZoomController.Update, dt)
	if E.mode == 2 and E.paused then return end
	local head = E.char.model and E.char.model:FindFirstChild("Head")
	if head then cam.CFrame = CFrame.new(head.Position) * CFrame.new(0, 0, x) end
end)
-- (the wheel zooms the game's camera as an older camera script does: no CameraInput.getZoomDelta to hold)
M.services.UserInputService.InputChanged:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.MouseWheel then
		M.callHooked(BaseCamera.SetCameraToSubjectDistance, camCtrl, math.max(0.5, camCtrl.currentSubjectDistance - io.Position.Z * 3))
	end
end)
local function scroll(to)
	camCtrl:SetCameraToSubjectDistance(to)
	ZoomController.SetZoomParameters(to, 1)
end

section("rewind into a zoom tween, unpause: the tween goes on to where you zoomed, not where it was")
key(Enum.KeyCode.Two)
M.steps(2)
click() -- (recording)
M.steps(5)
scroll(25)
M.steps(4)
local n = tl:count()
check(tl:get("Zoom", n, 1) < 24, "the camera was still on its way out when paused (" .. tl:get("Zoom", n, 1) .. ")")
click() -- (pause)
M.steps(3)
E.modes:back1()
M.steps(2)
E.modes:back1()
M.steps(2)
check(E.frame < n, "went back (" .. E.frame .. " of " .. n .. ")")
click() -- (unpause)
for _ = 1, 90 do M.step(1 / 60) end
check(math.abs(spring.x - 25) < 0.05, "the camera ends at 25, where you zoomed to (" .. spring.x .. ")")
eq(camCtrl:GetCameraToSubjectDistance(), 25, "and the game's camera remembers 25 for the next scroll")

section("the wheel still zooms while recording")
do
	local before = camCtrl.currentSubjectDistance
	M.wheel(1)
	M.steps(1)
	check(camCtrl.currentSubjectDistance < before, "scrolled in (" .. before .. " -> " .. camCtrl.currentSubjectDistance .. ")")
	M.wheel(-1)
	M.steps(10)
end

section("rewind and forward while scrolling: every frame shows its own zoom, the unpause goes on to the goal")
M.steps(3)
scroll(8)
M.steps(3)
scroll(18)
M.steps(3)
click() -- (pause)
M.steps(2)
local nB = tl:count()
local bad = 0
for k = 1, 4 do
	E.modes:back1()
	M.wheel(k % 2 == 0 and 1 or -1)
	M.steps(1)
	local f = E.frame
	if math.abs(spring.x - tl:get("Zoom", f, 1)) > 1e-6 then bad = bad + 1 end
end
for k = 1, 2 do
	E.modes:forward1()
	M.wheel(1)
	M.steps(1)
	if math.abs(spring.x - tl:get("Zoom", E.frame, 1)) > 1e-6 then bad = bad + 1 end
end
eq(bad, 0, "every frame shown at its own zoom")
check(E.frame < nB, "on a frame in the middle of the tween")
click() -- (unpause)
for _ = 1, 90 do M.step(1 / 60) end
check(math.abs(spring.x - 18) < 0.05, "ends at 18, the last zoom you scrolled to (" .. spring.x .. ")")

section("a zoom in, paused half way, unpause: it comes in to where you zoomed (the unpause guard lets it)")
M.steps(60)
scroll(6)
M.steps(4)
local nI = tl:count()
check(tl:get("Zoom", nI, 1) > 8, "paused on the way in (" .. tl:get("Zoom", nI, 1) .. ")")
click() -- (pause)
M.steps(3)
click() -- (unpause)
local closest, early = math.huge, math.huge
for k = 1, 90 do
	M.step(1 / 60)
	if k <= 3 then early = math.min(early, spring.x) end
	closest = math.min(closest, spring.x)
end
check(early > 7, "a glide, not put on 6 at once (" .. early .. " in the first 3 frames)")
check(math.abs(spring.x - 6) < 0.05, "ends at 6 (" .. spring.x .. ")")
check(closest > 5.9, "never pulled past it (" .. closest .. ")")

camConn:Disconnect()
click()
M.steps(2)
key(Enum.KeyCode.One)
finish()
