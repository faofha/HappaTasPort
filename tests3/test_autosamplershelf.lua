-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a tower's shelves: a pull-up stopped by a ceiling, ended by turning round (shift lock),
-- and the walk to a takeoff round a block standing on the platform (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Sim = __T3("world/trajectory/sim")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
local folder = Instance.new("Folder")
folder.Name = "AutoSamplerWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2


local V = Vector3.new

section("under a ceiling the pull-up ends by turning round")
do
	-- (a reference run in the game: up beside the shelf, hanging on it with the head at the ceiling, turned round: no
	-- ladder in front any more, the floor under it lifts it onto the shelf)
	local a = part("Shelf", V(16, 1, 2), V(1000, Y - 0.5, 1))
	part("Low", V(16, 1, 2), V(1000, Y + 3.5, 3))
	local b = part("High", V(16, 1, 2), V(1000, Y + 7.5, 3)) -- (8 up)
	part("Ceiling", V(16, 1, 2), V(1000, Y + 11.5, 1))
	part("Ceiling2", V(21, 1, 2), V(1000, Y + 13.5, 4))
	local map = Floors.Map.new({ E.char.model })
	map:scan(V(980, Y - 5, -10), V(1020, Y + 30, 20))
	local A, B = map.byPart[a], map.byPart[b]
	local step = { kind = "wrap", from = A, to = B, p = A.c, q = B.c }
	local w = E.trajectory:world()
	-- (the run's own: up at the shelf's front edge, in 0.2 s later)
	local pts = { V(1000, Y, 0.05), V(1000, Y, 0.0), V(1000, Y + 8, 3) }
	local r2 = Sampler.recipe(pts, 2, 0, body, A, B)
	check(not Recipes.run(step, r2, body, w), "facing it all along: hangs there")
	local r3 = Sampler.recipe(pts, 3, 0, body, A, B)
	local land, _, info = Recipes.run(step, r3, body, w)
	local top = 0
	for _, q in ipairs(Recipes.last) do top = math.max(top, q.Y - Y) end
	check(land ~= nil, "turned round: on it (top " .. top .. ", climbed " .. tostring(info and info.climbed) .. ")")
	local at
	for i, q in ipairs(land or {}) do if not at and q.Y > Y + 10.3 then at = q.Z end end
	check(at and at > 2.2 and at < 3.2, "1.3 up it is about 0.6 further in, as in the game (z " .. tostring(at) .. ")")
	local t0 = os.clock()
	local res, n = Sampler.search(step, body, w, nil, { tries = 150 })
	check(res ~= nil, "found (" .. n .. " sims, closest " .. tostring(Sampler.lastNear and Sampler.lastNear.miss) .. ")")
	if res then check(res[1].steady >= 0.5, "steady " .. res[1].steady) end
end

section("the walk to a takeoff goes round a block on the platform")
do
	local Route = __T3("world/auto/route")
	local a = part("Plat", V(8, 1, 16), V(1200, Y - 0.5, 0))
	part("Block1", V(7, 10, 7), V(1199.5, Y + 5, 4.5))
	part("Block2", V(7, 10, 7), V(1199.5, Y + 5, -4.5)) -- (a way 2 wide between them, along z 0)
	local map = Floors.Map.new({ E.char.model })
	map:scan(V(1180, Y - 5, -20), V(1220, Y + 5, 20))
	local w = E.trajectory:world()
	local from, to = V(1203.9, Y, -6), V(1196.5, Y, 0)
	check(not Route.clearWalk(w, body, from, to, nil, nil, true), "a block in the straight way")
	local at = Route.lead(w, body, map.byPart[a], from, to)
	check(at ~= nil and math.abs(at.Z) < 0.6 and at.X > 1202.5, "by the way's mouth: " .. tostring(at))
	eq(Route.lead(w, body, map.byPart[a], from, V(1203.9, Y, 6)), false, "none needed along the front")
	part("Plug", V(1, 10, 2), V(1200, Y + 5, 0))
	eq(Route.lead(w, body, map.byPart[a], from, to), nil, "none through a closed one")
	local Drive = __T3("world/auto/drive")
	local r = { name = "sampled", sampled = true, p = to, aim = V(1190, Y, 0), dir = V(-1, 0, 0), run = false, lead = V(1203, Y, 0),
		script = { { t = 0, move = V(-1, 0, 0), tap = true } } }
	local d = Drive.new({ { kind = "wrap", from = map.byPart[a], to = map.byPart[a], p = to, q = r.aim, recipes = { r }, index = 1, time = 1 } }, body)
	local pos, near, ev = from + V(0, 3, 0), math.huge, nil
	for _ = 1, 240 do
		local c = d:update({ pos = pos, onFloor = true, climbing = false, look = V(0, 0, 1), shiftLocked = false, dt = 1 / 60, vy = 0 })
		if c.event then ev = c.reason break end
		if d.phase ~= "approach" then break end
		local t = (r.lead - pos) * V(1, 0, 1)
		near = math.min(near, t.Magnitude)
		-- (the keys around the camera, looking along +Z: W is +Z, D is -X)
		local m = V((c.a and 1 or 0) - (c.d and 1 or 0), 0, (c.w and 1 or 0) - (c.s and 1 or 0))
		if m.Magnitude > 0 then pos = pos + m.Unit * (16 / 60) end
	end
	check(ev == nil and near < 0.6, "walks by it (" .. tostring(ev) .. ", " .. near .. ")")
	check(d.phase == "lineup" and ((pos - to) * V(1, 0, 1)).Magnitude < 0.6, "then to the takeoff (" .. tostring(d.phase) .. ")")
end

finish()
