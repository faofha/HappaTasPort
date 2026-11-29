-- ================================================================================================
--  TRAJECTORY SIM  (HappaTAS 3 world, V3.1 Show Trajectory): a copy of the character's movement, stepped ahead
--  at Roblox's 1/240 s from a start state, with the rules measured in the client for the speed hack (V2.38.17):
--  walking closes 62.5 % of the speed gap per step (at most 741.6 stud/s^2 on the floor, 143 in the air); a jump:
--  each step that starts below the jump speed is pushed to it, the first one that starts at it ends the jump;
--  gravity otherwise (workspace.Gravity, clamped to 1000); a jump starts from the floor or until 0.13 s off it
--  (coyote time), once until the next landing. Floors, walls, slopes and ceilings come from `world` (Roblox's own
--  Raycast / Blockcast in the game), so any part shape and rotation counts. Pure: no engine, no instances.
--  Sim.run(start, input, world, opts) -> points (every opts.every s, the start first), info { jumped, cut }
--    start = { pos, vel, onFloor, offTime, jumping, airJumped (jumped since the floor: no coyote jump), climb?
--              ({ n = the truss face's outward normal, top = its top's height }: climbing), ground (root
--              height over the floor), box (collision box),
--              cf (its rotation), walkSpeed, jumpSpeed, maxSlope (degrees), gravity, top? (head room) }
--    input = { move (horizontal unit vector or zero), jump (held the whole time), tap (one jump at the start, if it
--              can: the red line) }
--    world = { ray(origin, dir, t) -> { pos, normal, part, vel?, carry? }?, cast(cf, size, dir, t) -> { pos, normal,
--              dist, part, vel?, carry? }? (t = the step's game time from the start: moving parts are asked where they
--              will be then; vel = that surface's speed, carry = it carries a character standing on it),
--              near(pos, t)? (true while a moving part may be near pos: that step checks for walls),
--              (launcher gets the whole body: box from the feet to the head, centred at pos)
--              effect(part) -> effect? (phase 2: { kind = "bounce", power, relative? } a kit bounce pad,
--              { kind = "conveyor", vel } a moving floor), launcher(pos, box, rot) -> { up, force }? (a kit jump
--              launcher's hitbox the body is in) }
--    opts  = { time, every, deadline? (os.clock() limit: the line is cut there) }
-- ================================================================================================
local Sim = {}

Sim.STEP = 1 / 240
-- (a floor jump, measured live 2026-11-28 at 240, 120, 60 and 30 FPS: first step 53.00 up at JumpPower 50, the top 7.269
-- (7.266 at 60 / 30 FPS) every time: 1.06 x JumpPower, as V2.38.17 measured. The 1.0757 of 2026-11-23 (a 7.485 top) is
-- a jump off a TRUSS: 38.03 out and up = 1.0757 x 50 / sqrt 2, measured on a lone truss; kept for that)
Sim.JUMP_SCALE = 1.06
Sim.CLIMB_JUMP_SCALE = 1.0757
Sim.COYOTE = 0.13
-- (trusses, measured live 2026-11-23: a climb starts when the body touches a truss face it walks into (a 0.05 s delay
-- put the line half a stud behind the whole way up, live); climbing speed 0.7 x
-- WalkSpeed, up for any move unless it points more than 0.2 away from the truss (down), none: it hangs (measured again
-- 2026-11-23: at 45 degrees, sideways and 0.19 away it still climbs up at 11.2); at 2.4 studs above the top it steps over. A jump off it, live on a
-- lone truss (2026-11-23, "(SPOOKY) Practice."): the jump speed (JUMP_SCALE x JumpPower) at 45 degrees out and up, and
-- half the climbing speed moved from out to up: still 38.03 / 38.03, climbing up 32.43 out / 43.63 up, climbing down
-- 43.63 / 32.43 (each within 0.03). The first measure (35.4 / 35.4) was on a wall of trusses whose neighbours deflected it)
Sim.CLIMB_DELAY, Sim.CLIMB_K, Sim.CLIMB_OVER = 0, 0.7, 2.4
Sim.LAUNCH_TIME = 0.125
Sim.LAUNCH_DELAY = 0.05 -- (the kit polls for the launch once a frame, its push starts the frame after: live ~0.05 s,
-- with a normal jump going meanwhile) -- (a kit jump launcher's LinearVelocity, JumpLauncher.lua: destroyed after 0.125 s)
local GAIN, CAP_FLOOR, CAP_AIR = 0.625, 741.6, 143
local SKIN = 0.01
local FOOT = 0.1 -- (the footprint that keeps standing on an edge: the body box less this, live)
-- (studs a wall or ceiling check starts behind the body: Roblox's casts skip a part they start in, so a body already in a
-- wall (sliding into a corner, turning beside it) walked through it. Half the body's depth: an overlap up to about 0.4
-- is still seen. 0.05 before PR 2)
local BACK = 0.5
local EDGE_STEP = 0.5 -- (how far above the feet an edge may catch the body)
local CLIMB_AWAY = 0.2 -- (how far a move must point away from a truss to climb down, live)
-- (the body against a wall: Roblox's contacts let the box in a little, live the root rests 0.39 - 0.48 from a wall face
-- (the box's half depth is 0.5): the wall check uses the box this much smaller across)
local WALL_SHRINK = 0.15
local SKIN_TOP = 0.05 -- (the wall box stops this far under the head's top, like the ceiling check)
-- (a face steeper than this (normal.Y below it) is a wall even when MaxSlopeAngle (89) allows it: live, a character
-- walking or jumping at a wall leaning back 5, 15 or 30 degrees stops at it)
local WALL_UP = 0.7
-- (the landing, measured live 2026-11-28 in 28 drops from 1 to 70 studs, every physics step: Roblox's humanoid holds the
-- root at its resting height with a spring that only acts on a step that STARTS below it, accel = LAND_KP x depth -
-- LAND_KD x vertical speed (gravity cancelled); so a landing passes about one step's fall below rest, sinks (0.21
-- studs from 5 studs up, 0.37 from 20, 1.02 from 70) and settles back in about 0.15 s. Then the state is Landed for
-- 0.05 s, which no jump starts from)
local LAND_KP, LAND_KD, LANDED = 3011, 110.27, 0.05
-- (off a slope's edge the humanoid stays Running for 26 physics steps before Freefall, and in that time the root keeps
-- its velocity exactly: live off a 30 degree wedge's top, 13.86 out / 8.00 up for 26 steps, no gravity, no air push;
-- then it falls as usual. Off a flat ledge the same window falls with gravity from its first step)
-- (how long the red line's "jump now" holds the key: a quick tap, 0.05 - 0.1 s)
Sim.TAP_HOLD = 0.1
local SLOPE_HOLD = 26 / 240
Sim.SLOPE_HOLD = SLOPE_HOLD
-- (a truss is grabbed and held while its face is within this of the root, in front of it: Roblox's ladder probe for R6,
-- 1.5 x 0.7 studs (Eternal Obbying's _Ladder RAY_REACH and PROBE_BASE_R6); live a grab 1.00 out, none at 1.52, and a
-- grab whose step carried the root to 1.13 out was let go the next step)
local LADDER_REACH = 1.05
-- (Jumping grabs nothing: live the 2 steps after a truss jump's step start in Jumping (the second one 0.87 out, no grab);
-- the step after them grabbed at 1.00 out)
-- At a lower frame rate it is longer: Roblox works the humanoid out once a frame, the jump's update, the next one
-- turns it Freefall, the one after can grab (live 2026-11-29 at 60 FPS, 4 steps a frame: no grab, also from 0.30 out
-- where 240 FPS grabs). st.stepsPerFrame (1 at 240 FPS) adds the two frames' extra steps
local JUMP_GRAB_WAIT = 3 / 240
-- (the probe's rays toward the truss, by height from the root: live a truss starting 0.81 over the root was grabbed, one
-- 1.02 over it wasn't; the lower ones are the legs)
local PROBE_DY = { 0.9, 0, -1.5 }
local HEAD_FRICTION = 0.73 -- (sideways speed lost per (1 + elasticity) x vertical speed, per unit of friction: live, Plastic)
Sim.CLEAR = nil -- (how far one wall check looks ahead, studs: 1 when nil; 0 = a check every step, for tests)
local UP = Vector3.yAxis

-- can a jump start from this state
function Sim.canJump(st)
	if st.climb then return true end -- (a jump off the truss)
	if st.jumping or st.airJumped then return false end
	return st.onFloor == true or (st.offTime or math.huge) <= Sim.COYOTE
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the horizontal move d from pos: stops at a wall (a surface too steep to walk), the speed loses its part into it,
-- what is left slides along it once more; returns the new position and speed
-- clear = { dir, left, y }: a check that looked ahead and found nothing: the steps after it in that direction, at that
-- height, need no check until they have used up `left` (one check a stud instead of one a step; live a step pressed
-- against a wall cost 7 us, 1.5 in the open)
-- a wall check's hit that is a wall: a floor under the feet is the floor check's job
local function wallHit(h, minUp)
	if h and h.normal.Y < minUp then return h end
	return nil
end

local function moveFlat(world, pos, d, hv, rot, box, minUp, clear, t, top)
	-- (the box reaches from the feet of the torso box up to the head's top less SKIN_TOP: the head collides too, live
	-- a bar at head height stops the character)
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
		local look = math.max(len, Sim.CLEAR or 1)
		-- (the check starts BACK studs behind the body: Roblox's casts skip a part the box starts in, and a box left a
		-- hair inside a wall (stepping over a truss top into the wall above it, live) walked through it)
		local hit = wallHit(world.cast(rot + (pos + mid - dir * BACK), wallBox, dir * (look + BACK), t), minUp)
		local dist = hit and math.max(0, (hit.dist or look) - BACK) or look
		if pass == 1 then clear.ahead = hit end -- (what the look-ahead saw, kept while the clear look-ahead is used up)
		if not hit or dist > len then
			if pass == 1 then clear.dir, clear.left, clear.y = dir, dist - SKIN - len, pos.Y else clear.dir = nil end
			pos = pos + d
			break
		end
		clear.dir = nil
		met, metN = hit.part or met, hit.normal
		local t = math.max(0, dist - SKIN) / len
		pos = pos + d * t
		local n = flat(hit.normal)
		if n.Magnitude < 1e-6 then break end
		n = n.Unit
		local into = hv:Dot(n)
		if into < 0 then hv = hv - n * into end
		local rest = d * (1 - t)
		d = rest - n * math.min(0, rest:Dot(n))
	end
	return pos, hv, met, metN
end

function Sim.run(st, input, world, opts)
	local h = Sim.STEP
	local g = math.min(st.gravity or 196.2, 1000)
	local jv = (st.jumpSpeed or 50) * Sim.JUMP_SCALE
	local cjv = (st.jumpSpeed or 50) * Sim.CLIMB_JUMP_SCALE
	local grabAfterJump = JUMP_GRAB_WAIT + 2 * (math.max(1, math.floor((st.stepsPerFrame or 1) + 0.5)) - 1) * h
	local ground, box = st.ground or 3, st.box or Vector3.new(2, 2, 1)
	local top = st.top or (box.Y / 2 + 1)
	local rot = st.cf and (st.cf - st.cf.Position) or CFrame.new()
	-- (the body turns to face where it walks, Roblox's AutoRotate: its collision box with it, live 2026-11-23)
	if st.autoRotate ~= false and input.move and flat(input.move).Magnitude > 1e-6 then
		local turned = CFrame.lookAt(Vector3.zero, flat(input.move).Unit)
		-- (but not into a wall: a body pressed on a wall can't turn into it, live one walking at 60 degrees into a corner
		-- kept facing the wall; turned at once, the line's body was 0.33 in it, the wall check skipped the wall and walked
		-- through it)
		if not (st.cf and world.overlap and world.overlap(turned + st.pos, Vector3.new(math.max(0.1, box.X - WALL_SHRINK), box.Y, math.max(0.1, box.Z - WALL_SHRINK)))) then
			rot = turned
		end
	end
	local minUp = math.cos(math.rad(st.maxSlope or 89))
	local move = input.move and flat(input.move) or Vector3.zero
	-- (a move shorter than 1 walks slower, as Roblox's humanoid does: a phone's thumbstick or a gamepad pushed part way)
	local target = (move.Magnitude > 1e-6 and move.Unit or Vector3.zero) * ((st.walkSpeed or 16) * math.min(1, move.Magnitude))
	local pos, vel = st.pos, st.vel or Vector3.zero
	local onFloor, offTime, jumping = st.onFloor == true, st.offTime or 0, st.jumping == true
	local airJumped = jumping or st.airJumped == true
	-- (the floor's normal: walking follows its surface. st.floorNormal = the slope the character walks on, from the
	-- start: on a wedge's top edge only the footprint is on it and the floor found there is flat, live)
	local floorN = (st.floorNormal and st.onFloor) and st.floorNormal or UP
	local floorVel = Vector3.zero -- (a conveyor's speed under the feet: walking aims at it + the move, live)
	local effect = world.effect or function() return nil end
	local clear = {}
	local hv = flat(vel)
	local floorRest, landedLeft = nil, st.landedLeft or 0
	local slopeHold = st.slopeHold or 0 -- (game time left of the hold after leaving a slope, see SLOPE_HOLD; st.slopeHold:
	-- the start is inside it)
	if onFloor then
		local fr = world.ray(pos + UP, -UP * (ground + 2), 0)
		floorRest = fr and fr.pos.Y + ground or nil
		-- (the floor material turns to the floor a little before the body is down on it: still falling above it, it lands)
		if floorRest and pos.Y > floorRest + 0.01 and vel.Y < -1 then onFloor, floorRest = false, nil end
	end
	-- (on a slope the real root sits 0.3 - 0.7 under the straight-down rest, more near the top, live; walking on, the line
	-- pulls itself up to its rest. A start is put there at once, so the landing doesn't depend on where on the slope the
	-- line starts: started on a 45 degree wedge's edge it left 0.72 lower and landed 0.5 short. The drawn line still
	-- starts at the character)
	local pos0 = pos
	if onFloor and not jumping and floorN.Y < 0.9999 then
		local rest = floorRest
		if not rest then
			local fp = world.cast(rot + (pos + UP), Vector3.new(math.max(0.1, box.X - FOOT), 0.1, math.max(0.1, box.Z - FOOT)), -UP * (ground + 2), 0)
			rest = fp and fp.pos.Y + ground or nil
		end
		if rest and pos.Y < rest and rest - pos.Y < 1.5 then pos, floorRest = Vector3.new(pos.X, rest, pos.Z), rest end
	end
	local settling0 = onFloor and floorRest and pos.Y < floorRest - 1e-6
	local vy = (onFloor and not jumping and not settling0) and 0 or vel.Y
	-- a kit bounce pad touched: the root's velocity as the kit sets it, a jump in progress ends (it goes to Freefall)
	local launchLeft, launchV, launchAll = 0, Vector3.zero, false
	local launchWait, launchNext = 0, nil
	-- (st.climb.face: the way a jump off leaves it, away from where the body faces; live, shift lock and first person
	-- turn the body with the camera while climbing and the jump turns with it. Without it: straight out from the face)
	local face0 = st.climb and st.climb.face and flat(st.climb.face)
	local climb = st.climb and { n = flat(st.climb.n).Unit, top = st.climb.top, p = st.climb.p,
		face = (face0 and face0.Magnitude > 1e-6) and face0.Unit or nil } or nil
	-- (a climbing body faces its truss and keeps facing it after the climb: turning to the move there would put the box's
	-- corner into a part above the truss, live (a 2 x 2 part on its top); the real body can't turn into it)
	if climb then rot = CFrame.lookAt(Vector3.zero, -(climb.face or climb.n)) end
	local climbContact = 0
	-- (the truss last jumped off: { n, top, p = a point on its face }; it can be grabbed again in the air)
	local trussFace, grabWait = nil, 0
	-- the ladder probe: a truss face toward -n within len of the root, at the probe's heights
	local function trussProbe(p, n, len, t)
		for _, dy in ipairs(PROBE_DY) do
			local r = world.ray(p + UP * dy, -n * len, t)
			local e = r and r.part and effect(r.part)
			if e and e.kind == "truss" then return r, e end
		end
		return nil
	end
	local lqPos, lqL = nil, nil
	local ws, jp = st.walkSpeed or 16, st.jumpSpeed or 50
	-- the room above the head for a rise of `rise`: a ray from the root, else the body's footprint (live: a block the
	-- body's width touched but the root's centre didn't stopped the real jump; the ray alone went through it)
	local function ceiling(rise, t)
		local hit = world.ray(pos, UP * (top + rise), t)
		if hit then return math.max(0, hit.pos.Y - top - pos.Y), hit end
		-- (from BACK below the head: a head left a hair inside a block (a climb jump under it, live) would skip it)
		local c = world.cast(rot + (pos + UP * (top - 0.05 - BACK)), Vector3.new(math.max(0.1, box.X - WALL_SHRINK), 0.1, math.max(0.1, box.Z - WALL_SHRINK)), UP * (rise + BACK), t)
		if c then return math.max(0, (c.dist or 0) - BACK), c end
		return nil
	end
	local function bounce(e)
		if e.relative then hv, vy = flat(e.relative), e.relative.Y else vy = e.power end
		jumping, onFloor, airJumped = false, false, true -- (no coyote jump after a bounce)
	end
	local steps = math.max(0, math.floor((opts.time or 1) / h + 0.5))
	local every = math.max(1, math.floor((opts.every or 1 / 30) / h + 0.5))
	local points, info = { pos0 }, { jumped = jumping, cut = false }
	for i = 1, steps do
		if opts.deadline and i % 24 == 0 and os.clock() > opts.deadline then info.cut = true break end
		local skip = false
		local t = (i - 1) * h
		-- a jump inside a kit launcher's hitbox launches instead (its up x Force for 0.125 s; only Y when upright, all
		-- axes when tilted; no normal jump with it, live); otherwise a held jump starts one whenever it can
		-- (a tap is held Sim.TAP_HOLD: a jump off a truss close to it at high FPS is grabbed again 2 steps later while the
		-- key is still down, and the real tap jumps off again)
		local wants = input.jump or (input.tap and (i - 1) * h < Sim.TAP_HOLD - 1e-9)
		local pressed = input.jump or (input.tap and i == 1) -- (a jump launcher fires on the press)
		if grabWait > 0 then grabWait = grabWait - h end
		-- (out of the ladder probe's reach the climb is let go: the step that grabbed it carried the body too far, live)
		if climb and climb.p and (pos - climb.p):Dot(climb.n) > LADDER_REACH + 1e-6 then climb = nil end
		if climb then
			-- climbing a truss: up / down along its face as the move points at it, a jump leaves it, at the top it steps
			-- over, at the floor it lets go
			if wants then
				-- (the speed along (out + up) / sqrt 2 becomes CLIMB_JUMP_SCALE x JumpPower, the rest of the speed stays: live
				-- from climbing 11.2 up: 32.4 out / 43.6 up; right after a grab still going 31.3 out / 22.8 up: 42.3 / 33.8)
				local d = ((climb.face or climb.n) + UP).Unit
				local v0 = hv + UP * vy
				local V = v0 + d * (cjv - v0:Dot(d))
				local room = V.Y > 0 and ceiling(V.Y * h, t)
				if room and room < 0.05 then
					-- (the head already against a block over the truss: live the jump starts and the truss is grabbed again
					-- at once, nothing moves)
					vy, hv = 0, Vector3.zero
				else
					hv, vy = flat(V), V.Y
					-- (its face, to grab again on the way: the probe's rays)
					local fr = climb.p and { pos = climb.p } or trussProbe(pos, climb.n, LADDER_REACH + 1, t)
					trussFace = fr and { n = climb.n, top = climb.top, p = fr.pos } or nil
					grabWait = grabAfterJump
					climb, airJumped, onFloor, info.jumped = nil, true, false, true
					pos = pos + hv * h + UP * math.min(vy * h, room or math.huge)
				end
			else
				-- (live: any move climbs up at full speed, sideways too, unless it points more than 0.2 away from the truss:
				-- then down at full speed; no move: it hangs)
				local dir = 0
				if move.Magnitude > 1e-6 then dir = (move.Unit:Dot(-climb.n) < -CLIMB_AWAY) and -1 or 1 end
				vy, hv = Sim.CLIMB_K * ws * dir, Vector3.zero
				local ny = pos.Y + vy * h
				if vy > 0 then
					local room = ceiling(vy * h, t)
					if room then ny, vy = math.min(ny, pos.Y + room), 0 end
				elseif vy < 0 then
					local hit = world.ray(pos + UP, -UP * (ground + 1 - vy * h + 0.05), t)
					if hit and hit.pos.Y + ground >= ny then ny, climb, onFloor, vy, airJumped = hit.pos.Y + ground, nil, true, 0, false end
				end
				pos = Vector3.new(pos.X, ny, pos.Z)
				if climb and pos.Y >= climb.top + Sim.CLIMB_OVER then hv, vy, climb = -climb.n * ws, 0, nil end
			end
			offTime = 0
			if i % every == 0 then points[#points + 1] = pos end
			skip = true
		end
		if not skip then
		local L = nil
		if pressed and launchLeft <= 0 and not launchNext and world.launcher then
			-- (one box query per quarter stud the body moved, not one a step)
			if not lqPos or (pos - lqPos).Magnitude >= 0.25 then
				lqPos, lqL = pos, world.launcher(pos + UP * ((top - ground) / 2), Vector3.new(box.X, ground + top, box.Z), rot)
			end
			L = lqL
		end
		if L then
			launchNext, launchWait, info.jumped = L, Sim.LAUNCH_DELAY, true
			-- (the jump key starts a normal jump meanwhile, live; the launch takes over when it comes)
			if not jumping and (onFloor or (offTime <= Sim.COYOTE and not airJumped)) then jumping, airJumped = true, true end
		end
		if launchNext then
			launchWait = launchWait - h
			if launchWait <= 1e-9 then
				launchLeft, launchV = Sim.LAUNCH_TIME, launchNext.up * launchNext.force
				launchAll = not (math.abs(launchNext.up.X) < 0.1 and math.abs(launchNext.up.Z) < 0.1)
				jumping, airJumped, onFloor, launchNext = false, true, false, nil
			end
		elseif wants and launchLeft <= 0 and not jumping and landedLeft <= 0 and (onFloor or (offTime <= Sim.COYOTE and not airJumped)) then
			jumping, airJumped, info.jumped = true, true, true
			grabWait = grabAfterJump
		end
		if landedLeft > 0 then landedLeft = landedLeft - h end
		-- walking
		local want = target
		if onFloor and floorVel.Magnitude > 1e-9 then want = target + floorVel end
		if onFloor and floorN.Y < 0.9999 and target.Magnitude > 1e-6 then
			-- (along the floor's surface at the walk speed: across a slope that is the walk speed x cos(slope))
			local along = target - floorN * target:Dot(floorN)
			if along.Magnitude > 1e-6 then want = flat(along.Unit * target.Magnitude) + floorVel end
		end
		local err = want - hv
		local m = err.Magnitude
		if m > 1e-9 and not (slopeHold > 0 and not onFloor and not jumping) then hv = hv + err * (math.min(m * GAIN, (onFloor and CAP_FLOOR or CAP_AIR) * h) / m) end
		-- vertical (the speed changes at the step's start, then the position moves at it)
		local vyStart, posStart = vy, pos
		local wasFloor = onFloor
		local settling = onFloor and floorRest and pos.Y < floorRest - 1e-6
		if launchLeft > 1e-9 then
			launchLeft = launchLeft - h
			vy = launchV.Y
			if launchAll then hv = flat(launchV) end
		elseif jumping then
			slopeHold = 0
			if jv - vy > 1e-3 then vy = jv else jumping = false; vy = vy - g * h end
		elseif onFloor then
			if settling then vy = vy + (LAND_KP * (floorRest - pos.Y) - LAND_KD * vy) * h else vy = 0 end
		elseif slopeHold > 0 then
			slopeHold = slopeHold - h
		else
			vy = vy - g * h
		end
		local wallPart, wallN
		pos, hv, wallPart, wallN = moveFlat(world, pos, hv * h, hv, rot, box, math.max(minUp, WALL_UP), clear, t, top)
		local wallE = wallPart and effect(wallPart)
		if wallE and wallE.kind == "bounce" then bounce(wallE) end
		-- walking into a truss face starts a climb after CLIMB_DELAY of contact
		local trussN = wallE and wallE.kind == "truss" and wallN and flat(wallN)
		if not trussN and wallN and target.Magnitude > 1e-6 then
			-- (the wall check met a plain part, maybe with a truss under it: a block sitting on a truss's top, live; a ray
			-- at the body's middle and at its legs looks for the truss face there)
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
		if trussN and trussN.Magnitude > 1e-6 and target:Dot(trussN.Unit) < -0.5 * target.Magnitude then
			climbContact = climbContact + h
			-- (the body touching a truss grabs it only when the ladder probe sees it too: touching it from below with the head,
			-- live, isn't a grab)
			local fr, fe = nil, nil
			if climbContact >= Sim.CLIMB_DELAY - 1e-9 then fr, fe = trussProbe(pos, trussN.Unit, LADDER_REACH, t) end
			if fr then
				climb, climbContact, jumping, launchLeft, launchNext = { n = trussN.Unit, top = fe.top, p = fr.pos - UP * (fr.pos.Y - pos.Y) }, 0, false, 0, nil
				rot = CFrame.lookAt(Vector3.zero, -climb.n)
				-- (the grab is one step of the humanoid's controller toward the climbing speed, the speed along the truss
				-- stays: live 41.2 up -> 22.5, 31.3 out -> 30.7)
				vy = vyStart + (Sim.CLIMB_K * ws - vyStart) * GAIN
			end
		else
			climbContact = 0
		end
		-- flying at a truss: grabbed as soon as the ladder probe sees its face within reach at the step's start, before the
		-- body touches it, with the speed into it kept (live from a jump off the ground: grabbed 0.51 out still going 15.4
		-- into it; the jump off it then went 18.4 out instead of 26). Asked only while the look-ahead sees a truss
		local ahead = clear.ahead
		local ae = not climb and not onFloor and grabWait <= 1e-9 and ahead and ahead.part and target.Magnitude > 1e-6 and effect(ahead.part)
		if ae and ae.kind == "truss" and flat(ahead.normal).Magnitude > 1e-6 then
			local n = flat(ahead.normal).Unit
			if target.Unit:Dot(-n) >= -CLIMB_AWAY then
				local r, e = trussProbe(posStart, n, LADDER_REACH, t)
				if r then
					climb, climbContact, jumping, launchLeft, launchNext = { n = n, top = e.top, p = r.pos - UP * (r.pos.Y - posStart.Y) }, 0, false, 0, nil
					rot = CFrame.lookAt(Vector3.zero, -climb.n)
					vy = vyStart + (Sim.CLIMB_K * ws - vyStart) * GAIN
				end
			end
		end
		-- the truss just jumped off is grabbed again when its face is back within reach at the step's start (Jumping over,
		-- the move not pointing away from it), live 0.05 s after jumping off it, still flying away
		-- (no key needed, live: a jump off from 0.30 with nothing held was grabbed again; with no key the grab aims at the
		-- climb speed of no key, 0: up 36.4 -> 13.7)
		if not climb and not onFloor and trussFace and grabWait <= 1e-9 and (target.Magnitude < 1e-6 or target.Unit:Dot(-trussFace.n) >= -CLIMB_AWAY) then
			local out = (posStart - trussFace.p):Dot(trussFace.n)
			if out <= LADDER_REACH and out > 0 then
				local r, e = trussProbe(posStart, trussFace.n, out + 0.1, t)
				if r then
					climb, climbContact, jumping, launchLeft, launchNext = { n = trussFace.n, top = e.top, p = trussFace.p }, 0, false, 0, nil
					rot = CFrame.lookAt(Vector3.zero, -climb.n)
					vy = vyStart + ((target.Magnitude > 1e-6 and Sim.CLIMB_K * ws or 0) - vyStart) * GAIN
				end
			end
		end
		-- (in the air against a face leaning back: the contact takes the speed into it, so the fall slides along it, live
		-- a jump at a wall leaning back 5 - 30 degrees stays at it)
		if not onFloor and not climb and wallN and wallN.Y > 1e-3 then
			local v = hv + UP * vy
			local into = v:Dot(wallN)
			if into < 0 then v = v - wallN * into; hv, vy = flat(v), v.Y end
		end
		local dy = vy * h
		if dy > 0 then
			local room, hit = ceiling(dy, t)
			if room then
				local e = hit.part and effect(hit.part)
				-- (a bounce pad touched from below pushes too)
				if e and e.kind == "bounce" then
					bounce(e)
					dy = math.min(room, vy * h)
				else
					-- (the head bounces off: Roblox averages the two surfaces' elasticity (the body is Plastic, 0.5), and
					-- friction takes sideways speed, live: Plastic 40.7 up -> about -20 down and 16 -> 4 sideways, Ice
					-- about a third back down and 16 -> 12 - 14)
					local sf = world.surface and hit.part and world.surface(hit.part)
					local ew, fw = sf and sf.elasticityWeight or 1, sf and sf.frictionWeight or 1
					local el = (0.5 + (sf and sf.elasticity or 0.5) * ew) / (1 + ew)
					local mu = (0.3 + (sf and sf.friction or 0.3) * fw) / (1 + fw)
					local push = (1 + el) * vy
					local hs = hv.Magnitude
					if hs > 1e-9 then hv = hv * (math.max(0, hs - HEAD_FRICTION * mu * push) / hs) end
					dy, vy, jumping = room, -el * vy, false
				end
			end
		end
		local newY = pos.Y + dy
		-- the floor under the new position: stand on it (walkable), slide on it (too steep) or nothing
		onFloor = false
		floorVel = Vector3.zero
		local landing = false
		if vy <= 0 or settling then
			local reach = ground + math.max(0, -dy) + (wasFloor and 0.5 or 0.05)
			local hit, edge = world.ray(pos + UP, -UP * (reach + 1), t), false
			local low = newY - (wasFloor and 0.5 or 0) - 1e-6
			if not (hit and hit.pos.Y + ground >= low) then
				-- (no floor under the root: the body's footprint still stands on an edge, live until the root is 0.45 studs
				-- past it facing that way: the box less 0.05 a side; falling, it lands on an edge the same way)
				local fp = world.cast(rot + (pos + UP), Vector3.new(math.max(0.1, box.X - FOOT), 0.1, math.max(0.1, box.Z - FOOT)), -UP * (reach + 1), t)
				-- (within a small step of the feet only: a block whose top is higher is hit on its side, live)
				if fp and fp.pos.Y + ground >= low and fp.pos.Y + ground <= newY + EDGE_STEP and fp.normal.Y >= minUp then hit, edge = fp, true end
			end
			if hit and hit.pos.Y + ground >= low then
				local e = hit.part and effect(hit.part)
				if e and e.kind == "bounce" then
					newY = hit.pos.Y + ground
					bounce(e)
				elseif hit.normal.Y >= minUp then
					local rest = hit.pos.Y + ground
					if (not wasFloor and newY < rest) or settling then
						-- (landing or settling: below the resting height the floor spring works, no snap; back at rest it stops)
						if settling and newY >= rest then newY, vy = rest, 0 end
						onFloor, airJumped, floorN = true, false, edge and wasFloor and floorN or hit.normal
					else
						-- (on an edge the footprint meets, Roblox reports a flat normal: the body still goes along the slope it was
						-- on, live)
						newY, vy, onFloor, airJumped, floorN = rest, 0, true, false, edge and wasFloor and floorN or hit.normal
					end
					if not wasFloor then landedLeft, landing = LANDED, true end
					floorRest = rest
					if e and e.kind == "conveyor" then floorVel = flat(e.vel) elseif hit.carry and hit.vel then floorVel = flat(hit.vel) end
				else
					newY = math.max(newY, hit.pos.Y + ground)
					local v = hv + UP * vy
					local into = v:Dot(hit.normal)
					if into < 0 then v = v - hit.normal * into end
					hv, vy = flat(v), v.Y
				end
			end
		end
		-- (off a slope's edge the body keeps its speed along the slope: live, off the top of a 15 / 30 / 45 degree wedge the
		-- real root rises at the slope's part of the walk speed; the line used to fall from the edge with none)
		if wasFloor and not onFloor and not jumping and launchLeft <= 0 and not climb and floorN.Y < 0.9999 then
			vy = -(hv.X * floorN.X + hv.Z * floorN.Z) / floorN.Y
			newY = newY + vy * h
			slopeHold = SLOPE_HOLD
		end
		pos = Vector3.new(pos.X, newY, pos.Z)
		offTime = onFloor and 0 or offTime + h
		if onFloor then slopeHold = 0 end
		-- (every step while landing and settling: the sink lasts a fraction of a second, a point every 1/30 s missed it and
		-- moved the drawn landing from frame to frame)
		if i % every == 0 or landing or settling or (onFloor and floorRest and pos.Y < floorRest - 1e-6) then points[#points + 1] = pos end
		end
	end
	if points[#points] ~= pos then points[#points + 1] = pos end -- (the final point, wherever the last mark fell)
	return points, info
end

return Sim
