-- needs: ui
-- ================================================================================================
-- TASpectrum 3.5, Pathfinder: while it plans it takes the time a frame has left over: at a frame rate cap (or V-Sync) most
-- of each frame is spent waiting. It takes more as long as the frames don't get longer, and gives it back at once when
-- they do (headless: a made-up game, frame by frame)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local auto = E.auto
E.settings:set("searchPower", "Normal")
local base = auto:power()
local AutoCompleteMost = __T3("world/autocomplete").FREE_MOST + base

-- a game that takes work(t) s a frame and waits for its cap: the planning per second and the frames per second
local function play(cap, work, secs, from)
	local t, n, planned, worst, slow = from or 100, 0, 0, 0, 0
	local began = t
	while t - began < secs do
		local s = auto:share(t)
		planned, n = planned + s, n + 1
		local frame = math.max(1 / cap, work(t - began) + s)
		if frame > 1 / cap * 1.08 then slow = slow + 1 end
		t = t + frame
	end
	return planned / secs, n / secs, slow / n, t
end

section("60 FPS, a light game: three times the planning, hardly a frame lost")
auto.free = nil
local got, fps, slow = play(60, function() return 0.003 end, 20)
check(got > 3 * base * 60, string.format("%.2f of each second (%.2f without)", got, base * 60))
check(fps > 58.5, string.format("%.1f FPS", fps))
check(slow < 0.06, string.format("%.3f of the frames longer", slow))

section("a game that has no time left keeps what it gave")
auto.free = nil
local g2, f2 = play(1000, function() return 0.006 end, 20)
local plain = base / (0.006 + base)
check(g2 < plain * 1.12, string.format("%.3f of each second (%.3f without)", g2, plain))
check(f2 > 0.93 / (0.006 + base), string.format("%.0f FPS", f2))

section("a game that gets heavier: it gives the time back")
auto.free = nil
local _, _, _, at = play(60, function() return 0.003 end, 10)
local g3, f3 = play(60, function() return 0.0125 end, 10, at)
check(f3 > 57, string.format("%.1f FPS (60 is possible)", f3))
check(g3 >= base * f3 * 0.99, "never less than Search Power's own time")

section("slow frames as it begins (the map is read) don't count as the game's own")
auto.free = nil
local _, f4 = play(1000, function(s) return s < 0.3 and 0.03 or 0.006 end, 12)
check(f4 > 0.9 / (0.006 + base), string.format("%.0f FPS", f4))

section("the next plan starts with what it learnt")
local s1 = auto:share(at + 1000)
auto.free = nil
play(60, function() return 0.003 end, 10)
local learnt = 0
for i = 0, 7 do learnt = math.max(learnt, auto:share(5000 + i / 60)) end
check(learnt > 2 * base, string.format("%.4f s after a few frames", learnt))
check(auto:share(5000.2) <= AutoCompleteMost, "within its most")
finish()
