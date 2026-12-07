-- ================================================================================================
--  TASABILITY HELP  (TASpectrum ui): the Tasability interface's own HELP page, in its sections and parts (before, the
--  HappaTAS-era Help window was hosted here and looked like no other Tasability page). Left: a TOPICS section with a
--  search box (the magnifier on the right inside it) over the topic list, the topic shown marked with an accent bar
--  and accent text; Unload TASpectrum under it. Right: a section titled with the topic, its text scrolling inside.
--  The topics come from ui/win/helptext: keys are the ones bound now and "Missing executor functions" lists
--  Env.notes, so a topic's text is read again each time it shows (refresh() when the tab opens, a key changing).
--  The search matches titles and text as you type; when the topic shown stops matching, the first match shows.
-- ================================================================================================
local Env = import("platform/env")
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local Search = import("ui/compact/search")
local HelpText = import("ui/win/helptext")

local THelp = {}
THelp.__index = THelp

THelp.SIDE, THelp.ROW = 190, 18
local SIDE, ROW, GAP, TITLE, PAD, BTN = THelp.SIDE, THelp.ROW, 2, 22, 6, 22

local function sh(th) return th.shades or {} end

-- a section without the kit's list layout: its body is placed by hand and fills the section
local function plainSection(cp, parent, title)
	local sec = CK.section(cp.ctx, parent, title)
	cp.pieces[#cp.pieces + 1] = sec
	sec.gui.AutomaticSize = Enum.AutomaticSize.None
	sec.body.AutomaticSize = Enum.AutomaticSize.None
	sec.body.Size = UDim2.new(1, 0, 1, -TITLE)
	for _, ch in ipairs(sec.body:GetChildren()) do
		if ch:IsA("UIListLayout") or ch:IsA("UIPadding") then ch:Destroy() end
	end
	return sec
end

local function scroller(name, parent)
	local s = Instance.new("ScrollingFrame")
	s.Name = name
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 2
	s.CanvasSize = UDim2.new(0, 0, 0, 0)
	s.Parent = parent
	return s
end

function THelp.build(cp)
	local ui, E = cp.ui, cp.E
	local th = ui.theme
	local root = cp.pages.help
	local self = setmetatable({ cp = cp, ui = ui, E = E, topicRows = {}, listed = {}, shown = nil, query = "", offs = {},
		parts = {} }, THelp)

	-- ---------------------------------------------------------------- left: TOPICS (search + list), Unload
	local topics = plainSection(cp, root, "Topics")
	topics.gui.Position = UDim2.new(0, PAD, 0, PAD)
	topics.gui.Size = UDim2.new(0, SIDE, 1, -(2 * PAD + BTN + PAD))
	self.topics = topics
	local search = Search.new(cp.ctx, topics.body, { w = SIDE - 16, h = 18, placeholder = "search help..." })
	search.gui.Position = UDim2.new(0, 8, 0, 4)
	cp.pieces[#cp.pieces + 1] = search
	self.search = search
	local list = scroller("Topics", topics.body)
	list.Position = UDim2.new(0, 4, 0, 28)
	list.Size = UDim2.new(1, -6, 1, -32)
	self.list = list
	local lctx = cp:clippedCtx(list) -- (rows scrolled out of view take no click)
	local conn = list:GetPropertyChangedSignal("CanvasPosition"):Connect(function() W.bump() end)
	self.offs[#self.offs + 1] = function() conn:Disconnect() end

	local unload = P.button(cp.ctx, root, "Unload TASpectrum", { onClick = function()
		local h = Env.genv.__TASpectrum
		if h and h.Unload then task.spawn(h.Unload) end
	end })
	unload.gui.Position = UDim2.new(0, PAD, 1, -(PAD + BTN))
	unload.gui.Size = UDim2.new(0, SIDE, 0, BTN)
	self.parts[#self.parts + 1] = unload
	self.unload = unload

	-- ---------------------------------------------------------------- right: the topic
	local topic = plainSection(cp, root, "")
	topic.gui.Position = UDim2.new(0, SIDE + 2 * PAD, 0, PAD)
	topic.gui.Size = UDim2.new(1, -(SIDE + 3 * PAD), 1, -2 * PAD)
	self.topic = topic
	self.title = topic.title
	local page = scroller("Page", topic.body)
	page.Position = UDim2.new(0, 8, 0, 4)
	page.Size = UDim2.new(1, -10, 1, -10)
	self.page = page
	local text = K.text("TextLabel", "Body", page)
	text.Size = UDim2.new(1, -10, 0, 100000)
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	self.body = text
	-- (the page scrolls as far as its measured text: a self-sizing text in a scrolling page stopped growing at about
	-- the page's height live, V3.1; TextBounds catches up a frame or two after a new text, size or width)
	local function fitNow()
		if text.Parent then W.set(page, "CanvasSize", UDim2.new(0, 0, 0, math.ceil(text.TextBounds.Y) + 8)) end
	end
	local function fitText()
		fitNow()
		task.spawn(function() for _ = 1, 3 do task.wait(); fitNow() end end)
	end
	local sizeConn = page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitText)
	self.offs[#self.offs + 1] = function() sizeConn:Disconnect() end
	self.fitText = fitText

	-- ---------------------------------------------------------------- the rows (one per topic, made once)
	for i, t in ipairs(HelpText.topics(E)) do
		local gui = K.frame("Topic", list, Color3.new(0, 0, 0))
		gui.Size = UDim2.new(1, -4, 0, ROW)
		local mark = K.frame("Mark", gui, Color3.new(1, 1, 1))
		mark.Size = UDim2.new(0, 2, 1, 0)
		local l = K.text("TextLabel", "Label", gui)
		l.Position = UDim2.new(0, 8, 0, 0)
		l.Size = UDim2.new(1, -10, 1, 0)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.Text = t.title
		K.stroke(l, Color3.new(0, 0, 0), 0, 1)
		local r = { id = t.id, gui = gui, mark = mark, label = l, index = i, hover = false }
		r.rect = lctx.pointer.add({ gui = gui,
			onHover = function(on) r.hover = on; self:paintRow(r) end,
			onRelease = function(_, clicked)
				if not clicked then return end
				K.sound({ ctx = cp.ctx }, "click")
				self:show(t.id)
			end }, 1)
		self.topicRows[#self.topicRows + 1] = r
	end

	search.onInput = function(q)
		self.query = q or ""
		self:filter()
	end
	self.offs[#self.offs + 1] = E.controls:changed(function() if self.shown then self:show(self.shown, true) end end)
	self.offs[#self.offs + 1] = th:changed(function() self:paint() end)
	self:paint()
	self:filter()
	self:show("start")
	return self
end

function THelp:paintRow(r)
	local th = self.ui.theme
	local s = sh(th)
	local on = r.id == self.shown
	W.set(r.gui, "BackgroundTransparency", (on or r.hover) and 0 or 1)
	local bg = on and s.element or s.hover
	if bg then W.set(r.gui, "BackgroundColor3", bg) end
	W.set(r.mark, "BackgroundColor3", th.c.accent)
	W.set(r.mark, "Visible", on)
	W.set(r.label, "FontFace", th.font(on and "bold" or "text"))
	W.set(r.label, "TextSize", th.size(11))
	W.set(r.label, "TextColor3", (on or r.hover) and th.c.accent or th.c.text)
end

function THelp:paint()
	local th = self.ui.theme
	local text = self.body
	W.set(text, "FontFace", th.font("text"))
	W.set(text, "TextSize", th.size(11.5))
	W.set(text, "TextColor3", th.c.text)
	W.set(text, "LineHeight", 1.15)
	W.set(self.list, "ScrollBarImageColor3", th.c.accent)
	W.set(self.page, "ScrollBarImageColor3", th.c.accent)
	for _, r in ipairs(self.topicRows) do self:paintRow(r) end
	self.fitText()
end

-- shows topic id, its text as it is now (keys, missing functions); keep: the page stays where it was scrolled
function THelp:show(id, keep)
	for _, t in ipairs(HelpText.topics(self.E)) do
		if t.id == id then
			self.shown = id
			W.set(self.title, "Text", string.upper(t.title))
			W.set(self.body, "Text", t.body)
			self.fitText()
			if not keep then W.set(self.page, "CanvasPosition", Vector2.new(0, 0)) end
			for _, r in ipairs(self.topicRows) do self:paintRow(r) end
			return true
		end
	end
	return false
end

-- the topic shown, read again (the tab opened: keys or Env.notes may have changed)
function THelp:refresh()
	if self.shown then self:show(self.shown, true) end
end

-- the rows matching the search, in order; the first match shows when the topic shown no longer matches
function THelp:filter()
	local q = string.lower(self.query or "")
	local listed, match = {}, {}
	for _, t in ipairs(HelpText.topics(self.E)) do
		if q == "" or string.lower(t.title):find(q, 1, true) or string.lower(t.body):find(q, 1, true) then
			listed[#listed + 1] = t
			match[t.id] = true
		end
	end
	self.listed = listed
	local y = 0
	for _, r in ipairs(self.topicRows) do
		local on = match[r.id] == true
		W.set(r.gui, "Visible", on)
		if on then
			W.set(r.gui, "Position", UDim2.new(0, 0, 0, y))
			y = y + ROW + GAP
		end
	end
	W.set(self.list, "CanvasSize", UDim2.new(0, 0, 0, y))
	if #listed > 0 and not match[self.shown or ""] then self:show(listed[1].id) end
end

function THelp:destroy()
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.parts = {}
	for _, r in ipairs(self.topicRows) do pcall(function() self.cp:removeRect(r.rect) end) end
end

return THelp
