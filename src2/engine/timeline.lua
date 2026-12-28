-- ================================================================================================
--  TIMELINE  (TASpectrum engine): the frames of a run, stored as columns.
--    "f64"  numbers, `width` a frame, in one Luau buffer (8 bytes each)
--    "u8"   one small number a frame (0..255), in one buffer
--    "list" any Lua value or nil a frame, in a table keyed by frame (rare data: inputs, tool events...)
--  Plugins register their own columns. A V2.38.16 frame table converts to and from the columns through
--  each column's `v2` description:
--    { key = "Zoom" }                         frame.Zoom (width 1) or frame.Cframe = { ... } (width > 1)
--    { key = "Velocity", sub = "Linear" }     frame.Velocity.Linear = { ... }
--    { key = "Anim", field = "Pose" }         frame.Anim.Pose (lists: `default` when nil)
--    { keys = { "MX", "MY" } }                one field per component (lists: a { x, y } value)
--    { toV2 = f(tl, i, frame), fromV2 = f(tl, i, frame) }
--  Optimize flags: keep = true / f(value) (a frame with this value is kept), keepOnChange = true /
--  { components } (kept when these differ from the frame before).
--  Growth doubles the buffers; a cut only lowers the count (the values of frames reused later are
--  cleared by append: only rows that held values before, `used`, so recording into a fresh run clears nothing). `version` changes whenever existing frames change or go (not on append / set).
-- ================================================================================================
local Util = import("engine/util")

local Timeline = {}
Timeline.__index = Timeline

