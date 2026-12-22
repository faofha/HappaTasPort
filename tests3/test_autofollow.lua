-- needs: ui
-- ================================================================================================
-- TASpectrum 3.24, Auto Complete step 3: following in Create mode (world/autocomplete + world/auto/drive +
-- world/auto/pilot): Start enters Create, plans while paused, unpauses and drives the route with the pilot's keys at
-- 1x, records it as a normal TAS, plans again when the character drifts, and hands control back on Stop, the Pause
-- key, a key the user presses, a lost window, a respawn and Unload (headless; the game's controls and physics are a
-- small model in the test: W / A / S / D move along the camera at 16 studs/s, Space jumps, gravity, box floors,
-- LeftShift switches shift lock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local AC = __T3("world/autocomplete")
local folder = Instance.new("Folder")
folder.Name = "AutoFollowWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local function top(p) return p.Position.Y + p.Size.Y / 2 end
local G = E.trajectory:start(false).ground or 3
local LOCKED = "rbxasset://textures/MouseLockedCursor.png"

-- the game: the pilot's keys move the character (the camera's direction, or with shift lock the key directions around
-- it), Space jumps, gravity, landings on the folder's parts; LeftShift presses switch shift lock
local mdl = { vy = 0, onFloor = true, space = false, off = false, seen = 0 }
local function floorTop(pos, prevY)
	local best = nil
	for _, p in ipairs(folder:GetChildren()) do
		if p:IsA("BasePart") then
			local h, t = p.Size / 2, top(p)
			if math.abs(pos.X - p.Position.X) <= h.X + 0.5 and math.abs(pos.Z - p.Position.Z) <= h.Z + 0.5 and prevY - G >= t - 0.05 then
				if not best or t > best then best = t end
			end
		end
	end
	return best
end
M.physics = function(dt)
	for i = mdl.seen + 1, #M.inputLog do
		local e = M.inputLog[i]
		if e[1] == "keypress" and e[2] == 0xA0 then M.mouseIcon = (M.mouseIcon == LOCKED) and "" or LOCKED end
	end
	mdl.seen = #M.inputLog
	local hrp, hum = E.char.hrp, E.char.hum
	if mdl.off or not hrp or hrp.Anchored then return end
	local p = E.auto and E.auto.pilot
	local held = (p and p.held) or {}
	local l = workspace.CurrentCamera.CFrame.LookVector
	local move = Sim.keyDir(held.W, held.A, held.S, held.D, Vector3.new(l.X, 0, l.Z))
	local pos = hrp.Position
	if mdl.onFloor and held.Space and not mdl.space then
		mdl.vy, mdl.onFloor = 50 * Sim.JUMP_SCALE, false
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
	mdl.space = held.Space == true
	if not mdl.onFloor then mdl.vy = mdl.vy - 196.2 * dt end
	local np = pos + move * 16 * dt + Vector3.new(0, mdl.onFloor and 0 or mdl.vy * dt, 0)
	local t = floorTop(np, pos.Y + 0.01)
	if mdl.onFloor then
		if not t or math.abs(np.Y - (t + G)) > 0.05 then
			mdl.onFloor, mdl.vy = false, 0
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	elseif t and mdl.vy <= 0 and np.Y <= t + G then
		np = Vector3.new(np.X, t + G, np.Z)
		mdl.vy, mdl.onFloor = 0, true
		hum:ChangeState(Enum.HumanoidStateType.Running)
	end
	-- (PR 6: a part with TestKillAir kills on the first touch, the root still 1.2 - 2 studs over it, as live; the body's
	-- Touched event names it)
	if not mdl.onFloor and mdl.vy < 0 then
		for _, p in ipairs(folder:GetChildren()) do
			-- (3.43: passed through that height this frame, not only seen in it: a fall of ~0.8 a frame can step over it)
			if p:IsA("BasePart") and p:GetAttribute("TestKillAir") and np.Y - G - top(p) < 2 and pos.Y - G - top(p) > 1.2
				and math.abs(np.X - p.Position.X) <= p.Size.X / 2 and math.abs(np.Z - p.Position.Z) <= p.Size.Z / 2 then
				hrp.CFrame = CFrame.new(np)
				hum.Touched:Fire(p, hrp)
				hum.Health = 0
				hum:ChangeState(Enum.HumanoidStateType.Dead)
				hum.Died:Fire()
				mdl.off = true
				return
			end
		end
	end
	-- (PR 6: landing on a part with the TestKill attribute kills, like a kill brick)
	if mdl.onFloor then
		for _, p in ipairs(folder:GetChildren()) do
			if p:IsA("BasePart") and p:GetAttribute("TestKill") and math.abs(np.Y - G - top(p)) < 0.1
				and math.abs(np.X - p.Position.X) <= p.Size.X / 2 + 0.5 and math.abs(np.Z - p.Position.Z) <= p.Size.Z / 2 + 0.5 then
				hrp.CFrame = CFrame.new(np)
				hum.Health = 0
				hum:ChangeState(Enum.HumanoidStateType.Dead)
				hum.Died:Fire()
				mdl.off = true
				return
			end
		end
	end
	hum.FloorMaterial = mdl.onFloor and Enum.Material.Plastic or Enum.Material.Air
	local face = move.Magnitude > 0 and move or Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if face.Magnitude < 1e-6 then face = Vector3.new(0, 0, -1) end
	hrp.CFrame = CFrame.lookAt(np, np + face.Unit)
	hrp.AssemblyLinearVelocity = move * 16 + Vector3.new(0, mdl.vy, 0)
