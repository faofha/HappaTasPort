-- ================================================================================================
-- TASpectrum: the Physics tab's engine side (world/physics): the settings rows, holding the values in use every
-- frame and putting the game's own back, and the values in the run (a Phys entry on the frames they change).
-- (headless mock: the humanoid's values are plain properties; no real physics)
-- ================================================================================================
M.clockStep = 0
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Settings = __T3("engine/settings")
local s = E.settings

section("the rows: section Physics, a switch and a value each, all off")
local DEF = { { "physWalkSpeed", 16 }, { "physJumpPower", 50 }, { "physGravity", 196.2 }, { "physHipHeight", 2 },
	{ "physMaxSlope", 89 }, { "physAutoRotate", 1 }, { "physFriction", 0.3 }, { "physDensity", 0.7 } }
for _, d in ipairs(DEF) do
	local on, val = Settings.byKey[d[1] .. "On"], Settings.byKey[d[1]]
	check(on ~= nil and on.section == "Physics" and on.physics == true, d[1] .. "On: a Physics row")
	check(val ~= nil and val.section == "Physics" and val.physics == true, d[1] .. ": a Physics row")
	eq(s:get(d[1] .. "On"), 0, d[1] .. " off by default")
	eq(s:get(d[1]), d[2], d[1] .. " default " .. d[2])
end
eq(Settings.byKey.physWalkSpeedOn.name, "Walk Speed", "the switch reads Walk Speed")
local TSettings = __T3("ui/compact/settings")
check(not TSettings.shown(Settings.byKey.physWalkSpeed), "not on the Tasability SETTINGS page")
local SR = __T3("ui/classic/settingsrows")
check(SR.shownHere and not SR.shownHere(Settings.byKey.physWalkSpeed), "not in HappaTAS's Settings tab")
local function hum() return E.char.hum end
local function steps(n) for _ = 1, n do M.step(1 / 60) end end
local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
local function click()
	local UIS = M.services.UserInputService
	UIS.InputBegan:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.Begin), false)
	UIS.InputEnded:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.End), false)
end

section("held: a switch on holds the value every frame, a game write can't change it")
s:set("physWalkSpeed", 40); s:set("physWalkSpeedOn", 1)
steps(2)
eq(hum().WalkSpeed, 40, "walk speed 40")
hum().WalkSpeed = 25 -- (a booster)
steps(1)
eq(hum().WalkSpeed, 40, "the booster's write is undone the next frame")
s:set("physGravity", 50); s:set("physGravityOn", 1)
s:set("physJumpPower", 80); s:set("physJumpPowerOn", 1)
hum().UseJumpPower = false
s:set("physHipHeight", 3); s:set("physHipHeightOn", 1)
s:set("physMaxSlope", 30); s:set("physMaxSlopeOn", 1)
s:set("physAutoRotate", 0); s:set("physAutoRotateOn", 1)
s:set("physFriction", 1.5); s:set("physFrictionOn", 1)
s:set("physDensity", 5); s:set("physDensityOn", 1)
steps(2)
eq(workspace.Gravity, 50, "gravity 50")
eq(hum().JumpPower, 80, "jump power 80")
eq(hum().UseJumpPower, true, "and it uses JumpPower")
eq(hum().HipHeight, 3, "hip height 3")
eq(hum().MaxSlopeAngle, 30, "max slope 30")
eq(hum().AutoRotate, false, "auto rotate off")
local torso = E.char.model:FindFirstChild("Torso")
local cpp = torso.CustomPhysicalProperties
check(cpp ~= nil and math.abs(cpp.Friction - 1.5) < 1e-6 and math.abs(cpp.Density - 5) < 1e-6, "the body's friction 1.5 and density 5")

section("off: the game's own value back, and a later game write stays")
s:set("physWalkSpeedOn", 0)
steps(1)
eq(hum().WalkSpeed, 25, "walk speed back to the game's (the booster's 25)")
hum().WalkSpeed = 30
steps(2)
eq(hum().WalkSpeed, 30, "a game write while off stays")

