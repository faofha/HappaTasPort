-- ================================================================================================
--  AUTO COMPLETE: CAMPLAN  (TASpectrum world, 3.37, docs/superpowers/specs/2026-12-20-camera-steered-jumps-design.md):
--  the camera's yaw over a move's time, turned the way a person turns it: one smooth start-stop sweep per corner of the
--  path (minimum jerk, s(u) = 10u^3 - 15u^4 + 6u^5: a bell-shaped speed, no overshoot), starting LEAD seconds before
--  the corner, BASE + PER_DEG a degree long, cut short to end before the next corner's sweep starts. A pure function
--  of time, so the sim and the follower read the same yaw at any frame rate.
--  plan = { start, sweeps = { { t0, len, from, delta } } }; yaw = math.atan2(dir.X, dir.Z), CamPlan.dir goes back
-- ================================================================================================
local CamPlan = {}
CamPlan.LEAD = 0.1 -- (seconds the sweep starts before the corner)
CamPlan.BASE = 0.15 -- (seconds of the shortest sweep)
CamPlan.PER_DEG = 0.0055 -- (seconds more a degree: 90 degrees ~ 0.5 s)

local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function shape(u) return u * u * u * (10 - 15 * u + 6 * u * u) end

-- corners = { { t, yaw } }: at move time t the path's next leg starts, heading yaw
function CamPlan.new(startYaw, corners)
	local sweeps, yaw = {}, startYaw
	for i, c in ipairs(corners) do
		local delta = wrap(c.yaw - yaw)
		local t0 = c.t - CamPlan.LEAD
		local len = CamPlan.BASE + CamPlan.PER_DEG * math.deg(math.abs(delta))
		local nx = corners[i + 1]
		if nx then len = math.min(len, math.max(1e-3, nx.t - CamPlan.LEAD - t0)) end
		sweeps[#sweeps + 1] = { t0 = t0, len = len, from = yaw, delta = delta }
		yaw = yaw + delta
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
-- ~0.5 s, its peak ~340 degrees a second), 0 - JITTER longer at random. A turn starts only when the look is DEAD off and
-- stops within DONE; a target that moves to the other side mid-stroke stops it, and the camera holds still HOLD s (no
-- flip-flop). The camera steers here (W / A / S / D go along it), so the sim (world/trajectory/sim) and the pilot
-- (world/auto/pilot) both turn with CamPlan.turn, frame by frame, from the same state: the random lengths come from a
-- seed both take from the move (CamPlan.seedOf), so the played turn is the planned one)
CamPlan.DEAD, CamPlan.DONE = math.rad(2), math.rad(0.3)
CamPlan.STROKE_MIN, CamPlan.STROKE_PER_DEG = 0.15, 0.0055
CamPlan.HOLD = 0.35
CamPlan.JITTER = 0.08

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
	st.D = math.max(CamPlan.STROKE_MIN, CamPlan.STROKE_PER_DEG * math.abs(math.deg(ang))) * (1 + CamPlan.JITTER * rand(st))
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

return CamPlan
