# Auto Complete, closed loop: Part 1 research and plan

Status: plan for review. No code is changed by this document.
Base: main b49f03f (TASpectrum 3.27).

## 1. What the current Auto Complete does (checked)

Checked by reading the modules on main and by tests in the live client (EToH kit test
place, about 270 FPS, frame cap 240). "Live" marks a live measurement.

| Area | What it does today |
|---|---|
| Destination | Click with MouseButton1, or a touch that is not game processed, while picking; a ray from the camera. A point not on a floor snaps to the nearest floor. Escape cancels picking. Picking range 1000 studs. |
| Start | From Idle or paused Create, it asks for Create mode, plans while paused, then unpauses and follows. |
| Planning | One A*-style search over the floors in a box around start and target (margin 60 studs). Runs in a coroutine, 3 ms a frame. World = the trajectory's world without moving parts or beat blocks. The scan happens once per plan. |
| Recording | The run is recorded as a normal TAS in Create mode while it follows, so the result is an ordinary .tas. |
| Following | Pilot presses real keys (keypress / keyrelease VK codes W A S D Space LeftShift) on every device and turns the camera at the script turn rate. Shift lock by a LeftShift tap. |
| Checks while following | Drive events: drifted off the route (3 studs), stuck (2 s), fell (0.5 s), missed the landing, couldn't line up. Each replans (pause, plan again from where it is). More than 5 replans on the same move: "Stuck: reason". |
| Death | Health 0: the run stops, "Character died". Live: with Record Death off the TAS kept its frames up to the death minus the last one and went to Idle (mode 1). The setting "Record Death & Respawn" defaults to ON for new users. |
| Cancel | While planning: any keyboard key, or two taps if the device counts as touch-only. While following: a user key press stops it ("Stopped: you pressed a key"). A touch does nothing while following. |
| Window | An inactive Roblox window pauses the run ("Waiting for the Roblox window"). |
| Messages | Status goes only to the "autoStatus" channel (the Auto Complete overlay). The normal status line (toast in the New interface, bottom text in HappaTAS/Classic) never shows it. Live: the run above produced 4 autoStatus messages and 0 status messages. |

### The six reported problems: cause found or still open

| # | Problem | Cause | How sure |
|---|---|---|---|
| 1 | Grabs the truss / ladder when it shouldn't (Space held) | Live: holding Space while touching a truss gives Climbing > Jumping > Freefall cycles (5 grabs in 2.5 s, top reached 21.6 vs 23.5 without Space). Roblox lets go when Jump is pressed while climbing. The pilot holds Space through whole jump moves, so near a truss it grabs and drops. | Measured |
| 2 | Shift lock wrong at start | The pilot toggles shift lock with a LeftShift tap and only knows the state from MouseBehavior. Live: the change shows 2 frames after the tap. A second tap inside that window flips it back. Start doesn't wait for the first change. | Measured timing; the wrong toggle itself is not reproduced yet |
| 3 | Input arrives late | Live: keypress W changes MoveDirection 1 frame later; Humanoid:Move changes it the same frame. Every planned frame is shifted by one, and the model doesn't account for it. | Measured |
| 4 | Keyboard cancel text on a phone | The hint uses Touch.wanted = TouchEnabled and not KeyboardEnabled. Phones with a keyboard flag, or executors that report KeyboardEnabled, get the keyboard text. Live on PC: touch false, keyboard true, PreferredInput KeyboardAndMouse. Fix: use UserInputService.PreferredInput (Touch) instead. | Code + PC flags; a phone was not available |
| 5 | Death ends the run | Section 1 (Death). No rewind exists. | Measured |
| 6 | Stuck after a failed plan | After 5 replans the run ends but the mode stays where the last replan left it (paused Create). Nothing in the status line says so (problem 6 = problem "messages"). | Code; live reproduction still to do in PR 2 |

## 2. Research

I can't watch videos. I used source code, wiki pages and text from video pages only. The
list of sources is at the end.

