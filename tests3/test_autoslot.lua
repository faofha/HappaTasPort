-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: a ladder of plain bars whose lowest one is a jump over the platform: a jump into the
-- slot, caught, then up the bars onto the top one (headless; the shapes of a tower's stairs and the wall over them)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Route = __T3("world/auto/route")
local V = Vector3.new
__T3("world/auto/sampler").GRAB_KEEP = 2 -- (a climb is slow to simulate here)
local folder = Instance.new("Folder")
folder.Name = "AutoSlotWorld"
folder.Parent = workspace
local Y = 200
-- (x and z swapped: the mock's boxes facing along X have their sides swapped)
local C = V(1000 + 135.9, Y - 131.1, -168.2)
local function at(size, x, y, z)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = "P", true, V(size.Z, size.Y, size.X), V(z, y, x) + C
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2

local a = at(V(3, 12, 1), 167.7, 125.1, -135.9)
at(V(3, 11, 1), 167.7, 125.6, -136.9); at(V(3, 10, 1), 167.7, 126.1, -137.9)
at(V(2, 5, 1), 168.2, 139.6, -137.9); at(V(2, 5, 1), 168.2, 139.6, -136.9); at(V(2, 5, 1), 168.2, 139.6, -135.9)
at(V(2, 12, 1), 168.2, 136.1, -134.9); at(V(2, 7, 1), 168.2, 138.6, -131.9)
at(V(2, 1, 2), 168.2, 135.6, -133.4); at(V(2, 4, 2), 168.2, 138.1, -133.4); at(V(2, 1, 2), 168.2, 141.6, -133.4)
local top = nil
for _, y in ipairs({ 143.6, 145.6, 147.6, 149.6 }) do top = at(V(2, 1, 16), 168.2, y, -139.4) end
local map = Floors.Map.new({ E.char.model })
map:scan(V(980, Y - 20, -20), V(1020, Y + 40, 20))
map:findLadders()
local A, B = map.byPart[a], map.byPart[top]

section("the jump into the slot and the climb")
do
	check(A ~= nil and B ~= nil, "both floors are there")
	local step = Moves.link(A, B, A.c, body, B.c)
	check(step ~= nil and step.grab == true, "a jump at the ladder (" .. tostring(step and step.kind) .. ")")
	if step then
		local pts = Moves.check(step, body, E.trajectory:world())
		check(pts ~= nil, "it gets up (" .. tostring(step.sims) .. " sims)")
		local last = pts and pts[#pts]
		check(last ~= nil and math.abs(last.Y - 3 - (Y + 19)) < 0.6, "onto the top bar (" .. tostring(last) .. ")")
		check(step.recipes ~= nil and #step.recipes >= 2, "more than one way kept for the next tries (" .. tostring(step.recipes and #step.recipes) .. ")")
		check((step.sims or 999) < 400, "without searching for long (" .. tostring(step.sims) .. " sims)")
	end
end

section("the route takes it, after a miss streak too")
do
	for _, times in ipairs({ 0, 1, 2 }) do
		-- (only the way to the top bar: the others are not what is tested)
		local r = Route.new(map, A, A.c, B, B.c, body, E.trajectory:world(), { barred = function(_, f) return f == B and times or 2 end })
		r:run()
		local n = 0
		for _, s in ipairs(r.result.steps) do if s.ladder then n = n + 1 end end
		if times < 2 then
			check(r.result.reached and n == 1, "by the ladder, barred " .. times .. " times (" .. tostring(r.result.reached) .. ", " .. n .. ")")
		else
			eq(n, 0, "not a third time")
		end
	end
end

section("a ladder whose lowest bar is over a jump's height: no such move")
do
	local low = at(V(8, 1, 8), 160, 126.6, -135.9) -- (4 studs lower)
	local m2 = Floors.Map.new({ E.char.model })
	m2:scan(V(980, Y - 20, -20), V(1020, Y + 40, 20))
	m2:findLadders()
	local s = Moves.link(m2.byPart[low], m2.byPart[top], nil, body, nil)
	check(not (s and s.grab), "none from there")
end

finish()
