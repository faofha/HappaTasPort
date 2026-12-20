-- ================================================================================================
-- TASpectrum 3.38, Auto Complete: trusses. A block standing on a truss's top (the climb leads to the block, the truss's
-- own top is covered), a curved climb round what stands between the takeoff and the truss (the 3.37 threads aimed at
-- the truss's faces), the side-on and late-jump variations, and the sim's side-on segment (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local Sim = __T3("world/trajectory/sim")
local CamPlan = __T3("world/auto/camplan")
local folder = Instance.new("Folder")
folder.Name = "AutoTrussWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos, cls)
	local p = Instance.new(cls or "Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local function mapOf()
	local m = Floors.Map.new({ E.char.model })
	m:scan(Vector3.new(-60, Y - 30, -60), Vector3.new(60, Y + 40, 60))
	m:findLadders()
	return m
end

section("a block on a truss's top: the climb leads to the block")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 20, 2), Vector3.new(4, Y + 9.5, 0), "TrussPart") -- (top Y + 19.5)
	local cap = part("Cap", Vector3.new(2, 1, 2), Vector3.new(4, Y + 20, 0)) -- (on it, top Y + 20.5)
	local m = mapOf()
	local fa, ft, fc = m.byPart[a], m.byPart[t], m.byPart[cap]
	check(ft and ft.covered == true, "the truss's top is covered")
	check(fc and fc.onTruss == ft, "the block knows the truss under it")
	eq(Moves.link(fa, ft, fa.c, body), nil, "no move onto the covered top")
	eq(Moves.link(fc, ft, fc.c, body), nil, "nor a walk down onto it from the block")
	local step = Moves.link(fa, fc, Vector3.new(2.5, Y + 0.5, 0), body) -- (from next to the truss)
	eq(step and step.kind, "climb", "a climb to the block")
	check(step and step.truss == ft, "by way of the truss")
	local pts = step and Moves.check(step, body, E.trajectory:world())
	check(pts ~= nil, "climbed onto the block (" .. tostring(step and step.sims) .. " sims)")
	if pts then near(pts[#pts].Y, Y + 20.5 + G, 0.5, "standing on the block") end
	clear()
end

section("a block beside the truss's top doesn't cover it")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 20, 2), Vector3.new(4, Y + 9.5, 0), "TrussPart")
	part("Beside", Vector3.new(2, 1, 2), Vector3.new(4, Y + 20, 5)) -- (as high, 3 studs off)
	part("Above", Vector3.new(2, 1, 2), Vector3.new(4, Y + 23, 0)) -- (over it, a space between)
	local m = mapOf()
	eq(m.byPart[t].covered, nil, "not covered")
	eq(Moves.link(m.byPart[a], m.byPart[t], m.byPart[a].c, body).kind, "climb", "the truss's top is climbed to")
	clear()
end

section("a wall between the takeoff and the truss: a curved climb round it")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0)) -- (z -3 .. 3)
	local t = part("Truss", Vector3.new(2, 20, 2), Vector3.new(0, Y + 9.5, 8), "TrussPart") -- (z 7 .. 9)
	part("Wall", Vector3.new(5, 30, 1), Vector3.new(0, Y + 5, 4.5)) -- (x -2.5 .. 2.5)
	local m = mapOf()
	local step = Moves.link(m.byPart[a], m.byPart[t], m.byPart[a].c, body)
	eq(step and step.kind, "climb", "a climb")
	local pts = step and Moves.check(step, body, E.trajectory:world())
	check(pts ~= nil, "climbed (" .. tostring(step and step.sims) .. " sims, " .. tostring(step and step.recipe) .. ")")
	eq(step and step.recipe, "thread climb", "a curved climb")
	check(step and step.technique, "a technique: lined up first")
	clear()
end

section("the truss's variations: side on and late jumps")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 20, 2), Vector3.new(0, Y + 9.5, 8), "TrussPart")
	part("Pole", Vector3.new(1, 30, 1), Vector3.new(0, Y + 5, 5))
	local m = mapOf()
	local step = Moves.link(m.byPart[a], m.byPart[t], m.byPart[a].c, body)
	local list = Recipes.threads(step, body, E.trajectory:world(), nil)
	local side, late, plain = 0, 0, 0
	for _, r in ipairs(list) do
		check(r.climb == true and r.span ~= nil, "a climb recipe with the climb's time")
		if r.side then
			side = side + 1
			local ok = true
			for _, sg in ipairs(r.script) do if not (sg.side and sg.cam) then ok = false end end
			check(ok, "side on: every segment follows the camera")
			check(r.lock == true, "side on needs shift lock")
		else
			plain = plain + 1
		end
		if r.late then
			late = late + 1
			local tap = nil
			for _, sg in ipairs(r.script) do if sg.tap then tap = sg.t end end
			near(tap or -1, r.late, 1e-9, "Space at the late time")
		end
	end
	check(side > 0 and plain > 0 and late > 0, "side on, facing and late ones (" .. side .. ", " .. plain .. ", " .. late .. ")")
	clear()
end

section("the sim: a side-on segment faces the camera, A or D held")
do
	part("Floor", Vector3.new(80, 1, 80), Vector3.new(0, Y - 0.5, 0))
	local world = E.trajectory:world()
	local st = table.clone(body)
	st.pos = Vector3.new(0, Y + G, 0)
	st.vel = Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, Vector3.zAxis)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = Vector3.yAxis
	st.autoRotate = true
	local cam = CamPlan.new(0, {}) -- (looking +Z)
	local pts, info = Sim.run(st, { script = { { t = 0, toward = Vector3.new(30, Y, 0), cam = cam, side = true } } }, world, { time = 0.5, every = 1 / 60 })
	local last = pts[#pts]
	check(last.X > 4, "walked along +X (" .. last.X .. ")")
	near(last.Z, 0, 1e-6, "straight: one key")
	check(info.look:Dot(Vector3.zAxis) > 0.999, "facing the camera, not the way it walks")
	clear()
end

finish()