end
local function place(pos, look)
	E.char.hrp.CFrame = CFrame.lookAt(pos, pos + (look or Vector3.xAxis))
	E.char.hrp.AssemblyLinearVelocity = Vector3.zero
	mdl.vy, mdl.onFloor, mdl.space = 0, true, false
	-- (standing: Running on a floor, as Roblox reports it; the state left from an earlier fall read as in the air)
	E.char.hum:ChangeState(Enum.HumanoidStateType.Running)
	E.char.hum.FloorMaterial = Enum.Material.Plastic
	local cam = workspace.CurrentCamera
	cam.CFrame = CFrame.lookAt(pos + Vector3.new(0, 5, 0) - (look or Vector3.xAxis) * 12, pos + Vector3.new(0, 1.5, 0))
end
local statuses = {}
local replanPaused = {}
E.bus:on("autoStatus", function(t)
	statuses[#statuses + 1] = t
	if t:find("^Replanning") then replanPaused[#replanPaused + 1] = E.paused end
end)
local function saw(pat)
	for _, s in ipairs(statuses) do if s:find(pat) then return true end end
	return false
end
local function held()
	local p = E.auto.pilot
	return p and next(p.held) ~= nil
end
local function vkCount(kind, vk)
	local n = 0
	for _, e in ipairs(M.inputLog) do if e[1] == kind and e[2] == vk then n = n + 1 end end
	return n
end
-- runs frames until the run ends (or n frames); onFrame(i) each frame
local function run(n, onFrame)
	local i = 0
	while E.auto.running and i < (n or 900) do
		M.step(1 / 60)
		i = i + 1
		if onFrame then onFrame(i) end
	end
	return i
end
local function yaw(v) return math.deg(math.atan2(-v.X, -v.Z)) end
local function idle()
	if E.auto.running then E.auto:stopRun("Stopped") end
	E.modes:request("idle")
	M.steps(3)
end
local function toIdleEmpty()
	idle()
	E.modes:setRun({})
	M.steps(2)
end
M.windowActive = true
E.settings:set("windowGuarding", 1)

-- (S and G with a gap along +X)
local function jumpCourse(gap)
	local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(8, 1, 8), Vector3.new(8 + gap, Y, 0))
	return s, g
end

section("Start from Idle")
do
	toIdleEmpty()
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	E.settings:set("speedHack", 1)
	E.settings:set("speedHackSpeed", 0.5)
	statuses = {}
	local ok = E.auto:start()
	eq(ok, true, "started")
	eq(E.mode, 2, "in Create")
	eq(E.paused, true, "paused while planning")
	check(saw("Planning"), "status: planning")
	local worstTurn, lastYaw, wanted = 0, nil, {}
	local frames = run(900, function()
		local cam = workspace.CurrentCamera.CFrame.LookVector
		local yv = yaw(cam)
		if E.auto.following and not E.paused and lastYaw then
			local d = math.abs((yv - lastYaw + 180) % 360 - 180)
			if d > worstTurn then worstTurn = d end
		end
		lastYaw = yv
		if E.auto.following and not E.paused then wanted[#wanted + 1] = E.time.SH.Wanted() end
	end)
	check(saw("Following route"), "status: following")
	eq(E.auto.status, "Arrived", "arrives (" .. frames .. " frames, " .. table.concat(statuses, " | ") .. ")")
	eq(E.mode, 2, "still Create")
	eq(E.paused, true, "paused on the last frame")
	check(E.tl:count() > 30, "the run is recorded (" .. E.tl:count() .. " frames)")
	eq(held(), false, "no key held")
	check(worstTurn <= 6.01, "the camera turned at most 6 degrees a frame (" .. string.format("%.2f", worstTurn) .. ")")
	local all1 = #wanted > 0
	for _, w in ipairs(wanted) do if w ~= 1 then all1 = false end end
	check(all1, "1x while driving even with the speed hack set to 0.5")
	eq(E.autoDriving, false, "autoDriving off after")
	eq(E.time.SH.Wanted(), 0.5, "the speed hack setting is back")
	local pos = E.char.hrp.Position
	check(math.abs(pos.X - 14) < 1.5 and pos.Y > top(g), "standing at the target (" .. tostring(pos) .. ")")
	E.settings:set("speedHack", 0)
	E.auto.endPos = pos
end

section("Test plays it back")
do
	local endPos = E.auto.endPos
	mdl.off = true
	E.modes:request("test")
	local n = 0
	while E.mode == 3 and n < 600 do M.step(1 / 60); n = n + 1 end
	local pos = E.char.hrp.Position
	check(endPos and (pos - endPos).Magnitude < 1, "Test ends within a stud of where following ended (" .. tostring(pos) .. " vs " .. tostring(endPos) .. ")")
	mdl.off = false
	toIdleEmpty()
	clear()
end

section("an easy jump is run into")
do
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local released, takeoff = false, false
	run(900, function()
		local d = E.auto.drive
		if E.auto.following and d and d.index == 1 then
			if d.phase == "air" then takeoff = true end
			if not takeoff and (d.phase == "approach" or d.phase == "script") and E.auto.pilot.held.W == nil and not E.paused and E.char.hrp.Position.X > -1 then released = true end
		end
	end)
	eq(E.auto.status, "Arrived", "arrives")
	check(not released, "W never let go before the takeoff")
	toIdleEmpty()
	clear()
end

section("a tight jump lines up")
do
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	E.auto:start()
	local n = 0
	while E.auto.planning and n < 600 do M.step(1 / 60); n = n + 1 end
	-- (the jump marked tight by hand after planning, before following starts)
	if E.auto.drive then E.auto.drive.steps[1].tight = true; E.auto.drive:enter(1) end
	local lined = false
	run(900, function() if E.auto.drive and E.auto.drive.phase == "lineup" then lined = true end end)
	check(lined, "lined up")
	eq(E.auto.status, "Arrived", "arrives")
	toIdleEmpty()
	clear()
end

section("Start from Idle with a TAS")
do
	local s, g = jumpCourse(4)
	-- (a short recording that ends at x = -3)
	place(Vector3.new(-3, top(s) + G, 2))
	E.modes:request("create")
	M.steps(2)
	E.modes:request("unpause")
	M.steps(10)
	E.modes:request("pause")
	M.steps(2)
	local last = E.char.hrp.Position
	E.modes:request("idle")
	M.steps(2)
	place(Vector3.new(2, top(s) + G, -2))
	E.auto.target = Vector3.new(14, top(g), 0)
	E.auto:start()
	local n = 0
	while E.auto.planning and n < 600 do M.step(1 / 60); n = n + 1 end
	local sp = E.auto.startPos
	check(sp and (Vector3.new(sp.X, 0, sp.Z) - Vector3.new(last.X, 0, last.Z)).Magnitude < 0.1,
		"planned from the run's last frame, not where Idle left the character (" .. tostring(sp) .. " vs " .. tostring(last) .. ")")
	run(900)
	eq(E.auto.status, "Arrived", "arrives")
	toIdleEmpty()
	clear()
end

section("the line shows the rest of the route")
do
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	E.auto:start()
	local jumpShown, jumpAfter = 0, nil
	run(900, function()
		local d = E.auto.drive
		local draw = E.auto.draw
		if d and draw then
			if d.index == 1 then jumpShown = math.max(jumpShown, draw.shown.autoJump or 0) end
			if d.index == 2 and jumpAfter == nil then jumpAfter = draw.shown.autoJump or 0 end
		end
	end)
	check(jumpShown > 0, "the jump drawn while it is ahead")
	eq(jumpAfter, 0, "gone once it is done")
	toIdleEmpty()
	clear()
end

section("drift -> replan")
do
	local s = part("S", Vector3.new(60, 1, 30), Vector3.new(0, Y, 0))
	place(Vector3.new(-20, top(s) + G, 0))
	E.auto.target = Vector3.new(20, top(s), 0)
	statuses = {}
	E.auto:start()
	local pushed = false
	replanPaused = {}
	run(1200, function()
		if E.auto.following and not E.paused and not pushed and E.char.hrp.Position.X > -10 then
			E.char.hrp.CFrame = E.char.hrp.CFrame + Vector3.new(0, 0, 5)
			pushed = true

		end
	end)
	check(saw("^Replanning: drifted off the route"), "replanned (" .. table.concat(statuses, " | ") .. ")")
	eq(replanPaused[1], true, "paused while it plans again (nothing recorded meanwhile)")
	eq(E.auto.status, "Arrived", "and arrives")
	toIdleEmpty()
	clear()
end

-- (a long walk to stop in the middle of)
local function longWalk()
	local s = part("S", Vector3.new(80, 1, 20), Vector3.new(0, Y, 0))
	place(Vector3.new(-35, top(s) + G, 0))
	E.auto.target = Vector3.new(35, top(s), 0)
	M.inputLog = {}
	mdl.seen = 0
	E.auto:start()
	local n = 0
	while E.auto.running and not (E.auto.following and not E.paused and E.auto.pilot.held.W) and n < 600 do M.step(1 / 60); n = n + 1 end
	M.steps(5)
	return s
end

section("Stop and the Pause key")
do
	longWalk()
	check(E.auto.following and E.auto.pilot.held.W == true, "walking")
	E.auto:stopRun("Stopped")
	eq(E.auto.running, false, "stopped")
	eq(E.paused, true, "Create paused")
	eq(held(), false, "keys released")
	check(vkCount("keyrelease", 0x57) >= 1, "W released for real")
	eq(E.auto.status, "Stopped", "status")
	toIdleEmpty()
	clear()
	longWalk()
	E.modes:request("pause")
	M.step(1 / 60)
	eq(E.auto.running, false, "someone paused: following ends")
	eq(held(), false, "keys released")
	eq(E.auto.status, "Stopped", "status")
	toIdleEmpty()
	clear()
end

section("a key the user pressed")
do
	longWalk()
	-- (3.42: the menu key opens the menu, the run goes on)
	local menu = Enum.KeyCode[E.controls:get("menu")] or Enum.KeyCode.M
	M.pressKey(menu); M.releaseKey(menu)
	M.step(1 / 60)
	eq(E.auto.running, true, "the menu key: still running")
	local rows = E.auto:debugRows()
	check(rows[2][2]:find("walk") ~= nil, "debug: the move (" .. tostring(rows[2][2]) .. ")")
	check(rows[3][2]:find("W") ~= nil or rows[3][2]:find("A") ~= nil or rows[3][2]:find("S") ~= nil or rows[3][2]:find("D") ~= nil,
		"debug: the keys held (" .. tostring(rows[3][2]) .. ")")
	check(rows[1][2]:find("Walk") ~= nil or rows[1][2]:find("Travel") ~= nil, "debug: doing (" .. tostring(rows[1][2]) .. ")")
	M.pressKey(Enum.KeyCode.K); M.releaseKey(Enum.KeyCode.K)
	M.step(1 / 60)
	eq(E.auto.running, false, "stopped")
	eq(E.auto.status, "Stopped: you pressed a key", "status")
	eq(E.paused, true, "paused")
	eq(held(), false, "keys released")
	toIdleEmpty()
	clear()
end

section("window lost and back")
do
	longWalk()
	M.windowActive = false
	M.steps(3)
	eq(E.auto.running, true, "still running")
	eq(E.paused, true, "paused while the window is away")
	eq(held(), false, "keys released")
	eq(E.auto.status, "Waiting for the Roblox window", "status")
	M.windowActive = true
	run(1200)
	eq(E.auto.status, "Arrived", "goes on and arrives")
	toIdleEmpty()
	clear()
end

section("respawn")
do
	longWalk()
	local old = E.char.model
	E.char.model = Instance.new("Model")
	M.step(1 / 60)
	E.char.model = old
	eq(E.auto.running, false, "stopped")
	eq(E.auto.status, "Character changed", "status")
	eq(held(), false, "keys released")
	toIdleEmpty()
	clear()
end

section("a shift-lock wrap")
do
	local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 8), Vector3.new(3, Y, 0))
	part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
	part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
	part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
	part("Front", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, 4.5)) -- (3.44: no way round B2's outer end in the air)
	place(Vector3.new(-4.5, top(a) + G, 1.6))
	E.auto.target = Vector3.new(4.5, top(b), 1.6)
	M.mouseIcon = ""
	M.inputLog = {}
	mdl.seen = 0
	statuses = {}
	E.auto:start()
	local lockedSeen = false
	run(1200, function() if M.mouseIcon == LOCKED then lockedSeen = true end end)
	local lockStep = false
	for _, st in ipairs(E.auto.route and E.auto.route.steps or {}) do
		local r = st.recipes and st.recipes[st.index]
		if r and r.lock then lockStep = true end
	end
	check(lockStep, "the route uses a shift-lock wrap")
	check(lockedSeen, "shift lock turned on")
	eq(M.mouseIcon, "", "and off again after")
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | ") .. ")")
	toIdleEmpty()
	clear()
