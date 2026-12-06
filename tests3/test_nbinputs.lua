-- ================================================================================================
-- TASpectrum, NohBoard: the inputs NohBoard can show that weren't recorded before get ids of their own,
-- appended after RMB (97) so old runs read the same: the middle mouse button 98, then Pause, Num Lock,
-- Scroll Lock, the two Windows keys and Print Screen. They are recorded like any key but never replayed
-- (pressing them would open the Start menu, take a screenshot...). Every id has its Windows key code for
-- NohBoard's layouts (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Inputs = __T3("world/inputs")
local function kid(kc) return Inputs.idOf(M.input(Enum.UserInputType.Keyboard, kc)) end

section("the ids")
eq(Inputs.ID_M3, 98, "middle mouse button 98")
eq(Inputs.idOf(M.input(Enum.UserInputType.MouseButton3)), 98, "MouseButton3 -> 98")
local NEW = { { "Pause", 99, 0x13 }, { "NumLock", 100, 0x90 }, { "ScrollLock", 101, 0x91 }, { "LeftSuper", 102, 0x5B },
	{ "RightSuper", 103, 0x5C }, { "Print", 104, 0x2C } }
for _, k in ipairs(NEW) do
	eq(kid(Enum.KeyCode[k[1]]), k[2], k[1] .. " -> " .. k[2])
	eq(Inputs.VK[k[2]], k[3], k[1] .. "'s Windows key code")
end
eq(kid(Enum.KeyCode.A), 1, "old ids unchanged: A 1")
eq(kid(Enum.KeyCode.Z), 26, "Z 26")
eq(Inputs.VK[1], 0x41, "A's Windows key code")
eq(Inputs.VK[96], nil, "LMB has no key code")

section("recorded, never replayed")
E.modes:request("create")
M.steps(2)
E.modes:request("unpause")
M.steps(2)
M.mouseDown(3, false)
M.pressKey(Enum.KeyCode.LeftSuper)
M.steps(2)
M.mouseUp(3, false)
M.releaseKey(Enum.KeyCode.LeftSuper)
M.steps(2)
E.modes:request("pause")
M.steps(2)
local tl, seen = E.tl, {}
for i = 1, tl:count() do
	local ev = tl:getList("Input", i)
	if ev then for _, e in ipairs(ev) do seen[e] = true end end
end
check(seen[98] and seen[-98], "middle button pressed and released")
check(seen[102] and seen[-102], "left Windows key pressed and released")
M.inputLog = {}
E.modes:request("test")
M.steps(tl:count() + 5)
local sent = false
for _, e in ipairs(M.inputLog) do
	if e[2] == 0x5B or e[1] == "mouse3press" then sent = true end
end
eq(sent, false, "nothing sent for them in Test")
finish()
