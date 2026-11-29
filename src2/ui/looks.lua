-- ================================================================================================
--  LOOKS  (HappaTAS 3 ui): saved looks (the Appearance values under a name) and the number text the settings
--  pages share. The Tasability SETTINGS page lists, picks and saves looks with these; HappaTAS's Settings tab
--  picks one by name. (V3.12: moved out of the New interface's Settings window, which is gone.)
-- ================================================================================================
local Settings = import("engine/settings")

local Looks = {}

-- a number as a short text: 12 -> "12", 0.25 -> "0.25", 0.5000 -> "0.5"
function Looks.num(v)
	if v == math.floor(v) then return tostring(v) end
	return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", ""))
end

local function appearanceKeys()
	local keys = {}
	for _, def in ipairs(Settings.SCHEMA) do
		if def.section == "Appearance" and def.key ~= "theme" then keys[#keys + 1] = def end
	end
	return keys
end

-- loads a look by name: "Default" (any case) or one saved with "Save as…"; false for an unknown name
function Looks.applyLook(E, name)
	local s = E.settings
	if tostring(name):lower() == "default" then
		for _, def in ipairs(appearanceKeys()) do s:set(def.key, def.default) end
		s:set("theme", "Default")
		return true
	end
	local look = E.settingsFile and E.settingsFile:getUi().themes[name]
	if not look then return false end
	for k, v in pairs(look) do s:set(k, v) end
	s:set("theme", name)
	return true
end

-- the saved looks' names, Default first
function Looks.lookNames(E)
	local names = {}
	for name in pairs(E.settingsFile:getUi().themes) do names[#names + 1] = name end
	table.sort(names)
	table.insert(names, 1, "Default")
	return names
end

-- saves the Appearance values as look name and picks it; false, why for an empty name or Default
function Looks.saveLook(E, name)
	name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then return false, "Type a name" end
	if name:lower() == "default" then return false, "\"Default\" can't be overwritten: pick another name" end
	local sf = E.settingsFile
	local data = sf:getUi()
	local look = {}
	for _, def in ipairs(appearanceKeys()) do look[def.key] = E.settings:get(def.key) end
	data.themes[name] = look
	sf:setUi(data)
	E.settings:set("theme", name)
	return true
end

return Looks
