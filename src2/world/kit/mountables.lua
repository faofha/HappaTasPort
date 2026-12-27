-- ================================================================================================
--  KIT SWINGS AND VINES  (TASpectrum world plugin, order 63, always on: it only starts or ends the game's own
--  ride): the EToH kit's Swing (a Handle on a hinge under a Top part) and Vine (a rope from an AttachmentPart
--  you grab at the VinePart), kit 6.1.3 Mountables. Touching one runs the game's own ride (read live,
--  2026-12-06): the handle (a Vine: a copy of its RopeBar) is welded (Utility.Character.carryPart) above the
--  root at RootPart.CFrame + UpVector * (its height / 2 + 2), PlatformStand on, until you jump. After a ride
--  the object can't be grabbed again for its cooldown (Cooldown / RespawnTime, 1 s), and a Swing's handle
--  goes back to its rest place at the end of it. The ride lives in the game's script, so going back in Create
--  lost it: unpausing in the middle of a ride that had ended dropped the character, and a ride going on went
--  on over frames from before it. Recording keeps which one each frame rides (column "Mount": the object's
--  path, read from the game: the weld carryPart puts on the root; a Vine leaves the character in Freefall,
--  so the state can't tell). Runs recorded before this have no column: there a frame rides a Swing when its
--  state is PlatformStanding and its handle point is on the swing's circle. Then:
--   * paused on a frame that doesn't ride it, or Test starting: a ride going is ended the game's way (its
--     jump-off listener), the cooldown is cleared (the ride never happened at this time) and a Swing's handle
--     is put back on its rest place
--   * unpausing on a frame that rides it with no ride going: the game's own mount starts one there (a Swing's
--     handle is put where the frame had it first), then the root gets the frame's place and speed back
--   * a ride going while the end of an older cooldown comes (it would put the handle back on its rest place,
--     the character with it, and let the object be grabbed twice): undone on the next frame
-- ================================================================================================
local Env = import("platform/env")

local Mountables = { name = "mountables", order = 63 }
Mountables.__index = Mountables

local NEAR = 1.5 -- (studs off the swing's circle / past the vine's rope; live the handle stayed within 0.1)
local RESCAN = 2 -- (seconds between looks for the objects)
local PLATFORM_STANDING = Enum.HumanoidStateType.PlatformStanding.Value

function Mountables.new(E)
	E.tl:addColumn("Mount", "list", 1, { key = "Mount" })
	return setmetatable({ E = E, list = nil, scanned = -math.huge }, Mountables)
end

-- what a Model in ClientParts is: "swing", "vine" or nil
local function kindOf(m)
	if not m:IsA("Model") then return nil end
	local h, top = m:FindFirstChild("Handle"), m:FindFirstChild("Top")
	if h and top and h:IsA("BasePart") and top:IsA("BasePart") then return "swing" end
	local v, ap, vc = m:FindFirstChild("VinePart"), m:FindFirstChild("AttachmentPart"), m:FindFirstChild("VineConstraint")
	if v and ap and vc and v:IsA("BasePart") and ap:IsA("BasePart") then return "vine" end
	return nil
end
Mountables.kindOf = kindOf

-- the game's mount function of object o: the function its touch listener calls (it has the model among its
-- upvalues), and the index of its "busy" flag (its first boolean upvalue: true from the grab to the end of the
-- cooldown)
local function resolve(o)
	local get, ups = Env.getconnections, Env.getupvalues
	if not (get and ups) then return end
	local ok, conns = pcall(get, o.part.Touched)
	if not ok or type(conns) ~= "table" then return end
	for _, c in ipairs(conns) do
		local f = c.Function
		local okU, list = pcall(ups, f)
		if f and okU and type(list) == "table" then
			for _, g in pairs(list) do
				if type(g) == "function" then
					local okG, gl = pcall(ups, g)
					if okG and type(gl) == "table" then
						local hasModel, flag, rest, weld, lib = false, nil, nil, nil, nil
						local n = 0
						for k in pairs(gl) do if type(k) == "number" and k > n then n = k end end
						for k = 1, n do
							local u = gl[k]
							if u == o.model then hasModel = true end
							if type(u) == "boolean" and not flag then flag = k end
							if typeof(u) == "CFrame" and not rest then rest = u end
							if typeof(u) == "Instance" and u:IsA("WeldConstraint") and not weld then weld = u end
						end
						if hasModel and flag then
							for _, u in pairs(list) do
								if type(u) == "table" and type(rawget(u, "Character")) == "table" then lib = u end
							end
							o.mount, o.flag, o.rest, o.weld, o.lib = g, flag, rest, weld, lib
							return
						end
					end
				end
			end
		end
	end
end

