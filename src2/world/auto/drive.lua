-- ================================================================================================
--  AUTO COMPLETE: DRIVE  (TASpectrum world, 3.24, docs/superpowers/specs/2026-12-14-auto-complete-design.md): the
--  follower's decisions, with no engine calls. Each frame it takes where the character is and answers which keys to
--  hold (W / A / S / D, Space), where the camera should look, and whether shift lock should be on. It walks to each
--  move's takeoff, lines up there only when the move is tight (or needs shift lock, or has no running start), plays the
--  move's recipe script (world/auto/recipes) on its own clock from the frame the takeoff is passed, checks the landing
--  and gives back an event: "arrived", "replan" (drift, a missed landing, stuck) or "stuck" (nothing to try).
--  Phases: "walk" (a walk step), "approach" (to the run-up point, then along the move), "lineup", "script" (the move's
--  keys while still on the floor), "air".
-- ================================================================================================
local Floors = import("world/auto/floors")
local Force = import("world/trajectory/force")
local Sim = import("world/trajectory/sim")
local States = import("world/trajectory/states")
local CamPlan = import("world/auto/camplan")
local Recipes = import("world/auto/recipes")
local Squeeze = import("world/auto/squeeze")
local Bounce = import("world/auto/bounce")
local Lodge = import("world/auto/lodge")

