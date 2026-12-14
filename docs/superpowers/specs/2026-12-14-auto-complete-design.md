# Auto Complete (normal mode): design

Date: 2026-12-14. Status: for dzr's review (builder check done; dzr answered its two questions).

## Intent

TASpectrum plays an obby by itself, from where the character stands to a spot dzr clicks, and records it as a
normal TAS in Create mode. The point: a finished, editable TAS of an obby without playing it by hand. The planned
route is shown with the trajectory's blue line before and while it moves.

This is the first of three modes. This document covers **normal mode** only: moves at a pace that is neither rushed
nor slow, the easiest safe route. Two later modes reuse its pieces:

- **Speedrun** (later): camera snapping, walking straight, fastest time. It will find moves by brute-force search
  with the trajectory sim (try many key sequences, keep the best). Not built now.
- **Realistic** (later): takes time to move the camera, zooms out, sets up each jump like a player. Not built now.

## Goals

1. dzr clicks a spot in the world; TASpectrum finds a way there and plays it, recorded frame by frame in Create mode.
2. The whole planned route is drawn in blue (the trajectory's line) before it starts, and updated when it replans.
3. The easiest route: plain moves (walk, jump, fall, ladder / truss climb) are preferred; techniques only when no
   plain route exists.
4. Every jump or technique is checked with TASpectrum's trajectory sim before it is tried.
5. Dangerous parts are found by testing, not by guessing from names or colours (see "Danger").
6. Dead ends and failures never end the run while another route is left: it rewinds the TAS to the last safe frame,
   marks the failed move as not working, and plans again. The finished TAS holds only the route that worked.
7. If every possible route has been tried and none reaches the spot, it stops, pauses on the last safe frame and
   shows where it got stuck, so dzr can take over from there.
8. All obby techniques, used only when there is no other way (see "Techniques").

## Non-goals (this version)

- Speedrun and Realistic modes (later; the route search and the danger knowledge are built so they can reuse them).
- Finding "the end" by itself (no win-pad or checkpoint detection): the target is always a clicked spot.
- Other players, vehicles, tools, swimming in terrain water.
- Using Roblox's PathfindingService (it can't plan jumps between parts).

## Anti-goals (would make it a failure even if it "works")

- A TAS that touches a kill brick, takes damage or gets teleported somewhere bad on the frames it keeps.
- Robotic motion in normal mode: camera snapping, instant 180-degree turns, techniques where walking works.
- Guessing danger from part names / colours and treating that as fact.
- Breaking anything that works today: Create / Test / Idle, the trajectory line, saving, the Physics tab, both
  interfaces. Auto Complete off = TASpectrum behaves exactly as now.
- Mentioning or crediting any outside script in code, help, README, update log or PRs (dzr: the feature is only
  inspired by one; no code is copied).

## Constraints

- Lives in TASpectrum 3 (src2/), same rules as the rest: conservative Luau, Luau's 200-locals limit, no network
  code, settings in the one settings store, tests on the headless mock (tests3/), release build via
  tools/release3.sh.
