-- ================================================================================================
--  NOHBOARD OVERLAY  (TASpectrum ui): draws a NohBoard model (ui/nohboard/layout) in a frame of its own. A
--  rectangle key is one Frame with a UIStroke outline; a key of another shape is cut into horizontal strips
--  (exact for rectilinear shapes like NohBoard's L-shaped Enter keys, 2-pixel steps where an edge slants; past
--  MAX_STRIPS its bounding box). Text is a TextLabel centred on NohBoard's text position. A key's picture (the
--  style's BackgroundImageFileName) is an ImageLabel when opts.image(file) gives an asset. update() writes only
--  the keys whose state changed. The mouse speed indicator as NohBoard draws it (MouseSpeedIndicatorDefinition
--  .Render): a ring and a centre dot (a fifth of the radius) in the inner colour; while the mouse moves, a 20-degree
--  pointer from the middle (opts.wedge: a wedge picture, else a plain bar) and a dot on the ring, both towards the
--  mouse's way, the pointer SENSITIVITY x speed (px / ms) x radius long (at most the radius) and fading from the
--  inner colour to one mixed towards the outer colour by how far it reaches. Overlay.sampler() smooths the speed as
--  NohBoard's MouseState does (a sample every SAMPLE s, the last SAMPLES averaged).
--  opts.look (setLook to change it, no rebuild): { bgT, keyT = 0..1 see-through for the background and the keys
--  (the text stays solid), colors = nil (the style's) or { bg, key, pressed, text, pressedText } (Color3),
--  removeGreen = the style's background colour with its green screen taken away (pure green: see-through) }.
-- ================================================================================================
local Layout = import("ui/nohboard/layout")
local Png = import("ui/nohboard/png")

local Overlay = {}
Overlay.__index = Overlay

local MAX_STRIPS = 120
local STEP = 2
local SENSITIVITY = 0.5 -- (NohBoard's MouseSensitivity 50 / 100)
local SAMPLE, SAMPLES = 0.033, 5 -- (NohBoard's MouseState updateInterval 33 ms, mouseSmooth 5)
local HALF_WEDGE = math.rad(10)
local SHIFT_IDS = { 41, 42 }

-- the x ranges inside the polygon on the line y (even-odd)
local function spans(pts, y)
	local xs = {}
	local n = #pts
	for i = 1, n do
		local p, q = pts[i], pts[i % n + 1]
		local y0, y1 = p[2], q[2]
		if (y0 <= y and y < y1) or (y1 <= y and y < y0) then
			xs[#xs + 1] = p[1] + (y - y0) / (y1 - y0) * (q[1] - p[1])
		end
	end
	table.sort(xs)
	local out = {}
	for i = 1, #xs - 1, 2 do out[#out + 1] = { xs[i], xs[i + 1] } end
	return out
end

-- does any edge slant inside the band y0..y1
local function slants(pts, y0, y1)
	local n = #pts
	for i = 1, n do
		local p, q = pts[i], pts[i % n + 1]
		if p[1] ~= q[1] and p[2] ~= q[2] and math.max(p[2], q[2]) > y0 and math.min(p[2], q[2]) < y1 then return true end
	end
	return false
end

-- the polygon as rectangles { x, y, w, h }
function Overlay.strips(pts)
	local ys, seen = {}, {}
	for _, p in ipairs(pts) do
		if not seen[p[2]] then seen[p[2]] = true; ys[#ys + 1] = p[2] end
	end
	table.sort(ys)
	local out = {}
	for i = 1, #ys - 1 do
		local y0, y1 = ys[i], ys[i + 1]
		local bands = {}
		if slants(pts, y0, y1) then
			local y = y0
			while y < y1 do
				local yb = math.min(y + STEP, y1)
				bands[#bands + 1] = { y, yb }
				y = yb
			end
		else
			bands[1] = { y0, y1 }
		end
		for _, b in ipairs(bands) do
			for _, s in ipairs(spans(pts, (b[1] + b[2]) / 2)) do
				if s[2] > s[1] then out[#out + 1] = { x = s[1], y = b[1], w = s[2] - s[1], h = b[2] - b[1] } end
			end
		end
		if #out > MAX_STRIPS then return nil end
	end
	return out
end

local function fontFace(f)
	local ok, face = pcall(function()
		return Font.new("rbxasset://fonts/families/" .. f.roblox .. ".json", f.bold and Enum.FontWeight.Bold or Enum.FontWeight.Regular,
			f.italic and Enum.FontStyle.Italic or Enum.FontStyle.Normal)
	end)
	return ok and face or nil
end

local function frame(parent, name, x, y, w, h)
	local fr = Instance.new("Frame")
	fr.Name = name
	fr.BorderSizePixel = 0
	fr.Position = UDim2.fromOffset(x, y)
	fr.Size = UDim2.fromOffset(w, h)
	fr.Active = false
	fr.Parent = parent
	return fr
end

-- opts.image(file) -> asset id or nil (pictures from the style)
function Overlay.new(parent, model, opts)
	opts = opts or {}
	local self = setmetatable({ model = model, keys = {}, writes = 0, opts = opts, look = opts.look or {} }, Overlay)
	local root = frame(nil, "NohBoard", 0, 0, model.w, model.h)
	root.ClipsDescendants = true
	self.root = root
	if model.backgroundImage and opts.image then
		local asset = opts.image(model.backgroundImage)
		if asset then
			local img = Instance.new("ImageLabel")
			img.Name = "Background"
			img.BackgroundTransparency = 1
			img.Size = UDim2.fromScale(1, 1)
			img.Image = asset
			img.Parent = root
			self.bgImage = img
		end
	end
	self:paintBackground()
	for _, el in ipairs(model.elements) do
		if el.kind == "speed" then
			local r, sty, name = el.radius, el.style or model.speed, "Speed" .. tostring(el.id)
			local function round(f)
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(1, 0)
				c.Parent = f
				return f
			end
			local ring = round(frame(root, name, el.cx - r, el.cy - r, 2 * r, 2 * r))
			ring.BackgroundTransparency = 1
			local st = Instance.new("UIStroke")
			st.Color = sty.inner
			st.Thickness = sty.outlineWidth
			st.Parent = ring
			local sr = math.floor(r / 5)
			local ptr
			if self.opts.wedge then
				ptr = Instance.new("ImageLabel")
				ptr.Name = name .. "Pointer"
				ptr.BackgroundTransparency = 1
				ptr.BorderSizePixel = 0
				ptr.Image = self.opts.wedge
				ptr.Active = false
				ptr.Parent = root
			else
				ptr = frame(root, name .. "Pointer", 0, 0, 0, 0)
				ptr.BackgroundColor3 = Color3.new(1, 1, 1)
			end
			ptr.AnchorPoint = Vector2.new(0.5, 0.5)
			ptr.Visible = false
			ptr.ZIndex = 2
			local grad = Instance.new("UIGradient")
			grad.Parent = ptr
			local edge = round(frame(root, name .. "Edge", 0, 0, 2 * sr, 2 * sr))
			edge.Visible = false
			edge.ZIndex = 2
			local centre = round(frame(root, name .. "Centre", el.cx - sr, el.cy - sr, 2 * sr, 2 * sr))
			centre.BackgroundColor3 = sty.inner
			centre.ZIndex = 3
			self.speed = { el = el, style = sty, r = r, sr = sr, ptr = ptr, grad = grad, edge = edge, len = 0, angle = nil }
		else
			local k = { el = el, parts = {}, down = false, shift = false }
			local rc = el.rect
			local box = frame(root, "Key" .. tostring(el.id), rc.x, rc.y, rc.w, rc.h)
			local strips = el.poly and Overlay.strips(el.poly)
			if strips then
				box.BackgroundTransparency = 1
				for i, s in ipairs(strips) do
					k.parts[#k.parts + 1] = frame(box, "S" .. i, s.x - rc.x, s.y - rc.y, s.w, s.h)
				end
			else
				k.parts[1] = box
				local st = Instance.new("UIStroke")
				st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				st.Parent = box
				k.stroke = st
			end
			if opts.image then
				local img = Instance.new("ImageLabel")
				img.Name = "Picture"
				img.BackgroundTransparency = 1
				img.Size = UDim2.fromScale(1, 1)
				img.Visible = false
				img.Parent = box
				k.img = img
			end
			local tl = Instance.new("TextLabel")
			tl.Name = "Text" .. tostring(el.id)
			tl.BackgroundTransparency = 1
			tl.AnchorPoint = Vector2.new(0.5, 0.5)
			tl.Position = UDim2.fromOffset(el.tx, el.ty)
			tl.Size = UDim2.fromOffset(rc.w, rc.h)
			tl.TextWrapped = false
			pcall(function() tl.AutoLocalize = false end)
			tl.ZIndex = 3
			tl.Parent = root
			k.label = tl
			self.keys[#self.keys + 1] = k
			self:paint(k)
		end
	end
	root.Parent = parent
	return self
end

-- the background's colour / see-through
function Overlay:paintBackground()
	local look = self.look
	local col = look.colors
	local bg, keep = col and col.bg or self.model.background, 1
	if look.removeGreen and not col then
		local r, g, b
		r, g, b, keep = Png.keyColor(math.floor(bg.R * 255 + 0.5), math.floor(bg.G * 255 + 0.5), math.floor(bg.B * 255 + 0.5))
		bg = Color3.fromRGB(r, g, b)
	end
	self.root.BackgroundColor3 = bg
	self.root.BackgroundTransparency = 1 - (1 - (look.bgT or 0)) * keep
	if self.bgImage then self.bgImage.ImageTransparency = look.bgT or 0 end
end

-- a new look (colours / see-through): the background and every key repainted
function Overlay:setLook(look)
	self.look = look or {}
	self:paintBackground()
	for _, k in ipairs(self.keys) do self:paint(k) end
end

-- the key's colours / picture / text for its state
function Overlay:paint(k)
	local st = k.down and k.el.pressed or k.el.loose
	local look = self.look
	local col = look.colors
	local bg = col and (k.down and col.pressed or col.key) or st.bg
	local keyT = look.keyT or 0
	for _, p in ipairs(k.parts) do p.BackgroundColor3 = bg end
	if k.stroke then
		k.stroke.Color = st.outline
		k.stroke.Thickness = st.outlineWidth
		k.stroke.Enabled = st.showOutline
	end
	if k.img then
		local asset = st.image and self.opts.image(st.image)
		k.img.Visible = asset ~= nil
		if asset then
			k.img.Image = asset
			k.img.ImageTransparency = keyT
			for _, p in ipairs(k.parts) do p.BackgroundTransparency = 1 end
		else
			for _, p in ipairs(k.parts) do p.BackgroundTransparency = keyT end
		end
	else
		for _, p in ipairs(k.parts) do p.BackgroundTransparency = keyT end
	end
	local lb = k.label
	lb.TextColor3 = col and (k.down and col.pressedText or col.text) or st.text
	lb.TextSize = st.font.px
	-- (NohBoard Font: another font family, the style's bold / italic kept)
	local face = fontFace(look.font and { roblox = look.font, bold = st.font.bold, italic = st.font.italic } or st.font)
	if face then lb.FontFace = face end
	lb.Text = k.shift and k.el.shiftText or k.el.text
	self.writes = self.writes + 1
end

-- held: the recorded ids held; wheel: { y = 1 / -1 / nil, x = ... } scrolled lately; vx, vy: mouse px / s;
-- caps: Caps Lock on (a key marked ChangeOnCaps shows its shift text, or its own text with Shift held too, as NohBoard)
function Overlay:update(held, wheel, vx, vy, caps)
	local shiftHeld = held[SHIFT_IDS[1]] == true or held[SHIFT_IDS[2]] == true
	for _, k in ipairs(self.keys) do
		local el = k.el
		local down
		if el.kind == "scroll" then
			down = wheel ~= nil and wheel[el.axis] == el.dir
		else
			down = Layout.down(el, held)
		end
		local shift = shiftHeld
		if caps and el.changeOnCaps then shift = not shift end
		if down ~= k.down or shift ~= k.shift then
			k.down, k.shift = down, shift
			self:paint(k)
		end
	end
	local sp = self.speed
	if sp then
		vx, vy = vx or 0, vy or 0
		local r = sp.r
		-- (NohBoard: (int) Min(Radius, sensitivity x speed x Radius), speed in px / ms)
		local len = math.floor(math.min(r, SENSITIVITY * math.sqrt(vx * vx + vy * vy) / 1000 * r))
		local angle = len > 0 and math.atan2(vy, vx) or nil
		if angle then angle = math.floor(math.deg(angle) * 4 + 0.5) / 4 end -- (a quarter degree is plenty)
		if len ~= sp.len or angle ~= sp.angle then
			sp.len, sp.angle = len, angle
			local show = len > 0
			sp.ptr.Visible = show
			sp.edge.Visible = show
			if show then
				local a, el, sty = math.rad(angle), sp.el, sp.style
				local k = len / r
				local c1, o = sty.inner, sty.outer
				local function mix(x, y) return math.floor((x * (1 - k) + y * k) * 255) end
				local c2 = Color3.fromRGB(mix(c1.R, o.R), mix(c1.G, o.G), mix(c1.B, o.B))
				local ca, sa = math.cos(a), math.sin(a)
				sp.ptr.Size = UDim2.fromOffset(len, math.ceil(2 * len * math.sin(HALF_WEDGE)))
				sp.ptr.Position = UDim2.fromOffset(math.floor(el.cx + ca * len / 2 + 0.5), math.floor(el.cy + sa * len / 2 + 0.5))
				sp.ptr.Rotation = angle
				sp.grad.Color = ColorSequence.new(c1, c2)
				sp.edge.BackgroundColor3 = c2
				sp.edge.Position = UDim2.fromOffset(math.floor(el.cx + ca * r + 0.5) - sp.sr, math.floor(el.cy + sa * r + 0.5) - sp.sr)
			end
			self.writes = self.writes + 1
		end
	end
end

-- NohBoard's mouse speed smoothing (MouseState): the way moved over each SAMPLE s is one sample (px / s), the speed
-- shown is the average of the last SAMPLES (so one jump fades out over SAMPLES samples)
local Sampler = {}
Sampler.__index = Sampler
Overlay.SAMPLE, Overlay.SAMPLES = SAMPLE, SAMPLES
function Overlay.sampler()
	local s = setmetatable({}, Sampler)
	s:reset()
	return s
end
function Sampler:reset()
	self.dx, self.dy, self.t, self.ring, self.at = 0, 0, 0, {}, 0
	for i = 1, SAMPLES do self.ring[i] = { 0, 0 } end
end
function Sampler:add(dx, dy, dt)
	if not (dt and dt > 0) then return end
	self.dx, self.dy, self.t = self.dx + (dx or 0), self.dy + (dy or 0), self.t + dt
	if self.t >= SAMPLE - 1e-9 then
		self.at = self.at % SAMPLES + 1
		self.ring[self.at] = { self.dx / self.t, self.dy / self.t }
		self.dx, self.dy, self.t = 0, 0, 0
	end
end
function Sampler:value()
	local x, y = 0, 0
	for _, s in ipairs(self.ring) do x, y = x + s[1], y + s[2] end
	return x / SAMPLES, y / SAMPLES
end

function Overlay:destroy()
	if self.root then self.root:Destroy() end
	self.root, self.keys, self.speed = nil, {}, nil
end

return Overlay
