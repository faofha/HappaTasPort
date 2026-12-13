-- ================================================================================================
-- TASpectrum, V3.13: the trajectory's floor and ladder sensors (world/trajectory/sense), Roblox's layout: rays down
-- from the torso (5 along its front-back line, then 4 at its corners only if none of the 3 middle ones hit), the
-- floor = the averages of the hits, the ray length from the floor's tilt, last frame's floor and the fall speed; the
-- ladder sensor every frame in Climbing / Freefall, every 2nd frame otherwise (headless)
-- ================================================================================================
check(boot(30), "boots")
local Sense = __T3("world/trajectory/sense")
local UP = Vector3.yAxis
local TORSO = Vector3.new(2, 2, 1)
local function v3near(a, b, tol, what)
	check((a - b).Magnitude <= tol, what .. " (" .. tostring(a) .. " vs " .. tostring(b) .. ")")
end
-- a fake world: floor(x, z) -> height or nil; counts the rays
local function world(floor, normal)
	local w = { rays = 0 }
	function w.ray(o, d, t)
		w.rays = w.rays + 1
		local y = floor(o.X, o.Z)
		if y and o.Y >= y and o.Y + d.Y <= y then
			return { pos = Vector3.new(o.X, y, o.Z), normal = normal or UP, part = "Floor" }
		end
		return nil
	end
	return w
end

section("the ray layout")
do
	local r = Sense.floorRays(CFrame.new(), Vector3.zero, TORSO, 1)
	eq(#r.round1, 5, "5 rays first")
	local want1 = { 0, 0.4, -0.4, 0.8, -0.8 }
	for i, z in ipairs(want1) do v3near(r.round1[i], Vector3.new(0, -0.8, z), 1e-6, "round 1 ray " .. i) end
	eq(#r.round2, 4, "4 corner rays")
	local want2 = { Vector3.new(-0.8, -0.8, -0.4), Vector3.new(-0.8, -0.8, 0.4), Vector3.new(0.8, -0.8, -0.4), Vector3.new(0.8, -0.8, 0.4) }
	for i, p in ipairs(want2) do v3near(r.round2[i], p, 1e-6, "round 2 ray " .. i) end
	local tilted = Sense.floorRays(CFrame.new(), Vector3.zero, TORSO, 0.5)
	near(tilted.round1[1].Y, -0.4, 1e-6, "on a tilted floor the rays start higher (-0.8 x tilt)")
end

section("rotated and moved with the torso")
do
	local r = Sense.floorRays(CFrame.Angles(0, math.rad(90), 0), Vector3.new(10, 5, 0), TORSO, 1)
	v3near(r.round1[2], Vector3.new(10 + 0.4, 5 - 0.8, 0), 1e-6, "turned 90 degrees: along world X")
end

section("the ray length")
do
	near(Sense.rayLength(1, true, 0), 4.1, 1e-6, "flat, a floor last frame: 0.2 + 1.5 x 2 + 0.9")
	near(Sense.rayLength(1, false, 0), 3.3, 1e-6, "flat, none: 0.2 + 1.1 x 2 + 0.9")
	near(Sense.rayLength(math.cos(math.rad(30)), true, 0) - 4.1, (1 - math.cos(math.rad(30))) * 0.8, 1e-6, "tilted 30 degrees: + (1 - cos) x 0.8")
	near(Sense.rayLength(1, false, -150), 3.3 + 3, 1e-6, "falling at 150: + 150 / 100 x 2 (the legs)")
	near(Sense.rayLength(1, false, -90), 3.3, 1e-6, "under 100 nothing more")
end

section("the floor: averages")
do
	-- (the front half 1 stud higher: the rays at z > 0 hit 1, the rest 0)
	local w = world(function(x, z) return z > 0.1 and 1 or 0 end)
	local f = Sense.floor(w, Vector3.new(0, 3.5, 0), CFrame.new(), TORSO, 1, true, 0, 0)
	check(f.found, "found")
	near(f.y, 0.4, 1e-6, "the mean height of the 5 hits (2 of them at 1)")
	eq(f.hits, 5, "5 hits")
	eq(f.part, "Floor", "its part")
	near(f.normal.Y, 1, 1e-6, "the mean normal")
end

section("at a slope's top edge the floor is the mean height of the hits behind (live: the speed dips there)")
do
	-- (a 30 degree slope rising toward +Z that ends at z = 0: the rays in front of the root miss)
	local k = math.tan(math.rad(30))
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30)))
	local w = world(function(x, z) return z <= 1e-9 and z * k or nil end, n)
	local f = Sense.floor(w, Vector3.new(0, 3, 0), CFrame.new(), TORSO, n.Y, true, 0, 0)
	eq(f.hits, 3, "3 hits: the root's ray and the 2 behind it")
	near(f.y, -0.4 * k, 1e-6, "the mean of their heights (not the slope's height under the root, 0)")
