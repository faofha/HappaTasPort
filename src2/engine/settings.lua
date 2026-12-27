-- ================================================================================================
--  SETTINGS  (TASpectrum engine): one schema of every setting and an in-memory store with change
--  listeners. Each row keeps its V2.38.16 name (`v2`) so Settings.json from V2 can be converted (phase 3).
--  kind "toggle" = 0 / 1, "number" = clamped to min / max (integer: rounded; nonzero: 0 refused),
--  "choice" = one of `options` (matched without case, stored as written there), "color" = "#RRGGBB",
--  "autocolor" = "Auto" or "#RRGGBB" (colours also typed as "r, g, b"),
--  (a text row with pick = true is chosen from a list both interfaces get from E.nohboard:options / :label),
--  "text" = a string of at most 40 characters (or the row's maxLength), "multi" = some of `options`, stored "A,B" in their order ("" for
--  none; Settings:has(key, option) reads one). Every row has a `desc` (the line under its name in the
--  Settings window). pcOnly = a keyboard and mouse thing (NohBoard, the MicroProfiler): no row on a phone.
--  Settings window). Defaults are V2.38.16's; the Appearance rows (phase 5a, no V2 name) come from the mockup.
-- ================================================================================================
local Settings = {}
Settings.__index = Settings

local function row(key, v2, section, default, extra)
	local r = { key = key, v2 = v2, section = section, default = default, kind = "toggle" }
	if extra then for k, v in pairs(extra) do r[k] = v end end
	return r
end
local NUM = "number"
local function choice(options) return { kind = "choice", options = options } end
local function color() return { kind = "color" } end
local function num(min, max, integer) return { kind = NUM, min = min, max = max, integer = integer } end
local function with(t, desc) t.desc = desc; return t end

