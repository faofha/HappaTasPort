-- ================================================================================================
--  TRAJECTORY CONTACT  (TASpectrum world, V3.5): the body against walls in the air in shift lock, as a rigid body.
--  Roblox lets a body in shift lock spin and lean like any part and only puts its yaw back to the camera once a frame, so
--  a wall doesn't just stop it: its corner is thrown back by the speed the corner had, spin included. All of this was
--  measured live, step by step, on lone walls (R6, 240 FPS):
--    - AutoRotate goes on turning it toward where it walks: strafing it spins at a steady 8 rad/s though it never turns,
--      so its corners go up to 8 stud/s faster or slower than its middle. Only falling: walking, on a floor or just off
--      its edge, and in the jump's own frame it doesn't spin; then 3.33, 5.28, 6.41, 7.07 .. step by step.
--    - A corner that comes in at over 1 stud/s goes back at the elasticity's share of that; friction takes speed along
--      the wall, up to its share of the push. What the push turns, the humanoid stands up again (BALANCE).
--    - Unstick: falling, once UNSTICK_WAIT s have gone by without UNSTICK_DROP studs down, whatever it touches pushes it away
--      from the points it touches at, up to UNSTICK_MOST x gravity, and the keys can't press it on there any more. In a
--      jump that is the whole way until it is under where it left.
--  Pure numbers: no engine, no instances. The body is a list of boxes; a wall is a box { x, y, z, r (its rotation, 9 numbers
--  by rows), hx, hy, hz (half its size), mu, el (friction and elasticity with the body) }.
-- ================================================================================================
local Contact = {}

Contact.MARGIN = 0.005 -- (studs apart that still count as touching)
Contact.BOUNCE_SPEED = 1
Contact.PUSH, Contact.SLOP = 0.7, 0.001 -- (each step takes this share of what is further in than SLOP back out)
Contact.SWEEPS, Contact.SETTLED = 12, 1e-7 -- (rounds over the points; none more once one changes no speed by more than this)
Contact.TURN_KEEP, Contact.TURN_GAIN, Contact.TURN_CAP = 1 - 100 / 240, 800 / 240, 1
Contact.BALANCE = 5000 / 240
Contact.UNSTICK_DROP, Contact.UNSTICK_WAIT, Contact.UNSTICK_MOST = 0.5, 0.1, 4
Contact.UNSTICK_UP, Contact.UNSTICK_DOWN = 0.1, 0.9
-- (R6: the middle of its mass under the root; its inertia about x, y, z over its mass)
Contact.OPPOSITE = -0.5 -- (two pushes this much against each other: Contact.squeezed)
Contact.SQUARE = math.cos(math.rad(2)) -- (this square on a wall: Contact.square)
Contact.COM = 0.2778
Contact.INERTIA = { 1.451, 0.861, 2.145 }

local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max

-- a box's data for the test: middle, axes (columns of its rotation), half sizes
local function face(px, py, pz, nx, ny, nz, depth, out, wall)
	local n = out.n + 1
	out.n = n
	local c = out[n]
	if not c then c = {}; out[n] = c end
	c.x, c.y, c.z, c.nx, c.ny, c.nz, c.depth, c.wall = px, py, pz, nx, ny, nz, depth, wall
	c.jn, c.tx, c.ty, c.tz = 0, 0, 0, 0
end

