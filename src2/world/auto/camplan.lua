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

return CamPlan
