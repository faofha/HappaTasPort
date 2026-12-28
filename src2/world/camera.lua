-- ================================================================================================
--  CAMERA  (TASpectrum world plugin, order 20): the camera of each frame and how the camera and the
--  mouse behave while paused and in Test (V2.38.16 p18_core: UpdateCamera, holdPausedCamera,
--  updateMouseMode). Columns: CamCframe (12), Zoom, ShiftLock (u8), taken when a frame starts.
--  The camera is only posed while it is locked: Lock Camera (Paused) in Create, Lock Camera (Test) in
--  Test. FIRST_PERSON: a zoom at or below 0.55 counts as first person (the mouse stays locked).
-- ================================================================================================
local Env = import("platform/env")
local Util = import("engine/util")
local CameraScript = import("platform/camerascript")

local round = Util.round
local noop = function() end
local Camera = { name = "camera", order = 20 }
Camera.__index = Camera

function Camera.new(E)
	local self = setmetatable({ E = E }, Camera)
	local tl = E.tl
	tl:addColumn("CamCframe", "f64", 12, { key = "CamCframe", keepOnChange = true })
	tl:addColumn("Zoom", "f64", 1, { key = "Zoom" })
	tl:addColumn("ShiftLock", "u8", 1, { key = "ShiftLock" })
	-- (the zoom spring's distance, speed and goal when the frame started: memory only, an unpause goes on with a
	-- tween to the goal (Zoom is the distance: Roblox's GetZoomRadius). 0 = not kept, e.g. a frame loaded from a
	-- file: the zoom lands at once then)
	tl:addColumn("ZoomSpring", "f64", 3, { save = false, toV2 = noop, fromV2 = noop })
	-- (a mouse wheel turn ends the unpause guard below: the zoom is yours again)
	E.life:connect(Env.svc("UserInputService").InputChanged, function(io)
		if io.UserInputType == Enum.UserInputType.MouseWheel then self.wheelAt = os.clock() end
	end)
	return self
end

local function cfAt(tl, i)
	local x, y, z, a, b, c, d, e, f, g, h, k = tl:getN("CamCframe", i)
	return CFrame.new(x, y, z, a, b, c, d, e, f, g, h, k)
end

function Camera:begin(tl, i)
	local cs = self.E.cs
	local x, y, z, a, b, c, d, e, f, g, h, k = workspace.CurrentCamera.CFrame:GetComponents()
	tl:setN("CamCframe", i, round(x, 1000), round(y, 1000), round(z, 1000), round(a, 1000), round(b, 1000), round(c, 1000),
		round(d, 1000), round(e, 1000), round(f, 1000), round(g, 1000), round(h, 1000), round(k, 1000))
	tl:set("ShiftLock", i, 1, cs:isShiftlocked() and 1 or 0)
	tl:set("Zoom", i, 1, round(cs:getZoom(), 1000))
	local sx, sv, sg = cs:zoomSpring()
	if sx then tl:setN("ZoomSpring", i, sx, sv, sg or 0) end
end

function Camera:zoomAt(tl, i) return tl:get("Zoom", i, 1) end

-- unpausing on frame i: the zoom as it was then, a tween in progress going on (else landing at once)
function Camera:restoreZoom(tl, i)
	local z = self:zoomAt(tl, i)
	local sx, sv, sg = tl:getN("ZoomSpring", i)
	if sx > 0 and self.E.cs:setZoomSpring((sg and sg > 0) and sg or z, sx, sv) then return z end
	self.E.cs:setZoom(z, true)
	return z
end
function Camera:shiftAt(tl, i) return tl:get("ShiftLock", i, 1) end

-- the camera between frames i1 and i2 (weight w), and its zoom
function Camera:averaged(tl, i1, i2, w)
	if i1 == i2 then return cfAt(tl, i1), tl:get("Zoom", i1, 1) end
	local z1, z2 = tl:get("Zoom", i1, 1), tl:get("Zoom", i2, 1)
	return cfAt(tl, i1):Lerp(cfAt(tl, i2), w), z1 + (z2 - z1) * w
end

-- the camera on a frame (index) or a playback pose ({ CamCF, ShiftLock, Zoom }); unlockShift = leave the
-- shift lock as it is (V2 C.UpdateCamera)
function Camera:update(src, unlockShift)
	local E = self.E
	if not E.modes:setCam() then return end
	local tl = E.tl
	local camCF, shift, zoom
	if type(src) == "table" then
		camCF, shift, zoom = src.CamCF, src.ShiftLock, src.Zoom
	else
		if not src or src < 1 or src > tl:count() then return end
		camCF, shift, zoom = cfAt(tl, src), tl:get("ShiftLock", src, 1), tl:get("Zoom", src, 1)
	end
	local cam = workspace.CurrentCamera
	cam.CFrame = camCF or CFrame.new()
	local ch = E.char
	local hrp, hum = ch.hrp, ch.hum
	if hrp and hrp.Parent then
		local off = hum and hum.CameraOffset or Util.ZERO3
		cam.Focus = CFrame.new(hrp.CFrame.Position + hrp.CFrame:VectorToWorldSpace(Vector3.new(0, 1.5, 0) + off))
	end
	if not unlockShift then
		local isShift = E.cs:isShiftlocked() and 1 or 0
		if isShift ~= shift then E.cs:shiftlockSwitch() end
	end
	E.cs:setZoom(tonumber(zoom) or 12.5, true)
end

-- paused with a locked camera: the camera stays on the frame shown
-- after an unpause, a camera pulled in although nothing is in the way is put back on its zoom (the user's file:
-- on 4 of 7 unpauses the camera went to ~3.3 studs and sprang back out to 7.3 over ~10 frames, the saved zoom
-- 7.16 all along). Only for the first GUARD_FRAMES frames, only while the zoom is still the paused one, never
-- when a ray from the head to the camera's paused distance hits something (then the game's camera is right)
local GUARD_FRAMES = 20
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function focusOf(E)
	local m = E.char.model
	local head = m and m:FindFirstChild("Head")
	if head then return head.Position end
	local hrp = E.char.hrp
	return hrp and (hrp.Position + Vector3.new(0, 1.5, 0))
