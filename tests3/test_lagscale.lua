-- ================================================================================================
-- Lag hunt: does a frame cost more when the run is long? Per-frame Lua time, Instance reads / writes and
-- memory churn while recording, paused, scrubbing (Back / Forward held), seeking and in Test, at a short
-- run and at a long one. A cost that grows with the run's length is an O(n) scan in a frame. (headless)
-- LAGSCALE_LONG = frames of the long run (default 12000)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local hrp = E.char.hrp
local LONG = LAGSCALE_LONG or 12000
local results = {}
-- LAGSCALE_ALL: the optional views on too (Trajectory, the TAS path, Tasability's window with the Inspector, the
-- MicroProfiler); LAGSCALE_ONLY = "traj" / "path" / "insp" / "prof" turns on just one of them
local only = LAGSCALE_ONLY
local function want(what) return LAGSCALE_ALL or only == what end
E.settings:set("showTrajectory", want("traj") and 1 or 0)
E.settings:set("showTasPath", want("path") and 1 or 0)
if want("insp") then
	E.settings:set("interface", "Tasability")
	M.steps(3)
	E.ui.compact:setPanel("inspector", true)
end
if want("prof") then E.settings:set("showMicroProfiler", 1) end
M.steps(3)

local function measure(name, n, perFrame)
	for _ = 1, 20 do if perFrame then perFrame() end; M.step(1 / 60) end
	local best, rd, wr, kb = math.huge, 0, 0, 0
	for _ = 1, 3 do
		local r0, w0 = M.propReads, M.propWrites
		local churn, last = 0, collectgarbage("count")
		local t0 = M.realClock()
		for _ = 1, n do
			if perFrame then perFrame() end
			M.step(1 / 60)
			local now = collectgarbage("count")
			if now > last then churn = churn + (now - last) end
			last = now
		end
		local us = (M.realClock() - t0) / n * 1e6
		if us < best then best, rd, wr, kb = us, (M.propReads - r0) / n, (M.propWrites - w0) / n, churn / n end
	end
	results[name] = { us = best, rd = rd, wr = wr, kb = kb }
	M.realPrint(string.format("LAG|%-34s|%8.1f us|%6.1f rd|%6.1f wr|%7.2f KB", name, best, rd, wr, kb))
end

local function walk()
	hrp.AssemblyLinearVelocity = Vector3.new(16, 0, 0)
	if hrp.Position.X > 400 then hrp.CFrame = CFrame.new(0, 3, 0) end
end

local function record(total)
	E.modes:request("create")
	M.steps(3)
	E.modes:request("unpause")
	M.steps(2)
	M.pressKey(Enum.KeyCode.W)
	while E.tl:count() < total do walk(); M.step(1 / 60) end
	M.releaseKey(Enum.KeyCode.W)
end

local function phase(label)
	record(label == "short" and 600 or LONG)
	measure(label .. ": recording", 200, walk)
	E.modes:request("pause")
	M.steps(3)
	measure(label .. ": paused", 200)
	local n = E.tl:count()
	E.modes:seek(math.floor(n / 2))
	M.steps(2)
	measure(label .. ": back held", 150, function() E.modes:back() end)
	E.modes:release("back")
	M.steps(2)
	measure(label .. ": forward held", 150, function() E.modes:forward() end)
	E.modes:release("forward")
	M.steps(2)
	local k = 0
	measure(label .. ": seek far every frame", 100, function()
		k = k + 1
		E.modes:seek(k % 2 == 0 and 5 or n - 5)
	end)
	M.steps(2)
	E.modes:request("test")
	M.steps(2)
	measure(label .. ": test playback", 150)
	E.modes:request("idle")
	M.steps(5)
	E.modes:setRun({})
	M.steps(3)
end

phase("short")
if not LAGSCALE_SHORT_ONLY then phase("long") end

section("a long run costs no more per frame")
for _, what in ipairs({ "recording", "paused", "back held", "forward held", "seek far every frame", "test playback" }) do
	local s, l = results["short: " .. what], results["long: " .. what]
	if s and l then
		check(l.us < s.us * 1.6 + 30, what .. ": " .. string.format("%.0f us at %d frames vs %.0f at 600", l.us, LONG, s.us))
		check(l.rd <= s.rd + 2 and l.wr <= s.wr + 2, what .. ": same reads / writes")
	end
end
finish()
