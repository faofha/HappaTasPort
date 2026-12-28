# TASpectrum

TASpectrum (formerly HappaTAS) as **one client-side Luau script** for Roblox executors. It records and replays TAS
(tool-assisted speedrun) runs frame by frame and saves them as compact `.tas` files in
`<executor workspace>/TASpectrum/<PlaceId>/`.

**Latest version: TASpectrum V3.5**: two interfaces, HappaTAS (V2's menu, the default) and Tasability, with a
Show Trajectory line that follows Roblox's own character rules at your frame rate, an exact slow-motion speed hack and Glide Manipulation, on top of TASpectrum 3.0 (then called TASpectrum), a rewrite
from scratch of HappaTAS V2.38.17 with a library for your runs and smaller files that save faster. Every V2
feature stays, a TAS editor changes frames you already recorded, and your old runs and settings carry over.
No network code (one exception: a HappaTAS Look background picture you link).

Run `wow` (or `wow1`, the same file) in your executor.

## Quick start

1. Run the contents of `wow` in your executor while you are in the game. Real is the executor it is made
   for; other executors with the sUNC functions mostly work (Help > Missing executor functions lists what yours lacks).
2. Press `2` (Create). Left click unpauses and pauses: you record while it is unpaused.
3. While paused, `F` / `G` step one frame back / forward, `R` / `T` hold back / forward. Unpausing on an
   earlier frame cuts the frames after it.
4. Press `3` (Test) to play the run back, `1` (Idle) to stop.
5. The Editor tab changes frames you already recorded, while paused in Create: pick one or a range on its timeline.
6. `M` opens HappaTAS's menu (Controls, Settings, Physics, Pathfinder, Editor, Saves, Help, More). In Tasability, `M` hides or shows its
   window.

## Default controls (all can be changed: HappaTAS's Controls tab, Tasability's KEYS list)

| Action | Key |
| --- | --- |
| Idle | 1 |
| Create | 2 |
| Test | 3 |
| Pause | Left Click |
| Unpause | Left Click |
| Forward | T |
| Back | R |
| Forward 1 Frame | G |
| Back 1 Frame | F |
| Unpause 1 Frame | V |
| Return | E |
| Look Around | L |
| Optimize TAS | Q |
| Delete TAS | Backspace |
| Menu | M |
| MicroProfiler | F6 |
| Toggle Speed Hack | none |

Forward / Back are held; Ctrl+P pauses the MicroProfiler. No TASpectrum key does anything while you type in
chat or a text box.

## Two interfaces

- **HappaTAS** (the default; called Classic before V3.12): V2.38.17's interface on the new engine, the menu on
  `M` with Controls, Settings, Physics, Pathfinder, Editor, Saves, Help and More, and V2's stats panels. Its own **HappaTAS Look** (in its
  Settings tab): a Main Colour that every colour on Auto follows, a row (and a colour picker) for each of the 23
  colours it draws, and a background: a picture link (downloaded once into `TASpectrum/Backgrounds`,
  one of TASpectrum's two network uses, with NohBoard's download), a Roblox image id or a Roblox video id (`video:123`; video files from links
  don't play in Roblox).
- **Tasability** (in Tasability's style; no code or assets taken from it): one main window with a title bar
  (version, the mode, a settings search, minimise to the title bar), tabs CONTROLS / SETTINGS / PHYSICS / PATHFINDER / EDITOR / HELP / MORE and
  two side panels docked to it, LIBRARY on the left and INSPECTOR on the right (the frame's live numbers:
  character, camera, inputs, pinned or folded). Square, dark, with the accent colour on its edges and section
  titles. Its SETTINGS tab and KEYS list: checkboxes, value boxes, dropdowns, colour boxes and key boxes in two
  columns of sections, a RESET per section, descriptions when you hover a row.

Pick one in Settings > Interface > Interface (in HappaTAS, click the box to go to the next one). Both read one
settings store: a setting changed in one shows in the other at once. Settings saved with the old New or Classic
interface load as HappaTAS. Phones (a touch screen without a keyboard) always get HappaTAS, with V2's mobile
buttons. NohBoard and the MicroProfiler need a keyboard and a mouse, so phones don't have them: no settings,
key, More button or help topic for them, and the MicroProfiler never starts there.

## What it does

- **Recording and playback**: per frame the character state, camera and zoom, keyboard, mouse buttons,
  wheel and position, animations, tools, death and respawn. Test replays them (keys and mouse too, if
  you want), at any playback speed.
- **Saves** (HappaTAS) / **Library** (Tasability): every run shows its length, frames, saved date, size, script
  version and whether it used the kit or the speed hack. Folders, search as you type, sort by name / date /
  length, rename, move, delete (with a confirm). New attempt keeps numbered attempts
  (`Name (2)`, `Name (3)`...) grouped under the run.
- **Merging**: join a run before or after the one loaded, standing where they meet.
- **Client objects** (Settings > World sync > Sync Client Objects, on by default; the one switch also covers
  timed buttons, lighting and the EToH kit below): parts only your client
  shows (spinners, moving / falling / swinging platforms, pushboxes, vanishers...) are saved with the run and
  put back while testing and scrubbing. Only the ones on screen are saved. A part that changes for the first
  time while recording (a morph, a vanisher) also gets the state it had before.
- **EToH kit** (Eternal Towers of Hell kit v6.1.3): timed buttons and their timers, lighting changers, beat
  blocks, turrets, pushboxes, morphs.
  - *Kit scripts on the TAS clock*: the kit's own scripts wait, delay and tween on the TAS clock, so they stop
    while you are paused and slow down with the speed hack. Kit scripts that move things every frame (the
    Zipline ride, the Sequencer) get the TAS clock's frame time too.
  - *Kit objects*: beat blocks follow the TAS time, turret bullets are saved in the run (with their hits
    and damage), pushboxes are hidden on frames before they were spawned, and the effects of bounce pads and
    jump launchers are saved and shown again when testing.
  - *Older kit ziplines* (a "Zipline" part with a ClientObjectScript): go back to the middle of a ride and
    unpause, and the ride starts again where it was; go to a frame off the zipline (or start Test) and a ride
    going ends. This works even with Sync Client Objects off.
  - *Kit swings and vines* (Mountables Swing / Vine): which one you ride is saved per frame. Going back
    before the grab ends the ride the kit's way (swing handle back at rest, vine shown again, no cooldown
    left); unpausing in the middle of a ride starts it again there, and grabbing again inside the kit's
    cooldown keeps the ride. Test grabs and lets go on the recorded frames.
- **Physics tab** (HappaTAS's Physics tab, Tasability's PHYSICS tab): your character's Walk Speed, Jump Power,
  Jump Height, Gravity, Hip Height, Max Slope Angle, Auto Rotate, Friction, Elasticity, Density, Massless and
  Platform Stand. Each box shows your character's value
  right now and follows it every frame while the tab is open (a game that sets Jump Power 60 shows 60). Typing a
  value holds it every frame (a booster can't change it); emptying the box, Reset or unloading lets it go and puts
  the game's own value back. Auto Rotate, Massless and Platform Stand are switches: a click holds them on or off,
  Reset lets them go. Holding Jump Height makes the jump go by height (Jump Power wins if both are held). The values are saved in the run on the frames they
  change: paused on a frame, that frame's values are held and the tab shows them; Test uses them frame by frame.
  Older runs load with no changes.
- **Pathfinder** (HappaTAS's Pathfinder tab, Tasability's PATHFINDER tab, with Debug rows of what it is doing): Pick target, then click a spot in the world (Esc
  cancels); Start reads the parts around you and the spot and plans the easiest route of walks, jumps and falls
  there, a little each frame, and draws it in the TAS path's colours. Every move on it is tried first with the
  trajectory's own rules: jumps from further back, to the side, late off the edge (headhitters) or letting go in the
  air; wraps round blocks, stickouts and cylinders (shift lock for tight ones); curved jumps between poles; truss climbs (also round what stands in front of the truss, and up to a block on its top); walls block walks;
  cylinder tops are floors. "Pathfinding..." shows at the bottom while it looks; any key (or two taps on a phone)
  cancels. Start goes into Create mode first; once the route is found it plays it with real key presses (W, A, S, D,
  Space, shift lock for shift-lock wraps) and a smoothly turned camera at normal speed, recorded as a normal TAS,
  lining up only before tight jumps and planning again when the character drifts or misses a landing. Stop, a
  pause or any key you press hands control back; it goes on while another window is in front or Roblox is
  minimised (the character is moved directly then, the keys are still recorded). Clear removes it.
  It knows nothing about kill bricks, moving parts or buttons yet.
- **Speed hack** (Settings > Speed hack): slow motion while recording (0.1x - 1x), like a video played
  slower. The character (walking, turning, jumps, coyote time), gravity, animations, the camera's
  zoom and the world (constraints, conveyors, bounce pads, swings, kit timers) change speed; the run is saved
  in normal time, so Test plays it at normal speed.
  - *Frame Step* (below 1x): nothing is scaled. Roblox's normal physics runs on some frames only (one in two
    at 0.5x) and everything that moves is held still for the others, the humanoid itself too (its state
    machine and timers stand still, so a landing, a jump's push and coyote time take the same game time as at
    normal speed and nothing plays at full speed); only the frames whose physics ran are recorded, each made
    right before its step as at 1x, so walking, jumping, falling and landing come out like normal speed. A
    loose platform you push or stand on is held with you, so slow motion stays slow there too (the push itself
    can start up to about 0.2 s of game time later than at 1x). While Frame Step is on, the workspace's
    physics stepping is Fixed (put back to the game's own value after): Roblox's default adaptive stepping moves
    a character walking on the floor two steps at a time, and with single steps held it walked 20 % too far
    (19.4 studs a game second at 0.5x instead of 16).
  - *Smooth slow motion* (always on): with Frame Step alone the world only moves on the frames whose
    physics ran (41 times a second at 0.25x and 165 FPS), which looks laggy at any frame rate. This draws the
    frames in between, the way games with fixed physics steps do: the character, the loose parts that move
    and the camera are shown where they were a step or two ago, on the way between their real places, so the
    picture moves on every frame. Only the picture changes: everything is back on its real place before Roblox
    works the humanoid or the physics out, and the run recorded is the same with it on or off. A teleport
    isn't glided over. Parts the kit's scripts move (not the physics) still move in steps.
- **Glide Manipulation** (Settings > Glide): decides side-edge glides. With shift lock Roblox turns the
  character toward the camera through physics, so strafing with A / D along a part while falling and turning the
  camera swings the torso's vertical corner into the part's side. A physics step that starts with the torso 0.10 -
  0.22 studs inside the part glides now and then (measured live: 14 of 78 steps; 0 of 24 at 0.06 - 0.09): the fall
  stops or slows, the character is thrown outward and tilts. Which steps start that deep depends on the frame rate
  and the parts' exact positions, so it is normally luck. Glide Chance 0 % never glides (the torso is kept at most
  0.05 deep, a glide that happens anyway is undone), 100 % always glides (the torso is put 0.15 deep; when Roblox
  doesn't glide, TASpectrum makes the glide: the fall cut to 9 %, thrown outward at 17 % of the fall speed,
  tilted), in between is one roll per part hugged. After a glide, sinking into the wall again (the fall fast
  again, or off the wall and back) is a new glide or roll, in the same hug too. Exact part shapes (blocks,
  cylinders, wedges, balls). Idle and recording, R6 only.
- **Show Trajectory** (Settings > Trajectory): a green line where the held keys take you and a red one where a jump
  right now would, in Idle, Create and / or Test (Show Trajectory In). **Show TAS Path** draws the whole run, start
  to finish, in blue while testing or paused in Create, with a yellow tick where each jump starts: the recorded path
  itself (thinned to its turns, within 0.05 stud), not a prediction. The lines know lodges (in shift lock, side-on between two
  walls closer than the body is wide, it hangs while a key is held), uplodges (pressed in the air against a wall leaning
  back, it floats up) and falls onto something climbable with no key held. Every line has its own colour setting. The lines
  are worked out within a small time budget each frame, over as many frames as the device needs (a phone's take a
  few), and are never cut short. On a phone they are drawn as thin boxes (phones didn't render line adornments). It runs Roblox's own character rules ahead, the way the game runs them: once a frame the
  humanoid's state (Running, Jumping, Freefall, Landed, Climbing, at most one change a frame), its floor sensor (rays
  under the torso) and its targets; every 1/240 s physics step the push towards them; at the player's frame rate
  (60 FPS: 4 steps a frame, 240: one, 165: one or two in turn). Walls, ceilings, trusses, bounce pads, jump launchers,
  conveyors and moving parts count. The body turns toward where you walk the way Roblox turns it (a step at a time;
  in shift lock and first person it keeps facing the camera), and a truss is only climbed when the body faces it, so
  a narrow gap passed sideways and a truss walked at backwards come out as in the game. A truss grabbed at speed pulls
  the body in toward it (in the air up to 0.1 from its face, from the ground until it meets the truss), a very fast
  grab bounces off it, and the grab waits for Roblox's ladder check (every frame in the air, every 2nd on the ground),
  so the frame rate counts. Known limits: frame-time
  hitches can't be predicted, and the game itself varies
  with them (off a wedge's top the same start landed up to 0.2 stud apart; a truss grabbed again on the way back
  from a jump was caught 1 - 4 steps apart, 0.2 - 0.9 stud of fall); just past a wedge's top edge the game's
  vertical speed climbs back a little sooner than the line's (up to 0.15 stud); turning around onto a truss you have
  your back to, the game grabs it 0.05 - 0.15 s later than the line (its ladder check sees through the truss's
  lattice); walking sideways into a narrow gap while turning, the game may jam at the gap where the line goes in;
  at extreme speeds (WalkSpeed 50, a jump at 32 into a truss) the game's bounce off the truss can differ by up to 0.7.
- **MicroProfiler** (F6): a copy of Roblox's MicroProfiler (modes, timers, counters, dumps), plus a TAS
  timeline (Custom > TAS Timeline: click a frame to go there).
- **Inputs**: mouse positions replay on any screen size, a fake cursor for NohBoard while the camera is
  locked, mobile thumbstick replay (the dynamic thumbstick, and the fixed thumbstick's stick and ring, which follows
  the finger while touched). Paused in Create, a see-through cursor shows where the mouse was on the
  frame shown (it follows Back / Forward) and unpausing puts the real mouse back there, so the recorded mouse
  doesn't jump (Keep Mouse Position (Paused)). Holding right (or middle) click while paused keeps the cursor
  locked, as in the game, so unpausing with it held doesn't turn the camera.
- **NohBoard** (PC): NohBoard's keyboards drawn inside Roblox. The first time Show NohBoard is turned on (or the
  NohBoard Layout list is opened) with no keyboards in `TASpectrum/NohBoard`, TASpectrum downloads NohBoard's own
  release (v1.3.0, 1.2 MB, from github.com/ThoNohT/NohBoard; one of TASpectrum's two network uses) into that folder
  and unpacks it, and picks `joao7yt/fps` if no layout was chosen. If the download fails, put NohBoard's zip (from its GitHub releases) in
  `TASpectrum/NohBoard` as it is (Real can't read files named .zip, so TASpectrum renames it to .bin itself; if your
  executor can't rename files, rename it by hand, for example to `NohBoard.bin`, or copy the zip's `keyboards` folder
  there instead); every layout in it shows up in the NohBoard Layout list. TASpectrum unpacks its layouts, styles and pictures once (never its program files). Turn on
  Show NohBoard, click NohBoard Layout and pick a keyboard from the list (for example `Normal/us_intl`) and, if you like,
  pick a style the same way under NohBoard Style. As in NohBoard, the list has the global styles first (`global: name`),
  then the layout's own; a new layout keeps the style if it has one of that name, else takes the list's first. Key
  pictures (textures) come with styles, for example `joao7yt/fps`'s own styles. Real loads pictures only from short
  paths (about 50 characters), so a picture whose path is longer is copied once to `TASpectrum/nb` and loaded from there. NohBoard draws its pictures
  and some backgrounds on pure green for OBS's chroma key; NohBoard Remove Green Screen (on by default) makes that green
  see-through: each picture is cleaned once in the background (a copy in `TASpectrum/nb`, NohBoard's own files stay as
  they are) and the key shows its colour until the copy is ready. Live it shows the keys you hold, the mouse wheel and the mouse speed (drawn as NohBoard does: a ring, and a pointer towards where the mouse goes); while testing
  or paused it shows the frame's keys. While you type in chat or a text box it shows the keys you type (they are not
  recorded); NohBoard Show All Keys shows TASpectrum's own control keys too. The mouse speed arrow averages the mouse over
  NohBoard Mouse Smoothing (ms, 50 by default, updated every frame; 165 is about NohBoard's own, 0 = each frame alone); in shift lock, first person or with right click held it barely moves, as in NohBoard itself (Roblox holds the cursor still, so only a quick change of way shows a small flick). NohBoard Font draws the keys' text in another font (Layout = the style's own).
  Caps Lock works as in NohBoard: while it is on, letter keys show capitals (a -> A; Shift with it shows small
  letters again). Live every Caps Lock press switches it (Roblox can't tell whether it was already on when
  TASpectrum started); testing or paused, the Caps Lock presses recorded up to the frame shown. Keys of other shapes than a rectangle (the L-shaped Enter) are drawn without
  their outline. It sits in the bottom-left corner; turn on Move NohBoard to drag it somewhere else or drag its
  bottom-right corner to resize it (clicks on it aren't recorded while Move NohBoard is on), or set NohBoard X / Y
  (% of the screen) and NohBoard Size (% of the layout, 0 = fits the corner). NohBoard Background Transparency and NohBoard Key
  Transparency make it see-through (the text stays solid); turn on NohBoard Own Colours to pick the background, key,
  pressed key, text and pressed text colours yourself instead of the style's.
- **Unload** (HappaTAS: More > Unload TASpectrum; Tasability: Help > Unload TASpectrum, below the topics) undoes everything: no
  interface, connection, hook or changed property is left. Running the script again unloads the copy already
  running, V2 too, and running V2 (from the history) unloads TASpectrum.

## Settings and files

| Section | Settings |
| --- | --- |
| Playback | Lock Camera (Test), Interpolate Playback, Playback Speed, Restart When Testing, Show Completion Message |
| Create | Lock Camera (Paused), Record Death & Respawn, Record Tool Actions, Ignore Game Processed |
| Speed hack | Speed Hack, Speed Hack Speed (0.1 - 1), Speed Hack In |
| Glide | Glide Manipulation, Glide Chance (%) |
| Trajectory | Show Trajectory, Trajectory Time, Show Trajectory In, Show TAS Path, Trajectory Thickness, Trajectory Colour, Jump Line Colour, TAS Path Colour, TAS Path Jump Colour |
| Inputs | Replay Keyboard, Replay Mouse Clicks, Replay Mouse Movement, NohBoard Cursor, Keep Mouse Position (Paused), NohBoard Mouse Speed (at most 1), Window Guarding |
| NohBoard | Show NohBoard, NohBoard Layout, NohBoard Style, NohBoard Font, NohBoard Show All Keys, NohBoard Mouse Smoothing (ms), Move NohBoard, NohBoard X (%), NohBoard Y (%), NohBoard Size (%), NohBoard Background / Key Transparency (%), NohBoard Own Colours, NohBoard Background / Key / Pressed Key / Text / Pressed Text Colour |
| World sync | Sync Client Objects (client objects, timed buttons, lighting and the EToH kit; on by default) |
| Interface | Interface (HappaTAS / Tasability), Show Stats (Idle / Create / Test), Stats Text Size, Show MicroProfiler, MicroProfiler Scale, Smooth Animations |
| Appearance (Tasability) | Theme (saved looks), Accent / Text / Secondary Text / Recording colours, text size, interface scale |
| HappaTAS look (HappaTAS only) | Main Colour, 23 colours (Window, Panel, Button, Shade, Scroll Bar, Light Fill, Text, Dark Text, Label Text, Placeholder Text, Section Title, Outline, Field Outline, Divider, Line, Light Outline, Cancel, Warning, Merge OK, Toggle Off, Icon Button, Switch On, Switch Off), Background, Background Transparency, Background Fit |

Files, in `<executor workspace>/TASpectrum/` (the first start renames the old `HappaTasPort/` folder to it with the
executor's `renamefile`; without it, or when `TASpectrum/` already exists, every file is copied and checked and the
old folder is deleted only when all of them match; then `TASpectrum/.migrated` is written):

- `Settings3.json`: TASpectrum's settings, keys and windows. The first start converts V2's `Settings.json`
  (every setting and key binding; V2's old sound settings are dropped). `Settings.json` itself is never
  written, so V2 keeps its own settings. To convert V2's settings again (say you kept using V2 after trying a
  TASpectrum test build), unload TASpectrum first (Help > Unload TASpectrum, or rejoin; while it runs it writes
  `Settings3.json` again within a moment), then delete `Settings3.json`, then run the script. That also resets
  what only TASpectrum has: the look, the windows and the interface choice.
- `<PlaceId>/`: the runs of that game (`.tas`), folders as real subfolders, and `library.cache` (the runs'
  details, rebuilt when it's missing or out of date).
- Every `.tas` file V2 saved (file versions 1 - 5, and V2's old `.json` slots) opens and plays. A run is saved
  as version 6 only when you save it again; saving writes a temporary file first and checks it, so a failed
  save never touches the old file.
- V2 can't open version 6 files: it says "unsupported file version 6" and leaves the file alone. Keep a copy
  saved by V2 if you want to go back to V2 with a run.

## Files in this repository

- `wow`, `wow1`: the latest script, TASpectrum (release build: `src2/` without comments and blank lines).
- `src2/`: TASpectrum's commented source, one module per file, built in the order of `src2/modules.txt`:
  `platform/` (executor functions), `kernel/` (lifecycle, pipeline, state, events), `engine/` (modes,
  timeline, settings, controls, plugins, merge), `world/` (character, camera, inputs, animations, tools,
  client objects, buttons, lighting, the EToH kit, time control), `persist/` (file formats v7 and v6, the v1 - v5
  readers, library, settings file), `ui/` (both interfaces), `profiler/` (the MicroProfiler).
- `tests3/`: TASpectrum's test suites (headless), `tests3/trace/` the frame-by-frame comparisons with V2.
- `tools/`: build and test scripts.
- `src/parts/` and `tests/`: V2.38.17's source and tests, kept as the reference the traces compare against
  (commit aaa21b6) and for the mock of the Roblox API (`tests/mock/`) both test sets use.
- `docs/superpowers/`: TASpectrum's design (spec) and the plan of each phase.
- Older scripts: `works` (a V2.38.16 copy), `true`, `true real`, `nohboard` (V2.33),
  `HappaTAS_Executor-2.lua` (V2.32). Every version is also in the git history.

## Building and testing

You need bash, Python 3 and the [Luau CLI](https://github.com/luau-lang/luau/releases) (on Windows: Git
Bash or WSL; put `luau` on your PATH, or set `LUAU=path/to/luau`).

```
bash tools/release3.sh                 # writes wow and wow1 from src2/
bash tools/check_release3.sh           # wow / wow1 are the release build of src2/?
bash tools/build3.sh --check           # builds src2/HappaTAS3.lua (with comments) and loads it in the mock
timeout 3600 bash tools/test_all3.sh   # every suite, the traces against V2, the bench (headless mock)
BENCH=1 bash tools/test_all3.sh        # ... plus the 10-minute save / load bench against V2
bash tools/build_test3.sh kit && (cd tests3 && luau run_kit.lua)       # one suite
bash tools/build_test3.sh main wow && (cd tests3 && luau run_main.lua) # one suite on the release build
bash tools/trace3.sh                   # one scripted session on V2.38.17 and TASpectrum, compared line by line
bash tools/bench3.sh                   # cost per frame in every mode against V2
bash tools/savebench3.sh               # save / load time and size of a 10-minute run against V2
python3 tools/check_readme3.py         # this README matches the code (commands, controls)
```

Passing tests do not prove it works in a real game: the mock is not Roblox. Each phase was also checked in a
real Roblox client (spec section 13 has the numbers). `tools/live/meter3.lua` times V2 and TASpectrum in a real
client (development only, never released).

## Making changes

- Edit `src2/`, never `wow` by hand. Then `bash tools/release3.sh` and `timeout 3600 bash tools/test_all3.sh`
  (it warns when `wow` is out of date).
- Luau allows 200 locals per function: big modules keep their state in tables and helpers in `do` blocks.
- Conservative Luau syntax (no `+=`, `//`, backtick strings, `continue`, if-expressions), no network code
  (no HttpGet / request / loadstring).
- V2: `bash tools/release.sh` still builds V2.38.17 from `src/parts/`, into `build/wow_v2` (never `wow`).

## Working on it with Claude Code

Open this folder in Claude Code. If there is a `CLAUDE.md` in the folder, Claude Code reads it
automatically. `CLAUDE.md` and the `claude/` folder are listed in `.gitignore`: personal notes kept
there stay on your own computer and are never pushed to GitHub.

## File format

`.tas` files start with `HTAS` and a version byte. Version 7 (TASpectrum 3.5) and version 6 (before it) have a small uncompressed header
(frame count, length, created / saved time, script version, PlaceId, kit and speed hack use) so the library
never unpacks a whole file, then the frames column by column, deflate compressed (pure Luau: about a
third smaller than LZ4; LZ4 files from older versions still load): numbers are stored as changes of
their 1/1000 value (times 1/1000000), an unchanged value in one byte. A 10-minute run at 240 FPS is about 80 %
of V2's size.
Version 7 holds, for every number, how far it is from what it most likely was (the mouse going on, a zoom slowing down, the
place the speed leads to, the camera behind the body): 21 - 34 % smaller than version 6 for real runs, a moving mouse
much more, saved and loaded as fast. TASpectrum 3.45 and older can't read it. Versions 1 - 5 are V2's (v5: kit events and the speed hack factor, v4: client object clocks).

## Version history (short)

The update log in the script (HappaTAS's More page, Tasability's MORE tab) shows V3.5 (Pathfinder fully released), V3.44 ("Pathfinder: keeps moving across poles, starts on edges and while climbing, says why there's no way"), V3.43 ("Pathfinder: human camera turns, the keys follow the plan, wraparounds seen early"), V3.42 ("Pathfinder tab with debug rows, its messages at the bottom like the others"), V3.41 ("Pathfinder: squeezes past poles, tried and adjusted in the game"), V3.40 ("Pathfinder: the sim squeezes past poles like Roblox"), V3.39 ("Pathfinder: the sim pushes a turned body out of a wall it barely overlaps"), V3.38 ("Pathfinder: curved truss grabs, a block on a truss's top"), V3.37 ("Pathfinder: curved jumps between poles, human camera sweeps"), V3.36 ("Pathfinder: the path drawn by move type, failed moves marked"), V3.35 ("Pathfinder: wallhops up and along a wall of two parts"), V3.34 ("Auto Rotate stays on after Unload when a Test came first"), V3.33 ("Pathfinder: goes back before a death and avoids the part"), V3.32 ("Pathfinder: shift lock tapped once, none on phones"), V3.31 ("Pathfinder: planning dots, a time limit, phones plan lighter"), V3.30 ("Pathfinder: far targets planned piece by piece"), V3.29 ("Pathfinder: a missed landing is rewound and tried again"), V3.28 ("Pathfinder: phones, tap to stop, messages"), V3.27 ("Pathfinder: ladders, taller jumps and drops, no zigzag"), V3.26 ("Pathfinder: the walk on from a landing beside a wall counts"), V3.25 ("Pathfinder: finds shift-lock wraps that take off beside a wall"), V3.24 ("Pathfinder: follows the route (real keys, smooth camera, shift-lock wraps)"), V3.23 ("Pathfinder: wraps, stickout and cylinder wraps, headhitters, truss climbs" and two more lines), V3.22 ("Pathfinder: route preview"), V3.21 ("More physics values"), V3.20 ("Physics tab shows your values"), V3.19 ("Faster trajectory"), V3.18 ("Kit slow motion, physics boxes, trajectory fixes"), V3.17 ("Trajectory: Hip Height and Max Slope"), V3.16 ("Physics tab"), V3.15 ("Client object and kit fixes"), V3.14 ("Optimization fixes")
and V3.13 ("Release"); the history is below.

- **TASpectrum V3.5**: Pathfinder is fully released. Climbs a truss that is shut on top, jumps off its side onto the next one, goes round its corners. Headhitters, hangs under ceilings, winding jumps between walls, small camera turns past poles. Lodges, rotated parts, wraps on the right side with D (the left side only when it is easier). Jumps are done in order, tight ones need far fewer retries, a miss tries again from where it stood. The camera moves like a hand on a mouse, a see-through cursor leaves your own mouse free. Search Power (Normal, High, Max), faster plans, far targets, a way back out of dead ends. A key asks before it cancels, its own line colours, the whole reason when there is no way. Pathfinder on phones: walks the planned way, uses shift lock, plans more in every frame. Rests before parts that hurt, warns about fading parts, goes on with Roblox in the background. Trajectory: lodges, falls onto a truss or ledge that catches you, bounces and slides on walls as in the game. Idle costs less than before while nothing moves. TAS editor: an Editor tab in both interfaces changes what a frame or a range of frames holds (frame time, frames long, keys, mouse, wheel, position, rotation, velocity, spin, state, zoom, camera, shift lock, animation with its time and speed), set or added, with undo and redo; the frames around them stay as they were, and it costs nothing while it is closed. Its timeline shows every frame's keys, position, rotation, camera, zoom, animation and frame time in rows: click or drag to pick frames, zoom from the whole TAS down to single frames (mouse wheel, buttons or two fingers), point at a frame for its exact values. TAS files are 21 to 34 % smaller. HappaTAS UI: NohBoard's options behind one drop-down button, Smooth Animations, no interface sounds. Tasability UI: a small inspector while the menu is closed, new library and inspector, glide settings in Physics. Pathfinder plans in the time each frame has left over. Help is written again for each interface.
- **HappaTAS V3.44**: Pathfinder keeps moving across spaced poles: landed on the next move's floor, it runs straight on into that jump (no walk back to a run-up point, no line-up stop) and jumps when it reaches the takeoff; before each landing the camera already turns toward the next jump (checked in the sim). On small poles it picks a running jump that lets go of W in the air over a standing jump. A retry after a miss still lines up. The camera turns in strokes (a smooth start and stop, lengths that grow with the angle and vary a little, a short pause after turning back), the same strokes in the sim and in the game. Start now finds the floor with the same standing rays as Roblox, so it starts with the character held up on a part's edge, and it starts while climbing a truss or a ladder (the first move climbs on from there, simmed from the real climb). "No way found" now says which move got closest and how it missed (fell short, flew over, hit a wall or its head, or no move reaches it).
- **HappaTAS V3.43**: Pathfinder's camera turns like a hand on a mouse (a spring that speeds up, slows down before the target and never overshoots), and the planner's sim turns it the same way, so the keys played follow the planned path; the keys are the nearest of W / A / S / D around the camera while it turns, and nothing walks backwards. The jump starts when the body will be on the takeoff (the pilot measures how many frames its keys take to arrive). A wrap goes on to its next corner once it has passed the one before, so a late jump still goes round the wall. Rays along each jump see a wraparound, a ledge or a wall too wide to go round before any sim (fewer sims). The Debug rows are down to six, and the sim being tried is drawn in blue while it plans.
- **HappaTAS V3.42**: the Auto tab is called Pathfinder (HappaTAS and Tasability) and shows debug rows: what it is doing (calculating, walking, jumping, wallhopping, travelling to a point...), the move, the keys held, position, speed, target distance, the plan, replans, squeeze tries and deaths. Its Pathfinding... line and cancel hint are the normal bottom messages now, which fade in and out; the menu key and taps on TASpectrum's buttons never cancel or stop a run; a touch is noticed from the last input too.
- **HappaTAS V3.41**: Pathfinder squeezes past poles in shift lock. When no plain jump, thread or wrap gets
  past, the route search notes the move and, once the search is over, plans a squeeze for it: a search in the sim
  that turns the camera smoothly a little each frame (never a snap: live a 45 degree snap against a pole lost the
  run's speed), with every key set and a jump, scored along a guide line round the poles. A truss is climbed from
  the face whose climb reaches the top. While it is followed, a try that starts off the sim's line is planned again
  from where the character stands, and a try that misses is taken back and tried again in the game, each new try a
  small smooth turn of the best one so far, its jump moved by a frame or two.
- **HappaTAS V3.40**: Pathfinder's physics sim follows the real game round poles: a body turned into a part
  (by a camera sweep, at any depth up to 1.2 studs) is pushed out the shortest way, as Roblox does within 1 - 3
  frames (a quick flick, as in a wallhop, still stays in when it is deep); a walk into a wall slides along it
  slower (the wall's friction, measured live); and a truss the body faces past a pole beside it is grabbed, as in
  the game. Two recorded squeezes of the same jump, replayed in the sim, now reach the truss grab both ways round.
- **HappaTAS V3.39**: Pathfinder's physics sim: a body that turns a little into a wall (up to 0.3 studs) is
  pushed straight back out, as Roblox does within a frame or two; deeper it stays, as before (wallhops need that).
  Squeezing past a pole's corner side on now follows the real game.
- **HappaTAS V3.38**: Pathfinder truss climbs: a truss behind poles or a wall is reached along curved ways
  round them, aimed at any of its four faces and counted once the character grabs it; each way is tried facing the
  way it goes and side on (shift lock, the body facing the camera with A or D held, the way people squeeze past
  corners), with Space tapped at once or late off the edge. A block standing on a truss's top is where the climb
  ends (the truss's own top is covered).
- **HappaTAS V3.37**: Pathfinder curved jumps: a jump blocked by several thin parts (poles, the cages of a
  camera-control tower) is planned along the shortest ways between them, each one checked with the trajectory
  simulation; a run that clips a pole moves its corner 0.3 studs out and tries again (twice at most). While
  following it, the camera turns in smooth, human-shaped sweeps a little before each corner and the keys are the ones
  nearest the way to go around the camera (any of W, A, S and D, no shift lock). Drawn like a wrap.
- **HappaTAS V3.36**: Pathfinder's path display: the planned path is drawn with a colour per move type (walks and
  jumps in the TAS path's colours, falls orange, climbs purple, wallhops pink, wraps teal), the move it is doing twice
  as thick, a bigger goal cross, up to 300 planning marks (was 64) and a red cross where a move failed or the character
  died (50 at most). New setting Show Pathfinder Path (Trajectory, on) turns it all off. Lines are 1.5 times as thick
  on phones and are redrawn only when the plan or the current move changes.
- **HappaTAS V3.35**: Pathfinder wallhops: a ledge too high for a jump, over a wall made of two parts (one on top
  of the other, or one inside another), is climbed with a wallhop: flush against the wall in shift lock, jump, and when
  the falling legs reach the join the camera turns 90 degrees at once while Space stays held; Roblox lands the body on
  the hidden top and it jumps again. The join is found by probing just inside the wall; the sim checks the move. A wall
  of one part has no join and gets no wallhop. Not on phones (no shift lock).
  Sideways (horizontal) wallhops: a gap too long for a jump, next to such a wall, is crossed with 1 - 4 wallhops in a
  row along the wall: each turn at the join gives one hop, then the camera faces the wall again while rising, ready
  for the next fall.
- **HappaTAS V3.34**: fix: with Auto Rotate held in the Physics tab, Unload after a Test left the character's
  AutoRotate off (it couldn't turn until a rejoin). Test switches AutoRotate off by itself; the Physics tab took that for
  the game's own value and put it back on Unload. Values TASpectrum writes itself are no longer taken for the game's.
- **HappaTAS V3.33**: Pathfinder and deaths: a death while following no longer ends the run. It waits for the
  respawn, goes back in the TAS to where that move started (the death is cut, with Record Death on or off), remembers
  the part it died on (never a floor or a way through again this session) and plans around it; 5 deaths stop the run.
  Parts named or tagged like kill bricks (kill, lava, spike, damage, ...) are avoided while another way exists, and
  used when there is none.
- **HappaTAS V3.32**: Pathfinder shift lock: after a LeftShift tap nothing taps again until shift lock changed or
  0.5 s passed (a second tap before the first one shows switched it straight back); phones plan without shift-lock
  moves (they have no shift lock).
- **HappaTAS V3.31**: Pathfinder planning: while it plans, dots show where the search has been (at most 64); a
  search that runs longer than 2 s of planning time follows the best part it found and plans again from there; phones
  plan 1.5 ms a frame instead of 3 ms.
- **HappaTAS V3.30**: Pathfinder reaches far targets: a spot more than 200 studs away is planned a piece at a
  time (the next 200 studs toward it, scanned and planned, followed, then the next piece from there), so the scan
  stays small and parts that stream in on the way are found; it stops with "No way found" once a piece gets less
  than 5 studs closer.
- **HappaTAS V3.29**: Pathfinder closes the loop: a missed landing or a fall goes back in the TAS to the frame
  the move started on (nothing of the failed try is kept) and tries the move again lined up, then plans again from
  there; more than 8 tries in 30 s stops it ("Stuck: too many tries"). Space is let go as soon as a jump has taken,
  so a truss next to the takeoff is no longer grabbed and jumped off.
- **HappaTAS V3.28**: Pathfinder on phones: a device whose preferred input is touch (Roblox's PreferredInput,
  so a phone that reports a keyboard counts) gets the tap hints, walks with Humanoid:Move and Jump instead of key
  presses, and two taps stop it while it plays too (taps on the thumbstick or jump button don't count). Its end
  messages (Arrived, Stopped, Cancelled, No way found...) also show on the status line.
- **HappaTAS V3.27**: Pathfinder climbs ladders made of plain parts (rungs), with Roblox's own ladder rule: 27
  rays along the facing, a hit within 0.7 studs with a gap above it; it plans jumps onto blocks up to about 9 studs
  tall (only the torso has to clear the top) and back down from them, taking off and landing beside the block, not
  under it; and it walks straight to a takeoff instead of backing up, and corrects a shift-lock run-in once instead
  of switching between left and right keys.
- **HappaTAS V3.26**: Pathfinder counts the walk on from a landing right past a wall (the body's first stud
  there is the jump's own pose; before, the turned box clipped the wall it had just passed), so the sideways
  shift-lock jump through a narrow slot is planned and followed.
- **HappaTAS V3.25**: Pathfinder finds shift-lock wraps whose takeoff is right beside a wall (the walk to the
  takeoff was checked with the body carried past it, which clipped the wall).
- **HappaTAS V3.24**: Pathfinder follows the route: Start goes into Create mode, plans, then plays the route with
  real key presses and a smoothly turned camera at normal speed (shift lock for shift-lock wraps), lining up only
  before tight jumps, planning again when the character drifts or misses a landing; Stop, a pause or a key you
  press stops it. The run is recorded as a normal TAS.
- **HappaTAS V3.23**: Pathfinder plans smarter: wraps round blocks, stickouts and cylinders (with shift lock
  for tight ones), headhitters (a late jump), truss climbs, jumps from the side or further back, walks checked for
  walls, round cylinder tops. "Pathfinding..." at the bottom of the screen while it plans; any key, or two taps on a
  phone, cancels. Still a preview only.
- **HappaTAS V3.22**: Pathfinder, first step: an Auto tab (Pick target, Start, Clear) plans a route of walks,
  jumps and falls from your character to a spot you click and draws it in the TAS path's colours. Every jump and
  fall is checked with the trajectory's rules first. The character doesn't move along it yet.
- **HappaTAS V3.21**: four more Physics values: Jump Height (held, the humanoid jumps by height; Jump Power held
  too wins), Elasticity (the body's bounciness, beside friction and density), Massless (every part of the body) and
  Platform Stand (limp, a switch). Held every frame, shown live, saved in the run like the others.
- **HappaTAS V3.20**: the Physics tab's boxes show your character's own values (Walk Speed 16, Jump Power 60 when
  the game sets it, the world's gravity...) and follow them every frame while the tab is open, instead of an empty
  box; a box left as it was holds nothing; the names lost their "Value"; Auto Rotate is a switch.
- **HappaTAS V3.19**: Show Trajectory is worked out faster: over a plain flat floor with nothing above it the
  floor sensor's rays are answered from one check of that space (measured live: a line on the tower's open floor
  4.3 ms instead of 5.7), and beat blocks are read once per line instead of once per ray (about 25 % less near
  them); phones work the line out every frame like a PC (20 times a second before).
- **HappaTAS V3.18**: the speed hack slows the kit's own scripts (gradient parts, morphers, beat blocks) even with
  Sync Client Objects off; the Physics tab is value boxes only (an empty box = the game's own value); Show Trajectory
  lands at a jump's top with a high Hip Height (Roblox pulls the body down to it, measured live) and knows when each
  beat block is solid, met at its real size even while it shows the smaller indicator.
- **HappaTAS V3.17**: Show Trajectory follows Hip Height and Max Slope: the line rests 3 + Hip Height over the
  floor (R6) standing, walking and landing; slopes up to 67.5 degrees are walked up (the line stopped at 46); on a
  slope steeper than Max Slope it slides down as the character does (g x sin x cos, the keys don't hold it back) and
  stops at the foot of one walked into; changing a physics value while paused redraws it. Checked against the real
  character in the game (Hip Height 2 - 4, slopes 30 - 70 degrees, Max Slope 20 - 89).
- **HappaTAS V3.16**: a Physics tab in both interfaces: walk speed, jump power, gravity, hip height, max slope
  angle, auto rotate, friction and density, each held while its switch is on and saved in the run on the frames
  it changes (a "Phys" list column; older runs load with none); Reset and Unload put the game's values back.
- **HappaTAS V3.15**: client objects and the EToH kit after going back: the kit's scripts run every frame while
  paused again, and its clock goes to the shown frame's time (paused or unpausing), so keys and other parts the kit
  moves by time show where they were on that frame and its waits pick up where they were; loose (unanchored)
  client objects such as the rope platforms and the kit's MovingPlatform are recorded on every frame, also out of
  view, so pausing, going back and unpausing puts them back where they were, with their speed; character parts
  (yours after a respawn, or another player's) are never taken for client objects.
- **HappaTAS V3.14**: less lag on long runs, on PC and phones: going back, scrubbing and seeking cost the same
  at any run length; pausing and unpausing no longer read the whole run again (the TAS path, timed buttons, client objects, kit turrets, pushboxes, vanishers and
  the held keys only look at the new frames, and drop the ones a cut removes): on a 30,000-frame run going back,
  recording a bit and pausing went from ~60 ms to ~1.3 ms; while paused the kit's frame listeners are looked up every
  8 frames instead of every frame and not called (they stand still); the Tasability team is credited for
  Tasability.
- **HappaTAS V3.13**: Show Trajectory rebuilt on Roblox's frame structure: the humanoid's state, its floor sensor
  and targets once a frame, the push every physics step, at the player's own frame rate; checked live at 60 and 240
  FPS (jumps and ledges within 0.001 stud, landings within a frame; up and off a wedge within 0.1 - 0.15, its
  landing within 0.06; a truss jump's flight within 0.2 and its grab on the way back); the body turns as Roblox
  turns it and only a truss it faces is climbed; a truss under a ceiling: the climb stops 2.03 under it and the body
  is pushed in, a jump there does nothing until the body has slid down far enough (checked live, the climb within
  0.04 on average); no client-object data saved where there are no client objects; Tasability's search bar is laid
  out from its own height, the magnifier on the left and inside the frame; on phones More's Profiler button is now Speed (the speed hack
  on and off, showing the speed); the phone buttons' icons are files in HappaTasPort/Images (about 35 ms to show
  instead of half a second the first time); credits updated; the in-game update log just says Release; renamed TASpectrum (the folder moves from HappaTasPort by itself).
- **HappaTAS V3.12**: Classic is now called HappaTAS and is the default; the New interface is gone (HappaTAS and
  Tasability are left); Help and the update log speak of the two interfaces only; settings saved with New or
  Classic load as HappaTAS; Tasability's own buttons, switches and tabs click.
- **HappaTAS V3.11**: Show Trajectory: jumps and falls land where you really land, walls, ceilings and your head
  stop the line, up and off a wedge, truss hops, the thumbstick and the jump button count; Trajectory Thickness
  and Dashed Jump Line; the speed hack's slow motion walks exactly like 1x; thumbstick replay scaled to the
  screen.
- **HappaTAS V3.1**: the Tasability interface (in Tasability's style); the credits and the whole update log in
  the interface; a shorter Help; a new colour picker (one box, quick and recent colours, live preview); green
  default colours; one Sync Client Objects switch and fewer settings; the speed hack in exact slow motion
  (Frame Step, Smooth Slow Motion, capped at 1x), Speed Hack In, Glide Manipulation, HappaTAS Look, smaller TAS
  files, HappaTAS on phones, the Inspector every frame, Keep Mouse Position (Paused), interface sounds; fixes for
  the face when zoomed in, the zoom through a pause, the speed slider and cut-off text.
- **HappaTAS 3.0.0**: rewritten from scratch. The Inspector and V2's interface on the new engine; a library
  with folders, search, sort and numbered attempts; file format v6 (smaller,
  safe saving); old runs and settings carry over; smaller files that save faster and a clean Unload; touch
  buttons and thumbstick replay on phones; the MicroProfiler on the new engine.
- **V2.38.17**: no sounds, keys replayed with keypress only, the speed hack's walking, turning, jumps,
  gravity and coyote time on the TAS clock, coyote time kept across a pause.
- **V2.38.16**: speed hack up to 4x (fast motion), Frame Step slow motion (normal physics: pushed
  platforms speed up normally), the zoom plays back at normal speed after slow / fast motion, bounce pad and jump
  launcher effects shown when testing, the Zipline ride and Sequencer on the TAS clock.
- **V2.38.15**: bounce pads bounce as high in slow motion, client objects saved from their start state
  (morphs show up before their button is pressed when testing).
- **V2.38.14**: the EToH kit's scripts on the TAS clock (a pause no longer cuts a jump launcher's
  push), beat blocks / turret bullets / pushboxes from the TAS, the speed hack slows the world too,
  Idle leaves the lighting as it is, file format v5.
- **V2.38.13**: speed hack (slow motion while recording), client objects on their own clocks (smaller
  files), 240 FPS frames no longer dropped.
- **V2.38.5 - V2.38.12**: timed buttons and their timer UI, lighting changers, vanishers, beat blocks,
  morphs, camera freeze while paused, first person / shift lock fixes.
- **V2.38.4**: the MicroProfiler's Avg counts every frame.
- **V2.38.3**: the camera script is hooked in place; no visible PlayerGui interface by default.
- **V2.38.2**: every Real executor function checked (keys, mouse replay within 1 px, filtergc).
- **V2.38 / V2.38.1**: the MicroProfiler compared with Roblox's own, frame by frame.
- **V2.37 - V2.37.2**: faster and smaller, no keys while typing, bugs found in a real client fixed.
- **V2.36**: MicroProfiler like Roblox's. **V2.35**: rebuilt into modules.

Credits (HappaTAS: More; Tasability: MORE): Happy_Liam/happa (creator of HappaTAS) and the Tasability team
(creators of Tasability).
