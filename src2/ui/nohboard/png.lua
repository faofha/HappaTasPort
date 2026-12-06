-- ================================================================================================
--  PNG  (TASpectrum NohBoard): reads and writes PNG pictures in pure Luau, to key NohBoard's green screen out
--  of its style pictures (NohBoard's own pictures are drawn on pure green, (0, 255, 0), for OBS's chroma key).
--  decode: 8-bit RGB / RGBA, not interlaced (every picture in NohBoard's zip), any row filter; anything else
--  gives nil and the picture is used as it is. encode: RGBA, filter 0, through persist/deflate.
--  keyGreen: each pixel is taken as a colour over green and the green is taken away again (unmixing), so
--  pure green becomes see-through and the soft edges of an outline keep their own colour, half see-through.
-- ================================================================================================
local Deflate = import("persist/deflate")

local Png = {}

local band, bxor, rshift = bit32.band, bit32.bxor, bit32.rshift
local readu8, writeu8 = buffer.readu8, buffer.writeu8
local unpack, pack = string.unpack, string.pack

local SIG = "\137PNG\r\n\26\n"
Png.SIG = SIG
local YIELD = 65536 -- bytes between yields
local SOFT = 16 -- green this far above red and blue is still the picture's own colour (NohBoard's wheels pictures: dark green-greys up to 13)

local function pace(n, last)
	if n - last >= YIELD and coroutine.isyieldable() then
		task.wait()
		return n
	end
	return last
end

local CRC = {}
for i = 0, 255 do
	local c = i
	for _ = 1, 8 do
		if band(c, 1) == 1 then c = bxor(0xEDB88320, rshift(c, 1)) else c = rshift(c, 1) end
	end
	CRC[i] = c
end
local function crc32(s)
	local c = 0xFFFFFFFF
	for i = 1, #s do c = bxor(CRC[band(bxor(c, s:byte(i)), 255)], rshift(c, 8)) end
	return bxor(c, 0xFFFFFFFF)
end

local function adler32(b, n, noYield)
	local a, s, last = 1, 0, 0
	for i = 0, n - 1 do
		a = (a + readu8(b, i)) % 65521
		s = (s + a) % 65521
		if not noYield then last = pace(i, last) end
	end
	return s * 65536 + a
end

