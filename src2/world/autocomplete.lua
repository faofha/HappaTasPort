-- ================================================================================================
--  AUTO COMPLETE  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md), step 1: the
--  target is a spot the user clicks; Start plans a route of walks, jumps and falls from the floor under the character
--  to it (world/auto/route over world/auto/floors, every jump / fall checked in the trajectory sim) and draws it in the
--  TAS path's colours. Nothing moves yet (step 2 follows the route). Planning runs in a coroutine resumed once a
--  frame for at most BUDGET seconds; the pipe handler exists only while planning, so an unused Auto Complete costs
--  nothing per frame.
-- ================================================================================================
local Env = import("platform/env")
local Draw = import("world/trajectory/draw")
local Trajectory = import("world/trajectory")
local Floors = import("world/auto/floors")
local Route = import("world/auto/route")
local Touch = import("ui/touch")

local AutoComplete = { name = "autocomplete", order = 71 }
AutoComplete.__index = AutoComplete
AutoComplete.BUDGET = 0.003 -- (seconds of planning per frame)
AutoComplete.MARGIN = 60 -- (studs the scanned box reaches past the start and the target)
AutoComplete.PICK_RANGE = 1000
AutoComplete.DOT_TIME = 0.4 -- (seconds per step of the "Pathfinding." dots)
AutoComplete.TAP_WINDOW = 1 -- (seconds: two taps within it cancel on a phone, as Test's quit)

local PATH_COLOR, PATH_JUMP = Color3.fromRGB(0, 170, 255), Color3.fromRGB(255, 220, 0)

function AutoComplete.new(E)
	local self = setmetatable({ E = E, uis = Env.svc("UserInputService"), target = nil, status = "", route = nil,
		picking = false, planning = false, co = nil, off = nil, gui = nil, draw = nil, lastSlice = 0 }, AutoComplete)
	E.life:own(function() self:stop(); self:undraw(true) end)
	if self.uis then
		E.life:connect(self.uis.TouchTap, function() self:tap() end)
	end
	return self
end

function AutoComplete:setStatus(text)
	self.status = text
	if self.E.bus then self.E.bus:emit("autoStatus", text) end
end

-- ------------------------------------------------------------------------------------------------ the target
function AutoComplete:pick()
	self.picking = true
	self:setStatus("Click where to go (Esc cancels)")
end

-- (the world point under the mouse, or under a touch at InputObject position pos; nil on a miss)
function AutoComplete:pointUnderMouse(pos)
	local cam = workspace.CurrentCamera
	if not (cam and self.uis) then return nil end
	local ray
	if pos then
		ray = cam:ScreenPointToRay(pos.X, pos.Y) -- (an InputObject's Position is below the top bar, as ScreenPointToRay's)
	else
		local m = self.uis:GetMouseLocation()
		ray = cam:ViewportPointToRay(m.X, m.Y)
	end
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { cam }
	local model = self.E.char and self.E.char.model
	if model then ex[#ex + 1] = model end
	p.FilterDescendantsInstances = ex
	local r = workspace:Raycast(ray.Origin, ray.Direction.Unit * AutoComplete.PICK_RANGE, p)
	return r and r.Position or nil
end

-- the input the picking takes (frame.lua asks before it treats the input as a control): the left click that sets the
-- target (a touch on the world: not one the game took, the thumbstick or the jump button), Escape that cancels
function AutoComplete:takesClick(inp, proc)
	if not self.picking then return false end
	local touch = inp.UserInputType == Enum.UserInputType.Touch
	if touch and proc then return false end
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or touch then
		self.picking = false
		local hit = self:pointUnderMouse(touch and inp.Position or nil)
		if hit then
			self.target = hit
			self:setStatus("Target set")
			self:drawTarget()
		else
			self:setStatus("No part there")
		end
		return true
	end
	if inp.KeyCode == Enum.KeyCode.Escape then
		self.picking = false
		self:setStatus("Picking cancelled")
		return true
	end
	return false
end

-- ------------------------------------------------------------------------------------------------ cancelling
-- a key pressed while planning cancels it (frame.lua calls this before the key's own control, which still runs; not
-- while typing). Returns nothing: the key isn't eaten
function AutoComplete:cancelInput(inp)
	if self.planning and inp.UserInputType == Enum.UserInputType.Keyboard then self:cancel() end
end

-- a tap on a phone while planning: the second within TAP_WINDOW s cancels
function AutoComplete:tap()
	if not self.planning or not Touch.wanted(self.uis) then self.lastTap = nil return end
	local now = os.clock()
	if self.lastTap and now - self.lastTap <= AutoComplete.TAP_WINDOW then
		self.lastTap = nil
		self:cancel()
		return
	end
	self.lastTap = now
end

function AutoComplete:cancel()
	self:stop()
	self:setStatus("Cancelled")
end

-- ------------------------------------------------------------------------------------------------ the Pathfinding text
local function label(gui, name, y, size)
	local l = gui:FindFirstChild(name)
	if not l then
		l = Instance.new("TextLabel")
		l.Name = name
		l.AnchorPoint = Vector2.new(0.5, 1)
		l.Size = UDim2.new(0, 400, 0, size + 6)
		l.BackgroundTransparency = 1
		l.TextColor3 = Color3.new(1, 1, 1)
		l.TextStrokeTransparency = 0.3
		l.Font = Enum.Font.GothamBold
		l.TextSize = size
		l.Parent = gui
	end
	l.Position = UDim2.new(0.5, 0, 1, y)
	return l
end

-- shows (or with on false hides) the looping "Pathfinding." text at the bottom and the cancel hint above it
function AutoComplete:showOverlay(on)
	if not on then
		local g = self.gui
		if g then
			for _, n in ipairs({ "AutoPathfinding", "AutoCancelHint" }) do
				local l = g:FindFirstChild(n)
				if l then l.Visible = false end
			end
		end
		return
	end
	if not self:canvas() then return end
	local dots = math.floor((self.planT or 0) / AutoComplete.DOT_TIME) % 3 + 1
	local main = label(self.gui, "AutoPathfinding", -110, 22) -- (above the game's hotbar)
	main.Text = "Pathfinding" .. string.rep(".", dots)
	main.Visible = true
	local hint = label(self.gui, "AutoCancelHint", -142, 16)
	hint.Text = Touch.wanted(self.uis) and "Tap the screen twice to cancel" or "Press any key to cancel"
	hint.Visible = true
end

-- ------------------------------------------------------------------------------------------------ planning
function AutoComplete:start()
	local E = self.E
	self:stop()
	if not self.target then self:setStatus("Pick a target first") return false end
	local hrp = E.char and E.char.hrp
	if not (hrp and E.char.hum) then self:setStatus("Not standing on a part") return false end
	local body = E.trajectory:start(false)
	if not body then self:setStatus("Not standing on a part") return false end
	self.body = body
	local map = Floors.Map.new({ E.char.model }, body.maxSlope)
	local root = hrp.Position
	local startFloor = map:floorUnder(root, (body.ground or 3) + 4)
	if not startFloor then self:setStatus("Not standing on a part") return false end
	local target = self.target
	local m = AutoComplete.MARGIN
	local lo = Vector3.new(math.min(root.X, target.X), math.min(root.Y, target.Y), math.min(root.Z, target.Z)) - Vector3.new(m, m, m)
	local hi = Vector3.new(math.max(root.X, target.X), math.max(root.Y, target.Y), math.max(root.Z, target.Z)) + Vector3.new(m, m, m)
	local startPos = Vector3.new(root.X, Floors.heightAt(startFloor, root.X, root.Z), root.Z)
	self.planning = true
	self.model = E.char.model
	self:setStatus("Planning...")
	self.slice = { sliceEnd = 0 }
	local slice = self.slice
	self.co = coroutine.create(function()
		map:scan(lo, hi, slice)
		local goalFloor = map:floorUnder(target + Vector3.new(0, 0.5, 0), 2)
		if not goalFloor then
			-- (a spot on a wall or a part that isn't a floor: the nearest floor to it)
			local best = math.huge
			for _, f in ipairs(map.floors) do
				local d = (Floors.nearest(f, target, 0) - target).Magnitude
				if d < best then best, goalFloor = d, f end
				if os.clock() > slice.sliceEnd then coroutine.yield() end
			end
		end
		if not goalFloor then return nil end
		local search = Route.new(map, startFloor, startPos, goalFloor, target, body, E.trajectory:world())
		search:run(slice)
		return search.result
	end)
	self.planT, self.lastTap = 0, nil
	self:showOverlay(true)
	self.off = E.pipe:add("PreRender", 239, "auto.plan", function(dt) self:step(dt) end, "autocomplete")
	return true
end

-- one frame's slice of the planning
function AutoComplete:step(dt)
	local co = self.co
	if not co then return end
	self.planT = (self.planT or 0) + (dt or 0)
	self:showOverlay(true)
	-- (a respawn: the new character isn't excluded from the map, and the start no longer stands)
	if self.E.char.model ~= self.model then
		self:stop()
		self:setStatus("Character changed")
		return
	end
	local t0 = os.clock()
	self.slice.sliceEnd = t0 + AutoComplete.BUDGET
	local ok, res = coroutine.resume(co)
	self.lastSlice = os.clock() - t0
	if not ok then
		self:stop()
		self:setStatus("Planning failed")
		warn("TASpectrum Auto Complete: " .. tostring(res))
		return
	end
	if coroutine.status(co) ~= "dead" then return end
	self:stop()
	self.route = res
	if not res then
		self:setStatus("No way found")
	elseif res.reached then
		self:setStatus("Route found: " .. #res.steps .. " moves")
	else
		self:setStatus(string.format("No way found (closest %d studs)", math.floor(res.closest + 0.5)))
	end
	self:drawRoute()
end

-- stops planning (the route found so far is not kept)
function AutoComplete:stop()
	self.co = nil
	self.planning = false
	if self.off then self.off(); self.off = nil end
	self:showOverlay(false)
end

function AutoComplete:clear()
	self:stop()
	self.picking = false
	self.target, self.route = nil, nil
	self:undraw(false)
	self:setStatus("")
end

-- ------------------------------------------------------------------------------------------------ drawing
-- (the lines' own ScreenGui next to TASpectrum's interface, as the trajectory's)
function AutoComplete:canvas()
	local ui = self.E.ui
	local root = ui and ui.root and ui.root.gui
	local place = root and root.Parent
	if not place then return nil end
	if not (self.gui and self.gui.Parent) then
		local g = Instance.new("ScreenGui")
		g.Name = "TASpectrumAuto"
		g.ResetOnSpawn = false
		g.Enabled = true
		g.Parent = place
		self.gui = g
		if self.draw then self.draw:destroy() end
		self.draw = nil
	end
	self.draw = self.draw or Draw.new(self.gui, { boxes = self.E.trajectory and self.E.trajectory.touchOnly })
	return self.draw
end

function AutoComplete:colors()
	local s = self.E.settings
	return Trajectory.colorOf(s, "tasPathColor", PATH_COLOR), Trajectory.colorOf(s, "tasPathJumpColor", PATH_JUMP),
		s:get("trajectoryThickness")
end

function AutoComplete:drawTarget()
	local d = self:canvas()
	if not (d and self.target) then return end
	local t = self.target
	local _, jump, th = self:colors()
	d:line("autoTarget", { t - Vector3.xAxis, t + Vector3.xAxis, false, t - Vector3.yAxis, t + Vector3.yAxis, false,
		t - Vector3.zAxis, t + Vector3.zAxis }, jump, th, false)
end

function AutoComplete:drawRoute()
	local d = self:canvas()
	if not d then return end
	if not (self.route and self.route.steps) then d:hide("autoWalk"); d:hide("autoJump") return end
	local walks, jumps = Route.points(self.route.steps, self.body or { ground = 3 })
	local walk, jump, th = self:colors()
	d:line("autoWalk", walks, walk, th, false)
	d:line("autoJump", jumps, jump, th, false)
	self:drawTarget()
end

function AutoComplete:undraw(destroy)
	if self.draw then
		if destroy then self.draw:destroy(); self.draw = nil else self.draw:hide() end
	end
	if destroy and self.gui then pcall(function() self.gui:Destroy() end); self.gui = nil end
end

return AutoComplete
