-- ================================================================================================
--  AUTO COMPLETE: QUICK FLIGHT  (TASpectrum world, 3.5): a jump in a small part of a sim's time. The body is a box seen
--  from above, pushed around by the walk with Roblox's limits (world/trajectory/force); its height is the jump's own.
--  Walls push it out (in the air in shift lock as world/trajectory/contact has it, else Force.wall), a ceiling knocks it back down,
--  a floor's top holds it. No ladders, slopes, launchers or moving parts, the body's turning left out: it only says which
--  of thousands of tries are worth a real sim, and how close the others came (world/auto/sampler), never that a jump lands
-- ================================================================================================
local Air = import("world/auto/airpath")
local CamPlan = import("world/auto/camplan")
local Contact = import("world/trajectory/contact")
local Floors = import("world/auto/floors")
local Force = import("world/trajectory/force")
local Sense = import("world/trajectory/sense")
local Sim = import("world/trajectory/sim")

local Flyer = {}
Flyer.STEPS = 4 -- (steps of 1/240 s between two looks at the keys in the air; before the jump it takes the game's own frames, as
-- the sim does: a key one frame earlier or later at an edge is another jump)
Flyer.FEET = { { 0, 0 }, { 0, 0.4 }, { 0, -0.4 }, { 0.8, 0.4 }, { 0.8, -0.4 }, { -0.8, 0.4 }, { -0.8, -0.4 } } -- (the floor
-- sensor's rays, to the right and ahead: one over a top is enough to stand on it, world/trajectory/sense)
Flyer.TOUCHDOWN = 1.1 -- (studs over its rest a falling body touches a floor)
Flyer.PUSH_UP = 1.98 -- (studs over the floor a jump's push ends at, see push)
Flyer.COYOTE = 0.13 -- (seconds off the floor a jump still goes, the frame it goes in with them, see world/trajectory/states)
Flyer.REACH = 0.9 -- (this close beside b with a foot on it: over it with the next steps)
Flyer.COAST = 0.32 -- (studs a body let go of a ledge at climbing speed still rises)
Flyer.LOW, Flyer.LOST = 1.5, 30 -- (a stud too low counts as this many beside; a spot b can't be reached from)
Flyer.TOUCH = 0.05 -- (studs parts may be in each other: standing on one, sliding along one)
Flyer.GRAZE, Flyer.OWN = 0.2, 0.6 -- (3.5: as Danger's (world/auto/danger): studs kept from a damage brick's sides, and studs the feet may
-- be under the top of the one landed on)
Flyer.ARM, Flyer.ARM_DEEP, Flyer.ARM_LOW, Flyer.ARM_HIGH = 2.1, 0.6, 1, 2.5 -- (3.5: the arms go through walls but a damage brick feels them:
-- studs out to either side, ahead, under and over the root (they go up in the air), a little more than they are)
Flyer.PUSHED = 15 -- (studs/s a stud a wall puts it out counts as in how hard it came against walls: a corner it only just clips
-- it slides past here, but in the sim and live it stops the body)
Flyer.SHRINK = 0.15 -- (the body's box is this much thinner against walls, as in the sim)
Flyer.NEAR, Flyer.FALLS = 0.15, 2 -- (studs from a wall the contacts are looked at; steps after the jump it counts as falling)
Flyer.FRICTION, Flyer.BOUNCE = 0.3, 0.5 -- (Plastic's, the walls' and the body's)

local sqrt, abs, floor, atan2, sin, cos = math.sqrt, math.abs, math.floor, math.atan2, math.sin, math.cos
local QUARTER = math.pi / 4

-- (a side's walk, CamPlan.keys: how much of it goes where the camera looks and to its right)
local sideW, sideD = {}, {}
for k = -4, 4 do sideW[k / 2], sideD[k / 2] = cos(k / 2 * math.pi / 2), sin(k / 2 * math.pi / 2) end

-- the shortest way out of a solid (Air.grid's shapes) for the body's box (half its width hw, half its depth hd) at
-- (x, z) facing (fx, fz); nil when they are apart
local function wayOut(s, x, z, fx, fz, hw, hd)
	local ox, oz = x - s.x, z - s.z
	if s.r then
		-- (a pillar: from its centre to the box's nearest point)
		local a, b = ox * -fz + oz * fx, ox * fx + oz * fz
		local na, nb = a - math.clamp(a, -hw, hw), b - math.clamp(b, -hd, hd)
		local d = sqrt(na * na + nb * nb)
		if d >= s.r then return nil end
		if d < 1e-6 then na, nb, d = a, b, sqrt(a * a + b * b) end
		if d < 1e-6 then return s.r, 0 end
		local k = (s.r - d) / d
		return (na * -fz + nb * fx) * k, (na * fx + nb * fz) * k
	end
	local ux, uz = s.ux, s.uz
	local c, k = abs(fx * ux + fz * uz), abs(fx * uz - fz * ux)
	local du, dv = ox * ux + oz * uz, oz * ux - ox * uz
	local pu, pv = s.hu + hw * k + hd * c - abs(du), s.hv + hw * c + hd * k - abs(dv)
	if pu <= 0 or pv <= 0 then return nil end
	local p, nx, nz = pu, du < 0 and -ux or ux, du < 0 and -uz or uz
	if pv < p then p, nx, nz = pv, dv < 0 and uz or -uz, dv < 0 and -ux or ux end
	if c > 0.02 and k > 0.02 then
		-- (turned to each other: the body's own sides too)
		local df, dr = ox * fx + oz * fz, oz * fx - ox * fz
		local pf, pr = hd + s.hu * c + s.hv * k - abs(df), hw + s.hu * k + s.hv * c - abs(dr)
		if pf <= 0 or pr <= 0 then return nil end
		if pf < p then p, nx, nz = pf, df < 0 and -fx or fx, df < 0 and -fz or fz end
		if pr < p then p, nx, nz = pr, dr < 0 and fz or -fz, dr < 0 and -fx or fx end
	end
	return nx * p, nz * p
end
Flyer.wayOut = wayOut

-- (3.5) the shortest way out of a tilted box for the body's (half its width hw, half its depth hd, from y0 to y1) at (x, z)
-- facing (fx, fz): a direction and how far; nil when they are apart. (Live a wall leaning over a ramp: quick flights rose
-- through it, not one real try got past it)
local function tiltOut(s, x, z, y0, y1, fx, fz, hw, hd)
	local a = s.axes
	if not a then
		local cf, h = s.cf, s.half
		a = { cf.RightVector, cf.UpVector, cf.LookVector, h.X, h.Y, h.Z, cf.Position }
		s.axes = a
	end
	local p, hy = a[7], (y1 - y0) / 2
	local ox, oy, oz = x - p.X, (y0 + y1) / 2 - p.Y, z - p.Z
	local best, bx, by, bz = math.huge, 0, 0, 0
	local function apart(nx, ny, nz)
		local len = sqrt(nx * nx + ny * ny + nz * nz)
		if len < 1e-3 then return false end -- (two edges alike: no direction of their own)
		nx, ny, nz = nx / len, ny / len, nz / len
		local reach = hy * abs(ny) + hd * abs(nx * fx + nz * fz) + hw * abs(nz * fx - nx * fz)
		for i = 1, 3 do
			local u = a[i]
			reach = reach + a[i + 3] * abs(nx * u.X + ny * u.Y + nz * u.Z)
		end
		local d = ox * nx + oy * ny + oz * nz
		local deep = reach - abs(d)
		if deep <= 0 then return true end
		if deep < best - 1e-6 then
			local sign = d < 0 and -1 or 1
			best, bx, by, bz = deep, nx * sign, ny * sign, nz * sign
		end
		return false
	end
	if apart(0, 1, 0) or apart(fx, 0, fz) or apart(-fz, 0, fx) then return nil end
	for i = 1, 3 do if apart(a[i].X, a[i].Y, a[i].Z) then return nil end end
	for i = 1, 3 do
		local u = a[i]
		-- (edge by edge: straight up, ahead, to the side, each across the box's)
		if apart(u.Z, 0, -u.X) or apart(-u.Y * fz, u.X * fz - u.Z * fx, u.Y * fx) or apart(u.Y * fx, -u.X * fx - u.Z * fz, u.Y * fz) then return nil end
	end
	return best, bx, by, bz
end
Flyer.tiltOut = tiltOut

-- is one of the floor sensor's rays over a solid seen from above?
local function feetOn(s, x, z, fx, fz)
	for _, o in ipairs(Flyer.FEET) do
		local ox, oz = x + o[1] * -fz + o[2] * fx - s.x, z + o[1] * fx + o[2] * fz - s.z
		if s.r then
			if ox * ox + oz * oz <= s.r * s.r then return true end
		elseif abs(ox * s.ux + oz * s.uz) <= s.hu and abs(oz * s.ux - ox * s.uz) <= s.hv then return true end
	end
	return false
end

-- is (x, z) in a solid seen from above?
local function covers(s, x, z)
	if s.cf then return false end
	local ox, oz = x - s.x, z - s.z
	if s.r then return ox * ox + oz * oz <= s.r * s.r end
	return abs(ox * s.ux + oz * s.uz) <= s.hu and abs(oz * s.ux - ox * s.uz) <= s.hv
end

-- Roblox's ladder rule for a root y high at (x, z) facing (fx, fz) (c: its square's parts): climbs it up until the rule
-- lets go; does that bring the feet's box over `top`?
local lows, highs, hits = {}, {}, {}
local function climbsOnto(c, stride, x, z, y, fx, fz, top)
	local n = 0
	for i = 1, #c, stride do
		local s = c[i + 4]
		if not s.ghost and (covers(s, x + 0.7 * fx, z + 0.7 * fz) or covers(s, x + 0.55 * fx, z + 0.55 * fz)) then
			n = n + 1
			lows[n], highs[n] = c[i + 1], c[i + 2]
		end
	end
	if n == 0 then return false end
	local at = y
	while at < top + 1.5 do
		for k = 1, Sense.RUNG_RAYS do
			local h, hit = at + Sense.RUNG_BASE + k * Sense.RUNG_STEP, false
			for i = 1, n do if h >= lows[i] and h <= highs[i] then hit = true break end end
			hits[k] = hit
		end
		if not Sense.isLadder(hits) then break end
		at = at + Sense.RUNG_STEP
	end
	return at > y and at + Flyer.COAST >= top + 1
end

-- a grid's solid as Contact's wall
local function wallOf(s)
	local w = s.wall
	if not w then
		if s.cf then w = Contact.wall(s.cf, s.half * 2, nil, s.part) else
			w = { x = s.x, y = (s.y0 + s.y1) / 2, z = s.z, r = { s.ux, 0, -s.uz, 0, 1, 0, s.uz, 0, s.ux }, hx = s.hu, hy = (s.y1 - s.y0) / 2, hz = s.hv,
				mu = Flyer.FRICTION, el = Flyer.BOUNCE, part = s.part }
		end
		s.wall = w
	end
	return w
end

-- fly(r, dx, dz, wide, sx, sz, most, low): the recipe r (world/auto/sampler's: a script of legs) from its takeoff moved by dx, dz,
-- its line by sx, sz, the body `wide` studs wider on every side. Returns whether it gets onto b, how close it came
-- (studs, 0 when it does), for how many steps it brushes along one of `harms` (parts: damage bricks) on the way (nil: none),
-- and how hard it came against walls in the air (studs/s, all together)
-- (most: given up as soon as it can't come that near any more; low: its jump that many studs/s lower, as walls it brushes leave it)
-- exact: against walls as the sim has it (Contact), eight times the work; without it only roughly, Force.wall
function Flyer.new(grid, body, field, harms, exact)
	local list, nx, nz, C, x0, z0 = grid.list, grid.nx, grid.nz, grid.cell, grid.x0, grid.z0
	local b, ground, head, stride, lift = grid.b, grid.ground, grid.head, grid.stride, grid.lift
	local h = Sim.STEP
	local frames = body.frameSteps or { math.max(1, floor((body.stepsPerFrame or 1) + 0.5)) }
	local ws, g = math.max(body.walkSpeed or 16, 1e-3), body.gravity or 196.2
	local jv = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local box = body.box or Vector3.new(2, 2, 1)
	local torso = box.Y / 2
	local capAir, capFloor, gain = Force.CAP_AIR * h, Force.CAP_FLOOR * h, Force.GAIN
	local bx, bz, bux, buz, bvx, bvz, bhu, bhv, br = b.c.X, b.c.Z, b.u.X, b.u.Z, b.v.X, b.v.Z, b.hu, b.hv, b.round
	local an = grid.a.normal
	local flatA, flatB = grid.a.normal.Y > 0.9999, b.normal.Y > 0.9999
	-- (3.5: s.harm: how far over a damage brick's top the feet still touch it (the ones jumped off and landed on: by their
	-- sides only))
	local hurts = {}
	for _, p in ipairs(harms or {}) do hurts[p] = (p == grid.a.part or p == b.part) and -Flyer.OWN or 0.1 end
	for _, s in ipairs(grid.solids or {}) do s.harm = hurts[s.part] end
	local harmless = next(hurts) == nil
	local canRigid = exact and Sim.rigid(body)
	local walls = {}
	local near1, near2 = box.X / 2 + Flyer.GRAZE, box.Z / 2 + Flyer.GRAZE
	return function(r, dx, dz, wide, sx, sz, most, low)
		sx, sz = sx or 0, sz or 0
		local jv = jv - (low or 0) * Sim.JUMP_SCALE
		local script = r.script
		local hw, hd = box.X / 2 - Flyer.SHRINK / 2 + (wide or 0), box.Z / 2 - Flyer.SHRINK / 2 + (wide or 0)
		local x, z, y = r.p.X + (dx or 0), r.p.Z + (dz or 0), r.p.Y + ground
		local vx, vz, vy, t = 0, 0, 0, 0
		local seg, tap, air, off, jumped = 1, script[1].tap, false, 0, false
		local kx, kz = 0, 0 -- (the walk on the last frame with a floor)
		local best, hurt, rubs = math.huge, nil, 0
		local look = r.look or r.dir
		local fx, fz = look.X, look.Z
		local steer, rest, restSeg = nil, {}, nil
		local push, felt = false, false -- (the jump's push goes on; floor under it)
		local rigid, yaw0, fell = nil, nil, 0 -- (the body as Contact's, and where it faced at the last look at the keys)
		-- (a takeoff inside something, as Recipes.run leaves out, or at a corner with no foot on the floor, facing that way)
		local ix0, iz0 = floor((x - x0) / C + 0.5), floor((z - z0) / C + 0.5)
		local c0 = ix0 >= 0 and iz0 >= 0 and ix0 < nx and iz0 < nz and list[ix0 * nz + iz0 + 1] or nil
		local stands = false
		for i = 1, c0 and #c0 or 0, stride do
			local s = c0[i + 4]
			if s.ghost then
				-- (nothing to stand in or on)
			elseif not s.cf and c0[i + 1] < y + 0.25 + (box.Y - 0.5) / 2 and c0[i + 2] > y + 0.25 - (box.Y - 0.5) / 2
				and not r.launch and wayOut(s, x, z, fx, fz, box.X / 2 - 0.1, box.Z / 2 - 0.1) then return false, Flyer.LOST end
			local hi = c0[i + 2]
			if s.cf then
				local _, top = Air.through(s, x, z, 0)
				hi = top or hi
				-- (nor with the head in one leaning over it: the sim's casts don't see what they start in)
				local deep = not s.ghost and tiltOut(s, x, z, y - torso + 0.5, y + head, fx, fz, hw, hd)
				if deep and deep > Flyer.TOUCH then return false, Flyer.LOST end
			end
			stands = stands or (not s.ghost and abs(hi + ground - y) < 0.3 and (s.cf ~= nil or feetOn(s, x, z, fx, fz)))
		end
		local fi, span = 0, r.span or 1
		local go = r.launch
		if go then
			-- (3.5: off a truss, world/auto/bounce: on its way already)
			x, y, z = go.p.X + (dx or 0), go.p.Y, go.p.Z + (dz or 0)
			vx, vy, vz, t = go.v.X, go.v.Y, go.v.Z, go.t
			air, jumped, off, tap = true, true, 1, false
			while script[seg + 1] and script[seg + 1].t <= t + 1e-9 do seg = seg + 1 end
		elseif not stands and flatA then return false, Flyer.LOST end
		while t < span - 1e-9 and fi < 2000 do
			fi = fi + 1
			local steps = frames[(fi - 1) % #frames + 1]
			-- (a frame without a step does nothing, as in the sim)
			while steps < 1 and fi < 2000 do
				fi = fi + 1
				steps = frames[(fi - 1) % #frames + 1]
			end
			if jumped and steps < Flyer.STEPS and not rigid then steps = Flyer.STEPS end -- (against walls a camera turning in steps of 5 degrees is another way)
			while script[seg + 1] and script[seg + 1].t <= t + 1e-9 do
				seg = seg + 1
				tap = tap or script[seg].tap
			end
			local sg = script[seg]
			local cx, cz
			local tx, tz = 0, 0
			if sg.path then
				-- (one key held, the camera steers)
				steer = steer or CamPlan.newSteer(sg.path, sg.side, sg.yaw, sg.flick)
				local yaw, held, key = CamPlan.steer(steer, x - sx, z - sz, steps * h, vx, vz, sg.side, sg.on, air and not jumped)
				cx, cz = sin(yaw), cos(yaw)
				if held then
					local kw, kd = sideW[key], sideD[key]
					tx, tz = (cx * kw - cz * kd) * ws, (cz * kw + cx * kd) * ws
				end
			else
				-- (the keys: the nearest of the 8 ways around the camera; W goes where it looks)
				if sg.face then cx, cz = sg.face.X, sg.face.Z else
					local yaw = CamPlan.yaw(sg.cam, t)
					cx, cz = sin(yaw), cos(yaw)
				end
				local wx, wz = 0, 0
				if sg.toward then wx, wz = sg.toward.X + sx - x, sg.toward.Z + sz - z end
				local d2 = wx * wx + wz * wz
				local held = d2 > 1e-6
				if held and sg.stop then
					if restSeg ~= sg then restSeg, rest.rest = sg, false end
					local d = sqrt(d2)
					held = CamPlan.holds(rest, d, (vx * wx + vz * wz) / d)
				end
				if held then
					local k = floor(atan2(wz * cx - wx * cz, wx * cx + wz * cz) / QUARTER + 0.5) * QUARTER
					local ck, sk = cos(k), sin(k)
					tx, tz = (cx * ck - cz * sk) * ws, (cz * ck + cx * sk) * ws
				end
			end
			if sg.face or (sg.side and not sg.free) then fx, fz = cx, cz else
				-- (no shift lock: it faces the way it goes)
				local s2 = vx * vx + vz * vz
				if s2 > 16 then local s1 = sqrt(s2) fx, fz = vx / s1, vz / s1 elseif tx ~= 0 or tz ~= 0 then fx, fz = tx / ws, tz / ws end
			end
			local still = off + steps * h <= Flyer.COYOTE + 1e-9
			-- (off the edge, before the jump: the keys do nothing, the last floor frame's walk goes on; nor do they in the
			-- jump's own frame, see world/trajectory/sim)
			if air and not jumped and still then tx, tz = kx, kz else kx, kz = tx, tz end
			-- (nor does it fall before the jump when that walk goes up a's top, however little, see sim)
			local up = air and not jumped and still and -(kx * an.X + kz * an.Z) / an.Y or 0
			-- (in shift lock: the contacts' body, on the floor too; it turns toward the walk only as it falls, see contact.lua)
			-- (against a wall, which rubs some of it off, the jump goes on pushing until a step begins at its full speed, as long
			-- as there is floor under it, see sim)
			if push and not (rigid and felt and vy < jv - 1e-3) then push = false end
			local falls = (jumped and not push) or not still
			local yaw1, turnTo = 0, 0
			if canRigid and (sg.face or (sg.side and not sg.free)) then
				yaw1 = atan2(-fx, -fz)
				turnTo = falls and (tx ~= 0 or tz ~= 0) and (atan2(-tx, -tz) - yaw1 + math.pi) % (2 * math.pi) - math.pi or 0
				if not rigid then
					local up, wd = (head - 1) / 2, wide or 0
					rigid = Contact.new({ { 0, box.X / 2 + wd, box.Y / 2, box.Z / 2 + wd }, { 1 + up, box.X / 2 + wd, up, box.Z / 2 + wd } })
					rigid.x, rigid.y, rigid.z = x, y, z
					Contact.falling(rigid)
					fell = 0
					yaw0 = yaw1
				end
				yaw0 = yaw1 + (yaw0 - yaw1 + math.pi) % (2 * math.pi) - math.pi
			else rigid = nil end
			local rise = up > 0 and up * ws / sqrt(ws * ws + up * up) or nil
			local cap = push and 0 or air and capAir or capFloor
			if not jumped and tap and still then jumped, air, vy, cap, rise, push = true, true, jv + g * h, 0, nil, true end -- (its first step at the full speed)
			local stand, on, c = nil, nil, nil
			for step = 1, steps do
				local touches = false
				-- (a step that begins at the full speed ends the push, wherever in the frame: frames of 2 steps pushed twice)
				if push and vy < jv - 1e-3 then vy = jv + g * h elseif step > 1 then push = false end
				if rigid then
					Contact.face(rigid, yaw0 + (yaw1 - yaw0) * step / steps)
					local n, odd = 0, false
					local ix, iz = floor((x - x0) / C + 0.5), floor((z - z0) / C + 0.5)
					local c1 = ix >= 0 and iz >= 0 and ix < nx and iz < nz and list[ix * nz + iz + 1] or nil
					for i = 1, c1 and #c1 or 0, stride do
						local s = c1[i + 4]
						if not s.ghost and y - torso < c1[i + 2] + 0.5 and y + head > c1[i + 1] - 0.5 then
							local by
							if s.cf then by = tiltOut(s, x, z, y - torso - 0.3, y + head + 0.3, fx, fz, hw + Flyer.NEAR, hd + Flyer.NEAR)
							else by = wayOut(s, x, z, fx, fz, hw + Flyer.NEAR, hd + Flyer.NEAR) end
							if by then
								if s.r or (go and s.part == go.part) then odd = true break end
								n = n + 1
								walls[n] = wallOf(s)
							end
						end
					end
					for i = #walls, n + 1, -1 do walls[i] = nil end
					Contact.sorted(walls)
					touches = not odd and (n > 0 or Contact.leaning(rigid))
					if falls then fell = fell + 1 end
					if fell == Flyer.FALLS then rigid.y = y; Contact.falling(rigid) end
					rigid.x, rigid.y, rigid.z, rigid.vx, rigid.vy, rigid.vz = x, y, z, vx, vy, vz
					if not touches then Contact.free(rigid, h, turnTo, falls) end
				end
				local uX, uZ, gx, gz = 0, 0, tx, tz
				if touches then
					Contact.touch(rigid, walls, h)
					if falls then uX, uZ, gx, gz = Contact.unstickStep(rigid, h, g, tx, tz) end
				end
				local ex, ez = gx - vx, gz - vz
				local m = sqrt(ex * ex + ez * ez)
				if m > 1e-9 then
					local k = math.min(m * gain, cap) / m
					vx, vz = vx + ex * k, vz + ez * k
				end
				local y1 = y
				if touches then
					Contact.solve(rigid, h, vx + uX, rise or (air and vy - g * h or vy), vz + uZ, turnTo)
					x, z, vx, vz = rigid.x, rigid.z, rigid.vx, rigid.vz
					if air then y, vy = rigid.y, rigid.vy end
					local pts = rigid.points
					for i = 1, pts.n do if pts[i].ny > -0.4 then rubs = rubs + pts[i].jn / (1 + Flyer.BOUNCE) end end
				else
					if rise then vy = rise elseif air then vy = vy - g * h end
					if air then y = y + vy * h end
					x, z = x + vx * h, z + vz * h
				end
				-- (what is there: every step, a corner grazes a ceiling's edge between two frames)
				local ix, iz = floor((x - x0) / C + 0.5), floor((z - z0) / C + 0.5)
				c = ix >= 0 and iz >= 0 and ix < nx and iz < nz and list[ix * nz + iz + 1] or nil
				for i = 1, c and not (touches and harmless) and #c or 0, stride do
					local lo, hi, s = c[i + 1], c[i + 2], c[i + 4]
					if s.harm and not s.cf and ((y - ground < hi + s.harm and y + head > lo and wayOut(s, x, z, fx, fz, near1, near2))
						or (y - Flyer.ARM_LOW < hi and y + Flyer.ARM_HIGH > lo and wayOut(s, x, z, fx, fz, Flyer.ARM, Flyer.ARM_DEEP))) then hurt = (hurt or 0) + 1 end
					if touches then
						-- (moved off it already)
					elseif s.cf then
						local p, ox, oy, oz
						if not s.ghost and y - torso < hi + 2 and y + head > lo - 2 then
							p, ox, oy, oz = tiltOut(s, x, z, y - torso, y + head, fx, fz, hw, hd)
						end
						if p and p > Flyer.TOUCH then
							x, z = x + ox * p, z + oz * p
							if air then y = y + oy * p end
							local into = vx * ox + vy * oy + vz * oz
							if into < 0 then
								local k = air and 1 + Flyer.BOUNCE / 2 or 1
								vx, vz = vx - into * ox * k, vz - into * oz * k
								if air then vy = vy - into * oy * k end
							end
						end
					elseif go and s.part == go.part and vx * go.n.X + vz * go.n.Z > 4 and (x - go.face.X) * go.n.X + (z - go.face.Z) * go.n.Z < 1.3 then
						-- (its corner is still in the bars it jumped off)
					elseif not s.ghost and y - torso < hi - Flyer.TOUCH and y + head > lo + Flyer.TOUCH then
						do
							local px, pz = wayOut(s, x, z, fx, fz, hw, hd)
							if px then
								if vy > 0 and y1 + head <= lo + Flyer.TOUCH then
									y, vy = lo - head, -0.5 * vy
								else
									local p = sqrt(px * px + pz * pz)
									if p > 1e-9 then
										x, z = x + px, z + pz
										if step == 1 and jumped then
											-- (what of it is the turn: it rubs, as in the sim)
											local turned = math.min(Sim.TURN_RUB_MOST, p + math.min(0, (vx * px + vz * pz) / p) * h)
											local m = sqrt(vx * vx + vy * vy + vz * vz)
											if turned > 0 and m > 1e-9 then
												local k = math.max(0, 1 - Sim.TURN_RUB * turned / h / m)
												vx, vz = vx * k, vz * k
												if vy > 0 then vy = vy * k end
											end
										end
										if jumped then rubs = rubs + p * Flyer.PUSHED end
										local ox, oz = px / p, pz / p
										local into = vx * ox + vz * oz
										if into < 0 then
											vx, vz = vx - into * ox, vz - into * oz
											if air then
												if jumped then rubs = rubs - into end
												local back, rub = Force.wall(-into, abs(ox * fx + oz * fz), box.X / 2, box.Z / 2, Flyer.FRICTION, Flyer.BOUNCE)
												local m = sqrt(vx * vx + vy * vy + vz * vz)
												local k = m > 1e-9 and math.max(0, m - rub) / m or 0
												vx, vy, vz = vx * k - back * into * ox, vy * k, vz * k - back * into * oz
											else
												-- (on the floor too: a walk pressed along a wall is a third slower and more, as in the sim)
												local m = sqrt(vx * vx + vz * vz)
												local k = m > 1e-9 and math.max(0, m + Sim.WALL_FRICTION * into) / m or 0
												vx, vz = vx * k, vz * k
											end
										end
									end
								end
							end
						end
					end
				end
			end
			yaw0 = yaw1
			t = t + steps * h
			if Flyer.trace then Flyer.trace(x, y, z, fx, fz, tx, tz, t) end
			if push then
				felt = false
				for i = 1, c and #c or 0, stride do
					local up, s = y - ground - c[i + 2], c[i + 4]
					felt = felt or (not s.ghost and up > -Flyer.TOUCH and up < Flyer.PUSH_UP and (s.cf ~= nil or feetOn(s, x, z, fx, fz)))
				end
			end
			-- (a top within the legs' reach)
			if vy <= 0 then
				for i = 1, c and #c or 0, stride do
					local hi, s = c[i + 2], c[i + 4]
					local over = true
					if s.cf then
						-- (its top right here: a slope's is another a step on)
						local _, top = Air.through(s, x, z, 0)
						if top then hi = top else over = false end
					end
					if over and not s.ghost and y - torso >= hi - Flyer.TOUCH and y - ground <= hi + Flyer.TOUCHDOWN and (not stand or hi > stand) then
						local there
						if s.cf then there = true else there = feetOn(s, x, z, fx, fz) end
						if there then stand, on = hi, c[i + 3] end
					end
				end
			end
			if stand then
				y, vy, air, off = stand + ground, 0, false, 0
			elseif not air or not jumped then
				air, off = true, off + steps * h
			end
			-- (how far from b, and is it there)
			local ex, ez = x - bx, z - bz
			local side
			if br then side = math.max(0, sqrt(ex * ex + ez * ez) - br) else
				local u, v = math.max(0, abs(ex * bux + ez * buz) - bhu), math.max(0, abs(ex * bvx + ez * bvz) - bhv)
				side = sqrt(u * u + v * v)
			end
			local by = flatB and b.y or Floors.heightAt(b, x, z)
			if b.grab then
				-- (a strip beside a truss (world/auto/tight): there, at a height with bars beside it)
				if side <= 1e-6 and jumped and y >= b.grab[1] and y <= b.grab[2] then return true, 0, hurt, rubs end
			elseif side <= 1e-6 and stand and abs(stand - by) < 0.3 then return true, 0, hurt, rubs end
			if side > 0 and side <= Flyer.REACH and jumped and not b.grab then
				-- (its feet on it, or walking at its edge facing it, a ladder's rung to Roblox: climbs onto it)
				if on then return true, 0, hurt, rubs end
				if c and y < by + 1.3 and y > by - 1.5 and tx * fx + tz * fz > 0.5 * ws and climbsOnto(c, stride, x, z, y, fx, fz, by) then return true, 0, hurt, rubs end
			end
			if side < best then
				local d = math.max(side, field and (field(x, z) or Flyer.LOST) or side) + Flyer.LOW * math.max(0, (b.grab and b.grab[1] or by + lift) - y)
				if d < best then best = d end
			end
			if most and air and jumped and not b.grab then
				local up = y - by - lift
				local left = up > 0 and (vy + sqrt(vy * vy + 2 * g * up)) / g or 0
				if (field and field(x, z) or side) - ws * left > most then return false, best, hurt, rubs end
			end
			if air and vy < 0 and ((jumped and r.belowAir and y < r.belowAir) or (r.below and y < r.below)) then break end
		end
		return false, best, hurt, rubs
	end
end

return Flyer
