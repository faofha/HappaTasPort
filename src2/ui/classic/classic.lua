-- ================================================================================================
--  CLASSIC  (TASpectrum ui, spec 8.5): V2.38.17's interface drawn by TASpectrum, for people who prefer it.
--  Its own ScreenGui ("TASpectrumClassic") next to the new interface's, built from V2's tree (ui/classic/tree)
--  the first time Classic is chosen (UI:setInterface). Only one interface is live; this one answers the
--  engine's questions while it is (pointerOver: the mouse on its open menu; modal: the menu open frees the
--  mouse). As in V2: the Menu key opens / closes the main menu (the stats panels stay), its tabs are
--  Controls / Settings / Saves / Help / More, a status line shows messages, and "TASpectrum Loaded" slides in
--  at the start. Help shows TASpectrum's topics (ui/win/helptext) in V2's expandable rows. The menu can be
--  dragged by its title; its place is kept per screen size (settings file: ui.classic.menu), apart from the
--  new interface's windows.
-- ================================================================================================
local Env = import("platform/env")
local Settings = import("engine/settings")
local ClassicTree = import("ui/classic/tree")
local ClassicBuild = import("ui/classic/build")
local Look = import("ui/classic/look")
local Background = import("ui/classic/background")
local SettingsRows = import("ui/classic/settingsrows")
local ControlsRows = import("ui/classic/controlsrows")
local CEditor = import("ui/classic/editor")
local Saves = import("ui/classic/saves")
local ClassicStats = import("ui/classic/stats")
local ClassicMobile = import("ui/classic/mobile")
local HelpText = import("ui/win/helptext")
local K = import("ui/kit/base")

local Classic = {}
Classic.__index = Classic

local NAME = "TASpectrumClassic"
local DISPLAY_ORDER = 10
local HELP_ROW, HELP_GAP, HELP_TIME = 40, 5, 0.25 -- (Help: a topic, the gap to the next, how long a box takes to open)
local TABS = { "Controls", "Settings", "Physics", "Auto", "Editor", "Saves", "Help", "More" }
local STATUS_TIME = 2.5
local u = UDim2.new

