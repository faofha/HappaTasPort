-- ================================================================================================
--  AUTO COMPLETE: DANGER  (TASpectrum world, 3.33): parts that kill. Two kinds: killers (parts the character died on
--  during a run, remembered for the session) and suspects (a name or attribute that looks deadly: kill, lava, spike,
--  ...). The planner never lands on or walks through a killer; suspects are avoided while another way exists.
--  Danger.touching lists the parts around the character's body when it died (a box from below its feet to its head).
--  A third kind (3.5): the EToH kit's damage bricks say what a touch costs (Danger.damage): floors with a price.
-- ================================================================================================
local Air = import("world/auto/airpath")
local Flyer = import("world/auto/flyer")

local Danger = {}
Danger.__index = Danger

Danger.WORDS = { "kill", "lava", "death", "deadly", "damage", "spike", "laser", "void", "acid", "toxic", "hurt",
	"poison", "hazard" }
Danger.ATTRS = { "Kill", "Hazard", "DamageType", "Damage", "Deadly" }

-- (3.5) what a touch of the EToH kit's damage bricks costs (its CharacterManager's table). Live in Tower of True Skill:
-- landing on one costs it once, standing and walking on it nothing more, sliding along one several times a second
Danger.KIT = { kills = 5, double = 10, ouch = 20, instakills = math.huge }
Danger.CONFIG = "DamageBrickConfiguration"

-- the health a touch of part costs: math.huge for one that kills, 0 for one switched off or that heals, nil when it isn't
-- one of the kit's damage bricks
function Danger.damage(part)
	if #part:GetChildren() == 0 then return nil end
	local cfg = part:FindFirstChild(Danger.CONFIG)
	local kind = cfg and cfg:GetAttribute("Type") or nil
	local cost = kind and Danger.KIT[kind] or nil
	if kind == "custom" then cost = tonumber(cfg:GetAttribute("Damage")) or 0 end
	if not cost then
		-- (older kits: a child named after the kind)
		for name, d in pairs(Danger.KIT) do if part:FindFirstChild(name) then cost = d break end end
	end
	if not cost then return (cfg or part:FindFirstChild("heals")) and 0 or nil end
	return part:GetAttribute("Activated") == false and 0 or cost
end

-- true when a word of WORDS starts a word in name ("KillBrick", "Red_Lava", "spikes"; not "Skill")
local function hasWord(name)
	if type(name) ~= "string" or name == "" then return false end
	local low = string.lower(name)
	for _, w in ipairs(Danger.WORDS) do
		local s = 1
		while true do
			local i = string.find(low, w, s, true)
			if not i then break end
			local before = i > 1 and string.sub(name, i - 1, i - 1) or ""
			if before == "" or not string.match(before, "%a") or string.match(string.sub(name, i, i), "%u") then return true end
			s = i + 1
		end
	end
	return false
end
Danger.hasWord = hasWord

-- a part that looks deadly: its name, its parent's name (a "KillParts" folder) or a hazard attribute
function Danger.suspect(part)
	if hasWord(part.Name) then return true end
	local parent = part.Parent
	if parent and parent ~= workspace and hasWord(parent.Name) then return true end
	for _, a in ipairs(Danger.ATTRS) do
		local ok, v = pcall(part.GetAttribute, part, a)
		if ok and v ~= nil and v ~= false and v ~= 0 then return true end
	end
	return false
end

function Danger.new()
	return setmetatable({ killers = setmetatable({}, { __mode = "k" }) }, Danger)
end

function Danger:mark(part) self.killers[part] = true end
function Danger:isKiller(part) return self.killers[part] == true end

