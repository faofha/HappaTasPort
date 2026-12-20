# Camera-Steered Jumps Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Auto Complete plans and follows jumps that curve between several blockers (thin poles), with a human-shaped camera sweep and any W / A / S / D keys.

**Architecture:** A new `Gaps` module finds the few shortest top-view paths between the blockers' grown footprints. A new `CamPlan` module turns a path into a camera yaw over time (minimum-jerk sweeps). A new recipe tier `Recipes.threads` makes one script per path (`toward` waypoints + `cam` plan). The simulation and the follower both pick the keys each frame as the nearest of the 8 key directions around the planned camera yaw.

**Tech Stack:** Luau (src2/, bundled by tools/build3.sh), headless mock tests (tests3/, luau CLI).

**Spec:** docs/superpowers/specs/2026-12-20-camera-steered-jumps-design.md

## Global Constraints

- Conservative Luau syntax: no `+=`, `//`, backtick strings, `continue`, if-expressions. 200 locals per function.
- New modules go in `src2/modules.txt` in build order: `world/auto/camplan` and `world/auto/gaps` before `world/auto/recipes` (line 58 today).
- Sweep: minimum-jerk s(u) = 10u^3 - 15u^4 + 6u^5; length 0.15 s + 0.0055 s a degree; starts LEAD = 0.1 s before the corner; capped so it ends before the next sweep starts.
- K = 3 paths a jump; each no longer than `M.reach(body, rise) + 1` (as the wrap does).
- Footprints grown by `Recipes.CLEAR` (1.1); grown footprints that overlap close the gap.
- A blocker counts only if its height range overlaps the body's during the flight (from the takeoff's feet to the jump's apex + body height).
- Clip retry: the waypoint next to the part hit moves 0.3 studs further out, at most 2 retries a path. Everything counts against `Recipes.MAX_SIMS` (24).
- Shift lock off for threads (no `face`); pitch untouched.
- Scripts without `cam` behave exactly as today (every existing suite stays green).
- Edits keep each file's line endings (src2 mixes CRLF and LF): edit with Python scripts or the Edit tool, never a tool that rewrites endings.
- Commits: `git -c user.name=Claude -c user.email=noreply@anthropic.com`, message ends `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Describe only the change; never mention dzr's requests, Claude data or session links.
- One suite: `bash tools/build_test3.sh NAME >/dev/null 2>&1; (cd tests3; timeout 900 luau run_NAME.lua | grep -a '  FAIL\|RESULT')`. PATH needs the scratchpad bin (luau, python3).

## Review Focus

1. A gap exactly as wide as the body (grown footprints touching): no thread through it, the search goes on (Task 2 test "touching footprints close the gap").
2. A blocker below the flight (a low slab the jump passes over) must not create a detour (Task 2 test "a low slab is not a blocker").
3. Frame rate: the same thread at 60 and 240 FPS gives the same camera yaw at the same move time (Task 1 test "same yaw at any step").
4. A route mixing threads and old wraps / wallhops: the old scripts keep their behaviour (Task 3 test "scripts without cam unchanged", plus the full gate).
5. Two sweeps whose corners are closer than one sweep's length: the first is shortened, never overlapping or overshooting (Task 1 test "close corners shorten the sweep").

---

### Task 1: CamPlan (the human camera)

**Files:**
- Create: `src2/world/auto/camplan.lua`
- Modify: `src2/modules.txt` (add `world/auto/camplan` before `world/auto/recipes`)
- Test: `tests3/test_camplan.lua`

**Interfaces:**
- Produces:
  - `CamPlan.new(startYaw: number, corners: { { t: number, yaw: number } }) -> plan` — `corners[i].t` = move time the path's leg i starts (seconds), `.yaw` = that leg's heading in radians, `math.atan2(dir.X, dir.Z)` (`CamPlan.dir(yaw)` goes back).
  - `CamPlan.yaw(plan, t: number) -> number` — the camera yaw at move time t.
  - `CamPlan.dir(yaw: number) -> Vector3` — flat unit vector (sin yaw, 0, cos yaw).
  - `CamPlan.LEAD = 0.1`, `CamPlan.BASE = 0.15`, `CamPlan.PER_DEG = 0.0055`.
  - Each sweep goes the short way round (angle difference wrapped to -pi..pi).

- [ ] **Step 1: Write the failing test** `tests3/test_camplan.lua` (`check(boot(30), "boots")` first; `local CamPlan = __T3("world/auto/camplan")`; ends with `finish()`). Sections and assertions:
  - "one 90 degree sweep": `p = CamPlan.new(0, { { t = 1, yaw = math.rad(90) } })`; length L = 0.15 + 0.0055 * 90 = 0.645; yaw(0.89) == 0 (before 1 - LEAD); yaw(0.9) == 0; yaw(0.9 + L) == rad(90) within 1e-6; yaw(0.9 + L/2) == rad(45) within 1e-6; yaw at 200 samples is monotonic non-decreasing and never above rad(90) (no overshoot); speed (finite difference, h 1e-4) at both ends < 1e-2 rad/s.
  - "short way round": `CamPlan.new(math.rad(170), { { t = 0.5, yaw = math.rad(-170) } })` ends at rad(-170) mod 2pi and every sample's change from 170 deg is within 20 deg.
  - "close corners shorten the sweep": corners at t 1 (90 deg) and t 1.2 (0 deg); the first sweep has ended (yaw exactly rad(90)) at t = 1.2 - LEAD; samples between 0.9 and 1.1 stay within [0, rad(90)].
  - "same yaw at any step": stepping t with h = 1/60 and h = 1/240 to t = 2.0 gives identical `CamPlan.yaw(p, 2.0)` (pure function: assert equal at shared sample times 0.5, 1.0, 1.5).
  - "dir": `CamPlan.dir(0)` == (0,0,1); `CamPlan.dir(math.rad(90))` == (1,0,0) within 1e-9.

- [ ] **Step 2: Run it, expect FAIL** (module not found). Run: one-suite command with NAME=camplan. Expected: FAIL / error loading `world/auto/camplan`.

- [ ] **Step 3: Implement `src2/world/auto/camplan.lua`** (header comment block in the src2 style naming the spec; pure functions, no Roblox calls). A sweep i runs from `start_i = corners[i].t - LEAD` for `len_i = BASE + PER_DEG * |delta deg|`, cut to `corners[i+1].t - LEAD - start_i` when that is shorter; when cut, the sweep is scaled to the shorter length (still min-jerk, still ends at the leg's yaw). Add `world/auto/camplan` to modules.txt.

- [ ] **Step 4: Run, expect PASS.** Expected: `RESULT` line with 0 failed.

- [ ] **Step 5: Commit** `src2/world/auto/camplan.lua src2/modules.txt tests3/test_camplan.lua` — "Auto Complete: human camera sweeps (CamPlan)".

### Task 2: Gaps (paths between the blockers)

**Files:**
- Create: `src2/world/auto/gaps.lua`
- Modify: `src2/modules.txt` (add `world/auto/gaps` before `world/auto/recipes`)
- Modify: `src2/world/auto/recipes.lua`: its local `corners(part, base)` stays as it is (the wrap needs its `out` normals); Gaps gets its own `Gaps.footprint` (below), so recipes is untouched in this task.
- Test: `tests3/test_autogaps.lua`

**Interfaces:**
- Consumes: nothing from Task 1.
- Produces:
  - `Gaps.blockers(p: Vector3, q: Vector3, feetY: number, topY: number, exclude: { Instance }) -> { BasePart }` — collidable parts whose top-view box crosses the corridor p..q (width 2 x reach slack 4 studs each side) and whose Y range overlaps [feetY, topY]. Uses `workspace:GetPartBoundsInBox` with an Exclude OverlapParams (exclude list = the character, the takeoff and landing parts).
  - `Gaps.footprint(part: BasePart, grow: number) -> { Vector3 }` — 4 flat corners grown outward by `grow`.
  - `Gaps.paths(p: Vector3, q: Vector3, polys: { { Vector3 } }, k: number, maxLen: number) -> { { points: { Vector3 }, len: number } }` — up to k shortest distinct polylines from p to q (flat, Y of p) through polygon corners, each segment crossing no polygon interior, shortest first; distinct = differ in at least one corner. Corners lying inside another polygon are dropped (overlapping grown footprints close that gap). Paths longer than maxLen dropped.

- [ ] **Step 1: Write the failing test** `tests3/test_autogaps.lua` (mock world parts in a Folder as test_autorecipes does; Y = 200):
  - "straight line clear: one path, no corners": no polys -> 1 path, `#points == 2`, len == |p - q|.
  - "one pole in the way": pole 1x20x1 at the midpoint of p (0,Y,0) .. q (10,Y,0); footprint grown 1.1 -> 2 paths (either side), both with 3 points, neither segment within 1.6 studs of the pole's centre, shortest first.
  - "three poles: K = 3": poles at (3,0), (5,1.8), (7,-1.8) -> exactly 3 paths returned, distinct, sorted by len, every segment clear of every grown footprint (check with a segment-vs-polygon helper in the test).
  - "touching footprints close the gap": two 1x20x1 poles 2.0 studs apart centre to centre across the line, grown 1.1 (they overlap) -> no path passes between them (no path point with |z| < 1 between the poles' x).
  - "maxLen": the one-pole case with maxLen = |p - q| + 0.1 -> 0 paths.
  - "a low slab is not a blocker": `Gaps.blockers` with a 4x1x4 slab whose top is 2 studs under feetY -> not returned; a 1x20x1 pole on the line -> returned; the takeoff part (in exclude) -> not returned.
  - "footprint of a rotated part": 4x10x1 part rotated 45 deg about Y, grow 0 -> 4 corners at the rotated positions within 1e-6.

- [ ] **Step 2: Run, expect FAIL.** NAME=autogaps.

- [ ] **Step 3: Implement `src2/world/auto/gaps.lua`**: visibility graph over p, q and the polygon corners; Dijkstra for the shortest; the next K-1 by Yen's method (remove one edge of the previous path at a time). Segment-vs-polygon: a segment is blocked when it crosses the interior of a convex polygon (separating-axis test with 1e-6 tolerance; touching a corner or running along an edge is allowed). Round parts (balls, upright cylinders) are their bounding square.

- [ ] **Step 4: Run, expect PASS.**

- [ ] **Step 5: Commit** — "Auto Complete: paths between blockers (Gaps)".

### Task 3: The simulation plays a camera plan

**Files:**
- Modify: `src2/world/trajectory/sim.lua` (script segment loop, around the `seg.toward` / `seg.face` block, line ~335)
- Test: `tests3/test_autothread.lua` (new; sections added again in Tasks 4 and 5)

**Interfaces:**
- Consumes: `CamPlan.yaw`, `CamPlan.dir` (Task 1).
- Produces: a script segment field `cam = plan`. When the current segment has `cam` (and no `face`): `camDir = CamPlan.dir(CamPlan.yaw(cam, t0))` (t0 = the step's move time, the same clock the segment times use); the walk = `Sim.keyDir(Sim.keysFor(want, camDir), camDir)` where `want` comes from `move` / `toward` as today; no SCRIPT_TURN cap (the plan is the camera); the character's facing follows autoRotate as without shift lock. Segments without `cam` take exactly today's path.
- Also produces `Sim.camKeys(want: Vector3, camDir: Vector3) -> (w, a, s, d)`, the one function both sim and drive call (wraps Sim.keysFor; nil want -> all false).

- [ ] **Step 1: Write the failing test** in `tests3/test_autothread.lua`:
  - "scripts without cam unchanged": a plain jump script and a wrap script run through Sim.run before and after a `cam = nil` field is added -> identical point lists (same length, every point within 1e-9).
  - "keys follow the camera": open floor, script `{ { t = 0, toward = far point 30 studs at +X, cam = CamPlan.new(0, {}) } }` (camera looking +Z) -> the walk direction each step is +X exactly (D key), i.e. points' Z stays constant within 1e-6 and X increases.
  - "camera between keys": camera yaw 20 deg off the wanted direction -> the walk is the nearest key direction (W+D diagonal or W), asserted by the points' heading being a multiple of 45 deg relative to the camera yaw within 1e-3.

- [ ] **Step 2: Run, expect FAIL** (`cam` ignored: heading = wanted, not quantised). NAME=autothread.

- [ ] **Step 3: Implement** in sim.lua as described; add `Sim.camKeys`.

- [ ] **Step 4: Run autothread, expect PASS**; run NAME=autorecipes and NAME=autowallhop, expect PASS.

- [ ] **Step 5: Commit** — "Sim: scripts with a camera plan pick keys around it".

### Task 4: Recipes.threads and the route

**Files:**
- Modify: `src2/world/auto/recipes.lua` (new `Recipes.threads`, called from `Recipes.find`)
- Test: `tests3/test_autothread.lua` (new sections), `tests3/test_autoroute.lua` (one section)

**Interfaces:**
- Consumes: `Gaps.blockers`, `Gaps.footprint`, `Gaps.paths` (Task 2); `CamPlan.new` (Task 1); `cam` script field (Task 3).
- Produces:
  - `Recipes.threads(step, body, world, exclude) -> { recipe }`, each recipe `{ name = "thread", p, aim, dir, run = true, script, technique = true, len, path }`; script = one segment per path leg `{ t = legStart, toward = leg end (Y of p), cam = plan, tap = (first leg) }` plus the final segment toward `aim`; times from `len / walkSpeed` as the wrap does; `plan = CamPlan.new(yaw of leg 1, { {t = legStart_i, yaw = leg_i heading} for legs 2.. })`. Takeoff variations: `Recipes.WRAP_SIDES` along a's edge from the takeoff nearest the first waypoint.
  - In `Recipes.find`: when the plain recipes missed and a blocker was hit (the existing condition), try `Recipes.threads` before `Recipes.wraps`. Clip retry: when a thread run returns a wall / ceiling part, move the path point nearest that part 0.3 studs further from that part's centre and rerun, at most 2 retries a path; all runs count toward MAX_SIMS.
  - `Route` kind: `step.technique` true and recipe name "thread" -> `step.kind = "wrap"` (as today), so the path display colours it as a wrap.

- [ ] **Step 1: Write the failing tests**:
  - test_autothread "a cage of poles": pads A (2x1x2 at (0,Y,0)) and B (2x1x2 at (9,Y,0)), poles 0.5x22x0.5 at (4.5, Y+11, 0), (3, Y+11, 1.6), (6, Y+11, -1.6) -> `Moves.check(step, body, world)` returns points; `step.recipe == "thread"`; no point within 0.25 + 0.5 studs (flat) of any pole centre while Y is inside the pole; the last point is over B.
  - test_autothread "a closed cage": add poles so every gap is under 2 studs -> `Moves.check` returns nil and `step.sims <= Recipes.MAX_SIMS`.
  - test_autothread "a clip retry": a path that grazes a pole on the first run (pole moved 0.05 studs into the grown footprint after `Gaps.paths`, via a test hook `Recipes.threadHook = function(path) ... end` nil in production) lands on a retry; sims counted.
  - test_autoroute "a route through the cage": start pad, the cage above, a goal pad behind it -> `res.reached == true` and one step's recipe is "thread".

- [ ] **Step 2: Run, expect FAIL.** NAME=autothread, NAME=autoroute.

- [ ] **Step 3: Implement** as described (the hook: `if Recipes.threadHook then Recipes.threadHook(path) end` right after a path is taken; documented as test-only).

- [ ] **Step 4: Run autothread, autoroute, autorecipes, automoves, autowallhop: expect PASS.**

- [ ] **Step 5: Commit** — "Auto Complete: curved jumps between blockers (threads)".

### Task 5: The follower plays a thread

**Files:**
- Modify: `src2/world/auto/drive.lua` (script phase, after `want` is worked out, line ~280)
- Test: `tests3/test_autothread.lua` (section), `tests3/test_autodrive.lua` (unchanged, must pass)

**Interfaces:**
- Consumes: `CamPlan.yaw`, `CamPlan.dir`, `Sim.camKeys`.
- Produces: in the script phase, when `seg.cam` is set (and no `face`): `look = CamPlan.dir(CamPlan.yaw(seg.cam, clock))`, keys `Sim.camKeys(want, look)`, command `cmd(look, w, a, s, d, space, false)` with `c.snap = true` (the plan is already smooth: the camera is set to it every frame, never Pilot's constant-rate turn). Lining up before a thread: as for wraps (technique -> tight).

- [ ] **Step 1: Write the failing test** test_autothread "drive and sim agree": for the cage route's thread step, run `Sim.run` and step a `Drive` over the simulated states frame by frame (dt 1/60, then again 1/240) -> at every frame Drive's keys == `Sim.camKeys(want, camDir)` of the sim at the same move time, and `angle(c.look, CamPlan.dir(yaw)) < 1e-6`, `c.snap == true`.

- [ ] **Step 2: Run, expect FAIL.** NAME=autothread.

- [ ] **Step 3: Implement** in drive.lua.

- [ ] **Step 4: Run autothread, autodrive, autofollow, autopilot: expect PASS.**

- [ ] **Step 5: Commit** — "Auto Complete: the follower plays a thread's camera plan".

### Task 6: Version, docs, release, gate

**Files:**
- Modify: `src2/config.lua` (VERSION "3.37"), the update log source (as PR #139 did for 3.36: `HelpText.WHATS_NEW` entry), `tests3/test_updatelog.lua` (indexes / counts shift as in 3.36), README (Auto Complete section: curved jumps between poles), help text for Auto Complete.
- Release: `bash tools/release3.sh`, check with `bash tools/check_release3.sh`.

- [ ] **Step 1:** Add the 3.37 log entry (describe the change only: "Auto Complete finds curved jumps between several parts (poles, slabs) and turns the camera in smooth, human-shaped sweeps while following them"). Update test_updatelog expectations; run NAME=updatelog, expect PASS.
- [ ] **Step 2:** Full gate: `timeout 3600 bash tools/test_all3.sh > gate.log 2>&1` (in the background); expected: every suite passes (bench idle SLOWER lines are a known red on this PC; report them, don't hide them).
- [ ] **Step 3:** Release build; check_release3 passes; `wow` / `wow1` are 3.37.
- [ ] **Step 4:** `graphify update .` (project rule), then commit — "Release build: 3.37 camera-steered jumps".

### Task 7: Live check on the buffed Wigglecore (Real connected)

Not a code task; results go in the PR body and the final report.

- [ ] **Step 1:** Back up `TASpectrum/Settings3.json` and the place folder `TASpectrum/136812102366481/` (sha1 before). Record `getfpscap()`.
- [ ] **Step 2:** Load a debug copy from `HappaTasTest/` (Debug = true, `import` exposed, as on 2026-12-20). For floors 1 - 10 (floor 1 from the 4x1x1 pad at (545.06, 23.91, -14.97); each later floor from the solid floor under the previous checkpoint; goal = the solid floor under the next checkpoint; checkpoints are non-collidable 7x14x7 triggers): plan only, then plan + follow. Record per floor: status, moves, threads used, sims, planning time, highest Y, closest distance, where it stopped.
- [ ] **Step 3:** If the search stops on Route.TIME_LIMIT or PATIENCE before finding a route, report the numbers to dzr before changing them (spec section 6).
- [ ] **Step 4:** Clean up: unload, delete the test copy file by file (never rm -rf a folder), delete `Real/scripts/MCP/` job files created, sha1 of the backed-up files unchanged, fps cap as found. Read-only toward dzr's game.
