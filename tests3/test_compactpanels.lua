-- needs: ui
-- ================================================================================================
-- TASpectrum, Tasability's pages and side panels (LIBRARY, INSPECTOR): built when first shown, open only while they
-- show, inside their frames; the title-bar search over SETTINGS and PHYSICS (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local function handlers()
	local n = 0
	for _, list in pairs(T.pipe.stages) do n = n + #list end
	return n
end
E.settings:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
local firstHandlers = handlers()

section("the side panels are built when they first show")
eq(cp.panels.library.obj, nil, "not before")
cp:showTab("settings")
cp:showTab("help")
cp:showTab("more")
cp:showTab("controls")
cp:setPanel("library", true)
cp:setPanel("inspector", true)
M.steps(2)
for _, id in ipairs({ "library", "inspector" }) do check(cp.panels[id].obj ~= nil, id .. " built") end
check(ui.settingsWin == nil and ui.helpWin == nil, "no New windows (V3.12)")

section("SETTINGS")
local sw = cp.settingsPage
check(sw.rows.accentColor ~= nil, "the accent row")
local leaked = {}
for _, def in ipairs(Settings.SCHEMA) do if def.newOnly and sw.rows[def.key] then leaked[#leaked + 1] = def.key end end
eq(#leaked, 0, "no New-only rows (" .. table.concat(leaked, ", ") .. ")")
check(sw.scroll:IsDescendantOf(cp.pages.settings), "inside the SETTINGS tab")

section("the title-bar search")
cp:showTab("controls")
UIH.typeInto(cp.search.box, "accent", false)
M.steps(1)
eq(cp.tab, "settings", "typing shows SETTINGS")
eq(sw.rows.accentColor.gui.Visible, true, "the accent row matches")
eq(sw.rows.textSize.gui.Visible, false, "Text size doesn't")
-- (Review Focus 2: typing never fires a TASpectrum key)
cp.search.box:CaptureFocus()
M.steps(1)
UIH.key(Enum.KeyCode.Two)
M.steps(2)
eq(E.mode, 1, "the Create key while typing in the search: still Idle")
cp.search.box:ReleaseFocus()
UIH.typeInto(cp.search.box, "", false)
M.steps(1)
eq(sw.rows.textSize.gui.Visible, true, "cleared: every row again")

section("the search finds what PHYSICS has (3.5)")
UIH.typeInto(cp.search.box, "glide chance", false)
M.steps(1)
eq(cp.tab, "physics", "a word only PHYSICS has shows it")
eq(cp.physicsPage.rows.glideChance.gui.Visible, true, "with the row")
UIH.typeInto(cp.search.box, "accent", false)
M.steps(1)
eq(cp.tab, "settings", "and back to SETTINGS")
UIH.typeInto(cp.search.box, "", false)
M.steps(1)

section("Help, More, Library, Inspector")
check(#cp.helpPage.topicRows > 5, "HELP lists the topics")
check(UIH.find(cp.pages.more, "CREDITS") ~= nil, "MORE has the credits")
check(cp.panels.library.obj.list:IsDescendantOf(cp.panels.library.body), "the Library in the left panel")
check(cp.panels.inspector.obj.list:IsDescendantOf(cp.panels.inspector.body), "the Inspector in the right panel")
eq(cp.panels.library.obj.open, true, "the Library open")
do
	-- (every button, the name box and the menus inside the panel)
	local lw = cp.panels.library.obj
	local f = cp.panels.library.body
	local fx, fw = f.AbsolutePosition.X, f.AbsoluteSize.X
	local out = {}
	local function inside(name, g)
		local x, w = g.AbsolutePosition.X, g.AbsoluteSize.X
		if x < fx - 0.5 or x + w > fx + fw + 0.5 then out[#out + 1] = name end
	end
	for key, b in pairs(lw.buttons) do inside(key, b.gui) end
	inside("name field", lw.nameField.gui)
	inside("move menu", lw.moveDrop.gui)
	inside("search", lw.search.gui)
	inside("sort", lw.sortDrop.gui)
	inside("folder", lw.folderDrop.gui)
	inside("new folder", lw.newFolder.gui)
	inside("delete folder", lw.deleteFolder.gui)
	eq(#out, 0, "the Library fits its panel (" .. table.concat(out, ", ") .. ")")
	local ys = {}
	local all = { list = { gui = lw.list }, name = lw.nameField, move = lw.moveDrop, search = lw.search, sort = lw.sortDrop,
		folder = lw.folderDrop, plus = lw.newFolder, x = lw.deleteFolder, info = { gui = lw.info }, run = { gui = lw.run } }
	for key, b in pairs(lw.buttons) do all[key] = b end
	for key, b in pairs(all) do ys[#ys + 1] = { key, b.gui.AbsolutePosition, b.gui.AbsoluteSize } end
	local overlap = {}
	for i = 1, #ys do
		for j = i + 1, #ys do
			local a, b = ys[i], ys[j]
			if a[2].X < b[2].X + b[3].X and b[2].X < a[2].X + a[3].X and a[2].Y < b[2].Y + b[3].Y and b[2].Y < a[2].Y + a[3].Y then
				overlap[#overlap + 1] = a[1] .. "/" .. b[1]
			end
		end
	end
	eq(#overlap, 0, "nothing overlaps (" .. table.concat(overlap, ", ") .. ")")
end
cp:setPanel("library", false)
eq(cp.panels.library.obj.open, false, "closed with the panel")

section("rebinding then switching (Review Focus 2)")
local keyRow = cp.keys.rows.idle
check(keyRow ~= nil, "a key row")
if keyRow then
	cp:showTab("controls")
	M.steps(1)
	UIH.click(keyRow.gui.AbsolutePosition + Vector2.new(10, 11))
	M.steps(1)
	eq(E.typing.rebinding, true, "a click on a key starts the wait")
end
E.settings:set("interface", "HappaTAS")
M.steps(2)
eq(E.typing.rebinding == true, false, "the switch ends the wait for a key")
eq(cp.keys.rebind.waiting, nil, "and the key list stops waiting")

section("Tasability -> TASpectrum -> Tasability (Review Focus 4)")
local rowsBefore = 0
for _ in pairs(sw.rows) do rowsBefore = rowsBefore + 1 end
E.settings:set("interface", "Tasability")
M.steps(2)
E.settings:set("interface", "HappaTAS")
M.steps(2)
E.settings:set("interface", "Tasability")
M.steps(2)
check(cp.settingsPage == sw, "the same SETTINGS page")
local rowsAfter = 0
for _ in pairs(sw.rows) do rowsAfter = rowsAfter + 1 end
eq(rowsAfter, rowsBefore, "no duplicated rows")
local n = 0
for _, ch in ipairs(cp.pages.settings:GetChildren()) do if ch.Name == "SettingsPage" then n = n + 1 end end
eq(n, 1, "one SETTINGS page")
cp:setPanel("inspector", false)
M.steps(1)
eq(handlers(), firstHandlers, "no extra pipeline handlers with the same panels shut (" .. handlers() .. " vs " .. firstHandlers .. ")")
finish()
