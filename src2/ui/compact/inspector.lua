-- ================================================================================================
--  TASABILITY INSPECTOR  (TASpectrum ui, 3.5): two views of the same values (ui/win/inspectorvalues):
--  Inspector.build  the INSPECTOR side panel: every value in the sections Frame, Character, Camera & input, World
--    and Performance (a click on a title folds it). EDIT ticks what each view shows: the first box is this panel,
--    the second the small one.
--  Inspector.closed  the small one, in a corner of the screen while the menu is closed (the Menu key) or folded to
--    its title bar: the settings inspectorClosed (on / off) and inspectorCorner. It only shows: it takes no clicks.
--  Both follow the settings Show Stats (Idle / Create / Test) and Stats Text Size. Live keeps a set of rows up to
--  date: every frame while its view shows (nothing at all otherwise), a text written only when it changes, slow rows
--  5 times a second; paused on one frame, once a second.
--  What is ticked and folded is kept in the settings file's ui.inspector: hidden, closed, collapsed.
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local IV = import("ui/win/inspectorvalues")

local SLOW_EVERY, PERF_EVERY, PAUSED_EVERY = 0.2, 1, 1 -- (seconds)
local STAT_KEY = { "showStatsIdle", "showStatsCreate", "showStatsTest" }
local MODE_NAME = { "Idle", "Create", "Test" }
local ROW_H, TITLE_H, TOP, GAP, BOX = 18, 22, 24, 6, 16

local function saved(ui) return ui.E.settingsFile:getUi().inspector end
local function save(ui)
	local sf = ui.E.settingsFile
	sf:setUi(sf:getUi())
end

-- which values show in this mode (Show Stats): all of them, Frame at least (Test at another speed)
local function shownIn(E)
	if E.settings:on(STAT_KEY[E.mode] or "showStatsIdle") then return true, true end
	return false, E.mode == 3 and E.settings:get("playbackSpeed") ~= 1
end

