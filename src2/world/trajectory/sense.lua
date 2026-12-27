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
-- live, a face leaning back 5 - 30 degrees stops the character, it is never walked up). lean (3.5, an uplodge, coming from the air): with no
-- floor at all a face leaning back is one, when the rays reach it LEAN studs under the torso's lower edge: the torso
-- touches the wall 0.2 studs before the rays do side-on, 0.1 front-on. Live, falling onto a wall leaning back 6 degrees or more it lands on it,
-- stands there with no key and floats up it at up to 16 stud/s with one into it)
Sense.LEAN = 3.1
function Sense.floor(world, pos, rot, torso, tilt, hadFloor, vy, t, minUp, legs, hip, lean)
	local len = Sense.rayLength(tilt, hadFloor, vy, legs, hip)
	-- (3.19: the first 5 rays all start in a floor's checked-empty space and reach its flat top: each meets the top,
	-- the answer without a ray. Live the floor sensor was ~80 % of a line's rays)
	if world.flatFloor and not (minUp and minUp > 1) then
		local hz = half(torso.Z) * 2
		local look = rot.LookVector
		local c = pos + rot:VectorToWorldSpace(Vector3.new(0, -half(torso.Y) * tilt, 0))
		local R = world.flatFloor(c, Vector3.new(math.abs(look.X) * hz, math.abs(look.Y) * hz, math.abs(look.Z) * hz), len, t)
		if R then return { found = true, y = R.top, normal = R.normal or UP, part = R.part, hits = #ROUND1 } end
	end
	local rays = Sense.floorRays(rot, pos, torso, tilt)
	local down = -UP * len
	local sumP, sumN, hits = Vector3.zero, Vector3.zero, 0
	local best, steep, leans = nil, lean and {}, false
	local function cast(list, pick)
		for i, o in ipairs(list) do
			local h = world.ray(o, down, t)
			if h and minUp and h.normal.Y < minUp then
				if steep and i <= pick and h.normal.Y > 0 then
					local gap = (0.5 - SCALE) * (torso.X * math.abs(rot.RightVector:Dot(h.normal)) + torso.Z * math.abs(rot.LookVector:Dot(h.normal)))
					if gap <= Sense.LEAN * h.normal.Y then steep[#steep + 1] = h end
				end
				h = nil
			end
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
	if not best and steep and steep[1] then
		best, hits, leans = steep[1], #steep, true
		for _, h in ipairs(steep) do sumP = sumP + h.pos; sumN = sumN + h.normal end
	end
	if not best then return { found = false, hits = hits, y = 0, normal = UP } end
	local n = sumN.Magnitude > 1e-6 and sumN.Unit or UP
	-- (the floor's height: the mean height of every hit, as Roblox's humanoid takes it. Near a slope's top edge the rays
	-- in front pass it one by one and the mean drops behind the root: live the vertical speed dipped at each one, 8 ->
	-- 5.5 -> 4.3 at 30 degrees, and the line now dips with it)
	local P = sumP / hits
	return { found = true, y = P.Y, normal = n, part = best.part, vel = best.vel, carry = best.carry, hits = hits, at = best.pos, lean = leans }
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

-- ------------------------------------------------------------------------------------------------ ladders of plain parts
-- (3.27: Roblox's ladder rule, as a ray tool for the humanoid shows it: RAYS rays along the facing from the root, LEN
-- long, every STEP studs from BASE under it. A truss hit by any of them is a ladder; otherwise a ray counts when it hits
-- within NEAR. With first = the lowest counting ray, space = the first one above it that doesn't count, second = the
-- next counting one above that: a ladder when first is 4 .. 17 and there is a space fewer than 18 rays up, or first is
-- 1 .. 3 and a second follows a space fewer than 18 rays up. Not asked while Jumping)
Sense.RUNG_RAYS, Sense.RUNG_STEP, Sense.RUNG_BASE, Sense.RUNG_LEN, Sense.RUNG_NEAR = 27, 1 / 7, -2.7, 1.05, 0.7

-- the rule itself: hits[k] = ray k counts
function Sense.isLadder(hits)
	local first, space, second = 0, 0, 0
	for k = 1, Sense.RUNG_RAYS do
		if first == 0 and hits[k] then first = k end
		if first ~= 0 and space == 0 and not hits[k] then space = k end
		if space ~= 0 and second == 0 and hits[k] then second = k end
	end
	return (first > 3 and first < 18 and space ~= 0 and space - first < 18)
		or (first >= 1 and first <= 3 and second ~= 0 and space - first < 18)
end

-- a ladder in front of the root along look: { hit (the lowest counting ray's), truss? (a truss was hit: the truss
-- rules apply) }, nil when the rays see none. near: other than NEAR
function Sense.ladderRule(world, pos, look, t)
	local effect = world.effect
	local d = look * Sense.RUNG_LEN
	local hits, low = {}, nil
	for j = 1, Sense.RUNG_RAYS do
		local r = world.ray(pos + UP * (j * Sense.RUNG_STEP + Sense.RUNG_BASE), d, t)
		if r and r.part then
			local e = effect and effect(r.part)
			if e and e.kind == "truss" then return { hit = r, truss = true, e = e } end
			if (r.dist or 0) <= Sense.RUNG_NEAR + 1e-6 then
				hits[j] = true
				low = low or r
			end
		end
	end
	if not Sense.isLadder(hits) then return nil end
	return { hit = low }
end

-- the height of a plain ladder's top in front of the root: rays along look every STEP up from the rule's lowest one,
-- until no counting hit for 18 of them (the rule's longest space); the last counting ray's height
function Sense.ladderTop(world, pos, look, t)
	local d = look * Sense.RUNG_LEN
	local y = pos.Y + Sense.RUNG_BASE + Sense.RUNG_STEP
	local last, miss = y, 0
	for _ = 1, 2000 do
		local r = world.ray(Vector3.new(pos.X, y, pos.Z), d, t)
		if r and r.part and (r.dist or 0) <= Sense.RUNG_NEAR + 1e-6 then
			last, miss = y, 0
		else
			miss = miss + 1
			if miss >= 18 then break end
		end
		y = y + Sense.RUNG_STEP
	end
	return last
end

return Sense
