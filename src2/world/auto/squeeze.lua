-- ================================================================================================
--  AUTO COMPLETE: SQUEEZE  (TASpectrum world, 3.41, docs/superpowers/specs/2026-12-14-auto-complete-design.md): a move
--  past poles that no plain jump, thread or wrap makes (the body is pushed round a pole's corner by the camera, shift
--  lock on: the body faces the camera). Planned DT at a time: from each of the WIDTH best scripts so far, every camera
--  turn in OFFS with every key set in KEYS (and a jump, until one was made) is run in the sim with ROLL more of W toward the goal; the
--  WIDTH that end furthest along the guide (a thread's line from Recipes.threads, or straight at the goal) go on (a
--  beam search). A script that gets there (a truss grab on the face whose climb reaches the top, or the landing) is
--  run on to the end and kept; KEEP of them at most, the follower plays the first, after a miss in the game the next
--  (world/autocomplete). Squeeze.refine plans the rest the same way from where the character is: the follower's
--  correction when the character drifts off the sim's line.
--  (Live 2026-12-21, the buffed Wigglecore's jump 3: a fixed sweep searched by the cross-entropy method found 1 grab in
--  1440 sims that broke at other frame patterns; this search found the grab in ~2200 sims, at 3 of 5 frame patterns)
-- ================================================================================================
local Sim = import("world/trajectory/sim")
local Floors = import("world/auto/floors")

