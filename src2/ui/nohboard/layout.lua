-- ================================================================================================
--  NOHBOARD LAYOUT  (TASpectrum ui): turns a NohBoard keyboard (keyboard.json) and a style (*.style) into one
--  model to draw. NohBoard's files are JSON with a byte order mark and sometimes trailing commas. Keys name
--  Windows key codes (several = all of them held); mouse keys 0 / 1 / 2 are the left / right / middle button
--  (3 / 4, the side buttons, Roblox doesn't report); scroll 0 / 1 / 2 / 3 = up / down / right / left. A per-key
--  style replaces the default's Loose or Pressed (a null one keeps the default's). Windows fonts become a
--  Roblox font: monospace ones RobotoMono, the rest a plain sans font; NohBoard sizes are points (x 4 / 3 = px).
-- ================================================================================================
local Inputs = import("world/inputs")

local Layout = {}

-- strips a byte order mark and the commas NohBoard leaves before ] or } (never inside a string)
local function clean(s)
	if s:sub(1, 3) == "\239\187\191" then s = s:sub(4) end
	local out, i, n, inStr = {}, 1, #s, false
	while i <= n do
		local c = s:sub(i, i)
		if inStr then
			out[#out + 1] = c
			if c == "\\" then out[#out + 1] = s:sub(i + 1, i + 1); i = i + 1
			elseif c == "\"" then inStr = false end
		elseif c == "\"" then
			inStr = true
			out[#out + 1] = c
		elseif c == "," then
			local j = i + 1
			while j <= n and s:sub(j, j):match("%s") do j = j + 1 end
			local nx = s:sub(j, j)
			if nx ~= "]" and nx ~= "}" then out[#out + 1] = c end
		else
			out[#out + 1] = c
		end
		i = i + 1
	end
	return table.concat(out)
end

-- the decoded table, or nil and why
function Layout.decode(text, http)
	if type(text) ~= "string" then return nil, "no text" end
	local ok, res = pcall(function() return http:JSONDecode(clean(text)) end)
	if not ok or type(res) ~= "table" then return nil, "not valid JSON: " .. tostring(res) end
	return res
end

-- Windows key code -> recorded ids (any of them lights the key)
local VK_IDS = {}
for id, vk in pairs(Inputs.VK) do
	VK_IDS[vk] = VK_IDS[vk] or {}
	table.insert(VK_IDS[vk], id)
end
local function idsOfVk(vk)
	if vk == 16 then return { VK_IDS[0xA0][1], VK_IDS[0xA1][1] } end -- Shift (either)
	if vk == 17 then return { VK_IDS[0xA2][1], VK_IDS[0xA3][1] } end -- Ctrl
	if vk == 18 then return { VK_IDS[0xA4][1], VK_IDS[0xA5][1] } end -- Alt
	if vk == 1025 then vk = 0x0D -- NohBoard's keypad Enter (Roblox reports it as Return)
	elseif vk == 1026 then vk = 0x14 -- the Caps / Num / Scroll Lock lights: the key itself
	elseif vk == 1027 then vk = 0x90
	elseif vk == 1028 then vk = 0x91 end
	return VK_IDS[vk]
end
local MOUSE_IDS = { [0] = Inputs.ID_M1, [1] = Inputs.ID_M2, [2] = Inputs.ID_M3 }

local MONO = { ["courier new"] = true, ["consolas"] = true, ["lucida console"] = true, ["courier"] = true }

local function color(c, fallback)
	if type(c) ~= "table" then return fallback end
	return Color3.fromRGB(tonumber(c.Red) or 0, tonumber(c.Green) or 0, tonumber(c.Blue) or 0)
end

local function font(f)
	f = type(f) == "table" and f or {}
	local family = tostring(f.FontFamily or "Courier New")
	local style = tonumber(f.Style) or 0
	local mono = MONO[family:lower()] == true
	return { family = family, mono = mono, roblox = mono and "RobotoMono" or "GothamSSm",
		bold = bit32.band(style, 1) == 1, italic = bit32.band(style, 2) == 2, px = (tonumber(f.Size) or 10) * 4 / 3 }
end

-- NohBoard's own default style (global/default.style)
local DEFAULT_LOOSE = { Background = { Red = 100, Green = 100, Blue = 100 }, Text = { Red = 0, Green = 0, Blue = 0 },
	Outline = { Red = 0, Green = 255, Blue = 0 }, OutlineWidth = 1, ShowOutline = false,
	Font = { FontFamily = "Courier New", Size = 10, Style = 0 } }
local DEFAULT_PRESSED = { Background = { Red = 255, Green = 255, Blue = 255 }, Text = { Red = 0, Green = 0, Blue = 0 },
	Outline = { Red = 0, Green = 255, Blue = 0 }, OutlineWidth = 1, ShowOutline = false,
	Font = { FontFamily = "Courier New", Size = 10, Style = 0 } }

local function keyStyle(s, fallback)
	s = type(s) == "table" and s or fallback
	local img = s.BackgroundImageFileName
	return { bg = color(s.Background, Color3.fromRGB(100, 100, 100)), text = color(s.Text, Color3.new(0, 0, 0)),
		outline = color(s.Outline, Color3.fromRGB(0, 255, 0)), outlineWidth = tonumber(s.OutlineWidth) or 1,
		showOutline = s.ShowOutline == true, font = font(s.Font),
		image = type(img) == "string" and img ~= "" and img or nil }
end

-- bounding box + the points when it isn't an axis-aligned rectangle
local function shape(b)
	if type(b) ~= "table" or #b < 3 then return nil end
	local pts, x0, y0, x1, y1 = {}, math.huge, math.huge, -math.huge, -math.huge
	for _, p in ipairs(b) do
		local x, y = tonumber(p.X), tonumber(p.Y)
		if not x or not y then return nil end
		pts[#pts + 1] = { x, y }
		x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
	end
	local rect = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
	local isRect = #pts == 4
	if isRect then
		for _, p in ipairs(pts) do
			if (p[1] ~= x0 and p[1] ~= x1) or (p[2] ~= y0 and p[2] ~= y1) then isRect = false end
		end
	end
	return rect, (not isRect) and pts or nil
end

-- the model, or nil when it isn't a keyboard
function Layout.build(kb, style)
	if type(kb) ~= "table" or type(kb.Elements) ~= "table" or not tonumber(kb.Width) or not tonumber(kb.Height) then return nil end
	style = type(style) == "table" and style or {}
	local dk = type(style.DefaultKeyStyle) == "table" and style.DefaultKeyStyle or {}
	local loose = keyStyle(dk.Loose, DEFAULT_LOOSE)
	local pressed = keyStyle(dk.Pressed, DEFAULT_PRESSED)
	local per = {}
	if type(style.ElementStyles) == "table" then
		for _, es in ipairs(style.ElementStyles) do
			if type(es) == "table" and es.Key ~= nil and type(es.Value) == "table" then per[tonumber(es.Key) or es.Key] = es.Value end
		end
	end
	local ms = type(style.DefaultMouseSpeedIndicatorStyle) == "table" and style.DefaultMouseSpeedIndicatorStyle or {}
	local m = { w = tonumber(kb.Width), h = tonumber(kb.Height), elements = {},
		background = color(style.BackgroundColor, Color3.fromRGB(0, 0, 100)),
		backgroundImage = type(style.BackgroundImageFileName) == "string" and style.BackgroundImageFileName ~= "" and style.BackgroundImageFileName or nil,
		speed = { inner = color(ms.InnerColor, Color3.fromRGB(100, 100, 100)), outer = color(ms.OuterColor, Color3.fromRGB(255, 255, 255)),
			outlineWidth = tonumber(ms.OutlineWidth) or 1 } }
	for _, e in ipairs(kb.Elements) do
		if type(e) == "table" then
			local t = e.__type
			local el
			if t == "MouseSpeedIndicator" then
				local loc = type(e.Location) == "table" and e.Location or nil
				if loc and tonumber(loc.X) and tonumber(loc.Y) then
					-- (its own style if the style has one for its Id, else the default: NohBoard's TryGetElementStyle)
					local ps = per[tonumber(e.Id) or e.Id]
					local own = ps and (ps.InnerColor or ps.OuterColor or ps.OutlineWidth) and {
						inner = color(ps.InnerColor, Color3.fromRGB(100, 100, 100)), outer = color(ps.OuterColor, Color3.fromRGB(255, 255, 255)),
						outlineWidth = tonumber(ps.OutlineWidth) or 1 }
					el = { kind = "speed", id = e.Id, cx = tonumber(loc.X), cy = tonumber(loc.Y), radius = tonumber(e.Radius) or 20,
						style = own or m.speed }
				end
			elseif t == "KeyboardKey" or t == "MouseKey" or t == "MouseScroll" then
				local rect, poly = shape(e.Boundaries)
				if rect then
					el = { id = e.Id, rect = rect, poly = poly, text = tostring(e.Text or ""), shiftText = tostring(e.ShiftText or e.Text or ""),
						changeOnCaps = e.ChangeOnCaps == true }
					local tp = type(e.TextPosition) == "table" and e.TextPosition or nil
					el.tx = tp and tonumber(tp.X) or rect.x + rect.w / 2
					el.ty = tp and tonumber(tp.Y) or rect.y + rect.h / 2
					local codes = type(e.KeyCodes) == "table" and e.KeyCodes or {}
					if t == "MouseScroll" then
						local c = tonumber(codes[1]) or 0
						el.kind, el.axis = "scroll", (c >= 2) and "x" or "y"
						el.dir = (c == 0 or c == 2) and 1 or -1
					else
						el.kind, el.ids = "key", {}
						for _, c in ipairs(codes) do
							local ids = (t == "MouseKey") and (MOUSE_IDS[tonumber(c)] and { MOUSE_IDS[tonumber(c)] }) or idsOfVk(tonumber(c))
							if not ids then el.never = true break end
							-- (one code may stand for several ids: Shift = left or right; kept as a group)
							el.ids[#el.ids + 1] = #ids == 1 and ids[1] or ids
						end
						if #codes == 0 then el.never = true end
					end
					local ps = per[tonumber(e.Id) or e.Id]
					el.loose = ps and ps.Loose and keyStyle(ps.Loose, DEFAULT_LOOSE) or loose
					el.pressed = ps and ps.Pressed and keyStyle(ps.Pressed, DEFAULT_PRESSED) or pressed
				end
			end
			if el then m.elements[#m.elements + 1] = el end
		end
	end
	return m
end

-- is the element down for this set of held ids (ids[i] may be a group: any of it)
function Layout.down(el, held)
	if el.never or not el.ids or #el.ids == 0 then return false end
	for _, g in ipairs(el.ids) do
		if type(g) == "table" then
			local any = false
			for _, id in ipairs(g) do if held[id] then any = true break end end
			if not any then return false end
		elseif not held[g] then
			return false
		end
	end
	return true
end

return Layout
