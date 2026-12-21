-- ================================================================================================
--  TOAST  (TASpectrum ui): short status messages at the bottom centre, 96 px above the bottom of the
--  screen: the bus's "status" (text, isError) and "moduleDisabled" (a module switched off after its errors,
--  spec 10). At most 3 at a time (the oldest goes first), the newest at the bottom; 3 s each, errors 6 s.
--  3.42: messages fade in and out (the interface's own tweens); a message with a key (the bus's third "status"
--  argument) stays until "statusClear" (key) and a new one with the same key only changes its text (the
--  pathfinder's "Pathfinding..." line and its cancel hint)
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local Glass = import("ui/kit/glass")
local Layout = import("ui/layout")

local Toast = {}
Toast.__index = Toast

local MAX, H, GAP, BOTTOM, ZINDEX = 3, 32, 6, 96, 400000
local FADE_END = 0.35 -- (seconds before a faded message is destroyed: longer than the interface's tweens)

-- what fades: the glass, its rim and shadow, and the text (remembered so the fade-in can restore them)
local function captureFade(item)
	local g = item.glass
	local list = { { g.panel, "BackgroundTransparency", g.panel.BackgroundTransparency },
		{ item.label, "TextTransparency", item.label.TextTransparency } }
	if g.rim then list[#list + 1] = { g.rim, "Transparency", g.rim.Transparency } end
	if g.shadow then
		for _, c in ipairs(g.shadow:GetChildren()) do
			if c:IsA("Frame") then list[#list + 1] = { c, "BackgroundTransparency", c.BackgroundTransparency } end
		end
	end
	return list
end

function Toast.new(ui)
	local self = setmetatable({ ui = ui, items = {}, offs = {} }, Toast)
	local bus = ui.E.bus
	self.offs[#self.offs + 1] = bus:on("status", function(text, isError, key) self:add(tostring(text), isError == true, key) end)
	self.offs[#self.offs + 1] = bus:on("statusClear", function(key) self:clear(key) end)
	self.offs[#self.offs + 1] = bus:on("moduleDisabled", function(module)
		self:add(tostring(module) .. " was switched off after errors", true)
	end)
	ui.life:own(function() self:destroy() end)
	return self
end

function Toast:add(text, isError, key)
	if key then
		for _, item in ipairs(self.items) do
			if item.key == key then self:setText(item, text) return item end
		end
	end
	if self.ui.sounds and not key then self.ui.sounds:play("status") end
	if #self.items >= MAX then
		-- (the oldest message without a key goes; a kept line only when every one has a key)
		local old = self.items[1]
		for _, item in ipairs(self.items) do if not item.key then old = item break end end
		self:remove(old, true)
	end
	local th = self.ui.theme
	local gui = K.frame("Toast", self.ui.root.layer)
	gui.AnchorPoint = Vector2.new(0.5, 0)
	gui.ZIndex = ZINDEX
	local glass = Glass.panel(th, gui, { cornerKind = "control", passThrough = true })
	local label = K.text("TextLabel", "Text", glass.panel)
	label.Text = text
	label.FontFace = th.font("text")
	label.TextSize = th.size(12.5)
	label.TextColor3 = isError and th.c.rec or th.c.text
	label.ZIndex = 2
	label.Size = UDim2.new(1, 0, 1, 0)
	local w = Layout.textWidth(text, th.font("text"), th.size(12.5), gui) + 36
	gui.Size = UDim2.new(0, w, 0, H)
	local item = { text = text, gui = gui, glass = glass, key = key, label = label, isError = isError }
	item.fade = captureFade(item)
	self.items[#self.items + 1] = item
	self:layout()
	self:fadeIn(item)
	if not key then task.delay(isError and 6 or 3, function() self:remove(item) end) end
	return item
end

-- (a kept message's new text: the same toast, resized)
function Toast:setText(item, text)
	if item.text == text then return end
	item.text = text
	W.set(item.label, "Text", text)
	local th = self.ui.theme
	local w = Layout.textWidth(text, th.font("text"), th.size(12.5), item.gui) + 36
	W.set(item.gui, "Size", UDim2.new(0, w, 0, H))
end

-- removes the kept message with this key
function Toast:clear(key)
	for _, item in ipairs(table.clone(self.items)) do
		if item.key == key then self:remove(item) end
	end
end

function Toast:fadeIn(item)
	local tw = self.ui.tween
	if not tw then return end
	for _, f in ipairs(item.fade) do W.set(f[1], f[2], 1) end
	for _, f in ipairs(item.fade) do tw:play(f[1], { [f[2]] = f[3] }) end
end

local function finish(item)
	item.glass:destroy()
	pcall(function() item.gui:Destroy() end)
end

-- (instant: no fade, when the list is full or the interface is torn down)
function Toast:remove(item, instant)
	local i = table.find(self.items, item)
	if not i then return end
	table.remove(self.items, i)
	self:layout()
	local tw = self.ui.tween
	if instant or not tw then finish(item) return end
	for _, f in ipairs(item.fade) do tw:play(f[1], { [f[2]] = 1 }) end
	task.delay(FADE_END, function() finish(item) end)
end

-- newest at the bottom, the others above it
function Toast:layout()
	local _, sh = self.ui.wm:screen()
	local n = #self.items
	for i, item in ipairs(self.items) do
		local y = sh - BOTTOM - H - (n - i) * (H + GAP)
		W.set(item.gui, "Position", UDim2.new(0.5, 0, 0, y))
	end
end

function Toast:destroy()
	for _, off in ipairs(self.offs) do off() end
	self.offs = {}
	for _, item in ipairs(table.clone(self.items)) do self:remove(item, true) end
end

return Toast
