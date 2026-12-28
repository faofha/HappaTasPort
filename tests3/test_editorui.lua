-- needs: ui
-- ================================================================================================
-- TASpectrum 3.5: the Editor tab in both interfaces: made and working only while it is on screen, the frames to edit,
-- every field, keys, Set / Add, Undo / Redo, messages (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui, s, tl, ed = E.ui, E.settings, E.tl, E.editor
local Compact = __T3("ui/compact/compact")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local N = 30
local function run()
	local out = {}
	for i = 1, N do
		out[i] = { FrameTime = 0.02, TotalTime = math.round(i * 0.02 * 1e6) / 1e6, Cframe = { i, 5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 },
			Velocity = { Linear = { 16, 0, 0 }, Angular = { 0, 0, 0 } }, State = 8, CamCframe = { i, 7, 12, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Zoom = 12,
			ShiftLock = 0, Input = i == 5 and { 23 } or {}, MX = 100, MY = 50, UVX = 0.1, UVY = 0.1,
			Anim = { Pose = 1, JumpTime = 0, Speed = 1, Anims = i == 1 and { { 1, 0 } } or {}, Time = i * 0.02 } }
	end
	if E.mode ~= 1 then E.modes:request("idle") M.steps(4) end
	E.modes:setRun(out)
	E.modes:request("create")
	M.steps(4)
	E.modes:request("seek", { frame = 10 })
	M.steps(1)
	ed:follow()
	ed.add = false
end
run()

-- what both pages have, by the same names: open(), box(key), pick(key, value), key(name), keyOn(name), press(button)
local function both(p)
	local function text(key) return p.box(key).Text end
	local function typed(key, t, enter) UIH.typeInto(p.box(key), t, enter) M.steps(1) end
	run()
	M.steps(8)
	eq(p.title.Text, "Frame 10 of 30", "the frame shown")
	eq(p.line.Text, "What you type goes into these frames only", "a hint")
	eq(p.from.Text .. "|" .. p.to.Text, "10|10", "from and to")
	eq(text("position"), "10, 5, 0", "its position") eq(text("frameTime"), "0.02", "its length") eq(text("keys"), "W", "its keys")
	eq(p.value("animation"), "idle", "its animation") eq(p.value("state"), "Running", "its state")
	for key in pairs(ed.byKey) do
		if key ~= "shiftLock" then check(p.value(key) ~= "", key .. " shows something") end
	end
	typed("position", "1, 2, 3")
	eq(tl:get("Cframe", 10, 1), 1, "typed: written") eq(tl:get("Cframe", 11, 1), 11, "the next frame stays")
	eq(p.line.Text, "Edited: Position (frame 10)", "and it says so")
	eq(text("position"), "1, 2, 3", "shown")
	typed("position", "1, 2")
	check(p.line.Text:find("3 numbers"), "what it needs: " .. p.line.Text)
	eq(text("position"), "1, 2, 3", "the value again")
	p.press(p.undo)
	eq(tl:get("Cframe", 10, 1), 10, "Undo") eq(text("position"), "10, 5, 0", "shown")
	p.press(p.redo)
	eq(tl:get("Cframe", 10, 1), 1, "Redo")
	p.press(p.undo)
	-- the frames
	E.modes:request("seek", { frame = 12 })
	M.steps(10)
	eq(p.title.Text, "Frame 12 of 30", "it follows the frame shown")
	UIH.typeInto(p.from, "8")
	eq(p.title.Text, "Frame 8 of 30", "a frame typed")
	UIH.typeInto(p.to, "11")
	eq(p.title.Text, "Frames 8 - 11 of 30", "a range")
	UIH.typeInto(p.from, "9")
	eq(p.title.Text, "Frames 9 - 11 of 30", "its start moved")
	UIH.typeInto(p.from, "20")
	eq(p.title.Text, "Frame 20 of 30", "past its end")
	UIH.typeInto(p.to, "x")
	eq(p.title.Text .. "|" .. p.to.Text, "Frame 20 of 30|20", "not a number: as it was")
	p.press(p.all)
	eq(p.title.Text, "Frames 1 - 30 of 30", "All")
	p.press(p.this)
	eq(p.title.Text, "Frame 12 of 30", "This frame")
	-- a box left without a change writes nothing, Enter writes the first frame's value over the range
	UIH.typeInto(p.from, "8") UIH.typeInto(p.to, "11")
	local v = tl.version
	typed("position", "8, 5, 0", false)
	eq(tl.version, v, "left as it was: nothing written")
	typed("position", "8, 5, 0", true)
	eq(tl:get("Cframe", 11, 1), 8, "Enter: into the whole range")
	p.press(p.undo)
	-- Add
	p.press(p.add)
	eq(text("position") .. "|" .. p.box("position").PlaceholderText, "|8, 5, 0", "Add: an empty box, the value in grey")
	typed("position", "", true)
	eq(tl:get("Cframe", 9, 1), 9, "nothing typed: nothing added")
	typed("position", ", 10,")
	eq(tl:get("Cframe", 8, 2) .. " " .. tl:get("Cframe", 11, 2) .. " " .. tl:get("Cframe", 12, 2), "15 15 5", "ten up")
	p.press(p.undo)
	p.press(p.set)
	eq(text("position"), "8, 5, 0", "Set to: the value back in the box")
	-- keys
	eq(p.keyOn("W"), true, "W is lit") eq(p.keyOn("D"), false, "D isn't")
	p.press(p.key("D"))
	eq(E.inputs:describe(E.inputs:heldAt(tl, 9)), "D W", "a click holds it") eq(p.keyOn("D"), true, "lit")
	eq(E.inputs:describe(E.inputs:heldAt(tl, 12)), "W", "not after the range")
	p.press(p.key("D"))
	eq(E.inputs:describe(E.inputs:heldAt(tl, 9)), "W", "again: let go")
	typed("keys", "a rmb")
	eq(E.inputs:describe(E.inputs:heldAt(tl, 11)), "A RMB", "typed keys")
	-- lists and the switch
	p.pick("animation", "dance2")
	eq(E.anim:stateAt(tl, 10).number, 8, "an animation from the list") eq(p.value("animation"), "dance2", "shown")
	typed("animTime", "1.2") typed("animSpeed", "0.25")
	near(E.anim:stateAt(tl, 11).time, 1.2 + 3 * 0.02 * 0.25, 2e-3, "from 1.2, a quarter as fast")
	eq(E.anim:stateAt(tl, 12).number, 1, "the next frame as before")
	p.pick("state", "Climbing")
	eq(tl:get("State", 11, 1), Enum.HumanoidStateType.Climbing.Value, "a state from the list")
	p.pick("shiftLock")
	eq(tl:get("ShiftLock", 8, 1), 1, "shift lock on")
	p.pick("shiftLock")
	eq(tl:get("ShiftLock", 8, 1), 0, "and off")
	-- typing isn't written over by a refresh
	local b = p.box("zoom")
	b:CaptureFocus()
	b.Text = "3"
	E.modes:request("seek", { frame = 14 })
	M.steps(10)
	eq(b.Text, "3", "what is being typed stays")
	M.focusedBox = nil
	b.FocusLost:Fire(true, nil)
	eq(tl:get("Zoom", 8, 1), 3, "then written")
	-- not now
	E.modes:request("unpause")
	M.steps(10)
	eq(p.line.Text, "Pause to edit frames", "recording")
	eq(text("position"), "", "no values then")
	E.modes:request("pause")
	M.steps(10)
	E.modes:request("idle")
	M.steps(10)
	eq(p.line.Text, "Go to Create to edit frames", "Idle")
end

section("HappaTAS: nothing until the tab is opened")
do
	local c = ui.classic
	local b = c.byPath
	eq(c.editor, nil, "not made")
	c.menu.Visible = true
	M.steps(2)
	eq(#b["MainMenu.EditorFrame"]:GetChildren(), 0, "an empty frame")
	b["MainMenu.EditorToggle"].MouseButton1Click:Fire()
	eq(b["MainMenu.EditorFrame"].Visible, true, "a click shows it")
	local e = c.editor
	check(e ~= nil and e.conn ~= nil, "made, and looking for changes")
	c.menu.Visible = false
	eq(e.conn, nil, "the menu closed: nothing runs")
	c.menu.Visible = true
	check(e.conn ~= nil, "open again")
	c:tab("Help")
	eq(e.conn, nil, "another tab: nothing runs")
	c:tab("Editor")
	local w = e.page.CanvasSize.Y.Offset
	check(w > 500, "it scrolls (" .. w .. ")")
	both({ title = e.title, line = e.line, from = e.from, to = e.to, undo = e.undo, redo = e.redo, set = e.set, add = e.add,
		this = e.card.This, all = e.card.All,
		press = function(g) g.MouseButton1Click:Fire() end,
		box = function(k) return e.rows[k].box end,
		value = function(k) return (e.rows[k].box or e.rows[k].pick).Text end,
		key = function(n) return e.quick[n] end, keyOn = function(n) return e.quick[n].BackgroundTransparency < 0.5 end,
		pick = function(k, v)
			local r = e.rows[k]
			r.pick.MouseButton1Click:Fire()
			if not v then return end
			for _, o in ipairs(r.list.Scroll:GetChildren()) do if o.Text == v then o.MouseButton1Click:Fire() return end end
			error("no option " .. v)
		end })
	e.rows.state.pick.MouseButton1Click:Fire()
	eq(e.rows.state.list, nil, "no list while nothing can be edited")
	for key, r in pairs(e.rows) do eq(r.gui.N.Text, ed.byKey[key].label, key .. "'s name") end
	s:set("classicSectionTitle", "FF0000")
	local h = e.list["Section_Camera"]
	eq(h.TextColor3, Color3.fromRGB(255, 0, 0), "the section titles follow HappaTAS Look")
	s:set("classicSectionTitle", "Auto")
end

section("Tasability: an EDITOR tab after PATHFINDER")
do
	eq(Compact.TABS[5], "editor", "the fifth tab")
	eq(#Compact.TABS, 7, "seven tabs")
	s:set("interface", "Tasability")
	M.steps(2)
	local cp = ui.compact
	eq(ui.classic.editor.conn, nil, "HappaTAS's stops with it")
	eq(cp.editorPage, nil, "not made")
	run()
	cp:showTab("editor")
	M.steps(1)
	local e = cp.editorPage
	check(e ~= nil and e.conn ~= nil, "made, and looking for changes")
	eq(cp.tabs.editor.label.Text, "EDITOR", "its name")
	for _, how in ipairs({ { function() cp:setFolded(true) end, function() cp:setFolded(false) end, "folded" },
		{ function() cp:showTab("help") end, function() cp:showTab("editor") end, "another tab" },
		{ function() ui:toggle() end, function() ui:toggle() end, "hidden by the Menu key" } }) do
		how[1]() M.steps(1)
		eq(e.conn, nil, how[3] .. ": nothing runs")
		how[2]() M.steps(1)
		check(e.conn ~= nil, "and on again")
	end
	local function segs() return e.mode.tabs end
	both({ title = e.title, line = e.line, from = e.from.box, to = e.to.box, undo = e.undo, redo = e.redo, set = segs()["Set to"], add = segs().Add,
		this = e.this, all = e.all,
		press = function(g) UIH.scrollInto(g.gui) UIH.click(g.gui) M.steps(1) end,
		box = function(k) return e.rows[k].part.box end,
		value = function(k) local p = e.rows[k].part return p.box and p.box.Text or p.valueLabel.Text end,
		key = function(n) return e.quick[n] end, keyOn = function(n) return e.quick[n].active end,
		pick = function(k, v)
			local p = e.rows[k].part
			UIH.scrollInto(p.gui)
			UIH.click(p.button or p.gui)
			M.steps(1)
			if not v then return end
			for _, o in ipairs(p.list:GetDescendants()) do
				if o:IsA("TextLabel") and o.Text == v then
					local sf = p.list:FindFirstChild("Scroll")
					if sf then sf.CanvasPosition = Vector2.new(0, math.max(0, o.Parent.Position.Y.Offset - 60)) M.steps(1) end
					UIH.click(o)
					M.steps(1)
					return
				end
			end
			error("no option " .. v)
		end })
	s:set("interface", "HappaTAS")
	M.steps(2)
	eq(e.conn, nil, "HappaTAS chosen: nothing runs")
end
finish()
