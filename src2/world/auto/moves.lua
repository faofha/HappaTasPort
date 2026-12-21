-- ================================================================================================
--  AUTO COMPLETE: MOVES  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): how
--  the character gets from one floor (world/auto/floors) to another. A walk crosses touching floors at most STEP_UP
--  apart; a fall walks off an edge onto a lower floor; a jump is a running jump from 1 stud inside the edge. The
--  outlines only say a move might work: Moves.check runs it in the trajectory sim (world/trajectory/sim), so walls,
--  ceilings and the real jump arc decide.
--  step = { kind = "walk" | "jump" | "fall" | "climb" | "wrap" | "hop" (3.35: a wallhop), from, to (floors), p (takeoff on from), q (landing on
--  to), time }
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")
local Recipes = import("world/auto/recipes")
local WrapSense = import("world/auto/wrapsense")

local Moves = {}
Moves.STEP_UP = 2 -- (studs a walk may step up or down)
Moves.EDGE = 1 -- (studs the takeoff and the landing stay inside an outline)
Moves.SIM_TIME = 3 -- (seconds of sim per check, at most)
Moves.SIM_SLACK = 0.4 -- (seconds of sim past the flight time worked out for the rise)
Moves.LAND_TOLERANCE = 0.5 -- (studs from the floor's rest height that count as standing on it)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- (studs of a rise the jump needn't lift the feet over, 3.27: R6 only needs the torso above the top, the hip spring
-- lifts the body the rest; root at rest = top + ground, torso bottom = root - half the box's height, a quarter stud to
-- spare. Live 8 studs was jumped onto, the feet's top is 7.27)
function Moves.ledge(body)
	local box = body.box or Vector3.new(2, 2, 1)
	return math.max(0, (body.ground or 3) - box.Y / 2 - 0.25)
end

-- horizontal studs a running jump covers landing `rise` studs higher (lower: negative); 0 above the jump's top
function Moves.reach(body, rise)
	if rise > 0 then rise = math.max(0, rise - Moves.ledge(body)) end
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local d = v * v - 2 * g * rise
	if d < 0 then return 0 end
	return (body.walkSpeed or 16) * (v + math.sqrt(d)) / g
end

-- (3.35) the highest rise a wallhop can reach: two jumps (the second from a join at most the jump's top) and the ledge
function Moves.hopRise(body)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	return 2 * v * v / (2 * (body.gravity or 196.2)) + Moves.ledge(body)
end
Moves.HOP_GAP = 1.5 -- (studs between the two outlines at most for a wallhop: the wall is b's side)
Moves.HOP_ALONG = 6 -- (studs along a wall one sideways wallhop adds, about: live ~5.7)
Moves.HOP_CHAIN = Recipes.HOP_CHAIN

-- horizontal studs a walk off an edge covers while falling `drop` studs
function Moves.fallReach(body, drop)
	if drop <= 0 then return 0 end
	return (body.walkSpeed or 16) * math.sqrt(2 * drop / (body.gravity or 196.2))
end

-- the move from floor a to floor b (from = where the character is on a; toward: where it heads on b, the floor's
-- middle when left out), nil when none can work
function Moves.link(a, b, from, body, toward)
	local p = Floors.nearest(a, b.c, Moves.EDGE)
	local q = Floors.nearest(b, p, Moves.EDGE)
	local gap = Floors.gap(a, b)
	local rise = q.Y - p.Y
	-- (3.27: one floor over the other, a block standing on a floor or a platform above it: the takeoff isn't under the
	-- higher one, nor the landing: the takeoff nearest the character, the landing nearest where it heads)
	if gap <= 0 and math.abs(rise) > Moves.STEP_UP then
		local clear = math.max((body.box or Vector3.new(2, 2, 1)).X, (body.box or Vector3.new(2, 2, 1)).Z) / 2 + 0.25
		if rise > 0 then
			p = Floors.outside(a, b, from or a.c, Moves.EDGE, clear)
			if not p then return nil end
			q = Floors.nearest(b, p, Moves.EDGE)
		else
			q = Floors.outside(b, a, toward or b.c, Moves.EDGE, clear)
			if not q then return nil end
			p = Floors.nearest(a, q, Moves.EDGE)
		end
		rise = q.Y - p.Y
	end
	local kind, ladder
	-- (3.27: a ladder of plain parts up to b, when no jump gets there: its lowest rung within reach of a's floor)
	if b.ladders and rise > Moves.STEP_UP and not (Moves.reach(body, rise) > 0 and gap <= Moves.reach(body, rise)) then
		for _, L in ipairs(b.ladders) do
			if L.lo <= p.Y + (body.ground or 3) + 1 and L.y > p.Y + Moves.STEP_UP and Floors.gap(a, L) <= Moves.reach(body, 0) then ladder = L break end
		end
	end
	if b.truss and b.covered then
		return nil -- (3.38: a block stands on its top: nothing lands there, the climb leads to the block, b.onTruss)
	elseif gap <= 0.5 and math.abs(rise) <= Moves.STEP_UP then
		kind = "walk"
	elseif (b.truss or b.onTruss) and rise > Moves.STEP_UP and Floors.gap(a, b.onTruss or b) <= Moves.reach(body, 0) then
		kind = "climb" -- (3.23: walk or jump onto the truss and climb it, however high)
	elseif ladder then
		kind = "climb"
		-- (the takeoff beside the ladder, not under its rungs)
		if Floors.gap(a, ladder) <= 0 then
			local box = body.box or Vector3.new(2, 2, 1)
			p = Floors.outside(a, ladder, from or a.c, Moves.EDGE, math.max(box.X, box.Z) / 2 + 0.25)
			if not p then return nil end
		else
			p = Floors.nearest(a, ladder.c, Moves.EDGE)
		end
		q = Floors.nearest(b, ladder.c, Moves.EDGE)
	elseif rise < -Moves.STEP_UP and gap <= Moves.fallReach(body, -rise) then
		kind = "fall"
	elseif Moves.reach(body, rise) > 0 and gap <= Moves.reach(body, rise) then
		kind = "jump"
	elseif rise > Moves.STEP_UP and rise <= Moves.hopRise(body) and gap <= Moves.HOP_GAP then
		kind = "hop" -- (3.35: up the wall under b, if it has a join: world/auto/recipes Recipes.wallhops)
	elseif rise <= Moves.ledge(body) + Moves.STEP_UP and gap <= Moves.reach(body, math.max(rise, 0)) + Moves.HOP_CHAIN * Moves.HOP_ALONG then
		kind = "hop" -- (3.35: too far for a jump: sideways wallhops along a wall beside the way, if it has a join)
	else
		return nil
	end
	local step = { kind = kind, from = a, to = b, p = p, q = q, time = 0, ladder = ladder,
		truss = (kind == "climb" and not ladder and b.onTruss) or nil }
	if kind == "walk" then step.time = flat(q - p).Magnitude / math.max(body.walkSpeed or 16, 1e-3) end
	return step
end

-- runs a jump / fall in the sim (world/auto/recipes: its variations in turn, until one lands); the points up to
-- landing on step.to, nil when none lands there; step gets the recipe's takeoff, script and time. slice: as Sim.run's
-- (inside a coroutine, gives the frame back)
function Moves.check(step, body, world, slice)
	if step.kind == "climb" then return Recipes.find(step, body, world, slice, Recipes.climb(step, body)) end
	if step.kind == "hop" then return Recipes.find(step, body, world, slice, Recipes.wallhops(step, body, world)) end
	-- (3.43: what the line of the move meets, before any sim: world/auto/wrapsense)
	local rise = step.q.Y - step.p.Y
	local reach = step.kind == "fall" and Moves.fallReach(body, -rise) + flat(step.q - step.p).Magnitude
		or Moves.reach(body, rise)
	local sense = WrapSense.check(step, body, world, reach)
	step.sense = sense.kind
	return Recipes.find(step, body, world, slice, Recipes.plain(step, body), sense)
end

Recipes.bind(Moves)

return Moves