end

section("round 2 only when the 3 middle rays miss")
do
	local w = world(function() return 0 end)
	Sense.floor(w, Vector3.new(0, 3, 0), CFrame.new(), TORSO, 1, true, 0, 0)
	eq(w.rays, 5, "a floor under the middle: 5 rays")
	-- (only the corners' x stand on something: a gap 1.2 wide under the middle)
	local edge = world(function(x, z) return math.abs(x) > 0.6 and 0 or nil end)
	local f = Sense.floor(edge, Vector3.new(0, 3, 0), CFrame.new(), TORSO, 1, true, 0, 0)
	eq(edge.rays, 9, "a gap under the middle: the 4 corner rays too")
	check(f.found, "and the corners find the floor")
	eq(f.hits, 4, "4 hits")
	-- (the far front only: rays 4 (z 0.8) hits, the 3 middle ones don't: round 2 and its corners at z 0.4 miss too)
	local front = world(function(x, z) return z > 0.6 and 0 or nil end)
	local g = Sense.floor(front, Vector3.new(0, 3, 0), CFrame.new(), TORSO, 1, true, 0, 0)
	eq(g.found, false, "only ray 4 hit: no floor (Roblox takes the part from rays 1-3 or the corners)")
end

section("a fall is seen 1.1 above rest")
do
	local w = world(function() return 0 end)
	check(Sense.floor(w, Vector3.new(0, 4.09, 0), CFrame.new(), TORSO, 1, false, -20, 0).found, "4.09 over the floor: seen")
	eq(Sense.floor(w, Vector3.new(0, 4.11, 0), CFrame.new(), TORSO, 1, false, -20, 0).found, false, "4.11: not")
	check(Sense.floor(w, Vector3.new(0, 4.85, 0), CFrame.new(), TORSO, 1, true, 0, 0).found, "standing (a floor last frame): held to 4.9")
	eq(Sense.HIP, 3, "the R6 hip height")
	-- (3.17, live R6 Hip Height 4: the legs 2 + 4, the rest 7 over the floor; a fall landed with the root 9.698 over it)
	near(Sense.rayLength(1, false, 0, 6, 7), 0.2 + 1.1 * 6 + 0.3 * 7, 1e-6, "Hip Height 4: 0.2 + 1.1 x 6 (the legs) + 0.3 x 7")
	check(Sense.floor(w, Vector3.new(0, 9.69, 0), CFrame.new(), TORSO, 1, false, -20, 0, nil, 6, 7).found, "Hip Height 4: 9.69 over the floor: seen")
	eq(Sense.floor(w, Vector3.new(0, 9.71, 0), CFrame.new(), TORSO, 1, false, -20, 0, nil, 6, 7).found, false, "9.71: not")
end

section("the ladder sensor's cadence")
do
	local due, cd = Sense.ladderDue("Running", 0)
	check(due, "Running: due")
	local due2, cd2 = Sense.ladderDue("Running", cd)
	check(not due2, "the next frame not")
	check((Sense.ladderDue("Running", cd2)), "the one after: due")
	local f1, c1 = Sense.ladderDue("Freefall", 1)
	local f2 = Sense.ladderDue("Freefall", c1)
	check(f1 and f2, "Freefall: every frame")
	check((Sense.ladderDue("Climbing", 1)), "Climbing: every frame")
end
finish()
