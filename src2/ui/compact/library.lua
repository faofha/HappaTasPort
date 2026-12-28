-- ================================================================================================
--  TASABILITY LIBRARY  (TASpectrum ui, 3.5): the LIBRARY side panel, the place's saved runs. From the top: the run
--  in use (its length, whether it is saved), a search box and the order, the folder shown (+ makes one from the name
--  box, x deletes an empty one), the runs (a name, then length, frames and date under it; "+2" shows a run's
--  attempts), a line about the selected run, the name box, Save / New attempt / Load, Rename / Merge / Delete and
--  Move to. Saving over a run and Delete ask for a second click within 3 s. Save, New attempt, Load and Merge are dim
--  while a save or load runs (E.busy); refusals and results are status messages. The list is read again when the
--  panel opens and after every save or load (bus "persist").
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local CK = import("ui/compact/kit")
local P = import("ui/compact/parts")
local Search = import("ui/compact/search")
local Util = import("engine/util")
local Files = import("platform/files")

local TLibrary = {}

local PAD, ROW_H, CONFIRM, EVERY = 2, 34, 3, 0.2
local SORTS = {
	{ "Name A-Z", "name", false }, { "Name Z-A", "name", true }, { "Newest", "date", true },
	{ "Oldest", "date", false }, { "Longest", "length", true }, { "Shortest", "length", false },
}
local ALL, MOVE_LABEL, TOP_LEVEL = "All runs", "Choose a folder", "Top level"
local LIST_Y, BOTTOM = 84, 132 -- (what is above and below the list)

local lower = string.lower

local function sizeText(n)
	n = n or 0
	if n < 1024 then return n .. " B" end
	if n < 1024 * 1024 then return string.format("%.1f KB", n / 1024) end
	return string.format("%.1f MB", n / 1024 / 1024)
end

local function dateText(t)
	if type(t) ~= "number" or t <= 0 then return nil end
	return os.date("%Y-%m-%d %H:%M", t)
end