end

section("a shift-lock wrap as the last move: shift lock off before Arrived (live 3.24)")
do
	local Floors, Moves = __T3("world/auto/floors"), __T3("world/auto/moves")
	local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-4, Y, 0))
	local b = part("B", Vector3.new(6, 1, 8), Vector3.new(4, Y, 0))
	part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6))
	part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2))
	part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
	part("Front", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, 4.5)) -- (3.44: no way round B2's outer end in the air)
	place(Vector3.new(-5, top(a) + G, 0))
	M.mouseIcon = ""
	local body = E.trajectory:start(false)
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	local step = Moves.link(fa, fb, fa.c, body)
	step.kind = "jump"
	check(Moves.check(step, body, E.trajectory:world()) ~= nil, "a shift-lock wrap through the slot")
	step.tight = true
	statuses = {}
	E.modes:request("create")
	M.steps(2)
	if not E.paused then E.modes:request("pause"); M.steps(2) end
	local A = E.auto
	A.target = Vector3.new(5, top(b), 0)
	A.running, E.autoDriving, A.replans, A.body = true, true, 0, body
	A.route = { reached = true, steps = { step } }
	A:publish()
	A:follow()
	local lockedSeen = false
	run(1200, function() if M.mouseIcon == LOCKED then lockedSeen = true end end)
	check(lockedSeen, "shift lock turned on")
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | ") .. ")")
	eq(M.mouseIcon, "", "shift lock off at the end")
	local n = E.tl:count()
	eq(n > 0 and E.tl:get("ShiftLock", n, 1), 0, "the run's last frame has shift lock off")
	toIdleEmpty()
	clear()
