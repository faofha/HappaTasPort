-- ================================================================================================
--  MIGRATE  (TASpectrum persist): the old HappaTasPort folder moves to TASpectrum, once, at load (before the
--  settings and the library are read). With the executor's renamefile and no TASpectrum folder yet, the whole
--  folder is renamed in one step (nothing copied or deleted). Otherwise every file is copied to the same path under TASpectrum, read back and
--  compared. A name already taken there keeps the TASpectrum file: the old one gets " (old)" before its
--  extension (the same contents: nothing to copy). Only when every file matched is TASpectrum/.migrated written
--  and the old folder deleted; a failure stops it with the old folder as it was, and the next start tries again.
-- ================================================================================================
local Migrate = {}

Migrate.OLD = "HappaTasPort"
Migrate.NEW = "TASpectrum"
Migrate.MARK = "TASpectrum/.migrated"

-- every file under a folder as paths relative to it, and its folders deepest first
local function walk(files, root, rel, out, folders)
	local abs = rel == "" and root or (root .. "/" .. rel)
	for _, name in ipairs(files:listFiles(abs)) do
		out[#out + 1] = rel == "" and name or (rel .. "/" .. name)
	end
	for _, name in ipairs(files:listFolders(abs)) do
		local sub = rel == "" and name or (rel .. "/" .. name)
		walk(files, root, sub, out, folders)
		folders[#folders + 1] = sub
	end
end

-- "a/run.tas" -> "a/run (old).tas", then "a/run (old 2).tas", ...
local function oldName(path, n)
	local base, ext = path:match("^(.*)(%.[^./]+)$")
	if not base then base, ext = path, "" end
	return base .. (n == 1 and " (old)" or (" (old " .. n .. ")")) .. ext
end

-- nil when there is nothing to do, else { copied, renamed, folder = true when renamed whole, error? }
function Migrate.run(files)
	if not files.available or not files:isFolder(Migrate.OLD) or files:exists(Migrate.MARK) then return nil end
	if not files:isFolder(Migrate.NEW) and files:rename(Migrate.OLD, Migrate.NEW)
		and files:isFolder(Migrate.NEW) and not files:isFolder(Migrate.OLD) then
		files:write(Migrate.MARK, "renamed from HappaTasPort\n")
		return { copied = 0, renamed = 0, folder = true }
	end
	local list, folders = {}, {}
	walk(files, Migrate.OLD, "", list, folders)
	local res = { copied = 0, renamed = 0 }
	for _, rel in ipairs(list) do
		local data, why = files:read(Migrate.OLD .. "/" .. rel)
		if not data then res.error = rel .. ": " .. tostring(why); return res end
		local target, n = Migrate.NEW .. "/" .. rel, 0
		local skip = false
		while files:exists(target) do
			if files:read(target) == data then skip = true; break end
			n = n + 1
			target = oldName(Migrate.NEW .. "/" .. rel, n)
		end
		if not skip then
			files:makeFolder(target:match("^(.*)/[^/]*$"))
			files:write(target, data)
			if files:read(target) ~= data then
				files:delete(target)
				res.error = rel .. ": the copy didn't match"
				return res
			end
			if n > 0 then res.renamed = res.renamed + 1 end
		end
		res.copied = res.copied + 1
	end
	files:makeFolder(Migrate.NEW)
	files:write(Migrate.MARK, "moved from HappaTasPort: " .. res.copied .. " files, " .. res.renamed .. " renamed\n")
	for _, rel in ipairs(list) do files:delete(Migrate.OLD .. "/" .. rel) end
	for _, rel in ipairs(folders) do files:deleteFolder(Migrate.OLD .. "/" .. rel) end
	files:deleteFolder(Migrate.OLD)
	return res
end

return Migrate
