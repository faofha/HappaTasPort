-- ================================================================================================
--  TASABILITY EDITOR  (TASpectrum ui, 3.5): the Tasability interface's EDITOR page: engine/editor's fields in a section
--  each, two columns, beside a Frames section with the frames to edit (from .. to, This frame, All, Set / Add, Undo, Redo)
--  and a line saying what happened or why nothing can be edited; the timeline (ui/lanes) over both columns. Built the first time the tab is opened; it looks for
--  changes 10 times a second while it is shown, and is disconnected otherwise (setOpen).
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local Env = import("platform/env")
local Timeline = import("ui/lanes")

local TEditor = {}
TEditor.__index = TEditor

local PAD, GAP, LABEL_W, TITLE, SIDE, SPACE = 6, 7, 76, 22, 8, 5
local COLUMN = { Frame = "left", ["Keys & mouse"] = "left", Character = "right", Camera = "right", Animation = "left" }

function TEditor.build(cp)
	local ui, E = cp.ui, cp.E
	local ed, th = E.editor, ui.theme
	local self = setmetatable({ cp = cp, ui = ui, E = E, ed = ed, parts = {}, rows = {}, quick = {}, offs = {}, open = false }, TEditor)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "EditorPage"
	scroll.BackgroundTransparency, scroll.BorderSizePixel, scroll.ScrollBarThickness = 1, 0, 2
	scroll.Position, scroll.Size = UDim2.new(0, PAD, 0, PAD), UDim2.new(1, -2 * PAD, 1, -2 * PAD)
	scroll.Parent = cp.pages.editor
	self.scroll = scroll
	local ctx = cp:clippedCtx(scroll)
	local conn = scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function() W.bump() end)
	self.offs[#self.offs + 1] = function() conn:Disconnect() end
	-- (everything placed here, like the rest of the interface: no list layouts, fixed heights)
	local function keep(p) self.parts[#self.parts + 1] = p return p end
	local secs, columns = {}, { wide = {}, left = {}, right = {} }
	local function section(title, column)
		local sec = keep(CK.section(ctx, scroll, title))
		CK.fixed(sec)
		sec.h = 4
		secs[title] = sec
		table.insert(columns[column], sec)
		return sec
	end
	-- gui on the section's next line, h high
	local function place(sec, gui, h)
		gui.Position, gui.Size = UDim2.new(0, SIDE, 0, sec.h), UDim2.new(1, -2 * SIDE, 0, h)
		sec.h = sec.h + h + SPACE
	end
	local function label(sec, name, h, font, size, color)
		local l = K.text("TextLabel", name, sec.body)
		place(sec, l, h)
		l.TextXAlignment, l.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
		K.stroke(l, Color3.new(0, 0, 0), 0, 1)
		local function paint()
			W.set(l, "FontFace", th.font(font))
			W.set(l, "TextSize", th.size(size))
			W.set(l, "TextColor3", th.c[color])
		end
		paint()
		self.offs[#self.offs + 1] = th:changed(paint)
		return l
	end
	local function strip(sec, h)
		local f = K.frame("Row", sec.body)
		place(sec, f, h)
		return f
	end
	local function put(part, at, w)
		part.gui.Position, part.gui.Size = UDim2.new(at, 0, 0, 0), UDim2.new(w, at + w < 0.999 and -4 or 0, 0, 22)
		return keep(part)
	end
	-- the timeline, over both columns
	local wide = section("Timeline", "wide")
	local holder = strip(wide, Timeline.H)
	local rect = { gui = holder }
	K.rect(wide, rect)
	self.lines = Timeline.new({ E = E, gui = holder, scroller = scroll, onSelect = function() self:refresh() end,
		style = function()
			local s = th.shades or {}
			return { font = th.font("text"), text = th.c.text, dim = th.c.text2, key = th.c.accent, value = th.c.text2,
				button = s.element or th.c.text2, back = s.deep or Color3.new(0, 0, 0), now = Color3.fromRGB(255, 190, 60) }
		end,
		hit = function(p) return ui.pointer:over(p) == rect end })
	self.offs[#self.offs + 1] = th:changed(function() self.lines:paint() end)
	-- the frames
	local sec = section("Frames", "left")
	self.title = label(sec, "Title", 16, "bold", 12, "text")
	self.line = label(sec, "Line", 14, "text", 10, "text2")
	local r1, r2, r3 = strip(sec, 22), strip(sec, 22), strip(sec, 22)
	local function frameBox(parent, at, name, commit)
		return put(P.valueBox(ctx, parent, name, { labelW = 34, commit = commit, current = function()
			local a, b = ed:range()
			return name == "From" and a or b
		end }), at, 0.5)
	end
	self.from = frameBox(r1, 0, "From", function(t) ed:type(t, nil) self:refresh() end)
	self.to = frameBox(r1, 0.5, "To", function(t) ed:type(nil, t) self:refresh() end)
	local function button(parent, at, w, text, fn)
		return put(P.button(ctx, parent, text, { onClick = function() fn() self:refresh() end }), at, w)
	end
	self.this = button(r2, 0, 0.36, "This frame", function() ed:follow() end)
	self.all = button(r2, 0.36, 0.14, "All", function() ed:setRange(1, E.tl:count()) end)
	self.undo = button(r2, 0.5, 0.25, "Undo", function() ed:act("undo") end)
	self.redo = button(r2, 0.75, 0.25, "Redo", function() ed:act("redo") end)
	self.mode = put(P.segments(ctx, r3, { "Set to", "Add" }, { onChange = function(v) ed.add = v == "Add" self:refresh() end }), 0, 1)
	-- the fields
	for _, f in ipairs(ed.FIELDS) do
		local s = secs[f.section] or section(f.section, COLUMN[f.section])
		local r = { field = f }
		self.rows[f.key] = r
		if f.kind == "choice" then
			r.part = keep(P.dropdown(ctx, s.body, f.label, f.options, { labelW = LABEL_W, onChange = function(v) ed:act("write", f.key, v) self:refresh() end }))
		elseif f.kind == "switch" then
			r.part = keep(P.checkbox(ctx, s.body, f.label, { onChange = function(on) ed:act("write", f.key, on) self:refresh() end }))
		else
			r.part = keep(P.valueBox(ctx, s.body, f.label, { labelW = LABEL_W, commit = function(t, enter) ed:commit(f.key, t, enter) self:refresh() end,
				current = function() return (ed:shown(f.key)) end }))
		end
		place(s, r.part.gui, f.kind == "switch" and 18 or 22)
		if f.kind == "keys" then
			local row, n = strip(s, 48), #ed.QUICK_KEYS / 2
			for i, name in ipairs(ed.QUICK_KEYS) do
				local t = keep(CK.tab(ctx, row, name, function() ed:act("hold", name, not ed:holds(name)) self:refresh() end))
				local col = (i - 1) % n
				t.gui.Position, t.gui.Size = UDim2.new(col / n, 0, 0, i > n and 26 or 0), UDim2.new(1 / n, col < n - 1 and -4 or 0, 0, 22)
				self.quick[name] = t
			end
		end
	end
	local most, top = 0, 1
	for _, name in ipairs({ "wide", "left", "right" }) do
		local y = top
		for _, sec2 in ipairs(columns[name]) do
			local h = TITLE + sec2.h + 1
			sec2.gui.Position = UDim2.new(name == "right" and 0.5 or 0, name == "right" and 4 or 1, 0, y)
			sec2.gui.Size = name == "wide" and UDim2.new(1, -5, 0, h) or UDim2.new(0.5, -8, 0, h)
			y = y + h + GAP
		end
		if name == "wide" then top = y end
		most = math.max(most, y)
	end
	scroll.CanvasSize = UDim2.new(0, 0, 0, most)
	E.typing:watch(scroll)
	return self
end

function TEditor:refresh()
	if not self.open then return end
	local ed = self.ed
	local a, b = ed:range()
	self.stamp = ed:stamp()
	W.set(self.title, "Text", ed:title())
	W.set(self.line, "Text", ed:line())
	self.from:set(a)
	self.to:set(b)
	self.mode:set(ed.add and "Add" or "Set to")
	self.undo:setEnabled(ed:canUndo())
	self.redo:setEnabled(ed:canRedo())
	for key, r in pairs(self.rows) do
		local text, hint = ed:shown(key)
		if r.field.kind == "switch" then
			r.part:set(text == "on")
		else
			r.part:set(text)
			if r.part.box then W.set(r.part.box, "PlaceholderText", hint) end
		end
	end
	for name, t in pairs(self.quick) do
		local on = ed:holds(name)
		if t.active ~= on then t:setActive(on) end
	end
	self.lines:update(0)
end

-- shown or not: only then it looks for changes
function TEditor:setOpen(on)
	if self.open == on then return end
	self.open = on
	if self.conn then self.conn:Disconnect() end
	self.conn = nil
	self.lines:setOpen(on)
	if not on then
		for _, r in pairs(self.rows) do if r.part.close then r.part.close() end end
		return
	end
	self:refresh()
	local acc = 0
	self.conn = Env.svc("RunService").Heartbeat:Connect(function(dt)
		self.lines:update(dt)
		acc = acc + dt
		if acc < 0.1 then return end
		acc = 0
		if self.stamp ~= self.ed:stamp() then self:refresh() end
	end)
end

function TEditor:destroy()
	self:setOpen(false)
	for _, off in ipairs(self.offs) do pcall(off) end
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.offs, self.parts = {}, {}
end

return TEditor
