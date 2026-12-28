-- needs: ui
-- ================================================================================================
-- TASpectrum: touch buttons. A touch screen without a keyboard always gets the HappaTAS interface (it fits V2's
-- mobile buttons): the Interface row is gone there, a set "Tasability" stays TASpectrum. V2's mobile buttons,
-- Test's double-tap quit, a touch laptop keeps the choice
-- (headless mock)
-- ================================================================================================
local uis = M.services.UserInputService
uis.TouchEnabled, uis.KeyboardEnabled = true, false
check(boot(30), "boots on a touch screen")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
M.steps(2)
local lastStatus
E.bus:on("status", function(t) lastStatus = tostring(t) end)

section("a phone: TASpectrum only")
eq(E.settings:get("interface"), "HappaTAS", "the saved setting is TASpectrum (the default)")
eq(ui.live, "HappaTAS", "TASpectrum is live")
eq(ui.root.gui.Enabled, false, "the shared windows hidden")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.live, "HappaTAS", "setting Tasability keeps TASpectrum")
eq(ui.classic.gui.Enabled, true, "TASpectrum still shown")
local list = ui.classic.byPath["MainMenu.SettingsFrame.List"]
eq(list:FindFirstChild("interface"), nil, "no Interface row in HappaTAS's Settings")
check(list:FindFirstChild("speedHack") ~= nil, "(the other rows are there)")

section("TASpectrum's settings rows are big enough for a finger")
do
	local list2 = ui.classic.byPath["MainMenu.SettingsFrame.List"]
	local row = list2:FindFirstChild("showTrajectory")
	check(row ~= nil, "Show Trajectory is there")
	check(row.Size.Y.Offset >= 40, "a row 40 px high or more (" .. tostring(row.Size.Y.Offset) .. ")")
	local sw = row:FindFirstChild("Switch")
	check(sw ~= nil and sw.Size.X.Offset >= 44 and sw.Size.Y.Offset >= 22, "a switch 44 x 22 or more")
	local tt = list2:FindFirstChild("trajectoryThickness")
	check(tt ~= nil and tt.Size.Y.Offset >= 40, "Trajectory Thickness is there, as high")
end

section("TASpectrum: V2's mobile buttons")
local b = ui.classic.byPath
eq(b["Mobile.MenuOpener"].Visible, true, "V2's menu button")
eq(b["Mobile.MobileModes.Mode2Mobile"].Visible, true, "V2's mode buttons")
b["Mobile.MobileModes.Mode2Mobile"].MouseButton1Click:Fire()
M.steps(2)
eq(E.mode, 2, "Mode 2: Create")
eq(b["Mobile.MobileCreate.Pause"].Visible, true, "the Create buttons show")
b["Mobile.MobileCreate.Pause"].MouseButton1Click:Fire()
M.steps(2)
eq(E.paused, false, "V2's pause button unpaused")
b["Mobile.MobileCreate.Pause"].MouseButton1Click:Fire()
M.steps(2)
b["Mobile.MobileCreate.Back"].MouseButton1Down:Fire()
M.steps(1)
eq(E.back, true, "V2's Back held")
b["Mobile.MobileCreate.Back"].MouseButton1Up:Fire()
M.steps(1)
eq(E.back, false, "and released")
b["Mobile.MenuOpener"].MouseButton1Click:Fire()
eq(ui.classic.menu.Visible, true, "the menu button opens V2's menu")

section("Test: one tap never quits, two do")
E.modes:request("create")
M.steps(3)
E.modes:request("unpause")
M.steps(300, 1 / 60)
E.modes:request("pause")
M.steps(2)
E.modes:request("test")
M.steps(2)
eq(E.mode, 3, "testing")
uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
M.steps(1)
eq(E.mode, 3, "still testing after one tap")
eq(lastStatus, "Tap again to quit Test", "it asks")
M.steps(90, 1 / 60) -- (1.5 s: the first tap forgotten)
uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
M.steps(1)
eq(E.mode, 3, "a tap after 1.5 s asks again")
uis.TouchTap:Fire({ Vector2.new(500, 500) }, false)
M.steps(1)
eq(E.mode, 1, "two taps quit")
eq(lastStatus, "Test Quit", "V2's message")

