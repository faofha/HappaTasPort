-- ================================================================================================
--  AUTO COMPLETE: OFF A TRUSS  (TASpectrum world, 3.5): a truss with a block over its top is no way up, but a place to jump
--  from. The body hangs on one of its sides, climbs to a height, turns the camera up to 40 degrees and jumps: it goes out of
--  its back at 33 to 44 studs/s (climbing down first: further out, less up; measured live), then one key held and the camera
--  steering, as a tight move (world/auto/tight), takes it between the parts onto another truss or a platform. Or it lets go
--  by turning further and goes round the truss's corner onto the next side. A chain of those is one move of the route: from
--  a platform a over the truss to b; its recipe is the first leg's, r.legs the ones after it, each from a hang (leg.hold)
-- ================================================================================================
local Air = import("world/auto/airpath")
local CamPlan = import("world/auto/camplan")
local Floors = import("world/auto/floors")
local Flyer = import("world/auto/flyer")
local Recipes = import("world/auto/recipes")
local Sampler = import("world/auto/sampler")
local Sim = import("world/trajectory/sim")
local Tight = import("world/auto/tight")

local Bounce = {}
Bounce.TIME = 12 -- (seconds of planning a leg gets)
Bounce.FLY = 0.5 -- (the share of it for quick flights)
Bounce.PRE = 0.1 -- (seconds it climbs up or down before the jump)
Bounce.TURN_MOST = 38 -- (degrees it is turned at the jump at most: it lets go at 43)
Bounce.TURN_EDGE, Bounce.BESIDE = 50, 0.4 -- (and with the edge this near beside it, turned toward the middle: live it held on at 55)
Bounce.OUT = 0.31 -- (studs out of the face it hangs)
Bounce.HEAD = 2.3 -- (studs under a block over it the root stays)
Bounce.FLICK = { 0.02, math.rad(1500) } -- (after a jump the camera gets side on in about a tenth of a second)
Bounce.POOL, Bounce.FROM, Bounce.CLOSE = 24, 4, 1.5
Bounce.FLIGHTS = { 400, 800, 1600, 3200, 6400 } -- (quick flights a lane gets a round; the better half goes on)
Bounce.CELL = 0.25
Bounce.NEAR, Bounce.TURNS = 1, { 0.25, 0.32, 0.18, 0.4, 0.12 } -- (studs off a truss a run may be for other turns to it; seconds before it gets there)
Bounce.OFF, Bounce.OFF_TIME = 36, 0.4 -- (degrees it turns away once on the bars, and for how long: its corner pushes it out from them,
-- and out there its head gets past the edge of a block on the truss)
Bounce.ROOM = 2.2 -- (studs of air over the head a jump needs)
Bounce.GAP_LEAST, Bounce.GAP_MOST, Bounce.GAP_FAR = 1.1, 4, 5 -- (studs between two parts it may go through, and of those from the straight way)
Bounce.SURE, Bounce.FAIR, Bounce.STALL = 0.85, 0.5, 4
Bounce.WANT, Bounce.MORE = 0.65, 2 -- (less steady than this: up to so many times the time)
Bounce.KEEP = 3
Bounce.STILL = 0.0125 -- (seconds after the press the camera stays: `recipe`)
Bounce.CLEAR_STEP, Bounce.OUT_FREE = 0.32, 0.7 -- (studs along its look it moves in those two steps; how far out it hangs after
-- a corner, as a rule: live 0.7 - 0.87)
Bounce.OUT_MOST, Bounce.SEE, Bounce.SEE_EDGE = 0.9, 0.99, 0.15 -- (studs out a hang can be: pushed out by a wall or the grab's turn it stays there; the reach along the look, and studs it keeps off the edge: `holds`)
Bounce.PAST = 0.5 -- (studs past the edge of a side it can hang, turned toward the bars: live 0.19)
Bounce.WIDE = 0.65 -- (studs from the middle of a side it hangs at when the spot is picked: opts.free)
Bounce.SINK, Bounce.LOW = 1.7, 3 -- (studs per second of a flight it can be lower than planned, live; and the errors a grab that near a truss's foot counts as)
Bounce.LEGS = 3 -- (from the first hang on: two corners and the last jump)
Bounce.SAME = 0.1 -- (studs along the side a leg made for another hang still works)
Bounce.REACH = 16 -- (studs to a goal at most)
Bounce.ERRORS = { { line = { 0.08, 0 } }, { line = { -0.08, 0 } }, { line = { 0, 0.08 } }, { line = { 0, -0.08 } }, { wide = 0.05 }, { y = 0.12 }, { y = -0.12 },
	{ lat = 0.08 }, { lat = -0.08 }, { a = 2 }, { a = -2 }, { late = 0.008 }, { steps = 4 } }

-- a ladder of plain bars with a block over it (Floors.bars): no jump goes off its side. Turned away far enough Roblox lets go,
-- Running stands the body up on the bar under it in a few steps, and it jumps off that, one key held (recorded by a player: let
-- go at 42 degrees, up 2 studs in 0.1 s, Space then)
Bounce.BARS_OVER, Bounce.BARS_OUT, Bounce.BARS_TURN = 1.2, 0.5, 20 -- (studs over the last bar's top it still hangs; how far out; degrees turned at most)
Bounce.BARS_SWING = 110 -- (degrees the camera turns for it at most: the other key needs less)
Bounce.BARS_FREE = 50 -- (degrees off the bars it turns at least: at 40 it lets go some frames sooner or later, live 0.3 studs behind and short)
Bounce.FLIES, Bounce.PROBE = 99, 5 -- (a quick flight ranked under that gets there; seconds a look at how well any does takes, half of it flying)
Bounce.BARS_SEEDS = 4 -- (looks for a way onto bars, each from other tries: about every second one finds one)
Bounce.BARS_FAR = 4 -- (studs further than its walk through the air takes it a platform can be: from the middle of the bars to its edge)
Bounce.BARS_GRAZE = 0.5 -- (what a way that only just clears the walls counts: live 0.03 studs beside its plan it clipped a corner)
-- (the spots along the bars it looks for a way off from before the one it hangs at: near an end the body swings clear of what is
-- beside them. It gets there as a player does: up until it stands on the last bar, along that, and it catches them again
-- (Drive:alongBars; live 12 of 12, within 0.16 studs)
Bounce.BARS_LATS, Bounce.BARS_ON = { -0.5, 0.5 }, 2.8 -- (and how high over the last bar's top the root is on the way)
Bounce.BARS_FIRST, Bounce.BARS_PAST = 0.75, { 1.5, 4.5 } -- (how many of its ways go out past what is beside the bars first, and so many studs)
Bounce.BARS_KEY = { 0.03, 0.1 } -- (seconds from the turn to the key that walks off)
Bounce.BARS_TAP = { 0.08, 0.145 } -- (seconds from the turn to Space: later it is off the bar for too long to jump, live from 0.15 on)
Bounce.BARS_UP = 6 -- (studs over the last bar's top a platform it jumps to can be)
Bounce.BARS_UNDER = 0.84 -- (the bar it stands up on is this far under its root at least)
Bounce.BARS_RISE, Bounce.BARS_AT, Bounce.BARS_TOP, Bounce.BARS_LIFT = 25, 0.03, 1.3, 0.45 -- (for the quick flights, fitted to sims: how fast it
-- stands up, from when, how far over its rest it swings; studs more its jump goes up)
Bounce.BARS_GO = { 16, 27, 0.28 } -- (and how far it is by Space: so many studs a second of its time, less so many a second of the key's, less so many)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function turned(v, a)
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c + v.Z * s, 0, -v.X * s + v.Z * c)
end

-- the bar under a root at height y that it is stood up on (its top's height)
local function barUnder(t, y)
	for k = #t.rungs - 1, 1, -1 do
		if t.rungs[k].y <= y - Bounce.BARS_UNDER then return t.rungs[k].y end
	end
	return nil
end

-- a hang: { truss (its floor), n (out of the face), face (a point of the face, y 0), u (along it), lat (studs along it from
-- its middle), out (how far out of it), lo, hi (the heights its root can be at) }
function Bounce.hang(t, n, lat, body, world, out)
	local part = t.part
	local half = math.abs(flat(t.u):Dot(n)) > 0.7 and t.hu or t.hv
	local wide = half == t.hu and t.hv or t.hu
	local u = Vector3.new(-n.Z, 0, n.X)
	local at = flat(t.c) + n * half
	lat = math.clamp(lat or 0, -wide - Bounce.PAST, wide + Bounce.PAST)
	local lo, hi = (t.foot or t.y - part.Size.Y) + Tight.UP, t.y + (t.plain and Bounce.BARS_OVER or -1)
	if t.plain then
		out = math.clamp(out or Bounce.BARS_OUT, Bounce.BARS_OUT, Bounce.OUT_MOST)
		return { truss = t, n = n, face = at, u = u, lat = lat, wide = wide, out = out, lo = t.rungs[1].y + Bounce.BARS_UNDER, hi = hi, shut = false }
	end
	local from = at + n * Bounce.OUT + u * lat
	local hit = world.ray and world.ray(Vector3.new(from.X, lo + 0.5, from.Z), Vector3.new(0, hi - lo + 4, 0))
	local shut = hit ~= nil and hit.pos.Y - Bounce.HEAD < hi + Bounce.ROOM
	if hit then hi = math.min(hi, hit.pos.Y - Bounce.HEAD) end
	return { truss = t, n = n, face = at, u = u, lat = lat, wide = wide, out = math.clamp(out or Bounce.OUT, Bounce.OUT, Bounce.OUT_MOST), lo = lo, hi = hi, shut = shut }
end

local function spot(h, y, lat, out) return h.face + h.n * (out or Bounce.OUT) + h.u * (lat or h.lat) + Vector3.new(0, y, 0) end

-- how far out it hangs at `lat`, looking along `look`
local function outOf(h, lat, look) return h.truss.plain and h.out or math.max(h.out, Sim.hangOut(look:Dot(-h.n), Sim.besideOf(h.face + h.u * lat, look, h.n, h.face, h.wide))) end

-- the turn nearest to `a` (degrees) at which it sees the truss there (its ray along the look: near enough, and not past the
-- side's edge), nil when it can't hang there at all: at the edge it holds on only while it looks toward the middle
local function holds(h, lat, a)
	if h.truss.plain then
		a = math.clamp(a, -Bounce.BARS_TURN, Bounce.BARS_TURN)
		return math.abs(lat + h.out * math.tan(math.rad(a))) <= h.wide - Bounce.SEE_EDGE and a or nil
	end
	local function sees(b)
		if math.abs(b) > Bounce.TURN_EDGE then return false end
		local look = turned(-h.n, math.rad(b))
		if math.abs(b) > Bounce.TURN_MOST and Sim.besideOf(h.face + h.u * lat, look, h.n, h.face, h.wide) > Bounce.BESIDE then return false end
		local c = look:Dot(-h.n)
		local out = outOf(h, lat, look)
		return out / c <= Bounce.SEE and math.abs(lat + out * look:Dot(h.u) / c) <= h.wide - Bounce.SEE_EDGE
	end
	local toward = a > 0 and -1 or 1
	for d = 0, 2 * Bounce.TURN_EDGE do
		if sees(a + toward * d) then return a + toward * d end
		if sees(a - toward * d) then return a - toward * d end
	end
	return nil
end

-- is there room for the body hanging at `lat` (nothing but the truss where its torso is)
local function roomy(h, y, lat, world)
	if not world.overlap then return true end
	local p = spot(h, y, lat, 0.65)
	return not world.overlap(CFrame.lookAt(p, p - h.n), Vector3.new(1.7, 1.8, 0.5))
end

-- the start of a leg in the sim: hanging there, looking along r.look (Recipes.run)
function Recipes.hangStart(st, r)
	local h = r.hold
	st.pos = spot(h, r.y, r.lat, outOf(h, r.lat, r.look))
	st.vel, st.onFloor, st.state, st.offTime = Vector3.zero, false, "Climbing", 0
	st.climb = { n = h.n, top = h.truss.y, p = spot(h, r.y, r.lat, 0), face = -r.look, mid = h.face, wide = h.wide, plain = h.truss.plain }
	st.autoRotate = true
end

-- a try's recipe. q: { y, lat, a (degrees), k (1 climbs up, -1 down, 0 waits), jump, side, points (from the hang to the goal), turn }
local function recipe(q, step, h, goal, body)
	local a = holds(h, q.lat, q.a)
	if not a then return nil end
	q.a = a
	local look = turned(-h.n, math.rad(q.a))
	local cosA = look:Dot(-h.n)
	local out = outOf(h, q.lat, look)
	local from = spot(h, q.y, q.lat, out)
	local ground, ws, g = body.ground or 3, math.max(body.walkSpeed or 16, 1e-3), body.gravity or 196.2
	local p = from - Vector3.new(0, ground, 0)
	local path = { flat(from) + Vector3.new(0, p.Y, 0) }
	for i = 2, #q.points do
		local w = Vector3.new(q.points[i].X, p.Y, q.points[i].Z)
		if (w - path[#path]).Magnitude > 0.05 then path[#path + 1] = w end
	end
	local b = goal.floor
	if goal.n then path[#path + 1] = Vector3.new(goal.truss.c.X, p.Y, goal.truss.c.Z) end
	if #path < 2 then return nil end
	local plain = h.truss.plain
	local yaw, t0 = CamPlan.yawOf(look), q.jump and (plain and q.tap or Bounce.PRE) or 0
	-- (the camera waits until the jump has thrown it off: it goes where the back is on that very step, and a flick turns 6
	-- degrees in a frame)
	-- (round a corner the height hardly matters and the turn does: at once)
	local still = q.jump and not goal.hang and Bounce.STILL or 0
	-- (two steps after the jump Roblox looks for the bars again: still in reach it climbs for a frame, which takes 13 - 26 of
	-- the speed up, live. From further out, or turned further, it is clear of them)
	if q.jump and not plain and out / cosA + Bounce.CLEAR_STEP < Sim.HANG_REACH then return nil end
	local first = { t = t0 + still, path = path, side = q.side, on = goal.n and true or nil, yaw = yaw, flick = Bounce.FLICK }
	local to = q.k ~= 0 and from + look * 100 * q.k or nil
	local script = q.jump and { { t = 0, face = look, toward = to }, { t = t0, face = look, toward = to, tap = true }, first } or { first }
	if plain and q.jump then
		-- (the camera goes side on at once: that is what lets go of the bars. The key only then: with one held it climbs on up)
		local to = CamPlan.steerYaw(path, q.side)
		if math.abs((to - yaw + math.pi) % (2 * math.pi) - math.pi) > math.rad(Bounce.BARS_SWING) or CamPlan.dir(to):Dot(-h.n) > math.cos(math.rad(Bounce.BARS_FREE)) then return nil end
		first.t, first.keyAt = 0, q.key
		script = { first, { t = t0, path = path, side = q.side, on = first.on, keyAt = q.key, tap = true } }
	end
	if goal.n then script[#script + 1] = { t = t0 + still + q.turn, path = path, side = 0, on = true } end
	local r = { name = "sampled", sampled = true, fine = true, run = false, hold = h, y = q.y, lat = q.lat, look = look, dir = look, p = p, side = q.side, sideOf = q.side,
		script = script, lateOf = t0, technique = true, steered = true, q = q }
	-- (the quick flight's start: the speed it leaves with, see Bounce's head)
	local vy = q.k * Sim.CLIMB_K * ws
	local v = Vector3.new(0, q.jump and vy or 0, 0)
	if q.jump then
		local d = (-look + Vector3.yAxis).Unit
		v = v + d * ((body.jumpSpeed or 50) * Sim.CLIMB_JUMP_SCALE - v:Dot(d))
	end
	if plain and q.jump then
		-- (stood up on the bar and on its way)
		local bar = barUnder(h.truss, q.y)
		if not bar then return nil end
		local d = (path[2] - path[1]).Unit
		v = d * ws + Vector3.new(0, (body.jumpSpeed or 50) * Sim.JUMP_SCALE, 0)
		local y = math.max(q.y, math.min(bar + ground + Bounce.BARS_TOP, q.y + Bounce.BARS_RISE * (t0 - Bounce.BARS_AT))) + Bounce.BARS_LIFT
		local go = Bounce.BARS_GO
		-- (side on it needs more room in front of the bars than it hung with: they push it out)
		local box = body.box or Vector3.new(2, 2, 1)
		local c = math.min(1, math.abs(d:Dot(h.n)))
		local push = math.max(0, c * box.X / 2 + math.sqrt(1 - c * c) * box.Z / 2 - h.out)
		r.launch = { p = Vector3.new(from.X, y, from.Z) + h.n * push + d * (ws / 16 * math.max(0, go[1] * t0 - go[2] * q.key - go[3])), v = v, t = t0, part = h.truss.part, n = h.n, face = h.face }
	else r.launch = { p = from + Vector3.new(0, q.jump and vy * Bounce.PRE or 0, 0), v = v, t = t0, part = h.truss.part, n = h.n, face = h.face } end
	local top = (goal.n and goal.floor.grab[1] or b.y + ground)
	local drop = r.launch.p.Y - top
	local flight = (v.Y + math.sqrt(math.max(0, v.Y * v.Y + 2 * g * drop))) / g
	r.span = t0 + flight + 0.35
	r.goal = goal
	r.below = top - (goal.n and 4 or 2) -- (its feet still find the bars there)
	if plain and q.jump then r.below, r.belowAir = math.min(r.below, q.y - 2), r.below end -- (lower than that until it has jumped)
	r.aim = Vector3.new(b.c.X, b.y, b.c.Z)
	if goal.n and not goal.hang then
		local off = turned(-goal.n, math.rad(Bounce.OFF) * q.side)
		script[#script + 1] = { t = t0 + flight + 0.25, face = off, toward = goal.face + off * 100 }
		script[#script + 1] = { t = t0 + flight + 0.25 + Bounce.OFF_TIME, face = -goal.n, toward = goal.face - goal.n * 100 }
		r.climb = true
		r.aim = Vector3.new(goal.truss.c.X, step.to.y, goal.truss.c.Z)
		r.span = t0 + flight + (step.to.y - (top - ground)) / (Sim.CLIMB_K * ws) + 0.8
	elseif goal.n then
		r.toHang = true
	end
	return r
end

-- how far a run came from getting there (0: it does); marks where it hangs in the end (r.hangAt: goal.hang)
local missOf = Tight.missOf

-- does it grab the truss too near its foot (live it is lower than planned the longer it flies)
function Bounce.low(goal, r)
	if not goal.n or not r.grabT or not r.pts then return false end
	for i = 1, #r.pts do
		if r.pts.t[i] >= r.grabT - 1e-6 then return math.min(r.pts[i].Y, (r.pts[i - 1] or r.pts[i]).Y) - goal.floor.grab[1] < Bounce.SINK * (r.grabT - r.lateOf) end
	end
	return false
end

-- the share of small errors a leg still gets there with
function Bounce.steady(step, h, goal, r, body, world, slice, least)
	local ok, lost, off, share = 0, 0, 0, 1
	local low = Bounce.low(goal, r) and Bounce.LOW or 0
	for i, e in ipairs(Bounce.ERRORS) do
		local q, body2 = table.clone(r.q), body
		if e.y then q.y = q.y + e.y end
		if e.lat then q.lat = q.lat + e.lat end
		if e.a then q.a = q.a + e.a end
		if e.line then
			q.points = table.clone(q.points)
			for k = 2, #q.points do q.points[k] = q.points[k] + Vector3.new(e.line[1], 0, e.line[2]) end
		end
		if e.steps or e.wide then
			body2 = table.clone(body)
			if e.steps then body2.frameSteps, body2.stepsPerFrame = nil, e.steps end
			if e.wide then
				local box = body.box or Vector3.new(2, 2, 1)
				body2.box = Vector3.new(box.X + 2 * e.wide, box.Y, box.Z + 2 * e.wide)
			end
		end
		local r2 = recipe(q, step, h, goal, body2)
		if r2 and e.late then for _, sg in ipairs(r2.script) do if sg.t > 0 then sg.t = sg.t + e.late end end end
		if r2 and r.hang then r2.short, r2.hang, r2.grabT, r2.span = true, r.hang, r.grabT, r.grabT + 2 * Tight.HANG + 0.05 end
		local miss = r2 and missOf(step, goal, r2, body2, world, slice) or 1
		if miss > 0 and e.wide and h.truss.plain then share = Bounce.BARS_GRAZE end
		if miss == 0 then ok = ok + 1 else lost, off = lost + 1, off + math.min(Tight.MISS_MOST, miss) end
		if (#Bounce.ERRORS - lost) / #Bounce.ERRORS < (least or 0) - 1e-6 then break end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	return share * math.max(0, ok - low) / #Bounce.ERRORS, off
end

-- the middles of the gaps between the parts around the straight way from p to q, heights lo to hi: where a way may go through
function Bounce.gaps(solids, p, q, lo, hi)
	local near, out = {}, {}
	local d = flat(q - p)
	local len = math.max(d.Magnitude, 1e-3)
	local function to(s, x, z)
		if s.r then
			local dx, dz = x - s.x, z - s.z
			local m = math.max(1e-6, math.sqrt(dx * dx + dz * dz))
			local k = math.min(1, s.r / m)
			return s.x + dx * k, s.z + dz * k
		end
		local dx, dz = x - s.x, z - s.z
		local u, v = math.clamp(dx * s.ux + dz * s.uz, -s.hu, s.hu), math.clamp(dz * s.ux - dx * s.uz, -s.hv, s.hv)
		return s.x + u * s.ux - v * s.uz, s.z + u * s.uz + v * s.ux
	end
	for _, s in ipairs(solids) do
		if (s.r or s.hu) and s.y0 < hi and s.y1 > lo then
			local k = math.clamp(flat(Vector3.new(s.x, 0, s.z) - p):Dot(d) / len / len, 0, 1)
			local m = p + d * k
			local x, z = to(s, m.X, m.Z)
			if (x - m.X) ^ 2 + (z - m.Z) ^ 2 < Bounce.GAP_FAR ^ 2 then near[#near + 1] = s end
		end
	end
	local function corners(s)
		if s.r then return { { s.x, s.z } } end
		local cs = {}
		for _, k in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
			local u, v = k[1] * s.hu, k[2] * s.hv
			cs[#cs + 1] = { s.x + u * s.ux - v * s.uz, s.z + u * s.uz + v * s.ux }
		end
		return cs
	end
	for i = 1, #near do
		for j = i + 1, #near do
			local best, at = math.huge, nil
			for k = 1, 2 do
				local s, o = near[k == 1 and i or j], near[k == 1 and j or i]
				for _, c in ipairs(corners(s)) do
					local x, z = to(o, c[1], c[2])
					local x2, z2 = to(s, x, z)
					local m = (x - x2) ^ 2 + (z - z2) ^ 2
					if m < best then best, at = m, Vector3.new((x + x2) / 2, 0, (z + z2) / 2) end
				end
			end
			best = math.sqrt(best)
			if best >= Bounce.GAP_LEAST and best <= Bounce.GAP_MOST then out[#out + 1] = at end
		end
	end
	return out
end

-- are two tries (recipe's q) about the same way
function Bounce.same(p, q)
	if p.lane ~= q.lane or math.abs(p.y - q.y) > 0.5 or math.abs(p.a - q.a) > 5 or math.abs(p.turn - q.turn) > 0.08 or #p.points ~= #q.points then return false end
	for i = 2, #p.points do
		if flat(p.points[i] - q.points[i]).Magnitude > 0.4 then return false end
	end
	return true
end

-- the ways from hang h to one of the goals (Tight.goals' form; goal.hang: hanging there is enough), steadiest first
-- (nil: none), and the sims run. opts: { time, seed }
function Bounce.leg(step, h, goals, body, world, slice, opts)
	opts = opts or {}
	local time = opts.time or Bounce.TIME
	local rng = Random.new(opts.seed or 5)
	local spent0, t0 = slice and slice.spent or 0, os.clock()
	local function spent()
		if slice and slice.spent then return slice.spent - spent0 end
		return os.clock() - t0
	end
	local function rest() if slice and os.clock() > slice.sliceEnd then coroutine.yield() end end
	if h.hi < h.lo then return nil, 0 end
	-- (as a floor for the ways through the air: the strip it hangs in, a truss jump's speeds)
	local ground = body.ground or 3
	local mid = math.min(h.hi, h.lo + 6)
	local c = spot(h, mid - ground, h.lat)
	local a = { part = h.truss.part, y = mid - ground, c = c, u = h.n, v = h.u, hu = 0.2, hv = 0.3, normal = Vector3.yAxis }
	local fast = table.clone(body)
	fast.jumpSpeed, fast.walkSpeed = 36, 24
	local lanes = {}
	for _, goal in ipairs(goals) do
		local f = goal.floor
		-- (a side with a wall in front of it: no room to hang there)
		local y = goal.n and math.min(f.grab[2], f.grab[1] + 4) or nil
		local shut = goal.n and world.overlap and world.overlap(CFrame.lookAt(Vector3.new(f.c.X, y, f.c.Z), Vector3.new(f.c.X, y, f.c.Z) - goal.n), Vector3.new(1.2, 1.6, 0.9))
		-- (squares half as wide as usual: a gap hardly wider than the body side on is all there is)
		local lates, cell, field = Air.LATES, Air.CELL, nil
		Air.LATES, Air.CELL = { 0 }, Bounce.CELL
		local ok, ways, _, grid = pcall(Air.ways, a, goal.floor, fast, world, nil, Sampler.WAYS)
		if ok and grid and not shut then ok, field = pcall(Air.field, grid) end
		Air.LATES, Air.CELL = lates, cell
		if not ok then error(field or ways, 0) end
		rest()
		if grid and not shut then
			ways = ways or {}
			-- (straight there too: the search keeps a body's width from the parts)
			ways[#ways + 1] = { points = { c, goal.floor.c } }
			local fly = Flyer.new(grid, body, field)
			local gaps = Bounce.gaps(grid.solids, flat(c), flat(goal.floor.c), goal.n and goal.floor.grab[1] or goal.floor.y, h.hi + 2)
			-- (a lane for every way: the found ones, and one through each gap)
			local all = {}
			for _, w in ipairs(ways) do all[#all + 1] = w.points end
			for _, g in ipairs(goal.round and {} or gaps) do all[#all + 1] = { c, g, goal.floor.c } end
			for _, way in ipairs(all) do
				for _, side in ipairs({ -1, 1 }) do
					for _, jump in ipairs(goal.round and { false, true } or { true }) do
						lanes[#lanes + 1] = { goal = goal, way = way, fly = fly, side = side, jump = jump, pool = {}, n = 0, better = 0 }
					end
				end
			end
		end
	end
	if #lanes == 0 then return nil, 0 end
	local function change(lane, list, wide)
		local q, src
		local b = lane.goal.floor
		if #list < Bounce.POOL * 0.8 and wide or #list == 0 then
			q = { y = rng:NextNumber(h.lo + 1, math.max(h.lo + 1, h.hi)), lat = opts.free and rng:NextNumber(-Bounce.WIDE, Bounce.WIDE) or h.lat, a = rng:NextNumber(-Bounce.TURN_MOST, Bounce.TURN_MOST), k = ({ 1, 1, -1, 0 })[rng:NextInteger(1, 4)],
				jump = lane.jump, side = lane.side, points = {}, turn = rng:NextNumber(0.2, 0.55) }
			if h.truss.plain then
				-- (as high as it hangs: up on the last bar)
				q.k, q.a, q.tap = 0, rng:NextNumber(-Bounce.BARS_TURN, Bounce.BARS_TURN), rng:NextNumber(Bounce.BARS_TAP[1], Bounce.BARS_TAP[2])
				q.key = rng:NextNumber(Bounce.BARS_KEY[1], Bounce.BARS_KEY[2])
				q.y = rng:NextNumber(math.max(h.lo, h.hi - Bounce.BARS_OVER + Bounce.BARS_UNDER), h.hi)
			end
			if opts.free and not roomy(h, q.y, q.lat, world) then return nil end
			-- (off bars it goes slower and lower than off a truss: a gap has to be met nearly in its middle)
			local w = h.truss.plain and 0.6 * rng:NextNumber() or 0.6
			for i, p in ipairs(lane.way) do q.points[i] = p + Vector3.new(rng:NextNumber(-w, w), 0, rng:NextNumber(-w, w)) end
			if h.truss.plain and rng:NextNumber() < Bounce.BARS_FIRST then
				-- (out past what is beside the bars first, then toward it: as recorded)
				local o = rng:NextNumber(Bounce.BARS_PAST[1], Bounce.BARS_PAST[2])
				table.insert(q.points, 2, q.points[1] + h.n * o + h.u * (rng:NextNumber(-0.5, 0.5) * o))
			elseif #q.points == 2 or rng:NextNumber() < 0.3 then
				local k = rng:NextInteger(1, #q.points - 1)
				local m = (q.points[k] + q.points[k + 1]) / 2
				table.insert(q.points, k + 1, m + Vector3.new(rng:NextNumber(-5 * w, 5 * w), 0, rng:NextNumber(-5 * w, 5 * w)))
			end
		else
			src = list[math.floor(rng:NextNumber() ^ 2 * (wide and #list or math.min(#list, Bounce.FROM))) + 1]
			q = table.clone(src)
			local s = rng:NextNumber() ^ 2
			q.y, q.a = q.y + rng:NextNumber(-1, 1) * s, q.a + rng:NextNumber(-8, 8) * s
			q.turn = q.turn + rng:NextNumber(-0.08, 0.08) * s
			if q.tap then
				q.tap = math.clamp(q.tap + rng:NextNumber(-0.03, 0.03) * s, Bounce.BARS_TAP[1], Bounce.BARS_TAP[2])
				q.key = math.clamp(q.key + rng:NextNumber(-0.02, 0.02) * s, Bounce.BARS_KEY[1], Bounce.BARS_KEY[2])
			end
			if opts.free then q.lat = math.clamp(q.lat + rng:NextNumber(-0.3, 0.3) * s, -Bounce.WIDE, Bounce.WIDE) end
			q.points = table.clone(q.points)
			-- (in the sim every other one only at one point, as in world/auto/tight)
			local one = not wide and rng:NextNumber() < Tight.ONE and rng:NextInteger(2, #q.points) or nil
			for i = one or 2, one or #q.points do q.points[i] = q.points[i] + Vector3.new(rng:NextNumber(-0.5, 0.5) * s, 0, rng:NextNumber(-0.5, 0.5) * s) end
		end
		q.y, q.a = math.clamp(q.y, h.lo, math.max(h.lo, h.hi - (q.jump and (h.shut and Bounce.ROOM or 0) + math.max(0, q.k) * Sim.CLIMB_K * (body.walkSpeed or 16) * Bounce.PRE or 0))), math.clamp(q.a, -Bounce.TURN_MOST, Bounce.TURN_MOST)
		q.turn = math.max(0.08, q.turn)
		q.points[#q.points] = Floors.nearest(b, q.points[#q.points], lane.goal.n and 0 or Tight.IN)
		if opts.free and src and not roomy(h, q.y, q.lat, world) then return nil end
		q.r = recipe(q, step, h, lane.goal, body)
		return q.r and q or nil
	end
	local function keep(list, q)
		local at = #list + 1
		while at > 1 and list[at - 1].rank > q.rank do at = at - 1 end
		if at <= Bounce.POOL then table.insert(list, at, q) list[Bounce.POOL + 1] = nil end
	end
	local function fly(lane, list, wide)
		local q = change(lane, list, wide)
		if not q then return nil end
		-- (off bars as wide as it is: what grazes a wall is no way, see Tight.BARS_CLEAR)
		local by = h.truss.plain and Flyer.SHRINK / 2 + Tight.BARS_CLEAR or 0
		local ok, miss = lane.fly(q.r, 0, 0, by)
		if ok then
			q.rank = 0
			for _, e in ipairs(Tight.ROOM) do
				local ok2, m2 = lane.fly(q.r, 0, 0, by + (by > 0 and e[1] / 2 or e[1]), e[2], e[3])
				if not ok2 then q.rank = q.rank + math.min(3, 0.2 + (m2 or 3)) end
			end
		else q.rank = 100 + (miss or Sampler.LOST) end
		return q
	end
	local on = table.clone(lanes)
	for _, most in ipairs(Bounce.FLIGHTS) do
		for _, l in ipairs(on) do
			while l.n < most and not (l.pool[1] and l.pool[1].rank <= 0) and spent() < time * Bounce.FLY do
				local q = fly(l, l.pool, true)
				l.n = l.n + 1
				if q then keep(l.pool, q) end
				rest()
			end
		end
		table.sort(on, function(x, y) return (x.pool[1] and x.pool[1].rank or 999) < (y.pool[1] and y.pool[1].rank or 999) end)
		for k = #on, math.max(3, math.ceil(#on / 2)) + 1, -1 do on[k] = nil end
	end
	if opts.probe then
		local rank = 999
		for _, l in ipairs(lanes) do rank = math.min(rank, l.pool[1] and l.pool[1].rank or 999) end
		return rank, 0
	end
	local live, sims, found, betterAt = {}, 0, {}, spent()
	-- (off bars only what flies there clear of the walls is worth sims: thousands of flights without one and there is no way)
	local most = h.truss.plain and Bounce.FLIES or 100 + Bounce.CLOSE
	for _, l in ipairs(lanes) do if l.pool[1] and l.pool[1].rank <= most then live[#live + 1] = l; l.best = {} end end
	Bounce.last = { lanes = lanes, live = live, flown = spent() }
	local function sim(lane, q)
		sims = sims + 1
		q.miss = missOf(step, lane.goal, q.r, body, world, slice)
		q.lane = lane
		if q.miss == 0 and h.truss.plain and q.jump and not lane.goal.hang then
			local s = Tight.scrapes(step, q.r, body, world, slice)
			if s > 0 then q.miss = 0.05 + s end
		end
		if lane.goal.n and q.miss > 0 and q.miss <= Bounce.NEAR then
			-- (it comes by the truss: the turn to face it earlier or later, or it only slides past its bars)
			local at, near = nil, math.huge
			for k = 2, #Recipes.last do
				local p = Recipes.last[k]
				local d = flat(p - lane.goal.truss.c).Magnitude
				if Recipes.last.t[k] > q.r.lateOf + 0.05 and p.Y >= lane.goal.floor.grab[1] - 1.5 and d < near then at, near = Recipes.last.t[k], d end
			end
			local best, turn = q.miss, q.turn
			for _, before in ipairs(at and Bounce.TURNS or {}) do
				q.turn = math.max(0.08, at - before - q.r.lateOf)
				q.r = recipe(q, step, h, lane.goal, body)
				sims = sims + 1
				q.miss = missOf(step, lane.goal, q.r, body, world, slice)
				if q.miss < best then best, turn = q.miss, q.turn end
				if q.miss == 0 then break end
			end
			if q.miss > 0 then
				q.turn, q.miss = turn, best
				q.r = recipe(q, step, h, lane.goal, body)
			end
		end
		if q.miss > 0 then q.rank = 100 + q.miss end
		keep(lane.best, q)
		if q.miss > 0 then return end
		local off
		q.steady, off = Bounce.steady(step, h, lane.goal, q.r, body, world, slice, found[Bounce.KEEP] and found[Bounce.KEEP].steady - 0.1 or 0)
		sims = sims + #Bounce.ERRORS
		q.good = q.steady - Tight.OFF * off / #Bounce.ERRORS
		if not found[1] or q.good > found[1].good + 0.01 then betterAt = spent() end
		local at = #found + 1
		while at > 1 and found[at - 1].good < q.good do at = at - 1 end
		table.insert(found, at, q)
		if #found > Bounce.POOL then found[#found] = nil end
	end
	for k = 1, 3 do
		for _, l in ipairs(live) do
			if l.pool[k] and not (found[1] and found[1].steady >= Bounce.SURE) and spent() < time then sim(l, l.pool[k]) end
			rest()
		end
	end
	local i = 0
	-- (a way that shaky: longer, a try gone wrong takes longer still; and with nothing better for a while the other ways again)
	while #live > 0 and spent() < (found[1] and found[1].steady < Bounce.WANT and time * Bounce.MORE or time) and not (found[1] and (found[1].steady >= Bounce.SURE or found[1].steady >= Bounce.FAIR and spent() - betterAt > Bounce.STALL)) do
		i = i + 1
		local lane, list = live[(i - 1) % #live + 1], nil
		if #found > 0 and not (i % 2 == 0 and found[1].steady < Bounce.WANT and spent() - betterAt > Bounce.STALL / 2) then
			local src = found[(i - 1) % math.min(#found, Bounce.KEEP) + 1]
			lane, list = src.lane, { src }
		end
		local q = fly(lane, list or lane.best, false)
		if q and q.rank < 100 + Bounce.CLOSE then sim(lane, q) end
		rest()
	end
	local out = {}
	local kept = {}
	for _, q in ipairs(found) do
		local copy = #kept >= Bounce.KEEP
		for _, p in ipairs(kept) do copy = copy or Bounce.same(p, q) end
		if not copy then kept[#kept + 1] = q end
	end
	for k, q in ipairs(kept) do
		local r = q.r
		r.steady, r.goal, r.time = q.steady, q.lane.goal, r.pts and r.pts.t[#r.pts] or r.span
		out[k] = r
	end
	return out[1] and out or nil, sims
end

-- (4 sides at most, and not the one it is on) the other sides of the truss it hangs on, as goals to hang on
local function sides(h, step, body, seen)
	local out = {}
	for _, goal in ipairs(Tight.goals({ to = h.truss, truss = h.truss, p = h.face }, body)) do
		if goal.n:Dot(h.n) > -0.5 and goal.n:Dot(h.n) < 0.5 and not seen[math.floor(math.deg(CamPlan.yawOf(goal.n)) + 0.5)] then
			goal.hang, goal.round = true, true
			out[#out + 1] = goal
		end
	end
	return out
end

-- the side of a truss a run hangs on, as a key: its way in degrees
local function sideKey(n) return math.floor(math.deg(CamPlan.yawOf(n)) + 0.5) % 360 end

-- the spots a jump off h's side can go from: where it hangs; on plain bars first the ones it can walk along to
function Bounce.spots(h, body, world)
	local t, out = h.truss, { h }
	for _, lat in ipairs(t.plain and Bounce.BARS_LATS or {}) do
		local free, n = true, math.ceil(math.abs(lat - h.lat) / 0.25)
		for i = 1, n do
			local at = h.face + h.n * 0.6 + h.u * (h.lat + (lat - h.lat) * i / n)
			local p = Vector3.new(at.X, t.y + Bounce.BARS_ON, at.Z)
			if free and world.overlap and world.overlap(CFrame.lookAt(p, p - h.n), Vector3.new(1.7, 4, 0.5)) then free = false end
		end
		if free and math.abs(lat - h.lat) > Bounce.SAME then out[#out + 1] = Bounce.hang(t, h.n, lat, body, world) end
	end
	return out
end

-- the ways on from hang h (step.over's truss) onto step.to: the next leg's recipes, the steadiest first, each with the legs
-- after it (r.legs); nil when there is none, and the sims run. opts: { time, seed }: the time of each leg, most (legs)
function Bounce.on(step, h, body, world, slice, opts)
	opts = opts or {}
	local last = Tight.goals(step, body)
	local target, sims = (step.truss or step.to).c, 0
	local seen, queue = { [sideKey(h.n)] = true }, { { h = h, legs = {} } }
	Bounce.log = {}
	-- (the first leg's ways, each with what comes after the first of them)
	local function chain(node, list)
		local first = node.legs[1] or list
		local out = {}
		for k, r in ipairs(first) do
			local c = table.clone(r)
			c.legs = {}
			for i = 2, #node.legs do c.legs[#c.legs + 1] = node.legs[i][1] end
			if node.legs[1] then c.legs[#c.legs + 1] = list[1] end
			c.steadyAll = c.steady
			for _, l in ipairs(c.legs) do c.steadyAll = c.steadyAll * l.steady end
			out[k] = c
		end
		return out
	end
	while #queue > 0 do
		local node = table.remove(queue, 1)
		local way = flat(target - node.h.face)
		local log = { n = node.h.n, legs = #node.legs }
		Bounce.log[#Bounce.log + 1] = log
		-- (out of its back it can only go where the side looks, more or less)
		if way.Magnitude <= Bounce.REACH and way.Unit:Dot(node.h.n) > -0.2 then
			-- (once more from other tries: the gap may be hardly wider than the body)
			local list
			local ready = node.final
			if ready and math.abs(ready[1].lat - node.h.lat) <= Bounce.SAME then list = ready end
			local spots = Bounce.spots(node.h, body, world)
			for k = list and 2 or 0, 1 do
				for _, h2 in ipairs(spots) do
					if not (list and list[1].steady >= Bounce.WANT) then
						local found, n = Bounce.leg(step, h2, last, body, world, slice, { time = opts.time, seed = (opts.seed or 5) + 50 * k })
						sims = sims + n
						if found and not (list and list[1].steady >= found[1].steady) then list = found end
					end
				end
				if list then break end
			end
			log.final = list and list[1].steady or 0
			if list then return chain(node, list), sims end
		end
		if #node.legs < (opts.most or Bounce.LEGS) - 1 then
			local goals = sides(node.h, step, body, seen)
			table.sort(goals, function(x, y) return x.n:Dot(way) > y.n:Dot(way) end)
			for _, goal in ipairs(goals) do
				local t = node.h.truss
				-- (a side the last jump goes from: the best spot on it first, then there)
				local final, skip = nil, false
				if way.Magnitude <= Bounce.REACH and flat(target - goal.face).Unit:Dot(goal.n) > 0 then
					for k = 0, 1 do
						local found, n = Bounce.leg(step, Bounce.hang(t, goal.n, 0, body, world, Bounce.OUT_FREE), last, body, world, slice, { time = opts.time, seed = (opts.seed or 5) + 50 * k, free = true })
						sims, final = sims + n, found
						if final then break end
					end
					skip = final == nil
					log[#log + 1] = string.format("(%.0f from %s)", math.deg(CamPlan.yawOf(goal.n)), final and string.format("%.2f: %.2f", final[1].lat, final[1].steady) or "nowhere")
					if final then goal.lat = final[1].lat end
				end
				local list, n = nil, 0
				if not skip then list, n = Bounce.leg({ from = t, to = t, p = step.p, q = step.q, hang = true }, node.h, { goal }, body, world, slice, opts) end
				sims = sims + n
				log[#log + 1] = string.format("%.0f:%s", math.deg(CamPlan.yawOf(goal.n)), list and string.format("%.2f", list[1].steady) or "none")
				if list then
					seen[sideKey(goal.n)] = true
					local legs = table.clone(node.legs)
					legs[#legs + 1] = list
					queue[#queue + 1] = { h = Bounce.hang(t, goal.n, list[1].hangAt.lat, body, world, list[1].hangAt.out), legs = legs, final = final }
				end
			end
		end
	end
	return nil, sims
end

-- can a jump off the last bar of `t` carry the body as far as b at all
function Bounce.within(t, b, body)
	local v, g = (body.jumpSpeed or 50) * Sim.JUMP_SCALE, body.gravity or 196.2
	local up = v * v - 2 * g * math.max(-50, b.y - t.y - Bounce.BARS_TOP)
	return up >= 0 and Floors.gap(t, b) <= (v + math.sqrt(up)) / g * (body.walkSpeed or 16) + Bounce.BARS_FAR
end

-- off a ladder of bars `t` onto b (step: { from, to, p, q }): how well the best quick flight from the middle of its side does (0: with
-- room to spare; over FLIES: none gets there)
function Bounce.flies(step, t, body, world, slice)
	local goal = Tight.goals({ to = t, truss = t, p = step.p, on = step.to.c }, body)[1]
	if not goal then return 999 end
	local rank = Bounce.leg(step, Bounce.hang(t, goal.n, 0, body, world), Tight.goals(step, body), body, world, slice, { time = Bounce.PROBE, probe = true })
	return rank or 999
end

-- the move from step.from over the truss step.over onto step.to (up step.truss when it is on one): recipes with their legs
-- (r.legs), the steadiest first; nil when there is none, and the sims run
function Bounce.chain(step, body, world, slice, opts)
	opts = opts or {}
	local t = step.over
	-- (the first leg: onto any side of the truss)
	local first, sims = nil, 0
	for k = 0, t.plain and Bounce.BARS_SEEDS - 1 or 0 do
		local list, n = Tight.search({ kind = "wrap", from = step.from, to = t, truss = t, hang = true, p = step.p, q = t.c, on = step.to.c, time = 0, harms = step.harms }, body, world, slice,
			{ time = opts.time or Tight.TIME, seed = (opts.seed or 11) + 50 * k })
		first, sims = list, sims + n
		if first then break end
	end
	if not first then return nil, sims end
	local done = {}
	for _, r in ipairs(first) do
		local key = sideKey(r.hangAt.n)
		if not done[key] then
			done[key] = true
			local list, n = Bounce.on(step, Bounce.hang(t, r.hangAt.n, r.hangAt.lat, body, world, r.hangAt.out), body, world, slice, opts)
			sims = sims + n
			if list then
				local out, legs = {}, { list[1] }
				for _, l in ipairs(list[1].legs) do legs[#legs + 1] = l end
				for _, r1 in ipairs(first) do
					if sideKey(r1.hangAt.n) == key then
						r1.legs, r1.steadyAll = legs, r1.steady * list[1].steadyAll
						out[#out + 1] = r1
					end
				end
				return out, sims
			end
		end
	end
	return nil, sims
end

-- does the body hang on that side: { truss, n, lat } from where it is, nil when it doesn't
function Bounce.at(goal, pos)
	local d = flat(pos) - goal.face
	local out, lat = d:Dot(goal.n), d:Dot(Vector3.new(-goal.n.Z, 0, goal.n.X))
	if out < -0.2 or out > 1.1 or math.abs(lat) > goal.floor.hv + 0.6 then return nil end
	return { n = goal.n, lat = lat, out = out, y = pos.Y }
end

Bounce.recipe = recipe -- (tests)

return Bounce
