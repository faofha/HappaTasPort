-- ================================================================================================
-- TASpectrum: Unpause 1 Frame with the speed hack (Frame Step) on.
-- Frame Step makes a new frame only on a frame whose physics step runs. Unpause 1 Frame must give one new
-- recorded frame each press, at any speed hack speed. (headless mock, not a real game)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local s = E.settings
local guard = 0
while not (E.char.hrp and E.char.hum and E.char:loaded()) and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local function steps(n, dt) for _ = 1, n do M.step(dt or 1 / 240) end end

local function run(speed, fps)
	section("speed " .. speed .. ", " .. fps .. " FPS")
	s:set("speedHackModes", "Idle,Create")
	s:set("speedHackSpeed", speed)
	s:set("speedHack", speed < 1 and 1 or 0)
	E.modes:request("idle"); steps(5, 1 / fps)
	E.modes:request("create"); steps(5, 1 / fps)
	E.modes:request("unpause"); steps(40, 1 / fps)
	E.modes:request("pause"); steps(5, 1 / fps)
	check(E.paused, "paused")
	local start = E.tl:count()
	check(start > 1, "recorded some frames (" .. start .. ")")
	for i = 1, 5 do
		local before = E.tl:count()
		E.modes:request("unpause1")
		local frames = 0
		repeat M.step(1 / fps); frames = frames + 1 until (E.paused and not E.deferred) or frames >= 80
		check(E.paused, "press " .. i .. ": paused again")
		check(frames <= math.ceil(1 / speed) + 3, "press " .. i .. ": paused again within the frames one step needs (" .. frames .. ")")
		eq(E.tl:count(), before + 1, "press " .. i .. ": one new frame")
		eq(E.frame, E.tl:count(), "press " .. i .. ": on the new frame")
	end
end
run(1, 240)
run(0.5, 240)
run(0.25, 240)
run(0.25, 60)
run(0.1, 165)
finish()