-- the font families the interface can use (rbxasset://fonts/families/<name>.json)
Settings.FONTS = { "BuilderSans", "GothamSSm", "SourceSansPro", "Roboto", "Montserrat", "Nunito", "Ubuntu", "FredokaOne",
	"Oswald", "Merriweather", "RobotoMono", "Inconsolata" }
local EASINGS = { "Preset", "Linear", "Sine", "Quad", "Cubic", "Quart", "Quint", "Exponential", "Circular", "Back", "Elastic",
	"Bounce", "Custom" }
local function look(key, default, extra, desc) return row(key, nil, "Appearance", default, with(extra, desc)) end
-- (an Appearance row the old New interface used: shown nowhere since V3.12, kept so old settings files load)
local function lookNew(key, default, extra, desc)
	local r = look(key, default, extra, desc)
	r.newOnly = true
	return r
end

Settings.SCHEMA = {
	look("theme", "Default", { kind = "text" }, "Save your look and switch between saved looks"),
	lookNew("glass", "Tint", choice({ "Clear", "Tint", "Frost" }), "Frost blurs the game behind (high graphics only)"),
	lookNew("glassColor", "#232B26", color(), "The colour of the windows' glass"),
	lookNew("glassTransparency", 54, num(0, 100, true), "How much of the game shows through the glass"),
	lookNew("blurStrength", 70, num(0, 100, true), "How strongly Frost blurs the game behind"),
	lookNew("edgeLight", 16, num(0, 100, true), "The light on the windows' edges"),
	look("accentColor", "#3FB950", color(), "Switches, sliders and main buttons"),
	look("textColor", "#FFFFFF", color(), "The interface's text"),
	look("secondaryTextColor", "#B4BBC8", color(), "Explanations and other quieter text"),
	look("recordingColor", "#FF5A5A", color(), "Shown while recording"),
	lookNew("font", "BuilderSans", choice(Settings.FONTS), "The interface's text font"),
	lookNew("numberFont", "RobotoMono", choice(Settings.FONTS), "The font for numbers"),
	look("textSize", 13, num(8, 24, true), "Click the number to type a value"),
	look("interfaceScale", 100, num(50, 200, true), "The size of the whole interface"),
	lookNew("windowCorners", 16, num(0, 24, true), "How round the windows' corners are"),
	lookNew("buttonShape", "Pill", choice({ "Pill", "Rounded", "Square" }), "The corners of buttons and fields"),
	lookNew("shadows", 1, { kind = "toggle" }, "Soft shadows under the windows"),
	lookNew("animations", "Smooth", choice({ "Off", "Smooth", "Snappy", "Bouncy" }), "How the interface moves"),
	lookNew("animationLength", 0.2, num(0.05, 1), "How long a move takes, in seconds"),
	lookNew("easing", "Preset", choice(EASINGS), "The curve moves follow (Preset: the Animations style)"),
	lookNew("easingDirection", "Out", choice({ "In", "Out", "InOut" }), "Where the curve speeds up or slows down"),
	lookNew("bezierX1", 0.25, num(0, 1), "Custom curve: first handle x"),
	lookNew("bezierY1", 0.1, num(-1, 2), "Custom curve: first handle y"),
	lookNew("bezierX2", 0.25, num(0, 1), "Custom curve: second handle x"),
	lookNew("bezierY2", 1, num(-1, 2), "Custom curve: second handle y"),

	row("lockCameraTest", "Lock Camera (Test)", "Playback", 1, { desc = "The camera follows the recorded camera while testing" }),
	row("interpolatePlayback", "Interpolate Playback", "Playback", 1, { desc = "Blends between frames for smooth playback" }),
	row("playbackSpeed", "Playback Speed", "Playback", 1, { kind = NUM, nonzero = true, desc = "How fast Test plays the run (1 = normal)" }),
	row("restartWhenTesting", "Restart When Testing", "Playback", 1, { desc = "Test always starts from the first frame" }),
	row("showCompletionMessage", "Show Completion Message", "Playback", 1, { desc = "Shows TAS Completed when a test ends" }),

	row("lockCameraPaused", "Lock Camera (Paused)", "Create", 1, { desc = "The camera stays on the frame shown while paused" }),
	row("recordDeath", "Record Death & Respawn", "Create", 1, { desc = "Keeps recording through death and respawn" }),
	row("recordTools", "Record Tool Actions", "Create", 1, { desc = "Records equipping and using tools" }),
	row("ignoreGameProcessed", "Ignore Game Processed", "Create", 0, { desc = "Controls work even when the game took the key" }),

	row("speedHack", "Speed Hack", "Speed hack", 0, { desc = "Records in slow or fast motion" }),
	row("speedHackSpeed", "Speed Hack Speed", "Speed hack", 0.5, { kind = NUM, min = 0.1, max = 1, desc = "The speed hack's speed (0.1x to 1x, slow motion)" }),
	-- (no V2 name: the Classic interface shows it as a switch per mode, `classic` = their labels)
	row("speedHackModes", nil, "Speed hack", "Create", { kind = "multi", options = { "Idle", "Create" },
		classic = { Idle = "Speed Hack in Idle", Create = "Speed Hack in Create" },
		desc = "Where the speed hack works: Idle (playing, nothing recorded) and / or Create (recording)" }),
	-- (no V2 name: V2's slow motion had no in-between picture)
	row("smoothSlowMotion", nil, "Speed hack", 1, { hidden = true, desc = "Slow motion: draws the frames between two physics steps (the picture only)" }),
	-- (no V2 name: the torso-edge glide, world/glide.lua)
	-- (classicToo: no V2 name, but Classic's Settings tab shows it as well)
	row("glideManipulation", nil, "Glide", 0, { classicToo = true, desc = "Decides whether a torso-edge glide happens (Idle and recording)" }),
	row("glideChance", nil, "Glide", 50, { kind = NUM, min = 0, max = 100, integer = true, classicToo = true, desc = "0 = never glides, 100 = always glides" }),
	-- (no V2 name, V3.1: Show Trajectory, world/trajectory.lua; Classic shows them too)
	row("showTrajectory", nil, "Trajectory", 0, { classicToo = true, desc = "Shows where you will go: green with the keys you hold, red if you jump now" }),
	row("trajectoryTime", nil, "Trajectory", 1, { kind = NUM, min = 0.1, max = 5, classicToo = true, desc = "How far ahead the lines go, in seconds" }),
	row("trajectoryThickness", nil, "Trajectory", 6, { kind = NUM, min = 2, max = 16, integer = true, classicToo = true, desc = "How thick the lines are, in pixels" }),
	row("trajectoryColor", nil, "Trajectory", "#00FF00", { kind = "color", classicToo = true, desc = "The colour of the line where the held keys take you" }),
	row("trajectoryJumpColor", nil, "Trajectory", "#FF3C3C", { kind = "color", classicToo = true, desc = "The colour of the line where a jump right now would take you" }),
	row("showTrajectoryIn", nil, "Trajectory", "Idle,Create,Test", { kind = "multi", options = { "Idle", "Create", "Test" },
		classic = { Idle = "Show Trajectory in Idle", Create = "Show Trajectory in Create", Test = "Show Trajectory in Test" },
		desc = "Where the lines show: Idle, Create (recording and paused) and / or Test" }),
	row("showTasPath", nil, "Trajectory", 1, { classicToo = true, desc = "Draws the whole run's path while testing or paused, a tick where each jump starts" }),
	row("tasPathColor", nil, "Trajectory", "#00AAFF", { kind = "color", classicToo = true, desc = "The colour of the TAS path" }),
	row("tasPathJumpColor", nil, "Trajectory", "#FFDC00", { kind = "color", classicToo = true, desc = "The colour of the ticks where the TAS path's jumps start" }),
	-- (3.36, no V2 name: Pathfinder's path display, world/autocomplete.lua)
	row("showAutoPath", nil, "Trajectory", 1, { classicToo = true, desc = "Draws Pathfinder's plan by move type, with red crosses where moves failed" }),
	-- (3.5: its own colours, not the TAS path's)
	row("autoPathColor", nil, "Trajectory", "#00AAFF", { kind = "color", classicToo = true, desc = "The colour of Pathfinder's path" }),
	row("autoPathJumpColor", nil, "Trajectory", "#FFDC00", { kind = "color", classicToo = true, desc = "The colour of the jumps on Pathfinder's path" }),
	row("autoPlanColor", nil, "Trajectory", "#288CFF", { kind = "color", classicToo = true, desc = "The colour of the line Pathfinder tries out while it plans" }),
	-- (3.5, no V2 name: shown in the Pathfinder tab only, world/autocomplete's POWER)
	row("searchPower", nil, "Pathfinder", "Normal", with(choice({ "Normal", "High", "Max" }), "How much Pathfinder looks for: more finds more, with less FPS while it plans")),

	row("replayKeyboard", "Replay Keyboard", "Inputs", 1, { desc = "Presses the recorded keys while testing" }),
	row("replayMouseClicks", "Replay Mouse Clicks", "Inputs", 1, { desc = "Presses the recorded mouse buttons while testing" }),
	row("replayMouseMovement", "Replay Mouse Movement", "Inputs", 1, { desc = "Moves the real mouse to the recorded spots while testing" }),
	row("replayChat", nil, "Inputs", 1, { classicToo = true, desc = "Types the recorded chat into the chat bar again while testing" }),
	row("normalizeMouseUV", "Normalize Mouse UV", "Inputs", 1, { hidden = true, desc = "Mouse positions follow the screen size" }),
	row("nohboardCursor", "NohBoard Cursor", "Inputs", 1, { pcOnly = true, desc = "Shows a cursor where the mouse is, for key overlays" }),
	row("pausedMouse", nil, "Inputs", 1, { desc = "Paused: a cursor image shows the frame's mouse; unpausing puts the mouse back there" }),
	row("invisibleMouseSpeed", "Invisible Mouse Speed Multiplier", "Inputs", 1, { pcOnly = true, kind = NUM, min = 0.01, max = 1, desc = "How fast the hidden mouse moves when the camera is locked" }),
	row("windowGuarding", "Window Guarding", "Inputs", 1, { desc = "Stops replayed input when the Roblox window isn't focused" }),

	-- (NohBoard inside Roblox, PC only: NohBoard's own keyboards, from its zip put in TASpectrum/NohBoard)
	row("showNohBoard", nil, "NohBoard", 0, { pcOnly = true, classicToo = true, desc = "Shows a NohBoard keyboard with the keys held (the frame's keys while testing or paused)" }),
	row("nohboardLayout", nil, "NohBoard", "", { pcOnly = true, kind = "text", pick = true, maxLength = 200, classicToo = true, desc = "Click to pick a keyboard (put NohBoard's zip in TASpectrum/NohBoard first)" }),
	row("nohboardStyle", nil, "NohBoard", "", { pcOnly = true, kind = "text", pick = true, maxLength = 200, classicToo = true, desc = "Click to pick a style for the layout (or NohBoard's default)" }),
	row("nohboardFont", nil, "NohBoard", "Layout", { pcOnly = true, kind = "choice", options = { "Layout", table.unpack(Settings.FONTS) }, classicToo = true, desc = "The keys' font: Layout = the style's own" }),
	row("nohboardAllKeys", nil, "NohBoard", 0, { pcOnly = true, classicToo = true, desc = "Live: shows every key you hold, TASpectrum's own control keys too" }),
	row("nohboardMouseSmoothing", nil, "NohBoard", 50, { pcOnly = true, kind = NUM, min = 0, max = 500, integer = true, classicToo = true, desc = "Mouse speed arrow averaging (ms): lower reacts faster, 165 = about NohBoard's own" }),
	row("nohboardMove", nil, "NohBoard", 0, { pcOnly = true, classicToo = true, desc = "Drag it to move it, its bottom-right corner to resize it (clicks on it aren't recorded)" }),
	row("nohboardX", nil, "NohBoard", 0, { pcOnly = true, kind = NUM, min = 0, max = 100, classicToo = true, desc = "Where it sits across the screen (%): 0 = left edge, 100 = right edge" }),
	row("nohboardY", nil, "NohBoard", 100, { pcOnly = true, kind = NUM, min = 0, max = 100, classicToo = true, desc = "Where it sits down the screen (%): 0 = top edge, 100 = bottom edge" }),
	row("nohboardSize", nil, "NohBoard", 0, { pcOnly = true, kind = NUM, min = 0, max = 400, classicToo = true, desc = "% of the layout's own size; 0 = fits the screen's corner" }),
	row("nohboardBackgroundTransparency", nil, "NohBoard", 0, { pcOnly = true, kind = NUM, min = 0, max = 100, integer = true, classicToo = true, desc = "How see-through the background is (%); 0 = as the style has it" }),
	row("nohboardKeyTransparency", nil, "NohBoard", 0, { pcOnly = true, kind = NUM, min = 0, max = 100, integer = true, classicToo = true, desc = "How see-through the keys are (%); the text stays solid" }),
	row("nohboardRemoveGreen", nil, "NohBoard", 1, { pcOnly = true, classicToo = true, desc = "Makes NohBoard's green screen (the pure green in its pictures and backgrounds) see-through" }),
	row("nohboardOwnColors", nil, "NohBoard", 0, { pcOnly = true, classicToo = true, desc = "Use the five colours below instead of the style's" }),
	row("nohboardBackgroundColor", nil, "NohBoard", "#000000", { pcOnly = true, kind = "color", classicToo = true, desc = "The background (with Own Colours on)" }),
	row("nohboardKeyColor", nil, "NohBoard", "#3C3C3C", { pcOnly = true, kind = "color", classicToo = true, desc = "A key that isn't held (with Own Colours on)" }),
	row("nohboardPressedColor", nil, "NohBoard", "#FFFFFF", { pcOnly = true, kind = "color", classicToo = true, desc = "A held key (with Own Colours on)" }),
	row("nohboardTextColor", nil, "NohBoard", "#FFFFFF", { pcOnly = true, kind = "color", classicToo = true, desc = "The text on a key that isn't held (with Own Colours on)" }),
	row("nohboardPressedTextColor", nil, "NohBoard", "#000000", { pcOnly = true, kind = "color", classicToo = true, desc = "The text on a held key (with Own Colours on)" }),

	row("syncClientObjects", "Sync Client Objects", "World sync", 1, { desc = "Client objects, button timers, lighting and the EToH kit follow the TAS" }),
	row("smoothClientObjects", "Smooth Client Objects", "World sync", 1, { follows = "syncClientObjects", desc = "Fills the gaps between client object frames smoothly" }),
	row("frustumCullingCO", "Frustum Culling CO", "World sync", 1, { follows = "syncClientObjects", desc = "Only records client objects on screen or close by" }),
	row("syncButtonTimers", "Sync Button Timers", "World sync", 1, { follows = "syncClientObjects", desc = "Timed buttons follow the TAS clock" }),
	row("syncLighting", "Sync Lighting", "World sync", 1, { follows = "syncClientObjects", desc = "Records and replays lighting changes" }),
	row("kitScriptsOnTasClock", "Kit Scripts On TAS Clock", "World sync", 1, { follows = "syncClientObjects", desc = "The EToH kit's scripts run on the TAS clock" }),
	row("syncKitObjects", "Sync Kit Objects", "World sync", 1, { follows = "syncClientObjects", desc = "Beat blocks, turrets and other kit objects follow TAS time" }),

	-- (in HappaTAS's Settings tab a box that goes to the next choice when it is clicked. V3.12: the New interface is
	-- gone and Classic is called TASpectrum; a saved "New" or "Classic" loads as TASpectrum)
	row("interface", nil, "Interface", "HappaTAS", { kind = "choice", options = { "HappaTAS", "Tasability" },
		aliases = { new = "HappaTAS", classic = "HappaTAS" },
		desc = "HappaTAS: a menu, stats and save slots. Tasability: one window with tabs" }),
	row("showStatsIdle", "Show Stats (Idle)", "Interface", 1, { desc = "Shows the stats in Idle" }),
	row("showStatsCreate", "Show Stats (Create)", "Interface", 1, { desc = "Shows the stats in Create" }),
	row("showStatsTest", "Show Stats (Test)", "Interface", 1, { desc = "Shows the stats while testing" }),
	-- (3.5: off = everything the interface moves is there at once)
	row("smoothAnimations", nil, "Interface", 1, { classicToo = true, desc = "Switches, messages and drop-downs move smoothly; off: at once" }),
	-- (3.5, Tasability: the small Inspector while the menu is closed, ui/compact/inspector)
	row("inspectorClosed", nil, "Interface", 1, { desc = "Shows a small inspector while the menu is closed" }),
	row("inspectorCorner", nil, "Interface", "Bottom right", { kind = "choice", options = { "Top left", "Top right", "Bottom left", "Bottom right" },
		desc = "Where the small inspector is" }),
	row("statsTextSize", "Stats Text Size", "Interface", 11, { kind = NUM, min = 6, max = 30, integer = true, desc = "The size of the stats text" }),
	row("showMicroProfiler", "Show MicroProfiler", "Interface", 0, { pcOnly = true, desc = "Shows the MicroProfiler" }),
	row("microProfilerScale", "MicroProfiler Scale", "Interface", 1, { pcOnly = true, kind = NUM, min = 0.5, max = 4, desc = "The size of the MicroProfiler" }),
	row("microProfilerTextOffset", "MicroProfiler Text Offset", "Interface", 0, { pcOnly = true, kind = NUM, min = -6, max = 6, integer = true, hidden = true, desc = "Moves the MicroProfiler's text up or down" }),
	row("allowPlayerGuiInterface", "Allow PlayerGui Interface", "Interface", 0, { hidden = true, desc = "Lets the interface sit where game scripts can see it" }),
	-- (HappaTAS Look: the HappaTAS interface's own colours and background; only its Settings tab shows them.
	-- A colour row is "Auto" (follows the Main Colour, ui/classic/palette) or a colour typed / picked)
	row("classicMainColor", nil, "HappaTAS look", "#003481", { kind = "color", classicOnly = true, desc = "The colour every Auto colour follows (darker parts stay darker)" }),
	row("classicWindow", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "The main menu, stats panels, merge dialog and join message" }),
	row("classicPanel", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Lists, the slot list and a slot's expansion" }),
	row("classicButton", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Buttons, key buttons, text boxes and a save slot that is on" }),
	row("classicShade", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Tab buttons, list rows, credits and update log backs" }),
	row("classicScrollBar", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Scroll bars" }),
	row("classicLight", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Switch tracks and other light fills" }),
	row("classicText", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "All ordinary text" }),
	row("classicDarkText", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Merge stats text and other dark labels" }),
	row("classicLabelText", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Black text: expand arrows" }),
	row("classicPlaceholder", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "The hint in an empty text box" }),
	row("classicSectionTitle", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Settings section titles" }),
	row("classicOutline", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Window outlines" }),
	row("classicFieldOutline", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Text box and list outlines" }),
	row("classicDivider", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Row dividers and highlight outlines" }),
	row("classicLine", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "The title line and default outlines" }),
	row("classicLightOutline", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "White outlines and borders" }),
	row("classicCancel", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "The Cancel button" }),
	row("classicWarning", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Merge stats when a merge can't be done" }),
	row("classicMergeOk", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Merge stats when a merge can be done" }),
	row("classicToggleOff", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "A merge option that can't be picked" }),
	row("classicIconButton", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "Close and expand icon buttons" }),
	row("classicSwitchOn", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "A switch's knob when on" }),
	row("classicSwitchOff", nil, "HappaTAS look", "Auto", { kind = "autocolor", classicOnly = true, desc = "A switch's knob when off" }),
	row("classicBackground", nil, "HappaTAS look", "", { kind = "text", maxLength = 500, classicOnly = true, desc = "A picture link, a Roblox image id, or video:<Roblox video id>; empty = none" }),
	row("classicBackgroundTransparency", nil, "HappaTAS look", 40, { kind = NUM, min = 0, max = 100, integer = true, classicOnly = true, desc = "How much the window colour shows over the background (%)" }),
	row("classicBackgroundFit", nil, "HappaTAS look", "Crop", { kind = "choice", options = { "Crop", "Fit", "Stretch" }, classicOnly = true, desc = "How the background fills the menu" }),
	-- (V2.38.16's 5 sound settings went with V2.38.17: a V2 Settings.json that has them converts without them)

	-- (V3.16, the Physics tab: a switch and a value per character value, world/physics. Off = the game's own value;
	-- on = held every frame and saved in the run. Shown only in the Physics tab of both interfaces. 3.18: the tab shows
	-- the values only, as boxes: an empty box = the switch off (onKey / switchFor link the two, Settings.setBox).
	-- 3.20: a box that isn't held shows the character's own value, every frame while the tab is open; Auto Rotate is a
	-- switch (a click holds it, Reset lets it go))
	row("physWalkSpeedOn", nil, "Physics", 0, { physics = true, switchFor = "physWalkSpeed", desc = "Holds your walk speed at the value below" }),
	row("physWalkSpeed", nil, "Physics", 16, { kind = NUM, min = 0, max = 1000, physics = true, onKey = "physWalkSpeedOn", desc = "Studs a second (Roblox: 16). Type one to hold it, empty to let it go" }),
	row("physJumpPowerOn", nil, "Physics", 0, { physics = true, switchFor = "physJumpPower", desc = "Holds your jump power at the value below" }),
	row("physJumpPower", nil, "Physics", 50, { kind = NUM, min = 0, max = 1000, physics = true, onKey = "physJumpPowerOn", desc = "The jump's starting speed (Roblox: 50). Type one to hold it, empty to let it go" }),
	-- (3.21: Jump Height, Elasticity, Massless and Platform Stand)
	row("physJumpHeightOn", nil, "Physics", 0, { physics = true, switchFor = "physJumpHeight", desc = "Holds your jump height at the value below" }),
	row("physJumpHeight", nil, "Physics", 7.2, { kind = NUM, min = 0, max = 1000, physics = true, onKey = "physJumpHeightOn", desc = "Studs (Roblox: 7.2); held, the jump is by height. Type one to hold it" }),
	row("physGravityOn", nil, "Physics", 0, { physics = true, switchFor = "physGravity", desc = "Holds the world's gravity at the value below" }),
	row("physGravity", nil, "Physics", 196.2, { kind = NUM, min = 0, max = 1000, physics = true, onKey = "physGravityOn", desc = "Studs a second squared (Roblox: 196.2). Type one to hold it, empty to let it go" }),
	row("physHipHeightOn", nil, "Physics", 0, { physics = true, switchFor = "physHipHeight", desc = "Holds how high your body floats above the floor" }),
	row("physHipHeight", nil, "Physics", 2, { kind = NUM, min = -10, max = 50, physics = true, onKey = "physHipHeightOn", desc = "Studs (R15 is about 2, R6 0). Type one to hold it, empty to let it go" }),
	row("physMaxSlopeOn", nil, "Physics", 0, { physics = true, switchFor = "physMaxSlope", desc = "Holds the steepest slope you can walk up" }),
	row("physMaxSlope", nil, "Physics", 89, { kind = NUM, min = 0, max = 89, physics = true, onKey = "physMaxSlopeOn", desc = "Degrees (Roblox: 89). Type one to hold it, empty to let it go" }),
	row("physAutoRotateOn", nil, "Physics", 0, { physics = true, switchFor = "physAutoRotate", desc = "Holds whether your character turns to where it walks" }),
	row("physAutoRotate", nil, "Physics", 1, { physics = true, onKey = "physAutoRotateOn", desc = "Turns to where it walks (Roblox: on). A click holds it, Reset lets it go" }),
	row("physFrictionOn", nil, "Physics", 0, { physics = true, switchFor = "physFriction", desc = "Holds your body's friction" }),
	row("physFriction", nil, "Physics", 0.3, { kind = NUM, min = 0, max = 2, physics = true, onKey = "physFrictionOn", desc = "0 = ice-like, 2 = very grippy (Roblox: 0.3). Type one to hold it, empty to let it go" }),
	row("physElasticityOn", nil, "Physics", 0, { physics = true, switchFor = "physElasticity", desc = "Holds how bouncy your body is" }),
	row("physElasticity", nil, "Physics", 0.5, { kind = NUM, min = 0, max = 1, physics = true, onKey = "physElasticityOn", desc = "0 = no bounce, 1 = very bouncy (Roblox: 0.5). Type one to hold it, empty to let it go" }),
	row("physDensityOn", nil, "Physics", 0, { physics = true, switchFor = "physDensity", desc = "Holds how heavy your body is" }),
	row("physDensity", nil, "Physics", 0.7, { kind = NUM, min = 0.01, max = 100, physics = true, onKey = "physDensityOn", desc = "Weight per size (Roblox: 0.7). Type one to hold it, empty to let it go" }),
	row("physMasslessOn", nil, "Physics", 0, { physics = true, switchFor = "physMassless", desc = "Holds whether your body has no weight" }),
	row("physMassless", nil, "Physics", 0, { physics = true, onKey = "physMasslessOn", desc = "Your body weighs nothing (Roblox: off). A click holds it, Reset lets it go" }),
	row("physPlatformStandOn", nil, "Physics", 0, { physics = true, switchFor = "physPlatformStand", desc = "Holds whether your character is limp" }),
	row("physPlatformStand", nil, "Physics", 0, { physics = true, onKey = "physPlatformStandOn", desc = "Limp: no walking or jumping (Roblox: off). A click holds it, Reset lets it go" }),
}
-- the names the Settings window shows (a V2 row shows its V2 name)
local NAMES = {
	theme = "Theme", glass = "Glass", glassColor = "Glass colour", glassTransparency = "Glass transparency",
	blurStrength = "Blur strength", edgeLight = "Edge light", accentColor = "Accent colour", textColor = "Text colour",
	secondaryTextColor = "Secondary text colour", recordingColor = "Recording colour", font = "Font", numberFont = "Number font",
	textSize = "Text size", interfaceScale = "Interface scale", windowCorners = "Window corners", buttonShape = "Button shape",
	shadows = "Shadows", animations = "Animations", animationLength = "Animation length", easing = "Easing",
	easingDirection = "Easing direction", bezierX1 = "Curve x1", bezierY1 = "Curve y1", bezierX2 = "Curve x2", bezierY2 = "Curve y2",
	interface = "Interface", speedHackModes = "Speed Hack In", smoothAnimations = "Smooth Animations", inspectorClosed = "Inspector With Menu Closed", inspectorCorner = "Inspector Corner",
	pausedMouse = "Keep Mouse Position (Paused)", replayChat = "Replay Chat", showTrajectory = "Show Trajectory", trajectoryTime = "Trajectory Time", trajectoryThickness = "Trajectory Thickness", trajectoryColor = "Trajectory Colour", trajectoryJumpColor = "Jump Line Colour", showTrajectoryIn = "Show Trajectory In", showTasPath = "Show TAS Path", tasPathColor = "TAS Path Colour", tasPathJumpColor = "TAS Path Jump Colour", smoothSlowMotion = "Smooth Slow Motion", invisibleMouseSpeed = "NohBoard Mouse Speed",
	showNohBoard = "Show NohBoard", nohboardLayout = "NohBoard Layout", nohboardStyle = "NohBoard Style", nohboardFont = "NohBoard Font", nohboardAllKeys = "NohBoard Show All Keys", nohboardMouseSmoothing = "NohBoard Mouse Smoothing (ms)", nohboardMove = "Move NohBoard",
	nohboardX = "NohBoard X (%)", nohboardY = "NohBoard Y (%)", nohboardSize = "NohBoard Size (%)", nohboardBackgroundTransparency = "NohBoard Background Transparency (%)", nohboardKeyTransparency = "NohBoard Key Transparency (%)", nohboardRemoveGreen = "NohBoard Remove Green Screen", nohboardOwnColors = "NohBoard Own Colours", nohboardBackgroundColor = "NohBoard Background Colour", nohboardKeyColor = "NohBoard Key Colour", nohboardPressedColor = "NohBoard Pressed Key Colour", nohboardTextColor = "NohBoard Text Colour", nohboardPressedTextColor = "NohBoard Pressed Text Colour",
	glideManipulation = "Glide Manipulation", glideChance = "Glide Chance (%)", showAutoPath = "Show Pathfinder Path", autoPathColor = "Pathfinder Colour", autoPathJumpColor = "Pathfinder Jump Colour", autoPlanColor = "Pathfinder Planning Colour", searchPower = "Search Power",
	physWalkSpeedOn = "Walk Speed", physWalkSpeed = "Walk Speed", physJumpPowerOn = "Jump Power", physJumpPower = "Jump Power",
	physGravityOn = "Gravity", physGravity = "Gravity", physHipHeightOn = "Hip Height", physHipHeight = "Hip Height",
	physMaxSlopeOn = "Max Slope Angle", physMaxSlope = "Max Slope Angle", physAutoRotateOn = "Auto Rotate", physAutoRotate = "Auto Rotate",
	physFrictionOn = "Friction", physFriction = "Friction", physDensityOn = "Density", physDensity = "Density",
	physJumpHeightOn = "Jump Height", physJumpHeight = "Jump Height", physElasticityOn = "Elasticity", physElasticity = "Elasticity",
	physMasslessOn = "Massless", physMassless = "Massless", physPlatformStandOn = "Platform Stand", physPlatformStand = "Platform Stand",
	classicMainColor = "Main Colour", classicWindow = "Window", classicPanel = "Panel", classicButton = "Button", classicShade = "Shade", classicScrollBar = "Scroll Bar", classicLight = "Light Fill", classicText = "Text", classicDarkText = "Dark Text", classicLabelText = "Label Text", classicPlaceholder = "Placeholder Text", classicSectionTitle = "Section Title", classicOutline = "Outline", classicFieldOutline = "Field Outline", classicDivider = "Divider", classicLine = "Line", classicLightOutline = "Light Outline", classicCancel = "Cancel", classicWarning = "Warning", classicMergeOk = "Merge OK", classicToggleOff = "Toggle Off", classicIconButton = "Icon Button", classicSwitchOn = "Switch On", classicSwitchOff = "Switch Off", classicBackground = "Background", classicBackgroundTransparency = "Background Transparency", classicBackgroundFit = "Background Fit",
}
-- (V3.1: a row with `follows` is no setting of its own any more: it always has the value of the row it follows
-- (Sync Client Objects does what six settings did). `hidden` rows are fixed values (V3.1 removed them as settings).
-- Both are shown nowhere and never saved or read from a file; the code reading them by their key is unchanged.)
Settings.byKey, Settings.byV2, Settings.followers = {}, {}, {}
for i, r in ipairs(Settings.SCHEMA) do
	r.order = i
	r.name = NAMES[r.key] or r.v2
	Settings.byKey[r.key] = r
	if r.v2 then Settings.byV2[r.v2] = r end
	if r.follows then
		r.hidden = true
		local list = Settings.followers[r.follows] or {}
		list[#list + 1] = r.key
		Settings.followers[r.follows] = list
	end
end

-- nil when the value isn't allowed (V2 Settings.Sanitize)
local function hexColor(v)
	if type(v) ~= "string" then return nil end
	-- ("r, g, b": three whole numbers 0 - 255)
	local r, g, b = v:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
	if r then
		r, g, b = tonumber(r), tonumber(g), tonumber(b)
		if r > 255 or g > 255 or b > 255 then return nil end
		return string.format("#%02X%02X%02X", r, g, b)
	end
	local h = v:match("^#?(%x+)$")
	if not h then return nil end
	if #h == 3 then h = h:sub(1, 1):rep(2) .. h:sub(2, 2):rep(2) .. h:sub(3, 3):rep(2) end
	if #h ~= 6 then return nil end
	return "#" .. h:upper()
end

function Settings.sanitize(def, v)
	if def.kind == "choice" then
		if type(v) ~= "string" then return nil end
		local low = v:lower()
		for _, o in ipairs(def.options) do
			if o:lower() == low then return o end
		end
		if def.aliases and def.aliases[low] then return def.aliases[low] end
		return nil
	elseif def.kind == "color" then
		return hexColor(v)
	elseif def.kind == "autocolor" then
		-- ("Auto": follows the Main Colour; "" or any case of "auto" too)
		if type(v) == "string" then
			local t = v:gsub("^%s+", ""):gsub("%s+$", "")
			if t == "" or t:lower() == "auto" then return "Auto" end
		end
		return hexColor(v)
	elseif def.kind == "text" then
		if type(v) ~= "string" or #v > (def.maxLength or 40) then return nil end
		return v
	elseif def.kind == "multi" then
		-- (several of `options`: stored as "A,B" in the options' order, "" for none; a list works too)
		if type(v) == "table" then v = table.concat(v, ",") end
		if type(v) ~= "string" then return nil end
		local picked, any = {}, false
		for word in v:gmatch("[^,]+") do
			local w = word:gsub("^%s+", ""):gsub("%s+$", ""):lower()
			if w ~= "" and w ~= "none" then any = true end
			for _, o in ipairs(def.options) do if o:lower() == w then picked[o] = true end end
		end
		local out = {}
		for _, o in ipairs(def.options) do if picked[o] then out[#out + 1] = o end end
		if any and #out == 0 then return nil end
		return table.concat(out, ",")
	end
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	if def.kind == "toggle" then return (v ~= 0) and 1 or 0 end
	if def.integer then v = math.floor(v + 0.5) end
	if def.min and v < def.min then v = def.min end
	if def.max and v > def.max then v = def.max end
	if def.nonzero and v == 0 then return nil end
	return v
end

function Settings.new(errs)
	local values = {}
	for _, r in ipairs(Settings.SCHEMA) do values[r.key] = r.default end
	return setmetatable({ values = values, listeners = {}, anyListeners = {}, errs = errs }, Settings)
end

function Settings:get(key) return self.values[key] or 0 end

function Settings:on(key)
	local v = self.values[key]
	return v ~= nil and v ~= 0
end

-- a multi row: is `option` one of those picked
function Settings:has(key, option)
	local v = self.values[key]
	if type(v) ~= "string" then return false end
	return ("," .. v .. ","):find("," .. option .. ",", 1, true) ~= nil
end

-- false when the key is unknown or the value isn't allowed; listeners run only on a change
function Settings:set(key, v)
	local def = Settings.byKey[key]
	if not def then return false end
	v = Settings.sanitize(def, v)
	if v == nil then return false end
	if self.values[key] == v then return true end
	self.values[key] = v
	local list = self.listeners[key]
	if list then
		for _, f in ipairs(table.clone(list)) do
			local ok, err = pcall(f, v)
			if not ok and self.errs then self.errs:report("setting " .. key, err) end
		end
	end
	for _, f in ipairs(table.clone(self.anyListeners)) do
		local ok, err = pcall(f, key, v)
		if not ok and self.errs then self.errs:report("settings", err) end
	end
	-- (the rows that follow this one take its value, with their own listeners)
	local fl = Settings.followers[key]
	if fl then for _, fk in ipairs(fl) do self:set(fk, v) end end
	return true
end

-- f(key, value) after any change (the settings file saves on it); returns a function that removes it
function Settings:onAny(f)
	local list = self.anyListeners
	list[#list + 1] = f
	return function()
		local i = table.find(list, f)
		if i then table.remove(list, i) end
	end
end

-- f(value) after each change; returns a function that removes it
function Settings:changed(key, f)
	local list = self.listeners[key]
	if not list then
		list = {}
		self.listeners[key] = list
	end
	list[#list + 1] = f
	return function()
		local i = table.find(list, f)
		if i then table.remove(list, i) end
	end
end

-- a number as a box shows it: at most 3 decimals, no trailing zeros (Roblox stores 196.2 as 196.19999694...)
function Settings.numText(v)
	if type(v) ~= "number" then return tostring(v) end
	local t = string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", "")
	if t == "-0" then t = "0" end
	return t
end
-- (3.18 / 3.20, the Physics tab's boxes) the held value while held, else live (the character's own value now: nil =
-- no character, an empty box); On / Off for a switch value
function Settings.boxText(store, def, live)
	local v
	if store:on(def.onKey) then v = store:get(def.key) else v = live end
	if v == nil then return "" end
	if def.kind == "toggle" then return (v ~= 0 and v ~= false) and "On" or "Off" end
	return Settings.numText(v)
end
local ON_WORDS = { on = 1, ["true"] = 1, yes = 1, ["1"] = 1, off = 0, ["false"] = 0, no = 0, ["0"] = 0 }
-- what was typed in it: empty = let go; a value = held at it (on / off for a switch value); false = refused. shown
-- (3.20): what the box showed when it was taken; left as it was, a value that isn't held stays the game's own
function Settings.setBox(store, def, text, shown)
	local t = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if shown ~= nil and t == shown and not store:on(def.onKey) then return true end
	if t == "" then
		store:set(def.onKey, 0)
		return true
	end
	local v
	if def.kind == "toggle" then
		v = ON_WORDS[t:lower()]
	else
		v = tonumber(t)
	end
	if v == nil or store:set(def.key, v) == false then return false end
	store:set(def.onKey, 1)
	return true
end

return Settings
