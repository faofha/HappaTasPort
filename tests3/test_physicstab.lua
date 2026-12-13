-- needs: ui
-- ================================================================================================
-- TASpectrum V3.16: the Physics tab in both interfaces: Tasability's PHYSICS tab next to SETTINGS and HappaTAS's
-- Physics tab next to Settings, each with the 16 Physics rows (a switch and a value per character value) and a
-- reset; the rows follow the settings both ways (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local PHYS = {}
for _, def in ipairs(Settings.SCHEMA) do if def.physics then PHYS[#PHYS + 1] = def end end
eq(#PHYS, 16, "16 Physics rows in the schema")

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
for _, def in ipairs(PHYS) do if not (page and page.rows[def.key]) then missing[#missing + 1] = def.key end end
eq(#missing, 0, "every Physics row (" .. table.concat(missing, ", ") .. ")")
check(page and page.rows.speedHack == nil, "no other setting")
check(cp.settingsPage.rows.physWalkSpeed == nil, "the SETTINGS page has none of them")
local ws = page.rows.physWalkSpeedOn
UIH.click(ws.part.gui)
eq(s:get("physWalkSpeedOn"), 1, "the Walk Speed checkbox turns it on")
s:set("physWalkSpeed", 33)
M.steps(1)
eq(page.rows.physWalkSpeed.part.box.Text, "33", "the value box follows the setting")
eq(E.char.hum.WalkSpeed, 33, "and the character walks at it")
local sec = page.sections.Physics
check(sec and sec.reset ~= nil, "a RESET for the section")
UIH.click(sec.reset.gui)
M.steps(1)
eq(s:get("physWalkSpeedOn"), 0, "RESET turns the switches off")
eq(s:get("physWalkSpeed"), 16, "and the values to Roblox's")
eq(E.char.hum.WalkSpeed, 16, "the game's walk speed again")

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
for _, def in ipairs(PHYS) do if not (rows and rows[def.key]) then missing[#missing + 1] = def.key end end
eq(#missing, 0, "every Physics row (" .. table.concat(missing, ", ") .. ")")
check(c.settingsRows.physWalkSpeedOn == nil, "the Settings tab has none of them")
rows.physGravityOn.switch.MouseButton1Click:Fire()
eq(s:get("physGravityOn"), 1, "the Gravity switch turns it on")
rows.physGravity.input.Text = "80"
rows.physGravity.input.FocusLost:Fire(true)
M.steps(1)
eq(s:get("physGravity"), 80, "typing 80 sets it")
eq(workspace.Gravity, 80, "the world's gravity is 80")
local reset = b["MainMenu.PhysicsFrame.Reset"]
check(reset ~= nil and reset:IsA("TextButton"), "a Reset button")
reset.MouseButton1Click:Fire()
M.steps(1)
eq(s:get("physGravityOn"), 0, "Reset turns the switches off")
eq(workspace.Gravity, 196.2, "the game's gravity again")
finish()
