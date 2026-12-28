-- ================================================================================================
--  HAPPATAS EDITOR  (TASpectrum ui, 3.5): the HappaTAS interface's Editor tab: engine/editor's fields as rows in one
--  list, in V2's style, under a card with the frames to edit (from .. to, This frame, All, Set / Add, Undo, Redo) and a
--  line saying what happened or why nothing can be edited, and the timeline (ui/lanes). Built the first time the tab is opened; it looks for changes
--  10 times a second while it is shown, and is disconnected otherwise (setOpen).
-- ================================================================================================
local Env = import("platform/env")
local ClassicTree = import("ui/classic/tree")
local ClassicBuild = import("ui/classic/build")
local SettingsRows = import("ui/classic/settingsrows")
local Timeline = import("ui/lanes")

local CEditor = {}
CEditor.__index = CEditor

local u, v2 = UDim2.new, Vector2.new
local LINES_Y, HEADER_H = 148, 28
local TOP = LINES_Y + Timeline.H + 26
local CORNER = { "UICorner", "UICorner", 5, {} }
local LINE = { "UIStroke", "UIStroke", 41, {} }

function CEditor.build(classic)
	local E, life = classic.E, classic.ui.life
	local ed = E.editor
	local page = classic.byPath["MainMenu.EditorFrame"]
	local self = setmetatable({ classic = classic, E = E, ed = ed, page = page, rows = {}, quick = {}, open = false }, CEditor)
	local rowH = classic.ui.classicOnly and 38 or 30
	local function make(parent, n)
		local inst = ClassicBuild.node(n, ClassicTree.STYLES)
		inst.Parent = parent
		return inst
	end
	local function button(parent, name, text, x, y, w, h, fn, size)
		local b = make(parent, { "TextButton", name, 20, { Position = u(0, x, 0, y), Size = u(0, w, 0, h), Text = text, TextSize = size or 14 }, { CORNER, LINE } })
		life:connect(b.MouseButton1Click, function() fn() self:refresh() end)
		return b
	end
	-- a box: what is typed goes to commit(text, enter) when it is left
	local function box(parent, name, pos, size, commit)
		local b = make(parent, { "TextBox", name, 40, { Position = pos, Size = size, Text = "", TextSize = 13, PlaceholderText = "", ClearTextOnFocus = false,
			TextTruncate = Enum.TextTruncate.AtEnd }, { CORNER, LINE } })
		life:connect(b.FocusLost, function(enter)
			if self.open then commit(b.Text, enter == true) end
			self:refresh()
		end)
		return b
	end
	-- the card
	local card = make(page, { "Frame", "Card", 42, { Position = u(0, 20, 0, 12), Size = u(0, 360, 0, 126) }, { CORNER, { "UIStroke", "UIStroke", 33, {} },
		{ "TextLabel", "Title", 3, { Position = u(0, 12, 0, 8), Size = u(1, -24, 0, 20), Text = "", TextSize = 16, TextWrapped = false, TextTruncate = 1 } },
		{ "TextLabel", "Line", 35, { Position = u(0, 12, 0, 28), Size = u(1, -24, 0, 16), Text = "", TextSize = 13, TextTruncate = 1 } },
		{ "TextLabel", "FromName", 35, { Position = u(0, 12, 0, 52), Size = u(0, 40, 0, 26), Text = "From", TextSize = 14 } },
		{ "TextLabel", "ToName", 35, { Position = u(0, 122, 0, 52), Size = u(0, 22, 0, 26), Text = "to", TextSize = 14 } },
	} })
	self.card, self.title, self.line = card, card.Title, card.Line
	self.from = box(card, "From", u(0, 52, 0, 52), u(0, 62, 0, 26), function(t) ed:type(t, nil) end)
	self.to = box(card, "To", u(0, 144, 0, 52), u(0, 62, 0, 26), function(t) ed:type(nil, t) end)
	button(card, "This", "This frame", 214, 52, 86, 26, function() ed:follow() end)
	button(card, "All", "All", 306, 52, 42, 26, function() ed:setRange(1, E.tl:count()) end)
	self.set = button(card, "Set", "Set to", 12, 88, 80, 28, function() ed.add = false end)
	self.add = button(card, "Add", "Add", 96, 88, 80, 28, function() ed.add = true end)
	self.undo = button(card, "Undo", "Undo", 192, 88, 75, 28, function() ed:act("undo") end)
	self.redo = button(card, "Redo", "Redo", 273, 88, 75, 28, function() ed:act("redo") end)
	-- the timeline
	local look = classic.look
	local lines = make(page, { "Frame", "Timeline", 42, { Position = u(0, 20, 0, LINES_Y), Size = u(0, 360, 0, Timeline.H + 16) }, { CORNER, { "UIStroke", "UIStroke", 33, {} } } })
	local inner = Instance.new("Frame")
	inner.Name, inner.BackgroundTransparency = "Lines", 1
	inner.Position, inner.Size = u(0, 8, 0, 8), u(1, -16, 1, -16)
	inner:SetAttribute("TASpectrumNoLook", true) -- (it paints itself)
	inner.Parent = lines
	local function over(gui, p)
		local a, s = gui.AbsolutePosition, gui.AbsoluteSize
		return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
	end
	local prof = E.profiler
	self.lines = Timeline.new({ E = E, gui = inner, scroller = page, onSelect = function() self:refresh() end,
		style = function()
			return { font = Font.new("rbxasset://fonts/families/GothamSSm.json"), text = look:color("classicText"), dim = look:color("classicText"),
				key = look:color("classicFieldOutline"), value = look:color("classicSectionTitle"), button = look:color("classicButton"),
				back = look:color("classicShade"), now = Color3.fromRGB(255, 190, 60) }
		end,
		hit = function(p)
			if not over(page, p) then return false end
			for _, r in pairs(self.rows) do if r.list and over(r.list, p) then return false end end
			prof = E.profiler
			return not (prof and prof.active and prof.IsMouseOver(Env.svc("UserInputService"):GetMouseLocation()))
		end })
	classic.offs[#classic.offs + 1] = look:changed(function() self.lines:paint() end)
	-- the rows
	local list = make(page, { "Frame", "List", 31, { Position = u(0, 20, 0, TOP), Size = u(0, 360, 0, 0) }, { { "UIListLayout", "UIListLayout", 32, {} }, CORNER, { "UIStroke", "UIStroke", 33, {} } } })
	self.list = list
	local order, height, last = 0, 0, nil
	local function row(name, label, h)
		order, height = order + 1, height + h
		return make(list, { "Frame", name, 34, { Size = u(1, 0, 0, h), LayoutOrder = order }, {
			{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.36, -10, 1, 0), Text = label, TextSize = 16 } },
			{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } } } })
	end
	for _, f in ipairs(ed.FIELDS) do
		if f.section ~= last then
			last = f.section
			order, height = order + 1, height + HEADER_H
			local h = make(list, { "TextLabel", "Section_" .. f.section, 16, { Size = u(1, 0, 0, HEADER_H), Text = f.section, TextSize = 14, LayoutOrder = order } })
			look:own(h, "TextColor3")
			local function paint() h.TextColor3 = look:color("classicSectionTitle") end
			paint()
			classic.offs[#classic.offs + 1] = look:changed(paint)
		end
		local gui = row(f.key, f.label, rowH)
		local r = { gui = gui, field = f }
		self.rows[f.key] = r
		if f.kind == "text" or f.kind == "keys" then
			r.box = box(gui, "Input", u(0.36, 0, 0.12, 0), u(0.64, -8, 0.76, 0), function(t, enter) ed:commit(f.key, t, enter) end)
		else
			local b = make(gui, { "TextButton", "Pick", 20, { Position = u(0.36, 0, 0.12, 0), Size = u(0.64, -8, 0.76, 0), Text = "", TextSize = 13 }, { CORNER, LINE } })
			r.pick = b
			life:connect(b.MouseButton1Click, function()
				if r.list then return self:closeLists() end
				self:closeLists()
				if f.kind == "switch" then
					ed:act("write", f.key, ed:read(f.key) ~= "on")
					self:refresh()
				elseif ed:ready() then
					r.list = SettingsRows.openPick(classic, r, nil, f.options, tostring, function(v)
						ed:act("write", f.key, v)
						self:refresh()
					end)
				end
			end)
		end
		if f.kind == "keys" then
			local q = row("quick", "", rowH)
			local n = #ed.QUICK_KEYS
			for i, name in ipairs(ed.QUICK_KEYS) do
				local b = make(q, { "TextButton", name, 28, { Position = u((i - 1) / n, 4, 0.12, 0), Size = u(1 / n, -8, 0.76, 0), Text = name, TextSize = 13 }, { CORNER } })
				self.quick[name] = b
				life:connect(b.MouseButton1Click, function()
					ed:act("hold", name, not ed:holds(name))
					self:refresh()
				end)
			end
		end
	end
	list.Size = u(0, 360, 0, height)
	page.CanvasSize = u(0, 0, 0, TOP + height + 50)
	life:connect(page:GetPropertyChangedSignal("CanvasPosition"), function() self:closeLists() end)
	return self
end

function CEditor:closeLists()
	for _, r in pairs(self.rows) do
		if r.list then pcall(function() r.list:Destroy() end) end
		r.list = nil
	end
end

local function put(gui, prop, v) if gui[prop] ~= v then gui[prop] = v end end

function CEditor:refresh()
	if not self.open then return end
	local ed = self.ed
	local a, b = ed:range()
	self.stamp = ed:stamp()
	put(self.title, "Text", ed:title())
	put(self.line, "Text", ed:line())
	if not self.from:IsFocused() then put(self.from, "Text", tostring(a)) end
	if not self.to:IsFocused() then put(self.to, "Text", tostring(b)) end
	put(self.set, "BackgroundTransparency", ed.add and 0.85 or 0.25)
	put(self.add, "BackgroundTransparency", ed.add and 0.25 or 0.85)
	put(self.undo, "TextTransparency", ed:canUndo() and 0 or 0.6)
	put(self.redo, "TextTransparency", ed:canRedo() and 0 or 0.6)
	for key, r in pairs(self.rows) do
		local text, hint = ed:shown(key)
		if r.pick then
			put(r.pick, "Text", text)
		elseif not r.box:IsFocused() then
			put(r.box, "Text", text)
			put(r.box, "PlaceholderText", hint)
		end
	end
	for name, q in pairs(self.quick) do put(q, "BackgroundTransparency", ed:holds(name) and 0.25 or 0.75) end
	self.lines:update(0)
end

-- shown or not: only then it looks for changes
function CEditor:setOpen(on)
	if self.open == on then return end
	self.open = on
	if self.conn then self.conn:Disconnect() end
	self.conn = nil
	self.lines:setOpen(on)
	if not on then return self:closeLists() end
	self:refresh()
	local acc = 0
	self.conn = self.classic.ui.life:connect(Env.svc("RunService").Heartbeat, function(dt)
		self.lines:update(dt)
		acc = acc + dt
		if acc < 0.1 then return end
		acc = 0
		if self.stamp ~= self.ed:stamp() then self:refresh() end
	end)
end

return CEditor
