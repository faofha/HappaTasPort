-- ================================================================================================
--  AUTO COMPLETE: THE WAY AHEAD  (TASpectrum world, 3.5): how long it still is from anywhere to the target. A tower winds
--  round: the platform nearest the target in a straight line is hardly ever the one to go to next. Every platform gets
--  fixed standing spots (its middle, the middles of its edges and its corners, more along long edges). Platforms the
--  character may get between are chained without testing the jump, and from the target back every spot gets the seconds
--  left on the shortest chain. The route search (world/auto/route) heads down that way and tests the real jumps; one that
--  can't be made counts longer from then on (world/auto/known keeps what came of them), so the way goes round it.
--  Where no chain gets to the target (its platform isn't loaded, or a move this map doesn't know), a straight line there
--  counts FLY times: the way then leads to the platform of the chain that is nearest to it.
--  A truss nobody can stand on (a block over its top) is part of a chain too: one can climb it and jump off its side.
-- ================================================================================================
local Floors = import("world/auto/floors")
local Moves = import("world/auto/moves")
local Sampler = import("world/auto/sampler")

local Way = {}
Way.__index = Way
Way.INSET = 1 -- (studs from the edge a spot stands)
Way.EVERY, Way.MOST = 12, 4 -- (studs between the spots along an edge, and how many at most from its middle to a corner)
Way.FAR = 12 -- (a jump's takeoff this many studs from every spot of a big platform becomes one of them)
Way.DROP = 70 -- (studs a fall on the way may be deep)
Way.FLY = 100
Way.SETTLE = 0.1 -- (seconds: a spot's time that gets better by less isn't handed on)
Way.CLIMB = 11.2 -- (studs a second up a truss)
Way.HANG = 5 -- (studs under the block on a truss's top the feet of a climber end)
Way.LINKS, Way.FALLS = 40, 10 -- (moves onto one platform kept, the quickest; and of them falls from higher than a jump: in a
-- tall tower 40 of them from 67 studs up left no room for the climb from below. As many of the least deep ones are kept too:
-- a lamp of 40 little parts over a platform left no room for the jump down onto it, in a tower that goes down)
Way.CELL, Way.TALL, Way.BIG = 16, 24, 128 -- (studs: the cells the platforms are filed in; wider ones are looked at every time)
-- (seconds a move counts longer: a long jump, one only sampling makes, a platform right over the other, off or onto the side of
-- a truss, up a wall by a wallhop, something in the straight way, no recipe made it, looked for once in vain (AGAIN times as much
-- each further time) and each stud the closest try missed by, missed in the game: its usual ways, all)
Way.DOUBT = { long = 0.7, sampled = 3, over = 1.5, hang = 3, hop = 8, blocked = 2, no = 4, look = 12, near = 1, missed = 4, barred = 60 }
Way.AGAIN = 5
Way.MARGIN = 150 -- (studs round the start and the target the map takes in, a leg's box: LEG_MARGIN round its platforms)
Way.LEG_MARGIN = 60
Way.GOAL_NEAR = 12 -- (studs from the target the platform it belongs to may be)
Way.HARM = 2.4 -- (seconds a point of health a landing costs counts: Route.HARM x Route.TOUCHES)

-- ------------------------------------------------------------------------------------------------ the fixed spots
local function along(half)
	local e = half - Way.INSET
	if e <= 0.5 then return { 0 } end
	local n = math.clamp(math.ceil(e / Way.EVERY), 1, Way.MOST)
	local out = {}
	for i = -n, n do out[#out + 1] = e * i / n end
	return out
end

-- the standing spots of a platform, the middle first
function Way.spots(f)
	local out = { f.c }
	local function add(a, b)
		local x, z = f.c.X + f.u.X * a + f.v.X * b, f.c.Z + f.u.Z * a + f.v.Z * b
		out[#out + 1] = Vector3.new(x, Floors.heightAt(f, x, z), z)
	end
	if f.round then
		local r = f.round - Way.INSET
		if r > 0.5 then for i = 0, 7 do add(r * math.cos(i * math.pi / 4), r * math.sin(i * math.pi / 4)) end end
		return out
	end
	local us, vs = along(f.hu), along(f.hv)
	for i, a in ipairs(us) do
		for j, b in ipairs(vs) do
			if (a ~= 0 or b ~= 0) and (i == 1 or i == #us or j == 1 or j == #vs) then add(a, b) end
		end
	end
	return out
end

-- ------------------------------------------------------------------------------------------------ a heap of { key, floor }
local function push(h, key, f)
	local i = #h + 1
	while i > 1 do
		local p = math.floor(i / 2)
		if h[p][1] <= key then break end
		h[i] = h[p]
		i = p
	end
	h[i] = { key, f }
end
local function pop(h)
	local top, last = h[1], table.remove(h)
	local n = #h
	if n > 0 then
		local i = 1
		while true do
			local m = 2 * i
			if m > n then break end
			if m < n and h[m + 1][1] < h[m][1] then m = m + 1 end
			if h[m][1] >= last[1] then break end
			h[i] = h[m]
			i = m
		end
		h[i] = last
	end
	return top
end

-- ------------------------------------------------------------------------------------------------ the map
-- map: the floors (world/auto/floors); goal: the one the target is on (nil when it isn't known), target: the spot;
-- opts: known (world/auto/known), barred (Route's)
function Way.new(map, body, goal, target, world, opts)
	local self = setmetatable({ map = map, body = body, goal = goal, target = target, world = world, opts = opts or {},
		ws = math.max(body.walkSpeed or 16, 1e-3), at = {}, links = {}, out = {}, val = {}, via = {}, roomy = {}, lifts = {},
		same = setmetatable({}, { __mode = "k" }) }, Way)
	self.top = Sampler.top(body)
	self.hop = Moves.hopRise(body)
	self.over = Sampler.reach(-Way.DROP, body)
	return self
end

-- the way to a target: over the platforms of everything round the start and it. map: an empty one (Floors.Map.new)
function Way.far(map, body, from, target, world, opts, slice)
	local m = Vector3.new(Way.MARGIN, Way.MARGIN, Way.MARGIN)
	map:scan(Vector3.new(math.min(from.X, target.X), math.min(from.Y, target.Y), math.min(from.Z, target.Z)) - m,
		Vector3.new(math.max(from.X, target.X), math.max(from.Y, target.Y), math.max(from.Z, target.Z)) + m, slice, from)
	map:split(slice)
	map:findLadders(true)
	return Way.new(map, body, map:floorAt(target, Way.GOAL_NEAR, slice), target, world, opts)
end

-- (studs up a jump gets onto b at most)
function Way:lift(b)
	local up = self.lifts[b]
	if not up then up = Sampler.lift(b, self.body); self.lifts[b] = up end
	return up
end

-- (a floor's spots as numbers: { x = {}, z = {}, p = the points })
function Way:spotsOf(f)
	local s = self.at[f]
	if not s then
		s = { x = {}, z = {}, p = Way.spots(f) }
		for i, p in ipairs(s.p) do s.x[i], s.z[i] = p.X, p.Z end
		self.at[f] = s
	end
	return s
end

-- ---- the platforms by cells (Floors.Map's grid is flat: in a tower it gives those of every height)
local function cellKey(i, j, k) return (i * 4096 + j) * 4096 + k end
local function box(f)
	return math.abs(f.u.X) * f.hu + math.abs(f.v.X) * f.hv, math.abs(f.u.Z) * f.hu + math.abs(f.v.Z) * f.hv
end

-- files the map's floors
function Way:file()
	if self.filed then return end
	self.filed, self.cells, self.big, self.trusses = true, {}, {}, {}
	-- (ladders of bars with a block over them: as such trusses)
	self.bars = {}
	for _, L in ipairs(self.map.ladderList or {}) do
		local t = Floors.bars(L)
		if t then self.bars[#self.bars + 1], self.trusses[#self.trusses + 1] = t, t end
	end
	local C, T = Way.CELL, Way.TALL
	for _, f in ipairs(self.map.floors) do
		if self:hangs(f) then self.trusses[#self.trusses + 1] = f end
		local ex, ez = box(f)
		if math.max(ex, ez) * 2 > Way.BIG then
			self.big[#self.big + 1] = f
		else
			local k = math.floor(f.y / T)
			for i = math.floor((f.c.X - ex) / C), math.floor((f.c.X + ex) / C) do
				for j = math.floor((f.c.Z - ez) / C), math.floor((f.c.Z + ez) / C) do
					local key = cellKey(i, j, k)
					local list = self.cells[key]
					if not list then list = {}; self.cells[key] = list end
					list[#list + 1] = f
				end
			end
		end
	end
end

-- parts that came into the box lo .. hi since (a game that streams its parts in): their platforms join. true when there
-- were any (then solve again)
function Way:grow(lo, hi, slice)
	local map = self.map
	local had = #map.floors
	map:scan(lo, hi, slice)
	if #map.floors == had then return false end
	map:split(slice)
	map:findLadders(true)
	self.goal = map:floorAt(self.target, Way.GOAL_NEAR, slice) or self.goal
	self.filed, self.links, self.out, self.at = nil, {}, {}, {}
	self.same = setmetatable({}, { __mode = "k" })
	return true
end

-- is there room to stand on it? (the target's platform: the user says so)
function Way:stands(f)
	if f == self.goal or not self.world then return true end
	local r = self.roomy[f]
	if r == nil then
		r = not f.covered and not f.rung and Sampler.room(f, self.body, self.world)
		self.roomy[f] = r
	end
	return r
end
-- a truss one can only hang on
function Way:hangs(f) return f.plain or f.truss and not self:stands(f) end

-- the floors that may be within `dist` studs of b, their tops from lo to hi
function Way:near(b, dist, lo, hi)
	local out = {}
	local ex, ez = box(b)
	if math.max(ex, ez) * 2 > Way.BIG then
		for _, f in ipairs(self.map.floors) do if f.y >= lo and f.y <= hi then out[#out + 1] = f end end
		return out
	end
	local C, T = Way.CELL, Way.TALL
	local seen = {}
	for _, f in ipairs(self.big) do if f.y >= lo and f.y <= hi then out[#out + 1] = f end end
	for i = math.floor((b.c.X - ex - dist) / C), math.floor((b.c.X + ex + dist) / C) do
		for j = math.floor((b.c.Z - ez - dist) / C), math.floor((b.c.Z + ez + dist) / C) do
			for k = math.floor(lo / T), math.floor(hi / T) do
				for _, f in ipairs(self.cells[cellKey(i, j, k)] or {}) do
					if not seen[f] and f.y >= lo and f.y <= hi then
						seen[f] = true
						out[#out + 1] = f
					end
				end
			end
		end
	end
	return out
end

local function clampIn(h, x) return math.max(-h, math.min(h, x)) end

-- the studs between two outlines and the two nearest points (INSET inside, where there is room)
local function between(a, b)
	local I = Way.INSET
	local hu, hv = Floors.halves(a, b)
	if hu then
		-- (b's sides run along a's: in a's own axes)
		local ux, uz, vx, vz = a.u.X, a.u.Z, a.v.X, a.v.Z
		local x, z = b.c.X - a.c.X, b.c.Z - a.c.Z
		local du, dv = x * ux + z * uz, x * vx + z * vz
		local gu, gv = math.max(0, math.abs(du) - a.hu - hu), math.max(0, math.abs(dv) - a.hv - hv)
		local iu, iv = math.max(a.hu - I, 0), math.max(a.hv - I, 0)
		local ju, jv = math.max(hu - I, 0), math.max(hv - I, 0)
		local pu, pv = clampIn(iu, du), clampIn(iv, dv)
		local qu, qv = du + clampIn(ju, pu - du), dv + clampIn(jv, pv - dv)
		pu, pv = clampIn(iu, qu), clampIn(iv, qv)
		return math.sqrt(gu * gu + gv * gv), a.c.X + ux * pu + vx * pv, a.c.Z + uz * pu + vz * pv, a.c.X + ux * qu + vx * qv,
			a.c.Z + uz * qu + vz * qv
	end
	local p = Floors.nearest(a, b.c, I)
	local q = Floors.nearest(b, p, I)
	p = Floors.nearest(a, q, I)
	return Floors.gap(a, b), p.X, p.Z, q.X, q.Z
end

-- what stands in the straight way (up from the takeoff, across, down to the landing)?
local function blocked(self, l)
	local ray = self.world and self.world.ray
	if not ray then return false end
	local a, b = l.a, l.b
	local ya, yb = l.ya, l.yb
	local top = math.max(ya, yb) + 3.5
	local p, q = Vector3.new(l.px, top, l.pz), Vector3.new(l.qx, top, l.qz)
	local function hit(from, to)
		local d = to - from
		if d.Magnitude < 0.1 then return false end
		local h = ray(from, d, 0)
		return h ~= nil and h.part ~= a.part and h.part ~= b.part
	end
	return hit(Vector3.new(l.px, ya + 1, l.pz), p) or hit(p, q) or hit(q, Vector3.new(l.qx, yb + 0.5, l.qz))
end

-- (the lowest part of a truss)
local function foot(t) return t.y - (t.th or 0) end

-- the seconds a move from a to b may take and what it counts longer for being in doubt, nil when there can't be one. gap,
-- rise: between them; d: studs from the takeoff to the landing
local function seconds(self, a, b, gap, rise, d)
	local body, ws, D = self.body, self.ws, Way.DOUBT
	local g = body.gravity or 196.2
	local up = self.top
	if self:hangs(b) then
		-- (onto the side of a truss nobody can stand on: caught while the character passes it)
		if foot(b) - a.y > up or gap > Sampler.reach(math.min(0, foot(b) - a.y), body) then return nil end
		return d / ws + 0.5, D.hang
	end
	if self:hangs(a) then
		-- (off its side, from wherever on it is best)
		local from = math.max(foot(a), a.y - Way.HANG)
		local r = b.y - math.min(from, math.max(foot(a), b.y))
		if r > self:lift(b) or gap > Sampler.reach(math.min(0, r), body) then return nil end
		return d / ws + 0.7 + (a.th or 0) / 2 / Way.CLIMB, D.hang
	end
	if gap <= 0.5 and math.abs(rise) <= Moves.STEP_UP then return d / ws, 0 end
	-- (a truss or a ladder up to it: near enough, and its foot within a jump)
	if rise > Moves.STEP_UP then
		local t = b.truss and b or b.onTruss
		if t and foot(t) - a.y <= up and Floors.gap(a, t) <= Moves.reach(body, 0) then return d / ws + rise / Way.CLIMB, D.long end
		for _, L in ipairs(b.ladders or {}) do
			if L.lo - a.y <= up and L.y > a.y and Floors.gap(a, L) <= Moves.reach(body, 0) then return d / ws + rise / Way.CLIMB, D.long end
		end
	end
	local lift = self:lift(b)
	if rise > lift and rise <= self.hop and gap <= Moves.HOP_GAP then return d / ws + 1, D.hop end
	if rise > lift or gap > Sampler.reach(rise, body) then return nil end
	local time, doubt = nil, 0
	if rise < -Moves.STEP_UP then
		time = math.max(math.sqrt(-2 * rise / g), d / ws) + 0.1
		if gap > Moves.fallReach(body, -rise) then doubt = D.long end
	else
		time = math.max(0.45, d / ws) + 0.25
		local r = Moves.reach(body, rise)
		if r <= 0 or gap > r then doubt = (r > 0 and gap <= Moves.longReach(body, rise)) and D.long or D.sampled end
	end
	if gap <= 0 then doubt = doubt + D.over end
	return time, doubt
end

-- the moves that end on b: { a, b, px, pz (takeoff), qx, qz (landing), time, doubt, cost }
function Way:into(b)
	local list = self.links[b]
	if list then return list end
	list = {}
	self.links[b] = list
	local hang = self:hangs(b)
	if not hang and not self:stands(b) then return list end
	-- (how far down one can come from: a jump, or up to the foot of a truss or a ladder)
	local low = b.y - math.max(self:lift(b), self.hop)
	local t = b.truss and b or b.onTruss
	if t then low = math.min(low, foot(t) - self.top) end
	for _, L in ipairs(b.ladders or {}) do low = math.min(low, L.lo - self.top) end
	local function add(a)
		if a == b then return end
		local rise = b.y - a.y
		if a.normal.Y < 1 - 1e-9 or b.normal.Y < 1 - 1e-9 then rise = Floors.rise(a, b) end
		local gap, px, pz, qx, qz = between(a, b)
		local d = math.sqrt((qx - px) ^ 2 + (qz - pz) ^ 2)
		local time, doubt = seconds(self, a, b, gap, rise, d)
		if not time then return end
		local l = { a = a, b = b, px = px, pz = pz, qx = qx, qz = qz, time = time, doubt = doubt,
			ya = self:hangs(a) and math.clamp(b.y, foot(a), a.y) or a.y, yb = hang and math.clamp(a.y, foot(b), b.y) or b.y }
		self:price(l)
		list[#list + 1] = l
	end
	for _, a in ipairs(self:near(b, self.over, low, b.y + Way.DROP)) do
		if self:stands(a) then add(a) end
	end
	for _, h in ipairs(self.trusses) do
		if b.y >= foot(h) - Way.DROP and b.y <= h.y + self:lift(b) then add(h) end
	end
	if #list > Way.LINKS then
		table.sort(list, function(x, y) return x.cost < y.cost end)
		local keep, falls, over = {}, 0, {}
		for _, l in ipairs(list) do
			local fall = l.a.y - b.y > self.top
			if fall then falls = falls + 1 end
			if fall and falls > Way.FALLS then over[#over + 1] = l elseif #keep < Way.LINKS then keep[#keep + 1] = l end
		end
		table.sort(over, function(x, y) return x.a.y < y.a.y or x.a.y == y.a.y and x.cost < y.cost end)
		for i = 1, math.min(Way.FALLS, #over) do keep[#keep + 1] = over[i] end
		list = keep
		self.links[b] = list
	end
	for _, l in ipairs(list) do
		local from = self.out[l.a]
		if not from then from = {}; self.out[l.a] = from end
		from[#from + 1] = l
	end
	return list
end

-- a move's cost with what is known about it
function Way:price(l)
	local a, b, D = l.a, l.b, Way.DOUBT
	local level = self.opts.barred and self.opts.barred(a, b) or 0
	local e = self.opts.known and self.opts.known:entry(a, b)
	local harm = (b.harm or 0) * Way.HARM
	local cost = l.time + harm
	local vain = (l.vain or 0) + (e and e.looks or 0)
	if e and (e.step or e.found) then
		cost, vain = (e.step or e.found).time + harm + 0.25, l.vain or 0
	elseif vain == 0 then
		cost = cost + l.doubt + ((e and e.no) and D.no or 0) + (l.blocked and D.blocked or 0)
	else
		cost = cost + l.doubt + D.no + D.near * math.min(e and e.near or 0, 10)
	end
	if vain > 0 then cost = vain == math.huge and vain or cost + D.look * Way.AGAIN ^ (math.min(vain, 4) - 1) end
	l.cost = cost + (level >= 2 and D.barred or level == 1 and D.missed or 0)
end

-- a move of the way that turned out to be none (nothing would even try it, or it can't be used from where the character
-- comes): counts as looked for in vain
function Way:none(l)
	l.vain = (l.vain or 0) + 1
	self:price(l)
end

-- the seconds left at the point (x, z) of f: over its spots
local function leftAt(self, f, x, z)
	local s, val, ws = self.at[f], self.val[f], self.ws
	local best, at = math.huge, nil
	for i, sx in ipairs(s.x) do
		local dx, dz = sx - x, s.z[i] - z
		local v = math.sqrt(dx * dx + dz * dz) / ws + val[i]
		if v < best then best, at = v, i end
	end
	return best, at
end

-- works the seconds left out, from the target back (again: with what is known by now)
function Way:solve(slice)
	self:file()
	for _, list in pairs(self.links) do
		for _, l in ipairs(list) do self:price(l) end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	local heap, dirty, ws = {}, {}, self.ws
	local val, via = {}, {}
	self.val, self.via, self.pops = val, via, 0
	local t = self.target
	local function add(f)
		local s = self:spotsOf(f)
		local v, best = {}, math.huge
		for i, p in ipairs(s.p) do
			if f == self.goal then
				v[i] = math.sqrt((p.X - t.X) ^ 2 + (p.Z - t.Z) ^ 2) / ws
			else
				v[i] = Way.FLY * (p - t).Magnitude / ws
			end
			best = math.min(best, v[i])
		end
		val[f], via[f], dirty[f] = v, {}, true
		push(heap, best, f)
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	for _, f in ipairs(self.map.floors) do add(f) end
	for _, f in ipairs(self.bars) do add(f) end
	while #heap > 0 do
		local b = pop(heap)[2]
		if dirty[b] then
			dirty[b] = nil
			self.pops = self.pops + 1
			for _, l in ipairs(self:into(b)) do
				local a = l.a
				local va, ga, sa = val[a], via[a], self.at[a]
				local c = leftAt(self, b, l.qx, l.qz)
				if c + l.cost < va[1] + math.sqrt((sa.x[1] - l.px) ^ 2 + (sa.z[1] - l.pz) ^ 2) / ws then
					if l.blocked == nil then
						l.blocked = blocked(self, l)
						if l.blocked then self:price(l) end
					end
					c = c + l.cost
					local best, near = math.huge, math.huge
					for i, sx in ipairs(sa.x) do
						local d = math.sqrt((sx - l.px) ^ 2 + (sa.z[i] - l.pz) ^ 2)
						near = math.min(near, d)
						local x = c + d / ws
						if x < va[i] - Way.SETTLE then va[i], ga[i] = x, l; best = math.min(best, x) end
					end
					if near > Way.FAR then
						local i = #sa.x + 1
						sa.x[i], sa.z[i], sa.p[i] = l.px, l.pz, Vector3.new(l.px, Floors.heightAt(a, l.px, l.pz), l.pz)
						va[i], ga[i] = c, l
						best = math.min(best, c)
					end
					if best < math.huge then dirty[a] = true; push(heap, best, a) end
				end
				if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			end
		end
	end
end

-- this map's floor for a floor of another map (every plan makes its own): the same part, nearest its middle
function Way:find(f)
	if self.val[f] then return f end
	local w = self.same[f]
	if w == nil then
		if f.plain then
			for _, t in ipairs(self.bars or {}) do if t.part == f.part then w = t end end
		end
		w = w or f.part and self.map:pieceAt(self.map.byPart[f.part] or nil, f.c) or false
		if w and not self.val[w] then w = false end
		self.same[f] = w
	end
	return w or nil
end

-- the seconds left from pos on f
function Way:left(f, pos)
	local w = self:find(f)
	if not w then return Way.FLY * (pos - self.target).Magnitude / self.ws end
	if w == self.goal then return math.sqrt((pos.X - self.target.X) ^ 2 + (pos.Z - self.target.Z) ^ 2) / self.ws end
	return (leftAt(self, w, pos.X, pos.Z))
end

Way.PROGRESS, Way.PROGRESS_TIME = 5, 0.3
-- does getting from the spot from (on floor f0) to pos (on f) bring one on? By the seconds left; where the way ends only the
-- straight line is known: PROGRESS studs of it
function Way:nearer(f0, from, f, pos)
	if self:ends(f, pos) then return (from - self.target).Magnitude - (pos - self.target).Magnitude >= Way.PROGRESS end
	return self:left(f0, from) - self:left(f, pos) >= Way.PROGRESS_TIME
end

-- does the way end on f (from pos on it): no platform of the map is nearer to the target?
function Way:ends(f, pos)
	local w = self:find(f)
	if not w then return true end
	if w == self.goal then return false end
	local _, i = leftAt(self, w, pos.X, pos.Z)
	return self.via[w][i] == nil
end

-- the next leg of the way from pos on f, about `time` seconds and `dist` studs of it at most: { lo, hi (the box round it),
-- floor, at (its last platform and where one lands on it; nil when no move leads on), gain (the seconds of the way it
-- covers), last (that is the target's platform) }
function Way:leg(f, pos, time, dist)
	local lo, hi, from = pos, pos, self:left(f, pos)
	local leg = {}
	local function take(x, y, z)
		lo = Vector3.new(math.min(lo.X, x), math.min(lo.Y, y), math.min(lo.Z, z))
		hi = Vector3.new(math.max(hi.X, x), math.max(hi.Y, y), math.max(hi.Z, z))
	end
	if self:find(f) == self.goal and self.goal then
		leg.floor, leg.at, leg.last = self.goal, self.target, true
		take(self.target.X, self.target.Y, self.target.Z)
	end
	for _, l in ipairs((self:ahead(f, pos, 200))) do
		local at = Vector3.new(l.qx, l.yb, l.qz)
		local gain = from - self:left(l.b, at)
		if leg.floor and (gain > time or (at - pos).Magnitude > dist) then break end
		take(l.px, l.ya, l.pz)
		take(at.X, at.Y, at.Z)
		if self:stands(l.b) then leg.floor, leg.at, leg.gain, leg.last = l.b, at, gain, l.b == self.goal end
	end
	local m = Vector3.new(Way.LEG_MARGIN, Way.LEG_MARGIN, Way.LEG_MARGIN)
	leg.lo, leg.hi = lo - m, hi + m
	return leg
end

-- the next `most` moves of the way from pos on f, and whether they get to the target
function Way:ahead(f, pos, most)
	local out, x, z = {}, pos.X, pos.Z
	f = self:find(f)
	while f and f ~= self.goal and #out < (most or 1000) do
		local _, i = leftAt(self, f, x, z)
		local l = i and self.via[f][i]
		if not l then return out, false end
		out[#out + 1] = l
		f, x, z = l.b, l.qx, l.qz
	end
	return out, f ~= nil and f == self.goal
end

return Way
