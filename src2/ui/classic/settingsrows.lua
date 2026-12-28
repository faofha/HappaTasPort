-- ================================================================================================
--  CLASSIC SETTINGS ROWS  (TASpectrum ui, spec 8.5): the classic Settings tab as V2.38.17 had it: a row per
--  setting V2.38.17 has (its label and section names), plus the Classic interface switch and a switch per mode of
--  Speed Hack In ("Speed Hack in Idle" / "in Create": the one multi setting); the New interface's
--  own settings (Appearance) are not shown here and keep their values. A switch for a toggle, V2's input box for
--  everything else. A row shows the store when it is built and follows its change events; a value the store
--  refuses shows the old one again. Nothing here keeps a copy of a setting.
-- ================================================================================================
local Settings = import("engine/settings")
local ClassicTree = import("ui/classic/tree")
local ClassicBuild = import("ui/classic/build")
local SettingsWin = import("ui/looks")
local ClassicPicker = import("ui/classic/colorpicker")
local Physics = import("world/physics")

local SettingsRows = {}

local u, v2 = UDim2.new, Vector2.new
-- (a touch screen without a keyboard, a phone: rows and switches big enough for a finger, 40 px rows and 46 x 22
-- switches instead of V2's 30 and 30 x 15)
local ROW_H, HEADER_H = 30, 28
local SWITCH_W, SWITCH_H, KNOB = 30, 15, 22
-- (decided when the Settings tab is built, from the interface's own phone rule made at start: classicOnly)
local function sizeFor(touch)
	ROW_H = touch and 40 or 30
	SWITCH_W, SWITCH_H, KNOB = touch and 46 or 30, touch and 22 or 15, touch and 28 or 22
end
-- (V2.38.17's knobs; their colours are the Classic Look's Switch On / Switch Off)
local SWITCH_ON = { Position = u(1, 0, 0.5, 0), color = "classicSwitchOn" }
-- V2.38.17's labels and section names where they differ from its setting names
local LABELS = { speedHack = "Speed Hack (slow motion)", speedHackSpeed = "Speed (0.1 - 1, 0.5 = half)",
	invisibleMouseSpeed = "NohBoard Mouse Speed", syncKitObjects = "Sync Kit Objects (Beat Blocks, Turrets)",
	microProfilerScale = "MicroProfiler Size (1 = Roblox)", microProfilerTextOffset = "MicroProfiler Text Offset (px, - = up)",
	allowPlayerGuiInterface = "Allow Visible Interface (PlayerGui)" }
local SECTIONS = { ["Speed hack"] = "Speed Hack", ["World sync"] = "World Sync", ["HappaTAS look"] = "HappaTAS Look" }
-- (and a multi row with Classic labels: a switch per option, keyed "<key>:<option>")
-- (and Classic Look: the rows only Classic has)
-- (and the rows marked classicToo: the Glide settings, Replay Chat)
local function shownHere(def)
	if def.hidden or def.physics then return false end -- (V3.16: Physics rows are in the Physics tab) -- (V3.1: no setting of its own any more)
	return def.v2 ~= nil or def.key == "interface" or (def.kind == "multi" and def.classic ~= nil) or def.classicOnly == true
		or def.classicToo == true
end
SettingsRows.shownHere = shownHere
local SWITCH_OFF = { Position = u(0, 0, 0.5, 0), color = "classicSwitchOff" }

-- V2's row shapes (p04_ui.lua toggleRow / numberRow)
local function toggleRow(def, order)
	return { "Frame", def.key, 34, { Size = u(1, 0, 0, ROW_H), LayoutOrder = order }, {
		{ "UICorner", "UICorner", 5, {} },
		{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.75, 0, 1, 0), Text = LABELS[def.key] or def.name, TextSize = 16 } },
		{ "TextButton", "Switch", 36, { Position = u(0.9, 0, 0.5, 0), Size = u(0, SWITCH_W, 0, SWITCH_H), AnchorPoint = v2(0.5, 0.5), Text = "", TextSize = 13 }, {
			{ "UICorner", "UICorner", 37, {} },
			{ "Frame", "Switcher", 38, { Position = u(0, 0, 0.5, 0), Size = u(0, KNOB, 0, KNOB), AnchorPoint = v2(0.5, 0.5) }, {
				{ "UICorner", "UICorner", 37, {} },
			} },
		} },
		{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } },
	} }
