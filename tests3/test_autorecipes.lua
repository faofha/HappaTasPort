-- ================================================================================================
-- TASpectrum 3.23, Auto Complete step 2: moves as recipes (world/auto/recipes): the variations tried for a jump (the
-- takeoff nearest the landing first), a headhitter found by a later variation, tight and easy jumps, and the cap on
-- sims per move (headless)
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
folder.Name = "AutoRecipesWorld"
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
-- (the sim's world is a snapshot of the parts when it is made: one per section, after its parts)
local world
local function link(pa, pb)
	local a, b = Floors.of(pa, 89), Floors.of(pb, 89)
	return Moves.link(a, b, a.c, body)
end

section("the takeoff nearest b first")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	world = E.trajectory:world()
	local step = link(a, b)
	eq(step and step.kind, "jump", "a jump")
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "lands")
	eq(step.recipe, "near", "the nearest takeoff")
	check(step.script ~= nil and step.script[1].tap == true, "its script taps Space at the start")
	clear()
end

section("a headhitter: a slab over the takeoff edge, a late jump in coyote time")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	local slab = part("Slab", Vector3.new(3, 1, 6), Vector3.new(1.5, Y + 6.5, 0)) -- (bottom at Y + 6: x 0 .. 3, to the edge)
	world = E.trajectory:world()
	local step = link(a, b)
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "lands")
	check(step.recipe ~= "near", "not with the plain jump from under the slab (" .. tostring(step.recipe) .. ")")
	local into = false
	for _, p in ipairs(pts or {}) do
		-- (the sim's ceiling check reaches 0.8 out from the root, its corners)
		if p.X > 0 - 0.8 and p.X < 3 + 0.8 and p.Y + 2 > Y + 6 + 1e-3 then into = string.format("%.2f %.3f", p.X, p.Y - Y) end
	end
	check(not into, "the path never rises into the slab " .. tostring(into) .. " " .. tostring(step.recipe))
	slab:Destroy()
	clear()
end

section("a tight jump, an easy jump")
do
	local reach = Moves.reach(body, 0)
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	-- (3.27: a solid block, its top where the plate's was: a thin plate falling short at chest height is climbed by
	-- Roblox's ladder rule, live 2026-12-15, so a nudged jump onto a plate is saved and not tight)
	local b = part("B", Vector3.new(6, 6, 6), Vector3.new(6 + reach * 0.97, Y - 2.5, 0))
	world = E.trajectory:world()
	local step = link(a, b)
	local route = { step }
	check(Moves.check(step, body, world) ~= nil, "the long jump lands")
	Recipes.tighten(route, body, world)
	eq(step.tight, true, "a jump at 97 % of the reach is tight")
	clear()
	a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	b = part("B", Vector3.new(6, 1, 6), Vector3.new(8, Y, 0))
	world = E.trajectory:world()
	step = link(a, b)
	check(Moves.check(step, body, world) ~= nil, "the short jump lands")
	Recipes.tighten({ step }, body, world)
	eq(step.tight, false, "a 2-stud gap is easy")
	clear()
end

section("at most MAX_SIMS sims a move")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(10, Y, 0))
	part("Wall", Vector3.new(1, 40, 40), Vector3.new(5, Y + 10, 0))
	world = E.trajectory:world()
	local step = link(a, b)
	local real, n = Sim.run, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	local pts = Moves.check(step, body, world)
	Sim.run = real
	eq(pts, nil, "a wall all the way: no way")
	eq(step.sense, "blocked", "3.43: the line's rays see the wall before any sim, too wide to go round")
	eq(n, 1, "3.43: so only the first plain recipe runs (in case the arc clears what the rays met)")
	-- (without that look (Recipes.find on its own): the miss picks the variations)
	n = 0
	Sim.run = function(...) n = n + 1; return real(...) end
	local s2 = link(a, b)
	Recipes.find(s2, body, world, nil, Recipes.plain(s2, body))
	Sim.run = real
	check(n >= 2, "tried more than one recipe (" .. n .. ")")
	check(n <= 8, "the wall picks the variations that can help: the sides and the late jumps (" .. n .. ")")
	local cap = Recipes.MAX_SIMS
	Recipes.MAX_SIMS, n = 3, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	local s3 = link(a, b)
	Recipes.find(s3, body, world, nil, Recipes.plain(s3, body))
	Sim.run, Recipes.MAX_SIMS = real, cap
	eq(n, 3, "never more than MAX_SIMS")
	clear()
end

local function outside(pts, blk, label)
	local c, h = blk.Position, blk.Size / 2
	for i, p in ipairs(pts or {}) do
		if math.abs(p.X - c.X) < h.X and math.abs(p.Z - c.Z) < h.Z and math.abs(p.Y - c.Y) < h.Y + 1 then
			check(false, label .. ": point " .. i .. " inside the blocker")
			return
		end
	end
	check(pts ~= nil, label .. ": the path goes round")
end

section("a simple wrap: a block across the join of two floors")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(3, Y, 0))
	local blk = part("Block", Vector3.new(2, 12, 6), Vector3.new(0, Y + 6.5, 0))
	world = E.trajectory:world()
	local step = link(a, b)
	step.kind = "jump"
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "found")
	check(step.recipe and step.recipe:sub(1, 4) == "wrap", "a wrap (" .. tostring(step.recipe) .. ")")
	eq(step.technique, true, "marked a technique")
	outside(pts, blk, "simple wrap")
	-- (3.5: in shift lock first, as players wrap, round the right side (+Z, moving +X) with D held)
	eq(step.recipe, "wrap lock", "in shift lock")
	local ws, firstPlain, lastLock = Recipes.wraps(step, body, blk), math.huge, 0
	for i, r in ipairs(ws) do
		if r.lock then lastLock = i elseif firstPlain == math.huge then firstPlain = i end
	end
	check(lastLock > 0 and lastLock < firstPlain, "every shift-lock wrap before the plain ones (" .. lastLock .. ", " .. firstPlain .. ")")
	check(ws[1].lock and ws[1].points[2].Z > 0, "the first wrap goes round the right side (" .. tostring(ws[1].points[2]) .. ")")
	-- (facing the block: moving +X with the camera a quarter turn to the left of it is D)
	check(ws[1].side == 1 and ws[1].look:Dot(ws[1].dir:Cross(Vector3.yAxis)) < -0.999, "with D held (" .. tostring(ws[1].look) .. ")")
	check((blk.Position - ws[1].points[2]):Dot(ws[1].look) > 0, "facing the block")
	-- (round its left side: A, facing it too: 3.5)
	local left = nil
	for _, r in ipairs(ws) do if r.lock and r.points[2].Z < 0 then left = left or r end end
	check(left and left.side == -1 and (blk.Position - left.points[2]):Dot(left.look) > 0, "round the left with A held, facing it (" .. tostring(left and left.look) .. ")")
	check(ws[firstPlain].side == 0 and ws[firstPlain].points[2].Z > 0, "the first plain one round the right too")
	-- (a plain one much shorter than any in shift lock comes first)
	local cost = Recipes.W_COST
	Recipes.W_COST = -10
	check(not Recipes.wraps(step, body, blk)[1].lock, "a plain one that saves W_COST comes first")
	Recipes.W_COST = cost
	local none = Recipes.wraps(step, body, blk, true)
	check(#none > 0, "noLock: wraps")
	for _, r in ipairs(none) do if r.lock or r.side ~= 0 or not r.free then none = nil break end end
	check(none, "noLock: no shift-lock wraps (3.24)")
	-- (a platform a stud deep has one takeoff: each way once)
	local thin = Recipes.wraps(link(part("Thin", Vector3.new(1, 1, 6), Vector3.new(-1.5, Y, 0)), b), body, blk)
	local keys = {}
	for _, r in ipairs(thin) do
		local key = string.format("%s %.2f %.2f %.1f", tostring(r.lock), r.p.X, r.p.Z, r.points[2].Z)
		keys[key] = (keys[key] or 0) + 1
	end
	local twice = nil
	for key, n in pairs(keys) do if n > 1 then twice = key end end
	check(#thin > 0 and twice == nil, "no way twice (" .. #thin .. ", " .. tostring(twice) .. ")")
	-- (the block 0.4 toward the right: the left a little shorter, by less than LEFT_COST: still the right first)
	blk.Position = blk.Position + Vector3.new(0, 0, 0.4)
	local ws2 = Recipes.wraps(step, body, blk)
	check(ws2[1].points[2].Z > 0, "a little shorter on the left: still the right (" .. tostring(ws2[1].points[2]) .. ")")
	-- (much shorter on the left: the left)
	blk.Position = blk.Position + Vector3.new(0, 0, 2)
	local ws3 = Recipes.wraps(step, body, blk)
	check(ws3[1].points[2].Z < 0, "much shorter on the left: the left (" .. tostring(ws3[1].points[2]) .. ")")
	clear()
end

section("a stickout wrap: a plate across the gap at head height")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(9, Y, 0))
	part("Pillar", Vector3.new(3, 20, 2), Vector3.new(5, Y + 10, 7))
	local plate = part("Plate", Vector3.new(3, 6, 8), Vector3.new(5, Y + 8, 2)) -- (over the gap from jump head height up, too tall to land on, from the pillar out to z -2)
	world = E.trajectory:world()
	local step = link(a, b)
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "found")
	check(step.recipe and step.recipe:sub(1, 4) == "wrap", "a wrap (" .. tostring(step.recipe) .. ")")
	outside(pts, plate, "stickout")
	local minZ = math.huge
	for _, p in ipairs(pts or {}) do minZ = math.min(minZ, p.Z) end
	check(minZ < -2, "round the plate's free end, not into the pillar (" .. minZ .. ")")
	clear()
