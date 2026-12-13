-- ================================================================================================
--  TRAJECTORY SENSE  (TASpectrum world, V3.13): the sensors Roblox's humanoid works the state out from, once a frame.
--  * The floor: rays straight down from the torso, laid out on its box (half extents = its size x 0.4), starting at
--    torso-local height -0.8 x tilt (tilt = last frame's floor normal's up part, 1 without a floor): first 5 along its
--    front-back line (z = 0, +-0.4, +-0.8), then, only if none of the 3 middle ones hit, 4 at the corners (+-0.8,
--    +-0.4). The floor is found when one of rays 1-3 or a corner ray hits; its height and normal are the averages of
--    every hit. Ray length = |(1 - tilt) x 0.8| + 0.2 + 2 (the legs) x (1.5 with a floor last frame, 1.1 without, +
--    |vy| / 100 above 100) + 0.3 x the hip height (3 for R6). So a fall "touches" the floor once the root is 1.1 over
--    its rest (floor + 3), and a standing body keeps it until 1.9 over. (3.17: the legs and the hip height are the
--    character's: R6 Hip Height 4 = legs 6, rest 7, a fall touched with the root 9.698 over the floor live, 9.7 here)
--  * The ladder: every frame in Climbing and Freefall, every 2nd frame otherwise (Roblox's countdown); the probe itself
--    is TASpectrum's live-measured one (1.05 reach, rays at 0.9, 0 and -1.5 from the root).
--  Read in Eternal Obbying's Mid2026 era (a replica of Roblox's humanoid); written for TASpectrum, no code of theirs.
-- ================================================================================================
local Sense = {}

local UP = Vector3.yAxis
Sense.HIP = 3 -- (R6: half the 2-stud torso + the 2-stud legs + Humanoid.HipHeight 0)
local SCALE, MIN = 0.4, 0.05
local ROUND1 = { 0, 1, -1, 2, -2 }
local CORNER_X, CORNER_Z = { -1, -1, 1, 1 }, { -1, 1, -1, 1 }
local LEGS = 2
Sense.LADDER_REACH = 1.05 -- (live: a grab 1.00 out, none at 1.52; a grab carried to 1.13 out let go)
Sense.PROBE_DY = { 0.9, 0, -1.5 } -- (live: a truss 0.81 over the root grabbed, 1.02 over it not; the lower ones the legs)

local function half(v) return math.max(v, MIN) * SCALE end

-- the rays' origins in the world: { round1 = 5, round2 = 4 }
function Sense.floorRays(rot, pos, torso, tilt)
	local hx, hy, hz = half(torso.X), half(torso.Y), half(torso.Z)
	local y = -hy * tilt
	local cf = rot.Rotation + pos
	local r1, r2 = {}, {}
	for i, k in ipairs(ROUND1) do r1[i] = cf:PointToWorldSpace(Vector3.new(0, y, k * hz)) end
	for i = 1, 4 do r2[i] = cf:PointToWorldSpace(Vector3.new(CORNER_X[i] * hx, y, CORNER_Z[i] * hz)) end
	return { round1 = r1, round2 = r2 }
end

-- (legs, hip: the character's; R6 at Hip Height 0 when left out)
function Sense.rayLength(tilt, hadFloor, vy, legs, hip)
	local k = hadFloor and 1.5 or 1.1
	local fall = math.abs(vy or 0)
	if fall > 100 then k = k + fall / 100 end
	return math.abs((1 - tilt) * 0.8) + 0.2 + (legs or LEGS) * k + 0.3 * (hip or Sense.HIP)
end

-- the floor sensor: { found, y, normal, part, vel, carry, hits }; minUp: a hit steeper than that is no floor (a wall:
-- live, a face leaning back 5 - 30 degrees stops the character, it is never walked up)
function Sense.floor(world, pos, rot, torso, tilt, hadFloor, vy, t, minUp, legs, hip)
	local len = Sense.rayLength(tilt, hadFloor, vy, legs, hip)
	-- (3.19: the first 5 rays all start in a floor's checked-empty space and reach its flat top: each meets the top,
	-- the answer without a ray. Live the floor sensor was ~80 % of a line's rays)
	if world.flatFloor and not (minUp and minUp > 1) then
		local hz = half(torso.Z) * 2
		local look = rot.LookVector
		local c = pos + rot:VectorToWorldSpace(Vector3.new(0, -half(torso.Y) * tilt, 0))
		local R = world.flatFloor(c, Vector3.new(math.abs(look.X) * hz, math.abs(look.Y) * hz, math.abs(look.Z) * hz), len, t)
		if R then return { found = true, y = R.top, normal = UP, part = R.part, hits = #ROUND1 } end
	end
	local rays = Sense.floorRays(rot, pos, torso, tilt)
	local down = -UP * len
	local sumP, sumN, hits = Vector3.zero, Vector3.zero, 0
	local best = nil
	local function cast(list, pick)
		for i, o in ipairs(list) do
			local h = world.ray(o, down, t)
			if h and minUp and h.normal.Y < minUp then h = nil end
			if h then
				hits = hits + 1
				sumP = sumP + h.pos
				sumN = sumN + h.normal
				if not best and i <= pick then best = h end
			end
		end
	end
	cast(rays.round1, 3)
	if not best then cast(rays.round2, 4) end
	if not best then return { found = false, hits = hits, y = 0, normal = UP } end
	local n = sumN.Magnitude > 1e-6 and sumN.Unit or UP
	-- (the floor's height: the mean height of every hit, as Roblox's humanoid takes it. Near a slope's top edge the rays
	-- in front pass it one by one and the mean drops behind the root: live the vertical speed dipped at each one, 8 ->
	-- 5.5 -> 4.3 at 30 degrees, and the line now dips with it)
	local P = sumP / hits
	return { found = true, y = P.Y, normal = n, part = best.part, vel = best.vel, carry = best.carry, hits = hits }
end

-- is the ladder sensor due this frame: due, the next countdown
function Sense.ladderDue(state, countdown)
	if state == "Climbing" or state == "Freefall" then return true, 0 end
	if (countdown or 0) <= 0 then return true, 1 end
	return false, countdown - 1
end

-- the ladder probe: a truss face toward -n within len of p, at the probe's heights -> hit, effect
function Sense.ladder(world, p, n, len, t)
	local effect = world.effect
	if not effect then return nil end
	for _, dy in ipairs(Sense.PROBE_DY) do
		local r = world.ray(p + UP * dy, -n * len, t)
		local e = r and r.part and effect(r.part)
		if e and e.kind == "truss" then return r, e end
	end
	return nil
end

return Sense
