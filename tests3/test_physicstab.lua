-- needs: ui
-- ================================================================================================
-- TASpectrum V3.16 / 3.18: the Physics tab in both interfaces: Tasability's PHYSICS tab next to SETTINGS and
-- HappaTAS's Physics tab next to Settings, a value box per character value (3.18: no switches; an empty box = the
-- game's own value, a value typed = held) and a reset; the boxes follow the settings both ways (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local PHYS, BOXES = {}, {}
for _, def in ipairs(Settings.SCHEMA) do
	if def.physics then PHYS[#PHYS + 1] = def end
	if def.physics and not def.switchFor then BOXES[#BOXES + 1] = def end
end
eq(#PHYS, 16, "16 Physics settings in the schema")
eq(#BOXES, 8, "8 of them have a box: one per value")
for _, def in ipairs(BOXES) do check(def.onKey and Settings.byKey[def.onKey], def.key .. " is held by " .. tostring(def.onKey)) end

section("the box: empty = the game's own value, a value = held")
do
	local ws, ar = Settings.byKey.physWalkSpeed, Settings.byKey.physAutoRotate
	eq(Settings.boxText(s, ws), "", "off: an empty box")
	check(Settings.setBox(s, ws, " 40 "), "typing 40")
	eq(s:get("physWalkSpeedOn"), 1, "holds it")
	eq(s:get("physWalkSpeed"), 40, "at 40")
	eq(Settings.boxText(s, ws), "40", "the box shows 40")
	check(not Settings.setBox(s, ws, "fast"), "not a number: refused")
	eq(s:get("physWalkSpeed"), 40, "nothing changed")
	check(Settings.setBox(s, ws, ""), "emptying the box")
	eq(s:get("physWalkSpeedOn"), 0, "lets it go")
	eq(Settings.boxText(s, ws), "", "empty again")
	check(Settings.setBox(s, ar, "off"), "Auto Rotate: off")
	eq(s:get("physAutoRotateOn"), 1, "held")
	eq(s:get("physAutoRotate"), 0, "off")
	eq(Settings.boxText(s, ar), "Off", "the box shows Off")
	check(Settings.setBox(s, ar, "ON"), "on, any case")
	eq(Settings.boxText(s, ar), "On", "shows On")
	check(not Settings.setBox(s, ar, "maybe"), "anything else: refused")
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
for _, def in ipairs(BOXES) do if not (page and page.rows[def.key] and page.rows[def.key].part.box) then missing[#missing + 1] = def.key end end
eq(#missing, 0, "a value box per value (" .. table.concat(missing, ", ") .. ")")
check(page and page.rows.physWalkSpeedOn == nil, "no switches")
check(page and page.rows.speedHack == nil, "no other setting")
check(cp.settingsPage.rows.physWalkSpeed == nil, "the SETTINGS page has none of them")
local wsBox = page.rows.physWalkSpeed.part.box
eq(wsBox.Text, "", "Walk Speed: empty (the game's own)")
eq(wsBox.PlaceholderText, "Game", "with a Game hint")
wsBox.Text = "33"
wsBox.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 1, "typing 33 holds it")
eq(s:get("physWalkSpeed"), 33, "at 33")
eq(E.char.hum.WalkSpeed, 33, "and the character walks at it")
eq(wsBox.Text, "33", "the box shows 33")
s:set("physWalkSpeed", 20)
M.steps(1)
eq(wsBox.Text, "20", "the box follows the setting")
local sec = page.sections.Physics
check(sec and sec.reset ~= nil, "a RESET for the section")
UIH.click(sec.reset.gui)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "RESET lets every value go")
eq(wsBox.Text, "", "the box is empty again")
eq(E.char.hum.WalkSpeed, 16, "the game's walk speed again")
wsBox.Text = "25"
wsBox.FocusLost:Fire(true)
M.steps(1)
wsBox.Text = ""
wsBox.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "emptying the box lets it go")
eq(E.char.hum.WalkSpeed, 16, "the game's walk speed")

section("HappaTAS: a Physics tab next to Settings")
s:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
local b = c.byPath
check(b["MainMenu.PhysicsToggle"] ~= nil and b["MainMenu.PhysicsFrame"] ~= nil, "its button and frame")
eq(b["MainMenu.PhysicsToggle"].Text, "Physics", "labelled Physics")
check(b["MainMenu.PhysicsToggle"].Position.X.Scale > b["MainMenu.SettingsToggle"].Position.X.Scale
	and b["MainMenu.PhysicsToggle"].Position.X.Scale < b["MainMenu.SavesToggle"].Position.X.Scale, "between Settings and Saves")
b["MainMenu.PhysicsToggle"].MouseButton1Click:Fire()
eq(b["MainMenu.PhysicsFrame"].Visible, true, "a click shows it")
eq(b["MainMenu.SettingsFrame"].Visible, false, "and hides Settings")
local rows = c.physicsRows
missing = {}
for _, def in ipairs(BOXES) do if not (rows and rows[def.key] and rows[def.key].input) then missing[#missing + 1] = def.key end end
eq(#missing, 0, "a value box per value (" .. table.concat(missing, ", ") .. ")")
check(rows.physGravityOn == nil, "no switches")
check(c.settingsRows.physWalkSpeedOn == nil and c.settingsRows.physWalkSpeed == nil, "the Settings tab has none of them")
eq(rows.physGravity.input.Text, "", "Gravity: empty (the game's own)")
eq(rows.physGravity.input.PlaceholderText, "Game", "with a Game hint")
rows.physGravity.input.Text = "80"
rows.physGravity.input.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physGravityOn"), 1, "typing 80 holds it")
eq(s:get("physGravity"), 80, "at 80")
eq(workspace.Gravity, 80, "the world's gravity is 80")
eq(rows.physGravity.input.Text, "80", "the box shows 80")
rows.physAutoRotate.input.Text = "off"
rows.physAutoRotate.input.FocusLost:Fire(true)
M.steps(1)
eq(E.char.hum.AutoRotate, false, "Auto Rotate typed off: held off")
eq(rows.physAutoRotate.input.Text, "Off", "shown as Off")
local reset = b["MainMenu.PhysicsFrame.Reset"]
check(reset ~= nil and reset:IsA("TextButton"), "a Reset button")
reset.MouseButton1Click:Fire()
M.steps(1)
eq(s:get("physGravityOn"), 0, "Reset lets every value go")
eq(rows.physGravity.input.Text, "", "the box is empty again")
eq(workspace.Gravity, 196.2, "the game's gravity again")
eq(E.char.hum.AutoRotate, true, "the game's Auto Rotate again")
finish()
