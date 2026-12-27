-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a tower's platform with two blocks on it: the way to the takeoff leads round one, through
-- the gap between them, the whole route (headless; its own suite so it runs beside the others)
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

section("the route goes through the gap between two blocks")
do
	local Route = __T3("world/auto/route")
	local C = V(1000 - 148.2, Y - 126.1, 139.4)
	local function at(size, x, y, z) return part("P", size, V(x, y, z) + C) end
	local a = at(V(8, 1, 16), 148.2, 125.6, -139.4)
	at(V(7, 10, 7), 147.7, 131.1, -143.9)
	at(V(7, 10, 7), 147.7, 131.1, -134.9)
	at(V(7, 2, 2), 147.7, 135.1, -139.4)
	at(V(1, 11, 16), 141.7, 130.6, -139.4)
	at(V(2, 11, 1), 143.2, 130.6, -131.9)
	local b = at(V(2, 1, 1), 143.2, 131.6, -132.9)
	local map = Floors.Map.new({ E.char.model })
	map:scan(V(980, Y - 10, -20), V(1020, Y + 30, 20))
	local A, B = map.byPart[a], map.byPart[b]
	local start = V(152.1, 126.1, -145.7) + C
	local r = Route.new(map, A, start, B, B.c, body, E.trajectory:world(), { barred = function(_, f) return f == B and 0 or 2 end }) -- (only the jump onto it)
	r:run()
	check(not r.result.reached, "no recipe gets there")
	-- (the jump as the sampler finds it, from inside the gap)
	local rec = Sampler.recipe({ V(144.00, 126.1, -139.22) + C, V(142.89, 126.1, -138.87) + C, V(142.87, 126.1, -138.18) + C, V(142.68, 132.1, -132.84) + C }, 2, 0.15, body, A, B)
	local st = { kind = "wrap", from = A, to = B, p = rec.p, q = rec.aim, script = rec.script, recipe = "sampled", recipes = { rec }, index = 1, time = 1, land = B.c }
	local pts = Recipes.run(st, rec, body, E.trajectory:world())
	check(pts ~= nil, "it lands")
	st.points = pts
	r.pairs[A] = r.pairs[A] or {}
	r.pairs[A][B] = st
	r:run(nil, true)
	check(r.result.reached, "and the route uses it")
	local s1 = r.result.steps[1]
	local rec = s1 and s1.recipes and s1.recipes[1]
	check(rec and rec.lead ~= nil and rec.lead.X > 1002.5, "round the block first: " .. tostring(rec and rec.lead))
end

section("a landing under a ceiling's edge counts as there, the target's spot further along the shelf")
do
	-- (along Z: the mock boxes of a walk along X have their sides swapped)
	-- (live: the jump was found, the walk along the shelf after it was taken for blocked by the ceiling's edge beside it)
	local Route = __T3("world/auto/route")
	local a = part("Shelf", V(2, 1, 16), V(1200 + 1, Y - 0.5, 0.0))
	part("Low", V(2, 1, 16), V(1200 + 3, Y + 3.5, 0.0))
	local b = part("High", V(2, 1, 16), V(1200 + 3, Y + 7.5, 0.0))
	part("Ceiling", V(2, 1, 16), V(1200 + 1, Y + 11.5, 0.0))
	part("Ceiling2", V(2, 1, 21), V(1200 + 4, Y + 13.5, 0.0))
	local map = Floors.Map.new({ E.char.model })
	map:scan(V(1200 + -10, Y - 5, -20.0), V(1200 + 20, Y + 30, 20.0))
	local A, B = map.byPart[a], map.byPart[b]
	local goal = V(1200 + 2.45, Y + 8, 0.8)
	local r = Route.new(map, A, V(1200 + 0.3, Y, -2.0), B, goal, body, E.trajectory:world(), { barred = function(_, f) return f == B and 0 or 2 end })
	r:run()
	-- (a jump as the sampler finds it, landed where the live one did)
	local rec = Sampler.recipe({ V(1200.05, Y, -2), V(1200, Y, -2), V(1203, Y + 8, -2) }, 3, 0, body, A, B)
	local st = { kind = "wrap", from = A, to = B, p = rec.p, q = rec.aim, script = rec.script, recipe = "sampled", recipes = { rec }, index = 1,
		time = 1, land = V(1202.37, Y + 8, -2) }
	r.pairs[A] = r.pairs[A] or {}
	r.pairs[A][B] = st
	r:run(nil, true)
	local w, l = E.trajectory:world(), st and st.land or V(0, 0, 0)
	check(r.result.reached, "the route ends there (lands " .. tostring(l) .. ", leads " .. tostring(st and st.leads)
		.. ", wide " .. tostring(Route.clearWalk(w, body, l, goal, nil, 2)) .. ", narrow " .. tostring(Route.clearWalk(w, body, l, goal, nil, 2, true)) .. ")")
end

section("a thin beam at head height is in the way of a walk")
do
	-- (live: a beam 0.1 thick, 4.65 over a shelf: the plan walked under it, the head stopped at it for good)
	local Route = __T3("world/auto/route")
	part("Shelf2", V(4, 1, 20), V(1300, Y - 0.5, 0))
	local beam = part("Beam", V(20, 0.1, 0.1), V(1300, Y + 4.7, 0))
	local w = E.trajectory:world()
	local p, q = V(1300, Y, -4), V(1300, Y, 4)
	check(not Route.clearWalk(w, body, p, q), "4.65 over it: blocked")
	check(not Route.clearWalk(w, body, p, q, nil, nil, true), "for a narrow walk too")
	check(not Route.clearWalk(w, body, V(1300, Y, -0.3), q), "the head against it already: blocked")
	check(Route.clearWalk(w, body, V(1300, Y, -0.3), p), "away from it: free")
	beam.Position = V(1300, Y + 5.1, 0)
	check(Route.clearWalk(w, body, p, q), "5.05 over it: free")
end

finish()
