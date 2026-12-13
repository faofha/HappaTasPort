-- needs: ui
-- ================================================================================================
-- TASpectrum: the version and the update log. The log (one shared list, ui/updatelog) is V3.14 ("Optimization fixes") then V3.13 ("Release")
--; the About window, the HappaTAS interface's More page and Tasability's ABOUT tab all show
-- just that (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local CONFIG = __T3("config")
local UpdateLog = __T3("ui/updatelog")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("the version")
eq(CONFIG.VERSION, "3.14", "3.14")
eq(CONFIG.LABEL, "V3.14", "shown as V3.14")
eq(getgenv().__TASpectrum.Version, "3.14", "the handle's version")

section("the list: V3.14, Optimization fixes")
eq(#UpdateLog.ENTRIES, 2, "two entries")
eq(UpdateLog.ENTRIES[1].heading, "V3.14", "V3.14")
eq(#UpdateLog.ENTRIES[1].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[1].bullets[1], "Optimization fixes", "Optimization fixes")
eq(UpdateLog.ENTRIES[2] and UpdateLog.ENTRIES[2].heading, "V3.13", "then V3.13")
eq(UpdateLog.ENTRIES[2] and UpdateLog.ENTRIES[2].bullets[1], "Release", "Release under it")

section("Tasability's MORE tab (was ABOUT)")
local aw = UIH.hosted(E, "more")
eq(aw.title.Text, "TASpectrum V3.14", "its title")
eq(#aw.logLabels, 4, "four lines")
eq(aw.logAll(), "V3.14\nOptimization fixes\nV3.13\nRelease", "it reads V3.14, Optimization fixes")
for _, l in ipairs(aw.logLabels) do check(l.gui:IsDescendantOf(aw.log.gui), "inside the UPDATE LOG section") end

section("HappaTAS")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
check(c.byPath["MainMenu.Title"].Text == "TASpectrum V3.14", "the menu title")
local log = c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]
local rows = {}
for _, ch in ipairs(log:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
eq(#rows, 4, "four rows")
eq(rows[2] and rows[2].Text, " Optimization fixes", "then Optimization fixes")
eq(rows[1] and rows[1].Text, " V3.14", "it reads V3.14 (one space in)")
local join
for _, d in ipairs(c.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "Title" and d.Text:find("Loaded", 1, true) then join = d end end
check(join == nil or join.Text == "TASpectrum V3.14 Loaded", "the join message")

section("Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.compact.version.label.Text, "V3.14", "the version chip")
ui.compact:showTab("more")
M.steps(1)
eq(ui.compact.morePage.logAll(), "V3.14\nOptimization fixes\nV3.13\nRelease", "MORE shows V3.14, Optimization fixes")
finish()
