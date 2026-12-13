-- ================================================================================================
--  TRAJECTORY FORCE  (TASpectrum world, V3.13): one 1/240 s step of Roblox's humanoid forces, towards the targets of
--  the frame (world/trajectory/control). The new speed; the caller moves the body at it (velocity first, then the
--  position: Roblox's order, measured live).
--  * Running / Landed: the horizontal speed closes 62.5 % of the gap to the target a step (MOVE_P 150 x 1/240),
--    within the acceleration limit; the height: below the rest height a spring pushes up (gravity cancelled:
--    3011 x depth - 110.27 x vertical speed, the live landings); above it (3.18) the same spring only pulls down, its
--    reach capped at 0.1 x Hip Height + 0.233 studs (live: Hip Height 8 / 15 / 25 / 50 land at a jump's top), so it
--    falls no faster than gravity below that pull (the floor contact holds the body);
--  * Jumping: the speed along the jump direction is set to the jump speed in one step until a step starts there,
--    which finishes the jump (and falls); Jumping steers nothing sideways;
--  * Freefall: the horizontal speed towards the target within 143; gravity;
--  * Running off a slope's edge (no floor yet, not Freefall): the whole velocity steered toward the last floor's target
--    along the slope, 62.5 % a step, no gravity (live: a dip at the top edge came back to 8.00 / 11.31 up).
--  Force.step(state, ctrl, v, pos, h, g, jv, jumpDir) -> v, jumpFinished
--  Read in Eternal Obbying's Mid2026 era (a replica of Roblox's humanoid); written for TASpectrum, no code of theirs.
-- ================================================================================================
local Force = {}

Force.GAIN = 0.625
Force.KP, Force.KD = 3011, 110.27 -- (live, 28 landings 2026-11-28: Roblox's HIP_P / HIP_D 3000 / 110)

local UP = Vector3.yAxis

Force.CAP_AIR = 143

-- how far above the rest height the hip spring still pulls with its full strength (R6, live)
function Force.pullReach(hipHeight) return 0.1 * math.max(0, hipHeight or 0) + 0.233 end
Force.CAP_FLOOR = 741.6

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
		-- (the push makes up only gravity's part along the jump; its part across it still acts: nothing for a jump
		-- straight up, live off a truss the speed across the jump was 2 steps of it lower when the jump finished)
		if jv - s > 1e-3 then return v + jumpDir * (jv - s) - (UP - jumpDir * jumpDir.Y) * (g * h), false end
		return v - UP * (g * h), true
	end
	-- (Freefall steers with its own air controller: 143 whatever the floor sensor sees, e.g. just off a bounce pad)
	if ctrl.hold then
		-- (Running off a slope's edge, no floor: the velocity steered in 3D toward the last floor's target along it
		-- (62.5 % a step within the floor cap), no gravity, see sim.lua)
		local want = ctrl.holdVel or v
		local err = want - v
		local m = err.Magnitude
		if m > 1e-9 then return v + err * (math.min(m * Force.GAIN, Force.CAP_FLOOR * h) / m), false end
		return v, false
	end
	local hv
	if ctrl.slide and (state == "Running" or state == "Landed") then
		-- (a floor too steep to stand on: the walking force can't push up it (live: sliding down, nothing braked it), it
		-- still brakes a body going up it (live: walked into one at 16, it stopped 0.4 past the foot); and the slope's
		-- pull g x sin x cos across it, see control.lua)
		local hv0 = Vector3.new(v.X, 0, v.Z)
		local d = steer(v, ctrl, h, ctrl.maxAccel) - hv0
		local s = ctrl.slide.Magnitude
		if s > 1e-9 then
			local up = -ctrl.slide / s
			local into = d:Dot(up)
			if into > 0 then d = d - up * into end
		end
		hv = hv0 + d + ctrl.slide * (g * h)
	else
		hv = steer(v, ctrl, h, state == "Freefall" and Force.CAP_AIR or ctrl.maxAccel)
	end
	local vy = v.Y
	if (state == "Running" or state == "Landed") and ctrl.desiredAlt < math.huge and pos.Y <= ctrl.desiredAlt + 1e-6 then
		-- (at or below the rest height: the spring with gravity cancelled; at rest it holds the body still)
		vy = vy + (Force.KP * (ctrl.desiredAlt - pos.Y) - Force.KD * vy) * h
	elseif (state == "Running" or state == "Landed") and ctrl.desiredAlt < math.huge then
		-- (3.18, above it: gravity, and the spring pulls down too, its reach capped at 0.1 x Hip Height + 0.233; it never
		-- pushes up there. Live R6: landed at a jump's top, the speed down closed in on 28.2 / 47.4 / 74.7 / 142.9 at Hip
		-- Height 8 / 15 / 25 / 50, 45.8 % a step, then plain gravity)
		local err = math.max(ctrl.desiredAlt - pos.Y, -Force.pullReach(ctrl.hipHeight))
		vy = vy + (math.min(0, Force.KP * err - Force.KD * vy) - g) * h
	else
		vy = vy - g * h
	end
	return Vector3.new(hv.X, vy, hv.Z), false
end

return Force
