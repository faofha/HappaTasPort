-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: the sampler (world/auto/sampler): jumps no recipe makes, found by trying many in the
-- sim (a platform right overhead: step off the side and swing back in), steady ones first, and the route using them
-- (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Recipes = __T3("world/auto/recipes")
local Sampler = __T3("world/auto/sampler")
-- (what the sampler finds by itself: these shapes have a move of their own, world/auto/upin)
local UpIn = __T3("world/auto/upin")
UpIn.may = function() return false end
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
-- (the tower's jump: two bars 4x1x1, one 6 studs right over the other)
local a = part("Low", Vector3.new(4, 1, 1), Vector3.new(0, Y - 0.5, 0))
local b = part("Over", Vector3.new(4, 1, 1), Vector3.new(0, Y + 5.5, 0))
local m = Floors.Map.new({ E.char.model })
m:scan(Vector3.new(-40, Y - 20, -40), Vector3.new(40, Y + 40, 40))
local fa, fb = m.byPart[a], m.byPart[b]
local world = E.trajectory:world()
local start, goal = Vector3.new(0, Y, 0), Vector3.new(0, Y + 6, 0)

section("a climb no plan reaches the end of: the found part is followed, then planned on")
do
	-- (five bars right over each other, 6 apart, and a target far over the last one: no way there)
	local bars = {}
	for i = 1, 5 do bars[i] = part("Bar" .. i, Vector3.new(4, 1, 1), Vector3.new(60, Y - 0.5 + (i - 1) * 6, 0)) end
	part("Unreachable", Vector3.new(4, 1, 4), Vector3.new(60, Y + 60, 0))
	local hrp = E.char.hrp
	hrp.CFrame = CFrame.new(60, Y + 3, 0)
	for _ = 1, 30 do M.step(1 / 60) end
	E.auto.target = Vector3.new(60, Y + 60.5, 0)
	local seen = {}
	E.auto:start()
	local n = 0
	while E.auto.planning and n < 60000 do M.step(1 / 60); n = n + 1; seen[E.auto.status] = true end
	local part1 = false
	for k in pairs(seen) do if k:find("part of the way", 1, true) then part1 = true end end
	check(part1 or tostring(E.auto.status):find("Following", 1, true) ~= nil, "follows the part it found: " .. tostring(E.auto.status))
	check(E.auto.route and E.auto.route.timedOut and not E.auto.route.reached, "as a piece")
	E.auto:stopRun("Stopped")
	for _, b2 in ipairs(bars) do b2:Destroy() end
end

finish()