section("a phone: the mobile buttons' text fits inside them (it poked out of More's buttons)")
do
	local mob = ui.classic.byPath["Mobile"]
	local n, ok = 0, 0
	for _, d in ipairs(mob:GetDescendants()) do
		if d:IsA("TextButton") and d.Text ~= "" then
			n = n + 1
			local c = d:FindFirstChildOfClass("UITextSizeConstraint")
			if d.TextScaled and c and c.MaxTextSize >= 20 then ok = ok + 1 end
		end
	end
	check(n >= 10 and ok == n, "every button's text scales to its button, no bigger than before (" .. ok .. " of " .. n .. ")")
	local sp = ui.classic.byPath["Mobile.MobileOptions.SpeedHack"]
	local pc = sp and sp:FindFirstChildOfClass("UITextSizeConstraint")
	eq(pc and pc.MaxTextSize, 24, "Speed: at most 24, as the Profiler button it replaced")
end

section("a phone: More's Speed button switches the speed hack (it replaced Profiler)")
do
	local b = ui.classic.byPath
	check(b["Mobile.MobileOptions.MicroProfiler"] == nil, "no Profiler button")
	local sp = b["Mobile.MobileOptions.SpeedHack"]
	check(sp ~= nil and sp:IsA("TextButton"), "a SpeedHack button")
	if sp then
		local prof = E.settings:get("showMicroProfiler")
		E.settings:set("speedHack", 0)
		E.settings:set("speedHackSpeed", 0.5)
		M.steps(1)
		eq(sp.Text, "Speed Off", "off: Speed Off")
		sp.MouseButton1Click:Fire()
		M.steps(2)
		eq(E.settings:get("speedHack"), 1, "a tap switches it on")
		eq(sp.Text, "Speed 0.5x", "on: the speed")
		E.settings:set("speedHackSpeed", 0.25)
		M.steps(1)
		eq(sp.Text, "Speed 0.25x", "the speed setting changed: redrawn")
		E.settings:set("speedHackSpeed", 0.333333)
		M.steps(1)
		eq(sp.Text, "Speed 0.33x", "two decimals at most")
		sp.MouseButton1Click:Fire()
		M.steps(2)
		eq(E.settings:get("speedHack"), 0, "another tap switches it off")
		eq(sp.Text, "Speed Off", "Speed Off again")
		E.settings:set("speedHack", 1)
		M.steps(1)
		eq(sp.Text, "Speed 0.33x", "switched on elsewhere (key, Settings): redrawn too")
		E.settings:set("speedHack", 0)
		E.settings:set("speedHackSpeed", 0.5)
		eq(E.settings:get("showMicroProfiler"), prof, "the MicroProfiler setting untouched")
	end
end

section("a phone: Show Trajectory draws its lines")
do
	local TR = E.trajectory
	local hum = E.char.hum
	E.modes:request("idle")
	M.steps(2)
	E.settings:set("showTrajectory", 1)
	hum:Move(Vector3.new(1, 0, 0))
	M.steps(30)
	check(TR.lines.green ~= nil, "a green line worked out")
	check(TR.gui ~= nil and TR.gui.Parent ~= nil, "its ScreenGui is placed (" .. tostring(TR.gui and TR.gui.Parent) .. ")")
	check(TR.gui ~= nil and TR.gui.Enabled, "and switched on")
	check(TR.draw ~= nil and (TR.draw.shown.green or 0) > 0, "segments drawn")
	-- (on a phone LineHandleAdornments aren't rendered (dzr's phone, live: only the box bars showed); boxes are)
	local seg = TR.draw and TR.draw.pools.green and TR.draw.pools.green[1]
	eq(seg and seg.ClassName, "BoxHandleAdornment", "as boxes")
	if seg and seg.ClassName == "BoxHandleAdornment" then
		local th = E.settings:get("trajectoryThickness")
		check(math.abs(seg.Size.X - th * 0.03) < 1e-6 and math.abs(seg.Size.Y - th * 0.03) < 1e-6, "Trajectory Thickness x 0.03 studs thick (" .. tostring(seg.Size) .. ")")
		local p = TR.lines.green
		local len = (p[2] - p[1]).Magnitude
		check(math.abs(seg.Size.Z - len) < 1e-4, "as long as the segment")
		check((seg.CFrame.Position - (p[1] + p[2]) / 2).Magnitude < 1e-4, "centred on it")
		check(seg.AlwaysOnTop and seg.Adornee == workspace.Terrain, "over everything, in the world")
		eq(seg.Color3, Color3.fromRGB(0, 255, 0), "in the line's colour")
	end
	hum:Move(Vector3.zero)
	E.settings:set("showTrajectory", 0)
	M.steps(2)
