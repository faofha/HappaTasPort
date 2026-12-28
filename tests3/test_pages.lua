-- needs: ui
-- ================================================================================================
-- TASpectrum, V3.1: the pages
--  * an About window in the Dock (after Help): the version, the credits and the update log, each list in a
--    rounded panel
--  * the credits: one list (Help text's CREDITS) for the About window and Classic's More page: Happy_Liam/happa
--    created TASpectrum, the Tasability team Tasability
--  * credits and what's new leave Help (New and Classic, which lists Help's topics)
--  * Classic's update log is rounded like the credits box above it
--  * Help reworked: short lines (bullets / steps), nothing removed that a V2 topic needs
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local HelpText = __T3("ui/win/helptext")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local CREDITS = {
	"Happy_Liam/happa - Creator of HappaTAS",
	"Tasability team - Creators of Tasability",
}

section("the credits list")
eq(#HelpText.CREDITS, #CREDITS, "two names")
eq(HelpText.PORT, "HappaTAS fork - client side script", "the title line says fork")
for _, line in ipairs(HelpText.CREDITS) do check(not line:find("plusgiant5", 1, true), "no plusgiant5: " .. line) end
for _, line in ipairs(HelpText.CREDITS) do check(not line:find("Rilon", 1, true), "no Rilon: " .. line) end
for i, line in ipairs(CREDITS) do eq(HelpText.CREDITS[i], line, "line " .. i) end

section("Tasability's MORE tab (was ABOUT)")
local aw = UIH.hosted(E, "more")
check(aw ~= nil, "built")
eq(aw.title.Text, "TASpectrum " .. __T3("config").LABEL, "the version")
eq(aw:creditsText(), table.concat(CREDITS, "\n"), "the credits, word for word")
local log = aw.logAll()
local UL = __T3("ui/updatelog").ENTRIES
check(log:find(UL[1].heading, 1, true) == 1, "the log starts with the newest version")
for _, b in ipairs(UL[1].bullets) do
	local item = type(b) == "table" and b.title or b
	check(log:find(item, 1, true) ~= nil, "log: " .. item)
end
for _, sec in ipairs({ aw.credits, aw.log }) do
	check(sec.gui:FindFirstChildOfClass("UICorner") == nil, sec.title.Text .. ": a square Tasability section")
end
check(aw.page:IsA("ScrollingFrame") and aw.page.CanvasSize.Y.Offset > 0, "the log scrolls as far as its lines")

section("credits and what's new leave Help")
local topics = HelpText.topics(E, "Tasability")
for _, t in ipairs(topics) do
	check(t.id ~= "credits" and t.id ~= "whatsnew", "not a Help topic: " .. t.id)
	check(not t.body:find("TestMicrowaveDinner", 1, true), "no credits in " .. t.id)
end

section("Help reworked: short lines")
local long = {}
for _, t in ipairs(topics) do
	for line in (t.body .. "\n"):gmatch("([^\n]*)\n") do
		if #line > 330 then long[#long + 1] = t.id .. " (" .. #line .. ")" end
	end
end
eq(#long, 0, "no line over 330 characters (" .. table.concat(long, ", ") .. ")")
check(#topics <= 22, "at most 22 sections (" .. #topics .. ")")
local start
for _, t in ipairs(topics) do if t.id == "start" then start = t end end
check(start ~= nil and start.body:find("1. Press [2] for Create", 1, true) ~= nil, "Getting started: numbered steps, the keys bound now")

section("TASpectrum: credits from the same list, a rounded update log, Help without credits")
E.settings:set("interface", "HappaTAS")
M.steps(2)
local c = ui.classic
local box = c.byPath["MainMenu.MoreFrame.List.5Credits"]
local rows = {}
for _, ch in ipairs(box:GetChildren()) do if ch:IsA("TextLabel") then rows[#rows + 1] = ch end end
table.sort(rows, function(a, b) return a.Name < b.Name end) -- (the box's list sorts by name)
eq(#rows, #CREDITS, "a row per name")
for i, r in ipairs(rows) do eq(r.Text, " " .. CREDITS[i], "row " .. i .. " in the list's order") end
check(c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]:FindFirstChildOfClass("UICorner") ~= nil, "the update log is rounded")
check(box:FindFirstChildOfClass("UICorner") ~= nil, "like the credits box")
do -- (the update log's lines start one space in, like the credits, so the rounded box doesn't cut them)
	local logRows = {}
	for _, ch in ipairs(c.byPath["MainMenu.MoreFrame.List.3UpdateLog"]:GetChildren()) do
		if ch:IsA("TextLabel") then logRows[#logRows + 1] = ch end
	end
	check(#logRows > 0, "the update log has lines")
	for _, r in ipairs(logRows) do check(r.Text:sub(1, 1) == " ", "log line spaced from the edge: " .. r.Text) end
end
eq(c.byPath["MainMenu.MoreFrame.List.0ModelN"].Text, HelpText.PORT, "the More page's title line")
local helpTitles = {}
for _, r in ipairs(c.helpRows) do helpTitles[#helpTitles + 1] = r.button.N.Text end
eq(#c.helpRows, #HelpText.topics(E, "HappaTAS"), "HappaTAS's Help: a row per Help topic")
for _, title in ipairs(helpTitles) do check(title ~= "Credits" and title ~= "What's new", "TASpectrum Help row: " .. title) end
E.settings:set("interface", "Tasability")
M.steps(2)
finish()
