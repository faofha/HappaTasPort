-- needs: ui follow
-- ================================================================================================
-- TASpectrum 3.5, Pathfinder on a phone: Roblox's touch camera ("Follow") turns the camera by itself while the
-- character walks (its ClassicCamera: back to the way from where it last was to the character), which undid the pilot's
-- turns and sent the character the wrong way; and shift lock, switched through the game's camera script, so a phone
-- plans the moves a PC does (headless)
-- ================================================================================================
local Pilot = __T3("world/auto/pilot")
local CamPlan = __T3("world/auto/camplan")
local uis = M.services.UserInputService
uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = true, false, Enum.PreferredInput.Touch
local FLAT = Vector3.new(1, 0, 1)

-- Roblox's Follow camera, one update a frame in its render step
local cams = { on = false, last = nil, turned = 0 }
M.services.RunService.RenderStepped:Connect(function()
	local hrp = E.char.hrp
	if not (cams.on and hrp) then return end
	local cam = workspace.CurrentCamera
	local head = hrp.Position + Vector3.new(0, 1.5, 0)
	local look, zoom = cam.CFrame.LookVector, 12
	if cams.last then
		local vec = (head - cams.last) * FLAT
		local ang = (CamPlan.yawOf(vec) - CamPlan.yawOf(look) + math.pi) % (2 * math.pi) - math.pi
		if math.abs(ang) > 1e-4 then
			look = (CFrame.Angles(0, ang, 0) * CFrame.new(look)).Position
			cams.turned = cams.turned + 1
		end
	end
	cam.CFrame = CFrame.lookAt(head - look * zoom, head)
	cam.Focus = CFrame.new(head)
	cams.last = cam.CFrame.Position
end)

