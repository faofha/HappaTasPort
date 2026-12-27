-- ================================================================================================
--  AUTO COMPLETE: STYLE  (TASpectrum world, 3.5): how a finished route is played, as players do it: shift lock stays on,
--  each move and each long walk is made with the key that leaves the camera the least to turn (D before the others), and
--  the camera is on its way to the next move before the landing. Measured on a player's run up a tower (361 jumps): shift
--  lock 99 % of the time, 122 jumps with D held alone, 24 with A, 16 with W, the camera turned 26 degrees over a jump
--  (median). The moves stay the planner's: every change is run in the sim first, and left out when the move misses with
--  it or gets tighter.
-- ================================================================================================
local CamPlan = import("world/auto/camplan")
local Recipes = import("world/auto/recipes")
local Sampler = import("world/auto/sampler")
local UpIn = import("world/auto/upin")

local Style = {}
-- (the keys a walk may be made with: 1 = D, 0 = W, -1 = A, halves with W: the camera so many quarter turns beside the way.
-- What a key costs, in degrees of camera turn: a player's share of each)
Style.WALK_KEYS = { 1, 0, 0.5, -0.5, -1 }
Style.COST = { [1] = 0, [0] = 10, [0.5] = 15, [-0.5] = 25, [-1] = 30 }
Style.UP_COST = { [0] = 0, [2] = 30, [1] = 20, [-1] = 35 } -- (3.5: up, then in: facing it, turned round, D or A in)
Style.ROOM, Style.ROOM_STEP, Style.TOUCH = 2.4, 0.2, 0.5 -- (studs behind a takeoff looked at for a run-up (Drive.RUNUP and a little), a step of that)
Style.WALK = 7 -- (studs: a walk this long has a way to look of its own, a shorter one is made looking at the next move)
Style.EARLY = { 0.35, 0.2 } -- (seconds before a landing the camera starts turning to the next move: the first that still lands)
Style.TURN_MIN = math.rad(2) -- (less than this needs no turn)
Style.BEND = math.rad(20) -- (a way that turns less goes round nothing: either side may face it)
Style.STEADY = 0.05 -- (a sampled jump may be this much less steady with another key)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function apart(a, b) return math.abs((b - a + math.pi) % (2 * math.pi) - math.pi) end

-- what the camera of a recipe is: "plain" (only walking, and Space: free), "climb" (up a truss or a ladder, facing it),
-- "steered" (along its path), nil: planned
local function kindOf(r)
	if r.squeeze or r.hop then return nil end
	if r.upin then return "up" end
	if r.steered and not r.free then return "steered" end
	if r.technique then return nil end
	local kind = "plain"
	for _, sg in ipairs(r.script or {}) do
		if sg.face or sg.cam or sg.path or sg.hop or sg.drop or sg.look then return nil end
		if sg.toward then kind = "climb" end
	end
	return kind
end

-- where the camera looks at the end of a path, one key held
local function endYaw(path, key) return CamPlan.yawOf(path[#path] - path[#path - 1]) + key * math.pi / 2 end

-- r in shift lock with one key held (1, 0, -1: Style.COST), the camera beside its way
function Style.held(r, key)
	if r.upin then return UpIn.facing(r, key) end
	local r2, turn = table.clone(r), key * math.pi / 2
	r2.script = {}
	for i, sg in ipairs(r.script) do
		r2.script[i] = table.clone(sg)
		if sg.path then r2.script[i].side = key else r2.script[i].lock, r2.script[i].turn = true, turn end
	end
	r2.key, r2.look = key, CamPlan.dir(CamPlan.yawOf(r.dir) + turn)
	if r.steered then r2.side, r2.lock = key, key ~= 0 or nil else r2.held = true end
	r2.tight, r2.keys, r2.turned = nil, nil, nil
	return r2
end

-- the line of a recipe run in the sim: nil when it misses, or brushes along a damage brick on its way
local function lineOf(step, r, body, world, slice)
	local pts = Recipes.run(step, r, body, world, slice)
	return pts and not pts.graze and pts or nil
end

-- the same, run in the sim (once for each recipe and key): nil when it misses, or is tight where r isn't. A thread whose
-- camera is planned (`cam`) and faces the way only gets the shift lock
local function tried(step, r, key, body, world, slice)
	r.keys = r.keys or {}
	local r2 = r.keys[key]
	if r2 == nil then
		if (r.steered and key == r.side) or (r.upin and key == r.key) then
			r2 = r
		else
			r2 = Style.held(r, key)
			if r.script[1].cam then r2.look, r2.held = r.look, nil end
			if key == 0 and not r.climb and not r.steered then
				r2.tight = r.tight -- (W: the way the planner's sim ran it)
			else
				r2.line = lineOf(step, r2, body, world, slice)
				if not r2.line or (Recipes.tight(step, r2, body, world, slice) and not Recipes.tight(step, r, body, world, slice)) then
					r2 = false
				elseif r.sampled then
					r2.steady = Sampler.steady(step, r2, body, world, slice, r.steady - Style.STEADY)
					if r2.steady < r.steady - Style.STEADY then r2 = false end
				end
			end
		end
		r.keys[key] = r2
	end
	return r2 or nil
end

-- the ways a recipe can be made: { key, cost, first, last (where the camera looks at its start and its end) }
local function options(r)
	local kind = kindOf(r)
	local out = {}
	if kind == "plain" or kind == "climb" then
		for _, key in ipairs(kind == "climb" and { 0 } or { 1, 0, -1 }) do
			local y = CamPlan.yawOf(r.dir) + key * math.pi / 2
			out[#out + 1] = { key = key, cost = Style.COST[key], first = y, last = y }
		end
		return out
	end
	if kind == "up" then
		-- (S out and W in, or turned round, or sideways)
		for _, key in ipairs({ 0, 2, 1, -1 }) do
			local y = CamPlan.yawOf(r.look) + (key - r.key) * math.pi / 2
			out[#out + 1] = { key = key, cost = Style.UP_COST[key], first = y, last = y }
		end
		return out
	end
	local a, z = r.script[1], r.script[#r.script]
	if r.fine then
		-- (world/auto/tight: planned to the hundredth of a second, as it is. Of several legs: to where the last one ends)
		local e = r.legs and r.legs[#r.legs]
		if e then z = e.script[#e.script] end
		return { { cost = 0, first = CamPlan.steerYaw(a.path, a.side), last = z.path and endYaw(z.path, z.side) or CamPlan.yawOf(z.face or r.look) } }
	end
	if kind == "steered" then
		-- (facing what it goes round: D round the right, A round the left)
		local path = a.path
		local round = apart(CamPlan.yawOf(path[2] - path[1]), endYaw(path, 0)) > Style.BEND
		local inner = round and Recipes.bendsLeft(r.points) and -1 or 1
		for _, key in ipairs(round and { inner, 0 } or { 1, 0, -1 }) do
			out[#out + 1] = { key = key, cost = key == inner and 0 or Style.COST[key], first = CamPlan.steerYaw(path, key), last = endYaw(path, key) }
		end
		return out
	end
	local first = CamPlan.yawOf(a.face or r.look or r.dir)
	local last = z.path and endYaw(z.path, z.side) or z.face and CamPlan.yawOf(z.face) or first
	if a.cam then first, last = a.cam.start, CamPlan.yaw(z.cam or a.cam, math.huge) end
	return { { cost = 0, first = first, last = last } }
end

-- the options for the moves and walks (nodes) that turn the camera the least from yaw on: node.pick; not the bad ones
local function choose(nodes, yaw)
	local row = { { cost = 0, last = yaw } }
	for _, n in ipairs(nodes) do
		local after = {}
		for _, o in ipairs(n.options) do
			if not o.bad then
				local best, from = math.huge, nil
				for _, p in ipairs(row) do
					local c = p.cost + (p.last and math.deg(apart(p.last, o.first)) or 0)
					if c < best then best, from = c, p end
				end
				after[#after + 1] = { cost = best + o.cost, last = o.last, option = o, from = from }
			end
		end
		row = after
	end
	local best = row[1]
	for _, p in ipairs(row) do if p.cost < best.cost then best = p end end
	for i = #nodes, 1, -1 do nodes[i].pick, best = best.option, best.from end
end

-- the recipe with the camera turning to yaw before the landing, the keys still going its way (nil when it doesn't land
-- like that). T: how long the move takes
local function turned(step, r, yaw, T, body, world, slice)
	local id = math.floor(math.deg(yaw) + 0.5) % 360
	r.turned = r.turned or {}
	local r2 = r.turned[id]
	if r2 == nil then
		r2 = false
		local z = r.script[#r.script]
		local from = z.t + (z.tap and 0.1 or 1e-3)
		for _, early in ipairs(Style.EARLY) do
			local s2 = { t = math.max(from, T - early), look = CamPlan.dir(yaw), lock = true, turn = z.turn, move = z.move,
				toward = z.toward, stop = z.stop }
			if z.path then s2.toward, s2.stop = z.path[#z.path], true end
			local r3 = table.clone(r)
			r3.script = table.clone(r.script)
			r3.script[#r3.script + 1], r3.tight, r3.turned = s2, nil, nil
			r3.line = s2.t < T and lineOf(step, r3, body, world, slice) or nil
			if r3.line and not (Recipes.tight(step, r3, body, world, slice) and not Recipes.tight(step, r, body, world, slice)) then r2 = r3 break end
		end
		r.turned[id] = r2
	end
	return r2 or nil
end

-- the studs of run-up behind the takeoff there is room for, the body facing the camera (nil: enough). Live a platform with a
-- wall on its end had half a stud for a body facing along it and none side on: it pushed against the wall till it gave up
local function runRoom(r, body, world)
	if not (r.run and r.look and r.dir and world and world.overlap) then return nil end
	local box, lift = body.box or Vector3.new(2, 2, 1), Vector3.new(0, body.ground or 3, 0)
	local size = Vector3.new(box.X - 0.1, box.Y - 0.5, box.Z - 0.1)
	local look = flat(r.look)
	local function free(d)
		local at = r.p + lift - r.dir * d
		return not world.overlap(CFrame.lookAt(at, at + look), size)
	end
	-- (from the first free spot at the takeoff or up to TOUCH before it: turned a little it touches the wall there already;
	-- none: it slides along something, and has all the room)
	local from = nil
	for i = 0, 5 do if free(-Style.TOUCH * i / 5) then from = -Style.TOUCH * i / 5 break end end
	if not from then return nil end
	local d = from
	while d < Style.ROOM do
		d = d + Style.ROOM_STEP
		if not free(d) then return math.max(0, d - Style.ROOM_STEP) end
	end
	return nil
end

-- changes the route's steps (Route.run's copies) to how they are played; yaw: where the camera looks at the start (or nil).
-- steps.locked: shift lock stays on all the way; a long walk (step.walkTurn): the camera so far beside its way
function Style.route(steps, body, world, slice, yaw)
	local nodes = {}
	for _, st in ipairs(steps) do
		local r = st.kind ~= "walk" and st.recipes and st.recipes[st.index or 1] or nil
		local from, to = st.at or st.p, r and r.p or (st.kind == "walk" and st.q or st.p)
		if from and flat(to - from).Magnitude >= Style.WALK then
			local n = { step = st, options = {} }
			for _, key in ipairs(Style.WALK_KEYS) do
				local y = CamPlan.yawOf(to - from) + key * math.pi / 2
				n.options[#n.options + 1] = { key = key, cost = Style.COST[key], first = y, last = y }
			end
			nodes[#nodes + 1] = n
		end
		if r then nodes[#nodes + 1] = { step = st, rec = r, options = options(r) } end
	end
	local again
	repeat
		again = false
		choose(nodes, yaw)
		for _, n in ipairs(nodes) do
			local o = n.pick
			if n.rec and o.key and #n.options > 1 and not tried(n.step, n.rec, o.key, body, world, slice) then o.bad, again = true, true end
		end
	until not again
	for i, n in ipairs(nodes) do
		local st, o = n.step, n.pick
		if not n.rec then
			st.walkTurn = o.key * math.pi / 2
		else
			local a = n.rec.script[1]
			local r = (o.key or a.cam and not (a.side or a.face)) and tried(st, n.rec, o.key or 0, body, world, slice) or n.rec
			local nx = nodes[i + 1]
			local T = r.line and r.line.t[#r.line] or st.time or 0
			if nx and not r.fine and (r.held and not r.climb or r.script[#r.script].path) and apart(o.last, nx.pick.first) > Style.TURN_MIN then
				r = turned(st, r, nx.pick.first, T, body, world, slice) or r
			end
			local room = runRoom(r, body, world)
			if room then r = table.clone(r); r.runup = room end
			if r ~= n.rec then
				st.recipes = table.clone(st.recipes)
				st.recipes[st.index or 1], st.script = r, r.script
				if r.line then st.points = r.line end
			end
		end
	end
	steps.locked = true
end

Style.options = options -- (tests)

return Style