### 2.1 Baritone (Minecraft), read from its source

- Movement types with a cost in ticks each (walk 4.63, sprint 3.56, falls from a table, jumps
  with a +2 penalty). One number per move lets A* compare everything.
- A* with "best so far" partial paths (7 weights from 1.5 to 10): if the goal can't be reached
  in time it still returns the best piece that gets at least 5 blocks away, and walks it.
- Time limits: 0.5 s first try, 2 s on failure; 4 s / 5 s for the next segment. The next
  segment is planned while the current one runs (when less than 7.5 s of the current one is
  left) and spliced on.
- Executor: off the path by more than 3 blocks cancels at once, more than 2 for 10 s
  cancels; a move taking 100 ticks longer than its cost cancels; the next 5 moves' costs are
  rechecked; failure = plan again from where the player is.
- Far goals: a goal outside the loaded area becomes "get closer in X/Z", replanned as the
  world loads.

### 2.2 A public Roblox navigator script (read from its source, MIT licence)

- About 59,000 lines of Lua in 18 files. Nothing is random: the "dots" shown while it plans
  are the surfaces A* has finished (its search frontier), drawn as dots. **So "random dots" is
  a picture of the search, not a sampling planner.** This changes PR 4 (section 3.4).
- Graph = walkable surfaces split into pieces; A* edges between surfaces within reach;
  cost = walk time + wait time + the move's own time, plus a failure risk:
  `cost + risk x (cost + 0.25 s)`. Risk rises for a pair of parts where a step failed before
  (learned penalty) and for "ghost" parts.
- Budget 2.2 ms a frame (6.5 ms while standing), hard cap 7.5 ms; it yields inside the search.
- Plans again in the background while it keeps following a safe part of the route; replan
  checks at most every 0.25-0.35 s.
- Kill parts: names (kill, lava, death, damage, spike, laser, void, ...), attributes
  (DamageType, Kill, Hazard), configuration children, plus parts it saw kill the player.
- Moving parts: tracks speed, spin and tweens of parts to predict where they will be.
- Reach limits: 160-stud radius, 500 parts, fall limit 8 studs per move.

### 2.3 Geometry Dash bots and sampling planners

Geometry Dash bots that "beat" levels work because the game is deterministic: they try
inputs, keep the ones that survive, and rewind (savestates) on death. TASpectrum has the
same tool: the TAS can be rewound frame by frame. Sampling planners (RRT and variants) pick
random points and grow a tree toward them; they help in open 3D space but obbies are
narrow graphs of parts where A* over parts is better. Use sampling only for the inside of
one hard jump (which take-off point, which yaw, when to press), not for the whole route.

### 2.4 Top players and techniques

Players: BoomSasok, Gehadimad, Skitsuna, a6iq1. Found their channels, notable clears and
video titles only; no written technique notes by them. Techniques from text sources
(glitchingdocs, DevForum, a JToH guide):

