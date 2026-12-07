-- needs: ui
-- ================================================================================================
-- TASpectrum, Tasability's own HELP and MORE pages (MORE was ABOUT, a hosted HappaTAS-era window): Tasability
-- sections, the topic list with its search (magnifier on the right) and marked topic, the topic's section titled in
-- capitals, MORE's version / credits / buttons / update log, a saved "about" tab opening MORE (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
E.settings:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
local HelpText = __T3("ui/win/helptext")

local function texts(root)
	local out = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then out[d.Text] = d end
	end
	return out
end

section("the tabs")
eq(cp.tabs.more and cp.tabs.more.label.Text, "MORE", "a MORE tab")
eq(cp.tabs.about, nil, "no ABOUT tab")
eq(cp.hosted.help, nil, "HELP is no hosted window")
eq(cp.hosted.more, nil, "nor is MORE")

section("HELP: Tasability sections")
UIH.click(cp.tabs.help.gui)
M.steps(2)
local hw = cp.helpPage
check(hw.topics.gui:IsDescendantOf(cp.pages.help) and hw.topics.title.Text == "TOPICS", "a TOPICS section")
check(hw.topic.gui:IsDescendantOf(cp.pages.help), "the topic in a section of its own")
eq(hw.title.Text, "GETTING STARTED", "titled with the topic, in capitals")
check(hw.body.Text:find("[" .. E.controls:get("create") .. "]", 1, true) ~= nil, "the keys bound now")
for _, d in ipairs(cp.pages.help:GetDescendants()) do
	if d:IsA("UICorner") and d.Parent.Name ~= "Lens" then check(false, "a rounded corner: " .. d.Parent.Name) end -- (the magnifier's lens is round)
end
eq(hw.search.icon.AnchorPoint.X, 1, "the search's magnifier on the right")
check(hw.search.box.Position.X.Offset < 10, "its text from the left")

section("HELP: the topic shown is marked")
local function row(id) for _, r in ipairs(hw.topicRows) do if r.id == id then return r end end end
local first, lib = row("start"), row("library")
eq(first.mark.Visible, true, "the topic shown has the accent bar")
eq(lib.mark.Visible, false, "the others don't")
UIH.click(lib.gui)
M.steps(1)
eq(hw.shown, "library", "a click shows the topic")
eq(lib.mark.Visible, true, "and marks it")
eq(first.mark.Visible, false, "the old one isn't marked any more")
eq(lib.label.TextColor3, ui.theme.c.accent, "its text in the accent colour")

section("HELP: search")
UIH.typeInto(hw.search.box, "merge", false)
M.steps(2)
check(#hw.listed >= 1 and #hw.listed < #hw.topicRows, "fewer topics listed (" .. #hw.listed .. ")")
eq(row("merge").gui.Visible, true, "Merging a TAS listed")
eq(row("start").gui.Visible, false, "Getting started isn't")
UIH.typeInto(hw.search.box, "", false)
M.steps(2)
eq(#hw.listed, #hw.topicRows, "cleared: every topic")

section("HELP: a key changed shows at once")
E.controls:set("create", "J")
M.steps(1)
hw:show("start")
check(hw.body.Text:find("[J]", 1, true) ~= nil, "the new key in the text")
E.controls:set("create", "Two")

section("MORE: what it shows")
UIH.click(cp.tabs.more.gui)
M.steps(3)
local mp = cp.morePage
local t = texts(cp.pages.more)
check(t["TASPECTRUM"] and t["CREDITS"] and t["UPDATE LOG"], "TASPECTRUM, CREDITS and UPDATE LOG sections")
eq(mp.title.Text, "TASpectrum " .. __T3("config").LABEL, "the version")
eq(mp.port.Text, HelpText.PORT, "what it is")
for i, line in ipairs(HelpText.CREDITS) do
	local name, role = line:match("^(.-) %- (.+)$")
	eq(mp.creditRows[i].name.Text, name, "credit " .. i .. ": the name")
	eq(mp.creditRows[i].role.Text, role, "credit " .. i .. ": the role")
end
eq(mp.creditRows[1].role.TextColor3, ui.theme.c.text2, "roles in the secondary colour")
for _, d in ipairs(cp.pages.more:GetDescendants()) do
	if d:IsA("UICorner") and d.Parent.Name ~= "Lens" then check(false, "a rounded corner: " .. d.Parent.Name) end -- (the magnifier's lens is round)
end
local logTop = mp.log.gui.Position
eq(logTop.X.Scale, 0.45, "the update log on the right")
eq(mp.log.gui.Size.Y.Scale, 1, "as tall as the page")

section("MORE: Toggle MicroProfiler")
local before = E.settings:get("showMicroProfiler")
UIH.click(mp.profiler.gui)
M.steps(2)
check(E.settings:get("showMicroProfiler") ~= before, "a click turns the profiler " .. (before == 1 and "off" or "on"))
UIH.click(mp.profiler.gui)
M.steps(2)
eq(E.settings:get("showMicroProfiler"), before, "a second click back")

section("a saved ABOUT tab opens MORE")
local data = E.settingsFile:getUi()
data.compact = data.compact or {}
data.compact.tab = "about"
E.settingsFile:setUi(data)
cp:load()
M.steps(1)
eq(cp.tab, "more", "MORE")
eq(cp.pages.more.Visible, true, "its page shown")

section("MORE: Unload TASpectrum")
UIH.click(mp.unload.gui)
M.steps(5)
eq(getgenv().__TASpectrum, nil, "a click unloads TASpectrum")
finish()
