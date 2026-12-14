-- needs: ui
-- ================================================================================================
-- TASpectrum 3.22: the Auto tab (Auto Complete's Pick target / Start / Clear and its status) in Tasability, in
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
	eq(Compact.TABS[3], "physics", "after PHYSICS")
	eq(#Compact.TABS, 6, "six tabs")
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
	check(page.status ~= nil and page.status:IsA("TextLabel"), "a status line")
	page.pick.onClick()
	eq(E.auto.picking, true, "Pick target starts picking")
	eq(page.status.Text, "Click where to go (Esc cancels)", "the status line follows")
	page.clear.onClick()
	eq(E.auto.picking, false, "Clear stops it")
	eq(page.status.Text, "", "and empties the status")
	page.start.onClick()
	eq(page.status.Text, "Pick a target first", "Start without a target says so")
	-- (the tabs fit the narrowest window)
	local last = cp.tabs[Compact.TABS[#Compact.TABS]].gui
	check(last.Position.X.Offset + last.Size.X.Offset <= Compact.MIN_W - 14 - 7, "the last tab fits the narrowest window ("
		.. (last.Position.X.Offset + last.Size.X.Offset) .. ")")
end

section("HappaTAS: an Auto tab after Physics, seven a seventh wide each")
do
	s:set("interface", "HappaTAS")
	M.steps(2)
	local c = ui.classic
	local b = c.byPath
	local order = { "Controls", "Settings", "Physics", "Auto", "Saves", "Help", "More" }
	for i, t in ipairs(order) do
		local tb = b["MainMenu." .. t .. "Toggle"]
		check(tb ~= nil, t .. " tab")
		if tb then
			near(tb.Size.X.Scale, 1 / 7, 1e-9, t .. " is a seventh wide")
			near(tb.Position.X.Scale, (i - 1) / 7, 1e-9, t .. " is number " .. i)
		end
	end
	eq(b["MainMenu.AutoToggle"].Text, "Auto", "labelled Auto")
	c.menu.Visible = true
	b["MainMenu.AutoToggle"].MouseButton1Click:Fire()
	M.steps(1)
	eq(b["MainMenu.AutoFrame"].Visible, true, "a click shows its frame")
	eq(b["MainMenu.PhysicsFrame"].Visible, false, "and hides the others")
	eq(b["MainMenu.AutoFrame.PickTarget"].Text, "Pick target", "Pick target")
	eq(b["MainMenu.AutoFrame.Start"].Text, "Start", "Start")
	eq(b["MainMenu.AutoFrame.Clear"].Text, "Clear", "Clear")
	b["MainMenu.AutoFrame.PickTarget"].MouseButton1Click:Fire()
	eq(E.auto.picking, true, "Pick target starts picking")
	eq(b["MainMenu.AutoFrame.Status"].Text, "Click where to go (Esc cancels)", "the status follows")
	b["MainMenu.AutoFrame.Clear"].MouseButton1Click:Fire()
	eq(E.auto.picking, false, "Clear stops it")
	eq(b["MainMenu.AutoFrame.Status"].Text, "", "status emptied")
	b["MainMenu.AutoFrame.Start"].MouseButton1Click:Fire()
	eq(b["MainMenu.AutoFrame.Status"].Text, "Pick a target first", "Start without a target")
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

section("HappaTAS on a touch screen: six tabs at sixths, Auto third")
do
	local uis = M.services.UserInputService
	uis.TouchEnabled, uis.KeyboardEnabled = true, false
	check(boot(30), "runs again on a touch screen")
	E = getgenv().__TASpectrum_T.engine
	M.steps(2)
	local b = E.ui.classic.byPath
	eq(b["MainMenu.ControlsToggle"].Visible, false, "no Controls tab")
	local want = { Settings = 0, Physics = 1 / 6, Auto = 2 / 6, Saves = 3 / 6, Help = 4 / 6, More = 5 / 6 }
	for t, x in pairs(want) do
		near(b["MainMenu." .. t .. "Toggle"].Position.X.Scale, x, 1e-9, t .. " at " .. string.format("%.3f", x))
	end
	uis.TouchEnabled, uis.KeyboardEnabled = false, true
end

finish()
