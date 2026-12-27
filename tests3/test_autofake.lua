-- ================================================================================================
-- TASpectrum 3.5: Pathfinder's fake mouse. While it runs, the recorded mouse is in the middle of the screen with the
-- right button down, a see-through cursor shows it there, and the real mouse is free, shift lock or not (headless)
-- ================================================================================================
-- a camera script (the game's): its UpdateMouseBehavior runs on its own (on mouse button events)
local ctrlClass = {}
ctrlClass.__index = ctrlClass
local camCtrl = setmetatable({ currentSubjectDistance = 12.5, inFirstPerson = false }, ctrlClass)
function camCtrl:GetCameraToSubjectDistance() return self.currentSubjectDistance end
function camCtrl:SetCameraToSubjectDistance(d) self.currentSubjectDistance = d end
local mlc = { isMouseLocked = false }
function mlc:GetIsMouseLocked() return self.isMouseLocked end
function mlc:OnMouseLockToggled() self.isMouseLocked = not self.isMouseLocked end
function mlc:GetMouseLockOffset() return Vector3.new(1.75, 0, 0) end
local cams = { activeCameraController = camCtrl, activeMouseLockController = mlc }
M.gcTables = { cams, mlc }
local BaseCamera = {}
local CameraInput = { getRotation = function() return Vector2.new(0.3, 0) end } -- (a right-drag)
-- (the game's own rule: right button down = locked where it is, else free)
local gameMouse = true -- (false: the game's camera script leaves the mouse alone)
function BaseCamera.UpdateMouseBehavior()
	if not gameMouse then return end
	local held = M.services.UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	M.services.UserInputService.MouseBehavior = held and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
end
function camCtrl:UpdateMouseBehavior() return M.callHooked(BaseCamera.UpdateMouseBehavior, self) end
do
	local pm = Instance.new("ModuleScript"); pm.Name = "PlayerModule"; pm.Parent = M.player:FindFirstChild("PlayerScripts")
	local cm = Instance.new("ModuleScript"); cm.Name = "CameraModule"; cm.Parent = pm
	local bc = Instance.new("ModuleScript"); bc.Name = "BaseCamera"; bc.Parent = cm
	local ci = Instance.new("ModuleScript"); ci.Name = "CameraInput"; ci.Parent = cm
	local mods = { [pm] = { GetCameras = function() return cams end }, [bc] = BaseCamera, [ci] = CameraInput }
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
-- (the camera script is looked for at most once a second of os.clock)
guard = 0
while M.hooks[BaseCamera.UpdateMouseBehavior] == nil and guard < 3000 do M.step(1 / 60); guard = guard + 1 end
check(M.hooks[BaseCamera.UpdateMouseBehavior] ~= nil, "the game's camera script is patched")
local tl = E.tl
local s = E.settings
local UIS = M.services.UserInputService
local RMB, MMB = Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseButton3
local LockPos, Default = Enum.MouseBehavior.LockCurrentPosition, Enum.MouseBehavior.Default

local LockCenter = Enum.MouseBehavior.LockCenter
local ugs = UserSettings():GetService("UserGameSettings")
local A = E.auto
local Pilot = __T3("world/auto/pilot")

local function image()
	local hui = E.cursor and E.cursor.img or nil
	return hui
end
local vp = workspace.CurrentCamera.ViewportSize
local cx, cy = math.floor(vp.X / 2 + 0.5), math.floor(vp.Y / 2 + 0.5)

E.modes:request("create")
M.steps(3)
mlc.isMouseLocked = true
E.modes:request("unpause")
M.mouse = Vector2.new(300, 200)
M.steps(5)
local before = tl:count()
eq(UIS.MouseBehavior, LockCenter, "shift lock, no Pathfinder: the mouse is locked")
eq(tl:get("Mouse", before, 1), 300, "and recorded where it is")

section("while it runs")
do
	E.inputs:setFake(true)
	for i = 1, 20 do M.mouse = Vector2.new(100 + 20 * i, 90 + 10 * i); M.step(1 / 60) end
	local n = tl:count()
	check(n > before + 10, "recording")
	eq(UIS.MouseBehavior, Default, "the real mouse is free in shift lock")
	eq(ugs.RotationType, Enum.RotationType.CameraRelative, "the character still faces the camera")
	eq(tl:get("Mouse", n, 1), cx, "the middle is recorded (x)")
	eq(tl:get("Mouse", n, 2), cy, "(y)")
	near(tl:get("Mouse", n, 3), 0.5, 1e-3, "(of the window)")
	local set = E.inputs:heldAt(tl, n)
	local ids = {}
	for id in pairs(set) do ids[#ids + 1] = id end
	eq(#ids, 1, "one button down")
	eq(E.inputs:describe(set), "RMB", "the right one")
	local img = image()
	check(img and img.Visible, "a cursor is shown")
	eq(img and img.Position.X.Offset, cx, "in the middle")
	check(img and img.ImageTransparency > 0.3, "see-through")
	eq(UIS.MouseIconEnabled, true, "the real one shows too")
	-- (the real buttons: not recorded, and letting the real right one go doesn't let the fake one go)
	M.mouseDown(2) M.steps(2)
	M.mouseUp(2) M.steps(2)
	M.mouseDown(1) M.steps(2)
	M.mouseUp(1) M.steps(2)
	M.mouseDown(3, false) M.steps(2)
	M.mouseUp(3) M.steps(2)
	local now = {}
	for id in pairs(E.inputs:heldAt(tl, tl:count())) do now[#now + 1] = id end
	eq(#now, 1, "still one button down")
	eq(now[1], ids[1], "the same")
	local events = 0
	for i = n + 1, tl:count() do events = events + #(tl:getList("Input", i) or {}) end
	eq(events, 0, "no event of the real ones")
	eq(M.callHooked(CameraInput.getRotation), Vector2.zero, "a real right-drag doesn't turn the camera")
	-- (the pilot doesn't press the real one for its camera turns)
	local pressed = #M.inputLog
	local p = Pilot.new(E)
	p:setRight(true)
	eq(#M.inputLog, pressed, "no real right click")
	eq(p.rmb, nil, "none held")
end

section("paused on the way (planning the next piece)")
do
	E.modes:request("pause")
	M.steps(4)
	eq(UIS.MouseBehavior, Default, "free")
	local img = image()
	check(img and img.Visible and img.Position.X.Offset == cx, "the cursor stays")
	M.inputLog = {}
	local n = tl:count()
	E.modes:seek(n - 5)
	M.steps(2)
	E.modes:request("unpause")
	M.steps(4)
	local c = 0
	for _ in pairs(E.inputs:heldAt(tl, tl:count())) do c = c + 1 end
	eq(c, 1, "the button is still down after going back")
	eq(tl:get("Mouse", tl:count(), 1), cx, "still in the middle")
end

section("no shift lock")
do
	mlc.isMouseLocked = false
	M.steps(5)
	eq(ugs.RotationType, Enum.RotationType.MovementRelative, "the character turns the way it walks")
	eq(UIS.MouseBehavior, Default, "free")
	M.steps(20)
	E.modes:request("pause")
	M.steps(4)
	E.modes:seek(tl:count() - 5)
	M.steps(2)
	M.inputLog = {}
	E.modes:request("unpause")
	M.steps(4)
	local n = 0
	for _, e in ipairs(M.inputLog) do if e[1] == "mousemoveabs" then n = n + 1 end end
	eq(n, 0, "going on from an earlier frame: the real mouse isn't moved back")
	UIS.WindowFocusReleased:Fire()
	M.steps(2)
	eq(E.inputs:describe(E.inputs:heldAt(tl, tl:count())), "RMB", "another window for a moment: the button is still down")
	mlc.isMouseLocked = true
	M.steps(3)
	eq(ugs.RotationType, Enum.RotationType.CameraRelative, "and with the camera in shift lock again")
end

section("it stops")
do
	E.inputs:setFake(false)
	M.mouse = Vector2.new(444, 333)
	M.steps(5)
	eq(UIS.MouseBehavior, LockCenter, "shift lock has the mouse again")
	eq(next(E.inputs:heldAt(tl, tl:count())), nil, "the button is let go")
	eq(tl:get("Mouse", tl:count(), 1), 444, "the real mouse is recorded")
	eq(M.callHooked(CameraInput.getRotation), Vector2.new(0.3, 0), "a right-drag turns the camera again")
	local img = image()
	check(not (img and img.Visible and img.ImageTransparency > 0.3), "no fake cursor of its own")
end

section("a control on the right button")
do
	local key = E.controls:get("lookAround")
	E.controls:set("lookAround", "Right Click")
	E.inputs:setFake(true)
	M.steps(3)
	eq(next(E.inputs.held), nil, "it isn't recorded as held")
	E.inputs:setFake(false)
	E.controls:set("lookAround", key)
end

section("with a run of Pathfinder")
do
	local calls = {}
	local was = E.inputs.setFake
	E.inputs.setFake = function(self, on) calls[#calls + 1] = on return was(self, on) end
	local hp = E.char.hrp.Position
	local floor = Instance.new("Part")
	floor.Size, floor.CFrame, floor.Anchored = Vector3.new(40, 1, 40), CFrame.new(hp.X, hp.Y - 3.5, hp.Z), true
	floor.Parent = workspace
	A.target = Vector3.new(hp.X + 8, hp.Y - 3, hp.Z)
	A:start()
	eq(calls[#calls], true, "on when it starts: " .. tostring(A.status))
	eq(E.inputs.fake, true, "on")
	A:stopRun("Stopped")
	eq(calls[#calls], false, "off when it stops")
	E.inputs.setFake = was
	eq(E.inputs.fake == true, false, "off")
end

finish()
