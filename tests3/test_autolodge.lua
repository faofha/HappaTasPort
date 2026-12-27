-- ================================================================================================
-- TASpectrum 3.5, Auto Complete: jumps over a lodge (world/auto/lodge): the slots between two walls, the end of one it gets
-- out at (LIVE: it hung facing the other end than the one picked, and never found a way on), and the two legs of such a
-- jump (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Floors, Lodge, Weave = __T3("world/auto/floors"), __T3("world/auto/lodge"), __T3("world/auto/weave")
local V = Vector3.new
local folder = Instance.new("Folder")
folder.Name = "AutoLodgeWorld"
folder.Parent = workspace
local Y = 300
local function part(size, pos)
	local p = Instance.new("Part")
	p.Anchored, p.Size, p.Position = true, size, pos
	p.Parent = folder
	return p
end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
local a = part(V(4, 1, 6), V(9, Y - 0.5, 0))
local b = part(V(6, 1, 6), V(-7, Y - 9.5, 0))
part(V(1, 30, 1), V(0, Y, 1.25)) part(V(1, 30, 1), V(0, Y, -1.25))
local fa, fb = Floors.of(a, 89), Floors.of(b, 89)
local world = E.trajectory:world()

section("the slot between the two walls")
local spots = Lodge.spots(Weave.map(fa, fb, body, world).solids)
eq(#spots, 1, "one")
local spot = spots[1]
near(spot.gap, 1.5, 1e-6, "1.5 studs wide") near(spot.c.X, 0, 1e-6, "its middle") near(spot.c.Z, 0, 1e-6, "between them") near(spot.half, 0.35, 1e-6, "0.35 of its length to hang at")

section("out of it forward: the end it faces")
do
	local east, west = { pos = V(0.35, Y, 0), dir = V(1, 0, 0), need = Y }, { pos = V(-0.35, Y, 0), dir = V(-1, 0, 0), need = Y - 3 }
	local goal = Lodge.goal(spot, Y - 3, Y + 4, 3, { west, east })
	local hang = V(0.2, Y + 2, 0)
	local lookE, lookW = Lodge.lean(east.dir, -1, Lodge.TILT), Lodge.lean(west.dir, -1, Lodge.TILT)
	check(Lodge.out(goal, hang, lookW) == west, "west")
	check(Lodge.out(goal, hang, lookE) == east, "east, though the other is lower")
	local e, short = Lodge.out(goal, V(0.35, Y - 1, 0), lookE)
	check(e == east, "east too when it hangs too low for it") near(short, 1, 1e-6, "by a stud")
	eq((Lodge.out(goal, hang, V(0, 0, 1))), nil, "facing a wall: none")
	local step = { kind = "wrap", from = fa, to = fb, p = fa.c, q = fb.c, time = 0, technique = true }
	local on = Lodge.next(step, goal, hang, lookE, -1, body, world, nil, { time = 1, seed = 3 })
	check(on and on[1].slide == east, "it slides to that end first")
	on = Lodge.next(step, goal, hang, lookW, -1, body, world, nil, { time = 1, seed = 3 })
	check(on and on[1].slide == west, "facing west to the west one")
end

section("a jump too long for one flight: into the slot, and out of it onto the platform")
do
	local step = { kind = "wrap", from = fa, to = fb, p = Floors.nearest(fa, fb.c, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	os.clock = M.realClock
	local lines, strict, into = Weave.lines, 0, 0
	Weave.lines = function(map, bo, field, slice, time, from, loose)
		if map.b.slot then into = into + 1 if not loose then strict = strict + 1 end end
		return lines(map, bo, field, slice, time, from, loose)
	end
	local list, sims, slot = Lodge.chain(step, body, world, nil, { time = 5, seed = 11 })
	Weave.lines = lines
	check(into >= 2, "lines into the slot looked for") eq(strict, 0, "loose ones each time: a wall may put the body out there")
	check(slot, "over the slot")
	local r = list and list[1]
	check(r ~= nil, "found (" .. tostring(sims) .. " sims)")
	if r then
		check(r.goal.ends[1].need <= r.goal.ends[#r.goal.ends].need, "the end it gets out at from lowest first")
		check(r.hangAt.look:Dot(r.goal.ends[1].dir) > 0.9, "it hangs facing that one")
		check(r.legs[1] and not r.legs[1].guess, "with the way out worked out")
		local on = Lodge.next(step, r.goal, r.hangAt.pos, r.hangAt.look, r.sideOf, body, world, nil, { time = 3, seed = 3 })
		check(on ~= nil, "found again from where it hangs")
	end
end

section("a leg into a slot is only as good as the small errors it hangs in spite of (LIVE: legs none of them landed with hung too low, 17 times of 17)")
do
	local Tight = __T3("world/auto/tight")
	local step = { kind = "wrap", from = fa, to = fb, p = Floors.nearest(fa, fb.c, 0), q = Floors.nearest(fb, fa.c, 0), time = 0, technique = true }
	-- the errors it is tried with: none makes the body wider than a real one could be in a slot as wide as itself
	local widest, runs = 0, 0
	local goal = Lodge.goal(spot, Y - 3, Y + 4, 3)
	goal.miss = function(_, _, _, bo) widest, runs = math.max(widest, (bo.box or V(2, 2, 1)).X), runs + 1 return 0 end
	local r = Lodge.recipe({ points = { fa.c, V(1, Y, 0) }, late = 0.1, turn = 0.5 }, 1, step, goal, body)
	near(Tight.steady(step, goal, r, body, world, nil, 0), 1, 1e-6, "all land")
	eq(runs, #Tight.WOUND_RIGID, "each of them tried") check(widest <= 2.05, "the widest " .. widest)
	-- (LIVE: one that landed with every frame as long as the others hit a wall's corner 21 times of 21; frames were 1 or 2 steps in turn)
	for _, per in ipairs({ 1, 4 }) do
		local kinds, base = {}, table.clone(body)
		base.frameSteps, base.stepsPerFrame = { per }, per
		goal.miss = function(_, _, _, bo)
			local f = bo.frameSteps or { bo.stepsPerFrame or 1 }
			local lo, hi, sum = math.huge, 0, 0
			for _, n in ipairs(f) do lo, hi, sum = math.min(lo, n), math.max(hi, n), sum + n end
			if hi > lo then
				kinds[table.concat(f, ",")] = true
				check(#f >= 15 and lo >= 1 and math.abs(sum / #f - per) < 0.5, string.format("%d a frame: %d to %d, %.2f", per, lo, hi, sum / #f))
			end
			return 0
		end
		Tight.steady(step, goal, r, base, world, nil, 0)
		local n = 0
		for _ in pairs(kinds) do n = n + 1 end
		eq(n, 3, per .. " steps a frame: tried with uneven frames, three ways")
	end
	-- looked for once more, the better one used, and none that no error lands with
	local AutoComplete = __T3("world/autocomplete")
	eq(AutoComplete.hangLooks({ goal = goal }), 2, "two looks for a way out of a lodge") eq(AutoComplete.hangLooks({ goal = {} }), AutoComplete.HANG_LOOKS, "a truss as before")
	local search, on = Tight.search, Lodge.on
	local lines, seen = Weave.lines, {} -- (the same lines each time: they are looked for once)
	local function chain(...)
		local gives, k, w = { ... }, 0, 0
		Weave.lines = function(...)
			w = w + 1
			if seen[w] == nil then seen[w] = lines(...) or false end
			return seen[w] or nil
		end
		Tight.search = function(s)
			k = k + 1
			if not gives[k] then return nil, 1 end
			return { { steady = gives[k], goal = s.goals[1], sideOf = 1, script = { { t = 0 } }, hangAt = { pos = s.goals[1].ends[1].pos + V(0, 3, 0), look = s.goals[1].ends[1].dir } } }, 1
		end
		Lodge.on = function() return { { steady = 1 } }, 0 end
		local list = Lodge.chain(step, body, world, nil, { time = 1 })
		Tight.search, Lodge.on, Weave.lines = search, on, lines
		return list and list[1].steady, k
	end
	local got, k = chain(0.6, 0.9) eq(got, 0.6, "a good one") eq(k, 1, "is taken as it is")
	got, k = chain(0.1, 0.5) eq(got, 0.5, "a poor one: the second look's better one") eq(k, 2, "two looks")
	eq((chain(0.1, 0.05)), 0.1, "or the first, when that was better")
	eq((chain(0.1, false)), 0.1, "or there is no other")
	eq((chain(0, false)), nil, "one that no error lands with: none")
	eq((chain(0, 0)), nil, "nor two of them")
	-- (LIVE: hung with D held it never got out, with A always: ten tries, 230 s)
	local asked, outs = {}, {}
	Tight.search = function(s, _, _, _, o)
		asked[#asked + 1] = o.sides or false
		local out = {}
		for _, side in ipairs(o.sides or { 1, 1 }) do
			out[#out + 1] = { steady = 0.8, goal = s.goals[1], sideOf = side, script = { { t = 0 } }, hangAt = { pos = s.goals[1].ends[1].pos + V(0, 3, 0), look = s.goals[1].ends[1].dir } }
		end
		return out, 1
	end
	Lodge.on = function(_, mid) outs[#outs + 1] = mid.side if mid.side == 1 then return nil, 0 end return { { steady = 1, name = "out" } }, 0 end
	local list = Lodge.chain(step, body, world, nil, { time = 1 })
	eq(#outs, 2, "one look for the way out with each key") eq(outs[1], 1, "the first leg's") eq(outs[2], -1, "then the other's")
	eq(#asked, 2, "a leg into it looked for once more") check(asked[2] and #asked[2] == 1 and asked[2][1] == -1, "with the other key only")
	eq(list and list[1].sideOf, -1, "that one is used")
	eq(list and list[1].legs and list[1].legs[1].name, "out", "with its way out")
	-- (one that has both: straight on to the other, and only those it gets out with)
	asked, outs = {}, {}
	local both, shaky = Tight.search, nil
	Tight.search = function(s, bd, w, sl, o)
		if o.sides then return both(s, bd, w, sl, o) end
		local l, n = both(s, bd, w, sl, { sides = { 1, -1, 1, -1 }, time = o.time })
		l[2].steady, l[4].steady = shaky or 0.7, shaky or 0.7
		return l, n
	end
	list = Lodge.chain(step, body, world, nil, { time = 1 })
	eq(#asked, 1, "no other search") eq(list and #list, 2, "only the ones with that key") eq(list and list[2] and list[2].sideOf, -1, "both")
	-- (a shaky one of those: looked for by itself too, and the steadier taken)
	asked, outs, shaky = {}, {}, 0.2
	list = Lodge.chain(step, body, world, nil, { time = 1 })
	eq(#asked, 2, "looked for by itself") eq(list and list[1].steady, 0.8, "the steadier one")
	Tight.search, Lodge.on = search, on
	-- (hanging there again and again without a way out: the whole move worked out again, not all of its tries)
	for _, lodge in ipairs({ true, false }) do
		local st, spent = {}, {}
		for i = 1, 3 do
			local s = setmetatable({ co = coroutine.create(function() return nil end), slice = { spent = 0 }, running = true, fixing = { hold = { step = st, goal = { lodge = lodge }, looks = 9 } },
				power = function() return 1 end, stop = function() end, recover = function() end }, { __index = AutoComplete })
			AutoComplete.fixStep(s, 1 / 60)
			spent[i] = s.sampledStep == st and s.sampledTries == AutoComplete.SAMPLE_TRIES
			check(s.hold == nil, "let go")
		end
		eq(spent[2], false, "twice: the next try") eq(spent[3], lodge, lodge and "three times: enough" or "off a truss: as before")
	end
end

section("the lines into a slot: a wall puts the body out there, and the ones with the most room are enough")
do
	local lo, hi
	local made, search = Lodge.goal, __T3("world/auto/tight").search
	Lodge.goal = function(sp, l, h, ...) lo, hi = lo or l, hi or h return made(sp, l, h, ...) end
	__T3("world/auto/tight").search = function() return nil, 0 end
	Lodge.chain({ kind = "wrap", from = fa, to = fb, p = fa.c, q = fb.c, time = 0, technique = true }, body, world, nil, { time = 1 })
	Lodge.goal, __T3("world/auto/tight").search = made, search
	local goal = Lodge.goal(spot, lo, hi, 3)
	local map, field = Weave.map(fa, goal.floor, body, world)
	os.clock = M.realClock
	local asked = 0
	local function count(...) asked = asked + 1 return field(...) end
	local lines = Weave.lines(map, body, count, nil, 20, nil, true)
	local all, clears = asked, Weave.CLEAR
	Weave.CLEAR, asked = { clears[1] }, 0
	Weave.lines(map, body, count, nil, 20, nil, true)
	Weave.CLEAR = clears
	eq(all, asked, "once some get in, narrower ones are not looked for")
	check(lines and #lines > 0, "there are some")
	if lines then
		local clear = lines[1].clear
		for _, l in ipairs(lines) do eq(l.clear, clear, "all as wide") eq(l.at, nil, "steered by their points") end
		check(#lines <= Weave.MOST, "no more than asked for")
	end
end
finish()