-- the picture as { width, height, rgba (a string, 4 bytes a pixel) }, or nil when it isn't one this reads
function Png.decode(data)
	if type(data) ~= "string" or data:sub(1, 8) ~= SIG then return nil end
	local pos, w, h, ctype = 9, nil, nil, nil
	local idat = {}
	while pos + 8 <= #data do
		local len, kind = unpack(">I4c4", data, pos)
		local body = data:sub(pos + 8, pos + 7 + len)
		if #body < len then return nil end
		if kind == "IHDR" then
			if len < 13 then return nil end
			local depth, interlace, _c, _f
			w, h, depth, ctype, _c, _f, interlace = unpack(">I4I4BBBBB", body)
			if depth ~= 8 or (ctype ~= 2 and ctype ~= 6) or interlace ~= 0 or w < 1 or h < 1 then return nil end
		elseif kind == "IDAT" then
			idat[#idat + 1] = body
		elseif kind == "IEND" then
			break
		end
		pos = pos + 12 + len
	end
	if not w or #idat == 0 then return nil end
	local z = table.concat(idat)
	if #z < 6 or band(z:byte(2), 0x20) ~= 0 then return nil end -- (a preset dictionary: never in a PNG)
	local ch = ctype == 6 and 4 or 3
	local stride = w * ch
	local ok, raw = pcall(Deflate.decompress, z:sub(3, -5), h * (1 + stride))
	if not ok or type(raw) ~= "string" then return nil end
	local src = buffer.fromstring(raw)
	local cur, prev = buffer.create(stride), buffer.create(stride)
	local out = buffer.create(w * h * 4)
	local o, last = 0, 0
	for y = 0, h - 1 do
		local base = y * (1 + stride)
		local f = readu8(src, base)
		if f > 4 then return nil end
		for x = 0, stride - 1 do
			local v = readu8(src, base + 1 + x)
			local a = x >= ch and readu8(cur, x - ch) or 0
			local b = readu8(prev, x)
			if f == 1 then
				v = v + a
			elseif f == 2 then
				v = v + b
			elseif f == 3 then
				v = v + math.floor((a + b) / 2)
			elseif f == 4 then
				local c = x >= ch and readu8(prev, x - ch) or 0
				local p = a + b - c
				local pa, pb, pc = math.abs(p - a), math.abs(p - b), math.abs(p - c)
				if pa <= pb and pa <= pc then v = v + a elseif pb <= pc then v = v + b else v = v + c end
			end
			writeu8(cur, x, band(v, 255))
		end
		if ch == 4 then
			buffer.copy(out, o, cur, 0, stride)
			o = o + stride
		else
			for x = 0, w - 1 do
				writeu8(out, o, readu8(cur, x * 3))
				writeu8(out, o + 1, readu8(cur, x * 3 + 1))
				writeu8(out, o + 2, readu8(cur, x * 3 + 2))
				writeu8(out, o + 3, 255)
				o = o + 4
			end
		end
		cur, prev = prev, cur
		last = pace(base, last)
	end
	return { width = w, height = h, rgba = buffer.tostring(out) }
end

local function chunk(kind, body)
	return pack(">I4", #body) .. kind .. body .. pack(">I4", crc32(kind .. body))
end

-- an RGBA picture as a PNG file
function Png.encode(w, h, rgba)
	local stride = w * 4
	local raw = buffer.create(h * (1 + stride))
	local src = buffer.fromstring(rgba)
	for y = 0, h - 1 do
		buffer.copy(raw, y * (1 + stride) + 1, src, y * stride, stride) -- (filter byte 0 stays 0)
	end
	local n = buffer.len(raw)
	local z = "\120\1" .. Deflate.compress(buffer.tostring(raw)) .. pack(">I4", adler32(raw, n))
	return SIG .. chunk("IHDR", pack(">I4I4BBBBB", w, h, 8, 6, 0, 0, 0)) .. chunk("IDAT", z) .. chunk("IEND", "")
end

-- an RGBA picture as a PNG file whose data isn't compressed (stored deflate blocks): made at once, never yields
-- (for small pictures TASpectrum draws itself)
function Png.encodeStored(w, h, rgba)
	local stride = w * 4
	local rows = {}
	for y = 0, h - 1 do rows[y + 1] = "\0" .. rgba:sub(y * stride + 1, (y + 1) * stride) end
	local raw = table.concat(rows)
	local blocks, n = {}, #raw
	local pos = 1
	repeat
		local part = raw:sub(pos, pos + 65534)
		pos = pos + #part
		blocks[#blocks + 1] = pack("<BI2I2", pos > n and 1 or 0, #part, 65535 - #part) .. part
	until pos > n
	local b = buffer.fromstring(raw)
	local z = "\120\1" .. table.concat(blocks) .. pack(">I4", adler32(b, n, true))
	return SIG .. chunk("IHDR", pack(">I4I4BBBBB", w, h, 8, 6, 0, 0, 0)) .. chunk("IDAT", z) .. chunk("IEND", "")
end

-- NohBoard's speed pointer (a 20-degree pie slice, FillPie(angle - 10, 20)) as white RGBA pixels: its tip in the middle
-- of the left edge, its arc reaching len px to the right; edges smoothed (4 x 4 samples a pixel)
function Png.wedge(len)
	local half = math.rad(10)
	local h = math.ceil(2 * len * math.sin(half))
	local px = buffer.create(len * h * 4)
	local tanH, r2 = math.tan(half), len * len
	for y = 0, h - 1 do
		for x = 0, len - 1 do
			local hit = 0
			for sy = 0, 3 do
				local oy = y + (sy + 0.5) / 4 - h / 2
				for sx = 0, 3 do
					local ox = x + (sx + 0.5) / 4
					if ox * ox + oy * oy <= r2 and math.abs(oy) <= ox * tanH then hit = hit + 1 end
				end
			end
			local i = (y * len + x) * 4
			writeu8(px, i, 255)
			writeu8(px, i + 1, 255)
			writeu8(px, i + 2, 255)
			writeu8(px, i + 3, math.floor(hit * 255 / 16 + 0.5))
		end
	end
	return len, h, buffer.tostring(px)
end

-- a colour over green with the green taken away: r, g, b and how much of it is there (0 - 1)
function Png.keyColor(r, g, b)
	local d = g - math.max(r, b)
	if d <= SOFT then return r, g, b, 1 end
	local k = 1 - d / 255
	if k <= 0.002 then return 0, 0, 0, 0 end
	local function f(v) return math.clamp(math.floor(v / k + 0.5), 0, 255) end
	return f(r), f(g - (1 - k) * 255), f(b), k
end

function Png.isGreen(r, g, b)
	return g - math.max(r, b) > SOFT
end

-- the green screen keyed out of RGBA pixels (a string, 4 bytes a pixel)
function Png.keyGreen(rgba)
	local b = buffer.fromstring(rgba)
	for i = 0, #rgba - 4, 4 do
		local r, g, bl = readu8(b, i), readu8(b, i + 1), readu8(b, i + 2)
		if g - math.max(r, bl) > SOFT then
			local nr, ng, nb, k = Png.keyColor(r, g, bl)
			writeu8(b, i, nr)
			writeu8(b, i + 1, ng)
			writeu8(b, i + 2, nb)
			writeu8(b, i + 3, math.floor(readu8(b, i + 3) * k + 0.5))
		end
	end
	return buffer.tostring(b)
end

return Png
