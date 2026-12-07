-- ================================================================================================
-- TASpectrum, NohBoard: its keyboards are downloaded by themselves (ui/nohboard/files, nohboard). Turned on (or
-- the layout list opened) with no keyboards in TASpectrum/NohBoard, NohBoard's own release zip is downloaded once
-- from NohBoard's GitHub page (game:HttpGet) into TASpectrum/NohBoard and unpacked as a zip put there by hand;
-- with no layout chosen yet, joao7yt/fps is picked. Never while NohBoard is off, never when keyboards are there,
-- one try a session; a failed or wrong download says how to do it by hand and leaves nothing behind (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local NbFiles = __T3("ui/nohboard/files")
local Deflate = __T3("persist/deflate")
local E = getgenv().__TASpectrum_T.engine
local s = E.settings
local nb = E.nohboard
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local core = M.services.CoreGui
local statuses = {}
E.bus:on("status", function(t) statuses[#statuses + 1] = tostring(t) end)
local function said(pat)
	for _, t in ipairs(statuses) do if t:find(pat) then return true end end
	return false
end

local function makeZip(list)
	local locals, central, off = {}, {}, 0
	for _, e in ipairs(list) do
		local name, data = e[1], e[2]
		local body = Deflate.compress(data)
		local lh = string.pack("<I4I2I2I2I2I2I4I4I4I2I2", 0x04034b50, 20, 0, 8, 0, 0, 0, #body, #data, #name, 0) .. name .. body
		central[#central + 1] = string.pack("<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4", 0x02014b50, 20, 20, 0, 8, 0, 0, 0,
			#body, #data, #name, 0, 0, 0, 0, 0, off) .. name
		locals[#locals + 1] = lh
		off = off + #lh
	end
	local cd = table.concat(central)
	return table.concat(locals) .. cd .. string.pack("<I4I2I2I2I2I4I4I2", 0x06054b50, 0, 0, #list, #list, #cd, off, 0)
end
local KB = '{ "Width": 100, "Height": 50, "Elements": [ { "__type": "KeyboardKey", "Id": 0, "Boundaries": '
	.. '[ { "X": 0, "Y": 0 }, { "X": 40, "Y": 0 }, { "X": 40, "Y": 40 }, { "X": 0, "Y": 40 } ], "KeyCodes": [ 87 ], "Text": "W", '
	.. '"ShiftText": "W", "ChangeOnCaps": false, "TextPosition": { "X": 20, "Y": 20 } } ] }'
local ZIP = makeZip({
	{ "NohBoard-ReWrite-v1.3.0/NohBoard.exe", string.rep("MZ", 100) },
	{ "NohBoard-ReWrite-v1.3.0/keyboards/joao7yt/fps/keyboard.json", KB },
	{ "NohBoard-ReWrite-v1.3.0/keyboards/Normal/us_intl/keyboard.json", KB },
})
local ROOT = "TASpectrum/NohBoard"
local URL = "https://github.com/ThoNohT/NohBoard/releases/download/v1.3.0/NohBoard-ReWrite-v1.3.0.zip"
local function wipe()
	for p in pairs(M.fs) do if p:sub(1, #ROOT + 1) == ROOT .. "/" then M.fs[p] = nil end end
	for p in pairs(M.folders) do if p == ROOT or p:sub(1, #ROOT + 1) == ROOT .. "/" then M.folders[p] = nil end end
end
local function asked() local n = 0; for _, u in ipairs(M.httpLog) do if u == URL then n = n + 1 end end; return n end
local function gui() return core:FindFirstChild("TASpectrumNohBoard") end
local function drawn()
	local g = gui()
	local k = g and g:FindFirstChild("NohBoard", true)
	return k ~= nil and k:FindFirstChild("Key0") ~= nil
end

section("the link: NohBoard's own release")
eq(NbFiles.URL, URL, "NohBoard v1.3.0 from github.com/ThoNohT/NohBoard")

section("NohBoard off: nothing downloaded")
wipe()
M.http[URL] = ZIP
M.httpDelay = 3
M.steps(10)
eq(asked(), 0, "no download while NohBoard is off")

section("turned on with no keyboards: downloaded once, unpacked, a layout picked")
s:set("showNohBoard", 1)
M.steps(2)
eq(asked(), 1, "downloaded")
check(said("[Dd]ownloading NohBoard"), "says it is downloading")
M.steps(10)
check(isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin"), "saved in TASpectrum/NohBoard (as .bin: Real won't read .zip)")
check(isfile(ROOT .. "/keyboards/joao7yt/fps/keyboard.json"), "unpacked")
eq(s:get("nohboardLayout"), "joao7yt/fps", "joao7yt/fps picked")
check(drawn(), "the keyboard is drawn")
check(said("NohBoard downloaded"), "says it is done")
s:set("showNohBoard", 0); M.steps(3)
s:set("showNohBoard", 1); M.steps(10)
eq(asked(), 1, "not downloaded again")

section("keyboards there (copied by hand): nothing downloaded")
nb.fetched = nil
s:set("showNohBoard", 0); M.steps(3)
s:set("showNohBoard", 1); M.steps(10)
eq(asked(), 1, "no download")

section("a layout chosen before: kept")
wipe()
nb.fetched = nil
s:set("showNohBoard", 0); M.steps(3)
s:set("nohboardLayout", "Normal/us_intl")
s:set("showNohBoard", 1); M.steps(15)
eq(asked(), 2, "downloaded (the chosen layout's files were missing)")
eq(s:get("nohboardLayout"), "Normal/us_intl", "the chosen layout kept")
check(drawn(), "and drawn")

section("the layout list opened with no keyboards")
wipe()
nb.fetched = nil
s:set("showNohBoard", 0); M.steps(3)
s:set("nohboardLayout", "")
nb:options("nohboardLayout")
M.steps(10)
eq(asked(), 3, "downloaded")
check(#nb:options("nohboardLayout") == 2, "both layouts listed")

section("a failed download: says how to do it by hand, tried once")
wipe()
nb.fetched = nil
statuses = {}
s:set("nohboardLayout", "")
M.http[URL] = { error = "HTTP 403" }
s:set("showNohBoard", 1); M.steps(10)
eq(asked(), 4, "tried")
check(said("TASpectrum/NohBoard"), "says where to put the zip by hand")
check(not isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin"), "nothing saved")
s:set("showNohBoard", 0); M.steps(3)
s:set("showNohBoard", 1); M.steps(10)
eq(asked(), 4, "not tried again this session")

section("a download that isn't NohBoard's zip: nothing kept")
local function try(body)
	wipe()
	M.http[URL] = body
	M.httpDelay = nil
	local ok = nb.files:download(function(url) return pcall(function() return game:HttpGet(url) end) end)
	return ok, isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin")
end
local ok, kept = try("<html>rate limited</html>")
check(not ok and not kept, "a web page: refused")
ok, kept = try(makeZip({ { "x/readme.txt", "hi" } }))
check(not ok and not kept, "a zip with no keyboards: refused, removed")
ok, kept = try(ZIP)
check(ok and kept, "NohBoard's zip: kept")

section("Unload during a download: nothing written after")
wipe()
nb.fetched = nil
s:set("showNohBoard", 0); M.steps(3)
M.http[URL] = ZIP
M.httpDelay = 5
s:set("showNohBoard", 1); M.steps(1)
getgenv().__TASpectrum.Unload()
M.steps(10)
check(not isfile(ROOT .. "/NohBoard-ReWrite-v1.3.0.bin"), "nothing saved after Unload")
finish()
