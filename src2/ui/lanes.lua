-- ================================================================================================
--  TIMELINE  (TASpectrum ui, 3.5): the TAS editor's timeline, the same in both interfaces: the run's frames from left to
--  right, a row a key and a row a value (engine/lanes has the numbers), the frames being edited, the frame shown, and the
--  exact values of the frame under the pointer.
--    mouse: click a frame, drag over a range (past the edge it scrolls on), the wheel zooms at the pointer
--    touch: tap, drag, two fingers zoom and move
--    under the rows: - and + zoom, All shows the whole run, the bar scrolls
--  Only pieces inside the view exist (kept and used again), at least CELL_PX wide, so a redraw costs the same on a run of
--  any length; it redraws when the view, the frames or the colours change. Listeners only while it is open (setOpen).
--  opts: E, gui (a frame of Timeline.H height), style() (colours and font), hit(pos) (is this part of it really under the
--  pointer), scroller (the page: it doesn't scroll while the pointer is on the rows), onSelect().
-- ================================================================================================
local Env = import("platform/env")
local W = import("ui/write")
local Lanes = import("engine/lanes")
local Animation = import("world/animation")

local Timeline = {}
Timeline.__index = Timeline

local NAME_W, LINE_H, RULER, KEY_H, VALUE_H, BAR_H, GAP = 62, 13, 15, 10, 13, 22, 4
local CELL_PX, FRAME_PX, LABEL_PX, NAME_PX = 3, 28, 52, 26 -- (a piece's least width, a frame's most, between numbers, for a name)
local ZOOM, NOTCH, REDRAW, PUSH = 1.6, 1.25, 0.1, 2 -- (a button, a wheel notch; s between redraws while frames come in; views a second)

local ROWS_H = 0
for _, r in ipairs(Lanes.ROWS) do
	r.y, r.h = ROWS_H, r.held and KEY_H or VALUE_H
	ROWS_H = ROWS_H + r.h
end
local AREA_Y, AREA_H = 4 * LINE_H + GAP, RULER + ROWS_H
Timeline.H = AREA_Y + AREA_H + GAP + BAR_H

local u, put = UDim2.new, W.paint
local min, max, floor, clamp = math.min, math.max, math.floor, math.clamp

local function frame(name, parent, x, y, w, h, z)
	local f = Instance.new("Frame")
	f.Name, f.BorderSizePixel, f.ZIndex = name, 0, z or 1
	f.Position, f.Size = u(0, x, 0, y), u(0, w, 0, h)
	f.Parent = parent
	return f
end
local function label(name, parent, x, y, w, h, size, z)
	local t = Instance.new("TextLabel")
	t.Name, t.BackgroundTransparency, t.BorderSizePixel, t.ZIndex = name, 1, 0, z or 1
	t.Position, t.Size = u(0, x, 0, y), u(0, w, 0, h)
	t.TextXAlignment, t.TextSize, t.Text = Enum.TextXAlignment.Left, size, ""
	t.Parent = parent
	return t
end

function Timeline.new(opts)
	local gui = opts.gui
	local self = setmetatable({ E = opts.E, ed = opts.E.editor, opts = opts, gui = gui, lanes = Lanes.new(opts.E), pieces = {}, names = {}, ticks = {}, used = 0,
		first = 0, ppf = 0, fit = true, open = false, conns = {}, touches = {}, since = 0 }, Timeline)
	self.texts = {}
	for i = 1, 4 do
		local t = label("Values" .. i, gui, 0, (i - 1) * LINE_H, 0, LINE_H, 11)
		t.Size = u(1, 0, 0, LINE_H)
		-- (long numbers get smaller, never cut off)
		t.TextScaled = true
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize, c.MinTextSize = 11, 6
		c.Parent = t
		self.texts[i] = t
	end
	self.labels = {}
	for i, r in ipairs(Lanes.ROWS) do
		self.labels[i] = label("Row_" .. r.key, gui, 0, AREA_Y + RULER + r.y, NAME_W - 4, r.h, 10)
		self.labels[i].Text = r.label
	end
	local area = frame("Area", gui, NAME_W, AREA_Y, 0, AREA_H)
	area.Size = u(1, -NAME_W, 0, AREA_H)
	area.ClipsDescendants, area.Active = true, true
	self.area = area
	self.stripes = {}
	for i, r in ipairs(Lanes.ROWS) do
		if i % 2 == 0 then
			local f = frame("Stripe" .. i, area, 0, RULER + r.y, 0, r.h)
			f.Size, f.BackgroundTransparency = u(1, 0, 0, r.h), 0.94
			self.stripes[#self.stripes + 1] = f
		end
	end
	self.select = frame("Select", area, 0, 0, 0, AREA_H, 2)
	self.select.BackgroundTransparency = 0.75
	self.point = frame("Pointer", area, 0, 0, 1, AREA_H, 6)
	self.point.BackgroundTransparency, self.point.Visible = 0.4, false
	self.now = frame("Now", area, 0, 0, 2, AREA_H, 7)
	-- the zoom buttons and the scroll bar
	self.buttons = {}
	local y = AREA_Y + AREA_H + GAP
	for i, b in ipairs({ { "Out", "-", 26 }, { "In", "+", 26 }, { "Whole", "All", 36 } }) do
		local t = label(b[1], gui, ({ 0, 30, 60 })[i], y, b[3], BAR_H, i == 3 and 12 or 16)
		t.Text, t.TextXAlignment, t.BackgroundTransparency, t.Active = b[2], Enum.TextXAlignment.Center, 0.4, true
		self.buttons[b[1]] = t
	end
	self.bar = frame("Bar", gui, 102, y, 0, BAR_H)
	self.bar.Size, self.bar.BackgroundTransparency, self.bar.Active = u(1, -102, 0, BAR_H), 0.6, true
	self.thumb = frame("Thumb", self.bar, 0, 3, 0, BAR_H - 6)
	self:paint()
	return self
end

-- the colours again (a theme change)
function Timeline:paint()
	local s = self.opts.style()
	self.style = s
	for _, t in ipairs(self.texts) do put(t, "TextColor3", s.text) put(t, "FontFace", s.font) end
	for _, t in ipairs(self.labels) do put(t, "TextColor3", s.dim) put(t, "FontFace", s.font) end
	for _, t in pairs(self.buttons) do put(t, "TextColor3", s.text) put(t, "FontFace", s.font) put(t, "BackgroundColor3", s.button) end
	for _, f in ipairs(self.stripes) do put(f, "BackgroundColor3", s.text) end
	put(self.area, "BackgroundColor3", s.back) put(self.bar, "BackgroundColor3", s.back)
	put(self.thumb, "BackgroundColor3", s.key)
	put(self.select, "BackgroundColor3", s.text) put(self.point, "BackgroundColor3", s.text)
	put(self.now, "BackgroundColor3", s.now)
	for _, t in ipairs(self.ticks) do put(t.line, "BackgroundColor3", s.text) put(t.text, "TextColor3", s.dim) put(t.text, "FontFace", s.font) end
	for _, t in ipairs(self.names) do put(t, "FontFace", s.font) end
	self.drawn = nil
end

-- ------------------------------------------------------------------------------------------------ the view
-- the rows' width in the interface's own pixels, and how big those are on the screen
function Timeline:width()
	local size = self.area.AbsoluteSize
	local scale = size.Y > 0 and size.Y / AREA_H or 1
	return max(1, size.X / scale), scale
end

local function clampView(self, w)
	local n = max(1, self.lanes.n)
	local least = min(FRAME_PX, w / n)
	if self.fit or self.ppf <= least then self.ppf, self.fit = least, true end
	self.ppf = min(self.ppf, FRAME_PX)
	self.first = clamp(self.first, 0, max(0, n - w / self.ppf))
end

-- `by` times closer, the frame at px staying where it is
function Timeline:zoom(by, px)
	local w = self:width()
	px = px or w / 2
	local at = self.first + px / self.ppf
	self.fit = false
	self.ppf = min(FRAME_PX, self.ppf * by)
	self.first = at - px / self.ppf
	clampView(self, w)
end

function Timeline:showAll() self.fit, self.first = true, 0 end

-- frames a .. b into the view (as many of them as fit), when a isn't there yet
function Timeline:reveal(a, b)
	local w = self:width()
	local span = w / self.ppf
	if a - 1 >= self.first and a <= self.first + span then return end
	self.first = a - 1 - max(0, (span - (b - a + 1)) / 2)
	clampView(self, w)
end

-- the frame at px (1 .. count), however far outside px is
function Timeline:frameAt(px) return clamp(floor(self.first + px / self.ppf) + 1, 1, max(1, self.lanes.n)) end

-- ------------------------------------------------------------------------------------------------ drawing
-- (from x0 to x1, both on whole pixels: neighbours touch)
local function piece(self, x0, x1, y, h, color, transparency)
	local x = floor(x0 + 0.5)
	local w = max(1, floor(x1 + 0.5) - x)
	local i = self.used + 1
	self.used = i
	local f = self.pieces[i]
	if not f then
		f = frame("Piece", self.area, x, y, w, h, 3)
		self.pieces[i] = f
	else
		put(f, "Position", u(0, x, 0, y)) put(f, "Size", u(0, w, 0, h)) put(f, "Visible", true)
	end
	put(f, "BackgroundColor3", color) put(f, "BackgroundTransparency", transparency)
end

local tints = {}
local function tint(name)
	local c = tints[name]
	if not c then
		c = Color3.fromHSV(((table.find(Animation.NAMES, name) or 1) * 0.381966) % 1, 0.45, 0.7)
		tints[name] = c
	end
	return c
end

local function nice(least)
	local step = 1
	while true do
		for _, m in ipairs({ 1, 2, 5 }) do if step * m >= least then return step * m end end
		step = step * 10
	end
end

local function redraw(self, w)
	local s, lanes, first, ppf = self.style, self.lanes, self.first, self.ppf
	local L = 0
	while 2 ^ L * ppf < CELL_PX and 2 ^ L < lanes.n do L = L + 1 end
	local cell = 2 ^ L
	self.used = 0
	local names = 0
	local STEPS = Lanes.STEPS
	lanes:runs(L, floor(first / cell), floor((first + w / ppf) / cell), function(row, k0, k1, height, changed, name)
		local r = Lanes.ROWS[row]
		local x0, x1 = max(-1, (k0 * cell - first) * ppf), min(w + 1, (min(lanes.n, (k1 + 1) * cell) - first) * ppf)
		local top, h = RULER + r.y + 1, r.h - 2
		if r.held then
			piece(self, x0, x1, top, h, s.key, 0.1)
		elseif name then
			piece(self, x0, x1 - 1, top, h, tint(name), 0.15)
			local from = max(0, x0)
			if min(w, x1) - from >= NAME_PX then
				names = names + 1
				local t = self.names[names]
				if not t then
					t = label("Name", self.area, 0, top, 0, h, 10, 4)
					t.TextTruncate = Enum.TextTruncate.AtEnd
					t.TextColor3, t.FontFace = Color3.new(1, 1, 1), s.font
					self.names[names] = t
				end
				put(t, "Text", name) put(t, "Visible", true)
				put(t, "Position", u(0, from + 3, 0, top)) put(t, "Size", u(0, min(w, x1) - from - 5, 0, h))
			end
		else
			local high = max(2, floor(h * height / STEPS + 0.5))
			piece(self, x0, x1, top + h - high, high, s.value, changed and 0.1 or 0.7)
		end
	end)
	for i = self.used + 1, #self.pieces do put(self.pieces[i], "Visible", false) end
	for i = names + 1, #self.names do put(self.names[i], "Visible", false) end
	-- the numbers along the top
	local step, ticks = nice(LABEL_PX / ppf), 0
	if lanes.n > 0 then
		for f = max(1, math.ceil((first + 0.5) / step)) * step, min(lanes.n, floor(first + w / ppf) + 1), step do
			ticks = ticks + 1
			local t = self.ticks[ticks]
			if not t then
				t = { line = frame("Tick", self.area, 0, 0, 1, AREA_H, 1), text = label("Number", self.area, 0, 0, LABEL_PX - 4, RULER, 10, 1) }
				t.line.BackgroundTransparency, t.line.BackgroundColor3 = 0.8, s.text
				t.text.TextColor3, t.text.FontFace = s.dim, s.font
				self.ticks[ticks] = t
			end
			local x = floor((f - 1 - first) * ppf + 0.5)
			put(t.line, "Position", u(0, x, 0, 0)) put(t.line, "Visible", true)
			put(t.text, "Position", u(0, x + 3, 0, 0)) put(t.text, "Visible", true) put(t.text, "Text", tostring(f))
		end
	end
	for i = ticks + 1, #self.ticks do put(self.ticks[i].line, "Visible", false) put(self.ticks[i].text, "Visible", false) end
	local bw = w + NAME_W - 102
	local tw = max(24, bw * min(1, w / ppf / max(1, lanes.n)))
	local room = lanes.n - w / ppf
	put(self.thumb, "Size", u(0, tw, 0, BAR_H - 6))
	put(self.thumb, "Position", u(0, room > 0 and (bw - tw) * first / room or 0, 0, 3))
end

-- what the pointer, the picked range and the frame shown look like, and the values
local function marks(self, w)
	local ppf, first, n = self.ppf, self.first, self.lanes.n
	local a, b = self.ed:range()
	local x0, x1 = max(-2, (a - 1 - first) * ppf), min(w + 2, (b - first) * ppf)
	put(self.select, "Visible", n > 0 and x1 > x0)
	if x1 > x0 then
		x0 = floor(x0 + 0.5)
		put(self.select, "Position", u(0, x0, 0, 0)) put(self.select, "Size", u(0, max(2, floor(x1 + 0.5) - x0), 0, AREA_H))
	end
	put(self.now, "Visible", n > 0)
	put(self.now, "Position", u(0, floor((clamp(self.E.frame, 1, max(1, n)) - 0.5 - first) * ppf), 0, 0))
	local over = self.over and n > 0 and self:frameAt(self.over) or nil
	put(self.point, "Visible", over ~= nil)
	if over then put(self.point, "Position", u(0, floor((over - 0.5 - first) * ppf), 0, 0)) end
	local shown = over or a
	local stamp = shown .. ":" .. n .. ":" .. self.E.tl.version
	if stamp ~= self.stamp then
		self.stamp = stamp
		for i, t in ipairs(self.ed:describe(shown)) do put(self.texts[i], "Text", t) end
	end
end

-- everything up to date (dt: seconds since the last call; the pages call it every frame while open, and after an edit)
function Timeline:update(dt)
	if not self.open then return end
	local E, version = self.E, self.lanes.version
	self.since = self.since + (dt or 0)
	if self.lanes:update() then self.news = true end
	local w = self:width()
	-- (frames that come in, and a long run being read: 10 redraws a second are enough; an edit shows at once)
	local due = version ~= self.lanes.version or self.since >= REDRAW
	if due or self.lanes.n == self.viewN then
		clampView(self, w)
		self.viewN = self.lanes.n
	end
	local a, b = self.ed:range()
	local drag = self.drag
	if drag and drag.push then
		self.first = self.first + drag.push * PUSH * (dt or 0) * w / self.ppf
		clampView(self, w)
		self:pick(drag.px)
	elseif not drag and not self.pinch then
		-- (a range typed in, or the frame shown going on: into the view)
		local where = (self.ed.from and "r" or "f") .. a .. ":" .. b
		if self.where and where ~= self.where then self:reveal(a, b) end
		self.where = where
	end
	local view = self.first .. ":" .. self.ppf .. ":" .. w
	if view ~= self.drawn or (self.news and due) then
		self.drawn, self.news, self.since = view, false, 0
		redraw(self, w)
	end
	marks(self, w)
end

-- ------------------------------------------------------------------------------------------------ mouse and touch
local function inside(gui, p)
	local a, s = gui.AbsolutePosition, gui.AbsoluteSize
	return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
end

-- p on the rows, in the interface's own pixels from their left edge
local function across(self, p)
	local _, scale = self:width()
	return (p.X - self.area.AbsolutePosition.X) / scale
end

-- the range from the drag's first frame to the one at px
function Timeline:pick(px)
	local d = self.drag
	local w = self:width()
	d.px = px
	d.push = px < 0 and -1 or px > w and 1 or nil
	self.over = clamp(px, 0, w - 0.01)
	local f = self:frameAt(self.over)
	if f ~= d.last then
		d.last = f
		self.ed:setRange(d.from, f)
		self.opts.onSelect()
	end
end

local function scrollTo(self, p)
	local _, scale = self:width()
	local w = self:width()
	local bw, tw = self.bar.AbsoluteSize.X / scale, self.thumb.AbsoluteSize.X / scale
	local x = (p.X - self.bar.AbsolutePosition.X) / scale - self.drag.grab
	if bw > tw then self.first = (self.lanes.n - w / self.ppf) * clamp(x / (bw - tw), 0, 1) end
end

-- the page scrolls only while the pointer isn't on the timeline
local function hold(self, on)
	local sc = self.opts.scroller
	if sc and self.held ~= on then
		self.held = on
		sc.ScrollingEnabled = not on
	end
end

function Timeline:pressed(p, touch)
	if self.drag or self.pinch or not self.opts.hit(p) then return end
	if inside(self.area, p) then
		if self.lanes.n == 0 then return end
		self.drag = { kind = "pick", from = self:frameAt(across(self, p)), was = { self.ed.from, self.ed.to } }
		self:pick(across(self, p))
	elseif inside(self.bar, p) then
		local _, scale = self:width()
		local left, tw = self.thumb.AbsolutePosition.X, self.thumb.AbsoluteSize.X
		local on = p.X >= left and p.X <= left + tw
		self.drag = { kind = "bar", grab = on and (p.X - left) / scale or tw / scale / 2 }
		scrollTo(self, p)
	elseif inside(self.buttons.Out, p) then self:zoom(1 / ZOOM)
	elseif inside(self.buttons.In, p) then self:zoom(ZOOM)
	elseif inside(self.buttons.Whole, p) then self:showAll()
	else return end
	if touch then hold(self, true) end
	self:update(0)
end

function Timeline:moved(p)
	local d = self.drag
	if d and d.kind == "pick" then self:pick(across(self, p)) elseif d then scrollTo(self, p) end
	if d then self:update(0) end
end

function Timeline:released()
	self.drag = nil
	self.where = nil
end

-- two fingers: how far apart they are zooms, where they are moves
local function pinch(self, start)
	local a, b = self.touches[1].p, self.touches[2].p
	local px, apart = across(self, (a + b) / 2), max(16, (a - b).Magnitude)
	if start then
		self.pinch = { apart = apart, ppf = self.ppf, at = self.first + px / self.ppf }
		return
	end
	local q = self.pinch
	local w = self:width()
	self.fit = false
	self.ppf = clamp(q.ppf * apart / q.apart, min(FRAME_PX, w / max(1, self.lanes.n)), FRAME_PX)
	self.first = q.at - px / self.ppf
	self:update(0)
end

local function listen(self)
	local uis = Env.svc("UserInputService")
	local T, M = Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1
	local function on(signal, f) self.conns[#self.conns + 1] = signal:Connect(f) end
	local function at(inp) return Vector2.new(inp.Position.X, inp.Position.Y) end
	on(uis.InputBegan, function(inp)
		local p = at(inp)
		if inp.UserInputType == M then
			self:pressed(p)
		elseif inp.UserInputType == T and #self.touches < 2 and self.opts.hit(p) and (self.touches[1] == nil or inside(self.area, p)) then
			self.touches[#self.touches + 1] = { inp = inp, p = p }
			if #self.touches == 1 then return self:pressed(p, true) end
			local d = self.drag
			if not (d and d.kind == "pick") then return end
			-- (the first finger wasn't picking a frame after all)
			self.ed.from, self.ed.to = d.was[1], d.was[2]
			self.drag, self.over = nil, nil
			self.opts.onSelect()
			pinch(self, true)
		end
	end)
	on(uis.InputChanged, function(inp)
		local kind = inp.UserInputType
		local p = at(inp)
		if kind == T then
			for i, t in ipairs(self.touches) do
				if t.inp == inp then
					t.p = p
					if self.pinch then pinch(self) elseif i == 1 then self:moved(p) end
				end
			end
		elseif kind == Enum.UserInputType.MouseWheel then
			if self.opts.hit(p) and inside(self.area, p) and inp.Position.Z ~= 0 then
				self:zoom(NOTCH ^ inp.Position.Z, across(self, p))
				self:update(0)
			end
		elseif kind == Enum.UserInputType.MouseMovement then
			if self.drag then return self:moved(p) end
			local over = inside(self.area, p) and self.opts.hit(p)
			hold(self, over)
			local px = over and across(self, p) or nil
			if px ~= self.over then
				self.over = px
				marks(self, (self:width()))
			end
		end
	end)
	on(uis.InputEnded, function(inp)
		if inp.UserInputType == M then
			self:released()
		elseif inp.UserInputType == T then
			for i, t in ipairs(self.touches) do
				if t.inp == inp then
					-- (after two fingers the one left does nothing)
					if self.pinch or i == 1 then self:released() self.over, self.pinch, self.touches = nil, nil, {} hold(self, false) end
					break
				end
			end
		end
	end)
end

function Timeline:setOpen(on)
	if self.open == on then return end
	self.open = on
	if on then
		listen(self)
		self.where, self.drawn = nil, nil
		self:update(0)
		return
	end
	for _, c in ipairs(self.conns) do c:Disconnect() end
	self.conns, self.touches, self.drag, self.pinch, self.over = {}, {}, nil, nil, nil
	hold(self, false)
end

return Timeline
