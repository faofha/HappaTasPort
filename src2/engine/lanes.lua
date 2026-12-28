-- ================================================================================================
--  LANES  (TASpectrum engine, 3.5): what the TAS editor's timeline draws, as numbers: one row a key, then position,
--  rotation, camera, zoom, animation and frame time. A cell of level L stands for 2^L frames (cell k: frames
--  k * 2^L + 1 ..), so a redraw reads as many cells as fit on the screen, however long the run is, and a key tapped on one
--  frame still shows when a cell is a thousand frames: a cell keeps the highest values, whether anything
--  changed, and every key held in it.
--    update()             follows the run, a little per call on a long one; true when a redraw is due
--    runs(L, k0, k1, fn)  fn(row, from, to, height 1 .. STEPS, changed, name): cells that look the same as one piece
--  Levels 0 and 1 are read from the frames, the others are kept (from 4 frames a cell on). An edit reads again only the
--  frames it changed (Editor.last), a cut and new frames only the end. Made by the timeline (ui/lanes) the first time it is
--  shown; it has no listeners: nothing runs unless update is called.
-- ================================================================================================
local Inputs = import("world/inputs")
local Animation = import("world/animation")

local Lanes = {}
Lanes.__index = Lanes

Lanes.STEPS = 6
local KEYS = { "W", "A", "S", "D", "Space", "LShift", "LMB", "RMB" }
Lanes.ROWS = {}
for _, k in ipairs(KEYS) do Lanes.ROWS[#Lanes.ROWS + 1] = { key = k, label = k == "LShift" and "Shift" or k, held = true } end
Lanes.ROWS[#Lanes.ROWS + 1] = { key = "Other", label = "Other keys", held = true }
-- (at: where a cell keeps the value drawn as a height: how high it stands, which way it and the camera turn; least: what
-- differs by less than this from the lowest to the highest in view isn't drawn as high as the row)
for _, r in ipairs({ { "position", "Position", 0, 1, 3 }, { "rotation", "Rotation", 4, 2, 0.2 }, { "camera", "Camera", 8, 4, 0.2 }, { "zoom", "Zoom", 12, 8, 1 },
	{ "animation", "Animation", nil, 16 }, { "frameTime", "Frame time", 16, 32, 0.002 } }) do
	Lanes.ROWS[#Lanes.ROWS + 1] = { key = r[1], label = r[2], at = r[3], bit = r[4], least = r[5] }
end

-- a cell: the highest (f32) height, yaw, camera yaw, zoom and frame time in it, the keys (u16), what changed (u8), the
-- animation its first frame plays (u8)
local CELL, KEYS_AT, CHANGED_AT, ANIM_AT = 24, 20, 22, 23
local BASE, CHUNK, BUDGET = 2, 256, 0.002 -- (the lowest kept level; cells per look at the clock; seconds a call)
local OTHER = 2 ^ #KEYS
local LIMIT = Inputs.SCROLL_BASE - 5000 -- (an event at or over it: the mouse wheel)
local BIT = {}
for i, k in ipairs(KEYS) do BIT[Inputs.BY_SHORT[string.lower(k)]] = 2 ^ (i - 1) end

local floor, atan2, min, max = math.floor, math.atan2, math.min, math.max
local rf64, rf32, wf32, ru8, wu8, ru16, wu16 = buffer.readf64, buffer.readf32, buffer.writef32, buffer.readu8, buffer.writeu8,
	buffer.readu16, buffer.writeu16

function Lanes.new(E)
	return setmetatable({ E = E, n = 0, version = nil, levels = {}, lo = nil, hi = nil, scan = nil }, Lanes)
end

local function mark(self, a, b)
	a, b = max(1, a), min(b, self.n)
	if b < a then return end
	local lo, hi = floor((a - 1) / 4), floor((b - 1) / 4)
	self.lo, self.hi = self.lo and min(self.lo, lo) or lo, self.hi and max(self.hi, hi) or hi
end

function Lanes:busy() return self.lo ~= nil end

-- ------------------------------------------------------------------------------------------------ reading frames
local function maskOf(held)
	local m, other = 0, false
	for id in pairs(held) do
		if BIT[id] then m = m + BIT[id] else other = true end
	end
	return other and m + OTHER or m
end

-- cells k0 .. k1 of `size` frames each into buf, cell k0 at offset `at`
function Lanes:scanFrames(buf, at, size, k0, k1)
	local E = self.E
	local tl = E.tl
	local n, cols = tl:count(), tl.cols
	local body, cam, zoom, ftime, speed = cols.Cframe.buf, cols.CamCframe.buf, cols.Zoom.buf, cols.FrameTime.buf, cols.AnimSpeed.buf
	local events, starts = cols.Input.list, cols.AnimList.list
	local first = k0 * size + 1
	local s = self.scan
	if not s or s.at ~= first then
		s = { held = E.inputs:heldAt(tl, first - 1), anim = first > 1 and E.anim:numberAt(tl, first - 1) or 1 }
		s.mask = maskOf(s.held)
	end
	local held, mask, anim = s.held, s.mask, s.anim
	for k = k0, k1 do
		local a, b = k * size + 1, min(n, (k + 1) * size)
		local y1, r1, c1, z1, f1 = -math.huge, -math.huge, -math.huge, -math.huge, -math.huge
		local seen, changed, number = 0, 0, nil
		for i = a, b do
			local o, q = (i - 1) * 96, (i - 1) * 8
			local v = rf64(body, o + 8)
			if v > y1 then y1 = v end
			v = atan2(rf64(body, o + 40), rf64(body, o + 88))
			if v > r1 then r1 = v end
			v = atan2(rf64(cam, o + 40), rf64(cam, o + 88))
			if v > c1 then c1 = v end
			v = rf64(zoom, q)
			if v > z1 then z1 = v end
			v = rf64(ftime, q)
			if v > f1 then f1 = v end
			local ev = events[i]
			if ev then
				for j = 1, #ev do
					local e = ev[j]
					if e < LIMIT then
						if e > 0 then held[e] = true else held[-e] = nil end
						-- (down and up on the same frame shows too)
						if e > 0 then seen = bit32.bor(seen, BIT[e] or OTHER) end
					end
				end
				mask = maskOf(held)
			end
			seen = bit32.bor(seen, mask)
			local st = starts[i]
			local top = st and st[#st]
			if top then anim = top[1] end
			number = number or anim
			if i > 1 then
				local set = 0
				if rf64(body, o) ~= rf64(body, o - 96) or rf64(body, o + 8) ~= rf64(body, o - 88) or rf64(body, o + 16) ~= rf64(body, o - 80) then set = 1 end
				for c = o + 24, o + 88, 8 do
					if rf64(body, c) ~= rf64(body, c - 96) then set = set + 2 break end
				end
				for c = o + 24, o + 88, 8 do
					if rf64(cam, c) ~= rf64(cam, c - 96) then set = set + 4 break end
				end
				if rf64(zoom, q) ~= rf64(zoom, q - 8) then set = set + 8 end
				if top or rf64(speed, q) ~= rf64(speed, q - 8) then set = set + 16 end
				if rf64(ftime, q) ~= rf64(ftime, q - 8) then set = set + 32 end
				changed = bit32.bor(changed, set)
			end
		end
		local o = at + (k - k0) * CELL
		wf32(buf, o, y1) wf32(buf, o + 4, r1) wf32(buf, o + 8, c1) wf32(buf, o + 12, z1) wf32(buf, o + 16, f1)
		wu16(buf, o + KEYS_AT, seen) wu8(buf, o + CHANGED_AT, changed) wu8(buf, o + ANIM_AT, number or 1)
	end
	s.mask, s.anim, s.at = mask, anim, (k1 + 1) * size + 1
	return s
end

-- ------------------------------------------------------------------------------------------------ the kept levels
-- level L with room for `cells` cells
local function level(self, L, cells)
	local l = self.levels[L]
	if not l or l.cap < cells then
		local cap = 256
		while cap < cells do cap = cap * 2 end
		local nb = buffer.create(cap * CELL)
		if l then buffer.copy(nb, 0, l.buf, 0, l.cap * CELL) end
		l = { buf = nb, cap = cap }
		self.levels[L] = l
	end
	return l
end

-- the cells above base cells lo .. hi, up to the one over the whole run
local function lift(self, lo, hi)
	local count = floor((self.n - 1) / 4) + 1
	local L = BASE
	while count > 1 do
		local from = self.levels[L].buf
		local cells = floor((count + 1) / 2)
		L = L + 1
		local to = level(self, L, cells).buf
		lo, hi = floor(lo / 2), floor(hi / 2)
		for k = lo, hi do
			local a, o = 2 * k * CELL, k * CELL
			if 2 * k + 1 < count then
				local b = a + CELL
				for f = 0, 16, 4 do wf32(to, o + f, max(rf32(from, a + f), rf32(from, b + f))) end
				wu16(to, o + KEYS_AT, bit32.bor(ru16(from, a + KEYS_AT), ru16(from, b + KEYS_AT)))
				wu8(to, o + CHANGED_AT, bit32.bor(ru8(from, a + CHANGED_AT), ru8(from, b + CHANGED_AT)))
				wu8(to, o + ANIM_AT, ru8(from, a + ANIM_AT))
			else
				buffer.copy(to, o, from, a, CELL)
			end
		end
		count = cells
	end
	self.read = true
end

-- the run as it is now: true when what runs() says may have changed
function Lanes:update()
	local tl = self.E.tl
	local n, was = tl:count(), self.n
	local news = false
	if self.version ~= tl.version then
		local e = self.E.editor and self.E.editor.last
		local kept = self.version and tl:keptSince(self.version)
		self.n, self.scan, news = n, nil, true
		if e and e.from == self.version and e.to == tl.version then
			-- (an edit: its frames, and the one after, which may differ from its last one now)
			mark(self, e.a, e.moved == 0 and e.b + 1 or n)
		elseif kept then
			mark(self, min(kept, n), n)
			was = min(was, kept)
		else
			self.lo, self.hi = nil, nil
			mark(self, 1, n)
		end
		self.version = tl.version
	end
	if n > was then
		-- (new frames: the last one there was may have been filled since)
		self.n, news = n, true
		mark(self, max(1, was), n)
	end
	self.n = n
	if n == 0 then self.lo, self.hi = nil, nil return news end
	if not self.lo then return news end
	self.hi = min(self.hi, floor((n - 1) / 4))
	local base = level(self, BASE, floor((n - 1) / 4) + 1)
	local t = os.clock()
	local from, k = self.lo, self.lo
	while k <= self.hi do
		local to = min(self.hi, k + CHUNK - 1)
		self.scan = self:scanFrames(base.buf, k * CELL, 4, k, to)
		k = to + 1
		if os.clock() - t > BUDGET then break end
	end
	if k > from then lift(self, from, k - 1) end
	if k > self.hi then self.lo, self.hi, self.scan = nil, nil, nil else self.lo = k end
	return true
end

-- ------------------------------------------------------------------------------------------------ what a row shows
function Lanes:runs(L, k0, k1, fn)
	k0, k1 = max(0, k0), min(k1, floor((self.n - 1) / 2 ^ L))
	if self.n == 0 or k1 < k0 or not self.read then return end
	local buf, at = nil, 0
	if L < BASE then
		local need = (k1 - k0 + 1) * CELL
		if not self.near or buffer.len(self.near) < need then self.near = buffer.create(need * 2) end
		buf = self.near
		local keep = self.scan
		self.scan = nil
		self:scanFrames(buf, 0, 2 ^ L, k0, k1)
		self.scan = keep
	else
		local l = self.levels[L]
		if not l then return end
		buf, at = l.buf, k0 * CELL
	end
	local STEPS = Lanes.STEPS
	for row, r in ipairs(Lanes.ROWS) do
		local from, was, wasChanged = nil, nil, nil
		local lowest, span = 0, 0
		if r.at then
			-- (as high as the highest in view)
			local highest = -math.huge
			lowest = math.huge
			for o = at + r.at, at + r.at + (k1 - k0) * CELL, CELL do
				local v = rf32(buf, o)
				lowest, highest = min(lowest, v), max(highest, v)
			end
			span = max(r.least, highest - lowest)
		end
		local bit = r.held and 2 ^ (row - 1) or r.bit
		for k = k0, k1 + 1 do
			local v, changed = nil, false
			if k <= k1 then
				local o = at + (k - k0) * CELL
				if r.held then
					v = bit32.btest(ru16(buf, o + KEYS_AT), bit) and 1 or nil
				else
					changed = bit32.btest(ru8(buf, o + CHANGED_AT), bit)
					if r.at then
						v = 1 + floor((rf32(buf, o + r.at) - lowest) / span * (STEPS - 1) + 0.5)
					else
						v = ru8(buf, o + ANIM_AT)
					end
				end
			end
			-- (an animation's piece goes on after the cell it starts on; the others' change cells stand apart)
			local new = v ~= was or (r.key == "animation" and changed) or (r.at ~= nil and changed ~= wasChanged)
			if new then
				if from then fn(row, from, k - 1, r.at and was or nil, wasChanged, r.key == "animation" and (Animation.NAMES[was] or "idle") or nil) end
				from, was, wasChanged = v and k or nil, v, changed
			end
		end
	end
end

return Lanes