local Squeeze = {}
Squeeze.DT = 0.1 -- (seconds a planning step holds one camera turn and key set)
Squeeze.ROLL = 0.5 -- (seconds a step's sim runs on past it with W held toward the goal (a jump too, until one was
-- made): a step is scored by the best point of that, so building speed on the ground first is worth it. Scored by
-- where it stood 0.15 s later, the search jumped at once and fell a stud short of jump 3's truss)
Squeeze.WIDTH = 8 -- (scripts kept a step)
Squeeze.DEPTH = 14 -- (planning steps at most: DEPTH x DT seconds)
Squeeze.KEEP = 4 -- (scripts that get there, given back at most)
Squeeze.SPAN = 2.2 -- (seconds a squeeze jump is simulated: DEPTH x DT and the fall after)
Squeeze.GUIDES = 4 -- (guides tried at most: straight, then the shortest different threads)
Squeeze.OFFS = { -40, -20, 0, 20, 40 } -- (degrees the camera turns over a step)
Squeeze.SWEEP = 1 / 60 -- (seconds between the camera's angles in a step's turn: the turn is a smooth sweep, never a
-- snap. Live at jump 3 a 45 degree snap against the pole made Roblox push the body out and lose its speed (0.3 - 0.5
-- studs off the sim within 0.1 s); the people who make the jump hug the pole and sweep the camera smoothly)
Squeeze.TAP = 0.03 -- (seconds Space is held)
Squeeze.SAME = 0.15 -- (studs: two scripts ending this close (and both jumped or not) count once)
Squeeze.LATERAL = 0.3 -- (a guide's cost: what is left of it plus this x how far off it; live at jump 3 a body hugging
-- the pole is well off any line, 1.5 kept it on the pad)
Squeeze.TRY_NEAR = 3 -- (studs from a truss face: a script this close is tried with the ending, W into the truss)
Squeeze.GRAB_NEAR = 2 -- (studs: a grab this close to the chosen face counts)
Squeeze.TAIL = 0.25 -- (seconds after the last step: W toward the truss's middle, climbing on)
Squeeze.REFINE_WIDTH, Squeeze.REFINE_DEPTH = 4, 10 -- (a correction's search: narrower, shorter)
-- the key sets as (forward, right) on the camera
Squeeze.KEYS = { W = { 1, 0 }, WA = { 1, -1 }, WD = { 1, 1 }, A = { 0, -1 }, D = { 0, 1 }, SA = { -1, -1 }, SD = { -1, 1 } }
Squeeze.ORDER = { "W", "WA", "WD", "A", "D", "SA", "SD" }

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- a guide: flat points from..to, with .len
function Squeeze.guide(points)
	local g = {}
	for _, p in ipairs(points) do
		local q = flat(p)
		if #g == 0 or (q - g[#g]).Magnitude > 1e-3 then g[#g + 1] = q end
	end
	local len = 0
	for i = 1, #g - 1 do len = len + (g[i + 1] - g[i]).Magnitude end
	g.len = len
	return g
end

-- how far p still is along g: what is left of it from p's nearest point, plus LATERAL x how far off it
function Squeeze.cost(p, g)
	local best, acc = math.huge, 0
	if #g == 1 then return (flat(p) - g[1]).Magnitude end
	for i = 1, #g - 1 do
		local a, b = g[i], g[i + 1]
		local ab = b - a
		local L = ab.Magnitude
		local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
		local u = L > 1e-6 and math.clamp(ap:Dot(ab) / (L * L), 0, 1) or 0
		local c = (g.len - (acc + u * L)) + Squeeze.LATERAL * (ap - ab * u).Magnitude
		if c < best then best = c end
		acc = acc + L
	end
	return best
end

-- (3.41) a live try's score at one frame: how far from the goal, plus 2 x the height short of it; climbing near the
-- goal's face is below every other (higher on the truss = lower). Not the guide's cost: with LATERAL small a point
-- beside the last leg's start looked almost there (live, 3.6 studs from jump 3's truss scored 1.13)
function Squeeze.score(p, q, climbing)
	local goal = q.goal
	local d = (flat(p) - goal.at).Magnitude
	if climbing and goal.climb and d < Squeeze.GRAB_NEAR then
		return -1 - math.max(0, p.Y - goal.y) / 10
	end
	return d + 2 * math.max(0, goal.y - p.Y)
end

-- (3.41) the next live try: a script turned by a smooth random camera offset (a knot every DT, straight between them:
-- never a snap) and its jump moved by a few frames (what comes after moves with it). The keys stay: the move turns
-- with the camera. size 1 = up to NUDGE_DEG degrees and NUDGE_JUMP frames
Squeeze.NUDGE_DEG, Squeeze.NUDGE_JUMP = 10, 2
function Squeeze.nudge(script, size, rand)
	rand = rand or math.random
	local knots = {}
	local function knot(i)
		if knots[i] == nil then knots[i] = (rand() * 2 - 1) * Squeeze.NUDGE_DEG * size end
		return knots[i]
	end
	local jt
	for _, sg in ipairs(script) do if sg.jump then jt = sg.t break end end
	local shift = jt and math.floor((rand() * 2 - 1) * Squeeze.NUDGE_JUMP * size + 0.5) / 60 or 0
	local out = {}
	for _, sg in ipairs(script) do
		local c = table.clone(sg)
		local x = sg.t / Squeeze.DT
		local i = math.floor(x)
		local a = math.rad(knot(i) + (knot(i + 1) - knot(i)) * (x - i))
		local rot = CFrame.Angles(0, a, 0)
		if c.face then c.face = rot:VectorToWorldSpace(c.face) end
		if c.move and c.move.Magnitude > 1e-6 then c.move = rot:VectorToWorldSpace(c.move) end
		if jt and sg.t >= jt - 1e-9 then c.t = math.max(0, sg.t + shift)
		elseif jt and sg.t >= jt + shift - 1e-9 then c = nil end -- (before the jump, and now after it)
		if c then out[#out + 1] = c end
	end
	return out
end

-- a climb's goal: of the truss's four faces, the nearest from which the sim climbs onto step.to (a block on the truss's
-- top can stop the head on the others: live, the buffed Wigglecore's jump 3). nil when none does
function Squeeze.trussGoal(step, body, world, slice)
	local tb = step.truss or (step.to.truss and step.to) or nil
	local part = tb and tb.part
	if not part then return nil end
	local ground = body.ground or 3
	local top = step.to.y + ground - 0.5
	local cf, size = part.CFrame, part.Size
	local mid = Vector3.new(cf.Position.X, 0, cf.Position.Z)
	local best, bestD
	for _, ax in ipairs({ { cf.RightVector, size.X }, { -cf.RightVector, size.X }, { cf.LookVector, size.Z }, { -cf.LookVector, size.Z } }) do
		local n = flat(ax[1])
		if n.Magnitude > 1e-6 then
			n = n.Unit
			local at = mid + n * (ax[2] / 2 + 0.55)
			local st = table.clone(body)
			st.pos = Vector3.new(at.X, part.Position.Y - size.Y / 2 + ground + 0.5, at.Z)
			st.vel = Vector3.zero
			st.cf = CFrame.lookAt(Vector3.zero, -n)
			st.onFloor, st.offTime, st.jumping, st.airJumped = false, 0, false, false
			st.state, st.timer, st.climb, st.slopeHold, st.spin = "Freefall", nil, nil, nil, 0
			st.autoRotate = false
			local pts = Sim.run(st, { script = { { t = 0, toward = Vector3.new(mid.X, st.pos.Y, mid.Z), face = -n } } }, world,
				{ time = size.Y / 8 + 1.5, every = 1 / 30, slice = slice })
			local up = false
			for i = 1, #pts do if pts[i].Y >= top then up = true break end end
			local d = (at - flat(step.p)).Magnitude
			if up and (not bestD or d < bestD) then best, bestD = { at = at, n = n }, d end
		end
	end
	if not best then return nil end
	return { at = best.at, n = best.n, mid = mid, y = part.Position.Y - size.Y / 2 + 1, top = top, climb = true }
end

-- the goal: the truss face (a climb) or the landing on step.to
function Squeeze.goal(step, body, world, slice)
	if step.kind == "climb" then return Squeeze.trussGoal(step, body, world, slice) end
	return { at = flat(step.q), y = step.to.y + (body.ground or 3) - 0.5, climb = false }
end

local function seg(t, face, k, jump)
	local right = Vector3.new(-face.Z, 0, face.X)
	local kk = Squeeze.KEYS[k]
	local m = face * kk[1] + right * kk[2]
	return { t = t, face = face, move = m.Magnitude > 1e-6 and m.Unit or nil, jump = jump or nil, key = k, squeeze = true }
end

-- the whole script: the planned steps, then (a climb) W toward the truss's middle
function Squeeze.finish(script, goal)
	local sc = table.clone(script)
	local last = sc[#sc]
	if goal.climb then
		-- (facing the truss: shift lock grabs only what the body faces)
		local tt = (last and last.t or 0) + Squeeze.DT / 2
		local f0 = last and last.face or -goal.n
		local a0, a1 = math.atan2(f0.Z, f0.X), math.atan2(-goal.n.Z, -goal.n.X)
		local da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
		local n = math.max(1, math.ceil(math.abs(da) / math.rad(10))) -- (swept, at most 10 degrees a frame)
		for i = 1, n do
			local ai = a0 + da * i / n
			sc[#sc + 1] = { t = tt + (i - 1) * Squeeze.SWEEP, toward = goal.mid, face = Vector3.new(math.cos(ai), 0, math.sin(ai)), squeeze = true }
		end
	end
	return sc
end

-- did a run get there: grabbed the chosen face and climbed to the top, or landed on step.to
-- (3.41) whether a run's root (the torso's middle) is ever inside a part: never so in the game. The sim's walk skips a
-- part the body starts in, so a turn that left the box a little inside a wall let the search walk through a 1-stud one.
-- Every 2nd point, from i0 on
Squeeze.CORE = Vector3.new(0.4, 0.4, 0.4)
function Squeeze.through(pts, world, i0)
	if not world.overlap then return false end
	for i = i0 or 1, #pts, 2 do
		if world.overlap(CFrame.new(pts[i]), Squeeze.CORE) then return true end
	end
	return #pts > 0 and world.overlap(CFrame.new(pts[#pts]), Squeeze.CORE) == true -- (and where it ends)
end

local function arrived(pts, info, goal, step, final)
	if goal.climb then
		if not (info and info.climbAt and (flat(info.climbAt) - goal.at).Magnitude < Squeeze.GRAB_NEAR) then return false end
		if not final then return true end
		for i = 1, #pts do if pts[i].Y >= goal.top then return true end end
		return false
	end
	for i = 2, #pts do
		local p = pts[i]
		if Floors.inside(step.to, p, 0) and p.Y >= goal.y and p.Y <= goal.y + 1 then return true end
	end
	return false
end

-- the beam search from st (a sim start, clock 0): gives the scripts that got there (best first, each { script, pts,
-- score = -2 }) and the best of the rest, and the sims run
local function beam(st, goal, g, step, world, slice, width, depth, span, face0)
	local nodes = { { script = {}, face = face0, jumped = st.jumping or not st.onFloor, cost = math.huge } }
	local found, sims, t = {}, 0, 0
	local best
	local below = goal.y - 4
	for _ = 1, depth do
		local cand = {}
		for _, node in ipairs(nodes) do
			local a0 = math.atan2(node.face.Z, node.face.X)
			for _, off in ipairs(Squeeze.OFFS) do
				local a = a0 + math.rad(off)
				local f = Vector3.new(math.cos(a), 0, math.sin(a))
				for _, k in ipairs(Squeeze.ORDER) do
					for _, j in ipairs(node.jumped and { false } or { false, true }) do
						local sc = table.clone(node.script)
						-- (the turn swept over the step, a little each frame; Space held for TAP from its start)
						local n = math.max(1, math.floor(Squeeze.DT / Squeeze.SWEEP + 0.5))
						for i = 1, n do
							local ai = a0 + math.rad(off) * i / n
							local tt = t + (i - 1) * Squeeze.SWEEP
							sc[#sc + 1] = seg(tt, Vector3.new(math.cos(ai), 0, math.sin(ai)), k, j and tt < t + Squeeze.TAP - 1e-9)
						end
						local te = t + Squeeze.DT
						local roll = table.clone(sc)
						local fr = goal.climb and -goal.n or nil
						roll[#roll + 1] = { t = te, toward = goal.climb and goal.mid or goal.at, face = fr, squeeze = true,
							jump = (not (node.jumped or j)) or nil }
						local pts, info = Sim.run(table.clone(st), { script = roll }, world,
							{ time = te + Squeeze.ROLL, every = 1 / 60, slice = slice, below = below })
						sims = sims + 1
						if Squeeze.through(pts, world) then info = { cut = true } end -- (dropped below)
						-- (where the step itself ends, and the best point of the roll on)
						local p = pts[#pts]
						local c = math.huge
						for i = 1, #pts do
							if pts.t[i] >= te - 1e-9 then
								local q = pts[i]
								local ci = Squeeze.cost(q, g) + 2 * math.max(0, goal.y - q.Y)
								if ci < c then c = ci end
								if pts.t[i] <= te + 1 / 120 then p = q end
							end
						end
						if c == math.huge then c = Squeeze.cost(p, g) + 2 * math.max(0, goal.y - p.Y) end
						if arrived(pts, info, goal, step, false) or (goal.climb and (flat(p) - goal.at).Magnitude < Squeeze.TRY_NEAR) then
							-- (run on to the end: only a whole move counts; ended the planned way, or the way the roll on went)
							for _, whole in ipairs({ Squeeze.finish(sc, goal), roll }) do
								local wp, wi = Sim.run(table.clone(st), { script = whole }, world, { time = span, every = 1 / 60, slice = slice })
								Squeeze.last, Squeeze.lastT = wp, os.clock() -- (3.43: the blue line while planning)
								sims = sims + 1
								if arrived(wp, wi, goal, step, true) and not Squeeze.through(wp, world) then
									found[#found + 1] = { script = whole, pts = wp, score = -2 }
									if #found >= Squeeze.KEEP then return found, best, sims end
									break
								end
							end
							c = c - 1 -- (a grab that didn't top out still leads)
						end
						-- (cut: fell below the goal; dropped only when the step itself fell that far)
						if not info.cut or pts.t[#pts] >= te then
							cand[#cand + 1] = { script = sc, face = f, jumped = node.jumped or j, cost = c, p = p }
						end
					end
				end
			end
		end
		table.sort(cand, function(x, y) return x.cost < y.cost end)
		nodes = {}
		for _, c in ipairs(cand) do
			local dup = false
			for _, n in ipairs(nodes) do
				if n.jumped == c.jumped and (n.p - c.p).Magnitude < Squeeze.SAME then dup = true break end
			end
			if not dup then nodes[#nodes + 1] = c end
			if #nodes >= width then break end
		end
		if nodes[1] and (not best or nodes[1].cost < best.cost) then best = nodes[1] end
		if #found > 0 or #nodes == 0 then break end -- (found some at this step: the later ones are slower)
		t = t + Squeeze.DT
	end
	return found, best, sims
end

-- the sim start for a squeeze from step.p, facing dir, shift lock on
local function start(step, body, dir)
	local st = table.clone(body)
	st.pos = step.p + Vector3.new(0, body.ground or 3, 0)
	st.vel = Vector3.zero
	st.cf = CFrame.lookAt(Vector3.zero, dir)
	st.onFloor, st.offTime, st.jumping, st.airJumped = true, 0, false, false
	st.state, st.timer, st.climb, st.slopeHold, st.spin = "Running", nil, nil, nil, 0
	st.floorNormal = step.from.normal
	st.autoRotate = false -- (shift lock: the body faces the camera)
	return st
end

Squeeze.TIME = 5

-- the recipes for a squeeze from step.p, best first (KEEP at most; none that got there -> the closest one alone, its
-- score how far it still was); guides = thread recipes (their .points) to follow. nil when there is no goal
function Squeeze.search(step, body, world, slice, span, guides)
	if step.kind ~= "jump" and step.kind ~= "climb" then return nil end
	local goal = Squeeze.goal(step, body, world, slice)
	if not goal then return nil, 0 end
	-- (the guides: straight at the goal, then each different thread line on to the goal, shortest first; the first that
	-- gets there is used: live at jump 3 the straight one and one of three threads did)
	local gs, seen = { Squeeze.guide({ step.p, goal.at }) }, {}
	local more = {}
	for _, r in ipairs(guides or {}) do
		if r.points and #r.points >= 1 then
			local pts, key = { step.p }, {}
			for _, q in ipairs(r.points) do
				pts[#pts + 1] = q
				key[#key + 1] = string.format("%.1f,%.1f", q.X, q.Z)
			end
			key = table.concat(key, " ")
			if not seen[key] then
				seen[key] = true
				pts[#pts + 1] = goal.at
				more[#more + 1] = Squeeze.guide(pts)
			end
		end
	end
	table.sort(more, function(x, y) return x.len < y.len end)
	for i = 1, math.min(#more, Squeeze.GUIDES - 1) do gs[#gs + 1] = more[i] end
	local found, best, sims, st, dir, g = {}, nil, 0, nil, nil, nil
	-- (3.5: no more guides after TIME s of planning: one that can't be made isn't looked at for a minute)
	local till = slice and slice.spent and slice.spent + Squeeze.TIME or nil
	for _, gi in ipairs(gs) do
		if till and slice.spent > till then break end
		local d = (gi[2] and (gi[2] - gi[1]).Magnitude > 1e-6) and (gi[2] - gi[1]).Unit or Vector3.xAxis
		local sti = start(step, body, d)
		local f, b, n = beam(sti, goal, gi, step, world, slice, Squeeze.WIDTH, Squeeze.DEPTH, span, d)
		sims = sims + n
		if not best or (b and b.cost < best.cost) then best, st, dir, g = b, sti, d, gi end
		if #f > 0 then found, st, dir, g = f, sti, d, gi break end
	end
	if not st then return {}, sims end
	local out = {}
	local function recipe(script, pts, score)
		return { name = "squeeze", p = step.p, aim = Vector3.new(goal.at.X, step.to.y, goal.at.Z), dir = dir, run = false,
			technique = true, climb = goal.climb or nil, span = span, script = script, score = score, pts = pts, t0 = 0,
			squeeze = { goal = goal, guide = g } }
	end
	for _, f in ipairs(found) do out[#out + 1] = recipe(f.script, f.pts, f.score) end
	if #out == 0 and best then
		local whole = Squeeze.finish(best.script, goal)
		local pts = Sim.run(table.clone(st), { script = whole }, world, { time = span, every = 1 / 60, slice = slice })
		Squeeze.last, Squeeze.lastT = pts, os.clock() -- (3.43: the blue line while planning)
		out[1] = recipe(whole, pts, best.cost)
	end
	return out, sims
end

-- a correction from st (the character now, part way through squeeze recipe r): the rest planned again from here (t
-- from 0 = now). Gives the script, its score (-2 got there), the squeeze data and the sim's line; nil when none
function Squeeze.refine(r, st, t, step, body, world, slice, span)
	local q = r.squeeze
	if not (q and q.goal and q.guide) then return nil end
	st = table.clone(st)
	st.autoRotate = false
	local face = st.cf and flat(st.cf.LookVector) or Vector3.xAxis
	face = face.Magnitude > 1e-6 and face.Unit or Vector3.xAxis
	local found, best = beam(st, q.goal, q.guide, step, world, slice, Squeeze.REFINE_WIDTH, Squeeze.REFINE_DEPTH, span, face)
	local f = found[1]
	if f then return f.script, f.score, q, f.pts end
	if not best then return nil end
	local whole = Squeeze.finish(best.script, q.goal)
	local pts = Sim.run(table.clone(st), { script = whole }, world, { time = span, every = 1 / 60, slice = slice })
	return whole, best.cost, q, pts
end

return Squeeze
