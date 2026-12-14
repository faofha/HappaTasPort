-- ================================================================================================
--  TASABILITY AUTO  (TASpectrum ui, 3.22): the Tasability interface's AUTO page: Auto Complete's Pick target, Start
--  and Clear (world/autocomplete) in one section, and its status line, which follows the "autoStatus" event. 3.24:
--  Start reads Stop while Auto Complete plans or follows ("autoRunning"), and stops it then.
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")

local TAuto = {}
TAuto.__index = TAuto

local PAD, BTN = 6, 22

function TAuto.build(cp)
	local ui, E = cp.ui, cp.E
	local th = ui.theme
	local self = setmetatable({ cp = cp, ui = ui, E = E, offs = {}, parts = {} }, TAuto)
	local sec = CK.section(cp.ctx, cp.pages.auto, "Auto Complete")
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
	local status = K.text("TextLabel", "Status", sec.body)
	status.LayoutOrder = 4
	status.Size = UDim2.new(1, 0, 0, 18)
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Text = E.auto and E.auto.status or ""
	K.stroke(status, Color3.new(0, 0, 0), 0, 1)
	self.status = status
	self.offs[#self.offs + 1] = E.bus:on("autoStatus", function(text) W.set(status, "Text", tostring(text or "")) end)
	self.offs[#self.offs + 1] = th:changed(function() self:paint() end)
	self:paint()
	return self
end

function TAuto:paint()
	local th = self.ui.theme
	W.set(self.status, "FontFace", th.font("text"))
	W.set(self.status, "TextSize", th.size(11))
	W.set(self.status, "TextColor3", th.c.text2)
end

function TAuto:destroy()
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.parts = {}
end

return TAuto
