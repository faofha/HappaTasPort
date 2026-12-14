-- needs: ui
-- ================================================================================================
-- TASpectrum 3.21: four more Physics values: Jump Height (held = the humanoid uses JumpHeight; Jump Power held too
-- wins), Elasticity (the body's bounciness, with friction / density), Massless and Platform Stand (switches). Held
-- every frame like the others, the game's own put back when let go, shown live in both tabs, saved in the run
-- (headless mock)
-- ================================================================================================
M.clockStep = 0
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Settings = __T3("engine/settings")
local P = __T3("world/physics")
local s = E.settings
local function hum() return E.char.hum end
local function steps(n) for _ = 1, n do M.step(1 / 60) end end
local function parts()
	local t = {}
	for _, d in ipairs(E.char.model:GetDescendants()) do if d:IsA("BasePart") then t[#t + 1] = d end end
	return t
end

section("the rows")
local NEW = { { "physJumpHeight", 7.2, "Jump Height", "number" }, { "physElasticity", 0.5, "Elasticity", "number" },
	{ "physMassless", 0, "Massless", "toggle" }, { "physPlatformStand", 0, "Platform Stand", "toggle" } }
for _, d in ipairs(NEW) do
	local on, val = Settings.byKey[d[1] .. "On"], Settings.byKey[d[1]]
	check(on ~= nil and on.physics == true and on.switchFor == d[1], d[1] .. "On: its hold switch")
	check(val ~= nil and val.physics == true and val.onKey == d[1] .. "On", d[1] .. ": a Physics value")
	eq(val and val.name, d[3], d[1] .. " is called " .. d[3])
	eq(val and val.kind, d[4], d[1] .. " is a " .. d[4])
	eq(s:get(d[1] .. "On"), 0, d[1] .. " not held by default")
	eq(s:get(d[1]), d[2], d[1] .. " default " .. d[2])
	check(val and #val.desc <= 90, d[1] .. " has a short description")
end
local order = {}
for _, def in ipairs(Settings.SCHEMA) do if def.physics and not def.switchFor then order[#order + 1] = def.key end end
eq(table.concat(order, ","), "physWalkSpeed,physJumpPower,physJumpHeight,physGravity,physHipHeight,physMaxSlope,physAutoRotate,"
	.. "physFriction,physElasticity,physDensity,physMassless,physPlatformStand", "in the tab's order")

section("the character's own values")
eq(P.live(E, "physJumpHeight"), 7.2, "Jump Height 7.2")
eq(P.live(E, "physElasticity"), 0.5, "Elasticity 0.5 (Plastic's)")
eq(P.live(E, "physMassless"), 0, "Massless off")
eq(P.live(E, "physPlatformStand"), 0, "Platform Stand off")

section("Jump Height: held = the humanoid jumps by height")
s:set("physJumpHeight", 20); s:set("physJumpHeightOn", 1)
steps(2)
eq(hum().JumpHeight, 20, "jump height 20")
eq(hum().UseJumpPower, false, "and it uses JumpHeight")
hum().JumpHeight = 3 -- (a game write)
steps(1)
eq(hum().JumpHeight, 20, "a game write is undone the next frame")
s:set("physJumpPower", 80); s:set("physJumpPowerOn", 1)
steps(2)
eq(hum().UseJumpPower, true, "Jump Power held too: Jump Power wins")
eq(hum().JumpPower, 80, "at 80")
s:set("physJumpPowerOn", 0)
steps(2)
eq(hum().UseJumpPower, false, "Jump Power let go: JumpHeight again")
s:set("physJumpHeightOn", 0)
steps(2)
eq(hum().UseJumpPower, true, "let go: the game's own UseJumpPower")
eq(hum().JumpHeight, 3, "and its own jump height (the 3 it wrote)")
hum().JumpHeight = 7.2

section("Elasticity: the body's bounciness")
s:set("physElasticity", 0.9); s:set("physElasticityOn", 1)
steps(2)
local bad = 0
for _, p in ipairs(parts()) do
	local pp = p.CustomPhysicalProperties
	if not (pp and math.abs(pp.Elasticity - 0.9) < 1e-6 and math.abs(pp.Density - 0.7) < 1e-6 and math.abs(pp.Friction - 0.3) < 1e-6) then bad = bad + 1 end
end
eq(bad, 0, "every part: elasticity 0.9, Plastic's density and friction")
eq(P.live(E, "physElasticity"), 0.9, "shown as 0.9")
s:set("physFriction", 1.5); s:set("physFrictionOn", 1)
steps(2)
local pp = E.char.model:FindFirstChild("Torso").CustomPhysicalProperties
check(pp and math.abs(pp.Elasticity - 0.9) < 1e-6 and math.abs(pp.Friction - 1.5) < 1e-6, "with friction 1.5 held too: both")
s:set("physElasticityOn", 0); s:set("physFrictionOn", 0)
steps(2)
eq(E.char.model:FindFirstChild("Torso").CustomPhysicalProperties, nil, "let go: the body's own properties back")

section("Massless")
s:set("physMassless", 1); s:set("physMasslessOn", 1)
steps(2)
bad = 0
for _, p in ipairs(parts()) do if p.Massless ~= true then bad = bad + 1 end end
eq(bad, 0, "every part massless")
eq(P.live(E, "physMassless"), 1, "shown on")
E.char.model:FindFirstChild("Torso").Massless = false
steps(1)
eq(E.char.model:FindFirstChild("Torso").Massless, true, "a game write is undone")
s:set("physMasslessOn", 0)
steps(2)
bad = 0
for _, p in ipairs(parts()) do if p.Massless ~= false then bad = bad + 1 end end
eq(bad, 0, "let go: every part's own (not massless)")
-- (let go while elasticity stays held; a part the game makes massless while held keeps that)
local head = E.char.model:FindFirstChild("Head")
s:set("physElasticity", 0.9); s:set("physElasticityOn", 1)
s:set("physMassless", 0); s:set("physMasslessOn", 1)
steps(2)
head.Massless = true -- (the game, while held off)
steps(1)
eq(head.Massless, false, "held off: undone")
s:set("physMasslessOn", 0)
steps(2)
eq(head.Massless, true, "let go: the game's last write (massless) stays")
local tp = E.char.model:FindFirstChild("Torso").CustomPhysicalProperties
check(tp and math.abs(tp.Elasticity - 0.9) < 1e-6, "elasticity still held")
head.Massless = false
s:set("physElasticityOn", 0)
steps(2)

section("Platform Stand")
s:set("physPlatformStand", 1); s:set("physPlatformStandOn", 1)
steps(2)
eq(hum().PlatformStand, true, "platform standing")
hum().PlatformStand = false
steps(1)
eq(hum().PlatformStand, true, "held")
s:set("physPlatformStandOn", 0)
steps(2)
eq(hum().PlatformStand, false, "let go: standing")

section("in the run")
local tl = E.tl
local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
local function click()
	local UIS = M.services.UserInputService
	UIS.InputBegan:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.Begin), false)
	UIS.InputEnded:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.End), false)
