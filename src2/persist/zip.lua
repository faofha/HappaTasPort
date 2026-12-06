-- ================================================================================================
--  ZIP  (TASpectrum persist): reads .zip files (for NohBoard's keyboards). The end record points at the
--  central directory, which lists every entry's name, method, sizes and local header; an entry's data starts
--  after its local header (its own name and extra lengths). Stored (0) and deflated (8, persist/deflate)
--  entries are read; anything else, or data that doesn't come out at the listed size, gives nil and a
--  message, never an error.
-- ================================================================================================
local Deflate = import("persist/deflate")

local Zip = {}

local EOCD, CENTRAL, LOCAL = 0x06054b50, 0x02014b50, 0x04034b50
local unpack = string.unpack

-- the end of central directory record: searched from the end (a comment of up to 65535 bytes may follow)
local function findEnd(data)
	local last = #data - 21
	local first = math.max(1, last - 65535)
	for i = last, first, -1 do
		if data:byte(i) == 0x50 and unpack("<I4", data, i) == EOCD then return i end
	end
	return nil
end

-- { names = { in order }, entries = { name -> { method, csize, size, header, folder } } }, or nil and why
function Zip.open(data)
	if type(data) ~= "string" or #data < 22 then return nil, "not a zip file" end
	local e = findEnd(data)
	if not e then return nil, "not a zip file" end
	local ok, res = pcall(function()
		local count, cdSize, cdOff = select(5, unpack("<I4I2I2I2I2I4I4", data, e))
		local p = cdOff + 1
		local z = { names = {}, entries = {} }
		for _ = 1, count do
			local sig, _, _, flags, method, _, _, _, csize, size, nlen, xlen, clen, _, _, _, off = unpack("<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4", data, p)
			if sig ~= CENTRAL then error("damaged directory") end
			local name = data:sub(p + 46, p + 45 + nlen)
			z.names[#z.names + 1] = name
			z.entries[name] = { method = method, csize = csize, size = size, header = off + 1, folder = name:sub(-1) == "/",
				encrypted = bit32.band(flags, 1) == 1 }
			p = p + 46 + nlen + xlen + clen
		end
		if p - (cdOff + 1) > cdSize + 1 then error("damaged directory") end
		return z
	end)
	if not ok then return nil, "damaged zip: " .. tostring(res) end
	return res
end

-- the entry's contents, or nil and why
function Zip.read(z, data, name)
	local en = z and z.entries[name]
	if not en then return nil, "no " .. tostring(name) .. " in the zip" end
	if en.encrypted then return nil, name .. " is encrypted" end
	local ok, res = pcall(function()
		local sig, _, _, _, _, _, _, _, _, nlen, xlen = unpack("<I4I2I2I2I2I2I4I4I4I2I2", data, en.header)
		if sig ~= LOCAL then error("damaged entry") end
		local start = en.header + 30 + nlen + xlen
		local raw = data:sub(start, start + en.csize - 1)
		if #raw ~= en.csize then error("cut short") end
		if en.method == 0 then
			if #raw ~= en.size then error("wrong size") end
			return raw
		elseif en.method == 8 then
			local out = Deflate.decompress(raw, en.size)
			if type(out) ~= "string" or #out ~= en.size then error("wrong size") end
			return out
		end
		error("unsupported method " .. en.method)
	end)
	if not ok then return nil, name .. ": " .. tostring(res) end
	return res
end

return Zip
