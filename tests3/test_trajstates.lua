-- ================================================================================================
-- TASpectrum, V3.13: the trajectory's copy of Roblox's humanoid state table (world/trajectory/states): once a frame
-- the timers move on, then the events in Roblox's order; the first true one with a target changes the state (one
-- change a frame), the new state's timer is seeded and the timers move on once more (headless)
-- ================================================================================================
check(boot(30), "boots")
local States = __T3("world/trajectory/states")
local F = 1 / 60
local function frames(hs, n, ev)
	local last
	for _ = 1, n do last = States.frame(hs, F, ev) or last end
	return last
end

section("Running: a jump on the floor")
do
	local hs = States.new("Running")
	eq(States.frame(hs, F, { floor = true, jump = true }), "Jumped", "the event")
	eq(hs.state, "Jumping", "Jumping")
	near(hs.timer, 0.5, 1e-9, "its timer seeded whole (live: the new state's timer isn't counted in the frame of the change)")
end

section("coyote: 0.13 s off the floor still jumps, more doesn't")
do
	local hs = States.new("Running")
	frames(hs, 7, {}) -- (7 frames off: 0.1167 s)
	eq(hs.state, "Running", "still Running after 7 frames")
	eq(States.frame(hs, F, { jump = true }), "OffFloorGrace", "the 8th frame (0.1333 s) jumps no more: it falls")
	local hs2 = States.new("Running")
	frames(hs2, 6, {})
	eq(States.frame(hs2, F, { jump = true }), "Jumped", "the 7th frame (0.1167 s) still jumps")
	local hs3 = States.new("Running")
	eq(frames(hs3, 8, {}), "OffFloorGrace", "8 frames off: OffFloorGrace (8 / 60 > 0.125)")
	eq(hs3.state, "Freefall", "Freefall")
end

section("Jumped comes before Ladder and OffFloorGrace")
do
	local hs = States.new("Running", 0, 0.05)
	eq(States.frame(hs, F, { ladder = true, jump = true }), "Jumped", "the jump wins")
	eq(hs.state, "Jumping", "Jumping")
end

section("Jumping ends on NoFloor, JumpFinished or its timer")
do
	local a = States.new("Jumping")
	eq(States.frame(a, F, {}), "NoFloor", "no floor")
	eq(a.state, "Freefall", "Freefall")
	local b = States.new("Jumping")
	eq(States.frame(b, F, { floor = true, jumpFinished = true }), "JumpFinished", "the jump finished")
	eq(b.state, "Freefall", "Freefall")
	local c = States.new("Jumping", F / 2)
	eq(States.frame(c, F, { floor = true }), "TimerDone", "the timer ran out")
	eq(c.state, "Freefall", "Freefall")
end

section("Freefall lands only when not moving up")
do
	local hs = States.new("Freefall")
	eq(States.frame(hs, F, { floor = true, movingUp = true }), nil, "moving up: no landing")
	eq(States.frame(hs, F, { floor = true }), "TouchedFloor", "not moving up: TouchedFloor")
	eq(hs.state, "Landed", "Landed")
	near(hs.timer, 0.05, 1e-9, "its timer seeded whole")
end

section("Landed: no jump, then Running after 0.05 s")
do
	local hs = States.new("Landed")
	eq(States.frame(hs, F, { floor = true, jump = true }), nil, "no jump from Landed")
	eq(States.frame(hs, F, { floor = true, jump = true }), nil, "the second frame neither")
	eq(States.frame(hs, F, { floor = true, jump = true }), "TimerDone", "the third frame (0.05 s): TimerDone")
	eq(hs.state, "Running", "Running")
end

section("Climbing: a jump leaves, no ladder runs")
do
	local a = States.new("Climbing")
	eq(States.frame(a, F, { ladder = true, jump = true }), "Jumped", "a jump")
	eq(a.state, "Jumping", "Jumping")
	local b = States.new("Climbing")
	eq(States.frame(b, F, { floor = true }), "NoLadder", "no ladder")
	eq(b.state, "Running", "Running")
	local c = States.new("Climbing")
	eq(States.frame(c, F, { ladder = true, jump = true, floor = false }), "Jumped", "a jump needs the ladder only")
end

section("a steep floor: no jump from Running")
do
	local hs = States.new("Running")
	eq(States.frame(hs, F, { floor = true, steep = true, jump = true }), nil, "no jump")
	eq(hs.state, "Running", "still Running")
end

section("one change a frame")
do
	local hs = States.new("Freefall")
	eq(States.frame(hs, F, { floor = true, ladder = true }), "Ladder", "Ladder before TouchedFloor")
	eq(hs.state, "Climbing", "Climbing, not Landed")
end

section("the floor resets timeOffFloor before it moves on")
do
	local hs = States.new("Running", 0, 0.3)
	States.frame(hs, F, { floor = true })
	near(hs.timeOffFloor, F, 1e-9, "0 then one frame: Roblox counts the frame it is on the floor too")
	eq(hs.state, "Running", "still Running")
end
finish()
