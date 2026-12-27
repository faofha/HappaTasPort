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
--    points.t[i] = point i's game time from the start, points.f[i] = the way the body faces there; info { jumped, cut, look (the body's facing at the end) }
--    start = { pos, vel, onFloor, offTime, jumping, airJumped, climb? ({ n = the truss face's outward normal, top =
--              its top's height, p?, face? }), ground (root height over the floor), box (collision box), cf (its
--              rotation), walkSpeed, jumpSpeed, maxSlope (degrees), gravity, top? (head room), floorNormal?,
--              state? (the humanoid's: Running / Jumping / Freefall / Landed / Climbing), timer? (its state timer),
--              timeOffFloor?, landedLeft?, ladderCountdown?, frameSteps? (physics steps per frame, repeated),
--              stepsPerFrame? (when no frameSteps), autoRotate? (false: shift lock / first person), spin? (its
--              turning speed, rad/s about +Y), fallTime?, fallY? (3.5: seconds since it began to fall, its height then), walkKept?, turnKept?, cameFrom? (3.5: the walk (a speed) and the angle left
--              to turn on the last frame with a floor, the state it was in before this one) }
--    input = { move (horizontal, length up to 1), jump (held the whole time), tap (one jump at the start, if it can:
--              the red line) }, or input = { script = { seg, ... } } (Auto Complete's moves, 3.23): seg = { t (seconds
--              from the start, ascending, the first 0), move? (as above; none: no keys), toward? (a point: the move is
--              the flat direction to it, worked out each frame), tap? (Space pressed at the segment's start), jump?
--              (Space held through the segment), face? (shift lock: the body faces this flat direction), stop? (3.5: the
--              keys toward `toward` let go so that it stops there), path?, side? (3.5: points and a key, 1 D, -1 A, 0 W: that key held,
--              the camera steering the body along the points (CamPlan.steer), the body facing the camera unless free?),
--              look? (3.44: the camera turns toward this flat direction, the keys still go the way), turn? (3.5: else it
--              looks this many radians beside the way: a quarter turn = D held), lock? (3.5: shift lock: the body faces the
--              camera, wherever its strokes have turned it) };
--              the segment is picked at each frame's start
--    info = { jumped, cut, look, wall? (a wall stopped the body), wallPart?, climbed? (a truss was grabbed), ceiling?
--             (the head hit something) }
--    world = { ray(origin, dir, t) -> { pos, normal, part, vel?, carry? }?, cast(cf, size, dir, t) -> { pos, normal,
--              dist, part, vel?, carry? }? (t = the step's game time from the start: moving parts are asked where they
--              will be then; vel = that surface's speed, carry = it carries a character standing on it),
--              near(pos, t)? (a moving part may be near pos), overlap(cf, size)?, surface(part)?,
--              effect(part) -> effect? ({ kind = "bounce", power, relative? } a kit bounce pad, { kind = "conveyor",
--              vel }, { kind = "truss", top }), launcher(pos, box, rot) -> { up, force }? (a kit jump launcher) }
--    opts  = { time, every, below? (3.41: cut once falling under this height, off any truss), belowAir? (3.5: the same
--              after a jump), dead? (3.5: cut when a ceiling swallowed the jump), landed? (3.5: called with each point:
--              true ends the run there, info.landed), headPad? (3.5: the head this much wider), trace? (3.43: called each
--              frame of a script with (t, pos at the frame's start, the walk, the camera's yaw, the segment)), deadline? (os.clock()
--              limit: the line is cut there), slice? ({ sliceEnd }: inside a
--              coroutine, it yields when os.clock() passes sliceEnd and goes on when resumed) }
-- ================================================================================================
local States = import("world/trajectory/states")
local Sense = import("world/trajectory/sense")
local Control = import("world/trajectory/control")
local Force = import("world/trajectory/force")
local Contact = import("world/trajectory/contact")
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
-- (3.5: climbing this close to the point a script heads for, or past it: the way before is kept. Turned back to it, the
-- keys flipped every frame and S climbed down again, live)
Sim.CLIMB_NEAR = 0.75
Sim.CLIMB_DELAY, Sim.CLIMB_K, Sim.CLIMB_OVER = 0, 0.7, 2.4
-- (3.27, a ladder of plain parts, live 2026-12-15 at 165 FPS: climbed at 11.2 stud/s (0.7 x 16, as a truss), the
-- climb ended with the root 2.0 over the top rung's top (Roblox's rule no longer sees a ladder), then it stood on the
-- tower behind. Sense.ladderTop is the last ray that hit, up to a ray's spacing under the rung's top: half of it added)
Sim.PLAIN_OVER = 2.0
-- (3.5: hanging on a truss turned away from it (cosA: the look against the face): studs out of its face, live 0.31 / 0.47 / 0.55
-- / 0.62 / 0.69 at 15 / 25 / 30 / 35 / 40 degrees; and how far off along the look it still holds on)
-- (beside: studs along the face from the body to the edge on the side of the shoulder that turns toward it. Near the edge that
-- shoulder is past it and pushes less: live 0.45 out at 40 degrees and 0.55 at 45 with it 0.5 away, 0.45 at 55 with it 0.3 away)
Sim.HANG_REACH = 1.05
Sim.HANG_BESIDE, Sim.HANG_LESS = 0.67, 1.3
function Sim.hangOut(cosA, beside)
	local a = math.deg(math.acos(math.clamp(cosA, -1, 1)))
	if a <= 15 then return 0 end
	return math.max(0, 0.31 + (a - 15) * 0.0155 - Sim.HANG_LESS * math.max(0, Sim.HANG_BESIDE - (beside or 1)))
end
-- the middle of a truss's side out of which n points, and studs from there to its edges
function Sim.sideOf(part, n)
	local cf, size = part.CFrame, part.Size
	return cf.Position, (math.abs(cf.RightVector:Dot(n)) > 0.7 and size.Z or size.X) / 2
end
-- `beside` for a body at pos hanging there, looking along `look`
function Sim.besideOf(pos, look, n, mid, wide)
	local u = Vector3.new(-n.Z, 0, n.X)
	local s = look:Dot(u)
	return wide + (s < 0 and -1 or 1) * (pos - mid):Dot(u)
end
Sim.SLIP, Sim.SLIP_UNDER, Sim.SLIP_IN = 0.1, 0.2, 0.75 -- (3.5: a plain ledge turned away from while hanging on it, see Sim.run)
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
Sim.TURN_RUB, Sim.TURN_RUB_MOST = 0.3, 0.05
Sim.LEAN_SLIP = 6 -- (3.5: a body in the air on a wall leaning back (Sense.floor's lean) too steep to lift it slips down this fast: live 5 - 8 side-on at 4 and 5 degrees)
-- (3.5: a lodge: in shift lock, the torso turned side-on between two faces closer than it is wide hangs there while any
-- key is held, live at 240 FPS with gaps from 1.2 to 1.95: turned within LODGE_TURN of square to them (68 degrees held,
-- 60 fell), faces LODGE_HALF to both sides of its middle (poles 0.5 wide let it slip round, 1 wide held), any friction
-- (none fell); its fall loses LODGE_STOP of its speed a step (-60 stopped over 1.9 studs, -100 over 2.8))
Sim.LODGE_TURN, Sim.LODGE_HALF, Sim.LODGE_FRICTION, Sim.LODGE_STOP = math.cos(math.rad(25)), 0.3, 0.05, 0.15
-- (two studs apart, as wide as it is: only leaning (turned from square) to the side the key takes it, LODGE_WIDE under its width
-- or more. Live: leaning the other way it falls straight through, however fast; its fall loses LODGE_GRIP + LODGE_LEAN x (lean / 22
-- degrees)^2 studs/s each second, -50 stopped over 3.5 studs at 6 degrees, 2.6 at 10, 1.6 at 14, 0.95 at 18, 0.6 at 22; 27 held, 30 slid)
Sim.LODGE_WIDE, Sim.LODGE_WIDE_TURN, Sim.LODGE_GRIP, Sim.LODGE_LEAN = 0.04, math.cos(math.rad(28)), 300, 1750
-- (at the faces' end it hangs too, its middle 0.1 inside. A turn past square lets it go: LODGE_END or more from the end it falls
-- straight down between them, nearer the corner behind it throws it out, live 0.25 studs the way the key takes it within 0.045 s)
Sim.LODGE_END, Sim.LODGE_PUSH, Sim.LODGE_THROW = 0.35, 3, 0.045
-- (3.5: turned away from bars of plain parts it lets go with the torso in them: it walks out of them, nothing pushes it. Recorded: 16
-- studs/s from the first step on, the floor lost after 4, its shoulder up to 0.16 in the wall beside the bars all the way along it)
Sim.OFF_BARS = 0.15 -- (seconds at most)
Sim.OFF_BARS_NEAR = Vector3.new(0.1, 0, 0.1) -- (as near as that it is still in it)
-- (they push it out of their face, OFF_BARS_PUSH of how deep it is in them a step, then OFF_BARS_SLOW studs a step once that is
-- under OFF_BARS_DEEP: live 0.64 out to 0.80 in 2 steps and 0.95 in 11 more, turned 50 degrees with no key or one held into
-- them; walking out it comes on top: recorded, 17.5 studs/s at a speed of 14.5)
Sim.OFF_BARS_WALL = 0.165 -- (3.5: studs deep a wall beside the bars lets the body slip past once it is out of them)
Sim.OFF_BARS_PUSH, Sim.OFF_BARS_SLOW, Sim.OFF_BARS_DEEP = 0.2, 0.0125, 0.28
Sim.WALL_FRICTION = 0.25 -- (3.40: walking into a long wall at 30 / 45 / 60 / 80 degrees slid 3.85 / ~8.5 / ~11.8 / ~14.4
-- stud/s live (0.38 fits those best); against poles 0.25 follows the replayed jump 3 runs best, both ways round, so 0.25)
-- (in the air: Force.wall, 3.5)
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
-- (3.5: the same standing or running, measured live: a ceiling 2.8 - 3.1 over the root = Jumping with no push, a fall, a
-- landing where it stood; 3.2 and up = the usual jump until the head hits it)
Sim.JUMP_CEIL_FLOOR = 3.15
-- (3.5: in the air in shift lock the body meets boxes as world/trajectory/contact does: RIGID_BOX = the torso that was measured;
-- one look for the boxes near serves until it has moved RIGID_FAR sideways or RIGID_TALL up or down)
Sim.RIGID, Sim.RIGID_BOX, Sim.RIGID_FAR, Sim.RIGID_TALL = true, Vector3.new(2, 2, 1), 0.8, 2
Sim.RIGID_OFF = 0.35 -- (a try with a body a little wider or thinner is still one)
Sim.PRESS_KEEP, Sim.STILL = 0.05, 0.05
-- (does this body meet walls that way: a torso as measured)
function Sim.rigid(body)
	return Sim.RIGID and ((body.box or Sim.RIGID_BOX) - Sim.RIGID_BOX).Magnitude < Sim.RIGID_OFF
end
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
-- hits (3.5, in the air): each wall met is put there, { n, into, part }: the caller does the bounce
local function moveFlat(world, pos, d, hv, rot, box, minUp, clear, t, top, mu, hits)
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
			if hits then hits[#hits + 1] = { n = n, into = -into, part = hit.part } end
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
	local turnRub = st.turnRub or Sim.TURN_RUB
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
	-- (3.5: when the last tap began: Space is held TAP_HOLD whatever leg starts meanwhile, as world/auto/drive holds it)
	local tapAt = script and script[1] and script[1].tap and script[1].t or nil
	-- (3.44: the camera's turn (CamPlan.turn): it looks along the script's first way at the start, still; st.camSeed: the
	-- seed of its stroke lengths, the follower's (CamPlan.seedOf the takeoff))
	local camSp = CamPlan.newTurn(0, st.camSeed)
	local steer, rest, restSeg = nil, {}, nil -- (3.5: CamPlan.steer's and CamPlan.holds' states)
	local camFresh = true
	local firstMove = input.move
	if script and script[1] then firstMove = script[1].face or script[1].move end
	if st.autoRotate ~= false and not st.cf and firstMove and flat(firstMove).Magnitude > 1e-6 then
		rot = CFrame.lookAt(Vector3.zero, flat(firstMove).Unit)
	end
	local turnBox = Vector3.new(math.max(0.1, box.X - WALL_SHRINK), box.Y, math.max(0.1, box.Z - WALL_SHRINK))
	local pressN = nil -- (the wall the body pressed on during the last frame's steps: its face's normal, flat)
	local turnHit = false -- (the last turn check overlapped something)
	local checkedLook = nil -- (3.5: the facing the last overlap check of a script's turns saw)
	local stuck = st.lodged == true -- (3.5: it hangs already, whatever holds it: while a key is held and it is in something)
	local wedge, hanging = (stuck or st.autoRotate == false) and not st.climb, false -- (3.5: it may be stuck between faces: look; it is lodged)
	local hopV, hopEnd = nil, nil -- (3.35: a wallhop's sink: the fall speed at the turn and when the jump may go)
	local offBars, offN, offP = 0, nil, nil -- (3.5: seconds after it let go of bars; out of their face; a point of it)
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
	-- the friction and the elasticity of a part and the body (Plastic: 0.3, 0.5), averaged by their weights
	local function contact(part)
		local sf = world.surface and part and world.surface(part)
		local fw, ew = sf and sf.frictionWeight or 1, sf and sf.elasticityWeight or 1
		return (0.3 + (sf and sf.friction or 0.3) * fw) / (1 + fw), (0.5 + (sf and sf.elasticity or 0.5) * ew) / (1 + ew)
	end
	-- (3.5: between two faces turned to each other, closer than the torso is from corner to corner: what one side holds the
	-- other pushes out, so a turn there doesn't push it out sideways past them)
	local function between(p, n, t)
		local a = world.ray(p, n * box.X, t)
		local b = a and world.ray(p, n * -box.X, t)
		return b ~= nil and b ~= false and a.normal:Dot(b.normal) < -0.95 and math.abs((a.pos - b.pos):Dot(a.normal)) < math.sqrt(box.X * box.X + box.Z * box.Z)
	end
	-- (the same for one that hung there, looking along `look`: not at their end)
	local function deep(p, look, t)
		local r = look.RightVector * box.X
		local a = world.ray(p, r, t) or world.ray(p, -r, t)
		if not a or math.abs(a.normal.Y) > 0.1 then return false end
		local l = Vector3.new(-a.normal.Z, 0, a.normal.X) * Sim.LODGE_END
		return between(p + l, a.normal, t) and between(p - l, a.normal, t)
	end
	-- (3.5: a lodge, see Sim.LODGE_TURN: the ways across its width meet faces turned to each other on both sides)
	-- (true, and how fast it brakes when they are as far apart as it is wide)
	local function lodged(p, t, way, vy)
		local r, l = rot.RightVector, rot.LookVector
		local grip = nil
		for _, dy in ipairs({ 0, 0.8, -0.8 }) do
			local n = 0
			for _, along in ipairs({ 0, -Sim.LODGE_HALF, Sim.LODGE_HALF }) do
				local at = p + UP * dy + l * along
				local a = world.ray(at, r * box.X, t)
				local b = a and world.ray(at, r * -box.X, t)
				local c = b and -a.normal:Dot(r)
				local least = Sim.LODGE_TURN
				if c and (a.pos - b.pos):Dot(r) * c > box.X - Sim.LODGE_WIDE then
					local lean = a.normal:Dot(l) * (way:Dot(a.normal) < 0 and -1 or 1)
					if lean > 0.02 then
						least, grip = Sim.LODGE_WIDE_TURN, Sim.LODGE_GRIP + Sim.LODGE_LEAN * (math.asin(math.min(1, lean)) / math.rad(22)) ^ 2
					elseif lean < -0.02 and vy < -2 then return false end
				end
				if c and c >= least and a.normal:Dot(b.normal) < -0.95 and math.abs(a.normal.Y) < 0.1
					and ((a.pos - b.pos):Dot(r)) * c < c * box.X + math.sqrt(math.max(0, 1 - c * c)) * box.Z
					and contact(a.part) > Sim.LODGE_FRICTION and contact(b.part) > Sim.LODGE_FRICTION then n = n + 1 elseif along == 0 then break end
			end
			if n >= 2 then return true, grip end
		end
		return false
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
	local climb = st.climb and { n = flat(st.climb.n).Unit, top = st.climb.top, p = st.climb.p, mid = st.climb.mid, wide = st.climb.wide, plain = st.climb.plain,
		face = (face0 and face0.Magnitude > 1e-6) and face0.Unit or nil } or nil
	if climb then rot = CFrame.lookAt(Vector3.zero, -(climb.face or climb.n)) end
	local climbContact = 0
	if climb and climb.plain and not climb.p then
		-- (3.5: on a ladder of plain parts, as the trajectory starts it: its top is the highest rung the rays reach)
		local lk = -(climb.face or climb.n)
		local L = Sense.ladderRule(world, pos, lk, 0)
		if L and L.hit then
			climb.p = Vector3.new(L.hit.pos.X, pos.Y, L.hit.pos.Z)
			climb.top = Sense.ladderTop(world, pos, lk, 0) + Sense.RUNG_STEP / 2
		end
	end
	local climbWay = nil -- (the script's way before it came CLIMB_NEAR its point)
	local trussFace, grabWait = nil, 0
	local leaving = nil -- (3.5: the truss it has just jumped off)
	local lqPos, lqL = nil, nil
	local ws = st.walkSpeed or 16
	-- the room above the head for a rise of `rise`: a ray from the root, else the body's footprint (live)
	local headPad = opts.headPad or 0 -- (3.5: the head this much wider: Sampler.steady, a way that only just clears an edge)
	local slipLeft, grip = 0, nil
	local function ceiling(rise, t)
		if slipLeft > 0 then return nil end
		local hit = world.ray(pos, UP * (top + rise), t)
		if hit then return math.max(0, hit.pos.Y - top - pos.Y), hit end
		-- (3.5: turned on a ladder of bars its corner is between them, no bar over the head: as if it still faced them; also
		-- let go of them: recorded, jumped up past the next bar with the corner 0.1 in it)
		local barsN = climb and climb.plain and climb.n or offBars > 0 and offN
		local rc = barsN and CFrame.lookAt(Vector3.zero, -barsN) or rot
		local c = world.cast(rc + (pos + UP * (top - 0.05 - BACK)), Vector3.new(math.max(0.1, box.X - WALL_SHRINK + headPad), 0.1, math.max(0.1, box.Z - WALL_SHRINK + headPad)), UP * (rise + BACK), t)
		if c then return math.max(0, (c.dist or 0) - BACK), c end
		return nil
	end
	-- is a ceiling within Sim.JUMP_CEIL over the root: rays straight up from the root's centre and the torso's corners
	-- (Eternal Obbying's replica: _Floor findCeiling); they start inside the body, under any ceiling the head touches
	local function headBlocked(t, reach)
		local hx, hz = box.X * 0.4, box.Z * 0.4
		for _, o in ipairs({ Vector3.zero, Vector3.new(hx, 0, hz), Vector3.new(-hx, 0, hz), Vector3.new(hx, 0, -hz), Vector3.new(-hx, 0, -hz) }) do
			local from = pos + rot:VectorToWorldSpace(o)
			if world.ray(from, UP * (reach or Sim.JUMP_CEIL), t) then return true end
		end
		return false
	end
	-- the humanoid's controller and the jump in progress
	local ctrl = Control.frame(hs.state, f, { move = move }, st, world.effect)
	local jumpDir, curJv, pushDone = UP, jv, hs.state == "Jumping" and vel.Y >= jv - 1e-3
	local ladderCountdown = st.ladderCountdown or 0
	local holdVel = nil -- (the last floor frame's target, for Running off a slope's edge; none at the start: the speed kept)
	-- (3.5: Roblox's Running takes the walk and the turn from the keys only on a frame with a floor (or when it was climbing
	-- just before): off an edge the last floor frame's go on until it jumps or falls. Live, 34 runs: turned round, let go
	-- or sideways one frame past the edge or later, the speed stayed 16.00 for all 0.125 s; one frame earlier it steered)
	local walkKept, turnKept = st.walkKept, st.turnKept or 0
	local stateNow, cameFrom = hs.state, st.cameFrom
	local lastFloorN = (st.floorNormal and (st.onFloor or (st.offTime or 1) <= States.OFF_FLOOR_GRACE)) and st.floorNormal or UP
	local rises = flat(vel):Dot(lastFloorN) < 0 -- (the last floor's target goes up its slope)
	-- (a start already landing: on the floor but still going down)
	local denseLeft = (st.onFloor and vel.Y < -1e-3) and 0.2 or 0
	local function bounce(e)
		if e.relative then vel = e.relative else vel = Vector3.new(vel.X, e.power, vel.Z) end
		hs.state, hs.timer, pushDone, airJumped = "Freefall", 0, true, true -- (a jump in progress ends)
		f.found = false
	end
	-- (3.5: the body as a rigid one, world/trajectory/contact: nil on a ladder or without shift lock. On a floor too: over its edge,
	-- still standing on it, the sim went 0.04 studs through a wall's corner that the real body hit every time)
	local canRigid = world.walls and Sim.rigid(st)
	local body, bodyTurn, nearList, nearAt, rigidWas, locked = nil, 0, nil, nil, false, st.autoRotate == false
	local function rigidState()
		return canRigid and locked and not climb and (hs.state == "Freefall" or hs.state == "Jumping" or hs.state == "Running") and launchLeft <= 0 and not launchNext
			and offBars <= 0 and slipLeft <= 0 and not hanging and not hopEnd
	end
	local function wallsNear()
		if not nearAt or math.abs(pos.X - nearAt.X) > Sim.RIGID_FAR or math.abs(pos.Z - nearAt.Z) > Sim.RIGID_FAR or math.abs(pos.Y - nearAt.Y) > Sim.RIGID_TALL then
			nearAt = pos
			local out = 1.3 + Sim.RIGID_FAR
			nearList = world.walls(pos + UP * ((top - 1) / 2), Vector3.new(out, (top + 1) / 2 + Sim.RIGID_TALL + 0.1, out))
		end
		return nearList
	end
	-- (between two faces it doesn't fit: Sim.lodged's rules, and those of a turn there, not the contacts')
	local probe = nil
	-- (pressed square on a wall with the camera still, a wallhop's start: Force.wall's, measured that way)
	local inSlot = false -- (between them until it is out: a contact's face turns with the body's corner)
	local stillFor, stillYaw = st.onFloor and Sim.STILL or 0, nil
	local function squeezed(list, t)
		probe = probe or Contact.new({ { 0, box.X / 2, box.Y / 2, box.Z / 2 } })
		probe.x, probe.y, probe.z = pos.X, pos.Y, pos.Z
		Contact.face(probe, yawOf(rot.LookVector))
		if Contact.touch(probe, list) < 2 then inSlot = false return false end
		local two, c = Contact.squeezed(probe)
		inSlot = two and (inSlot or between(pos, Vector3.new(c.nx, 0, c.nz).Unit, t))
		return inSlot or (stillFor >= Sim.STILL and not (body and Contact.leaning(body)) and Contact.square(probe))
	end
	local pressLast, pressFor = nil, 0 -- (the wall touched last, for PRESS_KEEP s: the unstick rule makes it hop along one)
	-- (how long it has been falling: the state's clock goes down from 0)
	local function fellFor(first) return math.max(0, first and st.fallTime or -(hs.timer or 0)) end
	local function newBody(first)
		local up = (top - 1) / 2
		body = Contact.new({ { 0, box.X / 2, box.Y / 2, box.Z / 2 }, { 1 + up, box.X / 2, up, box.Z / 2 } })
		body.x, body.y, body.z = pos.X, pos.Y, pos.Z
		if hs.state == "Freefall" then
			-- (when it began to fall, and how high, from the state's own clock: as if nothing was in its way since)
			local T = fellFor(first)
			Contact.falling(body)
			body.dropY, body.dropT = first and st.fallY or pos.Y - vel.Y * T - 0.5 * g * T * T, T
			if body.dropY - pos.Y > Contact.UNSTICK_DROP then body.dropY, body.dropT = pos.Y, 0
			else body.unstick = math.min(Contact.UNSTICK_MOST, Contact.UNSTICK_UP * T / h) end
		end
	end
	local steps = math.max(0, math.floor((opts.time or 1) / h + 0.5))
	local every = math.max(1, math.floor((opts.every or 1 / 30) / h + 0.5))
	-- (points.t: each point's game time from the start, so a line kept for a while can be cut to the same length)
	local points, info = { pos, t = { 0 }, f = { rot.LookVector } }, { jumped = hs.state == "Jumping", cut = false }
	local i, fi = 0, 0
	while i < steps and not info.landed do
		fi = fi + 1
		local n = frames[(fi - 1) % #frames + 1]
		if fi > 4 * steps + 16 then break end -- (a pattern of empty frames only)
		if n > 0 then
			if opts.deadline and os.clock() > opts.deadline then info.cut = true break end
			if opts.below and pos.Y < opts.below and vel.Y < 0 and not climb then info.cut = true break end
			-- (3.5: a jump on its way down too far under where it is to land, or (dead) one the ceiling swallowed)
			if opts.belowAir and info.jumped and vel.Y < 0 and not climb and ((opts.dead and info.deadJump) or pos.Y < opts.belowAir) then info.cut = true break end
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
					elseif due > t0 + 1e-9 then
						break
					end
					segI = segI + 1
					if script[segI].tap then tapAt = script[segI].t end
				end
				seg = script[segI]
				local m = seg.move
				if seg.toward then
					local d = flat(seg.toward - pos)
					m = d.Magnitude > 1e-3 and d.Unit or nil
					if d.Magnitude > Sim.CLIMB_NEAR then climbWay = m elseif climb and climbWay then m = climbWay end
					if seg.stop and m and not climb then
						if restSeg ~= seg then restSeg, rest.rest = seg, false end
						if not CamPlan.holds(rest, d.Magnitude, vel:Dot(m)) then m = nil end
					end
				end
				m = m and flat(m)
				local lockTo = seg.face -- (shift lock: the way the body faces)
				if seg.path then
					-- (3.5: one key held, the camera steers)
					steer = steer or CamPlan.newSteer(seg.path, seg.side, seg.yaw, seg.flick)
					local yaw, held, key = CamPlan.steer(steer, pos.X, pos.Z, n * h, vel.X, vel.Z, seg.side, seg.on,
						hs.state == "Running" and not f.found and not climb)
					local look = CamPlan.dir(yaw)
					if held and t0 >= (seg.keyAt or 0) - 1e-9 then -- (keyAt: until then the camera only turns)
						local w, a, s, d = CamPlan.keys(key)
						m = Sim.keyDir(w, a, s, d, look)
					else m = nil end
					if not seg.free then lockTo = look end
					camSp.yaw, camSp.turning, camSp.hold, camFresh = yaw, false, 0, false
				elseif m and m.Magnitude > 1e-6 then
					m = m.Unit
					local fc = seg.face and flat(seg.face)
					-- (3.38, side on: the body faces the camera on its plan (shift lock), the keys around it: A or D)
					if seg.side and seg.cam then fc = CamPlan.dir(CamPlan.yaw(seg.cam, t0)) end
					if seg.cam and not (fc and fc.Magnitude > 1e-6) then
						-- (3.37, a thread: the camera follows its plan; the keys nearest the way to go around it)
						local cd = CamPlan.dir(CamPlan.yaw(seg.cam, t0))
						local w, a, s, d = Sim.camKeys(m, cd)
						m = Sim.keyDir(w, a, s, d, cd)
						if seg.lock then lockTo = cd end
					elseif fc and fc.Magnitude > 1e-6 then
						-- (shift lock: the key directions around the facing)
						local w, a, s, d = Sim.keysFor(m, fc)
						m = Sim.keyDir(w, a, s, d, fc)
					else
						-- (3.43: no shift lock: the camera turns toward the way with CamPlan.turn, as the pilot turns it, and
						-- the keys are the nearest of the 8 around it. The keys are picked from where the camera was at the
						-- frame's start, the walk goes along them around where it turned to: the follower decides before the
						-- pilot turns, Roblox moves with both)
						local before, beside = camSp.yaw, yawOf2(m) + (seg.turn or 0)
						if camFresh then before, camSp.yaw, camFresh = beside, beside, false end
						-- (3.44: a segment with `look`: the camera turns there (the next move's way, before landing) while the
						-- keys still go the segment's way around it, any of the 8)
						local lk = seg.look and CamPlan.yawOf(seg.look)
						local w, a, s, d
						-- (lk: the camera turns there, the keys still go the way)
						-- (3.44: any of the 8 in a script, S too: the camera's strokes take ~0.5 s a quarter turn, and a move's way
						-- behind it (a wrap's first corner) waited with no keys while the body lost its speed)
						w, a, s, d = Sim.camKeys(m, CamPlan.dir(before))
						m = Sim.keyDir(w, a, s, d, CamPlan.dir(CamPlan.turn(camSp, lk or beside, n * h)))
						if seg.lock then lockTo = CamPlan.dir(camSp.yaw) end
					end
				else
					m = nil
					-- (no keys: the follower looks where it looks; a turn under way slows to a stop there, as the pilot's)
					if not camFresh and not seg.face and not seg.cam then
						CamPlan.turn(camSp, (seg.look and CamPlan.yawOf(seg.look)) or camSp.yaw, n * h)
						if seg.lock then lockTo = CamPlan.dir(camSp.yaw) end
					end
				end
				-- (the camera after a shift-lock or planned segment is where that left it, still)
				local fixed = (seg.cam and CamPlan.yaw(seg.cam, t0)) or (seg.face and CamPlan.yawOf(seg.face))
				if fixed then camSp.yaw, camSp.turning, camSp.hold, camFresh = fixed, false, 0, false end
				move = m or Vector3.zero
				target = (move.Magnitude > 1e-6 and move.Unit or Vector3.zero) * (ws * math.min(1, move.Magnitude))
				wants = seg.jump or (tapAt ~= nil and t0 - tapAt < Sim.TAP_HOLD - 1e-9) or false
				if opts.trace then opts.trace(t0, pos, move, camSp.yaw, segI, vel, climb and "Climbing" or hs.state, f.found) end -- (3.43: tests: the frame's inputs)
				if seg.side and seg.cam then lockTo = CamPlan.dir(CamPlan.yaw(seg.cam, t0)) end
				locked = st.autoRotate == false or (lockTo ~= nil and flat(lockTo).Magnitude > 1e-6)
				if lockTo and flat(lockTo).Magnitude > 1e-6 then
					if not climb then
						local before = rot
						rot = CFrame.lookAt(Vector3.zero, flat(lockTo).Unit)
						-- (3.35: a turn that widens the box into a wall leaves it there (a wallhop's legs land on the join
						-- that way, live from turns 1.2 studs over it) but the walk may not take it deeper: the wall check
						-- skips a part it starts in, so a walk leaning into the wall went through it. The wall: the one
						-- pressed on, else the one faced before the turn)
						-- (3.5: turned since the last check, not since the last frame: a camera sweep under 0.8 degrees a frame
						-- was never checked, the body went 0.7 studs into a wall beside it and stood up on its top)
						checkedLook = checkedLook or before.LookVector
						local turned = checkedLook:Dot(rot.LookVector) < 0.9999
						if turned then checkedLook, wedge, stuck = rot.LookVector, true, false end
						if not (seg.hop or seg.drop) and rigidState() and wallsNear() and not squeezed(nearList, t0) then
							insideN = nil -- (3.5: the contacts push it out)
						elseif world.overlap and turned and offBars <= 0 and slipLeft <= 0 and world.overlap(rot + pos, turnBox) then
							-- (3.39: a turn that leaves the body a little inside something: the contact pushes it straight out,
							-- live within a frame or two, the turning body at most ~0.08 in. 3.40: at any depth, but a wallhop's
							-- flick deeper than PUSH_OUT stays, 3.35's rule: its legs land on the join while it is in)
							local out = pushOut(pos, Sim.PUSH_OUT)
							if out then
								-- (in the air the push rubs: it takes speed along the wall, up as well as sideways. It doesn't hold a fall up: live
								-- a body turning along two walls lost sideways speed and fell on as fast as with nothing there)
								local w = flat(out - pos)
								if not f.found and w.Magnitude > 1e-6 and turnRub > 0 then
									local v = vel - w.Unit * vel:Dot(w.Unit)
									if v.Magnitude > 1e-6 then vel = vel - (v.Y < 0 and flat(v) or v) * math.min(1, turnRub * math.min(w.Magnitude, Sim.TURN_RUB_MOST) / Sim.STEP / v.Magnitude) end
								end
								pos, insideN = out, nil
							else
								insideN = pressN or flat(-before.LookVector).Unit
								-- (3.40: a flick (a wallhop's turn) keeps 3.35's rule, fitted to live wallhops; a smaller turn, like a
								-- camera sweep round a pole, is pushed out at any depth)
								if not (seg.hop or seg.drop) and before.LookVector:Dot(rot.LookVector) > math.cos(Sim.FLICK) 
									and not between(pos, insideN, t0) and not deep(pos, before, t0) then
									if hanging and target.Magnitude > 1e-6 then vel, insideN, slipLeft = target.Unit * Sim.LODGE_PUSH + UP * vel.Y, nil, Sim.LODGE_THROW
									else pushTo = pushOut(pos, Sim.PUSH_OUT_FULL) end
								end
							end
						elseif turned then
							insideN = nil
						end
					elseif climb.plain and flat(lockTo).Unit:Dot(-climb.n) >= 0 then
						-- (3.5: it turns on the bars, W still climbs. The turn pushes it out of them as on a truss, a frame behind the
						-- camera; once the rays along its look don't count any more it lets go, and Running stands it up on the bar under it:
						-- live 0.55 out let go at 34 degrees, 0.52 beside the side's edge held on at 42)
						local L = flat(lockTo).Unit
						if L:Dot(-climb.n) < 0.9999 or climb.face then
							if climb.face and climb.p then
								local out = Sim.hangOut(climb.face:Dot(climb.n), climb.wide and Sim.besideOf(pos, -climb.face, climb.n, climb.mid, climb.wide) or nil)
								pos = pos + climb.n * math.max(0, out - (pos - climb.p):Dot(climb.n))
							end
							climb.face, rot, checkedLook = -L, CFrame.lookAt(Vector3.zero, L), nil
							if not Sense.ladderRule(world, pos, L, t0) then
								climb, offBars, offN, offP = nil, Sim.OFF_BARS, climb.n, climb.p
								hs.state, hs.timer = "Running", 0
							end
						end
					elseif climb.plain then
						-- (3.5: turned away from a ledge it hangs on: no ladder in front any more, live the floor under its edge
						-- lifts the body onto it, under a ceiling that had held its head)
						rot = CFrame.lookAt(Vector3.zero, flat(lockTo).Unit)
						local into, topY = -climb.n, climb.top
						-- (its torso about over the edge and room to stand further in: SLIP s in which neither the ceiling's corner
						-- nor the edge holds it. Fitted to that run: 0.6 in and 1.3 up in 0.07 s, the head in the corner at first)
						if world.overlap and pos.Y - 1 >= topY - Sim.SLIP_UNDER and not world.overlap(CFrame.lookAt(Vector3.zero, into)
							+ (Vector3.new(pos.X, topY + 2.6, pos.Z) + into * Sim.SLIP_IN), Vector3.new(1.8, 4.4, 0.8)) then
							slipLeft = Sim.SLIP
						end
						climb, vel, checkedLook = nil, Vector3.zero, rot.LookVector
						hs.state, hs.timer = "Running", 0
					elseif not climb.plain then
						-- (3.5: on a truss the body turns with the camera: a jump off it goes out of its back. Its front corner on the bars
						-- holds it further out, and it lets go when the truss is further off along the way it looks than the ladder
						-- sensor reaches: live at 43 degrees hugging it, at 30 hanging 0.95 out)
						local L = flat(lockTo).Unit
						local cosA = L:Dot(-climb.n)
						if climb.wide == nil then
							local on = cosA < 0.9999 and climb.p and Sense.ladder(world, pos, climb.n, LADDER_REACH + 1, t0)
							if on and on.part then climb.mid, climb.wide = Sim.sideOf(on.part, climb.n) elseif on then climb.wide = false end
						end
						local beside = climb.wide and Sim.besideOf(pos, L, climb.n, climb.mid, climb.wide) or nil
						local out = climb.p and math.max((pos - climb.p):Dot(climb.n), Sim.hangOut(cosA, beside))
						-- (and beside its edge when that way goes past it: live 1.04 beside the middle it let go 5 degrees from the truss)
						if cosA <= 0.05 or (out and out / cosA > Sim.HANG_REACH)
							or (cosA < 0.9999 and out and world.effect and not Sense.ladder(world, pos + climb.n * (out - (pos - climb.p):Dot(climb.n)), -L, Sim.HANG_REACH + 0.1, t0)) then
							climb, rot, checkedLook = nil, CFrame.lookAt(Vector3.zero, L), L
							hs.state, hs.timer = "Freefall", 0
						elseif cosA < 0.9999 or climb.face then
							climb.face, rot, checkedLook = -L, CFrame.lookAt(Vector3.zero, L), L
							if out then pos = pos + climb.n * (out - (pos - climb.p):Dot(climb.n)) end
						end
					end
					turning, spin = false, 0
				else
					turning = st.autoRotate ~= false
				end
			end
			-- ---------------------------------------------------------------- the frame: sensors, states, targets
			if launchLeft <= 1e-9 then
				f = Sense.floor(world, pos, rot, box, f.found and f.normal.Y or 1, f.found, vel.Y, t0, WALL_UP, legs, ground,
					f.lean or hs.state == "Freefall" or hs.state == "Jumping")
				if f.found then lastFloorN = f.normal end
			end
			if insideN and not world.overlap(rot + pos, turnBox) then insideN = nil end
			-- (looked at after a turn, and on while it hangs or is inside something; a line also looks on its way down, every
			-- 4th frame: between two walls leaning apart it falls until they are close enough)
			if fi % 4 == 0 and not input.script and st.autoRotate == false then wedge = true end
			stuck = stuck and world.overlap ~= nil and world.overlap(rot + pos, box)
			hanging, grip = wedge and not climb and not f.found and launchLeft <= 0 and target.Magnitude > 1e-6 and stuck, nil
			if not hanging and wedge and not climb and not f.found and launchLeft <= 0 and target.Magnitude > 1e-6 then hanging, grip = lodged(pos, t0, target, vel.Y) end
			if hanging then
				insideN, pushTo = nil, nil
			elseif wedge and not (world.overlap and world.overlap(rot + pos, turnBox)) then
				wedge = false
			end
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
						leaving = { n = climb.n, p = climb.p, part = fr and fr.part }
						jumpDir, curJv, climb = d, cjv, nil
					end
				else
					jumpDir, curJv = UP, jv
					if headBlocked(t0, Sim.JUMP_CEIL_FLOOR) then pushDone, info.ceiling, info.deadJump = true, true, true end
					grabWait = grabAfterJump + h
				end
			elseif was == "Climbing" and hs.state ~= "Climbing" and climb then
				hs.state = "Climbing" -- (the climb itself decides when it ends: the top, the floor, out of reach)
			end
			if hs.state ~= "Jumping" then pushDone = false end
			if hs.state == "Freefall" and was ~= "Freefall" and event then f.found = false end
			ctrl = Control.frame(hs.state, f, { move = move }, st, world.effect)
			if hs.state ~= stateNow then cameFrom, stateNow = stateNow, hs.state end
			local kept = not f.found and not climb and (hs.state == "Running" or hs.state == "Landed") and cameFrom ~= "Climbing"
			if kept then ctrl.desiredVel = walkKept or flat(vel) else walkKept = ctrl.desiredVel end
			-- (Running off a slope's edge: no floor, and the body's velocity is steered back to the last floor frame's
			-- target along the slope, no gravity, until the state table makes it Freefall (0.125 s off the floor); off a
			-- flat ledge it falls at once. Live off a 30 degree wedge's top: the dip at the edge (5.3 up) came back to
			-- 13.86 out / 8.00 up and held for 26 steps at 240 FPS, then the usual fall. Only walked off uphill, but however
			-- little: live a block tilted by a millionth of a radian, or turned onto its side, holds it level for 0.117 s; along
			-- the slope, down it and off an exactly flat top it is 0.94 down after 0.09 s)
			if f.found then holdVel, rises = ctrl.desiredVel3 + ctrl.floorVel, ctrl.desiredVel3.Y > 0 end
			ctrl.hold = hs.state == "Running" and not f.found and rises
			ctrl.holdVel = holdVel
			-- (AutoRotate: the angle left to the walk, once a frame. Pressed on a wall it still turns and the contact pushes
			-- it out by as much as the turn widens it: live, the back on a truss, it turned, ended 0.87 from the face and
			-- climbed; with no wall known to push from it doesn't turn into what it overlaps)
			if turning and not climb and TURNING[hs.state] then
				turnE = 0
				if kept then
					turnE = turnKept
				elseif move.Magnitude > 1e-6 then
					turnE = wrapAngle(yawOf(move) - yawOf(lookFlat()))
					if hs.state == "Jumping" or hs.state == "Freefall" then turnE = math.clamp(turnE, -Sim.TURN_AIR, Sim.TURN_AIR) end
				end
				turnKept = turnE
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
			pressN = pressFor > 0 and pressLast or nil
			local yawNow = yawOf(lookFlat())
			stillFor = math.abs(wrapAngle(yawNow - (stillYaw or yawNow))) < 1e-4 and stillFor + n * h or 0
			stillYaw = yawNow
			local rigid = rigidState() and not (seg and (seg.hop or seg.drop)) and not insideN and not pushTo and wallsNear() and not squeezed(nearList, t0)
			if rigid then
				-- (it turns toward the walk only as it falls, see contact.lua)
				bodyTurn = hs.state == "Freefall" and move.Magnitude > 1e-6 and wrapAngle(yawOf(move) - yawOf(lookFlat())) or 0
				if not body then
					newBody(i == 0)
					body.wy = Contact.spun(bodyTurn, fellFor(i == 0) / h)
				elseif hs.state == "Freefall" and was ~= "Freefall" then
					body.y = pos.Y
					Contact.falling(body)
				end
				Contact.face(body, yawOf(lookFlat()))
			else body = nil end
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
				if pressFor > 0 then pressFor = pressFor - h end
				if offBars > 0 then
					-- (out of their face: a wall beside them holds it as any does, live it threw the jump off, but not one it was hardly in
					-- by then: recorded, 0.16 in, it slid on out of it; 0.17 - 0.22 in it was stopped and pushed out)
					local free = offP and (pos - offP):Dot(offN) >= math.abs(rot.LookVector:Dot(offN)) * box.Z / 2 + math.abs(rot.RightVector:Dot(offN)) * box.X / 2
					if free and not climb and world.overlap and world.overlap(rot + pos, Vector3.new(math.max(0.1, box.X - 2 * Sim.OFF_BARS_WALL), box.Y, math.max(0.1, box.Z - 2 * Sim.OFF_BARS_WALL))) then
						local out = pushOut(pos, Sim.PUSH_OUT_FULL)
						local w = out and flat(out - pos) or Vector3.zero
						if w.Magnitude > 1e-4 then
							local into = vel:Dot(w.Unit)
							if into < 0 then vel = vel - w.Unit * into end
							pos = Vector3.new(out.X, pos.Y, out.Z)
						end
						offP, offBars = nil, 0
					end
					offBars = offBars > 0 and not climb and world.overlap and world.overlap(rot + pos, free and turnBox or turnBox + Sim.OFF_BARS_NEAR) and offBars - h or 0
				end
				local landing = false
				if climb and climb.plain and ladderNow and not Sense.ladderRule(world, pos, -(climb.face or climb.n), t) then
					-- (3.5: Roblox's rule sees no ladder any more: let go there, the speed up kept. Live a 2 stud thick ledge:
					-- 0.27 over its top; a 1 stud one far enough over it to get on)
					climb = nil
					hs.state, hs.timer = "Freefall", 0
				end
				if climb then
					-- climbing a truss: up / down along its face as the move points at it, at the top it steps over, at
					-- the floor it lets go (live: any move climbs up unless it points more than 0.2 away: then down. 3.5: away from
					-- where the body looks: turned 42 degrees on bars D took it up)
					local dir = 0
					if move.Magnitude > 1e-6 then dir = (move.Unit:Dot(-(climb.face or climb.n)) < -CLIMB_AWAY) and -1 or 1 end
					-- (3.5: down on bars with a floor under it already: it walks, neither up nor down)
					local walks = dir < 0 and climb.plain and climb.face and f.found
					if walks then dir = 0 end
					local vy = Sim.CLIMB_K * ws * dir
					-- (3.5: Roblox takes up GAIN of the gap each step, as on the grab's own: live a fall at -39 met a truss at -7 a step
					-- later, 4 after two, 9 after three, 10.4 after four. The climbing speed at once made every bounce off a truss
					-- under 240 FPS too fast, and the line of a jump held at one went up it without end)
					vy = vel.Y + (vy - vel.Y) * GAIN
					if math.abs(vy - Sim.CLIMB_K * ws * dir) < 0.01 then vy = Sim.CLIMB_K * ws * dir end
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
					if walks then hvC = hvC + move.Unit * (2 * Force.CAP_FLOOR * h) end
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
						-- (3.5: a ladder of plain parts: the torso's front meets the bars, until it is over the top one: live 0.53
						-- out in front of bars, 0.11 - 0.19 hanging with the torso's bottom 0.1 under a ledge's top)
						local limit = math.min(climb.plain and pos.Y - box.Y / 2 < climb.top - Sim.SLIP_UNDER and box.Z / 2 or climb.fromFloor and not pressedNow and CLIMB_MIN_OUT_FLOOR or CLIMB_MIN_OUT, math.max(0, (pos - climb.p):Dot(climb.n)))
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
					-- (3.5: with no key it stays, live 2.40 over a truss it fell past)
					if climb and dir ~= 0 and pos.Y >= climb.top + (climb.plain and Sim.PLAIN_OVER or Sim.CLIMB_OVER) then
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
					local boxes = body and launchLeft <= 1e-9 and not hanging and wallsNear() or nil
					if boxes and #boxes == 0 and not Contact.leaning(body) then boxes = nil end
					if body then body.x, body.y, body.z, body.vx, body.vy, body.vz = pos.X, pos.Y, pos.Z, vel.X, vel.Y, vel.Z end
					local wish = ctrl.desiredVel
					local uX, uZ = 0, 0
					if boxes then
						Contact.touch(body, boxes, h)
						if hs.state == "Freefall" then
							local wX, wZ
							uX, uZ, wX, wZ = Contact.unstickStep(body, h, g, wish.X, wish.Z)
							ctrl.desiredVel = Vector3.new(wX, 0, wZ)
						end
					elseif body then Contact.free(body, h, bodyTurn, hs.state == "Freefall") end
					if hanging then
						if grip and vel.Y < 0 then vel = UP * math.min(0, vel.Y + grip * h)
						else vel = UP * (math.abs(vel.Y) < 0.05 and 0 or vel.Y * (1 - Sim.LODGE_STOP)) end
					elseif launchLeft > 1e-9 then
						launchLeft = launchLeft - h
						local hvL = launchAll and flat(launchV) or flat(Force.step("Freefall", ctrl, vel, pos, h, g, jv, UP))
						vel = Vector3.new(hvL.X, launchV.Y, hvL.Z)
					else
						local fin
						vel, fin = Force.step(hs.state, ctrl, vel, pos, h, g, pushDone and -math.huge or curJv, jumpDir)
						if hs.state == "Jumping" and fin then pushDone = true end
						if hopEnd and t < hopEnd then vel = Vector3.new(vel.X, hopV, vel.Z) end
					end
					ctrl.desiredVel = wish
					local hv = flat(vel)
					if insideN then
						-- (3.35: inside a wall after a turn: no deeper, the walk slides along it)
						local into = hv:Dot(insideN)
						if into < 0 then hv = hv - insideN * into; vel = Vector3.new(hv.X, vel.Y, hv.Z) end
						pressN = insideN
					end
					local wallPart, wallN
					if boxes then
						Contact.solve(body, h, vel.X + uX, vel.Y, vel.Z + uZ, bodyTurn)
						pos = Vector3.new(body.x, body.y - body.vy * h, body.z)
						vel = Vector3.new(body.vx, body.vy, body.vz)
						hv = flat(vel)
						clear.dir, clear.ahead = nil, nil
						local nX, nZ = 0, 0
						for k = 1, body.points.n do
							local c = body.points[k]
							if c.ny < -WALL_UP and c.jn > 0 then info.ceiling, pushDone, info.ceilingPart = true, true, info.ceilingPart or c.wall.part
							elseif c.ny < WALL_UP and c.jn > 0 then nX, nZ, wallPart = nX + c.nx, nZ + c.nz, c.wall.part end
						end
						if wallPart and nX * nX + nZ * nZ > 1e-6 then wallN = Vector3.new(nX, 0, nZ).Unit; pressLast, pressFor = wallN, Sim.PRESS_KEEP end
						if ladderNow and grabWait <= 1e-9 and target.Magnitude > 1e-6 then clear.ahead = world.ray(pos, lookFlat() * LADDER_REACH, t) or nil end
					end
					if boxes then
						-- (moved already)
					elseif offBars > 0 and hv:Dot(offN) < 0 then
						-- (back into them: they hold it, as any wall does, but push it out no faster)
						if offP then hv = hv - offN * hv:Dot(offN) else offBars = 0 end
					end
					if boxes then
						hv = flat(vel)
					elseif offBars > 0 then
						pos = pos + hv * h -- (still in what it hung in, or a wall beside that)
						if offP then
							local deep = math.abs(rot.LookVector:Dot(offN)) * box.Z / 2 + math.abs(rot.RightVector:Dot(offN)) * box.X / 2 - (pos - offP):Dot(offN)
							local push = deep > Sim.OFF_BARS_DEEP and deep * Sim.OFF_BARS_PUSH or math.clamp(deep, 0, Sim.OFF_BARS_SLOW)
							-- (not in the step it lets go: the turn has just pushed it)
							if offBars < Sim.OFF_BARS - 1.5 * h then pos = pos + offN * push end
						end
					elseif slipLeft > 0 then
						slipLeft, pos = slipLeft - h, pos + hv * h
					else
						local flying = not f.found or (hs.state ~= "Running" and hs.state ~= "Landed")
						local hits = flying and {} or nil
						local from, was = pos, hv
						local at, v0 = pos, hv
						pos, hv, wallPart, wallN = moveFlat(world, at, v0 * h, v0, rot, box, math.max(minUp, WALL_UP), clear, t, top, not flying and Sim.WALL_FRICTION or 0, hits)
						-- (3.5: a turn too small for the check above had left it a hair in a wall's corner: the cast out of there
						-- meets another side of that wall head on, and a body sliding along the corner stood still)
						if wallN and checkedLook and not insideN and offBars <= 0 and world.overlap and checkedLook:Dot(rot.LookVector) < 1 - 1e-9 and world.overlap(rot + at, turnBox) then
							local out = pushOut(at, Sim.PUSH_OUT)
							checkedLook = rot.LookVector
							if out then
								if hits then table.clear(hits) end
								clear.dir = nil
								pos, hv, wallPart, wallN = moveFlat(world, out, v0 * h, v0, rot, box, math.max(minUp, WALL_UP), clear, t, top, not flying and Sim.WALL_FRICTION or 0, hits)
							end
						end
						if leaving then
							-- (3.5: the bars its corner is still in take nothing off the jump: live, turned up to 40 degrees, the full 53.8)
							if wallPart and wallPart == leaving.part then pos, hv, wallPart, wallN, hits = from + was * h, was, nil, nil, hits and {} end
							if climb or f.found or was:Dot(leaving.n) <= 0 or (leaving.p and (pos - leaving.p):Dot(leaving.n) > 1.2) then leaving = nil end
						end
						for _, w in ipairs(hits or {}) do
							-- (3.5: it comes back off the wall and loses speed along it, up as well as sideways)
							local back, rub = Force.wall(w.into, math.abs(w.n:Dot(lookFlat())), box.X / 2, box.Z / 2, contact(w.part))
							local v = Vector3.new(hv.X, vel.Y, hv.Z)
							local along = v - w.n * v:Dot(w.n)
							local m = along.Magnitude
							if m > 1e-9 then along = along * (math.max(0, m - rub) / m) end
							hv = flat(along) + w.n * (back * w.into)
							vel = Vector3.new(vel.X, along.Y, vel.Z)
						end
					end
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
						info.lastAt = p -- (3.5: and the last one)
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
					-- (3.5: falling with no key held, a truss or a ladder of plain parts in front is grabbed all the same, and it
					-- hangs there: live a truss 1.00 out, not 1.20; the edge of a ledge 0.55 out, not 0.80. One look at the box in
					-- front first: the rule itself is 27 rays)
					if not climb and ladderNow and grabWait <= 1e-9 and hs.state == "Freefall" and target.Magnitude < 1e-6 then
						local lk = lookFlat()
						local c = posStart + lk * (Sense.LADDER_REACH / 2) - UP * 0.7
						if not world.overlap or world.overlap(CFrame.lookAt(c, c + lk), Vector3.new(0.1, 3.8, Sense.LADDER_REACH)) then
							local L = Sense.ladderRule(world, posStart, lk, t)
							if L and L.hit then
								local nn = L.hit.normal and flat(L.hit.normal)
								nn = (nn and nn.Magnitude > 1e-6) and nn.Unit or -lk
								local at = Vector3.new(L.hit.pos.X, posStart.Y, L.hit.pos.Z)
								-- (turned so far that its corners would push it out of its own reach: it couldn't hold on)
								local c = lk:Dot(-nn)
								if c > 1e-3 and (not L.truss or math.max((posStart - at):Dot(nn), Sim.hangOut(c, nil)) / c <= Sim.HANG_REACH + 0.1) then
									grab(nn, L.e or { top = Sense.ladderTop(world, posStart, lk, t) + Sense.RUNG_STEP / 2 }, at, 0)
									climb.plain = not L.truss or nil
								end
							end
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
									local mu, el = contact(hit.part)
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
						if f.found and f.normal.Y < WALL_UP and f.normal.Y > 0 then
							-- (3.5: carried by a leaning wall: its torso's lower edge touches the wall before the floor sensor's rays
							-- do, 0.2 further in side-on and 0.1 front-on, so the hip spring lifts it at 27.3 x (2 - that / tan) up to
							-- the walk speed: live 3, 9, 13, 16 stud/s side-on at 6, 7, 8 and 10 degrees; under 5.7 it slips down)
							local fn = flat(f.normal)
							local into = reach(rot, fn.Unit) * fn.Magnitude - f.normal:Dot(pos - UP * (box.Y / 2) - f.at)
							if into > 0 then
								fn = fn.Unit
								pos = pos + fn * (into / flat(f.normal).Magnitude)
								vel = vel - fn * math.min(0, vel:Dot(fn))
								if vel.Y < -Sim.LEAN_SLIP then vel = Vector3.new(vel.X, -Sim.LEAN_SLIP, vel.Z) end
							end
						end
						landing = denseLeft > 0 and ctrl.desiredAlt < math.huge and pos.Y < ctrl.desiredAlt - 1e-6
					end
				end
				if i % every == 0 or landing then
					points[#points + 1] = pos; points.t[#points] = i * h; points.f[#points] = rot.LookVector
					if opts.landed and opts.landed(pos) then info.landed = true break end
				end
			end
		end
	end
	if points[#points] ~= pos then points[#points + 1] = pos; points.t[#points] = i * h; points.f[#points] = rot.LookVector end -- (the final point, wherever the last mark fell)
	info.look = rot.LookVector
	return points, info
end

return Sim
