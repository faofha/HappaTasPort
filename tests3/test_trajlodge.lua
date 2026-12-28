-- ================================================================================================
-- TASpectrum 3.5: lodges and uplodges in the trajectory (world/trajectory/sim): in shift lock, a torso turned side-on
-- between two faces closer than it is wide hangs in the air while any key is held (live, 240 FPS: two walls g apart, the
-- turn over 0.05 s), and between faces leaning apart it floats up
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local Sim = __T3("world/trajectory/sim")
local folder = Instance.new("Folder")
folder.Name = "SimLodgeWorld"
folder.Parent = workspace
local Y = 400
local rig = {}
local function clearRig() for _, p in ipairs(rig) do p:Destroy() end rig = {} end
local function wall(side, g, o)
	local p = Instance.new("Part")
	p.Anchored, p.Size = true, Vector3.new(1, 120, o.wide or 14)
	p.CFrame = CFrame.new(side * (g / 2 + 0.5), Y - 15, 0)
	p.Parent = folder
	rig[#rig + 1] = p
end
-- (the mock's rays know no turned parts and no part's friction: two leaning planes and a surface of the world's own)
local function worldOf(o)
	local w = E.trajectory:world()
	if not (o.tilt or o.mu) then return w end
	local own = setmetatable({}, { __index = w })
	if o.mu then own.surface = function() return { friction = o.mu, frictionWeight = 100, elasticity = 0.5, elasticityWeight = 1 } end end
	if o.tilt then
		local a = math.rad(o.tilt)
		local P = {}
		for _, side in ipairs(o.one and { 1 } or { -1, 1 }) do
			local n = Vector3.new(-side * math.cos(a), math.sin(a), 0)
			P[#P + 1] = { n = n, d = n:Dot(Vector3.new(side * (o.g or 1.6) / 2, Y - 15, 0)), part = rig[1] }
		end
		local function reach(cf, size, n)
			return math.abs(cf.RightVector:Dot(n)) * size.X / 2 + math.abs(cf.UpVector:Dot(n)) * size.Y / 2 + math.abs(cf.LookVector:Dot(n)) * size.Z / 2
		end
		local function sweep(at, d, out)
			local best = nil
			for _, p in ipairs(P) do
				local v, h = d:Dot(p.n), at:Dot(p.n) - p.d - out(p.n)
				if v < 0 and h >= 0 and h + v <= 0 then
					local k = h / -v
					if not best or k < best.k then best = { k = k, pos = at + d * k, normal = p.n, part = p.part, dist = d.Magnitude * k } end
				end
			end
			return best
		end
		own.walls = false -- (the contacts would see the parts, not the planes)
		own.ray = function(at, d) return sweep(at, d, function() return 0 end) end
		own.cast = function(cf, size, d) return sweep(cf.Position, d, function(n) return reach(cf, size, n) end) end
		own.overlap = function(cf, size)
			for _, p in ipairs(P) do if cf.Position:Dot(p.n) - p.d < reach(cf, size, p.n) then return true end end
			return false
		end
	end
	return own
end
local function dir(d) return Vector3.new(math.sin(math.rad(d)), 0, math.cos(math.rad(d))) end
local body = E.trajectory:start(false)
body.walkSpeed, body.jumpSpeed, body.gravity = 16, 50, 196.2
-- the body front-on in the gap (looking at a wall), turned `a` degrees over 0.05 s, `key` = the way walked in degrees
local function run(o)
	clearRig()
	if not o.one then wall(-1, o.g or 1.6, o) end
	wall(1, o.g or 1.6, o)
	local st = table.clone(body)
	st.pos, st.vel = Vector3.new(0, Y, 0), Vector3.new(0, o.vy or 0, 0)
	st.cf = CFrame.lookAt(Vector3.zero, dir(o.turned and 90 + (o.a or 90) or 90))
	st.onFloor, st.offTime, st.jumping, st.airJumped = false, 0.5, false, true
	st.state, st.timer, st.climb, st.slopeHold, st.spin, st.floorNormal = "Freefall", nil, nil, nil, 0, nil
	st.autoRotate, st.frameSteps, st.lodged = false, { 1 }, o.lodged
	local input = { move = o.key and dir(o.key) or Vector3.zero, jump = false }
	if not o.turned then
		local s = { { t = 0, face = dir(90) } }
		for i = 1, 12 do s[#s + 1] = { t = 0.02 + i / 240, face = dir(90 + (o.a or 90) * i / 12), move = o.key and dir(o.key) or nil } end
		if o.off then s[#s + 1] = { t = o.off, face = dir(90 + (o.a or 90)) } end
		input = { script = s }
	end
	local pts, info = Sim.run(st, input, worldOf(o), { time = 0.8, every = 1 / 60 })
	return pts[#pts].Y - Y, pts, info
end

section("a lodge: turned side-on between two walls with a key held, it hangs")
do
	for _, g in ipairs({ 1.2, 1.6, 1.9 }) do
		local dy, pts = run({ g = g, key = 90 })
		near(dy, -0.4, 0.35, string.format("walls %g apart: hangs %.2f under where it turned", g, dy))
		near(pts[#pts].Y, pts[#pts - 20].Y, 0.01, "and stays there")
	end
	for _, k in ipairs({ 45, 0, 180, 270 }) do near((run({ key = k })), -0.4, 0.35, "with the key " .. k .. " degrees round too") end
	for _, a in ipairs({ 80, 68 }) do near((run({ g = 1.5, a = a, key = 90 })), -0.5, 0.35, "turned to " .. a .. " degrees") end
	near((run({ g = 1.6, key = 90, wide = 1 })), -0.5, 0.4, "walls 1 stud wide")
end
section("no lodge: it falls")
do
	for _, c in ipairs({ { {}, "no key held" }, { { key = 90, one = true }, "one wall" }, { { key = 90, g = 1.9, a = 58 }, "turned to 58 degrees only" },
		{ { key = 90, mu = 0 }, "walls with no friction" }, { { key = 90, wide = 0.5 }, "two poles half a stud wide" }, { { key = 90, g = 2.4 }, "walls further apart than it is wide" } }) do
		local dy = run(c[1])
		check(dy < -15, string.format("%s (%.2f)", c[2], dy))
	end
	check(run({ key = 90, off = 0.2 }) < -12, "the key let go: it falls from there")
end
section("turned into one wall beside it: what the turn's push does to its speed")
do
	-- (live: a body turning along a wall loses speed sideways and going up; it falls on as fast as with nothing there)
	near(run({ one = true, g = 1.5 }), run({ one = true, g = 4 }), 0.02, "falling: as fast as in the open")
	local up, free = run({ one = true, g = 1.5, vy = 40 }), run({ one = true, g = 4, vy = 40 })
	near(up, free, 0.02, "against boxes, the contacts': the push takes nothing (3.5, 160 pieces of live tries)")
	Sim.RIGID = false
	up, free = run({ one = true, g = 1.5, vy = 40 }), run({ one = true, g = 4, vy = 40 })
	Sim.RIGID = true
	check(up < free - 0.2, string.format("going up: less high (%.2f, %.2f in the open)", up, free))
end
section("a fast fall is stopped over a stud or two")
for _, c in ipairs({ { -30, -2.2 }, { -60, -4.9 }, { -100, -7.7 } }) do
	near((run({ key = 90, vy = c[1] })), c[2], 1.5, c[1] .. " stud/s")
end
section("the line of a body already lodged")
do
	near((run({ turned = true, key = 90 })), 0, 0.02, "a key held: it stays")
	check(run({ turned = true }) < -30, "no key: it falls")
	check(run({ turned = true, key = 90, g = 2.4 }) < -45, "walls further apart: it falls")
end
section("already hanging, whatever holds it (poles half a stud wide)")
do
	near((run({ turned = true, key = 90, wide = 0.5, lodged = true })), 0, 0.02, "a key held: the line stays")
	check(run({ turned = true, wide = 0.5, lodged = true }) < -30, "no key: it falls")
	check(run({ turned = true, key = 90, wide = 0.5 }) < -30, "the same body falling there: it goes on falling")
	local free, fp = run({ turned = true, key = 90, one = true, g = 4, lodged = true })
	check(free < -30, string.format("in nothing: it falls (%.2f, x %.2f)", free, fp[#fp].X))
	-- (what the line's start calls hanging: Freefall and not falling for 0.03 s)
	clearRig()
	local tr = E.trajectory
	local hum, hrp = E.char.hum, E.char.hrp
	local get, v0 = hum.GetState, hrp.AssemblyLinearVelocity
	M.stateOf = nil
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	local s = hum:GetState()
	check(s == Enum.HumanoidStateType.Freefall, "in the air (" .. tostring(s) .. ")")
	hrp.AssemblyLinearVelocity = Vector3.zero
	tr.hang = 0
	for _ = 1, 4 do tr:noteFrame(1 / 240, 1) end
	check(not tr:start(false).lodged, "4 frames of 240: the top of a jump, no lodge")
	for _ = 1, 4 do tr:noteFrame(1 / 240, 1) end
	check(tr:start(false).lodged, "8 frames: hanging")
	hrp.AssemblyLinearVelocity = Vector3.new(0, -5, 0)
	tr:noteFrame(1 / 240, 1)
	check(not tr:start(false).lodged, "falling again: no longer")
	hrp.AssemblyLinearVelocity = v0
	-- (paused: from the frames recorded before the one shown)
	local ch, tl, fr = E.char, E.tl, E.frame
	local vy = {}
	local lin, cfa = ch.linAt, ch.cframeAt
	ch.linAt = function(_, _, n) return Vector3.new(0, vy[n], 0) end
	ch.cframeAt = function() return CFrame.new(0, Y, 0) end
	E.tl = { count = function() return #vy end, getList = function() return nil end,
		get = function(_, k) return k == "State" and Enum.HumanoidStateType.Freefall.Value or 1 / 240 end }
	local function at(list) vy = list; E.frame = #list return tr:start(true).lodged end
	local still, top = {}, {}
	for i = 1, 12 do still[i] = 0; top[i] = (6 - i) * -0.82 * -1 end
	check(at(still) == true, "paused while it hung: a lodge")
	check(not at(top), "paused at the top of a jump: none")
	still[12] = -4
	check(not at(still), "paused as it comes free: none")
	ch.linAt, ch.cframeAt, E.tl, E.frame = lin, cfa, tl, fr
end
section("two walls that lean apart a little: it falls until they are close enough, then hangs (live 2.7 and 9.1 under)")
for _, c in ipairs({ { 1, -2.7 }, { 2, -9.1 } }) do
	near((run({ key = 90, tilt = c[1], turned = true })), c[2], 0.9, c[1] .. " degrees: " .. c[2])
end
section("an uplodge: a fall onto one wall leaning back, a key into it: it floats up (live speeds)")
do
	-- { turned from front-on, the lean in degrees, stud/s up }
	for _, c in ipairs({ { 90, 6, 3 }, { 90, 7, 9 }, { 90, 8, 14 }, { 90, 10, 16 }, { 90, 5, -6 }, { 0, 4, 15 }, { 0, 5, 16 }, { 0, 10, 16 } }) do
		local _, pts = run({ key = 90, a = c[1], tilt = c[2], one = true })
		local n = #pts
		near((pts[n].Y - pts[n - 12].Y) / (pts.t[n] - pts.t[n - 12]), c[3], 1.8, (c[1] == 90 and "side-on" or "front-on") .. ", " .. c[2] .. " degrees: " .. c[3] .. " stud/s")
	end
	check(run({ key = 90, a = 90, tilt = 2, one = true }) < -45, "2 degrees side-on: it falls past")
	-- (diagonal keys: the key's way raised onto the wall, the whole speed 16: live 45 degrees 15.5 up, 20 degrees 13.3 up)
	for _, c in ipairs({ { 45, 15.4 }, { 20, 14.2 } }) do
		local _, pts = run({ key = c[1], tilt = 10, one = true, turned = true })
		local n = #pts
		near((pts[n].Y - pts[n - 12].Y) / (pts.t[n] - pts.t[n - 12]), c[2], 1.2, "the key " .. c[1] .. " degrees round: " .. c[2] .. " up")
	end
	local dy, pts = run({ tilt = 10, one = true, key = 90, off = 0.5 })
	near(pts[#pts].Y, pts[#pts - 8].Y, 0.15, "the key let go: it stands on the wall")
end
clearRig()
finish()
