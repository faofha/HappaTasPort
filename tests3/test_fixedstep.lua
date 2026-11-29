-- ================================================================================================
-- HappaTAS 3: Frame Step and Roblox's physics stepping (world/time/control.lua).
-- Live (2026-11-29, truss practice game, 240 FPS): with Workspace.PhysicsSteppingMethod Default (adaptive),
-- Roblox steps a character walking on the floor two physics steps at a time (its position moves on every 2nd
-- step at 1x). Frame Step holds single steps, so a frame with 2 steps right after a held one moved 3 steps'
-- worth: walking at 0.5x covered 19.4 studs per game second instead of 16 (0.25x 16.4, 0.1x 17.8). With Fixed
-- stepping every step moves the character, and the same hold gave exactly 16.
--   * while Frame Step is on, Workspace.PhysicsSteppingMethod is Fixed (sethiddenproperty)
--   * off again (1x, speed hack off, Unload): the game's own value comes back
--   * a value the game wrote while Frame Step was on is kept
--   * without gethiddenproperty / sethiddenproperty nothing breaks
-- (headless mock, not a real game: the mock's physics has no adaptive stepping)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__HappaTAS3_T.engine
local s = E.settings
local guard = 0
while not (E.char.hrp and E.char.hum and E.char:loaded()) and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local function steps(n) for _ = 1, n do M.step(1 / 240) end end
local function method() return M.hidden[workspace].PhysicsSteppingMethod end
local FIXED, DEFAULT, ADAPTIVE = Enum.PhysicsSteppingMethod.Fixed, Enum.PhysicsSteppingMethod.Default, Enum.PhysicsSteppingMethod.Adaptive

s:set("speedHackModes", "Idle,Create")
s:set("speedHack", 0)
s:set("speedHackSpeed", 0.5)
steps(10)

section("1x: the game's stepping is left alone")
eq(method(), DEFAULT, "Default without the speed hack")
eq(#M.hiddenLog, 0, "nothing written")

section("Frame Step on: Fixed")
s:set("speedHack", 1)
steps(10)
check(E.time:stepping(), "Frame Step is on (0.5x in Idle)")
eq(method(), FIXED, "Fixed while Frame Step is on")

section("off again: the game's value back")
s:set("speedHack", 0)
steps(10)
check(not E.time:stepping(), "Frame Step off")
eq(method(), DEFAULT, "Default again")

section("speed 1: no Frame Step, nothing changed")
s:set("speedHack", 1)
s:set("speedHackSpeed", 1)
steps(10)
eq(method(), DEFAULT, "Default at 1x")
s:set("speedHackSpeed", 0.5)
steps(10)
eq(method(), FIXED, "Fixed at 0.5x")
s:set("speedHack", 0)
steps(10)

section("the game's own value comes back, not Default")
M.hidden[workspace].PhysicsSteppingMethod = ADAPTIVE
s:set("speedHack", 1)
steps(10)
eq(method(), FIXED, "Fixed while on")
s:set("speedHack", 0)
steps(10)
eq(method(), ADAPTIVE, "Adaptive back")

section("a value written while Frame Step was on is kept")
M.hidden[workspace].PhysicsSteppingMethod = DEFAULT
s:set("speedHack", 1)
steps(10)
M.hidden[workspace].PhysicsSteppingMethod = ADAPTIVE
steps(10)
s:set("speedHack", 0)
steps(10)
eq(method(), ADAPTIVE, "the game's write kept")
M.hidden[workspace].PhysicsSteppingMethod = DEFAULT

section("Unload while Frame Step is on")
s:set("speedHack", 1)
steps(10)
eq(method(), FIXED, "Fixed before Unload")
getgenv().__HappaTAS3.Unload()
steps(5)
eq(method(), DEFAULT, "Default after Unload")

section("no hidden property functions")
M.noHidden = true -- (the saved settings start the next run with the speed hack on)
check(boot(30), "boots again")
E = getgenv().__HappaTAS3_T.engine
s = E.settings
guard = 0
while not (E.char.hrp and E.char.hum and E.char:loaded()) and guard < 200 do M.step(1 / 60); guard = guard + 1 end
s:set("speedHackModes", "Idle,Create")
s:set("speedHackSpeed", 0.5)
s:set("speedHack", 1)
local ok = pcall(steps, 20)
check(ok, "frames run")
check(E.time:stepping(), "Frame Step still on")
s:set("speedHack", 0)
steps(5)
M.noHidden = false
eq(method(), DEFAULT, "untouched")

finish()
