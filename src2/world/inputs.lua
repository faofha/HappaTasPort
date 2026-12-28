-- ================================================================================================
--  INPUTS  (TASpectrum world plugin, order 30): keyboard and mouse recording, and their replay through
--  the executor's input functions (V2.38.16 p10_inputs).
--  Key ids are part of the file format (A-Z = 1-26, 0-9 = 27-36, ... LMB 96, RMB 97): never reorder.
--  98 - 104 (middle button, Pause, Num Lock, Scroll Lock, the Windows keys, Print Screen) are recorded for
--  NohBoard to show and never replayed.
--  A frame's Input list holds events: id = pressed, -id = released, 10000 + n = n wheel notches.
--  Columns: Input (list), Mouse (MX, MY, UVX, UVY), Viewport (list { VX, VY }: only when it changed).
--  Keys bound to TASpectrum controls are never recorded or replayed. Nothing is recorded while the player
--  types or a click lands on a TASpectrum window.
--  Replay: every key through keypress / keyrelease (V2.38.17: no VirtualInputManager); keys held while the Roblox
--  window wasn't active are pressed when it is again; the real mouse is aimed through a measured fit
--  (Real's mousemoveabs scales with integer maths) and each move is flushed with a 1 px step.
-- ================================================================================================
local Env = import("platform/env")
local Util = import("engine/util")
local Keys = import("engine/keys")
local Controls = import("engine/controls")

local floor, clamp = math.floor, Util.clamp
local Inputs = { name = "inputs", order = 30 }
Inputs.__index = Inputs

local SCROLL_BASE = 10000
local SCROLL_LIMIT = SCROLL_BASE - 5000
local SCROLL_UNIT = 120
Inputs.SCROLL_BASE = SCROLL_BASE

-- (V2.38.16's list: { KeyCode name, Windows virtual-key code, short name, never replayed }; the index is the id)
local KEYLIST = {
	{ "A", 0x41, "A" }, { "B", 0x42, "B" }, { "C", 0x43, "C" }, { "D", 0x44, "D" }, { "E", 0x45, "E" }, { "F", 0x46, "F" },
	{ "G", 0x47, "G" }, { "H", 0x48, "H" }, { "I", 0x49, "I" }, { "J", 0x4A, "J" }, { "K", 0x4B, "K" }, { "L", 0x4C, "L" },
	{ "M", 0x4D, "M" }, { "N", 0x4E, "N" }, { "O", 0x4F, "O" }, { "P", 0x50, "P" }, { "Q", 0x51, "Q" }, { "R", 0x52, "R" },
	{ "S", 0x53, "S" }, { "T", 0x54, "T" }, { "U", 0x55, "U" }, { "V", 0x56, "V" }, { "W", 0x57, "W" }, { "X", 0x58, "X" },
	{ "Y", 0x59, "Y" }, { "Z", 0x5A, "Z" },
	{ "Zero", 0x30, "0" }, { "One", 0x31, "1" }, { "Two", 0x32, "2" }, { "Three", 0x33, "3" }, { "Four", 0x34, "4" },
	{ "Five", 0x35, "5" }, { "Six", 0x36, "6" }, { "Seven", 0x37, "7" }, { "Eight", 0x38, "8" }, { "Nine", 0x39, "9" },
	{ "Space", 0x20, "Space" }, { "Return", 0x0D, "Enter" }, { "Tab", 0x09, "Tab" }, { "Backspace", 0x08, "Bksp" },
	{ "LeftShift", 0xA0, "LShift" }, { "RightShift", 0xA1, "RShift" }, { "LeftControl", 0xA2, "LCtrl" },
	{ "RightControl", 0xA3, "RCtrl" }, { "LeftAlt", 0xA4, "LAlt" }, { "RightAlt", 0xA5, "RAlt" },
	{ "Up", 0x26, "Up" }, { "Down", 0x28, "Down" }, { "Left", 0x25, "Left" }, { "Right", 0x27, "Right" },
	{ "Insert", 0x2D, "Ins" }, { "Delete", 0x2E, "Del" }, { "Home", 0x24, "Home" }, { "End", 0x23, "End" },
	{ "PageUp", 0x21, "PgUp" }, { "PageDown", 0x22, "PgDn" },
	{ "F1", 0x70, "F1" }, { "F2", 0x71, "F2" }, { "F3", 0x72, "F3" }, { "F4", 0x73, "F4" }, { "F5", 0x74, "F5" },
	{ "F6", 0x75, "F6" }, { "F7", 0x76, "F7" }, { "F8", 0x77, "F8" }, { "F9", 0x78, "F9" }, { "F10", 0x79, "F10" },
	{ "F11", 0x7A, "F11" }, { "F12", 0x7B, "F12" },
	{ "Minus", 0xBD, "-" }, { "Equals", 0xBB, "=" }, { "LeftBracket", 0xDB, "[" }, { "RightBracket", 0xDD, "]" },
	{ "BackSlash", 0xDC, "\\" }, { "Semicolon", 0xBA, ";" }, { "Quote", 0xDE, "'" }, { "Comma", 0xBC, "," },
	{ "Period", 0xBE, "." }, { "Slash", 0xBF, "/" }, { "Backquote", 0xC0, "`" }, { "CapsLock", 0x14, "Caps" },
	{ "KeypadZero", 0x60, "Num0" }, { "KeypadOne", 0x61, "Num1" }, { "KeypadTwo", 0x62, "Num2" },
	{ "KeypadThree", 0x63, "Num3" }, { "KeypadFour", 0x64, "Num4" }, { "KeypadFive", 0x65, "Num5" },
	{ "KeypadSix", 0x66, "Num6" }, { "KeypadSeven", 0x67, "Num7" }, { "KeypadEight", 0x68, "Num8" },
	{ "KeypadNine", 0x69, "Num9" }, { "KeypadMultiply", 0x6A, "Num*" }, { "KeypadPlus", 0x6B, "Num+" },
	{ "KeypadMinus", 0x6D, "Num-" }, { "KeypadPeriod", 0x6E, "Num." }, { "KeypadDivide", 0x6F, "Num/" },
	{ false, false, "LMB" }, { false, false, "RMB" },
	-- (NohBoard: shown, never replayed)
	{ false, false, "MMB" }, { "Pause", 0x13, "Pause", true }, { "NumLock", 0x90, "NumLk", true },
	{ "ScrollLock", 0x91, "ScrLk", true }, { "LeftSuper", 0x5B, "LWin", true }, { "RightSuper", 0x5C, "RWin", true },
	{ "Print", 0x2C, "PrtSc", true },
}
local ID_M1, ID_M2, ID_M3 = 96, 97, 98
Inputs.ID_M1, Inputs.ID_M2, Inputs.ID_M3 = ID_M1, ID_M2, ID_M3

local KEY_BY_ENUM, KEY_VK, KEY_SHORT = {}, {}, {}
Inputs.BY_SHORT = {} -- (a key's short name in small letters -> its id)
-- every key id's Windows key code, the never-replayed ones too (NohBoard's layouts name keys by it)
Inputs.VK = {}
for id, k in ipairs(KEYLIST) do
	KEY_SHORT[id] = k[3]
	Inputs.BY_SHORT[string.lower(k[3])] = id
	if k[1] then
		local ok, item = pcall(function() return Enum.KeyCode[k[1]] end)
		if ok and item then
			KEY_BY_ENUM[item] = id
			Inputs.VK[id] = k[2]
			if not k[4] then KEY_VK[id] = k[2] end
		end
	end
end
local MOUSE_BUTTON = { [Enum.UserInputType.MouseButton1] = true, [Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true }
local function isMouseId(id) return id == ID_M1 or id == ID_M2 end
local function isClick(id) return id == ID_M1 or id == ID_M2 or id == ID_M3 end
local CAM_BUTTON = { [Enum.UserInputType.MouseButton2] = true, [Enum.UserInputType.MouseButton3] = true }

function Inputs.idOf(inp)
	local t = inp.UserInputType
	if t == Enum.UserInputType.Keyboard then return KEY_BY_ENUM[inp.KeyCode]
	elseif t == Enum.UserInputType.MouseButton1 then return ID_M1
	elseif t == Enum.UserInputType.MouseButton2 then return ID_M2
	elseif t == Enum.UserInputType.MouseButton3 then return ID_M3 end
	return nil
end

local function newAxis() return { n = 0, st = 0, sr = 0, stt = 0, str = 0, lo = math.huge, hi = -math.huge, a = 1, b = 0, ok = false } end
local CAL_SPREAD = 150 -- px between the lowest and highest sample before the fit is used

function Inputs.new(E)
	local self = setmetatable({ E = E, held = {}, owned = {}, camButtons = {}, queue = {}, ownWindows = {}, mouseOverOwn = nil,
		controlIds = nil, controlKey = nil, lastVX = nil, lastVY = nil,
		replay = { active = false, applied = 0, injected = {}, state = {}, lastMX = nil, lastMY = nil },
		cal = { x = newAxis(), y = newAxis(), vx = 0, vy = 0, pend = nil },
		uis = Env.svc("UserInputService"), gui = Env.svc("GuiService") }, Inputs)
	self.available = {
		keys = Env.keypress ~= nil and Env.keyrelease ~= nil,
		clicks = Env.mouse1press ~= nil and Env.mouse1release ~= nil and Env.mouse2press ~= nil and Env.mouse2release ~= nil,
		move = Env.mousemoveabs ~= nil,
		scroll = Env.mousescroll ~= nil,
	}
	local tl = E.tl
	tl:addColumn("Input", "list", 1, { key = "Input", keep = function(v) return #v > 0 end })
	tl:addColumn("Mouse", "f64", 4, { keys = { "MX", "MY", "UVX", "UVY" }, keepOnChange = { 1, 2 } })
	tl:addColumn("Viewport", "list", 1, { keys = { "VX", "VY" } })
	return self
end

-- true when the Roblox window has focus (or the executor can't tell, or Window Guarding is off)
function Inputs:windowActive()
	if not self.E.settings:on("windowGuarding") or not Env.isactive then return true end
	local ok, a = pcall(Env.isactive)
	return (not ok) or a ~= false
end

-- the key ids of TASpectrum's own controls
function Inputs:getControlIds()
	local controls = self.E.controls
	local sig = {}
	for _, c in ipairs(Controls.LIST) do sig[#sig + 1] = controls:get(c.key) or "" end
	local key = table.concat(sig, "\0")
	if key ~= self.controlKey then
		self.controlKey = key
		local ids = {}
		for _, c in ipairs(Controls.LIST) do
			local item = Keys.toKey[controls:get(c.key) or ""]
			if item then
				if item == Enum.UserInputType.MouseButton1 then ids[ID_M1] = true
				elseif item == Enum.UserInputType.MouseButton2 then ids[ID_M2] = true
				elseif KEY_BY_ENUM[item] then ids[KEY_BY_ENUM[item]] = true end
			end
		end
		self.controlIds = ids
	end
	return self.controlIds
end

function Inputs:pushEvent(e)
	local q = self.queue
	q[#q + 1] = e
	if #q > 256 then table.remove(q, 1) end
end

-- the mouse is over a visible TASpectrum window (the interface sets ownWindows / mouseOverOwn)
-- (3.42: at screen point at, a touch's position, instead of the mouse)
function Inputs:overOwnUI(at)
	local okM, m = true, at
	if not m then okM, m = pcall(self.uis.GetMouseLocation, self.uis) end
	if not okM then return false end
	local inset = Vector2.zero
	if self.gui then pcall(function() inset = self.gui:GetGuiInset() end) end
	for _, f in ipairs(self.ownWindows) do
		if f and f.Visible then
			local p, s = f.AbsolutePosition, f.AbsoluteSize
			local x, y = m.X - inset.X, m.Y - inset.Y
			if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
			x, y = m.X, m.Y
			if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
		end
	end
	return self.mouseOverOwn ~= nil and self.mouseOverOwn(m) or false
end

-- a mouse button pressed over a TASpectrum window is meant for that window, never a control
function Inputs:isOverOwnUI(inp)
	return MOUSE_BUTTON[inp.UserInputType] == true and self:overOwnUI()
end

function Inputs:start()
	local E, uis = self.E, self.uis
	E.life:connect(uis.InputBegan, function(inp, proc)
		if CAM_BUTTON[inp.UserInputType] then self.camButtons[inp.UserInputType] = true end
		if proc and not E.settings:on("ignoreGameProcessed") then return end
		local id = Inputs.idOf(inp)
		if not id or self:getControlIds()[id] or E.typing:active(inp) then return end
		if self.fake and isClick(id) then return end -- (the real mouse is free: only the fake one is recorded)
		if isClick(id) and self:overOwnUI() then return end
		if self.held[id] then return end
		self.held[id] = true
		self:pushEvent(id)
	end)
	E.life:connect(uis.InputEnded, function(inp)
		if CAM_BUTTON[inp.UserInputType] then self.camButtons[inp.UserInputType] = nil end
		local id = Inputs.idOf(inp)
		if id and self.held[id] and not self.owned[id] and not (self.fake and id == ID_M2) then
			self.held[id] = nil
			self:pushEvent(-id)
		end
	end)
	E.life:connect(uis.InputChanged, function(inp)
		if inp.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		if E.typing:active(nil) or self:overOwnUI() then return end
		self:pushEvent(SCROLL_BASE + (inp.Position.Z > 0 and 1 or -1))
	end)
	pcall(function()
		E.life:connect(uis.WindowFocusReleased, function()
			for id in pairs(self.held) do self:pushEvent(-id) end
			self.held = {}
			self.camButtons = {}
			if self.fake then self:holdFake() end
			for id in pairs(self.owned) do self.held[id] = true; self:pushEvent(id) end
		end)
	end)
	E.life:own(function() self:replayEnd() end)
end

-- ------------------------------------------------------------------------------------------------ recording
function Inputs:take()
	if #self.queue == 0 then return nil end
	local q = self.queue
	self.queue = {}
	return q
end

function Inputs:clear()
	if #self.queue > 0 then self.queue = {} end
end

-- (3.5) Pathfinder's fake mouse: while it runs, the recorded mouse stays in the middle of the screen with the right
-- button down, whatever the real one does, which is free (Camera:updateMouseMode; Cursor draws the fake one)
function Inputs:setFake(on)
	on = on and true or false
	if on == (self.fake == true) then return end
	self.fake = on
	if on then
		for id in pairs(self.held) do
			if isClick(id) then self.held[id] = nil; self:pushEvent(-id) end
		end
		self:holdFake()
	elseif self.held[ID_M2] then
		self.held[ID_M2] = nil
		self:pushEvent(-ID_M2)
	end
end

-- (3.5) a key Pathfinder holds without pressing it (another window is in front): recorded like a pressed one
function Inputs:own(name, down)
	local id = KEY_BY_ENUM[Enum.KeyCode[name]]
	if not id or self:getControlIds()[id] then return end
	self.owned[id] = down or nil
	if down ~= (self.held[id] == true) then
		self.held[id] = down or nil
		self:pushEvent(down and id or -id)
	end
end

function Inputs:holdFake()
	if self:getControlIds()[ID_M2] then return end -- (a TASpectrum control: never recorded)
	self.held[ID_M2] = true
	self:pushEvent(ID_M2)
end

-- mouse position in window pixels + the same position normalised to the viewport (0..1)
function Inputs:mouse()
	local v = self.uis:GetMouseLocation()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
	local mx, my = floor(v.X + 0.5), floor(v.Y + 0.5)
	local vx, vy = vp.X, vp.Y
	if self.fake then mx, my = floor(vx / 2 + 0.5), floor(vy / 2 + 0.5) end
	local uvx = vx > 0 and clamp(mx / vx, 0, 1) or 0.5
	local uvy = vy > 0 and clamp(my / vy, 0, 1) or 0.5
	return mx, my, uvx, uvy, vx, vy
end

function Inputs:begin(tl, i)
	local mx, my, uvx, uvy, vx, vy = self:mouse()
	local b = self.back
	if b then
		-- (just unpaused: the move back lands a frame late, and a few pixels off before the real mouse's fit is
		-- measured. Corrected once; the frame's own position is recorded until that has landed)
		if not b.fixed then
			b.fixed = true
			local ex, ey = b.x - mx, b.y - my
			if (math.abs(ex) > 1 or math.abs(ey) > 1) and math.abs(ex) < 40 and math.abs(ey) < 40 then
				self.replay.lastMX, self.replay.lastMY = nil, nil
				self:moveRealMouse(b.x + ex, b.y + ey)
			end
		end
		mx, my, uvx, uvy = b.mx, b.my, b.uvx, b.uvy
		b.left = b.left - 1
		if b.left <= 0 then self.back = nil end
	end
	tl:setList("Input", i, self:take())
	tl:setN("Mouse", i, mx, my, uvx, uvy)
	if i == 1 or vx ~= self.lastVX or vy ~= self.lastVY then
		self.lastVX, self.lastVY = vx, vy
		tl:setList("Viewport", i, { vx, vy })
	end
end

local function applyFrames(tl, set, from, to)
	for i = from, to do
		local ev = tl:getList("Input", i)
		if ev then
			for k = 1, #ev do
				local e = ev[k]
				if e < SCROLL_LIMIT then
					if e > 0 then set[e] = true else set[-e] = nil end
				end
			end
		end
	end
end

-- The keys held at the end of every CHECK_EVERY-th frame, worked out once per run (self.checks) so the keys at a
-- frame start from the checkpoint before it instead of frame 1: going back or seeking on a long run asks every
-- frame. A frame's events are written once, when it is appended (Inputs:begin), and every other change to old
-- frames bumps tl.version, so checkpoints only cover frames before the newest and are dropped on a new version,
-- except the ones before the newest frame left when only cuts happened (Timeline:keptSince: unpausing earlier)
local CHECK_EVERY = 64

local function checkpoint(self, tl, upTo)
	local c = self.checks
	if c and c.tl == tl and c.version ~= tl.version then
		local kept = tl:keptSince(c.version)
		if kept then
			local keep = math.max(0, math.floor((math.min(kept, tl:count()) - 1) / CHECK_EVERY))
			if keep < c.last then
				for j = keep + 1, c.last do c.sets[j] = nil end
				c.last = keep
				c.running = {}
				if keep > 0 then for id in pairs(c.sets[keep]) do c.running[id] = true end end
			end
			c.version = tl.version
		end
	end
	if not c or c.tl ~= tl or c.version ~= tl.version then
		c = { tl = tl, version = tl.version, sets = {}, last = 0, running = {} }
		self.checks = c
	end
	local want = math.min(math.floor(upTo / CHECK_EVERY), math.floor((tl:count() - 1) / CHECK_EVERY))
	while c.last < want do
		local j = c.last + 1
		applyFrames(tl, c.running, (j - 1) * CHECK_EVERY + 1, j * CHECK_EVERY)
		local copy = {}
		for id in pairs(c.running) do copy[id] = true end
		c.sets[j], c.last = copy, j
	end
	local j = math.min(want, c.last)
	if j < 1 then return nil, 0 end
	return c.sets[j], j * CHECK_EVERY
end

-- the keys held at frame upTo (base: held before frame 1), a new table the caller may change
function Inputs:heldAt(tl, upTo, base)
	local set = {}
	local last = math.min(upTo, tl:count())
	local from = 1
	if base then
		for id in pairs(base) do set[id] = true end
	else
		local saved, at = checkpoint(self, tl, last)
		if saved then
			for id in pairs(saved) do set[id] = true end
			from = at + 1
		end
	end
	applyFrames(tl, set, from, last)
	return set
end

-- unpausing: the recording starts with the keys that go up / down compared to the frame resumed from
function Inputs:beginRecording(tl, base)
	self.lastVX, self.lastVY = nil, nil
	self.queue = {}
	local want = self:heldAt(tl, tl:count(), base)
	local ids = {}
	for id in pairs(want) do if not self.held[id] then ids[#ids + 1] = -id end end
	for id in pairs(self.held) do if not want[id] then ids[#ids + 1] = id end end
	table.sort(ids, function(a, b) return math.abs(a) < math.abs(b) end)
	for _, e in ipairs(ids) do self.queue[#self.queue + 1] = e end
end

function Inputs:describe(set)
	if not set or next(set) == nil then return "-" end
	local ids = {}
	for id in pairs(set) do ids[#ids + 1] = id end
	table.sort(ids)
	local names = {}
	for i, id in ipairs(ids) do names[i] = KEY_SHORT[id] or "?" end
	return table.concat(names, " ")
end

-- ------------------------------------------------------------------------------------------------ replay
function Inputs:allowed(id)
	if self:getControlIds()[id] then return false end
	local s = self.E.settings
	if isMouseId(id) then return self.available.clicks and s:on("replayMouseClicks") end
	return self.available.keys and s:on("replayKeyboard") and KEY_VK[id] ~= nil
end

function Inputs:sendDown(id)
	return (pcall(function()
		if id == ID_M1 then Env.mouse1press() elseif id == ID_M2 then Env.mouse2press()
		else Env.keypress(KEY_VK[id]) end
	end))
end
function Inputs:sendUp(id)
	pcall(function()
		if id == ID_M1 then Env.mouse1release() elseif id == ID_M2 then Env.mouse2release()
		else Env.keyrelease(KEY_VK[id]) end
	end)
end

function Inputs:press(id)
	local rp = self.replay
	rp.state[id] = true
	if rp.injected[id] or not self:allowed(id) or not self:windowActive() then return end
	if self:sendDown(id) then
		rp.injected[id] = true
	end
end
function Inputs:release(id)
	local rp = self.replay
	rp.state[id] = nil
	if rp.injected[id] then
		self:sendUp(id)
		rp.injected[id] = nil
	end
end

function Inputs:applyEvent(e)
	if e >= SCROLL_LIMIT then
		local notches = e - SCROLL_BASE
		if notches ~= 0 and self.available.scroll and self.E.settings:on("replayMouseClicks") and self:windowActive() then
			pcall(Env.mousescroll, notches * SCROLL_UNIT)
		end
	elseif e > 0 then
		self:press(e)
	else
		self:release(-e)
	end
end

function Inputs:syncTo(desired)
	local rp = self.replay
	for id in pairs(rp.injected) do
		if not desired[id] then self:release(id) end
	end
	for id in pairs(rp.state) do
		if not desired[id] then rp.state[id] = nil end
	end
	for id in pairs(desired) do
		if not rp.state[id] or not rp.injected[id] then self:press(id) end
	end
end

function Inputs:isReplaying() return self.replay.active end

function Inputs:replayBegin(tl, startFrame)
	self:replayEnd()
	self.replay.active = true
	self.replay.applied = startFrame - 1
	self:syncTo(self:heldAt(tl, startFrame - 1))
end

function Inputs:replayTo(tl, frame)
	local rp = self.replay
	if not rp.active then return end
	if frame > rp.applied then
		for f = rp.applied + 1, math.min(frame, tl:count()) do
			local ev = tl:getList("Input", f)
			if ev then
				for k = 1, #ev do self:applyEvent(ev[k]) end
			end
		end
	elseif frame < rp.applied then
		self:syncTo(self:heldAt(tl, frame))
	end
	rp.applied = frame
	-- keys held while the Roblox window wasn't active (the input functions send nothing then): pressed as
	-- soon as it is active again
	if next(rp.state) ~= nil and self:windowActive() then
		for id in pairs(rp.state) do
			if not rp.injected[id] then self:press(id) end
		end
	end
end

-- "Keep Mouse Position (Paused)", unpausing: the real mouse goes back to where it was on frame i, the frame the
-- recording goes on from (it was free while paused; the recorded mouse jumped to wherever it was left). Not
-- when the camera had the mouse on that frame (shift lock, first person): it is in the middle then.
function Inputs:putMouseBack(tl, i)
	self.back = nil
	if self.fake then return end -- (the real mouse is the user's)
	if not self.E.settings:on("pausedMouse") or i < 1 or i > tl:count() then return end
	if tl:get("ShiftLock", i, 1) == 1 or tl:get("Zoom", i, 1) <= 0.55 then return end
	if self:camButtonHeld() then return end -- (the cursor is locked: moving it would turn the camera)
	local x, y = self:framePoint(tl, i)
	if not x or not self.available.move or not self:windowActive() then return end
	local mx, my, uvx, uvy = tl:getN("Mouse", i)
	self.back = { x = x, y = y, mx = mx, my = my, uvx = uvx, uvy = uvy, left = 2, fixed = false }
	self.replay.lastMX, self.replay.lastMY = nil, nil
	self:moveRealMouse(x, y)
end

-- the right or middle mouse button is down (the ones the camera script turns the camera with); kept from the
-- input events, whatever they were for, so asking costs no engine read
function Inputs:camButtonHeld()
	return next(self.camButtons) ~= nil
end

-- true when the camera had the mouse locked on this frame (shift lock, first person, right button held)
function Inputs:frameLocked(tl, i)
	if tl:get("ShiftLock", i, 1) == 1 then return true end
	if tl:get("Zoom", i, 1) <= 0.55 then return true end
	return self.replay.state[ID_M2] == true
end

-- where the recorded cursor was, mapped to this window
function Inputs:framePoint(tl, i)
	local mx, my, uvx, uvy = tl:getN("Mouse", i)
	if self.E.settings:on("normalizeMouseUV") then
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
		return floor(uvx * vp.X + 0.5), floor(uvy * vp.Y + 0.5)
	end
	return mx, my
end

-- ------------------------------------------------------------------------------------------------ real mouse
local function calExpect(ax, t) return ax.ok and (ax.a * t + ax.b) or t end
-- t = where a move was sent, r = where the cursor was read, prev = the move before (nil: none)
local function calAdd(ax, t, r, prev)
	local expect = calExpect(ax, t)
	local tol = ax.ok and 3 or (math.abs(t) * 0.04 + 4)
	if math.abs(r - expect) > tol then return end -- not landed yet, or the mouse was moved by hand
	if prev and prev ~= t and math.abs(r - calExpect(ax, prev)) < math.abs(r - expect) then return end -- still the move before
	if ax.n >= 240 then -- forget the older half slowly (the window can move)
		ax.n, ax.st, ax.sr, ax.stt, ax.str = ax.n / 2, ax.st / 2, ax.sr / 2, ax.stt / 2, ax.str / 2
	end
	ax.n = ax.n + 1
	ax.st, ax.sr, ax.stt, ax.str = ax.st + t, ax.sr + r, ax.stt + t * t, ax.str + t * r
	if t < ax.lo then ax.lo = t end
	if t > ax.hi then ax.hi = t end
	if ax.n >= 6 and ax.hi - ax.lo >= CAL_SPREAD then
		local d = ax.n * ax.stt - ax.st * ax.st
		if d > 0 then
			local a = (ax.n * ax.str - ax.st * ax.sr) / d
			local b = (ax.sr - a * ax.st) / ax.n
			if a >= 0.9 and a <= 1.1 and math.abs(b) <= 64 then ax.a, ax.b, ax.ok = a, b, true end
		end
	end
end
local function calAim(ax, v)
	if not ax.ok then return v end
	return floor((v - ax.b) / ax.a + 0.5)
end

function Inputs:calRead()
	local cal = self.cal
	local p = cal.pend
	if not p then return end
	cal.pend = nil
	if os.clock() - p[3] > 0.25 or self.uis.MouseBehavior ~= Enum.MouseBehavior.Default then return end
	local okM, m = pcall(self.uis.GetMouseLocation, self.uis)
	if not okM then return end
	calAdd(cal.x, p[1], m.X, p[4])
	calAdd(cal.y, p[2], m.Y, p[5])
end

function Inputs:calibration()
	local cal = self.cal
	return { x = { a = cal.x.a, b = cal.x.b, ok = cal.x.ok, n = cal.x.n }, y = { a = cal.y.a, b = cal.y.b, ok = cal.y.ok, n = cal.y.n } }
end

function Inputs:moveRealMouse(x, y)
	if not self.available.move or not self:windowActive() then return end
	local cal, rp = self.cal, self.replay
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize
	if vp and (vp.X ~= cal.vx or vp.Y ~= cal.vy) then -- window resized: measure again
		cal.x, cal.y, cal.vx, cal.vy, cal.pend, cal.sentX, cal.sentY = newAxis(), newAxis(), vp.X, vp.Y, nil, nil, nil
	end
	self:calRead()
	x, y = floor(x + 0.5), floor(y + 0.5)
	if x == rp.lastMX and y == rp.lastMY then return end
	rp.lastMX, rp.lastMY = x, y
	local sx, sy = calAim(cal.x, x), calAim(cal.y, y)
	if pcall(Env.mousemoveabs, sx, sy) then
		if Env.mousemoverel then
			pcall(Env.mousemoverel, 1, 0)
			pcall(Env.mousemoverel, -1, 0)
		end
		cal.pend = { sx, sy, os.clock(), cal.sentX, cal.sentY }
		cal.sentX, cal.sentY = sx, sy
	end
end

function Inputs:replayMouse(tl, i)
	if not self.replay.active or i < 1 or i > tl:count() then return end
	if not self.E.settings:on("replayMouseMovement") then return end
	if self:frameLocked(tl, i) then return end -- the cursor module moves the hidden cursor then
	local tx, ty = self:framePoint(tl, i)
	if tx then self:moveRealMouse(tx, ty) end
end

function Inputs:replayEnd()
	local rp, cal = self.replay, self.cal
	local had = rp.active
	for id in pairs(rp.injected) do self:sendUp(id) end
	rp.injected = {}
	rp.state = {}
	rp.active = false
	rp.applied = 0
	rp.lastMX, rp.lastMY = nil, nil
	cal.pend, cal.sentX, cal.sentY = nil, nil, nil
	return had
end

return Inputs
