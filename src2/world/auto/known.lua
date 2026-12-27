-- ================================================================================================
--  AUTO COMPLETE: WHAT IS KNOWN  (TASpectrum world, 3.5): the jumps one plan worked out, kept for the next ones. Every
--  plan (the next piece of a far way, a new way after a miss, the same target again) ran all its sims anew. Here a pair of
--  platforms keeps what came out: the jump that lands, that no recipe makes it, how often it was looked for by sampling.
--  It counts as long as nothing around the two platforms changed: each plan compares the parts in its box with the last
--  look at them (moved, another size, collision on or off, new, gone, a damage brick now), and the pairs near one that did
--  are worked out again. Every kind of body has its own (WalkSpeed, JumpPower, gravity, size, shift lock or not).
-- ================================================================================================
local Floors = import("world/auto/floors")

local Known = {}
Known.__index = Known
Known.MOST = 3000 -- (pairs kept at most: past it everything is forgotten)
Known.ASIDE, Known.FAR = 5, 26 -- (studs around the two platforms a change counts in, and at most this far from the middle between them)
Known.UNDER, Known.OVER = 5, 14 -- (studs under the lower one and over the higher one: a jump's top and the head)
Known.STILL = 1e-3 -- (studs a part may have moved)
Known.KEPT = 4 -- (the last changes of a part kept apart; older ones count as one box around them)

Known.BOXES = 30 -- (scanned boxes remembered: a part first seen in one of them is new, one outside them wasn't looked at)

function Known.new()
	return setmetatable({ parts = {}, moved = {}, n = 0, sets = {}, pairs = {}, count = 0, boxes = {} }, Known)
end

-- the memory of this kind of body. more: how hard this plan looks for jumps (Search Power): one looked for in vain less hard
-- before may be looked for again
function Known:use(body, noLock, more)
	self.more = more or 1
	local box = body.box or Vector3.new(2, 2, 1)
	local sig = string.format("%.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.1f %s", body.walkSpeed or 16, body.jumpSpeed or 50, body.gravity or 196.2,
		body.ground or 3, body.top or 2, box.X, box.Y, box.Z, body.maxSlope or 89, tostring(noLock == true))
	self.sets[sig] = self.sets[sig] or {}
	self.pairs = self.sets[sig]
end

local function bounds(cf, size)
	local r, u, l, h = cf.RightVector, cf.UpVector, cf.LookVector, size / 2
	local e = Vector3.new(math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
		math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
		math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z)
	return cf.Position - e, cf.Position + e
end

local function meet(alo, ahi, blo, bhi)
	return alo.X <= bhi.X and ahi.X >= blo.X and alo.Y <= bhi.Y and ahi.Y >= blo.Y and alo.Z <= bhi.Z and ahi.Z >= blo.Z
end

-- a new plan's map of the box lo .. hi: what changed since the last look at those parts
function Known:look(map, lo, hi, slice)
	self.n = self.n + 1
	local n = self.n
	local edge = Vector3.new(0.1, 0.1, 0.1)
	local function changed(part, a, b)
		local list = self.moved[part]
		if not list then list = {}; self.moved[part] = list end
		list[#list + 1] = { lo = a, hi = b, n = n }
		if #list > Known.KEPT * 2 then
			local x, y = table.remove(list, 1), list[1]
			y.lo, y.hi = y.lo:Min(x.lo), y.hi:Max(x.hi)
		end
	end
	for part in pairs(map.byPart) do
		local was = self.parts[part]
		if part.CanCollide then
			local cf, size, bad = part.CFrame, part.Size, map.bad[part] or false
			if was and was.bad == bad and was.size == size and (was.cf == cf or ((was.cf.Position - cf.Position).Magnitude < Known.STILL
				and (was.cf.UpVector - cf.UpVector).Magnitude < Known.STILL and (was.cf.LookVector - cf.LookVector).Magnitude < Known.STILL)) then
				was.n = n
			else
				local a, b = bounds(cf, size)
				local new = was ~= nil
				if was then changed(part, was.lo, was.hi) end
				for _, x in ipairs(was and {} or self.boxes) do new = new or meet(a, b, x.lo + edge, x.hi - edge) end
				if new then changed(part, a, b) end
				self.parts[part] = { cf = cf, size = size, bad = bad, lo = a, hi = b, n = n }
			end
		end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	-- (known in this box, but not there any more)
	for part, was in pairs(self.parts) do
		if was.n ~= n and meet(was.lo, was.hi, lo + edge, hi - edge) then
			changed(part, was.lo, was.hi)
			self.parts[part] = nil
		end
	end
	self.boxes[#self.boxes + 1] = { lo = lo, hi = hi }
	if #self.boxes > Known.BOXES then self:forget() self.boxes = { { lo = lo, hi = hi } } end
	if self.count > Known.MOST then self:forget() end
end

-- everything worked out so far
function Known:forget()
	self.sets, self.pairs, self.moved, self.count = {}, {}, {}, 0
end

local function reach(f)
	local ex = math.abs(f.u.X) * f.hu + math.abs(f.v.X) * f.hv
	local ez = math.abs(f.u.Z) * f.hu + math.abs(f.v.Z) * f.hv
	return ex, ez, (math.abs(f.normal.X) * ex + math.abs(f.normal.Z) * ez) / math.max(f.normal.Y, 0.05)
end

-- the box a change counts in for the jumps from a to b
local function zone(a, b)
	local p = Floors.nearest(a, b.c, 0)
	local q = Floors.nearest(b, p, 0)
	p = Floors.nearest(a, q, 0)
	local mid, far = (p + q) / 2, math.max(Known.FAR, Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude / 2 + Known.ASIDE)
	local ax, az, ay = reach(a)
	local bx, bz, by = reach(b)
	local s = Known.ASIDE
	return Vector3.new(math.max(math.min(a.c.X - ax, b.c.X - bx) - s, mid.X - far), math.min(a.c.Y - ay, b.c.Y - by) - Known.UNDER,
		math.max(math.min(a.c.Z - az, b.c.Z - bz) - s, mid.Z - far)),
		Vector3.new(math.min(math.max(a.c.X + ax, b.c.X + bx) + s, mid.X + far), math.max(a.c.Y + ay, b.c.Y + by) + Known.OVER,
		math.min(math.max(a.c.Z + az, b.c.Z + bz) + s, mid.Z + far))
end

local function key(f) return { c = f.c, hu = f.hu, hv = f.hv } end
local function same(k, f)
	return (k.c - f.c).Magnitude < Known.STILL and math.abs(k.hu - f.hu) < Known.STILL and math.abs(k.hv - f.hv) < Known.STILL
end

-- nothing near it changed since it was worked out (or since it was last asked)
function Known:valid(e)
	if e.n ~= self.n then
		for _, list in pairs(self.moved) do
			for i = #list, 1, -1 do
				local m = list[i]
				if m.n <= e.n then break end
				if meet(m.lo, m.hi, e.lo, e.hi) then return false end
			end
		end
		e.n = self.n
	end
	return true
end

-- what is known about the jumps from a to b: { step? (the recipe that lands), no? (what the recipes' misses said), found? (a
-- sampled one that lands), looks (how often it was sampled), near? (how close that came) }; nil when nothing (make: a new,
-- empty one)
function Known:entry(a, b, make)
	if not (a.part and b.part) then return nil end
	local row = self.pairs[a.part]
	local list = row and row[b.part]
	for i, e in ipairs(list or {}) do
		if same(e.a, a) and same(e.b, b) then
			if self:valid(e) then
				if e.more < (self.more or 1) then
					if e.looks < math.huge then e.looks, e.near = 0, nil end
					e.more = self.more
				end
				return e
			end
			table.remove(list, i)
			self.count = self.count - 1
			break
		end
	end
	if not make then return nil end
	if not row then row = {}; self.pairs[a.part] = row end
	if not list then list = {}; row[b.part] = list end
	local e = { a = key(a), b = key(b), n = self.n, looks = 0, more = self.more or 1 }
	e.lo, e.hi = zone(a, b)
	list[#list + 1] = e
	self.count = self.count + 1
	return e
end

-- the jumps known from platform a of this map: { { b, entry }, ... }
function Known:from(map, a)
	local out = {}
	for part, list in pairs(self.pairs[a.part] or {}) do
		for i = #list, 1, -1 do
			local e, b = list[i], nil
			if (e.step or e.found) and same(e.a, a) then
				for _, f in ipairs(map.pieces[part] or { map.byPart[part] or nil }) do if same(e.b, f) then b = f end end
			end
			if b and self:valid(e) then
				out[#out + 1] = { b = b, e = e }
			elseif b then
				table.remove(list, i)
				self.count = self.count - 1
			end
		end
	end
	return out
end

return Known