-- whether the small Inspector has this value (the player's tick, else the ones ticked at first)
local function inClosed(ui, def)
	local on = saved(ui).closed[def.key]
	if on == nil then return def.closed == true end
	return on
end

-- ------------------------------------------------------------------------------------------------ live values
local Live = {}
Live.__index = Live

function Live.new(E, name)
	return setmetatable({ E = E, name = name, last = {}, memo = {}, values = {}, perf = { dt = 0, fps = 0, ms = 0 },
		perfT = 0, perfN = 0, slowT = 0, every = { want = {}, puts = {} }, fast = { want = {}, puts = {} } }, Live)
end

-- the rows kept up to date from now on: { def, value = a TextLabel } each
function Live:setRows(rows)
	local every, fast = { want = {}, puts = {} }, { want = {}, puts = {} }
	self.timed = false
	for _, r in ipairs(rows) do
		every.want[r.def.key] = true
		every.puts[#every.puts + 1] = r
		if not r.def.slow then
			fast.want[r.def.key] = true
			fast.puts[#fast.puts + 1] = r
		end
		if r.def.key == "tasMs" then self.timed = true end
	end
	self.every, self.fast = every, fast
	self:timing()
	if self.off then self:update(true) end
end

-- runs (every frame) or stops
function Live:run(on)
	if on and not self.off then
		self.pausedKey = nil
		self.off = self.E.pipe:add("PreRender", 230, self.name, function(dt) self:step(dt or 0) end, "ui")
		self:update(true)
	elseif not on and self.off then
		self.off()
		self.off = nil
	end
	self:timing()
end

-- the pipeline is timed only while a running view shows TASpectrum ms
function Live:timing()
	local pipe = self.E.pipe
	pipe.timers = pipe.timers or {}
	pipe.timers[self.name] = (self.off ~= nil and self.timed) or nil
	pipe.timing = next(pipe.timers) ~= nil
	if not pipe.timing then pipe.timeSum, pipe.timeFrames = 0, 0 end
end

function Live:step(dt)
	local E, perf = self.E, self.perf
	self.perfT, self.perfN = self.perfT + dt, self.perfN + 1
	perf.dt = dt
	if self.perfT >= PERF_EVERY then
		local pipe = E.pipe
		perf.fps = self.perfN / self.perfT
		perf.ms = (pipe.timeFrames or 0) > 0 and (pipe.timeSum or 0) / pipe.timeFrames * 1000 or 0
		pipe.timeSum, pipe.timeFrames, self.perfT, self.perfN = 0, 0, 0, 0
	end
	self.slowT = self.slowT + dt
	local slow = self.slowT >= SLOW_EVERY
	if E.mode == 2 and E.paused then
		local tl = E.tl
		local key = E.frame .. ":" .. tl:count() .. ":" .. tl.version .. ":" .. (tl.edits or 0)
		local changed = key ~= self.pausedKey
		self.pausedKey = key
		if not changed and self.slowT < PAUSED_EVERY then return end
		slow = true
	else
		self.pausedKey = nil
	end
	if slow then self.slowT = 0 end
	self:update(false, slow)
end

-- writes the values that changed (slowToo: the slow rows too; force: every row)
function Live:update(force, slowToo)
	local part = (force or slowToo) and self.every or self.fast
	if #part.puts == 0 then return end
	local ok, values = pcall(IV.values, self.E, self.perf, part.want, self.memo, self.values)
	if not ok then return end
	for _, r in ipairs(part.puts) do
		local v = values[r.def.key] or "-"
		if force or self.last[r] ~= v then
			self.last[r] = v
			W.paint(r.value, "Text", v)
		end
	end
end

-- a value's row: its name on the left, the value on the right
local function makeRow(parent, def)
	local gui = K.frame("Row_" .. def.key, parent)
	gui.Size = UDim2.new(1, 0, 0, ROW_H)
	local label = K.text("TextLabel", "Label", gui)
	label.Text = def.label
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Position, label.Size = UDim2.new(0, 8, 0, 0), UDim2.new(0.4, -8, 1, 0)
	local value = K.text("TextLabel", "Value", gui)
	value.Text = ""
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.Position, value.Size = UDim2.new(0.4, 0, 0, 0), UDim2.new(0.6, -8, 1, 0)
	return { key = def.key, def = def, gui = gui, label = label, value = value }
end

local function paintRow(row, th, size)
	W.set(row.label, "FontFace", th.font("text"))
	W.set(row.label, "TextSize", size)
	W.set(row.label, "TextColor3", th.c.text2)
	W.set(row.value, "FontFace", th.font("number"))
	W.set(row.value, "TextSize", size)
	W.set(row.value, "TextColor3", th.c.text)
end

-- the settings and events both views follow
local function follow(self, keys, f)
	local E = self.E
	for _, key in ipairs({ "showStatsIdle", "showStatsCreate", "showStatsTest", "playbackSpeed", "statsTextSize", table.unpack(keys) }) do
		self.offs[#self.offs + 1] = E.settings:changed(key, f)
	end
	self.offs[#self.offs + 1] = E.state:watch("mode", f)
	self.offs[#self.offs + 1] = self.ui.theme:changed(f)
	self.offs[#self.offs + 1] = E.bus:on("uiShown", f)
end

-- ------------------------------------------------------------------------------------------------ the side panel
local Insp = {}
Insp.__index = Insp

function Insp.build(cp, panel)
	local ui, E, body = cp.ui, cp.E, panel.body
	local self = setmetatable({ cp = cp, ui = ui, E = E, rows = {}, sections = {}, offs = {}, parts = {}, open = false,
		editing = false, live = Live.new(E, "ui.inspector") }, Insp)
	self.ctx = cp:groupedCtx(panel.gui)
	local note = K.text("TextLabel", "Note", body)
	note.Position, note.Size = UDim2.new(0, 6, 0, 0), UDim2.new(1, -60, 0, 18)
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextTruncate = Enum.TextTruncate.AtEnd
	self.note = note
	self.edit = CK.chip(self.ctx, body, "EDIT", { button = true, onClick = function() self:setEditing(not self.editing) end })
	self.edit.gui.AnchorPoint, self.edit.gui.Position = Vector2.new(1, 0), UDim2.new(1, -2, 0, 0)
	self.edit.gui.Size = UDim2.new(0, 48, 0, 18)
	self.parts[1] = self.edit
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position, list.Size = UDim2.new(0, 0, 0, TOP), UDim2.new(1, 0, 1, -TOP)
	list.ScrollBarThickness = 2
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.Parent = body
	self.list = list
	local scrolled = list:GetPropertyChangedSignal("CanvasPosition"):Connect(function() W.bump() end)
	self.offs[1] = function() scrolled:Disconnect() end
	self.lctx = cp:clippedCtx(list, self.ctx)
	for _, name in ipairs(IV.SECTIONS) do self:makeSection(name) end
	for _, def in ipairs(IV.LIST) do
		local sec = self.sections[def.section]
		local row = makeRow(sec.piece.body, def)
		self.rows[def.key] = row
		sec.rows[#sec.rows + 1] = row
	end
	follow(self, {}, function() self:refresh() end)
	self:refresh()
	return self
end

function Insp:makeSection(name)
	local piece = CK.section(self.lctx, self.list, name)
	CK.fixed(piece)
	self.parts[#self.parts + 1] = piece
	local header = K.frame("Header", piece.gui)
	header.Size = UDim2.new(1, 0, 0, TITLE_H)
	K.rect(piece, { gui = header, onRelease = function(_, clicked)
		if clicked then self:setCollapsed(name, not saved(self.ui).collapsed[name]) end
	end })
	self.sections[name] = { name = name, piece = piece, gui = piece.gui, title = piece.title, header = header, rows = {} }
end

-- EDIT: two boxes in every row instead of its value (this panel, the small Inspector)
function Insp:setEditing(on)
	self.editing = on == true
	self.edit:set(self.editing and "DONE" or "EDIT")
	for _, def in ipairs(IV.LIST) do
		local row = self.rows[def.key]
		if self.editing and not row.here then
			local function box(x, change)
				local b = P.checkbox(self.lctx, row.gui, "", { onChange = change })
				b.gui.AnchorPoint, b.gui.Position, b.gui.Size = Vector2.new(0.5, 0), UDim2.new(1, x, 0, 0), UDim2.new(0, BOX, 0, ROW_H)
				self.parts[#self.parts + 1] = b
				return b
			end
			row.here = box(-74, function(v) self:setHidden(def.key, not v) end)
			row.closed = box(-24, function(v) self:setClosed(def.key, v) end)
		end
		if row.here then
			W.set(row.here.gui, "Visible", self.editing)
			W.set(row.closed.gui, "Visible", self.editing)
		end
	end
	self:refresh()
end

function Insp:setHidden(key, on)
	saved(self.ui).hidden[key] = on or nil
	save(self.ui)
	self:refresh()
end

function Insp:setClosed(key, on)
	saved(self.ui).closed[key] = on == true
	save(self.ui)
	self:refresh()
end

function Insp:setCollapsed(name, on)
	saved(self.ui).collapsed[name] = on or nil
	save(self.ui)
	self:refresh()
end

-- everything from the settings again: the look, what shows and where, what is kept up to date
function Insp:refresh()
	if not self.open then
		self.live:run(false)
		return
	end
	local th, data, editing = self.ui.theme, saved(self.ui), self.editing
	local size = self.E.settings:get("statsTextSize")
	local all, frameToo = shownIn(self.E)
	W.set(self.note, "FontFace", th.font("text"))
	W.set(self.note, "TextSize", th.size(10.5))
	W.set(self.note, "TextColor3", th.c.text2)
	W.set(self.note, "Text", editing and "Shown: in this panel / menu closed"
		or not all and "Hidden in " .. (MODE_NAME[self.E.mode] or "Idle") or "")
	W.set(self.list, "ScrollBarImageColor3", th.c.accent)
	local y, live = 0, {}
	for _, name in ipairs(IV.SECTIONS) do
		local sec = self.sections[name]
		local folded = data.collapsed[name] == true and not editing
		local h, any = 2, false
		for _, row in ipairs(sec.rows) do
			local on = editing or ((all or (frameToo and name == "Frame")) and not data.hidden[row.key])
			any = any or on
			on = on and not folded
			W.set(row.gui, "Visible", on)
			W.set(row.value, "Visible", not editing)
			if on then
				paintRow(row, th, size)
				W.set(row.gui, "Position", UDim2.new(0, 0, 0, h))
				h = h + ROW_H
				if editing then
					row.here:set(not data.hidden[row.key])
					row.closed:set(inClosed(self.ui, row.def))
				else
					live[#live + 1] = row
				end
			end
		end
		W.set(sec.gui, "Visible", any)
		W.set(sec.title, "Text", (folded and "+ " or "- ") .. name:upper())
		if any then
			h = TITLE_H + (folded and 0 or h + 4)
			W.set(sec.gui, "Position", UDim2.new(0, 2, 0, y))
			W.set(sec.gui, "Size", UDim2.new(1, -6, 0, h))
			y = y + h + GAP
		end
	end
	W.set(self.list, "CanvasSize", UDim2.new(0, 0, 0, y))
	self.live:setRows(live)
	self.live:run(self.ui:tasabilityActive())
end

-- the panel opened / closed
function Insp:setOpen(on)
	self.open = on == true
	self:refresh()
end

function Insp:destroy()
	self.live:run(false)
	for _, off in ipairs(self.offs) do pcall(off) end
	for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
	self.offs, self.parts = {}, {}
end

-- ------------------------------------------------------------------------------------------------ menu closed
local Closed = {}
Closed.__index = Closed

local CORNER = { ["Top left"] = { 0, 0 }, ["Top right"] = { 1, 0 }, ["Bottom left"] = { 0, 1 }, ["Bottom right"] = { 1, 1 } }
local MARGIN, WIDTH = 10, 260

function Closed.new(cp)
	local ui, E = cp.ui, cp.E
	local self = setmetatable({ cp = cp, ui = ui, E = E, rows = {}, offs = {}, shown = false,
		live = Live.new(E, "ui.inspector.closed") }, Closed)
	-- (beside the interface's layer, which the Menu key hides; the same scale)
	local gui = K.frame("InspectorClosed", ui.root.gui, Color3.new(0, 0, 0))
	gui.Visible = false
	gui.BackgroundTransparency = 0.2
	self.gui = gui
	self.scale = Instance.new("UIScale")
	self.scale.Parent = gui
	self.stroke = CK.border(gui)
	self.line = CK.accentLine(gui)
	follow(self, { "inspectorClosed", "inspectorCorner", "interfaceScale" }, function() self:refresh() end)
	self:refresh()
	return self
end

function Closed:wanted()
	local ui, cp = self.ui, self.cp
	return ui.live == "Tasability" and (ui.shown == false or cp.folded) and self.E.settings:on("inspectorClosed")
end

function Closed:refresh()
	local E, th, on = self.E, self.ui.theme, self:wanted()
	local list = {}
	if on then
		local all, frameToo = shownIn(E)
		for _, def in ipairs(IV.LIST) do
			if (all or (frameToo and def.section == "Frame")) and inClosed(self.ui, def) then list[#list + 1] = def end
		end
	end
	self.shown = #list > 0
	W.set(self.gui, "Visible", self.shown)
	if not self.shown then
		self.live:run(false)
		return
	end
	local size = E.settings:get("statsTextSize")
	local rh = math.ceil(size * 1.55)
	for _, row in pairs(self.rows) do W.set(row.gui, "Visible", false) end
	local live = {}
	for i, def in ipairs(list) do
		local row = self.rows[def.key]
		if not row then
			row = makeRow(self.gui, def)
			self.rows[def.key] = row
		end
		paintRow(row, th, size)
		W.set(row.gui, "Visible", true)
		W.set(row.gui, "Position", UDim2.new(0, 0, 0, 5 + (i - 1) * rh))
		W.set(row.gui, "Size", UDim2.new(1, 0, 0, rh))
		live[i] = row
	end
	W.set(self.scale, "Scale", E.settings:get("interfaceScale") / 100)
	local c = CORNER[E.settings:get("inspectorCorner")] or CORNER["Bottom right"]
	local _, _, top = self.ui.wm:screen()
	W.set(self.gui, "AnchorPoint", Vector2.new(c[1], c[2]))
	W.set(self.gui, "Position", UDim2.new(c[1], c[1] == 0 and MARGIN or -MARGIN, c[2],
		c[2] == 0 and top * self.scale.Scale + MARGIN or -MARGIN))
	W.set(self.gui, "Size", UDim2.new(0, math.floor(WIDTH * size / 11 + 0.5), 0, #list * rh + 9))
	if th.shades then
		W.set(self.gui, "BackgroundColor3", th.shades.window)
		CK.paintBorder(self.gui, self.stroke, th)
	end
	W.set(self.line, "BackgroundColor3", th.c.accent)
	self.live:setRows(live)
	self.live:run(true)
end

function Closed:destroy()
	self.live:run(false)
	for _, off in ipairs(self.offs) do pcall(off) end
	self.offs = {}
	pcall(function() self.gui:Destroy() end)
end

return { build = Insp.build, closed = Closed.new }
