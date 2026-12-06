-- ================================================================================================
--  NOHBOARD  (TASpectrum plugin): NohBoard inside Roblox, PC only. With Show NohBoard on, the chosen layout
--  (NohBoard Layout, "group/layout") and style (NohBoard Style) are drawn in a ScreenGui of their own, in the
--  bottom-left corner, made smaller when the layout is wider than WIDTH_SHARE of the screen. A NohBoard zip
--  put in TASpectrum/NohBoard is unpacked first (ui/nohboard/files).
--   * Live (Idle, recording): the keys held, as Inputs records them; the wheel for WHEEL_TIME s after a notch;
--     the mouse speed from the mouse's movement (its delta while the camera has it locked).
--   * Testing, or paused in Create with the frame shown (the frame the NohBoard cursor shows, frame.lua): that
--     frame's keys (Inputs:heldAt, kept between frames: one frame's events per frame while playing), its
--     wheel notches (WHEEL_FRAMES frames back) and the speed between its mouse position and the one before.
--  A layout that can't be read draws nothing and reports why once. Nothing is built on a phone.
-- ================================================================================================
local Env = import("platform/env")
local NbFiles = import("ui/nohboard/files")
local Overlay = import("ui/nohboard/overlay")
local Touch = import("ui/touch")
local Inputs = import("world/inputs")

local NohBoard = { name = "nohboard", order = 61 }
NohBoard.__index = NohBoard

local DISPLAY_ORDER = 2147482900
local WIDTH_SHARE, HEIGHT_SHARE = 0.45, 0.35
local MARGIN = 8
local WHEEL_TIME = 0.12
local WHEEL_FRAMES = 6
local SCROLL_BASE = Inputs.SCROLL_BASE
local SCROLL_LIMIT = SCROLL_BASE - 5000

function NohBoard.new(E)
	local self = setmetatable({ E = E, files = NbFiles.new(E.files), uis = Env.svc("UserInputService"),
		http = Env.svc("HttpService"), overlay = nil, sg = nil, dirty = false, said = nil, wheel = nil, wheelAt = -1,
		cache = nil, lastMouse = nil, assets = {} }, NohBoard)
	self.phone = Touch.wanted(self.uis)
	if self.phone then return self end
	-- (rebuilt on the next frame after one of its settings changes)
	self.dirty = true
	E.nohboardOn = true
	for _, key in ipairs({ "showNohBoard", "nohboardLayout", "nohboardStyle" }) do
		E.life:own(E.settings:changed(key, function() self.dirty = true; E.nohboardOn = true end))
	end
	E.life:connect(self.uis.InputChanged, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseWheel then
			self.wheel = { y = inp.Position.Z > 0 and 1 or -1 }
			self.wheelAt = os.clock()
		end
	end)
	E.life:own(function() self:clear(); if self.sg then self.sg:Destroy(); self.sg = nil end end)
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
	self.cache = nil
end

function NohBoard:say(why)
	if why and why ~= self.said then self.E.errs:report("nohboard", why) end
	self.said = why
end

-- a style's picture as an asset (getcustomasset), remembered
function NohBoard:image(layout, file)
	local key = layout .. "|" .. file
	local a = self.assets[key]
	if a == nil then
		a = false
		local path = self.files:imagePath(layout, file)
		if path and Env.getcustomasset and self.E.files:exists(path) then
			local ok, res = pcall(Env.getcustomasset, path)
			if ok and type(res) == "string" then a = res end
		end
		self.assets[key] = a
	end
	return a or nil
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
	local imp = self.files:importZips()
	if imp.error then self:say("NohBoard: " .. imp.error) end
	if layout == "" then
		local list = self.files:layouts()
		return self:say(#list > 0 and ("NohBoard: choose a layout, e.g. " .. list[1]) or "NohBoard: put NohBoard's zip in TASpectrum/NohBoard")
	end
	local model, why = self.files:load(layout, style, self.http)
	if not model then return self:say("NohBoard: " .. tostring(why)) end
	if why then self:say("NohBoard: " .. why) end
	self.overlay = Overlay.new(self.sg, model, { image = function(file) return self:image(layout, file) end })
	local root = self.overlay.root
	root.AnchorPoint = Vector2.new(0, 1)
	root.Position = UDim2.new(0, MARGIN, 1, -MARGIN)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
	local k = math.min(1, vp.X * WIDTH_SHARE / math.max(1, model.w), vp.Y * HEIGHT_SHARE / math.max(1, model.h))
	if k < 1 then
		local sc = Instance.new("UIScale")
		sc.Scale = k
		sc.Parent = root
	end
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
	end
	local o = self.overlay
	if not o then return end
	local held, wheel, vx, vy
	if f then
		held = self:heldAt(tl, f)
		wheel = frameWheel(tl, f)
		local dt = tl:get("FrameTime", f, 1)
		if f > 1 and dt and dt > 0 then
			local x1, y1 = tl:getN("Mouse", f)
			local x0, y0 = tl:getN("Mouse", f - 1)
			vx, vy = ((x1 or 0) - (x0 or 0)) / dt, ((y1 or 0) - (y0 or 0)) / dt
		end
		self.lastMouse = nil
	else
		self.cache = nil
		held = self.E.inputs.held
		wheel = (os.clock() - self.wheelAt <= WHEEL_TIME) and self.wheel or nil
		local now = os.clock()
		local uis = self.uis
		local locked = uis.MouseBehavior ~= Enum.MouseBehavior.Default
		local lm = self.lastMouse
		if locked then
			local d = uis:GetMouseDelta()
			local dt = lm and (now - lm.t) or 0
			if dt > 0 then vx, vy = d.X / dt, d.Y / dt end
			self.lastMouse = { t = now }
		else
			local p = uis:GetMouseLocation()
			if lm and lm.x and now > lm.t then vx, vy = (p.X - lm.x) / (now - lm.t), (p.Y - lm.y) / (now - lm.t) end
			self.lastMouse = { t = now, x = p.X, y = p.Y }
		end
	end
	o:update(held or {}, wheel, vx or 0, vy or 0)
end

return NohBoard
