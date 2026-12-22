-- ================================================================================================
--  TASABILITY AUTO  (TASpectrum ui, 3.22): the Tasability interface's AUTO page: Auto Complete's Pick target, Start
--  and Clear (world/autocomplete) in one section, and its status line, which follows the "autoStatus" event. 3.24:
--  Start reads Stop while Auto Complete plans or follows ("autoRunning"), and stops it then. 3.42: the tab reads
--  PATHFINDER; a Debug section beside it shows the pathfinder's rows (AutoComplete:debugRows), 5 times a second while
--  the page is shown.
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local Env = import("platform/env")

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
	local function button(order, label, fn)
		local b = P.button(cp.ctx, sec.body, label, { onClick = function() if E.auto then fn(E.auto) end end })
		b.gui.Size = UDim2.new(1, 0, 0, BTN)
		b.gui.LayoutOrder = order
		self.parts[#self.parts + 1] = b
		return b
	end
	self.pick = button(1, "Pick target", function(a) a:pick() end)
	self.start = button(2, "Start", function(a) a:toggle() end)
	local function startLabel(busy) self.start:set(busy and "Stop" or "Start") end
	startLabel(E.auto and E.auto:busy())
	self.offs[#self.offs + 1] = E.bus:on("autoRunning", startLabel)
	self.clear = button(3, "Clear", function(a) a:clear() end)
	self.copy = button(4, "Copy report", function(a) a:copyReport() end) -- (3.45: the last plan as text, AutoComplete:copyReport)
	local status = K.text("TextLabel", "Status", sec.body)
	status.LayoutOrder = 5
	status.Size = UDim2.new(1, 0, 0, 18)
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Text = E.auto and E.auto.status or ""
	K.stroke(status, Color3.new(0, 0, 0), 0, 1)
	self.status = status
	self.offs[#self.offs + 1] = E.bus:on("autoStatus", function(text) W.set(status, "Text", tostring(text or "")) end)
	-- (3.42) the debug rows, on the right half
	local dbg = CK.section(cp.ctx, cp.pages.auto, "Debug")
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

-- the debug rows: one label each, "Name: value"
function TAuto:refresh()
	local a = self.E.auto
	local rows = a and a.debugRows and a:debugRows() or {}
	for i, r in ipairs(rows) do
		local l = self.rows[i]
		if not l then
			l = K.text("TextLabel", "Row" .. i, self.debug.body)
			l.LayoutOrder = i
			l.Size = UDim2.new(1, 0, 0, 14)
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextTruncate = Enum.TextTruncate.AtEnd
			K.stroke(l, Color3.new(0, 0, 0), 0, 1)
			self.rows[i] = l
			self:paintRow(l)
		end
		W.set(l, "Text", tostring(r[1]) .. ": " .. tostring(r[2]))
	end
	for i = #rows + 1, #self.rows do W.set(self.rows[i], "Text", "") end
end

function TAuto:paintRow(l)
	local th = self.ui.theme
	W.set(l, "FontFace", th.font("text"))
	W.set(l, "TextSize", th.size(10.5))
	W.set(l, "TextColor3", th.c.text2)
end

function TAuto:paint()
	local th = self.ui.theme
	W.set(self.status, "FontFace", th.font("text"))
	W.set(self.status, "TextSize", th.size(11))
	W.set(self.status, "TextColor3", th.c.text2)
	for _, l in ipairs(self.rows or {}) do self:paintRow(l) end
end

function TAuto:destroy()
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.parts = {}
end

return TAuto
