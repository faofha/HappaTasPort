-- needs: ui
-- ================================================================================================
-- TASpectrum 3.22, Pathfinder step 1 (world/autocomplete): a clicked target, Start plans a route a slice per
-- frame within the 3 ms budget, the route drawn in the TAS path's colours, Clear and Unload stop it (headless)
-- ================================================================================================
check(boot(30), "boots")
__T3("world/autocomplete").FREE_MOST = 0 -- (Search Power on its own; what a frame has left over: test_autoshare)
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local folder = Instance.new("Folder")
folder.Name = "AutoCompleteWorld"
folder.Parent = workspace
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function guiNamed(name)
	for _, d in ipairs(game:GetDescendants()) do
		if d.Name == name and d:IsA("ScreenGui") then return d end
	end
	return nil
end
local function planEntry()
	for _, e in ipairs(E.pipe.stages.PreRender) do if e.name == "auto.plan" then return e end end
	return nil
end
local function shown(id)
	local d = E.auto and E.auto.draw
	return d and (d.shown[id] or 0) or 0
end

-- (the character on a floor, a block past a 4-stud gap)
local Y = 300
local home = part("Home", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
local far = part("Far", Vector3.new(6, 1, 6), Vector3.new(11, Y, 0))
local function putHome()
	local g = E.trajectory:start(false).ground
	E.char.hrp.CFrame = CFrame.new(0, Y + 0.5 + g, 0)
	E.char.hrp.AssemblyLinearVelocity = Vector3.zero
end
putHome()
local farTop = Vector3.new(11, Y + 0.5, 0)
-- (the camera looking straight at a point, the mouse in the middle of the screen)
local function aimAt(p)
	workspace.CurrentCamera.CFrame = CFrame.lookAt(p + Vector3.new(0, 20, 12), p)
	M.mouse = Vector2.new(M.viewport.X / 2, M.viewport.Y / 2)
end

section("nothing until used")
eq(E.auto.status, "", "no status")
eq(guiNamed("TASpectrumAuto"), nil, "no ScreenGui")
eq(planEntry(), nil, "no frame handler")

section("pick a target")
E.auto:pick()
check(E.auto.status:find("Click where") ~= nil, "status asks for a click")
aimAt(farTop)
M.click(1, false)
check(E.auto.target ~= nil and (E.auto.target - farTop).Magnitude < 0.01, "the target is the clicked spot")
eq(E.auto.picking, false, "picking ends")
check(guiNamed("TASpectrumAuto") ~= nil and shown("autoTarget") == 3, "the target marker is drawn (3 lines)")

section("a click in Create mode doesn't pause")
do
	E.modes:request("create")
	M.steps(10)
	local paused = E.paused
	E.auto:pick()
	aimAt(farTop)
	M.click(1, false)
	M.steps(2)
	eq(E.paused, paused, "still " .. (paused and "paused" or "unpaused"))
	E.auto:pick()
	M.click(1, false)
	local before = E.paused
	M.click(1, false) -- (picking is over: this click is the control's again)
	M.steps(2)
	check(E.paused ~= before, "the next click is a control again")
	E.modes:request("idle")
	M.steps(5)
	putHome()
	M.steps(2)
end

section("a miss")
do
	E.auto:pick()
	aimAt(farTop)
	local old = E.auto.target
	workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, Y + 50, 0), Vector3.new(0, Y + 500, 1))
	M.click(1, false)
	eq(E.auto.status, "No part there", "status")
	eq(E.auto.target, old, "the old target is kept")
end

section("picking by touch (review)")
do
	E.auto:pick()
	aimAt(farTop)
	local U = M.services.UserInputService
	local function touchAt(x, y, proc)
		U.InputBegan:Fire(M.input(Enum.UserInputType.Touch, nil, Enum.UserInputState.Begin, Vector3.new(x, y - M.inset, 0)), proc)
	end
	M.mouse = Vector2.new(5, 5) -- (the mouse elsewhere: a touch carries its own position)
	touchAt(M.viewport.X / 2, M.viewport.Y / 2, true)
	eq(E.auto.picking, true, "a game-processed touch (the thumbstick, the jump button) isn't the pick")
	touchAt(M.viewport.X / 2, M.viewport.Y / 2, false)
	eq(E.auto.picking, false, "a touch on the world is")
	check(E.auto.target ~= nil and (E.auto.target - farTop).Magnitude < 0.01, "at the touch's own position")
