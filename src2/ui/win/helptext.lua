-- ================================================================================================
--  HELP TEXT  (TASpectrum ui; written again for 3.5): the Help topics, for HappaTAS's Help tab and Tasability's HELP
--  tab. topics(E, interface) -> { { id, title, body } } in order: the ones for both interfaces, that interface's own
--  (ui) and, on a phone, none that need a PC (pc) and one more (phone). A body is its paragraphs; in it {key:<control>} is the control's key as bound now, in
--  brackets, and {set:<key>} a setting's name as the settings show it (a name can't go out of date here; an unknown
--  one reads "?", tests3/test_help looks for it). "missing" lists Env.notes. Text uses only characters every listed
--  font has (ASCII and × ▼ ← … •). The credits and what's new are on HappaTAS's More tab and Tasability's MORE.
-- ================================================================================================
local Env = import("platform/env")
local Settings = import("engine/settings")

local HelpText = {}

-- the credits, in order (Tasability's MORE tab and HappaTAS's More page)
HelpText.CREDITS = {
	"Happy_Liam/happa - Creator of HappaTAS",
	"Tasability team - Creators of Tasability",
}
HelpText.PORT = "HappaTAS fork - client side script"

local TOPICS = {
	{ "start", "Getting started", {
		"A TAS is a run you record bit by bit: mess up, go back, try again. Then you watch it play in one go.",
		"1. Press {key:create} for Create. You start paused.\n2. Press {key:unpause} and play. Every frame is recorded.\n3. To fix a mistake, hold {key:back} to go back before it, press {key:unpause} and record over it.\n4. Press {key:test} to watch your TAS.\n5. Save it, so you can load it another day.",
		"{key:menu} opens and closes the menu. Every key here can be changed in Controls.",
	} },
	{ "phone", "On a phone", {
		"The buttons on the screen do what the keys in this Help do.",
		"1 is Idle, 2 is Create and 3 is Test. In Create you also get pause, one frame back and forward, back and forward (hold them), return and look around.",
		"More shows Delete, Optimize and Speed (the speed hack).",
		"Tap the screen twice to stop Test or Pathfinder.",
	}, phone = true },
	{ "modes", "Idle, Create and Test", {
		"Idle {key:idle}: you play normally. Your TAS is kept, so you can still save it, test it or go on with it.",
		"Create {key:create}: you record. It starts paused on the last frame of your TAS. While you are paused everything waits: your character, the camera, moving parts and the EToH kit's timers.",
		"Test {key:test}: your TAS plays by itself.",
	} },
	{ "pause", "Recording", {
		"Unpause {key:unpause}: records from the frame you are on. Everything after that frame is replaced.",
		"Pause {key:pause}: stops recording and freezes you in place.",
		"Unpause 1 Frame {key:unpause1}: records one single frame, for very exact inputs.",
		"If you could still jump just after walking off an edge, you still can after a pause.",
	} },
	{ "time", "Going back and forward", {
		"Back {key:back} and Forward {key:forward}: hold them to move through your TAS.",
		"Back 1 Frame {key:back1} and Forward 1 Frame {key:forward1}: one frame for each press.",
		"Return {key:return}: jumps to the last frame you unpaused on.",
		"Pressing any of these while recording pauses you first.",
		"Optimize TAS {key:optimize} (in Idle): takes out frames where you stood still and nothing changed.",
		"Delete TAS {key:deleteTas}: removes the whole run you have now. Saved files stay.",
	} },
	{ "editor", "Editing frames", {
		"The Editor tab changes frames you already recorded: position, camera, zoom, keys, mouse, frame time, animation and more. Pause in Create to use it.",
		"1. On the timeline, click the frame to edit, or drag over several.\n2. Click a value below it, type a new one and press Enter.",
		"The timeline shows your whole TAS from left to right. A bar in a key's row: that key is held. The other rows are graphs: higher is a higher value, and they are brighter where it changes. Position shows how high you are, Rotation and Camera which way they turn. The orange line is the frame you are on.",
		"Point at a frame to read its exact values above the timeline. The mouse wheel, or - and +, zoom from the whole TAS (All) down to single frames, and the bar under it scrolls. On a phone: tap, drag, and use two fingers to zoom and move.",
		"From and to do the same as picking frames on the timeline. This frame goes back to editing the one you are on.",
		"Only those frames change, the ones around them stay as they were. In \"x, y, z\", leave a number out to keep it: \", 5,\" only changes y.",
		"Set to puts the value on every frame. Add adds it to what each frame has, so \"0, 1, 0\" moves the whole part of your TAS up by 1.",
		"Keys held: click a key, or type them, like \"W D Space\". Frames long: 3 makes the frame last for three.",
		"Animation: pick one, then type the time it starts at and its speed. Over a range it goes on from there by itself.",
		"Undo and Redo take back and repeat your edits. The file doesn't change until you save.",
	} },
	{ "test", "Watching your TAS", {
		"{set:playbackSpeed}: how fast it plays. 1 is normal.",
		"{set:restartWhenTesting}: on, it always starts from the first frame. Off, from the frame you are on.",
		"{set:interpolatePlayback}: draws the moments between two frames, so it looks smooth at any FPS.",
		"{set:showCompletionMessage}: tells you when it is done.",
		"Keep the Roblox window in front while it plays: the recorded keys are really pressed.",
	} },
	{ "saves", "Saving and loading", {
		"The Saves tab has your runs for this game as slots.",
		"Add Slot makes a new one. Type a name in it, then press Save. Load brings the run back.",
		"The arrow on a slot shows Merge and Delete. Save over a run and Delete ask first: click again within 3 seconds.",
		"You can't save while recording or load while testing.",
		"Each run is a file in TASpectrum/<PlaceId>/ in your executor's workspace. Old HappaTAS files load too.",
	}, ui = "HappaTAS" },
	{ "library", "Library", {
		"LIBRARY in the title bar opens your runs for this game.",
		"The line at the top is the run you have now, and whether it is saved.",
		"To save: type a name in Name and press Save. New attempt saves it as \"Name (2)\", \"Name (3)\" and so on. Those are folded away: click the +2 next to the run to see them.",
		"To load: click a run, then Load. Rename uses the name you typed. Merge joins it to your run (see Merging).",
		"Folder picks what you see. + makes a folder with the typed name, × deletes an empty one, and Move to puts the run you picked in another.",
		"Saving over a run and Delete ask first: click again within 3 seconds.",
		"You can't save while recording or load while testing.",
		"Each run is a file in TASpectrum/<PlaceId>/ in your executor's workspace. Old HappaTAS files load too.",
	}, ui = "Tasability" },
	{ "merge", "Merging", {
		"Merging joins the run you have now to a saved one, with a new part in between.",
		"1. Pick the saved run and press Merge.\n2. Choose Before or After: where the saved run goes. The two ends must stand on the ground.\n3. Play from the red box to the green box. This part is recorded.\n4. Get close enough and press complete. Cancel leaves your run as it was.",
		"The box shows how far away you are and how close you need to be.",
	} },
	{ "stats", "Stats", {
		"The panel in the corner shows the numbers of the frame you are on: position, speed, camera, state, keys and more. While you play it shows them live.",
		"{set:showStatsIdle}, {set:showStatsCreate} and {set:showStatsTest} turn it on for each mode. {set:statsTextSize} makes it bigger.",
	}, ui = "HappaTAS" },
	{ "inspector", "Inspector", {
		"INSPECTOR in the title bar shows the numbers of the frame you are on. While you play it shows them live. Click a title to fold its section.",
		"With the menu closed, a small one stays in a corner. {set:inspectorClosed} turns it off and {set:inspectorCorner} moves it.",
		"EDIT chooses what they show: the first box is the big one, the second the small one.",
		"{set:showStatsIdle}, {set:showStatsCreate} and {set:showStatsTest} turn both on for each mode. {set:statsTextSize} makes them bigger.",
	}, ui = "Tasability" },
	{ "camera", "Camera", {
		"Your camera, zoom and shift lock are recorded with every frame.",
		"{set:lockCameraPaused}: on, a paused camera stays exactly as recorded. Off, you can turn it before you unpause.",
		"Look Around {key:lookAround}: lets you look around while the camera is locked. It goes back by itself when you unpause.",
		"In shift lock or first person the mouse stays locked with the menu open too. Hold Ctrl to use the menu.",
	} },
	{ "inputs", "Keys, mouse and chat", {
		"Your keys, clicks, mouse wheel, mouse position and chat are recorded. Test presses and types them again.",
		"{set:replayKeyboard}, {set:replayMouseClicks}, {set:replayMouseMovement} and {set:replayChat} turn off what you don't want. Chat is really sent, so other players see it.",
		"{set:windowGuarding}: stops the pressing when Roblox isn't the window in front.",
		"{set:pausedMouse}: shows where the mouse was on this frame and puts it back there when you unpause.",
		"{set:nohboardCursor}: shows a still cursor while the camera is locked, for key overlays. {set:invisibleMouseSpeed} is how fast the hidden mouse moves then.",
		"TASpectrum's own keys are never recorded, and they do nothing while you type.",
	} },
	{ "nohboard", "NohBoard", {
		"A keyboard on the screen that shows the keys you hold, or the TAS's keys while it plays.",
		"Turn on {set:showNohBoard}. The first time, the keyboards are downloaded (1.2 MB). If that fails, put NohBoard's zip in TASpectrum/NohBoard yourself.",
		"{set:nohboardLayout} and {set:nohboardStyle} pick how it looks. {set:nohboardMove} lets you drag it; its bottom right corner makes it bigger.",
		"{set:nohboardAllKeys} shows TASpectrum's own keys too. {set:nohboardOwnColors} uses the colours you pick under it.",
		"{set:nohboardMouseSmoothing}: how calm the mouse arrow is. Lower reacts faster. With the camera locked the arrow barely moves, the same as in NohBoard.",
	}, pc = true },
	{ "world", "Moving parts and deaths", {
		"{set:syncClientObjects}: moving platforms, buttons, timers, beat blocks, turrets, ziplines and lighting follow your TAS. They go back when you go back and play again in Test. Leave it on for towers.",
		"Only parts near you or on the screen are saved, so files stay small.",
		"{set:recordDeath}: your TAS can go through a death and carry on after it.",
		"{set:recordTools}: taking out, putting away and using tools.",
	} },
	{ "speed", "Speed hack", {
		"Slows the game down while you record. Test still plays at normal speed.",
		"{set:speedHack} turns it on and {set:speedHackSpeed} is how slow (0.1 to 1). {set:speedHackModes} picks where it works.",
		"Toggle Speed Hack {key:toggleSpeedHack} is a key for it. Set one in Controls first.",
		"Walking, jumping and falling work out the same as at normal speed. A push against a loose platform can start a little late.",
	} },
	{ "trajectory", "Trajectory", {
		"{set:showTrajectory} draws lines to where you are about to go. Green: with the keys you hold. Red: if you jumped right now.",
		"They know walls, trusses, lodges, moving platforms, bounce pads and conveyors. Further ahead they are less exact, most of all with parts that swing or turn.",
		"{set:trajectoryTime} is how far ahead they go. {set:showTrajectoryIn} picks where they show.",
		"{set:showTasPath} draws your whole run while you test or pause, with a tick where each jump starts.",
	} },
	{ "physics", "Physics and glides", {
		"The Physics tab shows your character's own values: walk speed, jump power, gravity, friction and more.",
		"Type a number and press Enter to keep a value there. Empty the box to give it back to the game. Reset gives everything back.",
		"A glide: you fall fast along a part in shift lock, a corner of your body gets a little into it, and Roblox throws you out. The fall stops or slows down. Normally that is luck.",
		"{set:glideManipulation} (in the same tab) lets you decide. {set:glideChance}: 0 never glides, 100 always does. It works in Idle and while recording, with R6 characters.",
	} },
	{ "pathfinder", "Pathfinder", {
		"Pathfinder finds the way to a spot, plays it and records it as a TAS.",
		"1. In the Pathfinder tab press Pick target and click the spot.\n2. Press Start.\n3. Wait while it plans, then watch.",
		"To stop it, press Stop, or press any key twice. The first press only asks. On a phone tap the screen twice.",
		"{set:searchPower}: High and Max look longer, for hard jumps. Your FPS drops while it plans and comes back when it moves.",
		"It knows wraps, headhitters, wallhops, trusses, ladders, lodges and jumps past poles. It keeps away from parts that hurt, and if you die it goes back and tries another way.",
		"A missed jump goes back to where you stood and is tried again. The misses aren't in your TAS.",
		"{set:showAutoPath} draws the plan. A red cross is where something failed. {set:autoPathColor}, {set:autoPathJumpColor} and {set:autoPlanColor} are its colours.",
		"It doesn't understand buttons or moving platforms yet. When it finds no way it tells you which jump and why.",
	} },
	{ "menu", "HappaTAS menu", {
		"Drag the top of the menu to move it.",
		"In Settings, click a row's switch, or type in its box and press Enter. {set:smoothAnimations} turns the moving off.",
		"In Controls, click a key and press the new one.",
		"HappaTAS Look, at the bottom of Settings, has the colours and the background. {set:classicMainColor} changes them all; a colour of its own only changes that one.",
		"The background can be a link to a picture, a Roblox image id, or video: and a Roblox video id.",
		"{set:interface} switches to Tasability, one window with tabs (not on phones).",
	}, ui = "HappaTAS" },
	{ "menu", "Tasability window", {
		"Drag the title bar to move the window and its bottom right corner to resize it. _ folds it up.",
		"The search box in the title bar finds a setting by name.",
		"In SETTINGS and PHYSICS, point at a row to read what it does. RESET puts a section back.",
		"On CONTROLS, click a key and press the new one. Esc cancels and × clears it.",
		"{set:interface} switches back to the HappaTAS menu.",
	}, ui = "Tasability" },
	{ "profiler", "MicroProfiler", {
		"A copy of Roblox's own MicroProfiler {key:microProfiler}. It shows how long each frame takes, to find lag.",
		"Time is the last frame, Avg the average and Max the longest one.",
		"Point at a menu to open it and click a line to pick it. Ctrl+P pauses it. Hold Ctrl to click through it.",
		"[Dump] saves what it shows as a file next to your runs.",
	}, pc = true },
	{ "problems", "Problems", {
		"The keys do nothing: you are typing in chat or a box, or Roblox's own menu is open. Or turn on {set:ignoreGameProcessed}, for games that use the same keys.",
		"The mouse is stuck in the middle: the camera is locked. Hold Ctrl or press Look Around {key:lookAround}.",
		"Test doesn't press keys: Roblox isn't the window in front.",
		"A platform isn't where it should be: turn on {set:syncClientObjects} and record that part again.",
		"Start fresh: unload TASpectrum, delete TASpectrum/Settings3.json in the executor's workspace and run the script again.",
		"Other players only see your character move. They don't see your TAS's platforms.",
	} },
	{ "missing", "Missing executor functions" },
}

-- the topics to show, with keys and names filled in and the missing functions listed
function HelpText.topics(E, interface)
	local out = {}
	local phone = E and E.ui and E.ui.classicOnly
	for _, t in ipairs(TOPICS) do
		if (t.ui == nil or t.ui == interface) and not (t.pc and phone) and not (t.phone and not phone) then
			local body = t[3] and table.concat(t[3], "\n\n") or (#Env.notes > 0 and table.concat(Env.notes, "\n")) or "None: every feature is available."
			body = body:gsub("{key:(%w+)}", function(key)
				return "[" .. tostring(E and E.controls and E.controls:get(key) or "?") .. "]"
			end):gsub("{set:(%w+)}", function(key)
				local def = Settings.byKey[key]
				return def and not def.hidden and def.name or "?"
			end)
			out[#out + 1] = { id = t[1], title = t[2], body = body }
		end
	end
	return out
end

return HelpText
