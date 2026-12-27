-- needs: ui
-- ================================================================================================
-- TASpectrum: the version and the update log (one shared list, ui/updatelog). The About window, the HappaTAS
-- interface's More page and Tasability's MORE tab all show just that (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local ui = E.ui
local CONFIG = __T3("config")
local UpdateLog = __T3("ui/updatelog")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("the version")
eq(CONFIG.VERSION, "3.5", "3.5")
eq(CONFIG.LABEL, "V3.5", "shown as V3.5")
eq(getgenv().__TASpectrum.Version, "3.5", "the handle's version")

section("the list, newest first")
local want = { "V3.5" }
for n = 44, 13, -1 do want[#want + 1] = "V3." .. n end
local got, lines = {}, 0
for _, e in ipairs(UpdateLog.ENTRIES) do
	got[#got + 1] = e.heading
	lines = lines + 1 + #e.bullets
	check(#e.bullets >= 1, e.heading .. ": has lines")
end
eq(table.concat(got, ","), table.concat(want, ","), "V3.5, then V3.44 down to V3.13 (no V3.45)")
check(UpdateLog.ENTRIES[1].bullets[1]:find("Pathfinder is fully released", 1, true) == 1, "V3.5: Pathfinder is fully released")
check(#UpdateLog.ENTRIES[1].bullets >= 10, "a big one")
local text = UpdateLog.text()
eq(text:find("Copy report", 1, true), nil, "no Copy report")
eq(text:find("Auto Complete", 1, true), nil, "it's called Pathfinder everywhere")
check(text:find("V3.22\nPathfinder: route preview", 1, true) ~= nil, "in the old lines too")

section("no page says Auto Complete")
do
	local S = __T3("engine/settings")
	for key, d in pairs(S.byKey) do
		eq(tostring(d.desc or ""):find("Auto Complete", 1, true), nil, key .. ": its hint")
		eq(tostring(S.NAMES and S.NAMES[key] or d.v2 or ""):find("Auto Complete", 1, true), nil, key .. ": its name")
	end
	local Help = __T3("ui/win/helptext")
	local function walk(v, seen)
		if type(v) == "string" then return v:find("Auto Complete", 1, true) ~= nil end
		if type(v) ~= "table" or seen[v] then return false end
		seen[v] = true
		for _, x in pairs(v) do if walk(x, seen) then return true end end
		return false
	end
	eq(walk(Help, {}), false, "the Help pages")
end

section("Tasability's MORE tab")
local aw = UIH.hosted(E, "more")
eq(aw.title.Text, "TASpectrum V3.5", "its title")
eq(#aw.logLabels, lines, "every line")
eq(aw.logAll(), text, "the whole log")
for _, l in ipairs(aw.logLabels) do check(l.gui:IsDescendantOf(aw.log.gui), "inside the UPDATE LOG section") end

section("HappaTAS")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
check(c.byPath["MainMenu.Title"].Text == "TASpectrum V3.5", "the menu title")
local log = c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]
local rows = {}
for _, ch in ipairs(log:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
eq(#rows, lines, "every line")
eq(rows[1] and rows[1].Text, " V3.5", "it reads V3.5 (one space in)")
eq(rows[2] and rows[2].Text, " " .. UpdateLog.ENTRIES[1].bullets[1], "then its first line")
local join
for _, d in ipairs(c.gui:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "Title" and d.Text:find("Loaded", 1, true) then join = d end end
check(join == nil or join.Text == "TASpectrum V3.5 Loaded", "the join message")

section("Tasability")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.compact.version.label.Text, "V3.5", "the version chip")
ui.compact:showTab("more")
M.steps(1)
eq(ui.compact.morePage.logAll(), text, "the whole log")
finish()
