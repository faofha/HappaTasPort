-- ================================================================================================
-- TASpectrum 3.35, Auto Complete: the wallhop (world/auto/recipes Recipes.joinOf / Recipes.wallhops, world/auto/moves
-- kind "hop", world/auto/drive's turn timed by the legs). A wall of two parts, one on top of the other: walking into
-- it, jumping and turning the camera ~90 degrees while falling with the legs at the join lands the body on the lower
-- part's top inside the wall (the floor rays start inside the upper part) and the held Space jumps again (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
M.turnedBounds = true -- (a turned box queries as turned, like live: a wallhop turn widens the body into the wall)
local folder = Instance.new("Folder")
folder.Name = "AutoWallhopWorld"
folder.Parent = workspace
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local Y = 200
local FLOOR = Y + 0.5
local function base() return part("Floor", Vector3.new(30, 1, 30), Vector3.new(0, Y, 0)) end
-- (the wall's face at z 2, its parts 1 stud thick along z)
local function stacked(join, top)
	part("Low", Vector3.new(5, join, 1), Vector3.new(0, FLOOR + join / 2, 2.5))
	part("High", Vector3.new(5, top - join, 1), Vector3.new(0, FLOOR + (join + top) / 2, 2.5))
end
-- the highest the root got over its rest height, flicking (camera turn 90 degrees) at flickT (nil: never)
local function hop(flickT, steps, hopJoin)
	local world = E.trajectory:world()
	local st = table.clone(body)
	st.pos = Vector3.new(0, FLOOR + body.ground, 1.5)
	st.vel, st.cf = Vector3.zero, CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1))
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.spin, st.autoRotate = "Running", nil, 0, false
	st.floorNormal = Vector3.yAxis
	st.frameSteps = { steps or 4 }
	local into = Vector3.new(0, FLOOR, 10)
	local script = { { t = 0, toward = into, tap = true, face = Vector3.new(0, 0, 1) } }
	if flickT then script[2] = { t = flickT, toward = into, jump = true, face = Vector3.new(1, 0, 0), hop = hopJoin } end
	local pts = Sim.run(st, { script = script }, world, { time = 1.2, every = 1 / 240 })
	local top = -math.huge
	for _, p in ipairs(pts) do top = math.max(top, p.Y) end
	return top - (FLOOR + body.ground)
end

section("the sim: a turn while falling with the legs at the join jumps again (live: 0.25 - 0.40 s, 60 and 240 FPS)")
base(); stacked(6, 12)
local plain = hop(nil)
near(plain, 6.63, 0.15, "no turn: one jump, 6.63 studs up along the wall (live; 7.27 clear of one, 3.5's rub)")
for _, t in ipairs({ 0.25, 0.3, 0.35, 0.4 }) do
	check(hop(t, 4) > 12, string.format("turned at %.2f s, 60 FPS: a second jump (%.1f studs)", t, hop(t, 4)))
	check(hop(t, 1) > 12, string.format("turned at %.2f s, 240 FPS: a second jump (%.1f studs)", t, hop(t, 1)))
end

-- (a turn planned too late, at 0.6 s the legs are 3.5 studs under the start: the sim turns when the legs reach the join)
check(hop(0.6, 4) < 8, "turned at 0.6 s by the clock: too late, one jump")
check(hop(0.6, 4, FLOOR + 6) > 12, "the same turn tied to the join (hop): when the legs get there, a second jump")

section("the sim: a wall of one part never hops (live: ~590 tries)")
clear(); base()
part("Wall", Vector3.new(5, 12, 1), Vector3.new(0, FLOOR + 6, 2.5))
for _, t in ipairs({ 0.25, 0.3, 0.35, 0.4 }) do
	local top = hop(t, 4)
	check(top > plain - 0.1 and top < 7.3, string.format("turned at %.2f s: one jump (%.2f)", t, top))
end

