-- needs: ui
-- ================================================================================================
-- HappaTAS 3: the phone buttons' icons (Pause / Play, Return, Look Around) come from PNG files HappaTAS writes into
-- HappaTasPort/Images and loads with getcustomasset (a Roblox asset takes ~0.5 s to show the first time, a file
-- ~30 ms); a missing or changed file is written again; without the functions, or if loading fails, the Roblox
-- asset ids as before (headless mock)
-- ================================================================================================
local uis = M.services.UserInputService
uis.TouchEnabled, uis.KeyboardEnabled = true, false
check(boot(30), "boots on a touch screen")
local T = getgenv().__HappaTAS3_T
local E = T.engine
local ui = E.ui
local Icons = __T3("ui/classic/icons")
local Env = __T3("platform/env")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
M.steps(2)
local b = ui.classic.byPath
local PNG = "\137PNG\r\n\26\n"
local DIR = "HappaTasPort/Images/"

section("base64")
eq(Icons.decode("aGVsbG8="), "hello", "with one = of padding")
eq(Icons.decode("aGk="), "hi", "with two")
eq(Icons.decode("aGV5"), "hey", "with none")

section("the files")
for _, name in ipairs({ "paused", "playing", "return", "lookAround" }) do
	local data = M.fs[DIR .. name .. ".png"]
	check(data ~= nil, name .. ".png written")
	eq(data and data:sub(1, 8), PNG, name .. ": a PNG")
	eq(data, Icons.bytes(name), name .. ": the bundled image")
end

section("the buttons use them")
eq(b["Mobile.MobileCreate.Return.Icon"].Image, "rbxasset://custom/" .. DIR .. "return.png", "Return")
eq(b["Mobile.MobileCreate.LookAround.Icon"].Image, "rbxasset://custom/" .. DIR .. "lookAround.png", "Look Around")
E.modes:request("create")
M.steps(3)
local pauseIcon = b["Mobile.MobileCreate.Pause.Icon"]
E.modes:request("pause")
M.steps(3)
eq(pauseIcon.Image, "rbxasset://custom/" .. DIR .. "paused.png", "Pause while paused")
E.modes:request("unpause")
M.steps(3)
eq(pauseIcon.Image, "rbxasset://custom/" .. DIR .. "playing.png", "Pause while playing")
E.modes:request("idle")
M.steps(3)

section("repair")
M.fs[DIR .. "return.png"] = "not a png"
eq(Icons.asset("return"), "rbxasset://custom/" .. DIR .. "return.png", "a changed file: still the file")
eq(M.fs[DIR .. "return.png"], Icons.bytes("return"), "written again")
M.fs[DIR .. "return.png"] = nil
Icons.asset("return")
eq(M.fs[DIR .. "return.png"], Icons.bytes("return"), "a deleted file: written again")

section("fallback: the Roblox asset ids")
do
	local gca, wf = Env.getcustomasset, Env.writefile
	Env.getcustomasset = nil
	eq(Icons.asset("return"), "rbxassetid://6933655858", "no getcustomasset")
	Env.getcustomasset = function() error("blocked") end
	eq(Icons.asset("lookAround"), "rbxassetid://6523858394", "getcustomasset fails")
	Env.getcustomasset = function() return "" end
	eq(Icons.asset("paused"), "rbxassetid://10392248278", "an empty id")
	Env.getcustomasset = gca
	Env.writefile = function() error("read only") end
	M.fs[DIR .. "playing.png"] = nil
	eq(Icons.asset("playing"), "rbxassetid://4458862490", "the file can't be written")
	Env.writefile = nil
	eq(Icons.asset("playing"), "rbxassetid://4458862490", "no writefile")
	Env.writefile = wf
	eq(Icons.asset("playing"), "rbxasset://custom/" .. DIR .. "playing.png", "back once it works")
end

finish()
