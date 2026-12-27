-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: up, then in (world/auto/upin): a headhitter (the platform to get onto is right over the
-- head: out from under it, up, back in) and the top of a wall from the ledge along it (straight up, then in)
-- (headless; nothing here is the live game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors = __T3("world/auto/floors")
local Route = __T3("world/auto/route")
local Moves = __T3("world/auto/moves")
local Recipes = __T3("world/auto/recipes")
local UpIn = __T3("world/auto/upin")
local CamPlan = __T3("world/auto/camplan")
M.exactParts, M.turnedBounds = true, true
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoUpInWorld"
folder.Parent = workspace
local Y = 200
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function clear() for _, c in ipairs(folder:GetChildren()) do c:Destroy() end end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local G = body.ground or 3
local function world() return E.trajectory:world() end
local function flat(v) return V(v.X, 0, v.Z) end
local function plan(s, g, opts, from)
	local m = Floors.Map.new({ E.char.model })
	m:scan(V(-60, Y - 40, -60), V(60, Y + 60, 60))
	local a, b = m.byPart[s], m.byPart[g]
	local r = Route.new(m, a, from or a.c, b, b.c, body, E.trajectory:world(), opts)
	r:run()
	return r.result, r
end
-- (a shelf and the next one right over it, `rise` studs up, both 4x1x5: Tower of True Skill's)
local function shelves(rise)
	return part("A", V(4, 1, 5), V(0, Y, 0)), part("B", V(4, 1, 5), V(0, Y + rise, 0))
end

section("which platforms it is for")
do
	local a, b = shelves(6)
	local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
	eq(UpIn.may(fa, fb, body), true, "right over the head")
	eq(UpIn.may(fb, fa, body), false, "not down")
	eq(UpIn.may(fa, Floors.of(part("Low", V(4, 1, 5), V(0, Y + 1.5, 0)), 89), body), false, "not a step")
	eq(UpIn.may(fa, Floors.of(part("High", V(4, 1, 5), V(0, Y + 13, 0)), 89), body), false, "not higher than a jump gets")
	eq(UpIn.may(fa, Floors.of(part("Far", V(4, 1, 5), V(6, Y + 6, 0)), 89), body), false, "not one farther away (2 studs)")
	eq(UpIn.may(fa, Floors.of(part("Beside", V(4, 6, 5), V(4, Y + 3, 0)), 89), body), true, "right beside it")
	clear()
end

section("a headhitter: out from under it, up, back in")
for _, rise in ipairs({ 6, 7 }) do
	local a, b = shelves(rise)
	local res = plan(a, b)
	check(res and res.reached, rise .. " up: a way")
	local st = res.steps[1]
	eq(st.to.part, b, "onto the shelf over it at once")
	eq(st.recipe, "up", "up, then in")
	local r = st.recipes[st.index]
	local s = r.script
	eq(#s, 4, "four parts: out, Space, no keys, in")
	check(flat(s[1].move):Dot(r.dir) < -0.999 and not s[1].tap, "out from under it first")
	check(s[2].tap and s[2].t > 0.1, "Space once it is out (" .. s[2].t .. " s)")
	check(s[3].move == nil and s[3].toward == nil and s[3].t - s[2].t < 0.06, "then no keys")
	check(s[4].toward ~= nil and s[4].t > s[3].t, "then in")
	-- (the camera still all the while, in shift lock)
	for i, sg in ipairs(s) do
		near(sg.look:Dot(r.look), 1, 1e-6, "part " .. i .. ": the camera still")
		eq(sg.lock, true, "part " .. i .. ": shift lock")
	end
	local pts, _, info = Recipes.run(st, r, body, world())
	check(pts ~= nil, "lands in the sim")
	-- (never with something over the head on the way up)
	eq(info.ceiling, nil, "the head hits nothing")
	-- (outside the shelf's side while under its top)
	local out = true
	for _, p in ipairs(pts) do if p.Y - 1 < Y + rise + 0.5 and p.Y + 2 > Y + rise - 0.5 and p.Y > Y + 0.5 + G + 0.5 and Floors.inside(st.to, p, -0.45) then out = false end end
	check(out, "beside it until over its top")
	clear()
end

section("no room on one side: out on another")
do
	local a, b = shelves(6)
	-- (walls 1.2 studs from three sides: no body goes up there)
	part("W1", V(1, 20, 12), V(3.6, Y + 8, 0))
	part("W2", V(1, 20, 12), V(-3.6, Y + 8, 0))
	part("W3", V(8, 20, 1), V(0, Y + 8, 4.1))
	local res = plan(a, b)
	check(res and res.reached, "a way")
	local r = res.steps[1].recipes[res.steps[1].index]
	near(r.dir:Dot(V(0, 0, 1)), 1, 1e-3, "out on the open side, in from it")
	part("W4", V(8, 20, 1), V(0, Y + 8, -4.1))
	res = plan(a, b)
	check(not (res and res.reached), "shut in all round: none")
	clear()
end

section("the top of a wall from the narrow ledge along it: straight up, then in")
do
	-- (Tower of True Skill, 6 to 7: it jumped to a block behind the wall and back to its top)
	local ledge = part("Ledge", V(4, 1, 1), V(0, Y, 0))
	local wall = part("Wall", V(4, 11, 1), V(0, Y, -1))
	part("Block", V(2, 11, 6), V(0, Y, -6.5))
	local res = plan(ledge, wall)
	check(res and res.reached, "a way")
	eq(res.steps[1].to.part, wall, "onto the wall at once, not over the block behind it")
	eq(res.steps[1].recipe, "up", "up, then in")
	local r = res.steps[1].recipes[res.steps[1].index]
	check(r.script[1].tap and r.script[1].move == nil, "Space alone first")
	near(r.dir:Dot(V(0, 0, -1)), 1, 1e-3, "in toward the wall")
	clear()
end

section("the camera another way: turned round, or sideways")
do
	local a, b = shelves(6)
	local step = Moves.link(Floors.of(a, 89), Floors.of(b, 89), V(0, Y + 0.5, 0), body)
	check(step and step.under and step.upin, "over all of it: only up, then in")
	local list, sims = UpIn.find(step, body, world())
	check(list and #list > 0 and #list <= UpIn.KEEP, "ways found (" .. tostring(list and #list) .. ", " .. sims .. " sims)")
	for i = 2, #list do check(list[i - 1].steady >= list[i].steady, "the steadiest first") end
	local r = list[1]
	for _, key in ipairs({ 1, 2, -1 }) do
		local r2 = UpIn.facing(r, key)
		eq(r2.key, key, "key " .. key)
		local want = CamPlan.yawOf(r.look) + key * math.pi / 2
		near(r2.look:Dot(CamPlan.dir(want)), 1, 1e-6, key .. ": the camera so many quarter turns round")
		for i, sg in ipairs(r2.script) do
			near(sg.look:Dot(r2.look), 1, 1e-6, "part " .. i .. " too")
			if sg.move then near(sg.move:Dot(r.script[i].move), 1, 1e-6, "the same way to go") end
		end
		check(r.script[1].look:Dot(r.look) > 0.999, "the first one is left as it is")
	end
	check(Recipes.run(step, UpIn.facing(r, 2), body, world()) ~= nil, "turned round it lands too")
	clear()
end

section("played with the camera where it already looks")
do
	local a, b = shelves(6)
	-- (the same way out, planned looking along it either way: S out and W in, or turned round)
	local seen = {}
	for _, i in ipairs({ 1, 3 }) do
		local yaw = i * math.pi / 2
		local res = plan(a, b, { yaw = yaw })
		local r = res.steps[1].recipes[res.steps[1].index]
		local off = math.abs((CamPlan.yawOf(r.look) - yaw + math.pi) % (2 * math.pi) - math.pi)
		check(off < 1e-3, "looking " .. i * 90 .. ": no turn (" .. math.deg(off) .. ")")
		seen[r.key] = true
	end
	check(seen[0] and seen[2], "with other keys")
	clear()
end

finish()