section("Recipes.joinOf: the top hidden in the wall")
do
	local world = E.trajectory:world()
	local f, n = Vector3.new(0, FLOOR, 2), Vector3.new(0, 0, 1)
	eq(Recipes.joinOf(world, f, n, FLOOR, 4, 7.7), nil, "one part: none")
	clear(); base(); stacked(6, 12)
	world = E.trajectory:world()
	near(Recipes.joinOf(world, f, n, FLOOR, 4, 7.7) or -1, FLOOR + 6, 1e-6, "two parts: the lower one's top, 6 studs up")
	clear(); base(); stacked(3, 12)
	world = E.trajectory:world()
	eq(Recipes.joinOf(world, f, n, FLOOR, 4, 7.7), nil, "a join 3 studs up: under HOP_LOW, none")
	clear(); base()
	part("Big", Vector3.new(5, 12, 2), Vector3.new(0, FLOOR + 6, 3))
	part("Inner", Vector3.new(4, 5, 1.5), Vector3.new(0, FLOOR + 2.5, 2.75))
	world = E.trajectory:world()
	near(Recipes.joinOf(world, f, n, FLOOR, 4, 7.7) or -1, FLOOR + 5, 1e-6, "a part inside another: its top, 5 studs up")
	clear(); base(); stacked(6, 12)
	world = E.trajectory:world()
	eq(Recipes.joinOf(world, f + Vector3.new(4, 0, 0), n, FLOOR, 4, 7.7), nil, "beside the wall: none")
end

section("Moves: a floor on the wall's top, out of a jump's reach: a wallhop")
-- (the upper part is the ledge: 4 studs deep, its top the landing)
local function topStep(join)
	clear(); base()
	part("Low", Vector3.new(5, join, 1), Vector3.new(0, FLOOR + join / 2, 2.5))
	local top = part("High", Vector3.new(5, 12 - join, 4), Vector3.new(0, FLOOR + (join + 12) / 2, 4))
	local a = Floors.of(folder.Floor, 89)
	local b = Floors.of(top, 89)
	return Moves.link(a, b, Vector3.new(0, FLOOR, -4), body), a, b
