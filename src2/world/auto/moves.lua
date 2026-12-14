-- ================================================================================================
--  AUTO COMPLETE: MOVES  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): how
--  the character gets from one floor (world/auto/floors) to another. A walk crosses touching floors at most STEP_UP
--  apart; a fall walks off an edge onto a lower floor; a jump is a running jump from 1 stud inside the edge. The
--  outlines only say a move might work: Moves.check runs it in the trajectory sim (world/trajectory/sim), so walls,
--  ceilings and the real jump arc decide.
--  step = { kind = "walk" | "jump" | "fall", from, to (floors), p (takeoff on from), q (landing on to), time }
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")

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

-- runs a jump / fall in the sim from standing at step.p; the points up to landing on step.to (and step.time set),
-- nil when it doesn't land there; slice: as Sim.run's (inside a coroutine, gives the frame back). A run that passed
-- over b without landing (a full-speed jump flies ~9 studs, past a small block) is tried once more from farther back
-- on a, aimed at b's middle (step.p moves there when that one lands).
function Moves.check(step, body, world, slice)
	local a, b = step.from, step.to
	local ground = body.ground or 3
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local function try(p)
		local dir = flat(step.q - p)
		if dir.Magnitude < 1e-3 then dir = flat(b.c - a.c) end
		if dir.Magnitude < 1e-3 then dir = Vector3.xAxis end
		dir = dir.Unit
		local st = table.clone(body)
		st.pos = p + Vector3.new(0, ground, 0)
		st.vel = dir * (body.walkSpeed or 16)
		st.cf = CFrame.lookAt(Vector3.zero, dir)
		st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
		st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
		st.floorNormal = a.normal
		st.autoRotate = true
		-- (only as long as a jump to that height can fly, plus some slack: most checks are of moves that miss)
		local rise = step.q.Y - p.Y
		local flight = (v + math.sqrt(math.max(v * v - 2 * g * rise, 0))) / g
		local span = math.min(Moves.SIM_TIME, flight + Moves.SIM_SLACK)
		local pts = Sim.run(st, { move = dir, tap = step.kind == "jump" }, world, { time = span, every = 1 / 60, slice = slice })
		local over = false
		for i = 2, #pts do
			local pt = pts[i]
			if Floors.inside(b, pt, 0) then
				-- (only the landing can be there: the body can't rise through b's top while over b)
				if math.abs(pt.Y - (Floors.heightAt(b, pt.X, pt.Z) + ground)) <= Moves.LAND_TOLERANCE then
					local out = table.create(i)
					out.t = {}
					for k = 1, i do out[k] = pts[k]; out.t[k] = pts.t[k] end
					step.time = pts.t[i]
					return out
				end
				over = true
			end
		end
		return nil, over, dir
	end
	local pts, over, dir = try(step.p)
	if pts or not over then return pts end
	-- (from farther back: the landing a full-speed flight of this rise reaches, on b's middle)
	local mid = Floors.nearest(b, b.c, 0)
	local back = Floors.nearest(a, mid - dir * Moves.reach(body, mid.Y - step.p.Y), Moves.EDGE)
	if flat(back - step.p).Magnitude < 0.25 then return nil end
	pts = try(back)
	if pts then step.p = back end
	return pts
end

return Moves
