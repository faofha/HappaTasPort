-- ================================================================================================
-- TASpectrum 3.18: the trajectory and the kit's beat blocks (world/trajectory/beats): which group is solid at a time
-- ahead, worked out from the last switch seen (or from the kit objects' own beat while they drive the blocks); a block
-- is met at its real size even while it shows the smaller indicator; a block that stops being solid isn't (headless)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local Beats = __T3("world/trajectory/beats")
local TR = E.trajectory
local UP = Vector3.yAxis

-- the test place's group: 4 blocks 4 x 4 x 4 in a row along X, Interval 1, an indicator (3 x 3 x 3) the last 0.5 s
local folder = Instance.new("Folder"); folder.Name = "BeatBlockGroup"; folder.Parent = workspace
local cfg = Instance.new("Configuration"); cfg.Name = "BeatBlockConfiguration"
for k, v in pairs({ Interval = 1, IndicatorInterval = 0.5, Indicator = true, IndicatorSize = Vector3.new(3, 3, 3),
	OffTransparency = 0.7, OnTransparency = 0, OffCanCollide = false, OnCanCollide = true, OnCanTouch = true, OffCanTouch = false,
	MaterialIndicator = Enum.Material.SmoothPlastic, IndicatorScaleMultiplier = 1, ToggleChildren = false }) do cfg:SetAttribute(k, v) end
cfg.Parent = folder
local blocks = {}
for i = 1, 4 do
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size = tostring(i), true, Vector3.new(4, 4, 4)
	p.CFrame = CFrame.new(26 - (i - 1) * 5, 2.5, 90) * CFrame.Angles(0, math.rad(-90), 0)
	p.CanCollide, p.Transparency = false, 0.7
	p.Parent = folder
	blocks[i] = p
end
-- (the kit's loop: toggle(k), then the next group's indicator)
local function toggle(k)
	for i, p in ipairs(blocks) do
		p.Size, p.Material = Vector3.new(4, 4, 4), Enum.Material.Plastic
		p.CanCollide, p.Transparency = i == k, (i == k) and 0 or 0.7
	end
end
local function indicator(k)
	blocks[k].Size, blocks[k].Material = Vector3.new(3, 3, 3), Enum.Material.SmoothPlastic
end
local now = 100
local tracker = Beats.new(E, function() return now end)
M.steps(1)

section("before a switch is seen: the blocks as they are")
do
	local list = tracker:near(Vector3.new(20, 10, 90), 40)
	eq(#list, 1, "the group near")
	eq(list[1]:activeAt(0.8), nil, "no switch seen yet: not known")
	local w = TR:world({}, list)
	check(w.ray(Vector3.new(21, 10, 90), -UP * 20, 0.8) == nil, "so the blocks count as they are (group 2 not solid)")
	-- (the first switch seen is the anchor: from here the group works out the times ahead)
	toggle(1)
	M.steps(1)
end

section("which group is solid ahead")
do
	now = 100.3 -- (0.3 s after group 1 came on)
	local list = tracker:near(Vector3.new(20, 10, 90), 40)
	local g = list[1]
	eq(g:activeAt(0), 1, "now: group 1")
	eq(g:activeAt(0.6), 1, "0.6 s ahead (0.9 after the switch): still 1")
	eq(g:activeAt(0.8), 2, "0.8 s ahead: group 2")
	eq(g:activeAt(2.8), 4, "2.8 s ahead: group 4")
	eq(g:activeAt(3.8), 1, "3.8 s ahead: round again to 1")
end

section("the world: a block is solid only while its group is on")
do
	now = 100.3
	local w = TR:world({}, tracker:near(Vector3.new(20, 10, 90), 40))
	local over1, over2 = Vector3.new(26, 10, 90), Vector3.new(21, 10, 90)
	local down = -UP * 20
	local h = w.ray(over1, down, 0)
	check(h ~= nil and math.abs(h.pos.Y - 4.5) < 1e-6, "group 1 now: its top at 4.5 (" .. tostring(h and h.pos.Y) .. ")")
	check(w.ray(over1, down, 0.8) == nil, "group 1 0.8 s ahead: gone")
	check(w.ray(over2, down, 0) == nil, "group 2 now: not solid")
	local h2 = w.ray(over2, down, 0.8)
	check(h2 ~= nil and math.abs(h2.pos.Y - 4.5) < 1e-6, "group 2 0.8 s ahead: solid, top 4.5")
	check(h2 and h2.part == blocks[2], "the hit names the block")
	check(h2 and math.abs(h2.normal.Y - 1) < 1e-6, "its top's normal")
	-- (the next group shows the smaller indicator for the last half second: it is met at its real size)
	now = 100.7
	indicator(2)
	M.steps(1)
	local h3 = w.ray(over2, down, 0.5)
	check(h3 ~= nil and math.abs(h3.pos.Y - 4.5) < 1e-6, "the indicator (3 x 3 x 3) is met at its real 4 x 4 x 4 (" .. tostring(h3 and h3.pos.Y) .. ")")
	-- (a box cast sideways into group 2 at 0.8 s: its face at x = 23, the box 1 wide)
	now = 100.3
	local c = w.cast(CFrame.new(30, 2.5, 90), Vector3.new(1, 2, 1), Vector3.new(-10, 0, 0), 0.8)
	check(c ~= nil and math.abs(c.dist - 6.5) < 1e-6, "a box cast meets group 2's face at 23 (dist " .. tostring(c and c.dist) .. ")")
	check(c and math.abs(c.normal.X - 1) < 1e-6, "the face's normal " .. tostring(c and c.normal))
	local c0 = w.cast(CFrame.new(30, 2.5, 90), Vector3.new(1, 2, 1), Vector3.new(-10, 0, 0), 0)
	check(c0 ~= nil and math.abs(c0.dist - 1.5) < 1e-6, "now: group 1's face at 28 (dist " .. tostring(c0 and c0.dist) .. ")")
	-- (3.19: a wide box whose centre passes 3.8 beside the block, farther than the block's own reach, still clips it)
	local cw = w.cast(CFrame.new(30, 2.5, 93.8), Vector3.new(1, 2, 4), Vector3.new(-10, 0, 0), 0)
	check(cw ~= nil and math.abs(cw.dist - 1.5) < 1e-6, "a wide box clipping group 1's side meets its face (dist " .. tostring(cw and cw.dist) .. ")")
	check(w.near(Vector3.new(21, 5, 90), 0), "near the group: the predictor checks walls each step")
	-- (a start already inside a solid block: no hit, like Roblox's casts)
	check(w.ray(Vector3.new(26, 2.5, 90), -UP * 20, 0) == nil, "a ray from inside group 1's block doesn't hit it")
end

section("the line: standing on a block that turns off falls when it does")
do
	now = 100.3 -- (group 1 is on until 0.7 s ahead)
	blocks[2].Size, blocks[2].Material = Vector3.new(4, 4, 4), Enum.Material.Plastic
	local Sim = __T3("world/trajectory/sim")
	local w = TR:world({}, tracker:near(Vector3.new(26, 7.5, 90), 40))
	local st = { pos = Vector3.new(26, 7.5, 90), vel = Vector3.zero, onFloor = true, offTime = 0, jumping = false, ground = 3,
		box = Vector3.new(2, 2, 1), walkSpeed = 16, jumpSpeed = 50, maxSlope = 89, gravity = workspace.Gravity, cf = CFrame.new() }
	local pts = Sim.run(st, { move = Vector3.zero, jump = false }, w, { time = 1.2, every = 1 / 60 })
	local function yAt(tt)
		local bi, bd = 1, math.huge
		for k = 1, #pts do local d = math.abs(pts.t[k] - tt) if d < bd then bi, bd = k, d end end
		return pts[bi].Y
	end
	near(yAt(0.5), 7.5, 0.05, "0.5 s: still standing on it")
	check(yAt(1.1) < 6, string.format("1.1 s: fallen through (%.2f)", yAt(1.1)))
end

section("the kit objects driving the blocks: their beat, from the frame's TAS time")
do
	local cur = E.kitObjects.cur
	local on, t = cur.on, cur.t
	cur.on, cur.t = true, 2.3 -- (cycle 2: group 3, until 3.0)
	local g = tracker:near(Vector3.new(20, 10, 90), 40)[1]
	eq(g:activeAt(0), 3, "TAS time 2.3: group 3")
	eq(g:activeAt(0.8), 4, "0.8 s ahead: group 4")
	cur.on, cur.t = on, t
end

section("over a checked-empty floor a beat block in between is still met (3.19)")
do
	now = 100.3 -- (group 4 is on from 3.0 to 4.0 s ahead)
	local Sense = __T3("world/trajectory/sense")
	local floor = Instance.new("Part")
	floor.Name, floor.Anchored, floor.Size, floor.Position = "BeatFloor", true, Vector3.new(60, 1, 30), Vector3.new(15, 0, 90)
	floor.Parent = workspace
	local w = TR:world({}, tracker:near(Vector3.new(11, 6.5, 90), 40))
	-- (the floor under block 4 learnt while it isn't solid: the space checked leaves the beat blocks out)
	local h0 = w.ray(Vector3.new(11, 6.5, 90), -UP * 10, 0.3)
	check(h0 ~= nil and h0.part == floor, "group 4 off: the floor under it")
	-- (a fast fall: the sensor's rays reach from 5.7 past the block's top at 4.5 down to the floor at 0.5)
	local function sense(t) return Sense.floor(w, Vector3.new(11, 6.5, 90), CFrame.new(), Vector3.new(2, 2, 1), 1, true, -300, t, nil, 2, 3) end
	local on = sense(3.2)
	check(on.found and math.abs(on.y - 4.5) < 1e-6 and on.part == blocks[4], "group 4 on: the sensor meets its top (" .. tostring(on.y) .. ")")
	local off = sense(0.3)
	check(off.found and math.abs(off.y - 0.5) < 1e-6 and off.part == floor, "group 4 off: the floor (" .. tostring(off.y) .. ")")
	floor:Destroy()
end

section("far away: nothing")
do
	eq(#tracker:near(Vector3.new(500, 10, 500), 40), 0, "no group near")
end
folder:Destroy()
finish()
