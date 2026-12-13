-- ================================================================================================
--  TRAJECTORY BEAT BLOCKS  (3.18): the kit's beat blocks for the trajectory. A group's blocks take turns being solid
--  (Visual/BeatBlock: toggle(k), wait Interval - IndicatorInterval, the next group's indicator, wait IndicatorInterval),
--  so the line needs which group is on at each time ahead. Worked out from the kit objects' own beat while they drive
--  the blocks (beatAt on the frame's TAS time), else from the last switch seen (on the kit clock: the kit's loop waits on
--  it). A block is met at its real size: the indicator shows the next group smaller (3 x 3 x 3) for the last half second,
--  just when the line needs it. Pure maths against the blocks' boxes (no queries): a box turned any way, a ray or a box
--  moving along a line; a start already inside a block doesn't hit it (Roblox's casts don't either).
--  Independent of Sync Kit Objects (they follow Sync Client Objects, often off).
-- ================================================================================================
local Env = import("platform/env")
local Beats = {}
Beats.__index = Beats
local INF = math.huge

local function attr(inst, name, def)
	local v = inst:GetAttribute(name)
	if v == nil then return def end
	return v
end

local function confOf(cfg)
	local indicator = attr(cfg, "Indicator", true)
	return {
		indicator = indicator,
		indSize = attr(cfg, "IndicatorSize", Vector3.new(3, 3, 3)),
		indMul = attr(cfg, "IndicatorScaleMultiplier", 1),
		onCC = attr(cfg, "OnCanCollide", true), offCC = attr(cfg, "OffCanCollide", false),
		onTr = attr(cfg, "OnTransparency", 1), offTr = attr(cfg, "OffTransparency", 0.5),
		interval = attr(cfg, "Interval", 1), indInterval = indicator and attr(cfg, "IndicatorInterval", 0.5) or 0,
	}
end

-- the length of one beat (the kit's loop: the two waits)
local function beatLen(c)
	local ii = math.max(c.indInterval, 0)
	local len = math.max(c.interval - ii, 0) + ii
	return math.max(len, 1e-3)
end

local Group = {}
Group.__index = Group

-- the group on at `dt` seconds of game time ahead (nil: not known yet, the blocks as they are)
function Group:activeAt(dt)
	local ko = self.tracker.ko
	local cur = ko and ko.cur
	local len = beatLen(self.conf)
	if cur and cur.on then
		return math.floor((cur.t + dt) / len) % self.n + 1
	end
	if not self.at then return nil end
	local k = math.floor((self.tracker.now() + dt - self.at) / len)
	return (self.on - 1 + k) % self.n + 1
end

-- the blocks solid at dt: { part, cf, half } (their real size)
function Group:solidAt(dt)
	local act = self:activeAt(dt)
	local out = {}
	local c = self.conf
	for num, list in pairs(self.groups) do
		for _, p in ipairs(list) do
			local solid
			if act == nil then solid = p.CanCollide else solid = (num == act) and c.onCC or c.offCC end
			if solid then out[#out + 1] = p end
		end
	end
	return out
end

-- does the indicator show on part p now (the kit's displayNext: its size or the scaled one)
local function looksLikeIndicator(c, p, real)
	if not c.indicator then return false end
	if c.indMul ~= 1 then return real and (p.Size - real * c.indMul).Magnitude < 1e-3 end
	return (p.Size - c.indSize).Magnitude < 1e-3 and not (real and (real - c.indSize).Magnitude < 1e-3)
end

-- a change on one of the group's blocks: a switch is when another group became the solid one
function Group:changed(p)
	local c = self.conf
	if not looksLikeIndicator(c, p, self.size[p]) then self.size[p] = p.Size end
	if c.onCC == c.offCC and c.onTr == c.offTr then return end
	for num, list in pairs(self.groups) do
		local q = list[1]
		if q and q.CanCollide == c.onCC and math.abs(q.Transparency - c.onTr) < 1e-3 then
			if num ~= self.on then self.on, self.at = num, self.tracker.now() end
			return
		end
	end
end

-- E: the engine; now: the kit's clock (tests give their own)
function Beats.new(E, now)
	local self = setmetatable({ E = E, list = {}, of = {}, scanned = false, ko = E.kitObjects }, Beats)
	self.now = now or function()
		local kc = E.kitClock
		if kc and kc:isEnabled() then return kc:now() end
		return os.clock()
	end
	self.CS = Env.svc("CollectionService")
	return self
end

function Beats:add(cfg)
	if self.of[cfg] then return end
	local folder = cfg.Parent
	if not (folder and folder:IsA("Folder")) then return end
	local ms = cfg:FindFirstChild("MusicSyncConfiguration")
	if ms and ms:GetAttribute("SyncEnabled") == true then return end -- (beats from the music: not on a clock)
	local g = setmetatable({ tracker = self, cfg = cfg, conf = confOf(cfg), groups = {}, parts = {}, size = {}, n = 0,
		on = nil, at = nil }, Group)
	for _, p in ipairs(folder:GetDescendants()) do
		local num = p:IsA("BasePart") and tonumber(p.Name:match("%d+"))
		if num then
			g.groups[num] = g.groups[num] or {}
			table.insert(g.groups[num], p)
			g.parts[#g.parts + 1] = p
		end
	end
	while g.groups[g.n + 1] do g.n = g.n + 1 end
	if g.n == 0 then return end
	for _, p in ipairs(g.parts) do
		if not looksLikeIndicator(g.conf, p, nil) then g.size[p] = p.Size end
		for _, prop in ipairs({ "CanCollide", "Transparency", "Size" }) do
			self.E.life:connect(p:GetPropertyChangedSignal(prop), function() g:changed(p) end)
		end
	end
	self.E.life:connect(cfg.AttributeChanged, function() g.conf = confOf(cfg) end)
	self.of[cfg] = g
	self.list[#self.list + 1] = g
end

-- the first look finds the groups there; later ones arrive by DescendantAdded
function Beats:scan()
	if self.scanned then return end
	self.scanned = true
	for _, d in ipairs(workspace:GetDescendants()) do
		if d.Name == "BeatBlockConfiguration" then pcall(self.add, self, d) end
	end
	self.E.life:connect(workspace.DescendantAdded, function(d)
		if d.Name == "BeatBlockConfiguration" then task.defer(function() if d.Parent then pcall(self.add, self, d) end end) end
	end)
end

-- the groups with a block within `reach` of center
function Beats:near(center, reach)
	self:scan()
	local out = {}
	for i = #self.list, 1, -1 do
		local g = self.list[i]
		if not g.cfg.Parent then
			table.remove(self.list, i)
			self.of[g.cfg] = nil
		else
			for _, p in ipairs(g.parts) do
				local s = g.size[p] or p.Size
				if p.Parent and (p.Position - center).Magnitude <= reach + s.Magnitude / 2 then out[#out + 1] = g break end
			end
		end
	end
	return out
end

-- ------------------------------------------------------------------------------------------------ the maths
-- a point moving origin + d * s (s 0..1) into the box cf / half grown by `grow` (local axes): the first s it enters
-- at and the face's normal (world), nil when it misses or starts inside
local function enter(cf, half, grow, origin, d)
	local o, v = cf:PointToObjectSpace(origin), cf:VectorToObjectSpace(d)
	local ox, oy, oz, vx, vy, vz = o.X, o.Y, o.Z, v.X, v.Y, v.Z
	local ex, ey, ez = half.X + grow.X, half.Y + grow.Y, half.Z + grow.Z
	local tin, tout, axis, sign = -INF, INF, 0, 0
	local function slab(oi, vi, ei, a)
		if math.abs(vi) < 1e-12 then return math.abs(oi) <= ei end
		local t1, t2 = (-ei - oi) / vi, (ei - oi) / vi
		local tn, tf = math.min(t1, t2), math.max(t1, t2)
		if tn > tin then tin, axis, sign = tn, a, (vi > 0) and -1 or 1 end
		if tf < tout then tout = tf end
		return true
	end
	if not (slab(ox, vx, ex, 1) and slab(oy, vy, ey, 2) and slab(oz, vz, ez, 3)) then return nil end
	if axis == 0 or tin > tout or tin < 0 or tin > 1 then return nil end
	-- (local +Z is the back: LookVector is -Z)
	local n = (axis == 1 and cf.RightVector) or (axis == 2 and cf.UpVector) or -cf.LookVector
	return tin, n * sign
end

-- a box (rotation R, half extents hs) measured along unit vector u
local function reach(R, hs, u)
	return math.abs(u:Dot(R.RightVector)) * hs.X + math.abs(u:Dot(R.UpVector)) * hs.Y + math.abs(u:Dot(R.LookVector)) * hs.Z
end

-- (3.19) a block's look, read once per prediction into `cache` (a table the caller keeps for one prediction): its
-- CFrame, half size, centre and the radius around it; false once it left the game. Without a cache, read each time
local function look(cache, g, p)
	local e = cache and cache[p]
	if e == nil then
		if p.Parent then
			local cf, size = p.CFrame, g.size[p] or p.Size
			e = { cf = cf, half = size / 2, c = cf.Position, r = size.Magnitude / 2 }
		else
			e = false
		end
		if cache then cache[p] = e end
	end
	return e
end

-- (3.19) the blocks solid at t, once per beat in `cache`
local function solid(cache, g, t)
	if not cache then return g:solidAt(t) end
	local act = g:activeAt(t)
	local per = cache[g]
	if not per then per = {}; cache[g] = per end
	local k = act or 0
	local list = per[k]
	if not list then list = g:solidAt(t); per[k] = list end
	return list
end

-- the groups' blocks solid at t against a ray (castCF / castSize nil) or a moving box; best: the nearer hit to beat.
-- cache (3.19): see look(); blocks far from the ray's (or the box's) path are passed over
function Beats.hit(groups, t, origin, d, castCF, castSize, best, cache)
	local out = nil
	local len = d.Magnitude
	if len < 1e-9 then return nil end
	local hs = castSize and castSize / 2
	local rr = hs and hs.Magnitude or 0
	local b = origin + d
	local lx, ly, lz = math.min(origin.X, b.X) - rr, math.min(origin.Y, b.Y) - rr, math.min(origin.Z, b.Z) - rr
	local ux, uy, uz = math.max(origin.X, b.X) + rr, math.max(origin.Y, b.Y) + rr, math.max(origin.Z, b.Z) + rr
	for _, g in ipairs(groups) do
		for _, p in ipairs(solid(cache, g, t or 0)) do
			local e = look(cache, g, p)
			local c, r = e and e.c, e and e.r
			if e and c.X + r >= lx and c.X - r <= ux and c.Y + r >= ly and c.Y - r <= uy and c.Z + r >= lz and c.Z - r <= uz then
				local cf, half = e.cf, e.half
				local grow = Vector3.zero
				if hs then
					grow = Vector3.new(reach(castCF, hs, cf.RightVector), reach(castCF, hs, cf.UpVector), reach(castCF, hs, cf.LookVector))
				end
				local s, n = enter(cf, half, grow, origin, d)
				if s and s * len < best then
					best = s * len
					local at = origin + d * s
					if hs then at = at - n * reach(castCF, hs, n) end
					out = { pos = at, normal = n, dist = best, part = p }
				end
			end
		end
	end
	return out
end

-- is a block of these groups (any of them, solid or not) in the box lo .. hi (cache: see look())
function Beats.touches(groups, lo, hi, cache)
	for _, g in ipairs(groups) do
		for _, p in ipairs(g.parts) do
			local e = look(cache, g, p)
			local c, r = e and e.c, e and e.r
			if e and c.X + r >= lo.X and c.X - r <= hi.X and c.Y + r >= lo.Y and c.Y - r <= hi.Y and c.Z + r >= lo.Z and c.Z - r <= hi.Z then
				return true
			end
		end
	end
	return false
end

return Beats