section("respawn: the new character gets the held values")
local old = M.player.Character
old:Destroy()
local ch = M.makeCharacter(Vector3.new(5, 3, 0))
M.player.CharacterAdded:Fire(ch)
steps(3)
eq(hum().JumpPower, 80, "jump power held on the new humanoid")
eq(hum().HipHeight, 3, "hip height too")
s:set("physHipHeightOn", 0)
steps(1)
eq(hum().HipHeight, 0, "off: the new humanoid's own hip height (not the old one's)")

section("a script writing every Heartbeat: Roblox still sees the held value (live, 3.16)")
do
	local RS = M.services.RunService
	s:set("physWalkSpeed", 40); s:set("physWalkSpeedOn", 1)
	local writer = RS.Heartbeat:Connect(function() hum().WalkSpeed = 25 end)
	local seen = {}
	M.afterPreAnimation = function() seen[#seen + 1] = hum().WalkSpeed end
	steps(5)
	M.afterPreAnimation = nil
	writer:Disconnect()
	local bad = 0
	for i = 2, #seen do if seen[i] ~= 40 then bad = bad + 1 end end
	check(#seen >= 3, "the humanoid was worked out (" .. #seen .. ")")
	eq(bad, 0, "40 every time it is worked out")
	s:set("physWalkSpeedOn", 0); steps(1)
	eq(hum().WalkSpeed, 25, "off: the script's last value stays")
	hum().WalkSpeed = 16
end

section("Reset: every switch off, the game's values back")
E.physics:reset()
steps(1)
for _, d in ipairs(DEF) do eq(s:get(d[1] .. "On"), 0, d[1] .. " off") end
eq(workspace.Gravity, 196.2, "gravity back")
eq(hum().JumpPower, 50, "jump power back")
eq(hum().AutoRotate, true, "auto rotate back")
eq(ch:FindFirstChild("Torso").CustomPhysicalProperties, nil, "the body's own physical properties back")

section("in the run: an entry on the frames the values change")
local tl = E.tl
key(Enum.KeyCode.Two); steps(3)
click(); steps(10)
s:set("physWalkSpeed", 60); s:set("physWalkSpeedOn", 1)
steps(10)
s:set("physGravity", 100); s:set("physGravityOn", 1)
steps(10)
click(); steps(2)
local n = tl:count()
local entries = {}
for i = 1, n do if tl:getList("Phys", i) ~= nil then entries[#entries + 1] = i end end
eq(#entries, 2, "two entries (" .. table.concat(entries, ",") .. ")")
local P = __T3("world/physics")
local a, b = entries[1], entries[2]
eq(P.at(tl, a - 1), nil, "before the first: none")
eq(P.at(tl, a).ws, 60, "the first: walk speed 60")
eq(P.at(tl, b).g, 100, "the second: gravity 100 as well")
eq(P.at(tl, b).ws, 60, "and walk speed 60")

section("paused on a frame: its values are held and the tab shows them")
E.modes:seek(a + 2); steps(2)
eq(s:get("physGravityOn"), 0, "gravity off on that frame")
eq(workspace.Gravity, 196.2, "the game's gravity")
eq(hum().WalkSpeed, 60, "walk speed 60")
E.modes:seek(a - 3); steps(2)
eq(s:get("physWalkSpeedOn"), 0, "before any change: all off")
eq(hum().WalkSpeed, 16, "the game's walk speed")
E.modes:seek(b + 1); steps(2)
eq(workspace.Gravity, 100, "back on a later frame: gravity 100")
click(); steps(5) -- (unpause there: recording goes on with them)
eq(workspace.Gravity, 100, "recording goes on with gravity 100")
click(); steps(2)

section("Test: the run's values frame by frame")
s:set("physGravityOn", 0); s:set("physWalkSpeedOn", 0)
key(Enum.KeyCode.Three)
local seen = {}
for _ = 1, n + 20 do
	steps(1)
	if E.mode == 3 and E.frame then seen[E.frame] = { workspace.Gravity, hum().WalkSpeed } end
end
check(seen[a - 2] and seen[a - 2][2] == 16, "before the first change: walk speed 16")
check(seen[b + 2] and seen[b + 2][1] == 100 and seen[b + 2][2] == 60, "after the second: gravity 100, walk speed 60")
key(Enum.KeyCode.One); steps(3)
eq(workspace.Gravity, 196.2, "Idle after Test: the tab's values (off)")

section("save and load keep the entries")
local okS
M.resume(coroutine.create(function() okS = E.persist:save("phys") end))
local g = 0
while okS == nil and g < 300 do steps(1); g = g + 1 end
check(okS, "saved")
steps(5)
E.modes:setRun({}); steps(2)
local okL
M.resume(coroutine.create(function() okL = E.persist:load("phys.tas") end))
g = 0
while okL == nil and g < 300 do steps(1); g = g + 1 end
steps(10)
check(okL, "loaded")
local e2 = {}
for i = 1, tl:count() do if tl:getList("Phys", i) ~= nil then e2[#e2 + 1] = i end end
eq(table.concat(e2, ","), table.concat(entries, ","), "the same entry frames")
eq(P.at(tl, b) and P.at(tl, b).g, 100, "gravity 100 after loading")

section("merge: the values at each join are kept")
key(Enum.KeyCode.One); steps(3)
E.physics:reset(); steps(1)
local function deep(t)
	if type(t) ~= "table" then return t end
	local c = {}
	for k, v in pairs(t) do c[k] = deep(v) end
	return c
end
local runA = tl:toV2All()
local runB = deep(runA)
local endA = runA[#runA].Cframe
for i, fr in ipairs(runB) do fr.Phys = nil; fr.Cframe[1] = endA[1] + 0.05 + i * 0.01; fr.Cframe[2] = endA[2]; fr.Cframe[3] = endA[3] end
check(E.mergeRun:startMerge(deep(runB), "after"), "merge started")
steps(2)
eq(s:get("physWalkSpeedOn"), 1, "the start (run A's last frame) has run A's walk speed")
eq(s:get("physGravityOn"), 1, "and its gravity")
click()
for _ = 1, 4 do E.char.hrp.AssemblyLinearVelocity = Vector3.zero; steps(1) end
click(); steps(2)
E.mergeCanComplete = true
E.mergeRun:finishMerge()
steps(2)
local firstB = tl:count() - #runB + 1
local mid = P.at(tl, firstB - 1)
eq(mid and mid.ws, 60, "the merged frames keep walk speed 60")
eq(P.at(tl, firstB), nil, "run B's frames: none on (as recorded)")
eq(P.at(tl, tl:count()), nil, "to its end")

section("Unload: the game's values back")
s:set("physGravity", 300); s:set("physGravityOn", 1); s:set("physWalkSpeedOn", 1)
-- (Auto Rotate held on through a Test: Test's own AutoRotate off is not the game's value; live, Unload left it off)
s:set("physAutoRotate", 1); s:set("physAutoRotateOn", 1)
steps(2)
E.modes:setRun({}); steps(2)
key(Enum.KeyCode.Two); steps(3)
click(); steps(10) -- (a run recorded with it held: its frames hold it in Test too)
click(); steps(2)
key(Enum.KeyCode.Three); steps(5)
key(Enum.KeyCode.One); steps(3)
eq(hum().AutoRotate, true, "auto rotate on in Idle after Test")
steps(2)
eq(workspace.Gravity, 300, "held 300")
getgenv().__TASpectrum.Unload()
steps(3)
eq(workspace.Gravity, 196.2, "gravity back after Unload")
eq(hum() and hum().WalkSpeed or M.player.Character.Humanoid.WalkSpeed, 16, "walk speed back")
eq(M.player.Character.Humanoid.AutoRotate, true, "auto rotate back on after Unload (a Test in between)")
finish()
