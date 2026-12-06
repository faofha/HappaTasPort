-- ================================================================================================
--  UPDATE LOG  (TASpectrum ui): one entry, "Release", with nothing under it. HappaTAS's More page,
--  the About window and Tasability's ABOUT tab all show this list.
-- ================================================================================================
local UpdateLog = {}

UpdateLog.ENTRIES = {
	{ heading = "Release", bullets = {} },
}

-- the whole log as text: each heading, then its lines
function UpdateLog.text()
	local out = {}
	for _, e in ipairs(UpdateLog.ENTRIES) do
		out[#out + 1] = e.heading
		for _, b in ipairs(e.bullets) do out[#out + 1] = b end
	end
	return table.concat(out, "\n")
end

return UpdateLog
