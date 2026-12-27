-- ================================================================================================
--  AUTO COMPLETE: OVER A LODGE  (TASpectrum world, 3.5): between two walls closer than the body is wide it wedges when it is
--  turned across them in the air, and hangs there as long as a key is held (world/trajectory/sim, LODGE_*). That stops a fall
--  halfway: a jump too long for one flight becomes two, into the slot and, from standing still, out of it onto the platform.
--  Lodge.spots finds the slots, Lodge.chain the two legs (r.legs: the second, as world/auto/bounce's), Lodge.next the second one
--  from where the body really hangs. Both are looked for by the tight search (world/auto/tight) with a goal or a start of
--  their own. The way out starts at an end of the slot, where a quick turn throws the body out of it (deeper in it falls straight down
--  or hangs again); hanging elsewhere it slides there first, turned a little with W and the key held (Lodge.slide)
-- ================================================================================================
local CamPlan = import("world/auto/camplan")
local Floors = import("world/auto/floors")
local Recipes = import("world/auto/recipes")
local Sampler = import("world/auto/sampler")
local Sim = import("world/trajectory/sim")
local Tight = import("world/auto/tight")
local Weave = import("world/auto/weave")

local Lodge = {}
Lodge.GAP_LEAST, Lodge.GAP_MOST = 1.15, 2.1 -- (studs between the two walls: the body side-on has room to fall in, and turned it is wider)
Lodge.TILT = math.rad(20) -- (it leans this far from square to the side the key takes it: that is what stops it, Sim.LODGE_WIDE)
Lodge.REST = math.rad(3) -- (and this far hanging still, before the way out)
Lodge.LONG = 0.6 -- (studs of both walls beside each other at least)
Lodge.IN = 0.15 -- (studs from their end its middle can hang, live from 0.1, and where it goes out)
Lodge.SINK = 1 -- (studs down for each stud it slides (world/auto/drive): live 0.1 - 1.2)
Lodge.CATCH = 0.25 -- (studs further in it is to be caught: live a fall 0.18 from the end slipped out, 0.43 held)
Lodge.AT = 0.12 -- (studs from the end that need no slide)
Lodge.RISE, Lodge.MORE = 0.6, 0.4 -- (studs between the heights looked at for a way out, and more than the lowest it gets out from)
Lodge.OVER = 0.5 -- (studs over where the last leg lands it hangs at least)
Lodge.NEAR, Lodge.SPOTS = 22, 3 -- (studs of way over the slot at most; slots looked at closely)
Lodge.LOOK = 3 -- (seconds a look at a slot's lines takes at most, each leg)
Lodge.POOR = 0.15 -- (a first leg less steady than this is looked for once more; one that no error lands with isn't used: live 0 of 17 hung high enough)
Lodge.FAIR = 0.4 -- (the other key's leg less steady than this, found along with the first's: looked for by itself too)
Lodge.TIME = 14 -- (seconds of planning a leg gets)
Lodge.LOWER = 3 -- (studs under its heights it may hang after a slide)
Lodge.WAIT, Lodge.BEHIND = 0.14, 0.08 -- (seconds its turn waits at most until it is where the plan turns, and the studs before that are there)
Lodge.STILL, Lodge.HANG = 0.02, 0.05 -- (studs between two frames it still moves; seconds it does)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the slots between upright walls (grid.solids, world/auto/airpath): { c (its middle, y 0), d (along it), n (across), half (studs a
-- body's middle can be off c along it), gap, y0, y1 (the heights a root can hang at) }
function Lodge.spots(solids)
	local faces = {}
	for _, s in ipairs(solids) do
		if s.hu and not s.cf and not s.ghost and not s.r then
			local u, v = Vector3.new(s.ux, 0, s.uz), Vector3.new(-s.uz, 0, s.ux)
			local c = Vector3.new(s.x, 0, s.z)
			for _, f in ipairs({ { u, s.hu, v, s.hv }, { -u, s.hu, v, s.hv }, { v, s.hv, u, s.hu }, { -v, s.hv, u, s.hu } }) do
				if f[4] * 2 >= Lodge.LONG then faces[#faces + 1] = { s = s, n = f[1], at = c + f[1] * f[2], d = f[3], w = f[4] } end
			end
		end
	end
	local out = {}
	for i, a in ipairs(faces) do
		for j = i + 1, #faces do
			local b = faces[j]
			local over = b.at - a.at
			local gap = over:Dot(a.n)
			if a.s ~= b.s and a.n:Dot(b.n) < -0.99 and gap >= Lodge.GAP_LEAST and gap <= Lodge.GAP_MOST then
				local off = over:Dot(a.d)
				local lo, hi = math.max(-a.w, off - b.w) + Lodge.IN, math.min(a.w, off + b.w) - Lodge.IN
				local y0, y1 = math.max(a.s.y0, b.s.y0) + 1, math.min(a.s.y1, b.s.y1) - 1
				if hi - lo >= Lodge.LONG - 2 * Lodge.IN and y1 > y0 then
					out[#out + 1] = { c = a.at + a.n * (gap / 2) + a.d * ((lo + hi) / 2), d = a.d, n = a.n, half = (hi - lo) / 2, gap = gap, y0 = y0, y1 = y1 }
				end
			end
		end
	end
	return out
end

-- the goal of a first leg (Tight.goals' form): in the slot, between two heights, high enough to get out at one of `ends` ({ pos, dir (out
-- of the slot), need (the root's height it takes there) })
function Lodge.goal(spot, lo, hi, ground, ends)
	local y = lo - ground
	return { lodge = spot, ends = ends, miss = Lodge.miss, recipe = Lodge.recipe, floor = { part = spot, slot = true, y = y, c = Vector3.new(spot.c.X, y, spot.c.Z), u = spot.d, v = spot.n,
		hu = math.max(0.05, spot.half - Lodge.CATCH), hv = math.max(0.1, (spot.gap - 1) / 2), normal = Vector3.yAxis, grab = { lo, hi } } }
end

-- looking along d, leaning a to the side of the key held (side: 1 = D, -1 = A)
function Lodge.lean(d, side, a)
	return (d * math.cos(a) + d:Cross(Vector3.yAxis) * (side * math.sin(a))).Unit
end

-- a first leg's recipe: as a tight move's, and just before it is there the camera turns to look along the slot
function Lodge.recipe(try, side, step, goal, body)
	local P, f = try.points, goal.floor
	local r = Recipes.steered(P, body, side, try.late)
	if not r then return nil end
	local ws, v, g = math.max(body.walkSpeed or 16, 1e-3), (body.jumpSpeed or 50) * Sim.JUMP_SCALE, body.gravity or 196.2
	local path = table.clone(r.script[1].path)
	local last = flat(path[#path] - path[#path - 1])
	last = last.Magnitude > 1e-3 and last.Unit or goal.lodge.d
	path[#path + 1] = path[#path] + last * 2
	-- (looking out of the slot where it goes on, else the shorter turn; leaning to the key's side)
	local look = CamPlan.dir(CamPlan.yawOf(last) + side * math.pi / 2)
	local d = goal.lodge.d
	if goal.ends and goal.ends[1] then d = goal.ends[1].dir
	elseif look:Dot(d) < 0 then d = -d end
	local face = Lodge.lean(d, side, Lodge.TILT)
	for _, sg in ipairs(r.script) do sg.path, sg.on, sg.flick = path, true, CamPlan.WOUND end
	-- (the key pressed on, into a wall: W and S along the slot let it slip)
	r.script[#r.script + 1] = { t = try.turn, face = face, toward = f.c + face:Cross(Vector3.yAxis) * (100 * side), flick = CamPlan.WOUND }
	local drop = v * v - 2 * g * (f.y - step.from.y)
	r.name, r.sampled, r.fine, r.run, r.lateOf, r.sideOf = "sampled", true, true, false, try.late, side
	r.below = math.min(step.from.y, f.y) + (body.ground or 3) - 2
	r.belowAir = f.grab[1] - 0.5
	r.span = try.late + (v + math.sqrt(math.max(0, drop))) / g + 0.35
	r.goal = goal
	return r
end

-- where a run's points hang still in the slot: their number, nil when they don't
function Lodge.hung(pts, goal)
	local f, from = goal.floor, nil
	for i = 2, #pts do
		local p = pts[i]
		local still = (p - pts[i - 1]).Magnitude < Lodge.STILL and p.Y >= f.grab[1] and p.Y <= f.grab[2] + 1 and Floors.inside(f, p, -0.3)
		from = still and (from or i) or nil
		if from and pts.t[i] - pts.t[from] >= Lodge.HANG then return i end
	end
	return nil
end

-- the end it gets out at from hanging at pos looking along `look` (the one it faces: it slides out forward), and the studs it hangs too low
-- for that (0: high enough). nil: it faces none
function Lodge.out(goal, pos, look)
	local best, short = nil, 0
	for _, e in ipairs(goal.ends or {}) do
		local s = e.need - (pos.Y - Lodge.SINK * math.max(0, (e.pos - pos):Dot(e.dir)))
		if look:Dot(e.dir) >= 0.5 and (not best or s < short) then best, short = e, s end
	end
	return best, math.max(0, short)
end

-- is a body at pos not yet where the plan of the first leg r turns into the slot
function Lodge.behind(r, pos)
	local pts, t = r.pts, r.script[#r.script].t
	local at, was = pts[#pts], pts[1]
	for i = 1, #pts do
		if pts.t[i] <= t - 0.05 then was = pts[i] end
		if pts.t[i] >= t then at = pts[i] break end
	end
	local way = flat(at - was)
	return way.Magnitude > 0.1 and flat(at - pos):Dot(way.Unit) > Lodge.BEHIND
end

-- how far a first leg came from hanging there (Tight's missOf: 0: it does); marks where (r.hangAt: { pos, look })
function Lodge.miss(step, goal, r, body, world, slice)
	if r.pts then
		-- (an error's run: turned where the plan turns, as the follower does)
		local k = #r.script
		local r2 = table.clone(r)
		r2.script = table.clone(r.script)
		r2.script[k] = table.clone(r.script[k])
		r2.script[k].t = r.script[k].t + Lodge.WAIT
		Recipes.run(step, r2, body, world, slice)
		local pts = Recipes.last
		if not pts then return Sampler.LOST end
		for i = 1, #pts do
			if pts.t[i] >= r.script[k].t and (pts.t[i] >= r2.script[k].t or not Lodge.behind(r, pts[i])) then r2.script[k].t = pts.t[i] break end
		end
		r = r2
	end
	Recipes.run(step, r, body, world, slice)
	local pts = Recipes.last
	if not pts then return Sampler.LOST end
	local i = Lodge.hung(pts, goal)
	local e, short = nil, 0
	if i and goal.ends then
		e, short = Lodge.out(goal, pts[i], flat(pts.f[i]).Unit)
		if not e then return Sampler.LOST end
	end
	if short > 0 then return 0.01 + Sampler.LOW * short end
	if i then
		if not r.pts then
			r.pts, r.hangAt = pts, { pos = pts[i], look = flat(pts.f[i]).Unit }
			r.time = pts.t[i]
		end
		return 0
	end
	local f, best, at = goal.floor, Sampler.LOST, nil
	for k = 2, #pts do
		local p = pts[k]
		if pts.t[k] > r.lateOf + 0.1 then
			local d = flat(p - Floors.nearest(f, p, 0)).Magnitude + Sampler.LOW * math.max(0, f.grab[1] - p.Y) + 0.2 * math.max(0, p.Y - f.grab[2])
			if d < best then best, at = d, pts.t[k] end
		end
	end
	r.thereT = at
	return 0.01 + best
end

-- a second leg's recipe: from hanging still at step.mid ({ pos, look }), one key held along the points
function Lodge.off(try, side, step, goal, body)
	local mid, b = step.mid, goal.floor
	if mid.side and side ~= mid.side then return nil end -- (the key it hangs with stays held)
	local ground, g = body.ground or 3, body.gravity or 196.2
	local P = table.clone(try.points)
	P[1] = Vector3.new(mid.pos.X, P[1].Y, mid.pos.Z)
	local r = Recipes.steered(P, body, side, 0, nil, Sampler.rest(b, P))
	if not r then return nil end
	local sg = r.script[1]
	sg.tap, sg.flick, sg.yaw = nil, CamPlan.WOUND, CamPlan.yawOf(mid.look)
	r.name, r.sampled, r.fine, r.run, r.lateOf, r.sideOf, r.look = "sampled", true, true, false, 0, side, mid.look
	r.mid, r.p = mid, mid.pos - Vector3.new(0, ground, 0)
	r.launch = { p = mid.pos, v = Vector3.zero, t = 0 }
	r.belowAir = Tight.sunk(b, body)
	r.below = r.belowAir
	r.span = math.sqrt(2 * math.max(0.1, mid.pos.Y - r.belowAir) / g) + 0.35
	return r
end

-- the spot it hangs at as the start of a tight search
local function start(mid, body)
	local p = mid.pos - Vector3.new(0, body.ground or 3, 0)
	return { part = mid, slot = true, y = p.Y, c = p, u = Vector3.xAxis, v = Vector3.zAxis, hu = 0.02, hv = 0.02, normal = Vector3.yAxis }
end

-- the second legs from `mid` onto step.to, steadiest first (nil: none), and the sims run
function Lodge.on(step, mid, body, world, slice, opts)
	opts = opts or {}
	local a = start(mid, body)
	local s2 = { kind = "wrap", from = a, to = step.to, p = a.c, q = step.q, time = 0, technique = true, harms = step.harms, mid = mid,
		goals = { { floor = step.to, recipe = Lodge.off } } }
	return Tight.search(s2, body, world, slice, { time = opts.time or Lodge.TIME, seed = opts.seed })
end

-- slid from pos to the end e, as far as it can be said: where it hangs there
function Lodge.slid(pos, e, side)
	local d = math.max(0, (e.pos - pos):Dot(e.dir))
	if d <= Lodge.AT then return { pos = pos, look = Lodge.lean(e.dir, side, Lodge.REST), side = side } end
	return { pos = Vector3.new(e.pos.X, pos.Y - Lodge.SINK * d, e.pos.Z), look = Lodge.lean(e.dir, side, Lodge.REST), side = side }
end

-- the slide there: a leg that ends hanging again (world/auto/drive)
function Lodge.slide(goal, pos, look, e, side)
	return { name = "slide", slide = e, goal = goal, mid = { pos = pos, look = look }, p = pos - Vector3.new(0, 3, 0), dir = e.dir, look = look, aim = e.pos,
		script = { { t = 0 } }, steady = 1, fine = true, sampled = true, time = 1.5, sideOf = side }
end

-- the ways on from hanging at pos looking along `look` in goal's slot, step's first leg over: first the slide to the end it goes out at. nil: none
function Lodge.next(step, goal, pos, look, side, body, world, slice, opts)
	local e, short = Lodge.out(goal, pos, look)
	if not e or short > Lodge.RISE + Lodge.MORE then return nil, 0 end
	if (e.pos - pos):Dot(e.dir) > Lodge.AT then return { Lodge.slide(goal, pos, look, e, side) }, 0 end
	return Lodge.on(step, { pos = pos, look = Lodge.lean(e.dir, side, Lodge.REST), side = side }, body, world, slice, opts)
end

-- the ends of a slot it gets out of onto b, and the height each takes: looked for with quick lines from lo up to hi
local function endsOf(spot, lo, hi, b, body, world, slice)
	local ends = {}
	for _, k in ipairs({ 1, -1 }) do
		local dir = spot.d * k
		local at = spot.c + dir * spot.half
		local y = lo
		while y <= hi do
			local pos = Vector3.new(at.X, y, at.Z)
			local map, field = Weave.map(start({ pos = pos }, body), b, body, world)
			if not map or not field(at.X, at.Z) then break end
			local lines = Weave.lines(map, body, field, slice, Lodge.LOOK, pos)
			if lines then
				ends[#ends + 1] = { pos = pos, dir = dir, need = y + Lodge.MORE, line = lines[1].points }
				break
			end
			y = y + Lodge.RISE
		end
	end
	-- (the one it gets out at from lowest first: a first leg turns to face it)
	table.sort(ends, function(p, q) return p.need < q.need end)
	return ends
end

-- the way out at e after the leg r, as far as a line says it
function Lodge.guess(step, r, e)
	local from = Lodge.slid(r.hangAt.pos, e, r.sideOf).pos
	local pts, n = { from, t = { 0 } }, #e.line
	for i = 2, n do
		local q = e.line[i]
		pts[i] = Vector3.new(q.X, from.Y + (step.to.y + 3 - from.Y) * (i / n) ^ 2, q.Z)
		pts.t[i] = pts.t[i - 1] + math.max(0.02, (flat(pts[i] - pts[i - 1])).Magnitude / 16)
	end
	return { name = "guess", guess = true, p = from, pts = pts, aim = step.q, look = r.look, dir = e.dir, script = { { t = 0, face = e.dir } }, steady = 0 }
end

-- the move from step.from over a slot onto step.to: recipes with their second leg (r.legs), steadiest first; nil when there is
-- none, the sims run and was there a slot it gets into and out of
function Lodge.chain(step, body, world, slice, opts)
	opts = opts or {}
	local a, b = step.from, step.to
	local ground, g = body.ground or 3, body.gravity or 196.2
	local grid = Weave.map(a, b, body, world)
	if not grid then return nil, 0 end
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local top = a.y + ground + v * v / 2 / g
	-- (the ones with the shortest way over them first)
	local spots = {}
	for _, s in ipairs(Lodge.spots(grid.solids)) do
		local lo, hi = math.max(s.y0, b.y + ground + Lodge.OVER), math.min(s.y1, top - 1)
		local f = { c = s.c, u = s.d, v = s.n, hu = s.half, hv = 0.1, y = 0, normal = Vector3.yAxis }
		local way = flat(Floors.nearest(a, s.c, 0) - Floors.nearest(f, a.c, 0)).Magnitude + flat(Floors.nearest(b, s.c, 0) - Floors.nearest(f, b.c, 0)).Magnitude
		if hi > lo + 0.5 and way <= Lodge.NEAR then spots[#spots + 1] = { s = s, lo = lo, hi = hi, way = way } end
	end
	table.sort(spots, function(p, q) return p.way < q.way end)
	Lodge.last = { spots = spots }
	local sims, looked = 0, {}
	-- (a quick look at each: a line into it, and out of it from there)
	for i = 1, #spots do
		local c = spots[i]
		if #looked >= Lodge.SPOTS then break end
		local goal = Lodge.goal(c.s, c.lo, c.hi, ground)
		local map, field = Weave.map(a, goal.floor, body, world)
		local lines = map and Weave.lines(map, body, field, slice, Lodge.LOOK, nil, true)
		if lines then
			c.y = lines[1].y
			for _, w in ipairs(lines) do c.y = math.max(c.y, w.y) end
			c.ends = endsOf(c.s, c.lo, c.y, b, body, world, slice)
			if #c.ends > 0 then
				local need = math.min(c.ends[1].need, c.ends[#c.ends].need)
				c.goal = Lodge.goal(c.s, need, math.max(c.hi, need + 1), ground, c.ends)
				looked[#looked + 1] = c
			end
		end
	end
	for k, c in ipairs(looked) do
		local s1 = { kind = "wrap", from = a, to = b, p = step.p, q = c.goal.floor.c, time = 0, technique = true, harms = step.harms, goals = { c.goal } }
		-- (its first legs, with these keys)
		local function into(seed, sides)
			local list, n = Tight.search(s1, body, world, slice, { time = opts.time or Lodge.TIME, seed = seed, sides = sides })
			sims = sims + n
			if not list or list[1].steady < Lodge.POOR then
				-- (once more from other tries)
				local was = list
				list, n = Tight.search(s1, body, world, slice, { time = opts.time or Lodge.TIME, seed = seed + 23, sides = sides })
				sims = sims + n
				if was and not (list and list[1].steady > was[1].steady) then list = was end
				if list and list[1].steady <= 0 then list = nil end
			end
			return list
		end
		local first = into((opts.seed or 11) + 50 * k)
		c.first = first
		-- (the key it hangs with stays held on the way out, and from most slots only one of them gets out: live ten tries with the
		-- other one hung there without a way on. None with a leg's key: a leg with the other)
		local no = {}
		for _ = 1, first and 2 or 0 do
			local r = nil
			for _, r2 in ipairs(first) do if not no[r2.sideOf or 0] then r = r2 break end end
			-- (or a shaky one, as it was looked for among both)
			if not r or next(no) and r.steady < Lodge.FAIR then
				local was, others = r, {}
				for _, key in ipairs({ 1, -1 }) do if not no[key] then others[#others + 1] = key end end
				local more = into((opts.seed or 11) + 50 * k + 31, others)
				if more and not (was and was.steady >= more[1].steady) then first, r = more, more[1] end
				if not r then break end
			end
			local e = Lodge.out(c.goal, r.hangAt.pos, r.hangAt.look)
			local list, n2 = Lodge.on(step, Lodge.slid(r.hangAt.pos, e, r.sideOf), body, world, slice, { time = opts.time, seed = (opts.seed or 11) + 50 * k })
			sims = sims + n2
			c.second = list
			if list then
				r.legs, r.steadyAll = { list[1] }, r.steady * list[1].steady
				local out = { r }
				for _, r2 in ipairs(first) do if r2 ~= r and r2.sideOf == r.sideOf then r2.legs = r.legs out[#out + 1] = r2 end end
				return out, sims, true
			end
			no[r.sideOf or 0] = true
		end
	end
	-- (no way out worked out yet, but there is a line for one: it is looked for again from where it really hangs)
	for _, c in ipairs(looked) do
		if c.first then
			for _, r in ipairs(c.first) do r.legs = { Lodge.guess(step, r, Lodge.out(c.goal, r.hangAt.pos, r.hangAt.look)) } end
			return c.first, sims, true
		end
	end
	return nil, sims, #looked > 0
end

-- does the body hang in that slot: { pos, look }, nil when it doesn't
function Lodge.at(goal, pos, look)
	local f = goal.floor
	if pos.Y < f.grab[1] - Lodge.LOWER or pos.Y > f.grab[2] + 1 or not Floors.inside(f, pos, -0.5) then return nil end
	return { pos = pos, look = flat(look).Unit }
end

return Lodge