end

section("an error in the follow handler (review)")
do
	longWalk()
	check(E.auto.pilot.held.W == true, "walking")
	local d = E.auto.drive
	d.update = function() error("boom (test)") end
	M.step(1 / 60)
	eq(E.auto.running, false, "stopped at the first error")
	eq(held(), false, "keys released")
	eq(E.autoDriving, false, "the speed hack is back")
	eq(E.auto.status, "Following failed", "status")
	toIdleEmpty()
	clear()
end

section("a user unpause while waiting for the window (review)")
do
	longWalk()
	M.windowActive = false
	M.steps(2)
	eq(E.auto.status, "Waiting for the Roblox window", "waiting")
	M.windowActive = true
	E.modes:request("unpause") -- (the click that focused Roblox reached the Pause / Unpause control)
	M.steps(3)
	eq(E.auto.running, true, "still following")
	E.modes:request("pause")
	M.step(1 / 60)
	eq(E.auto.running, false, "a later pause still hands control back")
	eq(E.auto.status, "Stopped", "status")
	toIdleEmpty()
	clear()
end

section("death (review)")
do
	longWalk()
	E.char.hum.Health = 0
	M.step(1 / 60)
	-- (3.33: it waits for the respawn to go back before the death; none within RESPAWN_WAIT s: it stops)
	eq(E.auto.running, true, "waits for the respawn")
	check(E.auto.status:find("going back") ~= nil, "status: " .. E.auto.status)
	eq(held(), false, "keys let go")
	for _ = 1, 60 * 21 do M.step(1 / 60) end
	eq(E.auto.running, false, "stopped")
	eq(E.auto.status, "Character died", "status")
	eq(held(), false, "keys released")
	E.char.hum.Health = 100
	toIdleEmpty()
	clear()
