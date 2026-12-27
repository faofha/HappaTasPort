-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: off a ladder of plain bars: turned away from while hanging on it Roblox lets go, stands
-- the body up on the bar under its middle, and it can jump from there (headless; the frames of a player's recording)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local V = Vector3.new
M.exactParts = true
local folder = Instance.new("Folder")
folder.Name = "AutoBarsWorld"
folder.Parent = workspace
local C = V(1000, 200, 0) - V(178.62, 700.1, -64.42)
local function at(size, x, y, z)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = "Bar", true, size, V(x, y, z) + C
	p.Parent = folder
	return p
end
for y = 691.6, 707.6, 2 do at(V(5, 1, 1), 178.62, y, -63.92) end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local world = E.trajectory:world()

-- (240 steps a second in frames of 1 - 2: { yaw of the camera, height, z, state })
local REC = {
	{ -5.09, 701.115, -64.865, 12 }, { -4.98, 701.162, -64.865, 12 }, { -3.68, 701.255, -64.865, 12 }, { -0.87, 701.302, -64.865, 12 },
	{ 6.65, 701.442, -64.865, 12 }, { 14.76, 701.489, -64.865, 12 }, { 23.14, 701.535, -64.865, 12 }, { 35.54, 701.629, -64.865, 12 },
	{ 47.46, 701.670, -64.986, 8 }, { 56.44, 701.877, -65.193, 8 }, { 62.65, 701.986, -65.302, 8 }, { 64.89, 702.218, -65.389, 8 },
	{ 64.37, 702.328, -65.410, 8 }, { 59.70, 702.537, -65.422, 8 }, { 54.78, 702.636, -65.416, 8 }, { 48.73, 702.732, -65.408, 3 },
	{ 37.90, 703.173, -65.392, 3 }, { 30.98, 703.615, -65.376, 3 }, { 23.88, 703.836, -65.368, 5 } }
local STEPS = { 1, 2, 1, 3, 1, 1, 2, 1, 2, 1, 2, 1, 2, 1, 1, 2, 2, 1 }

section("turned away from the bars: let go when the rays along the look no longer count, stood up, jumped")
do
	local st = table.clone(body)
	st.pos = V(178.449, REC[1][2], REC[1][3]) + C
	st.vel, st.onFloor, st.state, st.offTime = V(0, 11.2, 0), false, "Climbing", 0
	st.climb = { n = V(0, 0, -1), top = 708.1 + C.Y, p = V(178.449, REC[1][2], -64.42) + C, plain = true }
	st.frameSteps, st.autoRotate = STEPS, false
	local script, t, times = {}, 0, { 0 }
	for i, r in ipairs(REC) do
		local a = math.rad(r[1])
		local look = V(math.sin(a), 0, math.cos(a))
		script[i] = { t = t, face = look, move = i < 17 and look or nil, tap = i == 16 or nil }
		t = t + (STEPS[i] or 1) / 240
		times[i + 1] = t
	end
	local pts, info = Sim.run(st, { script = script }, world, { time = t, every = 1 / 240 })
	local function atT(q) for i = 1, #pts do if pts.t[i] >= q - 1e-6 then return pts[i] - C end end return pts[#pts] - C end
	-- (let go of, the bars push the body out: Roblox over three steps, the sim in one)
	for i, r in ipairs(REC) do
		local p = atT(times[i])
		local say2 = string.format("%d: %.3f %.3f, recorded %.3f %.3f", i, p.Y, p.Z, r[2], r[3])
		check(math.abs(p.Y - r[2]) < 0.15 and math.abs(p.Z - r[3]) < (i == 10 and 0.4 or 0.15), say2)
	end
	check(info.jumped, "jumped")
end

section("hanging on a ledge under a ceiling, turned right round at once: stood up on it, and walked on over it")
do
	local C2 = V(1100, 200, 0) - V(114.5, 160.1, -129.42)
	for _, b in ipairs({ { 163.6, -130.42 }, { 159.6, -128.42 }, { 165.6, -127.42 }, { 155.6, -128.42 }, { 161.6, -125.42 }, { 158.6, -125.42 }, { 151.6, -130.42 } }) do
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Position = "Slab", true, V(16, 1, 2), V(114.5, b[1], b[2]) + C2
		p.Parent = folder
	end
	-- (seconds after the turn: { height, z })
	local REC2 = { { 0.033, 161.967, -129.148 }, { 0.056, 162.683, -128.657 }, { 0.106, 163.033, -127.868 }, { 0.153, 163.085, -127.082 } }
	local st = table.clone(body)
	st.pos = V(114.513, 161.017, -129.529) + C2
	st.vel, st.onFloor, st.state, st.offTime = V(0, 0, 0), false, "Climbing", 0
	st.climb = { n = V(0, 0, -1), top = 160.1 + C2.Y, p = V(114.513, 161.017, -129.42) + C2, plain = true }
	st.frameSteps, st.stepsPerFrame, st.autoRotate = nil, 2, false
	local look = V(math.sin(math.rad(170.27)), 0, math.cos(math.rad(170.27)))
	local pts = Sim.run(st, { script = { { t = 0, face = look, move = -look } } }, E.trajectory:world(), { time = 0.17, every = 1 / 240 })
	for _, r in ipairs(REC2) do
		local p = nil
		for i = 1, #pts do if not p and pts.t[i] >= r[1] - 1e-6 then p = pts[i] - C2 end end
		p = p or pts[#pts] - C2
		check(math.abs(p.Y - r[2]) < 0.35 and math.abs(p.Z - r[3]) < 0.25, string.format("%.3f s: %.3f %.3f, recorded %.3f %.3f", r[1], p.Y, p.Z, r[2], r[3]))
	end
end

section("hanging on bars, turned with and without a key: measured")
do
	-- (each frame: steps, degrees turned, along the bars, over the last bar's top, out of its face, still climbing)
	local TURNED = {
		{ "top D 42 fast", true, {
			{ 1, 0.0, -0.99, 1.02, 0.49, true }, { 2, 0.0, -0.99, 1.11, 0.49, true }, { 1, 0.9, -0.99, 1.16, 0.49, true }, { 1, 6.7, -0.99, 1.20, 0.49, true }, 
			{ 1, 13.1, -0.99, 1.25, 0.49, true }, { 1, 18.9, -0.99, 1.29, 0.49, true }, { 2, 25.3, -0.99, 1.39, 0.49, true }, { 1, 28.2, -0.99, 1.44, 0.51, true }, 
			{ 1, 34.1, -0.99, 1.48, 0.58, true }, { 1, 39.9, -0.98, 1.58, 0.65, false }, { 1, 41.3, -0.96, 1.71, 0.71, false }, { 2, 40.5, -0.90, 1.98, 0.75, false }, 
			{ 1, 41.2, -0.87, 2.10, 0.76, false }, { 1, 41.1, -0.83, 2.21, 0.77, false }, { 1, 41.1, -0.79, 2.30, 0.79, false }, { 1, 41.0, -0.74, 2.39, 0.80, false }, 
			{ 1, 41.1, -0.70, 2.46, 0.81, false }, { 1, 41.1, -0.66, 2.53, 0.82, false }, { 2, 40.2, -0.57, 2.63, 0.84, false }, { 1, 41.5, -0.53, 2.68, 0.86, false }, 
			{ 1, 41.6, -0.49, 2.72, 0.87, false }, } },
		{ "top D 50 fast", true, {
			{ 1, 0.0, -0.01, 1.00, 0.42, true }, { 2, 0.0, -0.01, 1.09, 0.42, true }, { 1, 0.8, -0.01, 1.14, 0.42, true }, { 1, 6.5, -0.01, 1.18, 0.42, true }, 
			{ 1, 12.1, -0.01, 1.23, 0.42, true }, { 1, 17.5, -0.01, 1.27, 0.42, true }, { 2, 26.4, -0.01, 1.37, 0.48, true }, { 1, 32.4, -0.01, 1.42, 0.54, true }, 
			{ 1, 38.1, -0.01, 1.46, 0.61, true }, { 1, 44.4, 0.00, 1.56, 0.69, false }, { 2, 48.5, 0.04, 1.83, 0.81, false }, { 1, 49.0, 0.07, 1.96, 0.82, false }, 
			{ 1, 49.2, 0.10, 2.08, 0.84, false }, { 2, 48.3, 0.16, 2.29, 0.86, false }, { 1, 49.2, 0.20, 2.38, 0.88, false }, { 1, 49.4, 0.23, 2.46, 0.89, false }, 
			{ 1, 49.6, 0.27, 2.54, 0.90, false }, { 1, 49.7, 0.30, 2.61, 0.92, false }, { 1, 49.8, 0.33, 2.68, 0.93, false }, { 2, 49.6, 0.40, 2.81, 0.95, false }, } },
		{ "top D 90 fast", true, {
			{ 1, 0.0, 0.16, 0.97, 0.42, true }, { 1, 0.0, 0.16, 1.01, 0.42, true }, { 1, 0.6, 0.16, 1.05, 0.42, true }, { 1, 6.0, 0.16, 1.10, 0.42, true }, 
			{ 1, 11.7, 0.16, 1.15, 0.42, true }, { 1, 17.0, 0.16, 1.19, 0.42, true }, { 1, 19.8, 0.16, 1.24, 0.42, true }, { 1, 25.6, 0.16, 1.28, 0.45, true }, 
			{ 1, 31.6, 0.16, 1.33, 0.52, true }, { 1, 37.7, 0.16, 1.38, 0.60, true }, { 1, 43.7, 0.17, 1.49, 0.68, false }, { 2, 47.2, 0.21, 1.76, 0.79, false }, 
			{ 1, 53.7, 0.23, 1.90, 0.85, false }, { 2, 59.3, 0.27, 2.14, 0.93, false }, { 1, 67.4, 0.29, 2.25, 0.97, false }, { 1, 74.1, 0.31, 2.36, 1.00, false }, 
			{ 1, 81.0, 0.33, 2.46, 1.02, false }, { 1, 86.5, 0.35, 2.56, 1.01, false }, { 1, 89.9, 0.37, 2.66, 1.02, false }, { 2, 89.8, 0.40, 2.84, 1.01, false }, 
			{ 1, 89.8, 0.42, 2.92, 1.01, false }, { 1, 89.8, 0.43, 3.00, 1.00, false }, } },
		{ "top none 50 fast", false, {
			{ 1, 0.0, 0.05, 0.95, 0.47, true }, { 1, 0.0, 0.05, 0.95, 0.47, true }, { 1, 0.8, 0.05, 0.95, 0.47, true }, { 2, 6.1, 0.05, 0.95, 0.47, true }, 
			{ 1, 10.3, 0.05, 0.95, 0.47, true }, { 1, 20.6, 0.05, 0.95, 0.47, true }, { 2, 25.9, 0.05, 0.95, 0.47, true }, { 1, 31.0, 0.05, 0.96, 0.51, true }, 
			{ 1, 36.7, 0.05, 0.96, 0.57, true }, { 1, 42.3, 0.05, 1.07, 0.64, false }, { 1, 46.6, 0.05, 1.23, 0.74, false }, { 1, 49.6, 0.05, 1.40, 0.80, false }, 
			{ 2, 49.7, 0.05, 1.75, 0.85, false }, { 1, 49.8, 0.05, 1.91, 0.86, false }, { 2, 49.9, 0.05, 2.18, 0.89, false }, { 1, 49.9, 0.05, 2.30, 0.90, false }, 
			{ 1, 49.9, 0.05, 2.42, 0.91, false }, { 1, 49.9, 0.05, 2.54, 0.93, false }, { 1, 49.9, 0.05, 2.65, 0.94, false }, { 1, 49.9, 0.05, 2.76, 0.95, false }, 
			{ 1, 49.9, 0.05, 2.86, 0.96, false }, } },
	}
	local C3 = V(1200, 300, 0)
	local function bar(size, at)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Position, p.Parent = "Bar", true, size, C3 + at, folder
	end
	for k = 0, 5 do bar(V(3, 1, 1), V(0, -0.5 - 2 * k, -0.5)) end
	bar(V(3, 11, 1), V(0, 6.5, -0.5))
	local w3 = E.trajectory:world()
	for _, c in ipairs(TURNED) do
		local rows = c[3]
		local r1 = rows[1]
		local st = table.clone(body)
		st.pos = C3 + V(r1[3], r1[4], r1[5])
		st.vel, st.onFloor, st.state, st.offTime = V(0, 0, 0), false, "Climbing", 0
		st.climb = { n = V(0, 0, 1), top = C3.Y, p = C3 + V(r1[3], r1[4], 0), plain = true, mid = C3, wide = 1.5 }
		local steps, script, at, t, letGo = {}, {}, {}, 0, nil
		for i, r in ipairs(rows) do
			local a = math.rad(180 + r[2])
			local look = V(math.sin(a), 0, math.cos(a))
			steps[i], at[i] = r[1], t
			script[i] = { t = t, face = look, move = c[2] and V(-look.Z, 0, look.X) or nil }
			if not r[6] and not letGo then letGo = t end
			t = t + r[1] / 240
		end
		st.frameSteps, st.autoRotate = steps, false
		local went = nil
		local pts = Sim.run(st, { script = script }, w3, { time = t, every = 1 / 240, trace = function(t0, pos, m, y, k, vel, s) if s ~= "Climbing" and not went then went = t0 end end })
		check(went and math.abs(went - letGo) < 0.013, c[1] .. ": let go at " .. tostring(went) .. ", measured " .. letGo)
		local far, out = 0, 0
		for i = 2, #rows do
			local p = nil
			for k = 1, #pts do if not p and pts.t[k] >= at[i] - 1e-6 then p = pts[k] - C3 end end
			if p then
				far = math.max(far, math.abs(p.X - rows[i][3]), math.abs(p.Y - rows[i][4]))
				out = math.max(out, math.abs(p.Z - rows[i][5]))
			end
		end
		check(far < 0.4, c[1] .. ": as high and as far (" .. far .. ")")
		check(out < 0.15, c[1] .. ": as far out (" .. out .. ")")
	end
end

finish()
