-- Trace adapter for TASpectrum: the scenario's view of the script, through the debug handle.
A = {}
local E
local Settings
function A.boot()
	local ok = boot(30)
	E = getgenv().__TASpectrum_T.engine
	Settings = __T3("engine/settings")
	local guard = 0
	while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
	return ok and E.char.hrp ~= nil
end
function A.mode() return E.mode end
-- (phase 5a bench) a menu open: TASpectrum's own (V2's main menu on the new engine, V3.12), transitions without a click
local function menu(on)
	local c = E.ui.classic
	if c and c.menu.Visible ~= on then c:toggle() end
end
function A.openMenu() menu(true) end
function A.closeMenu() menu(false) end
-- (phase 5b bench, info lines) the Inspector: Tasability's side panel since V3.12
local function tasability(on)
	local want = on and "Tasability" or "HappaTAS"
	if E.settings:get("interface") == want then return end -- (no extra frames: the traces count them)
	E.settings:set("interface", want)
	M.steps(2)
end
function A.openInspector() tasability(true); E.ui.compact:setPanel("inspector", true) end
function A.closeInspector()
	if E.settings:get("interface") ~= "Tasability" then E.ui.wm:close("inspector") return end -- (bisect)
	E.ui.compact:setPanel("inspector", false)
	tasability(false)
end
-- (what V2 doesn't have, off for the comparison with it: the mouse put back when unpausing)
function A.v2Parity() E.settings:set("pausedMouse", 0) end
-- (phase 5b bench, info line) "lanes": the New interface's timeline lanes are gone (V3.12); Tasability's window
-- open instead
function A.openLanes() tasability(true) end
function A.closeLanes() tasability(false) end
function A.setInterface(name)
	if name ~= "Tasability" then name = "HappaTAS" end
	E.settings:set("interface", name)
end
function A.request(action) E.modes:request(action) end
function A.frame() return E.frame end
function A.paused() return E.paused end
function A.count() return E.tl:count() end
-- (the animation track's own time, Anim.Time, is TASpectrum's: V2 has no such field, the trace leaves it out)
local function noTime(fr)
	if fr and fr.Anim then fr.Anim.Time = nil end
	return fr
end
function A.frameV2(i) return noTime(E.tl:toV2(i)) end
function A.frames()
	local all = E.tl:toV2All()
	for i = 1, #all do noTime(all[i]) end
	return all
end
-- (TASpectrum has no Speed Hack Frame Step setting: below 1x it always runs Frame Step)
function A.setSetting(name, v)
	if name == "Speed Hack Frame Step" then return end
	E.settings:set(Settings.byV2[name].key, v)
end
function A.char() return E.char.hrp, E.char.hum end
function A.coReady() return E.co:isReady() end
function A.coCount() return (E.co:counts()) end
function A.optimizeTwice()
	E.modes:optimize()
	M.steps(2)
	E.modes:optimize()
	M.steps(120)
end
function A.merge(frames, where) E.mergeRun:startMerge(frames, where) end
function A.mergeClick() E.mergeRun:finishMerge() end
-- saving and loading (TASpectrum's persist; the work runs on its thread over the next frames, which the
-- scenario steps on both sides); part C loads the file the V2 side saved (V2FILE_DATA, tools/trace3.sh)
function A.save(name) assert(E.persist:save(name)) end
function A.clearRun() E.modes:setRun({}) end
function A.load(name) assert(E.persist:load(name .. ".tas")) end
function A.loadV2File()
	if V2FILE_DATA then
		writefile(E.library.root .. "/tracedV2.tas", V2FILE_DATA)
		A.load("tracedV2")
	else
		A.load("traced")
	end
end
-- the save bench (tests3/bench/save.lua): the run into the timeline first (not timed), then build + safe save,
-- read + load into a fresh timeline
function A.setFrames(frames) E.modes:setRun(frames) end
function A.saveWork(name)
	local data = __T3("persist/run").build(E.tl, name)
	assert(E.library:save(name, "", data))
	return #data
end
function A.loadWork(name)
	local data = assert(E.library:read(name .. ".tas"))
	local fresh = __T3("engine/timeline").newLike(E.tl)
	__T3("persist/run").load(fresh, data)
	return fresh:count()
end
