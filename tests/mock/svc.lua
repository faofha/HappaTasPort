-- ================================================================================================
-- Headless Roblox mock: DataModel, services, local player + R6 character, executor API, frame driver
-- ================================================================================================
local C = M.Classes
local function cls(name, super, defaults, methods, events)
	local c = { Name = name, Super = super and C[super], Defaults = defaults or {}, Methods = methods or {}, Events = events or {} }
	C[name] = c
	return c
end

-- ------------------------------------------------------------------------------------------------ service classes
M.stats = {
	FrameTime = 1 / 60, HeartbeatTime = 0.0012, PhysicsStepTime = 0.0008, RenderCPUFrameTime = 0.0021, RenderGPUFrameTime = 0.0015,
	InstanceCount = 12345, PrimitivesCount = 321, MovingPrimitivesCount = 12, ContactsCount = 40, DataReceiveKbps = 3.5,
	DataSendKbps = 1.25, PhysicsReceiveKbps = 0.5, PhysicsSendKbps = 0.25, SceneDrawcallCount = 210, SceneTriangleCount = 150000,
	ShadowsDrawcallCount = 50, ShadowsTriangleCount = 40000, UI2DDrawcallCount = 30, UI2DTriangleCount = 2000, UI3DDrawcallCount = 0,
	UI3DTriangleCount = 0, HeartbeatTimeMs = 16.6, PhysicsStepTimeMs = 0.8, MemoryTrackingEnabled = true,
}
M.memMb = 1234.5
cls("Stats", "Instance", {}, {
	GetTotalMemoryUsageMb = function() return M.memMb end,
	GetMemoryUsageMbForTag = function() return 10 end,
})
C.Stats.Dynamic = function(_, k) return M.stats[k] end

cls("DataModel", "Instance", { PlaceId = 1234567, GameId = 7654321, JobId = "mock-job", PlaceVersion = 1, CreatorId = 1 })
cls("Workspace", "Model", { Gravity = 196.2, CurrentCamera = nil, DistributedGameTime = 0, StreamingEnabled = false,
	FallenPartsDestroyHeight = -500, SignalBehavior = nil, AllowThirdPartySales = false })
cls("Players", "Instance", { LocalPlayer = nil, MaxPlayers = 10, RespawnTime = 5 }, {}, { "PlayerAdded", "PlayerRemoving" })
cls("RunService", "Instance", {}, {}, { "PreRender", "RenderStepped", "PreAnimation", "PreSimulation", "Stepped",
	"PostSimulation", "Heartbeat" })
cls("UserInputService", "Instance", { MouseBehavior = Enum.MouseBehavior.Default, MouseIconEnabled = true, MouseDeltaSensitivity = 1,
	TouchEnabled = false, KeyboardEnabled = true, MouseEnabled = true, GamepadEnabled = false, VREnabled = false,
	AccelerometerEnabled = false, GyroscopeEnabled = false, OnScreenKeyboardVisible = false, ModalEnabled = false,
	PreferredInput = nil, MouseIcon = "" }, {}, { "InputBegan", "InputChanged", "InputEnded", "JumpRequest",
	"TextBoxFocused", "TextBoxFocusReleased", "TouchStarted", "TouchMoved", "TouchEnded", "TouchTap", "WindowFocused",
	"WindowFocusReleased", "LastInputTypeChanged", "GamepadConnected", "GamepadDisconnected", "PointerAction" })
cls("TweenService", "Instance")
cls("HttpService", "Instance", { HttpEnabled = false })
cls("StarterGui", "Instance", { ShowDevelopmentGui = true })
cls("GuiService", "Instance", { MenuIsOpen = false, SelectedObject = nil, AutoSelectGuiEnabled = true, GuiNavigationEnabled = true,
	TouchControlsEnabled = true, IsModalDialog = false, PreferredTransparency = 1, ReducedMotionEnabled = false },
	{}, { "MenuOpened", "MenuClosed", "UiMessageChanged" })
cls("TextService", "Instance")
cls("CoreGui", "Instance", { SelectionImageObject = nil, Version = 1 })
-- Lighting: the properties HappaTAS's Sync Lighting reads (Roblox's defaults for a new place)
cls("Lighting", "Instance", { ClockTime = 14, Brightness = 2, GlobalShadows = true, EnvironmentDiffuseScale = 1,
	EnvironmentSpecularScale = 1, ExposureCompensation = 0, FogStart = 0, FogEnd = 100000, GeographicLatitude = 0,
	ShadowSoftness = 0.2, Ambient = Color3.new(0, 0, 0), OutdoorAmbient = Color3.fromRGB(128, 128, 128),
	ColorShift_Bottom = Color3.new(0, 0, 0), ColorShift_Top = Color3.new(0, 0, 0), FogColor = Color3.fromRGB(192, 192, 192) })
-- (two of the lighting effects Sync Lighting records: HappaTAS 3's lighting tests)
cls("ColorCorrectionEffect", "Instance", { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1), Enabled = true })
cls("BloomEffect", "Instance", { Intensity = 1, Size = 24, Threshold = 2, Enabled = true })
cls("DepthOfFieldEffect", "Instance", { FarIntensity = 0.75, FocusDistance = 0.05, InFocusRadius = 10, NearIntensity = 0.75, Enabled = true })
cls("ReplicatedStorage", "Instance")
cls("ReplicatedFirst", "Instance")
cls("SoundService", "Instance", { RespectFilteringEnabled = true })
cls("ContentProvider", "Instance", { RequestQueueSize = 0 })
cls("ContextActionService", "Instance")
cls("Teams", "Instance")
cls("Chat", "Instance")
cls("TextChatService", "Instance")
cls("ChatInputBarConfiguration", "Instance", { IsFocused = false, Enabled = true, TargetTextChannel = nil })
cls("StarterPlayer", "Instance", { CameraMaxZoomDistance = 128, CameraMinZoomDistance = 0.5, CharacterWalkSpeed = 16 })
cls("StarterPack", "Instance")
cls("CollectionService", "Instance")
cls("PhysicsService", "Instance")
cls("UserGameSettings", "Instance", { MouseSensitivity = 1, RotationType = Enum.RotationType.MovementRelative,
	ComputerCameraMovementMode = Enum.ComputerCameraMovementMode.Default, SavedQualityLevel = nil, MasterVolume = 1,
	GamepadCameraSensitivity = 1, ComputerMovementMode = nil, ControlMode = Enum.ControlMode.MouseLockSwitch }, {}, { "FullscreenChanged" })
cls("MarketplaceService", "Instance")
cls("VirtualUser", "Instance")
cls("Debris", "Instance")
cls("LogService", "Instance", {}, {}, { "MessageOut" })

-- AssetService:CreateEditableImage (Roblox docs: RGBA bytes from the top-left corner, at most 1024 x 1024,
-- shown with ImageLabel.ImageContent = Content.fromObject(image)). Off unless M.editableImages = true, like
-- a client without EditableImage. M.eiWrites counts WritePixelsBuffer calls, M.eiImages the live images.
M.editableImages = false
M.eiWrites = 0
M.eiImages = {}
local eiMt = {}
eiMt.__index = eiMt
M.eiFail = false -- true: every write errors (an image that stopped working)
function eiMt.WritePixelsBuffer(self, pos, size, buf)
	if M.eiFail then error("EditableImage write failed (mock)", 2) end
	assert(not self.destroyed, "EditableImage was destroyed")
	assert(typeof(pos) == "Vector2" and typeof(size) == "Vector2", "WritePixelsBuffer(Vector2, Vector2, buffer)")
	local x0, y0, w, h = pos.X, pos.Y, size.X, size.Y
	assert(x0 >= 0 and y0 >= 0 and x0 + w <= self.Size.X and y0 + h <= self.Size.Y, "region outside the image")
	assert(buffer.len(buf) == w * h * 4, "buffer must be size.X * size.Y * 4 bytes")
	for r = 0, h - 1 do
		buffer.copy(self.px, ((y0 + r) * self.Size.X + x0) * 4, buf, r * w * 4, w * 4)
	end
	M.eiWrites = M.eiWrites + 1
end
function eiMt.ReadPixelsBuffer(self, pos, size)
	local out = buffer.create(size.X * size.Y * 4)
	for r = 0, size.Y - 1 do
		buffer.copy(out, r * size.X * 4, self.px, ((pos.Y + r) * self.Size.X + pos.X) * 4, size.X * 4)
	end
	return out
end
-- r, g, b, a of one pixel
function eiMt.Pixel(self, x, y)
	local o = (y * self.Size.X + x) * 4
	return buffer.readu8(self.px, o), buffer.readu8(self.px, o + 1), buffer.readu8(self.px, o + 2), buffer.readu8(self.px, o + 3)