end

section("a run ended without a pause (Unload, Idle) in the middle of a shift-lock move turns shift lock off (review)")
do
	longWalk()
	local switched = 0
	local cs = E.cs
	local orig = cs.shiftlockSwitch
	cs.shiftlockSwitch = function() switched = switched + 1; M.mouseIcon = "" end
	E.auto.lockedByRun = true
	M.mouseIcon = LOCKED
	E.auto:stopRun("Stopped", true)
	local n = switched
	cs.shiftlockSwitch = orig
	eq(n, 1, "switched off through the camera script")
	eq(M.mouseIcon, "", "shift lock off")
	toIdleEmpty()
	clear()
end

-- (PR 6) a start floor, a goal 30 studs on, a stepping stone straight between them (cheapest) and one off to the side
local function deathCourse(stoneName, kills, withSide)
	local a = part("A", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0))
	local stone = part(stoneName, Vector3.new(6, 1, 6), Vector3.new(15, Y, 0))
	if kills then stone:SetAttribute("TestKill", true) end
	local side = withSide and part("Side", Vector3.new(6, 1, 6), Vector3.new(15, Y, 9)) or nil
	local g = part("Goal", Vector3.new(10, 1, 10), Vector3.new(30, Y, 0))
	place(Vector3.new(0, top(a) + G, 0))
	E.auto.target = Vector3.new(30, top(g), 0)
	return a, stone, side, g
