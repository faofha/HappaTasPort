-- ================================================================================================
--  PATHFINDER  (TASpectrum world, 3.22, docs/superpowers/specs/2026-12-14-auto-complete-design.md), step 1: the
--  target is a spot the user clicks; Start plans a route of walks, jumps and falls from the floor under the character
--  to it (world/auto/route over world/auto/floors, every jump / fall checked in the trajectory sim) and draws it in the
--  TAS path's colours. 3.24: Start enters Create (paused), plans, then unpauses and follows the route with real key
--  presses (world/auto/drive decides, world/auto/pilot presses and turns the camera) at 1x, recorded as a normal
--  TAS; drifting, a missed landing or getting stuck plans again from where the character is (MAX_REPLANS in a row at
--  most); Stop, a pause, a key the user presses or a respawn hand control back. Planning runs in a coroutine resumed
--  once a frame for at most BUDGET seconds; the pipe handlers exist only while planning / following, so an unused
--  Pathfinder costs nothing per frame.
-- ================================================================================================
local Env = import("platform/env")
local Draw = import("world/trajectory/draw")
local Trajectory = import("world/trajectory")
local Floors = import("world/auto/floors")
local Route = import("world/auto/route")
local Known = import("world/auto/known")
local Way = import("world/auto/waymap")
local Drive = import("world/auto/drive")
local CamPlan = import("world/auto/camplan")
local Pilot = import("world/auto/pilot")
local Touch = import("ui/touch")
local Danger = import("world/auto/danger")
local Squeeze = import("world/auto/squeeze")
local Bounce = import("world/auto/bounce")
local Lodge = import("world/auto/lodge")
local Recipes = import("world/auto/recipes")
local Sense = import("world/trajectory/sense")
local CONFIG = import("config")

