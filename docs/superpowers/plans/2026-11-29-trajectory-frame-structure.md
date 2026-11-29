# Show Trajectory on Roblox's frame structure: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild the trajectory predictor (`src2/world/trajectory/sim.lua`) on Roblox's two clocks: the humanoid
worked out once per rendered frame (sensors, timers, state table, controller targets), forces and motion every 1/240 s.

**Architecture:** Four small pure modules (`states`, `sense`, `control`, `force`) under `src2/world/trajectory/`, driven
by a new frame / step loop in `sim.lua`. `Sim.run(start, input, world, opts)` keeps its signature and result, so
`trajectory.lua` (world queries, start state, budget, drawing) changes only where the start state needs the humanoid's
state, its timer, the ladder countdown and the frame's step count.

**Tech Stack:** Luau (HappaTAS 3 source in `src2/`, bundled by `tools/build3.sh`), headless mock (`tests/mock`), the
`luau` CLI, the Real MCP for live checks in the EToH kit test place.

**Spec:** `docs/superpowers/specs/2026-11-29-trajectory-frame-structure-design.md`

## Global Constraints

- No Eternal Obbying code in HappaTAS: written from the rules and numbers in the spec, nothing pasted, translated line
  by line or shipped from their files (decompiled save of another developer's game; HappaTAS is public).
- `Sim.run(st, input, world, opts) -> points, info` keeps its signature and result shape (points every `opts.every` s,
  the start first, the final point last; `info.jumped`, `info.cut`).
- The world stays Roblox's: walls, floors, ceilings, edges only through `world.ray` / `world.cast` / `world.overlap`
  (moving parts, client objects, every part shape); kit effects through `world.effect` / `world.launcher`.
- Conservative Luau syntax (no `+=`, `//`, backtick strings, `continue`, if-expressions); a function has at most 200
  locals; new modules are added to `src2/modules.txt` before `world/trajectory/sim`.
- The prediction respects `opts.deadline` (os.clock limit; `info.cut = true`), checked at least every 24 steps.
- A live measurement beats the spec's numbers; the code says so in a comment where they differ.
- Numbers from the spec: 1/240 s steps; OFF_FLOOR_GRACE 0.125; JUMP_MAX_TIME_OFF_FLOOR 0.13; Jumping timer 0.5;
  Landed timer 0.05; jump speed JumpPower x 1.06 (truss jump 1.0757 measured live, kept); MOVE_P 150 (62.5 % of the
  speed gap a step); acceleration limit floor friction x mass x gravity (741.6 on Plastic as measured), 143 in the
  air; hip spring HIP_P 3000, HIP_D 110 (live 3011 / 110.27: keep the live values), pushing only up; R6 hip height 3;
  floor probe: half extents = torso size x 0.4, rays start at torso-local y = -0.8 x tilt, round 1 at local z = 0,
  +0.4, -0.4, +0.8, -0.8 (x = 0), round 2 (only if none of the first 3 rays hit) at x = +-0.8, z = +-0.4; ray length
  = |(1 - tilt) x 0.8| + 0.9 + (3.2 with a floor last frame, 2.4 without) + (|vy| / 100 when |vy| > 100); floor point
  and normal = averages of the hits; ladder sensor every frame in Climbing / Freefall, every 2nd frame otherwise.
- Commits: `git -c user.name=Claude -c user.email=noreply@anthropic.com commit`, messages end with
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; no Claude session links or quotes of dzr's prompts on GitHub.

## Review Focus

- Uneven frames (165 FPS: 1 and 2 steps in turn) and frames with no physics step (above 240 FPS): the frame stage runs
  only on frames with a step, the step count comes from the carry. (Task 4: `uneven frames` test.)
- A line started mid-state: paused in Create on a Landed frame, a Jumping frame, 0.12 s after leaving a ledge, on a
  truss. The start state's timer and timeOffFloor must carry over, not restart. (Task 5 tests.)
- The speed hack's Frame Step: the line is drawn in game time with the 1x frame structure (existing suite section
  "speed hack: under Frame Step the line is the 1x line, in game time" must stay green). (Task 4.)
- JumpPower 0, Gravity changed by the game (and above 1000), MaxSlopeAngle lowered: no NaN, no jump, the clamp, the
  steep rule. (Task 1 / Task 3 tests.)
- The time budget: a 5 s line at 240 FPS against a wall still finishes or is cut, never stalls a frame. (Task 4 /
  Task 7 bench.)

---

### Task 1: The state table (`states.lua`)

