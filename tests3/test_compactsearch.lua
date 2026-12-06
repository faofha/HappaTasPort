-- needs: ui
-- ================================================================================================
-- TASpectrum, Tasability's title-bar search: laid out from its real height (18 px), the magnifier on the left and
-- fully inside, the text between it and the right padding at a size that fits (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
E.settings:set("interface", "Tasability")
M.steps(2)
local cp = ui.compact
local s = cp.search
local H, PAD = 18, 3

local function layout(tag)
	local gui, icon, box = s.gui, s.icon, s.box
	eq(gui.Size.X.Offset .. "x" .. gui.Size.Y.Offset, "160x" .. H, tag .. ": the bar is 160 x 18")
	-- the icon: on the left, a square of the height less the padding, centred up and down
	eq(icon.AnchorPoint.X, 0, tag .. ": the icon is anchored on the left")
	eq(icon.Position.X.Scale, 0, tag .. ": placed from the left edge")
	eq(icon.Position.X.Offset, PAD, tag .. ": PAD from it")
	eq(icon.Size.X.Offset, H - 2 * PAD, tag .. ": icon width = height - 2 x padding")
	eq(icon.Size.Y.Offset, H - 2 * PAD, tag .. ": icon height = height - 2 x padding")
	eq(icon.AnchorPoint.Y, 0.5, tag .. ": centred up and down")
	-- the lens and the handle stay inside the icon square
	local isz = H - 2 * PAD
	local lens, handle = icon:FindFirstChild("Lens"), icon:FindFirstChild("Handle")
	local rim = lens:FindFirstChildOfClass("UIStroke")
	check(lens.Position.X.Offset - rim.Thickness >= 0 and lens.Position.Y.Offset - rim.Thickness >= 0, tag .. ": the lens's ring inside at the top left")
	check(lens.Position.X.Offset + lens.Size.X.Offset + rim.Thickness <= isz, tag .. ": the lens's ring inside on the right")
	local c45 = math.cos(math.rad(45))
	local ext = (handle.Size.X.Offset / 2 + handle.Size.Y.Offset / 2) * c45
	check(handle.Position.X.Offset + ext <= isz + 1e-6 and handle.Position.Y.Offset + ext <= isz + 1e-6,
		string.format("%s: the handle ends inside the icon (%.2f of %d)", tag, handle.Position.X.Offset + ext, isz))
	-- the text: after the icon, up to the right padding, left aligned (it grows away from the icon)
	eq(box.Position.X.Offset, 2 * PAD + isz, tag .. ": the text starts after the icon")
	eq(box.Size.X.Offset, -(3 * PAD + isz), tag .. ": and ends PAD from the right")
	eq(box.TextXAlignment, Enum.TextXAlignment.Left, tag .. ": left aligned")
	check(box.TextSize <= H - 2 * PAD, string.format("%s: the text size fits the bar (%.1f)", tag, box.TextSize))
	check(box.TextSize >= 9, string.format("%s: and is still readable (%.1f)", tag, box.TextSize))
	eq(box.PlaceholderText, "search settings...", tag .. ": the placeholder")
end

section("the title-bar search")
layout("at the start")

section("after a theme change and a bigger Text size")
E.settings:set("accentColor", "#F85149")
M.steps(2)
layout("accent changed")
E.settings:set("textSize", 20)
M.steps(2)
layout("Text size 20")
E.settings:set("textSize", 13)
M.steps(2)

section("typing still filters the settings")
UIH.typeInto(s.box, "accent", false)
M.steps(2)
eq(cp.tab, "settings", "the SETTINGS tab")

section("the HappaTAS interface's search fields keep their own look (magnifier on the right, 32 px)")
do
	local Field = __T3("ui/kit/field")
	local f = Field.new(cp.ctx or ui.ctx, cp.gui, { search = true, w = 200, placeholder = "x" })
	eq(f.gui.Size.Y.Offset, 32, "32 px high")
	eq(f.icon.AnchorPoint.X, 1, "the magnifier on the right")
	eq(f.box.Position.X.Offset, 16, "the text 16 from the left")
	f:destroy()
end

finish()
