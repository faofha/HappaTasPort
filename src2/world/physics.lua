-- ================================================================================================
--  PHYSICS  (TASpectrum world, V3.16): the Physics tab's values on the character (docs/superpowers/specs/
--  2026-12-13-physics-tab-design.md). Each value has a switch: off = the game's own value, untouched; on = held
--  every frame before physics (a booster's write is undone the next frame). The game's own value is remembered
--  when a value is taken (per humanoid; gravity once) and put back when it is let go (switch off, Reset, Unload);
--  a value the game writes while held becomes the one put back. Friction / density go through
--  CustomPhysicalProperties on the character's parts.
--  In the run: list column "Phys" = the values in use (only the on ones: ws, jp, g, hh, ms, ar, fr, de) on the
--  frames they change ({} = none on); saved in the file. Paused on a frame: its values are held and the tab
--  shows them (the settings are set); Test holds each played frame's values without touching the tab; Idle and
--  recording use the tab's.
-- ================================================================================================
local Physics = { name = "physics", order = 57 }
Physics.__index = Physics

-- setting base name, field in the run, Humanoid property (nil: not on the humanoid)
-- (3.21: jh Jump Height, el elasticity, ml massless (every part), pst Platform Stand)
local KEYS = {
	{ "physWalkSpeed", "ws", "WalkSpeed" }, { "physJumpPower", "jp", "JumpPower" }, { "physJumpHeight", "jh", "JumpHeight" },
	{ "physGravity", "g" }, { "physHipHeight", "hh", "HipHeight" }, { "physMaxSlope", "ms", "MaxSlopeAngle" },
	{ "physAutoRotate", "ar", "AutoRotate" }, { "physFriction", "fr" }, { "physElasticity", "el" }, { "physDensity", "de" },
	{ "physMassless", "ml" }, { "physPlatformStand", "pst", "PlatformStand" },
}
local BOOL = { ar = true, pst = true }
Physics.KEYS = KEYS
-- (3.20) the Physics tab's setting -> its field in the run, and the Humanoid property
local FIELD, PROP = {}, {}
for _, k in ipairs(KEYS) do FIELD[k[1]] = k[2]; PROP[k[2]] = k[3] end
Physics.FIELD = FIELD
local PHYS = {}
for _, k in ipairs(KEYS) do PHYS[k[1]] = true; PHYS[k[1] .. "On"] = true end
local EMPTY = {}
-- (Plastic, what a character's parts are made of: Roblox's default physical properties)
local DEF = { Density = 0.7, Friction = 0.3, Elasticity = 0.5, FrictionWeight = 1, ElasticityWeight = 1 }
local PARTS_EVERY = 30 -- (the character's parts are listed again every 30 frames while friction / density are on)

-- (Roblox stores these as 32-bit floats: 196.2 reads back as 196.19999694...)
local function same(a, b)
	if a == b then return true end
	if type(a) ~= "number" or type(b) ~= "number" then return false end
	return math.abs(a - b) <= 1e-4 * math.max(1, math.abs(b))
end
local function sameProps(a, b)
	if a == nil or b == nil then return a == b end
	return same(a.Density, b.Density) and same(a.Friction, b.Friction) and same(a.Elasticity, b.Elasticity)
		and same(a.FrictionWeight, b.FrictionWeight) and same(a.ElasticityWeight, b.ElasticityWeight)
end
local function sameVals(a, b)
	a, b = a or EMPTY, b or EMPTY
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

function Physics.new(E)
	local self = setmetatable({ E = E, tab = {}, play = nil, recFrame = nil, recVals = nil,
		hs = setmetatable({}, { __mode = "k" }), ps = setmetatable({}, { __mode = "k" }), g = nil,
		parts = {}, partsModel = nil, partsAge = 0, idx = nil, idxVer = nil, idxTl = nil }, Physics)
	E.tl:addColumn("Phys", "list", 1, { key = "Phys", keep = true })
	self:readTab()
	E.life:own(E.settings:onAny(function(key) if PHYS[key] then self:readTab() end end))
	E.life:own(function() self:applyVals(EMPTY) end)
	return self
end

-- the tab's values (the settings)
function Physics:readTab()
	local s, v = self.E.settings, {}
	for _, k in ipairs(KEYS) do
		if s:on(k[1] .. "On") then v[k[2]] = s:get(k[1]) end
	end
	self.tab = v
end

-- the values in use: Test's played frame, else the tab's
function Physics:values() return self.play or self.tab end

-- the tab shows vals (paused on a frame)
function Physics:show(vals)
	local s = self.E.settings
	vals = vals or EMPTY
	for _, k in ipairs(KEYS) do
		local v = vals[k[2]]
		if v ~= nil then s:set(k[1], v) end
		s:set(k[1] .. "On", v ~= nil and 1 or 0)
	end
end

-- (3.20, the Physics tab) the character's value now for a setting (what it moves with: the held value while held);
-- nil without a character. Friction / density: its root part's own, else Plastic's (what a character is made of)
function Physics.live(E, key)
	local f = FIELD[key]
	if f == "g" then return workspace.Gravity end
	local ch = E.char
	if f == "fr" or f == "de" or f == "el" or f == "ml" then
		local p = ch and ch.hrp
		if not p or p.Parent == nil then return nil end
		if f == "ml" then return p.Massless and 1 or 0 end
		local pp = p.CustomPhysicalProperties or DEF
		if f == "fr" then return pp.Friction end
		if f == "el" then return pp.Elasticity end
		return pp.Density
	end
	local hum, prop = ch and ch.hum, PROP[f]
	if not prop or not hum or hum.Parent == nil then return nil end
	local v = hum[prop]
	if BOOL[f] then return v and 1 or 0 end
	return v
end

-- Reset: every switch off (the game's values come back before the next physics step)
function Physics:reset()
	local s = self.E.settings
	for _, k in ipairs(KEYS) do s:set(k[1] .. "On", 0) end
	self:applyVals(self:values())
end

-- ------------------------------------------------------------------------------------------------ hold
-- own: a value TASpectrum itself wrote (Test's AutoRotate off, world/character): never taken for the game's (3.34: live,
-- Unload after a Test put it back and the character couldn't turn until a rejoin)
local function holdProp(st, obj, f, prop, want, own)
	local cur = obj[prop]
	if not st.has[f] then
		st.has[f], st.orig[f] = true, cur
	elseif not same(cur, st.wrote[f]) and not (own ~= nil and same(cur, own)) then
		st.orig[f] = cur -- (the game wrote it while held: that is the value to put back)
	end
	if not same(cur, want) then obj[prop] = want end
	st.wrote[f] = want
end
local function letGo(st, obj, f, prop)
	if not st.has[f] then return end
	if obj.Parent ~= nil or obj == workspace then obj[prop] = st.orig[f] end
	st.has[f], st.orig[f], st.wrote[f] = nil, nil, nil
end
local function newState() return { has = {}, orig = {}, wrote = {} } end

function Physics:applyHumanoid(hum, vals)
	local st = self.hs[hum]
	if not st then
		if next(vals) == nil then return end
		st = newState()
		self.hs[hum] = st
	end
	for _, k in ipairs(KEYS) do
		local f, prop = k[2], k[3]
		if prop then
			local want = vals[f]
			if want ~= nil then
				if BOOL[f] then want = want ~= 0 end
				local ch, own = self.E.char, nil
				if f == "ar" and ch and ch.hum == hum then own = ch.ownAutoRotate end -- (false is a value: no `and / or`)
				holdProp(st, hum, f, prop, want, own)
			else
				letGo(st, hum, f, prop)
			end
		end
	end
	-- (Jump Power only counts while the humanoid uses it, Jump Height while it doesn't: both held, Jump Power wins)
	if vals.jp ~= nil then holdProp(st, hum, "ujp", "UseJumpPower", true)
	elseif vals.jh ~= nil then holdProp(st, hum, "ujp", "UseJumpPower", false)
	else letGo(st, hum, "ujp", "UseJumpPower") end
	if next(st.has) == nil then self.hs[hum] = nil end
end

function Physics:applyGravity(vals)
	if vals.g ~= nil then
		self.g = self.g or newState()
		holdProp(self.g, workspace, "g", "Gravity", vals.g)
	elseif self.g then
		letGo(self.g, workspace, "g", "Gravity")
		self.g = nil
	end
end

function Physics:applyParts(model, vals)
	local fr, de, el, ml = vals.fr, vals.de, vals.el, vals.ml
	if fr == nil and de == nil and el == nil and ml == nil then
		if next(self.ps) == nil then return end
		for part, st in pairs(self.ps) do
			if part.Parent ~= nil then
				if st.props then part.CustomPhysicalProperties = st.orig or nil end
				if st.ml ~= nil then part.Massless = st.ml end
			end
		end
		self.ps = setmetatable({}, { __mode = "k" })
		return
	end
	if not model then return end
	self.partsAge = self.partsAge - 1
	if model ~= self.partsModel or self.partsAge <= 0 then
		local list = {}
		for _, d in ipairs(model:GetDescendants()) do if d:IsA("BasePart") then list[#list + 1] = d end end
		self.parts, self.partsModel, self.partsAge = list, model, PARTS_EVERY
	end
	local props = fr ~= nil or de ~= nil or el ~= nil
	for _, part in ipairs(self.parts) do
		local st = self.ps[part]
		if not st then
			st = {}
			self.ps[part] = st
		end
		-- (friction / density / elasticity: CustomPhysicalProperties, the others kept from the part's own)
		if props then
			local cur = part.CustomPhysicalProperties
			if not st.props then
				st.props, st.orig = true, cur or false
			elseif not sameProps(cur, st.wrote) then
				st.orig = cur or false -- (the game wrote it while held)
			end
			local base = st.orig or DEF
			local want = PhysicalProperties.new(de or base.Density, fr or base.Friction, el or base.Elasticity,
				base.FrictionWeight, base.ElasticityWeight)
			if not sameProps(cur, want) then part.CustomPhysicalProperties = want end
			st.wrote = want
		elseif st.props then
			if part.Parent ~= nil then part.CustomPhysicalProperties = st.orig or nil end
			st.props, st.orig, st.wrote = nil, nil, nil
		end
		-- (massless: each part's own put back when let go)
		if ml ~= nil then
			local want = ml ~= 0
			if st.ml == nil then st.ml = part.Massless
			elseif part.Massless ~= st.mlWrote then st.ml = part.Massless end -- (the game wrote it while held)
			if part.Massless ~= want then part.Massless = want end
			st.mlWrote = want
		elseif st.ml ~= nil then
			if part.Parent ~= nil then part.Massless = st.ml end
			st.ml, st.mlWrote = nil, nil
		end
	end
end

-- holds exactly vals (the fields not in it are let go)
function Physics:applyVals(vals)
	local ch = self.E.char
	local hum = ch and ch.hum
	if hum and hum.Parent ~= nil then self:applyHumanoid(hum, vals) end
	self:applyGravity(vals)
	self:applyParts(ch and ch.model, vals)
end

-- (held twice a frame: at the end of the render step, after Heartbeat, so Roblox works the humanoid out with the
-- held values even when a game script writes them every Heartbeat (live, 3.16: a script writing WalkSpeed 25 every
-- Heartbeat beat a hold made only in PreSimulation); and before physics, for writes made in between)
function Physics:onFrameEnd() self:onPreSimulation() end
function Physics:rests()
	return next(self:values()) == nil and next(self.hs) == nil and self.g == nil and next(self.ps) == nil
end
function Physics:onPreSimulation()
	local vals = self:values()
	if next(vals) == nil and self.hs[self.E.char.hum or EMPTY] == nil and self.g == nil and next(self.ps) == nil then return end
	self:applyVals(vals)
end

-- ------------------------------------------------------------------------------------------------ the run
-- the frames with an entry, in order (made again when the run's frames change; recording adds to it)
function Physics:index(tl)
	if self.idx and self.idxTl == tl and self.idxVer == tl.version then return self.idx end
	local idx, list = {}, tl.cols.Phys.list
	for f in pairs(list) do if f <= tl:count() then idx[#idx + 1] = f end end
	table.sort(idx)
	self.idx, self.idxTl, self.idxVer = idx, tl, tl.version
	return idx
end

-- the values in use on frame i (nil: none on)
function Physics.at(tl, i, self_)
	local idx
	if self_ then idx = self_:index(tl) else
		idx = {}
		for f in pairs(tl.cols.Phys.list) do if f <= tl:count() then idx[#idx + 1] = f end end
		table.sort(idx)
	end
	local lo, hi, best = 1, #idx, nil
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		if idx[mid] <= i then best, lo = idx[mid], mid + 1 else hi = mid - 1 end
	end
	if not best then return nil end
	local v = tl:getList("Phys", best)
	if v == nil or next(v) == nil then return nil end
	return v
end

function Physics:begin(tl, i)
	local prev
	if self.recFrame == i - 1 and self.recTl == tl then prev = self.recVals else prev = Physics.at(tl, i - 1, self) end
	local cur = self:values()
	if next(cur) == nil then cur = nil end
	if not sameVals(prev, cur) then
		local copy = {}
		for k, v in pairs(cur or EMPTY) do copy[k] = v end
		tl:setList("Phys", i, copy)
		local idx = self:index(tl)
		if idx[#idx] ~= i then idx[#idx + 1] = i end
		cur = next(copy) ~= nil and copy or nil
	end
	self.recFrame, self.recVals, self.recTl = i, cur, tl
end

function Physics:onShowFrame(tl, i)
	self.recFrame = nil
	self:show(Physics.at(tl, i, self))
	self:applyVals(self:values())
end
function Physics:onRestoreUnpause() self.recFrame = nil end -- (the tab as shown, edits made while paused too)

function Physics:onPlaybackBeginAlways(tl, f) self:onPlayTo(tl, f) end
function Physics:onPlayTo(tl, f) self.play = Physics.at(tl, f, self) or EMPTY end
function Physics:onPlayedFrame(tl, f) self:onPlayTo(tl, f) end
function Physics:onEndPlayback() self.play = nil end
function Physics:onRelease() self.play = nil end
function Physics:onDataChanged() self.idx, self.recFrame = nil, nil end

return Physics
