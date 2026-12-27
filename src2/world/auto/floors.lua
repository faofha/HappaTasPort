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
-- (3.5: the face that points up, however it is turned: the slope, its bottom, its back, or one of its two sides, of which
-- the biggest rectangle in the triangle counts; before, a wedge on its side or upside down had a slope that isn't there)
local function wedgeOf(part, cf, size, maxSlope)
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local X, Y, Z = size.X / 2, size.Y / 2, size.Z / 2
	local pos = cf.Position
	local best, face = nil, nil
	local function try(n, c, a, ha, b, hb)
		if not best or n.Y > best + 1e-6 then best, face = n.Y, { n, c, a, ha, b, hb } end
	end
	try((u * size.Z + l * size.Y).Unit, pos, r, X, (l * size.Z - u * size.Y).Unit, math.sqrt(Y * Y + Z * Z))
	try(-u, pos - u * Y, r, X, l, Z)
	try(-l, pos - l * Z, r, X, u, Y)
	for _, s in ipairs({ r, -r }) do try(s, pos + s * X - u * Y / 2 - l * Z / 2, u, Y / 2, l, Z / 2) end
	if math.deg(math.acos(math.clamp(best, -1, 1))) > (maxSlope or 89) + 1e-6 then return nil end
	local n, c, a, ha, b, hb = table.unpack(face)
	return { part = part, c = c, u = level(a), v = level(b), hu = ha * flatLen(a), hv = hb * flatLen(b), y = c.Y, normal = n, truss = false }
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
	-- (3.5: a Part whose Shape is Wedge too: it was taken for a block)
	if part:IsA("WedgePart") or (isPart and part.Shape == Enum.PartType.Wedge) then return wedgeOf(part, cf, size, maxSlope) end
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
		hv = half[b] * flatLen(axes[b]), y = c.Y, normal = n, truss = part:IsA("TrussPart"), th = half[up] * 2 * n.Y,
		u3 = axes[a], v3 = axes[b], h3u = half[a], h3v = half[b] } -- (3.5: the top's own axes and half sizes along them)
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
		-- (3.5: beside a side, not past its corner)
		a, b = math.clamp(a, -other.hu, other.hu), math.clamp(b, -other.hv, other.hv)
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
	-- (3.5: the spots nearest other first (a takeoff beside it), then the one nearest pos among them: on a big floor a
	-- grid point next to a far character won, a 30-stud "jump" (live, Tower of True Skill))
	local best, bestO, bestD = nil, math.huge, math.huge
	for _, c in ipairs(cands) do
		local x = Floors.nearest(f, c, m)
		if not Floors.inside(o, x, -1e-3) then
			local y = Floors.nearest(other, x, 0)
			local dO = Vector3.new(x.X - y.X, 0, x.Z - y.Z).Magnitude
			local d = Vector3.new(x.X - pos.X, 0, x.Z - pos.Z).Magnitude
			if dO < bestO - 0.25 or (dO <= bestO + 0.25 and d < bestD) then best, bestO, bestD = x, math.min(dO, bestO), d end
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

-- b's half sizes along a's u and v when their sides run the same way (3.5: nearly all of a tower's do), else nil
local PARALLEL = 1e-3
function Floors.halves(a, b)
	if a.round or b.round then return nil end
	local ux, uz = a.u.X, a.u.Z
	if math.abs(ux * a.v.X + uz * a.v.Z) > PARALLEL or math.abs(b.u.X * b.v.X + b.u.Z * b.v.Z) > PARALLEL then return nil end
	local k = math.abs(ux * b.u.X + uz * b.u.Z)
	if k > 1 - PARALLEL * PARALLEL / 2 then return b.hu, b.hv end
	if k < PARALLEL then return b.hv, b.hu end
	return nil
end

-- the horizontal distance between the two outlines (0 when they overlap): alternating nearest points
function Floors.gap(a, b)
	local hu, hv = Floors.halves(a, b)
	if hu then
		local x, z = b.c.X - a.c.X, b.c.Z - a.c.Z
		local du = math.max(0, math.abs(x * a.u.X + z * a.u.Z) - a.hu - hu)
		local dv = math.max(0, math.abs(x * a.v.X + z * a.v.Z) - a.hv - hv)
		return math.sqrt(du * du + dv * dv)
	end
	if not a.round and not b.round and not separated(a, b) then return 0 end
	local p = Floors.nearest(a, b.c, 0)
	local q = Floors.nearest(b, p, 0)
	for _ = 1, 6 do
		p = Floors.nearest(a, q, 0)
		q = Floors.nearest(b, p, 0)
	end
	return Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude
end

-- how far up b is from a where they come closest (a ramp's middle says nothing about its ends)
function Floors.rise(a, b)
	if a.normal.Y >= 1 - 1e-9 and b.normal.Y >= 1 - 1e-9 then return b.y - a.y end
	local p = Floors.nearest(a, b.c, 0)
	local q = Floors.nearest(b, p, 0)
	for _ = 1, 6 do
		p = Floors.nearest(a, q, 0)
		q = Floors.nearest(b, p, 0)
	end
	return q.Y - p.Y
end

-- ------------------------------------------------------------------------------------------------ the map
local Map = {}
Map.__index = Map
Floors.Map = Map

-- exclude: instances whose parts never count (the character); maxSlope: degrees (default 89); avoid(part): true for a
-- part that is never a floor and that the route keeps away from (3.33: world/auto/danger), listed in map.hazards; a
-- number for a damage brick (3.5: the health a touch costs): a floor with that `harm`, listed in map.harms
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
		hazards = {}, harms = {}, bad = {}, pieces = {}, whole = {}, splitDone = {} }, Map)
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
			fn(i * 65536 + j)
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

-- reads the parts in the box lo .. hi (new ones join, known ones are kept); yields through slice like Sim.run.
-- from (3.5): the tiles nearest this point first, and no more of them once there are MOST floors
Map.MOST = 6000
function Map:scan(lo, hi, slice, from)
	local x0, x1 = math.min(lo.X, hi.X), math.max(lo.X, hi.X)
	local z0, z1 = math.min(lo.Z, hi.Z), math.max(lo.Z, hi.Z)
	local y0, y1 = math.min(lo.Y, hi.Y), math.max(lo.Y, hi.Y)
	local T = Map.TILE
	local tiles = {}
	for x = x0, x1 - 1e-6, T do
		for z = z0, z1 - 1e-6, T do
			-- (3.5: a tall box in tiles upwards too, a tower's parts aren't read in one frame)
			for y = y0, y1 - 1e-6, T do
				local tlo = Vector3.new(x, y, z)
				local thi = Vector3.new(math.min(x + T, x1), math.min(y + T, y1), math.min(z + T, z1))
				tiles[#tiles + 1] = { (tlo + thi) / 2, thi - tlo, from and ((tlo + thi) / 2 - from).Magnitude or #tiles }
			end
		end
	end
	if from then table.sort(tiles, function(a, b) return a[3] < b[3] end) end
	for _, tile in ipairs(tiles) do
		if from and #self.floors >= Map.MOST then break end
		local parts = workspace:GetPartBoundsInBox(CFrame.new(tile[1]), tile[2], self.overlap)
		for _, part in ipairs(parts) do
			if self.byPart[part] == nil and part.Name ~= "HappaTASIgnore" then
				local bad = self.avoid and self.avoid(part)
				self.bad[part] = bad or nil
				if bad == true then
					self.byPart[part] = false
					self.hazards[#self.hazards + 1] = part
				else
					local f = Floors.of(part, self.maxSlope)
					self.byPart[part] = f or false
					if bad then self.harms[#self.harms + 1] = part end
					if f then
						f.harm = bad or nil
						self:add(f)
					end
				end
			end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
		end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	self:thin(slice)
end

-- (3.5) trim: slivers no wider than 0.2 and 2 long at most, a hand's width from another one or from a platform. A body standing on one
-- stands over its neighbours too: only the highest of them stays a floor of its own (f.over: the floor that stands for it).
-- Live a checkpoint's 34 bits of trim took every search its whole time, each one tried with each other one
Map.TRIM_WIDE, Map.TRIM_LONG = 0.1, 1 -- (studs, half as wide and long)
Map.TRIM_GAP, Map.TRIM_FLUSH = 0.6, 0.1 -- (studs between two bits of trim, or up and down; and to a platform)
local function sliver(f)
	return not f.round and not f.truss and math.min(f.hu, f.hv) <= Map.TRIM_WIDE and math.max(f.hu, f.hv) <= Map.TRIM_LONG
end
function Map:thin(slice)
	local list = {}
	for i = (self.thinned or 0) + 1, #self.floors do
		local f = self.floors[i]
		if sliver(f) then list[#list + 1] = f end
	end
	if #list > 0 then
		table.sort(list, function(a, b) if a.y ~= b.y then return a.y > b.y end return a.hu * a.hv > b.hu * b.hv end)
		local gone, waiting = {}, {}
		for _, f in ipairs(list) do waiting[f] = true end
		for _, f in ipairs(list) do
			waiting[f] = nil
			for _, g in ipairs(self:near(f, Map.TRIM_GAP)) do
				local most = sliver(g) and Map.TRIM_GAP or Map.TRIM_FLUSH
				if g ~= f and not waiting[g] and not gone[g] and not g.harm == not f.harm and math.abs(Floors.rise(f, g)) <= most and Floors.gap(f, g) <= most then
					f.over, gone[f] = g, true
					break
				end
			end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
		end
		if next(gone) then
			local function keep(from)
				local out = {}
				for _, f in ipairs(from) do if not gone[f] then out[#out + 1] = f end end
				return out
			end
			self.floors = keep(self.floors)
			for f in pairs(gone) do cellsOf(f, 0, function(k) if self.grid[k] then self.grid[k] = keep(self.grid[k]) end end) end
		end
	end
	self.thinned = #self.floors
end

-- (3.5: a wall standing right across a platform makes two platforms of it: a walk from one side to the other is no walk.
-- Live a 4 x 4 pillar with a 2 x 4 one on top: the jumps found took off from the side the character wasn't on)
Map.WALL_LOW, Map.WALL_HIGH = 2.1, 3.9 -- (studs over the top: a part there, low or high, is in the way)
Map.WALL_SIDE = 0.3 -- (it leaves at most this much of the platform free on each side)
Map.TILT_REACH = 8 -- (studs: how far the top of a wall leaning with a ramp may be from the ramp it stands on)
Map.STRIP_MIN = 0.2 -- (narrower strips are no floor)

-- where part's box cuts the plane h studs over f's top, along f's u and v (a wall at any angle, a ramp's own tilt)
local function cut(f, part, h)
	local cf, size = part.CFrame, part.Size
	local x, y, z = cf.RightVector * (size.X / 2), cf.UpVector * (size.Y / 2), cf.LookVector * (size.Z / 2)
	local d = cf.Position - f.c
	local at = {}
	for i = 0, 7 do
		local q = d + x * (i % 2 * 2 - 1) + y * (math.floor(i / 2) % 2 * 2 - 1) + z * (math.floor(i / 4) * 2 - 1)
		at[i] = { q:Dot(f.u3), q:Dot(f.v3), q:Dot(f.normal) - h }
	end
	local out = {}
	for i = 0, 7 do
		for _, bit in ipairs({ 1, 2, 4 }) do
			if math.floor(i / bit) % 2 == 0 then
				local a, b = at[i], at[i + bit]
				if (a[3] <= 0) ~= (b[3] <= 0) then
					local k = a[3] / (a[3] - b[3])
					out[#out + 1] = { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k }
				end
			end
		end
	end
	return out
end

-- does the cut reach right across the platform (axis k = 1 or 2 along it, half sizes along and across)? Then the stretch
-- it takes: nil when it leaves a way past, or stands beside
local function across(points, k, along, side)
	if #points < 3 then return nil end
	local o = 3 - k
	local lo, hi = math.huge, -math.huge
	for _, q in ipairs(points) do lo, hi = math.min(lo, q[o]), math.max(hi, q[o]) end
	if lo > -side + Map.WALL_SIDE or hi < side - Map.WALL_SIDE then return nil end
	local from, to = math.huge, -math.huge
	local function add(v) from, to = math.min(from, v), math.max(to, v) end
	for i, a in ipairs(points) do
		if math.abs(a[o]) <= side then add(a[k]) end
		for m = i + 1, #points do
			local b = points[m]
			for _, e in ipairs({ -side, side }) do
				if (a[o] - e) * (b[o] - e) < 0 then add(a[k] + (b[k] - a[k]) * (e - a[o]) / (b[o] - a[o])) end
			end
		end
	end
	if from >= along or to <= -along then return nil end
	return { from, to }
end

local function strips(walls, half)
	table.sort(walls, function(x, y) return x[1] < y[1] end)
	local out, from = {}, -half
	for _, w in ipairs(walls) do
		if w[1] - from >= Map.STRIP_MIN then out[#out + 1] = { from, w[1] } end
		from = math.max(from, w[2])
	end
	if half - from >= Map.STRIP_MIN then out[#out + 1] = { from, half } end
	return out
end

-- splits the floors walls stand across (after a scan; each floor once). map.pieces[part] = its strips
function Map:split(slice)
	local gone = {}
	for _, f in ipairs(table.clone(self.floors)) do
		if not self.splitDone[f] then
			self.splitDone[f] = true
			local alongU, alongV = {}, {}
			if f.u3 and not f.truss then
				local n = f.normal
				local flat = n.Y >= 1 - 1e-6
				for _, g in ipairs(self:near(f, flat and 0 or Map.TILT_REACH)) do
					-- (level ones first by their numbers: in a tower nearly all are too high, too low or beside it)
					local off = flat and g.th and g.normal.Y >= 1 - 1e-6 and (g.y <= f.y + Map.WALL_LOW or g.y - g.th >= f.y + Map.WALL_HIGH
						or Floors.gap(f, g) > 0)
					if not off and g ~= f and g.u3 and not g.truss and g.part ~= f.part and g.part:IsA("Part") then
						local dn, r = (g.part.Position - f.c):Dot(n), g.part.Size.Magnitude / 2
						if dn + r > Map.WALL_LOW and dn - r < Map.WALL_HIGH then
							for _, h in ipairs({ Map.WALL_LOW, Map.WALL_HIGH }) do
								local pts = cut(f, g.part, h)
								local w = across(pts, 1, f.h3u, f.h3v)
								if w then
									alongU[#alongU + 1] = w
								else
									w = across(pts, 2, f.h3v, f.h3u)
									if w then alongV[#alongV + 1] = w end
								end
							end
						end
					end
				end
			end
			local list = #alongU > 0 and strips(alongU, f.h3u) or {}
			local axis = "u"
			local other = #alongV > 0 and strips(alongV, f.h3v) or {}
			if #other > #list then list, axis = other, "v" end
			-- (a wall on one end leaves one strip, shorter. Live a beam ran on under the wall up to the block before it:
			-- standing on that block's edge was taken for the landing on the far side)
			if #list >= 1 then
				local own = {}
				for i, s in ipairs(list) do
					local p = table.clone(f)
					local mid, half = (s[1] + s[2]) / 2, (s[2] - s[1]) / 2
					p.c = f.c + (axis == "u" and f.u3 or f.v3) * mid
					p.y = p.c.Y
					if axis == "u" then p.hu, p.h3u = half * flatLen(f.u3), half else p.hv, p.h3v = half * flatLen(f.v3), half end
					own[i] = p
					self.splitDone[p] = true
				end
				self.whole[f.part], self.pieces[f.part], gone[f] = f, own, true
			end
		end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	if not next(gone) then return end
	local keep = self.floors
	self.floors, self.grid = {}, {}
	for _, f in ipairs(keep) do
		if gone[f] then
			for _, p in ipairs(self.pieces[f.part]) do self:add(p) end
		else
			self:add(f)
		end
	end
end

-- the strip of f (a floor split by a wall) nearest pos; f itself when it isn't split
function Map:pieceAt(f, pos)
	local own = f and self.pieces[f.part]
	if not own then return f end
	local best, bestD
	for _, p in ipairs(own) do
		local d = (Floors.nearest(p, pos, 0) - pos).Magnitude
		if not bestD or d < bestD then best, bestD = p, d end
	end
	return best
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
-- again: worked out anew (parts came in since)
function Map:findLadders(again)
	if self.ladderList and not again then return self.ladderList end
	if again then for _, f in ipairs(self.floors) do f.ladders, f.onTruss, f.covered = nil, nil, nil end end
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
					if g ~= cur and g.th and not g.truss and not g.round and not used[g] then
						local space = (g.y - g.th) - cur.y
						if space >= Map.RUNG_SPACE_MIN - 1e-6 and space <= Map.RUNG_SPACE_MAX + 1e-6 and (not nxt or g.y < nxt.y)
							and Floors.gap(cur, g) <= 0 then nxt = g end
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
				-- (a tall block over its bars: nobody climbs up that, Floors.bars)
				local shut = Floors.bars(L)
				for _, b in ipairs(shut and {} or self:near(L, Map.LEAD_GAP)) do
					if not set[b] and b.y >= L.y - Map.LEAD_BELOW and b.y <= L.y + Map.LEAD_ABOVE and Floors.gap(L, b) <= Map.LEAD_GAP then
						b.ladders = b.ladders or {}
						b.ladders[#b.ladders + 1] = L
					end
				end
				-- (3.5: its top rung is a floor to get to as well: a tower's wall of bars two studs thick)
				if not shut then
					t.ladders = t.ladders or {}
					t.ladders[#t.ladders + 1] = L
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

-- (3.5) a ladder of plain bars whose top one is a tall block, as a truss to hang on (world/auto/bounce jumps off it); nil: its top is
-- one to get to
Floors.BARS_COVER, Floors.BARS_LEAST, Floors.BAR_THIN = 3, 3, 0.75 -- (studs its top one is thick at least; bars under that; half a bar's depth at most)
function Floors.bars(L)
	if L.bars ~= nil then return L.bars or nil end
	local top = L.rungs[#L.rungs]
	L.bars = false
	if #L.rungs > Floors.BARS_LEAST and top.th >= Floors.BARS_COVER then
		local b, foot = L.rungs[#L.rungs - 1], L.lo - L.rungs[1].th
		L.bars = { part = b.part, foot = foot, th = b.y - foot, c = b.c, u = b.u, v = b.v, hu = b.hu, hv = b.hv, y = b.y, normal = Vector3.yAxis,
			truss = true, plain = true, rungs = L.rungs }
		-- (a thin bar under another is no platform)
		for i = 1, #L.rungs - 1 do
			local f = L.rungs[i]
			if math.min(f.hu, f.hv) <= Floors.BAR_THIN then f.rung = true end
		end
	end
	return L.bars or nil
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
	local f = r and self:pieceAt(self:floorOf(r.Instance), r.Position)
	return f and f.over or f
end

-- the floor a spot is on, or the one nearest to it within `most` studs (a spot on a wall, or on a part that is no floor)
function Map:floorAt(pos, most, slice)
	local f = self:floorUnder(pos + Vector3.new(0, 0.5, 0), 2)
	if f then return f end
	local best = most or math.huge
	for _, g in ipairs(self.floors) do
		local d = (Floors.nearest(g, pos, 0) - pos).Magnitude
		if d < best then best, f = d, g end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	return f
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
		if fl then return fl.over or fl, f.y end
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
				if fl then return fl.over or fl, h.pos.Y end
			end
		end
	end
	return nil
end

return Floors
