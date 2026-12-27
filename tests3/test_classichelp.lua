-- needs: ui
-- ================================================================================================
-- TASpectrum 3.5, HappaTAS's Help tab: it scrolls exactly as far as what is open: a topic's box is as tall as its
-- text (measured, not guessed), the scroll length is the rows, the open box and a small margin; opening a topic
-- brings it into view; the texts follow the keys (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local c = E.ui.classic
E.settings:set("smoothAnimations", 0)
c:tab("Help")
M.steps(2)
local sf = c.byPath["MainMenu.HelpFrame"]
local list = c.byPath["MainMenu.HelpFrame.List"]
local function canvas() return sf.CanvasSize.Y.Offset end
-- the lowest thing that shows, from the top of the scrolling content
local function lowest()
	local y = 0
	local top = sf.AbsolutePosition.Y - sf.CanvasPosition.Y
	for _, r in ipairs(c.helpRows) do
		for _, g in ipairs({ r.button, r.expansion.Visible and r.expansion or nil }) do
			y = math.max(y, g.AbsolutePosition.Y + g.AbsoluteSize.Y - top)
		end
	end
	return y
end
local function click(r) r.button.MouseButton1Click:Fire() M.steps(2) end

section("everything folded")
eq(sf.CanvasSize.Y.Scale, 0, "no fixed length in screens (it was 4)")
near(canvas() - lowest(), 10, 1, "the end of the scroll is just under the last topic")

section("every topic open: the scroll ends just under what shows")
local bad, cut = {}, {}
for _, r in ipairs(c.helpRows) do
	click(r)
	local gap = canvas() - lowest()
	if gap < 5 or gap > 15 then bad[#bad + 1] = r.id .. " " .. gap end
	local text = r.text
	if text.AbsolutePosition.Y + text.TextBounds.Y > r.expansion.AbsolutePosition.Y + r.expansion.AbsoluteSize.Y
		or r.expansion.AbsoluteSize.Y - text.TextBounds.Y > 40 then cut[#cut + 1] = r.id end
	local y = r.button.AbsolutePosition.Y - sf.AbsolutePosition.Y
	if y < 0 or y > sf.AbsoluteSize.Y - 40 then bad[#bad + 1] = r.id .. " out of view" end
end
eq(#bad, 0, "for each topic (" .. table.concat(bad, ", ") .. ")")
eq(#cut, 0, "each box is as tall as its text (" .. table.concat(cut, ", ") .. ")")
local last = c.helpRows[#c.helpRows]
click(last)
near(canvas() - lowest(), 10, 1, "all folded again: back to the short length")
eq(c.openHelp, nil, "none open")

section("the rows don't overlap")
click(c.helpRows[3])
local a, b = c.helpRows[3].expansion, c.helpRows[4].button
check(b.AbsolutePosition.Y >= a.AbsolutePosition.Y + a.AbsoluteSize.Y, "the next topic starts under the open box")

section("the text measured later (Roblox measures a new text a frame late)")
local r = c.helpRows[3]
local before = canvas()
r.text.Text = r.text.Text .. string.rep("\nmore", 20)
M.steps(2)
check(canvas() > before + 200, "the scroll grew with the text (" .. before .. " -> " .. canvas() .. ")")
near(canvas() - lowest(), 10, 1, "to just under it")

section("the keys in the texts follow Controls")
E.controls:set("test", "K")
M.steps(1)
local modes
for _, x in ipairs(c.helpRows) do if x.id == "modes" then modes = x end end
check(modes.text.Text:find("Test [K]", 1, true) ~= nil, "Test [K]")
E.controls:set("test", "3")

section("smooth: the box, the list and the scroll move together")
E.settings:set("smoothAnimations", 1)
M.tweenLog = {}
click(c.helpRows[1])
check(#M.tweenLog >= 3, "tweened (" .. #M.tweenLog .. ")")
M.tweenLog = nil
M.steps(60, 1 / 60)
near(canvas() - lowest(), 10, 1, "and ends in the same place")
finish()
