-- ================================================================================================
-- TASpectrum, NohBoard: the mouse speed indicator in Test / paused. With the mouse locked (shift lock, first
-- person, right click held) Roblox keeps the cursor still and the mouse turns the camera, so the recorded position
-- doesn't move: the mouse's way comes from the recorded camera turn (Roblox: 0.002 pi rad a pixel sideways,
-- 0.0015 pi up / down, x the mouse sensitivity), as the cursor does. A free mouse keeps its recorded position
-- (headless mock)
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

section("shift lock: the camera turn is the mouse's way")
do
	-- 10 px right a frame (the camera turns right: the yaw goes down), 4 px down (the pitch goes down)
	local tl = run(30, function(i) return { yaw = -i * 10 * PX, pitch = -i * 4 * PY, shift = true } end)
	local vx, vy = E.nohboard:speedAt(tl, 30)
	near(vx, 600, 30, "600 px / s right (" .. tostring(vx) .. ")")
	near(vy, 240, 15, "240 px / s down (" .. tostring(vy) .. ")")
end

section("first person: the same")
do
	local tl = run(30, function(i) return { yaw = i * 10 * PX, zoom = 0.5 } end)
	local vx, vy = E.nohboard:speedAt(tl, 30)
	near(vx, -600, 30, "600 px / s left (" .. tostring(vx) .. ")")
	near(vy, 0, 1, "no vertical move")
end

section("right click held: the same, from the frame it was pressed until released")
do
	local tl = run(60, function(i)
		return { yaw = -i * 10 * PX, input = (i == 5 and { 97 }) or (i == 40 and { -97 }) or nil }
	end)
	local vx = E.nohboard:speedAt(tl, 30)
	near(vx, 600, 30, "held: 600 px / s (" .. tostring(vx) .. ")")
	-- (a frame far from the last one: worked out again from the frames before it)
	E.nohboard.sp = nil
	vx = E.nohboard:speedAt(tl, 35)
	near(vx, 600, 30, "read from scratch while held: 600 px / s (" .. tostring(vx) .. ")")
	E.nohboard.sp = nil
	local v2 = E.nohboard:speedAt(tl, 60)
	near(v2, 0, 1, "released: a camera turned by keys is no mouse move (" .. tostring(v2) .. ")")
end

section("right click, frame by frame (Test): held from its press, not after its release")
do
	local tl = run(60, function(i)
		return { yaw = -i * 10 * PX, input = (i == 5 and { 97 }) or (i == 40 and { -97 }) or nil }
	end)
	E.nohboard.sp = nil
	local at30
	for f = 1, 60 do
		local vx = E.nohboard:speedAt(tl, f)
		if f == 30 then at30 = vx end
	end
	near(at30, 600, 30, "held: 600 px / s (" .. tostring(at30) .. ")")
	local v60 = E.nohboard:speedAt(tl, 60)
	near(v60, 0, 1, "released: 0 (" .. tostring(v60) .. ")")
end

section("a free mouse: its recorded position, the camera doesn't count")
do
	local tl = run(30, function(i) return { yaw = -i * 10 * PX, mx = 500 + i * 5 } end)
	local vx = E.nohboard:speedAt(tl, 30)
	near(vx, 300, 15, "300 px / s from the position (" .. tostring(vx) .. ")")
end

section("frame by frame (Test): the next frame adds its move")
do
	local tl = run(40, function(i) return { yaw = -i * 10 * PX, shift = true } end)
	E.nohboard.sp = nil
	for f = 1, 40 do E.nohboard:speedAt(tl, f) end
	local vx = E.nohboard:speedAt(tl, 40)
	near(vx, 600, 30, "600 px / s (" .. tostring(vx) .. ")")
end

section("the yaw going round (pi -> -pi) is a small turn")
do
	local tl = run(30, function(i) return { yaw = math.pi - 26 * 10 * PX + i * 10 * PX, shift = true } end)
	E.nohboard.sp = nil
	local vx = E.nohboard:speedAt(tl, 30)
	near(vx, -600, 30, "600 px / s left across the wrap (" .. tostring(vx) .. ")")
	local tl2 = run(30, function(i) return { yaw = -math.pi + 26 * 10 * PX - i * 10 * PX, shift = true } end)
	E.nohboard.sp = nil
	local vx2 = E.nohboard:speedAt(tl2, 30)
	near(vx2, 600, 30, "600 px / s right across the wrap (" .. tostring(vx2) .. ")")
end

finish()
