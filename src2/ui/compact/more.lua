-- ================================================================================================
--  TASABILITY MORE  (TASpectrum ui): the Tasability interface's MORE page (was ABOUT, a hosted HappaTAS-era window),
--  in its sections and parts, with what the HappaTAS interface's More page has. Left: TASPECTRUM (the version, what
--  it is, Toggle MicroProfiler and Unload TASpectrum buttons) and CREDITS (a row per credit: the name, then the
--  role in the secondary colour). Right: UPDATE LOG, filling the page, its versions (bold) and their lines ("•",
--  wrapped) scrolling inside. The credits come from ui/win/helptext (CREDITS), the log from ui/updatelog: the
--  same lists the HappaTAS interface shows. Every line is placed by hand from its measured height (no list layouts:
--  self-sizing texts in a scrolling page stopped growing at about the page's height live, V3.1).
-- ================================================================================================
local Env = import("platform/env")
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local HelpText = import("ui/win/helptext")
local UpdateLog = import("ui/updatelog")
local CONFIG = import("config")

local TMore = {}
TMore.__index = TMore

local TITLE, PAD, BTN, ROW, LINE_GAP, ENTRY_GAP, TITLE_GAP = 22, 6, 22, 18, 2, 8, 5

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

local function label(parent, name, text, align)
	local l = K.text("TextLabel", name, parent)
	l.Text = text or ""
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	K.stroke(l, Color3.new(0, 0, 0), 0, 1)
	return l
end

-- "Name - Role" -> "Name", "Role" (a line without " - " is all name)
function TMore.splitCredit(line)
	local name, role = string.match(line, "^(.-)%s+%-%s+(.+)$")
	if name then return name, role end
	return line, ""
end

function TMore.build(cp)
	local ui, E = cp.ui, cp.E
	local th = ui.theme
	local root = cp.pages.more
	local self = setmetatable({ cp = cp, ui = ui, E = E, offs = {}, parts = {}, creditRows = {}, logLabels = {} }, TMore)

	-- ---------------------------------------------------------------- left: TASPECTRUM
	local about = plainSection(cp, root, "TASpectrum")
	local aboutH = TITLE + 4 + ROW + 16 + 8 + BTN + 8
	about.gui.Position = UDim2.new(0, PAD, 0, PAD)
	about.gui.Size = UDim2.new(0.45, -PAD, 0, aboutH)
	self.about = about
	local title = label(about.body, "Title", "TASpectrum " .. CONFIG.LABEL)
	title.Position, title.Size = UDim2.new(0, 8, 0, 4), UDim2.new(1, -16, 0, ROW)
	self.title = title
	local port = label(about.body, "Port", HelpText.PORT)
	port.Position, port.Size = UDim2.new(0, 8, 0, 4 + ROW), UDim2.new(1, -16, 0, 16)
	self.port = port
	local y = 4 + ROW + 16 + 8
	local profiler = P.button(cp.ctx, about.body, "Toggle MicroProfiler", { onClick = function()
		E.settings:set("showMicroProfiler", E.settings:on("showMicroProfiler") and 0 or 1)
	end })
	profiler.gui.Position, profiler.gui.Size = UDim2.new(0, 8, 0, y), UDim2.new(0.5, -11, 0, BTN)
	local unload = P.button(cp.ctx, about.body, "Unload TASpectrum", { onClick = function()
		local h = Env.genv.__TASpectrum
		if h and h.Unload then task.spawn(h.Unload) end
	end })
	unload.gui.Position, unload.gui.Size = UDim2.new(0.5, 3, 0, y), UDim2.new(0.5, -11, 0, BTN)
	self.parts[#self.parts + 1] = profiler
	self.parts[#self.parts + 1] = unload
	self.profiler, self.unload = profiler, unload

	-- ---------------------------------------------------------------- left: CREDITS
	local credits = plainSection(cp, root, "Credits")
	local cy = 4
	for i, line in ipairs(HelpText.CREDITS) do
		local name, role = TMore.splitCredit(line)
		local row = K.frame("Credit" .. i, credits.body)
		row.Position, row.Size = UDim2.new(0, 8, 0, cy), UDim2.new(1, -16, 0, ROW)
		local n = label(row, "Name", name)
		n.Size = UDim2.new(0.45, -4, 1, 0)
		local r = label(row, "Role", role)
		r.Position, r.Size = UDim2.new(0.45, 0, 0, 0), UDim2.new(0.55, 0, 1, 0)
		self.creditRows[i] = { gui = row, name = n, role = r, line = line }
		cy = cy + ROW + LINE_GAP
	end
	credits.gui.Position = UDim2.new(0, PAD, 0, PAD + aboutH + 7)
	credits.gui.Size = UDim2.new(0.45, -PAD, 0, TITLE + cy - LINE_GAP + 6)
	self.credits = credits

	-- ---------------------------------------------------------------- right: UPDATE LOG
	local log = plainSection(cp, root, "Update log")
	log.gui.Position = UDim2.new(0.45, PAD, 0, PAD)
	log.gui.Size = UDim2.new(0.55, -2 * PAD, 1, -2 * PAD)
	self.log = log
	local page = Instance.new("ScrollingFrame")
	page.Name = "Page"
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 2
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.Position = UDim2.new(0, 8, 0, 4)
	page.Size = UDim2.new(1, -10, 1, -10)
	page.Parent = log.body
	self.page = page
	local n = 0
	for _, e in ipairs(UpdateLog.ENTRIES) do
		n = n + 1
		local h = K.text("TextLabel", string.format("Line%04d", n), page)
		h.Text = e.heading
		h.TextXAlignment = Enum.TextXAlignment.Left
		h.TextWrapped = true
		K.stroke(h, Color3.new(0, 0, 0), 0, 1)
		self.logLabels[n] = { gui = h, kind = "heading", text = e.heading }
		for _, b in ipairs(e.bullets) do
			n = n + 1
			local title = type(b) == "table" and b.title or nil
			local l = K.text("TextLabel", string.format("Line%04d", n), page)
			l.Text = title or "• " .. b
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextYAlignment = Enum.TextYAlignment.Top
			l.TextWrapped = true
			self.logLabels[n] = { gui = l, kind = title and "title" or "line", text = title or b }
		end
	end
	-- (each line as tall as its wrapped text; TextBounds catches up a frame or two after a new width or size)
	-- (once the same width gave the same heights twice, nothing is measured again until the width or the look
	-- changes: measuring writes each line's Size twice, and an idle page must write nothing)
	local done = { w = nil, y = nil, n = 0 }
	local function placeNow()
		if not page.Parent then return end
		local w = page.AbsoluteSize.X
		if done.w == w and done.n >= 2 then return end
		local y2 = 0
		for i, it in ipairs(self.logLabels) do
			if it.kind == "heading" and i > 1 then y2 = y2 + ENTRY_GAP elseif it.kind == "title" then y2 = y2 + TITLE_GAP end
			local g = it.gui
			W.set(g, "Size", UDim2.new(1, -8, 0, 1000))
			local hgt = math.max(it.kind == "heading" and 16 or 14, math.ceil(g.TextBounds.Y))
			W.set(g, "Position", UDim2.new(0, 0, 0, y2))
			W.set(g, "Size", UDim2.new(1, -8, 0, hgt))
			y2 = y2 + hgt + LINE_GAP
		end
		W.set(page, "CanvasSize", UDim2.new(0, 0, 0, y2 + 4))
		if done.w == w and done.y == y2 then done.n = done.n + 1 else done.w, done.y, done.n = w, y2, 1 end
	end
	local function place()
		placeNow()
		task.spawn(function() for _ = 1, 3 do task.wait(); placeNow() end end)
	end
	self.place = place
	self.replace = function() done.w = nil; place() end
	local sizeConn = page:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	self.offs[#self.offs + 1] = function() sizeConn:Disconnect() end

	function self.logAll() return TMore.logText(self) end
	self.offs[#self.offs + 1] = th:changed(function() self:paint() end)
	self:paint()
	return self
end

function TMore:paint()
	local th = self.ui.theme
	local function txt(l, size, color, bold)
		W.set(l, "FontFace", th.font(bold and "bold" or "text"))
		W.set(l, "TextSize", th.size(size))
		W.set(l, "TextColor3", color)
	end
	txt(self.title, 13, th.c.text, true)
	txt(self.port, 10.5, th.c.text2)
	for _, r in ipairs(self.creditRows) do
		txt(r.name, 11, th.c.text, true)
		txt(r.role, 11, th.c.text2)
	end
	for _, it in ipairs(self.logLabels) do
		if it.kind == "heading" then txt(it.gui, 11, th.c.accent, true) elseif it.kind == "title" then txt(it.gui, 11, th.c.text, true) else txt(it.gui, 11, th.c.text) end
		W.set(it.gui, "LineHeight", 1.1)
	end
	W.set(self.page, "ScrollBarImageColor3", th.c.accent)
	self.replace()
end

-- the log as text: each heading, then its lines (the same text as ui/updatelog's)
function TMore.logText(self)
	local out = {}
	for i, it in ipairs(self.logLabels) do out[i] = it.text end
	return table.concat(out, "\n")
end

-- the credits as lines, word for word
function TMore:creditsText()
	local out = {}
	for i, r in ipairs(self.creditRows) do out[i] = r.line end
	return table.concat(out, "\n")
end

function TMore:destroy()
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.parts = {}
end

return TMore
