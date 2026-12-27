-- ================================================================================================
-- TASpectrum 3.24, Auto Complete step 3: the pilot (world/auto/pilot): real key presses for W / A / S / D / Space,
-- shift lock taps (LeftShift), the camera turned at most 360 degrees a second, and the keys the user presses (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local Pilot = __T3("world/auto/pilot")
local Sim = __T3("world/trajectory/sim")
local CamPlan = __T3("world/auto/camplan")
local function logOf(kind, vk)
	local n = 0
	for _, e in ipairs(M.inputLog) do if e[1] == kind and e[2] == vk then n = n + 1 end end
	return n
end
local function cmd(t)
	t = t or {}
	return { w = t.w or false, a = t.a or false, s = t.s or false, d = t.d or false, space = t.space or false,
		shiftLock = t.shiftLock or false, look = t.look or Vector3.xAxis }
end

section("keys")
do
	M.inputLog = {}
	M.windowActive = true
	local p = Pilot.new(E)
	p:apply(cmd({ w = true }), 1 / 60)
	p:apply(cmd({ w = true }), 1 / 60)
	eq(logOf("keypress", 0x57), 1, "W pressed once while held")
	eq(p.held.W, true, "held.W")
	p:apply(cmd({ space = true }), 1 / 60)
	eq(logOf("keyrelease", 0x57), 1, "W released")
	eq(logOf("keypress", 0x20), 1, "Space pressed")
	p:apply(cmd({ a = true, d = true }), 1 / 60)
	eq(logOf("keypress", 0x41) + logOf("keypress", 0x44), 2, "A and D")
	eq(logOf("keyrelease", 0x20), 1, "Space released")
	p:releaseAll()
	p:releaseAll()
	eq(logOf("keyrelease", 0x41), 1, "releaseAll releases A once")
	eq(logOf("keyrelease", 0x44), 1, "and D once")
	eq(next(p.held), nil, "nothing held")
end

section("the focus turns with the camera (Roblox turns the body toward it in shift lock)")
do
	local cam = workspace.CurrentCamera
	local was, wasF = cam.CFrame, cam.Focus
	local head = Vector3.new(10, 5, 10)
	-- (pulled right in beside a wall, over the right shoulder)
	local base = CFrame.new(head) * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.new(1.75, 0, 0)
	cam.Focus = CFrame.new(base.Position)
	cam.CFrame = base * CFrame.new(0, 0, 0.2)
	local p = Pilot.new(E)
	for i = 1, 60 do
		p:turn(CamPlan.dir(math.rad(150)), 1 / 60, head)
		local d = cam.Focus.Position - cam.CFrame.Position
		local off = d.Unit:Dot(cam.CFrame.LookVector)
		if off < 0.999999 or i == 60 then
			check(off >= 0.999999, "the way from the camera to its focus is where it looks, frame " .. i .. ": " .. off)
			break
		end
	end
	near(math.deg(CamPlan.yawOf(cam.CFrame.LookVector)), 150, 3, "turned")
	near((cam.Focus.Position - cam.CFrame.Position).Magnitude, 0.2, 1e-3, "as far from it as before")
	-- (its pitch goes with it too: the arc of a turn, 5 - 8 degrees here)
	check(math.abs(math.deg(math.asin(cam.CFrame.LookVector.Y)) + 20) > 1, "the turn has an arc: " .. math.deg(math.asin(cam.CFrame.LookVector.Y)))
	-- (turned about a spot under the focus)
	cam.Focus, cam.CFrame = CFrame.new(base.Position), base * CFrame.new(0, 0, 0.2)
	local p2 = Pilot.new(E)
	for _ = 1, 60 do p2:turn(CamPlan.dir(math.rad(150)), 1 / 60, head - Vector3.new(0, 2, 0)) end
	local d2 = cam.Focus.Position - cam.CFrame.Position
	check(d2.Unit:Dot(cam.CFrame.LookVector) >= 0.99999, "about a spot under it too: " .. d2.Unit:Dot(cam.CFrame.LookVector))
	cam.CFrame, cam.Focus = was, wasF
end

section("shift lock")
do
	M.inputLog = {}
	M.mouseIcon = ""
	local p = Pilot.new(E)
	eq(p:shiftLocked(), false, "off at the start")
	p:apply(cmd({ shiftLock = true }), 1 / 60)
	eq(logOf("keypress", 0xA0), 1, "wanted on: LeftShift pressed")
	for _ = 1, 3 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keyrelease", 0xA0), 0, "held for TAP (still down after 3 frames)")
	for _ = 1, 4 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keyrelease", 0xA0), 1, "released after TAP")
	for _ = 1, 10 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keypress", 0xA0), 1, "no second tap while the state catches up")
	M.mouseIcon = "rbxasset://textures/MouseLockedCursor.png"
	eq(p:shiftLocked(), true, "shift lock on")
	for _ = 1, 40 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keypress", 0xA0), 1, "none once it is on")
	p:apply(cmd({ shiftLock = false }), 1 / 60)
	eq(logOf("keypress", 0xA0), 2, "wanted off: another tap")
	for _ = 1, 40 do p:apply(cmd({ shiftLock = false }), 1 / 60) end
	eq(logOf("keypress", 0xA0), 3, "tried again after 0.5 s when it didn't change")
	M.mouseIcon = ""
	p:releaseAll()
end

section("never a second tap while the first one hasn't shown yet (PR 5)")
do
	M.inputLog = {}
	M.mouseIcon = ""
	local p = Pilot.new(E)
	p:apply(cmd({ shiftLock = true }), 1 / 60)
	eq(logOf("keypress", 0xA0), 1, "tapped for on")
	-- (the route changes its mind and back while the tap is down; the game is slow to show the change)
	p:apply(cmd({ shiftLock = false }), 1 / 60)
	p:apply(cmd({ shiftLock = true }), 1 / 60)
	for _ = 1, 12 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keyrelease", 0xA0), 1, "the tap was let go")
	eq(logOf("keypress", 0xA0), 1, "no second tap 0.25 s after the first (it would switch it back)")
	for _ = 1, 30 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	eq(logOf("keypress", 0xA0), 2, "tried again once RETRY passed without a change")
	-- (a change that shows: the next tap the route wants goes at once)
	M.mouseIcon = "rbxasset://textures/MouseLockedCursor.png"
	for _ = 1, 8 do p:apply(cmd({ shiftLock = true }), 1 / 60) end
	p:apply(cmd({ shiftLock = false }), 1 / 60)
	eq(logOf("keypress", 0xA0), 3, "once it changed, the next tap isn't held back")
	M.mouseIcon = ""
	p:releaseAll()
end

section("camera turn")
do
	local cam = workspace.CurrentCamera
	local pivot = Vector3.new(0, 10, 0)
	local function setCam(yaw)
		cam.CFrame = CFrame.new(pivot) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.new(0, 0, 12)
	end
	local function yaw()
		local l = cam.CFrame.LookVector
		return math.deg(math.atan2(-l.X, -l.Z))
	end
	setCam(0)
	local p = Pilot.new(E)
	local dist0 = (cam.CFrame.Position - pivot).Magnitude
	-- (3.44: the turn is CamPlan.turn's stroke, frame by frame, from the camera's yaw: a soft start, no overshoot)
	local sp = CamPlan.newTurn(CamPlan.yawOf(cam.CFrame.LookVector), 12345)
	p:turn(Vector3.new(-1, 0, 0), 1 / 60, pivot, false, false, 12345)
	local y0 = CamPlan.yawOf(Vector3.new(0, 0, -1))
	local want1 = math.deg((CamPlan.turn(sp, CamPlan.yawOf(Vector3.new(-1, 0, 0)), 1 / 60) - y0 + math.pi) % (2 * math.pi) - math.pi)
	near(yaw(), want1, 1e-3, "the first frame is the stroke's (" .. yaw() .. ")")
	check(yaw() > 0 and yaw() < 6, "a soft start: less than 3.42's flat 6 degrees")
	near((cam.CFrame.Position - pivot).Magnitude, dist0, 1e-4, "same distance")
	-- (3.5: a little down while it turns left or right, as a hand moves a mouse: CamPlan.arc)
	local function pitch() return math.deg(math.asin(cam.CFrame.LookVector.Y)) end
	near(pitch(), -20 + math.deg(CamPlan.arc(0, math.rad(yaw()))), 1e-3, "the pitch goes with the turn (" .. pitch() .. ")")
	near(cam.CFrame.RightVector.Y, 0, 1e-6, "no roll")
	local rmb = M.inputLog[#M.inputLog]
	check(p.rmb == true, "the right mouse button is held while it turns")
	local last, mono, over, top = yaw(), true, false, 0
	for _ = 1, 90 do
		p:turn(Vector3.new(-1, 0, 0), 1 / 60, pivot)
		local y = yaw()
		if y < last - 1e-9 then mono = false end
		if y > 90 + 1e-6 then over = true end
		top = math.max(top, (y - last) * 60)
		last = y
	end
	near(yaw(), 90, math.deg(CamPlan.DONE), "gets there in 1.5 s")
	check(mono, "never turns back")
	check(not over, "no overshoot")
	check(top < 495 and top > 300, "a hand's speed (" .. top .. " degrees a second at most)")
	check(math.abs(pitch() + 20) > 2 and math.abs(pitch() + 20) < 5, "the pitch moved 2 - 5 degrees with it (" .. pitch() .. ")")
	near(cam.CFrame.RightVector.Y, 0, 1e-6, "still no roll")
	check(p.rmb ~= true, "the right mouse button let go once there")
	setCam(0)
	local look = CFrame.Angles(0, math.rad(4), 0):VectorToWorldSpace(Vector3.new(0, 0, -1))
	local q = Pilot.new(E)
	for _ = 1, 60 do q:turn(look, 1 / 60, pivot) end
	near(yaw(), 4, math.deg(CamPlan.DONE), "no overshoot: stops on the look")
	-- (a camera the user moved: the stroke starts again from there)
	setCam(math.rad(-30))
	q:turn(Vector3.new(-1, 0, 0), 1 / 60, pivot)
	check(yaw() > -30 and yaw() < -24, "turned by the user: a new stroke from there (" .. yaw() .. ")")
	q:releaseAll()
	p:releaseAll()
	setCam(0)
	p:turn(Vector3.new(-1, 0, 0), 1 / 60, pivot, true)
	near(yaw(), 90, 1e-3, "3.35, a wallhop's flick: all 90 degrees in one frame")
end

section("the user's keys")
do
	M.inputLog = {}
	local p = Pilot.new(E)
	local got = {}
	local off = p:watch(function(kc) got[#got + 1] = kc.Name end)
	p:apply(cmd({ w = true }), 1 / 60)
	M.pressKey(Enum.KeyCode.W); M.releaseKey(Enum.KeyCode.W)
	eq(#got, 0, "our own W isn't the user's")
	p.recent.W = os.clock() - 10 -- (W held for a long time: still ours)
	M.pressKey(Enum.KeyCode.W); M.releaseKey(Enum.KeyCode.W)
	eq(#got, 0, "a W held for long is still ours")
	M.pressKey(Enum.KeyCode.A); M.releaseKey(Enum.KeyCode.A)
	eq(got[1], "A", "A is reported")
	p:apply(cmd({ shiftLock = true }), 1 / 60)
	M.pressKey(Enum.KeyCode.LeftShift); M.releaseKey(Enum.KeyCode.LeftShift)
	eq(#got, 1, "our own LeftShift tap isn't the user's")
	E.typing.rebinding = true
	M.pressKey(Enum.KeyCode.K); M.releaseKey(Enum.KeyCode.K)
	E.typing.rebinding = false
	eq(#got, 1, "nothing while typing")
	off()
	M.pressKey(Enum.KeyCode.B); M.releaseKey(Enum.KeyCode.B)
	eq(#got, 1, "nothing after the watch is off")
	p:releaseAll()
end

section("window")
do
	M.inputLog = {}
	M.windowActive = false
	local wasOn = E.settings:get("windowGuarding")
	E.settings:set("windowGuarding", 1)
	local p = Pilot.new(E)
	p:apply(cmd({ w = true, space = true, shiftLock = true }), 1 / 60)
	eq(#M.inputLog, 0, "inactive window: nothing sent")
	M.windowActive = true
	p:apply(cmd({ w = true }), 1 / 60)
	eq(logOf("keypress", 0x57), 1, "active again: W pressed")
	p:releaseAll()
	E.settings:set("windowGuarding", wasOn)
end

section("window, with Window Guarding off (review)")
do
	M.inputLog = {}
	E.settings:set("windowGuarding", 0)
	M.windowActive = false
	local p = Pilot.new(E)
	p:apply(cmd({ w = true }), 1 / 60)
	eq(#M.inputLog, 0, "still nothing sent to another window")
	M.windowActive = true
	E.settings:set("windowGuarding", 1)
	p:releaseAll()
end

section("a phone: Humanoid:Move and Jump instead of keys (PR 1)")
do
	local uis = M.services.UserInputService
	uis.PreferredInput = Enum.PreferredInput.Touch
	M.inputLog = {}
	local hum = E.char.hum
	local p = Pilot.new(E)
	eq(p.phone, true, "a touch device")
	local calls = M.moveCalls
	p:apply(cmd({ w = true }), 1 / 60)
	eq(logOf("keypress", 0x57), 0, "no key press")
	eq(hum.MoveDirection, Vector3.new(0, 0, -1), "W = forward along the camera")
	p:apply(cmd({ w = true, d = true }), 1 / 60)
	eq(M.moveCalls, calls + 2, "Move every frame (the game's controls write it every frame too)")
	check((hum.MoveDirection - Vector3.new(1, 0, -1).Unit).Magnitude < 1e-6, "W + D")
	eq(p.held.W, true, "held keys still kept")
	p:apply(cmd({ space = true }), 1 / 60)
	eq(hum.Jump, true, "Space = Jump")
	eq(logOf("keypress", 0x20), 0, "no Space press")
	p:releaseAll()
	eq(hum.MoveDirection, Vector3.zero, "released: no move")
	eq(hum.Jump, false, "released: no jump")
	uis.PreferredInput = nil
	eq(Pilot.new(E).phone, false, "a PC keeps keys")
end

section("another window in front (3.5): the character moved by Humanoid:Move, the keys still recorded")
do
	local cs, hum, inputs = E.cs, E.char.hum, E.inputs
	local can, switch, icon, switched = cs.canShiftlock, cs.shiftlockSwitch, M.mouseIcon, 0
	local LOCK = "rbxasset://textures/MouseLockedCursor.png"
	cs.canShiftlock = function() return true end
	cs.shiftlockSwitch = function() switched = switched + 1; M.mouseIcon = M.mouseIcon == LOCK and "" or LOCK end
	M.mouseIcon = ""
	M.inputLog, M.windowActive = {}, true
	inputs:clear()
	local W, D = 23, 4 -- (the keys' ids in a TAS)
	local p = Pilot.new(E)
	p:apply(cmd({ w = true }), 1 / 60)
	eq(logOf("keypress", 0x57), 1, "in front: a key press")
	local moves = M.moveCalls
	M.windowActive = false
	inputs.uis.WindowFocusReleased:Fire()
	inputs:clear()
	p:apply(cmd({ w = true, d = true }), 1 / 60)
	eq(logOf("keyrelease", 0x57), 1, "away: the real W let go (another program would get it)")
	eq(logOf("keypress", 0x44), 0, "D not pressed for real")
	check(M.moveCalls > moves, "moved by hand")
	check((hum.MoveDirection - Vector3.new(1, 0, -1).Unit).Magnitude < 1e-6, "W + D")
	eq(p:inputLag(), 0, "no key delay")
	check(inputs.held[W] and inputs.held[D], "both held for the recording")
	local q = inputs:take() or {}
	local seen = {}
	for _, e in ipairs(q) do seen[e] = true end
	check(seen[W] and seen[D], "both keys go in the TAS")
	p:apply(cmd({ d = true, space = true }), 1 / 60)
	eq(hum.Jump, true, "Space = Jump")
	q = inputs:take() or {}
	seen = {}
	for _, e in ipairs(q) do seen[e] = true end
	check(seen[-W] and seen[37], "W up and Space down in the TAS")
	p:apply(cmd({ d = true, shiftLock = true }), 1 / 60)
	eq(switched, 1, "shift lock through the camera script")
	eq(logOf("keypress", 0xA0), 0, "no LeftShift press")
	for _ = 1, 40 do p:apply(cmd({ d = true, shiftLock = true }), 1 / 60) end
	eq(switched, 1, "once")
	p:setRight(true)
	eq(logOf("mouse2press"), 0, "no right click in the other program")
	-- (the user comes back in the middle of a move: goes on by hand until no key is down, then real keys)
	M.windowActive = true
	p:apply(cmd({ d = true, shiftLock = true }), 1 / 60)
	eq(logOf("keypress", 0x44), 0, "back during a move: still by hand")
	local got = {}
	local off = p:watch(function(k) got[#got + 1] = k.Name end)
	M.pressKey(Enum.KeyCode.D); M.releaseKey(Enum.KeyCode.D)
	eq(got[1], "D", "a key the user presses then is the user's, also one held by hand")
	check(inputs.held[D], "and letting it go leaves the one held by hand")
	off()
	p:apply(cmd({ shiftLock = true }), 1 / 60)
	eq(inputs.held[D], nil, "D up")
	p:apply(cmd({ w = true, shiftLock = true }), 1 / 60)
	eq(logOf("keypress", 0x57), 2, "real keys again")
	p:releaseAll()
	M.windowActive = false
	p:apply(cmd({ a = true }), 1 / 60)
	p:releaseAll()
	eq(hum.MoveDirection, Vector3.zero, "let go: no move left")
	eq(next(inputs.held), nil, "nothing held")
	M.windowActive = true
	cs.canShiftlock, cs.shiftlockSwitch, M.mouseIcon = can, switch, icon
	inputs:clear()
end

finish()
