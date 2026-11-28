# Trajectory accuracy, stuck mouse after playback, mobile support — Part 1 (research and plan)

- **Status:** waiting for dzr's OK. No code changed.
- **Date:** 2026-11-28 (replaces the 2026-11-24 version of this file).
- **Code read:** branch `feature/trajectory-truss-wip` (PR #63, the newest trajectory code).
- **Measured live** (Real MCP, 240 FPS cap, R6, WalkSpeed 16, JumpPower 50, Gravity 196.2):
  - EToH kit test place (72164126024589): jumps, falls, the sink, flicker, wedge, the mouse, the speedhack.
  - Truss practice game (3889763149, confirmed by dzr): the truss and the game's readouts.
- **Labels:** every claim below is marked **measured** or **read** (from the code only).

---

## 1. How the trajectory works now (read)

| File | Job |
|---|---|
| `src2/world/trajectory.lua` (522 lines) | The plugin: start state, moving parts, runs the sim, draws |
| `src2/world/trajectory/sim.lua` (343 lines) | The predictor, stepped at 1/240 s |
| `src2/world/trajectory/draw.lua` (74 lines) | One `LineHandleAdornment` per segment, 6 px, pooled |

### When it runs
- **Live (Idle, Create recording):**
  - It re-runs every frame (EVERY = 1).
  - It skips the work when the cache key is unchanged. The key is position and velocity (3 decimals), MoveDirection,
    jump held, `Humanoid.FloorMaterial` and Trajectory Time.
  - Moving parts nearby force a re-run every frame.
- **Paused:** once per change. The key is frame, timeline version, count, MoveDirection, jump and time.
- **Budget:** 3 ms in total. Green gets a deadline at 60 % of it, red the rest. The sim checks every 24 steps and stops
  the line there (`info.cut`).

### The start state (`Trajectory:start`)
- **Live:**
  - Position and velocity come from the HumanoidRootPart.
  - **`onFloor = FloorMaterial ~= Air`.**
  - `offTime` = the plugin's own air timer, in game time (× the speedhack's rate).
  - `airJumped` = Jumping state, or Freefall rising above 1.
  - `jumping` is always false.
- **Paused:** the frame's recorded CFrame and velocity. `onFloor` = no coyote data, |vy| ≤ 0.001 and not
  Jumping/Freefall.
- **Climbing:**
  - The state is Climbing (live) or recorded as Climbing (paused).
  - `trussAhead` casts a 3-stud ray along the flat look direction, at the root, −1.5 and −2.9.
  - The part it finds gives the face normal and the top.
- **Body sizes:**
  - `ground` = 2 + hrp.Size.Y/2 = 3 for R6, or HipHeight + hrp.Size.Y/2 for R15. It's **computed**. The measured
    resting height is 2.99994, so it's right for R6 here.
  - Box and head room come from the Torso and Head parts.
- **Settings:** WalkSpeed, jump speed, MaxSlopeAngle and Gravity are the live values.
- **Input:**
  - Green: MoveDirection plus jump held (Space unless typing, or `Humanoid.Jump`).
  - Red: one jump at the start, only if `Sim.canJump`.

### The movement model (`Sim.run`, per 1/240 s step)
1. **Climbing:**
   - Jump: 45° out and up at JUMP_SCALE × JumpPower, plus half the current vy moved from out to up. Nothing happens if
     the head is already against a block.
   - Otherwise: up for any move (down if it points more than 0.2 away), 0.7 × WalkSpeed, or hang.
   - Ceiling check; lets go at the floor; steps over at top + 2.4.
2. **Kit launcher:** a box query per 0.25 studs moved, a 0.05 s delay, then 60 up for 0.125 s.
3. **Jump start:** on the floor, or in coyote time (0.13 s) and not jumped yet.
4. **Walking:** 62.5 % of the speed gap per step, capped at 741.6 stud/s² on the floor and 143 in the air.
   - Target = **MoveDirection unit** × WalkSpeed.
   - On a slope: along the surface, **horizontal part only**.
5. **Vertical:**
   - A launch forces it.
   - A jump pushes it to the jump speed at each step's start.
   - **On the floor vy = 0.**
   - Otherwise gravity (Gravity, clamped at 1000, as Roblox does).
