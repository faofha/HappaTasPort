-- ================================================================================================
-- TASpectrum: the EToH kit's Swing and Vine (world/kit/mountables.lua).
-- Found live (EToH kit 6.1.3 test place, 2026-12-06): the ride is the kit's script (Mountables.Swing / Vine): the
-- handle (a Vine: a copy of its RopeBar) welded above the root, PlatformStand (Swing only), a jump-off listener on
-- the kit's JumpButton.JumpEvent, a "busy" flag until the end of a cooldown (task.delay), where a Swing's handle
-- goes back on its rest place. Going back in Create lost the ride (unpausing in a ride that had ended dropped the
-- character) or kept it over frames from before it. Now recording keeps which one each frame rides (column
-- "Mount"); unpausing on a riding frame starts the kit's mount there; a frame off it (or Test) ends a ride the
-- kit's way with the cooldown cleared; Test starts / ends rides on the recorded frames; the end of an older
-- cooldown during a ride is undone.
-- ================================================================================================
-- (the executor's upvalue reader / writer: Real / sUNC debug.getupvalues, getupvalue, setupvalue. The stand-in
-- kit scripts below say what their functions' upvalues are: the CLI can't read a closure's upvalues)
local UP = {}
getupvalues = function(f) local d = UP[f] return d and d.get() or {} end
getupvalue = function(f, i) return getupvalues(f)[i] end
setupvalue = function(f, i, v) local d = UP[f] if d and d.set then d.set(i, v) end end

local cp = Instance.new("Folder"); cp.Name = "ClientParts"; cp.Parent = workspace
local function part(name, cf, size, parent)
	local p = Instance.new("Part"); p.Name = name; p.Anchored = true; p.CanCollide = false
	p.Size = size or Vector3.new(1, 1, 1); p.CFrame = cf; p.Parent = parent
	return p
end

-- a Swing: Top at (0, 20, 0) (its hinge point), Handle hanging 14 studs below it
local swing = Instance.new("Model"); swing.Name = "Swing"
local top = part("Top", CFrame.new(0, 20, 0), Vector3.new(2, 1, 2), swing)
local sa = Instance.new("Attachment"); sa.Name = "SwingAttachment"; sa.Parent = top
local handle = part("Handle", CFrame.new(0, 6, 0), Vector3.new(4, 0.5, 0.5), swing)
handle.Anchored = false
swing.Parent = cp
local SWING_C, SWING_R, SWING_LIFT = Vector3.new(0, 20, 0), 14, 2.25

-- a Vine: its rope from AttachmentPart (60, 15.5, 0), 8 long; the bar you grab (VinePart) and the RopeBar
local vineM = Instance.new("Model"); vineM.Name = "Vine"
local vinePart = part("VinePart", CFrame.new(60, 7.5, 0), Vector3.new(14, 0.5, 0.5), vineM)
local ap = part("AttachmentPart", CFrame.new(60, 15.5, 0), Vector3.new(2, 2, 2), vineM)
local va = Instance.new("Attachment"); va.Name = "VineAttachment"; va.Parent = ap
local vc = Instance.new("RopeConstraint"); vc.Name = "VineConstraint"; vc.Length = 8; vc.Parent = vineM
local ropeBar = part("RopeBar", CFrame.new(), Vector3.new(4, 0.4, 0.4), nil)
vineM.Parent = cp
local VINE_C, VINE_R, VINE_LIFT = Vector3.new(60, 15.5, 0), 8, 2.2 -- (the RopeBar is 0.4 high)

-- the kit's shared library (a2): Character.carryPart and JumpButton.JumpEvent
local jumpEvent = { Event = M.newSignal("JumpEvent") }
local log = {}
local function count(word) local n = 0 for _, w in ipairs(log) do if w == word then n = n + 1 end end return n end
local lib = { Character = {}, JumpButton = { JumpEvent = jumpEvent } }
function lib.Character.carryPart(on, p, root)
	if on then
		p.CFrame = root.CFrame + root.CFrame.UpVector * (p.Size.Y / 2 + 2)
		local w = Instance.new("WeldConstraint"); w.Part0 = root; w.Part1 = p; w.Parent = root
	else
		for _, w in ipairs(root:GetChildren()) do if w.ClassName == "WeldConstraint" and w.Part1 == p then w:Destroy() end end
	end
end

-- the kit's Swing (Mountables.Swing, shortened: the same steps and upvalues in the same order)
local function runSwing(model)
	local Handle, Top = model.Handle, model.Top
	local S = { busy = false }
	local mountedCOs = {}
	local weld = Instance.new("WeldConstraint"); weld.Part0 = Top; weld.Part1 = Handle; weld.Parent = Top
	local rest = Top.CFrame:ToObjectSpace(Handle.CFrame)
	local mount
	mount = function(a1, a2_2)
		if S.busy then return end
		local hum = a1.Parent:FindFirstChildOfClass("Humanoid")
		S.busy = true
		mountedCOs[a1] = mountedCOs[a1] or {}
		mountedCOs[a1][model] = "Swing"
		weld.Enabled = false
		Handle.AssemblyLinearVelocity = a1.AssemblyLinearVelocity
		a1.AssemblyLinearVelocity = Vector3.zero
		a1.CFrame = Handle.CFrame - Handle.CFrame.UpVector * (a1.Size.Y / 2)
		hum.PlatformStand = true
		lib.Character.carryPart(true, Handle, a1)
		log[#log + 1] = "swing mount"
		local conn
		local function dismount()
			conn:Disconnect()
			lib.Character.carryPart(false, Handle, a1)
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			mountedCOs[a1][model] = nil
			log[#log + 1] = "swing dismount"
			task.delay(1, function()
				S.busy = false
				Handle.CFrame = Top.CFrame * rest
				weld.Enabled = true
				log[#log + 1] = "swing reset"
			end)
		end
		UP[dismount] = { get = function() return { a1, Handle, hum, lib, mountedCOs, model, S.busy, Top, rest, weld } end }
		local listener = function(j) if j then dismount() end end
		UP[listener] = { get = function() return { dismount } end }
		conn = jumpEvent.Event:Connect(listener)
	end
	UP[mount] = { get = function() return { Handle, S.busy, lib, mountedCOs, model, weld, Top, rest } end,
		set = function(i, v) if i == 2 then S.busy = v end end }
	local touched = function(p)
		local root = p.Parent and p.Parent:FindFirstChild("HumanoidRootPart")
		if root then mount(root, true) end
	end
	UP[touched] = { get = function() return { lib, Handle, {}, mount } end }
	Handle.Touched:Connect(touched)
	return S, touched, weld
end

-- the kit's Vine (Mountables.Vine, shortened)
local function runVine(model, RopeBar)
	local VinePart = model.VinePart
	local S = { busy = false, fade = nil }
	local mountedCOs = {}
	local ride
	ride = function(a1, a2_2)
		if S.busy then return end
		local hum = a1.Parent:FindFirstChildOfClass("Humanoid")
		S.busy = true
		mountedCOs[a1] = mountedCOs[a1] or {}
		mountedCOs[a1][model] = "Vine"
		if S.fade then S.fade:Cancel() end
		VinePart.Transparency = 1
		local bar = RopeBar:Clone(); bar.Anchored = false; bar.Parent = model
		lib.Character.carryPart(true, bar, a1)
		log[#log + 1] = "vine ride"
		local conn
		local function dismount()
			conn:Disconnect()
			lib.Character.carryPart(false, bar, a1)
			bar:Destroy()
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
			mountedCOs[a1][model] = nil
			log[#log + 1] = "vine dismount"
			task.delay(1, function()
				-- (the kit's tween back to its look: 0.5 s)
				local fade = { cancelled = false }
				function fade.Cancel(f) f.cancelled = true end
				S.fade = fade
				task.delay(0.5, function() if not fade.cancelled then VinePart.Transparency = 0 end end)
				S.busy = false
				log[#log + 1] = "vine reset"
			end)
		end
		UP[dismount] = { get = function() return { a1, hum, lib, bar, mountedCOs, model, S.busy } end }
		local listener = function(j) if j then dismount() end end
		UP[listener] = { get = function() return { dismount } end }
		conn = jumpEvent.Event:Connect(listener)
	end
	UP[ride] = { get = function() return { VinePart, S.busy, mountedCOs, model, lib, S.fade, RopeBar } end,
		set = function(i, v) if i == 2 then S.busy = v end end }
	local touched = function(p)
		local root = p.Parent and p.Parent:FindFirstChild("HumanoidRootPart")
		if root then ride(root, true) end
	end
	UP[touched] = { get = function() return { lib, VinePart, {}, ride } end }
	VinePart.Touched:Connect(touched)
	return S, touched
end

local SW, swingTouch, swingWeld = runSwing(swing)
local VN, vineTouch = runVine(vineM, ropeBar)

check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local tl = E.tl
local hrp, hum = E.char.hrp, E.char.hum
local MO = __T3("world/kit/mountables")
local mp = E.mountables
local PS = Enum.HumanoidStateType.PlatformStanding
E.settings:set("syncClientObjects", 0) -- (as dzr plays: client object sync would put some properties back itself)

local function find(kind) for _, o in ipairs(mp:objects()) do if o.kind == kind then return o end end end
local sw, vn = find("swing"), find("vine")
check(sw ~= nil and vn ~= nil, "both found in ClientParts")
check(sw and sw.mount ~= nil and sw.flag == 2, "the Swing's mount and its busy flag (upvalue 2)")
check(vn and vn.mount ~= nil, "the Vine's ride")
local function live(o) return mp:live(o) end

-- hang on the swing at angle a (the handle on its circle, the root under it), moving along the circle
local function hangSwing(a)
	local h = SWING_C + Vector3.new(0, -math.cos(a), math.sin(a)) * SWING_R
	hrp.CFrame = CFrame.new(h - Vector3.new(0, SWING_LIFT, 0))
	hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 10)
	hum:ChangeState(PS)
end
local function hangVine(a)
	local h = VINE_C + Vector3.new(0, -math.cos(a), math.sin(a)) * VINE_R
	hrp.CFrame = CFrame.new(h - Vector3.new(0, VINE_LIFT, 0))
	hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 6)
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
end

-- a run: 10 frames standing, the swing's touch, 40 frames on it, the jump off, 10 frames, the vine's touch, 40
-- frames on it, the jump off, 10 frames
E.modes:request("create"); M.steps(2)
hrp.CFrame = CFrame.new(0, 4, -10)
E.modes:request("unpause")
M.steps(10)
swingTouch(hrp)
check(live(sw), "the kit's ride started on the touch")
local swStart = tl:count() + 1
for k = 1, 40 do hangSwing(-0.5 + k * 0.02); M.step(1 / 60) end
local swEnd = tl:count()
jumpEvent.Event:Fire(true)
check(not live(sw), "jumped off")
hrp.CFrame = CFrame.new(30, 4, 0); hrp.AssemblyLinearVelocity = Vector3.zero
M.steps(10)
vineTouch(hrp)
check(live(vn), "the vine's ride started on the touch")
local vnStart = tl:count() + 1
for k = 1, 40 do hangVine(-0.4 + k * 0.02); M.step(1 / 60) end
local vnEnd = tl:count()
jumpEvent.Event:Fire(true)
hrp.CFrame = CFrame.new(90, 4, 0); hrp.AssemblyLinearVelocity = Vector3.zero
M.steps(10)
E.modes:request("pause"); M.steps(2)
M.steps(80) -- (the cooldowns end)
local n = tl:count()

section("which frames ride what (recorded)")
local swMid, vnMid = swStart + 20, vnStart + 20
eq(tl:getList("Mount", swMid), swing:GetFullName(), "a swing frame keeps the swing's path")
eq(tl:getList("Mount", vnMid), vineM:GetFullName(), "a vine frame keeps the vine's path")
check(mp:ridingAt(tl, 5) == nil, "a frame before: nothing")
check(mp:ridingAt(tl, swMid) == sw, "in the swing ride: the swing")
check(mp:ridingAt(tl, vnMid) == vn, "in the vine ride (state Freefall): the vine")
check(mp:ridingAt(tl, swEnd + 5) == nil, "between the rides: nothing")
check(mp:ridingAt(tl, n) == nil, "after: nothing")
check(tl.meta.mounts == true, "the run says it has the column")

section("a run from before the column: a swing frame found from its state and the circle")
do
	local saved = {}
	for i = 1, n do saved[i] = tl:getList("Mount", i); tl:setList("Mount", i, nil) end
	tl.meta.mounts = nil
	check(mp:ridingAt(tl, swMid) == sw, "PlatformStanding on the swing's circle: the swing")
	check(mp:ridingAt(tl, vnMid) == nil, "a vine frame can't be told (Freefall): nothing")
	check(mp:ridingAt(tl, 5) == nil, "standing: nothing")
	for i = 1, n do tl:setList("Mount", i, saved[i]) end
	tl.meta.mounts = true
	local cf = CFrame.new(SWING_C + Vector3.new(0, -SWING_R, 0) - Vector3.new(0, SWING_LIFT, 0))
	check(MO.offBy(sw, cf) ~= nil and MO.offBy(sw, cf) < 0.01, "on the circle: fits")
	check(MO.offBy(sw, cf + Vector3.new(0, 2, 0)) == nil, "2 studs inside the circle: doesn't")
	check(MO.offBy(sw, cf - Vector3.new(0, 2, 0)) == nil, "2 studs outside: doesn't")
end

section("unpausing in the middle of a swing ride that already ended")
E.modes:seek(swMid); M.steps(2)
check(not live(sw), "paused there: no ride going")
local mounts = count("swing mount")
E.modes:request("unpause"); M.step(1 / 60)
check(live(sw), "unpausing started the kit's ride again")
eq(count("swing mount"), mounts + 1, "through the kit's own mount")
local want = E.char:cframeAt(tl, swMid)
check((hrp.Position - want.Position).Magnitude < 0.5, "the root on the frame's place (" .. tostring(hrp.Position) .. ")")
check(SW.busy, "busy")

section("jumping off, then back into the ride inside its cooldown")
E.modes:request("pause"); M.steps(2)
E.modes:seek(swMid); M.steps(2)
E.modes:request("unpause"); M.step(1 / 60)
check(live(sw), "riding")
check((hrp.AssemblyLinearVelocity - E.char:linAt(tl, swMid)).Magnitude < 0.01, "at the frame's speed (the kit's mount had stopped the root)")
jumpEvent.Event:Fire(true)
M.steps(2)
check(not live(sw) and SW.busy, "jumped off: the kit's cooldown is on")
E.modes:request("pause"); M.steps(2)
E.modes:seek(swMid - 5); M.steps(2)
E.modes:request("unpause"); M.step(1 / 60)
check(live(sw), "unpausing in the ride started it anyway")

section("going back before the grab ends the ride the kit's way")
E.modes:request("pause"); M.steps(2)
check(live(sw), "paused on a riding frame: the ride stays")
local dis = count("swing dismount")
E.modes:seek(5); M.steps(2)
check(not live(sw), "paused before the grab: no ride")
eq(count("swing dismount"), dis + 1, "through the kit's jump-off listener")
check(not hum.PlatformStand, "PlatformStand off")
check(SW.busy == false, "no cooldown (the ride never happened at this time)")
check((handle.Position - Vector3.new(0, 6, 0)).Magnitude < 0.01 and swingWeld.Enabled, "the handle back on its rest place, held")

section("grabbing again at once: the old cooldown's end is undone")
E.modes:request("unpause"); M.steps(2)
swingTouch(hrp)
check(live(sw), "grabbed again inside the old cooldown")
local resets = count("swing reset")
local atRest, held, k = 0, 0, 0
local REST = Vector3.new(0, 6, 0)
while count("swing reset") == resets and k < 120 do
	k = k + 1
	hangSwing(0.5 + k * 0.004) -- (away from the bottom of the circle, where the rest place is)
	handle.CFrame = hrp.CFrame + Vector3.new(0, SWING_LIFT, 0)
	M.step(1 / 60)
end
eq(count("swing reset"), resets + 1, "the old cooldown ended during the ride")
-- (the next frame: no one moves the handle now; it must not stay on its rest place)
M.step(1 / 60)
check((handle.Position - REST).Magnitude > 1, "the handle put back where it was (" .. tostring(handle.Position) .. ")")
check(not swingWeld.Enabled, "not held at its rest place")
check(live(sw), "the ride goes on")
check(SW.busy, "busy again (no second grab)")
jumpEvent.Event:Fire(true)
E.modes:request("pause"); M.steps(80)

section("the vine: back before the grab, unpause in its ride")
-- (the run was cut by the swing tests: a vine ride recorded again)
E.modes:seek(5); M.steps(2)
E.modes:request("unpause"); M.steps(5)
vineTouch(hrp)
local v2Start = tl:count() + 1
for k = 1, 40 do hangVine(-0.4 + k * 0.02); M.step(1 / 60) end
E.modes:request("pause"); M.steps(2)
check(live(vn), "a vine ride going")
eq(vinePart.Transparency, 1, "its bar hidden while ridden")
local vdis = count("vine dismount")
E.modes:seek(5); M.steps(2)
check(not live(vn), "paused before the grab: no ride")
eq(count("vine dismount"), vdis + 1, "the kit's way")
eq(vinePart.Transparency, 0, "its bar shown again")
check(VN.busy == false, "no cooldown")
local vMid = v2Start + 20
E.modes:seek(vMid); M.steps(2)
local rides = count("vine ride")
E.modes:request("unpause"); M.step(1 / 60)
check(live(vn), "unpausing in its ride started it again")
eq(count("vine ride"), rides + 1, "through the kit's ride")
for k = 1, 120 do hangVine(0.4 + k * 0.002); M.step(1 / 60) end
check(count("vine reset") >= 1, "(the old cooldown ended during the ride)")
check(VN.busy, "busy again")
eq(vinePart.Transparency, 1, "the bar stayed hidden (its fade back in stopped)")
-- the jump off (in Test nothing fires the kit's JumpEvent: only HappaTAS can end that ride), 15 frames after it
jumpEvent.Event:Fire(true)
hrp.CFrame = CFrame.new(90, 4, 0); hrp.AssemblyLinearVelocity = Vector3.zero
M.steps(15)
E.modes:request("pause"); M.steps(2)

section("Test starts and ends rides on the recorded frames")
E.modes:seek(5); M.steps(2)
check(not live(vn) and not live(sw), "nothing going")
E.modes:request("test")
local liveIn, liveOut, early, disAtStart, afterRide = 0, 0, false, nil, 0
for k = 1, 400 do
	M.step(1 / 60)
	if E.mode ~= 3 then break end
	local f = E.frame
	-- (the kit's own touch 2 frames before the recorded grab)
	if not early and f == v2Start - 2 then early = true; vineTouch(hrp); disAtStart = count("vine dismount") end
	if f == v2Start + 5 and disAtStart then
		check(live(vn) and count("vine dismount") == disAtStart, "the kit grabbing 2 frames early: its ride kept, not ended and started again")
		disAtStart = nil
	end
	if f >= 1 and f <= tl:count() then
		local r = tl:getList("Mount", f)
		if r then if live(vn) then liveIn = liveIn + 1 end
		elseif f > v2Start + 2 then
			afterRide = afterRide + 1
			if live(vn) and not tl:getList("Mount", f + 1) then liveOut = liveOut + 1 end
		end
	end
end
check(liveIn > 30, "the vine ridden on its frames (" .. liveIn .. ")")
eq(liveOut, 0, "and not after them")
check(afterRide > 5, "(frames after the ride were played: " .. afterRide .. ")")
E.modes:request("idle"); M.steps(3)
check(not live(vn) and not live(sw), "the run ends off the vine: nothing going")

section("a frame without a ride looks at the root's welds once a hook, not once an object")
do
	-- (a tower had 6 vines: each hook went through the root's children once for each of them)
	E.modes:request("create"); M.steps(2)
	hrp.CFrame = CFrame.new(90, 4, 0)
	E.modes:request("unpause"); M.steps(3)
	local log = {}
	M.readLog = log
	M.steps(10)
	M.readLog = nil
	local looks = 0
	for _, r in ipairs(log) do if r == "Part.GetChildren" then looks = looks + 1 end end
	check(looks <= 30, "at most once a hook (3 a frame): " .. looks .. " in 10 frames")
	E.modes:request("idle"); M.steps(3)
end

finish()
