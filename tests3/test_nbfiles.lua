-- ================================================================================================
-- TASpectrum, NohBoard: the files (ui/nohboard/files). A NohBoard .zip put in TASpectrum/NohBoard is unpacked
-- once: only its keyboards folder's layouts, styles and pictures (never NohBoard's program files), with names
-- that can't leave the folder. Layouts are listed as "group/layout"; a style is looked for next to the layout,
-- then in keyboards/global; a broken file gives nil and a message (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local NbFiles = __T3("ui/nohboard/files")
local Deflate = __T3("persist/deflate")
local E = getgenv().__TASpectrum_T.engine
local http = M.services.HttpService

local function makeZip(list)
	local locals, central, off = {}, {}, 0
	for _, e in ipairs(list) do
		local name, data = e[1], e[2]
		local method, body = 0, data
		if e[3] then method, body = 8, Deflate.compress(data) end
		local lh = string.pack("<I4I2I2I2I2I2I4I4I4I2I2", 0x04034b50, 20, 0, method, 0, 0, 0, #body, #data, #name, 0) .. name .. body
		central[#central + 1] = string.pack("<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4", 0x02014b50, 20, 20, 0, method, 0, 0, 0,
			#body, #data, #name, 0, 0, 0, 0, 0, off) .. name
		locals[#locals + 1] = lh
		off = off + #lh
	end
	local cd = table.concat(central)
	return table.concat(locals) .. cd .. string.pack("<I4I2I2I2I2I4I4I2", 0x06054b50, 0, 0, #list, #list, #cd, off, 0)
end

local KB = '\239\187\191{ "Width": 100, "Height": 50, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
	.. '[ { "X": 0, "Y": 0 }, { "X": 40, "Y": 0 }, { "X": 40, "Y": 40 }, { "X": 0, "Y": 40 }, ], "KeyCodes": [ 87 ], "Text": "W", '
	.. '"ShiftText": "W", "ChangeOnCaps": false, "TextPosition": { "X": 20, "Y": 20 } }, ], }'
local STYLE = '{ "BackgroundColor": { "Red": 1, "Green": 2, "Blue": 3 }, "ElementStyles": [ ] }'
local GSTYLE = '{ "BackgroundColor": { "Red": 9, "Green": 9, "Blue": 9 }, "ElementStyles": [ ] }'
local zip = makeZip({
	{ "NohBoard-v1/NohBoard.exe", string.rep("MZ", 500), true },
	{ "NohBoard-v1/keyboards/", "" },
	{ "NohBoard-v1/keyboards/Normal/us/keyboard.json", KB, true },
	{ "NohBoard-v1/keyboards/Normal/us/dark.style", STYLE },
	{ "NohBoard-v1/keyboards/Normal/images/key.png", "\137PNG..." },
	{ "NohBoard-v1/keyboards/global/grey.style", GSTYLE },
	{ "NohBoard-v1/keyboards/../evil.json", "x" },
	{ "NohBoard-v1/keyboards/Normal/us/run.bat", "echo" },
})
local ROOT = "TASpectrum/NohBoard"
local function wipe(dir)
	-- (Real's delfolder takes everything in it; the mock's only the folder itself)
	for p in pairs(M.fs) do if p == dir or p:sub(1, #dir + 1) == dir .. "/" then M.fs[p] = nil end end
	for p in pairs(M.folders) do if p == dir or p:sub(1, #dir + 1) == dir .. "/" then M.folders[p] = nil end end
end
local nb = NbFiles.new(E.files)

section("unpacking a zip")
makefolder(ROOT)
writefile(ROOT .. "/NohBoard-v1.zip", zip)
local r = nb:importZips()
eq(r.files, 4, "the layout, two styles and the picture")
check(isfile(ROOT .. "/keyboards/Normal/us/keyboard.json"), "the layout")
eq(readfile(ROOT .. "/keyboards/Normal/us/keyboard.json"), KB, "unpacked exactly")
check(isfile(ROOT .. "/keyboards/Normal/images/key.png"), "the picture")
check(isfile(ROOT .. "/keyboards/global/grey.style"), "a global style")
check(not isfile(ROOT .. "/keyboards/Normal/us/run.bat"), "no other file types")
check(not isfile(ROOT .. "/evil.json") and not isfile("TASpectrum/evil.json"), "no name leaves the folder")
local n = 0
for p in pairs(M.fs) do if p:find("NohBoard.exe", 1, true) then n = n + 1 end end
eq(n, 0, "NohBoard's program isn't unpacked")
local again = nb:importZips()
eq(again.files, 0, "a zip is unpacked once")

section("listing")
local ls = nb:layouts()
eq(#ls, 1, "one layout")
eq(ls[1], "Normal/us", "group/layout")
local st = nb:styles("Normal/us")
eq(#st, 2, "its own style and the global one")
eq(st[1], "global/grey", "the global ones first (NohBoard's list)")
eq(st[2], "dark", "then its own")

section("loading")
local m = nb:load("Normal/us", "dark", http)
check(m ~= nil, "a model")
eq(m and m.background, Color3.fromRGB(1, 2, 3), "with the style")
local g = nb:load("Normal/us", "global/grey", http)
eq(g and g.background, Color3.fromRGB(9, 9, 9), "a global style")
local d = nb:load("Normal/us", "", http)
eq(d and d.background, Color3.fromRGB(0, 0, 100), "no style: NohBoard's default")
local x, why = nb:load("Normal/nope", "", http)
check(x == nil and why ~= nil, "a missing layout: nil and a message")
local y, why2 = nb:load("Normal/us", "nope", http)
check(y ~= nil and why2 ~= nil, "a missing style: the default and a message")
writefile(ROOT .. "/keyboards/Normal/us/keyboard.json", "{ broken")
local z, why3 = nb:load("Normal/us", "", http)
check(z == nil and why3 ~= nil, "a broken layout: nil and a message")
eq(nb:imagePath("Normal/us", "key.png"), ROOT .. "/keyboards/Normal/images/key.png", "pictures are in the group's images folder")
eq(nb:imagePath("Normal/us", "key.png", "dark"), ROOT .. "/keyboards/Normal/images/key.png", "a layout's own style: the group's images folder")
eq(nb:imagePath("Normal/us", "key.png", "global/grey"), ROOT .. "/keyboards/global/images/key.png", "a global style: global/images (NohBoard's GetStyleImagePath)")

section("a damaged zip")
writefile(ROOT .. "/bad.zip", "not a zip")
local rb = nb:importZips()
check(rb.error ~= nil, "a message")
eq(rb.files, 0, "nothing unpacked")
delfile(ROOT .. "/bad.zip")

-- (Real refuses to read files named .zip, live: "Forbidden file extension". Any other name works)
section("a zip under another name")
local Env = __T3("platform/env")
local realRead = Env.readfile
Env.readfile = function(p) if p:lower():sub(-4) == ".zip" then error("Forbidden file extension") end return realRead(p) end
-- (NohBoard's own download, put in as it is: renamed with renamefile, then read)
wipe(ROOT .. "/keyboards")
writefile(ROOT .. "/NohBoard-ReWrite-v1.3.0.zip", zip)
local rr = nb:importZips()
eq(rr.files, 4, "a .zip it can't read: renamed and unpacked")
eq(rr.error, nil, "no message")
check(isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin"), "now named .bin")
check(not isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.zip"), "the .zip name is gone")
check(isfile(ROOT .. "/keyboards/Normal/us/keyboard.json"), "its layout")
eq(nb:importZips().files, 0, "once")
delfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin")
delfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin.imported")
wipe(ROOT .. "/keyboards")
-- (an executor that can't rename it either: says to rename it by hand)
M.renameFail = "Forbidden file extension"
writefile(ROOT .. "/Other.zip", zip)
local rz = nb:importZips()
check(rz.error ~= nil and rz.error:find("rename", 1, true) ~= nil, "a .zip it can't read or rename: says to rename it (" .. tostring(rz.error) .. ")")
M.renameFail = nil
delfile(ROOT .. "/Other.zip")
wipe(ROOT .. "/keyboards")
writefile(ROOT .. "/NohBoard.bin", zip)
writefile(ROOT .. "/notes.txt", "just text")
local rn = nb:importZips()
eq(rn.files, 4, "a zip named NohBoard.bin is unpacked")
eq(rn.error, nil, "a file that isn't a zip is left alone")
check(isfile(ROOT .. "/keyboards/Normal/us/keyboard.json"), "its layout")
eq(nb:importZips().files, 0, "once")
-- (the keyboards folder deleted by hand after the import: unpacked again when asked to)
wipe(ROOT .. "/keyboards")
eq(#nb:layouts(), 0, "no layouts left")
eq(nb:importZips(true).files, 8, "again, when asked to (both zips in the folder, 4 files each)")
check(isfile(ROOT .. "/keyboards/Normal/us/keyboard.json"), "its layout is back")
Env.readfile = realRead
finish()