6. **Walls:**
   - One Blockcast of the torso box (2 × 2 × 1, 0.15 smaller across), starting 0.05 behind the body, 1 stud ahead.
   - Hits with normal.Y ≥ cos(MaxSlopeAngle) are ignored.
   - It slides once.
   - A "clear" cache skips checks for the next stud.
7. **Climb start:** a wall hit on a truss (or a truss under a block) with the move pointing into it. **vy and the
   horizontal speed are set to 0 at the grab.**
8. **Ceiling:** a ray from the root, else the footprint box from just below the head. Bounce pads bounce; other
   ceilings: the head bounces (average elasticity) and loses sideways speed (friction).
9. **Floor (vy ≤ 0):**
   - A ray from root + 1 down; a 0.5 reach after the floor, 0.05 in the air.
   - Else the footprint box, within 0.5 of the feet.
   - Walkable: **snap to the resting height, vy = 0.**
   - Steep: slide.
   - Bounce pads and conveyors apply.
10. **No sink or settle is modelled.**
11. **Points:** every max(1/30 s, Time/60), plus the start. **No point at the landing, none at the end.**

### Moving parts and drawing
- Moving parts: the motion of each nearby mover is guessed. Queries are mapped into its pose at time t.
- Drawing: one adornment per segment, at most 60 per line.

### Hand-tuned constants
| Constant | Value | Origin | Changes with the speedhack? |
|---|---|---|---|
| JUMP_SCALE | 1.0757 | Fitted to a measured 7.485-stud jump top | No (game time) |
| COYOTE | 0.13 s | Roblox's grace (EO `_States` / V2.38.17), measured | No (game time) |
| GAIN / CAP_FLOOR / CAP_AIR | 0.625 / 741.6 / 143 | Measured in V2.38.17, match EO's controllers | No |
| CLIMB_K / CLIMB_OVER / CLIMB_AWAY / CLIMB_DELAY | 0.7 / 2.4 / 0.2 / 0 | Measured | No |
| Truss jump | 45° + ½ vy | Measured on a lone truss (within 0.03) | No |
| LAUNCH_TIME / LAUNCH_DELAY | 0.125 / 0.05 s | The kit script / measured | The delay is per frame, so possibly yes (to check) |
| WALL_SHRINK / FOOT | 0.15 / 0.1 | Measured wall gap and ledge edge | No |
| EDGE_STEP / BACK / SKIN | 0.5 / 0.05 / 0.01 | My choices | No |
| HEAD_FRICTION | 0.73 | Fitted to 2 materials | No |
| Gravity cap | 1000 | Roblox's own clamp | No |
| Plugin BUDGET / point spacing / MAX_SEGMENTS | 3 ms / 1/30 s / 60 | Choices | — |

### Every ray and cast, and where it starts
| Query | Starts at | Can it start inside a part? |
|---|---|---|
| Wall Blockcast (moveFlat) | Torso box, 0.05 behind the body | **Yes**: after sliding into a corner, a turn, or a box overlapping a wall. The 0.05 back-off only covers hair-deep overlaps |
| Floor ray (center) | root + 1 | Yes, if the root is less than 1 stud under a ceiling or inside a thin part |
| Foot Blockcast (footprint) | root + 1 | Yes, the same |
| Ceiling ray | root | Yes, if the root is inside a part |
| Ceiling footprint cast | head − 0.1 | Yes, if the head is in a part by more than 0.1 |
| Climb floor ray (climbing down) | root + 1 | Yes |
| Truss probe rays (under a block) | root and root − 1.5 | Yes |
| `trussAhead` (start state) | root, −1.5, −2.9 | **Yes: a root inside the truss misses it** |
| Launcher box (`GetPartBoundsInBox`) | — | No (overlap query) |
| Moving-part casts | mapped into the part's pose | Yes, as above |

### The speedhack today (read)
- **What it is:** "Frame Step", 0.1x to 1x only (`speedHackSpeed` min 0.1, max 1; fast motion was removed in PR #34).
- **How it works:** Roblox's own physics runs on some frames and everything is held on the others (the humanoid
  frozen with `EvaluateStateMachine` off). Nothing is scaled.
- **Consequence:** the real path in game time is the 1x path. Measured earlier: identical to 3 decimals.
- **What the trajectory does with it:**
  - It reads the rate for the air timer.
  - Its line is in game time, because the sim steps 1/240 s of game time.
  - It prepends the speedhack's "picture" position (Smooth Slow Motion).
  - WalkSpeed, JumpPower and Gravity are never scaled now, so the live values are the real ones.

