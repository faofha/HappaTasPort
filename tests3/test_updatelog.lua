-- needs: ui
-- ================================================================================================
-- TASpectrum: the version and the update log. The log (one shared list, ui/updatelog) is a single entry, "Release",
-- with nothing under it; the About window, the HappaTAS interface's More page and Tasability's ABOUT tab all show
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
eq(CONFIG.VERSION, "3.13", "3.13")
eq(CONFIG.LABEL, "V3.13", "shown as V3.13")
eq(getgenv().__TASpectrum.Version, "3.13", "the handle's version")

section("the list: just Release")
eq(#UpdateLog.ENTRIES, 1, "one entry")
eq(UpdateLog.ENTRIES[1].heading, "Release", "Release")
eq(#UpdateLog.ENTRIES[1].bullets, 0, "nothing under it")

section("the About window (Tasability's ABOUT tab)")
local aw = UIH.hosted(E, "about")
eq(aw.title.Text, "TASpectrum V3.13", "its title")
eq(#aw.logLabels, 1, "one line")
eq(aw.logAll(), "Release", "it reads Release")
for _, l in ipairs(aw.logLabels) do check(l:IsDescendantOf(aw.log), "inside the log panel") end

section("HappaTAS")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
check(c.byPath["MainMenu.Title"].Text == "TASpectrum V3.13", "the menu title")
local log = c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]
local rows = {}
for _, ch in ipairs(log:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
eq(#rows, 1, "one row")
eq(rows[1] and rows[1].Text, " Release", "it reads Release (one space in)")
local join
for _, d in ipairs(c.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "Title" and d.Text:find("Loaded", 1, true) then join = d end end
check(join == nil or join.Text == "TASpectrum V3.13 Loaded", "the join message")

section("Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.compact.version.label.Text, "V3.13", "the version chip")
ui.compact:showTab("about")
M.steps(1)
eq(ui.compact.hosted.about.obj.logAll(), "Release", "ABOUT shows Release")
finish()
