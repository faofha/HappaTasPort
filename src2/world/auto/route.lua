-- ================================================================================================
--  AUTO COMPLETE: ROUTE  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): the
--  cheapest chain of moves (world/auto/moves) from the character's floor to the target's, searched A*-style over the
--  map's floors (world/auto/floors). Each reached floor keeps where the character arrives on it; a move's cost is the
--  walk to its takeoff + its own time + a small penalty (jumps 0.25 s, falls 0.1 s: walking is preferred, the
--  easiest route, but a long way round still loses to a jump). Jumps and falls are checked in the trajectory sim once
--  per pair of floors, and only when the search wants that move (lazy: until then a jump counts as its straight line
--  at walking speed; live, every jump of a 900-block grid was simulated first and planning took 34 s). With no way
--  to the target the route goes to the explored floor that gets closest.
--  search.result = { reached, steps, closest }; each step also has .at (where the character is before it) and, for
--  jumps / falls, .points (the sim's path). The last step is always a walk to the spot (or the closest point).
-- ================================================================================================
local Floors = import("world/auto/floors")
local Moves = import("world/auto/moves")
local Recipes = import("world/auto/recipes")
local Danger = import("world/auto/danger")

local Route = {}
Route.__index = Route
Route.PENALTY = { walk = 0, jump = 0.25, fall = 0.1, climb = 0.3, wrap = 3, hop = 3 } -- (wrap: any technique, 3.23: only when nothing plain works)
-- (after PATIENCE sims the search leans towards the target: the straight line's time counts GREED times. Until then
-- it finds the cheapest route, but on a big map that opens every floor as close as the target first: live, 554 of
-- 900 small blocks and 1920 sims of ~5 ms each, 20 s of planning)
Route.PATIENCE = 200
Route.GREED = 2
Route.SQUEEZES = 3 -- (3.41: squeezes tried at most a plan, after a search that didn't get there: see Route:squeeze)
Route.TIME_LIMIT = 2 -- (3.31: seconds of planning (slice time, not frames); past it the search stops and the route goes to the
-- explored floor closest to the target, marked timedOut: the follower takes it as a part of the way, like Baritone's
-- best-so-far path after its 2000 ms timeout)

local function flatDist(a, b) return Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude end

-- a binary heap of { node, key }
local function push(h, node, key)
	h[#h + 1] = { node, key }
	local i = #h
	while i > 1 do
		local p = math.floor(i / 2)
		if h[p][2] <= h[i][2] then break end
		h[p], h[i] = h[i], h[p]
		i = p
	end
end
local function pop(h)
	local top = h[1]
	local last = table.remove(h)
	if #h > 0 then
		h[1] = last
		local i = 1
		while true do
			local l, r, m = 2 * i, 2 * i + 1, i
			if l <= #h and h[l][2] < h[m][2] then m = l end
			if r <= #h and h[r][2] < h[m][2] then m = r end
			if m == i then break end
			h[m], h[i] = h[i], h[m]
			i = m
		end
	end
	return top[1]
end

-- can the body walk straight from `from` to `to` (floor points)? Its torso box, a little narrower and lifted half a
-- stud so a step up isn't a wall, cast along the walk at root height (3.23: a walk between touching floors went
-- through a block standing on their join). short: studs before `to` the check stops (the walk to a jump's takeoff:
-- the pose at the takeoff is the sim's, and the box carried up to it reached past it and clipped a wall beside it).
-- skip: studs after `from` it starts (the walk on from a landing: the pose there is the sim's too; live 3.25, the
-- box turned towards the next spot clipped the wall the jump had just passed)
function Route.clearWalk(world, body, from, to, short, skip)
	local box = body.box or Vector3.new(2, 2, 1)
	local len = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	if (short or 0) + (skip or 0) > 0 then
		if len <= (short or 0) + (skip or 0) then return true end
		local a, b = from, to
		if skip then from = a + (b - a) * (skip / len) end
		if short then to = a + (b - a) * ((len - short) / len) end
	end
	local d = to - from
	local fd = Vector3.new(d.X, 0, d.Z)
	if fd.Magnitude < 1e-3 or not world or not world.cast then return true end
	local lift = Vector3.new(0, (body.ground or 3) + 0.25, 0)
	local size = Vector3.new(math.max(0.1, box.X - 0.2), math.max(0.1, box.Y - 0.5), math.max(0.1, box.Z - 0.2))
	local cf = CFrame.lookAt(from + lift, from + lift + fd)
	-- (a cast doesn't see what it starts in: the body standing inside something is no walk either)
	if world.overlap and world.overlap(cf, size) then return false end
	return world.cast(cf, size, d) == nil
end

function Route.new(map, startFloor, startPos, goalFloor, goalPos, body, world, opts)
	return setmetatable({ map = map, start = startFloor, startPos = startPos, goal = goalFloor, goalPos = goalPos,
		body = body, world = world, result = nil, pairs = {}, opts = opts or {} }, Route)
end

-- the move from a to b, worked out (and sim-checked) once per pair; false when there is none
function Route:edge(a, b)
	local row = self.pairs[a]
	if not row then row = {}; self.pairs[a] = row end
	local e = row[b]
	if e ~= nil then return e end
	-- (from where the character arrived on a, toward the spot when b is the target's floor, 3.27)
	local step = Moves.link(a, b, self.at and self.at[a] or a.c, self.body, b == self.goal and self.goalPos or nil)
	-- (a walk with a wall in the way is tried as a jump: its variations and the ways round the wall)
	if step and step.kind == "walk" and not Route.clearWalk(self.world, self.body, step.p, step.q) then step.kind = "jump" end
	-- (3.33: a walk through a part that kills, or the map avoids)
	local hz, g = self.map.hazards, self.body.ground or 3
	if step and step.kind == "walk" and Danger.hits(hz, Danger.walkPoints(step.p, step.q, g), g) then step = nil end
	if step and step.kind ~= "walk" then
		step.noLock = self.opts and self.opts.noLock or nil -- (planning for a game without shift lock)
		-- (3.41: a squeeze costs thousands of sims: not during the search; a move that would need one is noted)
		step.squeeze = self.squeezeNow or nil
		local pts = Moves.check(step, self.body, self.world, self.slice)
		self.sims = (self.sims or 0) + (step.sims or 0)
		if pts and Danger.hits(hz, pts, g) then pts = nil end -- (3.33: a jump / fall through one)
		if pts then
			step.points = pts
			local last = pts[#pts]
			step.land = Vector3.new(last.X, Floors.heightAt(b, last.X, last.Z), last.Z)
			if step.technique and step.kind ~= "hop" then step.kind = "wrap" end
		else
			self:noteFail(a, b, step.kind, step.miss or "short", step.missPart)
			if step.squeezable then
				self.squeezables = self.squeezables or {}
				self.squeezables[#self.squeezables + 1] = { a = a, b = b }
			end
			step = nil
		end
	elseif step then
		step.land = step.q
	end
	row[b] = step or false
	return row[b]
end

-- (3.41) after a search that didn't get there: the noted move that would get closest (its floor nearer the spot than
-- the route got, by more than a stud) is worked out again with a squeeze (world/auto/squeeze); true when it made it
-- (the search is then run again: it keeps the moves it worked out). false when there was nothing (left) to try
function Route:squeeze(slice)
	local r = self.result
	local list = self.squeezables or {}
	self.squeezed = self.squeezed or {}
	local best, bestD
	for _, c in ipairs(list) do
		local key = c.a
		local done = self.squeezed[key] and self.squeezed[key][c.b]
		if not done then
			local d = (Floors.nearest(c.b, self.goalPos, 0) - self.goalPos).Magnitude
			if (not r or d < (r.closest or math.huge) - 1) and (not bestD or d < bestD) then best, bestD = c, d end
		end
	end
	if not best then return false end
	self.squeezed[best.a] = self.squeezed[best.a] or {}
	self.squeezed[best.a][best.b] = true
	local row = self.pairs[best.a]
	if row then row[best.b] = nil end
	self.squeezeNow = true
	local step = self:edge(best.a, best.b)
	self.squeezeNow = false
	return step and true or false, best
end

-- runs the search to the end (inside a coroutine, it gives the frame back through slice like Sim.run)
function Route:run(slice)
	self.slice = slice
	if self.map.findLadders then self.map:findLadders() end -- (3.27: ladders of plain parts, b.ladders)
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	local goal, goalPos = self.goal, self.goalPos
	-- (heap items: { floor, cost, at, from, nil, nil, pos } checked, or { floor, cost, nil, nil, a, nil, pos } a jump /
	-- fall not yet run in the sim, its cost a guess; pos = where the straight line to the target starts)
	local greed = 1
	self.sims = 0 -- (sims run by the search's moves: after PATIENCE of them it leans towards the target)
	local cost, at, from, closed = { [self.start] = 0 }, {}, {}, {}
	self.at = at
	local order = {}
	self.order = order -- (3.31: the floors finished so far, in order: the planning dots)
	local timedOut = false
	local heap = {}
	local maxGap = Moves.reach(self.body, -50) + 1 + Moves.HOP_CHAIN * Moves.HOP_ALONG -- (3.35: sideways wallhops reach further)
	local function moveCost(a, step, time) return cost[a] + flatDist(at[a], step.p) / ws + time + (Route.PENALTY[step.kind] or 0) end
	-- (the walk from where the character arrived on a to the move's takeoff must be clear too)
	local box = self.body.box or Vector3.new(2, 2, 1)
	local short = math.max(box.X, box.Z) / 2
	local width = math.max(box.X, box.Z)
	-- (from a landing the first body width is the sim's: see Route.clearWalk's skip)
	local hz, g = self.map.hazards, self.body.ground or 3
	local function reachable(a, step)
		if #hz > 0 and Danger.hits(hz, Danger.walkPoints(at[a], step.p, g), g) then return false end
		return Route.clearWalk(self.world, self.body, at[a], step.p, short, a ~= self.start and width or nil)
	end
	local function offer(b, c, land, fromA, step)
		if c < (cost[b] or math.huge) then
			cost[b] = c
			push(heap, { b, c, land, { fromA, step }, nil, nil, land }, c + greed * flatDist(land, goalPos) / ws)
		end
	end
	push(heap, { self.start, 0, self.startPos, nil, nil, nil, self.startPos }, flatDist(self.startPos, goalPos) / ws)
	local reached = false
	while #heap > 0 do
		if slice and (slice.spent or 0) > Route.TIME_LIMIT then timedOut = true break end
		local item = pop(heap)
		local b = item[1]
		if closed[b] then
			-- (already reached more cheaply)
		elseif b == goal and not item[5] and b ~= self.start and not Route.clearWalk(self.world, self.body, item[3], goalPos, nil, width) then
			-- (an arrival on the goal floor with something in the way of the spot: another arrival may get there)
			cost[b] = nil
		elseif item[5] then
			-- (a jump / fall the search wants: run it in the sim now)
			local a = item[5]
			local step = self:edge(a, b)
			if greed == 1 and self.sims > Route.PATIENCE then
				-- (lean towards the target from now on: every waiting item gets its new key)
				greed = Route.GREED
				local old = heap
				heap = {}
				for _, e in ipairs(old) do local it = e[1]; push(heap, it, it[2] + greed * flatDist(it[7], goalPos) / ws) end
			end
			if step and reachable(a, step) then offer(b, moveCost(a, step, step.time), step.land, a, step) end
		else
			closed[b] = true
			at[b], from[b] = item[3], item[4]
			order[#order + 1] = b
			if b == goal then reached = true break end
			local a = b
			for _, n in ipairs(self.map:near(a, maxGap)) do
				if n ~= a and not closed[n] and Floors.gap(a, n) <= maxGap then
					local row = self.pairs[a]
					local known = row and row[n]
					if known ~= nil then
						if known and reachable(a, known) then offer(n, moveCost(a, known, known.time), known.land, a, known) end
					else
						local link = Moves.link(a, n, at[a], self.body, n == goal and goalPos or nil)
						if not link then
							if not row then row = {}; self.pairs[a] = row end
							row[n] = false
							self:noteFail(a, n, nil, "nomove")
						elseif link.kind == "walk" then
							local step = self:edge(a, n)
							if step and reachable(a, step) then offer(n, moveCost(a, step, step.time), step.land, a, step) end
						else
							local guess = moveCost(a, link, flatDist(link.p, link.q) / ws)
							if guess < (cost[n] or math.huge) and reachable(a, link) then
								push(heap, { n, guess, nil, nil, a, nil, link.q }, guess + greed * flatDist(link.q, goalPos) / ws)
							end
						end
					end
				end
				if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
			end
		end
	end
	-- (no way: the explored floor whose nearest point is closest to the spot)
	local last, endPos = goal, goalPos
	if not reached then
		local best = math.huge
		for _, f in ipairs(order) do
			local n = Floors.nearest(f, goalPos, Moves.EDGE)
			if not Route.clearWalk(self.world, self.body, at[f], n) then n = at[f] end
			local d = (n - goalPos).Magnitude
			if d < best then best, last, endPos = d, f, n end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
		end
	end
	local steps = {}
	local node = last
	while from[node] and from[node][1] do
		local a, step = from[node][1], from[node][2]
		local s = table.clone(step)
		s.at = at[a]
		table.insert(steps, 1, s)
		node = a
	end
	steps[#steps + 1] = { kind = "walk", from = last, to = last, at = at[last], p = at[last], q = endPos,
		time = flatDist(at[last], endPos) / ws, land = endPos }
	Recipes.flow(steps, self.body, self.world, slice) -- (3.44: the camera turns to the next move before each landing)
	Recipes.tighten(steps, self.body, self.world, slice) -- (which jumps the follower lines up for)
	self.result = { reached = reached, steps = steps, closest = reached and 0 or (endPos - goalPos).Magnitude,
		timedOut = timedOut or nil }
	if not reached then self.result.why = self:whyNot(self.result.closest) end
	return true
end

-- (3.44) every move the search tried and couldn't make: a, b, its kind, how it missed ("short", "over", "wall",
-- "ceiling", or "nomove": too high or too far for any move) and the part it hit
function Route:noteFail(a, b, kind, miss, part)
	self.fails = self.fails or {}
	if #self.fails >= Route.FAILS_KEPT then return end
	self.fails[#self.fails + 1] = { a = a, b = b, kind = kind, miss = miss, part = part }
end
Route.FAILS_KEPT = 400

-- the failed move whose floor would have got closest to the spot (closer than the route got): why there's no way
function Route:whyNot(closest)
	-- (3.45: of the tries onto that floor, the one from the nearest floor: the closest it came)
	local best, bestD, bestGap = nil, (closest or math.huge) - 0.5, math.huge
	for _, f in ipairs(self.fails or {}) do
		if f.b ~= self.start then
			local d = (Floors.nearest(f.b, self.goalPos, 0) - self.goalPos).Magnitude
			if d < bestD - 1e-3 then
				best, bestD, bestGap = f, d, Floors.gap(f.a, f.b)
			elseif d <= bestD + 1e-3 then
				local g = Floors.gap(f.a, f.b)
				if g < bestGap then best, bestGap = f, g end
			end
		end
	end
	if not best then return nil end
	local a, b = best.a, best.b
	local p = Floors.nearest(a, b.c, 0)
	local q = Floors.nearest(b, p, 0)
	best.rise, best.gap = q.Y - p.Y, Floors.gap(a, b)
	return best
end

-- the reason in a few words: 'a jump onto "First" fell short', '"First" is 7.5 studs up and 3.0 away: too high'
function Route.whyText(w)
	if not w then return nil end
	local name = (w.b and w.b.part and w.b.part.Name) or "the next part"
	if w.miss == "nomove" then
		return string.format('"%s" is %.1f studs up and %.1f away: no move reaches it', name, w.rise or 0, math.max(w.gap or 0, 0))
	end
	local what = ({ short = "fell short", over = "flew over it", wall = "hit a wall", ceiling = "hit its head" })[w.miss] or w.miss
	local hit = (w.part and (w.miss == "wall" or w.miss == "ceiling")) and (' on "' .. tostring(w.part.Name) .. '"') or ""
	return string.format('a %s onto "%s" %s%s', tostring(w.kind or "jump"), name, what, hit)
end

-- (3.36) the lines to draw, one per move type: { walk = ..., jump = ..., fall = ..., climb = ..., hop = ..., wrap = ... }.
-- The run-up to each takeoff and every walk on the walk line (straight, at root height), each other move's sim points
-- on its own kind's line; false between legs
function Route.lines(steps, body)
	local up = Vector3.new(0, body.ground or 3, 0)
	local out = { walk = {} }
	local walks = out.walk
	local inWalk = false
	local function walkTo(a, b)
		if not inWalk then walks[#walks + 1] = a + up; inWalk = true end
		walks[#walks + 1] = b + up
	end
	for _, s in ipairs(steps) do
		-- (a step can come without `at` (a shift-lock wrap's line-up): its line starts at the takeoff)
		walkTo(s.at or s.p, s.p)
		if s.kind == "walk" then
			walkTo(s.p, s.q)
		else
			walks[#walks + 1] = false
			inWalk = false
			local line = out[s.kind]
			if not line then line = {}; out[s.kind] = line end
			for _, pt in ipairs(s.points or {}) do line[#line + 1] = pt end
			line[#line + 1] = false
			walks[#walks + 1] = (s.land or s.q) + up -- (a step made outside the search may have no land: its q)
			inWalk = true
		end
	end
	return out
end

-- the line to draw: walks (straight, at root height) and jumps / falls (their sim points), false between legs
function Route.points(steps, body)
	local up = Vector3.new(0, body.ground or 3, 0)
	local walks, jumps = {}, {}
	local inWalk = false
	local function walkTo(a, b)
		if not inWalk then walks[#walks + 1] = a + up; inWalk = true end
		walks[#walks + 1] = b + up
	end
	for _, s in ipairs(steps) do
		walkTo(s.at, s.p)
		if s.kind == "walk" then
			walkTo(s.p, s.q)
		else
			walks[#walks + 1] = false
			inWalk = false
			for _, pt in ipairs(s.points) do jumps[#jumps + 1] = pt end
			jumps[#jumps + 1] = false
			walks[#walks + 1] = s.land + up
			inWalk = true
		end
	end
	return walks, jumps
end

return Route