- Client side only, through the executor. Executor functions only from docs.projectreal.gg, docs.potassium.pro,
  sunc.su (the touch test needs a touch function such as `firetouchinterest`: check Real's docs before relying on it,
  and fall back to "learn from real touches only" when it's missing).
- Must keep 165+ FPS: planning runs in time slices (like the trajectory's sliced sim: `opts.slice`), never a long
  freeze.
- The TAS it records must be a normal TAS: plays in Test, saves / loads, edits, like one dzr recorded by hand.

## Approaches considered

1. **Plan the whole route, fix it as it goes** (picked by dzr). The tops of parts become "floors"; a cheapest-route
   search finds a chain of walks, jumps, falls, climbs (and techniques when needed) to the clicked spot; every jump
   is checked in the trajectory sim; the full route is drawn in blue; on any failure it rewinds, marks that move
   bad, and replans. Biggest to build, but deliberate-looking, shows the real plan, and Speedrun / Realistic can
   reuse it (they change how it moves, not where).
2. Feel its way forward (head towards the target, try nearby moves, back up from dead ends). Simpler, but wanders,
   slow on big obbies, and the blue line only shows the next step. Not picked.
3. Brute-force search in the simulator (try many key sequences, keep the closest). Precise but slow, wasteful on easy
   walking. **dzr picked this for Speedrun later**, not for normal mode.

## What dzr decided

- Approach 1 for normal mode; approach 3 for Speedrun later.
- The target is a spot dzr clicks.
- Dead end -> reroute until a way is found (rewind the TAS, mark the move, replan).
- Danger is tested, not guessed: a hidden test dummy touches parts the route uses; anything that hurts, kills,
  deletes or moves it is dangerous.
- Parts only the game's server reacts to (the dummy can't trigger them): the real character touches them once, the
  TAS rewinds, and what happened is remembered. A real death or teleport in the game is accepted for this.
- Teleport parts are judged by where they send you: a teleport becomes one more route step ("touch this -> appear
  there"). The route search judges whole routes, never one step: a teleport that sends you farther away is used
  when it leads on to something (another teleport, a shorter path) that makes the whole route to the target the
  cheapest (dzr's example: one teleport takes you farther, a second one from there takes you closer). A teleport
  that leads nowhere useful is simply never part of the cheapest route. Damage or death always counts as bad (a
  death's respawn is not a teleport).
- Speed-changing parts (bounce pads, launchers, conveyors) are "special", usable by the route, not dangerous.
- The game's own scripts count as proof of danger (not guessing): which scripts listen to a part's touches, and the
  kit's own markers (tags, config tables) that say a part kills or hurts. Names and colours still never count.
- The camera is set directly by TASpectrum (exact aim); the recorded mouse doesn't move while it turns. Keys are
  real key presses.
- All techniques, only when there is no other way. Each technique is done the way a player does it. dzr's example,
  an 11-stud wrap: set the character up in the right place, walk, jump as late as possible (shift lock on, using
  coyote time to the end), look straight, and turn when about to land. Whether the TAS pulls it off is decided by
  the sim and the real result, not assumed.

## How it works (the design)

### Using it

- A new **Auto Complete** section (both interfaces, built like the Physics tab rows): a **Pick target** button, a
  **Start** / **Stop** button, a status line ("Planning...", "Testing parts 3/12", "Following route", "Rerouting
  (attempt 4)", "Stuck: no way found"), and later the mode choice (only "Normal" now).
- Pick target: the next click in the world (a raycast from the mouse, TASpectrum's own windows ignored) sets the
  target; a marker is drawn there. Esc cancels.
- Start: switches to Create mode at the current frame (or the paused frame), plans, draws the route in blue, then
  plays and records. Stop, the Pause key, or any key dzr presses that TASpectrum didn't send hands control back:
  the run pauses on that frame like a normal Create pause.

### 1. The map of floors

- Every collidable part near the route area becomes one or more **floors**: the walkable top (flat or sloped up to the
  character's Max Slope Angle), with its outline. Trusses and ladders become **climbs**. Moving parts (kit movers,
  beat blocks, tweened parts) are marked as moving, using what the trajectory already knows about them (it asks
  moving parts where they will be at a time `t`).
- Built in slices, cached per part, rebuilt for parts that move or change (CanCollide, size, CFrame).
- The area grows outwards from the start and the target as the search needs it, so a huge map is not scanned whole.

### 2. The route search

- A cheapest-route search (A*-style) from the floor under the character to the floor under the target.
- Moves between floors: **walk** (same or touching floors, step-up height allowed), **jump** (to a floor within
  jump reach), **fall** (drop off an edge), **climb** (ladder / truss), **teleport** (learned teleport parts),
  **special** (bounce pad / launcher / conveyor, as the trajectory sim models them), and **techniques** (below).
- Cost = time it takes + a penalty for risk + a big penalty for techniques (so a technique is only picked when no
  plain route exists) + learned failures. Every jump / technique edge is checked with the trajectory sim before it
  is accepted; a move whose sim path touches a known dangerous part, or misses the landing, is dropped.
- Waiting is a move too: for timed parts (beat blocks, vanishers) the route can stand and wait for the right moment
  (the trajectory sim already follows beat blocks).

### 3. Following the route (normal pace)

- Moves are played with **real keys** (W / A / S / D, Space, the shift lock key) the way TASpectrum's Replay
  Keyboard sends them, plus camera turns set directly (dzr's choice: exact aim; the TAS saves the camera every frame,
  which is what Test plays back; the recorded mouse stays still), so the recorded TAS is the same as dzr playing: NohBoard shows the keys,
  Test replays it. (My call: real keys over driving the humanoid directly, so the TAS is genuine. Cost: the Roblox
  window must be focused while it runs; when focus is lost it pauses and waits, and says so in the status line.)
- Camera: turned smoothly towards where the character is going, before and during each move; never snapped.
  Normal pace numbers (my call, tunable): turn speed up to about 360 degrees a second, a short settle (about 0.2 -
  0.3 s) before a hard jump or technique, full walk speed otherwise.
- Each frame the real position is compared with the sim's prediction; if it drifts too far (a moving floor, a push),
  it replans from where it is instead of carrying on blind.
- The blue line shows the rest of the planned route; the part already done is the recorded TAS itself.

### 4. Danger: tested, not guessed

- **The game's scripts first (dzr: proof, not a guess):** before any touch test, TASpectrum reads what the game says
  about the part: the scripts connected to its Touched (through the executor's connection list, `getconnections`),
  what those scripts do (they damage / kill / move the toucher: read from the script, its constants or its config),
  and the kit's own markers (CollectionService tags and the kit's config tables for kill bricks, damage parts,
  teleporters). A part the scripts show to be harmful is dangerous without being touched. This matters because many
  kill scripts only react to the local player's own character, which the dummy is not.
- **Test dummy:** for parts the scripts don't settle, a hidden copy of the character (with a Humanoid), parked out of sight. Before the route first uses
  a part (stands on it, touches it in a jump path, or passes it within the body's reach), TASpectrum makes the dummy
  touch that part with the executor's touch function and watches it for a short time (about 0.3 s, my call): health
  dropped, died, deleted, or moved away -> dangerous (moved away -> a teleport, see below). Nothing -> safe.
- **Buttons and other world changes (my call):** a rewind can't undo what a real touch changed in the game (a door
  opened, a checkpoint taken). The route only uses buttons / doors that TASpectrum already puts back on rewind (the
  EToH kit's buttons); other games' buttons are not used as route steps.
- **Not dummy-tested** (they would trigger something harmless but real): parts the game marks as buttons,
  checkpoints, morph buttons, timed buttons, win pads, spawn locations. Those are learned from real touches only.
- **Real touches:** if the real character takes damage, dies, or gets moved by something that isn't the route's own
  motion (a server-side kill brick or teleporter the dummy couldn't trigger), TASpectrum rewinds the TAS to the last
  safe frame before it, marks that part (dangerous, or a teleport with where it went), and replans. dzr accepted the
  real death / teleport this costs in the game.
- **Teleports:** a touch that moves the dummy or the character without hurting it adds a "teleport" step from that
  part to where it landed. Touched twice with different results -> unreliable -> treated as dangerous.
  Where a teleport goes is only known once it has been touched (by the dummy, or by the real character for a
  server-side one). When no known route reaches the target, untested teleports reachable from the explored floors
  are tried, nearest first: touch, learn where it goes, rewind, search again with that step added. Its destination
  can be anywhere, so the floor map grows around each new destination too.
- **Special parts** (bounce pad, launcher, conveyor): known from the trajectory sim's effects; usable, not dangerous.
- What it learned is kept for the session per place (and could be saved with the place's files later; not now).

### 5. Dead ends and rerouting

- A move fails when: the real result misses the sim's landing, the character dies / is hurt / is teleported badly,
  or it gets stuck (no progress for a while).
- On failure: rewind (the Back / seek machinery Create already has) to the last safe frame before the failed move,
  delete the frames after it, mark that move as failed (learned penalty, or removed after repeated failures), and
  search again from there. The failed attempt never stays in the TAS.
- Repeats until it reaches the target, or until no untried route is left: then it stops, pauses on the last safe
  frame, shows "Stuck: no way found" and draws where it got stuck.

### 6. Techniques (only when there is no other way)

All of them, each as its own move type with a player-style recipe and a sim check:

- **Wraps** (including long wraps, e.g. 11 studs): set up at the right spot and angle, walk, jump at the latest moment
  with shift lock on (coyote time used to the end), look straight, turn when about to land.
- **Wall hops / bouncing:** jump into a wall so the bounce gives another jump higher up.
- **Shift lock flicks (unshiftlocking):** turning shift lock off / on mid-move so the body snaps to another facing (to
  clip a corner or flick around an edge).
- **Coyote / late jumps** and **ladder / truss tricks** (jumping off trusses, truss flicks) as the sim allows.
- New techniques can be added later as more move types without changing the rest.

Each recipe is a timed key-and-camera script. Recipes need the trajectory sim to run **changing input over time**
(see "What's left to the builder").

### 7. Buttons that make platforms appear, and timer buttons

- The EToH kit's buttons (world/buttons: press state and the timer's time left are saved per frame and put back on
  rewind) are route moves: "go and press this button" changes the world. The map reads which parts each button turns
  on (or off) from the kit's own button setup, so those parts become floors (or stop being floors) after the press.
- The route search then plans over the world as it will be: a floor that only exists after a press can be used only
  on a route that presses the button first. A button that turns parts off can be pressed to open a way.
- **Timer buttons:** the parts only stay for the timer's length. A route through them is accepted only if the sim
  times show the character gets across before the timer runs out (with a small safety margin). Pressing again to
  restart the timer, or waiting for a timer to end (parts that a press turns OFF), are moves too.
- In normal mode, if a timed section can't be made at normal pace, the route may hurry through it (no pauses, straight
  lines) rather than give up; if even that is too slow, that route is dropped and "too slow for the timer" is shown
  when nothing else works.
- Other games' buttons: not used as route moves (they can't be put back on rewind, see "Buttons and other world
  changes" above).

## Speed hack (my call)

Auto Complete always runs at 1x: while it runs, Speed Hack / Frame Step are off in Create even when the settings have
them on (keeps key timing, drift checks and rewinds simple). They come back when it stops.

## Changes after dzr tested 3.22 (2026-12-14)

dzr's findings with the step 1 preview: the route walked through a tall block (a simple wrap) and through a cylinder,
it didn't use trusses, and it couldn't do stickout wraps or headhitters. dzr's decisions:

- **Moves are recipes.** Every jump, fall, climb and technique is a short timed script: which keys are held (W, A, D),
  when Space is pressed, where the camera looks, shift lock on or off (the body's facing: its rotation matters around
  corners). The trajectory sim runs these scripts (input that changes over time), so the planner can try several
  variations of a move and keep one that lands; the follower later plays the same script.
- **Variations tried per move:** the takeoff spot along the edge, a running or a standing jump, holding W the whole
  flight or letting go of it, turning in mid-air (to go around a corner), shift lock on or off. Plain variations
  first; the technique variations (wraps) only when the plain ones failed against something in the way.
- **Wraps** (simple wraps around a block, stickout wraps around a part sticking out, wraps around cylinders) and
  **headhitters** (a block above the jump) are found this way, in step 2, not step 4.
- **Trusses:** a climb move: face the truss, walk (or jump) into it, climb to the top, step onto it, go on from there.
  "If the jump is too far but there's a truss that can be climbed, look at the truss and climb it."
- **Walks are checked for walls** (a walk between two touching floors went through a block standing between them).
- **Cylinders keep their real shape:** an upright cylinder's top is a round floor.
- **No pause for easy jumps:** only a tight move (few variations landed, or a technique) stops and lines up first;
  an easy jump is taken straight from the run.
- **While planning**, text at the bottom of the screen: "Pathfinding." / "Pathfinding.." / "Pathfinding..." looping,
  and above it "Press any key to cancel" (on a phone: "Tap the screen twice to cancel", the same double tap that stops
  a TAS in Test). Cancelling stops the planning.

## Suggested build order (each a separate PR, tested before the next; each step gets its own plan, made once the
step before it is tested)

1. Floors + route search + target picking + the blue route drawn (no moving yet). (Done: 3.22.)
2. A smarter planner, preview only: recipes in the sim, move variations, wraps, stickout / cylinder wraps,
   headhitters, truss climbs, wall-checked walks, round cylinder tops, the "Pathfinding" text and cancelling.
3. Following the route in Create mode with real keys and camera (playing each move's recipe), normal pace, a pause
   only before tight moves, replanning on drift.
4. Danger: the test dummy, learning from real touches, teleport steps, rewind and reroute.
5. More techniques (wall hops, shift lock flicks, truss tricks), one at a time.
6. Waiting for timed / moving parts, if not already covered.
7. Buttons: kit buttons as route moves, platforms they turn on / off, timer buttons with the time limit.

## What's left to the builder

- **The trajectory sim takes one constant input** (`Sim.run(start, input, world, opts)`: one `move`, `jump` held
  the whole time, one `tap`). Routes and techniques need input that changes over time (walk, then jump at a frame,
  then turn): either extend the sim to take a key script, or chain runs from each run's end state (the sim would have
  to return its full end state). Pick one and keep the current trajectory line exactly as it is.
- The floor-map data structure, the search's heuristic and caps, slice sizes, the exact pace numbers.
- How the dummy is built and hidden (a stripped clone of the character's limbs + a Humanoid, anchored far away or
  under the camera), and the touch function's fallback when the executor has none.
- Where the Auto Complete section sits in each interface, and its key binds (none by default).
- Live checks in the EToH kit test place once the Real MCP is connected (dzr's rule: say "headless only" until then).