function Classic.new(ui)
	local E = ui.E
	local self = setmetatable({ ui = ui, E = E, shown = true, offs = {}, helpRows = {}, openHelp = nil }, Classic)
	local parent = ui.root.gui.Parent
	if parent then
		for _, g in ipairs(parent:GetChildren()) do
			if g.Name == NAME and g:IsA("ScreenGui") then pcall(function() g:Destroy() end) end
		end
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = NAME
	gui.ResetOnSpawn = false -- (IgnoreGuiInset off and Global ZIndex, as V2's UI.Create)
	pcall(function() gui.AutoLocalize = false end)
	pcall(function() gui.ZIndexBehavior = Enum.ZIndexBehavior.Global end)
	pcall(function() gui.DisplayOrder = DISPLAY_ORDER end)
	self.gui = gui
	-- V2.38.17's tree (byPath["MainMenu.SettingsFrame.List"] = that instance)
	local _, byPath = ClassicBuild.build(ClassicTree.TREE, ClassicTree.STYLES, gui)
	self.byPath = byPath
	self.menu = byPath.MainMenu
	-- (the Classic Look colours: before the rows, which ask it for their colours)
	self.look = Look.new(self)
	self.uis = Env.svc("UserInputService")
	self.guiService = Env.svc("GuiService")
	self.ts = Env.svc("TweenService")
	self.settingsRows = SettingsRows.build(self)
	-- (V3.16: the Physics tab, the Physics rows only, and its Reset)
	self.physicsRows = SettingsRows.build(self, { list = "MainMenu.PhysicsFrame.List", scroller = "MainMenu.PhysicsFrame",
		top = 52, live = true, shown = function(def) return def.physics == true and not def.switchFor end })
	self.controlRows = ControlsRows.build(self)
	self.saves = Saves.build(self)
	self.stats = ClassicStats.new(self)
	self:buildHelp()
	for _, name in ipairs({ "3UpdateLog", "5Credits" }) do -- (V3.1: their light boxes are drawn at once)
		local f = byPath["MainMenu.MoreFrame.List." .. name]
		if f then K.redrawOnGrow(f, byPath["MainMenu.MoreFrame"]) end
	end
	self:wire()
	self.background = Background.new(self)
	ClassicMobile.wire(self)
	self:placeMenu()
	pcall(function() gui.Parent = parent end)
	self.touch = self.uis ~= nil and self.uis.TouchEnabled and not self.uis.KeyboardEnabled
	if self.touch then
		-- (touch screens: no Controls tab, the others in a row over the whole width: V2's p19_menu.lua)
		byPath["MainMenu.ControlsToggle"].Visible = false
		local at, all = 0, 1 - byPath["MainMenu.ControlsToggle"].Size.X.Scale
		for i = 2, #TABS do
			local tb = byPath["MainMenu." .. TABS[i] .. "Toggle"]
			local w = tb.Size.X.Scale / all
			tb.Position, tb.Size = u(at, 0, 0.108, 0), u(w, 0, 0, 30)
			at = at + w
		end
		self:tab("Settings")
	else
		self:tab("Controls")
	end
	self:joinMessage()
	return self
end

-- ------------------------------------------------------------------------------------------------ menu
-- the Menu key: V2's menu.Visible (the stats panels stay)
function Classic:toggle()
	self.menu.Visible = not self.menu.Visible
	self.ui:updateModal()
end

-- shown / hidden as the live interface (UI:setInterface)
function Classic:show(on)
	self.shown = on == true
	self.gui.Enabled = self.shown and self.ui.live == "HappaTAS"
	if not self.gui.Enabled and self.picker then self.picker:close() end
	self.ui:updateModal()
end

-- the menu or the merge dialog is open: the mouse is free (V2's Menu.IsModalOpen)
function Classic:modal()
	return self.shown and (self.menu.Visible == true or self.byPath.Merge.Visible == true)
end

-- (3.5) moves inst to its goals over secs, or puts it there at once with Smooth Animations off; done() once it is there
-- (not when another move of the same part took over)
function Classic:glide(inst, secs, goals, done)
	local ts = self.ts
	self.glides = self.glides or setmetatable({}, { __mode = "k" })
	local old = self.glides[inst]
	if old and old.tween then pcall(old.tween.Cancel, old.tween) end
	local g = {}
	self.glides[inst] = g
	if ts and self.E.settings:on("smoothAnimations") and pcall(function()
		g.tween = ts:Create(inst, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals)
		g.tween:Play()
	end) then
		if done then task.delay(secs, function() if self.glides[inst] == g and not self.dead then done() end end) end
		return
	end
	for k, v in pairs(goals) do inst[k] = v end
	if done then done() end
end

-- V2's tab(): the chosen tab's button lighter, its frame shown
function Classic:tab(name)
	local b = self.byPath
	if self.picker then self.picker:close() end
	for _, t in ipairs(TABS) do b["MainMenu." .. t .. "Frame"].Visible = false end
	b["MainMenu." .. name .. "Frame"].Visible = not (self.touch and name == "Controls")
	self.tabName = name
	self:paintTabs()
	if name == "Saves" and self.saves then self.saves.refresh() end
	self:syncEditor()
end

-- (3.5) the Editor tab works only while it is on screen, and is made the first time it is
function Classic:syncEditor()
	local on = self.tabName == "Editor" and self.menu.Visible and self.gui.Enabled and not self.dead
	if on and not self.editor then self.editor = CEditor.build(self) end
	if self.editor then self.editor:setOpen(on) end
end

-- the tab buttons: the chosen one lighter, in the accent colour (a restyle calls this, never tab(): choosing
-- Saves again rebuilt its rows, and a new row's restyle chose it again)
function Classic:paintTabs()
	local b = self.byPath
	-- (V2.38.17: only the transparency marks the selected tab, the colour is the tab's own)
	for _, t in ipairs(TABS) do
		local tb = b["MainMenu." .. t .. "Toggle"]
		tb.BackgroundTransparency = (t == self.tabName) and 0.5 or 0.75
	end
end

function Classic:wire()
	local E, ui, life, b = self.E, self.ui, self.ui.life, self.byPath
	for _, t in ipairs(TABS) do
		life:connect(b["MainMenu." .. t .. "Toggle"].MouseButton1Click, function() self:tab(t) end)
	end
	life:connect(self.menu:GetPropertyChangedSignal("Visible"), function() self:syncEditor() end)
	life:connect(self.gui:GetPropertyChangedSignal("Enabled"), function() self:syncEditor() end)
	life:connect(b["MainMenu.PhysicsFrame.Reset"].MouseButton1Click, function() if E.physics then E.physics:reset() end end)
	-- (3.22: Pathfinder's buttons and its status)
	life:connect(b["MainMenu.AutoFrame.PickTarget"].MouseButton1Click, function() if E.auto then E.auto:pick() end end)
	life:connect(b["MainMenu.AutoFrame.Start"].MouseButton1Click, function() if E.auto then E.auto:toggle() end end)
	-- (3.24: Stop while it plans or follows)
	local function startLabel(busy) b["MainMenu.AutoFrame.Start"].Text = busy and "Stop" or "Start" end
	startLabel(E.auto and E.auto:busy())
	self.offs[#self.offs + 1] = E.bus:on("autoRunning", startLabel)
	life:connect(b["MainMenu.AutoFrame.Clear"].MouseButton1Click, function() if E.auto then E.auto:clear() end end)
	-- (3.5: Search Power: its three levels side by side, the chosen one darker, as the tabs)
	local power, s = Settings.byKey.searchPower, E.settings
	local function showPower(v)
		for _, o in ipairs(power.options) do b["MainMenu.AutoFrame.Power." .. o].BackgroundTransparency = o == v and 0.5 or 1 end
		b["MainMenu.AutoFrame.PowerHint"].Text = E.auto and E.auto.POWER_HINT[v] or ""
	end
	showPower(s:get(power.key))
	for _, o in ipairs(power.options) do
		life:connect(b["MainMenu.AutoFrame.Power." .. o].MouseButton1Click, function() s:set(power.key, o) end)
	end
	self.offs[#self.offs + 1] = s:changed(power.key, showPower)
	self:autoCard()
	for _, ev in ipairs({ "autoStatus", "autoRunning" }) do self.offs[#self.offs + 1] = E.bus:on(ev, function() self:autoCard() end) end
	-- (3.42) the pathfinder's details, 5 times a second while shown
	self.autoRows = {}
	local rs = Env.svc("RunService")
	if rs then
		local acc = 0
		life:connect(rs.Heartbeat, function(dt)
			acc = acc + (dt or 0)
			if acc < 0.2 then return end
			acc = 0
			if b["MainMenu.AutoFrame"].Visible and self.shown then self:autoDebug() end
		end)
	end
	life:connect(b["MainMenu.MoreFrame.List.1Model"].MouseButton1Click, function()
		local h = Env.genv.__TASpectrum
		if h and h.Unload then task.spawn(h.Unload) end
	end)
	b["MainMenu.MoreFrame.List.ToggleMicroProfiler"].Visible = not ui.classicOnly -- (a phone has no MicroProfiler)
	life:connect(b["MainMenu.MoreFrame.List.ToggleMicroProfiler"].MouseButton1Click, function()
		E.settings:set("showMicroProfiler", E.settings:on("showMicroProfiler") and 0 or 1)
	end)
	life:connect(b["JoinMessage.Close"].MouseButton1Click, function() b.JoinMessage.Visible = false end)
	-- the status line (V2's SetStatus): a message for a few seconds
	self.offs[#self.offs + 1] = E.bus:on("status", function(text, _, key) self:status(text, key) end)
	self.offs[#self.offs + 1] = E.bus:on("statusClear", function(key) self:statusClear(key) end)
	-- dragging the menu by its title
	local title = b["MainMenu.Title"]
	local from, start = nil, nil
	life:connect(self.uis.InputBegan, function(inp)
		if ui.live ~= "HappaTAS" or not self:modal() then return end
		local t = inp.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
		local p, s, pos = title.AbsolutePosition, title.AbsoluteSize, inp.Position
		if pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y then
			from, start = Vector2.new(pos.X, pos.Y), self.menuOffset or Vector2.zero
		end
	end)
	life:connect(self.uis.InputChanged, function(inp)
		if not from then return end
		local t = inp.UserInputType
		if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then return end
		local d = Vector2.new(inp.Position.X, inp.Position.Y) - from
		self:moveMenu(start + d)
	end)
	life:connect(self.uis.InputEnded, function(inp)
		if not from then return end
		local t = inp.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
		from = nil
		self:saveMenu()
	end)
end

-- (3.42) the Pathfinder tab's debug rows (AutoComplete:debugRows), left aligned under its status
-- (3.5) the Pathfinder tab's card: what it is doing, a line about it, how far along the way it is
function Classic:autoCard()
	local a, b = self.E.auto, self.byPath
	if not (a and a.card) then return end
	local c = a:card()
	b["MainMenu.AutoFrame.Card.Doing"].Text = c.title
	b["MainMenu.AutoFrame.Card.Status"].Text = c.line
	b["MainMenu.AutoFrame.Card.Bar.Fill"].Size = u(c.done or 0, 0, 1, 0)
	self:autoFit()
end

-- (3.5) a line about it that needs more than one line: the card grows, what is under it moves down
local CARD_LINE = 16
function Classic:autoFit()
	local b, F = self.byPath, "MainMenu.AutoFrame"
	local card, status = b[F .. ".Card"], b[F .. ".Card.Status"]
	local scale = card.AbsoluteSize.X / card.Size.X.Offset -- (the interface scale)
	if scale <= 0 then return end
	local more = math.max(0, math.floor(status.AbsoluteSize.Y / scale + 0.5) - CARD_LINE)
	if more == (self.cardMore or 0) then return end
	local by = u(0, 0, 0, more - (self.cardMore or 0))
	self.cardMore = more
	card.Size = card.Size + by
	b[F .. ".Card.Bar"].Position = b[F .. ".Card.Bar"].Position + by
	for _, n in ipairs({ "PickTarget", "Start", "Clear", "PowerTitle", "Power", "PowerHint", "Details" }) do
		b[F .. "." .. n].Position = b[F .. "." .. n].Position + by
	end
	b[F].CanvasSize = b[F].CanvasSize + by
end

-- its details: a name and a value a row
function Classic:autoDebug()
	self:autoCard()
	local E, b = self.E, self.byPath
	local rows = E.auto and E.auto.detailRows and E.auto:detailRows() or {}
	local frame, from = b["MainMenu.AutoFrame.Details"], b["MainMenu.AutoFrame.Card.Status"]
	for i, r in ipairs(rows) do
		local l = self.autoRows[i]
		if not l then
			local function label(name, x, w, dim)
				local q = from:Clone()
				q.Name, q.Text, q.TextTransparency = name .. i, "", dim
				q.Position, q.Size = u(0, x, 0, 8 + (i - 1) * 20), u(0, w, 0, 20)
				q.Parent = frame
				return q
			end
			l = { name = label("Name", 12, 64, 0.4), value = label("Value", 80, 268, 0) }
			self.autoRows[i] = l
			frame.Size = u(0, 360, 0, 16 + i * 20)
			b["MainMenu.AutoFrame"].CanvasSize = u(0, 0, 0, frame.Position.Y.Offset + 16 + i * 20 + 14)
		end
		l.name.Text, l.value.Text = tostring(r[1]), tostring(r[2])
	end
	for i = #rows + 1, #self.autoRows do self.autoRows[i].name.Text, self.autoRows[i].value.Text = "", "" end
end

-- 3.42: it fades in and out; a message with a key stays (joined with the other kept ones) until statusClear(key),
-- a message without one shows over them for STATUS_TIME s
local STATUS_FADE_IN, STATUS_FADE_OUT = 0.25, 0.35
function Classic:statusFade(label, to, time)
	self:glide(label, time, { TextTransparency = to })
end

function Classic:keptStatus()
	local parts = {}
	for _, k in ipairs(self.keptOrder or {}) do
		local t = self.kept[k]
		if t and t ~= "" then parts[#parts + 1] = t end
	end
	return table.concat(parts, "  -  ")
end

function Classic:status(text, key)
	local label = self.byPath.Status
	text = tostring(text or "")
	if key then
		self.kept = self.kept or {}
		self.keptOrder = self.keptOrder or {}
		if self.kept[key] == nil then table.insert(self.keptOrder, key) end
		local fresh = self.kept[key] == nil and not self.tempShown
		self.kept[key] = text
		if self.tempShown then return end -- (shown when the message over it goes)
		label.Text = self:keptStatus()
		if fresh then label.TextTransparency = 1; self:statusFade(label, 0, STATUS_FADE_IN) end
		return
	end
	label.Text = text
	label.TextTransparency = 1
	self:statusFade(label, 0, STATUS_FADE_IN)
	self.tempShown = true
	self.statusSeq = (self.statusSeq or 0) + 1
	local seq = self.statusSeq
	task.delay(STATUS_TIME, function()
		if self.statusSeq ~= seq or self.dead then return end
		local kept = self:keptStatus()
		if kept ~= "" then
			self.tempShown = false
			label.Text = kept
			label.TextTransparency = 0
			return
		end
		self:statusFade(label, 1, STATUS_FADE_OUT)
		task.delay(STATUS_FADE_OUT, function()
			if self.statusSeq ~= seq or self.dead then return end
			self.tempShown = false
			label.Text = self:keptStatus()
			label.TextTransparency = 0
		end)
	end)
end

function Classic:statusClear(key)
	if not (self.kept and self.kept[key] ~= nil) then return end
	self.kept[key] = nil
	local i = table.find(self.keptOrder, key)
	if i then table.remove(self.keptOrder, i) end
	if self.tempShown then return end
	local label = self.byPath.Status
	local kept = self:keptStatus()
	if kept ~= "" then label.Text = kept return end
	self:statusFade(label, 1, STATUS_FADE_OUT)
	local seq = (self.statusSeq or 0) + 1
	self.statusSeq = seq
	task.delay(STATUS_FADE_OUT, function()
		if self.statusSeq ~= seq or self.dead then return end
		label.Text = self:keptStatus()
		label.TextTransparency = 0
	end)
end

-- "TASpectrum Loaded" slides in, then out (V2's join message)
function Classic:joinMessage()
	local jm = self.byPath.JoinMessage
	self:glide(jm, 1, { Position = u(0, 10, 1, -10) })
	task.delay(5, function()
		if self.dead then return end
		self:glide(jm, 0.5, { Position = u(0, 10, 1, 150) })
	end)
end

-- ------------------------------------------------------------------------------------------------ the menu's place
local function screenKey(ui) return ui.wm and ui.wm:screenKey() or "default" end

function Classic:moveMenu(offset)
	self.menuOffset = offset
	self.menu.Position = u(0.5, offset.X, 0.5, offset.Y)
end

function Classic:saveMenu()
	local sf = self.E.settingsFile
	if not sf or not self.menuOffset then return end
	local t = sf:getUi()
	t.classic = t.classic or { menu = {} }
	t.classic.menu = t.classic.menu or {}
	t.classic.menu[screenKey(self.ui)] = { x = self.menuOffset.X, y = self.menuOffset.Y }
	sf:setUi(t)
end

function Classic:placeMenu()
	local sf = self.E.settingsFile
	local t = sf and sf:getUi()
	local p = t and t.classic and t.classic.menu and t.classic.menu[screenKey(self.ui)]
	if p then self:moveMenu(Vector2.new(p.x, p.y)) end
end

-- ------------------------------------------------------------------------------------------------ help
-- one V2-style expandable row per topic (p04_ui.lua H(); V2's own texts described V2)
function Classic:buildHelp()
	local list = self.byPath["MainMenu.HelpFrame.List"]
	for i, t in ipairs(HelpText.topics(self.E, "HappaTAS")) do
		local name = string.format("H%02d", i)
		-- (the text's own frame is far taller than any text, so its measured height is the whole text's)
		local node = { "TextButton", name, 50, { Size = u(1, 0, 0, HELP_ROW), Text = "", TextSize = 8 }, {
			{ "UICorner", "UICorner", 5, {} },
			{ "TextLabel", "N", 47, { Position = u(0, 15, 0, 0), Size = u(0.7, 0, 1, 0), Text = t.title, TextSize = 20 } },
			{ "TextLabel", "Expand", 51, { Position = u(1, -10, 0.5, 0), Size = u(0, 30, 0, 30), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 2,
				Text = "+", TextSize = 30 }, { { "UICorner", "UICorner", 5, {} } } },
			{ "Frame", "Expansion", 52, { Position = u(0, 0, 1, -8), Size = u(1, 0, 0, 0), Visible = false, ClipsDescendants = true }, {
				{ "UICorner", "UICorner", 5, {} },
				{ "TextLabel", "01", 49, { Position = u(0, 10, 0, 15), Size = u(1, -20, 0, 20000), Text = t.body, TextSize = 14 } },
			} },
			{ "UIStroke", "UIStroke", 22, {} },
		} }
		local b = ClassicBuild.node(node, ClassicTree.STYLES)
		b.Parent = list
		local row = { id = t.id, button = b, expansion = b.Expansion, expand = b.Expand, text = b.Expansion["01"] }
		self.helpRows[i] = row
		self.ui.life:connect(b.MouseButton1Click, function() self:openHelpRow(row) end)
		-- (Roblox measures a new text a frame late: the open box follows)
		self.ui.life:connect(row.text:GetPropertyChangedSignal("TextBounds"), function()
			if self.openHelp == row then self:fitHelp() end
		end)
	end
	self.offs[#self.offs + 1] = self.E.controls:changed(function()
		for i, t in ipairs(HelpText.topics(self.E, "HappaTAS")) do self.helpRows[i].text.Text = t.body end
	end)
	self:fitHelp()
end

-- the open topic's box as tall as its text, the topics under it and the scroll length to match; show: it was just
-- opened, so it comes into view (one above it may have folded)
function Classic:fitHelp(show)
	local sf, y = self.byPath["MainMenu.HelpFrame"], 0
	for _, r in ipairs(self.helpRows) do
		local h = r == self.openHelp and math.ceil(r.text.TextBounds.Y) + 30 or 0
		if h ~= r.h or y ~= r.y then
			local grown = h ~= r.h
			r.h, r.y = h, y
			if grown then
				self:glide(r.expansion, HELP_TIME, { Size = u(1, 0, 0, h) }, function() r.expansion.Visible = r.h > 0 end)
			end
			self:glide(r.button, HELP_TIME, { Position = u(0, 0, 0, y) })
		end
		y = y + HELP_ROW + math.max(0, h - 8) + HELP_GAP
	end
	self.byPath["MainMenu.HelpFrame.List"].Size = u(0, 360, 0, y - HELP_GAP)
	local goals = { CanvasSize = u(0, 0, 0, 10 + y - HELP_GAP + 10) }
	if show and self.openHelp then
		local r, at, view = self.openHelp, sf.CanvasPosition.Y, sf.AbsoluteSize.Y
		local top, bottom = r.y, r.y + 10 + HELP_ROW + r.h
		if top < at or bottom - top > view then at = top elseif bottom > at + view then at = bottom - view end
		goals.CanvasPosition = Vector2.new(0, at)
	end
	self:glide(sf, HELP_TIME, goals)
end

-- a click on a topic: open (V2: one at a time), or folded again
function Classic:openHelpRow(row)
	local open = self.openHelp
	if open then open.expand.Text = "+" end
	self.openHelp = open ~= row and row or nil
	if self.openHelp then
		row.expansion.Visible = true
		row.expand.Text = "-"
	end
	self:fitHelp(true)
end

-- ------------------------------------------------------------------------------------------------ the engine's questions
-- the mouse (m: UserInputService:GetMouseLocation()) is on the open menu, the merge dialog or Merge Stats (a
-- click there is never a Pause / Unpause)
function Classic:pointerOver(m)
	if not self.shown then return false end
	if not m then
		local ok, v = pcall(self.uis.GetMouseLocation, self.uis)
		if not ok then return false end
		m = v
	end
	local inset = Vector2.zero
	if self.guiService then pcall(function() inset = self.guiService:GetGuiInset() end) end
	local x, y = m.X - inset.X, m.Y - inset.Y
	for _, g in ipairs({ self.menu, self.byPath.Merge, self.byPath.MergeStats }) do
		if g.Visible then
			local p, s = g.AbsolutePosition, g.AbsoluteSize
			if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
		end
	end
	return false
end

function Classic:destroy()
	if self.dead then return end
	self.dead = true
	if self.picker then self.picker:close() end
	for _, off in ipairs(self.offs) do off() end
	self.offs = {}
	pcall(function() self.gui:Destroy() end)
end

return Classic
