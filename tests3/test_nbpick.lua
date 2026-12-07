-- needs: ui
-- ================================================================================================
-- TASpectrum, picking the NohBoard layout and style from a list instead of typing them. Both rows stay text settings
-- (saved as before) marked `pick`; NohBoard gives their lists (E.nohboard:options): the layouts it finds in
-- TASpectrum/NohBoard ("group/layout"), and for the style NohBoard's own list: the global styles ("global: name")
-- then the layout's own. Picking a layout keeps the style when the new layout's list has one of that name, else
-- takes the list's first, as NohBoard's Load Keyboard window does. Tasability: a dropdown, scrolling past 8 entries. HappaTAS: a box that shows the choice; a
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
M.fs[ROOT .. "/Normal/l05/dark.style"] = "{}"
M.fs[ROOT .. "/Normal/l05/light.style"] = "{}"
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
eq(table.concat(E.nohboard:options("nohboardStyle"), ","), "global/neon,dark", "the global ones, then the layout's own")
eq(E.nohboard:label("nohboardStyle", "global/neon"), "global: neon", "a global style's name, as NohBoard shows it")
eq(E.nohboard:label("nohboardStyle", "dark"), "dark", "the layout's own")
eq(E.nohboard:label("nohboardStyle", ""), "NohBoard's default", "the default's name")
eq(E.nohboard:label("nohboardLayout", ""), "None", "no layout yet")
eq(E.nohboard:label("nohboardLayout", "Normal/l03"), "Normal/l03", "a layout's name")
eq(#statuses, 0, "layouts found: nothing to say")

section("picking a layout picks the style as NohBoard does")
eq(s:get("nohboardStyle"), "global/neon", "a new layout: the list's first")
s:set("nohboardStyle", "dark")
s:set("nohboardLayout", "Normal/l05")
eq(s:get("nohboardStyle"), "dark", "the new layout has a style of that name: kept")
s:set("nohboardStyle", "light")
s:set("nohboardLayout", "Normal/l03")
eq(s:get("nohboardStyle"), "global/neon", "it hasn't: the list's first")
s:set("nohboardStyle", "dark")
s:set("nohboardLayout", "Normal/l01")
eq(s:get("nohboardStyle"), "global/neon", "only global styles there: the first")
wipe(ROOT .. "/global")
local only = E.nohboard:options("nohboardStyle")
check(#only == 1 and only[1] == "", "no styles at all: NohBoard's default only")
s:set("nohboardLayout", "Normal/l02")
eq(s:get("nohboardStyle"), "", "and it's picked")
makefolder(ROOT .. "/global")
M.fs[ROOT .. "/global/neon.style"] = "{}"
s:set("nohboardLayout", "Normal/l03")
s:set("nohboardStyle", "dark")

section("no keyboards yet")
local saved = {}
for p, c in pairs(M.fs) do if p:sub(1, #ROOT + 1) == ROOT .. "/" then saved[p] = c end end
wipe(ROOT)
eq(#E.nohboard:options("nohboardLayout"), 0, "an empty list")
-- (NohBoard's download is tried first: here it fails, test_nbdownload has the rest)
M.steps(3)
check(statuses[#statuses] and statuses[#statuses]:find("TASpectrum/NohBoard", 1, true) ~= nil, "says where to put NohBoard's zip (" .. tostring(statuses[#statuses]) .. ")")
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
eq(sty.valueLabel.Text, "global: neon", "Style: NohBoard's name for it")
scrollTo(sty)
UIH.click(sty.button)
M.steps(1)
local names = {}
for _, d in ipairs(sty.list:GetDescendants()) do if d.Name == "Label" then names[#names + 1] = d.Text end end
eq(table.concat(names, ","), "global: neon,dark", "the style list for Normal/l03")
local dark
for _, d in ipairs(sty.list:GetDescendants()) do if d.Name == "Label" and d.Text == "dark" then dark = d.Parent end end
UIH.click(dark)
M.steps(1)
eq(s:get("nohboardStyle"), "dark", "picked")
s:set("nohboardStyle", "global/neon")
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
eq(st.pick.Text, "global: neon", "Style: NohBoard's name for it")
st.pick.MouseButton1Click:Fire()
M.steps(1)
local sb = {}
for _, d in ipairs(st.list:GetDescendants()) do if d:IsA("TextButton") then sb[#sb + 1] = d.Text end end
eq(table.concat(sb, ","), "global: neon,dark", "the style list")
st.pick.MouseButton1Click:Fire()
M.steps(1)
eq(st.list, nil, "a second click on the box closes it")

section("a global style's pictures come from global/images")
local KEYKB = '{ "Width": 100, "Height": 50, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
	.. '[ { "X": 0, "Y": 0 }, { "X": 40, "Y": 0 }, { "X": 40, "Y": 40 }, { "X": 0, "Y": 40 } ], "KeyCodes": [ 87 ], "Text": "W", '
	.. '"ShiftText": "W", "ChangeOnCaps": false, "TextPosition": { "X": 20, "Y": 20 } } ] }'
makefolder(ROOT .. "/Pics")
makefolder(ROOT .. "/Pics/one")
M.fs[ROOT .. "/Pics/one/keyboard.json"] = KEYKB
M.fs[ROOT .. "/global/pic.style"] = '{ "DefaultKeyStyle": { "Loose": { "BackgroundImageFileName": "k.png" }, "Pressed": { "BackgroundImageFileName": "k.png" } } }'
makefolder(ROOT .. "/global/images")
M.fs[ROOT .. "/global/images/k.png"] = "_PNG"
s:set("showNohBoard", 1)
s:set("nohboardLayout", "Pics/one")
s:set("nohboardStyle", "global/pic")
M.steps(3)
local pic
for _, d in ipairs(game:GetDescendants()) do if d.Name == "Picture" and d:IsA("ImageLabel") and d.Visible then pic = d end end
check(pic ~= nil and pic.Image:find("global/images/k.png", 1, true) ~= nil, "the key shows global/images/k.png (" .. tostring(pic and pic.Image) .. ")")
s:set("showNohBoard", 0)

section("pictures as NohBoard picks them")
-- (NohBoard's KeyboardKeyDefinition.Render: the key's own style, else the style's DefaultKeyStyle, for Loose and
-- Pressed apart; KeySubStyle: a picture whose file is missing gives the colour; the style's background picture
-- covers the keyboard)
local function key(id, x)
	return '{ "__type": "KeyboardKey", "Id": ' .. id .. ', "Boundaries": [ { "X": ' .. x .. ', "Y": 0 }, { "X": ' .. (x + 40)
		.. ', "Y": 0 }, { "X": ' .. (x + 40) .. ', "Y": 40 }, { "X": ' .. x .. ', "Y": 40 } ], "KeyCodes": [ ' .. (64 + id)
		.. ' ], "Text": "K", "ShiftText": "K", "ChangeOnCaps": false, "TextPosition": { "X": ' .. (x + 20) .. ', "Y": 20 } }'
end
makefolder(ROOT .. "/Pics/two")
M.fs[ROOT .. "/Pics/two/keyboard.json"] = '{ "Width": 200, "Height": 50, "Elements": [ ' .. key(1, 0) .. ', ' .. key(2, 50) .. ', ' .. key(3, 100) .. ' ] }'
M.fs[ROOT .. "/Pics/two/tex.style"] = '{ "BackgroundImageFileName": "bg.png", '
	.. '"DefaultKeyStyle": { "Loose": { "BackgroundImageFileName": "up.png" }, "Pressed": { "BackgroundImageFileName": "down.png" } }, '
	.. '"ElementStyles": [ { "Key": 1, "Value": { "Loose": { "BackgroundImageFileName": "one.png" } } }, '
	.. '{ "Key": 2, "Value": { "Loose": { "BackgroundImageFileName": "gone.png" }, "Pressed": { "BackgroundImageFileName": "twodown.png" } } } ] }'
makefolder(ROOT .. "/Pics/images")
for _, f in ipairs({ "bg.png", "up.png", "down.png", "one.png", "twodown.png" }) do M.fs[ROOT .. "/Pics/images/" .. f] = "_PNG" end
s:set("showNohBoard", 1)
s:set("nohboardLayout", "Pics/two")
s:set("nohboardStyle", "tex")
M.steps(3)
local ov = E.nohboard.overlay
local function shown(k, down)
	k.down = down
	ov:paint(k)
	local f = k.img and k.img.Visible and k.img.Image:match("([^/]+)$") or "colour"
	k.down = false
	ov:paint(k)
	return f
end
local byId = {}
for _, k in ipairs(ov and ov.keys or {}) do byId[k.el.id] = k end
eq(byId[1] and shown(byId[1], false), "one.png", "key 1 loose: its own picture")
eq(byId[1] and shown(byId[1], true), "down.png", "key 1 pressed: none of its own, the default's")
eq(byId[2] and shown(byId[2], false), "colour", "key 2 loose: its picture is missing, the colour")
eq(byId[2] and shown(byId[2], true), "twodown.png", "key 2 pressed: its own")
eq(byId[3] and shown(byId[3], false), "up.png", "key 3: the default's loose picture")
eq(byId[3] and shown(byId[3], true), "down.png", "and pressed")
eq(ov and ov.bgImage and ov.bgImage.Image:match("([^/]+)$"), "bg.png", "the keyboard's background picture")
eq(ov and ov.bgImage and ov.bgImage.Size, UDim2.fromScale(1, 1), "covering the whole keyboard")
eq(byId[1] and byId[1].img.Size, UDim2.fromScale(1, 1), "a key's picture covers the key")
s:set("showNohBoard", 0)

section("pictures with long paths (Real: at most 51 characters on dzr's PC)")
-- (NohBoard's pictures sit deep, e.g. TASpectrum/NohBoard/keyboards/joao7yt/images/keyb.png = 53: copied to a short
-- path first, the copy loaded)
M.customAssetMax = 40 -- (51 on dzr's PC; less where Roblox sits in a longer folder)
E.nohboard.assets = {}
s:set("showNohBoard", 1)
M.steps(3)
ov = E.nohboard.overlay
byId = {}
for _, k in ipairs(ov and ov.keys or {}) do byId[k.el.id] = k end
local img1 = byId[1] and byId[1].img.Visible and byId[1].img.Image or ""
check(img1:find("rbxasset://custom/", 1, true) == 1, "key 1 has a picture (" .. img1 .. ")")
local copy = img1:gsub("^rbxasset://custom/", "")
check(#copy <= 30, "loaded from a short path (" .. copy .. ")")
eq(M.fs[copy], "_PNG", "an exact copy of one.png")
eq(byId[3] and shown(byId[3], true), byId[1] and shown(byId[1], true), "the same picture, the same copy")
check(ov.bgImage ~= nil and ov.bgImage.Image ~= "", "the background picture too")


M.customAssetMax = nil
s:set("showNohBoard", 0)

section("the green screen removed (on by default)")
-- (NohBoard's pictures and some styles' backgrounds are pure green for OBS's chroma key: a keyed copy of each
-- picture is made in the background, TASpectrum/nb/<8 hex>.png, and loaded on the next rebuild; a file that isn't
-- a PNG this reads is used as it is)
local Png = __T3("ui/nohboard/png")
eq(s:get("nohboardRemoveGreen"), 1, "on by default")
local GREEN_WHITE = Png.encode(2, 1, string.char(0, 255, 0, 255, 255, 255, 255, 255))
M.fs[ROOT .. "/Pics/images/one.png"] = GREEN_WHITE
M.fs[ROOT .. "/Pics/two/green.style"] = '{ "BackgroundColor": { "Red": 0, "Green": 255, "Blue": 0 }, '
	.. '"DefaultKeyStyle": { "Loose": { "BackgroundImageFileName": "up.png" } }, '
	.. '"ElementStyles": [ { "Key": 1, "Value": { "Loose": { "BackgroundImageFileName": "one.png" } } } ] }'
E.nohboard.assets = {}
s:set("nohboardStyle", "green")
s:set("showNohBoard", 1)
M.steps(3)
for _ = 1, 60 do M.steps(1) end -- (the keyed copy is made in the background)
ov = E.nohboard.overlay
byId = {}
for _, k in ipairs(ov and ov.keys or {}) do byId[k.el.id] = k end
local function pic(id)
	local k = byId[id]
	return k and k.img.Visible and k.img.Image:gsub("^rbxasset://custom/", "") or "colour"
end
local keyed = pic(1)
check(keyed:match("^TASpectrum/nb/%x+%.png$") ~= nil, "key 1: a keyed copy (" .. keyed .. ")")
local got = M.fs[keyed] and Png.decode(M.fs[keyed])
check(got ~= nil, "the copy is a PNG")
if got then
	eq(got.rgba:byte(4), 0, "its green pixel is see-through")
	eq(got.rgba:sub(5, 8), string.char(255, 255, 255, 255), "its white pixel stays white")
end
eq(M.fs[ROOT .. "/Pics/images/one.png"], GREEN_WHITE, "NohBoard's own file is untouched")
eq(pic(3):match("([^/]+)$"), "up.png", "a file that isn't a PNG this reads: used as it is")
eq(ov and ov.root.BackgroundTransparency, 1, "a pure green background: see-through")
s:set("nohboardBackgroundTransparency", 40)
M.steps(2)
eq(ov.root.BackgroundTransparency, 1, "still see-through with Background Transparency set")
s:set("nohboardBackgroundTransparency", 0)
s:set("nohboardOwnColors", 1)
M.steps(2)
eq(ov.root.BackgroundTransparency, 0, "Own Colours: its own background colour, solid")
s:set("nohboardOwnColors", 0)
s:set("nohboardRemoveGreen", 0)
M.steps(3)
ov = E.nohboard.overlay
byId = {}
for _, k in ipairs(ov and ov.keys or {}) do byId[k.el.id] = k end
eq(pic(1):match("([^/]+)$"), "one.png", "off: NohBoard's own picture")
eq(ov and ov.root.BackgroundTransparency, 0, "off: the green background")
eq(ov and ov.root.BackgroundColor3, Color3.fromRGB(0, 255, 0), "in its own colour")
s:set("nohboardRemoveGreen", 1)
M.steps(3)
ov = E.nohboard.overlay
byId = {}
for _, k in ipairs(ov and ov.keys or {}) do byId[k.el.id] = k end
eq(pic(1), keyed, "on again: the copy made before, at once")
s:set("showNohBoard", 0)

section("the mouse speed indicator as NohBoard draws it")
-- (its pointer is a 20-degree wedge picture TASpectrum writes once, TASpectrum/nb/wedge1.png; the speed is smoothed as
-- NohBoard does, from the TAS's own frames while testing or paused)
makefolder(ROOT .. "/Pics/mouse")
M.fs[ROOT .. "/Pics/mouse/keyboard.json"] = '{ "Width": 100, "Height": 100, "Elements": [ { "__type": "MouseSpeedIndicator", '
	.. '"Id": 9, "Location": { "X": 50, "Y": 50 }, "Radius": 20 } ] }'
s:set("nohboardLayout", "Pics/mouse")
s:set("showNohBoard", 1)
M.steps(3)
ov = E.nohboard.overlay
local ptr = ov and ov.root:FindFirstChild("Speed9Pointer")
eq(ptr and ptr.ClassName, "ImageLabel", "the pointer is a wedge picture")
eq(ptr and ptr.Image, "rbxasset://custom/TASpectrum/nb/wedge1.png", "loaded from TASpectrum/nb")
local w = M.fs["TASpectrum/nb/wedge1.png"] and Png.decode(M.fs["TASpectrum/nb/wedge1.png"])
check(w ~= nil and w.width == 64, "a PNG TASpectrum wrote")
local FT = 1 / 60
local function fakeTl(moveAt)
	return { version = 1, get = function(_, col, f) return col == "FrameTime" and FT or nil end, getList = function() return nil end,
		getN = function(_, col, f) local x = 0 for i = 1, f do x = x + moveAt(i) end return x, 0 end }
end
local steady = fakeTl(function() return 2 end)
local vx = E.nohboard:speedAt(steady, 200)
check(math.abs(vx - 120) < 1, "2 px a frame at 60 FPS: 120 px/s (" .. vx .. ")")
vx = E.nohboard:speedAt(steady, 50)
check(math.abs(vx - 120) < 1, "after a jump back: the same (" .. vx .. ")")
local stop = fakeTl(function(i) return i <= 100 and 2 or 0 end)
check(E.nohboard:speedAt(stop, 101) > 50, "just stopped: still fading out")
eq(E.nohboard:speedAt(stop, 130), 0, "half a second later: 0")
local jump = fakeTl(function(i) return i == 100 and 30 or 0 end)
local a, b, c = E.nohboard:speedAt(jump, 99), E.nohboard:speedAt(jump, 101), E.nohboard:speedAt(jump, 112)
check(a == 0 and b > 100 and c == 0, "one jump shows up, then fades (" .. a .. ", " .. b .. ", " .. c .. ")")
check(E.nohboard:speedAt(jump, 101) == b, "paused on a frame: the same each time")
local played = 0
for f = 90, 101 do played = E.nohboard:speedAt(jump, f) end
check(played > 100, "played frame by frame up to it: the jump shows too (" .. played .. ")")
for f = 102, 112 do played = E.nohboard:speedAt(jump, f) end
eq(played, 0, "and fades out")

section("live keys: typing and Show All Keys")
do
	local InputsM = __T3("world/inputs")
	local function idOf(kc) return InputsM.idOf({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = kc }) end
	local H, A, T = idOf(Enum.KeyCode.H), idOf(Enum.KeyCode.Z), idOf(Enum.KeyCode.T) -- (T: the Forward control)
	local ovl = E.nohboard.overlay
	local shownKeys = {}
	local realUpdate = ovl.update
	ovl.update = function(o2, held, ...) shownKeys = held or {}; return realUpdate(o2, held, ...) end
	E.modes:request("idle"); M.steps(2)
	eq(s:get("nohboardAllKeys"), 0, "Show All Keys: off by default")
	eq(s:get("nohboardMouseSmoothing"), 50, "Mouse Smoothing: 50 ms by default")
	M.pressKey(Enum.KeyCode.H); M.pressKey(Enum.KeyCode.T); M.steps(2)
	check(shownKeys[H] == true, "a key held: shown")
	check(not shownKeys[T], "a control key: not shown (not recorded)")
	M.releaseKey(Enum.KeyCode.H); M.releaseKey(Enum.KeyCode.T); M.steps(2)
	-- typing in a text box (chat): Inputs records nothing, the keyboard shows the real keys
	local box = Instance.new("TextBox"); box.Parent = M.player.PlayerGui
	M.focus(box)
	M.pressKey(Enum.KeyCode.Z, true); M.steps(2)
	check(shownKeys[A] == true, "typing: the key typed shown")
	check(not E.inputs.held[A], "(and not recorded)")
	M.releaseKey(Enum.KeyCode.Z, true); M.steps(2)
	check(not shownKeys[A], "typing: released, gone")
	M.focus(nil); M.steps(2)
	-- Show All Keys: control keys too
	s:set("nohboardAllKeys", 1)
	M.pressKey(Enum.KeyCode.T); M.steps(2)
	check(shownKeys[T] == true, "Show All Keys: a control key shown")
	M.releaseKey(Enum.KeyCode.T); M.steps(2)
	check(not shownKeys[T], "and gone when released")
	s:set("nohboardAllKeys", 0)
	M.pressKey(Enum.KeyCode.T); M.steps(2)
	check(not shownKeys[T], "off again: not shown")
	M.releaseKey(Enum.KeyCode.T); M.steps(2)
	ovl.update = nil
end
s:set("showNohBoard", 0)
finish()
