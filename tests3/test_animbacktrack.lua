-- ================================================================================================
-- Scrubbing on a long run: the animation put back on a held frame (Animation:loadFrame with backtrack) is
-- the last one started at or before the frame. It must be the same as a plain scan back through the frames,
-- whatever order the frames are visited in and after the run changes (frames added, filled, cut, replaced),
-- and must not scan the whole run again on every frame. (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local Timeline = __T3("engine/timeline")
local anim = E.plugins.byName.animation

-- what loadFrame hands to the animation engine
local got
local realSet = anim.set
anim.set = function(self, data, anims, speed, timeDiff) got = { anims and anims[1], speed, timeDiff } end

-- the plain scan (the old code): last start at or before min(E.frame, count), stopping at an unfilled frame
local function reference(tl, i, unpausing)
	local backAnim, backSpeed
	local animTime = 0
	if E.frame > 2 then
		for k = math.min(E.frame, tl:count()), 1, -1 do
			if not tl:isFilled(k) then break end
			local anims = tl:getList("AnimList", k) or {}
			local speed = tl:get("AnimSpeed", k, 1)
			animTime = animTime + tl:get("FrameTime", k, 1) * speed
			if #anims > 0 then
				backAnim = anims[#anims]
				backSpeed = speed
				break
			end
		end
	end
	backSpeed = backSpeed or 1
	animTime = tl:getList("AnimTime", i) or animTime
	return { backAnim, (not unpausing) and 0 or backSpeed, animTime }
end

local rng = Random.new(7)
local function addFrames(tl, count, startChance, timeChance)
	for _ = 1, count do
		local i = tl:append()
		tl:set("FrameTime", i, 1, 1 / 60)
		tl:set("AnimSpeed", i, 1, rng:NextInteger(1, 3) * 0.5)
		if rng:NextNumber() < startChance then tl:setList("AnimList", i, { "a" .. i, "b" .. i }) end
		if rng:NextNumber() < timeChance then tl:setList("AnimTime", i, i * 0.01) end
		tl:setFilled(i)
	end
end

local mismatches, checked = 0, 0
local function same(tl, frame, i, unpausing)
	E.frame = frame
	got = nil
	local okL, errL = pcall(anim.loadFrame, anim, tl, i, unpausing, true)
	if not okL then M.realPrint("ERR " .. tostring(errL)) end
	local want = reference(tl, i, unpausing)
	checked = checked + 1
	local ok = got and got[1] == want[1] and got[2] == want[2] and math.abs((got[3] or 0) - (want[3] or 0)) < 1e-9
	if not ok then
		mismatches = mismatches + 1
		if mismatches <= 5 then
			M.realPrint(("  mismatch frame %d: got %s %s %s, want %s %s %s"):format(frame, tostring(got and got[1]), tostring(got and got[2]),
				tostring(got and got[3]), tostring(want[1]), tostring(want[2]), tostring(want[3])))
		end
	end
end

section("the same animation as a plain scan back, in any order")
local tl = Timeline.newLike(E.tl)
addFrames(tl, 3000, 0.002, 0.5)
for f = 3000, 1, -1 do same(tl, f, f, false) end
for f = 1, 3000 do same(tl, f, f, true) end
for _ = 1, 2000 do
	local f = rng:NextInteger(1, 3000)
	same(tl, f, f, rng:NextNumber() < 0.5)
end
same(tl, 2, 2, true)
same(tl, 5000, 3000, true)
eq(mismatches, 0, "the same as the scan (" .. checked .. " frames checked)")

section("after the run changes")
mismatches, checked = 0, 0
-- a frame appended but not filled yet stops the scan; filling it changes the answer
local i = tl:append()
tl:set("FrameTime", i, 1, 1 / 60)
tl:set("AnimSpeed", i, 1, 1)
same(tl, i, i, true)
same(tl, i - 1, i - 1, true)
tl:setList("AnimList", i, { "late" })
tl:setFilled(i)
same(tl, i, i, true)
eq(got and got[1], "late", "the frame filled after it was visited counts")
-- more frames
addFrames(tl, 500, 0.004, 0.3)
for f = tl:count(), 1, -7 do same(tl, f, f, true) end
-- cut back, then new frames with other animations in the same places
tl:cut(1500)
for f = 1500, 1400, -1 do same(tl, f, f, true) end
addFrames(tl, 800, 0.01, 0.2)
for f = tl:count(), 1, -3 do same(tl, f, f, true) end
-- a stretch remembered, then cut and recorded again with other animations inside it
same(tl, 2000, 2000, true)
local before = got and got[1]
tl:cut(1500)
for _ = 1, 600 do
	local k = tl:append()
	tl:set("FrameTime", k, 1, 1 / 60)
	tl:set("AnimSpeed", k, 1, 1)
	if k == 1700 then tl:setList("AnimList", k, { "after cut" }) end
	tl:setFilled(k)
end
same(tl, 1800, 1800, true)
eq(got and got[1], "after cut", "the animation recorded after the cut (was " .. tostring(before) .. ")")
-- a run with no animation at all, a run replaced by another one
local empty = Timeline.newLike(E.tl)
addFrames(empty, 400, 0, 0)
for f = 400, 1, -1 do same(empty, f, f, true) end
for f = 1, 400 do same(tl, f, f, false) end
eq(mismatches, 0, "the same as the scan (" .. checked .. " frames checked)")

section("scrubbing doesn't scan the whole run again every frame")
local long = Timeline.newLike(E.tl)
addFrames(long, 1, 1, 1)
addFrames(long, 60000, 0, 1)
local reads = 0
local realGetList = long.getList
long.getList = function(self, name, k) if name == "AnimList" then reads = reads + 1 end; return realGetList(self, name, k) end
for f = 60001, 59000, -1 do same(long, f, f, true) end
for f = 59000, 60001 do same(long, f, f, true) end
eq(mismatches, 0, "still the same as the scan")
reads = 0
E.frame = 59500
anim:loadFrame(long, 59500, true, true)
E.frame = 59499
anim:loadFrame(long, 59499, true, true)
check(reads < 50, "two frames back and forth read " .. reads .. " frames' animations (a full scan reads ~59500)")
-- scrubbing forward from a frame far from the last start: each frame looks only at itself
local fresh = Timeline.newLike(E.tl)
addFrames(fresh, 1, 1, 1)
addFrames(fresh, 6000, 0, 1)
local realFresh = fresh.getList
fresh.getList = function(self, name, k) if name == "AnimList" then reads = reads + 1 end; return realFresh(self, name, k) end
reads = 0
for f = 1000, 5000 do
	E.frame = f
	anim:loadFrame(fresh, f, true, true)
end
check(reads < 12000, "4000 frames forward read " .. reads .. " frames' animations (a scan on each frame reads millions)")
long.getList = nil

anim.set = realSet
for _, e in ipairs(errorsInLogs()) do M.realPrint("ERR " .. tostring(e)) end
check(#errorsInLogs() == 0, "no errors")
finish()
