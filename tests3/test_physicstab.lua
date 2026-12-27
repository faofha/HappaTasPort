-- needs: ui
-- ================================================================================================
-- TASpectrum V3.16 / 3.18 / 3.20: the Physics tab in both interfaces: Tasability's PHYSICS tab next to SETTINGS and
-- HappaTAS's Physics tab next to Settings, a value box per character value and a reset. 3.20: a box that isn't held
-- shows the character's own value right now (Jump Power 60 in the game shows 60) and follows it every frame while the
-- tab is open; a value typed = held, empty = let go; the names have no "Value"; Auto Rotate is a switch (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local hum = E.char.hum
local PHYS, BOXES = {}, {}
for _, def in ipairs(Settings.SCHEMA) do
	if def.physics then PHYS[#PHYS + 1] = def end
	if def.physics and not def.switchFor then BOXES[#BOXES + 1] = def end
end
eq(#PHYS, 24, "24 Physics settings in the schema")
eq(#BOXES, 12, "12 of them are shown: one per value")
for _, def in ipairs(BOXES) do check(def.onKey and Settings.byKey[def.onKey], def.key .. " is held by " .. tostring(def.onKey)) end

section("the names: no \"Value\" (3.20)")
do
	local want = { physWalkSpeed = "Walk Speed", physJumpPower = "Jump Power", physGravity = "Gravity", physHipHeight = "Hip Height",
		physMaxSlope = "Max Slope Angle", physAutoRotate = "Auto Rotate", physFriction = "Friction", physDensity = "Density",
		physJumpHeight = "Jump Height", physElasticity = "Elasticity", physMassless = "Massless", physPlatformStand = "Platform Stand" }
	for _, def in ipairs(BOXES) do eq(def.name, want[def.key], def.key .. " is called " .. tostring(want[def.key])) end
	eq(Settings.byKey.physAutoRotate.kind, "toggle", "Auto Rotate is on / off")
end

section("the box: the game's value while it isn't held, a value typed = held (3.20)")
do
	local ws, g, ar = Settings.byKey.physWalkSpeed, Settings.byKey.physGravity, Settings.byKey.physAutoRotate
	eq(Settings.boxText(s, ws), "", "no character: an empty box")
	eq(Settings.boxText(s, ws, 16), "16", "not held: the character's 16")
	eq(Settings.boxText(s, g, 196.19999694824), "196.2", "gravity as Roblox reads it back (a 32-bit float): 196.2")
	eq(Settings.boxText(s, ar, 1), "On", "Auto Rotate on")
	check(Settings.setBox(s, ws, "16", "16"), "leaving the box as it was")
	eq(s:get("physWalkSpeedOn"), 0, "holds nothing")
	check(Settings.setBox(s, ws, " 40 ", "16"), "typing 40")
	eq(s:get("physWalkSpeedOn"), 1, "holds it")
	eq(s:get("physWalkSpeed"), 40, "at 40")
	eq(Settings.boxText(s, ws, 16), "40", "the box shows 40, not the game's 16")
	check(not Settings.setBox(s, ws, "fast", "40"), "not a number: refused")
	eq(s:get("physWalkSpeed"), 40, "nothing changed")
	check(Settings.setBox(s, ws, "", "40"), "emptying the box")
	eq(s:get("physWalkSpeedOn"), 0, "lets it go")
	eq(Settings.boxText(s, ws, 16), "16", "the game's 16 again")
	check(Settings.setBox(s, ar, "off"), "Auto Rotate: off")
	eq(s:get("physAutoRotateOn"), 1, "held")
	eq(s:get("physAutoRotate"), 0, "off")
	eq(Settings.boxText(s, ar, 1), "Off", "shows Off")
	Settings.setBox(s, ar, "")
	eq(s:get("physAutoRotateOn"), 0, "empty: let go")
end

section("Tasability: a PHYSICS tab next to SETTINGS")
s:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
local Compact = __T3("ui/compact/compact")
eq(Compact.TABS[3], "physics", "the third tab")
eq(Compact.TABS[2], "settings", "after SETTINGS")
check(cp.tabs.physics ~= nil and cp.pages.physics ~= nil, "its tab button and page")
eq(cp.tabs.physics and cp.tabs.physics.label.Text, "PHYSICS", "labelled PHYSICS")
cp:showTab("physics")
M.steps(2)
eq(cp.pages.physics.Visible, true, "the page shows")
local page = cp.physicsPage
check(page ~= nil, "the physics page")
local missing = {}
for _, def in ipairs(BOXES) do
	local r = page and page.rows[def.key]
	if not (r and (r.part.box or (def.kind == "toggle" and r.part.tick))) then missing[#missing + 1] = def.key end
end
eq(#missing, 0, "a box per value, a checkbox for Auto Rotate (" .. table.concat(missing, ", ") .. ")")
check(page and page.rows.physWalkSpeedOn == nil, "no switches to hold")
check(page and page.rows.speedHack == nil, "no other setting")
check(cp.settingsPage.rows.physWalkSpeed == nil, "the SETTINGS page has none of them")
local wsBox = page.rows.physWalkSpeed.part.box
local jpBox = page.rows.physJumpPower.part.box
local gBox = page.rows.physGravity.part.box
eq(wsBox.Text, "16", "Walk Speed: the character's 16")
eq(jpBox.Text, "50", "Jump Power: the character's 50")
eq(gBox.Text, "196.2", "Gravity: the world's 196.2")
eq(page.rows.physWalkSpeed.part.label.Text, "Walk Speed", "labelled Walk Speed")
hum.JumpPower = 60
M.steps(1)
eq(jpBox.Text, "60", "the game sets Jump Power 60: the box shows 60 the next frame, the tab still open")
eq(s:get("physJumpPowerOn"), 0, "and nothing is held")
-- (leaving a box as it was holds nothing)
wsBox:CaptureFocus()
M.steps(1)
hum.WalkSpeed = 5
M.steps(1)
eq(wsBox.Text, "16", "a box being typed in isn't written over")
wsBox:ReleaseFocus()
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "left as it was: nothing held")
eq(wsBox.Text, "5", "then the game's 5")
hum.WalkSpeed = 16
M.steps(1)
wsBox.Text = "33"
wsBox.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 1, "typing 33 holds it")
eq(s:get("physWalkSpeed"), 33, "at 33")
eq(hum.WalkSpeed, 33, "and the character walks at it")
eq(wsBox.Text, "33", "the box shows 33")
s:set("physWalkSpeed", 20)
M.steps(1)
eq(wsBox.Text, "20", "the box follows the setting")
-- Auto Rotate: a checkbox showing the character's, a click holds the other
local arBox = page.rows.physAutoRotate.part
eq(arBox.value, true, "Auto Rotate: ticked (the character's on)")
hum.AutoRotate = false
M.steps(1)
eq(arBox.value, false, "the game turns it off: unticked the next frame")
eq(s:get("physAutoRotateOn"), 0, "nothing held")
hum.AutoRotate = true
M.steps(1)
UIH.click(arBox.gui)
M.steps(1)
eq(s:get("physAutoRotateOn"), 1, "a click holds it")
eq(s:get("physAutoRotate"), 0, "off")
eq(hum.AutoRotate, false, "the character's Auto Rotate is off")
eq(arBox.value, false, "unticked")
check(page.rows.glideManipulation ~= nil and page.rows.glideChance ~= nil, "the glide's rows are on this page (3.5)")
eq(cp.settingsPage.rows.glideManipulation, nil, "and not in SETTINGS")
local sec = page.sections.Physics
check(sec and sec.reset ~= nil, "a RESET for the section")
UIH.click(sec.reset.gui)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "RESET lets every value go")
eq(s:get("physAutoRotateOn"), 0, "Auto Rotate too")
eq(hum.WalkSpeed, 16, "the game's walk speed again")
eq(wsBox.Text, "16", "the box shows it")
eq(arBox.value, true, "Auto Rotate ticked again (the game's)")
wsBox.Text = "25"
wsBox.FocusLost:Fire(true)
M.steps(1)
wsBox.Text = ""
wsBox.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "emptying the box lets it go")
eq(hum.WalkSpeed, 16, "the game's walk speed")
eq(wsBox.Text, "16", "the box shows it")
hum.JumpPower = 50

section("HappaTAS: a Physics tab next to Settings")
s:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
local b = c.byPath
check(b["MainMenu.PhysicsToggle"] ~= nil and b["MainMenu.PhysicsFrame"] ~= nil, "its button and frame")
eq(b["MainMenu.PhysicsToggle"].Text, "Physics", "labelled Physics")
check(b["MainMenu.PhysicsToggle"].Position.X.Scale > b["MainMenu.SettingsToggle"].Position.X.Scale
	and b["MainMenu.PhysicsToggle"].Position.X.Scale < b["MainMenu.SavesToggle"].Position.X.Scale, "between Settings and Saves")
c.menu.Visible = true
b["MainMenu.PhysicsToggle"].MouseButton1Click:Fire()
M.steps(1)
eq(b["MainMenu.PhysicsFrame"].Visible, true, "a click shows it")
eq(b["MainMenu.SettingsFrame"].Visible, false, "and hides Settings")
local rows = c.physicsRows
missing = {}
for _, def in ipairs(BOXES) do
	local r = rows and rows[def.key]
	if not (r and (r.input or (def.kind == "toggle" and r.switch))) then missing[#missing + 1] = def.key end
end
eq(#missing, 0, "a box per value, a switch for Auto Rotate (" .. table.concat(missing, ", ") .. ")")
check(rows.physGravityOn == nil, "no switches to hold")
check(c.settingsRows.physWalkSpeedOn == nil and c.settingsRows.physWalkSpeed == nil, "the Settings tab has none of them")
eq(rows.physWalkSpeed.label.Text, "Walk Speed", "labelled Walk Speed")
eq(rows.physGravity.input.Text, "196.2", "Gravity: the world's 196.2")
workspace.Gravity = 100
M.steps(1)
eq(rows.physGravity.input.Text, "100", "the game sets gravity 100: shown the next frame")
local gIn = rows.physGravity.input
gIn:CaptureFocus()
M.steps(1)
workspace.Gravity = 120
M.steps(1)
eq(gIn.Text, "100", "a box being typed in isn't written over")
gIn:ReleaseFocus()
M.steps(1)
eq(s:get("physGravityOn"), 0, "left as it was: nothing held")
eq(gIn.Text, "120", "then the world's 120")
workspace.Gravity = 100
M.steps(1)
rows.physGravity.input.Text = "80"
rows.physGravity.input.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physGravityOn"), 1, "typing 80 holds it")
eq(s:get("physGravity"), 80, "at 80")
eq(workspace.Gravity, 80, "the world's gravity is 80")
eq(rows.physGravity.input.Text, "80", "the box shows 80")
local ar = rows.physAutoRotate
eq(ar.on, true, "Auto Rotate: the switch is on (the character's)")
ar.switch.MouseButton1Click:Fire()
M.steps(1)
eq(s:get("physAutoRotateOn"), 1, "a click holds it")
eq(hum.AutoRotate, false, "off")
eq(ar.on, false, "the switch is off")
local reset = b["MainMenu.PhysicsFrame.Reset"]
check(reset ~= nil and reset:IsA("TextButton"), "a Reset button")
reset.MouseButton1Click:Fire()
M.steps(1)
eq(s:get("physGravityOn"), 0, "Reset lets every value go")
eq(workspace.Gravity, 100, "the game's gravity again (the 100 it set)")
eq(rows.physGravity.input.Text, "100", "the box shows it")
eq(hum.AutoRotate, true, "the game's Auto Rotate again")
eq(ar.on, true, "the switch is on again")
workspace.Gravity = 196.2
hum.WalkSpeed = 24
M.steps(1)
eq(rows.physWalkSpeed.input.Text, "24", "the game's walk speed 24")
b["MainMenu.SettingsToggle"].MouseButton1Click:Fire()
M.steps(1)
hum.WalkSpeed = 16
M.steps(1)
b["MainMenu.PhysicsToggle"].MouseButton1Click:Fire()
M.steps(1)
eq(rows.physWalkSpeed.input.Text, "16", "back on the tab: the value now")
finish()