end
function eiMt.Destroy(self) self.destroyed = true; M.eiImages[self] = nil end
cls("AssetService", "Instance", {}, {
	CreateEditableImage = function(_, opts)
		if not M.editableImages then error("EditableImage is not available (mock)", 2) end
		local size = opts and opts.Size or Vector2.new(512, 512)
		assert(size.X >= 1 and size.Y >= 1 and size.X <= 1024 and size.Y <= 1024, "EditableImage size must be 1..1024")
		local img = setmetatable({ Size = size, px = buffer.create(size.X * size.Y * 4) }, eiMt)
		M.eiImages[img] = true
		return img
	end,
})
-- VirtualInputManager:SendKeyEvent hands Roblox a key with its exact KeyCode (seen in the client: InputBegan /
-- InputEnded fire with it). M.vimFail makes it error (like a client where it isn't allowed)
cls("VirtualInputManager", "Instance", {}, {
	SendKeyEvent = function(_, down, keyCode, isRepeat, layer)
		if M.vimFail then error("VirtualInputManager:SendKeyEvent is not allowed (mock)", 2) end
		M.inputLog[#M.inputLog + 1] = { "vimkey", down, keyCode.Name }
		if down then M.pressKey(keyCode) else M.releaseKey(keyCode) end
	end,
})
Content = {
	none = { SourceType = "None" },
	fromObject = function(o) return { SourceType = "Object", Object = o } end,
	fromUri = function(u) return { SourceType = "Uri", Uri = u } end,
}

-- ------------------------------------------------------------------------------------------------ DataModel
game = Instance.new("DataModel")
game.Name = "Game"
local services = {}
local SERVICE_CLASS = { Workspace = "Workspace", Players = "Players", RunService = "RunService", UserInputService = "UserInputService",
	TweenService = "TweenService", HttpService = "HttpService", StarterGui = "StarterGui", GuiService = "GuiService", Stats = "Stats",
	TextService = "TextService", CoreGui = "CoreGui", Lighting = "Lighting", ReplicatedStorage = "ReplicatedStorage",
	ReplicatedFirst = "ReplicatedFirst", SoundService = "SoundService", ContentProvider = "ContentProvider",
	ContextActionService = "ContextActionService", Teams = "Teams", Chat = "Chat", TextChatService = "TextChatService",
	StarterPlayer = "StarterPlayer", StarterPack = "StarterPack", CollectionService = "CollectionService",
	PhysicsService = "PhysicsService", UserGameSettings = "UserGameSettings", MarketplaceService = "MarketplaceService",
	VirtualUser = "VirtualUser", Debris = "Debris", LogService = "LogService", AssetService = "AssetService",
	VirtualInputManager = "VirtualInputManager" }
local function getService(name)
	local s = services[name]
	if s then return s end
	local cn = SERVICE_CLASS[name]
	if not cn then error("'" .. tostring(name) .. "' is not a valid Service name", 2) end
	s = Instance.new(cn)
	s.Name = name
	if name ~= "UserGameSettings" then s.Parent = game end
	services[name] = s
	return s
end
-- M.coreGuiLocked: CoreGui can't be had (like an executor without the access)
C.DataModel.Methods.GetService = function(self, name)
	if name == "CoreGui" and M.coreGuiLocked then error("The current thread cannot access 'CoreGui' (mock)", 2) end
	return getService(name)
end
C.DataModel.Methods.FindService = function(self, name) return services[name] end
C.DataModel.Methods.IsLoaded = function() return true end
-- game:HttpGet (executors): M.http[url] = the body, or { error = "..." } to fail; an unknown url fails;
-- M.httpLog lists every url asked for; M.noHttpGet makes it fail like a missing function; M.httpDelay = frames
-- the request takes (it yields)
M.http, M.httpLog = {}, {}
C.DataModel.Methods.HttpGet = function(_, url)
	M.httpLog[#M.httpLog + 1] = url
	if M.noHttpGet then error("HttpGet is not available (mock)", 2) end
	if M.httpDelay then for _ = 1, M.httpDelay do task.wait() end end
	local v = M.http[url]
	if v == nil then error("HTTP 404 (mock)", 2) end
	if type(v) == "table" then error(v.error, 2) end
	return v
end
C.DataModel.Methods.BindToClose = function() end
C.DataModel.Events = { "Loaded" }
-- settings().Rendering.QualityLevel (Enum.QualityLevel: Automatic 0, Level01..Level21 = 1..21): M.renderQuality
M.renderQuality = { Name = "Automatic", Value = 0 }
settings = function() return { Rendering = { QualityLevel = M.renderQuality } } end
UserSettings = function()
	local us = { GetService = function(_, n) return getService(n) end, IsUserFeatureEnabled = function() return false end }
	return us
end
for name in pairs(SERVICE_CLASS) do if name ~= "UserGameSettings" then getService(name) end end
do -- TextChatService's chat bar settings (IsFocused = the player is typing in the new chat)
	local bar = Instance.new("ChatInputBarConfiguration")
	bar.Name = "ChatInputBarConfiguration"
	bar.Parent = services.TextChatService
	M.chatBar = bar
	-- the new chat's input bar (live path, EToH kit test place 2026-11-22); M.chatSent: the texts it sent
	local parent = services.CoreGui
	for _, name in ipairs({ "ExperienceChat", "appLayout", "chatInputRow", "fillArea", "chatInputBar", "ChatInputBarV2",
		"Container", "InputGroup", "TextContainer", "TextBoxContainer" }) do
		local f = Instance.new(name == "ExperienceChat" and "ScreenGui" or "Frame")
		f.Name = name
		f.Parent = parent
		parent = f
	end
	local box = Instance.new("TextBox")
	box.Name = "TextBox"
	box.Text = ""
	box.Parent = parent
	M.chatBox = box
	M.chatSent = {}
end
workspace = services.Workspace
Workspace = workspace
do local t = Instance.new("Terrain"); t.Name = "Terrain"; t.Anchored = true; t.Parent = workspace end
M.services = services

-- ------------------------------------------------------------------------------------------------ service methods
local TS = C.TweenService.Methods
TS.Create = function(_, inst, info, goals)
	local tw = { Completed = M.newSignal("Tween.Completed"), PlaybackState = nil }
	function tw:Play()
		if M.tweenLog then table.insert(M.tweenLog, { inst = inst, goals = goals }) end
		for k, v in pairs(goals) do inst[k] = v end
		task.defer(function() tw.Completed:Fire(Enum.PlaybackState and Enum.PlaybackState.Completed) end)
	end
	function tw:Cancel() end
	function tw:Pause() end
	function tw:Destroy() end
	return setmetatable(tw, { __type = "Instance" })
end
TS.GetValue = function(_, a) return a end

C.HttpService.Methods.JSONEncode = function(_, v) return M.JSON.encode(v) end
C.HttpService.Methods.JSONDecode = function(_, s) return M.JSON.decode(s) end
local guidN = 0
C.HttpService.Methods.GenerateGUID = function(_, wrap)
	guidN = guidN + 1
	local g = string.format("%08x-0000-4000-8000-%012x", guidN, guidN)
	return wrap == false and g or ("{" .. g .. "}")
end

M.coreSet = {}
C.StarterGui.Methods.SetCore = function(_, k, v) M.coreSet[k] = v end
C.StarterGui.Methods.GetCore = function(_, k) return M.coreSet[k] end
M.coreGuiEnabled = {}
C.StarterGui.Methods.SetCoreGuiEnabled = function(_, t, v) M.coreGuiEnabled[t] = v end
C.StarterGui.Methods.GetCoreGuiEnabled = function(_, t) local v = M.coreGuiEnabled[t]; if v == nil then return true end return v end

C.GuiService.Methods.GetGuiInset = function() return Vector2.new(0, M.inset), Vector2.new(0, 0) end
C.GuiService.Methods.IsTenFootInterface = function() return false end
C.GuiService.Methods.CloseInspectMenu = function() end

local function textWidth(text, size, adv)
	local w = 0
	for line in (tostring(text) .. "\n"):gmatch("(.-)\n") do w = math.max(w, utf8.len(line) or #line) end
	return w * size * adv
end
M.enumFontAdvance = { Code = 0.5, RobotoMono = 0.6001, Arcade = 1.0 }
-- text model. Default: the em is TextSize and a line is TextSize tall. M.textLineModel = true: a line
-- (TextSize) holds the font's whole ascender..descender, so the em is TextSize * upm / (asc + desc)
-- (Roboto Mono 2048 / 2701), the way Roblox's text engine sizes fonts.
M.textLineModel = false
M.fontEmPerLine = { RobotoMono = 2048 / 2701, Inconsolata = 1000 / 1049 }
local ENUM_FAMILY = { Code = "Inconsolata", RobotoMono = "RobotoMono" }
function M.emScale(family)
	if not M.textLineModel then return 1 end
	return M.fontEmPerLine[family or ""] or 0.8
end
C.TextService.Methods.GetTextSize = function(_, text, size, font, frame)
	local fname = font and font.Name or ""
	local adv = (M.enumFontAdvance[fname] or 0.5) * M.emScale(ENUM_FAMILY[fname])
	local lines = select(2, tostring(text):gsub("\n", "")) + 1
	return Vector2.new(textWidth(text, size, adv), lines * size)
end
C.TextService.Methods.GetTextBoundsAsync = function(_, params)
	local fam = params.Font and params.Font.Family or ""
	local name = fam:match("families/(.-)%.json") or ""
	local adv = (M.fontFamilyAdvance[name] or 0.5) * M.emScale(name)
	local lines = select(2, tostring(params.Text):gsub("\n", "")) + 1
	return Vector2.new(textWidth(params.Text, params.Size, adv), lines * params.Size)
end

C.ContentProvider.Methods.PreloadAsync = function() end
C.ContextActionService.Methods.BindAction = function() end
C.ContextActionService.Methods.BindActionAtPriority = function() end
C.ContextActionService.Methods.UnbindAction = function() end
C.ContextActionService.Methods.SetTitle = function() end
C.CollectionService.Methods.GetTagged = function() return {} end
C.CollectionService.Methods.GetInstanceAddedSignal = function() return M.newSignal("tag") end
C.CollectionService.Methods.GetInstanceRemovedSignal = function() return M.newSignal("tag") end
C.SoundService.Methods.PlayLocalSound = function() end
C.Debris.Methods.AddItem = function() end

-- RunService
local binds = {}
M.binds = binds
C.RunService.Methods.BindToRenderStep = function(_, name, prio, fn)
	for i = #binds, 1, -1 do if binds[i].name == name then table.remove(binds, i) end end
	binds[#binds + 1] = { name = name, prio = prio, fn = fn }
	table.sort(binds, function(a, b) return a.prio < b.prio end)
end
C.RunService.Methods.UnbindFromRenderStep = function(_, name)
	for i = #binds, 1, -1 do if binds[i].name == name then table.remove(binds, i) end end
end
C.RunService.Methods.IsClient = function() return true end
C.RunService.Methods.IsServer = function() return false end
C.RunService.Methods.IsStudio = function() return false end
C.RunService.Methods.IsRunning = function() return true end
C.RunService.Methods.IsRunMode = function() return false end

-- UserInputService
M.mouse = Vector2.new(960, 540)
M.mouseDelta = Vector2.new(0, 0)
M.keysDown = {}
M.buttonsDown = {}
M.focusedBox = nil
local U = C.UserInputService.Methods
U.GetMouseLocation = function() return M.mouse end
U.GetMouseDelta = function() return M.mouseDelta end
U.IsKeyDown = function(_, kc) return M.keysDown[kc] == true end
U.IsMouseButtonPressed = function(_, t) return M.buttonsDown[t] == true end
-- like the Roblox client, GetFocusedTextBox() doesn't report a text box inside CoreGui (the new chat
-- bar, interfaces under gethui()). M.focus(box) focuses a text box (nil = none) and fires its events.
local function inCoreGui(inst)
	local a = inst
	while a do
		if a == services.CoreGui then return true end
		a = a.Parent
	end
	return false
end
U.GetFocusedTextBox = function()
	local b = M.focusedBox
	-- (M.focusedChatBarSeen: the chat bar focused by a script IS reported, live 2026-11-22, Real at identity 8)
	if b and inCoreGui(b) and not (M.focusedChatBarSeen and b == M.chatBox) then return nil end
	return b
end
-- (submitted: the old box lost focus by Enter. The new chat's bar (M.chatBox) sends a submitted text like Roblox:
-- M.chatSent gets it and the bar empties after FocusLost; M.chatBar.IsFocused follows its focus)
function M.focus(box, submitted)
	local old = M.focusedBox
	if old == box then return end
	M.focusedBox = box
	if old then
		if old == M.chatBox then M.chatBar.IsFocused = false end
		local sentText = old.Text
		if old == M.chatBox and submitted == true and M.chatClearFirst then old.Text = "" end
		old.FocusLost:Fire(submitted == true, nil)
		if old == M.chatBox and submitted == true then
			if sentText ~= "" then M.chatSent[#M.chatSent + 1] = sentText end
			old.Text = ""
		end
	end
	if box then
		if box == M.chatBox then M.chatBar.IsFocused = true end
		box.Focused:Fire()
	end
end
C.TextBox.Methods.IsFocused = function(self) return M.focusedBox == self end
C.TextBox.Methods.CaptureFocus = function(self) M.focus(self) end
C.TextBox.Methods.ReleaseFocus = function(self, submitted) if M.focusedBox == self then M.focus(nil, submitted) end end
U.GetKeysPressed = function()
	local out = {}
	for k, v in pairs(M.keysDown) do if v then out[#out + 1] = { KeyCode = k } end end
	return out
end
U.GetLastInputType = function() return Enum.UserInputType.Keyboard end
U.GetMouseButtonsPressed = function() return {} end
U.GetConnectedGamepads = function() return {} end
U.GetNavigationGamepads = function() return {} end
U.GetStringForKeyCode = function(_, kc) return kc.Name end
U.GetImageForKeyCode = function() return "" end
U.GetPlatform = function() return Enum.Platform and Enum.Platform.Windows end
U.GetDeviceAcceleration = function() return nil end

-- Workspace / Camera
C.Workspace.Methods.Raycast = function() return nil end
C.Workspace.Methods.GetPartBoundsInRadius = function() return {} end
C.Workspace.Methods.GetPartBoundsInBox = function() return {} end
C.Workspace.Methods.GetPartsInPart = function() return {} end
C.Workspace.Methods.GetServerTimeNow = function() return M.now end
C.Workspace.Methods.GetRealPhysicsFPS = function() return 60 end
C.Workspace.Methods.FindPartOnRay = function() return nil, Vector3.zero end
C.Workspace.Methods.FindPartOnRayWithIgnoreList = function() return nil, Vector3.zero end
C.Workspace.Methods.Blockcast = function() return nil end
C.Workspace.Methods.Spherecast = function() return nil end
C.Workspace.Methods.Shapecast = function() return nil end
-- (one engine call for many parts: counted as one write; M.bulkMoves = calls, M.bulkParts = parts moved, the log
-- names the writes "CFrame@bulk")
M.bulkMoves, M.bulkParts = 0, 0
C.Workspace.Methods.BulkMoveTo = function(_, parts, cfs)
	assert(#parts == #cfs, "BulkMoveTo: as many CFrames as parts")
	M.bulkMoves, M.bulkParts = M.bulkMoves + 1, M.bulkParts + #parts
	M.propWrites = M.propWrites + 1
	M.inBulk = true
	local ok, err = pcall(function() for i, p in ipairs(parts) do p.CFrame = cfs[i] end end)
	M.inBulk = false
	if not ok then error(err, 2) end
end
C.Model.Methods.GetPivot = function(self)
	local pp = self.PrimaryPart
	if pp then return pp.CFrame end
	for _, d in ipairs(self:GetDescendants()) do if d:IsA("BasePart") then return d.CFrame end end
	return CFrame.new()
end
C.Model.Methods.PivotTo = function(self, cf)
	local cur = self:GetPivot()
	local delta = cf * cur:Inverse()
	for _, d in ipairs(self:GetDescendants()) do if d:IsA("BasePart") then d.CFrame = delta * d.CFrame end end
end
C.Model.Methods.GetBoundingBox = function(self) return self:GetPivot(), Vector3.new(4, 5, 2) end
C.Model.Methods.GetExtentsSize = function() return Vector3.new(4, 5, 2) end
C.Model.Methods.SetPrimaryPartCFrame = function(self, cf) self:PivotTo(cf) end
C.Model.Methods.GetPrimaryPartCFrame = function(self) return self:GetPivot() end
C.Model.Methods.BreakJoints = function() end
-- (the voxels a Terrain holds: M.terrainCells, 0 by default)
C.Terrain.Methods.CountCells = function() return M.terrainCells or 0 end
C.BasePart.Methods.GetPivot = function(self) return self.CFrame end
C.BasePart.Methods.PivotTo = function(self, cf) self.CFrame = cf end
C.BasePart.Methods.GetTouchingParts = function() return {} end
C.BasePart.Methods.GetConnectedParts = function(self) return { self } end
C.BasePart.Methods.GetJoints = function() return {} end
C.BasePart.Methods.GetMass = function(self) local s = self.Size; return s.X * s.Y * s.Z * 0.7 end
C.BasePart.Methods.GetRootPart = function(self) return self end
C.BasePart.Methods.ApplyImpulse = function() end
C.BasePart.Methods.SetNetworkOwner = function() end
C.BasePart.Methods.GetNetworkOwner = function() return nil end
C.BasePart.Methods.CanSetNetworkOwnership = function() return false end
-- Roblox: "the linear velocity of the part's assembly at the given position" = the centre of mass's velocity
-- + angular velocity x (position - centre of mass)
C.BasePart.Methods.GetVelocityAtPosition = function(self, pos)
	local v, w = self.AssemblyLinearVelocity, self.AssemblyAngularVelocity
	if not pos or w.Magnitude == 0 then return v end
	return v + w:Cross(pos - self.AssemblyCenterOfMass)
end
C.BasePart.Events = { "Touched", "TouchEnded" }
-- Attachment world values: the parent part's CFrame times the attachment's (Position when its CFrame has none);
-- the axis is the X axis
C.Attachment.Dynamic = function(self, k)
	if k ~= "WorldCFrame" and k ~= "WorldPosition" and k ~= "WorldAxis" then return nil end
	local p = self.Parent
	local base = (p and p:IsA("BasePart")) and p.CFrame or CFrame.new()
	local lc = self.CFrame
	if lc.Position.Magnitude == 0 then lc = CFrame.new(self.Position) * lc end
	local w = base * lc
	if k == "WorldCFrame" then return w elseif k == "WorldPosition" then return w.Position end
	return w.RightVector
end
local function project(cam, v)
	local cf = cam.CFrame
	local rel = cf:PointToObjectSpace(v)
	local depth = -rel.Z
	local vp = M.viewport
	local f = (vp.Y / 2) / math.tan(math.rad(cam.FieldOfView) / 2)
	if depth <= 0 then return Vector3.new(0, 0, depth), false end
	local x = vp.X / 2 + rel.X / depth * f
	local y = vp.Y / 2 - rel.Y / depth * f
	local on = x >= 0 and x <= vp.X and y >= 0 and y <= vp.Y
	return Vector3.new(x, y, depth), on
end
C.Camera.Methods.WorldToViewportPoint = function(self, v) return project(self, v) end
C.Camera.Methods.WorldToScreenPoint = function(self, v)
	local p, on = project(self, v)
	return Vector3.new(p.X, p.Y - M.inset, p.Z), on
end
local function ray(self, x, y)
	local vp = M.viewport
	local f = (vp.Y / 2) / math.tan(math.rad(self.FieldOfView) / 2)
	local dir = Vector3.new((x - vp.X / 2) / f, -(y - vp.Y / 2) / f, -1).Unit
	local cf = self.CFrame
	return Ray.new(cf.Position, cf:VectorToWorldSpace(dir))
end
C.Camera.Methods.ViewportPointToRay = function(self, x, y) return ray(self, x, y) end
C.Camera.Methods.ScreenPointToRay = function(self, x, y) return ray(self, x, y + M.inset) end
C.Camera.Methods.GetPartsObscuringTarget = function() return {} end
C.Camera.Methods.ZoomToExtents = function() end
C.Camera.Methods.Interpolate = function() end
C.Camera.Methods.GetRenderCFrame = function(self) return self.CFrame end
C.Camera.Methods.GetRoll = function() return 0 end

-- Humanoid
-- (live: while Humanoid.EvaluateStateMachine is off, GetState() says Jumping whatever the state is; the state
-- itself is kept and is back when it is switched on again)
C.Humanoid.Methods.GetState = function(self)
	local d = rawget(self, "_d")
	if d.props.EvaluateStateMachine == false and not M.inPhysics then return Enum.HumanoidStateType.Jumping end
	return d.state
end
C.Humanoid.Methods.ChangeState = function(self, st)
	-- Roblox converts a number / name argument to the EnumItem
	if type(st) == "number" then st = Enum.HumanoidStateType:FromValue(st) elseif type(st) == "string" then st = Enum.HumanoidStateType[st] end
	local d = rawget(self, "_d")
	local old = d.state
	-- M.refuseScriptFreefall: a script can't end a jump (Jumping -> Freefall outside the physics step)
	if M.refuseScriptFreefall and not M.inPhysics and old == Enum.HumanoidStateType.Jumping and st == Enum.HumanoidStateType.Freefall then return end
	d.state = st
	if old ~= st then self.StateChanged:Fire(old, st) end
end
C.Humanoid.Methods.SetStateEnabled = function(self, st, v)
	local d = rawget(self, "_d")
	d.stateEnabled = d.stateEnabled or {}
	d.stateEnabled[st] = v
end
C.Humanoid.Methods.GetStateEnabled = function(self, st)
	local d = rawget(self, "_d")
	local v = d.stateEnabled and d.stateEnabled[st]
	if v == nil then return true end
	return v
end
M.moveCalls = 0
-- (like Roblox, live 2026-11-29: MoveDirection is the direction only, length 1 or 0; a shorter move walks slower,
-- Move(0.5 x forward) walks at 8 with MoveDirection length 1. M.walkVector(hum) is what the walking uses)
C.Humanoid.Methods.Move = function(self, dir, rel)
	M.moveCalls = M.moveCalls + 1
	local props = rawget(self, "_d").props
	local flat = dir.Magnitude
	local walk = flat > 1 and dir.Unit or dir
	props.MoveDirection = flat > 1e-9 and dir.Unit or Vector3.zero
	props._walk, props._walkFor = walk, props.MoveDirection
end
function M.walkVector(hum)
	local props = rawget(hum, "_d").props
	if props._walk and props._walkFor == hum.MoveDirection then return props._walk end
	return hum.MoveDirection
end
C.Humanoid.Methods.MoveTo = function() end
C.Humanoid.Methods.TakeDamage = function(self, n) self.Health = self.Health - n end
C.Humanoid.Methods.EquipTool = function(self, tool) tool.Parent = self.Parent end
C.Humanoid.Methods.UnequipTools = function(self)
	local ch = self.Parent
	local bp = M.player and M.player:FindFirstChildOfClass("Backpack")
	for _, t in ipairs(ch:GetChildren()) do if t:IsA("Tool") and bp then t.Parent = bp end end
end
C.Humanoid.Methods.GetPlayingAnimationTracks = function(self)
	local a = self:FindFirstChildOfClass("Animator")
	return a and a:GetPlayingAnimationTracks() or {}
end
C.Humanoid.Methods.ApplyDescription = function() end
C.Humanoid.Methods.GetAppliedDescription = function() return Instance.new("HumanoidDescription") end
C.Humanoid.Methods.BuildRigFromAttachments = function() end
local function loadAnim(self, anim)
	local d = rawget(self, "_d")
	d.tracks = d.tracks or {}
	local tr = Instance.new("AnimationTrack")
	tr.Animation = anim
	tr.Name = anim and anim.Name or "Track"
	local td = rawget(tr, "_d")
	td.owner = self
	d.tracks[#d.tracks + 1] = tr
	return tr
end
C.Humanoid.Methods.LoadAnimation = loadAnim
C.Animator.Methods.LoadAnimation = loadAnim
C.Animator.Methods.GetPlayingAnimationTracks = function(self)
	local d = rawget(self, "_d")
	local out = {}
	for _, t in ipairs(d.tracks or {}) do if t.IsPlaying then out[#out + 1] = t end end
	return out
end
C.Animator.Methods.StepAnimations = function() end
C.Animator.Methods.ApplyJointVelocities = function() end
C.AnimationTrack.Methods.Play = function(self, fade, weight, speed)
	self.IsPlaying = true
	if speed then self.Speed = speed end
	local owner = rawget(self, "_d").owner
	if owner and owner.AnimationPlayed then owner.AnimationPlayed:Fire(self) end
end
C.AnimationTrack.Methods.Stop = function(self) self.IsPlaying = false; self.Stopped:Fire() end
C.AnimationTrack.Methods.AdjustSpeed = function(self, s) self.Speed = s end
C.AnimationTrack.Methods.AdjustWeight = function(self, w) self.WeightTarget = w end
C.AnimationTrack.Methods.GetMarkerReachedSignal = function() return M.newSignal("marker") end
C.AnimationTrack.Methods.GetTimeOfKeyframe = function() return 0 end
C.Sound.Methods.Play = function(self) self.Playing = true; self.IsPlaying = true; M.soundPlays = (M.soundPlays or 0) + 1 end
C.Sound.Methods.Stop = function(self) self.Playing = false; self.IsPlaying = false end
C.VideoFrame.Methods.Play = function(self) self.Playing = true end
C.VideoFrame.Methods.Pause = function(self) self.Playing = false end
-- (M.emits = particles emitted, M.emitLog = { emitter, count })
C.ParticleEmitter.Methods.Emit = function(self, n)
	M.emits = (M.emits or 0) + (n or 16)
	M.emitLog = M.emitLog or {}
	M.emitLog[#M.emitLog + 1] = { self, n }
end
C.Sound.Methods.Pause = function(self) self.Playing = false end
C.Sound.Methods.Resume = function(self) self.Playing = true end
C.Tool.Methods.Activate = function(self) self.Activated:Fire() end
C.Tool.Methods.Deactivate = function(self) self.Deactivated:Fire() end
-- (M.mouseIcon: the mouse's Icon as every mouse object handed out reads it, e.g. the shift lock cursor)
local MOUSE_MT = { __index = function(_, k) if k == "Icon" then return M.mouseIcon or "" end return nil end }
C.Player.Methods.GetMouse = function(self)
	return setmetatable({ Hit = CFrame.new(), Target = nil, X = M.mouse.X, Y = M.mouse.Y - M.inset, ViewSizeX = M.viewport.X,
		ViewSizeY = M.viewport.Y, Move = M.newSignal("mouse.Move"), Button1Down = M.newSignal("b1d"), Button1Up = M.newSignal("b1u"),
		Button2Down = M.newSignal("b2d"), Button2Up = M.newSignal("b2u"), WheelForward = M.newSignal("wf"), WheelBackward = M.newSignal("wb") }, MOUSE_MT)
end
C.Player.Methods.Kick = function() error("kicked (mock)") end
C.Player.Methods.LoadCharacter = function() end
C.Player.Methods.GetNetworkPing = function() return 0.05 end
C.Player.Methods.IsInGroup = function() return false end
C.Player.Methods.GetRankInGroup = function() return 0 end
C.Player.Methods.HasAppearanceLoaded = function() return true end
C.Player.Methods.DistanceFromCharacter = function() return 0 end
C.Players.Methods.GetPlayers = function(self)
	local out = {}
	for _, c in ipairs(self:GetChildren()) do if c:IsA("Player") then out[#out + 1] = c end end
	return out
end
C.Players.Methods.GetPlayerFromCharacter = function(self, ch)
	for _, p in ipairs(self:GetPlayers()) do if p.Character == ch then return p end end
	return nil
end
C.Players.Methods.GetPlayerByUserId = function(self, id)
	for _, p in ipairs(self:GetPlayers()) do if p.UserId == id then return p end end
	return nil
end
C.Players.Methods.GetUserThumbnailAsync = function() return "rbxasset://thumb.png", true end
C.Players.Methods.GetNameFromUserIdAsync = function() return "Player1" end

-- ------------------------------------------------------------------------------------------------ local player + character
local camera = Instance.new("Camera")
camera.Name = "Camera"
camera.Parent = workspace
workspace.CurrentCamera = camera
M.camera = camera

local player = Instance.new("Player")
player.Name = "Player1"
player.Parent = services.Players
services.Players.LocalPlayer = player
M.player = player
local pg = Instance.new("PlayerGui"); pg.Name = "PlayerGui"; pg.Parent = player
local bp = Instance.new("Backpack"); bp.Name = "Backpack"; bp.Parent = player
local ps = Instance.new("PlayerScripts"); ps.Name = "PlayerScripts"; ps.Parent = player

function M.makeCharacter(pos)
	pos = pos or Vector3.new(0, 3, 0)
	local ch = Instance.new("Model")
	ch.Name = "Player1"
	local function part(name, size, offset)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(pos + offset)
		p.Parent = ch
		return p
	end
	local hrp = part("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.zero)
	hrp.Transparency = 1
	local torso = part("Torso", Vector3.new(2, 2, 1), Vector3.zero)
	local head = part("Head", Vector3.new(2, 1, 1), Vector3.new(0, 1.5, 0))
	local la = part("Left Arm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 0, 0))
	local ra = part("Right Arm", Vector3.new(1, 2, 1), Vector3.new(1.5, 0, 0))
	local ll = part("Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, -2, 0))
	local rl = part("Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, -2, 0))
	ch.PrimaryPart = hrp
	local function motor(name, parent, p0, p1, c0, c1)
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0 or CFrame.new()
		m.C1 = c1 or CFrame.new()
		m.Parent = parent
		return m
	end
	motor("RootJoint", hrp, hrp, torso)
	motor("Neck", torso, torso, head, CFrame.new(0, 1, 0), CFrame.new(0, -0.5, 0))
	motor("Left Shoulder", torso, torso, la, CFrame.new(-1, 0.5, 0), CFrame.new(0.5, 0.5, 0))
	motor("Right Shoulder", torso, torso, ra, CFrame.new(1, 0.5, 0), CFrame.new(-0.5, 0.5, 0))
	motor("Left Hip", torso, torso, ll, CFrame.new(-1, -1, 0), CFrame.new(-0.5, 1, 0))
	motor("Right Hip", torso, torso, rl, CFrame.new(1, -1, 0), CFrame.new(0.5, 1, 0))
	local hum = Instance.new("Humanoid")
	hum.Name = "Humanoid"
	hum.RootPart = hrp
	hum.Parent = ch
	local an = Instance.new("Animator"); an.Name = "Animator"; an.Parent = hum
	local animate = Instance.new("LocalScript"); animate.Name = "Animate"; animate.Parent = ch
	for _, n in ipairs({ "idle", "walk", "run", "jump", "fall", "climb", "sit", "toolnone", "toolslash", "toollunge" }) do
		local sv = Instance.new("StringValue"); sv.Name = n; sv.Parent = animate
		local a = Instance.new("Animation"); a.Name = n:sub(1, 1):upper() .. n:sub(2) .. "Anim"; a.AnimationId = "rbxassetid://" .. (#n * 1000); a.Parent = sv
	end
	ch.Parent = workspace
	player.Character = ch
	camera.CameraSubject = hum
	camera.CFrame = CFrame.lookAt(pos + Vector3.new(0, 5, 12), pos)
	return ch
end
M.makeCharacter()

-- simple physics for the character root (so recording sees movement)
-- M.humanoidPhysics = true: a small humanoid model (speed hack tests). On the floor (root at M.floorY + 3)
-- the horizontal velocity is MoveDirection x WalkSpeed (Roblox's humanoid reaches it at once), the Running
-- event reports the speed when it changes; M.jumpNow starts a jump with JumpPower (UseJumpPower) or
-- sqrt(2 x Gravity x JumpHeight) (Roblox docs: the jump is worked out from JumpHeight and the gravity);
-- workspace.Gravity pulls down (semi-implicit Euler)
M.humanoidPhysics = false
M.floorY = 0
M.jumpNow = false
local lastRunSpeed = nil
function M.resetHumanoidModel() lastRunSpeed = nil; M.jumpNow = false end
local function humanoidStep(hrp, hum, dt)
	local g = workspace.Gravity
	local v = hrp.AssemblyLinearVelocity
	local pos = hrp.Position
	local y0 = M.floorY + 3
	local onFloor = pos.Y <= y0 + 1e-6 and v.Y <= 1e-9
	local md = M.walkVector(hum)
	local hv = md * hum.WalkSpeed
	local vy = v.Y
	if onFloor then
		vy = 0
		if M.jumpNow then
			M.jumpNow = false
			vy = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * g * hum.JumpHeight)
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			hum.Jumping:Fire(true)
			lastRunSpeed = nil
		end
	end
	vy = vy - g * dt
	local np = pos + Vector3.new(hv.X, vy, hv.Z) * dt
	if np.Y <= y0 then
		np = Vector3.new(np.X, y0, np.Z)
		vy = 0
		if hum:GetState() ~= Enum.HumanoidStateType.Running then hum:ChangeState(Enum.HumanoidStateType.Running) end
		local sp = Vector3.new(hv.X, 0, hv.Z).Magnitude
		if lastRunSpeed == nil or math.abs(sp - lastRunSpeed) > 1e-6 then
			lastRunSpeed = sp
			hum.Running:Fire(sp)
		end
	elseif hum:GetState() == Enum.HumanoidStateType.Jumping and vy < 0 then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
		hum.FreeFalling:Fire(true)
	end
	hrp.CFrame = hrp.CFrame.Rotation + np
	hrp.AssemblyLinearVelocity = Vector3.new(hv.X, vy, hv.Z)
end
-- M.robloxController = true (with M.humanoidPhysics): Roblox's humanoid controllers as measured in the client
-- (V2.38.17): walking closes 62.5 % of the speed gap per 1/240 s step (a fraction of a step for the rest of the
-- frame), at most 741.6 studs/s^2 on the floor and 143 in the air; AutoRotate turns towards the move direction
-- (a PD controller with spin, see the turning below); a jump works from Running until 0.13 s after the floor is
-- lost (real time), Running turns into Freefall after 0.125 s; FloorMaterial turns Air when the floor is lost; the
-- jump input turns the state Jumping after the step, the Jumping state pushes the vertical speed up to the jump speed at each step's start until a step starts there (then Freefall). Everything in Roblox's 1/240 s
-- steps (the velocity changes at a step's start, then the position moves at it; a frame that isn't whole steps
-- ends with a fraction of one). M.floorEdgeX: no floor at x >= edge.
-- M.floorEdgeFoot (opt-in): the body keeps standing until the root is that far past the edge (live 0.45, facing it)
M.robloxController = false
M.floorEdgeX = nil
M.floorEdgeFoot = nil
-- M.landedTime = s (opt-in): Roblox's Landed state after a landing, for that long in real time (live: ~0.05 s, the
-- same at 2x / 4x, so in game time x s), then Running; no jump from Landed. nil: landings go straight to Running
M.landedTime = nil
local RC = { engOff = 0, jumpedAir = false, applied = false }
function M.resetRobloxController() RC.engOff, RC.jumpedAir, RC.applied, RC.lastRun, RC.prev, RC.finish, RC.landedLeft, RC.walk = 0, false, true, nil, "reset", false, nil, nil end
-- (the Landed timer: real time, also through a step the root is anchored for, like the off-floor timer)
local function landedTick(hum, dt)
	if not M.landedTime then return end
	if hum:GetState() ~= Enum.HumanoidStateType.Landed then RC.landedLeft = nil return end
	RC.landedLeft = (RC.landedLeft or M.landedTime) - dt -- (a Landed left from before a reset: a fresh timer)
	if RC.landedLeft <= 1e-9 then
		RC.landedLeft = nil
		hum:ChangeState(Enum.HumanoidStateType.Running)
	end
end
local function robloxStep(hrp, hum, dt)
	local JUMPING = Enum.HumanoidStateType.Jumping
	-- (whole steps up to a few nanoseconds of noise, like the client's dt, are whole steps)
	local steps = dt * 240
	if math.abs(steps - math.floor(steps + 0.5)) < 1e-3 then steps = math.floor(steps + 0.5); dt = steps / 240 end
	local g = workspace.Gravity
	local v = hrp.AssemblyLinearVelocity
	local pos = hrp.Position
	local y0 = M.floorY + 3
	local look = hrp.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local hasFloor = (M.floorEdgeX == nil) or pos.X < M.floorEdgeX + (M.floorEdgeFoot or 0)
	local onFloor = hasFloor and pos.Y <= y0 + 1e-6 and v.Y <= 1e-9
	if onFloor then RC.engOff, RC.jumpedAir, RC.applied = 0, false, false end
	if M.jumpNow then M.jumpNow, hum.Jump = false, true end -- (the jump button: Jump stays set until a jump takes it)
	landedTick(hum, dt)
	local st = hum:GetState()
	if RC.prev == "reset" then
		RC.prev, RC.finish = st, false
		-- (a state left from before a reset is not a jump)
		if st == JUMPING then hum:ChangeState(Enum.HumanoidStateType.Running); st = hum:GetState() end
	end
	-- M.jumpAtStage (opt-in, V3.13): the jump key is taken when Roblox works the humanoid out at the frame's start
	-- (after PreRender, where the key is set), so the push starts in that frame; the timer off the floor moves on
	-- first (Roblox's order). Off: the key is taken after the frame's steps (the older suites)
	if M.jumpAtStage and hum.Jump then
		local s0 = hum:GetState()
		local tof = (onFloor and 0 or RC.engOff) + dt
		if (s0 == Enum.HumanoidStateType.Running or s0 == Enum.HumanoidStateType.RunningNoPhysics) and hum:GetStateEnabled(JUMPING)
			and not RC.jumpedAir and (onFloor or tof <= 0.13) then
			hum.Jump = false
			hum:ChangeState(JUMPING)
			st = JUMPING
		end
	end
	local vy = onFloor and 0 or v.Y
	-- (a jump finished at a step's start: Freefall from the next frame, measured in the client)
	if RC.finish then
		RC.finish = false
		if st == JUMPING then hum:ChangeState(Enum.HumanoidStateType.Freefall); st = hum:GetState() end
	end
	-- walking (fractional steps of 1/240 s)
	local md = hum.MoveDirection
	local wv = M.walkVector(hum)
	local target = Vector3.new(wv.X, 0, wv.Z) * hum.WalkSpeed
	-- (Running takes the walk only on a frame with a floor: off an edge the last one goes on until it jumps or falls,
	-- measured in the client 2026-12-23)
	if onFloor or not RC.walk or (hum:GetState() ~= Enum.HumanoidStateType.Running and hum:GetState() ~= Enum.HumanoidStateType.Landed) then RC.walk = target else target = RC.walk end
	local hv = Vector3.new(v.X, 0, v.Z)
	local disp = Vector3.zero
	local cap = onFloor and 741.6 or 143
	local left = steps
	while left > 1e-9 do
		local f = math.min(1, left)
		local err = target - hv
		local m = err.Magnitude
		if m > 1e-9 then hv = hv + err * (math.min(m * 0.625 * f, cap / 240 * f) / m) end
		disp = disp + hv * (f / 240)
		left = left - f
	end
	-- turning (AutoRotate, measured in the client): each step the spin becomes 0.58312 x spin + 10/3 x the angle
	-- left (the angle at the frame's start, at most 1 rad in the air), then the yaw moves at it
	local spin = hrp.AssemblyAngularVelocity.Y
	if hum.AutoRotate then
		local e = 0
		if md.Magnitude > 1e-6 then
			local want = math.atan2(-md.X, -md.Z)
			e = (want - yaw + math.pi) % (2 * math.pi) - math.pi
		end
		if st == JUMPING or st == Enum.HumanoidStateType.Freefall then e = math.max(-1, math.min(1, e)) end
		local left = steps
		while left > 1e-9 do
			local f = math.min(1, left)
			spin = spin + f * ((0.58312 - 1) * spin + 10 / 3 * e)
			yaw = yaw + spin * f / 240
			left = left - f
		end
	end
	-- vertical, Roblox's stepping (1/240 s steps, a fraction for the last one: the velocity changes at a step's
	-- start, then the position moves at it). Roblox's Jumping state (Eternal Obbying's copy: jumpingComputeForce,
	-- jumpFinished): a step that starts below the jump speed is pushed up to it and held there for the step; one that
	-- starts at it finishes the jump
	local dyv = 0
	if not onFloor or st == JUMPING then
		local jv = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * g * hum.JumpHeight)
		local left = steps
		while left > 1e-9 do
			local f = math.min(1, left)
			if hum:GetState() == JUMPING and not RC.finish and jv - vy > 1e-3 then
				if not RC.jumpedAir then hum.Jumping:Fire(true) end
				RC.jumpedAir = true
				M.jumpPushes = (M.jumpPushes or 0) + 1
				vy, onFloor = jv, false
			else
				if hum:GetState() == JUMPING then RC.finish = true end
				vy = vy - g * f / 240
			end
			dyv = dyv + vy * f / 240
			left = left - f
		end
	end
	local ny = pos.Y + dyv
	local np = Vector3.new(pos.X + disp.X, ny, pos.Z + disp.Z)
	if not onFloor then RC.engOff = RC.engOff + dt end
	if hasFloor and ny <= y0 and pos.Y >= y0 - 1e-6 then
		np = Vector3.new(np.X, y0, np.Z)
		vy = 0
		local stL = hum:GetState()
		if M.landedTime and (stL == JUMPING or stL == Enum.HumanoidStateType.Freefall) then
			hum:ChangeState(Enum.HumanoidStateType.Landed)
			RC.landedLeft = M.landedTime
		elseif stL ~= Enum.HumanoidStateType.Running and stL ~= Enum.HumanoidStateType.Landed then
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
		RC.engOff, RC.jumpedAir, RC.applied = 0, false, false
	elseif not onFloor or not hasFloor then
		if not hasFloor and onFloor == false and RC.engOff == 0 then RC.engOff = dt end
	end
	-- the jump input turns the state Jumping after the step (the client shows Jumping in PreSimulation before the
	-- jump's first push, measured). Roblox's state table (Eternal Obbying's copy): from Running (not Freefall) a jump
	-- works until 0.13 s off the floor (JUMP_MAX_TIME_OFF_FLOOR), checked before Running turns into Freefall once
	-- it is more than 0.125 s off the floor (OFF_FLOOR_GRACE)
	local wants = hum.Jump
	local grounded = hasFloor and np.Y <= y0 + 1e-6 and vy <= 1e-9
	local stEnd = hum:GetState()
	local canJump = stEnd == Enum.HumanoidStateType.Running or stEnd == Enum.HumanoidStateType.RunningNoPhysics
		or (stEnd == Enum.HumanoidStateType.Landed and not M.landedTime)
	if wants and not M.jumpAtStage and canJump and hum:GetStateEnabled(JUMPING) and not RC.jumpedAir and (grounded or RC.engOff <= 0.13) then
		hum.Jump = false
		hum:ChangeState(JUMPING)
	elseif not grounded and stEnd == Enum.HumanoidStateType.Running and RC.engOff > 0.125 and hum:GetStateEnabled(Enum.HumanoidStateType.Freefall) then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	-- the Running event reports the speed on the floor when it changes (like the plain model)
	if np.Y <= y0 + 1e-6 and vy == 0 and hasFloor then
		local sp = hv.Magnitude
		if RC.lastRun == nil or math.abs(sp - RC.lastRun) > 1e-6 then
			RC.lastRun = sp
			hum.Running:Fire(sp)
		end
	else
		RC.lastRun = nil
	end
	-- (FloorMaterial turns Air on the frame the fall starts, measured in the client)
	hum.FloorMaterial = RC.engOff > 0 and Enum.Material.Air or Enum.Material.Plastic
	RC.prev = hum:GetState()
	hrp.CFrame = CFrame.new(np) * CFrame.Angles(0, yaw, 0)
	hrp.AssemblyLinearVelocity = Vector3.new(hv.X, vy, hv.Z)
	hrp.AssemblyAngularVelocity = Vector3.new(0, spin, 0)
end
-- M.freeParts: parts that move on by their velocity while they are not anchored (M.physicsLog gets
-- { part, anchored } for each of them every physics step: what the physics saw)
M.freeParts = {}
function M.physics(dt)
	for _, p in ipairs(M.freeParts) do
		if M.physicsLog then M.physicsLog[#M.physicsLog + 1] = { p, p.Anchored } end
		if p.Parent and not p.Anchored then p.CFrame = p.CFrame + p.AssemblyLinearVelocity * dt end
	end
	local ch = player.Character
	if not ch then return end
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	if M.physicsLog and hrp then M.physicsLog[#M.physicsLog + 1] = { hrp, hrp.Anchored } end
	-- (Humanoid.EvaluateStateMachine off when the humanoid was worked out for this step, see M.step: nothing of the
	-- humanoid moves on, no timer, no state, no force. M.esmLog gets { anchored, evaluated } for every step)
	local evaluated = M.esmEval ~= false
	if M.esmLog and hrp then M.esmLog[#M.esmLog + 1] = { hrp.Anchored, evaluated } end
	-- (Roblox's humanoid keeps its off-floor timer through a step its root is anchored for: measured live,
	-- Frame Step's held steps used up coyote time)
	if evaluated and hrp and hrp.Anchored and M.humanoidPhysics and M.robloxController and RC.engOff > 0 then RC.engOff = RC.engOff + dt end
	if evaluated and hrp and hrp.Anchored and M.humanoidPhysics and M.robloxController then
		local humA = ch:FindFirstChildOfClass("Humanoid")
		if humA then landedTick(humA, dt) end
	end
	if not hrp or hrp.Anchored then return end
	if M.humanoidPhysics and evaluated then
		local hum = ch:FindFirstChildOfClass("Humanoid")
		M.inPhysics = true
		if hum and M.robloxController then robloxStep(hrp, hum, dt) elseif hum then humanoidStep(hrp, hum, dt) end
		M.inPhysics = false
		return
	end
	local v = hrp.AssemblyLinearVelocity
	if v.Magnitude > 0 then
		hrp.CFrame = hrp.CFrame + v * dt
	end
end

-- ------------------------------------------------------------------------------------------------ executor API
M.fs = {}      -- path -> contents
M.folders = { [""] = true }
local function norm(p) return (tostring(p):gsub("\\", "/"):gsub("/+$", "")) end
writefile = function(p, c)
	p = norm(p)
	local dir = p:match("^(.*)/[^/]*$")
	if dir and not M.folders[dir] then error("writefile: folder does not exist: " .. dir) end
	assert(type(c) == "string", "writefile expects a string")
	M.fs[p] = c
end
readfile = function(p)
	p = norm(p)
	local c = M.fs[p]
	if c == nil then error("readfile: file does not exist: " .. p) end
	return c
end
isfile = function(p) return M.fs[norm(p)] ~= nil end
isfolder = function(p) return M.folders[norm(p)] == true end
makefolder = function(p)
	p = norm(p)
	local acc = ""
	for part in p:gmatch("[^/]+") do
		acc = (acc == "") and part or (acc .. "/" .. part)
		M.folders[acc] = true
	end
end
listfiles = function(p)
	p = norm(p)
	local out = {}
	for path in pairs(M.fs) do
		local dir = path:match("^(.*)/[^/]*$") or ""
		if dir == p then out[#out + 1] = path end
	end
	for f in pairs(M.folders) do
		local dir = f:match("^(.*)/[^/]*$") or ""
		if dir == p and f ~= p then out[#out + 1] = f end
	end
	table.sort(out)
	return out
end
delfile = function(p) M.fs[norm(p)] = nil end
delfolder = function(p) M.folders[norm(p)] = nil end
-- renamefile(old, new) like Real's (seen live): a file, or a whole folder with everything in it; a file already
-- at the new path is replaced. M.renameLog lists the calls; M.renameFail makes it error
M.renameLog = {}
renamefile = function(a, b)
	a, b = norm(a), norm(b)
	M.renameLog[#M.renameLog + 1] = a .. " -> " .. b
	if M.renameFail then error("renamefile: " .. tostring(M.renameFail)) end
	if M.fs[a] ~= nil then
		M.fs[b], M.fs[a] = M.fs[a], nil
		return
	end
	if not M.folders[a] then error("renamefile: does not exist: " .. a) end
	local fs, folders = {}, {}
	for p, c in pairs(M.fs) do
		if p:sub(1, #a + 1) == a .. "/" then fs[p] = c end
	end
	for f in pairs(M.folders) do
		if f == a or f:sub(1, #a + 1) == a .. "/" then folders[f] = true end
	end
	for p, c in pairs(fs) do M.fs[p] = nil; M.fs[b .. p:sub(#a + 1)] = c end
	for f in pairs(folders) do M.folders[f] = nil; M.folders[b .. f:sub(#a + 1)] = true end
	makefolder(b)
end
appendfile = function(p, c) M.fs[norm(p)] = (M.fs[norm(p)] or "") .. c end
lz4compress = function(s) return M.LZ4.compress(s) end
lz4decompress = function(s, n) return M.LZ4.decompress(s, n) end
-- M.customAssetMax: like Real on dzr's PC (live 2026-12-06), a path longer than this many characters errors
-- "Failed to create destination directory" (Real copies the file under Roblox's content folder: 51 worked, 52 didn't)
getcustomasset = function(p)
	p = norm(p)
	if M.customAssetMax and #p > M.customAssetMax then error("Failed to create destination directory") end
	if M.fs[p] == nil then error("getcustomasset: file does not exist: " .. p) end
	return "rbxasset://custom/" .. p
end
local genvT = {}
getgenv = function() return genvT end
M.genv = genvT
-- M.clonerefDistinct: like Real, cloneref gives a second reference to the same instance (never == to the
-- instance itself; what Parent returns is the instance's own reference)
cloneref = function(x)
	if M.clonerefDistinct and type(x) == "table" and rawget(x, "_d") then return setmetatable({ _d = rawget(x, "_d") }, getmetatable(x)) end
	return x
end
-- gethiddenproperty / sethiddenproperty (Real docs: read / write a property scripts can't reach). The mock keeps
-- them in M.hidden[instance][name]; Workspace.PhysicsSteppingMethod starts Default. M.noHidden: both error (no such function),
-- M.hiddenLog = every write { instance, name, value }
M.hidden = { [services.Workspace] = { PhysicsSteppingMethod = Enum.PhysicsSteppingMethod.Default } }
M.hiddenLog = {}
gethiddenproperty = function(inst, name)
	if M.noHidden then error("no hidden properties (mock)", 2) end
	local t = M.hidden[inst]
	if t == nil or t[name] == nil then error(tostring(name) .. " is not a hidden property (mock)", 2) end
	return t[name], true
end
sethiddenproperty = function(inst, name, value)
	if M.noHidden then error("no hidden properties (mock)", 2) end
	local t = M.hidden[inst]
	if t == nil or t[name] == nil then error(tostring(name) .. " is not a hidden property (mock)", 2) end
	t[name] = value
	M.hiddenLog[#M.hiddenLog + 1] = { inst, name, value }
	return true
end
local hui = Instance.new("Folder")
hui.Name = "HiddenUI"
hui.Parent = services.CoreGui
gethui = function() if M.noHui then return nil end return hui end
-- hookfunction / restorefunction (Real docs: the target keeps its identity and runs the replacement, the
-- returned copy runs the original). Plain Lua can't change a function in place, so the mock keeps the
-- replacement in M.hooks[target] (M.callHooked runs a function the way the hooked client would);
-- M.hookFail makes hookfunction error
M.hooks = {}
hookfunction = function(target, replacement)
	if M.hookFail then error("hookfunction failed (mock)", 2) end
	M.hooks[target] = replacement
	return function(...) return target(...) end
end
restorefunction = function(target) M.hooks[target] = nil end
function M.callHooked(f, ...) return (M.hooks[f] or f)(...) end
M.hui = hui
M.windowActive = true
isrbxactive = function() return M.windowActive end
M.inputLog = {}
local function logInput(kind) return function(...) M.inputLog[#M.inputLog + 1] = { kind, ... } end end
keypress = logInput("keypress")
keyrelease = logInput("keyrelease")
mouse1press = logInput("mouse1press")
mouse1release = logInput("mouse1release")
mouse2press = logInput("mouse2press")
mouse2release = logInput("mouse2release")
-- Real's mouse as measured in the client, when M.realMouse = { w = screen width, h = height, ox, oy = client
-- origin on the screen }: mousemoveabs scales with integer maths (the factor 65535 / (size - 1) cut to a whole
-- number), and Roblox reports where the cursor was before the latest mouse event (a move shows up when the
-- next event comes; a 1 px relative step back and forth moves nothing at that speed)
M.realMouse, M.osMouse = nil, nil
local function realAxis(v, o, size)
	local n = (v + o) * math.floor(65535 / (size - 1))
	return math.floor(n * size / 65536) - o
end
mousemoveabs = function(x, y)
	M.inputLog[#M.inputLog + 1] = { "mousemoveabs", x, y }
	local r = M.realMouse
	if not r then M.mouse = Vector2.new(x, y) return end
	local nx, ny = realAxis(x, r.ox, r.w), realAxis(y, r.oy, r.h)
	local cur = M.osMouse or M.mouse
	if cur.X ~= nx or cur.Y ~= ny then -- a mouse event: Roblox now shows where the cursor was before it
		M.mouse = cur
		M.osMouse = Vector2.new(nx, ny)
	end
end
mousemoverel = function(dx, dy)
	M.inputLog[#M.inputLog + 1] = { "mousemoverel", dx, dy }
	if M.realMouse and M.osMouse then M.mouse = M.osMouse end
end
mousescroll = logInput("mousescroll")
-- the garbage collector: M.gcTables (tests add tables); getgc(true) returns them all, filtergc the ones with
-- every key in options.Keys (Real docs)
M.gcTables, M.gcCalls = {}, { getgc = 0, filtergc = 0 }
getgc = function(includeTables)
	M.gcCalls.getgc = M.gcCalls.getgc + 1
	return includeTables and table.clone(M.gcTables) or {}
end
filtergc = function(kind, options, one)
	M.gcCalls.filtergc = M.gcCalls.filtergc + 1
	local out = {}
	if kind == "table" then
		for _, t in ipairs(M.gcTables) do
			local match = true
			for _, k in ipairs(options.Keys or {}) do
				if rawget(t, k) == nil then match = false break end
			end
			if match then
				if one then return t end
				out[#out + 1] = t
			end
		end
	end
	if one then return nil end
	return out
end
identifyexecutor = function() return "MockExec", "1.0" end
-- getconnections (Real docs: connection objects with Enabled, Function, Disable, Enable...; a new object for
-- each call, like Real's). M.noGetConnections hides it
getconnections = function(sig)
	if M.noGetConnections then error("getconnections is not available") end
	local out = {}
	for _, c in ipairs(sig._conns or {}) do
		out[#out + 1] = {
			Function = c._fn, Enabled = not c._disabled,
			Disable = function() c._disabled = true end,
			Enable = function() c._disabled = false end,
			Disconnect = function() c:Disconnect() end,
		}
	end
	M.getconnectionsCalls = (M.getconnectionsCalls or 0) + 1
	return out
end

-- print / warn capture
local realPrint = print
M.realPrint = realPrint
print = function(...)
	local t = {}
	for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
	M.logs[#M.logs + 1] = table.concat(t, " ")
	if M.echo then realPrint(...) end
end
warn = function(...)
	local t = {}
	for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
	M.logs[#M.logs + 1] = "WARN " .. table.concat(t, " ")
	if M.echo then realPrint("WARN", ...) end
end

-- ------------------------------------------------------------------------------------------------ frame driver
local RS = services.RunService
-- M.simDt: nil = the simulation moves on with the frame's dt, or a function(dt) -> the simulated time of the
-- frame (Roblox steps physics in 1/240 s steps, so at high frame rates a frame simulates 0, 1 or 2 steps).
-- time() returns the simulation clock M.simNow
M.simNow = 0
function M.step(dt)
	dt = dt or (1 / 60)
	local sdt = dt
	if M.simDt then sdt = M.simDt(dt) end
	M.clockTicks = 0
	M.clockOff = 0
	M.now = M.now + dt
	M.simNow = M.simNow + sdt
	M.frame = M.frame + 1
	-- (measured in the Roblox client: RenderStepped, its waiting threads first, then PreRender)
	RS.RenderStepped:Fire(dt)
	RS.PreRender:Fire(dt)
	for _, b in ipairs(table.clone(binds)) do
		local ok, err = pcall(b.fn, dt)
		if not ok then M.logs[#M.logs + 1] = "BIND ERROR " .. b.name .. ": " .. tostring(err) end
	end
	-- (M.shiftLockSnap: Roblox turns a shift locked character to the camera after each frame is drawn. Measured in
	-- the client: with UserGameSettings.RotationType CameraRelative, between PreRender and PreAnimation the Y angle
	-- of the root's orientation becomes the camera's; a tilt - its X and Z angles - is kept)
	if M.shiftLockSnap and UserSettings():GetService("UserGameSettings").RotationType == Enum.RotationType.CameraRelative then
		local ch = M.player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local cam = workspace.CurrentCamera
		if root and h and h.AutoRotate and not root.Anchored and cam then
			local x, _, z = root.CFrame:ToOrientation()
			local _, cy = cam.CFrame:ToOrientation()
			root.CFrame = CFrame.new(root.Position) * CFrame.fromOrientation(x, cy, z)
		end
	end
	-- PreAnimation starts at a fixed point of the frame (like Roblox: shortly after the frame starts), so the
	-- time from one PreAnimation to the next is exactly the frame's dt; with M.jobMs the jobs take jobMs
	M.clockOff = M.jobMs and math.max(0, dt - M.jobMs / 1000) or 0
	M.clockTicks = 0
	-- (M.preAnimNeedsPhysics: no PreAnimation on a frame without a physics step, as measured in the Roblox client:
	-- 12 s at 165 FPS, 1978 frames PreRender > PreAnimation > PreSimulation > PostSimulation > Heartbeat and 2 frames
	-- PreRender > Heartbeat. Off by default: the suites written before that was measured fire it every frame)
	if sdt > 0 or not M.preAnimNeedsPhysics then
		RS.PreAnimation:Fire(dt)
		-- (Roblox works the humanoid out after the PreAnimation handlers: M.afterPreAnimation() = what it gets to see)
		if M.afterPreAnimation then M.afterPreAnimation() end
	end
	-- (measured in the Roblox client: a frame without a physics step has no PreSimulation / Stepped)
	if sdt > 0 then
		-- (Roblox works the humanoid out - state machine, its timers, the controllers' forces - between PreRender and
		-- PreSimulation, measured live: Humanoid.EvaluateStateMachine as it is then counts for this step)
		local reads = M.propReads
		local chE = player.Character
		local humE = chE and chE:FindFirstChildOfClass("Humanoid")
		M.esmEval = not (humE and humE.EvaluateStateMachine == false)
		M.propReads = reads -- (the mock's own look, not a read of the script under test)
		RS.PreSimulation:Fire(sdt)
		RS.Stepped:Fire(M.simNow, sdt)
		M.physics(sdt)
		RS.PostSimulation:Fire(sdt)
	end
	RS.Heartbeat:Fire(dt)
	M.resumeDue()
end
function M.steps(n, dt)
	for _ = 1, n do M.step(dt) end
end

-- input helpers
local inputMt = { __type = "Instance" }
function M.input(kind, kc, state, pos)
	return setmetatable({ UserInputType = kind, KeyCode = kc or Enum.KeyCode.Unknown, UserInputState = state or Enum.UserInputState.Begin,
		Position = pos or Vector3.new(M.mouse.X, M.mouse.Y - M.inset, 0), Delta = Vector3.zero, IsA = function(_, n) return n == "InputObject" end }, inputMt)
end
-- M.reuseKeyInputs: one InputObject per key for every press, as the Roblox client does (checked live: every
-- press of K is the same object); off by default (older suites keep a press's object)
M.reuseKeyInputs = false
M.keyInputs = {}
local function keyInput(kc, state)
	if not M.reuseKeyInputs then return M.input(Enum.UserInputType.Keyboard, kc, state) end
	local inp = M.keyInputs[kc]
	if not inp then inp = M.input(Enum.UserInputType.Keyboard, kc, state); M.keyInputs[kc] = inp end
	rawset(inp, "UserInputState", state)
	return inp
end
function M.pressKey(kc, proc)
	M.keysDown[kc] = true
	services.UserInputService.InputBegan:Fire(keyInput(kc, Enum.UserInputState.Begin), proc or false)
end
function M.releaseKey(kc, proc)
	M.keysDown[kc] = nil
	services.UserInputService.InputEnded:Fire(keyInput(kc, Enum.UserInputState.End), proc or false)
end

-- mouse: x, y are screen pixels (UIS:GetMouseLocation space). The InputObjects carry
-- InputObject.Position space (the top bar inset taken off), like the Roblox client.
function M.moveMouse(x, y)
	M.mouse = Vector2.new(x, y)
	services.UserInputService.InputChanged:Fire(M.input(Enum.UserInputType.MouseMovement, nil, Enum.UserInputState.Change), false)
end
local BUTTON = { "MouseButton1", "MouseButton2", "MouseButton3" }
-- proc = gameProcessedEvent (true when the click lands on a GUI button, like the profiler's)
function M.mouseDown(b, proc)
	local t = Enum.UserInputType[BUTTON[b or 1]]
	M.buttonsDown[t] = true
	if proc == nil then proc = true end
	services.UserInputService.InputBegan:Fire(M.input(t, nil, Enum.UserInputState.Begin), proc)
end
function M.mouseUp(b, proc)
	local t = Enum.UserInputType[BUTTON[b or 1]]
	M.buttonsDown[t] = nil
	if proc == nil then proc = true end
	services.UserInputService.InputEnded:Fire(M.input(t, nil, Enum.UserInputState.End), proc)
end
function M.click(b, proc)
	M.mouseDown(b, proc)
	M.mouseUp(b, proc)
end
function M.wheel(z)
	services.UserInputService.InputChanged:Fire(M.input(Enum.UserInputType.MouseWheel, nil, Enum.UserInputState.Change,
		Vector3.new(M.mouse.X, M.mouse.Y - M.inset, z)), false)
end
-- one finger: state "begin" / "move" / "end" at screen pixels x, y (the same InputObject all along)
local touchObj = nil
function M.touch(state, x, y)
	local pos = Vector3.new(x, y - M.inset, 0)
	local U = services.UserInputService
	if state == "begin" then
		touchObj = M.input(Enum.UserInputType.Touch, nil, Enum.UserInputState.Begin, pos)
		U.InputBegan:Fire(touchObj, true)
	elseif touchObj then
		touchObj.Position = pos
		if state == "move" then
			touchObj.UserInputState = Enum.UserInputState.Change
			U.InputChanged:Fire(touchObj, true)
		else
			touchObj.UserInputState = Enum.UserInputState.End
			U.InputEnded:Fire(touchObj, true)
			touchObj = nil
		end
	end
end

-- ------------------------------------------------------------------------------------------------ V2.38.14 kit tests
-- constraints / body movers with the properties the speed hack's world scales (Roblox's defaults)
cls("Constraint", "Instance", { Attachment0 = nil, Attachment1 = nil, Enabled = true, Visible = false, Color = BrickColor.new("Medium stone grey") })
cls("HingeConstraint", "Constraint", { ActuatorType = Enum.ActuatorType.None, AngularVelocity = 0, MotorMaxTorque = 0,
	MotorMaxAcceleration = math.huge, AngularSpeed = 0, ServoMaxTorque = 0, AngularResponsiveness = 45, TargetAngle = 0 })
cls("PrismaticConstraint", "Constraint", { ActuatorType = Enum.ActuatorType.None, Velocity = 0, MotorMaxForce = 0,
	MotorMaxAcceleration = math.huge, Speed = 0, ServoMaxForce = 0, LinearResponsiveness = 45, TargetPosition = 0 })
cls("AlignPosition", "Constraint", { MaxVelocity = math.huge, Responsiveness = 10, MaxForce = 10000, MaxAxesForce = Vector3.new(10000, 10000, 10000),
	RigidityEnabled = false, Position = Vector3.zero, Mode = nil })
cls("AlignOrientation", "Constraint", { MaxAngularVelocity = math.huge, Responsiveness = 10, MaxTorque = 10000, RigidityEnabled = false, CFrame = CFrame.new() })
cls("LinearVelocity", "Constraint", { VectorVelocity = Vector3.zero, LineVelocity = 0, PlaneVelocity = Vector2.zero, MaxForce = 1000,
	MaxAxesForce = Vector3.new(1000, 1000, 1000), MaxPlanarAxesForce = Vector2.new(1000, 1000), ForceLimitsEnabled = true,
	ForceLimitMode = nil, VelocityConstraintMode = nil })
cls("VectorForce", "Constraint", { Force = Vector3.zero, ApplyAtCenterOfMass = false, RelativeTo = nil })
cls("RopeConstraint", "Constraint", { Length = 5, WinchEnabled = false, WinchSpeed = 2, WinchForce = 10000, WinchResponsiveness = 45 })
cls("SpringConstraint", "Constraint", { Stiffness = 0, Damping = 0, MaxForce = math.huge, FreeLength = 1 })
cls("BodyMover", "Instance")
cls("BodyVelocity", "BodyMover", { Velocity = Vector3.zero, MaxForce = Vector3.new(4000, 4000, 4000), P = 1250 })

-- tags (CollectionService)
do
	local function tagsOf(i) local d = i._d; d.tags = d.tags or {}; return d.tags end
	M.Inst.HasTag = function(self, t) return tagsOf(self)[t] == true end
	M.Inst.AddTag = function(self, t) tagsOf(self)[t] = true end
	M.Inst.RemoveTag = function(self, t) tagsOf(self)[t] = nil end
	M.Inst.GetTags = function(self) local o = {} for t in pairs(tagsOf(self)) do o[#o + 1] = t end return o end
	C.CollectionService.Methods.GetTagged = function(_, t)
		local o = {}
		for _, d in ipairs(game:GetDescendants()) do if d:HasTag(t) then o[#o + 1] = d end end
		return o
	end
	local added = {}
	C.CollectionService.Methods.GetInstanceAddedSignal = function(_, t)
		added[t] = added[t] or M.newSignal("TagAdded:" .. t)
		return added[t]
	end
end

-- distance from the character's head (Roblox docs), 0 without a character
C.Player.Methods.DistanceFromCharacter = function(self, p)
	local ch = self.Character
	local h = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart"))
	if not h then return 0 end
	return (h.Position - p).Magnitude
end

-- spatial queries on axis-aligned boxes (rotations ignored): the parts' boxes against a box / a swept box
do
	local function excluded(part, params)
		if not params then return false end
		local listed = false
		for _, x in ipairs(params.FilterDescendantsInstances or {}) do
			if part == x or part:IsDescendantOf(x) then listed = true break end
		end
		-- (Include: only the listed parts; Exclude: everything but them)
		if params.FilterType == Enum.RaycastFilterType.Include then return not listed end
		return listed
	end
	-- (a part's half size as an axis-aligned box: a cylinder as turned, so a standing one is a pillar, 3.23)
	local function halfOf(p)
		local half = p.Size / 2
		if p.Shape ~= Enum.PartType.Cylinder then return half end
		local cr, cu, cl = p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector
		return Vector3.new(math.abs(cr.X) * half.X + math.abs(cu.X) * half.Y + math.abs(cl.X) * half.Z,
			math.abs(cr.Y) * half.X + math.abs(cu.Y) * half.Y + math.abs(cl.Y) * half.Z,
			math.abs(cr.Z) * half.X + math.abs(cu.Z) * half.Y + math.abs(cl.Z) * half.Z)
	end
	-- (every part with its box, and the ones each set of params lets through, kept until the world changes (M.worldV):
	-- one prediction casts hundreds of times into the same world)
	local kept = { v = -1 }
	local NONE = {}
	local function candidates(params)
		if kept.v ~= M.worldV then
			local list = {}
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("BasePart") and d.CanQuery ~= false and d.ClassName ~= "Terrain" then
					local c, half = d.Position, halfOf(d)
					list[#list + 1] = { p = d, c = c, half = half, solid = d.CanCollide, x = c.X, y = c.Y, z = c.Z, hx = half.X, hy = half.Y, hz = half.Z }
				end
			end
			kept = { v = M.worldV, list = list, by = setmetatable({}, { __mode = "k" }) }
		end
		local filter = params and params.FilterDescendantsInstances or NONE
		local kind, solid = params and params.FilterType, params and params.RespectCanCollide
		local own = kept.by[params or NONE]
		if own and own.kind == kind and own.solid == solid and #own.filter == #filter then
			local same = true
			for i, x in ipairs(filter) do if own.filter[i] ~= x then same = false break end end
			if same then return own.list end
		end
		local out = {}
		for _, e in ipairs(kept.list) do
			if not (solid and not e.solid) and not excluded(e.p, params) then out[#out + 1] = e end
		end
		kept.by[params or NONE] = { kind = kind, solid = solid, filter = table.clone(filter), list = out }
		return out
	end
	local function overlap(c1, h1, c2, h2)
		return math.abs(c1.X - c2.X) <= h1.X + h2.X and math.abs(c1.Y - c2.Y) <= h1.Y + h2.Y and math.abs(c1.Z - c2.Z) <= h1.Z + h2.Z
	end
	-- (M.turnedBounds: the query box turned by its CFrame, as Roblox does, against the parts' axis-aligned boxes;
	-- separating axes = the world axes and the query box's own, enough for boxes turned about Y. Off by default: the
	-- older suites were written against the unturned box. Live 3.25: a box turned at a landing clipped a wall corner)
	local function turnedOverlap(cf, h, c2, h2)
		local axes = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis, cf.RightVector, cf.UpVector, cf.LookVector }
		local r, u, l = cf.RightVector * h.X, cf.UpVector * h.Y, cf.LookVector * h.Z
		local d = c2 - cf.Position
		if d.Magnitude > h.Magnitude + h2.Magnitude then return false end
		for _, ax in ipairs(axes) do
			local ra = math.abs(r:Dot(ax)) + math.abs(u:Dot(ax)) + math.abs(l:Dot(ax))
			local rb = math.abs(ax.X) * h2.X + math.abs(ax.Y) * h2.Y + math.abs(ax.Z) * h2.Z
			if math.abs(d:Dot(ax)) > ra + rb then return false end
		end
		return true
	end
	-- (M.exactParts, 3.5: the parts as they are turned too, any way, for copies of real tower sections: separating axes
	-- of two boxes, their faces and their edges' cross products. Off by default: the older suites take parts unturned)
	local function axesOf(cf, h)
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		return { { r.X, r.Y, r.Z, h.X }, { u.X, u.Y, u.Z, h.Y }, { l.X, l.Y, l.Z, h.Z } }
	end
	local UNTURNED = CFrame.new()
	local function exactOf(e)
		if not e.ax then
			e.ax = (e.p.Shape == Enum.PartType.Cylinder) and axesOf(UNTURNED, e.half) or axesOf(e.p.CFrame, e.half)
			e.rad = e.half.Magnitude
		end
		return e.ax
	end
	local abs, sqrt = math.abs, math.sqrt
	-- (a whole tower: the entries of a candidates list that may touch the box lo .. hi, in the list's order, from a grid of
	-- 16-stud cells; big parts are always looked at)
	local grids = setmetatable({}, { __mode = "k" })
	local CELL = 16
	local function around(list, x0, y0, z0, x1, y1, z1)
		if #list < 60 or M.noGrid then return list end
		local g = grids[list]
		local floor = math.floor
		if not g then
			g = { cells = {}, big = {}, seen = {}, n = 0 }
			grids[list] = g
			for i, e in ipairs(list) do
				local a = exactOf(e)
				local ex, ey, ez = 0.01, 0.01, 0.01
				for k = 1, 3 do local b = a[k] ex, ey, ez = ex + abs(b[1]) * b[4], ey + abs(b[2]) * b[4], ez + abs(b[3]) * b[4] end
				local ax, ay, az = floor((e.x - ex) / CELL), floor((e.y - ey) / CELL), floor((e.z - ez) / CELL)
				local bx, by, bz = floor((e.x + ex) / CELL), floor((e.y + ey) / CELL), floor((e.z + ez) / CELL)
				if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) > 60 then
					g.big[#g.big + 1] = i
				else
					for x = ax, bx do for y = ay, by do for z = az, bz do
						local key = x * 1048576 + y * 1024 + z
						local c = g.cells[key]
						if not c then c = {}; g.cells[key] = c end
						c[#c + 1] = i
					end end end
				end
			end
		end
		local ax, ay, az = floor(x0 / CELL), floor(y0 / CELL), floor(z0 / CELL)
		local bx, by, bz = floor(x1 / CELL), floor(y1 / CELL), floor(z1 / CELL)
		if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) > #list then return list end
		g.n = g.n + 1
		local n, seen, idx = g.n, g.seen, table.clone(g.big)
		for x = ax, bx do for y = ay, by do for z = az, bz do
			for _, i in ipairs(g.cells[x * 1048576 + y * 1024 + z] or {}) do
				if seen[i] ~= n then seen[i] = n; idx[#idx + 1] = i end
			end
		end end end
		table.sort(idx)
		for k, i in ipairs(idx) do idx[k] = list[i] end
		return idx
	end
	-- the box A (axesOf; nil: a point) swept from (ox, oy, oz) by (dx, dy, dz) against the part e: the share of the way at
	-- which they touch and the axis, "in" when they overlap at the start; nil when they don't meet
	local function meet(A, ox, oy, oz, dx, dy, dz, e)
		local B = exactOf(e)
		local sx, sy, sz = e.x - ox, e.y - oy, e.z - oz
		local t0, t1, nx, ny, nz, apart = 0, 1, nil, nil, nil, false
		local function axis(x, y, z)
			local R = 0
			for i = 1, 3 do local b = B[i] R = R + b[4] * abs(b[1] * x + b[2] * y + b[3] * z) end
			if A then for i = 1, 3 do local a = A[i] R = R + a[4] * abs(a[1] * x + a[2] * y + a[3] * z) end end
			local s, v = sx * x + sy * y + sz * z, dx * x + dy * y + dz * z
			if abs(s) > R then apart = true end
			if abs(v) < 1e-12 then return abs(s) <= R end
			local a, b = (s - R) / v, (s + R) / v
			if a > b then a, b = b, a end
			if a > t0 + 1e-9 then t0 = a local k = v > 0 and -1 or 1 nx, ny, nz = x * k, y * k, z * k end
			if b < t1 then t1 = b end
			return t0 <= t1
		end
		for i = 1, 3 do local b = B[i] if not axis(b[1], b[2], b[3]) then return nil end end
		if A then
			for i = 1, 3 do local a = A[i] if not axis(a[1], a[2], a[3]) then return nil end end
			for i = 1, 3 do
				for k = 1, 3 do
					local a, b = A[i], B[k]
					local x, y, z = a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]
					local m = sqrt(x * x + y * y + z * z)
					if m > 1e-6 and not axis(x / m, y / m, z / m) then return nil end
				end
			end
		end
		if not apart then return "in" end
		if not nx then return nil end
		return t0, nx, ny, nz
	end
	local function sweepExact(A, rad, o, dir, params)
		local best, bestT, bx, by, bz = nil, math.huge, 0, 0, 0
		local len = dir.Magnitude
		local mx, my, mz = o.X + dir.X / 2, o.Y + dir.Y / 2, o.Z + dir.Z / 2
		local rx, ry, rz = abs(dir.X) / 2 + rad, abs(dir.Y) / 2 + rad, abs(dir.Z) / 2 + rad
		for _, e in ipairs(around(candidates(params), mx - rx, my - ry, mz - rz, mx + rx, my + ry, mz + rz)) do
			exactOf(e)
			local x, y, z, reach = e.x - mx, e.y - my, e.z - mz, rad + e.rad + len / 2
			if x * x + y * y + z * z <= reach * reach then
				local t, nx, ny, nz = meet(A, o.X, o.Y, o.Z, dir.X, dir.Y, dir.Z, e)
				if t and t ~= "in" and t < bestT then best, bestT, bx, by, bz = e.p, t, nx, ny, nz end
			end
		end
		if not best then return nil end
		return { Instance = best, Position = o + dir * bestT, Distance = len * bestT, Normal = Vector3.new(bx, by, bz), Material = best.Material }
	end
	M.boxQueries = 0
	C.Workspace.Methods.GetPartBoundsInBox = function(_, cf, size, params)
		M.boxQueries = M.boxQueries + 1
		if M.exactParts then
			local m = M.boundsMargin or 0
			local h = size / 2 + Vector3.new(m, m, m)
			local A, o, rad, out = axesOf(cf, h), cf.Position, h.Magnitude, {}
			for _, e in ipairs(around(candidates(params), o.X - rad, o.Y - rad, o.Z - rad, o.X + rad, o.Y + rad, o.Z + rad)) do
				exactOf(e)
				local x, y, z = e.x - o.X, e.y - o.Y, e.z - o.Z
				if x * x + y * y + z * z <= (rad + e.rad) ^ 2 and meet(A, o.X, o.Y, o.Z, 0, 0, 0, e) == "in" then out[#out + 1] = e.p end
			end
			-- (M.boundsReversed: the engine lists them in any order)
			if M.boundsReversed then
				local n = #out
				for i = 1, math.floor(n / 2) do out[i], out[n + 1 - i] = out[n + 1 - i], out[i] end
			end
			return out
		end
		-- (M.boundsMargin: live a box whose bottom is 0.001 over a part's top still lists the part)
		local m = M.boundsMargin or 0
		local out, h = {}, size / 2 + Vector3.new(m, m, m)
		for _, e in ipairs(candidates(params)) do
			local hit
			if M.turnedBounds then hit = turnedOverlap(cf, h, e.c, e.half) else hit = overlap(cf.Position, h, e.c, e.half) end
			if hit then out[#out + 1] = e.p end
		end
		return out
	end
	-- (a sphere as its bounding box, V3.1 Show Trajectory)
	C.Workspace.Methods.GetPartBoundsInRadius = function(_, c, r, params)
		local out, h = {}, Vector3.new(r, r, r)
		for _, e in ipairs(candidates(params)) do
			if overlap(c, h, e.c, e.p.Size / 2) then out[#out + 1] = e.p end
		end
		return out
	end
	-- the parts a part overlaps: the query part as a box turned about Y (its yaw), each other part as an axis-aligned
	-- box, a cylinder standing up (Shape Cylinder: radius = min(Size.Y, Size.Z) / 2, height Size.X, its rotation
	-- taken to be the upright one) or a ball (radius = the smallest size / 2). Heights overlap by intervals
	M.partQueries = 0
	C.Workspace.Methods.GetPartsInPart = function(_, q, params)
		M.partQueries = M.partQueries + 1
		local cf, hs = q.CFrame, q.Size / 2
		local o = cf.Position
		local r, l = cf.RightVector, cf.LookVector
		local rx, rz = Vector3.new(r.X, 0, r.Z).Unit, Vector3.new(l.X, 0, l.Z).Unit
		local function closest(px, pz)
			-- the nearest point of the query's footprint (a turned rectangle) to (px, pz)
			local dx, dz = px - o.X, pz - o.Z
			local a = math.clamp(dx * rx.X + dz * rx.Z, -hs.X, hs.X)
			local b = math.clamp(dx * rz.X + dz * rz.Z, -hs.Z, hs.Z)
			return o.X + rx.X * a + rz.X * b, o.Z + rx.Z * a + rz.Z * b
		end
		local out = {}
		for _, e in ipairs(candidates(params)) do
			local p = e.p
			if p ~= q then
				local c, ph = e.c, p.Size / 2
				local hit
				if p.Shape == Enum.PartType.Cylinder or p.Shape == Enum.PartType.Ball then
					local rad = (p.Shape == Enum.PartType.Ball) and math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2 or math.min(p.Size.Y, p.Size.Z) / 2
					local hh = (p.Shape == Enum.PartType.Ball) and rad or ph.X
					local nx, nz = closest(c.X, c.Z)
					hit = (nx - c.X) ^ 2 + (nz - c.Z) ^ 2 < rad * rad and math.abs(o.Y - c.Y) < hs.Y + hh
				else
					-- 2D separating axes: the box's X / Z and the query's two turned axes
					local function sep(ax, az)
						local qc = o.X * ax + o.Z * az
						local qr = hs.X * math.abs(rx.X * ax + rx.Z * az) + hs.Z * math.abs(rz.X * ax + rz.Z * az)
						local pc = c.X * ax + c.Z * az
						local pr = ph.X * math.abs(ax) + ph.Z * math.abs(az)
						return math.abs(qc - pc) >= qr + pr
					end
					hit = not (sep(1, 0) or sep(0, 1) or sep(rx.X, rx.Z) or sep(rz.X, rz.Z)) and math.abs(o.Y - c.Y) < hs.Y + ph.Y
				end
				if hit then out[#out + 1] = p end
			end
		end
		return out
	end
	M.casts = 0
	-- a box from cf along dir: the first part it touches (slab test of the ray against each part's box grown by
	-- the cast box); parts the box already overlaps at the start are not hit (like Roblox's shapecasts)
	-- a box (or a point: size zero) from o along dir: the first part it reaches (slab test against each part's box
	-- grown by the cast box); parts the box already overlaps at the start are not hit (like Roblox's casts). The
	-- normal is the face entered (V3.1, Show Trajectory)
	local function sweep(o, h, dir, params)
		local best, bestT, bAx, bSign = nil, math.huge, nil, 0
		local abs, min = math.abs, math.min
		local O, D, H = { o.X, o.Y, o.Z }, { dir.X, dir.Y, dir.Z }, { h.X, h.Y, h.Z }
		for _, e in ipairs(candidates(params)) do
			local C, E = { e.x, e.y, e.z }, { e.hx, e.hy, e.hz }
			if not (abs(O[1] - C[1]) <= H[1] + E[1] and abs(O[2] - C[2]) <= H[2] + E[2] and abs(O[3] - C[3]) <= H[3] + E[3]) then
				local tmin, tmax, nAx, nSign = 0, 1, nil, 0
				local ok = true
				for ax = 1, 3 do
					local ph = E[ax] + H[ax]
					local d0, lo, hi = D[ax], C[ax] - ph, C[ax] + ph
					if abs(d0) < 1e-12 then
						if O[ax] < lo or O[ax] > hi then ok = false break end
					else
						local t1, t2 = (lo - O[ax]) / d0, (hi - O[ax]) / d0
						if t1 > t2 then t1, t2 = t2, t1 end
						if t1 > tmin then tmin, nAx, nSign = t1, ax, (d0 > 0) and -1 or 1 end
						tmax = min(tmax, t2)
						if tmin > tmax then ok = false break end
					end
				end
				if ok and tmin < bestT then best, bestT, bAx, bSign = e.p, tmin, nAx, nSign end
			end
		end
		local bestN = best and Vector3.new(bAx == 1 and bSign or 0, bAx == 2 and bSign or 0, bAx == 3 and bSign or 0)
		if not best then return nil end
		if bestN.Magnitude < 0.5 then bestN = Vector3.yAxis end
		return { Instance = best, Position = o + dir * bestT, Distance = dir.Magnitude * bestT, Normal = bestN, Material = best.Material }
	end
	-- (M.turnedBounds: a box turned about Y as it is, not the box around it: its two flat sides are two more axes to
	-- part it from a part's box along)
	local function sweepTurned(o, hs, r, l, dir, params)
		local best, bestT, bestN = nil, math.huge, nil
		local abs, min = math.abs, math.min
		local axes = {
			{ 1, 0, 0, hs.X * abs(r.X) + hs.Z * abs(l.X) }, { 0, 1, 0, hs.Y }, { 0, 0, 1, hs.X * abs(r.Z) + hs.Z * abs(l.Z) },
			{ r.X, 0, r.Z, hs.X }, { l.X, 0, l.Z, hs.Z },
		}
		for _, a in ipairs(axes) do a[5] = dir.X * a[1] + dir.Y * a[2] + dir.Z * a[3] end
		for _, e in ipairs(candidates(params)) do
			local ox, oy, oz = o.X - e.x, o.Y - e.y, o.Z - e.z
			local tmin, tmax, at, ok, apart = 0, 1, nil, true, false
			for _, a in ipairs(axes) do
				local s = ox * a[1] + oy * a[2] + oz * a[3]
				local R = a[4] + e.hx * abs(a[1]) + e.hy * abs(a[2]) + e.hz * abs(a[3])
				if abs(s) > R then apart = true end
				local d = a[5]
				if abs(d) < 1e-12 then
					if abs(s) > R then ok = false break end
				else
					local t1, t2 = (-R - s) / d, (R - s) / d
					if t1 > t2 then t1, t2 = t2, t1 end
					if t1 > tmin then tmin, at = t1, a end
					tmax = min(tmax, t2)
					if tmin > tmax then ok = false break end
				end
			end
			if ok and apart and at and tmin < bestT then best, bestT, bestN = e.p, tmin, at end
		end
		if not best then return nil end
		local n = Vector3.new(bestN[1], bestN[2], bestN[3]) * (bestN[5] > 0 and -1 or 1)
		return { Instance = best, Position = o + dir * bestT, Distance = dir.Magnitude * bestT, Normal = n, Material = best.Material }
	end
	C.Workspace.Methods.Blockcast = function(_, cf, size, dir, params)
		M.casts = M.casts + 1
		if M.exactParts then return sweepExact(axesOf(cf, size / 2), size.Magnitude / 2, cf.Position, dir, params) end
		if M.turnedBounds and math.abs(cf.UpVector.Y) > 1 - 1e-6 and math.abs(cf.LookVector.X * cf.LookVector.Z) > 1e-6 then
			return sweepTurned(cf.Position, size / 2, cf.RightVector, cf.LookVector, dir, params)
		end
		-- (a turned box as the axis-aligned box around it: exact for turns of 90 degrees)
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local hs = size / 2
		local h = Vector3.new(math.abs(r.X) * hs.X + math.abs(u.X) * hs.Y + math.abs(l.X) * hs.Z,
			math.abs(r.Y) * hs.X + math.abs(u.Y) * hs.Y + math.abs(l.Y) * hs.Z,
			math.abs(r.Z) * hs.X + math.abs(u.Z) * hs.Y + math.abs(l.Z) * hs.Z)
		return sweep(cf.Position, h, dir, params)
	end
	M.rays = 0
	C.Workspace.Methods.Raycast = function(_, origin, dir, params)
		M.rays = M.rays + 1
		if M.exactParts then return sweepExact(nil, 0, origin, dir, params) end
		return sweep(origin, Vector3.zero, dir, params)
	end
end

-- ModuleScripts the "game" ran (tests set M.modules[ms] = what it returned), require / getloadedmodules
M.modules = {}
local realRequire = require
require = function(m)
	if typeof(m) == "Instance" then
		local v = M.modules[m]
		if v == nil then error("mock: module " .. m:GetFullName() .. " was never run", 2) end
		return v
	end
	return realRequire(m)
end
getloadedmodules = function()
	local o = {}
	for m in pairs(M.modules) do o[#o + 1] = m end
	return o
end
iscclosure = function(f) return debug.info(f, "s") == "[C]" end
-- read-only tables (the kit's Utility tables are frozen): rawset still works in the mock, the flag is checked
M.readonly = setmetatable({}, { __mode = "k" })
isreadonly = function(t) return M.readonly[t] == true end
setreadonly = function(t, v) M.readonly[t] = v and true or nil end
