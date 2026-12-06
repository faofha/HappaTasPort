-- ================================================================================================
--  ICONS  (HappaTAS 3 ui): the phone buttons' icons (Pause / Play, Return, Look Around) as files. A Roblox image
--  takes ~0.5 s to show the first time in a session (live), a file through getcustomasset ~30 ms every time. The
--  PNGs are bundled (ui/classic/icondata) and written to HappaTasPort/Images once; a missing file, or one that
--  differs from the bundled copy, is written again. Without getcustomasset or the file functions, or if any step
--  fails, the Roblox image id as before.
-- ================================================================================================
local Env = import("platform/env")
local DATA = import("ui/classic/icondata")

local Icons = {}
Icons.FOLDER = "HappaTasPort/Images"

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VAL = {}
for i = 1, 64 do VAL[string.byte(B64, i)] = i - 1 end

-- base64 text -> bytes
function Icons.decode(s)
	local out, n = {}, 0
	for i = 1, #s - 3, 4 do
		local a, b, c, d = string.byte(s, i, i + 3)
		local v = VAL[a] * 262144 + VAL[b] * 4096 + (VAL[c] or 0) * 64 + (VAL[d] or 0)
		n = n + 1
		if c == 61 then -- "="
			out[n] = string.char(math.floor(v / 65536))
		elseif d == 61 then
			out[n] = string.char(math.floor(v / 65536), math.floor(v / 256) % 256)
		else
			out[n] = string.char(math.floor(v / 65536), math.floor(v / 256) % 256, v % 256)
		end
	end
	return table.concat(out)
end

local cache = {}
-- the bundled PNG's bytes
function Icons.bytes(name)
	local b = cache[name]
	if not b then
		b = Icons.decode(DATA[name].png)
		cache[name] = b
	end
	return b
end

-- the Image to use for an icon: the file's asset id, or the Roblox image id
function Icons.asset(name)
	local entry = DATA[name]
	local ok, id = pcall(function()
		if not (Env.getcustomasset and Env.writefile and Env.isfile and Env.readfile) then return nil end
		local path = Icons.FOLDER .. "/" .. name .. ".png"
		local data = Icons.bytes(name)
		if not Env.isfile(path) or Env.readfile(path) ~= data then
			if Env.makefolder and not (Env.isfolder and Env.isfolder(Icons.FOLDER)) then Env.makefolder(Icons.FOLDER) end
			Env.writefile(path, data)
		end
		return Env.getcustomasset(path)
	end)
	if ok and type(id) == "string" and id ~= "" then return id end
	return entry.id
end

return Icons
