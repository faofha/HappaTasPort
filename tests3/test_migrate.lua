-- needs: ui
-- ================================================================================================
-- TASpectrum: the old HappaTasPort folder moves to TASpectrum at load, before the settings and the library
-- are read. With the executor's renamefile and no TASpectrum folder yet, the whole folder is renamed in one
-- step. Otherwise every file is copied, read back and compared; only when all of them match is TASpectrum/.migrated
-- written and the old folder deleted. A file already in TASpectrum with other contents is kept and the old one
-- gets " (old)" in its name; a failure halfway leaves the old folder as it was and the next start tries again.
-- Settings3.json written by HappaTAS (format "HappaTAS3 settings") still loads (headless mock)
-- ================================================================================================
local function preseed(t)
	for path, data in pairs(t) do
		makefolder(path:match("^(.*)/[^/]*$"))
		M.fs[path] = data
	end
end

section("at load: HappaTAS's settings and runs")
preseed({
	["HappaTasPort/Settings3.json"] = '{"format":"HappaTAS3 settings","version":1,"settings":{"speedHackSpeed":0.25},"controls":{}}',
	["HappaTasPort/1234567/kept.tas"] = "HTAS",
})
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
eq(E.settings:get("speedHackSpeed"), 0.25, "the old settings loaded")
eq(M.fs["TASpectrum/1234567/kept.tas"], "HTAS", "the run moved")
eq(isfolder("HappaTasPort"), false, "the old folder is gone")
eq(M.renameLog[1], "HappaTasPort -> TASpectrum", "renamed in one step")
eq(M.fs["TASpectrum/Settings3.damaged.json"], nil, "the old settings file isn't called damaged")

local Migrate = __T3("persist/migrate")
local Files = __T3("platform/files")
local Env = __T3("platform/env")
local files = Files.new(Env)
-- (an executor without renamefile: the file-by-file copy)
local copier = Files.new(setmetatable({ renamefile = false }, { __index = Env }))

local function seed(t)
	M.fs, M.folders = {}, { [""] = true }
	for path, data in pairs(t) do
		makefolder(path:match("^(.*)/[^/]*$"))
		M.fs[path] = data
	end
