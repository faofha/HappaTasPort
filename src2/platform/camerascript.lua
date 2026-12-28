-- ================================================================================================
--  CAMERA SCRIPT  (TASpectrum platform): the game's own camera scripts (V2.38.16 p09_bridge).
--  * Zoom is read / written through PlayerModule's active camera controller, plus every controller the
--    garbage collector scan finds (games that run their own copy of the camera module).
--  * ZoomController.Update is wrapped so a zoom change can skip the zoom spring for one update, and so
--    the spring runs on the TAS clock (`timeRate`, set by time control in phase 4).
--  * BaseCamera.UpdateMouseBehavior is wrapped so TASpectrum can free the mouse while paused and the
--    character doesn't turn with the camera while it is held still.
--  * refreshMouse() asks the camera to apply its mouse lock again (older camera scripts only do that on
--    events: the camera used to need a right click after unpausing in first person).
--  * Calls that make the camera module change something run on a thread of their own (GameCall): in
--    the live client the calling thread lost its CoreGui access until it yielded.
--  * Patches use hookfunction / restorefunction when the executor has them (the function stays the same
--    value), else the table field is swapped. They go in even when the GC scan found the cameras first,
--    and never again after restore() (Unload).
-- ================================================================================================
local CONFIG = import("config")
local Env = import("platform/env")
local GameCall = import("platform/gamecall")

local CameraScript = {}

local FIRST_PERSON = 0.55
CameraScript.FIRST_PERSON = FIRST_PERSON

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

