-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: the sampler (world/auto/sampler) on jumps built from a hard tower's own parts: each
-- must be found, landing in the sim (headless; apart from test_autosampler so both run side by side)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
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
-- (jumps with the tower's own parts, moved 1000 studs off; each solved on its own: how many ways, how steady)
local OFF = Vector3.new(1000, Y, 0)
local function solve(parts, ia, ib, opts)
	local list = {}
	for i, d in ipairs(parts) do list[i] = part("T" .. i, d[1], d[2] + OFF) end
	local map = Floors.Map.new({ E.char.model })
	map:scan(OFF + Vector3.new(-10, -10, -10), OFF + Vector3.new(10, 30, 10))
	local A, B = map.byPart[list[ia]], map.byPart[list[ib]]
	local res, n = Sampler.search({ kind = "wrap", from = A, to = B, p = A.c, q = B.c }, body, E.trajectory:world(), nil, opts)
	for _, pp in ipairs(list) do pp:Destroy() end
	return res, n
end

section("out and back up a tall step, facing it")
do
	-- (8 studs up: an overhang 1 stud deep, the last bit only the corner landing makes)
	local res, n = solve({ { Vector3.new(4, 12.5, 7), Vector3.new(0, -7.2, 0) }, { Vector3.new(4, 1, 9), Vector3.new(0, 6.5, 3) },
		{ Vector3.new(1, 7, 8), Vector3.new(1.5, 2.5, -0.5) }, { Vector3.new(1, 31, 13), Vector3.new(2.5, 1.5, 1) } }, 1, 2, { sides = { 2 } })
	check(res ~= nil and res[1].steady == 1, "found, steady (" .. tostring(res and res[1].steady) .. ", " .. n .. " sims)")
	local faced = res ~= nil
	for _, r in ipairs(res or {}) do
		for _, sg in ipairs(r.script) do if not sg.face or sg.face ~= r.script[1].face then faced = false end end
	end
	check(faced, "a way facing the step all along")
end

section("along the outside of a wall, then in")
do
	-- (7 studs up onto the end of a wall one stud wide, past parts standing in line with it)
	local res, n = solve({ { Vector3.new(4, 1, 9), Vector3.new(0, 0, 0) }, { Vector3.new(6, 3, 1), Vector3.new(-3, 2, 4) },
		{ Vector3.new(5, 3, 1), Vector3.new(-2.5, 5, 4) }, { Vector3.new(4, 3, 1), Vector3.new(-2, 8, 4) },
		{ Vector3.new(1, 4, 13), Vector3.new(-4.5, 5.5, -2) }, { Vector3.new(5, 2, 13), Vector3.new(-1.5, 8.5, -2) } }, 1, 5)
	check(res ~= nil, "found (" .. n .. " sims)")
end

finish()