section("the pilot's turn holds against the Follow camera")
do
	local floor = part("F", Vector3.new(200, 1, 200), Vector3.new(0, Y, 0))
	place(Vector3.new(0, top(floor) + G, 0), Vector3.xAxis)
	cams.on, cams.last = true, nil
	mdl.off = true
	local p = Pilot.new(E)
	eq(p.phone, true, "a phone")
	local want = CamPlan.dir(math.rad(140))
	M.steps(2)
	for _ = 1, 90 do
		M.step(1 / 60)
		p:holdCamera(E.char.hrp.Position + Vector3.new(0, 1.5, 0))
		p:turn(want, 1 / 60, E.char.hrp.Position + Vector3.new(0, 1.5, 0))
	end
	near(math.deg(CamPlan.yawOf(workspace.CurrentCamera.CFrame.LookVector)), 140, 3, "turned there")
	check(cams.turned > 30, "with the game's camera pulling back all the time (" .. cams.turned .. ")")
	near((workspace.CurrentCamera.CFrame.Position - (E.char.hrp.Position + Vector3.new(0, 1.5, 0))).Magnitude, 12, 0.05, "as far away as before")
	-- (let go: the camera is the player's again)
	p:releaseAll()
	workspace.CurrentCamera.CFrame = CFrame.lookAt(E.char.hrp.Position + Vector3.new(12, 1.5, 0), E.char.hrp.Position + Vector3.new(0, 1.5, 0))
	local was = CamPlan.yawOf(workspace.CurrentCamera.CFrame.LookVector)
	p:holdCamera(E.char.hrp.Position)
	near(CamPlan.yawOf(workspace.CurrentCamera.CFrame.LookVector), was, 1e-6, "after a run it isn't held")
	mdl.off, cams.on = false, false
	clear()
end

section("a whole route on a phone: the way between the camera's eight key directions, over gaps")
do
	for _, deg in ipairs({ 22, -22, 110 }) do
		toIdleEmpty()
		local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
		local m = part("M", Vector3.new(8, 1, 8), Vector3.new(13, Y, 0))
		local g = part("G", Vector3.new(8, 1, 8), Vector3.new(13, Y, 13))
		place(Vector3.new(-2, top(s) + G, 0), CamPlan.dir(CamPlan.yawOf(Vector3.xAxis) + math.rad(deg)))
		cams.on, cams.last, cams.turned = true, nil, 0
		E.auto.target = Vector3.new(13, top(g), 14)
		statuses, replanPaused = {}, {}
		check(E.auto:start(), "started")
		local n = run(1500)
		eq(E.auto.status, "Arrived", deg .. " degrees: arrives (" .. n .. " frames, " .. table.concat(statuses, " | ") .. ")")
		eq(#replanPaused, 0, "on the first plan")
		check(cams.turned > 20, "the Follow camera was on (" .. cams.turned .. ")")
		eq(vkCount("keypress", 0x57), 0, "no keys, the game's own movement")
		cams.on = false
		toIdleEmpty()
		clear()
	end
end

section("an executor that says the phone's window isn't in front")
do
	-- (its keys go to no window: live in the PC's client with another window in front the character stood still, "stuck")
	M.windowActive = false
	toIdleEmpty()
	local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(8, 1, 8), Vector3.new(13, Y, 0))
	place(Vector3.new(-2, top(s) + G, 0), Vector3.xAxis)
	E.auto.target = Vector3.new(13, top(g), 0)
	statuses, replanPaused = {}, {}
	check(E.auto:start(), "started")
	local n = run(900)
	eq(E.auto.status, "Arrived", "arrives (" .. n .. " frames, " .. table.concat(statuses, " | ") .. ")")
	eq(vkCount("keypress", 0x57), 0, "no keys")
	toIdleEmpty()
	E.modes:request("create")
	M.steps(3)
	E.modes:request("unpause")
	M.steps(3)
	local p = Pilot.new(E)
	p:apply({ w = true, shiftLock = true }, 1 / 60)
	M.step(1 / 60)
	eq(p:shiftLocked(), true, "shift lock too")
	p:releaseAll()
	for _ = 1, 40 do p:apply({}, 1 / 60); M.step(1 / 60) end
	M.windowActive = true
	toIdleEmpty()
	clear()
end

section("shift lock on a phone")
do
	eq(E.auto:noLock(), false, "planned with: the game's camera script switches it")
	local lp = M.player
	lp.DevEnableMouseLock = false
	eq(E.auto:noLock(), true, "not in a game that turned it off")
	lp.DevEnableMouseLock = true
	local us = UserSettings():GetService("UserGameSettings")
	local mode = us.ControlMode
	us.ControlMode = Enum.ControlMode.Classic
	eq(E.auto:noLock(), false, "the player's own shift lock key setting is for a keyboard")
	us.ControlMode = mode
	-- (this mock's camera script has no lock controller: the character is turned with the camera all the same)
	E.modes:request("create")
	M.steps(3)
	E.modes:request("unpause")
	M.steps(3)
	local p = Pilot.new(E)
	local cmd = { w = true, shiftLock = true }
	eq(p:shiftLocked(), false, "off")
	p:apply(cmd, 1 / 60)
	M.step(1 / 60)
	eq(p:shiftLocked(), true, "on")
	eq(us.RotationType, Enum.RotationType.CameraRelative, "the character faces the camera")
	eq(vkCount("keypress", 0xA0), 0, "without the key")
	for _ = 1, 60 do p:apply(cmd, 1 / 60); M.step(1 / 60) end
	eq(p:shiftLocked(), true, "it stays on")
	p:releaseAll()
	for _ = 1, 40 do p:apply({}, 1 / 60); M.step(1 / 60) end
	eq(p:shiftLocked(), false, "off again")
	eq(us.RotationType, Enum.RotationType.MovementRelative, "the character turns with its walk again")
	toIdleEmpty()
end

section("switched through the game's lock controller where it has one")
do
	local n = 0
	local cs = E.cs
	local on = false
	local was = { cs.isShiftlocked, cs.shiftlockSwitch, cs.canShiftlock }
	cs.isShiftlocked = function() return on end
	cs.shiftlockSwitch = function() n = n + 1; on = not on end
	cs.canShiftlock = function() return true end
	local p = Pilot.new(E)
	for _ = 1, 60 do p:apply({ shiftLock = true }, 1 / 60) end
	eq(n, 1, "switched once")
	for _ = 1, 60 do p:apply({}, 1 / 60) end
	eq(n, 2, "and back once")
	cs.isShiftlocked, cs.shiftlockSwitch, cs.canShiftlock = was[1], was[2], was[3]
end
uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = false, true, nil
section("a PC")
do
	local p = Pilot.new(E)
	p:turn(CamPlan.dir(1), 1 / 60, Vector3.zero)
	workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 5, 0), Vector3.new(5, 5, 0))
	local was = workspace.CurrentCamera.CFrame.LookVector
	p:holdCamera(Vector3.zero)
	near((workspace.CurrentCamera.CFrame.LookVector - was).Magnitude, 0, 1e-9, "the camera isn't held there")
end
finish()
