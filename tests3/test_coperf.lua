-- ================================================================================================
-- TASpectrum, client objects in a big world (a tower with ~5000 client objects in ~50000 parts): one change
-- listener per part, no recorder tables for parts that never move, the visibility test without an engine
-- call per part (the camera projection in Lua, the same answer as WorldToViewportPoint), and far parts that
-- can't have come into reach skipped until the character could have reached them
-- ================================================================================================
check(boot(3), "boots")
getgenv().__TASpectrum_T.engine.settings:set("syncClientObjects", 0)
local Registry = __T3("world/co/registry")
local Recorder = __T3("world/co/recorder")

local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = workspace
	return f
end
local function part(name, parent, pos, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size or Vector3.new(4, 1, 4)
	p.CFrame = CFrame.new(pos or Vector3.zero)
	p.Parent = parent
	return p
end
local function waitReady(R)
	local g = 0
	while not R:isReady() and g < 600 do M.step(1 / 60); g = g + 1 end
	return R:isReady()
end
local PROPS = { "Transparency", "CanCollide", "Color", "Size", "Material", "Anchored", "CFrame" }
local function propListeners(p)
	local n = 0
	for _, k in ipairs(PROPS) do n = n + #p:GetPropertyChangedSignal(k)._conns end
	return n
end
local function count(fn, what)
	local log = {}
	M.readLog = log
	fn()
	M.readLog = nil
	local n = 0
	for _, r in ipairs(log) do if r == what then n = n + 1 end end
	return n
end

section("one change listener per registered part")
do
	local f = folder("ClientObjects")
	local a = part("A", f)
	local R = Registry.new()
	R:enable()
	check(waitReady(R), "ready")
	eq(#a.Changed._conns, 1, "one Changed listener")
	eq(propListeners(a), 0, "no property listeners")
	local s = R.S[R.ids[a]]
	s.pd, s.vd = false, false
	a.Color = Color3.new(1, 0, 0)
	check(s.pd and s.vd, "a recorded property marks the part")
	s.pd, s.vd = false, false
	a.Name = "A"
	check(not s.pd, "another property doesn't")
	a.Anchored = false
	eq(s.an, false, "Anchored is kept in s.an")
	R:disable()
	eq(#a.Changed._conns, 0, "disable removes it")
	f:Destroy()
end

section("parts that never move have no recorder tables")
do
	local f = folder("ClientObjects")
	local a = part("A", f)
	local R = Registry.new()
	R:enable()
	check(waitReady(R), "ready")
	local s = R.S[R.ids[a]]
	eq(s.kp, nil, "no key pose table")
	eq(s.pv, nil, "no property table")
	eq(s.fit, nil, "no clock tables")
	eq(s.hcf, nil, "no pose ring")
	eq(s.rc, nil, "no start components (read from the start CFrame when needed)")
	check(s.cp == s.rv, "the current properties share the start ones until one changes")
	R:disable()
	f:Destroy()
end

-- ------------------------------------------------------------------------------------------------ visibility
-- (V2's test, word for word, with the engine's projection)
local function refVisible(R, part, ppos, cam, strict)
	local rad = part.Size.Magnitude * 0.5
	local pos = part.Position
	local d2 = (pos - ppos).Magnitude ^ 2
	local maxR = R.RADIUS + rad
	if d2 > maxR * maxR then return false end
	if strict then
		if d2 <= 625 then return true end
		local sp, onScreen = cam:WorldToViewportPoint(pos)
		return onScreen and sp.Z > 0
	end
	local d = math.sqrt(d2)
	if d - rad <= R.ALWAYS then return true end
	local camPos = cam.CFrame.Position
	if (pos - camPos).Magnitude <= rad * 1.2 + 6 then return true end
	local sp = cam:WorldToViewportPoint(pos)
	if sp.Z <= 0 then return false end
	local vp = cam.ViewportSize
	local tanHalf = math.max(0.01, math.tan(math.rad(cam.FieldOfView) * 0.5))
	local rpx = rad * vp.Y / (2 * tanHalf * sp.Z)
	local mx, my = vp.X * 0.25 + rpx, vp.Y * 0.25 + rpx
	return sp.X >= -mx and sp.X <= vp.X + mx and sp.Y >= -my and sp.Y <= vp.Y + my
end

local function newRec(R, strict)
	local co = { settings = { on = function(_, k) return k == "frustumCullingCO" and strict end }, dataVersion = 0 }
	return Recorder.new(R, co)
end

section("visibility: the same answer as the engine's projection, without its call")
do
	local cam = workspace.CurrentCamera
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 10, 0), Vector3.new(30, 5, -100))
	local f = folder("ClientObjects")
	local list = {}
	local rnd = Random.new(7)
	for i = 1, 400 do
		local pos = Vector3.new(rnd:NextNumber(-400, 400), rnd:NextNumber(-60, 80), rnd:NextNumber(-450, 200))
		list[i] = part("P" .. i, f, pos, Vector3.new(rnd:NextNumber(0.5, 12), 1, rnd:NextNumber(0.5, 12)))
	end
	local R = Registry.new()
	R:enable()
	check(waitReady(R), "ready")
	local ppos = Vector3.new(2, 5, -3)
	for _, strict in ipairs({ false, true }) do
		local rec = newRec(R, strict)
		local calls = count(function() rec:updateVisibility(ppos, true) end, "Camera.WorldToViewportPoint")
		local wrong, vis = 0, 0
		for _, p in ipairs(list) do
			local want = refVisible(R, p, ppos, cam, strict)
			local got = R.actPos[R.ids[p]] ~= nil
			if want then vis = vis + 1 end
			if want ~= got then wrong = wrong + 1 end
		end
		local tag = strict and "Frustum Culling CO" or "normal"
		check(vis > 20 and vis < 380, tag .. ": a mix of visible and hidden parts (" .. vis .. ")")
		eq(wrong, 0, tag .. ": every part as the engine's projection says")
		eq(calls, 0, tag .. ": no WorldToViewportPoint call")
	end
	R:disable()
	f:Destroy()
end

section("visibility: far still parts are skipped until the character could reach them")
do
	local f = folder("ClientObjects")
	local far = {}
	for i = 1, 300 do far[i] = part("Far" .. i, f, Vector3.new(2000 + i, 0, 0)) end
	local near = part("Near", f, Vector3.new(0, 0, -10))
	local R = Registry.new()
	R:enable()
	check(waitReady(R), "ready")
	local rec = newRec(R, false)
	local ppos = Vector3.zero
	rec:updateVisibility(ppos, true)
	local n = #R.plist
	local function pass() for _ = 1, rec.VIS_EVERY do rec:updateVisibility(ppos, false) end end
	pass()
	local reads = count(pass, "Part.Position")
	check(reads < 40, "a full round reads few positions (" .. reads .. " for " .. n .. " parts)")
	check(R.actPos[R.ids[near]] ~= nil, "the near part is still checked")
	-- a far part a script moves next to the character
	far[5].CFrame = CFrame.new(0, 0, -20)
	pass()
	check(R.actPos[R.ids[far[5]]] ~= nil, "a far part moved by a script is checked again")
	-- the character walks towards them
	for x = 0, 2000, 100 do ppos = Vector3.new(x, 0, 0); pass() end
	pass()
	check(R.actPos[R.ids[far[1]]] ~= nil, "parts come into reach as the character gets there")
	-- a far part that isn't anchored (physics) is never skipped
	local loose = part("Loose", f, Vector3.new(-3000, 0, 0))
	loose.Anchored = false
	M.step(1 / 60)
	ppos = Vector3.zero
	pass(); pass()
	local looseReads = count(pass, "Part.Position")
	check(looseReads >= 1, "a loose far part is read every round")
	-- every few rounds a skipped part is read anyway (a part moved without a change event)
	local again = 0
	for _ = 1, 8 do again = again + count(pass, "Part.Position") end
	check(again > 300, "skipped parts are read again within a few rounds (" .. again .. ")")
	R:disable()
	f:Destroy()
end

finish()
