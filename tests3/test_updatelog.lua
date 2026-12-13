-- needs: ui
-- ================================================================================================
-- TASpectrum: the version and the update log. The log (one shared list, ui/updatelog) is V3.16 ("Physics tab"), V3.15 ("Client object and kit fixes"), V3.14 ("Optimization fixes") then V3.13 ("Release")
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
eq(CONFIG.VERSION, "3.16", "3.16")
eq(CONFIG.LABEL, "V3.16", "shown as V3.16")
eq(getgenv().__TASpectrum.Version, "3.16", "the handle's version")

section("the list: V3.16, V3.15, V3.14, V3.13")
eq(#UpdateLog.ENTRIES, 4, "four entries")
eq(UpdateLog.ENTRIES[1].heading, "V3.16", "V3.16")
eq(#UpdateLog.ENTRIES[1].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[1].bullets[1], "Physics tab", "Physics tab")
eq(UpdateLog.ENTRIES[2] and UpdateLog.ENTRIES[2].heading, "V3.15", "then V3.15")
eq(UpdateLog.ENTRIES[2] and UpdateLog.ENTRIES[2].bullets[1], "Client object and kit fixes", "Client object and kit fixes under it")
eq(UpdateLog.ENTRIES[3] and UpdateLog.ENTRIES[3].heading, "V3.14", "then V3.14")
eq(UpdateLog.ENTRIES[3] and UpdateLog.ENTRIES[3].bullets[1], "Optimization fixes", "Optimization fixes under it")
eq(UpdateLog.ENTRIES[4] and UpdateLog.ENTRIES[4].heading, "V3.13", "then V3.13")
eq(UpdateLog.ENTRIES[4] and UpdateLog.ENTRIES[4].bullets[1], "Release", "Release under it")

section("Tasability's MORE tab (was ABOUT)")
local aw = UIH.hosted(E, "more")
eq(aw.title.Text, "TASpectrum V3.16", "its title")
eq(#aw.logLabels, 8, "eight lines")
eq(aw.logAll(), "V3.16\nPhysics tab\nV3.15\nClient object and kit fixes\nV3.14\nOptimization fixes\nV3.13\nRelease", "it reads the four entries")
for _, l in ipairs(aw.logLabels) do check(l.gui:IsDescendantOf(aw.log.gui), "inside the UPDATE LOG section") end

section("HappaTAS")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
check(c.byPath["MainMenu.Title"].Text == "TASpectrum V3.16", "the menu title")
local log = c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]
local rows = {}
for _, ch in ipairs(log:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
eq(#rows, 8, "eight rows")
eq(rows[2] and rows[2].Text, " Physics tab", "then Physics tab")
eq(rows[1] and rows[1].Text, " V3.16", "it reads V3.16 (one space in)")
local join
for _, d in ipairs(c.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "Title" and d.Text:find("Loaded", 1, true) then join = d end end
check(join == nil or join.Text == "TASpectrum V3.16 Loaded", "the join message")

section("Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.compact.version.label.Text, "V3.16", "the version chip")
ui.compact:showTab("more")
M.steps(1)
eq(ui.compact.morePage.logAll(), "V3.16\nPhysics tab\nV3.15\nClient object and kit fixes\nV3.14\nOptimization fixes\nV3.13\nRelease", "MORE shows the four entries")
finish()
