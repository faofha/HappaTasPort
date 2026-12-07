-- ================================================================================================
--  PROFILER APP  (TASpectrum phase 6): V2.38.17's MicroProfiler (profiler/profiler) on TASpectrum.
--  * The names V2's profiler took from V2's script come from here: settings by V2 name, status messages,
--    dumps into the place's folder, the MicroProfiler key, the client object / button counts, its
--    ScreenGui straight in CoreGui (gethui otherwise), the profiler's own lifecycle.
--  * While it's open the kernel feeds it: each pipeline stage is the TASpectrum scope (PreRender also the
--    frame's start and the end of TASpectrum's PreRender work, V2's FrameBegin / FrameEnd), the engine's
--    handlers are Record (recording) / Playback (Test), the interface's are Stats UI, the client objects,
--    buttons and cursor (plugin hooks and guarded calls) are V2's scopes of those names. Closed, nothing is
--    fed (the kernel's hooks are nil).
--  * Its config and presets live in the settings file's `profiler` table; the TAS timeline reads the run in
--    use and seeks with Modes:seek (V2's OnScrub).
-- ================================================================================================
local CONFIG = import("config")
local Env = import("platform/env")
local Touch = import("ui/touch")
local Files = import("platform/files")
local Settings = import("engine/settings")
local Plugins = import("engine/plugins")
local MicroProfiler = import("profiler/profiler")

local ProfilerApp = {}

local NAME, DISPLAY_ORDER = "TASpectrumProfiler", 2147482000
local TEXT_EXT = { txt = true, csv = true, html = true } -- (V2's Store.WriteText types)
-- V2's scope names for TASpectrum's plugins (by plugin name) and guarded objects (by guard name)
local SCOPE = { cursor = "Cursor", clientobjects = "Client Objects", clientObjects = "Client Objects", buttons = "Buttons" }
-- what V2's Client Objects / Buttons / Cursor scopes stood around: recording a frame and Test's frame for the
-- client objects and buttons (fill / onPlayTo), every cursor update (its guarded calls)
local TIMED = { clientobjects = { fill = true, onPlayTo = true }, buttons = { fill = true, onPlayTo = true }, cursor = true }
-- the pipeline handlers V2's scopes stood around (V2 p18_core: Record in preRender / preSimulation, Playback in
-- preRender / heartbeat, Stats UI around the panels)
local ENTRY_SCOPE = { ["engine.preRender"] = "both", ["engine.preSimulation"] = "rec", ["engine.heartbeat"] = "play",
	["ui.inspector"] = "ui", ["ui.classic.stats"] = "ui" }

local function keyOf(name)
	local r = Settings.byV2[name]
	return r and r.key
end

local function hui()
	if not Env.gethui then return nil end
	local ok, h = pcall(Env.gethui)
	return ok and h or nil
end

local function tryParent(gui, parent)
	if not parent then return false end
	local ok = pcall(function() gui.Parent = parent end)
	-- (no "== parent": a cloneref'd service is never == the instance Parent gives back; setting Parent either
	-- works or errors)
	return ok and gui.Parent ~= nil
end

function ProfilerApp.start(E)
	-- (a phone: not started at all, E.profiler stays nil; it needs a keyboard and a mouse)
	if Touch.wanted(Env.svc("UserInputService")) then return end
	local life = E.life:scope("profiler")
	local s = E.settings
	local ctx = {}
	ctx.Settings = {
		Get = function(name) return s:get(keyOf(name)) end,
		Set = function(name, v) s:set(keyOf(name), v) end,
		On = function(name) return s:on(keyOf(name)) end,
		Changed = function(name, f) life:own(s:changed(keyOf(name), f)) end,
	}
	ctx.Core = { SetStatus = function(text) E.bus:emit("status", text) end }
	ctx.Store = {
		-- (V2's Store.WriteText: <place folder>/<name>.<txt | csv | html>; true, path or false, why)
		WriteText = function(fileName, text, ext)
			if not E.files.available then return false, "Saving is unavailable" end
			local clean = Files.cleanName(fileName)
			if not clean then return false, "Invalid name" end
			ext = ext or "txt"
			if not TEXT_EXT[ext] then return false, "Invalid file type" end
			local root = E.library.root
			if not E.files:makeFolder(root) then return false, "The folder could not be made" end
			local path = root .. "/" .. clean .. "." .. ext
			local ok, err = E.files:write(path, text)
			if not ok then return false, tostring(err) end
			return true, path
		end,
	}
	ctx.Controls = { Get = function() return E.controls:get("microProfiler") end }
	ctx.ClientObjects = { Counts = function() return E.co:counts() end }
	ctx.Buttons = { Count = function() return E.buttons:count() end }
	ctx.UI = {
		-- (V2's UI.Overlay: a ScreenGui above Roblox's top bar, straight in CoreGui, gethui otherwise)
		Overlay = function(name, order)
			local sg = Instance.new("ScreenGui")
			sg.Name = name
			sg.ResetOnSpawn = false
			sg.IgnoreGuiInset = true
			pcall(function() sg.AutoLocalize = false end)
			pcall(function() sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling end)
			pcall(function() sg.DisplayOrder = order end)
			if Env.protectgui then pcall(Env.protectgui, sg) end
			if not tryParent(sg, Env.svc("CoreGui")) and not tryParent(sg, hui()) then
				sg:Destroy()
				return nil
			end
			life:own(sg)
			return sg
		end,
	}
	ctx.Janitor = { add = function(x) life:own(x) end }
	ctx.on = function(signal, fn) return life:connect(signal, fn) end
	ctx.reportError = function(where, err) E.pipe.errs:report("profiler " .. tostring(where), err) end
	ctx.VERSION = CONFIG.LABEL -- (dump titles: "TASpectrum V3.1")

	-- (a re-run: the old copy's profiler goes before this one is built)
	for _, root in ipairs({ Env.svc("CoreGui"), hui() }) do
		local old = root and root:FindFirstChild(NAME)
		if old and old:IsA("ScreenGui") then pcall(function() old:Destroy() end) end
	end

	local P = MicroProfiler.new(ctx)
	E.profiler, E.profilerCtx = P, ctx

	-- the TAS timeline: the run in use as V2's frames table (#data, data[i].FrameTime / TotalTime) and V2's OnScrub
	local tl = E.tl
	local view = setmetatable({}, {
		__len = function() return tl:count() end,
		__index = function(_, i)
			if type(i) ~= "number" or i < 1 or i > tl:count() or i % 1 ~= 0 then return nil end
			return { FrameTime = tl:get("FrameTime", i, 1), TotalTime = tl:get("TotalTime", i, 1) }
		end,
	})
	P.GetTAS = function() return view, E.frame, tl.version end
	P.OnScrub = function(target) E.modes:seek(target) end
	P.SaveConfig = function() E.settingsFile:setProfiler(P.SerializeConfig()) end

	-- the kernel's feed, only while the profiler is open (V2's Begin / End sites, see the header)
	local depth = {}
	local function scopeBegin(name)
		local d = (depth[name] or 0) + 1
		depth[name] = d
		if d == 1 then P.Begin(name) end
	end
	local function scopeEnd(name)
		local d = (depth[name] or 1) - 1
		depth[name] = d
		if d == 0 then P.End(name) end
	end
	local entries = {} -- (the scope each running handler began: a mode change inside it ends the same one)
	local pipeHook = {
		-- (the handlers it times, V2's scopes: Record = the frame's recording in PreRender and PreSimulation,
		-- Playback = Test's PreRender and Heartbeat work, Stats UI = the panels / the bar and the Inspector)
		entries = ENTRY_SCOPE,
		-- (V2's TASpectrum scope: PreRender, PreSimulation, Heartbeat and the late render step; its PostSimulation
		-- work, the speed hack's held parts, stayed outside it)
		stageBegin = function(stage, dt)
			if stage == "PreRender" then P.FrameBegin(dt) end
			if stage ~= "PostSimulation" then P.Begin("TASpectrum") end
		end,
		stageEnd = function(stage)
			if stage ~= "PostSimulation" then P.End("TASpectrum") end
			if stage == "PreRender" then P.FrameEnd() end
		end,
		entryBegin = function(e)
			local kind = ENTRY_SCOPE[e.name]
			local name = false
			if kind == "ui" then
				name = "Stats UI"
			elseif E.mode == 3 then
				if kind == "play" or kind == "both" then name = "Playback" end
			elseif E.mode == 2 and not E.paused then
				if kind == "rec" or kind == "both" then name = "Record" end
			end
			entries[#entries + 1] = name
			if name then scopeBegin(name) end
		end,
		entryEnd = function()
			local name = entries[#entries]
			entries[#entries] = nil
			if name then scopeEnd(name) end
		end,
	}
	-- (V2's fillFrame ended Record before the Client Objects and Buttons scopes: a plugin scope inside the
	-- recording handler pauses Record around itself, so the two sit side by side as in V2)
	local held, recOff = {}, false
	local plugHook = {
		names = TIMED, -- (the plugins / guards it times, V2's sites)
		begin = function(name)
			local scope = SCOPE[name]
			if not scope then return end
			local pause = not recOff and (depth.Record or 0) > 0
			held[#held + 1] = pause
			if pause then recOff = true; P.End("Record") end
			scopeBegin(scope)
		end,
		finish = function(name)
			local scope = SCOPE[name]
			if not scope then return end
			scopeEnd(scope)
			local pause = held[#held]
			held[#held] = nil
			if pause then recOff = false; P.Begin("Record") end
		end,
	}
	local function feed(on)
		table.clear(depth)
		table.clear(entries)
		table.clear(held)
		recOff = false
		E.pipe.profiler = on and pipeHook or nil
		Plugins.prof = on and plugHook or nil
	end
	local setVisible = P.SetVisible
	P.SetVisible = function(v)
		setVisible(v)
		feed(P.active == true)
	end

	-- the MicroProfiler key (even when the game processed it) and Ctrl+P (V2 p18_core)
	local uis = Env.svc("UserInputService")
	life:connect(uis.InputBegan, function(inp)
		if E.typing:active(inp) then return end
		if E.controls:matches(inp, "microProfiler") then
			s:set("showMicroProfiler", s:on("showMicroProfiler") and 0 or 1)
			return
		end
		if inp.KeyCode == Enum.KeyCode.P and P.active
			and (uis:IsKeyDown(Enum.KeyCode.LeftControl) or uis:IsKeyDown(Enum.KeyCode.RightControl)) then
			P.TogglePause()
		end
	end)

	life:own(function()
		feed(false)
		if P.active then pcall(setVisible, false) end
	end)
	local saved = E.settingsFile and E.settingsFile:getProfiler()
	if type(saved) == "table" then pcall(P.LoadConfig, saved) end
	P.Start()
	return P
end

return ProfilerApp