---

## 2. Measurements (live)

### Run-to-run variation (measured)
- **Drops and jumps:** 6 runs each; the real landing varies by under 0.005 studs.
- **Wedge:** under 0.3 studs.
- **Truss hops:** very large (6–10 hops in 2 s for the same start).

### Jump and fall: the landing sink (measured, every physics step)
| Case | Speed at contact | Sink depth (6 runs) | Lowest point after | Settled (within 0.01) after | Predicted sink |
|---|---|---|---|---|---|
| Drop 5 | 39–40 | 0.209–0.213 | 0.03–0.04 s | 0.12–0.13 s | **0** |
| Standing / running jump | 50–51 | 0.262–0.267 | 0.024–0.033 s | 0.12–0.14 s | **0** |
| Drop 20 | 86 | 0.371–0.373 | 0.018–0.025 s | 0.13–0.14 s | **0** |
| Drop 50 | 136 | 0.598 | 0.031–0.037 s | 0.155–0.16 s | **0** |

- **Shape:** the depth ≈ one physics step of fall (speed ÷ 240) + 0.03 to 0.05. Then the vertical speed swings to +4
  to +12 and decays like a damped spring.
- **One trace (20-stud drop):** −0.049 (−88) → −0.340 (−22.5) → −0.373 (−7.9) → −0.351 (+4.8) → −0.322 (+7.0) →
  −0.257 (+7.9) → … → 0.
- **States:** Landed lasts about 0.05 s, then Running.

### Flicker (measured, the plugin's own line read every frame)
Counted 10 runs each. A "switch" is the predicted landing point moving more than 0.2 studs between frames.

| Case | Switches | Size |
|---|---|---|
| Standing jump | **0** | — |
| Running jump | 197 | 0.47 every frame (sampling); **5.40** right after takeoff; **1.13** at landing |
| Walking off an 8-stud ledge | 387 | 0.40–0.47 every frame (sampling); 1.13 at landing |
| Same at speedhack 0.25x and 0.5x | 46–108 (4 runs) | Same pattern; the held frames add nothing new |

**Causes (measured):**
1. **No landing or end point:** the drawn end hops by one point spacing (0.47 studs at 16 stud/s).
2. **`FloorMaterial` still says floor for about 2 frames after takeoff** (Plastic while vy = +49). The start state
   says "on the floor", vy is forced to 0, and the line jumps 5.4 studs.
3. The same happens at landing (1.13).

The budget cut didn't happen in these runs (about 1.1 ms for both lines).

### Wedge (measured, 5 runs each)
| Slope | Real velocity leaving the top (out / up) | Predicted fall starts with | Worst error |
|---|---|---|---|
| 15° | 15.45 / 4.42 | 0 up (start state: on the floor, vy +11.15 → 0) | 5.5 at 0.58 s |
| 30° | 13.86 / 7.9 | 0 up | 9.7 at 0.70 s |
| 45° | 11.31 / 10.2 | 0 up | 15.5 at 0.82 s |

Walking up is right; the error starts at the top edge.

### Truss (measured, practice game, the long truss at x 415, z 463.5, y 6–26, 5 runs per mode)
- **Hold jump and forward (the main case):**
  - **Real:**
    - It re-grabs while still rising and jumps again, so each jump is steeper. For example: up 48.3, out 27.0 →
      away 3.5 → re-grab 0.40 s later, 3.8 studs higher.
    - The speeds fit my jump rule only if the vy fed into it is the real rising speed at the grab (about +22).
    - Later hops flatten, drift up to 6.1 away and can miss; the run-to-run spread is large.
  - **Predicted:**
    - vy is **set to 0 at every grab**, so every re-jump is 38 / 38. It drifts 5.6 away and comes back below where it
      left.
    - It re-grabs only falling (0.53 s, at y 6.5, against the real 0.36 s rising at y 15.8), then misses and lands.
    - "Bounces off and goes down" confirmed.
    - Mean error 7–9 studs, max 15–21.
- **Hold jump, no direction:**
  - Real: it drifts out 3.05 after jumping off.
  - Predicted: 4.43. With no move input the real air braking is stronger than 143 stud/s², or the jump-off out speed
    is lower (to measure step by step).
  - Mean error about 3 studs.
- **Hold forward, no jump:** a plain climb; mean 0.7, max 1.0 (good).