end

section("a cylinder wrap")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 6), Vector3.new(3, Y, 0))
	local cyl = part("Cyl", Vector3.new(12, 4, 4), Vector3.new(0, Y + 6.5, 0))
	cyl.Shape = Enum.PartType.Cylinder
	cyl.CFrame = CFrame.new(0, Y + 6.5, 0) * CFrame.Angles(0, 0, math.pi / 2)
	world = E.trajectory:world()
	local step = link(a, b)
	step.kind = "jump"
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "found round the cylinder")
	check(step.recipe and step.recipe:sub(1, 4) == "wrap", "a wrap (" .. tostring(step.recipe) .. ")")
	clear()
end

section("shift lock: the narrow side through a 1.6-stud slot")
do
	local a = part("A", Vector3.new(6, 1, 8), Vector3.new(-3, Y, 0))
	local b = part("B", Vector3.new(6, 1, 8), Vector3.new(3, Y, 0))
	part("B1", Vector3.new(2, 12, 4.8), Vector3.new(0, Y + 6.5, -1.6)) -- (z -4 .. 0.8)
	part("B2", Vector3.new(2, 12, 1.6), Vector3.new(0, Y + 6.5, 3.2)) -- (z 2.4 .. 4: a 1.6 slot between)
	part("Back", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, -4.5))
	part("Front", Vector3.new(20, 12, 1), Vector3.new(0, Y + 6.5, 4.5)) -- (3.44: no way round B2's outer end in the air)
	world = E.trajectory:world()
	local step = link(a, b)
	step.kind = "jump"
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "found through the slot")
	local rec = step.recipes and step.recipes[step.index]
	check(rec and rec.lock and rec.side ~= 0, "with shift lock, side on (" .. tostring(step.recipe) .. ")")
	local step2 = link(a, b)
	step2.kind, step2.noLock = "jump", true
	eq(Moves.check(step2, body, world), nil, "planned without shift-lock wraps: none through the slot (3.24)")
	clear()
