-- ================================================================================================
-- TASpectrum 3.37, Auto Complete: the human camera (world/auto/camplan): minimum-jerk sweeps, their length and lead,
-- the short way round, close corners, and the same yaw whatever the frame rate (headless)
-- ================================================================================================
check(boot(30), "boots")
local CamPlan = __T3("world/auto/camplan")
local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

section("one 90 degree sweep")
do
	local p = CamPlan.new(0, { { t = 1, yaw = math.rad(90) } })
	local L = 0.12 + 0.0025 * 90 -- (3.5: as long as a player's own)
	check(near(CamPlan.yaw(p, 0.89), 0), "still before the lead")
	check(near(CamPlan.yaw(p, 0.9), 0), "starts at 1 - LEAD")
	check(near(CamPlan.yaw(p, 0.9 + L), math.rad(90)), "ends after L (" .. CamPlan.yaw(p, 0.9 + L) .. ")")
	check(near(CamPlan.yaw(p, 0.9 + L / 2), math.rad(45)), "half way at half the time")
	check(near(CamPlan.yaw(p, 5), math.rad(90)), "stays there")
	local mono, over, last = true, false, -1
	for i = 0, 200 do
		local y = CamPlan.yaw(p, 0.9 + L * i / 200)
		if y < last - 1e-12 then mono = false end
		if y > math.rad(90) + 1e-9 then over = true end
		last = y
	end
	check(mono, "never turns back")
	check(not over, "no overshoot")
	local h = 1e-4
	local v0 = (CamPlan.yaw(p, 0.9 + h) - CamPlan.yaw(p, 0.9)) / h
	local v1 = (CamPlan.yaw(p, 0.9 + L) - CamPlan.yaw(p, 0.9 + L - h)) / h
	check(math.abs(v0) < 1e-2 and math.abs(v1) < 1e-2, "speed zero at both ends (" .. v0 .. ", " .. v1 .. ")")
end

section("short way round")
do
	local p = CamPlan.new(math.rad(170), { { t = 0.5, yaw = math.rad(-170) } })
	check(near(wrap(CamPlan.yaw(p, 3) - math.rad(-170)), 0), "ends at -170")
	local ok = true
	for i = 0, 100 do
		local d = math.abs(wrap(CamPlan.yaw(p, i * 0.02) - math.rad(170)))
		if d > math.rad(20) + 1e-9 then ok = false end
	end
	check(ok, "turns 20 degrees, not 340")
end

section("close corners shorten the sweep")
do
	local p = CamPlan.new(0, { { t = 1, yaw = math.rad(90) }, { t = 1.2, yaw = 0 } })
	-- (3.5: cut to 0.6 of its length at most, the next one waits for it: no snap)
	local len = 0.6 * (0.12 + 0.0025 * 90)
	check(near(p.sweeps[1].len, len), "the first sweep is cut short")
	check(near(p.sweeps[2].t0, 0.9 + len) and near(CamPlan.yaw(p, 0.9 + len), math.rad(90)), "and done when the next starts")
	local ok = true
	for i = 0, 100 do
		local y = CamPlan.yaw(p, 0.9 + 0.5 * i / 100)
		if y < -1e-9 or y > math.rad(90) + 1e-9 then ok = false end
	end
	check(ok, "within 0 .. 90 meanwhile")
	check(near(CamPlan.yaw(p, 3), 0), "back to 0 at the end")
end

section("same yaw at any step")
do
	local p = CamPlan.new(0, { { t = 0.6, yaw = math.rad(60) }, { t = 1.3, yaw = math.rad(-30) } })
	local a, b = {}, {}
	for i = 0, 120 do a[i] = CamPlan.yaw(p, i / 60) end
	for i = 0, 480 do b[i] = CamPlan.yaw(p, i / 240) end
	check(a[30] == b[120] and a[60] == b[240] and a[90] == b[360] and a[120] == b[480], "60 and 240 FPS agree")
end

section("dir")
do
	local d0, d90 = CamPlan.dir(0), CamPlan.dir(math.rad(90))
	check(near(d0.X, 0, 1e-9) and near(d0.Z, 1, 1e-9) and d0.Y == 0, "0 is +Z")
	check(near(d90.X, 1, 1e-9) and near(d90.Z, 0, 1e-9), "90 is +X")
end

finish()
