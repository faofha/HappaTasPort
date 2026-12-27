-- ================================================================================================
-- TASpectrum, V3.13: the trajectory's controller (world/trajectory/control: once a frame, the targets) and forces
-- (world/trajectory/force: every 1/240 s step), Roblox's rules as measured live and read in Eternal Obbying's Mid2026
-- era: walking closes 62.5 % of the gap a step within 741.6 (floor) / 143 (air); the target follows the floor, a too
-- steep one cancels the part up it; Jumping pushes the speed along the jump to the jump speed and steers nothing; the
-- hip spring pushes up below the rest height and (3.18) pulls down above it, as far as Hip Height lets it (headless)
-- ================================================================================================
check(boot(30), "boots")
local Control = __T3("world/trajectory/control")
local Force = __T3("world/trajectory/force")
local Sense = __T3("world/trajectory/sense")
local UP = Vector3.yAxis
local H, G = 1 / 240, 196.2
local st = { walkSpeed = 16, maxSlope = 89 }
local flatFloor = { found = true, y = 0, normal = UP, part = "Floor" }
local noFloor = { found = false, y = 0, normal = UP }

section("the targets")
do
	local c = Control.frame("Running", flatFloor, { move = Vector3.new(1, 0, 0) }, st)
	eq(c.desiredVel, Vector3.new(16, 0, 0), "the walk target")
	eq(c.desiredAlt, 0 + Sense.HIP, "the rest height: floor + 3")
	eq(c.maxAccel, 741.6, "on a floor 741.6")
	local half = Control.frame("Running", flatFloor, { move = Vector3.new(0.5, 0, 0) }, st)
	near(half.desiredVel.X, 8, 1e-9, "a half push walks at half speed")
	local air = Control.frame("Freefall", noFloor, { move = Vector3.new(0, 0, -1) }, st)
	eq(air.maxAccel, 143, "in the air 143")
	eq(air.desiredAlt, math.huge, "no rest height without a floor")
end

section("a slope: the target follows it, a too steep one cancels the part up it")
do
	local n30 = Vector3.new(-math.sin(math.rad(30)), math.cos(math.rad(30)), 0) -- (rises toward +X)
	local up = Control.frame("Running", { found = true, y = 0, normal = n30 }, { move = Vector3.new(1, 0, 0) }, st)
	near(up.desiredVel.X, 16 * math.cos(math.rad(30)), 1e-6, "up a 30 degree slope: the walk speed along it")
	local steep = { found = true, y = 0, normal = Vector3.new(-math.sin(math.rad(60)), math.cos(math.rad(60)), 0) }
	local s = Control.frame("Running", steep, { move = Vector3.new(1, 0, 0) }, { walkSpeed = 16, maxSlope = 45 })
	check(s.steep, "steeper than MaxSlopeAngle")
	near(s.desiredVel.X, 0, 1e-6, "up it: cancelled")
	local down = Control.frame("Running", steep, { move = Vector3.new(-1, 0, 0) }, { walkSpeed = 16, maxSlope = 45 })
	check(down.desiredVel.X < -1, "down it: kept")
end

