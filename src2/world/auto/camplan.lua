-- ================================================================================================
--  AUTO COMPLETE: CAMPLAN  (TASpectrum world, 3.37, docs/superpowers/specs/2026-12-20-camera-steered-jumps-design.md):
--  the camera's yaw over a move's time, turned the way a person turns it: one smooth start-stop sweep per corner of the
--  path (minimum jerk, s(u) = 10u^3 - 15u^4 + 6u^5: a bell-shaped speed, no overshoot), starting LEAD seconds before
--  the corner, BASE + PER_DEG a degree long, cut short to end before the next corner's sweep starts, to SHORTEST of that
--  at most (3.5: the next one waits: no snap). A pure function of time, so the sim and the follower read the same yaw at any
--  frame rate.
--  plan = { start, sweeps = { { t0, len, from, delta } } }; yaw = math.atan2(dir.X, dir.Z), CamPlan.dir goes back
-- ================================================================================================
local Force = import("world/trajectory/force")

local CamPlan = {}
CamPlan.LEAD = 0.1 -- (seconds the sweep starts before the corner)
-- (3.5: as long as a player's own on a 250 s run: 3 - 10 degrees 0.11 s, 10 - 30 0.18, 30 - 60 0.27, 60 - 120 0.35, more 0.57)
CamPlan.BASE = 0.12 -- (seconds of the shortest sweep)
CamPlan.PER_DEG = 0.0025 -- (seconds more a degree: 90 degrees ~ 0.35 s)
CamPlan.SHORTEST = 0.6

local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function shape(u) return u * u * u * (10 - 15 * u + 6 * u * u) end

-- corners = { { t, yaw } }: at move time t the path's next leg starts, heading yaw
function CamPlan.new(startYaw, corners)
	local sweeps, yaw, free = {}, startYaw, -math.huge
	for i, c in ipairs(corners) do
		local delta = wrap(c.yaw - yaw)
		local t0 = math.max(c.t - CamPlan.LEAD, free)
		local len = CamPlan.BASE + CamPlan.PER_DEG * math.deg(math.abs(delta))
		local nx = corners[i + 1]
		if nx then len = math.min(len, math.max(len * CamPlan.SHORTEST, nx.t - CamPlan.LEAD - t0)) end
		sweeps[#sweeps + 1] = { t0 = t0, len = len, from = yaw, delta = delta }
		yaw, free = yaw + delta, t0 + len
	end
	return { start = startYaw, sweeps = sweeps }
end

-- the camera's yaw at move time t
function CamPlan.yaw(plan, t)
	local yaw = plan.start
	for _, s in ipairs(plan.sweeps) do
		if t <= s.t0 then return yaw end
		if t < s.t0 + s.len then return s.from + s.delta * shape((t - s.t0) / s.len) end
		yaw = s.from + s.delta
	end
	return yaw
end

-- the flat look direction of a yaw
function CamPlan.dir(yaw) return Vector3.new(math.sin(yaw), 0, math.cos(yaw)) end

-- the yaw of a flat direction (nil for none)
function CamPlan.yawOf(v)
	if not v or Vector3.new(v.X, 0, v.Z).Magnitude < 1e-6 then return nil end
	return math.atan2(v.X, v.Z)
end

-- ------------------------------------------------------------------------------------------------ 3.44: the stroke
-- (the camera everywhere else: walking, the run-in, lining up, a jump's air steering without shift lock, turned the way a
-- hand turns a mouse: each turn is one stroke with a bell-shaped speed (minimum jerk, as the sweeps above: it starts and
-- stops smoothly, no fixed-speed plateau, never past the target), STROKE_MIN + STROKE_PER_DEG a degree long (90 degrees
-- ~0.35 s, its peak ~490 degrees a second), 0 - JITTER longer at random. A turn starts only when the look is DEAD off and
-- stops within DONE; a target that moves to the other side mid-stroke stops it, and the camera holds still HOLD s (no
-- flip-flop). The camera steers here (W / A / S / D go along it), so the sim (world/trajectory/sim) and the pilot
-- (world/auto/pilot) both turn with CamPlan.turn, frame by frame, from the same state: the random lengths come from a
-- seed both take from the move (CamPlan.seedOf), so the played turn is the planned one)
CamPlan.DEAD, CamPlan.DONE = math.rad(2), math.rad(0.3)
CamPlan.STROKE_MIN, CamPlan.STROKE_PER_DEG = CamPlan.BASE, CamPlan.PER_DEG
CamPlan.HOLD = 0.35
CamPlan.JITTER = 0.15

-- a new turn state looking along yaw, still; seed: the random stroke lengths (1 .. 2^31 - 2)
function CamPlan.newTurn(yaw, seed)
	return { yaw = yaw or 0, turning = false, hold = 0, seed = seed or 12345, A0 = 0, D = 0, tS = 0, pPrev = 0 }
end

-- a move's seed: from its takeoff, so the planner and the follower draw the same stroke lengths
function CamPlan.seedOf(p)
	if not p then return 12345 end
	local n = math.floor(math.abs(p.X) * 7919 + math.abs(p.Y) * 31 + math.abs(p.Z) * 104729) % 2147483646
	return n + 1
end

local function rand(st)
	st.seed = (st.seed * 16807) % 2147483647
	return st.seed / 2147483647
end

local function begin(st, ang)
	st.A0 = ang
	st.D = (CamPlan.STROKE_MIN + CamPlan.STROKE_PER_DEG * math.abs(math.deg(ang))) * (1 + CamPlan.JITTER * rand(st))
	st.tS, st.pPrev = 0, 0
end

-- one frame (dt s) of the camera toward targetYaw (exact: lined up to within DONE, no dead zone): changes st, returns
-- the new yaw
function CamPlan.turn(st, targetYaw, dt, exact)
	if not targetYaw or not dt or dt <= 0 then return st.yaw end
	local ang = wrap(targetYaw - st.yaw)
	if st.turning then
		if math.abs(ang) < CamPlan.DONE then st.turning = false return st.yaw end
		if ang * st.A0 < 0 then st.turning, st.hold = false, CamPlan.HOLD return st.yaw end
		if st.tS >= st.D then begin(st, ang) end -- (the stroke ended short: one more, from here)
	else
		if st.hold > 0 then st.hold = st.hold - dt return st.yaw end
		if math.abs(ang) < (exact and CamPlan.DONE or CamPlan.DEAD) then return st.yaw end
		st.turning = true
		begin(st, ang)
	end
	st.tS = st.tS + dt
	local p = shape(math.min(1, st.tS / st.D))
	local step = st.A0 * (p - st.pPrev)
	st.pPrev = p
	if math.abs(step) > math.abs(ang) then step = ang end
	st.yaw = wrap(st.yaw + step)
	return st.yaw
end

-- ------------------------------------------------------------------------------------------------ 3.5: steering
-- (a curved jump the way players make it, measured on a player's run up a tower: shift lock on, one key held all the way
-- (D mostly, A round the left of something, W) and the camera steers: it looks where the path goes LOOK studs further on,
-- the key's quarter turn beside that. It follows TAU s behind, starting and stopping smoothly (a critically damped
-- spring), at most RATE a second. From where the body is, not by the clock: one that is off the path comes back onto it.
-- The sim, the quick flight and the follower all steer with this)
CamPlan.LOOK, CamPlan.TAU, CamPlan.RATE = 2, 0.05, math.rad(720)
-- (a line wound between walls (world/auto/weave): two studs ahead cuts its corners. Of 28 such lines of two jumps none landed that
-- way; with these 23, 14 of them with the body as wide as it really is)
CamPlan.GUIDED = { 0.008, CamPlan.RATE, 1.3 } -- (as WOUND, for a line with path.at)
CamPlan.LEG_LEAD = 0.75 -- (the share of a leg after which the next one's way counts)
CamPlan.OFF, CamPlan.AWAY, CamPlan.OFF_MOST = 0.6, 0.06, 0.8 -- (radians for each stud off the line, for each stud/s away from it, at most)
CamPlan.WOUND = { 0.02, CamPlan.RATE, 1.3 }
CamPlan.REST = 0.15 -- (studs from the point it stops at that are close enough)

-- whether the keys toward a point `left` studs off go on being held, the body moving v studs a second toward it: they are
-- let go where it glides there by itself, and pressed again only when it stands short of it. st: { } kept by the caller
function CamPlan.holds(st, left, v)
	if st.rest then
		st.rest = v >= 1 or left <= CamPlan.REST
	else
		st.rest = left <= math.max(CamPlan.REST / 2, v > 0 and v * v / (2 * Force.CAP_AIR) or 0)
	end
	return not st.rest
end

-- the keys (W, A, S, D) of a side: 1 = D, -1 = A, 0 = W, and two held between them: 0.5 = W + D, -0.5 = W + A, 1.5 = S + D,
-- -1.5 = S + A, 2 = S (what gets a body round a pole's corner with no room beside it: turned half to the way it rolls round it)
function CamPlan.keys(side)
	local k = math.abs(side)
	return k <= 0.5, side < 0 and k < 2, k >= 1.5, side > 0 and k < 2
end

-- path: points from the takeoff to the landing (seen from above, no two on the same spot); side: the key, 1 = D, -1 = A,
-- 0 = W, CamPlan.keys; yaw: where the camera looks at the start (left out: where the path wants it)
-- flick: seconds behind, the most it turns a second and the studs ahead while it does (left out: TAU, RATE, LOOK): off a truss the body has to be side
-- on in a tenth of a second
function CamPlan.newSteer(path, side, yaw, flick)
	return { path = path, turn = side * math.pi / 2, leg = 1, yaw = yaw, v = 0, flick = flick }
end

-- one frame (dt s) with the body at (x, z), moving at (vx, vz): changes st, returns the camera's yaw and whether the key is
-- held (let go so that it stops at the path's end)
-- (side, on: the leg's: another key turns the camera over to it; on: the keys stay held past the path's end, and while the camera
-- is still on its way it is the ones nearest the way to go: from A over W + A to W as it swings round onto a truss. A key changed
-- at once sent the body 90 degrees off its way). Returns the side to press too
function CamPlan.steer(st, x, z, dt, vx, vz, side, on, kept)
	if side then st.turn = side * math.pi / 2 end
	local pts = st.path
	local last = #pts - 1
	local ux, uz, len, along
	while true do -- (the leg the body is on: the next one once it has passed the corner)
		local a, b = pts[st.leg], pts[st.leg + 1]
		ux, uz = b.X - a.X, b.Z - a.Z
		len = math.sqrt(ux * ux + uz * uz)
		ux, uz = ux / len, uz / len
		along = (x - a.X) * ux + (z - a.Z) * uz
		if along < len or st.leg >= last then break end
		st.leg = st.leg + 1
	end
	local lx, lz = ux, uz
	local held = on or st.leg < last or CamPlan.holds(st, len - along, vx * ux + vz * uz)
	-- (LOOK studs further along the path, straight on past its end)
	local k, ahead = st.leg, math.max(along, 0) + (st.flick and st.flick[3] or CamPlan.LOOK)
	while ahead > len and k < last do
		ahead, k = ahead - len, k + 1
		local a, b = pts[k], pts[k + 1]
		ux, uz = b.X - a.X, b.Z - a.Z
		len = math.sqrt(ux * ux + uz * uz)
		ux, uz = ux / len, uz / len
	end
	local want
	-- (path.at: the way to walk along each of its legs, worked out with the body's own speed (world/auto/weave). In the air a
	-- body turns slowly, so where it walks is not where it goes: toward a point ahead it swung wide of every corner. What it is off the
	-- line, and how fast it leaves it, is steered against)
	local lead = pts.at and math.min(#pts.at, st.leg + (along > len * CamPlan.LEG_LEAD and 1 or 0))
	if pts.at and pts.at[st.leg] then
		local off, away = (x - pts[st.leg].X) * lz - (z - pts[st.leg].Z) * lx, vx * lz - vz * lx
		-- (kept: off the edge, not jumped yet: the walk goes on as it was whatever the camera does, and all steering did there
		-- was turn a shoulder into the wall it was to pass: live 8 degrees for 0.05 studs, and it hit the corner)
		want = pts.at[lead] - (kept and 0 or math.clamp(CamPlan.OFF * off + CamPlan.AWAY * away, -CamPlan.OFF_MOST, CamPlan.OFF_MOST)) + st.turn
	else
		want = math.atan2(pts[k].X + ux * ahead - x, pts[k].Z + uz * ahead - z) + st.turn
	end
	if not st.yaw then st.yaw = wrap(want) end
	local e = wrap(want - st.yaw)
	local w = 2 / (st.flick and st.flick[1] or CamPlan.TAU)
	local c, ex, most = st.v - w * e, math.exp(-w * dt), st.flick and st.flick[2] or CamPlan.RATE
	st.yaw = wrap(st.yaw + math.clamp((c * dt - e) * ex + e, -most * dt, most * dt))
	st.v = math.clamp((st.v - w * c * dt) * ex, -most, most)
	local key = side
	if on and side then
		key = math.clamp(math.floor((side + wrap(st.yaw - want) / (math.pi / 2)) * 2 + 0.5) / 2, -2, 2)
	end
	return st.yaw, held, key
end

-- ------------------------------------------------------------------------------------------------ 3.5: the pitch
-- (a hand that moves the mouse sideways moves it in an arc: on a player's run up a tower the camera went up or down 0.057
-- degrees for each degree it turned (345 turns), never level, and came back to where it was over the next turns (ARC_BACK).
-- The pitch changes nothing about where the character goes)
CamPlan.ARC, CamPlan.ARC_BACK = -0.057, math.rad(120)
-- off: how far the pitch is off its own (radians); turned: how far the camera turned this frame. The new off
function CamPlan.arc(off, turned) return off * math.exp(-math.abs(turned) / CamPlan.ARC_BACK) + turned * CamPlan.ARC end

-- where the camera looks at the path's start
function CamPlan.steerYaw(path, side) return (CamPlan.steer(CamPlan.newSteer(path, side), path[1].X, path[1].Z, 0, 0, 0)) end

return CamPlan
