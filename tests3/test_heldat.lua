-- ================================================================================================
-- The keys held at a frame (Inputs:heldAt: NohBoard going back, the Inspector while paused, Test going back)
-- on a long run: the same set as replaying every key event from frame 1, after any change to the run, and
-- without replaying the whole run on every call. (headless)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local Timeline = __T3("engine/timeline")
local inputs = E.plugins.byName.inputs
local SCROLL = 5000 -- (Inputs SCROLL_LIMIT: scroll events are never held)

local function reference(tl, upTo, base)
	local set = {}
	if base then for id in pairs(base) do set[id] = true end end
	for i = 1, math.min(upTo, tl:count()) do
		local ev = tl:getList("Input", i)
		if ev then
			for k = 1, #ev do
				local e = ev[k]
				if e < SCROLL then
					if e > 0 then set[e] = true else set[-e] = nil end
				end
			end
		end
	end
	return set
end

local function sameSet(a, b)
	for k in pairs(a) do if not b[k] then return false end end
	for k in pairs(b) do if not a[k] then return false end end
	return true
end

local rng = Random.new(11)
local function addFrames(tl, count)
	for _ = 1, count do
		local i = tl:append()
		if rng:NextNumber() < 0.08 then
			local ev = {}
			for _ = 1, rng:NextInteger(1, 3) do
				local id = rng:NextInteger(1, 12)
				ev[#ev + 1] = rng:NextNumber() < 0.5 and id or -id
			end
			if rng:NextNumber() < 0.2 then ev[#ev + 1] = SCROLL + 5 end
			tl:setList("Input", i, ev)
		end
		tl:setFilled(i)
	end
end

local mismatches, checked = 0, 0
local function same(tl, f, base)
	local got = inputs:heldAt(tl, f, base)
	checked = checked + 1
	if not sameSet(got, reference(tl, f, base)) then
		mismatches = mismatches + 1
		if mismatches <= 5 then M.realPrint("  mismatch at frame " .. f) end
	end
	return got
end

section("the same keys as replaying every event from frame 1")
local tl = Timeline.newLike(E.tl)
addFrames(tl, 3000)
for f = 3000, 0, -1 do same(tl, f) end
for _ = 1, 2000 do same(tl, rng:NextInteger(-5, 3200)) end
same(tl, 1500, { [4] = true, [9] = true })
same(tl, 0, { [4] = true })
eq(mismatches, 0, "the same set (" .. checked .. " frames checked)")

section("a set handed out is the caller's own")
local a = inputs:heldAt(tl, 2000)
a[999] = true
check(not inputs:heldAt(tl, 2000)[999], "changing one doesn't change the next")
mismatches, checked = 0, 0

section("after the run changes")
-- the newest frame gets its events after it is visited
local i = tl:append()
same(tl, i)
tl:setList("Input", i, { 21 })
tl:setFilled(i)
check(same(tl, i)[21], "the newest frame's events count")
-- the same when the newest frame is on a checkpoint (every 64th frame)
while (tl:count() + 1) % 64 ~= 0 do addFrames(tl, 1) end
local edge = tl:append()
same(tl, edge)
tl:setList("Input", edge, { 23 })
tl:setFilled(edge)
check(same(tl, edge)[23], "the newest frame's events count on a checkpoint frame too")
addFrames(tl, 700)
for f = tl:count(), 1, -13 do same(tl, f) end
-- remembered, then cut and recorded again with other keys
same(tl, 3500)
tl:cut(1000)
for _ = 1, 2600 do
	local k = tl:append()
	if k == 1100 then tl:setList("Input", k, { 12 }) end
	if k == 1200 then tl:setList("Input", k, { -12 }) end
	tl:setFilled(k)
end
check(same(tl, 1150)[12], "a key recorded after the cut is held")
check(not same(tl, 3500)[12], "and let go")
for f = 1, tl:count(), 17 do same(tl, f) end
local other = Timeline.newLike(E.tl)
addFrames(other, 500)
for f = 500, 1, -1 do same(other, f) end
for f = 1, 500, 3 do same(tl, f) end
eq(mismatches, 0, "the same set (" .. checked .. " frames checked)")

section("going back on a long run doesn't replay the whole run every time")
local long = Timeline.newLike(E.tl)
addFrames(long, 60000)
local reads = 0
local realGetList = long.getList
long.getList = function(self, name, k) if name == "Input" then reads = reads + 1 end; return realGetList(self, name, k) end
inputs:heldAt(long, 59999)
reads = 0
for f = 59000, 58000, -1 do inputs:heldAt(long, f) end
check(reads < 200000, "1000 frames going back read " .. reads .. " frames' events (from frame 1 each time: ~58 million)")
reads = 0
for _ = 1, 100 do inputs:heldAt(long, rng:NextInteger(1, 60000)) end
check(reads < 20000, "100 frames anywhere read " .. reads .. " frames' events")
long.getList = nil
mismatches, checked = 0, 0
for _ = 1, 300 do same(long, rng:NextInteger(1, 60000)) end
eq(mismatches, 0, "still the same set")

check(#errorsInLogs() == 0, "no errors")
finish()
