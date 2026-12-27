-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a sampled jump along a wall with the camera sweeping slowly: the sim keeps the body
-- outside the wall, as the game does (headless)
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

section("a slow sweep beside a wall")
do
	-- (live: the body stopped at the wall's side; the sim had it 0.7 studs inside, then standing on the wall's top)
	local C = Vector3.new(1000 - 176.2, Y, 133.4)
	part("Bar", Vector3.new(4, 1, 2), Vector3.new(176.2, 29.6, -133.4) + C)
	part("Wall", Vector3.new(2, 11, 6), Vector3.new(176.2, 34.6, -128.9) + C)
	part("Goal", Vector3.new(4, 11, 1), Vector3.new(176.2, 34.6, -123.9) + C)
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(970, Y - 10, -20), Vector3.new(1030, Y + 60, 40))
	local A, B = map.byPart[folder.Bar], map.byPart[folder.Goal]
	for _, x0 in ipairs({ 178.04, 178.2 }) do
		local pts = {}
		for i, q in ipairs({ { x0, -133.11 }, { 177.8, -131.1 }, { 176.8, -126.4 }, { 175.3, -124.2 } }) do pts[i] = Vector3.new(q[1], 30.1, q[2]) + C end
		local r = Sampler.recipe(pts, 1, 0.1, body, A, B)
		local land = Recipes.run({ kind = "wrap", from = A, to = B, p = pts[1], q = pts[#pts] }, r, body, E.trajectory:world())
		check(land == nil, "no landing through the wall from " .. x0)
		local worst = math.huge
		for _, q in ipairs(land or Recipes.last) do
			local p = q - C
			if p.Z > -131.9 and p.Z < -125.9 then worst = math.min(worst, p.X - 177.2) end
		end
		check(worst > 0.45, string.format("beside it all along: %.2f studs", worst))
	end
end

section("a long drop to the next part: off a block one stud wide, 17 studs across")
do
	local a = part("Top", Vector3.new(1, 1, 1), Vector3.new(1100, Y + 70, 0))
	local b = part("Below", Vector3.new(4, 1, 4), Vector3.new(1098.5, Y + 8, 19.5))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1080, Y, -10), Vector3.new(1120, Y + 90, 30))
	local A, B = map.byPart[a], map.byPart[b]
	check(Sampler.worth(A, B, body), "worth a try")
	local res, n = Sampler.search({ kind = "wrap", from = A, to = B, p = A.c, q = B.c }, body, E.trajectory:world(), nil, { tries = 350 })
	check(res ~= nil and res[1].steady == 1, "found, steady (" .. tostring(res and res[1].steady) .. ", " .. n .. " sims)")
	b.Position = Vector3.new(1098.5, Y + 8, 27)
	check(not Sampler.worth(A, Floors.of(b, 89), body), "24.5 studs across isn't: no fall carries that far")
end

section("a part of the way never ends on the ground far below")
do
	local Route = __T3("world/auto/route")
	local a = part("High", Vector3.new(4, 1, 4), Vector3.new(1300, Y + 80, 0))
	local g = part("Ground", Vector3.new(120, 1, 40), Vector3.new(1340, Y, 0))
	local t = part("Target", Vector3.new(4, 1, 4), Vector3.new(1385, Y + 60, 0))
	local map = Floors.Map.new({ E.char.model })
	map:scan(Vector3.new(1270, Y - 5, -30), Vector3.new(1410, Y + 100, 30))
	local A, G, B = map.byPart[a], map.byPart[g], map.byPart[t]
	local r = Route.new(map, A, A.c, B, B.c, body, E.trajectory:world())
	r:run()
	local last = r.result.steps[#r.result.steps]
	check(not r.result.reached and last.to == A, "stays up (the end is " .. (last.to == G and "the ground" or "another floor") .. ")")
	r:sample()
	check(not (r.sampled[A] and r.sampled[A][G]), "no jump down to it is looked for")
	-- (a target on the ground is still reached)
	local r2 = Route.new(map, A, A.c, G, Vector3.new(1310, G.y, 0), body, E.trajectory:world())
	r2:run()
	check(r2.result.reached, "a target down there is")
end

finish()