end
key(Enum.KeyCode.Two); steps(3)
click(); steps(5)
s:set("physJumpHeight", 12); s:set("physJumpHeightOn", 1)
s:set("physElasticity", 0.8); s:set("physElasticityOn", 1)
s:set("physMassless", 1); s:set("physMasslessOn", 1)
s:set("physPlatformStand", 1); s:set("physPlatformStandOn", 1)
steps(5)
click(); steps(2)
local last = P.at(tl, tl:count())
check(last ~= nil, "an entry")
eq(last and last.jh, 12, "jump height 12")
eq(last and last.el, 0.8, "elasticity 0.8")
eq(last and last.ml, 1, "massless")
eq(last and last.pst, 1, "platform stand")
E.physics:reset()
steps(2)
eq(hum().PlatformStand, false, "Reset: standing")
eq(hum().UseJumpPower, true, "Reset: the game's UseJumpPower")

section("both tabs show them")
s:set("interface", "Tasability")
steps(2)
local cp = E.ui.compact
cp:showTab("physics")
steps(2)
local rows = cp.physicsPage.rows
eq(rows.physJumpHeight and rows.physJumpHeight.part.box.Text, "7.2", "Tasability: Jump Height 7.2")
eq(rows.physElasticity and rows.physElasticity.part.box.Text, "0.5", "Elasticity 0.5")
eq(rows.physMassless and rows.physMassless.part.value, false, "Massless: a checkbox, unticked")
eq(rows.physPlatformStand and rows.physPlatformStand.part.value, false, "Platform Stand: a checkbox, unticked")
s:set("interface", "HappaTAS")
steps(2)
local c = E.ui.classic
c.menu.Visible = true
c.byPath["MainMenu.PhysicsToggle"].MouseButton1Click:Fire()
steps(1)
local cr = c.physicsRows
eq(cr.physJumpHeight and cr.physJumpHeight.input.Text, "7.2", "HappaTAS: Jump Height 7.2")
eq(cr.physMassless and cr.physMassless.on, false, "Massless: a switch, off")
eq(cr.physPlatformStand and cr.physPlatformStand.on, false, "Platform Stand: a switch, off")
cr.physMassless.switch.MouseButton1Click:Fire()
steps(2)
eq(s:get("physMasslessOn"), 1, "a click holds Massless")
eq(E.char.model:FindFirstChild("Torso").Massless, true, "the body is massless")
finish()
