-- needs: ui
-- ================================================================================================
-- TASpectrum 3.5: the TAS editor's timeline on the screen (ui/lanes), in both interfaces: click, drag, wheel, touch and
-- pinch, zoom and scroll, the exact values, edits, the frame shown; nothing while closed; a long run (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui, s, tl, ed = E.ui, E.settings, E.tl, E.editor
local Timeline = __T3("ui/lanes")
local Lanes = __T3("engine/lanes")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local W = 23
local function fill(n)
	if E.mode ~= 1 then E.modes:request("idle") M.steps(4) end
	E.modes:setRun({ { FrameTime = 0.01, TotalTime = 0.01, Cframe = { 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 } } })
	tl:resize(n)
	for i = 1, n do
		tl:set("FrameTime", i, 1, 0.01) tl:set("TotalTime", i, 1, i * 0.01)
		tl:setN("Cframe", i, i, 5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1) tl:setN("CamCframe", i, i, 7, 12, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		tl:set("Zoom", i, 1, 12) tl:set("AnimSpeed", i, 1, 1) tl:set("State", i, 1, 8)
	end
	tl:setList("Input", 11, { W }) tl:setList("Input", 21, { -W })
	tl:setList("AnimList", 1, { { 2, 0 } })
	E.modes:request("create")
	M.steps(4)
	E.modes:request("seek", { frame = 50 })
	M.steps(2)
	ed:follow()
	M.steps(12)
end

-- t: the timeline, page: its scrolling page
local function both(t, page, name)
	section(name .. ": the whole run, then clicks")
	fill(100)
	page.CanvasPosition = Vector2.new(0, math.max(0, t.gui.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y - 30))
	M.steps(1)
	local area = t.area
	local w, scale = t:width()
	local function at(f, row) -- the middle of frame f on the screen
		return Vector2.new(area.AbsolutePosition.X + (f - 0.5 - t.first) * t.ppf * scale, area.AbsolutePosition.Y + (row or 40) * scale)
	end
	local function pieces(row) -- how many pieces a row has, and the first one's place and size
		local out, y = {}, 15 + Lanes.ROWS[row].y
		for i = 1, t.used do
			local p = t.pieces[i]
			if p.Position.Y.Offset >= y and p.Position.Y.Offset < y + Lanes.ROWS[row].h then out[#out + 1] = p end
		end
		return out
	end
	local function range() local a, b = ed:range() return a .. "-" .. b end
	near(t.ppf, w / 100, 1e-6, "all 100 frames fit")
	eq(t.texts[1].Text, "Frame 50 of 100, 0.5 s in, 0.01 s long", "the frame shown: its values")
	near(t.now.Position.X.Offset, 49.5 * t.ppf, 1.01, "and its line")
	local held = pieces(1)
	eq(#held, 1, "W: one piece")
	near(held[1].Position.X.Offset, 10 * t.ppf, t.ppf * 1.01, "from frame 11") near(held[1].Size.X.Offset, 10 * t.ppf, t.ppf * 2.01, "ten frames long")
	UIH.click(at(20))
	eq(range(), "20-20", "a click picks a frame")
	eq(t.texts[1].Text:match("^Frame %d+"), "Frame 20", "its values")
	near(t.select.Position.X.Offset, 19 * t.ppf, 0.51, "marked") near(t.select.Size.X.Offset, t.ppf, 1, "one frame wide")
	UIH.drag(at(30), at(41))
	eq(range(), "30-41", "a drag picks a range")
	UIH.drag(at(41), at(33))
	eq(range(), "33-41", "backwards too")
	near(t.select.Size.X.Offset, 9 * t.ppf, 1.01, "all of it marked")
	eq(E.frame, 50, "the frame shown stays")
	UIH.move(at(15))
	eq(t.texts[1].Text:match("^Frame %d+") .. " " .. t.texts[2].Text:match("^Keys %w+"), "Frame 15 Keys W", "the pointer on a frame: its exact values")
	eq(range(), "33-41", "the range stays")
	eq(page.ScrollingEnabled, false, "the page doesn't scroll under the pointer")
	UIH.move(area.AbsolutePosition + Vector2.new(20, -8))
	eq(page.ScrollingEnabled, true, "beside it, it does")
	eq(t.texts[1].Text:match("^Frame %d+"), "Frame 33", "the first picked frame again")

	section(name .. ": zoom and scroll")
	local before = t.ppf
	UIH.wheel(at(20), 2)
	check(t.ppf > before * 1.5, "the wheel zooms in")
	near((at(20).X - area.AbsolutePosition.X) / scale, 19.5 * before, 1.5, "at the pointer")
	for _ = 1, 20 do UIH.wheel(at(20), 1) end
	eq(t.ppf, 28, "down to single frames") check(w / t.ppf < 25, "a few frames in the view")
	near(#pieces(1), 1, 0, "W still one piece")
	check(t.names[1].Visible and t.names[1].Text == "walk", "the animation's name")
	eq(t.ticks[1].text.Visible, true, "frame numbers")
	local f0 = tonumber(t.ticks[1].text.Text)
	near(t.ticks[1].line.Position.X.Offset, (f0 - 1 - t.first) * t.ppf, 1, "in the right place")
	UIH.click(at(22))
	eq(range(), "22-22", "exactly the frame clicked")
	UIH.drag(at(20), at(23))
	eq(range(), "20-23", "a short range")
	UIH.click(t.buttons.Out)
	near(t.ppf, 28 / 1.6, 0.01, "-") UIH.click(t.buttons.In) eq(t.ppf, 28, "+")
	local bar = t.bar
	local function onBar(a) return Vector2.new(bar.AbsolutePosition.X + a * bar.AbsoluteSize.X, bar.AbsolutePosition.Y + bar.AbsoluteSize.Y / 2) end
	UIH.click(onBar(0.999))
	near(t.first, 100 - w / t.ppf, 0.01, "the bar: to the end")
	UIH.drag(UIH.center(t.thumb), onBar(0))
	eq(t.first, 0, "dragged to the start")
	-- a drag past the edge goes on
	UIH.press(at(5))
	UIH.move(Vector2.new(area.AbsolutePosition.X + area.AbsoluteSize.X + 30, at(5).Y))
	M.steps(30)
	local a, b = ed:range()
	check(a == 5 and b > math.floor(w / t.ppf) + 3, "past the edge it scrolls on (" .. a .. "-" .. b .. ")")
	M.steps(400)
	eq(range(), "5-100", "up to the end")
	UIH.release(at(90))
	UIH.click(t.buttons.Whole)
	near(t.ppf, w / 100, 1e-6, "All: the whole run")
	UIH.wheel(at(50), -3)
	near(t.ppf, w / 100, 1e-6, "never further out than that")

	section(name .. ": edits, undo, typed ranges, the frame shown")
	UIH.drag(at(60), at(69))
	eq(#pieces(4), 0, "no D")
	ed:act("write", "keys", "D")
	M.step(1 / 60)
	local d = pieces(4)
	eq(#d, 1, "D shows on the next frame") near(d[1].Size.X.Offset, 10 * t.ppf, t.ppf * 2.01, "ten frames of it")
	eq(#pieces(1), 1, "W as it was")
	ed:act("undo")
	M.step(1 / 60)
	eq(#pieces(4), 0, "undone") 
	for _ = 1, 20 do UIH.wheel(at(5), 1) end
	UIH.move(area.AbsolutePosition + Vector2.new(20, -8))
	ed:setRange(80, 82)
	M.steps(2)
	check(t.first <= 79 and t.first + w / t.ppf >= 82, "a range typed in comes into view")
	ed:follow()
	E.modes:request("seek", { frame = 12 })
	M.steps(2)
	check(t.first <= 11 and t.first + w / t.ppf >= 12, "so does the frame shown")
	UIH.click(t.buttons.Whole)

	section(name .. ": touch")
	local function touch(state, p) M.touch(state, p.X, p.Y + M.inset) end
	touch("begin", at(25)) touch("end", at(25))
	eq(range(), "25-25", "a tap")
	touch("begin", at(25)) touch("move", at(28)) 
	eq(page.ScrollingEnabled, false, "the page stays while a finger is on it")
	touch("move", at(35)) touch("end", at(35))
	eq(range(), "25-35", "a drag") eq(page.ScrollingEnabled, true, "then the page scrolls again")
	-- two fingers
	local uis = game:GetService("UserInputService")
	local function finger(p) return M.input(Enum.UserInputType.Touch, nil, Enum.UserInputState.Begin, Vector3.new(p.X, p.Y, 0)) end
	local function go(f, p) f.Position = Vector3.new(p.X, p.Y, 0) uis.InputChanged:Fire(f, true) end
	local f1, f2 = finger(at(45)), finger(at(55))
	local mid = at(50)
	uis.InputBegan:Fire(f1, true)
	uis.InputBegan:Fire(f2, true)
	eq(range(), "25-35", "two fingers pick nothing")
	local was = t.ppf
	local p1 = at(35)
	go(f1, p1) go(f2, mid + (mid - p1))
	check(t.ppf > was * 2, "apart: closer (" .. t.ppf / was .. " times)")
	near(at(50).X, mid.X, 2, "around the middle of them")
	local first = t.first
	go(f1, Vector2.new(f1.Position.X - 40, mid.Y)) go(f2, Vector2.new(f2.Position.X - 40, mid.Y))
	check(t.first > first, "both moved: it scrolls")
	uis.InputEnded:Fire(f1, true)
	go(f2, at(50))
	eq(range(), "25-35", "the finger left does nothing") 
	uis.InputEnded:Fire(f2, true)
	eq(page.ScrollingEnabled, true, "the page again")
	touch("begin", UIH.center(t.buttons.Whole)) touch("end", UIH.center(t.buttons.Whole))
	near(t.ppf, w / 100, 1e-6, "a tap on All")

	section(name .. ": recording, no frames, a long run")
	E.modes:request("unpause")
	M.steps(30)
	check(t.lanes.n >= tl:count() - 1 and t.lanes.n > 35 and t.now.Visible, "it goes along while recording (" .. t.lanes.n .. " frames)")
	E.modes:request("pause")
	M.steps(4)
	E.modes:deleteTas() E.modes:deleteTas()
	M.steps(12)
	eq(t.used .. " " .. tostring(t.now.Visible) .. " " .. t.texts[1].Text, "0 false ", "no frames: empty")
	UIH.click(Vector2.new(area.AbsolutePosition.X + 30, area.AbsolutePosition.Y + 30))
	fill(60000)
	M.steps(200)
	eq(t.lanes:busy(), false, "a run of 60000 frames read")
	check(#t.pieces < 1500, "only what shows is drawn: " .. #t.pieces .. " pieces")
	eq(#pieces(1), 1, "W on ten frames of 60000 shows")
	UIH.move(area.AbsolutePosition + Vector2.new(20, -8))
	M.steps(12)
	local clock = os.clock
	os.clock = M.realClock
	local c0 = os.clock()
	for _ = 1, 100 do t:update(1 / 60) end
	local idle = (os.clock() - c0) / 100
	c0 = os.clock()
	for i = 1, 100 do t:zoom(i % 2 == 0 and 1.01 or 1.6, 100) t:update(0) end
	local move = (os.clock() - c0) / 100
	check(idle < 0.001 and move < 0.02, string.format("quick: still %.3f ms, zooming %.2f ms", idle * 1000, move * 1000))
	M.realPrint(string.format("%s: %d pieces, still %.3f ms, zooming %.2f ms a frame", name, #t.pieces, idle * 1000, move * 1000))
	os.clock = clock
	UIH.click(t.buttons.Whole)
	fill(100)
end

do
	local c = ui.classic
	c.menu.Visible = true
	M.steps(2)
	c:tab("Editor")
	M.steps(2)
	local e = c.editor
	local t = e.lines
	both(t, e.page, "HappaTAS")
	section("HappaTAS: the card and the fields follow it")
	UIH.click(Vector2.new(t.area.AbsolutePosition.X + 50, t.area.AbsolutePosition.Y + 50))
	eq(e.title.Text, ed:title(), "the title") eq(e.from.Text, tostring((ed:range())), "From") eq(e.rows.position.box.Text, ed:read("position"), "a field")
	s:set("classicFieldOutline", "FF0000")
	M.steps(1)
	eq(t.pieces[1].BackgroundColor3, Color3.fromRGB(255, 0, 0), "its colours follow HappaTAS Look")
	s:set("classicFieldOutline", "Auto")
	section("HappaTAS: closed")
	c:tab("Help")
	eq(#t.conns, 0, "no listeners")
	local seen = 0
	local update = t.lanes.update
	t.lanes.update = function(...) seen = seen + 1 return update(...) end
	ed:setRange(3, 4) ed:act("write", "zoom", "4")
	M.steps(20)
	eq(seen, 0, "nothing runs")
	c:tab("Editor")
	check(seen > 0 and #t.conns > 0, "open again")
	t.lanes.update = nil
	c.menu.Visible = false
	eq(#t.conns, 0, "the menu closed")
	eq(e.page.ScrollingEnabled, true, "the page as it was")
end

do
	s:set("interface", "Tasability")
	M.steps(2)
	local cp = ui.compact
	if cp.folded then cp:setFolded(false) end
	cp:showTab("editor")
	M.steps(2)
	local e = cp.editorPage
	local t = e.lines
	both(t, e.scroll, "Tasability")
	section("Tasability: resized, covered, closed")
	local w = t:width()
	cp:place(cp.x, cp.y, 560, 460)
	M.steps(2)
	check(t:width() < w - 60, "a narrower window: narrower") near(t.ppf, t:width() / 100, 1e-6, "still the whole run")
	local a, b = ed:range()
	local cover = Instance.new("Frame")
	cover.Position, cover.Size = UDim2.new(0, 0, 0, 0), UDim2.new(0, 4000, 0, 4000)
	cover.Parent = ui.root.gui
	local rect = ui.pointer:add({ gui = cover, z = 10000 })
	UIH.click(Vector2.new(t.area.AbsolutePosition.X + 90, t.area.AbsolutePosition.Y + 50))
	local a2, b2 = ed:range()
	eq(a2 .. "-" .. b2, a .. "-" .. b, "a window in front of it takes the click")
	ui.pointer:remove(rect)
	cover:Destroy()
	s:set("accentColor", "FF0000")
	M.steps(1)
	eq(t.pieces[1].BackgroundColor3, Color3.fromRGB(255, 0, 0), "the accent colour")
	cp:showTab("help")
	eq(#t.conns, 0, "closed: no listeners")
end
finish()
