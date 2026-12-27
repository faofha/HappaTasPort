-- ================================================================================================
--  TASABILITY AUTO  (TASpectrum ui, 3.22): the Tasability interface's AUTO page: Auto Complete's Pick target, Start
--  and Clear (world/autocomplete) in one section, and its status line, which follows the "autoStatus" event. 3.24:
--  Start reads Stop while Auto Complete plans or follows ("autoRunning"), and stops it then. 3.42: the tab reads
--  PATHFINDER; a Debug section beside it shows the pathfinder's rows (AutoComplete:debugRows), 5 times a second while
--  the page is shown. 3.5: a card on top (what it is doing, a line about it, how far along it is), the buttons
--  side by side, Search Power's levels (the setting searchPower) side by side, the rows as Details.
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local Env = import("platform/env")
local Settings = import("engine/settings")

local TAuto = {}
TAuto.__index = TAuto

local PAD, BTN = 6, 22

function TAuto.build(cp)
	local ui, E = cp.ui, cp.E
	local th = ui.theme
	local self = setmetatable({ cp = cp, ui = ui, E = E, offs = {}, parts = {} }, TAuto)
	local sec = CK.section(cp.ctx, cp.pages.auto, "Pathfinder")
	cp.pieces[#cp.pieces + 1] = sec
	sec.gui.Position = UDim2.new(0, PAD, 0, PAD)
	sec.gui.Size = UDim2.new(0.5, -PAD, 0, 0)
	self.section = sec
	local function label(name, order, h)
		local l = K.text("TextLabel", name, sec.body)
		l.LayoutOrder = order
		l.Size = UDim2.new(1, 0, 0, h)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		K.stroke(l, Color3.new(0, 0, 0), 0, 1)
		return l
	end
	-- the card
	self.doing = label("Doing", 1, 18)
	self.status = label("Status", 2, 14)
	self.status.TextWrapped, self.status.AutomaticSize = true, Enum.AutomaticSize.Y -- (a long reason: all of it)
	self.status.TextTruncate = Enum.TextTruncate.None
	local bar = K.frame("Bar", sec.body, Color3.new(0, 0, 0))
	bar.LayoutOrder, bar.Size = 3, UDim2.new(1, 0, 0, 4)
	bar.BackgroundTransparency = 0.5
	local fill = K.frame("Fill", bar, Color3.new(1, 1, 1))
	fill.Size = UDim2.new(0, 0, 1, 0)
	self.bar, self.fill = bar, fill
	-- the buttons
	local row = K.frame("Buttons", sec.body)
	row.BackgroundTransparency = 1
	row.LayoutOrder, row.Size = 4, UDim2.new(1, 0, 0, BTN)
	local function button(at, w, text, fn)
		local b = P.button(cp.ctx, row, text, { onClick = function() if E.auto then fn(E.auto) end end })
		b.gui.Position, b.gui.Size = UDim2.new(at, 0, 0, 0), UDim2.new(w, at + w < 1 and -4 or 0, 1, 0)
		self.parts[#self.parts + 1] = b
		return b
	end
	self.pick = button(0, 0.36, "Pick target", function(a) a:pick() end)
	self.start = button(0.36, 0.38, "Start", function(a) a:toggle() end)
	self.clear = button(0.74, 0.26, "Clear", function(a) a:clear() end)
	local function startLabel(busy) self.start:set(busy and "Stop" or "Start") end
	startLabel(E.auto and E.auto:busy())
	self.offs[#self.offs + 1] = E.bus:on("autoRunning", function(busy) startLabel(busy) self:refresh() end)
	-- Search Power
	local def, s = Settings.byKey.searchPower, E.settings
	self.powerTitle = label("PowerTitle", 5, 16)
	self.powerTitle.Text = def.name
	local power = P.segments(cp.ctx, sec.body, def.options, { onChange = function(v) s:set(def.key, v) end })
	power.gui.LayoutOrder = 6
	self.powerHint = label("PowerHint", 7, 14)
	local function showPower(v)
		power:set(v)
		W.set(self.powerHint, "Text", E.auto and E.auto.POWER_HINT[v] or "")
	end
	showPower(s:get(def.key))
	self.offs[#self.offs + 1] = s:changed(def.key, showPower)
	self.parts[#self.parts + 1], self.power = power, power
	self.offs[#self.offs + 1] = E.bus:on("autoStatus", function() self:refresh() end)
	-- (3.42) the details, on the right half
	local dbg = CK.section(cp.ctx, cp.pages.auto, "Details")
	cp.pieces[#cp.pieces + 1] = dbg
	dbg.gui.Position = UDim2.new(0.5, PAD, 0, PAD)
	dbg.gui.Size = UDim2.new(0.5, -2 * PAD, 0, 0)
	self.debug, self.rows = dbg, {}
	self:refresh()
	local rs = Env.svc("RunService")
	if rs then
		local acc = 0
		local conn = rs.Heartbeat:Connect(function(dt)
			acc = acc + (dt or 0)
			if acc < 0.2 then return end
			acc = 0
			if cp.pages.auto.Visible then self:refresh() end
		end)
		self.offs[#self.offs + 1] = function() conn:Disconnect() end
	end
	self.offs[#self.offs + 1] = th:changed(function() self:paint() end)
	self:paint()
	return self
end

-- the card and the detail rows: a name and a value each
function TAuto:refresh()
	local a = self.E.auto
	local c = a and a.card and a:card() or { title = "", line = "" }
	W.set(self.doing, "Text", c.title)
	W.set(self.status, "Text", c.line)
	W.set(self.fill, "Size", UDim2.new(c.done or 0, 0, 1, 0))
	if not self.rows then return end
	local rows = a and a.detailRows and a:detailRows() or {}
	for i, r in ipairs(rows) do
		local l = self.rows[i]
		if not l then
			local gui = K.frame("Row" .. i, self.debug.body)
			gui.BackgroundTransparency = 1
			gui.LayoutOrder, gui.Size = i, UDim2.new(1, 0, 0, 16)
			local function part(name, x, w)
				local t = K.text("TextLabel", name, gui)
				t.Position, t.Size = UDim2.new(0, x, 0, 0), w and UDim2.new(0, w, 1, 0) or UDim2.new(1, -x, 1, 0)
				t.TextXAlignment = Enum.TextXAlignment.Left
				t.TextTruncate = Enum.TextTruncate.AtEnd
				K.stroke(t, Color3.new(0, 0, 0), 0, 1)
				return t
			end
			l = { name = part("Name", 0, 52), value = part("Value", 56) }
			self.rows[i] = l
			self:paintRow(l)
		end
		W.set(l.name, "Text", tostring(r[1]))
		W.set(l.value, "Text", tostring(r[2]))
	end
	for i = #rows + 1, #self.rows do W.set(self.rows[i].name, "Text", ""); W.set(self.rows[i].value, "Text", "") end
end

function TAuto:paintText(l, font, size, color)
	local th = self.ui.theme
	W.set(l, "FontFace", th.font(font))
	W.set(l, "TextSize", th.size(size))
	W.set(l, "TextColor3", color)
end

function TAuto:paintRow(l)
	local th = self.ui.theme
	self:paintText(l.name, "text", 10.5, th.c.text2)
	self:paintText(l.value, "text", 10.5, th.c.text)
end

function TAuto:paint()
	local th = self.ui.theme
	self:paintText(self.doing, "bold", 13, th.c.text)
	self:paintText(self.status, "text", 11, th.c.text2)
	self:paintText(self.powerTitle, "text", 11, th.c.text)
	self:paintText(self.powerHint, "text", 10, th.c.text2)
	W.set(self.fill, "BackgroundColor3", th.c.accent)
	for _, l in ipairs(self.rows or {}) do self:paintRow(l) end
end

function TAuto:destroy()
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.parts = {}
end

return TAuto