end
-- runs the route; 20 frames after a death Roblox respawns the character at the start floor
local function runWithRespawns(n, spawnAt)
	local dead, deaths = 0, 0
	run(n, function()
		local hum = E.char.hum
		if hum and hum.Health <= 0 then
			dead = dead + 1
			if dead == 20 then
				deaths = deaths + 1
				local old = M.player.Character
				local ch = M.makeCharacter(spawnAt)
				ch.Parent = workspace
				M.player.Character = ch
				if old then old:Destroy() end
				M.player.CharacterAdded:Fire(ch)
				mdl.off, mdl.vy, mdl.onFloor, mdl.space = false, 0, true, false
				dead = 0
			end
		end
	end)
	return deaths
end
local function tasDeaths()
	local n = 0
	for i = 1, E.tl:count() do if E.tl:getList("Died", i) then n = n + 1 end end
	return n
end

for _, rd in ipairs({ 1, 0 }) do
	section("a death on a part: back before it, the part remembered, a way round it; the TAS keeps no death (PR 6, Record Death " .. rd .. ")")
	do
		E.settings:set("recordDeath", rd)
		local a, stone = deathCourse("Pad", true, true)
		statuses = {}
		E.auto:start()
		local deaths = runWithRespawns(4000, Vector3.new(0, top(a) + G, 0))
		eq(deaths, 1, "died once")
		check(saw("^Died on Pad"), "said where it died (" .. table.concat(statuses, " | ") .. ")")
		eq(E.auto.status, "Arrived", "arrives")
		eq(E.auto.danger and E.auto.danger:isKiller(stone), true, "the part is remembered as a killer")
		eq(tasDeaths(), 0, "no death in the TAS")
		local pos = E.char.hrp.Position
		check(math.abs(pos.X - 30) < 1.5, "at the target (" .. tostring(pos) .. ")")
		E.settings:set("recordDeath", 1)
		toIdleEmpty()
		clear()
	end
end

section("a part that kills on the first touch, before the body stands on it: named by the touch (PR 6, live)")
do
	local a, stone = deathCourse("Pad", false, true)
	stone:SetAttribute("TestKillAir", true)
	statuses = {}
	E.auto:start()
	local deaths = runWithRespawns(4000, Vector3.new(0, top(a) + G, 0))
	eq(deaths, 1, "died once")
	check(saw("^Died on Pad"), "named the part (" .. table.concat(statuses, " | ") .. ")")
	eq(E.auto.status, "Arrived", "arrives")
	eq(tasDeaths(), 0, "no death in the TAS")
	toIdleEmpty()
	clear()
