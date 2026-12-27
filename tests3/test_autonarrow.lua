-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a jump through a window exactly as wide as the body (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoNarrowWorld"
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

-- (along X; the walls' sides stand `gap` apart, the window 4 studs after the takeoff's edge)
local function course(z, left, right)
	part("A", V(4, 1, 4), V(0, Y - 0.5, z))
	if left then part("L", V(1, 20, 6), V(5, Y + 2, z - left - 3)) end
	if right then part("R", V(1, 20, 6), V(5, Y + 2, z + right + 3)) end
	part("B", V(4, 1, 4), V(9.5, Y - 0.5, z))
	local map = Floors.Map.new({ E.char.model })
	map:scan(V(-10, Y - 10, z - 8), V(20, Y + 20, z + 8))
	local a, b
	for _, f in ipairs(map.floors) do
		if f.part.Name == "A" then a = f elseif f.part.Name == "B" then b = f end
	end
	local step = Moves.link(a, b, a.c, body, b.c)
	return step, Recipes.find(step, body, E.trajectory:world(), nil, Recipes.plain(step, body))
end

section("a window as wide as the body: not a plain jump facing it")
do
	-- (live: a 2 stud window, the 2 stud wide torso caught on its side 5 times in a row)
	local s, pts = course(0, 1, 1)
	local r = s.recipes and s.recipes[s.index or 1]
	local plain = pts and not (r.technique or r.points or r.sampled)
	check(not plain, "refused (" .. tostring(r and r.name) .. ")")
	check(s.missPart ~= nil, "the window's side is what it meets")
end

section("room beside it: the plain jump stays")
do
	local s, pts = course(100, 1.3, 1.3)
	check(pts ~= nil and not s.recipes[s.index].technique, "0.3 on each side")
	local s2, pts2 = course(200, 1.02, nil)
	check(pts2 ~= nil and not s2.recipes[s2.index].technique, "along one wall only")
end

finish()
