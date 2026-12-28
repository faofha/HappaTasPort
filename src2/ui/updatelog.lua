-- ================================================================================================
--  UPDATE LOG  (TASpectrum ui): each version and what it changed, newest first. HappaTAS's More page
--  and Tasability's MORE tab both show this list. A big version's lines stand under small titles ({ title = }).
-- ================================================================================================
local UpdateLog = {}

UpdateLog.ENTRIES = {
	{ heading = "V3.5", bullets = {
		{ title = "Pathfinder" },
		"Fully released: pick a spot, it plays the way",
		"Records the whole run as a TAS you can edit",
		"New moves: headhitters, lodges, truss jumps",
		"Faster plans and far fewer retries",
		"The camera turns like a hand on a mouse",
		"Your own mouse stays free while it plays",
		"Avoids parts that hurt, warns about fading parts",
		"Search Power: Normal, High or Max",
		"Says why when it finds no way",
		"Keeps going with Roblox in the background",
		"Phones: follows the plan, uses shift lock",
		{ title = "TAS editor (new)" },
		"Change one frame or many, with undo",
		"A timeline shows every frame's keys and values",
		{ title = "Trajectory" },
		"Shows lodges and falls onto trusses",
		"Walls bounce and slide more like in the game",
		{ title = "Interface" },
		"New Smooth Animations switch",
		"HappaTAS: NohBoard's options in one drop-down",
		"Tasability: small inspector, new library",
		"Help is shorter and easier to read",
		"Interface sounds are gone",
		{ title = "Files and speed" },
		"TAS files are 21 to 34 % smaller",
		"Old files still load; 3.5's need 3.5 or newer",
		"Costs less while nothing moves",
	} },
	{ heading = "V3.44", bullets = { "Pathfinder: keeps moving across poles, starts on edges and while climbing, says why there's no way" } },
	{ heading = "V3.43", bullets = { "Pathfinder: human camera turns, the keys follow the plan, wraparounds seen early" } },
	{ heading = "V3.42", bullets = { "Pathfinder tab with debug rows, its messages at the bottom like the others" } },
	{ heading = "V3.41", bullets = { "Pathfinder: squeezes past poles, tried and adjusted in the game" } },
	{ heading = "V3.40", bullets = { "Pathfinder: the sim squeezes past poles like Roblox" } },
	{ heading = "V3.39", bullets = { "Pathfinder: the sim pushes a turned body out of a wall it barely overlaps" } },
	{ heading = "V3.38", bullets = { "Pathfinder: curved truss grabs, a block on a truss's top" } },
	{ heading = "V3.37", bullets = { "Pathfinder: curved jumps between poles, human camera sweeps" } },
	{ heading = "V3.36", bullets = { "Pathfinder: the path drawn by move type, failed moves marked" } },
	{ heading = "V3.35", bullets = { "Pathfinder: wallhops up and along a wall of two parts" } },
	{ heading = "V3.34", bullets = { "Auto Rotate stays on after Unload when a Test came first" } },
	{ heading = "V3.33", bullets = { "Pathfinder: goes back before a death and avoids the part" } },
	{ heading = "V3.32", bullets = { "Pathfinder: shift lock tapped once, none on phones" } },
	{ heading = "V3.31", bullets = { "Pathfinder: planning dots, a time limit, phones plan lighter" } },
	{ heading = "V3.30", bullets = { "Pathfinder: far targets planned piece by piece" } },
	{ heading = "V3.29", bullets = { "Pathfinder: a missed landing is rewound and tried again" } },
	{ heading = "V3.28", bullets = { "Pathfinder: phones, tap to stop, messages" } },
	{ heading = "V3.27", bullets = { "Pathfinder: ladders, taller jumps and drops, no zigzag" } },
	{ heading = "V3.26", bullets = { "Pathfinder: the walk on from a landing beside a wall counts" } },
	{ heading = "V3.25", bullets = { "Pathfinder: finds shift-lock wraps that take off beside a wall" } },
	{ heading = "V3.24", bullets = { "Pathfinder: follows the route (real keys, smooth camera, shift-lock wraps)" } },
	{ heading = "V3.23", bullets = { "Pathfinder: wraps, stickout and cylinder wraps, headhitters, truss climbs",
		"Pathfinder: walks checked for walls, round cylinder tops", "Pathfinder: Pathfinding text, any key (or two taps) cancels" } },
	{ heading = "V3.22", bullets = { "Pathfinder: route preview" } },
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
		for _, b in ipairs(e.bullets) do out[#out + 1] = type(b) == "table" and b.title or b end
	end
	return table.concat(out, "\n")
end

return UpdateLog
