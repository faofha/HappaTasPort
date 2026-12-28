-- needs: ui follow
-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: a run along the way ahead (world/autocomplete + world/auto/waymap): a target high up a
-- winding tower is reached though the straight line to it grows on the way, a leg at a time; a dead end is taken back to
-- one of the last platforms, from where another way leads on, and the TAS keeps nothing of it; a target with no way at all
-- still ends the run; the planning dots are the fixed spots, and the tab says how many platforms are left (headless)
-- ================================================================================================
local V = Vector3.new
local function topOf(p) return p.Position + V(0, p.Size.Y / 2, 0) end
-- a run from platform s to platform g (or a point). -> the frames it took
local function go(s, g, n, onFrame)
	toIdleEmpty()
	place(topOf(s) + V(0, G, 0))
	E.auto.target = typeof(g) == "Vector3" and g or topOf(g)
	statuses = {}
	eq(E.auto:start(), true, "started")
	return run(n or 6000, onFrame)
end
local function said() return table.concat(statuses, " | ") end
-- the platforms the recorded run stands on, in order
local function stoodOn()
	local out = {}
	for i = 1, E.tl:count() do
		local p = E.tl:get("Cframe", i, 1) and Vector3.new(E.tl:get("Cframe", i, 1), E.tl:get("Cframe", i, 2), E.tl:get("Cframe", i, 3))
		for _, c in ipairs(folder:GetChildren()) do
			local h = c.Size / 2
			if p and math.abs(p.X - c.Position.X) <= h.X and math.abs(p.Z - c.Position.Z) <= h.Z and math.abs(p.Y - G - top(c)) < 0.05
				and out[#out] ~= c.Name then out[#out + 1] = c.Name end
		end
	end
	return table.concat(out, " ")
end
-- the longest step between two frames of the recorded run (studs)
local function worstStep()
	local worst, last = 0, nil
	for i = 1, E.tl:count() do
		local p = Vector3.new(E.tl:get("Cframe", i, 1), E.tl:get("Cframe", i, 2), E.tl:get("Cframe", i, 3))
		if last then worst = math.max(worst, (p - last).Magnitude) end
		last = p
	end
	return worst
end

section("up a winding tower")
do
	local p, n = {}, 16
	local ring = { { -14, -14 }, { 0, -14 }, { 14, -14 }, { 14, 0 }, { 14, 14 }, { 0, 14 }, { -14, 14 }, { -14, 0 } }
	for i = 0, n do
		local r = ring[i % 8 + 1]
		p[i] = part("T" .. i, V(9, 1, 9), V(r[1], Y + 2.5 * i, r[2]))
	end
	-- (a post up its middle that ends short of the target)
	for i = 1, 8 do
		local s = i % 2 == 0 and 1 or -1
		part("Post" .. i, V(3, 1, 3), V(2 * s, Y + 4 * i - 1, -2 * s))
	end
	local frames = go(p[0], p[n])
	eq(E.auto.status, "Arrived", "at the top (" .. frames .. " frames; " .. said():sub(1, 300) .. ")")
	-- (its foot is a short cut from one platform to the next)
	check(not stoodOn():find("Post[3-8]"), "not up the post (" .. stoodOn() .. ")")
	toIdleEmpty()
	clear()
end

section("a far target the way first leads away from")
do
	-- (150 studs away from it, 230 along, 150 back: the straight line grows over the first pieces)
	local p, n = {}, 0
	local function add(x, z) p[n] = part("U" .. n, V(9, 1, 9), V(x, Y + n * 1.5, z)); n = n + 1 end
	for i = 0, 11 do add(-13 * i, 0) end
	for i = 1, 17 do add(-13 * 11, 13 * i) end
	for i = 1, 11 do add(-13 * 11 + 13 * i, 13 * 17) end
	local goal = p[n - 1]
	check((topOf(goal) - topOf(p[0])).Magnitude > AC.SEGMENT, "a far target")
	local pieces, togo, widest = 0, {}, 0
	local frames = go(p[0], goal, 9000, function()
		local bx = E.auto.box
		if bx then widest = math.max(widest, (bx.hi - bx.lo).X, (bx.hi - bx.lo).Z) end
		local r = E.auto.toGo
		if r and r ~= togo[#togo] then togo[#togo + 1] = r end
	end)
	for _, s in ipairs(statuses) do if s:find("^Planning the next piece") then pieces = pieces + 1 end end
	eq(E.auto.status, "Arrived", "there (" .. frames .. " frames; " .. said():sub(-300) .. ")")
	check(pieces >= 1 and pieces <= 6, "a leg of the way at a time (" .. pieces .. " more pieces)")
	check(#togo >= 2 and togo[1].there == true and togo[1].n >= 20 and togo[#togo].n < togo[1].n, "and says how many platforms are left ("
		.. tostring(togo[1] and togo[1].n) .. " at first)")
	check(widest > 0 and widest <= AC.SEGMENT + 2 * __T3("world/auto/waymap").LEG_MARGIN + 30, "each piece's own map stays small (" .. widest .. " studs)")
	check(worstStep() < 1.5, "one run without a jump in it (" .. string.format("%.2f", worstStep()) .. ")")
	toIdleEmpty()
	clear()
end

section("a jump that never lands in the game: back to where another way begins")
do
	-- A > B > C > G; C is there for the planner, but the game's body falls through it. A > D > E > F > H > G goes round
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("B", V(6, 1, 6), V(12, Y, 0))
	local c = part("C", V(6, 1, 6), V(24, Y, 0))
	local g = part("G", V(6, 1, 6), V(36, Y, 0))
	part("D", V(6, 1, 6), V(-6, Y, 11))
	part("E", V(6, 1, 6), V(5, Y, 18))
	part("F", V(6, 1, 6), V(17, Y, 18))
	part("H", V(6, 1, 6), V(28, Y, 11))
	c:SetAttribute("TestGhost", true)
	local frames = go(a, g, 9000)
	eq(E.auto.status, "Arrived", "there (" .. frames .. " frames; " .. said():sub(-400) .. ")")
	check(saw("^Going back"), "went back first")
	local on = stoodOn()
	eq(on, "A D E F H G", "the TAS keeps only the way that worked")
	check(worstStep() < 1.5, "one run without a jump in it (" .. string.format("%.2f", worstStep()) .. ")")
	eq(E.auto.running, false, "stopped")
	toIdleEmpty()
	clear()
end

section("a dead end the planner only sees from close by")
do
	-- A drops down to B, from where a wall keeps it from G; round it over D, E, F, H, up on A's height. B is one leg
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("B", V(6, 1, 6), V(12, Y - 12, 0))
	local g = part("G", V(8, 1, 8), V(26, Y - 12, 0))
	part("Wall", V(1, 40, 24), V(18.5, Y - 2, -4))
	part("D", V(5, 1, 5), V(2, Y, 13))
	part("E", V(5, 1, 5), V(8, Y, 24))
	part("F", V(5, 1, 5), V(20, Y, 26))
	part("H", V(5, 1, 5), V(27, Y, 16))
	local leg, piece, tries = AC.LEG, AC.PIECE_TIME, 0
	AC.LEG, AC.PIECE_TIME = 1, 1
	E.auto.target = nil
	local frames = go(a, g, 9000)
	AC.LEG, AC.PIECE_TIME = leg, piece
	eq(E.auto.status, "Arrived", "there (" .. frames .. " frames; " .. said():sub(-500) .. ")")
	local on = stoodOn()
	check(not on:find("B"), "the TAS keeps only the way that worked (" .. on .. ")")
	check(worstStep() < 1.8, "one run without a jump in it (" .. string.format("%.2f", worstStep()) .. ")")
	toIdleEmpty()
	clear()
end

section("no way at all: it still ends")
do
	-- (two ways that both end short of a target nothing gets to)
	local a = part("A", V(6, 1, 6), V(0, Y, 0))
	part("B", V(6, 1, 6), V(12, Y, 0))
	part("C", V(6, 1, 6), V(24, Y, 0))
	part("D", V(5, 1, 5), V(2, Y, 13))
	part("E", V(5, 1, 5), V(13, Y, 16))
	local g = part("G", V(6, 1, 6), V(330, Y + 40, 0))
	local frames = go(a, g, 9000)
	eq(E.auto.running, false, "ends (" .. frames .. " frames)")
	check(E.auto.status:find("^No way found") ~= nil, "and says so: " .. tostring(E.auto.status))
	check((E.char.hrp.Position - topOf(folder:FindFirstChild("C"))).Magnitude < 6, "as near as it gets (" .. tostring(E.char.hrp.Position) .. ")")
	check((E.auto.backs or 0) <= AC.MAX_BACKS, "without going back and forth (" .. tostring(E.auto.backs) .. ")")
	toIdleEmpty()
	clear()
end

section("the good spots: the last few platforms, those cut are gone")
do
	local p = {}
	for i = 0, 14 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y, 0)) end
	go(p[0], p[14], 6000)
	eq(E.auto.status, "Arrived", "there")
	local s = E.auto.spots
	eq(#s, AC.SPOTS, "the last " .. AC.SPOTS)
	local up = true
	for i = 2, #s do if not (s[i].n > s[i - 1].n and s[i].t > s[i - 1].t) then up = false end end
	check(up, "in order")
	check(s[#s].floor.part == p[14] or s[#s].floor.part == p[13], "the newest last (" .. s[#s].floor.part.Name .. ")")
	local f = s[4].n
	E.auto:rewindTo(f)
	eq(#E.auto.spots, 4, "taken back to the fourth: those after it are gone")
	toIdleEmpty()
	clear()
end

section("which of them it goes back to, and how often")
do
	-- (platforms A, B, C and the seconds of the way left from each)
	local left, floors = { A = 30, B = 20, C = 40 }, {}
	for i, n in ipairs({ "A", "B", "C" }) do floors[n] = { part = n, c = V(10 * i, 0, 0) } end
	local planned = {}
	local me = setmetatable({ E = { frame = 100, tl = { count = function() return 100 end, get = function(_, _, n) return n / 10 end } }, spots = {}, slice = {},
		way = { solve = function() end, left = function(_, f) return left[f.part] end },
		rewindTo = function(_, n) planned[#planned + 1] = n end, plan = function() return true end }, { __index = AC })
	me:keepSpot(5, floors.A, V(0, 0, 0))
	me.spots[1].tried = 1
	me:keepSpot(5, floors.A, V(1, 0, 0))
	eq(#me.spots, 1, "planned again from the same frame: one spot")
	eq(me.spots[1].tried, 1, "with the times it was gone back to")
	me.spots[1].tried = 0
	me:keepSpot(20, floors.B, V(0, 0, 0))
	near(me.spots[2].t, 2, 1e-9, "its time in the run")
	local here = { start = floors.C, pos = V(0, 0, 0) }
	eq(me:backSpot(here), me.spots[2], "B: 22 s all in all, A 30.5")
	left.B = 36
	eq(me:backSpot(here), me.spots[1], "B only saves four seconds: A")
	left.A, left.B = 60, 60
	eq(me:backSpot(here), nil, "longer from both: stay")
	left.A, left.B = 30, 20
	eq(me:backSpot({ start = floors.B, pos = V(0, 0, 0) }), nil, "not to where it stands")
	left.C, left.B = 10, 1
	eq(me:backSpot({ start = floors.B, pos = V(0, 0, 0) }), nil, "nor from the better one")
	left.B, left.C = 20, 40
	-- (each spot SPOT_TRIES times, MAX_BACKS times in all)
	for _ = 1, AC.SPOT_TRIES do me:goBack(me.spots[2]) end
	eq(planned[1], 20, "back to its frame")
	eq(me.backs, AC.SPOT_TRIES, "counted")
	eq(me:backSpot(here), me.spots[1], "tried twice: the other one")
	me.backs = AC.MAX_BACKS
	eq(me:backSpot(here), nil, "often enough: no more")
	me.backs = 0
	me.E.frame = 5
	eq(me:backSpot(here), nil, "nor to the frame it is on")
	me.E.frame = 100
	-- (a route over one of them)
	local res = { steps = { { from = floors.C, to = floors.B }, { from = floors.B, to = floors.A }, { from = floors.A, to = floors.A } } }
	eq(me:passed(res), me.spots[1], "a way over A: from A on")
	res = { steps = { { from = floors.C, to = floors.C } } }
	eq(me:passed(res), nil, "over none")
end

section("further on the times it went back are forgotten")
do
	local p = {}
	for i = 0, 14 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y, 0)) end
	local at = {}
	go(p[0], p[14], 6000, function()
		if not at.set and E.auto.following then E.auto.backs, E.auto.sinceBack, at.set = 3, 0, true end
		if at.set and (E.auto.sinceBack or 0) < AC.BACKS_OVER and E.auto.running then at.most = E.auto.backs end
	end)
	eq(at.most, 3, "kept for a while")
	eq(E.auto.backs, 0, "after " .. AC.BACKS_OVER .. " platforms: 0")
	toIdleEmpty()
	clear()
end

section("platforms that come in while it runs")
do
	-- (the game streams them in: the second half of the way isn't there at the start)
	local p = {}
	for i = 0, 6 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y, 0)) end
	local g = part("G", V(6, 1, 6), V(252, Y, 0))
	local later, known = false, false
	go(p[0], g, 9000, function()
		local way = E.auto.way
		known = known or (p[12] ~= nil and way ~= nil and way.map.byPart[p[12]] ~= nil)
		if not later and E.char.hrp.Position.X > 20 then
			later = true
			for i = 7, 20 do p[i] = part("P" .. i, V(6, 1, 6), V(12 * i, Y, 0)) end
		end
	end)
	eq(later, true, "it set out")
	eq(E.auto.status, "Arrived", "and got there over the new ones (" .. said():sub(-200) .. ")")
	eq(known, true, "the way ahead knows them")
	toIdleEmpty()
	clear()
end

section("the planning dots: the fixed spots, and the way ahead")
do
	local p = {}
	for i = 0, 30 do p[i] = part("P" .. i, V(9, 1, 9), V(13 * i, Y, 0)) end
	toIdleEmpty()
	place(topOf(p[0]) + V(0, G, 0))
	E.auto.target = topOf(p[30])
	local seen, most, budget, step0 = {}, 0, AC.POWER.Normal[1], M.clockStep
	local real = AC.canvas
	AC.canvas = function(self)
		local d = real(self)
		return d and setmetatable({ line = function(_, id, pts, ...)
			if id == "autoDots" then
				local n = 0
				for i = 1, #pts, 3 do n = n + 1; seen[string.format("%.1f %.1f", pts[i].X, pts[i].Z)] = true end
				most = math.max(most, n)
			end
			return d:line(id, pts, ...)
		end }, { __index = function(_, k) local v = d[k]; return type(v) == "function" and function(_, ...) return v(d, ...) end or v end }) or nil
	end
	AC.POWER.Normal[1], M.clockStep = 1e-4, 1e-4
	E.auto:start()
	local n = 0
	while E.auto.planning and n < 5000 do M.step(1 / 60); n = n + 1 end
	AC.POWER.Normal[1], M.clockStep = budget, step0
	AC.canvas = real
	check(most > 0 and most <= AC.MAX_DOTS, "dots, at most " .. AC.MAX_DOTS .. " (" .. most .. ")")
	check(seen["0.0 0.0"] and seen["3.5 3.5"] and seen["-3.5 3.5"], "the middle and the corners of a platform")
	local far = false
	for k in pairs(seen) do if tonumber(k:match("^(%S+)")) > 330 then far = true end end
	check(far, "and the way ahead up to the target's platform")
	E.auto:stopRun("Stopped")
	toIdleEmpty()
	clear()
end

section("the Pathfinder tab: how many platforms are left")
do
	local p = {}
	for i = 0, 24 do p[i] = part("P" .. i, V(9, 1, 9), V(13 * i, Y, 0)) end
	local row
	local n = 0
	go(p[0], p[24], 400, function()
		n = n + 1
		if n == 200 then for _, r in ipairs(E.auto:debugRows()) do if r[1] == "Target" then row = r[2] end end end
	end)
	check(row and row:find("studs away") and row:find("about %d+ platforms"), "Target: " .. tostring(row))
	toIdleEmpty()
	clear()
end

finish()
