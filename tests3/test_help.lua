-- needs: ui
-- ================================================================================================
-- HappaTAS 3, phase 5b: the Help window: every V2.38.17 help topic has a home, keys shown are the bound
-- ones, search, the missing executor functions (Env.notes); the credits are in the About window (test_pages)
-- ================================================================================================
-- (getconnections taken away for the first run: Env.notes says what that switches off)
local savedGC = getconnections
getconnections = nil
check(boot(30), "boots without getconnections")
local T = getgenv().__HappaTAS3_T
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
T = getgenv().__HappaTAS3_T
E = T.engine
Env = __T3("platform/env")
HelpText = __T3("ui/win/helptext")
ui = E.ui
guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
hw = UIH.hosted(E, "help")
hw:show("missing")
M.steps(1)
eq(hw.body.Text, "None: every feature is available", "nothing missing")

section("every V2 help topic has a home")
local V2_TITLES = {
	"Idle", "Create", "Unpause", "Pause", "Back/Forward", "Test", "Optimize TAS", "Delete TAS",
	"Back/Forward 1 Frame", "Return", "Unpause 1 Frame", "Look Around", "Lock Camera (Mode)", "Show Stats (Mode)",
	"Restart When Testing", "Stats Text Size", "Playback Speed", "Interpolate Playback", "MicroProfiler",
	"Death & Respawn Recording", "Tool Actions Support", "Button & Obby Mechanism Sync",
	"Speed Hack (Slow Motion)", "EToH Kit Objects",
	"Saving and Loading", "Merging a TAS", "Keyboard and Mouse Inputs", "Client Objects", "Executor Port Settings",
}
-- (V3.1: Mouse UV Normalization and Frustum Culling & Sandboxing are no settings any more: always on)
local topics = HelpText.topics(E)
local homeless = {}
for _, title in ipairs(V2_TITLES) do
	local found = false
	for _, t in ipairs(topics) do
		if t.title:lower():find(title:lower(), 1, true) or t.body:lower():find(title:lower(), 1, true) then found = true end
	end
	if not found then homeless[#homeless + 1] = title end
end
eq(#homeless, 0, "every title found (" .. table.concat(homeless, ", ") .. ")")
local new = { "HappaTAS interface", "Tasability interface", "Library", "Inspector", "Common problems", "Missing executor functions" }
for _, title in ipairs(new) do
	local found = false
	for _, t in ipairs(topics) do if t.title:find(title, 1, true) then found = true end end
	check(found, "a topic for " .. title)
end
check(#hw.topicRows == #topics, "one row per topic in the list")
do
	-- (V3.12: the New interface is gone: no topic speaks of it, its Dock, its timeline bar or Classic)
	local traces = {}
	for _, t in ipairs(topics) do
		local all = (t.title .. " " .. t.body)
		for _, w in ipairs({ "New interface", "Dock", "timeline bar", "Classic", "the New, " }) do
			if all:find(w, 1, true) then traces[#traces + 1] = t.id .. ":" .. w end
		end
	end
	eq(#traces, 0, "no trace of the New interface (" .. table.concat(traces, " ") .. ")")
end
do
	local limits = false
	for _, t in ipairs(topics) do if t.id == "problems" and t.body:find("Known limits", 1, true) then limits = true end end
	check(limits, "the known limits are in Common problems")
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
check(hw.title.Text:find("Library", 1, true) ~= nil, "its title")

section("what's new (phase 7; the About window shows it since V3.1)")
do
	local list = HelpText.topics(E)
	local function topicById(id)
		for _, t in ipairs(list) do if t.id == id then return t end end
		return nil
	end
	-- (V3.1: the log is ui/updatelog, test_updatelog; the version 3.1)
	eq(__T3("config").VERSION, "3.13", "version 3.13")
	eq(HelpText.WHATS_NEW, nil, "no What's new list in Help any more")
	-- (review, phase 7: spec 13 measured the engine a little slower than V2 live; only saving is faster)
	local v3 = __T3("ui/updatelog").ENTRIES
	local function logEntry(v) for _, e in ipairs(__T3("ui/updatelog").ENTRIES) do if e.heading:sub(-#v - 3) == " - " .. v then return e end end end
	for _, e in ipairs({ v3[1], v3[2], v3[3], v3[4], v3[5] }) do
		for _, item in ipairs(e.bullets) do check(not item:lower():find("faster frames", 1, true), "no faster-frames claim: " .. item) end
	end
	check(table.concat(logEntry("V3.0").bullets, "\n"):find("faster saving", 1, true) ~= nil, "says what is faster: saving")
	local start = topicById("start")
	local u = start and start.body:find("unload HappaTAS first", 1, true)
	local d = start and start.body:find("delete HappaTasPort/Settings3.json", 1, true)
	check(u ~= nil and d ~= nil and u < d, "converting V2's settings again: unload first, then delete the file")
	check(start ~= nil and start.body:find("If you used V2", 1, true) ~= nil, "only for players who had V2")
end

section("only characters every font has")
local okChars = { [utf8.char(215)] = true, [utf8.char(9660)] = true, [utf8.char(8592)] = true, [utf8.char(8230)] = true,
	[utf8.char(8226)] = true }
local bad = {}
for _, t in ipairs(HelpText.topics(E)) do
	for _, s in ipairs({ t.title, t.body }) do
		for _, c in utf8.codes(s) do
			local ch = utf8.char(c)
			if c > 126 and not okChars[ch] then bad[#bad + 1] = t.id .. ":" .. ch end
			if c < 32 and c ~= 10 then bad[#bad + 1] = t.id .. ":ctrl" .. c end
		end
	end
end
eq(#bad, 0, "ASCII and × ▼ ← … • only (" .. table.concat(bad, " ") .. ")")
section("Unload HappaTAS from the Help window (review, phase 7: the new interface had no Unload)")
do
	local hw = UIH.hosted(E, "help")
	check(hw ~= nil and hw.unload ~= nil, "the Help window has an Unload button")
	eq(hw and hw.unload and hw.unload.label.Text, "Unload HappaTAS", "its label")
	if hw and hw.unload then
		UIH.click(hw.unload.gui)
		M.steps(5)
	end
	eq(getgenv().__HappaTAS3, nil, "a click unloads HappaTAS")
end
finish()
