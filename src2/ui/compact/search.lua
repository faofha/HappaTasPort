-- ================================================================================================
--  SEARCH  (Tasability's title bar): the kit's search field laid out again from the bar's real height. The kit's
--  field is drawn for a 32 px box (a 14 px magnifier on the right, 13.5 text); squeezed into Tasability's 18 px bar its
--  handle crossed the frame and the text touched it. Here the magnifier sits on the right inside the box as a square of
--  the height less the padding, the lens and handle sized from it, the text box between the left padding and it with a
--  text size that fits. The HappaTAS interface's fields keep the kit's look (ui/kit/field isn't changed).
-- ================================================================================================
local W = import("ui/write")
local K = import("ui/kit/base")
local Field = import("ui/kit/field")

local Search = {}
Search.PAD = 3
Search.TEXT = 11 -- (the text size before Text size scaling, at most the icon's size)

-- Search.new(ctx, parent, { w, h, placeholder }) -> the kit's Field (gui, box, icon, onInput, set, destroy)
function Search.new(ctx, parent, opts)
	local w, h, pad = opts.w or 160, opts.h or 18, Search.PAD
	local f = Field.new(ctx, parent, { search = true, w = w, placeholder = opts.placeholder })
	f.gui.Size = UDim2.new(0, w, 0, h)
	local isz = h - 2 * pad
	local icon, box = f.icon, f.box
	icon.AnchorPoint = Vector2.new(1, 0.5)
	icon.Position = UDim2.new(1, -pad, 0.5, 0)
	icon.Size = UDim2.new(0, isz, 0, isz)
	-- (the lens: a ring in the top left part of the icon, its 1 px outline inside the square)
	local lens, handle = icon:FindFirstChild("Lens"), icon:FindFirstChild("Handle")
	local lsz = math.floor(isz * 0.6 + 0.5)
	lens.Position = UDim2.new(0, 1, 0, 1)
	lens.Size = UDim2.new(0, lsz, 0, lsz)
	local rim = lens:FindFirstChildOfClass("UIStroke")
	if rim then rim.Thickness = 1 end
	-- (the handle: a 1 px bar at 45 degrees from the lens to the icon's bottom right corner, half a pixel inside it)
	local hl = math.floor(isz * 0.4 + 0.5)
	local ext = (hl / 2 + 0.5) * math.cos(math.rad(45))
	handle.Size = UDim2.new(0, hl, 0, 1)
	handle.Position = UDim2.new(0, isz - 0.5 - ext, 0, isz - 0.5 - ext)
	box.Position = UDim2.new(0, 2 * pad, 0, 0)
	box.Size = UDim2.new(1, -(4 * pad + isz), 1, 0)
	box.TextXAlignment = Enum.TextXAlignment.Left
	-- (after the field's own style, which sets its 13.5 text: on every theme change too)
	K.style(f, function(th)
		W.set(box, "TextSize", math.min(th.size(Search.TEXT), isz))
	end)
	return f
end

return Search
