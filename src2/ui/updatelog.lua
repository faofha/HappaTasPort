-- ================================================================================================
--  UPDATE LOG  (TASpectrum ui): one entry, the current version and what it changed. HappaTAS's More page
--  and Tasability's MORE tab both show this list.
-- ================================================================================================
local UpdateLog = {}

UpdateLog.ENTRIES = {
	{ heading = "V3.14", bullets = { "Optimization fixes" } },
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