end
local function count(prefix)
	local n = 0
	for p in pairs(M.fs) do if p:sub(1, #prefix) == prefix then n = n + 1 end end
	return n
end

section("renamefile: the whole folder in one step")
seed({
	["HappaTasPort/Settings3.json"] = "{settings}",
	["HappaTasPort/1234567/run.tas"] = "HTAS",
	["HappaTasPort/1234567/sub/deep/x.tas"] = "HTASdeep",
})
M.renameLog = {}
local r = Migrate.run(files)
check(r ~= nil and r.error == nil, "done: " .. tostring(r and r.error))
eq(r and r.folder, true, "renamed as a folder")
eq(#M.renameLog, 1, "one rename")
eq(M.fs["TASpectrum/Settings3.json"], "{settings}", "Settings3.json")
eq(M.fs["TASpectrum/1234567/sub/deep/x.tas"], "HTASdeep", "a run two folders down")
check(M.fs["TASpectrum/.migrated"] ~= nil, "TASpectrum/.migrated written")
eq(count("HappaTasPort/"), 0, "no old files left")
eq(isfolder("HappaTasPort"), false, "the old folder is gone")

section("renamefile fails: the copy instead")
seed({ ["HappaTasPort/a.tas"] = "A", ["HappaTasPort/sub/b.tas"] = "B" })
M.renameFail = "denied"
r = Migrate.run(files)
M.renameFail = nil
check(r ~= nil and r.error == nil and not r.folder, "copied: " .. tostring(r and r.error))
eq(M.fs["TASpectrum/a.tas"], "A", "a.tas")
eq(M.fs["TASpectrum/sub/b.tas"], "B", "b.tas")
eq(count("HappaTasPort/"), 0, "old folder emptied")

section("everything moves (no renamefile)")
seed({
	["HappaTasPort/Settings3.json"] = "{settings}",
	["HappaTasPort/Settings.json"] = "{v2 settings}",
	["HappaTasPort/1234567/run.tas"] = "HTAS\1\2\3",
	["HappaTasPort/1234567/sub/deep/x.tas"] = "HTASdeep",
	["HappaTasPort/1234567/library.cache"] = "{cache}",
	["HappaTasPort/Images/paused.png"] = "\137PNG",
})
r = Migrate.run(copier)
check(r ~= nil and r.error == nil, "done: " .. tostring(r and r.error))
eq(r and r.copied, 6, "six files copied")
eq(M.fs["TASpectrum/Settings3.json"], "{settings}", "Settings3.json")
eq(M.fs["TASpectrum/Settings.json"], "{v2 settings}", "V2's Settings.json")
eq(M.fs["TASpectrum/1234567/run.tas"], "HTAS\1\2\3", "a run")
eq(M.fs["TASpectrum/1234567/sub/deep/x.tas"], "HTASdeep", "a run two folders down")
eq(M.fs["TASpectrum/1234567/library.cache"], "{cache}", "the library cache")
eq(M.fs["TASpectrum/Images/paused.png"], "\137PNG", "an image")
check(M.fs["TASpectrum/.migrated"] ~= nil, "TASpectrum/.migrated written")
eq(count("HappaTasPort/"), 0, "no old files left")
eq(isfolder("HappaTasPort"), false, "the old folder is gone")
eq(isfolder("HappaTasPort/1234567/sub"), false, "and its subfolders")

section("nothing to do")
eq(Migrate.run(files), nil, "no old folder: nothing")
seed({ ["HappaTasPort/a.tas"] = "A", ["TASpectrum/.migrated"] = "done" })
eq(Migrate.run(files), nil, "already migrated: nothing")
eq(M.fs["HappaTasPort/a.tas"], "A", "the old file is left alone")

section("a name already taken")
seed({
	["HappaTasPort/1234567/same.tas"] = "SAME",
	["HappaTasPort/1234567/run.tas"] = "OLD",
	["TASpectrum/1234567/same.tas"] = "SAME",
	["TASpectrum/1234567/run.tas"] = "NEW",
})
M.renameLog = {}
r = Migrate.run(files)
eq(#M.renameLog, 0, "TASpectrum already there: never renamed over it")
check(r ~= nil and r.error == nil, "done")
eq(M.fs["TASpectrum/1234567/run.tas"], "NEW", "the TASpectrum file is kept")
eq(M.fs["TASpectrum/1234567/run (old).tas"], "OLD", "the old one gets (old)")
eq(M.fs["TASpectrum/1234567/same (old).tas"], nil, "the same contents: no second copy")
eq(r and r.renamed, 1, "one renamed")
eq(count("HappaTasPort/"), 0, "old folder emptied")

section("a failure halfway")
seed({ ["HappaTasPort/a.tas"] = "A", ["HappaTasPort/b.tas"] = "B" })
local realWrite = Env.writefile
Env.writefile = function(p, c)
	if p:find("b.tas", 1, true) then c = "broken" end
	return realWrite(p, c)
end
r = Migrate.run(copier)
Env.writefile = realWrite
check(r ~= nil and r.error ~= nil, "reported: " .. tostring(r and r.error))
eq(M.fs["HappaTasPort/a.tas"], "A", "old a.tas still there")
eq(M.fs["HappaTasPort/b.tas"], "B", "old b.tas still there")
eq(M.fs["TASpectrum/.migrated"], nil, "not marked")
r = Migrate.run(copier)
check(r ~= nil and r.error == nil, "the next start finishes it")
eq(M.fs["TASpectrum/b.tas"], "B", "b.tas copied right")
eq(M.fs["TASpectrum/b (old).tas"], nil, "no (old) copy of the broken half")
eq(count("HappaTasPort/"), 0, "old folder emptied")

finish()
