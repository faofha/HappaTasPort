# Auto Complete Step 3: Following the Route Implementation Plan

> **Draft, to be revised before step 3 starts** (dzr's changes, 2026-12-14): the follower plays each move's recipe
> script (from step 2: docs/superpowers/plans/2026-12-14-auto-complete-step2-planner.md) instead of its own run-up /
> align / go phases, and stops to line up only before moves marked tight. Version 3.24, not 3.23.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Start plays the planned route in Create mode with real W / Space key presses and a smoothly turned camera at normal pace, recorded as a normal TAS, and plans again from where the character is when it drifts, misses a landing or gets stuck.

**Architecture:** A pure decision module (`world/auto/drive`) turns the route's steps plus the character's state each frame into "hold W? press Space? look where?" and events (arrived / replan). An I/O module (`world/auto/pilot`) sends those keys through the executor's `keypress` / `keyrelease`, turns the camera towards the wanted direction at most 360 degrees a second, and watches for anything that must hand control back (window focus, a key the user pressed, a pause). `world/autocomplete` ties them together: Start enters Create, plans while paused, unpauses and follows; a replan pauses, plans from the current frame and unpauses.

**Tech Stack:** Luau (TASpectrum 3, src2/), headless mock tests (tests3/, `luau`), release build tools/release3.sh.

**Spec:** docs/superpowers/specs/2026-12-14-auto-complete-design.md (section "3. Following the route (normal pace)", "Using it", "Speed hack (my call)", build order step 2)

## Global Constraints

- Conservative Luau (no `+=`, `//`, backtick strings, `continue`, if-expressions); 200 locals per function.
- No network code. Executor functions only from docs.projectreal.gg, docs.potassium.pro, sunc.su (`keypress`, `keyrelease`, `isrbxactive` are used already by world/inputs).
- Planning and following never freeze the game: planning keeps the 3 ms slice from step 1; following does O(1) work per frame.
- "Keys are real key presses" (W, Space); "the camera is set directly"; "the recorded mouse stays still"; "never snapped": turn speed up to about 360 degrees a second, a short settle (about 0.2 - 0.3 s) before a jump, full walk speed otherwise.
- "Auto Complete always runs at 1x: while it runs, Speed Hack / Frame Step are off in Create even when the settings have them on."
- "Stop, the Pause key, or any key dzr presses that TASpectrum didn't send hands control back: the run pauses on that frame like a normal Create pause."
- "The Roblox window must be focused while it runs; when focus is lost it pauses and waits, and says so in the status line."
- The recorded TAS is a normal TAS: Test plays it, it saves / loads.
- Auto Complete not started = TASpectrum behaves exactly as now (traces SAME).
- Never mention or credit an outside script anywhere.
- Out of scope (later steps): danger testing, rewinding to undo a failed move, techniques (shift lock, A / D strafing), waiting for timed parts, buttons. A failure in step 2 replans from where the character is; after MAX_REPLANS in a row it stops with "Stuck".

## Review Focus

1. A key left held down (W stuck) after Stop, Unload, an error in the frame handler, a lost window or a replan: every exit path must release every key the pilot pressed.
2. The user presses W themselves while following (the pilot holds W too): the user's press can't be told apart; any other key (A, S, D, Space while we don't hold it, a TASpectrum control) must stop it.
3. The character dies or respawns mid-run: following stops ("Character changed"), keys released.
4. The route's first step starts somewhere other than where the character stands after Create puts it on the TAS's last frame (Start from Idle with an existing TAS): planning must happen after Create mode is entered, from the character's real position.
5. A very short frame (240 FPS) or a long frame (30 FPS): the Space tap must last long enough for Roblox to see it (held TAP seconds, not one frame) and the camera turn must scale with dt.

Each of these has a test in the task that owns the code (Task 2: 1, 2, 5; Task 3: 3, 4).

---

### Task 1: Drive, the pure follower

**Files:**
- Create: `src2/world/auto/drive.lua`
- Modify: `src2/modules.txt` (add `world/auto/drive` after `world/auto/route`; CRLF file)
- Test: `tests3/test_autodrive.lua`

**Interfaces:**
- Consumes: route steps from step 1 (`search.result.steps`: each `{ kind = "walk" | "jump" | "fall", from, to (floors), at, p, q, land, time, points? }`, the last one a walk to the spot); `Floors.inside(f, pos, margin)`, `Floors.heightAt(f, x, z)`.
- Produces:
  - `Drive.new(steps, body) -> drive` (body = the trajectory start state: `ground`, `walkSpeed`).
  - `drive:update(s) -> cmd` where `s = { pos = Vector3 (root), onFloor = bool, look = Vector3 (camera look, flat or not), dt = number }` and `cmd = { w = bool, space = bool, look = Vector3 (flat unit, the direction wanted), event = nil | "arrived" | "replan", reason = string? }`.
  - `drive.index` (current step), `drive.phase` (`"walk" | "runup" | "align" | "go" | "air"`) for tests and the status line.
  - Constants on `Drive`: `RUNUP = 2`, `ARRIVE = 0.6`, `WALK_TURN = math.rad(45)`, `ALIGN = math.rad(8)`, `SETTLE = 0.25`, `TAP = 0.1`, `DRIFT = 3`, `STUCK_TIME = 2`, `STUCK_GAIN = 0.2`, `LAND_Y = 1`.

Behaviour (the decisions the tests pin):
- Every step starts by walking from where the character is to its takeoff: walk steps to `q` (from `p`), jump / fall steps to the run-up point `r = p - dir * RUNUP` (dir = flat(q - p).Unit), clamped onto `step.from` with `Floors.nearest(step.from, r, 0.5)`.
- Walking: `look` = flat direction to the point, `w` = angle between flat(s.look) and that direction < WALK_TURN; reached when the flat distance < ARRIVE.
- Jump / fall after the run-up: `align` (look = dir, w = false) until the camera is within ALIGN; jumps then wait SETTLE seconds still (falls don't); `go`: w = true, look = dir; a jump sets `space = true` from the frame the root passes the takeoff (`(pos - p):Dot(dir) >= 0`) for TAP seconds; once `onFloor` is false the phase is `air` (w = true, look = dir).
- Landing (first `onFloor` after `air`): on `step.to` when `Floors.inside(step.to, pos, 0)` and `|pos.Y - (heightAt + ground)| <= LAND_Y` -> next step; otherwise `event = "replan", reason = "missed the landing"`.
- Drift: in a walking phase, the root farther than DRIFT from the segment it is walking (from where that phase started to its point) -> replan "drifted off the route". Not on the floor for more than 0.5 s in a walking phase -> replan "fell" on the frame it lands.
- Stuck: the flat distance to the current point hasn't dropped by STUCK_GAIN for STUCK_TIME seconds (in walking / go phases) -> replan "stuck".
- The last step (the walk to the spot) reached -> `event = "arrived"`, w = false. After an event, update keeps returning it with w = false, space = false.

- [ ] **Step 1: Write the failing test** `tests3/test_autodrive.lua` (boot like test_automoves; floors from parts at Y = 200; steps built by `Route.new(...):run()` on small courses). Sections and assertions:

```lua
section("walk to the spot")
-- one 20x1x20 floor, route from (-5, top, 0) to (5, top, 3); feed s each 1/60 s moving the root by look * 16 * dt when cmd.w
eq(first.w, true, "facing the spot: W held")
eq(final.event, "arrived", "arrives")
check(frames < 60, "in under a second at 16 studs/s")
eq(final.w, false, "W let go on arrival")

section("turning before walking")
-- camera looking away (look = -dir)
eq(cmd.w, false, "more than 45 degrees off: no W, just the turn")
near(cmd.look:Dot(dir), 1, 1e-6, "asks to look at the point")

section("a jump: run-up, align, settle, go, tap, air, landing")
-- S 6x1x6 at x 0, G 6x1x6 at x 10 (a 4-stud gap): steps jump, walk
eq(phases, "walk|runup|align|go|air|walk", "the phases in order")  -- (walk = the final walk)
check(settled >= Drive.SETTLE - 1e-6, "stood still SETTLE before going")
eq(spaceFrom, firstFramePastTakeoff, "Space from the frame it passes the takeoff")
near(spaceFor, Drive.TAP, 1 / 60 + 1e-6, "held TAP seconds")
eq(d.index, 2, "on G: the next step")

section("missed landing")
-- land the fed root on the floor beside G
eq(cmd.event, "replan", "replan"); eq(cmd.reason, "missed the landing", "reason")

section("drift and stuck")
-- push the root 4 studs sideways mid-walk -> replan "drifted off the route"
-- keep the root still with W held for 2.1 s -> replan "stuck"

section("long and short frames")
-- the same jump fed at dt 1/30 and 1/240: Space still held >= TAP - dt, landing still the next step
```

- [ ] **Step 2: Run it to verify it fails**

Run: `bash tools/build_test3.sh autodrive >/dev/null 2>&1; cd tests3; timeout 600 luau run_autodrive.lua | grep -a 'FAIL\|RESULT'`
Expected: an error loading `world/auto/drive` (module missing).

- [ ] **Step 3: Implement `Drive.new(steps, body)` / `drive:update(s)` in `src2/world/auto/drive.lua`**, registered in modules.txt. Pure: no instances, no engine, no `os.clock` (time comes from `s.dt`).

- [ ] **Step 4: Run it to verify it passes**

Same command. Expected: `RESULT N passed, 0 failed`. Then mutation checks (SEDX): no settle; Space on the frame before the takeoff; no landing check; drift off. Each must fail a check.

- [ ] **Step 5: Commit**

```bash
git add src2/world/auto/drive.lua src2/modules.txt tests3/test_autodrive.lua
git commit -m "Auto Complete: the follower's decisions (walk, run-up, jump, landing, drift, stuck)"
```

### Task 2: Pilot, keys and camera

**Files:**
- Create: `src2/world/auto/pilot.lua`
- Modify: `src2/modules.txt` (add `world/auto/pilot` after `world/auto/drive`)
- Test: `tests3/test_autopilot.lua`

**Interfaces:**
- Consumes: `Env.keypress`, `Env.keyrelease` (Windows virtual-key codes: W = 0x57, Space = 0x20), `E.inputs:windowActive()`, `E.typing` / the platform's typing check (`Typing.Active()` as world/inputs uses it), `UserInputService.InputBegan`.
- Produces:
  - `Pilot.new(E) -> pilot`; `pilot:apply(cmd, dt)`: presses / releases W and Space to match `cmd.w` / `cmd.space` (only on change), turns the camera towards `cmd.look`.
  - `pilot:releaseAll()`: keyrelease for every key it holds (idempotent).
  - `pilot:turn(look, dt)`: rotates `workspace.CurrentCamera.CFrame` about the world Y axis through the camera's focus point (the head: root + (0, 1.5, 0) + Humanoid.CameraOffset) by at most `Pilot.TURN_RATE * dt` towards `look`'s yaw; pitch, distance and roll kept.
  - `pilot:watch(onUserKey)`: connects InputBegan; a keyboard key that the pilot isn't holding, while not typing, calls `onUserKey(keyCode)`; returns a disconnect function.
  - `pilot.held` = `{ [vk] = true }`.
  - `Pilot.TURN_RATE = math.rad(360)`.

- [ ] **Step 1: Write the failing test** `tests3/test_autopilot.lua`:

```lua
section("keys")
pilot:apply({ w = true, space = false, look = fwd }, 1 / 60)
eq(lastInput(), { "keypress", 0x57 }, "W pressed through keypress")
pilot:apply({ w = true, space = false, look = fwd }, 1 / 60)
eq(#M.inputLog, n, "held: not pressed again")
pilot:apply({ w = false, space = true, look = fwd }, 1 / 60)
-- keyrelease 0x57 and keypress 0x20 logged
pilot:releaseAll(); pilot:releaseAll()
eq(countReleases(0x20), 1, "Space released once")

section("camera turn")
-- camera looking +X at the character, want -X: after one 1/60 s apply the yaw moved by 6 degrees (360 / 60), pitch and distance unchanged
near(math.deg(angle(before, after)), 6, 0.01, "6 degrees at 60 FPS")
near((after.Position - focus).Magnitude, dist0, 1e-4, "same distance")
near(after.LookVector.Y, before.LookVector.Y, 1e-6, "same pitch")
-- at dt 1/240: 1.5 degrees; a target 3 degrees away at 1/60: lands on it (no overshoot)

section("the user's keys")
-- pilot holds W; InputBegan(W) is ours -> no call; InputBegan(A) -> onUserKey(A); while typing (a focused TextBox) -> no call

section("window")
-- M.windowActive = false: pilot:apply sends nothing (the caller pauses; the test checks no keypress while inactive)
```

- [ ] **Step 2: Run it to verify it fails** (`autopilot`, same command form). Expected: module missing.

- [ ] **Step 3: Implement `src2/world/auto/pilot.lua`.** Keys go straight to `Env.keypress` / `keyrelease` in a pcall (not through Inputs:press: those follow the Replay Keyboard setting and the replay state). Nothing is sent while `E.inputs:windowActive()` is false.

- [ ] **Step 4: Run it to verify it passes**, plus mutations (turn without the rate limit; releaseAll forgetting Space; watch reporting our own W). Expected: each mutation fails a check.

- [ ] **Step 5: Commit**

```bash
git add src2/world/auto/pilot.lua src2/modules.txt tests3/test_autopilot.lua
git commit -m "Auto Complete: the pilot (real W / Space presses, smooth camera turns, the user's keys)"
```

### Task 3: Following in Create mode

**Files:**
- Modify: `src2/world/autocomplete.lua` (Start / Stop, follow loop, replan, statuses)
- Modify: `src2/world/time/control.lua` (`SH.Wanted()` returns 1 while `engine.autoDriving` is true)
- Modify: `tests3/test_autocomplete.lua` (Start now enters Create: sections that only planned keep working through the planning phase; adjust as needed)
- Test: `tests3/test_autofollow.lua`

**Interfaces:**
- Consumes: Task 1's `Drive`, Task 2's `Pilot`; `E.modes:request("create" | "unpause" | "pause")`, `E.mode` (1 Idle, 2 Create, 3 Test), `E.paused`, `E.char.model / hrp / hum`, step 1's planning coroutine.
- Produces:
  - `AutoComplete:start()`: needs a target; enters Create if in Idle (`request("create")`), stays paused, plans from the character's position (step 1's planner), draws the route, then `request("unpause")` and follows. Refused in Test ("Leave Test first").
  - `AutoComplete:stopRun(status)`: releases keys, pauses Create if it is running, ends following; status as given.
  - `AutoComplete.following` (bool), `AutoComplete.replans` (count in a row), `AutoComplete.MAX_REPLANS = 5`.
  - `E.autoDriving` = true from the unpause to the stop (read by SH.Wanted).
  - Status lines: "Planning...", "Following route (move i / n)", "Replanning: <reason>", "Arrived", "Stopped", "Stopped: you pressed a key", "Waiting for the Roblox window", "Stuck: <reason>", "Character changed".
- Each frame while following (PreRender, the pipe entry step 1 added): if `E.mode ~= 2` or `E.paused` (someone paused) -> stopRun("Stopped"); window inactive -> releaseAll, `request("pause")`, status "Waiting for the Roblox window", and `request("unpause")` again on the first frame it is active; character model changed -> stopRun("Character changed"); otherwise `cmd = drive:update(state)`, `pilot:apply(cmd, dt)`; "arrived" -> stopRun("Arrived"); "replan" -> releaseAll, pause, plan from here (replans + 1; over MAX_REPLANS -> stopRun("Stuck: " .. reason)), unpause, follow the new route. A step finished resets replans to 0, and the blue line is drawn again from the current step on (spec: "the blue line shows the rest of the planned route").

- [ ] **Step 1: Write the failing test** `tests3/test_autofollow.lua`. The mock has no ControlModule: the test adds one (a function run each frame before M.step: W held in `pilot.held` -> `hum:Move(flat camera look)`, else `hum:Move(Vector3.zero)`; Space newly held -> `M.jumpNow = true`), with `M.humanoidPhysics = true`, a 200x1x200 floor whose top is at `M.floorY = 0`.

```lua
section("Start from Idle")
E.auto.target = Vector3.new(30, 0, 10); E.auto:start()
eq(E.mode, 2, "Create mode"); -- planning while paused
-- step until following
eq(E.paused, false, "unpaused to follow"); eq(E.autoDriving, true, "driving")
eq(E.time:wanted(), 1, "speed hack off while driving (settings have it on at 0.5)")
-- step until status "Arrived" (at most 5 s of frames)
eq(E.auto.status, "Arrived", "arrived")
check(flat(hrp.Position - target).Magnitude < 1, "at the spot")
eq(E.paused, true, "paused on the last frame"); eq(E.autoDriving, false, "not driving")
check(E.tl:count() > 60, "the walk is recorded (" .. E.tl:count() .. " frames)")
eq(heldCount(), 0, "no key left held")
check(maxTurnPerFrame <= 6 + 1e-3, "the camera never turned more than 360 degrees a second")

section("Start from Idle with a TAS: plans from where Create puts the character")
-- record a short TAS that ends 20 studs away, go to Idle, Start: the route's first step starts at that end

section("the line shows the rest of the route")
-- after the first step is done, the drawn walk line starts at that step's landing, not at the start

section("drift -> replan")
-- while following, move the root 5 studs sideways: status shows "Replanning", still ends "Arrived"

section("Stop and the Pause key")
-- E.auto:stopRun via the Stop button and E.modes:request("pause") from outside: following ends, keys released, status "Stopped"

section("a key the user pressed")
-- InputBegan(A) while following -> "Stopped: you pressed a key", paused, keys released

section("window lost and back")
-- M.windowActive = false -> paused, "Waiting for the Roblox window", keys released; true again -> unpaused, ends "Arrived"

section("respawn")
-- a new character model while following -> "Character changed", keys released

section("Unload")
-- Unload while W is held -> keyrelease 0x57 logged
```

- [ ] **Step 2: Run it to verify it fails** (`autofollow`). Expected: Start doesn't enter Create / no following.

- [ ] **Step 3: Implement** in `src2/world/autocomplete.lua` and `src2/world/time/control.lua` (one line in `SH.Wanted`: `if engine.autoDriving then return 1 end`). Unload (`E.life:own`) calls stopRun without pausing (the engine is going away) and always releases keys.

- [ ] **Step 4: Run it and the step 1 suites** (autofollow, autocomplete, autoroute, automoves, autofloors, speedhack, timecontrol): all `0 failed`; mutations: SH.Wanted line removed; releaseAll skipped on stop; replan without pausing. Each fails a check.

- [ ] **Step 5: Commit**

```bash
git add src2/world/autocomplete.lua src2/world/time/control.lua tests3/test_autofollow.lua tests3/test_autocomplete.lua
git commit -m "Auto Complete: follow the route in Create mode, replan on drift"
```

### Task 4: Start / Stop in both interfaces, 3.23

**Files:**
- Modify: `src2/ui/compact/auto.lua`, `src2/ui/classic/classic.lua` (the Start button reads "Stop" while planning or following and stops then; driven by the bus event the status already uses, plus a new `"autoRunning"` bus event `(bool)`)
- Modify: `src2/config.lua` (VERSION "3.23", LABEL "V3.23"), `src2/ui/updatelog.lua` (first entry `{ heading = "V3.23", bullets = { "Auto Complete: follows the route (real keys, smooth camera)" } }`), `src2/ui/win/helptext.lua` (the "auto" topic: Start now plays the route in Create mode; the Roblox window must stay active; any key you press stops it), `README.md` (latest version, the Auto Complete bullet, update log line, history bullet)
- Modify: version pins in tests3/test_bundle, test_help, test_main, test_updatelog (as in 3.22)
- Modify: `wow`, `wow1` (bash tools/release3.sh)
- Test: `tests3/test_autotab.lua` (new section)

- [ ] **Step 1: Write the failing test** in test_autotab: after `E.auto:start()` the Tasability and Classic Start buttons read "Stop"; clicking it calls stopRun ("Stopped"), and they read "Start" again.
- [ ] **Step 2: Run it to verify it fails.**
- [ ] **Step 3: Implement** the label switch, version, update log, help, README, pins; release build.
- [ ] **Step 4: Verify**: autotab, pages, help, bundle, main, updatelog suites; `bash tools/check_release3.sh` -> "OK (wow = wow1 = TASpectrum 3.23)"; `python3 tools/check_readme3.py` OK; then the full gate in the background: `timeout 3600 bash tools/test_all3.sh > ../gate323.log 2>&1` (expected: only the known bench "idle" lines).
- [ ] **Step 5: Commit**

```bash
git add src2/ui/compact/auto.lua src2/ui/classic/classic.lua src2/config.lua src2/ui/updatelog.lua src2/ui/win/helptext.lua README.md tests3/test_autotab.lua tests3/test_bundle.lua tests3/test_help.lua tests3/test_main.lua tests3/test_updatelog.lua wow wow1
git commit -m "TASpectrum 3.23: Start / Stop, version, update log, help, README, release build"
```

### Task 5: Live check (only when dzr says the Real MCP is connected)

Not a code task; its findings become fixes with their own failing tests.

- Back up TASpectrum/Settings3.json; note the FPS cap (leave it as found).
- The keys need the Roblox window focused: focus it from PowerShell (WScript.Shell AppActivate on RobloxPlayerBeta's pid), remember the window that had focus and give focus back afterwards; stop injecting keys whenever `isrbxactive()` is false.
- In the EToH kit test place, on a temporary course like step 1's (S, A, B, C, D at y 300, deleted afterwards): Start from Idle; check it arrives, the TAS plays back in Test to the same spot, the camera turns smoothly, W / Space are released at the end, Stop and a pressed key stop it, the speed hack stays 1x while driving.
- Measure: frame cost of following (us / frame), landings matching the sim (studs).
- Clean up: settings restored, test parts / files deleted one by one, TASpectrum unloaded, no key held.