local function flagOf(o)
	local get = Env.getupvalue
	if not get then return nil end
	local ok, v = pcall(get, o.mount, o.flag)
	if ok then return v end
	return nil
end
local function setFlag(o, v)
	local set = Env.setupvalue
	if set and o.mount then pcall(set, o.mount, o.flag, v) end
end

-- stops a Vine's bar fading back in (the kit's tween, kept by its mount)
local function stopFade(o)
	local ups = Env.getupvalues
	if not ups then return end
	local ok, list = pcall(ups, o.mount)
	if not ok or type(list) ~= "table" then return end
	for _, u in pairs(list) do
		if (typeof(u) == "Instance" and u:IsA("Tween")) or (type(u) == "table" and type(rawget(u, "Cancel")) == "function") then
			pcall(u.Cancel, u)
		end
	end
end

function Mountables:objects()
	local now = os.clock()
	if self.list and now - self.scanned < RESCAN then return self.list end
	local old = {}
	for _, o in ipairs(self.list or {}) do old[o.model] = o end
	local list = {}
	local cp = workspace:FindFirstChild("ClientParts")
	if cp then
		for _, d in ipairs(cp:GetDescendants()) do
			local kind = kindOf(d)
			if kind then
				local o = old[d] or { model = d, kind = kind }
				o.path = d:GetFullName()
				o.part = kind == "swing" and d:FindFirstChild("Handle") or d:FindFirstChild("VinePart")
				o.top = kind == "swing" and d:FindFirstChild("Top") or d:FindFirstChild("AttachmentPart")
				-- (looked up again each time: the kit may have run the object again)
				o.mount = nil
				resolve(o)
				-- (a Vine's bar hides while ridden and fades back in after its cooldown: its look when free)
				if kind == "vine" and o.mount and not o.shown and flagOf(o) == false then o.shown = o.part.Transparency end
				list[#list + 1] = o
			end
		end
	end
	self.list, self.scanned = list, now
	return list
end

-- a Swing's circle: the hinge point (Top's SwingAttachment) and the handle's distance from it at rest
local function circle(o)
	local a = o.top:FindFirstChild("SwingAttachment")
	local c = a and a:IsA("Attachment") and a.WorldPosition or o.top.Position
	local rest = o.rest and (o.top.CFrame * o.rest).Position or o.part.Position
	return c, (rest - c).Magnitude
end

-- how far root place cf is from riding Swing o (nil: not riding): its handle point (carryPart: the handle's
-- height / 2 + 2 above the root) off the circle
local function offBy(o, cf)
	local h = (cf * CFrame.new(0, o.part.Size.Y / 2 + 2, 0)).Position
	local c, r = circle(o)
	local e = math.abs((h - c).Magnitude - r)
	if e <= NEAR then return e end
	return nil
end
Mountables.offBy = offBy

-- the object frame i rides, or nil: the one recorded; in a run from before the column, the Swing that fits best
function Mountables:ridingAt(tl, i)
	if i < 1 or i > tl:count() then return nil end
	local path = tl:getList("Mount", i)
	if path ~= nil or tl.meta.mounts then
		if path == nil then return nil end
		for _, o in ipairs(self:objects()) do
			if o.path == path then return o end
		end
		return nil
	end
	if tl:get("State", i, 1) ~= PLATFORM_STANDING then return nil end
	local cf = self.E.char:cframeAt(tl, i)
	local best, bestE = nil, math.huge
	for _, o in ipairs(self:objects()) do
		local e = o.kind == "swing" and offBy(o, cf)
		if e and e < bestE then best, bestE = o, e end
	end
	return best
end

-- the parts the root's welds hold (carryPart's weld holds the ridden object's part): looked at once per hook,
-- then each object checked against them (a tower had 6 vines: the root's children were gone through 6 times)
function Mountables:held()
	local hrp = self.E.char.hrp
	local out = {}
	if not hrp then return out end
	for _, w in ipairs(hrp:GetChildren()) do
		if w:IsA("WeldConstraint") then
			local p = w.Part1
			if p then out[#out + 1] = p end
		end
	end
	return out
end

-- whether a ride on o is going (carryPart's weld on the root holds a part of o); held = Mountables:held() when
-- the caller already has it
function Mountables:live(o, held)
	for _, p in ipairs(held or self:held()) do
		if p == o.part or p:IsDescendantOf(o.model) then return true end
	end
	return false
end


-- a Swing's handle on its rest place, held there (what the game does at the end of the cooldown)
local function toRest(o)
	if o.kind ~= "swing" or not o.rest then return end
	local h = o.part
	h.CFrame = o.top.CFrame * o.rest
	if o.weld then o.weld.Enabled = true end
	h.AssemblyLinearVelocity = Vector3.zero
	h.AssemblyAngularVelocity = Vector3.zero
end

-- ends the ride on o the game's way: its jump-off listener's dismount (the one with o's model among its
-- upvalues), on its own thread (a game function touching instances from ours takes CoreGui access away; it
-- doesn't wait, so it's done when task.spawn returns)
function Mountables:endRide(o)
	local get, ups = Env.getconnections, Env.getupvalues
	local jb = o.lib and rawget(o.lib, "JumpButton")
	local ev = type(jb) == "table" and rawget(jb, "JumpEvent")
	if not (get and ups and ev) then return end
	local ok, conns = pcall(get, ev.Event)
	if not ok or type(conns) ~= "table" then return end
	for _, c in ipairs(conns) do
		local okU, list = pcall(ups, c.Function)
		if okU and type(list) == "table" then
			for _, g in pairs(list) do
				if type(g) == "function" then
					local okG, gl = pcall(ups, g)
					if okG and type(gl) == "table" then
						for _, u in pairs(gl) do
							if u == o.model then task.spawn(pcall, g); break end
						end
					end
				end
			end
		end
	end
	if self:live(o) then return end
	-- (the ride never happened at this time: no cooldown, the handle where it was before it)
	setFlag(o, false)
	toRest(o)
	if o.kind == "vine" and o.shown then o.part.Transparency = o.shown end
end

function Mountables:endAll(except)
	local ended = false
	local held = self:held()
	if #held == 0 then return false end
	for _, o in ipairs(self:objects()) do
		if o ~= except and self:live(o, held) then self:endRide(o); ended = true end
	end
	return ended
end

-- starts a ride on o at the root's place cf with the game's mount
function Mountables:startRide(o)
	local hrp = self.E.char.hrp
	if not (hrp and o.mount) then return false end
	setFlag(o, false)
	task.spawn(pcall, o.mount, hrp, true)
	return self:live(o)
end

-- the end of an older cooldown came while a ride is going: undone (busy again, a Swing's handle and the
-- character back where they were a moment before, the hinge free)
function Mountables:guard()
	if not self.list then return end
	local held = self:held()
	for _, o in ipairs(self.list) do
		if o.mount and self:live(o, held) then
			if flagOf(o) == false then
				setFlag(o, true)
				if o.kind == "swing" then
					if o.weld then o.weld.Enabled = false end
					local s = o.saved
					if s then
						o.part.CFrame = s[1]
						o.part.AssemblyLinearVelocity = s[2]
						o.part.AssemblyAngularVelocity = s[3]
					end
				else
					stopFade(o)
					o.part.Transparency = 1
				end
			elseif o.kind == "swing" then
				local h = o.part
				o.saved = { h.CFrame, h.AssemblyLinearVelocity, h.AssemblyAngularVelocity }
			end
		else
			o.saved = nil
		end
	end
end

-- ------------------------------------------------------------------------------------------------ hooks
-- recording: the object frame i rides
function Mountables:fill(tl, i)
	tl.meta.mounts = true
	-- (the list found when recording began: no ClientParts scan inside the frame)
	local held = self:held()
	if #held == 0 then return end
	for _, o in ipairs(self.list or self:objects()) do
		if self:live(o, held) then tl:setList("Mount", i, o.path) return end
	end
end

function Mountables:onShowFrame(tl, i)
	if self:endAll(self:ridingAt(tl, i)) then self.E.char:syncFrame(tl, i) end
end

-- the ride on frame n's object only: others ended, its own started there when none is going (the root back on
-- the frame's place and speed after the game's mount moved it). ahead: a ride the next frames have is kept (in
-- Test the game's own grab may come a frame or two before the recorded one)
local AHEAD = 3
function Mountables:follow(tl, n, ahead)
	local o = self:ridingAt(tl, n)
	local keep = o
	if not o and ahead then
		for k = 1, AHEAD do
			local nx = self:ridingAt(tl, n + k)
			if nx and self:live(nx) then keep = nx break end
		end
	end
	self:endAll(keep)
	if not o or self:live(o) then return end
	local ch = self.E.char
	local hrp = ch.hrp
	local cf = ch:cframeAt(tl, n)
	if not self:startRide(o) then return end
	hrp.CFrame = cf
	hrp.AssemblyLinearVelocity = ch:linAt(tl, n)
	hrp.AssemblyAngularVelocity = ch:angAt(tl, n)
end

function Mountables:onBeginRecording(tl, n) self:follow(tl, n) end

-- Test: rides start and end on the frames they did in the recording (a jump off that isn't in the run's keys,
-- or a Test started in the middle of a ride)
function Mountables:onPlayTo(tl, f) self:follow(tl, f, true) end

function Mountables:onFrameStart() self:guard() end
function Mountables:rests() return self.list == nil or #self.list == 0 end
function Mountables:onAfterPhysics() self:guard() end

return Mountables
