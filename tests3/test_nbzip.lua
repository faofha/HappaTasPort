-- ================================================================================================
-- TASpectrum, NohBoard: reading a .zip (persist/zip). The central directory lists the entries; an entry is
-- read from its local header, stored (method 0) or deflated (method 8, persist/deflate). Anything that isn't
-- a zip, or an entry that doesn't come out at its listed size, gives nil and a message, never an error
-- (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local Zip = __T3("persist/zip")
local Deflate = __T3("persist/deflate")

-- a zip of { name, data, deflated? } (a name ending in / is a folder)
local function makeZip(list, comment)
	local locals, central, off = {}, {}, 0
	for _, e in ipairs(list) do
		local name, data = e[1], e[2]
		local method, body = 0, data
		if e[3] then method, body = 8, Deflate.compress(data) end
		if e[4] then method = e[4] end -- (any method number, the data as it is)
		local lh = string.pack("<I4I2I2I2I2I2I4I4I4I2I2", 0x04034b50, 20, 0, method, 0, 0, 0, #body, #data, #name, 4)
			.. name .. "\0\0\0\0" .. body
		central[#central + 1] = string.pack("<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4", 0x02014b50, 20, 20, 0, method, 0, 0, 0,
			#body, #data, #name, 0, 0, 0, 0, 0, off) .. name
		locals[#locals + 1] = lh
		off = off + #lh
	end
	local cd = table.concat(central)
	comment = comment or ""
	return table.concat(locals) .. cd .. string.pack("<I4I2I2I2I2I4I4I2", 0x06054b50, 0, 0, #list, #list, #cd, off, #comment) .. comment
end

local big = string.rep("{ \"Elements\": [ 1, 2, 3 ] }\n", 400)
local data = makeZip({
	{ "keyboards/", "" },
	{ "keyboards/Normal/us/keyboard.json", big, true },
	{ "keyboards/global/default.style", "{ \"x\": 1 }" },
	{ "NohBoard.exe", string.rep("\0\1", 300), true },
}, "a comment at the end")

section("the directory")
local z, why = Zip.open(data)
check(z ~= nil, "opens: " .. tostring(why))
eq(z and #z.names, 4, "four entries")
eq(z and z.names[2], "keyboards/Normal/us/keyboard.json", "in order")
eq(z and z.entries["keyboards/Normal/us/keyboard.json"].size, #big, "its size")
eq(z and z.entries["keyboards/"].folder, true, "a folder entry")

section("reading entries")
eq(Zip.read(z, data, "keyboards/Normal/us/keyboard.json"), big, "a deflated entry")
eq(Zip.read(z, data, "keyboards/global/default.style"), "{ \"x\": 1 }", "a stored entry")
eq(Zip.read(z, data, "NohBoard.exe"), string.rep("\0\1", 300), "binary data")
local none, msg = Zip.read(z, data, "nope.json")
check(none == nil and msg ~= nil, "a missing entry: nil and a message")

section("not a zip / damaged")
local a, am = Zip.open("not a zip at all")
check(a == nil and am ~= nil, "not a zip: nil and a message")
local b, bm = Zip.open("")
check(b == nil and bm ~= nil, "empty: nil and a message")
-- the deflated entry's bytes changed
local pos = data:find("keyboards/Normal/us/keyboard.json", 1, true) + #"keyboards/Normal/us/keyboard.json" + 4
local broken = data:sub(1, pos + 2) .. "\255\255\255\255" .. data:sub(pos + 7)
local zb = Zip.open(broken)
local ok, r, rm = pcall(Zip.read, zb, broken, "keyboards/Normal/us/keyboard.json")
check(ok and r == nil and rm ~= nil, "a damaged entry: nil and a message, no error (" .. tostring(rm) .. ")")
-- an unknown method
local odd = makeZip({ { "x.bin", "abc", false, 12 } })
local zo = Zip.open(odd)
local o, om = Zip.read(zo, odd, "x.bin")
check(o == nil and om ~= nil, "an unknown method: nil and a message")
finish()
