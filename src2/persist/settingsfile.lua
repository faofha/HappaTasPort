-- ================================================================================================
--  SETTINGSFILE  (TASpectrum persist): TASpectrum/Settings3.json, TASpectrum's settings and keys
--    { format = "TASpectrum settings", version = 1, settings = { [key] = value }, controls = { [control] = key },
--      profiler = table? (the MicroProfiler's own data, kept for phase 6),
--      ui = { themes = { [name] = { [key] = value } }, layout = { ["WxH"] = { [window] = rect } },
--             recentColors = { "#RRGGBB", ... } } (the interface's own data, phase 5a) }
--  The first start converts V2's TASpectrum/Settings.json (V2 names -> keys; names TASpectrum doesn't
--  have, the old sound settings too, are left out; values sanitised like V2) and writes Settings3.json.
--  Settings.json itself is never written: V2 (wow) still uses it until the switch-over.
--  A Settings3.json that can't be read is kept as Settings3.damaged.json. Changes are saved together 0.4 s
--  after the first one (like V2's queueSave), and at once on Unload when a save is waiting.
-- ================================================================================================
local Env = import("platform/env")
local Settings = import("engine/settings")
local Controls = import("engine/controls")
local Keys = import("engine/keys")

local SettingsFile = {}
SettingsFile.__index = SettingsFile

local ROOT = "TASpectrum"
local V3_PATH = ROOT .. "/Settings3.json"
local V2_PATH = ROOT .. "/Settings.json"
local DAMAGED = ROOT .. "/Settings3.damaged.json"
local FORMAT = "TASpectrum settings"
local OLD_FORMAT = "HappaTAS3 settings" -- (written before the rename)
local DELAY = 0.4

function SettingsFile.new(files, settings, controls, life)
	local self = setmetatable({ files = files, settings = settings, controls = controls, http = Env.svc("HttpService"),
		queued = false, loading = false, closed = false, profiler = nil, ui = nil }, SettingsFile)
	local offs = {
		settings:onAny(function() self:queue() end),
		controls:changed(function() self:queue() end),
	}
	if life then
		life:own(function()
			self:flush()
			self.closed = true
			for _, off in ipairs(offs) do off() end
		end)
	end
	return self
end

local function decode(self, raw)
	if not raw or not self.http then return nil end
	local ok, t = pcall(self.http.JSONDecode, self.http, raw)
	if ok and type(t) == "table" then return t end
	return nil
end

-- the interface's data as read from a file: only tables where tables belong, only real colours, at most 8
local MAX_RECENT = 8
local function cleanUi(t)
	local ui = { themes = {}, layout = {}, recentColors = {}, bar = { lanes = false }, open = {},
		inspector = { hidden = {}, collapsed = {}, closed = {} }, classic = { menu = {} } }
	if type(t) ~= "table" then return ui end
	if type(t.bar) == "table" then ui.bar.lanes = t.bar.lanes == true end
	-- (the classic menu's place per screen size: { x, y } numbers)
	if type(t.classic) == "table" and type(t.classic.menu) == "table" then
		for key, p in pairs(t.classic.menu) do
			if type(key) == "string" and type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
				ui.classic.menu[key] = { x = p.x, y = p.y }
			end
		end
	end
	if type(t.open) == "table" then
		for id, on in pairs(t.open) do
			if type(id) == "string" and type(on) == "boolean" then ui.open[id] = on end
		end
	end
	if type(t.inspector) == "table" then
		for _, part in ipairs({ "hidden", "collapsed" }) do
			local src = t.inspector[part]
			if type(src) == "table" then
				for key, on in pairs(src) do
					if type(key) == "string" and on == true then ui.inspector[part][key] = true end
				end
			end
		end
		-- (closed: what the small Inspector shows, on or off per value; before 3.5 a pinned value)
		if type(t.inspector.pinned) == "table" then
			for key, on in pairs(t.inspector.pinned) do
				if type(key) == "string" and on == true then ui.inspector.closed[key] = true end
			end
		end
		if type(t.inspector.closed) == "table" then
			for key, on in pairs(t.inspector.closed) do
				if type(key) == "string" and type(on) == "boolean" then ui.inspector.closed[key] = on end
			end
		end
	end
	-- (the Compact interface's window, V3.1: rect numbers, tab, Library panel open, folded)
	if type(t.compact) == "table" then
		local c, out = t.compact, {}
		for _, k in ipairs({ "x", "y", "w", "h" }) do if type(c[k]) == "number" then out[k] = c[k] end end
		if type(c.tab) == "string" then out.tab = c.tab end
		out.library = c.library == true
		out.folded = c.folded == true
		ui.compact = out
	end
	if type(t.themes) == "table" then
		for name, look in pairs(t.themes) do
			if type(name) == "string" and type(look) == "table" then ui.themes[name] = look end
		end
	end
	if type(t.layout) == "table" then
		for size, rects in pairs(t.layout) do
			if type(size) == "string" and type(rects) == "table" then ui.layout[size] = rects end
		end
	end
	if type(t.recentColors) == "table" then
		local colorDef = Settings.byKey.accentColor
		for _, c in ipairs(t.recentColors) do
			local hex = Settings.sanitize(colorDef, c)
			if hex and #ui.recentColors < MAX_RECENT then ui.recentColors[#ui.recentColors + 1] = hex end
		end
	end
	return ui
end

-- (V3.1: settings that follow another or are fixed values are never read from a file. A file from before V3.1 has
-- the six settings Sync Client Objects now stands for: it is on when it or any of them was on, so button timers,
-- lighting and the kit stay synced for a file that had client objects off, the old default.)
-- (V3.1: the default blue became green; a file still holding the old default exactly was never customised)
local OLD_DEFAULTS = { accentColor = "#3F7CF0", glassColor = "#242A38" }

local function loadSettings(settings, entries)
	local old, any = false, false
	for key, v in pairs(entries) do
		local def = Settings.byKey[key]
		if def and def.follows then
			old = true
			if tonumber(v) and tonumber(v) ~= 0 then any = true end
		elseif key == "interface" and v == "Compact" then
			settings:set(key, "Tasability") -- (V3.1: the third interface shipped as Compact, then was renamed)
		elseif OLD_DEFAULTS[key] and type(v) == "string" and v:upper() == OLD_DEFAULTS[key] then
			-- (left on the new default)
		elseif def and not def.hidden then
			settings:set(key, v)
		end
	end
	if old and any then settings:set("syncClientObjects", 1) end
end

local function setKey(controls, control, keyName)
	if type(keyName) == "string" and (keyName == "None" or Keys.isValid(keyName)) then controls:set(control, keyName) end
end

-- which file the values came from: "v3", "v2" (converted, Settings3.json written) or "defaults"
function SettingsFile:load()
	local files, settings, controls = self.files, self.settings, self.controls
	self.loading = true
	local source = "defaults"
	local raw3 = files:read(V3_PATH)
	local t3 = decode(self, raw3)
	if t3 and (t3.format == FORMAT or t3.format == OLD_FORMAT) then
		loadSettings(settings, type(t3.settings) == "table" and t3.settings or {})
		for control, keyName in pairs(type(t3.controls) == "table" and t3.controls or {}) do setKey(controls, control, keyName) end
		self.profiler = type(t3.profiler) == "table" and t3.profiler or nil
		self.ui = cleanUi(t3.ui)
		source = "v3"
	else
		if raw3 then
			files:write(DAMAGED, raw3)
			files:delete(V3_PATH)
		end
		local t2 = decode(self, files:read(V2_PATH))
		if t2 then
			local byKey = {}
			for name, v in pairs(type(t2.settings) == "table" and t2.settings or {}) do
				local def = Settings.byV2[name]
				if def then byKey[def.key] = v end
			end
			loadSettings(settings, byKey)
			for name, keyName in pairs(type(t2.controls) == "table" and t2.controls or {}) do
				local ctl = Controls.byV2[name]
				if ctl then setKey(controls, ctl.key, keyName) end
			end
			self.profiler = type(t2.profiler) == "table" and t2.profiler or nil
			source = "v2"
		end
	end
	self.loading = false
	if source == "v2" then self:write() end
	return source
end

function SettingsFile:write()
	if not self.files.available or not self.http then return false end
	local saved = {}
	for key, v in pairs(self.settings.values) do
		local def = Settings.byKey[key]
		if not (def and def.hidden) then saved[key] = v end
	end
	local out = { format = FORMAT, version = 1, settings = saved,
		controls = table.clone(self.controls.values), profiler = self.profiler, ui = self:getUi() }
	local ok, json = pcall(self.http.JSONEncode, self.http, out)
	if not ok then return false end
	self.files:makeFolder(ROOT)
	return (self.files:write(V3_PATH, json))
end

-- one save DELAY seconds after the first change (the ones after it ride along)
function SettingsFile:queue()
	if self.loading or self.closed or self.queued then return end
	self.queued = true
	task.delay(DELAY, function()
		if self.queued and not self.closed then
			self.queued = false
			self:write()
		end
	end)
end

-- the waiting save, now
function SettingsFile:flush()
	if self.queued then
		self.queued = false
		self:write()
	end
end

-- the interface's data (never nil: empty tables until something is saved)
function SettingsFile:getUi()
	if not self.ui then self.ui = cleanUi(nil) end
	return self.ui
end

-- saved with the settings, DELAY seconds later
function SettingsFile:setUi(t)
	self.ui = cleanUi(t)
	self:queue()
end

-- the MicroProfiler's own table as loaded (nil when the file had none)
function SettingsFile:getProfiler() return self.profiler end

function SettingsFile:setProfiler(t)
	self.profiler = t
	self:queue()
end

return SettingsFile
