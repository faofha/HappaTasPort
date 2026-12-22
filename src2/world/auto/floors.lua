-- ================================================================================================
--  AUTO COMPLETE: FLOORS  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): the
--  map the route search walks on. A floor is the walkable top of a part: of the part's three axes the most upright
--  one is "up" (a block stood on its side has its thin face on top), a wedge gives its slope. Its outline is the
--  top's rectangle seen from above: centre c, horizontal axes u / v, half extents hu / hv (an approximation for parts
--  tilted about two axes at once). Meshes and unions use their bounding box: a script can't read their collision
--  shape. Pure maths on part properties; Map reads the parts in a box.
--  floor = { part, c (the top's centre), u, v, hu, hv, y (c.Y), normal (the top's up), truss, round? (3.23: a standing
--  cylinder's top is the circle of this radius around c) }
-- ================================================================================================
local Floors = {}

local function level(vec)
	local h = Vector3.new(vec.X, 0, vec.Z)
	if h.Magnitude < 1e-6 then return Vector3.xAxis end
	return h.Unit
end
local function flatLen(vec) return Vector3.new(vec.X, 0, vec.Z).Magnitude end

-- (Roblox's wedge: the slope rises toward the part's back (+Z), its normal is up x Size.Z + look x Size.Y; measured
-- live in 3.22: a 4 x 4 x 8 wedge at y 302 is 300.5 at z -3 and 303.5 at z +3)
local function wedgeOf(part, cf, size)
	local normal = (cf.UpVector * size.Z + cf.LookVector * size.Y).Unit
	if normal.Y < 0 then normal = -normal end
	local r, l = cf.RightVector, cf.LookVector
	return { part = part, c = cf.Position, u = level(r), v = level(l), hu = size.X / 2 * flatLen(r),
		hv = size.Z / 2 * flatLen(l), y = cf.Position.Y, normal = normal, truss = false }
end

Floors.STRIP = 0.25 -- (a lying cylinder's floor: this share of its radius each side of the top line, ~14 degrees)
Floors.UPRIGHT = 10 -- (degrees from vertical a cylinder's axis may lean and still have a round top)

-- (Roblox's cylinder runs along its X axis, radius min(Size.Y, Size.Z) / 2: standing, a round top; lying, a strip
-- along the top line; leaning, nothing to stand on)
function Floors.cylinder(part, cf, size)
	local axis, r = cf.RightVector, math.min(size.Y, size.Z) / 2
	if math.abs(axis.Y) >= math.cos(math.rad(Floors.UPRIGHT)) then
		local up = axis.Y > 0 and axis or -axis
		local c = cf.Position + up * size.X / 2
		return { part = part, c = c, u = Vector3.xAxis, v = Vector3.zAxis, hu = r, hv = r, y = c.Y, normal = Vector3.yAxis,
			truss = false, round = r }
	end
	if math.abs(axis.Y) <= math.sin(math.rad(Floors.UPRIGHT)) then
		local c = cf.Position + Vector3.yAxis * r
		local u = level(axis)
		return { part = part, c = c, u = u, v = Vector3.new(-u.Z, 0, u.X), hu = size.X / 2 * flatLen(axis), hv = r * Floors.STRIP,
			y = c.Y, normal = Vector3.yAxis, truss = false }
	end
	return nil
end

-- the walkable top of part, nil if it has none (not CanCollide, a ball, or steeper than maxSlope degrees)
function Floors.of(part, maxSlope)
	-- (Terrain is a BasePart too, but its CFrame and Size say nothing about where its ground is)
	if part:IsA("Terrain") or not part.CanCollide then return nil end
	local isPart = part:IsA("Part")
	if isPart and part.Shape == Enum.PartType.Ball then return nil end
	local cf, size = part.CFrame, part.Size
	if isPart and part.Shape == Enum.PartType.Cylinder then return Floors.cylinder(part, cf, size) end
	if part:IsA("WedgePart") then return wedgeOf(part, cf, size) end
	local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
	local half = { size.X / 2, size.Y / 2, size.Z / 2 }
	local up = 1
	for i = 2, 3 do
		if math.abs(axes[i].Y) > math.abs(axes[up].Y) then up = i end
	end
	local n = axes[up]
	if n.Y < 0 then n = -n end
	if math.deg(math.acos(math.clamp(n.Y, -1, 1))) > (maxSlope or 89) + 1e-6 then return nil end
	local a, b = up % 3 + 1, (up + 1) % 3 + 1
	local c = cf.Position + n * half[up]
	return { part = part, c = c, u = level(axes[a]), v = level(axes[b]), hu = half[a] * flatLen(axes[a]),
		hv = half[b] * flatLen(axes[b]), y = c.Y, normal = n, truss = part:IsA("TrussPart"), th = half[up] * 2 * n.Y }
end

-- the top's height at (x, z)
function Floors.heightAt(f, x, z)
	local n, c = f.normal, f.c
	if n.Y >= 1 - 1e-9 then return f.y end
	return c.Y - (n.X * (x - c.X) + n.Z * (z - c.Z)) / n.Y
end

-- pos's X / Z within the outline shrunk by margin
function Floors.inside(f, pos, margin)
	local m = margin or 0
	local dx, dz = pos.X - f.c.X, pos.Z - f.c.Z
	if f.round then return dx * dx + dz * dz <= math.max(f.round - m, 0) ^ 2 + 1e-9 end
	return math.abs(dx * f.u.X + dz * f.u.Z) <= f.hu - m + 1e-9 and math.abs(dx * f.v.X + dz * f.v.Z) <= f.hv - m + 1e-9
end

-- the point of the outline shrunk by margin closest to pos, at the top's height
function Floors.nearest(f, pos, margin)
	local m = margin or 0
	if f.round then
		local d = Vector3.new(pos.X - f.c.X, 0, pos.Z - f.c.Z)
		local r = math.max(f.round - m, 0)
		if d.Magnitude > r then d = d.Unit * r end
		return Vector3.new(f.c.X + d.X, f.y, f.c.Z + d.Z)
	end
	local ru, rv = math.max(f.hu - m, 0), math.max(f.hv - m, 0)
	local dx, dz = pos.X - f.c.X, pos.Z - f.c.Z
	local a = math.clamp(dx * f.u.X + dz * f.u.Z, -ru, ru)
	local b = math.clamp(dx * f.v.X + dz * f.v.Z, -rv, rv)
	local x, z = f.c.X + f.u.X * a + f.v.X * b, f.c.Z + f.u.Z * a + f.v.Z * b
	return Vector3.new(x, Floors.heightAt(f, x, z), z)
end

-- the point of f's outline shrunk by margin closest to pos that is outside other's outline grown by clear (3.27: the
-- floor under a block standing on it is no takeoff, the floor under a tower no landing); nil when other covers all of f
function Floors.outside(f, other, pos, margin, clear)
	local o = { c = other.c, u = other.u, v = other.v, hu = other.hu + clear, hv = other.hv + clear,
		round = other.round and other.round + clear or nil }
	local cands = {}
	local dx, dz = pos.X - o.c.X, pos.Z - o.c.Z
	if o.round then
		local d = Vector3.new(dx, 0, dz)
		if d.Magnitude < 1e-6 then d = Vector3.xAxis end
		local w = o.c + d.Unit * (o.round + 0.01)
		cands[1] = Vector3.new(w.X, pos.Y, w.Z)
	else
		-- (across each side of the grown outline, straight from pos)
		local a, b = dx * o.u.X + dz * o.u.Z, dx * o.v.X + dz * o.v.Z
		for _, sgn in ipairs({ 1, -1 }) do
			local au, bv = sgn * (o.hu + 0.01), sgn * (o.hv + 0.01)
			cands[#cands + 1] = Vector3.new(o.c.X + o.u.X * au + o.v.X * b, pos.Y, o.c.Z + o.u.Z * au + o.v.Z * b)
			cands[#cands + 1] = Vector3.new(o.c.X + o.u.X * a + o.v.X * bv, pos.Y, o.c.Z + o.u.Z * a + o.v.Z * bv)
		end
	end
	-- (and a grid over f, for an f that other covers on the side pos is on)
	local m = margin or 0
	local ru, rv = math.max(f.hu - m, 0), math.max((f.round or f.hv) - m, 0)
	if f.round then ru = rv end
	for i = -4, 4 do
		for j = -4, 4 do
			cands[#cands + 1] = f.c + f.u * (ru * i / 4) + f.v * (rv * j / 4)
		end
	end
	local best, bestD = nil, math.huge
	for _, c in ipairs(cands) do
		local x = Floors.nearest(f, c, m)
		if not Floors.inside(o, x, -1e-3) then
			local d = Vector3.new(x.X - pos.X, 0, x.Z - pos.Z).Magnitude
			if d < bestD then best, bestD = x, d end
		end
	end
	return best
end

-- (separating axes of the two outlines: overlapping outlines have none)
local function apart(a, b, ax)
	local ca = a.c.X * ax.X + a.c.Z * ax.Z
		local cb = b.c.X * ax.X + b.c.Z * ax.Z
		local ra = a.hu * math.abs(a.u.X * ax.X + a.u.Z * ax.Z) + a.hv * math.abs(a.v.X * ax.X + a.v.Z * ax.Z)
		local rb = b.hu * math.abs(b.u.X * ax.X + b.u.Z * ax.Z) + b.hv * math.abs(b.v.X * ax.X + b.v.Z * ax.Z)
	return math.abs(ca - cb) > ra + rb + 1e-9
end
local function separated(a, b)
	return apart(a, b, a.u) or apart(a, b, a.v) or apart(a, b, b.u) or apart(a, b, b.v)
end

-- the horizontal distance between the two outlines (0 when they overlap): alternating nearest points
function Floors.gap(a, b)
	if not a.round and not b.round and not separated(a, b) then return 0 end
	local p = Floors.nearest(a, b.c, 0)
	local q = Floors.nearest(b, p, 0)
	for _ = 1, 6 do
		p = Floors.nearest(a, q, 0)
		q = Floors.nearest(b, p, 0)
	end
	return Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude
end

-- ------------------------------------------------------------------------------------------------ the map
local Map = {}
Map.__index = Map
Floors.Map = Map

-- exclude: instances whose parts never count (the character); maxSlope: degrees (default 89); avoid(part): true for a
-- part that is never a floor and that the route keeps away from (3.33: world/auto/danger), listed in map.hazards
function Map.new(exclude, maxSlope, avoid)
	local ex = {}
	for _, i in ipairs(exclude or {}) do ex[#ex + 1] = i end
	if workspace.CurrentCamera then ex[#ex + 1] = workspace.CurrentCamera end
	local o = OverlapParams.new()
	o.FilterType = Enum.RaycastFilterType.Exclude
	o.FilterDescendantsInstances = ex
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = ex
	p.RespectCanCollide = true
	return setmetatable({ floors = {}, byPart = {}, grid = {}, overlap = o, ray = p, maxSlope = maxSlope or 89, avoid = avoid,
		hazards = {} }, Map)
end

Map.CELL = 16 -- (studs: the grid the floors are filed in, so a floor's neighbours are found without a pass over all)
Map.TILE = 256 -- (studs: a scan reads its box in tiles this wide, giving the frame back between them)

-- (the outline's horizontal reach from its centre)
local function extent(f)
	return math.abs(f.u.X) * f.hu + math.abs(f.v.X) * f.hv, math.abs(f.u.Z) * f.hu + math.abs(f.v.Z) * f.hv
end
local function cellsOf(f, pad, fn)
	local ex, ez = extent(f)
	local c = Map.CELL
	for i = math.floor((f.c.X - ex - pad) / c), math.floor((f.c.X + ex + pad) / c) do
		for j = math.floor((f.c.Z - ez - pad) / c), math.floor((f.c.Z + ez + pad) / c) do
			fn(i .. "," .. j)
		end
	end
end

-- files floor f in the map
function Map:add(f)
	self.floors[#self.floors + 1] = f
	cellsOf(f, 0, function(k)
		local list = self.grid[k]
		if not list then list = {}; self.grid[k] = list end
		list[#list + 1] = f
	end)
end

-- the floors whose outlines may be within `dist` studs of f's (f itself too), each once
function Map:near(f, dist)
	local out, seen = {}, {}
	cellsOf(f, dist, function(k)
		local list = self.grid[k]
		if list then
			for _, g in ipairs(list) do
				if not seen[g] then seen[g] = true; out[#out + 1] = g end
			end
		end
	end)
	return out
end

-- reads the parts in the box lo .. hi (new ones join, known ones are kept); yields through slice like Sim.run
function Map:scan(lo, hi, slice)
	local x0, x1 = math.min(lo.X, hi.X), math.max(lo.X, hi.X)
	local z0, z1 = math.min(lo.Z, hi.Z), math.max(lo.Z, hi.Z)
	local y0, y1 = math.min(lo.Y, hi.Y), math.max(lo.Y, hi.Y)
	local T = Map.TILE
	local x = x0
	while x < x1 do
		local z = z0
		while z < z1 do
			local tlo = Vector3.new(x, y0, z)
			local thi = Vector3.new(math.min(x + T, x1), y1, math.min(z + T, z1))
			local parts = workspace:GetPartBoundsInBox(CFrame.new((tlo + thi) / 2), thi - tlo, self.overlap)
			for _, part in ipairs(parts) do
				if self.byPart[part] == nil and part.Name ~= "HappaTASIgnore" and self.avoid and self.avoid(part) then
					self.byPart[part] = false
					self.hazards[#self.hazards + 1] = part
				elseif self.byPart[part] == nil and part.Name ~= "HappaTASIgnore" then
					local f = Floors.of(part, self.maxSlope)
					self.byPart[part] = f or false
					if f then self:add(f) end
				end
				if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			z = z + T
		end
		x = x + T
	end
end

-- (3.27: ladders of plain parts. Rungs = floors stacked over each other with a space between each and the next that
-- Roblox's ladder rule (world/trajectory/sense, Sense.ladderRule) can see: at least one of its rays (1/7 stud), fewer
-- than 18. Three or more make a ladder; the sim decides whether it really climbs. A ladder leads to the floors beside
-- its top (b.ladders): from LEAD_BELOW under its top rung to LEAD_ABOVE over it, within LEAD_GAP studs)
Map.RUNG_SPACE_MIN, Map.RUNG_SPACE_MAX, Map.LADDER_RUNGS = 1 / 7, 17 / 7, 3
Map.LEAD_BELOW, Map.LEAD_ABOVE, Map.LEAD_GAP = 3, 1.2, 2
Map.CAP_GAP = 0.1 -- (3.38: studs between a truss's top and the bottom of a block standing on it)

-- the ladders among the floors (worked out once): { c, u, v, hu, hv, y (the top rung's top), lo (the lowest rung's),
-- normal, ladder = true, rungs }
function Map:findLadders()
	if self.ladderList then return self.ladderList end
	local list, used = {}, {}
	local cands = {}
	for _, f in ipairs(self.floors) do
		if f.th and not f.truss and not f.round then cands[#cands + 1] = f end
	end
	table.sort(cands, function(x, y) return x.y < y.y end)
	for _, f in ipairs(cands) do
		if not used[f] then
			local chain, cur = { f }, f
			while true do
				local nxt = nil
				for _, g in ipairs(self:near(cur, 0)) do
					if g ~= cur and g.th and not g.truss and not g.round and not used[g] and Floors.gap(cur, g) <= 0 then
						local space = (g.y - g.th) - cur.y
						if space >= Map.RUNG_SPACE_MIN - 1e-6 and space <= Map.RUNG_SPACE_MAX + 1e-6 and (not nxt or g.y < nxt.y) then nxt = g end
					end
				end
				if not nxt then break end
				chain[#chain + 1] = nxt
				cur = nxt
			end
			if #chain >= Map.LADDER_RUNGS then
				local set = {}
				for _, g in ipairs(chain) do used[g], set[g] = true, true end
				local t = chain[#chain]
				local L = { c = t.c, u = t.u, v = t.v, hu = t.hu, hv = t.hv, y = t.y, lo = chain[1].y, normal = Vector3.yAxis,
					ladder = true, rungs = chain, part = t.part }
				list[#list + 1] = L
				for _, b in ipairs(self:near(L, Map.LEAD_GAP)) do
					if not set[b] and b.y >= L.y - Map.LEAD_BELOW and b.y <= L.y + Map.LEAD_ABOVE and Floors.gap(L, b) <= Map.LEAD_GAP then
						b.ladders = b.ladders or {}
						b.ladders[#b.ladders + 1] = L
					end
				end
			end
		end
	end
	-- (3.38: a block standing on a truss's top: the truss leads to the block (b.onTruss), its own top is covered)
	for _, t in ipairs(self.floors) do
		if t.truss then
			for _, g in ipairs(self:near(t, 0)) do
				if g ~= t and not g.truss and g.th and math.abs((g.y - g.th) - t.y) <= Map.CAP_GAP and Floors.gap(t, g) <= 0 then
					g.onTruss, t.covered = t, true
				end
			end
		end
	end
	self.ladderList = list
	return list
end

-- the floor a part makes (nil: not a floor). (The part stood on counts even when it looks deadly: the character is
-- on it already)
function Map:floorOf(part)
	if not part then return nil end
	local f = self.byPart[part]
	if f == nil then
		f = Floors.of(part, self.maxSlope) or false
		self.byPart[part] = f
		if f then self:add(f) end
	end
	return f or nil
end

-- the floor of the part a ray straight down from pos hits within `below` studs (nil: none, or not a floor)
function Map:floorUnder(pos, below)
	local r = workspace:Raycast(pos, Vector3.new(0, -below, 0), self.ray)
	return r and self:floorOf(r.Instance)
end

-- (3.44) the floor the character stands on, found as Roblox's humanoid finds it: the standing rays (Sense.floor: 5 along
-- the torso's front-back line, then its 4 corners) from the root. With the root past a part's edge the middle ray
-- misses but a corner still holds the character up, so that part is the floor. Hits that aren't floors (a
-- slope too steep) are skipped. -> floor, the sensor's floor height (nil: no ray found a floor)
function Map:floorStanding(cf, torso, legs, hip, sense)
	local tried = {}
	local world = { ray = function(o, d)
		local r = workspace:Raycast(o, d, self.ray)
		if not r then return nil end
		return { pos = r.Position, normal = r.Normal, part = r.Instance }
	end }
	local f = sense.floor(world, cf.Position, cf, torso, 1, true, 0, 0, nil, legs, hip)
	if f.found then
		local fl = self:floorOf(f.part)
		if fl then return fl, f.y end
		tried[f.part] = true
	end
	-- (the sensor's own pick isn't a floor: any other part its rays hit that is)
	local rays = sense.floorRays(cf, cf.Position, torso, 1)
	local down = Vector3.new(0, -sense.rayLength(1, true, 0, legs, hip), 0)
	for _, list in ipairs({ rays.round1, rays.round2 }) do
		for _, o in ipairs(list) do
			local h = world.ray(o, down)
			if h and not tried[h.part] then
				tried[h.part] = true
				local fl = self:floorOf(h.part)
				if fl then return fl, h.pos.Y end
			end
		end
	end
	return nil
end

return Floors
