-- ================================================================================================
--  AUTO COMPLETE  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md), step 1: the
--  target is a spot the user clicks; Start plans a route of walks, jumps and falls from the floor under the character
--  to it (world/auto/route over world/auto/floors, every jump / fall checked in the trajectory sim) and draws it in the
--  TAS path's colours. 3.24: Start enters Create (paused), plans, then unpauses and follows the route with real key
--  presses (world/auto/drive decides, world/auto/pilot presses and turns the camera) at 1x, recorded as a normal
--  TAS; drifting, a missed landing or getting stuck plans again from where the character is (MAX_REPLANS in a row at
--  most); Stop, a pause, a key the user presses or a respawn hand control back. Planning runs in a coroutine resumed
--  once a frame for at most BUDGET seconds; the pipe handlers exist only while planning / following, so an unused
--  Auto Complete costs nothing per frame.
-- ================================================================================================
local Env = import("platform/env")
local Draw = import("world/trajectory/draw")
local Trajectory = import("world/trajectory")
local Floors = import("world/auto/floors")
local Route = import("world/auto/route")
local Drive = import("world/auto/drive")
local Pilot = import("world/auto/pilot")
local Touch = import("ui/touch")
local Danger = import("world/auto/danger")
local Squeeze = import("world/auto/squeeze")
local Recipes = import("world/auto/recipes")
local Sense = import("world/trajectory/sense")
local CONFIG = import("config")

