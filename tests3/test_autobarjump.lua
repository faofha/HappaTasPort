-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a wall of bars with a tall block on top: a player gets onto the bars through a gap hardly wider
-- than the body, turns away up on the last one (Roblox lets go and stands the body up on it) and jumps off it, round the walls
-- beside it onto a small step (headless; the frames of a player's recording)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Drive = __T3("world/auto/drive")
local Tight = __T3("world/auto/tight")
local Bounce = __T3("world/auto/bounce")
local CamPlan = __T3("world/auto/camplan")
local Way = __T3("world/auto/waymap")
local Sim = __T3("world/trajectory/sim")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local O = V(1200, 100, 0) - V(473.75, 0, -41.84)
local folder = Instance.new("Folder")
folder.Name = "AutoBarJumpWorld"
folder.Parent = workspace
-- { x, y, z, size, degrees round y }
local function add(x, y, z, size, deg)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size = "P", true, size
	p.CFrame = CFrame.new(V(x, y, z) + O) * CFrame.Angles(0, math.rad(deg), 0)
	p.Parent = folder
	return p
end
local bars = {}
for i, y in ipairs({ 70.4575, 72.4575, 74.4575, 76.4575 }) do bars[i] = add(473.75, y, -41.8447, V(1, 1, 3), -30) end
local lid = add(473.75, 83.4575, -41.8447, V(1, 11, 3), -30)
local start = add(482.9608, 65.4068, -45.448, V(1, 1, 3), -135)
local step1 = add(485.4354, 80.9068, -42.266, V(1, 1, 1), -135)
add(484.7283, 80.907, -42.9732, V(1, 1, 1), -135)
add(485.789, 80.907, -43.3267, V(1, 1, 2), -135)
add(475.1827, 79.4575, -43.3267, V(1, 21, 4), -120)
add(479.7291, 77.4575, -40.7017, V(1, 25, 2), -120)
add(480.309, 77.4068, -44.2105, V(0.5, 25, 3), -135)
add(480.8393, 77.4068, -44.7408, V(1, 25, 3), -135)
add(484.3749, 77.4068, -44.0338, V(2, 26, 1), -135)
add(483.4909, 85.4066, -43.1499, V(0.5, 10, 1), -135)
add(482.784, 84.9063, -40.6751, V(1, 10, 1), -135)
add(487.3045, 73.4066, -46.323, V(1, 17, 1), -150)
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local world = E.trajectory:world()
local N = V(0.8660254, 0, 0.5) -- (out of the bars' face)
local function dirOf(yaw) local a = math.rad(yaw) return V(math.sin(a), 0, math.cos(a)) end
local m = Floors.Map.new({ E.char.model }, 89)
m:scan(V(1160, 150, -40), V(1240, 210, 40))
m:split()
m:findLadders(true)
local L, fs, fb = m.ladderList[1], m.byPart[start], m.byPart[step1]
local t = Floors.bars(L)
-- (planning time in real seconds: the mock's clock stands still in a step)
local function slice()
	local t0 = M.realClock()
	return setmetatable({ sliceEnd = math.huge }, { __index = function(_, k) if k == "spent" then return M.realClock() - t0 end end })
end

-- (seconds after the frame before the key: { t, x, y, z }; the camera: { t, degrees })
local REC = {
	{ 0.028, 475.06, 78.24, -41.69 }, { 0.054, 475.52, 79.32, -41.64 }, { 0.089, 476.12, 80.44, -41.58 }, { 0.125, 476.65, 82.02, -41.41 }, { 0.161, 477.25, 83.68, -41.49 }, { 0.194, 477.75, 84.92, -41.67 },
	{ 0.232, 478.29, 86.06, -41.93 }, { 0.262, 478.73, 86.75, -42.09 }, { 0.292, 479.25, 87.33, -42.17 }, { 0.326, 479.78, 87.70, -42.14 }, { 0.355, 480.31, 87.84, -42.21 }, { 0.386, 480.80, 87.82, -42.27 },
	{ 0.415, 481.26, 87.63, -42.36 }, { 0.447, 481.78, 87.21, -42.47 }, { 0.478, 482.32, 86.58, -42.47 }, { 0.511, 482.60, 85.91, -42.22 }, { 0.540, 482.97, 85.07, -42.05 }, { 0.564, 483.36, 84.21, -41.95 },
	{ 0.593, 483.81, 83.06, -41.87 }, { 0.622, 484.28, 82.93, -41.88 }, { 0.650, 484.73, 83.84, -41.99 } }
local CAM = {
	{ 0.0060, 174.4 }, { 0.0130, 174.4 }, { 0.0170, 174.4 }, { 0.0220, 174.4 }, { 0.0280, 174.4 }, { 0.0300, 174.4 }, { 0.0330, 174.4 }, { 0.0400, 174.4 }, { 0.0440, 174.4 },
	{ 0.0480, 174.4 }, { 0.0541, 174.4 }, { 0.0601, 174.3 }, { 0.0641, 174.9 }, { 0.0701, 174.9 }, { 0.0771, 175.6 }, { 0.0841, 176.6 }, { 0.0888, 177.4 }, { 0.0948, 179.4 },
	{ 0.1018, -178.7 }, { 0.1088, -177.7 }, { 0.1158, -175.7 }, { 0.1178, -175.0 }, { 0.1248, -171.7 }, { 0.1308, -169.7 }, { 0.1378, -167.3 }, { 0.1448, -165.3 }, { 0.1488, -164.7 },
	{ 0.1548, -162.6 }, { 0.1608, -161.6 }, { 0.1638, -160.5 }, { 0.1707, -158.7 }, { 0.1757, -157.7 }, { 0.1817, -156.7 }, { 0.1868, -156.2 }, { 0.1938, -155.2 }, { 0.1988, -154.5 },
	{ 0.2048, -154.0 }, { 0.2098, -154.0 }, { 0.2158, -153.7 }, { 0.2247, -157.5 }, { 0.2317, -158.6 }, { 0.2367, -160.1 }, { 0.2417, -161.9 }, { 0.2466, -162.9 }, { 0.2496, -164.6 },
	{ 0.2569, -166.7 }, { 0.2619, -168.7 }, { 0.2669, -171.1 }, { 0.2719, -172.4 }, { 0.2779, -175.0 }, { 0.2829, -177.7 }, { 0.2889, 179.3 }, { 0.2919, 178.4 }, { 0.2979, 175.0 },
	{ 0.3029, 173.4 }, { 0.3109, 175.4 }, { 0.3169, 176.4 }, { 0.3209, 177.0 }, { 0.3258, 178.4 }, { 0.3318, 179.7 }, { 0.3354, -179.7 }, { 0.3404, -178.4 }, { 0.3473, -176.4 },
	{ 0.3483, -176.0 }, { 0.3553, -174.4 }, { 0.3602, -173.0 }, { 0.3652, -172.4 }, { 0.3712, -171.1 }, { 0.3761, -170.0 }, { 0.3811, -169.4 }, { 0.3861, -169.0 }, { 0.3930, -168.4 },
	{ 0.3980, -168.0 }, { 0.4010, -168.0 }, { 0.4059, -168.0 }, { 0.4119, -168.0 }, { 0.4149, -168.0 }, { 0.4208, -168.0 }, { 0.4258, -168.0 }, { 0.4307, -168.4 }, { 0.4382, -169.0 },
	{ 0.4412, -169.4 }, { 0.4472, -170.0 }, { 0.4523, -171.1 }, { 0.4573, -172.7 }, { 0.4633, -174.4 }, { 0.4694, -176.4 }, { 0.4734, -177.7 }, { 0.4784, 179.7 }, { 0.4845, 177.5 },
	{ 0.4885, 175.7 }, { 0.4946, 173.3 }, { 0.4996, 171.9 }, { 0.5046, 170.3 }, { 0.5107, 168.1 }, { 0.5157, 167.2 }, { 0.5207, 166.0 }, { 0.5258, 166.0 }, { 0.5308, 166.0 },
	{ 0.5362, 166.0 }, { 0.5403, 166.0 }, { 0.5453, 166.3 }, { 0.5503, 167.1 }, { 0.5523, 167.1 }, { 0.5583, 168.2 }, { 0.5633, 169.6 }, { 0.5643, 169.6 }, { 0.5703, 171.1 },
	{ 0.5743, 172.1 }, { 0.5783, 173.4 }, { 0.5843, 175.4 }, { 0.5893, 176.7 }, { 0.5933, 177.7 }, { 0.5993, 179.7 }, { 0.6043, -177.4 }, { 0.6073, -176.0 }, { 0.6123, -173.0 },
	{ 0.6183, -170.0 }, { 0.6223, -168.4 }, { 0.6273, -165.6 }, { 0.6334, -162.6 }, { 0.6352, -161.9 }, { 0.6411, -159.8 }, { 0.6451, -158.0 }, { 0.6501, -157.7 }, { 0.6550, -157.0 },
	{ 0.6609, -157.0 }, { 0.6639, -157.0 }, { 0.6719, -157.8 }, { 0.6799, -158.1 } }

section("the sim: turned away on the last bar it lets go, stands up on it, jumps off it, past the walls onto the step")
do
	local st = table.clone(body)
	st.pos = V(474.847, 78.142, -41.721) + O
	st.vel, st.onFloor, st.state, st.offTime = V(0, 0, 0), false, "Climbing", 0
	st.climb = { n = N, top = 88.96 + O.Y, p = st.pos - N * 0.512, plain = true, face = -dirOf(-145.39) }
	st.frameSteps, st.stepsPerFrame, st.autoRotate = nil, 1, false
	local script, tapped = { { t = 0, face = dirOf(-145.39) } }, false
	for _, c in ipairs(CAM) do
		local look = dirOf(c[2])
		local tap = c[1] >= 0.0948 and not tapped
		tapped = tapped or tap
		script[#script + 1] = { t = c[1], face = look, move = V(-look.Z, 0, look.X), tap = tap or nil }
	end
	local pts, info = Sim.run(st, { script = script }, world, { time = 0.8, every = 1 / 240 })
	check(info.jumped, "jumped")
	local worst = 0
	for _, r in ipairs(REC) do
		local p = nil
		for i = 1, #pts do if not p and pts.t[i] >= r[1] - 1e-6 then p = pts[i] - O end end
		p = p or pts[#pts] - O
		local d = (p - V(r[2], r[3], r[4])).Magnitude
		-- (from 0.6 s on it comes down on the step's edge, 0.35 studs apart from the start: over it or down its side first, 0.04 s)
		local far = r[1] < 0.6 and 0.7 or 1.5
		if r[1] < 0.6 then worst = math.max(worst, d) end
		check(d < far, string.format("%.3f s: %.2f %.2f %.2f, recorded %.2f %.2f %.2f", r[1], p.X, p.Y, p.Z, r[2], r[3], r[4]))
	end
	near((pts[#pts] - O).Y, 84.4, 0.1, "it stands on the step")
	-- (the game let go some 0.01 s later than the sim: up to 0.6 lower in the first steps)
	check(worst < 0.7, "never far off (" .. worst .. ")")
end

section("a wall beside the bars: deeper in it than that it is held up once it is out of the bars")
do
	-- (0.2 studs nearer to the wall than recorded: live 0.17 - 0.22 deep it was stopped and pushed out, 0.16 slid on past it)
	local U = V(-0.5, 0, 0.8660254)
	local function go(by, limit)
		local st = table.clone(body)
		st.pos = V(474.847, 78.142, -41.721) + O + U * by
		st.vel, st.onFloor, st.state, st.offTime = V(0, 0, 0), false, "Climbing", 0
		st.climb = { n = N, top = 88.96 + O.Y, p = st.pos - N * 0.512, plain = true, face = -dirOf(-145.39) }
		st.frameSteps, st.stepsPerFrame, st.autoRotate = nil, 1, false
		local script = { { t = 0, face = dirOf(-145.39) } }
		for _, c in ipairs(CAM) do
			local look = dirOf(c[2])
			script[#script + 1] = { t = c[1], face = look, move = V(-look.Z, 0, look.X) }
		end
		script[18].tap = true
		local was = Sim.OFF_BARS_WALL
		Sim.OFF_BARS_WALL = limit or was
		local pts = Sim.run(st, { script = script }, world, { time = 0.2, every = 1 / 240 })
		Sim.OFF_BARS_WALL = was
		return (pts[#pts] - st.pos):Dot(N), (pts[#pts] - st.pos):Dot(U)
	end
	local as, asU = go(0)
	local free, freeU = go(0, 0.6)
	check(math.abs(as - free) < 0.02 and math.abs(asU - freeU) < 0.02, "as recorded the wall leaves it alone")
	local held, heldU = go(-0.2)
	local past, pastU = go(-0.2, 0.6)
	check(heldU - pastU > 0.05, string.format("nearer to it it is pushed out (%.2f, without %.2f)", heldU, pastU))
end

section("the bars as a side to hang on")
do
	eq(#m.ladderList, 1, "one ladder")
	check(t and t.plain and t.truss and t.part == bars[4], "up to the last bar under the block")
	near(t.y, 76.9575 + O.Y, 1e-3, "its top")
	near(t.foot, 69.9575 + O.Y, 1e-3, "and its foot")
	eq(Floors.bars(L), t, "the same every time")
	for _, f in ipairs(m.floors) do eq(#(f.ladders or {}), 0, "nobody climbs up past the block") end
	eq(m.byPart[bars[2]].rung, true, "a thin bar is no platform")
	eq(m.byPart[lid].rung, nil, "the block on top could be one")
	-- (bars without a tall block: a ladder as before)
	eq(Floors.bars({ rungs = { L.rungs[1], L.rungs[2], L.rungs[3], L.rungs[4] }, lo = L.lo, y = L.y }), nil, "no block on top: a ladder to climb up")
	local goals = Tight.goals({ to = t, truss = t, p = fs.c, on = fb.c }, body)
	eq(#goals, 1, "only the side the way on goes from")
	check(goals[1] and goals[1].n:Dot(N) > 0.99, "that one")
	near(goals[1].floor.y, t.foot + Tight.UP - G, 1e-3, "from its foot up")
	eq(#Tight.goals({ to = t, truss = t, p = fs.c }, body), 2, "no way on known: both long sides, never its narrow ends")
	local h = Bounce.hang(t, N, 0.2, body, world)
	near(h.hi, t.y + Bounce.BARS_OVER, 1e-6, "it hangs up over the last bar")
	check(not h.shut and h.out == Bounce.BARS_OUT and h.lo > t.rungs[1].y, "with a bar under it to stand up on")
end

section("the way ahead goes over them")
local way
do
	way = Way.new(m, body, fb, fb.c, world, {})
	way:solve()
	eq(#way.bars, 1, "they are part of it")
	local list, there = way:ahead(fs, fs.c)
	check(there, "it gets there")
	-- (once the hops straight up, 15 studs, didn't work)
	for _ = 1, 12 do
		if list[1] and list[1].b == way.bars[1] then break end
		for _, x in ipairs(way.out[way:find(fs)] or {}) do if x.b ~= way.bars[1] then way:none(x) end end
		way:solve()
		list = way:ahead(fs, fs.c)
	end
	eq(list[1] and list[1].b, way.bars[1], "onto the bars")
	eq(list[2] and list[2].a, way.bars[1], "and off them")
	-- (stood up on the last bar, not from as low as it hangs: no hop is needed)
	check(list[2] and list[2].doubt == Way.DOUBT.hang and list[2].b.y < t.y + 6, "a jump from the last bar")
	eq(way:find(t), way.bars[1], "found again from a plan's own map")
	eq(way:stands(m.byPart[bars[2]]), false, "nobody stands on a bar")
end

section("a route: the jump off them is looked for as the way ahead says")
do
	local r = Route.new(m, fs, fs.c, fb, fb.c, body, world, {})
	r.way = way
	r:run()
	r.order = r.order or { fs }
	local c = nil
	for _ = 1, 12 do
		if r:ahead(nil) == nil then break end
		local pair = r:ahead(nil)
		if pair then for _, x in ipairs(way.out[way:find(pair.a)] or {}) do if x.b == way:find(pair.b) then way:none(x) end end end
	end
	check(r.hangNext ~= nil, "it goes onto them next")
	c = r:bounceNext(true)
	check(c and c.a == fs and c.over.plain and c.over.part == bars[4], "that is the one looked for")
	check(c and c.b and c.b.y < 82 + O.Y and c.b ~= fs, "onto one of the steps")
	local was = Bounce.chain
	Bounce.chain = function() return nil, 3 end
	local link = nil
	for _, x in ipairs(way.out[way.bars[1]] or {}) do if c and x.b == way:find(c.b) then link = x end end
	local before = link and link.cost
	eq(c and r:bounce(c, nil), false, "nothing found")
	check(link and link.cost > before, "it counts longer on the way ahead")
	-- (every platform from there tried)
	local onto = r.hangNext and r.hangNext.l
	before = onto and onto.cost
	Bounce.chain = function() return nil, 3 end
	local left = nil
	for _ = 1, 12 do
		r.bounced = 0
		left = r:bounceNext(true)
		if not left then break end
		r:bounce(left, nil)
	end
	eq(left, false, "nothing left to try off them")
	check(onto and onto.cost > before, "the way onto them counts longer")
	r.hangNext = nil
	eq(r:bounceNext(true), nil, "the way goes over none next: none")
	Bounce.chain = was
end

section("through the gap onto them")
do
	local goal = Tight.goals({ to = t, truss = t, p = fs.c, on = fb.c }, body)[1]
	local slits = Tight.slits(fs, goal.floor, body, world, {})
	check(slits and #slits > 0, "a way hardly wider than the body")
	local through = false
	for _, w in ipairs(slits or {}) do
		for k = 2, #w.points do
			for i = 0, 10 do
				local q = w.points[k - 1]:Lerp(w.points[k], i / 10) - O
				if (V(q.X, 0, q.Z) - V(480.2, 0, -42.3)).Magnitude < 0.4 then through = true end
			end
		end
	end
	check(through, "between the two walls")
end

section("the search takes those ways too")
do
	local was, asked = Tight.slits, 0
	Tight.slits = function(...) asked = asked + 1 return was(...) end
	Tight.search({ kind = "wrap", from = fs, to = t, truss = t, p = fs.c, on = fb.c }, body, world, slice(), { time = 0.2 })
	Tight.slits = was
	eq(asked, 1, "asked for the one side")
end

section("off them onto the step, planned")
local rec
do
	local step = { kind = "wrap", from = fs, to = fb, over = t, p = fs.c, q = fb.c, time = 0 }
	local h = Bounce.hang(t, N, 0, body, world)
	local list = nil
	for _, seed in ipairs({ 6, 7 }) do
		list = list or Bounce.leg(step, h, Tight.goals(step, body), body, world, slice(), { time = 14, seed = seed })
	end
	rec = list and list[1]
	check(rec ~= nil, "found")
	if rec then
		check(rec.steady > 0.4, "steady (" .. rec.steady .. ")")
		check(rec.look:Dot(-N) > math.cos(math.rad(Bounce.BARS_TURN + 1)), "hanging it looks at the bars")
		local taps = 0
		for _, sg in ipairs(rec.script) do if sg.tap then taps = taps + 1 end end
		eq(taps, 1, "one jump")
		check(rec.script[2].t >= Bounce.BARS_TAP[1] and rec.script[2].t <= Bounce.BARS_TAP[2], "once it stands on the bar")
		local top = -math.huge
		for _, p in ipairs(rec.pts) do top = math.max(top, p.Y) end
		check(rec.below and rec.below <= rec.y - 2 and rec.belowAir ~= nil, "lower than that only once it has jumped")
		check(top > 86.5 + O.Y, "higher than a jump from below could (" .. top - O.Y .. ")")
	end
	-- (nothing goes round the corner of bars)
	local was, calls = Bounce.leg, 0
	Bounce.leg = function() calls = calls + 1 return nil, 1 end
	eq((Bounce.on(step, h, body, world, nil, {})), nil, "no way: none")
	eq(calls, 2 * #Bounce.spots(h, body, world), "looked for from every spot twice, never round a corner")
	Bounce.leg = was
end

section("the ways off them: turned far enough, not grazing a wall")
do
	local step = { kind = "wrap", from = fs, to = fb, over = t, p = fs.c, q = fb.c, time = 0 }
	local h = Bounce.hang(t, N, -0.5, body, world)
	local goal = Tight.goals(step, body)[1]
	local a = h.face + N * 1.1
	-- (D held the camera looks a quarter turn to the left of the way: a way `deg` off the bars' line needs that much of a turn)
	local function ask(deg)
		local c, s = math.cos(math.rad(deg)), math.sin(math.rad(deg))
		local d = N * c + h.u * s
		return Bounce.recipe({ y = 78 + O.Y, lat = -0.5, a = 0, k = 0, jump = true, side = 1, tap = 0.13, key = 0.05, turn = 0.3, points = { a, a + d * 4, fb.c } }, step, h, goal, body)
	end
	local worst, some = 90, 0
	for deg = -90, 90, 5 do
		local r = ask(deg)
		if r then
			some = some + 1
			local look = CamPlan.dir(CamPlan.steerYaw(r.script[1].path, 1))
			worst = math.min(worst, math.deg(math.acos(math.clamp(look:Dot(-N), -1, 1))))
		end
	end
	check(some > 0 and some < 37, "some of the ways only (" .. some .. ")")
	check(worst >= Bounce.BARS_FREE - 0.1, "none that turns less than it takes to let go at once (" .. worst .. ")")
	if rec then
		eq(Tight.scrapes(step, rec, body, world), 0, "the one found touches no wall on its way")
		-- (a wall a little nearer to its way: the sim's thinner body still gets past, the game's does not)
		local far = nil
		for _, p in ipairs(folder:GetChildren()) do if (p.Position - (V(479.7291, 77.4575, -40.7017) + O)).Magnitude < 0.01 then far = p end end
		local was, near1 = far.CFrame, nil
		local n = was.LookVector
		for _, by in ipairs({ 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4 }) do
			for _, way in ipairs({ n, -n, was.RightVector, -was.RightVector }) do
				far.CFrame = was + way * by
				local share = Tight.scrapes(step, rec, body, world)
				if share > 0 and not near1 then near1 = share end
			end
		end
		far.CFrame = was
		check(near1 and near1 > 0 and near1 <= 1, "with that wall nearer it does (" .. tostring(near1) .. ")")
		eq(Tight.scrapes(step, rec, body, world), 0, "and with the wall back none again")
		-- (one that only just clears the walls counts half)
		local h2, was, share = rec.hold, Bounce.BARS_GRAZE, {}
		for _, k in ipairs({ 1, 0.5 }) do
			Bounce.BARS_GRAZE = k
			local errors = Bounce.ERRORS
			local wide = {}
			for _, e in ipairs(errors) do wide[#wide + 1] = e.wide and { wide = 3 } or e end
			Bounce.ERRORS = wide
			share[k] = Bounce.steady(step, h2, goal, rec, body, world, nil, 0)
			Bounce.ERRORS = errors
		end
		Bounce.BARS_GRAZE = was
		check(share[1] > 0, "a steady way")
		near(share[0.5], share[1] / 2, 1e-6, "which counts half when a wider body misses")
	end
end

section("the spots it can jump off")
do
	local h = Bounce.hang(t, N, 0.1, body, world)
	local spots = Bounce.spots(h, body, world)
	eq(#spots, 3, "either end and where it hangs")
	near(spots[2].lat, Bounce.BARS_LATS[1], 1e-9, "then the end by the wall")
	eq(spots[1], h, "where it hangs first")
	-- (a post on the last bar: no way along it to that end)
	local post = add(473.75, 79, -41.8447, V(1, 1, 1), 0)
	post.Position = h.face + h.n * 0.6 + h.u * 1.2 + V(0, t.y + 2, 0)
	post.Size = V(0.3, 4, 0.3)
	local world2 = E.trajectory:world()
	local got = Bounce.spots(h, body, world2)
	eq(#got, 2, "not past something in the way")
	near(got[2].lat, Bounce.BARS_LATS[1], 1e-9, "the other end still")
	post:Destroy()
	eq(#Bounce.spots({ truss = {}, lat = 0 }, body, world), 1, "a truss: only where it hangs")
end

section("the follower: walks along the last bar to where the way starts")
do
	local h = Bounce.hang(t, N, -0.5, body, world)
	local r = { hold = h, lat = -0.5, y = 78.1 + O.Y, look = -N, script = { { t = 0, face = -N } }, name = "sampled", sampled = true, p = fs.c, aim = fb.c }
	local step = { kind = "wrap", from = fs, to = fb, over = t, p = fs.c, q = fb.c, time = 2, recipes = { r }, index = 1, script = r.script, recipe = "sampled" }
	local function drive() local d = Drive.new({ step }, body) d:hold(r) return d end
	local function at(lat, climbing, floor)
		return { pos = h.face + h.n * 0.55 + h.u * lat + V(0, (climbing and 78.1 or 79.8) + O.Y, 0), vel = V(0, 0, 0), vy = 0, onFloor = floor or false, climbing = climbing, look = -N, shiftLocked = true, lag = 1 }
	end
	local dt = 1 / 240
	local d = drive()
	local c = d:alongBars(at(0.6, true), h, dt)
	check(c and c.w and c.d and not c.a and not c.s, "up and to the side: W and D")
	check(c and c.exact, "to the letter")
	local lat, frames = 0.6, 0
	while frames < 500 do
		frames = frames + 1
		c = d:alongBars(at(lat, false, true), h, dt)
		if not c.d then break end
		lat = lat - 16 * 0.7 * dt
	end
	check(lat <= -0.5 + Drive.ALONG_STOP + 0.06 and lat > -0.5, "the side key let go a little before the spot (" .. lat .. ")")
	check(not c.w and not c.s and not c.a and not c.d, "then no key at all")
	-- (standing too long: a tap of W to get hold of them again)
	local taps = 0
	for _ = 1, 40 do c = d:alongBars(at(-0.45, false, true), h, dt) if c.w then taps = taps + 1 end end
	check(taps > 0 and taps < 30, "standing there: W, a tap at a time (" .. taps .. ")")
	local held = 0
	for _ = 1, 60 do
		c = d:alongBars(at(-0.45, true), h, dt)
		if not c then break end
		held = held + 1
	end
	check(held * dt >= Drive.ALONG_ON - 2 * dt and held * dt < Drive.ALONG_ON + 0.02, "hanging again it waits a moment (" .. held * dt .. ")")
	eq(d:alongBars(at(-0.45, true), h, dt), nil, "then it is done with it")
	-- (a wall holds it up before the spot: good enough)
	d = drive()
	lat, frames, c = 0.6, 0, nil
	while frames < 500 do
		frames = frames + 1
		c = d:alongBars(at(lat, false, true), h, dt)
		if not c.d then break end
		lat = math.max(-0.2, lat - 16 * 0.7 * dt)
	end
	check(frames < 200, "held up by a wall it stops there")
	-- (there already, and the other way round)
	eq(drive():alongBars(at(-0.45, true), h, dt), nil, "near enough: nothing to do")
	c = drive():alongBars(at(-1.1, true), h, dt)
	check(c and c.a and not c.d, "from the other side: A")
	-- (off them, or never there)
	d = drive()
	d:alongBars(at(0.6, true), h, dt)
	local low = at(0.6, false)
	low.pos = low.pos - V(0, low.pos.Y - h.lo + 3, 0)
	d:alongBars(low, h, dt)
	eq(d.event and d.event.event, "replan", "fallen off them: planned anew")
	d = drive()
	for k = 1, 240 * 4 do if d.event then break end d:alongBars(at(0.6 - (k % 2) * 0.1, false, true), h, dt) end
	eq(d.event and d.event.event, "replan", "never there: planned anew")
end

section("the follower: stands on the bar until it jumps")
if rec then
	local step = { kind = "wrap", from = fs, to = fb, over = t, p = fs.c, q = fb.c, time = 2, recipes = { rec }, index = 1, script = rec.script, recipe = "sampled" }
	local d = Drive.new({ step }, body)
	d:hold(rec)
	local pos = rec.hold.face + rec.hold.n * rec.hold.out + V(0, rec.y, 0)
	local s = { pos = pos, vel = V(0, 0, 0), vy = 0, onFloor = false, climbing = true, look = rec.look, shiftLocked = true, lag = 1 }
	for _ = 1, 40 do d:frame(s, 1 / 60) if d.phase ~= "hold" then break end end
	eq(d.phase, "script", "there")
	s.climbing = false
	local at = nil
	for k = 1, 64 do
		-- (let go of them it falls a frame, then stands)
		s.onFloor = k > 1
		local c = d:frame(s, 1 / 240)
		if c and c.space and not at then at = d.clock end
	end
	eq(d.event, nil, "standing on the bar is no miss")
	check(at and at >= rec.script[2].t - 1e-6 and at < rec.script[2].t + 1 / 240 + 1e-6, "Space when it is to jump, not before (" .. tostring(at) .. ")")
end

finish()