### The stuck mouse after playback (measured, not reproduced yet)
A 480-frame run with right click pressed on frame 30 (held to the end, or released on frame 90). It was played to its
natural end, then played again and cancelled with Idle, with dzr's saved settings and the window focused.

| Camera | Natural end | Cancel |
|---|---|---|
| Third person | M2 not pressed, MouseBehavior Default, nothing injected | Same |
| Shift lock | LockCenter (right), M2 not pressed | Same |
| First person | LockCenter, M2 not pressed | Same |

Code differences between `finishTest` and `idle` (read): `finishTest` doesn't call `coyoteReset`, `cancelDeferred`
or reset `pausedCamCF`, and it uses `restoreAfterTest` (which runs `refreshMouse` again on a defer and 0.05 s later)
instead of a direct `refreshMouse`. None of these held a button in the tests. **Needs dzr's repro** (see questions).

### The game's readouts (measured, read from the game's scripts)
- **Big X / Y / Z (`coords.display`):** the root position.
- **Top line (`coords.speed`):** the root velocity in studs/s. "0, −4.950, 0" was a downward speed of 4.95 when the
  screenshot was taken.
- **Bottom line (`hrpoffset`):** the character's centre of mass relative to the root, in the root's own axes. −0.2778 =
  the centre of mass is 0.28 below the root (normal for R6). The same script shows "Head collision is off" if the
  Head can't collide.

### Not measured yet
- **Mobile:** no phone here; a logger is planned in section 5.
- **Walls:** only to check the fix (the cause is given).
- **Speedhack:** the full sweep across speeds is for PR 5. Its design makes game time exact; measured earlier.

---

## 3. Causes
- **Jump, fall and flicker (measured):**
  - (a) No sink or settle: the line snaps to rest.
  - (b) No point at the landing or the end: the end hops by one point spacing every frame.
  - (c) The start state follows `FloorMaterial`, which lags about 2 frames at takeoff and landing: a 5.4-stud flip.
  - (d) The budget cut wasn't seen in normal use. It stays a risk on slow devices.
- **Walls (given, confirmed in the code):** casts ignore a part they start inside. The wall cast's 0.05 back-off only
  covers hair-deep overlaps. Every query in the table above can start inside a part.
- **Wedge (measured):** vy = 0 while on the floor, so the top edge starts a fall with no upward speed. The live start
  state on a slope also zeroes vy.
- **Truss (measured):**
  - (a) The grab sets vy (and horizontal speed) to 0, while the real character keeps rising.
  - (b) Re-grabbing needs a wall hit with the move into the truss, which comes too late.
  - (c) The jump-off uses the vy at the grab, so a zeroed vy gives flat hops.
  - (d) Air braking with no input is too weak.
  - (e) `trussAhead` misses a root inside the truss.
- **Speedhack (read + earlier measurement):** the physics is real, and the line is in game time, so it's exact by
  design. The risks:
  - the start state on held frames (to check per frame in PR 5);
  - the launcher delay (per frame);
  - the "picture" point prepended at the start.
- **Mobile (read):** the stick's push is ignored (unit vector); the budget is fixed; Trajectory Time is a TextBox.
- **Mouse:** not reproduced. Candidates in section 6.

---

## 4. Method

| Option | Accuracy | Stability | Cost | Effort |
|---|---|---|---|---|
| A. Full engine like EO (~35,000 lines) | Best in theory | Good | High (the whole world converted) | Months |
| B. Fix each cause in the current model | Good where measured | Good | Same | Small |
| **C. B, plus EO's humanoid pieces where they decide: the floor sensor and humanoid floor spring (`_Floor.lua`: `getDesiredAltitude`, probe grid; `_Controllers.lua`), the ladder rules (`_Ladder.lua`: `findLadder`, `climbSpeed`, `jumpDirection`), against Roblox's own Raycast** | Best per effort: the sink, the climb and the floor become Roblox's own rules | One floor rule, not two modes | A few more rays only near the floor or truss | Medium |

**My pick: C.**
- **Sink and settle:** port EO's humanoid floor force (the spring that holds the root at its desired altitude) instead
  of fitting my own curve. The measured traces above check it step by step.
- **Credit:** if I copy, each copied function, file and constant is listed in the PR, and here.
- **Model:** no new prediction model; each PR changes the current one.

