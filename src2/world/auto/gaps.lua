-- ================================================================================================
--  AUTO COMPLETE: GAPS  (TASpectrum world, 3.37, docs/superpowers/specs/2026-12-20-camera-steered-jumps-design.md):
--  the ways between blockers seen from above. Each blocker's footprint is its top-view rectangle (a ball or an
--  upright cylinder as its square) grown by half the body's width; a path from p to q runs straight between
--  footprint corners and never through a footprint's inside (touching a corner or running along an edge is fine).
--  Corners inside another footprint are dropped: footprints that overlap close the gap between them. Gaps.paths gives
--  the K shortest such paths (Yen's method over the corners' visibility graph), shortest first.
--  path = { points = { Vector3 } (flat, at p's height), len }
-- ================================================================================================
local Gaps = {}
Gaps.SLACK = 4 -- (studs the blocker search reaches past the straight line, each way)
local EPS = 1e-6

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the part's world-space half extents (its axis-aligned bounding box)
local function halfBox(part)
	local cf, h = part.CFrame, part.Size / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	return Vector3.new(math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
		math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
		math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z)
end

-- the 4 flat corners of part's top-view outline grown by grow, counter-clockwise seen from above
function Gaps.footprint(part, grow)
	local cf, size = part.CFrame, part.Size
	local c = flat(cf.Position)
	local U, V, hu, hv
	local round = nil
	if part:IsA("Part") and part.Shape == Enum.PartType.Ball then round = math.min(size.X, size.Y, size.Z) / 2 end
	if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder and math.abs(cf.RightVector.Y) > 0.98 then
		round = math.min(size.Y, size.Z) / 2
	end
	if round then
		U, V, hu, hv = Vector3.xAxis, Vector3.zAxis, round, round
	else
		local axes, half = { cf.RightVector, cf.UpVector, cf.LookVector }, { size.X / 2, size.Y / 2, size.Z / 2 }
		local up = 1
		for i = 2, 3 do if math.abs(axes[i].Y) > math.abs(axes[up].Y) then up = i end end
		local ia, ib = up % 3 + 1, (up + 1) % 3 + 1
		U, V = flat(axes[ia]), flat(axes[ib])
		hu, hv = half[ia] * U.Magnitude, half[ib] * V.Magnitude
		U = U.Magnitude > EPS and U.Unit or Vector3.xAxis
		V = V.Magnitude > EPS and V.Unit or Vector3.zAxis
	end
	hu, hv = hu + grow, hv + grow
	local pts = { c + U * hu + V * hv, c - U * hu + V * hv, c - U * hu - V * hv, c + U * hu - V * hv }
	-- (counter-clockwise from above: the signed area with x and z)
	local area = 0
	for i = 1, 4 do
		local a, b = pts[i], pts[i % 4 + 1]
		area = area + (a.X * b.Z - b.X * a.Z)
	end
	if area < 0 then pts = { pts[4], pts[3], pts[2], pts[1] } end
	return pts
end

-- the collidable parts near the straight line p..q whose height range overlaps feetY..topY (exclude: not these)
function Gaps.blockers(p, q, feetY, topY, exclude)
	local mid = (p + q) / 2
	local size = Vector3.new(math.abs(q.X - p.X) + 2 * Gaps.SLACK, math.max(topY - feetY, 0.1), math.abs(q.Z - p.Z) + 2 * Gaps.SLACK)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude or {}
	local ok, found = pcall(function()
		return workspace:GetPartBoundsInBox(CFrame.new(mid.X, (feetY + topY) / 2, mid.Z), size, params)
	end)
	local out = {}
	if not ok or not found then return out end
	for _, part in ipairs(found) do
		if part.CanCollide then
			local h = halfBox(part)
			local y = part.Position.Y
			if y + h.Y > feetY + EPS and y - h.Y < topY - EPS then out[#out + 1] = part end
		end
	end
	return out
end

-- (does the flat segment a..b pass through the inside of the convex polygon poly? separating axes)
local function project(pts, ax)
	local lo, hi = math.huge, -math.huge
	for _, v in ipairs(pts) do
		local d = v.X * ax.X + v.Z * ax.Z
		if d < lo then lo = d end
		if d > hi then hi = d end
	end
	return lo, hi
end
local function crosses(a, b, poly)
	local seg = { a, b }
	local axes = {}
	local e = b - a
	if e.Magnitude > EPS then
		-- (across the segment it has no width: it is inside only when the polygon reaches past it on both sides)
		local nn = Vector3.new(-e.Z, 0, e.X).Unit
		local s = a.X * nn.X + a.Z * nn.Z
		local l2, h2 = project(poly, nn)
		if s <= l2 + EPS or s >= h2 - EPS then return false end
	end
	for i = 1, #poly do
		local d = poly[i % #poly + 1] - poly[i]
		axes[#axes + 1] = Vector3.new(-d.Z, 0, d.X)
	end
	for _, ax in ipairs(axes) do
		local m = ax.Magnitude
		if m > EPS then
			local n = ax / m
			local l1, h1 = project(seg, n)
			local l2, h2 = project(poly, n)
			if h1 <= l2 + EPS or l1 >= h2 - EPS then return false end
		end
	end
	return true
end
local function insidePoly(v, poly)
	for i = 1, #poly do
		local a, b = poly[i], poly[i % #poly + 1]
		local cr = (b.X - a.X) * (v.Z - a.Z) - (b.Z - a.Z) * (v.X - a.X)
		if cr <= EPS then return false end
	end
	return true
end
-- (inside or on the edge: a corner on another outline's edge is where two outlines touch, a pinch with no room)
local function onOrInside(v, poly)
	for i = 1, #poly do
		local a, b = poly[i], poly[i % #poly + 1]
		local cr = (b.X - a.X) * (v.Z - a.Z) - (b.Z - a.Z) * (v.X - a.X)
		if cr < -EPS then return false end
	end
	return true
end

-- up to k shortest paths from p to q round the polygons (flat, at p's height), each at most maxLen long
-- (slice: the planner's { sliceEnd }: yields once os.clock passes it, inside a coroutine)
function Gaps.paths(p, q, polys, k, maxLen, slice)
	local y = p.Y
	local nodes = { Vector3.new(p.X, y, p.Z), Vector3.new(q.X, y, q.Z) }
	for pi, poly in ipairs(polys) do
		for _, c in ipairs(poly) do
			local keep = true
			for oi, other in ipairs(polys) do
				if oi ~= pi and onOrInside(c, other) then keep = false break end
			end
			if keep then nodes[#nodes + 1] = Vector3.new(c.X, y, c.Z) end
		end
	end
	local n = #nodes
	local vis = {}
	local fl = {}
	for i = 1, n do fl[i] = flat(nodes[i]) end
	local function seen(i, j)
		if i > j then i, j = j, i end
		local key = i * 4096 + j
		local v = vis[key]
		if v == nil then
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			v = true
			local a, b = fl[i], fl[j]
			for _, poly in ipairs(polys) do
				if crosses(a, b, poly) then v = false break end
			end
			vis[key] = v
		end
		return v
	end
	local function dist(i, j) return (fl[i] - fl[j]).Magnitude end
	-- (Dijkstra from s to node 2, without the nodes in gone and the edges in cut)
	local function shortest(s, gone, cut)
		local d, prev, done = { [s] = 0 }, {}, {}
		while true do
			local u, best = nil, math.huge
			for i, v in pairs(d) do if not done[i] and v < best then u, best = i, v end end
			if not u then return nil end
			if u == 2 then break end
			done[u] = true
			for j = 1, n do
				if j ~= u and not done[j] and not gone[j] and not (cut[u] and cut[u][j]) and seen(u, j) then
					local nd = best + dist(u, j)
					if nd < (d[j] or math.huge) - EPS then d[j], prev[j] = nd, u end
				end
			end
		end
		local path, at = {}, 2
		while at do table.insert(path, 1, at); at = prev[at] end
		return path, d[2]
	end
	local function lenOf(path)
		local l = 0
		for i = 1, #path - 1 do l = l + dist(path[i], path[i + 1]) end
		return l
	end
	local function key(path) return table.concat(path, ",") end
	local first = shortest(1, {}, {})
	if not first then return {} end
	local A, B, known = { first }, {}, { [key(first)] = true }
	while #A < k do
		local last = A[#A]
		for i = 1, #last - 1 do
			local spur = last[i]
			local root = table.move(last, 1, i, 1, {})
			local cut, gone = {}, {}
			for _, pa in ipairs(A) do
				local same = #pa > i
				for r = 1, i do if pa[r] ~= root[r] then same = false break end end
				if same then
					cut[spur] = cut[spur] or {}
					cut[spur][pa[i + 1]] = true
				end
			end
			for r = 1, i - 1 do gone[root[r]] = true end
			local tail = shortest(spur, gone, cut)
			if tail then
				local full = table.move(root, 1, i - 1, 1, {})
				for _, v in ipairs(tail) do full[#full + 1] = v end
				local kk = key(full)
				if not known[kk] then known[kk] = true; B[#B + 1] = { full, lenOf(full) } end
			end
		end
		if #B == 0 then break end
		local bi = 1
		for i = 2, #B do if B[i][2] < B[bi][2] then bi = i end end
		A[#A + 1] = table.remove(B, bi)[1]
	end
	local out = {}
	for _, path in ipairs(A) do
		local l = lenOf(path)
		if l <= maxLen + EPS then
			local pts = {}
			for _, i in ipairs(path) do pts[#pts + 1] = nodes[i] end
			out[#out + 1] = { points = pts, len = l }
		end
	end
	return out
end

return Gaps
