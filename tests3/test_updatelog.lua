-- needs: ui
-- ================================================================================================
-- TASpectrum: the version and the update log. The log (one shared list, ui/updatelog) is V3.33 (Auto Complete: goes back before a death), V3.32 (Auto Complete: shift lock tapped once), V3.31 (Auto Complete: planning dots and a time limit), V3.30 (Auto Complete: far targets piece by piece), V3.29 (Auto Complete: rewinds a missed landing), V3.28 (Auto Complete: phones, tap to stop), V3.27 (Auto Complete: ladders, taller jumps), V3.26 (Auto Complete: the walk on from a landing), V3.25 (Auto Complete: shift-lock wraps beside walls), V3.24 (Auto Complete follows the route), V3.23 (Auto Complete: wraps, trusses, Pathfinding text), V3.22 ("Auto Complete: route preview"), V3.21 ("More physics values"), V3.20 ("Physics tab shows your values"), V3.19 ("Faster trajectory"), V3.18 ("Kit slow motion, physics boxes, trajectory fixes"), V3.17 ("Trajectory: Hip Height and Max Slope"), V3.16 ("Physics tab"), V3.15 ("Client object and kit fixes"), V3.14 ("Optimization fixes") then V3.13 ("Release")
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
eq(CONFIG.VERSION, "3.33", "3.33")
eq(CONFIG.LABEL, "V3.33", "shown as V3.33")
eq(getgenv().__TASpectrum.Version, "3.33", "the handle's version")

