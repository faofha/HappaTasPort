-- needs: ui
-- ================================================================================================
-- TASpectrum, phase 5b: the Help texts: each interface's own topics, every name in them real, keys shown are the bound
-- ones, search, the missing executor functions (Env.notes); the credits are in the About window (test_pages)
-- ================================================================================================
-- (getconnections taken away for the first run: Env.notes says what that switches off)
local savedGC = getconnections
getconnections = nil
check(boot(30), "boots without getconnections")
local T = getgenv().__TASpectrum_T
local E = T.engine
local Env = __T3("platform/env")
local HelpText = __T3("ui/win/helptext")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("missing executor functions (Env.notes)")
local function noted(text)
	for _, n in ipairs(Env.notes) do if n == text then return true end end
	return false
end
check(noted("getconnections unavailable; the kit's frame listeners keep real time"), "the Kit Clock note is in Env.notes")
local ui = E.ui
local hw = UIH.hosted(E, "help")
check(hw ~= nil, "the Help window (Tasability's HELP tab)")
eq(E.modalOpen(), true, "it frees the mouse")
hw:show("missing")
M.steps(1)
check(hw.body.Text:find("getconnections unavailable", 1, true) ~= nil, "the topic lists it")
local count = #Env.notes
Env.debugNote("getconnections unavailable; the kit's frame listeners keep real time")
eq(#Env.notes, count, "each note once")

-- (everything back: a fresh run)
getconnections = savedGC
check(boot(30), "boots with everything")
T = getgenv().__TASpectrum_T
E = T.engine
Env = __T3("platform/env")
HelpText = __T3("ui/win/helptext")
ui = E.ui
guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
hw = UIH.hosted(E, "help")
hw:show("missing")
M.steps(1)
eq(hw.body.Text, "None: every feature is available.", "nothing missing")

section("each interface has the topics that fit it (3.5)")
local topics = HelpText.topics(E, "Tasability")
local happa = HelpText.topics(E, "HappaTAS")
local function ids(list) local o = {}; for _, t in ipairs(list) do o[t.id] = t end return o end
local tb, hp = ids(topics), ids(happa)
for _, id in ipairs({ "start", "modes", "pause", "time", "test", "merge", "camera", "inputs", "nohboard", "world", "speed",
	"trajectory", "physics", "pathfinder", "menu", "profiler", "problems", "missing" }) do
	check(tb[id] ~= nil and hp[id] ~= nil, "both have " .. id)
end
check(tb.library ~= nil and hp.library == nil, "the Library: Tasability only")
check(hp.saves ~= nil and tb.saves == nil, "the save slots: HappaTAS only")
check(tb.inspector ~= nil and hp.inspector == nil and hp.stats ~= nil, "the Inspector: Tasability, stats: HappaTAS")
check(tb.menu.body ~= hp.menu.body, "each its own menu's topic")
eq(#hw.topicRows, #topics, "one row per topic in the list")

section("nothing that isn't there: every control has a place, every name is a real one")
local Controls = __T3("engine/controls")
for name, list in pairs({ Tasability = topics, HappaTAS = happa }) do
	local all, bad = "", {}
	for _, t in ipairs(list) do
		all = all .. t.body
		if t.body:find("?", 1, true) or t.body:find("{", 1, true) then bad[#bad + 1] = t.id end
		for _, word in ipairs({ "TAS Timeline", "Dock", "Classic", "New interface", "Compact", "sounds", "Diagnostics" }) do
			if (t.title .. t.body):find(word, 1, true) then bad[#bad + 1] = t.id .. ":" .. word end
		end
	end
	eq(#bad, 0, name .. ": no unknown name, nothing gone (" .. table.concat(bad, ", ") .. ")")
	local unnamed = {}
	for _, ct in ipairs(Controls.LIST) do
		if not all:find("[" .. E.controls:get(ct.key) .. "]", 1, true) then unnamed[#unnamed + 1] = ct.key end
	end
	eq(#unnamed, 0, name .. ": every control is explained (" .. table.concat(unnamed, ", ") .. ")")
	for _, key in ipairs({ "speedHack", "syncClientObjects", "showTrajectory", "showTasPath", "glideManipulation", "searchPower", "showNohBoard",
		"interface", "recordDeath", "recordTools", "playbackSpeed", "lockCameraPaused", "ignoreGameProcessed", "statsTextSize" }) do
		check(all:find(__T3("engine/settings").byKey[key].name, 1, true) ~= nil, name .. " names " .. key)
	end
end

section("keys are live")
E.controls:set("pause", "P")
M.steps(1)
hw:show("pause")
M.steps(1)
check(hw.body.Text:find("[P]", 1, true) ~= nil, "the Pause topic shows P")
E.controls:set("pause", "Left Click")
M.steps(1)
hw:show("pause")
M.steps(1)
check(hw.body.Text:find("[Left Click]", 1, true) ~= nil, "and Left Click again")
check(hw.body.Text:find("{key:", 1, true) == nil, "no placeholder left")

section("search")
UIH.typeInto(hw.search.box, "merge", false)
M.steps(1)
check(#hw.listed > 0 and #hw.listed < #topics, "some topics, not all (" .. #hw.listed .. ")")
local all = true
for _, t in ipairs(hw.listed) do
	if not (t.title:lower():find("merge", 1, true) or t.body:lower():find("merge", 1, true)) then all = false end
end
check(all, "each one mentions merge")
local visibleRows = 0
for _, r in ipairs(hw.topicRows) do if r.gui.Visible then visibleRows = visibleRows + 1 end end
eq(visibleRows, #hw.listed, "only those rows show")
UIH.typeInto(hw.search.box, "", false)
M.steps(1)
eq(#hw.listed, #topics, "cleared: every topic")

section("click a topic")
local row
for _, r in ipairs(hw.topicRows) do if r.id == "library" then row = r end end
check(row ~= nil, "a Library row")
if row then
	hw.list.CanvasPosition = Vector2.new(0, math.max(0, row.gui.Position.Y.Offset - 10))
	M.steps(1)
	UIH.click(row.gui)
end
M.steps(1)
eq(hw.shown, "library", "shows the clicked topic")
check(hw.title.Text:upper():find("LIBRARY", 1, true) ~= nil, "its title (the section's capitals)")

section("what's new (phase 7; the About window shows it since V3.1)")
do
	local list = HelpText.topics(E, "Tasability")
	local function topicById(id)
		for _, t in ipairs(list) do if t.id == id then return t end end
		return nil
	end
	-- (V3.1: the log is ui/updatelog, test_updatelog; the version 3.1)
	eq(__T3("config").VERSION, "3.5", "version 3.5")
	eq(HelpText.WHATS_NEW, nil, "no What's new list in Help any more")
	local fresh = topicById("problems")
	local u = fresh and fresh.body:find("unload TASpectrum", 1, true)
	local d = fresh and fresh.body:find("delete TASpectrum/Settings3.json", 1, true)
	check(u ~= nil and d ~= nil and u < d, "starting fresh: unload first, then delete the file")
end

section("only characters every font has")
local okChars = { [utf8.char(215)] = true, [utf8.char(9660)] = true, [utf8.char(8592)] = true, [utf8.char(8230)] = true,
	[utf8.char(8226)] = true }
local bad = {}
for _, t in ipairs(HelpText.topics(E, "Tasability")) do
	for _, s in ipairs({ t.title, t.body }) do
		for _, c in utf8.codes(s) do
			local ch = utf8.char(c)
			if c > 126 and not okChars[ch] then bad[#bad + 1] = t.id .. ":" .. ch end
			if c < 32 and c ~= 10 then bad[#bad + 1] = t.id .. ":ctrl" .. c end
		end
	end
end
eq(#bad, 0, "ASCII and × ▼ ← … • only (" .. table.concat(bad, " ") .. ")")
section("Unload TASpectrum from the Help window (review, phase 7: the new interface had no Unload)")
do
	local hw = UIH.hosted(E, "help")
	check(hw ~= nil and hw.unload ~= nil, "the Help window has an Unload button")
	eq(hw and hw.unload and hw.unload.label.Text, "Unload TASpectrum", "its label")
	if hw and hw.unload then
		UIH.click(hw.unload.gui)
		M.steps(5)
	end
	eq(getgenv().__TASpectrum, nil, "a click unloads TASpectrum")
end
finish()