local AutoComplete = { name = "autocomplete", order = 71 }
AutoComplete.__index = AutoComplete
-- (3.5: Search Power: seconds of planning a frame gets, and how many times as long it looks before it gives up; less on a
-- phone. Planning in a run has the game paused, and none is done while it moves)
AutoComplete.POWER = { Normal = { 0.003, 1 }, High = { 0.008, 2 }, Max = { 0.015, 4 } }
-- (a phone: its frames are longer, its processor slower: more seconds of looking, or the ones on the hard moves come too late.
-- The game stands paused meanwhile)
AutoComplete.POWER_PHONE = { Normal = { 0.004, 1.5 }, High = { 0.007, 3 }, Max = { 0.012, 5 } }
AutoComplete.MAX_DEATHS = 5 -- (3.33: deaths in one run before it stops)
AutoComplete.RESPAWN_WAIT = 20 -- (3.33: seconds to wait for Roblox's respawn after a death)
AutoComplete.HARM_MOST = 0.5 -- (3.5: a damage brick that takes this share of the health or more is never stepped on)
AutoComplete.HEALTH_SPARE = 20 -- (3.5: health to spare over what the damage bricks ahead cost: a landing can touch one twice)
AutoComplete.REGEN, AutoComplete.RUN_SPARE = 0.01, 10 -- (3.5: the share of its health a character gets back a second (Roblox's own Health script),
-- and the health a replay of the run keeps to spare over what the bricks ahead cost it: AutoComplete:runHealth)
AutoComplete.HIT_LAG = 0.25 -- (3.5: seconds after going on from a pause in which a loss is the pause's own: the brick touched once more)
AutoComplete.HEAL_WAIT = 5 -- (3.5: seconds without any healing after which it goes on all the same)
AutoComplete.SLIP = 0.35 -- (3.5: seconds on a floor after a landing before it fell off that count as a landing that didn't hold)
AutoComplete.TOUCH_AGE = 1 -- (3.33: seconds a part the body touched counts as a cause of a death)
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
AutoComplete.FOCUS_CLICK = 0.3 -- (3.5: seconds after the Roblox window came to the front in which a click only did that)
AutoComplete.TAP_WINDOW = 1 -- (seconds: two taps within it cancel on a phone, as Test's quit)
AutoComplete.FREE_MOST, AutoComplete.FREE_STEP, AutoComplete.FREE_FRAMES = 0.012, 0.001, 6 -- (3.5: AutoComplete:share)
AutoComplete.FREE_SLOWER, AutoComplete.FREE_LOOK = 1.05, 2
AutoComplete.MAX_REPLANS = 5
AutoComplete.SEGMENT = 200 -- (3.30: studs: a target further away is planned a piece this long at a time)
AutoComplete.LEG = 20 -- (3.5: seconds of the way ahead a piece covers at most)
AutoComplete.PIECE_TIME = 4 -- (3.5: a part of the way worth so many seconds is followed before jumps are looked for further on)
AutoComplete.SPOTS, AutoComplete.SPOT_TRIES = 10, 2 -- (3.5: the last platforms kept to go back to from a dead end, and how often to each)
AutoComplete.MAX_BACKS, AutoComplete.BACKS_OVER = 5, 10 -- (3.5: times it goes back until it got so many platforms on)
AutoComplete.BACK_SAVES = 5 -- (3.5: seconds of the way going back has to save)
AutoComplete.TIGHT_LOOKS = 3 -- (3.5: times a tight move whose ways all missed is looked for again)
AutoComplete.HANG_SETTLE = 0.12 -- (seconds paused before it goes on from there)
AutoComplete.HANG_TRIES, AutoComplete.HANG_LOOKS = 6, 4 -- (3.5: tries a leg off a truss's side gets from where it hangs, and how often
-- other ways are looked for from there before the whole move starts again)
AutoComplete.LODGE_LOOKS = 2 -- (3.5: that for a lodge: live four took 78 s where it hung too low, and from higher up the next try had one in 8)
AutoComplete.LODGE_VAIN = 3 -- (hangs in a lodge without a way out after which the whole move is worked out again)
AutoComplete.SAMPLE_TRIES = 10 -- (3.5: tries in the game a sampled jump gets: each of its ways, then again)
AutoComplete.SAME_TRIES = 4 -- (3.5: and each way at most: live one that missed 4 times missed all 10)
AutoComplete.RETRIES = 1 -- (3.29: a missed landing or a fall: the move tried again lined up, from its rewound start)
AutoComplete.SQUEEZE_LOOK, AutoComplete.SQUEEZE_FAR = 12, 3 -- (3.5: after so many tries none within so many studs: another way)
AutoComplete.SQUEEZE_TRIES = 120 -- (3.41: a squeeze (world/auto/squeeze) missed in the game: rewound and its next script
-- tried, round the list, this many times at most before a new plan)
AutoComplete.WATCH_TRIES, AutoComplete.WATCH_WINDOW = 8, 30 -- (3.29: more tries than this in this many seconds: stop)
AutoComplete.LOCK_OFF_TIME = 2 -- (seconds an arrival waits for shift lock to switch off) -- (plans in a row from the same move before it gives up)

local PATH_COLOR, PATH_JUMP = Color3.fromRGB(0, 170, 255), Color3.fromRGB(255, 220, 0)

function AutoComplete.new(E)
	local self = setmetatable({ E = E, uis = Env.svc("UserInputService"), target = nil, status = "", route = nil,
		picking = false, planning = false, co = nil, off = nil, gui = nil, draw = nil, lastSlice = 0 }, AutoComplete)
	E.life:own(function() self:stopRun(nil, true); self:stop(); self:undraw(true) end)
	-- (3.36: Show Pathfinder Path switched: everything hidden, or drawn again)
	if E.settings and E.settings.changed then
		for _, key in ipairs({ "showAutoPath", "autoPathColor", "autoPathJumpColor", "autoPlanColor" }) do
			E.life:own(E.settings:changed(key, function() self:redraw() end))
		end
	end
	if self.uis then
		pcall(function() E.life:connect(self.uis.WindowFocused, function() self.focusAt = os.clock() end) end)
		E.life:connect(self.uis.TouchTap, function(positions, proc) self:tap(proc, positions) end)
	end
	return self
end

-- the status (Pathfinder's own text); also on the status line (toast / bottom text) unless quiet (progress)
function AutoComplete:setStatus(text, quiet)
	self.status = text
	if self.E.bus then
		self.E.bus:emit("autoStatus", text)
		if not quiet and text ~= "" then self.E.bus:emit("status", text) end
	end
	self:publish()
end

-- (3.5) the seconds of planning a frame gets, and how much longer it looks (Search Power)
function AutoComplete:power()
	local levels = Pilot.isPhone() and AutoComplete.POWER_PHONE or AutoComplete.POWER
	local p = levels[self.E.settings:get("searchPower")] or levels.Normal
	return p[1], p[2]
end

-- (3.5) the seconds this frame's planning may take (now: os.clock): Search Power's, and what the frame has left over. At a frame
-- rate cap most of a frame is waiting: it takes FREE_STEP more every FREE_FRAMES frames until they get longer than they are without
-- (looked at first, soon again, then every FREE_LOOK s), then less at once. What it learnt goes for the next plan too
function AutoComplete:share(now)
	local base, f = self:power(), self.free
	if not f then
		f = { extra = 0, most = AutoComplete.FREE_MOST, again = 0, look = -math.huge, every = AutoComplete.FREE_LOOK / 8 }
		self.free = f
	end
	if not f.at or now - f.at > 0.5 or now < f.at then
		f.t, f.n, f.at = 0, 0, now
		f.plain = f.frame == nil or f.at > f.look
		return base + (f.plain and 0 or f.extra)
	end
	f.t, f.n, f.at = f.t + now - f.at, f.n + 1, now
	if f.n >= AutoComplete.FREE_FRAMES then
		local frame = f.t / f.n
		f.t, f.n = 0, 0
		if f.plain then
			f.frame, f.plain, f.look = frame, false, now + f.every
			f.every = math.min(AutoComplete.FREE_LOOK, f.every * 2)
		elseif frame > f.frame * AutoComplete.FREE_SLOWER then
			f.most, f.again = f.extra * 0.8, now + 2 * AutoComplete.FREE_LOOK
			f.extra = f.extra > AutoComplete.FREE_STEP and f.extra * 0.6 or 0
		else
			if now > f.again then f.most = AutoComplete.FREE_MOST end
			f.extra = math.min(f.most, f.extra + AutoComplete.FREE_STEP)
		end
		if now > f.look then f.plain = true end
	end
	return base + (f.plain and 0 or f.extra)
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
	-- (3.5: the click that brings Roblox back in front during a run isn't a Pause click)
	if self.running and self.focusAt and inp.UserInputType == Enum.UserInputType.MouseButton1 and os.clock() - self.focusAt < AutoComplete.FOCUS_CLICK then
		return true
	end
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

-- (3.5) a key pressed while planning asks first, a second one within ASK_WINDOW s cancels it (as Delete TAS asks). frame.lua
-- calls this before the key's own control; not while typing; 3.42: not the menu key. true: the key only asked or
-- cancelled, its control isn't run (it would leave the frame the plan starts from)
AutoComplete.ASK_WINDOW = 2
function AutoComplete:cancelInput(inp)
	if not self.planning or inp.UserInputType ~= Enum.UserInputType.Keyboard or self:ownInput(inp) then return false end
	if self:askCancel() then self:cancel() end
	return true
end

-- true: asked just before, go on; else it asks
function AutoComplete:askCancel()
	local now = os.clock()
	if self.askedAt and now - self.askedAt <= AutoComplete.ASK_WINDOW then self.askedAt = nil return true end
	self.askedAt = now
	if self.E.bus then self.E.bus:emit("status", "Cancel Pathfinder? Press again to confirm") end
	return false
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
	self.askedAt = nil
	if not self.target then self:setStatus("Pick a target first") return false end
	if E.mode == 3 then self:setStatus("Leave Test first") return false end
	-- (3.5: Roblox takes no movement keys while its menu is open: the run would only say "stuck")
	local gs = Env.svc("GuiService")
	if gs and gs.MenuIsOpen then self:setStatus("Close the Roblox menu first") return false end
	-- (Idle -> Create puts the character on the run's last frame: planning starts after that, from there)
	if E.mode == 1 then E.modes:request("create") elseif not E.paused then E.modes:request("pause") end
	if E.mode ~= 2 or not E.paused then self:setStatus("Couldn't enter Create") return false end
	self.running, self.replans, self.retries, self.tries = true, 0, 0, {}
	if self.pilot then self.pilot.arc = nil end
	self.lockWas = E.cs ~= nil and select(2, pcall(E.cs.isShiftlocked, E.cs)) == true -- (3.5: shift lock is left as it was)
	self.deaths, self.allowSuspects, self.dead, self.noHeal = 0, false, false, false
	self.fails, self.barList = {}, nil
	self.way, self.toGo, self.ahead, self.spots, self.backs, self.pieces = nil, nil, nil, {}, 0, 0
	if self.draw then self.draw:hide("autoFail") end
	E.autoDriving = true
	E.inputs:setFake(self.uis.MouseEnabled == true and not Pilot.isPhone()) -- (3.5)
	if not self:plan("Planning...") then self:stopRun(nil, true) return false end
	return true
end

-- true when shift lock can't be used in this game (or the player's settings turned it off)
function AutoComplete:noLock()
	local ok, v = pcall(function() return Env.svc("Players").LocalPlayer.DevEnableMouseLock end)
	if ok and v == false then return true end
	-- (3.5: a phone has it too, switched through the camera script, not with a key: the jumps between walls need it)
	if Pilot.isPhone() then return false end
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
	-- (3.5: the kit's damage bricks say what they cost: floors with a price, unless one touch takes half the health)
	local danger, allow = self.danger, self.allowSuspects
	local most = AutoComplete.HARM_MOST * (E.char.hum.MaxHealth or 100)
	self.suspectsAvoided = 0
	self.spots, self.pieces = self.spots or {}, self.pieces or 0
	local function avoid(part)
		if danger:isKiller(part) then return true end
		local cost = Danger.damage(part)
		if cost then return cost >= most or (cost > 0 and cost) end
		if not allow and Danger.suspect(part) then self.suspectsAvoided = self.suspectsAvoided + 1 return true end
		return false
	end
	local map = Floors.Map.new({ E.char.model }, body.maxSlope, avoid)
	local root = hrp.Position
	-- (3.44: the start floor is the one Roblox's standing rays find, so a character held up on a part's edge by a corner
	-- ray starts there; before, one ray straight down from the root missed every part the root wasn't over)
	local box = body.box or Vector3.new(2, 2, 1)
	local startFloor, startY = map:floorStanding(hrp.CFrame, box, (body.ground or 3) - box.Y / 2, body.ground, Sense)
	if not startFloor then
		startFloor = map:floorUnder(root, (body.ground or 3) + 4)
		startY = startFloor and Floors.heightAt(startFloor, root.X, root.Z)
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
	if not startFloor then
		self:setStatus(body.climb and "Can't find the top of what you're climbing" or "Not standing on a part")
		return false
	end
	self.startDist = (self.target - root).Magnitude
	local startPos = Vector3.new(root.X, Floors.inside(startFloor, root) and Floors.heightAt(startFloor, root.X, root.Z) or startY, root.Z)
	if climbStep then startPos = climbStep.q end
	self.startPos = startPos
	self.planning = true
	self.model = E.char.model
	self:setStatus(status or "Planning...", true)
	self.slice = { sliceEnd = 0, spent = 0 }
	self.dotsT = nil
	local p = { map = map, body = body, root = root, start = startFloor, pos = startPos, climb = climbStep, avoid = avoid,
		world = E.trajectory:world() }
	self.co = coroutine.create(function() return self:work(p) end)
	self.planT, self.lastTap = 0, nil
	self:showOverlay(true)
	self.off = E.pipe:add("PreRender", 239, "auto.plan", function(dt) self:step(dt) end, "autocomplete")
	return true
end

-- (3.5) the way ahead to the target (world/auto/waymap): made once a run, over the platforms of everything round the start and
-- the target; before every plan after that what came in since joins, and what came of the jumps tried counts
function AutoComplete:findWay(p)
	local way, slice = self.way, self.slice
	if way then
		way.world = p.world
		local r = Vector3.new(AutoComplete.SEGMENT, AutoComplete.SEGMENT, AutoComplete.SEGMENT)
		way:grow(p.root - r, p.root + r, slice)
	else
		way = Way.far(Floors.Map.new({ self.E.char.model }, p.body.maxSlope, p.avoid), p.body, p.root, self.target, p.world,
			{ known = self.known, barred = function(a, b) return self:barLevel(a, b) end }, slice)
		self.way = way
	end
	way:solve(slice)
	-- (how far it still is, for the Pathfinder tab, and the spots to draw)
	local list, there = way:ahead(p.start, p.pos)
	self.toGo = { n = #list, there = there }
	self.ahead = {}
	for i, l in ipairs(list) do self.ahead[i] = Vector3.new(l.qx, l.yb, l.qz) end
end

-- a search from the character's platform: along the next leg of the way ahead, or (without one yet) straight to a near target
function AutoComplete:newSearch(p)
	local slice, way, target, map = self.slice, self.way, self.target, p.map
	local lo, hi, goal, goalPos
	local opts = { noLock = self:noLock(), known = self.known, barred = self.barList and function(a, b) return self:barLevel(a, b) end or nil,
		patience = true, more = select(2, self:power()), yaw = workspace.CurrentCamera and CamPlan.yawOf(workspace.CurrentCamera.CFrame.LookVector) }
	if way then
		local leg = way:leg(p.start, p.pos, AutoComplete.LEG, AutoComplete.SEGMENT)
		lo, hi, goal, goalPos = leg.lo, leg.hi, leg.floor, not leg.last and leg.at or target
		if not leg.last then opts.leg = leg.gain or AutoComplete.LEG end
	else
		local m = Vector3.new(AutoComplete.MARGIN, AutoComplete.MARGIN, AutoComplete.MARGIN)
		lo, hi = p.root:Min(target) - m, p.root:Max(target) + m
	end
	self.box = { lo = lo, hi = hi }
	map:scan(lo, hi, slice)
	map:split(slice)
	map:findLadders(true)
	-- (the jumps earlier plans worked out, where nothing changed since)
	self.known:look(map, lo, hi, slice)
	p.start = map:pieceAt(p.start, p.pos)
	if way then
		goal = goal and map:pieceAt(map.byPart[goal.part] or nil, goal.c)
	else
		goal, goalPos = map:floorAt(target, nil, slice), target
	end
	local search = Route.new(map, p.start, p.pos, goal, goalPos, p.body, p.world, opts)
	search.way = way
	self.search = search
	return search
end

-- the planning itself (a coroutine step() resumes): the route, or { back = spot }: a platform of the run to go back to first
function AutoComplete:work(p)
	local slice, running, climb = self.slice, self.running, p.climb
	self.known = self.known or Known.new()
	if self.way or self.startDist > AutoComplete.SEGMENT then self:findWay(p) end
	if climb then
		p.map:scan(p.root - Vector3.new(20, 20, 20), p.root + Vector3.new(20, 20, 20), slice)
		local r = climb.rec
		climb.rec = nil
		local pts = Recipes.run(climb, r, p.body, p.world, slice)
		if not pts then return { steps = {}, reached = false, closest = self.startDist, climbFailed = true } end
		climb.script, climb.time, climb.recipe = r.script, pts.t[#pts], r.name
		climb.recipes, climb.index, climb.points = { r }, 1, pts
		-- (the top as the climb reaches it: the route goes on from there)
		local last = pts[#pts]
		p.pos = Vector3.new(last.X, Floors.heightAt(p.start, last.X, last.Z), last.Z)
		climb.q = p.pos
	end
	local search = self:newSearch(p)
	slice.spent = 0
	search:run(slice)
	-- (a near target that isn't a few plain jumps away: along the way ahead too)
	if not self.way and not search.result.reached then
		self:findWay(p)
		search = self:newSearch(p)
		slice.spent = 0
		search:run(slice)
	end
	local way = self.way
	local function again(known)
		slice.spent = 0
		search:run(slice, known)
	end
	-- (the end of a route, and the seconds of the way it gets nearer with what is known by now)
	local function ends(r)
		local last = r.steps[#r.steps]
		return last.to, last.q
	end
	local function gain(r) return way:left(p.start, p.pos) - way:left(ends(r)) end
	-- is the part of the way it found followed? A near target's first moves only when they are a good part of a way that goes on
	-- to it, or when jumps looked for made them (else the character stays: no way found)
	local base = search.result
	local under = self.pieces > 0 or self.startDist > AutoComplete.SEGMENT
	local on = way and self.toGo.there
	local function worth(r)
		if r.reached then return true end
		if not way:nearer(p.start, p.pos, ends(r)) then return false end
		if under or (r.timedOut and not r.leg) or (on and (r.leg or gain(r) >= AutoComplete.PIECE_TIME)) then return true end
		local f0, q0 = ends(base)
		return way:nearer(f0, q0, ends(r))
	end
	-- no way: the jumps no recipe made, looked for by sampling, the one the way ahead goes over first. What gets a good part of the
	-- way is followed, the rest planned from there: the jump looked for next starts standing anyway
	local back = nil
	-- (a move with hardly any room, one key held round the poles and walls (world/auto/tight). nil: none left to look at)
	-- (redo: only one that missed in the game)
	local function tight(again1, redo)
		local c
		if again1 then c = search:tightAgain() else c = search:tightNext(redo) end
		if not c then return nil end
		self:setStatus("Looking for a tight way past...", true)
		self.sampling = true
		local ok = search:tight(c, slice)
		self.sampling = false
		if ok then
			again(true)
			if not search.result.reached then again() end
		end
		return ok
	end
	-- (over a truss with a block on it, off its side, or a wall of bars. next: only where the way ahead goes over one next)
	local function offSide(next)
		local c = search:bounceNext(next, slice)
		if not c then return c end
		self:setStatus("Looking for a jump off a truss's side...", true)
		self.sampling = true
		local ok = search:bounce(c, slice)
		self.sampling = false
		if ok then
			again(true)
			if not search.result.reached then again() end
		end
		return ok
	end
	-- (live 20 s went into other jumps each time before a tight one that had missed was looked for again)
	if running and not worth(search.result) then tight(false, true) end
	for _ = 1, Route.SAMPLES do
		local r = search.result
		if worth(r) and (r.reached or r.timedOut or gain(r) >= AutoComplete.PIECE_TIME) then break end
		-- (another way from one of the last platforms is shorter by now: no more looking here)
		back = running and not worth(r) and self:backSpot(p)
		if back then break end
		self:setStatus("Looking for a jump that works...", true)
		self.sampling = true
		local ok = search:sample(slice)
		self.sampling = false
		if ok == nil then ok = offSide(true) end
		if ok == nil then break end
		if ok then
			again(true)
			if not search.result.reached then again() end
		elseif running then
			tight() -- (by turns: the one that gets furthest may well be one of these)
		end
	end
	if running and not search.result.reached then
		-- (nothing: along a damage brick; a dead end: back to where another way begins; the jumps that missed, as before)
		if not worth(search.result) and search:unharm() then again() end
		back = back or (not worth(search.result) and self:backSpot(p))
		if back then return { back = back } end
		if not worth(search.result) and search:unbar() then again() end
	end
	-- (there, but over damage bricks: jumps past them that no recipe makes; a replay has to wait a second for each point of
	-- health lost)
	while running and worth(search.result) do
		local jump = search:spareNext()
		if not jump then break end
		self:setStatus("Looking for a way that hurts less...", true)
		self.sampling = true
		local ok = search:spare(jump, slice)
		self.sampling = false
		if ok then again(true) end
	end
	-- (a way that goes back over another platform: the straight jump no recipe makes)
	while running and worth(search.result) do
		local jump = search:straightNext()
		if not jump then break end
		self:setStatus("Looking for a straighter way...", true)
		self.sampling = true
		local ok = search:straight(jump, slice)
		self.sampling = false
		if ok then again(true) end
	end
	-- (a jump of the way that only just lands: a surer way to do it)
	while running and worth(search.result) do
		local ok = search:firm(slice, function()
			self:setStatus("Looking for a surer jump...", true)
			self.sampling = true
		end)
		self.sampling = false
		if not ok then break end
		again(true)
	end
	-- (3.5: no way: the moves with hardly any room, one key held round the poles and walls)
	while running and not worth(search.result) do
		if tight() == nil then break end
	end
	-- (3.5: no way: over a truss with a block on it, off its side)
	while running and not worth(search.result) do
		if offSide() == nil then break end
	end
	-- (3.5: no way: the tight ones that came near once more, longer; before the lodges: those go further than any of these)
	while running and not worth(search.result) do
		if tight(true) == nil then break end
	end
	-- (3.5: no way: hanging between two walls on the way down)
	while running and not worth(search.result) do
		local c = search:lodgeNext()
		if not c then break end
		self:setStatus("Looking for a lodge between two walls...", true)
		self.sampling = true
		local ok = search:lodge(c, slice)
		self.sampling = false
		if ok then
			again(true)
			if not search.result.reached then again() end
		end
	end
	-- (3.41: no way: the blocked moves that would get closest, tried as squeezes past the poles, then the search again)
	local tries, before = 0, slice.spent or 0
	while not worth(search.result) and tries < Route.SQUEEZES and (slice.spent or 0) - before < Route.SQUEEZE_TIME * math.min(search.more or 1, 2) do
		tries = tries + 1
		self:setStatus("Planning a squeeze past the poles...", true)
		local ok, c = search:squeeze(slice)
		if c == nil then break end
		if ok then again() end
	end
	local res = search.result
	if not res.reached then res.timedOut = worth(res) or nil end -- (a good part of the way is followed, the rest planned from there)
	-- (over a platform the run was on already: from there on, not back to it on foot)
	back = running and (res.reached or res.timedOut) and self:passed(res)
	if back then return { back = back } end
	if climb then table.insert(res.steps, 1, climb) end
	return res
end

-- ---- (3.5) the good spots: the last SPOTS platforms the run stood on ({ n = frame, t = its time, floor, pos, tried })
function AutoComplete:keepSpot(n, floor, pos)
	if not (floor and pos) then return end
	local tl, tried = self.E.tl, 0
	-- (planned again from the same frame: the same spot)
	local last = self.spots[#self.spots]
	if last and last.n == n then tried = table.remove(self.spots).tried end
	self.spots[#self.spots + 1] = { n = n, t = n >= 1 and n <= tl:count() and tl:get("TotalTime", n, 1) or 0, floor = floor, pos = pos, tried = tried }
	if #self.spots > AutoComplete.SPOTS then table.remove(self.spots, 1) end
end

local function sameFloor(a, b) return a.part == b.part and (a.c - b.c).Magnitude < 0.1 end

-- may the run go back to this one?
function AutoComplete:canGoBack(s)
	return (self.backs or 0) < AutoComplete.MAX_BACKS and s.tried < AutoComplete.SPOT_TRIES and s.n < (self.E.frame or 0) and s.n >= 1
end

-- the one of them the way on from is shorter than from here (by BACK_SAVES s), the shortest run all in all; nil: none
function AutoComplete:backSpot(p)
	local way = self.way
	way:solve(self.slice)
	local here = way:left(p.start, p.pos) - AutoComplete.BACK_SAVES
	local best, bestT = nil, math.huge
	for _, s in ipairs(self.spots) do
		local left = way:left(s.floor, s.pos)
		if left < here and s.t + left < bestT and self:canGoBack(s) then best, bestT = s, s.t + left end
	end
	return best
end

-- the last of them a route comes over again; nil: none
function AutoComplete:passed(res)
	for i = #res.steps, 1, -1 do
		local st = res.steps[i]
		for k = #self.spots, 1, -1 do
			local s = self.spots[k]
			if st.to ~= st.from and sameFloor(s.floor, st.to) and self:canGoBack(s) then return s end
		end
	end
	return nil
end

-- back to that spot, and a new plan from there: what came after it isn't kept
function AutoComplete:goBack(s)
	s.tried = s.tried + 1
	self.backs, self.sinceBack = (self.backs or 0) + 1, 0
	self:rewindTo(s.n)
	self.stepFrame = s.n
	self.replans, self.retries, self.tries, self.sampledStep, self.sampledTries = 0, 0, {}, nil, 0
	if not self:plan("Going back to try another way") then self:stopRun(nil) end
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
	self.slice.sliceEnd = t0 + self:share(t0)
	local ok, res = coroutine.resume(co)
	self.lastSlice = os.clock() - t0
	self.slice.spent = (self.slice.spent or 0) + self.lastSlice
	if not ok then
		if self.running then self:stopRun("Planning failed") else self:stop(); self:setStatus("Planning failed") end
		warn("TASpectrum Pathfinder: " .. tostring(res))
		return
	end
	if coroutine.status(co) ~= "dead" then self:drawDots() return end
	self:stop()
	if res and res.back then self:goBack(res.back) return end
	-- (3.33: no way without the parts that look deadly: plan again with them)
	if self.running and res and not res.reached and not res.timedOut and not self.allowSuspects and (self.suspectsAvoided or 0) > 0 then
		self.allowSuspects, self.way = true, nil
		if not self:plan("Planning again: using parts that look dangerous") then self:stopRun(nil) end
		return
	end
	self.route = res
	if not res then
		self:setStatus("No way found")
	elseif res.timedOut then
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

-- (3.5) which of a jump's ways to play: the one that landed most in the game so far, untried ones by the share of small errors
-- they land with; as good ones by turns, after `now` (nil: from the first)
function AutoComplete.bestWay(recipes, now)
	local best, most = now or 1, -1
	for k = 1, #recipes do
		local i = ((now or 1) + k - 2) % #recipes + 1
		if now and (recipes[now].misses or 0) > 0 then i = (now + k - 1) % #recipes + 1 end
		local r = recipes[i]
		local hits = r.hits or 0
		local good = (hits + 2 * (r.steady or 1)) / (hits + (r.misses or 0) + 2)
		if good > most + 1e-6 then best, most = i, good end
	end
	return best
end

-- how many tries a jump's ways get before another plan. A winding jump's (r.wound) share of small errors it lands with is what
-- happens in the game: live under 0.15 0 of 22 tries landed, at 0.27 every third, at 0.53 5 of 6. Second value: they are that weak
AutoComplete.WEAK, AutoComplete.WEAK_TRIES = 0.2, 2
function AutoComplete.wayTries(recipes)
	local most, wound = 0, false
	for _, r in ipairs(recipes) do most, wound = math.max(most, r.hits and 1 or r.steady or 1), wound or r.wound == true end
	if wound and most < AutoComplete.WEAK then return AutoComplete.WEAK_TRIES, true end
	return math.min(AutoComplete.SAMPLE_TRIES, AutoComplete.SAME_TRIES * #recipes), false
end

-- (a way landed: counted on the way itself, which the next plan uses again)
function AutoComplete:landedWay(i)
	local st = self.drive and self.drive.steps[i]
	local r = st and st.recipes and st.recipes[st.index or 1]
	if r and r.sampled then r.hits = (r.hits or 0) + 1 end
end

function AutoComplete:orderWays(steps)
	for _, st in ipairs(steps) do
		local r = st.recipes and st.recipes[st.index or 1]
		if r and r.sampled and #st.recipes > 1 then st.index = AutoComplete.bestWay(st.recipes, st.index or 1) end
	end
end

-- starts following the route just planned (Create is paused on the character's frame)
function AutoComplete:follow()
	local E = self.E
	local res = self.route
	if not (res and (res.reached or res.timedOut)) then
		self:stopRun(nil) -- (the "No way found" status stays)
		return
	end
	self.pieces = self.pieces + 1
	self:orderWays(res.steps)
	self.drive = Drive.new(res.steps, self.body, self:noLock())
	self.pilot = self.pilot or Pilot.new(E)
	self.pilot.phone = Pilot.isPhone()
	if not self.unwatch then
		self.unwatch = self.pilot:watch(function() if self.running and self:askCancel() then self:stopRun("Cancelled") end end)
	end
	self.following, self.selfPaused, self.waitWindow, self.lastIndex, self.offT = true, false, false, 1, 0
	-- (3.41: a new plan, new tries: the counts and the best live try go with the old one)
	self.squeezeTries, self.squeezeBest, self.squeezeListed, self.squeezeSize = 0, nil, nil, nil
	self:drawRoute(1) -- (3.36: the first move thicker from the start)
	self.model = E.char.model
	self:followTouch()
	self.slipAt, self.slips = nil, 0
	self.stepFrame = math.max(E.frame or 0, 1) -- (where the current move starts in the TAS (an empty run: its first frame): a failed try goes back there)
	self.stepFrames = { self.stepFrame } -- (3.5: of every move so far)
	self:keepHits(math.max(E.frame or 0, 0))
	if not (res.steps[1].climbing) then self:keepSpot(self.stepFrame, res.steps[1].from, res.steps[1].at) end
	self.restT, self.restHp = self:restNeeded(), nil
	if not self.followOff then
		self.followOff = E.pipe:add("PreRender", 238, "auto.follow", function(dt) self:followStep(dt) end, "autocomplete")
	end
	local healing = self:go()
	if Touch.active(self.uis) and E.bus then E.bus:emit("status", "Tap the screen twice to stop") end
	if not healing then self:followStatus() end
end

-- (3.5) the health the damage bricks from here on cost, up to the next floor that is none, and some to spare; nil when
-- there are none
function AutoComplete:healthNeeded()
	local d = self.drive
	local steps, i = d and d.steps, d and d.index or 1
	if not (steps and steps[i]) then return nil end
	local sum = steps[i].from and steps[i].from.harm or 0 -- (standing on one: unpaused it touches it again)
	for k = i, #steps do
		local st = steps[k]
		if st.hurts then sum = sum + st.hurts end
		sum = sum + Route.beside(st, st.at, self.body and self.body.ground)
		-- (the way to the takeoff on one)
		if st.from and st.from.harm and st.p then
			local d = (st.at or st.p) - (st.to == st.from and st.q or st.p)
			sum = sum + Route.harmWalk(st.from.harm, Vector3.new(d.X, 0, d.Z).Magnitude, st.hops)
		end
		if st.to and st.to ~= st.from then
			if not st.to.harm then break end
			sum = sum + st.to.harm * Route.TOUCHES
		end
	end
	return sum > 0 and sum + AutoComplete.HEALTH_SPARE or nil
end

-- ---- (3.5) the run's own health. A replay loses what the recording lost on the frames it kept (live: 100 to 58 over one
-- stretch, both times) but gets nothing back while the recording was paused, so a run healed in pauses would die played
-- back. self.hits: { n = frame, t = its time, loss } of the frames recorded by the Pathfinder
function AutoComplete:runHealth(n)
	local E = self.E
	local hum = E.char.hum
	local most = hum and hum.MaxHealth or 100
	local rate = self.noHeal and 0 or AutoComplete.REGEN * most
	n = n or E.tl:count()
	local hp, t = most, nil
	for _, x in ipairs(self.hits or {}) do
		if x.n <= n then
			hp = math.min(most, hp + rate * (x.t - (t or x.t))) - x.loss
			t = x.t
		end
	end
	if not t then return most end
	return math.min(most, hp + rate * math.max(0, (n >= 1 and E.tl:get("TotalTime", n, 1) or 0) - t))
end

-- back to frame f of the run: what came after it is cut when it goes on, the hits there never happened
function AutoComplete:rewindTo(f)
	local E = self.E
	if f <= E.tl:count() then E.modes:seek(f) end
	self:keepHits(f)
end

-- (the hits up to frame f; none of another run's: its frames have other times. 3.5: and the good spots up to it)
function AutoComplete:keepHits(f)
	local tl, keep = self.E.tl, {}
	while self.spots and #self.spots > 0 and self.spots[#self.spots].n > f do table.remove(self.spots) end
	for _, x in ipairs(self.hits or {}) do
		if x.n <= f and x.n <= tl:count() and math.abs((tl:get("TotalTime", x.n, 1) or -1) - x.t) < 1e-6 then keep[#keep + 1] = x end
	end
	self.hits = keep
end

-- seconds to stand on the platform here with the recording on until a replay has the health for the damage bricks ahead;
-- nil when it has, when nothing heals, or when this is a damage brick itself
function AutoComplete:restNeeded()
	local st = self.drive and self.drive.steps[self.drive.index]
	if not st or self.noHeal or (st.from and st.from.harm) then return nil end
	local need = self:healthNeeded()
	if not need then return nil end
	local hum = self.E.char.hum
	local most = hum and hum.MaxHealth or 100
	local short = math.min(need - AutoComplete.HEALTH_SPARE + AutoComplete.RUN_SPARE, most - 1) - self:runHealth()
	return short > 0 and short / (AutoComplete.REGEN * most) or nil
end

-- one frame of it. true while it rests
function AutoComplete:resting(s)
	if not self.restT then return false end
	self.restT = self.restT - s.dt
	-- (nothing healed in HEAL_WAIT s of it: this game heals nobody)
	local hum = self.E.char.hum
	local hp = hum and hum.Health or 0
	if not self.restHp or hp > self.restHp + 1e-3 or hp >= (hum and hum.MaxHealth or 100) - 1e-3 then self.restHp, self.restHpT = hp, 0 end
	self.restHpT = self.restHpT + s.dt
	if self.restHpT > AutoComplete.HEAL_WAIT then self.noHeal, self.restT = true, 0 end
	if self.restT > 0 and s.onFloor then
		self.pilot:apply({ shiftLock = self.drive.locked }, s.dt)
		local n = math.ceil(self.restT)
		if n ~= self.restShown then
			self.restShown = n
			self:setStatus(string.format("Resting %d s: a replay needs the health too", n), true)
		end
		return true
	end
	self.restT, self.restShown, self.restHp = nil, nil, nil
	self.drive:retry(self.drive.index) -- (from a standstill: lined up)
	self:followStatus()
	return false
end

-- a replay would be dead by now: back to the last platform of the route that is no damage brick, to stand there for as
-- long as is missing. false when that can't help
function AutoComplete:restBefore()
	local d = self.drive
	local hum = self.E.char.hum
	local most = hum and hum.MaxHealth or 100
	if self.noHeal then return false end
	local tl, last = self.E.tl, self.hits[#self.hits]
	for i = d.index, 1, -1 do
		local f = d.steps[i].from
		local at = self.stepFrames[i]
		-- (the brick was touched up to HIT_LAG s before the game took the health: not a platform reached since)
		if f and not f.harm and at and last and last.t - (at >= 1 and tl:get("TotalTime", at, 1) or 0) >= AutoComplete.HIT_LAG then
			local had = self:runHealth(at)
			local short = AutoComplete.RUN_SPARE - self:runHealth() + math.max(0, (self:healthNeeded() or 0) - AutoComplete.HEALTH_SPARE)
			short = math.min(short, most - 1 - had)
			if short < 1 then return false end
			self.pilot:releaseAll()
			self.following, self.selfPaused = false, true
			self.E.modes:request("pause")
			self:rewindTo(at)
			d:retry(i)
			self.lastIndex, self.stepFrame = i, at
			self.restT, self.restHp, self.following = short / (AutoComplete.REGEN * most), nil, true
			self:setStatus("Going back to rest: a replay would run out of health", true)
			self:go()
			return true
		end
	end
	return false
end

-- (3.5) unpauses to go on; with damage bricks ahead and too little health it stays paused first: the game heals the
-- character meanwhile, and the TAS keeps nothing of it. true while it does
function AutoComplete:go()
	local E = self.E
	local hum = E.char.hum
	local need = hum and self:healthNeeded()
	need = need and math.min(need, (hum.MaxHealth or 100) - 1)
	if need and hum.Health < need then
		self.heal = { need = need, last = hum.Health, t = 0, shown = nil }
		self.selfPaused = true
		self:healing(0)
		return true
	end
	self.heal = nil
	E.modes:request("unpause")
	return false
end

-- a paused frame of it: on with enough health, or when nothing heals
function AutoComplete:healing(dt)
	local E, h = self.E, self.heal
	local hp = E.char.hum and E.char.hum.Health or 0
	h.t = hp > h.last + 1e-3 and 0 or h.t + dt
	h.last = hp
	if hp >= h.need or h.t > AutoComplete.HEAL_WAIT then
		if hp < h.need then self.noHeal = true end -- (this game heals nobody: no resting either)
		self.heal, self.selfPaused = nil, false
		E.modes:request("unpause")
		self:followStatus()
		return
	end
	local n = math.floor(hp + 0.5)
	if n ~= h.shown then
		h.shown = n
		self:setStatus(string.format("Healing first: %d / %d health", n, math.ceil(h.need)), true)
	end
end

-- one frame of following: the drive's decision for where the character is, done by the pilot
-- (an error stops the run at once, keys let go: the pipeline would only switch the module off after 5)
function AutoComplete:followStep(dt)
	if not self.following then return end
	local ok, err = pcall(self.followFrame, self, dt)
	if not ok then
		warn("TASpectrum Pathfinder: " .. tostring(err))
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
		self.hpWas, self.upT = nil, 0
		pilot:letCamera()
		if self.heal then self:healing(dt or 0) return end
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
	self.waitWindow, self.selfPaused, self.heal = false, false, nil -- (unpaused: by us, or by the click that brought the window back)
	-- (3.5: only in a game whose shift lock can't be switched but with the key; else the pilot goes on by hand)
	if not Pilot.windowActive() and not pilot:canAway() then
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
	-- (3.5: what the run loses on this frame. A brick stood on while paused is touched again right after: a replay isn't)
	self.upT = (self.upT or 1) + (dt or 1 / 60)
	local hp, stepNow = hum.Health, self.drive.steps[self.drive.index]
	if self.hpWas and hp < self.hpWas - 0.5 and not (self.upT < AutoComplete.HIT_LAG and stepNow and stepNow.from and stepNow.from.harm) then
		local n = E.tl:count()
		self.hits[#self.hits + 1] = { n = n, t = n >= 1 and E.tl:get("TotalTime", n, 1) or 0, loss = self.hpWas - hp }
		if self:runHealth() < 1 and self:restBefore() then return end
	end
	self.hpWas = hp
	pilot:holdCamera(hrp.Position + Vector3.new(0, 1.5, 0))
	local cam = workspace.CurrentCamera
	local state = hum:GetState()
	local onFloor = not Trajectory.airborne(state, hum.FloorMaterial, hrp.AssemblyLinearVelocity.Y)
	local s = { pos = hrp.Position, onFloor = onFloor, climbing = state == CLIMBING,
		jumped = state == CLIMBING or (not onFloor and (state == JUMPING or state == FREEFALL)), look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector,
		shiftLocked = pilot:shiftLocked() or pilot:firstPerson(), dt = dt or 1 / 60, vy = hrp.AssemblyLinearVelocity.Y,
		vel = hrp.AssemblyLinearVelocity, lag = pilot:inputLag() }
	if self:resting(s) then return end
	local c = self.drive:update(s)
	self.lastS, self.lastCmd = s, c -- (3.42: for the Pathfinder tab's debug rows)
	if c.event == "arrived" then
		self:landedWay(self.lastIndex)
		self.lastIndex = #self.drive.steps + 1
		-- (shift lock on for the run: keys let go and it is tapped off first, so the run ends with it off; 2 s at most. 3.5: not
		-- when it was on before)
		if self.route.reached and self.lockedByRun and not self.lockWas and (pilot:shiftLocked() or pilot.tapT) then
			self.offT = (self.offT or 0) + s.dt
			if self.offT < AutoComplete.LOCK_OFF_TIME then pilot:apply({}, s.dt) return end
		end
		if not self.route.reached then self:nextPiece() return end
		self:stopRun("Arrived")
		return
	end
	if c.event == "stuck" then self:stopRun("Stuck: " .. tostring(c.reason)) return end
	if c.event == "replan" then self:recover(tostring(c.reason)) return end
	if c.event == "correct" then self:correct(c) return end
	if c.event == "hang" then self:hang(c) return end
	if c.shiftLock then self.lockedByRun = true end
	pilot:apply(c, s.dt)
	pilot:turn(c.look, s.dt, hrp.Position + Vector3.new(0, 1.5, 0), c.snap, c.exact, c.camSeed)
	if self.drive.index ~= self.lastIndex then
		if self.drive.index > self.lastIndex then self:landedWay(self.lastIndex) end
		self.lastIndex, self.replans, self.retries, self.squeezeTries = self.drive.index, 0, 0, 0
		self.squeezeBest, self.squeezeListed, self.squeezeSize = nil, nil, nil
		self.stepFrame = E.tl:count()
		self.stepFrames[self.drive.index] = self.stepFrame
		self.sinceBack = (self.sinceBack or 0) + 1
		if self.sinceBack >= AutoComplete.BACKS_OVER then self.backs = 0 end
		local now = self.drive.steps[self.drive.index]
		if now and now.to ~= now.from then self:keepSpot(self.stepFrame, now.from, now.at) end
		self:drawRoute(self.drive.index)
		self:followStatus()
		-- (3.5: on a damage brick with hardly enough health for the next one: healed here first)
		local st = self.drive.steps[self.drive.index]
		if st and st.from and st.from.harm and hum.Health < AutoComplete.HEALTH_SPARE / 2 + (st.hurts or 0)
			+ (st.to ~= st.from and st.to.harm or 0) then
			pilot:releaseAll()
			self.selfPaused = true
			E.modes:request("pause")
			self:go()
			return
		end
		self.restT, self.restHp = self:restNeeded(), nil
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
	-- (3.5: slid off right after a landing: the jump before it has to come down better, its start is where this began)
	local dr = self.drive
	local i = dr and dr.index or 1
	if reason == "fell" and dr and i > 1 and self.stepFrames[i - 1] and dr.inT - dr.offT <= AutoComplete.SLIP then
		i = i - 1
		st, f = dr.steps[i], self.stepFrames[i]
		self.slips = (self.slipAt == st and self.slips or 0) + 1
		self.slipAt, self.lastIndex, self.stepFrame, self.retries = st, i, f, self.slips - 1
	end
	-- (3.5: a jump off a truss's side: from where it hung again, not the whole move)
	if self.hold and self.hold.step == st and dr.holding and reason ~= "drifted off the route" then
		self.tries = {}
		self.pilot:releaseAll()
		self.following, self.selfPaused = false, true
		E.modes:request("pause")
		self:rewindTo(self.hold.frame)
		local hold = self.hold
		hold.tries = hold.tries + 1
		local most = AutoComplete.hangTries(hold.list)
		if hold.tries < most then
			hold.index = hold.index % #hold.list + 1
			self:setStatus(string.format("Trying another way (%d / %d): %s", hold.tries, most, reason), true)
			self:hangOn(hold, true)
			return
		elseif hold.looks < AutoComplete.hangLooks(hold) then
			self:hangOn(hold)
			return
		end
		self.hold = nil
	end
	local rec = st and st.recipes and st.recipes[st.index or 1]
	-- (3.41: a squeeze's try is always taken back, stuck too: the next one starts where it did)
	-- (3.5: stuck in the air too: wedged against something, there is no floor there to plan from)
	local s = self.lastS
	local hanging = reason == "stuck" and st ~= nil and st.kind ~= "walk" and s ~= nil and not s.onFloor
		and (not s.climbing or (rec and rec.sampled)) -- (hanging on a ledge by a sampled jump too: no way was planned from there)
	local rewind = (reason == "missed the landing" or reason == "fell" or hanging or (rec and rec.squeeze))
		and f ~= nil and f >= 1
	if rewind then
		self.pilot:releaseAll()
		self.following, self.selfPaused = false, true
		E.modes:request("pause")
		self:rewindTo(f)
	end
	-- (3.41: a squeeze: try, take back, adjust, in the game. Each try's score is its best point (Squeeze.score); the
	-- planned scripts are tried first, then nudges of the best try so far (Squeeze.nudge), smaller while none beats it)
	if rewind and rec and rec.squeeze and #st.recipes > 0 and (self.squeezeTries or 0) < AutoComplete.SQUEEZE_TRIES and not self:squeezeHopeless() then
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
		self.drive:retry(i)
		self:setStatus(string.format("Trying the squeeze in the game (%d / %d, best %.2f): %s", self.squeezeTries,
			AutoComplete.SQUEEZE_TRIES, best.score, reason), true)
		self.following = true
		self:go()
		return
	end
	if rewind and rec and rec.squeeze and self:squeezeHopeless() then
		self.squeezeTries, self.squeezeBest = 0, nil
		self:bar(st, 2)
		self:replan(reason)
		return
	end
	-- (3.5: a sampled jump: the next of its ways)
	local most, weak = AutoComplete.wayTries(st and st.recipes or {})
	if rewind and rec and rec.sampled and self.sampledStep == st and (self.sampledTries or 0) >= most then
		-- (3.5: every way missed: another jump or another route, at most MAX_REPLANS in a row)
		self.sampledStep, self.sampledTries = nil, 0
		local e = rec.fine and self.known and self.known:entry(st.from, st.to)
		if e and (e.missed or 0) < AutoComplete.TIGHT_LOOKS then
			-- (a tight one: looked for once more from other tries, not the same lines again)
			e.missed, e.tight, e.bounce, e.lodge, e.found, e.again = (e.missed or 0) + (weak and 0.5 or 1), nil, nil, nil, nil, nil
			e.redo = rec.wound and not rec.legs or nil
		else
			self:bar(st, 2)
		end
		self:replan(reason)
		return
	elseif rewind and rec and rec.sampled then
		if self.sampledStep ~= st then self.sampledStep, self.sampledTries = st, 0 end
		self.sampledTries = self.sampledTries + 1
		self.tries = {}
		rec.misses = (rec.misses or 0) + 1
		st.index = AutoComplete.bestWay(st.recipes, st.index or 1)
		self.drive:retry(i)
		self:setStatus(string.format("Trying another way (%d / %d): %s", self.sampledTries, most, reason), true)
		self.following = true
		self:go()
		return
	end
	if #kept > AutoComplete.WATCH_TRIES then self:stopRun("Stuck: too many tries (" .. reason .. ")") return end
	if rewind and (self.retries or 0) < AutoComplete.RETRIES then
		self.retries = (self.retries or 0) + 1
		self.drive:retry(i)
		self:setStatus("Retrying: " .. reason, true)
		self.following = true
		self:go()
		return
	end
	if rewind and st then self:bar(st, 1) end
	self:replan(reason)
end

-- (3.5) no try of the squeeze came near: the live one went on 12 studs off for all its 120
function AutoComplete:squeezeHopeless()
	local best = self.squeezeBest
	return (self.squeezeTries or 0) >= AutoComplete.SQUEEZE_LOOK and best ~= nil and best.score > AutoComplete.SQUEEZE_FAR
end

-- (3.5) a move that kept missing in the game: 1 = its usual ways, 2 = its sampled ones too (Route opts.barred).
-- Remembered by the parts and where on them, for the whole run: every plan makes new floors
function AutoComplete:bar(step, level)
	local a, b = step.from, step.to
	if step.kind == "walk" or not (a and b and a.part and b.part) then return end
	self.barList = self.barList or {}
	for _, e in ipairs(self.barList) do
		if e.a == a.part and e.b == b.part and (e.ac - a.c).Magnitude < 0.1 and (e.bc - b.c).Magnitude < 0.1 then
			e.level = math.max(e.level, level)
			return
		end
	end
	self.barList[#self.barList + 1] = { a = a.part, b = b.part, ac = a.c, bc = b.c, level = level }
end

function AutoComplete:barLevel(a, b)
	for _, e in ipairs(self.barList or {}) do
		if e.a == a.part and e.b == b.part and (e.ac - a.c).Magnitude < 0.1 and (e.bc - b.c).Magnitude < 0.1 then return e.level end
	end
	return 0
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

-- (3.5) it hangs on a truss's side (world/auto/bounce): the next leg from there. The planned one when it hangs where that starts,
-- else one looked for from here while paused
function AutoComplete:hang(c)
	self.pilot:releaseAll()
	self.following, self.selfPaused = false, true
	self.E.modes:request("pause")
	local was = self.hold
	local step = self.drive.step
	local legs = c.rec.legs
	self:hangOn({ step = step, goal = c.goal, side = c.rec.sideOf, plan = legs and legs[1] and { legs[1], table.unpack(legs, 2) } or nil, tries = 0, looks = 0, count = (was and was.step == step and was.count or 0) + 1 })
end

function AutoComplete.hangLooks(hold) return hold.goal.lodge and AutoComplete.LODGE_LOOKS or AutoComplete.HANG_LOOKS end

-- (how many tries a list of ways off a truss's side gets before new ones are looked for: each twice, a shaky one once)
function AutoComplete.hangTries(list)
	return math.min(AutoComplete.HANG_TRIES, #list * ((list[1].steady or 1) < Bounce.FAIR and 1 or 2))
end

-- again: the next of its list. (Paused HANG_SETTLE s first: until Roblox is climbing again the torso collides with the bars it
-- is in; live, going on at once, it was thrown 0.2 - 0.5 studs along the side)
function AutoComplete:hangOn(hold, again)
	local E = self.E
	if not again then self:setStatus(hold.goal.lodge and "Looking for the way out of the lodge..." or "Looking for the way on from the truss...", true) end
	self.slice = { sliceEnd = 0, spent = 0 }
	local slice = self.slice
	self.co = coroutine.create(function()
		local t = 0
		repeat t = t + coroutine.yield() until t >= AutoComplete.HANG_SETTLE -- (the pause lands first)
		if again then return nil end -- (its list goes on: fixStep)
		local world, body = E.trajectory:world(), self.body
		local lodge = hold.goal.lodge
		local root = E.char.hrp.CFrame
		local at = (lodge and Lodge or Bounce).at(hold.goal, root.Position, root.LookVector)
		if not hold.frame then hold.frame = math.max(E.frame or 0, 1) end
		if not at then return nil end
		if lodge then
			self.sampling = true
			return { list = (Lodge.next(hold.step, hold.goal, at.pos, at.look, hold.side or 1, body, world, slice, { seed = 3 + 5 * hold.looks + hold.count, time = Bounce.TIME * math.min(2, 1 + hold.looks / 2) })) }
		end
		local h = Bounce.hang(hold.step.over, at.n, at.lat, body, world, at.out)
		local first = hold.plan and hold.plan[1]
		local off = first and math.abs(first.hold.lat - at.lat)
		-- (on plain bars it walks along to where the leg starts: Drive:alongBars)
		if hold.looks == 0 and first and (off <= Bounce.SAME and math.abs(first.hold.out - at.out) <= Bounce.SAME or off > Bounce.SAME and hold.step.over.plain) then
			local r = table.clone(first)
			r.legs = { table.unpack(hold.plan, 2) }
			return { list = { r } }
		end
		self.sampling = true
		local list = Bounce.on(hold.step, h, body, world, slice, { seed = 3 + 5 * hold.looks + hold.count, time = Bounce.TIME * math.min(2, 1 + hold.looks / 2) })
		return { list = list }
	end)
	self.fixing = { hold = hold, again = again }
	self.planT = 0
	self.off = E.pipe:add("PreRender", 239, "auto.plan", function(dt) self:fixStep(dt) end, "autocomplete")
end

-- one frame's slice of a correction
function AutoComplete:fixStep(dt)
	local co = self.co
	if not co then return end
	local t0 = os.clock()
	self.slice.sliceEnd = t0 + self:share(t0)
	local ok, res = coroutine.resume(co, dt)
	self.slice.spent = (self.slice.spent or 0) + os.clock() - t0
	if not ok then
		warn("TASpectrum Pathfinder: " .. tostring(res))
		res = nil
	elseif coroutine.status(co) ~= "dead" then
		return
	end
	self:stop()
	local fix = self.fixing
	self.fixing = nil
	if not self.running then return end
	if fix.hold then
		self.sampling = false
		local hold = fix.hold
		if fix.again then
			self.drive:hold(hold.list[hold.index])
			self.following = true
			self:go()
			return
		end
		hold.looks = hold.looks + 1
		if res and res.list then
			hold.list, hold.index, hold.tries, self.hold = res.list, 1, 0, hold
			self.drive:hold(hold.list[1])
			self.following = true
			self:followStatus()
			self:go()
		elseif hold.frame and hold.looks < AutoComplete.hangLooks(hold) then
			self:hangOn(hold)
		else
			-- (no way on from there: the whole move again)
			self.hold = nil
			local st = hold.step
			if hold.goal.lodge then
				st.vains = (st.vains or 0) + 1
				if st.vains >= AutoComplete.LODGE_VAIN then self.sampledStep, self.sampledTries = st, AutoComplete.SAMPLE_TRIES end
			end
			self:recover("missed the landing")
		end
		return
	end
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
	self.dead, self.heal, self.restT = false, nil, nil
	if self.touchConn then self.touchConn:Disconnect(); self.touchConn, self.touchHum = nil, nil end
	E.autoDriving = false
	E.inputs:setFake(false)
	if self.followOff then self.followOff(); self.followOff = nil end
	if self.unwatch then self.unwatch(); self.unwatch = nil end
	local pilot = self.pilot
	if pilot then
		pilot:releaseAll()
		-- (through the camera script, before the pause: a LeftShift tap is swallowed while paused)
		if self.lockedByRun and not self.lockWas and pilot:shiftLocked() and E.cs then pcall(E.cs.shiftlockSwitch, E.cs) end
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
	local killers, sus, hurt = {}, {}, nil
	for _, p in ipairs(touched) do
		-- (3.5: a damage brick whose cost is known took the last of the health: it isn't one that kills)
		local cost = Danger.damage(p)
		if cost and cost > 0 and cost < math.huge then
			hurt = p
		elseif cost ~= 0 then
			if Danger.suspect(p) then sus[#sus + 1] = p elseif not safe[p] then killers[#killers + 1] = p end
		end
	end
	if #sus > 0 then killers = sus end
	if hurt then killers = {} end
	self.danger = self.danger or Danger.new()
	for _, p in ipairs(killers) do self.danger:mark(p) end
	if #killers > 0 then self.way = nil end -- (made anew without them)
	if hurt then killers = { hurt } end -- (named in the status)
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
		if f and f >= 1 and f <= E.tl:count() then self:rewindTo(f) end
		self:replan(self.deathReason or "died")
		return
	end
	if self.deadT > AutoComplete.RESPAWN_WAIT then self:stopRun("Character died") end
end

-- (3.5) where the planning dots stand, at most MAX_DOTS: the way ahead's landings (half of them at most), the middle of each
-- platform the search has finished (spread over all), then their other fixed spots (Way.spots), the newest platforms first
function AutoComplete:dotSpots()
	local out, most = {}, AutoComplete.MAX_DOTS
	local ahead, order = self.ahead or {}, self.search and self.search.order or {}
	local every = math.max(1, math.ceil(#ahead / (most / 2)))
	for i = #ahead, 1, -every do out[#out + 1] = ahead[i] end
	local n = #order
	every = math.max(1, math.ceil(n / (most - #out)))
	for i = n, 1, -every do out[#out + 1] = order[i].c end
	for i = n, 1, -1 do
		for k, q in ipairs(Way.spots(order[i])) do
			if #out >= most then return out end
			if k > 1 then out[#out + 1] = q end
		end
	end
	return out
end

-- (3.31) the planning dots, redrawn every DOTS_EVERY s, as short upright strokes in the jump colour
function AutoComplete:drawDots()
	if not self:showing() then return end
	local t = self.planT or 0
	if not (self.search or self.ahead) or (self.dotsT and t - self.dotsT < AutoComplete.DOTS_EVERY) then return end
	local d = self:canvas()
	if not d then return end
	self.dotsT = t
	local up = Vector3.new(0, (self.body and self.body.ground or 3), 0)
	local tall = Vector3.new(0, 0.6, 0)
	local pts = {}
	for _, p in ipairs(self:dotSpots()) do pts[#pts + 1] = p + up; pts[#pts + 1] = p + up + tall; pts[#pts + 1] = false end
	d:line("autoDots", pts, self:kindColor("jump"), self:thickness(), false)
	-- (3.43: the sim the search is running now (Recipes.last), in blue, as Baritone draws the path it is trying)
	local try = Recipes.last
	if Squeeze.last and (Squeeze.lastT or 0) > (Recipes.lastT or 0) then try = Squeeze.last end
	if try and try ~= self.tryDrawn and #try > 1 then
		self.tryDrawn = try
		d:line("autoTry", try, Trajectory.colorOf(self.E.settings, "autoPlanColor", AutoComplete.TRY_COLOR), self:thickness(), false)
	end
end

function AutoComplete:stop()
	self.co = nil
	self.planning = false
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

-- (3.5) the Pathfinder tab's card: { title, line, done (0 .. 1 of the way, nil: nothing to show) }
AutoComplete.POWER_HINT = { Normal = "Plans fast and keeps your FPS", High = "Looks harder, some FPS drop while it plans", Max = "Finds the most, lowest FPS while it plans" }
function AutoComplete:card()
	local dots = self.planning and string.rep(".", math.floor((self.planT or 0) / AutoComplete.DOT_TIME) % 3 + 1) or ""
	local title, line = self:doing() .. dots, self.status
	local n, d = self.route and #self.route.steps or 0, self.drive
	local idle = title == "Idle"
	if idle then title = self.status == "Arrived" and "Arrived" or self.target and "Ready" or "No target" end
	if line == nil or line == "" or line == title then line = idle and (self.target and "Press Start to go there" or "Press Pick target, then click where to go") or "" end
	local done = nil
	if self.status == "Arrived" then done = 1 elseif self.running and n > 0 then done = math.clamp(((d and d.index or 1) - 1) / n, 0, 1) end
	return { title = title, line = line, done = done }
end

-- the rows under it: what the card says already is left out
function AutoComplete:detailRows()
	local out = {}
	for _, r in ipairs(self:debugRows()) do if r[1] ~= "Doing" and r[1] ~= "Status" then out[#out + 1] = r end end
	return out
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
		add("Move", string.format("%d move%s planned", n, n == 1 and "" or "s"))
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
		-- (3.5: and how many platforms of the way ahead are left)
		local left = self.toGo and self.toGo.there and self:busy() and self.toGo.n - (self.following and d and (d.index or 1) - 1 or 0) or 0
		add("Target", fmt1((self.target - hrp.Position).Magnitude) .. " studs away"
			.. (left > 0 and string.format(", about %d platform%s to go", left, left == 1 and "" or "s") or ""))
	else
		add("Target", self.target and "set" or "none (Pick target)")
	end
	local extra = ""
	if (self.replans or 0) > 0 or (self.retries or 0) > 0 then extra = extra .. string.format(", %d replans", (self.replans or 0) + (self.retries or 0)) end
	if (self.deaths or 0) > 0 then extra = extra .. string.format(", %d deaths", self.deaths) end
	if self.planning then
		add("Plan", string.format("%s s so far, %d sims", fmt1(self.planT or 0), self.search and self.search.sims or 0) .. extra)
	elseif self.route then
		add("Plan", string.format("%d move%s in %s s, %d sims", n, n == 1 and "" or "s", fmt1(self.lastPlanT or 0), self.lastSims or 0) .. extra)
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
	return Trajectory.colorOf(s, "autoPathColor", PATH_COLOR), Trajectory.colorOf(s, "autoPathJumpColor", PATH_JUMP),
		s:get("trajectoryThickness")
end

-- (3.36) whether Show Pathfinder Path is on
function AutoComplete:showing()
	local s = self.E.settings
	return not s or s:on("showAutoPath")
end

-- (3.36) a move type's colour: walk and jump the settings' (3.5: Pathfinder's own), the rest their own (KIND_COLORS)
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

-- (3.36) after Show Pathfinder Path changed: everything drawn again, or hidden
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