local AutoComplete = { name = "autocomplete", order = 71 }
AutoComplete.__index = AutoComplete
AutoComplete.BUDGET = 0.003 -- (seconds of planning per frame)
AutoComplete.MAX_DEATHS = 5 -- (3.33: deaths in one run before it stops)
AutoComplete.RESPAWN_WAIT = 20 -- (3.33: seconds to wait for Roblox's respawn after a death)
AutoComplete.TOUCH_AGE = 1 -- (3.33: seconds a part the body touched counts as a cause of a death)
AutoComplete.BUDGET_PHONE = 0.0015 -- (3.31: on a phone)
AutoComplete.MAX_DOTS = 300 -- (3.31: planning dots shown at most; 3.36: 300, was 64)
AutoComplete.MAX_FAILS = 50 -- (3.36: red crosses where moves failed, the oldest go first)
AutoComplete.FAIL_COLOR = Color3.fromRGB(255, 40, 40)
AutoComplete.TRY_COLOR = Color3.fromRGB(40, 140, 255) -- (3.43: the sim being tried while planning, like Baritone's blue)
AutoComplete.NOW_THICK = 2 -- (3.36: the current move's line, times Trajectory Thickness)
AutoComplete.PHONE_THICK = 1.5 -- (3.36: every line on a phone, times Trajectory Thickness)
-- (3.36) the colours of the move types that have no setting (walk and jump use the TAS path's colours)
AutoComplete.KIND_COLORS = {
	fall = Color3.fromRGB(255, 140, 0),
	climb = Color3.fromRGB(180, 90, 255),
	hop = Color3.fromRGB(255, 80, 200),
	wrap = Color3.fromRGB(60, 255, 180),
}
-- (3.36) the line id of each move type
local KIND_IDS = { walk = "autoWalk", jump = "autoJump", fall = "autoFall", climb = "autoClimb", hop = "autoHop", wrap = "autoWrap" }
local ROUTE_IDS = { "autoWalk", "autoJump", "autoFall", "autoClimb", "autoHop", "autoWrap", "autoNow" }
AutoComplete.DOTS_EVERY = 0.1 -- (3.31: seconds between redraws of the dots)
AutoComplete.MARGIN = 60 -- (studs the scanned box reaches past the start and the target)
AutoComplete.PICK_RANGE = 1000
AutoComplete.DOT_TIME = 0.4 -- (seconds per step of the "Pathfinding." dots)
AutoComplete.TAP_WINDOW = 1 -- (seconds: two taps within it cancel on a phone, as Test's quit)
AutoComplete.MAX_REPLANS = 5
AutoComplete.SEGMENT = 200 -- (3.30: studs: a target further away is planned a piece this long at a time)
AutoComplete.PROGRESS = 5 -- (3.30: studs a piece must get closer to the target, or the run stops)
AutoComplete.RETRIES = 1 -- (3.29: a missed landing or a fall: the move tried again lined up, from its rewound start)
AutoComplete.SQUEEZE_TRIES = 120 -- (3.41: a squeeze (world/auto/squeeze) missed in the game: rewound and its next script
-- tried, round the list, this many times at most before a new plan)
AutoComplete.WATCH_TRIES, AutoComplete.WATCH_WINDOW = 8, 30 -- (3.29: more tries than this in this many seconds: stop)
AutoComplete.LOCK_OFF_TIME = 2 -- (seconds an arrival waits for shift lock to switch off) -- (plans in a row from the same move before it gives up)

local PATH_COLOR, PATH_JUMP = Color3.fromRGB(0, 170, 255), Color3.fromRGB(255, 220, 0)

function AutoComplete.new(E)
	local self = setmetatable({ E = E, uis = Env.svc("UserInputService"), target = nil, status = "", route = nil,
		picking = false, planning = false, co = nil, off = nil, gui = nil, draw = nil, lastSlice = 0 }, AutoComplete)
	E.life:own(function() self:stopRun(nil, true); self:stop(); self:undraw(true) end)
	-- (3.36: Show Auto Complete Path switched: everything hidden, or drawn again)
	if E.settings and E.settings.changed then
		E.life:own(E.settings:changed("showAutoPath", function() self:redraw() end))
	end
	if self.uis then
		E.life:connect(self.uis.TouchTap, function(positions, proc) self:tap(proc, positions) end)
	end
	return self
end

-- the status (Auto Complete's own text); also on the status line (toast / bottom text) unless quiet (progress)
function AutoComplete:setStatus(text, quiet)
	self.status = text
	if self.E.bus then
		self.E.bus:emit("autoStatus", text)
		if not quiet and text ~= "" then self.E.bus:emit("status", text) end
	end
	self:publish()
end

-- true while Start's run plans or follows (the interfaces' Start button reads Stop then)
function AutoComplete:busy() return self.running == true or self.planning == true end

-- ("autoRunning" (bool) when busy() changes)
function AutoComplete:publish()
	local b = self:busy()
	if b == self.shownBusy then return end
	self.shownBusy = b
	if self.E.bus then self.E.bus:emit("autoRunning", b) end
end

-- the Start button: Start, or Stop while busy
function AutoComplete:toggle()
	if self:busy() then
		if self.running then self:stopRun("Stopped") else self:cancel() end
		return
	end
	self:start()
end

-- ------------------------------------------------------------------------------------------------ the target
function AutoComplete:pick()
	self.picking = true
	self:setStatus(Touch.wanted(self.uis) and "Tap where to go" or "Click where to go (Esc cancels)")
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
-- (3.42) TASpectrum's own keys and taps that never cancel or stop a run: the menu key, a press on its interface
function AutoComplete:ownInput(inp)
	local E = self.E
	if E.controls and inp.UserInputType == Enum.UserInputType.Keyboard then
		local ok, menu = pcall(function() return E.controls:matches(inp, "menu") end)
		if ok and menu then return true end
	end
	if E.inputs and E.inputs.isOverOwnUI then
		local ok, over = pcall(function() return E.inputs:isOverOwnUI(inp) end)
		if ok and over then return true end
	end
	return false
end

-- a key pressed while planning cancels it (frame.lua calls this before the key's own control, which still runs; not
-- while typing; 3.42: not the menu key). Returns nothing: the key isn't eaten
function AutoComplete:cancelInput(inp)
	if self.planning and inp.UserInputType == Enum.UserInputType.Keyboard and not self:ownInput(inp) then self:cancel() end
end

-- a tap on a phone while planning or following (not one the game took: thumbstick, jump button): the first asks, the
-- second within TAP_WINDOW s cancels
function AutoComplete:tap(proc, positions)
	if proc == true then return end
	if not self:busy() or not Touch.active(self.uis) then self.lastTap = nil return end
	-- (3.42: a tap on TASpectrum's buttons, the menu button too, is the button's)
	local p = positions and positions[1]
	if p and self.E.inputs and self.E.inputs.overOwnUI then
		local ok, over = pcall(function() return self.E.inputs:overOwnUI(Vector2.new(p.X, p.Y)) end)
		if ok and over then return end
	end
	local now = os.clock()
	if self.lastTap and now - self.lastTap <= AutoComplete.TAP_WINDOW then
		self.lastTap = nil
		self:cancel()
		return
	end
	self.lastTap = now
	if self.E.bus then self.E.bus:emit("status", self.following and "Tap again to stop" or "Tap again to cancel") end
end

function AutoComplete:cancel()
	if self.running then self:stopRun("Cancelled") return end
	self:stop()
	self:setStatus("Cancelled")
end

-- ------------------------------------------------------------------------------------------------ the Pathfinding text
-- (3.42) the looping "Pathfinding." line and the cancel hint are the interface's own bottom messages (the toasts, or
-- HappaTAS's status line), kept until planning ends: the bus's "status" with a key, then "statusClear"
function AutoComplete:showOverlay(on)
	local bus = self.E.bus
	if not bus then return end
	if not on then
		if self.overlayDots then bus:emit("statusClear", "auto.plan"); bus:emit("statusClear", "auto.hint") end
		self.overlayDots, self.overlayHint = nil, nil
		return
	end
	local dots = math.floor((self.planT or 0) / AutoComplete.DOT_TIME) % 3 + 1
	if dots ~= self.overlayDots then
		self.overlayDots = dots
		bus:emit("status", "Pathfinding" .. string.rep(".", dots), false, "auto.plan")
	end
	local hint = Touch.active(self.uis) and "Tap the screen twice to cancel" or "Press any key to cancel"
	if hint ~= self.overlayHint then
		self.overlayHint = hint
		bus:emit("status", hint, false, "auto.hint")
	end
end

-- ------------------------------------------------------------------------------------------------ planning
-- Start: Create mode (paused), plan from the character, then follow the route
function AutoComplete:start()
	local E = self.E
	self:stopRun(nil, true)
	self:stop()
	if not self.target then self:setStatus("Pick a target first") return false end
	if E.mode == 3 then self:setStatus("Leave Test first") return false end
	-- (Idle -> Create puts the character on the run's last frame: planning starts after that, from there)
	if E.mode == 1 then E.modes:request("create") elseif not E.paused then E.modes:request("pause") end
	if E.mode ~= 2 or not E.paused then self:setStatus("Couldn't enter Create") return false end
	self.running, self.replans, self.retries, self.tries = true, 0, 0, {}
	self.deaths, self.allowSuspects, self.dead = 0, false, false
	self.fails = {}
	if self.draw then self.draw:hide("autoFail") end
	E.autoDriving = true
	if not self:plan("Planning...") then self:stopRun(nil, true) return false end
	return true
end

-- true when shift lock can't be used in this game (or the player's settings turned it off)
function AutoComplete:noLock()
	if Pilot.isPhone() then return true end -- (3.32: phones have no shift lock, and without keypress it can't be switched)
	local ok, v = pcall(function() return Env.svc("Players").LocalPlayer.DevEnableMouseLock end)
	if ok and v == false then return true end
	local ok2, mode = pcall(function() return UserSettings():GetService("UserGameSettings").ControlMode end)
	return ok2 and mode == Enum.ControlMode.Classic
end

-- plans a route from the character to the target in slices over frames (status: the text shown meanwhile)
function AutoComplete:plan(status)
	local E = self.E
	local hrp = E.char and E.char.hrp
	if not (hrp and E.char.hum) then self:setStatus("Not standing on a part") return false end
	local body = E.trajectory:start(false)
	if not body then self:setStatus("Not standing on a part") return false end
	self.body = body
	-- (3.33: parts the character died on are never floors nor walked through; parts that look deadly neither, until a
	-- plan without them finds no way: then a plan with them, and a death on one marks it)
	self.danger = self.danger or Danger.new()
	local danger, allow = self.danger, self.allowSuspects
	self.suspectsAvoided = 0
	local map = Floors.Map.new({ E.char.model }, body.maxSlope, function(part)
		if danger:isKiller(part) then return true end
		if not allow and Danger.suspect(part) then self.suspectsAvoided = self.suspectsAvoided + 1 return true end
		return false
	end)
	local root = hrp.Position
	-- (3.44: the start floor is the one Roblox's standing rays find, so a character held up on a part's edge by a corner
	-- ray starts there; before, one ray straight down from the root missed every part the root wasn't over)
	local box = body.box or Vector3.new(2, 2, 1)
	local startFloor, startY = map:floorStanding(hrp.CFrame, box, (body.ground or 3) - box.Y / 2, body.ground, Sense)
	local how = startFloor and "standing rays" or nil
	if not startFloor then
		startFloor = map:floorUnder(root, (body.ground or 3) + 4)
		startY = startFloor and Floors.heightAt(startFloor, root.X, root.Z)
		how = startFloor and "one ray down" or nil
	end
	-- (3.44: climbing a truss or a ladder: the route starts on its top, after a first move that climbs on from where the
	-- character is, simmed from its real climbing state)
	local climbStep = nil
	if not startFloor and body.climb and body.climb.part then
		local top = map:floorOf(body.climb.part)
		if top and top.y > root.Y - (body.ground or 3) then
			startFloor = top
			local q = Floors.nearest(top, root - body.climb.n * 1.5, 0.5)
			startY = q.Y
			local feet = root - Vector3.new(0, body.ground or 3, 0)
			local mid = Vector3.new(top.c.X, root.Y, top.c.Z)
			climbStep = { kind = "climb", from = top, to = top, p = feet, q = q, time = 0, climbing = true }
			climbStep.rec = { name = "climbing", p = feet, aim = q, dir = -body.climb.n, run = false, climb = true, fromNow = true,
				span = Recipes.CLIMB_MAX, script = { { t = 0, toward = mid } } }
		end
	end
	-- (3.45: kept for the plan report, AutoComplete:report)
	self.lastPlan = { map = map, root = root, look = hrp.CFrame.LookVector, body = body, target = self.target, start = startFloor,
		how = climbStep and "climbing" or how or "none", time = os.clock() }
	if not startFloor then
		self:setStatus(body.climb and "Can't find the top of what you're climbing" or "Not standing on a part")
		return false
	end
	local target = self.target
	-- (3.30: a far target: only the next SEGMENT studs toward it are scanned and planned, then the next piece from
	-- there; parts that stream in on the way are found by the next scan)
	local away = target - root
	local legEnd, final = target, away.Magnitude <= AutoComplete.SEGMENT
	if not final then legEnd = root + away.Unit * AutoComplete.SEGMENT end
	self.legFinal, self.legStartDist = final, away.Magnitude
	local m = AutoComplete.MARGIN
	local lo = Vector3.new(math.min(root.X, legEnd.X), math.min(root.Y, legEnd.Y), math.min(root.Z, legEnd.Z)) - Vector3.new(m, m, m)
	local hi = Vector3.new(math.max(root.X, legEnd.X), math.max(root.Y, legEnd.Y), math.max(root.Z, legEnd.Z)) + Vector3.new(m, m, m)
	self.box = { lo = lo, hi = hi }
	local startPos = Vector3.new(root.X, Floors.inside(startFloor, root) and Floors.heightAt(startFloor, root.X, root.Z) or startY, root.Z)
	if climbStep then startPos = climbStep.q end
	self.startPos = startPos
	self.planning = true
	self.model = E.char.model
	self:setStatus(status or "Planning...", true)
	local opts = { noLock = self:noLock() }
	self.slice = { sliceEnd = 0, spent = 0 }
	self.budget = Pilot.isPhone() and AutoComplete.BUDGET_PHONE or AutoComplete.BUDGET
	self.dotsT = nil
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
		self.lastPlan.goal = goalFloor
		-- (a piece: to the scanned floor's point closest to the target)
		local goalPos = final and target or Floors.nearest(goalFloor, target, 0)
		local world = E.trajectory:world()
		if climbStep then
			local r = climbStep.rec
			climbStep.rec = nil
			local pts = Recipes.run(climbStep, r, body, world, slice)
			if not pts then return { steps = {}, reached = false, closest = (target - root).Magnitude, climbFailed = true } end
			climbStep.script, climbStep.time, climbStep.recipe = r.script, pts.t[#pts], r.name
			climbStep.recipes, climbStep.index, climbStep.points = { r }, 1, pts
			-- (the top as the climb reaches it: the route goes on from there)
			local last = pts[#pts]
			startPos = Vector3.new(last.X, Floors.heightAt(startFloor, last.X, last.Z), last.Z)
			climbStep.q = startPos
		end
		local search = Route.new(map, startFloor, startPos, goalFloor, goalPos, body, world, opts)
		self.search = search
		self.lastPlan.search = search
		search:run(slice)
		-- (3.41: no way: the blocked moves that would get closest, tried as squeezes past the poles, then the search again)
		local tries = 0
		while search.result and not search.result.reached and tries < Route.SQUEEZES do
			tries = tries + 1
			self:setStatus("Planning a squeeze past the poles...", true)
			local ok, c = search:squeeze(slice)
			if c == nil then break end
			if ok then
				slice.spent = 0
				search:run(slice)
			end
		end
		local res = search.result
		if res and climbStep then table.insert(res.steps, 1, climbStep) end
		return res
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
		if self.running then self:stopRun("Character changed") return end
		self:stop()
		self:setStatus("Character changed")
		return
	end
	local t0 = os.clock()
	self.slice.sliceEnd = t0 + (self.budget or AutoComplete.BUDGET)
	local ok, res = coroutine.resume(co)
	self.lastSlice = os.clock() - t0
	self.slice.spent = (self.slice.spent or 0) + self.lastSlice
	if not ok then
		if self.running then self:stopRun("Planning failed") else self:stop(); self:setStatus("Planning failed") end
		warn("TASpectrum Auto Complete: " .. tostring(res))
		return
	end
	if coroutine.status(co) ~= "dead" then self:drawDots() return end
	self:stop()
	-- (3.33: no way without the parts that look deadly: plan again with them)
	if self.running and res and not res.reached and not res.timedOut and self.legFinal and not self.allowSuspects
		and (self.suspectsAvoided or 0) > 0 then
		self.allowSuspects = true
		if not self:plan("Planning again: using parts that look dangerous") then self:stopRun(nil) end
		return
	end
	self.route = res
	-- (3.31: searched too long: the best part found so far, followed like a piece toward a far target)
	if res and res.timedOut and self.running then self.legFinal = false end
	if not res then
		self:setStatus("No way found")
	elseif not self.legFinal and self.running then
		self:setStatus("Route found: " .. #res.steps .. " moves (part of the way)", true)
	elseif res.reached then
		self:setStatus("Route found: " .. #res.steps .. " moves", true)
	else
		-- (3.44: why: the move that would have got closest and how it missed, Route.whyText)
		local why = Route.whyText(res.why)
		self:setStatus(string.format("No way found (closest %d studs)", math.floor(res.closest + 0.5)) .. (why and (": " .. why) or ""))
	end
	self:drawRoute()
	if self.running then self:follow() end
end

-- ------------------------------------------------------------------------------------------------ following
local CLIMBING = Enum.HumanoidStateType.Climbing
local JUMPING, FREEFALL = Enum.HumanoidStateType.Jumping, Enum.HumanoidStateType.Freefall

function AutoComplete:followStatus()
	local n = self.route and #self.route.steps or 0
	self:setStatus(string.format("Following route (move %d / %d)", self.drive and self.drive.index or 1, n), true)
end

-- starts following the route just planned (Create is paused on the character's frame)
function AutoComplete:follow()
	local E = self.E
	local res = self.route
	if not self.legFinal and res then
		-- (3.30: a piece toward a far target, reached or as close as it gets: followed if it gets PROGRESS closer)
		local last = res.steps[#res.steps]
		local left = last and last.q and (self.target - last.q).Magnitude or self.legStartDist
		if self.legStartDist - left < AutoComplete.PROGRESS then
			self:stopRun(string.format("No way found (closest %d studs)", math.floor(math.min(left, self.legStartDist) + 0.5)))
			return
		end
	elseif not (res and res.reached) then
		self:stopRun(nil) -- (the "No way found" status stays)
		return
	end
	self.drive = Drive.new(res.steps, self.body)
	self.pilot = self.pilot or Pilot.new(E)
	self.pilot.phone = Pilot.isPhone()
	if not self.unwatch then
		self.unwatch = self.pilot:watch(function() if self.running then self:stopRun("Stopped: you pressed a key") end end)
	end
	self.following, self.selfPaused, self.waitWindow, self.lastIndex, self.offT = true, false, false, 1, 0
	-- (3.41: a new plan, new tries: the counts and the best live try go with the old one)
	self.squeezeTries, self.squeezeBest, self.squeezeListed, self.squeezeSize = 0, nil, nil, nil
	self:drawRoute(1) -- (3.36: the first move thicker from the start)
	self.model = E.char.model
	self:followTouch()
	self.stepFrame = math.max(E.frame or 0, 1) -- (where the current move starts in the TAS (an empty run: its first frame): a failed try goes back there)
	if not self.followOff then
		self.followOff = E.pipe:add("PreRender", 238, "auto.follow", function(dt) self:followStep(dt) end, "autocomplete")
	end
	E.modes:request("unpause")
	if Touch.active(self.uis) and E.bus then E.bus:emit("status", "Tap the screen twice to stop") end
	self:followStatus()
end

-- one frame of following: the drive's decision for where the character is, done by the pilot
-- (an error stops the run at once, keys let go: the pipeline would only switch the module off after 5)
function AutoComplete:followStep(dt)
	if not self.following then return end
	local ok, err = pcall(self.followFrame, self, dt)
	if not ok then
		warn("TASpectrum Auto Complete: " .. tostring(err))
		self:stopRun("Following failed")
	end
end

function AutoComplete:followFrame(dt)
	local E = self.E
	if E.mode ~= 2 then self:stopRun("Stopped", true) return end
	if self.dead then self:afterDeath(dt) return end
	if E.char.model ~= self.model then self:stopRun("Character changed") return end
	local pilot = self.pilot
	if E.paused then
		if self.waitWindow then
			if Pilot.windowActive() then
				self.waitWindow, self.selfPaused = false, false
				E.modes:request("unpause")
				self:followStatus()
			end
			return
		end
		if not self.selfPaused then self:stopRun("Stopped") end
		return
	end
	self.waitWindow, self.selfPaused = false, false -- (unpaused: by us, or by the click that brought the window back)
	if not Pilot.windowActive() then
		pilot:releaseAll()
		self.waitWindow, self.selfPaused = true, true
		E.modes:request("pause")
		self:setStatus("Waiting for the Roblox window", true)
		return
	end
	if E.deferred then return end -- (the unpause finishes after the next Heartbeat)
	local hrp, hum = E.char.hrp, E.char.hum
	if not (hrp and hum) then self:stopRun("Character changed") return end
	if hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then self:died(hrp) return end
	local cam = workspace.CurrentCamera
	local state = hum:GetState()
	local onFloor = not Trajectory.airborne(state, hum.FloorMaterial, hrp.AssemblyLinearVelocity.Y)
	local s = { pos = hrp.Position, onFloor = onFloor, climbing = state == CLIMBING,
		jumped = state == CLIMBING or (not onFloor and (state == JUMPING or state == FREEFALL)), look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector,
		shiftLocked = pilot:shiftLocked(), dt = dt or 1 / 60, vy = hrp.AssemblyLinearVelocity.Y,
		vel = hrp.AssemblyLinearVelocity, lag = pilot:inputLag() }
	local c = self.drive:update(s)
	self.lastS, self.lastCmd = s, c -- (3.42: for the Pathfinder tab's debug rows)
	if c.event == "arrived" then
		-- (a shift-lock move last: keys let go and shift lock tapped off first, so the run ends with it off; 2 s at most)
		if self.lockedByRun and (pilot:shiftLocked() or pilot.tapT) then
			self.offT = (self.offT or 0) + s.dt
			if self.offT < AutoComplete.LOCK_OFF_TIME then pilot:apply({}, s.dt) return end
		end
		if not self.legFinal then self:nextPiece() return end
		self:stopRun("Arrived")
		return
	end
	if c.event == "stuck" then self:stopRun("Stuck: " .. tostring(c.reason)) return end
	if c.event == "replan" then self:recover(tostring(c.reason)) return end
	if c.event == "correct" then self:correct(c) return end
	if c.shiftLock then self.lockedByRun = true end
	pilot:apply(c, s.dt)
	pilot:turn(c.look, s.dt, hrp.Position + Vector3.new(0, 1.5, 0), c.snap, c.exact, c.camSeed)
	if self.drive.index ~= self.lastIndex then
		self.lastIndex, self.replans, self.retries, self.squeezeTries = self.drive.index, 0, 0, 0
		self.squeezeBest, self.squeezeListed, self.squeezeSize = nil, nil, nil
		self.stepFrame = E.tl:count()
		self:drawRoute(self.drive.index)
		self:followStatus()
	end
end

-- (3.30) the end of a piece toward a far target: pause and plan the next piece from here
function AutoComplete:nextPiece()
	local E = self.E
	self.pilot:releaseAll()
	self.following, self.selfPaused = false, true
	self.replans, self.retries = 0, 0
	E.modes:request("pause")
	if not self:plan("Planning the next piece...") then self:stopRun(nil) end
end

-- (3.29) the drive gave up on a move. A missed landing or a fall: back to the frame the move started on (the TAS
-- keeps no failed try) and the move again lined up, once; then a new plan from there. Anything else: a new plan from
-- here. More than WATCH_TRIES of these in WATCH_WINDOW s: stop
function AutoComplete:recover(reason)
	local E = self.E
	-- (3.36: a red cross where the move started)
	local st = self.drive and self.drive.steps and self.drive.steps[self.drive.index]
	if st and st.p then self:markFail(st.p + Vector3.new(0, self.body and self.body.ground or 3, 0)) end
	local now = os.clock()
	local kept = {}
	for _, t in ipairs(self.tries or {}) do if now - t <= AutoComplete.WATCH_WINDOW then kept[#kept + 1] = t end end
	kept[#kept + 1] = now
	self.tries = kept
	local f = self.stepFrame
	local rec = st and st.recipes and st.recipes[st.index or 1]
	-- (3.41: a squeeze's try is always taken back, stuck too: the next one starts where it did)
	local rewind = (reason == "missed the landing" or reason == "fell" or (rec and rec.squeeze))
		and f ~= nil and f >= 1
	if rewind then
		self.pilot:releaseAll()
		self.following, self.selfPaused = false, true
		E.modes:request("pause")
		if f <= E.tl:count() then E.modes:seek(f) end
	end
	-- (3.41: a squeeze: try, take back, adjust, in the game. Each try's score is its best point (Squeeze.score); the
	-- planned scripts are tried first, then nudges of the best try so far (Squeeze.nudge), smaller while none beats it)
	if rewind and rec and rec.squeeze and #st.recipes > 0 and (self.squeezeTries or 0) < AutoComplete.SQUEEZE_TRIES then
		self.squeezeTries = (self.squeezeTries or 0) + 1
		local sc = self.drive.tryScore or math.huge
		local best = self.squeezeBest
		if not best or sc < best.score then
			self.squeezeBest = { rec = rec, score = sc, at = self.drive.tryAt }
			self.squeezeSize = 1
		else
			self.squeezeSize = math.max(0.35, (self.squeezeSize or 1) * 0.95)
		end
		best = self.squeezeBest
		local listed = (self.squeezeListed or 1) + 1
		if listed <= #st.recipes and st.recipes[listed].squeeze and not st.recipes[listed].nudged then
			self.squeezeListed = listed
			st.index = listed
		else
			self.squeezeListed = math.huge
			local nr = table.clone(best.rec)
			nr.script, nr.pts, nr.nudged = Squeeze.nudge(best.rec.script, self.squeezeSize), nil, true
			st.recipes[st.index or 1] = nr
		end
		self.drive:retry(self.drive.index)
		self:setStatus(string.format("Trying the squeeze in the game (%d / %d, best %.2f): %s", self.squeezeTries,
			AutoComplete.SQUEEZE_TRIES, best.score, reason), true)
		self.following = true
		E.modes:request("unpause")
		return
	end
	if #kept > AutoComplete.WATCH_TRIES then self:stopRun("Stuck: too many tries (" .. reason .. ")") return end
	if rewind and (self.retries or 0) < AutoComplete.RETRIES then
		self.retries = (self.retries or 0) + 1
		self.drive:retry(self.drive.index)
		self:setStatus("Retrying: " .. reason, true)
		self.following = true
		E.modes:request("unpause")
		return
	end
	self:replan(reason)
end

-- (3.41) a squeeze off the sim's line: pause, search the rest of its script again from where the character is (the
-- paused frame: Squeeze.refine, a few frames of planning slices), take it when it gets there or closer than the line
-- left would, unpause. The TAS keeps nothing of the pause
function AutoComplete:correct(c)
	local E = self.E
	local drive = self.drive
	local step, rec = drive and drive.step, drive and drive.rec
	if not (step and rec and rec.squeeze) then return end
	self.following, self.selfPaused = false, true
	E.modes:request("pause")
	self:setStatus(string.format("Correcting the squeeze (%.2f studs off)", c.off or 0), true)
	self.slice = { sliceEnd = 0, spent = 0 }
	local slice = self.slice
	self.co = coroutine.create(function()
		coroutine.yield() -- (the pause lands first: the start is the paused frame)
		local st = E.trajectory:start(true)
		if not st then return nil end
		local span = math.max(0.3, (rec.span or Squeeze.SPAN) - c.clock)
		local script, score, best, pts = Squeeze.refine(rec, st, c.clock, step, self.body or st, E.trajectory:world(), slice, span)
		return { script = script, score = score, best = best, pts = pts }
	end)
	self.fixing = { clock = c.clock }
	self.planT = 0
	self.off = E.pipe:add("PreRender", 239, "auto.plan", function(dt) self:fixStep(dt) end, "autocomplete")
end

-- one frame's slice of a correction
function AutoComplete:fixStep(dt)
	local co = self.co
	if not co then return end
	local t0 = os.clock()
	self.slice.sliceEnd = t0 + (self.budget or AutoComplete.BUDGET)
	local ok, res = coroutine.resume(co)
	if not ok then
		warn("TASpectrum Auto Complete: " .. tostring(res))
		res = nil
	elseif coroutine.status(co) ~= "dead" then
		return
	end
	self:stop()
	local fix = self.fixing
	self.fixing = nil
	if not self.running then return end
	if res and res.script and res.score and res.score < (self.drive.rec.score or math.huge) + 0.25 then
		self.drive:correct(res.script, res.pts, res.best, fix.clock)
		self.drive.rec.score = res.score
	end
	self.following = true
	self:followStatus()
	self.E.modes:request("unpause")
end

-- drifted / missed / stuck: pause, plan again from here, follow that
function AutoComplete:replan(reason)
	local E = self.E
	self.pilot:releaseAll()
	self.replans = (self.replans or 0) + 1
	if self.replans > AutoComplete.MAX_REPLANS then self:stopRun("Stuck: " .. reason) return end
	self.following, self.selfPaused = false, true
	E.modes:request("pause")
	if not self:plan("Replanning: " .. reason) then self:stopRun(nil) end
end

-- ends the run: keys let go (shift lock back off if the run turned it on), Create paused unless noPause (Unload, Idle)
function AutoComplete:stopRun(status, noPause)
	local E = self.E
	local was = self.running
	self.running, self.following, self.waitWindow, self.selfPaused = false, false, false, false
	self.dead = false
	if self.touchConn then self.touchConn:Disconnect(); self.touchConn, self.touchHum = nil, nil end
	E.autoDriving = false
	if self.followOff then self.followOff(); self.followOff = nil end
	if self.unwatch then self.unwatch(); self.unwatch = nil end
	local pilot = self.pilot
	if pilot then
		pilot:releaseAll()
		-- (through the camera script, before the pause: a LeftShift tap is swallowed while paused)
		if self.lockedByRun and pilot:shiftLocked() and E.cs then pcall(E.cs.shiftlockSwitch, E.cs) end
	end
	self.lockedByRun = false
	if was and self.planning then self:stop() end
	if was and not noPause and E.mode == 2 and not E.paused then E.modes:request("pause") end
	if status then self:setStatus(status) end
	self:publish()
end

-- stops planning (the route found so far is not kept)
-- (3.33) what the character's body touches while following, with when (kill parts often kill on the first touch,
-- before the body stands on them)
function AutoComplete:followTouch()
	local hum = self.E.char.hum
	if not hum or self.touchHum == hum then return end
	if self.touchConn then self.touchConn:Disconnect() end
	self.touchHum, self.recentTouch = hum, {}
	local ok, c = pcall(function()
		return hum.Touched:Connect(function(part) if self.following then self.recentTouch[part] = os.clock() end end)
	end)
	self.touchConn = ok and c or nil
end

-- (3.33) the character died while following: the parts it touched are marked (those that look deadly, else every one
-- but the floors the route stood on), keys let go, Create paused; afterDeath waits for the respawn
function AutoComplete:died(hrp)
	local E = self.E
	self.pilot:releaseAll()
	self.deaths = (self.deaths or 0) + 1
	local safe = {}
	local steps = self.drive and self.drive.steps or {}
	for i = 1, math.min(self.drive and self.drive.index or 0, #steps) do
		local f = steps[i].from
		if f and f.part then safe[f.part] = true end
	end
	local touched = Danger.touching(self.model, hrp, self.body and self.body.ground)
	-- (and what the body touched in the last TOUCH_AGE s: Humanoid.Touched, followTouch)
	local seen = {}
	for _, p in ipairs(touched) do seen[p] = true end
	local now = os.clock()
	for p, t in pairs(self.recentTouch or {}) do
		if now - t <= AutoComplete.TOUCH_AGE and not seen[p] and p.Parent and not p:IsDescendantOf(self.model) then
			seen[p] = true
			touched[#touched + 1] = p
		end
	end
	local killers, sus = {}, {}
	for _, p in ipairs(touched) do
		if Danger.suspect(p) then sus[#sus + 1] = p elseif not safe[p] then killers[#killers + 1] = p end
	end
	if #sus > 0 then killers = sus end
	self.danger = self.danger or Danger.new()
	for _, p in ipairs(killers) do self.danger:mark(p) end
	if hrp then self:markFail(hrp.Position) end -- (3.36: a red cross where it died)
	local name = killers[1] and killers[1].Name or nil
	self.deathReason = name and ("died on " .. name) or "died"
	E.modes:request("pause")
	if self.deaths > AutoComplete.MAX_DEATHS then self:stopRun("Stuck: died " .. self.deaths .. " times") return end
	self.dead, self.deadT, self.selfPaused = true, 0, true
	self:setStatus((name and ("Died on " .. name) or "Died") .. ": going back")
end

-- (3.33) waiting for the respawn: then back to where the move started in the TAS (the frames after it, the death
-- with them, are cut when it goes on) and a plan around the part
function AutoComplete:afterDeath(dt)
	local E = self.E
	self.deadT = (self.deadT or 0) + (dt or 0)
	local hum = E.char.hum
	if E.char.model ~= self.model and E.char:loaded() and hum and hum.Health > 0 then
		self.dead = false
		self.model = E.char.model
		self:followTouch()
		if not E.paused then E.modes:request("pause") end
		local f = self.stepFrame
		if f and f >= 1 and f <= E.tl:count() then E.modes:seek(f) end
		self:replan(self.deathReason or "died")
		return
	end
	if self.deadT > AutoComplete.RESPAWN_WAIT then self:stopRun("Character died") end
end

-- (3.31) the planning dots: where the character would stand on the floors the search has finished, at most MAX_DOTS
-- (spread over all of them), redrawn every DOTS_EVERY s, as short upright strokes in the jump colour
function AutoComplete:drawDots()
	if not self:showing() then return end
	local s = self.search
	local t = self.planT or 0
	if not (s and s.order and s.at) or (self.dotsT and t - self.dotsT < AutoComplete.DOTS_EVERY) then return end
	local d = self:canvas()
	if not d then return end
	self.dotsT = t
	local order, n = s.order, #s.order
	local every = math.max(1, math.ceil(n / AutoComplete.MAX_DOTS))
	local up = Vector3.new(0, (self.body and self.body.ground or 3), 0)
	local tall = Vector3.new(0, 0.6, 0)
	local pts = {}
	for i = n, 1, -every do
		local p = s.at[order[i]]
		if p then pts[#pts + 1] = p + up; pts[#pts + 1] = p + up + tall; pts[#pts + 1] = false end
	end
	d:line("autoDots", pts, self:kindColor("jump"), self:thickness(), false)
	-- (3.43: the sim the search is running now (Recipes.last), in blue, as Baritone draws the path it is trying)
	local try = Recipes.last
	if Squeeze.last and (Squeeze.lastT or 0) > (Recipes.lastT or 0) then try = Squeeze.last end
	if try and try ~= self.tryDrawn and #try > 1 then
		self.tryDrawn = try
		d:line("autoTry", try, AutoComplete.TRY_COLOR, self:thickness(), false)
	end
end

function AutoComplete:stop()
	self.co = nil
	self.planning = false
	self.lastOrder = self.search and self.search.order or nil -- (for the tests: what the dots were drawn from)
	if self.search then self.lastSims, self.lastPlanT = self.search.sims or 0, self.planT or 0 end -- (3.42: debug rows)
	self.search = nil
	if self.draw then self.draw:hide("autoDots"); self.draw:hide("autoTry") end
	self.tryDrawn, Recipes.last, Squeeze.last = nil, nil, nil
	if self.off then self.off(); self.off = nil end
	self:showOverlay(false)
	self:publish()
end

function AutoComplete:clear()
	self:stopRun(nil)
	self:stop()
	self.picking = false
	self.target, self.route = nil, nil
	self.fails = {}
	self:undraw(false)
	self:setStatus("")
end

-- ------------------------------------------------------------------------------------------------ plan report
-- (3.45) the last plan as text, for the Pathfinder tab's Copy report: the character, the target, the start and goal
-- floors, the result and why, the moves that failed, and the parts in the scanned box nearest the line from the
-- character to the target (name, class, shape, size, position, rotation, CanCollide), enough to build the place again
-- in a test
AutoComplete.REPORT_PARTS = 120
local function v3(v) return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z) end
local function partLine(p)
	local ok, line = pcall(function()
		local rx, ry, rz = p.CFrame:ToOrientation()
		local shape = p:IsA("Part") and tostring(p.Shape.Name) or "-"
		return string.format("%s|%s|%s|size %s|pos %s|rot %.1f,%.1f,%.1f|collide %s|parent %s", p.Name, p.ClassName, shape,
			v3(p.Size), v3(p.Position), math.deg(rx), math.deg(ry), math.deg(rz), tostring(p.CanCollide),
			p.Parent and p.Parent.Name or "-")
	end)
	return ok and line or tostring(p)
end

function AutoComplete:report()
	local lp = self.lastPlan
	if not lp then return nil end
	local out = {}
	local function add(...) out[#out + 1] = table.concat({ ... }, " ") end
	local placeId = 0
	pcall(function() placeId = game.PlaceId end)
	add("TASpectrum", tostring(CONFIG.VERSION), "plan report, place", tostring(placeId))
	local b = lp.body or {}
	add("root", v3(lp.root), "look", v3(lp.look), "state", tostring(b.state), "climb", tostring(b.climb ~= nil))
	add("ground", tostring(b.ground), "box", b.box and v3(b.box) or "-", "walk", tostring(b.walkSpeed), "jump",
		tostring(b.jumpSpeed), "gravity", tostring(b.gravity), "maxSlope", tostring(b.maxSlope))
	add("target", lp.target and v3(lp.target) or "-")
	add("start", lp.start and partLine(lp.start.part) or "none", "found by", tostring(lp.how))
	add("goal", lp.goal and partLine(lp.goal.part) or "none")
	add("status", tostring(self.status))
	local search = lp.search
	local fails = search and search.fails or {}
	add("fails", tostring(#fails), "sims", tostring(search and search.sims or 0))
	for i = 1, math.min(#fails, 40) do
		local f = fails[i]
		add(" ", f.a and f.a.part and f.a.part.Name or "?", "->", f.b and f.b.part and f.b.part.Name or "?", tostring(f.kind),
			tostring(f.miss), f.part and f.part.Name or "")
	end
	-- (the parts in the scanned box, nearest the line first)
	local parts = {}
	local seen = {}
	for part in pairs(lp.map and lp.map.byPart or {}) do
		if typeof(part) == "Instance" and not seen[part] then seen[part] = true; parts[#parts + 1] = part end
	end
	local a, t = lp.root, lp.target or lp.root
	local ab = t - a
	local function dist(p)
		local ok, d = pcall(function()
			local k = ab.Magnitude > 1e-6 and math.clamp((p.Position - a):Dot(ab) / ab:Dot(ab), 0, 1) or 0
			return (p.Position - (a + ab * k)).Magnitude
		end)
		return ok and d or math.huge
	end
	table.sort(parts, function(x, y) return dist(x) < dist(y) end)
	add("parts", tostring(#parts), "(nearest " .. AutoComplete.REPORT_PARTS .. ")")
	for i = 1, math.min(#parts, AutoComplete.REPORT_PARTS) do add(" ", partLine(parts[i])) end
	return table.concat(out, "\n")
end

-- copies the report: the clipboard of the executor (setclipboard)
function AutoComplete:copyReport()
	local text = self:report()
	if not text then self:setStatus("Nothing planned yet: press Start first") return false end
	if not Env.setclipboard then self:setStatus("This executor can't copy to the clipboard") return false end
	local ok = pcall(Env.setclipboard, text)
	self:setStatus(ok and "Plan report copied" or "Couldn't copy the plan report")
	return ok
end

-- ------------------------------------------------------------------------------------------------ debug rows
-- (3.42) what the Pathfinder tab shows under its buttons: { { name, value }, ... }, read a few times a second. 3.43: six
-- rows of what matters (the position, speed, floors searched and the counts that were nearly always 0 went: a count
-- shows in its row only once it isn't 0)
AutoComplete.DEBUG_ROWS = { "Doing", "Move", "Keys", "Target", "Plan", "Status" }

local KIND_DOING = { walk = "Walking", jump = "Jumping", fall = "Dropping down", climb = "Climbing", hop = "Wallhopping",
	wrap = "Wrapping round a part" }

local function fmt1(x) return string.format("%.1f", x) end

-- what the run does right now, in words
function AutoComplete:doing()
	if self.picking then return "Picking a target" end
	if self.fixing then return "Calculating a correction" end
	if self.planning then return "Calculating the route" end
	if not self.running then return "Idle" end
	if self.dead then return "Waiting for the respawn" end
	if self.waitWindow then return "Waiting for the Roblox window" end
	local d = self.drive
	if not (d and d.step) then return "Starting" end
	local st, ph = d.step, d.phase
	local s = self.lastS
	if ph == "approach" then return "Travelling to the takeoff point" end
	if ph == "lineup" then return "Lining up the camera" end
	if ph == "walk" then return "Walking to the point" end
	if st.recipe == "squeeze" then return "Squeezing past the poles" end
	local what = KIND_DOING[st.kind] or "Moving"
	if st.kind == "jump" and s and s.onFloor and ph == "script" then what = "Running to the jump" end
	if st.kind == "climb" and s and not s.climbing and s.onFloor then what = "Walking to the truss" end
	if ph == "air" and st.kind ~= "climb" then what = what .. " (in the air)" end
	return what
end

function AutoComplete:debugRows()
	local E = self.E
	local rows = {}
	local function add(name, value) rows[#rows + 1] = { name, value } end
	local dots = self.planning and string.rep(".", math.floor((self.planT or 0) / AutoComplete.DOT_TIME) % 3 + 1) or ""
	add("Doing", self:doing() .. dots)
	local d, n = self.drive, self.route and #self.route.steps or 0
	if self.running and d and d.step then
		local st = d.step
		local how = st.recipe and (" (" .. tostring(st.recipe) .. ")") or ""
		local tries = (self.squeezeTries or 0) > 0 and string.format(", try %d / %d", self.squeezeTries, AutoComplete.SQUEEZE_TRIES or 0) or ""
		add("Move", string.format("%d / %d: %s%s%s", d.index or 1, n, tostring(st.kind), how, tries))
	elseif n > 0 then
		add("Move", string.format("%d moves planned", n))
	else
		add("Move", "-")
	end
	local c = self.following and self.lastCmd
	if c then
		local keys = {}
		for _, k in ipairs({ { "w", "W" }, { "a", "A" }, { "s", "S" }, { "d", "D" }, { "space", "Space" }, { "shiftLock", "Shift lock" } }) do
			if c[k[1]] then keys[#keys + 1] = k[2] end
		end
		add("Keys", #keys > 0 and table.concat(keys, " ") or "none")
	else
		add("Keys", "-")
	end
	local hrp = E.char and E.char.hrp
	if hrp and self.target then
		add("Target", fmt1((self.target - hrp.Position).Magnitude) .. " studs away")
	else
		add("Target", self.target and "set" or "none (Pick target)")
	end
	local extra = ""
	if (self.replans or 0) > 0 or (self.retries or 0) > 0 then extra = extra .. string.format(", %d replans", (self.replans or 0) + (self.retries or 0)) end
	if (self.deaths or 0) > 0 then extra = extra .. string.format(", %d deaths", self.deaths) end
	if self.planning then
		add("Plan", string.format("%s s so far, %d sims", fmt1(self.planT or 0), self.search and self.search.sims or 0) .. extra)
	elseif self.route then
		add("Plan", string.format("%d moves in %s s, %d sims", n, fmt1(self.lastPlanT or 0), self.lastSims or 0) .. extra)
	else
		add("Plan", extra ~= "" and extra:sub(3) or "-")
	end
	add("Status", self.status ~= "" and self.status or "-")
	return rows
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

-- (3.36) whether Show Auto Complete Path is on
function AutoComplete:showing()
	local s = self.E.settings
	return not s or s:on("showAutoPath")
end

-- (3.36) a move type's colour: walk and jump the TAS path's, the rest their own (KIND_COLORS)
function AutoComplete:kindColor(kind)
	local walk, jump = self:colors()
	if kind == "walk" then return walk end
	return AutoComplete.KIND_COLORS[kind] or jump
end

-- (3.36) Trajectory Thickness, PHONE_THICK times on a phone (where the lines are boxes)
function AutoComplete:thickness()
	local _, _, th = self:colors()
	th = tonumber(th) or 6
	if self.E.trajectory and self.E.trajectory.touchOnly then th = th * AutoComplete.PHONE_THICK end
	return th
end

function AutoComplete:drawTarget()
	if not self:showing() then return end
	local d = self:canvas()
	if not (d and self.target) then return end
	local t = self.target
	local r = 1.5 -- (3.36: 3 studs across, was 2)
	d:line("autoTarget", { t - Vector3.xAxis * r, t + Vector3.xAxis * r, false, t - Vector3.yAxis * r, t + Vector3.yAxis * r,
		false, t - Vector3.zAxis * r, t + Vector3.zAxis * r }, self:kindColor("jump"), self:thickness(), false)
end

-- (from: the first step drawn, while following: the moves already done aren't, and step `from` is drawn again on
-- top, NOW_THICK times as thick)
function AutoComplete:drawRoute(from)
	if not self:showing() then return end
	local d = self:canvas()
	if not d then return end
	if not (self.route and self.route.steps) then
		for _, id in ipairs(ROUTE_IDS) do d:hide(id) end
		return
	end
	local steps = self.route.steps
	if from and from > 1 then
		local rest = {}
		for i = from, #steps do rest[#rest + 1] = steps[i] end
		steps = rest
	end
	local body = self.body or { ground = 3 }
	local lines = Route.lines(steps, body)
	local th = self:thickness()
	local drawn = {}
	for kind, pts in pairs(lines) do
		local id = KIND_IDS[kind] or ("auto_" .. kind)
		drawn[id] = true
		d:line(id, pts, self:kindColor(kind), th, false)
	end
	for _, id in ipairs(ROUTE_IDS) do if not drawn[id] and id ~= "autoNow" then d:hide(id) end end
	-- (the current move: its own line again, thicker)
	local now = from and steps[1]
	if now then
		local one = Route.lines({ now }, body)
		d:line("autoNow", one[now.kind] or one.walk, self:kindColor(now.kind), math.min(16, th * AutoComplete.NOW_THICK), false)
	else
		d:hide("autoNow")
	end
	self:drawTarget()
	self:drawFails()
end

-- (3.36) a red cross at pos (a move that failed, a death); MAX_FAILS at most, the oldest go
function AutoComplete:markFail(pos)
	self.fails = self.fails or {}
	self.fails[#self.fails + 1] = pos
	while #self.fails > AutoComplete.MAX_FAILS do table.remove(self.fails, 1) end
	self:drawFails()
end

function AutoComplete:drawFails()
	if not self:showing() then return end
	local fails = self.fails or {}
	if #fails == 0 then
		if self.draw then self.draw:hide("autoFail") end
		return
	end
	local d = self:canvas()
	if not d then return end
	local a, b = Vector3.new(0.7, 0.7, 0.7), Vector3.new(-0.7, 0.7, 0.7)
	local pts = {}
	for _, p in ipairs(fails) do
		pts[#pts + 1] = p - a; pts[#pts + 1] = p + a; pts[#pts + 1] = false
		pts[#pts + 1] = p - b; pts[#pts + 1] = p + b; pts[#pts + 1] = false
	end
	d:line("autoFail", pts, AutoComplete.FAIL_COLOR, self:thickness(), false)
end

-- (3.36) after Show Auto Complete Path changed: everything drawn again, or hidden
function AutoComplete:redraw()
	if not self:showing() then
		if self.draw then self.draw:hide() end
		return
	end
	if not self.draw and not self.target and not self.route and #(self.fails or {}) == 0 then return end
	self:drawRoute(self.following and self.drive and self.drive.index or nil)
	self:drawTarget()
	self:drawFails()
end

function AutoComplete:undraw(destroy)
	if self.draw then
		if destroy then self.draw:destroy(); self.draw = nil else self.draw:hide() end
	end
	if destroy and self.gui then pcall(function() self.gui:Destroy() end); self.gui = nil end
end

return AutoComplete