local Drive = {}
Drive.__index = Drive
Drive.RUNUP = 2 -- (studs of running start before a takeoff)
Drive.CORRECT, Drive.CORRECT_DONE = 0.4, 0.1 -- (3.27: studs off a shift-lock run-in's line before a diagonal key
-- steers back, and how close it comes before the straight key again: no key flipping every few frames)
Drive.JOIN = 0.8 -- (3.27: studs before the takeoff an easy move's run-in may be joined, at the least)
Drive.ARRIVE = 0.6 -- (studs from a point that count as there)
Drive.FELL = 1.5 -- (3.5: studs under the floor a sampled jump starts from (there, on a ramp too) that mean it slipped off before the jump)
Drive.BACK_AFTER, Drive.BACK_TIME = 0.05, 0.6 -- (3.5: seconds lined up before stepping back onto the takeoff, and at most)
Drive.TURN_ROUND = 1 -- (3.5: studs/s against the move at its takeoff that are turned round before the jump)
Drive.ARRIVE_FINE, Drive.FINE_TIME = 0.05, 1.5 -- (3.5: at a tight move's (world/auto/tight): live 0.18 off it was pushed off the wall it goes round;
-- and the seconds it gets to step onto it)
Drive.ARRIVE_EXACT = 0.2 -- (3.5: at a sampled jump's takeoff: it starts standing, on a bar one stud wide too)
Drive.NUDGE = 0.6 -- (3.5: studs that are walked in taps of one frame when it has to stand exactly there)
Drive.WALK_TURN = math.rad(45) -- (an easy move's run-in already under way: the camera this close to the move's way)
-- (3.43: the keys are the nearest of the 8 around the camera, which turns with CamPlan.turn (world/auto/pilot), the
-- turn the sim plans with; Roblox moves with the keys the follower picks some frames later (s.lag: the pilot measures how
-- many frames its own presses take to reach Roblox; LAG until it knows), so where the body is then counts: that many
-- frames ahead at its speed. A move's script starts when that point passes the takeoff, half a frame early (the line is
-- crossed anywhere in a frame: on average the takeoff is then on the spot the sim took off from))
Drive.LAG = 0
Drive.OFF_EARLY = 0.0075 -- (3.5: live at 200 FPS the jump off a truss came 6 - 9 ms after its press)
Drive.LOOK_LEAD = 0.45 -- (3.43: seconds of walking before a run-in the camera starts looking along the move)
-- (3.44, flow: a move whose floor the last move landed on is run into from the landing, no stop: when the landing is at
-- most FLOW_PAST studs past the takeoff along the move and FLOW_SIDE beside its line)
Drive.FLOW = true
Drive.FLOW_PAST = 0.3
Drive.FLOW_SIDE = 1.2
Drive.FLOW_TURN = math.rad(15) -- (3.5: the camera this close to its way, from a damage brick; else it lines up)
Drive.ALIGN = math.rad(8) -- (lined up: the camera this close to the move's direction)
-- (3.5: seconds standing lined up before a tight move, and how still (studs/s): a player stands still a tenth of the time
-- between jumps. In the first ALIGN_WAIT s the camera must be ALIGN_FINE close: what is left would be a snap at the jump)
Drive.SETTLE, Drive.STILL = 0.1, 0.5
Drive.ALIGN_FINE, Drive.ALIGN_WAIT = math.rad(1), 1
-- (3.5, hanging on a truss's side, world/auto/bounce: seconds on its bars before it counts, how close to the height it jumps
-- from, seconds to get there at most, seconds off the bars that are a fall)
Drive.HANG_ON, Drive.HANG_Y, Drive.HOLD_TIME, Drive.HOLD_OFF = 0.12, 0.1, 5, 0.2
-- (3.5, along plain bars: seconds it gets, how close to the spot it is there, studs before it to let the key go, seconds without
-- moving on (a wall), on the bars again and standing on the last one before W is tapped to catch them)
Drive.ALONG_TIME, Drive.ALONG_NEAR, Drive.ALONG_STOP = 3, 0.12, 0.14
Drive.ALONG_STILL, Drive.ALONG_ON, Drive.ALONG_STAND = 0.15, 0.06, 0.08
-- (3.5, hanging between two walls, world/auto/lodge: seconds still before it counts, studs/s that are still, studs down that are a fall,
-- seconds the way to where it goes out gets, studs before that the camera turns back)
Drive.LODGE_ON, Drive.LODGE_STILL, Drive.LODGE_LOST, Drive.LODGE_TIME, Drive.LODGE_LEAD = 0.06, 1, 3, 3, 0.1
-- (3.5, sliding along them: degrees from looking along them it starts at, and goes between; studs/s down that turn it back, along that are
-- enough; and how fast. Live W + A creeps at 28 to 31 degrees, a degree less hangs, more falls)
Drive.SLIDE_FROM, Drive.SLIDE_LEAST, Drive.SLIDE_MOST = math.rad(27), math.rad(20), math.rad(38)
Drive.SLIDE_FALL, Drive.SLIDE_SPEED, Drive.SLIDE_TURN, Drive.SLIDE_BACK = 1.7, 1.5, math.rad(18), math.rad(100)
Drive.SLIDE_STOP = math.rad(400) -- (and to hang again there)
Drive.TAP = 0.1 -- (seconds a tap holds Space = Sim.TAP_HOLD)
Drive.DRIFT = 3 -- (studs off the way being walked: plan again)
Drive.STUCK_TIME = 2 -- (seconds without getting STUCK_GAIN studs closer: plan again)
Drive.STUCK_GAIN = 0.2
Drive.JAM, Drive.JAM_GAIN = 0.3, 0.1 -- (3.5: seconds walking with the keys held and not JAM_GAIN studs closer: jammed between
-- walls as far apart as the body is wide (live a 2 stud gap: 2.3 s to scrape through, or never). On side on with shift lock,
-- half as wide)
Drive.HOP_LEFT, Drive.HOP_SPEED, Drive.HOP_AIR = 5, 0.85, 0.9 -- (3.5: along a damage brick (step.hops) it jumps with this many studs to go
-- at least, at this share of the walking speed; that long in the air is no fall. The last one stops over the spot)
Drive.UNDER = 2 -- (3.5: studs under the spot a walk goes to that are another floor: it fell)
Drive.LAND_Y = 1 -- (studs from the floor's top that count as standing on it)
Drive.LAND_EDGE = 0.5 -- (studs past a floor's outline a landing still counts: the body is 2 wide)
Drive.CORNER = 1.2 -- (3.5: a touchdown this close past b's outline may be a corner landing: the feet on b's edge)
Drive.HANG_TIME, Drive.HANG_MOVE = 1, 0.6 -- (3.5: seconds in the air within so many studs: wedged)
Drive.MISS_WAIT = 0.3 -- (3.5: seconds a corner landing gets to stand up (Roblox's hip spring) before it is a miss)
Drive.FALL_TIME = 0.5 -- (seconds off the floor while walking: fell)
Drive.LINEUP_TIME = 3 -- (seconds to line up at most)
Drive.BELOW = 3 -- (3.5: studs under the lowest spot of a move's plan: missed)
Drive.AIR_SLACK = 3 -- (seconds past the move's planned time: stuck)
-- (3.35, the wallhop: the camera turns when the falling legs reach the join, Recipes.HOP_ABOVE over it; at the latest
-- HOP_LATE s after the planned time. A touch-down in the wall's join HOP_GRACE s after the turn is the hop, no landing)
Drive.LEG_WAIT = 0.06 -- (3.5: seconds a steered leg waits at most for the body to be where the plan begins it)
Drive.LEG_BEHIND = 0.1 -- (studs behind there it still begins)
Drive.EDGE_EARLY = 0.05 -- (3.5: walked off an edge, a planned Space at most this much later comes before the fall starts)
Drive.HOP_LATE = Sim.HOP_LATE
Drive.HOP_GRACE = 0.35
Drive.SNAP = math.rad(30) -- (3.35 - 3.42: a facing that jumped this much turned the camera at once; 3.43: every script
-- facing is taken at once, as the sim takes it)
-- (3.41, a squeeze (world/auto/squeeze): studs off the sim's line before the follower stops to correct the rest of the
-- script from where the character is, at most FIXES times a try, FIX_GAP s apart)
Drive.SQUEEZE_DRIFT, Drive.SQUEEZE_FIXES, Drive.SQUEEZE_FIX_GAP = 0.1, 1, 0.1
-- (one: a search from where it stands takes the game ~30 s paused; live the start one mattered (the line-up turns
-- but doesn't step, 0.2 studs off), later ones in the air didn't save a try. What is left is the live tries' job
-- (AutoComplete.recover, Squeeze.nudge))

local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function unit(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-6 then return f.Unit end
	return fallback
end
local function angle(a, b)
	local x, y = flat(a), flat(b)
	if x.Magnitude < 1e-6 or y.Magnitude < 1e-6 then return math.pi end
	return math.acos(math.clamp(x.Unit:Dot(y.Unit), -1, 1))
end
-- (flat distance from p to the segment a..b)
local function segDist(p, a, b)
	local ab, ap = flat(b - a), flat(p - a)
	local len2 = ab:Dot(ab)
	local t = len2 > 1e-9 and math.clamp(ap:Dot(ab) / len2, 0, 1) or 0
	return (ap - ab * t).Magnitude
end

-- (3.43) where the body will be when this frame's keys move it, and its speed along dir
local function ahead(s, dt)
	local v = s.vel and flat(s.vel) or Vector3.zero
	return s.pos + v * (dt * (s.lag or Drive.LAG)), v
end

-- (3.43) the frame's keys and camera for walking toward `toward` while looking along `look` (the camera turns there with
-- the spring; the keys go the way to go around where it looks now). Looking where it walks, nothing is walked backwards
-- (Sim.walkKeys: a player turns round first); looking elsewhere on purpose (along the move ahead), any of the 8: a step
-- back to the run-in point is S, as a player backs up
local function walkCmd(s, toward, look, lock)
	local held = look and toward and flat(look).Magnitude > 1e-6 and flat(look).Unit:Dot(toward) < 0.999
	local w, a, sk, d
	if held then w, a, sk, d = Sim.camKeys(toward, s.look) else w, a, sk, d = Sim.walkKeys(toward, s.look) end
	return { w = w, a = a, s = sk, d = d, space = false, shiftLock = lock or false, look = look or toward or s.look }
end

-- the flat direction v turned `a` radians (the camera beside the way: a quarter turn = D goes along v)
local function beside(v, a)
	if not a or a == 0 then return v end
	return CamPlan.dir(CamPlan.yawOf(v) + a)
end

-- (noLock: the game has no shift lock. 3.5, steps.locked (world/auto/style): shift lock stays on all the way)
function Drive.new(steps, body, noLock)
	local self = setmetatable({ steps = steps, body = body, noLock = noLock or nil, ground = body.ground or 3, index = 0, phase = nil,
		locked = steps.locked == true and not noLock }, Drive)
	self:enter(1)
	return self
end

-- the recipe the follower plays for a step (one built from the step when the planner left none)
local function recipeOf(step)
	local r = step.recipes and step.recipes[step.index or 1]
	if r then return r end
	local dir = unit(step.q - step.p, Vector3.xAxis)
	return { name = "step", p = step.p, aim = step.q, dir = dir, run = true,
		script = step.script or { { t = 0, move = dir, tap = step.kind == "jump" or nil } } }
end

-- (3.5, in shift lock) where the camera looks at the start of a step: its long walk's look, else its move's; nil for a short
-- walk (made looking at what comes after it)
local function firstLook(st)
	local r = st.kind ~= "walk" and recipeOf(st) or nil
	if st.walkTurn then return beside(unit((r and r.p or st.q) - (st.at or st.p), Vector3.xAxis), st.walkTurn) end
	if not r then return nil end
	local a = (r.script or {})[1] or {}
	return a.face and flat(a.face).Unit or a.cam and CamPlan.dir(a.cam.start) or r.look or r.dir
end

-- (3.5) the leg r of the step being played starts from where it hangs now (world/auto/bounce)
function Drive:hold(r)
	self.event = nil
	self.rec, self.leg, self.phase = r, 1, "hold"
	self.dir = r.dir
	self.settle, self.lineT, self.clock, self.fresh, self.airborne, self.lined = 0, 0, nil, false, true, true
	self.settleAt, self.face, self.easy, self.tightNow, self.flow = nil, nil, false, false, false
	self.steer, self.rest, self.restSeg, self.hops, self.hopAt, self.begun = nil, {}, nil, {}, nil, {}
	self.onT, self.offBars, self.holding, self.tapWait, self.lowest = 0, 0, true, 0, nil
	self.offT, self.edgeTap, self.along, self.slidTo, self.slideA = 0, nil, nil, nil, nil
end

-- the move that goes on from a later platform of the route the body stands on (the furthest), nil when it stands on none
function Drive:ahead(pos)
	local step = self.step
	for i = #self.steps, self.index + 2, -1 do
		local f = self.steps[i].from
		if f and f ~= step.from and f ~= step.to and Floors.inside(f, pos, -Drive.LAND_EDGE)
			and math.abs(pos.Y - (Floors.heightAt(f, pos.X, pos.Z) + self.ground)) <= Drive.LAND_Y then return i end
	end
	return nil
end

-- (landedAt: the frame's state when a move's landing starts this one, for 3.44's flow)
function Drive:enter(i, landedAt)
	self.index = i
	local step = self.steps[i]
	self.step = step
	self.legFrom, self.best, self.bestT, self.offT = nil, math.huge, 0, 0
	self.settle, self.lineT, self.clock, self.fresh, self.airborne, self.lined = 0, 0, nil, false, false, false
	self.settleAt, self.led, self.backT = nil, false, 0
	self.face, self.rec, self.leg, self.correcting = nil, nil, 1, false
	self.hopAt, self.lastFace, self.hops, self.begun = nil, nil, {}, {}
	self.fixes, self.fixT, self.tryScore, self.tryAt = 0, nil, nil, nil
	self.side, self.jamT, self.jamBest = nil, 0, math.huge
	self.steer, self.rest, self.restSeg = nil, {}, nil -- (3.5: CamPlan.steer's and CamPlan.holds' states)
	self.inT, self.hopping, self.again = 0, false, nil
	self.onT, self.offBars, self.holding = 0, 0, nil
	self.offT, self.edgeTap = 0, nil
	self.lock = self.locked -- (shift lock while walking and lining up: on, but for a move planned without it)
	if not step then return end
	if step.kind == "walk" then
		self.phase = "walk"
		return
	end
	local r = recipeOf(step)
	self.rec = r
	self.dir = unit(r.dir or (r.aim - r.p), Vector3.xAxis)
	-- (3.5: a move with one key held and one the camera steers can be run into: only a tight one stops to line up)
	self.easy = (r.held or r.steered and not r.free) and true or false
	if self.easy then self.face = r.look end
	local a = (r.script or {})[1] or {}
	self.lock = self.locked and (self.easy or r.lock or a.lock or a.face or a.side) and true or false
	for _, seg in ipairs(r.script or {}) do
		if seg.face and flat(seg.face).Magnitude > 1e-6 then self.face = flat(seg.face).Unit break end
		if seg.side and seg.cam then self.face = CamPlan.dir(CamPlan.yaw(seg.cam, 0)) break end -- (3.38: side on)
	end
	-- (a line-up first: a tight move, a shift-lock move, a standing jump)
	self.tightNow = step.tight == true or (self.face ~= nil and not self.easy) or not r.run
	self.back = math.min(Drive.RUNUP, r.runup or Drive.RUNUP) -- (3.5: r.runup: a wall behind the takeoff, world/auto/style)
	self.runup = r.run and Floors.nearest(step.from, r.p - self.dir * self.back, 0) or r.p
	self.phase = "approach"
	-- (3.44, flow: landed from the move before on this move's floor, a running move without shift lock: no stop to walk
	-- back to the run-up point or to line up; it runs on along the move's line from where it landed and jumps at the
	-- takeoff, as a player chains jumps across poles. Not after a retry: that lines up)
	self.flow = false
	local prev = self.steps[i - 1]
	if Drive.FLOW and landedAt and prev and prev.kind ~= "walk" and step.from == prev.to and r.run and (self.face == nil or r.held or self.easy and not self.tightNow)
		and not r.squeeze then
		local along = (landedAt.pos - r.p):Dot(self.dir)
		local side = flat((landedAt.pos - r.p) - self.dir * along).Magnitude
		-- (3.5: on a damage brick only what needs no lining up: a miss there costs health)
		local off = angle(landedAt.look or self.face or self.dir, self.face or self.dir)
		local careful = step.from.harm and (step.tight or off > Drive.FLOW_TURN)
		if careful then
			self.tightNow = true
		elseif not (self.easy and off > Drive.WALK_TURN) and along <= Drive.FLOW_PAST and along >= -(Drive.RUNUP + Drive.DRIFT) and side <= Drive.FLOW_SIDE then
			self.flow, self.lined, self.leg, self.tightNow = true, true, 2, false
		end
	end
end

local function cmd(look, w, a, s, d, space, lock)
	return { w = w or false, a = a or false, s = s or false, d = d or false, space = space or false,
		shiftLock = lock or false, look = look }
end

-- the frame's keys for walking toward `way`, `left` studs to go: walkCmd's, side on once jammed (Drive.JAM). In shift lock any
-- of the 8 keys around where the camera looks
function Drive:walkOn(s, way, look, left, dt)
	if left < self.jamBest - Drive.JAM_GAIN or left > self.jamBest + 1 then
		self.jamBest, self.jamT = left, 0
	elseif self.pushing then
		self.jamT = self.jamT + dt
	end
	if self.side or (self.jamT > Drive.JAM and not self.noLock) then
		local side = Vector3.new(-way.Z, 0, way.X)
		if side:Dot(self.side or s.look) < 0 then side = -side end
		self.side = side
		return walkCmd(s, way, side, true)
	end
	local c
	if self.lock then
		local w, a, sk, d = Sim.camKeys(way, s.look)
		c = cmd(look, w, a, sk, d, false, true)
	else
		c = walkCmd(s, way, look)
	end
	self.pushing = c.w or c.a or c.s or c.d
	-- (3.5: along a damage brick in hops: a landing costs once what the steps cost again and again)
	if self.step.hops then
		if s.onFloor then self.hopping = false end
		if self.hopping then
			-- (over the spot by the time the keys let go have stopped it: down on it, not past it)
			local v = math.max(0, flat(s.vel or Vector3.zero):Dot(way))
			if left <= v * v / (2 * Force.CAP_AIR) + v * dt then return cmd(look or s.look, false, false, false, false, false, self.lock) end
		end
		if s.onFloor and left >= Drive.HOP_LEFT and flat(s.vel or Vector3.zero):Dot(way) >= Drive.HOP_SPEED * (self.body.walkSpeed or 16) then
			c.space, self.hopping = true, true
		end
	end
	return c
end

-- (3.5) whether the keys toward a spot it has to stand on exactly, `d` (flat) away, are held: let go where the body glides
-- onto it by itself (the keys arrive some frames late, and it slides on). Just beside it and slow: once it stands still
-- one frame of them, then it waits until that shows. At 60 FPS it ran 0.4 studs past a takeoff at a bar's end and fell
function Drive:holdsTo(s, d, dt)
	local lag, left = s.lag or Drive.LAG, d.Magnitude
	local v = flat(s.vel or Vector3.zero):Dot(d.Unit)
	if left < Drive.NUDGE and v < (self.body.walkSpeed or 16) / 2 then
		self.tapWait = (self.tapWait or 0) - 1
		if self.tapWait > 0 or v > 1 then return false end
		self.tapWait = math.ceil(lag) + 2
		return true
	end
	self.tapWait = 0
	return v * dt * (lag + 0.5) + v * math.abs(v) / (2 * Force.CAP_FLOOR) < left -- (the nearer of this frame and the next)
end

function Drive:fail(event, reason, s)
	self.event = { w = false, a = false, s = false, d = false, space = false, shiftLock = false, look = s.look,
		event = event, reason = reason }
	return self.event
end

-- (3.5) along plain bars to the spot h the next leg starts from: W and a side key, up until it stands on the last bar and along
-- it, then no key until it hangs again. nil when it is there (or needn't)
function Drive:alongBars(s, h, dt)
	local v = self.along
	if v == false then return nil end
	local lat = flat(s.pos - h.face):Dot(h.u)
	if not v then
		if math.abs(lat - h.lat) <= Drive.ALONG_NEAR then self.along = false return nil end
		v = { t = 0, from = lat, last = lat, still = 0, side = h.lat > lat and 1 or -1 }
		self.along = v
	end
	v.t = v.t + dt
	if s.pos.Y < h.lo - 2 then return self:fail("replan", "missed the landing", s) end
	if v.t > Drive.ALONG_TIME then return self:fail("replan", "stuck", s) end
	local c
	if not v.on then
		if math.abs(lat - v.last) > 0.02 then v.last, v.still = lat, 0 else v.still = v.still + dt end
		if (h.lat - lat) * v.side <= Drive.ALONG_STOP or math.abs(lat - v.from) > 0.2 and v.still > Drive.ALONG_STILL then
			v.on, v.stand = 0, 0
		else
			c = cmd(-h.n, true, v.side > 0, false, v.side < 0, false, true)
		end
	end
	if v.on then
		v.on = s.climbing and v.on + dt or 0
		v.stand = not s.climbing and s.onFloor and v.stand + dt or 0
		if v.on >= Drive.ALONG_ON then
			self.along, self.lineT, self.offBars = false, 0, 0
			return nil
		end
		c = cmd(-h.n, v.stand > Drive.ALONG_STAND, false, false, false, false, true)
		if v.stand > Drive.ALONG_STAND + 0.05 then v.stand = 0 end
	end
	c.exact = true
	return c
end

-- (3.5) does it hang still in goal's slot (world/auto/lodge)
function Drive:hangs(s, goal)
	return not s.onFloor and not s.climbing and (s.vel or Vector3.zero).Magnitude < Drive.LODGE_STILL and math.abs(s.vy or 0) < Drive.LODGE_STILL
		and Lodge.at(goal, s.pos, s.look) ~= nil
end

-- it does: the event, the key still held
function Drive:hung(r)
	local c = self.keys and table.clone(self.keys) or cmd(r.look, false, false, false, false, false, true)
	c.event, c.goal, c.rec = "hang", r.goal, r
	return c
end

-- (3.5) hanging between two walls, before the leg r that starts there: the key held and the camera where that starts, until both are so;
-- or a slide along them (r.slide, Lodge.slide) to where it goes out, then the same: it hangs again there
function Drive:lodged(s, dt)
	local r = self.rec
	self.lineT = self.lineT + dt
	if s.onFloor or s.pos.Y < r.mid.pos.Y - Drive.LODGE_LOST then return self:fail("replan", "missed the landing", s) end
	if self.lineT > Drive.LODGE_TIME then return self:fail("replan", "stuck", s) end
	local e, c = r.slide, nil
	local side = r.sideOf and r.sideOf ~= 0 and r.sideOf or 1
	if e and not self.slidTo then
		-- (it goes on a little after the turn back)
		if (e.pos - s.pos):Dot(e.dir) <= Drive.LODGE_LEAD then self.slidTo = true end
	end
	if e and not self.slidTo then
		-- (W and the key, turned until it creeps along them; turned back a little when it starts to fall)
		self.slideA = self.slideA or Drive.SLIDE_FROM
		if (s.vy or 0) < -Drive.SLIDE_FALL then self.slideA = self.slideA - Drive.SLIDE_BACK * dt
		elseif (s.vel or Vector3.zero):Dot(e.dir) < Drive.SLIDE_SPEED then self.slideA = self.slideA + Drive.SLIDE_TURN * dt end
		self.slideA = math.clamp(self.slideA, Drive.SLIDE_LEAST, Drive.SLIDE_MOST)
		c = cmd(Lodge.lean(e.dir, side, self.slideA), true, side < 0, false, side > 0, false, true)
		c.snap = true -- (a degree late is a fall)
	else
		if e then self.slideA = math.max(Lodge.REST, (self.slideA or 0) - Drive.SLIDE_STOP * dt) end
		local look = e and Lodge.lean(e.dir, side, self.slideA) or r.look
		c = cmd(look, false, side < 0, false, side > 0, false, true)
		c.snap = e ~= nil or nil
		local ok = angle(s.look, look) <= Drive.ALIGN_FINE and s.shiftLocked == true and (s.vel or Vector3.zero).Magnitude < Drive.LODGE_STILL and math.abs(s.vy or 0) < Drive.LODGE_STILL
		self.settle = ok and self.settle + dt or 0
		if self.settle >= Drive.LODGE_ON then
			if e then self.keys = c return self:hung(r) end
			self.phase, self.clock, self.fresh = "script", 0, true
			return nil
		end
	end
	c.exact = true
	return c
end

-- (an event, the frame's command, or nil to look again after moving to the next phase / step)
function Drive:frame(s, dt)
	local step, pos = self.step, s.pos
	if not step then return self:fail("arrived", nil, s) end
	if not self.legFrom then self.legFrom = pos end
	local onFloor = s.onFloor and not s.climbing
	local phase = self.phase
	-- (walking phases: fell, stuck)
	local function watch(dist)
		if not onFloor then
			self.offT = self.offT + dt
			if self.offT > (self.hopping and Drive.HOP_AIR or Drive.FALL_TIME) then return "fell" end
		else
			self.offT = 0
		end
		if dist < self.best - Drive.STUCK_GAIN then
			self.best, self.bestT = dist, 0
		else
			self.bestT = self.bestT + dt
			if self.bestT > Drive.STUCK_TIME then return "stuck" end
		end
		return nil
	end
	if phase == "walk" then
		local d = flat(step.q - pos)
		-- (3.5: there means standing there: live it said so falling past the last platform's edge)
		if d.Magnitude <= Drive.ARRIVE and onFloor then
			if pos.Y - self.ground < step.q.Y - Drive.UNDER then return self:fail("replan", "fell", s) end
			if self.index >= #self.steps then return self:fail("arrived", nil, s) end
			self:enter(self.index + 1)
			return nil
		end
		if segDist(pos, self.legFrom, step.q) > Drive.DRIFT then return self:fail("replan", "drifted off the route", s) end
		local why = watch(d.Magnitude)
		if why then return self:fail("replan", why, s) end
		if d.Magnitude < 0.05 then return cmd(s.look, false, false, false, false, false, self.lock) end
		-- (3.43: the camera starts turning for the next leg before the corner, as a player looks where they go next)
		return self:walkOn(s, d.Unit, self:lookAhead(pos, d.Unit, d.Magnitude, s.look), d.Magnitude, dt)
	end
	local r, dir, face = self.rec, self.dir, self.face
	-- (3.5: slipped off before the jump and standing on something lower: the jump can't work from there, live it was
	-- tried from the bar under it 10 times in a row, each try starting where the last one had fallen)
	if r.sampled and (phase == "approach" or phase == "lineup") and onFloor
		and pos.Y - self.ground < Floors.heightAt(step.from, pos.X, pos.Z) - Drive.FELL then
		return self:fail("replan", "fell", s)
	end
	-- (3.5: round something standing on the platform on the way to the takeoff, Route.lead)
	if phase == "approach" and self.leg == 1 and r.lead and not self.led then
		local d = flat(r.lead - pos)
		if d.Magnitude <= Drive.ARRIVE_EXACT then
			self.led, self.legFrom, self.best, self.bestT = true, pos, math.huge, 0
			return nil
		end
		if segDist(pos, self.legFrom, r.lead) > Drive.DRIFT then return self:fail("replan", "drifted off the route", s) end
		local why = watch(d.Magnitude)
		if why then return self:fail("replan", why, s) end
		local c = self:walkOn(s, d.Unit, self.lock and face or d.Unit, d.Magnitude, dt)
		if not self:holdsTo(s, d, dt) then c.w, c.a, c.s, c.d = false, false, false, false end
		return c
	end
	if phase == "approach" and self.leg == 1 then
		local target = self.runup
		-- (3.27: an easy running move joins its line beside the character, not back at the run-up point: walking back
		-- and turning round to run at it again was seen live)
		if r.run and not self.tightNow then
			local a0 = math.clamp((pos - r.p):Dot(dir), -self.back, -math.min(Drive.JOIN, self.back))
			target = Floors.nearest(step.from, r.p + dir * a0, 0)
		end
		local d = flat(target - pos)
		-- (an easy running move already behind its takeoff and facing it: no need to walk back to the run-up point)
		local along = (pos - r.p):Dot(dir)
		local side = flat((pos - r.p) - dir * along).Magnitude
		local skip = r.run and not self.tightNow and along <= -0.3 and along >= -(Drive.RUNUP + 1) and side <= 1
			and angle(s.look, face or dir) <= Drive.WALK_TURN
		-- (walked into the truss before the run-up point: the climb has begun)
		if s.climbing and step.kind == "climb" then
			self.phase, self.clock, self.fresh = "script", 0, true
			return nil
		end
		if d.Magnitude <= (r.sampled and Drive.ARRIVE_EXACT or Drive.ARRIVE) or skip then
			-- (3.5: an easy one too when the camera still has far to turn: there is no way left to do it on)
			if (self.tightNow or angle(s.look, face or dir) > Drive.WALK_TURN) and not self.lined then
				self.phase, self.settle, self.lineT = "lineup", 0, 0
			elseif r.run then
				self.leg, self.legFrom, self.best, self.bestT = 2, pos, math.huge, 0
			else
				self.phase, self.clock, self.fresh = "script", 0, true
			end
			return nil
		end
		if segDist(pos, self.legFrom, target) > Drive.DRIFT then return self:fail("replan", "drifted off the route", s) end
		local why = watch(d.Magnitude)
		if why then return self:fail("replan", why, s) end
		-- (3.43: close to the run-in the camera already looks along the move, so it is lined up at the takeoff as the sim
		-- has it; the keys still go to the run-in point)
		local ws = math.max(self.body.walkSpeed or 16, 1e-3)
		local look = (d.Magnitude <= Drive.LOOK_LEAD * ws) and (face or dir) or beside(d.Unit, step.walkTurn)
		local c = self:walkOn(s, d.Unit, look, d.Magnitude, dt)
		if r.sampled and not self:holdsTo(s, d, dt) then c.w, c.a, c.s, c.d = false, false, false, false end
		return c
	end
	if phase == "hold" and r.mid then return self:lodged(s, dt) end
	if phase == "hold" then
		-- (3.5: hanging on a truss's side: up or down to the height it jumps from, the camera to the side it jumps out of)
		if r.hold and r.hold.truss.plain then
			local c = self:alongBars(s, r.hold, dt)
			if c or self.event then return c end
		end
		self.lineT = self.lineT + dt
		self.offBars = s.climbing and 0 or self.offBars + dt
		if self.offBars > Drive.HOLD_OFF then return self:fail("replan", "missed the landing", s) end
		if self.lineT > Drive.HOLD_TIME then return self:fail("replan", "stuck", s) end
		local dy = r.y - pos.Y
		local speed = Sim.CLIMB_K * (self.body.walkSpeed or 16)
		local go = false
		if math.abs(dy) > Drive.HANG_Y then
			-- (close by: one frame of it, then it waits until that shows)
			local near = math.abs(dy) < speed * dt * ((s.lag or Drive.LAG) + 1.5)
			self.tapWait = (self.tapWait or 0) - 1
			go = not near or self.tapWait <= 0
			if go and near then self.tapWait = math.ceil(s.lag or Drive.LAG) + 2 end
		end
		local ok = s.climbing and math.abs(dy) <= Drive.HANG_Y + 0.02 and angle(s.look, r.look) <= Drive.ALIGN_FINE and s.shiftLocked == true and math.abs(s.vy or 0) < 1
		self.settle = ok and self.settle + dt or 0
		if self.settle >= Drive.SETTLE - 1e-9 then
			self.phase, self.clock, self.fresh = "script", 0, true
			return nil
		end
		local c = cmd(r.look, go and dy > 0, false, go and dy < 0, false, false, true)
		c.exact = true
		return c
	end
	if phase == "lineup" then
		local look = face or dir
		self.lineT = self.lineT + dt
		if self.lineT > Drive.LINEUP_TIME then return self:fail("replan", "couldn't line up", s) end
		local ok = angle(s.look, look) <= (self.lineT < Drive.ALIGN_WAIT and Drive.ALIGN_FINE or Drive.ALIGN) and (face == nil or s.shiftLocked == true)
			and flat(s.vel or Vector3.zero).Magnitude <= (self.lineT < Drive.ALIGN_WAIT and Drive.STILL or math.huge)
		self.settle = ok and (self.settle + dt) or 0
		-- (3.5: the turn pushed it off the takeoff (beside a wall or a low ceiling): back onto it, facing the same way, for
		-- BACK_TIME at most; what still holds it off then is part of the jump)
		-- (a jump tried again after a miss: onto its line, close: 0.2 beside it a head clipped the wall it passes, every try)
		local off, fine = flat(r.p - pos), r.fine
		if self.again and not r.sampled then off, fine = off - dir * off:Dot(dir), true end
		if (ok or (self.backT or 0) > 0) and (r.sampled or self.again) and (self.settle >= Drive.BACK_AFTER or (self.backT or 0) > 0) and off.Magnitude > (fine and Drive.ARRIVE_FINE or Drive.ARRIVE_EXACT) and (self.backT or 0) < (fine and Drive.FINE_TIME or Drive.BACK_TIME) then
			self.backT = (self.backT or 0) + dt
			local w, a, sk, d = false, false, false, false
			if self:holdsTo(s, off, dt) then w, a, sk, d = Sim.keysFor(off.Unit, look) end
			local c = cmd(look, w, a, sk, d, false, face ~= nil)
			c.exact = true
			return c
		end
		if self.settle >= Drive.SETTLE - 1e-9 then
			self.lined = true
			if r.run then
				self.phase, self.leg, self.legFrom, self.best, self.bestT = "approach", 2, pos, math.huge, 0
			else
				self.phase, self.clock, self.fresh = "script", 0, true
			end
			return nil
		end
		local c = cmd(look, false, false, false, false, false, face ~= nil or self.lock)
		c.exact = true -- (3.44: lined up to within CamPlan.DONE)
		return c
	end
	if phase == "approach" then
		-- (the run-in: along the move's line through the takeoff, the script's clock starts when it is passed)
		local along = (pos - r.p):Dot(dir)
		-- (3.43: passed by where the keys will move it, half a frame early: see Drive.LAG)
		local fut, v = ahead(s, dt)
		local lead = (fut - r.p):Dot(dir) + 0.5 * dt * math.max(0, v:Dot(dir))
		-- (passed the takeoff, or the move began early: grabbed the truss, or off the edge)
		-- (3.5: still going back: on a platform too small for a run-up it is at the run-up point and the takeoff at once.
		-- Live it jumped off backwards; the keys turn it round first)
		local back = v:Dot(dir) < -Drive.TURN_ROUND
		if ((along >= 0 or lead >= 0) and not back) or not onFloor then
			self.phase, self.clock, self.fresh = "script", 0, true
			return nil
		end
		local side = flat((pos - r.p) - dir * along).Magnitude
		if side > Drive.DRIFT or along < -(Drive.RUNUP + Drive.DRIFT) then return self:fail("replan", "drifted off the route", s) end
		local why = watch(-along)
		if why then return self:fail("replan", why, s) end
		-- (the straight key along the line; a diagonal back toward it only once off by CORRECT. 3.43: without shift lock
		-- too, the camera looking along the move (the spring), so it is lined up at the takeoff, as the sim starts)
		local off = flat((pos - r.p) - dir * along)
		local e = off.Magnitude
		if self.correcting then
			if e < Drive.CORRECT_DONE then self.correcting = false end
		elseif e > Drive.CORRECT then
			self.correcting = true
		end
		local go = (self.correcting and e > 1e-6) and (dir - off.Unit).Unit or dir
		if face then
			local w, a, sk, d = Sim.keysFor(go, self.easy and s.look or face)
			return cmd(face, w, a, sk, d, false, true)
		end
		return walkCmd(s, go, dir, self.lock)
	end
	-- script / air: the recipe's keys on the move's own clock
	local first = self.fresh
	-- (3.44: the script's first frame: the pilot's camera stroke starts again with the sim's seed)
	self.seedNow = first and CamPlan.seedOf(r.p) or nil
	if self.fresh then self.fresh = false else self.clock = self.clock + dt end
	local clock = self.clock
	if not onFloor then self.airborne, self.phase, self.settleAt = true, "air", nil end
	-- (3.5: a leg that ends hanging on a truss's side: there)
	if r.goal and r.goal.n and (r.goal.hang or r.legs and #r.legs > 0) and clock > (r.lateOf or 0) + 0.15 then
		-- (grabbed low, its feet under the bars: up onto them first)
		local at = s.climbing and pos.Y >= r.goal.floor.grab[1] and Bounce.at(r.goal, pos)
		self.onT = at and self.onT + dt or 0
		if self.onT >= Drive.HANG_ON then
			return { w = false, a = false, s = false, d = false, space = false, shiftLock = true, look = s.look, event = "hang", goal = r.goal, rec = r }
		end
	end
	-- (or between two walls)
	if r.goal and r.goal.lodge and clock > (r.lateOf or 0) + 0.15 then
		self.onT = self:hangs(s, r.goal) and self.onT + dt or 0
		if self.onT >= Drive.LODGE_ON then return self:hung(r) end
	end
	local to = step.to
	local function landed()
		return Floors.inside(to, pos, -Drive.LAND_EDGE)
			and math.abs(pos.Y - (Floors.heightAt(to, pos.X, pos.Z) + self.ground)) <= Drive.LAND_Y
	end
	local hopping = self.hopAt ~= nil and clock - self.hopAt < Drive.HOP_GRACE
	-- (off a ladder of bars: it stands on a bar until it jumps, world/auto/bounce)
	if r.hold and r.hold.truss.plain and onFloor and clock < (r.launch and r.launch.t or 0) + Drive.HOP_GRACE then hopping = true end
	if onFloor and not hopping and (self.airborne or (clock > 0 and landed() and not Floors.inside(step.from, pos, 0))) then
		-- (3.27: a ladder of parts: over the top the body may touch down on the top rung's edge for a frame, short of
		-- b, then walk on (live). The move's keys go on; still stuck after its time + AIR_SLACK)
		if not landed() and step.ladder and (s.pos.Y - self.ground) >= step.ladder.y - Drive.LAND_Y then
			self.airborne = false
		elseif not landed() and self:ahead(pos) then
			-- (3.5: down on a platform further along the route: on from there, not back)
			self:enter(self:ahead(pos), s)
			return nil
		elseif not landed() and clock - (self.settleAt or clock) < Drive.MISS_WAIT then
			-- (3.5: a corner landing (live: Landed with the root 0.4 past the block's corner, 1.5 low, then lifted onto it),
			-- or a brush of something on the way: the keys go on, a miss only when it still stands there after MISS_WAIT)
			self.settleAt = self.settleAt or clock
		elseif not landed() then return self:fail("replan", "missed the landing", s)
		elseif self.index >= #self.steps then return self:fail("arrived", nil, s)
		else
			self:enter(self.index + 1, s)
			return nil
		end
	end
	-- (3.5: fallen past everywhere the move goes: a miss at once, not only when a floor far below stops it)
	if first then
		self.lowest = math.min(step.p.Y, step.q.Y) + self.ground
		for _, p in ipairs(r.pts or {}) do self.lowest = math.min(self.lowest, p.Y) end
	end
	if not onFloor and not s.climbing and pos.Y < (self.lowest or -math.huge) - Drive.BELOW then return self:fail("replan", "missed the landing", s) end
	if clock > (self.holding and r.time or step.time or 1) + Drive.AIR_SLACK then return self:fail("replan", "stuck", s) end
	-- (3.5: past the move's time and in the same place for HANG_TIME, not on a floor: wedged there)
	if first or onFloor or not self.hangPos or (pos - self.hangPos).Magnitude > Drive.HANG_MOVE then self.hangPos, self.hangT = pos, clock end
	if clock > (self.holding and r.time or step.time or 1) and clock - self.hangT > Drive.HANG_TIME and not r.squeeze then return self:fail("replan", "stuck", s) end
	-- (3.41: a squeeze off its line: stop and correct the rest from here (world/autocomplete); not a fail)
	-- (at the start too: the line-up turns but doesn't step onto the takeoff, the plan is made again from where it stands)
	-- (3.41: a squeeze's live score: the best point of this try, for the next one (AutoComplete.recover))
	if r.squeeze and r.squeeze.goal then
		local sc = Squeeze.score(pos, r.squeeze, s.climbing)
		if sc < (self.tryScore or math.huge) then self.tryScore, self.tryAt = sc, pos end
	end
	if r.squeeze and r.pts and self.fixes < Drive.SQUEEZE_FIXES and (not self.fixT or clock - self.fixT >= Drive.SQUEEZE_FIX_GAP) then
		local pred = Drive.lineAt(r.pts, clock)
		if pred and (pred - pos).Magnitude > Drive.SQUEEZE_DRIFT then
			self.fixes, self.fixT = self.fixes + 1, clock
			return { w = false, a = false, s = false, d = false, space = false, shiftLock = true, look = s.look,
				event = "correct", clock = clock, off = (pred - pos).Magnitude }
		end
	end
	local script = r.script or {}
	local seg = script[1] or { t = 0 }
	local shift = 0 -- (3.35: the segments after a wallhop's turn follow it when the legs made it early or late)
	local fut = ahead(s, dt)
	local tapAt = nil -- (3.5: when the last tap began: it is held TAP whatever leg starts meanwhile)
	-- (3.5: walked off an edge: Roblox jumps only while it was off the floor for States.OFF_FLOOR_GRACE at most, counted from
	-- the last frame on it: this frame's evaluation is the third when it is first seen off. One frame later the key would be too late)
	self.offT = (onFloor or s.climbing or s.jumped or first) and 0 or (self.offT or 0) + dt
	local lag = (s.lag or 0) * dt
	local late = self.offT + 3 * dt + lag - States.OFF_FLOOR_GRACE
	local edge = self.offT > 0 and late > 1e-6 and not self.edged
	self.edged = self.offT > 0 and (self.edged or edge)
	for i, sg in ipairs(script) do
		local t = sg.t + shift
		local trig = (sg.hop and sg.hop + Recipes.HOP_ABOVE) or sg.drop
		if trig then
			-- (the turn: when the falling legs are at the join, not by the clock; each hop of a chain on its own fall. A
			-- `drop` segment (pressing into the wall before a sideways hop) starts the same way at its height)
			local at = self.hops[i]
			if not at then
				local feet = pos.Y - self.ground
				if (self.airborne and (s.vy or 0) < 0 and feet <= trig) or clock >= t + Drive.HOP_LATE - 1e-9 then
					at = clock
					self.hops[i] = at
					if sg.hop then self.hopAt = at end
				end
			end
			if at then
				if sg.hop then shift = at - sg.t end
				t = at
			else
				t = math.huge
			end
		elseif i > 1 and sg.path and not sg.tap and r.pts and t <= clock + 1e-9 and not self.begun[i] then
			-- (3.5: a leg the camera steers begins where the plan begins it, not only when: scraping past something leaves the
			-- body some hundredths of a second behind, and the turn to the next key beside a corner knocks it off its way)
			local at, was = Drive.lineAt(r.pts, sg.t), Drive.lineAt(r.pts, sg.t - Drive.LEG_WAIT)
			local way = at and was and flat(at - was)
			if way and way.Magnitude > 0.1 and clock < t + Drive.LEG_WAIT and flat(at - pos):Dot(way.Unit) > Drive.LEG_BEHIND then break end
			self.begun[i] = true
		end
		-- (3.5: the turn into a slot: where the plan makes it, a brush on the way cost some time)
		if i > 1 and i == #script and r.goal and r.goal.lodge and r.pts and t <= clock + 1e-9 and not self.begun[i] then
			if clock < t + Lodge.WAIT and Lodge.behind(r, pos) then break end
			self.begun[i] = true
		end
		if sg.tap and not trig and not r.hold then
			if not self.edgeTap and edge and t > clock and t - clock <= Drive.EDGE_EARLY + lag then self.edgeTap = { i = i, t = clock } end
			if self.edgeTap and self.edgeTap.i == i then shift = shift + self.edgeTap.t - t t = self.edgeTap.t end
		end
		-- (3.5: off a truss's side: the press takes OFF_EARLY s to throw the body off, the camera turns at once)
		if sg.tap and r.hold and not r.hold.truss.plain and clock >= t - Drive.OFF_EARLY then tapAt = t end
		if t <= clock + 1e-9 then
			seg = sg
			if sg.tap then tapAt = t end
		else break end
	end
	local want = nil
	local held, key = true, seg.side
	if seg.path then
		-- (3.5: one key held, the camera steers (CamPlan.steer), as the sim plans it, from where the camera looks now)
		self.steer = self.steer or CamPlan.newSteer(seg.path, seg.side, CamPlan.yawOf(s.look), seg.flick)
		local yaw
		yaw, held, key = CamPlan.steer(self.steer, fut.X, fut.Z, dt, (s.vel or Vector3.zero).X, (s.vel or Vector3.zero).Z, seg.side, seg.on,
			self.offT > 0)
		held = held and clock >= (seg.keyAt or 0) - 1e-9 -- (off bars: turned first, that lets go of them)
		face = CamPlan.dir(yaw)
	elseif seg.move then
		want = unit(seg.move, nil)
	elseif seg.toward then
		local d = flat(seg.toward - ahead(s, dt)) -- (3.43: from where the keys will move it)
		want = unit(d, nil)
		-- (3.5: climbing beside its point: on the way it came, see Sim.CLIMB_NEAR)
		if first then self.climbWay = nil end
		if d.Magnitude > Sim.CLIMB_NEAR then self.climbWay = want elseif s.climbing and self.climbWay then want = self.climbWay end
		-- (3.5: a still camera's leg: the keys let go so that it stops there)
		if seg.stop and want and not s.climbing then
			if self.restSeg ~= seg then self.restSeg, self.rest.rest = seg, false end
			if not CamPlan.holds(self.rest, d.Magnitude, flat(s.vel or Vector3.zero):Dot(want)) then want = nil end
		end
	end
	local space = seg.jump == true or (tapAt ~= nil and clock - tapAt < Drive.TAP - 1e-9)
	-- (3.29: let go once the jump took (Jumping, Freefall, Climbing): Space still held on a truss jumps off it, live
	-- 5 grabs and drops in 2.5 s)
	-- (3.5: a coyote jump (a late tap, not onto a truss) keeps it the whole tap: started while already falling, one push
	-- rose 5.9 studs live where a held 0.1 s tap rose 7.5)
	-- (off a truss's side: once it is off)
	if s.jumped and not (r.hold and s.climbing) and not seg.hop and not (r.late and (r.fine or not r.climb)) then space = false end -- (3.35: a wallhop's Space is the second jump)
	if seg.path then
		local kw, ka, ks, kd = CamPlan.keys(key)
		local c = cmd(face, held and kw, held and ka, held and ks, held and kd, space, not seg.free)
		c.snap = true
		return c
	end
	face = (seg.face and flat(seg.face).Magnitude > 1e-6) and flat(seg.face).Unit or not self.easy and face or nil
	if seg.side and seg.cam then face = CamPlan.dir(CamPlan.yaw(seg.cam, clock)) end -- (3.38: side on, facing the camera)
	if seg.cam and not face then
		-- (3.37, a thread: the camera exactly on its plan every frame (the plan is the smooth part), the keys picked
		-- around it the way the sim picks them)
		local look = CamPlan.dir(CamPlan.yaw(seg.cam, clock))
		local w, a, sk, d = Sim.camKeys(want, look)
		local c = cmd(look, w, a, sk, d, space, seg.lock)
		c.snap = true
		return c
	end
	if face then
		local w, a, sk, d = false, false, false, false
		if want then w, a, sk, d = Sim.keysFor(want, face) end
		local c = cmd(face, w, a, sk, d, space, true)
		-- (a flick: the camera turns all the way this frame, as the mouse did live)
		-- (3.41: a squeeze's script already sweeps the camera a little each frame (world/auto/squeeze): each of its
		-- angles is taken as it comes, so the body turns as in the sim; the follower's own smoothing lagged behind it)
		-- (3.43: every facing of a script is taken at once: the sim turns the body to it at the segment's start, so a
		-- smaller turn made smoothly left the body behind the plan)
		c.snap = seg.squeeze == true or angle(s.look, face) > 1e-4
		self.lastFace = face
		return c
	end
	-- (3.43: no shift lock: the camera turns toward the way with the spring and the keys are the nearest of the 8 around
	-- it, as the sim plans it: the walk follows the plan while the camera is still turning)
	-- (3.5: in shift lock the same, the camera beside the way (seg.turn) for the key that is held)
	if not want then return cmd(seg.look or s.look, false, false, false, false, space, seg.lock) end
	-- (3.44: a `look` segment: the camera turns to the next move before landing, the keys still go the way: any of 8)
	if seg.look then
		local w, a, sk, d = Sim.camKeys(want, s.look)
		return cmd(seg.look, w, a, sk, d, space, seg.lock)
	end
	local w, a, sk, d = Sim.camKeys(want, s.look) -- (3.44: any of the 8, as the sim's script)
	return cmd(beside(want, seg.turn), w, a, sk, d, space, seg.lock)
end

-- (3.43) where the camera looks while walking a walk step toward the flat direction way, `left` studs from its end: the
-- way, and from LOOK_LEAD s before the end the next step's way (a walk's, a move's run-in), as a player looks ahead. now: where
-- it looks now
function Drive:lookAhead(pos, way, left, now)
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	local far = left > Drive.LOOK_LEAD * ws
	-- (3.5, in shift lock: a long walk's own look, then the next step's)
	if self.locked then
		if far and self.step.walkTurn then return beside(way, self.step.walkTurn) end
		for i = self.index + 1, #self.steps do
			local look = firstLook(self.steps[i])
			if look then return look end
		end
		return now
	end
	if far then return way end
	local nx = self.steps[self.index + 1]
	if not nx then return way end
	local next
	if nx.kind == "walk" then next = unit(nx.q - nx.p, way) else
		local r = recipeOf(nx)
		next = unit(r.dir or (r.aim - r.p), way)
	end
	-- (a turn of more than a right angle: the camera waits for the corner, the walk there isn't backwards)
	if next:Dot(way) < 0 then return way end
	return next
end

-- (3.41) where a sim line (points with .t) is at time t: between its points; nil past its end
function Drive.lineAt(pts, t)
	local tt = pts.t
	if not tt or #pts == 0 or t > tt[#tt] then return nil end
	if t <= tt[1] then return pts[1] end
	local lo, hi = 1, #pts
	while hi - lo > 1 do
		local m = math.floor((lo + hi) / 2)
		if tt[m] <= t then lo = m else hi = m end
	end
	local w = (t - tt[lo]) / math.max(tt[hi] - tt[lo], 1e-9)
	return pts[lo]:Lerp(pts[hi], w)
end

-- (3.41) the rest of the current squeeze from clock on, as corrected (script and line with t from the move's start)
function Drive:correct(script, pts, best, clock)
	local r = self.rec
	if not r then return end
	local keep = {}
	for _, sg in ipairs(r.script or {}) do if sg.t < clock then keep[#keep + 1] = sg end end
	for _, sg in ipairs(script) do
		local c = table.clone(sg)
		c.t = sg.t + clock
		keep[#keep + 1] = c
	end
	local line = { t = {} }
	for i, p in ipairs(pts or {}) do line[i] = p; line.t[i] = pts.t[i] + clock end
	local nr = table.clone(r)
	nr.script, nr.squeeze, nr.t0, nr.pts = keep, best, clock, (#line > 0) and line or nil
	self.rec = nr
	local step = self.step
	if step and step.recipes and step.recipes[step.index or 1] == r then step.recipes[step.index or 1] = nr end
end

-- (3.29) step i from its start again after a rewind, lined up this time
function Drive:retry(i)
	self.event = nil
	self:enter(i)
	if self.step and self.step.kind ~= "walk" then self.tightNow, self.again = true, true end
end

function Drive:update(s)
	if self.event then return self.event end
	local dt = s.dt or 1 / 60
	self.inT = self.inT + dt -- (3.5: seconds in this step)
	self.seedNow = nil
	for _ = 1, 6 do
		local c = self:frame(s, dt)
		if c then
			if self.seedNow and not c.event then c.camSeed = self.seedNow end
			return c
		end
		self.seedNow = nil
	end
	return cmd(s.look, false)
end

return Drive
