-- ================================================================================================
--  EDITOR  (TASpectrum engine, 3.5): the TAS editor: changes what the run's frames hold, for one frame or a range of
--  them (from .. to), paused in Create. The frames outside the range stay exactly as they were: a key pressed on frame
--  10 only is let go on frame 11 (unless it was held there), an animation played on 10 - 20 gives way on 21 to the one
--  that played there before, at its own time.
--    FIELDS       what can be changed: { key, section, label, kind ("text", "keys", "choice", "switch"), hint }
--    read(key)    the first frame's value as text;  write(key, text): the new value into every frame of the range, or
--                 with add on, added to each frame's own. A number left out ("0, , 5" / ", 5,") stays as it is
--    follow()     the range is the frame shown (as at the start);  setRange(from, to): these frames
--    undo() / redo(): the rows an edit wrote, put back (kept until the frames change some other way: recording over
--                 them, another run)
--  Costs nothing until it is used: no per-frame work, no columns of its own. The interfaces draw it from FIELDS
--  (ui/classic/editor, ui/compact/editor) and ask stamp() whether something changed.
-- ================================================================================================
local CONFIG = import("config")
local Util = import("engine/util")
local Inputs = import("world/inputs")
local Animation = import("world/animation")

local round, clamp, floor = Util.round, Util.clamp, math.floor
local Editor = {}
Editor.__index = Editor

