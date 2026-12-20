-- ================================================================================================
-- TASpectrum 3.37, Auto Complete: paths between blockers (world/auto/gaps): footprints, the K shortest paths round
-- grown footprints, a gap the body can't fit, the length cap, and which parts count as blockers (headless)
-- ================================================================================================
check(boot(30), "boots")
local Gaps = __T3("world/auto/gaps")
local folder = Instance.new("Folder")
folder.Name = "AutoGapsWorld"
folder.Parent = workspace
local Y = 200
local GROW = 1.1
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
-- (does the flat segment a..b pass through the inside of the convex polygon poly?)
local function crosses(a, b, poly)
	for i = 1, 20 do
		local u = i / 21
		local x = a:Lerp(b, u)
		local inside = true
		local sign = nil
		for k = 1, #poly do
			local c, d = poly[k], poly[k % #poly + 1]
			local e, w = flat(d - c), flat(x - c)
			local cr = e.X * w.Z - e.Z * w.X
			if math.abs(cr) < 1e-6 then inside = false break end
			local s = cr > 0
			if sign == nil then sign = s elseif sign ~= s then inside = false break end
		end
		if inside then return true end
	end
	return false
end
local function clearOf(path, polys)
	for i = 1, #path.points - 1 do
		for _, poly in ipairs(polys) do
			if crosses(path.points[i], path.points[i + 1], poly) then return false end
		end
	end
	return true
end
local p0, q0 = Vector3.new(0, Y, 0), Vector3.new(10, Y, 0)

section("straight line clear: one path, no corners")
do
	local ps = Gaps.paths(p0, q0, {}, 3, 100)
	eq(#ps, 1, "one path")
	eq(#ps[1].points, 2, "two points")
	check(math.abs(ps[1].len - 10) < 1e-9, "its length")
end

section("one pole in the way")
do
	local pole = part("Pole", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, 0))
	local polys = { Gaps.footprint(pole, GROW) }
	local ps = Gaps.paths(p0, q0, polys, 3, 100)
	check(#ps >= 2, "at least two paths (" .. #ps .. ")")
	for i, pa in ipairs(ps) do check(clearOf(pa, polys), "path " .. i .. " clear of the pole") end
	eq(#ps[1].points, 4, "path 1: round two corners")
	eq(#ps[2].points, 4, "path 2: round two corners")
	check(ps[1].points[2].Z * ps[2].points[2].Z < 0, "either side")
	check(ps[1].len <= ps[2].len, "shortest first")
	clear()
end

section("three poles: K = 3")
do
	local polys = {}
	for _, xz in ipairs({ { 3, 0 }, { 5, 1.8 }, { 7, -1.8 } }) do
		polys[#polys + 1] = Gaps.footprint(part("Pole", Vector3.new(0.5, 20, 0.5), Vector3.new(xz[1], Y + 10, xz[2])), GROW)
	end
	local ps = Gaps.paths(p0, q0, polys, 3, 100)
	eq(#ps, 3, "three paths")
	local okSorted, okClear, distinct = true, true, true
	for i, pa in ipairs(ps) do
		if i > 1 and pa.len < ps[i - 1].len - 1e-9 then okSorted = false end
		if not clearOf(pa, polys) then okClear = false end
		for j = 1, i - 1 do
			local same = #pa.points == #ps[j].points
			if same then for k, v in ipairs(pa.points) do if (v - ps[j].points[k]).Magnitude > 1e-6 then same = false end end end
			if same then distinct = false end
		end
	end
	check(okSorted, "sorted by length")
	check(okClear, "every path clear of every pole")
	check(distinct, "all different")
	clear()
end

section("touching footprints close the gap")
do
	local a = part("PoleA", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, 1))
	local b = part("PoleB", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, -1))
	local polys = { Gaps.footprint(a, GROW), Gaps.footprint(b, GROW) }
	local ps = Gaps.paths(p0, q0, polys, 3, 100)
	local between = false
	for _, pa in ipairs(ps) do
		for i = 1, #pa.points - 1 do
			local u, v = pa.points[i], pa.points[i + 1]
			if (u.X - 5) * (v.X - 5) <= 0 and math.abs(u.X - v.X) > 1e-9 then
				local z = u.Z + (v.Z - u.Z) * (5 - u.X) / (v.X - u.X)
				if math.abs(z) < 1 then between = true end
			end
		end
	end
	check(#ps > 0, "a way round outside")
	check(not between, "no path between the poles")
	clear()
end

section("maxLen")
do
	local pole = part("Pole", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, 0))
	eq(#Gaps.paths(p0, q0, { Gaps.footprint(pole, GROW) }, 3, 10.1), 0, "too long: none")
	clear()
end

section("a low slab is not a blocker")
do
	local takeoff = part("Takeoff", Vector3.new(2, 1, 2), Vector3.new(0, Y - 0.5, 0))
	local slab = part("Slab", Vector3.new(4, 1, 4), Vector3.new(5, Y - 2.5, 0))
	local pole = part("Pole", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, 0))
	local bs = Gaps.blockers(p0, q0, Y, Y + 12, { takeoff })
	local has = {}
	for _, b in ipairs(bs) do has[b.Name] = true end
	check(has.Pole, "the pole")
	check(not has.Slab, "not the slab under the jump")
	check(not has.Takeoff, "not the excluded takeoff")
	clear()
end

section("footprint of a rotated part")
do
	local pt = part("Turned", Vector3.new(4, 10, 1), Vector3.new(0, Y, 0))
	pt.CFrame = CFrame.new(0, Y, 0) * CFrame.Angles(0, math.rad(45), 0)
	local fp = Gaps.footprint(pt, 0)
	eq(#fp, 4, "four corners")
	local ok = true
	for _, c in ipairs(fp) do
		local found = false
		for _, sx in ipairs({ 2, -2 }) do
			for _, sz in ipairs({ 0.5, -0.5 }) do
				local w = pt.CFrame:PointToWorldSpace(Vector3.new(sx, 0, sz))
				if math.abs(w.X - c.X) < 1e-6 and math.abs(w.Z - c.Z) < 1e-6 then found = true end
			end
		end
		if not found then ok = false end
	end
	check(ok, "the rotated corners")
	clear()
end

section("footprints exactly touching close the gap (review)")
do
	-- (poles at z +-1.6, 1 wide, grown 1.1: the outlines meet on z = 0)
	local a = part("PoleA", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, 1.6))
	local b = part("PoleB", Vector3.new(1, 20, 1), Vector3.new(5, Y + 10, -1.6))
	local polys = { Gaps.footprint(a, GROW), Gaps.footprint(b, GROW) }
	local ps = Gaps.paths(p0, q0, polys, 3, 100)
	local between, zeroLeg = false, false
	for _, pa in ipairs(ps) do
		for i = 1, #pa.points - 1 do
			local u, v = pa.points[i], pa.points[i + 1]
			if flat(v - u).Magnitude < 1e-6 then zeroLeg = true end
			if math.abs(u.Z) < 1e-3 and u.X > 3 and u.X < 7 then between = true end
		end
	end
	check(#ps > 0, "ways round the outside (" .. #ps .. ")")
	check(not between, "none through the touching point")
	check(not zeroLeg, "no zero-length legs")
	clear()
end

section("spread over frames: yields when the slice is used up (review)")
do
	local polys = {}
	for k = 1, 12 do
		local pp = part("Pole", Vector3.new(0.5, 20, 0.5), Vector3.new(1 + k * 0.7, Y + 10, (k % 3 - 1) * 1.5))
		polys[#polys + 1] = Gaps.footprint(pp, GROW)
	end
	local whole = Gaps.paths(p0, q0, polys, 3, 100)
	local slice = { sliceEnd = -math.huge }
	local yields, res = 0, nil
	local co = coroutine.create(function() return Gaps.paths(p0, q0, polys, 3, 100, slice) end)
	while true do
		local ok, r = coroutine.resume(co)
		check(ok, "runs (" .. tostring(r) .. ")")
		if not ok or coroutine.status(co) == "dead" then res = r break end
		yields = yields + 1
		if yields > 100000 then break end
	end
	check(yields > 0, "yielded (" .. yields .. ")")
	local same = res and #res == #whole
	if same then for i = 1, #whole do if math.abs(res[i].len - whole[i].len) > 1e-9 then same = false end end end
	check(same, "the same paths as in one go")
	clear()
end

finish()
