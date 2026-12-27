-- ================================================================================================
--  AUTO COMPLETE: FLIGHT MAP  (TASpectrum world, 3.5): is there a way through the air from one floor to another, and
--  which one. A grid seen from above, CELL studs a square; each square knows the heights the parts there take up. A
--  jump's height is the same arc whatever the keys do, so a square is open during some times of the flight and shut
--  during others: the search starts on every square of the first floor, walks the grid at walking speed, waits where it
--  has to, and ends over the second floor when the arc comes down to it, or beside its edge high enough to be lifted onto
--  it. Its way (a takeoff, the corners, a landing) is what the sampler tries first (world/auto/sampler); with no way at
--  all, not even for a body half as thin that flies as high as it could and falls as late as it could, the pair is left
--  out at once.
--  (Live in Tower of True Skill, jump 12 to 13: out through a gap, along the outside of a wall and in at its end.
--  Random tries never came near it and the route took nine moves around)
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")

local Air = {}
Air.CELL = 0.5
Air.RADII = { 0.55, 1, 0.75 } -- (studs kept from every part: side on with shift lock, any way it faces, between. The first
-- decides whether there is a way at all, the widest of the others that has one is taken instead)
Air.LATES = { 0, 0.1, 0.15 } -- (seconds from the start of the way to the jump: walked off the edge first)
Air.OVER_A, Air.OVER_B = 0.2, 0.4 -- (studs past a's edge it may start, past b's edge it may land)
Air.MARGIN = 3.5 -- (studs of the grid around the two floors)
Air.HALF = 22 -- (and at most this far from the middle between them)
Air.MAX_SOLIDS = 300
Air.EPS = 0.05 -- (studs a body may touch a part by: standing on it, sliding along it)
Air.PULL_SIDE = 0.5 -- (the root this far beside b's edge, past the radius, and Air.lift over its top: gets onto it)
Air.THIN, Air.LIFT_BLOCK, Air.LIFT_MIN = 1.55, 1, -1.1 -- (a slab up to THIN studs thick is a ladder's rung to Roblox, whatever
-- is over it (world/trajectory/sense): the body climbs onto it from far under its top. A thicker one lets go of it before
-- the feet are over: only its floor sensor gets it on, from LIFT_BLOCK over the top)
Air.BOUNCE = 0.5 -- (the share of its speed the head comes back down from a ceiling with)
Air.CAPS = 2 -- (ceilings over the takeoff looked at: the jump that hits its head on one)
Air.APART = 2 -- (studs between the takeoffs of two ways)
Air.CORNERS = 3 -- (corners of a way at most)
-- (what no body does better: this thin, this much higher, jumping this late, lifted up from this far beside)
Air.LOOSE = { r = 0.25, rise = 0.35, late = 0.15, side = 0.9 }
local WAYS = 4 -- (open times a square keeps)
local N = 5 -- (values a part takes in a square's list)
Air.KEEP = 0.25 -- (3.5: studs more a way keeps from the damage bricks it neither starts nor ends on, and over their tops)
Air.FAR, Air.FAR_HARM = 1.5, 2.6 -- (studs around a part its squares know it: the body's corner, and half a square; a damage brick:
-- an arm's length)

-- a jump's speed and the gravity, as one smooth arc (its first step moves at the full speed, before gravity takes any)
function Air.jump(body)
	local g = body.gravity or 196.2
	return (body.jumpSpeed or 50) * Sim.JUMP_SCALE + g * Sim.STEP / 2, g
end

-- how far over b's top (minus: under) the root has to be at least, at its edge, to get onto it
function Air.lift(b)
	if b.slot then return 0 end -- (a place in the air, world/auto/lodge)
	local part = b.part
	local T = part and part:IsA("BasePart") and part.Size
	if not T then return 0 end
	local cf = part.CFrame
	T = math.abs(cf.RightVector.Y) * T.X + math.abs(cf.UpVector.Y) * T.Y + math.abs(cf.LookVector.Y) * T.Z
	if T > Air.THIN then return Air.LIFT_BLOCK end
	return math.max(Air.LIFT_MIN, 0.3 - T)
end

-- the root's height under which a falling body doesn't get onto b any more: feet farther than PULL under it, or than lift
-- says for a thin slab (y: b's top where it comes in, else its lowest)
Air.PULL = 3.5
function Air.sunk(b, body, y)
	y = y or b.c.Y - math.abs(b.u.Y) * b.hu - math.abs(b.v.Y) * (b.round or b.hv)
	return y + math.min((body.ground or 3) - Air.PULL, Air.lift(b) - 0.3)
end

-- ------------------------------------------------------------------------------------------------ the arc
-- the root's height over a jump from h0: level for `late` seconds, up and down; cap: the height a ceiling stops it at
local function arcOf(h0, body, late, cap)
	local v, g = Air.jump(body)
	local arc = { h0 = h0, v = v, g = g, late = late, fall = late, top = h0 + v * v / (2 * g) }
	if cap and cap < arc.top then
		local speed = math.sqrt(math.max(0, v * v - 2 * g * (cap - h0)))
		arc.top, arc.capT, arc.down = cap, (v - speed) / g, Air.BOUNCE * speed
	end
	return arc
end
Air.arcOf = arcOf
-- the highest and the latest any jump from h0 to a floor with its top at low could be; heights under low never get up there
local function looseArc(h0, body, low)
	local L = Air.LOOSE
	local v, g = Air.jump(body)
	v = math.sqrt(v * v + 2 * g * L.rise)
	return { h0 = h0, v = v, g = g, late = 0, fall = L.late, top = h0 + v * v / (2 * g), low = math.min(h0, low), loose = true }
end
local function riseT(arc, h) return arc.late + (arc.v - math.sqrt(math.max(0, arc.v * arc.v - 2 * arc.g * (h - arc.h0)))) / arc.g end
local function fallT(arc, h)
	if arc.capT then return arc.fall + arc.capT + (math.sqrt(arc.down * arc.down + 2 * arc.g * math.max(0, arc.top - h)) - arc.down) / arc.g end
	return arc.fall + (arc.v + math.sqrt(math.max(0, arc.v * arc.v - 2 * arc.g * (h - arc.h0)))) / arc.g
end

-- adds the times (pairs s, e) the root is between the heights lo and hi to out; for a loose arc the times it is
-- between them whatever it does: the jump, a fall without one, anything between
local function shut(arc, lo, hi, out)
	local n = #out
	if arc.loose then
		if lo >= arc.h0 then return end
		local tl = lo <= arc.low and math.huge or math.sqrt(2 * (arc.h0 - lo) / arc.g)
		if hi >= arc.top then
			out[n + 1], out[n + 2] = 0, tl
			return
		end
		if hi > arc.h0 then
			out[n + 1], out[n + 2] = 0, math.min(tl, riseT(arc, hi))
			n = n + 2
		end
		local s = fallT(arc, hi)
		if s < tl then out[n + 1], out[n + 2] = s, tl end
		return
	end
	if lo >= arc.top - 1e-6 then return end
	if hi > arc.h0 then
		local s = lo < arc.h0 and 0 or riseT(arc, lo)
		if hi >= arc.top then
			out[n + 1], out[n + 2] = s, fallT(arc, lo)
			return
		end
		out[n + 1], out[n + 2] = s, riseT(arc, hi)
		n = n + 2
	end
	out[n + 1], out[n + 2] = fallT(arc, hi), fallT(arc, lo)
end

-- ------------------------------------------------------------------------------------------------ the grid
-- how far (x, z) is outside a floor's outline (0: over it)
local function beside(f, x, z)
	local dx, dz = x - f.c.X, z - f.c.Z
	if f.round then return math.max(0, math.sqrt(dx * dx + dz * dz) - f.round) end
	local u = math.max(0, math.abs(dx * f.u.X + dz * f.u.Z) - f.hu)
	local v = math.max(0, math.abs(dx * f.v.X + dz * f.v.Z) - f.hv)
	return math.sqrt(u * u + v * v)
end

-- a solid seen from above: { x, z, ux, uz, hu, hv, y0, y1 } (a box with one axis upright), { x, z, r, y0, y1 } (a
-- standing cylinder), { cf, half } (a tilted one); exact false: its bounding box stands in for a shape a script can't read
local function solidOf(part)
	local cf, size = part.CFrame, part.Size
	local p = cf.Position
	local isPart = part:IsA("Part")
	local axes, half = { cf.RightVector, cf.UpVector, cf.LookVector }, { size.X / 2, size.Y / 2, size.Z / 2 }
	if isPart and part.Shape == Enum.PartType.Cylinder and math.abs(axes[1].Y) > 1 - 1e-4 then
		return { x = p.X, z = p.Z, r = math.min(size.Y, size.Z) / 2, y0 = p.Y - half[1], y1 = p.Y + half[1] }, true
	end
	local up = 1
	for i = 2, 3 do if math.abs(axes[i].Y) > math.abs(axes[up].Y) then up = i end end
	local exact = (isPart and part.Shape == Enum.PartType.Block) or part:IsA("TrussPart")
	if math.abs(axes[up].Y) > 1 - 1e-4 then
		local u, hu, hv = axes[up % 3 + 1], half[up % 3 + 1], half[(up + 1) % 3 + 1]
		return { x = p.X, z = p.Z, ux = u.X, uz = u.Z, hu = hu, hv = hv, y0 = p.Y - half[up], y1 = p.Y + half[up] }, exact
	end
	return { cf = cf, half = size / 2, x = p.X, z = p.Z, reach = size.Magnitude / 2 }, exact
end

Air.solidOf = solidOf

-- the heights a vertical line through (x, z) is inside the tilted box grown by m; nil when it misses it
local function through(s, x, z, m)
	local o = s.cf:PointToObjectSpace(Vector3.new(x, 0, z))
	local d = s.cf:VectorToObjectSpace(Vector3.yAxis)
	local lo, hi = -math.huge, math.huge
	for _, c in ipairs({ { o.X, d.X, s.half.X }, { o.Y, d.Y, s.half.Y }, { o.Z, d.Z, s.half.Z } }) do
		local h = c[3] + m
		if math.abs(c[2]) < 1e-6 then
			if math.abs(c[1]) > h then return nil end
		else
			local t1, t2 = (-h - c[1]) / c[2], (h - c[1]) / c[2]
			if t1 > t2 then t1, t2 = t2, t1 end
			lo, hi = math.max(lo, t1), math.min(hi, t2)
		end
	end
	if lo > hi then return nil end
	return lo, hi
end

Air.through = through

-- the grid between a and b: { x0, z0, nx, nz, cell, list = per square { d, bottom, top, own, shape, ... } (`stride` values
-- a part: studs to it beside it, its heights there, whether it is b's, solidOf's shape) },
-- and whether every part in it is exactly what it looks like. nil without world.solids (some tests' worlds)
-- harms (3.5): damage bricks around: s.keep, the ones a body goes through too (s.ghost); grid.touch: not kept off any more
function Air.grid(a, b, body, world, harms)
	if not world.solids then return nil, false end
	local ground = body.ground or 3
	local head = (body.box or Vector3.new(2, 2, 1)).Y / 2 + 1 -- (from the root up to the head's top)
	local C, M = Air.CELL, Air.MARGIN
	local na = Floors.nearest(a, b.c, 0)
	local nb = Floors.nearest(b, na, 0)
	na = Floors.nearest(a, nb, 0)
	local mid = (na + nb) / 2
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, f in ipairs({ a, b }) do
		local hu, hv = f.round or f.hu, f.round or f.hv
		local ex, ez = math.abs(f.u.X) * hu + math.abs(f.v.X) * hv, math.abs(f.u.Z) * hu + math.abs(f.v.Z) * hv
		x0, x1 = math.min(x0, f.c.X - ex), math.max(x1, f.c.X + ex)
		z0, z1 = math.min(z0, f.c.Z - ez), math.max(z1, f.c.Z + ez)
	end
	x0, x1 = math.max(x0 - M, mid.X - Air.HALF), math.min(x1 + M, mid.X + Air.HALF)
	z0, z1 = math.max(z0 - M, mid.Z - Air.HALF), math.min(z1 + M, mid.Z + Air.HALF)
	local nx, nz = math.max(1, math.floor((x1 - x0) / C) + 1), math.max(1, math.floor((z1 - z0) / C) + 1)
	local far = Air.FAR
	local y0, y1 = math.min(a.y, b.y) - 1, arcOf(a.y + ground, body, 0).top + head + Air.LOOSE.rise
	local parts = world.solids(CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3.new(x1 - x0 + 2 * far, y1 - y0, z1 - z0 + 2 * far))
	local sure = #parts <= Air.MAX_SOLIDS and a.normal.Y > 0.999 and b.normal.Y > 0.999
	local effect = world.effect
	local list, solids, hurts, there = {}, {}, {}, {}
	for _, p in ipairs(harms or {}) do hurts[p] = true end
	if harms then
		for _, p in ipairs(parts) do there[p] = true end
		for _, p in ipairs(harms) do
			if not there[p] and #parts < Air.MAX_SOLIDS then parts[#parts + 1] = p there[p] = "ghost" end
		end
	end
	local kept = false
	for i, part in ipairs(parts) do
		if i > Air.MAX_SOLIDS then break end
		local far = hurts[part] and Air.FAR_HARM or Air.FAR
		local s, exact = solidOf(part)
		s.part, solids[i] = part, s
		s.ghost = there[part] == "ghost" or nil
		if hurts[part] and part ~= a.part and part ~= b.part then s.keep, kept = Air.KEEP, true end
		local own = part == b.part
		-- (a launcher, a bounce pad, a truss: more than a jump)
		if not exact or part:IsA("TrussPart") or not part.Anchored or (effect and effect(part)) then sure = false end
		local ex, ez
		if s.r then ex, ez = s.r, s.r elseif s.cf then ex, ez = s.reach, s.reach
		else ex, ez = math.abs(s.ux) * s.hu + math.abs(s.uz) * s.hv, math.abs(s.uz) * s.hu + math.abs(s.ux) * s.hv end
		local i0, i1 = math.max(0, math.ceil((s.x - ex - far - x0) / C)), math.min(nx - 1, math.floor((s.x + ex + far - x0) / C))
		local j0, j1 = math.max(0, math.ceil((s.z - ez - far - z0) / C)), math.min(nz - 1, math.floor((s.z + ez + far - z0) / C))
		for ix = i0, i1 do
			local dx = x0 + ix * C - s.x
			for iz = j0, j1 do
				local dz = z0 + iz * C - s.z
				local d, lo, hi = far, s.y0, s.y1
				if s.r then
					d = math.max(0, math.sqrt(dx * dx + dz * dz) - s.r)
				elseif s.cf then
					-- (1.3: the body's corners, for world/auto/flyer; no way keeps that far off anything)
					for _, m in ipairs({ 0, 0.5, 0.9, 1.3 }) do
						lo, hi = through(s, dx + s.x, dz + s.z, m)
						if lo then d = m break end
					end
				else
					local u = math.max(0, math.abs(dx * s.ux + dz * s.uz) - s.hu)
					local v = math.max(0, math.abs(dz * s.ux - dx * s.uz) - s.hv)
					d = math.sqrt(u * u + v * v)
				end
				if d < far - 1e-9 then
					local k = ix * nz + iz + 1
					local c = list[k]
					if not c then c = {} list[k] = c end
					local n = #c
					c[n + 1], c[n + 2], c[n + 3], c[n + 4], c[n + 5] = d, lo, hi, own, s
				end
			end
		end
	end
	return { x0 = x0, z0 = z0, nx = nx, nz = nz, cell = C, stride = N, list = list, a = a, b = b, body = body, ground = ground, head = head, lift = Air.lift(b), solids = solids, touch = not kept }, sure
end

-- the root heights (pairs, sorted) a body kept r studs from the parts can't be at in a square (c: its entry in the
-- grid's list), and how many pairs; others: without b's own part
local function heightsOf(grid, c, r, loose, others)
	local hs, n = {}, 0
	local head, ground = grid.head, grid.ground
	for i = 1, #c, N do
		local s, d, keep = c[i + 4], c[i], 0
		if not grid.touch and s.keep then d, keep = d - s.keep, s.keep elseif s.ghost then d = math.huge end
		if d < r - 1e-9 and not (others and c[i + 3]) then
			-- (loose: over a part as soon as the root is over its top: lifted up from there)
			local lo, hi = c[i + 1] - head + Air.EPS - keep, c[i + 2] - Air.EPS + keep
			if loose then lo = lo + Air.EPS else hi = hi + ground end
			local at = n
			while at > 0 and hs[at * 2 - 1] > lo do
				hs[at * 2 + 1], hs[at * 2 + 2] = hs[at * 2 - 1], hs[at * 2]
				at = at - 1
			end
			hs[at * 2 + 1], hs[at * 2 + 2] = lo, hi
			n = n + 1
		end
	end
	return hs, n
end

-- the open times { s1, e1, s2, e2, ... } up to `last` of a square for a body kept r studs from the parts
local function openOf(grid, c, arc, r, last)
	if not c then return { 0, last } end
	local hs, n = heightsOf(grid, c, r, arc.loose)
	if n == 0 then return { 0, last } end
	-- (joined where they overlap: a wall of stacked blocks is one wall)
	local ts = {}
	local lo, hi = hs[1], hs[2]
	for i = 2, n do
		local l2, h2 = hs[i * 2 - 1], hs[i * 2]
		if l2 <= hi then hi = math.max(hi, h2) else
			shut(arc, lo, hi, ts)
			lo, hi = l2, h2
		end
	end
	shut(arc, lo, hi, ts)
	-- (the times between them)
	local m = #ts / 2
	for i = 2, m do
		local s, e = ts[i * 2 - 1], ts[i * 2]
		local at = i - 1
		while at > 0 and ts[at * 2 - 1] > s do
			ts[at * 2 + 1], ts[at * 2 + 2] = ts[at * 2 - 1], ts[at * 2]
			at = at - 1
		end
		ts[at * 2 + 1], ts[at * 2 + 2] = s, e
	end
	local out, t = {}, 0
	for i = 1, m do
		local s, e = ts[i * 2 - 1], ts[i * 2]
		if s > t and #out < WAYS * 2 then out[#out + 1] = t out[#out + 1] = math.min(s, last) end
		if e > t then t = e end
		if t >= last then break end
	end
	if t < last and #out < WAYS * 2 then out[#out + 1] = t out[#out + 1] = last end
	return out
end

-- ------------------------------------------------------------------------------------------------ the search
-- (a heap of ids by key)
local function heapOf()
	local hk, hv, hn = {}, {}, 0
	local function put(key, id)
		hn = hn + 1
		local i = hn
		while i > 1 do
			local p = math.floor(i / 2)
			if hk[p] <= key then break end
			hk[i], hv[i] = hk[p], hv[p]
			i = p
		end
		hk[i], hv[i] = key, id
	end
	local function take()
		if hn == 0 then return nil end
		local key, id = hk[1], hv[1]
		local lk, lv = hk[hn], hv[hn]
		hk[hn], hv[hn] = nil, nil
		hn = hn - 1
		if hn > 0 then
			local i = 1
			while true do
				local c = i * 2
				if c > hn then break end
				if c < hn and hk[c + 1] < hk[c] then c = c + 1 end
				if hk[c] >= lk then break end
				hk[i], hv[i] = hk[c], hv[c]
				i = c
			end
			hk[i], hv[i] = lk, lv
		end
		return key, id
	end
	return put, take
end

local STEPS = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.41421 }, { 1, -1, 1.41421 }, { -1, 1, 1.41421 }, { -1, -1, 1.41421 } }

-- the quickest way over the grid for a body kept r studs from the parts: { points = floor points (the takeoff, the
-- corners, the landing on b), times = when it is at each, late, r, pull = lifted up at b's edge }, nil when there is
-- none; true for a loose arc's. skip: takeoffs this way has to stay APART from
function Air.search(grid, r, arc, skip, slice)
	local a, b, nz, nx = grid.a, grid.b, grid.nz, grid.nx
	local C, x0, z0, ground = Air.CELL, grid.x0, grid.z0, grid.ground
	local ws = math.max(grid.body.walkSpeed or 16, 1e-3)
	local loose = arc.loose
	local low = b.y + (loose and math.min(0, grid.lift) or grid.lift)
	if low > arc.top then return nil end
	local last = fallT(arc, low)
	local side = r + (loose and Air.LOOSE.side or Air.PULL_SIDE)
	local pull0 = low > arc.h0 and riseT(arc, low) or 0
	local open, best, from, done, dist = {}, {}, {}, {}, {}
	local put, take = heapOf()
	local function timesOf(k)
		local o = open[k]
		if not o then o = openOf(grid, grid.list[k], arc, r, last) open[k] = o end
		return o
	end
	-- (studs from square (ix, iz) to b's outline: squares it can't be reached from any more are left out)
	local function toB(k, ix, iz)
		local d = dist[k]
		if not d then d = beside(b, x0 + ix * C, z0 + iz * C) dist[k] = d end
		return d
	end
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local x, z = x0 + ix * C, z0 + iz * C
			if beside(a, x, z) <= Air.OVER_A then
				local k = ix * nz + iz + 1
				local ok = toB(k, ix, iz) - side <= last * ws
				for _, q in ipairs(skip or {}) do
					if (q.X - x) ^ 2 + (q.Z - z) ^ 2 < Air.APART ^ 2 then ok = false end
				end
				if ok and timesOf(k)[1] == 0 then
					local id = (k - 1) * WAYS + 1
					best[id] = 0
					put(0, id)
				end
			end
		end
	end
	-- (lifted onto b from beside it: over b's edge there has to be room to stand up in, on the way in too)
	local lifts = {}
	local function lift(k, ix, iz)
		local ok = lifts[k]
		if ok ~= nil then return ok end
		ok = true
		local x, z = x0 + ix * C, z0 + iz * C
		local over = Floors.nearest(b, Vector3.new(x, 0, z), 0.2)
		local H = over.Y + ground
		local n = math.max(1, math.ceil(math.sqrt((over.X - x) ^ 2 + (over.Z - z) ^ 2) / (C / 2)))
		for m = 0, n do
			local c = grid.list[math.floor((x + (over.X - x) * m / n - x0) / C + 0.5) * nz + math.floor((z + (over.Z - z) * m / n - z0) / C + 0.5) + 1]
			for i = 1, c and #c or 0, N do
				if c[i] < r - 1e-9 and c[i + 1] - grid.head + Air.EPS < H and c[i + 2] + ground - Air.EPS > H then ok = false break end
			end
			if not ok then break end
		end
		lifts[k] = ok
		return ok
	end
	local goal, second, pops = nil, nil, 0
	while true do
		local t, id = take()
		if not t then break end
		if not done[id] then
			done[id] = true
			pops = pops + 1
			if slice and pops % 100 == 0 and os.clock() > slice.sliceEnd then coroutine.yield() end
			local k = math.floor((id - 1) / WAYS) + 1
			local w = (id - 1) % WAYS + 1
			local o = open[k]
			local s, e = o[w * 2 - 1], o[w * 2]
			local ix, iz = math.floor((k - 1) / nz), (k - 1) % nz
			local db = toB(k, ix, iz)
			if loose then
				if db <= side then return true end
			else
				if db <= Air.OVER_B then
					local h = Floors.heightAt(b, x0 + ix * C, z0 + iz * C) + ground
					if h <= arc.top then
						local tl = fallT(arc, h)
						if t <= tl and e >= math.min(tl, last) - 0.02 then goal = id break end
					end
				end
				if not second and db <= side and math.max(t, s, pull0) <= e and lift(k, ix, iz) then second = id end
			end
			for _, st in ipairs(STEPS) do
				local jx, jz = ix + st[1], iz + st[2]
				if jx >= 0 and jx < nx and jz >= 0 and jz < nz then
					local d = st[3] * C / ws
					local k2 = jx * nz + jz + 1
					if t + d + (toB(k2, jx, jz) - side) / ws <= last then
						local o2 = timesOf(k2)
						for w2 = 1, #o2 / 2 do
							local at = math.max(t + d, o2[w2 * 2 - 1])
							if at <= o2[w2 * 2] and at - d <= e and at <= last then
								local id2 = (k2 - 1) * WAYS + w2
								if at < (best[id2] or math.huge) then
									best[id2] = at
									from[id2] = id
									put(at, id2)
								end
							end
						end
					end
				end
			end
		end
	end
	local id = goal or second
	if not id then return nil end
	local chain = {}
	while id do
		local k = math.floor((id - 1) / WAYS) + 1
		table.insert(chain, 1, { x0 + math.floor((k - 1) / nz) * C, z0 + (k - 1) % nz * C })
		id = from[id]
	end
	-- (straight from corner i, left at t, to j: when it gets there; nil when something is in the way. It waits where a
	-- square opens later: against the side of a ledge it is still rising past)
	local function straight(i, j, t)
		local p, q = chain[i], chain[j]
		local dx, dz = q[1] - p[1], q[2] - p[2]
		local len = math.sqrt(dx * dx + dz * dz)
		local n = math.max(1, math.ceil(len / (C / 2)))
		local dt = len / n / ws
		for m = 1, n do
			local f = m / n
			local o = timesOf(math.floor((p[1] + dx * f - x0) / C + 0.5) * nz + math.floor((p[2] + dz * f - z0) / C + 0.5) + 1)
			local at = nil
			for w = 1, #o, 2 do
				if o[w + 1] >= t + dt then at = math.max(t + dt, o[w]) break end
			end
			if not at or at > last then return nil end
			t = at
		end
		return t
	end
	local points, times = { chain[1] }, { 0 }
	local i, t = 1, 0
	while i < #chain do
		local j, at = #chain, nil
		while true do
			at = straight(i, j, t)
			if at or j == i + 1 then break end
			j = j - 1
		end
		t = at or t + C / ws
		points[#points + 1], times[#times + 1] = chain[j], t
		i = j
	end
	for n, p in ipairs(points) do points[n] = Vector3.new(p[1], a.y, p[2]) end
	points[1] = Vector3.new(points[1].X, Floors.heightAt(a, points[1].X, points[1].Z), points[1].Z)
	-- (the landing on b itself; a last corner right beside it is the landing)
	local over = Floors.nearest(b, points[#points], 0.2)
	if #points > 1 and goal then points[#points] = over
	else points[#points + 1], times[#times + 1] = over, t + (Vector3.new(over.X, a.y, over.Z) - points[#points]).Magnitude / ws end
	while #points - 2 > Air.CORNERS do
		-- (too many corners: the sharpest stay)
		local least, at = math.huge, 2
		for n = 2, #points - 1 do
			local u, v = points[n] - points[n - 1], points[n + 1] - points[n]
			u, v = Vector3.new(u.X, 0, u.Z), Vector3.new(v.X, 0, v.Z)
			local turn = (u.Magnitude < 1e-3 or v.Magnitude < 1e-3) and -1 or 1 - u.Unit:Dot(v.Unit)
			if turn < least then least, at = turn, n end
		end
		table.remove(points, at)
		table.remove(times, at)
	end
	return { points = points, times = times, late = arc.late, r = r, pull = goal == nil, cap = arc.capT ~= nil, pops = pops }
end

-- the studs from (x, z) to b on the ways the air leaves open to a body on its way down to it: round a wall, not through
-- it. Returns the function; nil from a spot b can't be reached from
function Air.field(grid, slice, fine)
	local a, b, nz, nx, C, x0, z0 = grid.a, grid.b, grid.nz, grid.nx, Air.CELL, grid.x0, grid.z0
	local r = Air.RADII[1]
	local lo = b.y + grid.lift
	local hi = math.max(arcOf(a.y + grid.ground, grid.body, 0).top, b.y + grid.ground)
	-- (shut: a wall over all the heights it could still get up from, or stand at)
	local shutK = {}
	local function isShut(k)
		local v = shutK[k]
		if v == nil then
			v = false
			local c = grid.list[k]
			if c then
				local hs, n = heightsOf(grid, c, r, false, true)
				local h = lo
				for i = 1, n do if hs[i * 2 - 1] <= h then h = math.max(h, hs[i * 2]) end end
				v = h >= hi
			end
			shutK[k] = v
		end
		return v
	end
	local best, done = {}, {}
	local put, take = heapOf()
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local d = beside(b, x0 + ix * C, z0 + iz * C)
			if d < C then
				local k = ix * nz + iz + 1
				if d == 0 or not isShut(k) then best[k] = d put(d, k) end
			end
		end
	end
	local pops = 0
	while true do
		local d, k = take()
		if not d then break end
		if not done[k] then
			done[k] = true
			pops = pops + 1
			if slice and pops % 100 == 0 and os.clock() > slice.sliceEnd then coroutine.yield() end
			local ix, iz = math.floor((k - 1) / nz), (k - 1) % nz
			for _, st in ipairs(STEPS) do
				local jx, jz = ix + st[1], iz + st[2]
				if jx >= 0 and jx < nx and jz >= 0 and jz < nz then
					local k2 = jx * nz + jz + 1
					local d2 = d + st[3] * C
					if d2 < (best[k2] or math.huge) and not isShut(k2) then best[k2] = d2 put(d2, k2) end
				end
			end
		end
	end
	-- (3.5, fine: not in steps of a square: the nearest of the ones around it and the way there. In half studs all flights that
	-- fell a little short looked the same, and none was a step nearer)
	if fine then return function(x, z)
		local fx, fz = (x - x0) / C, (z - z0) / C
		local ix, iz = math.floor(fx + 0.5), math.floor(fz + 0.5)
		if ix < 0 or iz < 0 or ix >= nx or iz >= nz then return nil end
		local d
		for jx = math.max(0, ix - 1), math.min(nx - 1, ix + 1) do
			for jz = math.max(0, iz - 1), math.min(nz - 1, iz + 1) do
				local e = best[jx * nz + jz + 1]
				if e then
					e = e + C * math.sqrt((fx - jx) * (fx - jx) + (fz - jz) * (fz - jz))
					if not d or e < d then d = e end
				end
			end
		end
		return d
	end end
	return function(x, z)
		local fx, fz = (x - x0) / C, (z - z0) / C
		local ix, iz = math.floor(fx + 0.5), math.floor(fz + 0.5)
		if ix < 0 or iz < 0 or ix >= nx or iz >= nz then return nil end
		-- (pressed against a wall it is in a shut square: the best one around it)
		local d = best[ix * nz + iz + 1]
		if not d then
			for _, st in ipairs(STEPS) do
				local jx, jz = ix + st[1], iz + st[2]
				local e = jx >= 0 and jx < nx and jz >= 0 and jz < nz and best[jx * nz + jz + 1]
				if e and (not d or e + st[3] * C < d) then d = e + st[3] * C end
			end
		end
		return d
	end
end

-- the ceilings over the takeoff a jump hits its head on, as the root heights it stops at, the widest first
local function ceilings(grid, arc)
	local count, caps = {}, {}
	local a, nz = grid.a, grid.nz
	local free = Sim.JUMP_CEIL_FLOOR - grid.head -- (lower ones swallow the jump)
	for k, c in pairs(grid.list) do
		if beside(a, grid.x0 + math.floor((k - 1) / nz) * Air.CELL, grid.z0 + (k - 1) % nz * Air.CELL) <= 2 then
			for i = 1, #c, N do
				local cap = c[i + 1] - grid.head
				if c[i] < 0.5 and cap > arc.h0 + free and cap < arc.top - 0.05 then
					local key = math.floor(cap * 20 + 0.5) / 20
					if not count[key] then count[key] = 0 caps[#caps + 1] = key end
					count[key] = count[key] + 1
				end
			end
		end
	end
	table.sort(caps, function(p, q) return count[p] > count[q] or (count[p] == count[q] and p < q) end)
	for i = #caps, Air.CAPS + 1, -1 do caps[i] = nil end
	return caps
end

-- the ways from a to b (at most `most`), the ones that come down on b before the ones lifted up at its edge, the ones
-- with the most room first; nil when there is none; then the second result says whether that is certain: no body gets
-- through, whatever it does. The third: the grid
-- harms (3.5): the damage bricks around: ways that keep off them, and only when there is none any way (grid.touch)
function Air.ways(a, b, body, world, slice, most, harms)
	local grid, sure = Air.grid(a, b, body, world, harms)
	if not grid then return nil, false end
	local out, none = Air.waysOf(grid, a, b, body, slice, most, sure)
	if not out and not grid.touch then
		grid.touch = true
		out, none = Air.waysOf(grid, a, b, body, slice, most, sure)
	end
	return out, none, grid
end
function Air.waysOf(grid, a, b, body, slice, most, sure)
	local h0 = a.y + grid.ground
	if not Air.search(grid, Air.LOOSE.r, looseArc(h0, body, b.y + math.min(0, grid.lift)), nil, slice) then return nil, sure end
	local out = {}
	local heads = ceilings(grid, arcOf(h0, body, 0))
	table.insert(heads, 1, false)
	for _, cap in ipairs(heads) do
		for _, late in ipairs(Air.LATES) do
			-- (and one from another takeoff)
			local arc, skip = arcOf(h0, body, late, cap or nil), {}
			for _ = 1, 2 do
				local w = Air.search(grid, Air.RADII[1], arc, skip, slice)
				if not w then break end
				for i = 2, #Air.RADII do
					local wide = Air.search(grid, Air.RADII[i], arc, skip, slice)
					if wide and (w.pull or not wide.pull) then w = wide break end
				end
				w.order = #out
				out[#out + 1] = w
				skip[1] = w.points[1]
			end
		end
	end
	if #out == 0 then return nil, false end
	table.sort(out, function(x, y)
		if x.pull ~= y.pull then return y.pull end
		if x.r ~= y.r then return x.r > y.r end
		return x.order < y.order
	end)
	for i = #out, (most or 4) + 1, -1 do out[i] = nil end
	return out, false
end

return Air
