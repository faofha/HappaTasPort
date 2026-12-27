-- needs: ui
-- ================================================================================================
-- TASpectrum 3.22: the Auto tab (Pathfinder's Pick target / Start / Clear and its status) in Tasability, in
-- HappaTAS, and in HappaTAS's touch layout (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local s = E.settings
local Compact = __T3("ui/compact/compact")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("Tasability: an AUTO tab after PHYSICS")
do
	eq(Compact.TABS[4], "auto", "the fourth tab")
	eq(Compact.LABELS.auto, "pathfinder", "reads PATHFINDER (3.42)")
	eq(Compact.TABS[3], "physics", "after PHYSICS")
	eq(#Compact.TABS, 7, "seven tabs (3.5: EDITOR)")
	s:set("interface", "Tasability")
	M.steps(2)
	local cp = ui.compact
	cp:showTab("auto")
	M.steps(1)
	eq(cp.tab, "auto", "it can be shown")
	local page = cp.autoPage
	check(page ~= nil, "its page")
	eq(page.pick.label.Text, "Pick target", "Pick target")
	eq(page.start.label.Text, "Start", "Start")
	eq(page.clear.label.Text, "Clear", "Clear")
	-- (3.5: a card on top, the buttons side by side, Search Power's levels side by side)
	eq(page.doing.Text, "No target", "the card: no target yet")
	eq(page.status.Text, "Press Pick target, then click where to go", "and what to do")
	eq(page.fill.Size.X.Scale, 0, "an empty bar while there is no way")
	eq(page.pick.gui.Parent, page.start.gui.Parent, "the buttons share a row")
	check(page.pick.gui.Position.X.Scale < page.start.gui.Position.X.Scale and page.start.gui.Position.X.Scale < page.clear.gui.Position.X.Scale, "Pick target, Start, Clear from the left")
	local function on()
		local out = {}
		for _, o in ipairs({ "Normal", "High", "Max" }) do if page.power.tabs[o].active then out[#out + 1] = o end end
		return table.concat(out, ",")
	end
	eq(on(), "Normal", "Search Power: Normal at first")
	eq(page.powerHint.Text, E.auto.POWER_HINT.Normal, "with a line on what it does")
	UIH.click(page.power.tabs.High.gui)
	M.steps(1)
	eq(s:get("searchPower"), "High", "a click on High picks it")
	eq(on(), "High", "and marks it alone")
	eq(page.powerHint.Text, E.auto.POWER_HINT.High, "its line too")
	s:set("searchPower", "Max")
	eq(on(), "Max", "it follows the setting")
	s:set("searchPower", "Normal")
	page.pick.onClick()
	eq(E.auto.picking, true, "Pick target starts picking")
	eq(page.status.Text, "Click where to go (Esc cancels)", "the status line follows")
	page.clear.onClick()
	eq(E.auto.picking, false, "Clear stops it")
	eq(page.status.Text, "Press Pick target, then click where to go", "and the card says what to do")
	page.start.onClick()
	eq(page.status.Text, "Pick a target first", "Start without a target says so")
	eq(cp.tabs.auto.label.Text, "PATHFINDER", "the tab reads PATHFINDER (3.42)")
	check(page.debug ~= nil and page.debug.title.Text == "DETAILS", "a Details section beside it")
	M.steps(20, 1 / 60)
	eq(page.rows[1] and page.rows[1].name.Text, "Move", "its first row (the card says the rest)")
	eq(page.rows[1] and page.rows[1].value.Text, "-", "and its value")
	eq(#page.rows, #E.auto:debugRows() - 2, "a row each")
	E.auto:pick()
	M.steps(20, 1 / 60)
	eq(page.doing.Text, "Picking a target", "the card follows")
	E.auto:clear()
	-- (the tabs fit the narrowest window)
	local last = cp.tabs[Compact.TABS[#Compact.TABS]].gui
	check(last.Position.X.Offset + last.Size.X.Offset <= Compact.MIN_W - 14 - 7, "the last tab fits the narrowest window ("
		.. (last.Position.X.Offset + last.Size.X.Offset) .. ")")
end

section("HappaTAS: an Auto tab after Physics, side by side over the whole width")
do
	s:set("interface", "HappaTAS")
	M.steps(2)
	local c = ui.classic
	local b = c.byPath
	local order = { "Controls", "Settings", "Physics", "Auto", "Editor", "Saves", "Help", "More" }
	local at = 0
	for i, t in ipairs(order) do
		local tb = b["MainMenu." .. t .. "Toggle"]
		check(tb ~= nil, t .. " tab")
		if tb then
			near(tb.Position.X.Scale, at, 1e-9, t .. " is number " .. i .. ", beside the one before it")
			check(tb.Size.X.Scale * 400 >= #tb.Text * tb.TextSize * 0.5, t .. " has room for its word")
			at = at + tb.Size.X.Scale
		end
	end
	near(at, 1, 1e-9, "they fill the menu")
	eq(b["MainMenu.AutoToggle"].Text, "Pathfinder", "labelled Pathfinder (3.42)")
	c.menu.Visible = true
	b["MainMenu.AutoToggle"].MouseButton1Click:Fire()
	M.steps(1)
	eq(b["MainMenu.AutoFrame"].Visible, true, "a click shows its frame")
	eq(b["MainMenu.PhysicsFrame"].Visible, false, "and hides the others")
	eq(b["MainMenu.AutoFrame.PickTarget"].Text, "Pick target", "Pick target")
	eq(b["MainMenu.AutoFrame.Start"].Text, "Start", "Start")
	eq(b["MainMenu.AutoFrame.Clear"].Text, "Clear", "Clear")
	-- (3.5: a card on top, the buttons side by side, Search Power's levels side by side, the details)
	local F = "MainMenu.AutoFrame."
	eq(b[F .. "Card.Doing"].Text, "No target", "the card: no target yet")
	eq(b[F .. "Card.Status"].Text, "Press Pick target, then click where to go", "and what to do")
	eq(b[F .. "Card.Bar.Fill"].Size.X.Scale, 0, "an empty bar while there is no way")
	local function on()
		local out = {}
		for _, o in ipairs({ "Normal", "High", "Max" }) do if b[F .. "Power." .. o].BackgroundTransparency < 0.9 then out[#out + 1] = o end end
		return table.concat(out, ",")
	end
	eq(on(), "Normal", "Search Power: Normal at first")
	eq(b[F .. "PowerHint"].Text, E.auto.POWER_HINT.Normal, "with a line on what it does")
	for _, o in ipairs({ "High", "Max", "Normal" }) do
		b[F .. "Power." .. o].MouseButton1Click:Fire()
		eq(s:get("searchPower"), o, "a click on " .. o .. " picks it")
		eq(on(), o, "and marks it alone")
		eq(b[F .. "PowerHint"].Text, E.auto.POWER_HINT[o], "its line too")
	end
	local right = 0
	for _, n in ipairs({ "PickTarget", "Start", "Clear" }) do
		local g = b[F .. n]
		check(g.Position.X.Offset >= right + 6, n .. " right of the one before it")
		eq(g.Position.Y.Offset, b[F .. "PickTarget"].Position.Y.Offset, n .. " in the same row")
		right = g.Position.X.Offset + g.Size.X.Offset
	end
	check(right <= 380, "the row fits (" .. right .. ")")
	local last = -1
	for _, n in ipairs({ "Card", "PickTarget", "PowerTitle", "Power", "PowerHint", "Details" }) do
		local g = b[F .. n]
		check(g.Position.Y.Offset >= last, n .. " under the one before it")
		last = g.Position.Y.Offset + g.Size.Y.Offset
	end
	b["MainMenu.AutoFrame.PickTarget"].MouseButton1Click:Fire()
	eq(E.auto.picking, true, "Pick target starts picking")
	eq(b["MainMenu.AutoFrame.Card.Status"].Text, "Click where to go (Esc cancels)", "the status follows")
	b["MainMenu.AutoFrame.Clear"].MouseButton1Click:Fire()
	eq(E.auto.picking, false, "Clear stops it")
	eq(b["MainMenu.AutoFrame.Card.Status"].Text, "Press Pick target, then click where to go", "the card says what to do")
	b["MainMenu.AutoFrame.Start"].MouseButton1Click:Fire()
	eq(b["MainMenu.AutoFrame.Card.Status"].Text, "Pick a target first", "Start without a target")
	-- (3.42: the details, while the tab is shown)
	c:show(true)
	M.steps(20, 1 / 60)
	local det = b[F .. "Details"]
	local n = #E.auto:debugRows() - 2
	local n1, v1 = det:FindFirstChild("Name1"), det:FindFirstChild("Value1")
	eq(n1 and n1.Text, "Move", "the details' first name")
	eq(v1 and v1.Text, "-", "and value")
	check(det:FindFirstChild("Value" .. n) ~= nil and det:FindFirstChild("Value" .. (n + 1)) == nil, "a row each, the card's lines left out")
	local lastRow = det:FindFirstChild("Value" .. n)
	check(det.Size.Y.Offset >= lastRow.Position.Y.Offset + 20, "their box holds them")
	check(b["MainMenu.AutoFrame"].CanvasSize.Y.Offset >= det.Position.Y.Offset + det.Size.Y.Offset, "the frame scrolls to them")
	E.auto:pick()
	M.steps(20, 1 / 60)
	eq(b[F .. "Card.Doing"].Text, "Picking a target", "the card follows")
	E.auto:clear()
	c:show(false)
end

section("the card: what it does and how far along the way it is (3.5)")
do
	local a = E.auto
	local keep = { a.route, a.drive, a.running, a.status, a.target }
	a.target, a.status = Vector3.new(1, 2, 3), ""
	local c = a:card()
	eq(c.title .. "|" .. c.line, "Ready|Press Start to go there", "a target, not started")
	a.route, a.running, a.status = { steps = { {}, {}, {}, {} } }, true, "Going"
	eq(a:card().done, 0, "started: none of the way")
	a.drive = { index = 3 }
	near(a:card().done, 0.5, 1e-9, "at the third of four moves: half")
	eq(a:card().line, "Going", "the status is its line")
	a.running, a.status = false, "Arrived"
	eq(a:card().done, 1, "arrived: all of it")
	eq(a:card().title .. "|" .. a:card().line, "Arrived|Press Start to go there", "and says so")
	ui.classic:autoCard()
	near(ui.classic.byPath["MainMenu.AutoFrame.Card.Bar.Fill"].Size.X.Scale, 1, 1e-9, "HappaTAS draws it")
	a.route, a.drive, a.running, a.status, a.target = keep[1], keep[2], keep[3], keep[4], keep[5]
end

section("HappaTAS's status line: kept lines and fades (3.42)")
do
	local c = ui.classic
	local label = c.byPath.Status
	M.steps(240, 1 / 60) -- (the last message gone)
	eq(label.Text, "", "nothing shown")
	E.bus:emit("status", "Pathfinding.", false, "auto.plan")
	E.bus:emit("status", "Press any key to cancel", false, "auto.hint")
	eq(label.Text, "Pathfinding.  -  Press any key to cancel", "kept lines joined")
	E.bus:emit("status", "Pathfinding..", false, "auto.plan")
	eq(label.Text, "Pathfinding..  -  Press any key to cancel", "the same key only changes its text")
	E.bus:emit("status", "TAS saved")
	eq(label.Text, "TAS saved", "a message shows over them")
	M.steps(200, 1 / 60)
	eq(label.Text, "Pathfinding..  -  Press any key to cancel", "then the kept lines come back")
	E.bus:emit("statusClear", "auto.hint")
	eq(label.Text, "Pathfinding..", "one cleared")
	E.bus:emit("statusClear", "auto.plan")
	M.steps(40, 1 / 60)
	eq(label.Text, "", "both cleared: empty after the fade")
	eq(label.TextTransparency, 0, "and visible for the next one")
end

section("Start reads Stop while it plans or follows; a click stops it (3.24)")
do
	local floor = Instance.new("Part")
	floor.Anchored, floor.Size, floor.Position = true, Vector3.new(40, 1, 40), Vector3.new(0, 400, 0)
	floor.Parent = workspace
	local g = E.trajectory:start(false).ground or 3
	local function home()
		E.modes:request("idle")
		M.steps(2)
		E.char.hrp.CFrame = CFrame.new(-10, 400.5 + g, 0)
		E.char.hrp.AssemblyLinearVelocity = Vector3.zero
		E.auto.target = Vector3.new(10, 400.5, 0)
	end
	-- Tasability
	s:set("interface", "Tasability")
	M.steps(2)
	local cp = ui.compact
	cp:showTab("auto")
	M.steps(1)
	local page = cp.autoPage
	home()
	page.start.onClick()
	eq(E.auto.running, true, "Start runs")
	eq(page.start.label.Text, "Stop", "Tasability: Start reads Stop")
	page.start.onClick()
	eq(E.auto.running, false, "a click stops it")
	eq(E.auto.status, "Stopped", "status")
	eq(page.start.label.Text, "Start", "and it reads Start again")
	-- HappaTAS
	s:set("interface", "HappaTAS")
	M.steps(2)
	local b = ui.classic.byPath
	home()
	b["MainMenu.AutoFrame.Start"].MouseButton1Click:Fire()
	eq(E.auto.running, true, "Start runs")
	eq(b["MainMenu.AutoFrame.Start"].Text, "Stop", "HappaTAS: Start reads Stop")
	b["MainMenu.AutoFrame.Start"].MouseButton1Click:Fire()
	eq(E.auto.running, false, "a click stops it")
	eq(E.auto.status, "Stopped", "status")
	eq(b["MainMenu.AutoFrame.Start"].Text, "Start", "and it reads Start again")
	-- (an interface built while it runs shows Stop at once)
	home()
	E.auto:start()
	s:set("interface", "Tasability")
	M.steps(2)
	eq(ui.compact.autoPage.start.label.Text, "Stop", "built while running: Stop")
	E.auto:stopRun("Stopped")
	E.modes:request("idle")
	M.steps(2)
	s:set("interface", "HappaTAS")
	M.steps(2)
	floor:Destroy()
end

section("a long reason shows whole (3.5)")
do
	local long = 'No way found (closest 36 studs): a jump onto "Part" hit a wall on "BigWall": the gap beside it is too small for the body'
	s:set("interface", "HappaTAS")
	M.steps(2)
	ui.classic.byPath["MainMenu.AutoToggle"].MouseButton1Click:Fire()
	ui.classic:show(true)
	M.steps(1)
	E.auto:setStatus(long, true)
	local b, F = ui.classic.byPath, "MainMenu.AutoFrame."
	local st = b[F .. "Card.Status"]
	eq(st.Text, long, "HappaTAS: all of it")
	eq(st.TextWrapped, true, "over more lines")
	eq(st.AutomaticSize, Enum.AutomaticSize.Y, "as tall as it needs")
	eq(st.TextTruncate, Enum.TextTruncate.None, "not cut off")
	local names = { "PickTarget", "PowerTitle", "Power", "PowerHint", "Details" }
	local was, card, bar, canvas = {}, b[F .. "Card"].Size.Y.Offset, b[F .. "Card.Bar"].Position.Y.Offset, b["MainMenu.AutoFrame"].CanvasSize.Y.Offset
	for _, n in ipairs(names) do was[n] = b[F .. n].Position.Y.Offset end
	local size = st.Size
	st.Size = UDim2.new(1, -24, 0, 48) -- (as Roblox sizes it: three lines)
	M.steps(20, 1 / 60)
	eq(b[F .. "Card"].Size.Y.Offset, card + 32, "the card grows with it")
	eq(b[F .. "Card.Bar"].Position.Y.Offset, bar + 32, "its bar under it")
	for _, n in ipairs(names) do eq(b[F .. n].Position.Y.Offset, was[n] + 32, n .. " moves down") end
	eq(b["MainMenu.AutoFrame"].CanvasSize.Y.Offset, canvas + 32, "and it scrolls that much further")
	st.Size = size
	M.steps(20, 1 / 60)
	eq(b[F .. "Card"].Size.Y.Offset, card, "back after")
	eq(b[F .. "Details"].Position.Y.Offset, was.Details, "all of it")
	s:set("interface", "Tasability")
	M.steps(2)
	local page = ui.compact.autoPage
	eq(page.status.TextWrapped, true, "Tasability: over more lines too")
	eq(page.status.AutomaticSize, Enum.AutomaticSize.Y, "as tall as it needs")
	eq(page.status.TextTruncate, Enum.TextTruncate.None, "not cut off")
	E.auto:clear()
	s:set("interface", "HappaTAS")
	M.steps(2)
end

section("HappaTAS on a touch screen: six tabs at sixths, Auto third")
do
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled = true, false
	check(boot(30), "runs again on a touch screen")
	E = getgenv().__TASpectrum_T.engine
	M.steps(2)
	local b = E.ui.classic.byPath
	eq(b["MainMenu.ControlsToggle"].Visible, false, "no Controls tab")
	local at = 0
	for _, n in ipairs({ "Settings", "Physics", "Auto", "Editor", "Saves", "Help", "More" }) do
		local tb = b["MainMenu." .. n .. "Toggle"]
		near(tb.Position.X.Scale, at, 1e-9, n .. " beside the one before it")
		at = at + tb.Size.X.Scale
	end
	near(at, 1, 1e-9, "over the whole width")
	uis.TouchEnabled, uis.KeyboardEnabled = false, true
end

finish()