section("3.17: Hip Height and steep slopes (live)")
do
	-- (live R6: the root rests 3 + HipHeight over the floor: 3, 4, 5, 7 at 0, 1, 2, 4)
	local c = Control.frame("Running", flatFloor, { move = Vector3.zero }, { walkSpeed = 16, maxSlope = 89, ground = 5 })
	eq(c.desiredAlt, 5, "Hip Height 2: the rest height is floor + 5")
	-- (live on a slope steeper than Max Slope: it slides down as on ice whatever the keys say, the root kept at the
	-- rest height over it: across, g x sin x cos (0.32 g at 20 degrees, 0.44 g at 30, 0.50 g at 45, half at half gravity))
	local a = math.rad(30)
	local n30 = Vector3.new(-math.sin(a), math.cos(a), 0)
	local still = Control.frame("Running", { found = true, y = 0, normal = n30 }, { move = Vector3.zero }, { walkSpeed = 16, maxSlope = 20 })
	check(still.steep, "standing still on a 30 degree slope with Max Slope 20: steep")
	eq(still.desiredAlt, 3, "the rest height is kept on it")
	local v = Force.step("Running", still, Vector3.zero, Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v.X, -G * math.sin(a) * math.cos(a) * H, 1e-9, "one step: g x sin x cos down it")
	near(v.Z, 0, 1e-9, "nothing across it")
	local v2 = Force.step("Running", still, Vector3.new(-20, 0, 0), Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v2.X, -20 - G * math.sin(a) * math.cos(a) * H, 1e-9, "nothing brakes it")
	-- (live: walking into such a slope at 16 the body stopped 0.4 past its foot and never went up it: the walking force
	-- still brakes a body going up it, it only can't push up it)
	local v3 = Force.step("Running", still, Vector3.new(16, 0, 0), Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v3.X, 16 - 741.6 * H - G * math.sin(a) * math.cos(a) * H, 1e-9, "going up it: braked at the floor cap")
	local up = Control.frame("Running", { found = true, y = 0, normal = n30 }, { move = Vector3.new(1, 0, 0) }, { walkSpeed = 16, maxSlope = 20 })
	local vu = Force.step("Running", up, Vector3.zero, Vector3.new(0, 3, 0), H, G, 53, UP)
	near(vu.X, v.X, 1e-9, "walking up it changes nothing")
	local ok = Control.frame("Running", { found = true, y = 0, normal = n30 }, { move = Vector3.zero }, { walkSpeed = 16, maxSlope = 89 })
	check(not ok.steep, "Max Slope 89: a 30 degree slope is a floor")
	near(Force.step("Running", ok, Vector3.zero, Vector3.new(0, 3, 0), H, G, 53, UP).X, 0, 1e-9, "and the body stands still on it")
end

section("walking: 62.5 % a step, within the caps")
do
	local c = Control.frame("Running", flatFloor, { move = Vector3.new(1, 0, 0) }, st)
	local v = Force.step("Running", c, Vector3.new(15, 0, 0), Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v.X, 15 + 0.625, 1e-9, "1 short: 62.5 % of it")
	local v2 = Force.step("Running", c, Vector3.zero, Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v2.X, 741.6 / 240, 1e-9, "from rest: the floor cap")
	local air = Control.frame("Freefall", noFloor, { move = Vector3.new(1, 0, 0) }, st)
	local v3 = Force.step("Freefall", air, Vector3.new(0, 10, 0), Vector3.new(0, 20, 0), H, G, 53, UP)
	near(v3.X, 143 / 240, 1e-9, "in the air: 143")
	near(v3.Y, 10 - G * H, 1e-9, "and gravity")
end

section("the jump push")
do
	local c = Control.frame("Jumping", flatFloor, { move = Vector3.new(1, 0, 0) }, st)
	local v, done = Force.step("Jumping", c, Vector3.new(5, 0, 0), Vector3.new(0, 3, 0), H, G, 53, UP)
	near(v.Y, 53, 1e-9, "one step to the jump speed")
	eq(done, false, "not finished")
	near(v.X, 5, 1e-9, "Jumping steers nothing")
	local v2, done2 = Force.step("Jumping", c, Vector3.new(5, 53, 0), Vector3.new(0, 3.2, 0), H, G, 53, UP)
	eq(done2, true, "a step that starts at it finishes the jump")
	near(v2.Y, 53 - G * H, 1e-9, "and falls")
	local d = (Vector3.new(0, 1, 1)).Unit
	local v3 = Force.step("Jumping", c, Vector3.zero, Vector3.zero, H, G, 40, d)
	near(v3:Dot(d), 40, 1e-9, "along the jump direction (off a truss)")
	-- (live off a truss at 11.2 climbing: the part across the jump direction was 6.76 when the jump finished = 11.2 / sqrt 2
	-- less 2 steps of gravity's part across it: the push only makes up gravity's part along the jump)
	local across = Vector3.new(0, 1, -1).Unit
	local v4 = Force.step("Jumping", c, Vector3.new(0, 11.2, 0), Vector3.zero, H, G, 52.7, d)
	near(v4:Dot(d), 52.7, 1e-9, "the push: the jump speed along it")
	near(v4:Dot(across), 11.2 / math.sqrt(2) - G * H / math.sqrt(2), 1e-9, "gravity's part across it still acts")
	local v5 = Force.step("Jumping", c, v4, Vector3.zero, H, G, 52.7, d)
	near(v5:Dot(across), 6.76, 0.01, "after the finishing step: 6.76 across, as live")
end

section("Running off a slope's edge steers back to the last floor's target (live: past a wedge's top 5.3 up came back to 8.00)")
do
	local n = Vector3.new(0, math.cos(math.rad(30)), -math.sin(math.rad(30))) -- (rises toward +Z)
	local c = Control.frame("Running", { found = true, y = 0, normal = n, part = "Floor" }, { move = Vector3.new(0, 0, 1) }, st)
	near(c.desiredVel3.Y, 8, 1e-6, "the target along the slope: 8 up")
	near(c.desiredVel3.Z, 16 * math.cos(math.rad(30)), 1e-6, "and 13.86 across")
	local off = Control.frame("Running", noFloor, { move = Vector3.new(0, 0, 1) }, st)
	off.hold, off.holdVel = true, c.desiredVel3
	local v = Force.step("Running", off, Vector3.new(0, 7.5, c.desiredVel3.Z), Vector3.new(0, 10, 0), H, G, 53, UP)
	near(v.Y, 7.5 + 0.5 * 0.625, 1e-6, "62.5 % of the gap a step, in 3D, no gravity")
	near(Force.step("Running", off, Vector3.new(0, 5, c.desiredVel3.Z), Vector3.new(0, 10, 0), H, G, 53, UP).Y, 5 + 143 / 240, 1e-6, "within the air cap (live: stopped by a wall in it, 0.6 a step)")
	near(v.Z, c.desiredVel3.Z, 1e-6, "the speed across already right")
	local at = Force.step("Running", off, c.desiredVel3, Vector3.new(0, 10, 0), H, G, 53, UP)
	near((at - c.desiredVel3).Magnitude, 0, 1e-9, "at the target: kept exactly (live: 13.86 out / 8.00 up for 26 steps)")
	local flatC = Control.frame("Running", flatFloor, { move = Vector3.new(1, 0, 0) }, st)
	local v2 = Force.step("Running", flatC, Vector3.new(16, -2, 0), Vector3.new(0, 3.5, 0), H, G, 53, UP)
	near(v2.Y, -2 + (3011 * -0.233 + 110.27 * 2 - G) * H, 1e-6, "on a floor above rest: gravity and the hip spring's pull (3.18)")
end

section("the hip spring pushes up only below the rest height")
do
	local c = Control.frame("Running", flatFloor, {}, st)
	local above = Force.step("Running", c, Vector3.zero, Vector3.new(0, 3.5, 0), H, G, 53, UP)
	-- (3.18, live R6 Hip Height 0, standing, lifted 0.5: 0 -> -3.75 -> -5.78 down, gravity and the spring's capped pull)
	near(above.Y, -3.75, 0.1, "above rest: pulled down (live -3.75)")
	near(Force.step("Running", c, above, Vector3.new(0, 3.484, 0), H, G, 53, UP).Y, -5.78, 0.1, "then -5.78")
	local below = Force.step("Running", c, Vector3.zero, Vector3.new(0, 2.8, 0), H, G, 53, UP)
	near(below.Y, 3011 * 0.2 * H, 1e-6, "0.2 below: the live spring, gravity cancelled")
	local landed = Force.step("Landed", c, Vector3.new(0, -10, 0), Vector3.new(0, 2.8, 0), H, G, 53, UP)
	near(landed.Y, -10 + (3011 * 0.2 + 110.27 * 10) * H, 1e-6, "Landed too, with the damping")
end

section("JumpPower 0, Gravity 1000: numbers, no NaN")
do
	local c = Control.frame("Jumping", flatFloor, {}, st)
	local v, done = Force.step("Jumping", c, Vector3.zero, Vector3.new(0, 3, 0), H, 1000, 0, UP)
	eq(done, true, "no jump speed: finished at once")
	near(v.Y, -1000 * H, 1e-9, "gravity 1000")
	check(v.Y == v.Y and v.X == v.X, "no NaN")
	local z = Control.frame("Running", flatFloor, { move = Vector3.zero }, { walkSpeed = 0, maxSlope = 89 })
	eq(z.desiredVel, Vector3.zero, "WalkSpeed 0: no target")
end
section("3.18: above the rest height the hip spring pulls down (live)")
do
	-- (live R6, landed at a jump's top 7.27 over the rest height: the downward speed closed in on a target each step with
	-- the spring's damping (45.76 % a step), the target 28.2 / 47.4 / 74.7 / 142.9 at Hip Height 8 / 15 / 25 / 50 = the
	-- spring with its reach capped at 0.1 x Hip Height + 0.233; below the target only gravity, never a push up)
	local G2 = 196.2
	local function step(hh, vy, over)
		local c = Control.frame("Landed", flatFloor, { move = Vector3.zero }, { walkSpeed = 16, maxSlope = 89, ground = 3 + hh, hipHeight = hh })
		return Force.step("Landed", c, Vector3.new(0, vy, 0), Vector3.new(0, 3 + hh + over, 0), H, G2, 53, UP).Y
	end
	near(step(8, -0.14, 7.27), -13.82, 0.4, "Hip Height 8: -0.14 -> -13.82 in one step")
	near(step(8, -13.82, 7.21), -21.24, 0.4, "then -21.24")
	near(step(50, -102.18, 6.57), -121.60, 0.6, "Hip Height 50: -102.18 -> -121.60")
	near(step(15, -0.96, 7.27), -23.02, 0.5, "Hip Height 15: -0.96 -> -23.02")
	near(step(8, -29.43, 6.66), -29.43 - G2 * H, 1e-6, "faster than the target: gravity only, no push up")
	near(step(0, -40, 2), -40 - G2 * H, 1e-6, "Hip Height 0 landing at 40 down: gravity only")
end
finish()