**Files:**
- Create: `src2/world/trajectory/states.lua`
- Modify: `src2/modules.txt` (after `world/trajectory/draw`, before `world/trajectory/sim`)
- Test: `tests3/test_trajstates.lua` (first line `-- needs: world`, ends with `finish()`)

**Interfaces:**
- Produces:
  - `States.RUNNING, JUMPING, FREEFALL, LANDED, CLIMBING` = `"Running", "Jumping", "Freefall", "Landed", "Climbing"`;
    `States.OFF_FLOOR_GRACE = 0.125`, `States.JUMP_MAX_OFF_FLOOR = 0.13`, `States.JUMPING_TIME = 0.5`,
    `States.LANDED_TIME = 0.05`.
  - `States.new(state: string, timer: number?, timeOffFloor: number?) -> hs` (`hs = { state, timer, timeOffFloor }`;
    a missing timer is the state's seed: Jumping 0.5, Landed 0.05, else 0).
  - `States.tick(hs, dt: number, floor: boolean)`: floor -> timeOffFloor = 0; timer -= dt; timeOffFloor += dt.
  - `States.frame(hs, dt: number, ev) -> event: string?` with `ev = { floor, ladder, jump, jumpFinished, movingUp,
    steep }` (booleans; `jump` = the key is down and the jump speed > 0): ticks, then checks the events in Roblox's
    order (`Jumped, Ladder, NoLadder, NoFloor, OffFloorGrace, TouchedFloor, JumpFinished, TimerDone`) against the
    rows in the spec; the first true one with a target other than the current state changes `hs.state`, seeds its
    timer, ticks once more with the same dt (Roblox does), and is returned. At most one change a call.

- [ ] **Step 1: Write the failing tests** in `tests3/test_trajstates.lua`, sections:
  - `"Running: a jump on the floor"`: `States.new("Running")`, `frame(hs, 1/60, { floor = true, jump = true })`
    -> `"Jumped"`, `hs.state == "Jumping"`, `hs.timer` near `0.5 - 1/60`.
  - `"coyote: 0.13 s off the floor still jumps, more doesn't"`: from Running, 7 frames of 1/60 without floor
    (timeOffFloor 0.1167) then jump -> Jumping; 8 frames (0.1333) -> no jump, and the 8th frame's event is
    `"OffFloorGrace"` with state Freefall (the grace 0.125 is passed on frame 8: 8/60 > 0.125).
  - `"Jumped comes before Ladder and OffFloorGrace"`: Running, `{ floor = false, ladder = true, jump = true }` at
    timeOffFloor 0.05 -> Jumping.
  - `"Jumping ends on NoFloor, JumpFinished or the timer"`: each alone -> Freefall.
  - `"Freefall lands only when not moving up"`: `{ floor = true, movingUp = true }` -> stays; `movingUp = false` ->
    `"TouchedFloor"`, Landed, timer `0.05 - dt`.
  - `"Landed: no jump, then Running after 0.05 s"`: Landed + jump -> nothing; at 1/60 frames: Running on the frame
    where the timer reaches <= 0 (3rd frame: 0.05 - 1/60 after entering, then -1/60, -1/60 -> TimerDone on frame 3).
  - `"Climbing: a jump leaves, no ladder runs"`.
  - `"steep floor: no jump from Running"`: `{ floor = true, steep = true, jump = true }` -> nothing.
  - `"one change a frame"`: Freefall with `{ floor = true, ladder = true }` -> Climbing (Ladder is checked before
    TouchedFloor), not Landed.

- [ ] **Step 2: Run** `bash tools/build_test3.sh trajstates && (cd tests3 && timeout 300 luau run_trajstates.lua)`
  Expected: errors ("no module world/trajectory/states").
- [ ] **Step 3: Implement** `states.lua` (the table as data: `{ [state] = { { event, target }, ... } }` in the event
  order above) and add it to `modules.txt`.
- [ ] **Step 4: Run** the same command. Expected: `RESULT n passed, 0 failed`.
- [ ] **Step 5: Commit** `Trajectory: Roblox's humanoid state table (states.lua)`.

### Task 2: The sensors (`sense.lua`)

**Files:**
- Create: `src2/world/trajectory/sense.lua`
- Modify: `src2/modules.txt` (after `world/trajectory/states`)
- Test: `tests3/test_trajsense.lua`

**Interfaces:**
- Consumes: nothing from Task 1.
- Produces:
  - `Sense.HIP = 3`, `Sense.floorRays(rot: CFrame, pos: Vector3, torso: Vector3, tilt: number) -> { round1 = {
    Vector3 x5 }, round2 = { Vector3 x4 } }` (ray origins in world space, the spec's layout).
  - `Sense.rayLength(tilt: number, hadFloor: boolean, vy: number) -> number`.
  - `Sense.floor(world, pos: Vector3, rot: CFrame, torso: Vector3, tilt: number, hadFloor: boolean, vy: number,
    t: number) -> f` with `f = { found: boolean, y: number (average hit height), normal: Vector3 (unit, average),
    part: Instance?, vel: Vector3?, carry: boolean?, hits: number }`; rays through `world.ray(origin, -UP * len, t)`;
    round 2 only when none of the first 3 round-1 rays hit; `f.part` = the first round-1 hit among rays 1-3, else
    the first round-2 hit; a hit whose normal is steeper than the walk limit still counts (the steep rule is the
    controller's).
  - `Sense.ladderDue(state: string, countdown: number) -> due: boolean, nextCountdown: number`: Climbing /
    Freefall: due every frame (countdown 0); otherwise due when countdown <= 0, then countdown = 1 (every 2nd frame).
  - `Sense.ladder(world, pos, rot, n?, t) -> { r, e }?`: today's `trussProbe` + face test, moved here unchanged
    (`LADDER_REACH 1.05`, `PROBE_DY { 0.9, 0, -1.5 }`: live values).

- [ ] **Step 1: Write the failing tests**: `"the ray layout"` (identity rot at the origin, torso 2 x 2 x 1, tilt 1:
  round1 z = 0, 0.4, -0.4, 0.8, -0.8 at y -0.8; round2 (+-0.8, -0.8, +-0.4)); `"rotated with the torso"` (yaw 90:
  round1 along world X); `"the ray length"` (flat with floor 4.1, without 3.3, tilt cos 30: + 0.107, |vy| 150: + 1.5);
  `"averages"` (a fake world with a step under one half: y and normal are the means of the hits); `"round 2 only
  when the centre rays miss"` (count calls on a fake world); `"a fall is seen 1.1 above rest"` (root at floor + 4.09,
  no floor last frame: found; at floor + 4.11: not); `"ladder cadence"` (Running: due, not, due; Freefall: due
  every frame).
- [ ] **Step 2: Run** `bash tools/build_test3.sh trajsense && (cd tests3 && timeout 300 luau run_trajsense.lua)`.
  Expected: errors.
- [ ] **Step 3: Implement** `sense.lua`; add to `modules.txt`.
- [ ] **Step 4: Run.** Expected: all pass.
- [ ] **Step 5: Commit** `Trajectory: Roblox's floor and ladder sensors (sense.lua)`.

### Task 3: Targets and forces (`control.lua`, `force.lua`)

**Files:**
- Create: `src2/world/trajectory/control.lua`, `src2/world/trajectory/force.lua`
- Modify: `src2/modules.txt`
- Test: `tests3/test_trajforce.lua`

**Interfaces:**
- Consumes: `States` names (Task 1), `Sense.HIP`, the floor result `f` (Task 2).
- Produces:
  - `Control.frame(state: string, f, input, st) -> ctrl` with `ctrl = { desiredVel: Vector3, desiredAlt: number
    (math.huge without a floor), maxAccel: number, steep: boolean, floorVel: Vector3 }`; `input.move` (horizontal,
    length <= 1) x `st.walkSpeed`; Running / Landed / Climbing: projected onto `f.normal` (keeping the walk speed's
    size along the slope, as today's line 339-343), up-slope part cancelled when `f.normal.Y < cos(maxSlope)`;
    Freefall / Jumping: the horizontal walk target; `maxAccel` = 741.6 on a floor (friction scaling left as 741.6 x
    friction / 0.3 when `world.surface` gives the floor's friction, else 741.6), 143 without; `floorVel` from `f.vel`
    when `f.carry` or a conveyor effect.
  - `Force.step(state: string, ctrl, v: Vector3, pos: Vector3, h: number, g: number, jv: number, jumpDir: Vector3)
    -> v2: Vector3, jumpFinished: boolean`: Running / Landed / Climbing: horizontal speed towards `ctrl.desiredVel +
    ctrl.floorVel` by min(gap x 0.625, maxAccel x h); vertical: below `desiredAlt` the spring (3011 x depth - 110.27 x
    vy, gravity cancelled) else 0 with a floor, gravity without; Jumping: if `jv - v:Dot(jumpDir) > 1e-3` set the speed
    along `jumpDir` to `jv`, else `jumpFinished = true` and gravity; Freefall: horizontal towards the target within
    143, gravity.
- [ ] **Step 1: Write the failing tests**: `"walking: 62.5 % a step"`, `"floor cap 741.6, air cap 143"`, `"a slope:
  the target follows the floor, the up-slope part cancelled on a steep floor"`, `"the jump push"` (from 0: one step
  to 53 at JumpPower 50; a step starting at 53 finishes), `"the hip spring pushes only up"` (above rest: no push;
  0.2 below: the live spring), `"JumpPower 0 and Gravity 5000"` (no NaN; gravity clamped to 1000 by the caller:
  assert `Force.step` with g 1000 gives -1000 x h).
- [ ] **Step 2: Run** `bash tools/build_test3.sh trajforce && (cd tests3 && timeout 300 luau run_trajforce.lua)`.
  Expected: errors.
- [ ] **Step 3: Implement** both modules.
- [ ] **Step 4: Run.** Expected: pass.
- [ ] **Step 5: Commit** `Trajectory: the controller's targets and the per-step forces`.

### Task 4: The frame / step loop (`sim.lua`)

**Files:**
- Modify: `src2/world/trajectory/sim.lua` (the body of `Sim.run`; keep `moveFlat`, the ceiling check, the head
  bounce, the edge footprint, kit effects, the truss climb / jump / re-grab rules)
- Test: `tests3/test_trajectory.lua` (stays green, rulings recorded for any check that pinned per-step behaviour
  the frame structure replaces), new `tests3/test_trajframes.lua`

**Interfaces:**
- Consumes: `States.*` (Task 1), `Sense.*` (Task 2), `Control.frame`, `Force.step` (Task 3).
- Produces: `Sim.run` unchanged outside; new start fields read (all optional, defaults as today): `st.state`
  (`States` name; default from `onFloor` / `jumping` / `climb`), `st.timer`, `st.timeOffFloor` (default `st.offTime`),
  `st.ladderCountdown` (default 0), `st.frameSteps` (a list of steps per frame to repeat, default
  `{ round(st.stepsPerFrame or 1) }`; 165 FPS = `{ 1, 2 }`-style pattern from the carry, see Task 5),
  `st.stepCarry` (0..1, the fraction of a step carried into the first frame).
- The loop: for each predicted frame: `n` = its step count (0: skip the frame stage, as Roblox has no PreAnimation);
  frame stage = `Sense.floor` (tilt = last `f.normal.Y` or 1), ladder when `Sense.ladderDue`, `States.frame` with
  `ev` from the sensors, input and the last step's `jumpFinished`, then `Control.frame`; then `n` steps of
  `Force.step` + today's motion and contacts (velocity first, then position; walls through `moveFlat`, ceiling,
  floor contact for landing position, kit effects), points every `opts.every`.
- [ ] **Step 1: Write `tests3/test_trajframes.lua`** (`-- needs: world`): the ground truth is the mock's Roblox
  humanoid (`M.humanoidPhysics = true`, `M.robloxController = true`, `M.landedTime = 0.05`, flat floor, `M.floorEdgeX`
  for ledges); for each FPS in `{ 60, 144, 165, 240 }` record the real root path with `M.step(1 / fps)` and the
  predicted line from the same start (`Sim.run` with a fake world matching the mock's floor and edge, `st` from
  `Trajectory:start`), and compare: sections `"standing jump"`, `"running jump"`, `"walk off a ledge"`, `"a jump on
  the last coyote frame"`, `"landing and the jump after Landed"`, `"uneven frames (165 FPS)"`; assertion: every point
  within 0.1 stud of the real path at the same game time, and the landing frame equal.
- [ ] **Step 2: Run** `bash tools/build_test3.sh trajframes && (cd tests3 && timeout 600 luau run_trajframes.lua)`.
  Expected: failures at 60 / 144 / 165 FPS (today's line works per step), each failure line naming the section and FPS.
- [ ] **Step 3: Rewrite `Sim.run`** on the loop above.
- [ ] **Step 4: Run** `trajframes` and `trajectory` (`timeout 600`). Expected: trajframes all pass; trajectory:
  every check passes or has a ledger ruling naming the check, why the frame structure differs, and the live
  measurement that will settle it in Task 6.
- [ ] **Step 5: Mutation-check** each of: the frame stage running every step instead of every frame, the second
  `States.tick` after a change, round 2 of the floor rays, the ladder cadence; each must turn a trajframes or
  trajsense check red.
- [ ] **Step 6: Commit** `Trajectory: the predictor works the humanoid out once a frame, forces every step`.

### Task 5: The start state (`trajectory.lua`)

**Files:**
- Modify: `src2/world/trajectory.lua` (`Trajectory:start`, `Trajectory:onFrameEnd` where `self.spf` is kept)
- Test: `tests3/test_trajectory.lua` (new sections)

**Interfaces:**
- Consumes: `Sim.run`'s new start fields (Task 4), `States` names.
- Produces: `st.state` from `Humanoid:GetState()` (Running / RunningNoPhysics -> Running, Jumping, Freefall, Landed,
  Climbing; anything else -> no line, as today); `st.timer`: tracked by HappaTAS from the state changes it sees
  (`Humanoid.StateChanged` time stamps in game time: Landed 0.05 / Jumping 0.5 minus the game time since); paused in
  Create: from the frame's recorded state and the coyote column (`cy`) as today; `st.timeOffFloor` = today's
  `offTime`; `st.ladderCountdown`: 0; `st.frameSteps`: the last 8 frames' physics step counts (from the
  PostSimulation dt rounded to whole 1/240 steps, the speed hack's rule), `st.stepCarry` from the last frame's dt.
- [ ] **Step 1: Failing tests** in `test_trajectory.lua`: `"start: a Landed frame keeps its timer"` (land, start
  the line 1 frame later at 60 FPS: the line's first jump is 2 frames later, not at once), `"start: 0.12 s off a ledge
  still jumps on the red line, 0.14 doesn't"`, `"start: Jumping already risen: no second push"` (existing section stays),
  `"start: 165 FPS frames"` (`st.frameSteps` alternates 1 and 2).
- [ ] **Step 2: Run** trajectory. Expected: the new sections fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** trajectory, trajframes. Expected: pass.
- [ ] **Step 5: Commit** `Trajectory: the line starts from the humanoid's state, timer and frame rate`.

### Task 6: Live check (Real MCP, EToH kit test place)

**Files:**
- Test helper (not shipped): `tools/live/trajlive.lua` (records the real root path every PostSimulation and the
  predicted line from the same frame; prints the largest gap per scenario)
- Modify: whatever module a measurement proves wrong, each with a ledger ruling and a test pinning the live number

- [ ] **Step 1:** Back up `HappaTasPort/Settings3.json` and the place's `.tas` files to `HappaTasTest/backup`; note
  `getfpscap()`.
- [ ] **Step 2:** For 60 and 240 FPS (`setfpscap`), run each scenario 5 times (driven through `Humanoid:Move` /
  `Humanoid.Jump` from PreRender, ControlModule off, as in earlier rounds): standing jump; running jump; walk off a
  ledge; jump on the last coyote frame; landing then jump; up and off a 30 degree wedge; a 45 degree slope edge;
  truss climb, jump off, re-grab close to it; a ceiling; a bounce pad; a jump launcher.
  Expected: the largest gap <= 0.1 stud over the first second, the landing frame the same.
- [ ] **Step 3:** For each failure: find the rule (the spec's numbers vs the measurement), fix it test-first, rerun
  that scenario. Ledger each.
- [ ] **Step 4:** Restore: settings and `.tas` files compared to the backup, `setfpscap` back to the noted value,
  `HappaTasTest` deleted, HappaTAS unloaded.
- [ ] **Step 5: Commit** fixes as they land; the live tool in the same commit as the first fix.

### Task 7: Cost, docs, release

**Files:**
- Modify: `src2/ui/win/helptext.lua` (the trajectory topic: what the line follows), `src2/ui/updatelog.lua` (V3.13
  entry), `src2/config.lua` (VERSION `3.13`, LABEL `V3.13`), `README.md` (Show Trajectory paragraph, version history),
  version checks in `tests3/test_bundle.lua`, `test_help.lua`, `test_main.lua`, `test_updatelog.lua`; `wow`, `wow1`.
- [ ] **Step 1:** Bench the prediction: `timeout 590 bash tools/bench3.sh` and the trajectory suite's budget section;
  a 5 s line at 240 FPS against a wall finishes within today's per-frame budget. Expected: no gated row newly SLOWER.
- [ ] **Step 2:** Docs and version (update log bullets at most 60 characters each, in V2's form).
- [ ] **Step 3:** `bash tools/release3.sh && bash tools/check_release3.sh`, `python3 tools/check_readme3.py`,
  `timeout 590 bash tools/test_all3.sh`. Expected: every suite passes, traces SAME.
- [ ] **Step 4:** Whole-branch review (superpowers:requesting-code-review), one fix pass.
- [ ] **Step 5:** Commit, push `feature/trajectory-frame-structure`, open the PR with `gh api` (body ends with the
  Claude Code line; re-read it for session links).
