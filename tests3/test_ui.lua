-- needs: ui
-- ================================================================================================
-- TASpectrum: the interface together (V3.12: TASpectrum and Tasability; the New interface is gone): TASpectrum at
-- the start, record / save / load / Test with its menu open; Tasability: every page and panel open while recording
-- (no click reaches the engine), save / load / merge through its Library panel, an accent change restyles it in one
-- frame; the MicroProfiler over both; then Unload leaves nothing and a re-run opens TASpectrum (headless mock)
-- ================================================================================================
local UIS0 = game:GetService("UserInputService")
local before = { began = UIS0.InputBegan:Count(), changed = UIS0.InputChanged:Count(), ended = UIS0.InputEnded:Count() }
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local wm = ui.wm
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local CoreGui = game:GetService("CoreGui")
local function guis(name)
	local n = 0
	for _, d in ipairs(CoreGui:GetDescendants()) do if d.Name == name then n = n + 1 end end
	return n
end
local function waitIdle()
	local g = 0
	while E.busy and g < 2000 do M.step(1 / 60); g = g + 1 end
	M.steps(2)
	return not E.busy
end
-- (only characters every listed font has: live, these drew as empty boxes in all 12 fonts; × ▼ ← … • are in
-- every one, both weights)
local FONT_OK = { ["×"] = true, ["▼"] = true, ["←"] = true, ["…"] = true, ["•"] = true }
local function fontBad(root)
	local bad = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			for _, s in ipairs({ d.Text, d:IsA("TextBox") and d.PlaceholderText or "" }) do
				for _, c in utf8.codes(s) do
					local ch = utf8.char(c)
					-- (emoji: Roblox draws them from its emoji font, V2's log has one)
					if c > 127 and c < 0x1F000 and not FONT_OK[ch] then bad[#bad + 1] = d.Name .. " " .. ch end
				end
			end
		end
	end
	return bad
end

section("start: TASpectrum")
eq(ui.live, "HappaTAS", "TASpectrum is live")
eq(guis("TASpectrumClassic"), 1, "its ScreenGui")
local c = ui.classic
eq(c.menu.Visible, false, "its menu closed")
eq(E.modalOpen(), false, "the mouse isn't freed")
eq(ui.root.gui.Enabled, false, "the shared windows hidden")

section("TASpectrum: record, save, load and Test with its menu open")
UIH.key(Enum.KeyCode.M) -- (the Menu key opens V2's menu)
M.steps(1)
eq(c.menu.Visible, true, "V2's menu open")
eq(E.modalOpen(), true, "the mouse is freed")
E.modes:request("create")
M.steps(3)
E.modes:request("unpause")
M.steps(3)
local nc = E.tl:count()
UIH.click(UIH.center(c.menu))
UIH.click(UIH.center(c.menu))
M.steps(120, 1 / 60)
eq(E.paused, false, "clicks on V2's menu never paused")
check(E.tl:count() > nc + 100, "frames recorded meanwhile (" .. E.tl:count() - nc .. ")")
E.modes:request("pause")
M.steps(3)
local cn = E.tl:count()
c:tab("Saves")
M.steps(1)
local sv = c.saves
sv.addSlot.MouseButton1Click:Fire()
M.steps(1)
local slot = sv.slots[#sv.slots]
slot.save.MouseButton1Click:Fire()
if slot.save.Text == "Sure?" then slot.save.MouseButton1Click:Fire() end
check(waitIdle(), "saved from a slot")
E.modes:request("idle")
M.steps(2)
E.modes:setRun({})
M.steps(2)
slot.load.MouseButton1Click:Fire()
check(waitIdle(), "loaded from it")
eq(E.tl:count(), cn, "the run as saved")
E.modes:request("test")
M.steps(30)
eq(E.mode, 3, "Test with TASpectrum live")
E.modes:request("idle")
M.steps(3)
eq(E.mode, 1, "Idle")
local badC = fontBad(c.gui)
eq(#badC, 0, "TASpectrum: no character a font lacks (" .. table.concat(badC, ", ") .. ")")
UIH.key(Enum.KeyCode.M)
M.steps(1)
eq(c.menu.Visible, false, "the Menu key closes it")

section("Tasability: every page and panel while recording")
E.settings:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
eq(ui.live, "Tasability", "Tasability is live")
eq(cp.gui.Visible, true, "its window shows")
eq(E.modalOpen(), true, "the mouse is freed")
cp:setPanel("library", true)
cp:setPanel("inspector", true)
M.steps(2)
E.modes:request("create")
M.steps(3)
E.modes:request("unpause")
M.steps(3)
check(E.mode == 2 and not E.paused, "recording")
local n0 = E.tl:count()
for _, id in ipairs({ "settings", "help", "more", "controls" }) do
	UIH.click(cp.tabs[id].gui)
	M.steps(1)
	UIH.click(UIH.center(cp.pages[id]))
	M.steps(1)
end
UIH.click(UIH.center(cp.titleBar))
UIH.click(UIH.center(cp.panels.library.body))
UIH.click(UIH.center(cp.panels.inspector.body))
M.steps(120, 1 / 60)
eq(E.paused, false, "clicks on Tasability never paused")
check(E.tl:count() > n0 + 100, "frames recorded meanwhile (" .. E.tl:count() - n0 .. ")")

section("Tasability: save, load and merge through its Library panel")
E.modes:request("pause")
M.steps(3)
local saved = E.tl:count()
local lw = cp.hosted.library.obj
UIH.typeInto(lw.nameField.box, "Together")
UIH.click(lw.buttons.save.gui)
check(waitIdle(), "saved")
eq(E.persist:dirty(), false, "nothing unsaved")
lw.select("Together.tas")
UIH.click(lw.buttons.load.gui)
check(waitIdle(), "loaded")
eq(E.tl:count(), saved, "the run as saved")
lw.select("Together.tas")
UIH.click(lw.buttons.merge.gui)
check(waitIdle(), "read for a merge")
eq(wm:isOpen("merge"), true, "the Merge window")
eq(ui.mergeWin.state, "choose", "Before / After offered")
UIH.click(ui.mergeWin.buttons.cancel.gui)
M.steps(2)
eq(wm:isOpen("merge"), false, "cancelled")
eq(E.merge, false, "no merge")

section("clicks on the interface are the interface's (Active panels: Roblox marks them game processed)")
-- (live: a click on a window reached the game as not processed, so an equipped tool would fire)
eq(cp.gui.Active, true, "Tasability's window")
cp:showTab("settings")
M.steps(1)
local iface = cp.settingsPage.rows.interface.part
UIH.scrollInto(iface.gui)
UIH.click(iface.button)
M.steps(1)
local catcher = ui.root.gui:FindFirstChild("PopoverCatcher", true)
check(catcher ~= nil, "a dropdown is open")
eq(catcher and catcher.Active, true, "a popover's full-screen catcher (a click outside it closes it, the game gets nothing)")
local bad = fontBad(ui.root.gui) -- (the dropdown's list too)
eq(#bad, 0, "Tasability: no character a font lacks (" .. table.concat(bad, ", ") .. ")")
UIH.key(Enum.KeyCode.Escape)
M.steps(1)
ui.toast:add("hello")
eq(ui.toast.items[#ui.toast.items].glass.panel.Active, false, "a toast lets clicks through")

section("toasts fade in and out; a kept one stays until cleared (3.42)")
do
	local t = ui.toast
	for _, item in ipairs(table.clone(t.items)) do t:remove(item, true) end
	local item = t:add("faded")
	near(item.label.TextTransparency, 1, 0.05, "starts see-through")
	M.steps(30, 1 / 60)
	near(item.label.TextTransparency, 0, 0.01, "fades in")
	M.steps(200, 1 / 60)
	eq(table.find(t.items, item), nil, "gone after 3 s")
	ui.E.bus:emit("status", "Pathfinding.", false, "auto.plan")
	local kept = t.items[#t.items]
	eq(kept.key, "auto.plan", "a kept message")
	ui.E.bus:emit("status", "Pathfinding..", false, "auto.plan")
	eq(#t.items, 1, "the same key: no second toast")
	eq(kept.label.Text, "Pathfinding..", "its text changes")
	M.steps(400, 1 / 60)
	eq(t.items[1], kept, "still there after 6 s")
	for i = 1, 4 do t:add("m" .. i) end
	check(table.find(t.items, kept) ~= nil, "more messages push out the others, not it")
	ui.E.bus:emit("statusClear", "auto.plan")
	eq(table.find(t.items, kept), nil, "cleared")
	near(kept.label.TextTransparency, 0, 0.01, "fading out from shown")
	M.steps(30, 1 / 60)
	eq(kept.gui.Parent, nil, "destroyed after the fade")
	for _, it in ipairs(table.clone(t.items)) do t:remove(it, true) end
end

section("an accent change restyles Tasability in one frame")
E.settings:set("accentColor", "#00C080")
local acc = Color3.fromHex("00C080")
eq(cp.tabs.settings.label.TextColor3, acc, "the active tab's text")
eq(cp.controls.run.title.TextColor3, acc, "a section title")
E.settings:set("accentColor", "#3FB950")

section("pause, Test, Idle")
E.modes:request("pause")
M.steps(3)
eq(E.paused, true, "paused")
E.modes:request("test")
M.steps(30)
eq(E.mode, 3, "testing with the window open")
E.modes:request("idle")
M.steps(3)
eq(E.mode, 1, "Idle")
M.steps(60, 1 / 60) -- (the settings file is written a moment later)

section("the MicroProfiler over both interfaces (phase 6)")
E.settings:set("showMicroProfiler", 1)
M.steps(3)
local prof = E.profiler
local pg = CoreGui:FindFirstChild("TASpectrumProfiler")
check(prof.active and pg ~= nil and pg.Enabled, "open, in CoreGui")
check(T.pipe.profiler ~= nil and __T3("engine/plugins").prof ~= nil, "the kernel feeds it")
check(prof.active and pg.DisplayOrder > ui.root.gui.DisplayOrder, "above Tasability")
E.settings:set("interface", "HappaTAS")
M.steps(3)
check(prof.active and pg.Parent ~= nil and pg.DisplayOrder > ui.classic.gui.DisplayOrder, "still open above TASpectrum")
local p0n = prof.Snapshot().recorded
M.steps(5, 16 / 1000)
check(prof.Snapshot().recorded > p0n, "still counting after the switch")
E.settings:set("interface", "Tasability")
M.steps(3)
do -- (review: the pointer hit-tests its own rects, so a press on the profiler also reached the window under it)
	prof.SetMode("Detailed") -- (covers the screen below its menu bar)
	M.steps(3)
	cp:place(400, 300)
	M.steps(2)
	local tc = UIH.center(cp.titleBar)
	check(prof.IsMouseOver(Vector2.new(tc.X, tc.Y + M.inset)), "Tasability's title bar is under the Detailed view")
	local p0 = cp.gui.AbsolutePosition
	UIH.drag(tc, tc + Vector2.new(-200, 150), 6)
	M.steps(3)
	eq(tostring(cp.gui.AbsolutePosition), tostring(p0), "a drag on the profiler doesn't move the window under it")
	cp:showTab("controls")
	M.steps(1)
	local b = cp.tabs.help.gui
	local bc = UIH.center(b)
	check(prof.IsMouseOver(Vector2.new(bc.X, bc.Y + M.inset)), "the HELP tab is under the Detailed view")
	UIH.click(b)
	M.steps(3)
	eq(cp.tab, "controls", "a click on the profiler doesn't press the tab under it")
	prof.SetMode("Frame")
	M.steps(3)
	UIH.click(b)
	M.steps(3)
	eq(cp.tab, "help", "with the profiler's bar out of the way the tab works")
end
E.settings:set("interface", "HappaTAS") -- (TASpectrum again for the re-run below)
M.steps(60, 1 / 60) -- (the settings file is written a moment later)

section("Unload leaves nothing")
getgenv().__TASpectrum.Unload()
M.steps(2)
eq(guis("TASUserInterface"), 0, "no shared interface")
eq(guis("TASpectrumClassic"), 0, "no HappaTAS interface")
eq(E.inputs.mouseOverOwn, nil, "the engine's pointer hook cleared")
eq(E.modalOpen, nil, "E.modalOpen cleared")
eq(E.modal, nil, "E.modal cleared")
-- (review: sliders, fields and popovers kept their InputBegan connections, and with them the old engine)
eq(UIS0.InputBegan:Count(), before.began, "no InputBegan connection left")
eq(UIS0.InputChanged:Count(), before.changed, "no InputChanged connection left")
eq(UIS0.InputEnded:Count(), before.ended, "no InputEnded connection left")
eq(T.pipe.timing, false, "the pipeline isn't timed")
eq(guis("TASpectrumProfiler"), 0, "no MicroProfiler")
eq(T.pipe.profiler, nil, "the pipeline doesn't feed a profiler")
eq(__T3("engine/plugins").prof, nil, "nor do the plugins and guards")
local boxes = 0
for _, ch in ipairs(workspace.CurrentCamera:GetChildren()) do
	if ch.Name == "startHitbox" or ch.Name == "endHitbox" then boxes = boxes + 1 end
end
eq(boxes, 0, "no merge boxes")
UIH.key(Enum.KeyCode.M)
eq(ui.root.gui.Parent, nil, "the Menu key does nothing any more")

section("a re-run opens TASpectrum")
check(boot(30), "the script runs again")
local ui2 = getgenv().__TASpectrum_T.engine.ui
M.steps(2)
eq(ui2.live, "HappaTAS", "TASpectrum is live")
check(ui2.classic ~= nil and ui2.classic.gui.Parent ~= nil, "its interface built")
eq(guis("TASpectrumClassic"), 1, "one TASpectrum ScreenGui")
finish()
