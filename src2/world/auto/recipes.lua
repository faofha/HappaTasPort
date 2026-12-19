-- ================================================================================================
--  AUTO COMPLETE: RECIPES  (TASpectrum world, 3.23, docs/superpowers/specs/2026-12-14-auto-complete-design.md): a
--  move is a short timed script of keys (world/trajectory/sim's input.script): when Space is pressed, which way the
--  character walks, when W is let go. Recipes.plain lists the variations of a jump or fall between two floors, in the
--  order they are tried: the takeoff nearest the landing, farther back (a small landing a full-speed jump flies past),
--  1.5 and 3 studs to each side along the edge, a standing jump, a late jump off the edge (coyote time: a slab over
--  the edge), letting go of W in the air (short hops). Recipes.find runs them in the sim until one lands; the route
--  keeps its script, which the follower will play. A jump of the finished route is tight when it misses from a takeoff
--  nudged half a stud (Recipes.tighten): the follower lines up before those only.
--  recipe = { name, p (takeoff on step.from), aim (the landing aimed at), run (a running start), script }
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")

local Recipes = {}
Recipes.MAX_SIMS = 24 -- (sims per move at most, every tier together)
Recipes.SLOP = 0.5 -- (studs the takeoff is nudged to see whether a jump is tight)
Recipes.SIDES = { 1.5, -1.5, 3, -3 } -- (studs along the edge from the nearest takeoff)
Recipes.LATE = { 0.1, 0.18 } -- (seconds after the start a late jump taps Space: past a slab over the edge, in coyote time)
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
	if flat(back - step.p).Magnitude >= 0.25 then add("back", back, mid, { when = "over" }) end
	local side = Vector3.new(-base.Z, 0, base.X)
	for _, k in ipairs(Recipes.SIDES) do
		local p = Floors.nearest(a, step.p + side * k, M.EDGE)
		if flat(p - step.p).Magnitude >= 0.25 then add("side", p, Floors.nearest(b, p, M.EDGE), { when = "wall ceiling over" }) end
	end
	if jump then
		add("stand", step.p, step.q, { stand = true, when = "over ceiling" })
		for _, t in ipairs(Recipes.LATE) do add("late" .. t, step.p, step.q, { late = t, when = "short ceiling wall" }) end
		for _, t in ipairs(Recipes.LET_GO) do add("let" .. t, step.p, step.q, { letGo = t, when = "over ceiling" }) end
	end
	return list
end

-- runs one recipe in the sim; the points up to landing on step.to (nil when it doesn't land there), whether the
-- run passed over b, and the sim's info
function Recipes.run(step, r, body, world, slice)
	local a, b = step.from, step.to
	local ground = body.ground or 3
	local st = table.clone(body)
	st.pos = r.p + Vector3.new(0, ground, 0)
	st.vel = r.run and r.dir * (body.walkSpeed or 16) or Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, r.dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = a.normal
	st.autoRotate = true
	-- (a takeoff where the body would stand inside something: the sim's casts don't see what they start in)
	if world.overlap then
		local box = body.box or Vector3.new(2, 2, 1)
		local face = (r.script[1] and r.script[1].face) and flat(r.script[1].face).Unit or r.dir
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
	local pts, info = Sim.run(st, { script = r.script }, world, { time = span, every = 1 / 60, slice = slice })
	local over = false
	for i = 2, #pts do
		local pt = pts[i]
		if Floors.inside(b, pt, 0) then
			-- (only the landing can be there: the body can't rise through b's top while over b)
			local rest = Floors.heightAt(b, pt.X, pt.Z) + ground
			if math.abs(pt.Y - rest) <= M.LAND_TOLERANCE then
				local out = table.create(i)
				out.t = {}
				for k = 1, i do out[k] = pts[k]; out.t[k] = pts.t[k] end
				return out, true, info
			end
			-- (above b's top: it flew over; below it, it hit b's side and slid down)
			if pt.Y > rest then over = true end
		end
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
	local mid = Vector3.new(b.c.X, step.p.Y, b.c.Z)
	local list = {}
	local rise = b.y - step.p.Y
	local span = math.min(Recipes.CLIMB_MAX, rise / (Sim.CLIMB_K * ws) + 0.6 + 1)
	local base = dirOf(step.p, mid, flat(b.c - a.c))
	local side = Vector3.new(-base.Z, 0, base.X)
	for _, k in ipairs({ 0, 1.5, -1.5 }) do
		local p = Floors.nearest(a, step.p + side * k, M.EDGE)
		local gap = flat(mid - p).Magnitude - (math.max(b.hu, b.hv) + 0.5)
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

-- the ways round `blocker` (the part a plain run of this move hit): past its corners on either side, from takeoffs
-- along a's edge, the body facing its way or side on with shift lock (a narrow gap). Shortest first
function Recipes.wraps(step, body, blocker, noLock)
	local a, b = step.from, step.to
	local base = dirOf(step.p, step.q, flat(b.c - a.c))
	local perp = Vector3.new(-base.Z, 0, base.X)
	local cs, centre = corners(blocker, base)
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	local list = {}
	for _, side in ipairs({ 1, -1 }) do
		for _, lock in ipairs(noLock and { false } or { false, true }) do
			local clr = lock and Recipes.CLEAR_LOCK or Recipes.CLEAR
			local way = {}
			for _, k in ipairs(cs) do
				if (k.pos - centre):Dot(perp) * side > 1e-6 then way[#way + 1] = k.pos + k.out * clr end
			end
			table.sort(way, function(x, y) return x:Dot(base) < y:Dot(base) end)
			if #way > 0 then
				local first = Floors.nearest(a, way[1], M.EDGE)
				for _, k in ipairs(Recipes.WRAP_SIDES) do
					local p = Floors.nearest(a, first + base * k, M.EDGE)
					local aim = Floors.nearest(b, way[#way], M.EDGE)
					local face = lock and (perp * -side) or nil
					local script, at, len = {}, flat(p), 0
					for i, w in ipairs(way) do
						script[i] = { t = len / ws, toward = Vector3.new(w.X, p.Y, w.Z), tap = i == 1 or nil, face = face }
						len = len + (flat(w) - at).Magnitude
						at = flat(w)
					end
					script[#script + 1] = { t = len / ws, toward = aim, face = face }
					len = len + (flat(aim) - at).Magnitude
					-- (no farther than a running jump flies, a stud to spare)
					if len <= M.reach(body, aim.Y - p.Y) + 1 then
						list[#list + 1] = { name = lock and "wrap lock" or "wrap", p = p, aim = aim, dir = dirOf(p, way[1], base),
							run = true, script = script, technique = true, lock = lock, len = len }
					end
				end
			end
		end
	end
	-- (shortest first, but every plain wrap before the shift-lock ones: shift lock only when nothing else fits)
	table.sort(list, function(x, y)
		if x.lock ~= y.lock then return not x.lock end
		return x.len < y.len
	end)
	return list
end

-- tries the recipes in order until one lands on step.to (at most MAX_SIMS); the first one's miss picks which of the
-- rest can help (a recipe's `when`: a farther-back takeoff only after flying over b, a late jump after falling short or
-- hitting the head...). On success step gets p, script, time, recipe (its name), recipes (the list) and index, and the
-- points are returned
function Recipes.find(step, body, world, slice, list)
	local sims, miss, blocker = 0, nil, nil
	local function try(rs)
		for i, r in ipairs(rs) do
			if sims >= Recipes.MAX_SIMS then return nil end
			local pts, over, info = nil, false, nil
			if r.technique or not miss or not r.when or string.find(" " .. r.when .. " ", " " .. miss .. " ", 1, true) then
				pts, over, info = Recipes.run(step, r, body, world, slice)
				-- (a takeoff inside something isn't run: it costs no sim and says nothing about the miss)
				local ran = not (info and info.blocked)
				if ran then sims = sims + 1 end
				if ran and not miss and not pts then miss = missOf(over, info) end
				if not pts and not blocker and info then blocker = info.wallPart or info.ceilingPart end
			end
			-- (a climb that got onto the truss and still didn't top out: the others won't either)
			if not pts and r.climb and info and info.climbed then return nil end
			if pts then
				step.p, step.script, step.time, step.recipe = r.p, r.script, pts.t[#pts], r.name
				step.recipes, step.index, step.technique = rs, i, r.technique == true
				return pts
			end
		end
		return nil
	end
	local pts = try(list)
	-- (techniques only when nothing plain worked and something was in the way: going round it)
	if not pts and blocker and step.kind ~= "fall" and step.kind ~= "climb" and blocker ~= step.from.part and blocker ~= step.to.part then
		pts = try(Recipes.wraps(step, body, blocker, step.noLock))
	end
	step.sims = sims
	return pts
end

-- marks the route's jumps tight or not: tight when the recipe used misses from a takeoff nudged SLOP studs back or to
-- either side (the follower won't hit the takeoff exactly; 3 sims a jump); falls and walks are never tight
function Recipes.tighten(steps, body, world, slice)
	for _, step in ipairs(steps) do
		step.tight = false
		local r = step.kind ~= "walk" and step.kind ~= "fall" and step.recipes and step.recipes[step.index]
		if r and r.technique then
			step.tight = true -- (a technique always lines up first)
		elseif r then
			local side = Vector3.new(-r.dir.Z, 0, r.dir.X)
			for _, off in ipairs({ -r.dir, side, -side }) do
				local p = Floors.nearest(step.from, r.p + off * Recipes.SLOP, 0)
				local nudged = { name = r.name, p = p, aim = r.aim, dir = r.dir, run = r.run, script = r.script, span = r.span }
				if not Recipes.run(step, nudged, body, world, slice) then step.tight = true break end
			end
		end
	end
end

return Recipes
