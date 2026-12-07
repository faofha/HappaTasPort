-- ================================================================================================
-- TASpectrum, NohBoard: the mouse speed indicator matches NohBoard's own. NohBoard reads where Windows' cursor
-- is. With the mouse locked (shift lock, first person, right click held) Roblox puts the cursor back after every
-- mouse event, so NohBoard only sees the cursor one event's move away from where it is held (measured: about
-- 1 - 2 % of the speed of a free mouse): the "seen" cursor = the held position + this frame's move / the events
-- in the frame (a mouse reports 1000 times a second). A steady camera turn shows next to nothing, a change of
-- way a small flick. A free mouse keeps its recorded position. In Test / paused the frame's move comes from the
-- recorded camera turn (Roblox: 0.002 pi rad a pixel sideways, 0.0015 pi up / down, x the mouse sensitivity);
-- live from GetMouseDelta (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local Timeline = __T3("engine/timeline")
local SENS = 0.5
M.services.UserGameSettings.MouseSensitivity = SENS
local DT = 1 / 60

-- n frames; each(i) -> { yaw, pitch, mx, my, shift, zoom, input }
local function run(n, each)
	local tl = Timeline.newLike(E.tl)
	for i = 1, n do
		local s = each(i)
		tl:append()
		tl:set("FrameTime", i, 1, DT)
		tl:setN("Mouse", i, s.mx or 960, s.my or 505, 0.5, 0.5)
		local cy, sy, cp, sp = math.cos(s.yaw or 0), math.sin(s.yaw or 0), math.cos(s.pitch or 0), math.sin(s.pitch or 0)
		-- (rotation = yaw about Y, then pitch about X: R02 = sin yaw x cos pitch, R12 = -sin pitch, R22 = cos yaw x cos pitch)
		tl:setN("CamCframe", i, 0, 0, 0, cy, sy * sp, sy * cp, 0, cp, -sp, -sy, cy * sp, cy * cp)
		tl:set("ShiftLock", i, 1, s.shift and 1 or 0)
		tl:set("Zoom", i, 1, s.zoom or 12.5)
		tl:setList("Input", i, s.input)
		tl:setFilled(i)
	end
	return tl
end
local PX = 0.002 * math.pi * SENS -- (rad a pixel sideways)
local PY = 0.0015 * math.pi * SENS
local function fresh(tl, f) E.nohboard.sp = nil; return E.nohboard:speedAt(tl, f) end

section("shift lock: a steady camera turn shows next to nothing")
do
	-- 10 px right a frame (600 px / s; the camera turns right: the yaw goes down), 4 px down
	local tl = run(30, function(i) return { yaw = -i * 10 * PX, pitch = -i * 4 * PY, shift = true } end)
	local vx, vy = fresh(tl, 30)
	near(vx, 0, 1, "not 600 px / s (" .. tostring(vx) .. ")")
	near(vy, 0, 1, "not 240 px / s (" .. tostring(vy) .. ")")
end

section("shift lock: a change of way is a small flick the way the cursor was pushed")
do
	-- 10 px right a frame, then 10 px left from frame 21
	local yaw = {}
	local y = 0
	for i = 1, 40 do y = y + (i <= 20 and -10 or 10) * PX; yaw[i] = y end
	local tl = run(40, function(i) return { yaw = yaw[i], shift = true } end)
	local vx = fresh(tl, 22)
	check(vx < -1 and vx > -60, "left, at most a tenth of the free speed (" .. tostring(vx) .. ")")
	near(fresh(tl, 40), 0, 1, "steady again later")
end

section("first person: the same")
do
	local tl = run(30, function(i) return { yaw = i * 10 * PX, zoom = 0.5 } end)
	local vx, vy = fresh(tl, 30)
	near(vx, 0, 1, "steady turn: next to nothing (" .. tostring(vx) .. ")")
	near(vy, 0, 1, "no vertical move")
end

section("right click held: the same, from the frame it was pressed until released")
do
	local tl = run(60, function(i)
		return { yaw = -i * 10 * PX, input = (i == 5 and { 97 }) or (i == 40 and { -97 }) or nil }
	end)
	near(fresh(tl, 30), 0, 1, "held, steady turn: next to nothing")
	local v6 = fresh(tl, 6)
	check(v6 > 0 and v6 < 60, "pressed: a flick the way of the turn (" .. tostring(v6) .. ")")
	near(fresh(tl, 60), 0, 1, "released: a camera turned by keys is no mouse move")
end

section("frame by frame (Test) = worked out from scratch")
do
	local yaw = {}
	local y = 0
	for i = 1, 60 do y = y + ((i % 20) < 10 and -10 or 10) * PX; yaw[i] = y end
	local tl = run(60, function(i)
		return { yaw = yaw[i], shift = i < 45, input = (i == 47 and { 97 }) or (i == 55 and { -97 }) or nil }
	end)
	E.nohboard.sp = nil
	local seq = {}
	for f = 1, 60 do seq[f] = E.nohboard:speedAt(tl, f) end
	local worst = 0
	for _, f in ipairs({ 5, 10, 11, 12, 20, 21, 30, 44, 45, 46, 47, 48, 55, 56, 60 }) do
		worst = math.max(worst, math.abs(seq[f] - fresh(tl, f)))
	end
	near(worst, 0, 1e-6, "the same at every frame (worst " .. worst .. ")")
end

section("a free mouse: its recorded position, the camera doesn't count")
do
	local tl = run(30, function(i) return { yaw = -i * 10 * PX, mx = 500 + i * 5 } end)
	near(fresh(tl, 30), 300, 15, "300 px / s from the position")
end

section("live: the cursor NohBoard sees")
do
	local nb = E.nohboard
	local U = M.services.UserInputService
	local function live(behavior, frames)
		U.MouseBehavior = behavior
		nb.live:reset()
		nb.lastMouse = nil
		local t = 100
		local vx = 0
		for i = 1, #frames do
			M.mouseDelta = Vector2.new(frames[i], 0)
			nb:liveMove(t)
			vx = nb.live:value()
			t = t + DT
		end
		return vx
	end
	local steady, flip = {}, {}
	for i = 1, 30 do steady[i] = 10; flip[i] = i <= 28 and 10 or -10 end
	M.mouse = Vector2.new(960, 505)
	near(live(Enum.MouseBehavior.LockCenter, steady), 0, 1, "shift lock / first person, steady turn: next to nothing")
	local v = live(Enum.MouseBehavior.LockCenter, flip)
	check(v < -1 and v > -60, "a change of way: a small flick (" .. v .. ")")
	near(live(Enum.MouseBehavior.LockCurrentPosition, steady), 0, 1, "right click held: the same")
	U.MouseBehavior = Enum.MouseBehavior.Default
	nb.live:reset()
	nb.lastMouse = nil
	local t = 100
	local vx
	for i = 1, 30 do
		M.mouse = Vector2.new(500 + i * 10, 505)
		M.mouseDelta = Vector2.new(10, 0)
		nb:liveMove(t)
		vx = nb.live:value()
		t = t + DT
	end
	near(vx, 600, 30, "a free mouse: 600 px / s (" .. tostring(vx) .. ")")
	M.mouseDelta = Vector2.new(0, 0)
	M.mouse = Vector2.new(960, 540)
end

finish()
