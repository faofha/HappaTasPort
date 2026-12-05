-- needs: ui
-- ================================================================================================
-- TASpectrum: the Interface setting (TASpectrum / Tasability since V3.12); the old New-only Appearance rows (newOnly)
-- (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("the setting")
-- (V3.12: the New interface is gone and Classic is called TASpectrum; a saved New or Classic loads as TASpectrum)
eq(table.concat(Settings.byKey.interface.options, ","), "HappaTAS,Tasability", "two interfaces")
eq(Settings.byKey.interface.default, "HappaTAS", "TASpectrum by default")
eq(Settings.sanitize(Settings.byKey.interface, "New"), "HappaTAS", "an old New loads as TASpectrum")
eq(Settings.sanitize(Settings.byKey.interface, "classic"), "HappaTAS", "an old Classic too")
eq(Settings.sanitize(Settings.byKey.interface, "Bogus"), nil, "an unknown value is refused")
local HIDDEN = { "glass", "glassColor", "glassTransparency", "blurStrength", "edgeLight", "font", "numberFont",
	"windowCorners", "buttonShape", "shadows", "animations", "animationLength", "easing", "easingDirection",
	"bezierX1", "bezierY1", "bezierX2", "bezierY2" }
local SHOWN = { "theme", "accentColor", "textColor", "secondaryTextColor", "recordingColor", "textSize",
	"interfaceScale", "uiSounds", "uiSoundVolume" }
for _, k in ipairs(HIDDEN) do eq(Settings.byKey[k].newOnly, true, k .. " is shown nowhere (the New interface's)") end
for _, k in ipairs(SHOWN) do check(not Settings.byKey[k].newOnly, k .. " is used by Tasability") end

section("switching")
eq(ui.live, "HappaTAS", "TASpectrum on the first start")
eq(ui:tasabilityActive(), false, "the shared machinery idle")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.live, "Tasability", "Tasability is live")
eq(ui:isCompact(), true, "isCompact")
eq(ui:tasabilityActive(), true, "the shared machinery is active (Inspector, pointer)")
check(ui.compact ~= nil, "the Tasability interface exists")
check(ui.dock == nil and ui.bar == nil and ui.frost == nil, "no Dock, timeline bar or Frost any more")
ui.wm:open("merge")
M.steps(1)
eq(ui.wm.windows.merge.holder.Visible, true, "the Merge window shows")
ui.wm:close("merge")
ui.sounds.last = nil
ui.sounds:play("click")
check(ui.sounds.last ~= nil or ui.sounds.sounds.click == nil, "interface sounds play in Tasability")
eq(E.settings:set("interface", "Bogus"), false, "the setting refuses an unknown value")
ui:setInterface("Bogus")
M.steps(2)
eq(ui.live, "HappaTAS", "an unknown value is TASpectrum")
eq(ui:isCompact(), false, "not Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
E.settings:set("interface", "HappaTAS")
M.steps(2)
eq(ui.live, "HappaTAS", "Tasability -> TASpectrum")
eq(ui:tasabilityActive(), false, "TASpectrum: the shared machinery idle")
ui.classicOnly = true
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.live, "HappaTAS", "a phone stays TASpectrum")
ui.classicOnly = false
E.settings:set("interface", "HappaTAS")
M.steps(2)
finish()
