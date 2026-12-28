-- ================================================================================================
-- TASpectrum 3.5: Idle at rest. With nothing to do there the engine's handlers return at once; a setting, the
-- mode, a new character, an open menu or a plugin that has work wakes them in the same frame.
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local g = 0
while not E.char:loaded() and g < 200 do M.step(1 / 60); g = g + 1 end
local s = E.settings
local function rests(frames)
	for _ = 1, frames or 60 do
		if E.atRest() then return true end
		M.step(1 / 60)
	end
	return E.atRest()
end
local function key(kc) M.pressKey(kc); M.releaseKey(kc) end

section("nothing to do")
check(rests(), "Idle comes to rest")
local calls = 0
local real = E.plugins.call
local function counted(self, ...) calls = calls + 1; return real(self, ...) end
rawset(E.plugins, "call", counted)
M.steps(20)
eq(calls, 0, "at rest no plugin is asked")
rawset(E.plugins, "call", nil)
M.step(1 / 37)
near(E.lastFrameTime, 1 / 37, 1e-9, "the frame's time is still kept (a recording starts with it)")
for _ = 1, 40 do key(Enum.KeyCode.K); M.step(1 / 60) end
eq(#E.plugins:get("inputs").queue, 0, "keys pressed in Idle don't pile up")
check(E.atRest(), "... and don't wake it")

section("what wakes it")
s:set("physWalkSpeedOn", 1); s:set("physWalkSpeed", 33)
M.step(1 / 60)
near(E.char.hum.WalkSpeed, 33, 1e-6, "a held walk speed is there on the next frame")
M.steps(10)
check(not E.atRest(), "it stays awake while one is held")
s:set("physWalkSpeedOn", 0)
M.step(1 / 60)
near(E.char.hum.WalkSpeed, 16, 1e-6, "let go: the game's own is back on the next frame")
check(rests(), "and it rests again")
s:set("glideManipulation", 1)
M.steps(5)
check(not E.atRest(), "Glide Manipulation on: awake")
s:set("glideManipulation", 0)
check(rests(), "off: rests")
s:set("showTrajectoryIn", "Idle,Create"); s:set("showTrajectory", 1)
M.steps(5)
check(not E.atRest(), "the trajectory in Idle: awake")
s:set("showTrajectory", 0)
check(rests(), "off: rests")
s:set("speedHackModes", "Idle,Create"); s:set("speedHack", 1)
M.steps(3)
check(E.timeIdle and not E.atRest(), "the speed hack in Idle: awake, and on")
s:set("speedHack", 0)
check(rests(), "off: rests")
eq(E.time.anim, 1, "at normal speed")

section("the menu")
local c = E.ui.classic
if c then
	if not c.menu.Visible then c:toggle() end
	M.steps(3)
	check(E.modal == true and not E.atRest(), "open: awake (it frees the mouse)")
	c:toggle()
	M.steps(1)
	check(rests(), "closed: rests")
end

section("a new character, a recording")
local hrp0 = E.char.hrp
if M.respawn then
	M.respawn()
	M.steps(30)
	check(E.char.hrp ~= hrp0, "respawned")
	check(rests(), "rests with the new character")
end
E.modes:request("create")
M.steps(5)
check(not E.atRest() and E.mode == 2, "Create: awake")
E.modes:request("unpause")
M.steps(30)
check(E.tl:count() > 20, "it records")
E.modes:request("pause")
M.steps(3)
E.modes:request("test")
M.steps(2)
g = 0
while E.mode == 3 and g < 200 do M.step(1 / 60); g = g + 1 end
E.modes:request("idle")
M.step(1 / 60)
check(rests(), "back in Idle: rests")
eq(E.char.hrp.Anchored, false, "with the character let go")

section("plugins")
local ran = 0
E.plugins:add({ name = "zz", order = 999, onFrameEnd = function() ran = ran + 1 end })
s:set("physWalkSpeed", 20) -- (any setting: looked at again)
M.steps(10)
check(ran >= 10 and not E.atRest(), "a plugin with work in every Idle frame and no rests() keeps it awake")
E.plugins:remove("zz")
check(rests(), "taken out: rests")
finish()
