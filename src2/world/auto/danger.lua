-- ================================================================================================
--  AUTO COMPLETE: DANGER  (TASpectrum world, 3.33): parts that kill. Two kinds: killers (parts the character died on
--  during a run, remembered for the session) and suspects (a name or attribute that looks deadly: kill, lava, spike,
--  ...). The planner never lands on or walks through a killer; suspects are avoided while another way exists.
--  Danger.touching lists the parts around the character's body when it died (a box from below its feet to its head).
-- ================================================================================================
local Danger = {}
Danger.__index = Danger

Danger.WORDS = { "kill", "lava", "death", "deadly", "damage", "spike", "laser", "void", "acid", "toxic", "hurt",
	"poison", "hazard" }
Danger.ATTRS = { "Kill", "Hazard", "DamageType", "Damage", "Deadly" }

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

-- the root's points along a walk from a to b (floor points), one a stud
function Danger.walkPoints(a, b, ground)
	local up = Vector3.new(0, ground or 3, 0)
	local n = math.max(1, math.ceil((b - a).Magnitude))
	local pts = {}
	for i = 0, n do pts[#pts + 1] = a + (b - a) * (i / n) + up end
	return pts
end

return Danger
