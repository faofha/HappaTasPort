-- needs: ui
-- ================================================================================================
-- TASpectrum, V3.1: the update log's light box shows at once. Live, a self-sizing panel in a scrolling page wasn't
-- drawn after it grew until the page scrolled once (the texts were). Each panel that grows now moves the page's
-- canvas 1 px and back in the same frame (no visible scroll), which makes Roblox draw it. About (New, and the
-- Tasability ABOUT tab that hosts it) and Classic's credits / update log (headless mock: the canvas writes are checked)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end

local function nudged(panel, scroller)
	local log = {}
	M.writeLog = log
	panel:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	M.steps(1)
	M.writeLog = nil
	local n = 0
	for _, w in ipairs(log) do if w[1] == scroller and w[2] == "CanvasPosition" then n = n + 1 end end
	return n
end

section("Tasability: MORE has no self-sizing panels (each line is placed from its measured height)")
local aw = UIH.hosted(E, "more")
local grows = {}
for _, d in ipairs(ui.compact.pages.more:GetDescendants()) do
	if d:IsA("GuiObject") and d.AutomaticSize ~= Enum.AutomaticSize.None then grows[#grows + 1] = d.Name end
end
eq(#grows, 0, "nothing grows by itself (" .. table.concat(grows, ", ") .. ")")
check(aw.page.CanvasSize.Y.Offset > 0, "the log's page is as tall as its lines")

section("TASpectrum: credits and update log")
E.settings:set("interface", "HappaTAS")
M.steps(3)
local root = ui.classic and ui.classic.gui or nil
local logF, credF
for _, d in ipairs((root or game):GetDescendants()) do
	if d.Name == "3UpdateLog" then logF = d end
	if d.Name == "5Credits" then credF = d end
end
check(logF ~= nil and credF ~= nil, "TASpectrum has its update log and credits")
local sc = logF and logF.Parent
while sc and not sc:IsA("ScrollingFrame") do sc = sc.Parent end
check(sc ~= nil, "inside a scrolling frame")
if logF and sc then
	check(nudged(logF, sc) >= 2, "TASpectrum's update log growing moves the canvas and back")
	check(nudged(credF, sc) >= 2, "and its credits")
end
E.settings:set("interface", "Tasability")
M.steps(2)
finish()