local START_CAP = 1024
local BYTES = { f64 = 8, u8 = 1 }
Timeline._fill = buffer.fill -- (append's row clearing: a test counts the calls)

function Timeline.new()
	-- (meta: the run's own data, kept through saving and loading: when it was made, V2 tables, ...)
	-- (used: the highest frame that ever held values; the rows after it are zeros)
	local tl = setmetatable({ n = 0, cap = START_CAP, cols = {}, order = {}, version = 0, meta = {}, used = 0 }, Timeline)
	tl:addColumn("_filled", "u8", 1, nil)
	return tl
end

function Timeline:addColumn(name, kind, width, v2)
	if self.cols[name] then error("TASpectrum: timeline column " .. name .. " exists", 2) end
	width = (kind == "f64") and (width or 1) or 1
	local col = { name = name, kind = kind, width = width, v2 = v2 }
	if kind == "list" then
		col.list = {}
	elseif BYTES[kind] then
		col.stride = width * BYTES[kind]
		col.buf = buffer.create(self.cap * col.stride)
	else
		error("TASpectrum: unknown column kind " .. tostring(kind), 2)
	end
	self.cols[name] = col
	self.order[#self.order + 1] = col
	return col
end

function Timeline:count() return self.n end

local function grow(self)
	local cap = self.cap * 2
	for _, col in ipairs(self.order) do
		if col.buf then
			local nb = buffer.create(cap * col.stride)
			buffer.copy(nb, 0, col.buf, 0, self.n * col.stride)
			col.buf = nb
		end
	end
	self.cap = cap
end

-- a new frame at the end: numbers 0, lists nil, not filled (a cut already dropped the lists after it; a row
-- past `used` never held values)
function Timeline:append()
	if self.n >= self.cap then grow(self) end
	local i = self.n + 1
	self.n = i
	if i <= self.used then
		local fill = Timeline._fill
		for _, col in ipairs(self.order) do
			if col.buf then
				fill(col.buf, (i - 1) * col.stride, 0, col.stride)
			else
				col.list[i] = nil
			end
		end
	else
		self.used = i
	end
	return i
end

function Timeline:set(name, i, k, v)
	local col = self.cols[name]
	if col.kind == "f64" then
		buffer.writef64(col.buf, (i - 1) * col.stride + (k - 1) * 8, v)
	else
		buffer.writeu8(col.buf, i - 1, v)
	end
end

function Timeline:get(name, i, k)
	local col = self.cols[name]
	if col.kind == "f64" then return buffer.readf64(col.buf, (i - 1) * col.stride + (k - 1) * 8) end
	return buffer.readu8(col.buf, i - 1)
end

-- (widths 1, 2, 3, 4 and 12 are written without a select loop; wider ones through a table)
function Timeline:setN(name, i, a, b, c, d, e, f, g, h, k, l, m, o, ...)
	local col = self.cols[name]
	local buf, base, w = col.buf, (i - 1) * col.stride, col.width
	local wr = buffer.writef64
	wr(buf, base, a)
	if w == 1 then return end
	wr(buf, base + 8, b)
	if w == 2 then return end
	wr(buf, base + 16, c)
	if w == 3 then return end
	wr(buf, base + 24, d)
	if w == 4 then return end
	if w == 12 then
		wr(buf, base + 32, e); wr(buf, base + 40, f); wr(buf, base + 48, g); wr(buf, base + 56, h)
		wr(buf, base + 64, k); wr(buf, base + 72, l); wr(buf, base + 80, m); wr(buf, base + 88, o)
		return
	end
	local rest = { e, f, g, h, k, l, m, o, ... }
	for j = 5, w do wr(buf, base + (j - 1) * 8, rest[j - 4]) end
end

function Timeline:getN(name, i)
	local col = self.cols[name]
	local base, buf = (i - 1) * col.stride, col.buf
	local w = col.width
	local rd = buffer.readf64
	if w == 3 then return rd(buf, base), rd(buf, base + 8), rd(buf, base + 16) end
	if w == 12 then
		return rd(buf, base), rd(buf, base + 8), rd(buf, base + 16), rd(buf, base + 24), rd(buf, base + 32), rd(buf, base + 40),
			rd(buf, base + 48), rd(buf, base + 56), rd(buf, base + 64), rd(buf, base + 72), rd(buf, base + 80), rd(buf, base + 88)
	end
	if w == 1 then return rd(buf, base) end
	if w == 4 then return rd(buf, base), rd(buf, base + 8), rd(buf, base + 16), rd(buf, base + 24) end
	local out = table.create(col.width)
	for k = 1, col.width do out[k] = buffer.readf64(buf, base + (k - 1) * 8) end
	return table.unpack(out, 1, col.width)
end

-- all `width` values of frame i as a new table
function Timeline:getArray(name, i)
	local col = self.cols[name]
	local base, buf = (i - 1) * col.stride, col.buf
	local out = table.create(col.width)
	for k = 1, col.width do out[k] = buffer.readf64(buf, base + (k - 1) * 8) end
	return out
end

function Timeline:setList(name, i, v) self.cols[name].list[i] = v end
function Timeline:getList(name, i) return self.cols[name].list[i] end
function Timeline:isFilled(i) return buffer.readu8(self.cols._filled.buf, i - 1) == 1 end
function Timeline:setFilled(i) buffer.writeu8(self.cols._filled.buf, i - 1, 1) end

-- (what each version change was: the frame count a cut kept, or false for anything else; the last KEEP_BUMPS of them,
-- so a cache made at an older version can keep frames 1 .. m when only cuts happened since: Timeline:keptSince)
local KEEP_BUMPS = 16
local function bump(self, kept)
	local v = self.version + 1
	self.version = v
	local b = self.bumps
	if not b then b = {}; self.bumps = b end
	b[v] = kept
	b[v - KEEP_BUMPS] = nil
end

-- how many leading frames are as they were at version v: math.huge when nothing changed since, the lowest count
-- a cut kept when only cuts happened, nil when anything else did (or it is too long ago to tell)
function Timeline:keptSince(v)
	if v == self.version then return math.huge end
	if type(v) ~= "number" or v > self.version then return nil end -- (older than KEEP_BUMPS: its record is gone, nil below)
	local b = self.bumps
	if not b then return nil end
	local m = math.huge
	for k = v + 1, self.version do
		local kept = b[k]
		if not kept then return nil end
		if kept < m then m = kept end
	end
	return m
end

local function dropListsAfter(self, n)
	for _, col in ipairs(self.order) do
		if col.list then
			for i in pairs(col.list) do
				if i > n then col.list[i] = nil end
			end
		end
	end
end

-- keep frames 1..n
function Timeline:cut(n)
	if n < 0 then n = 0 end
	if n >= self.n then return end
	self.n = n
	dropListsAfter(self, n)
	bump(self, n)
end

function Timeline:removeLast()
	if self.n > 0 then self:cut(self.n - 1) end
end

-- capacity for at least n frames (buffers keep their first `keep` frames)
local function reserve(self, n, keep)
	if n <= self.cap then return end
	local cap = self.cap
	while cap < n do cap = cap * 2 end
	for _, col in ipairs(self.order) do
		if col.buf then
			local nb = buffer.create(cap * col.stride)
			buffer.copy(nb, 0, col.buf, 0, keep * col.stride)
			col.buf = nb
		end
	end
	self.cap = cap
end

-- ------------------------------------------------------------------------------------------------ editing (3.5)
-- a copy of frames from .. to: { n, names, bufs = { [column] = buffer }, lists = { [column] = { [1 ..] = value } }, bytes };
-- names: these columns (nil: all of them)
function Timeline:capture(from, to, names)
	local out = { n = to - from + 1, names = names, bufs = {}, lists = {}, bytes = 0 }
	for _, col in ipairs(self.order) do
		if names == nil or table.find(names, col.name) then
			if col.buf then
				local b = buffer.create(out.n * col.stride)
				buffer.copy(b, 0, col.buf, (from - 1) * col.stride, out.n * col.stride)
				out.bufs[col.name] = b
				out.bytes = out.bytes + out.n * col.stride
			else
				local list = {}
				for i = from, to do list[i - from + 1] = col.list[i] end
				out.lists[col.name] = list
				out.bytes = out.bytes + out.n * 16
			end
		end
	end
	return out
end

-- the `count` frames from `from` on replaced by a capture's: as many frames (its columns only), or, with all the
-- columns, more or fewer of them (the frames after move). The caller sums the times again (retime) and calls touch
function Timeline:putRows(from, count, rows)
	local by = rows.n - count
	local after = self.n - (from + count - 1)
	if by ~= 0 then
		if rows.names then error("TASpectrum: putRows with some columns can't move frames", 2) end
		reserve(self, self.n + by, self.n)
	end
	for _, col in ipairs(self.order) do
		local b, list = rows.bufs[col.name], rows.lists[col.name]
		if b then
			if by ~= 0 then buffer.copy(col.buf, (from - 1 + rows.n) * col.stride, col.buf, (from - 1 + count) * col.stride, after * col.stride) end
			buffer.copy(col.buf, (from - 1) * col.stride, b, 0, rows.n * col.stride)
		elseif list then
			if by ~= 0 then
				local new = {}
				for i, v in pairs(col.list) do
					if i < from then new[i] = v elseif i >= from + count then new[i + by] = v end
				end
				col.list = new
			end
			for i = 1, rows.n do col.list[from + i - 1] = list[i] end
		end
	end
	self.n = self.n + by
	if self.n > self.used then self.used = self.n end
end

-- TotalTime from frame `from` on, summed again
function Timeline:retime(from)
	local total = from > 1 and self:get("TotalTime", from - 1, 1) or 0
	for i = from, self.n do
		total = Util.round(total + self:get("FrameTime", i, 1), 1000000)
		self:set("TotalTime", i, 1, total)
	end
end

-- frames were changed in place
function Timeline:touch() bump(self, false) end

-- ------------------------------------------------------------------------------------------------ loading
-- a timeline with the same columns (and V2 descriptions), no frames, an empty meta
function Timeline.newLike(tl)
	local out = Timeline.new()
	for _, col in ipairs(tl.order) do
		if col.name ~= "_filled" then out:addColumn(col.name, col.kind, col.width, col.v2) end
	end
	return out
end

-- n frames, all filled: numbers 0, lists empty (a file's frames are written in after this)
function Timeline:resize(n)
	reserve(self, n, 0)
	for _, col in ipairs(self.order) do
		if col.buf then
			buffer.fill(col.buf, 0, 0, n * col.stride)
		else
			col.list = {}
		end
	end
	self.n = n
	if n > self.used then self.used = n end
	buffer.fill(self.cols._filled.buf, 0, 1, n)
	bump(self, false)
end

-- takes the frames, columns and meta of `other` (a timeline a file was loaded into): the columns keep
-- their tables here, only their data changes; a column only `other` has is added
function Timeline:adopt(other)
	reserve(self, other.cap, 0)
	for _, oc in ipairs(other.order) do
		local col = self.cols[oc.name]
		if not col then
			col = self:addColumn(oc.name, oc.kind, oc.width, oc.v2)
		elseif col.kind ~= oc.kind or col.width ~= oc.width then
			error("TASpectrum: column " .. oc.name .. " has a different shape", 2)
		end
		if oc.buf then
			local nb = buffer.create(self.cap * col.stride)
			buffer.copy(nb, 0, oc.buf, 0, other.n * col.stride)
			col.buf = nb
		else
			col.list = oc.list
		end
	end
	for _, col in ipairs(self.order) do
		if not other.cols[col.name] then
			if col.buf then buffer.fill(col.buf, 0, 0, other.n * col.stride) else col.list = {} end
		end
	end
	self.n = other.n
	if self.n > self.used then self.used = self.n end -- (a column only this run has keeps its old rows)
	self.meta = other.meta or {}
	bump(self, false)
end

-- ------------------------------------------------------------------------------------------------ V2 frames
local function sub(frame, key)
	local t = frame[key]
	if t == nil then
		t = {}
		frame[key] = t
	end
	return t
end

local function colToV2(self, col, i, frame)
	local v2 = col.v2
	if v2.toV2 then return v2.toV2(self, i, frame) end
	if col.kind == "list" then
		local v = col.list[i]
		if v2.keys then
			if v ~= nil then
				for k, key in ipairs(v2.keys) do frame[key] = v[k] end
			end
			return
		end
		if v == nil then
			if v2.default == nil then return end
			v = table.clone(v2.default)
		end
		if v2.field then sub(frame, v2.key)[v2.field] = v else frame[v2.key] = v end
		return
	end
	local value
	if col.kind == "u8" then
		value = buffer.readu8(col.buf, i - 1)
	elseif col.width == 1 then
		value = buffer.readf64(col.buf, (i - 1) * col.stride)
	elseif v2.keys then
		local base = (i - 1) * col.stride
		for k, key in ipairs(v2.keys) do frame[key] = buffer.readf64(col.buf, base + (k - 1) * 8) end
		return
	else
		value = self:getArray(col.name, i)
	end
	if v2.sub then sub(frame, v2.key)[v2.sub] = value
	elseif v2.field then sub(frame, v2.key)[v2.field] = value
	else frame[v2.key] = value end
end

local function colFromV2(self, col, i, frame)
	local v2 = col.v2
	if v2.fromV2 then return v2.fromV2(self, i, frame) end
	local value
	if v2.keys then
		if col.kind == "list" then
			local first = frame[v2.keys[1]]
			if first ~= nil then
				local t = {}
				for k, key in ipairs(v2.keys) do t[k] = frame[key] end
				value = t
			end
			col.list[i] = value
			return
		end
		local base = (i - 1) * col.stride
		for k, key in ipairs(v2.keys) do buffer.writef64(col.buf, base + (k - 1) * 8, tonumber(frame[key]) or 0) end
		return
	end
	local holder = frame[v2.key]
	if v2.sub or v2.field then
		value = type(holder) == "table" and holder[v2.sub or v2.field] or nil
	else
		value = holder
	end
	if col.kind == "list" then
		if v2.default ~= nil and type(value) == "table" and #value == 0 and next(value) == nil then value = nil end
		col.list[i] = value
	elseif col.kind == "u8" then
		buffer.writeu8(col.buf, i - 1, tonumber(value) or 0)
	elseif col.width == 1 then
		buffer.writef64(col.buf, (i - 1) * col.stride, tonumber(value) or 0)
	else
		local base = (i - 1) * col.stride
		for k = 1, col.width do
			buffer.writef64(col.buf, base + (k - 1) * 8, type(value) == "table" and tonumber(value[k]) or 0)
		end
	end
end

-- frame i as a V2.38.16 frame table (only the registered columns)
function Timeline:toV2(i)
	local frame = {}
	for _, col in ipairs(self.order) do
		if col.v2 then colToV2(self, col, i, frame) end
	end
	return frame
end

function Timeline:toV2All()
	local out = table.create(self.n)
	for i = 1, self.n do out[i] = self:toV2(i) end
	return out
end

-- replaces every frame with V2 frame tables (loaded frames count as filled)
function Timeline:replaceFromV2(frames)
	self.n = 0
	dropListsAfter(self, 0)
	for _, frame in ipairs(frames) do
		local i = self:append()
		for _, col in ipairs(self.order) do
			if col.v2 then colFromV2(self, col, i, frame) end
		end
		self:setFilled(i)
	end
	bump(self, false)
end

-- ------------------------------------------------------------------------------------------------ optimize
local function sameAs(col, a, b, comps)
	local buf, stride = col.buf, col.stride
	if comps == true then
		for k = 0, col.width - 1 do
			if buffer.readf64(buf, (a - 1) * stride + k * 8) ~= buffer.readf64(buf, (b - 1) * stride + k * 8) then return false end
		end
		return true
	end
	for _, k in ipairs(comps) do
		if buffer.readf64(buf, (a - 1) * stride + (k - 1) * 8) ~= buffer.readf64(buf, (b - 1) * stride + (k - 1) * 8) then return false end
	end
	return true
end

local function keepFrame(self, i)
	if i == 1 then return true end
	for _, col in ipairs(self.order) do
		local v2 = col.v2
		if v2 then
			if v2.keepOnChange and not sameAs(col, i, i - 1, v2.keepOnChange) then return true end
			local keep = v2.keep
			if keep and col.list then
				local v = col.list[i]
				if v ~= nil and (keep == true or keep(v)) then return true end
			end
		end
	end
	return false
end

-- drops frames that change nothing (V2.38.16 Optimize): frame 1 always stays; TotalTime is summed again
-- from FrameTime. Returns the new count.
function Timeline:optimize()
	local kept = {}
	for i = 1, self.n do
		if keepFrame(self, i) then kept[#kept + 1] = i end
	end
	for j, i in ipairs(kept) do
		if i ~= j then
			for _, col in ipairs(self.order) do
				if col.buf then
					buffer.copy(col.buf, (j - 1) * col.stride, col.buf, (i - 1) * col.stride, col.stride)
				else
					col.list[j] = col.list[i]
				end
			end
		end
	end
	local n = #kept
	self.n = n
	dropListsAfter(self, n)
	if self.cols.TotalTime and self.cols.FrameTime then
		local total = 0
		for j = 1, n do
			local ft = self:get("FrameTime", j, 1)
			total = (j == 1) and Util.round(ft, 1000000) or Util.round(total + ft, 1000000)
			self:set("TotalTime", j, 1, total)
		end
	end
	bump(self, false)
	return n
end

return Timeline
