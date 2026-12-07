-- ================================================================================================
--  NOHBOARD  (TASpectrum plugin): NohBoard inside Roblox, PC only. With Show NohBoard on, the chosen layout
--  (NohBoard Layout, "group/layout") and style (NohBoard Style) are drawn in a ScreenGui of their own, inside a
--  holder frame placed by NohBoard X / Y (% of the screen; the same share of the keyboard lines up there, so 0 /
--  100 = flush in the bottom-left corner) and sized by NohBoard Size (% of the layout; 0 = fits the corner: at
--  most WIDTH_SHARE of the screen wide, HEIGHT_SHARE high, never above 100 %). With Move NohBoard on, the holder
--  counts as TASpectrum's own window (clicks on it aren't recorded): dragging it moves it, dragging its
--  bottom-right corner (CORNER px) resizes it from its top-left corner; the result is saved in those settings.
--  NohBoard Background / Key Transparency and, with NohBoard Own Colours on, its five colours repaint the keyboard
--  (look(): no rebuild). A NohBoard zip put in TASpectrum/NohBoard is unpacked first (ui/nohboard/files).
--   * Live (Idle, recording): the keys held, as Inputs records them; while the player types (chat, a text box,
--     the Roblox menu: Inputs records nothing then) or with NohBoard Show All Keys on, every key and mouse button
--     really held (its own InputBegan / InputEnded, TASpectrum's control keys too); the wheel for WHEEL_TIME s
--     after a notch; the mouse speed from the mouse's movement (its delta while the camera has it locked),
--     averaged over NohBoard Mouse Smoothing ms.
--   * Testing, or paused in Create with the frame shown (the frame the NohBoard cursor shows, frame.lua): that
--     frame's keys (Inputs:heldAt, kept between frames: one frame's events per frame while playing), its
--     wheel notches (WHEEL_FRAMES frames back) and the speed between its mouse position and the one before.
--  A layout that can't be read draws nothing and reports why once. Nothing is built on a phone.
-- ================================================================================================
local Env = import("platform/env")
local NbFiles = import("ui/nohboard/files")
local Png = import("ui/nohboard/png")
local Overlay = import("ui/nohboard/overlay")
local Touch = import("ui/touch")
local Inputs = import("world/inputs")
local Settings = import("engine/settings")
-- (Caps Lock's recorded id)
local CAPS_ID = Inputs.idOf({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.CapsLock })

local NohBoard = { name = "nohboard", order = 61 }
NohBoard.__index = NohBoard

local DISPLAY_ORDER = 2147482900
local WIDTH_SHARE, HEIGHT_SHARE = 0.45, 0.35
local CORNER = 14
local LOOK_KEYS = { "nohboardFont", "nohboardBackgroundTransparency", "nohboardKeyTransparency", "nohboardOwnColors",
	"nohboardBackgroundColor", "nohboardKeyColor", "nohboardPressedColor", "nohboardTextColor", "nohboardPressedTextColor" }
local MIN_SIZE, MAX_SIZE = 10, 400
local WHEEL_TIME = 0.12
local WHEEL_FRAMES = 6
local SCROLL_BASE = Inputs.SCROLL_BASE
local SCROLL_LIMIT = SCROLL_BASE - 5000

function NohBoard.new(E)
	local self = setmetatable({ E = E, files = NbFiles.new(E.files), uis = Env.svc("UserInputService"),
		http = Env.svc("HttpService"), overlay = nil, sg = nil, dirty = false, said = nil, wheel = nil, wheelAt = -1,
		cache = nil, lastMouse = nil, assets = {}, holder = nil, model = nil, placeDirty = false, moveDirty = false,
		lookDirty = false, drag = nil, keying = {}, keyingN = 0, unkeyable = {}, live = Overlay.sampler(), sp = nil,
		capsOn = false, cp = nil, raw = {},
		wedgeAsset = nil }, NohBoard)
	self.phone = Touch.wanted(self.uis)
	if self.phone then return self end
	-- (rebuilt on the next frame after one of its settings changes)
	self.dirty = true
	E.nohboardOn = true
	for _, key in ipairs({ "showNohBoard", "nohboardLayout", "nohboardStyle", "nohboardRemoveGreen" }) do
		E.life:own(E.settings:changed(key, function() self.dirty = true; E.nohboardOn = true end))
	end
	-- (a new layout picks its style as NohBoard does)
	E.life:own(E.settings:changed("nohboardLayout", function() self:styleForLayout() end))
	-- (moving / resizing only places the holder again: no rebuild)
	for _, key in ipairs({ "nohboardX", "nohboardY", "nohboardSize" }) do
		E.life:own(E.settings:changed(key, function() if not self.drag then self.placeDirty = true; E.nohboardOn = true end end))
	end
	E.life:own(E.settings:changed("nohboardMove", function() self.moveDirty = true; E.nohboardOn = true end))
	for _, key in ipairs(LOOK_KEYS) do
		E.life:own(E.settings:changed(key, function() self.lookDirty = true; E.nohboardOn = true end))
	end
	E.life:connect(self.uis.InputBegan, function(inp)
		-- (live Caps Lock: every press switches it; Roblox can't tell whether it was on before TASpectrum started)
		if inp.KeyCode == Enum.KeyCode.CapsLock then self.capsOn = not self.capsOn end
		-- (every key really held: shown while typing or with Show All Keys)
		local id = Inputs.idOf(inp)
		if id then self.raw[id] = true end
		self:dragBegin(inp)
	end)
	E.life:connect(self.uis.InputEnded, function(inp)
		local id = Inputs.idOf(inp)
		if id then self.raw[id] = nil end
		if self.drag and inp.UserInputType == Enum.UserInputType.MouseButton1 then self:dragEnd() end
	end)
	pcall(function()
		E.life:connect(self.uis.WindowFocusReleased, function() self.raw = {} end)
	end)
	E.life:connect(self.uis.InputChanged, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseWheel then
			self.wheel = { y = inp.Position.Z > 0 and 1 or -1 }
			self.wheelAt = os.clock()
		end
	end)
	E.life:own(function()
		self.gone = true -- (a download still running writes nothing)
		self:clear()
		self:own(false)
		if self.sg then self.sg:Destroy(); self.sg = nil end
	end)
	return self
end

function NohBoard:ensureGui()
	if self.sg and self.sg.Parent then return true end
	local sg = Instance.new("ScreenGui")
	sg.Name = "TASpectrumNohBoard"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	pcall(function() sg.AutoLocalize = false end)
	pcall(function() sg.DisplayOrder = DISPLAY_ORDER end)
	local parent = Env.svc("CoreGui")
	if not (parent and pcall(function() sg.Parent = parent end)) then
		local hui = Env.gethui and Env.gethui()
		if not (hui and pcall(function() sg.Parent = hui end)) then
			sg:Destroy()
			return false
		end
	end
	self.sg = sg
	return true
end

function NohBoard:clear()
	if self.overlay then self.overlay:destroy() end
	self.overlay = nil
	self.model = nil
	self.uiScale = nil
	self.cache = nil
	self.drag = nil
	if self.holder then self.holder.Visible = false end
end

-- the frame the keyboard sits in (kept between rebuilds)
function NohBoard:ensureHolder()
	local h = self.holder
	if h and h.Parent == self.sg then return h end
	h = Instance.new("Frame")
	h.Name = "NohBoardHolder"
	h.BackgroundTransparency = 1
	h.BorderSizePixel = 0
	local st = Instance.new("UIStroke")
	st.Name = "MoveOutline"
	st.Color = Color3.fromRGB(255, 255, 255)
	st.Thickness = 1
	st.Transparency = 0.3
	st.Enabled = false
	st.Parent = h
	local grip = Instance.new("Frame")
	grip.Name = "ResizeGrip"
	grip.AnchorPoint = Vector2.new(1, 1)
	grip.Position = UDim2.fromScale(1, 1)
	grip.Size = UDim2.fromOffset(CORNER - 4, CORNER - 4)
	grip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	grip.BackgroundTransparency = 0.3
	grip.BorderSizePixel = 0
	grip.ZIndex = 50
	grip.Visible = false
	grip.Parent = h
	h.Parent = self.sg
	self.holder = h
	return h
end

-- the screen's size in pixels
local function screen(sg)
	local a = sg and sg.AbsoluteSize
	if a and a.X > 0 and a.Y > 0 then return a end
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1920, 1080)
end

-- the layout's scale: NohBoard Size %, or the fit for the corner when it is 0
function NohBoard:scale()
	local m, size = self.model, tonumber(self.E.settings:get("nohboardSize")) or 0
	if size > 0 then return math.clamp(size, MIN_SIZE, MAX_SIZE) / 100 end
	local vp = screen(self.sg)
	return math.min(1, vp.X * WIDTH_SHARE / math.max(1, m.w), vp.Y * HEIGHT_SHARE / math.max(1, m.h))
end

-- puts the holder where NohBoard X / Y / Size say
function NohBoard:place()
	local h, m = self.holder, self.model
	if not (h and m) then return end
	local s = self.E.settings
	local k = self:scale()
	local ax = math.clamp((tonumber(s:get("nohboardX")) or 0) / 100, 0, 1)
	local ay = math.clamp((tonumber(s:get("nohboardY")) or 100) / 100, 0, 1)
	h.AnchorPoint = Vector2.new(ax, ay)
	h.Position = UDim2.fromScale(ax, ay)
	h.Size = UDim2.fromOffset(m.w * k, m.h * k)
	if self.uiScale then self.uiScale.Scale = k end
end

-- Move NohBoard on: the holder is TASpectrum's own window (outline + resize grip shown)
function NohBoard:own(on)
	local list = self.E.inputs and self.E.inputs.ownWindows
	local h = self.holder
	if list and h then
		for i = #list, 1, -1 do if list[i] == h then table.remove(list, i) end end
		if on then list[#list + 1] = h end
	end
	if h then
		local st, grip = h:FindFirstChild("MoveOutline"), h:FindFirstChild("ResizeGrip")
		if st then st.Enabled = on end
		if grip then grip.Visible = on end
	end
	if not on then self.drag = nil end
end

-- the holder's box in screen pixels (GetMouseLocation space)
function NohBoard:box()
	local h = self.holder
	local p = h.AbsolutePosition - self.sg.AbsolutePosition
	return p.X, p.Y, h.AbsoluteSize.X, h.AbsoluteSize.Y
end

function NohBoard:dragBegin(inp)
	if inp.UserInputType ~= Enum.UserInputType.MouseButton1 or self.phone then return end
	if not (self.overlay and self.holder and self.holder.Visible and self.E.settings:on("nohboardMove")) then return end
	local okM, m = pcall(self.uis.GetMouseLocation, self.uis)
	if not okM then return end
	local x, y, w, h = self:box()
	if m.X < x or m.X > x + w or m.Y < y or m.Y > y + h then return end
	local corner = m.X >= x + w - CORNER and m.Y >= y + h - CORNER
	self.drag = { resize = corner, mx = m.X, my = m.Y, x = x, y = y, w = w, h = h, k = self:scale() }
	self.E.nohboardOn = true
end

-- the drag's result: top-left corner and scale
function NohBoard:dragged()
	local d = self.drag
	local okM, m = pcall(self.uis.GetMouseLocation, self.uis)
	if not okM then return d.x, d.y, d.k end
	local dx, dy = m.X - d.mx, m.Y - d.my
	if not d.resize then return d.x + dx, d.y + dy, d.k end
	local mo = self.model
	local k = math.max((d.w + dx) / math.max(1, mo.w), (d.h + dy) / math.max(1, mo.h))
	return d.x, d.y, math.clamp(k, MIN_SIZE / 100, MAX_SIZE / 100)
end

-- writes the drag into the holder (save: into the settings, then places from them)
function NohBoard:applyDrag(save)
	local d = self.drag
	local x, y, k = self:dragged()
	local vp, mo = screen(self.sg), self.model
	local w, h = mo.w * k, mo.h * k
	local function share(left, room) if room <= 0 then return 0 end return math.clamp(left / room, 0, 1) * 100 end
	local px, py = share(x, vp.X - w), share(y, vp.Y - h)
	if save then
		local s = self.E.settings
		s:set("nohboardX", math.floor(px * 100 + 0.5) / 100)
		s:set("nohboardY", math.floor(py * 100 + 0.5) / 100)
		if d.resize then s:set("nohboardSize", math.floor(k * 10000 + 0.5) / 100) end
		self.drag = nil
		self:place()
		return
	end
	local hd = self.holder
	hd.AnchorPoint = Vector2.new(px / 100, py / 100)
	hd.Position = UDim2.fromScale(px / 100, py / 100)
	hd.Size = UDim2.fromOffset(w, h)
	if self.uiScale then self.uiScale.Scale = k end
end

function NohBoard:dragEnd()
	if self.drag and self.model then self:applyDrag(true) end
	self.drag = nil
end

function NohBoard:say(why)
	if why and why ~= self.said then self.E.errs:report("nohboard", why) end
	self.said = why
end

-- no keyboards in TASpectrum/NohBoard: NohBoard's release is downloaded in a thread of its own (NbFiles.download),
-- once a session; with no layout chosen yet NbFiles.DEFAULT_LAYOUT is picked, then the keyboard is rebuilt
function NohBoard:fetch()
	if self.phone or self.fetched then return end
	self.fetched = true
	local E = self.E
	if E.bus then E.bus:emit("status", "Downloading NohBoard's keyboards (1.2 MB, only once)...") end
	self:say("NohBoard: downloading its keyboards...")
	task.spawn(function()
		local ok, why = self.files:download(Env.httpGet, function() return not self.gone end)
		if self.gone then return end
		if not ok then
			local text = "NohBoard: " .. tostring(why) .. ". Put NohBoard's zip in " .. NbFiles.ROOT .. " by hand"
			if E.bus then E.bus:emit("status", text, true) end
			return self:say(text)
		end
		local list = self.files:layouts()
		local s = E.settings
		local cur = tostring(s:get("nohboardLayout") or "")
		if (cur == "" or cur == "0") and table.find(list, NbFiles.DEFAULT_LAYOUT) then s:set("nohboardLayout", NbFiles.DEFAULT_LAYOUT) end
		if E.bus then E.bus:emit("status", "NohBoard downloaded: " .. #list .. " keyboards") end
		self.dirty = true
		E.nohboardOn = true
	end)
end

-- the values a picked row offers (NohBoard Layout / Style), for the settings lists: the layouts found (a zip
-- in TASpectrum/NohBoard is unpacked first), or the current layout's styles in NohBoard's order (NohBoard's
-- default, "", only when there are none)
function NohBoard:options(key)
	if self.phone then return {} end
	if key == "nohboardLayout" then
		local r = self.files:importZips()
		local list = self.files:layouts()
		if #list == 0 then
			-- (unpacked before but the keyboards folder is gone: unpack the zips again)
			r = self.files:importZips(true)
			list = self.files:layouts()
		end
		if #list == 0 then
			if not self.fetched then
				self:fetch()
			elseif self.E.bus then
				self.E.bus:emit("status", r.error or "No NohBoard keyboards yet: put NohBoard's zip in TASpectrum/NohBoard", true)
			end
		end
		return list
	elseif key == "nohboardStyle" then
		local list = self.files:styles(tostring(self.E.settings:get("nohboardLayout") or ""))
		if #list == 0 then list = { "" } end
		return list
	end
	return {}
end

-- after a new layout: the style NohBoard's Load Keyboard window would pick, the first in the new list with the
-- old style's name (global or not, as NohBoard matches names only), else the list's first
function NohBoard:styleForLayout()
	local s = self.E.settings
	local layout = tostring(s:get("nohboardLayout") or "")
	if layout == "" or layout == "0" then return end
	local list = self:options("nohboardStyle")
	local cur = tostring(s:get("nohboardStyle") or "")
	local name = cur:gsub("^global/", "")
	local pick = list[1] or ""
	if name ~= "" then
		for _, v in ipairs(list) do
			if (v:gsub("^global/", "")) == name then pick = v break end
		end
	end
	if pick ~= cur then s:set("nohboardStyle", pick) end
end

-- how a picked value is shown
function NohBoard:label(key, v)
	v = tostring(v or "")
	if key == "nohboardStyle" and v:sub(1, 7) == "global/" then return "global: " .. v:sub(8) end -- (NohBoard's own name for it)
	if v ~= "" then return v end
	return key == "nohboardStyle" and "NohBoard's default" or "None"
end

-- Real's getcustomasset refuses long paths ("Failed to create destination directory": it copies the file under
-- Roblox's content folder, live on dzr's PC at most 51 characters), and NohBoard's pictures sit deep
-- (TASpectrum/NohBoard/keyboards/joao7yt/images/keyb.png = 53): such a picture is copied to TASpectrum/nb/<8 hex>
-- (named by its path) and the copy is loaded
local SHORT = "TASpectrum/nb"
local function shortName(path, ext)
	local h = 5381
	for i = 1, #path do h = bit32.band(h * 33 + path:byte(i), 0xFFFFFFFF) end
	return SHORT .. "/" .. string.format("%08x", h) .. (ext or path:match("(%.[%w]+)$") or "")
end

-- Remove Green Screen: a PNG picture is keyed (ui/nohboard/png) in a thread of its own into TASpectrum/nb/<8 hex>.png
-- (named by its path, size and KEY_VERSION, so a changed file gets a new copy); the key shows its colour until the
-- copy is written, then the keyboard is rebuilt with it. A picture png can't read is used as it is.
local KEY_VERSION = "green1"
function NohBoard:keyed(path)
	local files = self.E.files
	local data = files:read(path)
	if type(data) ~= "string" or data:sub(1, 8) ~= Png.SIG then return nil, false end
	local out = shortName(path .. "#" .. KEY_VERSION .. "#" .. #data, ".png")
	if self.unkeyable[out] then return nil, false end
	if files:exists(out) then return out, false end
	if not self.keying[out] then
		self.keying[out] = true
		self.keyingN = self.keyingN + 1
		task.spawn(function()
			local ok, made = pcall(function()
				local p = Png.decode(data)
				if not p then return false end
				local png = Png.encode(p.width, p.height, Png.keyGreen(p.rgba))
				return (files:isFolder(SHORT) or files:makeFolder(SHORT)) and files:write(out, png) and true or false
			end)
			if not (ok and made) then self.unkeyable[out] = true end
			self.keying[out] = nil
			self.keyingN = self.keyingN - 1
			if self.keyingN == 0 then
				self.dirty = true
				self.E.nohboardOn = true
			end
		end)
	end
	return nil, true
end

-- a style's picture as an asset (getcustomasset), remembered
function NohBoard:image(layout, file, style)
	local green = self.E.settings:on("nohboardRemoveGreen")
	local key = layout .. "|" .. tostring(style) .. "|" .. file .. (green and "|g" or "")
	local a = self.assets[key]
	if a == nil then
		a = false
		local path = self.files:imagePath(layout, file, style)
		if path and Env.getcustomasset and self.E.files:exists(path) then
			if green then
				local copy, waiting = self:keyed(path)
				if waiting then return nil end -- (not remembered: asked again on the rebuild after the copy)
				if copy then
					local ok, res = pcall(Env.getcustomasset, copy)
					a = ok and type(res) == "string" and res or false
					self.assets[key] = a
					return a or nil
				end
			end
			local ok, res = pcall(Env.getcustomasset, path)
			if not (ok and type(res) == "string") then
				local files, data = self.E.files, self.E.files:read(path)
				local short = shortName(path)
				if data and (files:isFolder(SHORT) or files:makeFolder(SHORT)) and files:write(short, data) then
					ok, res = pcall(Env.getcustomasset, short)
				end
			end
			if ok and type(res) == "string" then a = res end
		end
		self.assets[key] = a
	end
	return a or nil
end

-- the speed pointer's wedge picture (ui/nohboard/png), written once to TASpectrum/nb (not compressed: made at once);
-- nil where pictures can't be loaded (the overlay draws a plain bar then)
local WEDGE = SHORT .. "/wedge1.png"
function NohBoard:wedge()
	if self.wedgeAsset == nil then
		self.wedgeAsset = false
		local files = self.E.files
		if Env.getcustomasset then
			if not files:exists(WEDGE) and (files:isFolder(SHORT) or files:makeFolder(SHORT)) then
				files:write(WEDGE, Png.encodeStored(Png.wedge(64)))
			end
			if files:exists(WEDGE) then
				local ok, res = pcall(Env.getcustomasset, WEDGE)
				if ok and type(res) == "string" then self.wedgeAsset = res end
			end
		end
	end
	return self.wedgeAsset or nil
end

-- the mouse speed at frame f of a TAS (px / s), smoothed as NohBoard does: the next frame adds one frame's move; any
-- other frame starts again from the frames covering the last (SAMPLES + 1) samples before it.
-- NohBoard reads where Windows' cursor is. With the mouse locked (shift lock, first person, right click held) Roblox
-- puts the cursor back after every mouse event, so NohBoard sees it one event's move away from where it is held
-- (measured live: 1 - 2 % of a free mouse's speed): the cursor it sees = the held position + the frame's move / the
-- mouse's events in the frame (REPORTS a second). The frame's move is the recorded camera turn in pixels (Roblox:
-- 0.002 pi rad a pixel sideways, 0.0015 pi up / down, x the mouse sensitivity; as the cursor's hidden mouse in Test)
local REPORTS = 1000
local function seenOffset(dx, dy, dt)
	local n = math.max(1, (dt or 0) * REPORTS)
	return dx / n, dy / n
end
-- the smoothing NohBoard Mouse Smoothing asks for (s)
function NohBoard:window()
	return math.clamp((tonumber(self.E.settings:get("nohboardMouseSmoothing")) or Overlay.WINDOW * 1000) / 1000, 0, 1)
end
local ID_M2 = 97 -- (the right mouse button's id, world/inputs)
local FIRST_PERSON = 0.55
local function rmbAfter(rmb, tl, i)
	local list = tl:getList("Input", i)
	if list then
		for _, v in ipairs(list) do
			if v == ID_M2 then rmb = true elseif v == -ID_M2 then rmb = false end
		end
	end
	return rmb
end
-- whether the right mouse button was held when frame i starts (its last press / release before i)
local function rmbBefore(tl, i)
	for k = i - 1, math.max(1, i - 20000), -1 do
		local list = tl:getList("Input", k)
		if list then
			for j = #list, 1, -1 do
				local v = list[j]
				if v == ID_M2 then return true elseif v == -ID_M2 then return false end
			end
		end
	end
	return false
end
local function camAngles(tl, i)
	local s, p, c = tl:get("CamCframe", i, 6), tl:get("CamCframe", i, 9), tl:get("CamCframe", i, 12)
	if not (s and p and c) then return nil end
	return math.atan2(s, c), math.asin(math.clamp(-p, -1, 1))
end
-- where NohBoard sees the cursor at frame i (and the frame's time)
local function frameSeen(tl, i, sens, rmb)
	local dt = tl:get("FrameTime", i, 1)
	local x, y = tl:getN("Mouse", i)
	x, y = x or 0, y or 0
	if i >= 2 and dt and dt > 0
		and (rmb or tl:get("ShiftLock", i, 1) == 1 or (tl:get("Zoom", i, 1) or FIRST_PERSON + 1) <= FIRST_PERSON) then
		local y1, p1 = camAngles(tl, i)
		local y0, p0 = camAngles(tl, i - 1)
		if y1 and y0 then
			local dy = y1 - y0
			if dy > math.pi then dy = dy - 2 * math.pi elseif dy < -math.pi then dy = dy + 2 * math.pi end
			local ox, oy = seenOffset(-dy / (0.002 * math.pi * sens), -(p1 - p0) / (0.0015 * math.pi * sens), dt)
			x, y = x + ox, y + oy
		end
	end
	return x, y, dt
end
function NohBoard:speedAt(tl, f)
	local c = self.sp
	local sens = 1
	pcall(function() sens = self.E.cursor:sensitivity() end)
	local win = self:window()
	if c and c.tl == tl and c.version == tl.version and c.win == win then
		if c.f == f then return c.vx, c.vy end
		if f == c.f + 1 then
			c.rmb = rmbAfter(c.rmb, tl, f)
			local x, y, dt = frameSeen(tl, f, sens, c.rmb)
			c.sm:add(x - c.x, y - c.y, dt)
			c.f, c.x, c.y = f, x, y
			c.vx, c.vy = c.sm:value()
			return c.vx, c.vy
		end
	end
	c = c or { sm = Overlay.sampler(win) }
	c.tl, c.version, c.f, c.win = tl, tl.version, f, win
	c.sm:setWindow(win)
	c.sm:reset()
	local first, t = f, 0
	while first > 1 and t < win + 0.05 and f - first < 5000 do
		t = t + (tl:get("FrameTime", first, 1) or 0)
		first = first - 1
	end
	-- (the right button before `first` = its state through frame first - 1)
	local rmb = rmbBefore(tl, first)
	local px, py
	if first > 1 then px, py = frameSeen(tl, first - 1, sens, rmb) end
	for i = first, f do
		rmb = rmbAfter(rmb, tl, i)
		local x, y, dt = frameSeen(tl, i, sens, rmb)
		if px then c.sm:add(x - px, y - py, dt) else c.sm:add(0, 0, dt) end
		px, py = x, y
	end
	c.rmb, c.x, c.y = rmb, px, py
	c.vx, c.vy = c.sm:value()
	self.sp = c
	return c.vx, c.vy
end

-- live: where NohBoard sees the cursor this frame, its move since the last frame fed to the smoothing
function NohBoard:liveMove(now)
	local uis = self.uis
	local p = uis:GetMouseLocation()
	local x, y = p.X, p.Y
	local lm = self.lastMouse
	if lm and uis.MouseBehavior ~= Enum.MouseBehavior.Default then
		local d = uis:GetMouseDelta()
		local ox, oy = seenOffset(d.X, d.Y, now - lm.t)
		x, y = x + ox, y + oy
	end
	self.live:setWindow(self:window())
	if lm then self.live:add(x - lm.x, y - lm.y, now - lm.t) end
	self.lastMouse = { t = now, x = x, y = y }
end

-- a colour setting ("#RRGGBB") as a Color3 (black if it can't be read)
local function color(v)
	local ok, c = pcall(function() return Color3.fromHex(tostring(v):sub(2)) end)
	return ok and c or Color3.new(0, 0, 0)
end

-- the look the settings ask for (overlay opts.look)
function NohBoard:look()
	local s = self.E.settings
	local function pct(key) return math.clamp((tonumber(s:get(key)) or 0) / 100, 0, 1) end
	local look = { bgT = pct("nohboardBackgroundTransparency"), keyT = pct("nohboardKeyTransparency"),
		removeGreen = s:on("nohboardRemoveGreen") }
	local f = s:get("nohboardFont")
	if f ~= "Layout" and table.find(Settings.FONTS, f) then look.font = f end
	if s:on("nohboardOwnColors") then
		look.colors = { bg = color(s:get("nohboardBackgroundColor")), key = color(s:get("nohboardKeyColor")),
			pressed = color(s:get("nohboardPressedColor")), text = color(s:get("nohboardTextColor")),
			pressedText = color(s:get("nohboardPressedTextColor")) }
	end
	return look
end

-- (re)builds the overlay for the current settings
function NohBoard:rebuild()
	local s = self.E.settings
	local layout, style = tostring(s:get("nohboardLayout") or ""), tostring(s:get("nohboardStyle") or "")
	if layout == "0" then layout = "" end
	if style == "0" then style = "" end
	self:clear()
	if not s:on("showNohBoard") then
		if self.sg then self.sg.Enabled = false end
		return
	end
	if not self:ensureGui() then return self:say("NohBoard: no place for its window") end
	self.sg.Enabled = true
	local holder = self:ensureHolder()
	local imp = self.files:importZips()
	if imp.error then self:say("NohBoard: " .. imp.error) end
	local list = self.files:layouts()
	if #list == 0 and not self.fetched then
		-- (unpacked before but the keyboards folder is gone: the zips again, else NohBoard's download)
		self.files:importZips(true)
		list = self.files:layouts()
		if #list == 0 then return self:fetch() end
	end
	if layout == "" then
		return self:say(#list > 0 and ("NohBoard: choose a layout, e.g. " .. list[1]) or "NohBoard: put NohBoard's zip in TASpectrum/NohBoard")
	end
	local model, why = self.files:load(layout, style, self.http)
	if not model then return self:say("NohBoard: " .. tostring(why)) end
	if why then self:say("NohBoard: " .. why) end
	self.overlay = Overlay.new(holder, model, { image = function(file) return self:image(layout, file, style) end,
		look = self:look(), wedge = self:wedge() })
	self.model = model
	local root = self.overlay.root
	root.AnchorPoint = Vector2.new(0, 0)
	root.Position = UDim2.fromOffset(0, 0)
	local sc = Instance.new("UIScale")
	sc.Parent = root
	self.uiScale = sc
	holder.Visible = true
	self:place()
	self:own(s:on("nohboardMove"))
	if not why then self.said = nil end
end

-- the keys held at frame f (one frame's events added when f follows the frame before)
function NohBoard:heldAt(tl, f)
	local c = self.cache
	if c and c.tl == tl and c.version == tl.version then
		if c.f == f then return c.set end
		if f == c.f + 1 then
			local ev = tl:getList("Input", f)
			if ev then
				for i = 1, #ev do
					local e = ev[i]
					if e < SCROLL_LIMIT then
						if e > 0 then c.set[e] = true else c.set[-e] = nil end
					end
				end
			end
			c.f = f
			return c.set
		end
	end
	c = { tl = tl, version = tl.version, f = f, set = self.E.inputs:heldAt(tl, f) }
	self.cache = c
	return c.set
end

-- whether Caps Lock is on at frame f: an odd number of Caps Lock presses in frames 1 .. f (the next frame adds its own)
function NohBoard:capsAt(tl, f)
	if not CAPS_ID then return false end
	local c = self.cp
	local function presses(i)
		local ev = tl:getList("Input", i)
		local n = 0
		if ev then for k = 1, #ev do if ev[k] == CAPS_ID then n = n + 1 end end end
		return n
	end
	if c and c.tl == tl and c.version == tl.version then
		if c.f == f then return c.on end
		if f == c.f + 1 then
			if presses(f) % 2 == 1 then c.on = not c.on end
			c.f = f
			return c.on
		end
	end
	local n = 0
	for i = 1, f do n = n + presses(i) end
	c = { tl = tl, version = tl.version, f = f, on = n % 2 == 1 }
	self.cp = c
	return c.on
end

local function frameWheel(tl, f)
	for i = f, math.max(1, f - WHEEL_FRAMES + 1), -1 do
		local ev = tl:getList("Input", i)
		if ev then
			for k = #ev, 1, -1 do
				local e = ev[k]
				if e >= SCROLL_LIMIT then return { y = (e - SCROLL_BASE) > 0 and 1 or -1 } end
			end
		end
	end
	return nil
end

-- every frame from the engine's LateRender while E.nohboardOn (shown, or a setting changed): f = the frame
-- shown (Test / paused), or nil (live)
function NohBoard:update(tl, f)
	if self.phone then return end
	self.shown = f
	if self.dirty then
		self.dirty = false
		self:rebuild()
		self.E.nohboardOn = self.overlay ~= nil -- (off: the engine stops calling until a setting changes)
		self.placeDirty, self.moveDirty, self.lookDirty = false, false, false
	end
	local o = self.overlay
	if not o then return end
	if self.placeDirty then self.placeDirty = false; self:place() end
	if self.moveDirty then self.moveDirty = false; self:own(self.E.settings:on("nohboardMove")) end
	if self.lookDirty then self.lookDirty = false; o:setLook(self:look()) end
	if self.drag then self:applyDrag(false) end
	local held, wheel, vx, vy, caps
	if f then
		held = self:heldAt(tl, f)
		caps = self:capsAt(tl, f)
		wheel = frameWheel(tl, f)
		vx, vy = self:speedAt(tl, f)
		self.lastMouse = nil
		self.live:reset()
	else
		self.cache = nil
		local E = self.E
		if E.settings:on("nohboardAllKeys") or (E.typing and E.typing:active(nil)) then held = self.raw
		else held = E.inputs.held end
		caps = self.capsOn
		wheel = (os.clock() - self.wheelAt <= WHEEL_TIME) and self.wheel or nil
		self:liveMove(os.clock())
		vx, vy = self.live:value()
		self.sp = nil
	end
	o:update(held or {}, wheel, vx or 0, vy or 0, caps)
end

return NohBoard
