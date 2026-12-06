-- ================================================================================================
--  PERF MATRIX (live test tool, never shipped): what TASpectrum costs per frame with each setting, in each mode,
--  with many client objects. Load a TASpectrum debug build through it (every frame handler the build connects
--  while it loads is timed), then run scenarios:
--      local P = loadfile("HappaTasTest/perfmatrix.lua")()
--      P.load("HappaTasTest/tp.lua")
--      P.spawn(500, 20)          -- 500 spinning client objects (folder "Spinners") + 20 loose boxes, near the character
--      P.run({ name = "base", settings = {...}, touch = false, straight = false, seconds = 3 }) -> { idle, rec, paused, test }
--          (straight: walks back and forth along X instead of a slow circle)
--      P.done()                  -- unload, parts removed, settings put back, controls on
--  Each mode's result: us of TASpectrum frame handlers per frame (total + per signal), Stats.RenderCPUFrameTime ms,
--  frame time ms. The character walks (Humanoid:Move with the ControlModule off) in idle / rec, stands paused.
--  Modes go through E.modes:request (keys may be swallowed by the Roblox menu).
-- ================================================================================================
local P = {}
local RS = game:GetService("RunService")
local Stats = game:GetService("Stats")
local player = game:GetService("Players").LocalPlayer
local clock = os.clock

local acc, frames, render, ft = {}, 0, 0, 0
local hooks = {}

local function wrap(f, label)
	if type(f) ~= "function" then return f end
	return function(...)
		local t = clock()
		local r = table.pack(f(...))
		acc[label] = (acc[label] or 0) + clock() - t
		return table.unpack(r, 1, r.n)
	end
end

local controls
local function controlsOff(off)
	task.spawn(function()
		pcall(function()
			local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
			controls = controls or pm:GetControls()
			if off then controls:Disable() else controls:Enable() end
		end)
	end)
end

-- loads the build with its frame handlers timed
function P.load(path)
	local on = true
	local idxOld = hookmetamethod(RS.Heartbeat, "__index", function(self, k)
		local v = hooks.idxOld(self, k)
		if on and (k == "Connect" or k == "Once") and type(v) == "function" and checkcaller() then
			local name = tostring(self):gsub("^Signal ", "")
			return function(sg, f, ...) return v(sg, wrap(f, name), ...) end
		end
		return v
	end)
	hooks.idxOld = idxOld
	local gameOld
	gameOld = hookmetamethod(game, "__namecall", function(self, ...)
		if on and checkcaller() and getnamecallmethod() == "BindToRenderStep" then
			local a = table.pack(...)
			a[3] = wrap(a[3], "RenderStep")
			return gameOld(self, table.unpack(a, 1, a.n))
		end
		return gameOld(self, ...)
	end)
	hooks.gameOld = gameOld
	local ok, err = pcall(function() assert(loadfile(path, "=TASpectrum"))() end)
	on = false
	task.wait(0.1)
	pcall(hookmetamethod, RS.Heartbeat, "__index", idxOld)
	pcall(hookmetamethod, game, "__namecall", gameOld)
	if not ok then error(err, 0) end
	hooks.count = RS.Heartbeat:Connect(function()
		frames = frames + 1
		render = render + Stats.RenderCPUFrameTime
	end)
	hooks.ft = RS.PreRender:Connect(function(dt) ft = ft + dt end)
	task.wait(2)
	P.E = getgenv().__TASpectrum_T.engine
	P.home = player.Character.HumanoidRootPart.CFrame
	P.saved = {}
	controlsOff(true)
	return "loaded"
end