end
local function inputRow(def, order)
	local label = LABELS[def.key] or def.name
	local labelSize = (#label > 24) and 13 or 16
	return { "Frame", def.key, 34, { Size = u(1, 0, 0, ROW_H), LayoutOrder = order }, {
		{ "UICorner", "UICorner", 5, {} },
		{ "TextBox", "Input", 40, { Position = u(0.9, 0, 0.5, 0), Size = u(0.15, 0, 0.7, 0), AnchorPoint = v2(0.5, 0.5), Text = "", TextSize = 13, PlaceholderText = "" }, {
			{ "UICorner", "UICorner", 5, {} },
			{ "UIStroke", "UIStroke", 41, {} },
		} },
		{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.75, 0, 1, 0), Text = label, TextSize = labelSize } },
		{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } },
	} }
end

-- a choice: a box like the input box that shows the choice; a click goes to the next one (New -> Classic -> New)
local function cycleRow(def, order)
	local label = LABELS[def.key] or def.name
	return { "Frame", def.key, 34, { Size = u(1, 0, 0, ROW_H), LayoutOrder = order }, {
		{ "UICorner", "UICorner", 5, {} },
		{ "TextButton", "Cycle", 20, { Position = u(0.86, 0, 0.5, 0), Size = u(0.23, 0, 0.7, 0), AnchorPoint = v2(0.5, 0.5), Text = "", TextSize = 13 }, {
			{ "UICorner", "UICorner", 5, {} },
			{ "UIStroke", "UIStroke", 41, {} },
		} },
		{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.7, 0, 1, 0), Text = label, TextSize = (#label > 24) and 13 or 16 } },
		{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } },
	} }
end

-- a picked text (NohBoard Layout / Style): a box like the cycle box that shows the choice; a click opens a list
-- under it (8 entries seen, it scrolls past that), a click on an entry picks it
local function pickRow(def, order)
	local label = LABELS[def.key] or def.name
	return { "Frame", def.key, 34, { Size = u(1, 0, 0, ROW_H), LayoutOrder = order }, {
		{ "UICorner", "UICorner", 5, {} },
		{ "TextButton", "Pick", 20, { Position = u(0.79, 0, 0.5, 0), Size = u(0.37, 0, 0.7, 0), AnchorPoint = v2(0.5, 0.5), Text = "", TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd }, {
			{ "UICorner", "UICorner", 5, {} },
			{ "UIStroke", "UIStroke", 41, {} },
		} },
		{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.55, 0, 1, 0), Text = label, TextSize = (#label > 24) and 13 or 16 } },
		{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } },
	} }
end

-- (3.5) a section's options behind one button on the right side: the button's row and the box the rows go in
-- (NohBoard: all but its on / off switch)
local DROPS = { NohBoard = { name = "NohBoard Options", outside = "showNohBoard" } }
local DROP_TIME = 0.3
local function dropRow(section, order)
	return { "Frame", "Drop_" .. section, 34, { Size = u(1, 0, 0, ROW_H), LayoutOrder = order }, {
		{ "UICorner", "UICorner", 5, {} },
		{ "TextButton", "Drop", 20, { Position = u(0.86, 0, 0.5, 0), Size = u(0.23, 0, 0.7, 0), AnchorPoint = v2(0.5, 0.5), Text = "", TextSize = 13 }, {
			{ "UICorner", "UICorner", 5, {} },
			{ "UIStroke", "UIStroke", 41, {} },
			{ "TextLabel", "Arrow", 35, { Position = u(0.5, 0, 0.5, 0), Size = u(0, 20, 0, 20), AnchorPoint = v2(0.5, 0.5), Text = "\226\150\188", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center } },
		} },
		{ "TextLabel", "N", 35, { Position = u(0, 10, 0, 0), Size = u(0.7, 0, 1, 0), Text = DROPS[section].name, TextSize = 16 } },
		{ "Frame", "Border", 39, { Position = u(0, 0, 1, 0), Size = u(1, 0, 0, 1), AnchorPoint = v2(0, 1) } },
	} }
