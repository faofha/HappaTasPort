-- ================================================================================================
--  AUTO COMPLETE: WRAPSENSE  (TASpectrum world, 3.43): knows before any sim whether a jump or fall is straight, goes
--  round something (a wraparound) or can't be made. Rays are cast along the move's arc, cut into two straight pieces
--  (takeoff -> the top of the jump -> landing; a fall: takeoff -> landing), at the feet and at the root, through the
--  middle of the body and its two sides:
--    nothing hit                       "clear"
--    only the landing's own side       "ledge" (rising onto it from under its edge: the plain recipes' late / back takeoffs)
--    something else, the straight line is blocked but a takeoff and landing moved along the edges (Recipes.SIDES) is
--      clear                           "side"
--    something else, and going round it on the shorter side (3.5: from the takeoff and to the landing nearest its corners,
--      the body side on where shift lock may be used) is no longer than a running jump flies
--                                      "wrap" (blocker, side: +1 / -1 along the move's left)
--    something else, too wide to go round in one jump
--                                      "blocked"
--  The pieces lie under the real arc (it bulges up), so a hit can be a part the jump clears: the route still runs one plain
--  sim before it believes a "wrap" or "blocked".
--  WrapSense.check(step, body, world, reach) -> { kind, blocker?, side?, detour? (studs round the blocker's shorter side) }
-- ================================================================================================
local Floors = import("world/auto/floors")
local Sim = import("world/trajectory/sim")

local WrapSense = {}
WrapSense.LIFT = 0.3 -- (studs over the feet the low rays go: a floor's top isn't a hit)
WrapSense.SIDE = 0.15 -- (studs past the body's half width the side rays go)
WrapSense.LEDGE = 1.5 -- (studs the landing must be higher for its own side to be a ledge, not a miss)
WrapSense.SLACK = 1 -- (studs a way round may be longer than a running jump flies: as Recipes.wraps)
WrapSense.SIDES = { 1.5, -1.5, 3, -3 } -- (studs along the edges the takeoff and landing are moved to look for a clear line)
WrapSense.EDGE = 1 -- (studs the moved takeoff and landing stay inside their floors: Moves.EDGE)

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the arc's corner points for a move from p to q (feet heights): takeoff, the top (a jump that rises first), landing
function WrapSense.arc(p, q, body, jump)
	if not jump then return { p, q } end
	local v = (body.jumpSpeed or 50) * Sim.JUMP_SCALE
	local g = body.gravity or 196.2
	local rise = q.Y - p.Y
	local disc = v * v - 2 * g * rise
	if disc < 0 then return { p, q } end
	local t = (v + math.sqrt(disc)) / g -- (the flight's time: up and down to the landing's height)
	local tu = math.min(v / g, t)
	local d = flat(q - p)
	local top = p + d * (tu / t) + Vector3.new(0, v * tu - g * tu * tu / 2, 0)
	return { p, top, q }
end

-- the parts the rays along the arc meet (each once), in the order met; the arc's points at feet height
local function hits(world, pts, body, perp)
	local found, seen = {}, {}
	local ground = body.ground or 3
	local half = (body.box or Vector3.new(2, 2, 1)).X / 2 + WrapSense.SIDE
	for _, up in ipairs({ WrapSense.LIFT, ground }) do
		for _, side in ipairs({ 0, half, -half }) do
			local off = Vector3.new(0, up, 0) + perp * side
			for i = 1, #pts - 1 do
				local a, b = pts[i] + off, pts[i + 1] + off
				local h = world.ray(a, b - a, 0)
				if h and h.part and not seen[h.part] then
					seen[h.part] = true
					found[#found + 1] = h.part
				end
			end
		end
	end
	return found
end

-- how far a part reaches to each side of the line from p along dir (flat, studs), and where along it
local function reachOf(part, p, dir, perp)
	local cf, s = part.CFrame, part.Size / 2
	local left, right, lo, hi = -math.huge, -math.huge, math.huge, -math.huge
	for _, x in ipairs({ -1, 1 }) do
		for _, y in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				local c = flat(cf:PointToWorldSpace(Vector3.new(s.X * x, s.Y * y, s.Z * z)) - p)
				local across, along = c:Dot(perp), c:Dot(dir)
				left, right = math.max(left, across), math.max(right, -across)
				lo, hi = math.min(lo, along), math.max(hi, along)
			end
		end
	end
	return left, right, lo, hi
end

-- the length of the way round the blocker's side: past its two corners, `across` the line p .. q and lo .. hi along it, from
-- the takeoff on a and to the landing on b nearest them (3.5: before, from p and to q, both in the middle: a wall as wide as
-- the platforms looked too wide, where a player goes round it from the platform's corner)
local function detour(a, b, p, q, across, lo, hi)
	local d = flat(q - p)
	local dist = d.Magnitude
	local c1 = p + d.Unit * math.clamp(lo, 0, dist) + across
	local c2 = p + d.Unit * math.clamp(hi, 0, dist) + across
	return flat(c1 - Floors.nearest(a, c1, WrapSense.EDGE)).Magnitude + flat(c2 - c1).Magnitude
		+ flat(Floors.nearest(b, c2, WrapSense.EDGE) - c2).Magnitude
end

-- (reach: the studs the move flies at most, Moves.reach / Moves.fallReach)
function WrapSense.check(step, body, world, reach)
	local a, b = step.from, step.to
	local p, q = step.p, step.q
	if not (world and world.ray and p and q) then return { kind = "clear" } end
	local d = flat(q - p)
	if d.Magnitude < 1e-3 then return { kind = "clear" } end
	local dir = d.Unit
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local jump = step.kind == "jump"
	local found = hits(world, WrapSense.arc(p, q, body, jump), body, perp)
	local other, ledge = nil, false
	for _, part in ipairs(found) do
		if part == b.part then
			ledge = true
		elseif part ~= a.part then
			other = other or part
		end
	end
	if not other then
		if ledge and q.Y - p.Y >= WrapSense.LEDGE then return { kind = "ledge" } end
		return { kind = "clear" }
	end
	-- (the takeoff and landing moved along their edges: a clear line there is a plain jump, not a wrap)
	for _, k in ipairs(WrapSense.SIDES) do
		local p2 = Floors.nearest(a, p + perp * k, WrapSense.EDGE)
		local q2 = Floors.nearest(b, p2 + (q - p), WrapSense.EDGE)
		local d2 = flat(q2 - p2)
		if d2.Magnitude > 1e-3 then
			local perp2 = Vector3.new(-d2.Unit.Z, 0, d2.Unit.X)
			local clear = true
			for _, part in ipairs(hits(world, WrapSense.arc(p2, q2, body, jump), body, perp2)) do
				if part ~= a.part and part ~= b.part then clear = false break end
			end
			if clear then return { kind = "side", blocker = other } end
		end
	end
	-- (round it: the shorter side, out past its reach by the body's half width and a little)
	-- (3.5: side on (shift lock) it is 1 stud wide; a long jump's takeoff and landing are at the edges: 2 studs longer)
	local box = body.box or Vector3.new(2, 2, 1)
	local half = (step.noLock and box.X or box.Z) / 2 + 0.1
	local left, right, lo, hi = reachOf(other, p, dir, perp)
	local lenL = detour(a, b, p, q, perp * (math.max(0, left) + half), lo, hi)
	local lenR = detour(a, b, p, q, -perp * (math.max(0, right) + half), lo, hi)
	local side, len = 1, lenL
	if lenR < lenL then side, len = -1, lenR end
	if len <= (reach or math.huge) + WrapSense.SLACK + (step.long and 2 * WrapSense.EDGE or 0) then
		return { kind = "wrap", blocker = other, side = side, detour = len }
	end
	return { kind = "blocked", blocker = other, detour = len }
end

return WrapSense
