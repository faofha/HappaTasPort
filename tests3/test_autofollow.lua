-- needs: ui follow
-- ================================================================================================
-- TASpectrum 3.24, Auto Complete step 3: following in Create mode (world/autocomplete + world/auto/drive +
-- world/auto/pilot): Start enters Create, plans while paused, unpauses and drives the route with the pilot's keys at
-- 1x, records it as a normal TAS, plans again when the character drifts, and hands control back on Stop, the Pause
-- key, a key the user presses, a lost window, a respawn and Unload (headless; the game's controls and physics are a
-- small model in the test: W / A / S / D move along the camera at 16 studs/s, Space jumps, gravity, box floors,
-- LeftShift switches shift lock)
-- ================================================================================================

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
	local said = {}
	local off = E.bus:on("status", function(x) said[#said + 1] = tostring(x) end)
	M.pressKey(Enum.KeyCode.K); M.releaseKey(Enum.KeyCode.K)
	M.step(1 / 60)
	eq(E.auto.running, true, "(3.5) the first key only asks")
	eq(said[#said], "Cancel Pathfinder? Press again to confirm", "in words")
	M.pressKey(Enum.KeyCode.K); M.releaseKey(Enum.KeyCode.K)
	M.step(1 / 60)
	if type(off) == "function" then off() end
	eq(E.auto.running, false, "the second stops it")
	eq(E.auto.status, "Cancelled", "status")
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

section("window lost: goes on by hand (3.5)")
do
	local can = E.cs.canShiftlock
	E.cs.canShiftlock = function() return true end
	longWalk()
	M.windowActive = false
	M.steps(3)
	eq(E.paused, false, "not paused")
	check(held(), "still walking")
	-- (the click that brings Roblox back in front isn't the Pause click)
	M.windowActive = true
	E.auto.uis.WindowFocused:Fire()
	local mouse = M.mouse
	M.mouse = Vector2.new(1100, 1000)
	eq(E.inputs:overOwnUI(), false, "not over a window of ours")
	M.click(1, false)
	M.mouse = mouse
	M.step(1 / 60)
	eq(E.auto.running, true, "a click back into the window doesn't stop it")
	run(1200)
	eq(E.auto.status, "Arrived", "arrives")
	E.cs.canShiftlock = can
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
	M.mouseIcon = ""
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
	-- (3.5: shift lock that was on before the run is the user's: it stays on)
	toIdleEmpty()
	clear()
	M.mouseIcon = LOCKED
	longWalk()
	switched = 0
	cs.shiftlockSwitch = function() switched = switched + 1; M.mouseIcon = "" end
	E.auto.lockedByRun = true
	E.auto:stopRun("Stopped", true)
	cs.shiftlockSwitch = orig
	eq(switched, 0, "on before the run: left on")
	eq(M.mouseIcon, LOCKED, "still on")
	M.mouseIcon = ""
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
local function runWithRespawns(n, spawnAt, onDeath)
	local dead, deaths = 0, 0
	run(n, function()
		local hum = E.char.hum
		if hum and hum.Health <= 0 then
			dead = dead + 1
			if dead == 1 and onDeath then onDeath() end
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

-- (the stone is one of the EToH kit's damage bricks)
local function kitBrick(p, kind)
	local c = Instance.new("Configuration")
	c.Name = "DamageBrickConfiguration"
	c:SetAttribute("Type", kind)
	c.Parent = p
end

section("over a kit's kill brick: healed first, paused, then on (3.5)")
do
	local _, stone = deathCourse("Part", false, false)
	kitBrick(stone, "kills")
	statuses = {}
	local hum = E.char.hum
	hum.MaxHealth, hum.Health = 100, 8
	E.auto:start()
	local pausedLow, moved, x0 = 0, 0, E.char.hrp.Position.X
	run(4000, function()
		if hum.Health < 25 and E.auto.following then
			if E.paused then pausedLow = pausedLow + 1 end
			if math.abs(E.char.hrp.Position.X - x0) > 0.5 then moved = moved + 1 end
		end
		if hum.Health < 100 then hum.Health = hum.Health + 0.05 end -- (as the game heals it)
	end)
	check(pausedLow > 100 and moved == 0, "waits where it is, paused (" .. pausedLow .. " frames, moved in " .. moved .. ")")
	check(saw("^Healing first: 8 / %d%d"), "says so (" .. table.concat(statuses, " | "):sub(1, 200) .. ")")
	eq(E.auto.status, "Arrived", "arrives over the brick")
	check(not saw("look dangerous"), "no second plan for it")
	toIdleEmpty()
	clear()
	-- (enough health: no wait)
	_, stone = deathCourse("Part", false, false)
	kitBrick(stone, "kills")
	statuses = {}
	hum.Health = 60
	E.auto:start()
	run(3000)
	check(not saw("Healing"), "with enough health it goes at once")
	eq(E.auto.status, "Arrived", "arrives")
	toIdleEmpty()
	clear()
	-- (a game that doesn't heal: not for ever)
	_, stone = deathCourse("Part", false, false)
	kitBrick(stone, "kills")
	statuses = {}
	hum.Health = 12
	E.auto:start()
	run(4000)
	check(saw("Healing first: 12 / %d%d"), "waits a little")
	eq(E.auto.status, "Arrived", "goes on when nothing heals")
	eq(E.auto.noHeal, true, "and knows it from then on")
	hum.Health = 100
	toIdleEmpty()
	clear()
end

section("landed at the edge and slid off: the jump again, not the walk after it (3.5)")
do
	local s = part("S", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
	local g = part("G", Vector3.new(8, 1, 2), Vector3.new(13, Y, 0))
	place(Vector3.new(0, top(s) + G, 0))
	E.auto.target = Vector3.new(15.5, top(g), 0)
	statuses = {}
	E.auto:start()
	local pushed, back, x1 = 0, nil, nil
	run(3000, function()
		local d = E.auto.drive
		if d and pushed < 8 and d.index == #d.steps and #d.steps >= 2 then
			-- (over the edge as it lands, and kept there till it falls)
			pushed = pushed + 1
			local c = E.char.hrp.CFrame
			E.char.hrp.CFrame = c + Vector3.new(0, 0, 2.5 - c.Z)
		elseif pushed == 8 and E.auto.following and not back and saw("^Retrying: fell") and not E.paused then
			back = E.char.hrp.Position
		end
	end)
	check(back ~= nil and back.X < 5, "back on the platform it jumped from (" .. tostring(back) .. ")")
	eq(E.auto.status, "Arrived", "arrives the second time (" .. table.concat(statuses, " | "):sub(1, 260) .. ")")
	near(E.char.hrp.Position.Y, top(g) + G, 0.1, "standing there")
	toIdleEmpty()
	clear()
end

section("hardly any health left on the way over kill bricks: stands still on one till it is healed (3.5)")
do
	local a = part("A", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0))
	local s1 = part("Part", Vector3.new(4, 1, 4), Vector3.new(13, Y, 0))
	local s2 = part("Part", Vector3.new(4, 1, 4), Vector3.new(24, Y, 0))
	local g = part("Goal", Vector3.new(10, 1, 10), Vector3.new(37, Y, 0))
	kitBrick(s1, "kills")
	kitBrick(s2, "kills")
	place(Vector3.new(0, top(a) + G, 0))
	E.auto.target = Vector3.new(37, top(g), 0)
	statuses = {}
	local hum = E.char.hum
	hum.MaxHealth, hum.Health = 100, 100
	local hit, stood, far = false, 0, 0
	E.auto:start()
	run(5000, function()
		local p = E.char.hrp.Position
		if not hit and math.abs(p.X - 13) < 2.5 and math.abs(p.Y - G - top(s1)) < 0.05 then hit = true hum.Health = 12 end
		if hit and hum.Health < 30 then
			if E.paused then stood = stood + 1 end
			far = math.max(far, p.X - 13)
		end
		if hum.Health < 100 then hum.Health = hum.Health + 0.1 end
	end)
	check(hit and stood > 60 and far < 3, "paused on the first one (" .. stood .. " frames, " .. far .. " studs on)")
	check(saw("^Healing first: 1%d / %d%d"), "says so (" .. table.concat(statuses, " | "):sub(1, 260) .. ")")
	eq(E.auto.status, "Arrived", "then on over the second")
	hum.Health = 100
	toIdleEmpty()
	clear()
end

-- (A, a kill brick, B, a kill brick, Goal: in a row along +X)
local function brickCourse()
	local a = part("A", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0))
	local k1 = part("K1", Vector3.new(4, 1, 4), Vector3.new(13, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(25, Y, 0))
	local k2 = part("K2", Vector3.new(4, 1, 4), Vector3.new(37, Y, 0))
	local g = part("Goal", Vector3.new(10, 1, 10), Vector3.new(50, Y, 0))
	kitBrick(k1, "kills")
	kitBrick(k2, "kills")
	place(Vector3.new(0, top(a) + G, 0))
	E.auto.target = Vector3.new(50, top(g), 0)
	return a, k1, b, k2, g
end
local function over(p, q) return math.abs(q.X - p.Position.X) <= p.Size.X / 2 + 0.5 and math.abs(q.Z - p.Position.Z) <= p.Size.Z / 2 + 0.5 end

section("the health the run itself has: what its frames lose, healed at the game's pace, a pause's healing not in it (3.5)")
do
	local a, k1, b, k2 = brickCourse()
	statuses = {}
	local hum = E.char.hum
	hum.MaxHealth, hum.Health = 100, 100
	local on1, still, pausedOnB, n0 = false, 0, 0, nil
	local wasPaused, again, onBrick, rested, lined = false, 0, 0, false, nil
	E.auto:start()
	run(8000, function()
		local p = E.char.hrp.Position
		-- (healed in a pause on the brick: going on, the game takes 5 more for it once. A replay has no pause there)
		if wasPaused and not E.paused and over(k1, p) and mdl.onFloor and E.mode == 2 then again = again + 1 hum.Health = hum.Health - 5 end
		wasPaused = E.paused or (wasPaused and not mdl.onFloor)
		local d = E.auto.drive
		local st = d and d.steps[d.index]
		if on1 and st and st.from and st.from.part == k1 and E.auto:restNeeded() then onBrick = onBrick + 1 end
		if E.auto.restT then rested = true elseif rested and lined == nil and d then lined = d.tightNow end
		if not on1 and over(k1, p) and math.abs(p.Y - G - top(k1)) < 0.05 then on1 = true hum.Health = 3 end
		if over(b, p) and mdl.onFloor then
			if E.paused then pausedOnB = pausedOnB + 1 else still = still + 1 end
		end
		-- (the test's game heals fast: the character is well again long before the run is)
		if on1 and hum.Health < 100 then hum.Health = math.min(100, hum.Health + 1) end
	end)
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | "):sub(1, 300) .. ")")
	check(still > 60 * 5 and still < 60 * 20, "waits on the safe platform between them with the recording on (" .. still .. " frames)")
	eq(pausedOnB, 0, "not paused: a replay needs the time too")
	check(saw("^Resting"), "says so")
	-- (what the run has left at its end: 100 - 92, healed 1 a second)
	local h = E.auto:runHealth()
	local tEnd = E.tl:get("TotalTime", E.tl:count(), 1)
	local hits = E.auto.hits
	eq(again, 1, "(touched again after the pause on it)")
	eq(#hits, 1, "one hit, the pause's own isn't the run's")
	eq(onBrick, 0, "no resting on a brick")
	eq(lined, true, "from a standstill: lined up for the next jump")
	-- (hits kept from another run, its frames at other times: none of this one's)
	E.auto.hits = { { n = hits[1].n, t = hits[1].t + 1, loss = 7 }, hits[1] }
	E.auto:keepHits(E.tl:count())
	check(#E.auto.hits == 1 and E.auto.hits[1] == hits[1], "another run's hits are dropped")
	hits = E.auto.hits
	near(hits[1].loss, 97, 1.01, "of 97 (the test heals 1 in the same frame)")
	eq(E.auto.noHeal, false, "a game that heals")
	near(h, 100 - hits[1].loss + (tEnd - hits[1].t), 0.01, "the run's health at the end (" .. h .. ")")
	-- (rewound: the hits on the frames cut are gone)
	E.auto:rewindTo(hits[1].n - 5)
	eq(#E.auto.hits, 0, "rewound before it: it never happened")
	eq(E.auto:runHealth(), 100, "full")
	toIdleEmpty()
	clear()
end

section("a game that heals nobody: rested a few seconds, then on, and never again (3.5)")
do
	local a, k1, b, k2 = brickCourse()
	statuses = {}
	local hum = E.char.hum
	hum.MaxHealth, hum.Health = 100, 100
	local on1, still = false, 0
	E.auto:start()
	run(8000, function()
		local p = E.char.hrp.Position
		if not on1 and over(k1, p) and math.abs(p.Y - G - top(k1)) < 0.05 then on1 = true hum.Health = 12 end
		if over(b, p) and mdl.onFloor and not E.paused then still = still + 1 end
	end)
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | "):sub(1, 300) .. ")")
	check(saw("^Resting"), "rests at first")
	eq(E.auto.noHeal, true, "nothing healed: known now")
	check(still > 60 * 4 and still < 60 * 8, "no longer than it takes to know that (" .. still .. " frames)")
	eq(E.auto:restNeeded(), nil, "and never again")
	hum.Health = 100
	toIdleEmpty()
	clear()
end

-- (late: the last hit comes this many frames after the touch, on the safe platform B behind it already)
for _, late in ipairs({ 0, 12 }) do
	section("a stretch that cost more than thought: back to the last safe platform, rested there first (3.5)"
		.. (late > 0 and ", its last hit only felt on the next one" or ""))
	-- (P, K0, A, K1, K2, Goal along +X; landing on K0 costs 30, on K1 and K2 40 each)
	local p0 = part("P", Vector3.new(10, 1, 10), Vector3.new(0, Y, 0))
	local k0 = part("K0", Vector3.new(4, 1, 4), Vector3.new(13, Y, 0))
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(25, Y, 0))
	local k1 = part("K1", Vector3.new(4, 1, 4), Vector3.new(37, Y, 0))
	local k2 = part("K2", Vector3.new(4, 1, 4), Vector3.new(48, Y, 0))
	local b = late > 0 and part("B", Vector3.new(8, 1, 8), Vector3.new(61, Y, 0)) or nil
	local gx = late > 0 and 76 or 61
	local g = part("Goal", Vector3.new(10, 1, 10), Vector3.new(gx, Y, 0))
	for _, k in ipairs({ k0, k1, k2 }) do kitBrick(k, "kills") end
	place(Vector3.new(0, top(p0) + G, 0))
	E.auto.target = Vector3.new(gx, top(g), 0)
	statuses = {}
	local hum = E.char.hum
	hum.MaxHealth, hum.Health = 100, 100
	local was, onA, due = nil, 0, nil
	E.auto:start()
	run(9000, function()
		local p = E.char.hrp.Position
		if not E.paused and mdl.onFloor then
			local here = over(k0, p) and 30 or over(k1, p) and 40 or over(k2, p) and 40.5 or nil
			if late > 0 and here == 40.5 then
				-- (touched all the time it is walked on: the hit felt is the one of the last moment)
				due = late
			elseif here and here ~= was then hum.Health = hum.Health - here end
			was = here
			if over(a, p) then onA = onA + 1 end
			if due and b and over(b, p) then
				due = due - 1
				if due <= 0 then due = nil hum.Health = hum.Health - 40.5 end
			end
		end
		if hum.Health < 100 and not was then hum.Health = math.min(100, hum.Health + 2) end
	end)
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | "):sub(1, 300) .. ")")
	check(saw("^Going back to rest"), "says that it goes back")
	local least = 100
	do
		local hp, t = 100, nil
		for _, x in ipairs(E.auto.hits) do
			hp = math.min(100, hp + (x.t - (t or x.t))) - x.loss
			t, least = x.t, math.min(least, hp)
		end
	end
	if late > 0 then check(E.auto.hits[#E.auto.hits].loss > 38, "(the late hit is the run's last)") end
	check(least >= 1, "played back from the start it would live (" .. least .. " left at the worst)")
	check(onA > 60 * 10 and onA < 60 * 40, "stood on the safe platform (" .. onA .. " frames)")
	hum.Health = 100
	toIdleEmpty()
	clear()
end

section("died on a kit's kill brick, out of health: not banned, over it again (3.5)")
do
	local a, stone = deathCourse("Part", true, false)
	kitBrick(stone, "kills")
	-- (something harmless on it, touched as well)
	local grass = part("Grass", Vector3.new(6, 0.2, 6), Vector3.new(15, Y + 0.3, 0))
	grass.CanCollide = false
	statuses = {}
	E.auto:start()
	-- (once: it was out of health)
	local deaths = runWithRespawns(5000, Vector3.new(0, top(a) + G, 0), function() stone:SetAttribute("TestKill", nil) end)
	eq(deaths, 1, "died once")
	eq(E.auto.status, "Arrived", "then over the same brick")
	eq(E.auto.danger:isKiller(stone), false, "its damage is known: not a part that kills")
	eq(E.auto.danger:isKiller(grass), false, "nor what lies on it")
	check(saw("^Died on Part"), "says where (" .. table.concat(statuses, " | "):sub(1, 200) .. ")")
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

section("wedged in the air: back to the takeoff, not a new plan from where it hangs (3.5)")
do
	-- (live: caught against a slab for 5 s, then "Not standing on a part" and the run was over)
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local hung = nil
	run(3000, function()
		local d = E.auto.drive
		if saw("^Retrying") or saw("^Replanning") then return end
		if not hung and E.auto.following and not E.paused and d and d.phase == "air" and E.char.hrp.Position.X > 5 then
			hung = E.char.hrp.Position
		end
		if hung and E.auto.following and not E.paused then E.char.hrp.CFrame = CFrame.new(hung) * E.char.hrp.CFrame.Rotation end
	end)
	check(hung ~= nil and saw("^Retrying: stuck"), "retried from the takeoff (" .. table.concat(statuses, " | ") .. ")")
	eq(E.auto.status, "Arrived", "and it arrives")
	toIdleEmpty()
	clear()
end

section("a sampled jump hanging on a ledge: back to the takeoff too (3.5)")
do
	-- (live: it hung under the shelf it had jumped for, planned from there and slipped off 10 times in a row)
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local hung = nil
	run(3000, function()
		local d = E.auto.drive
		if saw("^Trying another way") or saw("^Replanning") or saw("^Retrying") then return end
		if not hung and E.auto.following and not E.paused and d and d.phase == "air" and E.char.hrp.Position.X > 5 then
			hung = E.char.hrp.Position
			d.rec.sampled = true
			local up = d.update
			d.update = function(me, st) st.climbing = not (saw("^Trying") or saw("^Replanning")); return up(me, st) end
		end
		if hung and E.auto.following and not E.paused then E.char.hrp.CFrame = CFrame.new(hung) * E.char.hrp.CFrame.Rotation end
	end)
	check(hung ~= nil and saw("^Trying another way") and not saw("^Replanning"), "tried again from the takeoff (" .. table.concat(statuses, " | ") .. ")")
	toIdleEmpty()
	clear()
end

section("a sampled jump with one way that keeps missing: a few tries, then a new plan (3.5)")
do
	-- (live: the same line hooked on the same corner 10 times, 11 s, before it looked for another)
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local hung, ways = nil, 0
	run(6000, function()
		local d = E.auto.drive
		if saw("^Replanning") then return end
		if E.auto.following and not E.paused and d and d.phase == "air" and d.rec then
			d.rec.sampled = true
			ways = #d.steps[d.index].recipes
			for k = ways, 2, -1 do d.steps[d.index].recipes[k] = nil end
			if E.char.hrp.Position.X > 5 then hung = hung or E.char.hrp.Position end
			if hung then E.char.hrp.CFrame = CFrame.new(hung) * E.char.hrp.CFrame.Rotation end
		end
	end)
	local tries = 0
	for _, t in ipairs(statuses) do if t:find("^Trying another way") then tries = tries + 1 end end
	eq(tries, 4, "four tries (" .. table.concat(statuses, " | ") .. ")")
	check(saw("^Replanning"), "then a new plan")
	toIdleEmpty()
	clear()
end

section("a sampled jump's ways: the one that really lands first (LIVE: one of 0.33 missed 5 times of 5, the next landed 3 of 5, and each run began with the first)")
do
	local AC = __T3("world/autocomplete")
	local a, b, c = { sampled = true, steady = 0.5 }, { sampled = true, steady = 0.4 }, { sampled = true, steady = 0.4 }
	eq(AC.bestWay({ a, b, c }, 1), 1, "none tried yet: the steadiest")
	a.misses = 1
	eq(AC.bestWay({ a, b, c }, 1), 2, "it missed: the next")
	b.misses = 1
	eq(AC.bestWay({ a, b, c }, 2), 3, "and the next")
	c.misses, c.hits = 1, 1
	eq(AC.bestWay({ a, b, c }, 3), 3, "one that landed again, though it missed once")
	eq(AC.bestWay({ { misses = 1 }, { misses = 1 }, { misses = 1 } }, 2), 3, "as good: the one after the one it was on")
	-- in a run: counted, and the next run begins with it
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local st, first, second
	local hung = nil
	run(6000, function()
		local d = E.auto.drive
		if E.auto.following and not E.paused and d and d.phase == "air" and d.rec then
			local now = d.steps[d.index]
			if not st then
				st, first = now, d.rec
				first.sampled = true
				second = table.clone(first)
				st.recipes, st.index = { first, second }, 1
			end
			if d.rec == first then
				if E.char.hrp.Position.X > 5 then hung = hung or E.char.hrp.Position end
				if hung then E.char.hrp.CFrame = CFrame.new(hung) * E.char.hrp.CFrame.Rotation end
			end
		end
	end)
	check(st ~= nil and first.misses == 1 and not first.hits, "the first missed (" .. table.concat(statuses, " | ") .. ")")
	check(second ~= nil and second.hits == 1 and not second.misses, "the second landed")
	if st then
		st.index = 1
		E.auto.running = true
		E.auto:follow()
		eq(st.index, 2, "and the next run begins with it")
		-- (the jump the last move: counted as it arrives)
		local d = E.auto.drive
		d.steps, d.index, d.update = { st }, 1, function() return { event = "arrived" } end
		run(200, function() end)
		eq(second.hits, 2, "counted at the end of the way too")
	end
	toIdleEmpty()
	clear()
end

section("a winding jump whose ways hardly any small error lands with: two tries, then looked for again (LIVE: under 0.15 0 of 22 tries landed, at 0.53 5 of 6)")
do
	local AC = __T3("world/autocomplete")
	local function ways(s, wound) return { { sampled = true, wound = wound, steady = 0 }, { sampled = true, wound = wound, steady = s } } end
	eq(AC.wayTries(ways(0.13, true)), 2, "weak ones") eq(AC.wayTries(ways(0.27, true)), 8, "better ones: as before")
	local real = ways(0.13, true) real[1].hits = 1 eq(AC.wayTries(real), 8, "a weak one that landed before: as before")
	eq(AC.wayTries(ways(0.13, nil)), 8, "a jump in the open: as before") eq(AC.wayTries({ {}, {}, {}, {} }), 10, "10 at most")
	local s, g = jumpCourse(4)
	place(Vector3.new(-2, top(s) + G, 0))
	E.auto.target = Vector3.new(14, top(g), 0)
	statuses = {}
	E.auto:start()
	local known, entry = E.auto.known, { missed = 0, tight = true }
	local hung = nil
	run(6000, function()
		local d = E.auto.drive
		if saw("^Replanning") then return end
		if E.auto.following and not E.paused and d and d.phase == "air" and d.rec then
			local r = d.rec
			r.sampled, r.wound, r.steady, r.fine = true, true, 0.1, true
			E.auto.known = setmetatable({ entry = function() return entry end }, { __index = known })
			d.steps[d.index].recipes, d.steps[d.index].index = { r }, 1
			if E.char.hrp.Position.X > 5 then hung = hung or E.char.hrp.Position end
			if hung then E.char.hrp.CFrame = CFrame.new(hung) * E.char.hrp.CFrame.Rotation end
		end
		if saw("^Replanning") then E.auto.known = known end
	end)
	E.auto.known = known
	local tries = 0
	for _, t in ipairs(statuses) do if t:find("^Trying another way") then tries = tries + 1 end end
	eq(tries, 2, "two tries (" .. table.concat(statuses, " | ") .. ")")
	eq(entry.missed, 0.5, "half a look: more of them") check(entry.tight == nil, "looked for again") eq(entry.redo, true, "at once, before other jumps")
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
	run(9000, function()
		local d = E.auto.drive
		local air = E.auto.following and not E.paused and d and d.phase == "air"
		-- (3.5: out of the way the whole flight: whatever way it takes, it misses)
		if air then local c = E.char.hrp.Position; E.char.hrp.CFrame = E.char.hrp.CFrame + Vector3.new(0, 0, 12 - c.Z) end
	end)
	AC2.MAX_REPLANS = maxR
	check(saw("^Retrying"), "retried")
	check(saw("^Replanning"), "then planned again")
	check(saw("^Trying another way"), "then its other ways")
	check(tostring(E.auto.status):find("^Stuck") ~= nil or tostring(E.auto.status):find("^No way found") ~= nil, "then it stops (" .. tostring(E.auto.status) .. ")")
	eq(E.auto.running, false, "stopped")
	local y = E.char.hrp.Position.Y
	check(y > top(s), "left on the start floor, not down below (y " .. string.format("%.2f", y) .. ")")
	low:Destroy()
	toIdleEmpty()
	clear()
end

section("a far target across one long floor: the spot itself, not where it lands beside it (PR 3)")
do
	local s = part("Long", Vector3.new(460, 1, 12), Vector3.new(220, Y, 0))
	local g = part("End", Vector3.new(8, 1, 8), Vector3.new(462, Y, 0))
	place(Vector3.new(0, top(s) + G, 0))
	E.auto.target = Vector3.new(462, top(g), 0)
	statuses = {}
	E.auto:start()
	run(4000)
	eq(E.auto.status, "Arrived", "arrives (" .. table.concat(statuses, " | ") .. ")")
	local pos = E.char.hrp.Position
	check(math.abs(pos.X - 462) < 1.5, "at the far target (" .. tostring(pos) .. ")")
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
	Route4.TIME_LIMIT = 0.012 -- (3.5: 3 ms a frame)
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
