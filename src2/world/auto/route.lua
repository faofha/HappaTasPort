-- ================================================================================================
--  AUTO COMPLETE: ROUTE  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): the
--  cheapest chain of moves (world/auto/moves) from the character's floor to the target's, searched A*-style over the
--  map's floors (world/auto/floors). Each reached floor keeps where the character arrives on it; a move's cost is the
--  walk to its takeoff + its own time + a small penalty (jumps 0.25 s, falls 0.1 s: walking is preferred, the
--  easiest route, but a long way round still loses to a jump). Jumps and falls are checked in the trajectory sim once
--  per pair of floors. With no way to the target the route goes to the explored floor that gets closest.
--  search.result = { reached, steps, closest }; each step also has .at (where the character is before it) and, for
--  jumps / falls, .points (the sim's path). The last step is always a walk to the spot (or the closest point).
-- ================================================================================================
local Floors = import("world/auto/floors")
local Moves = import("world/auto/moves")

local Route = {}
Route.__index = Route
Route.PENALTY = { walk = 0, jump = 0.25, fall = 0.1 }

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

function Route.new(map, startFloor, startPos, goalFloor, goalPos, body, world)
	return setmetatable({ map = map, start = startFloor, startPos = startPos, goal = goalFloor, goalPos = goalPos,
		body = body, world = world, result = nil, pairs = {} }, Route)
end

-- the move from a to b, worked out (and sim-checked) once per pair; false when there is none
function Route:edge(a, b)
	local row = self.pairs[a]
	if not row then row = {}; self.pairs[a] = row end
	local e = row[b]
	if e ~= nil then return e end
	local step = Moves.link(a, b, a.c, self.body)
	if step and step.kind ~= "walk" then
		local pts = Moves.check(step, self.body, self.world, self.slice)
		if pts then
			step.points = pts
			local last = pts[#pts]
			step.land = Vector3.new(last.X, Floors.heightAt(b, last.X, last.Z), last.Z)
		else
			step = nil
		end
	elseif step then
		step.land = step.q
	end
	row[b] = step or false
	return row[b]
end

-- runs the search to the end (inside a coroutine, it gives the frame back through slice like Sim.run)
function Route:run(slice)
	self.slice = slice
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	local goal, goalPos = self.goal, self.goalPos
	local cost, at, from, closed = { [self.start] = 0 }, { [self.start] = self.startPos }, {}, {}
	local order = {}
	local heap = {}
	local maxGap = Moves.reach(self.body, -50) + 1
	push(heap, self.start, flatDist(self.startPos, goalPos) / ws)
	local reached = false
	while #heap > 0 do
		local a = pop(heap)
		if not closed[a] then
			closed[a] = true
			order[#order + 1] = a
			if a == goal then reached = true break end
			for _, b in ipairs(self.map:near(a, maxGap)) do
				if b ~= a and not closed[b] and Floors.gap(a, b) <= maxGap then
					local step = self:edge(a, b)
					if step then
						local c = cost[a] + flatDist(at[a], step.p) / ws + step.time + (Route.PENALTY[step.kind] or 0)
						if c < (cost[b] or math.huge) then
							cost[b], at[b], from[b] = c, step.land, { a, step }
							push(heap, b, c + flatDist(step.land, goalPos) / ws)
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
			local d = (n - goalPos).Magnitude
			if d < best then best, last, endPos = d, f, n end
			if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
		end
	end
	local steps = {}
	local node = last
	while from[node] do
		local a, step = from[node][1], from[node][2]
		local s = table.clone(step)
		s.at = at[a]
		table.insert(steps, 1, s)
		node = a
	end
	steps[#steps + 1] = { kind = "walk", from = last, to = last, at = at[last], p = at[last], q = endPos,
		time = flatDist(at[last], endPos) / ws, land = endPos }
	self.result = { reached = reached, steps = steps, closest = reached and 0 or (endPos - goalPos).Magnitude }
	return true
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