-- where box A (the body's: ax.. its middle, a its rotation, half sizes) touches box B: points with the normal out of B,
-- added to out. The separating axis test, then the touching faces cut to each other. mx, my, mz (known: how it moved in
-- the step before): the face it came in through is the one that counts, however deep it is in by now (live, a corner 0.04
-- past a wall's side and 0.02 past its end, flying along the end: thrown back by the side, 7 of 7)
local poly, poly2 = {}, {}
function Contact.boxes(ax, ay, az, a, ha, B, margin, out, mx, my, mz)
	local b = B.r
	local dx, dy, dz = B.x - ax, B.y - ay, B.z - az
	local hb1, hb2, hb3 = B.hx, B.hy, B.hz
	local hbs = B.hs
	if not hbs then hbs = { hb1, hb2, hb3 }; B.hs = hbs end
	local best, code, nx, ny, nz = -math.huge, 0, 0, 0, 0
	local last, lcode, lx0, ly0, lz0 = 0, 0, 0, 0, 0 -- (the face it came through last, in shares of the step)
	-- R[i][j] = a_i . b_j
	local r11 = a[1] * b[1] + a[4] * b[4] + a[7] * b[7]
	local r12 = a[1] * b[2] + a[4] * b[5] + a[7] * b[8]
	local r13 = a[1] * b[3] + a[4] * b[6] + a[7] * b[9]
	local r21 = a[2] * b[1] + a[5] * b[4] + a[8] * b[7]
	local r22 = a[2] * b[2] + a[5] * b[5] + a[8] * b[8]
	local r23 = a[2] * b[3] + a[5] * b[6] + a[8] * b[9]
	local r31 = a[3] * b[1] + a[6] * b[4] + a[9] * b[7]
	local r32 = a[3] * b[2] + a[6] * b[5] + a[9] * b[8]
	local r33 = a[3] * b[3] + a[6] * b[6] + a[9] * b[9]
	local ta1, ta2, ta3 = dx * a[1] + dy * a[4] + dz * a[7], dx * a[2] + dy * a[5] + dz * a[8], dx * a[3] + dy * a[6] + dz * a[9]
	local ha1, ha2, ha3 = ha[1], ha[2], ha[3]
	-- (apart along any of the six faces' ways: most walls near it are)
	local q11, q12, q13, q21, q22, q23, q31, q32, q33 = abs(r11), abs(r12), abs(r13), abs(r21), abs(r22), abs(r23), abs(r31), abs(r32), abs(r33)
	local tb1, tb2, tb3 = dx * b[1] + dy * b[4] + dz * b[7], dx * b[2] + dy * b[5] + dz * b[8], dx * b[3] + dy * b[6] + dz * b[9]
	local sb1 = abs(tb1) - (hb1 + (ha1 * q11 + ha2 * q21 + ha3 * q31))
	if sb1 > margin then return end
	local sb3 = abs(tb3) - (hb3 + (ha1 * q13 + ha2 * q23 + ha3 * q33))
	if sb3 > margin then return end
	local sb2 = abs(tb2) - (hb2 + (ha1 * q12 + ha2 * q22 + ha3 * q32))
	if sb2 > margin then return end
	local sa1 = abs(ta1) - (ha1 + (hb1 * q11 + hb2 * q12 + hb3 * q13))
	if sa1 > margin then return end
	local sa3 = abs(ta3) - (ha3 + (hb1 * q31 + hb2 * q32 + hb3 * q33))
	if sa3 > margin then return end
	local sa2 = abs(ta2) - (ha2 + (hb1 * q21 + hb2 * q22 + hb3 * q23))
	if sa2 > margin then return end
	-- (B's faces first: a wall's face wins a tie)
	for i = 1, 6 do
		local s, t, f, k3, tie
		if i == 1 then s, t = sb1, tb1 elseif i == 2 then s, t = sb2, tb2 elseif i == 3 then s, t = sb3, tb3
		elseif i == 4 then s, t = sa1, ta1 elseif i == 5 then s, t = sa2, ta2 else s, t = sa3, ta3 end
		if i <= 3 then f, k3, tie = b, i, 0 else f, k3, tie = a, i - 3, 1e-4 end
		local k = t < 0 and 1 or -1 -- (out of B toward A)
		if s > best + tie then best, code, nx, ny, nz = s, i, f[k3] * k, f[k3 + 3] * k, f[k3 + 6] * k end
		if mx and s <= 0 then
			local into = -k * (mx * f[k3] + my * f[k3 + 3] + mz * f[k3 + 6])
			if s + into > 0 and (s + into) / into > last + tie then last, lcode, lx0, ly0, lz0 = (s + into) / into, i, f[k3] * k, f[k3 + 3] * k, f[k3 + 6] * k end
		end
	end
	-- (edge against edge: it has to be clearly less far in than any face)
	-- (their reach and how far apart they are, from the turns r11 .. and the middle's place: a_i x b_j has no part along either)
	for i = 1, 3 do
		local hm, hn, tm, tn, m1, m2, m3, n1, n2, n3, i1, i2, i3
		if i == 1 then hm, hn, tm, tn, i1, i2, i3, m1, m2, m3, n1, n2, n3 = ha2, ha3, ta2, ta3, r11, r12, r13, r21, r22, r23, r31, r32, r33
		elseif i == 2 then hm, hn, tm, tn, i1, i2, i3, m1, m2, m3, n1, n2, n3 = ha3, ha1, ta3, ta1, r21, r22, r23, r31, r32, r33, r11, r12, r13
		else hm, hn, tm, tn, i1, i2, i3, m1, m2, m3, n1, n2, n3 = ha1, ha2, ta1, ta2, r31, r32, r33, r11, r12, r13, r21, r22, r23 end
		for j = 1, 3 do
			local e, mj, nj, hp, hq, ep, eq
			if j == 1 then e, mj, nj, hp, hq, ep, eq = i1, m1, n1, hb2, hb3, i2, i3
			elseif j == 2 then e, mj, nj, hp, hq, ep, eq = i2, m2, n2, hb3, hb1, i3, i1
			else e, mj, nj, hp, hq, ep, eq = i3, m3, n3, hb1, hb2, i1, i2 end
			local l2 = 1 - e * e
			if l2 > 0.0025 then
				local l = sqrt(l2)
				local d = tn * mj - tm * nj
				local s = (abs(d) - hm * abs(nj) - hn * abs(mj) - hp * abs(eq) - hq * abs(ep)) / l
				if s > margin then return end
				if s > best * 0.95 + 0.001 and s > best + 0.001 then
					local k = (d < 0 and 1 or -1) / l
					local ux, uy, uz, vx, vy, vz = a[i], a[i + 3], a[i + 6], b[j], b[j + 3], b[j + 6]
					best, code, nx, ny, nz = s, 6 + (i - 1) * 3 + j, (uy * vz - uz * vy) * k, (uz * vx - ux * vz) * k, (ux * vy - uy * vx) * k
				end
			end
		end
	end
	if lcode > 0 and code <= 6 then code, nx, ny, nz = lcode, lx0, ly0, lz0 end
	if code > 6 then
		local i, j = math.floor((code - 7) / 3) + 1, (code - 7) % 3 + 1
		-- (the nearest points of the two edges)
		local px, py, pz, qx, qy, qz = ax, ay, az, B.x, B.y, B.z
		for k = 1, 3 do
			if k ~= i then
				local s = (a[k] * nx + a[k + 3] * ny + a[k + 6] * nz) > 0 and -ha[k] or ha[k]
				px, py, pz = px + a[k] * s, py + a[k + 3] * s, pz + a[k + 6] * s
			end
			if k ~= j then
				local s = (b[k] * nx + b[k + 3] * ny + b[k + 6] * nz) > 0 and hbs[k] or -hbs[k]
				qx, qy, qz = qx + b[k] * s, qy + b[k + 3] * s, qz + b[k + 6] * s
			end
		end
		local ux, uy, uz, vx, vy, vz = a[i], a[i + 3], a[i + 6], b[j], b[j + 3], b[j + 6]
		local wx, wy, wz = qx - px, qy - py, qz - pz
		local uv = ux * vx + uy * vy + uz * vz
		local q1, q2 = ux * wx + uy * wy + uz * wz, -(vx * wx + vy * wy + vz * wz)
		local d = 1 - uv * uv
		if d < 1e-4 then return end
		local al = (q1 + uv * q2) / d
		face(px + ux * al, py + uy * al, pz + uz * al, nx, ny, nz, -best, out, B)
		return
	end
	-- a face: the reference box's face, the other's most turned to it, cut to the reference's sides
	local refB = code <= 3
	local rx, ry, rz, R, hr, ox, oy, oz, O, ho, ri, fx, fy, fz
	if refB then rx, ry, rz, R, hr, ox, oy, oz, O, ho, ri, fx, fy, fz = B.x, B.y, B.z, b, hbs, ax, ay, az, a, ha, code, nx, ny, nz
	else rx, ry, rz, R, hr, ox, oy, oz, O, ho, ri, fx, fy, fz = ax, ay, az, a, ha, B.x, B.y, B.z, b, hbs, code - 3, -nx, -ny, -nz end
	local bi, bd = 1, -1
	for k = 1, 3 do
		local d = abs(O[k] * fx + O[k + 3] * fy + O[k + 6] * fz)
		if d > bd then bi, bd = k, d end
	end
	local sg = (O[bi] * fx + O[bi + 3] * fy + O[bi + 6] * fz) > 0 and -ho[bi] or ho[bi]
	local cx, cy, cz = ox + O[bi] * sg, oy + O[bi + 3] * sg, oz + O[bi + 6] * sg
	local k1, k2 = bi % 3 + 1, (bi + 1) % 3 + 1
	local h1, h2, n = ho[k1], ho[k2], 12
	local ux, uy, uz, vx, vy, vz = O[k1] * h1, O[k1 + 3] * h1, O[k1 + 6] * h1, O[k2] * h2, O[k2 + 3] * h2, O[k2 + 6] * h2
	poly[1], poly[2], poly[3] = cx + ux + vx - rx, cy + uy + vy - ry, cz + uz + vz - rz
	poly[4], poly[5], poly[6] = cx - ux + vx - rx, cy - uy + vy - ry, cz - uz + vz - rz
	poly[7], poly[8], poly[9] = cx - ux - vx - rx, cy - uy - vy - ry, cz - uz - vz - rz
	poly[10], poly[11], poly[12] = cx + ux - vx - rx, cy + uy - vy - ry, cz + uz - vz - rz
	for q = 1, 2 do
		local k = (ri + q - 1) % 3 + 1
		local ex, ey, ez, lim = R[k], R[k + 3], R[k + 6], hr[k]
		-- (all of it between these two sides, as mostly: nothing to cut)
		local cut = false
		for p = 1, n, 3 do
			local d = poly[p] * ex + poly[p + 1] * ey + poly[p + 2] * ez
			if d > lim or d < -lim then cut = true break end
		end
		for side = -1, cut and 1 or -2, 2 do
			local m = 0
			for p = 1, n, 3 do
				local p2 = p + 3 > n and 1 or p + 3
				local x1, y1, z1, x2, y2, z2 = poly[p], poly[p + 1], poly[p + 2], poly[p2], poly[p2 + 1], poly[p2 + 2]
				local d1 = side * (x1 * ex + y1 * ey + z1 * ez) - lim
				local d2 = side * (x2 * ex + y2 * ey + z2 * ez) - lim
				if d1 <= 0 then poly2[m + 1], poly2[m + 2], poly2[m + 3] = x1, y1, z1; m = m + 3 end
				if (d1 < 0 and d2 > 0) or (d1 > 0 and d2 < 0) then
					local f = d1 / (d1 - d2)
					poly2[m + 1], poly2[m + 2], poly2[m + 3] = x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, z1 + (z2 - z1) * f
					m = m + 3
				end
			end
			poly, poly2, n = poly2, poly, m
			if n == 0 then return end
		end
	end
	for p = 1, n, 3 do
		local x, y, z = poly[p], poly[p + 1], poly[p + 2]
		local depth = hr[ri] - (x * fx + y * fy + z * fz)
		if depth > -margin then face(x + rx, y + ry, z + rz, nx, ny, nz, depth, out, B) end
	end
end

-- a turn of r (9 numbers) by the small spin w * h
local function turned(r, wx, wy, wz)
	local a = sqrt(wx * wx + wy * wy + wz * wz)
	if a < 1e-9 then return r end
	local x, y, z = wx / a, wy / a, wz / a
	local c, s = math.cos(a), math.sin(a)
	local t = 1 - c
	local q1, q2, q3, q4, q5, q6, q7, q8, q9 = t * x * x + c, t * x * y - s * z, t * x * z + s * y,
		t * x * y + s * z, t * y * y + c, t * y * z - s * x, t * x * z - s * y, t * y * z + s * x, t * z * z + c
	return { q1 * r[1] + q2 * r[4] + q3 * r[7], q1 * r[2] + q2 * r[5] + q3 * r[8], q1 * r[3] + q2 * r[6] + q3 * r[9],
		q4 * r[1] + q5 * r[4] + q6 * r[7], q4 * r[2] + q5 * r[5] + q6 * r[8], q4 * r[3] + q5 * r[6] + q6 * r[9],
		q7 * r[1] + q8 * r[4] + q9 * r[7], q7 * r[2] + q8 * r[5] + q9 * r[8], q7 * r[3] + q8 * r[6] + q9 * r[9] }
end

-- a body: `boxes` = { { up (its middle over the root), hx, hy, hz } }
function Contact.new(boxes)
	return { boxes = boxes or { { 0, 1, 1, 0.5 } }, r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0,
		wx = 0, wy = 0, wz = 0, unstick = 0, dropY = math.huge, dropT = 0, points = { n = 0 }, touching = false }
end

-- the spin it has `steps` steps into a fall, turn = the angle from where it faces to where it walks
function Contact.spun(turn, steps)
	return Contact.TURN_GAIN * max(-Contact.TURN_CAP, min(Contact.TURN_CAP, turn)) * (1 - Contact.TURN_KEEP ^ steps) / (1 - Contact.TURN_KEEP)
end

-- its fall begins here (the humanoid's state just became Freefall): the unstick rule starts over
function Contact.falling(s)
	s.unstick, s.dropY, s.dropT = 0, s.y, 0
end

-- the yaw put back to the camera (Roblox does it once a frame, the lean stays): yaw about +Y, radians
function Contact.face(s, yaw)
	local r = s.r
	local by = yaw - math.atan2(r[3], r[9])
	if abs(by) < 1e-9 then return end
	local c, n = math.cos(by), math.sin(by)
	s.r = { c * r[1] + n * r[7], c * r[2] + n * r[8], c * r[3] + n * r[9], r[4], r[5], r[6], c * r[7] - n * r[1], c * r[8] - n * r[2], c * r[9] - n * r[3] }
end

-- a wall's box from a part's CFrame, Size and physical properties (nil: Plastic), against a body of Plastic
function Contact.wall(cf, size, pp, part)
	local p, r, u, l = cf.Position, cf.RightVector, cf.UpVector, cf.LookVector
	local f, fw, e, ew = 0.3, 1, 0.5, 1
	if pp then f, fw, e, ew = pp.Friction, pp.FrictionWeight, pp.Elasticity, pp.ElasticityWeight end
	return { x = p.X, y = p.Y, z = p.Z, r = { r.X, u.X, -l.X, r.Y, u.Y, -l.Y, r.Z, u.Z, -l.Z }, hx = size.X / 2, hy = size.Y / 2, hz = size.Z / 2,
		mu = (0.3 + f * fw) / (1 + fw), el = (0.5 + e * ew) / (1 + ew), part = part }
end

-- walls (or anything with x, y, z) in one order, whatever order the engine lists them in: against two at once the pushes are worked
-- out one after the other, and the same move ended up to 0.4 studs elsewhere the other way round
local function before(p, q)
	if p.x ~= q.x then return p.x < q.x end
	if p.z ~= q.z then return p.z < q.z end
	return p.y < q.y
end
function Contact.sorted(walls)
	if #walls > 1 then table.sort(walls, before) end
	return walls
end

-- where it touches the walls (a list of boxes) now: s.points; how many. h: the step its speed brought it here in (nil: it
-- stood here)
function Contact.touch(s, walls, h)
	local r, out = s.r, s.points
	local mx, my, mz
	if h then mx, my, mz = s.vx * h, s.vy * h, s.vz * h end
	out.n = 0
	for i = 1, #walls do
		local B = walls[i]
		for k = 1, #s.boxes do
			local b = s.boxes[k]
			local up = b[1]
			local ha = b.h
			if not ha then ha = { b[2], b[3], b[4] }; b.h = ha end
			Contact.boxes(s.x + r[2] * up, s.y + r[5] * up, s.z + r[8] * up, r, ha, B, Contact.MARGIN, out, mx, my, mz)
		end
	end
	s.touching = out.n > 0
	return out.n
end

-- is it squeezed: do two of the points it touches push it opposite ways (flat)
function Contact.squeezed(s)
	local out = s.points
	for i = 1, out.n - 1 do
		local a = out[i]
		for k = i + 1, out.n do
			local b = out[k]
			if a.nx * b.nx + a.nz * b.nz < Contact.OPPOSITE then return true, a end
		end
	end
	return false
end

-- does it stand square against one (flat, within SQUARE of an axis of its own): which corner the push is on is chance there
function Contact.square(s)
	local out = s.points
	local function flat(c, r) return max(abs(c.nx * r[1] + c.ny * r[4] + c.nz * r[7]), abs(c.nx * r[3] + c.ny * r[6] + c.nz * r[9])) > Contact.SQUARE end
	for i = 1, out.n do
		local c = out[i]
		-- (its side on the wall's side: not on the wall's edge, nor its own)
		if c.ny * c.ny < 0.04 and flat(c, s.r) and flat(c, c.wall.r) then return true end
	end
	return false
end

-- the unstick rule for this step (Freefall only): the speed it adds (x, z) and what is left of the walk wished for
function Contact.unstickStep(s, h, g, wantX, wantZ)
	local out, n = s.points, s.points.n
	s.dropT = s.dropT + h
	if s.dropY - s.y > Contact.UNSTICK_DROP then
		s.dropY, s.dropT, s.unstick = s.y, 0, s.unstick * Contact.UNSTICK_DOWN
		return 0, 0, wantX, wantZ
	end
	s.unstick = min(Contact.UNSTICK_MOST, s.unstick + Contact.UNSTICK_UP)
	if s.dropT <= Contact.UNSTICK_WAIT or n == 0 then return 0, 0, wantX, wantZ end
	local ax, az, nx, nz = 0, 0, 0, 0
	for i = 1, n do
		local c = out[i]
		local x, y, z = s.x - c.x, s.y - c.y, s.z - c.z
		local l = sqrt(x * x + y * y + z * z)
		if l > 0.01 then ax, az = ax + x / l, az + z / l end
		nx, nz = nx + c.nx, nz + c.nz
	end
	local k = s.unstick * g * h / n
	nx, nz = nx / n, nz / n
	local into = wantX * nx + wantZ * nz
	return ax * k, az * k, wantX - nx * into, wantZ - nz * into
end

-- the step itself: vx, vy, vz = the speed the forces have made of s.vx .. (the walk, gravity, unstick), turn = the angle
-- from where it faces to where it walks. Moves and turns the body
function Contact.solve(s, h, vx, vy, vz, turn)
	local r, out, n = s.r, s.points, s.points.n
	local v0x, v0y, v0z, w0x, w0y, w0z = s.vx, s.vy, s.vz, s.wx, s.wy, s.wz
	-- (it turns toward the walk and stands up again)
	local keep = Contact.TURN_KEEP
	local wx, wy, wz = w0x * keep - r[8] * Contact.BALANCE, w0y * keep + Contact.TURN_GAIN * max(-Contact.TURN_CAP, min(Contact.TURN_CAP, turn)), w0z * keep + r[2] * Contact.BALANCE
	if n > 0 then
		local I = Contact.INERTIA
		local i1, i2, i3, least, settled = 1 / I[1], 1 / I[2], 1 / I[3], min(I[1], I[2], I[3]), Contact.SETTLED
		-- (the inverse inertia in the world: R diag R^T)
		local m11 = r[1] * r[1] * i1 + r[2] * r[2] * i2 + r[3] * r[3] * i3
		local m12 = r[1] * r[4] * i1 + r[2] * r[5] * i2 + r[3] * r[6] * i3
		local m13 = r[1] * r[7] * i1 + r[2] * r[8] * i2 + r[3] * r[9] * i3
		local m22 = r[4] * r[4] * i1 + r[5] * r[5] * i2 + r[6] * r[6] * i3
		local m23 = r[4] * r[7] * i1 + r[5] * r[8] * i2 + r[6] * r[9] * i3
		local m33 = r[7] * r[7] * i1 + r[8] * r[8] * i2 + r[9] * r[9] * i3
		local gx, gy, gz = s.x - r[2] * Contact.COM, s.y - r[5] * Contact.COM, s.z - r[8] * Contact.COM
		for i = 1, n do
			local c = out[i]
			local px, py, pz = c.x - gx, c.y - gy, c.z - gz
			c.px, c.py, c.pz = px, py, pz
			local ux, uy, uz = v0x + w0y * pz - w0z * py, v0y + w0z * px - w0x * pz, v0z + w0x * py - w0y * px
			local un = ux * c.nx + uy * c.ny + uz * c.nz
			c.goal = un < -Contact.BOUNCE_SPEED and -un * c.wall.el or 0
			local kx, ky, kz = py * c.nz - pz * c.ny, pz * c.nx - px * c.nz, px * c.ny - py * c.nx
			c.kn = 1 + kx * (m11 * kx + m12 * ky + m13 * kz) + ky * (m12 * kx + m22 * ky + m23 * kz) + kz * (m13 * kx + m23 * ky + m33 * kz)
			c.kt = 1 + (px * px + py * py + pz * pz) / least * 0.5
			c.mu = c.wall.mu
		end
		for _ = 1, Contact.SWEEPS do
			local most = 0
			for i = 1, n do
				local c = out[i]
				local px, py, pz, nx, ny, nz = c.px, c.py, c.pz, c.nx, c.ny, c.nz
				local ux, uy, uz = vx + wy * pz - wz * py, vy + wz * px - wx * pz, vz + wx * py - wy * px
				local un = ux * nx + uy * ny + uz * nz
				local jn, ox, oy, oz, kt = c.jn, c.tx, c.ty, c.tz, c.kt
				local j = max(0, jn + (c.goal - un) / c.kn)
				local d = j - jn
				c.jn = j
				-- (friction: against the way the point slides, no more than its share of the push)
				local tx, ty, tz = ox - (ux - nx * un) / kt, oy - (uy - ny * un) / kt, oz - (uz - nz * un) / kt
				local lt, lim = sqrt(tx * tx + ty * ty + tz * tz), c.mu * j
				if lt > lim then local k = lim / lt; tx, ty, tz = tx * k, ty * k, tz * k end
				local fx, fy, fz = nx * d + tx - ox, ny * d + ty - oy, nz * d + tz - oz
				c.tx, c.ty, c.tz = tx, ty, tz
				most = max(most, abs(fx), abs(fy), abs(fz))
				vx, vy, vz = vx + fx, vy + fy, vz + fz
				local qx, qy, qz = py * fz - pz * fy, pz * fx - px * fz, px * fy - py * fx
				wx, wy, wz = wx + m11 * qx + m12 * qy + m13 * qz, wy + m12 * qx + m22 * qy + m23 * qz, wz + m13 * qx + m23 * qy + m33 * qz
			end
			if most < settled then break end
		end
	end
	s.wx, s.wy, s.wz = wx, wy, wz
	-- (the middle of its mass moves at v, the body turns around it)
	local gx, gy, gz = s.x - r[2] * Contact.COM + vx * h, s.y - r[5] * Contact.COM + vy * h, s.z - r[8] * Contact.COM + vz * h
	local ex, ey, ez = 0, 0, 0
	for i = 1, n do
		local c = out[i]
		local d = (c.depth - Contact.SLOP) * Contact.PUSH - (ex * c.nx + ey * c.ny + ez * c.nz)
		if d > 0 then
			ex, ey, ez = ex + c.nx * d, ey + c.ny * d, ez + c.nz * d
		end
	end
	s.vx, s.vy, s.vz = vx, vy, vz
	r = turned(r, wx * h, wy * h, wz * h)
	s.r = r
	s.x, s.y, s.z = gx + ex + r[2] * Contact.COM, gy + ey + r[5] * Contact.COM, gz + ez + r[8] * Contact.COM
end

-- is it still leaning or rocking
function Contact.leaning(s)
	return abs(s.r[2]) > 1e-3 or abs(s.r[8]) > 1e-3 or abs(s.wx) > 0.02 or abs(s.wz) > 0.02
end

-- (the same with nothing near: only what goes on without a wall, its spin and the unstick rule's clock)
function Contact.free(s, h, turn, falls)
	s.points.n, s.touching = 0, false
	if falls then Contact.unstickStep(s, h, 0, 0, 0) end
	s.wy = s.wy * Contact.TURN_KEEP + Contact.TURN_GAIN * max(-Contact.TURN_CAP, min(Contact.TURN_CAP, turn))
end

return Contact