-- n spinning anchored parts in a kit folder (client objects) + loose boxes, on a grid in front of the character
function P.spawn(n, loose)
	if P.folder then P.folder:Destroy() end
	local f = Instance.new("Folder")
	f.Name = "Spinners"
	local base = P.home.Position + Vector3.new(0, 6, 0)
	local side = math.ceil(math.sqrt(n))
	P.spin = {}
	for i = 0, n - 1 do
		local p = Instance.new("Part")
		p.Name = "Spin"
		p.Anchored, p.CanCollide = true, false
		p.Size = Vector3.new(4, 0.5, 0.5)
		p.CFrame = CFrame.new(base + Vector3.new((i % side) * 5 - side * 2.5, math.floor(i / side) % 4 * 3, -10 - math.floor(i / side) * 2))
		p.Parent = f
		P.spin[#P.spin + 1] = p
	end
	for i = 1, loose or 0 do
		local p = Instance.new("Part")
		p.Name = "Box"
		p.Size = Vector3.new(1, 1, 1)
		p.CFrame = CFrame.new(base + Vector3.new(i * 1.5 - 15, 4, -6))
		p.Parent = f
	end
	f.Parent = workspace
	P.folder = f
	if P.spinConn then P.spinConn:Disconnect() end
	local r = CFrame.Angles(0, math.rad(3), 0)
	P.spinConn = RS.Heartbeat:Connect(function()
		for _, p in ipairs(P.spin) do p.CFrame = p.CFrame * r end
	end)
	task.wait(3) -- (TASpectrum's registry rescans)
	return #P.spin .. " spinners, " .. (loose or 0) .. " loose"
end

local function alive(stage)
	local ch = player.Character
	assert(ch and ch:FindFirstChild("HumanoidRootPart"), "the character has no root part after " .. stage)
end

local function window(sec, stage)
	if stage then alive("start of " .. stage) end
	for k in pairs(acc) do acc[k] = nil end
	frames, render, ft = 0, 0, 0
	task.wait(sec)
	local r, total = { by = {} }, 0
	for k, v in pairs(acc) do
		local us = v / math.max(1, frames) * 1e6
		r.by[k] = math.floor(us * 10 + 0.5) / 10
		total = total + us
	end
	r.us = math.floor(total * 10 + 0.5) / 10
	r.renderMs = math.floor(render / math.max(1, frames) * 1e6 + 0.5) / 1000
	r.frameMs = math.floor(ft / math.max(1, frames) * 1e5 + 0.5) / 100
	r.frames = frames
	return r
end

local walking = false
local function walk(on, straight)
	walking = on
	if not on then return end
	local hum = player.Character.Humanoid
	task.spawn(function()
		local t0 = clock()
		while walking do
			-- (a slow circle: stays near the parts, keeps the lines changing)
			-- (straight: back and forth along X, turning every 2 s)
			local a = (clock() - t0) * 0.8
			local dir = straight and Vector3.new(math.floor((clock() - t0) / 2) % 2 == 0 and 1 or -1, 0, 0) or Vector3.new(math.cos(a), 0, math.sin(a))
			hum:Move(dir, false)
			RS.RenderStepped:Wait()
		end
		hum:Move(Vector3.zero)
	end)
end

local function home()
	local hrp = player.Character.HumanoidRootPart
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = P.home
	task.wait(0.4)
end

local function set(settings)
	local s = P.E.settings
	for k, v in pairs(settings or {}) do
		if P.saved[k] == nil then P.saved[k] = { s:get(k) } end
		s:set(k, v)
	end
end

local function req(m) return P.E.modes:request(m) end

-- one scenario: idle walking, recording walking, paused, Test of the recording
function P.run(spec)
	local E = P.E
	local out = { name = spec.name }
	local ok, err = pcall(function()
		req("idle")
		task.wait(0.3)
		home()
		set(spec.settings)
		if E.trajectory then E.trajectory.touchOnly = spec.touch == true end
		local sec = spec.seconds or 3
		walk(true, spec.straight)
		task.wait(0.5)
		out.idle = window(sec, "idle")
		req("create")
		task.wait(0.3)
		req("unpause")
		task.wait(0.3)
		out.rec = window(sec, "rec")
		walk(false)
		task.wait(0.2)
		req("pause")
		task.wait(0.4)
		out.paused = window(sec, "paused")
		req("test")
		task.wait(0.3)
		out.test = window(math.min(sec, 2), "test")
		alive("test")
		task.wait(0.3)
		req("idle")
		task.wait(0.3)
		alive("back to idle")
	end)
	walk(false)
	if E.trajectory then E.trajectory.touchOnly = false end
	P.restore()
	if not ok then error(err, 0) end
	return out
end

-- settings changed by run() put back
function P.restore()
	local s = P.E and P.E.settings
	if not s then return end
	for k, v in pairs(P.saved) do s:set(k, v[1]) end
	P.saved = {}
end

-- a compact line per mode
function P.line(r)
	local parts = { r.name }
	for _, m in ipairs({ "idle", "rec", "paused", "test" }) do
		local x = r[m]
		if x then parts[#parts + 1] = string.format("%s %.0fus r%.2f f%.2f", m, x.us, x.renderMs, x.frameMs) end
	end
	return table.concat(parts, " | ")
end

function P.done()
	walking = false
	pcall(function() P.E.modes:request("idle") end)
	P.restore()
	task.wait(0.6) -- (settings save 0.4 s later)
	if P.spinConn then P.spinConn:Disconnect() P.spinConn = nil end
	if P.folder then P.folder:Destroy() P.folder = nil end
	if getgenv().__TASpectrum then pcall(getgenv().__TASpectrum.Unload) end
	getgenv().__TASpectrum_T = nil
	if hooks.count then hooks.count:Disconnect() end
	if hooks.ft then hooks.ft:Disconnect() end
	controlsOff(false)
	pcall(home)
	return "done"
end

return P