end

section("Esc")
E.auto:pick()
M.pressKey(Enum.KeyCode.Escape); M.releaseKey(Enum.KeyCode.Escape)
eq(E.auto.picking, false, "picking off")
eq(E.auto.status, "Picking cancelled", "status")

section("start")
do
	putHome()
	M.steps(2)
	putHome()
	local ok = E.auto:start()
	eq(ok, true, "started")
	check(planEntry() ~= nil, "the frame handler is on while planning")
	local n = 0
	while E.auto.planning and n < 600 do M.step(1 / 60); n = n + 1 end
	eq(E.auto.planning, false, "planning ends (" .. n .. " frames)")
	-- (3.24: Start plans in Create mode, then follows the route: tests3/test_autofollow)
	eq(E.mode, 2, "in Create")
	check(E.auto.status:find("^Following route") ~= nil, "status: " .. E.auto.status)
	eq(E.auto.following, true, "following")
	eq(E.auto.route and E.auto.route.reached, true, "reached")
	check(shown("autoWalk") > 0, "the walk line is drawn")
	check(shown("autoJump") > 0, "the jump line is drawn")
	eq(planEntry(), nil, "the frame handler is gone")
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
end

-- (a 10 x 10 grid of blocks 25 studs past the far block, out of reach: a big map to read)
local grid = Instance.new("Folder")
grid.Name = "Grid"
grid.Parent = folder
for i = 0, 9 do
	for j = 0, 9 do
		local p = Instance.new("Part")
		p.Anchored, p.Size, p.Position = true, Vector3.new(2, 1, 2), Vector3.new(40 + i * 4, Y, j * 4)
		p.Parent = grid
	end
end
local gridFar = Vector3.new(40 + 9 * 4, Y + 0.5, 9 * 4)

section("budget")
do
	E.auto.target = gridFar
	putHome()
	local step0 = M.clockStep
	M.clockStep = 1e-4 -- (each os.clock() read 0.1 ms: the 3 ms budget is used up after about 30 reads)
	E.auto:start()
	local frames, worst = 0, 0
	while E.auto.planning and frames < 2000 do
		M.step(1 / 60)
		frames = frames + 1
		if E.auto.lastSlice > worst then worst = E.auto.lastSlice end
	end
	check(frames > 1, "a big map takes more than one frame (" .. frames .. ")")
	check(worst <= 0.0035, "no frame plans longer than 3 ms (worst " .. string.format("%.4f", worst) .. " s)")
	eq(E.auto.planning, false, "and it finishes")
	check(E.auto.status:find("^No way found") ~= nil, "out of reach: " .. E.auto.status)
	-- (3.5: Search Power: more a frame, so fewer frames for the same, and longer looks: opts.more)
	local before = frames
	local Route = __T3("world/auto/route")
	local new, more = Route.new, nil
	Route.new = function(...) more = select(8, ...).more return new(...) end
	for _, l in ipairs({ { "High", 0.008, 2 }, { "Max", 0.015, 4 } }) do
		E.settings:set("searchPower", l[1])
		putHome()
		E.auto.known = nil
		E.auto:start()
		frames, worst = 0, 0
		while E.auto.planning and frames < 4000 do
			M.step(1 / 60)
			frames = frames + 1
			if E.auto.lastSlice > worst then worst = E.auto.lastSlice end
		end
		check(worst <= l[2] + 0.0005 and worst > l[2] * 0.6, l[1] .. ": " .. l[2] * 1000 .. " ms a frame (worst " .. string.format("%.4f", worst) .. " s)")
		check(frames < before, "in fewer frames (" .. frames .. ", before " .. before .. ")")
		eq(more, l[3], "and every limit " .. l[3] .. " times as far")
		before = frames
	end
	Route.new = new
	-- (switched while it plans: from the next frame on)
	putHome()
	E.auto.known = nil
	E.auto:start()
	M.step(1 / 60)
	E.settings:set("searchPower", "Normal")
	worst = 0
	for _ = 1, 5 do M.step(1 / 60) worst = math.max(worst, E.auto.lastSlice) end
	eq(E.auto.planning, true, "still planning")
	check(worst <= 0.0035, "back to 3 ms at once (" .. string.format("%.4f", worst) .. ")")
	E.auto:stopRun("Stopped")
	M.clockStep = step0
