-- needs: ui
-- ================================================================================================
-- HappaTAS 3, V3.1: the pages
--  * an About window in the Dock (after Help): the version, the credits and the update log, each list in a
--    rounded panel
--  * the credits: one list (Help text's CREDITS) for the About window and HappaTAS's More page (V3.12: two names,
--    Happy_Liam/happa for HappaTAS and 9kwr for Tasability), and a Copy Discord Invite button under them in both
--  * credits and what's new leave Help (New and Classic, which lists Help's topics)
--  * Classic's update log is rounded like the credits box above it
--  * Help reworked: short lines (bullets / steps), nothing removed that a V2 topic needs
-- ================================================================================================
local copied = {}
setclipboard = function(text) copied[#copied + 1] = text end -- (the executor's clipboard)
check(boot(30), "boots")
local T = getgenv().__HappaTAS3_T
local E = T.engine
local ui = E.ui
local HelpText = __T3("ui/win/helptext")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local CREDITS = {
	"Happy_Liam/happa - HappaTAS",
	"9kwr - Tasability",
}
local INVITE = "https://discord.gg/uqRJNJBwA"
local statuses = {}
E.bus:on("status", function(text) statuses[#statuses + 1] = tostring(text) end)

section("the credits list")
eq(#HelpText.CREDITS, #CREDITS, "two names")
eq(HelpText.DISCORD, INVITE, "the Discord invite")
for i, line in ipairs(CREDITS) do eq(HelpText.CREDITS[i], line, "line " .. i) end

section("the About window (Tasability's ABOUT tab)")
local aw = UIH.hosted(E, "about")
check(aw ~= nil, "built")
eq(aw.title.Text, "HappaTAS " .. __T3("config").LABEL, "the version")
eq(aw.creditsText.Text, table.concat(CREDITS, "\n"), "the credits, word for word")
local log = aw.logAll()
local UL = __T3("ui/updatelog").ENTRIES
check(log:find(UL[1].heading, 1, true) == 1, "the log starts with the newest version")
for _, item in ipairs(UL[1].bullets) do check(log:find(item, 1, true) ~= nil, "log: " .. item) end
for _, p in ipairs({ aw.credits, aw.log }) do
	check(p:FindFirstChildOfClass("UICorner") ~= nil, p.Name .. ": a rounded panel")
	eq(aw.creditsText.TextWrapped, true, p.Name .. ": the text wraps")
end
check(aw.page:IsA("ScrollingFrame") and aw.page.AutomaticCanvasSize == Enum.AutomaticSize.Y, "the page scrolls as far as its content")
check(aw.discord ~= nil, "a Copy Discord Invite button")
eq(aw.discord and aw.discord.label.Text, "Copy Discord Invite", "its label")
check(aw.discord and aw.discord.gui.LayoutOrder > aw.credits.LayoutOrder and aw.discord.gui.LayoutOrder < aw.log.LayoutOrder,
	"under the credits, above the update log")
if aw.discord then
	UIH.scrollInto(aw.discord.gui)
	UIH.click(aw.discord.gui)
	M.steps(1)
end
eq(copied[#copied], INVITE, "a click copies the invite")
eq(statuses[#statuses], "Discord invite copied", "and says so")

section("credits and what's new leave Help")
local topics = HelpText.topics(E)
for _, t in ipairs(topics) do
	check(t.id ~= "credits" and t.id ~= "whatsnew", "not a Help topic: " .. t.id)
	check(not t.body:find("9kwr", 1, true), "no credits in " .. t.id)
end

section("Help reworked: short lines")
local long = {}
for _, t in ipairs(topics) do
	for line in (t.body .. "\n"):gmatch("([^\n]*)\n") do
		if #line > 330 then long[#long + 1] = t.id .. " (" .. #line .. ")" end
	end
end
eq(#long, 0, "no line over 330 characters (" .. table.concat(long, ", ") .. ")")
check(#topics <= 20, "at most 20 sections (" .. #topics .. ")")
local start
for _, t in ipairs(topics) do if t.id == "start" then start = t end end
check(start ~= nil and start.body:find("1. Press [2] for Create", 1, true) ~= nil, "Getting started: numbered steps, the keys bound now")

section("HappaTAS: credits from the same list, a rounded update log, Help without credits")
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
eq(c.byPath["MainMenu.MoreFrame.List.0ModelN"].Text, HelpText.PORT, "the More page's title line")
local helpTitles = {}
for _, r in ipairs(c.helpRows) do helpTitles[#helpTitles + 1] = r.button.N.Text end
eq(#c.helpRows, #topics, "HappaTAS's Help: a row per Help topic")
for _, title in ipairs(helpTitles) do check(title ~= "Credits" and title ~= "What's new", "HappaTAS Help row: " .. title) end
local db = c.byPath["MainMenu.MoreFrame.List.6CopyDiscord"]
check(db ~= nil and db:IsA("TextButton"), "HappaTAS: a Copy Discord Invite button")
eq(db and db.Text, "Copy Discord Invite", "its label")
check(db and db.Name > "5Credits" and db.Name < "ToggleMicroProfiler", "right under the credits (the list sorts by name)")
copied = {}
if db then db.MouseButton1Click:Fire() end
M.steps(1)
eq(copied[1], INVITE, "a click copies the invite")
eq(statuses[#statuses], "Discord invite copied", "and says so")
E.settings:set("interface", "Tasability")
M.steps(2)

section("no clipboard function: the invite is shown instead")
setclipboard = nil
check(boot(30), "runs again without setclipboard")
E = getgenv().__HappaTAS3_T.engine
statuses = {}
E.bus:on("status", function(text) statuses[#statuses + 1] = tostring(text) end)
M.steps(2)
E.settings:set("interface", "HappaTAS")
M.steps(2)
E.ui.classic.byPath["MainMenu.MoreFrame.List.6CopyDiscord"].MouseButton1Click:Fire()
M.steps(1)
check(statuses[#statuses] ~= nil and statuses[#statuses]:find(INVITE, 1, true) ~= nil, "the message has the invite (" .. tostring(statuses[#statuses]) .. ")")
finish()
