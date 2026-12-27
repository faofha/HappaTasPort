-- ================================================================================================
--  AUTO COMPLETE: SAMPLER  (TASpectrum world, 3.5): a jump no recipe makes. The next platform right over this one (step
--  off its side and swing back in), a bar one stud wide with no room for a run-up, a corner to bend round: instead of
--  one more recipe for each shape, many different jumps are tried in the sim: a takeoff anywhere the body can stand on
--  a (past its edge too), none to two corners, a landing on b, facing the way or side on with shift lock, Space at once
--  or just after the edge. More than half of the tries are small changes of the ones that came closest (a near miss
--  becomes a landing far sooner than a new try does), or of the ones that landed. The ones that
--  land are run again nudged (the follower never hits the takeoff exactly): the steadiest come first, KEEP of them,
--  the follower tries the next one after a miss in the game.
--  (Live in Tower of True Skill, jumps 3 - 16: the recipes made none, this found landings for 11 of 14)
-- ================================================================================================
local Air = import("world/auto/airpath")
local Danger = import("world/auto/danger")
local Floors = import("world/auto/floors")
local Flyer = import("world/auto/flyer")
local Recipes = import("world/auto/recipes")
local Sim = import("world/trajectory/sim")

local Sampler = {}
Sampler.TIME = 5 -- (seconds of planning one pair of floors gets at most)
Sampler.TRIES = 2000 -- (sims one pair gets at most)
Sampler.HITS = 24 -- (landings after which it stops looking and picks the steadiest)
Sampler.SURE, Sampler.SURE_TIGHT = 6, 0.6 -- (or this many that land from every nudge; one that rubs along a wall counts as this much of one)
Sampler.KEEP = 6
Sampler.OVERHANG = 0.2 -- (studs past a's edge the root may stand at the takeoff. Live a body walks up to ~0.6 past, but the
-- turn into shift lock slides it up to half a stud: from 0.45 past a thin bar's end it dropped off while lining up)
Sampler.IN = 0.2 -- (studs inside b's edge it aims at)
Sampler.AROUND = 3.5 -- (studs past the two spots a corner may be)
Sampler.LATE = { 0, 0.05, 0.1, 0.15 } -- (seconds from the start to the jump: 0.15 from an edge is ~0.1 s off it, inside
-- Roblox's 0.13 s of coyote time, and the farthest a jump goes)
Sampler.SIDES = { 1, 1, 1, 0, 2, 2 } -- (1 = side on, 0 = facing the way, W; 2 = facing b square on all along, the keys around that:
-- backing out from under a step and going back in with W, no camera turn)
Sampler.WAITS = 1 -- (studs a way is behind its walk that count as waiting)
Sampler.TURN_RISE, Sampler.TURN_SHARE, Sampler.TURN_AT = 6, 0.4, 0.65 -- (up more than this, side 2 is this often side 3: square on
-- too, turned round TURN_AT s after the jump. A pull-up whose head a ceiling stops hangs there; turned away from the
-- ledge the climb ends and the floor under its edge lifts the body in, as a reference run got on a tower's shelves)
Sampler.TURN_FIRST = 16 -- (such tries before the random ones)
Sampler.LANES = 0.5 -- (the share of new tries that go out to a line beside the straight one, along it, and in at the end:
-- past a wall standing between the two, which two corners at random hardly ever make)
Sampler.FLIGHTS, Sampler.FLIGHTS_NONE = 10, 40 -- (quick flights (world/auto/flyer) a pair of floors gets for each sim it may
-- use, and while not one of them has landed: a jump round a wall's end took one try in a thousand)
Sampler.BATCH = 40 -- (quick flights after which the surest one so far may get a sim, one that lands from every nudge at once)
Sampler.WRONG = 4 -- (sims missed from one spot after which its quick flights aren't believed any more)
Sampler.GOOD_SHARE = 0.6 -- (the share of tries that change a quick flight that landed)
Sampler.DOUBT = 10 -- (no flight landed: this many of the closest get a sim all the same)
Sampler.NUDGES = { { 1, 0, true }, { -1, 0, true }, { 0, 1, true }, { 0, -1, true }, { 0.7, 0.7 }, { -0.7, -0.7 } } -- (true: the
-- whole line is moved, else the takeoff)
Sampler.WAYS, Sampler.WAY_SIDES = 5, { 1, 2, 0 } -- (3.5: ways of the flight map's (world/auto/airpath) tried before anything
-- else, each with these sides)
Sampler.JITTER = 0.5 -- (studs a landed try's points move at most in a small change of it)
Sampler.NEAR, Sampler.NEAR_SHARE = 24, 0.65 -- (the closest misses kept, and the share of tries that change one of them)
Sampler.SAME, Sampler.CELL = 3, 2 -- (of those at most SAME from one spot (CELL studs) facing one way: or they are all one dead
-- end, live a line under the wall to land on, and the way round its end was never tried)
Sampler.EDGE = 0.5 -- (the share of new takeoffs right at one of a's edges: out and round starts there)
Sampler.HOPELESS_TRIES, Sampler.HOPELESS = 100, 5 -- (after this many tries with none closer than this, past what a jump of
-- that height has to miss by before its pull-up (Sampler.need): given up. A platform over a closed ceiling took the
-- whole plan's time live, the one beside it was never tried)
Sampler.WARM = 60 -- (new tries before the first of those)
Sampler.LOST = 30 -- (studs a spot with no way on to b counts as beside it)
Sampler.LOW = 1.5 -- (a stud too low counts as this many studs beside)
Sampler.NUDGE = 0.15 -- (studs the takeoff is moved in the checks for steadiness)
Sampler.SHIFT = 0.25 -- (studs its whole line is moved in the others: the path steers back onto its points, so a moved start
-- alone says nothing about the end of it. Live a pull-up planned 0.1 past a bar's end slipped by it 10 times in a row)
Sampler.HEAD_PAD = 0.5 -- (studs the head is wider in the last check: live a body turning in a 2 stud wide way was up to 0.35 beside
-- its plan and hit the lintel over it)
Sampler.ROOM, Sampler.RUB = 0.2, 0.2 -- (a body this many studs wider on every side that touches something but b on its way: ranked as
-- if this much less steady. Live a body rubbing along a wall ended 0.8 studs behind its plan and missed)
Sampler.ROUGH, Sampler.ROUGH_TIME, Sampler.ROUGH_FLIGHTS = 6, 1.5, 10000 -- (3.5: with this many landings that brush along a damage brick and none that doesn't, this
-- many seconds in: those are taken, at a price (world/auto/route))
Sampler.ALONG = 0.01 -- (a step along a damage brick counts as this many studs of a miss)
Sampler.HURTS = 0.04 -- (a jump that brushes along one is ranked as if this much less steady for each point of health it costs)
Sampler.ALIKE = 2 -- (ways kept that come in at b from the same spot (CELL) facing the same way, while others are there)
Sampler.MIN_STEADY = 0.5 -- (a jump landing in fewer of its nudged runs is only kept when nothing better is there)
Sampler.RISE = 0.3 -- (studs higher than a jump and Air.lift say b may be at most)
Sampler.DROP = 150 -- (studs down at most; live a 62 stud drop 17 studs across goes on to a tower's next part)
Sampler.GAP = 11 -- (studs between the two outlines at most)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- is there a spot on b, or just past its edge, with room to stand? (slabs lying on each other have tops nobody can get
-- to; live a stack of them took a third of a plan's time)
function Sampler.room(b, body, world)
	if not world.overlap then return true end
	local ground = body.ground or 3
	local size = Vector3.new(0.95, ground + 1, 0.95)
	local o = 0.4
	-- (on a slope over where the platform itself rises under the box: live every ramp steeper than 23 degrees had no room)
	local n = b.normal
	local over = 0.2 + size.X / 2 * (math.abs(n.X) + math.abs(n.Z)) / math.max(n.Y, 0.1)
	local hv = b.round or b.hv
	local nu, nv = math.clamp(math.ceil(b.hu), 2, 6), math.clamp(math.ceil(hv), 2, 6)
	for i = 0, nu do
		for j = 0, nv do
			local p = b.c + b.u * ((i / nu * 2 - 1) * (b.hu + o)) + b.v * ((j / nv * 2 - 1) * (hv + o))
			local y = Floors.heightAt(b, p.X, p.Z)
			if not world.overlap(CFrame.new(p.X, y + over + size.Y / 2, p.Z), size) then return true end
		end
	end
	return false
end

local function flight(body, rise)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	return (v + math.sqrt(math.max(0, v * v - 2 * g * rise))) / g
end

-- the studs between a and b's outlines worth trying: GAP, further down what the fall carries it with a late jump
function Sampler.reach(rise, body)
	if rise >= 0 then return Sampler.GAP end
	return math.max(Sampler.GAP, (flight(body, rise) + Sampler.LATE[#Sampler.LATE]) * (body.walkSpeed or 16) + 0.5)
end

-- how far over a's top the root gets in a jump
function Sampler.top(body)
	local v, g = Air.jump(body)
	return (body.ground or 3) + v * v / (2 * g)
end

-- how many studs up b may be at most (onto a thin slab a body gets from under its top, onto a thick part it doesn't)
function Sampler.lift(b, body) return Sampler.top(body) - Air.lift(b) + Sampler.RISE end

-- can b be worth trying from a at all?
function Sampler.worth(a, b, body)
	local rise = Floors.rise(a, b)
	if rise > Sampler.lift(b, body) or rise < -Sampler.DROP then return false end
	return Floors.gap(a, b) <= Sampler.reach(rise, body)
end

-- does a way that is at its points at these times stop on it somewhere? (which: the leg)
local function waits(points, times, ws, i)
	return times ~= nil and (times[i + 1] - times[i]) * ws > flat(points[i + 1] - points[i]).Magnitude + Sampler.WAITS
end

-- where the keys bring it to a stop: up to HOLD further on from its landing, HOLD_IN inside b (let go to stop right at b's
-- edge, a jump a little short stood beside it)
Sampler.HOLD, Sampler.HOLD_IN = 1.5, 0.4
function Sampler.rest(b, points)
	local q = points[#points]
	local d = flat(q - points[#points - 1])
	if d.Magnitude < 1e-3 then return q end
	local at = q
	for k = 1, 6 do
		local x = q + d.Unit * (Sampler.HOLD * k / 6)
		if not Floors.inside(b, x, Sampler.HOLD_IN) then break end
		at = x
	end
	return at
end

-- a recipe from its takeoff, corners and landing, started standing. side (Sampler.SIDES): 1, 0: one key held (D, or A where it
-- bends round the left; W), the camera steering along the points (Recipes.steered); 2, 3: the camera still, the keys toward each
-- point in turn. times: when it is at each point (a way that waits somewhere), else as the walk gets there. nil: a way that
-- waits can't be steered
function Sampler.recipe(points, side, late, body, a, b, times, noLock)
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	local still = side >= 2
	for i = 1, #points - 1 do if not still and waits(points, times, ws, i) then still = true end end
	if still and side < 2 and not noLock then return nil end
	local r
	local rest = Sampler.rest(b, points)
	if not still then
		r = Recipes.steered(points, body, side == 1 and Recipes.bendsLeft(points) and -1 or side, late, noLock, rest)
		if not r then return nil end
	else
		r = Recipes.threadRecipe(points[1], points[#points], points, body, nil, { late = late, times = times, rest = rest })
		for _, sg in ipairs(r.script) do sg.stop = true end
	end
	r.name, r.sampled, r.run, r.lateOf, r.sideOf, r.times = "sampled", true, false, late, side, times
	if side >= 2 then
		-- (b's side nearest to the last leg's way in)
		local d = flat(points[#points] - points[#points - 1])
		if d.Magnitude < 1e-3 then d = flat(b.c - points[1]) end
		local u, v = flat(b.u), flat(b.v)
		if u:Dot(d) < 0 then u = -u end
		if v:Dot(d) < 0 then v = -v end
		local face = u:Dot(d) > v:Dot(d) and u or v
		face = face.Magnitude > 1e-3 and face.Unit or Vector3.zAxis
		for _, sg in ipairs(r.script) do sg.cam, sg.side, sg.face = nil, nil, face end
		r.side, r.dir, r.look = nil, face, face
		if side == 3 then
			local last = table.clone(r.script[#r.script])
			last.t, last.face, last.tap = math.max(last.t, late) + 0.01, -face, nil
			last.t = math.max(last.t, late + Sampler.TURN_AT)
			r.script[#r.script + 1] = last
		end
	end
	local rise = points[#points].Y - points[1].Y
	r.span = late + flight(body, rise) + (rise > 6 and 0.8 or 0.35) + (side == 3 and 0.3 or 0)
	r.below = math.min(points[1].Y, points[#points].Y) + (body.ground or 3) - 2
	r.belowAir = Air.sunk(b, body, points[#points].Y)
	return r
end

-- how close a try's points came to getting onto b: the least studs beside its outline (field: Air.field's, round the walls
-- between: live jumps straight up on the wrong side of a wall counted as the closest) and (LOW times) under the height it
-- still gets on from (Air.lift: counted from standing on it, the way down past the jump's top, when a pull-up gets there,
-- was never the closest)
function Sampler.miss(pts, b, body, field)
	local best, lift = math.huge, Air.lift(b)
	for i = 2, #pts do
		local p = pts[i]
		local q = Floors.nearest(b, p, 0)
		local side = flat(p - q).Magnitude
		if field then side = math.max(side, field(p.X, p.Z) or Sampler.LOST) end
		local d = side + Sampler.LOW * math.max(0, q.Y + lift - p.Y)
		if d < best then best = d end
	end
	return best
end

-- the miss a jump up to b, `rise` over its takeoff, has anyway: its highest point under where b takes it
function Sampler.need(rise, body, b)
	return Sampler.LOW * math.max(0, rise + Air.lift(b) - Sampler.top(body))
end

-- the share of nudged takeoffs it still lands from, and whether there is room beside it all the way, and the sims run.
-- least: a share it has to reach to be of any use: given up as soon as it can't
function Sampler.steady(step, r, body, world, slice, least)
	local all, n, ok = #Sampler.NUDGES + 1, 0, 0
	local function lost() return (all - (n - ok)) / all < (least or 0) - 1e-6 end
	for _, d in ipairs(Sampler.NUDGES) do
		-- (the script stays the planned one: only where it starts moves, or all of its points)
		local r2 = table.clone(r)
		if not d[3] then
			r2.p = r.p + Vector3.new(d[1], 0, d[2]) * Sampler.NUDGE
		else
			local by, path = Vector3.new(d[1], 0, d[2]) * Sampler.SHIFT, nil
			r2.p, r2.script = r.p + by, {}
			for k, sg in ipairs(r.script) do
				local s2 = table.clone(sg)
				if sg.toward then s2.toward = sg.toward + by end
				if sg.path then
					path = path or {}
					for i, q in ipairs(sg.path) do path[i] = q + by end
					s2.path = path
				end
				r2.script[k] = s2
			end
		end
		n = n + 1
		local land = Recipes.run(step, r2, body, world, slice)
		if land and not land.graze then ok = ok + 1 end
		if lost() then return ok / all, false, n end
	end
	local r3 = table.clone(r)
	r3.headPad = Sampler.HEAD_PAD
	n = n + 1
	if Recipes.run(step, r3, body, world, slice) then ok = ok + 1 end
	if lost() then return ok / all, false, n end
	local box, wide = body.box or Vector3.new(2, 2, 1), table.clone(body)
	wide.box = Vector3.new(box.X + 2 * Sampler.ROOM, box.Y, box.Z + 2 * Sampler.ROOM)
	local land, _, info = Recipes.run(step, r, wide, world, slice)
	return ok / all, land ~= nil and (not info.wall or info.wallPart == step.to.part), all + 1
end

-- (3.5) jumps into a ladder of plain bars (step.ladder) that starts a jump over a: beside its face, in square on with
-- shift lock at the lowest space between two bars, W held up to the top. The ones that get up, steadiest first (nil when
-- none), and the sims run
Sampler.GRAB_TIME, Sampler.GRAB_KEEP = 3, 8 -- (seconds of planning at most; climbs that get up before it stops looking)
function Sampler.grabs(step, body, world, slice)
	if step.noLock then return nil, 0 end
	local a, b, L = step.from, step.to, step.ladder
	local low, ground = L.rungs[1], body.ground or 3
	local box, ws = body.box or Vector3.new(2, 2, 1), math.max(body.walkSpeed or 16, 1e-3)
	local spent0, t0 = slice and slice.spent or 0, os.clock()
	local hits, sims = {}, 0
	local faces = {}
	for _, f in ipairs({ { low.u, low.hu, low.v, low.hv }, { -low.u, low.hu, low.v, low.hv }, { low.v, low.hv, low.u, low.hu }, { -low.v, low.hv, low.u, low.hu } }) do
		local n = flat(f[1])
		if n.Magnitude > 0.9 then
			n = n.Unit
			local face = low.c + n * f[2]
			local s = face + n * (box.Z / 2 + 0.1)
			local d = flat(Floors.nearest(a, s, 0) - s).Magnitude
			-- (room for the body in front of the bars, and near enough for the jump)
			local room = CFrame.lookAt(Vector3.new(s.X, low.y + 0.5, s.Z), Vector3.new(s.X, low.y + 0.5, s.Z) - n)
			if d <= flight(body, 0) * ws and not (world.overlap and world.overlap(room, Vector3.new(0.8, 3, math.max(0.1, box.Z - 0.15)))) then
				faces[#faces + 1] = { n = n, face = face, side = flat(f[3]).Unit, half = f[4], d = d }
			end
		end
	end
	table.sort(faces, function(x, y) return x.d < y.d end)
	local up = (step.to.y - a.y) / (Sim.CLIMB_K * ws)
	for _, f in ipairs(faces) do
		for _, late in ipairs({ 0, 0.05, 0.1 }) do
			for _, back in ipairs({ 0.2, 0.5 }) do -- (beside the bars' face on the way there)
				for _, k in ipairs({ 0, 0.5, -0.5 }) do
					for _, lead in ipairs({ 1, 0.8, 0.6 }) do -- (turned in at them before it is level with the slot: it slides on)
						local over = (slice and slice.spent or 0) - spent0
						if not slice then over = os.clock() - t0 end
						if #hits >= Sampler.GRAB_KEEP or over > Sampler.GRAB_TIME then break end
						local mid = f.face + f.side * (k * math.max(0, f.half - 0.2)) + f.n * (box.Z / 2 + back)
						local p = Floors.nearest(a, mid, 0.3)
						local way = flat(mid - p)
						local turn = p + way * lead
						local aim = mid - f.n * (back + box.Z / 2 + 1)
						local pts = { p, Vector3.new(turn.X, p.Y, turn.Z), Vector3.new(aim.X, b.y, aim.Z) }
						local r = Recipes.threadRecipe(p, pts[3], pts, body, nil, { late = late })
						r.name, r.sampled, r.run, r.lateOf, r.sideOf, r.dir, r.grab = "sampled", true, false, late, 2, -f.n, true
						for _, sg in ipairs(r.script) do sg.cam, sg.side, sg.face = nil, nil, -f.n end
						r.script[#r.script + 1] = { t = r.script[#r.script].t + 0.15, move = -f.n, face = -f.n }
						r.span = late + flight(body, 0) + up + 0.6
						r.below = a.y + ground - 2
						r.belowAir = a.y + ground + 1.5
						sims = sims + 1
						local land = Recipes.run(step, r, body, world, slice)
						if land then
							r.pts = land
							r.steady = Sampler.steady(step, r, body, world, slice)
							sims = sims + 7
							hits[#hits + 1] = r
						end
						if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
					end
				end
			end
		end
		if #hits > 0 then break end
	end
	if #hits == 0 then return nil, sims end
	table.sort(hits, function(x, y)
		if x.steady ~= y.steady then return x.steady > y.steady end
		return x.len < y.len
	end)
	for i = #hits, Sampler.KEEP + 1, -1 do hits[i] = nil end
	return hits, sims
end

-- jumps from step.from to step.to that land in the sim, steadiest first (nil when none), and the sims run
function Sampler.search(step, body, world, slice, opts)
	opts = opts or {}
	local a, b = step.from, step.to
	local rng = Random.new(opts.seed or 7)
	local hits, sims = {}, 0
	local rise = Floors.rise(a, b)
	local reach = Sampler.reach(rise, body)
	local spent0 = slice and slice.spent or 0
	local t0 = os.clock()
	local function spent()
		if slice and slice.spent then return slice.spent - spent0 end
		return os.clock() - t0
	end
	local function spot(f, m)
		local hu, hv = math.max(f.hu - m, 0.01), math.max((f.round or f.hv) - m, 0.01)
		if f.round then hu = hv end
		local p = f.c + f.u * (rng:NextNumber(-1, 1) * hu) + f.v * (rng:NextNumber(-1, 1) * hv)
		return Vector3.new(p.X, Floors.heightAt(f, p.X, p.Z), p.Z)
	end
	-- (from a big floor: only takeoffs near b are worth a sim)
	local function takeoff()
		local p
		for _ = 1, 40 do
			p = spot(a, -Sampler.OVERHANG)
			if not a.round and rng:NextNumber() < Sampler.EDGE then
				local hu, hv = a.hu + Sampler.OVERHANG - rng:NextNumber(0, 0.5), a.hv + Sampler.OVERHANG - rng:NextNumber(0, 0.5)
				local s = rng:NextNumber() < 0.5 and -1 or 1
				local d = p - a.c
				if rng:NextNumber() < 0.5 then p = p + a.u * (s * hu - d:Dot(a.u)) else p = p + a.v * (s * hv - d:Dot(a.v)) end
				p = Vector3.new(p.X, Floors.heightAt(a, p.X, p.Z), p.Z)
			end
			if (flat(Floors.nearest(b, p, 0)) - flat(p)).Magnitude <= reach then return p end
		end
		return p
	end
	-- (the ways through the air first; when nothing at all gets through: nothing to look for)
	Sampler.lastNear = nil
	local ways, none, grid = Air.ways(a, b, body, world, slice, Sampler.WAYS, step.harms)
	if none then return nil, 0, true end
	-- (3.5: no way that keeps off the damage bricks around (step.harms): the ones that touch them are as good as any)
	local touch = step.harms ~= nil and grid ~= nil and grid.touch and ways ~= nil
	local field = ways and Air.field(grid, slice) or nil
	local fly = grid and Flyer.new(grid, body, field, step.harms) or nil
	local rough = {} -- (3.5: jumps that land but brush along a damage brick (step.harms))
	local seeds = {}
	for _, s in ipairs(opts.noLock and { 0 } or opts.sides or Sampler.WAY_SIDES) do
		for _, w in ipairs(ways or {}) do seeds[#seeds + 1] = { w = w, side = s } end
	end
	-- near: the closest misses, the closest first; good: quick flights that land, the surest first, no sim yet;
	-- wrong: per spot (cell) how many of those missed in the sim
	local near, good, wrong, steadies, tries, flights = {}, {}, {}, {}, 0, 0
	local most = math.min(opts.tries or Sampler.TRIES, Sampler.TRIES)
	-- (the way out of b at the edge nearest to p)
	local function outOf(p)
		local d = flat(p - Floors.nearest(b, p, 0.3))
		return d.Magnitude > 1e-3 and d.Unit or Vector3.xAxis
	end
	-- (only where a ceiling beside b's edge stops the head before the body is up: elsewhere the pull-up just goes on)
	local upright, tried = false, 0
	if rise > Sampler.TURN_RISE and not opts.noLock and Floors.gap(a, b) <= 1 and world.ray then
		local p = Floors.nearest(a, b.c, 0)
		local e = Floors.nearest(b, p, 0)
		upright = world.ray(Vector3.new(e.X, b.c.Y + 0.2, e.Z) + outOf(p) * 0.4, Vector3.yAxis * 4.8, 0) ~= nil
	end
	-- the next jump to try
	local function propose()
		local pts, side, late, times
		local from, seed = nil, seeds[1]
		if seed then
			table.remove(seeds, 1)
		elseif #hits > 0 and rng:NextNumber() < 0.5 then
			-- (the steadier of two)
			local h1, h2 = hits[rng:NextInteger(1, #hits)], hits[rng:NextInteger(1, #hits)]
			from = h1.steady >= h2.steady and h1 or h2
		elseif #good > 0 and rng:NextNumber() < Sampler.GOOD_SHARE then
			from = good[rng:NextInteger(1, math.min(#good, 8))]
		elseif (ways or tries >= Sampler.WARM) and #near > 0 and rng:NextNumber() < Sampler.NEAR_SHARE then
			from = near[rng:NextInteger(1, #near)]
		end
		if seed then
			pts, side, late, times = table.clone(seed.w.points), seed.side, seed.w.late, seed.w.times
		elseif from then
			local h = from
			local lands = h.pts or h.easy
			pts, side, late, times = {}, h.sideOf, h.lateOf, h.times
			if not lands and rng:NextNumber() < 0.2 then late = Sampler.LATE[rng:NextInteger(1, #Sampler.LATE)] end
			-- (a near miss: small and bigger changes by turns)
			local j = lands and Sampler.JITTER or Sampler.JITTER * rng:NextNumber(0.3, 2)
			for i, q in ipairs(h.points) do
				pts[i] = q + Vector3.new(rng:NextNumber(-j, j), 0, rng:NextNumber(-j, j))
			end
			pts[1] = Floors.nearest(a, pts[1], -Sampler.OVERHANG)
			pts[#pts] = Floors.nearest(b, pts[#pts], Sampler.IN)
		elseif upright and tried < Sampler.TURN_FIRST then
			-- (3.5: straight up beside it, turned round at the top: first, random tries hardly ever make it)
			local q = spot(b, Sampler.IN)
			local p = Floors.nearest(a, q, 0)
			local e, back = Floors.nearest(b, p, 0), outOf(p)
			p = Floors.nearest(a, e + back * rng:NextNumber(1, 2.4), 0)
			q = Floors.nearest(b, p - back * 3, Sampler.IN)
			pts, side, late = { p, p + flat(q - p) * 0.05, q }, 3, 0
			tried = tried + 1
		else
			local p, q = takeoff(), spot(b, Sampler.IN)
			pts = { p }
			local m = Sampler.AROUND
			local way = flat(q - p)
			if way.Magnitude > 2 and rng:NextNumber() < Sampler.LANES then
				-- (a line along one of b's sides: walls stand square to the platforms far more often than not)
				local along = math.abs(way:Dot(b.u)) > math.abs(way:Dot(b.v)) and flat(b.u) or flat(b.v)
				along = along.Magnitude > 1e-3 and along.Unit or way.Unit
				if along:Dot(way) < 0 then along = -along end
				local out = Vector3.new(-along.Z, 0, along.X)
				local len = way:Dot(along)
				local o = rng:NextNumber(math.min(0, way:Dot(out)) - m, math.max(0, way:Dot(out)) + m)
				pts[2] = p + out * o + along * (rng:NextNumber(0, 0.3) * len)
				pts[3] = p + out * o + along * (rng:NextNumber(0.6, 1) * len)
			else
				for _ = 1, rng:NextInteger(0, 2) do
					pts[#pts + 1] = Vector3.new(rng:NextNumber(math.min(p.X, q.X) - m, math.max(p.X, q.X) + m), p.Y,
						rng:NextNumber(math.min(p.Z, q.Z) - m, math.max(p.Z, q.Z) + m))
				end
			end
			pts[#pts + 1] = q
			local sides = opts.sides or Sampler.SIDES
			side = opts.noLock and 0 or sides[rng:NextInteger(1, #sides)]
			late = Sampler.LATE[rng:NextInteger(1, #Sampler.LATE)]
			if side == 2 and upright and rng:NextNumber() < Sampler.TURN_SHARE then side = 3 end
		end
		local r = Sampler.recipe(pts, side, late, body, a, b, times, opts.noLock)
		if not r then return nil end
		r.cell = string.format("%d,%d,%d", side, math.floor(r.p.X / Sampler.CELL), math.floor(r.p.Z / Sampler.CELL))
		return r
	end
	-- keeps a miss (r.miss) when it is one of the closest
	local function missed(r)
		local same, worst = 0, nil
		for i, o in ipairs(near) do if o.cell == r.cell then same = same + 1; worst = i end end
		local fits = #near < Sampler.NEAR or r.miss < near[#near].miss
		if fits and same >= Sampler.SAME then
			fits = r.miss < near[worst].miss
			if fits then table.remove(near, worst) end
		end
		if fits then
			local at = #near + 1
			while at > 1 and near[at - 1].miss > r.miss do at = at - 1 end
			table.insert(near, at, r)
			if #near > Sampler.NEAR then near[#near] = nil end
		end
	end
	-- the real sim
	local sure, need = 0, Sampler.need(rise, body, b)
	local function try(r)
		sims = sims + 1
		r.easy = nil
		step.grazeOk = touch or nil
		local land, _, info = Recipes.run(step, r, body, world, slice)
		if land and land.graze then
			r.along, r.miss = r.along or 1, Sampler.ALONG
			missed(r)
			if #rough < Sampler.NEAR then rough[#rough + 1] = r end
			return
		end
		if land then
			r.pts = land
			-- (lining up beside one too)
			local harm = step.harms and (Danger.cost(step.harms, land, body.ground, a.part, b.part) or 0) + Danger.brush(step.harms, r.p, r.p, body.ground, a.part) or 0
			r.hurts = harm > 0 and harm or nil
			-- (as steady as the KEEP best so far, or it won't be used anyway)
			local n
			table.sort(steadies, function(x, y) return x > y end)
			r.steady, r.clear, n = Sampler.steady(step, r, body, world, slice, steadies[Sampler.KEEP])
			sims = sims + n
			steadies[#steadies + 1], hits[#hits + 1] = r.steady, r
			if r.steady >= 1 then sure = sure + (r.clear and 1 or Sampler.SURE_TIGHT) end
			return
		end
		wrong[r.cell] = (wrong[r.cell] or 0) + 1
		if not (info and info.blocked) and Recipes.last then
			r.miss = Sampler.miss(Recipes.last, b, body, field)
			missed(r)
		end
	end
	-- the share of nudged flights that land too, as Sampler.steady's sims
	local function ease(r)
		local ok = 0
		for _, d in ipairs(Sampler.NUDGES) do
			local n, s = d[3] and 0 or Sampler.NUDGE, d[3] and Sampler.SHIFT or 0
			local lands, _, hurt = fly(r, d[1] * (n + s), d[2] * (n + s), 0, d[1] * s, d[2] * s)
			if lands and (touch or not hurt) then ok = ok + 1 end
		end
		if fly(r, 0, 0, Sampler.ROOM) then ok = ok + 1 end
		return ok / (#Sampler.NUDGES + 1)
	end
	local function on() return sims < most and #hits < Sampler.HITS and sure < Sampler.SURE and spent() < (opts.time or Sampler.TIME) end
	local function clean() return #hits > 0 or #rough < Sampler.ROUGH or (spent() < Sampler.ROUGH_TIME and flights < Sampler.ROUGH_FLIGHTS) end
	while on() and clean() and flights < most * ((#hits == 0 and #good == 0) and (opts.quick or Sampler.FLIGHTS_NONE) or Sampler.FLIGHTS) do
		if #hits == 0 and not ways and tries >= Sampler.HOPELESS_TRIES * (fly and Sampler.FLIGHTS or 1)
			and (not near[1] or near[1].miss - need > Sampler.HOPELESS) then break end
		local r = propose()
		if not r then flights = flights + 1 end
		-- (no farther than the flight carries it)
		if r and r.len <= (r.span + 0.1) * (body.walkSpeed or 16) then
			tries = tries + 1
			if not fly or r.sideOf == 3 then
				try(r)
			else
				-- (3.5: a quick flight first (world/auto/flyer): only the ones that land in it, the surest first, get a sim)
				flights = flights + 1
				local ok, miss, hurt = fly(r)
				if ok and hurt and not touch then
					-- (lands, but along a damage brick: the shorter the better; its small changes are the next tries)
					r.miss, r.along = Sampler.ALONG * hurt, hurt
					missed(r)
					local at = #rough + 1
					while at > 1 and rough[at - 1].along > hurt do at = at - 1 end
					table.insert(rough, at, r)
					if #rough > Sampler.NEAR then rough[#rough] = nil end
				elseif not ok then
					r.miss = miss
					missed(r)
				elseif (wrong[r.cell] or 0) < Sampler.WRONG then
					r.easy = ease(r)
					local at = #good + 1
					while at > 1 and good[at - 1].easy < r.easy do at = at - 1 end
					table.insert(good, at, r)
					if #good > Sampler.NEAR then good[#good] = nil end
				end
				-- (a less sure one only when nothing surer turned up for a while)
				if good[1] and (good[1].easy >= 1 or (flights % Sampler.BATCH == 0 and good[1].easy >= 1 - flights / (most * Sampler.FLIGHTS))) then
					try(table.remove(good, 1))
				end
			end
		end
		-- (a try too long, or with its takeoff inside something, runs no sim to give the frame back)
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	while good[1] and #hits < Sampler.KEEP and on() do try(table.remove(good, 1)) end
	-- (none landed: the quick flight doesn't know everything (a ledge's ladder, a slope): the ones that came closest)
	if #hits == 0 and fly then
		local list = {}
		for i = 1, math.min(#near, Sampler.DOUBT) do list[i] = near[i] end
		for _, r in ipairs(list) do if on() then try(r) end end
	end
	-- (3.5: none that keeps off the damage bricks: the ones that brush along one)
	if #hits == 0 and #rough > 0 then
		touch = true
		local t1 = spent()
		for _, r in ipairs(rough) do
			if #hits < Sampler.KEEP and spent() - t1 < Sampler.TIME / 2 then
				try(r)
			end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
		end
	end
	step.grazeOk = nil
	Sampler.lastFlights = flights
	Sampler.lastNear = near[1] -- (for the tests and the live tools: the closest miss)
	if #hits == 0 then return nil, sims end
	-- (steadiest first, one that rubs along a wall after the others, then D or W before A, then the shortest)
	for _, r in ipairs(hits) do r.score = r.steady - (r.clear and 0 or Sampler.RUB) - (r.hurts or 0) * Sampler.HURTS end
	table.sort(hits, function(x, y)
		if x.score ~= y.score then return x.score > y.score end
		if (x.side == -1) ~= (y.side == -1) then return y.side == -1 end
		return x.len < y.len
	end)
	-- (ways that differ first: when one doesn't work in the game, its twins don't either)
	local out, alike, twins = {}, {}, {}
	for _, r in ipairs(hits) do
		if #out == 0 or r.steady >= Sampler.MIN_STEADY then
			local q = r.points[#r.points - 1]
			local cell = string.format("%d,%d,%d", r.sideOf, math.floor(q.X / Sampler.CELL), math.floor(q.Z / Sampler.CELL))
			alike[cell] = (alike[cell] or 0) + 1
			local list = alike[cell] <= Sampler.ALIKE and out or twins
			list[#list + 1] = r
		end
	end
	for _, r in ipairs(twins) do out[#out + 1] = r end
	for i = #out, Sampler.KEEP + 1, -1 do out[i] = nil end
	return out, sims
end

return Sampler