end

section("a part named like a kill brick is avoided while there is another way (PR 6)")
do
	local _, stone = deathCourse("KillBrick", false, true)
	statuses = {}
	local onStone = 0
	E.auto:start()
	run(3000, function()
		local p = E.char.hrp.Position
		if math.abs(p.X - 15) <= 3.5 and math.abs(p.Z) <= 3.5 and math.abs(p.Y - G - top(stone)) < 0.1 then onStone = onStone + 1 end
	end)
	eq(E.auto.status, "Arrived", "arrives")
	eq(onStone, 0, "never stood on it")
	toIdleEmpty()
	clear()
end

section("... and used when it is the only way (PR 6)")
do
	deathCourse("KillBrick", false, false)
	statuses = {}
	E.auto:start()
	run(3000)
	check(saw("look dangerous"), "said so (" .. table.concat(statuses, " | ") .. ")")
	eq(E.auto.status, "Arrived", "arrives over it")
	toIdleEmpty()
	clear()
end

section("a phone: following by Humanoid:Move, two taps stop it (PR 1)")
do
	local uis = M.services.UserInputService
	uis.PreferredInput = Enum.PreferredInput.Touch
	local lines = {}
	local off = E.bus:on("status", function(t) lines[#lines + 1] = tostring(t) end)
	local moves = M.moveCalls
	longWalk()
	check(E.auto.following and E.auto.pilot.held.W == true, "walking")
	eq(vkCount("keypress", 0x57), 0, "no W key press")
	check(M.moveCalls > moves, "Humanoid:Move used")
	local said = false
	for _, l in ipairs(lines) do if l == "Tap the screen twice to stop" then said = true end end
	check(said, "says how to stop")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.running, true, "one tap doesn't stop")
	eq(lines[#lines], "Tap again to stop", "it asks")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.running, false, "two taps stop")
	eq(E.auto.status, "Cancelled", "status")
	eq(lines[#lines], "Cancelled", "on the status line too")
	eq(E.char.hum.MoveDirection, Vector3.zero, "no move left")
	uis.PreferredInput = nil
	if type(off) == "function" then off() end
	toIdleEmpty()
	clear()
end

section("a missed landing is rewound and tried again: the TAS keeps no failed try (PR 2)")
do
	local s, g = jumpCourse(4)
	local low = part("Low", Vector3.new(40, 1, 40), Vector3.new(6, Y - 20, 0))
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local nudged, lined = false, false
	run(1500, function()
		local d = E.auto.drive
		if not nudged and E.auto.following and not E.paused and d and d.phase == "air" then
			E.char.hrp.CFrame = E.char.hrp.CFrame + Vector3.new(0, 0, 8) -- (knocked sideways in the air: lands on Low)
			nudged = true
		end
		if nudged and d and d.phase == "lineup" then lined = true end
	end)
	check(saw("^Retrying: missed the landing"), "retried (" .. table.concat(statuses, " | ") .. ")")
	check(not saw("^Replanning"), "no new plan needed")
	check(lined, "lined up for the retry")
	eq(E.auto.status, "Arrived", "arrives")
	-- (the run played back: never down on Low)
	mdl.off = true
	E.modes:request("test")
	local n, lowest = 0, math.huge
	while E.mode == 3 and n < 900 do
		M.step(1 / 60); n = n + 1
		lowest = math.min(lowest, E.char.hrp.Position.Y)
	end
	mdl.off = false
	check(lowest > top(low) + G + 5, "the TAS never goes down to the lower floor (lowest " .. string.format("%.2f", lowest) .. ")")
	low:Destroy()
	toIdleEmpty()
	clear()
end

section("a move that always fails: retry, plan again, then stop rewound (PR 2)")
do
	local s, g = jumpCourse(4)
	local low = part("Low", Vector3.new(40, 1, 40), Vector3.new(6, Y - 20, 0))
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	local AC2 = __T3("world/autocomplete")
	local maxR = AC2.MAX_REPLANS
	AC2.MAX_REPLANS = 100 -- (only the watchdog can stop it)
	E.auto:start()
	local lastAir = false
	run(6000, function()
		local d = E.auto.drive
		local air = E.auto.following and not E.paused and d and d.phase == "air"
		if air and not lastAir then E.char.hrp.CFrame = E.char.hrp.CFrame + Vector3.new(0, 0, 8) end
		lastAir = air
	end)
	AC2.MAX_REPLANS = maxR
	check(saw("^Retrying"), "retried")
	check(saw("^Replanning"), "then planned again")
	eq(E.auto.status, "Stuck: too many tries (missed the landing)", "the watchdog stops it")
	eq(E.auto.running, false, "stopped")
	local y = E.char.hrp.Position.Y
	check(y > top(s), "left on the start floor, not down below (y " .. string.format("%.2f", y) .. ")")
	low:Destroy()
	toIdleEmpty()
	clear()
end

section("a far target is planned piece by piece (PR 3)")
do
	local AC3 = __T3("world/autocomplete")
	local s = part("Long", Vector3.new(460, 1, 12), Vector3.new(220, Y, 0))
	local g = part("End", Vector3.new(8, 1, 8), Vector3.new(462, Y, 0))
	place(Vector3.new(0, top(s) + G, 0))
	E.auto.target = Vector3.new(462, top(g), 0)
	statuses = {}
	local widest = 0
	E.auto:start()
	run(4000, function()
		local bx = E.auto.box
		if bx then widest = math.max(widest, (bx.hi - bx.lo).X) end
	end)
	check(saw("^Planning the next piece"), "planned again on the way (" .. table.concat(statuses, " | ") .. ")")
	eq(E.auto.status, "Arrived", "arrives")
	local pos = E.char.hrp.Position
	check(math.abs(pos.X - 462) < 1.5, "at the far target (" .. tostring(pos) .. ")")
	check(widest > 0 and widest <= AC3.SEGMENT + 2 * AC3.MARGIN + 1, "each scan stays small (" .. widest .. " studs wide)")
	toIdleEmpty()
	clear()
end

section("a far target with no way on: stops once a piece gets no closer (PR 3)")
do
	local s = part("Short", Vector3.new(300, 1, 12), Vector3.new(150, Y, 0))
	place(Vector3.new(0, top(s) + G, 0))
	E.auto.target = Vector3.new(600, top(s), 0)
	statuses = {}
	E.auto:start()
	run(4000)
	check(saw("^Planning the next piece"), "went as far as it could first")
	check(E.auto.status:find("^No way found") ~= nil, "then stops: " .. tostring(E.auto.status))
	eq(E.auto.running, false, "stopped")
	local pos = E.char.hrp.Position
	check(pos.X > 250, "at the far end of the floor (" .. tostring(pos) .. ")")
	toIdleEmpty()
	clear()
end

section("a search that runs too long follows the best part found so far (PR 4)")
do
	local Route4 = __T3("world/auto/route")
	local floors = {}
	for i = 0, 5 do floors[#floors + 1] = part("Step" .. i, Vector3.new(10, 1, 10), Vector3.new(i * 15, Y, 0)) end
	place(Vector3.new(0, top(floors[1]) + G, 0))
	E.auto.target = Vector3.new(75, top(floors[6]), 0)
	statuses = {}
	local limit0, step0 = Route4.TIME_LIMIT, M.clockStep
	Route4.TIME_LIMIT = 0.03
	M.clockStep = 1e-4
	E.auto:start()
	run(6000)
	Route4.TIME_LIMIT, M.clockStep = limit0, step0
	check(saw("part of the way"), "a part of the way was followed (" .. table.concat(statuses, " | ") .. ")")
	check(saw("^Planning the next piece"), "then planned again from there")
	eq(E.auto.status, "Arrived", "arrives")
	local pos = E.char.hrp.Position
	check(math.abs(pos.X - 75) < 1.5, "at the target (" .. tostring(pos) .. ")")
	toIdleEmpty()
	clear()
end

section("Unload")
do
	longWalk()
	check(E.auto.pilot.held.W == true, "walking")
	local h = getgenv().__TASpectrum
	local before = vkCount("keyrelease", 0x57)
	h.Unload()
	M.steps(3)
	check(vkCount("keyrelease", 0x57) > before, "W released on Unload")
	eq(E.autoDriving, false, "autoDriving off")
end

finish()