local KEEP_EDITS, KEEP_BYTES = 100, 48 * 1024 * 1024
local SHIFT_OFFSET, FIRST_PERSON = 1.75, 0.55 -- (Roblox: shift lock's camera sits this far to the right)
local STATES = { "Running", "RunningNoPhysics", "Jumping", "Freefall", "Landed", "Climbing", "Seated", "Swimming", "GettingUp",
	"FallingDown", "Ragdoll", "PlatformStanding", "Physics", "Flying", "StrafingNoPhysics", "Dead" }

Editor.FIELDS = {
	{ key = "frameTime", section = "Frame", label = "Frame time", kind = "text", hint = "seconds this frame lasts" },
	{ key = "framesLong", section = "Frame", label = "Frames long", kind = "text", hint = "2 or more: that many frames of it" },
	{ key = "keys", section = "Keys & mouse", label = "Keys held", kind = "keys", hint = "e.g. W D Space, or none" },
	{ key = "mouse", section = "Keys & mouse", label = "Mouse", kind = "text", hint = "x, y in pixels" },
	{ key = "wheel", section = "Keys & mouse", label = "Mouse wheel", kind = "text", hint = "notches, + up, - down" },
	{ key = "position", section = "Character", label = "Position", kind = "text", hint = "x, y, z" },
	{ key = "rotation", section = "Character", label = "Rotation", kind = "text", hint = "x, y, z in degrees" },
	{ key = "velocity", section = "Character", label = "Velocity", kind = "text", hint = "x, y, z in studs a second" },
	{ key = "spin", section = "Character", label = "Spin", kind = "text", hint = "x, y, z in radians a second" },
	{ key = "state", section = "Character", label = "State", kind = "choice", options = STATES },
	{ key = "zoom", section = "Camera", label = "Zoom", kind = "text", hint = "studs from the head" },
	{ key = "cameraRotation", section = "Camera", label = "Rotation", kind = "text", hint = "x, y, z in degrees" },
	{ key = "cameraPosition", section = "Camera", label = "Position", kind = "text", hint = "x, y, z" },
	{ key = "shiftLock", section = "Camera", label = "Shift lock", kind = "switch" },
	{ key = "animation", section = "Animation", label = "Animation", kind = "choice", options = Animation.NAMES },
	{ key = "animTime", section = "Animation", label = "Time", kind = "text", hint = "seconds into it" },
	{ key = "animSpeed", section = "Animation", label = "Speed", kind = "text", hint = "1 = normal, 0.25 = a quarter" },
}
Editor.byKey = {}
for _, f in ipairs(Editor.FIELDS) do Editor.byKey[f.key] = f end
-- (one click each beside the keys box)
Editor.QUICK_KEYS = { "W", "A", "S", "D", "Space", "LShift", "LMB", "RMB" }

function Editor.new(E)
	return setmetatable({ E = E, from = nil, to = nil, add = false, undos = {}, redos = {}, bytes = 0, count = 0 }, Editor)
end

-- ------------------------------------------------------------------------------------------------ the range
-- whether frames can be edited now; else why not
function Editor:ready()
	local E = self.E
	if E.tl:count() == 0 then return false, "There are no frames yet" end
	if E.merge then return false, "Finish the merge first" end
	if E.busy then return false, "Wait: " .. E.busy end
	if E.mode ~= 2 then return false, "Go to Create to edit frames" end
	if not E.paused or E.deferred then return false, "Pause to edit frames" end
	return true
end

function Editor:range()
	local n = self.E.tl:count()
	if n == 0 then return 0, 0 end
	if not self.from then
		local f = clamp(self.E.frame, 1, n)
		return f, f
	end
	local a = clamp(self.from, 1, n)
	return a, clamp(self.to, a, n)
end

function Editor:follow() self.from, self.to = nil, nil end
function Editor:setRange(from, to)
	from, to = tonumber(from), tonumber(to)
	if not from or not to or from ~= from or to ~= to then return false end
	from, to = floor(from), floor(to)
	if to < from then from, to = to, from end
	self.from, self.to = math.max(1, from), math.max(1, to)
	return true
end

-- changes when something the page shows may have
function Editor:stamp()
	local E = self.E
	local a, b = self:range()
	return a .. ":" .. b .. ":" .. E.tl:count() .. ":" .. E.tl.version .. ":" .. (self:ready() and 1 or 0) .. ":" .. #self.undos .. ":" .. #self.redos
end

-- the page's first line, and the one under it: what the last click did, else why nothing can be edited, or a hint
function Editor:title()
	local n = self.E.tl:count()
	local a, b = self:range()
	if n == 0 then return "No frames" end
	return a == b and ("Frame " .. a .. " of " .. n) or ("Frames " .. a .. " - " .. b .. " of " .. n)
end
function Editor:line()
	local ok, why = self:ready()
	if not ok then return why end
	if self.said and self.said.stamp == self:stamp() then return self.said.text end
	return self.add and "What you type is added to every frame's own" or "What you type goes into these frames only"
end

-- one of the edits below by its name, its answer kept for the page's line
function Editor:act(name, ...)
	local ok, text = self[name](self, ...)
	self.said = { text = text or "", stamp = self:stamp() }
	return ok, text
end

-- a number typed for the first (from) or the last (to) frame, the other one kept when it can be
function Editor:type(from, to)
	local a, b = self:range()
	if from then return self:setRange(from, self.from and math.max(b, tonumber(from) or 0) or from) end
	return self:setRange(math.min(a, tonumber(to) or a), to)
end

-- ------------------------------------------------------------------------------------------------ text and numbers
local function show(v, digits)
	local s = string.format("%." .. (digits or 3) .. "f", v)
	if s:find(".", 1, true) then s = s:gsub("0+$", ""):gsub("%.$", "") end
	return s == "-0" and "0" or s
end
local function show3(x, y, z, digits) return show(x, digits) .. ", " .. show(y, digits) .. ", " .. show(z, digits) end

-- "1, , 3" -> { 1, nil, 3 }; n numbers (commas, or spaces when there are no commas); nil when it isn't that
local function numbers(text, n)
	text = tostring(text or "")
	local parts, out, any = {}, {}, false
	if text:find(",", 1, true) then
		for p in (text .. ","):gmatch("([^,]*),") do parts[#parts + 1] = p end
	else
		for p in text:gmatch("%S+") do parts[#parts + 1] = p end
	end
	if #parts ~= n then return nil end
	for k, p in ipairs(parts) do
		p = p:match("^%s*(.-)%s*$")
		if p ~= "" then
			local v = tonumber(p)
			if not v or v ~= v or math.abs(v) > 1e7 then return nil end
			out[k], any = v, true
		end
	end
	return any and out or nil
end

local COUNT = { mouse = 2, position = 3, rotation = 3, velocity = 3, spin = 3, cameraRotation = 3, cameraPosition = 3 }
local WANTED = { "a number", "2 numbers: x, y", "3 numbers: x, y, z" }

-- the values v (some may be nil) on the frame's own: put there, or added
local function on(add, own, v) return v == nil and own or (add and own + v or v) end

local function cframeAt(tl, name, i)
	return CFrame.new(tl:getN(name, i))
end
local function degrees(cf)
	local x, y, z = cf:ToOrientation()
	return math.deg(x), math.deg(y), math.deg(z)
end
-- (finer than a recorded one: 1/1000 of a direction is up to a few hundredths of a degree)
local function putCFrame(tl, name, i, cf)
	local x, y, z, a, b, c, d, e, f, g, h, k = cf:GetComponents()
	local R = 1000000
	tl:setN(name, i, round(x, 1000), round(y, 1000), round(z, 1000), round(a, R), round(b, R), round(c, R), round(d, R), round(e, R),
		round(f, R), round(g, R), round(h, R), round(k, R))
end

-- ------------------------------------------------------------------------------------------------ keys
-- "W d space" -> { ids }, or nil and the word it doesn't know
local ALIAS = { shift = "lshift", ctrl = "lctrl", alt = "lalt", click = "lmb", return_ = "enter", backspace = "bksp" }
local function keyIds(text)
	local out = {}
	for word in tostring(text or ""):gmatch("%S+") do
		if #word > 1 then word = word:gsub(",+$", "") end
		local w = string.lower(word)
		if w ~= "none" then
			local id = Inputs.BY_SHORT[ALIAS[w] or w]
			if not id then return nil, word end
			out[id] = true
		end
	end
	return out
end

local LIMIT = Inputs.SCROLL_BASE - 5000 -- (an event at or over it: the mouse wheel)

-- keys held on every frame a .. b: changes[id] = true (held) / false (not); the frame after goes back to what it had
local function setKeys(E, a, b, changes)
	local tl = E.tl
	local n = tl:count()
	local before, last = E.inputs:heldAt(tl, a - 1), E.inputs:heldAt(tl, b)
	local after = b < n and E.inputs:heldAt(tl, b + 1) or nil
	local function rest(i)
		local out = {}
		for _, e in ipairs(tl:getList("Input", i) or {}) do
			if e >= LIMIT or changes[math.abs(e)] == nil then out[#out + 1] = e end
		end
		return out
	end
	local ids = {}
	for id in pairs(changes) do ids[#ids + 1] = id end
	table.sort(ids)
	-- (the frame after: only the keys the edit left another way than they were)
	if after then
		local put = {}
		for _, id in ipairs(ids) do
			if (last[id] == true) ~= changes[id] then put[id] = true end
		end
		if next(put) then
			local out = {}
			for _, id in ipairs(ids) do
				if put[id] and (after[id] == true) ~= changes[id] then out[#out + 1] = changes[id] and -id or id end
			end
			for _, e in ipairs(tl:getList("Input", b + 1) or {}) do
				if e >= LIMIT or not put[math.abs(e)] then out[#out + 1] = e end
			end
			tl:setList("Input", b + 1, #out > 0 and out or nil)
		end
	end
	for i = a, b do
		if tl:getList("Input", i) or i == a then
			local out = rest(i)
			if i == a then
				for _, id in ipairs(ids) do
					if (before[id] == true) ~= changes[id] then out[#out + 1] = changes[id] and id or -id end
				end
			end
			tl:setList("Input", i, #out > 0 and out or nil)
		end
	end
end

-- the window's size on frame i
local function viewportAt(tl, i)
	for f = i, 1, -1 do
		local v = tl:getList("Viewport", f)
		if v then return v end
	end
	return nil
end

-- ------------------------------------------------------------------------------------------------ animation
-- p: { name number, time, speed, any of them nil = as it is }. The time goes on from the first frame at each frame's speed
local function setAnimation(E, a, b, p, add)
	local tl, anim = E.tl, E.anim
	local n = tl:count()
	local first, was = anim:stateAt(tl, a), nil
	if b < n then
		was = anim:stateAt(tl, b + 1)
		-- (an older run has no saved times: what followed is worked out from the last start, which moves to b + 1)
		if tl:getList("AnimTime", b + 1) == nil then
			for i = b + 1, n do
				if i > b + 1 and tl:getList("AnimList", i) then break end
				tl:setList("AnimTime", i, round(anim:stateAt(tl, i).time, 1000))
			end
		end
	end
	local t = p.time and on(add, first.time, p.time) or (p.name and p.name ~= first.number and 0) or first.time
	t = math.max(0, t)
	local own = nil
	for i = a, b do
		if p.speed then tl:set("AnimSpeed", i, 1, round(clamp(on(add, tl:get("AnimSpeed", i, 1), p.speed), -20, 20), 1000)) end
		local start = i > a and not p.name and tl:getList("AnimList", i) or nil
		if start then
			-- (another animation starts here: at its own time)
			own = tl:getList("AnimTime", i)
			t = own or 0
		elseif i > a then
			t = math.max(0, t + tl:get("FrameTime", i, 1) * tl:get("AnimSpeed", i, 1))
		end
		if p.name and i > a then tl:setList("AnimList", i, nil) end
		tl:setList("AnimTime", i, round(t, 1000))
	end
	-- (a start of its own on the first frame and on the one after: played back between frames, the time only jumps there)
	if p.name or not tl:getList("AnimList", a) then tl:setList("AnimList", a, { { p.name or first.number, 0 } }) end
	if was and not tl:getList("AnimList", b + 1) then tl:setList("AnimList", b + 1, { { was.number, 0 } }) end
end

-- ------------------------------------------------------------------------------------------------ reading
local READ = {
	frameTime = function(_, tl, i) return show(tl:get("FrameTime", i, 1), 6) end,
	framesLong = function() return "1" end,
	keys = function(E, tl, i)
		local held = E.inputs:heldAt(tl, i)
		return next(held) and E.inputs:describe(held) or "none"
	end,
	mouse = function(_, tl, i) return show(tl:get("Mouse", i, 1)) .. ", " .. show(tl:get("Mouse", i, 2)) end,
	wheel = function(_, tl, i)
		local sum = 0
		for _, e in ipairs(tl:getList("Input", i) or {}) do if e >= LIMIT then sum = sum + e - Inputs.SCROLL_BASE end end
		return show(sum)
	end,
	position = function(_, tl, i) return show3(tl:get("Cframe", i, 1), tl:get("Cframe", i, 2), tl:get("Cframe", i, 3)) end,
	rotation = function(_, tl, i) local x, y, z = degrees(cframeAt(tl, "Cframe", i)) return show3(x, y, z, 2) end,
	velocity = function(_, tl, i) return show3(tl:getN("Lin", i)) end,
	spin = function(_, tl, i) return show3(tl:getN("Ang", i)) end,
	state = function(_, tl, i)
		local v = tl:get("State", i, 1)
		local ok, it = pcall(function() return Enum.HumanoidStateType:FromValue(v) end)
		return ok and it and it.Name or tostring(v)
	end,
	zoom = function(_, tl, i) return show(tl:get("Zoom", i, 1)) end,
	cameraRotation = function(_, tl, i) local x, y, z = degrees(cframeAt(tl, "CamCframe", i)) return show3(x, y, z, 2) end,
	cameraPosition = function(_, tl, i) return show3(tl:get("CamCframe", i, 1), tl:get("CamCframe", i, 2), tl:get("CamCframe", i, 3)) end,
	shiftLock = function(_, tl, i) return tl:get("ShiftLock", i, 1) == 1 and "on" or "off" end,
	animation = function(E, tl, i) return Animation.NAMES[E.anim:stateAt(tl, i).number] or "idle" end,
	animTime = function(E, tl, i) return show(E.anim:stateAt(tl, i).time) end,
	animSpeed = function(_, tl, i) return show(tl:get("AnimSpeed", i, 1)) end,
}

-- the first frame's value ("" without one)
function Editor:read(key)
	local a = self:range()
	if a < 1 or not self.E.tl:isFilled(a) then return "" end
	return READ[key](self.E, self.E.tl, a)
end

-- what a field's box shows: its text, and what stands in an empty one (Add: empty, the value there in grey)
function Editor:shown(key)
	if not self:ready() then return "", "" end
	local text, f = self:read(key), Editor.byKey[key]
	if self.add and f.kind == "text" and key ~= "framesLong" then return "", text end
	return text, f.hint or ""
end

-- a box left with this text in it (enter: with Enter, which writes even what was there: the first frame's value into
-- the whole range)
function Editor:commit(key, text, enter)
	local was = self:shown(key)
	if text == was and (not enter or text == "" or key == "framesLong") then return true, "" end
	return self:act("write", key, text)
end

-- frame i's exact values, four lines (the timeline: the frame under the mouse or the finger)
function Editor:describe(i)
	local E, tl = self.E, self.E.tl
	if i < 1 or i > tl:count() then return { "", "", "", "" } end
	local function v(key) return READ[key](E, tl, i) end
	return {
		"Frame " .. i .. " of " .. tl:count() .. ", " .. show(tl:get("TotalTime", i, 1)) .. " s in, " .. v("frameTime") .. " s long",
		"Keys " .. v("keys") .. ", " .. v("animation") .. " at " .. v("animTime") .. " s, speed " .. v("animSpeed"),
		"Position " .. v("position") .. "   Rotation " .. v("rotation"),
		"Camera " .. v("cameraRotation") .. "   Zoom " .. v("zoom"),
	}
end

-- whether key (a name of QUICK_KEYS) is held on the first frame
function Editor:holds(name)
	local a = self:range()
	return a >= 1 and self.E.inputs:heldAt(self.E.tl, a)[Inputs.BY_SHORT[string.lower(name)]] == true
end

-- ------------------------------------------------------------------------------------------------ writing
-- what each edit writes: the columns, whether the frame after is written too, and fn(E, tl, a, b, v, add) (v: the numbers)
local WRITE = {
	frameTime = { cols = { "FrameTime", "TotalTime" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do tl:set("FrameTime", i, 1, round(clamp(on(add, tl:get("FrameTime", i, 1), v[1]), 0.0001, 60), 1000000)) end
	end },
	mouse = { cols = { "Mouse" }, fn = function(_, tl, a, b, v, add)
		local vp = viewportAt(tl, a)
		for i = a, b do
			vp = tl:getList("Viewport", i) or vp
			local mx, my, ux, uy = tl:getN("Mouse", i)
			mx, my = floor(on(add, mx, v[1]) + 0.5), floor(on(add, my, v[2]) + 0.5)
			if vp and vp[1] > 0 and vp[2] > 0 then ux, uy = clamp(mx / vp[1], 0, 1), clamp(my / vp[2], 0, 1) end
			tl:setN("Mouse", i, mx, my, ux, uy)
		end
	end },
	wheel = { cols = { "Input" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do
			local out, sum = {}, 0
			for _, e in ipairs(tl:getList("Input", i) or {}) do
				if e >= LIMIT then sum = sum + e - Inputs.SCROLL_BASE else out[#out + 1] = e end
			end
			local w = clamp(floor(on(add, sum, v[1]) + 0.5), -100, 100)
			if w ~= 0 then out[#out + 1] = Inputs.SCROLL_BASE + w end
			tl:setList("Input", i, #out > 0 and out or nil)
		end
	end },
	-- (the camera goes along: it looks at the character from the same side)
	position = { cols = { "Cframe", "CamCframe" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do
			for k = 1, 3 do
				local own = tl:get("Cframe", i, k)
				local new = round(on(add, own, v[k]), 1000)
				tl:set("Cframe", i, k, new)
				tl:set("CamCframe", i, k, round(tl:get("CamCframe", i, k) + new - own, 1000))
			end
		end
	end },
	rotation = { cols = { "Cframe" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do
			local cf = cframeAt(tl, "Cframe", i)
			local x, y, z = degrees(cf)
			putCFrame(tl, "Cframe", i, CFrame.new(cf.Position)
				* CFrame.fromOrientation(math.rad(on(add, x, v[1])), math.rad(on(add, y, v[2])), math.rad(on(add, z, v[3]))))
		end
	end },
	velocity = { cols = { "Lin" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do for k = 1, 3 do tl:set("Lin", i, k, round(on(add, tl:get("Lin", i, k), v[k]), 1000)) end end
	end },
	spin = { cols = { "Ang" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do for k = 1, 3 do tl:set("Ang", i, k, round(on(add, tl:get("Ang", i, k), v[k]), 1000)) end end
	end },
	-- (the camera keeps looking at the same place, from nearer or further)
	zoom = { cols = { "Zoom", "ZoomSpring", "CamCframe" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do
			local own = tl:get("Zoom", i, 1)
			local new = round(clamp(on(add, own, v[1]), 0, 10000), 1000)
			tl:set("Zoom", i, 1, new)
			tl:setN("ZoomSpring", i, 0, 0, 0)
			for k = 1, 3 do tl:set("CamCframe", i, k, round(tl:get("CamCframe", i, k) + tl:get("CamCframe", i, 3 + 3 * k) * (new - own), 1000)) end
		end
	end },
	-- (it turns round what it looks at, like yours)
	cameraRotation = { cols = { "CamCframe" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do
			local cf, zoom = cframeAt(tl, "CamCframe", i), tl:get("Zoom", i, 1)
			local side = (tl:get("ShiftLock", i, 1) == 1 and zoom > FIRST_PERSON) and SHIFT_OFFSET or 0
			local head = cf * Vector3.new(-side, 0, -zoom)
			local x, y, z = degrees(cf)
			local turned = CFrame.fromOrientation(math.rad(on(add, x, v[1])), math.rad(on(add, y, v[2])), math.rad(on(add, z, v[3])))
			putCFrame(tl, "CamCframe", i, CFrame.new(head) * turned * CFrame.new(side, 0, zoom))
		end
	end },
	cameraPosition = { cols = { "CamCframe" }, fn = function(_, tl, a, b, v, add)
		for i = a, b do for k = 1, 3 do tl:set("CamCframe", i, k, round(on(add, tl:get("CamCframe", i, k), v[k]), 1000)) end end
	end },
}
WRITE.animTime = { cols = { "AnimList", "AnimTime", "AnimSpeed" }, tail = true, fn = function(E, _, a, b, v, add) setAnimation(E, a, b, { time = v[1] }, add) end }
WRITE.animSpeed = { cols = WRITE.animTime.cols, tail = true, fn = function(E, _, a, b, v, add) setAnimation(E, a, b, { speed = v[1] }, add) end }

-- ------------------------------------------------------------------------------------------------ undo
-- (frames recorded or cut since the last edit: earlier edits stay good while the rows they wrote are still there)
local function fresh(self)
	local tl = self.E.tl
	if self.version == tl.version then return end
	local kept = self.version and tl:keptSince(self.version)
	for _, list in ipairs({ self.undos, self.redos }) do
		for _, e in ipairs(list) do
			if not kept or e.last > kept then
				self.undos, self.redos, self.bytes = {}, {}, 0
				self.version = tl.version
				return
			end
		end
	end
	self.version = tl.version
end

local function push(self, list, e)
	list[#list + 1] = e
	self.bytes = self.bytes + e.rows.bytes
	while #self.undos > 1 and (#self.undos > KEEP_EDITS or self.bytes > KEEP_BYTES) do
		self.bytes = self.bytes - table.remove(self.undos, 1).rows.bytes
	end
end

-- after rows a .. b changed (moved: how many more frames there are now): the engine, the plugins and the picture follow
local function changed(self, a, b, moved, retime)
	local E = self.E
	local tl = E.tl
	if retime then tl:retime(a) end
	local was = tl.version
	tl:touch()
	self.version = tl.version
	self.last = { from = was, to = tl.version, a = a, b = b, moved = moved } -- (what the timeline reads again: engine/lanes)
	if moved ~= 0 then
		if E.frame > b then E.frame = E.frame + moved end
		if E.lastPause > b then E.lastPause = E.lastPause + moved end
	end
	E.frame = clamp(E.frame, 1, tl:count())
	E.lastPause = clamp(E.lastPause, 1, tl:count())
	E.plugins:call("onDataChanged")
	E.modes:holdAt(E.frame)
end

-- puts an entry's rows back; returns the entry that undoes that
local function swap(self, e)
	local tl = self.E.tl
	local now = { a = e.a, n = e.rows.n, rows = tl:capture(e.a, e.a + e.n - 1, e.rows.names), retime = e.retime, last = e.a + e.rows.n - 1, label = e.label }
	tl:putRows(e.a, e.n, e.rows)
	changed(self, e.a, e.a + e.n - 1, e.rows.n - e.n, e.retime)
	return now
end

function Editor:canUndo() fresh(self) return #self.undos > 0 end
function Editor:canRedo() fresh(self) return #self.redos > 0 end

local function step(self, from, to, word)
	local ok, why = self:ready()
	if not ok then return false, why end
	fresh(self)
	local e = table.remove(from)
	if not e then return false, "Nothing to " .. string.lower(word) end
	self.bytes = self.bytes - e.rows.bytes
	push(self, to, swap(self, e))
	return true, word .. ": " .. e.label
end
function Editor:undo() fresh(self) return step(self, self.undos, self.redos, "Undo") end
function Editor:redo() fresh(self) return step(self, self.redos, self.undos, "Redo") end

-- an edit of rows a .. b (cols: the columns it writes, nil = all of them, tail: the frame after too), done by fn
local function edit(self, label, a, b, cols, tail, fn)
	local tl = self.E.tl
	fresh(self)
	local last = tail and tl:count() or b
	if tail then
		-- (an animation's times are written up to its next start in older runs only: else the frame after)
		last = math.min(tl:count(), b + 1)
		if cols[2] == "AnimTime" and last > b and tl:getList("AnimTime", last) == nil then
			while last < tl:count() and not tl:getList("AnimList", last + 1) do last = last + 1 end
		end
	end
	local retime = cols == nil or table.find(cols, "FrameTime") ~= nil
	local before = tl:count()
	local rows = tl:capture(a, last, cols)
	fn()
	local moved = tl:count() - before
	for _, e in ipairs(self.redos) do self.bytes = self.bytes - e.rows.bytes end
	self.redos = {}
	local text = label .. (a == b and " (frame " .. a .. ")" or " (frames " .. a .. " - " .. b .. ")")
	push(self, self.undos, { a = a, n = last - a + 1 + moved, last = last + moved, rows = rows, retime = retime, label = text })
	changed(self, a, b, moved, retime)
	return true, "Edited: " .. text
end

-- each of the frames a .. b `times` times: what happens on it (a press, a wheel turn, a death) only the first time
local EVERY = { AnimTime = true, v2SK = true }
local function repeatFrames(E, a, b, times)
	local tl = E.tl
	local rows = tl:capture(a, b)
	local out = { n = rows.n * times, names = rows.names, bufs = {}, lists = {}, bytes = 0 }
	for name, src in pairs(rows.bufs) do
		local stride = tl.cols[name].stride
		local to = buffer.create(out.n * stride)
		for i = 0, out.n - 1 do buffer.copy(to, i * stride, src, floor(i / times) * stride, stride) end
		out.bufs[name] = to
	end
	for name, src in pairs(rows.lists) do
		local to = {}
		for k, v in pairs(src) do
			for c = 1, EVERY[name] and times or 1 do to[(k - 1) * times + c] = v end
		end
		out.lists[name] = to
	end
	-- (its animation goes on through them)
	local dt, speed, at = out.bufs.FrameTime, out.bufs.AnimSpeed, out.lists.AnimTime
	if dt and speed and at then
		for i = 1, out.n do
			local c = (i - 1) % times
			if c > 0 and at[i] then
				at[i] = round(math.max(0, at[i - 1] + buffer.readf64(dt, (i - 1) * 8) * buffer.readf64(speed, (i - 1) * 8)), 1000)
			end
		end
	end
	tl:putRows(a, rows.n, out)
end

-- the new value (text, or true / false for a switch) into the range; true / false and a line saying what happened
function Editor:write(key, value)
	local field = Editor.byKey[key]
	local ok, why = self:ready()
	if not ok then return false, why end
	local E, tl, add = self.E, self.E.tl, self.add
	local a, b = self:range()
	if key == "keys" then
		local ids, word = keyIds(value)
		if not ids then return false, "There is no key called " .. word end
		local changes = {}
		if not add then
			for i = a, b do for id in pairs(i == a and E.inputs:heldAt(tl, a) or {}) do changes[id] = false end
				for _, e in ipairs(tl:getList("Input", i) or {}) do if e < LIMIT then changes[math.abs(e)] = false end end
			end
		end
		for id in pairs(ids) do changes[id] = true end
		return edit(self, field.label, a, b, { "Input" }, true, function() setKeys(E, a, b, changes) end)
	elseif key == "state" then
		local good, it = pcall(function() return Enum.HumanoidStateType[value] end)
		if not good or not it then return false, "There is no state called " .. tostring(value) end
		return edit(self, field.label, a, b, { "State" }, false, function() for i = a, b do tl:set("State", i, 1, it.Value) end end)
	elseif key == "shiftLock" then
		local v = (value == true or value == "on" or value == 1) and 1 or 0
		return edit(self, field.label, a, b, { "ShiftLock" }, false, function() for i = a, b do tl:set("ShiftLock", i, 1, v) end end)
	elseif key == "animation" then
		local number = table.find(Animation.NAMES, value)
		if not number then return false, "There is no animation called " .. tostring(value) end
		return edit(self, field.label, a, b, WRITE.animTime.cols, true, function() setAnimation(E, a, b, { name = number }) end)
	end
	local want = COUNT[key] or 1
	local v = numbers(value, want)
	if not v then return false, field.label .. ": type " .. WANTED[want] end
	if key == "framesLong" then
		local times = floor(v[1])
		if times < 1 then return false, "Frames long: 1 or more" end
		if times == 1 then return true, "" end
		if tl:count() + (b - a + 1) * (times - 1) > CONFIG.MaxFrames then return false, "That is more frames than a run can have" end
		local done, text = edit(self, field.label, a, b, nil, false, function() repeatFrames(E, a, b, times) end)
		-- (the range goes on over all of them)
		if self.from then self.to = a + (b - a + 1) * times - 1 end
		return done, text
	end
	local w = WRITE[key]
	return edit(self, field.label, a, b, w.cols, w.tail, function() w.fn(E, tl, a, b, v, add) end)
end

-- one of QUICK_KEYS held on every frame of the range, or on none of them
function Editor:hold(name, down)
	local ok, why = self:ready()
	if not ok then return false, why end
	local a, b = self:range()
	local id = Inputs.BY_SHORT[string.lower(name)]
	return edit(self, name .. (down and " held" or " let go"), a, b, { "Input" }, true, function() setKeys(self.E, a, b, { [id] = down == true }) end)
end

return Editor
