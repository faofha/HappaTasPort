# Auto Complete Step 3: Following the Route Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Start plays the planned route in Create mode with real key presses and a smoothly turned camera at normal pace, recorded as a normal TAS. Each move is played from the recipe the planner checked it with; the character stops to line up only before moves marked tight; when it drifts, misses a landing or gets stuck it plans again from where it is.

**Architecture:** The planner (step 2, 3.23) gives every move a recipe: a takeoff `p`, a direction `dir`, a running start or not, and a timed script (hold W toward a point / in a direction, tap or hold Space, let go). A pure decision module (`world/auto/drive`) turns the route plus the character's state each frame into "hold W? hold Space? look where?" and events (arrived / replan): it walks to each takeoff, lines up there when the move is tight, then plays the script on its own clock. An I/O module (`world/auto/pilot`) presses the keys through the executor's `keypress` / `keyrelease`, turns the camera towards the wanted direction at most 360 degrees a second, and watches for anything that must hand control back. `world/autocomplete` ties them together in Create mode. The planner's sim turns a script's walking direction no faster than the camera can (Task 1), so what was checked is what the follower can do.

**Tech Stack:** Luau (TASpectrum 3, src2/), headless mock tests (tests3/, `luau`), release build tools/release3.sh.

**Spec:** docs/superpowers/specs/2026-12-14-auto-complete-design.md (sections "3. Following the route (normal pace)", "Using it", "Speed hack (my call)", "Changes after dzr tested 3.22")

## Global Constraints

- Conservative Luau (no `+=`, `//`, backtick strings, `continue`, if-expressions); 200 locals per function.
- No network code. Executor functions only from docs.projectreal.gg, docs.potassium.pro, sunc.su (`keypress`, `keyrelease`, `isrbxactive` are used already by world/inputs).
- Planning and following never freeze the game: planning keeps the 3 ms slice; following does O(1) work per frame.
- Keys are real key presses (W, Space); the camera is set directly, never snapped: at most 360 degrees a second; the recorded mouse stays still.
- Some jumps don't need a pause: only a move marked `tight` gets the stop, line-up and short settle (about 0.25 s) before it; any other move is run into at full walk speed.
- Auto Complete always runs at 1x: while it drives, Speed Hack / Frame Step are off in Create even when the settings have them on.
- Stop, the Pause key, or any key the user presses that TASpectrum didn't send hands control back: the run pauses on that frame like a normal Create pause.
- The Roblox window must be focused while it drives; when focus is lost it pauses, waits, and says so in the status line.
- The recorded TAS is a normal TAS: Test plays it, it saves / loads.
- Auto Complete not started = TASpectrum behaves exactly as now (traces SAME).
- Never mention or credit an outside script anywhere.
- Shift-lock wraps (recipes with `face`) aren't followed in this step: when a route needs one, following stops before it with "Stuck: needs a shift-lock wrap (not supported yet)". Planning for a run prefers routes without them (Task 1).
- Out of scope (later steps): danger testing, rewinding to undo a failed move, shift lock, A / D strafing, waiting for timed parts, buttons. MAX_REPLANS failures in a row stop with "Stuck".
- Version 3.24.

## Review Focus

1. A key left held down (W or Space stuck) after Stop, Unload, an error in the frame handler, a lost window or a replan: every exit path releases every key the pilot pressed.
2. The user presses a key while following: W while the pilot holds W can't be told apart; any other key (A, S, D, Space while the pilot doesn't hold it, a TASpectrum control) stops it.
3. The character dies or respawns mid-run: following stops ("Character changed"), keys released.
4. Start from Idle with an existing TAS: Create puts the character on the run's last frame; planning must start after that, from the character's real position.
5. A very short frame (240 FPS) or a long one (30 FPS): a Space tap lasts long enough for Roblox to see it (TAP seconds, not one frame), the camera turn scales with dt, and the script clock follows real frame time.

Each has a test in the task that owns the code (Task 2: 5; Task 3: 1, 2, 5; Task 4: 1, 3, 4).

---

### Task 1: The planner's sim turns no faster than the camera

**Files:**
- Modify: `src2/world/trajectory/sim.lua` (script segments), `src2/world/auto/recipes.lua` (an option to leave shift-lock wraps out), `src2/world/auto/route.lua` (passes it), `src2/world/autocomplete.lua` (plans for a run with it)
- Test: `tests3/test_simscript.lua`, `tests3/test_autorecipes.lua`

