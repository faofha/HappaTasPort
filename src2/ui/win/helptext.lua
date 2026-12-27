-- ================================================================================================
--  HELP TEXT  (TASpectrum ui): the Help topics, in V2.38.17's friendly style, a control at a time (every V2.38.17 help
--  topic has a home here: its title, or named in a body). topics(E) -> { { id, title, body } }; a body's
--  {key:<control>} becomes the control's key as bound now, in brackets. "missing" lists Env.notes. Text uses
--  only characters every listed font has (ASCII and × ▼ ← … •). The credits and what's new aren't Help
--  topics: Tasability's MORE tab and HappaTAS's More page show them (the credits here, the log in ui/updatelog).
-- ================================================================================================
local Env = import("platform/env")

local HelpText = {}

-- the credits, in order (Tasability's MORE tab and HappaTAS's More page)
HelpText.CREDITS = {
	"Happy_Liam/happa - Creator of HappaTAS",
	"Tasability team - Creators of Tasability",
}
HelpText.PORT = "HappaTAS fork - client side script"

local TOPICS = {
	{ "start", "Getting started",
		"The controls in this tool let you create a TAS and replay it in game. Start at the top of the topics and "
		.. "work your way down to see how it works. If you don't like the preset keys, you can change them in "
		.. "Controls.\n\n"
		.. "1. Press {key:create} for Create. You start paused, so nothing is recorded yet.\n"
		.. "2. Press {key:unpause} to start recording, and {key:pause} to pause again.\n"
		.. "3. Messed up a jump? Go back to before it, then unpause and record over it.\n"
		.. "4. Press {key:test} to watch your TAS play.\n"
		.. "5. Save it in the Library so you can load it later.\n\n"
		.. "{key:menu} hides or shows the interface. HappaTAS has a menu with tabs and stats panels; Tasability has "
		.. "one window with tabs.\n\n"
		.. "If you used V2, its settings and keys were brought over on the first start. Want to bring them over "
		.. "again? You need to unload TASpectrum first (Unload TASpectrum below the topics, or rejoin), then delete "
		.. "TASpectrum/Settings3.json, then run the script. That also resets the look and which interface you "
		.. "use." },
	{ "modes", "Idle, Create and Test",
		"Idle {key:idle}: the default mode. Switching to Idle leaves everything TAS related, so you can play the "
		.. "obby like normal. Your TAS stays, so you can still save it, test it or go back to Create.\n\n"
		.. "Create {key:create}: switches you to create mode and pauses you, so you can start recording your TAS. "
		.. "You start on its last frame, or at the start if it's a new TAS. While you are paused nothing moves: your "
		.. "character, the camera, client objects and the kit's timers all wait for you.\n\n"
		.. "Test {key:test}: plays the TAS you created. Just sit back, relax, and feel free to flex on your friends as "
		.. "you watch your character go." },
	{ "pause", "Pause and Unpause",
		"Unpause {key:unpause}: can be pressed while you are paused in create mode. Once you unpause, the TAS starts "
		.. "recording from the frame you are on. Anything you do shows up in your TAS, and everything after that "
		.. "frame is recorded over.\n\n"
		.. "Pause {key:pause}: can be pressed while recording. Once you pause, the TAS stops recording. While paused, "
		.. "you can use the other controls to remove the parts of the TAS you don't want.\n\n"
		.. "Good to know: a coyote jump you had before pausing is kept. If you unpause on the frame you jump off a "
		.. "ladder, you are unpaused a frame earlier." },
	{ "time", "Moving through your TAS",
		"Back/Forward ({key:back} / {key:forward}): hold them to move back and forward in time. Use them to go back if "
		.. "you mess up a jump or want to be faster. They pause you if you are recording, and when you unpause you "
		.. "carry on from where you moved to.\n\n"
		.. "Back/Forward 1 Frame ({key:back1} / {key:forward1}): the same, but one frame per press. Holding them does "
		.. "nothing extra.\n\n"
		.. "Return {key:return}: brings you back to the last frame you unpaused at. Pressing it while recording pauses "
		.. "you first.\n\n"
		.. "Unpause 1 Frame {key:unpause1}: records exactly one frame and pauses again. Right after a landing or a "
		.. "ladder jump it records two.\n\n"
		.. "The MicroProfiler's Custom > TAS Timeline shows your TAS too: click a frame to jump there.\n\n"
		.. "Optimize TAS {key:optimize}: want your TAS to be quicker? Use it in Idle and the still frames are "
		.. "removed (frames where nothing moved, the camera stayed put and no new animation started).\n\n"
		.. "Delete TAS {key:deleteTas}: RIP all your hard work :( Save it first if you want to keep it." },
	{ "test", "Watching your TAS (Test)",
		"These settings change how Test plays your TAS back.\n\n"
		.. "Playback Speed: how fast your TAS plays in Test. At any speed other than 1 the Inspector always shows its "
		.. "Frame section.\n\n"
		.. "Restart When Testing: on, Test always starts from frame 1. Turn it off to start from the frame you are "
		.. "on, handy when you only want to watch the end.\n\n"
		.. "Interpolate Playback (on by default): your character is placed between two recorded frames, so playback "
		.. "looks smooth at any frame rate. Off, it plays one recorded frame at a time.\n\n"
		.. "Show Completion Message: tells you when your TAS has finished playing." },
	{ "camera", "The camera",
		"Lock Camera (Mode): whether you can move the camera in that mode. Lock Camera (Paused) keeps the camera on "
		.. "the recorded frame while you are paused, and Lock Camera (Test) follows the recorded camera while "
		.. "testing.\n\n"
		.. "Look Around {key:lookAround}: while paused with the camera locked, this unlocks it so you can look around. "
		.. "Press it again to lock it. If you unpause while looking around, the camera goes back to where it should "
		.. "be by itself.\n\n"
		.. "Want to turn the camera between frames? Turn Lock Camera (Paused) off.\n\n"
		.. "In shift lock or first person the mouse stays locked, even with a window open. Hold Ctrl to use the "
		.. "windows.\n\n"
		.. "Your zoom and shift lock are saved with every frame." },
	{ "inspector", "Inspector and stats",
		"HappaTAS shows the stats panels; in Tasability, INSPECTOR opens the Inspector on the right.\n\n"
		.. "The Inspector shows the numbers of the frame you are on, split into sections: Frame, Character, Camera & "
		.. "input, World and Performance.\n\n"
		.. "While paused it shows the recorded frame, while recording the newest one, in Test the playback and in "
		.. "Idle your character right now.\n\n"
		.. "Pin a row (•) to keep it at the top, hide one (×), or fold a section you don't need.\n\n"
		.. "Show Stats (Mode) (Idle / Create / Test): whether it shows values in that mode. Stats Text Size sets "
		.. "how big they are.\n\n"
		.. "It never takes the mouse away from the game." },
	{ "library", "Library: Saving and Loading",
		"In HappaTAS, saving and loading happen in the Saves tab (V2's save slots); in Tasability, LIBRARY opens the "
		.. "Library on the left.\n\n"
		.. "Each TAS is a .tas file in TASpectrum/<PlaceId>/ in your executor's workspace, and you only see the "
		.. "ones for the place you are in. There is no size or count limit.\n\n"
		.. "In the Library, type a name and press Save. If that name is taken, it asks before saving over it. New attempt "
		.. "saves \"Name (2)\", \"Name (3)\" and so on, folded under the first one in the list.\n\n"
		.. "You can make folders (three levels deep), search, sort, Rename, Move to and Delete (it asks twice, just "
		.. "in case).\n\n"
		.. "You can't save while recording, or load while testing. Old .tas files still load." },
	{ "merge", "Merging a TAS",
		"Merging joins your TAS to one you saved before.\n\n"
		.. "1. Pick a saved TAS and press Merge (HappaTAS: open a slot with its arrow; Tasability: the Library).\n"
		.. "2. Choose Before or After. Before only works if its last frame is on the ground (Running); After only if "
		.. "its first frame is.\n"
		.. "3. Record the part in between: from the red box (where the TAS before ends) to the green box (where the "
		.. "TAS after starts).\n"
		.. "4. The Merge window shows how far away you are and how close you need to be. Press Complete merge once "
		.. "you are close enough, or Cancel merge.\n\n"
		.. "Closing the window cancels the merge too." },
	{ "inputs", "Keyboard and Mouse Inputs",
		"Your keys, mouse buttons, mouse wheel and mouse position are saved with every frame, and Test presses them "
		.. "again through the executor (keypress, mouse1press, mouse2press, mousemoveabs, mousescroll).\n\n"
		.. "Keep the Roblox window focused while it plays, and keep your hands off. Window Guarding stops the replayed "
		.. "input while the window isn't focused.\n\n"
		.. "TASpectrum's own keys are never recorded, and nothing happens while you type in chat or a text box.\n\n"
		.. "Replay Keyboard, Replay Mouse Clicks and Replay Mouse Movement turn each part off if you don't want it.\n\n"
		.. "The cursor is saved as a fraction of the screen, so your TAS aims the same at another window size.\n\n"
		.. "NohBoard Cursor draws a still cursor while the camera is locked (right click, shift lock, first person). "
		.. "NohBoard Mouse Speed (at most 1) sets how fast the hidden cursor moves.\n\n"
		.. "NohBoard keyboard (PC): turn on Show NohBoard. The first time, TASpectrum downloads NohBoard's keyboards "
		.. "(1.2 MB, from NohBoard's GitHub page) into TASpectrum/NohBoard. If that fails, put NohBoard's zip there "
		.. "yourself (if your executor can't rename it to .bin, do it by hand).\n\n"
		.. "Click NohBoard "
		.. "Layout and pick a keyboard (and a style under NohBoard Style if you like). It shows the keys you hold, or the frame's keys while testing or "
		.. "paused.\n\n"
		.. "While you type in chat or a text box it shows the keys you type (they are not recorded). NohBoard Show All Keys "
		.. "also shows TASpectrum's own control keys. NohBoard Mouse Smoothing (ms) sets how long the mouse speed "
		.. "arrow averages the mouse: lower reacts faster, 165 is about NohBoard's own.\n\n"
		.. "In shift lock, first person or with right click held the arrow barely moves, as in NohBoard itself: Roblox "
		.. "holds the cursor still there, so only a quick change of way shows a small flick.\n\n"
		.. "Turn on Move NohBoard to drag the keyboard (its bottom-right corner resizes it); clicks on it aren't "
		.. "recorded while that is on.\n\n"
		.. "NohBoard Font changes the keys' font (Layout = the style's own). With Caps Lock on, letter keys show capitals, "
		.. "as in NohBoard.\n\n"
		.. "NohBoard Background / Key Transparency make it see-through (the text stays solid). Turn on NohBoard Own "
		.. "Colours to use your own background, key, pressed key and text colours instead of the style's.\n\n"
		.. "NohBoard Remove Green Screen (on) makes the pure green in NohBoard's pictures and backgrounds see-through "
		.. "(NohBoard draws on green for OBS). A picture is cleaned once, in the background.\n\n"
		.. "Keep Mouse Position (Paused) shows a see-through cursor where the mouse was on the frame you are on, and "
		.. "puts the mouse back there when you unpause.\n\n"
		.. "Holding right click while paused keeps the cursor locked like in the game, so unpausing with it held "
		.. "doesn't turn the camera.\n\n"
		.. "Chat: what you type in the chat bar while recording is saved with your TAS, letter by letter. Test "
		.. "types it into the chat bar again on the same frames and sends it, so a command like /e dance2 makes you "
		.. "dance again.\n\nA normal message is really sent again every time, so other players see it. Replay Chat "
		.. "turns it off. It works with Roblox's current chat only." },
	{ "world", "Client Objects and the world",
		"Sync Client Objects (on by default) is one switch for everything besides your character that follows your "
		.. "TAS.\n\n"
		.. "Client Objects: parts only your game moves, like moving, falling and swinging platforms, pushboxes, "
		.. "vanishers and morphs. They are saved with your TAS, put back while testing and scrubbing, and smooth at "
		.. "any frame rate. Only the ones on screen or within 25 studs are kept, so files stay small.\n\n"
		.. "Button & Obby Mechanism Sync: the EToH kit's buttons and timers (timed switches, pressure plates, "
		.. "countdown doors, disappearing parts) are saved with every press. While paused, the timers wait.\n\n"
		.. "EToH Kit Objects: the kit's own timers follow your TAS's clock. Beat blocks follow its time, turret "
		.. "bullets are saved with their hits, pushboxes stay hidden until they spawn, and bounce pad and launcher "
		.. "effects play again in Test.\n\n"
		.. "Older kit ziplines: go back into a ride and unpause, and the ride starts again where it was. Go to a "
		.. "frame off the zipline (or start Test) and a ride going ends. This works with Sync Client Objects off too.\n\n"
		.. "Kit swings and vines: the one you ride is saved with each frame. Go back before the grab and the ride "
		.. "ends the kit's way (the swing hangs where it rests, the vine shows again, no cooldown left); unpause in "
		.. "the middle of a ride and it starts again there. Test grabs and lets go on the saved frames.\n\n"
		.. "Lighting changes are kept with your TAS too.\n\n"
		.. "Death & Respawn Recording (Record Death & Respawn): your TAS can go through deaths, and playback carries "
		.. "on with the new character.\n\n"
		.. "Tool Actions Support (Record Tool Actions): equipping, unequipping and using tools. If a tool isn't there "
		.. "during playback, it's skipped." },
	{ "speed", "Speed Hack (Slow Motion)",
		"The speed hack slows the game down while you record, like playing a video slower. Test still plays your "
		.. "TAS at normal speed.\n\n"
		.. "Speed Hack turns it on, and Speed Hack Speed sets how slow (0.1 to 1).\n\n"
		.. "Toggle Speed Hack {key:toggleSpeedHack} switches it on and off while recording (bind it in Controls first).\n\n"
		.. "Speed Hack In: where it works, Create (recording, the default) and / or Idle (nothing is saved there).\n\n"
		.. "Gravity, walking, jumping, animations, the zoom and the world (spinners, platforms, swings, conveyors, "
		.. "bounce pads, ziplines, the kit's timers) all slow down with it.\n\n"
		.. "Roblox's physics only runs on some frames and everything waits in between (Frame Step), so walking, "
		.. "jumping, landing and coyote time feel exactly like normal speed. The frames in between are drawn "
		.. "smoothly, but things the kit's scripts move still move in steps.\n\n"
		.. "While it is on, Roblox's physics takes every step on its own (Fixed stepping; it is put back after).\n\n"
		.. "Show Trajectory: lines show where you are about to go, like the Geometry Dash mods. The green line is where "
		.. "the keys you hold take you; the red one is where a jump right now would take you.\n\n"
		.. "Hold jump and the jump is what happens, so only green shows. In the air only green shows too, except right "
		.. "after walking off an edge, when you can still jump (coyote time).\n\n"
		.. "The lines follow Roblox's own character rules: the state, the floor under you and your targets once a frame, "
		.. "the push every physics step, at your frame rate, so a jump at 60 FPS and at 240 FPS each get their own path. "
		.. "Your body turns the way the game turns it, and a truss is only climbed when you face it.\n\nFalling with no key "
		.. "held, a truss or ledge you can climb in front of you catches you.\n\n"
		.. "Lodges too: in shift lock, turned side-on between two walls closer than you are wide, you hang there while you "
		.. "hold a key, and the line stops there.\n\nA wall that leans back a little carries you up when you press into it in "
		.. "the air (an uplodge). Between odd poles a lodge is luck, so there the line only knows once you hang.\n\n"
		.. "Trajectory Time sets how far ahead the lines go, and Show Trajectory In picks Idle, Create (paused too: the "
		.. "lines start from the frame shown) and / or Test. They are TASpectrum's prediction of Roblox's movement, so they "
		.. "can be a little off further ahead. They never change your run.\n\n"
		.. "Show TAS Path draws the whole run, start to finish, in blue while you test it or pause in Create, with a "
		.. "yellow tick where each jump starts. It is the recorded path itself, not a prediction.\n\n"
		.. "Trajectory Thickness sets how thick the lines are, and each line has its own colour (Trajectory Colour, Jump "
		.. "Line Colour, TAS Path Colour, TAS Path Jump Colour). On a phone the line follows how far the thumbstick is "
		.. "pushed (a gamepad's stick too), and the jump button counts as holding jump.\n\n"
		.. "They also follow the EToH kit: bounce pads bounce them, a jump inside a jump launcher launches them, "
		.. "conveyors carry them, and trusses are climbed (the red line on a truss is a jump off it: straight out when "
		.. "you hang still, steeper while you climb up, flatter while you climb down).\n\n"
		.. "Moving parts count too: a moving platform you stand on carries the lines, and the lines land on parts where "
		.. "they will be, guessed from how fast they move and spin right now.\n\n"
		.. "That guess is a straight line, so parts "
		.. "that swing or turn back are less exact further ahead. Parts moved by the game's scripts are only seen with "
		.. "Sync Client Objects on." },
	{ "glide", "Glide Manipulation",
		"A glide happens when you fall fast along a part in shift lock, strafing with A / D, with your torso's "
		.. "corner turned into the part's side. If the torso starts a physics step 0.1 - 0.2 studs inside the part, "
		.. "Roblox may push it out hard: your fall stops or slows and you get thrown outward, tilted.\n\n"
		.. "Normally that's down to luck. With Glide Manipulation on, Glide Chance decides it for each part you hug: "
		.. "0 % never glides, 100 % always glides, and anything in between rolls once per part.\n\n"
		.. "Sinking into the wall again (falling fast again, or leaving the wall and coming back) can glide again.\n\n"
		.. "TASpectrum only moves you by a few tenths of a stud at most. It works in Idle and while recording, with R6 "
		.. "characters." },
	{ "auto", "Auto Complete",
		"Auto Complete takes your character to a spot you pick (the Pathfinder tab).\n\n"
		.. "Press Pick target and click the spot in the world (Esc cancels). Then press Start: TASpectrum goes into "
		.. "Create mode, reads the parts around you and the spot, finds the easiest way there and draws it in the TAS "
		.. "path's colours (walks in blue, jumps and falls in the jump colour).\n\nWhile it looks, \"Pathfinding...\" "
		.. "shows at the bottom of the screen with the other messages. Any key but the menu key cancels it (on a phone, tap "
		.. "the screen twice, not on TASpectrum's buttons). The tab's Debug rows show what it is doing: the move, the "
		.. "keys held, the target and the plan. The sim being tried is drawn in blue.\n\n"
		.. "On a phone it walks with the game's own movement instead of keys; tap the screen twice to stop it while it "
		.. "plays. Its messages (Arrived, Stopped, No way found...) also show on the status line; No way found says which "
		.. "move failed and how.\n\n"
		.. "Then it plays the route with real key presses (W, A, S, D, Space), turning the camera smoothly, and records it "
		.. "as a normal TAS, at normal speed even with the speed hack on.\n\n"
		.. "It stops to line up only before tight jumps, and on poles it runs from each landing straight into the next jump.\n\n"
		.. "Shift lock stays on all the way. Each move is played with the key that turns the camera least (D for most "
		.. "wraps, else A or W), and the camera already turns to the next move before the landing, in strokes as fast as a "
		.. "hand on a mouse.\n\n"
		.. "A way through a platform's gap or round a wall is steered with one key held and the camera. Your own mouse stays "
		.. "free: the see-through cursor in the middle of the screen, right button held, is the one that is recorded.\n\n"
		.. "Knocked off the route or a missed landing: it plans "
		.. "again from where the character is. A missed landing or a fall first goes back to where that move started "
		.. "(the TAS keeps no failed try) and tries it again lined up; too many tries in a row and it stops.\n\nA spot more than 200 studs away is "
		.. "reached a piece at a time: it plans the next 200 studs toward it, follows that, then plans again from there. A search that runs "
		.. "longer than 2 s of planning follows the best part it found and plans again from there.\n\n"
		.. "Search Power (under the buttons) is how much it looks for. High and Max look 2 and 4 times as long before they give "
		.. "up and plan more in every frame (Normal 3, High 8, Max 15 thousandths of a second; less on a phone), so a hard "
		.. "jump is found more often and sooner, with less FPS while it plans.\n\n"
		.. "It plans nothing while your character moves, "
		.. "so the FPS are back to normal then.\n\n"
		.. "Shift lock is switched with one LeftShift tap at a time; phones plan without shift-lock moves.\n\n"
		.. "A death while following: it waits for the respawn, goes back in the TAS to where that move started (the TAS "
		.. "keeps no death) and plans around the part it died on. Parts named like kill bricks (kill, lava, spike...) are "
		.. "avoided while another way exists.\n\n"
		.. "A ledge too high for a jump, over a wall of two parts (one on top of the other), is climbed with a wallhop: "
		.. "against the wall in shift lock, jump, and when the falling legs reach the join the camera turns at once and "
		.. "Space stays held, so the body lands on the hidden top and jumps again. Not on phones.\n\n"
		.. "A gap too long for a jump beside such a wall is crossed with a few wallhops in a row along it (sideways "
		.. "wallhops).\n\n"
		.. "A jump blocked by several thin parts (poles) curves between them: the camera turns in smooth sweeps the "
		.. "way a person turns it and the keys follow it, any of W, A, S and D. It is drawn like a wrap.\n\n"
		.. "A truss behind poles or a wall is reached the same way, round them to any of its sides (also side on, "
		.. "A or D held), and a block on a truss's top is where its climb ends.\n\n"
		.. "A truss it can't climb to the top of is a way too: it hangs on its side, goes round its corners and jumps off "
		.. "backwards through the gap onto the next one.\n\n"
		.. "The plan is drawn in the world: walks and jumps in the TAS path's colours, falls orange, climbs purple, "
		.. "wallhops pink, wraps teal. The move it is doing is thicker; a cross marks the goal.\n\n"
		.. "While it plans, small marks show where it has looked. A red cross marks where a move failed or the "
		.. "character died. Show Auto Complete Path (Trajectory settings) turns the drawing off.\n\n"
		.. "It goes on while you use another window, or with Roblox minimised. Stop (the Start button), a pause or any key "
		.. "you press in Roblox hands control back.\n\n"
		.. "Headhitters: onto a platform right over its head it walks back (or whichever way is free) until nothing is over "
		.. "it, jumps there, and walks in on top. The top of a wall right beside a ledge is done the same way: up, then in. "
		.. "Before it goes back over another platform it looks for a jump straight to the next one.\n\n"
		.. "Every move on the route is tried first with the trajectory's own rules. A jump may start back, to the side, "
		.. "late off the edge (to get under a headhitter) or let go of the key in the air. Walls in the way of a walk count.\n\n"
		.. "When nothing plain works it tries a wrap round the part in the way (a block, a stickout, a cylinder, also a "
		.. "turned or leaning one; side on for a tight one), and it climbs trusses and ladders made of parts. Cylinder tops count as floors.\n\n"
		.. "Clear removes the target and the route.\n\n"
		.. "It knows nothing about moving parts or buttons yet. When there is no way, it says how close it "
		.. "got." },
	{ "classiclook", "HappaTAS interface",
		"Settings > Interface switches between the HappaTAS and the Tasability interface. HappaTAS is the menu with "
		.. "Controls, Settings, Saves, Help and More tabs, the stats panels, and V2's mobile buttons on phones. "
		.. "On a phone, More shows Delete, Optimize and Speed (it switches the speed hack on and off, at Speed Hack Speed).\n\n"
		.. "NohBoard and the MicroProfiler aren't on phones (they need a keyboard and a mouse).\n\n"
		.. "HappaTAS Look (in its Settings tab) sets its colours and background.\n\n"
		.. "Main Colour: every colour set to Auto follows it.\n\n"
		.. "Each of the 23 colours has its own row: type #RRGGBB or r, g, b, clear the box for Auto, or click the "
		.. "swatch to open the picker.\n\n"
		.. "Background: a picture link (downloaded once into TASpectrum/Backgrounds, the only time TASpectrum uses "
		.. "the internet), a Roblox image id, or video: and a Roblox video id. Roblox can't play video files from "
		.. "links.\n\n"
		.. "Background Transparency and Background Fit (Crop, Fit, Stretch) set how it looks." },
	{ "compact", "Tasability interface",
		"Everything in one window. Pick it in Settings > Interface (not on phones).\n\n"
		.. "Drag the title bar to move the window, and the corner grip to resize it. The title bar shows the "
		.. "version, the mode (and whether you are paused or recording), a search box that finds settings, and "
		.. "minimise (_), which folds the window down to its title bar.\n\n"
		.. "The tabs: CONTROLS (your TAS, the speed hack, your keys, the MicroProfiler and Unload), SETTINGS, HELP "
		.. "and MORE (the version, credits, update log, Toggle MicroProfiler and Unload). LIBRARY opens your saved TAS "
		.. "files on the left, INSPECTOR the frame's numbers on the right.\n\n"
		.. "In SETTINGS, tick a box to turn a setting on, type a number and press Enter, pick from a list (▼), or "
		.. "click a colour's swatch for the picker. RESET puts a section back to its defaults. Hover a row to read "
		.. "what it does.\n\n"
		.. "In KEYS (on CONTROLS), click a key box and press the new key (Esc cancels), × clears it, and Reset all "
		.. "puts every key back. Two actions on one key are marked; hover one to see the other.\n\n"
		.. "It uses your accent colour, text colours and text size. Move through your TAS with the keys (Back / "
		.. "Forward, Return)." },
	{ "settings", "HappaTAS Fork Settings",
		"Ignore Game Processed: TASpectrum's keys work even when Roblox says the game already used the key. The Menu "
		.. "key always works.\n\n"
		.. "No TASpectrum key does anything while you are typing.\n\n"
		.. "HappaTAS has Settings and Controls tabs in its menu; Tasability has SETTINGS and CONTROLS tabs, with "
		.. "RESET for each section.\n\n"
		.. "A colour swatch opens the colour picker: drag the square and the hue bar, type #RRGGBB or r, g, b, or "
		.. "pick a quick or recent colour. You see the colour while you pick. Cancel puts the old one back, and "
		.. "Reset to default sets the default." },
	{ "profiler", "MicroProfiler",
		"A copy of Roblox's MicroProfiler ({key:microProfiler}).\n\n"
		.. "Time is the last frame, Avg the average of every frame since the count started, and Max the biggest "
		.. "frame so far.\n\n"
		.. "Aggregate Infinite counts the frames, and picking it starts Avg and Max again.\n\n"
		.. "Mode: Detailed, Timers, Counters, Frame or Hidden.\n\n"
		.. "Custom > TAS Timeline shows your TAS on the bar (green is the frame you are on, click to jump there).\n\n"
		.. "[Dump] saves the frames into the place's folder.\n\n"
		.. "Pause or Ctrl+P freezes it, and holding Ctrl lets you click through it. Hover a menu to open it and click "
		.. "a line to pick it." },
	{ "problems", "Common problems",
		"Keys do nothing? You are probably typing in chat or a text box, or the Roblox menu is open.\n\n"
		.. "The mouse is stuck in the middle? The camera is locked while you are paused. Hold Ctrl, or press Look "
		.. "Around {key:lookAround}.\n\n"
		.. "Test doesn't press keys? Keep the Roblox window focused.\n\n"
		.. "The cursor moves too fast in NohBoard? Lower NohBoard Mouse Speed.\n\n"
		.. "Known limits:\n"
		.. "• Other players don't follow your TAS.\n"
		.. "• In slow motion, a push against a loose platform can start a little later (up to about 0.2 s of game "
		.. "time).\n"
		.. "• Kit listeners the executor can't see keep real time.\n"
		.. "• Keep Sync Client Objects on for platforms you need to be exact.\n\n"
		.. "Have fun :)" },
	{ "missing", "Missing executor functions", "" },
}

-- the topics with keys filled in (the controls as bound now) and the missing functions listed
function HelpText.topics(E)
	local out = {}
	for _, t in ipairs(TOPICS) do
		local body = t[3]
		if t[1] == "missing" then
			body = (#Env.notes > 0) and table.concat(Env.notes, "\n") or "None: every feature is available"
		end
		body = body:gsub("{key:([%w]+)}", function(key)
			local k = E and E.controls and E.controls:get(key)
			return "[" .. tostring(k or "?") .. "]"
		end)
		out[#out + 1] = { id = t[1], title = t[2], body = body }
	end
	return out
end

return HelpText
