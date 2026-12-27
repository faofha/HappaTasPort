-- ================================================================================================
--  AUTO COMPLETE: RECIPES  (TASpectrum world, 3.23, docs/superpowers/specs/2026-12-14-auto-complete-design.md): a
--  move is a short timed script of keys (world/trajectory/sim's input.script): when Space is pressed, which way the
--  character walks, when W is let go. Recipes.plain lists the variations of a jump or fall between two floors, in the
--  order they are tried: the takeoff nearest the landing, farther back (a small landing a full-speed jump flies past),
--  1.5 and 3 studs to each side along the edge, letting go of W in the air (short hops; 3.44: before the standing
--  jump, which stops), a standing jump, a late jump off the edge (coyote time: a slab over the edge). Recipes.find runs them in the sim until one lands; the route
--  keeps its script, which the follower will play. A jump of the finished route is tight when it misses from a takeoff
--  nudged half a stud (Recipes.tighten): the follower lines up before those only.
--  recipe = { name, p (takeoff on step.from), aim (the landing aimed at), run (a running start), script }
-- ================================================================================================
local Air = import("world/auto/airpath")
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")
local Gaps = import("world/auto/gaps")
local CamPlan = import("world/auto/camplan")
local Danger = import("world/auto/danger")
local Squeeze = import("world/auto/squeeze")

local Recipes = {}
Recipes.MAX_SIMS = 24 -- (sims per move at most, every tier together)
Recipes.last = nil -- (3.43: the points of the last sim run)
Recipes.SQUEEZE = true -- (3.41: squeezes past poles when nothing else makes the move: world/auto/squeeze)
Recipes.SQUEEZE_NEAR = 0.6 -- (3.41: a squeeze no try of which made it in the sim is still tried in the game when its best
-- came this close: the game's pushes out of poles go either way by a hair)
Recipes.SLOP = 0.5 -- (studs the takeoff is nudged to see whether a jump is tight)
Recipes.SIDES = { 1.5, -1.5, 3, -3 } -- (studs along the edge from the nearest takeoff)
Recipes.LATE = { 0.1, 0.18 } -- (seconds after the start a late jump taps Space: past a slab over the edge, in coyote time)
Recipes.LEFT_COST = 2 -- (3.5: studs a wrap round the left side must save to come before the right: players wrap right, the
-- shift lock camera's offset being on the right)
Recipes.A_COST = 100 -- (3.5: a long jump side on with A held only after every way with D held)
Recipes.W_COST = 4 -- (3.5: studs a wrap facing the way (W) must save to come before one in shift lock: players wrap in shift lock)
Recipes.LONG_IN = 0.5 -- (3.5: a long jump lands this far inside b: aimed at its very corner, live the body came down 0.5 out and slid off)
Recipes.LONG_LATE = { 0.1, 0.15 } -- (3.5: a long jump's thread (Moves.longReach): from the edge, Space once off it; live 0.135)
Recipes.LET_GO = { 0.15, 0.25, 0.35 } -- (seconds after the jump W is let go)

local M = nil -- (world/auto/moves, bound by it: it imports this module)
function Recipes.bind(moves) M = moves end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function dirOf(from, to, fallback)
	local d = flat(to - from)
	if d.Magnitude < 1e-3 then d = fallback end
	if d.Magnitude < 1e-3 then d = Vector3.xAxis end
	return d.Unit
end

-- the variations of a jump / fall, in the order they are tried
function Recipes.plain(step, body)
	local a, b = step.from, step.to
	local jump = step.kind == "jump"
	local base = dirOf(step.p, step.q, flat(b.c - a.c))
	local list, seen = {}, {}
	local function add(name, p, aim, opts)
		local key = name .. string.format("%.1f,%.1f", p.X, p.Z)
		if seen[key] then return end
		seen[key] = true
		local dir = dirOf(p, aim, base)
		local script
		if opts and opts.late then
			script = { { t = 0, move = dir }, { t = opts.late, move = dir, tap = true } }
		elseif opts and opts.letGo then
			script = { { t = 0, move = dir, tap = true }, { t = opts.letGo } }
		else
			script = { { t = 0, move = dir, tap = jump or nil } }
		end
		list[#list + 1] = { name = name, p = p, aim = aim, dir = dir, run = not (opts and opts.stand), script = script,
			when = opts and opts.when }
	end
	add("near", step.p, step.q)
	local mid = Floors.nearest(b, b.c, 0)
	local back = Floors.nearest(a, mid - base * M.reach(body, mid.Y - step.p.Y), M.EDGE)
	-- (also after a wall or a head hit: a platform low over the floor (Tower of True Skill's first, its underside 5 up)
	-- catches a jump from just outside its edge on its side; from further back the body is above it in time)
	if flat(back - step.p).Magnitude >= 0.25 then add("back", back, mid, { when = "over wall ceiling" }) end
	local side = Vector3.new(-base.Z, 0, base.X)
	for _, k in ipairs(Recipes.SIDES) do
		local p = Floors.nearest(a, step.p + side * k, M.EDGE)
		if flat(p - step.p).Magnitude >= 0.25 then add("side", p, Floors.nearest(b, p, M.EDGE), { when = "wall ceiling over" }) end
	end
	if jump then
		-- (3.44: a running jump that lets go of W in the air before a standing one: it keeps moving, so the follower can
		-- run from one pole into the next jump without stopping, as a player does)
		for _, t in ipairs(Recipes.LET_GO) do add("let" .. t, step.p, step.q, { letGo = t, when = "over ceiling" }) end
		add("stand", step.p, step.q, { stand = true, when = "over ceiling" })
		for _, t in ipairs(Recipes.LATE) do add("late" .. t, step.p, step.q, { late = t, when = "short ceiling wall" }) end
	end
	return list
end

-- the points up to and with number i
local function upTo(pts, i)
	local out = table.create(i)
	out.t, out.f = {}, {}
	for k = 1, i do out[k] = pts[k]; out.t[k] = pts.t[k]; out.f[k] = pts.f[k] end
	return out
end

-- (3.5) where a recipe that has missed is stopped: under its takeoff's floor and under what b still takes a falling body
-- from (Air.sunk; after its jump: only that). None for what may still come up again: a truss, a ladder of parts, a
-- wallhop, a squeeze
local function missedAt(step, r, body)
	local b = step.to
	if r.below or r.belowAir then return r.below, r.belowAir end
	if not (step.kind == "jump" or step.kind == "fall" or step.kind == "wrap") or r.climb or r.hop or r.squeeze or r.name == "squeeze"
		or b.truss or b.onTruss or b.ladders then return nil end
	local sunk = Air.sunk(b, body)
	return math.min(sunk, r.p.Y + (body.ground or 3) - 2), sunk
end

-- runs one recipe in the sim; the points up to landing on step.to (nil when it doesn't land there), whether the
-- run passed over b, and the sim's info. (3.5: the sim ends with the landing, or once it is too far under b)
Recipes.EDGE, Recipes.EDGE_Y, Recipes.EDGE_TIME = 0.2, 0.05, 0.05 -- (studs past the edge, off the height it stands at, and seconds of it that are standing there)
function Recipes.run(step, r, body, world, slice)
	local a, b = step.from, step.to
	local ground = body.ground or 3
	local st = table.clone(body)
	-- (on b: only a landing can be there, the body can't rise through b's top while over b)
	local function landed(pt)
		return Floors.inside(b, pt, 0) and math.abs(pt.Y - (Floors.heightAt(b, pt.X, pt.Z) + ground)) <= M.LAND_TOLERANCE
	end
	-- (3.44: from the character as it is now, climbing: its own position, speed and state, nothing put back on a floor)
	if r.fromNow then
		st.camSeed = CamPlan.seedOf(r.p)
		local pts, info = Sim.run(st, { script = r.script }, world, { time = r.span or Recipes.CLIMB_MAX, every = 1 / 60, slice = slice, landed = landed })
		Recipes.last, Recipes.lastT = pts, os.clock()
		for i = 2, #pts do if landed(pts[i]) then return upTo(pts, i), true, info end end
		return nil, false, info
	end
	st.pos = r.p + Vector3.new(0, ground, 0)
	st.vel = r.run and r.dir * (body.walkSpeed or 16) or Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, r.look or r.dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = a.normal
	st.autoRotate = r.name ~= "squeeze" -- (3.41: a squeeze is shift lock: the body faces the camera)
	st.camSeed = CamPlan.seedOf(r.p) -- (3.44: the camera's stroke lengths, as the follower draws them)
	if r.mid then
		-- (3.5: hanging still between two walls, world/auto/lodge)
		st.pos, st.vel, st.cf = r.mid.pos, Vector3.zero, CFrame.lookAt(Vector3.zero, r.mid.look)
		st.onFloor, st.state, st.offTime, st.airJumped, st.floorNormal = false, "Freefall", 1, true, nil
	end
	if r.hold then Recipes.hangStart(st, r) end -- (3.5: from a truss's side, world/auto/bounce)
	-- (a takeoff where the body would stand inside something: the sim's casts don't see what they start in)
	if world.overlap and not r.hold and not r.mid then
		local box = body.box or Vector3.new(2, 2, 1)
		local face = r.look or (r.script[1] and r.script[1].face) and flat(r.script[1].face).Unit or r.dir
		local size = Vector3.new(math.max(0.1, box.X - 0.2), math.max(0.1, box.Y - 0.5), math.max(0.1, box.Z - 0.2))
		if world.overlap(CFrame.lookAt(st.pos + Vector3.new(0, 0.25, 0), st.pos + Vector3.new(0, 0.25, 0) + face), size) then
			return nil, false, { blocked = true }
		end
	end
	-- (only as long as a jump to that height can fly, plus some slack: most checks are of moves that miss)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local rise = r.aim.Y - r.p.Y
	local flight = (v + math.sqrt(math.max(v * v - 2 * g * rise, 0))) / g
	local lead = r.script[#r.script].t
	local span = r.span or math.min(M.SIM_TIME, flight + M.SIM_SLACK + lead)
	local below, belowAir = missedAt(step, r, body)
	-- (dead: a jump the ceiling swallowed ends there; a recipe's goes on: what it walks into says what is in the way)
	local pts, info = Sim.run(st, { script = r.script }, world, { time = span, every = 1 / 60, slice = slice, below = below,
		belowAir = belowAir, dead = r.sampled, headPad = r.headPad, landed = landed, trace = r.trace })
	Recipes.last, Recipes.lastT = pts, os.clock() -- (3.43: the sim just run, for the blue line drawn while planning (world/autocomplete))
	-- (3.5: a jump the ceiling swallowed: the body comes down where it stood, which the follower takes for a miss)
	if info and info.deadJump then return nil, false, info end
	local over, since = false, nil
	for i = 2, #pts do
		local pt = pts[i]
		-- (3.5, winding between walls: standing on b's edge with the root a little past it, a wall in front: the follower takes it
		-- for landed too (Drive.LAND_EDGE). Taken for misses, plans that land every time looked like weak ones)
		local stands = r.wound and Floors.inside(b, pt, -Recipes.EDGE) and math.abs(pt.Y - (Floors.heightAt(b, pt.X, pt.Z) + ground)) <= Recipes.EDGE_Y
		since = stands and (since or pts.t[i]) or nil
		if landed(pt) or since and pts.t[i] - since >= Recipes.EDGE_TIME then
			-- (touched down nearer the edge than the recipe allows: walking on in afterwards doesn't count)
			if r.landIn and not Floors.inside(b, pt, r.landIn) then return nil, false, info end
			local out = upTo(pts, i)
			-- (3.5: the damage brick it brushes along on its way (step.harms: the ones around), for whoever wants a cleaner one)
			if step.harms and not step.grazeOk then out.graze = Danger.grazes(step.harms, out, ground, a.part, b.part) end
			return out, true, info
		end
		-- (above b's top: it flew over; below it, it hit b's side and slid down)
		if Floors.inside(b, pt, 0) and pt.Y > Floors.heightAt(b, pt.X, pt.Z) + ground then over = true end
	end
	return nil, over, info
end

-- how the first recipe missed: "over" (passed over b), "wall", "ceiling" (the head hit something) or "short"
local function missOf(over, info)
	if over then return "over" end
	if info and info.ceiling then return "ceiling" end
	if info and info.wall then return "wall" end
	return "short"
end

-- ------------------------------------------------------------------------------------------------ truss climbs
Recipes.CLIMB_MAX = 12 -- (seconds of sim a climb gets at most: a truss under a ceiling never ends)

-- seconds of sim a truss climb gets: the climb at 0.7 x WalkSpeed, the jump and a second
function Recipes.climbSpan(step, body)
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	return math.min(Recipes.CLIMB_MAX, (step.to.y - step.p.Y) / (Sim.CLIMB_K * ws) + 0.6 + 1)
end

-- onto a truss (step.to is its top) and up: walk into its face when it is touching, else a running jump at it, W held
-- toward its middle until standing on top (the sim steps over the top, Sim.CLIMB_OVER). Its time is the climb at
-- 0.7 x WalkSpeed plus the jump and a second
function Recipes.climb(step, body)
	local a, b = step.from, step.to
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	if step.ladder then
		-- (3.27: a ladder of plain parts: walk at it, W held toward a point on b past it, until standing on b)
		local L = step.ladder
		local mid = Vector3.new(L.c.X, step.p.Y, L.c.Z)
		local base = dirOf(step.p, mid, flat(b.c - a.c))
		local side = Vector3.new(-base.Z, 0, base.X)
		local span = math.min(Recipes.CLIMB_MAX, (L.y - step.p.Y) / (Sim.CLIMB_K * ws) + 0.6 + 1.5)
		local list = {}
		for _, k in ipairs({ 0, 1, -1 }) do
			local p = k == 0 and step.p or Floors.nearest(a, step.p + side * k, M.EDGE)
			local aim = Floors.nearest(b, L.c + side * k + base * 2, M.EDGE)
			list[#list + 1] = { name = "ladder", p = p, aim = aim, dir = dirOf(p, mid, base), run = true, span = span, climb = true,
				script = { { t = 0, toward = aim } } }
		end
		return list
	end
	local tb = step.truss or b -- (3.38: a block on the truss's top is b, the truss is step.truss)
	local mid = Vector3.new(tb.c.X, step.p.Y, tb.c.Z)
	local list = {}
	local span = Recipes.climbSpan(step, body)
	local base = dirOf(step.p, mid, flat(tb.c - a.c))
	local side = Vector3.new(-base.Z, 0, base.X)
	for _, k in ipairs({ 0, 1.5, -1.5 }) do
		local p = Floors.nearest(a, step.p + side * k, M.EDGE)
		local gap = flat(mid - p).Magnitude - (math.max(tb.hu, tb.hv) + 0.5)
		for _, jump in ipairs({ gap > 0.5, gap <= 0.5 }) do
			list[#list + 1] = { name = jump and "climb jump" or "climb", p = p, aim = mid, dir = dirOf(p, mid, base), run = true,
				span = span, climb = true, script = { { t = 0, toward = mid, tap = jump or nil } } }
		end
	end
	return list
end

-- ------------------------------------------------------------------------------------------------ wraps
Recipes.CLEAR = 1.1 -- (studs the path keeps from a blocker's corner, each way: half the body's width and a little)
Recipes.CLEAR_LOCK = 0.6 -- (the same with shift lock, the body side on: half its depth and a little)
Recipes.CLEAR_LONG = 1 -- (3.5: a long jump's, side on: the camera still turning at the corner leaves the body up to ~20
-- degrees off side on, 0.8 wide that way; live 0.6 hit the wall's corner, a player passed 1.05 out)
Recipes.WRAP_SIDES = { 0, 1.5, -1.5 } -- (studs along a's edge from the takeoff nearest the first corner)

-- the corners of what's in the way, seen from above: { pos, out (the corner's outward direction, both axes) }. A
-- standing cylinder or a ball as the square round it, lined up with the jump
local function corners(part, base)
	local cf, size = part.CFrame, part.Size
	local c = Vector3.new(cf.Position.X, 0, cf.Position.Z)
	local round = nil
	if part:IsA("Part") and part.Shape == Enum.PartType.Ball then round = math.min(size.X, size.Y, size.Z) / 2 end
	if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder and math.abs(cf.RightVector.Y) > 0.98 then
		round = math.min(size.Y, size.Z) / 2
	end
	local U, V, hu, hv
	if round then
		U, V, hu, hv = base, Vector3.new(-base.Z, 0, base.X), round, round
	else
		local axes, half = { cf.RightVector, cf.UpVector, cf.LookVector }, { size.X / 2, size.Y / 2, size.Z / 2 }
		local up = 1
		for i = 2, 3 do if math.abs(axes[i].Y) > math.abs(axes[up].Y) then up = i end end
		local ia, ib = up % 3 + 1, (up + 1) % 3 + 1
		U, V = flat(axes[ia]), flat(axes[ib])
		hu, hv = half[ia] * U.Magnitude, half[ib] * V.Magnitude
		U = U.Magnitude > 1e-6 and U.Unit or Vector3.xAxis
		V = V.Magnitude > 1e-6 and V.Unit or Vector3.zAxis
	end
	local out = {}
	for _, su in ipairs({ 1, -1 }) do
		for _, sv in ipairs({ 1, -1 }) do
			out[#out + 1] = { pos = c + U * (hu * su) + V * (hv * sv), out = U * su + V * sv }
		end
	end
	return out, c
end

-- a jump along points (the takeoff, the corners, the landing) as players make a curved one: one key held, the camera steering
-- (CamPlan.steer). side: 1 = D, -1 = A, both side on with shift lock, 0 = W; late: Space so many seconds after the start;
-- free: the game has no shift lock (W); rest: where the key brings it to a stop, on from the last point (left out: there).
-- nil when the points are all on one spot
function Recipes.steered(points, body, side, late, free, rest)
	local p, path, len = points[1], { points[1] }, 0
	for i = 2, #points do
		local q = Vector3.new(points[i].X, p.Y, points[i].Z)
		local d = flat(q - path[#path]).Magnitude
		if d > 0.05 then
			if points.at then path.at = path.at or {} path.at[#path] = points.at[i - 1] end
			path[#path + 1], len = q, len + d
		end
	end
	if #path < 2 then return nil end
	if rest then path[#path] = Vector3.new(rest.X, p.Y, rest.Z) end
	late = late or 0
	local script = { { t = 0, path = path, side = side, free = free or nil, tap = late <= 0 or nil } }
	if late > 0 then script[2] = { t = late, path = path, side = side, free = free or nil, tap = true } end
	local yaw = CamPlan.steerYaw(path, side)
	return { name = "thread", p = p, aim = points[#points], dir = CamPlan.dir(yaw - side * math.pi / 2), look = CamPlan.dir(yaw), run = true,
		script = script, technique = true, len = len, points = points, side = side, lock = side ~= 0 or nil, free = free or nil,
		late = late > 0 and late or nil, steered = true }
end

-- the ways round `blocker` (the part a plain run of this move hit): past its corners on either side, from takeoffs
-- along a's edge. In shift lock side on, facing it: D held round the right side, A round the left; or facing the way (W), which
-- needs more room. Shortest first
function Recipes.wraps(step, body, blocker, noLock)
	local a, b = step.from, step.to
	local base = dirOf(step.p, step.q, flat(b.c - a.c))
	local perp = Vector3.new(-base.Z, 0, base.X)
	local cs, centre = corners(blocker, base)
	local list = {}
	for _, side in ipairs({ 1, -1 }) do
		for _, key in ipairs(noLock and { 0 } or { 0, side }) do
			local clr = key == 0 and Recipes.CLEAR or Recipes.CLEAR_LOCK
			local way = {}
			for _, k in ipairs(cs) do
				if (k.pos - centre):Dot(perp) * side > 1e-6 then way[#way + 1] = k.pos + k.out * clr end
			end
			table.sort(way, function(x, y) return x:Dot(base) < y:Dot(base) end)
			if #way > 0 then
				local first = Floors.nearest(a, way[1], M.EDGE)
				local aim = Floors.nearest(b, way[#way], M.EDGE)
				local seen = {} -- (on a narrow platform the takeoffs are the same one)
				for _, k in ipairs(Recipes.WRAP_SIDES) do
					local p = Floors.nearest(a, first + base * k, M.EDGE)
					local again = false
					for _, was in ipairs(seen) do again = again or (was - p).Magnitude < 0.05 end
					seen[#seen + 1] = p
					local points = { p }
					for _, w in ipairs(way) do points[#points + 1] = Vector3.new(w.X, p.Y, w.Z) end
					points[#points + 1] = aim
					local r = not again and Recipes.steered(points, body, key, 0, noLock) or nil
					-- (no farther than a running jump flies, a stud to spare)
					if r and r.len <= M.reach(body, aim.Y - p.Y) + 1 then
						r.name = key == 0 and "wrap" or "wrap lock"
						r.rank = r.len + (side == 1 and 0 or Recipes.LEFT_COST) + ((key ~= 0 or noLock) and 0 or Recipes.W_COST)
						list[#list + 1] = r
					end
				end
			end
		end
	end
	-- (shortest first; 3.5: the right side unless the left is LEFT_COST shorter, and side on unless W is W_COST shorter)
	table.sort(list, function(x, y) return x.rank < y.rank end)
	return list
end

-- ---------------------------------------------------------------- 3.37: threads
-- (a jump curved between several blockers: Gaps finds the shortest ways between their footprints grown by CLEAR seen
-- from above; the camera steers along one (Recipes.steered). A run that clips a part moves the corner nearest it
-- THREAD_NUDGE further out and runs again, THREAD_RETRIES times at most. A truss grab's thread walks toward each corner in
-- turn while the camera sweeps from one to the next (CamPlan.new), the keys picked around it (the sim's `cam`))
Recipes.THREAD_PATHS = 3 -- (paths a takeoff at most)
Recipes.THREAD_NUDGE = 0.3 -- (studs a corner moves out after a clip)
Recipes.THREAD_RETRIES = 2 -- (retries a path at most)
Recipes.TRUSS_DROP = 3 -- (3.38: studs under the takeoff a truss grab may catch the truss's side: live 2.8)
Recipes.HEAD = 2 -- (3.5: studs over the torso's top the head and a little reach: a part higher at the jump's top is no blocker)
Recipes.WRAP_RESERVE = 8 -- (review: sims the threads leave for the wraps tried after them)
Recipes.threadHook = nil -- (tests only: called with each path before its recipe is made)

local function yawOf(u, v)
	local d = flat(v - u)
	return math.atan2(d.X, d.Z)
end

-- the recipe that walks p .. points[2] .. points[#points] (aim) with the camera plan of those legs
local function threadRecipe(p, aim, points, body, climb, opts)
	local o = climb or opts -- (3.5: the sampler's: late, times (when at each point), rest (where the keys bring it to a stop))
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	local script, corners, len = {}, {}, 0
	for i = 1, #points - 1 do
		local t = o and o.times and o.times[i] or len / ws -- (3.5: a way of the flight map's knows when it is at each corner)
		if i > 1 then corners[#corners + 1] = { t = t, yaw = yawOf(points[i], points[i + 1]) } end
		local to = i == #points - 1 and (o and o.rest or aim) or points[i + 1]
		script[i] = { t = t, toward = Vector3.new(to.X, p.Y, to.Z), tap = i == 1 or nil }
		len = len + flat(points[i + 1] - points[i]).Magnitude
	end
	-- (3.38: a late jump: walk the path's start (off the takeoff's edge, in coyote time) and tap Space `late` s in)
	local late = o and o.late or 0
	if late > 0 then
		script[1].tap = nil
		local at = 1
		for i = 2, #script do if script[i].t <= late then at = i end end
		table.insert(script, at + 1, { t = late, toward = script[at].toward, tap = true })
	end
	-- (3.38, side on: the camera a quarter turn off the way, the body facing it with shift lock, A or D held: 1 stud wide)
	local turn = o and o.side and o.side * math.pi / 2 or 0
	for _, c in ipairs(corners) do c.yaw = c.yaw + turn end
	local cam = CamPlan.new(yawOf(points[1], points[2]) + turn, corners)
	for _, sg in ipairs(script) do sg.cam = cam; sg.side = o and o.side or nil end
	return { name = climb and "thread climb" or "thread", climb = climb and true or nil, span = climb and climb.span or nil,
		late = late > 0 and late or nil, side = o and o.side or nil, lock = (o and o.side) and true or nil, p = p, aim = aim, dir = dirOf(p, points[2], Vector3.zAxis), run = true, script = script,
		technique = true, len = len, points = points }
end
Recipes.threadRecipe = threadRecipe -- (3.5: world/auto/sampler makes its jumps with it)
function Recipes.camDir(cam, t) return CamPlan.dir(CamPlan.yaw(cam, t)) end

-- how far right of the line from p along `side` (its right) the corners of a path are, summed: under 0 = round the left
local function rightOf(p, points, side)
	local right = 0
	for i = 2, #points - 1 do right = right + (points[i] - p):Dot(side) end
	return right
end

-- does the path go round the left of something more than round the right?
function Recipes.bendsLeft(points)
	local p = points[1]
	local base = dirOf(p, points[#points], Vector3.zero)
	return rightOf(p, points, Vector3.new(-base.Z, 0, base.X)) < -0.3
end

-- the thread variations of a jump whose straight line is blocked, shortest first
function Recipes.threads(step, body, world, slice)
	local a, b = step.from, step.to
	local base = dirOf(step.p, step.q, flat(b.c - a.c))
	local side = Vector3.new(-base.Z, 0, base.X)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local box = body.box or Vector3.new(2, 2, 1)
	-- (3.38: onto a truss's side: the flight only has to reach one of its faces, about level; the keys are kept toward
	-- its middle while climbing. As long as a level jump plus the truss's half width)
	local tb = step.kind == "climb" and not step.ladder and (step.truss or b) or nil
	local long = step.long and not tb -- (3.5: walk off, Space in coyote time, side on past the blockers' edges)
	local climb = tb and { span = Recipes.climbSpan(step, body) } or nil
	local q = tb and Vector3.new(tb.c.X, step.p.Y, tb.c.Z) or step.q
	local feet = math.min(step.p.Y, q.Y) + 0.05
	local top = math.max(step.p.Y, q.Y) + v * v / (2 * g) + (body.ground or 3) + box.Y / 2 + 0.5
	local exclude = { workspace.CurrentCamera }
	if a.part then exclude[#exclude + 1] = a.part end
	if b.part then exclude[#exclude + 1] = b.part end
	local okP, char = pcall(function() return game:GetService("Players").LocalPlayer.Character end)
	if okP and char then exclude[#exclude + 1] = char end
	if tb and tb.part then exclude[#exclude + 1] = tb.part end
	local found = Gaps.blockers(step.p, q, feet, top, exclude)
	-- (review: only what the flight passes at or under its feet: the straight jump's feet height over the part's
	-- stretch of the line (lowest at the stretch's ends, the arc being highest in between) against the part's top)
	local blockers = {}
	local d = flat(q - step.p)
	local dl = d.Magnitude
	local rise = q.Y - step.p.Y
	local disc = v * v - 2 * g * rise
	local T = disc >= 0 and (v + math.sqrt(disc)) / g or nil
	for _, part in ipairs(found) do
		local cf, sz = part.CFrame, part.Size
		local hy = math.abs(cf.RightVector.Y) * sz.X / 2 + math.abs(cf.UpVector.Y) * sz.Y / 2 + math.abs(cf.LookVector.Y) * sz.Z / 2
		local keep = true
		if T and dl > 1e-6 then
			local u = d / dl
			local ext = math.abs(cf.RightVector:Dot(u)) * sz.X / 2 + math.abs(cf.UpVector:Dot(u)) * sz.Y / 2
				+ math.abs(cf.LookVector:Dot(u)) * sz.Z / 2
			local mid = flat(part.Position - step.p):Dot(u)
			local function feetAt(x)
				local t = math.clamp(x / dl, 0, 1) * T
				return step.p.Y + v * t - g * t * t / 2
			end
			local low = math.min(feetAt(mid - ext - Recipes.CLEAR), feetAt(mid + ext + Recipes.CLEAR))
			keep = part.Position.Y + hy > low - 0.05
		end
		-- (3.5: nor what is over the head at the jump's top: live Tower of True Skill's bar 5 studs over the head pushed
		-- every path a stud wider, short of the landing)
		if keep and part.Position.Y - hy > step.p.Y + (body.ground or 3) + v * v / (2 * g) + box.Y / 2 + Recipes.HEAD then
			keep = false
		end
		if keep then blockers[#blockers + 1] = part end
	end
	if #blockers == 0 then return {} end
	local polys = {}
	for _, part in ipairs(blockers) do polys[#polys + 1] = Gaps.footprint(part, Recipes.CLEAR) end
	-- (a truss grab also squeezes between blockers at CLEAR_LOCK: live a person caught a truss's side through a cage of
	-- poles no CLEAR path passes)
	local sets = { { polys = polys, grow = Recipes.CLEAR } }
	if (tb and not step.noLock) or long then
		local tight = {}
		local grow = long and Recipes.CLEAR_LONG or Recipes.CLEAR_LOCK
		for _, part in ipairs(blockers) do tight[#tight + 1] = Gaps.footprint(part, grow) end
		sets[2] = { polys = tight, grow = grow }
	end
	-- (a truss: the paths end CLEAR outside the middle of each of its four faces)
	local ends = { step.q }
	if tb then
		ends = {}
		for _, f in ipairs({ { tb.u, tb.hu }, { -tb.u, tb.hu }, { tb.v, tb.hv }, { -tb.v, tb.hv } }) do
			ends[#ends + 1] = { dir = flat(f[1]).Unit, half = f[2] }
		end
	end
	local list, seen = {}, {}
	for _, k in ipairs(Recipes.WRAP_SIDES) do
		-- (3.5: a long jump takes off from the edge and aims at b's edge: the body stands, and lands, past an edge by
		-- about half its width; live the root left 2.3 past the edge and landed 0.6 outside the block's corner)
		local p = long and Floors.nearest(a, step.p + side * k + base * 1000, 0) or Floors.nearest(a, step.p + side * k, M.EDGE)
		for _, set in ipairs(sets) do
		for _, e in ipairs(ends) do
		local aim = tb and Vector3.new(q.X, p.Y, q.Z) or (long and Floors.nearest(b, p, Recipes.LONG_IN)) or step.q
		local goal = tb and Vector3.new(q.X, p.Y, q.Z) + e.dir * (e.half + set.grow) or aim
		-- (a truss grab: the flight may end TRUSS_DROP lower, after a walk of up to the latest late jump)
		local maxLen = tb and M.reach(body, -Recipes.TRUSS_DROP) + 1 + (body.walkSpeed or 16) * Recipes.LATE[#Recipes.LATE]
			or (long and M.longReach(body, aim.Y - p.Y) + 1) or M.reach(body, aim.Y - p.Y) + 1
		for _, path in ipairs(Gaps.paths(p, goal, set.polys, Recipes.THREAD_PATHS, maxLen, slice)) do
			if #path.points > 2 or tb then
				if Recipes.threadHook then Recipes.threadHook(path) end
				local key = {}
				for _, pt in ipairs(path.points) do key[#key + 1] = string.format("%.2f,%.2f", pt.X, pt.Z) end
				key = table.concat(key, ";")
				if not seen[key] then
					seen[key] = true
					if tb then
						-- (at CLEAR_LOCK only side on, either way round)
						for _, sd in ipairs(set.grow < Recipes.CLEAR and { 1, -1 } or { false }) do
							for _, late in ipairs({ 0, table.unpack(Recipes.LATE) }) do
								list[#list + 1] = threadRecipe(p, aim, path.points, body, { span = climb.span, late = late, side = sd or nil })
							end
						end
					elseif long then
						for _, sd in ipairs((set.grow < Recipes.CLEAR and not step.noLock) and { 1, -1 } or { 0 }) do
							for _, late in ipairs(Recipes.LONG_LATE) do
								list[#list + 1] = Recipes.steered(path.points, body, sd, late, step.noLock)
							end
						end
					else
						-- (3.5: in shift lock, as players wrap: facing what it goes round, D held round the right side, A round
						-- the left; facing the way too)
						for _, sd in ipairs(step.noLock and { 0 } or { rightOf(p, path.points, side) < -1e-3 and -1 or 1, 0 }) do
							list[#list + 1] = Recipes.steered(path.points, body, sd, 0, step.noLock)
						end
					end
				end
			end
		end
		end
		end
	end
	-- (3.5: wraps the way players do them: in shift lock with D held (side +1, the camera a quarter turn left of the way),
	-- round the right side; the left when its path is LEFT_COST shorter, facing the way when that is W_COST shorter. A long
	-- jump: A after every D way)
	for _, r in ipairs(list) do
		r.rank = r.len + (rightOf(r.p, r.points, side) < -1e-3 and Recipes.LEFT_COST or 0)
			+ (long and r.side == -1 and Recipes.A_COST or 0) + ((r.side == 0 and not long and not step.noLock) and Recipes.W_COST or 0)
	end
	table.sort(list, function(x, y) return x.rank < y.rank end)
	if tb then
		-- (a truss's paths come 6 ways each (side on either way or facing, Space now or late): taken in turn, the shortest
		-- paths of every way first, so the sims a move gets don't all go to one way on near-same paths)
		local ways, order = {}, {}
		for _, r in ipairs(list) do
			local key = tostring(r.side) .. "/" .. tostring(r.late)
			if not ways[key] then ways[key] = {}; order[#order + 1] = key end
			table.insert(ways[key], r)
		end
		local mixed, i = {}, 1
		while #mixed < #list do
			for _, key in ipairs(order) do
				local r = ways[key][i]
				if r then mixed[#mixed + 1] = r end
			end
			i = i + 1
		end
		list = mixed
	end
	return list
end

-- the thread r with its corner nearest part moved THREAD_NUDGE further from it (nil: no corner to move)
function Recipes.threadRetry(r, part, body)
	local pts = r.points
	if not pts or #pts < 3 then return nil end
	local c = flat(part.Position)
	local bi, bd = nil, math.huge
	for i = 2, #pts - 1 do
		local d = (flat(pts[i]) - c).Magnitude
		if d < bd then bi, bd = i, d end
	end
	if not bi then return nil end
	local out = flat(pts[bi]) - c
	out = out.Magnitude > 1e-6 and out.Unit or Vector3.xAxis
	local moved = table.clone(pts)
	moved[bi] = pts[bi] + out * Recipes.THREAD_NUDGE
	-- (3.5: a steered one keeps its key and its late tap)
	if r.steered then
		local r2 = Recipes.steered(moved, body, r.side, r.late, r.free)
		if r2 then r2.name = r.name end
		return r2
	end
	return threadRecipe(r.p, r.aim, moved, body, r.climb and { span = r.span, late = r.late, side = r.side } or nil,
		(not r.climb) and { late = r.late, side = r.side } or nil)
end

-- ---------------------------------------------------------------- 3.35: the wallhop
-- (measured live, R6, shift lock: walking into a wall made of two parts, one on top of the other (or one inside
-- another), jumping, and turning the camera ~90 degrees while falling with the legs at the join: the turned torso's
-- long side goes into the wall, the floor rays start inside the upper part, they don't hit the part they start in and
-- meet the lower part's top, Roblox lands the body there and the held Space jumps again: a second full jump. A wall
-- of one part never hopped. Join 6 studs over the floor: 3 of 3 at every flick time 0.25 - 0.40 s, 60 and 240 FPS)
Recipes.HOP_ABOVE = Sim.HOP_ABOVE -- (studs over the join the falling feet are when the camera turns)
Recipes.HOP_LOW = 4 -- (the lowest join tried, studs over the floor: live 5 hopped 1 in 4, 3 never)
Recipes.HOP_HOLD = 0.2 -- (seconds Space stays held after the turn)
Recipes.HOP_FLICK = { 90, -90 } -- (degrees the camera turns, either way: both hopped live)
Recipes.HOP_PROBE = 0.25 -- (studs between the probes looking for a join)
Recipes.HOP_LOOK = 4 -- (studs past the takeoff the wall is looked for, at least)
-- (sideways wallhops, measured live: along a long wall with a join running along it, each turn gives ONE hop (keeping
-- the turned facing doesn't hop again: Roblox pushes the body out of the wall); facing the wall again while rising and
-- turning at the next fall chains them: 3 hops in a row in 3 of 3 runs, ~5.7 studs along the wall each)
Recipes.HOP_SIDE = 2 -- (studs to the side of the takeoff a wall alongside the way is looked for)
Recipes.HOP_CHAIN = 4 -- (hops in a row at most)
Recipes.HOP_PERIOD = 0.6 -- (seconds from one turn to the next in a chain, planned; the legs decide)
Recipes.HOP_BACK = 0.2 -- (seconds after a turn the body faces the wall again)
-- (pressing into the wall costs height: live jumps beside a wall peaked at 7.27 - 7.49 walking along it, 6.34 - 6.66 pressing
-- into it (W + D / W + A: friction). So the chain walks along only (D facing the wall, W facing along) and presses (45 degrees,
-- W + D) only from HOP_PRESS studs over the join while falling, to be flush at the turn; a smaller lean is one key only (the
-- keys snap to 8 directions) and the body stays off the wall: no hop, live)
Recipes.HOP_IN = 1
Recipes.HOP_PRESS = 4
Recipes.HOP_PRESS_LEAD = 0.12 -- (seconds before the planned turn the press starts at the latest)
-- (a sideways chain's landing must be this far inside the far floor: live the plan ran 0.5 - 0.8 studs ahead along the
-- wall by the landing (the wall takes a little more speed than the sim's), and 2 of 6 runs landed 0.7 short of the edge)
Recipes.HOP_LAND = 0.5

-- the join in a wall: f is on the wall's face at floor height y0, n points into the wall. The highest top of a part
-- hidden in the wall (under another part, or inside one) between lo and hi studs over y0: its height and part, nil if
-- none. A probe just inside the face casts down: a ray doesn't hit the part it starts in (Roblox's, and the sim's), so
-- it meets the top underneath, as the floor rays do in the hop
function Recipes.joinOf(world, f, n, y0, lo, hi)
	if not (world.overlap and world.ray) then return nil end
	local x = f + n * 0.25
	local tiny = Vector3.new(0.05, 0.05, 0.05)
	local y = y0 + hi
	while y >= y0 + lo - 1e-9 do
		local o = Vector3.new(x.X, y, x.Z)
		if world.overlap(CFrame.new(o), tiny) then
			local h = world.ray(o, Vector3.new(0, -(y - y0 - lo) - 1e-3, 0), 0)
			if h and h.normal.Y > 0.7 and h.pos.Y >= y0 + lo - 1e-6 then return h.pos.Y, h.part end
		end
		y = y - Recipes.HOP_PROBE
	end
	return nil
end

-- the wallhops up the wall ahead of step.p toward step.q: flush against the wall facing it (shift lock), jump, turn
-- the camera when the falling feet reach HOP_ABOVE over the join (Auto Complete times it by the legs, world/auto/drive;
-- the sim by the jump's arc), hold Space, then walk on to the landing. None on a phone (no shift lock) or without a join
function Recipes.wallhops(step, body, world)
	local list = {}
	if step.noLock or not (world.ray and world.overlap) then return list end
	local a = step.from
	local ground = body.ground or 3
	local box = body.box or Vector3.new(2, 2, 1)
	local dir = dirOf(step.p, step.q, flat(step.to.c - a.c))
	-- (the wall: between the takeoff and the landing, or up to HOP_LOOK past the takeoff)
	local look = math.max(Recipes.HOP_LOOK, flat(step.q - step.p).Magnitude + 1)
	local hit = world.ray(step.p + Vector3.new(0, ground, 0), dir * look, 0)
	if not hit or math.abs(hit.normal.Y) > 0.3 or flat(hit.normal).Magnitude < 1e-3 then return Recipes.sidehops(step, body, world) end
	local n = -flat(hit.normal).Unit
	local f = Vector3.new(hit.pos.X, step.p.Y, hit.pos.Z)
	local jv = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local join = Recipes.joinOf(world, f, n, step.p.Y, Recipes.HOP_LOW, jv * jv / (2 * g) + Recipes.HOP_ABOVE)
	if not join then return Recipes.sidehops(step, body, world) end
	local p = Floors.nearest(a, f - n * (box.Z / 2 + 0.05), 0)
	-- (when the falling feet pass HOP_ABOVE over the join; over the jump's top: at the top)
	local h = join + Recipes.HOP_ABOVE - p.Y
	local d = jv * jv - 2 * g * h
	local tf = (d >= 0) and (jv + math.sqrt(d)) / g or jv / g
	local into = Vector3.new(f.X, p.Y, f.Z) + n * 2
	for _, deg in ipairs(Recipes.HOP_FLICK) do
		local flick = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(n)
		local script = {
			{ t = 0, toward = into, tap = true, face = n },
			{ t = tf, toward = into, jump = true, face = flick, hop = join },
			{ t = tf + Recipes.HOP_HOLD, toward = step.q, face = flick },
		}
		list[#list + 1] = { name = "wallhop" .. deg, p = p, aim = step.q, dir = n, run = false, script = script,
			technique = true, hop = join, span = math.min(M.SIM_TIME, tf + 2 * jv / g + M.SIM_SLACK) }
	end
	return list
end

-- (3.35) the sideways wallhops: a wall alongside the way from step.p to step.q with a join running along it. Flush
-- against it facing it (shift lock), jump, walk along it; at each fall with the legs at the join the camera
-- turns to face along the wall (one hop), and HOP_BACK s later back to the wall; 1 .. HOP_CHAIN hops, then on to q.
-- It presses into the wall only on each fall, from HOP_PRESS over the join (see HOP_IN)
function Recipes.sidehops(step, body, world)
	local list = {}
	local a = step.from
	local ground = body.ground or 3
	local box = body.box or Vector3.new(2, 2, 1)
	local dir = dirOf(step.p, step.q, flat(step.to.c - a.c))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local jv = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	for _, sgn in ipairs({ 1, -1 }) do
		local hit = world.ray(step.p + Vector3.new(0, ground, 0), side * sgn * Recipes.HOP_SIDE, 0)
		local nn = hit and flat(hit.normal)
		if hit and math.abs(hit.normal.Y) <= 0.3 and nn.Magnitude > 1e-3 and math.abs(nn.Unit:Dot(dir)) < 0.2 then
			local n = -nn.Unit
			local f = Vector3.new(hit.pos.X, step.p.Y, hit.pos.Z)
			local join = Recipes.joinOf(world, f, n, step.p.Y, Recipes.HOP_LOW, jv * jv / (2 * g) + Recipes.HOP_ABOVE)
			if join then
				local p = Floors.nearest(a, f - n * (box.Z / 2 + 0.05), 0)
				local along = flat(dir - n * dir:Dot(n))
				along = along.Magnitude > 1e-3 and along.Unit or dir
				local move = (along + n * Recipes.HOP_IN).Unit
				local h = join + Recipes.HOP_ABOVE - p.Y
				local d = jv * jv - 2 * g * h
				local tf = (d >= 0) and (jv + math.sqrt(d)) / g or jv / g
				for k = 1, Recipes.HOP_CHAIN do
					local script = { { t = 0, move = along, tap = true, face = n } }
					for i = 1, k do
						local t = tf + (i - 1) * Recipes.HOP_PERIOD
						script[#script + 1] = { t = t - Recipes.HOP_PRESS_LEAD, move = move, face = n, drop = join + Recipes.HOP_PRESS }
						script[#script + 1] = { t = t, move = along, jump = true, face = along, hop = join }
						script[#script + 1] = { t = t + Recipes.HOP_BACK, move = along, face = n }
					end
					script[#script].move, script[#script].toward = nil, step.q
					local last = tf + (k - 1) * Recipes.HOP_PERIOD
					list[#list + 1] = { name = "sidehop" .. k, p = p, aim = step.q, dir = along, run = false, script = script,
						technique = true, hop = join, landIn = Recipes.HOP_LAND, span = math.min(M.SIM_TIME + k * Recipes.HOP_PERIOD, last + 2 * jv / g + M.SIM_SLACK) }
				end
				return list
			end
		end
	end
	return list
end

-- (3.5) a plain jump through a gap no wider than the body, facing it: live the torso caught on a 2 stud window's side
-- every time (the sim's body is WALL_SHRINK slimmer, so it slips through exactly in the middle). The part on its left
-- where both sides are within NARROW of the shoulders, nil when there is room
Recipes.NARROW = 0.05
function Recipes.narrow(r, pts, body, world)
	if r.technique or r.points or r.climb or r.squeeze or r.fromNow or not world.cast then return nil end
	for _, sg in ipairs(r.script) do if sg.face or sg.cam or sg.toward or sg.hop or sg.path then return nil end end
	local g, top = body.ground or 3, body.top or 2
	local size = Vector3.new(0.2, g + top - 0.6, 0.6)
	local reach = (body.box or Vector3.new(2, 2, 1)).X / 2 + Recipes.NARROW - 0.1
	local side = Vector3.new(-r.dir.Z, 0, r.dir.X).Unit * reach
	for i = 1, #pts - 1, 2 do
		local c = pts[i] + Vector3.new(0, (top - g) / 2, 0)
		local cf = CFrame.lookAt(c, c + r.dir)
		local hit = world.cast(cf, size, side)
		if hit and world.cast(cf, size, -side) then
			if i == 1 then return nil end -- (it stands in one already)
			return hit.part
		end
	end
	return nil
end

-- tries the recipes in order until one lands on step.to (at most MAX_SIMS); the first one's miss picks which of the
-- rest can help (a recipe's `when`: a farther-back takeoff only after flying over b, a late jump after falling short or
-- hitting the head...). On success step gets p, script, time, recipe (its name), recipes (the list) and index, and the
-- points are returned
-- (3.43, sense: world/auto/wrapsense's look along the move: a "wrap" or "blocked" runs only the first plain recipe, in
-- case the line's rays met a part the arc clears, then goes round what they met; "blocked" tries no way round)
function Recipes.find(step, body, world, slice, list, sense)
	local sims, miss, blocker = 0, nil, nil
	local round = sense and (sense.kind == "wrap" or sense.kind == "blocked")
	if round and #list > 1 then list = { list[1] } end
	-- (3.43: blocked straight on, clear from a takeoff along the edge: those first, the straight one can't land)
	if sense and sense.kind == "side" then
		local first, rest = {}, {}
		for _, r in ipairs(list) do
			if r.name == "side" then first[#first + 1] = r else rest[#rest + 1] = r end
		end
		for _, r in ipairs(rest) do first[#first + 1] = r end
		list = first
	end
	-- (3.5: one that brushes along a damage brick is a miss, the brick what it hit: the ways round it are tried)
	local function run(r)
		local pts, over, info = Recipes.run(step, r, body, world, slice)
		if pts and pts.graze then
			step.grazed = true
			return nil, over, { wall = true, wallPart = pts.graze }
		end
		return pts, over, info
	end
	local function try(rs, cap)
		cap = cap or Recipes.MAX_SIMS
		for i, r in ipairs(rs) do
			if sims >= cap then return nil end
			local pts, over, info = nil, false, nil
			if r.technique or not miss or not r.when or string.find(" " .. r.when .. " ", " " .. miss .. " ", 1, true) then
				pts, over, info = run(r)
				-- (a takeoff inside something isn't run: it costs no sim and says nothing about the miss)
				local ran = not (info and info.blocked)
				local tightAt = pts and Recipes.narrow(r, pts, body, world)
				if tightAt then pts, info = nil, { wall = true, wallPart = tightAt } end
				if ran then sims = sims + 1 end
				-- (3.37: a thread that clipped a part: its corner nearest it moved out, run again)
				-- (not a truss's: it has 6 ways round each path to try instead)
				if not pts and ran and r.points and not r.climb then
					local tries, cur = 0, r
					while not pts and tries < Recipes.THREAD_RETRIES and sims < cap do
						local hit = info and (info.wallPart or info.ceilingPart)
						cur = hit and Recipes.threadRetry(cur, hit, body) or nil
						if not cur then break end
						tries = tries + 1
						pts, over, info = run(cur)
						sims = sims + 1
					end
					if pts then
						rs = table.clone(rs)
						rs[i], r = cur, cur
						step.retries = tries
					end
				end
				if ran and not miss and not pts then miss = missOf(over, info) end
				if not pts and not blocker and info then blocker = info.wallPart or info.ceilingPart end
			end
			-- (a climb that got onto the truss and still didn't top out: the others won't either; a thread's grab is on its
			-- own side of the truss, and under a block on the truss's top a jump's grab can be close enough in for the head
			-- to meet the block where a walk-in climb passes, 3.38)
			if not pts and r.climb and not r.points and not r.squeeze and not step.truss and info and info.climbed then return nil end
			if pts then
				step.p, step.script, step.time, step.recipe = r.p, r.script, pts.t[#pts], r.name
				step.recipes, step.index, step.technique = rs, i, r.technique == true
				return pts
			end
		end
		return nil
	end
	local pts = try(list)
	-- (3.44: how the plain tries missed and what was hit, for "No way found"'s reason)
	step.miss, step.missPart = miss, blocker
	if not pts and round and not blocker then blocker = sense.blocker end
	-- (3.5: right over the head, or right beside: up, then in, world/auto/upin)
	if not pts and step.upin and Recipes.upin then
		local ups, n = Recipes.upin.find(step, body, world, slice)
		sims = sims + n
		if ups then pts = try(ups, sims + 1) end
	end
	-- (techniques only when nothing plain worked and something was in the way: going round it)
	if not pts and sense and sense.kind == "blocked" and blocker == sense.blocker then
		blocker = nil -- (3.43: too wide to go round in one jump: no thread or wrap is tried)
	end
	if not pts and blocker and step.kind ~= "fall" and not (step.kind == "climb" and step.ladder) and step.kind ~= "hop"
		and blocker ~= step.from.part and blocker ~= step.to.part and not (step.truss and blocker == step.truss.part) then
		-- (3.37: threads between every blocker first, then the wrap round the one that was hit)
		local threads = Recipes.threads(step, body, world, slice)
		pts = try(threads, Recipes.MAX_SIMS - Recipes.WRAP_RESERVE)
		if not pts and step.kind ~= "climb" then pts = try(Recipes.wraps(step, body, blocker, step.noLock)) end
		-- (3.41: then a squeeze, the camera sweeping the body round the poles: world/auto/squeeze; its near misses stay
		-- in the list after the one that made it, for the follower's next tries in the game)
		-- (only when the route asks, after its search (step.squeeze); never without shift lock: a squeeze is the body
		-- facing the camera)
		local squeezy = not pts and Recipes.SQUEEZE and (step.kind == "jump" or step.kind == "climb") and not step.noLock
		if squeezy and not step.squeeze then
			step.squeezable = true -- (3.41: the route search tries it later, if nothing else gets there: world/auto/route)
		elseif squeezy then
			local span = step.kind == "climb" and Recipes.climbSpan(step, body) or (Squeeze.SPAN + 0.6)
			local list, n = Squeeze.search(step, body, world, slice, span, threads)
			sims = sims + (n or 0)
			if list and #list > 0 then
				-- (the ones the search saw get there first, then the closest misses)
				pts = try(list, sims + #list)
				-- (none made it in the sim, the best came within SQUEEZE_NEAR: the route keeps it as a try for the game,
				-- with its own line; the follower goes through the list after a miss)
				if not pts and list[1].score <= Recipes.SQUEEZE_NEAR and list[1].pts then
					local r = list[1]
					pts = list[1].pts
					step.p, step.script, step.time, step.recipe = r.p, r.script, pts.t[#pts], r.name
					step.recipes, step.index, step.technique, step.risky = list, 1, true, true
				end
			end
		end
	end
	step.sims = sims
	return pts
end

-- (3.44, flow) a jump or fall whose landing floor the next move takes off from (a running one, no shift lock): its
-- camera turns toward that move FLOW_LOOK s before the landing, the keys still going its own way, so the follower lands
-- looking along the next move and runs straight into it. Kept only when the sim still lands it (one sim each)
Recipes.FLOW_LOOK = 0.35
Recipes.FLOW_MIN = math.rad(2) -- (a next move this close to the jump's own way needs no turn)
function Recipes.flow(steps, body, world, slice)
	for i = 1, #steps - 1 do
		local a, b = steps[i], steps[i + 1]
		local ra = a.recipes and a.recipes[a.index or 1]
		local rb = b.recipes and b.recipes[b.index or 1]
		if ra and rb and (a.kind == "jump" or a.kind == "fall") and b.kind ~= "walk" and b.from == a.to and rb.run
			and not rb.squeeze and not ra.technique and ra.script and rb.dir then
			local plain = true
			for _, sg in ipairs(ra.script) do
				if sg.face or sg.cam or sg.toward or sg.hop or sg.drop or sg.look or sg.path then plain = false end
			end
			for _, sg in ipairs(rb.script or {}) do if sg.face or sg.side then plain = false end end
			local last = ra.script[#ra.script]
			local way = last.move or ra.dir
			if plain and way and flat(way).Magnitude > 1e-6 then
				local cos = math.clamp(flat(way).Unit:Dot(flat(rb.dir).Unit), -1, 1)
				if math.acos(cos) > Recipes.FLOW_MIN then
					local to, r2 = flat(rb.dir).Unit, ra.flowed
					-- (3.5: worked out once: the search is run again after every jump found)
					if not (r2 and r2.flowTo:Dot(to) > 1 - 1e-9) then
						local script = table.clone(ra.script)
						script[#script + 1] = { t = math.max(last.t + 1e-3, (a.time or 0) - Recipes.FLOW_LOOK), move = last.move, look = to }
						r2 = table.clone(ra)
						r2.script, r2.flowTo, r2.tight = script, to, nil
						local pts = Recipes.run(a, r2, body, world, slice)
						r2.flowPts = pts and not pts.graze and pts or false
						ra.flowed = r2
					end
					if r2.flowPts then
						a.recipes = table.clone(a.recipes)
						a.recipes[a.index or 1] = r2
						a.script, a.points = r2.script, r2.flowPts
					end
				end
			end
		end
	end
end

-- whether a recipe is tight: it misses from a takeoff nudged SLOP studs back or to either side (the follower won't hit the
-- takeoff exactly; 3 sims, once). A technique always is, but (3.5) for one the camera steers: that one comes back onto its way
function Recipes.tight(step, r, body, world, slice)
	if r.tight == nil then
		r.tight = r.technique == true and not (r.steered and r.run)
		local side = Vector3.new(-r.dir.Z, 0, r.dir.X)
		for _, off in ipairs(r.tight and {} or { -r.dir, side, -side }) do
			local nudged = table.clone(r)
			nudged.p = Floors.nearest(step.from, r.p + off * Recipes.SLOP, 0)
			if not Recipes.run(step, nudged, body, world, slice) then r.tight = true break end
		end
	end
	return r.tight
end

-- marks the route's jumps tight or not; falls and walks are never tight
function Recipes.tighten(steps, body, world, slice)
	for _, step in ipairs(steps) do
		local r = step.kind ~= "walk" and step.kind ~= "fall" and step.recipes and step.recipes[step.index]
		step.tight = r and Recipes.tight(step, r, body, world, slice) or false
	end
end

return Recipes
