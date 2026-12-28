-- ================================================================================================
--  PREDICT  (TASpectrum persist, file format v7): what a frame's number most likely is, worked out from the numbers
--  before it and beside it, so the file only holds how far off that was (mostly nothing at all):
--    LAST    the frame before's                        LINE    going on as it did from the frame before to that one
--    EASE    the same, slowing down (a zoom's spring)   SUM     the frame before's time and this frame's length
--    MOVE    the frame before's place and the speed     THIRD   a direction's third number from its two others
--    CROSS   a body's back from its right and up        LEVEL   a camera that isn't tilted sideways, from where it looks
--    SEAT    the camera's place from the body's, its zoom and where it looks
--    SHARE   the mouse as a share of the window, from its pixels
--    WHOLE   the frame before's, and the change counted in whole numbers (pixels)
--  Every device works out the very same (whole numbers). Predict.ways gives the ways to try for a number of a column,
--  Predict.make the function(i) for one. A way never changes: a file made with it
--  would read as something else. A new idea is a new number at the end.
-- ================================================================================================
local Predict = {}

Predict.LAST, Predict.LINE, Predict.EASE, Predict.SUM, Predict.MOVE, Predict.THIRD, Predict.CROSS, Predict.LEVEL, Predict.SEAT, Predict.SHARE, Predict.WHOLE =
	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10

-- (columns written in this order: a way may only use what is read before it; the rest after them)
Predict.ORDER = { "FrameTime", "TotalTime", "Lin", "Cframe", "Zoom", "CamCframe", "Mouse" }
-- (and the numbers of a frame in this one. A CFrame's: 1 - 3 its place, then its rows: right, up, back)
local PLACE_LAST = { 4, 7, 10, 5, 8, 11, 6, 9, 12, 1, 2, 3 }
local LOOK_FIRST = { 6, 9, 12, 4, 5, 7, 8, 10, 11, 1, 2, 3 }
function Predict.parts(col)
	if col.width == 12 then return col.name == "CamCframe" and LOOK_FIRST or PLACE_LAST end
	local out = {}
	for k = 1, col.width do out[k] = k end
	return out
end

local USUAL = { Predict.LAST, Predict.LINE }
local WAYS = {
	TotalTime = { { Predict.SUM, Predict.LAST } },
	Zoom = { { Predict.LAST, Predict.LINE, Predict.EASE } },
	Mouse = { { Predict.WHOLE, Predict.LAST }, { Predict.WHOLE, Predict.LAST }, { Predict.SHARE, Predict.LAST }, { Predict.SHARE, Predict.LAST } },
	Cframe = { [10] = { Predict.THIRD, Predict.LAST, Predict.LINE } },
	CamCframe = { [12] = { Predict.LAST, Predict.LINE, Predict.THIRD } },
}
for k = 1, 3 do
	WAYS.Cframe[k] = { Predict.MOVE, Predict.LAST, Predict.LINE }
	WAYS.Cframe[3 + 3 * k] = { Predict.CROSS, Predict.LAST }
	WAYS.CamCframe[k] = { Predict.SEAT, Predict.LAST, Predict.LINE }
	WAYS.CamCframe[1 + 3 * k], WAYS.CamCframe[2 + 3 * k] = { Predict.LEVEL, Predict.LAST }, { Predict.LEVEL, Predict.LAST }
end
-- (the ways worth trying for number k of a column)
function Predict.ways(col, k)
	local w = WAYS[col.name]
	return w and w[k] or USUAL
end

-- (what a change of 1 is of a number: a thousandth)
function Predict.scale(way) return way == Predict.WHOLE and 1 or 1000 end

local readf64, sqrt, floor = buffer.readf64, math.sqrt, math.floor

-- number k of column col the way `way`: function(i) -> the number frame i most likely has; nil: this way isn't there for it.
-- have(name, kind, width): the column of that name when it is in the file too.
-- Worked out in whole thousandths (times: millionths) and rounded to them here: products of whole numbers are exact, so a
-- device that multiplies and adds in one go gets the same
function Predict.make(way, col, k, have)
	local buf, stride, off = col.buf, col.stride, (k - 1) * 8
	-- (part of frame i, in thousandths)
	local function at(i, part) return floor(readf64(buf, (i - 1) * stride + (part - 1) * 8) * 1000 + 0.5) end
	if way == Predict.LAST or way == Predict.WHOLE then
		return function(i) return i > 1 and readf64(buf, (i - 2) * stride + off) or 0 end
	elseif way == Predict.LINE then
		return function(i)
			if i < 3 then return i == 2 and readf64(buf, off) or 0 end
			return (2 * at(i - 1, k) - at(i - 2, k)) / 1000
		end
	elseif way == Predict.EASE then
		return function(i)
			if i < 3 then return i == 2 and readf64(buf, off) or 0 end
			local v = at(i - 1, k)
			return (v + floor((v - at(i - 2, k)) * 9 / 10 + 0.5)) / 1000
		end
	elseif way == Predict.SUM then
		local dt = have("FrameTime", "f64", 1)
		if not dt then return nil end
		return function(i)
			local before = i > 1 and floor(readf64(buf, (i - 2) * stride + off) * 1000000 + 0.5) or 0
			return (before + floor(readf64(dt.buf, (i - 1) * dt.stride) * 1000000 + 0.5)) / 1000000
		end
	elseif way == Predict.MOVE then
		local dt, v = have("FrameTime", "f64", 1), have("Lin", "f64", 3)
		if not dt or not v or k > 3 then return nil end
		return function(i)
			local step = floor(readf64(dt.buf, (i - 1) * dt.stride) * 1000000 + 0.5) * floor(readf64(v.buf, (i - 1) * v.stride + off) * 1000 + 0.5)
			return ((i > 1 and at(i - 1, k) or 0) + floor(step / 1000000 + 0.5)) / 1000
		end
	elseif col.width == 12 and way == Predict.THIRD and k >= 10 then
		return function(i)
			local a, b = at(i, k - 6), at(i, k - 3)
			local left = 1000000 - a * a - b * b
			local v = left > 0 and floor(sqrt(left) + 0.5) / 1000 or 0
			return i > 1 and at(i - 1, k) < 0 and -v or v
		end
	elseif col.width == 12 and way == Predict.CROSS and k >= 6 and k % 3 == 0 then
		local p, q = k == 6 and 7 or k == 9 and 10 or 4, k == 6 and 10 or k == 9 and 4 or 7
		return function(i) return floor((at(i, p) * at(i, q + 1) - at(i, q) * at(i, p + 1)) / 1000 + 0.5) / 1000 end
	elseif col.width == 12 and way == Predict.LEVEL and k >= 4 and k % 3 ~= 0 then
		if k == 7 then return function() return 0 end end
		return function(i)
			local x, y, z = at(i, 6), at(i, 9), at(i, 12)
			local h = sqrt(x * x + z * z)
			if k == 8 or h < 1 then return floor(h + 0.5) / 1000 end
			if k == 4 then return floor(z * 1000 / h + 0.5) / 1000 elseif k == 10 then return floor(-x * 1000 / h + 0.5) / 1000 end
			return floor(-y * (k == 5 and x or z) / h + 0.5) / 1000
		end
	elseif col.width == 12 and way == Predict.SEAT and k <= 3 then
		local body, zoom = have("Cframe", "f64", 12), have("Zoom", "f64", 1)
		if not body or not zoom then return nil end
		local back = 3 + 3 * k
		local function out(i)
			local away = floor(readf64(zoom.buf, (i - 1) * zoom.stride) * 1000 + 0.5) * at(i, back)
			return floor(readf64(body.buf, (i - 1) * body.stride + off) * 1000 + 0.5) + floor(away / 1000 + 0.5)
		end
		return function(i) return (i > 1 and at(i - 1, k) - out(i - 1) + out(i) or out(i)) / 1000 end
	elseif way == Predict.SHARE and col.width == 4 and k >= 3 then
		local window = have("Viewport", "list", 1)
		if not window then return nil end
		local size, seen = nil, 0
		return function(i)
			if i <= seen then size, seen = nil, 0 end
			for f = seen + 1, i do
				local v = window.list[f]
				if v ~= nil then size = type(v) == "table" and v[k - 2] or nil end
			end
			seen = i
			if type(size) ~= "number" or not (size > 0) then return 0.5 end
			return math.clamp(floor(readf64(buf, (i - 1) * stride + off - 16) + 0.5) / size, 0, 1)
		end
	end
	return nil
end

return Predict
