-- ================================================================================================
-- TASpectrum, NohBoard: drawing (ui/nohboard/overlay). A rectangle key is one frame with its outline and
-- text; a key of another shape is cut into horizontal strips (exact for NohBoard's L-shaped Enter keys,
-- 2-pixel steps for slanted edges); a pressed key takes its Pressed colours and only changed keys are
-- written; Shift shows the shift text; the speed indicator's dot moves with the mouse (headless mock)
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

section("mouse speed")
local dot = root:FindFirstChild("Speed2") and root.Speed2:FindFirstChild("Dot")
check(dot ~= nil, "the indicator's dot")
o:update({}, nil, 0, 0)
local still = dot.Position
o:update({}, nil, 3000, 0)
check(dot.Position.X.Offset > still.X.Offset, "moving right: the dot goes right")
o:update({}, nil, 0, 0)
eq(dot.Position, still, "still again: back in the middle")

section("destroy")
o:destroy()
eq(parent:FindFirstChild("NohBoard"), nil, "gone")
finish()
