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
local Sim = import("world/trajectory/sim")
local CamPlan = import("world/auto/camplan")
local Recipes = import("world/auto/recipes")
local Squeeze = import("world/auto/squeeze")

local Drive = {}
Drive.__index = Drive
Drive.RUNUP = 2 -- (studs of running start before a takeoff)
Drive.CORRECT, Drive.CORRECT_DONE = 0.4, 0.1 -- (3.27: studs off a shift-lock run-in's line before a diagonal key
-- steers back, and how close it comes before the straight key again: no key flipping every few frames)
Drive.JOIN = 0.8 -- (3.27: studs before the takeoff an easy move's run-in may be joined, at the least)
Drive.ARRIVE = 0.6 -- (studs from a point that count as there)
Drive.WALK_TURN = math.rad(45) -- (an easy move's run-in already under way: the camera this close to the move's way)
-- (3.43: the keys are the nearest of the 8 around the camera, which turns with CamPlan.turn (world/auto/pilot), the
-- turn the sim plans with; Roblox moves with the keys the follower picks some frames later (s.lag: the pilot measures how
-- many frames its own presses take to reach Roblox; LAG until it knows), so where the body is then counts: that many
-- frames ahead at its speed. A move's script starts when that point passes the takeoff, half a frame early (the line is
-- crossed anywhere in a frame: on average the takeoff is then on the spot the sim took off from))
Drive.LAG = 0
Drive.LOOK_LEAD = 0.45 -- (3.43: seconds of walking before a run-in the camera starts looking along the move)
-- (3.44, flow: a move whose floor the last move landed on is run into from the landing, no stop: when the landing is at
-- most FLOW_PAST studs past the takeoff along the move and FLOW_SIDE beside its line)
Drive.FLOW = true
Drive.FLOW_PAST = 0.3
Drive.FLOW_SIDE = 1.2
Drive.ALIGN = math.rad(8) -- (lined up: the camera this close to the move's direction)
Drive.SETTLE = 0.25 -- (seconds standing lined up before a tight move)
Drive.TAP = 0.1 -- (seconds a tap holds Space = Sim.TAP_HOLD)
Drive.DRIFT = 3 -- (studs off the way being walked: plan again)
Drive.STUCK_TIME = 2 -- (seconds without getting STUCK_GAIN studs closer: plan again)
Drive.STUCK_GAIN = 0.2
Drive.LAND_Y = 1 -- (studs from the floor's top that count as standing on it)
Drive.LAND_EDGE = 0.5 -- (studs past a floor's outline a landing still counts: the body is 2 wide)
Drive.FALL_TIME = 0.5 -- (seconds off the floor while walking: fell)
Drive.LINEUP_TIME = 3 -- (seconds to line up at most)
Drive.AIR_SLACK = 3 -- (seconds past the move's planned time: stuck)
-- (3.35, the wallhop: the camera turns when the falling legs reach the join, Recipes.HOP_ABOVE over it; at the latest
-- HOP_LATE s after the planned time. A touch-down in the wall's join HOP_GRACE s after the turn is the hop, no landing)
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

function Drive.new(steps, body)
	local self = setmetatable({ steps = steps, body = body, ground = body.ground or 3, index = 0, phase = nil }, Drive)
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

-- (landedAt: the frame's state when a move's landing starts this one, for 3.44's flow)
function Drive:enter(i, landedAt)
	self.index = i
	local step = self.steps[i]
	self.step = step
	self.legFrom, self.best, self.bestT, self.offT = nil, math.huge, 0, 0
	self.settle, self.lineT, self.clock, self.fresh, self.airborne, self.lined = 0, 0, nil, false, false, false
	self.face, self.rec, self.leg, self.correcting = nil, nil, 1, false
	self.hopAt, self.lastFace, self.hops = nil, nil, {}
	self.fixes, self.fixT, self.tryScore, self.tryAt = 0, nil, nil, nil
	if not step then return end
	if step.kind == "walk" then
		self.phase = "walk"
		return
	end
	local r = recipeOf(step)
	self.rec = r
	self.dir = unit(r.dir or (r.aim - r.p), Vector3.xAxis)
	for _, seg in ipairs(r.script or {}) do
		if seg.face and flat(seg.face).Magnitude > 1e-6 then self.face = flat(seg.face).Unit break end
		if seg.side and seg.cam then self.face = CamPlan.dir(CamPlan.yaw(seg.cam, 0)) break end -- (3.38: side on)
	end
	-- (a line-up first: a tight move, a shift-lock move, a standing jump)
	self.tightNow = step.tight == true or self.face ~= nil or not r.run
	self.runup = r.run and Floors.nearest(step.from, r.p - self.dir * Drive.RUNUP, 0) or r.p
	self.phase = "approach"
	-- (3.44, flow: landed from the move before on this move's floor, a running move without shift lock: no stop to walk
	-- back to the run-up point or to line up; it runs on along the move's line from where it landed and jumps at the
	-- takeoff, as a player chains jumps across poles. Not after a retry: that lines up)
	self.flow = false
	local prev = self.steps[i - 1]
	if Drive.FLOW and landedAt and prev and prev.kind ~= "walk" and step.from == prev.to and r.run and self.face == nil
		and not r.squeeze then
		local along = (landedAt.pos - r.p):Dot(self.dir)
		local side = flat((landedAt.pos - r.p) - self.dir * along).Magnitude
		if along <= Drive.FLOW_PAST and along >= -(Drive.RUNUP + Drive.DRIFT) and side <= Drive.FLOW_SIDE then
			self.flow, self.lined, self.leg, self.tightNow = true, true, 2, false
		end
	end
end

local function cmd(look, w, a, s, d, space, lock)
	return { w = w or false, a = a or false, s = s or false, d = d or false, space = space or false,
		shiftLock = lock or false, look = look }
end

function Drive:fail(event, reason, s)
	self.event = { w = false, a = false, s = false, d = false, space = false, shiftLock = false, look = s.look,
		event = event, reason = reason }
	return self.event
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
			if self.offT > Drive.FALL_TIME then return "fell" end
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
		if d.Magnitude <= Drive.ARRIVE then
			if self.index >= #self.steps then return self:fail("arrived", nil, s) end
			self:enter(self.index + 1)
			return nil
		end
		if segDist(pos, self.legFrom, step.q) > Drive.DRIFT then return self:fail("replan", "drifted off the route", s) end
		local why = watch(d.Magnitude)
		if why then return self:fail("replan", why, s) end
		-- (3.43: the camera starts turning for the next leg before the corner, as a player looks where they go next)
		return walkCmd(s, d.Unit, self:lookAhead(pos, d.Unit, d.Magnitude))
	end
	local r, dir, face = self.rec, self.dir, self.face
	if phase == "approach" and self.leg == 1 then
		local target = self.runup
		-- (3.27: an easy running move joins its line beside the character, not back at the run-up point: walking back
		-- and turning round to run at it again was seen live)
		if r.run and not self.tightNow then
			local a0 = math.clamp((pos - r.p):Dot(dir), -Drive.RUNUP, -Drive.JOIN)
			target = Floors.nearest(step.from, r.p + dir * a0, 0)
		end
		local d = flat(target - pos)
		-- (an easy running move already behind its takeoff and facing it: no need to walk back to the run-up point)
		local along = (pos - r.p):Dot(dir)
		local side = flat((pos - r.p) - dir * along).Magnitude
		local skip = r.run and not self.tightNow and along <= -0.3 and along >= -(Drive.RUNUP + 1) and side <= 1
			and angle(s.look, dir) <= Drive.WALK_TURN
		-- (walked into the truss before the run-up point: the climb has begun)
		if s.climbing and step.kind == "climb" then
			self.phase, self.clock, self.fresh = "script", 0, true
			return nil
		end
		if d.Magnitude <= Drive.ARRIVE or skip then
			if self.tightNow and not self.lined then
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
		local look = (d.Magnitude <= Drive.LOOK_LEAD * ws) and (face or dir) or d.Unit
		return walkCmd(s, d.Unit, look)
	end
	if phase == "lineup" then
		local look = face or dir
		self.lineT = self.lineT + dt
		if self.lineT > Drive.LINEUP_TIME then return self:fail("replan", "couldn't line up", s) end
		local ok = angle(s.look, look) <= Drive.ALIGN and (face == nil or s.shiftLocked == true)
		self.settle = ok and (self.settle + dt) or 0
		if self.settle >= Drive.SETTLE - 1e-9 then
			self.lined = true
			if r.run then
				self.phase, self.leg, self.legFrom, self.best, self.bestT = "approach", 2, pos, math.huge, 0
			else
				self.phase, self.clock, self.fresh = "script", 0, true
			end
			return nil
		end
		local c = cmd(look, false, false, false, false, false, face ~= nil)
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
		if along >= 0 or lead >= 0 or not onFloor then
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
			local w, a, sk, d = Sim.keysFor(go, face)
			return cmd(face, w, a, sk, d, false, true)
		end
		return walkCmd(s, go, dir)
	end
	-- script / air: the recipe's keys on the move's own clock
	local first = self.fresh
	-- (3.44: the script's first frame: the pilot's camera stroke starts again with the sim's seed)
	self.seedNow = first and CamPlan.seedOf(r.p) or nil
	if self.fresh then self.fresh = false else self.clock = self.clock + dt end
	local clock = self.clock
	if not onFloor then self.airborne, self.phase = true, "air" end
	local to = step.to
	local function landed()
		return Floors.inside(to, pos, -Drive.LAND_EDGE)
			and math.abs(pos.Y - (Floors.heightAt(to, pos.X, pos.Z) + self.ground)) <= Drive.LAND_Y
	end
	local hopping = self.hopAt ~= nil and clock - self.hopAt < Drive.HOP_GRACE
	if onFloor and not hopping and (self.airborne or (clock > 0 and landed() and not Floors.inside(step.from, pos, 0))) then
		-- (3.27: a ladder of parts: over the top the body may touch down on the top rung's edge for a frame, short of
		-- b, then walk on (live). The move's keys go on; still stuck after its time + AIR_SLACK)
		if not landed() and step.ladder and (s.pos.Y - self.ground) >= step.ladder.y - Drive.LAND_Y then
			self.airborne = false
		elseif not landed() then return self:fail("replan", "missed the landing", s)
		elseif self.index >= #self.steps then return self:fail("arrived", nil, s)
		else
			self:enter(self.index + 1, s)
			return nil
		end
	end
	if clock > (step.time or 1) + Drive.AIR_SLACK then return self:fail("replan", "stuck", s) end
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
	for i, sg in ipairs(script) do
		local t = sg.t + shift
		local trig = (sg.hop and sg.hop + Recipes.HOP_ABOVE) or sg.drop
		if sg.pass and not trig then
			-- (3.43: a corner: once the body has passed the one before (Sim.passed), or PASS_LATE s after its time)
			local at = self.hops[i]
			if not at and (Sim.passed(fut, sg) or clock >= t + Sim.PASS_LATE - 1e-9) then
				at = clock
				self.hops[i] = at
			end
			if at then shift, t = at - sg.t, at else t = math.huge end
		elseif trig then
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
		end
		if t <= clock + 1e-9 then seg = sg else break end
	end
	local want = nil
	if seg.move then
		want = unit(seg.move, nil)
	elseif seg.toward then
		want = unit(seg.toward - ahead(s, dt), nil) -- (3.43: from where the keys will move it)
	end
	local space = seg.jump == true or (seg.tap == true and clock - seg.t < Drive.TAP - 1e-9)
	-- (3.29: let go once the jump took (Jumping, Freefall, Climbing): Space still held on a truss jumps off it, live
	-- 5 grabs and drops in 2.5 s)
	if s.jumped and not seg.hop then space = false end -- (3.35: a wallhop's Space is the second jump)
	face = (seg.face and flat(seg.face).Magnitude > 1e-6) and flat(seg.face).Unit or face
	if seg.side and seg.cam then face = CamPlan.dir(CamPlan.yaw(seg.cam, clock)) end -- (3.38: side on, facing the camera)
	if seg.cam and not face then
		-- (3.37, a thread: the camera exactly on its plan every frame (the plan is the smooth part), the keys picked
		-- around it the way the sim picks them)
		local look = CamPlan.dir(CamPlan.yaw(seg.cam, clock))
		local w, a, sk, d = Sim.camKeys(want, look)
		local c = cmd(look, w, a, sk, d, space, false)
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
	if not want then return cmd(seg.look or s.look, false, false, false, false, space) end
	-- (3.44: a `look` segment: the camera turns to the next move before landing, the keys still go the way: any of 8)
	if seg.look then
		local w, a, sk, d = Sim.camKeys(want, s.look)
		return cmd(seg.look, w, a, sk, d, space)
	end
	local w, a, sk, d = Sim.camKeys(want, s.look) -- (3.44: any of the 8, as the sim's script)
	return cmd(want, w, a, sk, d, space)
end

-- (3.43) where the camera looks while walking a walk step toward the flat direction way, `left` studs from its end: the
-- way, and from LOOK_LEAD s before the end the next step's way (a walk's, a move's run-in), as a player looks ahead
function Drive:lookAhead(pos, way, left)
	local ws = math.max(self.body.walkSpeed or 16, 1e-3)
	if left > Drive.LOOK_LEAD * ws then return way end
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
	if self.step and self.step.kind ~= "walk" then self.tightNow = true end
end

function Drive:update(s)
	if self.event then return self.event end
	local dt = s.dt or 1 / 60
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
