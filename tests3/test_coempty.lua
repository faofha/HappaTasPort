-- ================================================================================================
-- TASpectrum, V3.12: the client object recorder in a world without client objects writes nothing (V2 wrote no
-- record there; TASpectrum wrote an empty full snapshot on the first frame when its scan had already finished, so
-- the trace against V2 depended on the scan's timing). The full snapshot it owes is kept for the first frame
-- that has a part: a part added later starts a new chain there, and plays back (headless mock)
-- ================================================================================================
M.clockStep = 0
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Format = __T3("world/co/format")
local tl = E.tl

E.settings:set("syncClientObjects", 1)
local g = 0
while not E.co:isReady() and g < 600 do M.step(1 / 60); g = g + 1 end
check(E.co:isReady(), "client objects ready")
eq(E.co.reg.nRegistered, 0, "(no client object in this world)")

local function key(kc) M.pressKey(kc); M.releaseKey(kc) end
local function click()
	local UIS = M.services.UserInputService
	UIS.InputBegan:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.Begin), false)
	UIS.InputEnded:Fire(M.input(Enum.UserInputType.MouseButton1, Enum.KeyCode.Unknown, Enum.UserInputState.End), false)
end
local function records(i)
	local str = tl:getList("v2CO", i)
	if type(str) ~= "string" then return nil end
	return Format.parse(str)
end

section("no client objects: no client object data")
key(Enum.KeyCode.Two)
M.steps(3)
click()
M.steps(30)
check(tl:count() >= 25, "recorded (" .. tl:count() .. " frames)")
local with = 0
for i = 1, tl:count() do if records(i) then with = with + 1 end end
eq(with, 0, "no frame has a client object record")

section("a part added while recording: a full snapshot with a new chain on its first frame")
local folder = Instance.new("Folder")
folder.Name = "ClientObjects"
folder.Parent = workspace
local p = Instance.new("Part")
p.Name = "Late"
p.Size = Vector3.new(4, 1, 4)
p.CFrame = CFrame.new(0, 3, -8)
p.Anchored = true
p.Parent = folder
local n0 = tl:count()
M.steps(5)
for k = 1, 20 do
	p.CFrame = CFrame.new(k * 0.5, 3, -8)
	M.step(1 / 60)
end
local first
for i = n0 + 1, tl:count() do
	local r = records(i)
	if r and not first then first = { i = i, r = r } end
end
check(first ~= nil, "the frames after it have records")
check(first and first.r.byte % 8 == 5, "the first one is a full snapshot")
check(first and first.r.byte >= 64, "with + 64: a new chain")
local id = E.co.reg.reg.keyToId["ClientObjects/Late"]
local seen = false
if first then for _, it in ipairs(first.r.items) do if it.id == id then seen = true end end end
check(seen, "with the part in it")

section("Test plays it back")
click()
M.steps(3)
local last = p.CFrame.X
p.CFrame = CFrame.new(-30, 3, -8)
key(Enum.KeyCode.Three)
M.steps(tl:count() + 30)
near(p.CFrame.X, last, 0.05, "the part ends where it was recorded (" .. p.CFrame.X .. ")")
key(Enum.KeyCode.One)
M.steps(3)
folder:Destroy()
finish()
