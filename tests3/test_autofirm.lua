-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: the jumps of the way found that only just make it get their steadiest recipe, or a
-- sampled one (headless; the shapes of jumps in a tower whose first planned way missed in the game now and then)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
M.turnedBounds = true
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Sampler = __T3("world/auto/sampler")
local Recipes = __T3("world/auto/recipes")
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoFirmWorld"
folder.Parent = workspace
local function part(size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = "P", true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, p in ipairs(folder:GetChildren()) do p:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local Y = 200

local function plan(s, g, opts)
	local m = Floors.Map.new({ E.char.model })
	m:scan(V(-60, Y - 30, -60), V(60, Y + 60, 60))
	local a, b = m.byPart[s], m.byPart[g]
	local r = Route.new(m, a, a.c, b, b.c, body, E.trajectory:world(), opts)
	r:run()
	return r, a, b
end
local function first(r) local s = r.result.steps[1] return s, s.recipes and s.recipes[s.index] end

section("a small platform seven studs up: the recipe that lands from every nudged start, not the first that lands")
do
	local s, g = part(V(3, 1, 1), V(0, Y, 0)), part(V(1, 1, 1), V(-6.2, Y + 6.6, 6))
	-- (as if the one that comes first landed from 3 of 7 nudged starts, the one from the side from all)
	local steady = Sampler.steady
	Sampler.steady = function(st, r, ...)
		if r.name == "near" then return 3 / 7, true, 1 end
		if r.name == "side" then return 1, true, 7 end
		return steady(st, r, ...)
	end
	local r, a, b = plan(s, g)
	local st, rec = first(r)
	eq(rec and rec.name, "near", "the search takes the first that lands")
	local world = E.trajectory:world()
	check(Sampler.steady(st, rec, body, world) < Route.FIRM, "which only just does")
	local asked = 0
	eq(r:firm(nil, function() asked = asked + 1 end), true, "a surer one is there")
	eq(asked, 0, "among its recipes: nothing had to be sampled")
	r:run(nil, true)
	st, rec = first(r)
	check(r.result.reached and rec and not rec.sampled and rec.name ~= "near", "the way takes it (" .. tostring(rec and rec.name) .. ")")
	check(Sampler.steady(st, rec, body, world) >= Route.FIRM, "it lands from nearly everywhere around")
	check(st.script == rec.script and st.p == rec.p and st.recipe == rec.name, "the step plays that one")
	check(st.points ~= nil and (st.points[#st.points] - (st.land + V(0, 3, 0))).Magnitude < 1.5, "with its own path and landing")
	eq(st.time, st.points.t[#st.points], "and time")
	check(#st.recipes >= 2 and st.index == 1, "the others are kept for the next tries")
	eq(r:firm(nil), false, "each jump is looked at once")
	Sampler.steady = steady
	clear()
end

section("no recipe is sure: a sampled one")
do
	local s, g = part(V(3, 1, 1), V(0, Y, 0)), part(V(1, 1, 1), V(-6.0564, Y + 7, 6))
	-- (as if none of the recipes landed from more than 3 of 7 nudged starts)
	local steady = Sampler.steady
	Sampler.steady = function(st, r, ...)
		if not r.sampled then return 3 / 7, true, 1 end
		return steady(st, r, ...)
	end
	local r = plan(s, g)
	local st, rec = first(r)
	check(r.result.reached and rec and not rec.sampled, "a recipe makes it (" .. tostring(rec and rec.name) .. ")")
	local asked = 0
	eq(r:firm(nil, function() asked = asked + 1 end), true, "a surer one")
	eq(asked, 1, "looked for by sampling")
	r:run(nil, true)
	st, rec = first(r)
	check(r.result.reached and rec and rec.sampled and rec.steady > 3 / 7, "taken (" .. tostring(rec and rec.steady) .. ")")
	-- (out of time: the way stays as it is)
	r = plan(s, g)
	r.firmSpent = Route.FIRM_TIME
	eq(r:firm(nil), false, "no time left: left alone")
	-- (Search Power: four times the time)
	r.more, r.firmSpent = 4, Route.FIRM_TIME
	local given = nil
	r.sampleMove = function(_, _, _, _, _, _, time) given = time return true end
	eq(r:firm(nil), true, "four times as long: some left")
	eq(given, Route.FIRM_TIME * 4, "and a jump gets four times as long")
	r.firmSpent = Route.FIRM_TIME * 4
	eq(r:firm(nil), false, "but no more than that")
	-- (what is asked for: steadier, for less than one more hit)
	r = plan(s, g)
	st = r.result.steps[1]
	r.pairs[st.from][st.to].hurts = 5
	local most = nil
	r.sampleMove = function(_, x, y, slice, least, limit, time) most = { least, limit, x, y } return false end
	eq(r:firm(nil), false, "none sampled: nothing changed")
	check(most and most[1] > 3 / 7 and most[2] == 10 and most[3] == st.from and most[4] == st.to,
		"asked for a steadier one, for less than a hit more (" .. tostring(most and most[2]) .. ")")
	Sampler.steady = steady
	clear()
end

section("an easy jump: nothing to do")
do
	local s, g = part(V(8, 1, 8), V(0, Y, 0)), part(V(8, 1, 8), V(14, Y, 0))
	local r = plan(s, g)
	local steady, n = Sampler.steady, 0
	Sampler.steady = function(...) n = n + 1 return steady(...) end
	eq(r:firm(nil), false, "nothing to make surer")
	eq(n, 0, "not even looked at: it isn't tight")
	Sampler.steady = steady
	clear()
end
finish()
