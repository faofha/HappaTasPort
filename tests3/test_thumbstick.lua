-- ================================================================================================
-- TASpectrum, phase 5c: the touch thumbstick recorded and replayed (V2.38.17's ReadMobile / ReplayMobile):
-- the static stick, the dynamic thumbstick's images, the jump button; only on touch devices; kept by save /
-- load; V2 runs' Mobile data in the same column (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local tl = E.tl
local Run = __T3("persist/run")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local uis = M.services.UserInputService

-- Roblox's touch controls as V2 found them: PlayerGui.TouchGui.TouchControlFrame
local pg = M.player:FindFirstChildOfClass("PlayerGui")
local tg = Instance.new("ScreenGui"); tg.Name = "TouchGui"; tg.Parent = pg
local tcf = Instance.new("Frame"); tcf.Name = "TouchControlFrame"; tcf.Size = UDim2.new(0, 800, 0, 400); tcf.Parent = tg
local jb = Instance.new("ImageButton"); jb.Name = "JumpButton"; jb.ImageRectOffset = Vector2.new(1, 146); jb.Parent = tcf
local tf = Instance.new("Frame"); tf.Name = "ThumbstickFrame"; tf.Visible = true; tf.Parent = tcf
local stick = Instance.new("ImageLabel"); stick.Name = "StickImage"; stick.Parent = tf
local dtf = Instance.new("Frame"); dtf.Name = "DynamicThumbstickFrame"; dtf.Visible = true; dtf.Parent = tcf
local sImg = Instance.new("ImageLabel"); sImg.Name = "ThumbstickStart"; sImg.Visible = true; sImg.Parent = dtf
local eImg = Instance.new("ImageLabel"); eImg.Name = "ThumbstickEnd"; eImg.Visible = true; eImg.Parent = dtf
local mids = {}
for i = 1, 3 do
	local m = Instance.new("ImageLabel"); m.Name = "ThumbstickMiddle"; m.Visible = true; m.Size = UDim2.new(0, 10, 0, 10); m.Parent = dtf
	mids[i] = m
end
local function move(k)
	stick.Position = UDim2.new(0, k, 0, 2 * k)
	sImg.Position = UDim2.new(0, 100, 0, 200)
	eImg.Position = UDim2.new(0, 100 + k, 0, 200 - k)
	sImg.ImageTransparency, eImg.ImageTransparency = 0.25, 0.5
	for i, m in ipairs(mids) do m.Position = UDim2.new(0, 100 + k * i / 4, 0, 200 - k * i / 4) end
	jb.ImageRectOffset = Vector2.new((k % 2 == 0) and 146 or 1, 146)
end
local function record(n)
	E.modes:request("create")
	M.steps(3)
	E.modes:request("unpause")
	for k = 1, n do
		move(k)
		M.step(1 / 60)
	end
	E.modes:request("pause")
	M.steps(2)
end

section("the column: V2's Mobile key, no carry column")
check(tl.cols.Mobile ~= nil, "a Mobile column")
eq(tl.cols.v2Mobile, nil, "no v2Mobile carry column any more")

section("not a touch device: nothing recorded")
uis.TouchEnabled = false
record(10)
local any = false
for i = 1, tl:count() do if tl:getList("Mobile", i) ~= nil then any = true end end
eq(any, false, "no thumbstick data")

section("a touch device: every frame")
E.modes:request("idle")
M.steps(2)
E.modes:setRun({})
M.steps(2)
uis.TouchEnabled = true
record(30)
local none = true
for i = 1, tl:count() do if tl:getList("Mobile", i) ~= nil then none = false end end
check(none, "a touch screen found after the start isn't recorded (V2 decided once)")
E.modes:request("idle")
M.steps(2)
check(boot(30), "runs again on a touch screen")
T = getgenv().__TASpectrum_T
E = T.engine
tl = E.tl
guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
record(30)
local n = tl:count()
local bad = 0
for i = 2, n do
	local mob = tl:getList("Mobile", i)
	if type(mob) ~= "table" or mob.Dynamic == nil or #mob.Dynamic.Middles ~= 3 then bad = bad + 1 end
end
eq(bad, 0, "every frame has the stick and 3 middles")
local mob = tl:getList("Mobile", n)
eq(mob.JoystickX, stick.Position.X.Offset, "the stick's x")
eq(mob.JoystickY, stick.Position.Y.Offset, "the stick's y")
eq(mob.Dynamic.Start[3], 0.25, "the start image's transparency")
eq(mob.Dynamic.End[1], eImg.Position.X.Offset, "the end image's x")
check(type(mob.Screen) == "table" and mob.Screen[1] == 800 and mob.Screen[2] == 400, "the touch controls' size with it (800 x 400)")

section("save / load keep it")
local data
local co = coroutine.create(function() data = Run.build(tl, "thumb") end)
coroutine.resume(co)
while coroutine.status(co) ~= "dead" do M.step(1 / 60) end
local fresh = __T3("engine/timeline").newLike(tl)
co = coroutine.create(function() Run.load(fresh, data) end)
coroutine.resume(co)
while coroutine.status(co) ~= "dead" do M.step(1 / 60) end
local same = true
for i = 1, n do
	local a, b = tl:getList("Mobile", i), fresh:getList("Mobile", i)
	if (a == nil) ~= (b == nil) or (a and (a.JoystickX ~= b.JoystickX or a.Jumping ~= b.Jumping)) then same = false end
	if a and a.Screen and not (type(b.Screen) == "table" and b.Screen[1] == a.Screen[1] and b.Screen[2] == a.Screen[2]) then same = false end
end
check(same, "the loaded run has the same thumbstick")

section("Test puts it back")
move(999)
E.modes:request("test")
local seen = 0
for _ = 1, 20 do
	M.step(1 / 60)
	local f = E.frame
	local want = tl:getList("Mobile", f)
	if want and stick.Position.X.Offset == want.JoystickX and eImg.Position.X.Offset == want.Dynamic.End[1] then seen = seen + 1 end
end
check(seen >= 15, "the stick and the dynamic images follow the recording (" .. seen .. " of 20 frames)")
E.modes:request("idle")
M.steps(2)

section("after Test the touch controls are as they were")
-- (Test writes Roblox's own TouchGui: the stick, the dynamic thumbstick's images, the jump button; back to Idle or
-- Create they get back what they had before Test)
move(7)
for _, m in ipairs(mids) do m.Size = UDim2.new(0, 10, 0, 10) end
sImg.Visible, mids[3].Visible = false, false
local before = { stick = stick.Position, s = sImg.Position, e = eImg.Position, st = sImg.ImageTransparency, sv = sImg.Visible,
	m3v = mids[3].Visible, m1 = mids[1].Position, m1s = mids[1].Size, jb = jb.ImageRectOffset }
E.modes:request("test")
M.steps(10, 1 / 60)
check(stick.Position ~= before.stick or eImg.Position ~= before.e, "(Test moved them)")
E.modes:request("idle")
M.steps(2)
eq(stick.Position, before.stick, "the stick back")
eq(sImg.Position, before.s, "the start image back")
eq(eImg.Position, before.e, "the end image back")
eq(sImg.ImageTransparency, before.st, "its transparency back")
eq(sImg.Visible, before.sv, "hidden again")
eq(mids[3].Visible, before.m3v, "a middle hidden again")
eq(mids[1].Position, before.m1, "a middle's place back")
eq(mids[1].Size, before.m1s, "a middle's size back")
eq(jb.ImageRectOffset, before.jb, "the jump button back")
E.modes:request("test")
M.steps(5, 1 / 60)
E.modes:request("create")
M.steps(2)
eq(stick.Position, before.stick, "Test -> Create: back too")
E.modes:request("idle")
M.steps(2)

section("a run made on another screen size plays scaled")
-- (Roblox sizes its touch controls by the screen: a run made at 800 x 400 played at 1600 x 800 puts the images
-- twice as far, and the middles twice as big)
tcf.Size = UDim2.new(0, 1600, 0, 800)
E.modes:request("test")
local scaled, checked = 0, 0
for _ = 1, 20 do
	M.step(1 / 60)
	local want = tl:getList("Mobile", E.frame)
	if want and want.Dynamic then
		checked = checked + 1
		local okS = math.abs(stick.Position.X.Offset - 2 * want.JoystickX) < 1e-6 and math.abs(stick.Position.Y.Offset - 2 * want.JoystickY) < 1e-6
		local okE = math.abs(eImg.Position.X.Offset - 2 * want.Dynamic.End[1]) < 1e-6 and math.abs(eImg.Position.Y.Offset - 2 * want.Dynamic.End[2]) < 1e-6
		local m1 = want.Dynamic.Middles[1]
		local okM = math.abs(mids[1].Size.X.Offset - 2 * m1[4]) < 1e-6 and math.abs(mids[1].Position.Y.Offset - 2 * m1[2]) < 1e-6
		if okS and okE and okM then scaled = scaled + 1 end
	end
end
check(checked >= 15 and scaled == checked, "positions and sizes x2 (" .. scaled .. " of " .. checked .. ")")
E.modes:request("idle")
M.steps(2)
tcf.Size = UDim2.new(0, 1000, 0, 400)
E.modes:request("test")
M.steps(5, 1 / 60)
local want = tl:getList("Mobile", E.frame)
check(math.abs(eImg.Position.X.Offset - 1.25 * want.Dynamic.End[1]) < 1, "wider: x by the width (x1.25, whole pixels: " .. eImg.Position.X.Offset .. " for " .. want.Dynamic.End[1] .. ")")
check(math.abs(eImg.Position.Y.Offset - want.Dynamic.End[2]) < 1e-6, "y by the height (x1)")
check(math.abs(stick.Position.X.Offset - want.JoystickX) < 1e-6, "the stick by the smaller side (x1)")
E.modes:request("idle")
M.steps(2)

section("a V2 run's Mobile data plays")
local v2 = tl:toV2All()
for i, fr in ipairs(v2) do fr.Mobile = { Jumping = 0, JoystickX = 500 + i, JoystickY = 7 } end
E.modes:setRun(v2)
M.steps(2)
eq(tl:getList("Mobile", 3).JoystickX, 503, "in the Mobile column")
E.modes:request("test")
M.steps(3, 1 / 60)
eq(stick.Position.X.Offset, 500 + E.frame, "played, not scaled (no screen size in it: old files as they were)")
E.modes:request("idle")
M.steps(2)
section("the classic thumbstick's frame: moved to the finger while touched, saved only then")
-- (Roblox's TouchThumbstick moves the whole ThumbstickFrame to where the finger lands (UDim2(0, x, 0, y)), follows it
-- with isFollowStick, and puts it back at its rest place (a bottom-anchored UDim2(0, x, 1, -y)) on release)
do
	tcf.Size = UDim2.new(0, 800, 0, 400)
	local REST = UDim2.new(0, 35, 1, -122)
	tf.Position = REST
	E.modes:request("idle")
	M.steps(2)
	E.modes:setRun({})
	M.steps(2)
	E.modes:request("create")
	M.steps(3)
	E.modes:request("unpause")
	local touched = {}
	for k = 1, 30 do
		move(k)
		if k >= 11 and k <= 20 then tf.Position = UDim2.new(0, 200 + k, 0, 250 - k) else tf.Position = REST end
		M.step(1 / 60)
		touched[tl:count()] = (k >= 11 and k <= 20) and { 200 + k, 250 - k } or false
	end
	E.modes:request("pause")
	M.steps(2)
	local okT, okR, nT, nR = 0, 0, 0, 0
	for i, want in pairs(touched) do
		local mob = tl:getList("Mobile", i)
		if want then
			nT = nT + 1
			if mob and type(mob.Classic) == "table" and mob.Classic[1] == want[1] and mob.Classic[2] == want[2] then okT = okT + 1 end
		else
			nR = nR + 1
			if not mob or mob.Classic == nil then okR = okR + 1 end
		end
	end
	check(nT >= 8 and okT == nT, "touched frames keep the frame's place (" .. okT .. " of " .. nT .. ")")
	check(nR >= 15 and okR == nR, "frames at rest keep nothing more (" .. okR .. " of " .. nR .. ")")
	do
		local saved
		local co2 = coroutine.create(function() saved = Run.build(tl, "classic") end)
		coroutine.resume(co2)
		while coroutine.status(co2) ~= "dead" do M.step(1 / 60) end
		local back = __T3("engine/timeline").newLike(tl)
		co2 = coroutine.create(function() Run.load(back, saved) end)
		coroutine.resume(co2)
		while coroutine.status(co2) ~= "dead" do M.step(1 / 60) end
		local kept = 0
		for i, want in pairs(touched) do
			local mob = back:getList("Mobile", i)
			if want and mob and type(mob.Classic) == "table" and mob.Classic[1] == want[1] and mob.Classic[2] == want[2] then kept = kept + 1 end
		end
		eq(kept, nT, "save / load keep the frame's place")
	end
	tf.Position = UDim2.new(0, 5, 0, 5)
	E.modes:request("test")
	local follow, rest, seenT, seenR = 0, 0, 0, 0
	for _ = 1, 40 do
		M.step(1 / 60)
		local want = touched[E.frame]
		if want then
			seenT = seenT + 1
			if tf.Position == UDim2.new(0, want[1], 0, want[2]) then follow = follow + 1 end
		elseif want == false then
			seenR = seenR + 1
			if tf.Position == UDim2.new(0, 5, 0, 5) then rest = rest + 1 end
		end
	end
	check(seenT >= 8 and follow == seenT, "Test: the frame where the finger was (" .. follow .. " of " .. seenT .. ")")
	check(seenR >= 10 and rest == seenR, "Test: at rest the frame where it was before Test (" .. rest .. " of " .. seenR .. ")")
	E.modes:request("idle")
	M.steps(2)
	eq(tf.Position, UDim2.new(0, 5, 0, 5), "after Test the frame back where it was")
end

uis.TouchEnabled = false
finish()
