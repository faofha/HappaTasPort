-- ================================================================================================
--  AUTO COMPLETE: WEAVE  (TASpectrum world, 3.5): lines for a jump that winds between walls (world/auto/tight). A line round
--  one corner is found by bending a straight one at random; one that has to go left, right and left again through gaps half
--  a stud wider than the body hardly ever is (live a jump down past five walls: 1 search of 8 found it). Here the jump is
--  gone through a thirtieth of a second at a time, seen from above with its height known: from every place it can be at,
--  turned a little or a lot to either side, rubbing along the walls it comes against, the ones nearest to the landing
--  go on (by the way round the walls, Air.field), one of each place and heading, so that no turning is lost early.
--  The body is side on all the way (shift lock, A or D), so its narrow side leads through the gaps. Gives lines and the
--  time of their jump; the quick flights and the sim make moves of them
-- ================================================================================================
local Air = import("world/auto/airpath")
local Floors = import("world/auto/floors")
local Flyer = import("world/auto/flyer")
local Force = import("world/trajectory/force")
local Sim = import("world/trajectory/sim")

local Weave = {}
Weave.PUSHED, Weave.THROUGH = 10, 0.2 -- (what a stud it is put out by a wall counts as rubbing; put out further than this at once: no way through)
Weave.STEPS, Weave.LOOKS = 8, 2 -- (steps of 1/240 s a turn is held for, and between two looks at the walls)
Weave.TURN_TIME = Weave.STEPS * Sim.STEP -- (seconds from one of a line's places to the next)
Weave.TURNS = { 0, -0.1, 0.1, -0.25, 0.25, -0.42, 0.42 } -- (radians a turn may be: the camera's most is 720 degrees a second)
Weave.LOOSE = { 0, -0.2, 0.2, -0.42, 0.42 } -- (a loose line's)
Weave.WIDTH = 3000 -- (places kept each time)
Weave.CELL, Weave.HEADS = 0.15, 32 -- (studs, and the headings, that count as the same place: at 0.25 and 16 a jump with
-- hardly a tenth of a second to spare was found at one jump speed and not at the next)
Weave.ROOMY = 60 -- (and what a stud of that is worth against its rubs)
Weave.CLEAR = { 0.1, 0.075, 0.03, 0 } -- (studs wider on each side than the sim's body it is taken: 0.075 is as wide as it really is)
Weave.REAL, Weave.ENOUGH = 0.075, 3 -- (of those: as wide as the real body, and so many lines of such a one are enough)
Weave.FREE = 0 -- (a line that rubs less than this ends the search for others; 0: none does)
Weave.RUB = 0.2 -- (studs a stud/s it comes against a wall with counts: rubbing along one turns it for nothing, but
-- live each touch took up to 10 studs/s of its way up too, and the jump fell short)
Weave.LATES = { 0.06, 0.1, 0.14, 0.18, 0.22, 0.26, 0.3 } -- (seconds it walks before the jump)
Weave.STARTS, Weave.WAYS = 0.5, 36 -- (studs between the places it starts from, and the ways it starts in)
Weave.MOST, Weave.APART = 6, 0.3 -- (lines given back, and how different two are)
Weave.TAIL = 8 -- (of so many of its last places that says nothing: the flights change a line's end themselves, and most of the lines
-- given back were the same one with other ends; live three such at the real body's width ended the search for others)
Weave.PUSH = 0.35 -- (studs a wall puts it out at most as it starts: more, and it stood in one)
Weave.FEET = 0.45 -- (studs past an edge it still stands)
Weave.LEAD, Weave.LOW = 0.65, 0.15 -- (out of a slot, where every bit counts: studs past the edge its leading foot is still on it, and
-- studs over the lowest height the edge lifts it up from)
Weave.SHORT = 5 -- (studs of the way too many for the time left that are still gone on with)
Weave.FIELD_CELL, Weave.FIELD_R = 0.25, 0.45 -- (its map of the way round the walls, Weave.map: at Air's own half a stud a gap half
-- a stud wider than the body was shut, and the way through it none)
Weave.FINE = 0.06 -- (studs a line may be off the places it goes through)

local sin, cos, sqrt, abs, floor = math.sin, math.cos, math.sqrt, math.abs, math.floor

-- the studs from (x, z) to a floor's outline
local function beside(f, x, z)
	local ox, oz = x - f.c.X, z - f.c.Z
	if f.round then return math.max(0, sqrt(ox * ox + oz * oz) - f.round) end
	local u = math.max(0, abs(ox * f.u.X + oz * f.u.Z) - f.hu)
	local v = math.max(0, abs(ox * f.v.X + oz * f.v.Z) - f.hv)
	return sqrt(u * u + v * v)
end

-- the points of a line that keep it within FINE of all of them
local function thin(pts, i, j, out)
	local a, b = pts[i], pts[j]
	local dx, dz = b.X - a.X, b.Z - a.Z
	local len = sqrt(dx * dx + dz * dz)
	local most, at = 0, nil
	for k = i + 1, j - 1 do
		local p = pts[k]
		local d = len > 1e-6 and abs((p.X - a.X) * dz - (p.Z - a.Z) * dx) / len or sqrt((p.X - a.X) ^ 2 + (p.Z - a.Z) ^ 2)
		if d > most then most, at = d, k end
	end
	if at and most > Weave.FINE then
		thin(pts, i, at, out)
		thin(pts, at, j, out)
	else out[#out + 1] = b end
end

-- the grid and the way round the walls Weave.lines takes (nil: no walls known)
function Weave.map(a, b, body, world)
	local cell, radii = Air.CELL, Air.RADII
	Air.CELL, Air.RADII = Weave.FIELD_CELL, { Weave.FIELD_R }
	local ok, grid, field = pcall(function()
		local g = Air.grid(a, b, body, world)
		return g, g and Air.field(g)
	end)
	Air.CELL, Air.RADII = cell, radii
	if not ok then error(grid, 0) end
	return grid, field
end

-- the ones that rub the least first
-- twins: the ones like one of those but for their ends: they fill the places left
function Weave.sorted(list, twins)
	-- (a line with more room between it and the walls first: one that only just gets by is thrown off by the least thing)
	local function worth(l) return l.rubs - Weave.ROOMY * l.clear end
	local function order(l) table.sort(l, function(p, q) return worth(p) < worth(q) end) end
	order(list)
	for i = #list, Weave.MOST + 1, -1 do list[i] = nil end
	if twins and twins[1] and #list < Weave.MOST then
		order(twins)
		for _, w in ipairs(twins) do if #list < Weave.MOST then list[#list + 1] = w end end
		order(list)
	end
	return list
end

-- the lines from grid.a onto grid.b (Weave.map), nil: none: { points (from the start on, seen from above), late }.
-- time: seconds it may take; from: the root's place when it starts hanging still in the air instead (world/auto/lodge). Onto a slot
-- (grid.b.grab: { lowest, highest root }) it is enough to get into it at such a height; w.y: the root's height at the end
-- loose: the body turns at once and may be put out by a wall as far as it takes; where only such a line gets through it has to be
-- learnt (Tight.learn), and has no ways to walk (at)
function Weave.lines(grid, body, field, slice, time, from, loose)
	local a, b, list, nx, nz, C, x0, z0, stride = grid.a, grid.b, grid.list, grid.nx, grid.nz, grid.cell, grid.x0, grid.z0, grid.stride
	local ground, head = grid.ground, grid.head
	local box = body.box or Vector3.new(2, 2, 1)
	local torso = box.Y / 2
	local h, ws, g = Sim.STEP, math.max(body.walkSpeed or 16, 1e-3), body.gravity or 196.2
	local jv = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local gain, capAir, capFloor = Force.GAIN, Force.CAP_AIR * h, Force.CAP_FLOOR * h
	local began, spent0 = os.clock(), slice and slice.spent or 0
	local function over()
		if slice and slice.spent then return slice.spent - spent0 > (time or math.huge) end
		return os.clock() - began > (time or math.huge)
	end
	local clear = 0
	-- (a turn's time on from s, walking toward `at`, its side to it: pushed out of the walls it comes against and rubbing along
	-- them, as Flyer's; false when it is out: off the map, or a ceiling)
	local function go(s, at, steps, cap, fall)
		local dx, dz = sin(at), cos(at)
		local tx, tz = dx * ws, dz * ws
		local x, z, y, vx, vz, vy, rubs = s.x, s.z, s.y, s.vx, s.vz, s.vy, s.rubs
		local hw, hd = box.X / 2 - Flyer.SHRINK / 2 + clear, box.Z / 2 - Flyer.SHRINK / 2 + clear
		local from = loose and at or s.at -- (the camera turns there bit by bit: turned at once, a body a wide turn put into a corner came out on its far side)
		for i = 1, steps do
			local ex, ez = tx - vx, tz - vz
			local m = sqrt(ex * ex + ez * ez)
			if m > 1e-9 then
				local k = math.min(m * gain, cap) / m
				vx, vz = vx + ex * k, vz + ez * k
			end
			if fall then vy = vy - g * h y = y + vy * h end
			x, z = x + vx * h, z + vz * h
			if i % Weave.LOOKS == 0 or i == steps then
				local ix, iz = floor((x - x0) / C + 0.5), floor((z - z0) / C + 0.5)
				if ix < 0 or iz < 0 or ix >= nx or iz >= nz then return false end
				local c = list[ix * nz + iz + 1]
				local hx, hz = dx, dz
				if i < steps and from ~= at then
					local now = from + (at - from) * i / steps
					hx, hz = sin(now), cos(now)
				end
				for n = 1, c and #c or 0, stride do
					local w = c[n + 4]
					if not w.ghost and y - torso < c[n + 2] - Flyer.TOUCH and y + head > c[n + 1] + Flyer.TOUCH then
						if w.cf then
							if Flyer.tiltOut(w, x, z, y - torso, y + head, -hz, hx, hw, hd) then return false end
						else
							local px, pz = Flyer.wayOut(w, x, z, -hz, hx, hw, hd)
							if px then
								if vy > 0 and y + head - vy * h * Weave.LOOKS <= c[n + 1] + Flyer.TOUCH then return false end
								local p = sqrt(px * px + pz * pz)
								if p > (s.start and Weave.PUSH or loose and math.huge or Weave.THROUGH) then return false end
								if not s.start and not loose then rubs = rubs + p * Weave.PUSHED end
								if p > 1e-9 then
									x, z = x + px, z + pz
									local ox, oz = px / p, pz / p
									local into = vx * ox + vz * oz
									if into < 0 then
										rubs = rubs - into
										vx, vz = vx - into * ox, vz - into * oz
										local back, rub = Force.wall(-into, abs(hx * oz - hz * ox), box.X / 2, box.Z / 2, Flyer.FRICTION, Flyer.BOUNCE)
										local all = sqrt(vx * vx + vy * vy + vz * vz)
										local k = all > 1e-9 and math.max(0, all - rub) / all or 0
										vx, vy, vz = vx * k - back * into * ox, fall and vy * k or vy, vz * k - back * into * oz
									end
								end
							end
						end
					end
				end
			end
		end
		return { x = x, z = z, y = y, vx = vx, vz = vz, vy = vy, at = at, rubs = rubs, from = s, late = s.late }
	end
	-- (the best of each place and heading, then the best of those. Loose: of each time of the jump on its own: one with another took
	-- all of the places, and the lines given back were one and the same with small changes. Which one, the last digits of the game's
	-- numbers decided: often one no flight got near with)
	local function best(all)
		local cells, out = {}, {}
		for _, s in ipairs(all) do
			local v = floor(math.atan2(s.vx, s.vz) / (2 * math.pi) * Weave.HEADS + 0.5) % Weave.HEADS
			local k = floor(s.x / Weave.CELL) * 7919 + floor(s.z / Weave.CELL) * 104729 + v + (loose and s.late or 0) * 1e10
			local was = cells[k]
			if not was then
				out[#out + 1] = s
				cells[k] = #out
			elseif s.score < out[was].score then out[was] = s end
		end
		table.sort(out, function(p, q) return p.score < q.score end)
		for i = #out, Weave.WIDTH + 1, -1 do out[i] = nil end
		return out
	end
	-- (how much further than its time left lets it get, in studs: the lower the better)
	local rest = b.grab and b.grab[1] or from and b.y + math.min(ground, Air.lift(b) + Weave.LOW) or b.y + ground
	local feet = from and Weave.LEAD or Weave.FEET - 0.2
	local high = b.y + ground + Flyer.TOUCHDOWN
	local function score(s)
		local d = field(s.x, s.z)
		if not d then return nil end
		local up = s.y - rest
		local d2 = s.vy * s.vy + 2 * g * up
		if d2 < 0 then return nil end
		return d - ws * (s.vy + sqrt(d2)) / g + Weave.RUB * s.rubs
	end
	local function starts()
		local all = {}
		for w = 1, from and Weave.WAYS or 0 do
			local at = w / Weave.WAYS * 2 * math.pi
			local s = { x = from.X, z = from.Z, y = from.Y, vx = 0, vz = 0, vy = 0, at = at, rubs = 0, p = from, late = 0 }
			s.score = score(s)
			if s.score then all[w] = s else return {} end
		end
		if from then return all end
		-- (one more than fit, a hair to spare: a bar 8 long was 7.9999 or 8.0001 by the game's rounding, and the lines found others)
		local nu, nv = floor(2 * a.hu / Weave.STARTS + 0.01) + 1, floor(2 * a.hv / Weave.STARTS + 0.01) + 1
		for iu = 0, nu do
			for iv = 0, nv do
				local p = a.c + a.u * ((iu / nu * 2 - 1) * a.hu) + a.v * ((iv / nv * 2 - 1) * a.hv)
				if beside(b, p.X, p.Z) < 16 then
					for w = 1, Weave.WAYS do
						local at = w / Weave.WAYS * 2 * math.pi
						local s = { x = p.X, z = p.Z, y = a.y + ground, vx = 0, vz = 0, vy = 0, at = at, rubs = 0, start = true }
						local t, off, k = 0, 0, 1
						while s and k <= #Weave.LATES do
							local air = beside(a, s.x, s.z) > Weave.FEET
							if air then off = off + 2 * h end
							if off > Flyer.COYOTE - 0.01 then break end
							-- (walked off up a's top, however little, it doesn't fall yet, see world/trajectory/sim)
							s = go(s, at, 2, air and capAir or capFloor, air and sin(at) * a.normal.X + cos(at) * a.normal.Z >= 0)
							t = t + 2 * h
							if s and t >= Weave.LATES[k] - 1e-6 then
								-- (the jump: its first step at the full speed)
								local j = { x = s.x, z = s.z, y = s.y, vx = s.vx, vz = s.vz, vy = jv + g * h, at = at, rubs = s.rubs, p = p, late = Weave.LATES[k] }
								j.score = score(j)
								if j.score then all[#all + 1] = j end
								k = k + 1
							end
						end
					end
				end
				if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			end
		end
		return all
	end
	local out, twins = {}, {}
	local function line(s)
		local pts, at = {}, {}
		local n = s
		while n do
			table.insert(pts, 1, Vector3.new(n.x, a.y, n.z))
			table.insert(at, 1, n.at) -- (the way it walks to get there)
			if n.p then break end
			n = n.from
		end
		table.insert(pts, 1, Vector3.new(n.p.X, a.y, n.p.Z))
		local points = { pts[1] }
		thin(pts, 1, #pts, points)
		-- (the same as one there: none; the same but for its end: a twin)
		local into = out
		for _, l in ipairs({ out, twins }) do
			for _, o in ipairs(l) do
				local most, n = 0, math.max(#pts, #o.pts)
				for k = 1, n do
					if k == n - Weave.TAIL + 1 and most < Weave.APART and not loose then into = twins end
					most = math.max(most, (pts[math.min(k, #pts)] - o.pts[math.min(k, #o.pts)]).Magnitude)
				end
				if most < Weave.APART then return end
			end
		end
		into[#into + 1] = { points = points, pts = pts, at = not loose and at or nil, late = n.late, clear = clear, rubs = s.rubs, y = s.y }
	end
	for _, by in ipairs(Weave.CLEAR) do
		clear = by
		local now = from and starts() or best(starts()) -- (standing still they are all in one place, and none is better)
		local lands = {}
		for _ = 1, 60 do
			if #now == 0 or over() then break end
			local all = {}
			for i, s in ipairs(now) do
				for _, turn in ipairs(loose and Weave.LOOSE or Weave.TURNS) do
					local n = go(s, s.at + turn, Weave.STEPS, capAir, true)
					if n then
						if b.grab then
							if n.y >= rest and n.y <= b.grab[2] and beside(b, n.x, n.z) <= 0 then
								-- (the higher the longer the fall from there)
								lands[#lands + 1] = n
								n.score = Weave.RUB * n.rubs - n.y
							elseif n.y > rest then
								n.score = score(n)
								if n.score and n.score < Weave.SHORT then all[#all + 1] = n end
							end
						elseif n.vy < 0 and n.y <= high and (not from or n.y >= rest) and beside(b, n.x, n.z) <= feet then
							lands[#lands + 1] = n
							n.score = beside(b, n.x, n.z) - n.y + Weave.RUB * n.rubs
						elseif n.y > rest - 0.3 then
							n.score = score(n)
							if n.score and n.score < Weave.SHORT then all[#all + 1] = n end
						end
					end
				end
				if slice and i % 20 == 0 and os.clock() > slice.sliceEnd then coroutine.yield() end
			end
			now = best(all)
		end
		table.sort(lands, function(p, q) return p.score < q.score end)
		local most = #out + Weave.MOST
		-- (loose: of each time of the jump by turns)
		local groups, own = {}, {}
		for _, s in ipairs(lands) do
			local k = loose and s.late or 0
			if not own[k] then own[k] = { n = 0 } groups[#groups + 1] = own[k] end
			table.insert(own[k], s)
		end
		local left = #lands
		while left > 0 and #out < most do
			for _, l in ipairs(groups) do
				local was = #out
				while l[l.n + 1] and #out == was and #out < most do
					l.n, left = l.n + 1, left - 1
					line(l[l.n])
				end
			end
		end
		for _, w in ipairs(out) do if w.rubs < Weave.FREE then return Weave.sorted(out, twins) end end
		-- (into a slot: the ones with the most room, there is none to get by with less)
		-- (3.5: nor narrower ones once there are a few as wide as the real body: they rub less, came first and pushed those out, and
		-- hardly one of them landed: with more time to search fewer jumps were found)
		if over() or (b.slot and out[1]) or (clear >= Weave.REAL and #out >= Weave.ENOUGH) then break end
	end
	return out[1] and Weave.sorted(out, twins) or nil
end

return Weave