-- hooks = { modalOpen = f() -> bool, getMode = f() -> 1 | 2 | 3 }
function CameraScript.new(life, errs, hooks)
	hooks = hooks or {}
	local cs = { timeRate = 1 }
	local UIS = Env.svc("UserInputService")
	local GuiService = Env.svc("GuiService")
	local Players = Env.svc("Players")
	local LocalPlayer = Players and Players.LocalPlayer
	local UserGameSettings
	pcall(function() UserGameSettings = UserSettings():GetService("UserGameSettings") end)

	local Default = Enum.MouseBehavior.Default
	local LockCenter = Enum.MouseBehavior.LockCenter
	local LockPos = Enum.MouseBehavior.LockCurrentPosition
	local Scriptable = Enum.CameraType.Scriptable

	local cameras, activeCamCtrl, zoomModTbl, transparencyCtrl, patchedModule, mouseLockCtrl = nil, nil, nil, nil, nil, nil
	local originals = {}
	local rotate, shiftlockBlocked, freeMouse, camFreeze, camFreezeZoom, forceLockCenter, snapZoom = true, false, false, false, false, false, false
	-- (TASpectrum itself is setting the camera's zoom: let it through while the zoom is held)
	local ownZoom = false
	local zoomSpring
	local pendingRestore = nil
	-- the camera is held (paused) and the right / middle button is down: the cursor stays locked (see cs:setHoldCursor)
	local holdCursor = false
	local freeTurns = false -- (the mouse is free, the character still faces the camera in shift lock: see cs:setFreeMouse)
	local zoomControllers = {}
	local gcDone = false
	local lastResolveTry = 0
	local restored = false
	local patchedLockClasses = setmetatable({}, { __mode = "k" })
	local ghost = { last = nil, parts = {}, char = nil, tick = 0, active = false }

	local function gameCall(f, ...) GameCall.call(f, ...) end
	local function gameGet(f, ...) return GameCall.get(f, ...) end
	local function modalOpen() return hooks.modalOpen ~= nil and hooks.modalOpen() end

	-- changes one of the camera script's functions (hookfunction: it stays the same function value)
	local function patch(tbl, key, makeWrapper)
		if type(tbl) ~= "table" then return false end
		local ok = pcall(function()
			local orig = rawget(tbl, key) or tbl[key]
			if type(orig) ~= "function" then error("missing " .. tostring(key)) end
			if Env.hookfunction and Env.restorefunction then
				local copy
				local okH = pcall(function()
					copy = Env.hookfunction(orig, makeWrapper(function(...) return copy(...) end))
				end)
				if okH and type(copy) == "function" then
					originals[#originals + 1] = { hooked = orig }
					return
				end
				pcall(Env.restorefunction, orig) -- (a half-done hook)
			end
			local wrapper = makeWrapper(orig)
			tbl[key] = wrapper
			originals[#originals + 1] = { tbl, key, orig, wrapper }
		end)
		return ok
	end

	local function setMouseBehavior(b)
		if UIS.MouseBehavior ~= b then pcall(function() UIS.MouseBehavior = b end) end
	end

	local function applyPatches(playerModule)
		if restored or patchedModule == playerModule then return end
		patchedModule = playerModule
		local camMod = playerModule:FindFirstChild("CameraModule")
		if not camMod then return end
		local camInp = camMod:FindFirstChild("CameraInput")
		if camInp then
			local okI, CameraInput = pcall(require, camInp)
			if okI and type(CameraInput) == "table" then
				if type(CameraInput.getRotation) == "function" then
					patch(CameraInput, "getRotation", function(orig)
						return function(...)
							local rot = orig(...)
							if camFreeze or freeTurns then return Vector2.zero end -- (freeTurns: Pathfinder turns the camera, no real drag)
							return rot
						end
					end)
				end
				if type(CameraInput.getZoomDelta) == "function" then
					patch(CameraInput, "getZoomDelta", function(orig)
						return function(...)
							local dz = orig(...)
							if camFreezeZoom then return 0 end
							return dz
						end
					end)
				end
			end
		end
		local baseCam = camMod:FindFirstChild("BaseCamera")
		if baseCam then
			local okR, BaseCamera = pcall(require, baseCam)
			if okR and type(BaseCamera) == "table" then
				patch(BaseCamera, "UpdateMouseBehavior", function(orig)
					return function(self, ...)
						if type(self) == "table" then
							activeCamCtrl = self
							if pendingRestore then
								local pr = pendingRestore
								pendingRestore = nil
								pcall(function()
									if type(pr.zoom) == "number" and pr.zoom > 0 then
										self.currentSubjectDistance = pr.zoom < FIRST_PERSON and 0.5 or pr.zoom
										if type(self.SetCameraToSubjectDistance) == "function" then
											ownZoom = true
											pcall(self.SetCameraToSubjectDistance, self, pr.zoom)
											ownZoom = false
										end
										if pr.zoom < FIRST_PERSON then
											if type(self.EnterFirstPerson) == "function" then self:EnterFirstPerson() else self.inFirstPerson = true end
										elseif self.inFirstPerson then
											if type(self.LeaveFirstPerson) == "function" then self:LeaveFirstPerson() else self.inFirstPerson = false end
										end
									end
								end)
							end
							if (not freeMouse or freeTurns) and not camFreeze then
								local isShift = cs:isShiftlocked()
								if self.inMouseLockedMode ~= isShift then
									pcall(function()
										if type(self.SetIsMouseLocked) == "function" then
											self:SetIsMouseLocked(isShift)
										else
											self.inMouseLockedMode = isShift
										end
										if type(self.SetMouseLockOffset) == "function" then
											self:SetMouseLockOffset(isShift and Vector3.new(1.75, 0, 0) or Vector3.zero)
										end
									end)
								end
							end
						end
						if freeMouse then
							setMouseBehavior(Default)
							if freeTurns then cs:turnFree() end
							return
						end
						if forceLockCenter or (camFreeze and (self.inFirstPerson or self.inMouseLockedMode or cs:isFirstPerson() or cs:isShiftlocked())) then
							setMouseBehavior(LockCenter)
							if (not rotate or camFreeze) and UserGameSettings then
								pcall(function() UserGameSettings.RotationType = Enum.RotationType.MovementRelative end)
							end
							return
						end
						if camFreeze then
							setMouseBehavior(holdCursor and LockPos or Default)
							return
						end
						local res = orig(self, ...)
						local lockedNow = self.inFirstPerson or self.inMouseLockedMode or cs:isFirstPerson() or cs:isShiftlocked()
						if lockedNow then
							setMouseBehavior(LockCenter)
							if UserGameSettings then
								local wantRot = (rotate and not camFreeze) and Enum.RotationType.CameraRelative or Enum.RotationType.MovementRelative
								pcall(function() UserGameSettings.RotationType = wantRot end)
							end
						elseif UIS.MouseBehavior == LockCenter then
							setMouseBehavior(Default)
							if UserGameSettings then
								pcall(function() UserGameSettings.RotationType = Enum.RotationType.MovementRelative end)
							end
						end
						return res
					end
				end)
				-- (paused with the camera held, the mouse wheel doesn't zoom: older camera scripts have no
				-- CameraInput.getZoomDelta and zoom straight through SetCameraToSubjectDistance; TASpectrum put the
				-- frame's zoom back every frame, and the two fought while you scrolled and went back / forward)
				if type(BaseCamera.SetCameraToSubjectDistance) == "function" then
					patch(BaseCamera, "SetCameraToSubjectDistance", function(orig)
						return function(self, ...)
							if camFreezeZoom and not ownZoom and type(self) == "table"
								and type(rawget(self, "currentSubjectDistance")) == "number" then
								return self.currentSubjectDistance
							end
							return orig(self, ...)
						end
					end)
				end
				if type(BaseCamera.CalculateNewLookCFrameFromArg) == "function" then
					patch(BaseCamera, "CalculateNewLookCFrameFromArg", function(orig)
						return function(self, suppliedLookVector, rotateInput, ...)
							if camFreeze then rotateInput = Vector2.zero end
							return orig(self, suppliedLookVector, rotateInput, ...)
						end
					end)
				end
			end
		end
		local classicCam = camMod:FindFirstChild("ClassicCamera")
		if classicCam then
			local okC, ClassicCamera = pcall(require, classicCam)
			if okC and type(ClassicCamera) == "table" and type(ClassicCamera.Update) == "function" then
				patch(ClassicCamera, "Update", function(orig)
					return function(self, ...)
						if type(self) == "table" then activeCamCtrl = self end
						return orig(self, ...)
					end
				end)
			end
		end
		local zoomMod = camMod:FindFirstChild("ZoomController")
		if zoomMod then
			local okR, Zoom = pcall(require, zoomMod)
			if okR and type(Zoom) == "table" then
				zoomModTbl = Zoom
				-- (the zoom spring: Roblox's ZoomController keeps it in an upvalue of Update, { x, v, goal, ... };
				-- live, EToH kit: upvalue 1. Read so an unpause can go on with a tween instead of cutting it)
				zoomSpring = nil
				if Env.getupvalues and type(Zoom.Update) == "function" then
					pcall(function()
						for _, up in pairs(Env.getupvalues(Zoom.Update)) do
							if type(up) == "table" and type(rawget(up, "x")) == "number" and type(rawget(up, "v")) == "number"
								and type(rawget(up, "goal")) == "number" then
								zoomSpring = up
								break
							end
						end
					end)
				end
				patch(Zoom, "Update", function(orig)
					return function(renderDt, ...)
						if snapZoom then
							snapZoom = false
							local res = orig(100, ...)
							if type(Zoom.ReleaseSpring) == "function" then pcall(Zoom.ReleaseSpring) end
							return res
						end
						-- (the zoom spring on the TAS clock: a zoom recorded in slow / fast motion plays back at its speed)
						local k = cs.timeRate
						if k ~= 1 and type(renderDt) == "number" then renderDt = renderDt * k end
						return orig(renderDt, ...)
					end
				end)
			end
		end
		local transMod = camMod:FindFirstChild("TransparencyController")
		if transMod then
			local okT, TC = pcall(require, transMod)
			if okT and type(TC) == "table" and type(TC.Update) == "function" then
				patch(TC, "Update", function(orig)
					return function(self, ...)
						if type(self) == "table" then transparencyCtrl = self end
						return orig(self, ...)
					end
				end)
			end
		end
	end

	-- one table from the garbage collector: a camera controller (zoom) and / or the mouse lock controller
	local function checkTable(t)
		if type(rawget(t, "currentSubjectDistance")) == "number"
			and type(t.SetCameraToSubjectDistance) == "function"
			and type(t.GetCameraToSubjectDistance) == "function"
			and not table.find(zoomControllers, t) then
			zoomControllers[#zoomControllers + 1] = t
		end
		if type(rawget(t, "activeCameraController")) == "table"
			or type(rawget(t, "activeTransparencyController")) == "table"
			or type(rawget(t, "activeMouseLockController")) == "table" then
			cameras = t
			if type(rawget(t, "activeTransparencyController")) == "table" then
				transparencyCtrl = rawget(t, "activeTransparencyController")
			end
		end
		if not transparencyCtrl and rawget(t, "transparencyDirty") ~= nil and type(rawget(t, "cachedParts")) == "table" then
			transparencyCtrl = t
		end
		if not mouseLockCtrl then
			local amc = rawget(t, "activeMouseLockController")
			if type(amc) == "table" then
				mouseLockCtrl = amc
			elseif type(t.GetIsMouseLocked) == "function" and type(t.DoMouseLockSwitch) == "function"
				and rawget(t, "isMouseLocked") ~= nil then
				mouseLockCtrl = t
			end
		end
	end
	-- filtergc matches tables natively (only those with these keys come back). V2.38.17: no getgc(true)
	-- fallback (it puts every object in one table and can freeze a big game; Real refuses whole-heap scans)
	local GC_KEYS = { "currentSubjectDistance", "activeCameraController", "activeTransparencyController", "activeMouseLockController", "isMouseLocked", "transparencyDirty" }
	local function scanFiltered()
		for _, key in ipairs(GC_KEYS) do
			local found = Env.filtergc("table", { Keys = { key } })
			if type(found) ~= "table" then return false end
			for _, t in ipairs(found) do
				if type(t) == "table" then pcall(checkTable, t) end
			end
		end
		return true
	end
	local function scanGC()
		if gcDone then return end
		gcDone = true
		if not Env.filtergc then
			if CONFIG.Debug then print("[TASpectrum] filtergc unavailable; camera scan skipped") end
			return
		end
		local ok, done = pcall(scanFiltered)
		if CONFIG.Debug and not (ok and done) then print("[TASpectrum] filtergc camera scan failed") end
	end

	local function resolve()
		local known = cameras ~= nil
			and (rawget(cameras, "activeCameraController") ~= nil or rawget(cameras, "activeTransparencyController") ~= nil)
		-- (the patches go in even when the GC scan found the cameras first: V2.38.16 rule)
		if known and (restored or (patchedModule ~= nil and patchedModule.Parent)) then return cameras end
		local now = os.clock()
		if now - lastResolveTry < 1 then return cameras end
		lastResolveTry = now
		local ps = LocalPlayer and LocalPlayer:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if not pm then return cameras end
		applyPatches(pm)
		if known then return cameras end
		local ok, mod = pcall(require, pm)
		if not ok or type(mod) ~= "table" then return cameras end
		local cams
		pcall(function()
			if type(mod.GetCameras) == "function" then cams = mod:GetCameras() end
			if not cams and type(mod.cameras) == "table" then cams = mod.cameras end
		end)
		if type(cams) == "table" and (rawget(cams, "activeCameraController") ~= nil or rawget(cams, "activeTransparencyController") ~= nil or rawget(cams, "activeMouseLockController") ~= nil) then
			cameras = cams
			if not mouseLockCtrl and type(cams.activeMouseLockController) == "table" then
				mouseLockCtrl = cams.activeMouseLockController
			end
			if not transparencyCtrl and type(cams.activeTransparencyController) == "table" then
				transparencyCtrl = cams.activeTransparencyController
			end
		end
		return cameras
	end

	local function activeController()
		local cams = resolve()
		local ctrl = activeCamCtrl or (cams and cams.activeCameraController)
		if type(ctrl) == "table" then return ctrl end
		for _, zc in ipairs(zoomControllers) do
			if rawget(zc, "enabled") == true then return zc end
		end
		return zoomControllers[1]
	end
	local function getTransparencyController()
		if transparencyCtrl then return transparencyCtrl end
		local cams = resolve()
		if cams and type(cams.activeTransparencyController) == "table" then
			transparencyCtrl = cams.activeTransparencyController
		end
		return transparencyCtrl
	end
	cs.controller = activeController
	cs.zoomControllers = zoomControllers

	function cs:start()
		life:connect(UIS:GetPropertyChangedSignal("MouseBehavior"), function()
			if forceLockCenter and not freeMouse and not (GuiService and GuiService.MenuIsOpen) and UIS.MouseBehavior ~= LockCenter then
				pcall(function() UIS.MouseBehavior = LockCenter end)
			end
		end)
		task.spawn(scanGC)
		task.spawn(function()
			local t0 = os.clock()
			while not life.unloading and not activeController() and os.clock() - t0 < 120 do
				task.wait(0.5)
			end
			if not activeController() and not life.unloading then
				errs:report("camera script", "Could not find the game's PlayerModule, zoom/shiftlock syncing is limited.")
			end
		end)
		life:own(function() cs:restore() end)
	end

	-- ------------------------------------------------------------------------------------------- zoom
	function cs:getZoom()
		local ctrl = activeController()
		if ctrl and ctrl.inFirstPerson == true then return 0.5 end
		if zoomModTbl and type(zoomModTbl.GetZoomRadius) == "function" then
			local ok, z = pcall(zoomModTbl.GetZoomRadius)
			if ok and type(z) == "number" and z == z and z > 0 then return z end
		end
		if ctrl and type(ctrl.GetCameraToSubjectDistance) == "function" then
			local ok, z = pcall(ctrl.GetCameraToSubjectDistance, ctrl)
			if ok and type(z) == "number" and z == z then return z end
		end
		local cam = workspace.CurrentCamera
		if cam then return (cam.CFrame.Position - cam.Focus.Position).Magnitude end
		return 12.5
	end
	local function forEachCamController(fn)
		local seen = {}
		local function visit(c)
			if type(c) == "table" and not seen[c] then
				seen[c] = true
				gameCall(fn, c) -- (fn calls the camera module)
			end
		end
		visit(activeCamCtrl)
		local cams = resolve()
		if cams then visit(cams.activeCameraController) end
		for _, zc in ipairs(zoomControllers) do visit(zc) end
	end

	-- the camera's own next zoom update lands on the zoom at once (the patched Update, above). It used to run one
	-- here too, with the camera's focus from before an unpause: the occlusion check could pull the zoom in, and the
	-- spring then took it back out (the user's file: 4 of 7 unpauses went to ~3.3 studs, then 7.3)
	function cs:removeZoomSpring()
		snapZoom = true
	end

	-- the zoom spring's distance, speed and goal (nil when the game's ZoomController has no spring TASpectrum can
	-- read). Roblox's GetZoomRadius() is the distance (x): the goal is where the zoom is going (where you scrolled to)
	function cs:zoomSpring()
		local s = zoomSpring
		if not s then return nil end
		local x, v, g = rawget(s, "x"), rawget(s, "v"), rawget(s, "goal")
		if type(x) ~= "number" or type(v) ~= "number" then return nil end
		return x, v, (type(g) == "number" and g == g and g > 0) and g or nil
	end

	-- the zoom with its spring part way (a tween in progress): the camera's next updates go on from x / v toward
	-- zoom, like the recording did. False when that can't be done (no spring): use setZoom(static). A zoom into
	-- first person goes on too (V3.1: it snapped): the camera enters first person as Roblox's does when the zoom
	-- target passes the threshold, and the spring keeps coming in to 0.5.
	function cs:setZoomSpring(zoom, x, v)
		local s = zoomSpring
		if not s or type(zoom) ~= "number" or type(x) ~= "number" or x <= 0 or type(v) ~= "number" then
			return false
		end
		cs:setZoom(zoom, false)
		s.goal, s.x, s.v = (zoom < FIRST_PERSON) and 0.5 or zoom, x, v
		snapZoom = false
		return true
	end

	-- static = land on the zoom at once (no spring)
	function cs:setZoom(zoom, static)
		if type(zoom) ~= "number" or zoom ~= zoom or zoom == math.huge or zoom <= 0 then return end
		local targetZ = zoom < FIRST_PERSON and 0.5 or zoom
		local ctrl = activeController()
		local curR
		if zoomModTbl and type(zoomModTbl.GetZoomRadius) == "function" then
			local okR, rr = pcall(zoomModTbl.GetZoomRadius)
			if okR and type(rr) == "number" and rr == rr then curR = rr end
		end
		local okG, cur = false, nil
		if ctrl and type(ctrl.GetCameraToSubjectDistance) == "function" then
			okG, cur = pcall(ctrl.GetCameraToSubjectDistance, ctrl)
		end
		local checkDist = curR or (okG and cur)
		local same = not static and type(checkDist) == "number" and math.abs(checkDist - targetZ) < 1e-3
			and ctrl ~= nil
			and not (zoom < FIRST_PERSON and ctrl.inFirstPerson == false)
			and not (zoom >= FIRST_PERSON and ctrl.inFirstPerson == true)
		if same then return end
		if zoomModTbl and type(zoomModTbl.SetZoomParameters) == "function" then
			pcall(zoomModTbl.SetZoomParameters, targetZ, 0)
		end
		forEachCamController(function(c)
			if rawget(c, "currentSubjectDistance") ~= nil then c.currentSubjectDistance = targetZ end
			if type(c.SetCameraToSubjectDistance) == "function" then
				ownZoom = true
				pcall(c.SetCameraToSubjectDistance, c, targetZ)
				ownZoom = false
			end
			if zoom < FIRST_PERSON then
				if type(c.EnterFirstPerson) == "function" then
					c:EnterFirstPerson()
				elseif rawget(c, "inFirstPerson") ~= nil then
					c.inFirstPerson = true
				end
			elseif c.inFirstPerson then
				if type(c.LeaveFirstPerson) == "function" then c:LeaveFirstPerson() else c.inFirstPerson = false end
			end
		end)
		if zoomModTbl and type(zoomModTbl.SetZoomParameters) == "function" then
			pcall(zoomModTbl.SetZoomParameters, targetZ, 0)
		end
		if static then cs:removeZoomSpring() end
	end

	-- ------------------------------------------------------------------------------------------- ghost
	-- the camera script's see-through character doesn't run while the camera is Scriptable (Test): the same
	-- maths is applied here
	-- (BaseParts and Decals, like Roblox's TransparencyController: a classic face is a Decal on the Head, and a
	-- Texture is a Decal too. LocalTransparencyModifier is Roblox's local fade, separate from Transparency, so a
	-- decal's own values are never changed. Without the decals the face stayed visible in first person.)
	local function collectGhostParts(char)
		local list = {}
		for _, d in ipairs(char:GetDescendants()) do
			if (d:IsA("BasePart") or d:IsA("Decal")) and d.Name ~= "HumanoidRootPart" and not d:FindFirstAncestorWhichIsA("Tool") then
				list[#list + 1] = d
			end
		end
		return list
	end

	function cs:updateGhost(zoom, dt, snap)
		local char = LocalPlayer and LocalPlayer.Character
		if not char then return end
		local dist = tonumber(zoom) or 12.5
		local cam = workspace.CurrentCamera
		if cam then
			local head = char:FindFirstChild("Head")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			local focusPos = (head and head.Position) or (hrp and (hrp.Position + Vector3.new(0, 1.5, 0))) or cam.Focus.Position
			local camDist = (cam.CFrame.Position - focusPos).Magnitude
			if camDist < dist then dist = camDist end
		end
		local target = 0
		if dist < 2 then
			target = 1 - (dist - 0.5) / 1.5
			if target < 0.5 then target = 0 end
		end
		local value = target
		if not snap and ghost.last ~= nil and not (target == 1 and ghost.last >= 0.95) then
			local maxDelta = 2.8 * (dt or 0.016)
			value = ghost.last + clamp(target - ghost.last, -maxDelta, maxDelta)
		end
		value = clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
		ghost.tick = ghost.tick + 1
		-- (the list is rebuilt when the fade starts, the character changes, and every 60 calls for parts added later;
		-- paused Create snaps every frame, and rebuilding on every snap cost a GetDescendants pass a frame)
		local rebuild = (snap and not ghost.active) or ghost.char ~= char or ghost.tick % 60 == 1
		if rebuild then
			ghost.char = char
			ghost.parts = collectGhostParts(char)
		end
		-- (written when the value changes, and on every rebuild of the list: the engine reads nothing on the frames
		-- in between, so fading the decals too costs no reads)
		if rebuild or ghost.applied ~= value then
			for _, part in ipairs(ghost.parts) do
				if part.Parent and part.LocalTransparencyModifier ~= value then part.LocalTransparencyModifier = value end
			end
			ghost.applied = value
		end
		local tc = getTransparencyController()
		if tc then
			tc.lastTransparency = value
			tc.transparencyDirty = false
		end
		ghost.last = value
		ghost.active = true
	end

	function cs:resetGhost(keepCurrent)
		if not ghost.active then
			local tc = getTransparencyController()
			if tc then tc.transparencyDirty = true end
			return
		end
		ghost.active = false
		local lastVal = ghost.last
		ghost.last = nil
		if not keepCurrent then
			for _, part in ipairs(ghost.parts) do
				if part.Parent then part.LocalTransparencyModifier = 0 end
			end
		end
		ghost.parts = {}
		ghost.applied, ghost.char = nil, nil -- (the next fade rebuilds the list and writes every part)
		pcall(function()
			local tc = getTransparencyController()
			if tc then
				tc.lastTransparency = keepCurrent and lastVal or nil
				tc.transparencyDirty = true
			end
		end)
	end

	-- ------------------------------------------------------------------------------------------- shift lock / first person / mouse
	local function lockController()
		if mouseLockCtrl then return mouseLockCtrl end
		local cams = resolve()
		if cams and type(cams.activeMouseLockController) == "table" then
			mouseLockCtrl = cams.activeMouseLockController
		end
		return mouseLockCtrl
	end

	local mouseObj
	local ownLock = false -- (a game whose camera script has no shift lock to switch, on a phone: see cs:setOwnLock)
	function cs:isShiftlocked()
		if ownLock then return true end
		local ctrl = lockController()
		if ctrl then
			if type(ctrl.GetIsMouseLocked) == "function" then
				local ok, locked = pcall(ctrl.GetIsMouseLocked, ctrl)
				if ok and type(locked) == "boolean" then return locked end
			end
			if type(ctrl.isMouseLocked) == "boolean" then return ctrl.isMouseLocked end
		end
		if not mouseObj then pcall(function() mouseObj = LocalPlayer:GetMouse() end) end
		return mouseObj ~= nil and mouseObj.Icon == "rbxasset://textures/MouseLockedCursor.png"
	end

	function cs:syncShiftlockToCamera()
		local lctrl = lockController()
		local isLocked = cs:isShiftlocked()
		local off = Vector3.zero
		if isLocked then
			if lctrl and type(lctrl.GetMouseLockOffset) == "function" then
				local okO, v = gameGet(lctrl.GetMouseLockOffset, lctrl)
				if okO and typeof(v) == "Vector3" then off = v else off = Vector3.new(1.75, 0, 0) end
			else
				off = Vector3.new(1.75, 0, 0)
			end
		end
		forEachCamController(function(cctrl)
			if type(cctrl.SetIsMouseLocked) == "function" then
				cctrl:SetIsMouseLocked(isLocked)
			elseif rawget(cctrl, "inMouseLockedMode") ~= nil then
				cctrl.inMouseLockedMode = isLocked
			end
			if type(cctrl.SetMouseLockOffset) == "function" then cctrl:SetMouseLockOffset(off) end
		end)
	end

	-- whether shiftlockSwitch can do anything in this game
	function cs:canShiftlock()
		local ctrl = lockController()
		return ctrl ~= nil and (type(ctrl.DoMouseLockSwitch) == "function" or type(ctrl.OnMouseLockToggled) == "function")
	end

	-- (3.5: the character faces the camera, as in shift lock, without the camera script: cs:guardMouse keeps it so)
	function cs:setOwnLock(on)
		ownLock = on and true or false
		cs:turnFree()
	end

	function cs:shiftlockSwitch()
		if ownLock then cs:setOwnLock(false) return end
		local ctrl = lockController()
		if not ctrl then return end
		if type(ctrl.DoMouseLockSwitch) == "function" then
			local wasBlocked = shiftlockBlocked
			shiftlockBlocked = false
			gameCall(ctrl.DoMouseLockSwitch, ctrl, "MouseLockSwitchAction", Enum.UserInputState.Begin, game)
			shiftlockBlocked = wasBlocked
		elseif type(ctrl.OnMouseLockToggled) == "function" then
			gameCall(ctrl.OnMouseLockToggled, ctrl)
		end
		cs:syncShiftlockToCamera()
	end

	function cs:restoreAfterTest(zoom, wantShiftlock)
		pendingRestore = { zoom = zoom, shiftlock = wantShiftlock }
		local function applyRestore()
			if wantShiftlock ~= nil then
				local curShift = cs:isShiftlocked() and 1 or 0
				if curShift ~= wantShiftlock then cs:shiftlockSwitch() end
			end
			cs:syncShiftlockToCamera()
			if type(zoom) == "number" and zoom > 0 then cs:setZoom(zoom, true) end
			cs:refreshMouse(modalOpen())
		end
		applyRestore()
		task.defer(function()
			if life.unloading then return end
			if hooks.getMode and hooks.getMode() == 1 then
				applyRestore()
				task.delay(0.05, function()
					if not life.unloading and hooks.getMode and hooks.getMode() == 1 then
						pendingRestore = nil
						applyRestore()
					end
				end)
			end
		end)
	end

	-- while testing the player can't toggle shift lock by hand (the TAS does it)
	function cs:lockShiftlock(lock)
		shiftlockBlocked = lock and true or false
		local ctrl = lockController()
		if not ctrl then return end
		local cls = getmetatable(ctrl)
		if type(cls) == "table" and not patchedLockClasses[cls] and type(cls.DoMouseLockSwitch) == "function" then
			patchedLockClasses[cls] = true
			patch(cls, "DoMouseLockSwitch", function(orig)
				return function(self, name, state, input, ...)
					if shiftlockBlocked then return Enum.ContextActionResult.Pass end
					return orig(self, name, state, input, ...)
				end
			end)
		end
	end

	function cs:isFirstPerson()
		local ctrl = activeController()
		if ctrl and type(ctrl.inFirstPerson) == "boolean" then return ctrl.inFirstPerson end
		return cs:getZoom() < FIRST_PERSON
	end

	-- Paused with the camera held and the right (or middle) button down: the cursor stays locked where it is, as
	-- Roblox does while the button is held. Freed (Default), the cursor drifts with the mouse; on unpause the camera
	-- script locks it again, Roblox pulls it back to where the button was pressed, and that pull arrives as a mouse
	-- move: the camera turned by it on the first frame (live, old camera script: 0 - 165 degrees, as far as the
	-- cursor had drifted). Locked, there is nothing to pull back and every real mouse move after the unpause counts.
	function cs:setHoldCursor(on)
		on = on and true or false
		if holdCursor and not on and UIS.MouseBehavior == LockPos
			and not (UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton3)) then
			setMouseBehavior(Default) -- (our lock, nothing holds it any more: still held, the camera script keeps it)
		end
		holdCursor = on
	end

	function cs:setCameraFreeze(freeze, forceLock, freezeZoom)
		camFreeze = freeze and true or false
		camFreezeZoom = freezeZoom and true or false
		forceLockCenter = forceLock and true or false
	end

	-- free = the mouse can move freely (paused with a locked camera, testing with a scriptable camera); turns: and shift
	-- lock / first person go on turning the character with the camera (3.5: Pathfinder's fake mouse)
	function cs:setFreeMouse(free, turns)
		free = free and true or false
		freeTurns = free and turns and true or false
		if freeTurns then cs:turnFree() end
		if freeMouse == free then return end
		freeMouse = free
		if free then setMouseBehavior(Default) else cs:refreshMouse() end
	end
	function cs:isMouseFree() return freeMouse end

	local function rotationFor(locked)
		if not UserGameSettings then return end
		local want = (locked and rotate and not camFreeze) and Enum.RotationType.CameraRelative or Enum.RotationType.MovementRelative
		if UserGameSettings.RotationType ~= want then
			pcall(function() UserGameSettings.RotationType = want end)
		end
	end

	function cs:turnFree() rotationFor(cs:isFirstPerson() or cs:isShiftlocked()) end

	-- modal: a TASpectrum window is open (its Modal button frees the mouse, don't lock it again)
	function cs:guardMouse(modal, forceLocked)
		if freeMouse or modal or (GuiService and GuiService.MenuIsOpen) then
			if freeMouse or modal then setMouseBehavior(Default) end
			return
		end
		local cam = workspace.CurrentCamera
		if not cam or cam.CameraType == Scriptable then return end
		local locked = forceLocked or forceLockCenter or cs:isFirstPerson() or cs:isShiftlocked()
		if locked then
			if UIS.MouseBehavior ~= LockCenter then setMouseBehavior(LockCenter) end
			rotationFor(true)
		else
			rotationFor(false)
			if camFreeze then
				local want = holdCursor and LockPos or Default
				if UIS.MouseBehavior ~= want then setMouseBehavior(want) end
			elseif UIS.MouseBehavior == LockCenter then
				setMouseBehavior(Default)
			end
		end
	end

	-- asks the camera script to apply its mouse lock again (fixes the "right click needed" bug)
	function cs:refreshMouse(modal)
		if freeMouse then setMouseBehavior(Default) return end
		local ctrl = activeController()
		if ctrl and type(ctrl.UpdateMouseBehavior) == "function" then
			gameCall(ctrl.UpdateMouseBehavior, ctrl)
		end
		cs:guardMouse(modal)
	end

	function cs:shiftlockRotation(value)
		rotate = value and true or false
		local locked = cs:isFirstPerson() or cs:isShiftlocked()
		rotationFor(locked)
		cs:refreshMouse()
	end

	-- Unload: patches undone, mouse handed back; never patched again
	function cs:restore()
		restored = true
		pcall(cs.resetGhost, cs)
		shiftlockBlocked = false
		snapZoom = false; camFreezeZoom = false
		rotate = true
		freeMouse = false
		camFreeze = false
		forceLockCenter = false
		holdCursor, ownLock = false, false
		for i = #originals, 1, -1 do
			local o = originals[i]
			pcall(function()
				if o.hooked then Env.restorefunction(o.hooked)
				elseif o[1][o[2]] == o[4] then o[1][o[2]] = o[3] end
			end)
		end
		originals = {}
		patchedModule = nil
		pcall(cs.refreshMouse, cs)
	end

	return cs
end

return CameraScript