end

local PICK_ROWS, PICK_H = 8, 22

-- the open list of a picked row: under MainMenu (the settings list would clip it), at the box, in the box's colours
-- (onPick(v): instead of writing the setting key)
local function openPick(classic, r, key, options, labelOf, onPick)
	local s, life = classic.E.settings, classic.ui.life
	local main = classic.byPath["MainMenu"] or r.frame
	local btn = r.pick
	local n = #options
	local holder = Instance.new("Frame")
	holder.Name = "PickList"
	holder.BorderSizePixel = 0
	holder.BackgroundColor3 = btn.BackgroundColor3
	holder.ZIndex = 60
	local at = btn.AbsolutePosition - main.AbsolutePosition
	holder.Position = u(0, at.X, 0, at.Y + btn.AbsoluteSize.Y + 2)
	holder.Size = u(0, math.max(btn.AbsoluteSize.X, 160), 0, PICK_H * math.min(math.max(n, 1), PICK_ROWS) + 4)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = holder
	local sf = Instance.new("ScrollingFrame")
	sf.Name = "Scroll"
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 4
	sf.ZIndex = 61
	sf.Position = u(0, 0, 0, 2)
	sf.Size = u(1, 0, 1, -4)
	sf.CanvasSize = u(0, 0, 0, PICK_H * n)
	sf.Parent = holder
	for i, v in ipairs(options) do
		local b = Instance.new("TextButton")
		b.Name = "Option"
		b.BorderSizePixel = 0
		b.BackgroundTransparency = 1
		b.AutoButtonColor = false
		b.Size = u(1, -6, 0, PICK_H)
		b.Position = u(0, 3, 0, PICK_H * (i - 1))
		b.TextSize, b.TextColor3 = 13, btn.TextColor3
		pcall(function() b.FontFace = btn.FontFace end)
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.Text = labelOf(v)
		b.ZIndex = 62
		b.Parent = sf
		life:connect(b.MouseEnter, function() b.BackgroundTransparency = 0.85 end)
		life:connect(b.MouseLeave, function() b.BackgroundTransparency = 1 end)
		life:connect(b.MouseButton1Click, function()
			if onPick then onPick(v) else s:set(key, v) end
			if r.list == holder then r.list = nil end
			holder:Destroy()
		end)
	end
	holder.Parent = main
	return holder
end
SettingsRows.openPick = openPick

