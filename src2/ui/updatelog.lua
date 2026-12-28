-- ================================================================================================
--  UPDATE LOG  (TASpectrum ui): each version and what it changed, newest first. HappaTAS's More page
--  and Tasability's MORE tab both show this list.
-- ================================================================================================
local UpdateLog = {}

UpdateLog.ENTRIES = {
	{ heading = "V3.5", bullets = {
		"Pathfinder is fully released: pick a spot and it plans the way, plays it with real keys and records it as a TAS",
		"Pathfinder: climbs a truss that is shut on top, jumps off its side onto the next one, goes round its corners",
		"Pathfinder: headhitters, hangs under ceilings, winding jumps between walls, small camera turns past poles",
		"Pathfinder: lodges, rotated parts, wraps on the right side with D (the left side only when it is easier)",
		"Pathfinder: jumps are done in order, tight ones need far fewer retries, a miss tries again from where it stood",
		"Pathfinder: the camera moves like a hand on a mouse, a see-through cursor leaves your own mouse free",
		"Pathfinder: Search Power (Normal, High, Max), faster plans, far targets, a way back out of dead ends",
		"Pathfinder: a key asks before it cancels, its own line colours, the whole reason when there is no way",
		"Pathfinder on phones: walks the planned way, uses shift lock, plans more in every frame",
		"Pathfinder: rests before parts that hurt, warns about fading parts, goes on with Roblox in the background",
		"Trajectory: lodges, falls onto a truss or ledge that catches you, bounces and slides on walls as in the game",
		"TAS editor: change any frame or a range of frames (position, camera, zoom, keys, mouse, time, animation), with undo",
		"The editor's timeline: every frame's keys and values in rows. Click or drag to pick frames, zoom from the whole TAS down to one frame",
		"Idle costs less than before while nothing moves",
		"HappaTAS: NohBoard's options behind one drop-down button, Smooth Animations switch, no more interface sounds",
		"Tasability: a small inspector while the menu is closed, new library and inspector, glide settings in Physics",
		"Pathfinder plans in the time each frame has left over: hard jumps are found sooner and the FPS stay",
		"TAS files are 21 to 34 % smaller: mouse, zoom, camera, places and times take less. Old files still load, but older versions can't open files saved by this one",
		"Help is written again: short, and only about what is in each interface. It scrolls exactly as far as its text",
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
		for _, b in ipairs(e.bullets) do out[#out + 1] = b end
	end
	return table.concat(out, "\n")
end

return UpdateLog