end

section("a truss climb")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 20, 2), Vector3.new(4, Y + 9.5, 0), "TrussPart") -- (x 3 .. 5, top Y + 19.5)
	world = E.trajectory:world()
	local step = link(a, t)
	eq(step and step.kind, "climb", "a truss 19 studs up: a climb")
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "climbed onto the top")
	local rose = true
	for i = 2, #(pts or {}) do if pts[i].Y < pts[i - 1].Y - 3 then rose = false end end
	check(rose, "up the truss, no fall")
	near(step.time or 0, 19 / (0.7 * 16), 0.8, "about the climb's time (" .. tostring(step.time) .. ")")
	clear()
end

section("a tall truss, a truss under a ceiling")
do
	local a = part("A", Vector3.new(6, 1, 6), Vector3.new(0, Y, 0))
	local t = part("Truss", Vector3.new(2, 50, 2), Vector3.new(4, Y + 24.5, 0), "TrussPart")
	world = E.trajectory:world()
	local step = link(a, t)
	local real, n = Sim.run, 0
	Sim.run = function(...) n = n + 1; return real(...) end
	local pts = Moves.check(step, body, world)
	check(pts ~= nil, "a 50-stud truss climbed")
	check(n <= Recipes.MAX_SIMS, "in at most MAX_SIMS sims (" .. n .. ")")
	Recipes.tighten({ step }, body, world)
	eq(step.tight, false, "a tall climb isn't tight (the nudged run keeps the climb's time, review)")
	part("Lid", Vector3.new(8, 1, 8), Vector3.new(4, Y + 51, 0))
	world = E.trajectory:world()
	step = link(a, t)
	local t0 = os.clock()
	n = 0
	pts = Moves.check(step, body, world)
	Sim.run = real
	eq(pts, nil, "a lid over the top: no climb")
	check(n <= 2, "a climb that grabbed and failed isn't tried 6 times (" .. n .. " sims, review)")
	check(os.clock() - t0 < 20, "and it ends")
	clear()
end

finish()