end

function Camera:onRestoreUnpause(tl, i)
	local E = self.E
	local cam, f = workspace.CurrentCamera, focusOf(E)
	self.guard = nil
	if not (cam and f and E.modes:setCam()) then return end
	local z = self:zoomAt(tl, i)
	if not z or z < 1 then return end -- (first person: no distance to keep)
	-- (a tween in progress: Zoom is where the camera was, the goal where it is going; a tween inward may come in
	-- to the goal, and a pull-in is put back on the goal)
	local _, _, goal = tl:getN("ZoomSpring", i)
	if not goal or goal < 1 then goal = z end
	self.guard = { n = GUARD_FRAMES, dist = (cam.CFrame.Position - f).Magnitude, zoom = goal, near = math.min(z, goal),
		t0 = os.clock() }
end

function Camera:onFrameEnd()
	local g = self.guard
	if not g then return end
	local E = self.E
	g.n = g.n - 1
	if g.n <= 0 or E.mode ~= 2 or E.paused then self.guard = nil return end
	local cam, f = workspace.CurrentCamera, focusOf(E)
	if not (cam and f) then return end
	if self.wheelAt and self.wheelAt >= g.t0 then self.guard = nil return end -- (you zoomed since)
	local off = cam.CFrame.Position - f
	-- (a tween inward comes in to the zoom: only closer than both counts as pulled in)
	if off.Magnitude >= math.min(g.dist, g.near) - 0.5 or off.Magnitude < 1e-3 then return end
	rayParams.FilterDescendantsInstances = { E.char.model }
	if workspace:Raycast(f, off.Unit * g.dist, rayParams) then return end
	E.cs:setZoom(g.zoom, true)
end

function Camera:rests() return self.guard == nil end

function Camera:holdPaused()
	local E = self.E
	if E.mode ~= 2 or not E.paused or E.firstFrame or E.lookAround or not E.modes:setCam() then return end
	if E.frame >= 1 and E.frame <= E.tl:count() then self:update(E.frame, false) end
end

local UIS = Env.svc("UserInputService")
function Camera:pointerFree()
	if UIS and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)) then return true end
	return self.E.inputs:overOwnUI()
end

-- mouse rules: free while paused with a locked camera / testing with a scriptable camera. For a short time
-- after TASpectrum hands the camera back, the camera's mouse lock is checked every frame (stale first person
-- state from older camera scripts), never longer.
function Camera:updateMouseMode()
	local E = self.E
	local cs, tl = E.cs, E.tl
	local modal = E.modal == true -- (kept by the interface: read every frame, no call)
	local camFreeze = (E.mode == 2 and E.paused and not E.firstFrame and tl:count() > 0 and E.modes:setCam() and not E.lookAround)
	-- (an open window frees the mouse, except while the game wants it locked: shift lock, first person, or a held
	-- frame that has them; then the mouse locks as without TASpectrum, and Ctrl held frees it to use the windows,
	-- V3.1: the Tasability window is open all the time)
	if modal and E.mode ~= 3 then
		local wants
		local f = E.frame
		if camFreeze and f >= 1 and f <= tl:count() and tl:isFilled(f) then
			wants = tl:get("ShiftLock", f, 1) == 1 or tl:get("Zoom", f, 1) <= CameraScript.FIRST_PERSON
		else
			wants = cs:isFirstPerson() or cs:isShiftlocked()
		end
		if wants and not (UIS and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl))) then
			modal = false
		end
	end
	local lockedView = false
	if E.mode == 2 and not modal then
		local f = E.frame
		if camFreeze and f >= 1 and f <= tl:count() and tl:isFilled(f) then
			lockedView = tl:get("ShiftLock", f, 1) == 1 or tl:get("Zoom", f, 1) <= CameraScript.FIRST_PERSON
		else
			lockedView = cs:isFirstPerson() or cs:isShiftlocked()
		end
	end
	-- (a locked frame leaves the mouse free while it is on TASpectrum's interface (or a press there isn't released:
	-- dragging the timeline across shift lock / first person frames), or Ctrl is held. Asked only on such frames.)
	if camFreeze and lockedView and not modal and self:pointerFree() then lockedView = false end
	-- (3.5: Pathfinder runs with a fake mouse: the real one is free, shift lock or not)
	local fake = E.inputs.fake == true and E.mode == 2
	if fake then lockedView, modal = false, false end
	local forceLock = camFreeze and lockedView
	cs:setCameraFreeze(camFreeze, forceLock, camFreeze)
	-- (paused, right / middle button held: the cursor stays locked, see cs:setHoldCursor)
	local hold = camFreeze and not lockedView and E.inputs:camButtonHeld()
	cs:setHoldCursor(hold)
	local free = false
	if modal or fake then
		free = true
	elseif E.mode == 3 and E.settings:on("lockCameraTest") then
		free = true
	elseif camFreeze and not lockedView then
		free = not hold
	end
	cs:setFreeMouse(free, fake)
	if not free and E.mode ~= 3 then
		if E.mode == 2 or E.guardFrames > 0 then
			if E.guardFrames > 0 then E.guardFrames = E.guardFrames - 1 end
			cs:guardMouse(modal, forceLock)
		end
	end
end

return Camera
