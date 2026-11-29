-- ================================================================================================
--  TRAJECTORY FORCE  (HappaTAS 3 world, V3.13): one 1/240 s step of Roblox's humanoid forces, towards the targets of
--  the frame (world/trajectory/control). The new speed; the caller moves the body at it (velocity first, then the
--  position: Roblox's order, measured live).
--  * Running / Landed: the horizontal speed closes 62.5 % of the gap to the target a step (MOVE_P 150 x 1/240),
--    within the acceleration limit; the height: below the rest height a spring pushes up (gravity cancelled:
--    3011 x depth - 110.27 x vertical speed, the live landings), otherwise gravity (the floor contact holds the body);
--  * Jumping: the speed along the jump direction is set to the jump speed in one step until a step starts there,
--    which finishes the jump (and falls); Jumping steers nothing sideways;
--  * Freefall: the horizontal speed towards the target within 143; gravity.
--  Force.step(state, ctrl, v, pos, h, g, jv, jumpDir) -> v, jumpFinished
--  Read in Eternal Obbying's Mid2026 era (a replica of Roblox's humanoid); written for HappaTAS, no code of theirs.
-- ================================================================================================
local Force = {}

Force.GAIN = 0.625
Force.KP, Force.KD = 3011, 110.27 -- (live, 28 landings 2026-11-28: Roblox's HIP_P / HIP_D 3000 / 110)

local UP = Vector3.yAxis

Force.CAP_AIR = 143

local function steer(v, ctrl, h, cap)
	local hv = Vector3.new(v.X, 0, v.Z)
	local err = ctrl.desiredVel + ctrl.floorVel - hv
	local m = err.Magnitude
	if m > 1e-9 then hv = hv + err * (math.min(m * Force.GAIN, cap * h) / m) end
	return hv
end

function Force.step(state, ctrl, v, pos, h, g, jv, jumpDir)
	if state == "Jumping" then
		local s = v:Dot(jumpDir)
		if jv - s > 1e-3 then return v + jumpDir * (jv - s), false end
		return v - UP * (g * h), true
	end
	-- (Freefall steers with its own air controller: 143 whatever the floor sensor sees, e.g. just off a bounce pad)
	if ctrl.hold then return v, false end -- (Running off a slope's edge: the velocity kept, see sim.lua)
	local hv = steer(v, ctrl, h, state == "Freefall" and Force.CAP_AIR or ctrl.maxAccel)
	local vy = v.Y
	if (state == "Running" or state == "Landed") and ctrl.desiredAlt < math.huge and pos.Y <= ctrl.desiredAlt + 1e-6 then
		-- (at or below the rest height: the spring with gravity cancelled; at rest it holds the body still)
		vy = vy + (Force.KP * (ctrl.desiredAlt - pos.Y) - Force.KD * vy) * h
	else
		vy = vy - g * h
	end
	return Vector3.new(hv.X, vy, hv.Z), false
end

return Force
