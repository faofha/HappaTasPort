-- ================================================================================================
--  TRAJECTORY STATES  (TASpectrum world, V3.13): the trajectory's copy of Roblox's humanoid state table, for the
--  states a line follows (Running, Jumping, Freefall, Landed, Climbing). Roblox works the humanoid out once a
--  rendered frame: if its floor sensor found a floor, timeOffFloor = 0; the state's timer goes down by the frame's
--  dt and timeOffFloor up by it; then the events in Roblox's order, and the first true one that leads somewhere
--  changes the state: at most one change a frame. A change seeds the new state's timer (Jumping 0.5, Landed 0.05),
--  whole (live), and moves timeOffFloor on once more with the same dt (Roblox runs its sensors again after a change).
--  The rules, read in Eternal Obbying's Mid2026 era (a replica of Roblox's humanoid) and matching TASpectrum's own live
--  measurements: a jump from Running only while timeOffFloor <= 0.13 and not on a floor steeper than MaxSlopeAngle;
--  Running falls (Freefall) once timeOffFloor > 0.125; no jump from Landed; Freefall lands only when not moving up.
--  Written for TASpectrum from those rules; no code of theirs.
--  States.new(state, timer?, timeOffFloor?) -> hs { state, timer, timeOffFloor }
--  States.tick(hs, dt, floor)        the timers (the frame's first part)
--  States.frame(hs, dt, ev) -> event? ev = { floor, ladder, jump (key down and a jump speed > 0), jumpFinished,
--                                    movingUp (up relative to the floor), steep (a floor steeper than MaxSlopeAngle) }
-- ================================================================================================
local States = {}

States.RUNNING, States.JUMPING, States.FREEFALL = "Running", "Jumping", "Freefall"
States.LANDED, States.CLIMBING = "Landed", "Climbing"
States.OFF_FLOOR_GRACE = 0.125
States.JUMP_MAX_OFF_FLOOR = 0.13
States.JUMPING_TIME = 0.5
States.LANDED_TIME = 0.05

-- each state's events in Roblox's order, with the state each leads to
local ROWS = {
	Running = { { "Jumped", "Jumping" }, { "Ladder", "Climbing" }, { "OffFloorGrace", "Freefall" } },
	Jumping = { { "NoFloor", "Freefall" }, { "OffFloorGrace", "Freefall" }, { "JumpFinished", "Freefall" },
		{ "TimerDone", "Freefall" } },
	Freefall = { { "Ladder", "Climbing" }, { "TouchedFloor", "Landed" } },
	Landed = { { "OffFloorGrace", "Freefall" }, { "TimerDone", "Running" } },
	Climbing = { { "Jumped", "Jumping" }, { "NoLadder", "Running" } },
}
States.ROWS = ROWS

local function seed(state)
	if state == "Jumping" then return States.JUMPING_TIME end
	if state == "Landed" then return States.LANDED_TIME end
	return 0
end

function States.new(state, timer, timeOffFloor)
	return { state = state, timer = timer or seed(state), timeOffFloor = timeOffFloor or 0 }
end

function States.tick(hs, dt, floor)
	if floor then hs.timeOffFloor = 0 end
	hs.timer = hs.timer - dt
	hs.timeOffFloor = hs.timeOffFloor + dt
end

-- is the event true for hs
local function happens(hs, event, ev)
	if event == "Jumped" then
		if not ev.jump then return false end
		if hs.state == "Climbing" then return ev.ladder == true end
		if hs.timeOffFloor > States.JUMP_MAX_OFF_FLOOR then return false end
		return not (ev.floor and ev.steep)
	end
	if event == "Ladder" then return ev.ladder == true end
	if event == "NoLadder" then return not ev.ladder end
	if event == "NoFloor" then return not ev.floor end
	if event == "OffFloorGrace" then return hs.timeOffFloor > States.OFF_FLOOR_GRACE end
	if event == "TouchedFloor" then return ev.floor == true and not ev.movingUp end
	if event == "JumpFinished" then return ev.jumpFinished == true end
	if event == "TimerDone" then return hs.timer <= 1e-9 end
	return false
end

function States.frame(hs, dt, ev)
	States.tick(hs, dt, ev.floor == true)
	local row = ROWS[hs.state]
	if not row then return nil end
	for _, e in ipairs(row) do
		if happens(hs, e[1], ev) then
			hs.state = e[2]
			-- (the new state's timer starts whole: live 2026-11-30, a held jump after a landing rose 12 - 16 steps after the
			-- contact at 60 FPS, a frame later than with the timer counted down in the frame of the change; the time off
			-- the floor does move on again, as Roblox runs its sensors once more)
			hs.timer = seed(e[2])
			if ev.floor then hs.timeOffFloor = 0 end
			hs.timeOffFloor = hs.timeOffFloor + dt
			return e[1]
		end
	end
	return nil
end

return States