function TLibrary.build(cp, panel)
	local ui, E, body = cp.ui, cp.E, panel.body
	local ctx, th = cp:groupedCtx(panel.gui), ui.theme
	local lw = { ui = ui, E = E, open = false, offs = {}, parts = {}, rows = {}, visible = {}, buttons = {}, expanded = {},
		folder = nil, selected = nil, query = "", sort = SORTS[1], confirm = nil, t = 0, folders = {} }
	local function keep(p) lw.parts[#lw.parts + 1] = p; return p end
	local function label(parent, name, x, y, w, h, align)
		local l = K.text("TextLabel", name, parent)
		l.Position, l.Size = UDim2.new(0, x, 0, y), UDim2.new(1, w, 0, h)
		l.TextXAlignment = align or Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		return l
	end
	local function paint(l, size, color, font)
		W.set(l, "FontFace", th.font(font or "text"))
		W.set(l, "TextSize", th.size(size))
		W.set(l, "TextColor3", color)
	end
	local function status(text, isError) E.bus:emit("status", text, isError == true) end

	-- ---------------------------------------------------------------------------------------- what is there
	lw.run = label(body, "Run", 4, 0, -8, 18)
	lw.search = keep(Search.new(ctx, body, { w = 190, h = 20, placeholder = "search runs..." }))
	lw.search.gui.Position = UDim2.new(0, PAD, 0, 24)
	local names = {}
	for i, s in ipairs(SORTS) do names[i] = s[1] end
	lw.sortDrop = keep(P.dropdown(ctx, body, "", names, { labelW = 0, onChange = function(v)
		for _, s in ipairs(SORTS) do if s[1] == v then lw.sort = s end end
		lw:rebuild()
	end }))
	lw.sortDrop.gui.Position, lw.sortDrop.gui.Size = UDim2.new(0, PAD + 196, 0, 24), UDim2.new(1, -PAD * 2 - 196, 0, 20)
	lw.sortDrop:set(SORTS[1][1])
	lw.folderDrop = keep(P.dropdown(ctx, body, "Folder", function() return lw.folders end, { labelW = 46, onChange = function(v)
		lw:showFolder(v ~= ALL and v or nil)
	end }))
	lw.folderDrop.gui.Position, lw.folderDrop.gui.Size = UDim2.new(0, PAD + 2, 0, 52), UDim2.new(1, -PAD * 2 - 54, 0, 22)
	lw.newFolder = keep(CK.chip(ctx, body, "+", { button = true, onClick = function() lw:makeFolder() end }))
	lw.newFolder.gui.Position, lw.newFolder.gui.Size = UDim2.new(1, -PAD - 48, 0, 52), UDim2.new(0, 22, 0, 22)
	lw.deleteFolder = keep(CK.chip(ctx, body, "×", { button = true, onClick = function() lw:removeFolder() end }))
	lw.deleteFolder.gui.Position, lw.deleteFolder.gui.Size = UDim2.new(1, -PAD - 22, 0, 52), UDim2.new(0, 22, 0, 22)

	local box = K.frame("Runs", body, Color3.new(0, 0, 0))
	box.Position, box.Size = UDim2.new(0, PAD, 0, LIST_Y), UDim2.new(1, -PAD * 2, 1, -LIST_Y - BOTTOM)
	local boxStroke = CK.border(box)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 2
	list.Size = UDim2.new(1, 0, 1, 0)
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.Parent = box
	lw.list = list
	local scrolled = list:GetPropertyChangedSignal("CanvasPosition"):Connect(function() W.bump() end)
	lw.offs[1] = function() scrolled:Disconnect() end
	local lctx = cp:clippedCtx(list, ctx)
	lw.empty = label(list, "Empty", 8, 8, -16, 18)

	-- ---------------------------------------------------------------------------------------- what to do with it
	lw.info = label(body, "Info", 4, 0, -8, 16)
	lw.info.Position = UDim2.new(0, 4, 1, -BOTTOM + 4)
	lw.nameField = keep(P.valueBox(ctx, body, "Name", { labelW = 46, placeholder = "a name for the run" }))
	lw.nameField.gui.Position, lw.nameField.gui.Size = UDim2.new(0, PAD + 2, 1, -BOTTOM + 24), UDim2.new(1, -PAD * 2 - 2, 0, 22)
	for i, b in ipairs({ { "save", "Save" }, { "attempt", "New attempt" }, { "load", "Load" },
		{ "rename", "Rename" }, { "merge", "Merge" }, { "delete", "Delete" } }) do
		local key, col, row = b[1], (i - 1) % 3, math.floor((i - 1) / 3)
		local btn = keep(P.button(ctx, body, b[2], { onClick = function() lw[key](lw) end }))
		btn.gui.Position = UDim2.new(col / 3, PAD, 1, -BOTTOM + 52 + row * 27)
		btn.gui.Size = UDim2.new(1 / 3, -PAD * 2, 0, 22)
		lw.buttons[key] = btn
	end
	lw.moveDrop = keep(P.dropdown(ctx, body, "Move to", function()
		local out = { TOP_LEVEL }
		for i = 2, #lw.folders do out[i] = lw.folders[i] end
		return out
	end, { labelW = 46, onChange = function(v) lw:move(v) end }))
	lw.moveDrop.gui.Position, lw.moveDrop.gui.Size = UDim2.new(0, PAD + 2, 1, -BOTTOM + 106), UDim2.new(1, -PAD * 2 - 2, 0, 22)
	lw.moveDrop:set(MOVE_LABEL)

	-- ---------------------------------------------------------------------------------------- helpers
	local function entryOf(path)
		for _, e in ipairs(lw.entries or {}) do if e.path == path then return e end end
		return nil
	end
	local function selected() return lw.selected and entryOf(lw.selected) or nil end
	local function setConfirm(name, key)
		if not name and not lw.confirm then return end
		lw.confirm = name and { name = name, key = key, left = CONFIRM } or nil
		lw.buttons.save:set(name == "save" and "Overwrite?" or "Save")
		lw.buttons.delete:set(name == "delete" and "Delete?" or "Delete")
	end
	-- true when this question was asked already (the second click); asks it otherwise
	local function sure(name, key)
		local c = lw.confirm
		if c and c.name == name and c.key == key then
			setConfirm(nil)
			return true
		end
		setConfirm(name, key)
		return false
	end
	local function cleanName(why)
		local clean = Files.cleanName(lw.nameField.box.Text)
		if not clean then status(why or "Invalid name", true) end
		return clean
	end

	-- the run in use, and which buttons work (only what changed is written)
	local function updateButtons()
		local busy, n, sel = E.busy ~= nil, E.tl:count(), selected() ~= nil
		local b = lw.buttons
		b.load:setEnabled(sel and not busy)
		b.save:setEnabled(n > 0 and not busy)
		b.attempt:setEnabled(n > 0 and not busy)
		b.merge:setEnabled(sel and not busy)
		b.rename:setEnabled(sel)
		b.delete:setEnabled(sel)
		local text = "No run yet"
		if n > 0 then
			text = "Your run: " .. Util.toTime(E.tl:get("TotalTime", n, 1)) .. ", " .. n .. " frames, "
				.. (busy and E.busy or E.persist:dirty() and "not saved" or "saved")
		end
		W.set(lw.run, "Text", text)
		W.set(lw.run, "TextColor3", (n > 0 and E.persist:dirty()) and th.c.accent or th.c.text2)
	end

	local function showInfo()
		local e, parts = selected(), {}
		if e then
			parts = { sizeText(e.size), "file v" .. tostring(e.version or "?") }
			if e.script then parts[#parts + 1] = "made with " .. tostring(e.script) end
			if (e.kit or 0) > 0 then parts[#parts + 1] = "kit objects" end
			if (e.speedHack or 0) > 0 then parts[#parts + 1] = "speed hack" end
		end
		W.set(lw.info, "Text", table.concat(parts, ", "))
	end

	-- ---------------------------------------------------------------------------------------- the list
	local function paintRow(r)
		local s, on = th.shades or {}, r.entry.path == lw.selected
		W.set(r.gui, "BackgroundTransparency", (on or r.hover) and 0 or 1)
		W.set(r.gui, "BackgroundColor3", s.hover or s.element or Color3.new(0, 0, 0))
		W.set(r.mark, "Visible", on)
		W.set(r.mark, "BackgroundColor3", th.c.accent)
		paint(r.label, 11.5, on and th.c.accent or th.c.text)
		paint(r.sub, 10, th.c.text2)
	end

	function lw.select(path)
		lw.selected = path
		local e = selected()
		if e then lw.nameField:set(e.name) end
		for _, r in ipairs(lw.rows) do paintRow(r) end
		setConfirm(nil)
		showInfo()
		updateButtons()
	end

	local function clearRows()
		for _, r in ipairs(lw.rows) do
			lctx.pointer.remove(r.rect)
			if r.chevron then r.chevron:destroy() end
			r.gui:Destroy()
		end
		lw.rows = {}
	end

	local function buildRows()
		clearRows()
		for i, v in ipairs(lw.visible) do
			local e, indent = v.entry, v.depth * 14
			local gui = K.frame("Row", list, Color3.new(1, 1, 1))
			gui.Position, gui.Size = UDim2.new(0, 0, 0, (i - 1) * ROW_H), UDim2.new(1, -4, 0, ROW_H)
			local mark = K.frame("Mark", gui, Color3.new(1, 1, 1))
			mark.Size = UDim2.new(0, 2, 1, 0)
			local more = v.depth == 0 and #v.group.attempts or 0
			local name = label(gui, "Name", 9 + indent, 3, -14 - indent - (more > 0 and 34 or 0), 15)
			name.Text = (lw.folder == nil and e.folder ~= "" and v.depth == 0) and (e.folder .. "/" .. e.name) or e.name
			local sub = label(gui, "Sub", 9 + indent, 18, -14 - indent, 13)
			local about = { Util.toTime(e.length or 0), (e.frames or "?") .. " frames", dateText(e.saved) }
			sub.Text = table.concat(about, "   ")
			local r = { entry = e, depth = v.depth, gui = gui, mark = mark, label = name, sub = sub }
			r.rect = lctx.pointer.add({ gui = gui,
				onHover = function(on) r.hover = on; paintRow(r) end,
				onRelease = function(_, clicked) if clicked then lw.select(e.path) end end }, -1)
			if more > 0 then
				r.chevron = CK.chip(lctx, gui, (lw.expanded[e.path] and "-" or "+") .. more, { button = true, onClick = function()
					lw.expanded[e.path] = not lw.expanded[e.path] or nil
					lw:rebuild()
				end })
				r.chevron.gui.AnchorPoint, r.chevron.gui.Position = Vector2.new(1, 0), UDim2.new(1, -4, 0, 3)
				r.chevron.gui.Size, r.chevron.gui.ZIndex = UDim2.new(0, 26, 0, 14), 2
			end
			paintRow(r)
			lw.rows[i] = r
		end
		W.set(lw.empty, "Visible", #lw.visible == 0)
		W.set(lw.empty, "Text", lw.query ~= "" and "No run with that name" or "No saved runs here")
		W.set(list, "CanvasSize", UDim2.new(0, 0, 0, #lw.visible * ROW_H))
	end

	-- the list from the runs read last: the folder shown, the search, the order, attempts folded
	function lw:rebuild()
		local lib, shown = E.library, {}
		for _, e in ipairs(self.entries or {}) do
			if self.folder == nil or e.folder == self.folder then shown[#shown + 1] = e end
		end
		local visible = {}
		for _, g in ipairs(lib:groups(lib:sorted(lib:search(shown, self.query), self.sort[2], self.sort[3]))) do
			visible[#visible + 1] = { entry = g.run, depth = 0, group = g }
			if self.expanded[g.run.path] then
				for _, a in ipairs(g.attempts) do visible[#visible + 1] = { entry = a, depth = 1 } end
			end
		end
		self.visible = visible
		if not selected() then self.selected = nil end
		buildRows()
		showInfo()
		updateButtons()
	end

	-- the runs and folders read again
	function lw:refresh()
		self.entries = E.library:list()
		local folders = { ALL }
		for _, f in ipairs(E.library:folders()) do if f ~= "" then folders[#folders + 1] = f end end
		self.folders = folders
		if self.folder and not table.find(folders, self.folder) then self.folder = nil end
		self.folderDrop:set(self.folder or ALL)
		self:rebuild()
	end

	function lw:showFolder(folder)
		self.folder, self.selected = folder, nil
		setConfirm(nil)
		self:refresh()
	end

	-- ---------------------------------------------------------------------------------------- the buttons
	local function result(ok, why)
		if not ok then status(why or "That didn't work", true) end
		updateButtons()
	end
	function lw:save()
		local clean = cleanName()
		if not clean then return setConfirm(nil) end
		local folder, sel = self.folder or "", selected()
		-- (the selected run's name, with All runs shown: saved over it in its own folder)
		if self.folder == nil and sel and lower(sel.name) == lower(clean) then folder = sel.folder end
		-- (any listed run of that name, a V2 .json slot too: Library:save replaces it)
		local existing
		for _, e in ipairs(E.library:list()) do
			if e.folder == folder and lower(e.name) == lower(clean) then existing = e end
		end
		if existing and not sure("save", lower(existing.path)) then return end
		setConfirm(nil)
		result(E.persist:save(existing and existing.name or clean, folder))
	end
	function lw:attempt()
		setConfirm(nil)
		local clean = cleanName()
		if clean then result(E.persist:save(clean, self.folder or "", true)) end
	end
	function lw:load()
		setConfirm(nil)
		result(E.persist:load(self.selected))
	end
	function lw:merge()
		setConfirm(nil)
		if ui.startMerge then ui.startMerge(self.selected) end
	end
	function lw:rename()
		setConfirm(nil)
		local ok, res = E.library:rename(self.selected, self.nameField.box.Text)
		if not ok then return status(res, true) end
		status("Renamed to " .. (res:match("([^/]+)%.[^%.]+$") or res))
		self.selected = res
		self:refresh()
	end
	function lw:delete()
		local e = selected()
		if not sure("delete", e.path) then return end
		local ok, why = E.library:delete(e.path)
		if not ok then return status(why or "Could not delete the file", true) end
		status("Deleted " .. e.name)
		self.selected = nil
		self:refresh()
	end
	function lw:move(folder)
		self.moveDrop:set(MOVE_LABEL)
		setConfirm(nil)
		if not selected() then return status("Pick a run first", true) end
		local ok, res = E.library:move(self.selected, folder == TOP_LEVEL and "" or folder)
		if not ok then return status(res, true) end
		status("Moved to " .. folder)
		self.selected = res
		self:refresh()
	end
	function lw:makeFolder()
		setConfirm(nil)
		local clean = cleanName("Type the folder's name in the Name box first")
		if not clean then return end
		local ok, res = E.library:createFolder(self.folder and (self.folder .. "/" .. clean) or clean)
		if not ok then return status(res, true) end
		status("Folder " .. res .. " made")
		self:refresh()
	end
	function lw:removeFolder()
		setConfirm(nil)
		if not self.folder then return status("Pick a folder first", true) end
		local ok, why = E.library:deleteFolder(self.folder)
		if not ok then return status(why or "Could not delete the folder", true) end
		status("Folder " .. self.folder .. " deleted")
		self:showFolder(nil)
	end
	lw.search.onInput = function(text)
		lw.query = text or ""
		lw:rebuild()
	end

	-- ---------------------------------------------------------------------------------------- lifetime
	-- (while open: the questions run out, the run's line and the buttons follow the run and E.busy)
	function lw:step(dt)
		local c = self.confirm
		if c then
			c.left = c.left - dt
			if c.left <= 0 then setConfirm(nil) end
		end
		self.t = self.t + dt
		if self.t < EVERY and (E.busy ~= nil) == self.wasBusy then return end
		self.t, self.wasBusy = 0, E.busy ~= nil
		updateButtons()
	end
	function lw:setOpen(on)
		if on == self.open then return end
		self.open = on
		if on then
			self.off = E.pipe:add("PreRender", 240, "ui.library", function(dt) self:step(dt or 0) end, "ui")
			self:refresh()
		else
			self.off()
			self.off = nil
			setConfirm(nil)
		end
	end
	local function restyle()
		local s = th.shades or {}
		if s.deep then W.set(box, "BackgroundColor3", s.deep) end
		CK.paintBorder(box, boxStroke, th)
		W.set(list, "ScrollBarImageColor3", th.c.accent)
		paint(lw.run, 11, th.c.text2, "bold")
		paint(lw.info, 10, th.c.text2)
		paint(lw.empty, 11, th.c.text2)
		for _, r in ipairs(lw.rows) do paintRow(r) end
		updateButtons()
	end
	restyle()
	lw.offs[#lw.offs + 1] = th:changed(restyle)
	lw.offs[#lw.offs + 1] = E.bus:on("persist", function(ev)
		if lw.open and ev and (ev.op == "save" or ev.op == "load") then lw:refresh() end
	end)
	function lw:destroy()
		self:setOpen(false)
		for _, off in ipairs(self.offs) do pcall(off) end
		clearRows()
		for _, p in ipairs(self.parts) do pcall(function() p:destroy() end) end
		self.offs, self.parts = {}, {}
	end
	return lw
end

return TLibrary