section("the list: V3.33, V3.32, V3.31, V3.30, V3.29, V3.28, V3.27, V3.26, V3.25, V3.24, V3.23, V3.22, V3.21, V3.20, V3.19, V3.18, V3.17, V3.16, V3.15, V3.14, V3.13")
eq(#UpdateLog.ENTRIES, 21, "twenty-one entries")
eq(UpdateLog.ENTRIES[1].heading, "V3.33", "V3.33")
eq(#UpdateLog.ENTRIES[1].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[1].bullets[1], "Auto Complete: goes back before a death and avoids the part", "its line")
eq(UpdateLog.ENTRIES[2].heading, "V3.32", "then V3.32")
eq(#UpdateLog.ENTRIES[2].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[2].bullets[1], "Auto Complete: shift lock tapped once, none on phones", "its line")
eq(UpdateLog.ENTRIES[3].heading, "V3.31", "then V3.31")
eq(#UpdateLog.ENTRIES[3].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[3].bullets[1], "Auto Complete: planning dots, a time limit, phones plan lighter", "its line")
eq(UpdateLog.ENTRIES[4].heading, "V3.30", "then V3.30")
eq(#UpdateLog.ENTRIES[4].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[4].bullets[1], "Auto Complete: far targets planned piece by piece", "its line")
eq(UpdateLog.ENTRIES[5].heading, "V3.29", "then V3.29")
eq(#UpdateLog.ENTRIES[5].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[5].bullets[1], "Auto Complete: a missed landing is rewound and tried again", "its line")
eq(UpdateLog.ENTRIES[6].heading, "V3.28", "then V3.28")
eq(#UpdateLog.ENTRIES[6].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[6].bullets[1], "Auto Complete: phones, tap to stop, messages", "its line")
eq(UpdateLog.ENTRIES[7].heading, "V3.27", "then V3.27")
eq(#UpdateLog.ENTRIES[7].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[7].bullets[1], "Auto Complete: ladders, taller jumps and drops, no zigzag", "its line")
eq(UpdateLog.ENTRIES[8].heading, "V3.26", "then V3.26")
eq(#UpdateLog.ENTRIES[8].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[8].bullets[1], "Auto Complete: the walk on from a landing beside a wall counts", "its line")
eq(UpdateLog.ENTRIES[9].heading, "V3.25", "then V3.25")
eq(#UpdateLog.ENTRIES[9].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[9].bullets[1], "Auto Complete: finds shift-lock wraps that take off beside a wall", "its line")
eq(UpdateLog.ENTRIES[10].heading, "V3.24", "then V3.24")
eq(#UpdateLog.ENTRIES[10].bullets, 1, "one line under it")
eq(UpdateLog.ENTRIES[10].bullets[1], "Auto Complete: follows the route (real keys, smooth camera, shift-lock wraps)", "its line")
eq(UpdateLog.ENTRIES[11].heading, "V3.23", "then V3.23")
eq(#UpdateLog.ENTRIES[11].bullets, 3, "three lines under it")
eq(UpdateLog.ENTRIES[11].bullets[1], "Auto Complete: wraps, stickout and cylinder wraps, headhitters, truss climbs", "line 1")
eq(UpdateLog.ENTRIES[11].bullets[2], "Auto Complete: walks checked for walls, round cylinder tops", "line 2")
eq(UpdateLog.ENTRIES[11].bullets[3], "Auto Complete: Pathfinding text, any key (or two taps) cancels", "line 3")
eq(UpdateLog.ENTRIES[12].heading, "V3.22", "then V3.22")
eq(UpdateLog.ENTRIES[12].bullets[1], "Auto Complete: route preview", "Auto Complete: route preview under it")
eq(UpdateLog.ENTRIES[13] and UpdateLog.ENTRIES[13].heading, "V3.21", "then V3.21")
eq(UpdateLog.ENTRIES[13] and UpdateLog.ENTRIES[13].bullets[1], "More physics values", "More physics values under it")
eq(UpdateLog.ENTRIES[14] and UpdateLog.ENTRIES[14].heading, "V3.20", "then V3.20")
eq(UpdateLog.ENTRIES[14] and UpdateLog.ENTRIES[14].bullets[1], "Physics tab shows your values", "Physics tab shows your values under it")
eq(UpdateLog.ENTRIES[15] and UpdateLog.ENTRIES[15].heading, "V3.19", "then V3.19")
eq(UpdateLog.ENTRIES[15] and UpdateLog.ENTRIES[15].bullets[1], "Faster trajectory", "Faster trajectory under it")
eq(UpdateLog.ENTRIES[16] and UpdateLog.ENTRIES[16].heading, "V3.18", "then V3.18")
eq(UpdateLog.ENTRIES[16] and UpdateLog.ENTRIES[16].bullets[1], "Kit slow motion, physics boxes, trajectory fixes", "Kit slow motion, physics boxes, trajectory fixes under it")
eq(UpdateLog.ENTRIES[17] and UpdateLog.ENTRIES[17].heading, "V3.17", "then V3.17")
eq(UpdateLog.ENTRIES[17] and UpdateLog.ENTRIES[17].bullets[1], "Trajectory: Hip Height and Max Slope", "Trajectory: Hip Height and Max Slope under it")
eq(UpdateLog.ENTRIES[18] and UpdateLog.ENTRIES[18].heading, "V3.16", "then V3.16")
eq(UpdateLog.ENTRIES[18] and UpdateLog.ENTRIES[18].bullets[1], "Physics tab", "Physics tab under it")
eq(UpdateLog.ENTRIES[19] and UpdateLog.ENTRIES[19].heading, "V3.15", "then V3.15")
eq(UpdateLog.ENTRIES[19] and UpdateLog.ENTRIES[19].bullets[1], "Client object and kit fixes", "Client object and kit fixes under it")
eq(UpdateLog.ENTRIES[20] and UpdateLog.ENTRIES[20].heading, "V3.14", "then V3.14")
eq(UpdateLog.ENTRIES[20] and UpdateLog.ENTRIES[20].bullets[1], "Optimization fixes", "Optimization fixes under it")
eq(UpdateLog.ENTRIES[21] and UpdateLog.ENTRIES[21].heading, "V3.13", "then V3.13")
eq(UpdateLog.ENTRIES[21] and UpdateLog.ENTRIES[21].bullets[1], "Release", "Release under it")

section("Tasability's MORE tab (was ABOUT)")
local aw = UIH.hosted(E, "more")
eq(aw.title.Text, "TASpectrum V3.33", "its title")
eq(#aw.logLabels, 44, "forty-four lines")
eq(aw.logAll(), "V3.33\nAuto Complete: goes back before a death and avoids the part\nV3.32\nAuto Complete: shift lock tapped once, none on phones\nV3.31\nAuto Complete: planning dots, a time limit, phones plan lighter\nV3.30\nAuto Complete: far targets planned piece by piece\nV3.29\nAuto Complete: a missed landing is rewound and tried again\nV3.28\nAuto Complete: phones, tap to stop, messages\nV3.27\nAuto Complete: ladders, taller jumps and drops, no zigzag\nV3.26\nAuto Complete: the walk on from a landing beside a wall counts\nV3.25\nAuto Complete: finds shift-lock wraps that take off beside a wall\nV3.24\nAuto Complete: follows the route (real keys, smooth camera, shift-lock wraps)\nV3.23\nAuto Complete: wraps, stickout and cylinder wraps, headhitters, truss climbs\nAuto Complete: walks checked for walls, round cylinder tops\nAuto Complete: Pathfinding text, any key (or two taps) cancels\nV3.22\nAuto Complete: route preview\nV3.21\nMore physics values\nV3.20\nPhysics tab shows your values\nV3.19\nFaster trajectory\nV3.18\nKit slow motion, physics boxes, trajectory fixes\nV3.17\nTrajectory: Hip Height and Max Slope\nV3.16\nPhysics tab\nV3.15\nClient object and kit fixes\nV3.14\nOptimization fixes\nV3.13\nRelease", "it reads the twenty-one entries")
for _, l in ipairs(aw.logLabels) do check(l.gui:IsDescendantOf(aw.log.gui), "inside the UPDATE LOG section") end

section("HappaTAS")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
check(c.byPath["MainMenu.Title"].Text == "TASpectrum V3.33", "the menu title")
local log = c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]
local rows = {}
for _, ch in ipairs(log:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
eq(#rows, 44, "forty-four rows")
eq(rows[2] and rows[2].Text, " Auto Complete: goes back before a death and avoids the part", "then the 3.33 line")
eq(rows[1] and rows[1].Text, " V3.33", "it reads V3.33 (one space in)")
local join
for _, d in ipairs(c.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "Title" and d.Text:find("Loaded", 1, true) then join = d end end
check(join == nil or join.Text == "TASpectrum V3.33 Loaded", "the join message")

section("Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.compact.version.label.Text, "V3.33", "the version chip")
ui.compact:showTab("more")
M.steps(1)
eq(ui.compact.morePage.logAll(), "V3.33\nAuto Complete: goes back before a death and avoids the part\nV3.32\nAuto Complete: shift lock tapped once, none on phones\nV3.31\nAuto Complete: planning dots, a time limit, phones plan lighter\nV3.30\nAuto Complete: far targets planned piece by piece\nV3.29\nAuto Complete: a missed landing is rewound and tried again\nV3.28\nAuto Complete: phones, tap to stop, messages\nV3.27\nAuto Complete: ladders, taller jumps and drops, no zigzag\nV3.26\nAuto Complete: the walk on from a landing beside a wall counts\nV3.25\nAuto Complete: finds shift-lock wraps that take off beside a wall\nV3.24\nAuto Complete: follows the route (real keys, smooth camera, shift-lock wraps)\nV3.23\nAuto Complete: wraps, stickout and cylinder wraps, headhitters, truss climbs\nAuto Complete: walks checked for walls, round cylinder tops\nAuto Complete: Pathfinding text, any key (or two taps) cancels\nV3.22\nAuto Complete: route preview\nV3.21\nMore physics values\nV3.20\nPhysics tab shows your values\nV3.19\nFaster trajectory\nV3.18\nKit slow motion, physics boxes, trajectory fixes\nV3.17\nTrajectory: Hip Height and Max Slope\nV3.16\nPhysics tab\nV3.15\nClient object and kit fixes\nV3.14\nOptimization fixes\nV3.13\nRelease", "MORE shows the twenty-one entries")
finish()