| Technique | What it is | Plan |
|---|---|---|
| Ladder / truss flick | Shift lock on, flick the camera sideways and tap jump while climbing: an extra boost up | Add as a move in PR 7 (measure live first) |
| Wallhop | Jump against a seam of two parts flush in a wall, flick the camera as the feet reach the seam | PR 7, measure live; depends on FPS |
| Truss crossing / wrapping | W + A/D slides along a truss side; first person around a truss | PR 7 |
| Wraparound | Jump around a wall corner | PR 3 (it is an ordinary air move with a turn) |
| Lag / freeze tricks (LHJ, freezes) | Need a client freeze | Not used: not repeatable from a script, and a TAS shouldn't freeze the client |
| Corner / dance clips | Clip through thin walls | Not used by default (they break the obby's intent); maybe later as an opt-in |

## 3. Design

### 3.1 Parts and how they talk

```
target  -->  Planner (time sliced, A* over parts + move library)  --> Route (moves)
                    ^                                                    |
          Death memory, failure memory                                   v
                    |                       Executor (per frame: keys, camera, shift lock)
                    |                                                    |
                    +-------- Monitor (expected state vs real state) <---+
                                     |
                               Watchdog (time, recoveries) -> Rewind / replan / stop
```

New modules (small, one job each), all under src2/world/auto/:
- `watch.lua`: Monitor. Each frame compares the real position, speed and state with the
  forward model's prediction for that frame.
- `danger.lua`: kill parts: names / attributes / configs, plus parts seen killing ("touch it
  and see": rewind if it kills).
- `memory.lua`: death and failure memory (part pairs that failed, killers).
- `rewind.lua`: rewinding the TAS to a safe frame.
- `waypoints.lua`: long distance (stages / checkpoints as goals).
- `techniques.lua` (PR 7): extra move kinds.

Existing modules keep their jobs: floors / moves / recipes / route (planner), drive / pilot
(executor), the trajectory's sim (forward model).

### 3.2 Movement types and costs

Every move has a cost in seconds (like Baritone's ticks) plus a risk (like the reference
script): `cost = time + risk x (time + 0.25)`. Moves: walk, jump (same level, up to 9 studs
up from a run, measured), drop (down to 10+ studs, measured), ladder / truss climb (11.2
stud/s measured), wraparound, and from PR 7 flick / wallhop. Risk = 0 for a move the model
is sure of, more for tight jumps (the existing tight check), more for parts that failed or
killed before.

### 3.3 Forward model

The existing trajectory sim (Roblox's walk / air rules at 1/240 s steps, measured in earlier
rounds) predicts each frame. Fixes: count the 1-frame key delay (problem 3); model Jump
held near a truss as "let go" (problem 1), so the planner releases Space before reaching a
truss; walking speed / gravity / jump power read from the humanoid each plan.

### 3.4 Planner (time sliced)

- A* over parts with the move costs, run in a coroutine, 3 ms a frame on PC, 1.5 ms on a
  phone (the reference script uses 2.2 ms).
- Best-so-far partial routes (Baritone's 7 weights): if the target isn't reached within the
  time limit, follow the best piece that gets closer, and keep planning.
- Plan the next piece while following the current one (when less than ~3 s of moves are
  left).
- The "dots" while planning = the parts A* has finished, drawn as dots (section 2.2). No random
  sampling for the route. Sampling only inside a hard jump (take-off spot x yaw x press
  time, checked with the forward model).

### 3.5 Executor and monitor (closed loop)

Each frame: executor sets keys / camera from the move; monitor compares with the forecast.
Tolerances (start values, tuned by measurement): position 0.5 studs on a floor / 1.0 in the
air, speed 3 stud/s, state within 2 frames. Small error: correct inside the move (steer).
Big error: rewind to the last frame where the state matched and try again (TAS mode), up to
3 times, then replan.

### 3.6 Watchdog

No progress toward the target for 1 s of TAS time = recovery. 8 recoveries in 30 s of TAS time
= stop with a clear message. The run never ends in a silent paused state (problem 6).

### 3.7 Death memory and rewind

On death: rewind the TAS to the last frame before the death (the TAS never contains a
death), mark the killer part (the touched part from the last frames), add it to danger,
replan from there. A part that only looks dangerous (name / colour) is avoided unless no
other route exists; then it is touched once and checked ("touch it then see"), with a rewind
if it kills. Works with Record Death on or off (rewind happens before Roblox's respawn).

### 3.8 Display (PR 8)

The route as the trajectory's line, the planning dots, a marker on killers and failed
moves, and the next 3 moves as text. Limits like the reference: at most 64 dots, 32 line
pieces.

### 3.9 Messages and mobile (PR 1)

- Auto Complete status also goes to the normal status line (toast / Classic bottom text).
- Touch: decide by UserInputService.PreferredInput == Touch (problem 4). Cancel on a phone:
  two taps while planning AND while following (today only while planning), with a "Sure?"
  question.
- Movement on a phone: Humanoid:Move (same-frame input) instead of keypress; the touch
  controls are taken over while running and given back after.

### 3.10 Shiftlock (PR 5)

Read the real state (MouseBehavior LockCenter) before every toggle; tap once, wait for the
change (measured: 2 frames), retry after 0.5 s; never tap twice inside the wait. A route
says per move whether it wants shift lock.

### 3.11 Long distance (PR 3 + PR 9)

Waypoints: the checkpoints between start and target (found by name / SpawnLocation /
touched-part events), planned one stage at a time, so the scan box stays small (Baritone's
"get closer" goal). Parts that stream in are picked up by a rescan at each waypoint.

### 3.12 Speed hack

Locked at 1x while Auto Complete runs, restored after.

### 3.13 Time budget

Planner 3 ms (PC) / 1.5 ms (phone) a frame, monitor + executor under 0.2 ms a frame;
measured with the live meter, gated in the bench.

## 4. The nine PRs, in order

| PR | Contents | Proven by |
|---|---|---|
| 1 | Mobile cancel and messages: PreferredInput, cancel while following, status line, Humanoid:Move on phones | Unit tests + live on PC with emulated flags; a test on a real phone |
| 2 | Closed loop: monitor, watchdog, rewind on a missed move, the 1-frame key delay, release Space near trusses, no silent stop | Tests per tolerance + live runs on the kit place |
| 3 | Mechanics + long distance: measured jump / drop limits, wraparounds, waypoints | Tests + live runs 50+ studs and 3 stages |
| 4 | Planner upgrades: best-so-far partials, plan ahead, sampling inside hard jumps, the frontier dots | Tests + time budget measured live |
| 5 | Shiftlock | Live: 20 starts with shift lock on / off, 0 wrong |
| 6 | Death rewind and resume, danger + memory | Live: kill part on the route, run arrives, TAS has 0 deaths |
| 7 | Techniques: ladder / truss flick, wallhop, truss crossing | Measured live first; added only if repeatable from a script |
| 8 | Path display | Screenshots + frame cost |
| 9 | Master's Difficulty Chart Obby stage 1 to 300 | Tracked per stage (section 5) |

## 5. Tests and measurement

- Unit tests in tests3/ for every new module; the full gate (test_all3.sh) per PR.
- Live runs in the EToH kit place per PR (before / after numbers in each PR).
- Master's obby: a table per stage: arrived yes / no, time, replans, rewinds, deaths
  rewound, the move that failed. Goal: stage 300 (required), all 380 (optional).
- Survey of Master's obby (stages, checkpoints, streaming, kill parts, where stage 300 is):
  in the game itself, after its id is confirmed (the listing says 6429911702, 380 stages in
  14 tiers; not checked yet).

## 6. What could not be checked yet

- A phone (problem 4 is from code and PC flags only).
- The shift lock mistake itself (timing measured; the wrong toggle not reproduced).
- Problem 6 live.
- Master's obby in the game.

## 7. Sources

- Baritone source, github.com/cabaletta/baritone (AStarPathFinder, AbstractNodeCostSearch,
  ActionCosts, Moves, the movement classes, PathExecutor, PathingBehavior, Settings,
  FEATURES.md).
- A public Roblox navigator script's source (MIT): navigator planner, physics config,
  sense, view, controller, forecast.
- glitchingdocs.gitlab.io (wallhop, ladder flick, truss flick, pressure fling, J-frames,
  freeze); devforum.roblox.com/t/flicking-camera-allows-climbing-wall-intersections/298135;
  a JToH guide on Wattpad (truss crossing / wrapping, corner clip, dance clip).
- Player pages: YouTube channel pages and video titles, playboard.co, namu.moe (Skitsuna),
  the Hardest Obbies List (a6iq1). No video was watched.
- Master's obby: rolimons.com/game/6429911702 and a Sporcle quiz (stage tiers).
