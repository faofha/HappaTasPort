-- ================================================================================================
--  UPDATE LOG  (TASpectrum ui): each version and what it changed, newest first. HappaTAS's More page
--  and Tasability's MORE tab both show this list.
-- ================================================================================================
local UpdateLog = {}

UpdateLog.ENTRIES = {
	{ heading = "V3.45", bullets = { "Auto Complete: Copy report, to send a plan that found no way" } },
	{ heading = "V3.44", bullets = { "Auto Complete: keeps moving across poles, starts on edges and while climbing, says why there's no way" } },
	{ heading = "V3.43", bullets = { "Auto Complete: human camera turns, the keys follow the plan, wraparounds seen early" } },
	{ heading = "V3.42", bullets = { "Pathfinder tab with debug rows, its messages at the bottom like the others" } },
	{ heading = "V3.41", bullets = { "Auto Complete: squeezes past poles, tried and adjusted in the game" } },
	{ heading = "V3.40", bullets = { "Auto Complete: the sim squeezes past poles like Roblox" } },
	{ heading = "V3.39", bullets = { "Auto Complete: the sim pushes a turned body out of a wall it barely overlaps" } },
	{ heading = "V3.38", bullets = { "Auto Complete: curved truss grabs, a block on a truss's top" } },
	{ heading = "V3.37", bullets = { "Auto Complete: curved jumps between poles, human camera sweeps" } },
	{ heading = "V3.36", bullets = { "Auto Complete: the path drawn by move type, failed moves marked" } },
	{ heading = "V3.35", bullets = { "Auto Complete: wallhops up and along a wall of two parts" } },
	{ heading = "V3.34", bullets = { "Auto Rotate stays on after Unload when a Test came first" } },
	{ heading = "V3.33", bullets = { "Auto Complete: goes back before a death and avoids the part" } },
	{ heading = "V3.32", bullets = { "Auto Complete: shift lock tapped once, none on phones" } },
	{ heading = "V3.31", bullets = { "Auto Complete: planning dots, a time limit, phones plan lighter" } },
	{ heading = "V3.30", bullets = { "Auto Complete: far targets planned piece by piece" } },
	{ heading = "V3.29", bullets = { "Auto Complete: a missed landing is rewound and tried again" } },
	{ heading = "V3.28", bullets = { "Auto Complete: phones, tap to stop, messages" } },
	{ heading = "V3.27", bullets = { "Auto Complete: ladders, taller jumps and drops, no zigzag" } },
	{ heading = "V3.26", bullets = { "Auto Complete: the walk on from a landing beside a wall counts" } },
	{ heading = "V3.25", bullets = { "Auto Complete: finds shift-lock wraps that take off beside a wall" } },
	{ heading = "V3.24", bullets = { "Auto Complete: follows the route (real keys, smooth camera, shift-lock wraps)" } },
	{ heading = "V3.23", bullets = { "Auto Complete: wraps, stickout and cylinder wraps, headhitters, truss climbs",
		"Auto Complete: walks checked for walls, round cylinder tops", "Auto Complete: Pathfinding text, any key (or two taps) cancels" } },
	{ heading = "V3.22", bullets = { "Auto Complete: route preview" } },
	{ heading = "V3.21", bullets = { "More physics values" } },
	{ heading = "V3.20", bullets = { "Physics tab shows your values" } },
	{ heading = "V3.19", bullets = { "Faster trajectory" } },
	{ heading = "V3.18", bullets = { "Kit slow motion, physics boxes, trajectory fixes" } },
	{ heading = "V3.17", bullets = { "Trajectory: Hip Height and Max Slope" } },
	{ heading = "V3.16", bullets = { "Physics tab" } },
	{ heading = "V3.15", bullets = { "Client object and kit fixes" } },
	{ heading = "V3.14", bullets = { "Optimization fixes" } },
	{ heading = "V3.13", bullets = { "Release" } },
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
