-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: curved jumps the way players make them (world/auto/camplan's steering): one key held (D, A
-- or W) and the camera turning smoothly along the way, the same in the sim and the quick flight; and a still camera's keys
-- let go in time (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local CamPlan = __T3("world/auto/camplan")
local Force = __T3("world/trajectory/force")
local Sim = __T3("world/trajectory/sim")
local Recipes = __T3("world/auto/recipes")
local V = Vector3.new
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local folder = Instance.new("Folder")
folder.Name = "AutoSteerWorld"
folder.Parent = workspace
local Y = 200
local floor = Instance.new("Part")
floor.Name, floor.Anchored, floor.Size, floor.Position = "Floor", true, V(200, 1, 200), V(0, Y - 0.5, 0)
floor.Parent = folder
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local world = E.trajectory:world()

-- a recipe along points flown in the sim, its takeoff moved by off; every frame's place, camera and walk, and the points
local function flown(points, side, off, steps)
	local r = Recipes.steered(points, body, side, 0)
	local st, seen = table.clone(body), {}
	st.pos, st.vel = r.p + V(0, body.ground, 0) + (off or Vector3.zero), r.dir * 16
	st.cf = CFrame.lookAt(Vector3.zero, r.look)
	st.onFloor, st.offTime, st.jumping, st.airJumped, st.state, st.spin, st.climb = true, 0, false, false, "Running", 0, nil
	st.frameSteps = { steps or 4 }
	local pts = Sim.run(st, { script = r.script }, world, { time = 0.7, every = 1 / 240,
		trace = function(t, pos, move, yaw, _, vel) seen[#seen + 1] = { t = t, pos = pos, move = move, yaw = yaw, vel = vel } end })
	return seen, pts, r
end
-- the least distance from p to the way (seen from above)
local function beside(points, p)
	local best = math.huge
	for i = 1, #points - 1 do
		local a, b = points[i] * V(1, 0, 1), points[i + 1] * V(1, 0, 1)
		local d, q = b - a, p * V(1, 0, 1)
		local k = math.clamp((q - a):Dot(d) / d:Dot(d), 0, 1)
		best = math.min(best, (q - a - d * k).Magnitude)
	end
	return best
end

local BEND = { V(0, Y, 0), V(3, Y, 1.6), V(5, Y, 1.6), V(8, Y, 0) }

section("round a bend: W, D and A fly the same way, a quarter turn of the camera apart")
do
	local ways = {}
	for _, side in ipairs({ 0, 1, -1 }) do
		local seen, pts, r = flown(BEND, side)
		ways[side] = pts
		eq(r.lock, side ~= 0 or nil, "in shift lock with D and A")
		local far, fastest, start = 0, 0, nil
		for i, f in ipairs(seen) do
			if f.pos.X < 7.5 then far = math.max(far, beside(BEND, f.pos)) end
			if i > 1 then
				local by = math.abs(wrap(f.yaw - seen[i - 1].yaw)) * 60
				fastest = math.max(fastest, by)
				start = start or by
			end
			-- (one key: the walk is the camera's own direction for it, or nothing)
			if f.move.Magnitude > 1e-6 then
				local key = Sim.keyDir(side == 0, side < 0, false, side > 0, CamPlan.dir(f.yaw))
				if (f.move - key).Magnitude > 1e-6 then check(false, "another key at " .. f.t) break end
			end
		end
		check(far < 0.35, "on the way, " .. side .. ": " .. far .. " beside it at most")
		check(fastest > math.rad(60) and fastest < math.rad(360), "it turns as fast as a hand does: " .. math.deg(fastest) .. " degrees a second")
		check(start < fastest / 3, "a soft start: " .. math.deg(start))
		near(pts[#pts].X, 8, 0.5, "to the end of it")
	end
	for _, side in ipairs({ 1, -1 }) do
		local worst = 0
		for i, p in ipairs(ways[0]) do worst = math.max(worst, (p - ways[side][i]).Magnitude) end
		check(worst < 0.02, "the same flight with key " .. side .. " (" .. worst .. ")")
	end
end

section("facing what it goes round")
do
	local _, _, right = flown(BEND, -1)
	-- (the bend goes round the left (+X is ahead, +Z to the right): something at its inside, at z 0)
	check(Recipes.bendsLeft(BEND) == false and Recipes.bendsLeft({ BEND[1], V(3, Y, -1.6), V(5, Y, -1.6), BEND[4] }) == true, "which side a way bends to")
	check(right.look.Z > 0.5, "A looks to the right of the way")
	local _, _, d = flown(BEND, 1)
	check(d.look.Z < -0.5, "D to the left of it, at what is inside the bend")
end

section("off the way: back onto it")
do
	for _, off in ipairs({ V(0, 0, 0.5), V(0, 0, -0.5), V(-0.5, 0, 0) }) do
		local seen = flown(BEND, 1, off)
		local last = nil
		for _, f in ipairs(seen) do if f.pos.X < 7.5 then last = beside(BEND, f.pos) end end
		check(last < 0.15, "started " .. tostring(off) .. " off: " .. last .. " beside it at the end")
	end
end

section("a line with its own ways to walk: back onto it, but not before the jump took")
do
	-- (off the edge, the jump not yet: the walk goes on as it was, so a turn only turned a shoulder into the wall beside it)
	local path = { V(0, Y, 0), V(4, Y, 0), V(8, Y, 0) }
	path.at = { math.pi / 2, math.pi / 2 }
	local function yaw(off, kept)
		local st, y = CamPlan.newSteer(path, 1, nil, CamPlan.GUIDED), nil
		for _ = 1, 60 do y = CamPlan.steer(st, 1, off, 1 / 240, 16, 0, 1, true, kept) end
		return y
	end
	near(wrap(yaw(0) - math.pi), 0, 1e-3, "on it: its way, D's quarter turn beside it")
	near(math.abs(wrap(yaw(0.2) - yaw(0))), 0.2 * CamPlan.OFF, 1e-3, "off it: turned back toward it")
	check(wrap(yaw(0.2) - yaw(0)) * wrap(yaw(-0.2) - yaw(0)) < 0, "from either side")
	near(wrap(yaw(0.2, true) - yaw(0)), 0, 1e-3, "off the edge, not jumped yet: straight on")
end

section("frame rates: the same way at 60, 120 and 240 FPS")
do
	local _, at60 = flown(BEND, 1, nil, 4)
	for _, steps in ipairs({ 1, 2 }) do
		local _, pts = flown(BEND, 1, nil, steps)
		local worst = 0
		for i = 1, math.min(#pts, #at60) do worst = math.max(worst, (pts[i] - at60[i]).Magnitude) end
		check(worst < 0.3, 240 / steps .. " FPS: " .. worst .. " studs apart at most")
	end
end

section("the camera's start, its limits, the key let go at the end")
do
	-- (the camera a little off where the way wants it: turned there, not set)
	local want = CamPlan.steerYaw(BEND, 1)
	local st = CamPlan.newSteer(BEND, 1, want + math.rad(12))
	local y1 = CamPlan.steer(st, 0, 0, 1 / 60, 16, 0)
	check(math.abs(wrap(y1 - want)) > math.rad(6) and math.abs(wrap(y1 - want)) < math.rad(12), "12 degrees off: turned a little in the first frame (" .. math.deg(wrap(y1 - want)) .. ")")
	for _ = 1, 20 do CamPlan.steer(st, 0, 0, 1 / 60, 16, 0) end
	near(wrap(CamPlan.steer(st, 0, 0, 1 / 60, 16, 0) - want), 0, math.rad(0.5), "and there soon")
	-- (half a turn away: at most RATE a second, the short way round)
	st = CamPlan.newSteer({ V(0, Y, 0), V(0, Y, 10) }, 0, math.rad(170))
	local last, fastest, sum = math.rad(170), 0, 0
	for _ = 1, 40 do
		local y = CamPlan.steer(st, 0, 0, 1 / 60, 0, 0)
		fastest, sum, last = math.max(fastest, math.abs(wrap(y - last)) * 60), sum + wrap(y - last), y
	end
	check(fastest <= math.rad(720) + 1e-6, "at most 720 degrees a second: " .. math.deg(fastest))
	near(math.deg(sum), -170, 1, "the short way round, not past it")
	-- (seen from above no two points on the same spot: Recipes.steered leaves the doubles out)
	eq(Recipes.steered({ V(0, Y, 0), V(0, Y, 0), V(0, Y + 4, 0.01) }, body, 1), nil, "points all on one spot: nothing to steer along")
	eq(#Recipes.steered({ V(0, Y, 0), V(0, Y, 0), V(3, Y, 0), V(6, Y + 2, 0) }, body, 1).script[1].path, 3, "a double left out")
	-- (in the air: a body that arrives at a point with its key let go in time stands still over it, and the key isn't tapped
	-- on and off there)
	local rest, x, v, presses, was = {}, 0, 16, 0, true
	for _ = 1, 120 do
		local held = CamPlan.holds(rest, 5 - x, v)
		if held and not was then presses = presses + 1 end
		was = held
		for _ = 1, 4 do
			local e = (held and (x < 5 and 16 or -16) or 0) - v
			local m = math.min(math.abs(e) * Force.GAIN, Force.CAP_AIR / 240)
			v = v + (e < 0 and -m or m)
			x = x + v / 240
		end
	end
	near(x, 5, 0.3, "it stops at the point (" .. x .. ")")
	check(presses <= 2, "without tapping the key (" .. presses .. ")")
end

finish()
