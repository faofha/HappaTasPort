-- needs: ui
-- ================================================================================================
-- TASpectrum, picking the NohBoard layout and style from a list instead of typing them. Both rows stay text settings
-- (saved as before) marked `pick`; NohBoard gives their lists (E.nohboard:options): the layouts it finds in
-- TASpectrum/NohBoard ("group/layout"), and for the style NohBoard's default ("") then the layout's own styles and
-- the global ones. Tasability: a dropdown, scrolling past 8 entries. HappaTAS: a box that shows the choice; a
-- click opens a list under it, a click on an entry picks it (headless mock)
-- ================================================================================================
local function wipe(dir)
	-- (Real's delfolder takes everything in it; the mock's only the folder itself)
	for p in pairs(M.fs) do if p == dir or p:sub(1, #dir + 1) == dir .. "/" then M.fs[p] = nil end end
	for p in pairs(M.folders) do if p == dir or p:sub(1, #dir + 1) == dir .. "/" then M.folders[p] = nil end end
end
local KB = '{ "Width": 100, "Height": 50, "Elements": [] }'
local ROOT = "TASpectrum/NohBoard/keyboards"
local LAYOUTS = {}
for i = 1, 12 do
	local name = string.format("Normal/l%02d", i)
	LAYOUTS[#LAYOUTS + 1] = name
	makefolder(ROOT .. "/" .. name)
	M.fs[ROOT .. "/" .. name .. "/keyboard.json"] = KB
end
M.fs[ROOT .. "/Normal/l03/dark.style"] = "{}"
makefolder(ROOT .. "/global")
M.fs[ROOT .. "/global/neon.style"] = "{}"
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local statuses = {}
E.bus:on("status", function(t) statuses[#statuses + 1] = tostring(t) end)
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

section("the rows and their lists")
eq(Settings.byKey.nohboardLayout.pick, true, "Layout: picked from a list")
eq(Settings.byKey.nohboardStyle.pick, true, "Style: picked from a list")
eq(Settings.byKey.nohboardLayout.kind, "text", "still saved as text")
eq(table.concat(E.nohboard:options("nohboardLayout"), ","), table.concat(LAYOUTS, ","), "every layout, sorted")
s:set("nohboardLayout", "Normal/l03")
eq(table.concat(E.nohboard:options("nohboardStyle"), ","), ",dark,global/neon", "default, the layout's own, the global ones")
eq(E.nohboard:label("nohboardStyle", ""), "NohBoard's default", "the default's name")
eq(E.nohboard:label("nohboardLayout", ""), "None", "no layout yet")
eq(E.nohboard:label("nohboardLayout", "Normal/l03"), "Normal/l03", "a layout's name")
eq(#statuses, 0, "layouts found: nothing to say")

section("no keyboards yet")
local saved = {}
for p, c in pairs(M.fs) do if p:sub(1, #ROOT + 1) == ROOT .. "/" then saved[p] = c end end
wipe(ROOT)
eq(#E.nohboard:options("nohboardLayout"), 0, "an empty list")
check(#statuses == 1 and statuses[1]:find("TASpectrum/NohBoard", 1, true) ~= nil, "says where to put NohBoard's zip (" .. tostring(statuses[1]) .. ")")
makefolder(ROOT)
for p, c in pairs(saved) do
	local dir = p:match("^(.*)/[^/]+$")
	local acc = ""
	for seg in dir:gmatch("[^/]+") do acc = (acc == "" and seg) or (acc .. "/" .. seg); if not isfolder(acc) then makefolder(acc) end end
	M.fs[p] = c
end
statuses = {}
eq(#E.nohboard:options("nohboardLayout"), 12, "back")

section("unpacked before, keyboards folder gone")
-- (a stored zip with one layout, marked as unpacked; its keyboards folder deleted by hand)
local function storedZip(name, data)
	local lh = string.pack("<I4I2I2I2I2I2I4I4I4I2I2", 0x04034b50, 20, 0, 0, 0, 0, 0, #data, #data, #name, 0) .. name .. data
	local cd = string.pack("<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4", 0x02014b50, 20, 20, 0, 0, 0, 0, 0, #data, #data, #name, 0, 0, 0, 0, 0, 0) .. name
	return lh .. cd .. string.pack("<I4I2I2I2I2I4I4I2", 0x06054b50, 0, 0, 1, 1, #cd, #lh, 0)
end
wipe(ROOT)
M.fs["TASpectrum/NohBoard/NohBoard.bin"] = storedZip("keyboards/Gaming/wasd/keyboard.json", KB)
M.fs["TASpectrum/NohBoard/NohBoard.bin.imported"] = "1"
eq(table.concat(E.nohboard:options("nohboardLayout"), ","), "Gaming/wasd", "unpacked again")
eq(#statuses, 0, "nothing to say")
M.fs["TASpectrum/NohBoard/NohBoard.bin"], M.fs["TASpectrum/NohBoard/NohBoard.bin.imported"] = nil, nil
wipe(ROOT)
makefolder(ROOT)
for p, c in pairs(saved) do
	local dir = p:match("^(.*)/[^/]+$")
	local acc = ""
	for seg in dir:gmatch("[^/]+") do acc = (acc == "" and seg) or (acc .. "/" .. seg); if not isfolder(acc) then makefolder(acc) end end
	M.fs[p] = c
end
eq(#E.nohboard:options("nohboardLayout"), 12, "back again")

section("Tasability: a dropdown")
s:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
cp:showTab("settings")
M.steps(2)
local page = cp.settingsPage
local lay = page.rows.nohboardLayout and page.rows.nohboardLayout.part
check(lay ~= nil and lay.button ~= nil, "Layout: a dropdown button")
check(lay and lay.box == nil, "not a box to type in")
eq(lay and lay.valueLabel.Text, "Normal/l03", "shows the layout")
local function scrollTo(part)
	local sc = page.scroll
	sc.CanvasPosition = Vector2.new(0, math.max(0, part.gui.AbsolutePosition.Y - sc.AbsolutePosition.Y + sc.CanvasPosition.Y - 40))
	M.steps(1)
end
scrollTo(lay)
UIH.click(lay.button)
M.steps(1)
check(lay.list ~= nil, "a click opens the list")
local items, scroller = {}, nil
for _, d in ipairs(lay.list:GetDescendants()) do
	if d.Name == "Item" then items[#items + 1] = d end
	if d:IsA("ScrollingFrame") then scroller = d end
end
eq(#items, 12, "every layout in it")
check(scroller ~= nil and scroller.CanvasSize.Y.Offset > scroller.AbsoluteSize.Y, "12 entries: it scrolls")
local first = items[1]
UIH.click(first)
M.steps(1)
eq(s:get("nohboardLayout"), "Normal/l01", "a click on an entry picks it")
eq(lay.list, nil, "and closes the list")
eq(lay.valueLabel.Text, "Normal/l01", "shown")
s:set("nohboardLayout", "Normal/l03")
M.steps(1)
local sty = page.rows.nohboardStyle.part
eq(sty.valueLabel.Text, "NohBoard's default", "Style: the default's name")
scrollTo(sty)
UIH.click(sty.button)
M.steps(1)
local names = {}
for _, d in ipairs(sty.list:GetDescendants()) do if d.Name == "Label" then names[#names + 1] = d.Text end end
eq(table.concat(names, ","), "NohBoard's default,dark,global/neon", "the style list for Normal/l03")
local dark
for _, d in ipairs(sty.list:GetDescendants()) do if d.Name == "Label" and d.Text == "dark" then dark = d.Parent end end
UIH.click(dark)
M.steps(1)
eq(s:get("nohboardStyle"), "dark", "picked")
s:set("nohboardStyle", "")
cp:showTab("settings")

section("HappaTAS: a box with a list")
s:set("interface", "HappaTAS")
M.steps(2)
local rows = ui.classic.settingsRows
local r = rows.nohboardLayout
check(r ~= nil and r.pick ~= nil and r.pick:IsA("TextButton"), "Layout: a box to click")
eq(r and r.input, nil, "not a box to type in")
eq(r.pick.Text, "Normal/l03", "shows the layout")
r.pick.MouseButton1Click:Fire()
M.steps(1)
check(r.list ~= nil, "a click opens the list")
local buttons, sf = {}, nil
for _, d in ipairs(r.list:GetDescendants()) do
	if d:IsA("TextButton") then buttons[#buttons + 1] = d end
	if d:IsA("ScrollingFrame") then sf = d end
end
eq(#buttons, 12, "every layout in it")
check(sf ~= nil and sf.CanvasSize.Y.Offset > sf.Size.Y.Offset, "12 entries: it scrolls")
eq(buttons[5].Text, "Normal/l05", "in order")
buttons[5].MouseButton1Click:Fire()
M.steps(1)
eq(s:get("nohboardLayout"), "Normal/l05", "a click on an entry picks it")
eq(r.list, nil, "and closes the list")
eq(r.pick.Text, "Normal/l05", "shown")
s:set("nohboardLayout", "Normal/l03")
eq(r.pick.Text, "Normal/l03", "follows the store")
local st = rows.nohboardStyle
eq(st.pick.Text, "NohBoard's default", "Style: the default's name")
st.pick.MouseButton1Click:Fire()
M.steps(1)
local sb = {}
for _, d in ipairs(st.list:GetDescendants()) do if d:IsA("TextButton") then sb[#sb + 1] = d.Text end end
eq(table.concat(sb, ","), "NohBoard's default,dark,global/neon", "the style list")
st.pick.MouseButton1Click:Fire()
M.steps(1)
eq(st.list, nil, "a second click on the box closes it")
finish()
