-- ================================================================================================
--  TRAJECTORY CONTROL  (TASpectrum world, V3.13): the targets Roblox's humanoid sets once a frame, which every
--  1/240 s step of that frame then works towards (world/trajectory/force).
--  * the walk target: the move direction (length up to 1: a thumbstick pushed part way walks slower) x WalkSpeed;
--  * on a floor (Running, Landed, Climbing): along the floor at the walk speed (live: across a slope that is the walk
--    speed x cos(slope) sideways); on a floor steeper than MaxSlopeAngle the part of it up the slope is cancelled and
--    the rest is kept as it is; Running or Landed there, the body slides down it (slide: see world/trajectory/force);
--  * the rest height: the floor sensor's mean height + the hip height (st.ground: R6 3 + Humanoid.HipHeight; none
--    without a floor), also on a floor too steep to stand on (live: the root stayed 3.0 - 3.2 over it sliding);
--  * the acceleration limit: 741.6 stud/s^2 on a floor (Plastic, measured live; another friction scales it), 143
--    without one; the floor's own speed (a carrying part, a conveyor) is added to the target.
--  Control.frame(state, f, input, st, effect?) -> { desiredVel (flat), desiredVel3 (along the floor), desiredAlt, maxAccel,
--    steep, floorVel }
--  Read in Eternal Obbying's Mid2026 era (a replica of Roblox's humanoid); written for TASpectrum, no code of theirs.
-- ================================================================================================
local Sense = import("world/trajectory/sense")

local Control = {}

Control.CAP_FLOOR, Control.CAP_AIR = 741.6, 143
local PLASTIC = 0.3

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local ON_FLOOR = { Running = true, Landed = true, Climbing = true }
local SLIDES = { Running = true, Landed = true }

function Control.frame(state, f, input, st, effect)
	local move = input.move and flat(input.move) or Vector3.zero
	local m = move.Magnitude
	local target = m > 1e-6 and move.Unit * ((st.walkSpeed or 16) * math.min(1, m)) or Vector3.zero
	local found = f and f.found
	local ctrl = { desiredVel = target, desiredVel3 = target, desiredAlt = math.huge, maxAccel = Control.CAP_AIR,
		steep = false, floorVel = Vector3.zero }
	if not found then return ctrl end
	ctrl.desiredAlt = f.y + (st.ground or Sense.HIP)
	ctrl.hipHeight = st.hipHeight or ((st.ground or Sense.HIP) - Sense.HIP) -- (Humanoid.HipHeight; R6 when left out)
	ctrl.maxAccel = Control.CAP_FLOOR * ((f.friction or PLASTIC) / PLASTIC)
	local e = effect and f.part and effect(f.part)
	if e and e.kind == "conveyor" then
		ctrl.floorVel = flat(e.vel)
	elseif f.carry and f.vel then
		ctrl.floorVel = flat(f.vel)
	end
	if not ON_FLOOR[state] then return ctrl end
	local n = f.normal
	if n.Y < math.cos(math.rad(st.maxSlope or 89)) then
		-- (too steep: the part of the target up the slope is cancelled, the rest kept as it is. Standing or walking on
		-- it, the body slides down as on ice, nothing brakes it, the hip spring keeps it at the rest height over the
		-- slope: live 0.32 g across at 20 degrees, 0.44 g at 30, 0.50 g at 45 = g x sin x cos, the keys change nothing)
		ctrl.steep = true
		local downhill = flat(n)
		if SLIDES[state] then ctrl.slide = downhill * n.Y end
		if downhill.Magnitude > 1e-6 then
			local up = -downhill.Unit
			local into = target:Dot(up)
			if into > 0 then ctrl.desiredVel = target - up * into end
		end
		return ctrl
	end
	if target.Magnitude < 1e-6 then return ctrl end
	if n.X ~= 0 or n.Z ~= 0 then -- (however little: Running off its edge asks which way it rises, see sim.lua)
		-- (3.5: the way raised onto the surface, not turned across it: live at 45 and 20 degrees to a wall leaning back 10
		-- the flat way stayed the key's)
		local along = target - Vector3.yAxis * (target:Dot(n) / n.Y)
		if along.Magnitude > 1e-6 then
			-- (along the floor's surface at the walk speed; the walking force pushes only its flat part, the whole one is
			-- what Running off a slope's edge steers back to: live 8.00 up past a 30 degree wedge's top)
			ctrl.desiredVel3 = along.Unit * target.Magnitude
			ctrl.desiredVel = flat(ctrl.desiredVel3)
		end
	end
	return ctrl
end

return Control
