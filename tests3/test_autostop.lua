-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: a jump's sim ends with the jump (world/auto/recipes Recipes.run, trajectory/sim): at the
-- landing, or once it has fallen too far under the platform to get onto it; what it says stays the same (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "AutoStopWorld"
folder.Parent = workspace
local Y = 200
local V = Vector3.new
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local g, v = 196.2, 50 * Sim.JUMP_SCALE
local world
-- a jump or fall from a to b whatever the outlines say about it
local function stepOf(a, b, kind)
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	local p = Floors.nearest(fa, fb.c, 1)
	return { kind = kind or "jump", from = fa, to = fb, p = p, q = Floors.nearest(fb, p, 1), time = 0 }
end
local function flight(rise) return (v + math.sqrt(math.max(0, v * v - 2 * g * rise))) / g end
-- the same recipe with its whole time run, what a landing is looked for in afterwards
local function whole(step, r)
	local real = Sim.run
	local all, info
	Sim.run = function(st, input, w, opts)
		local o = { time = opts.time, every = opts.every, headPad = opts.headPad }
		all, info = real(st, input, w, o)
		return all, info
	end
	local pts, over = Recipes.run(step, r, body, world)
	Sim.run = real
	return pts, over, info, all
end

section("a jump that lands: the sim ends there")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(10, Y, 0))
	world = E.trajectory:world()
	local step = stepOf(a, b)
	local r = Recipes.plain(step, body)[1]
	local pts = Recipes.run(step, r, body, world)
	check(pts ~= nil, "lands")
	eq(pts and #Recipes.last, pts and #pts, "no point after the landing")
	local t = Recipes.last.t[#Recipes.last]
	check(t < flight(0) + 0.05, string.format("%.3f s run, the flight is %.3f", t, flight(0)))
	local full, _, _, all = whole(step, r)
	check(all.t[#all] > flight(0) + 0.3, string.format("(its whole time is %.3f)", all.t[#all]))
	eq(#full, #pts, "as many points as before")
	clear()
end

section("a jump that falls short: ends once it is too far under the platform")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(24, Y, 0))
	world = E.trajectory:world()
	local step = stepOf(a, b)
	local pts = Recipes.run(step, Recipes.plain(step, body)[1], body, world)
	eq(pts, nil, "misses")
	local last = Recipes.last[#Recipes.last]
	local t = Recipes.last.t[#Recipes.last]
	check(t < flight(0) + 0.15, string.format("%.3f s run", t))
	check(last.Y < Y + 0.5 and last.Y > Y + 0.5 - 5, string.format("ends %.2f from the top's height", last.Y - Y - 0.5))
	clear()
end

section("a fall: ends on the platform, or once past it")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(7, Y - 12, 0))
	world = E.trajectory:world()
	local step = stepOf(a, b, "fall")
	local r = Recipes.plain(step, body)[1]
	local pts = Recipes.run(step, r, body, world)
	check(pts ~= nil, "lands")
	eq(pts and #Recipes.last, pts and #pts, "no point after the landing")
	b.Position = V(30, Y - 12, 0)
	world = E.trajectory:world()
	local far = stepOf(a, b, "fall")
	eq(Recipes.run(far, Recipes.plain(far, body)[1], body, world), nil, "too far: misses")
	local last = Recipes.last[#Recipes.last]
	check(last.Y > Y - 12 - 6, string.format("ends %.2f from its top's height", last.Y - (Y - 11.5)))
	clear()
end

section("a dead jump still says what it walked into")
do
	local a, b = part("A", V(12, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(14, Y, 0))
	part("Low", V(12, 1, 6), V(0, Y + 6.2, 0))
	local wall = part("Wall", V(1, 6, 6), V(5.5, Y + 3, 0))
	world = E.trajectory:world()
	local step = stepOf(a, b)
	step.p = V(2, Y + 0.5, 0)
	local r = Recipes.plain(step, body)[1]
	local pts, _, info = Recipes.run(step, r, body, world)
	eq(pts, nil, "misses")
	check(info and info.deadJump, "the ceiling takes the jump")
	eq(info and info.wallPart, wall, "and the wall is named")
	clear()
end

section("a platform with rungs under it: a jump that comes in low may still climb up")
do
	local a, b = part("A", V(6, 1, 6), V(0, Y, 0)), part("B", V(6, 1, 6), V(16.6, Y, 0))
	for i = 1, 4 do part("Rung" .. i, V(6, 1, 6), V(16.6, Y - 2 * i, 0)) end
	world = E.trajectory:world()
	local step = stepOf(a, b)
	step.to.ladders = { { lo = Y - 7.5, y = Y + 0.5 } }
	local r = Recipes.plain(step, body)[1]
	r.span = 3
	local pts = Recipes.run(step, r, body, world)
	local full = whole(step, r)
	check(full ~= nil, "(climbs up when all of it is run)")
	check(pts ~= nil, "and with the early end")
	eq(pts and #pts, full and #full, "the same way")
	clear()
end

section("the same results as with the whole time")
do
	local rng = Random.new(3)
	local n, landed, less, more = 0, 0, 0, 0
	for k = 1, 40 do
		local gap, rise = rng:NextNumber(2, 12), rng:NextNumber(-14, 8)
		local thick = rng:NextNumber() < 0.5 and 1 or 8
		local a = part("A", V(6, 1, 6), V(0, Y, 0))
		local b = part("B", V(6, thick, 6), V(6 + gap, Y + 0.5 + rise - thick / 2, rng:NextNumber(-4, 4)))
		if rng:NextNumber() < 0.5 then part("W", V(1, 9, 3), V(3 + gap / 2, Y + rng:NextNumber(-3, 8), rng:NextNumber(-3, 3))) end
		world = E.trajectory:world()
		local step = stepOf(a, b, (rise < -2 and rng:NextNumber() < 0.5) and "fall" or "jump")
		for i, r in ipairs(Recipes.plain(step, body)) do
			if i > 4 then break end
			local pts, over, info = Recipes.run(step, r, body, world)
			local t1 = Recipes.last and Recipes.last.t[#Recipes.last] or 0
			local pts2, over2, info2, all = whole(step, r)
			n = n + 1
			if (pts ~= nil) ~= (pts2 ~= nil) then check(false, string.format("case %d recipe %d (%s): %s, with its whole time %s", k, i, step.kind, tostring(pts ~= nil), tostring(pts2 ~= nil))) end
			if pts and pts2 then
				landed = landed + 1
				if #pts ~= #pts2 or (pts[#pts] - pts2[#pts2]).Magnitude > 1e-9 then check(false, "case " .. k .. ": another landing") end
			end
			if pts == nil and over ~= over2 then check(false, "case " .. k .. ": passed over it or not") end
			if not (info and info.blocked) then
				less, more = less + t1, more + all.t[#all]
			end
		end
		clear()
	end
	check(landed > 30 and landed < n - 30, landed .. " of " .. n .. " land")
	check(less < more * 0.7, string.format("%.0f s of sims instead of %.0f", less, more))
end
finish()