**Interfaces:**
- Produces: `Sim.SCRIPT_TURN = math.rad(360)` (radians a second): while a script runs, the walking direction it asks for (`move` or the direction `toward` a point) turns from the previous frame's by at most `SCRIPT_TURN * dt` (about the world Y axis; a stop (no move) and the first frame take the new direction at once). `Recipes.wraps(step, body, blocker, noLock)` and `Route.new(..., opts)` with `opts.noLock`: no shift-lock wraps.

- [ ] **Step 1: Failing tests.** simscript "turn rate": a script `{ { t = 0, move = +X }, { t = 0.2, move = +Z } }` on a big floor: on the frames after 0.2 s the walk direction's yaw moves by at most 6 degrees per 1/60 s frame, and reaches +Z after 0.25 s (within a frame). autorecipes: the simple wrap still found; `Recipes.wraps(step, body, blk, true)` has no `wrap lock` entry; the shift-lock slot course with `noLock` gives no recipe.
- [ ] **Step 2:** Run simscript / autorecipes. Expected: the turn check fails (the direction jumps at once), `noLock` unknown.
- [ ] **Step 3:** Implement. A frame without a script is unchanged (trajectory traces SAME).
- [ ] **Step 4:** simscript, autorecipes, autoroute, automoves, trajectory, trajforce, trajframes: all `0 failed`. Mutation: no turn cap -> the turn check fails.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: scripted walks turn at the camera's pace; plans without shift-lock wraps"`.

### Task 2: Drive, the pure follower

**Files:**
- Create: `src2/world/auto/drive.lua`
- Modify: `src2/modules.txt` (`world/auto/drive` after `world/auto/route`; CRLF file)
- Test: `tests3/test_autodrive.lua`

**Interfaces:**
- Consumes: route steps from step 2 (`search.result.steps`: `{ kind = "walk" | "jump" | "fall" | "climb" | "wrap", from, to, at, p, q, land, time, tight, recipes, index, script }`, the recipe `r = step.recipes[step.index]` with `p`, `dir`, `run`, `aim`, `script` (segments `{ t, move?, toward?, tap?, jump?, face? }`); the last step a walk to the spot); `Floors.inside`, `Floors.heightAt`, `Floors.nearest`.
- Produces:
  - `Drive.new(steps, body) -> drive`; `drive:update(s) -> cmd`, `s = { pos, onFloor, climbing, look, dt }`, `cmd = { w, space, look, event = nil | "arrived" | "replan" | "stuck", reason }`.
  - `drive.index`, `drive.phase` (`"walk" | "approach" | "lineup" | "script" | "air"`).
  - Constants: `RUNUP = 2`, `ARRIVE = 0.6`, `WALK_TURN = math.rad(45)`, `ALIGN = math.rad(8)`, `SETTLE = 0.25`, `TAP = 0.1`, `DRIFT = 3`, `STUCK_TIME = 2`, `STUCK_GAIN = 0.2`, `LAND_Y = 1`.

Behaviour the tests pin:
- Walk steps: look = flat direction to `q`, W while within WALK_TURN of it; reached within ARRIVE.
- A move with a running start (`r.run`): approach the run-up point `p - dir * RUNUP` (on `step.from`); then go along `dir` with W; the script's clock starts on the frame the root passes the takeoff (`(pos - p):Dot(dir) >= 0`). Without a running start: walk to `p`, stop, face `dir`, clock starts after SETTLE.
- `step.tight`: at the run-up point stop (no W), turn to `dir` until within ALIGN, wait SETTLE, then go. Not tight: no stop; the turn happens while walking (W held when within WALK_TURN).
- Script phase: the segment at the clock's time decides: W and look = its `move` / the direction to its `toward`; Space held for TAP from a `tap`'s time, held through a `jump` segment; a segment with neither lets W go. A segment with `face` -> `event = "stuck"`, reason "needs a shift-lock wrap (not supported yet)", before the move starts.
- Landing: the first frame on the floor (or done climbing, standing) after leaving it: on `step.to` (`Floors.inside(step.to, pos, 0.5)` and `|pos.Y - (heightAt + ground)| <= LAND_Y`) -> next step; else `event = "replan"`, "missed the landing". A climb that ends standing on its truss top counts as landed.
- Drift (walk / approach phases): farther than DRIFT from the segment being walked -> replan "drifted off the route"; off the floor 0.5 s in those phases -> replan "fell".
- Stuck: the distance to the current point not down by STUCK_GAIN in STUCK_TIME -> replan "stuck".
- The final walk reached -> "arrived". After any event, update keeps returning it with w = false, space = false.

