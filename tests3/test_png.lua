-- ================================================================================================
-- TASpectrum: ui/nohboard/png (reads and writes PNG pictures, keys NohBoard's green screen out): pictures an
-- ordinary encoder wrote (Python's zlib, every row filter, RGB and RGBA), round trips, the green key-out values,
-- pictures it doesn't read (headless mock)
-- ================================================================================================
check(boot(3), "boots")
local Raw = __T3("ui/nohboard/png")
local function inThread(f, ...)
	local args, n = { ... }, select("#", ...)
	local res
	local co = coroutine.create(function() res = table.pack(pcall(f, table.unpack(args, 1, n))) end)
	coroutine.resume(co)
	local guard = 0
	while coroutine.status(co) ~= "dead" and guard < 100000 do
		M.step(1 / 60)
		guard = guard + 1
	end
	if not res.n or res[1] ~= true then error(res[2], 0) end
	return table.unpack(res, 2, res.n)
end
local function px(s, i) return s:byte(4 * i - 3), s:byte(4 * i - 2), s:byte(4 * i - 1), s:byte(4 * i) end
local function toList(s) local t = {} for i = 1, #s do t[i] = s:byte(i) end return table.concat(t, ",") end
local FX_RGBA = "\137PNG\013\010\026\010\000\000\000\013IHDR\000\000\000\004\000\000\000\005\008\006\000\000\000b\173M\219\000\000\000\015tEXtComment\000fixture\151\015\198X\000\000\000JIDATx\218c```\248o\195\203\240\186B\138\225\250\022u\134\195\140\236F \001\24970\204\004\020``7\146\007b; \142e`\230KahPR\176\251\166\164\224\007\196\177\223X\192*x\129*x\129*xc\025\000\138\002\018\201\017\183_1\000\000\000\000IEND\174B`\130"
local FX_RGBA_PX = { 0, 0, 0, 255, 60, 13, 0, 235, 120, 26, 0, 215, 180, 39, 0, 195, 7, 50, 0, 255, 67, 63, 31, 235, 127, 76, 62, 215, 187, 89, 93, 195, 14, 100, 0, 255, 74, 113, 62, 235, 134, 126, 124, 215, 194, 139, 186, 195, 21, 150, 0, 255, 81, 163, 93, 235, 141, 176, 186, 215, 201, 189, 23, 195, 28, 200, 0, 255, 88, 213, 124, 235, 148, 226, 248, 215, 208, 239, 116, 195 }
local FX_RGB = "\137PNG\013\010\026\010\000\000\000\013IHDR\000\000\000\003\000\000\000\002\008\002\000\000\000\018\022\241M\000\000\000\015tEXtComment\000fixture\151\015\198X\000\000\000\028IDATx\218cd\248\207\192%*\247\245\245C\022\134F\134\178\215I'55\001F\158\007b\166\191\167S\000\000\000\000IEND\174B`\130"
local FX_RGB_PX = { 0, 255, 0, 10, 20, 30, 255, 255, 255, 0, 128, 0, 128, 255, 128, 200, 40, 40 }

section("pictures an ordinary encoder wrote")
local p = inThread(Raw.decode, FX_RGBA)
check(p ~= nil, "RGBA, rows filtered 0 - 4: read")
if p then
	eq(p.width, 4, "width")
	eq(p.height, 5, "height")
	eq(toList(p.rgba), table.concat(FX_RGBA_PX, ","), "every pixel as written")
end
local q = inThread(Raw.decode, FX_RGB)
check(q ~= nil, "RGB, rows filtered 1 and 4: read")
if q then
	eq(q.width, 3, "width")
	eq(q.height, 2, "height")
	local want = {}
	for i = 1, #FX_RGB_PX, 3 do
		want[#want + 1] = FX_RGB_PX[i]; want[#want + 1] = FX_RGB_PX[i + 1]; want[#want + 1] = FX_RGB_PX[i + 2]; want[#want + 1] = 255
	end
	eq(toList(q.rgba), table.concat(want, ","), "every pixel, fully opaque")
end

section("round trip")
if p then
	local again = inThread(Raw.decode, inThread(Raw.encode, p.width, p.height, p.rgba))
	check(again ~= nil and again.width == 4 and again.height == 5 and again.rgba == p.rgba, "written and read back: the same")
end
do
	local t = {}
	for i = 1, 300 * 200 do t[i] = string.char(i % 256, (i * 7) % 256, (i * 13) % 256, (i * 3) % 256) end
	local big = table.concat(t)
	local file = inThread(Raw.encode, 300, 200, big)
	eq(file:sub(1, 8), "\137PNG\r\n\26\n", "starts with PNG's signature")
	local back = inThread(Raw.decode, file)
	check(back ~= nil and back.rgba == big, "300 x 200: written and read back the same")
end

section("the green screen keyed out")
if q then
	local k = Raw.keyGreen(q.rgba)
	local r, g, b, a = px(k, 1)
	eq(a, 0, "pure green: see-through")
	r, g, b, a = px(k, 2)
	eq(r .. "," .. g .. "," .. b .. "," .. a, "10,20,30,255", "a dark colour: unchanged")
	r, g, b, a = px(k, 3)
	eq(r .. "," .. g .. "," .. b .. "," .. a, "255,255,255,255", "white: unchanged")
	r, g, b, a = px(k, 4)
	check(r <= 2 and g <= 2 and b <= 2 and math.abs(a - 128) <= 2, "dark green (0,128,0): black, half see-through (" .. r .. "," .. g .. "," .. b .. "," .. a .. ")")
	r, g, b, a = px(k, 5)
	check(r >= 253 and g >= 253 and b >= 253 and math.abs(a - 128) <= 2, "pale green (128,255,128): white, half see-through (" .. r .. "," .. g .. "," .. b .. "," .. a .. ")")
	r, g, b, a = px(k, 6)
	eq(r .. "," .. g .. "," .. b .. "," .. a, "200,40,40,255", "red: unchanged")
end
eq(Raw.keyGreen(string.char(0, 255, 0, 100)):byte(4), 0, "green already half see-through: see-through")
eq(Raw.keyGreen(string.char(20, 24, 20, 255)), string.char(20, 24, 20, 255), "a grey with a hint of green: unchanged")
eq(Raw.keyGreen(string.char(66, 86, 77, 255)), string.char(66, 86, 77, 255), "a dark green-grey (NohBoard's wheels pictures): unchanged")
eq(Raw.isGreen(0, 255, 0), true, "pure green is the green screen")
eq(Raw.isGreen(30, 30, 30), false, "dark grey isn't")

section("written without compression (made at once, no yields)")
if p then
	local st = Raw.encodeStored(p.width, p.height, p.rgba)
	local back = inThread(Raw.decode, st)
	check(back ~= nil and back.rgba == p.rgba, "read back the same")
	local t = {}
	for i = 1, 200 * 100 do t[i] = string.char(i % 256, 3, 7, 255) end
	local big = table.concat(t)
	local b2 = inThread(Raw.decode, Raw.encodeStored(200, 100, big))
	check(b2 ~= nil and b2.rgba == big, "80 000 bytes (two stored blocks): read back the same")
end

section("the speed indicator's pointer: a 20-degree wedge")
do
	local w, h, px = Raw.wedge(64)
	eq(w, 64, "as long as asked")
	eq(h, 23, "2 x 64 x sin 10 degrees high, rounded up")
	local function alpha(x, y) return px:byte(4 * (y * w + x) + 4) end
	eq(alpha(60, 11), 255, "solid along its middle")
	eq(alpha(2, 0), 0, "nothing near its tip, off the middle")
	check(alpha(30, 9) > 0 and alpha(30, 5) == 0, "the slanted edge (" .. alpha(30, 9) .. ", " .. alpha(30, 5) .. ")")
	local area = 0
	for i = 4, #px, 4 do area = area + px:byte(i) / 255 end
	local want = 20 / 360 * math.pi * 64 * 64
	check(math.abs(area - want) / want < 0.02, "covers a 20-degree slice of a circle (" .. math.floor(area) .. " of " .. math.floor(want) .. " px)")
	eq(px:byte(4 * (11 * w + 60) + 1), 255, "white (the gradient colours it)")
end

section("pictures it doesn't read")
eq(inThread(Raw.decode, "not a png"), nil, "not a PNG")
eq(inThread(Raw.decode, FX_RGBA:sub(1, 60)), nil, "cut short")
do
	-- (colour type 3, a palette picture: NohBoard's zip has none; left as it is)
	local s = FX_RGB
	local ihdr = s:find("IHDR", 1, true)
	local pal = s:sub(1, ihdr + 12) .. "\3" .. s:sub(ihdr + 14)
	eq(inThread(Raw.decode, pal), nil, "a palette picture")
end
finish()
