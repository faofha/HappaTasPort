-- needs: ui
-- ================================================================================================
-- TASpectrum 3.36, Auto Complete's path display (world/autocomplete, world/auto/route): lines coloured by move type,
-- the current move thicker, the goal, at most 300 planning dots, red crosses where moves failed, a setting that turns
-- it all off, thicker lines on phones, redrawn only when something changes (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local A = E.auto
local Route = __T3("world/auto/route")
local AutoComplete = __T3("world/autocomplete")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local folder = Instance.new("Folder")
folder.Name = "AutoDisplayWorld"
folder.Parent = workspace
local function part(name, size, pos)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Position = name, true, size, pos
	p.Parent = folder
	return p
end
local function shown(id)
	local d = A.draw
	return d and (d.shown[id] or 0) or 0
end
local function seg(id, i)
	local d = A.draw
	return d and d.pools[id] and d.pools[id][i or 1]
end
local function thick(a)
	if not a then return 0 end
	if a:IsA("BoxHandleAdornment") then return a.Size.X / __T3("world/trajectory/draw").BOX_PER_PX end
	return a.Thickness
end

section("move types: each kind its own line and colour")
do
	local kinds = { "walk", "jump", "fall", "climb", "hop", "wrap" }
	local seen = {}
	for _, k in ipairs(kinds) do
		local c = A:kindColor(k)
		check(typeof(c) == "Color3", k .. " has a colour")
		local key = c and string.format("%d,%d,%d", c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5)
		check(key and not seen[key], k .. ": its own colour (" .. tostring(key) .. ")")
		if key then seen[key] = true end
	end
	-- (3.5: the walk and jump colours are settings of their own, not the TAS path's)
	E.settings:set("autoPathColor", "#112233")
	E.settings:set("autoPathJumpColor", "#445566")
	eq(A:kindColor("walk"), Color3.fromRGB(0x11, 0x22, 0x33), "walk = Pathfinder Colour")
	eq(A:kindColor("jump"), Color3.fromRGB(0x44, 0x55, 0x66), "jump = Pathfinder Jump Colour")
	E.settings:set("autoPathColor", "#00AAFF")
	E.settings:set("autoPathJumpColor", "#FFDC00")
	-- (Route.lines: the run-up to each takeoff on the walk line, each move's own points on its kind's line)
	local v = Vector3.new
	local steps = {
		{ kind = "walk", at = v(0, 0, 0), p = v(0, 0, 0), q = v(4, 0, 0) },
		{ kind = "jump", at = v(4, 0, 0), p = v(5, 0, 0), land = v(9, 0, 0), points = { v(5, 3, 0), v(7, 6, 0), v(9, 3, 0) } },
		{ kind = "fall", at = v(9, 0, 0), p = v(10, 0, 0), land = v(12, -5, 0), points = { v(10, 3, 0), v(12, -2, 0) } },
		{ kind = "climb", at = v(12, -5, 0), p = v(12, -5, 0), land = v(12, 5, 0), points = { v(12, -2, 0), v(12, 8, 0) } },
		{ kind = "hop", at = v(12, 5, 0), p = v(13, 5, 0), land = v(13, 12, 0), points = { v(13, 8, 0), v(13, 15, 0) } },
		{ kind = "wrap", at = v(13, 12, 0), p = v(13, 12, 0), land = v(18, 12, 0), points = { v(13, 15, 0), v(18, 15, 0) } },
	}
	local lines = Route.lines(steps, { ground = 3 })
	for _, k in ipairs(kinds) do check(lines[k] and #lines[k] >= 2, k .. " line has points") end
	eq(lines.fall[1], v(10, 3, 0), "the fall's own points on the fall line")
	eq(lines.hop[2], v(13, 15, 0), "the hop's on the hop line")
	local onJump = 0
	for _, p in ipairs(lines.jump) do if p and p.X >= 10 then onJump = onJump + 1 end end
	eq(onJump, 0, "nothing but the jump on the jump line")
	-- (a step without `at` (a shift-lock wrap's line-up in the follower): starts at its takeoff, no error)
	local ok, one = pcall(Route.lines, { { kind = "wrap", p = v(0, 0, 0), land = v(4, 0, 0), points = { v(0, 3, 0), v(4, 3, 0) } } }, { ground = 3 })
	check(ok and one.walk[1] == v(0, 3, 0), "a step without at: the walk line starts at its takeoff")
	local ok2, two = pcall(Route.lines, { { kind = "jump", p = v(0, 0, 0), q = v(5, 0, 0) } }, { ground = 3 })
	check(ok2 and two.walk[#two.walk] == v(5, 3, 0), "a step without land or points: the walk goes on from its q")
	-- (the old two-line view still works: what isn't a walk is in the jumps)
	local walks, jumps = Route.points(steps, { ground = 3 })
	check(#walks > 0 and #jumps > 0, "Route.points kept")
end

-- (a floor, a block past a 4-stud gap: a walk, then a jump)
local Y = 300
part("Home", Vector3.new(8, 1, 8), Vector3.new(0, Y, 0))
part("Far", Vector3.new(6, 1, 6), Vector3.new(11, Y, 0))
local function putHome()
	local g = E.trajectory:start(false).ground
	E.char.hrp.CFrame = CFrame.new(0, Y + 0.5 + g, 0)
	E.char.hrp.AssemblyLinearVelocity = Vector3.zero
end
putHome()
local farTop = Vector3.new(11, Y + 0.5, 0)

section("planning: the dots, at most 300")
do
	eq(AutoComplete.MAX_DOTS, 300, "MAX_DOTS")
	A.target = farTop
	A:drawTarget()
	check(shown("autoTarget") > 0, "the goal is marked")
	putHome()
	M.steps(2)
	putHome()
	local most = 0
	A:start()
	local n = 0
	while A.planning and n < 600 do
		M.step(1 / 60); n = n + 1
		most = math.max(most, shown("autoDots"))
	end
	check(most <= AutoComplete.MAX_DOTS * 3, "at most 300 dots (" .. most .. " segments)")
	check(shown("autoWalk") > 0 and shown("autoJump") > 0, "the route drawn: walk and jump lines")
	eq(seg("autoJump").Color3, A:kindColor("jump"), "the jump line in the jump colour")
end

section("following: the current move thicker")
do
	local th = E.settings:get("trajectoryThickness")
	local nowMax, redraws, frames = 0, 0, 0
	local real = A.drawRoute
	A.drawRoute = function(self, ...) redraws = redraws + 1; return real(self, ...) end
	local indexes, last = 0, nil
	local n = 0
	while A.running and n < 900 do
		M.step(1 / 60); n = n + 1
		if A.following then
			frames = frames + 1
			nowMax = math.max(nowMax, shown("autoNow"))
			local d = A.drive
			if d and d.index ~= last then last = d.index; indexes = indexes + 1 end
		end
	end
	A.drawRoute = real
	-- (this course gets stuck in the mock: every failed try leaves its cross)
	if #(A.tries or {}) > 0 then eq(#(A.fails or {}), #A.tries, "a cross per failed try (" .. tostring(A.status) .. ")") end
	check(nowMax > 0, "the current move is drawn on top")
	near(thick(seg("autoNow")), math.min(16, th * 2), 0.01, "twice as thick")
	check(frames > 30, "followed for " .. frames .. " frames")
	check(redraws <= indexes + 2, "redrawn only when the move changes (" .. redraws .. " redraws, " .. indexes .. " moves)")
	E.modes:request("idle")
	M.steps(5)
end

section("failed moves: red crosses")
do
	A.fails = {}
	A:markFail(Vector3.new(1, Y + 3, 2))
	eq(shown("autoFail"), 2, "one cross = 2 strokes")
	eq(seg("autoFail").Color3, AutoComplete.FAIL_COLOR, "red")
	for i = 1, AutoComplete.MAX_FAILS + 10 do A:markFail(Vector3.new(i, Y + 3, 0)) end
	eq(shown("autoFail"), 2 * AutoComplete.MAX_FAILS, "at most " .. AutoComplete.MAX_FAILS .. " crosses (the oldest go)")
	-- (a missed landing / a death mark where the move started)
	A.fails = {}
	A:drawFails()
	eq(shown("autoFail"), 0, "cleared")
	A.drive = { index = 1, steps = { { p = Vector3.new(3, Y + 0.5, 0) } }, retry = function() end }
	A.running, A.following = true, true
	A.stepFrame = nil
	A:recover("stuck")
	eq(#A.fails, 1, "a failed move is remembered")
	local g = A.body and A.body.ground or 3
	check(A.fails[1] and (A.fails[1] - Vector3.new(3, Y + 0.5 + g, 0)).Magnitude < 0.01, "at its takeoff, root height")
	A:stopRun(nil)
	A.drive = nil
	E.modes:request("idle")
	M.steps(5)
end

section("the setting turns it off and on")
do
	A.route = A.route or { steps = {} }
	A:drawRoute()
	A:drawFails()
	E.settings:set("showAutoPath", 0)
	M.steps(1)
	eq(shown("autoWalk") + shown("autoJump") + shown("autoTarget") + shown("autoFail") + shown("autoNow"), 0, "all hidden when off")
	A:drawRoute(); A:drawTarget(); A:markFail(Vector3.new(0, Y + 3, 0))
	eq(shown("autoWalk") + shown("autoTarget") + shown("autoFail"), 0, "nothing drawn while off")
	E.settings:set("showAutoPath", 1)
	M.steps(1)
	check(shown("autoTarget") > 0, "back on: the goal again")
	check(shown("autoFail") > 0, "and the crosses")
	-- (3.5: a new colour shows at once)
	local st = { kind = "walk", at = Vector3.new(0, Y, 0), p = Vector3.new(0, Y, 0), q = Vector3.new(8, Y, 0) }
	A.route = { steps = { st } }
	A:drawRoute()
	E.settings:set("autoPathColor", "#FF00FF")
	M.steps(1)
	local seen, other = 0, 0
	for _, a in ipairs(A.draw.pools.autoWalk or {}) do if a.Visible then if a.Color3 == Color3.fromRGB(255, 0, 255) then seen = seen + 1 else other = other + 1 end end end
	check(seen > 0 and other == 0, "the picked colour on the path already drawn (" .. seen .. ", " .. other .. ")")
	E.settings:set("autoPathColor", "#00AAFF")
	local S = __T3("engine/settings")
	for key, hex in pairs({ autoPathColor = "#00AAFF", autoPathJumpColor = "#FFDC00", autoPlanColor = "#288CFF" }) do
		local d = S.byKey[key]
		check(d ~= nil and d.kind == "color" and d.default == hex and d.classicToo == true, key .. ": the Settings tab's colour picker (" .. hex .. ")")
	end
end

section("phones: thicker")
do
	local th = E.settings:get("trajectoryThickness")
	local was = E.trajectory.touchOnly
	E.trajectory.touchOnly = false
	local pc = A:thickness()
	E.trajectory.touchOnly = true
	local phone = A:thickness()
	E.trajectory.touchOnly = was
	eq(pc, th, "PC: Trajectory Thickness")
	near(phone, th * AutoComplete.PHONE_THICK, 0.01, "phones: x" .. AutoComplete.PHONE_THICK)
	check(AutoComplete.PHONE_THICK > 1, "thicker")
end

A:clear()
eq(shown("autoFail"), 0, "Clear removes the crosses too")
folder:Destroy()
finish()
