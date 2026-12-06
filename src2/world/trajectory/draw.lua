-- ================================================================================================
--  TRAJECTORY DRAW  (TASpectrum world, V3.1 Show Trajectory): the lines, as pooled LineHandleAdornments on the
--  Terrain (drawn in the world, over everything, client only, no parts for game scripts to find), parented to
--  TASpectrum's hidden interface root. One pool per line id; a redraw reuses segments and hides the ones left over.
-- ================================================================================================
local W = import("ui/write")

local Draw = {}
Draw.__index = Draw

local THICKNESS = 6 -- (live: 3 - 4 px were hard to see a few studs away; Roblox shades adornments darker)

-- opts.boxes: every segment a thin BoxHandleAdornment instead of a LineHandleAdornment (phones: live on dzr's phone
-- line adornments weren't rendered at all, box ones were, from the same hidden folder)
local BOX_PER_PX = 0.03 -- (studs of box thickness per pixel of Trajectory Thickness: 6 -> 0.18)
Draw.BOX_PER_PX = BOX_PER_PX

function Draw.new(parent, opts)
	return setmetatable({ parent = parent, pools = {}, shown = {}, boxes = opts and opts.boxes == true }, Draw)
end

function Draw:segment(id, i)
	local pool = self.pools[id]
	if not pool then pool = {}; self.pools[id] = pool end
	local a = pool[i]
	if a and a.Parent then return a end
	a = Instance.new(self.boxes and "BoxHandleAdornment" or "LineHandleAdornment")
	a.Name = "TASpectrumTrajectoryLine"
	a.Adornee = workspace.Terrain
	a.AlwaysOnTop = true
	a.ZIndex = 1
	if not self.boxes then a.Thickness = THICKNESS end
	a.Parent = self.parent
	pool[i] = a
	return a
end

-- draws line `id` through points (Vector3 list, false = a break) in color, `thickness` px (Trajectory Thickness; 6 without it),
-- dashed = every other segment left out (Dashed Jump Line)
function Draw:line(id, points, color, thickness, dashed)
	local n = 0
	local th = math.clamp(math.floor(tonumber(thickness) or THICKNESS), 2, 16)
	for i = 1, #points - 1 do
		local p0, p1 = points[i], points[i + 1]
		-- (false in the list: a break, no segment across it)
		local len = (p0 and p1) and (p1 - p0).Magnitude or 0
		if len > 1e-4 and not (dashed and i % 2 == 0) then
			n = n + 1
			local a = self:segment(id, n)
			if self.boxes then
				local w = th * BOX_PER_PX
				W.set(a, "CFrame", CFrame.lookAt((p0 + p1) / 2, p1))
				W.set(a, "Size", Vector3.new(w, w, len))
			else
				W.set(a, "CFrame", CFrame.lookAt(p0, p1))
				W.set(a, "Length", len)
				W.set(a, "Thickness", th)
			end
			W.set(a, "Color3", color)
			W.set(a, "Visible", true)
		end
	end
	local pool = self.pools[id] or {}
	for i = n + 1, self.shown[id] or 0 do
		if pool[i] then W.set(pool[i], "Visible", false) end
	end
	self.shown[id] = n
end

-- hides line id (every line without one)
function Draw:hide(id)
	for k, pool in pairs(self.pools) do
		if id == nil or k == id then
			for i = 1, self.shown[k] or 0 do
				if pool[i] then W.set(pool[i], "Visible", false) end
			end
			self.shown[k] = 0
		end
	end
end

function Draw:destroy()
	for _, pool in pairs(self.pools) do
		for _, a in pairs(pool) do pcall(function() a:Destroy() end) end
	end
	self.pools, self.shown = {}, {}
end

return Draw