-- the parts in a box around the body (ground: studs from the root down to the feet, and a stud below them: live, a kill
-- part killed on the first touch with the root still 0.8 studs high), the character's own excluded
function Danger.touching(model, hrp, ground)
	local pos = hrp.Position
	local lo, hi = pos.Y - (ground or 3) - 1, pos.Y + 2
	local o = OverlapParams.new()
	o.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { model }
	if workspace.CurrentCamera then ex[#ex + 1] = workspace.CurrentCamera end
	o.FilterDescendantsInstances = ex
	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInBox(CFrame.new(pos.X, (lo + hi) / 2, pos.Z), Vector3.new(3, hi - lo, 3), o)
	end)
	local out = {}
	if ok and parts then
		for _, p in ipairs(parts) do
			if p:IsA("BasePart") and not p:IsA("Terrain") and p.Name ~= "HappaTASIgnore" then out[#out + 1] = p end
		end
	end
	return out
end

-- does the body, its root at any of pts (Vector3, false skipped), touch one of hazards? (half a body width around,
-- from the head down to the feet: ground studs under the root)
function Danger.hits(hazards, pts, ground)
	if not hazards or #hazards == 0 then return false end
	local g = ground or 3
	for _, h in ipairs(hazards) do
		if h.Parent then
			local cf, half = h.CFrame, h.Size / 2
			for _, pt in ipairs(pts) do
				if pt then
					local l = cf:PointToObjectSpace(pt)
					if math.abs(l.X) <= half.X + 1 and math.abs(l.Z) <= half.Z + 1 and l.Y >= -half.Y - 2 and l.Y <= half.Y + g + 0.1 then
						return true
					end
				end
			end
		end
	end
	return false
end

-- (3.5) the first of `harms` (parts) the body touches with its root at any of pts (pts.f: the way it faces there), or comes
-- so near that it may in the game; nil when none. own1, own2: the bricks jumped off and landed on: only their sides count
Danger.GRAZE, Danger.OWN = Flyer.GRAZE, Flyer.OWN
function Danger.grazes(harms, pts, ground, own1, own2)
	return Danger.along(harms, pts, ground, own1, own2, function(h) return h end)
end

-- (3.5) the health a jump's line (pts, pts.t: seconds) loses at them: a brick hurts when it is touched, and again every
-- HIT_EVERY s that it still is, SWING_EVERY s where only a swinging arm or leg gets there; nil when it touches none
Danger.HIT_EVERY, Danger.SWING_EVERY = 0.15, 0.3
-- (how far arms and legs swing from the root while it runs, jumps and falls: studs to either side, ahead, behind, lowest,
-- highest. Measured live on an R6 body, a little more than the farthest: they may touch what is there, not surely)
Danger.SWING = { { 2.2, 1.6, 0.8, -1.2, 2.4 }, { 1.2, 1.5, 2, -2.5, -0.7 } }
function Danger.cost(harms, pts, ground, own1, own2)
	local sum, last, was = 0, nil, nil
	Danger.along(harms, pts, ground, own1, own2, function(h, i, swung)
		local t = pts.t and pts.t[i] or 0
		if h ~= was or t - last >= (swung and Danger.SWING_EVERY or Danger.HIT_EVERY) - 1e-9 then
			was, last = h, t
			local d = Danger.damage(h)
			sum = sum + (d and d < math.huge and d or 0)
		end
	end, true)
	return sum > 0 and sum or nil
end

-- (3.5) the health the walk from a to b (floor points) may lose to the damage bricks beside it, turning round at b too:
-- arms and legs swing out to BRUSH studs all round; a hit for each brick, another every BRUSH_STEP studs along it. 0: none.
-- own1, own2: the floors it walks on
Danger.BRUSH, Danger.BRUSH_STEP = 2.1, 4.8
function Danger.brush(harms, a, b, ground, own1, own2)
	local g, sum = ground or 3, 0
	local way = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local n = math.max(1, math.ceil(way.Magnitude * 2))
	for _, h in ipairs(harms or {}) do
		local d = h ~= own1 and h ~= own2 and Danger.damage(h) or 0
		local s = d > 0 and d < math.huge and Air.solidOf(h) or nil
		if s and not s.cf then
			local first, last = nil, nil
			for i = 0, n do
				local k = i / n
				local x, y, z = a.X + way.X * k - s.x, a.Y + (b.Y - a.Y) * k + g, a.Z + way.Z * k - s.z
				local far
				if s.r then
					far = math.sqrt(x * x + z * z) - s.r
				else
					local u, v = math.max(0, math.abs(x * s.ux + z * s.uz) - s.hu), math.max(0, math.abs(z * s.ux - x * s.uz) - s.hv)
					far = math.sqrt(u * u + v * v)
				end
				if far < Danger.BRUSH and y - 2.5 < s.y1 and y + 1.5 > s.y0 then first, last = first or k, k end
			end
			if first then sum = sum + d * math.max(1, math.ceil((last - first) * way.Magnitude / Danger.BRUSH_STEP - 0.2)) end
		end
	end
	return sum
end

-- does a swinging limb get to a solid from the root at pt, facing (fx, fz)?
local function swings(s, pt, fx, fz)
	for _, b in ipairs(Danger.SWING) do
		local k = (b[2] - b[3]) / 2
		if pt.Y + b[4] < s.y1 and pt.Y + b[5] > s.y0
			and Flyer.wayOut(s, pt.X + fx * k, pt.Z + fz * k, fx, fz, b[1], (b[2] + b[3]) / 2) then return true end
	end
	return false
end

-- on(part, i) for every point i at which the body touches one of harms, a part after the other; what it returns ends it.
-- swing: on(part, i, true) too where only a swinging limb may
function Danger.along(harms, pts, ground, own1, own2, on, swing)
	local g, G = ground or 3, Danger.GRAZE
	for _, h in ipairs(harms or {}) do
		local s = Air.solidOf(h)
		local own = h == own1 or h == own2
		local y0, y1 = s.y0, s.y1
		if s.cf then y0, y1 = s.cf.Position.Y - s.reach, s.cf.Position.Y + s.reach end
		local hi, lo = y1 + g + (own and -Danger.OWN or 0.1), y0 - Flyer.ARM_HIGH
		for i, pt in ipairs(pts) do
			if pt and pt.Y > lo and pt.Y < hi then
				local f = pts.f and pts.f[i]
				local fx, fz = 0, 0
				if f then
					local m = math.sqrt(f.X * f.X + f.Z * f.Z)
					if m > 1e-3 then fx, fz = f.X / m, f.Z / m end
				end
				-- (facing unknown: as wide as it is either way)
				local deep = 0.5
				if fx == 0 and fz == 0 then fz, deep = 1, 1 end
				if s.cf then
					-- (a tilted one: the body's heights one by one)
					for y = -g + 0.5, 2, 0.5 do
						local l = s.cf:PointToObjectSpace(pt + Vector3.new(0, y, 0))
						local e = Vector3.new(math.max(0, math.abs(l.X) - s.half.X), math.max(0, math.abs(l.Y) - s.half.Y), math.max(0, math.abs(l.Z) - s.half.Z))
						if e.Magnitude < 1 + G and not (own and pt.Y + y > y1) then
							local r = on(h, i)
							if r ~= nil then return r end
							break
						end
					end
				elseif (pt.Y > y0 - 2 and Flyer.wayOut(s, pt.X, pt.Z, fx, fz, 1 + G, deep + G))
					or (deep < 1 and pt.Y - Flyer.ARM_LOW < y1 and Flyer.wayOut(s, pt.X, pt.Z, fx, fz, Flyer.ARM, Flyer.ARM_DEEP)) then
					local r = on(h, i) -- (the body, or an arm)
					if r ~= nil then return r end
				elseif swing and deep < 1 and swings(s, pt, fx, fz) then
					local r = on(h, i, true)
					if r ~= nil then return r end
				end
			end
		end
	end
	return nil
end

-- the root's points along a walk from a to b (floor points), one a stud
function Danger.walkPoints(a, b, ground)
	local up = Vector3.new(0, ground or 3, 0)
	local n = math.max(1, math.ceil((b - a).Magnitude))
	local pts = {}
	for i = 0, n do pts[#pts + 1] = a + (b - a) * (i / n) + up end
	return pts
end

return Danger
