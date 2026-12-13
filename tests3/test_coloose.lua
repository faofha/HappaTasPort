-- ================================================================================================
-- TASpectrum: loose (unanchored) client objects are recorded on every frame, also off screen (live, EToH kit
-- test place: the kit's MovingPlatform went out of reach of Frustum Culling CO, wasn't recorded for 150 frames, was
-- shown ~6 studs off on those frames and got the wrong speed when unpausing there). Scripted (anchored) parts out
-- of view still aren't recorded.
-- (headless mock: M.freeParts move by their velocity)
-- ================================================================================================
M.clockStep = 0
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local tl = E.tl
local hrp = E.char.hrp

local folder = Instance.new("Folder")
folder.Name = "ClientObjects"
folder.Parent = workspace
-- both far behind the camera (out of reach in either Frustum Culling CO mode)
local behind = hrp.Position - workspace.CurrentCamera.CFrame.LookVector * 120
local loose = Instance.new("Part"); loose.Name = "Loose"; loose.Size = Vector3.new(4, 1, 4)
loose.CFrame = CFrame.new(behind); loose.Anchored = false; loose.Parent = folder
local scripted = Instance.new("Part"); scripted.Name = "Slider"; scripted.Size = Vector3.new(4, 1, 4)
scripted.CFrame = CFrame.new(behind + Vector3.new(10, 0, 0)); scripted.Anchored = true; scripted.Parent = folder
M.freeParts = { loose }

E.settings:set("syncClientObjects", 1)
local g = 0
while not E.co:isReady() and g < 600 do M.step(1 / 60); g = g + 1 end
check(E.co:isReady(), "ready")
local R = E.co.reg
local idL, idS = R.ids[loose], R.ids[scripted]
check(idL ~= nil and idS ~= nil, "both registered")

local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
local function click()
	local UIS = M.services.UserInputService
	UIS.InputBegan:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.Begin), false)
	UIS.InputEnded:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.End), false)
end

for _, strict in ipairs({ 1, 0 }) do
	section("Frustum Culling CO " .. strict .. ": a loose part out of view is recorded, a scripted one isn't")
	E.settings:set("frustumCullingCO", strict)
	key(Enum.KeyCode.One); M.steps(2)
	E.modes:setRun({}); M.steps(1)
	loose.CFrame = CFrame.new(behind); loose.AssemblyLinearVelocity = Vector3.new(0, 0, 3)
	local truth = {}
	local pre = M.services.RunService.PreSimulation:Connect(function()
		if E.mode == 2 and not E.paused then
			local n = tl:count()
			if n > 0 and truth[n] == nil then truth[n] = { loose.CFrame, loose.AssemblyLinearVelocity } end
		end
	end)
	key(Enum.KeyCode.Two); M.steps(3)
	click(); M.steps(2)
	for i = 1, 90 do
		scripted.CFrame = scripted.CFrame + Vector3.new(0, 0.02, 0)
		if i == 45 then loose.AssemblyLinearVelocity = Vector3.new(2, 0, -1) end -- (a push: the speed changes)
		M.step(1 / 60)
	end
	click(); M.steps(3)
	pre:Disconnect()
	eq(R.actPos[idL] ~= nil, true, "the loose part is active")
	eq(R.actPos[idS] ~= nil, false, "the scripted part out of view isn't")
	local n = tl:count()
	local f = math.floor(n * 0.75) -- (after the push)
	E.modes:seek(f); M.steps(2)
	check(truth[f] ~= nil and (loose.Position - truth[f][1].Position).Magnitude < 0.02, "paused on frame " .. f .. ": the loose part is where it was ("
		.. string.format("%.3f", truth[f] and (loose.Position - truth[f][1].Position).Magnitude or -1) .. " off)")
	click() -- unpause there
	M.steps(1)
	-- (the mock moves free parts in M.physics: read the speed it was given back)
	check((loose.AssemblyLinearVelocity - truth[f][2]).Magnitude < 0.01, "unpausing there gives it its speed back ("
		.. tostring(loose.AssemblyLinearVelocity) .. " vs " .. tostring(truth[f][2]) .. ")")
	click(); M.steps(3)
end
finish()
