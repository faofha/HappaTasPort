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

-- ------------------------------------------------------------------------------------------------ 3.43: the spring
-- (the camera everywhere else: walking, the run-in, lining up, a jump's air steering without shift lock. The idea comes
-- from the FeinOS navigator (MIT licence): a hand on a mouse speeds up smoothly, slows down before the target and never
-- overshoots. Written here as a critically damped spring on the yaw, solved exactly for each frame (the same at 60 or 240
-- FPS), the error it pulls with softened past REACH (a 150 degree turn isn't pulled 2.5 x harder than a 60 degree one)
-- and its speed softly held under SPIN. The camera steers here (W / A / S / D go along it), so the sim (world/trajectory/sim)
-- and the pilot (world/auto/pilot) both turn with CamPlan.spring, frame by frame, from the same yaw and speed)
-- (The spring's shape (the error softened with tanh, the speed held under a cap with tanh) follows the FeinOS
-- navigator's camera turn, used under its licence:
--   MIT License. Copyright (c) 2025-2026 feinOS
--   Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
--   documentation files (the "Software"), to deal in the Software without restriction, including without limitation
--   the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
--   permit persons to whom the Software is furnished to do so, subject to the following conditions:
--   The above copyright notice and this permission notice shall be included in all copies or substantial portions of
--   the Software.
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO
--   THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
--   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
--   TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
--   SOFTWARE.)
-- (FeinOS's camera only looks (10, 1.2): here the camera steers, so it pulls harder: within 3 degrees after ~0.12 s
-- for a 10 degree turn, ~0.21 s for 30, ~0.38 s for 90, ~0.58 s for 180, at most ~390 - 490 degrees a second)
CamPlan.RATE = 22 -- (1/s: how fast the spring pulls)
CamPlan.REACH = 2.5 -- (radians: the error the pull counts at most, softly)
CamPlan.SPIN = 9 -- (radians a second the camera turns at most, softly: ~515 degrees a second)
CamPlan.REST = 1e-4 -- (radians and radians a second: closer and slower than this is on the target)

local function tanh(x)
	if x > 20 then return 1 elseif x < -20 then return -1 end
	local e = math.exp(2 * x)
	return (e - 1) / (e + 1)
end

-- a new spring state looking along yaw, still
function CamPlan.newSpring(yaw) return { yaw = yaw or 0, spin = 0 } end

CamPlan.STEP = 1 / 240 -- (a frame is worked out in steps this long at most, so 60 and 240 FPS turn alike)

-- one step of the spring
local function springStep(st, targetYaw, dt)
	local err = wrap(targetYaw - st.yaw)
	if math.abs(err) < CamPlan.REST and math.abs(st.spin) < CamPlan.REST then
		st.yaw, st.spin = targetYaw, 0
		return st.yaw
	end
	-- (x: where the camera is seen from the target, softened; v: its speed. x(t) = (x0 + c t) e^(-w t), c = v0 + w x0)
	local w = CamPlan.RATE
	local x0 = -CamPlan.REACH * tanh(err / CamPlan.REACH)
	local v0 = st.spin
	local k = math.exp(-w * dt)
	local c = v0 + w * x0
	local x1 = (x0 + c * dt) * k
	local v1 = (v0 - w * c * dt) * k
	local turn = x1 - x0
	local cap = CamPlan.SPIN * dt
	if turn > cap then turn = cap elseif turn < -cap then turn = -cap end
	-- (never past the target: a spring that started fast the other way could swing over it)
	if (err > 0 and turn > err) or (err < 0 and turn < err) then turn, v1 = err, 0 end
	st.yaw = wrap(st.yaw + turn)
	st.spin = CamPlan.SPIN * tanh(v1 / CamPlan.SPIN)
	return st.yaw
end

-- one frame (dt s) of the spring toward targetYaw: changes st (yaw, spin), returns the new yaw
function CamPlan.spring(st, targetYaw, dt)
	if not targetYaw or not dt or dt <= 0 then return st.yaw end
	local k = math.max(1, math.ceil(dt / CamPlan.STEP - 1e-6))
	for _ = 1, k do springStep(st, targetYaw, dt / k) end
	return st.yaw
end

return CamPlan
