-- ================================================================================================
--  AUTO COMPLETE: MOVES  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): how
--  the character gets from one floor (world/auto/floors) to another. A walk crosses touching floors at most STEP_UP
--  apart; a fall walks off an edge onto a lower floor; a jump is a running jump from 1 stud inside the edge. The
--  outlines only say a move might work: Moves.check runs it in the trajectory sim (world/trajectory/sim), so walls,
--  ceilings and the real jump arc decide.
--  step = { kind = "walk" | "jump" | "fall" | "climb" | "wrap", from, to (floors), p (takeoff on from), q (landing on
--  to), time }
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")
local Recipes = import("world/auto/recipes")

local Moves = {}
Moves.STEP_UP = 2 -- (studs a walk may step up or down)
Moves.EDGE = 1 -- (studs the takeoff and the landing stay inside an outline)
Moves.SIM_TIME = 3 -- (seconds of sim per check, at most)
Moves.SIM_SLACK = 0.4 -- (seconds of sim past the flight time worked out for the rise)
Moves.LAND_TOLERANCE = 0.5 -- (studs from the floor's rest height that count as standing on it)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- horizontal studs a running jump covers landing `rise` studs higher (lower: negative); 0 above the jump's top
function Moves.reach(body, rise)
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local d = v * v - 2 * g * rise
	if d < 0 then return 0 end
	return (body.walkSpeed or 16) * (v + math.sqrt(d)) / g
end

-- horizontal studs a walk off an edge covers while falling `drop` studs
function Moves.fallReach(body, drop)
	if drop <= 0 then return 0 end
	return (body.walkSpeed or 16) * math.sqrt(2 * drop / (body.gravity or 196.2))
end

-- the move from floor a to floor b (from = where the character is on a), nil when none can work
function Moves.link(a, b, from, body)
	local p = Floors.nearest(a, b.c, Moves.EDGE)
	local q = Floors.nearest(b, p, Moves.EDGE)
	local gap = Floors.gap(a, b)
	local rise = q.Y - p.Y
	local kind
	if gap <= 0.5 and math.abs(rise) <= Moves.STEP_UP then
		kind = "walk"
	elseif b.truss and rise > Moves.STEP_UP and gap <= Moves.reach(body, 0) then
		kind = "climb" -- (3.23: walk or jump onto the truss and climb it, however high)
	elseif rise < -Moves.STEP_UP and gap <= Moves.fallReach(body, -rise) then
		kind = "fall"
	elseif Moves.reach(body, rise) > 0 and gap <= Moves.reach(body, rise) then
		kind = "jump"
	else
		return nil
	end
	local step = { kind = kind, from = a, to = b, p = p, q = q, time = 0 }
	if kind == "walk" then step.time = flat(q - p).Magnitude / math.max(body.walkSpeed or 16, 1e-3) end
	return step
end

-- runs a jump / fall in the sim (world/auto/recipes: its variations in turn, until one lands); the points up to
-- landing on step.to, nil when none lands there; step gets the recipe's takeoff, script and time. slice: as Sim.run's
-- (inside a coroutine, gives the frame back)
function Moves.check(step, body, world, slice)
	if step.kind == "climb" then return Recipes.find(step, body, world, slice, Recipes.climb(step, body)) end
	return Recipes.find(step, body, world, slice, Recipes.plain(step, body))
end

Recipes.bind(Moves)

return Moves
