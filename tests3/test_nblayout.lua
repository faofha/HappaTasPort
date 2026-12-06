-- ================================================================================================
-- TASpectrum, NohBoard: a layout (keyboard.json) and a style (*.style) become one model to draw
-- (ui/nohboard/layout). NohBoard's JSON may have trailing commas and a byte order mark; keys name Windows
-- key codes, which map to TASpectrum's recorded ids; mouse keys 0 - 2 are the left, right and middle
-- buttons; scroll 0 / 1 are up / down; a per-key style replaces the default's Loose or Pressed (null keeps
-- it); Windows fonts become Roblox fonts (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local Layout = __T3("ui/nohboard/layout")
local Inputs = __T3("world/inputs")
local http = M.services.HttpService

section("decoding NohBoard's JSON")
local d = Layout.decode('\239\187\191{ "A": [ 1, 2, ], "B": { "s": "x,]", }, }', http)
check(d ~= nil, "a BOM and trailing commas are fine")
eq(d and #d.A, 2, "the list")
eq(d and d.B.s, "x,]", "a comma inside a string is kept")
local bad, why = Layout.decode("{ nope", http)
check(bad == nil and why ~= nil, "broken JSON: nil and a message")

local function rect(x, y, w, h) return { { X = x, Y = y }, { X = x + w, Y = y }, { X = x + w, Y = y + h }, { X = x, Y = y + h } } end
local KB = {
	Width = 300, Height = 120,
	Elements = {
		{ __type = "KeyboardKey", Id = 0, Boundaries = rect(10, 10, 40, 40), KeyCodes = { 65 }, Text = "a", ShiftText = "A",
			ChangeOnCaps = true, TextPosition = { X = 30, Y = 30 } },
		{ __type = "KeyboardKey", Id = 1, Boundaries = { { X = 60, Y = 10 }, { X = 120, Y = 10 }, { X = 120, Y = 90 },
			{ X = 80, Y = 90 }, { X = 80, Y = 50 }, { X = 60, Y = 50 } }, KeyCodes = { 13 }, Text = "Enter", ShiftText = "Enter",
			ChangeOnCaps = false, TextPosition = { X = 100, Y = 50 } },
		{ __type = "KeyboardKey", Id = 2, Boundaries = rect(10, 60, 40, 40), KeyCodes = { 160, 65 }, Text = "S+A", ShiftText = "S+A",
			ChangeOnCaps = false, TextPosition = { X = 30, Y = 80 } },
		{ __type = "KeyboardKey", Id = 3, Boundaries = rect(130, 10, 40, 40), KeyCodes = { 1025 }, Text = "NEnt", ShiftText = "NEnt",
			ChangeOnCaps = false, TextPosition = { X = 150, Y = 30 } },
		{ __type = "KeyboardKey", Id = 4, Boundaries = rect(130, 60, 40, 40), KeyCodes = { 223 }, Text = "?", ShiftText = "?",
			ChangeOnCaps = false, TextPosition = { X = 150, Y = 80 } },
		{ __type = "MouseKey", Id = 5, Boundaries = rect(180, 10, 30, 40), KeyCodes = { 0 }, Text = "LMB", TextPosition = { X = 195, Y = 30 } },
		{ __type = "MouseKey", Id = 6, Boundaries = rect(215, 10, 30, 40), KeyCodes = { 2 }, Text = "MMB", TextPosition = { X = 230, Y = 30 } },
		{ __type = "MouseKey", Id = 7, Boundaries = rect(250, 10, 30, 40), KeyCodes = { 4 }, Text = "X2", TextPosition = { X = 265, Y = 30 } },
		{ __type = "MouseScroll", Id = 8, Boundaries = rect(180, 60, 30, 20), KeyCodes = { 0 }, Text = "Up", TextPosition = { X = 195, Y = 70 } },
		{ __type = "MouseScroll", Id = 9, Boundaries = rect(180, 85, 30, 20), KeyCodes = { 1 }, Text = "Dn", TextPosition = { X = 195, Y = 95 } },
		{ __type = "MouseSpeedIndicator", Id = 10, Location = { X = 250, Y = 85 }, Radius = 20 },
	},
}
local function col(r, g, b) return { Red = r, Green = g, Blue = b } end
local function keyStyle(bg, txt)
	return { Background = bg, BackgroundImageFileName = "", Font = { FontFamily = "Courier New", Size = 12, Style = 1 },
		Outline = col(0, 255, 0), OutlineWidth = 2, ShowOutline = true, Text = txt }
end
local STYLE = {
	BackgroundColor = col(0, 0, 100),
	DefaultKeyStyle = { Loose = keyStyle(col(100, 100, 100), col(0, 0, 0)), Pressed = keyStyle(col(255, 255, 255), col(0, 0, 0)) },
	DefaultMouseSpeedIndicatorStyle = { InnerColor = col(10, 20, 30), OuterColor = col(200, 210, 220), OutlineWidth = 3 },
	ElementStyles = { { Key = 1, Value = { __type = "KeyStyle", Loose = keyStyle(col(0, 193, 0), col(255, 255, 255)), Pressed = nil } },
		{ Key = 10, Value = { __type = "MouseSpeedIndicatorStyle", InnerColor = col(1, 2, 3), OuterColor = col(4, 5, 6), OutlineWidth = 7 } } },
}

section("the model")
local m = Layout.build(KB, STYLE)
eq(m.w, 300, "width")
eq(m.h, 120, "height")
eq(m.background, Color3.fromRGB(0, 0, 100), "background colour")
eq(#m.elements, 11, "every element")
local e = {}
for _, el in ipairs(m.elements) do e[el.id] = el end
eq(e[0].kind, "key", "a keyboard key")
eq(e[0].rect.x, 10, "its box: x")
eq(e[0].rect.w, 40, "its box: width")
eq(e[0].poly, nil, "a rectangle needs no polygon")
eq(e[0].text, "a", "its text")
eq(e[0].shiftText, "A", "its shift text")
eq(e[1].poly and #e[1].poly, 6, "an L-shaped key keeps its polygon")
eq(e[1].rect.w, 60, "and its bounding box: width")
eq(e[1].rect.h, 80, "and height")

section("key codes -> recorded ids")
eq(e[0].ids[1], 1, "A (65) -> id 1")
eq(#e[2].ids, 2, "a key with two codes needs both")
eq(e[2].ids[1], 41, "LeftShift (160) -> id 41")
eq(e[3].ids[1], 38, "NohBoard's keypad Enter (1025) -> Return's id")
eq(e[4].never, true, "a code nothing records never lights")
eq(e[1].ids[1], 38, "Enter (13) -> id 38")
eq(e[5].ids[1], Inputs.ID_M1, "mouse key 0 -> LMB")
eq(e[6].ids[1], Inputs.ID_M3, "mouse key 2 -> MMB")
eq(e[7].never, true, "X2: Roblox doesn't report it")
eq(e[8].kind, "scroll", "a scroll element")
eq(e[8].dir, 1, "scroll up")
eq(e[9].dir, -1, "scroll down")
eq(e[10].kind, "speed", "the speed indicator")
eq(e[10].radius, 20, "its radius")
eq(e[10].cx, 250, "its centre")

section("styles")
eq(e[0].loose.bg, Color3.fromRGB(100, 100, 100), "default loose background")
eq(e[0].pressed.bg, Color3.fromRGB(255, 255, 255), "default pressed background")
eq(e[0].loose.outline, Color3.fromRGB(0, 255, 0), "outline colour")
eq(e[0].loose.outlineWidth, 2, "outline width")
eq(e[0].loose.showOutline, true, "outline shown")
eq(e[0].loose.font.bold, true, "Style 1 = bold")
eq(e[0].loose.font.mono, true, "Courier New -> a monospace font")
check(math.abs(e[0].loose.font.px - 16) < 0.01, "12 pt -> 16 px")
eq(e[1].loose.bg, Color3.fromRGB(0, 193, 0), "a per-key loose style")
eq(e[1].loose.text, Color3.fromRGB(255, 255, 255), "its text colour")
eq(e[1].pressed.bg, Color3.fromRGB(255, 255, 255), "Pressed null: the default's")
eq(m.speed.inner, Color3.fromRGB(10, 20, 30), "speed indicator inner colour")
eq(m.speed.outlineWidth, 3, "its outline")
eq(e[10].style.inner, Color3.fromRGB(1, 2, 3), "an indicator's own style (NohBoard's TryGetElementStyle): inner colour")
eq(e[10].style.outer, Color3.fromRGB(4, 5, 6), "outer colour")
eq(e[10].style.outlineWidth, 7, "outline width")
eq(Layout.build(KB, { DefaultMouseSpeedIndicatorStyle = STYLE.DefaultMouseSpeedIndicatorStyle }).elements[11].style.inner,
	Color3.fromRGB(10, 20, 30), "none of its own: the default's")

section("no style: NohBoard's own default")
local d2 = Layout.build(KB, nil)
eq(d2.background, Color3.fromRGB(0, 0, 100), "dark blue background")
eq(d2.elements[1].loose.bg, Color3.fromRGB(100, 100, 100), "grey keys")
eq(d2.elements[1].pressed.bg, Color3.fromRGB(255, 255, 255), "white when pressed")

section("broken layouts")
local ok, m3 = pcall(Layout.build, { Width = 10, Height = 10, Elements = { { __type = "Odd", Id = 1 }, { __type = "KeyboardKey", Id = 2 } } }, nil)
check(ok, "no error")
eq(ok and #m3.elements, 0, "elements without a shape are left out")
local ok2, m4 = pcall(Layout.build, { Elements = "x" }, nil)
check(ok2 and m4 == nil, "no Width / Elements: nil")
finish()