end
do
	local s, a, b = topStep(6)
	check(s ~= nil and s.kind == "hop", "kind hop (" .. tostring(s and s.kind) .. ")")
	local pts = s and Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands on the top")
	if pts then
		near(pts[#pts].Y, b.y + body.ground, 0.5, "standing on the top")
		check(string.find(s.recipe or "", "wallhop", 1, true) ~= nil, "recipe " .. tostring(s.recipe))
		near(s.p.Z, 2 - 0.55, 0.05, "the takeoff flush against the wall")
		local hopSeg = s.script[2]
		check(hopSeg and hopSeg.hop and math.abs(hopSeg.hop - (FLOOR + 6)) < 1e-6, "the turn waits for the legs at the join")
		eq(s.script[1].face and s.script[1].face.Z, 1, "facing the wall first")
		near(math.abs(hopSeg.face:Dot(Vector3.new(0, 0, 1))), 0, 1e-6, "then turned 90 degrees")
	end
	local s1 = topStep(6)
	s1.noLock = true
	eq(Moves.check(s1, body, E.trajectory:world()), nil, "no shift lock (a phone): no wallhop")
end
do
	clear(); base()
	local top = part("Wall", Vector3.new(5, 12, 4), Vector3.new(0, FLOOR + 6, 4))
	local s = Moves.link(Floors.of(folder.Floor, 89), Floors.of(top, 89), Vector3.new(0, FLOOR, -4), body)
	check(s ~= nil and s.kind == "hop", "a wall of one part: also a hop step")
	eq(s and Moves.check(s, body, E.trajectory:world()), nil, "but no recipe: no join")
end
do
	local s = topStep(6)
	s.to = Floors.of(part("High2", Vector3.new(5, 1, 4), Vector3.new(0, FLOOR + 17, 4)), 89)
	clear(); base()
	local a = Floors.of(folder.Floor, 89)
	local b = Floors.of(part("Far", Vector3.new(5, 1, 4), Vector3.new(0, FLOOR + 17, 4)), 89)
	eq(Moves.link(a, b, Vector3.new(0, FLOOR, -4), body), nil, "17 studs up: past two jumps, no move")
end
section("the follower: the turn when the legs reach the join, Space held for the second jump")
do
	local Drive = __T3("world/auto/drive")
	local s = topStep(6)
	local pts = Moves.check(s, body, E.trajectory:world())
	check(pts ~= nil, "planned")
	local d = Drive.new({ s }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local G = body.ground
	local join = FLOOR + 6
	local into = Vector3.new(0, 0, 1)
	local function frame(t, feet, vy, onFloor, jumped)
		return d:update({ pos = Vector3.new(0, feet + G, 1.45), onFloor = onFloor, climbing = false, jumped = jumped,
			look = d.lastFace or into, shiftLocked = true, dt = 1 / 60, vy = vy })
	end
	local c = frame(0, FLOOR, 0, true, false)
	check(c.space and c.shiftLock, "the jump: Space, shift lock")
	near(c.look:Dot(into), 1, 1e-6, "facing the wall")
	check(not c.snap, "no flick yet")
	-- (rising, then falling past the planned time but with the legs still high: no turn yet)
	local tPlan = s.script[2].t
	local t, turnedAt, snapAt = 0, nil, nil
	local last = c
	while t < 1 do
		t = t + 1 / 60
		local feet = FLOOR + 53 * t - 98.1 * t * t + 1.5 -- (a jump 1.5 studs higher than planned: the legs reach the join later)
		local vy = 53 - 196.2 * t
		last = frame(t, feet, vy, false, true)
		if not turnedAt and math.abs(last.look:Dot(into)) < 0.5 then
			turnedAt, snapAt = t, last.snap
			check(feet <= join + Recipes.HOP_ABOVE + 1e-6 and vy < 0, string.format("turned with the falling legs at the join (feet %.2f over it)", feet - join))
			check(last.space, "Space held at the turn, after the first jump")
		end
		if turnedAt then break end
	end
	check(turnedAt ~= nil and turnedAt > tPlan, string.format("later than planned (%.3f vs %.3f s): by the legs", turnedAt or -1, tPlan))
	check(snapAt == true, "the camera turns at once (a flick)")
	-- (the hop: a touch-down in the wall's join is no landing)
	local c2 = frame(turnedAt + 1 / 60, join, 0, true, false)
	check(c2.event == nil, "a touch-down at the join: no replan (" .. tostring(c2.event) .. " " .. tostring(c2.reason) .. ")")
	check(c2.space, "Space still held: the second jump")
end
do
	local Drive = __T3("world/auto/drive")
	local s = topStep(6)
	Moves.check(s, body, E.trajectory:world())
	local d = Drive.new({ s }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local G = body.ground
	local into = Vector3.new(0, 0, 1)
	-- (the legs never come down: the planned time + HOP_LATE turns it anyway)
	local t, turnedAt = 0, nil
	d:update({ pos = Vector3.new(0, FLOOR + G, 1.45), onFloor = true, jumped = false, look = into, shiftLocked = true, dt = 1 / 60, vy = 0 })
	while t < 1 and not turnedAt do
		t = t + 1 / 60
		local c = d:update({ pos = Vector3.new(0, FLOOR + 7 + G, 1.45), onFloor = false, jumped = true, look = d.lastFace or into,
			shiftLocked = true, dt = 1 / 60, vy = 1 })
		if math.abs(c.look:Dot(into)) < 0.5 then turnedAt = t end
	end
	near(turnedAt or -1, s.script[2].t + Drive.HOP_LATE, 1 / 60 + 1e-6, "no legs at the join: turned HOP_LATE after the planned time")
end
do
	-- (a jump 1 stud lower than planned: the legs reach the join sooner, the turn comes sooner)
	local Drive = __T3("world/auto/drive")
	local s = topStep(6)
	Moves.check(s, body, E.trajectory:world())
	local d = Drive.new({ s }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local G = body.ground
	local into = Vector3.new(0, 0, 1)
	d:update({ pos = Vector3.new(0, FLOOR + G, 1.45), onFloor = true, jumped = false, look = into, shiftLocked = true, dt = 1 / 60, vy = 0 })
	local t, turnedAt, feetAt = 0, nil, nil
	while t < 1 and not turnedAt do
		t = t + 1 / 60
		local feet = FLOOR + 53 * t - 98.1 * t * t - 1
		local c = d:update({ pos = Vector3.new(0, feet + G, 1.45), onFloor = false, jumped = true, look = d.lastFace or into,
			shiftLocked = true, dt = 1 / 60, vy = 53 - 196.2 * t })
		if math.abs(c.look:Dot(into)) < 0.5 then turnedAt, feetAt = t, feet end
	end
	check(turnedAt ~= nil and turnedAt < s.script[2].t, string.format("sooner than planned (%.3f vs %.3f s)", turnedAt or -1, s.script[2].t))
	check(feetAt and feetAt - (FLOOR + 6) > 0 and feetAt - (FLOOR + 6) <= Recipes.HOP_ABOVE + 1e-6, "the legs just over the join")
end
section("sideways (horizontal) wallhops: pillars along a wall with a join running along it")
-- (live: each turn gives one hop; facing the wall again while rising and turning at the next fall chains them, 3 in a
-- row in 3 of 3 runs, ~5.7 studs along the wall each)
local function pillars(dist, seam)
	clear()
	local A = part("PillarA", Vector3.new(3, 1, 3), Vector3.new(0, Y, 0))
	local B = part("PillarB", Vector3.new(3, 1, 3), Vector3.new(dist, Y, 0))
	if seam then
		part("Low", Vector3.new(60, 26, 1), Vector3.new(15, FLOOR + 6 - 13, 2))
		part("High", Vector3.new(60, 30, 1), Vector3.new(15, FLOOR + 6 + 15, 2))
	else
		part("Wall", Vector3.new(60, 56, 1), Vector3.new(15, FLOOR + 6 + 2, 2))
	end
	local a, b = Floors.of(A, 89), Floors.of(B, 89)
	return Moves.link(a, b, a.c, body), a, b
end
do
	local s0 = pillars(26, true)
	check(s0 ~= nil and s0.kind == "hop", "26 studs along the wall, past a jump's 8.6: a hop step (" .. tostring(s0 and s0.kind) .. ")")
	local pts = s0 and Moves.check(s0, body, E.trajectory:world())
	check(pts ~= nil, "the sim lands on the far pillar")
	if pts then
		near(pts[#pts].Y, FLOOR + body.ground, 0.5, "standing on it")
		near(pts[#pts].X, 26, 1.6, "at x 26")
		check(string.find(s0.recipe or "", "sidehop", 1, true) ~= nil, "recipe " .. tostring(s0.recipe))
		local hops, backs = 0, 0
		for _, sg in ipairs(s0.script) do
			if sg.hop then
				hops = hops + 1
				near(math.abs(sg.face:Dot(Vector3.new(1, 0, 0))), 1, 1e-6, "each turn faces along the wall")
				check(sg.jump == true, "Space held at the turn")
			elseif sg.face and sg.face.Z > 0.99 then
				backs = backs + 1
			end
		end
		check(hops >= 2, "a chain of " .. hops .. " hops (one is not enough for 26 studs)")
		-- (live: the plan ran 0.5 - 0.8 studs ahead along the wall by the landing; 2 of 6 runs landed 0.7 short of the edge:
		-- a sideways chain's landing has to be HOP_LAND inside the far floor, not just on it)
		local r = s0.recipes and s0.recipes[s0.index]
		check(r ~= nil and r.landIn == Recipes.HOP_LAND and Recipes.HOP_LAND >= 0.5, "the chain lands " .. tostring(r and r.landIn) .. " studs inside")
		if r then
			local L = pts[#pts]
			local _, a2, b2 = pillars(26, true)
			local edge = table.clone(b2)
			edge.c = Vector3.new(L.X + b2.hu - 0.25, b2.c.Y, b2.c.Z)
			local st2 = table.clone(s0); st2.to = edge
			check(Recipes.run(st2, r, body, E.trajectory:world()) == nil, "a landing 0.25 inside the edge is refused")
			local plain = table.clone(r); plain.landIn = nil
			check(Recipes.run(st2, plain, body, E.trajectory:world()) ~= nil, "(the same landing without the margin counts)")
		end
		-- (live: pressing into the wall costs ~1 stud of every jump (friction); a press of less than 45 degrees is one key
		-- only and the body stays off the wall. So: along only, and 45 degrees in only on each fall, right before the turn)
		local presses, along, wrong = 0, 0, 0
		for i, sg in ipairs(s0.script) do
			local into = sg.move and sg.move:Dot(Vector3.new(0, 0, 1))
			if sg.drop then
				presses = presses + 1
				if not (into and into >= math.cos(math.rad(45)) - 1e-6 and s0.script[i + 1] and s0.script[i + 1].hop) then wrong = wrong + 1 end
				near(sg.drop, FLOOR + 6 + Recipes.HOP_PRESS, 1e-6, "pressing starts " .. Recipes.HOP_PRESS .. " studs over the join")
			elseif into then
				along = along + 1
				if math.abs(into) > 1e-6 then wrong = wrong + 1 end
			end
		end
		eq(presses, hops, "one press per hop")
		eq(wrong, 0, "presses 45 degrees into the wall right before each turn, walks along only otherwise")
		eq(along, 2 * hops, "walks along at the takeoff, at each turn and after it (the last step heads for the floor)")
		eq(backs, 2 * hops + 1, "facing the wall at the start, while pressing before each hop and after it")
		near(s0.p.Z, 1.5 - 0.55, 0.05, "the takeoff flush against the wall")
	end
	local s1 = pillars(26, false)
	eq(s1 and Moves.check(s1, body, E.trajectory:world()), nil, "the same wall without a join: no way")
	local s2 = pillars(26, true)
	s2.noLock = true
	eq(Moves.check(s2, body, E.trajectory:world()), nil, "no shift lock (a phone): none")
	local s3 = pillars(8, true)
	local p3 = Moves.check(s3, body, E.trajectory:world())
	check(p3 ~= nil and s3.kind == "jump", "8 studs: a plain jump, no wallhop")
	local s4 = pillars(60, true)
	eq(s4, nil, "60 studs: past HOP_CHAIN hops, no move")
end

section("the sim: a sideways chain only hops on turns (one hop per turn)")
do
	pillars(30, true)
	local world = E.trajectory:world()
	local st = table.clone(body)
	st.pos = Vector3.new(0, FLOOR + body.ground, 0.95)
	st.vel, st.cf = Vector3.zero, CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1))
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.spin, st.autoRotate, st.floorNormal = "Running", 0, false, Vector3.yAxis
	st.frameSteps = { 4 }
	local move = (Vector3.new(1, 0, 0) + Vector3.new(0, 0, 1)).Unit
	local into, along = Vector3.new(0, 0, 1), Vector3.new(1, 0, 0)
	local script = { { t = 0, move = move, tap = true, face = into },
		{ t = 0.36, move = move, jump = true, face = along, hop = FLOOR + 6 }, { t = 0.56, move = move, face = into } }
	local pts = Sim.run(st, { script = script }, world, { time = 1.6, every = 1 / 60 })
	local lows = 0
	for i = 2, #pts - 1 do
		if pts[i].Y < pts[i - 1].Y and pts[i].Y <= pts[i + 1].Y and pts[i].Y > FLOOR + 3 then lows = lows + 1 end
	end
	eq(lows, 1, "one turn: one hop, then the fall goes on past the join")
	check(pts[#pts].Y < FLOOR, "and down off the pillars")
end

section("the sim: pressing into the wall starts when the falling feet reach `drop`, not by the clock")
do
	pillars(30, true)
	local world = E.trajectory:world()
	local st = table.clone(body)
	st.pos = Vector3.new(0, FLOOR + body.ground, 0.45) -- (0.55 off the wall)
	st.vel, st.cf = Vector3.zero, CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1))
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.spin, st.autoRotate, st.floorNormal = "Running", 0, false, Vector3.yAxis
	st.frameSteps = { 4 }
	local into = Vector3.new(0, 0, 1)
	local script = { { t = 0, move = Vector3.new(1, 0, 0), tap = true, face = into },
		{ t = 5, move = (Vector3.new(1, 0, 0) + into).Unit, face = into, drop = FLOOR + 10 } }
	local pts = Sim.run(st, { script = script }, world, { time = 0.7, every = 1 / 60 })
	local zApex, zEnd, yMax = nil, pts[#pts].Z, -math.huge
	for i = 1, #pts do if pts[i].Y > yMax then yMax, zApex = pts[i].Y, pts[i].Z end end
	near(zApex, 0.45, 1e-3, "rising: along only, no closer to the wall")
	check(zEnd > 0.9, string.format("falling past 4 over the join: pressed to the wall (z %.2f), though planned at 5 s", zEnd))
end

section("the sim: a wallhop's landing sinks by its fall speed x 0.05 s before the jump (live)")
do
	pillars(30, true)
	local world = E.trajectory:world()
	local function lowest(apexOver)
		-- (falls from apexOver studs over the join with the turn at the join: the lowest point before the hop's rise)
		local st = table.clone(body)
		st.pos = Vector3.new(0, FLOOR + 6 + apexOver + body.ground, 0.95)
		st.vel, st.cf = Vector3.zero, CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1))
		st.onFloor, st.offTime, st.jumping, st.airJumped = false, 1, false, true
		st.state, st.spin, st.autoRotate, st.floorNormal = "Freefall", 0, false, Vector3.yAxis
		st.frameSteps = { 1 } -- (240 FPS, as measured live)
		local script = { { t = 0, move = Vector3.new(1, 0, 0), face = Vector3.new(0, 0, 1) },
			{ t = 5, move = Vector3.new(1, 0, 0), jump = true, face = Vector3.new(1, 0, 0), hop = FLOOR + 6 } }
		local pts = Sim.run(st, { script = script }, world, { time = 1.2, every = 1 / 240 })
		local low, rose = math.huge, false
		for i = 2, #pts do
			if pts[i].Y > pts[i - 1].Y + 1e-6 then rose = true break end
			low = math.min(low, pts[i].Y)
		end
		return FLOOR + 6 - (low - body.ground), rose, math.sqrt(2 * body.gravity * (apexOver - Recipes.HOP_ABOVE))
	end
	for _, a in ipairs({ 1.5, 4, 6 }) do
		local sink, rose, v = lowest(a)
		check(rose, "a hop from " .. a .. " studs over the join")
		near(sink, v * 0.05, 0.35, string.format("sank %.2f under the join at %.0f stud/s (live: x 0.05)", sink, v))
	end
end

section("the follower: each hop of a chain on its own fall")
do
	local Drive = __T3("world/auto/drive")
	local s = pillars(26, true)
	Moves.check(s, body, E.trajectory:world())
	local d = Drive.new({ s }, body)
	d.phase, d.clock, d.fresh, d.lined = "script", 0, true, true
	local G = body.ground
	local join = FLOOR + 6
	local into = Vector3.new(0, 0, 1)
	local feet, vy, t = FLOOR, 0, 0
	d:update({ pos = Vector3.new(0, feet + G, 0.95), onFloor = true, jumped = false, look = into, shiftLocked = true, dt = 1 / 60, vy = 0 })
	local turns, facing, lastTurnFeet = 0, "wall", {}
	vy = 53
	while t < 2.5 and turns < 2 do
		t = t + 1 / 60
		vy = vy - 196.2 / 60
		feet = feet + vy / 60
		local c = d:update({ pos = Vector3.new(t * 16, feet + G, 0.95), onFloor = false, jumped = true, look = d.lastFace or into,
			shiftLocked = true, dt = 1 / 60, vy = vy })
		local along = math.abs(c.look:Dot(into)) < 0.5
		if along and facing == "wall" then
			turns = turns + 1
			lastTurnFeet[turns] = feet - join
			check(c.snap == true and c.space == true, "turn " .. turns .. ": a flick, Space held")
			vy = 53 -- (the hop: a new jump from the join)
		end
		facing = along and "along" or "wall"
	end
	eq(turns, 2, "two turns, one per fall")
	-- (the first frame the falling legs are at most HOP_ABOVE over the join: at 60 FPS a fall of ~0.9 studs a frame, still
	-- far inside the window where the torso starts in the upper part: up to 2 studs under the join)
	for i, f in ipairs(lastTurnFeet) do check(f > -1 and f <= Recipes.HOP_ABOVE + 1e-6, string.format("turn %d with the legs %.2f over the join", i, f)) end
end
section("the route: a 23-stud gap along a seamed wall is searched (past a jump's reach)")
do
	pillars(26, true)
	local Route = __T3("world/auto/route")
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-40, FLOOR - 40, -40), Vector3.new(60, FLOOR + 40, 40))
	local A, B = folder:FindFirstChild("PillarA"), folder:FindFirstChild("PillarB")
	local search = Route.new(m, m.byPart[A], Vector3.new(0, FLOOR, 0), m.byPart[B], Vector3.new(26, FLOOR, 0), body, E.trajectory:world())
	search:run()
	local res = search.result
	check(res and res.reached, "route found")
	local hops = 0
	for _, s in ipairs(res and res.steps or {}) do if s.kind == "hop" then hops = hops + 1 end end
	eq(hops, 1, "one wallhop step")
end
finish()
