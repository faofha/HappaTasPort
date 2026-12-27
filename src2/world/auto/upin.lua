-- ================================================================================================
--  AUTO COMPLETE: UP, THEN IN  (TASpectrum world, 3.5): onto a platform right over the one the character stands on (a
--  headhitter: its underside is over the head) or right beside it (the top of a wall from the ledge along it). A running
--  jump hits its head or the side. Players keep the camera still, facing it, and walk back until nothing is over the head,
--  off the edge if they have to, jump there, wait with no keys until they are high enough, and walk in on top of it.
--  Measured on a player's two: S held 0.2 s from a standstill, Space 1.9 studs past the edge (in coyote time), S let go
--  0.04 s later, W from 0.2 s after the jump, landed 0.4 s after it.
--  Every side of the platform is tried in the sim with a few distances and moments, the steadiest ones are kept.
-- ================================================================================================
local Floors = import("world/auto/floors")
local CamPlan = import("world/auto/camplan")
local Air = import("world/auto/airpath")
local Recipes = import("world/auto/recipes")
local Sampler = import("world/auto/sampler")

local UpIn = {}
UpIn.GAP = 1 -- (studs between the two outlines at most)
UpIn.RISE = 2 -- (studs up at least: less is a step)
UpIn.OFF = { 0.75, 1.4, 2.1 } -- (studs from the platform's side the root goes up at: the body is half a stud deep, the head a little more)
UpIn.PAST = 1.9 -- (studs past the edge of the floor Space still jumps: coyote time)
UpIn.INSET = 0.7 -- (studs from the edge the walk back starts, at least)
UpIn.OVER = 0.2 -- (studs higher than needed the keys back in start at, UpIn.LATER s later in the second try)
UpIn.LATER = 0.07
UpIn.LET_GO = 0.035 -- (seconds after the jump the keys out are let go)
UpIn.START = 0.03 -- (seconds a walk takes to get going)
UpIn.KEEP, UpIn.ENOUGH = 4, 3 -- (ways kept, and sure ones after which it stops looking)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- may b be got onto from a like this?
function UpIn.may(a, b, body)
	if a.truss or b.truss or b.onTruss or a.normal.Y < 0.999 or b.normal.Y < 0.999 then return false end
	local rise = b.y - a.y
	return rise > UpIn.RISE and rise <= Sampler.lift(b, body) and Floors.gap(a, b) <= UpIn.GAP
end

-- a recipe: from p (standing) out along -dir for `out` studs (0: straight up from p), up, in along dir to aim. look: the
-- camera's direction, still all the while
function UpIn.recipe(p, dir, out, past, aim, body, b, later, look)
	local ws = math.max(body.walkSpeed or 16, 1e-3)
	local v, g = Air.jump(body)
	local rest = Sampler.rest(b, { p, aim })
	local turn = CamPlan.yawOf(look) - CamPlan.yawOf(dir)
	local tap = out > 0 and UpIn.START + out / ws or 0
	-- (the root has sunk a little by then when it jumps off the edge)
	local sunk = past > 0 and g / 2 * (past / ws) ^ 2 or 0
	local need = math.max(0, b.y + Air.lift(b) + UpIn.OVER - (p.Y + (body.ground or 3) - sunk))
	local up = (v - math.sqrt(math.max(0, v * v - 2 * g * need))) / g + later
	local script = {}
	if out > 0 then
		script[1] = { t = 0, move = -dir, look = look, turn = turn + math.pi, lock = true }
		script[2] = { t = tap, move = -dir, look = look, turn = turn + math.pi, lock = true, tap = true }
		script[3] = { t = tap + UpIn.LET_GO, look = look, lock = true }
	else
		script[1] = { t = 0, look = look, lock = true, tap = true }
	end
	script[#script + 1] = { t = tap + math.max(up, UpIn.LET_GO + 0.01), toward = rest, stop = true, look = look, lock = true }
	return { name = "up", p = p, aim = aim, dir = dir, look = look, run = false, sampled = true, held = true, upin = true, key = 0,
		script = script, span = tap + 2 * v / g + 0.3 }
end

-- the ways to try, the ones nearest to where the character is first
local function ways(step, body, world)
	local a, b = step.from, step.to
	local ground = body.ground or 3
	local here = step.at or step.p or a.c
	local list = {}
	local hv = b.round or b.hv
	for _, s in ipairs({ { b.u, b.hu, b.v, hv }, { -b.u, b.hu, b.v, hv }, { b.v, hv, b.u, b.hu }, { -b.v, hv, b.u, b.hu } }) do
		local out, along = flat(s[1]).Unit, flat(s[3]).Unit
		local seen = {}
		for _, q in ipairs({ here, a.c, b.c }) do
			-- (along b's side, a stud from its ends where it is wide enough)
			local w = math.clamp((q - b.c):Dot(along), -math.max(s[4] - 1, 0), math.max(s[4] - 1, 0))
			local new = true
			for _, o in ipairs(seen) do new = new and math.abs(o - w) > 0.5 end
			if new then
				seen[#seen + 1] = w
				for _, off in ipairs(UpIn.OFF) do
					local c = b.c + along * w + out * (s[2] + off)
					local e = Floors.nearest(a, c, 0)
					local past = flat(c - e)
					local straight = past.Magnitude < 0.3
					-- (off the edge only straight out: the same keys back in)
					if straight or (past.Magnitude <= UpIn.PAST and past.Unit:Dot(out) > 0.99) then
						local p = Vector3.new(c.X, a.y, c.Z)
						if not straight then
							-- (from INSET inside the edge, further in on a floor that has the room)
							p = Floors.nearest(a, e - out * UpIn.INSET, 0)
						end
						-- (room for the body and the head all the way up)
						local tall = b.y - a.y + ground + 1.5
						local size = Vector3.new(1.05, tall, 1.05)
						-- (not out through the platform itself, from its other side)
						local through = not straight and (p - b.c):Dot(out) < -s[2]
						if not through and not (world.overlap and world.overlap(CFrame.lookAt(Vector3.new(c.X, a.y + 0.6 + tall / 2, c.Z), Vector3.new(c.X, a.y + 0.6 + tall / 2, c.Z) - out), size)) then
							list[#list + 1] = { p = p, dir = -out, out = straight and 0 or flat(c - p).Magnitude, past = straight and 0 or past.Magnitude,
								aim = b.c + along * w + out * math.max(s[2] - 1, 0), far = flat(p - here).Magnitude + off / 10 }
						end
					end
				end
			end
		end
	end
	table.sort(list, function(x, y) return x.far < y.far end)
	return list
end

-- the ways up onto step.to that land in the sim, the steadiest first (nil when none), and the sims run
function UpIn.find(step, body, world, slice)
	if not UpIn.may(step.from, step.to, body) then return nil, 0 end
	local hits, sims, sure = {}, 0, 0
	for _, w in ipairs(ways(step, body, world)) do
		for _, later in ipairs({ 0, UpIn.LATER }) do
			local r = UpIn.recipe(w.p, w.dir, w.out, w.past, w.aim, body, step.to, later, w.dir)
			local pts, _, info = Recipes.run(step, r, body, world, slice)
			if not (info and info.blocked) then sims = sims + 1 end
			if pts and not pts.graze then
				local n
				r.pts = pts
				r.steady, r.clear, n = Sampler.steady(step, r, body, world, slice, Sampler.MIN_STEADY)
				sims = sims + n
				if r.steady >= Sampler.MIN_STEADY then
					hits[#hits + 1] = r
					r.order = #hits
					if r.steady >= 1 then sure = sure + 1 end
				end
				break -- (the later one is for when it is too early)
			end
		end
		if sure >= UpIn.ENOUGH then break end
	end
	if #hits == 0 then return nil, sims end
	table.sort(hits, function(x, y)
		if x.steady ~= y.steady then return x.steady > y.steady end
		return x.order < y.order
	end)
	for i = #hits, UpIn.KEEP + 1, -1 do hits[i] = nil end
	return hits, sims
end

-- the same recipe with the camera another way: key 0 = facing the platform (S out, W in), 1 = D in, -1 = A in, 2 = turned
-- round (W out, S in)
function UpIn.facing(r, key)
	local r2 = table.clone(r)
	local by = (key - (r.key or 0)) * math.pi / 2
	local look = CamPlan.dir(CamPlan.yawOf(r.look) + by)
	r2.script = {}
	for i, sg in ipairs(r.script) do
		local s2 = table.clone(sg)
		s2.look = look
		if s2.turn then s2.turn = s2.turn + by end
		r2.script[i] = s2
	end
	r2.key, r2.look = key, look
	r2.tight, r2.keys, r2.turned = nil, nil, nil
	return r2
end

Recipes.upin = UpIn

return UpIn