end

section("a phone: no NohBoard and no MicroProfiler (both need a keyboard and mouse)")
do
	local sl = ui.classic.byPath["MainMenu.SettingsFrame.List"]
	for _, key in ipairs({ "showNohBoard", "nohboardLayout", "nohboardStyle", "nohboardMove", "nohboardCursor", "invisibleMouseSpeed", "showMicroProfiler", "microProfilerScale" }) do
		eq(sl:FindFirstChild(key), nil, "no " .. key .. " row")
	end
	local secs = {}
	for _, c in ipairs(sl:GetChildren()) do if c.Name:find("^Section_") then secs[c.Name] = true end end
	eq(secs.Section_NohBoard, nil, "no NohBoard section title")
	eq(ui.classic.byPath["MainMenu.ControlsFrame.List"]:FindFirstChild("microProfiler"), nil, "no MicroProfiler key")
	check(ui.classic.byPath["MainMenu.ControlsFrame.List"]:FindFirstChild("create") ~= nil, "(the other keys are there)")
	eq(ui.classic.byPath["MainMenu.MoreFrame.List.ToggleMicroProfiler"].Visible, false, "no Toggle MicroProfiler button in More")
	eq(E.profiler, nil, "the MicroProfiler never starts")
	for _, r in ipairs(ui.classic.helpRows) do check(r.id ~= "profiler", "no MicroProfiler help topic") end
	local phoneHelp = false
	for _, r in ipairs(ui.classic.helpRows) do if r.id == "phone" then phoneHelp = true end end
	check(phoneHelp, "a help topic about the buttons on a phone")
	check(#ui.classic.helpRows > 5, "(the other help topics are there)")
	E.settings:set("showMicroProfiler", 1) -- (a Settings file from a PC with it on)
	M.steps(3)
	eq(M.services.CoreGui:FindFirstChild("TASpectrumProfiler"), nil, "nothing shows with it on in the file")
	eq(M.hui:FindFirstChild("TASpectrumProfiler"), nil, "(nor under gethui)")
	E.settings:set("showMicroProfiler", 0)
	E.settings:set("showNohBoard", 1)
	M.steps(3)
	eq(E.nohboard.sg, nil, "NohBoard builds nothing with it on in the file")
	E.settings:set("showNohBoard", 0)
end

section("a touch laptop (touch and keyboard): the choice stays")
uis.TouchEnabled, uis.KeyboardEnabled = true, true
check(boot(30), "runs again")
ui = getgenv().__TASpectrum_T.engine.ui
M.steps(2)
eq(ui.live, "Tasability", "the saved Tasability is live (a phone only hid it)")
local E2 = getgenv().__TASpectrum_T.engine
E2.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.live, "Tasability", "Tasability can be picked")
E2.settings:set("interface", "HappaTAS")
M.steps(2)
check(ui.classic.byPath["MainMenu.SettingsFrame.List"]:FindFirstChild("interface") ~= nil, "the Interface row is there")
for _, key in ipairs({ "showNohBoard", "nohboardLayout", "nohboardStyle", "nohboardMove", "nohboardCursor", "invisibleMouseSpeed", "showMicroProfiler", "microProfilerScale" }) do
	check(ui.classic.byPath["MainMenu.SettingsFrame.List"]:FindFirstChild(key, true) ~= nil, "a keyboard: the " .. key .. " row is there")
end
check(ui.classic.byPath["MainMenu.ControlsFrame.List"]:FindFirstChild("microProfiler") ~= nil, "a keyboard: the MicroProfiler key")
eq(ui.classic.byPath["MainMenu.MoreFrame.List.ToggleMicroProfiler"].Visible, true, "a keyboard: Toggle MicroProfiler")
check(E2.profiler ~= nil, "a keyboard: the MicroProfiler starts")
do
	local found = false
	for _, r in ipairs(ui.classic.helpRows) do if r.id == "profiler" then found = true end end
	check(found, "a keyboard: the MicroProfiler help topic")
end
uis.TouchEnabled, uis.KeyboardEnabled = false, true
finish()
