-- ================================================================================================
--  AUTO COMPLETE: TIGHT MOVES  (TASpectrum world, 3.5): a jump with hardly any room beside it and none to spare in length:
--  walked off the edge round a wall or a pole that the body rubs along, jumped in coyote time, one key held (D, or A) and
--  the camera curving the way between the parts (CamPlan.steer), onto a platform or a truss's side. Random tries
--  (world/auto/sampler) hardly ever land one: here one way through the air (Air.ways) is improved step by step. First in
--  quick flights (world/auto/flyer) by how close they come, then the closest in the sim the same way, then the ones that
--  land there by how many small errors they land in spite of (Tight.steady). A player's own runs of such jumps are the model
--  (live, Tower of Wigglecore's third and fourth): the body touches the wall all along, 0.05 studs in it, the camera turns
--  smoothly round its corner. The steering goes by where the body is, so the follower comes back onto the line
-- ================================================================================================
local Air = import("world/auto/airpath")
local CamPlan = import("world/auto/camplan")
local Floors = import("world/auto/floors")
local Flyer = import("world/auto/flyer")
local Force = import("world/trajectory/force")
local Recipes = import("world/auto/recipes")
local Sampler = import("world/auto/sampler")
local Sim = import("world/trajectory/sim")
local Weave = import("world/auto/weave")

local Tight = {}
Tight.TIME = 14 -- (seconds of planning a move gets)
Tight.FLY_LEAST = 0.15 -- (the share the quick flights get at least)
Tight.FLY, Tight.SIM = 0.25, 0.85 -- (the shares of it after which the quick flights, then the search for a first landing, end)
Tight.FLY_CLOSE, Tight.AGAIN = 0.15, 12 -- (3.5: the share for flights with the sim's contacts, and how many of a lane's best are flown again so)
Tight.LATES = { 0.1, 0.15, 0.2 } -- (seconds from the start to the jump the ways are looked for with)
Tight.LATE_MIN, Tight.LATE_MAX, Tight.LATE_STEP = 0, 0.3, 0.02 -- (what a try may have, and the most a change moves it)
Tight.JITTER = 0.5 -- (studs a point moves at most in a change: most by far less)
Tight.ONE = 0.5 -- (this share of the changes in the sim moves one point only: `change`)
Tight.POOL, Tight.FROM = 24, 4 -- (the best tries kept, and how many of them are changed)
Tight.SPREAD = 0.6 -- (studs the first tries' points are off the way's)
Tight.LEARN, Tight.LEARN_BY, Tight.LEARN_THIN, Tight.LEARN_MOST = 16, 0.3, 0.42, 0.8 -- (Tight.learn: practice flights of a line, the share of
-- what it was off its points move, how much thinner the body is on them, studs a point moves at most in one)
Tight.WEAVE, Tight.WEAVE_SPREAD = 0.25, 0.05 -- (the share of the time the lines of world/auto/weave get, and as SPREAD for those)
Tight.RUBS = 0.1 -- (what a stud/s against a wall costs such a line's flight)
-- (3.5, of the lines that wind between walls:)
Tight.MIX = 0.6 -- (this share of their changes goes the way two others of the lane differ, not a random one: what makes a flight thread
-- all its gaps and get a little further moves several points at once)
Tight.GIVE_UP, Tight.GIVE_UP_LEAST = 0.5, 1 -- (a flight ends once it can't come within the nearest ones' miss, or the second if less, and
-- these studs more: the way round the walls on the map is up to a stud longer than what it flies)
Tight.AGAIN_LEAST, Tight.LOOKS = 0.2, 30 -- (the share of the time that has to be left for a second look, the other way; and how many of those at most)
Tight.VAIN = 0.5 -- (the share of it after which that begins when no flight lands yet: 27 of 27 searches that found a way had one by then)
Tight.PLAIN = 100 -- (quick flights a lane without such a line gets when none came near: no more than one with, between so many walls)
Tight.START = 3 -- (that many searches' best get a sim before the flights go on from them: three of each of twelve took all of the time)
Tight.CLIMBS = 40 -- (flights of each lane after which the worse half of them is dropped, as ROUNDS)
Tight.POLISH = 0.25 -- (once one lands: how many of its errors less a flight has to miss with to be worth a sim)
Tight.FITS = Weave.REAL -- (a line's room (Weave.CLEAR) that the real body has)
Tight.STAND = 0.04 -- (studs of its width that may be in a wall where it starts)
Tight.LOOSE = 0.15 -- (the share the loose lines get when there are no others, Weave.lines)
Tight.BEND = 5 -- (how many of its points on either side a bend of a guided line takes along at most)
Tight.CORNERS = 7 -- (points of a line at most: now and then a change adds one)
Tight.ROUGH = 4 -- (3.5: and one of the rough flights to be flown again with the sim's contacts)
Tight.CLOSE = 1.5 -- (a quick flight this close is worth a sim)
Tight.LANES = 5 -- (searches of each key to each goal)
Tight.SLIT_CELL, Tight.SLIT_RADII, Tight.SLIT_OFF, Tight.SLIT_LANES = 0.25, { 0.45, 0.5 }, 1.2, 3 -- (ways through a gap hardly wider than
-- the body side on, which the walls it rubs along leave: looked for with finer squares; only the ones this many studs from every
-- other way, with this many searches of each key, and as many for the others then)
Tight.FLIGHTS, Tight.FLY_STALL = 1500, 300 -- (quick flights a lane gets, and how many without a better one end it)
Tight.FIRST = 3 -- (each lane's best this many go to the sim)
Tight.ROUNDS, Tight.LAST = 3, 3 -- (tries of each lane after which the worse half of them is dropped, until so many are left)
Tight.FACED, Tight.CLEAR = math.cos(math.rad(25)), 0.12 -- (Tight.touched: turned this close to the truss, studs its corner keeps off before)
Tight.INTO = 5 -- (studs/s toward it that throw it back; slower it slides along)
Tight.EDGE = 0.7 -- (hanging this far beside the middle at most: at its edge it lets go as soon as it turns)
Tight.BARS_CLEAR = 0.02 -- (studs the body keeps from the walls it flies past: the sim's is thinner, live ways 0.08 in one stopped short at it every time, ways 0.02 clear flew by)
Tight.BARS_GAP, Tight.BARS_NEAR = 0.05, 3 -- (onto bars: clear once it has that much room, out of the gap it starts in; from so near their face on it may
-- slide along what is beside them)
Tight.SLOT_CLEAR, Tight.SLOT_TOUCH = 0.04, 0.1 -- (the same on its way into a slot, and the seconds before its turn there it may touch the walls)
Tight.LAT = 0.15 -- (studs beside the spot on a truss's side it is to hang at)
Tight.SCRAPE_RIGID, Tight.RUBS_RIGID = 1 / 3, 0.5 -- (3.5: these shares of SCRAPE and KNOCK, and of RUBS, where the contacts say what a wall does)
Tight.STALL, Tight.FAIR = 5, 0.5 -- (seconds without a steadier one, once one is at least FAIR: that will do. Live one of 0.19 missed 50 times)
Tight.ROOM = { { 0, 0.1, 0 }, { 0, -0.1, 0 }, { 0, 0, 0.1 }, { 0, 0, -0.1 }, { 0.05, 0, 0 }, { 0.1, 0, 0 }, { 0.15, 0, 0 } } -- (a flight's
-- room is tried with: the body this much wider on each side, the line this far off: x, z)
Tight.IN = 0.1 -- (studs inside b's edge it aims at)
Tight.MISS_MOST = 1.5 -- (studs a run with an error counts at most)
Tight.SURE = 0.85 -- (a move this steady is taken at once)
Tight.KNOCK = 0.015 -- (and what each stud/s a wall takes from it or throws it back with costs: live such a one goes another way)
Tight.SCRAPE = 1.5 -- (what all of its way along walls costs against the errors it lands with: touching none is better)
Tight.OFF = 0.5 -- (what a stud's miss of the errors costs against one more that lands)
Tight.WORTH = 0.5 -- (another search's line is given back too when it is this share as steady as the best)
Tight.KEEP = 4 -- (moves given back at most)
-- the small errors a move is tried with: the whole line `line` studs off (x, z), the start `start` off, the jump `late` seconds
-- late, `steps` of 1/240 s a frame, the body `wide` studs wider on each side, the walk `slow` times as fast (live it got to a
-- truss 0.03 s behind the sim, and under it; `weigh`: counts as this many). (Live the follower kept within 0.07 studs of the
-- line, and a line with less room than that beside a pole's corner hit it every time: the steering makes up for a start that
-- is off, not for a line that is)
Tight.ERRORS = { { line = { 0.08, 0 } }, { line = { -0.08, 0 } }, { line = { 0, 0.08 } }, { line = { 0, -0.08 } }, { wide = 0.05 }, { wide = 0.1 },
	{ start = { 0.05, 0.05 } }, { start = { -0.05, -0.05 } }, { late = 0.008 }, { late = -0.008 }, { steps = 2 }, { steps = 4 }, { slow = 0.98, weigh = 2 }, { slow = 0.96, weigh = 2 } }
-- (winding between walls it is against one most of the way: the game's body is as wide as a real one there or up to a tenth thinner,
-- by how it turns, and loses more or less at a corner)
Tight.WOUND = table.clone(Tight.ERRORS)
for _, e in ipairs({ { wide = -0.02 }, { wide = -0.035 }, { wide = -0.05 }, { rub = 2 }, { rub = 2, wide = -0.03 }, { steps = 2, wide = -0.035 }, { rub = 0 }, { rub = 0, wide = -0.03 } }) do Tight.WOUND[#Tight.WOUND + 1] = e end
-- (the contacts' body (world/trajectory/contact) keeps its size at a corner: what is left is where it goes and how it leans)
Tight.WOUND_RIGID = { { line = { 0.08, 0 } }, { line = { -0.08, 0 } }, { line = { 0, 0.08 } }, { line = { 0, -0.08 } }, { start = { 0.05, 0.05 } }, { start = { -0.05, -0.05 } },
	{ late = 0.008 }, { late = -0.008 }, { steps = 2 }, { wide = 0.02 }, { wide = -0.03 }, { slow = 0.98 }, { uneven = 1 }, { uneven = 2 }, { uneven = 3 } }
-- (3.5: and each wall it brushes takes some of its way up: live moves past five walls came out up to 2 studs lower than planned, and
-- one that landed with nothing to spare stopped just under the platform 10 times of 10)
Tight.WOUND_LOW = table.clone(Tight.WOUND_RIGID)
for _, by in ipairs({ 1.2, 2.4 }) do Tight.WOUND_LOW[#Tight.WOUND_LOW + 1] = { low = by } end
-- (`uneven`: frames of the game are not all as long: a step more or less in some of them, in no order. Live at 240 FPS 2 in 5
-- frames were 2 steps; a camera that turns to and fro in a gap comes out elsewhere, and a move that landed with even frames only hit a corner
-- 21 times of 21)
Tight.UNEVEN = { "0010100101000110010101", "0100011001010010110001001", "1001010011000101001001101" }
function Tight.unevenFrames(body, k)
	local all = body.frameSteps or { body.stepsPerFrame or 1 }
	local sum, out, up = 0, {}, true
	for _, n in ipairs(all) do sum = sum + n end
	local per = math.max(1, math.floor(sum / #all + 0.5))
	for c in Tight.UNEVEN[k]:gmatch("%d") do
		local more = 0
		if c == "1" then more, up = (up or per == 1) and 1 or -1, not up end
		out[#out + 1] = per + more
	end
	return out
end
-- a truss: the strip beside its face the root has to get into, how far over its bottom, and when the camera turns to it
Tight.STRIP_IN, Tight.STRIP_OUT, Tight.UP = 0.45, 1.15, 1
Tight.UP_ROOM = 5 -- (studs over that: past a short one's face it falls down along it until it grabs)
Tight.TURN_MIN = 0.05
Tight.HANG, Tight.HANG_OFF = 0.15, 0.1 -- (seconds after the grab it hangs still, and how much further in still counts)
Tight.TURNS = { 0.12, 0.18, 0.06, 0.25, 0, -0.06 } -- (seconds before it gets there, tried in this order. The late ones: it touches the truss
-- side on first, which stops it. A grab at full speed goes 0.3 studs into the truss, its head under a block on top of it)

Tight.TURNS_LODGE, Tight.LODGE_NEAR = { 0.08, 0.04, 0.12, 0, 0.16, -0.04, 0.2 }, 1.7 -- (into a slot, world/auto/lodge: so many seconds before it is there; the misses that are worth it)
Tight.TURNS_HANG = { 0.25, 0.18, 0.33, 0.42, 0.12 } -- (to hang there (world/auto/bounce): faced before it touches it)
Tight.BARS_WIDE, Tight.BARS_FACE = 0.9, -0.2 -- (half the width of a side of bars at least)
Tight.TURNS_BARS = { 0.12, 0.08, 0.18, 0.04, 0.25 } -- (bars of plain parts take it only faced and in front of them: turned earlier it is slowed by the turn and short)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the places to get to: b itself, or a strip beside each side of the truss it is climbed by: { floor, n (out of the face), truss }
function Tight.goals(step, body)
	if step.goals then return step.goals end -- (world/auto/lodge: its own)
	local tb = step.truss or (step.to.truss and step.to) or nil
	if not tb then return { { floor = step.to } } end
	local part, ground = tb.part, body.ground or 3
	local bottom = tb.foot or tb.y - part.Size.Y
	local out = {}
	for _, f in ipairs({ { tb.u, tb.hu, tb.v, tb.hv }, { -tb.u, tb.hu, tb.v, tb.hv }, { tb.v, tb.hv, tb.u, tb.hu }, { -tb.v, tb.hv, tb.u, tb.hu } }) do
		local n = flat(f[1])
		-- (bars: not their narrow ends, and the side the way on goes from: there is no way round their corners)
		if n.Magnitude > 0.9 and not (tb.plain and (f[4] < Tight.BARS_WIDE or step.on and flat(step.on - tb.c).Unit:Dot(n) < Tight.BARS_FACE)) then
			n = n.Unit
			local mid, half = (Tight.STRIP_IN + Tight.STRIP_OUT) / 2, (Tight.STRIP_OUT - Tight.STRIP_IN) / 2
			local y = bottom + Tight.UP - ground
			local c = tb.c + n * (f[2] + mid)
			out[#out + 1] = { n = n, truss = tb, face = tb.c + n * f[2], floor = { part = part, y = y, c = Vector3.new(c.X, y, c.Z), u = n, v = flat(f[3]).Unit,
				hu = half, hv = math.max(0.1, f[4] - 0.3), normal = Vector3.yAxis, grab = { bottom + Tight.UP, math.max(tb.y - 1, bottom + Tight.UP + Tight.UP_ROOM) } } }
		end
	end
	local p = step.p
	table.sort(out, function(x, y) return flat(x.floor.c - p).Magnitude < flat(y.floor.c - p).Magnitude end)
	return out
end

-- a try's recipe: one key held along the points; at a truss then W toward its middle, up it
local function recipe(try, side, step, goal, body)
	if goal.recipe then return goal.recipe(try, side, step, goal, body) end
	local b = goal.floor
	local P = try.points
	local r = Recipes.steered(P, body, side, try.late, nil, not goal.n and Sampler.rest(b, P) or nil)
	if not r then return nil end
	if try.wound then r.wound = true for _, sg in ipairs(r.script) do sg.flick = P.at and CamPlan.GUIDED or CamPlan.WOUND end end
	local ws, v, g = math.max(body.walkSpeed or 16, 1e-3), (body.jumpSpeed or 50) * Sim.JUMP_SCALE, body.gravity or 196.2
	local rise = b.y - step.from.y
	local flight = (v + math.sqrt(math.max(0, v * v - 2 * g * rise))) / g
	r.name, r.sampled, r.fine, r.run, r.lateOf, r.sideOf = "sampled", true, true, false, try.late, side
	r.below = math.min(step.from.y, b.y) + (body.ground or 3) - 2
	r.span = try.late + flight + 0.35
	if goal.n then
		-- (past the strip on to the truss's middle, the keys held)
		local mid = Vector3.new(goal.truss.c.X, P[1].Y, goal.truss.c.Z)
		local path = table.clone(r.script[1].path)
		path[#path + 1] = mid
		for _, sg in ipairs(r.script) do sg.path = path; sg.on = true end
		r.script[#r.script + 1] = { t = try.turn, path = path, side = 0, on = true }
		-- (bars that begin higher than it stands: under them it is too low only once it has jumped)
		r.belowAir = b.y + (body.ground or 3) - 2
		r.below = math.min(step.from.y - 3, b.y) + (body.ground or 3) - 2
		if step.hang then
			r.aim = Vector3.new(mid.X, b.y, mid.Z)
			r.span = try.late + flight + 0.6
			return r
		end
		r.climb, r.aim = true, Vector3.new(mid.X, step.to.y, mid.Z)
		r.span = try.late + flight + (step.to.y - b.y) / (Sim.CLIMB_K * ws) + 0.8
	else
		r.belowAir = Air.sunk(b, body, b.y)
	end
	return r
end

-- does the body come against a truss's side before it faces it: turned less than FACED from it, its corner reaches the bars
function Tight.touched(pts, grabT, goal)
	for i = 2, #pts do
		if pts.t[i] > grabT + 1e-6 then break end
		local d = flat(pts[i] - goal.face)
		local f = pts.f and pts.f[i] and flat(pts.f[i])
		if f and f.Magnitude > 1e-6 and math.abs(d:Dot(goal.floor.v)) < goal.floor.hv + 1.2 then
			local c = math.clamp(-f.Unit:Dot(goal.n), -1, 1)
			local corner = 0.5 * math.abs(c) + math.sqrt(1 - c * c)
			local into = -(pts[i] - pts[i - 1]):Dot(goal.n) / math.max(1e-4, pts.t[i] - pts.t[i - 1])
			if c < Tight.FACED and into > Tight.INTO and d:Dot(goal.n) < corner + Tight.CLEAR then return true end
		end
	end
	return false
end

-- how far a sim's run came from getting there (0: it does)
local function missOf(step, goal, r, body, world, slice)
	if goal.miss then return goal.miss(step, goal, r, body, world, slice) end
	local land, _, info = Recipes.run(step, r, body, world, slice)
	if step.hang then
		-- (3.5, world/auto/bounce: hanging on that side is all it has to do)
		local pts = Recipes.last
		local at = info and info.climbed and pts and info.lastAt or nil
		if at and math.abs((at - goal.face):Dot(goal.n)) < 0.2 and math.abs((at - goal.face):Dot(goal.floor.v)) < goal.floor.hv + 0.4 then
			local grabT, fell = nil, false
			for i = 2, #pts do
				local up = pts[i].Y > pts[i - 1].Y
				if up and fell then grabT = pts.t[i] break end
				fell = fell or (not up and pts.t[i] > r.lateOf + 0.03)
			end
			local last = pts[#pts]
			if grabT and pts.t[#pts] >= grabT + Tight.HANG and last.Y >= goal.floor.grab[1] then
				if not r.pts then
					local d = last - goal.face
					-- (against its bars side on before it faced them: live it bounced off)
					if Tight.touched(pts, grabT, goal) then return 0.003 end
					-- (goal.lat: that spot along the side is the one the next jump goes from)
					local lat = d:Dot(Vector3.new(-goal.n.Z, 0, goal.n.X))
					if math.abs(lat) > Tight.EDGE then return 0.002 + 0.001 * math.min(1, math.abs(lat) - Tight.EDGE) end
					if goal.lat and math.abs(lat - goal.lat) > Tight.LAT then return 0.002 + 0.002 * math.min(1, math.abs(lat - goal.lat)) end
					r.goal = goal
					r.pts, r.grabT, r.hangOut = pts, grabT, d:Dot(goal.n)
					r.hangAt = { n = goal.n, lat = d:Dot(Vector3.new(-goal.n.Z, 0, goal.n.X)), y = last.Y, out = d:Dot(goal.n) }
				end
				return 0
			end
			return 0.005
		end
		land = nil
	end
	if land then
		if not r.pts then
			r.pts = land
			-- (at a truss: when it grabbed it, and how far out of its face it hangs)
			local face = goal.n and info and info.climbAt and goal.face
			local fell = false
			for i = 2, face and #land or 0 do
				local up = land[i].Y > land[i - 1].Y
				if not r.grabT then
					-- (up again after the fall)
					if up and fell then r.grabT = land.t[i] end
					fell = fell or (not up and land.t[i] > r.lateOf + 0.1)
				elseif land.t[i] > r.grabT + Tight.HANG then
					r.hang = (land[i] - face):Dot(goal.n)
					break
				end
			end
		end
		if r.hold and goal.n and r.grabT and Tight.touched(land, r.grabT, goal) then return 0.003 end
		return 0
	end
	-- (a run with an error, over before the climb: hanging there as far out as the good one, it gets up)
	if r.short and info and info.climbed and (Recipes.last[#Recipes.last] - goal.face):Dot(goal.n) >= r.hang - Tight.HANG_OFF then return 0 end
	if info and info.blocked or not Recipes.last then return Sampler.LOST end
	local b = goal.floor
	if not goal.n then return math.max(0.01, Sampler.miss(Recipes.last, b, body, nil)) end
	-- (at a truss: beside it where its bars are; grabbed but not up it is nearly there)
	if info and info.climbed and math.abs((info.lastAt - goal.face):Dot(goal.n)) < 0.3 and math.abs((info.lastAt - goal.face):Dot(b.v)) < b.hv + 0.5 then return 0.005 end
	local best = Sampler.LOST
	for _, p in ipairs(Recipes.last) do
		best = math.min(best, flat(p - Floors.nearest(b, p, 0)).Magnitude + Sampler.LOW * math.max(0, b.grab[1] - p.Y))
	end
	if best < 0.01 then
		-- (in front of it but not on it: the nearer to its bars before it is too low the better)
		local near = 2
		for _, p in ipairs(Recipes.last) do
			if p.Y > b.grab[1] - 2 then near = math.min(near, flat(p - Vector3.new(goal.truss.c.X, 0, goal.truss.c.Z)).Magnitude - 1.3) end
		end
		return 0.01 + 0.2 * math.max(0, near)
	end
	return best
end

-- does it, turned to where it looks at the start, stand in a wall beside it: live that put it 0.1 off its line, and every try hooked on
-- the same corner
function Tight.crowded(r, body, world)
	if not world.overlap or r.hold or r.mid or not r.look then return false end
	local size = (body.box or Vector3.new(2, 2, 1)) - Vector3.new(Tight.STAND, 0.5, Tight.STAND)
	local at = r.p + Vector3.new(0, (body.ground or 3) + 0.25, 0)
	return world.overlap(CFrame.lookAt(at, at + r.look), size) and true or false
end

-- how much of its way the body, as wide as it is, touches a wall; 0: none. From where it is first clear of all on: off bars it
-- starts at the one beside them; onto them (goal) out of a gap whose sides it rubs along. And the speed (studs/s, all together)
-- the walls take from it or throw it back with: what no key in the air does
function Tight.scrapes(step, r, body, world, slice, goal)
	if not world.overlap then return 0 end
	local box = body.box or Vector3.new(2, 2, 1)
	local function wide(by) return Vector3.new(box.X + 2 * by, box.Y - 0.2, box.Z + 2 * by) end
	local size, free = wide(goal and 0 or Tight.BARS_CLEAR), wide(goal and Tight.BARS_GAP or Tight.BARS_CLEAR)
	-- (into a slot, world/auto/lodge: from its first step until it turns in there: live a corner beside the start stopped it)
	local slot = r.goal and r.goal.lodge and r.script[#r.script].t
	if slot then size = wide(Tight.SLOT_CLEAR); free = size end
	local r2, clear, there, hits, n = table.clone(r), false, false, 0, 0
	local g, knocks, wasT, was = body.gravity or 196.2, 0, nil, nil
	r2.trace = function(t, pos, _, yaw, _, vel, _, floor)
		if vel and was and not floor and vel.Y < was.Y + 5 then
			local dt = t - wasT
			knocks = knocks + math.max(0, flat(vel - was).Magnitude - Force.CAP_AIR * dt * 1.1 - 0.05) + math.max(0, math.abs(was.Y - g * dt - vel.Y) - 0.1)
		end
		wasT, was = t, not floor and vel or nil
		there = there or goal ~= nil and (pos - goal.face):Dot(goal.n) < Tight.BARS_NEAR
		if there or t < (slot and 0 or r.lateOf) or slot and t >= slot - Tight.SLOT_TOUCH then return end
		n = n + 1
		if world.overlap(CFrame.lookAt(pos, pos + CamPlan.dir(yaw)), clear and size or free) then
			if clear then hits = hits + 1 end
		else clear = true end
	end
	Recipes.run(step, r2, body, world, slice)
	return clear and hits / n or 1, knocks
end

-- the share of small errors (Tight.ERRORS) it still lands with, the sims run, and how far the others miss all together (each
-- MISS_MOST at most); least: given up once it can't get there
Tight.missOf, Tight.recipe = missOf, recipe -- (world/auto/bounce; the tests)
function Tight.sunk(b, body) return Air.sunk(b, body, b.y) end -- (world/auto/lodge)

function Tight.steady(step, goal, r, body, world, slice, least)
	local ok, n, all, off, lost = 0, 0, 0, 0, 0
	-- (into a slot too: a body wider than the real one doesn't fit one as wide as it is, whatever the move)
	local rigid = Sim.rigid(body)
	local errors = r.wound and (rigid and Tight.WOUND_LOW or Tight.WOUND) or goal.lodge and rigid and Tight.WOUND_RIGID or Tight.ERRORS
	for _, e in ipairs(errors) do all = all + (e.weigh or 1) end
	for _, e in ipairs(errors) do
		local r2, body2 = table.clone(r), body
		if r.hang then r2.short, r2.span = true, r.grabT + 2 * Tight.HANG + 0.05 end
		if e.start then r2.p = r.p + Vector3.new(e.start[1], 0, e.start[2]) end
		if e.late or e.line then
			local by, path, from = e.line and Vector3.new(e.line[1], 0, e.line[2]), nil, nil
			r2.script = {}
			for i, sg in ipairs(r.script) do
				local s2 = table.clone(sg)
				if e.late and sg.tap and sg.t > 0 then s2.t = math.max(0, sg.t + e.late) end
				if by and sg.path then
					if sg.path ~= from then
						from, path = sg.path, { sg.path[1], at = sg.path.at }
						for k = 2, #from do path[k] = from[k] + by end
					end
					s2.path = path
				end
				r2.script[i] = s2
			end
		end
		if e.steps or e.wide or e.slow or e.rub or e.uneven or e.low then
			body2 = table.clone(body)
			if e.uneven then body2.frameSteps = Tight.unevenFrames(body, e.uneven) end
			if e.steps then body2.frameSteps, body2.stepsPerFrame = nil, e.steps end
			if e.rub then body2.turnRub = Sim.TURN_RUB * e.rub end
			if e.low then body2.jumpSpeed = (body.jumpSpeed or 50) - e.low end
			if e.slow then body2.walkSpeed = (body.walkSpeed or 16) * e.slow end
			if e.wide then
				local box = body.box or Vector3.new(2, 2, 1)
				body2.box = Vector3.new(box.X + 2 * e.wide, box.Y, box.Z + 2 * e.wide)
			end
		end
		n = n + 1
		local miss = missOf(step, goal, r2, body2, world, slice)
		if miss == 0 then ok = ok + (e.weigh or 1) else lost, off = lost + (e.weigh or 1), off + math.min(Tight.MISS_MOST, miss) end
		if Tight.failed then Tight.failed[n] = string.format("%.2f", miss) end
		if (all - lost) / all < (least or 0) - 1e-6 then break end
	end
	return ok / all, n, off
end

-- the ways through gaps hardly wider than the body that none of `ways` goes through (nil: none)
function Tight.slits(a, b, body, world, ways)
	local cell, radii = Air.CELL, Air.RADII
	Air.CELL, Air.RADII = Tight.SLIT_CELL, Tight.SLIT_RADII
	local ok, found = pcall(Air.ways, a, b, body, world, nil, Sampler.WAYS * 2)
	Air.CELL, Air.RADII = cell, radii
	if not ok then error(found, 0) end
	-- (studs from p to the line of a way)
	local function off(p, way)
		local best = math.huge
		for k = 2, #way.points do
			local q, d = flat(way.points[k - 1]), flat(way.points[k] - way.points[k - 1])
			local t = d.Magnitude > 1e-6 and math.clamp((flat(p) - q):Dot(d) / d:Dot(d), 0, 1) or 0
			best = math.min(best, (flat(p) - q - d * t).Magnitude)
		end
		return best
	end
	local out = {}
	for _, w in ipairs(found or {}) do
		local new = true
		for _, o in ipairs(ways) do
			local most = 0
			for k = 1, #w.points do
				most = math.max(most, off(w.points[k], o), k > 1 and off((w.points[k] + w.points[k - 1]) / 2, o) or 0)
			end
			if most < Tight.SLIT_OFF then new = false break end
		end
		if new then out[#out + 1] = w end
	end
	return out[1] and out or nil
end

-- a line of world/auto/weave as the camera steers it: it looks ahead and turns a little late, so it cuts the line's corners
-- (a tenth of a stud too much between two walls). Flown again and again, each point put off to the other side by a share of what
-- it was off there: of 102 lines of six jumps 17 landed as they were and 65 like this. Flown with a thin body, which no wall
-- throws off. seen(points) gets each of them
function Tight.learn(w, side, step, goal, fly, body, seen)
	local pts = w.pts
	local Q = table.clone(pts)
	Q.at = w.at
	for _ = 1, Tight.LEARN do
		local r = recipe({ points = Q, late = w.late, turn = w.late + Tight.TURN_MIN, wound = true }, side, step, goal, body)
		if not r then return end
		local at, was = {}, Flyer.trace
		Flyer.trace = function(x, _, z, _, _, _, _, t) at[#at + 1] = { x, z, t } end
		local ok, err = pcall(fly, r, 0, 0, -Tight.LEARN_THIN)
		Flyer.trace = was
		if not ok then error(err, 0) end
		seen(Q)
		local N, j = { Q[1], at = w.at }, 1
		for k = 2, #pts do
			local t = w.late + (k - 2) * Weave.TURN_TIME
			while at[j + 1] and at[j][3] < t do j = j + 1 end
			N[k] = Q[k]
			local d = pts[math.min(k + 1, #pts)] - pts[k - 1]
			if at[j] and d.Magnitude > 0.01 then
				d = d.Unit
				-- (across the way only: along it, it is early or late, and no turning changes that)
				local off = Vector3.new(at[j][1] - pts[k].X, 0, at[j][2] - pts[k].Z)
				off = off - d * off:Dot(d)
				if off.Magnitude > Tight.LEARN_MOST then off = off.Unit * Tight.LEARN_MOST end
				N[k] = Q[k] - off * Tight.LEARN_BY
			end
		end
		Q = N
	end
end

-- the moves from step.from onto step.to (over step.truss), steadiest first (nil: none), and the sims run.
-- opts.time: seconds of planning; opts.sides: the keys tried; opts.lines: as below, a second look with the lines of the first
function Tight.search(step, body, world, slice, opts)
	opts = opts or {}
	local time = opts.time or Tight.TIME
	local rng = Random.new(opts.seed or 11)
	local spent0, t0 = slice and slice.spent or 0, os.clock()
	local function spent()
		if slice and slice.spent then return slice.spent - spent0 end
		return os.clock() - t0
	end
	local function rest() if slice and os.clock() > slice.sliceEnd then coroutine.yield() end end
	local a, sims, found = step.from, 0, {}
	-- (the sim's body is a little thinner than the real one against walls. Between walls it slips past an edge the real body hits:
	-- live 8 studs/s of its speed gone at the first one, half a stud off its line at the next, thrown back by the third)
	local full = table.clone(body)
	-- (as a rigid body it has its own size in the sim)
	local exact = Sim.rigid(body)
	if not exact then full.box = (body.box or Vector3.new(2, 2, 1)) + Vector3.new(Flyer.SHRINK, 0, Flyer.SHRINK) end
	-- the ways through the air to each goal, with each key
	-- (room: there are lines the real body fits on. That it didn't come near then says little: worth the longer look too. Live a
	-- jump that is found in most searches ended the run after one that didn't)
	local lanes, wound, room = {}, false, false
	-- (3.5: onto a platform, with the sim's contacts: there a flight knows whether it lands. Not into a slot, out of one or
	-- onto a truss's side: what counts there comes after it, and only the sim says)
	local goals, plat, wounds = Tight.goals(step, body), exact and not opts.lines, {}
	for _, goal in ipairs(goals) do plat = plat and not (goal.n or goal.lodge or goal.recipe or goal.miss) end
	for g, goal in ipairs(goals) do
		local was = Air.LATES
		Air.LATES = Tight.LATES
		local ok, ways, _, grid = pcall(Air.ways, a, goal.floor, body, world, nil, Sampler.WAYS)
		local ok2, slits = true, nil
		if ok and grid then ok2, slits = pcall(Tight.slits, a, goal.floor, body, world, ways or {}) end
		Air.LATES = was
		if not ok then error(ways, 0) end
		if not ok2 then error(slits, 0) end
		rest()
		if grid then
			local field = Air.field(grid, slice, plat)
			local fly = Flyer.new(grid, body, field, step.harms)
			local close = exact and Flyer.new(grid, body, field, step.harms, true) or nil
			-- (frames of other lengths, for `shaky`)
			local odd = nil
			if plat and close then
				odd = {}
				for k = 0, #Tight.UNEVEN do
					local body2 = table.clone(body)
					body2.frameSteps, body2.stepsPerFrame = k > 0 and Tight.unevenFrames(body, k) or nil, k > 0 and body.stepsPerFrame or 2
					odd[k] = Flyer.new(grid, body2, field, step.harms, true)
				end
			end
			-- (several searches of each on their own: one alone settles on the first line that lands)
			for _, set in ipairs({ ways or false, slits or false }) do
				for _ = 1, set and (slits and Tight.SLIT_LANES or Tight.LANES) or 0 do
					for _, side in ipairs(opts.sides or { 1, -1 }) do lanes[#lanes + 1] = { goal = goal, ways = set, body = not goal.n and full or nil, fly = fly, close = close, side = side, pool = {}, n = 0, better = 0 } end
				end
			end
			-- (a way that winds between walls: its lines, each on its own)
			local map, way = nil, nil
			local lines = opts.lines and opts.lines[g]
			-- (a truss: to its nearest side they reach)
			if not opts.lines and not (goal.n and (goal.truss.plain or step.hang or wound)) then map, way = Weave.map(a, goal.floor, body, world) end
			local from = step.mid and step.mid.pos
			-- (into a slot, world/auto/lodge: loose, a wall has to put it out there: guided lines may not be, and hardly one got in)
			lines = map and Weave.lines(map, body, way, slice, time * Tight.WEAVE, from, goal.lodge ~= nil) or lines
			-- (none as wide as the real body: the loose ones that are)
			local fits = false
			for _, w in ipairs(lines or {}) do fits = fits or w.clear >= Tight.FITS end
			if map and not fits and not goal.n and not goal.lodge then
				local loose = Weave.lines(map, body, way, slice, time * Tight.LOOSE, from, true)
				if loose and (not lines or loose[1].clear >= Tight.FITS) then lines = loose end
			end
			wounds[g] = lines
			for _, w in ipairs(lines or {}) do room = room or not goal.n and w.clear >= Tight.FITS end
			-- (flown with the sim's contacts from the first: without them half of the flights that land there looked like misses)
			for _, w in ipairs(lines or {}) do
				wound = true
				for _, side in ipairs(opts.sides or { 1, -1 }) do
					lanes[#lanes + 1] = { goal = goal, ways = { w }, late = w.late, body = full, fly = plat and close or fly, sure = plat and close ~= nil, close = close, odd = odd, side = side, pool = {}, n = 0, better = 0 }
				end
			end
		end
	end
	if #lanes == 0 then return nil, 0 end
	-- (a truss has up to four sides, and looking for lines to each took all of the flights' time)
	local flown = math.max(time * Tight.FLY, spent() + time * Tight.FLY_LEAST)
	-- a new try: near one of the ways, or a change of one of `list`
	-- (points: these as they are, with the time of the lane's jump)
	local function change(lane, list, wide, points)
		local P, late, turn
		local b = lane.goal.floor
		if points then
			-- (the camera onto a truss only as the line gets there: before that it goes through the gaps side on)
			P, late = table.clone(points), lane.late
			turn = late + (points.at and lane.goal.n and (#points - 2) * Weave.TURN_TIME - Tight.TURNS[1] or 0)
		elseif #list < Tight.POOL * 0.8 and wide or #list == 0 then
			local w = lane.ways[rng:NextInteger(1, #lane.ways)]
			-- (a wound line: hardly changed)
			local s = lane.late and Tight.WEAVE_SPREAD or Tight.SPREAD
			P, late = { at = w.at }, lane.late and lane.late + rng:NextNumber(-1, 1) * Tight.LATE_STEP or rng:NextNumber(0.05, 0.22)
			for i, q in ipairs(w.points) do P[i] = q + Vector3.new(rng:NextNumber(-s, s), 0, rng:NextNumber(-s, s)) end
			turn = late + (w.at and lane.goal.n and (#w.points - 2) * Weave.TURN_TIME - rng:NextNumber(0, 0.15) or rng:NextNumber(0.2, 0.6))
		else
			local src = list[rng:NextInteger(1, math.min(#list, Tight.FROM))]
			P, late, turn = { at = src.points.at }, src.late + rng:NextNumber(-1, 1) * Tight.LATE_STEP, src.turn + rng:NextNumber(-0.05, 0.05)
			local j = Tight.JITTER * rng:NextNumber() ^ 2
			local x, y = nil, nil
			if plat and lane.late and #lane.pool >= 6 and rng:NextNumber() < Tight.MIX then
				x, y = lane.pool[rng:NextInteger(1, #lane.pool)], lane.pool[rng:NextInteger(1, #lane.pool)]
				if x == y or #x.points ~= #src.points or #y.points ~= #src.points then x = nil end
			end
			-- (every other one only at one point: between two walls the rest of a line that nearly makes it is right)
			local one = not wide and rng:NextNumber() < Tight.ONE and rng:NextInteger(1, #src.points) or nil
			if x then
				local by = rng:NextNumber(0.3, 1)
				late = src.late + by * (x.late - y.late) + rng:NextNumber(-0.25, 0.25) * Tight.LATE_STEP
				for i, q in ipairs(src.points) do P[i] = q + (x.points[i] - y.points[i]) * by + Vector3.new(rng:NextNumber(-0.02, 0.02), 0, rng:NextNumber(-0.02, 0.02)) end
			elseif P.at then
				-- (a line with its own ways to walk: bent a little round one of its places, not each of them by itself)
				local mid, far = rng:NextInteger(1, #src.points), rng:NextNumber(1, Tight.BEND)
				local by = Vector3.new(rng:NextNumber(-j, j), 0, rng:NextNumber(-j, j))
				for i, q in ipairs(src.points) do P[i] = q + by * math.max(0, 1 - math.abs(i - mid) / far) end
			else for i, q in ipairs(src.points) do P[i] = (one or i) == i and q + Vector3.new(rng:NextNumber(-j, j), 0, rng:NextNumber(-j, j)) or q end end
			if not P.at and #P < Tight.CORNERS and rng:NextNumber() < 0.05 then
				local k = rng:NextInteger(1, #P - 1)
				table.insert(P, k + 1, (P[k] + P[k + 1]) / 2)
			end
		end
		P[1] = Floors.nearest(a, P[1], -Sampler.OVERHANG)
		for i = 2, #P - 1 do P[i] = Vector3.new(P[i].X, P[1].Y, P[i].Z) end
		P[#P] = Floors.nearest(b, P[#P], lane.goal.n and 0 or Tight.IN)
		late = math.clamp(late, Tight.LATE_MIN, Tight.LATE_MAX)
		local try = { points = P, late = late, wound = lane.late ~= nil, turn = math.max(turn, late + Tight.TURN_MIN) }
		try.r = recipe(try, lane.side, step, lane.goal, body)
		return try.r and try or nil
	end
	local function keep(list, try)
		local at = #list + 1
		while at > 1 and list[at - 1].rank > try.rank do at = at - 1 end
		if at <= Tight.POOL then
			table.insert(list, at, try)
			list[Tight.POOL + 1] = nil
		end
	end
	-- a landing flight's room: how far it misses with the line or the body's width a little off, all together (0: it doesn't)
	local function plain(lane) return lane.goal.truss and lane.goal.truss.plain end
	local function widen(lane) return lane.sure and 0 or lane.body and Flyer.SHRINK / 2 or plain(lane) and 0.04 or 0 end
	-- (3.5: a line's landing flight: the errors of Tight.steady, flown: a tenth of what its sims take)
	-- (the ones that fail most come first, so a poor flight is done with soon: each that does goes one place up)
	local order = table.clone(Tight.WOUND_LOW)
	local function shaky(lane, try)
		local sum = 0
		-- (no better than any that is kept: the rest needn't be flown)
		local most = lane.pool[Tight.POOL] and lane.pool[Tight.POOL].rank or math.huge
		for k = 1, #order do
			local e = order[k]
			if sum > most then break end
			local r, f = try.r, lane.fly
			if e.late then
				r = recipe({ points = try.points, late = try.late + e.late, wound = true, turn = try.turn }, lane.side, step, lane.goal, body)
			end
			if e.uneven or e.steps then f = lane.odd[e.uneven or 0] end
			if r and not e.slow then
				local ok, miss = f(r, e.start and e.start[1], e.start and e.start[2], e.wide or 0, e.line and e.line[1], e.line and e.line[2], nil, e.low)
				if not ok then
					sum = sum + 1 + 0.1 * math.min(Tight.MISS_MOST, miss)
					if k > 1 then order[k - 1], order[k] = e, order[k - 1] end
				end
			end
		end
		return sum
	end
	local function rank(lane, try, ok, miss, hurt, rubs)
		local by = widen(lane)
		if hurt then return 200 end
		if not ok then return 100 + (miss or Sampler.LOST) end
		if plat and lane.late then return shaky(lane, try) + Tight.RUBS * Tight.RUBS_RIGID * (rubs or 0) end
		local sum = lane.late and Tight.RUBS * (lane.sure and Tight.RUBS_RIGID or 1) * (rubs or 0) or 0
		for _, e in ipairs(Tight.ROOM) do
			local ok2, m2, hurt2 = lane.fly(try.r, 0, 0, by + (by > 0 and e[1] / 2 or e[1]), e[2], e[3])
			if not ok2 or hurt2 then sum = sum + math.min(3, hurt2 and 3 or 0.2 + (m2 or 3)) end
		end
		return sum
	end
	local function fly(lane, list, wide, points)
		local try = change(lane, list, wide, points)
		if not try then return nil end
		local worst = plat and lane.late and lane.pool[Tight.FROM]
		local ok, miss, hurt, rubs = lane.fly(try.r, 0, 0, widen(lane), 0, 0, worst and math.max(Tight.GIVE_UP_LEAST, worst.rank - 100) + Tight.GIVE_UP or nil)
		try.rank = rank(lane, try, ok, miss, hurt, rubs)
		if try.rank < 100 and Tight.crowded(try.r, body, world) then try.rank = 50 + try.rank / 2 end
		return try
	end
	-- (the wound lines first, as the camera can steer them)
	for _, lane in ipairs(lanes) do
		if lane.late and spent() < flown then
			local w = lane.ways[1]
			local function flown1(points)
				local try = fly(lane, nil, nil, points)
				lane.n = lane.n + 1
				if try then keep(lane.pool, try) end
			end
			w.pts.at = w.at
			if w.at then flown1(w.pts) else Tight.learn(w, lane.side, step, lane.goal, lane.fly, body, flown1) end
			if lane.pool[1] then lane.ways = { { points = lane.pool[1].points, at = lane.pool[1].points.at } } end
			rest()
		end
	end
	-- the quick flights, the lanes by turns, the hopeless ones less and less often
	local i, betterAt = 0, 0
	while spent() < flown do
		i = i + 1
		local lane, open = nil, 0
		-- (a lane's time is up when it lands and finds no more room, or never got near)
		for _, l in ipairs(lanes) do
			local top = l.pool[1] and l.pool[1].rank or math.huge
			if top > 0 and l.n < (plat and wound and not l.late and top > 100 + Tight.CLOSE and Tight.PLAIN or Tight.FLIGHTS) and (l.n - l.better < Tight.FLY_STALL or (top > 100 and top < 100 + Tight.CLOSE)) then
				open = open + 1
				if not lane or l.n < lane.n then lane = l end
			end
		end
		if not lane then break end
		for _ = 1, 25 do
			local best = lane.pool[1] and lane.pool[1].rank or math.huge
			local try = fly(lane, lane.pool, true)
			lane.n = lane.n + 1
			if try then
				keep(lane.pool, try)
				if try.rank < best - 0.02 then lane.better = lane.n end
			end
			rest()
		end
	end
	-- the sims: the ones with the most room first, then changes of the best
	local live = {}
	local function sim(lane, try)
		sims = sims + 1
		try.miss = missOf(step, lane.goal, try.r, lane.body or body, world, slice)
		if try.miss == 0 and Tight.crowded(try.r, body, world) then try.miss = 0.02 end
		try.lane = lane
		if lane.goal.n and try.miss > 0 and try.miss <= Sampler.LOW * (Tight.UP + 0.3) then
			-- (beside the truss, but not onto it: the camera has to be on it as the body gets there)
			local at = nil
			for k = 2, #Recipes.last do
				local p = Recipes.last[k]
				if Floors.inside(lane.goal.floor, p, 0) and p.Y >= lane.goal.floor.grab[1] - Tight.UP - 0.3 then at = Recipes.last.t[k] break end
			end
			for _, before in ipairs(at and (lane.goal.truss.plain and Tight.TURNS_BARS or step.hang and Tight.TURNS_HANG or Tight.TURNS) or {}) do
				try.turn = math.max(try.late + Tight.TURN_MIN, at - before)
				try.r = recipe(try, lane.side, step, lane.goal, body)
				sims = sims + 1
				try.miss = missOf(step, lane.goal, try.r, lane.body or body, world, slice)
				if try.miss == 0 then break end
			end
		end
		-- (a truss's: not one that only the sim's thinner body gets through to it. Live ten tries of one hooked on the same corner)
		if try.miss == 0 and lane.goal.n and not lane.body and not plain(lane) then
			sims = sims + 1
			if missOf(step, lane.goal, table.clone(try.r), full, world, slice) > 0 then try.miss = 0.01 end
		end
		-- (one that lands in the sim before all that don't)
		if try.miss == 0 and plain(lane) then
			local s = Tight.scrapes(step, try.r, lane.body or body, world, slice, lane.goal)
			if s > 0 then try.miss = 0.05 + s end
		end
		if lane.goal.lodge and try.miss > 0 and try.miss <= Tight.LODGE_NEAR and try.r.thereT then
			-- (through the slot without a stop: the turn a little earlier or later)
			local at = try.r.thereT
			for _, before in ipairs(Tight.TURNS_LODGE) do
				try.turn = math.max(try.late + Tight.TURN_MIN, at - before)
				try.r = recipe(try, lane.side, step, lane.goal, body)
				sims = sims + 1
				try.miss = missOf(step, lane.goal, try.r, lane.body or body, world, slice)
				if try.miss == 0 then break end
			end
		end
		if try.miss > 0 then
			try.rank = 100 + try.miss
			-- (among the flights too it goes where that puts it, or it stands in the way of all the better ones)
			local at = table.find(lane.pool, try)
			if at then
				table.remove(lane.pool, at)
				keep(lane.pool, try)
			end
		end
		keep(lane.best, try)
		if try.miss > 0 then return end
		local n, off
		try.steady, n, off = Tight.steady(step, lane.goal, try.r, lane.body or body, world, slice, found[Tight.KEEP] and found[Tight.KEEP].steady - 0.1 or 0)
		sims = sims + n
		-- (the steadiest first; as steady: the one whose errors miss by less)
		try.good = try.steady - Tight.OFF * off / math.max(1, n)
		-- (a wall it brushes takes height from it, more than the sim says)
		if not lane.goal.n or lane.late then
			sims = sims + 1
			local share, knocks = Tight.scrapes(step, try.r, lane.body or body, world, slice)
			local less = exact and Tight.SCRAPE_RIGID or 1
			try.good = try.good - (Tight.SCRAPE * share + Tight.KNOCK * (knocks or 0)) * less
		end
		if not found[1] or try.good > found[1].good + 0.01 then betterAt = spent() end
		local at = #found + 1
		while at > 1 and found[at - 1].good < try.good do at = at - 1 end
		table.insert(found, at, try)
		if #found > Tight.POOL then found[#found] = nil end
	end
	for _, lane in ipairs(lanes) do
		if lane.pool[1] and lane.pool[1].rank <= 100 + (exact and Tight.ROUGH or Tight.CLOSE) then live[#live + 1] = lane; lane.best = {} end
	end
	Tight.last = { lanes = lanes, live = live, flown = spent() }
	-- (3.5: no flight that knows the walls comes near, or none lands: the rest of the time as for a slot, flights without them first. Where the
	-- walls put the body out and it gets there all the same (When Day Unbreak's jump 5) those find the line to start from)
	-- (its flights soon get stuck where the first ones came to: from other places again and again. Live one look took 3 of its 67 s
	-- and that was all of the search)
	local function otherway()
		local list, off = nil, room and Tight.ROUGH or nil
		for k = 0, plat and wound and Tight.LOOKS - 1 or -1 do
			if list or time - spent() <= time * Tight.AGAIN_LEAST then break end
			local n, near
			list, n, near = Tight.search(step, body, world, slice, { time = time - spent(), seed = (opts.seed or 11) + 1000 * k, sides = opts.sides, lines = wounds })
			sims, off = sims + n, near and math.min(near, off or near) or off
		end
		return list, sims, off
	end
	if #live == 0 then return otherway() end
	-- (the best of those again as the contacts have it, and changes of them: a sim takes as long as 25 such flights)
	if exact then
		for _, lane in ipairs(live) do
			local pool = lane.pool
			local again = not lane.sure
			lane.fly, lane.sure, lane.pool, lane.n = lane.close, true, again and {} or pool, 0
			for k = 1, again and math.min(#pool, Tight.AGAIN) or 0 do
				local try = pool[k]
				try.rank = rank(lane, try, lane.fly(try.r, 0, 0, 0))
				keep(lane.pool, try)
				rest()
			end
		end
		local close = spent() + time * Tight.FLY_CLOSE
		while spent() < close do
			local lane = nil
			for _, l in ipairs(live) do if l.pool[1].rank > 0 and (not lane or l.n < lane.n) then lane = l end end
			if not lane then break end
			for _ = 1, 5 do
				local try = fly(lane, lane.pool, false)
				lane.n = lane.n + 1
				if try then keep(lane.pool, try) end
				rest()
			end
		end
		table.sort(live, function(x, y) return x.pool[1].rank < y.pool[1].rank end)
		for k = #live, Tight.LAST + 1, -1 do if live[k].pool[1].rank > 100 + Tight.CLOSE then live[k] = nil end end
	end
	betterAt = spent()
	-- (winding between walls: only flights that land get a sim: it takes as long as 15 of them, and hardly ever landed one that hadn't)
	local lands = plat and wound
	-- (nearest first; until one lands the worse half goes again and again: with tens of lanes each got a handful of tries)
	local function nearest()
		local function top(l) return math.min(l.best[1] and l.best[1].rank or 999, lands and l.pool[1] and l.pool[1].rank or 999) end
		table.sort(live, function(x, y) return top(x) < top(y) end)
		for k = #live, math.max(Tight.LAST, math.ceil(#live / 2)) + 1, -1 do live[k] = nil end
	end
	for k = 1, lands and 1 or Tight.FIRST do
		for _, lane in ipairs(live) do
			local first = lands and lane.pool[1] and lane.pool[1].rank < 100 and #found < Tight.START
			if first then lane.seen = lane.pool[1].rank end
			if lane.pool[k] and (first or not lands) and not (found[1] and found[1].good >= Tight.SURE) then sim(lane, lane.pool[k]) end
			rest()
		end
		if #found == 0 and not lands then nearest() end
	end
	i = 0
	while spent() < time and not (found[1] and found[1].good >= Tight.SURE) and (#found > 0 or spent() < time * Tight.SIM)
		and not (#found > 0 and found[1].steady >= Tight.FAIR and spent() - betterAt > Tight.STALL * math.min(2, time / Tight.TIME)) do
		if lands and #found == 0 and spent() > time * Tight.VAIN then
			local best = math.huge
			for _, l in ipairs(live) do best = math.min(best, l.pool[1] and l.pool[1].rank or math.huge) end
			if best >= 100 then return otherway() end
		end
		if #found == 0 and i >= #live * (lands and Tight.CLIMBS or Tight.ROUNDS) then
			nearest()
			i = 0
		end
		i = i + 1
		local lane, list = live[(i - 1) % #live + 1], nil
		if #found > 0 then
			-- (it lands: changes of the steadiest, of the best few lanes by turns)
			local tops, seen = {}, {}
			for _, try in ipairs(found) do
				if not seen[try.lane] and #tops < Tight.KEEP then seen[try.lane] = true; tops[#tops + 1] = try end
			end
			local src = tops[(i - 1) % #tops + 1]
			lane, list = src.lane, { src }
		end
		-- (the quick flights get better among themselves all along; a sim is only for one that beats what they have seen of its lane)
		local polish = lands and list and lane.pool[1] and lane.pool[1].rank < 100
		local climb = lands and not list
		local try = fly(lane, polish and lane.pool or list or climb and lane.pool or lane.best, false)
		if lands and try then keep(lane.pool, try) end
		-- (only with as much room as the ones there are, or nearly)
		if polish then
			if try and try.rank < math.min(100, (lane.seen or math.huge) - Tight.POLISH) then
				lane.seen = try.rank
				sim(lane, try)
			end
		elseif try and try.rank < (list and list[1].rank + 0.5 or 100 + (lands and 0 or Tight.CLOSE)) then sim(lane, try) end
		rest()
	end
	if #found == 0 then
		-- (how far off the nearest was: worth a longer look?)
		local near = room and Tight.ROUGH or Sampler.LOST
		for _, l in ipairs(live) do if l.best[1] then near = math.min(near, l.best[1].rank - 100) end end
		return nil, sims, near
	end
	-- (the best of each search first: tries that miss in the game are followed by another line, not the same again)
	local out, more, seen = {}, {}, {}
	for _, try in ipairs(found) do
		local list = seen[try.lane] and more or out
		seen[try.lane] = true
		local r = try.r
		r.steady, r.clear, r.points = try.steady, false, try.points
		if try.steady >= found[1].steady * Tight.WORTH or list == more then list[#list + 1] = r end
	end
	for _, r in ipairs(more) do if #out < Tight.KEEP then out[#out + 1] = r end end
	for k = #out, Tight.KEEP + 1, -1 do out[k] = nil end
	return out, sims
end

return Tight
