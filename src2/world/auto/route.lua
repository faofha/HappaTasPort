-- ================================================================================================
--  AUTO COMPLETE: ROUTE  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md): the
--  cheapest chain of moves (world/auto/moves) from the character's floor to the target's, searched A*-style over the
--  map's floors (world/auto/floors). Each reached floor keeps where the character arrives on it; a move's cost is the
--  walk to its takeoff + its own time + a small penalty (jumps 0.25 s, falls 0.1 s: walking is preferred, the
--  easiest route, but a long way round still loses to a jump). Jumps and falls are checked in the trajectory sim once
--  per pair of floors, and only when the search wants that move (lazy: until then a jump counts as its straight line
--  at walking speed; live, every jump of a 900-block grid was simulated first and planning took 34 s). With no way
--  to the target the route goes to the explored floor that gets closest.
--  (3.5) With the way ahead (search.way: world/auto/waymap) the time left on it stands in for that straight line, and the
--  route goes to the explored floor with the least of it left. opts.leg: seconds of it one route covers at most, the goal's
--  floor is then only its last one. opts.patience: without it, the search gives up after PATIENCE sims (for it to be made).
--  opts.more: every limit on the time and the sims times this (Search Power).
--  search.result = { reached, steps, closest }; each step also has .at (where the character is before it) and, for
--  jumps / falls, .points (the sim's path). The last step is always a walk to the spot (or the closest point).
-- ================================================================================================
local Floors = import("world/auto/floors")
local Moves = import("world/auto/moves")
local Sampler = import("world/auto/sampler")
local Tight = import("world/auto/tight")
local Bounce = import("world/auto/bounce")
local Lodge = import("world/auto/lodge")
local Recipes = import("world/auto/recipes")
local Style = import("world/auto/style")
local Danger = import("world/auto/danger")

local Route = {}
Route.__index = Route
Route.PENALTY = { walk = 0, jump = 0.25, fall = 0.1, climb = 0.3, wrap = 3, hop = 3 } -- (wrap: any technique, 3.23: only when nothing plain works)
Route.HARM_END = 0.1 -- (3.5: seconds a point of health a touch costs counts for a part of the way that would end there)
Route.HARM, Route.CROSS = 1.2, 5 -- (3.5: seconds a point of health lost counts as: it takes the game one to heal; the health a walk
-- across a damage brick in the floor costs, about)
Route.TOUCHES = 2 -- (3.5: times a landing on a damage brick costs it, about: once, and again when the next jump is lined up on it)
Route.HARM_STEP, Route.HOP, Route.HOP_LEFT = 3.3, 8.6, 5 -- (3.5: walking on a damage brick costs it again every so many studs (live: 29 health over 19
-- studs of a kill brick); a jump along it takes HOP studs at most and costs it once, with HOP_LEFT to go at least)
Route.SAME_SPOT = 0.5 -- (3.5: studs between two takeoffs that count as the same: what one missed the other does too)
Route.SPARE_LEAST = 10 -- (3.5: health a way past them has to save to be looked for: a hit an arm may take is no reason to)
Route.SPARE_TIME, Route.SPARE_STEADY = 8, 0.5 -- (3.5: seconds of planning for jumps past the damage bricks of a way found (Route:spare), and
-- how steady one has to be: each miss in the game costs health too)
Route.FIRM, Route.FIRM_TIME = 0.8, 4 -- (3.5: a jump of the way found that lands in a smaller share of its nudged runs (Sampler.steady) gets a
-- surer way, and seconds of planning for those: Route:firm)
Route.LONG = 2 -- (3.5: a long jump (walk off, Space in coyote time: Moves.longReach) on top: plain jumps first)
-- (a straight line says little about the way: on a big map every floor as close as the target is opened first. Live, 554 of
-- 900 small blocks and 1920 sims of ~5 ms each, 20 s of planning. 3.5: after so many sims the way ahead is made instead)
Route.PATIENCE = 60
Route.SQUEEZE_TIME = 8 -- (3.5: and seconds of planning: no new one after that)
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
-- narrow: a slim body (3.5: the few steps to a sampled jump's takeoff, often along a bar one stud wide with a pole
-- beside it: the shoulders slide past what the straight 2-stud box calls a wall)
-- look: the way the body faces all the while (3.5: in shift lock, looking at the jump); left out: the way it walks
function Route.clearWalk(world, body, from, to, short, skip, narrow, look)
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
	local size = Vector3.new(narrow and 0.6 or math.max(0.1, box.X - 0.2), math.max(0.1, box.Y - 0.5), narrow and 0.6 or math.max(0.1, box.Z - 0.2))
	local cf = CFrame.lookAt(from + lift, from + lift + (look or fd))
	-- (a cast doesn't see what it starts in: the body standing inside something is no walk either)
	if world.overlap and world.overlap(cf, size) then return false end
	if world.cast(cf, size, d) ~= nil then return false end
	-- (3.5: the head too, to a little under its top: a thin beam 4.65 over a shelf stopped it live, the torso went under)
	local g = body.ground or 3
	local lift2 = Vector3.new(0, g + ((body.top or 2) - 0.15) - Route.HEAD / 2, 0)
	local cf2, w2 = CFrame.lookAt(from + lift2, from + lift2 + fd), narrow and 0.6 or 1
	-- (against it already: a cast doesn't see what it starts in, so a thin one from its middle)
	if world.overlap and world.overlap(cf2, Vector3.new(w2, Route.HEAD, w2)) then w2 = 0.1 end
	return world.cast(cf2, Vector3.new(w2, Route.HEAD, w2), d) == nil
end
Route.HEAD = 0.8 -- (studs of the head the walk is checked with)

-- (3.5) a spot on floor a to walk to a takeoff by when something stands in the straight way there: false = the way is
-- free, nil = no such spot (one corner). The shortest, with room for the whole body where there is one (look: facing that way
-- all along: in shift lock it doesn't turn to the way it walks)
Route.LEAD_GRID = 12 -- (spots looked at along each side of the floor, at least a stud apart)
function Route.lead(world, body, a, from, to, look)
	-- (what a way costs besides its length: nil when not even a narrow body gets through)
	local function tight(p, q)
		if Route.clearWalk(world, body, p, q, nil, nil, nil, look) then return 0 end
		return Route.clearWalk(world, body, p, q, nil, nil, true) and Route.LEAD_TIGHT or nil
	end
	local straight = tight(from, to)
	if straight == 0 or (straight and not look) then return false end
	local best, bestL = nil, math.huge
	if straight then best, bestL = false, (to - from).Magnitude + straight end
	local hv = a.round or a.hv
	local hu = a.round or a.hu
	local nu, nv = math.clamp(math.ceil(hu * 2), 1, Route.LEAD_GRID), math.clamp(math.ceil(hv * 2), 1, Route.LEAD_GRID)
	local spots = {}
	for i = 0, nu do for j = 0, nv do spots[#spots + 1] = a.c + a.u * ((i / nu * 2 - 1) * hu) + a.v * ((j / nv * 2 - 1) * hv) end end
	-- (beside either end too: the mouth of a way as wide as the body is hardly ever on the grid)
	for _, e in ipairs({ from, to }) do
		for i = 0, nu do spots[#spots + 1] = e + a.u * ((i / nu * 2 - 1) * hu + (a.c - e):Dot(a.u)) end
		for j = 0, nv do spots[#spots + 1] = e + a.v * ((j / nv * 2 - 1) * hv + (a.c - e):Dot(a.v)) end
	end
	for _, p in ipairs(spots) do
		if Floors.inside(a, p, 0) then
			p = Vector3.new(p.X, Floors.heightAt(a, p.X, p.Z), p.Z)
			local len = (p - from).Magnitude + (to - p).Magnitude
			if len < bestL then
				local t1 = tight(from, p)
				local t2 = t1 and tight(p, to)
				if t2 and len + math.max(t1, t2) < bestL then best, bestL = p, len + math.max(t1, t2) end
			end
		end
	end
	return best
end
Route.LEAD_TIGHT = 3 -- (studs a way only a narrow body gets through without touching counts longer)

function Route.new(map, startFloor, startPos, goalFloor, goalPos, body, world, opts)
	if opts and opts.known then opts.known:use(body, opts.noLock, opts.more) end
	return setmetatable({ map = map, start = startFloor, startPos = startPos, goal = goalFloor, goalPos = goalPos,
		body = body, world = world, result = nil, pairs = {}, opts = opts or {}, more = opts and opts.more or 1 }, Route)
end

-- (3.5) the jumps from platform a that earlier plans worked out (opts.known: world/auto/known): among the search's moves
-- at once
function Route:recall(a)
	local known, done = self.opts.known, self.recalled or {}
	self.recalled = done
	if not known or done[a] then return end
	done[a] = true
	for _, k in ipairs(known:from(self.map, a)) do
		local b, e, row = k.b, k.e, self.pairs[a]
		-- (a sampled one was looked for because no recipe made the jump, or none as well: that one, but not one that kept
		-- missing in the game; with nothing else to go by, the recipe's first, as at the start)
		local level = self.opts.barred and self.opts.barred(a, b) or 0
		local slot = e.found and not (self.unbarred and e.step) and "found" or "step"
		if level == 1 then slot = "found" end
		local step = level < 2 and e[slot] or nil
		-- (nor one that brushes along a damage brick while there may be others)
		if step and slot == "step" and step.grazeOk and step.hurts and not self.harmOk then step = nil end
		if step and not (row and row[b]) and not Danger.hits(self.map.hazards, step.points, self.body.ground or 3) then
			step = table.clone(step)
			step.from, step.to, step.leadFrom, step.harms = a, b, nil, self:harmsNear(a, b)
			e[slot] = step
			if not row then row = {}; self.pairs[a] = row end
			row[b] = step
		end
	end
end

-- (3.5) the looks by sampling a pair had, in this plan and before it, and in this plan alone
function Route:looked(a, b)
	local e = self.opts.known and self.opts.known:entry(a, b)
	local now = self.sampled and self.sampled[a] and self.sampled[a][b] or 0
	return e and e.looks or now, now, e
end

-- the move from a to b, worked out (and sim-checked) once per pair; false when there is none
function Route:edge(a, b)
	local row = self.pairs[a]
	if not row then row = {}; self.pairs[a] = row end
	local e = row[b]
	if e ~= nil then return e end
	-- (from where the character arrived on a, toward the spot when b is the target's floor, 3.27)
	local step = Moves.link(a, b, self.at and self.at[a] or a.c, self.body, b == self.goal and self.goalPos or nil)
	if step then step.harms, step.grazeOk = self:harmsNear(a, b), self.harmOk end
	-- (a walk with a wall in the way is tried as a jump: its variations and the ways round the wall)
	if step and step.kind == "walk" and not Route.clearWalk(self.world, self.body, step.p, step.q) then step.kind = "jump" end
	-- (3.33: a walk through a part that kills, or the map avoids)
	local hz, g = self.map.hazards, self.body.ground or 3
	if step and step.kind == "walk" and Danger.hits(hz, Danger.walkPoints(step.p, step.q, g), g) then step = nil end
	-- (3.5: a jump that kept missing in the game isn't planned again: a sampled one, or another route)
	if step and step.kind ~= "walk" and self.opts.barred and self.opts.barred(a, b) >= (step.grab and 2 or 1) then -- (a jump into a ladder has no sampled one)
		self.barredRows = self.barredRows or {}
		self.barredRows[#self.barredRows + 1] = { a = a, b = b }
		row[b] = false
		return false
	end
	if step and step.kind ~= "walk" then
		step.noLock = self.opts and self.opts.noLock or nil -- (planning for a game without shift lock)
		-- (3.41: a squeeze costs thousands of sims: not during the search; a move that would need one is noted)
		step.squeeze = self.squeezeNow or nil
		-- (3.5: an earlier plan couldn't make it either, from the same takeoff)
		local known = self.opts.known
		local no = known and known:entry(a, b)
		no = no and no.no
		if no and no.kind == step.kind and (step.p - no.p).Magnitude < Route.SAME_SPOT and (not no.grazed or no.harmOk == self.harmOk)
			and (no.squeezed or not step.squeeze) then
			step.miss, step.missPart, step.grazed, step.squeezable = no.miss, no.part, no.grazed, no.squeezable
		else
			no = nil
		end
		local kind, p = step.kind, step.p
		local pts = not no and Moves.check(step, self.body, self.world, self.slice) or nil
		if not no then self.sims = (self.sims or 0) + (step.sims or 0) end
		if known and not no and not pts then
			known:entry(a, b, true).no = { kind = kind, p = p, miss = step.miss, part = step.missPart, grazed = step.grazed, squeezable = step.squeezable,
				squeezed = step.squeeze, harmOk = self.harmOk }
		end
		if pts and Danger.hits(hz, pts, g) then pts = nil end -- (3.33: a jump / fall through one)
		if pts then
			self:path(step, pts)
			if step.technique and step.kind ~= "hop" then step.kind = "wrap" end
			if known then known:entry(a, b, true).step = step end
		else
			self:noteFail(a, b, step.kind, step.miss or "short", step.missPart)
			if step.grazed then
				self.grazedRows = self.grazedRows or {}
				self.grazedRows[#self.grazedRows + 1] = { a = a, b = b }
			end
			if step.squeezable then
				self.squeezables = self.squeezables or {}
				self.squeezables[#self.squeezables + 1] = { a = a, b = b }
			end
			step = nil
		end
	elseif step then
		step.land = step.q
		local harm = Danger.brush(step.harms, step.p, step.q, g, a.part, b.part)
		step.hurts = harm > 0 and harm or nil
	end
	row[b] = step or false
	return row[b]
end

-- a move's path: what it costs in health, and where it comes down
function Route:path(step, pts)
	local a, b, g = step.from, step.to, self.body.ground or 3
	step.points = pts
	local harm = step.harms and (Danger.cost(step.harms, pts, g, a.part, b.part) or 0) + Danger.brush(step.harms, step.p, step.p, g, a.part) or 0
	step.hurts = harm > 0 and harm or nil
	local last = pts[#pts]
	step.land = Vector3.new(last.X, Floors.heightAt(b, last.X, last.Z), last.Z)
end

-- (3.5) the jumps of the way found that only just make it. The search takes a move's first recipe that lands: here the
-- steadiest of them, and when that one isn't FIRM either a sampled one (sampling: called before it is looked for). true
-- when a move changed (run(slice, true) again). Live one that landed from 4 of 7 nudged starts missed every second time
function Route:firm(slice, sampling)
	local changed = false
	for _, st in ipairs(self.result and self.result.steps or {}) do
		local e = self.pairs[st.from] and self.pairs[st.from][st.to]
		local rec = e and e.recipes and e.recipes[e.index]
		if (self.firmSpent or 0) >= Route.FIRM_TIME * self.more then break end
		if st.tight and rec and not e.firm and not (rec.sampled or rec.climb or rec.squeeze) and (e.kind == "jump" or e.kind == "wrap") then
			local spent0 = slice and slice.spent or 0
			e.firm = Sampler.steady(e, rec, self.body, self.world, slice)
			if e.firm < Route.FIRM and self:steadiest(e, slice) then changed = true end
			if e.firm < Route.FIRM then
				if sampling then sampling() end
				-- (for less than one more hit)
				if self:sampleMove(st.from, st.to, slice, e.firm + 1e-3, (e.hurts or 0) + 5, Route.FIRM_TIME * self.more) then changed = true end
			end
			self.firmSpent = (self.firmSpent or 0) + (slice and slice.spent or 0) - spent0
		end
	end
	return changed
end

-- the move's recipes that land, the steadiest first, the others after them (the follower's next tries). true when that
-- is another one than before
function Route:steadiest(e, slice)
	local hz, g = self.map.hazards, self.body.ground or 3
	local best, bestPts, share = nil, nil, e.firm
	for i, r in ipairs(e.recipes) do
		local pts = i ~= e.index and Recipes.run(e, r, self.body, self.world, slice) or nil
		if pts and not pts.graze and not Danger.hits(hz, pts, g) then
			local s = Sampler.steady(e, r, self.body, self.world, slice, share)
			if s > share then best, bestPts, share = i, pts, s end
		end
	end
	if not best then return false end
	e.recipes = table.clone(e.recipes)
	local r = table.remove(e.recipes, best)
	table.insert(e.recipes, 1, r)
	e.p, e.script, e.time, e.recipe, e.index, e.firm = r.p, r.script, bestPts.t[#bestPts], r.name, 1, share
	self:path(e, bestPts)
	return true
end

-- (3.5) after a search that didn't get there and the jumps looked for by sampling: a move with hardly any room (world/auto/tight),
-- from a floor it reached to one it didn't: the one that gets furthest along the way first. true when it made one (run(slice,
-- true) again), false when it didn't, nil when there is none left. It is remembered: a second plan doesn't look again
Route.TIGHTS = 6 -- (moves a plan looks at)
Route.TIGHT_TIME = 45 -- (seconds of planning they get together)
Route.BOUNCE_FAR = 20 -- (seconds more for a platform the way ahead sees no jump to from there)
Route.BOUNCE_RANK = 5 -- (and so many for each point of a quick flight's rank off bars)
Route.BOUNCES = 2 -- (trusses a plan looks at for a jump off their side, world/auto/bounce)
Route.TIGHT_GAP = 12.5 -- (studs between the two outlines, or to the truss's, at most)
Route.TIGHT_DROP = 20 -- (and down onto the other platform)
-- (redo: only one whose moves have missed in the game: looked for again at once, no other jump first)
function Route:tightNext(redo)
	if self.opts.noLock or (self.tightSpent or 0) >= Route.TIGHT_TIME * self.more or (self.tights or 0) >= Route.TIGHTS then return nil end
	local reached = {}
	for _, f in ipairs(self.order or {}) do reached[f] = true end
	local r, barred = self.result, self.opts.barred
	local best, bestD, again = nil, nil, {}
	for _, a in ipairs(self.order or {}) do
		for _, b in ipairs(self.map:near(a, Route.TIGHT_GAP)) do
			local tb = b.onTruss or (b.truss and b) or nil
			local e = self.opts.known and self.opts.known:entry(a, b)
			local tried = self.tried and self.tried[a] and self.tried[a][b]
			local done = tried or (e and (e.tight or 0) >= self.more)
			-- (an earlier plan's look in vain that came near: for tightAgain)
			local vain = done and not tried and not e.again and (e.off or math.huge) <= Route.AGAIN_NEAR
			if not reached[b] and (vain or not done) and (not redo or (e and e.redo)) and not (b.truss and b.covered) and not (barred and barred(a, b) >= 2)
				and (tb and Floors.gap(a, tb) <= Route.TIGHT_GAP and tb.y - tb.part.Size.Y <= a.y + (self.body.ground or 3) + 5
					or not tb and Sampler.worth(a, b, self.body) and Floors.rise(a, b) > -Route.TIGHT_DROP) then
				local d, most
				if self.way then
					d, most = self.way:left(b, Floors.nearest(b, a.c, 0)), r and r.left or math.huge
				else
					d, most = self:distance(Floors.nearest(b, self.goalPos, 0)), (r and r.closest or math.huge) - 1
				end
				-- (the nearer pair of two as good)
				local key = d + 0.02 * math.max(0, Floors.gap(a, tb or b))
				if d < most and vain then again[#again + 1] = { a = a, b = b, truss = tb, key = key }
				elseif d < most and (not bestD or key < bestD) then best, bestD = { a = a, b = b, truss = tb, key = key }, key end
			end
		end
	end
	if not redo then self.vains = again end
	return best
end

-- once nothing else is left: the ones looked at in vain that came near, each once more with AGAIN_TIME (nil: none left). Live a jump two
-- plans had made was given up after one look; with that time three of four searches had it. Also those an earlier plan looked at, on
-- its way ahead (known: { tight, off, again }): live the next jump was one of them, and never looked at again
-- (near is all that lets a rough flight on to the sims: in the game, whose Lua is a third as fast as the tests', TIME is over after ten of
-- them, 2.6 - 3.2 studs off, where this one lands)
Route.AGAIN_NEAR, Route.AGAIN_TIME, Route.AGAINS = Tight.ROUGH, 60, 2 -- (studs off at most, seconds, and how many a plan looks at)
function Route:tightAgain()
	if (self.againN or 0) >= Route.AGAINS * self.more then return nil end
	local best, at, from = nil, nil, nil
	for _, list in ipairs({ self.nears or {}, self.vains or {} }) do
		for i, c in ipairs(list) do
			if not best or c.key < best.key then best, at, from = c, i, list end
		end
	end
	if not best then return nil end
	table.remove(from, at)
	self.againN, best.again = (self.againN or 0) + 1, true
	return best
end

function Route:tight(c, slice)
	local a, b = c.a, c.b
	self.tried = self.tried or {}
	self.tried[a] = self.tried[a] or {}
	self.tried[a][b] = true
	local entry = self.opts.known and self.opts.known:entry(a, b, true)
	local to = c.truss or b
	local step = { kind = "wrap", from = a, to = b, truss = c.truss, p = Floors.nearest(a, to.c, 0), q = Floors.nearest(b, a.c, 0), time = 0, technique = true,
		harms = self:harmsNear(a, b) }
	local spent0 = slice and slice.spent or 0
	local left = Route.TIGHT_TIME * self.more - (self.tightSpent or 0)
	local time = c.again and Route.AGAIN_TIME * math.min(self.more, 1.5) or math.min(left, Tight.TIME * math.min(self.more, 2))
	local list, sims, near = Tight.search(step, self.body, self.world, slice, { time = time, seed = 11 + 7 * (entry and entry.missed or 0) + (c.again and 3 or 0) })
	if not list and not c.again and near and near <= Route.AGAIN_NEAR then
		self.nears = self.nears or {}
		self.nears[#self.nears + 1] = c
	end
	-- (not before: a plan stopped halfway hasn't looked)
	if entry then entry.tight, entry.off, entry.again, entry.redo = self.more, near, c.again, nil end
	self.sims = (self.sims or 0) + sims
	if not c.again then self.tightSpent = (self.tightSpent or 0) + (slice and slice.spent or 0) - spent0 end
	if sims > 0 then self.tights = (self.tights or 0) + 1 end
	local hz, g = self.map.hazards, self.body.ground or 3
	local from, keep = self.at[a] or a.c, {}
	for _, rec in ipairs(list or {}) do
		local lead = Route.lead(self.world, self.body, a, from, rec.p, rec.look)
		if lead ~= nil and not Danger.hits(hz, rec.pts, g) then
			rec.lead = lead or nil
			keep[#keep + 1] = rec
		end
	end
	local first = keep[1]
	if not first then return false end
	step.p, step.q, step.script, step.time, step.recipe = first.p, first.aim, first.script, first.pts.t[#first.pts], first.name
	step.recipes, step.index, step.sims = keep, 1, sims
	self:path(step, first.pts)
	self.pairs[a] = self.pairs[a] or {}
	self.pairs[a][b] = step
	if entry then entry.found = step end
	return true
end

-- (3.5) after that: from a platform it gets to over a truss it can't climb to the top of (a block over it) to a platform beyond:
-- hanging on its side, round its corners and off its back (world/auto/bounce). bounceNext: { a, over, b }, nil for none left (ahead: false).
-- ahead: only where the way ahead goes over one next (Route:ahead saw it)
function Route:bounceNext(ahead, slice)
	local over = ahead and self.hangNext
	if ahead and not over then return nil end
	if self.opts.noLock or (self.bounced or 0) >= Route.BOUNCES * self.more then return nil end
	local reached = {}
	for _, f in ipairs(self.order or {}) do reached[f] = true end
	local r, barred = self.result, self.opts.barred
	local best, bestD = nil, nil
	self.overs = self.overs or {}
	-- (and ladders of bars with a block over them, Floors.bars: none of their bars is a floor to get to that way)
	local bars, rungs = {}, {}
	for _, L in ipairs(self.map.ladderList or {}) do
		local t = Floors.bars(L)
		if t and not reached[L.rungs[#L.rungs]] then
			bars[#bars + 1], rungs[t] = t, {}
			for _, f in ipairs(L.rungs) do rungs[t][f] = true end
		end
	end
	for _, a in ipairs(self.order or {}) do
		local side = self.map:near(a, Route.TIGHT_GAP)
		for _, t in ipairs(bars) do
			if not rungs[t][a] and Floors.gap(a, t) <= Route.TIGHT_GAP then side[#side + 1] = t end
		end
		for _, t in ipairs(side) do
			-- (seconds the way ahead counts from its side onto each platform)
			local offs = {}
			local wt = t.truss and self.way and self.way:find(t)
			for _, l in ipairs(wt and self.way.out[wt] or {}) do offs[t] = true offs[self.map:pieceAt(self.map.byPart[l.b.part] or nil, l.b.c) or l.b] = l.cost end
			if t.truss and not reached[t] and (not over or a == over.a and t.part == over.t.part) and (t.foot or t.y - t.part.Size.Y) <= a.y + (self.body.ground or 3) + 5 and t.y > a.y + 5 then
				for _, b in ipairs(self.map:near(t, Bounce.REACH)) do
					local tb = b.onTruss
					local e = self.opts.known and self.opts.known:entry(a, b)
					local done = (self.overs[a] and self.overs[a][b]) or (e and (e.bounce or 0) >= self.more)
					if b ~= t and tb ~= t and not (rungs[t] and rungs[t][b]) and not b.truss and not reached[b] and not done and not (barred and barred(a, b) >= 2) and (not t.plain or Bounce.within(t, b, self.body))
						and (tb and tb.y - tb.part.Size.Y < t.y or not tb and b.y < t.y + (t.plain and Bounce.BARS_UP or 0)) then
						local d, most
						if self.way then d, most = self.way:left(b, Floors.nearest(b, a.c, 0)), r and r.left or math.huge
						else d, most = self:distance(Floors.nearest(b, self.goalPos, 0)), (r and r.closest or math.huge) - 1 end
						-- (of two as near the target the one easier to get to from there: the way ahead's own count)
						local key = d + (offs[b] or offs[t] and Route.BOUNCE_FAR or 0) + 0.02 * math.max(0, Floors.gap(a, t))
						-- (off bars: the one quick flights get to best first, one none gets to last)
						if d < most and t.plain then key = key + math.min(Route.BOUNCE_FAR, Route.BOUNCE_RANK * self:fliesTo(a, t, b, tb, slice)) end
						if d < most and (not bestD or key < bestD) then best, bestD = { a = a, over = t, b = b, truss = tb }, key end
					end
				end
			end
		end
	end
	-- (nothing to jump to from there any more: the way goes elsewhere)
	if over and not best then self.way:none(over.l) return false end
	return best
end

function Route:fliesTo(a, t, b, tb, slice)
	self.flies = self.flies or {}
	self.flies[t] = self.flies[t] or {}
	local rank = self.flies[t][b]
	if not rank then
		rank = Bounce.flies({ kind = "wrap", from = a, to = b, over = t, truss = tb, p = Floors.nearest(a, t.c, 0), q = Floors.nearest(b, a.c, 0), time = 0 }, t, self.body, self.world, slice)
		self.flies[t][b] = rank
	end
	return rank
end

function Route:bounce(c, slice)
	local a, b, t = c.a, c.b, c.over
	self.overs = self.overs or {}
	self.overs[a] = self.overs[a] or {}
	self.overs[a][b] = true
	self.bounced = (self.bounced or 0) + 1
	local entry = self.opts.known and self.opts.known:entry(a, b, true)
	if entry then entry.bounce = self.more end
	local step = { kind = "wrap", from = a, to = b, over = t, truss = c.truss, p = Floors.nearest(a, t.c, 0), q = Floors.nearest(b, a.c, 0), time = 0, technique = true,
		harms = self:harmsNear(a, b) }
	local list, sims = Bounce.chain(step, self.body, self.world, slice, { seed = 2 + 7 * (entry and entry.missed or 0) })
	self.sims = (self.sims or 0) + sims
	if self:legged(step, list, sims, entry) then return true end
	-- (looked for in vain: it counts longer on the way ahead)
	local way = self.way
	local wt, wb = way and way:find(t), way and way:find(b)
	for _, l in ipairs(wt and way.out[wt] or {}) do if l.b == wb then way:none(l) end end
	return false
end

-- a move of several legs (list: its recipes, r.legs) as the way from step.from to step.to; false: none of it can be used
function Route:legged(step, list, sims, entry)
	local a, b = step.from, step.to
	local hz, g = self.map.hazards, self.body.ground or 3
	local from, keep = self.at[a] or a.c, {}
	for _, rec in ipairs(list or {}) do
		local lead = Route.lead(self.world, self.body, a, from, rec.p, rec.look)
		local hurt = Danger.hits(hz, rec.pts, g)
		for _, l in ipairs(rec.legs) do hurt = hurt or Danger.hits(hz, l.pts, g) end
		if lead ~= nil and not hurt then
			rec.lead = lead or nil
			keep[#keep + 1] = rec
		end
	end
	local first = keep[1]
	if not first then return false end
	-- (its line and its time: all the legs')
	local pts, at = { t = {} }, 0
	local all = { first }
	for _, l in ipairs(first.legs) do all[#all + 1] = l end
	for _, l in ipairs(all) do
		for i, p in ipairs(l.pts) do pts[#pts + 1] = p; pts.t[#pts] = at + l.pts.t[i] end
		at = pts.t[#pts] + 0.3
	end
	step.p, step.q, step.script, step.time, step.recipe = first.p, first.legs[#first.legs].aim, first.script, pts.t[#pts], first.name
	step.recipes, step.index, step.sims = keep, 1, sims
	self:path(step, pts)
	self.pairs[a] = self.pairs[a] or {}
	self.pairs[a][b] = step
	if entry then entry.found = step end
	return true
end

-- (3.5) after that: down onto a platform one flight doesn't get to, stopping halfway hanging between two walls (world/auto/lodge).
-- lodgeNext: { a, b }, the one that gets furthest first; nil: none left
Route.LODGES, Route.LODGE_GAP, Route.LODGE_RISE = 3, 16, 3 -- (jumps a plan looks at, the studs between the two outlines, and up onto b, at most)
function Route:lodgeNext()
	if self.opts.noLock or (self.lodged or 0) >= Route.LODGES * self.more then return nil end
	local reached = {}
	for _, f in ipairs(self.order or {}) do reached[f] = true end
	local r, barred = self.result, self.opts.barred
	local best, bestD = nil, nil
	for _, a in ipairs(self.order or {}) do
		for _, b in ipairs(self.map:near(a, Route.LODGE_GAP)) do
			local e = self.opts.known and self.opts.known:entry(a, b)
			local done = (self.wedged and self.wedged[a] and self.wedged[a][b]) or (e and (e.lodge or 0) >= self.more)
			local rise = Floors.rise(a, b)
			if not reached[b] and not done and not b.truss and not b.onTruss and not (barred and barred(a, b) >= 2) and rise <= Route.LODGE_RISE and rise > -Route.TIGHT_DROP then
				local d, most
				if self.way then
					d, most = self.way:left(b, Floors.nearest(b, a.c, 0)), r and r.left or math.huge
				else
					d, most = self:distance(Floors.nearest(b, self.goalPos, 0)), (r and r.closest or math.huge) - 1
				end
				local key = d + 0.02 * math.max(0, Floors.gap(a, b))
				if d < most and (not bestD or key < bestD) then best, bestD = { a = a, b = b }, key end
			end
		end
	end
	return best
end

function Route:lodge(c, slice)
	local a, b = c.a, c.b
	self.wedged = self.wedged or {}
	self.wedged[a] = self.wedged[a] or {}
	self.wedged[a][b] = true
	local entry = self.opts.known and self.opts.known:entry(a, b, true)
	local step = { kind = "wrap", from = a, to = b, lodge = true, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0), time = 0, technique = true,
		harms = self:harmsNear(a, b) }
	local list, sims, slots = Lodge.chain(step, self.body, self.world, slice, { seed = 18 + 7 * ((entry and entry.missed or 0) + (entry and entry.lodge or 0)) })
	if entry then entry.lodge = self.more end
	self.sims = (self.sims or 0) + sims
	-- (places without a slot cost next to nothing)
	if slots then self.lodged = (self.lodged or 0) + 1 end
	return self:legged(step, list, sims, entry)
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
			local d, most = (Floors.nearest(c.b, self.goalPos, 0) - self.goalPos).Magnitude, r and (r.closest or math.huge) - 1 or math.huge
			if self.way then d, most = self.way:left(c.b, Floors.nearest(c.b, c.a.c, 0)), r and r.left or math.huge end
			if d < most and (not bestD or d < bestD) then best, bestD = c, d end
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

-- (3.5) after a search that didn't get there: the jump nothing made that would get closest, looked for by sampling
-- (world/auto/sampler). True when it made it (the search is then run again), false when it didn't, nil when there is
-- nothing left to try. The pairs: a floor the search reached, a floor near it that it didn't
Route.SAMPLES = 40 -- (pairs tried a plan at most)
Route.SAMPLE_PASS = { 350, 2000 } -- (tries a pair gets: a quick look at every pair first, then a long one: most jumps that
-- can be made show within 350, and one that can't doesn't use up the plan's time)
Route.SAMPLE_QUICK = 12 -- (3.5: quick flights for each of those in the first look while none lands (Sampler.FLIGHTS_NONE after
-- it): live the jumps that worked showed in 0.4 - 5 s, the ones that didn't took 10 - 20 s each, one after the other)
Route.DETOUR = 25 -- (studs farther from the target than the route already is a sampled jump may lead)
Route.DEEP = 10 -- (studs below both the start and the target a part of the way may end: Route:distance)
Route.SAMPLE_FROM = 2 -- (floors a floor is first tried from, the nearest: every other one after all floors had their look)
Route.SAMPLE_SIMS = 7000 -- (sims all of a plan's pairs get together: a target with no way isn't searched for minutes)
Route.SAMPLE_TIME = 24 -- (and seconds of planning)
-- the jumps left out (opts.barred) may be used again: nothing else gets there. true when there were any
function Route:unbar()
	local rows = self.barredRows
	self.opts.barred, self.barredRows = nil, nil
	for _, r in ipairs(rows or {}) do
		if self.pairs[r.a] and self.pairs[r.a][r.b] == false then self.pairs[r.a][r.b] = nil end
	end
	self.recalled, self.unbarred = nil, true
	return rows ~= nil
end

-- (3.5) the health `dist` studs on a damage brick that takes `harm` a touch cost, walked or (hops) jumped along
function Route.harmWalk(harm, dist, hops)
	local n = 0
	if hops then
		while dist >= Route.HOP_LEFT do n, dist = n + 1, math.max(0, dist - Route.HOP) end
	end
	return harm * (n + dist / Route.HARM_STEP)
end

-- (3.5) the health the walk from `at` to a move's takeoff may cost beside the damage bricks around (the line-up there is in
-- step.hurts)
function Route.beside(step, at, ground)
	if not (step.harms and at and step.p) then return 0 end
	local own = step.from and step.from.part
	return math.max(0, Danger.brush(step.harms, at, step.p, ground, own) - Danger.brush(step.harms, step.p, step.p, ground, own))
end

-- (3.5) is there room to jump along from p to q (floor points of one floor)? harms: the damage bricks to keep off
function Route.hopRoom(world, body, p, q, harms, own)
	local d = flatDist(p, q)
	if d < Route.HOP_LEFT then return false end
	local up = (body.ground or 3) + (body.top or 2) + (body.jumpSpeed or 50) ^ 2 * 1.13 / (2 * (body.gravity or 196.2))
	local mid = (p + q) / 2 + Vector3.new(0, 0.5 + up / 2, 0)
	local way = Vector3.new(q.X - p.X, 0, q.Z - p.Z).Unit
	if world and world.overlap and world.overlap(CFrame.lookAt(mid, mid + way), Vector3.new((body.box or Vector3.new(2, 2, 1)).X, up, d)) then return false end
	for _, h in ipairs(harms or {}) do
		if h ~= own then
			for k = 0, 2 do
				if Danger.hits({ h }, Danger.walkPoints(p, q, (body.ground or 3) + k * 3.6), body.ground or 3) then return false end
			end
		end
	end
	return true
end

-- (3.5) the damage bricks (map.harms) a move from a to b could touch, nil when there are none: around the way between them
Route.HARM_NEAR = 8 -- (studs)
function Route:harmsNear(a, b)
	local out = nil
	local harms = self.map.harms
	if harms and #harms > 0 then
		local p = Floors.nearest(a, b.c, 0)
		local q = Floors.nearest(b, p, 0)
		p = Floors.nearest(a, q, 0)
		local mid, half = (p + q) / 2, (q - p).Magnitude / 2 + Route.HARM_NEAR
		for _, h in ipairs(harms) do
			if h.Parent and (h.Position - mid).Magnitude < half + h.Size.Magnitude / 2 then
				out = out or {}
				out[#out + 1] = h
			end
		end
	end
	return out
end

-- (3.5) the jumps left out because they brush along a damage brick may be used too: nothing else gets there. true when
-- there were any
function Route:unharm()
	local rows = self.grazedRows
	self.grazedRows = nil
	if self.harmOk or not rows then return false end
	self.harmOk, self.recalled = true, nil
	for _, r in ipairs(rows) do if self.pairs[r.a] and self.pairs[r.a][r.b] == false then self.pairs[r.a][r.b] = nil end end
	return true
end

-- (3.5) the seconds left from pos on f: over the way ahead, in a straight line without one
function Route:togo(f, pos)
	if self.way then return self.way:left(f, pos) end
	return flatDist(pos, self.goalPos) / math.max(self.body.walkSpeed or 16, 1e-3)
end

-- how far a floor's point is from the target as an end for a part of the way: far below both ends (DEEP studs) counts
-- double (live the ground under a tower's target was "closer" than a block 80 studs up, so the character jumped down)
function Route:distance(pos)
	local low = math.min(self.startPos.Y, self.goalPos.Y) - Route.DEEP
	return (pos - self.goalPos).Magnitude + 2 * math.max(0, low - pos.Y)
end

-- (3.5) the next pair to look at on the way ahead: with what is known by now, the one the quickest way from the start goes
-- over that nothing made yet. nil: none (left)
Route.DETOUR_TIME = 12 -- (seconds more than from where the route ends now that may be left after it)
-- (a bit of trim right beside where it stands already, as high: the body covers both. Live a checkpoint's own trim got
-- 5 s of looking, twice, before the real jump off it had its first)
Route.TRIM, Route.TRIM_GAP = 1, 0.6 -- (studs: half as wide at most; from the other one's edge, and up or down)
function Route.beneath(a, b)
	return math.max(b.round or b.hu, b.round or b.hv) < Route.TRIM and Floors.gap(a, b) <= Route.TRIM_GAP and math.abs(Floors.rise(a, b)) <= Route.TRIM_GAP
end

function Route:ahead(slice)
	local way, barred = self.way, self.opts.barred
	way:solve(slice)
	self.none = self.none or {}
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	local reached, least, nearest = {}, math.huge, nil
	for _, f in ipairs(self.order or {}) do
		reached[f] = true
		local left = way:left(f, self.at[f])
		if left < least then least, nearest = left, f end
	end
	-- (the way ends there: only what gets clearly nearer)
	local most = least + Route.DETOUR_TIME
	if nearest and way:ends(nearest, self.at[nearest]) then most = least - way.FLY * way.PROGRESS / ws end
	local best, bestKey = nil, math.huge
	self.hangNext = nil -- (the way goes onto the side of a truss next: { a, t })
	for _, a in ipairs(self.order or {}) do
		local wa = way:find(a)
		for _, l in ipairs(wa and way.out[wa] or {}) do
			local b = self.map:pieceAt(self.map.byPart[l.b.part] or nil, l.b.c)
			if way:hangs(l.b) and l.cost < math.huge then
				local left = way:left(l.b, Vector3.new(l.qx, l.yb, l.qz))
				local key = (self.cost[a] or 0) + flatDist(self.at[a], Vector3.new(l.px, 0, l.pz)) / ws + l.cost + left
				if left < most and key < bestKey then best, bestKey = { a = a, t = l.b, l = l, hang = true }, key end
			elseif b and not reached[b] and l.cost < math.huge then
				local done, now = self:looked(a, b)
				local tries = way:stands(l.b) and Sampler.worth(a, b, self.body) and not Route.beneath(a, b)
				if not self:untried(a, b) and not (tries and now < #Route.SAMPLE_PASS and done < math.huge) then
					-- (nothing makes this one, once a plan)
					if not self.none[l] then self.none[l] = true; way:none(l) end
				elseif not (barred and barred(a, b) >= 2) then
					local land = Vector3.new(l.qx, b.y, l.qz)
					local left = way:left(b, land)
					local key = (self.cost[a] or 0) + flatDist(self.at[a], Vector3.new(l.px, 0, l.pz)) / ws + l.cost + left
					if left < most and key < bestKey then best, bestKey = { a = a, b = b }, key end
				end
			end
		end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	if best and best.hang then self.hangNext = best return nil end
	return best
end

-- (the search didn't get to this one: no recipe was tried on it yet)
function Route:untried(a, b) return not self.pairs[a] or self.pairs[a][b] == nil end

function Route:sample(slice)
	local barred = self.opts.barred
	local r = self.result
	local left = Route.SAMPLE_SIMS * self.more - (self.sampleSims or 0)
	if left <= 0 or (self.sampleSpent or 0) >= Route.SAMPLE_TIME * self.more then return nil end
	if self.way then
		local pair = self:ahead(slice)
		if not pair then return nil end
		if self:untried(pair.a, pair.b) then return self:edge(pair.a, pair.b) and true or false, pair end
		return self:sampleMove(pair.a, pair.b, slice), pair
	end
	self.sampled, self.sampledNear = self.sampled or {}, self.sampledNear or {}
	local reached = {}
	for _, f in ipairs(self.order or {}) do reached[f] = true end
	self.roomy, self.looks = self.roomy or {}, self.looks or {}
	local function roomy(b)
		if self.roomy[b] == nil then self.roomy[b] = Sampler.room(b, self.body, self.world) end
		return self.roomy[b]
	end
	local best, bestD
	for _, a in ipairs(self.order or {}) do
		for _, b in ipairs(self.map:near(a, Sampler.reach(-Sampler.DROP, self.body))) do
			local done, now, had = 0, 0, nil
			if not reached[b] then done, now, had = self:looked(a, b) end
			if not reached[b] and now < #Route.SAMPLE_PASS and done < math.huge and not (b.truss and b.covered) and Sampler.worth(a, b, self.body)
				and not Route.beneath(a, b) and roomy(b)
				and not (barred and barred(a, b) >= 2) then
				local d = self:distance(Floors.nearest(b, self.goalPos, 0))
				-- (the floor nearest the target first; of the floors it could be jumped to from, the nearest)
				-- (the second look: the pairs whose first came closest to a landing before the others)
				local far = done > 0 and (had and had.near or (self.sampledNear[a] and self.sampledNear[a][b])) or 0
				local key = done * 1e6 + math.floor(math.min(far, 50)) * 1e4 + d
					+ ((done == 0 and (self.looks[b] or 0) >= Route.SAMPLE_FROM) and 5e5 or 0) + 0.05 * math.max(0, Floors.gap(a, b)) + 0.01 * math.abs(Floors.rise(a, b)) + 2 * (b.harm or 0)
				-- (3.5: no closer than the route already is: a detour, after the closer ones had their look. A way up often
				-- leads away first: live the target straight overhead, the wall round to it 17 studs off)
				local closest = r and r.closest or math.huge
				if d >= closest - 0.5 then key = key + 3e5 end
				if d < closest + Route.DETOUR and (not bestD or key < bestD) then best, bestD = { a = a, b = b }, key end
			end
		end
		if slice and os.clock() > slice.sliceEnd then coroutine.yield() end
	end
	if not best then return nil end
	return self:sampleMove(best.a, best.b, slice), best
end

-- (3.5) the pair's next look by sampling: true with the jump in the search's moves, false when nothing (new) came of it.
-- steady, most: a jump less steady than this, or one that costs so much health, counts as none; time: seconds it gets
function Route:sampleMove(a, b, slice, steady, most, time)
	local left = math.max(1, Route.SAMPLE_SIMS * self.more - (self.sampleSims or 0))
	self.sampled, self.sampledNear, self.looks = self.sampled or {}, self.sampledNear or {}, self.looks or {}
	-- (3.5: the looks earlier plans had count too: another seed each)
	local before, now, had = self:looked(a, b)
	local pass = before + 1
	self.sampled[a] = self.sampled[a] or {}
	self.sampled[a][b] = now + 1
	self.looks[b] = (self.looks[b] or 0) + 1
	local noLock = self.opts.noLock or nil
	local step = { kind = "wrap", from = a, to = b, p = Floors.nearest(a, b.c, 0), q = Floors.nearest(b, a.c, 0), time = 0,
		technique = true, noLock = noLock, harms = self:harmsNear(a, b) }
	local spent0 = slice and slice.spent or 0
	local list, sims, none = Sampler.search(step, self.body, self.world, slice, { noLock = noLock, seed = 6 + pass, quick = pass == 1 and Route.SAMPLE_QUICK or nil,
		tries = math.min(left, Route.SAMPLE_PASS[math.min(pass, #Route.SAMPLE_PASS)] * self.more), time = math.min(time or math.huge, Sampler.TIME * self.more) })
	-- (no way through the air at all: every look would say so)
	if none then pass, self.sampled[a][b] = math.huge, #Route.SAMPLE_PASS end
	local entry = self.opts.known and self.opts.known:entry(a, b, true)
	if entry then entry.looks = pass end
	self.sims = (self.sims or 0) + sims
	self.sampleSims = (self.sampleSims or 0) + sims
	self.sampleSpent = (self.sampleSpent or 0) + (slice and slice.spent or 0) - spent0
	if not list then
		local m = Sampler.lastNear
		self.sampledNear[a] = self.sampledNear[a] or {}
		self.sampledNear[a][b] = m and math.max(0, m.miss - Sampler.need(Floors.rise(a, b), self.body, b)) or math.huge
		if entry then entry.near = math.min(had and had.near or math.huge, self.sampledNear[a][b]) end
		return false
	end
	local hz, g = self.map.hazards, self.body.ground or 3
	local from = self.at[a] or a.c
	local keep = {}
	for _, rec in ipairs(list) do
		if not (#hz > 0 and Danger.hits(hz, rec.pts, g)) then
			local lead = Route.lead(self.world, self.body, a, from, rec.p, not noLock and rec.look or nil)
			if lead and #hz > 0 and (Danger.hits(hz, Danger.walkPoints(from, lead, g), g) or Danger.hits(hz, Danger.walkPoints(lead, rec.p, g), g)) then lead = nil end
			if lead ~= nil then
				rec.lead = lead or nil
				keep[#keep + 1] = rec
			end
		end
	end
	if #keep == 0 then return false end
	local first = keep[1]
	if steady and ((first.steady or 0) < steady or (first.hurts or 0) >= most) then return false end
	step.p, step.q, step.script, step.time, step.recipe = first.p, first.aim, first.script, first.pts.t[#first.pts], first.name
	step.recipes, step.index, step.points, step.sims, step.hurts = keep, 1, first.pts, sims, first.hurts
	local last = first.pts[#first.pts]
	step.land = Vector3.new(last.X, Floors.heightAt(b, last.X, last.Z), last.Z)
	self.pairs[a] = self.pairs[a] or {}
	self.pairs[a][b] = step
	if entry then entry.found = step end
	return true
end

-- (3.5) after a search that got there over damage bricks: the jump past one of them that no recipe makes to look for next,
-- from a platform of the way before it to one after it (or the same jump, not along the brick's side): { a, b, saved (the
-- health the way between them costs now) }. nil when there is nothing (left) to look for
function Route:spareNext()
	local r = self.result
	if not (r and r.steps) or (self.spareSpent or 0) >= Route.SPARE_TIME * self.more or (self.sampleSims or 0) >= Route.SAMPLE_SIMS * self.more then return nil end
	local floors, cost = {}, {} -- (the way's platforms; what each and the jump to it cost)
	for _, st in ipairs(r.steps) do
		if #floors == 0 then floors[1], cost[1] = st.from, { 0, 0 } end
		if st.to ~= floors[#floors] then
			floors[#floors + 1] = st.to
			cost[#cost + 1] = { (st.to.harm or 0) * Route.TOUCHES, st.hurts or 0 }
		end
	end
	local best, bestKey
	for i = 1, #floors - 1 do
		local saved = 0
		for j = i + 1, math.min(#floors, i + 4) do
			local a, b = floors[i], floors[j]
			-- (what the way over the platforms between them costs, and the jumps to them and to b)
			saved = saved + cost[j][2]
			if saved >= Route.SPARE_LEAST then
				local done = self:looked(a, b) -- (in earlier plans too: there is a way already)
				local have = self.pairs[a] and self.pairs[a][b]
				if done < #Route.SAMPLE_PASS and not (have and (have.hurts or 0) < saved) and not (b.truss and b.covered)
					and not (self.opts.barred and self.opts.barred(a, b) >= 2) and Sampler.worth(a, b, self.body)
					and Sampler.room(b, self.body, self.world) then
					local key = saved - 100 * done - 0.1 * math.max(0, Floors.gap(a, b))
					if not best or key > bestKey then best, bestKey = { a = a, b = b, saved = saved }, key end
				end
			end
			saved = saved + cost[j][1]
		end
	end
	return best
end

-- looks for that jump. true when there is one now, steady enough and cheaper than the way it cuts short: run(slice, true)
-- again. false when not
function Route:spare(jump, slice)
	local spent0 = slice and slice.spent or 0
	local ok = self:sampleMove(jump.a, jump.b, slice, Route.SPARE_STEADY, jump.saved, math.max(1, Route.SPARE_TIME * self.more - (self.spareSpent or 0)))
	self.spareSpent = (self.spareSpent or 0) + (slice and slice.spent or 0) - spent0
	return ok
end

-- (3.5) the jump to look for next because the way goes back instead: from platform a over one farther from the next one than a
-- is, then onto that ({ a, b }; nil: none left). No recipe makes the straight one, a sampled one may. Live it climbed onto a
-- shelf over its head by way of the platform it had just come from
Route.STRAIGHT_TIME = 4 -- (seconds of planning those get together)
Route.STRAIGHT_BACK = 2 -- (studs farther)
Route.STRAIGHT_FLOORS = 3 -- (platforms on the way back at most)
function Route:straightNext()
	local r = self.result
	if not (r and r.steps) or (self.straightSpent or 0) >= Route.STRAIGHT_TIME * self.more or (self.sampleSims or 0) >= Route.SAMPLE_SIMS * self.more then return nil end
	local floors = {}
	for _, st in ipairs(r.steps) do
		if #floors == 0 then floors[1] = st.from end
		if st.to ~= floors[#floors] then floors[#floors + 1] = st.to end
	end
	local function apart(a, b) return math.max(0, Floors.gap(a, b)) + math.abs(Floors.rise(a, b)) end
	for i = 1, #floors - 2 do
		local a, back = floors[i], -math.huge
		for j = i + 2, math.min(#floors, i + 1 + Route.STRAIGHT_FLOORS) do
			local b = floors[j]
			back = math.max(back, apart(floors[j - 1], b))
			local have = self.pairs[a] and self.pairs[a][b]
			if b ~= a and not have and back > apart(a, b) + Route.STRAIGHT_BACK and self:looked(a, b) < #Route.SAMPLE_PASS and not (b.truss and b.covered)
				and not (self.opts.barred and self.opts.barred(a, b) >= 2) and Sampler.worth(a, b, self.body) and Sampler.room(b, self.body, self.world) then
				return { a = a, b = b }
			end
		end
	end
	return nil
end

-- looks for that jump: true when there is one now, steady enough: run(slice, true) again
function Route:straight(jump, slice)
	local spent0 = slice and slice.spent or 0
	local ok = self:sampleMove(jump.a, jump.b, slice, Route.SPARE_STEADY, math.huge, math.max(1, Route.STRAIGHT_TIME * self.more - (self.straightSpent or 0)))
	self.straightSpent = (self.straightSpent or 0) + (slice and slice.spent or 0) - spent0
	-- (as good as any jump: the way back over another platform has to be worth it)
	if ok then self.pairs[jump.a][jump.b].straight = true end
	return ok
end

-- runs the search to the end (inside a coroutine, it gives the frame back through slice like Sim.run)
-- known (3.5): only over the moves worked out so far: after a sampled jump was found, the whole search over again took
-- its full time each (live 4 s, three times over, with the jump that gets there already in hand)
function Route:run(slice, known)
	self.slice = slice
	if self.map.findLadders then self.map:findLadders() end -- (3.27: ladders of plain parts, b.ladders)
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	local goal, goalPos = self.goal, self.goalPos
	-- (heap items: { floor, cost, at, from, nil, nil, pos } checked, or { floor, cost, nil, nil, a, nil, pos } a jump /
	-- fall not yet run in the sim, its cost a guess; pos = where the straight line to the target starts)
	local way = self.way
	local first = way and way:left(self.start, self.startPos)
	self.sims = 0 -- (sims run by the search's moves)
	local cost, at, from, closed = { [self.start] = 0 }, {}, {}, {}
	self.at, self.cost = at, cost
	local order = {}
	self.order = order -- (3.31: the floors finished so far, in order: the planning dots)
	local timedOut = false
	local heap = {}
	local maxGap = Moves.reach(self.body, -50) + 1 + Moves.HOP_CHAIN * Moves.HOP_ALONG -- (3.35: sideways wallhops reach further)
	local harms, up = self.map.harms or {}, self.body.ground or 3
	local function moveCost(a, step, time)
		local harm = (step.to ~= a and step.to.harm or 0) * Route.TOUCHES + (step.hurts or 0)
		-- (the walk to the takeoff on a damage brick, or over one in the floor)
		local walk = flatDist(at[a], step.p)
		if a.harm and walk > 0.5 then harm = harm + Route.harmWalk(a.harm, walk, walk >= Route.HOP_LEFT) end
		if #harms > 0 and Danger.hits(harms, Danger.walkPoints(at[a], step.p, up), up) and not a.harm then harm = harm + Route.CROSS end
		harm = harm + Route.beside(step, at[a], up)
		return cost[a] + flatDist(at[a], step.p) / ws + time + (Route.PENALTY[step.straight and "jump" or step.kind] or 0) + (step.long and Route.LONG or 0) + harm * Route.HARM
	end
	-- (the walk from where the character arrived on a to the move's takeoff must be clear too)
	local box = self.body.box or Vector3.new(2, 2, 1)
	local short = math.max(box.X, box.Z) / 2
	local width = math.max(box.X, box.Z)
	-- (from a landing the first body width is the sim's: see Route.clearWalk's skip)
	local hz, g = self.map.hazards, self.body.ground or 3
	local function reachable(a, step)
		if #hz > 0 and Danger.hits(hz, Danger.walkPoints(at[a], step.p, g), g) then return false end
		if step.recipe == "sampled" then
			-- (round what stands in the way, from where this search arrives on a)
			if step.leadFrom ~= at[a] then
				step.leadFrom = at[a]
				for i, rec in ipairs(step.recipes) do
					rec.lead = Route.lead(self.world, self.body, a, at[a], rec.p, not self.opts.noLock and rec.look or nil)
					if i == 1 then step.leads = rec.lead ~= nil end
					rec.lead = rec.lead or nil
				end
			end
			return step.leads
		end
		return Route.clearWalk(self.world, self.body, at[a], step.p, short, a ~= self.start and width or nil)
	end
	local function offer(b, c, land, fromA, step)
		if c < (cost[b] or math.huge) then
			cost[b] = c
			push(heap, { b, c, land, { fromA, step }, nil, nil, land }, c + self:togo(b, land))
		end
	end
	push(heap, { self.start, 0, self.startPos, nil, nil, nil, self.startPos }, self:togo(self.start, self.startPos))
	local reached, leg, over = false, nil, math.huge
	while #heap > 0 and self.sims < over do
		if slice and (slice.spent or 0) > Route.TIME_LIMIT * self.more then timedOut = true break end
		if self.opts.patience and not way and self.sims > Route.PATIENCE then break end
		local item = pop(heap)
		local b = item[1]
		if closed[b] then
			-- (already reached more cheaply)
		elseif b == goal and not item[5] and b ~= self.start and not self.opts.leg and not Route.clearWalk(self.world, self.body, item[3], goalPos, nil, width)
			and not (item[4] and item[4][2] and item[4][2].recipe == "sampled" and Route.clearWalk(self.world, self.body, item[3], goalPos, nil, width, true)) then
			-- (an arrival on the goal floor with something in the way of the spot: another arrival may get there)
			-- (3.5: a sampled jump lands where nothing else gets: the edge of a ceiling beside the way only brushes the body)
			cost[b] = nil
		elseif item[5] then
			-- (a jump / fall the search wants: run it in the sim now)
			local a = item[5]
			local step = self:edge(a, b)
			if step and reachable(a, step) then offer(b, moveCost(a, step, step.time), step.land, a, step) end
		else
			closed[b] = true
			at[b], from[b] = item[3], item[4]
			order[#order + 1] = b
			-- (3.5: far enough for one leg of the way. Where the way ends, PATIENCE sims more: something may lead on after all, and
			-- if not they say why)
			if way and self.opts.leg and not leg and (b == goal or first - way:left(b, at[b]) >= self.opts.leg) then
				leg = b
				if not way:ends(b, at[b]) then break end
				over = self.sims + Route.PATIENCE
			end
			if b == goal and not self.opts.leg then reached = true break end
			local a = b
			self:recall(a)
			for _, n in ipairs(self.map:near(a, maxGap)) do
				if n ~= a and not closed[n] and Floors.gap(a, n) <= maxGap then
					local row = self.pairs[a]
					local e = row and row[n]
					if e ~= nil then
						if e and reachable(a, e) then offer(n, moveCost(a, e, e.time), e.land, a, e) end
					elseif not known then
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
								push(heap, { n, guess, nil, nil, a, nil, link.q }, guess + self:togo(n, link.q))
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
	local spot = way and way.target or goalPos
	if not reached then
		local best = math.huge
		for _, f in ipairs(leg and over == math.huge and { leg } or order) do
			-- (on the way ahead: where it lands, the next plan says where to go from there. Where the way ends: as near to the
			-- target as this floor gets)
			local on = way and not way:ends(f, at[f])
			local n = on and at[f] or Floors.nearest(f, spot, Moves.EDGE)
			if not on and not Route.clearWalk(self.world, self.body, at[f], n) then n = at[f] end
			local d = way and way:left(f, n) + (f.harm or 0) * Route.HARM_END
				or self:distance(n) + 2 * (f.harm or 0) -- (3.5: a part of the way rather doesn't end on a damage brick)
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
		s.hops = a.harm and Route.hopRoom(self.world, self.body, at[a], s.p, harms, a.part) or nil
		table.insert(steps, 1, s)
		node = a
	end
	steps[#steps + 1] = { kind = "walk", from = last, to = last, at = at[last], p = at[last], q = endPos,
		time = flatDist(at[last], endPos) / ws, land = endPos,
		hops = last.harm and Route.hopRoom(self.world, self.body, at[last], endPos, harms, last.part) or nil }
	-- (3.44: the camera turns to the next move before each landing. 3.5: in shift lock, each move with the key that turns it least)
	if self.opts.noLock then Recipes.flow(steps, self.body, self.world, slice) else Style.route(steps, self.body, self.world, slice, self.opts.yaw) end
	Recipes.tighten(steps, self.body, self.world, slice) -- (which jumps the follower lines up for)
	-- (timedOut: stopped before the target, the way on is another plan's; leg: at the end of a leg, not out of time)
	self.result = { reached = reached, steps = steps, closest = reached and 0 or (endPos - spot).Magnitude,
		timedOut = timedOut or leg ~= nil or nil, leg = leg ~= nil or nil }
	if way then self.result.left = way:left(last, endPos); self.result.gain = first - self.result.left end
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
	local most = (closest or math.huge) - 0.5
	local best, bestD, bestGap = nil, most, math.huge
	local way, last = self.way, self.result.steps[#self.result.steps]
	local spot = way and way.target or self.goalPos
	-- (3.5: the next move of the way ahead; where the way ends, onto the nearest platform that is clearly nearer to the target)
	local l = way and way:ahead(last.to, last.q, 1)[1]
	local nearer = way and not l and most - way.PROGRESS
	for _, f in ipairs(l and self.fails or {}) do
		if f.kind and way:find(f.a) == l.a and way:find(f.b) == l.b then best = f break end
	end
	for _, f in ipairs(best and {} or self.fails or {}) do
		if f.b ~= self.start then
			local d = (Floors.nearest(f.b, spot, 0) - spot).Magnitude
			local g = Floors.gap(f.a, f.b)
			if nearer then d, g = d < nearer and 0 or math.huge, math.max(g, 0) + math.abs(Floors.rise(f.a, f.b)) end
			if d < bestD - 1e-3 then
				best, bestD, bestGap = f, d, g
			elseif d <= bestD + 1e-3 and g < bestGap then
				best, bestGap = f, g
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
