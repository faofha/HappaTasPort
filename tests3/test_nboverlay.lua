-- ================================================================================================
-- TASpectrum, NohBoard: drawing (ui/nohboard/overlay). A rectangle key is one frame with its outline and
-- text; a key of another shape is cut into horizontal strips (exact for NohBoard's L-shaped Enter keys,
-- 2-pixel steps for slanted edges); a pressed key takes its Pressed colours and only changed keys are
-- written; Shift shows the shift text; the speed indicator is drawn as NohBoard draws it (MouseSpeedIndicatorDefinition
-- .Render: a ring and a centre dot in the inner colour, a 20-degree pointer and a dot on the ring towards the mouse's
-- way, coloured from inner to outer by how far the pointer reaches) from NohBoard's smoothed speed (MouseState: a
-- sample every 33 ms, the last 5 averaged) (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local Overlay = __T3("ui/nohboard/overlay")
local Layout = __T3("ui/nohboard/layout")

section("cutting shapes into strips")
local L = { { 60, 10 }, { 120, 10 }, { 120, 90 }, { 80, 90 }, { 80, 50 }, { 60, 50 } }
local s = Overlay.strips(L)
eq(#s, 2, "an L: two strips")
local area = 0
for _, r in ipairs(s) do area = area + r.w * r.h end
eq(area, 60 * 40 + 40 * 40, "exactly its area")
local tri = Overlay.strips({ { 0, 0 }, { 40, 0 }, { 0, 40 } })
check(#tri >= 10 and #tri <= 40, "a slanted edge: thin strips (" .. #tri .. ")")
local ta = 0
for _, r in ipairs(tri) do ta = ta + r.w * r.h end
check(math.abs(ta - 800) < 60, "about its area (" .. ta .. ")")

local function rect(x, y, w, h) return { { X = x, Y = y }, { X = x + w, Y = y }, { X = x + w, Y = y + h }, { X = x, Y = y + h } } end
local function col(r, g, b) return { Red = r, Green = g, Blue = b } end
local KB = { Width = 200, Height = 100, Elements = {
	{ __type = "KeyboardKey", Id = 0, Boundaries = rect(0, 0, 40, 40), KeyCodes = { 65 }, Text = "a", ShiftText = "A", TextPosition = { X = 20, Y = 20 } },
	{ __type = "KeyboardKey", Id = 1, Boundaries = { { X = 60, Y = 10 }, { X = 120, Y = 10 }, { X = 120, Y = 90 }, { X = 80, Y = 90 },
		{ X = 80, Y = 50 }, { X = 60, Y = 50 } }, KeyCodes = { 13 }, Text = "Enter", ShiftText = "Enter", TextPosition = { X = 100, Y = 50 } },
	{ __type = "MouseSpeedIndicator", Id = 2, Location = { X = 160, Y = 50 }, Radius = 20 },
} }
local STYLE = { BackgroundColor = col(0, 0, 100), DefaultKeyStyle = {
	Loose = { Background = col(100, 100, 100), Text = col(0, 0, 0), Outline = col(0, 255, 0), OutlineWidth = 2, ShowOutline = true,
		Font = { FontFamily = "Courier New", Size = 12, Style = 1 } },
	Pressed = { Background = col(255, 255, 255), Text = col(255, 0, 0), Outline = col(0, 255, 0), OutlineWidth = 2, ShowOutline = true,
		Font = { FontFamily = "Courier New", Size = 12, Style = 1 } } } }
local model = Layout.build(KB, STYLE)
local parent = Instance.new("ScreenGui")
local o = Overlay.new(parent, model, {})

section("building")
local root = parent:FindFirstChild("NohBoard")
check(root ~= nil, "a frame for the keyboard")
eq(root and root.Size, UDim2.fromOffset(200, 100), "the layout's size")
eq(root and root.BackgroundColor3, Color3.fromRGB(0, 0, 100), "the style's background")
local a = root and root:FindFirstChild("Key0")
check(a ~= nil, "the A key")
eq(a and a.Position, UDim2.fromOffset(0, 0), "where it is")
eq(a and a.BackgroundColor3, Color3.fromRGB(100, 100, 100), "loose colour")
local stroke = a and a:FindFirstChildOfClass("UIStroke")
eq(stroke and stroke.Thickness, 2, "its outline")
local label = root and root:FindFirstChild("Text0")
eq(label and label.Text, "a", "its text")
local enter = root and root:FindFirstChild("Key1")
eq(enter and #enter:GetChildren() >= 2, true, "the Enter key's strips")

section("pressing")
local held = { [1] = true }
o:update(held, nil, 0, 0)
eq(a.BackgroundColor3, Color3.fromRGB(255, 255, 255), "pressed colour")
eq(label.TextColor3, Color3.fromRGB(255, 0, 0), "pressed text colour")
local writes = o.writes
o:update(held, nil, 0, 0)
eq(o.writes, writes, "nothing changed: nothing written")
o:update({ [1] = true, [41] = true }, nil, 0, 0)
eq(label.Text, "A", "Shift: the shift text")
o:update({}, nil, 0, 0)
eq(a.BackgroundColor3, Color3.fromRGB(100, 100, 100), "released")
eq(label.Text, "a", "and the plain text")
o:update({ [38] = true }, nil, 0, 0)
local strip = enter:GetChildren()[1]
eq(strip.BackgroundColor3, Color3.fromRGB(255, 255, 255), "a strip key lights")

section("mouse speed: drawn as NohBoard draws it")
-- (NohBoard's default speed style: inner (100, 100, 100), outer white, outline 1; radius 20 at (160, 50))
local ring = root:FindFirstChild("Speed2")
check(ring ~= nil, "the indicator")
if ring then
	eq(ring.BackgroundTransparency, 1, "a ring, not a filled circle")
	local st = ring:FindFirstChildOfClass("UIStroke")
	eq(st and st.Color, Color3.fromRGB(100, 100, 100), "its edge in the inner colour")
	eq(st and st.Thickness, 1, "the style's outline width")
	local centre = root:FindFirstChild("Speed2Centre")
	eq(centre and centre.Size, UDim2.fromOffset(8, 8), "a centre dot a fifth of the radius")
	eq(centre and centre.Position, UDim2.fromOffset(156, 46), "in the middle")
	eq(centre and centre.BackgroundColor3, Color3.fromRGB(100, 100, 100), "in the inner colour")
	local ptr, edge = root:FindFirstChild("Speed2Pointer"), root:FindFirstChild("Speed2Edge")
	check(ptr ~= nil and edge ~= nil, "a pointer and an edge dot")
	o:update({}, nil, 0, 0)
	eq(ptr.Visible, false, "still: no pointer")
	eq(edge.Visible, false, "and no edge dot")
	o:update({}, nil, 1000, 0) -- (1 px / ms x sensitivity 0.5 = half the radius)
	eq(ptr.Visible, true, "moving: a pointer")
	eq(ptr.Size, UDim2.fromOffset(10, 4), "half the radius long, 20 degrees wide at its end")
	eq(ptr.Rotation, 0, "towards the right")
	eq(ptr.Position, UDim2.fromOffset(165, 50), "from the middle")
	eq(edge.Visible, true, "an edge dot")
	eq(edge.Position, UDim2.fromOffset(176, 46), "on the ring towards the right")
	eq(edge.BackgroundColor3, Color3.fromRGB(177, 177, 177), "half way from inner to outer (NohBoard truncates)")
	local gr = ptr:FindFirstChildOfClass("UIGradient")
	check(gr ~= nil, "the pointer fades along its length")
	o:update({}, nil, 0, 3000)
	eq(ptr.Rotation, 90, "moving down: pointing down")
	eq(ptr.Size, UDim2.fromOffset(20, 7), "never longer than the radius")
	eq(edge.Position, UDim2.fromOffset(156, 66), "on the ring below")
	eq(edge.BackgroundColor3, Color3.fromRGB(255, 255, 255), "all the way: the outer colour")
	o:update({}, nil, 0, 0)
	eq(ptr.Visible, false, "still again: no pointer")
	local o2 = Overlay.new(Instance.new("ScreenGui"), model, { wedge = "rbxasset://wedge.png" })
	local p2 = o2.root:FindFirstChild("Speed2Pointer")
	eq(p2 and p2.ClassName, "ImageLabel", "with the wedge picture: the pointer is that picture")
	eq(p2 and p2.Image, "rbxasset://wedge.png", "its image")
	o2:destroy()
end

section("mouse speed: averaged over the last window of frames, every frame")
local sm = Overlay.sampler(0.05)
local function feed(px, secs, step)
	for _ = 1, math.floor(secs / step + 0.5) do sm:add(px, 0, step) end
	local vx = sm:value()
	return vx
end
eq(Overlay.WINDOW, 0.05, "50 ms by default")
eq(sm:value(), 0, "nothing yet: still")
local v = feed(1, 0.5, 1 / 60)
check(math.abs(v - 60) < 1, "1 px a frame at 60 FPS: 60 px/s (" .. v .. ")")
v = feed(0, 0.5, 1 / 60)
eq(v, 0, "half a second still: 0")
sm:add(30, 0, 1 / 60)
v = sm:value()
check(v > 500, "a 30 px jump shows on its own frame, not 33 ms later (" .. v .. ")")
v = feed(0, 1 / 60, 1 / 60)
check(math.abs(v - 600) < 1, "one frame later: still in the 50 ms window (3 frames) (" .. v .. ")")
v = feed(0, 2 / 60, 1 / 60)
eq(v, 0, "gone once it is out of the window")
v = feed(4, 3 / 60, 1 / 60)
check(math.abs(v - 240) < 1, "from still: full speed within the window (" .. v .. ")")
v = feed(4, 0.5, 1 / 240)
check(math.abs(v - 960) < 10, "the same speed at 240 FPS (" .. v .. ")")
sm:reset()
eq(sm:value(), 0, "reset: still")
local s0 = Overlay.sampler(0)
s0:add(10, 0, 1 / 60); s0:add(2, 0, 1 / 60)
check(math.abs(s0:value() - 120) < 1e-6, "window 0: the last frame alone")
s0:setWindow(0.1)
eq(s0:value(), 0, "a new window starts again")
for _ = 1, 1000 do s0:add(3, 0, 1 / 240) end
check(math.abs(s0:value() - 720) < 1e-6, "many frames later: still exact (" .. s0:value() .. ")")

section("destroy")
o:destroy()
eq(parent:FindFirstChild("NohBoard"), nil, "gone")
finish()