### Per-PR plan
1. **PR 1, jump and fall:**
   - A landing model (contact step + EO's floor spring) giving the sink and settle.
   - One floor rule (no 0.5 / 0.05 modes).
   - A point at every step around the landing, plus the final point.
   - The start state from Humanoid state + velocity, not `FloorMaterial` alone (Jumping, or vy > 1, means in the air).
   - The cache key without FloorMaterial.
2. **PR 2, walls:**
   - Before each cast, test the cast's starting box for overlap (`GetPartsInPart` / `GetPartBoundsInBox` with the same
     filter).
   - If it overlaps, push the body out along the smallest axis first (like the real contact), then cast.
   - The same for the floor, ceiling and truss queries.
   - Also respect CanCollide and the character's collision group.
3. **PR 3, wedge:** on the floor, the velocity follows the surface (vy = the slope part of the walk). Leaving the floor
   keeps it. The live start state keeps the real vy on slopes.
4. **PR 4, truss:**
   - The grab keeps the vertical speed (as measured), and the re-grab follows Roblox's ladder rule (EO `findLadder`)
     rather than a wall hit.
   - The jump-off uses the real vy.
   - The no-input air braking is measured and fixed.
   - `trussAhead` also handles a root inside the truss.
5. **PR 5, speedhack:** the full sweep at 0.1, 0.25, 0.5, 0.9 and 1x (the slider's range).
   - Fix whatever differs: the held-frame start state, the launcher delay, the picture point.
   - No per-speed numbers.
6. **PR 6, mouse:** after dzr's repro.
   - The fix makes `finishTest` do exactly what `idle` does (run the same reset).
7. **PR 7, mobile trajectory:**
   - Walk target = MoveDirection × WalkSpeed keeping its length (to check: Roblox walks at WalkSpeed × |MoveDirection|).
   - Jump from `Humanoid.Jump`, checked to follow the touch button.
   - Trajectory Time gets −/+ buttons on touch, and the rows get touch-size targets.
   - A line-style setting (thickness, dashed red) in all three interfaces, as dzr asked.
   - A per-frame budget measured on the phone.
8. **PR 8, classic thumbstick:** the layout is saved in the run and restored on replay (section 7).
   - The update log entries for all eight items (V3.11).

---

## 5. Mobile (trajectory)
- **Input:**
  - The classic stick gives a MoveDirection whose length = (push − 0.05)/0.95 (read from Roblox's `TouchThumbstick`).
    The dynamic stick does the same.
  - The predictor will use that length.
  - Jump: `Humanoid.Jump`, set every frame by the ControlModule while the touch button is held (to verify on a phone).
- **Settings by touch:**
  - Phones always use Classic (`UI.classicOnly`), which shows the trajectory rows.
  - Trajectory Time gets −/+ buttons (0.1 steps).
  - Rows get at least 44 px tall on touch-only devices.
  - Nothing needs hover or right click.
- **Readability:** the new line-style setting (thickness, dashed red).
- **Cost:** a time-based budget per frame. A phone logger saves per frame MoveDirection, its length, Humanoid.Jump,
  the trajectory's cost in ms and the FPS, to `HappaTasPort/TrajectoryLog.txt`. dzr runs a checklist and sends the
  file back.

---

## 6. The stuck mouse after playback
- **Natural end:** `Modes:finishTest` (engine/modes.lua:468), run from `heartbeat` in `engine/frame.lua` when the last
  frame is passed.
- **Cancel:** `Modes:idle` (modes.lua:150), with `Inputs:replayEnd` run by `heartbeat` when the mode isn't 3.
- **Start:** `Modes:test` (modes.lua:200).
- **What cancelling does and the natural end doesn't (read):** `coyoteReset`, `cancelDeferred`, clearing
  `pausedCamCF` / `pausedZoom`, and a direct `cs:refreshMouse(modal)`. The natural end uses `restoreAfterTest`, which
  toggles shift lock if needed and runs `refreshMouse` three times over 0.05 s.
- **Candidates to test with dzr's repro:**
  1. The release of the replayed right button happening while the window isn't active.
     - `Inputs:press` only injects when the window is active, and `sendUp` runs inside `pcall`.
     - A press sent earlier with the window active, and then a natural end with the window inactive, could leave the
       executor's button down.
     - Pressing 3 then 1 sends it again and releases it.
  2. Replay Mouse Movement (the last `moveRealMouse` while the button is down).
  3. `Lock Camera (Test)` (a Scriptable camera during the test).
  4. A real right-drag during the test.
- **The fix:** whatever the repro shows, `finishTest` ends with the same reset as `idle`, and the release is retried
  once the window is active again.

---

## 7. Classic thumbstick (read)
- **Saved today (column "Mobile"):** the jump button pressed state, the classic stick knob offset (`StickImage`
  position), and the dynamic stick's start, end and middle images.
- **Not saved:**
  - the ThumbstickFrame's position and size (`screenPos`, and where it jumps to on each touch: Roblox moves the whole
    frame under the finger);
  - the OuterImage;
  - the JumpButton's position and size;
  - other touch buttons;
  - the screen size, orientation and safe area.
- **Roblox's layout (read from `PlayerModule.ControlModule.TouchThumbstick`):**
  - Size 70 if the shortest screen side is 500 px or less, else 120.
  - Rest position `(size/2 − 10, 1, −size − 20)` small, `(size/2, 1, −size × 1.75)` large.
  - On a touch the frame jumps under the finger.
  - The knob stays within size/2.
  - The jump button is placed by `TouchJump` (to read in PR 8).
- **Plan:**
  - Save a layout record (frame position and size, knob, jump button, the screen size, orientation and the
    TouchControlFrame's absolute size) once at the start, and again only when it changes. For the thumbstick frame,
    that's each time a touch moves it.
  - Positions are stored as screen fractions plus offset, so a different screen size or orientation scales them.
  - Detect the type: `ThumbstickFrame` visible = classic, `DynamicThumbstickFrame` = dynamic.
  - Old files: no layout record = replay exactly as now.
  - The file size will be measured (expected: a few bytes per touch).
  - Phone test steps and a logger in the PR.

---

## 8. Update log
- **Version:** V3.11 (dzr, 2026-11-24).
- **Format:** one heading line with the date and version, then `   -   text` bullets, newest first.
- **The date:** to be given by dzr.

## 9. Questions
See the reply in chat.

---

## PR 1 results (2026-11-28, built and measured)

**Found and fixed:**
- **The landing spring (measured):**
  - Fitted from 28 drops, 1–70 studs, every physics step (data: `data/2026-11-28-landing-drops.json`).
  - A step that starts below the resting height gets accel = 3011 × depth − 110.27 × vy (gravity cancelled); a step
    that starts above it gets none.
  - Checks against the measured frames: 0.53 / −166 → 20051 (measured 20041); 0.652 / +22.4 → −312 (−313).
- **Landed state:** 0.05 s, which no jump starts from (measured 0.049–0.050).
- **Floor jump speed:** 1.06 × JumpPower, not 1.0757. Measured top 7.269 at 240 / 120 FPS and 7.266 at 60 / 30, the
  same at every frame rate. 1.0757 is the truss jump-off, which now has its own `CLIMB_JUMP_SCALE`.
- **Start state:**
  - In the air while Jumping / Freefall or with no floor (not `FloorMaterial` alone).
  - A "floor" start still falling above the floor lands with the sink.
  - Jumping only counts as a jump to come before it has risen (Roblox pushes on the first step only).
  - FloorMaterial is out of the cache key.
- **Points:** every step around a landing, plus the final point.

**Live after the fix** (practice game, 240 FPS):

| Case | Mean error | Max error | Real sink | Predicted sink |
|---|---|---|---|---|
| Drop 5 (6 runs) | 0.000 | 0.012–0.019 | 0.209–0.213 | 0.212 |
| Drop 20 | 0.000 | 0.014–0.021 | 0.373 | 0.371 |
| Drop 50 | 0.000–0.001 | 0.003–0.056 | 0.598–0.601 | 0.599 |
| Drop 100 | 0.000–0.002 | 0.013–0.080 | 0.862–0.869 | 0.867 |
| Standing jump (10) | 0.000 | 0.013–0.021 | 0.255–0.260 | 0.260 |
| Running jump (10) | 0.026–0.027 | 0.067–0.070 (one step of the harness) | 0.255–0.260 | 0.260 |

**Flicker** (the plugin's own line, every frame):

| Case | Before | After |
|---|---|---|
| Standing jumps | 0 | 0 |
| Running jumps | 197 switches (incl. a 5.40-stud jump) | 0 (10 runs, 2520 frames) |
| Ledge walk-offs | 387 switches | 0 (10 runs, 2429 frames) |
