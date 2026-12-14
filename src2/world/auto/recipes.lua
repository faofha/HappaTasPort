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
	-- (only as long as a jump to that height can fly, plus some slack: most checks are of moves that miss)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local rise = r.aim.Y - r.p.Y
	local flight = (v + math.sqrt(math.max(v * v - 2 * g * rise, 0))) / g
	local lead = r.script[#r.script].t
	local span = math.min(M.SIM_TIME, flight + M.SIM_SLACK + lead)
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

-- tries the recipes in order until one lands on step.to (at most MAX_SIMS); the first one's miss picks which of the
-- rest can help (a recipe's `when`: a farther-back takeoff only after flying over b, a late jump after falling short or
-- hitting the head...). On success step gets p, script, time, recipe (its name), recipes (the list) and index, and the
-- points are returned
function Recipes.find(step, body, world, slice, list)
	local sims, miss = 0, nil
	for i, r in ipairs(list) do
		if sims >= Recipes.MAX_SIMS then break end
		local pts, over, info = nil, false, nil
		if not miss or not r.when or string.find(" " .. r.when .. " ", " " .. miss .. " ", 1, true) then
			sims = sims + 1
			pts, over, info = Recipes.run(step, r, body, world, slice)
			if not miss and not pts then miss = missOf(over, info) end
		end
		if pts then
			step.p, step.script, step.time, step.recipe = r.p, r.script, pts.t[#pts], r.name
			step.recipes, step.index = list, i
			return pts
		end
	end
	return nil
end

-- marks the route's jumps tight or not: tight when the recipe used misses from a takeoff nudged SLOP studs back or to
-- either side (the follower won't hit the takeoff exactly; 3 sims a jump); falls and walks are never tight
function Recipes.tighten(steps, body, world, slice)
	for _, step in ipairs(steps) do
		step.tight = false
		local r = step.kind == "jump" and step.recipes and step.recipes[step.index]
		if r then
			local side = Vector3.new(-r.dir.Z, 0, r.dir.X)
			for _, off in ipairs({ -r.dir, side, -side }) do
				local p = Floors.nearest(step.from, r.p + off * Recipes.SLOP, 0)
				local nudged = { name = r.name, p = p, aim = r.aim, dir = r.dir, run = r.run, script = r.script }
				if not Recipes.run(step, nudged, body, world, slice) then step.tight = true break end
			end
		end
	end
end

return Recipes