-- every row into classic's Settings list; returns { [key] = row } (row: frame, label, and switch / knob / on,
-- or input, or cycle)
-- opts (V3.16, the Physics tab): list / scroller (byPath names), top (the list's y), shown(def), live (3.20: the Physics
-- values that aren't held show the character's own, every frame while the tab shows)
function SettingsRows.build(classic, opts)
	opts = opts or {}
	local E, life = classic.E, classic.ui.life
	local s = E.settings
	local list = classic.byPath[opts.list or "MainMenu.SettingsFrame.List"]
	local scroller = classic.byPath[opts.scroller or "MainMenu.SettingsFrame"]
	sizeFor(classic.ui.classicOnly == true)
	local look = classic.look
	local rows, last, order, height = {}, nil, 0, 0
	local titles = {}
	local liveRows = {}
	-- a switch's knob to on / off (slides unless instant)
	local function knobTo(r, on, instant)
		if r.on == on then return end
		r.on = on
		local target = on and SWITCH_ON or SWITCH_OFF
		local bg = look:color(target.color)
		if instant then
			r.knob.Position, r.knob.BackgroundColor3 = target.Position, bg
		else
			r.knob.BackgroundColor3 = bg
			classic:glide(r.knob, 0.25, { Position = target.Position })
		end
	end
	-- (knobs and section titles are painted here: repainted when the Classic Look changes)
	classic.offs[#classic.offs + 1] = look:changed(function()
		for _, h in ipairs(titles) do h.TextColor3 = look:color("classicSectionTitle") end
		for _, r in pairs(rows) do
			if r.knob and r.on ~= nil then r.knob.BackgroundColor3 = look:color(r.on and "classicSwitchOn" or "classicSwitchOff") end
		end
	end)
	-- (on a phone there is no choice of interface: Classic only; nor NohBoard or the MicroProfiler: pcOnly)
	local phone = classic.ui.classicOnly == true
	local function here(def)
		if opts.shown then return opts.shown(def) end
		return shownHere(def) and not (phone and (def.key == "interface" or def.pcOnly))
	end
	-- (3.5) the drop-downs: where a setting's row goes, and what they are out by now
	local top, openH = list, 0
	local function resize(glide)
		local listH, canvasH = u(0, 360, 0, height + openH), u(0, 0, 0, height + openH + 50 + (opts.top or 0))
		if glide then
			classic:glide(list, DROP_TIME, { Size = listH })
			classic:glide(scroller, DROP_TIME, { CanvasSize = canvasH })
		else
			list.Size, scroller.CanvasSize = listH, canvasH
		end
	end
	local function dropFor(def)
		local d = DROPS[def.section]
		if not d or def.key == d.outside or opts.shown then return nil end
		local r = rows["drop:" .. def.section]
		if r then return r end
		order = order + 1
		local f = ClassicBuild.node(dropRow(def.section, order), ClassicTree.STYLES)
		f.Parent = top
		height = height + ROW_H
		order = order + 1
		local box = Instance.new("Frame")
		box.Name = "Box_" .. def.section
		box.BackgroundTransparency, box.BorderSizePixel = 1, 0
		box.ClipsDescendants, box.Visible = true, false
		box.LayoutOrder, box.Size = order, u(1, 0, 0, 0)
		local ll = Instance.new("UIListLayout")
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = box
		box.Parent = top
		r = { frame = f, label = f.N, button = f.Drop, arrow = f.Drop.Arrow, box = box, height = 0, open = false, keys = {} }
		rows["drop:" .. def.section] = r
		life:connect(r.button.MouseButton1Click, function()
			r.open = not r.open
			openH = openH + (r.open and r.height or -r.height)
			if r.open then
				box.Visible = true
			else
				for _, k in ipairs(r.keys) do if rows[k].close then rows[k].close() end end
			end
			classic:glide(box, DROP_TIME, { Size = u(1, 0, 0, r.open and r.height or 0) }, function() box.Visible = r.open end)
			classic:glide(r.arrow, DROP_TIME, { Rotation = r.open and 180 or 0 })
			resize(true)
		end)
		return r
	end
	for _, def in ipairs(Settings.SCHEMA) do
		local drop = here(def) and dropFor(def) or nil
		list = drop and drop.box or top
		if not here(def) then
			-- (the New interface's only; on a phone there is no choice of interface)
		elseif def.section ~= last then
			last = def.section
			order = order + 1
			local secName = SECTIONS[def.section] or def.section
			local h = ClassicBuild.node({ "TextLabel", "Section_" .. secName, 16, { Size = u(1, 0, 0, HEADER_H), Text = secName,
				TextSize = 14, LayoutOrder = order } }, ClassicTree.STYLES)
			pcall(function() h.TextColor3 = look:color("classicSectionTitle") end) -- (V2's section colour by default)
			look:own(h, "TextColor3")
			titles[#titles + 1] = h
			h.Parent = list
			height = height + HEADER_H
		end
		if here(def) and def.kind == "multi" then
		-- a switch per option ("Speed Hack in Idle"): each one ticks or unticks its option in the one setting
		local key = def.key
		for _, o in ipairs(def.options) do
			order = order + 1
			local f = ClassicBuild.node(toggleRow({ key = key .. ":" .. o, name = def.classic[o] or o }, order), ClassicTree.STYLES)
			f.Parent = list
			local r = { frame = f, label = f.N, switch = f.Switch, knob = f.Switch.Switcher, on = nil }
			look:own(r.knob, "BackgroundColor3")
			local function show(instant)
				local on = s:has(key, o)
				if r.on == on then return end
				r.on = on
				local target = on and SWITCH_ON or SWITCH_OFF
				if instant then
					r.knob.Position, r.knob.BackgroundColor3 = target.Position, look:color(target.color)
				else
					r.knob.BackgroundColor3 = look:color(target.color)
					classic:glide(r.knob, 0.25, { Position = target.Position })
				end
			end
			show(true)
			life:connect(r.switch.MouseButton1Click, function()
				local out = {}
				for _, x in ipairs(def.options) do
					local on = s:has(key, x)
					if x == o then on = not on end
					if on then out[#out + 1] = x end
				end
				s:set(key, table.concat(out, ","))
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, function() show(false) end)
			rows[key .. ":" .. o] = r
			height = height + ROW_H
		end
		elseif here(def) then
		order = order + 1
		local key = def.key
		local r
		if def.kind == "text" and def.pick then
			local f = ClassicBuild.node(pickRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, pick = f.Pick }
			local function labelOf(v)
				return E.nohboard and E.nohboard:label(key, v) or tostring(v or "")
			end
			local row = r
			local function closeList()
				if row.list then pcall(function() row.list:Destroy() end) end
				row.list = nil
			end
			row.close = closeList
			row.pick.Text = labelOf(s:get(key))
			life:connect(row.pick.MouseButton1Click, function()
				-- (a second click on the box closes the list; the list is made fresh each time, so a zip put in
				-- TASpectrum/NohBoard while the menu was open shows up)
				if row.list then closeList() return end
				row.list = openPick(classic, row, key, E.nohboard and E.nohboard:options(key) or {}, labelOf)
			end)
			life:connect(scroller:GetPropertyChangedSignal("CanvasPosition"), closeList)
			classic.offs[#classic.offs + 1] = function() closeList() end
			classic.offs[#classic.offs + 1] = s:changed(key, function(v) row.pick.Text = labelOf(v) end)
		elseif def.kind == "choice" then
			local f = ClassicBuild.node(cycleRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, cycle = f.Cycle }
			r.cycle.Text = tostring(s:get(key))
			life:connect(r.cycle.MouseButton1Click, function()
				local i = table.find(def.options, s:get(key)) or 0
				s:set(key, def.options[i % #def.options + 1])
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, function(v) r.cycle.Text = tostring(v) end)
		elseif def.onKey and def.kind == "toggle" then
			-- (3.20, the Physics tab: an on / off value as a switch: it shows the character's own while it isn't held; a
			-- click holds the other, Reset lets it go)
			local f = ClassicBuild.node(toggleRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, switch = f.Switch, knob = f.Switch.Switcher, on = nil }
			look:own(r.knob, "BackgroundColor3")
			local row = r
			local lr = {}
			function lr.show(instant) knobTo(row, Settings.boxText(s, def, Physics.live(E, key)) == "On", instant) end
			lr.show(true)
			life:connect(r.switch.MouseButton1Click, function()
				s:set(key, row.on and 0 or 1)
				s:set(def.onKey, 1)
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, function() lr.show(false) end)
			classic.offs[#classic.offs + 1] = s:changed(def.onKey, function() lr.show(false) end)
			liveRows[#liveRows + 1] = lr
		elseif def.onKey then
			-- (3.18, the Physics tab: a value box; 3.20: while it isn't held it shows the character's own value (Physics
			-- .live); a value typed = held, empty = let go, left as it was = nothing held)
			local f = ClassicBuild.node(inputRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, input = f.Input }
			local inp = r.input
			inp.PlaceholderText = "Game"
			local lr = {}
			local function put()
				local t = Settings.boxText(s, def, Physics.live(E, key))
				lr.shown = t
				if inp.Text ~= t then inp.Text = t end
			end
			function lr.show()
				if inp:IsFocused() then return end -- (what is being typed stays)
				put()
			end
			put()
			life:connect(inp.FocusLost, function()
				if not Settings.setBox(s, def, inp.Text, lr.shown) then E.bus:emit("status", "Type a number, or nothing for the game's own", true) end
				put()
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, lr.show)
			classic.offs[#classic.offs + 1] = s:changed(def.onKey, lr.show)
			liveRows[#liveRows + 1] = lr
		elseif def.kind == "toggle" then
			local f = ClassicBuild.node(toggleRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, switch = f.Switch, knob = f.Switch.Switcher, on = nil }
			look:own(r.knob, "BackgroundColor3")
			local function show(v, instant)
				local on = v ~= 0
				if r.on == on then return end
				r.on = on
				local target = on and SWITCH_ON or SWITCH_OFF
				local bg = look:color(target.color)
				if instant then
					r.knob.Position, r.knob.BackgroundColor3 = target.Position, bg
				else
					r.knob.BackgroundColor3 = bg
					classic:glide(r.knob, 0.25, { Position = target.Position })
				end
			end
			show(s:get(key), true)
			life:connect(r.switch.MouseButton1Click, function()
				s:set(key, s:on(key) and 0 or 1)
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, function(v) show(v, false) end)
		else
			local f = ClassicBuild.node(inputRow(def, order), ClassicTree.STYLES)
			f.Parent = list
			r = { frame = f, label = f.N, input = f.Input }
			local inp = r.input
			inp.Text = tostring(s:get(key))
			if def.kind == "color" or def.kind == "autocolor" then
				-- (Classic Look: a swatch of the colour in use; a click opens the colour picker)
				local sw = Instance.new("TextButton")
				sw.Name, sw.Text, sw.BorderSizePixel, sw.AutoButtonColor = "Swatch", "", 0, false
				sw.AnchorPoint, sw.Position, sw.Size = Vector2.new(0.5, 0.5), u(0.77, 0, 0.5, 0), u(0, 22, 0, 18)
				sw.ZIndex = inp.ZIndex
				local sc = Instance.new("UICorner")
				sc.CornerRadius = UDim.new(0, 4)
				sc.Parent = sw
				look:own(sw, "BackgroundColor3")
				sw.Parent = f
				r.swatch = sw
				local function paint()
					if def.kind == "autocolor" then
						sw.BackgroundColor3 = look:color(key)
					else
						sw.BackgroundColor3 = Color3.fromHex(tostring(s:get(key)):sub(2))
					end
				end
				paint()
				classic.offs[#classic.offs + 1] = look:changed(paint)
				classic.offs[#classic.offs + 1] = s:changed(key, paint)
				life:connect(sw.MouseButton1Click, function() ClassicPicker.open(classic, key) end)
			end
			life:connect(inp.FocusLost, function()
				local text = inp.Text:gsub("^%s+", ""):gsub("%s+$", "")
				if key == "theme" then
					-- (a look by name, as the Settings window's list: an empty box or an unknown name changes nothing)
					if text ~= "" and text ~= s:get(key) and not SettingsWin.applyLook(E, text) then
						E.bus:emit("status", "No saved look named \"" .. text .. "\"", true)
					end
				elseif text ~= "" or def.kind == "autocolor" or def.default == "" then
					s:set(key, inp.Text) -- (an empty colour box = Auto; an empty Background = none)
				end
				inp.Text = tostring(s:get(key)) -- (the store's own spelling, or the old value when refused)
			end)
			classic.offs[#classic.offs + 1] = s:changed(key, function(v) inp.Text = tostring(v) end)
		end
		rows[key] = r
		if drop then
			drop.height = drop.height + ROW_H
			drop.keys[#drop.keys + 1] = key
		else
			height = height + ROW_H
		end
		end
	end
	list = top
	-- (the list and its scroller fit every row: V2's lists were sized by hand for V2's settings)
	resize(false)
	if opts.live then
		-- (3.20) the character's values every frame, only while the tab shows (HappaTAS live, its menu open)
		local off
		local function follow()
			local on = scroller.Visible == true
			if on and not off then
				off = E.pipe:add("PreRender", 238, "ui.classic.physics", function()
					if not classic.shown or classic.ui.live ~= "HappaTAS" or not (classic.menu and classic.menu.Visible) then return end
					for _, lr in ipairs(liveRows) do lr.show() end
				end, "ui")
				for _, lr in ipairs(liveRows) do lr.show() end
			elseif not on and off then
				off()
				off = nil
			end
		end
		local vc = scroller:GetPropertyChangedSignal("Visible"):Connect(follow)
		classic.offs[#classic.offs + 1] = function() vc:Disconnect(); if off then off(); off = nil end end
		follow()
	end
	return rows
end

return SettingsRows