- [ ] **Step 1: Failing test** `tests3/test_autodrive.lua` (steps from `Route.new(...):run()` on small courses at Y = 200; the root fed each frame from a simple model: W -> move along `cmd.look` at 16 studs/s; Space -> a jump arc with the sim's speed; or the trajectory sim itself for the jump checks). Sections: "walk to the spot", "turning before walking", "an easy jump isn't stopped for" (phases walk|approach|script|air|walk, W never let go before the takeoff), "a tight jump lines up" (phases include lineup, stood still SETTLE, within ALIGN), "the script's timing" (a late0.1 recipe: Space starts 0.1 s after passing the takeoff, held TAP; a let-go recipe: W off at its time), "a wrap's toward points" (look follows each corner), "a climb", "a shift-lock wrap stops", "missed landing", "drift and stuck", "long and short frames" (dt 1/30 and 1/240: Space held >= TAP - dt, same landing).
- [ ] **Step 2:** Run it: module missing.
- [ ] **Step 3:** Implement (pure: no instances, no engine, time only from `s.dt`).
- [ ] **Step 4:** Passes; mutations: lineup for every move; clock started on approach instead of at the takeoff; no landing check; drift off. Each fails a check.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: the follower's decisions (recipes, line-up only when tight, landing, drift, stuck)"`.

### Task 3: Pilot, keys and camera

**Files:**
- Create: `src2/world/auto/pilot.lua`
- Modify: `src2/modules.txt` (`world/auto/pilot` after `world/auto/drive`)
- Test: `tests3/test_autopilot.lua`

**Interfaces:**
- Consumes: `Env.keypress`, `Env.keyrelease` (W = 0x57, Space = 0x20), `E.inputs:windowActive()`, the typing check world/inputs uses, `UserInputService.InputBegan`.
- Produces: `Pilot.new(E)`; `pilot:apply(cmd, dt)` (presses / releases only on change; nothing while the window isn't active); `pilot:releaseAll()` (idempotent); `pilot:turn(look, dt)` (camera yaw about the head, at most `Pilot.TURN_RATE * dt`, `TURN_RATE = math.rad(360)` = `Sim.SCRIPT_TURN`; pitch, distance, roll kept; no overshoot); `pilot:watch(onUserKey)` (a keyboard key the pilot isn't holding, not while typing -> `onUserKey(keyCode)`; returns a disconnect); `pilot.held`.

- [ ] **Step 1: Failing test** `tests3/test_autopilot.lua`: sections "keys" (keypress 0x57 once while held; release + Space; releaseAll twice releases once), "camera turn" (6 degrees per 1/60 s, 1.5 per 1/240 s, same distance and pitch, no overshoot), "the user's keys" (our W ignored, A reported, nothing while typing), "window" (inactive: nothing sent).
- [ ] **Step 2:** Run: module missing.
- [ ] **Step 3:** Implement. Keys go straight to `Env.keypress` / `keyrelease` in a pcall (not through Inputs:press, which follows the Replay Keyboard setting).
- [ ] **Step 4:** Passes; mutations: no rate limit; releaseAll forgets Space; watch reports our own W. Each fails a check.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: the pilot (real W / Space presses, smooth camera turns, the user's keys)"`.

### Task 4: Following in Create mode

**Files:**
- Modify: `src2/world/autocomplete.lua`, `src2/world/time/control.lua` (`SH.Wanted()` returns 1 while `E.autoDriving`)
- Modify: `tests3/test_autocomplete.lua` (Start now enters Create)
- Test: `tests3/test_autofollow.lua`

**Interfaces:**
- Produces: `AutoComplete:start()` (needs a target; Idle -> Create, paused; plans from the character's position with `noLock`; draws the route; unpauses and follows; refused in Test: "Leave Test first"); `AutoComplete:stopRun(status)` (release keys, pause Create if running, end following); `following`, `replans`, `MAX_REPLANS = 5`; `E.autoDriving`; statuses "Planning...", "Following route (move i / n)", "Replanning: <reason>", "Arrived", "Stopped", "Stopped: you pressed a key", "Waiting for the Roblox window", "Stuck: <reason>", "Character changed".
- Each frame while following (PreRender pipe entry): not Create or paused by someone -> stopRun("Stopped"); window inactive -> releaseAll, pause, "Waiting for the Roblox window", unpause when active; character changed -> stopRun("Character changed"); else drive -> pilot; "arrived" -> stopRun("Arrived"); "stuck" -> stopRun("Stuck: " .. reason); "replan" -> release, pause, plan from here (replans + 1; over MAX_REPLANS -> "Stuck: " .. reason), unpause, follow. A finished step resets replans and redraws the line from the current step on.

- [ ] **Step 1: Failing test** `tests3/test_autofollow.lua` (a test ControlModule: W held -> `hum:Move(flat camera look)`, Space newly held -> `M.jumpNow`; `M.humanoidPhysics = true`). Sections: "Start from Idle" (Create, planned while paused, driving at 1x with the speed hack set to 0.5, arrives, paused on the last frame, the walk recorded, no key held, camera never more than 6 degrees a 1/60 s frame), "an easy jump is run into" (W never released before the takeoff), "a tight jump lines up", "Start from Idle with a TAS", "the line shows the rest of the route", "drift -> replan", "Stop and the Pause key", "a key the user pressed", "window lost and back", "respawn", "Unload" (keyrelease 0x57 logged), "Test plays it back" (Test of the recorded run ends within 1 stud of where following ended).
- [ ] **Step 2:** Run: Start doesn't enter Create.
- [ ] **Step 3:** Implement; Unload calls stopRun without pausing and always releases keys.
- [ ] **Step 4:** autofollow, autocomplete, autoroute, automoves, autofloors, autorecipes, speedhack, timecontrol: `0 failed`; mutations: SH.Wanted line removed; releaseAll skipped on stop; replan without pausing. Each fails a check.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: follow the route in Create mode, replan on drift"`.

### Task 5: Start / Stop in both interfaces, 3.24

**Files:** `src2/ui/compact/auto.lua`, `src2/ui/classic/classic.lua` (Start reads "Stop" while planning or following; a new bus event `"autoRunning" (bool)`), `src2/config.lua` (VERSION "3.24", LABEL "V3.24"), `src2/ui/updatelog.lua` (first entry `{ heading = "V3.24", bullets = { "Auto Complete: follows the route (real keys, smooth camera)" } }`), `src2/ui/win/helptext.lua` (the "auto" topic: Start plays the route in Create mode; it stops to line up only before tight jumps; the Roblox window must stay active; any key you press stops it), `README.md`, version pins in tests3/test_bundle, test_help, test_main, test_updatelog, `wow` / `wow1`. Test: `tests3/test_autotab.lua`.

- [ ] **Step 1:** Failing test in test_autotab: after `E.auto:start()` both interfaces' Start buttons read "Stop"; a click stops ("Stopped") and they read "Start" again.
- [ ] **Step 2:** Run it: fails.
- [ ] **Step 3:** Implement; version, log, help (no paragraph over 330 characters), README, pins; `bash tools/release3.sh`.
- [ ] **Step 4:** autotab, pages, help, bundle, main, updatelog pass; `bash tools/check_release3.sh` -> "OK (wow = wow1 = TASpectrum 3.24)"; `python3 tools/check_readme3.py` OK; full gate in the background `timeout 3600 bash tools/test_all3.sh > ../gate324.log 2>&1` (only the known bench "idle" lines may be slower; traces SAME).
- [ ] **Step 5: Commit** `git commit -m "TASpectrum 3.24: Start / Stop, version, update log, help, README, release build"`.

### Task 6: Live check (only when dzr says the Real MCP is connected)

Not a code task; its findings become fixes with their own failing tests.

- Back up TASpectrum/Settings3.json; leave the FPS cap as found.
- Keys need the Roblox window focused: focus it from PowerShell (AppActivate on the Roblox pid), remember the window that had focus and give it back afterwards; never inject keys while `isrbxactive()` is false. Keep rounds short (Roblox idle-kicks after 20 minutes; a kick freezes physics until a rejoin).
- In the EToH kit test place, temporary courses at y 300 (deleted afterwards): an easy jump, a tight jump, a headhitter, a simple wrap, a truss climb, a three-move course. Start from Idle; check it arrives, easy jumps aren't paused for, the TAS plays back in Test to the same spot, the camera turns smoothly, W / Space are released at the end, Stop and a pressed key stop it, the speed hack stays 1x while driving.
- Measure: frame cost of following (us / frame), landings vs the sim (studs).
- Clean up: settings restored, test parts / files deleted one by one, TASpectrum unloaded, no key held.
