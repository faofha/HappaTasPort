-- ================================================================================================
--  TRAJECTORY SIM  (TASpectrum world, V3.1 Show Trajectory; V3.13: Roblox's frame structure): a copy of the
--  character's movement, run ahead from a start state the way Roblox runs it. Roblox works the humanoid out once a
--  rendered frame, on the frame's first physics step: the floor and ladder sensors (world/trajectory/sense), the
--  timers and the state table (world/trajectory/states), the targets (world/trajectory/control). Every 1/240 s step
--  of that frame then pushes towards those targets (world/trajectory/force) and moves the body (the velocity changes
--  first, then the position moves at it). At 60 FPS a frame is 4 steps, at 240 one, at 165 one or two in turn
--  (st.frameSteps), so the same keys give a slightly different path at each frame rate, as in the game.
--  Walls, ceilings and the head come from `world` (Roblox's own Raycast / Blockcast in the game), so any part shape
--  and rotation counts; trusses, bounce pads, jump launchers and conveyors keep the rules measured live.
--  Pure: no engine, no instances.
--  Sim.run(start, input, world, opts) -> points (every opts.every s, the start first, the final point last),
--    points.t[i] = point i's game time from the start; info { jumped, cut, look (the body's facing at the end) }
--    start = { pos, vel, onFloor, offTime, jumping, airJumped, climb? ({ n = the truss face's outward normal, top =
--              its top's height, p?, face? }), ground (root height over the floor), box (collision box), cf (its
--              rotation), walkSpeed, jumpSpeed, maxSlope (degrees), gravity, top? (head room), floorNormal?,
--              state? (the humanoid's: Running / Jumping / Freefall / Landed / Climbing), timer? (its state timer),
--              timeOffFloor?, landedLeft?, ladderCountdown?, frameSteps? (physics steps per frame, repeated),
--              stepsPerFrame? (when no frameSteps), autoRotate? (false: shift lock / first person), spin? (its
--              turning speed, rad/s about +Y) }
--    input = { move (horizontal, length up to 1), jump (held the whole time), tap (one jump at the start, if it can:
--              the red line) }, or input = { script = { seg, ... } } (Auto Complete's moves, 3.23): seg = { t (seconds
--              from the start, ascending, the first 0), move? (as above; none: no keys), toward? (a point: the move is
--              the flat direction to it, worked out each frame), tap? (Space pressed at the segment's start), jump?
--              (Space held through the segment), face? (shift lock: the body faces this flat direction), pass?,
--              along? (3.43: a corner: the segment starts once the body passed `pass` along `along`, see Sim.passed),
--              look? (3.44: no shift lock: the camera turns toward this flat direction, the keys still go the way) };
--              the segment is picked at each frame's start
--    info = { jumped, cut, look, wall? (a wall stopped the body), wallPart?, climbed? (a truss was grabbed), ceiling?
--             (the head hit something) }
--    world = { ray(origin, dir, t) -> { pos, normal, part, vel?, carry? }?, cast(cf, size, dir, t) -> { pos, normal,
--              dist, part, vel?, carry? }? (t = the step's game time from the start: moving parts are asked where they
--              will be then; vel = that surface's speed, carry = it carries a character standing on it),
--              near(pos, t)? (a moving part may be near pos), overlap(cf, size)?, surface(part)?,
--              effect(part) -> effect? ({ kind = "bounce", power, relative? } a kit bounce pad, { kind = "conveyor",
--              vel }, { kind = "truss", top }), launcher(pos, box, rot) -> { up, force }? (a kit jump launcher) }
--    opts  = { time, every, below? (3.41: cut once falling under this height, off any truss), trace? (3.43: called each
--              frame of a script with (t, pos at the frame's start, the walk, the camera's yaw, the segment)), deadline? (os.clock()
--              limit: the line is cut there), slice? ({ sliceEnd }: inside a
--              coroutine, it yields when os.clock() passes sliceEnd and goes on when resumed) }
-- ================================================================================================
local States = import("world/trajectory/states")
local Sense = import("world/trajectory/sense")
local Control = import("world/trajectory/control")
local Force = import("world/trajectory/force")
local CamPlan = import("world/auto/camplan")

local Sim = {}

Sim.STEP = 1 / 240
-- (a floor jump, measured live 2026-11-28 at 240, 120, 60 and 30 FPS: first step 53.00 up at JumpPower 50, the top 7.269
-- (7.266 at 60 / 30 FPS) every time: 1.06 x JumpPower. The 1.0757 is a jump off a TRUSS: 38.03 out and up = 1.0757 x
-- 50 / sqrt 2, measured on a lone truss)
Sim.JUMP_SCALE = 1.06
Sim.CLIMB_JUMP_SCALE = 1.0757
Sim.COYOTE = States.JUMP_MAX_OFF_FLOOR
-- (trusses, measured live 2026-11-23: a climb starts when the body touches a truss face it walks into; climbing speed
-- 0.7 x WalkSpeed, up for any move unless it points more than 0.2 away from the truss (down), none: it hangs; at 2.4
-- studs above the top it steps over. A jump off it: the jump speed at 45 degrees out and up, half the climbing speed
-- moved from out to up)
Sim.CLIMB_DELAY, Sim.CLIMB_K, Sim.CLIMB_OVER = 0, 0.7, 2.4
-- (3.27, a ladder of plain parts, live 2026-12-15 at 165 FPS: climbed at 11.2 stud/s (0.7 x 16, as a truss), the
-- climb ended with the root 2.0 over the top rung's top (Roblox's rule no longer sees a ladder), then it stood on the
-- tower behind. Sense.ladderTop is the last ray that hit, up to a ray's spacing under the rung's top: half of it added)
Sim.PLAIN_OVER = 2.0
-- a script's walk the way the follower can make it (Auto Complete): without shift lock the camera turns toward the way
-- with CamPlan.turn (3.44's strokes; before, at most SCRIPT_TURN a second) and the walk is the nearest of the 8 W / A / S / D
-- directions around it; with shift lock (`face`) the 8 directions around the facing, switched at once like keys
Sim.SCRIPT_TURN = math.rad(360)
-- the W / A / S / D held to walk along dir (flat) with shift lock facing face: the nearest of the 8 key directions
function Sim.keysFor(dir, face)
	local f = Vector3.new(face.X, 0, face.Z).Unit
	local r = f:Cross(Vector3.yAxis)
	local k = math.floor(math.atan2(dir:Dot(r), dir:Dot(f)) / (math.pi / 4) + 0.5) % 8
	return k == 0 or k == 1 or k == 7, k == 5 or k == 6 or k == 7, k == 3 or k == 4 or k == 5, k == 1 or k == 2 or k == 3
end
-- the walk direction of those keys (zero when they cancel out)
function Sim.keyDir(w, a, s, d, face)
	local f = Vector3.new(face.X, 0, face.Z).Unit
	local r = f:Cross(Vector3.yAxis)
	local v = f * ((w and 1 or 0) - (s and 1 or 0)) + r * ((d and 1 or 0) - (a and 1 or 0))
	return v.Magnitude > 1e-6 and v.Unit or Vector3.zero
end
-- (3.37) the keys a person holds to walk along want with the camera looking camDir: the nearest of the 8 directions
-- around the camera (nothing held without a way to go). The sim and the follower both call this
function Sim.camKeys(want, camDir)
	if not want or Vector3.new(want.X, 0, want.Z).Magnitude < 1e-6 then return false, false, false, false end
	return Sim.keysFor(want, camDir)
end
-- (3.43) whether pos has passed a script segment's corner: past seg.pass along seg.along (flat)
Sim.PASS_LATE = 0.25 -- (seconds after its time a corner segment starts at the latest)
function Sim.passed(pos, seg)
	local a = seg.along
	if not (seg.pass and a) then return true end
	return (pos.X - seg.pass.X) * a.X + (pos.Z - seg.pass.Z) * a.Z >= 0
end
-- (3.43) the keys for walking along want while the camera turns toward it (no shift lock): the nearest of the 8 around
-- the camera, but nothing with S (want more than 112.5 degrees off): a player turns round before walking back. The sim
-- and the follower both call this
function Sim.walkKeys(want, camDir)
	local w, a, s, d = Sim.camKeys(want, camDir)
	if s then return false, false, false, false end
	return w, a, s, d
end
Sim.LAUNCH_TIME = 0.125
Sim.LAUNCH_DELAY = 0.05 -- (the kit polls for the launch once a frame, its push starts the frame after: live ~0.05 s)
local GAIN = Force.GAIN
local SKIN = 0.01
-- (studs a wall or ceiling check starts behind the body: Roblox's casts skip a part they start in. Half the body's depth)
local BACK = 0.5
local CLIMB_AWAY = 0.2 -- (how far a move must point away from a truss to climb down, live)
-- (the body against a wall: Roblox's contacts let the box in a little, live the root rests 0.39 - 0.48 from a wall face)
local WALL_SHRINK = 0.15
local SKIN_TOP = 0.05 -- (the wall box stops this far under the head's top, like the ceiling check)
-- (a face steeper than this (normal.Y below it) is a wall even when MaxSlopeAngle (89) allows it: live wedges of 50 - 67
-- degrees were walked up, 68 stalled part way, 69 and 70 stopped at the foot; tilted blocks the same)
local WALL_UP = math.cos(math.rad(67.5))
Sim.TAP_HOLD = 0.1 -- (how long the red line's "jump now" holds the key: a quick tap, 0.05 - 0.1 s)
-- (3.35, a wallhop's turn: a script segment with `hop` (the join's height) starts when the body is in the air, falling,
-- with the feet at most HOP_ABOVE over the join, at the latest HOP_LATE s after its time; the segments after it move
-- with it. world/auto/drive does the same with the real legs. A segment with `drop` (a height) starts the same way when the
-- feet fall to it, without moving the rest)
Sim.HOP_ABOVE = 0.4
Sim.HOP_LATE = 0.12
-- (a wallhop's landing: only the legs' rays touch the join (the torso is beside the lower part), so nothing stops the fall:
-- live the body kept its speed and jumped from there, 8 hops at 15 - 50 stud/s: sink under the join 0.72 - 2.45 = speed
-- x 0.048 - 0.051, the jump 0.053 - 0.062 s after the legs passed HOP_ABOVE over it. So from the turn the fall goes on at
-- that speed, no floor, no jump, for HOP_SINK s)
Sim.HOP_SINK = 0.055
-- (kept for the start state: off a slope's edge Roblox keeps the floor sensor's slope a while; the sensor rules now
-- produce it, trajectory.lua still reads this)
Sim.SLOPE_HOLD = 26 / 240
local LADDER_REACH = Sense.LADDER_REACH
-- (Jumping grabs nothing: live the 2 steps after a truss jump's step start in Jumping; at a lower frame rate longer)
local JUMP_GRAB_WAIT = 3 / 240
local HEAD_FRICTION = 0.73 -- (sideways speed lost per (1 + elasticity) x vertical speed, per unit of friction: live)
Sim.PUSH_OUT = 0.3 -- (3.39: studs a wallhop flick's overlap is pushed out at most: deeper it stays, 3.35's rule)
-- (3.40: any other turn is pushed out of what it overlaps the shortest way, at any depth up to PUSH_OUT_FULL: live a body
-- turned 0.1 - 0.8 into a 0.5 or 1 stud pole (its face, side or corner) ended 0.05 inside within 1 - 3 frames, along
-- the box's axis or the corner's diagonal, whichever was shorter; past the pole's middle it went out the far side)
Sim.PUSH_OUT_FULL = 1.2
Sim.WALL_FRICTION = 0.25 -- (3.40: walking into a long wall at 30 / 45 / 60 / 80 degrees slid 3.85 / ~8.5 / ~11.8 / ~14.4
-- stud/s live (0.38 fits those best); against poles 0.25 follows the replayed jump 3 runs best, both ways round, so 0.25)
Sim.WALL_FRICTION_AIR = 0 -- (3.40: in the air: the replayed jump 3 runs follow best without)
Sim.FLICK = math.rad(30) -- (3.40: a turn this big in one frame is a flick: 3.35's rule)
Sim.PUSH_DIRS = 16 -- (3.40: flat directions tried, besides the wall pressed on and the box's axes / diagonals)
Sim.PUSH_LADDER = { 0.05, 0.12, 0.2, 0.3, 0.45, 0.6, 0.8, 1, 1.2 }
Sim.CLEAR = nil -- (how far one wall check looks ahead, studs: 1 + AHEAD_LEAD when nil; 0 = a check every step, for tests)
-- (the closest a grab's speed carries the root to the truss face: in the air live 0.11 - 0.12 after grabs at 15 - 31
-- stud/s; grabbed from the ground the body meets the truss's bars, live 0.39 - 0.50 at WalkSpeed 32)
local CLIMB_MIN_OUT, CLIMB_MIN_OUT_FLOOR = 0.1, 0.45
-- (hitting that stop faster than this the body bounces back off the truss and climbs about CLIMB_BOUNCE_OUT from its
-- face: live 0.55 - 0.94 after WalkSpeed 50 on the ground (~41 stud/s at the stop) and a jump at 32 (~28); WalkSpeed 32
-- on the ground (~23) none)
local CLIMB_BOUNCE_SPEED, CLIMB_BOUNCE_OUT = 27, 0.75
-- (a truss with a ceiling, live 2026-12-06 on a 12-stud truss: the climb stops with the root CEIL_ROOT under the
-- ceiling, whatever the head's measured top (1.97 live); pressed against the ceiling with forward held the body moves
-- in toward 0.33 out, about 5 % of the gap a step; let go it settles 0.08 lower. A jump while the ceiling is within JUMP_CEIL of the root does nothing (Roblox's
-- ceiling sensor ends the jump at once, as Eternal Obbying's replica does: _Controllers jumpingComputeForce): Jumping
-- with no push, a fall, the truss grabbed again; the loop slides the body down until the ceiling is out of reach, then
-- the jump works: live after 0.35 - 0.45 s at 60 FPS, 0.51 - 0.56 s at 240)
local CEIL_ROOT, CEIL_PUSH_REST, CEIL_PUSH_RATE, CEIL_SINK = 2.03, 0.33, 0.05, 0.08
Sim.JUMP_CEIL = 2.85
local AHEAD_LEAD = 0.6 -- (a wall is seen at least this far ahead: a truss walked at is grabbed 1.05 out, before touching it)
local UP = Vector3.yAxis
-- (Roblox's AutoRotate, measured live for V2.38.17's speed hack: every step spin = TURN_A x spin + TURN_B x the angle
-- left (rad/s), the body turns spin / 240; the angle left is taken once a frame; in the air it counts up to TURN_AIR)
Sim.TURN_A, Sim.TURN_B, Sim.TURN_AIR = 0.58312, 10 / 3, 1
local TURNING = { Running = true, Landed = true, Jumping = true, Freefall = true }

local function yawOf(v) return math.atan2(-v.X, -v.Z) end
local function yawOf2(v) return math.atan2(v.X, v.Z) end -- (CamPlan's yaw: CamPlan.dir goes back)
local function wrapAngle(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- can a jump start from this state
function Sim.canJump(st)
	if st.climb then return true end -- (a jump off the truss)
	if st.state == "Landed" or st.state == "Jumping" then return false end
	if st.jumping or st.airJumped then return false end
	return st.onFloor == true or (st.offTime or math.huge) <= Sim.COYOTE
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- a wall check's hit that is a wall: a floor under the feet is the floor sensor's job
local function wallHit(h, minUp)
	if h and h.normal.Y < minUp then return h end
	return nil
end

-- the horizontal move d from pos: stops at a wall (a surface too steep to walk), the speed loses its part into it,
-- what is left slides along it once more; returns the new position and speed
-- clear = { dir, left, y }: a check that looked ahead and found nothing: the steps after it in that direction, at that
-- height, need no check until they have used up `left` (one check a stud instead of one a step)
local function moveFlat(world, pos, d, hv, rot, box, minUp, clear, t, top, mu)
	-- (the box reaches from the feet of the torso box up to the head's top less SKIN_TOP: the head collides too, live)
	local hi = math.max(box.Y / 2, (top or box.Y / 2) - SKIN_TOP)
	local wallBox = Vector3.new(math.max(0.1, box.X - WALL_SHRINK), box.Y / 2 + hi, math.max(0.1, box.Z - WALL_SHRINK))
	local mid = UP * ((hi - box.Y / 2) / 2)
	local met, metN = nil, nil
	for pass = 1, 2 do
		local len = d.Magnitude
		if len < 1e-9 then break end
		local dir = d / len
		if pass == 1 and not (world.near and world.near(pos, t)) and clear.dir and clear.left >= len and dir:Dot(clear.dir) > 0.9999 and math.abs(pos.Y - clear.y) < 1e-3 then
			clear.left = clear.left - len
			pos = pos + d
			break
		end
		local look = math.max(len, Sim.CLEAR or (1 + AHEAD_LEAD))
		local hit = wallHit(world.cast(rot + (pos + mid - dir * BACK), wallBox, dir * (look + BACK), t), minUp)
		local dist = hit and math.max(0, (hit.dist or look) - BACK) or look
		if pass == 1 then clear.ahead = hit end -- (what the look-ahead saw, kept while the clear look-ahead is used up)
		if not hit or dist > len then
			-- (the next check comes AHEAD_LEAD before the end of what this one saw: a wall, a truss, is seen at least that
			-- far ahead, in time for the ladder probe's reach)
			if pass == 1 then clear.dir, clear.left, clear.y = dir, dist - SKIN - len - (Sim.CLEAR and 0 or AHEAD_LEAD), pos.Y else clear.dir = nil end
			pos = pos + d
			break
		end
		clear.dir = nil
		met, metN = hit.part or met, hit.normal
		local tt = math.max(0, dist - SKIN) / len
		pos = pos + d * tt
		local n = flat(hit.normal)
		if n.Magnitude < 1e-6 then break end
		n = n.Unit
		local into = hv:Dot(n)
		if into < 0 then
			hv = hv - n * into
			-- (3.40: the wall's friction: the slide along it loses WALL_FRICTION x the speed pushed into it)
			local sp = hv.Magnitude
			if mu and mu > 0 and sp > 1e-9 then hv = hv * (math.max(0, sp + mu * into) / sp) end
		end
		local rest = d * (1 - tt)
		d = rest - n * math.min(0, rest:Dot(n))
	end
	return pos, hv, met, metN
end

-- the humanoid state a start is in (st.state when the caller knows it)
local function startState(st)
	if st.state then return st.state end
	if st.climb then return "Climbing" end
	if st.jumping then return "Jumping" end
	if st.onFloor then return ((st.landedLeft or 0) > 0) and "Landed" or "Running" end
	-- (just off a ledge: still Running until 0.125 s off the floor, unless it got there by a jump)
	if not st.airJumped and (st.offTime or math.huge) <= States.OFF_FLOOR_GRACE then return "Running" end
	return "Freefall"
end

function Sim.run(st, input, world, opts)
	local h = Sim.STEP
	local g = math.min(st.gravity or 196.2, 1000)
	local jv = (st.jumpSpeed or 50) * Sim.JUMP_SCALE
	local cjv = (st.jumpSpeed or 50) * Sim.CLIMB_JUMP_SCALE
	local frames = st.frameSteps or { math.max(1, math.floor((st.stepsPerFrame or 1) + 0.5)) }
	local spf = 0
	for _, k in ipairs(frames) do spf = spf + k end
	spf = math.max(1, spf / #frames)
	local grabAfterJump = JUMP_GRAB_WAIT + 2 * (math.max(1, math.floor(spf + 0.5)) - 1) * h
	local ground, box = st.ground or 3, st.box or Vector3.new(2, 2, 1)
	local legs = ground - box.Y / 2 -- (the floor sensor's leg length: R6 2 + Hip Height)
	local top = st.top or (box.Y / 2 + 1)
	local CEIL_HEAD = math.max(0, CEIL_ROOT - top) -- (the gap left over the head's top)
	local rot = st.cf and (st.cf - st.cf.Position) or CFrame.new()
	-- (the body turns to face where it walks, Roblox's AutoRotate, a step at a time (see Sim.TURN_A); shift lock and
	-- first person (autoRotate false) keep the camera's facing. With no facing given it faces the walk at once)
	local turning = st.autoRotate ~= false and st.cf ~= nil
	local spin, turnE = turning and (st.spin or 0) or 0, 0
	local script, segI = input.script, 1
	local segShift = 0 -- (3.35: how much later than planned the last wallhop turn came)
	-- (3.44: the camera's turn (CamPlan.turn): it looks along the script's first way at the start, still; st.camSeed: the
	-- seed of its stroke lengths, the follower's (CamPlan.seedOf the takeoff))
	local camSp = CamPlan.newTurn(0, st.camSeed)
	local camFresh = true
	local firstMove = input.move
	if script and script[1] then firstMove = script[1].face or script[1].move end
	if st.autoRotate ~= false and not st.cf and firstMove and flat(firstMove).Magnitude > 1e-6 then
		rot = CFrame.lookAt(Vector3.zero, flat(firstMove).Unit)
	end
	local turnBox = Vector3.new(math.max(0.1, box.X - WALL_SHRINK), box.Y, math.max(0.1, box.Z - WALL_SHRINK))
	local pressN = nil -- (the wall the body pressed on during the last frame's steps: its face's normal, flat)
	local turnHit = false -- (the last turn check overlapped something)
	local hopV, hopEnd = nil, nil -- (3.35: a wallhop's sink: the fall speed at the turn and when the jump may go)
	local insideN = nil -- (3.35: the wall a shift-lock turn widened the body into: its face's normal; the body may not go deeper)
	local pushTo = nil -- (3.40: where a turn's push-out puts the body, in the frame's first physics step: the frame's floor
	-- sensor still sees the turned pose inside, Roblox's order (turn, humanoid, physics), so a wallhop's legs find the join)
	-- (how far the body box reaches along a flat direction n with the rotation r: the whole box, as the contact pushes it,
	-- live: turning on a truss the root stayed sin x 1 + cos x 0.5 from the face)
	local function reach(r, n)
		return math.abs(r.RightVector:Dot(n)) * box.X / 2 + math.abs(r.LookVector:Dot(n)) * box.Z / 2
	end
	-- (3.39) the shortest flat way out of what the body overlaps, at most maxD: along the wall pressed on, the box's
	-- sides, its corners' directions and (3.40) PUSH_DIRS ways round; nil when none gets out that soon. The distances
	-- climb PUSH_LADDER: every way is tried at a rung before the next, the first clear one is bisected down
	local function pushOut(p, maxD)
		local dirs = {}
		if pressN then dirs[#dirs + 1] = pressN end
		local r, l = flat(rot.RightVector), flat(rot.LookVector)
		if r.Magnitude > 1e-6 and l.Magnitude > 1e-6 then
			r, l = r.Unit, l.Unit
			for _, d in ipairs({ r, -r, l, -l, (r + l).Unit, (r - l).Unit, (-r + l).Unit, (-r - l).Unit }) do dirs[#dirs + 1] = d end
			if maxD > Sim.PUSH_OUT then
				for k = 0, Sim.PUSH_DIRS - 1 do
					local a = (k + 0.5) * 2 * math.pi / Sim.PUSH_DIRS
					dirs[#dirs + 1] = r * math.cos(a) + l * math.sin(a)
				end
			end
		end
		local lo = 0
		for _, rung in ipairs(Sim.PUSH_LADDER) do
			local m = math.min(rung, maxD)
			local best, bestD = nil, math.huge
			for _, d in ipairs(dirs) do
				if not world.overlap(rot + (p + d * m), turnBox) then
					local a, b = lo, m
					for _ = 1, 6 do
						local mid = (a + b) / 2
						if world.overlap(rot + (p + d * mid), turnBox) then a = mid else b = mid end
					end
					if b < bestD then best, bestD = d, b end
				end
			end
			if best then return p + best * (bestD + 1e-3) end
			lo = m
			if m >= maxD then break end
		end
		return nil
	end
	local function lookFlat()
		local l = flat(rot.LookVector)
		return l.Magnitude > 1e-6 and l.Unit or Vector3.new(0, 0, -1)
	end
	local minUp = math.cos(math.rad(st.maxSlope or 89))
	local move = input.move and flat(input.move) or Vector3.zero
	local target = (move.Magnitude > 1e-6 and move.Unit or Vector3.zero) * ((st.walkSpeed or 16) * math.min(1, move.Magnitude))
	local pos, vel = st.pos, st.vel or Vector3.zero
	local effect = world.effect or function() return nil end
	local clear = {}
	local hs = States.new(startState(st), st.timer or ((startState(st) == "Landed") and st.landedLeft or nil), st.timeOffFloor or st.offTime or 0)
	local airJumped = st.jumping == true or st.airJumped == true
	-- (last frame's floor: the sensor's ray length and tilt depend on it)
	local f = { found = st.onFloor == true and hs.state ~= "Freefall", y = pos.Y - ground, normal = (st.onFloor and st.floorNormal) or UP }
	local launchLeft, launchV, launchAll = 0, Vector3.zero, false
	local launchWait, launchNext = 0, nil
	local face0 = st.climb and st.climb.face and flat(st.climb.face)
	local climb = st.climb and { n = flat(st.climb.n).Unit, top = st.climb.top, p = st.climb.p,
		face = (face0 and face0.Magnitude > 1e-6) and face0.Unit or nil } or nil
	if climb then rot = CFrame.lookAt(Vector3.zero, -(climb.face or climb.n)) end
	local climbContact = 0
	local trussFace, grabWait = nil, 0
	local lqPos, lqL = nil, nil
	local ws = st.walkSpeed or 16
	-- the room above the head for a rise of `rise`: a ray from the root, else the body's footprint (live)
	local function ceiling(rise, t)
		local hit = world.ray(pos, UP * (top + rise), t)
		if hit then return math.max(0, hit.pos.Y - top - pos.Y), hit end
		local c = world.cast(rot + (pos + UP * (top - 0.05 - BACK)), Vector3.new(math.max(0.1, box.X - WALL_SHRINK), 0.1, math.max(0.1, box.Z - WALL_SHRINK)), UP * (rise + BACK), t)
		if c then return math.max(0, (c.dist or 0) - BACK), c end
		return nil
	end
	-- is a ceiling within Sim.JUMP_CEIL over the root: rays straight up from the root's centre and the torso's corners
	-- (Eternal Obbying's replica: _Floor findCeiling); they start inside the body, under any ceiling the head touches
	local function headBlocked(t)
		local hx, hz = box.X * 0.4, box.Z * 0.4
		for _, o in ipairs({ Vector3.zero, Vector3.new(hx, 0, hz), Vector3.new(-hx, 0, hz), Vector3.new(hx, 0, -hz), Vector3.new(-hx, 0, -hz) }) do
			local from = pos + rot:VectorToWorldSpace(o)
			if world.ray(from, UP * Sim.JUMP_CEIL, t) then return true end
		end
		return false
	end
	-- the humanoid's controller and the jump in progress
	local ctrl = Control.frame(hs.state, f, { move = move }, st, world.effect)
	local jumpDir, curJv, pushDone = UP, jv, hs.state == "Jumping" and vel.Y >= jv - 1e-3
	local ladderCountdown = st.ladderCountdown or 0
	local holdVel = nil -- (the last floor frame's target, for Running off a slope's edge; none at the start: the speed kept)
	local lastFloorN = (st.floorNormal and (st.onFloor or (st.offTime or 1) <= States.OFF_FLOOR_GRACE)) and st.floorNormal or UP
	-- (a start already landing: on the floor but still going down)
	local denseLeft = (st.onFloor and vel.Y < -1e-3) and 0.2 or 0
	local function bounce(e)
		if e.relative then vel = e.relative else vel = Vector3.new(vel.X, e.power, vel.Z) end
		hs.state, hs.timer, pushDone, airJumped = "Freefall", 0, true, true -- (a jump in progress ends)
		f.found = false
	end
	local steps = math.max(0, math.floor((opts.time or 1) / h + 0.5))
	local every = math.max(1, math.floor((opts.every or 1 / 30) / h + 0.5))
	-- (points.t: each point's game time from the start, so a line kept for a while can be cut to the same length)
	local points, info = { pos, t = { 0 } }, { jumped = hs.state == "Jumping", cut = false }
	local i, fi = 0, 0
	while i < steps do
		fi = fi + 1
		local n = frames[(fi - 1) % #frames + 1]
		if fi > 4 * steps + 16 then break end -- (a pattern of empty frames only)
		if n > 0 then
			if opts.deadline and os.clock() > opts.deadline then info.cut = true break end
			if opts.below and pos.Y < opts.below and vel.Y < 0 and not climb then info.cut = true break end
			-- (run as a job over several frames: give the frame back when its slice is used up, carry on next frame)
			if opts.slice and os.clock() > opts.slice.sliceEnd then coroutine.yield() end
			local t0 = i * h
			local wants = input.jump or (input.tap and t0 < Sim.TAP_HOLD - 1e-9)
			local seg = nil
			if script then
				-- (the frame's segment of the script: its keys, its facing)
				while script[segI + 1] do
					local nx = script[segI + 1]
					local due = nx.t + segShift
					local at = (nx.hop and nx.hop + Sim.HOP_ABOVE) or nx.drop -- (3.35: `drop`: a segment that starts the same way at that height)
					if at then
						local air = hs.state == "Freefall" or hs.state == "Jumping"
						if not (air and vel.Y < 0 and pos.Y - ground <= at) and t0 < due + Sim.HOP_LATE - 1e-9 then break end
						if nx.hop then
							segShift = t0 - nx.t
							if air and vel.Y < 0 then hopV, hopEnd = vel.Y, t0 + Sim.HOP_SINK end
						end
					elseif nx.pass then
						-- (3.43: a corner: the segment starts once the body has passed the point (flat, along nx.along), or
						-- PASS_LATE s after its time; the segments after it move with it. Going round a blocker by the clock
						-- turned for the next corner too early when the body was late, into the blocker's side)
						if not Sim.passed(pos, nx) and t0 < due + Sim.PASS_LATE - 1e-9 then break end
						segShift = t0 - nx.t
					elseif due > t0 + 1e-9 then
						break
					end
					segI = segI + 1
				end
				seg = script[segI]
				local m = seg.move
				if seg.toward then
					local d = flat(seg.toward - pos)
					m = d.Magnitude > 1e-3 and d.Unit or nil
				end
				m = m and flat(m)
				if m and m.Magnitude > 1e-6 then
					m = m.Unit
					local fc = seg.face and flat(seg.face)
					-- (3.38, side on: the body faces the camera on its plan (shift lock), the keys around it: A or D)
					if seg.side and seg.cam then fc = CamPlan.dir(CamPlan.yaw(seg.cam, t0)) end
					if seg.cam and not (fc and fc.Magnitude > 1e-6) then
						-- (3.37, a thread: the camera follows its plan; the keys nearest the way to go around it)
						local cd = CamPlan.dir(CamPlan.yaw(seg.cam, t0))
						local w, a, s, d = Sim.camKeys(m, cd)
						m = Sim.keyDir(w, a, s, d, cd)
					elseif fc and fc.Magnitude > 1e-6 then
						-- (shift lock: the key directions around the facing)
						local w, a, s, d = Sim.keysFor(m, fc)
						m = Sim.keyDir(w, a, s, d, fc)
					else
						-- (3.43: no shift lock: the camera turns toward the way with CamPlan.turn, as the pilot turns it, and
						-- the keys are the nearest of the 8 around it. The keys are picked from where the camera was at the
						-- frame's start, the walk goes along them around where it turned to: the follower decides before the
						-- pilot turns, Roblox moves with both)
						local before = camSp.yaw
						if camFresh then before, camSp.yaw, camFresh = yawOf2(m), yawOf2(m), false end
						-- (3.44: a segment with `look`: the camera turns there (the next move's way, before landing) while the
						-- keys still go the segment's way around it, any of the 8)
						local lk = seg.look and CamPlan.yawOf(seg.look)
						local w, a, s, d
						-- (lk: the camera turns there, the keys still go the way)
						-- (3.44: any of the 8 in a script, S too: the camera's strokes take ~0.5 s a quarter turn, and a move's way
						-- behind it (a wrap's first corner) waited with no keys while the body lost its speed)
						w, a, s, d = Sim.camKeys(m, CamPlan.dir(before))
						m = Sim.keyDir(w, a, s, d, CamPlan.dir(CamPlan.turn(camSp, lk or yawOf2(m), n * h)))
					end
				else
					m = nil
					-- (no keys: the follower looks where it looks; a turn under way slows to a stop there, as the pilot's)
					if not camFresh and not seg.face and not seg.cam then
						CamPlan.turn(camSp, (seg.look and CamPlan.yawOf(seg.look)) or camSp.yaw, n * h)
					end
				end
				-- (the camera after a shift-lock or planned segment is where that left it, still)
				local fixed = (seg.cam and CamPlan.yaw(seg.cam, t0)) or (seg.face and CamPlan.yawOf(seg.face))
				if fixed then camSp.yaw, camSp.turning, camSp.hold, camFresh = fixed, false, 0, false end
				move = m or Vector3.zero
				target = (move.Magnitude > 1e-6 and move.Unit or Vector3.zero) * (ws * math.min(1, move.Magnitude))
				wants = seg.jump or (seg.tap and t0 - seg.t < Sim.TAP_HOLD - 1e-9) or false
				if opts.trace then opts.trace(t0, pos, move, camSp.yaw, segI) end -- (3.43: tests: the frame's inputs)
				local segFace = (seg.side and seg.cam) and CamPlan.dir(CamPlan.yaw(seg.cam, t0)) or seg.face
				if segFace and flat(segFace).Magnitude > 1e-6 then
					if not climb then
						local before = rot
						rot = CFrame.lookAt(Vector3.zero, flat(segFace).Unit)
						-- (3.35: a turn that widens the box into a wall leaves it there (a wallhop's legs land on the join
						-- that way, live from turns 1.2 studs over it) but the walk may not take it deeper: the wall check
						-- skips a part it starts in, so a walk leaning into the wall went through it. The wall: the one
						-- pressed on, else the one faced before the turn)
						if world.overlap and before.LookVector:Dot(rot.LookVector) < 0.9999 and world.overlap(rot + pos, turnBox) then
							-- (3.39: a turn that leaves the body a little inside something: the contact pushes it straight out,
							-- live within a frame or two, the turning body at most ~0.08 in. 3.40: at any depth, but a wallhop's
							-- flick deeper than PUSH_OUT stays, 3.35's rule: its legs land on the join while it is in)
							local out = pushOut(pos, Sim.PUSH_OUT)
							if out then
								pos, insideN = out, nil
							else
								insideN = pressN or flat(-before.LookVector).Unit
								-- (3.40: a flick (a wallhop's turn) keeps 3.35's rule, fitted to live wallhops; a smaller turn, like a
								-- camera sweep round a pole, is pushed out at any depth)
								if not (seg.hop or seg.drop) and before.LookVector:Dot(rot.LookVector) > math.cos(Sim.FLICK) then
									pushTo = pushOut(pos, Sim.PUSH_OUT_FULL)
								end
							end
						else
							insideN = nil
						end
					end
					turning, spin = false, 0
				else
					turning = st.autoRotate ~= false
				end
			end
			-- ---------------------------------------------------------------- the frame: sensors, states, targets
			if launchLeft <= 1e-9 then
				f = Sense.floor(world, pos, rot, box, f.found and f.normal.Y or 1, f.found, vel.Y, t0, WALL_UP, legs, ground)
				if f.found then lastFloorN = f.normal end
			end
			if insideN and not world.overlap(rot + pos, turnBox) then insideN = nil end
			local due
			due, ladderCountdown = Sense.ladderDue(hs.state, ladderCountdown)
			-- (the ladder sensor first: a truss out of the probe's reach is no ladder, so no jump off it, it lets go;
			-- live: a grab whose step carried the root to 1.13 out was let go the next step)
			if climb and climb.p and (pos - climb.p):Dot(climb.n) > LADDER_REACH + 1e-6 then climb = nil end
			local floorVy = (f.found and f.vel) and f.vel.Y or 0
			if hopEnd and t0 >= hopEnd - 1e-9 then hopV, hopEnd = nil, nil end
			local ev = { floor = f.found, ladder = climb ~= nil, jump = wants and not hopEnd and (climb and cjv or jv) > 0,
				jumpFinished = pushDone, movingUp = vel.Y - floorVy > 1e-6, steep = f.found and f.normal.Y < minUp }
			local was = hs.state
			local event = launchLeft > 1e-9 and nil or States.frame(hs, n * h, ev)
			if event == "TouchedFloor" then denseLeft = 0.2 end -- (the landing's sink and settle: a point every step)

			if event == "Jumped" then
				info.jumped, airJumped, pushDone = true, true, false
				if climb then
					-- (a jump off a truss: along (out + up) / sqrt 2 at the measured truss jump speed, the speed across kept)
					local d = ((climb.face or climb.n) + UP).Unit
					if headBlocked(t0) then
						-- (a ceiling over the head: the jump does nothing, the body falls until the truss is grabbed again:
						-- live 2 frames in the air at 60 FPS, about 5 steps at 240)
						local fr = climb.p and { pos = climb.p } or Sense.ladder(world, pos, climb.n, LADDER_REACH + 1, t0)
						trussFace = fr and { n = climb.n, top = climb.top, p = fr.pos } or nil
						pushDone, vel, climb = true, Vector3.zero, nil
						grabWait = math.max(2 * n * h, 5 * h) - 1e-9
					else
						local fr = climb.p and { pos = climb.p } or Sense.ladder(world, pos, climb.n, LADDER_REACH + 1, t0)
						trussFace = fr and { n = climb.n, top = climb.top, p = fr.pos } or nil
						grabWait = grabAfterJump + h -- (counted from the jump's own step, which grabs nothing)
						jumpDir, curJv, climb = d, cjv, nil
					end
				else
					jumpDir, curJv = UP, jv
					grabWait = grabAfterJump + h
				end
			elseif was == "Climbing" and hs.state ~= "Climbing" and climb then
				hs.state = "Climbing" -- (the climb itself decides when it ends: the top, the floor, out of reach)
			end
			if hs.state ~= "Jumping" then pushDone = false end
			if hs.state == "Freefall" and was ~= "Freefall" and event then f.found = false end
			ctrl = Control.frame(hs.state, f, { move = move }, st, world.effect)
			-- (Running off a slope's edge: no floor, and the body's velocity is steered back to the last floor frame's
			-- target along the slope, no gravity, until the state table makes it Freefall (0.125 s off the floor); off a
			-- flat ledge it falls at once. Live off a 30 degree wedge's top: the dip at the edge (5.3 up) came back to
			-- 13.86 out / 8.00 up and held for 26 steps at 240 FPS, then the usual fall)
			ctrl.hold = hs.state == "Running" and not f.found and lastFloorN.Y < 0.9999
			if f.found then holdVel = ctrl.desiredVel3 + ctrl.floorVel end
			ctrl.holdVel = holdVel
			-- (AutoRotate: the angle left to the walk, once a frame. Pressed on a wall it still turns and the contact pushes
			-- it out by as much as the turn widens it: live, the back on a truss, it turned, ended 0.87 from the face and
			-- climbed; with no wall known to push from it doesn't turn into what it overlaps)
			if turning and not climb and TURNING[hs.state] then
				turnE = 0
				if move.Magnitude > 1e-6 then
					turnE = wrapAngle(yawOf(move) - yawOf(lookFlat()))
					if hs.state == "Jumping" or hs.state == "Freefall" then turnE = math.clamp(turnE, -Sim.TURN_AIR, Sim.TURN_AIR) end
				end
				-- (the overlap query only when a wall is near or was in the way, else every 4th frame: it is the turn's cost)
				if world.overlap and (pressN or turnHit or clear.ahead or fi % 4 == 0) then
					local w, d = spin, 0
					for _ = 1, n do w = Sim.TURN_A * w + Sim.TURN_B * turnE; d = d + w * h end
					local turned = CFrame.Angles(0, d, 0) * rot
					turnHit = math.abs(d) > 1e-4 and world.overlap(turned + pos, turnBox)
					if turnHit then
						if pressN then
							pos = pos + pressN * math.max(0, reach(turned, pressN) - reach(rot, pressN))
						else
							spin, turnE = 0, 0
						end
					end
				end
			else
				spin, turnE = 0, 0
			end
			pressN = nil
			-- ---------------------------------------------------------------- the frame's physics steps
			for si = 1, n do
				if i >= steps then break end
				if pushTo then pos, pushTo, insideN = Vector3.new(pushTo.X, pos.Y, pushTo.Z), nil, nil end
				-- (Roblox's ladder sensor runs once a frame when due (every frame in the air, every 2nd on the ground): a
				-- truss is grabbed on such a frame's first step; live at 60 FPS a ground grab came up to 8 steps later)
				local ladderNow = due and si == 1
				i = i + 1
				local t = (i - 1) * h
				local pressed = input.jump or (input.tap and i == 1) -- (a jump launcher fires on the press)
				if seg then pressed = seg.jump or (seg.tap and math.abs(t - seg.t) < h / 2 + 1e-9) or false end
				if grabWait > 0 then grabWait = grabWait - h end
				if denseLeft > 0 then denseLeft = denseLeft - h end
				local landing = false
				if climb then
					-- climbing a truss: up / down along its face as the move points at it, at the top it steps over, at
					-- the floor it lets go (live: any move climbs up unless it points more than 0.2 away: then down)
					local dir = 0
					if move.Magnitude > 1e-6 then dir = (move.Unit:Dot(-climb.n) < -CLIMB_AWAY) and -1 or 1 end
					local vy = Sim.CLIMB_K * ws * dir
					local ny = pos.Y + vy * h
					local pressedNow = false
					if vy > 0 then
						local room = ceiling(vy * h + CEIL_HEAD, t)
						if room then ny, vy, pressedNow = math.min(ny, pos.Y + math.max(0, room - CEIL_HEAD)), 0, true end
					elseif dir == 0 then
						-- (let go with the head on a ceiling: it settles CEIL_SINK lower)
						local room = ceiling(CEIL_HEAD + CEIL_SINK, t)
						if room and room < CEIL_HEAD + CEIL_SINK - 1e-4 then ny = ny - math.min(0.01, CEIL_HEAD + CEIL_SINK - room) end
					end
					if vy < 0 then
						local hit = world.ray(pos + UP, -UP * (ground + 1 - vy * h + 0.05), t)
						if hit and hit.pos.Y + ground >= ny then
							ny, climb, vy = hit.pos.Y + ground, nil, 0
							hs.state, hs.timer, airJumped = "Running", 0, false
							f = { found = true, y = hit.pos.Y, normal = hit.normal, part = hit.part }
						end
					end
					-- (the speed it came in with goes on, slowed at 143 stud/s^2 in the air, never past the face: live a grab
					-- flying in at 16 went 0.54 further in and stopped 0.18 out)
					local hvC = climb and flat(vel) or Vector3.zero -- (let go at the floor: stands)
					local mC = hvC.Magnitude
					-- (on a floor at the floor's rate: live a grab walking at 16 went 0.17 further in, 16^2 / (2 x 741.6))
					if mC > 1e-9 then hvC = hvC * (math.max(0, mC - (f.found and Force.CAP_FLOOR or Force.CAP_AIR) * h) / mC) end
					local np = pos + hvC * h
					if climb and not climb.p then
						local fr0 = Sense.ladder(world, pos, climb.n, LADDER_REACH + 1, t)
						climb.p = fr0 and fr0.pos or nil
					end
					if climb and climb.p and pressedNow then
						-- (pressed against the ceiling: in toward CEIL_PUSH_REST)
						local o = (np - climb.p):Dot(climb.n)
						if o > CEIL_PUSH_REST then np = np - climb.n * ((o - CEIL_PUSH_REST) * CEIL_PUSH_RATE) end
					end
					if climb and climb.p then
						local outC = (np - climb.p):Dot(climb.n)
						-- (no further in than the stop, or than it already is when it grabbed closer)
						local limit = math.min(climb.fromFloor and not pressedNow and CLIMB_MIN_OUT_FLOOR or CLIMB_MIN_OUT, math.max(0, (pos - climb.p):Dot(climb.n)))
						if outC < limit then
							local inSpeed = -hvC:Dot(climb.n)
							np, hvC = np + climb.n * (limit - outC), hvC - climb.n * math.min(0, hvC:Dot(climb.n))
							if inSpeed > CLIMB_BOUNCE_SPEED and limit < CLIMB_BOUNCE_OUT then
								-- (back out, slowed at the rate it came in with, to about CLIMB_BOUNCE_OUT)
								local cap = f.found and Force.CAP_FLOOR or Force.CAP_AIR
								hvC = hvC + climb.n * math.sqrt(2 * cap * (CLIMB_BOUNCE_OUT - limit))
							end
						end
					end
					vel = Vector3.new(hvC.X, vy, hvC.Z)
					pos = Vector3.new(np.X, ny, np.Z)
					if climb and pos.Y >= climb.top + (climb.plain and Sim.PLAIN_OVER or Sim.CLIMB_OVER) then
						vel, climb = -climb.n * ws, nil
						hs.state, hs.timer = "Freefall", 0
					end
				else
					local L = nil
					if pressed and launchLeft <= 0 and not launchNext and world.launcher then
						if not lqPos or (pos - lqPos).Magnitude >= 0.25 then
							lqPos, lqL = pos, world.launcher(pos + UP * ((top - ground) / 2), Vector3.new(box.X, ground + top, box.Z), rot)
						end
						L = lqL
					end
					if L then launchNext, launchWait, info.jumped = L, Sim.LAUNCH_DELAY, true end
					if launchNext then
						launchWait = launchWait - h
						if launchWait <= 1e-9 then
							launchLeft, launchV = Sim.LAUNCH_TIME, launchNext.up * launchNext.force
							launchAll = not (math.abs(launchNext.up.X) < 0.1 and math.abs(launchNext.up.Z) < 0.1)
							hs.state, hs.timer, airJumped, launchNext, pushDone = "Freefall", 0, true, nil, true
							f.found = false
						end
					end
					if spin ~= 0 or turnE ~= 0 then
						spin = Sim.TURN_A * spin + Sim.TURN_B * turnE
						rot = CFrame.Angles(0, spin * h, 0) * rot
					end
					local vStart, posStart = vel, pos
					if launchLeft > 1e-9 then
						launchLeft = launchLeft - h
						local hvL = launchAll and flat(launchV) or flat(Force.step("Freefall", ctrl, vel, pos, h, g, jv, UP))
						vel = Vector3.new(hvL.X, launchV.Y, hvL.Z)
					else
						local fin
						vel, fin = Force.step(hs.state, ctrl, vel, pos, h, g, pushDone and -math.huge or curJv, jumpDir)
						if hs.state == "Jumping" and fin then pushDone = true end
						if hopEnd and t < hopEnd then vel = Vector3.new(vel.X, hopV, vel.Z) end
					end
					local hv = flat(vel)
					if insideN then
						-- (3.35: inside a wall after a turn: no deeper, the walk slides along it)
						local into = hv:Dot(insideN)
						if into < 0 then hv = hv - insideN * into; vel = Vector3.new(hv.X, vel.Y, hv.Z) end
						pressN = insideN
					end
					local wallPart, wallN
					pos, hv, wallPart, wallN = moveFlat(world, pos, hv * h, hv, rot, box, math.max(minUp, WALL_UP), clear, t, top, f.found and Sim.WALL_FRICTION or Sim.WALL_FRICTION_AIR)
					if wallN and flat(wallN).Magnitude > 1e-6 then pressN = flat(wallN).Unit end
					if wallPart and not info.wall then info.wall, info.wallPart = true, wallPart end
					vel = Vector3.new(hv.X, vel.Y, hv.Z)
					local wallE = wallPart and effect(wallPart)
					if wallE and wallE.kind == "bounce" then bounce(wallE) end
					-- walking into a truss face starts a climb (the ladder probe must see it too: touching it with the head
					-- from below isn't a grab, live)
					local trussN = wallE and wallE.kind == "truss" and wallN and flat(wallN)
					if not trussN and wallN and target.Magnitude > 1e-6 then
						-- (a plain part with a truss under it: a block on a truss's top, live; look for the face below)
						local into = -flat(wallN)
						if into.Magnitude > 1e-6 then
							into = into.Unit
							for _, dy in ipairs({ 0, -1.5 }) do
								local r = world.ray(pos + UP * dy, into * (box.Z / 2 + 0.3), t)
								local e = r and r.part and effect(r.part)
								if e and e.kind == "truss" then wallE, trussN = e, flat(r.normal) break end
							end
						end
					end
					local function grab(nrm, e, p, k)
						climb, climbContact, launchLeft, launchNext = { n = nrm, top = e.top, p = p, fromFloor = f.found == true }, 0, 0, nil
						info.climbed = true
						if not info.climbAt then info.climbAt = p end -- (3.41: where the first grab was)
						hs.state, hs.timer, pushDone = "Climbing", 0, false
						rot, spin, turnE = CFrame.lookAt(Vector3.zero, -climb.n), 0, 0
						-- (the grab is one step of the controller toward the climbing speed, the speed along the truss stays:
						-- live 41.2 up -> 22.5, 31.3 out -> 30.7)
						vel = Vector3.new(vel.X, vStart.Y + (k - vStart.Y) * GAIN, vel.Z)
					end
					if trussN and trussN.Magnitude > 1e-6 and target:Dot(trussN.Unit) < -0.5 * target.Magnitude then
						climbContact = climbContact + h
						local fr, fe = nil, nil
						-- (Roblox's ladder sensor looks along the torso: a truss behind or beside the body isn't climbed)
						if ladderNow and climbContact >= Sim.CLIMB_DELAY - 1e-9 then fr, fe = Sense.ladder(world, pos, -lookFlat(), LADDER_REACH, t) end
						if fr then grab(trussN.Unit, fe, fr.pos - UP * (fr.pos.Y - pos.Y), Sim.CLIMB_K * ws) end
					else
						climbContact = 0
					end
					-- going at a truss, flying or walking: grabbed as soon as the probe along the body's facing sees its face
					-- within reach (live: 0.51 out still going into it in the air; walking at it facing it 0.90 out, before
					-- touching it); asked only while the look-ahead sees a truss
					local ahead = clear.ahead
					local ae = ladderNow and not climb and grabWait <= 1e-9 and ahead and ahead.part and target.Magnitude > 1e-6 and effect(ahead.part)
					if ae and ae.kind == "truss" and flat(ahead.normal).Magnitude > 1e-6 then
						local nn = flat(ahead.normal).Unit
						if target.Unit:Dot(-nn) >= -CLIMB_AWAY then
							local r, e = Sense.ladder(world, posStart, -lookFlat(), LADDER_REACH, t)
							-- (the face the ladder ray hit: the look-ahead's box can meet the truss's edge or side)
							local rn = r and r.normal and flat(r.normal)
							if rn and rn.Magnitude > 1e-6 then nn = rn.Unit end
							if r then grab(nn, e, r.pos - UP * (r.pos.Y - posStart.Y), Sim.CLIMB_K * ws) end
						end
					end
					-- (3.27: a ladder of plain parts, Roblox's ladder rule along the facing, Sense.ladderRule: asked only with
					-- something in front (a wall touched or seen ahead), walking the way the body faces, not while Jumping;
					-- its top is the highest rung the rays reach, stepped over like a truss's)
					if not climb and ladderNow and grabWait <= 1e-9 and hs.state ~= "Jumping" and target.Magnitude > 1e-6
						and (wallN or (ahead and ahead.part)) then
						local lk = lookFlat()
						if target.Unit:Dot(lk) > 0.5 then
							local L = Sense.ladderRule(world, posStart, lk, t)
							if L and L.truss and L.hit then
								-- (3.40: a truss the rays along the facing hit while the look-ahead met a plain part next to
								-- it: grabbed, live (the end of a squeeze round a pole: the truss half behind a wall))
								local nn = L.hit.normal and flat(L.hit.normal)
								nn = (nn and nn.Magnitude > 1e-6) and nn.Unit or -lk
								grab(nn, L.e, L.hit.pos - UP * (L.hit.pos.Y - posStart.Y), Sim.CLIMB_K * ws)
							elseif L and not L.truss and L.hit then
								local nn = L.hit.normal and flat(L.hit.normal)
								nn = (nn and nn.Magnitude > 1e-6) and nn.Unit or -lk
								local hp = L.hit.pos
								grab(nn, { top = Sense.ladderTop(world, posStart, lk, t) + Sense.RUNG_STEP / 2 }, Vector3.new(hp.X, posStart.Y, hp.Z), Sim.CLIMB_K * ws)
								climb.plain = true
							end
						end
					end
					-- the truss just jumped off is grabbed again when its face is back within reach (live 0.05 s after
					-- jumping off it; no key needed: then the climb speed of no key, 0)
					if not climb and hs.state ~= "Running" and hs.state ~= "Landed" and trussFace and grabWait <= 1e-9 and (target.Magnitude < 1e-6 or target.Unit:Dot(-trussFace.n) >= -CLIMB_AWAY) then
						local out = (posStart - trussFace.p):Dot(trussFace.n)
						if out <= LADDER_REACH and out > 0 then
							local c = lookFlat():Dot(-trussFace.n)
							local r, e = nil, nil
							if c > 1e-3 then r, e = Sense.ladder(world, posStart, -lookFlat(), (out + 0.1) / c, t) end
							if r then grab(trussFace.n, e, trussFace.p, target.Magnitude > 1e-6 and Sim.CLIMB_K * ws or 0) end
						end
					end
					if not climb then
						local vy = vel.Y
						hv = flat(vel)
						-- (against a face leaning back: the contact takes the speed into it, live in the air; also on the
						-- ground, where a landing's sink would otherwise take the body into it)
						if wallN and wallN.Y > 1e-3 then
							local v = hv + UP * vy
							local into = v:Dot(wallN)
							if into < 0 then v = v - wallN * into; hv, vy = flat(v), v.Y end
						end
						local dy = vy * h
						if dy > 0 then
							local room, hit = ceiling(dy, t)
							if room then
								info.ceiling = true
								if not info.ceilingPart then info.ceilingPart = hit and hit.part end
								local e = hit.part and effect(hit.part)
								if e and e.kind == "bounce" then
									bounce(e)
									hv, vy = flat(vel), vel.Y
									dy = math.min(room, vy * h)
								else
									-- (the head bounces off: elasticity averaged with the body's Plastic 0.5, friction takes
									-- sideways speed, live; a jump in progress ends there)
									local sf = world.surface and hit.part and world.surface(hit.part)
									local ew, fw = sf and sf.elasticityWeight or 1, sf and sf.frictionWeight or 1
									local el = (0.5 + (sf and sf.elasticity or 0.5) * ew) / (1 + ew)
									local mu = (0.3 + (sf and sf.friction or 0.3) * fw) / (1 + fw)
									local push = (1 + el) * vy
									local hsp = hv.Magnitude
									if hsp > 1e-9 then hv = hv * (math.max(0, hsp - HEAD_FRICTION * mu * push) / hsp) end
									dy, vy, pushDone = room, -el * vy, true
								end
							end
						end
						local newY = pos.Y + dy
						-- the floor under the body: the torso stops on it (the hip spring holds the root above it), a floor
						-- too steep to stand on is slid along, a bounce pad bounces, Landed points are drawn every step
						if vy <= 0 and not (hopEnd and t < hopEnd) then
							local hit = world.ray(pos + UP, -UP * (ground + 1 + math.max(0, -dy)), t)
							if hit and hit.pos.Y + ground >= newY - 1e-6 and hit.normal.Y >= WALL_UP then
								local e = hit.part and effect(hit.part)
								if e and e.kind == "bounce" then
									newY = math.max(newY, hit.pos.Y + ground)
									bounce(e)
									hv, vy = flat(vel), vel.Y
								elseif hit.normal.Y < minUp and not ctrl.slide then
									-- (too steep: slide along it; standing on it the controller's slide does it, see control.lua)
									newY = math.max(newY, hit.pos.Y + ground)
									local v = hv + UP * vy
									local into = v:Dot(hit.normal)
									if into < 0 then v = v - hit.normal * into end
									hv, vy = flat(v), v.Y
								elseif newY < hit.pos.Y + 1 then
									-- (the torso's bottom on the floor: only a very hard landing reaches it)
									newY, vy = hit.pos.Y + 1, math.max(0, vy)
								end
							end
						end
						vel = Vector3.new(hv.X, vy, hv.Z)
						pos = Vector3.new(pos.X, newY, pos.Z)
						landing = denseLeft > 0 and ctrl.desiredAlt < math.huge and pos.Y < ctrl.desiredAlt - 1e-6
					end
				end
				if i % every == 0 or landing then points[#points + 1] = pos; points.t[#points] = i * h end
			end
		end
	end
	if points[#points] ~= pos then points[#points + 1] = pos; points.t[#points] = i * h end -- (the final point, wherever the last mark fell)
	info.look = rot.LookVector
	return points, info
end

return Sim