end

section("clear mid-plan")
do
	E.auto.target = gridFar
	putHome()
	local step0 = M.clockStep
	M.clockStep = 1e-4
	E.auto:start()
	M.step(1 / 60)
	eq(E.auto.planning, true, "planning")
	E.auto:clear()
	M.clockStep = step0
	eq(E.auto.planning, false, "stopped")
	eq(planEntry(), nil, "handler gone")
	eq(shown("autoWalk") + shown("autoJump") + shown("autoTarget"), 0, "lines hidden")
	eq(E.auto.target, nil, "target cleared")
	eq(E.auto.status, "", "status cleared")
	M.steps(3)
	eq(E.auto.route, nil, "nothing finishes later")
end

-- (planning kept slow: almost no work a frame)
local AC = __T3("world/autocomplete")
local Floors = __T3("world/auto/floors")
local Sense = __T3("world/trajectory/sense")
local function slowPlan()
	E.auto.target = gridFar
	putHome()
	AC.POWER.Normal[1], AC.POWER_PHONE.Normal[1] = 1e-6, 1e-6
	M.clockStep = 1e-4
	return E.auto:start()
end
local function fastAgain() AC.POWER.Normal[1], AC.POWER_PHONE.Normal[1] = 0.003, 0.004; M.clockStep = 0 end
-- (3.42: the Pathfinding line and the hint are kept bottom messages: the bus's "status" with a key)
local kept = {}
E.bus:on("status", function(t, _, key) if key then kept[key] = tostring(t) end end)
E.bus:on("statusClear", function(key) kept[key] = nil end)
local KEYS = { AutoPathfinding = "auto.plan", AutoCancelHint = "auto.hint" }
local function label(name) return kept[KEYS[name]] end
local function toastText(key)
	local toast = E.ui and E.ui.toast
	for _, item in ipairs(toast and toast.items or {}) do
		if item.key == key then return item.text end
	end
	return nil
end

section("the Pathfinding text (3.23)")
do
	slowPlan()
	local seen, last = {}, nil
	for _ = 1, 120 do
		M.step(1 / 60)
		local t = label("AutoPathfinding")
		if t and t ~= last then seen[#seen + 1] = t; last = t end
	end
	eq(E.auto.planning, true, "still planning")
	eq(table.concat(seen, "|", 1, math.min(#seen, 4)), "Pathfinding.|Pathfinding..|Pathfinding...|Pathfinding.", "the dots go round")
	eq(label("AutoCancelHint"), "Press any key to cancel", "the hint above it")
	check(toastText("auto.plan") ~= nil and toastText("auto.plan"):sub(1, 11) == "Pathfinding", "shown as a bottom message (3.42)")
	eq(toastText("auto.hint"), "Press any key to cancel", "the hint too")
	eq(E.auto.gui and E.auto.gui:FindFirstChild("AutoPathfinding"), nil, "no label of its own any more")
	local rows = E.auto:debugRows()
	eq(rows[1][1], "Doing", "debug rows: Doing first")
	check(rows[1][2]:sub(1, 21) == "Calculating the route", "calculating (" .. tostring(rows[1][2]) .. ")")
	check(rows[5][1] == "Plan" and rows[5][2]:find("so far") ~= nil, "the plan's time so far (" .. tostring(rows[5][2]) .. ")")
	eq(#rows, 6, "3.43: six rows")
	local names = {}
	for _, r in ipairs(rows) do names[#names + 1] = r[1] end
	eq(table.concat(names, ","), "Doing,Move,Keys,Target,Plan,Status", "what matters only")
	E.auto:clear()
	fastAgain()
	eq(label("AutoPathfinding"), nil, "gone when planning stops")
	eq(label("AutoCancelHint"), nil, "the hint too")
	M.steps(30, 1 / 60) -- (the fade)
	eq(toastText("auto.plan"), nil, "the bottom message goes")
	eq(E.auto:debugRows()[1][2], "Idle", "debug rows: Idle")
end

section("the menu key and TASpectrum's buttons never cancel (3.42)")
do
	slowPlan()
	M.step(1 / 60)
	local key = Enum.KeyCode[E.controls:get("menu")] or Enum.KeyCode.M
	M.pressKey(key); M.releaseKey(key)
	M.step(1 / 60)
	eq(E.auto.planning, true, "the menu key: still planning")
	E.auto:cancel()
	fastAgain()
	E.modes:request("idle")
	M.steps(2)
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled = true, false
	slowPlan()
	M.step(1 / 60)
	local own = E.inputs.overOwnUI
	E.inputs.overOwnUI = function(_, at) return at ~= nil end
	uis.TouchTap:Fire({ Vector2.new(30, 30) }, false)
	uis.TouchTap:Fire({ Vector2.new(30, 30) }, false)
	M.step(1 / 60)
	E.inputs.overOwnUI = own
	eq(E.auto.planning, true, "two taps on TASpectrum's buttons: still planning")
	E.auto:cancel()
	uis.TouchEnabled, uis.KeyboardEnabled = false, true
	fastAgain()
	E.modes:request("idle")
	M.steps(2)
	local last = uis.GetLastInputType
	uis.GetLastInputType = function() return Enum.UserInputType.Touch end
	slowPlan()
	M.step(1 / 60)
	eq(label("AutoCancelHint"), "Tap the screen twice to cancel", "the last input a touch: the tap hint")
	uis.GetLastInputType = last
	E.auto:cancel()
	fastAgain()
	E.modes:request("idle")
	M.steps(2)
end

section("a key asks first, a second one cancels; neither does its own job (3.5)")
do
	local said = {}
	local off = E.bus:on("status", function(x) said[#said + 1] = tostring(x) end)
	slowPlan()
	M.step(1 / 60)
	M.pressKey(Enum.KeyCode.Q); M.releaseKey(Enum.KeyCode.Q)
	eq(E.auto.planning, true, "the first key: still planning")
	eq(said[#said], "Cancel Pathfinder? Press again to confirm", "it asks")
	M.step(1 / 60)
	M.pressKey(Enum.KeyCode.Q); M.releaseKey(Enum.KeyCode.Q)
	eq(E.auto.planning, false, "the second: cancelled")
	eq(E.auto.status, "Cancelled", "status")
	eq(label("AutoPathfinding"), nil, "the text is gone")
	eq(planEntry(), nil, "handler gone")
	fastAgain()
	E.modes:request("idle")
	M.steps(2)
	slowPlan()
	M.step(1 / 60)
	eq(E.controls:get("test"), "3", "Test is on 3")
	local mode = E.mode
	M.pressKey(Enum.KeyCode.Three); M.releaseKey(Enum.KeyCode.Three)
	M.steps(2)
	eq(E.auto.planning, true, "a control's key only asks too")
	eq(E.mode, mode, "without what it does")
	M.steps(130, 1 / 60)
	eq(E.auto.planning, true, "(over 2 s later, still planning)")
	M.pressKey(Enum.KeyCode.Three); M.releaseKey(Enum.KeyCode.Three)
	eq(E.auto.planning, true, "too late to count: it asks again")
	M.pressKey(Enum.KeyCode.K); M.releaseKey(Enum.KeyCode.K)
	eq(E.auto.planning, false, "any key confirms")
	eq(E.mode, mode, "the mode is as it was")
	if type(off) == "function" then off() end
	fastAgain()
	E.modes:request("idle")
	M.steps(2)
end

section("a phone: two taps cancel")
do
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled = true, false
	slowPlan()
	M.step(1 / 60)
	eq(label("AutoCancelHint"), "Tap the screen twice to cancel", "the phone's hint")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.planning, true, "one tap doesn't")
	M.steps(90, 1 / 60) -- (1.5 s: the first tap forgotten)
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.planning, true, "nor two taps 1.5 s apart")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.planning, false, "two taps within a second do")
	eq(E.auto.status, "Cancelled", "status")
	uis.TouchEnabled, uis.KeyboardEnabled = false, true
	fastAgain()
end

section("a phone that reports a keyboard: PreferredInput decides (PR 1)")
do
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = true, true, Enum.PreferredInput.Touch
	local lines = {}
	local off = E.bus:on("status", function(t) lines[#lines + 1] = tostring(t) end)
	slowPlan()
	M.step(1 / 60)
	eq(label("AutoCancelHint"), "Tap the screen twice to cancel", "the phone's hint")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, true)
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, true)
	M.step(1 / 60)
	eq(E.auto.planning, true, "taps the game took (thumbstick, jump button) don't count")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(lines[#lines], "Tap again to cancel", "the first tap asks")
	uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
	M.step(1 / 60)
	eq(E.auto.planning, false, "two taps cancel")
	fastAgain()
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = true, false, Enum.PreferredInput.KeyboardAndMouse
	slowPlan()
	M.step(1 / 60)
	eq(label("AutoCancelHint"), "Press any key to cancel", "a touch laptop on its keys: the key hint")
	E.auto:cancel()
	fastAgain()
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = false, true, nil
	if type(off) == "function" then off() end
	E.modes:request("idle")
	M.steps(2)
end

section("messages reach the status line (PR 1)")
do
	local lines = {}
	local off = E.bus:on("status", function(t) lines[#lines + 1] = tostring(t) end)
	local function has(s) for _, l in ipairs(lines) do if l == s then return true end end return false end
	E.auto.target = nil
	E.auto:start()
	check(has("Pick a target first"), "a refused Start")
	slowPlan()
	M.step(1 / 60)
	check(not has("Planning..."), "progress stays in Pathfinder's own text")
	E.auto:cancel()
	check(has("Cancelled"), "Cancelled")
	fastAgain()
	if type(off) == "function" then off() end
	E.modes:request("idle")
	M.steps(2)
end

section("a new character while planning (review)")
do
	E.auto.target = gridFar
	putHome()
	local step0 = M.clockStep
	M.clockStep = 1e-4
	E.auto:start()
	M.step(1 / 60)
	eq(E.auto.planning, true, "planning")
	local old = E.char.model
	E.char.model = Instance.new("Model")
	M.step(1 / 60)
	E.char.model = old
	M.clockStep = step0
	eq(E.auto.planning, false, "stopped")
	eq(E.auto.status, "Character changed", "status")
	E.auto:clear()
end

section("the planning dots: the floors the search has finished (PR 4)")
do
	-- (on the grid of blocks, a spot 30 studs past it: the search finishes every block before it gives up)
	E.auto.target = gridFar + Vector3.new(30, 0, 0)
	putHome()
	E.char.hrp.CFrame = CFrame.new(40, Y + 0.5 + E.trajectory:start(false).ground, 0)
	local step0 = M.clockStep
	M.clockStep = 1e-4
	local cap0 = AC.MAX_DOTS
	AC.MAX_DOTS = 8 -- (a cap the test map goes past)
	E.auto:start()
	local most, frames, tries, blue = 0, 0, 0, nil
	while E.auto.planning and frames < 2000 do
		M.step(1 / 60)
		frames = frames + 1
		most = math.max(most, shown("autoDots"))
		tries = math.max(tries, shown("autoTry"))
		local d = E.auto.draw
		local a = d and d.pools.autoTry and d.pools.autoTry[1]
		if shown("autoTry") > 0 and a then blue = a.Color3 end
	end
	check(most > 0, "dots drawn while planning (" .. most .. ")")
	check(tries > 0, "3.43: the sim being tried drawn too (" .. tries .. " segments)")
	eq(blue, AC.TRY_COLOR, "in blue, as Baritone's")
	eq(most, 8, "and as many as that when there are more spots")
	AC.MAX_DOTS = cap0
	eq(shown("autoDots"), 0, "gone once the planning ends")
	eq(shown("autoTry"), 0, "the blue line too")
	M.clockStep = step0
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
end

section("a phone plans at most 4 ms a frame (3.5)")
do
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = true, false, Enum.PreferredInput.Touch
	E.auto.target = gridFar
	putHome()
	local step0 = M.clockStep
	M.clockStep = 1e-4
	E.auto:start()
	local worst, frames = 0, 0
	while E.auto.planning and frames < 4000 do
		M.step(1 / 60)
		frames = frames + 1
		worst = math.max(worst, E.auto.lastSlice)
	end
	check(worst <= 0.0043, "no frame plans longer than the phone budget (worst " .. string.format("%.4f", worst) .. " s)")
	check(worst > 0.002, "and it uses it (" .. worst .. ", " .. frames .. ")")
	eq(E.auto.planning, false, "it finishes")
	-- (3.5: Search Power: less than on a PC on every level)
	for _, l in ipairs(E.settings.byKey and E.settings.byKey.searchPower.options or { "Normal", "High", "Max" }) do
		check(AC.POWER_PHONE[l][1] <= 0.012 and AC.POWER_PHONE[l][2] > AC.POWER[l][2], l .. ": never most of a phone's frame, a longer search (its processor is slower)")
	end
	E.settings:set("searchPower", "Max")
	putHome()
	E.auto.known = nil
	E.auto:start()
	worst = 0
	for _ = 1, 10 do M.step(1 / 60) worst = math.max(worst, E.auto.lastSlice) end
	check(worst <= AC.POWER_PHONE.Max[1] + 0.0003 and worst > AC.POWER_PHONE.Max[1] * 0.6, "Max on a phone: " .. string.format("%.4f", worst) .. " s")
	E.auto:stopRun("Stopped")
	E.settings:set("searchPower", "Normal")
	M.clockStep = step0
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = false, true, nil
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
	E.modes:setRun({}) -- (an empty run: the next section starts the character where it puts it)
	M.steps(2)
end

section("shift-lock moves planned on a phone too (3.5)")
do
	local uis = M.services.UserInputService
	eq(E.auto:noLock(), false, "a PC may use shift lock")
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = true, false, Enum.PreferredInput.Touch
	eq(E.auto:noLock(), false, "a phone may use it too")
	uis.TouchEnabled, uis.KeyboardEnabled, uis.PreferredInput = false, true, nil
end

section("parts that look dangerous (PR 6)")
do
	local Danger = __T3("world/auto/danger")
	local function mk(name, attr)
		local p = Instance.new("Part"); p.Name = name
		if attr then p:SetAttribute(attr, true) end
		return p
	end
	eq(Danger.suspect(mk("KillBrick")), true, "kill in the name")
	eq(Danger.suspect(mk("lava_floor")), true, "lava, any case")
	eq(Danger.suspect(mk("Spikes")), true, "spike")
	eq(Danger.suspect(mk("Part", "Kill")), true, "a Kill attribute")
	eq(Danger.suspect(mk("Part")), false, "a plain part")
	eq(Danger.suspect(mk("Skill")), false, "not inside another word")
	eq(Danger.suspect(mk("RedKillPart")), true, "a word inside CamelCase")
	local h = Instance.new("Part"); h.Anchored = true; h.Size = Vector3.new(4, 1, 4); h.Position = Vector3.new(500, 0, 500); h.Parent = workspace
	eq(Danger.hits({ h }, { Vector3.new(500, 3.5, 500) }, 3), true, "standing on it")
	eq(Danger.hits({ h }, { Vector3.new(502.8, 3.5, 500) }, 3), true, "half a body over its edge")
	eq(Danger.hits({ h }, { Vector3.new(504, 3.5, 500) }, 3), false, "beside it")
	eq(Danger.hits({ h }, { Vector3.new(500, 10, 500) }, 3), false, "high over it")
	eq(Danger.hits({ h }, Danger.walkPoints(Vector3.new(490, 0.5, 500), Vector3.new(510, 0.5, 500), 3), 3), true, "a walk across it")
	eq(Danger.hits({ h }, Danger.walkPoints(Vector3.new(490, 0.5, 510), Vector3.new(510, 0.5, 510), 3), 3), false, "a walk past it")
	h:Destroy()
	local d = Danger.new()
	local p = mk("Pad")
	eq(d:isKiller(p), false, "not a killer yet")
	d:mark(p)
	eq(d:isKiller(p), true, "marked")
end

section("starting on a part's edge: the standing rays find the floor (3.44)")
do
	E.auto:clear()
	E.auto.target = farTop
	local g = E.trajectory:start(false).ground
	-- (the root 0.5 past Home's edge: its 5 middle rays miss, the corner rays 0.8 to the side still hit Home, as a
	-- character held up on an edge live)
	for _, x in ipairs({ 4.5, -4.5 }) do
		E.modes:setRun({}) -- (an empty run: Create starts where the character is, not at the last try's end)
		E.char.hrp.CFrame = CFrame.new(x, Y + 0.5 + g, 0)
		E.char.hrp.AssemblyLinearVelocity = Vector3.zero
		local map = Floors.Map.new({ E.char.model }, 89)
		eq(map:floorUnder(E.char.hrp.Position, g + 4), nil, "x = " .. x .. ": one ray down from the root misses (the old check)")
		local f = map:floorStanding(E.char.hrp.CFrame, E.trajectory:start(false).box, g - 1, g, Sense)
		eq(f and f.part, home, "x = " .. x .. ": the standing rays find Home")
		local ok = E.auto:start()
		eq(ok, true, "x = " .. x .. ": started")
		check(E.auto.status ~= "Not standing on a part", "x = " .. x .. ": status " .. tostring(E.auto.status))
		eq(E.auto.startPos and E.auto.startPos.X, x, "x = " .. x .. ": planned from there")
		local n = 0
		while E.auto.planning and n < 600 do M.step(1 / 60); n = n + 1 end
		eq(E.auto.route and E.auto.route.reached, true, "x = " .. x .. ": the route reaches the target")
		local first = E.auto.route and E.auto.route.steps and E.auto.route.steps[1]
		check(first ~= nil, "x = " .. x .. ": a first step (" .. tostring(first and first.kind) .. ")")
		E.auto:stopRun("Stopped")
		E.modes:request("idle")
		M.steps(2)
	end
	putHome()
end

section("starting while climbing a truss (3.44)")
do
	E.auto:clear()
	local Y2 = 520
	local ground = part("ClimbGround", Vector3.new(40, 1, 40), Vector3.new(0, Y2, 0))
	local truss = Instance.new("TrussPart")
	truss.Name, truss.Anchored, truss.Size, truss.Position = "ClimbTruss", true, Vector3.new(2, 16, 2), Vector3.new(0, Y2 + 8.5, 0)
	truss.Parent = folder
	local ledge = part("ClimbLedge", Vector3.new(6, 1, 6), Vector3.new(7, Y2 + 16, 0))
	E.auto.target = Vector3.new(7, Y2 + 16.5, 0)
	-- (halfway up the truss's +Z face, facing it, in the Climbing state)
	E.char.hrp.CFrame = CFrame.new(0, Y2 + 8, 1.6)
	E.char.hrp.AssemblyLinearVelocity = Vector3.zero
	E.modes:setRun({})
	E.char.hum:ChangeState(Enum.HumanoidStateType.Climbing)
	local body = E.trajectory:start(false)
	check(body.climb ~= nil and body.climb.part == truss, "the start sees the truss it climbs")
	local ok = E.auto:start()
	eq(ok, true, "started")
	check(E.auto.status ~= "Not standing on a part", "status " .. tostring(E.auto.status))
	local n = 0
	while E.auto.planning and n < 900 do M.step(1 / 60); n = n + 1 end
	local route = E.auto.route
	local first = route and route.steps[1]
	eq(first and first.kind, "climb", "the first move climbs on")
	eq(first and first.climbing, true, "from where the character is")
	check(first and first.points and #first.points > 1, "its sim points (" .. tostring(first and first.points and #first.points) .. ")")
	local fromTop = first and first.points and first.points[#first.points]
	check(fromTop and fromTop.Y > Y2 + 16.5 + 2, "the climb ends on the truss's top (" .. tostring(fromTop) .. ")")
	eq(route and route.reached, true, "and the route goes on to the ledge (" .. tostring(E.auto.status) .. ")")
	M.step(1 / 60)
	local ph = E.auto.drive and E.auto.drive.phase
	check(ph == "script" or ph == "air", "the follower plays the climb's keys straight away, no walk or line-up first (" .. tostring(ph) .. ")")
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
	for _, x in ipairs({ ground, truss, ledge }) do x:Destroy() end
	E.modes:setRun({})
	E.char.hum:ChangeState(Enum.HumanoidStateType.Running)
	putHome()
	M.steps(2)
end

section("no way: the reason on the status line (3.45)")
do
	E.auto:clear()
	local high = part("HighLedge", Vector3.new(6, 1, 6), Vector3.new(-14, Y + 20, 0))
	E.auto.target = Vector3.new(-14, Y + 20.5, 0)
	E.modes:setRun({})
	putHome()
	M.steps(2)
	putHome()
	E.auto:start()
	local n = 0
	while E.auto.planning and n < 900 do M.step(1 / 60); n = n + 1 end
	local st = tostring(E.auto.status)
	check(st:find("No way found", 1, true) ~= nil and st:find('"HighLedge"', 1, true) ~= nil and st:find("no move reaches it", 1, true) ~= nil,
		"the status says why: " .. st)
	E.auto:stopRun("Stopped")
	-- (the same from two platforms on: the way there ends, and what is wrong with the last jump is still told)
	high.Position = Vector3.new(34, Y + 20, 0)
	local mid = part("Mid", Vector3.new(6, 1, 6), Vector3.new(22, Y, 0))
	E.auto.target = Vector3.new(34, Y + 20.5, 0)
	E.modes:setRun({})
	putHome()
	E.auto:start()
	n = 0
	while E.auto.planning and n < 900 do M.step(1 / 60); n = n + 1 end
	st = tostring(E.auto.status)
	check(st:find("No way found (closest 2", 1, true) ~= nil and st:find('"HighLedge" is 20.0 studs up', 1, true) ~= nil, "two platforms short of it too: " .. st)
	check(n < 200, "without a long look for jumps that lead nowhere (" .. n .. " frames)")
	eq(E.auto.running, false, "stays where it is: near, and no way there")
	mid:Destroy()
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
	high:Destroy()
	putHome()
	M.steps(2)
end

section("no target / no floor")
do
	E.auto:clear()
	E.auto:start()
	eq(E.auto.status, "Pick a target first", "no target")
	E.auto.target = farTop
	E.char.hrp.CFrame = CFrame.new(0, Y + 60, 0)
	E.auto:start()
	eq(E.auto.status, "Not standing on a part", "in the air")
	eq(E.auto.planning, false, "not planning")
end

section("unload")
do
	local h = getgenv().__TASpectrum
	h.Unload()
	M.steps(5)
	eq(guiNamed("TASpectrumAuto"), nil, "no ScreenGui left")
end

finish()
