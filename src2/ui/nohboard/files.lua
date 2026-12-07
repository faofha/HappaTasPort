-- ================================================================================================
--  NOHBOARD FILES  (TASpectrum ui): NohBoard's keyboards in TASpectrum/NohBoard/keyboards (a keyboards folder
--  copied there by hand works as it is). A NohBoard zip put in TASpectrum/NohBoard is unpacked once (a
--  "<name>.imported" file marks it), under any name: Real refuses to read files named .zip ("Forbidden file
--  extension", live), so a zip is known by its first bytes (PK 3 4) and NohBoard.bin works; a .zip it can't read is
--  renamed to .bin first (renamefile), so NohBoard's download can go in as it is. Only the files under its
--  keyboards folder, and only layouts (.json), styles (.style) and pictures; every folder / file name goes
--  through Files.cleanName and ".." is refused, so nothing can land outside the folder. NohBoard keeps
--  layouts in keyboards/<group>/<layout>/keyboard.json, a layout's styles next to it, styles for every layout
--  in keyboards/global, and pictures in keyboards/<group>/images.
-- ================================================================================================
local Files = import("platform/files")
local Zip = import("persist/zip")
local Layout = import("ui/nohboard/layout")

local NbFiles = {}
NbFiles.__index = NbFiles

local ROOT = "TASpectrum/NohBoard"
local KB = ROOT .. "/keyboards"
NbFiles.ROOT, NbFiles.KB = ROOT, KB
local KEEP = { json = true, style = true, png = true, jpg = true, jpeg = true, bmp = true, gif = true }

function NbFiles.new(files)
	return setmetatable({ files = files }, NbFiles)
end

-- the path under keyboards/ an entry goes to, or nil
local function target(name)
	local rel = name:gsub("\\", "/"):match("keyboards/(.+)$")
	if not rel or rel:sub(-1) == "/" then return nil end
	local ext = (rel:match("%.([%w]+)$") or ""):lower()
	if not KEEP[ext] then return nil end
	local parts = {}
	for seg in rel:gmatch("[^/]+") do
		if seg == ".." or seg == "." then return nil end
		local c = Files.cleanName(seg)
		if not c or c ~= seg then return nil end
		parts[#parts + 1] = c
	end
	if #parts < 2 then return nil end
	return table.concat(parts, "/")
end

-- unpacks every zip not unpacked yet (again = every zip, also the ones unpacked before: their keyboards folder may
-- be gone): { files = n, error = first problem or nil }
function NbFiles:importZips(again)
	local files = self.files
	local out = { files = 0 }
	if not files:isFolder(ROOT) then files:makeFolder(ROOT) end
	for _, name in ipairs(files:listFiles(ROOT)) do
		local lower = name:lower()
		local isZip = lower:sub(-4) == ".zip"
		if lower:sub(-9) ~= ".imported" and (again or not files:exists(ROOT .. "/" .. name .. ".imported")) then
			local data, rerr = files:read(ROOT .. "/" .. name)
			if isZip and not data then
				-- (a .zip Real won't read: the same file named .bin can be read; nothing is replaced)
				local bin = name:sub(1, -5) .. ".bin"
				if not files:exists(ROOT .. "/" .. bin) and files:rename(ROOT .. "/" .. name, ROOT .. "/" .. bin) then
					local d2 = files:read(ROOT .. "/" .. bin)
					if d2 then name, data, isZip = bin, d2, false end
				end
			end
			-- (a zip under any name: Real refuses to read files named .zip, "Forbidden file extension")
			local looks = type(data) == "string" and data:sub(1, 4) == "PK\3\4"
			local z, why
			if looks then z, why = Zip.open(data) end
			if isZip and not data then
				out.error = out.error or (name .. " can't be read here (" .. tostring(rerr) .. "): rename it to NohBoard.bin, or copy its keyboards folder into " .. ROOT)
			elseif not looks and not isZip then
				-- (not a zip: left alone)
			elseif not z then
				out.error = out.error or (name .. ": " .. tostring(why or "not a zip file"))
			else
				local n = 0
				for _, en in ipairs(z.names) do
					local rel = target(en)
					if rel then
						local body, err = Zip.read(z, data, en)
						if body then
							files:makeFolder(KB .. "/" .. (rel:match("^(.*)/[^/]+$") or ""))
							if files:write(KB .. "/" .. rel, body) then n = n + 1 end
						else
							out.error = out.error or err
						end
					end
				end
				out.files = out.files + n
				files:write(ROOT .. "/" .. name .. ".imported", tostring(n))
			end
		end
	end
	return out
end

-- NohBoard's own release (GPL-2.0, github.com/ThoNohT/NohBoard), downloaded by itself when there are no keyboards
-- (nohboard.lua): saved under its own name as .bin (Real refuses to read .zip files) and unpacked like a zip put
-- here by hand. Each user gets it from NohBoard's page; TASpectrum ships none of NohBoard's files
NbFiles.URL = "https://github.com/ThoNohT/NohBoard/releases/download/v1.3.0/NohBoard-ReWrite-v1.3.0.zip"
NbFiles.SAVED = ROOT .. "/NohBoard-ReWrite-v1.3.0.bin"
NbFiles.DEFAULT_LAYOUT = "joao7yt/fps"
-- get(url) -> ok, body (Env.httpGet; it yields). true, or false and why; a download that isn't a zip with
-- keyboards in it is not kept. stillWanted() false (Unload meanwhile): nothing is written
function NbFiles:download(get, stillWanted)
	local ok, body = get(NbFiles.URL)
	if stillWanted and not stillWanted() then return false, "stopped" end
	if not ok then return false, "the download failed (" .. tostring(body):sub(1, 60) .. ")" end
	if type(body) ~= "string" or body:sub(1, 4) ~= "PK\3\4" or not Zip.open(body) then
		return false, "the download wasn't NohBoard's zip"
	end
	local files = self.files
	if not files:isFolder(ROOT) then files:makeFolder(ROOT) end
	if not files:write(NbFiles.SAVED, body) then return false, "couldn't save it in " .. ROOT end
	self:importZips()
	if #self:layouts() == 0 then
		files:delete(NbFiles.SAVED)
		files:delete(NbFiles.SAVED .. ".imported")
		return false, "the download had no keyboards in it"
	end
	return true
end

-- every layout as "group/layout", sorted
function NbFiles:layouts()
	local files, out = self.files, {}
	for _, g in ipairs(files:listFolders(KB)) do
		if g ~= "global" then
			for _, l in ipairs(files:listFolders(KB .. "/" .. g)) do
				if files:exists(KB .. "/" .. g .. "/" .. l .. "/keyboard.json") then out[#out + 1] = g .. "/" .. l end
			end
		end
	end
	table.sort(out)
	return out
end

local function styleNames(files, folder, prefix, out)
	local names = {}
	for _, f in ipairs(files:listFiles(folder)) do
		if f:lower():sub(-6) == ".style" then names[#names + 1] = f:sub(1, -7) end
	end
	table.sort(names)
	for _, s in ipairs(names) do out[#out + 1] = prefix .. s end
end

-- a layout's styles in NohBoard's order (its Load Keyboard window): "global/<name>" first, then the layout's own
function NbFiles:styles(layout)
	local out = {}
	styleNames(self.files, KB .. "/global", "global/", out)
	if layout and layout ~= "" then styleNames(self.files, KB .. "/" .. layout, "", out) end
	return out
end

local function safe(s)
	s = tostring(s or "")
	return s ~= "" and not s:find("..", 1, true) and not s:find("\\", 1, true)
end

-- the model to draw, or nil and why (a style that can't be read: NohBoard's default and why)
function NbFiles:load(layout, style, http)
	if not safe(layout) then return nil, "no layout chosen" end
	local text = self.files:read(KB .. "/" .. layout .. "/keyboard.json")
	if not text then return nil, "no layout " .. layout end
	local kb, why = Layout.decode(text, http)
	if not kb then return nil, layout .. ": " .. why end
	local st, note = nil, nil
	if style and style ~= "" then
		if not safe(style) then
			note = "style " .. tostring(style) .. " not found"
		else
			local path = style:sub(1, 7) == "global/" and (KB .. "/" .. style .. ".style") or (KB .. "/" .. layout .. "/" .. style .. ".style")
			local s = self.files:read(path)
			if not s then
				note = "style " .. style .. " not found"
			else
				local w
				st, w = Layout.decode(s, http)
				if not st then note = style .. ": " .. tostring(w) end
			end
		end
	end
	local m = Layout.build(kb, st)
	if not m then return nil, layout .. " isn't a NohBoard keyboard" end
	return m, note
end

-- where a style's picture is (NohBoard's GetStyleImagePath: a global style's in global/images, any other's in
-- the layout's group's images folder)
function NbFiles:imagePath(layout, file, style)
	if not safe(file) then return nil end
	if tostring(style or ""):sub(1, 7) == "global/" then return KB .. "/global/images/" .. file end
	local group = tostring(layout):match("^([^/]+)/")
	if not group then return nil end
	return KB .. "/" .. group .. "/images/" .. file
end

return NbFiles
