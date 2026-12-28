-- ================================================================================================
-- TASpectrum, phase 3 / 3.5: file formats v7 and v6 (header, columns, meta), LZ4 with and without the executor's
-- functions (run once per line of tests3/codec6.variants)
-- ================================================================================================
check(boot(3), "boots")
local Timeline = __T3("engine/timeline")
local Codec6 = __T3("persist/codec6")
local Lz4 = __T3("persist/lz4")
VARIANT = VARIANT or "plain"

local function deepEqual(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) == "number" then
		if a ~= a then return b ~= b end
		if a == 0 and b == 0 then return 1 / a == 1 / b end
		return a == b
	end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not deepEqual(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function r1000(x) return math.floor(x * 1000 + 0.5) / 1000 end

-- a timeline like a recorded one: rounded positions (random walk), constant stretches, rare list data,
-- a few special numbers
local function makeTimeline(n, seed)
	local tl = Timeline.new()
	tl:addColumn("FrameTime", "f64", 1, { key = "FrameTime" })
	tl:addColumn("Cframe", "f64", 12, { key = "Cframe" })
	tl:addColumn("Lin", "f64", 3, { key = "Velocity", sub = "Linear" })
	tl:addColumn("State", "u8", 1, { key = "State" })
	tl:addColumn("Odd", "f64", 1, nil)
	tl:addColumn("Signs", "f64", 1, nil) -- (0 then -0: an unchanged-looking value that isn't)
	tl:addColumn("Input", "list", 1, { key = "Input" })
	tl:addColumn("Died", "list", 1, { key = "Died" })
	local rnd = Random.new(seed or 7)
	local px, py, pz = 0, 3, 0
	for i = 1, n do
		tl:append()
		tl:set("FrameTime", i, 1, math.floor(1 / 240 * 1e6 + 0.5) / 1e6)
		if i % 50 < 30 then
			px, pz = px + rnd:NextNumber() * 0.07, pz - rnd:NextNumber() * 0.05
		end
		tl:setN("Cframe", i, r1000(px), r1000(py), r1000(pz), 1, 0, 0, 0, 1, 0, 0, 0, 1)
		tl:setN("Lin", i, r1000(rnd:NextNumber() * 16), 0, -0.0)
		tl:set("State", i, 1, (i % 97 == 0) and 3 or 8)
		local odd = ({ 0 / 0, -0.0, 1e300, math.huge, 1 / 3 })[i % 5 + 1]
		tl:set("Odd", i, 1, odd)
		tl:set("Signs", i, 1, (i % 2 == 0) and 0 or -0.0)
		if i % 7 == 0 then tl:setList("Input", i, { { "W", 1 }, { "Space", i % 2 } }) end
		if i == n - 3 then tl:setList("Died", i, true) end
		tl:setFilled(i)
	end
	return tl
end

local function rawBytesPerFrame(tl)
	local b = 0
	for _, col in ipairs(tl.order) do
		if col.buf and col.name ~= "_filled" then b = b + col.stride end
	end
	return b
end

-- every column of a in b, byte for byte (lists equal)
local function sameBits(a, b)
	if a:count() ~= b:count() then return false, "count " .. b:count() end
	for _, col in ipairs(a.order) do
		if col.name ~= "_filled" then
			local other = b.cols[col.name]
			if not other then return false, "no column " .. col.name end
			if col.buf then
				local n = a:count() * col.stride
				if buffer.readstring(col.buf, 0, n) ~= buffer.readstring(other.buf, 0, n) then return false, "bytes of " .. col.name end
			else
				for i = 1, a:count() do
					if not deepEqual(col.list[i], other.list[i]) then return false, "list " .. col.name .. " frame " .. i end
				end
			end
		end
	end
	for i = 1, b:count() do
		if not b:isFilled(i) then return false, "frame " .. i .. " not filled" end
	end
	return true
end

-- runs f(...) on a thread of its own (the codec yields every 2000 frames, like a save in the game) and
-- steps the mock until it ends; returns pcall's results
local function inThread(f, ...)
	local args, n = { ... }, select("#", ...)
	local res
	local co = coroutine.create(function() res = table.pack(pcall(f, table.unpack(args, 1, n))) end)
	coroutine.resume(co)
	local guard = 0
	while coroutine.status(co) ~= "dead" and guard < 100000 do
		M.step(1 / 60)
		guard = guard + 1
	end
	return table.unpack(res, 1, res.n)
end
local function encode(...) local ok, v = inThread(Codec6.encode, ...); assert(ok, v); return v end
local function decode(...) local ok, v = inThread(Codec6.decode, ...); assert(ok, v); return v end
local function tryDecode(...) return inThread(Codec6.decode, ...) end

local N = 5000
local tl = makeTimeline(N)
tl.meta = { created = 1761400000, v2kit = { version = 1, keys = { { 1, "a" } } } }
local hdr = { frames = N, length = 20.8, created = 1, saved = 2, script = "3.0.0-dev", place = 72164126024589, kit = 1,
	speedHack = 0, name = "x" }

section("round trip [" .. VARIANT .. "]")
local data = encode(tl, hdr)
eq(data:sub(1, 5), "HTAS\7", "magic and version 7")
eq(string.byte(data, 6), 2, "the body is deflate (pure Luau: with or without the executor's LZ4)")
local back = Timeline.newLike(tl)
local h2 = decode(data, back)
local same, why = sameBits(tl, back)
check(same, "every column bit for bit (NaN, -0, inf too) " .. tostring(why))
check(deepEqual(back.meta, tl.meta), "meta")
check(deepEqual(h2, hdr), "decode returns the header")
check(#data < 0.25 * N * rawBytesPerFrame(tl), "smaller than a quarter of the raw columns (" .. #data .. " bytes, raw " .. N * rawBytesPerFrame(tl) .. ")")

section("older files: an LZ4 body (3.0.0) and an unpacked one still load [" .. VARIANT .. "]")
do
	local Bytes = __T3("persist/bytes")
	local Deflate = __T3("persist/deflate")
	-- the same file with its body packed another way
	local function repack(packing)
		local r = Bytes.reader(data)
		r:raw(5)
		r:u8()
		local hl = r:varint()
		local header = r:raw(hl)
		local rawLen = r:varint()
		local okD, raw = inThread(Deflate.decompress, string.sub(data, r:pos()), rawLen)
		assert(okD, raw)
		local body = raw
		if packing == 1 then body = Lz4.compress(raw) end
		if not body then return nil end
		local w = Bytes.writer()
		w:raw("HTAS")
		w:u8(7)
		w:u8(packing)
		w:varint(hl)
		w:raw(header)
		w:varint(rawLen)
		w:raw(body)
		return w:tostring()
	end
	local plainFile = repack(0)
	local b0 = Timeline.newLike(tl)
	decode(plainFile, b0)
	check((sameBits(tl, b0)), "an unpacked body")
	local lz = repack(1)
	if lz then
		local b1 = Timeline.newLike(tl)
		decode(lz, b1)
		check((sameBits(tl, b1)), "an LZ4 body")
		check(#data < #lz * 0.85, "deflate is smaller than LZ4 (" .. #data .. " vs " .. #lz .. ")")
	end
	local bad = "HTAS\7\3" .. data:sub(7)
	local okB, errB = tryDecode(bad, Timeline.newLike(tl))
	check(not okB and tostring(errB):find("packing") ~= nil, "an unknown packing errors: " .. tostring(errB))
end

section("rounded values that change every frame take about 2 bytes [" .. VARIANT .. "]")
do
	local walk = Timeline.new()
	walk:addColumn("P", "f64", 3, nil)
	local rnd = Random.new(3)
	local x, y, z = 0, 0, 0
	for i = 1, N do
		walk:append()
		x, y, z = x + rnd:NextNumber() * 0.2 - 0.1, y + rnd:NextNumber() * 0.1, z - rnd:NextNumber() * 0.3
		walk:setN("P", i, r1000(x), r1000(y), r1000(z))
	end
	local d = encode(walk, {})
	check(#d < 2.1 * 3 * N, "about 2 bytes a value at most (" .. string.format("%.2f", #d / (3 * N)) .. ")")
	local wb = Timeline.newLike(walk)
	decode(d, wb)
	check((sameBits(walk, wb)), "and exact")
end

local V6_FILE = table.concat({
	"4854415306021807000206046e616d6506036f6c6406066672616d6573033c8916ed943168135118c7efff7defee2a5470e8e0e8247471",
	"548498822da2107048c4a520213925d0845253e9a487448810a54ac5a847ad78e229453364b862b127049b21c3811132dc902143945002",
	"46cc50a889041189b4da41c1fcdef0feef7bffef7bbcc7e31bda7362261cd742b1b8068cf95752843f47193fdf2d86614339e79225ea9c",
	"1396d8971607e61c9ee722ef6f92cd363954e92ea94816725ce1b4a842879463a90f9670694964a93b8ae4a0ce0e9ae4775ea19f7b8784",
	"9219aa516864a4402d78e433a940291848064c3450c3640979041a88b610985aee7bd2548d260db4a8d12964d2c470818e39fe7ec61de2",
	"fbf5d6f6fcbde4c1a57f1b0ec412e0abca13588b22b3b7f496eb972aafe13ea2e2b8f9199bcfd91bd50b4a79ce7045f60ef4359137b8fc",
	"18edc3d9430b2b643729f585f4d1769333d7515d47c3ef3e84778fd337616ec13e38ff547839a1dbd4b82bea39a5b08ad206ccdb64dd90",
	"cd07c23b5ef900778dcaf779f323a54daed9547dc7fa2d981becbc14abeac235ae9eb4f2ec65e4527c29b2ab973204f5943e1003f19390",
	"83c9705223f88676019f8e468145f1e3573366a5b4af76e4722fd2bc4267bef17eac17696f0dccff95590ec62e242e022f6899be274a03",
	"b59d924f25a667938c371852555249c15986d499e5e07438a275b4d437de49fed7fc6222a645198ca3a44a50d4c88cd6e93e51769e7d5a",
	"57be02",
})

section("a version 6 file (saved before 3.5) loads bit for bit [" .. VARIANT .. "]")
do
	local old = (V6_FILE:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end))
	eq(old:sub(1, 5), "HTAS\6", "it is one")
	local want = makeTimeline(60)
	local got = Timeline.newLike(want)
	local h = decode(old, got)
	local ok, w = sameBits(want, got)
	check(ok, "every column " .. tostring(w))
	eq(h.name, "old", "its header")
	eq(got.meta.created, 1761400000, "its meta")
	local again = Timeline.newLike(want)
	decode(encode(got, {}), again)
	check((sameBits(want, again)), "and saved again, as version 7")
end

section("a run as the script records it: the numbers that follow from others take hardly anything [" .. VARIANT .. "]")
do
	-- (a body that walks, turns and jumps, a camera round it, the mouse moving, a zoom going out)
	local run = Timeline.new()
	for _, c in ipairs({ { "FrameTime", 1 }, { "TotalTime", 1 }, { "CamCframe", 12 }, { "Zoom", 1 }, { "Cframe", 12 }, { "Lin", 3 }, { "Mouse", 4 } }) do
		run:addColumn(c[1], "f64", c[2], nil)
	end
	run:addColumn("Viewport", "list", 1, nil)
	local rnd = Random.new(5)
	local pos, vy, yaw, pitch, total, zoom, mx, my = Vector3.new(10, 5, 3), 0, 0, -0.3, 0, 8, 400, 300
	local W, H = 1920, 1009
	local function c12(cf) local o = { cf:GetComponents() } for k = 1, 12 do o[k] = r1000(o[k]) end return o end
	for i = 1, 3000 do
		local dt = math.floor((1 / 240 + rnd:NextNumber(-1, 1) * 2e-4) * 1e6 + 0.5) / 1e6
		total = math.floor((total + dt) * 1e6 + 0.5) / 1e6
		yaw, pitch = yaw + rnd:NextNumber(0, 0.03), math.clamp(pitch + rnd:NextNumber(-0.01, 0.01), -1, 1)
		vy = i % 200 == 0 and 50 or math.max(-60, vy - 196.2 * dt)
		local v = Vector3.new(math.sin(yaw) * 16, vy, math.cos(yaw) * 16)
		pos = pos + v * dt
		zoom = 8 + (zoom - 8) * 0.9
		if i % 300 == 0 then zoom = 15 end
		mx, my = math.clamp(mx + rnd:NextInteger(-9, 9), 0, W), math.clamp(my + rnd:NextInteger(-9, 9), 0, H)
		if i == 2000 then W, H = 1280, 720 end
		run:append()
		run:set("FrameTime", i, 1, dt)
		run:set("TotalTime", i, 1, total)
		run:setN("Lin", i, r1000(v.X), r1000(v.Y), r1000(v.Z))
		run:setN("Cframe", i, table.unpack(c12(CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0.02, 0, 0.01))))
		run:setN("CamCframe", i, table.unpack(c12(CFrame.new(pos + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, yaw + 0.4, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, zoom))))
		run:set("Zoom", i, 1, r1000(zoom))
		run:setN("Mouse", i, mx, my, math.clamp(mx / W, 0, 1), math.clamp(my / H, 0, 1))
		if i == 1 or i == 2000 then run:setList("Viewport", i, { W, H }) end
	end
	local all = encode(run, {})
	local got = Timeline.newLike(run)
	decode(all, got)
	local ok, w = sameBits(run, got)
	check(ok, "exact " .. tostring(w))
	-- (what a column takes: the file without it is that much smaller)
	local function cost(name)
		local less = Timeline.new()
		for _, col in ipairs(run.order) do if col.name ~= "_filled" and col.name ~= name then less:addColumn(col.name, col.kind, col.width, nil) end end
		for i = 1, run:count() do
			less:append()
			for _, col in ipairs(less.order) do
				if col.name ~= "_filled" then
					if col.kind == "list" then less:setList(col.name, i, run:getList(col.name, i)) else less:setN(col.name, i, run:getN(col.name, i)) end
				end
			end
		end
		return (#all - #encode(less, {})) / run:count()
	end
	local mouse, time, zooms = cost("Mouse"), cost("TotalTime"), cost("Zoom")
	check(mouse < 1.6, string.format("the moving mouse: %.2f bytes a frame (17 as version 6 held it)", mouse))
	check(time < 0.05, string.format("the time so far: %.3f", time))
	check(zooms < 0.4, string.format("a zoom going out: %.2f", zooms))
	check(#all / run:count() < 26, string.format("all of it: %.1f bytes a frame", #all / run:count()))
end

section("the header alone [" .. VARIANT .. "]")
check(deepEqual(Codec6.readHeader(data .. "garbage-after"), hdr), "header with anything after it")
check(deepEqual(Codec6.readHeader(data:sub(1, 256)), hdr), "header from the first 256 bytes")
local hNil, hErr = Codec6.readHeader(data:sub(1, 10))
check(hNil == nil and type(hErr) == "string", "10 bytes: nil and a message")
local hNil2 = Codec6.readHeader("HTAS\5\1abc")
eq(hNil2, nil, "a V2 file has no v6 header")

section("damaged files [" .. VARIANT .. "]")
do
	local allFail = true
	for cut = 7, #data - 1, 97 do
		local ok = tryDecode( data:sub(1, cut), Timeline.newLike(tl))
		if ok then allFail = false; check(false, "cut at " .. cut .. " decoded") break end
	end
	check(allFail, "every cut file errors")
	check(not tryDecode("HTAS" .. data:sub(6), Timeline.newLike(tl)), "a version 5 label is not read as v6")
	local ok7, err7 = tryDecode( "HTAS\8" .. data:sub(6), Timeline.newLike(tl))
	check(not ok7 and tostring(err7):find("unsupported") ~= nil, "version 8: " .. tostring(err7))
	check(not tryDecode("HTAS\6" .. data:sub(6), Timeline.newLike(tl)), "nor is it read as version 6")
	check(not tryDecode( "NOPE" .. data:sub(5), Timeline.newLike(tl)), "wrong magic")
	check(not tryDecode( data .. "x", Timeline.newLike(tl)), "bytes after the end")
	-- a header claiming more frames than allowed
	local big = encode(Timeline.new(), { frames = 0 })
	check(tryDecode( big, Timeline.new()), "an empty run decodes")
end

section("columns the timeline doesn't have, columns with another shape [" .. VARIANT .. "]")
do
	local plain = Timeline.new()
	plain:addColumn("FrameTime", "f64", 1, { key = "FrameTime" })
	decode(data, plain)
	check(plain.cols.Cframe ~= nil and plain.cols.Cframe.width == 12, "a column only the file has is added")
	local again = encode(plain, hdr)
	local back2 = Timeline.newLike(tl)
	decode(again, back2)
	check((sameBits(tl, back2)), "and saved again, it round-trips")
	local wrong = Timeline.new()
	wrong:addColumn("Cframe", "f64", 3, nil)
	local okW, errW = tryDecode( data, wrong)
	check(not okW and tostring(errW):find("different shape") ~= nil, "a column with another width errors")
	local missing = Timeline.newLike(tl)
	missing:addColumn("Later", "f64", 2, nil)
	decode(data, missing)
	eq(missing:get("Later", N, 2), 0, "a timeline column the file lacks stays zero")
end

section("yielding and progress [" .. VARIANT .. "]")
do
	local calls, last = 0, nil
	local yields = 0
	local co = coroutine.create(function()
		return Codec6.encode(tl, hdr, function(done, total) calls = calls + 1; last = { done, total } end)
	end)
	local ok, res = coroutine.resume(co)
	local guard = 0
	while coroutine.status(co) ~= "dead" and guard < 10000 do
		yields = yields + 1
		M.step(1 / 60)
		guard = guard + 1
	end
	check(yields >= 2, "encoding 5000 frames yields at least twice (" .. yields .. ")")
	check(last and last[1] == N and last[2] == N, "progress ends at (5000, 5000)")
	check(calls >= 3, "progress called every 2000 frames (" .. calls .. ")")
end

section("LZ4 [" .. VARIANT .. "]")
do
	local s = string.rep("abcdefgh", 1000) .. "xyz"
	local c = Lz4.compress(s)
	if VARIANT == "nocompress" then
		eq(c, nil, "no lz4compress: nil")
	else
		check(type(c) == "string" and #c < #s, "compresses")
		eq(Lz4.decompress(c, #s), s, "decompresses")
		check(not pcall(Lz4.decompress, c, #s + 1), "another size errors")
	end
	-- the Lua fallback on its own (a block from the mock's compressor)
	local block = M.LZ4.compress(s)
	eq(Lz4.fallback(block, #s), s, "fallback decoder")
	check(not pcall(Lz4.fallback, block:sub(1, #block - 3), #s), "fallback: a cut block errors")
end
finish()
